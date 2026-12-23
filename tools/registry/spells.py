#!/usr/bin/env python3
"""Facts of every spell in the System Reference Document 5.2.1 as one JSON file.

    pdftotext SRD_CC_v5.2.1.pdf srd.txt          # not kept in the repository
    python3 tools/registry/spells.py srd.txt docs/registry/spells.json

Only facts are taken (names, numbers, conditions), not the text of the descriptions. What
the game does with a spell is written by hand in docs/registry/spells_status.json.
SRD 5.2.1 (c) Wizards of the Coast LLC, CC-BY-4.0, see docs/THIRD_PARTY_NOTICES.txt."""
import json, re, sys

SCHOOLS = 'Abjuration|Conjuration|Divination|Enchantment|Evocation|Illusion|Necromancy|Transmutation'
HEAD = re.compile(r'^(?:Level (\d) (%s)|(%s) Cantrip) \(([^)]*)\)' % (SCHOOLS, SCHOOLS))
NAME = re.compile(r"[A-Z][A-Za-z’/-]+( [A-Za-z’/-]+)*$")
ABILITIES = 'Strength|Dexterity|Constitution|Intelligence|Wisdom|Charisma'
DAMAGE = 'Acid|Bludgeoning|Cold|Fire|Force|Lightning|Necrotic|Piercing|Poison|Psychic|Radiant|Slashing|Thunder'
SHAPES = 'Sphere|Cone|Cube|Cylinder|Line|Emanation|square'
FIELDS = ['Casting Time', 'Range', 'Component', 'Duration']

# Where the columns of the PDF tear a spell apart, its name, school, numbers and text lie in
# different places of the page. The order of the schools and of the numbers is the same, so
# only the names and the first words of the text have to be given: page -> [name, words].
TORN = {
    108: [['Animal Messenger', 'A Tiny Beast of your choice'], ['Animate Dead', 'Choose a pile of bones']],
    109: [['Antipathy/Sympathy', 'As you cast the spell, choose whether it creates']],
    113: [['Black Tentacles', 'Squirming, ebony tentacles'], ['Blight', 'A creature that you can see within range']],
    116: [['Cloudkill', 'You create a 20-foot-radius Sphere of yellow-green']],
    120: [['Control Weather', 'You take control of the weather'], ['Create Food and Water', 'You create 45 pounds']],
    127: [['Earthquake', 'Choose a point on the ground that you can see'], ['Elementalism', 'You exert control over the elements']],
    137: [['Goodberry', 'Ten berries appear in your hand'], ['Guardian of Faith', 'A Large spectral guardian']],
    144: [['Legend Lore', 'Name or describe a famous person'], ['Light', 'You touch one Large or smaller object']],
    154: [['Power Word Heal', 'A wave of healing energy'], ['Prestidigitation', 'You create a magical effect within range']],
    156: [['Private Sanctum', 'You make an area within range magically secure']],
    158: [['Regenerate', 'A creature you touch regains 4d8']],
    159: [['Reverse Gravity', 'This spell reverses gravity']],
    160: [['Scrying', 'You can see and hear a creature you choose'], ['Secret Chest', 'You hide a chest and all its contents']],
    165: [['Stoneskin', 'Until the spell ends, one willing creature you touch'], ['Starry Wisp', 'You launch a mote of light']],
    166: [['Summon Dragon', 'You call forth a Dragon spirit'], ['Sunbeam', 'You launch a sunbeam']],
    172: [['Wall of Force', 'An Invisible wall of force']],
}


# Read by eye on the page: a column fell into a neighbour, or a saving throw and damage are
# mentioned without being asked for, or are written in another way than usual.
FIXED = {
    'Command': {'range': '60 feet', 'components': ['V'], 'material_gp': 0, 'duration': 'Instantaneous', 'saves': ['Wisdom'], 'upcast': True},
    'Remove Curse': {'range': 'Touch', 'components': ['V', 'S'], 'duration': 'Instantaneous', 'concentration': False, 'saves': []},
    'Programmed Illusion': {'range': '120 feet', 'material_gp': 25, 'duration': 'Until dispelled', 'concentration': False, 'area': '30 Cube'},
    'Bless': {'upcast': True}, 'Sacred Flame': {'saves': ['Dexterity'], 'damage': ['Radiant'], 'grows': True},
    'Suggestion': {'area': ''}, 'Haste': {'saves': []}, 'Beacon of Hope': {'saves': []}, 'Gaseous Form': {'saves': []},
    'Slow': {'saves': ['Wisdom']}, 'Irresistible Dance': {'saves': ['Wisdom']}, 'Conjure Animals': {'saves': ['Dexterity']},
    'Enlarge/Reduce': {'saves': ['Constitution']}, 'Flame Blade': {'damage': ['Fire']}, 'Arcane Sword': {'damage': ['Force']},
    'Spiritual Weapon': {'damage': ['Force']}, 'Conjure Fey': {'damage': ['Psychic']}, 'Delayed Blast Fireball': {'damage': ['Fire']},
    'Guardian of Faith': {'damage': ['Radiant']}, 'Greater Invisibility': {}, 'Wish': {'damage': []},
}


def lines_of(text):
    """(page, line) of the chapter, without footers."""
    for number, page in enumerate(text.split('\f'), 1):
        if 107 <= number <= 175:
            for line in page.split('\n'):
                line = line.strip()
                if line and line != 'System Reference Document 5.2.1' and not re.fullmatch(r'\d{1,3}', line):
                    yield number, line


