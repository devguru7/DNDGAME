#!/usr/bin/env python3
"""From the registry of spells to the game and to the reader:

    python3 tools/registry/book.py

docs/registry/spells.json (facts of the SRD) and docs/registry/spells_status.json (what the
game does, written by hand) become game/core/wonders.gd, the spells a master rules on, and
docs/SPELLS.md, the table of all spells. A test compares the files, so run it after a change."""
import json, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CLASSES = {'Bard': 'bard', 'Cleric': 'priest', 'Druid': 'druid', 'Paladin': 'paladin', 'Ranger': 'ranger', 'Sorcerer': 'sorcerer', 'Warlock': 'warlock', 'Wizard': 'wizard'}
SHORT = {'Bard': 'Бард', 'Cleric': 'Жрец', 'Druid': 'Друид', 'Paladin': 'Паладин', 'Ranger': 'Следопыт', 'Sorcerer': 'Чародей', 'Warlock': 'Колдун', 'Wizard': 'Волшебник'}
SCHOOLS = {'Abjuration': 'Ограждение', 'Conjuration': 'Вызов', 'Divination': 'Прорицание', 'Enchantment': 'Очарование', 'Evocation': 'Воплощение',
           'Illusion': 'Иллюзия', 'Necromancy': 'Некромантия', 'Transmutation': 'Преобразование'}
SAVES = {'Strength': 'str', 'Dexterity': 'dex', 'Constitution': 'con', 'Intelligence': 'int', 'Wisdom': 'wis', 'Charisma': 'cha'}
SAVE_RU = {'Strength': 'СИЛ', 'Dexterity': 'ЛОВ', 'Constitution': 'ТЕЛ', 'Intelligence': 'ИНТ', 'Wisdom': 'МУД', 'Charisma': 'ХАР'}
STATES = {'auto': 'само', 'partial': 'частично', 'manual': 'через мастера', 'absent': 'нет'}
CIRCLES = ['Заговоры', 'I круг', 'II круг', 'III круг', 'IV круг', 'V круг', 'VI круг', 'VII круг', 'VIII круг', 'IX круг']
UNITS = [('minutes', 'мин'), ('minute', 'мин'), ('hours', 'ч'), ('hour', 'ч'), ('days', 'дн.'), ('day', 'день'), ('rounds', 'раундов'), ('round', 'раунд'), ('feet', 'фт'), ('miles', 'миль'), ('mile', 'миля')]
WORDS = {'Instantaneous': 'мгновенно', 'Until dispelled': 'пока не рассеют', 'Until dispelled or triggered': 'пока не сработает', 'Special': 'особо',
         'Self': 'на себя', 'Touch': 'касание', 'Unlimited': 'без предела', 'Sight': 'взгляд',
         'Action': 'действие', 'Bonus Action': 'бонусное', 'Reaction': 'реакция', 'Action (Overgrowth) or 8 hours (Enrichment)': 'действие или 8 ч'}


def russian(value):
    if value in WORDS:
        return WORDS[value]
    value = re.sub(r'^[Uu]p to ', 'до ', value)
    for english, short in UNITS:
        value = re.sub(r'\b%s\b' % english, short, value)
    return value


def metres(text):
    """The game measures in metres: 5 feet are 1.5 m."""
    def length(found):
        value = int(found.group(1)) * 0.3
        return ('%.1f' % value).rstrip('0').rstrip('.').replace('.', ',') + ' м'
    return re.sub(r'(\d+) миля', '1,6 км', re.sub(r'(\d+) миль', lambda found: '%d км' % round(int(found.group(1)) * 1.6), re.sub(r'(\d+) фт', length, text)))


def gd(value):
    return json.dumps(value, ensure_ascii=False)


