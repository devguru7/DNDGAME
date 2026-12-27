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


def in_canvas(sprite):
    canvas = Image.new("RGBA", (48, 48))
    canvas.alpha_composite(sprite, ((48-sprite.width)//2, 47-(sprite.getbbox()[3])))
    return canvas


def lean(frame, dx=0, dy=0, line=33):
    """Move the armored trunk as one shape while the legs keep their anchor."""
    top = frame.crop((0, 0, 48, line))
    moved = frame.copy()
    moved.paste(EMPTY, (0, 0, 48, line))
    moved.alpha_composite(top, (dx, dy))
    if dy < 0:
        bridge = frame.crop((0, line-1, 48, line))
        moved.alpha_composite(bridge, (dx, line-1))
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


if __name__ == "__main__":
    idle()
