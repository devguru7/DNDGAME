"""Draw small action and spell symbols and class-specific portrait masters."""

import re
import subprocess

from PIL import Image, ImageDraw

from interface_mockups import label
from interface_controls import die, hand
from tools.sprites import HEROES, INTERFACE_ICONS, NEAREST, PREVIEW, ROOT, write_ready

INK="#14121c"
IVORY="#f0ece0"
BRASS="#b98a54"
PAPER="#e8c08a"
LEATHER="#855c38"
HIDE="#4a2c22"
COLORS={
    "acid":("#2f5d3a","#5ac878","#f0c850"),"nature":("#2f5d3a","#5ac878","#aadceb"),
    "fire":("#7a1f2b","#e8823a","#f0c850"),"gold":("#855c38","#f0c850",IVORY),
    "ice":("#2c5f8a","#50a0e6","#aadceb"),"violet":("#5a2f7a","#d278dc","#f0ece0"),
    "slate":("#3a3a4a","#8a8f9c","#c3c7cf"),"red":("#7a1f2b","#c4463e","#e8823a"),
}
ICONS=dict(zip(INTERFACE_ICONS, (
    "sword slate","shield ice","orbit slate","dash gold","retreat slate","lightning ice","star gold",
    "bag gold","book gold","chat slate","voice ice","gear slate","dice ice","hand gold",
    "skull acid","bell gold","eye red","prone slate","claw red","web nature","blind violet",
    "ghost ice","wing gold","horn violet","wing nature","clock ice","knot ice","flame fire","battery red",
)))


