"""Assemble the lighthouse guard's moving poses and keep the ember visor intact."""

import argparse
import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, MONSTER_MOVES, NEAREST, PREVIEW, ROOT, fit, load_image, read_ready, show, stone, write_ready
from fighter_motion import clamp_hand, in_canvas, lean
from hero_previews import ANGLES
from motion_gallery import gallery
from repair_actions import clean_islands


FRAMES = ROOT / "art_raw" / "frames" / "guard_motion"


def pack(name, poses, ms, hit):
    FRAMES.mkdir(parents=True, exist_ok=True)
    for index, (frame, _, _) in enumerate(poses):
        frame.save(FRAMES / f"{name}_{index+1}.png")
    write_ready(f"monsters/guard_{name}.png", [pose[0] for pose in poses], {
        "frame": [48, 48], "ms": ms, "hit": hit,
        "hand": [clamp_hand(frame, hand) for frame, _, hand in poses],
        "head": [list(head) if head is not None else None for _, head, _ in poses],
    })


def shift_upper(pose, dx=0, dy=0, line=34):
    image, head, hand = pose
    shifted = lean(image, dx, dy, line)
    return (shifted, None if head is None else (head[0]+dx,head[1]+dy),
            (hand[0]+dx,hand[1]+dy) if hand[1] < line else hand)


def idle():
    stance, _ = read_ready("monsters/guard.png")
    still, feet = [(in_canvas(frame), (25,23), (30,32)) for frame in stance]
    pack("idle",[still,shift_upper(still,dy=1),feet,shift_upper(feet,dy=-1)],
         [180,170,200,170],0)


KEY_POINTS = {
    "step": [((25,24),(30,34)), ((25,25),(29,35)), ((25,24),(30,34))],
    "wind": [((25,24),(30,35)), ((26,24),(15,29)), ((26,23),(15,24))],
    "slash": [((27,26),(16,27)), ((25,24),(38,28)), ((28,26),(37,39))],
    "rise": [((29,25),(13,34)), ((23,23),(35,22)), ((26,25),(36,24))],
    "leap": [((28,29),(32,38)), ((27,26),(33,32)), ((29,28),(34,36))],
    "recoil": [(None,(31,28)), ((28,26),(33,35)), ((26,24),(32,32))],
    "fall": [((28,30),(31,40)), (None,(36,41)), (None,(37,44))],
}


def key(move, index):
    frame = load_image(FRAMES / f"key_{move}_{index}.png")
    head, hand = KEY_POINTS[move][index-1]
    if head is None:
        if move == "fall" and index == 2:
            frame.putpixel((41,43), EMPTY)
            frame.putpixel((41,44), EMPTY)
        return frame, head, hand
    standing = read_ready("monsters/guard.png")[0][0]
    x, y = head
    # Keep the exact crenellations, helmet rim, and ember visor across the round.
    frame.paste(EMPTY, (x-4,y-6,x+4,y+1))
    patch = standing.crop((13,2,21,10))
    frame.alpha_composite(patch, (x-4,y-6))
    return frame,head,hand


def key_row(name):
    return [key(name, index) for index in range(1,4)]


def move_full(pose, dx, dy):
    image, head, hand = pose
    canvas = Image.new("RGBA", image.size)
    canvas.alpha_composite(image,(dx,dy))
    return (canvas, None if head is None else (head[0]+dx,head[1]+dy), (hand[0]+dx,hand[1]+dy))


def raised_hand(pose, dy):
    base, head, (x,y) = pose
    frame = base.copy()
    glove = frame.crop((x-2,y-2,x+3,y+3))
    frame.paste(EMPTY,(x-2,y-2,x+1,y+3))
    frame.alpha_composite(glove,(x-2,y-2+dy))
    return frame,head,(x,y+dy)


def walk_and_attack():
    lead, passing, follow = key_row("step")
    pack("walk",[lead,shift_upper(lead,dy=1),passing,
                 follow,shift_upper(follow,dy=1),shift_upper(passing,dx=1)],
                [80,60,70,80,60,70],0)
    low, up, ready = key_row("wind")
    pack("windup",[low,up,raised_hand(ready,-1),raised_hand(ready,1)],
                  [110,130,80,80],2)
    prep, left, finish = key_row("slash")
    pack("left",[low,prep,shift_upper(prep,1),shift_upper(left,-2,1,37),
                 left,finish,shift_upper(low,1,1)], [30,60,20,30,90,60,60],4)
    load, right, raised = key_row("rise")
    pack("right",[low,shift_upper(load,-2,1),load,shift_upper(right,-2,1,35),
                  right,raised,shift_upper(low,1,-1)], [30,60,20,30,90,60,60],4)


def leap_and_react():
    crouch, air, land = key_row("leap")
    pack("leap",[crouch,move_full(shift_upper(crouch,dx=1,dy=-1),0,-3),move_full(air,2,-7),
                 move_full(land,1,-3),land],[90,60,100,70,120],4)
    first, second, _ = key_row("recoil")
    pack("hit",[first,second],[90,130],0)
    knee, low, lay = key_row("fall")
    pack("fall",[knee,shift_upper(knee,1,2,38),low,move_full(lay,0,-1),lay],
                [80,60,70,100,200],3)


def overhead():
    profile=json.loads((FRAMES/"over_keys.json").read_text())
    atlas=load_image(ROOT/"art_raw"/"concepts"/"guard_raised_over_grid.png")
    still=read_ready("monsters/guard.png")[0][0]
    helmet=still.crop((13,2,22,11))
    keys=[]
    for i,item in enumerate(profile):
        source=atlas.crop((i*atlas.width//3,0,(i+1)*atlas.width//3,atlas.height))
        frame=fit(source,(48,48),(42,item["height"]),"feet")
        mask=Image.new("1",frame.size)
        ImageDraw.Draw(mask).polygon([tuple(xy) for xy in item["clear"]],fill=1)
        frame.paste(EMPTY,(0,0,*frame.size),mask)
        x,y=item["head"]
        frame.alpha_composite(helmet,(x-5,y-6))
        clean_islands(frame)
        frame.save(FRAMES/f"key_over_{i+1}.png")
        keys.append((frame,item["head"],item["hand"]))
    raised,passing,impact=keys
    ready=(in_canvas(still),(26,24),(30,32))
    poses=[ready,raised,shift_upper(raised,0,1),passing,impact,
           shift_upper(impact,-1,1,line=37),ready]
    pack("over",poses,[35,80,20,35,120,75,60],4)
    gallery("monsters","guard",MONSTER_MOVES["guard"])
    show(argparse.Namespace(body="monsters/guard_over.png",weapon="weapons/mace.png",
                           effect="swings/mace_over.png",reverse_sweep=False,angles=ANGLES["over"]))
    board=stone((7*48,48))
    for i,(pose,_,_) in enumerate(poses):
        board.alpha_composite(pose,(48*i,0))
    board.resize((board.width*3,board.height*3),NEAREST).save(PREVIEW/"guard_raised_over.png")


if __name__ == "__main__":
    action = sys.argv[1] if len(sys.argv) > 1 else "idle"
    {"idle": idle, "attacks": walk_and_attack, "reactions": leap_and_react, "overhead":overhead}[action]()
