import { servir, lancer, page } from "/home/user/audit/mesures/commun.mjs"; import fs from "node:fs"; import { chromium } from "/home/user/audit/mesures/commun.mjs";
const nav = await lancer(); const s = await servir(process.argv[2]||"/tmp/V4/avant"); const L=(...a)=>console.log(...a);
const pret = async (o={},init) => { const p = await page(nav, s.url, { cpu:1, aller:false, ...o }); await p.context().grantPermissions(["clipboard-read","clipboard-write"]); if(init) await p.addInitScript(init); await p.goto(s.url); await p.waitForFunction(()=>window.__pret); await p.waitForTimeout(900); return p; };
const onglet=(p,v)=>p.evaluate(v=>document.querySelector(`.tab[data-v="${v}"],.navrow[data-v="${v}"]`).click(),v);
// ERG-05
for (const fix of [null,"mousedown"]) for (const mode of ["doigt","souris"]) {
  const p = await pret(); await onglet(p,"histo"); await p.waitForTimeout(400); await p.evaluate(()=>document.querySelectorAll(".hitem .txt")[6].click()); await p.waitForTimeout(900);
  await p.evaluate(fix=>{ window.__c=0; copyBtn.addEventListener("click",()=>window.__c++); if(fix) copyBtn.closest(".row").addEventListener("mousedown",e=>e.preventDefault()); navigator.clipboard.writeText("ANCIEN"); },fix);
  await p.focus("#out"); await p.evaluate(()=>{out.value=out.value.replace(/ /," Nadège "); out.dispatchEvent(new Event("input"))});
  const b=await p.evaluate(()=>{const r=copyBtn.getBoundingClientRect();return{x:r.left+60,y:r.top+8,t:r.top}});
  if(mode==="souris"){ await p.mouse.move(b.x,b.y); await p.mouse.down(); await p.waitForTimeout(90); await p.mouse.up(); }
  else { await p.cdp.send("Input.dispatchTouchEvent",{type:"touchStart",touchPoints:[{x:b.x,y:b.y}]}); await p.waitForTimeout(90); await p.cdp.send("Input.dispatchTouchEvent",{type:"touchEnd",touchPoints:[]}); }
  await p.waitForTimeout(400);
  L("ERG-05", fix||"actuel", mode, await p.evaluate(async t=>({clics:window.__c, decal:Math.round(copyBtn.getBoundingClientRect().top-t), presse:(await navigator.clipboard.readText()).slice(0,30), learn:!learn.hidden, focus:document.activeElement.id}),b.t)); await p.context().close(); }
// ERG-08
{ const p = await pret({retouche:{cles:{claude:"",mistral:""}}},()=>{delete window.SpeechRecognition;delete window.webkitSpeechRecognition}); await p.evaluate(()=>micBtn.click()); await p.waitForTimeout(800);
  L("ERG-08 sans clé", await p.evaluate(()=>({statut:status.hidden?"(caché)":document.getElementById("status").textContent, st:document.getElementById("status").textContent, hint:kbdHint.innerText, hintVisible:kbdHint.getBoundingClientRect().height, voile:!veil.hidden, toast:toast.classList.contains("show")})).catch(e=>e.message));
  await p.context().close();
  const r = await pret({},()=>{ navigator.mediaDevices.getUserMedia=async()=>{throw new DOMException("x","NotAllowedError")} }); await r.evaluate(()=>micBtn.click()); await r.waitForTimeout(1500); L("ERG-08 micro refusé", await r.evaluate(()=>document.getElementById("status").textContent)); await r.context().close(); }
// ERG-09
{ const p = await pret({retouche:{hist:[{id:"a",t:"Réunion dans la forêt, l'été",raw:"",d:Date.now()-9*864e5,pin:true,mode:"dicter",tone:"Auto"}]}}); await onglet(p,"histo"); await p.waitForTimeout(400);
  for (const q of ["reunion","réunion","foret","l’été","l'été"]) { await p.fill("#q",q); await p.waitForTimeout(250); L("ERG-09",q,await p.evaluate(()=>document.querySelectorAll(".hitem").length)); }
  L("ERG-09 épinglé vieux :", await p.evaluate(()=>document.querySelector(".hmeta small")?.textContent)); await p.context().close(); }
