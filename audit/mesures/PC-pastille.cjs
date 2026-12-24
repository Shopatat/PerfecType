const {chromium}=require('playwright');const fs=require('fs');
(async()=>{const b=await chromium.launch();const html=fs.readFileSync('/home/user/perfectype/appli-pc/pastille/pastille.html','utf8');
const fab=()=>{window.__TAURI__={core:{invoke:c=>{(window.appels=window.appels||[]).push([c,Math.round(performance.now())])}},event:{listen:(n,f)=>{window.ecoute=f;window.pret=performance.now()},emitTo(){}}}};
let p=await b.newPage();await p.addInitScript(fab);await p.route('**/*',r=>r.request().url().includes('google')?r.abort():r.fulfill({contentType:'text/html',body:html}));
await p.goto('http://x.test/');
console.log('message puis idle',await p.evaluate(async()=>{const w=ms=>new Promise(r=>setTimeout(r,ms));const pill=document.getElementById('pill');ecoute({payload:{etat:'thinking'}});await w(600);const t0=performance.now();ecoute({payload:{etat:'message',texte:'Claude est surchargé.'}});ecoute({payload:{etat:'idle'}});let vu=0;for(let i=0;i<40;i++){await w(16);if(+getComputedStyle(pill).opacity>.5)vu=performance.now()-t0}return {visibleMs:Math.round(vu),appels:window.appels}}));
p=await b.newPage();await p.addInitScript(fab);await p.route('**/*',async r=>{if(r.request().url().includes('google')){await new Promise(q=>setTimeout(q,6000));return r.abort().catch(()=>{})}r.fulfill({contentType:'text/html',body:html})});
await p.goto('http://x.test/',{waitUntil:'commit'});await p.waitForFunction(()=>window.pret,null,{timeout:20000});console.log('Google muet 6 s : pastille prête à',Math.round(await p.evaluate(()=>window.pret)),'ms');await b.close()})()
