"""Pixel shoreline transitions, dock boards and optional floor marks."""

from io import BytesIO
import subprocess

from PIL import Image, ImageDraw, ImageOps

from interface_gallery import sheet
from interface_mockups import IVORY, YARD, label
from tools.sprites import (
    FLOOR_MARKS, NEAREST, PREVIEW, ROOT, TOPOGRAPHY_TILES, floor_tile, read_ready, write_ready,
)

INK="#14121c"
COAL="#26242e"
SLATE="#3a3a4a"
STEEL="#5b6070"
SILVER="#8a8f9c"
CREAM="#c3c7cf"
WOOD="#4a2c22"
BROWN="#855c38"
BRASS="#b98a54"
NAVY="#16324f"
BLUE="#2c5f8a"
ICE="#aadceb"
PINE="#2f5d3a"


def tile(name,study=0):
    im=Image.new("RGBA",(16,16))
    d=ImageDraw.Draw(im)
    if name=="planks_edge":
        d.rectangle((0,0,15,3),fill=WOOD)
        d.line((0,4,15,4),fill=BROWN)
        d.rectangle((0,5,15,11),fill=WOOD)
        d.line((0,12,15,12),fill=COAL)
        d.line((0,13,15,13),fill=INK)
        for x in (4+study,12):
            d.line((x,6,x,11),fill=COAL)
        d.point([(3,7),(9,8),(12,10)],fill=BROWN)
        for x in (1,7,9,14):
            d.point((x,14),fill=NAVY)
    elif name=="stone_edge":
        d.rectangle((0,0,15,3),fill=STEEL)
        d.line((0,4,15,4),fill=SILVER)
        d.rectangle((0,5,15,10),fill=SLATE)
        d.line((0,11,15,11),fill=COAL)
        for x in (6,13-study):
            d.line((x,5,x,9),fill=COAL)
            d.point((x-2,7),fill=STEEL)
        d.line((0,12,15,12),fill=INK)
        d.line((4,4,8,4),fill=CREAM if study else SILVER)
    elif name=="wall_corner":
        d.polygon([(0,0),(15,0),(15,15),(8,15),(8,7),(0,7)],fill=STEEL)
        d.polygon([(0,1),(14,1),(14,15),(11,15),(11,4),(0,4)],fill=SILVER)
        d.line([(0,1),(14,1),(14,15)],fill=CREAM)
        d.line([(0,7),(8,7),(8,15)],fill=COAL)
        d.line((0,6,7,6),fill=SLATE)
        d.line((9,8,9,15),fill=SLATE)
        d.line((5+study,1,5+study,6),fill=STEEL)
        d.line((10,10,13,10),fill=STEEL)
        d.point([(3,3),(10,3),(12,7)],fill=STEEL)
    elif name=="water_edge":
        wave=[(x,y) for x,y in enumerate((5,5,4,4,5,6,7,7,6,5,5,6,7,7,6,5))]
        d.polygon([(0,0),(15,0),*[(x,y+3+study%2) for x,y in wave[::-1]]],fill=NAVY)
        d.line(wave,fill=BLUE,width=2)
        for start,end in ((2,4),(9,10),(13,13)):
            d.line(wave[start:end+1],fill="#50a0e6")
        d.point(wave[3 if not study else 10],fill=ICE)
        d.point([(4,9),(6,10),(10,9),(13,10)],fill=BLUE)
    elif name=="shade_top":
        d.rectangle((0,0,15,3),fill=COAL)
        for y in (4,5,6,7):
            for x in range(16):
                if (x*3+y*2+study)%8>y-3:
                    d.point((x,y),fill=COAL if y<6 else SLATE)
    elif name=="shade_side":
        for x in range(7):
            for y in range(16):
                if x<2 or (y*3+x+study)%8>x-1:
                    d.point((x,y),fill=COAL if x<4 else SLATE)
    elif name=="puddle":
        d.polygon([(2,7),(4,6),(6,5),(9,5),(13,7),(14,9),(10,11),(5,11),(2,10)],fill=COAL)
        d.line([(3,8),(7,7),(10,7),(13,8)],fill=NAVY)
        d.line((6,9,10,9),fill=BLUE if study else STEEL)
        d.point((12,9),fill=STEEL)
    elif name=="crack":
        d.line([(2,3),(5,6),(5,8),(10,8),(11,11),(14,12)],fill=COAL,width=2)
        d.line([(8,8),(9,6),(11,5)],fill=COAL)
        d.line([(3,5),(6,7),(6,9),(9,9)],fill=STEEL)
        if study:
            d.point((11,10),fill=SILVER)
    elif name=="seaweed":
        d.line([(3,12),(7,11),(8,8),(6,6),(7,3),(8,2)],fill=COAL,width=3)
        d.line([(3,12),(7,11),(8,8),(6,6),(7,3),(8,2)],fill=PINE)
        d.line([(7,11),(11,10),(12,7),(14,5)],fill=PINE if not study else "#5ac878")
        d.line((7,10,8,8),fill=BROWN)
    elif name=="footprints":
        for x,y in ((4,10),(10,4)):
            d.polygon([(x,y+1),(x,y-1),(x+2,y-2),(x+3,y-1),(x+2,y+2)],fill=COAL)
            d.point((x+1,y+3),fill=COAL)
            d.point((x+1,y-1),fill=STEEL if study else SLATE)
    else:
        for x,y in ((3,5),(7,9),(12,6)):
            d.line((x-1,y+2,x+2,y-1),fill=STEEL,width=2)
            d.point([(x-1,y+2),(x+2,y-1)],fill=BRASS if study else SILVER)
        d.point((5,11),fill=STEEL)
    return im


