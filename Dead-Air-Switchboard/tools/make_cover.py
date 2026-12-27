from PIL import Image
import os
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
i = Image.open(R + "/build/cover_raw.png").convert("RGB"); w = int(1080 * 630 / 500); x = (1920 - w) // 2
i.crop((x, 0, x + w, 1080)).resize((630, 500), Image.LANCZOS).save(R + "/build/Dead-Air-Switchboard-Cover-630x500.png")
