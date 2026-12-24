package fr.shopatat.perfectype;

import android.Manifest;
import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.ValueAnimator;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.content.res.Configuration;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RadialGradient;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.inputmethodservice.InputMethodService;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.text.InputType;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.KeyEvent;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewAnimationUtils;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.inputmethod.EditorInfo;
import android.view.inputmethod.InputConnection;
import android.view.inputmethod.InputMethodManager;
import android.widget.FrameLayout;
import android.widget.HorizontalScrollView;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONObject;

import java.util.ArrayList;
import java.util.List;
import java.util.Random;

/**
 * Clavier PerfecType pour Android (Fairphone 5, 12/12), dans l'esprit du clavier iPhone : fond lilas, un micro violet
 * qui respire. Appui simple : dicter. Appui maintenu (anneau turquoise) : demander quelque chose.
 * Quand on écoute, la vague violette (nuit-turquoise en Demande) envahit le clavier : cercles, barres, chrono.
 * Différence avec l'iPhone : Android laisse un clavier utiliser le micro, il écoute donc lui-même (Session),
 * sans ouvrir l'appli ni session en arrière-plan.
 */
public class ClavierService extends InputMethodService implements Session.Vue {
    private static final long DUREE_APPUI_LONG = 650;
    private static final int HAUTEUR = 286; // dp, sans la barre de navigation
    private static final String INVITE = "Appuie pour dicter, maintiens pour demander";
    private static final String[] MOTS_TRAVAIL = {"Je peaufine…", "Je cisèle…", "Je polis…", "Je fignole…", "Je lisse…", "J'affine…",
            "Je clarifie…", "J'éclaircis…", "Je démêle…", "Je ponctue…", "J'ajuste…", "Je fais briller…", "Je trouve les mots…"};
    private static final int MAX_CIBLE = 6000;
    /** Le clavier écoute en ce moment (lu par l'appli, même processus). En mémoire : un arrêt brutal ne le laisse pas à vrai. */
    static volatile boolean ecouteEnCours;

    private final Handler h = new Handler(Looper.getMainLooper());
    private final Random hasard = new Random();
    private Session session;
    private Sons sons;
    private String hote = "";
    private String etat = "repos";
    private boolean sombre;

    // Vues
    private Plan plan;
    private Dessins.Logo logo;
    private TextView marque, indication, libelleForme, espace;
    private LinearLayout forme, rangee;
    private HorizontalScrollView defileur;
    private ImageView croix, globe, annuler, efface, etincelles, retour;
    private Dessins.Micro micro;
    private View halo;
    private Voile voile;
    private boolean formesOuvertes;

    // Écoute et travail
    private boolean modeDemande;
    private long debutEcoute;
    private String[] avantEffacer; // le champ quand le doigt s'est posé sur ⌫ : {avant le curseur, sélection, après}
    private Runnable appuiLong, effacement, motSuivant, finMessage;
    private boolean appuiLongFait;
    private ValueAnimator progresAppui, respiration;
    /** Texte visé par la Demande (sélection ou texte avant le curseur), pour le remplacer à la fin. */
    private String cibleGenre, cibleTexte, cibleAvant;
    /** Texte arrivé alors qu'on est ailleurs (autre appli, champ fermé) : il attend un toucher au lieu de s'écrire au mauvais endroit. */
    private String textePret;
    private long datePret;
    private boolean champOuvert, departOuvert; // departOuvert : au début de la dictée (un terminal n'annonce jamais de champ)
    private boolean attente; // une dictée ratée attend « Réessayer »

    /** Annuler / remettre (24/12, mêmes règles que l'iPhone) : ce que PerfecType vient de changer juste avant le curseur, 10 min. */
    private static final long DUREE_ANNULER = 10 * 60_000L;
    private static final int MAX_EFFACER = 20_000;
    private String annulerAncien, annulerNouveau, annulerHote;
    private boolean annulerRefaire;
    private long annulerDate;
    private Runnable finAnnuler;

    // MARK: cycle de vie

    @Override public void onCreate() {
        super.onCreate();
        session = new Session(this, this);
        sons = new Sons(this);
    }

    @Override public void onDestroy() {
        ecouteEnCours = false;
        session.fermer();
        sons.liberer();
        h.removeCallbacksAndMessages(null);
        if (respiration != null) respiration.cancel();
        super.onDestroy();
    }

