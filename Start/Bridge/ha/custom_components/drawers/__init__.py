"""Only the Drawers sidecar may connect to this Unix socket. No TCP listener or HA access token."""
import asyncio
from datetime import datetime
import os
from pathlib import Path
import stat
import time

from aiohttp import web
from homeassistant.const import EVENT_HOMEASSISTANT_STOP
from homeassistant.helpers import entity_registry
import homeassistant.helpers.config_validation as cv

DOMAIN = "drawers"
CONFIG_SCHEMA = cv.empty_config_schema(DOMAIN)
TARGET = "lock.2025_tucson_door_lock"
SENSORS = {
    "climate": "switch.2025_tucson_climate",
    "lock": TARGET,
    "engine": "binary_sensor.2025_tucson_engine",
    "updated": "sensor.2025_tucson_last_updated_at",
}
# US Hyundai Bluelink uses Fahrenheit and minutes. The client never supplies service parameters.
ROUTES = {
    "warm": ("start_climate", {"duration": 5, "temperature": 74, "climate": True, "heating": 0, "defrost": False}),
    "cool": ("start_climate", {"duration": 5, "temperature": 68, "climate": True, "heating": 0, "defrost": False}),
    "stop": ("stop_climate", {}),
    "lock": ("lock", {}),
}

def _prepare(path):
    path.parent.mkdir(mode=0o750, exist_ok=True)
    if path.exists():
        if not stat.S_ISSOCK(path.lstat().st_mode):
            raise RuntimeError("Unexpected item at Drawers socket path")
        path.unlink()
    os.chown(path.parent, 0, 1000)
    path.parent.chmod(0o750)

def _permit_bridge(path):
    os.chown(path, 0, 1000)
    path.chmod(0o660)

def _observation(action, before, after, started):
    """Require a newer vehicle reading. The HA service call alone does not confirm delivery."""
    try:
        updated = datetime.fromisoformat(after["updated"]).timestamp()
        previous = datetime.fromisoformat(before["updated"]).timestamp()
    except (KeyError, TypeError, ValueError):
        return "unverified"
    if updated <= previous or updated < int(started) or updated > time.time() + 30:
        return "unverified"
    key = "lock" if action == "lock" else "climate"
    expected = {"stop": "off", "lock": "locked"}.get(action, "on")
    if after.get(key) != expected:
        return "unverified"
    return "already" if before.get(key) == expected else "observed"


async def _cached_update(hass, device_id):
    """Only retry the read, never a command. Do not wake the vehicle with force_update."""
    if not hass.services.has_service("kia_uvo", "update"):
        return False
    try:
        async with asyncio.timeout(7):
            for attempt in range(2):
                try:
                    await hass.services.async_call("kia_uvo", "update", {"device_id":device_id}, blocking=True)
                    return True
                except Exception as exc:
                    cause = exc
                    while cause.__cause__ is not None and cause.__cause__ is not cause:
                        cause = cause.__cause__
                    if attempt or not (isinstance(cause, ConnectionError)
                                       or type(cause).__name__ in {"ConnectionError","ProtocolError"}
                                       or "connection reset" in str(exc).lower()):
                        return False
                    await asyncio.sleep(0.15)
    except TimeoutError:
        return False
    return False


def create_application(hass, registry):
    app = web.Application(client_max_size=128)
    lock = asyncio.Lock()
    cooldown = 0
    last_refresh = -60

    def read(target):
        snapshot = {}
        for key, entity in SENSORS.items():
            state = hass.states.get(entity)
            entry = registry.async_get(entity)
            if entry and entry.device_id == target.device_id and state:
                snapshot[key] = state.state
        allowed = [key for key, (service, _) in ROUTES.items()
                   if hass.services.has_service("kia_uvo", service)
                   and hass.services.has_service("kia_uvo", "update")
                   and snapshot.get("lock" if key == "lock" else "climate") in ("on","off","locked","unlocked")]
        return {**snapshot, "allowed": allowed}

    async def handle(request):
        nonlocal cooldown, last_refresh
        if request.content_type != "application/json":
            raise web.HTTPUnsupportedMediaType()
        try:
            data = await request.json()
        except ValueError as exc:
            raise web.HTTPBadRequest() from exc
        if not isinstance(data, dict) or set(data) != {"action"} or not isinstance(data["action"], str):
            raise web.HTTPBadRequest()
        action = data["action"]
        target = registry.async_get(TARGET)
        if not target or target.platform != "kia_uvo" or not target.device_id:
            raise web.HTTPServiceUnavailable()
        if action == "read":
            return web.json_response(read(target))
        if action == "refresh":
            if lock.locked() or time.monotonic()-last_refresh < 30:
                raise web.HTTPTooManyRequests()
            async with lock:
                last_refresh = time.monotonic()
                if not await _cached_update(hass, target.device_id):
                    raise web.HTTPServiceUnavailable()
                return web.json_response(read(target))
        if action not in read(target)["allowed"]:
            raise web.HTTPForbidden()
        if lock.locked() or time.monotonic() < cooldown:
            raise web.HTTPTooManyRequests()
        service, options = ROUTES[action]
        async with lock:
            if not await _cached_update(hass, target.device_id):
                return web.json_response({"accepted": False, "result": "notSent"})
            before = read(target)
            if action not in before["allowed"] or not request.transport or request.transport.is_closing():
                return web.json_response({"accepted": False, "result": "notSent"})
            started = time.time()
            try:
                await hass.services.async_call("kia_uvo", service,
                                               {"device_id":target.device_id, **options}, blocking=True)
            except Exception:
                # The server may have received a command before the connection broke.
                return web.json_response({"accepted": False, "result": "interrupted"})
            finally:
                cooldown = time.monotonic()+15
            await asyncio.sleep(0)
            result = _observation(action, before, read(target), started)
        return web.json_response({"accepted":True, "result":result})

    app.router.add_post("/v1", handle)
    return app

async def async_setup(hass, config):
    path = Path(hass.config.path(".drawers", "actions.sock"))
    await hass.async_add_executor_job(_prepare, path)
    app = create_application(hass, entity_registry.async_get(hass))
    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    try:
        site = web.UnixSite(runner, str(path))
        await site.start()
        await hass.async_add_executor_job(_permit_bridge, path)
    except Exception:
        await runner.cleanup()
        raise

    async def shutdown(_):
        await runner.cleanup()
        await hass.async_add_executor_job(path.unlink, True)

    hass.bus.async_listen_once(EVENT_HOMEASSISTANT_STOP, shutdown)
    hass.data[DOMAIN] = runner
    return True
