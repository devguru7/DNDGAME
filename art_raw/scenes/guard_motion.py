"""Assemble the lighthouse guard's moving poses and keep the ember visor intact."""

from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, ROOT, load_image, read_ready, write_ready
from fighter_motion import clamp_hand, in_canvas, lean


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


if __name__ == "__main__":
    action = sys.argv[1] if len(sys.argv) > 1 else "idle"
    {"idle": idle, "attacks": walk_and_attack, "reactions": leap_and_react}[action]()
