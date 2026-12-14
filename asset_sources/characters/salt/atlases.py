"""Bake the original paint sheet and garment construction details into four atlases."""
from pathlib import Path
from math import sin, cos, exp
from PIL import Image, ImageDraw

HERE = Path(__file__).parent
NAMES = ("Ren", "Mara", "Orra", "Rigger")
source = Image.open(HERE / "paint.png").convert("RGB")
w, h = source.size
for index, name in enumerate(NAMES):
    x = round(index * w / 4)
    right = round((index + 1) * w / 4)
    waist = round(h * 0.417)
    face = source.crop((x, 0, right, waist))
    coat = source.crop((x, waist, right, h))
    image = Image.new("RGB", (512, 512))
    image.paste(face.resize((192, 192), Image.Resampling.LANCZOS), (0, 0))
    image.paste(coat.resize((256, 256), Image.Resampling.LANCZOS), (0, 256))
    # Swatches sampled from the actual paint keep the sides continuous in colour.
    cloth = [(91,68,49),(67,78,83),(54,57,65),(139,74,40)][index]
    cheek = face.getpixel((face.width//4,face.height*62//100))
    hair = [(47,37,29),(38,31,26),(124,119,108),(87,55,33)][index]
    for n, base in enumerate([cloth,(61,65,66),(64,49,39),cheek,hair,(125,99,51),(94,98,97),(49,52,48)]):
        tile = Image.new("RGB",(128,128))
        for v in range(128):
            for u in range(128):
                ripple = sin(v*.12+2*cos(u*.047))
                fold = 12*exp(-((ripple+.76)/.19)**2)-9*exp(-((ripple+.47)/.22)**2)
                grain = 2*sin(v*1.6)+2*cos(u*1.8) if n!=4 else 9*sin(u*.8+sin(v*.07))
                shade = grain + fold * (1 if n in (0,1,5) else .18)
                tile.putpixel((u,v),tuple(max(0,min(255,round(c+shade))) for c in base))
        if n in (0,1,2,5):
            d = ImageDraw.Draw(tile)
            for u in [5,121]:
                d.line((u,0,u,127),fill=tuple(int(c*.65) for c in base))
                for v in range(0,128,5):
                    d.line((u+2,v,u+2,v+2),fill=tuple(int(c*1.2) for c in base))
        image.paste(tile,(256+n%2*128,n//2*128))
    image.save(HERE / (name+".png"))
