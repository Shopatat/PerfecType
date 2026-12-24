package fr.shopatat.perfectype;

import android.content.Context;
import android.content.SharedPreferences;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.util.ArrayList;
import java.util.List;

/**
 * Ce que l'appli web (js/app.js, configurerClavier) donne au clavier, et ce que le clavier rend à l'appli.
 * Sur Android, le clavier tourne dans le même processus que l'appli : de simples préférences suffisent
 * (sur iPhone il faut un App Group et une session d'écoute dans l'appli, voir appli-ios).
 */
final class Reglages {
    private Reglages() {}

    static SharedPreferences p(Context c) {
        return c.getApplicationContext().getSharedPreferences("perfectype", Context.MODE_PRIVATE);
    }

    // MARK: configuration envoyée par la page (clés, adresses du relais, modèle, prompts déjà construits)

    static void garderConfig(Context c, JSONObject config) {
        // Retour haptique et sons à part : lus à chaque touche, sans relire toute la configuration (prompts compris)
        p(c).edit().putString("config", config.toString())
                .putFloat("haptique", (float) config.optDouble("haptique", 0.75))
                .putBoolean("sons", config.optBoolean("sons", true)).apply();
    }

    static JSONObject config(Context c) {
        try { return new JSONObject(p(c).getString("config", "{}")); }
        catch (JSONException e) { return new JSONObject(); }
    }

    static String cle(JSONObject cfg, String service) {
        JSONObject cles = cfg.optJSONObject("cles");
        return cles == null ? "" : cles.optString(service, "");
    }

    static String relais(JSONObject cfg, String service) {
        JSONObject a = cfg.optJSONObject("adresses");
        return a == null ? "" : a.optString(service, "");
    }

    static List<String> liste(JSONArray a) {
        List<String> l = new ArrayList<>();
        if (a == null) return l;
        for (int i = 0; i < a.length(); i++) {
            String s = a.optString(i, "");
            if (!s.isEmpty()) l.add(s);
        }
        return l;
    }

    /** Formes cochées dans Réglages › Formes (Auto, Email, Message…), chacune avec son prompt. */
    static List<JSONObject> formes(JSONObject cfg) {
        List<JSONObject> l = new ArrayList<>();
        JSONArray a = cfg.optJSONArray("formes");
        if (a == null) return l;
        for (int i = 0; i < a.length(); i++) {
            JSONObject f = a.optJSONObject(i);
            if (f != null && !f.optString("id").isEmpty() && !f.optString("systeme").isEmpty()) l.add(f);
        }
        return l;
    }

    /** La forme choisie dans le clavier ; si elle a été éteinte dans l'appli, la première allumée (comme sur iPhone). */
    static JSONObject formeActive(Context c, JSONObject cfg) {
        List<JSONObject> l = formes(cfg);
        String id = p(c).getString("forme", "auto");
        for (JSONObject f : l) if (f.optString("id").equals(id)) return f;
        return l.isEmpty() ? null : l.get(0);
    }

    static void choisirForme(Context c, String id) { p(c).edit().putString("forme", id).apply(); }

    static double haptique(Context c) { return p(c).getFloat("haptique", 0.75f); }
    static boolean sons(Context c) { return p(c).getBoolean("sons", true); }

    // MARK: historique des dictées du clavier (rangé par la page à la prochaine ouverture, en deux temps)

    static synchronized void ajouterHistorique(Context c, String texte, String brut, String mode, String forme, double secondes, JSONArray doutes) {
        try {
            JSONArray l = historique(c);
            JSONObject e = new JSONObject();
            e.put("t", texte); e.put("raw", brut); e.put("mode", mode); e.put("forme", forme);
            e.put("d", (double) System.currentTimeMillis());
            if (secondes > 0) e.put("s", Math.round(secondes * 10) / 10.0); // durée de l'écoute, pour Activité
            if (doutes != null && doutes.length() > 0) e.put("doutes", doutes);
            l.put(e);
            JSONArray garde = new JSONArray();
            for (int i = Math.max(0, l.length() - 300); i < l.length(); i++) garde.put(l.get(i));
            p(c).edit().putString("historique", garde.toString()).apply();
        } catch (JSONException ignore) {}
    }

    static synchronized JSONArray historique(Context c) {
        try { return new JSONArray(p(c).getString("historique", "[]")); }
        catch (JSONException e) { return new JSONArray(); }
    }

