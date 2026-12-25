"""Builds assets/quran/quran.json from the quran-json npm package.

Usage:
  curl -sSL -o quran-json.tgz https://registry.npmjs.org/quran-json/-/quran-json-3.1.2.tgz
  tar xzf quran-json.tgz
  python3 -I tool/quran/build_asset.py package/dist/quran_id.json assets/quran/quran.json

Source: quran-json 3.1.2 by Risan Bagja Pradana (CC BY-SA 4.0), which takes
the Uthmani text and the Indonesian Ministry of Religious Affairs translation
from The Noble Qur'an Encyclopedia (quranenc.com).

Changes made here:
- The Arabic text uses the legacy KFGQPC code points for the open tanween
  marks. They are mapped to the Unicode ones, which the bundled Amiri Quran
  font draws: U+0657 -> U+08F0, U+065E -> U+08F1, U+0656 -> U+08F2.
- The translation carries footnote numbers such as "menginfakkan6)" whose
  notes are not in the source. The numbers are removed.
"""

import json
import re
import sys

OPEN_TANWEEN = str.maketrans({
    '\u0657': '\u08f0',  # open fathatan
    '\u065e': '\u08f1',  # open dammatan
    '\u0656': '\u08f2',  # open kasratan
})
FOOTNOTE = re.compile(r'(?<![\d(])\s?\d{1,4}\)')


def clean_translation(text):
    cleaned = FOOTNOTE.sub('', text)
    if cleaned != text:
        cleaned = re.sub(r' ([,.;:!?])', r'\1', cleaned)
    return cleaned.strip()


def main(source, target):
    surahs = json.load(open(source, encoding='utf-8'))
    assert len(surahs) == 114
    out = []
    for surah in surahs:
        out.append({
            'n': surah['id'],
            'ar': surah['name'],
            'latin': surah['transliteration'],
            'id': surah['translation'],
            'type': surah['type'],
            'ayahs': [
                [verse['text'].translate(OPEN_TANWEEN), clean_translation(verse['translation'])]
                for verse in surah['verses']
            ],
        })
    assert sum(len(s['ayahs']) for s in out) == 6236
    with open(target, 'w', encoding='utf-8') as f:
        json.dump({'surahs': out}, f, ensure_ascii=False, separators=(',', ':'))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
