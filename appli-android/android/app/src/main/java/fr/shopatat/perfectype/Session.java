package fr.shopatat.perfectype;

import android.content.Context;
import android.os.Handler;
import android.os.Looper;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.UUID;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Une dictée du clavier, du micro au texte : morceaux transcrits pendant qu'on parle, puis Claude,
 * avec les prompts que l'appli web a construits (même travail que Session.swift sur iPhone, sans la session
 * d'écoute en arrière-plan : sur Android le clavier écoute lui-même).
 */
final class Session {
    interface Vue {
        void etat(String etat, String message);   // « ecoute », « travail », « repos », « erreur »
        void niveau(float n);
        /** Texte prêt. appli : celle où il a été dicté. demande : réponse à une Demande ; remplace : elle a retravaillé le texte visé.
         *  Faux si l'insertion n'a pas pu se faire. */
        boolean deposer(String texte, String appli, boolean demande, boolean remplace, List<String> doutes);
    }

    static final class Dictee {
        final String id = UUID.randomUUID().toString();   // son dossier dans EnAttente
        final IA.Annulation annulation = new IA.Annulation();
        String mode, contexte, appli, presse;
        String precedente = "";                       // v53 : dictée d'avant dans la même appli (moins de 15 min), pour Claude
        List<String> biais = new ArrayList<>();       // v53 : noms et phrase d'avant, pour Voxtral (context_bias)
        long debut = System.currentTimeMillis(), fin;
        final List<Future<String>> taches = new ArrayList<>();
        final List<File> fichiers = new ArrayList<>();
        volatile String erreur;
        volatile boolean enregistree; // le dernier morceau est arrivé
        int generation;
        boolean discret;                              // champ privé : cette dictée ne servira pas de contexte à la suivante
    }

    private final Context ctx;
    private volatile Vue vue;
    private final Handler principal = new Handler(Looper.getMainLooper());
    // Attachées à l'appli, pas au clavier : en changer (ou le fermer) n'arrête plus une dictée en route (24/12)
    private static final ExecutorService transcriptions = Executors.newFixedThreadPool(3);
    private static final ExecutorService travaux = Executors.newCachedThreadPool();
    private Enregistreur micro;
    private Dictee dictee;
    private Future<?> travailEnCours;
    private IA.Annulation annulation;                 // celle du travail en cours
    private String idEnCours;                         // sa dictée
    private boolean renvoi;                           // c'est une dictée gardée qui repart
    /** Augmente à chaque « ✕ » : un travail lancé avant ne dépose plus rien. */
    private volatile int generation;

    /** Dernière dictée mise au propre (v53) : la suivante dans la même appli, moins de 15 min après, la voit en <precedente>. */
    private volatile String derniereTexte = "", derniereAppli = "";
    private volatile long derniereDate;

    Session(Context c, Vue v) { ctx = c.getApplicationContext(); vue = v;
        EnAttente.auLancement(new File(ctx.getFilesDir(), "attente"), Reglages.p(ctx).getString("attente", null));
        Reglages.p(ctx).edit().remove("attente").apply();
    }

    boolean ecoute() { return dictee != null; }

