#!/usr/bin/env python3
"""Prepare sprites with Pillow. Run with --help for commands and inputs."""

import argparse
from collections import Counter, deque
from dataclasses import dataclass
from functools import lru_cache
import json
import math
from pathlib import Path
from statistics import median

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
READY = ROOT / "art_ready"
PREVIEW = ROOT / "art_raw" / "preview"
PALETTE = tuple(bytes.fromhex(color) for color in (
    "14121c 26242e 3a3a4a 5b6070 8a8f9c c3c7cf f0ece0 "
    "4a2c22 855c38 b98a54 e8c08a f4d7b0 7a1f2b c4463e e8823a f0c850 "
    "2f5d3a 5ac878 16324f 2c5f8a 50a0e6 aadceb 5a2f7a d278dc"
).split())
RGB = {tuple(rgb) for rgb in PALETTE}
EMPTY = (0, 0, 0, 0)
RACES = "elf dwarf gnome goliath halfling orc tiefling dragonborn".split()
HEAD_PIVOT = (12, 12)
SKIN_SHADES = {(91, 96, 112), (138, 143, 156), (195, 199, 207)}
HEROES = "fighter wizard rogue priest barbarian bard druid monk paladin ranger sorcerer warlock".split()
MONSTERS = "guard lookout keeper".split()
PETS = "hound owl raven hawk cat rat steed_celestial steed_fey steed_fiend zombie skeleton".split()
FORMS = "wolf bear cat".split()
BEAST_MOVES = {"walk":6,"attack":6,"fall":5}
ITEM_IDS = """
cloak_protection ring_protection cloak_elvenkind boots_elvenkind gauntlets_ogre
headband_intellect amulet_health luckstone periapt_closure bracers_defense bracers_archery
war_wand shield_1 longsword_1 greataxe_1 mace_1 shortsword_1 dagger_1 shortbow_1 longbow_1
ring_evasion pearl_power wand_missiles potion_healing arrows potion_greater potion_heroism
potion_giant potion_invisibility potion_resistance antitoxin acid alchemist_fire caltrops
potion_speed boots_speed scroll_missiles scroll_cure scroll_bless scroll_misty scroll_fireball
scroll_haste scroll_revivify healer_kit
""".split()
PANEL_IDS = "book ring hold notes trace memory beat spot balance mash dodge choose sweet voice arrange fate".split()
MELEE_WEAPONS = "longsword greataxe handaxe shortsword scimitar mace staff shillelagh dagger pact".split()
WEAPONS = MELEE_WEAPONS + ["shortbow", "longbow", "shield", "arrow"]
ENCHANTED_WEAPONS = {"longsword", "greataxe", "mace", "shortsword", "dagger", "shortbow", "longbow", "shield"}
LONG_WEAPONS = {"longsword", "greataxe", "staff", "shillelagh"}
TILE_VARIANTS = ("planks", "stone", "stone_high")
TILES = ("planks stone stone_high ledge stairs water tower rail".split()
         + [f"{base}_{i}" for base in TILE_VARIANTS for i in (2, 3)])
ARCHITECTURE_TILES = [
    "wall_top", "wall_top_2", "wall_top_3", "wall_side", "wall_side_2", "wall_side_3",
    "shutter", "crate_top", "crate_side",
]
TOPOGRAPHY_TILES = "wall_corner planks_edge stone_edge water_edge shade_top shade_side".split()
FLOOR_MARKS = "puddle crack seaweed footprints bones".split()
DECOR_SIZES = {
    "torch": (16, 24), "crate": (16, 16), "barrel": (16, 16),
    "chest": (24, 16), "chest_open": (24, 16), "rope": (16, 16),
    "anchor": (24, 24), "column": (16, 32), "banner": (16, 32),
    "mirror": (16, 24), "gate": (32, 32), "gate_open": (32, 32),
    "boat": (32, 24), "rock": (16, 16), "lantern": (16, 16),
}
BUTTONS = ("button", "button_action", "button_bonus", "button_reaction")
BUTTON_STATES = ("normal", "hover", "pressed", "disabled", "selected")
INTERFACE_SIZES = {
    "menu_back": (480, 270), "panel": (48, 48), "panel_dark": (48, 48),
    "panel_paper": (48, 48), "tooltip": (32, 24), "title": (56, 24),
    "slot": (24, 24), "slot_selected": (24, 24), "key": (18, 14),
    "tab": (24, 20), "tab_active": (24, 20), "bar_frame": (32, 10),
    "bar_health": (24, 8), "bar_foe": (24, 8), "bar_turn": (24, 8),
    "bar_focus": (24, 8), "slot_full": (16, 16), "slot_empty": (16, 16),
    "seal": (16, 16), "checkbox": (16, 16), "checkbox_on": (16, 16),
    "slider": (32, 16), "slider_thumb": (16, 16), "scroll": (12, 32),
    "scroll_thumb": (12, 22), "close": (16, 16), "lock": (16, 16),
    **{f"{button}_{state}": (24, 24) for button in BUTTONS for state in BUTTON_STATES},
    **{f"arrow_{direction}": (16, 16) for direction in ("up", "down", "left", "right")},
    **{f"switch_{mode}_{state}": (18, 18) for mode in ("die", "hand")
       for state in ("on", "off")},
    **{name: (16, 16) for name in ("cursor", "cursor_attack", "cursor_talk", "cursor_no")},
}
INTERFACE_ICONS = """
attack defense roll dash withdraw reaction action bag book chat voice settings dice hand
poison stun fear prone grapple restrained blind invisible bless curse haste slow concentration
burning exhaustion
""".split()
FX_STRIKES = "steel_hit heavy_hit crit block parry miss arrow_hit wood_hit".split()
FX_ELEMENTS = "fire cold lightning thunder radiant necrotic poison acid force psychic".split()
FX_BODY = "heal shield bless curse haste poison stun sleep burning concentration concentration_break".split()
FX_GROUND = "fog web grease ice thorns roots fire silence".split()
FX_WORLD = "dust step water_splash torch_sparks embers sea_foam death summon teleport".split()


BASIC = dict(idle=4, walk=6, guard=3, hit=2, fall=5, roll=5)
SWORD = dict(left=7, right=7, over=7, thrust=6)
HEIGHT_MOVES = frozenset("idle walk guard hit left right over thrust punch palm kick cast shoot".split())
MONSTER_MOVES = {
    "guard": dict(idle=4, walk=6, windup=4, left=7, right=7, over=7, leap=5, hit=2, fall=5),
    "lookout": dict(idle=4, walk=6, windup=4, shoot=6, hit=2, fall=5),
    "keeper": dict(idle=4, walk=6, windup=4, left=7, right=7, harpoon=6, wave=6, hit=2, fall=5),
}
NEAREST = Image.Resampling.NEAREST


@dataclass(frozen=True)
class SpriteSpec:
    size: tuple[int, int]
    count: int = 1
    animated: bool = False
    grounded: bool = False
    tile: bool = False
    hero_attack: bool = False
    skin: bool = False
    connected: bool = False
    timing_only: bool = False
    allow_edge: bool = False


def hero_moves(name):
    moves = dict(BASIC)
    if name in ("fighter", "paladin", "barbarian", "rogue", "ranger", "warlock"):
        moves.update(SWORD)
    elif name == "monk":
        moves.update(punch=6, palm=6, kick=7)
    else:
        moves.update(left=7)
    if name in ("wizard", "priest", "bard", "druid", "sorcerer", "paladin", "ranger", "warlock"):
        moves["cast"] = 6
    if name in ("rogue", "ranger"):
        moves["shoot"] = 6
    return moves


@lru_cache(maxsize=1)
def spell_icon_ids():
    rows = (ROOT / "art_raw/specs/spell_icons.txt").read_text().splitlines()
    prepared = {spell for row in rows if row.strip() and not row.startswith("#")
                for spell in row.split()[2:]}
    painted = (ROOT / "art_raw/specs/i6_spell_atlases.txt").read_text().splitlines()
    wonders = {spell for row in painted if row.startswith("wonders_")
               for spell in row.split()[1:]}
    return prepared | wonders


