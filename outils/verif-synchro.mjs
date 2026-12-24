// Essais de la synchronisation (js/synchro.js) : fusion, suppressions, plafond de 80, sauvegarde restaurée, trois appareils au hasard.
// Lancer : node outils/verif-synchro.mjs
import { fusionner } from "../js/synchro.js";
const J = JSON.stringify, N = 1_800_000_000_000;
let g = 1; const rnd = n => { g = (g + 0x6D2B79F5) | 0; let t = Math.imul(g ^ (g >>> 15), 1 | g); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) % n; }; // mulberry32
const vide = { mots: {}, style: {}, hist: {} };
function doc(nb, max) {
  const d = { mots: [], style: [], hist: [], infos: { v: "i" + rnd(4), t: rnd(3) }, supprimes: { mots: {}, style: {}, hist: {} } };
  for (let i = 0; i < nb; i++) {
    d.mots.push({ w: "mot" + rnd(max), auto: !!rnd(2), t: N - rnd(50) });
    d.style.push({ out: "s" + rnd(max), raw: "r", t: N - rnd(50) });
    const k = rnd(max); d.hist.push({ id: "h" + k, t: "x" + rnd(3), pin: !rnd(3), d: N - k * 10, ...(rnd(2) ? { m: N - rnd(50) } : {}) });
  }
  for (const n of ["mots", "style", "hist"]) if (rnd(2)) d.supprimes[n][{ mots: "mot", style: "s", hist: "h" }[n] + rnd(max)] = N - rnd(50);
  return norm(d);
}
const norm = d => fusionner(d, null, d.supprimes, N);
const F = (a, b) => fusionner(a, b, a.supprimes, N);
function essai(nom, nb, max, tours) {
  const r = { commutative: 0, idempotente: 0, associative: 0 }; let ex = {};
  for (let i = 0; i < tours; i++) {
    const a = doc(nb, max), b = doc(nb, max), c = doc(nb, max);
    if (J(F(a, b)) !== J(F(b, a))) r.commutative++;
    if (J(F(a, a)) !== J(a)) r.idempotente++;
    const x = F(F(a, b), c), y = F(a, F(b, c));
    if (J(x) !== J(y)) { r.associative++; for (const k of Object.keys(x)) if (J(x[k]) !== J(y[k])) ex[k] = (ex[k] || 0) + 1; }
  }
  console.log(nom, `échecs sur ${tours} :`, r, ex);
}
essai("Petites listes (sous les plafonds 12 / 80)", 5, 9, 20000);
essai("Grosses listes (plafonds atteints)", 150, 260, 1500);

import { noterSuppression, plafonner, restaurerAvecSynchro, infosPremiere } from "../js/synchro.js";
let ko=0; const v=(n,b,d)=>{console.log((b?'OK ':'KO ')+n,b?'':d??'');if(!b)ko++};
class App{constructor(){this.d={mots:[],style:[],hist:[],infos:{v:'',t:0}};this.tr=null}
 sync(s,t){const o=fusionner(this.d,s.v,this.tr,t);this.d=JSON.parse(J({mots:o.mots,style:o.style,hist:o.hist,infos:o.infos}));this.tr=o.supprimes;const ch=J(o)!==J(s.v);if(ch){s.v=JSON.parse(J(o));s.n++}return ch}
 ajoute(...h){this.d.hist.unshift(...h);const p=plafonner(this.d.hist,this.tr);this.d.hist=p.hist;this.tr=p.traces}
 suppr(l,x,t){this.tr=noterSuppression(this.tr,l,x,t);this.d[l]=this.d[l].filter(y=>!x.includes(y))}
 h(id){return this.d.hist.find(x=>x.id===id)}}