    /** mode : « dicter » ou « demande ». contexte : texte déjà écrit (dicter) ou texte visé (demande). discret : champ privé. */
    void demarrer(String mode, String contexte, String appli, String presse, long ignorerMs, boolean discret) {
        if (dictee != null) return;
        final Dictee d = new Dictee();
        d.mode = mode; d.contexte = contexte == null ? "" : contexte; d.appli = appli == null ? "" : appli; d.presse = presse == null ? "" : presse;
        d.generation = generation; d.discret = discret;
        // Contexte (v53) : la dictée d'avant au même endroit, et pour Voxtral les noms qui entourent la dictée
        if ("dicter".equals(mode) && !discret && !d.appli.isEmpty() && d.appli.equals(derniereAppli)
                && System.currentTimeMillis() - derniereDate < 15 * 60_000L && !derniereTexte.isEmpty()
                && !d.contexte.contains(derniereTexte.substring(0, Math.min(80, derniereTexte.length())))) {
            d.precedente = derniereTexte.length() > 1500 ? derniereTexte.substring(derniereTexte.length() - 1500) : derniereTexte;
        }
        try {
            String autour = d.contexte.length() > 4000 ? d.contexte.substring(d.contexte.length() - 4000) : d.contexte;
            List<String> b = new ArrayList<>(IA.termes(autour, false, 30));
            b.addAll(IA.termes(d.precedente, false, 30));
            if (b.size() > 40) b = new ArrayList<>(b.subList(0, 40));
            String phrase = "dicter".equals(mode) ? IA.dernierePhrase(d.contexte) : "";
            if (!phrase.isEmpty()) b.add(phrase);
            d.biais = b;
        } catch (RuntimeException e) {
            // Ce contexte aide Voxtral, rien de plus : il ne doit jamais empêcher de dicter
            android.util.Log.w("PerfecType", "Contexte de la dictée ignoré", e);
        }
        dictee = d;
        micro = new Enregistreur(new Enregistreur.Ecouteur() {
            @Override public void niveau(float n) { principal.post(() -> { if (dictee == d) vue.niveau(n); }); }
            @Override public void morceau(byte[] pcm, double secondes, boolean dernier) { envoyerMorceau(d, pcm, dernier); }
            @Override public void erreur(String message) {
                principal.post(() -> { if (dictee == d) { dictee = null; EnAttente.garder(d.id); vue.etat("erreur", message); } });
            }
        }, 20, 45, ignorerMs); // Voxtral (~4 s par morceau) : morceaux de 20 à 45 s, le dernier, attendu à l'arrêt, reste court
        vue.etat("ecoute", "");
        micro.demarrer();
    }

    /** Fin de l'écoute : le dernier morceau part, puis la mise au propre. */
    void arreter() {
        final Dictee d = dictee;
        if (d == null) return;
        d.fin = System.currentTimeMillis();
        dictee = null;
        final Enregistreur m = micro;
        micro = null;
        if (m != null) m.arreter(); // tout de suite : le micro s'éteint dès l'appui
        vue.etat("travail", "");
        annulation = d.annulation; idEnCours = d.id; renvoi = false;
        travailEnCours = travaux.submit(() -> {
            IA.Annulation.COURANTE.set(d.annulation);
            // Le fil du micro envoie le dernier morceau juste après l'arrêt : on l'attend (2 s au plus)
            long limite = System.currentTimeMillis() + 2000;
            while (!d.enregistree && System.currentTimeMillis() < limite) IA.dormir(20);
            finir(d);
        });
    }

    /** « ✕ » pendant « Je polis… » : le travail en cours s'arrête, envois compris. Une nouvelle dictée est annulée, une dictée
     *  renvoyée se remet en attente. Celles qui attendaient déjà ne bougent pas. */
    void abandonner() {
        generation++;
        if (annulation != null) annulation.annuler();
        if (travailEnCours != null) travailEnCours.cancel(true);
        if (idEnCours != null) { if (renvoi) EnAttente.garder(idEnCours); else EnAttente.oublier(idEnCours); }
        idEnCours = null; annulation = null;
        vue.etat("repos", "");
    }

