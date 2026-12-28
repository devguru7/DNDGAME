"""Build separate warning, attack and reaction strips from drawn enemy keys."""

import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import EMPTY, MONSTER_MOVES, PREVIEW, load_image, read_ready, show, spec, write_ready
from fighter_motion import clamp_hand, in_canvas
from guard_motion import raised_hand, shift_upper
from hero_motion import extract
from hero_previews import ANGLES
from motion_gallery import gallery


def assemble(actor,folder,profile):
    standing,_ = read_ready(f"monsters/{actor}.png")
    size = spec(f"monsters/{actor}_idle.png").size
    native = tuple(profile["head_anchor"])
    window = profile["head_crop"]
    crown = standing[0].crop(window)
    origin = ((size[0]-standing[0].width)//2,size[1]-1-standing[0].getbbox()[3])
    ready_head = tuple(x+y for x,y in zip(origin,native))
    relaxed,other = [(in_canvas(frame,size),ready_head,profile["rest_hand"]) for frame in standing]

    def key(move):
        for index,(head,hand) in enumerate(profile["key_points"][move],1):
            frame = load_image(folder/f"key_{move}_{index}.png")
            if head is not None:
                x,y = head[0]+window[0]-native[0],head[1]+window[1]-native[1]
                frame.paste(EMPTY,(x,y,x+crown.width,y+crown.height))
                frame.alpha_composite(crown,(x,y))
            yield frame,head,hand

    def pack(move,poses,ms,hit):
        frames = [frame for frame,_,_ in poses]
        for i,frame in enumerate(frames,1):
            frame.save(folder/f"{move}_{i}.png")
        write_ready(f"monsters/{actor}_{move}.png",frames,{
            "frame":list(size),"ms":ms,"hit":hit,
            "hand":[clamp_hand(frame,hand) for frame,_,hand in poses],
            "head":[list(head) if head is not None else None for _,head,_ in poses],
        })

    hips = size[1]-14
    pack("idle",[relaxed,shift_upper(relaxed,dy=1,line=hips),
                 other,shift_upper(other,dy=-1,line=hips)],[190,160,170,160],0)
    step,cross,follow = key("walk")
    pack("walk",[step,shift_upper(step,dy=1,line=hips),cross,
                 follow,shift_upper(follow,dy=1,line=hips),shift_upper(cross,-1,0,hips)],
         [80,55,80,80,55,80],0)
    ready,draw,hold = key("windup")
    pack("windup",[ready,draw,raised_hand(hold,-1),raised_hand(hold,1)],[110,130,80,80],2)
    recoil,settle,_ = key("hit")
    pack("hit",[recoil,settle],[90,130],0)
    knee,low,lay = key("fall")
    pack("fall",[knee,shift_upper(knee,1,2,size[1]-11),low,
                 shift_upper(lay,dy=-1,line=size[1]-5),lay],[80,60,70,105,195],3)
    draw,release,restore = key("shoot")
    pack("shoot",[ready,draw,shift_upper(draw,-1,0,hips),
                  release,restore,shift_upper(restore,dy=1,line=hips)],
         [25,55,25,95,65,60],3)


def previews(actor):
    gallery("monsters",actor,MONSTER_MOVES[actor])
    show(argparse.Namespace(body=f"monsters/{actor}_shoot.png",
         weapon="weapons/shortbow.png",effect="swings/shortbow_shot.png",
         reverse_sweep=False,angles=ANGLES["shoot"]))
    (PREVIEW/f"{actor}_motions.md").write_text(
        "# Дозорный\n\n[Лист кадров](lookout_motions.png) · [Обычный выстрел](lookout_shoot_size.gif) · "
        "[Замедленный выстрел](lookout_shoot_right_slow.gif)\n\n"
        "Оранжевая щель в капюшоне и подзорная труба у пояса держат силуэт. "
        "При натяжении кисть догоняет корпус, две последние фазы предупреждения дрожат вокруг одной позы.\n",
        encoding="utf-8")


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("actor",choices=("lookout",))
    parser.add_argument("configuration",type=Path)
    parser.add_argument("--extract-only",action="store_true")
    args=parser.parse_args()
    profile=json.loads(args.configuration.read_text())
    folder=extract(args.actor,profile["atlases"])
    if not args.extract_only:
        assemble(args.actor,folder,profile)
        previews(args.actor)


if __name__=="__main__":
    main()