    @Override public View onCreateInputView() {
        sombre = (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES;
        construire();
        appliquerTheme();
        afficherForme();
        respirer();
        if (!etat.equals("repos")) etat(etat, ""); // vue refaite (changement de thème) pendant une dictée
        return plan;
    }

    @Override public void onStartInput(EditorInfo info, boolean restarting) {
        super.onStartInput(info, restarting);
        champOuvert = info != null && info.inputType != InputType.TYPE_NULL;
        hote = info != null && info.packageName != null ? info.packageName : "";
    }

    @Override public void onFinishInput() {
        super.onFinishInput();
        champOuvert = false;
    }

    @Override public void onStartInputView(EditorInfo info, boolean restarting) {
        super.onStartInputView(info, restarting);
        hote = info != null && info.packageName != null ? info.packageName : "";
        afficherRetour(info);
        afficherForme();
        verifierCorrections();
        if (etat.equals("repos")) majIndication();
        majAnnuler();
        if (respiration != null && voile.getVisibility() != View.VISIBLE) respiration.resume();
        couleurBarreNavigation();
    }

    @Override public void onFinishInputView(boolean finishingInput) {
        super.onFinishInputView(finishingInput);
        relacherMicro(false);
        // Clavier fermé pendant l'écoute : on finit la dictée (le texte ira au presse-papiers s'il n'y a plus de champ)
        if (session.ecoute()) arreterEcoute();
        if (formesOuvertes) basculerFormes();
        if (respiration != null) respiration.pause(); // le halo ne s'anime pas clavier fermé
    }

    @Override public boolean onEvaluateFullscreenMode() { return false; }

    // MARK: construction

    private void construire() {
        plan = new Plan();
        logo = new Dessins.Logo(this);
        marque = texte("PerfecType", 17, Typeface.create("sans-serif", Typeface.BOLD));
        View.OnClickListener ouvrir = v -> ouvrirAppli();
        logo.setOnClickListener(ouvrir); marque.setOnClickListener(ouvrir);

        forme = new LinearLayout(this);
        forme.setOrientation(LinearLayout.HORIZONTAL);
        forme.setGravity(Gravity.CENTER_VERTICAL);
        forme.setPadding(dp(13), 0, dp(10), 0);
        libelleForme = texte("Auto", 13.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        forme.addView(libelleForme);
        ImageView chevron = new ImageView(this);
        chevron.setTag("chevron");
        forme.addView(chevron, new LinearLayout.LayoutParams(dp(14), dp(14)));
        forme.setContentDescription("Forme du texte");
        forme.setOnClickListener(v -> { vibrer("leger"); basculerFormes(); });
        appui(forme);

        defileur = new HorizontalScrollView(this);
        defileur.setHorizontalScrollBarEnabled(false);
        defileur.setVisibility(View.GONE);
        rangee = new LinearLayout(this);
        rangee.setOrientation(LinearLayout.HORIZONTAL);
        rangee.setGravity(Gravity.CENTER_VERTICAL);
        defileur.addView(rangee, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.MATCH_PARENT));

        indication = texte(INVITE, 14, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        indication.setGravity(Gravity.CENTER);
        indication.setSingleLine(false);
        indication.setMaxLines(2);
        indication.setEllipsize(TextUtils.TruncateAt.END);
        indication.setOnClickListener(v -> {
            if (!etat.equals("repos") && !etat.equals("erreur")) return;
            if (pret()) { vibrer("leger"); String t = textePret; textePret = null; ecrirePret(t); }
            else if (attente) { vibrer("leger"); departOuvert = champOuvert; session.renvoyer(hote); }
        });

        croix = new ImageView(this);
        croix.setScaleType(ImageView.ScaleType.CENTER);
        croix.setContentDescription("Supprimer la dictée");
        croix.setVisibility(View.GONE);
        croix.setOnClickListener(v -> { vibrer("leger"); if (etat.equals("travail")) session.abandonner(); else session.supprimerAttente(); });

        halo = new View(this);
        GradientDrawable fh = new GradientDrawable(); fh.setShape(GradientDrawable.OVAL);
        halo.setBackground(fh);
        micro = new Dessins.Micro(this, dp(40));
        micro.setContentDescription("Dicter. Maintenir pour demander quelque chose.");
        micro.setOnTouchListener(this::toucherMicro);

        globe = touche(Dessins.Icone.Genre.GLOBE, "Clavier suivant");
        globe.setOnClickListener(v -> { vibrer("leger"); clavierSuivant(); });
        globe.setOnLongClickListener(v -> { InputMethodManager imm = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE); if (imm != null) imm.showInputMethodPicker(); return true; });
        annuler = touche(Dessins.Icone.Genre.ANNULER, "Annuler");
        annuler.setVisibility(View.GONE);
        annuler.setOnClickListener(v -> { vibrer("leger"); annulerOuRemettre(); });
        efface = touche(Dessins.Icone.Genre.EFFACER, "Effacer");
        efface.setOnTouchListener(this::toucherEffacer);
        etincelles = touche(Dessins.Icone.Genre.ETINCELLES, "Demander quelque chose");
        etincelles.setOnClickListener(v -> { vibrer("leger"); lancer("demande"); });
        espace = texte("espace", 15, Typeface.create("sans-serif-medium", Typeface.NORMAL));
        espace.setGravity(Gravity.CENTER);
        espace.setContentDescription("Espace");
        espace.setOnClickListener(v -> { vibrer("leger"); oublierAnnulation(); InputConnection ic = getCurrentInputConnection(); if (ic != null) ic.commitText(" ", 1); });
        appui(espace);
        retour = touche(Dessins.Icone.Genre.RETOUR, "Retour à la ligne");
        retour.setOnClickListener(v -> { vibrer("leger"); toucheRetour(); });

        voile = new Voile();
        voile.setVisibility(View.GONE);
        voile.setKeepScreenOn(true); // l'écran reste allumé pendant l'écoute (ne compte que quand le voile est visible)
        voile.setElevation(dp(8)); // au-dessus des touches, qui ont une ombre (et donc une élévation)
        voile.setOnClickListener(v -> { if (session.ecoute()) arreterEcoute(); });

        for (View v : new View[]{logo, marque, defileur, forme, indication, croix, halo, micro, globe, annuler, efface, etincelles, espace, retour, voile})
            plan.addView(v);
        plan.setOnApplyWindowInsetsListener((v, insets) -> {
            int bas = Build.VERSION.SDK_INT >= 30 ? insets.getInsets(WindowInsets.Type.navigationBars()).bottom : insets.getSystemWindowInsetBottom();
            plan.bas = bas;
            plan.requestLayout();
            return insets;
        });
    }

    private TextView texte(String t, float sp, Typeface tf) {
        TextView v = new TextView(this);
        v.setText(t);
        v.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        v.setTypeface(tf);
        v.setIncludeFontPadding(false);
        return v;
    }

    private ImageView touche(Dessins.Icone.Genre g, String label) {
        ImageView b = new ImageView(this);
        b.setScaleType(ImageView.ScaleType.CENTER);
        b.setImageDrawable(new Dessins.Icone(g, dp(g == Dessins.Icone.Genre.ETINCELLES ? 24 : 23), Color.BLACK));
        b.setContentDescription(label);
        appui(b);
        return b;
    }

    /** Enfoncement au toucher (comme les touches de l'iPhone). */
    private void appui(View v) {
        v.setClickable(true);
        v.setOnTouchListener((x, e) -> {
            if (e.getActionMasked() == MotionEvent.ACTION_DOWN) x.animate().scaleX(.93f).scaleY(.93f).setDuration(80).start();
            else if (e.getActionMasked() == MotionEvent.ACTION_UP || e.getActionMasked() == MotionEvent.ACTION_CANCEL)
                x.animate().scaleX(1).scaleY(1).setDuration(220).start();
            return false;
        });
    }

    /** Disposition à la main, mêmes mesures que le clavier iPhone (en dp). */
    private final class Plan extends ViewGroup {
        int bas;
        Plan() { super(ClavierService.this); setClipChildren(false); }

        @Override protected void onMeasure(int lw, int lh) {
            int w = MeasureSpec.getSize(lw), hh = dp(HAUTEUR) + bas;
            int e = MeasureSpec.EXACTLY, a = MeasureSpec.AT_MOST;
            mesurer(logo, dp(24), e, dp(24), e);
            mesurer(marque, w / 2, a, dp(30), a);
            mesurer(forme, w / 2, a, dp(34), e);
            if (forme.getMeasuredWidth() < dp(34)) mesurer(forme, dp(34), e, dp(34), e);
            mesurer(defileur, Math.max(0, w - dp(16) - forme.getMeasuredWidth() - dp(16) - dp(8)), e, dp(44), e);
            mesurer(indication, w - dp(84), e, dp(40), a);
            mesurer(croix, dp(36), e, dp(36), e);
            mesurer(halo, dp(104), e, dp(104), e);
            mesurer(micro, dp(108), e, dp(108), e);
            for (View v : new View[]{globe, efface, etincelles, retour}) mesurer(v, dp(52), e, dp(52), e);
            mesurer(annuler, dp(42), e, dp(42), e);
            mesurer(espace, (int) (w * .44f), e, dp(52), e);
            mesurer(voile, w, e, hh, e);
            setMeasuredDimension(w, hh);
        }

        private void mesurer(View v, int w, int mw, int hh, int mh) { v.measure(MeasureSpec.makeMeasureSpec(w, mw), MeasureSpec.makeMeasureSpec(hh, mh)); }

        @Override protected void onLayout(boolean changed, int l, int t, int r, int b) {
            int w = r - l, bord = dp(20), haut = dp(29), centreMicro = dp(140), bas2 = dp(HAUTEUR) - dp(40);
            placerCentre(logo, bord + dp(12), haut);
            placer(marque, bord + dp(32), haut - marque.getMeasuredHeight() / 2);
            placer(forme, w - dp(16) - forme.getMeasuredWidth(), dp(12));
            placer(defileur, dp(16), haut - dp(22));
            placerCentre(indication, w / 2, dp(62) + indication.getMeasuredHeight() / 2 + (indication.getLineCount() > 1 ? -dp(8) : 0));
            placerCentre(croix, w - dp(26), dp(73));
            placerCentre(halo, w / 2, centreMicro);
            placerCentre(micro, w / 2, centreMicro);
            placerCentre(globe, bord + dp(26), centreMicro);
            // Entre le globe et le micro, comme sur les iPhone à bouton d'accueil
            placerCentre(annuler, (bord + dp(52) + w / 2 - dp(44)) / 2, centreMicro);
            placerCentre(efface, w - bord - dp(26), centreMicro);
            placerCentre(etincelles, bord + dp(26), bas2);
            placerCentre(retour, w - bord - dp(26), bas2);
            placerCentre(espace, w / 2, bas2);
            placer(voile, 0, 0);
            voile.repere(w / 2f, centreMicro, bord + dp(26), w - bord - dp(26), haut);
        }

        private void placer(View v, int x, int y) { v.layout(x, y, x + v.getMeasuredWidth(), y + v.getMeasuredHeight()); }
        private void placerCentre(View v, int cx, int cy) { placer(v, cx - v.getMeasuredWidth() / 2, cy - v.getMeasuredHeight() / 2); }
    }

    // MARK: thème

    private int fond() { return sombre ? 0xFF17121E : 0xFFF3EFF7; }

    private void appliquerTheme() {
        plan.setBackgroundColor(fond());
        int touche = sombre ? 0xFF2E2738 : Color.WHITE, icone = sombre ? 0xFFF2F2F7 : 0xFF3C3C43;
        int douce = sombre ? 0xFF241E2C : 0xFFE4DCEE, iconeDouce = sombre ? 0xFFC7C7CC : 0xFF4A3F5C;
        for (ImageView b : new ImageView[]{etincelles, retour}) peindre(b, touche, sombre ? 0xFFF2F2F7 : 0xFF3C3C43, true);
        peindre(espace, touche, 0, true);
        espace.setTextColor(icone);
        for (ImageView b : new ImageView[]{globe, annuler, efface}) peindre(b, douce, iconeDouce, false);
        ((Dessins.Icone) etincelles.getDrawable()).setCouleur(sombre ? 0xFF4FD3E2 : 0xFF2A8FC9);
        marque.setTextColor(sombre ? 0xFFF2F2F7 : 0xFF1C1C1E);
        GradientDrawable ff = new GradientDrawable(); ff.setColor(sombre ? 0xFF2E2738 : Color.WHITE); ff.setCornerRadius(dp(17));
        forme.setBackground(ff);
        forme.setElevation(sombre ? 0 : dp(1));
        int teinte = sombre ? 0xFFE6D3F7 : 0xFF4C1487;
        libelleForme.setTextColor(teinte);
        ((ImageView) forme.findViewWithTag("chevron")).setImageDrawable(new Dessins.Icone(Dessins.Icone.Genre.CHEVRON, dp(11), teinte));
        croix.setImageDrawable(new Dessins.Icone(Dessins.Icone.Genre.CROIX, dp(22), sombre ? 0xFF636366 : 0xFFAEAEB2));
        ((GradientDrawable) halo.getBackground()).setColor((Dessins.VIOLET_CLAIR & 0x00FFFFFF) | ((sombre ? 41 : 56) << 24));
        majIndication();
        couleurBarreNavigation();
    }

    private void peindre(View b, int couleur, int icone, boolean ombre) {
        GradientDrawable f = new GradientDrawable();
        f.setColor(couleur); f.setCornerRadius(dp(26));
        b.setBackground(f);
        b.setElevation(ombre && !sombre ? dp(1) : 0);
        if (b instanceof ImageView && ((ImageView) b).getDrawable() instanceof Dessins.Icone && icone != 0)
            ((Dessins.Icone) ((ImageView) b).getDrawable()).setCouleur(icone);
    }

    @SuppressWarnings("deprecation")
    private void couleurBarreNavigation() {
        Window w = getWindow() != null ? getWindow().getWindow() : null;
        if (w == null) return;
        int c = voile != null && voile.getVisibility() == View.VISIBLE ? voile.couleurBas() : fond();
        if (Build.VERSION.SDK_INT < 35) w.setNavigationBarColor(c);
        if (Build.VERSION.SDK_INT >= 26) {
            View d = w.getDecorView();
            int f = d.getSystemUiVisibility();
            boolean clair = !sombre && (voile == null || voile.getVisibility() != View.VISIBLE);
            d.setSystemUiVisibility(clair ? f | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR : f & ~View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        }
    }

    private void respirer() {
        if (respiration != null) respiration.cancel();
        respiration = ValueAnimator.ofFloat(0, 1);
        respiration.setDuration(2600);
        respiration.setRepeatMode(ValueAnimator.REVERSE);
        respiration.setRepeatCount(ValueAnimator.INFINITE);
        respiration.addUpdateListener(a -> {
            float f = (float) a.getAnimatedValue();
            halo.setScaleX(.96f + .1f * f); halo.setScaleY(.96f + .1f * f);
            halo.setAlpha(.55f + .45f * (1 - f));
        });
        respiration.start();
    }

    // MARK: forme du texte (même liste que dans l'appli, Réglages › Formes)

    private void afficherForme() {
        if (forme == null) return;
        JSONObject f = Reglages.formeActive(this, Reglages.config(this));
        libelleForme.setText(f != null ? f.optString("label", "Auto") : "Auto");
        forme.setVisibility(f == null ? View.GONE : View.VISIBLE);
        plan.requestLayout();
    }

    private void basculerFormes() {
        formesOuvertes = !formesOuvertes;
        if (formesOuvertes) remplirFormes();
        defileur.setVisibility(formesOuvertes ? View.VISIBLE : View.GONE);
        logo.setVisibility(formesOuvertes ? View.INVISIBLE : View.VISIBLE);
        marque.setVisibility(formesOuvertes ? View.INVISIBLE : View.VISIBLE);
        if (formesOuvertes) { defileur.setAlpha(0); defileur.setTranslationX(dp(24)); defileur.animate().alpha(1).translationX(0).setDuration(220).start(); }
    }

    private void remplirFormes() {
        rangee.removeAllViews();
        JSONObject cfg = Reglages.config(this);
        JSONObject active = Reglages.formeActive(this, cfg);
        View vue = null;
        for (JSONObject f : Reglages.formes(cfg)) {
            final String id = f.optString("id");
            boolean actif = active != null && active.optString("id").equals(id);
            TextView b = texte(f.optString("label"), 13.5f, Typeface.create("sans-serif-medium", Typeface.NORMAL));
            b.setGravity(Gravity.CENTER);
            b.setPadding(dp(13), 0, dp(13), 0);
            GradientDrawable g = actif
                    ? new GradientDrawable(GradientDrawable.Orientation.TL_BR, new int[]{Dessins.VIOLET_FONCE, Dessins.VIOLET, Dessins.VIOLET_CLAIR})
                    : new GradientDrawable();
            if (!actif) g.setColor(sombre ? 0xFF2E2738 : Color.WHITE);
            g.setCornerRadius(dp(17));
            b.setBackground(g);
            b.setTextColor(actif ? Color.WHITE : (sombre ? 0xFFE6D3F7 : 0xFF4C1487));
            b.setOnClickListener(v -> { vibrer("leger"); Reglages.choisirForme(this, id); afficherForme(); basculerFormes(); });
            appui(b);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(34));
            lp.setMargins(0, 0, dp(6), 0);
            rangee.addView(b, lp);
            if (actif) vue = b;
        }
        final View cible = vue;
        if (cible != null) defileur.post(() -> defileur.scrollTo(Math.max(0, cible.getLeft() - dp(40)), 0)); // la forme active toujours en vue
    }

    // MARK: touches

    private void clavierSuivant() {
        if (Build.VERSION.SDK_INT >= 28 && switchToNextInputMethod(false)) return;
        InputMethodManager imm = (InputMethodManager) getSystemService(INPUT_METHOD_SERVICE);
        if (imm != null) imm.showInputMethodPicker();
    }

    private void afficherRetour(EditorInfo info) {
        if (retour == null) return;
        Dessins.Icone.Genre g = Dessins.Icone.Genre.RETOUR;
        if (info != null && (info.imeOptions & EditorInfo.IME_FLAG_NO_ENTER_ACTION) == 0) {
            int a = info.imeOptions & EditorInfo.IME_MASK_ACTION;
            if (a == EditorInfo.IME_ACTION_SEARCH) g = Dessins.Icone.Genre.LOUPE;
            else if (a == EditorInfo.IME_ACTION_SEND || a == EditorInfo.IME_ACTION_GO) g = Dessins.Icone.Genre.ENVOYER;
        }
        retour.setImageDrawable(new Dessins.Icone(g, dp(23), sombre ? 0xFFF2F2F7 : 0xFF3C3C43));
    }

    private void toucheRetour() {
        InputConnection ic = getCurrentInputConnection();
        if (ic == null) return;
        oublierAnnulation();
        EditorInfo info = getCurrentInputEditorInfo();
        if (info != null && (info.imeOptions & EditorInfo.IME_FLAG_NO_ENTER_ACTION) == 0) {
            int a = info.imeOptions & EditorInfo.IME_MASK_ACTION;
            if (a != EditorInfo.IME_ACTION_NONE && a != EditorInfo.IME_ACTION_UNSPECIFIED) { ic.performEditorAction(a); return; }
        }
        ic.commitText("\n", 1);
    }

    private boolean toucherEffacer(View v, MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                v.animate().scaleX(.93f).scaleY(.93f).setDuration(80).start();
                avantEffacer = lireChamp();
                effacerUn();
                effacement = new Runnable() {
                    int n = 0;
                    final long debut = SystemClock.elapsedRealtime();
                    @Override public void run() {
                        // Maintenu 1,5 s : tout le texte part d'un coup, et ↶ le rend
                        if (SystemClock.elapsedRealtime() - debut >= 1050 && toutEffacer()) { effacement = null; return; }
                        effacerUn(); n++; h.postDelayed(this, n > 12 ? 45 : 90);
                    }
                };
                h.postDelayed(effacement, 450);
                return true;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_CANCEL:
                v.animate().scaleX(1).scaleY(1).setDuration(220).start();
                if (effacement != null) { h.removeCallbacks(effacement); effacement = null; }
                return true;
        }
        return true;
    }

