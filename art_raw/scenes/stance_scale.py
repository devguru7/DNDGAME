"""Fit the approved overhead art to the stance around the planted sole."""

import argparse
import json
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import (EMPTY, HEAD_PIVOT, NEAREST, PREVIEW, ROOT, read_ready,
                           hero_moves, show, spec, split_frames, stone, write_ready)
from fighter_motion import clamp_hand
from hero_previews import ANGLES, GEAR
from motion_gallery import gallery
from races import sample_head
from repair_actions import clean_islands


SOURCE = ROOT / "art_raw" / "frames" / "before_stance_scale"
PROFILES = ROOT / "art_raw" / "frames" / "head_sizes.json"
# Reduce the wide shoulders on plated poses. Other keys use their measured
# head-to-sole distance. The native head is replaced after transforming the body.
ADJUST = {
    "fighter_over": {1:(.88,22), 2:(.88,22), 3:(.93,22)},
    "paladin_over": {1:(.80,22), 2:(.80,22), 3:(.82,21)},
    "ranger_over": {1:(.87,22), 2:(.87,22), 3:(.94,22)},
    "rogue_over": {1:(.88,22), 2:(.88,22), 3:(.94,22)},
    "warlock_over": {1:(.85,22), 2:(.85,22), 3:(.90,21)},
    "paladin_right": {4:(.93,22)},
    "paladin_cast": {3:(.94,23)},
    "warlock_right": {4:(.93,22)},
    "warlock_cast": {3:(.94,23)},
}


def adjust(frame, head, hand, crown, width, reach):
    x0, y0 = frame.width//2, frame.getbbox()[3]-1
    height = min(1,reach / (y0-head[1]))

    def move(point):
        return [round(x0+width*(point[0]-x0)), round(y0+height*(point[1]-y0))]

    pixel = (x0+.5, y0+.5)
    mask = Image.new("RGBA",frame.size)
    mask.alpha_composite(crown,tuple(p-o for p,o in zip(head,HEAD_PIVOT)))
    transform = (1/width,0,pixel[0]*(1-1/width),0,1/height,pixel[1]*(1-1/height))
    out = frame.transform(frame.size,Image.Transform.AFFINE,transform,NEAREST)
    reduced = mask.transform(frame.size,Image.Transform.AFFINE,transform,NEAREST)
    out.paste(EMPTY,(0,0,*out.size),reduced.getchannel("A"))
    fitted_head = move(head)
    out.alpha_composite(crown,tuple(p-o for p,o in zip(fitted_head,HEAD_PIVOT)))
    clean_islands(out)
    return out, fitted_head, clamp_hand(out,move(hand))


def build():
    profiles = json.loads(PROFILES.read_text())
    before = stone((7*48,5*96))
    row = 0
    for name, changes in ADJUST.items():
        hero, move = name.split("_")
        relative = f"heroes/{name}.png"
        original = Image.open(SOURCE/f"{name}.png").convert("RGBA")
        frames = split_frames(original,spec(relative))
        metadata = json.loads((SOURCE/f"{name}.json").read_text())
        stance,_ = read_ready(f"heroes/{hero}.png")
        crown,_ = sample_head(hero,stance[0])
        if move == "over":
            before.alpha_composite(stance[0],(8,16+row*96))
            before.alpha_composite(stance[0],(8,64+row*96))
            for column, frame in enumerate(frames[:6],1):
                before.alpha_composite(frame,(column*48,row*96))
        for i, (width,reach) in changes.items():
            frames[i], metadata["head"][i], metadata["hand"][i] = adjust(
                frames[i],metadata["head"][i],metadata["hand"][i],crown,width,reach)
            if hero == "rogue":
                x,y = metadata["head"][i]
                left,top,_,_ = crown.getbbox()
                profiles[hero]["motions"][move][i] = [x-12+left,y-12+top,0]
        write_ready(relative,frames,metadata)
        if move == "over":
            for column, frame in enumerate(frames[:6],1):
                before.alpha_composite(frame,(column*48,row*96+48))
            row += 1
    PROFILES.write_text(json.dumps(profiles,indent=2)+"\n")
    before.resize((before.width*2,before.height*2),NEAREST).save(PREVIEW/"stance_scale.png")


def previews():
    for name in ADJUST:
        hero, move = name.split("_")
        if move in ANGLES:
            weapon = GEAR[hero][1]
            body = f"heroes/{name}.png"
            effect = f"swings/{weapon}_{'left' if move=='right' else move}.png"
            show(argparse.Namespace(body=body,weapon=f"weapons/{weapon}.png",
                 effect=effect,reverse_sweep=move=="right",angles=ANGLES[move]))
    for hero in dict.fromkeys(name.split("_")[0] for name in ADJUST):
        gallery("heroes",hero,hero_moves(hero))


if __name__ == "__main__":
    build()
    if "--preview" in sys.argv:
        previews()
