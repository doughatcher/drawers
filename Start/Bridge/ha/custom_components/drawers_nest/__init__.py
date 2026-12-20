"""One Nest doorbell. Private signaling only, no access to commands, other cameras or credentials."""
import asyncio
import os
from pathlib import Path
import uuid

from aiohttp import web
from homeassistant.components import camera
from homeassistant.components.camera.webrtc import WebRTCAnswer
from homeassistant.const import EVENT_HOMEASSISTANT_STOP
from homeassistant.helpers import device_registry,entity_registry
import homeassistant.helpers.config_validation as cv

DOMAIN="drawers_nest"
CONFIG_SCHEMA=cv.empty_config_schema(DOMAIN)

def select_doorbell(entities,devices):
    eligible=[]
    for entry in entities:
        if entry.platform!="nest" or not entry.entity_id.startswith("camera.") or entry.disabled_by is not None:
            continue
        device=devices.async_get(entry.device_id) if entry.device_id else None
        if device and device.model=="Doorbell":
            eligible.append(entry.entity_id)
    return eligible[0] if len(eligible)==1 else None

def _prepare(folder):
    folder.mkdir(mode=0o750,exist_ok=True)
    os.chown(folder,0,1000)
    folder.chmod(0o750)
    sock=folder/"signaling.sock"
    if sock.is_socket():
        sock.unlink()
    if sock.exists() or sock.is_symlink():
        raise RuntimeError("Unexpected file in socket directory")

def _permit(sock):
    os.chown(sock,0,1000)
    sock.chmod(0o660)

async def async_setup(hass,config):
    folder=Path(hass.config.path(".drawers-nest"))
    sock=folder/"signaling.sock"
    entities=entity_registry.async_get(hass)
    devices=device_registry.async_get(hass)
    sessions={}
    gate=asyncio.Lock()
    def close(sid):
        if pair:=sessions.pop(sid,None):
            entity,timer=pair
            timer.cancel()
            entity.close_webrtc_session(sid)

    async def handle(request):
        if request.content_type!="application/json":
            raise web.HTTPUnsupportedMediaType()
        body=await request.json()
        if not isinstance(body,dict):
            raise web.HTTPBadRequest()
        if request.path=="/stop":
            if set(body)!={"session"} or not isinstance(body["session"],str):
                raise web.HTTPBadRequest()
            close(body["session"])
            return web.json_response({})
        identifier=select_doorbell(entities.entities.values(),devices)
        if not identifier:
            raise web.HTTPServiceUnavailable()
        async with gate:
            try:
                entity=camera.get_camera_from_entity_id(hass,identifier)
            except Exception:
                raise web.HTTPServiceUnavailable() from None
            # Legacy RTSP devices have HA image support. Modern WebRTC units return
            # a placeholder for snapshots and must use the signaling method instead.
            if type(entity).__name__=="NestRTSPEntity":
                if request.path=="/offer":
                    return web.json_response({"mode":"image"})
                if request.path!="/image" or body:
                    raise web.HTTPBadRequest()
                image=await camera.async_get_image(hass,identifier,width=1024,height=720)
                return web.Response(body=image.content,content_type="image/jpeg")
            if type(entity).__name__!="NestWebRTCEntity":
                raise web.HTTPServiceUnavailable()
            if request.path!="/offer" or set(body)!={"sdp"} or not isinstance(body["sdp"],str):
                raise web.HTTPBadRequest()
            if sessions:
                raise web.HTTPConflict()
            sid=uuid.uuid4().hex
            messages=[]
            try:
                async with asyncio.timeout(11):
                    await entity.async_handle_async_webrtc_offer(body["sdp"],sid,messages.append)
                answer=next(m.answer for m in messages if isinstance(m,WebRTCAnswer))
            except Exception:
                entity.close_webrtc_session(sid)
                raise web.HTTPBadGateway() from None
            sessions[sid]=(entity,asyncio.get_running_loop().call_later(145,close,sid))
            return web.json_response({"answer":answer,"session":sid})
    app=web.Application(client_max_size=65536)
    for route in ("/offer","/image","/stop"):
        app.router.add_post(route,handle)
    runner=web.AppRunner(app,access_log=None)
    await hass.async_add_executor_job(_prepare,folder)
    await runner.setup()
    try:
        await web.UnixSite(runner,str(sock)).start()
        await hass.async_add_executor_job(_permit,sock)
    except Exception:
        await runner.cleanup()
        raise
    async def shutdown(event):
        for sid in list(sessions):
            close(sid)
        await runner.cleanup()
        await hass.async_add_executor_job(sock.unlink,True)
    hass.bus.async_listen_once(EVENT_HOMEASSISTANT_STOP,shutdown)
    return True