    private void envoyerMorceau(Dictee d, byte[] pcm, boolean dernier) {
        if (d.annulation.faite) { if (dernier) d.enregistree = true; return; } // « ✕ » : ne pas recréer sa fiche
        JSONObject fiche = new JSONObject();
        try {
            fiche.put("id", d.id).put("date", d.debut).put("mode", d.mode).put("contexte", d.contexte).put("appli", d.appli)
                    .put("presse", d.presse).put("precedente", d.precedente).put("forme", idForme()).put("discret", d.discret);
        } catch (Exception ignore) {}
        if (pcm.length < Enregistreur.TAUX * 2 * 0.3) { // moins de 0,3 s : rien à transcrire
            EnAttente.ajouterMorceau(fiche, null);
            synchronized (d) { d.fichiers.add(null); d.taches.add(transcriptions.submit(() -> "")); }
            if (dernier) d.enregistree = true;
            return;
        }
        final int rang;
        synchronized (d) { rang = d.taches.size(); }
        File f = new File(EnAttente.dossier(d.id), "morceau-" + rang + ".wav");
        try (FileOutputStream o = new FileOutputStream(f)) { o.write(IA.wav(pcm)); }
        catch (Exception e) { d.erreur = "Audio impossible à enregistrer."; }
        EnAttente.ajouterMorceau(fiche, f.getName());
        final JSONObject c = Reglages.config(ctx);
        synchronized (d) {
            d.fichiers.add(f);
            d.taches.add(transcriptions.submit(() -> {
                IA.Annulation.COURANTE.set(d.annulation);
                try {
                    String t = IA.transcrireAvecEssais(f, c, d.biais, 3);
                    EnAttente.noterTexte(d.id, rang, t);
                    return t;
                } catch (IA.Erreur e) {
                    if (e.illisible) { EnAttente.noterTexte(d.id, rang, ""); return ""; }
                    d.erreur = e.getMessage();
                    return null;
                }
            }));
        }
        if (dernier) d.enregistree = true;
    }

    private void finir(Dictee d) {
        final int gen = d.generation;
        List<String> textes = new ArrayList<>();
        List<Future<String>> taches;
        List<File> fichiers;
        synchronized (d) { taches = new ArrayList<>(d.taches); fichiers = new ArrayList<>(d.fichiers); }
        for (Future<String> t : taches) {
            try { textes.add(t.get()); } catch (Exception e) { if (gen != generation) return; textes.add(null); }
        }
        // Morceau raté pendant la dictée (tunnel, réseau coupé…) : un dernier essai, le réseau est peut-être revenu.
        // Tous à la fois et une seule tentative chacun : hors réseau, on le sait en quelques secondes
        JSONObject c = Reglages.config(ctx);
        List<Future<String>> secours = new ArrayList<>();
        for (int i = 0; i < textes.size(); i++) {
            final File f = textes.get(i) != null || i >= fichiers.size() ? null : fichiers.get(i);
            final int rang = i;
            secours.add(f == null ? null : transcriptions.submit(() -> {
                IA.Annulation.COURANTE.set(d.annulation);
                try {
                    String t = IA.transcrireAvecEssais(f, c, d.biais, 1);
                    EnAttente.noterTexte(d.id, rang, t);
                    return t;
                } catch (IA.Erreur e) {
                    if (e.illisible) return "";
                    d.erreur = e.getMessage();
                    return null;
                }
            }));
        }
        for (int i = 0; i < secours.size(); i++) {
            if (secours.get(i) == null) continue;
            try { textes.set(i, secours.get(i).get()); } catch (Exception e) { if (gen != generation) return; }
        }
        if (gen != generation) return;
        String forme = idForme();
        double secondes = d.fin > d.debut ? (d.fin - d.debut) / 1000.0 : 0;
        EnAttente.completer(d.id, forme, secondes);
        if (textes.contains(null)) {
            // Rien n'est perdu : l'audio des morceaux ratés est gardé, toucher le message relance
            EnAttente.garder(d.id);
            echec((d.erreur != null ? d.erreur : "La transcription a échoué.") + " Dictée gardée : touche ici pour réessayer.");
            return;
        }
        if (lisser(gen, d.id, d.appli, d.mode, assembler(textes), d.contexte, d.appli, d.presse, forme, true, secondes, d.precedente, d.discret)) EnAttente.oublier(d.id);
    }

    private String idForme() { return Reglages.p(ctx).getString("forme", "auto"); }

    private static String assembler(List<String> textes) {
        StringBuilder b = new StringBuilder();
        for (String t : textes) if (t != null && !t.isEmpty()) { if (b.length() > 0) b.append(' '); b.append(t); }
        return b.toString();
    }

    /** « ✕ » à côté de « Une dictée attend » : celle que « Réessayer » prendrait. */
    void supprimerAttente() { EnAttente.supprimerPremiere(); vue.etat("repos", ""); }

