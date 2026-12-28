"""Replace affected poses with drawn in-betweens and keep native head dimensions."""

import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, ROOT, load_image, native_crown, read_ready, write_ready
from fighter_motion import clamp_hand

RAW = ROOT / "art_raw" / "frames"
KEY = RAW / "repair_keys"
OUT = RAW / "action_repair"
SOURCE_CROPS = {"fighter": [14,2,24,11], "rogue": [13,2,25,13]}


def source(actor, move, index):
    if actor == "fighter" and move == "left":
        return load_image(RAW / f"fighter_lit_left_{index}.png")
    return load_image(RAW / f"{actor}_motion" / f"{move}_{index+1}.png")


def picture(key):
    return load_image(KEY / (key + ".png"))


def retouch_wrist(frame, hand, motion):
    """Use the wrist's existing highlight as a short smear towards motion."""
    x,y = hand
    stroke = frame.getpixel((x,y))
    if not stroke[3]:
        x,y = clamp_hand(frame,hand)
        stroke = frame.getpixel((x,y))
    pen = ImageDraw.Draw(frame)
    dx,dy = motion
    pen.line((x,y,x+dx,y+dy),fill=stroke)
    pen.point((x+dx,y+dy+1),fill=(20,18,28,255))
    return (x+dx,y+dy)


def native_cap(frame, stance, actor, pos, erase=None):
    x,y,turn = pos
    piece = native_crown(stance, SOURCE_CROPS[actor], turn)
    if erase:
        frame.paste(EMPTY,erase)
    frame.alpha_composite(piece,(x,y))


def clean_islands(frame):
    cells = {(x,y) for y in range(48) for x in range(48) if frame.getpixel((x,y))[3]}
    groups = []
    while cells:
        start = cells.pop()
        neighbors = [start]
        group = [start]
        while neighbors:
            x,y = neighbors.pop()
            touching = {(x+i,y+j) for i in (-1,0,1) for j in (-1,0,1)} & cells
            cells -= touching
            group.extend(touching)
            neighbors.extend(touching)
        groups.append(group)
    groups.sort(key=len, reverse=True)
    if not groups:
        return
    body = groups[0]
    for group in groups[1:]:
        distance, start, end = min(((ax-bx)**2+(ay-by)**2, (ax,ay),(bx,by))
                                   for ax,ay in body for bx,by in group)
        if distance <= 16 and len(group) >= 5:
            # Bridge a narrow seam at the neck or wrist left by the masked cut.
            seam = Image.new("1",frame.size)
            ImageDraw.Draw(seam).line((start,end),fill=1)
            for y in range(min(start[1],end[1]),max(start[1],end[1])+1):
                for x in range(min(start[0],end[0]),max(start[0],end[0])+1):
                    if seam.getpixel((x,y)) and not frame.getpixel((x,y))[3]:
                        frame.putpixel((x,y),(20,18,28,255))
            body.extend(group)
        elif len(group) <= 8:
            for xy in group:
                frame.putpixel(xy,EMPTY)


# Each entry specifies a drawn replacement if needed, the original head stamp
# position and tilt, the old helmet/hood region to clear, and a new hand point.
CROWN_REPAIRS = {
    ("fighter","fall"): [
        (None,(26,23,0),None,None),
        (None,(23,25,-18),(24,24,37,36),None),
        (None,(24,27,-18),(23,26,38,37),None),
        (None,(29,34,-68),(29,33,40,44),None),
        (None,(29,35,-68),(29,34,40,45),None),
    ],
    ("fighter","roll"): [
        (None,(24,28,-25),(24,26,37,38),(31,40)),
        ("fighter_bridge_4",(25,28,-40),(24,28,37,41),(32,43)),
        ("fighter_bridge_5",(23,34,-117),(23,36,37,47),(30,39)),
        ("fighter_bridge_6",(23,23,-12),(23,23,34,34),(32,37)),
        (None,(27,23,0),None,None),
    ],
    ("rogue","hit"): [
        (None,(14,17,19),(14,18,27,33),None),
        (None,(23,21,0),(21,20,36,32),None),
    ],
    ("rogue","fall"): [
        (None,(22,24,0),(20,23,35,35),None),
        (None,(23,26,0),(21,25,36,38),None),
        (None,(22,29,-19),(22,29,36,41),None),
        ("rogue_bridge_6",(24,32,-65),(24,31,41,46),(28,43)),
        ("rogue_bridge_6",(24,33,-65),(24,31,41,46),(28,44)),
    ],
    ("rogue","roll"): [
        ("rogue_bridge_4",(22,23,-17),(22,23,37,38),(29,40)),
        ("rogue_bridge_4",(22,25,-46),(22,23,37,39),(28,41)),
        ("rogue_bridge_5",(13,32,-117),(12,32,27,47),(27,36)),
        ("rogue_bridge_5",(16,29,-157),(10,30,26,46),(28,37)),
        (None,(22,22,0),(20,21,35,34),None),
    ],
    ("rogue","over"): [
        (None,(21,18,0),None,None),
        (None,(22,15,0),(21,15,35,26),None),
        (None,(23,16,0),(22,16,36,27),None),
        ("rogue_bridge_1",(17,18,0),(16,18,30,29),(30,27)),
        (None,(23,22,0),(21,22,36,33),None),
        (None,(21,20,0),(19,20,33,31),None),
        (None,(20,20,0),(18,20,33,31),None),
    ],
}

