#!/usr/bin/env python3
"""Plays the bard's phrases on a plucked string, gives the druid's beasts and spells their
voices, the monk's blows their weight, the paladin's light its ring, the ranger's bow and
hound theirs, every element of the sorcerer its own voice, the warlock's patron a bell under water, and writes all of it to game/assets/sounds.

    python3 tools/sounds/build.py

Every ability has a rhythm of its own, so it is known by ear before the words are read.
The strings are computed (Karplus and Strong's plucked string), nothing is recorded or
taken from elsewhere. Standard library only; the same script gives the same bytes.
"""
import array, math, os, random, wave

RATE = 22050
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'game', 'assets', 'sounds')
STEPS = {'C': 0, 'C#': 1, 'D': 2, 'D#': 3, 'E': 4, 'F': 5, 'F#': 6, 'G': 7, 'G#': 8, 'A': 9, 'A#': 10, 'B': 11}


def pitch(name):
    return 440.0 * 2 ** ((STEPS[name[:-1]] + 12 * int(name[-1]) - 57) / 12)


def pluck(track, at, note, loud=0.6, ring=0.996, bright=0.5, cents=0.0):
    """One string: a burst of noise goes round a delay line and loses its edge."""
    hz = pitch(note) * 2 ** (cents / 1200)
    period = RATE / hz
    size = int(period - 0.5)
    tune = period - size - 0.5
    slow = (1 - tune) / (1 + tune)  # an all-pass keeps the pitch between two samples
    dice = random.Random(note + str(at))
    line, last = [], 0.0
    for _ in range(size):
        last += bright * (dice.uniform(-1, 1) - last)
        line.append(last)
    middle = sum(line) / size
    pick = max(1, size // 5)  # plucked at a fifth of its length
    line = [line[i] - middle - 0.6 * (line[i - pick] - middle) for i in range(size)]
    top = max(abs(x) for x in line) or 1.0
    line = [x / top for x in line]
    start = int(at * RATE)
    before = held_in = held_out = 0.0
    for i in range(len(track) - start):
        now = line[i % size]
        track[start + i] += now * loud
        smooth = ring * 0.5 * (now + before)
        before = now
        held_out = slow * smooth + held_in - slow * held_out
        held_in = smooth
        line[i % size] = held_out


def breath(track, points, low, high, loud):
    """A whisper: noise between two pitches whose strength follows [(time, 0..1), ...]."""
    dice = random.Random(3)
    a = b = 0.0
    k1, k2 = 1 - math.exp(-TAU * high / RATE), 1 - math.exp(-TAU * low / RATE)
    for i in range(len(track)):
        t = i / RATE
        level = 0.0
        for (t0, v0), (t1, v1) in zip(points, points[1:]):
            if t0 <= t < t1:
                level = v0 + (v1 - v0) * (t - t0) / (t1 - t0)
        a += k1 * (dice.uniform(-1, 1) - a)
        b += k2 * (a - b)
        track[i] += (a - b) * level * loud


TAU = 2 * math.pi


def body(track):
    """The wooden box answers at two low pitches."""
    out = list(track)
    for hz, width, share in ((185.0, 70.0, 0.5), (390.0, 160.0, 0.35)):
        r, w = math.exp(-math.pi * width / RATE), TAU * hz / RATE
        c1, c2 = 2 * r * math.cos(w), -r * r
        gain = share * (1 - r) * math.sqrt(1 - 2 * r * math.cos(2 * w) + r * r)  # the peak is exactly the share
        y1 = y2 = 0.0
        for i, x in enumerate(track):
            y = gain * x + c1 * y1 + c2 * y2
            y1, y2 = y, y1
            out[i] += y
    return out


def echo(track, late, share):
    shift = int(late * RATE)
    for i in range(shift, len(track)):
        track[i] += track[i - shift] * share


def write(name, seconds, play, loud=0.6, box=True, family=None):
    track = [0.0] * int(seconds * RATE)
    play(track)
    if box:
        track = body(track)
    top = max(abs(x) for x in track) / 1.8
    track = [math.tanh(x / top) for x in track]  # the first snap of a string must not hide its tone
    top = max(abs(x) for x in track)
    fade = int(0.12 * RATE)
    data = array.array('h', (int(32767 * loud * x / top * min(1.0, (len(track) - i) / fade)) for i, x in enumerate(track)))
    path = os.path.join(OUT, '%s_%s.wav' % (family or ('song' if box else 'wild'), name))
    with wave.open(path, 'wb') as out:
        out.setnchannels(1); out.setsampwidth(2); out.setframerate(RATE)
        out.writeframes(data.tobytes())
    print('%-9s %.2f s %6d bytes' % (name, seconds, os.path.getsize(path)))


def inspire(track):  # a call to march: short, short, long, and the chord
    for at, notes, loud in ((0.0, ['D4'], 0.7), (0.15, ['D4'], 0.55), (0.30, ['F#4', 'D3'], 0.8), (0.60, ['A4'], 0.7), (0.78, ['D5', 'A4', 'F#4', 'D3'], 1.0)):
        for i, note in enumerate(notes):
            pluck(track, at + i * 0.012, note, loud, 0.9972, 0.55)


def mock(track):  # a limping tease and a sour last note
    for at, note, loud in ((0.0, 'G4', 0.8), (0.17, 'E4', 0.6), (0.26, 'A4', 0.9), (0.43, 'G4', 0.7), (0.52, 'E4', 0.9), (0.53, 'D#4', 0.6)):
        pluck(track, at, note, loud, 0.989, 0.8)


def whispers(track):  # two notes that never agree, faster and faster
    at, gap = 0.0, 0.25
    for i in range(10):
        pluck(track, at, ['D#3', 'A3'][i % 2], 0.35 + 0.06 * i, 0.994, 0.3)
        at += gap
        gap *= 0.8
    breath(track, [(0.0, 0.0), (0.5, 0.35), (1.05, 1.0), (1.55, 0.0)], 900.0, 3800.0, 1.7)


def pattern(track):  # six even notes that go round and round
    for i in range(14):
        note = ['E4', 'B4', 'G#4', 'E5', 'B4', 'G#4'][i % 6]
        for cents in (-7, 7):
            pluck(track, i * 0.13, note, (0.75 if i % 6 == 0 else 0.45) * (1 - i * 0.03), 0.9965, 0.4, cents)
    echo(track, 0.26, 0.4)


def heal(track):  # a cradle song: long, short, long
    for at, notes, loud in ((0.0, ['C4', 'G3'], 0.8), (0.42, ['E4'], 0.55), (0.56, ['G4'], 0.65), (0.98, ['C5', 'E4', 'G3'], 0.9)):
        for i, note in enumerate(notes):
            pluck(track, at + i * 0.02, note, loud, 0.9975, 0.3)


def retort(track):  # a snapped string and a slammed chord
    pluck(track, 0.0, 'B4', 0.7, 0.95, 0.95)
    for i, note in enumerate(('B3', 'F4', 'B4')):
        pluck(track, 0.1 + i * 0.006, note, 0.9, 0.975, 0.85)


# --- the druid ---

def curve(points, t):
    for (t0, v0), (t1, v1) in zip(points, points[1:]):
        if t0 <= t < t1:
            return v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    return points[-1][1]


def throat(track, pitch_line, level_line, formants, rough=0.0, at=0.0):
    """A voice: a buzzing string of air pulses answered by the hollows of a muzzle."""
    dice = random.Random(11)
    raw, phase, jitter = [], 0.0, 1.0
    for i in range(int((level_line[-1][0]) * RATE)):
        t = i / RATE
        phase += curve(pitch_line, t) * jitter / RATE
        if phase >= 1.0:
            phase -= 1.0
            jitter = 1.0 + rough * dice.uniform(-1, 1)
        raw.append((phase ** 2 * 2 - 0.7 + 0.1 * dice.uniform(-1, 1)) * curve(level_line, t))
    start = int(at * RATE)
    for hz, width, share in formants:
        r, w = math.exp(-math.pi * width / RATE), TAU * hz / RATE
        c1, c2 = 2 * r * math.cos(w), -r * r
        gain = share * (1 - r) * math.sqrt(1 - 2 * r * math.cos(2 * w) + r * r)
        y1 = y2 = 0.0
        for i, x in enumerate(raw):
            y = gain * x + c1 * y1 + c2 * y2
            y1, y2 = y, y1
            if start + i < len(track):
                track[start + i] += y


def howl(track):  # up, held with a slow tremble, and down
    line = [(0.0, 230.0), (0.35, 430.0), (0.6, 505.0)] + [(0.6 + 0.09 * i, 505.0 + (9.0 if i % 2 else -9.0) - 2.0 * i) for i in range(1, 9)] + [(1.75, 300.0)]
    throat(track, line, [(0.0, 0.0), (0.2, 0.8), (1.2, 1.0), (1.75, 0.0)], ((480.0, 120.0, 1.0), (1000.0, 200.0, 0.35), (1500.0, 300.0, 0.12)))
    echo(track, 0.23, 0.25)


def growl(track):
    throat(track, [(0.0, 62.0), (0.3, 78.0), (0.9, 48.0)], [(0.0, 0.0), (0.12, 1.0), (0.5, 0.9), (0.95, 0.0)], ((260.0, 120.0, 1.0), (620.0, 180.0, 0.8), (1250.0, 300.0, 0.3)), 0.28)
    breath(track, [(0.0, 0.0), (0.15, 0.6), (0.9, 0.0)], 300.0, 1600.0, 0.5)


def meow(track):
    throat(track, [(0.0, 520.0), (0.18, 720.0), (0.42, 640.0), (0.7, 430.0)], [(0.0, 0.0), (0.08, 0.7), (0.3, 1.0), (0.7, 0.0)], ((850.0, 150.0, 1.0), (1750.0, 250.0, 0.7), (3000.0, 400.0, 0.25)), 0.01)


def shape(track):  # a gust that turns into something breathing
    breath(track, [(0.0, 0.0), (0.22, 1.0), (0.45, 0.25), (0.75, 0.0)], 250.0, 2600.0, 1.6)
    throat(track, [(0.0, 180.0), (0.45, 62.0)], [(0.0, 0.0), (0.2, 0.6), (0.45, 0.0)], ((320.0, 150.0, 1.0), (800.0, 200.0, 0.4)), 0.2, 0.2)


def roots(track):  # wood that creaks from below, one stem after another
    for at, low, high, loud in ((0.0, 38.0, 70.0, 0.9), (0.18, 52.0, 96.0, 0.8), (0.34, 45.0, 120.0, 1.0), (0.55, 70.0, 60.0, 0.7)):
        throat(track, [(0.0, low), (0.4, high)], [(0.0, 0.0), (0.05, loud), (0.4, 0.0)], ((420.0, 90.0, 1.0), (980.0, 120.0, 0.7), (2100.0, 200.0, 0.4)), 0.35, at)
    breath(track, [(0.0, 0.0), (0.1, 0.8), (0.5, 0.4), (1.0, 0.0)], 1500.0, 6000.0, 0.35)


def thunder(track):
    dice = random.Random(5)
    low = mid = 0.0
    for i in range(len(track)):
        t = i / RATE
        noise = dice.uniform(-1, 1)
        low += 0.022 * (noise - low)
        mid += 0.2 * (noise - mid)
        crack = math.exp(-t * 24.0) + 0.7 * math.exp(-abs(t - 0.07) * 60.0) + 0.5 * math.exp(-abs(t - 0.15) * 45.0)
        roll = math.exp(-t * 1.9) * (0.65 + 0.35 * math.sin(t * 17.0 + 2.0 * math.sin(t * 5.0)))
        track[i] += 1.1 * crack * (noise * 0.5 + mid) + 30.0 * low * roll


def wisp(track):  # a small star that rings on
    for at, hz, loud in ((0.0, 1318.5, 0.7), (0.06, 1975.5, 0.5), (0.13, 2637.0, 0.45)):
        for part, share, fade in ((1.0, 1.0, 5.0), (2.76, 0.35, 9.0), (5.4, 0.12, 14.0)):
            for i in range(int(at * RATE), len(track)):
                t = i / RATE - at
                track[i] += loud * share * math.sin(TAU * hz * part * t) * math.exp(-fade * t)


# --- the monk ---

def thud(track, at, hz, drop, length, loud, snap):
    """A body struck: a short falling tone under the slap of cloth."""
    dice, phase, last = random.Random(int(hz)), 0.0, 0.0
    for i in range(int(at * RATE), min(len(track), int((at + length) * RATE))):
        t = i / RATE - at
        phase += TAU * (hz * math.exp(-t * 22.0) + drop) / RATE
        last += 0.35 * (dice.uniform(-1, 1) - last)
        track[i] += loud * (math.sin(phase) * math.exp(-t * 16.0) + snap * last * math.exp(-t * 70.0))


def fist(track):
    thud(track, 0.0, 170.0, 70.0, 0.2, 1.0, 1.6)


def foot(track):  # the hem first, then a heavier blow
    breath(track, [(0.0, 0.0), (0.05, 1.0), (0.09, 0.0), (0.3, 0.0)], 500.0, 2800.0, 1.2)
    thud(track, 0.07, 120.0, 46.0, 0.26, 1.5, 1.2)


def parry(track):  # a palm brushing a blade aside
    breath(track, [(0.0, 0.0), (0.04, 1.0), (0.2, 0.0)], 1200.0, 6000.0, 1.0)
    thud(track, 0.03, 420.0, 180.0, 0.12, 0.5, 2.4)


def stun(track):  # a bowl struck through a wall of cloth
    thud(track, 0.0, 130.0, 50.0, 0.25, 0.9, 1.0)
    for part, share, fade in ((1.0, 1.0, 3.2), (2.71, 0.5, 5.0), (5.15, 0.22, 9.0)):
        for i in range(int(0.03 * RATE), len(track)):
            t = i / RATE - 0.03
            track[i] += 0.55 * share * math.sin(TAU * 311.0 * part * t) * (1.0 + 0.25 * math.sin(TAU * 5.0 * t)) * math.exp(-fade * t)


def step(track):
    breath(track, [(0.0, 0.0), (0.08, 0.7), (0.16, 1.0), (0.5, 0.0)], 350.0, 3200.0, 1.4)


def breath_in(track):  # in through the nose, a pause, and out
    breath(track, [(0.0, 0.0), (0.3, 0.8), (0.42, 0.0), (0.52, 0.0), (0.62, 1.0), (1.2, 0.0)], 300.0, 1700.0, 1.2)


# --- the paladin ---

def tone(track, at, hz, loud, fade, parts=((1.0, 1.0),), rise=0.004, sway=0.0):
    """One steady voice with its overtones; a slow rise makes it a hum, a fast one a bell."""
    for i in range(int(at * RATE), len(track)):
        t = i / RATE - at
        level = min(1.0, t / rise) * math.exp(-fade * t) * (1.0 + sway * math.sin(TAU * 5.5 * t))
        for part, share in parts:
            track[i] += loud * share * level * math.sin(TAU * hz * part * t)


STEEL = ((1.0, 1.0), (2.76, 0.6), (5.4, 0.35), (8.9, 0.2))


def smite(track):  # a heavy blow, struck steel, and a fifth of light left in the air
    thud(track, 0.0, 150.0, 52.0, 0.3, 1.3, 1.4)
    tone(track, 0.01, 620.0, 0.5, 9.0, STEEL)
    for at, note, loud in ((0.04, 'D5', 0.5), (0.09, 'A5', 0.42), (0.14, 'D6', 0.3)):
        tone(track, at, pitch(note), loud, 4.0, ((1.0, 1.0), (2.0, 0.3)), 0.01, 0.12)


def burn(track):  # a tongue of fire: a gust with crackles in it
    breath(track, [(0.0, 0.0), (0.07, 1.0), (0.2, 0.5), (0.55, 0.0)], 180.0, 1500.0, 1.4)
    dice = random.Random(11)
    for _ in range(14):
        thud(track, dice.uniform(0.02, 0.4), dice.uniform(700.0, 1500.0), 300.0, 0.05, 0.25, 2.0)


def hallow(track):  # a blade drawn, and three voices joining over it
    breath(track, [(0.0, 0.0), (0.12, 1.0), (0.28, 0.0), (1.5, 0.0)], 2500.0, 7000.0, 0.7)
    tone(track, 0.22, 1240.0, 0.22, 3.0, STEEL)
    for at, note in ((0.25, 'D4'), (0.45, 'A4'), (0.65, 'F#5')):
        tone(track, at, pitch(note), 0.4, 1.7, ((1.0, 1.0), (2.0, 0.35), (3.0, 0.12)), 0.12, 0.1)


def lay(track):  # two warm voices settling into one chord
    for at, note, loud in ((0.0, 'G3', 0.6), (0.16, 'D4', 0.5), (0.34, 'B4', 0.4)):
        tone(track, at, pitch(note), loud, 2.0, ((1.0, 1.0), (2.0, 0.25)), 0.14, 0.15)


def command(track):  # one low horn call over a drum: nobody mistakes it for a request
    thud(track, 0.0, 110.0, 42.0, 0.3, 1.2, 0.7)
    tone(track, 0.02, pitch('D3'), 0.6, 2.6, ((1.0, 1.0), (2.0, 0.7), (3.0, 0.5), (4.0, 0.25), (5.0, 0.12)), 0.05)
    tone(track, 0.16, pitch('A2'), 0.6, 3.0, ((1.0, 1.0), (2.0, 0.6), (3.0, 0.4), (4.0, 0.2)), 0.05)


# --- the ranger and the hound ---

def bow(track):  # the string lets go and hums, the arrow is already gone
    thud(track, 0.0, 240.0, 95.0, 0.1, 1.0, 1.6)
    tone(track, 0.005, 92.0, 0.7, 16.0, ((1.0, 1.0), (2.0, 0.6), (3.0, 0.35), (4.0, 0.2)), 0.002)
    breath(track, [(0.0, 0.0), (0.03, 1.0), (0.2, 0.0), (0.5, 0.0)], 1800.0, 6000.0, 0.8)


def sword(track):  # a light blade: the air first, then a short ring
    breath(track, [(0.0, 0.0), (0.05, 1.0), (0.13, 0.0), (0.4, 0.0)], 1500.0, 5200.0, 1.1)
    tone(track, 0.06, 1720.0, 0.3, 14.0, STEEL, 0.002)
    thud(track, 0.07, 300.0, 120.0, 0.08, 0.6, 0.8)


def mark(track):  # a hunting horn far away: a fourth up, held
    horn = ((1.0, 1.0), (2.0, 0.55), (3.0, 0.3), (4.0, 0.15))
    tone(track, 0.0, pitch('A3'), 0.45, 5.0, horn, 0.03)
    tone(track, 0.17, pitch('D4'), 0.6, 2.4, horn, 0.04, 0.1)


def vines(track):  # leaves rustle and a green stem is pulled tight
    breath(track, [(0.0, 0.0), (0.05, 0.9), (0.15, 0.3), (0.22, 1.0), (0.42, 0.0), (0.7, 0.0)], 900.0, 4200.0, 1.1)
    throat(track, [(0.0, 95.0), (0.35, 190.0)], [(0.0, 0.0), (0.12, 0.6), (0.33, 0.8), (0.38, 0.0)], [(420.0, 90.0, 1.0), (1150.0, 160.0, 0.5)], 0.5, 0.1)
    thud(track, 0.45, 210.0, 80.0, 0.12, 0.8, 0.7)


def spikes(track):  # one crack after another, running outwards
    dice = random.Random(23)
    at = 0.0
    for i in range(22):
        thud(track, at, dice.uniform(420.0, 980.0) * (1.0 - 0.02 * i), 160.0, 0.06, 0.75 - 0.02 * i, 1.6)
        at += dice.uniform(0.012, 0.045)
    breath(track, [(0.0, 0.0), (0.1, 0.8), (0.6, 0.0), (0.9, 0.0)], 300.0, 1600.0, 0.8)


def hush(track):  # the world goes quiet: a falling breath
    breath(track, [(0.0, 0.0), (0.15, 1.0), (0.5, 0.5), (1.2, 0.0)], 250.0, 1300.0, 1.2)
    tone(track, 0.1, pitch('D3'), 0.35, 2.4, ((1.0, 1.0), (2.0, 0.2)), 0.2)


def whistle(track):  # two fingers: up, and up again
    throat(track, [(0.0, 1500.0), (0.1, 2300.0), (0.16, 2250.0), (0.2, 1800.0), (0.34, 2700.0), (0.45, 2650.0)],
           [(0.0, 0.0), (0.03, 1.0), (0.15, 0.9), (0.17, 0.0), (0.2, 0.0), (0.22, 1.0), (0.42, 0.8), (0.47, 0.0)], [(2300.0, 700.0, 1.0)])


def bark(track):  # twice, the second time lower
    for at, top in ((0.0, 430.0), (0.23, 390.0)):
        throat(track, [(0.0, top * 0.62), (0.04, top), (0.13, top * 0.5)], [(0.0, 0.0), (0.015, 1.0), (0.07, 0.7), (0.14, 0.0)],
               [(720.0, 160.0, 1.0), (1500.0, 260.0, 0.7), (2600.0, 420.0, 0.3)], 0.45, at)
        thud(track, at, 260.0, 120.0, 0.06, 0.5, 1.2)


def whine(track):  # hurt, or lost
    throat(track, [(0.0, 620.0), (0.25, 900.0), (0.6, 640.0), (0.8, 560.0)], [(0.0, 0.0), (0.08, 0.7), (0.35, 0.9), (0.8, 0.0)],
           [(900.0, 180.0, 1.0), (1800.0, 260.0, 0.4)], 0.12)


# --- the sorcerer: seven elements that can be told apart with closed eyes ---

def fire(track):  # a gust that catches, with sparks in its tail
    thud(track, 0.0, 180.0, 60.0, 0.16, 0.9, 0.8)
    breath(track, [(0.0, 0.0), (0.04, 1.0), (0.18, 0.55), (0.5, 0.0)], 160.0, 1700.0, 1.5)
    dice = random.Random(41)
    for _ in range(9):
        thud(track, dice.uniform(0.08, 0.38), dice.uniform(900.0, 1700.0), 350.0, 0.04, 0.28, 2.0)


def cold(track):  # glass that freezes and cracks upwards
    breath(track, [(0.0, 0.0), (0.03, 0.8), (0.16, 0.0), (0.6, 0.0)], 3500.0, 9000.0, 0.8)
    for at, hz, loud in ((0.0, 1580.0, 0.5), (0.05, 2110.0, 0.42), (0.1, 2820.0, 0.34), (0.15, 3760.0, 0.25)):
        tone(track, at, hz, loud, 13.0, ((1.0, 1.0), (2.41, 0.3)), 0.001)


def spark(track):  # three dry snaps and a buzz between them
    dice = random.Random(47)
    for at in (0.0, 0.035, 0.09):
        thud(track, at, 2600.0, 500.0, 0.03, 1.0, 2.4)
    for i in range(int(0.02 * RATE), int(0.24 * RATE)):
        t = i / RATE
        track[i] += 0.5 * (1.0 - t / 0.24) * math.copysign(1.0, math.sin(TAU * 118.0 * t)) * (0.55 + 0.45 * dice.uniform(-1, 1))


def acid(track):  # a wet slap, then it hisses and bubbles
    thud(track, 0.0, 330.0, 110.0, 0.12, 1.0, 0.3)
    breath(track, [(0.0, 0.0), (0.06, 0.5), (0.3, 0.7), (0.6, 0.0)], 2600.0, 7000.0, 0.7)
    dice = random.Random(53)
    for i in range(8):
        at = 0.08 + i * 0.05 + dice.uniform(0.0, 0.03)
        top = dice.uniform(420.0, 900.0)
        throat(track, [(0.0, top * 0.6), (0.05, top * 1.5)], [(0.0, 0.0), (0.01, 0.8), (0.05, 0.0)], [(top, 200.0, 1.0)], 0.0, at)


def poison(track):  # a thick puff and a low sour hum
    breath(track, [(0.0, 0.0), (0.09, 1.0), (0.3, 0.35), (0.6, 0.0)], 120.0, 700.0, 1.6)
    for hz, loud in ((138.0, 0.4), (146.5, 0.4), (195.0, 0.2)):
        tone(track, 0.03, hz, loud, 5.0, ((1.0, 1.0), (2.0, 0.4), (3.0, 0.2)), 0.06)


def clap(track):  # one flat blow of air that rolls away
    thud(track, 0.0, 95.0, 34.0, 0.42, 1.6, 1.1)
    breath(track, [(0.0, 1.0), (0.05, 0.6), (0.4, 0.15), (0.6, 0.0)], 60.0, 420.0, 1.8)


def mind(track):  # two voices sliding through each other, no blow at all
    for start, end, loud in ((360.0, 910.0, 0.45), (905.0, 372.0, 0.45)):
        turn = 0.0
        for i in range(len(track)):
            t = i / RATE
            k = min(1.0, t / 0.34)
            turn += TAU * (start + (end - start) * k) / RATE
            track[i] += loud * min(1.0, t / 0.02) * math.exp(-5.5 * t) * (math.sin(turn) + 0.3 * math.sin(turn * 1.5))


def dragon(track):  # a deep throat opens and pours out
    throat(track, [(0.0, 70.0), (0.15, 96.0), (0.7, 62.0)], [(0.0, 0.0), (0.08, 1.0), (0.5, 0.7), (0.95, 0.0)],
           [(260.0, 90.0, 1.0), (640.0, 160.0, 0.6), (1300.0, 300.0, 0.25)], 0.7)
    breath(track, [(0.0, 0.0), (0.12, 1.0), (0.45, 0.7), (0.95, 0.0)], 200.0, 2400.0, 1.5)


def terror(track):  # something very large breathes in, and a chord that does not belong together
    breath(track, [(0.0, 0.0), (0.22, 1.0), (0.26, 0.1), (1.4, 0.0)], 90.0, 600.0, 1.4)
    for hz, loud in ((58.0, 0.7), (61.4, 0.7), (87.0, 0.35), (123.0, 0.3), (174.0, 0.16)):
        tone(track, 0.2, hz, loud, 2.0, ((1.0, 1.0), (2.0, 0.5), (3.0, 0.3), (4.0, 0.2)), 0.05, 0.25)


def blood(track):  # a heart beats twice, then the power stands up
    for at, loud in ((0.0, 1.0), (0.17, 0.8)):
        thud(track, at, 78.0, 40.0, 0.14, loud, 0.3)
    breath(track, [(0.0, 0.0), (0.32, 0.0), (0.5, 1.0), (0.75, 0.3), (1.3, 0.0)], 300.0, 3200.0, 1.0)
    for at, note in ((0.34, 'D3'), (0.42, 'A3'), (0.5, 'E4'), (0.58, 'B4')):
        tone(track, at, pitch(note), 0.4, 2.2, ((1.0, 1.0), (2.0, 0.4), (3.0, 0.2)), 0.05, 0.1)


def craft(track):  # the shape of a spell is turned: two small bells, the second bends
    tone(track, 0.0, pitch('E5'), 0.5, 9.0, ((1.0, 1.0), (2.76, 0.25)), 0.002)
    tone(track, 0.09, pitch('A#5'), 0.5, 7.0, ((1.0, 1.0), (2.0, 0.3)), 0.002, 0.25)


def spring(track):  # water that is poured from one cup into another
    dice = random.Random(61)
    for i in range(9):
        top = 500.0 + 95.0 * i + dice.uniform(-40.0, 40.0)
        throat(track, [(0.0, top * 0.8), (0.07, top * 1.3)], [(0.0, 0.0), (0.012, 0.9), (0.07, 0.0)], [(top, 160.0, 1.0)], 0.0, 0.055 * i)
    tone(track, 0.42, pitch('E5'), 0.45, 6.0, ((1.0, 1.0), (2.0, 0.3)), 0.01)


# --- the warlock: a bell heard from under the water ---

def sunk(track, at, hz, loud, fade, bend=0.94):
    """A bell whose voice sinks: its partials do not agree, and all of them slide down."""
    for part, share in ((1.0, 1.0), (1.19, 0.6), (1.51, 0.45), (2.0, 0.4), (2.74, 0.2)):
        turn = 0.0
        for i in range(int(at * RATE), len(track)):
            t = i / RATE - at
            turn += TAU * hz * part * (bend + (1.0 - bend) * math.exp(-4.0 * t)) / RATE
            track[i] += loud * share * min(1.0, t / 0.004) * math.exp(-fade * part * t) * math.sin(turn)


def beam(track):  # the air is torn, and closes: a gust drawn backwards with a low knock in it
    breath(track, [(0.0, 0.1), (0.1, 1.0), (0.13, 0.0), (0.45, 0.0)], 300.0, 3000.0, 1.3)
    thud(track, 0.1, 150.0, 48.0, 0.2, 1.3, 0.5)
    sunk(track, 0.1, 233.0, 0.28, 7.0, 0.8)


def ray(track):  # a hiss with a hot point at the start
    thud(track, 0.0, 1900.0, 420.0, 0.05, 0.8, 1.6)
    breath(track, [(0.0, 1.0), (0.06, 0.6), (0.28, 0.0), (0.35, 0.0)], 1200.0, 6200.0, 1.2)


def curse(track):  # one toll under water that bends the wrong way
    sunk(track, 0.0, 164.8, 0.75, 2.6, 1.09)
    breath(track, [(0.0, 0.0), (0.2, 0.5), (0.9, 0.0), (1.2, 0.0)], 120.0, 700.0, 0.8)


def dark(track):  # every other sound is drawn in, then nothing but the deep
    breath(track, [(0.0, 0.1), (0.5, 1.0), (0.56, 0.0), (1.5, 0.0)], 200.0, 1500.0, 1.4)
    tone(track, 0.5, 41.0, 0.9, 1.8, ((1.0, 1.0), (2.0, 0.55), (3.01, 0.3)), 0.03, 0.2)
    thud(track, 0.54, 90.0, 34.0, 0.4, 1.2, 0.2)


def whisper(track):  # five soft syllables from three mouths that are not quite together
    for late, top in ((0.0, 1900.0), (0.03, 2600.0), (0.07, 1300.0)):
        for i, strong in enumerate((1.0, 0.6, 0.9, 0.5, 1.0)):
            at = late + 0.14 * i
            breath(track, [(at, 0.0), (at + 0.03, strong), (at + 0.1, 0.0)], top * 0.5, top * 1.6, 0.8)
    sunk(track, 0.62, 330.0, 0.22, 4.0, 0.9)


def held(track):  # a chain pulled tight link by link, and a stop
    for i in range(6):
        thud(track, 0.05 * i, 760.0 - 60.0 * i, 260.0, 0.05, 0.7 + 0.08 * i, 1.4)
    thud(track, 0.32, 120.0, 52.0, 0.25, 1.4, 0.6)
    sunk(track, 0.32, 196.0, 0.5, 3.5, 1.0)


def rebuke(track):  # the wound is given back: the blow comes before the breath
    thud(track, 0.0, 200.0, 45.0, 0.3, 1.5, 1.0)
    breath(track, [(0.0, 0.6), (0.12, 1.0), (0.4, 0.5), (0.85, 0.0)], 180.0, 2300.0, 1.5)
    sunk(track, 0.05, 110.0, 0.5, 3.0, 0.85)


def forge(track):  # something long is drawn out of a place that is not here
    breath(track, [(0.0, 0.0), (0.35, 1.0), (0.4, 0.1), (0.9, 0.0)], 500.0, 5200.0, 1.0)
    for at, hz, loud in ((0.36, 1244.0, 0.5), (0.37, 1865.0, 0.3), (0.38, 2960.0, 0.2)):
        tone(track, at, hz, loud, 6.0, ((1.0, 1.0), (1.51, 0.3)), 0.002)


def boon(track):  # the deep laughs once, and it is warm
    sunk(track, 0.0, 130.8, 0.6, 2.4, 1.0)
    sunk(track, 0.12, 196.0, 0.5, 2.4, 1.0)
    sunk(track, 0.24, 261.6, 0.45, 2.4, 1.0)


# --- the species ---

def stone(track):  # a boot on a flagstone, and the flagstone answers from below
    thud(track, 0.0, 92.0, 44.0, 0.2, 1.1, 0.5)
    thud(track, 0.19, 61.0, 34.0, 0.4, 0.8, 0.1)
    breath(track, [(0.0, 0.0), (0.03, 0.8), (0.3, 0.0)], 120.0, 900.0, 0.8)


def defy(track):  # a grunt that turns into a roar with teeth in it
    throat(track, [(0.0, 82.0), (0.22, 74.0), (0.45, 128.0), (1.1, 88.0)], [(0.0, 0.0), (0.05, 0.6), (0.25, 0.3), (0.45, 1.0), (0.8, 0.7), (1.15, 0.0)],
           [(420.0, 110.0, 1.0), (900.0, 180.0, 0.7), (2100.0, 350.0, 0.25)], 0.8)
    thud(track, 0.42, 88.0, 40.0, 0.25, 0.9, 0.3)


def luck(track):  # a coin that lands on its edge and falls the right way
    for at, note, loud in ((0.0, 'B5', 0.5), (0.1, 'E6', 0.5), (0.19, 'B5', 0.25), (0.25, 'E6', 0.25), (0.29, 'E6', 0.18)):
        tone(track, at, pitch(note), loud, 11.0, ((1.0, 1.0), (2.76, 0.35), (5.4, 0.15)), 0.001)


def grow(track):  # bones and beams stretch, the floor takes the weight
    throat(track, [(0.0, 48.0), (0.8, 104.0)], [(0.0, 0.0), (0.2, 0.7), (0.75, 1.0), (0.95, 0.0)], [(210.0, 80.0, 1.0), (520.0, 140.0, 0.5)], 0.6)
    thud(track, 0.85, 74.0, 32.0, 0.4, 1.4, 0.6)


def toy(track):  # a spring, a ratchet, and a tune that has only four notes
    for i in range(9):
        tone(track, 0.03 * i, 2300.0 + 90.0 * (i % 3), 0.16, 90.0, ((1.0, 1.0), (1.7, 0.6)), 0.001)
    for i, note in enumerate(('E5', 'G5', 'B5', 'G5', 'E5', 'G5', 'B5', 'E6')):
        tone(track, 0.32 + 0.13 * i, pitch(note), 0.42, 9.0, ((1.0, 1.0), (3.0, 0.4), (5.4, 0.12)), 0.001)


def voice(track):  # somebody calls twice from round the corner: no words, only the tune of a call
    for at, low, high in ((0.0, 190.0, 260.0), (0.5, 180.0, 292.0)):
        throat(track, [(0.0, low), (0.12, high), (0.34, low * 0.9)], [(0.0, 0.0), (0.04, 0.9), (0.2, 0.8), (0.36, 0.0)], [(560.0, 90.0, 1.0), (1150.0, 130.0, 0.6), (2500.0, 250.0, 0.2)], 0.12, at)
    echo(track, 0.16, 0.35)


def splash(track):  # a body goes into the water: a slap, then the drops come down
    breath(track, [(0.0, 1.0), (0.05, 0.6), (0.3, 0.25), (0.9, 0.0)], 300, 1500, 0.9)
    thud(track, 0.0, 120, 0.5, 0.18, 0.6, 0.2)
    for i, at in enumerate((0.24, 0.31, 0.42, 0.5, 0.63)):
        tone(track, at, 700 + 170 * ((i * 3) % 5), 0.16, 45.0, ((1.0, 1.0),), 0.002)


def croak(track):  # a cormorant: two low grunts, the second drawn out
    throat(track, [(0.0, 105), (0.16, 92), (0.28, 118), (0.6, 80)], [(0.0, 0.0), (0.03, 1.0), (0.15, 0.7), (0.19, 0.0), (0.26, 0.0), (0.3, 1.0), (0.5, 0.7), (0.62, 0.0)],
           [(620, 90, 1.0), (1250, 140, 0.6), (2300, 250, 0.25)], 0.55)


def tinkle(track):  # a bell no bigger than a thumb, on a thread
    for at, loud in ((0.0, 1.0), (0.11, 0.6), (0.25, 0.75), (0.41, 0.35), (0.6, 0.2)):
        tone(track, at, 2093, loud * 0.5, 6.0, ((1.0, 1.0), (2.76, 0.45), (5.4, 0.15)), 0.001)


def gong(track):  # an iron plate: two short, one long
    for at, loud, fade in ((0.0, 0.8, 11.0), (0.3, 0.8, 11.0), (0.65, 1.0, 2.6)):
        tone(track, at, 174, loud, fade, ((1.0, 1.0), (2.1, 0.7), (3.43, 0.45), (5.8, 0.2)), 0.002)
        thud(track, at, 200, 0.6, 0.06, 0.5, 0.4)


def take(track):  # leather and a small buckle
    breath(track, [(0.0, 0.0), (0.03, 0.8), (0.12, 0.2), (0.2, 0.0)], 500, 2600, 0.6)
    tone(track, 0.1, 1870, 0.3, 40.0, ((1.0, 1.0), (2.3, 0.4)), 0.001)


def drop(track):  # something light meets the planks, twice
    thud(track, 0.0, 190, 0.5, 0.14, 0.8, 0.5)
    thud(track, 0.13, 240, 0.5, 0.09, 0.35, 0.4)


def wear(track):  # cloth drawn tight, and a clasp
    breath(track, [(0.0, 0.0), (0.1, 0.7), (0.24, 0.35), (0.34, 0.0)], 300, 1700, 0.8)
    tone(track, 0.33, 1320, 0.35, 16.0, ((1.0, 1.0), (1.5, 0.5)), 0.001)


def drink(track):  # a cork, then three swallows going down
    tone(track, 0.0, 520, 0.5, 60.0, ((1.0, 1.0), (1.9, 0.5)), 0.001)
    for i, at in enumerate((0.2, 0.38, 0.55)):
        thud(track, at, 330 - 45 * i, 0.55, 0.09, 0.7, 0.15)


def glass(track):  # a flask bursts: a crack and the splinters after it
    breath(track, [(0.0, 1.0), (0.04, 0.4), (0.25, 0.1), (0.5, 0.0)], 1500, 7000, 0.8)
    for i, at in enumerate((0.0, 0.02, 0.05, 0.09, 0.15, 0.22, 0.31)):
        tone(track, at, 2300 + 610 * ((i * 4) % 7), 0.35, 24.0, ((1.0, 1.0), (1.41, 0.5)), 0.001)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    import book  # the grimoire has a file of its own
    book.build()
    import pets  # and so have the companions
    pets.build()
    write('stone', 0.7, stone, 0.6, False, 'kin')
    write('defy', 1.2, defy, 0.65, False, 'kin')
    write('luck', 0.6, luck, 0.35, False, 'kin')
    write('grow', 1.35, grow, 0.65, False, 'kin')
    write('toy', 1.7, toy, 0.45, False, 'kin')
    write('voice', 1.3, voice, 0.5, False, 'kin')
    write('beam', 0.6, beam, 0.6, False, 'abyss')
    write('ray', 0.35, ray, 0.45, False, 'abyss')
    write('curse', 1.3, curse, 0.55, False, 'abyss')
    write('dark', 1.6, dark, 0.7, False, 'abyss')
    write('whisper', 1.4, whisper, 0.45, False, 'abyss')
    write('hold', 1.2, held, 0.65, False, 'abyss')
    write('rebuke', 1.0, rebuke, 0.75, False, 'abyss')
    write('forge', 1.0, forge, 0.5, False, 'abyss')
    write('boon', 1.5, boon, 0.5, False, 'abyss')
    write('inspire', 1.9, inspire)
    write('mock', 1.0, mock)
    write('whispers', 1.7, whispers)
    write('pattern', 2.5, pattern)
    write('heal', 2.1, heal)
    write('retort', 0.55, retort)
    write('howl', 2.0, howl, 0.5, False)
    write('growl', 1.0, growl, 0.6, False)
    write('meow', 0.75, meow, 0.35, False)
    write('shape', 0.9, shape, 0.5, False)
    write('roots', 1.1, roots, 0.55, False)
    write('thunder', 2.4, thunder, 0.8, False)
    write('wisp', 0.9, wisp, 0.35, False)
    write('fist', 0.22, fist, 0.55, False, 'monk')
    write('foot', 0.36, foot, 0.65, False, 'monk')
    write('parry', 0.24, parry, 0.4, False, 'monk')
    write('stun', 1.3, stun, 0.55, False, 'monk')
    write('step', 0.55, step, 0.4, False, 'monk')
    write('breath', 1.25, breath_in, 0.4, False, 'monk')
    write('smite', 1.1, smite, 0.7, False, 'oath')
    write('burn', 0.6, burn, 0.5, False, 'oath')
    write('hallow', 1.9, hallow, 0.5, False, 'oath')
    write('lay', 1.6, lay, 0.45, False, 'oath')
    write('command', 1.1, command, 0.6, False, 'oath')
    write('bow', 0.5, bow, 0.6, False, 'trail')
    write('blade', 0.4, sword, 0.5, False, 'trail')
    write('mark', 1.0, mark, 0.5, False, 'trail')
    write('vines', 0.7, vines, 0.55, False, 'trail')
    write('spikes', 0.9, spikes, 0.6, False, 'trail')
    write('hush', 1.25, hush, 0.45, False, 'trail')
    write('whistle', 0.5, whistle, 0.35, False, 'trail')
    write('bark', 0.45, bark, 0.55, False, 'trail')
    write('whine', 0.85, whine, 0.35, False, 'trail')
    write('fire', 0.55, fire, 0.55, False, 'surge')
    write('cold', 0.6, cold, 0.4, False, 'surge')
    write('lightning', 0.35, spark, 0.45, False, 'surge')
    write('acid', 0.65, acid, 0.5, False, 'surge')
    write('poison', 0.65, poison, 0.5, False, 'surge')
    write('thunder', 0.7, clap, 0.75, False, 'surge')
    write('psychic', 0.6, mind, 0.4, False, 'surge')
    write('breath', 1.0, dragon, 0.65, False, 'surge')
    write('dread', 1.6, terror, 0.6, False, 'surge')
    write('blood', 1.4, blood, 0.55, False, 'surge')
    write('craft', 0.5, craft, 0.35, False, 'surge')
    write('spring', 0.8, spring, 0.4, False, 'surge')
    write('splash', 1.0, splash, 0.55, False, 'deed')
    write('croak', 0.7, croak, 0.45, False, 'deed')
    write('bell', 1.0, tinkle, 0.35, False, 'deed')
    write('gong', 1.8, gong, 0.6, False, 'deed')
    write('take', 0.35, take, 0.4, False, 'gear')
    write('drop', 0.35, drop, 0.45, False, 'gear')
    write('wear', 0.6, wear, 0.4, False, 'gear')
    write('drink', 0.75, drink, 0.45, False, 'gear')
    write('glass', 0.7, glass, 0.55, False, 'gear')
