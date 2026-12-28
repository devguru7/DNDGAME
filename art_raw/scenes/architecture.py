"""Draw calm, repeating surfaces for the new lighthouse walls, shutter and cargo."""

import argparse
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, ROOT, read_ready, write_ready


INK = "#26242e"
CENTER = "#3a3a4a"
STONE = "#5b6070"
LIME = "#8a8f9c"


def wall(surface, variant, alt=False):
    upper = surface == "wall_top"
    base = STONE if upper else LIME
    image = Image.new("RGBA",(16,16),base)
    pen = ImageDraw.Draw(image)
    if upper:
        pen.line((0,1,15,1),fill=LIME)
        pen.line((0,14,15,14),fill=CENTER)
        pen.line((0,13,15,13),fill=LIME if alt else STONE)
        pen.line((7,2,7,12),fill=CENTER)
        pen.line((8,2,8,10),fill=LIME)
    else:
        pen.line((0,0,15,0),fill=INK)
        pen.line((0,7,15,7),fill=STONE)
        pen.line((10,1,10,6),fill=STONE)
        pen.line((5,8,5,12),fill=STONE)
        for y, tone in ((13,STONE),(14,CENTER),(15,INK)):
            pen.line((0,y,15,y),fill=tone)
        salt = "#c3c7cf"
        pen.line(((1,6),(4,6),(5,5),(9,5),(9,6)),fill=STONE)
        pen.line(((6,12),(8,12),(9,11),(13,11),(14,12)),fill=STONE)
        if variant == 0:
            pen.line((2,2,4,2),fill=salt)
            pen.line((8,9,10,9),fill=salt)
            pen.line((9,5,9,6),fill=STONE)
        elif variant == 1:
            pen.line((5,2,7,2),fill=salt)
            pen.line((7,9,8,9),fill=salt)
            pen.line(((11,4),(12,5),(13,5)),fill=STONE)
        else:
            pen.line((12,2,13,2),fill=salt)
            pen.line((11,9,13,9),fill=salt)
            pen.point(((3,5),(7,11),(8,11)),fill=STONE)
        if alt:
            pen.line((3,12,13,12),fill=STONE)
        return image
    if variant == 0:
        pen.point([(3,5),(4,5),(11,11)],fill=LIME if upper else STONE)
        pen.point((2,10),fill=CENTER if upper else INK)
    elif variant == 1:
        pen.line([(3,4),(4,6),(5,7),(5,8)],fill=CENTER if upper else INK)
        pen.point((10,11),fill=LIME if upper else STONE)
        pen.point((11,12),fill=LIME if upper else STONE)
    else:
        pen.point([(3,11),(4,11),(4,12)],fill="#2f5d3a" if not upper else CENTER)
        pen.line((10,5,12,5),fill=LIME if upper else STONE)
        pen.point((11,6),fill=LIME if upper else STONE)
    return image


def shutter(alt=False):
    image = Image.new("RGBA",(16,16),CENTER)
    pen = ImageDraw.Draw(image)
    for x in range(1,16,4):
        pen.line((x,0,x,15),fill=INK)
        pen.line((x+1,0,x+1,15),fill=STONE)
        if alt:
            pen.line((x+2,0,x+2,15),fill="#16324f")
    for y in (4,12):
        pen.line((0,y-1,15,y-1),fill=INK)
        pen.line((0,y,15,y),fill=CENTER if alt else STONE)
        for x in (3,11):
            pen.point((x,y),fill=LIME)
            pen.point((x,y+1),fill=INK)
    return image


def cargo(surface, alt=False):
    image = Image.new("RGBA",(16,16),"#4a2c22")
    pen = ImageDraw.Draw(image)
    if surface == "crate_top":
        for y in (1,7,13):
            pen.line((0,y,15,y),fill="#855c38")
            pen.line((0,y+1,15,y+1),fill=INK)
        pen.line((3,5,9,5), fill="#855c38")
        pen.line((7,11,12,11),fill="#855c38")
        if alt:
            pen.line((3,9,5,9),fill="#b98a54")
            pen.point((13,14),fill="#b98a54")
    else:
        pen.line((0,1,15,1),fill="#855c38")
        pen.line((0,7,15,7),fill=INK)
        pen.line((0,8,15,8),fill="#855c38")
        pen.line((0,14,15,14),fill=INK)
        pen.line((4,2,4,13),fill=INK)
        pen.line((5,2,5,13),fill="#855c38")
        pen.line((12,2,12,13),fill=INK)
        if alt:
            pen.point([(6,5),(6,11),(13,5),(13,11)],fill="#b98a54")
        else:
            pen.point([(4,6),(12,6),(4,11),(12,11)],fill=STONE)
    return image


def save(name, selected, study):
    folder = ROOT / "art_raw" / "concepts"
    selected.save(folder/f"{name}_structure_1.png")
    study.save(folder/f"{name}_structure_2.png")
    write_ready(f"tiles/{name}.png",[selected])


def build(section):
    if section == "walls":
        for surface in ("wall_top","wall_side"):
            for i in range(3):
                name = surface if i==0 else f"{surface}_{i+1}"
                save(name,wall(surface,i),wall(surface,i,True))
    elif section == "shutter":
        save("shutter",shutter(),shutter(True))
    else:
        for surface in ("crate_top","crate_side"):
            save(surface,cargo(surface),cargo(surface,True))


def proof(section):
    edges=((0,0,16,1),(0,15,16,16),(0,0,1,16),(15,0,16,16))
    if section=="walls":
        groups = [[surface, f"{surface}_2", f"{surface}_3"] for surface in ("wall_top","wall_side")]
    elif section=="shutter":
        groups = [["shutter"]]
    else:
        groups = [["crate_top"],["crate_side"]]
    out = Image.new("RGBA",(96*len(groups),96))
    for i, group in enumerate(groups):
        frames=[read_ready(f"tiles/{name}.png")[0][0] for name in group]
        for tile in frames:
            assert tile.crop(edges[0]).tobytes()==tile.crop(edges[1]).tobytes(), (group,"vertical seam")
            assert tile.crop(edges[2]).tobytes()==tile.crop(edges[3]).tobytes(), (group,"horizontal seam")
        for other in frames[1:]:
            assert all(other.crop(edge).tobytes()==frames[0].crop(edge).tobytes()
                       for edge in edges), (group,"variant edges")
        for y in range(6):
            for x in range(6):
                index=(x*7+y*13+(x*y)%5)%len(frames)
                out.alpha_composite(frames[index],(i*96+x*16,y*16))
    out.resize((out.width*4,out.height*4),NEAREST).save(PREVIEW/f"structure_{section}.png")


if __name__=="__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("section",choices=("walls","shutter","cargo"))
    args=parser.parse_args()
    build(args.section)
    proof(args.section)
