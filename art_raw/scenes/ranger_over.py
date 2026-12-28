"""Assemble a raised two-handed overhead cut from the ranger's drawn keys."""

import argparse
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEAD_PIVOT, NEAREST, PREVIEW, ROOT, hero_moves, load_image, read_ready, show, stone, write_ready
from fighter_motion import clamp_hand, lean
from hero_previews import ANGLES
from motion_gallery import gallery
from races import sample_head
from repair_actions import clean_islands


KEYS = ROOT/"art_raw"/"frames"/"ranger_motion"
REGIONS = [
    [(25,17),(32,17),(34,19),(34,25),(30,27),(25,26),(24,21)],
    [(24,17),(31,17),(33,20),(32,25),(27,27),(24,26),(23,21)],
    [(27,21),(33,21),(34,24),(34,29),(30,31),(26,29),(25,26)],
]
HEADS = [[28,24],[27,24],[30,27]]
HANDS = [[28,13],[34,28],[33,38]]


def main():
    path = "heroes/ranger_over.png"
    base,meta = read_ready(path)
    standing = read_ready("heroes/ranger.png")[0][0]
    crown,_ = sample_head("ranger",standing)
    keys = []
    for index,region in enumerate(REGIONS):
        frame = load_image(KEYS/f"raised_over_{index+1}.png")
        mask = Image.new("1",frame.size)
        ImageDraw.Draw(mask).polygon(region,fill=1)
        frame.paste((0,0,0,0),(0,0,*frame.size),mask)
        frame.alpha_composite(crown,tuple(coord-pivot for coord,pivot in zip(HEADS[index],HEAD_PIVOT)))
        clean_islands(frame)
        keys.append(frame)
    raised,passing,landed = keys
    frames = [base[0],raised,lean(raised,dx=1,dy=1,line=33),passing,landed,base[5],base[6]]
    meta.update(ms=[20,50,20,30,100,65,60],
                head=[[26,24],HEADS[0],[29,25],HEADS[1],HEADS[2],[24,24],[23,24]],
                hand=[clamp_hand(im,spot) for im,spot in zip(
                    frames,[[31,32],HANDS[0],[29,14],HANDS[1],HANDS[2],[32,34],[32,34]])])
    write_ready(path,frames,meta)
    gallery("heroes","ranger",hero_moves("ranger"))
    show(argparse.Namespace(body=path,weapon="weapons/scimitar.png",effect="swings/scimitar_over.png",
                           reverse_sweep=False,angles=ANGLES["over"]))
    before=stone((48*len(frames),48))
    for i,frame in enumerate(frames):
        before.alpha_composite(frame,(i*48,0))
    before.resize((before.width*3,before.height*3),NEAREST).save(PREVIEW/"ranger_raised_over.png")


if __name__=="__main__":
    main()
