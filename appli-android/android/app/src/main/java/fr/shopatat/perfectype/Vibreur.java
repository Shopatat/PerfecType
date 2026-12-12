package fr.shopatat.perfectype;

import android.content.Context;
import android.os.Build;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.view.HapticFeedbackConstants;
import android.view.View;

/** Retour haptique, à l'intensité choisie dans Réglages › Général (Léger, Moyen, Fort). */
final class Vibreur {
    private Vibreur() {}

    @SuppressWarnings("deprecation")
    static void vibrer(Context c, View vue, String style, double force) {
        if (force <= 0) return;
        Vibrator v = Build.VERSION.SDK_INT >= 31
                ? ((VibratorManager) c.getSystemService(Context.VIBRATOR_MANAGER_SERVICE)).getDefaultVibrator()
                : (Vibrator) c.getSystemService(Context.VIBRATOR_SERVICE);
        if (v == null || !v.hasVibrator()) {
            if (vue != null) vue.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP);
            return;
        }
        int duree = style.equals("moyen") ? 22 : style.equals("doux") ? 30 : 12;
        double base = style.equals("moyen") ? 200 : style.equals("doux") ? 110 : 150;
        if (v.hasAmplitudeControl()) {
            v.vibrate(VibrationEffect.createOneShot(duree, (int) Math.max(1, Math.min(255, base * force))));
        } else if (Build.VERSION.SDK_INT >= 29) {
            v.vibrate(VibrationEffect.createPredefined(style.equals("moyen") ? VibrationEffect.EFFECT_CLICK : VibrationEffect.EFFECT_TICK));
        } else {
            v.vibrate(VibrationEffect.createOneShot(duree, VibrationEffect.DEFAULT_AMPLITUDE));
        }
    }
}
