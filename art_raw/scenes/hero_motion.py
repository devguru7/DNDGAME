"""Build sprite strips from drawn key poses, with controlled pixel in-betweens.

The atlas rows and the small pose adjustments are declared beside each character's
source art. This code moves parts of those images and never invents a replacement
character.
"""

import argparse
import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, HEROES, NEAREST, PREVIEW, ROOT, fit, load_image, read_ready, stone, write_ready
from fighter_motion import clamp_hand, in_canvas, lean
from cast_lights import COLORS as CAST_COLORS, OTHER_PALMS, add_cast_lights
from races import DETAILS, EXPOSED_REGIONS, SKINTONES, sample_head
from repair_actions import clean_islands
from roll_angles import turn



def extract(hero, atlases, side=48):
    source = ROOT / "art_raw" / "concepts"
    key_folder = ROOT / "art_raw" / "frames" / (hero + "_motion")
    key_folder.mkdir(parents=True, exist_ok=True)
    for atlas in atlases:
        names = list(atlas["rows"])
        sheet = load_image(source / atlas["file"])
        contact = stone((3*side, len(names)*side))
        for row, move in enumerate(names):
            for col in range(3):
                crop = sheet.crop((col*sheet.width//3, row*sheet.height//len(names),
                                   (col+1)*sheet.width//3,(row+1)*sheet.height//len(names)))
                height = atlas["rows"][move][col]
                frame = fit(crop, (side,side), (side-6,height), "feet")
                frame.save(key_folder / f"key_{move}_{col+1}.png")
                contact.alpha_composite(frame,(col*side,row*side))
        contact.resize((contact.width*4,contact.height*4),NEAREST).save(
            PREVIEW / (Path(atlas["file"]).stem.removesuffix("_grid") + "_keys.png"))
    return key_folder


def build(hero, atlas_folder, key_points, contacts):
    standing, _ = read_ready(f"heroes/{hero}.png")
    _, anchor, _ = DETAILS[hero]
    original, _ = sample_head(hero, standing[0])
    relaxed = (in_canvas(standing[0]), (anchor[0]+8,anchor[1]+16), (31,32))
    second = (in_canvas(standing[1]), relaxed[1], relaxed[2])

    def pose(move, index):
        image = load_image(atlas_folder / f"key_{move}_{index+1}.png")
        head, hand = key_points[move][index]
        if head is not None:
            x, y = head[0]-12, head[1]-12
            # The mask limits the swap to the character's own headpiece.
            bounds = original.getbbox()
            for row in range(bounds[1],bounds[3]):
                for col in range(bounds[0],bounds[2]):
                    if original.getpixel((col,row))[3]:
                        image.putpixel((x+col,y+row),EMPTY)
            image.alpha_composite(original,(x,y))
        if hero == "wizard":
            # A short pale line separates the pages from the leather cover.
            left,_,_,_ = image.getbbox()
            brown = {(133,92,56), (185,138,84), (232,192,138)}
            for row in range(33,40):
                for col in range(left+1,min(left+6,24)):
                    if all(image.getpixel((col+i,row))[:3] in brown for i in (0,1)):
                        image.putpixel((col,row),(240,236,224,255))
                        image.putpixel((col+1,row),(195,199,207,255))
                        return image, head, hand
        return image, head, hand

    def pose_row(move):
        return [pose(move, index) for index in range(3)]

    def shifted(pose, dx=0, dy=0, line=33):
        image, head, hand = pose
        head = None if head is None else [head[0]+dx,head[1]+dy]
        moved_hand = (hand[0]+dx,hand[1]+dy) if hand[1] < line else hand
        return lean(image,dx,dy,line),head,moved_hand

    def sweep_between(prep, peak, contact=None):
        before, h0, hand0 = prep
        strike, h1, hand1 = peak
        first,last = (hand0,hand1) if contact is None else contact
        if h0 is not None and h1 is not None:
            dx,dy = (round((b-a)/2) for a,b in zip(h0,h1))
            head = h0[0]+dx,h0[1]+dy
        else:
            dx,dy,head = 1,0,h0
        frame = lean(before,dx,dy,35)
        source = strike.crop((last[0]-2,last[1]-2,last[0]+3,last[1]+3))
        stop = tuple(round((a+b)/2) for a,b in zip(first,last))
        from_hand = (first[0]+dx,first[1]+dy)
        path = Image.new("1",frame.size)
        ImageDraw.Draw(path).line((from_hand,stop),fill=1,width=3)
        skin = strike.getpixel(tuple(clamp_hand(strike,last)))
        # Fill the short movement path using the colors of the drawn hand.
        for y in range(max(1,min(stop[1],from_hand[1])-2),min(47,max(stop[1],from_hand[1])+3)):
            for x in range(max(1,min(stop[0],from_hand[0])-2),min(47,max(stop[0],from_hand[0])+3)):
                if path.getpixel((x,y)) and not frame.getpixel((x,y))[3]:
                    frame.putpixel((x,y),skin if (x+y)%3 else (20,18,28,255))
        frame.alpha_composite(source,(stop[0]-2,stop[1]-2))
        hand = stop if contact is None else tuple(round((a+b)/2) for a,b in zip(hand0,hand1))
        return frame,head,hand

    def turn_roll(pose):
        image,_,hand = pose
        body,hand,_ = turn(image,hand,-49,advance=2)
        return body,None,hand

    def draw_priest_lantern(frame, head):
        if hero != "priest" or head is None:
            return
        left,_,right,_ = frame.getbbox()
        x = min(right-4, max(left+2,head[0]-8))
        y = min(40,head[1]+10)
        if not any(frame.getpixel((x+offset,y))[3] for offset in (-1,0,1)):
            return
        pen = ImageDraw.Draw(frame)
        pen.rectangle((x-1,y-1,x+1,y+2),fill="#14121c")
        pen.point((x,y-1),fill="#b98a54")
        pen.line((x,y,x,y+1),fill="#f0c850")
        pen.point((x,y+2),fill="#855c38")

    def draw_ranger_glove(frame, head):
        x,y = head[0]-1,head[1]+4
        pen = ImageDraw.Draw(frame)
        pen.line((x-6,y+3,x-1,y+1),fill="#2f5d3a",width=2)
        pen.line((x-3,y+2,x-1,y+1),fill="#5ac878")
        pen.point((x,y),fill="#e8c08a")
        pen.point((x+1,y),fill="#b98a54")
        pen.point((x+1,y+1),fill="#855c38")

    def light_paladin_cape(frame, head):
        left = frame.getbbox()[0]
        for y in range(head[1]+8,min(44,head[1]+17)):
            for x in range(left+1,head[0]-5):
                if frame.getpixel((x,y)) == (22,50,79,255) and frame.getpixel((x-1,y)) == (20,18,28,255):
                    frame.putpixel((x,y),(44,95,138,255))
                    break

    def pack(move, poses, ms, hit):
        images = []
        for i, (frame,head,_) in enumerate(poses):
            draw_priest_lantern(frame,head)
            if hero == "ranger" and move == "shoot" and i in (1,2):
                draw_ranger_glove(frame,head)
            if hero == "paladin" and head is not None:
                light_paladin_cape(frame,head)
            clean_islands(frame)
            images.append(frame)
        hands = [clamp_hand(frame, hand) for frame, _, hand in poses]
        other = contacts.get("cast",OTHER_PALMS.get(hero,(None,None))) if move=="cast" else (None,None)
        if hero in EXPOSED_REGIONS:
            masks = []
            gray = {tuple(bytes.fromhex(rgb.removeprefix("#"))): color for rgb,color in SKINTONES.items()}
            for index,(image, (x,y), (_,head,_)) in enumerate(zip(images, hands, poses)):
                mask = Image.new("RGBA", (48,48))
                regions = [(x-2,y-2,x+3,y+3)]
                if move == "cast" and index in (hit,hit+1) and other[index-hit] is not None:
                    u,v = other[index-hit]
                    regions.append((u-2,v-2,u+3,v+3))
                if hero in ("barbarian","monk") and head is not None:
                    cx, cy = head
                    regions.append((cx-14,cy+3,cx+(3 if hero=="monk" else 1),cy+10))
                if hero == "monk":
                    regions.append((x-8,y-2,x+3,y+3))
                for left,top,right,bottom in regions:
                    for row in range(max(1,top), min(47,bottom)):
                        for col in range(max(1,left), min(47,right)):
                            pixel = image.getpixel((col,row))
                            if pixel[3] and pixel[:3] in gray:
                                mask.putpixel((col,row),gray[pixel[:3]])
                masks.append(mask)
            if any(mask.getbbox() for mask in masks):
                write_ready(f"heroes/{hero}_{move}_skin.png", masks)
        if move == "cast" and hero in CAST_COLORS:
            images = add_cast_lights(hero,images,hit,hands,other)
        for i,frame in enumerate(images,1):
            frame.save(atlas_folder / f"{move}_{i}.png")
        write_ready(f"heroes/{hero}_{move}.png", images, {
            "frame": [48,48], "ms": ms, "hit": hit, "hand": hands,
            "head": [list(head) if head is not None else None for _, head, _ in poses],
        })

    pack("idle",[relaxed,shifted(relaxed,dy=-1),second,shifted(second,dy=1)],[180,130,160,150],0)

    for move in key_points:
        prep, peak, tail = pose_row(move)
        if move == "walk":
            pack(move,[prep,shifted(prep,dy=1),peak,tail,shifted(tail,dy=1),shifted(peak,dx=-1)],
                 [70,50,70,70,50,70],0)
        elif move == "guard":
            pack(move,[prep,peak,tail],[70,120,120],1)
        elif move == "hit":
            pack(move,[prep,peak],[80,110],0)
        elif move == "fall":
            pack(move,[prep,shifted(prep,1,2,36),peak,shifted(tail,dy=-1,line=43),tail],
                 [70,50,70,100,180],3)
        elif move == "roll":
            pack(move,[prep,shifted(prep,1,2,40),peak,turn_roll(peak),tail],
                 [50,60,70,60,90],4)
        elif move == "cast":
            poses = [relaxed,prep,peak,tail,shifted(tail,dy=1),shifted(peak,dx=-1)]
            if hero in ("paladin","warlock","sorcerer","bard","druid"):
                poses = [relaxed,prep,shifted(peak,dy=1),peak,tail,shifted(tail,dy=1)]
            pack(move,poses,[20,50,30,90,60,50],3)
        elif move in ("shoot","punch","palm","thrust"):
            middle = shifted(peak,-2,1,37) if move=="shoot" else sweep_between(prep,peak)
            pack(move,[relaxed,prep,middle,peak,shifted(tail,dy=1),tail],
                 [20,50,30,90,60,50],3)
        elif move == "kick":
            pack(move,[relaxed,prep,shifted(prep,dy=1),sweep_between(prep,peak,contacts["kick"]),
                       peak,tail,shifted(tail,dx=-1)],[20,50,20,30,90,60,60],4)
        else:
            timing = [10,60,20,30,110,70,60] if hero in ("barbarian","paladin") else [20,50,20,30,90,60,60]
            if hero == "sorcerer":
                timing = [15,45,15,25,75,50,50]
            pack(move,[relaxed,prep,shifted(prep,dx=1,dy=1),
                       sweep_between(prep,peak),peak,tail,shifted(tail,dx=-1)],
                 timing,4)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("hero", choices=HEROES)
    parser.add_argument("configuration", type=Path)
    parser.add_argument("--extract-only", action="store_true")
    args = parser.parse_args()
    data = json.loads(args.configuration.read_text())
    folder = extract(args.hero, data["atlases"])
    if not args.extract_only:
        build(args.hero, folder, data["key_points"], data.get("contacts",{}))


if __name__ == "__main__":
    main()
