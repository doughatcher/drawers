"""Outbound-only receiver for the existing Bazzite TV controls."""
import hashlib
import http.client
import json
import os
from pathlib import Path
import secrets
import signal
import ssl
import subprocess
import sys
import time
import uuid

ROOT = Path(__file__).resolve().parent
TOKEN = ROOT / "worker.key"
UV = "/home/linuxbrew/.linuxbrew/bin/uv"
SCRIPTS = Path.home() / "repos/bazzite/scripts/tv-control"
PAUSE = [UV, "run", "--offline", "--script", str(SCRIPTS / "atv.py"), "pause"]
SELECT = str(SCRIPTS / "tv-switch.sh")
COMMANDS = {
    "steam": [SELECT, "hdmi2"],
    "nintendo": [SELECT, "hdmi3"],
    "hdmi1": [SELECT, "hdmi1"],
    "tvOff": [UV, "run", "--offline", "--script", str(SCRIPTS / "tv.py"), "off"],
}

def perform(argv, timeout):
    with subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                          stderr=subprocess.DEVNULL, start_new_session=True) as process:
        try:
            return process.wait(timeout=timeout) == 0
        except subprocess.TimeoutExpired:
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            return False

def handle(data, run=perform):
    action = data["id"]
    job = str(uuid.UUID(data["job"]))
    success = False
    if action in COMMANDS and 0 < data["expires"] - time.time()*1000 <= 6000:
        try:
            if action != "hdmi1":
                run(PAUSE, 5)  # Match the original shortcut's best-effort pause.
            success = run(COMMANDS[action], 8)
        except OSError:
            pass
    return {"job": job, "ok": success}

def main():
    if sys.argv[1:] == ["--enroll"]:
        os.umask(0o077)
        if not TOKEN.exists():
            with TOKEN.open("x") as f:
                f.write(secrets.token_urlsafe(40))
        print(hashlib.sha256(TOKEN.read_bytes()).hexdigest())
        return
    if sys.argv[1:] == ["--check"]:
        for path in [UV, SELECT, SCRIPTS/"tv.py", SCRIPTS/"atv.py", "/usr/bin/adb"]:
            if not Path(path).is_file():
                raise SystemExit("Missing dependency")
        print("TV scripts present")
        return
    tls = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
    tls.load_verify_locations(cafile=str(ROOT/"server-public.pem"))
    host = os.environ["DRAWERS_HOST"]
    headers = {"Authorization": "Bearer "+TOKEN.read_text(), "Content-Type": "application/json"}
    def contact(receipt=None):
        conn = http.client.HTTPSConnection(host, 8443, context=tls, timeout=26)
        try:
            conn.request("POST" if receipt else "GET", "/v1/desktop",
                         json.dumps(receipt) if receipt else None, headers)
            response = conn.getresponse()
            if response.status == 204 or (receipt and response.status == 200):
                return None
            if response.status != 200:
                raise ValueError("Unavailable")
            return json.loads(response.read(512))
        finally:
            conn.close()
    while True:
        try:
            data = contact()
            if data:
                contact(handle(data))
        except (OSError, ValueError, KeyError, TypeError, http.client.HTTPException):
            time.sleep(3)

if __name__ == "__main__":
    main()
