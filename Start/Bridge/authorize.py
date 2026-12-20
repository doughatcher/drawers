"""Run only on the host via a trusted admin channel. Input is a digest, never the device secret."""
import json, os, re, sys
from pathlib import Path

allowed={'warm','cool','stop','lock','refresh','game','desktop','displays','steam','nintendo','hdmi1','tvOff','lights','sleep'}
allowed.add('doorbell')
key=sys.stdin.read(70).strip()
if not re.fullmatch('[0-9a-f]{64}',key):
    raise SystemExit("A device fingerprint is required")
file=Path('../policy/access.json')
policy=json.loads(file.read_text())
items=sys.argv[1:]
if items==['revoke']:
    policy['devices'].pop(key,None)
elif items in (['publish'],['inputWorker']) or ('refresh' in items and set(items)<=allowed):
    policy['devices'][key]=items
else:
    raise SystemExit("Provide refresh plus allowed actions, or revoke")
tmp=file.with_suffix('.tmp')
os.umask(0o077)
tmp.write_text(json.dumps(policy))
os.chown(tmp,1000,1000)
os.replace(tmp,file)
print('Registered devices:',len(policy['devices']))
