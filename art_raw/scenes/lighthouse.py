"""Assemble the review scene from the prepared lighthouse sprites.

Run from the repository root with Python and Pillow.
"""

from functools import lru_cache
import math
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import NEAREST, PREVIEW, read_ready


SIZE = (480, 270)
LIGHTS = (
    (167, 79, 43, 39),
    (290, 50, 38, 33),
    (383, 103, 57, 52),
    (397, 43, 40, 34),
    (214, 143, 34, 35),
    (123, 185, 29, 31),
)


@lru_cache(maxsize=None)
def asset(name, index=0):
    return read_ready(name + ".png")[0][index]


def field(scene, material, area, variant=False):
    x0, y0, x1, y1 = area
    for y in range(y0, y1, 16):
        for x in range(x0, x1, 16):
            choice = (x // 16 * 13 + y // 16 * 7 + x // 16 * (y // 16) % 5) % 3
            name = material if not variant or choice == 0 else f"{material}_{choice+1}"
            tile = asset(f"tiles/{name}")
            if x + 16 > x1 or y + 16 > y1:
                tile = tile.crop((0, 0, min(16, x1 - x), min(16, y1 - y)))
            scene.alpha_composite(tile, (x, y))


def props(scene, entries):
    shadow = Image.new("RGBA", scene.size)
    pen = ImageDraw.Draw(shadow)
    for _, x, y in entries:
        pen.ellipse((x - 9, y - 2, x + 9, y + 3), fill=(10, 12, 22, 104))
    scene.alpha_composite(shadow)
    for name, x, y in sorted(entries, key=lambda entry: entry[2]):
        sprite = asset(name)
        scene.alpha_composite(sprite, (x - sprite.width // 2, y - sprite.height))


def surf(scene):
    pen = ImageDraw.Draw(scene)
    for x, y, width in (
        (9, 122, 21), (42, 115, 17), (73, 122, 14), (119, 122, 19),
        (133, 111, 15), (132, 82, 18), (163, 24, 31), (194, 20, 12),
        (433, 33, 26), (454, 64, 16), (449, 112, 16), (452, 142, 20),
        (453, 187, 18), (420, 235, 35), (415, 247, 13), (363, 244, 31),
        (306, 239, 27), (252, 231, 24), (178, 240, 22), (130, 224, 27),
        (108, 244, 12), (56, 246, 11), (21, 211, 14), (13, 202, 18),
    ):
        pen.line((x, y, x + width // 2, y), fill="#2c5f8a")
        pen.line((x + width // 2 + 3, y + 1, x + width, y + 1), fill="#2c5f8a")
        pen.point((x + width - 3, y + 1), fill="#5b6070")


def masonry(scene):
    field(scene, "stone", (150, 57, 445, 220), variant=True)
    field(scene, "stone", (187, 34, 426, 84), variant=True)
    field(scene, "stone_high", (289, 58, 431, 111), variant=True)
    field(scene, "ledge", (150, 219, 445, 235))
    field(scene, "ledge", (187, 25, 426, 40))
    field(scene, "tower", (185, 41, 424, 57))
    field(scene, "tower", (151, 59, 167, 99))
    field(scene, "ledge", (281, 110, 432, 126))
    field(scene, "stairs", (302, 110, 350, 126))

    # The curved lantern tower opens onto the upper courtyard.
    mask = Image.new("L", SIZE)
    pen = ImageDraw.Draw(mask)
    pen.polygon([(363, 46), (375, 24), (414, 24), (431, 41), (432, 88),
                 (416, 107), (376, 106), (357, 88)], fill=255)
    tower = Image.new("RGBA", SIZE)
    field(tower, "tower", (353, 22, 436, 109))
    tower.putalpha(mask)
    scene.alpha_composite(tower)
    draw = ImageDraw.Draw(scene)
    draw.line([(363, 46), (375, 24), (414, 24), (431, 41), (432, 88)],
              fill="#8a8f9c", width=2)
    draw.line([(357, 89), (375, 106), (416, 107), (432, 89)],
              fill="#26242e", width=3)
    draw.rectangle((382, 73, 407, 103), fill="#14121c")
    draw.ellipse((382, 66, 407, 89), fill="#14121c")
    draw.rectangle((387, 79, 402, 105), fill="#4a2c22")
    draw.line((389, 82, 389, 104), fill="#855c38")
    draw.line((400, 78, 400, 102), fill="#855c38")
    draw.polygon([(373, 28), (384, 13), (389, 13), (394, 8), (400, 13),
                  (405, 13), (416, 28)], fill="#26242e")
    draw.line([(375, 26), (385, 13), (394, 9), (403, 13), (413, 26)],
              fill="#5b6070", width=2)
    draw.line((373, 28, 416, 28), fill="#8a8f9c")
    draw.polygon([(372, 30), (417, 30), (421, 46), (417, 55), (372, 55),
                  (368, 47)], fill="#14121c")
    draw.rectangle((375, 33, 414, 51), fill="#855c38")
    draw.rectangle((378, 35, 411, 46), fill="#e8823a")
    draw.line((379, 38, 411, 38), fill="#f0c850", width=2)
    draw.line((381, 35, 408, 35), fill="#e8c08a")
    for x in (379, 389, 401, 411):
        draw.line((x, 31, x, 52), fill="#4a2c22", width=2)
    draw.line((372, 53, 417, 53), fill="#c3c7cf")


def light(scene):
    pixels = scene.load()
    for y in range(scene.height):
        for x in range(scene.width):
            r, g, b, a = pixels[x, y]
            for cx, cy, radius, power in LIGHTS:
                dx, dy = x - cx, (y - cy) * 1.24
                distance = math.sqrt(dx * dx + dy * dy)
                if distance >= radius:
                    continue
                # A small ordered dither keeps the light on the pixel grid.
                strength = int((1 - distance / radius)**1.5 * power)
                strength = strength // 3 * 3 + (x + 2 * y) % 3
                r = min(255, r + strength)
                g = min(255, g + strength * 2 // 3)
                b = min(255, b + strength // 4)
            pixels[x, y] = r, g, b, a


def main():
    scene = Image.new("RGBA", SIZE)
    for row in range(0, SIZE[1], 16):
        for col in range(0, SIZE[0], 16):
            phase = (col//16 + 3 * row//16 + (col * row)//256) % 5
            tile = asset("tiles/water", phase % 2)
            if phase < 3:
                tile = Image.new("RGBA", (16, 16), "#16324f")
            scene.alpha_composite(tile, (col, row))
    surf(scene)
    masonry(scene)
    field(scene, "planks", (16, 132, 187, 195), variant=True)
    field(scene, "planks", (45, 192, 108, 243), variant=True)
    field(scene, "rail", (15, 125, 146, 141))
    field(scene, "rail", (110, 187, 147, 203))
    dock = ImageDraw.Draw(scene)
    dock.line((187, 132, 187, 195), fill="#26242e", width=2)
    dock.line((188, 133, 188, 194), fill="#5b6070")
    dock.line((45, 243, 107, 243), fill="#14121c", width=2)
    dock.line((47, 242, 105, 242), fill="#855c38")
    for x in (48, 102):
        dock.rectangle((x, 243, x+2, 249), fill="#26242e")
    dock.line((30, 195, 43, 195), fill="#26242e", width=2)
    vertical_rail = asset("tiles/rail").transpose(Image.Transpose.ROTATE_270)
    for y in range(62, 218, 16):
        scene.alpha_composite(vertical_rail, (431, y))
    props(scene, [
        ("decor/boat", 72, 119), ("decor/rope", 51, 184), ("decor/anchor", 64, 151),
        ("decor/barrel", 123, 154), ("decor/crate", 141, 155), ("decor/lantern", 124, 190),
        ("decor/rock", 142, 109), ("decor/rock", 452, 210),
        ("decor/column", 174, 97), ("decor/column", 276, 105), ("decor/banner", 292, 53),
        ("decor/torch", 167, 86), ("decor/torch", 291, 57), ("decor/torch", 382, 110),
        ("decor/gate_open", 176, 123), ("decor/chest", 214, 150), ("decor/lantern", 216, 145),
        ("decor/crate", 256, 185), ("decor/barrel", 420, 155), ("decor/chest_open", 424, 203),
        ("heroes/wizard", 110, 173), ("heroes/priest", 191, 184),
        ("heroes/fighter", 252, 156), ("heroes/ranger", 324, 197),
        ("monsters/guard", 298, 159), ("monsters/lookout", 245, 89), ("monsters/keeper", 381, 199),
    ])
    light(scene)
    scene.save(PREVIEW / "lighthouse.png")
    scene.resize((960, 540), NEAREST).save(PREVIEW / "lighthouse_large.png")


if __name__ == "__main__":
    main()
