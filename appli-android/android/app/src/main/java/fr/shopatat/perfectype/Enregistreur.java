package fr.shopatat.perfectype;

import android.annotation.SuppressLint;
import android.media.AudioFormat;
import android.media.AudioRecord;
import android.media.MediaRecorder;
import android.os.SystemClock;

import java.io.ByteArrayOutputStream;

/**
 * Le micro du clavier : PCM 16 kHz mono, coupé en morceaux dans un silence (20 à 45 s avec Voxtral, 40 à 80 s sinon),
 * envoyés pendant qu'on parle (règle de PerfecType depuis le bug du 19/11 : jamais un seul gros envoi à la fin).
 * Sur Android, un clavier a le droit d'utiliser le micro (pas besoin de l'astuce de l'iPhone).
 */
final class Enregistreur {
    interface Ecouteur {
        void niveau(float n);                         // 0 à 1, une vingtaine de fois par seconde
        void morceau(byte[] pcm, double secondes, boolean dernier); // un morceau fini (le dernier arrive à l'arrêt)
        void erreur(String message);                  // le micro n'a pas pu s'ouvrir
    }

    static final int TAUX = 16000;
    private static final double SEUIL_SILENCE = 0.04;

    private final Ecouteur ecouteur;
    private final double min, max;
    private final long ignorerJusqua;   // le son de début n'est pas enregistré
    private volatile boolean actif;
    private Thread fil;

    Enregistreur(Ecouteur e, double minSecondes, double maxSecondes, long ignorerMs) {
        ecouteur = e; min = minSecondes; max = maxSecondes;
        ignorerJusqua = SystemClock.elapsedRealtime() + ignorerMs;
    }

    /** Le micro s'ouvre sur son propre fil : sur celui de l'affichage, la vague saccadait au départ. */
    void demarrer() {
        actif = true;
        fil = new Thread(() -> {
            AudioRecord rec = ouvrir();
            if (rec == null) return;
            if (!actif) { // arrêté pendant l'ouverture : rien d'enregistré, mais la dictée attend son dernier morceau
                try { rec.stop(); } catch (Exception ignore) {}
                rec.release();
                ecouteur.morceau(new byte[0], 0, true);
                return;
            }
            boucle(rec);
        }, "perfectype-micro");
        fil.start();
    }

    private AudioRecord rate(String message) {
        if (!actif) { ecouteur.morceau(new byte[0], 0, true); return null; }
        actif = false;
        ecouteur.erreur(message);
        return null;
    }

    @SuppressLint("MissingPermission") // vérifiée par le clavier avant de démarrer
    private AudioRecord ouvrir() {
        int taille = Math.max(AudioRecord.getMinBufferSize(TAUX, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT), TAUX);
        AudioRecord ar;
        try {
            ar = new AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, TAUX, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, taille * 2);
            if (ar.getState() != AudioRecord.STATE_INITIALIZED) {
                ar.release();
                ar = new AudioRecord(MediaRecorder.AudioSource.MIC, TAUX, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT, taille * 2);
            }
            if (ar.getState() != AudioRecord.STATE_INITIALIZED) { ar.release(); return rate("Le micro n'a pas pu démarrer."); }
            ar.startRecording();
            if (ar.getRecordingState() != AudioRecord.RECORDSTATE_RECORDING) { ar.release(); return rate("Le micro est pris par une autre appli."); }
        } catch (SecurityException e) {
            return rate("Micro refusé : ouvre PerfecType pour l'autoriser.");
        } catch (Exception e) {
            return rate("Le micro n'a pas pu démarrer.");
        }
        return ar;
    }

    /** Arrête et envoie le dernier morceau (sur le fil du micro, juste après). */
    void arreter() { actif = false; }

    boolean actif() { return actif; }

    private void boucle(AudioRecord rec) {
        short[] tampon = new short[512]; // 32 ms
        byte[] octets = new byte[1024];
        ByteArrayOutputStream pcm = new ByteArrayOutputStream(TAUX * 2 * 30);
        int morceaux = 0;
        long dernierNiveau = 0;
        try {
            while (actif) {
                int n = rec.read(tampon, 0, tampon.length);
                if (n <= 0) { if (n < 0) break; continue; }
                int crete = 0;
                for (int i = 0; i < n; i++) {
                    int v = Math.abs((int) tampon[i]);
                    if (v > crete) crete = v;
                    octets[2 * i] = (byte) (tampon[i] & 0xff);
                    octets[2 * i + 1] = (byte) ((tampon[i] >> 8) & 0xff);
                }
                float niveau = Math.min(1f, crete / 32768f * 2f);
                long t = SystemClock.elapsedRealtime();
                if (t - dernierNiveau > 50) { dernierNiveau = t; ecouteur.niveau(niveau); }
                if (t < ignorerJusqua) continue;
                pcm.write(octets, 0, 2 * n);
                double duree = pcm.size() / (TAUX * 2.0);
                if (duree > max || (duree > min && niveau < SEUIL_SILENCE)) {
                    ecouteur.morceau(pcm.toByteArray(), duree, false);
                    pcm.reset();
                    morceaux++;
                }
            }
        } finally {
            try { rec.stop(); } catch (Exception ignore) {}
            rec.release();
            actif = false;
        }
        double duree = pcm.size() / (TAUX * 2.0);
        // Un bout de moins de 0,3 s après d'autres morceaux : rien à transcrire (Mistral refuse un son trop court)
        ecouteur.morceau(duree >= 0.3 || morceaux == 0 ? pcm.toByteArray() : new byte[0], duree, true);
    }
}