def block(rows, at):
    """The four numbers that start at this line, and the first line after them."""
    values, i = [], at
    for n, name in enumerate(FIELDS):
        assert rows[i][1].startswith(name), (rows[i], name)
        value = rows[i][1].split(': ', 1)[1]
        i += 1
        while i < len(rows) and (n < 3 and not rows[i][1].startswith(FIELDS[n + 1]) or n == 3 and value.count('(') > value.count(')')):
            value += ' ' + rows[i][1]
            i += 1
        values.append(value)
    return values, i


def read(rows):
    """[name, page, head, numbers, first line of the text] of every spell."""
    blocks = {i: block(rows, i) for i, (_, line) in enumerate(rows) if line.startswith('Casting Time: ')}
    after = {end for _, end in blocks.values()}
    crowded = {i for i in blocks if i in after or blocks[i][1] in blocks}
    out, heads, spare = [], {}, dict(blocks)
    for i, (page, line) in enumerate(rows):
        if re.match(r'(Level \d (%s)|(%s) Cantrip) \(' % (SCHOOLS, SCHOOLS), line):
            size = 1
            while ')' not in ' '.join(row[1] for row in rows[i:i + size]):
                size += 1
            found = HEAD.match(' '.join(row[1] for row in rows[i:i + size]))
            name = rows[i - 1][1]
            torn = [entry[0] for entry in TORN.get(page, [])]
            if i + size in blocks and i + size not in crowded and NAME.match(name) and name not in torn:
                out.append([name, page, found, blocks[i + size][0], blocks[i + size][1]])
                del spare[i + size]
            else:
                heads.setdefault(page, []).append(found)
    for page, entries in TORN.items():
        own = [spare.pop(i)[0] for i in sorted(spare) if rows[i][0] == page]
        # The numbers of the first spell of a page may still be at the end of the page before.
        assert len(own) == len(entries) == len(heads.get(page, [])), (page, entries, own, heads.get(page))
        for (name, words), found, numbers in zip(entries, heads.pop(page), own):
            starts = [i for i, (at, line) in enumerate(rows) if at in (page, page + 1) and line.startswith(words)]
            assert len(starts) == 1, (name, starts)
            out.append([name, page, found, numbers, starts[0]])
    assert not spare and not heads, (spare, heads)
    return out


def main(source, target):
    rows = list(lines_of(open(source, encoding='utf-8', errors='replace').read()))
    found = read(rows)
    starts = {entry[4] for entry in found}
    stops = {i for i, (_, line) in enumerate(rows) if line.startswith('Casting Time: ') or HEAD.match(line + ')') or re.match(r'Level \d (%s) \(' % SCHOOLS, line)}
    spells = []
    for name, page, head, (time, reach, components, lasts), at in found:
        end = at + 1
        while end < len(rows) and end not in starts and end not in stops:
            end += 1
        text = re.sub(r'- (?=[a-z])', '', ' '.join(row[1] for row in rows[at:end]))
        circle = int(head.group(1) or 0)
        saves = sorted(set(re.findall(r'(%s) sav(?:ing throw|e)' % ABILITIES, text)))
        shape = re.search(r'(\d+)-foot(?:-(?:radius|high|long|wide))?,?[^.]{0,40}? ?(%s)\b' % SHAPES, text)
        cost = re.search(r'([\d,]+)\+? GP', components)
        spells.append({
            'name': name, 'page': page, 'circle': circle, 'school': head.group(2) or head.group(3),
            'classes': [cls.strip() for cls in head.group(4).split(',')],
            'time': 'Reaction' if time.startswith('Reaction') else re.sub(r', which you take.*| or Ritual', '', time), 'ritual': 'Ritual' in time, 'range': reach,
            'components': [letter for letter in 'VSM' if re.search(r'\b%s\b' % letter, components.split('(')[0])],
            'material_gp': int(cost.group(1).replace(',', '')) if cost else 0, 'consumed': 'consume' in components,
            'duration': re.sub(r'^Concentration,? ', '', lasts), 'concentration': lasts.startswith('Concentration'),
            'attack': bool(re.search(r'(ranged|melee) spell attack', text)), 'saves': saves,
            'damage': sorted(set(re.findall(r'\d+d\d+(?: \+ \d+)? (%s) damage' % DAMAGE, text))),
            'heals': bool(re.search(r'(?<!can’t )regains? (?:all its |a number of )?Hit Points|regains? \d|restor\w+ [^.]{0,40}Hit Point', text)),
            'area': '%s %s' % shape.groups() if shape else '',
            'upcast': 'Using a Higher-Level Spell Slot' in text, 'grows': 'Cantrip Upgrade' in text,
        })
        spells[-1].update(FIXED.get(name, {}))
    spells.sort(key=lambda spell: (spell['circle'], spell['name']))
    with open(target, 'w', encoding='utf-8') as out:
        out.write('[\n' + ',\n'.join(json.dumps(spell, ensure_ascii=False) for spell in spells) + '\n]\n')
    print(len(spells), 'spells', [sum(spell['circle'] == c for spell in spells) for c in range(10)])


if __name__ == '__main__':
    main(*sys.argv[1:3])
