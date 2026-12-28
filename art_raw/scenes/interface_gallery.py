"""Shared stone-floor staging for FX and dice demonstrations."""

from interface_mockups import label
from PIL import Image, ImageDraw

from tools.sprites import NEAREST, PREVIEW, read_ready


def timed(name, frames, ms, writer):
    writer(name,frames,{"frame":list(frames[0].size),"ms":list(ms)})


def floor(size):
    w,h=size
    board=Image.new("RGBA",size,"#26242e")
    stone=[read_ready(f"tiles/stone{variation}.png")[0][0] for variation in ("","_2","_3")]
    for y in range(0,h,16):
        for x in range(0,w,16):
            board.alpha_composite(stone[((x//16)*7+y//16*13)%3],(x,y))
    return board


def show(frames, ms, name, hero="wizard", size=(144,92), center=None, hold=340, scale=3, hero_at=None):
    scene=floor(size)
    actor=read_ready(f"heroes/{hero}.png")[0][0]
    scene.alpha_composite(actor,hero_at or (13,size[1]//2+2))
    center=center or (size[0]*2//3,size[1]//2+6)
    pictures=[]
    for frame in frames:
        view=scene.copy()
        view.alpha_composite(frame,(center[0]-frame.width//2,center[1]-frame.height//2))
        pictures.append(view.resize((view.width*scale,view.height*scale),NEAREST))
    pictures[0].save(PREVIEW/f"{name}.gif",save_all=True,append_images=pictures[1:],
                     duration=[*ms[:-1],ms[-1]+hold],loop=0,disposal=2)


def sheet(items,name,title,columns,cell):
    w,h=cell
    scene=Image.new("RGBA",(w*columns,42+(len(items)+columns-1)//columns*h),"#26242e")
    d=ImageDraw.Draw(scene)
    label(d,(14,20),title,17,"#f0ece0","title")
    for index,(caption,im) in enumerate(items):
        x,y=index%columns*w,index//columns*h+39
        d.rectangle((x+4,y+1,x+w-5,y+h-18),fill="#14121c")
        scene.alpha_composite(im,(x+(w-im.width)//2,y+(h-18-im.height)//2))
        label(d,(x+w//2,y+h-10),caption,9,"#f0ece0",anchor="mm")
    scene.save(PREVIEW/f"{name}.png")