def glyph(shape,tone,variant=0):
    image=Image.new("RGBA",(16,16))
    d=ImageDraw.Draw(image)
    shadow,mid,light=COLORS[tone]

    def poly(points,fill=mid):
        d.polygon(points,fill=fill,outline=INK)

    def wire(points,fill=mid):
        d.line(points,fill=INK,width=3)
        d.line(points,fill=fill)

    def disk(rect,fill=mid):
        d.ellipse(rect,fill=fill,outline=INK)

    def spark(x,y,fill=light):
        d.line((x-1,y,x+1,y),fill=fill)
        d.line((x,y-1,x,y+1),fill=fill)

    if shape=="banner":
        wire([(4,2),(4,13)],light)
        poly([(5,3),(12,3),(13,6),(11,10),(9,8),(5,9)],mid)
        spark(9,6)
    elif shape=="dart":
        poly([(2,12),(5,8),(10,5),(13,2),(14,4),(13,7),(8,10),(3,13)],shadow)
        d.line([(3,11),(7,9),(12,5),(13,3)],fill=mid,width=2)
        d.line((9,7,12,4),fill=light)
    elif shape=="feather":
        poly([(2,13),(4,8),(7,4),(13,2),(14,4),(11,8),(8,10),(5,11)],mid)
        d.line([(3,13),(7,9),(12,4)],fill=light)
        d.line((7,8,6,7),fill=shadow)
    elif shape=="sigil":
        poly([(8,1),(14,6),(12,12),(8,14),(3,11),(2,5)],shadow)
        d.line([(4,6),(9,4),(12,7),(9,11),(6,10),(6,7),(9,6),(10,8)],fill=mid,width=2)
        d.point((8,8),fill=light)
    elif shape=="shard":
        poly([(2,12),(5,8),(3,5),(9,6),(12,1),(12,7),(14,10),(9,11),(7,14)],shadow)
        d.line([(4,11),(8,8),(11,3)],fill=light)
        d.line([(8,8),(10,10),(7,13)],fill=mid)
    elif shape=="chain":
        d.ellipse((2,6,9,13),fill=shadow,outline=mid,width=2)
        d.ellipse((6,2,13,9),fill=shadow,outline=mid,width=2)
        d.line((5,10,10,5),fill=light)
    elif shape=="lantern":
        poly([(6,4),(9,4),(12,7),(12,12),(9,14),(5,14),(3,12),(3,7)],shadow)
        d.arc((5,1,10,6),170,360,fill=light)
        d.rectangle((5,7,10,11),fill=mid)
        d.point((7,8),fill=light)
        d.line((5,12,10,12),fill=light)
    elif shape=="sun":
        disk((4,4,11,11),mid)
        for u,v in ((1,7),(14,8),(7,1),(8,14),(3,3),(12,3),(3,12),(12,12)):
            d.point((u,v),fill=light)
        spark(8,7)
    elif shape=="ward":
        poly([(2,12),(2,6),(5,2),(10,2),(13,6),(13,12),(11,13),(4,13)],shadow)
        d.line([(4,11),(4,6),(6,4),(9,4),(11,6),(11,11)],fill=light,width=2)
        d.line((6,9,9,9),fill=mid)
    elif shape=="eclipse":
        d.ellipse((2,2,13,13),fill=INK,outline=mid)
        d.arc((2,2,13,13),195,302,fill=light,width=2)
        d.point((11,3),fill=light)
    elif shape=="swords":
        wire([(3,2),(11,10),(13,13)],mid)
        wire([(13,2),(5,10),(2,13)],light)
        d.line((3,9,7,13),fill=mid)
        d.line((9,13,13,9),fill=light)
    elif shape=="mirrors":
        for x,y in ((2,5),(7,2)):
            poly([(x,y+2),(x+3,y),(x+6,y+2),(x+5,y+8),(x+1,y+9)],shadow)
            d.line((x+1,y+4,x+4,y+2),fill=mid,width=2)
            d.point((x+3,y+3),fill=light)
    elif shape=="foot":
        poly([(6,13),(4,10),(4,7),(6,5),(9,6),(10,9),(9,13)],shadow)
        d.ellipse((6,1,8,4),fill=light)
        d.point((10,3),fill=mid)
        d.point((12,5),fill=mid)
        d.line((7,7,8,10,7,12),fill=mid,width=2)
    elif shape=="mask":
        poly([(2,3),(6,5),(9,5),(13,3),(14,6),(12,11),(8,14),(4,11),(2,8)],mid)
        d.line((3,6,6,7),fill=INK,width=2)
        d.line((9,7,12,6),fill=INK,width=2)
        d.arc((5,8,11,12),15,168,fill=light)
    elif shape=="lock":
        d.arc((4,2,11,10),180,360,fill=light,width=2)
        poly([(3,7),(12,7),(12,13),(3,13)],mid)
        d.line((7,9,7,11),fill=INK)
        d.point((7,9),fill=light)
    elif shape=="spirits":
        for x,y in ((3,7),(8,3),(12,8)):
            d.polygon([(x,y),(x+2,y+3),(x+1,y+6),(x-1,y+4),(x-2,y+2)],fill=mid)
            d.point((x,y+2),fill=light)
    elif shape=="hammer":
        poly([(3,4),(8,1),(12,2),(14,6),(10,9),(8,8),(5,14),(3,13),(6,7)],mid)
        d.line((3,4,8,2,12,3),fill=light)
        d.line((5,11,8,7),fill=shadow)
    elif shape=="fireball":
        poly([(1,4),(5,4),(3,2),(9,3),(13,5),(14,8),(12,12),(9,14),
              (5,12),(4,9),(1,8),(5,7)],shadow)
        disk((5,5,13,13),mid)
        d.ellipse((7,6,12,11),fill=light)
        d.line((4,6,7,6),fill=mid)
    elif shape=="ray":
        for i in range(3):
            y=3+3*i
            wire([(2,y+2),(5,y+2),(8,y),(13,y)],mid)
            d.line((9,y,13,y),fill=light)
    elif shape=="palms":
        for x in (2,9):
            poly([(x,7),(x+1,5),(x+3,6),(x+4,9),(x+3,12),(x+1,13),(x,11)],mid)
            d.line((x+1,9,x+2,7),fill=light)
        d.line([(5,6),(7,3),(10,5),(8,6)],fill=light)
        d.point((8,2),fill=light)
    elif shape=="stitch":
        poly([(3,3),(13,4),(12,12),(2,11)],mid)
        d.line([(5,5),(8,7),(6,8),(8,10)],fill=shadow,width=2)
        d.line((4,7,10,6),fill=light)
        d.line((5,9,10,8),fill=light)
    elif shape=="words":
        poly([(2,5),(4,3),(11,3),(13,6),(12,9),(8,10),(4,13),(5,10),(2,8)],shadow)
        d.line((4,5,6,5,6,8,4,8),fill=light)
        spark(10,6)
        d.point((13,11),fill=mid)
    elif shape in ("sword","lightning","dash","retreat"):
        if shape=="sword":
            poly([(13,1),(14,4),(7,11),(9,12),(7,13),(5,11),(3,14),(1,13),(4,10),(2,8),(4,7),(5,9),(11,2)])
            d.line((6,9,12,3),fill=light)
            d.point((3,12),fill=PAPER)
        elif shape=="lightning":
            poly([(12,1),(5,3),(2,9),(7,8),(4,14),(13,7),(9,7)])
            d.line([(11,2),(5,5),(7,6)],fill=light)
            d.point((11,10),fill=light)
        else:
            poly([(13,8),(8,2),(6,3),(7,6),(2,6),(1,9),(7,9),(6,11),(8,13)])
            d.line((3,7,8,7,9,5),fill=light)
            if shape=="retreat":
                image=image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    elif shape in ("shield","bag","book","battery"):
        if shape=="shield":
            poly([(2,3),(8,1),(13,3),(13,8),(11,12),(8,14),(4,12),(2,8)],shadow)
            d.polygon([(8,3),(11,4),(11,8),(8,12),(5,10),(4,5)],fill=mid)
            d.line([(4,7),(4,4),(8,2)],fill=light)
            d.line((8,4,8,10),fill=light)
        elif shape=="book":
            poly([(1,4),(5,2),(8,4),(11,2),(14,4),(14,12),(10,11),(8,13),(5,11),(1,12)])
            d.polygon([(2,5),(5,4),(7,6),(7,10),(4,9),(2,10)],fill=light)
            d.line([(9,5),(11,4),(13,5)],fill=light)
            d.line((8,5,8,11),fill=HIDE)
        elif shape=="bag":
            poly([(5,2),(10,2),(10,5),(13,7),(13,13),(3,14),(2,10),(4,6),(6,5)],shadow)
            d.line([(5,7),(7,6),(12,8)],fill=mid,width=2)
            d.arc((6,3,9,7),180,360,fill=light)
            d.rectangle((7,8,9,10),fill=light)
        else:
            poly([(6,2),(9,2),(9,4),(11,4),(11,13),(4,13),(4,4),(6,4)],shadow)
            d.line((5,11,10,11),fill=light,width=2)
    elif shape in ("fire","flame","acid","cloud","ghost","skull"):
        if shape=="flame":
            poly([(7,1),(11,4),(11,7),(13,6),(14,9),(12,13),(8,14),(4,13),(2,9),(5,5),(5,8)],shadow)
            d.polygon([(7,4),(10,7),(9,9),(12,8),(12,11),(9,13),(5,12),(4,9)],fill=mid)
            d.polygon([(7,12),(6,10),(8,7),(9,10),(10,11),(9,12)],fill=light)
        elif shape=="acid":
            poly([(8,1),(12,5),(13,9),(11,13),(6,14),(3,11),(3,8)],shadow)
            d.polygon([(8,4),(11,7),(11,10),(8,12),(5,11),(5,8)],fill=mid)
            d.line((7,7,6,9,7,10),fill=light)
            d.point((13,4),fill=mid)
        elif shape=="cloud":
            poly([(1,8),(4,6),(4,4),(7,3),(9,5),(12,4),(14,7),(14,11),(11,12),(3,12)],shadow)
            d.line([(2,9),(5,7),(5,5),(7,4),(9,6),(12,5),(13,7)],fill=mid,width=2)
            d.line((5,10,10,10), fill=light)
        elif shape=="ghost":
            poly([(8,2),(12,4),(13,8),(12,13),(10,11),(7,14),(6,12),(3,13),(3,7),(5,3)])
            d.line((5,6,7,4,10,4),fill=light)
            d.point((6,8),fill=INK)
            d.point((9,8),fill=INK)
        else:
            poly([(5,2),(10,2),(13,5),(13,9),(11,11),(11,13),(5,13),(5,11),(2,9),(2,5)],mid)
            d.line((5,4,10,4),fill=light)
            d.rectangle((4,6,6,8),fill=INK)
            d.rectangle((9,6,11,8),fill=INK)
            d.line((6,11,10,11),fill=INK)
            d.point((8,9),fill=shadow)
    elif shape in ("orb","star","crystal","moon","clock","orbit","gear","eye","blind"):
        if shape=="star":
            poly([(8,1),(10,5),(14,7),(10,9),(8,14),(6,10),(1,8),(6,6)],mid)
            spark(8,8)
            d.point((12,3),fill=light)
        elif shape=="crystal":
            poly([(8,1),(13,6),(12,11),(8,14),(3,11),(3,6)],mid)
            d.polygon([(8,3),(6,8),(8,12),(10,8)],fill=light)
            d.line((4,7,6,9,8,12,11,9),fill=shadow)
        elif shape in ("eye","blind"):
            poly([(1,8),(5,4),(10,4),(14,7),(11,11),(5,12)],mid)
            disk((5,5,10,11),light)
            d.rectangle((7,6,8,10),fill=INK)
            if shape=="blind":
                wire([(3,12),(12,3)],light)
        elif shape=="moon":
            d.ellipse((3,2,12,13),fill=mid,outline=INK)
            d.ellipse((7,1,14,10),fill=(0,0,0,0))
            d.arc((4,3,11,12),140,252,fill=light)
            spark(12,5)
        else:
            disk((2,2,13,13),shadow)
            d.arc((3,3,12,12),173,310,fill=light,width=1)
            if shape=="clock":
                d.line([(8,5),(8,8),(10,10)],fill=light)
                d.point((8,12),fill=mid)
            elif shape=="gear":
                for x,y in ((7,2),(7,12),(2,7),(12,7),(3,3),(11,11),(3,11),(11,3)):
                    d.rectangle((x,y,x+1,y+1),fill=mid)
                disk((5,5,10,10),INK)
            elif shape=="orbit":
                wire([(10,7),(10,5),(7,4),(5,6),(5,9),(7,11),(10,10),(13,7)],light)
            else:
                d.polygon([(8,3),(11,6),(10,10),(7,12),(4,9),(5,5)],fill=mid)
                spark(7,6)
    elif shape in ("branch","web","knot","wind","wave","wing","claw","horn"):
        paths={
            "branch": [[(2,13),(7,9),(7,3),(9,1)],[(7,9),(11,9),(13,5)],[(7,7),(3,4)]],
            "web": [[(1,8),(4,3),(11,3),(14,8),(11,12),(4,12),(1,8)],[(4,3),(11,12)],[(4,12),(11,3)],[(1,8),(14,8)]],
            "knot": [[(5,7),(3,5),(4,2),(7,2),(10,5),(9,7),(7,9),(9,12),(12,12),(13,9),(11,7),(8,7),(5,11),(3,10),(2,8),(5,7)]],
            "wind": [[(2,5),(9,5),(11,3),(13,4),(12,6),(9,7),(5,7)],[(2,10),(11,10),(13,12),(12,13),(10,12)]],
            "wave": [[(2,4),(4,4),(6,7),(4,11),(2,11)],[(7,2),(10,4),(11,7),(10,10),(7,13)],[(12,3),(14,7),(12,12)]],
            "wing": [[(2,13),(5,9),(4,6),(8,3),(13,1),(13,5),(10,10),(5,11)],[(7,8),(11,6)],[(8,5),(11,4)]],
            "claw": [[(3,12),(3,8),(6,4),(6,2)],[(7,13),(7,9),(10,5),(10,3)],[(11,12),(13,8),(13,6)]],
            "horn": [[(2,2),(4,6),(7,7),(8,12),(9,7),(12,6),(13,2)],[(5,10),(8,13),(11,10)]],
        }
        for i,points in enumerate(paths[shape]):
            wire(points,light if i==0 else mid)
    elif shape in ("prone","chat","voice","hand","dice"):
        if shape=="prone":
            disk((2,6,6,10),light)
            wire([(7,8),(10,9),(13,11)],mid)
            wire([(2,13),(13,13)],shadow)
        elif shape=="chat":
            poly([(2,3),(12,3),(14,5),(14,9),(11,11),(7,11),(4,13),(4,10),(2,9)])
            for x in (5,8,11):
                d.point((x,7),fill=IVORY)
        elif shape=="voice":
            d.rounded_rectangle((5,2,10,9),radius=2,fill=mid,outline=INK)
            d.point((7,3),fill=light)
            d.arc((3,5,12,11),0,180,fill=light)
            d.line((8,10,8,13),fill=light)
            d.line((5,13,11,13),fill=light)
        elif shape=="hand":
            hand(d,3,2,PAPER)
        else:
            die(d,3,2,light)
    elif shape in ("heart","paw","berries","steed","dragon","bell"):
        if shape=="heart":
            poly([(1,6),(3,3),(6,3),(8,5),(10,3),(12,3),(14,6),(12,10),(8,14),(3,10)],mid)
            spark(8,8)
            d.point((4,5),fill=light)
        elif shape in ("paw","berries"):
            disk((4,7,11,13),mid)
            for x,y in ((2,5),(5,3),(9,3),(12,5)):
                disk((x-1 if x>2 else x,y,x+2,y+3),light if shape=="paw" else mid)
            if shape=="berries":
                wire([(5,5),(7,2),(10,2)],light)
                d.point((6,9),fill=light)
        elif shape in ("steed","dragon"):
            poly([(3,13),(4,8),(7,5),(7,2),(10,4),(12,2),(12,6),(14,8),(13,11),(9,11),(7,13)],mid)
            d.line([(4,11),(6,8),(9,5)],fill=light)
            d.point((10,7),fill=INK)
            if shape=="dragon":
                d.line((12,11,14,13),fill=light)
        else:
            poly([(7,2),(9,2),(11,5),(11,8),(13,11),(11,12),(5,12),(3,11),(5,8),(5,5)])
            d.line([(6,8),(7,4),(9,3)],fill=light)
            d.point((8,13),fill=light)
    if variant and shape not in ("voice","prone","hand","dice"):
        if variant%3==1:
            for x,y in ((2,2),(13,12)):
                if not image.getpixel((x,y))[3]:
                    d.point((x,y),fill=light if x==2 else mid)
        elif variant%3==2:
            for x,y in ((13,3),(2,12)):
                if not image.getpixel((x,y))[3]:
                    d.point((x,y),fill=mid)
        if variant%2 and shape in ("star","eye","orb","knot","shield"):
            image=image.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    d=ImageDraw.Draw(image)
    d.rectangle((0,0,15,15),outline=(0,0,0,0))
    return image


