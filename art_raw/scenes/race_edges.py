"""Finish the ear, cheek and horn silhouettes on the individually drawn heads."""

from pathlib import Path
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEROES, NEAREST, PREVIEW, ROOT, read_ready, stone
from races import DETAILS, place_head, sample_head


MASTER = ROOT/"art_raw"/"frames"/"race_heads"
# The socket belongs to the side of the temple, just under the brim or hood.
EAR_SOCKETS = {
    "fighter": (8,15), "wizard": (7,15), "rogue": (8,15), "priest": (8,14),
    "barbarian": (6,15), "bard": (6,15), "druid": (5,15), "monk": (8,14),
    "paladin": (7,15), "ranger": (8,14), "sorcerer": (7,14), "warlock": (8,14),
}
# Tip, bend, and root in native pixels. The hat or hair goes over the horn root.
HORNS = {
    "fighter": (((6,6),(7,8),(10,11)),((17,5),(18,8),(15,10))),
    "wizard": (((3,6),(4,8),(7,10)),((16,5),(18,7),(14,10))),
    "rogue": (((6,5),(5,8),(9,11)),((18,6),(19,8),(15,11))),
    "priest": (((6,6),(5,8),(8,10)),((16,6),(17,8),(14,10))),
    "barbarian": (((7,5),(6,8),(11,10)),((18,6),(19,8),(16,10))),
    "bard": (((4,6),(3,8),(7,11)),((17,6),(18,9),(14,11))),
    "druid": (((6,6),(7,8),(9,10)),((17,5),(16,8),(13,10))),
    "monk": (((5,6),(5,8),(8,11)),((16,6),(17,8),(13,11))),
    "paladin": (((5,6),(4,8),(8,11)),((14,5),(16,7),(12,10))),
    "ranger": (((6,5),(5,8),(9,10)),((18,6),(18,8),(14,10))),
    "sorcerer": (((6,6),(5,8),(10,11)),((18,5),(19,8),(15,10))),
    "warlock": (((6,6),(6,8),(10,11)),((17,5),(18,7),(14,11))),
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
        _,target = EAR_SOCKETS[hero]
        def rim(y):
            return next((x for x in range(head.width) if head.getpixel((x,y))[3]),head.width-1)
        # Pick the nearest opening wide enough for a three-pixel point to
        # emerge without painting anything over the hat or face.
        roots = [(rim(y),y) for y in range(target-2,target+3)
                 if 4<=rim(y)<=11 and min(rim(y-2),rim(y-1))>=rim(y)-1]
        x,y = min(roots,key=lambda p:abs(p[1]-target),default=EAR_SOCKETS[hero])
        ear = Image.new("RGBA",head.size)
        brush = ImageDraw.Draw(ear)
        brush.polygon([(x-3,y-2),(x-1,y-2),(x+1,y),(x-1,y+1)],
                      fill="#e8c08a",outline="#14121c")
        brush.line([(x-3,y-2),(x-2,y-1),(x-1,y)],fill="#f4d7b0")
        brush.point((x,y),fill="#855c38")
        # Place the brim and hood in front of the ear.
        ear.alpha_composite(head)
        head.paste(ear)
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
        for (x,y),(m,n),(u,v) in HORNS[hero]:
            side = 1 if x < u else -1
            pen.polygon([(x,y),(m+side,n-1),(u+side,v-2),(u+side,v+1),
                         (u-2*side,v+1),(m-2*side,n),(x-side,y+1)],
                        fill="#7a1f2b",outline="#14121c")
            pen.line([(x,y),(m,n-1),(m+side,n)],fill="#c4463e")
            pen.line([(m-side,n+1),(u-side,v)],fill="#4a2c22")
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
            assert ImageChops.subtract(original.getchannel("A"),overlay.getchannel("A")).getbbox() is None
            col = column+(row//6)*3
            place_head(detail,stand,overlay,(col*36+2,(row%6)*38+5),anchor)
    detail.save(PREVIEW/"race_edges_size.png")
    detail.resize((detail.width*3,detail.height*3),NEAREST).save(PREVIEW/"race_edges.png")


if __name__=="__main__":
    main()
