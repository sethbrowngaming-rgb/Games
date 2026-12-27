"""Contact sheet for checking frames: python tools/sheet.py out.jpg cols width img..."""
import sys
from PIL import Image
o, c, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); im = [Image.open(f).convert("RGB") for f in sys.argv[4:]]
h = int(w * im[0].height / im[0].width); s = Image.new("RGB", (c * w, -(-len(im) // c) * h))
for i, x in enumerate(im): s.paste(x.resize((w, h)), (i % c * w, i // c * h))
s.save(o, quality=88)
