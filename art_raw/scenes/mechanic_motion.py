"""Keep the mechanic a civilian through a walk, recoil and fall."""

import argparse
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import ROOT, PREVIEW, NEAREST, fit, load_image, read_ready, stone, write_ready
from fighter_motion import clamp_hand, in_canvas, lean


SOURCE = ROOT / "art_raw" / "concepts"
FRAMES = ROOT / "art_raw" / "frames" / "mechanic_motion"

# Sleeve shapes traced over the already drawn arms at 48 px. The warm skin
# at the face and fingertips stays outside these patches.
SLEEVES = {
    "walk": [
        [[(16,31),(20,27),(24,28),(24,31),(20,35),(17,34)]],
        [[(17,30),(20,28),(23,27),(23,30),(21,34),(17,34)]],
        [[(19,28),(25,27),(26,30),(28,34),(25,35),(22,33)]],
    ],
    "hit": [
        [[(16,31),(18,27),(23,27),(23,30),(22,33),(16,33)],
         [(25,29),(28,27),(28,31),(26,32)]],
        [[(15,30),(19,28),(22,28),(22,31),(19,33),(15,32)]],
    ],
    "fall": [
        [[(20,34),(22,31),(26,31),(26,36),(25,39),(23,39)]],
        [[(21,35),(25,34),(28,35),(28,41),(24,41),(21,38)]],
        [[(25,37),(28,35),(30,36),(28,40),(30,43),(27,44),(25,43)]],
    ],
}
CLOTH = {
    (185,138,84,255): (91,96,112,255),
    (232,192,138,255): (138,143,156,255),
    (244,215,176,255): (195,199,207,255),
}


def add_sleeves(image, boundaries):
    mask = Image.new("1",image.size)
    pen = ImageDraw.Draw(mask)
    for boundary in boundaries:
        pen.polygon(boundary,fill=1)
    for y in range(image.height):
        for x in range(image.width):
            if mask.getpixel((x,y)) and (pixel := image.getpixel((x,y))) in CLOTH:
                image.putpixel((x,y),CLOTH[pixel])
    return image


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
        "hit":[(None,(29,26)),((25,26),(29,34))],
        "fall":[((28,29),(31,36)),(None,(31,43)),(None,(36,45))],
    }
    def row(move):
        return [(add_sleeves(load_image(FRAMES/f"key_{move}_{i}.png"),sleeves),head,hand)
                for i,((head,hand),sleeves) in enumerate(zip(points[move],SLEEVES[move],strict=True),1)]
    first,middle,last=row("walk")
    pack("walk",[first,shifted(first,dy=1),middle,last,shifted(last,dy=1),
                 shifted(middle,dx=-1)], [80,50,80,80,50,80],0)
    recoil,settle=row("hit")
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
