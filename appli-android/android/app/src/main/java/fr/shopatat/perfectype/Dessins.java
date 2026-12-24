package fr.shopatat.perfectype;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;
import android.view.View;
import android.view.animation.LinearInterpolator;

/** Ce que le clavier dessine lui-même : icônes au trait, logo, micro au dégradé de l'appli. */
final class Dessins {
    private Dessins() {}

    static final int VIOLET_FONCE = 0xFF4C1487, VIOLET = 0xFF7422B8, VIOLET_CLAIR = 0xFFC043E6, TURQUOISE = 0xFF2BC8D9;

    /** Icônes simples au trait (pas de dépendance, nettes à toutes les tailles). */
    static final class Icone extends Drawable {
        enum Genre { MICRO, GLOBE, EFFACER, RETOUR, ETINCELLES, CROIX, CHEVRON, ENVOYER, LOUPE, ANNULER, REMETTRE }
        private final Genre genre;
        private final Paint trait = new Paint(Paint.ANTI_ALIAS_FLAG), plein = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final float taille;

        Icone(Genre g, float taillePx, int couleur) {
            genre = g; taille = taillePx;
            trait.setStyle(Paint.Style.STROKE); trait.setStrokeCap(Paint.Cap.ROUND); trait.setStrokeJoin(Paint.Join.ROUND);
            plein.setStyle(Paint.Style.FILL);
            setCouleur(couleur);
        }

        void setCouleur(int c) { trait.setColor(c); plein.setColor(c); invalidateSelf(); }

        @Override public int getIntrinsicWidth() { return (int) taille; }
        @Override public int getIntrinsicHeight() { return (int) taille; }

        @Override public void draw(Canvas c) {
            float s = taille, cx = getBounds().exactCenterX(), cy = getBounds().exactCenterY();
            c.save();
            c.translate(cx - s / 2, cy - s / 2);
            trait.setStrokeWidth(s * 0.085f);
            Path p = new Path();
            switch (genre) {
                case MICRO: {
                    trait.setStrokeWidth(s * 0.09f);
                    c.drawRoundRect(new RectF(s * .36f, s * .1f, s * .64f, s * .58f), s * .14f, s * .14f, trait);
                    c.drawArc(new RectF(s * .22f, s * .3f, s * .78f, s * .74f), 0, 180, false, trait);
                    c.drawLine(s * .5f, s * .74f, s * .5f, s * .88f, trait);
                    break;
                }
                case GLOBE: {
                    trait.setStrokeWidth(s * .07f);
                    float r = s * .38f;
                    c.drawCircle(s / 2, s / 2, r, trait);
                    c.drawOval(new RectF(s / 2 - r * .45f, s / 2 - r, s / 2 + r * .45f, s / 2 + r), trait);
                    c.drawLine(s / 2 - r, s / 2, s / 2 + r, s / 2, trait);
                    c.drawLine(s / 2, s / 2 - r, s / 2, s / 2 + r, trait);
                    break;
                }
                case EFFACER: {
                    trait.setStrokeWidth(s * .07f);
                    p.moveTo(s * .34f, s * .24f); p.lineTo(s * .86f, s * .24f); p.lineTo(s * .86f, s * .76f); p.lineTo(s * .34f, s * .76f);
                    p.lineTo(s * .1f, s * .5f); p.close();
                    c.drawPath(p, trait);
                    c.drawLine(s * .48f, s * .38f, s * .7f, s * .62f, trait);
                    c.drawLine(s * .7f, s * .38f, s * .48f, s * .62f, trait);
                    break;
                }
                case RETOUR: {
                    trait.setStrokeWidth(s * .075f);
                    p.moveTo(s * .82f, s * .22f); p.lineTo(s * .82f, s * .58f); p.lineTo(s * .2f, s * .58f);
                    c.drawPath(p, trait);
                    Path f = new Path();
                    f.moveTo(s * .36f, s * .42f); f.lineTo(s * .2f, s * .58f); f.lineTo(s * .36f, s * .74f);
                    c.drawPath(f, trait);
                    break;
                }
                case REMETTRE:
                    c.scale(-1, 1, s / 2, s / 2); // même flèche, dans l'autre sens
                case ANNULER: {
                    trait.setStrokeWidth(s * .08f);
                    p.moveTo(s * .36f, s * .2f); p.lineTo(s * .18f, s * .38f); p.lineTo(s * .36f, s * .56f);
                    p.moveTo(s * .18f, s * .38f); p.lineTo(s * .6f, s * .38f);
                    p.arcTo(new RectF(s * .42f, s * .38f, s * .82f, s * .78f), -90, 180);
                    p.lineTo(s * .4f, s * .78f);
                    c.drawPath(p, trait);
                    break;
                }
                case ENVOYER: {
                    trait.setStrokeWidth(s * .075f);
                    c.drawLine(s * .5f, s * .82f, s * .5f, s * .2f, trait);
                    p.moveTo(s * .26f, s * .44f); p.lineTo(s * .5f, s * .2f); p.lineTo(s * .74f, s * .44f);
                    c.drawPath(p, trait);
                    break;
                }
                case LOUPE: {
                    trait.setStrokeWidth(s * .075f);
                    c.drawCircle(s * .44f, s * .44f, s * .24f, trait);
                    c.drawLine(s * .62f, s * .62f, s * .82f, s * .82f, trait);
                    break;
                }
                case ETINCELLES: {
                    etoile(c, s * .42f, s * .56f, s * .32f);
                    etoile(c, s * .76f, s * .26f, s * .16f);
                    etoile(c, s * .78f, s * .78f, s * .11f);
                    break;
                }
                case CROIX: {
                    c.drawCircle(s / 2, s / 2, s * .46f, plein);
                    Paint x = new Paint(trait);
                    x.setColor(Color.WHITE); x.setStrokeWidth(s * .09f);
                    c.drawLine(s * .34f, s * .34f, s * .66f, s * .66f, x);
                    c.drawLine(s * .66f, s * .34f, s * .34f, s * .66f, x);
                    break;
                }
                case CHEVRON: {
                    trait.setStrokeWidth(s * .13f);
                    p.moveTo(s * .25f, s * .38f); p.lineTo(s * .5f, s * .63f); p.lineTo(s * .75f, s * .38f);
                    c.drawPath(p, trait);
                    break;
                }
            }
            c.restore();
        }

