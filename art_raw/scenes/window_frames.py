"""Leather-and-brass window frames with a fixed ten-pixel stretch margin."""

from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PANEL_IDS, PREVIEW, ROOT, stone, write_ready


RIM = 10
SIZE = 48
INK = "#14121c"
SHADOW = "#26242e"
LEATHER = "#4a2c22"
BRASS = "#b98a54"
IRON = "#5b6070"

# Outer leather, corner plate, inlay, and mount shape.
SKINS = {
    "book": (LEATHER,BRASS,"#e8c08a","diamond"),
    "ring": ("#16324f",IRON,"#aadceb","ring"),
    "hold": ("#2f5d3a",BRASS,"#5ac878","clamp"),
    "notes": (LEATHER,BRASS,"#e8c08a","strings"),
    "trace": ("#5a2f7a",IRON,"#d278dc","diamond"),
    "memory": ("#3a3a4a",IRON,"#d278dc","pair"),
    "beat": ("#7a1f2b",BRASS,"#e8823a","pair"),
    "spot": ("#2f5d3a",IRON,"#5ac878","ring"),
    "balance": (LEATHER,BRASS,"#f0c850","clamp"),
    "mash": ("#7a1f2b",IRON,"#c4463e","clamp"),
    "dodge": ("#16324f","#8a8f9c","#aadceb","chevron"),
    "choose": ("#2f5d3a",BRASS,"#e8c08a","pair"),
    "sweet": (LEATHER,BRASS,"#f0c850","diamond"),
    "voice": ("#3a3a4a",IRON,"#f0ece0","fan"),
    "arrange": (LEATHER,IRON,"#e8c08a","pair"),
    "fate": ("#16324f",BRASS,"#f0c850","diamond"),
}
def build(name,alternate):
    base,metal,bright,mount=SKINS[name]
    art=Image.new("RGBA",(SIZE,SIZE))
    pen=ImageDraw.Draw(art)
    pen.polygon([(1,4),(4,1),(43,1),(46,4),(46,43),(43,46),(4,46),(1,43)],
                fill=INK)
    pen.rectangle((4,3,43,44),fill=base)
    pen.rectangle((3,5,44,42),fill=base)
    pen.rectangle((6,6,41,41),fill="#e8c08a" if name=="book" else SHADOW)
    pen.line((7,7,40,7),fill="#f4d7b0" if name=="book" else "#3a3a4a")
    pen.line((7,8,7,39),fill="#f4d7b0" if name=="book" else "#3a3a4a")
    pen.line((7,40,40,40),fill=BRASS if name=="book" else INK)
    pen.line((40,8,40,39),fill=BRASS if name=="book" else INK)
    pen.line((9,3,38,3),fill=metal)
    pen.line((3,9,3,38),fill=metal)
    pen.line((9,44,38,44),fill=SHADOW)
    pen.line((44,9,44,38),fill=SHADOW)
    pen.line((9,5,38,5),fill=BRASS if name=="book" else INK)
    pen.line((5,9,5,38),fill=INK)
    if name=="notes":
        pen.line((9,4,38,4),fill="#855c38")
        pen.line((9,42,38,42),fill=BRASS)
    elif name=="dodge":
        pen.line((9,5,38,5),fill="#2c5f8a")
        pen.line((42,9,42,38),fill="#2c5f8a")
    corner=Image.new("RGBA",(RIM,RIM))
    p=ImageDraw.Draw(corner)
    p.polygon([(1,5),(5,1),(9,1),(9,4),(6,6),(4,9),(1,9)],fill=metal,outline=INK)
    p.line([(2,7),(2,6),(6,2),(8,2)],fill=BRASS if metal==IRON else "#e8c08a")
    if mount=="diamond":
        p.polygon([(5,3),(7,5),(5,7),(3,5)],fill=INK)
        p.point((5,5),fill=bright)
        if alternate:
            p.point((6,5),fill=bright)
    elif mount=="ring":
        p.ellipse((3,3,7,7),outline=INK,width=1)
        p.point((5,4),fill=bright)
    elif mount=="clamp":
        p.line([(4,6),(6,4),(8,4)],fill=INK,width=2)
        p.line((5,5,7,4),fill=bright)
    elif mount=="fan":
        p.line([(3,7),(7,3)],fill=INK,width=2)
        p.line((4,6,6,4),fill=bright)
    elif mount=="strings":
        p.line((3,7,8,3),fill=INK,width=2)
        p.line((4,6,4,4),fill=bright)
        p.line((6,5,6,3),fill=bright)
        p.point((8,3),fill=bright)
    elif mount=="chevron":
        p.line([(3,7),(4,4),(7,3)],fill="#16324f",width=2)
        p.line([(4,8),(5,5),(8,4)],fill=bright)
    else:
        p.point([(4,6),(6,4)],fill=bright)
    if alternate:
        p.point((4,8),fill=bright)
    for point,flip in (((0,0),None),((SIZE-RIM,0),Image.Transpose.FLIP_LEFT_RIGHT),
                       ((0,SIZE-RIM),Image.Transpose.FLIP_TOP_BOTTOM),
                       ((SIZE-RIM,SIZE-RIM),Image.Transpose.ROTATE_180)):
        art.alpha_composite(corner if flip is None else corner.transpose(flip),point)
    return art


def stretch(art,size):
    out=Image.new("RGBA",size)
    source=(0,RIM,SIZE-RIM,SIZE)
    for row,dst_y in enumerate((0,RIM,size[1]-RIM)):
        for col,dst_x in enumerate((0,RIM,size[0]-RIM)):
            patch=art.crop((source[col],source[row],source[col+1],source[row+1]))
            width=size[0]-2*RIM if col==1 else RIM
            height=size[1]-2*RIM if row==1 else RIM
            out.alpha_composite(patch.resize((width,height),NEAREST),(dst_x,dst_y))
    return out


def main():
    source=ROOT/"art_raw"/"concepts"/"ui"
    source.mkdir(exist_ok=True)
    board=stone((4*142,4*77))
    for i,name in enumerate(PANEL_IDS):
        primary,alternate=build(name,False),build(name,True)
        primary.save(source/f"{name}_1.png")
        alternate.save(source/f"{name}_2.png")
        write_ready(f"ui/{name}.png",[primary])
        view=stretch(primary,(130,65))
        for x,y in ((0,0),(1,0),(0,1),(1,1)):
            original=(x*(SIZE-RIM),y*(SIZE-RIM))
            shown=(x*(view.width-RIM),y*(view.height-RIM))
            a=primary.crop((*original,original[0]+RIM,original[1]+RIM))
            b=view.crop((*shown,shown[0]+RIM,shown[1]+RIM))
            assert a.tobytes()==b.tobytes()
        board.alpha_composite(view,(i%4*142+6,i//4*77+6))
    board.save(PREVIEW/"window_frames_size.png")
    board.resize((board.width*2,board.height*2),NEAREST).save(PREVIEW/"window_frames.png")


if __name__=="__main__":
    main()
