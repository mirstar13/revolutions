"""Bake the concept and existing project swatches at gameplay texel density."""
from PIL import Image,ImageOps
from pathlib import Path
here=Path(__file__).parent
study=Image.open(here/'study.png').convert('RGB')
atlas=Image.new('RGB',(512,512),'#5f412e')
atlas.paste(study.crop((0,0,880,512)).resize((440,256)),(0,0))
for i,rect in enumerate([(1450,85,1650,193),(1445,513,1644,643),(1462,733,1640,900),(188,34,302,83),(222,400,310,466),(1518,353,1551,410)]):
    tile=study.crop(rect).resize((128,128))
    atlas.paste(tile,(128*(i%4),256+128*(i//4)))
ren=Image.open(here.parent/'salt/Ren.png')
atlas.paste(ren.crop((256,0,384,128)),(0,256))
atlas.paste(ren.crop((384,128,512,256)),(0,384))
atlas.paste(study.crop((1530,381,1541,399)).resize((128,128)),(128,384))
atlas.paste(ren.crop((384,0,512,128)),(256,256))
atlas.paste(ren.crop((256,128,384,256)),(256,384))
atlas.paste(ren.crop((384,384,512,512)),(384,384))
from PIL import ImageDraw
draw=ImageDraw.Draw(atlas)
draw.rectangle((441,40,511,148),fill="#827067")
for r,col in [(11,"#211c1e"),(8,"#624537"),(5,"#171318")]:
    draw.ellipse((468-r,88-r,468+r,88+r),fill=col)
draw.rectangle((464,84,465,85),fill="#f0dabd")
atlas.save(here/'RenV2.png')
