"""Pixel masters and an in-context contact sheet for the interface fittings."""

from interface_approved import framed, rune, spell_slot, wax
from interface_mockups import (
    AMBER, BLUE, BRASS, COAL, GREEN, HIDE, ICE, INK, IVORY, LEATHER, NAVY,
    PAPER, PINE, RED, SILVER, SLATE, STEEL, WINE, label,
)
from PIL import Image, ImageDraw

from tools.sprites import BUTTONS, BUTTON_STATES, INTERFACE_SIZES, NEAREST, PREVIEW, write_ready


TRIMS = {
    "button": (LEATHER, BRASS, PAPER),
    "button_action": (HIDE, AMBER, "#f0c850"),
    "button_bonus": (COAL, PINE, GREEN),
    "button_reaction": (COAL, STEEL, SILVER),
}


def canvas(name):
    return Image.new("RGBA",INTERFACE_SIZES[name])


def button_frame(family,state):
    image=canvas(f"{family}_{state}")
    d=ImageDraw.Draw(image)
    edge,trim,highlight=TRIMS[family]
    fills={"normal":HIDE,"hover":LEATHER,"pressed":INK,"disabled":COAL,"selected":HIDE}
    framed(d,(0,0,24,24),fills[state])
    d.rectangle((8,8,15,15),fill=fills[state])
    if state=="disabled":
        d.rectangle((5,8,18,15),fill=COAL)
        d.line((7,5,16,5),fill=STEEL)
        d.line((7,18,16,18),fill=SLATE)
        return dim(image)
    for pos in (9,13):
        d.point((pos,3),fill=edge)
        d.point((pos,20),fill=edge)
    d.line((8,5,15,5),fill=highlight if state in ("hover","selected") else trim)
    d.line((5,9,5,14),fill=trim)
    d.line((8,18,15,18),fill=trim if state=="selected" else edge)
    if state=="pressed":
        d.line((8,6,15,6),fill=COAL)
        d.line((8,17,15,17),fill=highlight)
    if state=="selected":
        d.line([(4,12),(7,9),(7,15),(4,12)],fill=highlight)
        d.line([(19,12),(16,9),(16,15),(19,12)],fill=highlight)
        for x,y in ((6,6),(17,6),(6,17),(17,17)):
            d.point((x,y),fill=highlight)
    return image


def dim(image):
    replacements={BRASS:STEEL, PAPER:SILVER, LEATHER:SLATE, HIDE:COAL}
    for y in range(image.height):
        for x in range(image.width):
            value=image.getpixel((x,y))
            key="#"+bytes(value[:3]).hex()
            if value[3] and key in replacements:
                image.putpixel((x,y),tuple(bytes.fromhex(replacements[key][1:]))+(255,))
    return image


def panel(name):
    im=canvas(name)
    d=ImageDraw.Draw(im)
    bg={"panel":HIDE,"panel_dark":COAL,"panel_paper":PAPER,"tooltip":INK,
        "title":HIDE,"slot":INK,"slot_selected":SLATE,"key":COAL,"tab":COAL,"tab_active":HIDE}[name]
    w,h=im.size
    if name=="key":
        d.rounded_rectangle((1,1,w-2,h-2),radius=2,fill=COAL,outline=INK)
        d.line((3,2,w-4,2),fill=STEEL)
        d.line((3,h-4,w-4,h-4),fill=SLATE)
    else:
        framed(d,(0,0,w,h),bg,paper=name=="panel_paper",runes=name=="title")
        if name in ("slot","tab"):
            im=dim(im)
        if name in ("slot_selected","tab_active"):
            d.line((8,5,w-9,5),fill=PAPER)
            d.line((8,h-6,w-9,h-6),fill=LEATHER)
    return im


