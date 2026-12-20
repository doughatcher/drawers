import {randomUUID} from 'node:crypto';

// Hand off directly to a waiting worker. No queued commands survive sleep or reconnect.
const inputs=['steam','nintendo','hdmi1','tvOff'];
export function inputRelay(timeout=17000) {
  let waiting,active;
  return {
    handles:id=>inputs.includes(id),
    online:()=>!!waiting || !!active,
    wait(device,res) {
      if(waiting || active) return res.sendStatus(409);
      const end=()=>{if(waiting?.res===res)waiting=null;clearTimeout(timer)};
      const timer=setTimeout(()=>{end();res.status(204).end()},18000);
      waiting={device,res,end};
      res.once('close',end);
    },
    async send(id,authorized) {
      if(!waiting || active || !inputs.includes(id) || !authorized(waiting.device)) throw Error('Unavailable');
      const {device,res,end}=waiting;
      end();
      if(res.destroyed) throw Error('Unavailable');
      const job=randomUUID();
      return new Promise((resolve,reject)=>{
        const timer=setTimeout(()=>{active=null;reject(Error('Timeout'))},timeout);
        active={device,job,finish(ok){
          clearTimeout(timer);
          active=null;
          if(ok===true)resolve();else reject(Error('Unconfirmed'));
        }};
        res.json({job,id,expires:Date.now()+4000});
      });
    },
    complete(device,body) {
      if(!active || active.device!==device || active.job!==body?.job || typeof body.ok!=='boolean') return false;
      active.finish(body.ok);
      return true;
    }
  };
}
