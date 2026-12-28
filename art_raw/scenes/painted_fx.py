"""Prepare authored chroma-key effects and compare them against the releases."""

import argparse
from io import BytesIO
from random import Random
import subprocess

from PIL import Image, ImageChops, ImageDraw

from interface_gallery import floor
from interface_mockups import label
from tools.sprites import (
    NEAREST, PREVIEW, ROOT, palette_color, read_ready, reduce_colors, spec, split_frames, write_ready,
)

BASELINE = "91d34fde00cf2d018c001e2aaaa58920d0d34447"
SOURCES = ROOT / "art_raw/concepts/i6"
CLEAR = (0, 0, 0, 0)


def original(path):
    raw = subprocess.check_output(["git", "show", f"{BASELINE}:art_ready/{path}"], cwd=ROOT)
    return split_frames(Image.open(BytesIO(raw)).convert("RGBA"), spec(path))


def cel(atlas, columns, rows, index, inset=0, key="magenta", keep_green=False,
        despill_magenta=False):
    """Pull one cell out of an even grid and remove the keyed backing."""
    x, y = index % columns, index // columns
    area = (x*atlas.width//columns+inset, y*atlas.height//rows+inset,
            (x+1)*atlas.width//columns-inset, (y+1)*atlas.height//rows-inset)
    crop = atlas.crop(area).convert("RGBA")
    pixels = []
    channels = iter(crop.tobytes())
    for red, green, blue, alpha in zip(channels, channels, channels, channels):
        if key == "green":
            dominant = green - max(red, blue)
            keyed = green > 175 and green > 1.7*red and green > 1.65*blue
            if not keep_green:
                keyed |= green > 92 and dominant > 35 and dominant > green*.36
                green -= max(0, dominant-3)
        else:
            keyed = red > 165 and blue > 125 and blue > green+42 and red > green+57
            if despill_magenta:
                mixed=min(red,blue)-green
                keyed |= mixed>29 and mixed>green*.36 and red+blue>170
                if mixed>4:
                    red-=mixed-4
                    blue-=mixed-4
        pixels.append(CLEAR if keyed else (red, green, blue, alpha))
    crop.putdata(pixels)
    return crop


def compose(source, size, footprint, offset=(0, 0), trim=True, alpha_cut=0):
    if trim:
        source = source.crop(source.getbbox())
    if alpha_cut:
        # Average premultiplied colors so a narrow illustrated thread survives reduction.
        art=source.convert("RGBa").resize(footprint,Image.Resampling.BOX).convert("RGBA")
        channels=iter(art.tobytes())
        art.putdata([palette_color((r,g,b)) if a>=alpha_cut else CLEAR
                     for r,g,b,a in zip(channels,channels,channels,channels)])
    else:
        art=reduce_colors(source,footprint)
    sprite = Image.new("RGBA", size)
    sprite.alpha_composite(art, ((size[0]-art.width)//2+offset[0],
                                 (size[1]-art.height)//2+offset[1]))
    return sprite


def remove_dots(frame):
    """Remove isolated contamination at the extraction boundary."""
    alpha = frame.getchannel("A")
    for y in range(1, frame.height-1):
        for x in range(1, frame.width-1):
            if alpha.getpixel((x,y)) and sum(alpha.getpixel((x+a,y+b))
                    for a,b in ((1,0),(-1,0),(0,1),(0,-1))) == 0:
                # Preserve warm embers. Pink or dark isolated specks are discarded.
                red,green,blue,_ = frame.getpixel((x,y))
                if red < 133 or blue > green:
                    frame.putpixel((x,y), CLEAR)


def comparison(name, new, intervals, actors=("fighter", "wizard"), scale=2, steps=None):
    old = original(f"fx/{name}.png")
    cell_w = max(96, new[0].width+22)
    cell_h = max(78, new[0].height+24)
    staged = []
    for previous, current in zip(old, new):
        frame = Image.new("RGBA", (cell_w*2+6, cell_h*len(actors)+28), "#14121c")
        pen = ImageDraw.Draw(frame)
        for col, title in enumerate(("Было", "Новый рисунок")):
            label(pen, (cell_w*col+cell_w//2, 12), title, 11, "#f0ece0", "bold", "mm")
        for row, actor in enumerate(actors):
            for col, effect in enumerate((previous,current)):
                backdrop = floor((cell_w,cell_h))
                stand = read_ready(f"heroes/{actor}.png")[0][0]
                cx,cy = cell_w//2,cell_h//2
                backdrop.alpha_composite(stand,(cx-16,cy-16))
                backdrop.alpha_composite(effect,(cx-effect.width//2,cy-effect.height//2))
                frame.alpha_composite(backdrop,(col*(cell_w+6),28+cell_h*row))
        staged.append(frame)
    path=PREVIEW/f"i6_{name}"
    frames=[frame.resize((frame.width*scale,frame.height*scale),NEAREST).convert("RGB") for frame in staged]
    frames[0].save(path.with_suffix(".gif"),save_all=True,append_images=frames[1:],loop=0,
                   duration=[*intervals[:-1],intervals[-1]+300],disposal=2)
    order = steps or ((1,2,3) if len(staged)>4 else (0,1,2))
    board=Image.new("RGBA",(staged[0].width*3+12,staged[0].height),"#14121c")
    for index,step in enumerate(order):
        board.alpha_composite(staged[step],(index*(staged[0].width+6),0))
    board.save(path.with_suffix(".png"))


def fireball():
    atlas = Image.open(SOURCES/"fireball.png")
    keys=[cel(atlas,3,2,index) for index in range(6)]
    timings=[35,45,65,72,68,70,76,84,93,115]
    recipe=[(0,67,61),(1,148,145),(2,192,192),(3,183,179),(3,190,189),
            (4,183,179),(4,191,188),(5,183,178),(5,188,185),(5,190,190)]
    frames=[]
    for index,(key,width,height) in enumerate(recipe):
        im=compose(keys[key],(192,192),(width,height))
        if index>=8:
            alpha=im.getchannel("A")
            for y in range(192):
                for x in range(192):
                    if alpha.getpixel((x,y)) and (x*3+y*5+index*2)%9<index-7:
                        im.putpixel((x,y),CLEAR)
        remove_dots(im)
        frames.append(im)
    assert frames[2].getbbox()==(0,0,192,192), frames[2].getbbox()
    assert all(not im.crop((74,76,119,117)).getbbox() for im in frames[3:])
    write_ready("fx/fireball.png",frames,{"frame":[192,192],"ms":timings})
    comparison("fireball",frames,timings,scale=1)


ELEMENTS = {
    "elements_a": ("fire", "cold", "lightning"),
    "elements_b": ("thunder", "radiant", "necrotic"),
    "elements_c": ("poison", "acid", "force"),
    "elements_d": ("psychic",),
}


def elemental_group(group):
    atlas = Image.open(SOURCES / f"{group}.png")
    rows = ELEMENTS[group]
    for row, element in enumerate(rows):
        sources = []
        for phase in range(3):
            art=cel(atlas,3,len(rows),row*3+phase,4,key="green",
                    keep_green=element in ("acid","poison"))
            art=art.crop(art.getbbox())
            fit=min(128/art.width,128/art.height)
            sources.append(reduce_colors(art,(round(art.width*fit),round(art.height*fit))))
        for mode,size,recipe,intervals in (
            ("hit",32,((0,17),(1,25),(1,30),(2,28),(2,29),(2,27)),(36,44,56,55,66,76)),
            ("burst",96,((0,42),(0,62),(1,96),(1,92),(2,91),(2,94),(2,95),(2,93)),
             (38,47,57,59,62,70,78,91)),
        ):
            frames=[]
            for index,(key,diameter) in enumerate(recipe):
                art=sources[key]
                height=round(diameter*art.height/max(art.size))
                width=round(diameter*art.width/max(art.size))
                if mode=="burst" and key==1 and index==2 and min(width,height)>65:
                    width,height=96,96
                if element=="cold" and mode=="hit":
                    width=round(width*.70)
                frame=compose(art,(size,size),(width,height),trim=False)
                if mode=="burst" and index==2:
                    # Keep the last opaque tips of the painted blast on all four edges.
                    frame=frame.crop(frame.getbbox()).resize((size,size),NEAREST)
                if index>=len(recipe)-2:
                    alpha=frame.getchannel("A")
                    cutoff=2 if index==len(recipe)-2 else 5
                    for y in range(size):
                        for x in range(size):
                            if alpha.getpixel((x,y)) and ((x*3 + y*5 + key) % 9) < cutoff:
                                frame.putpixel((x,y),CLEAR)
                frames.append(frame)
            name=f"{element}_{mode}"
            write_ready(f"fx/{name}.png",frames,{"frame":[size,size],"ms":list(intervals)})
            comparison(name,frames,intervals,actors=("wizard",),scale=2)


STRIKES = {
    "strikes_a": ("steel_hit", "heavy_hit", "crit", "block"),
    "strikes_b": ("parry", "miss", "arrow_hit", "wood_hit"),
}


def strikes(group):
    atlas = Image.open(SOURCES / f"{group}.png")
    intervals=[34,45,57,65,67,75]
    for row,name in enumerate(STRIKES[group]):
        keys=[cel(atlas,3,4,row*3+phase,5) for phase in range(3)]
        recipe=((0,17),(1,24),(1,29),(2,29),(2,28),(2,26))
        frames=[]
        for step,(key,extent) in enumerate(recipe):
            art=keys[key].crop(keys[key].getbbox())
            if name=="miss":
                extent=min(extent,24)
            width=round(extent*art.width/max(art.size))
            height=round(extent*art.height/max(art.size))
            offset=(0,0)
            if name=="miss":
                height=min(15,height)
                offset=(min(3,step),-7)
            elif name=="heavy_hit":
                height=min(25,height)
                offset=(0,2)
            frame=compose(art,(32,32),(width,height),offset,trim=False)
            if step==5:
                alpha=frame.getchannel("A").load()
                for y in range(1,31):
                    for x in range(1,31):
                        if alpha[x,y] and (x*3+y*5)%7<2:
                            frame.putpixel((x,y),CLEAR)
            frames.append(frame)
        assert frames[4].getchannel("A").histogram()[255]>=15
        write_ready(f"fx/{name}.png",frames,{"frame":[32,32],"ms":intervals})
        comparison(name,frames,intervals,actors=("fighter",),scale=2,steps=(2,3,4))


BODY = {
    "body_a": ("heal","shield","bless","curse"),
    "body_b": ("haste","poison","stun","sleep"),
    "body_c": ("burning","concentration","concentration_break"),
}
BODY_PLACEMENT = {
    # Bounds at the peak: width, height, horizontal and vertical offset.
    "heal": (36,33,0,4),
    "shield": (44,43,0,0),
    "bless": (42,43,0,0),
    "curse": (34,19,0,12),
    "haste": (22,29,-10,0),
    "poison": (36,17,0,12),
    "stun": (25,7,1,-15),
    "sleep": (28,13,0,-11),
    "burning": (33,34,0,4),
    "concentration": (31,8,0,0),
    "concentration_break": (34,12,0,0),
}


def foreground_clear(frame):
    """Keep the shared fighter / wizard face window open in status effects."""
    for y in range(11,22):
        for x in range(20,33):
            if (x-26)**2*25+(y-16)**2*36<=900:
                frame.putpixel((x,y),CLEAR)


def body(group):
    atlas=Image.open(SOURCES / f"{group}.png")
    rows=BODY[group]
    intervals=[42,48,58,65,69,83]
    for row,name in enumerate(rows):
        keys=[cel(atlas,3,len(rows),row*3+key,7,key="green",keep_green=name=="poison")
              for key in range(3)]
        width,height,dx,dy=BODY_PLACEMENT[name]
        recipe=((0,.84,.84),(0,.97,.93),(1,1.,1.),(1,.99,.97),(2,.96,.92),(2,.99,.89))
        if name=="concentration_break":
            recipe=((0,.78,.76),(1,.88,.86),(1,1.,1.),(2,.93,.97),(2,.98,.92),(2,1.03,.83))
        frames=[]
        for step,(key,fx,fy) in enumerate(recipe):
            drift_y=(-1 if step in (4,5) else 0) if name in ("heal","sleep","burning") else 0
            frame=compose(keys[key],(48,48),(round(width*fx),round(height*fy)),
                          (dx,dy+drift_y),alpha_cut=46 if name=="stun" else 72)
            foreground_clear(frame)
            if name=="concentration_break" and step>=4:
                frame.paste(CLEAR,(20,18,28,31))
                if step==5:
                    frame.paste(CLEAR,(12,19,15,29))
                    frame.paste(CLEAR,(32,19,35,29))
            frames.append(frame)
        for frame in frames:
            assert frame.crop((23,14,30,19)).getbbox() is None
        write_ready(f"fx/{name}.png",frames,{"frame":[48,48],"ms":intervals})
        comparison(name,frames,intervals)


GROUND = ("fog", "silence", "grease", "ice", "web", "thorns", "roots", "fire")


def soft_floor_colors(name,color):
    """Keep texture highlights below the values used on faces and armour."""
    red,green,blue,alpha=color
    if not alpha:
        return CLEAR
    if name in ("ice","fog","web"):
        if name in ("fog","web"):
            intensity=round((red*.3+green*.5+blue*.2)*(.88 if name=="fog" else .80))
            red,green,blue=max(0,intensity-3),intensity,min(255,intensity+8)
        else:
            red,green,blue=round(red*.78),round(green*.79),round(blue*.84)
    return palette_color((red,green,blue))


def wrap_edges(image):
    """Blend the original over the opposite edges on a torus before pixel cleanup."""
    premul=image.convert("RGBa")
    side=image.width
    for axis in (0,1):
        src=premul.copy()
        for distance in range(4):
            blend=(.5,.34,.20,.09)[distance]
            for lane in range(side):
                a=(distance,lane) if axis==0 else (lane,distance)
                b=(side-1-distance,lane) if axis==0 else (lane,side-1-distance)
                pa,pb=src.getpixel(a),src.getpixel(b)
                premul.putpixel(a,tuple(round(u*(1-blend)+v*blend) for u,v in zip(pa,pb)))
                premul.putpixel(b,tuple(round(v*(1-blend)+u*blend) for u,v in zip(pa,pb)))
    return premul.convert("RGBA")


def match_perimeter(image, reference):
    for edge in ((0,0,32,2),(0,30,32,32),(0,0,2,32),(30,0,32,32)):
        image.paste(reference.crop(edge), edge[:2])


def ground_variants(atlas,name,index):
    cell=cel(atlas,3,3,index,8,despill_magenta=name!="silence")
    art=cell.crop(cell.getbbox())
    alternate=cel(atlas,3,3,8,8,despill_magenta=True) if name=="fog" else None
    if alternate:
        alternate=alternate.crop(alternate.getbbox())
    variants=[[],[],[]]
    for phase in range(4):
        for variant in range(3):
            source=alternate if alternate and variant==1 else art
            if name=="fog":
                x=source.width//9
                y=source.height//9
                source=source.crop((x,y,source.width-x,source.height-y))
            if name=="silence":
                source=source.resize((27,27),Image.Resampling.BOX)
                dst=Image.new("RGBA",(32,32))
                if variant==0:
                    dst.paste(source,(2,2))
                else:
                    # The quieter tiles use pieces of the same rune etching.
                    region=(2,2,15,25) if variant==1 else (10,18,25,26)
                    detail=source.crop(region)
                    if variant==2:
                        detail=detail.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                    dst.paste(detail,(9,5 if variant==1 else 13))
            else:
                move=(0,1,2,1)[phase] if name in ("fog","fire","grease") else 0
                source=source.resize((32,32),Image.Resampling.BOX)
                if variant==1 and name!="fog":
                    source=source.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
                if variant==2:
                    source=source.transpose(Image.Transpose.FLIP_TOP_BOTTOM)
                dst=ImageChops.offset(source, (variant*5+move)%32, (variant*7+move)%32)
                dst=wrap_edges(dst)
            channels=iter(dst.tobytes())
            threshold=36 if name=="web" else 100
            values=[]
            for r,g,b,a in zip(channels,channels,channels,channels):
                pixel=soft_floor_colors(name,(r,g,b,a)) if a>=threshold else CLEAR
                if pixel[3] and name=="silence" and variant:
                    pixel=palette_color((round(r*.63),round(g*.67),round(b*.73)))
                if pixel[3] and name not in ("fog","fire","grease") and phase==2 and not (name=="silence" and variant):
                    # A light pass on the illustrated texture, with edges kept identical.
                    pixel=soft_floor_colors(name,(min(255,r+9),min(255,g+9),min(255,b+9),a))
                values.append(pixel)
            dst.putdata(values)
            if variant:
                match_perimeter(dst,variants[0][phase])
            variants[variant].append(dst)
    return variants


def floor_comparison(name, variants, intervals):
    old=original(f"fx/{name}.png")
    boards=[]
    actors=[read_ready(f"heroes/{actor}.png")[0][0] for actor in ("fighter","wizard")]
    rng=Random(427137)
    pattern_map=[[rng.randrange(3) for x in range(6)] for y in range(6)]
    for i in range(4):
        canvas=Image.new("RGBA",(390,218),"#14121c")
        pen=ImageDraw.Draw(canvas)
        for side,title in enumerate(("Было","Новые рисунки, три варианта")):
            backdrop=floor((192,192))
            for y in range(6):
                for x in range(6):
                    pattern=pattern_map[y][x]
                    if name=="silence" and side:
                        pattern=0 if (x,y) in ((2,2),(4,3)) else 1+pattern%2
                    texture=old[i] if side==0 else variants[pattern][i]
                    backdrop.alpha_composite(texture,(x*32,y*32))
            backdrop.alpha_composite(actors[0],(62,54))
            backdrop.alpha_composite(actors[1],(116,115))
            canvas.alpha_composite(backdrop,(side*198,26))
            label(pen,(side*198+96,14),title,11,"#f0ece0","bold","mm")
        boards.append(canvas.convert("RGB"))
    base=PREVIEW/f"i6_floor_{name}"
    boards[2].save(base.with_suffix(".png"))
    boards[0].save(base.with_suffix(".gif"),save_all=True,append_images=boards[1:],
                   duration=intervals,loop=0,disposal=2)


def ground():
    atlas=Image.open(SOURCES/"ground.png")
    intervals=[92,103,109,115]
    for index,name in enumerate(GROUND):
        variants=ground_variants(atlas,name,index)
        for variant,frames in enumerate(variants):
            suffix=f"_{variant+1}" if variant else ""
            write_ready(f"fx/{name}{suffix}.png",frames,{"frame":[32,32],"ms":intervals})
        for i in range(4):
            for edge in ((0,0,32,1),(0,31,32,32),(0,0,1,32),(31,0,32,32)):
                assert len({v[i].crop(edge).tobytes() for v in variants})==1
        floor_comparison(name,variants,intervals)


WORLD = {
    "world_a": ("summon","teleport","death"),
    "world_b": ("dust","step","sea_foam"),
}


def world(group):
    names=WORLD[group]
    atlas=Image.open(SOURCES/f"{group}.png")
    for row,name in enumerate(names):
        side=48 if group=="world_a" else 32
        keys=[cel(atlas,3,3,row*3+i,5,key="green",keep_green=name=="sea_foam")
              for i in range(3)]
        if side==48:
            recipe=((0,21),(0,30),(1,44),(1,42),(2,39),(2,40),(2,41),(2,40))
            times=[37,45,60,64,66,74,82,96]
        else:
            recipe=((0,16),(0,23),(1,29),(2,28),(2,27),(2,26))
            times=[40,48,60,64,68,76]
        frames=[]
        for step,(phase,reach) in enumerate(recipe):
            art=keys[phase].crop(keys[phase].getbbox())
            w=round(reach*art.width/max(art.size))
            h=round(reach*art.height/max(art.size))
            offset=(0, min((side-h-2)//2, 7 if side==32 else (3 if name!="death" else 5)))
            frame=compose(art,(side,side),(w,h),offset,trim=False,alpha_cut=88)
            if name!="step" and step==len(recipe)-1:
                alpha=frame.getchannel("A").load()
                for y in range(1,side-1):
                    for x in range(1,side-1):
                        if alpha[x,y] and (x*3+y*5)%13<4:
                            frame.putpixel((x,y),CLEAR)
            frames.append(frame)
        write_ready(f"fx/{name}.png",frames,{"frame":[side,side],"ms":times})
        comparison(name,frames,times,actors=("wizard",),steps=(1,2,len(recipe)-2))


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("stage",nargs="?",default="fireball",choices=("fireball",*ELEMENTS,*STRIKES,*BODY,"ground",*WORLD))
    stage=parser.parse_args().stage
    if stage=="fireball":
        fireball()
    elif stage in ELEMENTS:
        elemental_group(stage)
    elif stage in STRIKES:
        strikes(stage)
    elif stage in BODY:
        body(stage)
    elif stage=="ground":
        ground()
    else:
        world(stage)


if __name__ == "__main__":
    main()
