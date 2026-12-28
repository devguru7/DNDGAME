"""Create 24px race overlays from the original class heads, with a comparison grid."""

import json
from pathlib import Path
import sys

from PIL import Image, ImageChops, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEAD_PIVOT, HEROES, NEAREST, PREVIEW, RACES, READY, ROOT, load_image, read_ready, write_ready


# x0, y0, x1, y1 of the hat/face, followed by the anchor and the eye on the right side.
DETAILS = {
    "fighter": ((13, 2, 24, 11), (18, 8), (21, 8)),
    "wizard": ((8, 2, 24, 16), (18, 9), (21, 10)),
    "rogue": ((13, 2, 25, 13), (18, 8), (22, 9)),
    "priest": ((13, 2, 23, 12), (18, 7), (20, 6)),
    "barbarian": ((8, 2, 22, 12), (16, 7), (19, 7)),
    "bard": ((8, 2, 24, 14), (17, 7), (21, 10)),
    "druid": ((7, 2, 25, 14), (17, 8), (20, 10)),
    "monk": ((11, 2, 23, 11), (17, 7), (20, 8)),
    "paladin": ((11, 2, 24, 13), (18, 8), (21, 8)),
    "ranger": ((13, 2, 24, 12), (18, 8), (21, 9)),
    "sorcerer": ((10, 2, 24, 12), (17, 7), (20, 7)),
    "warlock": ((12, 2, 24, 12), (17, 8), (21, 7)),
}
COVERED = {"fighter", "rogue", "paladin", "ranger", "warlock"}
SKINTONES = {
    "#b98a54": (91, 96, 112, 255),
    "#e8c08a": (138, 143, 156, 255),
    "#f4d7b0": (195, 199, 207, 255),
}
EXPOSED_REGIONS = {
    "barbarian": [(7, 10, 19, 17), (20, 16, 25, 23)],
    "bard": [(19, 17, 26, 21)],
    "druid": [(21, 17, 27, 24)],
    "monk": [(8, 10, 17, 16), (19, 12, 25, 19)],
    "priest": [(21, 14, 25, 20)],
    "sorcerer": [(13, 18, 18, 21), (21, 17, 25, 21)],
    "wizard": [(19, 15, 25, 20)],
}
BODY_ATTACK_ANCHORS = [[26, 24], [21, 27], [25, 25], [24, 24], [26, 24], [27, 27], [26, 24]]
INK = "#14121c"


def sample_head(name, standing):
    (x0, y0, x1, y1), (ax, ay), (eye_x, eye_y) = DETAILS[name]
    head = Image.new("RGBA", (24, 24))
    for y in range(y0, y1):
        for x in range(x0, x1):
            if name == "bard" and y >= 8 and x < 12:
                continue  # Lute neck stays on the body layer.
            if name == "ranger" and y <= 9 and x < 14:
                continue  # Quiver and its fletchings stay on the body layer.
            head.putpixel((x - ax + HEAD_PIVOT[0], y - ay + HEAD_PIVOT[1]), standing.getpixel((x, y)))
    return head, (eye_x - ax + HEAD_PIVOT[0], eye_y - ay + HEAD_PIVOT[1])


def place_head(board, standing, overlay, origin, anchor):
    """Composite the 24px head in scene space, above the original body if needed."""
    board.alpha_composite(standing,origin)
    point = tuple(start+joint-pivot for start,joint,pivot in zip(origin,anchor,HEAD_PIVOT))
    board.alpha_composite(overlay,point)