const H=(id,d,p={})=>({id,t:'texte '+id,d,pin:false,...p}),C=x=>JSON.parse(J(x));
const stable=(s,a,b,t)=>{a.sync(s,t);b.sync(s,t+1);a.sync(s,t+2);const n=s.n;for(let i=0;i<4;i++){a.sync(s,t+3+i);b.sync(s,t+3+i)}return s.n===n};
const duo=()=>{const s={v:null,n:0},a=new App(),b=new App();a.d.hist=[...Array(80)].map((_,i)=>H('h'+i,N-i*1000));a.sync(s,N);b.sync(s,N);return{s,a,b}};
{const{s,a,b}=duo();b.h('h75').pin=true;b.h('h75').m=N+10;b.sync(s,N+20);a.ajoute(...[...Array(10)].map((_,i)=>H('c'+i,N+30+i)));const st=stable(s,a,b,N+50);v('NEW-01 épinglé sur PC, 10 dictées sur iPhone : gardé',a.h('h75')?.pin&&b.h('h75')?.pin);v('stable',st);v('même liste',J(a.d.hist)===J(b.d.hist))}
{const{s,a,b}=duo();a.h('h79').pin=true;a.h('h79').m=N+5;stable(s,a,b,N+6);a.ajoute(H('n1',N+20));a.sync(s,N+21);b.sync(s,N+22);v('épinglé partout',b.h('h79')?.pin);
 a.h('h79').pin=false;a.h('h79').m=N+30;const st=stable(s,a,b,N+40);v('DON-05 désépinglé et écarté : ne revient pas épinglé',!a.h('h79')&&!b.h('h79'),[a.h('h79'),b.h('h79')]);v('stable',st)}
{const{s,a,b}=duo();a.h('h79').pin=true;a.h('h79').m=N+5;stable(s,a,b,N+6);a.h('h79').pin=false;a.h('h79').m=N+30;a.ajoute(H('n1',N+31));v('écarté localement avant la synchro',!a.h('h79'));stable(s,a,b,N+40);v('… et ne revient pas',!a.h('h79')&&!b.h('h79'))}
{const{s,a,b}=duo();b.suppr('hist',[b.h('h3')],N+9);stable(s,a,b,N+10);v('supprimé partout',!a.h('h3')&&!b.h('h3'))}
{const s={v:null,n:0},a=new App(),b=new App();a.d.mots=[{w:'Zoé',t:N}];a.sync(s,N);b.sync(s,N);a.suppr('mots',a.d.mots.slice(),N+10);b.d.mots=[];b.tr=noterSuppression(b.tr,'mots',[{w:'Zoé'}],N+5);b.d.mots=[{w:'Zoé',t:N+20}];b.sync(s,N+30);a.sync(s,N+40);b.sync(s,N+41);v('DON-08 mot remis après suppression : reste',a.d.mots.length===1&&b.d.mots.length===1)}
{const s={v:null,n:0},a=new App();for(let j=0;j<90;j++){for(let i=0;i<50;i++)a.ajoute(H('j'+j+'_'+i,N+j*864e5+i*1000));a.sync(s,N+j*864e5+1e6)}v('DON-10 pas de traces après 4500 dictées',Object.keys(s.v.supprimes.hist).length===0);console.log('   bloc :',J(s.v).length)}
{const{s,a,b}=duo();a.d.mots=[{w:'vieux',t:N-9}];stable(s,a,b,N);const sauve=C(a.d);
 a.suppr('hist',a.d.hist.slice(0,3),N+100);a.suppr('mots',a.d.mots.slice(),N+100);stable(s,a,b,N+110);b.h('h10').t='corrigé';b.h('h10').m=N+120;b.ajoute(H('neuf',N+130));stable(s,a,b,N+140);
 const r=restaurerAvecSynchro({...sauve,infos:'Sig'},a.d,a.tr,N+1000);a.d={mots:r.mots,style:r.style,hist:r.hist,infos:r.infos};a.tr=r.supprimes;const st=stable(s,a,b,N+1010);
 for(const[n,x]of[['a',a],['b',b]]){v('DON-01 restaurés '+n,x.h('h0')&&x.h('h1')&&x.h('h2')&&x.d.mots.length===1);v('récent gardé '+n,!!x.h('neuf'));v('correction gardée '+n,x.h('h10').t==='corrigé');v('infos '+n,x.d.infos.v==='Sig')}v('stable',st)}
v('DON-06',infosPremiere({v:'Signature iPhone',t:0},{v:'ancienne',t:0},N).v==='ancienne\n\nSignature iPhone'&&infosPremiere({v:'a\n\nb'},{v:'b'},N).v==='a\n\nb'&&infosPremiere({v:'',t:0},{v:'b',t:0},N).v==='');
let pasStable=0,differ=0,perdues=0;
for(let e=0;e<300;e++){let t=N,s=null,ecrit=0;const A=[0,1,2].map(()=>({h:[],tr:null}));const ep=new Map();
 const sync=a=>{t+=5;const o=fusionner({hist:a.h},s,a.tr,t);a.h=JSON.parse(J(o.hist));a.tr=o.supprimes;const c=J(o)!==J(s);if(c)s=JSON.parse(J(o));return c};
 for(let k=0;k<250;k++){const a=A[rnd(3)];t+=1000;const x=a.h[rnd(a.h.length||1)];
  switch(rnd(8)){case 0:sync(a);break;case 1:if(x){x.pin=!x.pin;x.m=t;ep.set(x.id,[t,x.pin])}break;case 2:if(x&&!rnd(3)){a.tr=noterSuppression(a.tr,'hist',[x],t);a.h=a.h.filter(y=>y!==x);ep.set(x.id,[t,false])}break;
  default:{for(let i=0;i<4;i++)a.h.unshift({id:'x'+t+i,t:'a',d:t+i,pin:false});const p=plafonner(a.h,a.tr);a.h=p.hist;a.tr=p.traces}}}
 for(let i=0;i<4;i++)A.forEach(sync);let w=0;for(let i=0;i<3;i++)A.forEach(a=>{w+=sync(a)});if(w)pasStable++;
 if(new Set(A.map(a=>J(a.h))).size>1)differ++;
 for(const[id,[,p]]of ep)if(p&&!A[0].h.find(h=>h.id===id&&h.pin))perdues++;}
v('300 vies de trois appareils : d\'accord, stables, aucune épingle perdue',!pasStable&&!differ&&!perdues,{pasStable,differ,perdues});

console.log(ko ? ko + ' KO' : 'tout passe'); process.exit(ko ? 1 : 0);
