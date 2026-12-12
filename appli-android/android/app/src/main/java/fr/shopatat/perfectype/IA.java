package fr.shopatat.perfectype;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Transcription (Voxtral chez Mistral, Whisper chez Groq, ou OpenAI) et Claude, comme IA.swift dans l'appli iPhone
 * et js/ia.js dans l'appli web : mêmes services, même ordre, mêmes secours, même requête à Claude.
 */
final class IA {
    private IA() {}

    static final class Erreur extends Exception {
        boolean definitif;  // inutile de réessayer (clé refusée, morceau trop gros…)
        boolean illisible;  // l'audio lui-même est refusé (vide, abîmé) : il ne passera jamais
        boolean format;     // Mistral refuse ce format de fichier (ici tout part en WAV, ça ne devrait pas arriver)
        boolean pause;      // plus de crédit, quota atteint, clé refusée ou trop lent : service mis de côté 5 min
        String code = "erreur";
        Erreur(String m) { super(m); }
        Erreur definitif() { definitif = true; code = "definitif"; return this; }
        Erreur illisible() { illisible = true; definitif = true; code = "illisible"; return this; }
        Erreur pause() { pause = true; code = "pause"; return this; }
    }

    /** Services mis de côté quelques minutes, pour ne pas leur redemander à chaque morceau. */
    private static final Map<String, Long> pauses = new HashMap<>();
    static synchronized void poserPause(String m) { pauses.put(m, System.currentTimeMillis() + 5 * 60_000L); }
    static synchronized boolean enPause(String m) { Long t = pauses.get(m); return t != null && t > System.currentTimeMillis(); }

    /** Adresse d'un service : le relais des proches s'il y en a un pour ce service, sinon le service lui-même. */
    static String adresse(String relais, String defaut) {
        if (relais == null || !relais.startsWith("https://")) return defaut;
        try { return relais + new URL(defaut).getPath(); } catch (Exception e) { return defaut; }
    }

    /** Même nettoyage que esc4xml() de l'appli web : on retire les balises que le prompt utilise. */
    static String echapper(String s) {
        return s == null ? "" : s.replaceAll("(?i)</?(transcription|contexte|deja_ecrit|appli|consigne|texte|texte_actuel|remplace|maintenant|presse_papiers|demande|question|exemple|brut|final|doute)\\b[^>]*>", "");
    }

    // MARK: transcription

    /** Voxtral d'abord, Groq en secours (et l'inverse si Groq est choisi). Secours éteint : le service choisi seul. */
    static List<String> moteurs(JSONObject c) {
        boolean mistral = !Reglages.cle(c, "mistral").isEmpty(), groq = !Reglages.cle(c, "groq").isEmpty();
        String stt = c.optString("stt", "mistral");
        List<String> l = new ArrayList<>();
        switch (stt) {
            case "mistral": if (mistral) l.add("mistral"); if (groq) l.add("groq"); break;
            case "openai": l.add("openai"); break;
            default: l.add("groq"); if (mistral) l.add("mistral");
        }
        if (!c.optBoolean("secours", true)) { l.clear(); l.add(stt.equals("openai") ? "openai" : stt.equals("mistral") ? "mistral" : "groq"); }
        if (l.isEmpty()) l.add(stt.equals("groq") || stt.equals("openai") ? stt : "mistral"); // aucune clé : l'erreur le dira
        List<String> r = new ArrayList<>();
        for (String m : l) if (!enPause(m)) r.add(m);
        for (String m : l) if (enPause(m)) r.add(m);
        return r;
    }

    static String transcrire(File wav, JSONObject c) throws Erreur {
        Erreur derniere = new Erreur("Transcription impossible.");
        for (String m : moteurs(c)) {
            try {
                if (m.equals("mistral")) {
                    double secondes = Math.max(1, (wav.length() - 44) / 32000.0);
                    int delai = (int) Math.max(12, 8 + 0.35 * secondes); // au-delà, le secours prend le relais
                    return transcrireMistral(lire(wav), "dictee.wav", Reglages.cle(c, "mistral"), MODELES_VOXTRAL,
                            c.optString("langue", ""), Reglages.liste(c.optJSONArray("vocabulaire")), Reglages.relais(c, "mistral"), delai)[0];
                }
                return transcrireWhisper(wav, m, c);
            } catch (Erreur e) {
                if (e.pause) poserPause(m);
                derniere = e;
                if (e.illisible) throw e; // le même son ne passera pas mieux ailleurs
            }
        }
        throw derniere;
    }

