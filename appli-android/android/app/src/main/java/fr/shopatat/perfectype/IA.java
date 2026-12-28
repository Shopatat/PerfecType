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
 * Transcription (Voxtral chez Mistral, seul depuis la v52) et Claude, comme IA.swift dans l'appli iPhone
 * et js/ia.js dans l'appli web : mêmes services, même requête à Claude.
 */
final class IA {
    private IA() {}

    static final class Erreur extends Exception {
        boolean definitif;  // inutile de réessayer (clé refusée, morceau trop gros…)
        boolean illisible;  // l'audio lui-même est introuvable ou vide : il ne passera jamais
        boolean refuse;     // Mistral refuse la demande, mais l'audio est bon : on le garde (24/12, avant il était jeté)
        boolean format;     // Mistral refuse ce format de fichier (ici tout part en WAV, ça ne devrait pas arriver)
        boolean tropLong;   // v53 : contexte (context_bias) trop long pour Voxtral : on renvoie avec le dictionnaire seul
        boolean pause;      // plus de crédit, quota atteint, clé refusée ou trop lent (code « pause » lu par la page)
        String code = "erreur";
        Erreur(String m) { super(m); }
        Erreur definitif() { definitif = true; code = "definitif"; return this; }
        Erreur illisible() { illisible = true; definitif = true; code = "illisible"; return this; }
        Erreur refuse() { refuse = true; definitif = true; code = "illisible"; return this; }
        Erreur pause() { pause = true; code = "pause"; return this; }
    }

    /** « ✕ » : coupe les envois en route de cette dictée. Attachée au fil qui travaille pour elle. */
    static final class Annulation {
        static final ThreadLocal<Annulation> COURANTE = new ThreadLocal<>();
        private final java.util.Set<HttpURLConnection> ouvertes = new java.util.HashSet<>();
        volatile boolean faite;
        /** Jamais sur le fil d'affichage : fermer une connexion chiffrée y est interdit. */
        void annuler() {
            faite = true;
            java.util.List<HttpURLConnection> l;
            synchronized (ouvertes) { l = new ArrayList<>(ouvertes); }
            new Thread(() -> { for (HttpURLConnection c : l) try { c.disconnect(); } catch (RuntimeException ignore) {} }).start();
        }
        static boolean oui() { Annulation a = COURANTE.get(); return a != null && a.faite; }
    }

    /** Adresse d'un service : le relais des proches s'il y en a un pour ce service, sinon le service lui-même. */
    static String adresse(String relais, String defaut) {
        if (relais == null || !relais.startsWith("https://")) return defaut;
        try { return relais + new URL(defaut).getPath(); } catch (Exception e) { return defaut; }
    }

    /** Même nettoyage que esc4xml() de l'appli web : on retire les balises que le prompt utilise. */
    static String echapper(String s) {
        return s == null ? "" : s.replaceAll("(?i)</?(transcription|contexte|deja_ecrit|appli|consigne|texte|texte_actuel|remplace|maintenant|presse_papiers|demande|question|exemple|brut|final|doute|precedente)\\b[^>]*>", "");
    }

    private static final java.util.regex.Pattern BALISE = java.util.regex.Pattern.compile("<(texte|remplace|consigne)(?:\\s+titre=\"([^\"]*)\")?\\s*>");

    /** Ce que Claude livre : {balise, titre (ou null), texte} de la dernière balise fermée, null s'il n'y en a pas.
     *  Ce qu'il écrit avant de changer d'avis (« Hmm… ») reste dehors. Même règle que lireReponse() de js/app.js. */
    static String[] lireReponse(String s) {
        java.util.regex.Matcher m = BALISE.matcher(s);
        String[] fermee = null, ouverte = null;
        while (m.find()) {
            int fin = s.indexOf("</" + m.group(1) + ">", m.end());
            String[] r = { m.group(1), m.group(2), s.substring(m.end(), fin < 0 ? s.length() : fin).trim() };
            if (fin < 0) ouverte = r; else fermee = r;
        }
        return fermee != null ? fermee : ouverte;
    }

