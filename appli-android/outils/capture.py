"""Capture d'écran de l'essai : imprimée en petit dans le journal (base64), position du micro du clavier (--micro),
ou contrôle que la vague de l'écoute est ouverte (--voile)."""
import base64, io, sys
from PIL import Image

img = Image.open(sys.argv[1]).convert("RGB")
if sys.argv[2] == "--micro":
    # Le micro : le plus grand amas de violet (dégradé #4C1487 → #C043E6) dans le bas de l'écran
    w, h = img.size
    px = img.load()
    xs, ys = [], []
    for y in range(h // 2, h, 3):
        for x in range(0, w, 3):
            r, g, b = px[x, y]
            if 60 <= r <= 200 and g <= 80 and 120 <= b <= 240 and b > r:
                xs.append(x); ys.append(y)
    if not xs:
        print(0, 0)
    else:
        xs.sort(); ys.sort()
        print(xs[len(xs) // 2], ys[len(ys) // 2])
elif sys.argv[2] == "--voile":
    # Écoute ouverte : bords gauche et droit du clavier (sous les touches, clairs ou gris au repos) violets ou bleu nuit
    w, h = img.size
    px = img.load()
    pts = [px[x, y] for y in range(int(h * .78), int(h * .92), 6) for x in (6, w - 7)]
    colores = sum(1 for r, g, b in pts if b > r + 15 and b - g > 40)
    print(f"Voile : {colores} points colorés sur {len(pts)}")
    sys.exit(0 if colores > len(pts) * .8 else 1)
else:
    img.thumbnail((360, 800))
    o = io.BytesIO()
    img.save(o, "PNG", optimize=True)
    print("CAPTURE", sys.argv[2], base64.b64encode(o.getvalue()).decode())