def race_head(class_name, race, base, eyes):
    x, y = eyes
    # Features drawn behind the existing hat, hair, hood, or helmet.
    behind = Image.new("RGBA", base.size)
    back = ImageDraw.Draw(behind)
    if race == "elf":
        back.polygon([(x-4, y+2), (x-10, y-3), (x-8, y+2), (x-5,y+4)],
                     fill="#e8c08a", outline=INK)
        back.polygon([(x-2,y+2), (x+3,y-2), (x+2,y+2)], fill="#f4d7b0", outline=INK)
    elif race == "gnome":
        back.ellipse((x-9,y-2,x-4,y+4), fill="#e8c08a", outline=INK)
        back.polygon([(x-5,y-2),(x-8,y-4),(x-6,y-8),(x-4,y-5),(x-2,y-6),(x-2,y-2)],
                     fill="#855c38",outline=INK)
    elif race == "halfling":
        for dx, dy in ((-8,-2),(-6,-4),(-4,-4),(-8,1)):
            back.ellipse((x+dx-1,y+dy-1,x+dx+2,y+dy+2), fill="#855c38",outline=INK)
    elif race == "tiefling":
        back.polygon([(x-7,y-1),(x-10,y-5),(x-9,y-9),(x-6,y-5),(x-4,y-2)],
                     fill="#7a1f2b",outline=INK)
        back.polygon([(x-3,y-2),(x-2,y-6),(x+2,y-9),(x+1,y-4),(x,y-1)],
                     fill="#c4463e",outline=INK)
    elif race == "dragonborn":
        back.polygon([(x-8,y+2),(x-9,y-3),(x-8,y-7),(x-6,y-5),(x-5,y-8),
                      (x-4,y-4),(x-2,y-5),(x-2,y)], fill="#b98a54",outline=INK)

    behind.alpha_composite(base)

    # Work below the brim and do not erase any opaque pixels from the original head.
    face = ImageDraw.Draw(behind)
    brow = y+1 if class_name in COVERED else y-1
    if race == "elf":
        face.polygon([(x-1,brow),(x+2,brow),(x+2,y+2),(x,y+3),(x-1,y+2)],
                     fill="#e8c08a",outline=INK)
        face.polygon([(x-11,y-4),(x-7,y-2),(x-4,y+2),(x-6,y+3)],
                     fill="#e8c08a",outline=INK)
        face.line((x-10,y-3,x-5,y+2),fill="#f4d7b0")
        face.point((x+1,y+1),fill="#f4d7b0")
    elif race == "dwarf":
        face.polygon([(x-3,y+2),(x+2,y+1),(x+3,y+4),(x+1,y+7),
                      (x-1,y+4),(x-3,y+7),(x-4,y+4)],fill="#855c38",outline=INK)
        face.line([(x-3,y+3),(x-2,y+4),(x-3,y+5)],fill="#e8c08a")
        face.line([(x+1,y+3),(x,y+4),(x+1,y+5)],fill="#b98a54")
        if class_name in ("barbarian", "bard"):
            face.point((x-3,y+6),fill="#f4d7b0")
            face.point((x+1,y+6),fill="#f4d7b0")
        face.line((x,y+1,x+2,y+1),fill="#e8c08a")
    elif race == "gnome":
        face.polygon([(x,brow),(x+3,y),(x+3,y+2),(x+1,y+3),(x-1,y+2)],
                     fill="#e8c08a",outline=INK)
        face.point((x+2,y+1),fill="#f4d7b0")
        face.line([(x-8,y-4),(x-7,y-6),(x-6,y-4)],fill="#b98a54")
    elif race == "goliath":
        face.polygon([(x-3,brow),(x+1,brow),(x+3,y+1),(x+3,y+4),
                      (x,y+5),(x-3,y+4)],fill="#8a8f9c",outline=INK)
        face.line([(x-2,y+1),(x-1,y+2),(x-2,y+3)],fill="#3a3a4a")
        face.point((x+1,y+3),fill="#c3c7cf")
    elif race == "halfling":
        face.ellipse((x-3,brow,x+3,y+5),fill="#e8c08a",outline=INK)
        face.point((x+1,y+3),fill="#c4463e")
        face.point((x,y+1),fill="#f4d7b0")
        face.arc((x-7,y-3,x-2,y+2),-160,100,fill="#855c38",width=2)
        face.point((x-5,y-2),fill="#b98a54")
    elif race == "orc":
        face.polygon([(x-3,brow),(x+1,brow),(x+3,y+2),(x+3,y+4),
                      (x+1,y+5),(x-3,y+4)],fill="#2f5d3a",outline=INK)
        face.line((x-1,y+3,x+2,y+3),fill="#8a8f9c")
        face.point((x,y+2),fill="#f0ece0")
        face.point((x+2,y+2),fill="#f0ece0")
    elif race == "tiefling":
        face.polygon([(x-2,brow),(x+2,brow),(x+3,y+2),(x+1,y+5),
                      (x-2,y+3)],fill="#7a1f2b",outline=INK)
        face.point((x+1,y+1),fill="#f0ece0")
        face.point((x+1,y+3),fill="#c4463e")
    elif race == "dragonborn":
        face.polygon([(x-4,brow),(x,brow),(x+1,y+1),(x+5,y+2),(x+4,y+4),
                      (x+1,y+5),(x-2,y+4)],fill="#b98a54",outline=INK)
        face.line((x+1,y+2,x+4,y+2),fill="#e8c08a")
        face.point((x+3,y+3),fill="#4a2c22")
        face.point((x-1,y+3),fill="#855c38")
    return behind


