"""Approved bottom HUD and parchment menu at one pixel to two screen pixels."""

from interface_mockups import (
    AMBER, BLUE, BRASS, COAL, DIM, GREEN, HIDE, ICE, INK, IVORY, LEATHER,
    NAVY, PAPER, RED, SILVER, SIZE, SCREEN, SLATE, STEEL, WINE, YARD,
    ACTIONS, BONUS, MOVE, REACTION, UTILITY, button, field, label, plate,
    portrait, stamp, symbol, tile, title,
)
from io import BytesIO
import subprocess

from PIL import Image, ImageDraw, ImageOps

from tools.sprites import NEAREST, PREVIEW, ROOT, reduce_colors, write_ready


def rune(draw, x, y, color):
    draw.line([(x-3,y+3),(x,y-3),(x+3,y+3),(x-3,y+3)], fill=color)
    draw.line((x,y-1,x,y+5), fill=color)


def framed(draw, box, fill=COAL, paper=False, runes=False):
    x,y,w,h=box
    plate(draw, box, LEATHER if paper else BRASS, fill, BRASS if paper else HIDE, 5)
    right,bottom=x+w-1,y+h-1
    for cx,cy,sx,sy in ((x+3,y+3,1,1),(right-3,y+3,-1,1),
                         (x+3,bottom-3,1,-1),(right-3,bottom-3,-1,-1)):
        draw.polygon([(cx,cy+sy*6),(cx+sx*2,cy+sy*2),(cx+sx*6,cy),
                      (cx+sx*10,cy),(cx+sx*6,cy+sy*3),(cx+sx*4,cy+sy*7)],
                     fill=LEATHER)
        draw.line([(cx,cy+sy*5),(cx+sx*2,cy+sy*2),(cx+sx*6,cy)],
                  fill=PAPER if sy==1 else BRASS)
        draw.point((cx+sx*3,cy+sy*3), fill=INK)
        draw.point((cx+sx*4,cy+sy*2), fill=BRASS)
    if w>65:
        for at in range(x+18,right-14,11):
            draw.line([(at,y+3),(at+1,y+2),(at+2,y+3)],fill=HIDE if paper else LEATHER)
            draw.line((at,bottom-3,at+2,bottom-3),fill=HIDE)
    if runes:
        for at in (x+17,right-17):
            rune(draw,at,y+h//2,BRASS)


def wax(draw, x, y):
    draw.polygon([(x-6,y-3),(x-3,y-6),(x+3,y-6),(x+6,y-4),(x+7,y+2),
                  (x+3,y+6),(x-3,y+6),(x-6,y+3)], fill=WINE, outline=INK)
    draw.arc((x-4,y-4,x+4,y+4),170,306,fill=RED)
    rune(draw,x,y,RED)


def meter(draw, box, portion, base, shine):
    x,y,w,h=box
    draw.rectangle((x,y,x+w-1,y+h-1),fill=INK,outline=STEEL)
    edge=x+1+round((w-3)*portion)
    draw.rectangle((x+1,y+2,edge,y+h-2),fill=base)
    draw.line((x+1,y+2,edge,y+2),fill=shine)


def status_marker(draw,x,y,color,active):
    plate(draw,(x,y,14,14),STEEL,INK,SLATE,2)
    if active:
        draw.line([(x+3,y+10),(x+7,y+3),(x+10,y+10),(x+3,y+10)], fill=color)
        draw.point((x+7,y+7),fill=IVORY)


def spell_slot(draw,x,y,active):
    draw.polygon([(x+5,y),(x+10,y+3),(x+10,y+9),(x+5,y+12),(x,y+9),(x,y+3)],
                 fill=HIDE if active else INK,outline=BRASS if active else STEEL)
    if active:
        draw.polygon([(x+5,y+2),(x+8,y+5),(x+7,y+9),(x+3,y+9),(x+2,y+5)],fill=AMBER)
        draw.line([(x+3,y+6),(x+5,y+3),(x+7,y+5)],fill=IVORY)


def casting_modes(canvas,draw):
    framed(draw,(523,289,148,48))
    for i,name in enumerate(("Атака","Защита","Чары","Проверки")):
        x=530+i*34
        label(draw,(x+15,300),name,7,DIM,anchor="mm")
        for j,(mark,chosen) in enumerate((("die",i!=1),("hand",i==1))):
            u=x+15*j
            plate(draw,(u,309,15,19),BRASS if chosen else STEEL,
                  HIDE if chosen else INK,LEATHER if chosen else SLATE,2)
            color=PAPER if chosen else SILVER
            if mark=="die":
                draw.polygon([(u+3,315),(u+7,312),(u+11,315),(u+10,321),(u+5,322)],
                             fill=HIDE if chosen else COAL,outline=color)
                draw.line((u+5,321,u+7,315,u+10,321),fill=color)
            else:
                draw.line([(u+3,317),(u+5,320),(u+8,322),(u+10,319),
                           (u+10,314),(u+8,316),(u+7,313),(u+6,317)],fill=color)


def battle():
    layer=Image.new("RGBA",SIZE)
    d=ImageDraw.Draw(layer)
    framed(d,(12,11,145,23))
    label(d,(25,22),"Тренировочный двор",9,IVORY,"bold")
    framed(d,(570,11,101,23),runes=True)
    label(d,(620,22),"Ход Аси",9,IVORY,"bold","mm")
    framed(d,(12,291,192,82))
    portrait(layer,d,19,305)
    for i,color in enumerate((ICE,GREEN,STEEL,STEEL)):
        status_marker(d,71+i*16,298,color,i<2)
    d.line((22,357,60,357),fill=BLUE)
    for i in range(6):
        cx=24+7*i
        d.point((cx,357+(i%2)),fill=ICE)
    d.point((58,356),fill=IVORY)
    label(d,(73,321),"Ася",11,IVORY,"title")
    label(d,(196,322),"Волшебник",8,IVORY,"bold","rm")
    label(d,(73,338),"28 / 36",8,DIM,"bold")
    meter(d,(112,334,83,8),28/36,WINE,RED)
    for n,(x,count,spent) in enumerate(((70,3,1),(117,2,1),(157,2,0))):
        label(d,(x,355),("I","II","III")[n],7,PAPER,"bold")
        for i in range(count):
            spell_slot(d,x+10+i*11,349,i<count-spent)
    framed(d,(211,294,304,19))
    meter(d,(222,300,230,7),.8,BLUE,ICE)
    label(d,(506,303),"6,4 / 8 с",8,IVORY,"bold","rm")
    framed(d,(211,315,304,58))
    for x,data,spent in ((221,ACTIONS,True),(318,BONUS,False),(384,REACTION,False),(431,MOVE,False)):
        name,color,cells=data
        label(d,(x,327),name,8,SILVER if spent else IVORY,"bold")
        d.line((x,333,x+len(cells)*28-3,333),fill=STEEL if spent else color)
        for i,(icon,key) in enumerate(cells):
            u=x+i*29
            tile(layer,d,(u,337),icon,key,trim=STEEL if spent else color)
            if spent:
                for a in range(u+2,u+26):
                    for b in range(339,364):
                        r,g,blue,alpha=layer.getpixel((a,b))
                        if alpha:
                            gray=(r*3+g*5+blue*2)//17
                            layer.putpixel((a,b),(gray,gray,gray+4,alpha))
    casting_modes(layer,d)
    framed(d,(523,337,148,36))
    for i,(icon,key) in enumerate(UTILITY):
        tile(layer,d,(536+i*31,339),icon,key)
    assert layer.crop((365,70,675,287)).getbbox() is None
    return layer


def menu():
    layer=Image.new("RGBA",SIZE)
    d=ImageDraw.Draw(layer)
    framed(d,(25,48,496,288),HIDE)
    title(d,164,62)
    d.line((45,102,502,102),fill=LEATHER)
    for x in (126,377):
        rune(d,x,79,PAPER)
    framed(d,(42,113,209,175),PAPER,paper=True)
    framed(d,(261,113,242,175))
    label(d,(56,133),"Герой",13,HIDE,"title")
    label(d,(276,133),"Игровой стол",13,IVORY,"title")
    for y,value,choice in ((149,"Ася",False),(175,"Волшебник",True),(201,"Человек",True)):
        field(d,56,y,108,value,True,choice)
    d.rectangle((174,146,235,224),fill=LEATHER,outline=HIDE)
    d.ellipse((181,207,227,219),fill=HIDE)
    stamp(layer,"heroes/wizard.png",178,149,53,67)
    button(d,56,247,179,"Внешность","paper")
    field(d,276,149,211,"Приглашение")
    framed(d,(276,178,211,26),HIDE)
    label(d,(377,191),"Подключиться",10,IVORY,"bold","mm")
    wax(d,468,191)
    label(d,(276,220),"Адрес и код",9,DIM)
    button(d,276,247,103,"Создать по Wi-Fi")
    button(d,384,247,103,"Тренировка")
    label(d,(45,314),"Настройки",9,IVORY)
    label(d,(500,314),"Выход",9,IVORY,anchor="rm")
    return layer


def main():
    raw=subprocess.check_output(["git","show",YARD],cwd=ROOT)
    yard=ImageOps.fit(Image.open(BytesIO(raw)).convert("RGBA"),SCREEN,NEAREST)
    source=Image.open(ROOT/"art_raw/concepts/menu_back_source.png").convert("RGBA")
    backdrop=reduce_colors(source,(480,270))
    write_ready("interface/menu_back.png",[backdrop])
    for name,background,layer in (("combat",yard,battle()),("menu",backdrop.resize(SCREEN,NEAREST),menu())):
        background.alpha_composite(layer.resize(SCREEN,NEAREST))
        background.convert("RGB").save(PREVIEW/f"i1_approved_{name}.png")


if __name__=="__main__":
    main()
