"""Prepare authored chroma-key effects and compare them against the releases."""

import argparse
from io import BytesIO
import subprocess

from PIL import Image, ImageDraw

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


def cel(atlas, columns, rows, index, inset=0, key="magenta", keep_green=False):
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


def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("stage",nargs="?",default="fireball",choices=("fireball",*ELEMENTS,*STRIKES,*BODY))
    stage=parser.parse_args().stage
    if stage=="fireball":
        fireball()
    elif stage in ELEMENTS:
        elemental_group(stage)
    elif stage in STRIKES:
        strikes(stage)
    else:
        body(stage)


if __name__ == "__main__":
    main()
