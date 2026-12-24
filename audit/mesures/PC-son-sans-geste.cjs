const {chromium}=require('playwright');const http=require('http');
const page=`<title>-</title><script>(async()=>{const w=ms=>new Promise(r=>setTimeout(r,ms));const o={active:navigator.userActivation.hasBeenActive};
let a=new AudioContext();await w(400);o.sansMicro=a.state;a.resume().catch(()=>{});await w(300);o.apresResume=a.state;
const f=await navigator.mediaDevices.getUserMedia({audio:true});let c=new AudioContext();const an=c.createAnalyser();c.createMediaStreamSource(f).connect(an);
await w(300);let m=0;for(let i=0;i<20;i++){const d=new Uint8Array(an.frequencyBinCount);an.getByteTimeDomainData(d);for(const v of d)m=Math.max(m,Math.abs(v-128));await w(60)}
o.avecMicro=c.state;o.max=m;o.ancien=a.state;a.resume().catch(()=>{});await w(300);o.ancienResumePendantMicro=a.state;document.title=JSON.stringify(o)})()</script>`;
(async()=>{const s=http.createServer((q,r)=>{r.setHeader('content-type','text/html');r.end(page)}).listen(8124);
const ua='--disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection,CalculateNativeWinOcclusion';
for(const [nom,headless,extra] of [['defaut avec fenetre',false,[]],['politique bureau explicite',true,['--autoplay-policy=document-user-activation-required']],['avec argument wry',false,['--autoplay-policy=no-user-gesture-required']]]){
try{const b=await chromium.launch({channel:'chromium',headless,args:['--use-fake-device-for-media-stream','--use-fake-ui-for-media-stream',...extra]});
const p=await b.newPage();await p.goto('http://localhost:8124');await new Promise(r=>setTimeout(r,4500));console.log(nom,await p.title());await b.close()}catch(e){console.log(nom,String(e).slice(0,300))}}s.close()})()
