"""Prepare spell pictograms from the original hand-painted atlases."""

import argparse

from PIL import Image, ImageDraw

from interface_mockups import label
from painted_fx import SOURCES, cel, compose, original
from tools.sprites import NEAREST, PREVIEW, ROOT, write_ready

MANIFEST=ROOT/"art_raw/specs/i6_spell_atlases.txt"
NATURAL_GREEN={
    "acid_arrow","acid_splash","barkskin","ensnare","entangle","expeditious_retreat","goodberry",
    "hunters_mark","lands_aid","protection_from_poison","ranger_healing","shillelagh","spike_growth",
    "stinking_cloud","trackless","wild_shape",
}


def groups():
    return {k:names for row in MANIFEST.read_text().splitlines()
            if row and not row.startswith("#") for k,*names in [row.split()]}


def layout(group):
    names=groups()[group]
    return (3,3) if group=="spells_08" else (4,(len(names)+3)//4)


def icon_cell(atlas,columns,rows,cell,name):
    art=cel(atlas,columns,rows,cell,6,key="green",keep_green=name in NATURAL_GREEN)
    art=art.crop(art.getbbox())
    ratio=min(14/art.width,14/art.height)
    footprint=(max(1,round(art.width*ratio)),max(1,round(art.height*ratio)))
    return compose(art,(16,16),footprint,trim=False,alpha_cut=112)


def make_group(group):
    atlas=Image.open(SOURCES/f"{group}.png")
    columns,rows=layout(group)
    names=groups()[group]
    board=Image.new("RGBA",(columns*154,38+rows*70),"#14121c")
    d=ImageDraw.Draw(board)
    label(d,(15,18),"Заклинания · старый / новый · справа в 1×",14,"#f0ece0","title")
    for index,name in enumerate(names):
        icon=icon_cell(atlas,columns,rows,index,name)
        path=f"interface/spells/{name}.png"
        write_ready(path,[icon])
        x,y=index%columns*154+7,index//columns*70+39
        d.rectangle((x,y,x+141,y+42),fill="#26242e")
        if group.startswith("spells_"):
            board.alpha_composite(original(path)[0].resize((32,32),NEAREST),(x+16,y+5))
        board.alpha_composite(icon.resize((32,32),NEAREST),(x+61,y+5))
        board.alpha_composite(icon,(x+108,y+13))
        label(d,(x+8,y+53),name,8,"#e8c08a","bold")
    board.save(PREVIEW/f"i6_{group}.png")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("groups",nargs="+",choices=tuple(groups()))
    for group in parser.parse_args().groups:
        make_group(group)
