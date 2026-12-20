"""Offline tests for the narrow Nest adapter against the installed HA version."""
from types import SimpleNamespace as Row
from custom_components.drawers_nest import select_doorbell
from homeassistant.components.nest.camera import NestWebRTCEntity, NestRTSPEntity
from homeassistant.components.camera.webrtc import WebRTCAnswer
from homeassistant.components import camera

def entry(name,platform="nest",model="Doorbell",disabled=None):
    return Row(platform=platform,device_id=model,entity_id=name,disabled_by=disabled)
devices=Row(async_get=lambda k:Row(model=k))
entries=[entry("camera.garage",model="Camera"),entry("camera.fake","generic"),
         entry("camera.unavailable",disabled="user"),entry("sensor.front")]
assert not select_doorbell(entries,devices)
entries.append(entry("camera.front_door"))
assert select_doorbell(entries,devices)=="camera.front_door"
entries.append(entry("camera.other"))
assert not select_doorbell(entries,devices)
assert WebRTCAnswer("fixture").answer=="fixture"
assert all([camera.get_camera_from_entity_id, NestWebRTCEntity.async_handle_async_webrtc_offer,
            NestWebRTCEntity.close_webrtc_session,NestRTSPEntity.stream_source])
print("Verified Nest signaling interfaces, single-doorbell selection and rejection of ambiguous cameras.")
