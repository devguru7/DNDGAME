"""Paint the inventory at 16 px using the lighthouse palette and existing weapons."""

from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import ENCHANTED_WEAPONS, ITEM_IDS, NEAREST, PREVIEW, ROOT, read_ready, stone, write_ready


INK = "#14121c"
LEATHER = "#855c38"
BRASS = "#b98a54"
GOLD = "#f0c850"
PARCHMENT = "#e8c08a"
PALE = "#f0ece0"
SLATE = "#5b6070"
STEEL = "#8a8f9c"
SILVER = "#c3c7cf"
LEAF = "#2f5d3a"
GREEN = "#5ac878"
NAVY = "#16324f"
BLUE = "#2c5f8a"
ICE = "#50a0e6"
SKY = "#aadceb"
WINE = "#7a1f2b"
RED = "#c4463e"
AMBER = "#e8823a"
PURPLE = "#5a2f7a"
LILAC = "#d278dc"

# Vial cross sections: neck, shoulder, widest part, and base.
BOTTLES = {
    "potion_healing": ((6,3,4,3),RED,WINE),
    "potion_greater": ((5,4,5,4),RED,AMBER),
    "potion_heroism": ((4,4,5,2),BLUE,GOLD),
    "potion_giant": ((5,4,5,5),AMBER,WINE),
    "potion_invisibility": ((3,3,3,2),LILAC,SKY),
    "potion_resistance": ((3,3,5,3),GOLD,BRASS),
    "antitoxin": ((3,2,3,2),LEAF,GREEN),
    "acid": ((4,3,4,2),GREEN,LEAF),
    "alchemist_fire": ((5,2,5,3),AMBER,GOLD),
    "potion_speed": ((3,2,4,2),ICE,SKY),
}
RUNES = {
    "missiles": (BLUE,[[(6,10),(10,6)],[(7,10),(10,9)]]),
    "cure": (WINE,[[(8,6),(8,11)],[(6,8),(10,8)]]),
    "bless": (LEATHER,[[(6,9),(8,7),(10,9),(8,11),(6,9)],[(8,6),(8,7)]]),
    "misty": (SLATE,[[(6,7),(8,7),(9,6)],[(6,9),(10,9)],[(7,11),(9,11)]]),
    "fireball": (RED,[[(7,10),(6,8),(9,6),(8,9),(10,8),(9,11),(7,10)]]),
    "haste": (ICE,[[(9,6),(6,9),(9,8),(7,11)]]),
    "revivify": (LEAF,[[(8,6),(8,11)],[(6,10),(10,7)],[(6,7),(10,10)]]),
}


def equipment(name,alt):
    item = Image.new("RGBA",(16,16))
    pen = ImageDraw.Draw(item)
    if name.startswith("cloak_"):
        forest = name.endswith("elvenkind")
        light,cloth,shadow = (GREEN,LEAF,"#16324f") if forest else (SKY,BLUE,NAVY)
        hem = [(2,13),(4,5),(6,2),(10,2),(12,5),(13,12),(10,14),(6,13)]
        pen.polygon(hem,fill=cloth,outline=INK)
        pen.polygon([(8,4),(11,6),(12,12),(10,13),(9,11)],fill=shadow)
        pen.line([(5,4),(5,7),(4,11),(3,12)],fill=light if alt else SILVER)
        pen.point((8,4),fill=GOLD)
        if forest:
            pen.line([(6,10),(8,9),(7,11)],fill=GREEN)
    elif name.startswith("boots_"):
        fast = name.endswith("speed")
        trim = ICE if fast else GREEN
        for dx,dy in ((0,0),(4,2)):
            coords = [(3,3),(6,3),(6,8),(8,10),(8,11),(7,12),(3,12),(2,11),(3,8)]
            pen.polygon([(x+dx,y+dy) for x,y in coords],fill=LEATHER,outline=INK)
            pen.line((4+dx,4+dy,6+dx,4+dy),fill=trim)
            pen.line((4+dx,10+dy,6+dx,10+dy),fill=PARCHMENT if alt else BRASS)
        if fast:
            pen.line((1,5,2,5),fill=SKY)
            pen.point((2,7),fill=ICE)
    elif name.startswith("bracers_") or name == "gauntlets_ogre":
        ogre = name == "gauntlets_ogre"
        archer = name.endswith("archery")
        metal = BRASS if archer else STEEL
        for x,y in ((2,3),(8,4)):
            if ogre:
                pen.polygon([(x,y+3),(x+1,y),(x+4,y),(x+5,y+3),
                             (x+4,y+9),(x+1,y+9)],fill=SLATE,outline=INK)
                pen.line((x+1,y+2,x+4,y+2),fill=SILVER)
                pen.point((x+3,y+3),fill=AMBER)
            else:
                pen.polygon([(x+1,y),(x+4,y+1),(x+4,y+7),(x+2,y+9),
                             (x,y+7),(x,y+2)],fill=LEATHER if archer else SLATE,outline=INK)
                pen.line((x+1,y+2,x+3,y+2),fill=metal)
                pen.line((x+1,y+6,x+3,y+7),fill=GOLD if alt else metal)
                pen.point((x+2,y+4),fill=GREEN if archer else SKY)
    elif name == "headband_intellect":
        pen.ellipse((1,4,14,11),outline=INK,width=4)
        pen.arc((2,5,13,10),0,359,fill=BRASS,width=2)
        pen.polygon([(5,6),(7,3),(10,4),(11,7),(8,9)],fill=BLUE,outline=INK)
        pen.line((7,5,9,5),fill=SKY)
    return item


