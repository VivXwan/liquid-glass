import sys
from PIL import Image, ImageDraw
# sbs.py web.png flutter.png out.png [w h]: the site on the left, Flutter (top-left crop) on the right.
web, fl, out = sys.argv[1:4]
a = Image.open(web).convert('RGB')
b = Image.open(fl).convert('RGB').crop((0, 0, a.width, a.height))
c = Image.new('RGB', (a.width * 2 + 20, a.height + 40), 'white')
c.paste(a, (0, 40)); c.paste(b, (a.width + 20, 40))
d = ImageDraw.Draw(c)
d.text((10, 10), 'ORIGINAL (web)', fill='black'); d.text((a.width + 30, 10), 'FLUTTER PORT', fill='black')
c.save(out)
