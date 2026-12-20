"""Offline in an isolated HA container. No integration or real vehicle is contacted."""
import asyncio
from contextlib import asynccontextmanager
from datetime import datetime, timezone, timedelta
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock, call
from aiohttp.test_utils import TestServer, TestClient
from custom_components import drawers

@asynccontextmanager
async def fixture(effect=None):
    hass=SimpleNamespace(states=Mock(),services=Mock())
    hass.states.get.return_value=SimpleNamespace(state="off")
    hass.services.async_call=AsyncMock(side_effect=effect)
    registry=Mock()
    registry.async_get.return_value=SimpleNamespace(platform="kia_uvo",device_id="fixture")
    async with TestClient(TestServer(drawers.create_application(hass,registry))) as client:
        yield client,hass.services.async_call

async def check():
    update=call("kia_uvo","update",{"device_id":"fixture"},blocking=True)
    for action,(name,args) in drawers.ROUTES.items():
        async with fixture() as (client,send):
            res=await client.post("/v1",json={"action":"read"})
            assert set((await res.json())["allowed"])==set(drawers.ROUTES)
            for payload in [{"action":"unlock"}, {"action":"warm","device_id":"other"}, {"action":"location"}]:
                assert (await client.post("/v1",json=payload)).status in (400,403)
            send.assert_not_awaited()
            response=await client.post("/v1",json={"action":action})
            assert await response.json()=={"accepted":True,"result":"unverified"}
            assert send.await_args_list==[update,call("kia_uvo",name,{"device_id":"fixture",**args},blocking=True)]
            assert (await client.post("/v1",json={"action":action})).status==429
    async with fixture([ConnectionResetError(),None,None]) as (client,send):
        response=await client.post("/v1",json={"action":"lock"})
        assert (await response.json())["accepted"]
        assert send.await_args_list==[update,update,call("kia_uvo","lock",{"device_id":"fixture"},blocking=True)]
    async with fixture([ConnectionResetError(),ConnectionResetError()]) as (client,send):
        response=await client.post("/v1",json={"action":"warm"})
        assert await response.json()=={"accepted":False,"result":"notSent"}
        assert send.await_args_list==[update,update]
    async with fixture([None,ConnectionResetError()]) as (client,send):
        response=await client.post("/v1",json={"action":"warm"})
        assert await response.json()=={"accepted":False,"result":"interrupted"}
        assert send.await_count==2 and send.await_args_list[0]==update
    async with fixture() as (client,send):
        assert (await client.post("/v1",json={"action":"refresh"})).status==200
        assert (await client.post("/v1",json={"action":"refresh"})).status==429
        assert send.await_args_list==[update]
    now=datetime.now(timezone.utc)
    earlier=now-timedelta(minutes=10)
    before={"updated":earlier.isoformat(),"climate":"off","lock":"locked"}
    after={"updated":now.isoformat(),"climate":"on","lock":"locked"}
    observe=lambda action,snapshot:drawers._observation(action,before,snapshot,now.timestamp())
    assert observe("warm",after)=="observed"
    assert observe("lock",after)=="already"
    assert observe("stop",after)=="unverified"
    assert observe("lock",before)=="unverified"
    assert observe("warm",dict(after,updated=(earlier+timedelta(seconds=10)).isoformat()))=="unverified"
    print("Passed all four actions, preflight recovery, no command replay, refresh, limits and freshness checks.")

asyncio.run(check())