def spec(relative):
    relative = Path(relative)
    if len(relative.parts) == 3 and relative.parts[0] == "interface" and relative.suffix == ".png":
        group, name = relative.parts[1], relative.stem
        if group == "portraits" and name in HEROES:
            return SpriteSpec((32, 32))
        if group == "icons" and name in INTERFACE_ICONS:
            return SpriteSpec((16, 16))
        if group == "spells" and name in spell_icon_ids():
            return SpriteSpec((16, 16))
    if len(relative.parts) != 2 or relative.suffix != ".png":
        raise ValueError(f"ожидается папка и имя PNG: {relative}")
    folder, name = relative.parts[0], relative.stem
    subject, _, move = name.rpartition("_")
    if folder == "interface":
        if name in INTERFACE_SIZES:
            return SpriteSpec(INTERFACE_SIZES[name], allow_edge=True)
        if name == "slot_spend":
            return SpriteSpec((16, 16), 5, animated=True, timing_only=True)
    if folder == "fx":
        if name in FX_STRIKES:
            return SpriteSpec((32, 32), 6, animated=True, timing_only=True)
        if subject in FX_ELEMENTS and move in ("bolt", "hit", "burst"):
            size, count = {"bolt": ((32, 16), 4), "hit": ((32, 32), 6), "burst": ((96, 96), 8)}[move]
            return SpriteSpec(size, count, animated=True, timing_only=True, allow_edge=move == "burst")
        if name == "fireball":
            return SpriteSpec((192, 192), 10, animated=True, timing_only=True, allow_edge=True)
        if name in FX_BODY:
            return SpriteSpec((48, 48), 6, animated=True, timing_only=True)
        if name in FX_GROUND or (move in ("2", "3") and subject in FX_GROUND):
            return SpriteSpec((32, 32), 4, animated=True, timing_only=True, allow_edge=True)
        if name in FX_WORLD:
            side, count = (48, 8) if name in ("death", "summon", "teleport") else (32, 6)
            return SpriteSpec((side, side), count, animated=True, timing_only=True)
    if folder == "dice":
        if name == "digits":
            return SpriteSpec((8, 12), 12)
        die, _, motion = name.removesuffix("_foe").partition("_")
        if die == "d20" or (die in ("d4", "d6", "d8", "d10", "d12") and not name.endswith("_foe")):
            counts = {"roll": 10, "face": 1, "crit": 8, "fail": 8} if die == "d20" else {"roll": 6, "face": 1}
            if motion in counts:
                count = counts[motion]
                return SpriteSpec((48, 48), count, animated=count > 1, timing_only=count > 1)
    if folder == "heads" and subject in HEROES and move in RACES:
        return SpriteSpec((24, 24))
    if folder == "heroes" and move == "skin":
        base = spec(relative.with_name(f"{subject}.png"))
        return SpriteSpec(base.size, base.count, skin=True)
    if folder == "heroes" and move in ("low","tall"):
        if subject in HEROES:
            side = 32 if move=="low" else 36
            return SpriteSpec((side,side),2,grounded=True)
        hero, _, action = subject.rpartition("_")
        if hero in HEROES and action in HEIGHT_MOVES and action in hero_moves(hero):
            side = 48 if move=="low" else 52
            return SpriteSpec((side,side),hero_moves(hero)[action],animated=True,
                              grounded=True,hero_attack=action not in BASIC)
    if folder in ("heroes", "monsters"):
        names = HEROES if folder == "heroes" else MONSTERS
        if name in names:
            side = 64 if name == "keeper" else 32
            return SpriteSpec((side, side), 2, grounded=True, connected=name=="keeper")
        if subject in names:
            moves = hero_moves(subject) if folder == "heroes" else MONSTER_MOVES[subject]
            if move in moves:
                side = 96 if subject == "keeper" else 48
                return SpriteSpec(
                    (side, side), moves[move], animated=True,
                    grounded=move not in ("roll", "leap", "fall", "wave"),
                    hero_attack=folder == "heroes" and move not in BASIC,
                    connected=subject=="keeper",
                )
    if folder == "weapons":
        base = name.removesuffix("_1")
        if name == "keeper_anchor":
            return SpriteSpec((32,24))
        if name in WEAPONS or (name.endswith("_1") and base in ENCHANTED_WEAPONS):
            if base in LONG_WEAPONS:
                return SpriteSpec((24, 16))
            if base == "longbow":
                return SpriteSpec((16, 24))
            return SpriteSpec((16, 16))
    if folder == "tiles" and name in TILES + ARCHITECTURE_TILES:
        return SpriteSpec((16, 16), count=2 if name == "water" else 1, tile=True)
    if folder == "tiles" and name in TOPOGRAPHY_TILES + FLOOR_MARKS:
        return SpriteSpec((16, 16), allow_edge=name in TOPOGRAPHY_TILES)
    if folder == "npc":
        if name == "mechanic":
            return SpriteSpec((32, 32), count=2, grounded=True)
        civilian = {"idle": 4, "walk": 6, "hit": 2, "fall": 5}
        if subject == "mechanic" and move in civilian:
            return SpriteSpec((48, 48), civilian[move], animated=True, grounded=move != "fall")
    if folder in ("pets","forms"):
        allowed = PETS if folder=="pets" else FORMS
        actor = name if name in allowed else subject
        side = 48 if actor.startswith("steed_") or actor=="bear" else 32
        if name in allowed:
            return SpriteSpec((side,side),2,grounded=True)
        if subject in allowed and move in BEAST_MOVES:
            return SpriteSpec((side+16,side+16),BEAST_MOVES[move],animated=True,
                              grounded=move=="walk",connected=folder=="forms" and move in ("attack","fall"))
    if folder == "items" and name in ITEM_IDS:
        return SpriteSpec((16,16))
    if folder == "ui" and name in PANEL_IDS:
        return SpriteSpec((48,48))
    if folder == "decor" and name in DECOR_SIZES:
        return SpriteSpec(DECOR_SIZES[name], count=4 if name == "torch" else 1,
                          animated=name == "torch")
    if folder == "swings":
        effects = {
            **{weapon: ("left", "over", "thrust") for weapon in MELEE_WEAPONS},
            "fist": ("punch", "palm", "kick"),
            "shortbow": ("shot",), "longbow": ("shot",), "keeper_anchor": ("left",),
        }
        if move in effects.get(subject, ()):
            side = 96 if subject == "keeper_anchor" else 64
            return SpriteSpec((side, side), 5, animated=True)
    raise ValueError(f"неизвестное имя спрайта: {relative}")


def load_image(path):
    with Image.open(path) as source:
        return source.convert("RGBA")


def remove_background(source):
    """Flood only from the image perimeter. Clean stray pink on exposed edges."""
    result = source.copy()
    width, height = result.size
    pixels = result.load()
    queue = deque((x, y) for x in range(width) for y in (0, height - 1))
    queue.extend((x, y) for y in range(1, height - 1) for x in (0, width - 1))
    seen = bytearray(width * height)

    def neighbours(x, y):
        return ((a, b) for a, b in ((x-1, y), (x+1, y), (x, y-1), (x, y+1))
                if 0 <= a < width and 0 <= b < height)

    def key(pixel):
        red, green, blue, alpha = pixel
        return alpha < 128 or (red > 166 and blue > 153 and min(red, blue) - green > 104)

    while queue:
        x, y = queue.popleft()
        index = y * width + x
        if seen[index]:
            continue
        seen[index] = 1
        if key(pixels[x, y]):
            pixels[x, y] = EMPTY
            queue.extend(neighbours(x, y))

    for y in range(height):
        for x in range(width):
            red, green, blue, alpha = pixels[x, y]
            if alpha < 128 or (red >= 235 and blue >= 221 and green <= 48):
                pixels[x, y] = EMPTY
            elif (red, green, blue) not in RGB and red > 144 and blue > 126 and min(red, blue)-green > 85 and any(
                not pixels[a, b][3] for a, b in neighbours(x, y)
            ):
                pixels[x, y] = EMPTY
            else:
                pixels[x, y] = (red, green, blue, 255)
    return result


@lru_cache(maxsize=65536)
def palette_color(rgb):
    return tuple(min(PALETTE, key=lambda swatch: sum(
        weight * (a-b)**2 for weight, a, b in zip((3, 4, 2), rgb, swatch)
    ))) + (255,)


def reduce_colors(source, size):
    """Count palette pixels in each output cell, including transparent samples."""
    swatches = {p: palette_color(p[:3]) if p[3] else EMPTY
                for _, p in source.getcolors(source.width * source.height)}
    samples = source.load()
    width, height = size
    reduced = Image.new("RGBA", size)
    for y in range(height):
        y0, y1 = y * source.height // height, (y+1) * source.height // height
        for x in range(width):
            x0, x1 = x * source.width // width, (x+1) * source.width // width
            counts = Counter(swatches[samples[a, b]]
                             for b in range(y0, max(y0+1, y1))
                             for a in range(x0, max(x0+1, x1)))
            reduced.putpixel((x, y), counts.most_common(1)[0][0])
    return reduced


