"""Reduce individually drawn heads and register them against the class stands."""

import argparse
import json
from pathlib import Path
import random
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, RACES, ROOT, load_image, read_ready, reduce_colors, remove_background, study_bands
from races import DETAILS, place_head, sample_head
from race_edges import finish_edges


MASTER = ROOT / "art_raw" / "frames" / "race_heads"
SOURCE = ROOT / "art_raw" / "concepts"
PILOT = ("fighter", "rogue", "monk")

# Each row is one class. Values set the scale and position of the separate drawn
# portraits, in race order. The crown stays over the original neck joint.
LAYOUT = {
    "fighter": [
        (12, 13, 6, 6), (12, 16, 6, 6), (12, 13, 6, 6), (12, 13, 6, 6),
        (12, 13, 6, 6), (12, 13, 6, 6), (14, 14, 5, 5), (15, 13, 5, 6),
    ],
    "rogue": [
        (12, 14, 6, 6), (12, 16, 6, 6), (13, 14, 6, 6), (13, 14, 6, 6),
        (12, 14, 6, 6), (13, 14, 6, 6), (13, 14, 6, 6), (15, 14, 6, 6),
    ],
    "monk": [
        (12, 13, 6, 6), (12, 16, 6, 6), (13, 13, 6, 6), (12, 14, 6, 6),
        (12, 13, 6, 6), (12, 13, 6, 6), (14, 14, 5, 6), (16, 14, 5, 6),
    ],
}

LAYOUT.update({
    'wizard': (
        (16, 14, 2, 5), (16, 17, 2, 5), (17, 15, 2, 5), (16, 15, 2, 5),
        (16, 14, 2, 5), (16, 15, 2, 5), (18, 16, 2, 4), (18, 15, 2, 5),
    ),
    'priest': (
        (11, 12, 6, 6), (12, 15, 6, 6), (13, 13, 6, 6), (12, 13, 6, 6),
        (11, 12, 6, 6), (12, 13, 6, 6), (14, 14, 5, 5), (15, 13, 5, 6),
    ),
    'barbarian': (
        (14, 13, 4, 6), (14, 16, 4, 6), (16, 14, 4, 6), (15, 14, 4, 6),
        (14, 13, 4, 6), (15, 14, 4, 6), (16, 15, 4, 5), (17, 14, 4, 6),
    ),
    'bard': (
        (16, 14, 3, 6), (16, 17, 3, 6), (17, 14, 3, 6), (16, 15, 3, 6),
        (16, 14, 3, 6), (16, 15, 3, 6), (17, 15, 3, 5), (18, 15, 3, 6),
    ),
    'druid': (
        (17, 13, 2, 6), (17, 16, 2, 6), (17, 14, 2, 6), (17, 14, 2, 6),
        (17, 13, 2, 6), (17, 14, 2, 6), (18, 15, 2, 5), (19, 15, 2, 5),
    ),
    'paladin': (
        (12, 13, 5, 6), (13, 16, 5, 6), (13, 14, 5, 6), (13, 14, 5, 6),
        (12, 13, 5, 6), (13, 14, 5, 6), (15, 15, 4, 5), (16, 14, 4, 6),
    ),
    'ranger': (
        (12, 13, 6, 6), (12, 16, 6, 6), (13, 14, 6, 6), (12, 14, 6, 6),
        (12, 13, 6, 6), (12, 14, 6, 6), (14, 15, 5, 5), (15, 14, 5, 6),
    ),
    'sorcerer': (
        (13, 13, 5, 6), (13, 16, 5, 6), (14, 14, 5, 6), (14, 14, 5, 6),
        (13, 13, 5, 6), (14, 14, 5, 6), (16, 15, 4, 5), (16, 14, 4, 6),
    ),
    'warlock': (
        (12, 13, 6, 6), (12, 16, 6, 6), (13, 14, 6, 6), (12, 14, 6, 6),
        (12, 13, 6, 6), (12, 14, 6, 6), (14, 15, 5, 5), (15, 14, 5, 6),
    ),
})


def refine_colors(image, race):
    """Preserve the subject's skin hue through majority-color reduction."""
    if race not in ("orc","dragonborn"):
        return
    pixels = image.load()
    for y in range(image.height):
        for x in range(image.width):
            r,g,b,a = pixels[x,y]
            if not a:
                continue
            if race == "orc" and g > 42 and g >= r - 9 and b < g*0.79:
                pixels[x,y] = (47,93,58,255) if g < 140 else (91,96,112,255)
            if race == "dragonborn" and r > 105 and g < r*0.72 and b < g*0.80:
                pixels[x,y] = (133,92,56,255) if r < 164 else (185,138,84,255)


