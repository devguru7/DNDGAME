"""Reduce drawn animal poses into two resting frames and three movement strips."""

import argparse
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import (BEAST_MOVES, FORMS, PETS, PREVIEW, NEAREST, READY, ROOT, fit, keep_body, read_ready,
                           remove_background, spec, stone, write_ready)
from fighter_motion import clamp_hand, in_canvas, lean
from motion_gallery import gallery


SCALE = {
    "hound":(28,21), "owl":(19,21), "raven":(20,18), "hawk":(21,20),
    "cat":(24,17), "rat":(17,12), "wolf":(29,23), "bear":(40,34),
    "steed_celestial":(40,39), "steed_fey":(40,39), "steed_fiend":(40,39),
    "zombie":(24,29), "skeleton":(23,29),
}


def travel(frame,dx=0,dy=0):
    moved = Image.new("RGBA",frame.size)
    moved.alpha_composite(frame,(dx,dy))
    return moved


def attack(actor,rest,step,load,strike,form=False):
    """Draw the drive, the contact silhouette and the recoil as separate keys."""
    bird = actor in ("owl","raven","hawk")
    heavy = actor.startswith("steed_") or actor in ("bear","zombie","skeleton")
    if form:
        # Match the shoulder-to-hip span of the standing form. The folded
        # legs still bring the silhouette lower without shrinking the animal.
        target_width = {"bear":40,"cat":24,"wolf":29}[actor]
        source = keep_body(load)
        body = source.crop(source.getbbox())
        height = round(body.height*target_width/body.width)
        resized = body.resize((target_width,height),NEAREST)
        load = Image.new("RGBA",load.size)
        load.alpha_composite(resized,((load.width-target_width)//2-1,load.height-height-1))
    if actor=="raven":
        strike=strike.copy()
        for point,color in (((18,31),"#8a8f9c"),((19,31),"#c3c7cf"),
                            ((20,32),"#8a8f9c"),((21,33),"#8a8f9c")):
            if strike.getpixel(point)[3]:
                ImageDraw.Draw(strike).point(point,fill=color)

    def move(pose,dx,dy):
        l,t,r,b = pose.getbbox()
        return travel(pose,max(1-l,min(dx,pose.width-1-r)),max(1-t,min(dy,pose.height-1-b)))

    rush = move(step,2,-4 if bird else -1)
    blow = move(strike,4 if heavy else 5,-3 if bird else 0)
    recoil = move(load,-3,-2 if bird else -1)
    return [rest,load,rush,blow,recoil,rest], [45,80,35,120,65,65] if heavy else [40,65,35,100,55,65]


def animal_key(part):
    """Ignore isolated gutter marks so they cannot set the size of the pose."""
    part = remove_background(part)
    pending = part.getchannel("A")
    largest,area = None,0
    while (bounds := pending.getbbox()) is not None:
        left,top,right,_ = bounds
        start = next((x,top) for x in range(left,right) if pending.getpixel((x,top)))
        ImageDraw.floodfill(pending,start,127)
        component = pending.point(lambda a: 255 if a==127 else 0)
        pending.paste(0,(0,0,*pending.size),component)
        pixels = component.histogram()[255]
        if pixels > area:
            largest,area = component,pixels
    if largest is None:
        raise ValueError("пустая поза в атласе")
    part.putalpha(largest)
    return part


def atlas_parts(source,row,count):
    # A pale cell border can otherwise affect the size of an isolated pose.
    pad_x,pad_y = max(2,source.width//200),max(2,source.height//(40*count))
    return [animal_key(source.crop((col*source.width//5+pad_x,row*source.height//count+pad_y,
                          (col+1)*source.width//5-pad_x,(row+1)*source.height//count-pad_y)))
            for col in range(5)]


def pack(name,move,poses,times,hit,heads=None):
    relative=f"{name}_{move}.png"
    if spec(relative).connected:
        poses=[keep_body(pose) for pose in poses]
    points = []
    for pose in poses:
        l,t,r,b = pose.getbbox()
        center = clamp_hand(pose,(r-3,(t+b)//2))
        if not pose.getpixel(tuple(center))[3]:
            center = list(next((x,y) for y in range(t,b) for x in range(l,r)
                               if pose.getpixel((x,y))[3]))
        points.append(center)
    notes={"frame":list(poses[0].size),"ms":times,"hit":hit,"hand":points}
    if heads is not None:
        notes["head"]=[list(point) for point in heads]
    write_ready(relative,poses,notes)
    return poses


def motions(folder,actor,source,row,count):
    name = f"{folder}/{actor}"
    size = spec(name+".png").size
    moving = spec(name+"_attack.png").size
    width,height = SCALE[actor]
    if actor=="cat" and folder=="forms":
        width,height = 28,23
    parts = atlas_parts(source,row,count)
    standing = fit(parts[0],size,(width,height),"feet")
    reach = standing.getbbox()[3]-standing.getbbox()[1]
    hip = size[1]-max(5,reach//4)
    companion = lean(standing,dy=-1,line=hip)
    write_ready(name+".png",[standing,companion])
    neutral,breath = [in_canvas(p,moving) for p in (standing,companion)]
    walk,loading,strike,down = [fit(part,moving,dimensions,"feet") for part,dimensions
                                in zip(parts[1:],((width+1,reach+1),(width+1,reach-2),
                                                 (width+7,reach+1),(width+4,max(5,reach//2+1))))]
    if actor == "raven":
        for pose,points in ((strike,((14,33),(15,33),(16,33),(18,37),(19,37))),
                            (down,((19,40),(20,39),(21,39),(24,42),(25,42)))):
            pen = ImageDraw.Draw(pose)
            for index,point in enumerate(points):
                if pose.getpixel(point)[3]:
                    pen.point(point,fill="#8a8f9c" if index in (1,4) else "#2c5f8a")
    middle = moving[1]-max(6,reach//3)
    frames = ROOT/"art_raw"/"frames"/f"{folder}_{actor}_motion"
    frames.mkdir(parents=True,exist_ok=True)
    for label,pose in zip(("stand","walk","load","strike","down"),(neutral,walk,loading,strike,down)):
        pose.save(frames/f"key_{label}.png")

    pack(name,"walk",[neutral,walk,lean(walk,dx=1,dy=1,line=middle),
                 breath,lean(walk,dx=-1,line=middle),walk],[75,80,60,75,80,60],0)
    blows,timing=attack(actor,neutral,walk,loading,strike,form=folder=="forms")
    pack(name,"attack",blows,timing,3)
    falling = down.rotate(-13,NEAREST,center=(down.width//2,down.height-8))
    pack(name,"fall",[neutral,loading,travel(falling,-1,-2),down,down],[65,100,70,150,190],3)
    gallery(folder,actor,BEAST_MOVES)


def roster():
    paths=[f"{folder}/{actor}" for folder,names in (("pets",PETS),("forms",FORMS)) for actor in names
           if (READY/f"{folder}/{actor}.png").is_file()]
    sheet = stone((7*56, (1+(len(paths)-1)//7)*3*56))
    for index,path in enumerate(paths):
        stand = read_ready(path+".png")[0][0]
        blows,script = read_ready(path+"_attack.png")
        fall = read_ready(path+"_fall.png")[0][-1]
        for row,image in enumerate((stand,blows[script["hit"]],fall)):
            x = (index%7)*56+(56-image.width)//2
            y = (index//7*3+row)*56+52-image.height
            sheet.alpha_composite(image,(x,y))
    sheet.save(PREVIEW/"companions_size.png")
    sheet.resize((sheet.width*2,sheet.height*2),NEAREST).save(PREVIEW/"companions.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder",choices=("pets","forms"))
    parser.add_argument("actor")
    parser.add_argument("atlas",type=Path)
    parser.add_argument("row",type=int)
    parser.add_argument("count",type=int)
    args=parser.parse_args()
    motions(args.folder,args.actor,Image.open(args.atlas).convert("RGBA"),args.row,args.count)
    roster()


if __name__=="__main__":
    main()
