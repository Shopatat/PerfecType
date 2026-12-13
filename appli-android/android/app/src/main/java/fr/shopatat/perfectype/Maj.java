package fr.shopatat.perfectype;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageInfo;
import android.content.pm.PackageInstaller;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.widget.Toast;

import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/**
 * Mises à jour automatiques, comme l'appli PC : au plus toutes les 6 h, l'appli lit la version publiée sur GitHub
 * (release « android » du dépôt, android-version.json), télécharge le nouvel APK en silence, puis propose de
 * l'installer. Android demande toujours une confirmation (et, la première fois, d'autoriser PerfecType à installer
 * des applis). Les réglages, clés et historique sont gardés : même appli, même signature.
 */
final class Maj {
    private Maj() {}

    private static final String BASE = "https://github.com/Shopatat/PerfecType/releases/download/android/";
    private static final long INTERVALLE = 6 * 3600_000L;
    private static volatile boolean enCours;
    private static AlertDialog dialogue;

    static void verifier(Activity a) {
        SharedPreferences p = Reglages.p(a);
        Context ctx = a.getApplicationContext();
        // Une mise à jour déjà téléchargée (ou en attente de l'autorisation d'installer) : on la propose
        File pret = apkPret(ctx);
        if (pret != null) { proposer(a, pret); return; }
        if (enCours || System.currentTimeMillis() - p.getLong("majVerifiee", 0) < INTERVALLE) return;
        enCours = true;
        new Thread(() -> {
            try {
                JSONObject v = new JSONObject(new String(telecharger(BASE + "android-version.json", 64 * 1024), "UTF-8"));
                p.edit().putLong("majVerifiee", System.currentTimeMillis()).apply();
                long code = v.optLong("code", 0);
                if (code <= versionActuelle(ctx)) return;
                File dos = new File(ctx.getCacheDir(), "maj");
                //noinspection ResultOfMethodCallIgnored
                dos.mkdirs();
                File apk = new File(dos, "PerfecType-" + code + ".apk");
                byte[] octets = telecharger(BASE + "PerfecType.apk", 200 * 1024 * 1024);
                if (octets.length < 100_000 || octets[0] != 'P' || octets[1] != 'K') return; // pas un APK
                try (OutputStream o = new FileOutputStream(apk)) { o.write(octets); }
                PackageInfo info = ctx.getPackageManager().getPackageArchiveInfo(apk.getPath(), 0);
                long codeApk = info == null ? 0 : (Build.VERSION.SDK_INT >= 28 ? info.getLongVersionCode() : info.versionCode);
                if (info == null || !ctx.getPackageName().equals(info.packageName) || codeApk <= versionActuelle(ctx)) {
                    //noinspection ResultOfMethodCallIgnored
                    apk.delete(); return;
                }
                p.edit().putString("majApk", apk.getPath()).putString("majNom", v.optString("nom", "")).apply();
                a.runOnUiThread(() -> { if (!a.isFinishing() && !a.isDestroyed()) proposer(a, apk); });
            } catch (Exception ignore) {
                // pas de réseau : on réessaiera à la prochaine ouverture
            } finally {
                enCours = false;
            }
        }, "perfectype-maj").start();
    }

    /** L'APK téléchargé, s'il est toujours plus récent que l'appli installée. */
    private static File apkPret(Context ctx) {
        String chemin = Reglages.p(ctx).getString("majApk", null);
        if (chemin == null) return null;
        File f = new File(chemin);
        PackageInfo info = f.exists() ? ctx.getPackageManager().getPackageArchiveInfo(chemin, 0) : null;
        long code = info == null ? 0 : (Build.VERSION.SDK_INT >= 28 ? info.getLongVersionCode() : info.versionCode);
        if (code > versionActuelle(ctx)) return f;
        Reglages.p(ctx).edit().remove("majApk").apply();
        //noinspection ResultOfMethodCallIgnored
        f.delete();
        return null;
    }

    private static void proposer(Activity a, File apk) {
        if (dialogue != null && dialogue.isShowing()) return;
        if (Reglages.p(a).getBoolean("clavierEcoute", false)) return; // pas pendant une dictée
        String nom = Reglages.p(a).getString("majNom", "");
        dialogue = new AlertDialog.Builder(a)
                .setTitle("Nouvelle version de PerfecType")
                .setMessage((nom.isEmpty() ? "Une nouvelle version" : "La version " + nom) + " est prête. Tes réglages et ton historique sont gardés.")
                .setPositiveButton("Installer", (d, w) -> installer(a, apk))
                .setNegativeButton("Plus tard", (d, w) -> Reglages.p(a).edit().putLong("majVerifiee", System.currentTimeMillis()).apply())
                .create();
        dialogue.show();
    }

