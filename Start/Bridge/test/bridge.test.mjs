import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import {randomUUID} from 'node:crypto';
import {once} from 'node:events';
import {makeBridge,makeGuest} from '../app.mjs';
import {digest,menuStore,validate,writeAtomic} from '../menu.mjs';
import {gameRoom} from '../game.mjs';
import {providers} from '../providers.mjs';

const baseMenu=JSON.parse(fs.readFileSync(new URL('../menu.json',import.meta.url)));
async function start(t,app){
  const server=app.listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(()=>server.close());
  return async (route,token,body,extra={})=>fetch('http://127.0.0.1:'+server.address().port+route,{
    method:body?'POST':'GET',body:body?JSON.stringify(body):undefined,
    headers:{'Content-Type':'application/json',...(token?{authorization:'Bearer '+token}:{}),...extra}});
}
async function setup(t){
  let ms=1;
  const a=randomUUID(),b=randomUUID(),permissions={devices:{[digest(a)]:['warm','cool','lock','game','refresh'],[digest(b)]:['refresh']}};
  const fired=[];
  const device={read:async()=>({allowed:['warm','cool','desktop'],source:'test',status:null}),send:async id=>{fired.push(id)}};
  const game=gameRoom('http://home.test',()=>ms);
  const app=makeBridge({menu:()=>({menu:baseMenu}),access:()=>permissions,game,providers:device,now:()=>ms});
  return {call:await start(t,app),a,b,permissions,fired,device,game,tick:()=>ms+=31000};
}

test('access and availability are independent from menu contents',async t=>{
  const {a,b,call,permissions}=await setup(t);
  assert.equal((await call('/v1/drawer')).status,401);
  assert.equal((await call('/v1/drawer',randomUUID())).status,403);
  const data=await (await call('/v1/drawer',a)).json();
  assert.deepEqual(data.car,['warm','cool']);
  assert.deepEqual(data.groups,[{title:'Together',items:['game','refresh']}]);
  assert.equal((await call('/v1/game',b)).status,403);
  for(const id of ['lock','desktop','unlock','find','__proto__','constructor','https://example.org/']){
    assert.ok([400,403].includes((await call('/v1/action',a,{id})).status));
  }
  delete permissions.devices[digest(a)];
  assert.equal((await call('/v1/drawer',a)).status,403);
});
test('preparing is inert, confirmations expire and cannot cross actions or devices',async t=>{
  const {a,b,call,fired,tick}=await setup(t);
  const {confirmation}=await (await call('/v1/action',a,{id:'warm'})).json();
  assert.equal((await call('/v1/action',b,{id:'warm',confirmation})).status,403);
  assert.equal((await call('/v1/action',a,{id:'cool',confirmation})).status,409);
  tick();
  assert.equal((await call('/v1/action',a,{id:'warm',confirmation})).status,409);
  assert.deepEqual(fired,[]);
});
test('double press sends one request and cooldown covers all car tiles',async t=>{
  const {a,call,fired}=await setup(t);
  const {confirmation}=await (await call('/v1/action',a,{id:'warm'})).json();
  const send=()=>call('/v1/action',a,{id:'warm',confirmation});
  const responses=await Promise.all([send(),send()]);
  assert.deepEqual(responses.map(r=>r.status).sort(),[200,409]);
  const next=await (await call('/v1/action',a,{id:'cool'})).json();
  assert.equal((await call('/v1/action',a,{id:'cool',confirmation:next.confirmation})).status,429);
  assert.deepEqual(fired,['warm']);
});
test('failed delivery cannot be replayed',async t=>{
  const {a,call,device}=await setup(t);
  device.send=async()=>{throw Error('unreachable')};
  const {confirmation}=await (await call('/v1/action',a,{id:'warm'})).json();
  const send=()=>call('/v1/action',a,{id:'warm',confirmation});
  assert.equal((await send()).status,502);
  assert.equal((await send()).status,409);
});
test('layout validation, history and recovery after a wipe',t=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'drawers-'));
  t.after(()=>fs.rmSync(dir,{recursive:true}));
  const file=path.join(dir,'menu.json');
  writeAtomic(file,baseMenu);
  const get=menuStore(dir);
  assert.equal(get().previous,false);
  writeAtomic(file,{...baseMenu,title:'Family'});
  assert.equal(get().menu.title,'Family');
  writeAtomic(file,{...baseMenu,url:'https://elsewhere.invalid'});
  assert.equal(get().previous,true);
  fs.unlinkSync(file);
  assert.equal(menuStore(dir)().menu.title,'Family');
  assert.throws(()=>validate({...baseMenu,car:['unlock']}));
  assert.throws(()=>validate({...baseMenu,groups:[{title:'New',items:['refresh','warm']}]}));
});
test('a separate connection only calls its configured HTTPS route',async t=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'drawers-'));
  t.after(()=>fs.rmSync(dir,{recursive:true}));
  fs.mkdirSync(path.join(dir,'private'));
  const config=path.join(dir,'private','connections.json');
  writeAtomic(config,{hdmi1:{url:'https://display.test/input',token:'fixture',body:{input:1}}});
  const p=providers(dir,async(url,options)=>{
    assert.equal(url,'https://display.test/input');
    assert.equal(options.redirect,'error');
    assert.equal(options.body,'{"input":1}');
    return new Response(null,{status:204});
  });
  assert.deepEqual((await p.read()).allowed,['hdmi1']);
  await p.send('hdmi1');
  await assert.rejects(()=>p.send('desktop'));
  writeAtomic(config,{hdmi1:{url:'http://display.test/',token:'fixture'}});
  assert.throws(()=>providers(dir));
});
test('game revisions reject conflicts and detect a win, resetting expires old invitation',()=>{
  const g=gameRoom('http://test');
  const initial=g.read(true),token=initial.join.split('#')[1];
  assert.equal(g.canJoin(token),true);
  const move=(position,tv=true,revision=g.read().revision)=>g.move({position,revision},tv);
  assert.equal(move(0,false),false);
  assert.equal(move(0),true);
  assert.equal(move(2,false,initial.revision),false);
  assert.equal(move(0),false);
  assert.ok(move(3,false)&&move(1)&&move(4,false)&&move(2));
  assert.equal(g.read().result,'X');
  assert.equal(move(5),false);
  assert.ok(move(-1));
  assert.equal(g.canJoin(token),false);
});
test('guest app cannot reach controls or authorize itself as the TV',async t=>{
  const {a,call,game}=await setup(t);
  const guest=makeGuest(game,path.resolve('play'),'http://home.test');
  // Keep the Host validation used in production and deliver requests via a local test proxy.
  const wrapper=(req,res)=>{req.headers.host='home.test';guest(req,res)};
  const http=await import('node:http');
  const g=await start(t,http.createServer(wrapper));
  const token=game.read(true).join.split('#')[1];
  assert.equal((await g('/v1/action',token,{id:'warm'})).status,404);
  assert.equal((await g('/board',a)).status,403);
  assert.equal((await call('/v1/drawer',token)).status,403);
  assert.equal((await g('/board',token)).status,200);
  assert.equal((await g('/board',token,null,{origin:'https://foreign.invalid'})).status,403);
});