    private static final java.util.regex.Pattern REPRISE = java.util.regex.Pattern.compile("(?:^|[\\s\"«(.…])(hmm+|wait|let me|corrections? :|je corrige|je me corrige|je rectifie|je reprends|je me reprends|réflexion :|texte final|version finale|la transcription|mal entendue?|à l'oreille|attend[sz]?,|attendez|je ne suis pas sûre?|registre de la dictée)",
            java.util.regex.Pattern.CASE_INSENSITIVE | java.util.regex.Pattern.UNICODE_CASE);
    private static final java.util.regex.Pattern DEBUT = java.util.regex.Pattern.compile("[.!?…:;»\")\\n]\\s+");
    private static String plat(String s) { return s.replace('\u00a0', ' ').replace('\u202f', ' ').replace('’', '\''); }

    /** Dictée : Claude écrit parfois un brouillon, « Hmm… », puis recommence tout. On ne garde que la reprise, si une remarque que la
     *  personne n'a pas dictée est suivie d'une phrase qui recommence comme le texte. Même règle que sansBrouillon() de js/app.js. */
    static String sansBrouillon(String s, String dicte) {
        String net = s.trim(), t = plat(net), d = plat(dicte).toLowerCase(java.util.Locale.ROOT);
        java.util.regex.Matcher m = REPRISE.matcher(t);
        int premiere = -1, fin = -1;
        while (m.find()) if (!d.contains(m.group(1).toLowerCase(java.util.Locale.ROOT).replaceAll("[ ,:]+$", ""))) { if (premiere < 0) premiere = m.start(); fin = m.end(); }
        if (premiere < 8) return s;
        m = DEBUT.matcher(t);
        for (int i = fin; m.find(i); ) {
            i = m.end();
            if (t.regionMatches(0, t, i, 8)) return net.substring(i);
            if (i >= t.length()) break;
        }
        return s;
    }

    // MARK: contexte pour Voxtral (v53) : même règle que termes() et dernierePhrase() de js/app.js et IA.swift

    private static final java.util.regex.Pattern FIN_PHRASE = java.util.regex.Pattern.compile("[.!?:;…]$");

    // Jamais l'option UNICODE_CHARACTER_CLASS : Android la refuse (exception, donc plantage du clavier, de la 1.53 à la
    // 1.55). Inutile de toute façon, \p{L}, \p{Lu} et \p{N} connaissent déjà tous les alphabets.
    private static final java.util.regex.Pattern MAJUSCULE = java.util.regex.Pattern.compile("\\p{Lu}"),
            LETTRE = java.util.regex.Pattern.compile("\\p{L}"), CHIFFRE = java.util.regex.Pattern.compile("\\p{N}"),
            DEBUT_MAJUSCULE = java.util.regex.Pattern.compile("^\\p{Lu}"),
            FIN_GROUPE = java.util.regex.Pattern.compile("[,;:.!?)…]$"), DEBUT_GROUPE = java.util.regex.Pattern.compile("^[(«\"“]");

    private static boolean cherche(java.util.regex.Pattern motif, String s) { return motif.matcher(s).find(); }

