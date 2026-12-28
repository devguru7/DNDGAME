"""Reduce drawn portraits to the game's 32 px palette and show the change."""

from PIL import Image, ImageDraw

from interface_mockups import label
from painted_fx import SOURCES, cel, compose, original
from tools.sprites import NEAREST, PREVIEW, write_ready

GROUPS={
    "portraits_a":("fighter","paladin","wizard","warlock"),
    "portraits_b":("monk","sorcerer","barbarian","rogue"),
    "portraits_c":("priest","bard","druid","ranger"),
}


def main():
    preview=Image.new("RGBA",(604,385),"#14121c")
    d=ImageDraw.Draw(preview)
    label(d,(16,19),"Портреты · слева было, справа новый рисунок",15,"#f0ece0","title")
    for row,(group,actors) in enumerate(GROUPS.items()):
        atlas=Image.open(SOURCES/f"{group}.png")
        for column,name in enumerate(actors):
            image=cel(atlas,2,2,column,5,key="green",keep_green=name in ("druid","ranger"))
            image=image.crop(image.getbbox())
            ratio=min(30/image.width,30/image.height)
            icon=compose(image,(32,32),(round(image.width*ratio),round(image.height*ratio)),
                         trim=False,alpha_cut=138)
            path=f"interface/portraits/{name}.png"
            write_ready(path,[icon])
            earlier=original(path)[0]
            x,y=14+column*148,40+row*112
            d.rectangle((x,y,x+134,y+69),fill="#26242e")
            preview.alpha_composite(earlier.resize((64,64),NEAREST),(x+3,y+3))
            preview.alpha_composite(icon.resize((64,64),NEAREST),(x+68,y+3))
            label(d,(x+44,y+87),name,9,"#e8c08a","bold")
            preview.alpha_composite(icon,(x+3,y+73))
    preview.save(PREVIEW/"i6_portraits.png")


if __name__=="__main__":
    main()
