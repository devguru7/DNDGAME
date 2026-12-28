"""Render the four I1 screen mockups without changing the game UI."""

from functools import lru_cache
from io import BytesIO
from pathlib import Path
import subprocess
import sys

from PIL import Image, ImageDraw, ImageEnhance, ImageFont, ImageOps

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, ROOT, read_ready

SIZE = (683,384)
SCREEN = (1366,768)
YARD = "3ba012c8290fe68b22804a57dfff575bda671ba8:docs/2d/shots/yard.png"
INK, COAL, SLATE = "#14121c", "#26242e", "#3a3a4a"
HIDE, LEATHER, BRASS = "#4a2c22", "#855c38", "#b98a54"
PAPER, IVORY, DIM = "#e8c08a", "#f0ece0", "#c3c7cf"
STEEL, SILVER = "#5b6070", "#8a8f9c"
NAVY, BLUE, ICE = "#16324f", "#2c5f8a", "#aadceb"
PINE, GREEN = "#2f5d3a", "#5ac878"
RED, WINE, AMBER = "#c4463e", "#7a1f2b", "#e8823a"
FONT = "/usr/share/fonts/truetype"


@lru_cache(maxsize=None)
def font(size,kind):
    names = {"serif":"noto/NotoSerif-Regular.ttf", "title":"noto/NotoSerif-Bold.ttf",
             "body":"dejavu/DejaVuSans.ttf", "bold":"dejavu/DejaVuSans-Bold.ttf"}
    return ImageFont.truetype(f"{FONT}/{names[kind]}",size)


def label(draw,point,words,size=9,fill=IVORY,kind="body",anchor="lm"):
    draw.text(point,words,font=font(size,kind),fill=fill,anchor=anchor)


def plate(draw,box,rim=BRASS,fill=COAL,edge=HIDE,depth=4):
    x,y,w,h=box
    a,b=x+w-1,y+h-1
    draw.polygon([(x,y+depth),(x+depth,y),(a-depth,y),(a,y+depth),(a,b-depth),
                  (a-depth,b),(x+depth,b),(x,b-depth)],fill=INK)
    draw.rectangle((x+2,y+depth,a-2,b-depth),fill=edge)
    draw.rectangle((x+depth,y+2,a-depth,b-2),fill=edge)
    draw.rectangle((x+depth+1,y+depth+1,a-depth-1,b-depth-1),fill=fill)
    draw.line((x+depth,y+2,a-depth,y+2),fill=rim)
    draw.line((x+2,y+depth,x+2,b-depth),fill=rim)
    draw.line((x+depth,b-2,a-depth,b-2),fill=HIDE if edge!=HIDE else LEATHER)
    if depth>=4:
        for u,v in ((x+4,y+4),(a-4,y+4),(x+4,b-4),(a-4,b-4)):
            draw.point((u,v),fill=rim)


@lru_cache(maxsize=None)
def sprite(path):
    art=read_ready(path)[0][0]
    return art.crop(art.getbbox())