    /** 3 essais, comme l'appli web et l'iPhone. */
    static String transcrireAvecEssais(File wav, JSONObject c) throws Erreur {
        Erreur derniere = new Erreur("Transcription impossible.");
        for (int essai = 0; essai < 3; essai++) {
            try { return transcrire(wav, c); }
            catch (Erreur e) { if (e.definitif) throw e; derniere = e; }
            dormir(1500L * (essai + 1));
        }
        throw derniere;
    }

    static final List<String> MODELES_VOXTRAL = Arrays.asList("voxtral-small-transcribe-3", "voxtral-mini-transcribe-3");

    /** Voxtral Transcribe 3 : champs model, file, language, context_bias (un par mot). Renvoie {texte, modèle}. */
    static String[] transcrireMistral(byte[] audio, String nomFichier, String cle, List<String> modeles, String langue,
                                      List<String> contexte, String relais, int delai) throws Erreur {
        if (cle == null || cle.isEmpty()) throw new Erreur("Clé API Mistral manquante.").definitif();
        String url = adresse(relais, "https://api.mistral.ai/v1/audio/transcriptions");
        String derniere = "Mistral n'a pas répondu.";
        for (String modele : modeles) {
            Multipart m = new Multipart();
            m.fichier("file", nomFichier, nomFichier.endsWith(".m4a") ? "audio/mp4" : nomFichier.endsWith(".webm") ? "audio/webm" : nomFichier.endsWith(".ogg") ? "audio/ogg" : "audio/wav", audio);
            m.champ("model", modele);
            if (langue != null && !langue.isEmpty()) m.champ("language", langue);
            int n = 0;
            for (String mot : contexte) { if (n++ >= 100) break; if (!mot.trim().isEmpty()) m.champ("context_bias", mot); }
            Reponse r = poster(url, "Bearer " + cle, null, m, delai, "Mistral");
            JSONObject j = r.json();
            if (r.code == 200 && j != null) return new String[]{ j.optString("text", "").trim(), modele };
            if (r.code == 401 || r.code == 403) throw new Erreur("Clé Mistral refusée.").definitif().pause();
            // 402 : pas de crédit (l'offre gratuite de Mistral n'a plus d'API depuis le 25/11/2026)
            if (r.code == 402) throw new Erreur("Mistral : plus de crédit.").pause();
            if (r.code == 429) throw new Erreur("Mistral : quota atteint pour l'instant.").pause();
            String detail = j != null ? j.optString("message", j.has("detail") ? String.valueOf(j.opt("detail")) : "") : r.texte();
            if (detail.length() > 200) detail = detail.substring(0, 200);
            derniere = "Mistral (" + modele + ") : erreur " + r.code + " " + detail;
            if (r.code == 404) continue; // modèle inconnu : le suivant
            if (r.code == 400 || r.code == 422) {
                Erreur e = new Erreur(derniere);
                if (nomFichier.endsWith(".wav")) throw e.illisible();
                e.format = true; e.code = "format"; throw e; // la page renverra le même son en WAV
            }
            break;
        }
        throw new Erreur(derniere);
    }

