"""Stage a wall, repeating shutter and stacked cargo at the native game scale."""

from functools import lru_cache
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, READY, read_ready


@lru_cache(maxsize=None)
def tile(name):
    return read_ready(f"tiles/{name}.png")[0][0]


def material(image, name, rect, variations):
    x0,y0,x1,y1 = rect
    for y in range(y0,y1,16):
        for x in range(x0,x1,16):
            selector = (x//16*7+y//16*13+(x//16*y//16)%5)%3 if variations else 0
            full = name if selector==0 else f"{name}_{selector+1}"
            patch = tile(full).crop((0,0,min(16,x1-x),min(16,y1-y)))
            image.alpha_composite(patch,(x,y))


def sprite(image,name,x,y):
    px = read_ready(name+".png")[0][0]
    shadow = Image.new("RGBA",image.size)
    ImageDraw.Draw(shadow).ellipse((x-8,y-3,x+8,y+2),fill=(16,16,24,124))
    image.alpha_composite(shadow)
    image.alpha_composite(px,(x-px.width//2,y-px.height))


def main():
    scene = Image.new("RGBA",(360,154),"#16324f")
    material(scene,"water",(0,0,360,154),False)
    material(scene,"stone",(18,41,342,143),True)
    material(scene,"wall_side",(18,26,342,58),True)
    material(scene,"wall_top",(18,18,342,34),True)
    material(scene,"shutter",(155,28,203,76),False)
    pen = ImageDraw.Draw(scene)
    pen.line((155,28,155,76),fill="#26242e",width=2)
    pen.line((203,28,203,76),fill="#26242e",width=2)
    pen.line((18,143,342,143),fill="#5b6070",width=2)
    material(scene,"crate_side",(67,100,115,131),False)
    material(scene,"crate_top",(67,88,115,103),False)
    material(scene,"crate_side",(85,86,118,100),False)
    material(scene,"crate_top",(85,70,118,86),False)
    material(scene,"crate_side",(227,96,259,112),False)
    material(scene,"crate_top",(227,80,259,96),False)
    for name,x,y in (("decor/torch",132,57),("decor/torch",216,57),
                     ("heroes/fighter",146,116),("monsters/guard",221,129),
                     ("heroes/wizard",291,110)):
        sprite(scene,name,x,y)
    if (READY/"npc/mechanic.png").is_file():
        sprite(scene,"npc/mechanic",96,138)
    scene.save(PREVIEW/"structures_size.png")
    scene.resize((1080,462),NEAREST).save(PREVIEW/"structures.png")


if __name__=="__main__":
    main()