    // MARK: annuler, remettre, tout effacer

    private void proposerAnnulation(String ancien, String nouveau) {
        if (discret(getCurrentInputEditorInfo())) { oublierAnnulation(); return; } // champ privé : rien n'est gardé
        annulerAncien = ancien; annulerNouveau = nouveau; annulerHote = hote; annulerRefaire = false; annulerDate = System.currentTimeMillis();
        majAnnuler();
    }

    private void oublierAnnulation() { if (annulerNouveau == null) return; annulerAncien = annulerNouveau = null; majAnnuler(); }

    private void majAnnuler() {
        if (annuler == null) return;
        if (finAnnuler != null) { h.removeCallbacks(finAnnuler); finAnnuler = null; }
        long reste = annulerNouveau == null || !hote.equals(annulerHote) ? 0 : DUREE_ANNULER - (System.currentTimeMillis() - annulerDate);
        boolean voir = reste > 0;
        if (voir) {
            int c = sombre ? 0xFFC7C7CC : 0xFF4A3F5C;
            annuler.setImageDrawable(new Dessins.Icone(annulerRefaire ? Dessins.Icone.Genre.REMETTRE : Dessins.Icone.Genre.ANNULER, dp(21), c));
            annuler.setContentDescription(annulerRefaire ? "Remettre" : "Annuler");
            finAnnuler = this::majAnnuler;
            h.postDelayed(finAnnuler, reste + 50);
        }
        annuler.setVisibility(voir ? View.VISIBLE : View.GONE);
    }

