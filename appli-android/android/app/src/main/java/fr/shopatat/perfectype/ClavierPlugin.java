package fr.shopatat.perfectype;

import android.content.Intent;
import android.content.pm.PackageInfo;
import android.os.Build;
import android.provider.Settings;
import android.util.Base64;
import android.view.inputmethod.InputMethodInfo;
import android.view.inputmethod.InputMethodManager;

import androidx.activity.result.ActivityResult;

import com.getcapacitor.JSArray;
import com.getcapacitor.JSObject;
import com.getcapacitor.Plugin;
import com.getcapacitor.PluginCall;
import com.getcapacitor.PluginMethod;
import com.getcapacitor.annotation.ActivityCallback;
import com.getcapacitor.annotation.CapacitorPlugin;

import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Pont avec l'appli web (js/app.js), mêmes méthodes que ClavierPlugin.swift sur iPhone :
 * configurer (clés, modèle, dictionnaire et prompts pour le clavier), historique / oublier (dictées du clavier
 * à ranger), motsAppris, occupe, vibrer, transcrireMistral (Mistral refuse les appels d'une page, CORS).
 * En plus sur Android : version, etatClavier / activerClavier (Réglages › Clavier).
 */
@CapacitorPlugin(name = "Clavier")
public class ClavierPlugin extends Plugin {
    private final ExecutorService fils = Executors.newCachedThreadPool();

    @PluginMethod
    public void configurer(PluginCall call) {
        Reglages.garderConfig(getContext(), call.getData());
        call.resolve();
    }

    @PluginMethod
    public void historique(PluginCall call) {
        JSObject r = new JSObject();
        r.put("dictees", Reglages.historique(getContext()));
        call.resolve(r);
    }

    @PluginMethod
    public void oublier(PluginCall call) {
        Reglages.oublierHistorique(getContext(), call.getDouble("jusqua", 0.0));
        call.resolve();
    }

    @PluginMethod
    public void motsAppris(PluginCall call) {
        JSObject r = new JSObject();
        r.put("mots", Reglages.prendreMots(getContext()));
        call.resolve(r);
    }

    /** Le clavier écoute en ce moment : la page ne doit pas prendre le micro (« Écouter à l'ouverture »). */
    @PluginMethod
    public void occupe(PluginCall call) {
        JSObject r = new JSObject();
        r.put("occupe", ClavierService.ecouteEnCours);
        call.resolve(r);
    }

    /** La page n'a plus le droit de copier quand le texte arrive longtemps après l'appui : la coque le fait. */
    @PluginMethod
    public void copier(PluginCall call) {
        String t = call.getString("texte", "");
        boolean filet = call.getBoolean("auto", false);
        getActivity().runOnUiThread(() -> { Presse.copier(getContext(), t, filet); call.resolve(); });
    }

    /** La page a quelque chose à fermer (écoute, sous-page, autre onglet) : le geste Retour lui revient. */
    @PluginMethod
    public void retour(PluginCall call) {
        boolean actif = call.getBoolean("actif", false);
        getActivity().runOnUiThread(() -> { ((MainActivity) getActivity()).retourPourLaPage(actif); call.resolve(); });
    }

    @PluginMethod
    public void vibrer(PluginCall call) {
        String style = call.getString("style", "leger");
        double force = call.getDouble("force", 0.75);
        getActivity().runOnUiThread(() -> Vibreur.vibrer(getContext(), getActivity().getWindow().getDecorView(), style, force));
        call.resolve();
    }

    @PluginMethod
    public void transcrireMistral(PluginCall call) {
        String cle = call.getString("cle", ""), b64 = call.getString("audio", "");
        if (cle.isEmpty() || b64.isEmpty()) { call.reject("Clé Mistral ou audio manquant."); return; }
        fils.execute(() -> {
            try {
                byte[] audio = Base64.decode(b64, Base64.DEFAULT);
                List<String> modeles = Reglages.liste(call.getArray("modeles", null));
                if (modeles.isEmpty()) modeles = IA.MODELES_VOXTRAL;
                double secondes = audio.length / 16000.0; // estimation large (le délai sert de garde-fou)
                String[] r = IA.transcrireMistral(audio, call.getString("nom", "dictee.wav"), cle, modeles, call.getString("langue", ""),
                        Reglages.liste(call.getArray("contexte", new JSArray())), call.getString("adresse", ""),
                        (int) Math.max(20, 12 + 0.35 * secondes));
                JSObject o = new JSObject();
                o.put("text", r[0]); o.put("modele", r[1]);
                call.resolve(o);
            } catch (IA.Erreur e) {
                // Code lu par la page : « format » → elle renvoie le son en WAV ; « pause » → elle réessaie
                call.reject(e.getMessage(), e.format ? "format" : e.pause ? "pause" : e.illisible || e.refuse ? "illisible" : e.definitif ? "definitif" : "erreur");
            } catch (Exception e) {
                call.reject("Audio illisible.", "erreur");
            }
        });
    }

    private String contenuFichier;

    /** Sauvegarde (24/12) : Android n'a ni partage ni téléchargement dans une page d'appli. On demande où ranger le fichier,
     *  et la page n'annonce la réussite qu'une fois le fichier écrit. */
    @PluginMethod
    public void enregistrerFichier(PluginCall call) {
        contenuFichier = call.getString("contenu", "");
        call.getData().remove("contenu"); // Capacitor garde les options de l'appel pendant le choix : trop gros pour Android
        Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("application/json");
        i.putExtra(Intent.EXTRA_TITLE, call.getString("nom", "PerfecType-sauvegarde.json"));
        try { startActivityForResult(call, i, "fichierChoisi"); }
        catch (Exception e) { call.reject("Android ne propose pas d'endroit où ranger le fichier."); }
    }

    @ActivityCallback
    private void fichierChoisi(PluginCall call, ActivityResult r) {
        if (call == null) return;
        android.net.Uri u = r.getData() == null ? null : r.getData().getData();
        final String contenu = contenuFichier;
        contenuFichier = null;
        if (u == null) { call.resolve(new JSObject().put("ok", false)); return; } // annulé : rien à dire
        if (contenu == null) { call.reject("L'appli a redémarré entre-temps : recommence."); return; }
        fils.execute(() -> {
            try (java.io.OutputStream o = getContext().getContentResolver().openOutputStream(u, "wt")) {
                if (o == null) throw new java.io.IOException();
                o.write(contenu.getBytes(java.nio.charset.StandardCharsets.UTF_8));
            } catch (Exception e) { call.reject("Le fichier n'a pas pu être écrit."); return; }
            call.resolve(new JSObject().put("ok", true));
        });
    }

    @PluginMethod
    public void version(PluginCall call) {
        JSObject r = new JSObject();
        try {
            PackageInfo p = getContext().getPackageManager().getPackageInfo(getContext().getPackageName(), 0);
            r.put("nom", p.versionName);
            r.put("code", Build.VERSION.SDK_INT >= 28 ? p.getLongVersionCode() : p.versionCode);
        } catch (Exception ignore) {}
        call.resolve(r);
    }

    /** Le clavier PerfecType est-il activé dans Android, et est-ce le clavier en cours ? */
    @PluginMethod
    public void etatClavier(PluginCall call) {
        InputMethodManager imm = (InputMethodManager) getContext().getSystemService(android.content.Context.INPUT_METHOD_SERVICE);
        boolean active = false;
        String id = null;
        if (imm != null) for (InputMethodInfo i : imm.getEnabledInputMethodList()) {
            if (i.getPackageName().equals(getContext().getPackageName())) { active = true; id = i.getId(); }
        }
        String defaut = Settings.Secure.getString(getContext().getContentResolver(), Settings.Secure.DEFAULT_INPUT_METHOD);
        JSObject r = new JSObject();
        r.put("active", active);
        r.put("choisi", id != null && id.equals(defaut));
        r.put("micro", getContext().checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) == android.content.pm.PackageManager.PERMISSION_GRANTED);
        call.resolve(r);
    }

    /** etape « activer » : la liste des claviers d'Android ; « choisir » : le sélecteur de clavier. */
    @PluginMethod
    public void activerClavier(PluginCall call) {
        if ("choisir".equals(call.getString("etape"))) {
            InputMethodManager imm = (InputMethodManager) getContext().getSystemService(android.content.Context.INPUT_METHOD_SERVICE);
            getActivity().runOnUiThread(() -> { if (imm != null) imm.showInputMethodPicker(); });
        } else {
            Intent i = new Intent(Settings.ACTION_INPUT_METHOD_SETTINGS);
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            getContext().startActivity(i);
        }
        call.resolve();
    }
}