def main():
    folder = os.path.join(ROOT, 'docs', 'registry')
    facts = json.load(open(os.path.join(folder, 'spells.json'), encoding='utf-8'))
    status = json.load(open(os.path.join(folder, 'spells_status.json'), encoding='utf-8'))
    assert {spell['name'] for spell in facts} == set(status), 'the two files list different spells'
    book = []
    for spell in facts:
        own = status[spell['name']]
        assert own['state'] in STATES and (own['state'] in ('auto', 'partial')) == ('by' in own) and (own['state'] != 'manual' or 'card' in own), spell['name']
        if 'card' in own:
            entry = {'name': own['ru'], 'page': spell['page'], 'circle': spell['circle'], 'who': [CLASSES[cls] for cls in spell['classes']], 'time': russian(spell['time']),
                     'slow': spell['time'] not in ('Action', 'Bonus Action') and not spell['time'].startswith('Action ('), 'ritual': spell['ritual'], 'range': metres(russian(spell['range'])),
                     'lasts': russian(spell['duration']), 'keep': spell['concentration'], 'school': SCHOOLS[spell['school']], 'save': SAVES[spell['saves'][0]] if spell['saves'] else '',
                     'cost': spell['material_gp'], 'card': own['card'][:1].upper() + own['card'][1:], 'win': own.get('win', 'none')}
            book.append('\t%s: %s,' % (gd(re.sub(r'[^a-z]+', '_', spell['name'].lower().replace('’', ''))), gd(entry)))
    with open(os.path.join(ROOT, 'game', 'core', 'wonders.gd'), 'w', encoding='utf-8') as out:
        out.write('extends RefCounted\n## Spells whose outcome a master decides: SRD 5.2.1 facts and one line on what they do.\n'
                  '## Written by tools/registry/book.py from docs/registry; change it there, not here.\n\nconst ALL := {\n' + '\n'.join(book) + '\n}\n')
    count = {state: [sum(status[s['name']]['state'] == state and s['circle'] == c for s in facts) for c in range(10)] for state in STATES}
    lines = ['# Заклинания SRD 5.2.1: что умеет игра', '',
             'Файл собирает `tools/registry/book.py` из `docs/registry/spells.json` (факты SRD, стр. 107–175) и `docs/registry/spells_status.json`',
             '(состояние в игре, ведётся вручную). Числа берутся из текста документа программой, поэтому колонки «спасбросок» и «урон» — ориентир, а не замена правил.', '',
             '- **само** — игра сама проверяет цель, тратит ячейку, бросает кости и применяет исход;',
             '- **частично** — работает с названным ограничением;',
             '- **через мастера** — герой колдует клавишей «Своё действие», ячейка и концентрация считаются, исход решает мастер по карточке;',
             '- **нет** — в игре его нет, и кнопки для него тоже нет. Круги IV–IX героям 5 уровня недоступны.', '',
             '| | ' + ' | '.join(['0'] + 'I II III IV V VI VII VIII IX'.split()) + ' | Всего |', '|' + '---|' * 12]
    for state, title in STATES.items():
        lines.append('| %s | %s | **%d** |' % (title, ' | '.join(str(n) if n else '·' for n in count[state]), sum(count[state])))
    lines.append('| всего | %s | **%d** |' % (' | '.join(str(sum(count[state][c] for state in STATES)) for c in range(10)), len(facts)))
    for circle in range(10):
        lines += ['', '## ' + CIRCLES[circle], '', '| Заклинание | SRD | Школа | Классы | Время | Дальность | Комп. | Длится | Спас / урон | В игре |', '|---|---|---|---|---|---|---|---|---|---|']
        for spell in sorted((s for s in facts if s['circle'] == circle), key=lambda s: status[s['name']]['ru']):
            own = status[spell['name']]
            harm = ' '.join(filter(None, ['атака' if spell['attack'] else '', '/'.join(SAVE_RU[save] for save in spell['saves']), 'лечит' if spell['heals'] else '', 'урон' if spell['damage'] else ''])) or '—'
            does = '**%s**' % STATES[own['state']] if own['state'] != 'absent' else 'нет'
            if 'by' in own:
                does += ': ' + ', '.join('`%s`' % name for name in own['by'])
            if own.get('note'):
                does += '; ' + own['note']
            lines.append('| %s (%s) | %d | %s | %s | %s%s | %s | %s%s | %s%s | %s | %s |' % (
                own['ru'], spell['name'], spell['page'], SCHOOLS[spell['school']], ', '.join(SHORT[cls] for cls in spell['classes']), russian(spell['time']), ', ритуал' if spell['ritual'] else '',
                russian(spell['range']), ''.join({'V': 'В', 'S': 'С', 'M': 'М'}[c] for c in spell['components']), ' %d зм' % spell['material_gp'] if spell['material_gp'] else '',
                'конц., ' if spell['concentration'] else '', russian(spell['duration']), harm, does))
    lines += ['', 'SRD 5.2.1 © Wizards of the Coast LLC, CC-BY-4.0; русские названия и пояснения свои.', '']
    with open(os.path.join(ROOT, 'docs', 'SPELLS.md'), 'w', encoding='utf-8') as out:
        out.write('\n'.join(lines))
    print(len(book), 'cards;', {STATES[state]: sum(count[state]) for state in STATES})


if __name__ == '__main__':
    main()
