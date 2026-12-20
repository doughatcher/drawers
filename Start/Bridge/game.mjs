import { randomBytes,randomUUID } from 'node:crypto';
const lines=[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]];
export function gameRoom(browserOrigin,now=Date.now){
  let game, invitation, expires;
  function start(){
    game={ cells:Array(9).fill(''), next:'X', result:'', revision:randomUUID() };
    invitation=randomBytes(24).toString('base64url');
    expires=now()+2*3600_000;
  }
  start();
  return {
    read(tv=false) {
      if(tv && now()>=expires) start();
      return tv && browserOrigin ? {...game,join:browserOrigin+'/#'+invitation} : {...game};
    },
    canJoin(value){ return !!invitation && now()<expires && value===invitation; },
    move({position,revision},tv=false){
      if(revision!==game.revision || now()>=expires) return false;
      if(position===-1 && tv){start();return true}
      if(!Number.isInteger(position) || position<0 || position>8 || game.cells[position] || game.result ||
        (!tv && game.next!=='O')) return false;
      const cells=game.cells.slice(), mark=game.next;
      cells[position]=mark;
      const win=lines.some(line=>line.every(i=>cells[i]===mark));
      game={cells,next:mark==='X'?'O':'X',result:win?mark:cells.includes('')?'':'draw',revision:randomUUID()};
      return true;
    }
  };
}
