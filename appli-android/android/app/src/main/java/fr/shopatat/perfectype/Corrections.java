package fr.shopatat.perfectype;

import java.text.Normalizer;
import java.util.ArrayList;
import java.util.List;

/**
 * Dictionnaire qui apprend tout seul (08/12) : si la personne a corrigé un mot de notre dernière dictée,
 * le mot corrigé part dans les mots appris, que l'appli range dans le dictionnaire. Même règle que lcsOps en JS
 * et `Corrections` dans Partage.swift (seulement les erreurs d'écoute : nom propre, chiffre, mots fusionnés ou coupés).
 */
final class Corrections {
    private Corrections() {}

    private static String norm(String w) {
        StringBuilder b = new StringBuilder();
        for (int i = 0; i < w.length(); ) {
            int cp = w.codePointAt(i);
            if (Character.isLetterOrDigit(cp)) b.appendCodePoint(Character.toLowerCase(cp));
            i += Character.charCount(cp);
        }
        return b.toString();
    }

    private static String sansAccent(String w) {
        return norm(Normalizer.normalize(w, Normalizer.Form.NFD).replaceAll("\\p{M}", ""));
    }

    private static String bord(String w) { return w.replaceAll("^[^\\p{L}\\p{N}]+|[^\\p{L}\\p{N}]+$", ""); }

    static List<String> mots(String s) {
        List<String> l = new ArrayList<>();
        for (String m : s.trim().split("\\s+")) if (!m.isEmpty()) l.add(m);
        return l;
    }

    static int distance(String a, String b) {
        int[] d = new int[b.length() + 1];
        for (int j = 0; j <= b.length(); j++) d[j] = j;
        for (int i = 1; i <= a.length(); i++) {
            int prec = d[0]; d[0] = i;
            for (int j = 1; j <= b.length(); j++) {
                int t = d[j];
                d[j] = Math.min(Math.min(d[j] + 1, d[j - 1] + 1), prec + (a.charAt(i - 1) == b.charAt(j - 1) ? 0 : 1));
                prec = t;
            }
        }
        return d[b.length()];
    }

    /** Suite d'opérations « = », « - », « + » (plus longue sous-suite commune). Chaque élément : {op, mot}. */
    static List<String[]> ops(List<String> A, List<String> B) {
        int n = A.size(), m = B.size();
        String[] na = new String[n], nb = new String[m];
        for (int i = 0; i < n; i++) na[i] = norm(A.get(i));
        for (int j = 0; j < m; j++) nb[j] = norm(B.get(j));
        int[][] dp = new int[n + 1][m + 1];
        for (int i = n - 1; i >= 0; i--)
            for (int j = m - 1; j >= 0; j--)
                dp[i][j] = !na[i].isEmpty() && na[i].equals(nb[j]) ? dp[i + 1][j + 1] + 1 : Math.max(dp[i + 1][j], dp[i][j + 1]);
        List<String[]> r = new ArrayList<>();
        int i = 0, j = 0;
        while (i < n && j < m) {
            if (!na[i].isEmpty() && na[i].equals(nb[j])) { r.add(new String[]{"=", B.get(j)}); i++; j++; }
            else if (dp[i + 1][j] >= dp[i][j + 1]) { r.add(new String[]{"-", A.get(i)}); i++; }
            else { r.add(new String[]{"+", B.get(j)}); j++; }
        }
        while (i < n) r.add(new String[]{"-", A.get(i++)});
        while (j < m) r.add(new String[]{"+", B.get(j++)});
        return r;
    }

    static List<String> ecoute(String avant, String apres) {
        List<String> A = mots(avant), B = mots(apres);
        if (A.size() > 1200) A = A.subList(0, 1200);
        if (B.size() > 1200) B = B.subList(0, 1200);
        List<String[]> o = ops(A, B);
        List<String> resultat = new ArrayList<>();
        int egaux = 0;
        for (String[] x : o) if (x[0].equals("=")) egaux++;
        if (A.size() < 2 || egaux < A.size() * 0.5) return resultat;
        List<String> moins = new ArrayList<>(), plus = new ArrayList<>();
        String precedent = "";
        for (int k = 0; k <= o.size(); k++) {
            String[] x = k < o.size() ? o.get(k) : null;
            if (x == null || x[0].equals("=")) {
                finir(moins, plus, precedent, resultat);
                moins.clear(); plus.clear();
                if (x != null) precedent = x[1];
            } else if (x[0].equals("-")) moins.add(x[1]); else plus.add(x[1]);
        }
        return resultat;
    }

    private static void finir(List<String> moins, List<String> plus, String precedent, List<String> resultat) {
        if (moins.isEmpty() || plus.isEmpty() || moins.size() > 3 || plus.size() > 3) return;
        String a = sansAccent(String.join("", moins)), b = sansAccent(String.join("", plus));
        List<String> bords = new ArrayList<>();
        for (String p : plus) bords.add(bord(p));
        String mot = String.join(" ", bords).trim();
        boolean debutPhrase = precedent.isEmpty() || ".!?…:".indexOf(precedent.charAt(precedent.length() - 1)) >= 0;
        String texte = String.join(" ", plus);
        String examine = debutPhrase && texte.length() > 0 ? texte.substring(texte.offsetByCodePoints(0, 1)) : texte;
        boolean nom = !examine.equals(examine.toLowerCase()), chiffre = mot.matches(".*\\d.*");
        boolean parEcoute = moins.size() != plus.size() || nom || chiffre;
        if (mot.length() >= 3 && b.length() >= 3 && !String.join(" ", moins).equals(texte) && parEcoute
                && distance(a, b) <= Math.max(a.length(), b.length()) * 0.45 && !resultat.contains(mot)) resultat.add(mot);
    }

    /** `ecrit` : ce que le clavier a inséré ; `champ` : le texte avant le curseur, maintenant. */
    static List<String> dansLeChamp(String ecrit, String champ) {
        List<String> e = mots(ecrit);
        if (e.size() < 2) return new ArrayList<>();
        List<String> tout = mots(champ);
        List<String> c = tout.subList(Math.max(0, tout.size() - (e.size() + 4)), tout.size());
        List<String[]> o = new ArrayList<>(ops(e, c));
        while (!o.isEmpty() && o.get(0)[0].equals("+")) o.remove(0); // mots du champ d'avant notre texte
        boolean change = false;
        for (String[] x : o) if (!x[0].equals("=")) { change = true; break; }
        if (!change) return new ArrayList<>();
        List<String> apres = new ArrayList<>();
        for (String[] x : o) if (!x[0].equals("-")) apres.add(x[1]);
        return ecoute(ecrit, String.join(" ", apres));
    }
}