    /** « Réessayer » : la plus ancienne dictée gardée repart (morceaux pas encore transcrits, puis Claude). ici : l'appli où l'on est. */
    void renvoyer(String ici) {
        final JSONObject a = EnAttente.reprendre();
        if (a == null) { vue.etat("erreur", "Plus de dictée à réessayer."); return; }
        final int gen = generation;
        final String id = a.optString("id");
        final IA.Annulation an = new IA.Annulation();
        annulation = an; idEnCours = id; renvoi = true;
        vue.etat("travail", "");
        travailEnCours = travaux.submit(() -> {
            IA.Annulation.COURANTE.set(an);
            JSONObject c = Reglages.config(ctx);
            JSONArray t = a.optJSONArray("textes");
            List<String> textes = new ArrayList<>();
            String raison = null;
            int n = t == null ? 0 : t.length();
            for (int i = 0; i < n; i++) {
                File fichier = EnAttente.audio(a, i);
                if (!t.isNull(i)) { textes.add(t.optString(i)); continue; }
                if (fichier == null || !fichier.exists() || fichier.length() <= 1024) { textes.add(""); continue; }
                if (raison != null) { textes.add(null); continue; } // le réseau manque encore : inutile d'essayer les suivants
                try { String x = IA.transcrireAvecEssais(fichier, c); EnAttente.noterTexte(id, i, x); textes.add(x); }
                catch (IA.Erreur e) { textes.add(e.illisible ? "" : null); if (!e.illisible) raison = e.getMessage(); }
            }
            if (gen != generation) return;
            if (textes.contains(null)) {
                EnAttente.garder(id);
                echec((raison != null ? raison : "Toujours pas de réseau.") + " Dictée gardée : touche ici pour réessayer.");
                return;
            }
            if (lisser(gen, id, ici, a.optString("mode"), assembler(textes), a.optString("contexte"), a.optString("appli"), a.optString("presse"),
                    a.optString("forme", "auto"), false, a.optDouble("secondes", 0), a.optString("precedente"), a.optBoolean("discret"))) EnAttente.oublier(id);
        });
    }

    static final SimpleDateFormat FORMAT_MAINTENANT = new SimpleDateFormat("EEEE d MMMM yyyy, HH'h'mm", Locale.FRANCE);