CLASS={
    "fighter":("#7a1f2b","#c4463e","helm"),"wizard":("#16324f","#2c5f8a","wizard"),
    "rogue":("#5a2f7a","#d278dc","hood"),"priest":(PAPER,IVORY,"priest"),
    "barbarian":("#7a1f2b","#e8823a","mane"),"bard":(LEATHER,BRASS,"bard"),
    "druid":("#2f5d3a","#5ac878","antler"),"monk":(LEATHER,"#f0c850","monk"),
    "paladin":("#2c5f8a","#aadceb","crest"),"ranger":("#2f5d3a","#5ac878","ranger"),
    "sorcerer":("#5a2f7a","#d278dc","sorcerer"),"warlock":("#3a3a4a","#d278dc","mask"),
}


def portrait(name):
    dark,light,kind=CLASS[name]
    im=Image.new("RGBA",(32,32))
    d=ImageDraw.Draw(im)

    def poly(points,fill):
        d.polygon(points,fill=fill,outline=INK)

    poly([(1,30),(3,25),(8,22),(11,20),(21,20),(26,23),(29,26),(30,30)],dark)
    d.line([(3,28),(8,25),(12,25)],fill=light,width=2)
    poly([(9,8),(12,5),(19,5),(23,8),(24,13),(26,17),(24,19),
          (24,23),(20,26),(14,24),(10,20),(8,16)],LEATHER)
    poly([(12,9),(17,6),(21,7),(23,10),(23,14),(25,17),(22,17),
          (22,21),(19,23),(15,22),(14,19),(11,18)],PAPER)
    d.line([(19,8),(21,10),(21,13),(24,16)],fill="#f4d7b0")
    d.line((18,13,22,13),fill=INK)
    d.point((21,14),fill=IVORY)
    d.line((20,20,23,20),fill=HIDE)
    if kind in ("helm","crest"):
        silver="#aadceb" if kind=="crest" else "#c3c7cf"
        if kind=="crest":
            poly([(5,12),(4,7),(6,3),(11,1),(22,1),(24,5),(20,7),(12,7),(7,12)],dark)
            d.line([(5,9),(6,5),(9,3),(20,2),(22,3)],fill=light)
            d.line([(7,7),(11,4),(17,4)],fill="#50a0e6")
        poly([(8,20),(6,12),(7,8),(11,5),(18,5),(22,7),(25,11),(24,15),
              (21,16),(22,23),(17,25),(13,23),(13,18)],"#5b6070")
        d.polygon([(8,11),(11,7),(17,6),(21,7),(23,10),(18,9),(13,12),(12,16),(9,15)],fill="#8a8f9c")
        d.line([(8,10),(11,7),(16,6)],fill=silver)
        if kind=="crest":
            d.polygon([(14,15),(18,11),(25,11),(24,18),(21,23),(18,24),(17,19)],fill="#c3c7cf")
            d.line([(15,14),(19,13),(23,13),(21,17),(21,21)],fill=INK,width=2)
            d.line([(18,15),(17,17),(18,21),(19,22)],fill=silver)
        else:
            d.line([(15,15),(18,12),(23,12),(23,14),(17,15)],fill=INK,width=2)
            d.point((21,13),fill=silver)
            d.line([(15,18),(16,22),(19,23),(20,21)],fill=silver)
    elif kind=="wizard":
        poly([(11,13),(11,10),(15,2),(21,6),(20,10),(26,11),(29,14),(21,16),(6,14),(4,12)],dark)
        d.polygon([(13,10),(15,4),(17,4),(20,8),(17,8),(17,11)],fill=light)
        d.line([(6,12),(12,11),(21,12),(26,13)],fill="#50a0e6")
        poly([(11,16),(14,18),(19,16),(24,17),(25,21),(21,26),(16,29),(11,24)],"#8a8f9c")
        d.line([(13,19),(17,21),(20,19),(23,18)],fill="#c3c7cf")
        d.line([(14,22),(16,25),(17,27),(20,23)],fill=IVORY)
        d.point((21,16),fill=INK)
    elif kind in ("hood","ranger","priest","mask"):
        poly([(9,24),(5,17),(5,11),(9,6),(14,3),(20,4),(24,8),(26,13),
              (22,12),(17,11),(14,15),(14,20),(16,26),(11,27)],dark)
        d.line([(7,16),(7,11),(10,7),(15,4),(20,5),(23,8)],fill=light)
        if kind=="hood":
            poly([(14,17),(18,16),(25,17),(24,23),(20,25),(16,22)],"#3a3a4a")
            d.line((17,18,23,18),fill=light)
        elif kind=="ranger":
            d.line([(4,26),(4,17),(7,13)],fill=BRASS,width=2)
            d.line((3,18,7,14),fill=IVORY)
        elif kind=="priest":
            d.line([(14,24),(19,26),(23,24),(25,22)],fill=BRASS)
            d.line((19,25,19,29),fill="#f0c850")
            d.line((17,27,21,27),fill="#f0c850")
        else:
            poly([(16,10),(23,10),(25,13),(25,20),(22,24),(18,22),(15,16)],"#8a8f9c")
            d.line([(23,12),(20,11),(17,13),(17,16)],fill="#c3c7cf")
            d.line((20,15,23,14),fill=INK,width=2)
            d.point((22,14),fill=light)
            poly([(5,25),(6,17),(12,23),(15,28),(10,30)],dark)
    elif kind=="antler":
        for ox in (0,13):
            d.line([(8+ox,10),(5+ox,6),(6+ox,2)],fill=HIDE,width=3)
            d.line([(8+ox,10),(5+ox,6),(6+ox,2)],fill=BRASS)
            d.line([(5+ox,7),(3+ox,5),(3+ox,3)],fill=PAPER)
        poly([(6,13),(9,7),(15,5),(21,7),(24,11),(19,12),(16,10),(12,15),(10,22),(6,26)],dark)
        for x,y in ((8,12),(12,8),(19,8),(8,18),(7,24),(10,26),(24,27)):
            d.line((x,y,x+2,y-1),fill=light)
    elif kind=="bard":
        poly([(5,12),(8,9),(10,5),(17,4),(22,7),(23,10),(27,11),(28,13),(19,15),(7,14)],dark)
        d.line([(7,12),(12,11),(22,12),(26,12)],fill=light)
        d.line([(19,9),(22,5),(27,2),(29,2)],fill=IVORY,width=2)
        d.line((23,6,27,4),fill=PAPER)
        d.line([(10,15),(10,20),(13,23),(18,23)],fill=HIDE,width=2)
        d.line((20,21,22,22),fill=HIDE)
    else:
        hair={"mane":HIDE,"monk":"#3a3a4a","sorcerer":"#5a2f7a"}[kind]
        poly([(8,19),(7,10),(9,7),(9,5),(13,4),(16,2),(19,4),(22,3),
              (24,7),(24,10),(21,11),(18,9),(15,12),(13,16),(13,21),(10,24),(7,23)],hair)
        d.line([(9,12),(12,7),(15,6),(17,4),(20,6),(22,5)],fill=light,width=2)
        if kind=="monk":
            d.line([(8,12),(14,10),(21,10),(24,11)],fill=light,width=2)
            d.point((22,11),fill=IVORY)
        elif kind=="sorcerer":
            d.line([(8,15),(8,18),(6,20),(7,24)],fill=light,width=2)
            d.point((21,14),fill=IVORY)
            d.point((22,13),fill=light)
        else:
            poly([(13,19),(17,19),(19,18),(23,19),(22,24),(18,27),(14,25)],hair)
            d.line([(15,21),(18,22),(21,21)],fill=light)
    return im