        /** Étoile à quatre branches aux flancs creusés (comme les éclats de l'icône). */
        private void etoile(Canvas c, float x, float y, float r) {
            Path p = new Path();
            float k = r * .22f;
            p.moveTo(x, y - r);
            p.quadTo(x + k, y - k, x + r, y);
            p.quadTo(x + k, y + k, x, y + r);
            p.quadTo(x - k, y + k, x - r, y);
            p.quadTo(x - k, y - k, x, y - r);
            p.close();
            c.drawPath(p, plein);
        }

        @Override public void setAlpha(int a) { trait.setAlpha(a); plein.setAlpha(a); }
        @Override public void setColorFilter(ColorFilter f) { trait.setColorFilter(f); plein.setColorFilter(f); }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }

    /** Le logo : carré arrondi au dégradé violet et cinq barres blanches (l'onde de l'icône). */
    static final class Logo extends View {
        private final Paint fond = new Paint(Paint.ANTI_ALIAS_FLAG), barre = new Paint(Paint.ANTI_ALIAS_FLAG);
        Logo(Context c) { super(c); barre.setColor(Color.WHITE); }
        @Override protected void onDraw(Canvas c) {
            float s = Math.min(getWidth(), getHeight()), u = s / 24f;
            fond.setShader(new LinearGradient(0, 0, s, s, new int[]{VIOLET_FONCE, VIOLET, VIOLET_CLAIR}, null, Shader.TileMode.CLAMP));
            c.drawRoundRect(new RectF(0, 0, s, s), 7 * u, 7 * u, fond);
            int[] h = {6, 11, 15, 11, 6};
            for (int i = 0; i < 5; i++) {
                float x = (4.5f + i * 3.3f) * u, hh = h[i] * u;
                c.drawRoundRect(new RectF(x, (s - hh) / 2, x + 2.4f * u, (s + hh) / 2), 1.2f * u, 1.2f * u, barre);
            }
        }
    }

    /**
     * Le micro : disque au dégradé de l'appli, icône blanche, ombre violette ;
     * anneau turquoise qui se remplit pendant l'appui maintenu ; arc qui tourne pendant la mise au propre.
     */
    static final class Micro extends View {
        private final Paint disque = new Paint(Paint.ANTI_ALIAS_FLAG), anneau = new Paint(Paint.ANTI_ALIAS_FLAG), arc = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Icone icone;
        private float progres = 0;      // appui maintenu, 0 à 1
        private float angle = 0;
        private ValueAnimator rotation;

        Micro(Context c, float iconePx) {
            super(c);
            icone = new Icone(Icone.Genre.MICRO, iconePx, Color.WHITE);
            anneau.setStyle(Paint.Style.STROKE); anneau.setStrokeCap(Paint.Cap.ROUND); anneau.setColor(TURQUOISE);
            arc.setStyle(Paint.Style.STROKE); arc.setStrokeCap(Paint.Cap.ROUND); arc.setColor(VIOLET_CLAIR);
            setLayerType(LAYER_TYPE_SOFTWARE, null); // pour l'ombre portée du disque
        }

        void setProgres(float p) { progres = p; invalidate(); }

        void tourner(boolean oui) {
            if (oui == (rotation != null)) return;
            if (oui) {
                rotation = ValueAnimator.ofFloat(0, 360);
                rotation.setDuration(1100); rotation.setRepeatCount(ValueAnimator.INFINITE); rotation.setInterpolator(new LinearInterpolator());
                rotation.addUpdateListener(a -> { angle = (float) a.getAnimatedValue(); invalidate(); });
                rotation.start();
            } else { rotation.cancel(); rotation = null; invalidate(); }
        }

        @Override protected void onDetachedFromWindow() { super.onDetachedFromWindow(); tourner(false); }

        @Override protected void onDraw(Canvas c) {
            float w = getWidth(), h = getHeight(), r = Math.min(w, h) / 2f - dp(10);
            float cx = w / 2, cy = h / 2;
            disque.setShader(new LinearGradient(cx - r, cy - r, cx + r, cy + r, new int[]{VIOLET_FONCE, VIOLET, VIOLET_CLAIR},
                    new float[]{0, .48f, 1}, Shader.TileMode.CLAMP));
            disque.setShadowLayer(dp(12), 0, dp(7), 0x8C7422B8);
            c.drawCircle(cx, cy, r, disque);
            icone.setBounds((int) (cx - r), (int) (cy - r), (int) (cx + r), (int) (cy + r));
            icone.draw(c);
            RectF o = new RectF(cx - r - dp(4), cy - r - dp(4), cx + r + dp(4), cy + r + dp(4));
            if (progres > 0) { anneau.setStrokeWidth(dp(3.5f)); c.drawArc(o, -90, 360 * progres, false, anneau); }
            if (rotation != null) { arc.setStrokeWidth(dp(3)); c.drawArc(o, angle - 90, 108, false, arc); }
        }

        private float dp(float v) { return v * getResources().getDisplayMetrics().density; }
    }
}
