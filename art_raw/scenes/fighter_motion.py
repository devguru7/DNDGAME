"""Assemble the fighter's hand-edited in-between frames from accepted poses."""

from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, ROOT, load_image, read_ready, write_ready


FRAMES = ROOT / "art_raw" / "frames" / "fighter_motion"
HANDS = {
    "idle": [[32, 31], [32, 30], [32, 31], [32, 32]],
}
HEADS = {
    "idle": [[26, 24], [26, 23], [26, 24], [26, 25]],
}


def in_canvas(sprite, size=(48,48)):
    canvas = Image.new("RGBA",size)
    canvas.alpha_composite(sprite, ((size[0]-sprite.width)//2, size[1]-1-sprite.getbbox()[3]))
    return canvas


def lean(frame, dx=0, dy=0, line=33):
    """Move the armored trunk as one shape while the legs keep their anchor."""
    top = frame.crop((0, 0, frame.width, line))
    moved = frame.copy()
    moved.paste(EMPTY, (0, 0, frame.width, line))
    moved.alpha_composite(top, (dx, dy))
    if dy < 0:
        bridge = frame.crop((0, line-1, frame.width, line))
        for row in range(line + dy, line):
            moved.alpha_composite(bridge, (dx, row))
    return moved


def pack(name, images, ms, hit):
    FRAMES.mkdir(parents=True, exist_ok=True)
    for index, image in enumerate(images):
        image.save(FRAMES / f"{name}_{index+1}.png")
    write_ready(f"heroes/fighter_{name}.png", images, {
        "frame": [48, 48], "ms": ms, "hit": hit,
        "hand": HANDS[name], "head": HEADS[name],
    })


def idle():
    stance, _ = read_ready("heroes/fighter.png")
    first, second = map(in_canvas, stance)
    pack("idle", [first, lean(first, dy=-1), second, lean(second, dy=1)], [180, 150, 180, 150], 0)


# These centers were picked on the reduced key poses, after checking helmet and fist pixels.
KEY_POINTS = {
    "step": [((27,24),(34,32)), ((26,25),(33,34)), ((28,24),(33,32))],
    "block": [((26,24),(32,29)), ((27,25),(31,27)), ((27,26),(33,30))],

    "rise": [((29,26),(34,35)), ((25,24),(35,26)), ((25,22),(36,21))],
    "chop": [((25,22),(20,15)), ((31,28),(32,37)), ((31,28),(32,35))],
    "thrust": [((26,26),(32,32)), ((29,27),(38,30)), ((25,25),(33,32))],
    "recoil": [(None,(30,24)), ((28,26),(33,35)), ((27,24),(33,31))],
    "fall": [((30,29),(33,38)), (None,(36,42)), (None,(34,45))],
    "roll": [(None,(31,40)), (None,(28,40)), ((31,29),(34,39))],
}


def clamp_hand(pose, hand):
    x, y = hand
    possible = [(i, j) for j in range(max(0, y-3), min(pose.height, y+4))
                for i in range(max(0, x-3), min(pose.width, x+4)) if pose.getpixel((i,j))[3]]
    if not possible:
        return list(hand)
    return list(min(possible, key=lambda point: (point[0]-x)**2 + (point[1]-y)**2))


def key(move, number):
    frame = load_image(FRAMES / f"key_{move}_{number}.png")
    center, hand = KEY_POINTS[move][number-1]
    if center is None:
        return frame, center, hand
    reference = read_ready("heroes/fighter.png")[0][0]
    sx, sy = center
    contour = [(17,20),(16,21),(15,22),(15,23),(14,23),(14,22),(15,22),(16,23),(17,24)]
    # Erase just the old cap and visor, leaving the adjacent pauldron and raised gauntlet.
    for y in range(sy-6, sy+2):
        left = sx-5 if y < sy-2 else sx-6
        for x in range(left, sx+7):
            if frame.getpixel((x,y))[3] and x > sx-8:
                frame.putpixel((x,y), EMPTY)
    for y,(left,right) in enumerate(contour,2):
        for x in range(left,right):
            pixel = reference.getpixel((x,y))
            if pixel[3]:
                frame.putpixel((sx+x-18,sy+y-8),pixel)
    # Exact clasp colors from the stance remain legible against the cuirass.
    for x,y in ((17,11),(20,11),(21,11),(17,12),(20,12)):
        px, py = sx+x-18, sy+y-8
        if frame.getpixel((px,py))[3]:
            frame.putpixel((px,py),reference.getpixel((x,y)))
    if move == "fall" and number == 1:
        frame.putpixel((24,26), EMPTY)
    return frame, center, hand


def pivot_pose(pose, dx=0, dy=0, line=34, smear=None):
    base, center, hand = pose
    frame = lean(base, dx, dy, line)
    if smear is not None:
        left, top, right, bottom = smear
        stroke = frame.crop((left,top,right,bottom)).resize((right-left+2,bottom-top),Image.Resampling.NEAREST)
        frame.alpha_composite(stroke,(left-2,top))
    new_head = None if center is None else (center[0]+dx,center[1]+dy)
    new_hand = (hand[0]+dx,hand[1]+dy) if hand[1] < line else hand
    return frame,new_head,new_hand


def finish_poses(name, poses, ms, hit):
    HANDS[name] = [clamp_hand(frame, hand) for frame, _, hand in poses]
    HEADS[name] = [list(head) if head is not None else None for _, head, _ in poses]
    pack(name, [frame for frame, _, _ in poses], ms, hit)


def alternate_attacks():
    still = (in_canvas(read_ready("heroes/fighter.png")[0][0]), (26,24), (32,31))
    ready = key("rise",1)
    rise = key("rise",2)
    high = key("rise",3)
    finish_poses("right", [still, pivot_pose(ready,-2,1), ready,
                          pivot_pose(rise,-1,1,35,smear=(32,24,37,27)),
                          rise, high, pivot_pose(high,-1,1)], [20,50,20,30,100,60,60], 4)
    raise_arm = key("chop",1)
    chop = key("chop",2)
    follow = key("chop",3)
    finish_poses("over", [still, raise_arm, pivot_pose(raise_arm,1,1),
                         pivot_pose(chop,-2,-2,39,smear=(28,35,35,38)), chop,
                         follow, pivot_pose(still,0,1)], [20,50,20,30,110,70,60], 4)
    low = key("thrust",1)
    lunge = key("thrust",2)
    release = key("thrust",3)
    finish_poses("thrust", [still, pivot_pose(low,-2,1), pivot_pose(lunge,-3,0,35),
                           lunge, pivot_pose(release,1,1), release], [20,50,30,90,60,50], 3)


def reactions():
    hit = key("recoil",1)
    settle = key("recoil",2)
    finish_poses("hit",[hit,settle],[90,110],0)
    buckle, drop, rest = [key("fall",i) for i in range(1,4)]
    finish_poses("fall",[buckle,pivot_pose(drop,-1,-2,43),drop,
                         pivot_pose(rest,0,-1,43),rest],[70,50,70,110,180],3)
    tuck, ball, rise = [key("roll",i) for i in range(1,4)]
    finish_poses("roll",[tuck,pivot_pose(tuck,1,2,41),ball,
                         pivot_pose(ball,1,1,42),rise],[50,50,70,70,90],4)



def footwork():
    first, cross, second = [key("step", index) for index in range(1, 4)]
    finish_poses("walk",[first,pivot_pose(first,0,1),cross,
                         second,pivot_pose(second,0,1),pivot_pose(cross,1,-1)], [70,50,80,70,50,80],0)
    block = [key("block", index) for index in range(1, 4)]
    finish_poses("guard",block,[70,110,130],1)


if __name__ == "__main__":
    action = sys.argv[1] if len(sys.argv) > 1 else "idle"
    {"idle": idle, "attacks": alternate_attacks, "reactions": reactions, "footwork": footwork}[action]()
