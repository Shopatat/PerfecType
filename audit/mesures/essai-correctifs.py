import re
B='/tmp/flu/apres/'
def sub(f,a,b,n=1):
    s=open(B+f).read(); assert s.count(a)>=1,(f,a[:60]); open(B+f,'w').write(s.replace(a,b,n))
h=open(B+'index.html').read()
h=re.sub(r'<link rel="preconnect"[^\n]*\n<link rel="stylesheet" href="https://fonts[^\n]*\n','<link rel="preload" href="polices/inter.woff2" as="font" type="font/woff2" crossorigin>\n<link rel="preload" href="polices/manrope.woff2" as="font" type="font/woff2" crossorigin>\n',h)
open(B+'index.html','w').write(h)
c=open(B+'css/style.css').read()
c='''@font-face{font-family:"Inter";font-weight:400 600;font-display:swap;src:url(../polices/inter.woff2) format("woff2")}
@font-face{font-family:"Manrope";font-weight:500 800;font-display:swap;src:url(../polices/manrope.woff2) format("woff2")}
'''+c+'''
.hitem{content-visibility:auto;contain-intrinsic-size:auto 130px}
.dort .halo{animation-play-state:paused}
.sousvoile .tabbar{visibility:hidden}
.sousvoile .halo{animation:none}
.veil-wave{display:block;text-align:center}
#veilVague{width:145px;height:56px;display:inline-block}
'''
open(B+'css/style.css','w').write(c)
J='js/app.js'
# historique
sub(J,'card.className = "hitem fade";','card.className = "hitem";')
sub(J,'''$("q").addEventListener("input", renderHistory);''','''let qMin; $("q").addEventListener("input", () => { clearTimeout(qMin); qMin = setTimeout(renderHistory, 160); });''')
sub(J,'''  function dayLabel(d){''','''  const fmtHeure = new Intl.DateTimeFormat("fr-FR", { hour: "2-digit", minute: "2-digit" }), fmtSemaine = new Intl.DateTimeFormat("fr-FR", { weekday: "long" }), fmtJour = new Intl.DateTimeFormat("fr-FR", { day: "numeric", month: "long" });
  function dayLabel(d){''')
sub(J,'return day.toLocaleDateString("fr-FR", { weekday: "long" });','return fmtSemaine.format(day);')
sub(J,'return day.toLocaleDateString("fr-FR", { day: "numeric", month: "long" });\n  }','return fmtJour.format(day);\n  }')
sub(J,'new Date(h.d).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" }) + " · " + (MODE_TAG','fmtHeure.format(new Date(h.d)) + " · " + (MODE_TAG')
# activité : seulement quand l'onglet est ouvert
sub(J,'''  function renderActivity(){''','''  const fmtDate = new Intl.DateTimeFormat("fr-FR");
  function renderActivity(){
    if ($("v-activite").hidden) return;''')
sub(J,'${x.toLocaleDateString("fr-FR")} :','${fmtDate.format(x)} :')
# vague : canvas
i=open(B+'index.html').read(); i=re.sub(r'(id="veilWave" aria-hidden="true">)(<i></i>)+','\\1<canvas id="veilVague"></canvas>',i); open(B+'index.html','w').write(i)
sub(J,'vbars = [...document.querySelectorAll("#veilWave i")];','cv = $("veilVague"), dpr = Math.min(3, devicePixelRatio || 1), N = 15, vbars = Array.from({ length: N }), haut = new Float32Array(N).fill(6); cv.width = 145 * dpr; cv.height = 56 * dpr; const g = cv.getContext("2d"); g.scale(dpr, dpr); g.fillStyle = "rgba(255,255,255,.9)"; let tPrec = 0;')
sub(J,'''if (veilPret) vbars.forEach((b, k) => { const j = 0.75 + 0.25 * Math.sin(t / 140 + k * 1.7); b.style.height = Math.round(6 + Math.min(1, lisse * 1.6) * 50 * formes[k] * j) + "px"; });''','''if (veilPret || !tPrec) { const a = 1 - Math.exp(-(t - tPrec) / 45); tPrec = t; g.clearRect(0, 0, 145, 56); g.beginPath();
        for (let k = 0; k < N; k++) { const j = 0.75 + 0.25 * Math.sin(t / 140 + k * 1.7), but = 6 + Math.min(1, lisse * 1.6) * 50 * formes[k] * j; haut[k] += (but - haut[k]) * a; g.roundRect(k * 10, 28 - haut[k] / 2, 5, haut[k], 2.5); } g.fill(); }''')
# barre cachée sous le voile
sub(J,'veilPret = true; fill.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 220, easing: "ease-out", fill: "forwards" });','veilPret = true; document.body.classList.add("sousvoile"); fill.animate([{ opacity: 0 }, { opacity: 1 }], { duration: 220, easing: "ease-out", fill: "forwards" });')
sub(J,'if (v.classList.contains("closing")) return; // déjà en train de se refermer','if (v.classList.contains("closing")) return; document.body.classList.remove("sousvoile");')
# halo en pause fenêtre non active (PC)
sub(J,'  /* ================= Appli PC ================= */','  { const e = () => document.body.classList.toggle("dort", !document.hasFocus()); if (pc) { addEventListener("blur", e); addEventListener("focus", e); e(); } }\n  /* ================= Appli PC ================= */')
# cartes réutilisées d'un dessin à l'autre (sinon content-visibility fait sauter la liste après une suppression)
sub(J,'  function histItem(h){','''  const cartes = new WeakMap();
  function histItem(h){
    const sig = JSON.stringify([h.t, h.pin, h.tone, h.doutes]), c = cartes.get(h);
    if (c && c.sig === sig) return c.el;
    const el = histItemNeuf(h); cartes.set(h, { sig, el }); return el;
  }
  function histItemNeuf(h){''')
