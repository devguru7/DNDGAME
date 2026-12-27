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


if __name__ == "__main__":
    idle()