def body_masks():
    masks_written = []
    rgb = {(185, 138, 84): SKINTONES["#b98a54"], (232, 192, 138): SKINTONES["#e8c08a"],
           (244, 215, 176): SKINTONES["#f4d7b0"]}
    for name, regions in EXPOSED_REGIONS.items():
        frames, _ = read_ready(f"heroes/{name}.png")
        masks = []
        for frame in frames:
            skin = Image.new("RGBA", frame.size)
            for left, top, right, bottom in regions:
                for y in range(top, bottom):
                    for x in range(left, right):
                        pixel = frame.getpixel((x, y))
                        if pixel[3] and pixel[:3] in rgb:
                            skin.putpixel((x, y), rgb[pixel[:3]])
            masks.append(skin)
        if any(mask.getbbox() for mask in masks):
            write_ready(f"heroes/{name}_skin.png", masks)
            masks_written.append(name)
    return masks_written


def migrate_head_points():
    for sidecar in sorted(READY.rglob("*.json")):
        if sidecar.parent.name == "heads":
            continue
        data = json.loads(sidecar.read_text())
        default = BODY_ATTACK_ANCHORS if sidecar.stem == "fighter_left" else [None] * len(data["ms"])
        data.setdefault("head", default)
        sidecar.write_text(json.dumps(data, indent=2) + "\n")


def main():
    anchors = {}
    board = Image.new("RGBA", (9*42, 12*40), "#3a3a4a")
    draw = ImageDraw.Draw(board)
    for row, name in enumerate(HEROES):
        stand = read_ready(f"heroes/{name}.png")[0][0]
        _, anchor, _ = DETAILS[name]
        anchors[name] = [list(anchor), list(anchor)]
        draw.rectangle((0, row*40, board.width, row*40+39),
                       fill="#3a3a4a" if row % 2 else "#26242e")
        head, eye = sample_head(name, stand)
        board.alpha_composite(stand, (5, row*40+5))
        for col, race in enumerate(RACES, 1):
            master = ROOT / "art_raw" / "frames" / "race_heads" / f"{name}_{race}.png"
            overlay = load_image(master) if master.is_file() else race_head(name, race, head, eye)
            lost = ImageChops.subtract(head.getchannel("A"), overlay.getchannel("A"))
            assert lost.getbbox() is None, (name, race)
            write_ready(f"heads/{name}_{race}.png", [overlay])
            place_head(board,stand,overlay,(col*42+5,row*40+5),anchor)
    anchors_path = READY/"heads"/"anchors.json"
    data = json.loads(anchors_path.read_text()) if anchors_path.exists() else {}
    data.update({
        "frame": [24, 24], "pivot": list(HEAD_PIVOT), "heroes": anchors,
    })
    anchors_path.write_text(json.dumps(data,indent=2)+"\n")
    print("Маски кожи:", ", ".join(body_masks()))
    migrate_head_points()
    board.save(PREVIEW / "races_size.png")
    board.resize((board.width*3, board.height*3), NEAREST).save(PREVIEW / "races.png")


if __name__ == "__main__":
    main()
