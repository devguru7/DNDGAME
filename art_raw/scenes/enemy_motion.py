"""Build separate warning, attack and reaction strips from drawn enemy keys."""

import argparse
import json
from pathlib import Path
import sys

from PIL import Image, ImageDraw

sys.path.insert(0,str(Path(__file__).resolve().parents[2]))
from tools.sprites import (EMPTY, MONSTER_MOVES, NEAREST, PREVIEW, ROOT, gif_durations, keep_body,
                           load_image, read_ready, show, spec, stone, write_ready)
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
        frames = [keep_body(frame) if actor=="keeper" else frame for frame,_,_ in poses]
        for i,frame in enumerate(frames,1):
            frame.save(folder/f"{move}_{i}.png")
        write_ready(f"monsters/{actor}_{move}.png",frames,{
            "frame":list(size),"ms":ms,"hit":hit,
            "hand":[clamp_hand(frame,pose[2]) for frame,pose in zip(frames,poses,strict=True)],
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
    if actor == "lookout":
        draw,release,restore = key("shoot")
        pack("shoot",[ready,draw,shift_upper(draw,-1,0,hips),
                      release,restore,shift_upper(restore,dy=1,line=hips)],
             [25,55,25,95,65,60],3)
        return

    for move in ("left","right"):
        prep,blow,tail = key(move)
        pack(move,[relaxed,prep,shift_upper(prep,1,1,hips),
                   shift_upper(blow,-4,-1,hips+2),blow,tail,shift_upper(tail,0,1,hips)],
             [35,80,35,45,150,85,100],4)
    prep,throw,returning = key("harpoon")
    pack("harpoon",[ready,prep,shift_upper(throw,-6,2,hips+1),throw,
                    returning,shift_upper(returning,-2,1,hips)],
         [45,75,40,130,95,85],3)
    raised,impact,ground = key("wave")
    body,head,hand = ground
    # Trim the brown remnant behind the planted pose before making its follow-through.
    patch=Image.new("1",body.size)
    ImageDraw.Draw(patch).polygon([(17,78),(28,78),(32,81),(33,86),(33,93),(17,93)],fill=1)
    body.paste(EMPTY,(0,0,*body.size),patch)
    for y in range(78,87):
        for x in range(27,35):
            if patch.getpixel((x-1,y)) and body.getpixel((x,y))[3]:
                body.putpixel((x,y),(20,18,28,255))
                break
    ground=body,head,hand
    pack("wave",[relaxed,raised,shift_upper(impact,-2,-4,hips+1),impact,
                 ground,shift_upper(ground,1,2,hips)],
         [45,95,45,165,95,85],3)


def make_anchor():
    # The keeper wields the same forged head as the loose anchor on the dock.
    head = read_ready("decor/anchor.png")[0][0].copy()
    head.putpixel((22,11),EMPTY)
    head = head.rotate(135,NEAREST,expand=True)
    head = head.crop(head.getbbox())
    folder = ROOT/"art_raw"/"concepts"
    drafts = []
    for length in (8,11):
        weapon = Image.new("RGBA",(32,24))
        pen = ImageDraw.Draw(weapon)
        pen.line((2,7,length+5,9),fill="#14121c",width=4)
        for x in range(2,length+4,3):
            y = 7+(x-2)//5
            pen.line((x,y,x+2,y),fill="#5b6070")
            pen.point((x,y-1),fill="#8a8f9c")
            pen.point((x+1,y+1),fill="#855c38")
        weapon.alpha_composite(head,(length,4))
        weapon.save(folder/f"keeper_anchor_study_{len(drafts)+1}.png")
        drafts.append(weapon)
    write_ready("weapons/keeper_anchor.png",[drafts[1]])


def harpoon_preview():
    frames,meta = read_ready("monsters/keeper_harpoon.png")
    anchor = read_ready("weapons/keeper_anchor.png")[0][0]
    sequence = []
    for i,(frame,(x,y)) in enumerate(zip(frames,meta["hand"])):
        scene = stone((166,104))
        origin = (5,2)
        scene.alpha_composite(frame,origin)
        x,y = x+origin[0],y+origin[1]
        if i >= meta["hit"]:
            tip = x+(14,35,52)[i-meta["hit"]]
            pen = ImageDraw.Draw(scene)
            pen.line((x,y,tip,y),fill="#14121c",width=3)
            for link in range(x+1,tip,4):
                pen.line((link,y,link+2,y),fill="#8a8f9c")
                pen.point((link+1,y+1),fill="#855c38")
            scene.alpha_composite(anchor,(tip-2,y-7))
        sequence.append(scene)
    for rate,factor,name in ((1,1,"size"),(4,4,"slow")):
        show = [frame.resize((frame.width*factor,frame.height*factor),NEAREST) for frame in sequence]
        show[0].save(PREVIEW/f"keeper_harpoon_{name}.gif",save_all=True,
                     append_images=show[1:],loop=0,disposal=2,
                     duration=gif_durations(meta["ms"],rate))


def previews(actor):
    gallery("monsters",actor,MONSTER_MOVES[actor])
    if actor == "keeper":
        for move in ("left","right"):
            show(argparse.Namespace(body=f"monsters/keeper_{move}.png",
                 weapon="weapons/keeper_anchor.png",effect="swings/keeper_anchor_left.png",
                 reverse_sweep=move=="right",angles=ANGLES[move]))
        harpoon_preview()
        (PREVIEW/"keeper_motions.md").write_text(
            "# Хранитель\n\n[Кадры](keeper_motions.png) · [Якорь, обычная скорость](keeper_left_size.gif) · "
            "[Запуск гарпуна и цепь](keeper_harpoon_size.gif) · [Волна](keeper_wave_body.gif)\n\n"
            "Оранжевая линза сохраняет форму. Удар якорем тяжёлый, звенья цепи видны на дуге, "
            "гарпун идёт по прямой, а для волны обе руки опускаются к полу.\n",
            encoding="utf-8")
        return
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
    parser.add_argument("actor",choices=("lookout","keeper"))
    parser.add_argument("configuration",type=Path)
    parser.add_argument("--extract-only",action="store_true")
    args=parser.parse_args()
    profile=json.loads(args.configuration.read_text())
    side=spec(f"monsters/{args.actor}_idle.png").size[0]
    folder=extract(args.actor,profile["atlases"],side)
    if not args.extract_only:
        assemble(args.actor,folder,profile)
        if args.actor == "keeper":
            make_anchor()
        previews(args.actor)


if __name__=="__main__":
    main()
