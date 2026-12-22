"""Generate Mira's mipmapped 512 px atlas sources. Pillow and NumPy."""

from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

out = Path(__file__).resolve().parents[3] / "frontends/godot/assets/people"
rng = np.random.default_rng(1801)


def weave(width, height, colour, creases, grain=1.6):
    y, x = np.mgrid[:height, :width]
    u, v = x / width, y / height
    shade = (
        1
        + 0.016 * np.sin(2.4 * x + 1.5 * y)
        + 0.027 * np.cos(x * 0.17 + y * 0.09)
        + 0.035 * np.sin(x * 0.063 - y * 0.053)
    )
    shade += 0.043 * np.sin(x * 0.348 + np.sin(0.12 * y)) * 0.65 + 0.032 * np.sin(y * 0.327 + 0.022 * x)
    shade += grain * rng.normal(0, 0.034, shade.shape)
    for cx, cy, slope, length, span, amount in creases:
        cross = (v - cy - (u - cx) * slope + 0.014 * np.sin(13 * (u - cx))) / span
        shade += (
            amount
            * np.exp(-(((u - cx) / length) ** 2))
            * (0.61 * np.exp(-((cross + 1.42) ** 2)) - np.exp(-(cross**2)))
        )
    rgb = np.array(colour) * shade[:, :, None]
    return Image.fromarray(np.uint8(np.clip(rgb, 0, 255)))


dark, light, thread = "#50282a", "#ba6550", "#d4946e"


def seam(d, points):
    d.line(points, dark, 4)
    d.line([(x, y - 2) for x, y in points], light, 2)
    d.line([(x, y + 2) for x, y in points], "#9c4939", 2)
    for start, end in zip(points, points[1:]):
        x, y = start
        for i in range(x + 2, end[0], 6):
            j = round(y + (i - x) * (end[1] - y) / (end[0] - x))
            d.line((i, j - 3, i + 2, j - 3), thread)


coat = Image.open(out / "oxide.png").convert("RGB")
for back in (False, True):
    folds = []
    for s in (-1, 1):
        folds.extend(
            [
                (0.5 + s * x, y, s * m, l, w, b)
                for x, y, m, l, w, b in [
                    (0.32, 0.31, 0.52, 0.11, 0.031, 0.18),
                    (0.39, 0.46, -0.54, 0.12, 0.021, 0.21),
                    (0.25, 0.57, -0.9, 0.09, 0.045, 0.18),
                    (0.32, 0.71, 0.44, 0.17, 0.028, 0.14),
                    (0.31, 0.77, -0.41, 0.15, 0.022, 0.20),
                    (0.13, 0.852, -0.52, 0.11, 0.017, 0.19),
                    (0.38, 0.875, 0.19, 0.09, 0.015, 0.22),
                ]
            ]
        )
    cloth = weave(240, 256, (130, 56, 42), folds)
    y, x = np.mgrid[:256,:240]
    fade = .19*np.exp(-((y-95)/55)**2) * np.exp(-((abs(x-120)-64)/39)**2)
    crease = -.18*np.exp(-((y-188-12*np.cos(x/27))/9)**2)
    cloth = Image.fromarray(np.uint8(np.array(cloth)*(1+fade+crease)[:,:,None]))
    d = ImageDraw.Draw(cloth)
    if back:
        d.polygon([(0, 0), (240, 0), (240, 56), (120, 80), (0, 56)], "#75332c")
        # Faded shoulders, protected fold over the box pleat.
        panel = weave(240,80,(88,39,34),[(.53,.81,.04,.5,.053,.29)])
        mask = Image.new("L", panel.size)
        ImageDraw.Draw(mask).polygon([(0,0),(239,0),(239,51),(120,76),(0,51)],255)
        cloth.paste(panel,(0,0),mask)
        for x in [80,160]:
            d.line((x,71,x+(-11 if x<120 else 11),112),"#642c25",3)
        seam(d, [(0, 51), (58, 67), (120, 76), (182, 67), (240, 51)])
        for x in [45, 195]:
            d.polygon([(x - 6, 64), (x + 3, 64), (x + 1, 158)], "#662b27")
            d.line((x + 4, 64, x + 2, 151), "#ad513d", 2)
            d.line((x - 5, 67, x + 6, 67), thread, 2)
    else:
        seam(d, [(0, 44), (79, 59), (161, 59), (240, 44)])
    seam(d, [(0, 229), (240, 229)])
    seam(d, [(0, 249), (240, 249)])
    for i in range(70):
        x, y = rng.integers(0, 230), rng.integers(244, 251)
        d.line((x, y, x + rng.integers(1, 9), y), "#c57b59")
    coat.paste(cloth, (240 * back, 0))
