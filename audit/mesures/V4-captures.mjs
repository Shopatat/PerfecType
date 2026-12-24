// captures déterministes : horloge fixe, sans halo ni animation, niveau du son imposé
import { servir, lancer, page } from "/home/user/audit/mesures/commun.mjs"; import fs from "node:fs";
const nav = await lancer(); const [,, nom, dir, niv="0"] = process.argv; const out=`/tmp/V4/cap/${nom}`; fs.mkdirSync(out,{recursive:true});
const s = await servir(dir);
for (const theme of ["light","dark"]) {
  const p = await page(nav, s.url, { cpu: 1, aller:false, natif: true });
  await p.clock.setFixedTime(new Date("2026-12-24T11:00:00")).catch(()=>{});
  await p.addInitScript(({theme,niv}) => { const st=JSON.parse(localStorage.getItem("pt-settings")); st.appearance=theme; localStorage.setItem("pt-settings",JSON.stringify(st));
    const h=JSON.parse(localStorage.getItem("pt-hist")); h.forEach((x,i)=>x.d=new Date("2026-12-24T10:00:00").getTime()-i*5400e3); localStorage.setItem("pt-hist",JSON.stringify(h));
    const T=JSON.parse(localStorage.getItem("pt-totals")); localStorage.setItem("pt-totals",JSON.stringify(T));
    for (const m of ["getByteTimeDomainData","getFloatTimeDomainData","getByteFrequencyData"]) AnalyserNode.prototype[m]=function(a){ const f=/Float/.test(m); for(let i=0;i<a.length;i++) a[i]= f? (i%2?niv:-niv) : 128+(i%2?1:-1)*127*niv; };
  },{theme,niv:+niv});
  await p.goto(s.url); await p.waitForFunction(()=>document.documentElement.classList.contains("pret")); await p.evaluate(()=>document.fonts.ready); await p.waitForTimeout(1500);
  const css=await p.addStyleTag({content:".halo,.veil-fill::after,.veil-orb .r{animation:none!important}"});
  const shot=n=>p.screenshot({path:`${out}/${theme}-${n}.png`});
  await shot("texte");
  for (const v of ["activite","histo","reglages"]) { await p.evaluate(v=>document.querySelector(`.tab[data-v="${v}"]`).click(),v); await p.waitForTimeout(700); await shot(v);
    const n = v==="histo"?6:3; for (let k=1;k<=n;k++){ await p.evaluate(()=>{document.querySelector(".app").scrollTop+=600}); await p.waitForTimeout(250); await shot(v+k);} }
  await p.evaluate(()=>document.querySelector('.tab[data-v="dicter"]').click()); await p.waitForTimeout(600);
  await p.evaluate(()=>document.getElementById("micBtn").click()); await p.waitForTimeout(2500); await p.evaluate(()=>{document.getElementById("veilTime").textContent="0:02"}); await shot("ecoute");
  if(p.erreurs.length) console.log(p.erreurs); await p.context().close(); }
await nav.close(); s.stop(); process.exit(0);