// ERG-10
{ const p = await pret({retouche:{apps:[{id:"c1",label:"Perso",rule:"xx",custom:true}]}}); await onglet(p,"reglages"); await p.waitForTimeout(400);
  const n=()=>p.evaluate(()=>["style","apps","dico"].map(k=>JSON.parse(localStorage.getItem("pt-"+k)||"[]").length)); const a=await n(); await p.evaluate(()=>{styleReset.click(); document.querySelector(".retirer").click(); document.querySelector(".word button").click()}); L("ERG-10 style/formes/mots",a,"->",await n(), await p.evaluate(()=>{const r=document.querySelector(".retirer"); return r&&[r.offsetWidth,r.offsetHeight]})); await p.context().close(); }
// ERG-12 13 14 15
for (const w of [375,393]) { const p = await pret({retouche:{hist:[{id:"a",t:"Un texte",raw:"",d:Date.now(),pin:false,mode:"dicter",tone:"Clavier · Auto (Claude)"}]}}); await p.setViewportSize({width:w,height:667}); 
  const m=sel=>p.evaluate(sel=>[...document.querySelectorAll(sel)].slice(0,4).map(e=>{const r=e.getBoundingClientRect();return [Math.round(r.left*10)/10,Math.round(r.width*10)/10,Math.round(r.height*10)/10].join("/")}),sel);
  L(w,"Coller",await m("#pasteHelp"),"annuler",await m("#undoBtn")); await onglet(p,"histo"); await p.waitForTimeout(400); L(w,"hact gauche/larg/haut",await m(".hact button")); await onglet(p,"reglages"); await p.waitForTimeout(400); L(w,"croix",await m(".word button"),"switch",await m(".set-row .switch"),"seg",await m("#haptique button"),"grip",await m(".grip"));
  L(w,"haptique", await p.evaluate(()=>{const b=document.querySelector("#rowHaptique b"),r=document.createRange();r.selectNodeContents(b);const t=r.getBoundingClientRect(),s=haptique.getBoundingClientRect();return {texteDroite:t.right,choixGauche:s.left,choixDroite:s.right,carteDroite:rowHaptique.getBoundingClientRect().right}})); await p.evaluate(()=>rowHaptique.scrollIntoView({block:"center"})); await p.screenshot({path:`/tmp/V4/hapt-${w}.png`});
  if(w===393){ L("ERG-15", await p.evaluate(()=>({vis:getComputedStyle(fan).visibility,op:getComputedStyle(fan).opacity,n:fan.querySelectorAll("button").length,ouvert:fsel.classList.contains("ouvert"),label:fbtn.getAttribute("aria-label"),exp:fbtn.getAttribute("aria-expanded"),role:document.getElementById("status").getAttribute("role")})));
    await onglet(p,"dicter"); await p.evaluate(()=>{document.activeElement.blur()}); const l=[]; for(let i=0;i<14;i++){await p.keyboard.press("Tab"); l.push(await p.evaluate(()=>document.activeElement.className+"#"+document.activeElement.id+":"+(document.activeElement.getAttribute("aria-label")||"")));} L("Tab",l.join(" | ")); }
  await p.context().close(); }
const lum=h=>{const c=[1,3,5].map(i=>parseInt(h.slice(i,i+2),16)/255).map(v=>v<=.03928?v/12.92:((v+.055)/1.055)**2.4);return .2126*c[0]+.7152*c[1]+.0722*c[2]},C=(a,b)=>{const[x,y]=[lum(a),lum(b)].sort((m,n)=>n-m);return((x+.05)/(y+.05)).toFixed(2)};
L("ERG-13 clair", C("#9A8FAA","#FFFFFF"),C("#9A8FAA","#F7F4FA"),C("#9A8FAA","#F0EBF6"),"sombre",C("#776A88","#17111F"),C("#776A88","#0D0915"),C("#776A88","#211829"));
for (const c of ["#7A6E8B","#776B88","#74678A"]) L(c,C(c,"#FFFFFF"),C(c,"#F7F4FA"),C(c,"#F0EBF6")); for (const c of ["#9183A3","#8D7FA0"]) L(c,C(c,"#17111F"),C(c,"#0D0915"),C(c,"#211829"));
await nav.close(); s.stop(); process.exit(0);
