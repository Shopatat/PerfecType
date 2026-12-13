"""Capture d'écran de l'essai : imprimée en petit dans le journal (base64), ou position du micro du clavier (--micro)."""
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
else:
    img.thumbnail((360, 800))
    o = io.BytesIO()
    img.save(o, "PNG", optimize=True)
    print("CAPTURE", sys.argv[2], base64.b64encode(o.getvalue()).decode())
