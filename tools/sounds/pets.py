#!/usr/bin/env python3
"""The voices of those who come when they are called: five familiars, three steeds, the raised
dead, and the three spells that bring them. build.py runs this file as well; alone it writes
only its own sounds.

    python3 tools/sounds/pets.py
"""
import os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from build import OUT, breath, echo, pitch, sunk, throat, thud, tone, write
from book import BELL, WARM, notes


def hoot(track):  # two short and a long one, hollow
    for at, long, loud in ((0.0, 0.16, 0.8), (0.24, 0.12, 0.6), (0.44, 0.42, 1.0)):
        throat(track, [(0.0, 340.0), (0.05, 392.0), (long, 330.0)], [(0.0, 0.0), (0.04, loud), (long * 0.7, loud * 0.8), (long, 0.0)], [(390.0, 60.0, 1.0), (780.0, 120.0, 0.12)], 0.0, at)


def caw(track):  # a dry throat, twice
    for at, top in ((0.0, 260.0), (0.3, 235.0)):
        throat(track, [(0.0, top), (0.08, top * 1.15), (0.24, top * 0.8)], [(0.0, 0.0), (0.02, 1.0), (0.16, 0.8), (0.24, 0.0)], [(1050.0, 160.0, 1.0), (1750.0, 220.0, 0.8), (3100.0, 400.0, 0.35)], 0.4, at)


def screech(track):  # one falling cry from very high up
    throat(track, [(0.0, 1700.0), (0.08, 2700.0), (0.35, 2350.0), (0.85, 1500.0)], [(0.0, 0.0), (0.03, 1.0), (0.4, 0.8), (0.85, 0.0)], [(2500.0, 600.0, 1.0), (4300.0, 900.0, 0.4)], 0.16)
    breath(track, [(0.0, 0.0), (0.04, 0.5), (0.8, 0.0)], 3000.0, 8000.0, 0.35)


def squeak(track):  # three crumbs of a voice
    for at, top in ((0.0, 2500.0), (0.1, 3000.0), (0.19, 2700.0)):
        throat(track, [(0.0, top * 0.8), (0.03, top), (0.07, top * 0.7)], [(0.0, 0.0), (0.01, 1.0), (0.05, 0.6), (0.07, 0.0)], [(2900.0, 700.0, 1.0)], 0.05, at)


def neigh(track):  # up at once, then down in a long shiver
    line = [(0.0, 420.0), (0.12, 900.0)] + [(0.12 + 0.055 * i, 900.0 - 38.0 * i + (70.0 if i % 2 else -70.0)) for i in range(1, 16)]
    throat(track, line, [(0.0, 0.0), (0.06, 1.0), (0.5, 0.85), (0.95, 0.0)], [(900.0, 200.0, 1.0), (1700.0, 260.0, 0.7), (2700.0, 400.0, 0.3)], 0.1)
    breath(track, [(0.7, 0.0), (0.85, 0.8), (1.15, 0.0)], 250.0, 1500.0, 0.9)


def snort(track):  # air through a wide nose, and a hoof set down
    breath(track, [(0.0, 0.0), (0.03, 1.0), (0.12, 0.4), (0.16, 0.9), (0.35, 0.0)], 200.0, 1700.0, 1.4)
    thud(track, 0.38, 190.0, 70.0, 0.12, 0.9, 2.2)


def hoof(track):  # iron against bone
    thud(track, 0.0, 210.0, 60.0, 0.25, 1.0, 2.6)
    tone(track, 0.0, 1480.0, 0.25, 26.0, ((1.0, 1.0), (2.4, 0.5)), 0.001)


def groan(track):  # a chest that has forgotten how to breathe
    throat(track, [(0.0, 74.0), (0.4, 96.0), (1.1, 58.0)], [(0.0, 0.0), (0.25, 0.8), (0.7, 1.0), (1.15, 0.0)], [(430.0, 90.0, 1.0), (760.0, 130.0, 0.6), (2300.0, 300.0, 0.15)], 0.22)
    breath(track, [(0.0, 0.0), (0.4, 0.5), (1.1, 0.0)], 300.0, 1200.0, 0.5)


def rattle(track):  # dry bones find their places
    for i in range(14):
        at = 0.032 * i + 0.011 * ((i * 5) % 4)
        tone(track, at, 640.0 + 170.0 * ((i * 7) % 5), 0.5, 48.0, ((1.0, 1.0), (2.7, 0.5), (4.9, 0.2)), 0.001)
        thud(track, at, 420.0, 260.0, 0.03, 0.25, 2.0)


def summon(track):  # a name said to an empty room, and something small answers it
    notes(track, ((0.0, 'E5', 0.5), (0.13, 'B5', 0.45), (0.26, 'G#5', 0.5), (0.62, 'E6', 0.35)), 4.0, BELL)
    breath(track, [(0.3, 0.0), (0.55, 0.7), (0.62, 0.0)], 900.0, 4200.0, 0.5)


def gallop(track):  # hooves come from nowhere and stop beside you; a horn under them
    for i in range(9):
        at = 0.13 * i + (0.03 if i % 3 == 2 else 0.0)
        thud(track, at, 170.0 + 25.0 * (i % 3), 65.0, 0.14, 0.35 + 0.08 * i, 1.8)
    notes(track, ((0.35, 'D4', 0.5), (0.7, 'A4', 0.6), (1.05, 'D5', 0.7)), 2.4, WARM, 0.08)


def unearth(track):  # earth gives way, and one low note holds the door open
    sunk(track, 0.0, 73.4, 0.8, 1.6, 0.9)
    breath(track, [(0.1, 0.0), (0.45, 1.0), (0.9, 0.3), (1.3, 0.0)], 120.0, 700.0, 1.2)
    for i in range(6):
        tone(track, 0.5 + 0.07 * i, 520.0 + 140.0 * ((i * 3) % 4), 0.3, 40.0, ((1.0, 1.0), (2.7, 0.5)), 0.001)
    echo(track, 0.19, 0.22)


ALL = (('hoot', 0.9, hoot, 0.45), ('caw', 0.6, caw, 0.4), ('screech', 0.95, screech, 0.35), ('squeak', 0.35, squeak, 0.25), ('neigh', 1.2, neigh, 0.5),
       ('snort', 0.55, snort, 0.45), ('hoof', 0.3, hoof, 0.6), ('groan', 1.25, groan, 0.5), ('rattle', 0.65, rattle, 0.4),
       ('summon', 1.1, summon, 0.4), ('gallop', 1.6, gallop, 0.55), ('unearth', 1.5, unearth, 0.55))


def build():
    os.makedirs(OUT, exist_ok=True)
    for name, seconds, play, loud in ALL:
        write(name, seconds, play, loud, False, 'pet')


if __name__ == '__main__':
    build()