    /** Échange la version d'avant et celle d'après, seulement si le texte est encore tel qu'on l'a laissé. */
    private void annulerOuRemettre() {
        InputConnection ic = getCurrentInputConnection();
        if (annulerNouveau == null || ic == null) { majAnnuler(); return; }
        String ancien = annulerAncien, nouveau = annulerNouveau;
        CharSequence sel = ic.getSelectedText(0), avant = ic.getTextBeforeCursor(Math.max(1, nouveau.length()), 0), apres = ic.getTextAfterCursor(1, 0);
        boolean pareil = (sel == null || sel.length() == 0) && avant != null
                && (nouveau.isEmpty() ? avant.length() == 0 && (apres == null || apres.length() == 0) : avant.toString().equals(nouveau));
        if (!pareil) {
            oublierAnnulation();
            if (ancien.isEmpty()) dire("Le texte a bougé : rien n'a été touché.", 4000, false);
            else { Presse.copier(this, ancien); dire("Le texte a bougé : l'ancienne version est copiée.", 5000, false); }
            return;
        }
        ic.beginBatchEdit();
        if (!nouveau.isEmpty()) ic.deleteSurroundingText(nouveau.length(), 0);
        if (!ancien.isEmpty()) ic.commitText(ancien, 1);
        ic.endBatchEdit();
        annulerAncien = nouveau; annulerNouveau = ancien; annulerRefaire = !annulerRefaire; annulerDate = System.currentTimeMillis();
        majAnnuler();
    }