for s in (0, 1):
    sleeve = weave(
        128,
        256,
        (134, 57, 42),
        [
            (0.5, 0.1, -0.28, 0.34, 0.026, 0.13),
            (0.23, 0.36, 0.33, 0.2, 0.04, 0.16),
            (0.72, 0.48, 0.29, 0.26, 0.02, 0.22),
            (0.35, 0.55, -0.29, 0.34, 0.025, 0.27),
            (0.40, 0.61, 0.36, 0.32, 0.022, 0.23),
            (0.25, 0.69, -0.22, 0.19, 0.016, 0.25),
            (0.69, 0.78, -0.52, 0.19, 0.021, 0.21),
            (0.55, 0.853, 0.25, 0.3, 0.018, 0.22),
            (0.27, 0.876, -0.18, 0.2, 0.011, 0.24),
        ],
    )
    y, x = np.mgrid[:256,:128]
    bleached = .21*np.exp(-((y-45)/43)**2-((x-54)/38)**2)
    edge = -.28*np.clip((y-213)/19,0,1) - .14*np.exp(-((y-135)/38)**2)
    sleeve = Image.fromarray(np.uint8(np.array(sleeve)*(1+bleached+edge)[:,:,None]))
    d = ImageDraw.Draw(sleeve)
    seam(d, [(0, 232), (128, 232)])
    seam(d, [(0, 250), (128, 250)])
    d.line((24, 0, 21, 230), dark, 2)
    d.line((26, 0, 23, 230), light)
    if s == 0:
        # Frayed elbow darn, cut from an older, darker bolt.
        patch = [(10,126),(46,115),(57,119),(63,172),(54,180),(19,186),(13,177),(10,126)]
        # Carry the underlying compression through the darker replacement twill.
        patch_mask = Image.new("L", sleeve.size)
        ImageDraw.Draw(patch_mask).polygon(patch,255)
        cloth = np.array(sleeve)*[.43,.67,.82]
        sleeve.paste(Image.fromarray(np.uint8(cloth)),(0,0),patch_mask)
        d.line(patch, "#865040", 3)
        for i in range(8):
            d.line((13+i*5,128-i,12+i*5,123-i),"#d49260",2)
            d.line((21+i*5,183-i,22+i*5,178-i),"#b97752",2)
        d.line((23,157,48,147),"#301e1e",3)
        for i in range(6):
            d.line((25+i*4,152-i*2,28+i*4,160-i*2),"#ac7254",2)
    coat.paste(sleeve, (256 + 128 * s, 256))
# Placket, pocket, collar, hardware and facing underside
coat.paste(weave(128, 128, (120, 49, 38), [(0.5, 0.51, -0.15, 0.33, 0.04, 0.19)]), (0, 256))
d = ImageDraw.Draw(coat)
d.rectangle((0,256,127,263),"#552523")
d.line((0,264,127,264),"#b06148",2)
for y in [264, 377]:
    seam(d, [(0, y), (127, y)])
for x in [6, 121]:
    d.line((x, 256, x, 383), dark, 2)
    for y in range(261, 383, 5):
        d.line((x + 2, y, x + 2, y + 2), thread)
for i, col in enumerate(["#482325", "#c58458", "#96734d", "#423637", "#d2ad71", "#6d3029"]):
    d.rectangle((i * 40, 391, i * 40 + 38, 434), col)
coat.save(out / "MiraDock.png")

jeans = Image.open(out.parent / "characters/RenV2_RenV2.png").convert("RGB")
denim = weave(
    128,
    128,
    (59, 65, 73),
    [
        (0.48, 0.24, -0.26, 0.42, 0.024, 0.20),
        (0.24, 0.34, -0.16, 0.22, 0.02, 0.18),
        (0.63, 0.53, 0.26, 0.35, 0.017, 0.22),
        (0.5, 0.61, -0.14, 0.28, 0.017, 0.3),
        (0.45, 0.68, 0.32, 0.31, 0.02, 0.2),
        (0.45, 0.83, -0.31, 0.44, 0.02, 0.24),
        (0.48, 0.91, 0.15, 0.36, 0.02, 0.32),
    ],
    1.8,
)
d = ImageDraw.Draw(denim)
for x in [117]:
    d.line((x, 0, x, 127), "#24252c", 3)
    d.line((x + 2, 0, x + 2, 127), "#655945")
y, x = np.mgrid[:128,:128]
# Knee whiskers above the compressed band, blue-grey abrasion at the ankle.
shade = 1+.17*np.exp(-((y-63)/10)**2) + .21*np.exp(-((y-107)/3)**2)
for center, tilt in [(68,.14),(74,-.08),(78,.11),(101,-.12),(110,.06)]:
    shift = (y-center-tilt*(x-64)-1.4*np.sin(x*.17))
    shade += .19*np.exp(-((shift+2)/1.8)**2)-.29*np.exp(-(shift/1.6)**2)