def main():
    entries={}
    for name,row in ICONS.items():
        entries[f"icons/{name}"]=glyph(*row.split())
    for name in HEROES:
        entries[f"portraits/{name}"]=portrait(name)
    table=ROOT/"art_raw/specs/spell_icons.txt"
    spell_rows=[row.split() for row in table.read_text().splitlines() if row and not row.startswith("#")]
    for shape,tone,*ids in spell_rows:
        for index,name in enumerate(ids):
            entries[f"spells/{name}"]=glyph(shape,tone,index)
    raw=subprocess.check_output(["git","show",
        "3ba012c8290fe68b22804a57dfff575bda671ba8:game/core/grimoire.gd"],cwd=ROOT,text=True)
    expected=set(re.findall(r'^\s*"([a-z_]+)": \{"name"',raw.split("const ROOM")[0],flags=re.M))
    assert expected <= {name.split("/")[1] for name in entries if name.startswith("spells/")}
    for path,im in entries.items():
        write_ready(f"interface/{path}.png",[im])
    for group,cols,cell in (("icons",8,(112,52)),("portraits",6,(148,96)),("spells",9,(122,51))):
        listing=[(path.split("/")[1],im) for path,im in entries.items() if path.startswith(group)]
        w,h=cell
        board=Image.new("RGBA",(cols*w,42+(len(listing)+cols-1)//cols*h),"#26242e")
        d=ImageDraw.Draw(board)
        headings={"portraits":"Портреты классов", "icons":"Действия и состояния",
                  "spells":"Заклинания · значки 16×16"}
        label(d,(14,19),headings[group],16,IVORY,"title")
        for i,(name,im) in enumerate(listing):
            x,y=(i%cols)*w,(i//cols)*h+36
            d.rectangle((x+w//2-im.width-2,y,x+w//2+im.width+1,y+2*im.height+3), fill=INK)
            board.alpha_composite(im.resize((im.width*2,im.height*2),NEAREST),
                                  (x+w//2-im.width,y+2))
            label(d,(x+w//2,y+h-8),name,8,IVORY,anchor="mm")
        board.save(PREVIEW/f"i2_{group}.png")


if __name__=="__main__":
    main()