    static synchronized void oublierHistorique(Context c, double jusqua) {
        JSONArray l = historique(c), reste = new JSONArray();
        for (int i = 0; i < l.length(); i++) {
            JSONObject e = l.optJSONObject(i);
            if (e != null && e.optDouble("d", 0) > jusqua) reste.put(e);
        }
        p(c).edit().putString("historique", reste.toString()).apply();
    }

    // MARK: consigne donnée par un appui maintenu (« le prochain, c'est un mail pour mon patron »)

    static void garderConsigne(Context c, String titre, String texte) {
        p(c).edit().putString("consigneTitre", titre).putString("consigneTexte", texte).apply();
    }

    /** La consigne en attente, effacée (elle vaut pour une seule dictée) : {titre, texte}, ou null. */
    static String[] prendreConsigne(Context c) {
        SharedPreferences s = p(c);
        String t = s.getString("consigneTexte", null);
        if (t == null) return null;
        s.edit().remove("consigneTexte").remove("consigneTitre").apply();
        return new String[]{ s.getString("consigneTitre", ""), t };
    }

    // MARK: mots corrigés après une mauvaise écoute, rendus à la page qui les range dans le dictionnaire

    static synchronized void ajouterMots(Context c, List<String> mots) {
        List<String> l = liste(motsJson(c));
        for (String m : mots) if (!l.contains(m)) l.add(m);
        JSONArray a = new JSONArray();
        for (int i = Math.max(0, l.size() - 50); i < l.size(); i++) a.put(l.get(i));
        p(c).edit().putString("motsAppris", a.toString()).apply();
    }

    static synchronized JSONArray prendreMots(Context c) {
        JSONArray a = motsJson(c);
        p(c).edit().remove("motsAppris").apply();
        return a;
    }

    private static JSONArray motsJson(Context c) {
        try { return new JSONArray(p(c).getString("motsAppris", "[]")); }
        catch (JSONException e) { return new JSONArray(); }
    }

    // MARK: dictée qui n'a pas pu aller au bout (réseau coupé, Claude indisponible) : gardée pour « Réessayer »

    static File dossierAttente(Context c) {
        File d = new File(c.getFilesDir(), "attente");
        //noinspection ResultOfMethodCallIgnored
        d.mkdirs();
        return d;
    }

    /**
     * textes[i] null = morceau pas encore transcrit, dont l'audio est fichiers[i] (déplacé dans le dossier d'attente).
     * Une seule dictée gardée à la fois, la plus récente.
     */
    static synchronized void garderAttente(Context c, String mode, String contexte, String appli, String presse, String forme,
                                           List<String> textes, List<File> fichiers) {
        try {
            File dos = dossierAttente(c);
            JSONArray t = new JSONArray(), f = new JSONArray();
            List<String> gardes = new ArrayList<>();
            for (int i = 0; i < textes.size(); i++) {
                String texte = textes.get(i);
                File fichier = i < fichiers.size() ? fichiers.get(i) : null;
                if (texte != null || fichier == null || !fichier.exists()) {
                    t.put(texte == null ? "" : texte); f.put(JSONObject.NULL); continue; // audio disparu : compté vide
                }
                File cible = new File(dos, fichier.getName());
                if (!cible.equals(fichier) && !fichier.renameTo(cible)) cible = fichier;
                t.put(JSONObject.NULL); f.put(cible.getName()); gardes.add(cible.getName());
            }
            JSONObject o = new JSONObject();
            o.put("mode", mode); o.put("contexte", contexte); o.put("appli", appli); o.put("presse", presse);
            o.put("forme", forme); o.put("textes", t); o.put("fichiers", f); o.put("date", System.currentTimeMillis());
            p(c).edit().putString("attente", o.toString()).apply();
            String[] noms = dos.list();
            if (noms != null) for (String n : noms) if (!gardes.contains(n)) //noinspection ResultOfMethodCallIgnored
                new File(dos, n).delete();
        } catch (JSONException ignore) {}
    }

    static synchronized JSONObject attente(Context c) {
        String s = p(c).getString("attente", null);
        if (s == null) return null;
        try {
            JSONObject o = new JSONObject(s);
            // Plus d'un jour : elle n'a sans doute plus rien à faire là (comme sur iPhone)
            if (System.currentTimeMillis() - o.optLong("date", 0) > 24L * 3600 * 1000) { oublierAttente(c); return null; }
            return o;
        } catch (JSONException e) { return null; }
    }

    static synchronized void oublierAttente(Context c) {
        p(c).edit().remove("attente").apply();
        File dos = dossierAttente(c);
        String[] noms = dos.list();
        if (noms != null) for (String n : noms) //noinspection ResultOfMethodCallIgnored
            new File(dos, n).delete();
    }
}