    static String transcrireWhisper(File wav, String fournisseur, JSONObject c) throws Erreur {
        boolean openai = fournisseur.equals("openai");
        String url = openai ? "https://api.openai.com/v1/audio/transcriptions"
                : adresse(Reglages.relais(c, "groq"), "https://api.groq.com/openai/v1/audio/transcriptions");
        String nom = openai ? "OpenAI" : "Groq", cle = Reglages.cle(c, openai ? "openai" : "groq");
        if (cle.isEmpty()) throw new Erreur("Clé API " + nom + " manquante.").definitif();
        Multipart m = new Multipart();
        m.fichier("file", "dictee.wav", "audio/wav", lire(wav));
        m.champ("model", openai ? "gpt-4o-transcribe" : "whisper-large-v3-turbo");
        m.champ("response_format", "json");
        m.champ("temperature", "0");
        String langue = c.optString("langue", "");
        if (!langue.isEmpty()) m.champ("language", langue);
        List<String> vocab = Reglages.liste(c.optJSONArray("vocabulaire"));
        if (!vocab.isEmpty()) m.champ("prompt", String.join(", ", vocab.subList(0, Math.min(60, vocab.size()))));
        Reponse r = poster(url, "Bearer " + cle, null, m, 90, nom);
        if (r.code == 401 || r.code == 403) throw new Erreur("Clé API " + nom + " refusée.").definitif().pause();
        if (r.code == 413) throw new Erreur("Morceau trop gros pour " + nom + ".").definitif();
        if (r.code == 400) throw new Erreur("Audio illisible pour " + nom + ".").illisible();
        if (r.code == 429) throw new Erreur(nom + " : quota atteint pour l'instant.").pause();
        JSONObject j = r.json();
        if (r.code != 200 || j == null) throw new Erreur(nom + " a renvoyé une erreur " + r.code + ".");
        return j.optString("text", "").trim();
    }

    // MARK: Claude (API Messages, même requête que js/ia.js et IA.swift)

    static String claude(String systeme, String message, int maxTokens, String effort, JSONObject c) throws Erreur {
        String cle = Reglages.cle(c, "claude");
        if (cle.isEmpty()) throw new Erreur("Clé API Claude manquante.").definitif();
        String modele = c.optString("modele", "claude-sonnet-5-5");
        JSONObject corps = new JSONObject();
        Map<String, String> entetes = new HashMap<>();
        try {
            corps.put("model", modele);
            corps.put("max_tokens", maxTokens);
            // Prompt système en cache chez Anthropic (5 min, renouvelé à chaque dictée) : moins cher et un peu plus rapide
            JSONObject bloc = new JSONObject().put("type", "text").put("text", systeme)
                    .put("cache_control", new JSONObject().put("type", "ephemeral"));
            corps.put("system", new JSONArray().put(bloc));
            corps.put("output_config", new JSONObject().put("effort", effort));
            corps.put("messages", new JSONArray().put(new JSONObject().put("role", "user").put("content", message)));
            // Haiku n'a pas de modèle de secours côté serveur ; Opus et Sonnet si.
            if (!modele.equals("claude-haiku-5-5")) {
                corps.put("fallbacks", "default");
                entetes.put("anthropic-beta", "server-side-fallback-2026-07-01");
            }
        } catch (Exception e) { throw new Erreur("Requête impossible."); }
        entetes.put("x-api-key", cle);
        entetes.put("anthropic-version", "2026-10-21");
        String url = adresse(Reglages.relais(c, "claude"), "https://api.anthropic.com/v1/messages");
        byte[] octets = corps.toString().getBytes(StandardCharsets.UTF_8);
        Erreur derniere = new Erreur("Claude n'a pas répondu.");
        for (int essai = 0; essai < 2; essai++) {
            try {
                Reponse r = envoyer(url, null, entetes, "application/json", octets, 90, "Claude");
                if (r.code == 401 || r.code == 403) throw new Erreur("Clé API Claude refusée.").definitif();
                if (r.code == 404) throw new Erreur("Modèle introuvable.").definitif();
                JSONObject j = r.json();
                if (r.code != 200 || j == null)
                    throw new Erreur(r.code == 429 ? "Trop de demandes à Claude." : "Claude a renvoyé une erreur (" + r.code + ").");
                if ("refusal".equals(j.optString("stop_reason"))) throw new Erreur("Claude a refusé ce texte.").definitif();
                JSONArray blocs = j.optJSONArray("content");
                StringBuilder t = new StringBuilder();
                if (blocs != null) for (int i = 0; i < blocs.length(); i++) {
                    JSONObject b = blocs.optJSONObject(i);
                    if (b != null && "text".equals(b.optString("type"))) t.append(b.optString("text"));
                }
                return t.toString().trim();
            } catch (Erreur e) {
                if (e.definitif) throw e;
                derniere = e;
            }
            dormir(2000L * (essai + 1));
        }
        throw derniere;
    }

    // MARK: HTTP

    static final class Reponse {
        final int code; final byte[] corps;
        Reponse(int code, byte[] corps) { this.code = code; this.corps = corps; }
        String texte() { return new String(corps, StandardCharsets.UTF_8); }
        JSONObject json() { try { return new JSONObject(texte()); } catch (Exception e) { return null; } }
    }

