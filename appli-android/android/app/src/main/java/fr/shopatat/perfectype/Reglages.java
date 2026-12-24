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

    /** Gardée en mémoire (131 Ko de texte à relire, sinon, à chaque appui sur le micro). Jamais modifiée par ceux qui la lisent. */
    private static volatile JSONObject memoire;

    static void garderConfig(Context c, JSONObject config) {
        // Retour haptique et sons à part : lus à chaque touche, sans relire toute la configuration (prompts compris)
        p(c).edit().putString("config", config.toString())
                .putFloat("haptique", (float) config.optDouble("haptique", 0.75))
                .putBoolean("sons", config.optBoolean("sons", true)).apply();
        memoire = null; // relue du texte enregistré : la page garde peut-être l'objet reçu
    }

    static JSONObject config(Context c) {
        JSONObject m = memoire;
        if (m != null) return m;
        try { m = new JSONObject(p(c).getString("config", "{}")); }
        catch (JSONException e) { m = new JSONObject(); }
        memoire = m;
        return m;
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
}