    /** Noms propres, sigles, mots techniques et adresses mail d'un texte, du plus proche du curseur (la fin) au plus loin. */
    static List<String> termes(String texte, boolean tous, int max) {
        List<String> bruts = new ArrayList<>(); List<Boolean> lignes = new ArrayList<>(), debuts = new ArrayList<>();
        if (texte != null) {
            java.util.regex.Matcher mt = java.util.regex.Pattern.compile("(\\s*)(\\S+)").matcher(texte);
            while (mt.find()) {
                boolean ligne = !bruts.isEmpty() && mt.group(1).contains("\n");
                String prec = bruts.isEmpty() ? null : bruts.get(bruts.size() - 1);
                bruts.add(mt.group(2)); lignes.add(ligne);
                debuts.add(prec == null || ligne || FIN_PHRASE.matcher(prec).find() || prec.matches("^[-•*0-9]+[.)]?$"));
            }
        }
        List<String> garde = new ArrayList<>(); java.util.Set<String> vus = new java.util.HashSet<>();
        List<String> groupe = new ArrayList<>();
        for (int i = bruts.size() - 1; i >= 0 && garde.size() < max; i--) {
            String brut = bruts.get(i);
            String m = brut.replaceAll("^[^\\p{L}\\p{N}@]+|[^\\p{L}\\p{N}]+$", "")
                    .replaceAll("^(?i:[ldjmnstc]|qu|jusqu|lorsqu|puisqu)['’](?=\\p{L})", "");
            boolean etiquette = brut.endsWith(":") || (i + 1 < bruts.size() && bruts.get(i + 1).equals(":"));
            int n = m.codePointCount(0, m.length());
            boolean bon = !etiquette && n >= 2 && n <= 40 && (
                    m.matches("^\\S+@\\S+\\.\\S+$")
                    || (cherche(MAJUSCULE, m.substring(m.offsetByCodePoints(0, 1))) && cherche(LETTRE, m))
                    || (cherche(LETTRE, m) && cherche(CHIFFRE, m))
                    || (cherche(DEBUT_MAJUSCULE, m) && (tous || !debuts.get(i))));
            if (cherche(FIN_GROUPE, brut) || (i + 1 < bruts.size() && lignes.get(i + 1))) pousser(groupe, garde, vus);
            if (bon && groupe.size() < 4) groupe.add(0, m);
            else { pousser(groupe, garde, vus); if (bon) groupe.add(0, m); }
            if (cherche(DEBUT_GROUPE, brut)) pousser(groupe, garde, vus);
        }
        pousser(groupe, garde, vus);
        return garde.size() > max ? new ArrayList<>(garde.subList(0, max)) : garde;
    }

    private static void pousser(List<String> groupe, List<String> garde, java.util.Set<String> vus) {
        if (!groupe.isEmpty()) {
            String g = String.join(" ", groupe);
            if (vus.add(g.toLowerCase(java.util.Locale.ROOT))) garde.add(g);
        }
        groupe.clear();
    }

    /** La dernière phrase avant le curseur (200 caractères au plus), en texte libre pour Voxtral. */
    static String dernierePhrase(String texte) {
        String t = texte == null ? "" : texte.trim();
        if (t.isEmpty()) return "";
        String[] morceaux = t.replaceAll("([.!?…])\\s+", "$1\n").split("\n");
        String p = "";
        for (String x : morceaux) if (!x.trim().isEmpty()) p = x.trim();
        if (p.length() <= 200) return p;
        return p.substring(p.length() - 200).replaceFirst("^\\S*\\s", "").trim();
    }

    // MARK: transcription

    /** Voxtral seul (choix de Fabien le 15/12, v52 : plus du tout de Groq, plus de secours). */
    static String transcrire(File wav, JSONObject c, List<String> biais) throws Erreur {
        double secondes = Math.max(1, (wav.length() - 44) / 32000.0);
        int delai = (int) Math.max(25, 10 + 0.5 * secondes); // sans secours : on attend une réponse tardive avant de réessayer
        List<String> vocabulaire = Reglages.liste(c.optJSONArray("vocabulaire"));
        if (vocabulaire.size() > 100) vocabulaire = new ArrayList<>(vocabulaire.subList(0, 100));
        // v53 : en plus du dictionnaire, les noms qui entourent la dictée et la phrase d'avant
        List<String> contexte = new ArrayList<>(vocabulaire);
        java.util.Set<String> vus = new java.util.HashSet<>();
        for (String v : vocabulaire) vus.add(v.toLowerCase(java.util.Locale.ROOT));
        int ajoutes = 0;
        if (biais != null) for (String b : biais) if (ajoutes < 41 && vus.add(b.toLowerCase(java.util.Locale.ROOT))) { contexte.add(b); ajoutes++; }
        byte[] audio = lire(wav);
        try {
            return transcrireMistral(audio, "dictee.wav", Reglages.cle(c, "mistral"), MODELES_VOXTRAL,
                    c.optString("langue", ""), contexte, Reglages.relais(c, "mistral"), delai)[0];
        } catch (Erreur e) {
            if (!e.tropLong || ajoutes == 0) throw e;
            // Contexte trop long pour Voxtral : le dictionnaire seul
            return transcrireMistral(audio, "dictee.wav", Reglages.cle(c, "mistral"), MODELES_VOXTRAL,
                    c.optString("langue", ""), vocabulaire, Reglages.relais(c, "mistral"), delai)[0];
        }
    }

