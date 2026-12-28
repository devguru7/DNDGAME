"""Prepare authored chroma-key effects and compare them against the releases."""

from io import BytesIO
import subprocess

from PIL import Image, ImageDraw

from interface_gallery import floor
from interface_mockups import label
from tools.sprites import (
    NEAREST, PREVIEW, ROOT, read_ready, reduce_colors, spec, split_frames, write_ready,
)

BASELINE = "91d34fde00cf2d018c001e2aaaa58920d0d34447"
SOURCES = ROOT / "art_raw/concepts/i6"
CLEAR = (0, 0, 0, 0)


def original(path):
    raw = subprocess.check_output(["git", "show", f"{BASELINE}:art_ready/{path}"], cwd=ROOT)
    return split_frames(Image.open(BytesIO(raw)).convert("RGBA"), spec(path))


def cel(atlas, columns, rows, index, inset=0):
    """Pull one cell out of an even grid and remove the keyed backing."""
    x, y = index % columns, index // columns
    area = (x*atlas.width//columns+inset, y*atlas.height//rows+inset,
            (x+1)*atlas.width//columns-inset, (y+1)*atlas.height//rows-inset)
    crop = atlas.crop(area).convert("RGBA")
    pixels = []
    channels = iter(crop.tobytes())
    for red, green, blue, alpha in zip(channels, channels, channels, channels):
        keyed = red > 165 and blue > 125 and blue > green+42 and red > green+57
        pixels.append(CLEAR if keyed else (red, green, blue, alpha))
    crop.putdata(pixels)
    return crop


def compose(source, size, footprint, offset=(0, 0), trim=True):
    if trim:
        source = source.crop(source.getbbox())
    art = reduce_colors(source, footprint)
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


def comparison(name, new, intervals, actors=("fighter", "wizard"), scale=2):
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
    order = (1,2,3) if len(staged)>4 else (0,1,2)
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


if __name__ == "__main__":
    fireball()