def ready(name):
    return read_ready(f"tiles/{name}.png")[0][0]


def boards():
    for variant,name in enumerate(("planks","planks_2","planks_3")):
        write_ready(f"tiles/{name}.png",[floor_tile(name,variant)])
    current=[floor_tile("planks",i) for i in range(3)]
    assert all(im.crop((0,0,1,16)).tobytes()==im.crop((15,0,16,16)).tobytes()
               for im in current)
    assert len({im.crop((0,0,1,16)).tobytes() for im in current})==1
    old=[]
    for name in ("planks","planks_2","planks_3"):
        data=subprocess.check_output(["git","show",f"58085bd:art_ready/tiles/{name}.png"],cwd=ROOT)
        old.append(Image.open(BytesIO(data)).convert("RGBA"))
    board=Image.new("RGBA",(320,148),INK)
    d=ImageDraw.Draw(board)
    label(d,(12,17),"Доски на причале",16,IVORY,"title")
    for side,variants in enumerate((old,current)):
        start=14+side*156
        label(d,(start,40),"Было" if side==0 else "Тише",11,IVORY,"bold")
        for x in range(9):
            for y in range(6):
                board.alpha_composite(variants[(x*5+y*7+x*y)%3],(start+x*16,50+y*16))
        hero=read_ready("heroes/fighter.png")[0][0]
        board.alpha_composite(hero,(start+50,70))
        wizard=read_ready("heroes/wizard.png")[0][0]
        board.alpha_composite(wizard,(start+79,108))
    board.resize((640,296),NEAREST).save(PREVIEW/"i5_planks.png")


def details(names,preview_name,title):
    tests=[]
    chosen=[]
    for name in names:
        master,study=tile(name),tile(name,1)
        write_ready(f"tiles/{name}.png",[master])
        base=ready("water" if name=="water_edge" else "planks" if name=="planks_edge" else "stone")
        for label_,image in (("1",master),("2",study)):
            example=Image.new("RGBA",(48,32))
            for x in range(0,48,16):
                for y in range(0,32,16):
                    example.alpha_composite(base,(x,y))
            example.alpha_composite(image,(16,8))
            tests.append((f"{name} · {label_}",example.resize((96,64),NEAREST)))
        example=Image.new("RGBA",(48,32))
        for x in range(0,48,16):
            for y in range(0,32,16):
                example.alpha_composite(base,(x,y))
        if name in ("planks_edge","water_edge","stone_edge","shade_top"):
            for x in (0,16,32):
                example.alpha_composite(master,(x,8))
        elif name=="shade_side":
            example.alpha_composite(master,(16,0))
            example.alpha_composite(master,(16,16))
        else:
            example.alpha_composite(master,(16,8))
        chosen.append((name,example.resize((96,64),NEAREST)))
    sheet(tests,f"{preview_name}_studies","Два эскиза каждой детали",4,(132,91))
    sheet(chosen,preview_name,title,3,(132,91))


