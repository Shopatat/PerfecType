package fr.shopatat.perfectype;

import android.content.Context;
import android.content.res.AssetFileDescriptor;
import android.media.AudioAttributes;
import android.media.SoundPool;

/** Son de début et de fin d'écoute (sons/debut.m4a et sons/fin.m4a de l'appli web, embarqués par Capacitor). */
final class Sons {
    private final SoundPool pool;
    private int debut, fin;

    Sons(Context c) {
        pool = new SoundPool.Builder().setMaxStreams(2).setAudioAttributes(new AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build();
        debut = charger(c, "public/sons/debut.m4a");
        fin = charger(c, "public/sons/fin.m4a");
    }

    private int charger(Context c, String chemin) {
        try (AssetFileDescriptor f = c.getAssets().openFd(chemin)) { return pool.load(f, 1); }
        catch (Exception e) { return 0; }
    }

    void debut() { if (debut != 0) pool.play(debut, .8f, .8f, 1, 0, 1); }
    void fin() { if (fin != 0) pool.play(fin, .8f, .8f, 1, 0, 1); }
    void liberer() { pool.release(); }
}
