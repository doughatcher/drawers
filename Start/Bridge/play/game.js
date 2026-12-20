const secret = location.hash.slice(1);
const area=document.getElementById('board'), statusLine=document.getElementById('state');
let busy=false, done=false, revision;
const tiles=Array.from({length:9},(_,i)=>{
  const b=document.createElement('button'); b.disabled=true;
  b.onclick=()=>update(i); area.appendChild(b); return b;
});
async function update(position){
  if(done||busy||document.hidden)return;
  busy=true;
  try{
    const r=await fetch('/board',{method:position===undefined?'GET':'POST',
      headers:{Authorization:'Bearer '+secret,'Content-Type':'application/json'},
      body:position===undefined?undefined:JSON.stringify({position,revision}),signal:AbortSignal.timeout(4500)});
    if(r.status===403){done=true;statusLine.textContent='Scan the new game code on your TV.';tiles.forEach(b=>b.disabled=true);return}
    if(!r.ok&&r.status!==409)throw Error();
    const game=await r.json();
    revision=game.revision;
    tiles.forEach((b,i)=>{
      b.textContent=game.cells[i]; b.dataset.mark=b.textContent;
      b.setAttribute('aria-label','Square '+(i+1)+', '+(b.textContent||'empty'));
      b.disabled=!!game.result || !!b.textContent || game.next!=='O';
    });
    statusLine.textContent=game.result==='draw'?'A draw!':game.result?game.result+' wins!':game.next==='O'?'Your turn':'Waiting for X';
  }catch{statusLine.textContent='Reconnecting…';tiles.forEach(b=>b.disabled=true)}
  finally{busy=false}
}
update();setInterval(()=>update(),900);document.addEventListener('visibilitychange',()=>update());