def proof():
    size=(480,270)
    scene=Image.new("RGBA",size,NAVY)

    def floor(name,rect,variants=False):
        x,y,w,h=rect
        picks=[ready(name+suffix) for suffix in ("","_2","_3")] if variants else [ready(name)]
        for u in range(0,w,16):
            for v in range(0,h,16):
                scene.alpha_composite(picks[(u*7+v*11+(u*v)%7)%len(picks)],(x+u,y+v))

    floor("water",(0,0,480,272))
    floor("stone",(144,16,320,224),True)
    floor("planks",(16,117,144,64),True)
    floor("planks",(64,181,64,64),True)
    floor("stone_edge",(144,237,320,16))
    floor("water_edge",(144,247,320,16))
    floor("planks_edge",(16,177,48,16))
    floor("planks_edge",(64,241,64,16))
    floor("planks_edge",(128,177,16,16))
    floor("wall_top",(144,19,272,16))
    floor("wall_side",(144,34,272,16))
    scene.alpha_composite(ready("wall_corner"),(400,19))
    for v in range(35,100,16):
        scene.alpha_composite(ready("wall_side"),(404,v))
        scene.alpha_composite(ready("shade_side"),(420,v))
    floor("shade_top",(144,50,240,16))
    floor("shutter",(310,38,48,16))
    lintel=ready("stone_edge").crop((0,0,16,9))
    sill=ready("stone_edge").crop((0,3,16,9))
    for x in range(310,358,16):
        scene.alpha_composite(lintel,(x,29))
        scene.alpha_composite(sill,(x,54))
    jamb=ready("stone_edge").crop((0,0,16,7)).rotate(90,expand=True)
    scene.alpha_composite(jamb,(303,39))
    scene.alpha_composite(jamb.transpose(Image.Transpose.FLIP_LEFT_RIGHT),(358,39))
    scene.alpha_composite(ready("shade_side").transpose(Image.Transpose.FLIP_LEFT_RIGHT),(342,38))
    for name,coords in (
        ("puddle",((164,164),(257,194),(361,119))),
        ("crack",((190,71),(280,167),(387,217))),
        ("footprints",((143,120),(126,131),(111,142))),
        ("seaweed",((136,250),(228,251),(439,248))),
        ("bones",((353,148),(273,86))),
    ):
        for x,y in coords:
            scene.alpha_composite(ready(name),(x,y))
    for path,x,y in (
        ("decor/crate.png",119,113),("decor/barrel.png",138,92),("decor/lantern.png",38,133),
        ("decor/lantern.png",111,221),("decor/anchor.png",73,218),("decor/rope.png",55,148),
        ("decor/torch.png",153,34),("decor/crate.png",421,157),("decor/crate.png",400,158),
        ("decor/barrel.png",422,173),("heroes/fighter.png",180,108),("heroes/wizard.png",133,129),
        ("heroes/rogue.png",212,153),("heroes/monk.png",240,109),("monsters/guard.png",292,107),
        ("monsters/lookout.png",339,163),("monsters/keeper.png",362,66),
    ):
        scene.alpha_composite(read_ready(path)[0][0],(x,y))
    scene.save(PREVIEW/"i5_shore_size.png")
    old=Image.open(BytesIO(subprocess.check_output(["git","show",YARD],cwd=ROOT))).convert("RGBA")
    old=ImageOps.fit(old,size,NEAREST)
    board=Image.new("RGBA",(980,312),INK)
    d=ImageDraw.Draw(board)
    label(d,(14,20),"Двор из игры",14,IVORY,"title")
    label(d,(498,20),"Те же герои на новых краях причала",14,IVORY,"title")
    board.alpha_composite(old,(7,35))
    board.alpha_composite(scene,(493,35))
    board.save(PREVIEW/"i5_shore_compare.png")


if __name__=="__main__":
    import sys
    stage=sys.argv[1]
    if stage=="boards":
        boards()
    elif stage=="edges":
        details(TOPOGRAPHY_TILES,"i5_edges","Края и тени")
    elif stage=="marks":
        details(FLOOR_MARKS,"i5_marks","Следы на полу")
        proof()
