"""Finish the ear, cheek and horn silhouettes on the individually drawn heads."""

from pathlib import Path
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEROES, NEAREST, PREVIEW, ROOT, read_ready, stone, write_ready
from races import DETAILS, place_head, sample_head


MASTER = ROOT/"art_raw"/"frames"/"race_heads"
# Tip and root follow the opening in each class's headwear.
EARS = {
    "fighter": ((2,10),(10,15)), "wizard": ((2,11),(9,15)),
    "rogue": ((3,11),(11,15)), "priest": ((3,10),(10,14)),
    "barbarian": ((2,12),(9,16)), "bard": ((1,12),(9,16)),
    "druid": ((1,11),(9,15)), "monk": ((3,11),(10,15)),
    "paladin": ((2,11),(9,15)), "ranger": ((3,10),(10,15)),
    "sorcerer": ((2,11),(10,15)), "warlock": ((3,10),(10,14)),
}
# The back horn starts under the hat. The fronts curve up and out.
HORNS = {
    "fighter": (((6,2),(10,9)),((17,3),(15,9))),
    "wizard": (((3,2),(7,8)),((16,1),(14,9))),
    "rogue": (((5,2),(9,10)),((19,3),(16,10))),
    "priest": (((6,2),(9,9)),((17,3),(14,9))),
    "barbarian": (((7,2),(11,9)),((18,2),(15,9))),
    "bard": (((2,2),(6,9)),((17,2),(14,11))),
    "druid": (((6,1),(9,9)),((17,1),(14,10))),
    "monk": (((4,3),(8,9)),((17,2),(13,10))),
    "paladin": (((4,2),(8,10)),((16,2),(12,10))),
    "ranger": (((5,2),(9,9)),((18,3),(14,9))),
    "sorcerer": (((6,3),(10,10)),((19,2),(15,9))),
    "warlock": (((6,2),(10,10)),((18,2),(14,10))),
}
# Cheek highlight, then the two points where teeth rise from the lower jaw.
ORC = {
    "fighter": (((11,15),(11,16),(12,16)),((14,16),(15,17))),
    "wizard": (((10,14),(11,14),(11,15)),((11,16),(13,16))),
    "rogue": (((11,15),(12,16),(13,16)),((15,16),(16,17))),
    "priest": (((11,13),(12,14),(13,13)),((14,15),(16,15))),
    "barbarian": (((14,14),(14,15),(15,15)),((16,15),(18,15))),
    "bard": (((11,16),(12,16),(12,17)),((14,17),(16,17))),
    "druid": (((9,15),(10,15),(10,16)),((11,16),(12,17))),
    "monk": (((10,15),(11,16),(10,16)),((13,16),(15,16))),
    "paladin": (((10,16),(11,17),(12,17)),((12,16),(14,17))),
    "ranger": (((12,15),(13,14),(13,15)),((15,16),(16,16))),
    "sorcerer": (((13,15),(13,16),(14,16)),((15,16),(17,16))),
    "warlock": (((11,16),(12,16),(12,17)),((13,17),(14,16))),
}


def finish_edges(head,hero,race):
    pen = ImageDraw.Draw(head)
    if race == "elf":
        (x,y),(u,v) = EARS[hero]
        pen.polygon([(x,y),(x+3,y+1),(u,v-2),(u+1,v),
                     (u-1,v+2),(x+3,y+3)],fill="#e8c08a",outline="#14121c")
        pen.line([(x+1,y+1),(x+4,y+2),(u-1,v)],fill="#f4d7b0")
        pen.point((u,v),fill="#b98a54")
        pen.point((u-1,v+1),fill="#855c38")
    elif race == "orc":
        cheek,teeth = ORC[hero]
        pen.point(cheek,fill="#5ac878")
        for x,y in teeth:
            if (x,y+1) not in cheek and head.getpixel((x,y+1))[3]:
                pen.point((x,y+1),fill="#8a8f9c")
            pen.point((x,y),fill="#f0ece0")
    elif race == "tiefling":
        horns = Image.new("RGBA",head.size)
        pen = ImageDraw.Draw(horns)
        for (x,y),(u,v) in HORNS[hero]:
            side = 1 if x < u else -1
            pen.polygon([(x,y),(x+side,y+1),(x+side,y+3),
                         (u+side,v-2),(u+side,v+1),(u-side,v+1),
                         (x-side,y+4)],fill="#7a1f2b",outline="#14121c")
            pen.line([(x,y+1),(x,y+3),(u,v-1)],fill="#c4463e")
        horns.alpha_composite(head)
        head.paste(horns)


def main():
    races = ("elf","orc","tiefling")
    detail = stone((6*36,6*38))
    for row, hero in enumerate(HEROES):
        stand = read_ready(f"heroes/{hero}.png")[0][0]
        _, anchor, _ = DETAILS[hero]
        original,_ = sample_head(hero,stand)
        for column,race in enumerate(races):
            path = MASTER/f"{hero}_{race}.png"
            overlay = Image.open(path).convert("RGBA")
            finish_edges(overlay,hero,race)
            assert ImageChops.subtract(original.getchannel("A"),overlay.getchannel("A")).getbbox() is None
            overlay.save(path)
            write_ready(f"heads/{hero}_{race}.png",[overlay])
            col = column+(row//6)*3
            place_head(detail,stand,overlay,(col*36+2,(row%6)*38+5),anchor)
    detail.save(PREVIEW/"race_edges_size.png")
    detail.resize((detail.width*3,detail.height*3),NEAREST).save(PREVIEW/"race_edges.png")


if __name__=="__main__":
    main()