test('publisher can edit and recover menus but can neither read devices nor execute',async t=>{
  const dir=fs.mkdtempSync(path.join(os.tmpdir(),'drawers-'));
  t.after(()=>fs.rmSync(dir,{recursive:true}));
  const store=menuStore(dir);
  store.publish(baseMenu);
  const tv=randomUUID(),writer=randomUUID();
  const access=()=>({devices:{[digest(tv)]:['refresh'],[digest(writer)]:['publish']}});
  const call=await start(t,makeBridge({access,menu:store}));
  assert.equal((await call('/v1/menu',tv,baseMenu)).status,403);
  assert.equal((await call('/v1/menu',writer,{...baseMenu,command:'x'})).status,422);
  assert.equal((await call('/v1/menu',writer,{...baseMenu,title:'Night'})).status,200);
  assert.deepEqual((await (await call('/v1/menu',writer)).json()).history.map(x=>x.title),['Night','Drawers']);
  assert.equal((await call('/v1/drawer',writer)).status,403);
  assert.equal((await call('/v1/action',writer,{id:'lock'})).status,403);
});
import {inputRelay} from '../desktop.mjs';

test('TV selects an input exactly once, worker cannot access the menu, vehicle or board',async t=>{
  const tv=randomUUID(),worker=randomUUID(),writer=randomUUID();
  const devices={[digest(tv)]:['nintendo','refresh'],[digest(worker)]:['inputWorker'],[digest(writer)]:['publish']};
  const desktop=inputRelay(2000);
  const call=await start(t,makeBridge({access:()=>({devices}),menu:()=>({menu:baseMenu}),desktop,
    providers:{read:async()=>({source:'test',status:null,allowed:[]})}}));
  for(const path of ['/v1/menu','/v1/drawer','/v1/game','/v1/action']){
    assert.equal((await call(path,worker)).status,403);
  }
  for(const token of [tv,writer]) {
    assert.equal((await call('/v1/desktop',token)).status,403);
    for(const route of ['/v1/desktop/','/v1/DESKTOP']) assert.notEqual((await call(route,token)).status,200);
  }
  assert.equal((await call('/v1/action',tv,{id:'nintendo'})).status,403);
  const pending=call('/v1/desktop',worker);
  for(let i=0;i<20 && !desktop.online();i++)await new Promise(r=>setTimeout(r,5));
  const {confirmation}=await (await call('/v1/action',tv,{id:'nintendo'})).json();
  assert.ok(confirmation);
  const press=()=>call('/v1/action',tv,{id:'nintendo',confirmation});
  const ack=press();
  const job=await (await pending).json();
  assert.equal(job.id,'nintendo');
  assert.equal((await press()).status,409);
  const complete=()=>call('/v1/desktop',worker,{job:job.job,ok:true});
  assert.equal((await complete()).status,200);
  assert.equal((await complete()).status,409);
  assert.equal((await ack).status,200);
  assert.equal(desktop.online(),false);
});
test('expired and revoked input requests never replay',async()=>{
  const relay=inputRelay(15),res={once(){},json(){},destroyed:false};
  relay.wait('first',res);
  await assert.rejects(relay.send('steam',()=>false));
  await assert.rejects(relay.send('reboot',()=>true));
  await assert.rejects(relay.send('steam',()=>true),/Timeout/);
  assert.equal(relay.online(),false);
  await assert.rejects(relay.send('steam',()=>true));
});

