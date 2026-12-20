import express from 'express';
import { randomUUID } from 'node:crypto';
import { digest,actions } from './menu.mjs';

const labels = {
  warm:'Warm the Tucson',cool:'Cool the Tucson',stop:'Stop climate',lock:'Lock the Tucson',
  steam:'Switch to Steam',nintendo:'Switch to Nintendo Switch',
  tvOff:'Turn TV off',hdmi1:'Switch to HDMI 1',desktop:'Activate Desktop Mode',
  displays:'Toggle displays',lights:'Turn lights off',sleep:'Set sleep lighting'
};

function base(){
  const app=express();
  app.enable('case sensitive routing');
  app.enable('strict routing');
  app.disable('x-powered-by');
  let counts=new Map(),minute=0;
  app.use((req,res,next)=>{
    res.set({'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',
      'X-Frame-Options':'DENY','Content-Security-Policy':"default-src 'self'; frame-ancestors 'none'; base-uri 'none'"});
    const time=Math.floor(Date.now()/60000);
    if(time!==minute){minute=time;counts.clear()}
    const camera=req.path==='/v1/doorbell';
    const key=(camera?'video:':'app:')+req.ip;
    const n=(counts.get(key)||0)+1;
    counts.set(key,n);
    if(n>(camera?540:260)) return res.sendStatus(429);
    if(req.method==='POST' && !req.is('application/json')) return res.sendStatus(415);
    next();
  });
  app.use(express.json({limit:1024}));
  return app;
}
function finish(app){
  app.use((_req,res)=>res.sendStatus(404));
  app.use((_err,_req,res,_next)=>res.status(503).json({error:'Unavailable'}));
  return app;
}
function bearer(req){
  return /^Bearer ([a-zA-Z0-9_-]{32,100})$/.exec(req.get('authorization')||'')?.[1];
}
export function makeBridge({access,menu,providers,game,desktop,now=Date.now,audit=()=>{}}){
  const app=base(),pending=new Map(),cooldown=new Map(),busy=new Set();
  const receipts=new Map();
  app.use((req,res,next)=>{
    const token=bearer(req);
    if(!token) return res.sendStatus(401);
    const device=digest(token),permissions=access().devices[device];
    if(!Array.isArray(permissions)) return res.sendStatus(403);
    if(req.path==='/v1/desktop'){
      if(!desktop || !permissions.includes('inputWorker')) return res.sendStatus(403);
    } else if(permissions.includes('inputWorker')) return res.sendStatus(403);
    if(req.path==='/v1/menu'){
      if(!permissions.includes('publish'))return res.sendStatus(403);
    } else if(permissions.includes('publish')) return res.sendStatus(403);
    res.locals.device=device;
    res.locals.permissions=permissions;
    next();
  });
  app.get('/v1/desktop',(_req,res)=>desktop.wait(res.locals.device,res));
  app.post('/v1/desktop',(req,res)=>res.sendStatus(desktop.complete(res.locals.device,req.body)?200:409));
  app.get('/v1/menu',(_req,res)=>res.json({history:menu.history()}));
  app.post('/v1/menu',(req,res)=>{
    try {
      const state=menu.publish(req.body);
      audit('menu','published');
      res.json({saved:!state.previous});
    } catch {res.sendStatus(422)}
  });
  async function layout(res){
    const {menu:m,previous}=menu();
    const {status,allowed,source}=await providers.read();
    const can=id=>res.locals.permissions.includes(id) && (['refresh','game'].includes(id) ||
      (desktop?.handles(id) ? desktop.online() : allowed.includes(id)));
    const last=receipts.get(res.locals.device);
    const vehicleRequest=last && last.expires>now() && res.locals.permissions.includes(last.operation.id)
      ? last.operation : undefined;
    return {title:m.title,previous,car:m.car.filter(can),vehicleRequest,
      groups:m.groups.map(g=>({...g,items:g.items.filter(can)})).filter(g=>g.items.length),
      status:can('refresh')?status:null,source:can('refresh')?source:'Offline'};
  }
  app.get('/v1/drawer',async(req,res)=>{
    const data=await layout(res);
    audit('read',data.source);
    res.json(data);
  });
  app.post('/v1/refresh',async(_req,res)=>{
    if(!res.locals.permissions.includes('refresh')) return res.sendStatus(403);
    if(busy.has('vehicle')) return res.sendStatus(429);
    try {
      if(!await providers.refresh()) return res.sendStatus(429);
      res.json(await layout(res));
    } catch {res.sendStatus(503)}
  });
  app.get('/v1/doorbell',async(_req,res)=>{
    if(!res.locals.permissions.includes('doorbell'))return res.sendStatus(403);
    try {
      const frame=await providers.frame();
      if(!frame)return res.sendStatus(503);
      res.type('image/jpeg').send(frame);
    }catch{res.sendStatus(502)}
  });
  app.post('/v1/action',async(req,res)=>{
    const {id,confirmation}=req.body||{},device=res.locals.device;
    if(!actions.includes(id)||!Object.hasOwn(labels,id)) return res.sendStatus(400);
    const page=await layout(res);
    if(![...page.car,...page.groups.flatMap(g=>g.items)].includes(id)) return res.sendStatus(403);
    if(confirmation===undefined){
      const key=randomUUID();
      pending.set(device,{key,id,until:now()+30000});
      audit('review',id);
      return res.json({confirmation:key,title:labels[id],expiresIn:30});
    }
    const p=pending.get(device);
    if(!p || p.key!==confirmation || p.id!==id || p.until<=now()) return res.sendStatus(409);
    pending.delete(device);
    const lane=page.car.includes(id)?'vehicle':desktop?.handles(id)?'inputs':id;
    if(busy.has(lane)||(cooldown.get(lane)||0)>now()) return res.sendStatus(429);
    busy.add(lane);
    // Only the confirming device can read its receipt. The action runs once even
    // if the TV disconnects before the first acknowledgement comes back.
    const tracked=lane==='vehicle' && req.body.track===true;
    const operation={id,reference:randomUUID(),phase:'pending'};
    if(tracked) {
      for(const [k,r] of receipts) if(r.expires<=now()) receipts.delete(k);
      receipts.set(device,{operation,expires:now()+300000});
      res.status(202).json({accepted:false,vehicleRequest:operation});
    }
    try{
      audit('requested',id);
      if(desktop?.handles(id)) await desktop.send(id,key=>access().devices[key]?.includes('inputWorker'));
      else operation.phase=await providers.send(id) || 'unverified';
      if(tracked) {audit(operation.phase,id);return}
      if(['notSent','busy','interrupted'].includes(operation.phase)) throw Error('Not accepted');
      audit('accepted',id);
      res.json({accepted:true});
    } catch {
      operation.phase='interrupted';
      audit('uncertain',id);
      if(tracked)return;
      res.status(502).json({error:'Could not confirm delivery.'});
    } finally {
      cooldown.set(lane,now()+(lane==='vehicle'?15000:3000));busy.delete(lane);
    }
  });
  app.all('/v1/game',(req,res)=>{
    if(!res.locals.permissions.includes('game') || !menu().menu.groups.some(g=>g.items.includes('game'))) return res.sendStatus(403);
    if(req.method==='POST'){
      if(!game.move(req.body||{},true)) return res.status(409).json(game.read(true));
      audit('board','move');
    } else if(req.method!=='GET') return res.sendStatus(405);
    res.json(game.read(true));
  });
  return finish(app);
}

// A separate listener serves only the disposable game. It cannot access the control API.
export function makeGuest(game,folder,origin){
  const app=base();
  app.use((req,res,next)=>{
    if(req.get('host')!==new URL(origin).host || (req.get('origin') && req.get('origin')!==origin)) return res.sendStatus(403);
    next();
  });
  app.use(express.static(folder,{dotfiles:'deny',redirect:false}));
  app.all('/board',(req,res)=>{
    if(!game.canJoin(bearer(req))) return res.sendStatus(403);
    if(req.method==='POST'){
      if(!game.move(req.body||{},false))return res.status(409).json(game.read());
    } else if(req.method!=='GET') return res.sendStatus(405);
    res.json(game.read());
  });
  return finish(app);
}
