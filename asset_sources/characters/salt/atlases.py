"""Bake the original paint sheet and garment construction details into four atlases."""
from pathlib import Path
from PIL import Image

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
    swatches = Image.open(HERE / "swatch-paint.png").convert("RGB")
    def swatch(col,row,size):
        step = swatches.width/4
        box = tuple(round(n*step) for n in (col,row,col+1,row+1))
        return swatches.crop(box).resize(size,Image.Resampling.LANCZOS)
    for n,(col,row) in enumerate([(index,0),(0,2),(1,2),(2,2),(index,3),(3,2),(2,0),(2,2)]):
        image.paste(swatch(col,row,(128,128)),(256+n%2*128,n//2*128))
    # Sample forehead / temple instead of copying a second eye onto the nape.
    cheek = face.crop((int(face.width*.12),int(face.height*.53),
                       int(face.width*.24),int(face.height*.64)))
    image.paste(cheek.resize((128,128),Image.Resampling.BICUBIC),(384,128))
    image.paste(swatch(index,1,(192,64)),(0,192))
    image.save(HERE / (name+".png"))