    /** Transcription complète → Claude → texte déposé. Si Claude ne répond pas, la transcription est gardée pour « Réessayer ». */
    //  Rend vrai quand la dictée est arrivée à bon port (ou vide) : sa fiche peut disparaître. ici : l'appli où le texte doit s'écrire.
    private boolean lisser(int gen, String id, String ici, String mode, String brut, String contexte, String appli, String presse, String idForme, boolean premiere, double secondes, String precedente, boolean discret) {
        if (brut.trim().isEmpty()) { echec("Je n'ai rien entendu."); return true; }
        JSONObject c = Reglages.config(ctx);
        if (c.optString("systeme").isEmpty()) { EnAttente.garder(id); echec("Ouvre PerfecType une fois pour régler le clavier."); return false; }
        String[] consigne = null;
        try {
            if (mode.equals("demande")) {
                // Avec un texte visé : Claude le remplace (<remplace>) ou ajoute à la suite (<texte>)
                boolean surTexte = !contexte.trim().isEmpty() && !c.optString("demandeTexteSysteme").isEmpty() && !c.optString("demandeTexteMessage").isEmpty();
                String maintenant;
                synchronized (FORMAT_MAINTENANT) { maintenant = FORMAT_MAINTENANT.format(new Date()); }
                String entete = "<maintenant>" + maintenant + "</maintenant>\n\n"
                        + (presse.trim().isEmpty() ? "" : "<presse_papiers>\n" + IA.echapper(presse) + "\n</presse_papiers>\n\n");
                String message = entete + (surTexte
                        ? c.optString("demandeTexteMessage").replace("{{TEXTE}}", IA.echapper(contexte)).replace("{{DEMANDE}}", IA.echapper(brut))
                        : c.optString("demandeMessage").replace("{{DEMANDE}}", IA.echapper(brut)));
                String rep = IA.claude(surTexte ? c.optString("demandeTexteSysteme") : c.optString("demandeSysteme"), message,
                        c.optInt("demandeMax", IA.JETONS), c.optString("demandeEffort", "medium"), 90, c);
                if (gen != generation) return false;
                String[] cons = extraire(rep, "consigne");
                if (cons != null && !cons[1].isEmpty()) {
                    String titre = cons[0] != null ? cons[0] : "Consigne";
                    Reglages.garderConsigne(ctx, titre, cons[1]);
                    echec("Consigne gardée : " + (cons[0] != null ? cons[0] : "pour la prochaine dictée") + ".");
                    return true;
                }
                String[] remp = surTexte ? extraire(rep, "remplace") : null;
                if (remp != null && !remp[1].isEmpty()) { deposer(remp[1], ici, brut, "demande", "", true, 0, new JSONArray()); return true; }
                String[] tx = extraire(rep, "texte");
                deposer((tx != null ? tx[1] : rep).trim(), ici, brut, "demande", "", false, 0, new JSONArray());
            } else {
                // La forme choisie dans le clavier (Auto par défaut) ; éteinte dans l'appli depuis : la première allumée
                JSONObject forme = null;
                for (JSONObject f : Reglages.formes(c)) if (f.optString("id").equals(idForme)) { forme = f; break; }
                if (forme == null && !Reglages.formes(c).isEmpty()) forme = Reglages.formes(c).get(0);
                String systeme = forme != null ? forme.optString("systeme") : c.optString("systeme");
                String systemeConsigne = forme != null ? forme.optString("systemeConsigne") : c.optString("systemeConsigne");
                consigne = Reglages.prendreConsigne(ctx);
                if (consigne != null && !systemeConsigne.isEmpty()) systeme = systemeConsigne.replace("{{CONSIGNE}}", consigne[1]);
                String deja = contexte.trim().isEmpty() ? "" : "<deja_ecrit>\n" + IA.echapper(contexte) + "\n</deja_ecrit>\n\n";
                // En Auto seulement : l'appli où l'on écrit guide la forme (Gmail → Email, WhatsApp → Message…), règle dans blocAuto()
                String nomAppli = forme != null && forme.optString("id").equals("auto") ? AppliHote.nom(appli) : null;
                String indice = nomAppli != null ? "<appli>" + IA.echapper(nomAppli) + "</appli>\n\n" : "";
                String avant = precedente == null || precedente.isEmpty() ? "" : "<precedente>\n" + IA.echapper(precedente) + "\n</precedente>\n\n";
                String texte = IA.claude(systeme, indice + avant + deja + "<transcription>\n" + IA.echapper(brut) + "\n</transcription>", IA.JETONS, c.optString("effort", "medium"), brut.length() < 1000 ? 45 : 90, c);
                if (gen != generation) return false;
                String label = forme != null ? forme.optString("label") : "";
                // Passages douteux : balises retirées du texte inséré, gardés pour l'Historique et le clavier
                JSONArray doutes = new JSONArray();
                String propre = extraireDoutes(texte, doutes);
                if (propre.trim().isEmpty() && motsUtiles(brut) >= 4 && !discret) {
                    // Claude n'a rien gardé alors qu'il y avait de vrais mots : ils vont dans l'Historique (même règle que l'appli)
                    if (premiere) Reglages.ajouterHistorique(ctx, brut, brut, mode, "Pas lissée", 0, null);
                    echec("Rien à écrire. La dictée est dans l'Historique.");
                    return true;
                }
                if (!propre.isEmpty() && !appli.isEmpty() && !discret) { derniereTexte = propre; derniereAppli = appli; derniereDate = System.currentTimeMillis(); }
                deposer(propre, ici, brut, "dicter", nomAppli != null ? label + " (" + nomAppli + ")" : label, false, secondes, doutes);
            }
            return true;
        } catch (IA.Erreur e) {
            if (consigne != null) Reglages.garderConsigne(ctx, consigne[0], consigne[1]); // elle vaudra pour l'essai suivant
            if (gen != generation) return false;
            EnAttente.garder(id);
            if (premiere && !mode.equals("demande")) Reglages.ajouterHistorique(ctx, brut, brut, mode, "Pas lissée", 0, null);
            echec(e.getMessage() + " Dictée gardée : touche ici pour réessayer.");
            return false;
        }
    }

