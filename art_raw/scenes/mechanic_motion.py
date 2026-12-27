"""Keep the mechanic a civilian through a walk, recoil and fall."""

import argparse
from pathlib import Path
import sys

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import ROOT, PREVIEW, NEAREST, fit, load_image, read_ready, stone, write_ready
from fighter_motion import clamp_hand, in_canvas, lean


SOURCE = ROOT / "art_raw" / "concepts"
FRAMES = ROOT / "art_raw" / "frames" / "mechanic_motion"


def pack(name, frames, times, hit):
    for i,(body,_,_) in enumerate(frames,1):
        body.save(FRAMES/f"{name}_{i}.png")
    write_ready(f"npc/mechanic_{name}.png",[body for body,_,_ in frames],{
        "frame":[48,48],"ms":times,"hit":hit,
        "head":[list(head) if head is not None else None for _,head,_ in frames],
        "hand":[clamp_hand(body,hand) for body,_,hand in frames],
    })


def shifted(pose, dx=0, dy=0, line=34):
    image,head,hand=pose
    return (lean(image,dx,dy,line), None if head is None else (head[0]+dx,head[1]+dy),
            (hand[0]+dx,hand[1]+dy) if hand[1]<line else hand)


def idle():
    stance,_ = read_ready("npc/mechanic.png")
    a,b=[(in_canvas(im),(27,24),(29,33)) for im in stance]
    pack("idle",[a,shifted(a,dy=1),b,shifted(b,dy=-1)],[180,150,180,150],0)


def extract():
    source=load_image(SOURCE/"mechanic_motions_grid.png")
    layout={"walk":(29,28,29),"hit":(29,27,29),"fall":(24,19,13)}
    panel=stone((144,144))
    for row,(movement,heights) in enumerate(layout.items()):
        for col,height in enumerate(heights):
            crop=source.crop((col*source.width//3,row*source.height//3,
                              (col+1)*source.width//3,(row+1)*source.height//3))
            image=fit(crop,(48,48),(42,height),"feet")
            image.save(FRAMES/f"key_{movement}_{col+1}.png")
            panel.alpha_composite(image,(col*48,row*48))
    panel.resize((576,576),NEAREST).save(PREVIEW/"mechanic_motion_keys.png")


def movements():
    points={
        "walk":[((25,24),(29,34)),((25,25),(27,35)),((25,24),(27,35))],
        "hit":[(None,(29,26)),((25,26),(29,34)),((24,24),(29,32))],
        "fall":[((28,29),(31,36)),(None,(31,43)),(None,(36,45))],
    }
    def row(move):
        return [(load_image(FRAMES/f"key_{move}_{i}.png"),head,hand)
                for i,(head,hand) in enumerate(points[move],1)]
    first,middle,last=row("walk")
    pack("walk",[first,shifted(first,dy=1),middle,last,shifted(last,dy=1),
                 shifted(middle,dx=-1)], [80,50,80,80,50,80],0)
    recoil,settle,_=row("hit")
    pack("hit",[recoil,settle],[80,150],0)
    knee,brace,down=row("fall")
    pack("fall",[knee,shifted(knee,dx=1,dy=1,line=39),brace,
                 shifted(down,dy=-1,line=43),down], [80,50,80,100,170],3)


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("part",choices=("idle","keys","moves"))
    args=parser.parse_args()
    FRAMES.mkdir(parents=True,exist_ok=True)
    {"idle":idle,"keys":extract,"moves":movements}[args.part]()