def jewelry(name,alt):
    item = Image.new("RGBA",(16,16))
    pen = ImageDraw.Draw(item)
    if name.startswith("ring"):
        gem = SKY if name.endswith("protection") else LILAC
        metal = (BRASS,GOLD) if name.endswith("protection") else (STEEL,SILVER)
        pen.ellipse((3,4,13,14),outline=INK,width=4)
        pen.ellipse((4,5,12,13),outline=metal[0],width=2)
        pen.arc((4,5,12,13),40,165,fill=metal[1])
        pen.polygon([(5,5),(7,2),(10,2),(12,5),(9,7),(7,7)],fill=gem,outline=INK)
        pen.line((7,3,9,3),fill=PALE)
    elif name in ("amulet_health","periapt_closure"):
        green = name=="periapt_closure"
        pen.line([(4,2),(3,4),(4,6),(8,8),(11,5),(12,2)],fill=INK,width=3)
        pen.line([(4,2),(4,5),(8,7),(11,5),(12,2)],fill=BRASS)
        pen.polygon([(8,6),(11,8),(12,11),(8,14),(4,12),(4,9)],fill=LEAF if green else WINE,outline=INK)
        pen.line([(6,10),(10,10)],fill=GREEN if green else RED)
        pen.line([(8,8),(8,12)],fill=PALE if green or alt else AMBER)
    elif name == "pearl_power":
        pen.ellipse((3,3,12,12),fill=SLATE,outline=INK)
        pen.ellipse((4,4,11,11),fill=SILVER)
        pen.ellipse((5,4,9,8),fill=PALE)
        pen.point((10,9),fill=SKY)
        pen.point((12,3),fill=SKY if alt else LILAC)
    else:
        pen.polygon([(2,7),(5,3),(10,3),(13,7),(11,12),(6,13),(3,11)],fill=SLATE,outline=INK)
        pen.polygon([(4,7),(6,4),(10,4),(11,8),(8,10)],fill=LEAF if alt else BLUE)
        pen.line([(5,7),(7,5),(9,6),(8,8),(7,7)],fill=GOLD)
    return item


def potion(name,alt):
    neck,shoulder,w,b = BOTTLES[name][0]
    fill,shine = BOTTLES[name][1:]
    item = Image.new("RGBA",(16,16))
    pen = ImageDraw.Draw(item)
    throat = 2 if neck>4 else 1
    slope = 7 if shoulder>3 else 8
    pen.polygon([(8-throat,4),(8+throat,4),(8+throat,6),(8+w,slope),
                 (8+w,11),(8+b,13),(8-b,13),(8-w,11),(8-w,slope),(8-throat,6)],
                fill=fill,outline=INK)
    h = 9 if alt else 8
    pen.line([(8-w+1,h),(7,h-1),(10,h),(8+w-1,h)],fill=shine)
    pen.line([(8-w+1,9),(8-w+1,11),(8-b,12)],fill=SKY if alt else SILVER)
    pen.line((7,5,7,6),fill=SILVER)
    pen.rectangle((8-throat,2,8+throat,4),fill=LEATHER,outline=INK)
    pen.line((8-throat+1,3,8+throat-1,3),fill=BRASS)
    if neck==3 or name=="potion_heroism":
        pen.point((9,11),fill=shine)
    if name=="potion_greater":
        pen.line((7,11,10,11),fill=PALE)
    if name=="alchemist_fire":
        pen.line([(7,11),(7,9),(9,7),(8,10),(10,9)],fill=GOLD)
    return item


def scroll(name,alt):
    item = Image.new("RGBA",(16,16))
    pen = ImageDraw.Draw(item)
    pen.polygon([(4,3),(11,3),(13,5),(11,6),(12,11),(13,12),
                 (11,14),(4,14),(2,12),(4,11),(3,5)],fill=PARCHMENT,outline=INK)
    pen.line([(4,4),(11,4),(12,5)],fill=PALE)
    pen.line([(3,12),(6,12),(7,13),(11,13)],fill=BRASS)
    hue,lines = RUNES[name.removeprefix("scroll_")]
    for line in lines:
        pen.line(line,fill=hue)
    if alt:
        pen.point((10,11),fill=hue)
    return item