def bar(name):
    im=canvas(name)
    d=ImageDraw.Draw(im)
    w,h=im.size
    if name=="bar_frame":
        d.rounded_rectangle((0,0,w-1,h-1),radius=2,fill=INK,outline=HIDE)
        d.line((3,1,w-4,1),fill=BRASS)
        d.line((3,h-2,w-4,h-2),fill=LEATHER)
        for x in (2,w-3):
            d.point((x,4),fill=PAPER)
    elif name=="bar_focus":
        d.line((1,4,w-2,4),fill=BLUE)
        for x in range(2,w-2,4):
            d.line((x,3,x+2,3 if x%8==2 else 4),fill=ICE)
        d.point((w-2,3),fill=IVORY)
    else:
        dark,light={"bar_health":(WINE,RED),"bar_foe":(HIDE,AMBER),"bar_turn":(BLUE,ICE)}[name]
        d.rectangle((0,2,w-1,6),fill=dark)
        d.line((0,2,w-1,2),fill=light)
        d.line((0,6,w-1,6),fill=INK)
    return im


def die(d,x,y,color):
    d.polygon([(x+4,y),(x+8,y+3),(x+9,y+8),(x+5,y+11),(x,y+8),(x,y+3)],
              fill=COAL,outline=color)
    d.line([(x,y+3),(x+4,y+4),(x+9,y+8),(x+5,y+11),(x+4,y+4),(x+8,y+3)],fill=color)


def hand(d,x,y,color):
    d.polygon([(x,y+6),(x+2,y+5),(x+4,y+7),(x+4,y+1),(x+6,y),(x+7,y+5),
               (x+9,y+4),(x+10,y+6),(x+8,y+11),(x+4,y+11)],fill=color,outline=INK)
    d.line((x+5,y+2,x+5,y+6),fill=IVORY if color==PAPER else STEEL)