denim = Image.fromarray(np.uint8(np.array(denim)*shade[:,:,None]))
jeans.paste(denim, (256, 256))
jeans.save(out / "MiraDenim.png")

# Reuse the registered Velin portrait and remove the crop's hard temple
# boundary. Reserve the unused jacket island for directional hair paint.
face = Image.open(out / "freckle.png").convert("RGB")
y, x = np.mgrid[:256, :220]
portrait = np.array(face, dtype=float)[:256, :220]
fade = np.clip((abs(x - 126) - 40) / 16, 0, 1) * np.clip((y - 112) / 26, 0, 1)
fade = np.maximum(fade, np.clip((y - 173) / 20, 0, 1))
skin = np.array([140, 91, 67]) * (1 - 0.18 * np.exp(-(((y - 205) / 25) ** 2)))[:, :, None]
portrait += np.exp(-(((abs(x - 126) - 26) / 15) ** 2) - ((y - 109) / 10) ** 2)[:, :, None] * [18, 12, 10]
portrait = portrait * (1 - 0.77 * fade[:, :, None]) + skin * 0.77 * fade[:, :, None]
# Remove only the portrait's baked eyes beneath the independent lid geometry.
# Leave the brows above and the freckles on the cheek intact.
dx = abs(x-126)-26
socket = np.clip((17-abs(dx))/5,0,1)*np.clip((7-abs(y-99))/3,0,1)
hollow = .86+.17*np.tanh((y-100)/2) - .11*(np.clip(dx/15,-1,1)**2)
portrait += socket[:,:,None]*(hollow[:,:,None]*[101,62,47]-portrait)
face.paste(Image.fromarray(np.uint8(portrait)), (0, 0))
hair = weave(192, 180, (60, 35, 31), [], 0.5)
y, x = np.mgrid[:180, :192]
strand = x + 6 * np.sin(y * 0.027 + x * 0.024) + 0.015 * y
lightness = (
    0.9
    + 0.11 * np.sin(strand * 0.49)
    + 0.053 * np.cos(strand * 1.73)
    + 0.14 * np.sin(strand * 0.155)
    + 0.27 * np.exp(-(((y - 58 - 9 * np.sin(x * 0.06)) / 23) ** 2))
    - 0.24 * (y / 180) ** 2
)
face.paste(Image.fromarray(np.uint8(np.array(hair) * lightness[:, :, None])), (192, 288))
hand = weave(
    128,
    128,
    (158, 105, 78),
    [(0.5, 0.57, 0.07, 0.29, 0.035, 0.15), (0.39, 0.28, 0.13, 0.28, 0.025, 0.13)],
    0.53,
)
d = ImageDraw.Draw(hand)
for i in range(4):
    x = 42 + i * 14
    d.ellipse((x - 5, 49, x + 5, 57), "#ac6e51")
    d.line((x - 4, 56, x + 2, 57), "#854d3d", 1)
face.paste(hand, (0, 384))
d = ImageDraw.Draw(face)
for i, col in enumerate(["#482824", "#694137", "#724534", "#c28a65", "#67362b", "#2d1e20"]):
    d.rectangle((i * 24, 314, i * 24 + 22, 343), col)
# Soft limbus and reflected lower iris. The top of the globe sits in shadow.
y, x = np.mgrid[:45,:117]
r = np.hypot(x-58,(y-22)*1.025)
iris = np.array([59,36,26]) + np.clip((y-14)/20,0,1)[:,:,None]*[28,20,11]
iris *= (1-.52*np.exp(-((r-18)/3.3)**2))[:,:,None]
iris[r<10.5] = [24,17,17]
mix = np.clip((r-18.2)/3.0,0,1)[:,:,None]
eye = iris*(1-mix) + mix*[110,91,78]
eye *= (.98-.48*np.exp(-((y-11)/8)**2)-.25*((x-58)/58)**2)[:,:,None]
eye += np.exp(-((x-52)/2.5)**2-((y-18)/2)**2)[:,:,None]*[156,146,126]
face.paste(Image.fromarray(np.uint8(eye)),(0,260))
for j, shade in enumerate([(109,64,47),(48,26,23),(95,56,41)]):
    for i in range(117):
        t = i/58 - 1
        col = tuple(round(v*(1-.28*t*t+.06*t)) for v in shade)
        d.line((i,345+j*11,i,355+j*11),col)
# Dedicated neck island with a cooler shadow below the jaw.
neck = weave(112, 114, (132, 86, 63), [(0.48, 0.29, 0, 0.62, 0.22, 0.21)], 0.6)
face.paste(neck, (390, 390))
face.save(out / "MiraVenn.png")
