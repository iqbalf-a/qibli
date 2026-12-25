"""Adds tajweed rule positions to assets/quran/quran.json.

Usage:
  git clone --depth 1 https://github.com/cpfair/quran-tajweed
  # Tanzil's Uthmani text, used only to line the annotations up with our
  # text; it is not shipped. pyquran 2.0.1 carries a copy:
  curl -sSL -o pyquran.whl https://files.pythonhosted.org/packages/d8/a0/a3a9da7853af4c849e0c8075439fd0f170fad4ea5109b74ba22a4deb9af6/pyquran-2.0.1-py3-none-any.whl
  unzip -p pyquran.whl pyquran/QuranCorpus/quran-uthmani.xml > quran-uthmani.xml
  python3 -I tool/quran/tajweed.py \\
    quran-tajweed/output/tajweed.hafs.uthmani-pause-sajdah.json \\
    quran-uthmani.xml assets/quran/quran.json

Run it after build_asset.py. Each ayah gets a third entry: a flat list of
[rule, start, end, ...], with rule an index into RULES and start and end
code point offsets into the ayah's Arabic text as stored in the asset.

Source: Tajweed annotations by Collin Fair (cpfair/quran-tajweed),
licensed CC BY 4.0. They give code point offsets into the Uthmani text of
Tanzil.net as of April 2017, a copy of which is no longer published. This
script rebuilds that text from a later Tanzil release, then carries each
annotation over to the asset's text (which comes from quranenc.com and
spells some marks differently), and keeps it only if it then lands on a
letter its rule allows (hamzat wasl on alif wasla, qalqalah on qaf, ta,
ba, jim or dal, and so on). About 99.5% of the annotations are kept.
"""

import difflib
import json
import re
import sys
import xml.etree.ElementTree as ET

RULES = [
    'ghunnah',
    'ikhfa',
    'ikhfa_shafawi',
    'idghaam_ghunnah',
    'idghaam_shafawi',
    'idghaam_no_ghunnah',
    'idghaam_mutajanisayn',
    'idghaam_mutaqaribayn',
    'iqlab',
    'qalqalah',
    'madd_2',
    'madd_246',
    'madd_munfasil',
    'madd_muttasil',
    'madd_6',
    'hamzat_wasl',
    'lam_shamsiyyah',
    'silent',
]

TANWEEN = '\u064b\u064c\u064d\u08f0\u08f1\u08f2'
VOWELS = '\u064e\u064f\u0650'
NOON_RULE = 'ن' + TANWEEN
FIRST_LETTER = {
    'hamzat_wasl': '\u0671',
    'lam_shamsiyyah': 'ل',
    'qalqalah': 'قطبجد',
    'ghunnah': 'نم',
    'ikhfa': NOON_RULE,
    'idghaam_ghunnah': NOON_RULE,
    'idghaam_no_ghunnah': NOON_RULE,
    # Tanween before ba is written as a vowel and a small meem.
    'iqlab': NOON_RULE + VOWELS + '\u06e2\u06ed',
    'ikhfa_shafawi': 'م',
    'idghaam_shafawi': 'م',
}
MADD_LETTERS = 'اويىآۦۥٓ\u06e6\u06e5\u0670'


def fits(text, rule, start, end):
    """Whether the span lands on a letter that its rule allows."""
    if not 0 <= start < end <= len(text):
        return False
    span = text[start:end]
    if rule.startswith('madd'):
        return any(c in MADD_LETTERS for c in span)
    allowed = FIRST_LETTER.get(rule)
    return allowed is None or span[0] in allowed


def tanzil_2017(text):
    """Tanzil's later spelling, turned back into the April 2017 one."""
    text = text.replace('\u0640\u0670', '\u0670')
    text = re.sub(' [\u06d6-\u06dc]', '', text)
    text = re.sub('\u0652\u0640\u0654', '\u0652\u0621', text)
    return text.replace('\u0640\u06e7', '\u06e7')