def small(name):
    im=canvas(name)
    d=ImageDraw.Draw(im)
    if name in ("slot_full","slot_empty"):
        spell_slot(d,2,1,name=="slot_full")
    elif name=="seal":
        wax(d,7,8)
    elif name.startswith("switch_"):
        _,kind,state=name.split("_")
        d.rounded_rectangle((1,1,16,16),radius=3,fill=COAL if state=="on" else INK,
                            outline=BRASS if state=="on" else STEEL)
        (die if kind=="die" else hand)(d,4,3,PAPER if state=="on" else SILVER)
    elif name.startswith("cursor"):
        if name=="cursor":
            d.polygon([(1,1),(1,13),(4,10),(7,15),(10,13),(7,8),(12,8)],fill=IVORY,outline=INK)
        elif name=="cursor_attack":
            d.polygon([(13,1),(10,2),(4,8),(3,7),(2,9),(4,11),(2,13),(3,14),(6,12),
                       (8,12),(9,10),(7,10),(13,4)],fill=SILVER,outline=INK)
            d.line((7,8,12,3),fill=ICE)
        elif name=="cursor_talk":
            d.polygon([(2,3),(13,3),(14,5),(14,9),(10,11),(7,11),(4,14),(4,11),(2,10)],
                      fill=HIDE,outline=PAPER)
            for x in (5,8,11):
                d.point((x,7),fill=IVORY)
        else:
            d.ellipse((2,2,13,13),outline=RED,width=2)
            d.line((5,10,10,5),fill=RED,width=2)
    elif name.startswith("arrow_"):
        d.polygon([(7,3),(13,10),(9,10),(9,12),(5,12),(5,10),(2,10)],
                  fill=PAPER,outline=INK)
        d.line((3,9,7,4),fill=IVORY)
        im=im.rotate({"arrow_up":0,"arrow_left":90,"arrow_down":180,"arrow_right":270}[name])
    elif name.startswith("checkbox"):
        d.rectangle((2,2,13,13),fill=INK,outline=BRASS)
        d.line((3,3,12,3),fill=PAPER)
        if name.endswith("_on"):
            d.line([(4,7),(7,10),(11,5)],fill=GREEN,width=2)
    elif name in ("close","lock"):
        if name=="close":
            d.line((4,4,11,11),fill=INK,width=4)
            d.line((4,11,11,4),fill=INK,width=4)
            d.line((4,4,11,11),fill=PAPER,width=2)
            d.line((4,11,11,4),fill=PAPER,width=2)
        else:
            d.arc((4,2,11,10),180,360,fill=SILVER,width=2)
            d.rectangle((3,7,12,13),fill=LEATHER,outline=INK)
            d.line((4,8,11,8),fill=PAPER)
            d.line((7,9,7,11),fill=INK)
    else:
        w,h=im.size
        if name=="slider":
            d.rounded_rectangle((1,6,w-2,10),radius=2,fill=INK,outline=HIDE)
            d.line((3,7,w-4,7),fill=STEEL)
        elif name=="scroll":
            d.rounded_rectangle((4,1,7,h-2),radius=1,fill=INK,outline=HIDE)
            d.point((5,2),fill=BRASS)
            d.point((6,h-3),fill=BRASS)
        else:
            d.rounded_rectangle((2,2,w-3,h-3),radius=3,fill=HIDE,outline=BRASS)
            d.line((4,4,w-5,4),fill=PAPER)
            d.line((w//2-1,6,w//2-1,h-6),fill=LEATHER)
            d.line((w//2+1,6,w//2+1,h-6),fill=LEATHER)
    return im


def spend():
    for index in range(5):
        im=small("slot_empty") if index==4 else small("slot_full")
        if index in (1,2,3):
            d=ImageDraw.Draw(im)
            for x,y in ((2,4),(12,5),(7,1),(10,13)):
                d.point((x,y),fill=IVORY if index<=2 else BRASS)
            if index==3:
                im=small("slot_empty")
                d=ImageDraw.Draw(im)
                d.point((5,8),fill=AMBER)
                d.point((10,6),fill=BRASS)
        yield im


def stretch(im,size,n):
    output=Image.new("RGBA",size)
    source_x=(0,n,im.width-n,im.width)
    source_y=(0,n,im.height-n,im.height)
    dest_x=(0,n,output.width-n,output.width)
    dest_y=(0,n,output.height-n,output.height)
    for y in range(3):
        for x in range(3):
            piece=im.crop((source_x[x],source_y[y],source_x[x+1],source_y[y+1]))
            output.paste(piece.resize((dest_x[x+1]-dest_x[x],dest_y[y+1]-dest_y[y]),NEAREST),
                         (dest_x[x],dest_y[y]))
    return output


def main():
    sets={f"{family}_{state}":button_frame(family,state)
          for family in BUTTONS for state in BUTTON_STATES}
    panels="panel panel_dark panel_paper tooltip title slot slot_selected key tab tab_active".split()
    bars="bar_frame bar_health bar_foe bar_turn bar_focus".split()
    sets.update({name:panel(name) for name in panels})
    sets.update({name:bar(name) for name in bars})
    sets.update({name:small(name) for name in INTERFACE_SIZES.keys()-sets.keys()-{"menu_back"}})
    for name,im in sets.items():
        write_ready(f"interface/{name}.png",[im])
    cells=list(spend())
    write_ready("interface/slot_spend.png",cells,{"frame":[16,16],"ms":[45,45,50,60,100]})
    image=Image.new("RGBA",(660,355),INK)
    d=ImageDraw.Draw(image)
    label(d,(15,19),"Кнопки и рамки · края растянуты",15,IVORY,"title")
    for i,family in enumerate(BUTTONS):
        for j,state in enumerate(BUTTON_STATES):
            x,y=16+j*105,36+i*37
            image.alpha_composite(stretch(sets[f"{family}_{state}"],(94,30),10),(x,y))
            label(d,(x+47,y+15),state,8,SILVER if state=="disabled" else IVORY,anchor="mm")
        label(d,(549,51+i*37),family,8,PAPER)
    for i,name in enumerate(panels[:5]):
        x=16+i*126
        image.alpha_composite(stretch(sets[name],(113,56),10),(x,191))
        label(d,(x+56,220),name,8,HIDE if name=="panel_paper" else IVORY,anchor="mm")
    rest=panels[5:]+bars+[name for name in sorted(sets) if name not in panels+bars and not name.startswith("button")]
    for i,name in enumerate(rest):
        x,y=17+(i%15)*42,256+(i//15)*30
        image.alpha_composite(sets[name],(x,y))
    for i,im in enumerate(cells):
        image.alpha_composite(im,(505+i*25,319))
    image.resize((1320,710),NEAREST).save(PREVIEW/"i2_controls.png")


if __name__=="__main__":
    main()