    static String transcrireAvecEssais(File wav, JSONObject c) throws Erreur { return transcrireAvecEssais(wav, c, null, 3); }

    /** 3 essais, comme l'appli web et l'iPhone. Pas d'attente après le dernier : il n'y a plus rien à attendre. */
    static String transcrireAvecEssais(File wav, JSONObject c, List<String> biais, int essais) throws Erreur {
        Erreur derniere = new Erreur("Transcription impossible.");
        for (int essai = 0; essai < essais; essai++) {
            try { return transcrire(wav, c, biais); }
            catch (Erreur e) { if (e.definitif) throw e; derniere = e; }
            if (Annulation.oui()) break;
            if (essai < essais - 1) dormir(1500L * (essai + 1));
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
            for (String mot : contexte) { if (n++ >= 141) break; if (!mot.trim().isEmpty()) m.champ("context_bias", mot); }
            Reponse r = poster(url, "Bearer " + cle, null, m, delai, "Mistral");
            JSONObject j = r.json();
            if (r.code == 200 && j != null) return new String[]{ j.optString("text", "").trim(), modele };
            if (r.code == 401 || r.code == 403) throw new Erreur("Clé Mistral refusée.").definitif().pause();
            // 402 : pas de crédit (l'offre gratuite de Mistral n'a plus d'API depuis le 25/11/2026)
            if (r.code == 402) throw new Erreur("Mistral : plus de crédit.").definitif().pause();
            if (r.code == 429) throw new Erreur("Mistral : quota atteint pour l'instant.").pause();
            String detail = j != null ? j.optString("message", j.has("detail") ? String.valueOf(j.opt("detail")) : "") : r.texte();
            if (detail.length() > 200) detail = detail.substring(0, 200);
            derniere = "Mistral (" + modele + ") : erreur " + r.code + " " + detail;
            if (r.code == 404) continue; // modèle inconnu : le suivant
            if (r.code == 400 && detail.matches("(?is).*too.?long.*")) { Erreur e = new Erreur(derniere); e.tropLong = true; throw e; }
            if (r.code == 400 || r.code == 422) {
                Erreur e = new Erreur(derniere);
                if (nomFichier.endsWith(".wav")) throw e.refuse();
                e.format = true; e.code = "format"; throw e; // la page renverra le même son en WAV
            }
            break;
        }
        throw new Erreur(derniere);
    }

    // MARK: Claude (API Messages, même requête que js/ia.js et IA.swift)

    static final int JETONS = 16000; // la réflexion compte dedans

    /** delai : attente d'une réponse en secondes, à chaque essai (2 au plus). */
    static String claude(String systeme, String message, int maxTokens, String effort, int delai, JSONObject c) throws Erreur {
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
                Reponse r = envoyer(url, null, entetes, "application/json", octets, delai, "Claude");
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
            if (Annulation.oui()) break;
            if (essai == 0) dormir(2000L * (essai + 1));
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

    /** POST ; `delai` borne l'attente de la réponse (au-delà, on réessaie). */
    static Reponse envoyer(String url, String auth, Map<String, String> entetes, String type, byte[] corps, int delai, String nom) throws Erreur {
        HttpURLConnection c = null;
        final Annulation a = Annulation.COURANTE.get();
        try {
            if (Annulation.oui()) throw new Erreur("Annulé.").definitif();
            c = (HttpURLConnection) new URL(url).openConnection();
            if (a != null) synchronized (a.ouvertes) { a.ouvertes.add(c); }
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
            if (a != null && c != null) synchronized (a.ouvertes) { a.ouvertes.remove(c); }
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
