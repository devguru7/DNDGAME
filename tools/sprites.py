#!/usr/bin/env python3
"""Prepare sprites with Pillow. Run with --help for commands and inputs."""

import argparse
from collections import Counter, deque
from dataclasses import dataclass
from functools import lru_cache
import json
import math
from pathlib import Path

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
HEROES = "fighter wizard rogue priest barbarian bard druid monk paladin ranger sorcerer warlock".split()
MONSTERS = "guard lookout keeper".split()
WEAPONS = "longsword greataxe handaxe shortsword scimitar mace staff shillelagh dagger shortbow longbow".split()
LONG_WEAPONS = {"longsword", "greataxe", "staff", "shillelagh"}
TILES = "planks stone stone_high ledge stairs water tower rail".split()
BASIC = dict(idle=4, walk=6, guard=3, hit=2, fall=5, roll=5)
SWORD = dict(left=7, right=7, over=7, thrust=6)
MONSTER_MOVES = {
    "guard": dict(idle=4, walk=6, windup=4, left=7, right=7, leap=5, hit=2, fall=5),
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


def spec(relative):
    relative = Path(relative)
    if len(relative.parts) != 2 or relative.suffix != ".png":
        raise ValueError(f"ожидается папка и имя PNG: {relative}")
    folder, name = relative.parts[0], relative.stem
    subject, _, move = name.rpartition("_")
    if folder in ("heroes", "monsters"):
        names = HEROES if folder == "heroes" else MONSTERS
        if name in names:
            side = 64 if name == "keeper" else 32
            return SpriteSpec((side, side), 2, grounded=True)
        if subject in names:
            moves = hero_moves(subject) if folder == "heroes" else MONSTER_MOVES[subject]
            if move in moves:
                side = 96 if subject == "keeper" else 48
                return SpriteSpec(
                    (side, side), moves[move], animated=True,
                    grounded=move not in ("roll", "leap", "fall", "wave"),
                    hero_attack=folder == "heroes" and move not in BASIC,
                )
    if folder == "weapons" and name in WEAPONS:
        return SpriteSpec((24, 16) if name in LONG_WEAPONS else (16, 16))
    if folder == "tiles" and name in TILES:
        return SpriteSpec((16, 16), count=2 if name == "water" else 1, tile=True)
    if folder == "swings":
        effects = {
            **{weapon: ("left", "over", "thrust") for weapon in WEAPONS[:-2] + ["pact"]},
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
        if not isinstance(points, list) or len(points) != len(frames) or any(
            not isinstance(point, list) or len(point) != 2
            or any(type(p) is not int for p in point)
            or not (0 <= point[0] < width and 0 <= point[1] < height)
            for point in points
        ):
            raise ValueError("hand: нужна одна точка внутри каждого кадра")
        if type(hit) is not int or not 0 <= hit < len(frames):
            raise ValueError("hit: номер кадра вне ленты")
        if settings.hero_attack and (sum(times[:hit]) > 120 or not 260 <= sum(times) <= 380):
            raise ValueError("удар героя: до попадания ≤120 мс, вся лента 260–380 мс")
    elif metadata is not None:
        raise ValueError("для этого спрайта отдельный JSON не применяется")

    for index, sprite in enumerate(frames):
        if sprite.size != settings.size:
            raise ValueError(f"кадр {index}: размер {sprite.size}, нужно {settings.size}")
        colors = sprite.getcolors(width * height)
        if any(a not in (0, 255) or (a and (r, g, b) not in RGB)
               for _, (r, g, b, a) in colors):
            raise ValueError(f"кадр {index}: цвет вне палитры или полупрозрачность")
        bbox = sprite.getbbox()
        if not bbox:
            raise ValueError(f"кадр {index}: пустой")
        left, top, right, bottom = bbox
        if not settings.tile and (left == 0 or top == 0 or right == width or bottom == height):
            raise ValueError(f"кадр {index}: спрайт касается края")
        if settings.grounded:
            soles = sprite.crop((0, height - 3, width, height - 1)).getbbox()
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
    validate(frames, settings, metadata)
    destination = READY / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    join_frames(frames).save(destination)
    if metadata is not None:
        destination.with_suffix(".json").write_text(json.dumps(metadata, indent=2) + "\n")
    print(destination.relative_to(ROOT))


def prepare(args):
    settings = spec(args.name)
    if settings.animated:
        raise ValueError("анимацию собирает команда strip")
    source = load_image(args.source)
    if settings.tile:
        size = (settings.size[0] * settings.count, settings.size[1])
        frames = split_frames(reduce_colors(source, size), settings)
    else:
        align = "feet" if settings.grounded else "left"
        first = fit(source, settings.size, tuple(args.content) if args.content else None, align)
        frames = [first, idle_step(first)] if settings.grounded else [first]
    write_ready(args.name, frames)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet = join_frames(frames)
    sheet.resize((sheet.width * 8, sheet.height * 8), NEAREST).save(
        PREVIEW / (Path(args.name).stem + ".png")
    )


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
    for row, (name, setting) in enumerate(zip(args.names, settings)):
        y0 = sheet.height * row // len(settings)
        y1 = sheet.height * (row + 1) // len(settings)
        for column in range(args.variants):
            x0 = sheet.width * column // args.variants
            x1 = sheet.width * (column + 1) // args.variants
            cropped = sheet.crop((x0, y0, x1, y1))
            side = setting.size[1]
            bounds = (side - 4, side - 3) if setting.grounded else None
            align = "feet" if setting.grounded else "left"
            frame = fit(cropped, setting.size, bounds, align)
            frame.save(concepts / f"{Path(name).stem}_study_{column+1}.png")
            contact.alpha_composite(frame, (column * cell_width + 3,
                                            (row+1) * cell_height - frame.height - 3))
    name = "_".join(Path(name).stem for name in args.names)
    contact.resize((contact.width * 4, contact.height * 4), NEAREST).save(PREVIEW / f"{name}_studies.png")


def strip(args):
    metadata = dict(frame=list(spec(args.name).size), ms=args.ms, hit=args.hit,
                    hand=[list(point) for point in args.hand])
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


def check(_args):
    errors = []
    images = sorted(READY.rglob("*.png"))
    for path in images:
        relative = path.relative_to(READY)
        try:
            read_ready(relative)
        except (OSError, ValueError) as error:
            errors.append(f"{relative}: {error}")
    for path in sorted(READY.rglob("*.json")):
        if not path.with_suffix(".png").is_file():
            errors.append(f"{path.relative_to(READY)}: JSON без PNG")
    if not images:
        errors.append("в art_ready нет PNG")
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


def render_pose(body, sword, effect, hand, sword_angle, aim, mirror, scale=(1, 1)):
    width, height = 76, 72
    origin = (37, 32)
    scene = stone((width, height))
    if mirror:
        body = body.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        hand = (body.width - 1 - hand[0], hand[1])
        sword = sword.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
        grip = (sword.width - 3, 7)
        sword_angle = -sword_angle
        if effect is not None:
            effect = effect.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    else:
        grip = (2, 7)
    offset = (origin[0] - body.width // 2, origin[1] - body.height // 2)
    if effect is not None:
        pivot = ((effect.width - 1 if mirror else effect.width) - effect.width // 2, effect.height // 2)
        layer = rotate_at(effect, pivot, aim, origin, scene.size)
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


def show(args):
    body, body_info = read_ready(args.body)
    sword, _ = read_ready(args.weapon)
    effect, fx_info = read_ready(args.effect)
    if body_info is None or fx_info is None:
        raise ValueError("телу и следу нужны данные по кадрам")
    body_times, fx_times = body_info["ms"], fx_info["ms"]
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
        tip = sword[0].getbbox()[2] - 1 - 2
        scale = reach_scale(body[0].size, body_info["hand"][body_info["hit"]], tip, radius, aim)
        timeline = []
        for start in changes[:-1]:
            frame = position(body_times, start)
            trail = position(fx_times, start-delay) if start >= delay else None
            timeline.append(render_pose(body[frame], sword[0], effect[trail] if trail is not None else None,
                                        body_info["hand"][frame], angles[frame], aim, mirror, scale))
        durations = [end-start for start, end in zip(changes, changes[1:])]
        if direction == "right":
            right_frames = [timeline[changes.index(sum(body_times[:i]))] for i in range(len(body))]
        copies = [im.resize((im.width * 6, im.height * 6), NEAREST) for im in timeline]
        for factor, suffix in ((1, ""), (4, "_slow")):
            copies[0].save(PREVIEW / f"{name}_{direction}{suffix}.gif", save_all=True,
                           append_images=copies[1:], loop=0, disposal=2,
                           duration=[duration * factor for duration in durations])
        if direction == "right":
            timeline[0].save(PREVIEW / f"{name}_size.gif", save_all=True,
                             append_images=timeline[1:], loop=0, disposal=2, duration=durations)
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
    packing = commands.add_parser("strip", help="собрать PNG и JSON из кадров")
    packing.add_argument("name")
    packing.add_argument("frames", type=Path, nargs="+")
    packing.add_argument("--ms", type=int, nargs="+", required=True)
    packing.add_argument("--hit", type=int, required=True)
    packing.add_argument("--hand", type=int, nargs=2, action="append", required=True)
    packing.set_defaults(action=strip)
    commands.add_parser("check", help="проверить art_ready").set_defaults(action=check)
    commands.add_parser("trail", help="нарисовать след longsword left").set_defaults(
        action=lambda _args: sword_trail())
    preview = commands.add_parser("show", help="собрать GIF и лист кадров")
    preview.add_argument("body")
    preview.add_argument("weapon")
    preview.add_argument("effect")
    preview.add_argument("--angles", type=int, nargs="+", default=[-58, -126, -81, -37, 0, 47, 65])
    preview.set_defaults(action=show)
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
