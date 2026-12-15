"""Original 128px tiled masonry, ribbed sheet and a screen-printed occupation notice."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
from random import Random
from math import cos, pi

out = Path(__file__).resolve().parents[2] / "frontends/godot/salt_house"
rng = Random(134)
for name in ("brick", "sheet"):
    im = Image.new("RGB", (128,128))
    d = ImageDraw.Draw(im)
    for y in range(128):
        for x in range(128):
            noise = rng.gauss(0, 5)
            if name == "brick":
                seam = y % 16 < 2 or (x + (y//16 % 2)*16) % 32 < 2
                tone = (96,92,77) if seam else (143,110,87)
                noise += 13*cos(((x+(y//16%2)*16)//32)%4*2+y//16*3) - 6*cos(x*pi/32)**8
            else:
                tone = (97,115,113)
                noise += 22*cos(2*pi*x/16) - (15 if y in (0,1,125) else 0)
            d.point((x,y),tuple(max(0,min(255,int(c+noise))) for c in tone))
    im.save(out / (name+".png"))
im=Image.new("RGB",(256,352),"#d2ba92")
d=ImageDraw.Draw(im)
font=lambda s:ImageFont.truetype("DejaVuSans-Bold.ttf",s)
d.rectangle((8,8,247,343),outline="#4c4640",width=3)
d.rectangle((15,18,240,143),fill="#844c3f")
for x,h in [(46,28),(87,57),(128,82),(169,104)]:
    d.rectangle((x,130-h,x+25,130),fill="#e5cdaa")
for y,t,size in [(151,"QUAY ORDER",29),(194,"07",70),(283,"NIGHT ACCESS",19),(308,"SUSPENDED",21)]:
    d.text((18,y),t,font=font(size),fill="#373b35")
for _ in range(2000):
    x,y=rng.randrange(256),rng.randrange(352)
    if rng.random()<0.45:d.point((x,y),fill="#ad977b")
im.save(out/"order.png")
