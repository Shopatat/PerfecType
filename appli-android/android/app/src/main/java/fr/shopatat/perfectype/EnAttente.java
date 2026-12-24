package fr.shopatat.perfectype;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/**
 * Dictées du clavier pas encore arrivées à bon port, une par dossier (24/12 : avant, une seule, effacée par la suivante).
 * Même règle qu'EnAttente dans Partage.swift : fiche écrite dès le premier morceau, effacée une fois le texte déposé.
 * Ratée, ou retrouvée parce qu'Android avait arrêté le clavier en route : elle attend « Réessayer ».
 */
final class EnAttente {
    private EnAttente() {}

    private static final int MAX = 20;
    private static File racine;
    /** En cours dans ce processus : pas « en attente ». */
    private static final Set<String> vivantes = new HashSet<>();

    /** Au premier clavier du processus : ancienne fiche unique reprise, dossiers sans fiche effacés. */
    static synchronized void auLancement(File dossier, String ancienne) {
        if (racine != null) return;
        racine = dossier;
        //noinspection ResultOfMethodCallIgnored
        racine.mkdirs();
        if (ancienne != null) try {
            JSONObject o = new JSONObject(ancienne);
            String id = "ancienne-" + o.optLong("date");
            o.put("id", id);
            File d = dossier(id);
            JSONArray f = o.optJSONArray("fichiers");
            for (int i = 0; f != null && i < f.length(); i++) if (!f.isNull(i)) //noinspection ResultOfMethodCallIgnored
                new File(racine, f.optString(i)).renameTo(new File(d, f.optString(i)));
            ecrire(o);
        } catch (JSONException ignore) {}
        String[] noms = racine.list();
        if (noms != null) for (String n : noms) if (lire(n) == null) supprimer(new File(racine, n));
    }

    static synchronized File dossier(String id) {
        File d = new File(racine, id);
        //noinspection ResultOfMethodCallIgnored
        d.mkdirs();
        return d;
    }

    static File audio(JSONObject o, int i) {
        JSONArray f = o.optJSONArray("fichiers");
        return f == null || f.isNull(i) ? null : new File(new File(racine, o.optString("id")), f.optString(i));
    }

    /** Un morceau de plus, noté avant l'envoi. `base` ne sert qu'au premier. fichier null : morceau trop court, compté vide. */
    static synchronized void ajouterMorceau(JSONObject base, String fichier) {
        String id = base.optString("id");
        vivantes.add(id);
        JSONObject o = lire(id);
        if (o == null) o = base;
        try {
            if (o.optJSONArray("textes") == null) o.put("textes", new JSONArray()).put("fichiers", new JSONArray());
            o.getJSONArray("textes").put(fichier == null ? "" : JSONObject.NULL);
            o.getJSONArray("fichiers").put(fichier == null ? JSONObject.NULL : fichier);
        } catch (JSONException ignore) {}
        ecrire(o);
    }

    /** Le texte d'un morceau est arrivé : son audio ne sert plus. Sans effet si la dictée a été supprimée entre-temps. */
    static synchronized void noterTexte(String id, int i, String texte) {
        JSONObject o = lire(id);
        if (o == null) return;
        File f = audio(o, i);
        if (f != null) supprimer(f);
        try { o.getJSONArray("textes").put(i, texte); o.getJSONArray("fichiers").put(i, JSONObject.NULL); }
        catch (JSONException e) { return; }
        ecrire(o);
    }

    static synchronized void completer(String id, String forme, double secondes) {
        JSONObject o = lire(id);
        if (o == null) return;
        try { o.put("forme", forme).put("secondes", secondes); } catch (JSONException e) { return; }
        ecrire(o);
    }

    /** Pas arrivée au bout : elle attend « Réessayer ». */
    static synchronized void garder(String id) {
        vivantes.remove(id);
        List<JSONObject> l = toutes();
        for (int i = 0; i < l.size() - MAX; i++) oublier(l.get(i).optString("id"));
    }

    /** Son texte est arrivé (ou elle est annulée). */
    static synchronized void oublier(String id) { vivantes.remove(id); supprimer(new File(racine, id)); }

    /** La plus ancienne repart : elle n'est plus « en attente » jusqu'à garder ou oublier. */
    static synchronized JSONObject reprendre() {
        List<JSONObject> l = toutes();
        if (l.isEmpty()) return null;
        vivantes.add(l.get(0).optString("id"));
        return l.get(0);
    }

    /** « ✕ » : celle que « Réessayer » aurait prise. */
    static synchronized void supprimerPremiere() {
        List<JSONObject> l = toutes();
        if (!l.isEmpty()) oublier(l.get(0).optString("id"));
    }

    static synchronized int nombre() { return racine == null ? 0 : toutes().size(); }

    private static List<JSONObject> toutes() {
        List<JSONObject> l = new ArrayList<>();
        String[] noms = racine.list();
        if (noms != null) for (String n : noms) {
            JSONObject o = vivantes.contains(n) ? null : lire(n);
            if (o != null) l.add(o);
        }
        l.sort((a, b) -> Long.compare(a.optLong("date"), b.optLong("date")));
        return l;
    }

    private static JSONObject lire(String id) {
        try { return new JSONObject(new String(IA.toutLire(new FileInputStream(new File(new File(racine, id), "fiche.json"))), StandardCharsets.UTF_8)); }
        catch (IOException | JSONException e) { return null; }
    }

    private static void ecrire(JSONObject o) {
        File d = dossier(o.optString("id")), neuf = new File(d, "fiche.tmp");
        try (FileOutputStream s = new FileOutputStream(neuf)) { s.write(o.toString().getBytes(StandardCharsets.UTF_8)); }
        catch (IOException e) { return; }
        //noinspection ResultOfMethodCallIgnored
        neuf.renameTo(new File(d, "fiche.json")); // jamais une fiche à moitié écrite
    }

    private static void supprimer(File f) {
        File[] l = f.listFiles();
        if (l != null) for (File x : l) supprimer(x);
        //noinspection ResultOfMethodCallIgnored
        f.delete();
    }
}
