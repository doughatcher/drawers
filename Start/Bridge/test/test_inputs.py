import sys
import time
from pathlib import Path
import unittest
import uuid
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from desktop import handle

class Inputs(unittest.TestCase):
    def dispatch(self, action, expires=4):
        calls = []
        data = dict(job=str(uuid.uuid4()), id=action, expires=(time.time()+expires)*1000)
        receipt = handle(data, lambda args, timeout: calls.append(args) or args[-1] != "pause")
        return receipt["ok"], [x[-1] for x in calls]
    def test_inputs(self):
        for name, last in (("nintendo","hdmi3"),("steam","hdmi2"),("tvOff","off")):
            self.assertEqual(self.dispatch(name), (True, ["pause", last]))
        self.assertEqual(self.dispatch("hdmi1"), (True, ["hdmi1"]))
    def test_no_other_actions(self):
        for action in ("displays","desktop","reboot","warm","steam; tvOff",""):
            self.assertEqual(self.dispatch(action), (False, []))
        self.assertEqual(self.dispatch("steam",-1), (False, []))

if __name__ == "__main__":
    unittest.main()
