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


def cool_mask(portrait):
    """Put the cool bone tones back after quantizing the warm lantern source."""
    shades = {
        "e8c08a":"c3c7cf", "f4d7b0":"f0ece0", "b98a54":"8a8f9c",
        "855c38":"5b6070", "4a2c22":"3a3a4a",
    }
    # The hand-touched spans trace the half-mask and stop before the exposed cheek.
    for y,left,right in ((1,19,19),(2,19,20),(3,19,21),(4,20,22),(5,20,23),
                         (6,20,23),(7,21,24),(8,21,24),(9,22,24),(10,22,24),
                         (11,22,23),(12,22,22)):
        for x in range(left,right+1):
            pixel=portrait.getpixel((x,y))
            color=shades.get(bytes(pixel[:3]).hex())
            if pixel[3] and color:
                portrait.putpixel((x,y),(*bytes.fromhex(color),255))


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
            if name=="warlock":
                cool_mask(icon)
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
