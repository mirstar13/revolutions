"""Register the portrait sheet to the V2 eye line, chin and ear islands."""
from pathlib import Path
from PIL import Image, ImageOps

here = Path(__file__).resolve().parent
out = here.parents[2] / "frontends/godot/assets/people"
base = Image.open(here.parent / "foundation/RenV2.png").convert("RGB")
sheet = Image.open(here / "study.png").convert("RGB")
for name, x, y, eye, ear in [
    ("freckle", 0, 0, 169, 429), ("umber", 627, 0, 160, 431),
    ("frost", 0, 627, 162, 402), ("sable", 627, 627, 160, 412)
]:
    atlas = base.copy()
    def paint(rect, dest):
        a,b,c,d = rect
        image = sheet.crop((x+a,y+b,x+c,y+d))
        atlas.paste(image.resize(dest[2:]),dest[:2])
    paint((eye-203,100,eye+150,515),(0,0,220,256))
    paint((ear-148,100,ear+207,515),(220,0,220,256))
    paint((eye-42,427,eye+42,480),(0,384,128,128))
    paint((eye-55,113,eye+40,155),(384,256,128,128))
    atlas.save(out / (name+".png"))

# Brightness-preserving washes leave the lapel hardware and ribbing intact.
for name, color in dict(oxide="#dd6238", indigo="#546b94", chalk="#e3e3d1",
                        sea="#4aa5a0", sage="#9da065", wine="#9d3853",
                        saffron="#efa626").items():
    atlas = base.copy()
    if name in ("saffron","indigo","oxide"):
        atlas.paste(ImageOps.colorize(base.crop((256,256,384,384)).convert("L"),"#111415",color,whitepoint=175),(256,256))
    for x in (0,128):
        cloth = base.crop((x,256,x+128,384)).convert("L")
        tint = color if not x else ("#28394a" if name in ("chalk","oxide","saffron") else "#d2ae80")
        atlas.paste(ImageOps.colorize(cloth,"#100e11",tint,whitepoint=115 if not x else 95),(x,256))
    atlas.save(out / (name+".png"))