test('slow vehicle sends return immediately, survive 19s, never replay and remain private',async t=>{
  const {call,a,b,fired,tick,device}=await setup(t);
  let finish;
  device.send=id=>new Promise(resolve=>{fired.push(id);finish=resolve});
  const prepare=async()=> (await (await call('/v1/action',a,{id:'warm'})).json()).confirmation;
  const send=confirmation=>call('/v1/action',a,{id:'warm',confirmation,track:true});
  const key=await prepare();
  const started=await send(key);
  assert.equal(started.status,202);
  const op=(await started.json()).vehicleRequest;
  assert.equal(op.phase,'pending');
  tick();
  const read=async who=>(await (await call('/v1/drawer',who)).json()).vehicleRequest;
  assert.equal(await read(b),undefined);
  assert.deepEqual(await read(a),op);
  assert.equal((await send(key)).status,409);
  assert.equal((await send(await prepare())).status,429);
  assert.equal((await call('/v1/refresh',a,{})).status,429);
  finish('observed');
  assert.deepEqual(await read(a),{...op,phase:'observed'});
  assert.deepEqual(fired,['warm']);
  for(let i=0;i<10;i++)tick();
  assert.equal(await read(a),undefined);
});
test('connection failure before versus after submission and explicit refresh',async t=>{
  const {call,a,tick,device}=await setup(t);
  for(const outcome of ['notSent','interrupted','already','unverified','thrown']){
    device.send=async()=>{if(outcome==='thrown')throw Error('offline');return outcome};
    const {confirmation}=await (await call('/v1/action',a,{id:'cool'})).json();
    const response=await call('/v1/action',a,{id:'cool',confirmation,track:true});
    assert.equal(response.status,202);
    const state=await (await call('/v1/drawer',a)).json();
    assert.equal(state.vehicleRequest.phase,outcome==='thrown'?'interrupted':outcome);
    tick();
  }
  device.refresh=async()=>true;
  assert.equal((await call('/v1/refresh',a,{})).status,200);
  device.refresh=async()=>false;
  assert.equal((await call('/v1/refresh',a,{})).status,429);
});
test('camera requires a separate grant and never accepts a client-selected camera',async t=>{
  const {a,b,call,permissions,device}=await setup(t);
  let requests=0;
  device.frame=async(...args)=>{requests++;assert.deepEqual(args,[]);return Buffer.from([255,216,255,217])};
  assert.equal((await call('/v1/doorbell',a)).status,403);
  permissions.devices[digest(a)].push('doorbell');
  assert.equal((await call('/v1/doorbell',b)).status,403);
  assert.equal((await call('/v1/action',a,{id:'doorbell'})).status,400);
  const photo=await call('/v1/doorbell?camera=other',a);
  assert.equal(photo.status,200);
  assert.equal(photo.headers.get('content-type'),'image/jpeg');
  assert.equal(photo.headers.get('cache-control'),'no-store');
  assert.equal(requests,1);
});
