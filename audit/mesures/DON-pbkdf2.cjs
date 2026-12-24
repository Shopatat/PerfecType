const { chromium } = require('playwright'), http=require('http'),fs=require('fs'),path=require('path');
(async()=>{const s=http.createServer((q,r)=>{let p=path.join('/tmp/DON',q.url.split('?')[0]);if(p.endsWith('/'))p+='index.html';try{r.setHeader('content-type',{'.js':'text/javascript','.mjs':'text/javascript','.html':'text/html','.css':'text/css'}[path.extname(p)]||'application/octet-stream');r.end(fs.readFileSync(p))}catch{r.statusCode=404;r.end()}}).listen(18473);
const b=await chromium.launch(),p=await b.newPage();await p.goto('http://localhost:18473/confid.html').catch(()=>{});
const c=await p.context().newCDPSession(p);
for(const rate of [1,4,6]){await c.send('Emulation.setCPUThrottlingRate',{rate});
const r=await p.evaluate(async()=>{const m=await import('/js/synchro.js');await m.deriver('chauffe');const l=[];for(let i=0;i<3;i++){const t=performance.now();await m.deriver('une phrase secrete assez longue');l.push(Math.round(performance.now()-t))}
const k=(await m.deriver('x')).cle,txt='a'.repeat(180000);const t=performance.now();const e=await m.chiffrer(k,txt);await m.dechiffrer(k,e);const t2=performance.now()-t;
return {l,chiffre180Ko:Math.round(t2)}});console.log('CPU x'+rate,JSON.stringify(r));}
const t=await p.evaluate(async()=>{const m=await import('/js/synchro.js');let n=0,go=true;const max={v:0};let d=performance.now();const h=setInterval(()=>{const x=performance.now();max.v=Math.max(max.v,x-d);d=x},16);await new Promise(r=>setTimeout(r,200));await m.deriver('abcdefghijkl');await new Promise(r=>setTimeout(r,200));clearInterval(h);return Math.round(max.v)});console.log('gel le plus long (x6) ms',t);
await b.close();s.close()})()