    /** {avant le curseur, sélection, après}, ou null si le champ est privé, illisible ou trop long pour être rendu. */
    private String[] lireChamp() {
        InputConnection ic = getCurrentInputConnection();
        if (ic == null || discret(getCurrentInputEditorInfo())) return null;
        CharSequence a = ic.getTextBeforeCursor(MAX_EFFACER, 0), b = ic.getTextAfterCursor(MAX_EFFACER, 0), s = ic.getSelectedText(0);
        if (a == null || b == null || a.length() >= MAX_EFFACER || b.length() >= MAX_EFFACER) return null;
        return new String[] { a.toString(), s == null ? "" : s.toString(), b.toString() };
    }

    /** Vrai si tout le champ a été effacé. Faux (champ privé, illisible ou trop long pour être rendu) : on continue lettre par lettre. */
    private boolean toutEffacer() {
        String[] debut = avantEffacer, reste = lireChamp();
        InputConnection ic = getCurrentInputConnection();
        if (ic == null || debut == null || reste == null) return false;
        String entier = debut[0] + debut[1] + debut[2];
        // ↶ doit rendre aussi les lettres parties pendant les 1,5 s d'appui ; si le champ a changé autrement, on ne rend que ce qu'on voit
        if (!debut[0].startsWith(reste[0]) || !reste[1].isEmpty() || !debut[2].equals(reste[2])) entier = reste[0] + reste[1] + reste[2];
        if (entier.isEmpty()) return false;
        ic.beginBatchEdit();
        if (!reste[1].isEmpty()) ic.commitText("", 1);
        ic.deleteSurroundingText(reste[0].length(), reste[2].length());
        ic.endBatchEdit();
        vibrer("moyen");
        proposerAnnulation(entier, "");
        return true;
    }

    private void effacerUn() {
        oublierAnnulation();
        vibrer("leger");
        InputConnection ic = getCurrentInputConnection();
        if (ic == null) return;
        CharSequence sel = ic.getSelectedText(0);
        if (sel != null && sel.length() > 0) { ic.commitText("", 1); return; }
        sendDownUpKeyEvents(KeyEvent.KEYCODE_DEL); // gère les émojis et les caractères composés
    }

    private void ouvrirAppli() {
        Intent i = new Intent(this, MainActivity.class);
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        startActivity(i);
    }

    // MARK: micro : appui simple ou maintenu

