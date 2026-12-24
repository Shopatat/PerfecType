// Deux appareils simulés avec la vraie page (faux Capacitor, faux relais en mémoire). Lancer : NODE_PATH=$(npm root -g) node DON-appareils.cjs
const { chromium } = require('playwright'),http=require('http'),fs=require('fs'),path=require('path');
const T={'.js':'text/javascript','.mjs':'text/javascript','.html':'text/html','.css':'text/css','.json':'application/json'};
let bloc=null,puts=0,gets=0,lent=false;
(async()=>{const s=http.createServer((q,r)=>{const u=q.url.split('?')[0];let p=path.join('/tmp/DON',u);if(p.endsWith('/'))p+='index.html';try{const c=fs.readFileSync(p);r.setHeader('content-type',T[path.extname(p)]||'application/octet-stream');r.end(c)}catch{r.statusCode=404;r.end()}}).listen(18474);
const b=await chromium.launch();
const app=async(ls)=>{const c=await b.newContext();await c.addInitScript(ls=>{window.Capacitor={isNativePlatform:()=>true,getPlatform:()=>'ios',nativePromise:async(p,m)=>m==='historique'?{dictees:[]}:m==='motsAppris'?{mots:[]}:{}};if(!localStorage.getItem('pt-onb')){localStorage.setItem('pt-onb','true');for(const k in ls)localStorage.setItem('pt-'+k,JSON.stringify(ls[k]))}},ls);
 await c.route('**/relais.json',r=>r.fulfill({json:{url:'https://faux.relais'}}));
 await c.route('https://faux.relais/**',async r=>{const q=r.request(),h={'access-control-allow-origin':'*','access-control-allow-headers':'*','access-control-allow-methods':'*'};if(q.method()==='OPTIONS')return r.fulfill({status:204,headers:h});if(q.method()==='PUT'){bloc=q.postDataBuffer();puts++;return r.fulfill({status:204,headers:h})}gets++;return bloc?r.fulfill({status:200,headers:h,body:bloc}):r.fulfill({status:204,headers:h})});
 const p=await c.newPage();p.on('pageerror',e=>console.log('erreur page',e.message));await p.goto('http://localhost:18474/index.html');await p.waitForTimeout(1200);return p};
const lire=(p,k)=>p.evaluate(k=>JSON.parse(localStorage.getItem('pt-'+k)),k);
const activer=p=>p.evaluate(async()=>{document.getElementById('synchroPhrase').value='phrase secrete de test';await document.getElementById('synchroActiver').onclick()});
const sync=p=>p.evaluate(async()=>{await document.getElementById('synchroMaintenant').onclick()});
const N=Date.now(),H=(id,d,x={})=>({id,t:'texte '+id,raw:'r',mode:'dicter',d,pin:false,...x});
const A=await app({dico:[{w:'Vieux',t:N-9e6},{w:'Garde',t:N-9e6}],hist:[H('ancien',N-9e6)],settings:{infos:'Signature longue tapée sur iPhone',autoV1:true,sonnetV1:true}});
const B=await app({settings:{infos:'ancienne note PC',autoV1:true,sonnetV1:true}});
await activer(A);await activer(B);await sync(A);
console.log('1. Mes infos sans date des deux côtés -> A :',(await lire(A,'settings')).infos,'| B :',(await lire(B,'settings')).infos);
// sauvegarde de A, puis effacement, puis restauration par le vrai bouton
const data={};for(const k of ['dico','hist'])data[k]=await lire(A,k);
await A.evaluate(()=>{document.querySelector('#words .word button').click()});
await A.evaluate(()=>{const d=document.querySelector('#hlist')});
await B.evaluate(()=>{});
await sync(A);await sync(B);
console.log('2. mot effacé, dico A',(await lire(A,'dico')).map(x=>x.w),'B',(await lire(B,'dico')).map(x=>x.w));
await B.evaluate(()=>{document.getElementById('dicoIn').value='NeufSurPC';document.getElementById('dicoAdd').click()});await sync(B);await sync(A);
fs.writeFileSync('/tmp/DON/sauv.json',JSON.stringify({app:'PerfecType',format:1,date:new Date(N).toISOString(),data}));
await A.setInputFiles('#bkFile','/tmp/DON/sauv.json');await A.waitForTimeout(200);await A.evaluate(()=>document.getElementById('bkImport').click());
await A.waitForTimeout(500);console.log('3. juste après Restaurer, dico A',(await lire(A,'dico')).map(x=>x.w));
await A.waitForTimeout(5500);await sync(B);
console.log('4. après la synchro du redémarrage, dico A',(await lire(A,'dico')).map(x=>x.w),'| B',(await lire(B,'dico')).map(x=>x.w));
const e=await A.evaluate(()=>{const b=document.getElementById('donneesNote');return b.textContent});
console.log('écritures',puts,'lectures',gets);
// dictée retouchée / épingle
await b.close();s.close()})()