def weak(rule):
    return rule.startswith('madd') or rule == 'silent'


def resolve(text, annotations):
    """Annotations with the shift that puts them on the right letters.

    A few spellings still differ from the 2017 text, so the offsets drift
    by a character or two inside some ayahs. A rule that misses its letter
    is moved to the nearest shift at which it and the next two rules all
    fit, and later rules keep that shift. A madd or silent rule, which its
    letters alone cannot place, is only kept at the current shift.
    """
    annotations = sorted(annotations, key=lambda a: a['start'])
    placed = []
    shift = 0
    for i, a in enumerate(annotations):
        rule = a['rule']
        if fits(text, rule, a['start'] + shift, a['end'] + shift):
            placed.append((rule, a['start'] + shift, a['end'] + shift))
            continue
        if weak(rule):
            continue
        following = [b for b in annotations[i + 1:] if not weak(b['rule'])][:2]
        for candidate in sorted(range(-3, 4), key=lambda d: abs(d - shift)):
            if candidate == shift:
                continue
            if fits(text, rule, a['start'] + candidate, a['end'] + candidate) and all(
                fits(text, b['rule'], b['start'] + candidate, b['end'] + candidate)
                for b in following
            ):
                shift = candidate
                placed.append((rule, a['start'] + shift, a['end'] + shift))
                break
    return placed


SAME_MARK = str.maketrans({
    '\u06e1': '\u0652',
    '\u08f0': '\u064b',
    '\u08f1': '\u064c',
    '\u08f2': '\u064d',
})


def index_map(source, target):
    """Offsets in source mapped to offsets in target, where they match."""
    a = [c.translate(SAME_MARK) for c in source]
    b = [c.translate(SAME_MARK) for c in target]
    mapping = [None] * (len(source) + 1)
    matcher = difflib.SequenceMatcher(None, a, b, autojunk=False)
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == 'equal' or (tag == 'replace' and i2 - i1 == j2 - j1):
            for k in range(i2 - i1):
                mapping[i1 + k] = j1 + k
    mapping[len(source)] = len(target)
    return mapping


def main(tajweed_path, tanzil_path, asset_path):
    with open(tajweed_path, encoding='utf-8') as f:
        annotations = {(a['surah'], a['ayah']): a['annotations'] for a in json.load(f)}
    tanzil = {}
    for sura in ET.parse(tanzil_path).getroot().iter('sura'):
        for aya in sura.iter('aya'):
            # The 2017 text starts each surah's first ayah with the basmala.
            text = aya.get('text')
            if aya.get('bismillah'):
                text = aya.get('bismillah') + ' ' + text
            tanzil[(int(sura.get('index')), int(aya.get('index')))] = tanzil_2017(text)
    with open(asset_path, encoding='utf-8') as f:
        asset = json.load(f)

    total = kept = 0
    for s, surah in enumerate(asset['surahs'], start=1):
        for a, ayah in enumerate(surah['ayahs'], start=1):
            key = (s, a)
            ours = ayah[0]
            mapping = index_map(tanzil[key], ours)
            marks = []
            for rule, start, end in resolve(tanzil[key], annotations[key]):
                # Rules on the basmala before a first ayah find no match.
                begin, last = mapping[start], mapping[end - 1]
                if begin is None or last is None:
                    continue
                if fits(ours, rule, begin, last + 1):
                    marks.append((begin, last + 1, RULES.index(rule)))
            marks.sort()
            ayah[2:] = [[n for begin, end, rule in marks for n in (rule, begin, end)]]
            total += len(annotations[key])
            kept += len(marks)

    assert kept > 0.99 * total, (kept, total)
    with open(asset_path, 'w', encoding='utf-8') as f:
        json.dump(asset, f, ensure_ascii=False, separators=(',', ':'))
    print(f'kept {kept} of {total} annotations')


if __name__ == '__main__':
    main(*sys.argv[1:])