    private boolean toucherMicro(View v, MotionEvent e) {
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                if (!etat.equals("repos") && !etat.equals("erreur")) return false;
                v.animate().scaleX(.94f).scaleY(.94f).setDuration(90).start();
                vibrer("leger");
                appuiLongFait = false;
                // Anneau turquoise qui se remplit, puis Demande
                progresAppui = ValueAnimator.ofFloat(0, 1);
                progresAppui.setStartDelay(150);
                progresAppui.setDuration(DUREE_APPUI_LONG - 150);
                progresAppui.addUpdateListener(a -> micro.setProgres((float) a.getAnimatedValue()));
                progresAppui.start();
                appuiLong = () -> { appuiLongFait = true; vibrer("moyen"); relacherMicro(true); lancer("demande"); };
                h.postDelayed(appuiLong, DUREE_APPUI_LONG);
                return true;
            case MotionEvent.ACTION_UP:
                boolean dedans = e.getX() >= 0 && e.getY() >= 0 && e.getX() <= v.getWidth() && e.getY() <= v.getHeight();
                boolean fait = appuiLongFait;
                relacherMicro(true);
                if (!fait && dedans) lancer("dicter");
                return true;
            case MotionEvent.ACTION_CANCEL:
                relacherMicro(true);
                return true;
        }
        return true;
    }

    private void relacherMicro(boolean anime) {
        if (appuiLong != null) { h.removeCallbacks(appuiLong); appuiLong = null; }
        if (progresAppui != null) { progresAppui.cancel(); progresAppui = null; }
        if (micro != null) {
            micro.setProgres(0);
            if (anime) micro.animate().scaleX(1).scaleY(1).setDuration(260).start(); else { micro.setScaleX(1); micro.setScaleY(1); }
        }
    }

    private void lancer(String mode) {
        if (session.ecoute() || etat.equals("travail")) return;
        if (checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
            Intent i = new Intent(this, ActiviteMicro.class);
            i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_NO_ANIMATION);
            startActivity(i);
            dire("Autorise le micro, puis touche à nouveau.", 6000, false);
            return;
        }
        if (Reglages.config(this).optString("systeme").isEmpty()) {
            dire("Ouvre PerfecType une fois pour régler le clavier.", 6000, false);
            return;
        }
        EditorInfo champ = getCurrentInputEditorInfo();
        if (motDePasse(champ)) { dire("Pas de dictée dans un mot de passe.", 5000, false); return; }
        boolean discret = discret(champ);
        InputConnection ic = discret ? null : getCurrentInputConnection(); // champ privé : son contenu n'est pas lu
        if (mode.equals("demande") && ic != null) {
            CharSequence sel = ic.getSelectedText(0);
            if (sel != null && sel.length() > MAX_CIBLE) { dire("Sélection trop longue pour une demande.", 5000, false); return; }
        }
        if (formesOuvertes) basculerFormes();
        attente = false;
        textePret = null;
        departOuvert = champOuvert;
        modeDemande = mode.equals("demande");
        String contexte = "", presse = "";
        cibleGenre = null; cibleTexte = null; cibleAvant = null;
        if (mode.equals("demande")) {
            viserTexte(ic);
            contexte = cibleTexte != null ? cibleTexte : "";
            presse = Presse.lire(this);
        } else if (ic != null) {
            // Le texte déjà écrit avant le curseur : Claude continue la phrase au lieu de la recommencer
            CharSequence avant = ic.getTextBeforeCursor(1000, 0);
            contexte = avant == null ? "" : avant.toString();
        }
        boolean avecSon = Reglages.sons(this);
        if (avecSon) sons.debut();
        session.demarrer(mode, contexte, hote, presse, avecSon ? 300 : 0, discret); // le son de début n'est pas enregistré
    }

    /** Mot de passe : ni dictée ni lecture du champ (sur iPhone, un clavier ajouté n'y apparaît même pas). */
    static boolean motDePasse(EditorInfo i) {
        if (i == null) return false;
        int classe = i.inputType & InputType.TYPE_MASK_CLASS, v = i.inputType & InputType.TYPE_MASK_VARIATION;
        return classe == InputType.TYPE_CLASS_TEXT && (v == InputType.TYPE_TEXT_VARIATION_PASSWORD || v == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD)
                || classe == InputType.TYPE_CLASS_NUMBER && v == InputType.TYPE_NUMBER_VARIATION_PASSWORD;
    }

    /** Champ privé (mot de passe affiché, navigation privée…) : on dicte, mais son contenu n'est ni lu, ni gardé, ni envoyé. */
    static boolean discret(EditorInfo i) {
        if (i == null) return false;
        return motDePasse(i) || (i.imeOptions & EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING) != 0
                || (i.inputType & (InputType.TYPE_MASK_CLASS | InputType.TYPE_MASK_VARIATION))
                        == (InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD);
    }

    private void arreterEcoute() {
        vibrer("moyen");
        if (Reglages.sons(this)) sons.fin();
        session.arreter();
    }

    /** Demande sur le texte du champ : la sélection, sinon le texte avant le curseur (6000 caractères au plus). */
    private void viserTexte(InputConnection ic) {
        if (ic == null) return;
        CharSequence sel = ic.getSelectedText(0);
        if (sel != null && sel.toString().trim().length() > 0 && sel.length() <= MAX_CIBLE) {
            cibleGenre = "selection"; cibleTexte = sel.toString(); return;
        }
        CharSequence avant = ic.getTextBeforeCursor(MAX_CIBLE + 1, 0);
        if (avant == null || avant.toString().trim().isEmpty() || avant.length() > MAX_CIBLE) return;
        cibleGenre = "avant"; cibleTexte = avant.toString(); cibleAvant = cibleTexte;
    }

    // MARK: ce que la session nous dit (Session.Vue)

    @Override public void etat(String e, String message) {
        boolean vueRefaite = e.equals(etat); // même état, vue reconstruite (rotation, thème) : le chrono continue
        etat = e;
        ecouteEnCours = e.equals("ecoute"); // la page ne prend pas le micro pendant ce temps
        if (plan == null) return;
        switch (e) {
            case "ecoute":
                if (!vueRefaite) debutEcoute = SystemClock.elapsedRealtime();
                ouvrirVoile();
                break;
            case "travail":
                fermerVoile();
                micro.tourner(true);
                croix.setVisibility(View.VISIBLE);
                commencerMots();
                break;
            case "erreur":
                fermerVoile();
                finTravail();
                attente = EnAttente.nombre() > 0;
                if (message.isEmpty()) { etat = "repos"; majIndication(); break; }
                vibrer("doux");
                dire(message, attente ? 0 : 6000, false);
                etat = "repos";
                break;
            default:
                fermerVoile();
                finTravail();
                majIndication();
        }
    }

    @Override public void niveau(float n) { if (voile != null) voile.niveau(n); }

    private boolean pret() { return textePret != null && System.currentTimeMillis() - datePret < 15 * 60_000L; }

    private void ecrirePret(String t) {
        InputConnection ic = getCurrentInputConnection();
        CharSequence sel = ic == null ? null : ic.getSelectedText(0);
        boolean ok = ic != null && (sel == null || sel.length() == 0) && inserer(ic, t);
        vibrer("moyen");
        if (ok) majIndication(); else dire("Texte copié : colle-le où tu veux.", 5000, false); // déjà copié à son arrivée
    }

    @Override public boolean deposer(String texte, String appli, boolean demande, boolean remplace, List<String> doutes) {
        etat = "repos";
        fermerVoile();
        finTravail();
        if (departOuvert && !champOuvert || !appli.isEmpty() && !hote.isEmpty() && !appli.equals(hote)) {
            textePret = texte; datePret = System.currentTimeMillis();
            if (finMessage != null) { h.removeCallbacks(finMessage); finMessage = null; }
            majIndication();
            return false; // copié aussi, si on préfère coller
        }
        InputConnection ic = getCurrentInputConnection();
        CharSequence sel = demande && ic != null ? ic.getSelectedText(0) : null;
        boolean selection = sel != null && sel.length() > 0, change = false, ok;
        if (ic == null) ok = false;
        else if (remplace && cibleGenre != null && remplacer(ic, texte)) ok = true;
        else if (!selection) ok = inserer(ic, texte);
        else if (!remplace && "selection".equals(cibleGenre) && sel.toString().equals(cibleTexte)) {
            // Claude ajoute à la suite : la sélection est gardée (commitText seul l'aurait remplacée)
            String suite = cibleTexte + espacer(texte, cibleTexte);
            ok = ic.commitText(suite, 1);
            if (ok) proposerAnnulation(cibleTexte, suite);
        } else { ok = false; change = true; } // une autre sélection que celle de la demande : on n'écrase rien
        vibrer("moyen");
        if (!doutes.isEmpty()) dire("À vérifier : " + TextUtils.join(", ", doutes), 7000, true);
        else majIndication();
        if (!ok) dire(change ? "La sélection a changé : texte copié." : "Texte copié : colle-le où tu veux.", 5000, false);
        return ok;
    }

    private boolean inserer(InputConnection ic, String texte) {
        CharSequence a = ic.getTextBeforeCursor(2000, 0);
        String avant = a == null ? "" : a.toString();
        String t = espacer(texte, avant);
        CharSequence sel = ic.getSelectedText(0); // dictée par-dessus une sélection : ↶ la rend
        if (!ic.commitText(t, 1)) return false;
        proposerAnnulation(sel == null ? "" : sel.toString(), t);
        noterInsertion(t, avant);
        return true;
    }

    /** Remplace le texte visé par la nouvelle version, seulement si le champ n'a pas bougé depuis la demande. */
    private boolean remplacer(InputConnection ic, String texte) {
        if ("selection".equals(cibleGenre)) {
            CharSequence sel = ic.getSelectedText(0);
            if (sel == null || !sel.toString().equals(cibleTexte)) return false;
            CharSequence a = ic.getTextBeforeCursor(2000, 0);
            ic.commitText(texte, 1);
            proposerAnnulation(cibleTexte, texte);
            noterInsertion(texte, a == null ? "" : a.toString());
            return true;
        }
        if ("avant".equals(cibleGenre) && cibleAvant != null) {
            CharSequence sel = ic.getSelectedText(0);
            CharSequence a = ic.getTextBeforeCursor(cibleAvant.length() + 1, 0);
            if ((sel != null && sel.length() > 0) || a == null || !a.toString().equals(cibleAvant)) return false;
            ic.beginBatchEdit();
            ic.deleteSurroundingText(cibleAvant.length(), 0);
            ic.commitText(texte, 1);
            ic.endBatchEdit();
            proposerAnnulation(cibleAvant, texte);
            noterInsertion(texte, "");
            return true;
        }
        return false;
    }

    /** Espace manquant entre le texte déjà écrit et le texte dicté (« Coucou » + « On se voit… »). */
    static String espacer(String texte, String avant) {
        if (avant.isEmpty() || texte.isEmpty()) return texte;
        char d = avant.charAt(avant.length() - 1), p = texte.charAt(0);
        if (Character.isWhitespace(d) || Character.isWhitespace(p)) return texte;
        if ("([{«'’\"/@#-".indexOf(d) >= 0 || ",.;:!?)]}»…%".indexOf(p) >= 0) return texte;
        return " " + texte;
    }

    // MARK: dictionnaire qui apprend seul (mots corrigés après notre dernière dictée)

    private void noterInsertion(String t, String avant) {
        if (discret(getCurrentInputEditorInfo())) return;
        try {
            JSONObject d = new JSONObject().put("texte", t).put("avant", avant.length() > 2000 ? avant.substring(avant.length() - 2000) : avant)
                    .put("date", System.currentTimeMillis());
            Reglages.p(this).edit().putString("dernierInsere", d.toString()).apply();
        } catch (Exception ignore) {}
    }

    private void verifierCorrections() {
        if (discret(getCurrentInputEditorInfo())) return;
        SharedPreferences p = Reglages.p(this);
        try {
            JSONObject d = new JSONObject(p.getString("dernierInsere", "{}"));
            String ecrit = d.optString("texte");
            if (d.optBoolean("vu") || ecrit.isEmpty() || System.currentTimeMillis() - d.optLong("date") > 30 * 60_000L) return;
            InputConnection ic = getCurrentInputConnection();
            CharSequence c = ic == null ? null : ic.getTextBeforeCursor(2000, 0);
            String champ = c == null ? "" : c.toString();
            if (champ.isEmpty() || champ.endsWith(ecrit)) return; // rien de changé (ou curseur ailleurs)
            List<String> mots = Corrections.dansLeChamp(ecrit, champ);
            if (mots.isEmpty()) return;
            p.edit().putString("dernierInsere", d.put("vu", true).toString()).apply();
            Reglages.ajouterMots(this, mots);
        } catch (Exception ignore) {}
    }

    // MARK: indications

    private void majIndication() {
        if (indication == null || etat.equals("travail")) return;
        if (finMessage != null) return; // un message est affiché
        int n = EnAttente.nombre();
        attente = n > 0;
        boolean pret = pret();
        indication.setText(pret ? "Ta dictée est prête : touche ici" : n > 1 ? n + " dictées attendent : touche ici pour réessayer"
                : attente ? "Une dictée attend : touche ici pour réessayer" : INVITE);
        indication.setTextColor(pret || attente ? violetTexte() : gris());
        croix.setVisibility(attente && !pret ? View.VISIBLE : View.GONE);
    }

    private int gris() { return sombre ? 0xFF8E8E93 : 0xFF8A8A93; }
    private int violetTexte() { return sombre ? 0xFFCDA0F5 : 0xFF7422B8; }

    /** Message passager (0 : il reste jusqu'à la prochaine action). */
    private void dire(String s, long duree, boolean jaune) {
        if (finMessage != null) h.removeCallbacks(finMessage);
        finMessage = null;
        indication.setText(s);
        indication.setTextColor(jaune ? (sombre ? 0xFFF5C542 : 0xFFA77800) : attente ? violetTexte() : gris());
        croix.setVisibility(attente ? View.VISIBLE : View.GONE);
        plan.requestLayout();
        if (duree > 0) {
            finMessage = () -> { finMessage = null; majIndication(); plan.requestLayout(); };
            h.postDelayed(finMessage, duree);
        }
    }

    private void commencerMots() {
        if (finMessage != null) { h.removeCallbacks(finMessage); finMessage = null; }
        arreterMots();
        indication.setTextColor(violetTexte());
        motSuivant = new Runnable() {
            @Override public void run() {
                indication.animate().alpha(0).setDuration(150).withEndAction(() -> {
                    indication.setText(MOTS_TRAVAIL[hasard.nextInt(MOTS_TRAVAIL.length)]);
                    indication.animate().alpha(1).setDuration(200).start();
                }).start();
                h.postDelayed(this, 2200);
            }
        };
        indication.setText(MOTS_TRAVAIL[hasard.nextInt(MOTS_TRAVAIL.length)]);
        h.postDelayed(motSuivant, 2200);
    }

    /** Arrête aussi le fondu en cours : sinon « Je polis… » revenait par-dessus le message suivant. */
    private void arreterMots() {
        if (motSuivant != null) { h.removeCallbacks(motSuivant); motSuivant = null; }
        if (indication != null) { indication.animate().cancel(); indication.setAlpha(1); }
    }

    private void finTravail() {
        arreterMots();
        if (micro != null) micro.tourner(false);
        if (croix != null) croix.setVisibility(View.GONE);
    }

    // MARK: le voile (même vague que dans l'appli)

    private void ouvrirVoile() {
        voile.demande(modeDemande);
        if (voile.getVisibility() == View.VISIBLE) return;
        voile.setVisibility(View.VISIBLE);
        if (respiration != null) respiration.pause(); // caché dessous
        voile.setAlpha(1);
        voile.demarrer();
        if (voile.isAttachedToWindow() && voile.getWidth() > 0) {
            float cx = voile.getWidth() / 2f, cy = dp(140);
            float r = (float) Math.hypot(Math.max(cx, voile.getWidth() - cx), Math.max(cy, voile.getHeight() - cy));
            Animator a = ViewAnimationUtils.createCircularReveal(voile, (int) cx, (int) cy, dp(44), r);
            a.setDuration(420);
            a.setInterpolator(new android.view.animation.DecelerateInterpolator(1.6f));
            a.start();
        }
        couleurBarreNavigation();
    }

    private void fermerVoile() {
        if (voile == null || voile.getVisibility() != View.VISIBLE) return;
        voile.animate().alpha(0).setDuration(220).setListener(new AnimatorListenerAdapter() {
            @Override public void onAnimationEnd(Animator a) {
                voile.animate().setListener(null);
                if (session.ecoute()) { voile.setAlpha(1); return; }
                voile.setVisibility(View.GONE);
                voile.arreter();
                if (respiration != null && isInputViewShown()) respiration.resume();
                couleurBarreNavigation();
            }
        }).start();
    }

    /** Le voile : dégradé radial, cercles qui s'éloignent du rond, barres de chaque côté, chrono. Tout dessiné ici. */
    private final class Voile extends View {
        private final Paint fond = new Paint(), anneau = new Paint(Paint.ANTI_ALIAS_FLAG), orbe = new Paint(Paint.ANTI_ALIAS_FLAG),
                bordOrbe = new Paint(Paint.ANTI_ALIAS_FLAG), barre = new Paint(Paint.ANTI_ALIAS_FLAG), chrono = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float cx, cy, gx, dx, hy;
        private final float[] niveaux = new float[5];
        private float cible;
        private boolean demande, anime;
        private Drawable icone;
        private int[] couleurs;

        Voile() {
            super(ClavierService.this);
            anneau.setStyle(Paint.Style.STROKE); anneau.setColor(Color.WHITE);
            orbe.setColor(0x24FFFFFF);
            bordOrbe.setStyle(Paint.Style.STROKE); bordOrbe.setColor(0x59FFFFFF);
            barre.setColor(0xE6FFFFFF);
            chrono.setColor(Color.WHITE); chrono.setTextAlign(Paint.Align.CENTER);
            chrono.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
            setClickable(true);
            demande(false);
        }

        void repere(float cx, float cy, float gx, float dx, float hy) { this.cx = cx; this.cy = cy; this.gx = gx; this.dx = dx; this.hy = hy; fond.setShader(null); }

        void demande(boolean d) {
            demande = d;
            couleurs = d ? (sombre ? new int[]{0xFF1C8597, 0xFF1D5C8E, 0xFF262F7A, 0xFF140F3D} : new int[]{0xFF2BC8D9, 0xFF2A8FC9, 0xFF3A4FB0, 0xFF2A1C6E})
                    : (sombre ? new int[]{0xFF7E2BA6, 0xFF5F1F8C, 0xFF43166C, 0xFF240B40} : new int[]{0xFFC043E6, 0xFF9A30D6, 0xFF7422B8, 0xFF4C1487});
            icone = new Dessins.Icone(d ? Dessins.Icone.Genre.ETINCELLES : Dessins.Icone.Genre.MICRO, dp(36), Color.WHITE);
            fond.setShader(null);
            invalidate();
        }

        int couleurBas() { return couleurs[3]; }

        void niveau(float n) { cible = n; }
        void demarrer() { anime = true; java.util.Arrays.fill(niveaux, 0); postInvalidateOnAnimation(); }
        void arreter() { anime = false; }

        @Override protected void onDraw(Canvas c) {
            int w = getWidth(), hh = getHeight();
            if (fond.getShader() == null && w > 0)
                fond.setShader(new RadialGradient(w / 2f, hh * .34f, Math.max(w, hh) * 1.05f, couleurs, new float[]{0, .28f, .62f, 1}, Shader.TileMode.CLAMP));
            c.drawRect(0, 0, w, hh, fond);
            long t = SystemClock.elapsedRealtime();
            float r = dp(44);
            // Trois cercles qui s'éloignent du rond (comme dans l'appli)
            anneau.setStrokeWidth(dp(1.5f));
            for (int i = 0; i < 3; i++) {
                float p = ((t + i * 730) % 2200) / 2200f;
                anneau.setAlpha((int) (140 * (1 - p)));
                c.drawCircle(cx, cy, r + p * dp(70), anneau);
            }
            c.drawCircle(cx, cy, r, orbe);
            bordOrbe.setStrokeWidth(dp(1.5f));
            c.drawCircle(cx, cy, r - dp(.75f), bordOrbe);
            icone.setBounds((int) (cx - r), (int) (cy - r), (int) (cx + r), (int) (cy + r));
            icone.draw(c);
            // Barres : le niveau du micro part du rond vers l'extérieur
            System.arraycopy(niveaux, 0, niveaux, 1, 4);
            niveaux[0] = niveaux[0] * .5f + cible * .5f;
            float lb = dp(4), esp = dp(4), hmax = dp(30), hmin = dp(5);
            for (int i = 0; i < 5; i++) {
                float v = Math.min(1, niveaux[i] * (1.15f - i * .08f) + (anime ? .04f * (float) Math.sin(t / 180.0 + i) : 0));
                float bh = hmin + (hmax - hmin) * Math.max(0, v);
                float xg = gx + (2 - i) * (lb + esp), xd = dx - (2 - i) * (lb + esp);
                c.drawRoundRect(xg - lb / 2, cy - bh / 2, xg + lb / 2, cy + bh / 2, lb / 2, lb / 2, barre);
                c.drawRoundRect(xd - lb / 2, cy - bh / 2, xd + lb / 2, cy + bh / 2, lb / 2, lb / 2, barre);
            }
            // Chrono
            long s = (SystemClock.elapsedRealtime() - debutEcoute) / 1000;
            chrono.setTextSize(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 26, getResources().getDisplayMetrics()));
            c.drawText(s / 60 + ":" + String.format(java.util.Locale.FRANCE, "%02d", s % 60), cx, hy - (chrono.descent() + chrono.ascent()) / 2, chrono);
            if (anime && getVisibility() == View.VISIBLE) postInvalidateOnAnimation();
        }
    }

    // MARK: retour haptique (réglé dans l'appli : Non, Léger, Moyen, Fort)

    private void vibrer(String style) {
        double force = Reglages.haptique(this);
        if (force <= 0 || plan == null) return;
        Vibreur.vibrer(this, plan, style, force);
    }

    private int dp(float v) { return Math.round(v * getResources().getDisplayMetrics().density); }
}
