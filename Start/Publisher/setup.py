"""Run from Start with a signed publisher binary, public DER pin and private LAN host as arguments."""
import json, os, plistlib, shutil, subprocess, sys
from pathlib import Path

if len(sys.argv)!=4:
    raise SystemExit("usage: setup.py BINARY SERVER-CERT.der HOST")
binary, cert, host=sys.argv[1:]
base=Path.home()/"Library"
home=base/"Application Support/Drawers/Publisher"
agent=base/"LaunchAgents/ltd.hatcher.drawers.publisher.plist"
cloud=base/"Mobile Documents/com~apple~CloudDocs"
folder=cloud/"Drawers"
menu=folder/"Living Room.json"
if not cloud.is_dir() or folder.is_symlink() or menu.is_symlink():
    raise SystemExit("Check the iCloud Drive folder.")
os.umask(0o077)
home.mkdir(parents=True,exist_ok=True)
folder.mkdir(exist_ok=True)
agent.parent.mkdir(parents=True,exist_ok=True)
app=home/"DrawersPublisher"
shutil.copy2(binary,app)
shutil.copyfile(cert,home/"server.der")
(home/"config.json").write_text(json.dumps({"host":host,"file":str(menu)}))
if not menu.exists():
    with menu.open("x") as f:
        f.write(Path("Bridge/menu.json").read_text())
with agent.open("wb") as f:
    plistlib.dump({"Label":agent.stem,"ProgramArguments":[str(app),"--sync"],
                   "RunAtLoad":True,"WatchPaths":[str(folder),str(menu)],"StartInterval":120,
                   "ThrottleInterval":4,"ProcessType":"Background"},f)
subprocess.run([app,"--check"],check=True,stdout=sys.stderr)
subprocess.run([app,"--enroll"],check=True)
