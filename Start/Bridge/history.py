"""Optional read-only status fallback. This worker has no network and no Home Assistant credentials."""
import datetime as dt
import json
import os
import sqlite3
import time

COLUMNS = {'engine':'binary_sensor.2025_tucson_engine', 'lock':'lock.2025_tucson_door_lock',
           'climate':'switch.2025_tucson_climate', 'updated':'sensor.2025_tucson_last_updated_at'}

def sample():
    db = sqlite3.connect('file:/history/ha.db?mode=ro', uri=True, timeout=1)
    try:
        row = {}
        db.execute('PRAGMA query_only = ON')
        db.execute('BEGIN')
        for name, entity in COLUMNS.items():
            data = db.execute('''SELECT state FROM states WHERE metadata_id =
                (SELECT metadata_id FROM states_meta WHERE entity_id=?) ORDER BY state_id DESC LIMIT 1''', (entity,)).fetchone()
            value = data[0] if data else None
            if name == 'updated':
                try:
                    row[name] = dt.datetime.fromisoformat(value).isoformat()
                except (ValueError, TypeError):
                    row[name] = None
            elif value in ('on','off','locked','unlocked'):
                row[name] = value
    finally:
        db.close()
    row['collected'] = int(time.time()*1000)
    with open('/status/current.tmp','w') as f:
        json.dump(row, f)
    os.replace('/status/current.tmp','/status/snapshot.json')

if __name__ == '__main__':
    while True:
        try:
            sample()
        except (sqlite3.Error, OSError):
            print('History is temporarily unavailable', flush=True)
        time.sleep(30)