BRIDGES = {
    ("fighter","left"): (3,"fighter_bridge_2",(32,29),(25,24),(1,0)),
    ("fighter","right"): (3,"fighter_bridge_2",(32,29),(25,24),(1,-1)),
    ("fighter","over"): (3,"fighter_bridge_1",(34,24),(26,24),(1,1)),
    ("rogue","left"): (3,"rogue_bridge_2",(32,34),(24,24),(2,0)),
    ("rogue","right"): (3,"rogue_bridge_3",(32,28),(23,24),(1,-1)),
}


def repair_melee():
    checks = {}
    for actor,move in list(CROWN_REPAIRS) + list(BRIDGES) + [("fighter","thrust"),("rogue","thrust")]:
        relative = f"heroes/{actor}_{move}.png"
        frames, info = read_ready(relative)
        stance = read_ready(f"heroes/{actor}.png")[0][0]
        size_profile = checks.setdefault(actor,{"crop":SOURCE_CROPS[actor],"motions":{}})
        measured = [None] * len(frames)
        images = [source(actor,move,i) for i in range(len(frames))]
        if (actor,move) in CROWN_REPAIRS:
            for i,(new,cap,erase,hand) in enumerate(CROWN_REPAIRS[actor,move]):
                if new:
                    images[i] = picture(new)
                if actor=="rogue" and move=="roll" and i==3:
                    rotated = images[i].rotate(35,resample=Image.Resampling.NEAREST,
                                                 center=(24,36))
                    images[i] = Image.new("RGBA",rotated.size)
                    images[i].alpha_composite(rotated,(0,-2))
                native_cap(images[i],stance,actor,cap,erase)
                measured[i] = list(cap)
                if hand:
                    info["hand"][i] = list(hand)
                if info["head"][i] is not None:
                    info["head"][i] = [cap[0]+(4 if actor=="fighter" else 5),cap[1]+6]
        if (actor,move) in BRIDGES:
            i,key,hand,head,smear = BRIDGES[actor,move]
            images[i] = picture(key)
            foot = source(actor,move,info["hit"]).crop((22,43,38,47))
            images[i].paste(EMPTY,(22,43,38,47))
            images[i].alpha_composite(foot,(22,43))
            hand = retouch_wrist(images[i],hand,smear)
            info["hand"][i] = list(hand)
            info["head"][i] = list(head)
        if actor=="rogue" and move=="over":
            foot = source(actor,move,4).crop((22,43,38,47))
            images[3].paste(EMPTY,(22,43,38,47))
            images[3].alpha_composite(foot,(22,43))
            info["hand"][3] = list(retouch_wrist(images[3],info["hand"][3],(1,1)))
        if move=="thrust":
            images[2] = images[1].copy()
            # The elbow starts to travel, but full reach is reserved for frame three.
            lx,ly = info["hand"][1]
            upper = images[2].crop((lx-3,ly-3,lx+2,ly+3))
            images[2].alpha_composite(upper,(lx-1,ly-3))
            info["hand"][2] = [lx+2,ly]
            info["head"][2] = info["head"][1]
        for i,frame in enumerate(images):
            clean_islands(frame)
            info["hand"][i] = clamp_hand(frame,info["hand"][i])
            frame.save(OUT / f"{actor}_{move}_{i+1}.png")
        write_ready(relative,images,info)
        if any(sample is not None for sample in measured):
            size_profile["motions"][move] = measured
    (RAW / "head_sizes.json").write_text(json.dumps(checks,indent=2)+"\n")


if __name__ == "__main__":
    OUT.mkdir(parents=True,exist_ok=True)
    repair_melee()