    private void deposer(String texte, String ici, String brut, String mode, String forme, boolean remplace, double secondes, JSONArray doutes) {
        if (texte.isEmpty()) { echec("Je n'ai rien entendu."); return; }
        Reglages.ajouterHistorique(ctx, texte, brut, mode, forme, secondes, doutes);
        List<String> l = new ArrayList<>();
        for (int i = 0; i < doutes.length(); i++) { JSONObject o = doutes.optJSONObject(i); if (o != null) l.add(o.optString("t")); }
        principal.post(() -> {
            if (dictee != null) { Presse.copier(ctx, texte); return; } // une nouvelle écoute a commencé : texte au presse-papiers, sans toucher à l'écoute
            if (!vue.deposer(texte, ici, mode.equals("demande"), remplace, l)) Presse.copier(ctx, texte); // le champ a disparu : filet du presse-papiers
        });
    }

    private void echec(String m) {
        principal.post(() -> { if (dictee == null) vue.etat("erreur", m); });
    }

    private static final java.util.Set<String> VIDES = new java.util.HashSet<>(java.util.Arrays.asList(
            "euh", "heu", "hum", "hm", "hmm", "mh", "bah", "ben", "bon", "voilà", "genre", "du", "coup", "en", "fait"));
    static int motsUtiles(String s) {
        int n = 0;
        for (String m : s.toLowerCase(Locale.ROOT).split("[^\\p{L}]+")) if (!m.isEmpty() && !VIDES.contains(m)) n++;
        return n;
    }

    // MARK: lecture des réponses de Claude

    private static final Pattern DOUTE = Pattern.compile("<doute(?:\\s+entendu\\s*=\\s*\"([^\"]*)\")?\\s*>([\\s\\S]*?)</doute\\s*>", Pattern.CASE_INSENSITIVE);

    /** <doute entendu="à pli">appli</doute> → « appli » dans le texte, et {t: appli, e: à pli} dans la liste (5 au plus). */
    static String extraireDoutes(String s, JSONArray doutes) {
        Matcher m = DOUTE.matcher(s);
        StringBuilder r = new StringBuilder();
        int dernier = 0;
        while (m.find()) {
            String t = m.group(2);
            r.append(s, dernier, m.start()).append(t);
            dernier = m.end();
            String net = t.trim();
            if (net.isEmpty() || doutes.length() >= 5) continue;
            try {
                JSONObject d = new JSONObject().put("t", t);
                String e = m.group(1) == null ? "" : m.group(1).trim();
                if (!e.isEmpty() && !e.equals(net)) d.put("e", e);
                doutes.put(d);
            } catch (Exception ignore) {}
        }
        r.append(s.substring(dernier));
        return r.toString().replaceAll("(?i)</?doute\\b[^>]*>?", "");
    }

    /** <balise titre="…">texte</balise> → {titre (ou null), texte}. */
    static String[] extraire(String s, String balise) {
        Matcher m = Pattern.compile("<" + balise + "(?:\\s+titre=\"([^\"]*)\")?\\s*>([\\s\\S]*?)(?:</" + balise + ">|$)").matcher(s);
        if (!m.find()) return null;
        return new String[]{ m.group(1), m.group(2).trim() };
    }

    /** Le clavier disparaît (changement de clavier, arrêt par Android) : la dictée en route se finit sans lui. */
    void fermer() {
        vue = new Vue() {
            @Override public void etat(String e, String m) {}
            @Override public void niveau(float n) {}
            @Override public boolean deposer(String texte, String appli, boolean demande, boolean remplace, List<String> doutes) {
                android.widget.Toast.makeText(ctx, "Ta dictée est copiée.", android.widget.Toast.LENGTH_LONG).show();
                return false; // la session la copie
            }
        };
        arreter();
    }
}