def fit(source, size, content=None, align="center"):
    cleaned = remove_background(source)
    bounds = cleaned.getbbox()
    if not bounds:
        raise ValueError("после удаления фона картинка пуста")
    cropped = cleaned.crop(bounds)
    width, height = size
    max_width, max_height = content or (width - 2, height - 2)
    ratio = min(max_width / cropped.width, max_height / cropped.height)
    scaled = reduce_colors(cropped, (max(1, round(cropped.width * ratio)),
                                    max(1, round(cropped.height * ratio))))
    bounds = scaled.getbbox()
    if not bounds:
        raise ValueError("после уменьшения картинка пуста")
    scaled = scaled.crop(bounds)
    result = Image.new("RGBA", size)
    x = 1 if align == "left" else (width - scaled.width) // 2
    y = height - scaled.height - 1 if align == "feet" else (height - scaled.height) // 2
    result.paste(scaled, (x, y))
    return result


def idle_step(frame, leg_boxes=None):
    """Shift small boot patches by one pixel, keeping the lowest sole planted."""
    result = frame.copy()
    width, height = frame.size
    bottom = height - 1
    if leg_boxes is None:
        sole_start = height - max(5, height // 7)
        feet = frame.crop((0, sole_start, width, bottom)).getbbox()
        if not feet:
            raise ValueError("не найдены ноги для второго кадра")
        left, _, right, _ = feet
        centre = (left + right) // 2
        leg_boxes = [(left, sole_start, centre, bottom), (centre, sole_start, right, bottom)]
    patches = [frame.crop(box) for box in leg_boxes]
    sole_heights = [patch.getbbox()[3] if patch.getbbox() else 0 for patch in patches]
    planted = max(range(len(patches)), key=lambda index: leg_boxes[index][1] + sole_heights[index])
    for box in leg_boxes:
        result.paste(EMPTY, box)
    for index, (box, patch) in enumerate(zip(leg_boxes, patches)):
        result.alpha_composite(patch, (box[0] + (1 if index == 0 else -1),
                                       box[1] - (1 if index != planted else 0)))
    return result


def join_frames(frames):
    width, height = frames[0].size
    sheet = Image.new("RGBA", (width * len(frames), height))
    for index, frame in enumerate(frames):
        if frame.size != (width, height):
            raise ValueError(f"кадр {index}: неверный размер {frame.size}")
        sheet.paste(frame, (index * width, 0))
    return sheet


def split_frames(sheet, settings):
    width, height = settings.size
    expected = (width * settings.count, height)
    if sheet.size != expected:
        raise ValueError(f"размер {sheet.size}, ожидается {expected}")
    return [sheet.crop((index * width, 0, (index + 1) * width, height))
            for index in range(settings.count)]


def valid_point(point, size):
    return (isinstance(point, list) and len(point) == 2
            and all(type(value) is int and 0 <= value < length for value, length in zip(point, size)))


def opacity_groups(frame):
    """Opaque components, including pixels that touch at a diagonal."""
    bounds = frame.getbbox()
    if bounds is None:
        return []
    l,t,r,b = bounds
    pixels = frame.load()
    pending = {(x,y) for x in range(l,r) for y in range(t,b) if pixels[x,y][3]}
    groups = []
    while pending:
        group = [pending.pop()]
        for x,y in group:
            for dx in (-1,0,1):
                for dy in (-1,0,1):
                    neighbor = x+dx,y+dy
                    if neighbor in pending:
                        pending.remove(neighbor)
                        group.append(neighbor)
        groups.append(group)
    return sorted(groups,key=len,reverse=True)


def keep_body(frame):
    groups = opacity_groups(frame)
    if len(groups)<=1:
        return frame
    clean = frame.copy()
    for group in groups[1:]:
        for point in group:
            clean.putpixel(point,EMPTY)
    return clean


def validate(frames, settings, metadata):
    width, height = settings.size
    if settings.animated:
        if not isinstance(metadata, dict) or metadata.get("frame") != [width, height]:
            raise ValueError("размер frame в JSON не совпадает с размером кадра")
        times, points, hit = (metadata.get(key) for key in ("ms", "hand", "hit"))
        if not isinstance(times, list) or len(times) != len(frames) or any(
            type(ms) is not int or ms <= 0 for ms in times
        ):
            raise ValueError("ms: нужен один положительный целый интервал на кадр")
        if settings.timing_only:
            if set(metadata) != {"frame", "ms"}:
                raise ValueError("в этой ленте нужны только frame и ms")
        else:
            if not isinstance(points, list) or len(points) != len(frames) or any(
                not isinstance(point, list) or len(point) != 2
                or any(type(p) is not int for p in point)
                or not (0 <= point[0] < width and 0 <= point[1] < height)
                for point in points
            ):
                raise ValueError("hand: нужна одна точка внутри каждого кадра")
            if type(hit) is not int or not 0 <= hit < len(frames):
                raise ValueError("hit: номер кадра вне ленты")
            heads = metadata.get("head")
            if not isinstance(heads, list) or len(heads) != len(frames) or any(
                point is not None and not valid_point(point, (width, height)) for point in heads
            ):
                raise ValueError("head: точка внутри кадра или null для каждого кадра")
            if settings.hero_attack and (sum(times[:hit]) > 120 or not 260 <= sum(times) <= 380):
                raise ValueError("удар героя: до попадания ≤120 мс, вся лента 260–380 мс")
    elif metadata is not None:
        raise ValueError("для этого спрайта отдельный JSON не применяется")

    if settings.skin and not any(sprite.getbbox() for sprite in frames):
        raise ValueError("маска кожи полностью пуста")
    for index, sprite in enumerate(frames):
        if sprite.size != settings.size:
            raise ValueError(f"кадр {index}: размер {sprite.size}, нужно {settings.size}")
        colors = sprite.getcolors(width * height)
        palette = SKIN_SHADES if settings.skin else RGB
        if any(a not in (0, 255) or (a and (r, g, b) not in palette)
               for _, (r, g, b, a) in colors):
            raise ValueError(f"кадр {index}: цвет вне палитры или полупрозрачность")
        bbox = sprite.getbbox()
        if not bbox and settings.skin:
            continue
        if not bbox:
            raise ValueError(f"кадр {index}: пустой")
        left, top, right, bottom = bbox
        if not (settings.tile or settings.allow_edge) and (left == 0 or top == 0 or right == width or bottom == height):
            raise ValueError(f"кадр {index}: спрайт касается края")
        if settings.connected and len(groups := opacity_groups(sprite))>1:
            raise ValueError(f"кадр {index}: висящие пиксели у {min(groups[1])}")
        if settings.grounded:
            # Above-camera view can project the second planted sole three pixels higher.
            soles = sprite.crop((0, height - 4, width, height - 1)).getbbox()
            if bottom != height - 1 or not soles or not (
                soles[0] <= width * 0.65 and soles[2] >= width * 0.35
            ):
                raise ValueError(f"кадр {index}: опора смещена от нижнего центра")
        if settings.grounded and settings.animated:
            hand = tuple(metadata["hand"][index])
            if sprite.getpixel(hand)[3] != 255:
                raise ValueError(f"кадр {index}: хват на пустом месте")


def write_ready(relative, frames, metadata=None):
    settings = spec(relative)
    if len(frames) != settings.count:
        raise ValueError(f"неверное число кадров: {len(frames)}, нужно {settings.count}")
    if metadata is not None and not settings.timing_only:
        metadata.setdefault("head", [None] * len(frames))
    validate(frames, settings, metadata)
    destination = READY / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    join_frames(frames).save(destination)
    if metadata is not None:
        destination.with_suffix(".json").write_text(json.dumps(metadata, indent=2) + "\n")
    print(destination.relative_to(ROOT))


def alignment(name, settings):
    if settings.grounded:
        return "feet"
    if Path(name).parent.name == "decor" or Path(name).stem.removesuffix("_1") in ("shortbow", "longbow", "shield"):
        return "center"
    return "left"


def prepare(args):
    settings = spec(args.name)
    if settings.animated:
        raise ValueError("анимацию собирает команда strip")
    source = load_image(args.source)
    if settings.tile:
        size = (settings.size[0] * settings.count, settings.size[1])
        frames = split_frames(reduce_colors(source, size), settings)
    else:
        align = alignment(args.name, settings)
        first = fit(source, settings.size, tuple(args.content) if args.content else None, align)
        frames = [first, idle_step(first)] if settings.grounded else [first]
    write_ready(args.name, frames)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet = join_frames(frames)
    sheet.resize((sheet.width * 8, sheet.height * 8), NEAREST).save(
        PREVIEW / (Path(args.name).stem + ".png")
    )


def study_bands(sheet, count):
    """Find empty gutters even when rows in a concept sheet are uneven."""
    width = min(sheet.width, 192)
    scan = sheet.resize((width, sheet.height), NEAREST)
    pixels = scan.load()
    density = []
    for y in range(scan.height):
        occupied = 0
        for x in range(width):
            red, green, blue, alpha = pixels[x, y]
            if alpha >= 128 and not (red > 170 and blue > 145 and min(red, blue) - green > 105):
                occupied += 1
        density.append(occupied)
    nominal = sheet.height / count
    gutters = [0]
    for i in range(1, count):
        center = round(nominal * i)
        reach = round(nominal * 0.32)
        start = max(gutters[-1] + 1, center - reach)
        stop = min(sheet.height, center + reach + 1)
        gutters.append(min(range(start, stop), key=lambda y: (density[y], abs(y-center))))
    return list(zip(gutters, gutters[1:] + [sheet.height]))


def studies(args):
    """Reduce each draft in a regular row-per-asset concept sheet."""
    sheet = load_image(args.sheet)
    concepts = ROOT / "art_raw" / "concepts"
    concepts.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    settings = [spec(name) for name in args.names]
    cell_width = max(setting.size[0] for setting in settings) + 7
    cell_height = max(setting.size[1] for setting in settings) + 7
    contact = stone((args.variants * cell_width, cell_height * len(settings)))
    bands = study_bands(sheet, len(settings))
    for row, (name, setting, (y0, y1)) in enumerate(zip(args.names, settings, bands)):
        for column in range(args.variants):
            x0 = sheet.width * column // args.variants
            x1 = sheet.width * (column + 1) // args.variants
            cropped = sheet.crop((x0, y0, x1, y1))
            side = setting.size[1]
            bounds = (side - 4, side - 3) if setting.grounded else None
            align = alignment(name, setting)
            frame = fit(cropped, setting.size, bounds, align)
            frame.save(concepts / f"{Path(name).stem}_study_{column+1}.png")
            contact.alpha_composite(frame, (column * cell_width + 3,
                                            (row+1) * cell_height - frame.height - 3))
    name = "_".join(Path(name).stem for name in args.names)
    contact.resize((contact.width * 4, contact.height * 4), NEAREST).save(PREVIEW / f"{name}_studies.png")


def enchant(args):
    base, _ = read_ready(f"weapons/{args.name.removesuffix('_1')}.png")
    destination = f"weapons/{args.name.removesuffix('_1')}_1.png"
    spec(destination)
    frame = base[0]
    ice = (170, 220, 235, 255)
    rune = (80, 160, 230, 255)
    silver = (195, 199, 207)
    left, top, right, bottom = frame.getbbox()
    standing = frame.height > frame.width or Path(destination).stem.startswith(("shortbow", "shield"))
    candidates = []
    for variant in range(2):
        result = frame.copy()
        for y in range(top, bottom):
            for x in range(left, right):
                red, green, blue, alpha = frame.getpixel((x, y))
                if not alpha or (red, green, blue) == (20, 18, 28):
                    continue
                if (red, green, blue) == silver and (x + variant * y) % 3 != 0:
                    result.putpixel((x, y), ice)
                elif red >= 133 and green >= 90 and blue < 150 and (
                    (standing and x >= (left + right) // 2)
                    or (not standing and x >= left + (right - left) // 3)
                ):
                    result.putpixel((x, y), rune if (x + y + variant) % 3 else ice)
        axis = (top, bottom) if standing else (left, right)
        for step in range(2 + variant, axis[1] - axis[0] - 2, 4):
            pixel = (right - 2, top + step) if standing else (left + step, (top + bottom) // 2)
            if frame.getpixel(pixel)[3] and frame.getpixel(pixel)[:3] != (20, 18, 28):
                result.putpixel(pixel, rune)
        if Path(destination).stem in ("shortsword_1", "dagger_1"):
            x = left + (right - left) // 2 + variant
            y = (top + bottom) // 2
            for point, color in (((x, y), ice), ((x-1, y+1), rune), ((x+1, y+1), rune)):
                if frame.getpixel(point)[3] and frame.getpixel(point)[:3] != (20, 18, 28):
                    result.putpixel(point, color)
        candidates.append(result)
        result.save(ROOT / "art_raw" / "concepts" / f"{Path(destination).stem}_study_{variant+1}.png")
    write_ready(destination, [candidates[args.variant - 1]])


def strip(args):
    metadata = dict(frame=list(spec(args.name).size), ms=args.ms, hit=args.hit,
                    hand=[list(point) for point in args.hand])
    if args.head is not None:
        metadata["head"] = [None if point == "null" else list(map(int, point.split(",")))
                            for point in args.head]
    write_ready(args.name, [load_image(p) for p in args.frames], metadata)


def read_ready(relative):
    path = READY / relative
    settings = spec(relative)
    with Image.open(path) as source:
        if source.mode != "RGBA" or source.format != "PNG":
            raise ValueError("ожидается PNG RGBA")
        frames = split_frames(source, settings)
    sidecar = path.with_suffix(".json")
    metadata = json.loads(sidecar.read_text()) if sidecar.exists() else None
    validate(frames, settings, metadata)
    return frames, metadata


def check_anchors(path):
    data = json.loads(path.read_text())
    if not isinstance(data, dict) or data.get("frame") != [24, 24] or tuple(data.get("pivot", ())) != HEAD_PIVOT:
        raise ValueError("anchors.json: нужен холст 24×24 и центр [12, 12]")
    anchors = data.get("heroes")
    if not isinstance(anchors, dict) or set(anchors) != set(HEROES):
        raise ValueError("anchors.json: нужны точки для всех 12 стоек")
    for hero, points in anchors.items():
        if not isinstance(points, list) or len(points) != 2 or any(
            not valid_point(point, (32, 32)) for point in points
        ):
            raise ValueError(f"{hero}: неверны две точки привязки стойки")
    heights = data.get("heights",{})
    if not isinstance(heights,dict):
        raise ValueError("heights: ожидается словарь стоек")
    variants = {path.stem for kind in ("low","tall") for path in (READY/"heroes").glob(f"*_{kind}.png")
                if path.stem.removesuffix(f"_{kind}") in HEROES}
    if set(heights) != variants:
        raise ValueError("heights: нужна точка головы для каждой низкой и высокой стойки")
    for actor,points in heights.items():
        canvas = spec(f"heroes/{actor}.png").size
        if not isinstance(points,list) or len(points)!=2 or not all(valid_point(p,canvas) for p in points):
            raise ValueError(f"{actor}: неверны точки головы для роста")


def native_crown(standing, box, tilt=0):
    crown = standing.crop(tuple(box))
    if tilt:
        crown = crown.rotate(tilt, resample=NEAREST, expand=True)
    return crown.crop(crown.getbbox())


def validate_crown(frame, crown, position):
    x, y = position
    if not (1 <= x < frame.width-crown.width and 1 <= y < frame.height-crown.height):
        raise ValueError("голова выходит за границу кадра")
    pixels, fragment = frame.load(), crown.load()
    for row in range(crown.height):
        for col in range(crown.width):
            wanted = fragment[col,row]
            if wanted[3] and pixels[x+col,y+row] != wanted:
                raise ValueError(f"головной убор отличается от родного размера у ({x+col}, {y+row})")


def check_head_sizes():
    """Compare the measured native head pieces, including rotated falls and rolls."""
    manifest = ROOT / "art_raw" / "frames" / "head_sizes.json"
    if not manifest.is_file():
        return []
    data = json.loads(manifest.read_text())
    errors = []
    for hero, profile in data.items():
        standing, _ = read_ready(f"heroes/{hero}.png")
        for move, samples in profile["motions"].items():
            relative = f"heroes/{hero}_{move}.png"
            frames, _ = read_ready(relative)
            if len(samples) != len(frames):
                errors.append(f"{relative}: замеры головы не покрывают все кадры")
                continue
            for i, (frame, sample) in enumerate(zip(frames,samples)):
                if sample is None:
                    continue
                try:
                    x, y, degrees = sample
                    crown = native_crown(standing[0],profile["crop"],degrees)
                    validate_crown(frame,crown,(x,y))
                except (TypeError, ValueError) as error:
                    errors.append(f"{relative}, кадр {i}: {error}")
    return errors


def trunk_width(frame, joint):
    band = frame.getchannel("A").crop((0,joint[1]+3,frame.width,joint[1]+12))
    alpha = band.load()
    return median(sum(alpha[x,y] > 0 for x in range(band.width)) for y in range(band.height))


def validate_stance_scale(frames, metadata, stance, anchors, move):
    """Measure standing reach separately from the outline of an upraised arm."""
    boxes = [frame.getbbox() for frame in stance]
    standing_height = max(bottom - top for _, top, _, bottom in boxes)
    reach = max((box[3] - 1 - point[1] for box, point in zip(boxes, anchors)), default=None)
    width = max((trunk_width(f,p) for f,p in zip(stance,anchors)),default=None)
    for index, (frame, head, hand) in enumerate(zip(frames, metadata["head"], metadata["hand"])):
        _, top, _, bottom = frame.getbbox()
        if head is not None and reach is not None:
            # One pixel of pitch is allowed in the overhead anticipation. Raised hands
            # can extend past the head, while the distance down to the soles stays fixed.
            extra = 1 if move == "over" else 2
            if bottom - 1 - head[1] > reach + extra:
                raise ValueError(f"кадр {index}: корпус и ноги выше стойки")
            if move == "over" and 0 < index < metadata["hit"]-1:
                if trunk_width(frame,head) > width+2:
                    raise ValueError(f"кадр {index}: корпус в замахе шире стойки")
            hand_raised = hand[1] <= head[1] - 2 or move == "over"
            if not hand_raised and bottom - top > standing_height + 2:
                raise ValueError(f"кадр {index}: силуэт выше стойки без поднятой руки")
        elif bottom - top > standing_height + 3:
            raise ValueError(f"кадр {index}: силуэт выше стойки без точки головы")


def check_stance_scales(sprites, anchors):
    for path, (frames, metadata) in sprites.items():
        if path.parent.name not in ("heroes", "monsters", "npc", "pets", "forms") or metadata is None:
            continue
        actor, _, move = path.stem.rpartition("_")
        stance_name = actor
        if path.parent.name=="heroes" and move in ("low","tall"):
            tag=move
            actor, _, move = actor.rpartition("_")
            stance_name=f"{actor}_{tag}"
        stance = sprites.get(path.with_name(f"{stance_name}.png"))
        if stance is None:
            yield f"{path}: нет стойки для проверки роста"
            continue
        try:
            joints = anchors.get(stance_name, ())
            if actor == "keeper":
                joints = ((35,16),(35,16))
            elif actor == "guard" and move == "over":
                joints = ((18,8),(18,8))
            validate_stance_scale(frames, metadata, stance[0], joints, move)
        except ValueError as error:
            yield f"{path}: {error}"


def check_height_strips(sprites):
    for actor in HEROES:
        for move in hero_moves(actor):
            if move not in HEIGHT_MOVES:
                continue
            base = Path("heroes")/f"{actor}_{move}.png"
            if base not in sprites:
                continue
            _, metadata = sprites[base]
            mask = base.with_name(f"{base.stem}_skin.png") in sprites
            for label in ("low","tall"):
                variant = base.with_name(f"{base.stem}_{label}.png")
                if variant not in sprites:
                    yield f"{variant}: отсутствует лента роста"
                    continue
                _, notes = sprites[variant]
                if notes["hit"]!=metadata["hit"] or notes["ms"]!=metadata["ms"]:
                    yield f"{variant}: темп отличается от основной ленты"
                if mask and variant.with_name(f"{variant.stem}_skin.png") not in sprites:
                    yield f"{variant}: отсутствует маска кожи"


def icon_silhouette(icon):
    """Match a silhouette without color, padding, reflection or right-angle rotation."""
    alpha = icon.getchannel("A")
    alpha = alpha.crop(alpha.getbbox())
    orientations = (alpha, alpha.transpose(Image.Transpose.FLIP_LEFT_RIGHT))
    return min((view.size, view.tobytes()) for base in orientations
               for view in (base, base.transpose(Image.Transpose.ROTATE_90),
                            base.transpose(Image.Transpose.ROTATE_180),
                            base.transpose(Image.Transpose.ROTATE_270)))


def check_icon_silhouettes(sprites):
    shapes = {}
    for name, (frames, _) in sprites.items():
        if name.parts[:2] not in (("interface", "icons"), ("interface", "spells")):
            continue
        silhouette = icon_silhouette(frames[0])
        if silhouette in shapes:
            yield f"одинаковые силуэты: {shapes[silhouette]} и {name}"
        shapes[silhouette] = name


def check(_args):
    errors = []
    sprites = {}
    anchors = {}
    images = sorted(READY.rglob("*.png"))
    for path in images:
        relative = path.relative_to(READY)
        try:
            sprites[relative] = read_ready(relative)
        except (OSError, ValueError) as error:
            errors.append(f"{relative}: {error}")
    for path in sorted(READY.rglob("*.json")):
        if path.relative_to(READY).as_posix() == "heads/anchors.json":
            try:
                check_anchors(path)
                document=json.loads(path.read_text())
                anchors={**document["heroes"],**document.get("heights",{})}
            except (OSError, ValueError, TypeError) as error:
                errors.append(str(error))
        elif not path.with_suffix(".png").is_file():
            errors.append(f"{path.relative_to(READY)}: JSON без PNG")
    if not images:
        errors.append("в art_ready нет PNG")
    fireball = sprites.get(Path("fx/fireball.png"))
    if fireball:
        frames, metadata = fireball
        peak = max(frames, key=lambda frame: frame.getchannel("A").histogram()[255])
        if peak.getbbox() != (0, 0, 192, 192):
            errors.append("fx/fireball.png: пик должен достигать всех четырёх краёв")
        elapsed = 0
        for frame, ms in zip(frames, metadata["ms"]):
            if elapsed + ms > 200 and frame.crop((74, 76, 119, 117)).getbbox():
                errors.append("fx/fireball.png: центр должен освободиться к 200 мс")
                break
            elapsed += ms
    if not errors:
        errors.extend(check_icon_silhouettes(sprites))
        errors.extend(check_stance_scales(sprites, anchors))
        errors.extend(check_height_strips(sprites))
        try:
            errors.extend(check_head_sizes())
        except (KeyError, OSError, ValueError, TypeError) as error:
            errors.append(f"замеры головы: {error}")
    if errors:
        raise ValueError("\n".join(errors))
    print(f"check: {len(images)} файлов без ошибок")


def sword_trail():
    """A tapered screen-space crescent. Angles increase downward."""
    arcs = [(-39, -6, 2.6), (-55, 15, 5), (-48, 55, 6.0),
            (-8, 62, 4.2), (26, 65, 1.8)]
    frames = []
    for index, (start, end, thickness) in enumerate(arcs):
        canvas = Image.new("RGBA", (64, 64))
        for y in range(8, 58):
            for x in range(32, 58):
                angle = math.degrees(math.atan2(y - 32, x - 32))
                if not start <= angle <= end:
                    continue
                progress = (angle - start) / (end - start)
                taper = math.sin(math.pi * progress) ** 0.7
                edge = 23.3 + 0.8 * taper
                radius = math.hypot(x - 32, y - 32)
                if not edge - thickness*taper <= radius <= edge:
                    continue
                if index >= 3 and (x * 13 + y * 7) % 11 < (3 if index == 3 else 6):
                    continue
                if edge - radius < 1.25:
                    color = "f0ece0" if index in (1, 2) else "aadceb"
                else:
                    color = "aadceb" if edge - radius < 3 else "5b6070"
                canvas.putpixel((x, y), tuple(bytes.fromhex(color)) + (255,))
        for xy in {1: [(55, 25)], 2: [(57, 29), (57, 35), (51, 17), (53, 16)], 3: [(55, 51)], 4: [(47, 56)]}.get(index, ()):
            canvas.putpixel(xy, (170, 220, 235, 255))
        frames.append(canvas)
    write_ready("swings/longsword_left.png", frames, {
        "frame": [64, 64], "ms": [10, 20, 80, 40, 20],
        "hit": 2, "hand": [[32, 32] for _ in frames],
    })


# Dark interior, midtone, and bright edge in the ART.md palette.
TRAIL_COLORS = {
    "longsword": (6.0, "5b6070", "aadceb", "f0ece0"),
    "greataxe": (9.0, "855c38", "e8823a", "f0ece0"),
    "handaxe": (5.0, "855c38", "c3c7cf", "f0ece0"),
    "shortsword": (2.6, "5b6070", "50a0e6", "f0ece0"),
    "scimitar": (3.8, "5b6070", "aadceb", "f0ece0"),
    "mace": (8.0, "4a2c22", "855c38", "e8c08a"),
    "staff": (4.6, "855c38", "b98a54", "f0ece0"),
    "shillelagh": (5.4, "2f5d3a", "5ac878", "f0ece0"),
    "dagger": (2.0, "5a2f7a", "8a8f9c", "f0ece0"),
    "pact": (4.8, "3a3a4a", "5a2f7a", "d278dc"),
    "keeper_anchor": (11.0, "4a2c22", "855c38", "e8823a"),
}
LEFT_SWEEP = [(-61, -32), (-67, 4), (-55, 57), (-10, 64), (22, 67)]
OVER_SWEEP = [(-127, -96), (-121, -49), (-108, 11), (-42, 34), (-3, 35)]


def hex_pixel(color):
    return tuple(bytes.fromhex(color)) + (255,)


def arc_pixels(canvas, angles, radius, thickness, tones, phase, weapon, offset=(0, 0)):
    start, end = angles
    center = canvas.width // 2
    margin = int(radius) + 2
    shades = [hex_pixel(color) for color in tones]
    for y in range(center - margin, center + margin + 1):
        for x in range(center - margin, center + margin + 1):
            dx, dy = x - center - offset[0], y - center - offset[1]
            angle = math.degrees(math.atan2(dy, dx))
            if start > angle or angle > end:
                continue
            progress = (angle - start) / (end - start)
            taper = math.sin(math.pi * progress)**(0.32 if weapon == "mace" else 0.7)
            grit = (x * 7 + y * 11) % 13
            if phase > 2 and grit < (phase - 2) * 3:
                continue
            edge = radius - 0.7 + 0.7 * taper
            if weapon == "greataxe" and grit < 4:
                edge -= 1
            if weapon == "pact":
                # Narrow flame tongues grow out of the rim and travel along it.
                edge += 2.0 * max(0, math.sin((angle - 8 * phase) / 4.8))**2
            distance = edge - math.hypot(dx, dy)
            if 0 <= distance <= thickness * taper:
                tone = 2 if distance < 1.1 else 1 if distance < 2.8 else 0
                if weapon == "keeper_anchor" and distance > 4 and int(angle / 8) % 2 == 0:
                    tone = 1
                canvas.putpixel((x, y), shades[tone])


def sweep_effect(weapon, move, phase, size):
    canvas = Image.new("RGBA", (size, size))
    radius = 42 if size == 96 else 24
    center = size // 2
    width, *tones = TRAIL_COLORS[weapon]
    width *= (0.40, 0.70, 1.0, 0.62, 0.28)[phase]
    if move == "thrust":
        if phase < 3:
            tip = center + (12, 19, 24)[phase]
            base = center + (4, 6, 10)[phase]
            reach = max(2 if phase == 2 else 1, round(width / 2))
            pen = ImageDraw.Draw(canvas)
            pen.polygon([(base,center), (tip-7,center-1), (tip-4,center-reach),
                         (tip-2,center-reach), (tip,center-1), (tip,center+1),
                         (tip-2,center+reach), (tip-4,center+reach), (tip-7,center+1)],
                        fill="#" + tones[0])
            pen.polygon([(base+3,center),(tip-3,center-1),(tip,center),
                         (tip-3,center+1)],fill="#" + tones[1])
            pen.line((tip-2,center,tip,center),fill="#" + tones[2])
            if phase == 2:
                pen.point([(tip+2,center-2),(tip+3,center-3),(tip+2,center+2)],
                          fill="#" + tones[2])
            if weapon == "scimitar" and phase >= 1:
                pen.line((base + 2, center + 3, tip - 1, center - 3), fill="#" + tones[1])
            elif weapon == "mace":
                for offset in (-3, 3):
                    pen.ellipse((tip - 5, center + offset - 1, tip - 2, center + offset + 1),
                                fill="#" + tones[0])
        else:
            for i in range(4 - phase + 1):
                canvas.putpixel((center + radius - (i * 3), center + (i % 3) - 1),
                                hex_pixel(tones[i % 2]))
        return canvas
    start, end = (OVER_SWEEP if move == "over" else LEFT_SWEEP)[phase]
    if weapon in ("dagger", "handaxe"):
        midpoint = (start + end) / 2
        start, end = midpoint + (start - midpoint) * 0.55, midpoint + (end - midpoint) * 0.55
    arc_pixels(canvas, (start, end), radius, width, tones, phase, weapon)
    if weapon == "scimitar":
        cross = (5, -2) if move == "over" else (3, 5)
        arc_pixels(canvas, (start - 16, end + 8), radius - 5, width * 0.7, tones,
                   phase, weapon, cross)
    if weapon in ("staff", "shillelagh"):
        arc_pixels(canvas, (start + 119, min(179, end + 119)), radius - 7, width,
                   tones, phase, weapon, (-1, -1))
    if phase >= 1 and weapon in ("greataxe", "mace", "shillelagh", "pact", "keeper_anchor"):
        for i in range((2, 4, 5, 3, 2)[phase]):
            phi = math.radians(end - (i * 13) + (3 if i % 2 else 0))
            r = radius + (i % 3) + (1 if phase > 2 else 0)
            x, y = round(center + r * math.cos(phi)), round(center + r * math.sin(phi))
            canvas.putpixel((x, y), hex_pixel(tones[(i + phase) % 3]))
            if weapon in ("mace", "shillelagh") and phase in (2, 3):
                canvas.putpixel((x - 1, y + 1), hex_pixel(tones[1]))
    return canvas


def contact_effect(subject, move, phase):
    canvas = Image.new("RGBA", (64, 64))
    pen = ImageDraw.Draw(canvas)
    middle = 32
    if move == "shot":
        high = 9 if subject == "longbow" else 6
        x = middle + (8, 11, 13, 15, 17)[phase]
        color = ("#855c38", "#8a8f9c", "#f0ece0", "#c3c7cf", "#8a8f9c")[phase]
        if phase < 3:
            pen.line([(x-4, middle-high), (x, middle), (x-4, middle+high)], fill=color)
        pen.point((min(62, x + 2 * (phase + 1)), middle), fill=color)
        if phase == 2:
            pen.line((x+4,middle,x+8,middle),fill="#f0ece0")
            pen.point((x+7,middle-2),fill="#aadceb")
        if subject == "longbow" and phase in (1, 2, 3):
            pen.line([(x-3, middle-high+2), (x+3, middle), (x-3, middle+high-2)],
                     fill="#50a0e6")
    else:
        radii = {"punch": (3, 4), "palm": (3, 7), "kick": (7, 5)}
        rx, ry = radii[move]
        x = middle + (10, 13, 17, 18, 19)[phase]
        if move == "palm":
            x += 4
        rx += max(0, phase - 1)
        tone = ("#855c38", "#b98a54", "#f0ece0", "#c3c7cf", "#855c38")[phase]
        if phase < 3:
            pen.ellipse((x-rx,middle-ry,x+rx,middle+ry),outline=tone,
                        width=3 if phase == 2 else 1)
            if phase == 2:
                pen.arc((x-rx-1,middle-ry-1,x+rx+1,middle+ry+1),-80,40,
                        fill="#aadceb" if move == "palm" else "#e8c08a",width=1)
        elif phase == 3:
            pen.arc((x-rx,middle-ry,x+rx,middle+ry),-140,120,fill=tone,width=2)
        if phase >= 2:
            pen.point([(x + rx + 1, middle - 3), (x + 1, middle + ry + 2)], fill=tone)
    return canvas


def build_trails(args):
    if not args.all:
        sword_trail()
        return
    for weapon in TRAIL_COLORS:
        moves = ("left",) if weapon == "keeper_anchor" else ("left", "over", "thrust")
        for move in moves:
            if weapon == "longsword" and move == "left":
                sword_trail()
                continue
            size = 96 if weapon == "keeper_anchor" else 64
            save_effect(f"{weapon}_{move}", [sweep_effect(weapon, move, i, size) for i in range(5)])
    for subject, moves in (("fist", ("punch", "palm", "kick")), ("shortbow", ("shot",)),
                           ("longbow", ("shot",))):
        for move in moves:
            save_effect(f"{subject}_{move}", [contact_effect(subject, move, i) for i in range(5)])


def save_effect(name, frames):
    width, height = frames[0].size
    write_ready(f"swings/{name}.png", frames, {
        "frame": [width, height], "ms": [10, 20, 90, 40, 20], "hit": 2,
        "hand": [[width // 2, height // 2] for _ in frames],
    })


def floor_tile(name, variant):
    """A periodically aligned 16px tile, with details confined off its uniform edges."""
    width = height = 16
    base = name[:-2] if name.endswith(("_2", "_3")) else name
    if base == "water":
        water = Image.new("RGBA", (width, height), "#16324f")
        pen = ImageDraw.Draw(water)
        for x, y, length in ((1, 2, 4), (11, 4, 3), (6, 8, 4), (3, 13, 4), (13, 11, 2)):
            phase = variant % 2
            for step in range(length):
                pen.point(((x + step + 2 * phase) % width, y), fill="#2c5f8a")
        return water

    if base == "rail":
        rail = Image.new("RGBA", (width, height))
        pen = ImageDraw.Draw(rail)
        pen.rectangle((0, 4, 15, 7), fill="#14121c")
        pen.line((0, 5, 15, 5), fill="#855c38")
        pen.rectangle((3, 2, 5, 13), fill="#14121c")
        pen.line((4, 3, 4, 12), fill="#b98a54" if variant % 2 else "#855c38")
        pen.rectangle((10, 5, 12, 11), fill="#4a2c22")
        return rail

    tile = Image.new("RGBA", (width, height), "#3a3a4a")
    pen = ImageDraw.Draw(tile)
    if base == "planks":
        pen.rectangle((0, 0, 15, 15), fill="#4a2c22")
        for y in (1, 9):
            pen.line((0, y, 15, y), fill="#26242e")
        # Keep joins at least a pixel from the boundary across all variants.
        joints = ((5, 10), (10, 4), (7, 12))[variant % 3]
        for row, joint in enumerate(joints):
            y = 1 + row * 8
            pen.line((joint, y + 1, joint, min(15, y + 5)), fill="#26242e")
            pen.point((joint - 2, y + 3), fill="#26242e")
            pen.point((joint + 2, y + 3), fill="#26242e")
        if variant % 3 == 0:
            pen.line((2, 6, 5, 6), fill="#855c38")
        else:
            x = 3 + variant % 3 * 3
            pen.line((x, 12, x + 2, 12), fill="#855c38")
    elif base in ("stone", "stone_high", "tower"):
        for row in (0, 8):
            pen.line((0, row, 15, row), fill="#26242e")
            pen.line((0, row + 1, 15, row + 1), fill="#5b6070")
            x = 5 if row == 0 else 12
            pen.line((x, row + 1, x, row + 7), fill="#26242e")
            pen.line((x + 1, row + 2, x + 1, row + 6), fill="#5b6070")
        if base != "stone":
            pen.line((1, 2, 4, 2), fill="#5b6070")
            pen.line((6, 10, 10, 10), fill="#5b6070")
        if base == "tower":
            pen.line((2, 5, 2, 7), fill="#5b6070")
            pen.line((14, 10, 14, 13), fill="#26242e")
        if variant % 3 == 0:
            pen.point([(2, 5), (9, 11), (8, 11)], fill="#5b6070")
        elif variant % 3 == 1:
            pen.line([(8, 3), (10, 4), (10, 6), (12, 6)], fill="#26242e")
            pen.point((11, 5), fill="#5b6070")
        else:
            pen.point([(2, 4), (3, 5), (13, 13), (14, 13), (14, 14)], fill="#2f5d3a")
            pen.point((8, 11), fill="#8a8f9c")
    elif base == "ledge":
        pen.rectangle((0, 0, 15, 4), fill="#5b6070")
        pen.line((0, 1, 15, 1), fill="#8a8f9c")
        pen.line((0, 5, 15, 5), fill="#26242e")
        pen.rectangle((0, 10, 15, 15), fill="#26242e")
        pen.line((6, 7, 6, 14), fill="#14121c")
        pen.line((12, 6, 12, 9), fill="#26242e")
        pen.point((3 if variant else 12, 3), fill="#3a3a4a")
    elif base == "stairs":
        for y in (0, 5, 10, 15):
            pen.line((0, y, 15, y), fill="#26242e")
            if y + 1 < height:
                pen.line((0, y + 1, 15, y + 1), fill="#8a8f9c" if y == 0 else "#5b6070")
        pen.point((6 if variant else 11, 7), fill="#26242e")
    return tile


def tileset(_args):
    for name in TILES:
        variant = int(name[-1])-1 if name.endswith(("_2", "_3")) else 0
        chosen = floor_tile(name, variant)
        alternative = floor_tile(name, variant + 1)
        concepts = ROOT / "art_raw" / "concepts"
        chosen.save(concepts / f"{name}_tile_study_1.png")
        alternative.save(concepts / f"{name}_tile_study_2.png")
        write_ready(f"tiles/{name}.png", [chosen, alternative] if name == "water" else [chosen])

    panel = Image.new("RGBA", (96 * 3, 96))
    for panel_index, base in enumerate(TILE_VARIANTS):
        tiles = [read_ready(f"tiles/{base}{suffix}.png")[0][0] for suffix in ("", "_2", "_3")]
        for x in range(6):
            for y in range(6):
                variant = (x * 7 + y * 13 + (x*y) % 5) % 3
                panel.alpha_composite(tiles[variant], (panel_index * 96 + x * 16, y * 16))
    panel.resize((panel.width * 4, panel.height * 4), NEAREST).save(PREVIEW / "tile_field.png")


def stone(size):
    image = Image.new("RGBA", size, "#3a3a4a")
    draw = ImageDraw.Draw(image)
    for row, y in enumerate(range(-4, size[1], 12)):
        for column, x in enumerate(range(-8 * (row % 2), size[0], 16)):
            shade = ("#515565", "#525665", "#4d5160")[(row + 2 * column) % 3]
            draw.rectangle((x + 1, y + 1, x + 15, y + 11), fill=shade)
            draw.line((x + 2, y + 1, x + 14, y + 1), fill="#606573")
            draw.point((x + 6, y + 7), fill="#666a78")
            draw.point((x + 12, y + 5), fill="#454958")
    return image


def planks(size):
    image = Image.new("RGBA", size, "#4a2c22")
    draw = ImageDraw.Draw(image)
    for row, y in enumerate(range(0, size[1], 6)):
        for column, x in enumerate(range(-9 * (row % 3), size[0], 23)):
            fill = ("#74533c", "#664633", "#805d42")[(row + 2 * column) % 3]
            draw.rectangle((x + 1, y + 1, x + 22, y + 5), fill=fill)
            draw.line((x + 3, y + 2, x + 12, y + 2), fill="#937153")
            draw.point((x + 3, y + 4), fill="#26242e")
    return image


def lineup(args):
    frames = [read_ready(name)[0][0] for name in args.names]
    row_height = max(frame.height for frame in frames) + 8
    width = sum(frame.width + 9 for frame in frames)
    size = width, row_height
    scene = Image.new("RGBA", (width, row_height * 3), "#515565")
    scene.alpha_composite(stone(size))
    scene.alpha_composite(planks(size), (0, row_height))
    x = 4
    for frame in frames:
        y = row_height - frame.height - 4
        silhouette = Image.new("RGBA", frame.size, "#14121c")
        silhouette.putalpha(frame.getchannel("A"))
        for row, image in enumerate((frame, frame, silhouette)):
            scene.alpha_composite(image, (x, y + row_height * row))
        x += frame.width + 9
    PREVIEW.mkdir(parents=True, exist_ok=True)
    destination = PREVIEW / f"{args.name}.png"
    scene.resize((scene.width * args.scale, scene.height * args.scale), NEAREST).save(destination)


def position(times, elapsed):
    for index, duration in enumerate(times):
        if elapsed < duration:
            return index
        elapsed -= duration
    return None


def rotate_at(image, pivot, angle, point, size):
    """Place and rotate around an exact integer pixel in the preview canvas."""
    canvas = Image.new("RGBA", size)
    canvas.paste(image, (point[0] - pivot[0], point[1] - pivot[1]))
    return canvas.rotate(-angle, resample=NEAREST, center=(point[0] + .5, point[1] + .5))


def reach_scale(body_size, hit_hand, sword_tip, radius, aim):
    """Match the preview's trail to the sword's screen-space reach."""
    x = hit_hand[0] - body_size[0] // 2
    y = hit_hand[1] - body_size[1] // 2
    if aim:
        span = math.sqrt(max(1, radius**2 - x**2))
        reach = abs(y + math.sin(math.radians(aim)) * sword_tip)
        return 1, max(0.25, reach / span)
    span = math.sqrt(max(1, radius**2 - y**2))
    return (x + sword_tip) / span, 1


def aim_at_weapon(effect, body_size, hand, length, blade_angle, aim, mirror, move):
    """Rotate the center-based trail so its bright border meets the sword point."""
    center = effect.width // 2
    radius = 42 if effect.width == 96 else 24
    reference_angle = 12 if move == "over" else 0
    candidates = [(x-center, y-center) for y in range(effect.height) for x in range(effect.width)
                  if effect.getpixel((x,y))[3] and radius-4 <= math.hypot(x-center,y-center) <= radius+1]
    if not candidates:
        return aim, (1,1)
    fx, fy = min(candidates, key=lambda point: (
        abs(math.degrees(math.atan2(point[1],point[0]))-reference_angle), -math.hypot(*point)))
    if mirror:
        fx = -fx
    radians = math.radians(aim + (180-blade_angle if mirror else blade_angle))
    px = (body_size[0]-1-hand[0] if mirror else hand[0]) - body_size[0]//2
    py = hand[1] - body_size[1]//2
    px += length * math.cos(radians)
    py += length * math.sin(radians)
    angle = math.degrees(math.atan2(py, px) - math.atan2(fy, fx))
    scale = max(0.25, math.hypot(px, py) / math.hypot(fx, fy))
    return angle, (scale,scale)


def render_pose(body, sword, effect, hand, sword_angle, aim, mirror, scale=(1, 1), trail_aim=None, grip=(2, 7), trail_offset=(0, 0)):
    width, height = body.width+28, body.height+24
    origin = (body.width//2+13, body.height//2+8)
    scene = stone((width, height))
    if mirror:
        body = body.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        hand = (body.width - 1 - hand[0], hand[1])
        sword = sword.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        grip = (sword.width - 1 - grip[0], grip[1])
        sword_angle = -sword_angle
        if effect is not None:
            effect = effect.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    offset = (origin[0] - body.width // 2, origin[1] - body.height // 2)
    if effect is not None:
        pivot = ((effect.width - 1 if mirror else effect.width) - effect.width // 2, effect.height // 2)
        trail_origin = tuple(point + delta for point, delta in zip(origin, trail_offset))
        layer = rotate_at(effect, pivot, aim if trail_aim is None else trail_aim, trail_origin, scene.size)
        if scale != (1, 1):
            layer = layer.resize((round(width * scale[0]), round(height * scale[1])), NEAREST)
            aligned = Image.new("RGBA", scene.size)
            aligned.paste(layer, tuple(p - round(p * factor) for p, factor in zip(origin, scale)))
            layer = aligned
        occupied = Image.new("L", scene.size)
        occupied.paste(body.getchannel("A"), offset)
        clearance = occupied.filter(ImageFilter.MaxFilter(3))
        layer.putalpha(ImageChops.subtract(layer.getchannel("A"), clearance))
        scene.alpha_composite(layer)
    scene.alpha_composite(rotate_at(sword, grip, aim + sword_angle,
                                    (offset[0] + hand[0], offset[1] + hand[1]), scene.size))
    scene.alpha_composite(body, offset)
    return scene


def preview_grip(relative, frame):
    weapon = Path(relative).stem.removesuffix("_1")
    if weapon in ("shortbow", "longbow"):
        y = frame.height // 2
        return max(x for x in range(frame.width) if frame.getpixel((x,y))[3]), y
    return 2, 7


def gif_durations(milliseconds, factor=1):
    """Round frame boundaries to centiseconds without creating zero-length frames."""
    total = max(len(milliseconds),(sum(milliseconds)*factor+5)//10)
    elapsed = previous = 0
    result = []
    for i, duration in enumerate(milliseconds):
        elapsed += duration*factor
        remaining = len(milliseconds)-i-1
        boundary = min(total-remaining,max(previous+1,(elapsed+5)//10))
        result.append(10*(boundary-previous))
        previous = boundary
    return result


def show(args):
    body, body_info = read_ready(args.body)
    empty_hand = args.weapon == "-"
    sword = [Image.new("RGBA",(16,16))] if empty_hand else read_ready(args.weapon)[0]
    effect, fx_info = read_ready(args.effect)
    if args.reverse_sweep:
        reversed_frames = []
        for frame in effect:
            aligned = Image.new("RGBA", frame.size)
            aligned.alpha_composite(frame.transpose(Image.Transpose.FLIP_TOP_BOTTOM), (0, 1))
            reversed_frames.append(aligned)
        effect = reversed_frames
    if body_info is None or fx_info is None:
        raise ValueError("телу и следу нужны данные по кадрам")
    body_times, fx_times = body_info["ms"], fx_info["ms"]
    grip = preview_grip(args.weapon, sword[0])
    angles = args.angles
    if len(angles) != len(body_times):
        raise ValueError("нужен один угол меча на каждый кадр тела")
    delay = sum(body_times[:body_info["hit"]]) - sum(fx_times[:fx_info["hit"]])
    changes = sorted(set(
        [0] + [sum(body_times[:i]) for i in range(1, len(body_times)+1)]
        + [delay + sum(fx_times[:i]) for i in range(len(fx_times)+1)
           if 0 <= delay + sum(fx_times[:i]) <= sum(body_times)]
    ))
    name = Path(args.body).stem
    PREVIEW.mkdir(parents=True, exist_ok=True)
    right_frames = []
    for direction, aim, mirror in (
        ("right", 0, False), ("left", 0, True), ("up", -90, False), ("down", 90, False)
    ):
        radius = 42 if effect[0].width == 96 else 24
        tip = 0 if empty_hand else sword[0].getbbox()[2] - 1 - grip[0]
        peak = body_info["hit"]
        scale = reach_scale(body[0].size, body_info["hand"][peak], tip, radius, aim)
        move = Path(args.effect).stem.rsplit("_",1)[-1]
        trail_aim = None
        trail_offset = (0, 0)
        if move == "shot" or empty_hand:
            px, py = getattr(args,"contact",None) or body_info["hand"][peak]
            if mirror:
                px = body[0].width - 1 - px
            angle = math.radians(aim + (180 if mirror else 0))
            offset = 17 if empty_hand else 12
            trail_offset = (round(px - body[0].width//2 - offset * math.cos(angle)),
                            round(py - body[0].height//2 - offset * math.sin(angle)))
            scale = (1,1)
        if move in ("over", "thrust"):
            trail_aim, scale = aim_at_weapon(effect[fx_info["hit"]], body[0].size,
                                              body_info["hand"][peak], tip, angles[peak],
                                              aim, mirror, move)
        timeline = []
        for start in changes[:-1]:
            frame = position(body_times, start)
            trail = position(fx_times, start-delay) if start >= delay else None
            timeline.append(render_pose(body[frame], sword[0], effect[trail] if trail is not None else None,
                                        body_info["hand"][frame], angles[frame], aim, mirror, scale, trail_aim, grip, trail_offset))
        durations = [end-start for start, end in zip(changes, changes[1:])]
        if direction == "right":
            right_frames = [timeline[changes.index(sum(body_times[:i]))] for i in range(len(body))]
        copies = [im.resize((im.width * 6, im.height * 6), NEAREST) for im in timeline]
        for factor, suffix in ((1, ""), (4, "_slow")):
            copies[0].save(PREVIEW / f"{name}_{direction}{suffix}.gif", save_all=True,
                           append_images=copies[1:], loop=0, disposal=2,
                           duration=gif_durations(durations,factor))
        if direction == "right":
            timeline[0].save(PREVIEW / f"{name}_size.gif", save_all=True,
                             append_images=timeline[1:], loop=0, disposal=2,
                             duration=gif_durations(durations))
    sheet = join_frames(right_frames)
    sheet.resize((sheet.width * 8, sheet.height * 8), NEAREST).save(PREVIEW / f"{name}_frames.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True)
    prep = commands.add_parser("prepare", help="выравнять стойку, предмет или плитку")
    prep.add_argument("source", type=Path)
    prep.add_argument("name", help="путь внутри art_ready, например heroes/fighter.png")
    prep.add_argument("--content", type=int, nargs=2, metavar=("WIDTH", "HEIGHT"))
    prep.set_defaults(action=prepare)
    draft = commands.add_parser("studies", help="разобрать лист с вариантами на маленькие эскизы")
    draft.add_argument("sheet", type=Path)
    draft.add_argument("names", nargs="+")
    draft.add_argument("--variants", type=int, choices=(2, 4), default=4)
    draft.set_defaults(action=studies)
    magic = commands.add_parser("enchant", help="два варианта рун на форме обычного оружия")
    magic.add_argument("name")
    magic.add_argument("--variant", type=int, choices=(1, 2), default=1)
    magic.set_defaults(action=enchant)
    packing = commands.add_parser("strip", help="собрать PNG и JSON из кадров")
    packing.add_argument("name")
    packing.add_argument("frames", type=Path, nargs="+")
    packing.add_argument("--ms", type=int, nargs="+", required=True)
    packing.add_argument("--hit", type=int, required=True)
    packing.add_argument("--hand", type=int, nargs=2, action="append", required=True)
    packing.add_argument("--head", nargs="+", help="по одной точке x,y или null на кадр")
    packing.set_defaults(action=strip)
    commands.add_parser("check", help="проверить art_ready").set_defaults(action=check)
    trails = commands.add_parser("trail", help="нарисовать один след меча или весь набор")
    trails.add_argument("--all", action="store_true")
    trails.set_defaults(action=build_trails)
    preview = commands.add_parser("show", help="собрать GIF и лист кадров")
    preview.add_argument("body")
    preview.add_argument("weapon")
    preview.add_argument("effect")
    preview.add_argument("--angles", type=int, nargs="+", default=[-58, -126, -81, -37, 0, 47, 65])
    preview.add_argument("--reverse-sweep", action="store_true", help="отразить след снизу вверх")
    preview.set_defaults(action=show)
    commands.add_parser("tileset", help="плитки и три поля 6×6").set_defaults(action=tileset)
    compare = commands.add_parser("lineup", help="ряд на камне, досках и в силуэте")
    compare.add_argument("name", type=lambda value: Path(value).stem)
    compare.add_argument("names", nargs="+")
    compare.add_argument("--scale", type=int, default=3, choices=range(1, 9))
    compare.set_defaults(action=lineup)
    args = parser.parse_args()
    try:
        args.action(args)
    except (ValueError, OSError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
