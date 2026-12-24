import http from "node:http"; import fs from "node:fs"; import path from "node:path"; import { createRequire } from "node:module";
import { donnees, phrase } from "./donnees.mjs";
export const { chromium } = createRequire("/opt/node22/lib/node_modules/")("playwright");
export const ICI = path.dirname(new URL(import.meta.url).pathname);
export const med = l => { const a = l.filter(x => x != null && !Number.isNaN(x)).sort((x, y) => x - y); return a.length ? +(a.length % 2 ? a[a.length >> 1] : (a[a.length / 2 - 1] + a[a.length / 2]) / 2).toFixed(1) : null; };
const T = { ".html": "text/html", ".css": "text/css", ".js": "text/javascript", ".mjs": "text/javascript", ".png": "image/png", ".json": "application/json", ".m4a": "audio/mp4", ".woff2": "font/woff2", ".webmanifest": "application/json" };
export const servir = dir => new Promise(ok => { const s = http.createServer((q, r) => { const f = path.join(dir, decodeURIComponent(new URL(q.url, "http://x").pathname).replace(/\/$/, "/index.html")); fs.readFile(f, (e, b) => { r.writeHead(e ? 404 : 200, { "content-type": T[path.extname(f)] || "text/plain" }); r.end(e ? "" : b); }); }).listen(0, () => ok({ url: `http://localhost:${s.address().port}/`, stop: () => s.close() })); });
export const lancer = () => chromium.launch({ headless: true, channel: "chromium", args: ["--use-fake-device-for-media-stream", "--use-fake-ui-for-media-stream", "--autoplay-policy=no-user-gesture-required"] });
/* Coque iPhone imitée : window.Capacitor, transcription immédiate ; Claude imité en flux SSE. policesMs = délai des polices Google (null = pas de réseau) */
export async function page(nav, url, { cpu = 4, natif = true, policesMs = 0, retouche = {}, texteRep, sombre = false, aller = true } = {}){
  const c = await nav.newContext({ viewport: { width: 393, height: 852 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, permissions: ["microphone", "clipboard-read", "clipboard-write"], serviceWorkers: "block", locale: "fr-FR", timezoneId: "Europe/Paris", colorScheme: sombre ? "dark" : "light" });
  const p = await c.newPage(); const erreurs = []; p.on("pageerror", e => erreurs.push(e.message)); p.erreurs = erreurs;
  const css = fs.readFileSync(ICI + "/polices/css2.css", "utf8");
  await c.route(/fonts\.googleapis\.com/, async r => { if (policesMs == null) return r.abort(); if (policesMs) await new Promise(x => setTimeout(x, policesMs)); await r.fulfill({ contentType: "text/css", body: css, headers: { "access-control-allow-origin": "*" } }).catch(() => {}); });
  await c.route(/fonts\.gstatic\.com/, r => { const f = ICI + "/polices/" + path.basename(new URL(r.request().url()).pathname); return fs.existsSync(f) ? r.fulfill({ contentType: "font/woff2", body: fs.readFileSync(f), headers: { "access-control-allow-origin": "*" } }) : r.abort(); });
  const rep = texteRep || phrase(80);
  await c.route(/api\.anthropic\.com/, async r => {
    if (r.request().method() === "OPTIONS") return r.fulfill({ status: 204, headers: { "access-control-allow-origin": "*", "access-control-allow-headers": "*", "access-control-allow-methods": "*" } });
    await new Promise(x => setTimeout(x, 700)); const ev = (t, d) => `event: ${t}\ndata: ${JSON.stringify({ type: t, ...d })}\n\n`;
    let b = ev("message_start", { message: { id: "m", type: "message", role: "assistant", model: "x", content: [], stop_reason: null, usage: { input_tokens: 1, output_tokens: 1 } } }) + ev("content_block_start", { index: 0, content_block: { type: "text", text: "" } });
    for (const m of rep.match(/.{1,12}/gs)) b += ev("content_block_delta", { index: 0, delta: { type: "text_delta", text: m } });
    b += ev("content_block_stop", { index: 0 }) + ev("message_delta", { delta: { stop_reason: "end_turn" }, usage: { output_tokens: 9 } }) + ev("message_stop", {});
    await r.fulfill({ status: 200, contentType: "text/event-stream", headers: { "access-control-allow-origin": "*" }, body: b });
  });
  await c.addInitScript(({ d, natif }) => {
    if (!localStorage.getItem("pt-essai")) { localStorage.setItem("pt-essai", "1"); for (const k in d) localStorage.setItem("pt-" + k, JSON.stringify(d[k])); }
    if (natif) window.Capacitor = { isNativePlatform: () => true, getPlatform: () => "ios", nativePromise: async (p, m) => { if (m === "transcrireMistral") { await new Promise(r => setTimeout(r, 300)); return { text: "euh bonjour je teste la dictée de demain matin avec le dossier" }; } return m === "historique" ? { dictees: [] } : m === "motsAppris" ? { mots: [] } : {}; } };
    new MutationObserver((_, o) => { if (document.documentElement && document.documentElement.classList.contains("pret")) { window.__pret = performance.now(); o.disconnect(); } }).observe(document, { subtree: true, attributes: true, childList: true });
    window.__longues = []; try { new PerformanceObserver(l => l.getEntries().forEach(e => window.__longues.push([Math.round(e.startTime), Math.round(e.duration)]))).observe({ type: "longtask", buffered: true }); } catch {}
    window.__images = () => { const l = []; let on = true, z = performance.now(); const f = t => { if (!on) return; const n = performance.now(); l.push(n - z); z = n; requestAnimationFrame(f); }; requestAnimationFrame(f); return () => { on = false; return l; }; };
  }, { d: { ...donnees(), ...retouche }, natif });
  const s = await c.newCDPSession(p); if (cpu > 1) await s.send("Emulation.setCPUThrottlingRate", { rate: cpu }); p.cdp = s;
  if (aller) { await p.goto(url, { waitUntil: "commit" }); await p.waitForFunction(() => window.__pret, null, { timeout: 60000 }); }
  return p;
}
/* Trace : temps du fil principal par catégorie, pendant fn() */
export async function tracer(p, fn){
  const ev = []; const s = p.cdp; const rec = e => ev.push(...e.value); s.on("Tracing.dataCollected", rec);
  await s.send("Tracing.start", { transferMode: "ReportEvents", traceConfig: { includedCategories: ["devtools.timeline", "disabled-by-default-devtools.timeline", "disabled-by-default-devtools.timeline.frame"] } });
  const debut = Date.now(); const res = await fn(); const duree = Date.now() - debut;
  const fin = new Promise(r => s.once("Tracing.tracingComplete", r)); await s.send("Tracing.end"); await fin; s.off("Tracing.dataCollected", rec);
  const fils = {}; ev.forEach(e => { if (/^(UpdateLayoutTree|Layout|PrePaint)$/.test(e.name)) fils[e.pid + "/" + e.tid] = (fils[e.pid + "/" + e.tid] || 0) + 1; }); // fil principal de la page
  const principal = (Object.entries(fils).sort((a, b) => b[1] - a[1])[0] || [""])[0], surFil = e => !principal || e.pid + "/" + e.tid === principal;
  const S = {}, N = {}, max = {}; for (const e of ev) { if (!surFil(e)) continue; if (e.ph !== "X" || !["RunTask", "UpdateLayoutTree", "Layout", "Paint", "PrePaint", "Layerize", "Commit", "FunctionCall", "RasterTask", "EvaluateScript", "v8.compileModule", "ParseHTML", "FireAnimationFrame", "TimerFire"].includes(e.name)) continue; const d = (e.dur || 0) / 1000; S[e.name] = (S[e.name] || 0) + d; N[e.name] = (N[e.name] || 0) + 1; max[e.name] = Math.max(max[e.name] || 0, d); }
  const compte = n => ev.filter(e => e.name === n).length;
  for (const k in S) { S[k] = +S[k].toFixed(1); max[k] = +max[k].toFixed(1); }
  return { res, duree, ms: S, n: N, max, dessinees: compte("DrawFrame"), perdues: compte("DroppedFrame"), ev };
}
export const imagesStats = l => { const a = l.slice(1); return { n: a.length, max: Math.round(Math.max(...a)), sup34: a.filter(x => x > 34).length, sup50: a.filter(x => x > 50).length }; };
export { phrase, donnees };
