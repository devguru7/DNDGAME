"""Build the ordinary and quarter-speed previews for each finished hero."""

import argparse
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from tools.sprites import HEROES, PREVIEW, ROOT, hero_moves, show
from motion_gallery import gallery


GEAR = {
    "fighter": ("Воин", "longsword"), "wizard": ("Маг", "staff"),
    "rogue": ("Плут", "dagger"), "barbarian": ("Варвар", "greataxe"),
    "priest": ("Жрец", "mace"), "ranger": ("Следопыт", "scimitar"),
    "paladin": ("Паладин", "longsword"), "monk": ("Монах", "-"),
    "warlock": ("Колдун", "pact"), "sorcerer": ("Чародей", "dagger"),
    "bard": ("Бард", "dagger"), "druid": ("Друид", "shillelagh"),
}

ANGLES = {
    "left": [-58,-126,-81,-37,0,47,65],
    "right": [58,126,81,37,0,-47,-65],
    "over": [-60,-110,-90,-40,12,35,20],
    "thrust": [0]*6, "shoot": [0]*6,
    "punch": [0]*6, "palm": [0]*6, "kick": [0]*7,
}
NAMES = {
    "idle":"Стойка","walk":"Шаг","guard":"Блок","hit":"Реакция на удар",
    "fall":"Падение","roll":"Перекат","cast":"Заклинание","left":"Слева направо",
    "right":"Снизу вверх","over":"Сверху","thrust":"Выпад","shoot":"Выстрел",
    "punch":"Кулак","palm":"Ладонь","kick":"Нога",
}


def row(hero,move):
    key=f"{hero}_{move}"
    links=[f"[1×]({key}_{direction}.gif) / [¼×]({key}_{direction}_slow.gif)"
           for direction in ("right","left","up","down")]
    return "| " + " | ".join([NAMES[move],*links]) + " |"


def previews(hero, note):
    label, weapon=GEAR[hero]
    moves=hero_moves(hero)
    configuration = ROOT / "art_raw" / "frames" / f"{hero}_motion.json"
    contacts = json.loads(configuration.read_text()).get("contacts",{}) if configuration.exists() else {}
    gallery("heroes",hero,moves)
    ordinary=[f"[{NAMES[move]}]({hero}_{move}_body.gif)"
              for move in moves if move not in ANGLES]
    text=[f"# {label}\n",f"[Лист движений]({hero}_motions.png)\n"," · ".join(ordinary)+"\n",
          "| Приём | Вправо | Влево | Вверх | Вниз |",
          "| --- | --- | --- | --- | --- |"]
    for move in moves:
        if move not in ANGLES:
            continue
        item=weapon
        if move=="shoot":
            item="shortbow" if hero=="rogue" else "longbow"
        effect_name="fist" if item=="-" else item
        effect_part={"right":"left","shoot":"shot"}.get(move,move)
        show(argparse.Namespace(
            body=f"heroes/{hero}_{move}.png",
            weapon="-" if item=="-" else f"weapons/{item}.png",
            effect=f"swings/{effect_name}_{effect_part}.png",
            reverse_sweep=move=="right", angles=ANGLES[move],
            contact=contacts[move][-1] if move in contacts else None,
        ))
        text.append(row(hero,move))
    if note:
        text.extend(["",note])
    (PREVIEW/f"{hero}_motions.md").write_text("\n".join(text)+"\n")


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("hero",choices=HEROES)
    cli.add_argument("--note",default="")
    args=cli.parse_args()
    previews(args.hero,args.note)
