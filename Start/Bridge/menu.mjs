import { readFileSync, renameSync, writeFileSync, existsSync, statSync } from 'node:fs';
import { join } from 'node:path';
import { createHash } from 'node:crypto';

export const digest = text => createHash('sha256').update(text).digest('hex');
export const car = ['warm', 'cool', 'stop', 'lock'];
export const other = ['desktop','displays','steam','nintendo','hdmi1','tvOff','lights','sleep'];
export const actions = [...car,...other,'game','refresh'];
const validText = v => typeof v === 'string' && v.trim() && v.length <= 22 && !/[\p{C}]/u.test(v);
function fields(obj,keys){
  if (!obj || typeof obj !== 'object' || Object.keys(obj).some(k=>!keys.includes(k))) throw Error('Unexpected field');
}
export function validate(m) {
  fields(m,['version','title','car','groups']);
  if(m.version !== 1 || !validText(m.title) || !Array.isArray(m.car) || m.car.some(a=>!car.includes(a)) ||
     !Array.isArray(m.groups) || m.groups.length > 8) throw Error('Invalid menu');
  const seen = new Set(m.car);
  if(seen.size!==m.car.length) throw Error('Duplicate action');
  for (const g of m.groups) {
    fields(g,['title','items']);
    if(!validText(g.title) || !Array.isArray(g.items) || g.items.length<1 || g.items.length>6) throw Error('Invalid section');
    for (const id of g.items) {
      if(![...other,'game','refresh'].includes(id) || seen.has(id)) throw Error('Invalid action');
      seen.add(id);
    }
  }
  if(!seen.has('refresh')) throw Error('Keep the status tile');
  return m;
}
export function writeAtomic(file,object) {
  const staging = file + '.tmp';
  writeFileSync(staging,JSON.stringify(object,null,2)+'\n',{mode:0o600});
  renameSync(staging,file);
}
export function menuStore(dir) {
  const current=join(dir,'menu.json'), journal=join(dir,'history.json');
  let history=[];
  if(existsSync(journal)) history=JSON.parse(readFileSync(journal)).map(validate);
  let bad=false;
  const read = () => {
    try {
      if(statSync(current).size>16384) throw Error('Oversize menu');
      const m=validate(JSON.parse(readFileSync(current)));
      if(JSON.stringify(history[0])!==JSON.stringify(m)){
        const next=[m,...history].slice(0,20);
        writeAtomic(journal,next);
        history=next;
      }
      bad=false;
    } catch {
      if(!bad) console.warn('Menu unavailable or invalid. Keeping previous layout.');
      bad=true;
    }
    if(!history.length) throw Error('No valid menu');
    return {menu:history[0], previous:bad};
  };
  read.publish = candidate => {
    writeAtomic(current,validate(candidate));
    const snapshot=read();
    if(snapshot.previous)throw Error('Failed to save revision');
    return snapshot;
  };
  read.history = () => history;
  return read;
}
