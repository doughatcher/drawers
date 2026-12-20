"""Generate a local H.264 stream in a test peer, independent of HA and Nest."""
import asyncio
import tempfile
from pathlib import Path
from aiohttp import web
from aiortc import RTCPeerConnection, RTCConfiguration, RTCSessionDescription, VideoStreamTrack
import doorbell

async def test():
    with tempfile.TemporaryDirectory() as temp:
        doorbell.HOME=str(Path(temp)/"test.sock")
        stream=doorbell.Doorbell()
        try:
            await stream.handle(None)
            assert False
        except web.HTTPServiceUnavailable:
            pass
        source=RTCPeerConnection(configuration=RTCConfiguration(iceServers=[]))
        stopped=asyncio.Event()
        async def offer(request):
            sdp=(await request.json())["sdp"]
            assert sdp.index("m=audio") < sdp.index("m=video") < sdp.index("m=application")
            assert "a=recvonly" in sdp and "H264/90000" in sdp and "opus/48000" in sdp
            await source.setRemoteDescription(RTCSessionDescription(sdp,"offer"))
            source.addTrack(VideoStreamTrack())
            await source.setLocalDescription(await source.createAnswer())
            return web.json_response({"answer":source.localDescription.sdp,"session":"test"})
        async def stop(request):
            assert (await request.json())["session"]=="test"
            stopped.set()
            return web.json_response({})
        app=web.Application()
        app.router.add_post("/offer",offer)
        app.router.add_post("/stop",stop)
        runner=web.AppRunner(app)
        await runner.setup()
        await web.UnixSite(runner,doorbell.HOME).start()
        expiry=asyncio.create_task(stream.expire())
        try:
            image=await stream.handle(None)
            assert image.content_type=="image/jpeg" and image.body.startswith(b"\xff\xd8")
            assert image.headers["Cache-Control"]=="no-store"
            first_time=stream.received
            await asyncio.sleep(0.5)
            second=await stream.handle(None)
            assert second.body.startswith(b"\xff\xd8") and stream.received>first_time
            await asyncio.wait_for(stopped.wait(),8)
            assert stream.frame is None
            async with stream.lock:
                assert stream.stream is None
            print("Passed generated H.264 to JPEG, restricted setup and viewer expiry.")
        finally:
            expiry.cancel()
            await stream.stop()
            await source.close()
            await runner.cleanup()
asyncio.run(test())