    private static void installer(Activity a, File apk) {
        PackageManager pm = a.getPackageManager();
        if (Build.VERSION.SDK_INT >= 26 && !pm.canRequestPackageInstalls()) {
            // Première fois : Android demande d'autoriser PerfecType à installer des applis ; au retour, on repropose
            Toast.makeText(a, "Autorise PerfecType à installer sa mise à jour, puis reviens.", Toast.LENGTH_LONG).show();
            a.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + a.getPackageName())));
            return;
        }
        new Thread(() -> {
            try {
                PackageInstaller pi = pm.getPackageInstaller();
                PackageInstaller.SessionParams sp = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                sp.setAppPackageName(a.getPackageName());
                if (Build.VERSION.SDK_INT >= 31) sp.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED);
                int id = pi.createSession(sp);
                try (PackageInstaller.Session s = pi.openSession(id)) {
                    try (InputStream in = new FileInputStream(apk); OutputStream out = s.openWrite("PerfecType.apk", 0, apk.length())) {
                        byte[] b = new byte[65536];
                        int n;
                        while ((n = in.read(b)) > 0) out.write(b, 0, n);
                        s.fsync(out);
                    }
                    Intent i = new Intent(a, Recepteur.class);
                    int drapeaux = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? PendingIntent.FLAG_MUTABLE : 0);
                    s.commit(PendingIntent.getBroadcast(a, id, i, drapeaux).getIntentSender());
                }
            } catch (Exception e) {
                a.runOnUiThread(() -> Toast.makeText(a, "Mise à jour impossible : " + e.getMessage(), Toast.LENGTH_LONG).show());
            }
        }, "perfectype-installation").start();
    }

    /** Réponse de l'installeur d'Android : il faut le plus souvent la confirmation de la personne. */
    public static class Recepteur extends BroadcastReceiver {
        @Override public void onReceive(Context c, Intent i) {
            int statut = i.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
            if (statut == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                Intent confirmer = Build.VERSION.SDK_INT >= 33 ? i.getParcelableExtra(Intent.EXTRA_INTENT, Intent.class) : i.getParcelableExtra(Intent.EXTRA_INTENT);
                if (confirmer != null) { confirmer.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); c.startActivity(confirmer); }
            } else if (statut != PackageInstaller.STATUS_SUCCESS) {
                String m = i.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
                if (statut != PackageInstaller.STATUS_FAILURE_ABORTED)
                    Toast.makeText(c, "Mise à jour non installée" + (m != null ? " : " + m : "."), Toast.LENGTH_LONG).show();
            }
        }
    }

    static long versionActuelle(Context c) {
        try {
            PackageInfo p = c.getPackageManager().getPackageInfo(c.getPackageName(), 0);
            return Build.VERSION.SDK_INT >= 28 ? p.getLongVersionCode() : p.versionCode;
        } catch (Exception e) { return Long.MAX_VALUE; }
    }

    private static byte[] telecharger(String url, int max) throws Exception {
        for (int saut = 0; saut < 5; saut++) { // GitHub renvoie vers son stockage (redirection)
            HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
            c.setConnectTimeout(15_000);
            c.setReadTimeout(60_000);
            c.setInstanceFollowRedirects(false);
            c.setRequestProperty("User-Agent", "PerfecType-Android");
            int code = c.getResponseCode();
            if (code >= 300 && code < 400) { url = new URL(new URL(url), c.getHeaderField("Location")).toString(); c.disconnect(); continue; }
            if (code != 200) { c.disconnect(); throw new Exception("HTTP " + code); }
            try (InputStream in = c.getInputStream()) {
                java.io.ByteArrayOutputStream o = new java.io.ByteArrayOutputStream();
                byte[] b = new byte[65536];
                int n;
                while ((n = in.read(b)) > 0) { o.write(b, 0, n); if (o.size() > max) throw new Exception("trop gros"); }
                return o.toByteArray();
            } finally { c.disconnect(); }
        }
        throw new Exception("trop de redirections");
    }
}
