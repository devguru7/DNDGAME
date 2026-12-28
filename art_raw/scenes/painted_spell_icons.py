"""Prepare spell pictograms from the original hand-painted atlases."""

import argparse

from PIL import Image, ImageDraw

from interface_mockups import label
from painted_fx import CLEAR, SOURCES, cel, compose, original
from tools.sprites import NEAREST, PREVIEW, ROOT, write_ready

MANIFEST=ROOT/"art_raw/specs/i6_spell_atlases.txt"
WONDER_REFINEMENTS={"animal_friendship":1, "zone_of_truth":2, "charm_person":3}
NATURAL_GREEN={
    "acid_arrow","acid_splash","barkskin","ensnare","entangle","expeditious_retreat","goodberry",
    "hunters_mark","lands_aid","protection_from_poison","ranger_healing","shillelagh","spike_growth",
    "stinking_cloud","trackless","wild_shape",
    "druidcraft","locate_animals_or_plants","plant_growth","speak_with_plants",
}


def groups():
    return {k:names for row in MANIFEST.read_text().splitlines()
            if row and not row.startswith("#") for k,*names in [row.split()]}


def layout(group):
    names=groups()[group]
    if group=="spells_08":
        return 3,3
    if group=="wonders_05":
        return 2,2
    return 4,(len(names)+3)//4


def icon_cell(atlas,columns,rows,cell,name,backing=False):
    art=cel(atlas,columns,rows,cell,6,key="green",keep_green=name in NATURAL_GREEN)
    if backing:
        # The refinements came on a separate burgundy swatch inside the green gutter.
        channels=iter(art.tobytes())
        art.putdata([CLEAR if r<163 and g<74 and r>g+15 and b>g+14 and b>r*.42
                     else (r,g,b,a) for r,g,b,a in zip(channels,channels,channels,channels)])
    art=art.crop(art.getbbox())
    ratio=min(14/art.width,14/art.height)
    footprint=(max(1,round(art.width*ratio)),max(1,round(art.height*ratio)))
    return compose(art,(16,16),footprint,trim=False,alpha_cut=112)


def make_group(group):
    atlas=Image.open(SOURCES/f"{group}.png")
    columns,rows=layout(group)
    names=groups()[group]
    refinements=Image.open(SOURCES/"wonders_refinements.png") if (
        set(names)&WONDER_REFINEMENTS.keys()) else None
    board=Image.new("RGBA",(columns*154,38+rows*70),"#14121c")
    d=ImageDraw.Draw(board)
    caption="Заклинания · старый / новый · справа в 1×" if group.startswith("spells_") else (
        "Чудеса · было пусто · справа в 1×")
    label(d,(15,18),caption,14,"#f0ece0","title")
    for index,name in enumerate(names):
        if name in WONDER_REFINEMENTS:
            icon=icon_cell(refinements,2,2,WONDER_REFINEMENTS[name],name,backing=True)
        else:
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


def make_controls():
    atlas=Image.open(SOURCES/"icon_conflicts.png")
    board=Image.new("RGBA",(310,95),"#14121c")
    d=ImageDraw.Draw(board)
    label(d,(12,14),"Отход и ускорение",14,"#f0ece0","title")
    for column,(name,index) in enumerate((("withdraw",0),("haste",3))):
        icon=icon_cell(atlas,2,2,index,name)
        path=f"interface/icons/{name}.png"
        write_ready(path,[icon])
        x=column*154+11
        d.rectangle((x,30,x+138,69),fill="#26242e")
        board.alpha_composite(original(path)[0].resize((32,32),NEAREST),(x+16,34))
        board.alpha_composite(icon.resize((32,32),NEAREST),(x+61,34))
        board.alpha_composite(icon,(x+108,42))
        label(d,(x+8,82),name,9,"#e8c08a","bold")
    board.save(PREVIEW/"i6_icon_conflicts.png")


if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("groups",nargs="+",choices=(*groups(),"controls"))
    for group in parser.parse_args().groups:
        if group=="controls":
            make_controls()
        else:
            make_group(group)
