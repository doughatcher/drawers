"""Local, video-only Nest relay. No inbound TCP listener or Home Assistant token."""
import asyncio
import io
import os
import time
from contextlib import suppress
from pathlib import Path

import aiohttp
from aiohttp import web
from aiortc import RTCConfiguration, RTCPeerConnection, RTCRtpSender, RTCSessionDescription
from aiortc.contrib.media import MediaBlackhole

HOME = "/nest/signaling.sock"
VIDEO = "/frames/video.sock"

async def contact(path, data=None):
    async with aiohttp.ClientSession(connector=aiohttp.UnixConnector(path=HOME),
            timeout=aiohttp.ClientTimeout(total=12)) as client:
        async with client.post("http://localhost/"+path, json=data or {},allow_redirects=False) as result:
            if result.status==503:
                raise web.HTTPServiceUnavailable()
            if result.status!=200:
                raise web.HTTPBadGateway()
            if path=="image":
                return await result.read()
            return await result.json()

def jpeg(frame):
    picture = frame.to_image()
    picture.thumbnail((1024, 720))
    dst = io.BytesIO()
    picture.save(dst, format="JPEG", quality=80)
    return dst.getvalue()

def new_peer():
    # Nest requires recvonly audio, H.264 video and a data channel, in that order.
    peer = RTCPeerConnection(configuration=RTCConfiguration(iceServers=[]))
    for kind,codec in [("audio","audio/opus"),("video","video/H264")]:
        receiver=peer.addTransceiver(kind,direction="recvonly")
        receiver.setCodecPreferences([v for v in RTCRtpSender.getCapabilities(kind).codecs
                                      if v.mimeType.lower()==codec.lower()])
    peer.createDataChannel("dataSendChannel")
    return peer

class Doorbell:
    def __init__(self):
        self.stream=None
        self.lock=asyncio.Lock()
        self.first=asyncio.Event()
        self.frame=None
        self.received=0
        self.last_view=0
        self.failed=False

    async def produce(self):
        peer=new_peer()
        discard=MediaBlackhole()
        session=None
        try:
            await peer.setLocalDescription(await peer.createOffer())
            reply=await contact("offer",{"sdp":peer.localDescription.sdp})
            if reply.get("mode")=="image":
                while True:
                    self.publish(await contact("image"))
                    await asyncio.sleep(1.5)
            session=reply["session"]
            await peer.setRemoteDescription(RTCSessionDescription(sdp=reply["answer"],type="answer"))
            tracks={r.track.kind:r.track for r in peer.getReceivers() if r.track is not None}
            video=tracks["video"]
            if "audio" in tracks:
                discard.addTrack(tracks["audio"])
            await discard.start()
            while True:
                frame=await asyncio.wait_for(video.recv(),timeout=10)
                if time.monotonic()-self.received>=0.145:
                    self.publish(await asyncio.to_thread(jpeg,frame))
        except web.HTTPServiceUnavailable:
            self.failed="setup"
        except Exception:
            self.failed="offline"
        finally:
            # Release the last picture even if the upstream stop request is slow.
            self.frame=None
            self.first.set()
            await discard.stop()
            await peer.close()
            if session:
                with suppress(Exception):
                    await contact("stop",{"session":session})

    def publish(self,picture):
        if not picture.startswith(b"\xff\xd8") or len(picture)>900000:
            raise ValueError("Invalid frame")
        self.received=time.monotonic()
        self.frame=picture
        self.first.set()

    async def handle(self,request):
        if not os.path.exists(HOME):
            raise web.HTTPServiceUnavailable()
        async with self.lock:
            self.last_view=time.monotonic()
            if not self.stream or self.stream.done():
                self.first.clear()
                self.frame=None
                self.failed=False
                self.stream=asyncio.create_task(self.produce())
            try:
                await asyncio.wait_for(self.first.wait(),timeout=13)
            except TimeoutError:
                raise web.HTTPGatewayTimeout() from None
            self.last_view=time.monotonic()
            if self.failed=="setup":
                raise web.HTTPServiceUnavailable()
            if self.frame is None or time.monotonic()-self.received>3:
                raise web.HTTPBadGateway()
            return web.Response(body=self.frame,content_type="image/jpeg",headers={"Cache-Control":"no-store"})

    async def stop(self):
        if self.stream:
            self.stream.cancel()
            with suppress(asyncio.CancelledError):
                await self.stream
            self.stream=None
        self.frame=None

    async def expire(self):
        while True:
            await asyncio.sleep(1)
            if self.stream and time.monotonic()-self.last_view>4:
                async with self.lock:
                    if time.monotonic()-self.last_view>4:
                        await self.stop()

async def main():
    os.umask(0o077)
    door=Doorbell()
    app=web.Application()
    app.router.add_get("/front",door.handle,allow_head=False)
    runner=web.AppRunner(app,access_log=None)
    await runner.setup()
    path=Path(VIDEO)
    if path.is_socket():
        path.unlink()
    await web.UnixSite(runner, VIDEO).start()
    try:
        await door.expire()
    finally:
        await runner.cleanup()
        await door.stop()

if __name__=="__main__":
    asyncio.run(main())
