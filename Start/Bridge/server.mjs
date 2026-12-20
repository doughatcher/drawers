import https from 'node:https';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { makeBridge,makeGuest } from './app.mjs';
import { menuStore } from './menu.mjs';
import { gameRoom } from './game.mjs';
import { providers } from './providers.mjs';
import { inputRelay } from './desktop.mjs';

const root=process.env.DRAWERS_ROOT||'/drawers';
const guest=process.env.GAME_ORIGIN;
const game=gameRoom(guest);
const menu=menuStore(root+'/data');
menu();
let lastRead=0;
function audit(event,value){
  if(event==='read'){
    if(Date.now()-lastRead<30000)return;
    lastRead=Date.now();
  }
  console.log(new Date().toISOString(),event,value);
}
const app=makeBridge({
  menu,game,audit,desktop:inputRelay(),providers:providers(root),
  access:()=>JSON.parse(readFileSync(root+'/policy/access.json'))
});
https.createServer({minVersion:'TLSv1.2',key:readFileSync(root+'/private/tls.key'),
  cert:readFileSync(root+'/private/tls.pem')},app).listen(8443,'0.0.0.0');
if(guest) makeGuest(game,fileURLToPath(new URL('./play/',import.meta.url)),guest).listen(8080,'0.0.0.0');
