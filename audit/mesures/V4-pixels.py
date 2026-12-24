import sys
from PIL import Image, ImageChops
a,b=[Image.open(x).convert('RGB') for x in sys.argv[1:3]]
print(sys.argv[1].split('/')[-1],a.size,b.size,end=' ')
d=ImageChops.difference(a,b).convert('L'); n=sum(d.histogram()[9:]); print('pixels>8:',n,f'{100*n/(a.width*a.height):.3f}%','boite',d.point(lambda v:255 if v>8 else 0).getbbox(),'max',d.getextrema()[1])
