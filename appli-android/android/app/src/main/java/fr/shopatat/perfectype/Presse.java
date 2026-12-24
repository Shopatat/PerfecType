package fr.shopatat.perfectype;

import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.SharedPreferences;

/** Presse-papiers : filet quand le texte n'a pas pu être inséré, et texte copié donné à la Demande. */
final class Presse {
    private Presse() {}

    static void copier(Context c, String texte) { copier(c, texte, true); }

    /** filet : notre copie de secours, que la Demande ne doit pas prendre pour un texte copié exprès. */
    static void copier(Context c, String texte, boolean filet) {
        ClipboardManager cm = (ClipboardManager) c.getSystemService(Context.CLIPBOARD_SERVICE);
        if (cm == null) return;
        cm.setPrimaryClip(ClipData.newPlainText("PerfecType", texte));
        SharedPreferences.Editor e = Reglages.p(c).edit();
        if (filet) e.putInt("presseNotre", texte.hashCode());
        else e.remove("presseNotre").remove("presseVu").remove("presseDate"); // copié exprès, même un texte à nous : la Demande le voit
        e.apply();
    }

    /**
     * Texte copié par la personne, pour la Demande (« réponds à ce message ») : pas notre propre copie de filet,
     * et une même copie gardée deux heures au plus (ensuite elle n'a sans doute plus rien à voir).
     */
    static String lire(Context c) {
        ClipboardManager cm = (ClipboardManager) c.getSystemService(Context.CLIPBOARD_SERVICE);
        if (cm == null || !cm.hasPrimaryClip()) return "";
        ClipData clip = cm.getPrimaryClip();
        if (clip == null || clip.getItemCount() == 0) return "";
        CharSequence cs = clip.getItemAt(0).coerceToText(c);
        String t = cs == null ? "" : cs.toString();
        if (t.trim().isEmpty()) return "";
        if (t.length() > 8000) t = t.substring(0, 8000);
        SharedPreferences p = Reglages.p(c);
        if (p.contains("presseNotre") && p.getInt("presseNotre", 0) == t.hashCode()) return "";
        long maintenant = System.currentTimeMillis();
        if (p.getInt("presseVu", 0) == t.hashCode() && p.contains("presseDate")) {
            return maintenant - p.getLong("presseDate", 0) < 2 * 3600_000L ? t : "";
        }
        p.edit().putInt("presseVu", t.hashCode()).putLong("presseDate", maintenant).apply();
        return t;
    }
}