def stamp(canvas,path,x,y,w,h):
    art=sprite(path)
    ratio=min(w/art.width,h/art.height)
    fit=art.resize((max(1,round(art.width*ratio)),max(1,round(art.height*ratio))),NEAREST)
    canvas.alpha_composite(fit,(x+(w-fit.width)//2,y+(h-fit.height)//2))


@lru_cache(maxsize=None)
def symbol(name):
    files={"blade":"weapons/longsword.png","shield":"items/shield_1.png",
           "potion":"items/potion_healing.png"}
    if name in files:
        art=sprite(files[name]).copy()
        if name=="blade":
            art=art.rotate(43,NEAREST,expand=True)
            art=art.crop(art.getbbox())
        art.thumbnail((15,15),NEAREST)
        tile=Image.new("RGBA",(16,16))
        tile.alpha_composite(art,((16-art.width)//2,(16-art.height)//2))
        return tile
    im=Image.new("RGBA",(16,16))
    p=ImageDraw.Draw(im)
    if name=="flame":
        p.polygon([(7,1),(11,6),(11,4),(14,9),(12,14),(7,15),(3,12),(3,7),(6,9)],
                  fill=WINE,outline=INK)
        p.polygon([(7,4),(12,9),(11,12),(8,14),(5,11),(7,9)],fill=AMBER)
        p.line([(8,14),(7,11),(9,9),(10,12)],fill=PAPER,width=2)
    elif name in ("run","mist","withdraw","react"):
        if name=="run":
            p.arc((2,2,13,13),20,290,fill=IVORY,width=2)
            p.polygon([(10,2),(14,3),(12,6)],fill=PAPER)
            p.line([(7,6),(9,8),(8,10)],fill=SILVER,width=2)
        elif name=="mist":
            p.line([(1,6),(4,4),(10,4),(11,5),(7,6),(3,6)],fill=ICE,width=2)
            p.line([(5,9),(12,8),(14,9),(11,11),(6,11)],fill=BLUE,width=2)
            p.point([(2,10),(9,2),(13,12)],fill=IVORY)
        elif name=="withdraw":
            p.line([(13,4),(7,4),(7,8),(3,8)],fill=SILVER,width=2)
            p.polygon([(2,8),(6,4),(6,12)],fill=IVORY)
        else:
            p.polygon([(8,1),(13,3),(9,7),(13,7),(6,14),(7,9),(3,9)],fill=ICE,outline=INK)
            p.line([(8,3),(7,7),(9,7)],fill=IVORY)
    elif name=="hand":
        p.polygon([(4,14),(3,10),(1,7),(3,6),(6,8),(6,2),(8,2),(9,5),(10,3),
                   (12,5),(13,5),(14,9),(11,14)],fill=BRASS,outline=INK)
        p.line([(6,11),(7,8),(7,4)],fill=PAPER)
    elif name=="book":
        p.polygon([(1,4),(4,2),(8,4),(12,2),(15,4),(15,13),(12,12),(8,14),(4,12),(1,13)],
                  fill=LEATHER,outline=INK)
        p.polygon([(3,4),(5,4),(7,5),(7,12),(4,11),(3,11)],fill=PAPER)
        p.polygon([(9,5),(12,4),(13,4),(13,11),(11,11),(9,12)],fill=IVORY)
        p.line((8,5,8,12),fill=HIDE)
    elif name=="bag":
        p.polygon([(3,5),(5,3),(11,3),(13,5),(14,12),(12,14),(4,14),(2,12)],fill=LEATHER,outline=INK)
        p.rectangle((4,5,11,8),fill=BRASS)
        p.rectangle((7,7,9,10),fill=HIDE)
        p.point((8,8),fill=PAPER)
    elif name=="chat":
        p.polygon([(2,3),(13,3),(14,5),(14,10),(10,10),(6,14),(6,10),(2,10)],
                  fill=IVORY,outline=INK)
        p.point([(5,7),(8,7),(11,7)],fill=HIDE)
    else:
        p.polygon([(7,2),(9,2),(10,4),(10,8),(8,10),(6,8),(6,4)],fill=ICE,outline=INK)
        p.line([(4,7),(4,10),(7,12),(9,12),(12,10),(12,7)],fill=STEEL)
        p.line((8,11,8,14),fill=IVORY)
        p.line((6,14,10,14),fill=IVORY)
    return im


def tile(canvas,draw,xy,icon,key="",selected=False,trim=STEEL):
    x,y=xy
    plate(draw,(x,y,28,30),trim,NAVY if selected else COAL,
          LEATHER if selected else SLATE,3)
    canvas.alpha_composite(symbol(icon),(x+6,y+3))
    if key:
        extent=round(draw.textlength(key,font=font(7,"bold")))
        left=x+(28-extent)//2
        draw.rectangle((left-2,y+19,left+extent+2,y+27),fill=INK)
        label(draw,(left,y+23),key,7,IVORY,"bold")


def portrait(canvas,draw,x,y):
    plate(draw,(x,y,45,45),STEEL,NAVY,SLATE,3)
    img=read_ready("heroes/wizard.png")[0][0].crop((8,2,24,19))
    canvas.alpha_composite(img.resize((34,36),NEAREST),(x+5,y+4))


def hero_card(canvas,draw,side=False):
    x,y,w=(13,307,207) if side else (12,311,188)
    plate(draw,(x,y,w,62),BRASS,COAL,HIDE)
    portrait(canvas,draw,x+7,y+8)
    start=x+62
    label(draw,(start,y+13),"Ася",12,IVORY,"title")
    label(draw,(x+w-11,y+14),"Волшебник",8,DIM,anchor="rm")
    label(draw,(start,y+29),"28 / 36",9,IVORY,"bold")
    bar_x=start+43
    bar_right=x+w-11
    draw.rectangle((bar_x,y+25,bar_right,y+32),fill=INK)
    draw.line((bar_x+1,y+25,bar_right-1,y+25),fill=STEEL)
    fill=bar_x+int((bar_right-bar_x)*.77)
    draw.rectangle((bar_x+2,y+27,fill,y+30),fill=WINE)
    draw.line((bar_x+2,y+27,fill,y+27),fill=RED)
    for shift,word,total,used in ((0,"I",4,1),(42,"II",3,1),(80,"III",2,0)):
        at=start+shift
        label(draw,(at,y+47),word,7,PAPER,"bold")
        at+=14
        for i in range(total):
            left=at+6*i
            draw.rectangle((left,y+44,left+4,y+49),fill=INK,outline=BRASS if i<total-used else STEEL)
            if i<total-used:
                draw.point((left+2,y+46),fill=PAPER)


ACTIONS = ("Действие",BRASS,(("blade","ЛКМ"),("hand","E"),("flame","7")))
BONUS = ("Бонус",GREEN,(("mist","Q"),("potion","5")))
REACTION = ("Реакция",SILVER,(("react","R"),))
MOVE = ("Движение",SILVER,(("run","Проб."),("withdraw","X")))
UTILITY = (("bag","I"),("book","K"),("chat","T"),("voice","Ctrl"))


def action_group(canvas,draw,x,y,data,standalone=False):
    name,tone,icons=data
    width=max(89 if standalone else 0,len(icons)*31+5)
    if standalone:
        plate(draw,(x-4,y-4,width+7,57),tone,COAL,HIDE,4)
    label(draw,(x,y+5),name,8,IVORY,"bold")
    draw.line((x,y+13,x+width-5,y+13),fill=tone)
    for i,(icon,key) in enumerate(icons):
        tile(canvas,draw,(x+31*i,y+18),icon,key,
             selected=icon=="flame",trim=BRASS if icon=="flame" else STEEL)


def combat(side):
    canvas=Image.new("RGBA",SIZE)
    d=ImageDraw.Draw(canvas)
    plate(d,(12,11,132,23),STEEL,COAL,SLATE,3)
    label(d,(23,22),"Тренировочный двор",9,IVORY,"bold")
    plate(d,(573,11,98,23),BRASS,COAL,HIDE,3)
    d.polygon([(584,22),(587,19),(590,22),(587,25)],fill=BRASS)
    label(d,(597,22),"Ход Аси",9,IVORY,"bold")
    hero_card(canvas,d,side)
    if side:
        for y,data in ((86,ACTIONS),(148,BONUS),(210,REACTION),(272,MOVE)):
            action_group(canvas,d,568,y,data,True)
        plate(d,(542,331,129,38),STEEL,COAL,SLATE,3)
        for i,(icon,key) in enumerate(UTILITY):
            tile(canvas,d,(547+30*i,335),icon,key)
    else:
        plate(d,(210,315,298,58),BRASS,COAL,HIDE)
        for x,data in ((219,ACTIONS),(321,BONUS),(391,REACTION),(432,MOVE)):
            action_group(canvas,d,x,320,data)
        plate(d,(542,330,129,43),STEEL,COAL,SLATE,3)
        for i,(icon,key) in enumerate(UTILITY):
            tile(canvas,d,(547+30*i,337),icon,key)
    assert canvas.crop((224,46,529,300)).getbbox() is None
    return canvas


def field(draw,x,y,w,value,paper=False,choose=False):
    draw.rectangle((x,y,x+w-1,y+19),fill=PAPER if paper else INK,outline=LEATHER if paper else STEEL)
    draw.line((x+1,y+18,x+w-2,y+18),fill=BRASS if paper else HIDE)
    label(draw,(x+6,y+10),value,9,HIDE if paper else IVORY)
    if choose:
        edge=x+w-9
        draw.polygon([(edge-3,y+8),(edge+3,y+8),(edge,y+11)],fill=LEATHER if paper else SILVER)


def button(draw,x,y,w,words,kind="quiet"):
    fills={"primary":(BRASS,HIDE,LEATHER),"quiet":(STEEL,COAL,SLATE),"paper":(LEATHER,PAPER,BRASS)}
    rim,bg,edge=fills[kind]
    plate(draw,(x,y,w,24),rim,bg,edge,3)
    label(draw,(x+w//2,y+12),words,9,HIDE if kind=="paper" else IVORY,"bold","mm")


def bell(d,x,y):
    d.polygon([(x+4,y),(x+9,y),(x+12,y+4),(x+12,y+11),(x+15,y+14),
               (x+15,y+16),(x,y+16),(x,y+14),(x+3,y+11),(x+3,y+4)],fill=LEATHER,outline=INK)
    d.line([(x+4,y+10),(x+4,y+5),(x+7,y+2)],fill=BRASS,width=2)
    d.line((x+2,y+14,x+13,y+14),fill=PAPER)
    d.rectangle((x+6,y+17,x+9,y+18),fill=BRASS)


def title(d,x,y):
    bell(d,x,y+5)
    label(d,(x+24,y+12),"Третий звон",26,IVORY,"title")


def menu_left():
    canvas=Image.new("RGBA",SIZE)
    d=ImageDraw.Draw(canvas)
    plate(d,(22,28,284,327),BRASS,COAL,HIDE,5)
    title(d,42,51)
    d.line((43,86,283,86),fill=LEATHER)
    label(d,(43,105),"Имя",8,DIM,"bold")
    label(d,(163,105),"Класс",8,DIM,"bold")
    field(d,43,115,110,"Ася")
    field(d,163,115,120,"Волшебник",choose=True)
    label(d,(43,146),"Раса",8,DIM,"bold")
    field(d,43,155,110,"Человек",choose=True)
    button(d,163,153,120,"Внешность")
    d.line((43,190,283,190),fill=LEATHER)
    label(d,(43,205),"Подключение к игре",11,IVORY,"title")
    field(d,43,218,240,"Приглашение")
    button(d,43,244,151,"Подключиться","primary")
    label(d,(283,256),"Адрес и код",8,DIM,anchor="rm")
    button(d,43,280,117,"Создать по Wi-Fi")
    button(d,166,280,117,"Тренировка")
    label(d,(47,328),"Настройки",9,DIM)
    label(d,(279,328),"Выход",9,DIM,anchor="rm")
    plate(d,(321,200,115,155),BRASS,HIDE,LEATHER,5)
    d.rectangle((328,207,428,321),fill=NAVY)
    d.ellipse((341,299,415,317),fill=INK)
    stamp(canvas,"heroes/wizard.png",344,220,72,93)
    label(d,(378,338),"‹     Облик     ›",9,IVORY,"bold","mm")
    return canvas


def menu_open_book():
    canvas=Image.new("RGBA",SIZE)
    d=ImageDraw.Draw(canvas)
    plate(d,(81,43,521,300),BRASS,HIDE,LEATHER,6)
    title(d,248,62)
    d.line((107,101,576,101),fill=BRASS)
    plate(d,(101,111,229,188),LEATHER,PAPER,BRASS,4)
    plate(d,(340,111,241,188),BRASS,COAL,HIDE,4)
    label(d,(117,133),"Герой",13,HIDE,"title")
    label(d,(356,133),"Игровой стол",13,IVORY,"title")
    for y,value,choice in ((149,"Ася",False),(176,"Волшебник",True),(203,"Человек",True)):
        field(d,117,y,121,value,paper=True,choose=choice)
    d.rectangle((246,147,313,226),fill=LEATHER,outline=HIDE)
    d.ellipse((257,212,302,222),fill=HIDE)
    stamp(canvas,"heroes/wizard.png",254,152,54,66)
    button(d,117,246,196,"Внешность","paper")
    field(d,356,149,208,"Приглашение")
    button(d,356,177,208,"Подключиться","primary")
    label(d,(356,212),"Адрес и код",9,DIM)
    button(d,356,245,103,"Создать по Wi-Fi")
    button(d,464,245,100,"Тренировка")
    label(d,(105,320),"Настройки",9,IVORY)
    label(d,(578,320),"Выход",9,IVORY,anchor="rm")
    return canvas


def main():
    raw=subprocess.check_output(["git","show",YARD],cwd=ROOT)
    yard=ImageOps.fit(Image.open(BytesIO(raw)).convert("RGBA"),SCREEN,NEAREST)
    files = {
        "i1_combat_a": (combat(False),1),
        "i1_combat_b": (combat(True),1),
        "i1_menu_a": (menu_left(),.64),
        "i1_menu_b": (menu_open_book(),.51),
    }
    board=Image.new("RGBA",SCREEN)
    for i,(name,(overlay,shade)) in enumerate(files.items()):
        scene=ImageEnhance.Brightness(yard).enhance(shade)
        scene.alpha_composite(overlay.resize(SCREEN,NEAREST))
        scene.convert("RGB").save(PREVIEW/f"{name}.png")
        board.alpha_composite(scene.resize(SIZE,NEAREST),(i%2*683,i//2*384))
    board.convert("RGB").save(PREVIEW/"i1_compare.png")


if __name__=="__main__":
    main()