    static final class Multipart {
        final String limite = "----perfectype" + UUID.randomUUID();
        final ByteArrayOutputStream o = new ByteArrayOutputStream();
        void champ(String n, String v) {
            ecrire("--" + limite + "\r\nContent-Disposition: form-data; name=\"" + n + "\"\r\n\r\n" + v + "\r\n");
        }
        void fichier(String n, String nomFichier, String type, byte[] donnees) {
            ecrire("--" + limite + "\r\nContent-Disposition: form-data; name=\"" + n + "\"; filename=\"" + nomFichier
                    + "\"\r\nContent-Type: " + type + "\r\n\r\n");
            o.write(donnees, 0, donnees.length);
            ecrire("\r\n");
        }
        byte[] fin() { ecrire("--" + limite + "--\r\n"); return o.toByteArray(); }
        private void ecrire(String s) { byte[] b = s.getBytes(StandardCharsets.UTF_8); o.write(b, 0, b.length); }
    }

    private static Reponse poster(String url, String auth, Map<String, String> entetes, Multipart m, int delai, String nom) throws Erreur {
        return envoyer(url, auth, entetes, "multipart/form-data; boundary=" + m.limite, m.fin(), delai, nom);
    }

    /** POST ; `delai` borne l'attente de la réponse (le secours prend le relais au-delà). */
    static Reponse envoyer(String url, String auth, Map<String, String> entetes, String type, byte[] corps, int delai, String nom) throws Erreur {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("POST");
            c.setConnectTimeout(15_000);
            c.setReadTimeout(delai * 1000);
            c.setDoOutput(true);
            c.setFixedLengthStreamingMode(corps.length);
            c.setRequestProperty("Content-Type", type);
            if (auth != null) c.setRequestProperty("Authorization", auth);
            if (entetes != null) for (Map.Entry<String, String> e : entetes.entrySet()) c.setRequestProperty(e.getKey(), e.getValue());
            try (OutputStream os = c.getOutputStream()) { os.write(corps); }
            int code = c.getResponseCode();
            InputStream is = code >= 400 ? c.getErrorStream() : c.getInputStream();
            return new Reponse(code, is == null ? new byte[0] : toutLire(is));
        } catch (SocketTimeoutException e) {
            throw new Erreur(nom + " n'a pas répondu à temps.").pause();
        } catch (IOException e) {
            throw new Erreur("Pas de connexion à " + nom + ".");
        } finally {
            if (c != null) c.disconnect();
        }
    }

    static byte[] toutLire(InputStream is) throws IOException {
        try (InputStream in = is) {
            ByteArrayOutputStream o = new ByteArrayOutputStream();
            byte[] b = new byte[16384];
            int n;
            while ((n = in.read(b)) > 0) o.write(b, 0, n);
            return o.toByteArray();
        }
    }

    static byte[] lire(File f) throws Erreur {
        try { return toutLire(new FileInputStream(f)); }
        catch (IOException e) { throw new Erreur("Audio introuvable.").illisible(); }
    }

    static void dormir(long ms) {
        try { Thread.sleep(ms); } catch (InterruptedException e) { Thread.currentThread().interrupt(); }
    }

    /** Morceau d'audio brut (PCM 16 bits, 16 kHz, mono) en WAV. */
    static byte[] wav(byte[] pcm) {
        int n = pcm.length;
        byte[] r = new byte[44 + n];
        java.nio.ByteBuffer b = java.nio.ByteBuffer.wrap(r).order(java.nio.ByteOrder.LITTLE_ENDIAN);
        b.put("RIFF".getBytes(StandardCharsets.US_ASCII)).putInt(36 + n).put("WAVE".getBytes(StandardCharsets.US_ASCII));
        b.put("fmt ".getBytes(StandardCharsets.US_ASCII)).putInt(16).putShort((short) 1).putShort((short) 1)
                .putInt(16000).putInt(32000).putShort((short) 2).putShort((short) 16);
        b.put("data".getBytes(StandardCharsets.US_ASCII)).putInt(n);
        System.arraycopy(pcm, 0, r, 44, n);
        return r;
    }
}
