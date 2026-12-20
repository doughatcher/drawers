import { readFileSync, existsSync } from 'node:fs';
import { request as localRequest } from 'node:http';
import { join } from 'node:path';
import { car,other } from './menu.mjs';

// A private socket exists only between the Home Assistant component and this service.
// It exposes four fixed actions and a status read. No HA credentials leave HA.
function fromHome(socketPath, action) {
  return new Promise((resolve,reject)=>{
    const body=JSON.stringify({action});
    const req=localRequest({socketPath,path:'/v1',method:'POST',headers:{
      'content-type':'application/json','content-length':Buffer.byteLength(body)
    }},res=>{
      let data='';
      res.setEncoding('utf8');
      res.on('error',reject);
      res.on('data',c=>{data+=c;if(data.length>2048) req.destroy(Error('Invalid response'));});
      res.on('end',()=>{
        try {
          if(res.statusCode===429 || res.statusCode===403) {
            resolve({accepted:false,result:res.statusCode===429?'busy':'notSent'});
            return;
          }
          if(res.statusCode!==200) throw Error('Home rejected request');
          resolve(JSON.parse(data));
        } catch(e) {reject(e)}
      });
    });
    // The integration spends up to a minute polling the vehicle before refreshing HA.
    req.setTimeout(action==='read'?2500:action==='refresh'?9500:125000,()=>req.destroy(Error('Timed out')));
    req.on('error',reject);
    req.end(body);
  });
}
export function sanitize(input) {
  const states = (v,allowed)=>allowed.includes(v)?v:'unknown';
  const date=Date.parse(input.updated);
  return { climate:states(input.climate,['on','off']), engine:states(input.engine,['on','off']),
    lock:states(input.lock,['locked','unlocked']),
    updated:Number.isFinite(date)?new Date(date).toISOString():null };
}

export function providers(base,transport=fetch) {
  const socket=join(base,'home','actions.sock'), fallback=join(base,'status','snapshot.json');
  const file=join(base,'private','connections.json');
  // The operator owns these routes. Nothing in the menu or request supplies a destination or headers.
  const targets=existsSync(file)?JSON.parse(readFileSync(file)):{};
  for(const [id,t] of Object.entries(targets)) {
    if(!other.includes(id) || new URL(t.url).protocol!=='https:' || !t.token ||
       new URL(t.url).username || new URL(t.url).password) throw Error('Invalid fixed endpoint');
  }
  return {
    async frame(){
      const socketPath=join(base,'camera','video.sock');
      if(!existsSync(socketPath))return null;
      return new Promise((resolve,reject)=>{
        const req=localRequest({socketPath,path:'/front',method:'GET'},res=>{
          const parts=[];
          let bytes=0;
          res.on('error',reject);
          res.on('data',b=>{
            bytes+=b.length;
            if(bytes>900000)req.destroy(Error('Frame too large'));
            else parts.push(b);
          });
          res.on('end',()=>{
            if(res.statusCode===503)return resolve(null);
            const frame=Buffer.concat(parts);
            if(res.statusCode!==200 || res.headers['content-type']!=='image/jpeg' ||
               frame[0]!==255 || frame[1]!==216) return reject(Error('No picture'));
            resolve(frame);
          });
        });
        req.setTimeout(14500,()=>req.destroy(Error('No camera response')));
        req.on('error',reject);
        req.end();
      });
    },
    async read(){
      const allowed=Object.keys(targets);
      if(existsSync(socket)) {
        try {
          const data=await fromHome(socket,'read');
          return {status:sanitize(data),allowed:[...allowed,...car.filter(id=>data.allowed.includes(id))],source:'Home Assistant'};
        } catch { /* A stale socket at startup must never enable commands. */ }
      }
      try {
        const data=JSON.parse(readFileSync(fallback,'utf8'));
        if(Math.abs(Date.now()-data.collected)<100000) return {status:sanitize(data),allowed,source:'Home Assistant history'};
      } catch {}
      return {status:null,allowed,source:'Offline'};
    },
    async refresh(){
      const data=await fromHome(socket,'refresh');
      if(data.result==='busy') return false;
      if(!data.allowed) throw Error('No vehicle update');
      return true;
    },
    async send(id){
      if(car.includes(id)){
        const response=await fromHome(socket,id);
        if(response.accepted===false && ['notSent','busy','interrupted'].includes(response.result)) return response.result;
        if(response.accepted!==true) throw Error('Not accepted');
        return ['observed','already'].includes(response.result)?response.result:'unverified';
      }
      if(!Object.hasOwn(targets,id)) throw Error('No route');
      const t=targets[id];
      const res=await transport(t.url,{method:'POST',redirect:'error',signal:AbortSignal.timeout(8000),
        headers:{'content-type':'application/json',authorization:'Bearer '+t.token},body:JSON.stringify(t.body??{})});
      await res.body?.cancel();
      if(!res.ok) throw Error('Remote unavailable');
    }
  };
}