def polish_portrait(head, hero, race):
    """Finish distinct ears, noses, and curls where those pixels meet the gear."""
    d = ImageDraw.Draw(head)
    ink, skin, light = "#14121c", "#e8c08a", "#f4d7b0"
    if (hero,race) == ("fighter","gnome"):
        d.ellipse((15,14,21,18),fill=skin,outline=ink)
        d.line((18,15,19,15),fill=light)
        d.point((15,14),fill=ink)
        d.ellipse((5,13,11,18),fill="#b98a54",outline=ink)
        d.point((7,15),fill=light)
        d.point((8,16),fill="#855c38")
    elif (hero,race) == ("fighter","halfling"):
        d.line([(6,13),(5,14),(6,16),(8,17),(9,15),(8,14),(10,13)],
               fill="#4a2c22",width=2)
        d.point([(6,14),(7,16),(9,14)],fill="#b98a54")
        d.point([(6,15),(8,13),(8,17),(10,15)],fill="#855c38")
        d.point((16,16),fill="#c4463e")
        d.point((17,16),fill=ink)
    elif (hero,race) == ("rogue","gnome"):
        d.polygon([(15,15),(17,15),(18,16),(18,17),(16,18),(15,17)],
                  fill=skin,outline=ink)
        d.point((17,16),fill=light)
        d.point((17,17),fill="#b98a54")
        d.ellipse((8,13,13,18),fill="#b98a54",outline=ink)
        d.point((10,15),fill=light)
    elif (hero,race) == ("rogue","halfling"):
        d.line([(8,15),(9,13),(11,14),(10,16),(11,17),(9,18)],fill="#4a2c22",width=2)
        d.point([(8,14),(9,14),(10,16),(9,17)],fill="#b98a54")
        d.line((15,16,16,16),fill="#c4463e")
        d.point((17,17),fill=ink)
    elif (hero,race) == ("monk","gnome"):
        d.polygon([(14,14),(16,14),(17,15),(17,16),(16,17),(14,16)],
                  fill=skin,outline=ink)
        d.point((16,15),fill=light)
        d.point((16,16),fill="#b98a54")
        d.ellipse((5,13,11,18),fill="#b98a54",outline=ink)
        d.point((7,15),fill=light)
        d.line([(7,12),(8,11),(10,11)],fill="#855c38")
    elif (hero,race) == ("monk","halfling"):
        d.arc((5,12,11,17),-160,120,fill="#855c38",width=2)
        d.arc((8,14,13,18),-180,80,fill="#4a2c22",width=2)
        d.point([(6,14),(7,13),(8,16),(11,15),(10,17)],fill="#b98a54")
        d.line((14,16,15,16),fill="#c4463e")
        d.point((16,17),fill=ink)
    elif (hero,race) == ("barbarian","orc"):
        d.polygon([(13,13),(17,13),(19,15),(17,18),(13,17)],
                  fill="#2f5d3a",outline=ink)
        d.line((14,16,18,16),fill="#5b6070")
        d.point([(16,15),(18,15)],fill="#f0ece0")
        d.point((16,14),fill=ink)
    elif (hero,race) == ("ranger","orc"):
        d.line([(13,16),(15,17),(17,17)],fill="#5b6070",width=2)
        d.point((16,15),fill="#f0ece0")
    elif (hero,race) == ("wizard","goliath"):
        d.line([(12,14),(13,15),(12,16)],fill="#16324f")
        d.point((14,15),fill="#3a3a4a")
    elif (hero,race) == ("paladin","goliath"):
        d.line([(13,15),(15,16),(13,18)],fill="#3a3a4a")
        d.point((16,17),fill="#26242e")


def import_portraits(hero, only=RACES):
    sheet = load_image(SOURCE / f"{hero}_race_heads.png")
    stand = read_ready(f"heroes/{hero}.png")[0][0]
    base, _ = sample_head(hero, stand)
    bands = study_bands(sheet, 2)
    default = [(14, 16, 5, 5)] * 8
    for index, race in enumerate(RACES):
        if race not in only:
            continue
        row, col = divmod(index,4)
        top, bottom = bands[row]
        source = sheet.crop((col*sheet.width//4,top,(col+1)*sheet.width//4,bottom))
        clean = remove_background(source)
        clean = clean.crop(clean.getbbox())
        refine_colors(clean,race)
        width,height,x,y = LAYOUT.get(hero,default)[index]
        ratio = min(width/clean.width, height/clean.height)
        palette = reduce_colors(clean,(round(clean.width*ratio),round(clean.height*ratio)))
        region = palette.crop(palette.getbbox())
        overlay = base.copy()
        overlay.alpha_composite(region,(x,y))
        polish_portrait(overlay,hero,race)
        finish_edges(overlay,hero,race)
        overlay.save(MASTER / f"{hero}_{race}.png")


def blind_sheet():
    orders = []
    sheet = Image.new("RGBA", (8*36,3*40), "#3a3a4a")
    for row, hero in enumerate(PILOT):
        race_order = list(RACES)
        random.Random(271+row).shuffle(race_order)
        orders.append(race_order)
        stand = read_ready(f"heroes/{hero}.png")[0][0]
        _, (x,y), _ = DETAILS[hero]
        for col, race in enumerate(race_order):
            place_head(sheet,stand,load_image(MASTER / f"{hero}_{race}.png"),
                       (col*36+2,row*40+5),(x,y))
    sheet.save(PREVIEW / "heads_blind_size.png")
    sheet.resize((sheet.width*4,sheet.height*4),NEAREST).save(PREVIEW / "heads_blind.png")
    return orders


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("classes", nargs="*")
    cli.add_argument("--races", nargs="+", choices=RACES, default=RACES)
    cli.add_argument("--blind", action="store_true")
    args = cli.parse_args()
    MASTER.mkdir(parents=True,exist_ok=True)
    for name in args.classes:
        import_portraits(name,args.races)
    if args.blind:
        print(json.dumps(blind_sheet()))