def prop(name,alt):
    item = Image.new("RGBA",(16,16))
    pen = ImageDraw.Draw(item)
    if name in ("war_wand","wand_missiles"):
        hue = SKY if name=="war_wand" else LILAC
        pen.line((3,13,12,4),fill=INK,width=3)
        pen.line((3,12,12,3),fill=LEATHER)
        pen.line((5,11,12,4),fill=BRASS)
        pen.polygon([(10,5),(11,2),(13,2),(14,4),(12,6)],fill=hue,outline=INK)
        pen.point((12,3),fill=PALE)
        pen.point((12,7) if alt else (9,3),fill=hue)
    elif name=="arrows":
        for x,y in ((2,3),(5,5),(4,1)):
            pen.line((x,y+8,x+7,y+1),fill=BRASS)
            pen.polygon([(x+5,y+1),(x+8,y),(x+7,y+3)],fill=SKY,outline=INK)
            pen.point((x,y+8),fill=PALE)
    elif name=="caltrops":
        for x,y in ((4,5),(10,4),(7,10)):
            pen.polygon([(x-2,y+2),(x,y-2),(x+1,y),(x+3,y+1),
                         (x+1,y+1),(x,y+3)],fill=STEEL,outline=INK)
            pen.point((x,y),fill=SILVER if alt else SKY)
    else:
        pen.polygon([(2,6),(5,4),(12,4),(14,7),(13,12),(3,12)],fill=LEATHER,outline=INK)
        pen.line([(5,4),(5,2),(10,2),(10,4)],fill=INK,width=2)
        pen.line((4,5,11,5),fill=BRASS)
        pen.line((5,6,5,11),fill=PARCHMENT)
        pen.line((11,6,11,11),fill=PARCHMENT)
        pen.rectangle((7,7,9,10),fill=SLATE)
        pen.point((8,8),fill=SKY if alt else PALE)
    return item


def shield_or_bow(name,alt):
    """Draw directly at sixteen pixels so a thin limb or bevel stays visible."""
    item=Image.new("RGBA",(16,16))
    pen=ImageDraw.Draw(item)
    gleam=PALE if alt else SKY
    if name=="shield_1":
        pen.polygon([(3,4),(7,2),(9,2),(13,4),(13,9),(11,12),
                     (8,14),(5,12),(3,9)],fill=NAVY,outline=INK)
        pen.line([(4,5),(7,3),(9,3),(12,5),(12,8),(10,11),(8,13)],fill=SILVER)
        pen.line([(4,6),(4,9),(6,11),(8,13)],fill=STEEL)
        pen.line([(8,5),(10,7),(9,9),(8,10),(6,8),(7,6),(8,5)],fill=ICE)
        pen.point([(8,7),(9,8),(5,5),(10,5)],fill=gleam)
        return item
    if name=="longbow_1":
        limbs=[(5,2),(8,3),(10,5),(11,8),(10,11),(8,13),(5,14)]
        pen.line((5,2,5,14),fill=STEEL)
        pen.line((5,4,5,11),fill=SILVER)
        pen.line(limbs,fill=INK,width=2)
        pen.line(limbs,fill=BRASS)
        pen.line([(8,3),(10,5),(11,8),(10,11),(8,13)],fill=ICE)
        pen.point([(5,2),(11,8),(5,14)],fill=gleam)
    else:
        limbs=[(5,3),(7,4),(7,5),(10,6),(11,8),(10,10),(7,11),(7,12),(5,13)]
        pen.line((5,3,5,13),fill=SILVER)
        pen.line(limbs,fill=INK,width=3)
        pen.line(limbs,fill=BRASS)
        pen.line([(7,5),(10,6),(11,8),(10,10),(7,11)],fill=ICE)
        pen.point([(5,3),(11,8),(5,13)],fill=gleam)
    return item


def weapon(name,alt):
    art = read_ready(f"weapons/{name}.png")[0][0]
    rotated = art.rotate(39+(14 if alt else 0),NEAREST,expand=True)
    crop = rotated.crop(rotated.getbbox())
    crop.thumbnail((14,14),NEAREST)
    item = Image.new("RGBA",(16,16))
    item.alpha_composite(crop,((16-crop.width)//2,(16-crop.height)//2))
    return item


def design(name,alt):
    if name in ("shield_1","shortbow_1","longbow_1"):
        return shield_or_bow(name,alt)
    if name.removesuffix("_1") in ENCHANTED_WEAPONS:
        return weapon(name,alt)
    if name in BOTTLES:
        return potion(name,alt)
    if name.startswith("scroll_"):
        return scroll(name,alt)
    if name in ("war_wand","wand_missiles","arrows","caltrops","healer_kit"):
        return prop(name,alt)
    if name.startswith(("cloak_","boots_","bracers_","headband_","gauntlets_")):
        return equipment(name,alt)
    return jewelry(name,alt)


def main():
    folder=ROOT/"art_raw"/"concepts"/"items"
    folder.mkdir(exist_ok=True)
    columns=11
    board=stone((columns*26, ((len(ITEM_IDS)+columns-1)//columns)*26))
    for i,name in enumerate(ITEM_IDS):
        primary,alternate = design(name,False),design(name,True)
        primary.save(folder/f"{name}_1.png")
        alternate.save(folder/f"{name}_2.png")
        write_ready(f"items/{name}.png",[primary])
        board.alpha_composite(primary, (i%columns*26+5,i//columns*26+5))
    board.save(PREVIEW/"items_size.png")
    board.resize((board.width*4,board.height*4),NEAREST).save(PREVIEW/"items.png")


if __name__=="__main__":
    main()
