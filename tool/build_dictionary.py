"""Genera assets/dictionary/es.txt: todas las formas de las palabras del
diccionario Hunspell de español (variante chilena, proyecto RLA-ES de
LibreOffice), normalizadas como en la app (mayúsculas, sin tildes, con Ñ),
una por línea y ordenadas.

Uso:
    python tool/build_dictionary.py RUTA/es_CL.aff RUTA/es_CL.dic [extra.txt]

Los archivos se bajan de
https://github.com/LibreOffice/dictionaries/tree/master/es
Licencia del diccionario: GPLv3, LGPLv3 o MPL 1.1 (a elección); aquí se usa
bajo MPL 1.1 (ver assets/dictionary/LICENCIA.txt).

`extra.txt` (opcional) agrega palabras que falten, una por línea.
"""

import re
import sys
from pathlib import Path

ACCENTS = str.maketrans({
    'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U', 'Ü': 'U',
    'À': 'A', 'È': 'E', 'Ì': 'I', 'Ò': 'O', 'Ù': 'U',
    'Ä': 'A', 'Ë': 'E', 'Ï': 'I', 'Ö': 'O',
    'Â': 'A', 'Ê': 'E', 'Î': 'I', 'Ô': 'O', 'Û': 'U',
})
ONLY_LETTERS = re.compile(r'^[A-ZÑ]+$')


def normalize(word: str) -> str:
    return word.strip().upper().translate(ACCENTS)


class Rule:
    def __init__(self, strip, add, flags, condition, suffix):
        self.strip = '' if strip == '0' else strip
        self.add = '' if add == '0' else add
        self.flags = flags
        cond = '.' if condition in ('', '.') else condition
        self.cond = re.compile(cond + '$' if suffix else '^' + cond)
        self.suffix = suffix

    def apply(self, word):
        if not self.cond.search(word):
            return None
        if self.suffix:
            if not word.endswith(self.strip):
                return None
            base = word[:len(word) - len(self.strip)] if self.strip else word
            return base + self.add
        if not word.startswith(self.strip):
            return None
        return self.add + word[len(self.strip):]


def parse_aff(path):
    affixes = {}  # flag -> (suffix?, cross?, [Rule])
    lines = Path(path).read_text(encoding='utf-8').splitlines()
    i = 0
    while i < len(lines):
        parts = lines[i].split()
        if len(parts) >= 4 and parts[0] in ('PFX', 'SFX') and parts[2] in ('Y', 'N'):
            kind, flag, cross, count = parts[0], parts[1], parts[2] == 'Y', int(parts[3])
            rules = []
            for j in range(1, count + 1):
                p = lines[i + j].split()
                add, _, flags = p[3].partition('/')
                cond = p[4] if len(p) > 4 else '.'
                rules.append(Rule(p[2], add, flags, cond, kind == 'SFX'))
            affixes[flag] = (kind == 'SFX', cross, rules)
            i += count + 1
        else:
            i += 1
    return affixes


def expand(word, flags, affixes):
    forms = {word}
    suffixed = []  # (forma, cruzable, flags de continuación)
    for f in flags:
        entry = affixes.get(f)
        if not entry or not entry[0]:
            continue
        _, cross, rules = entry
        for r in rules:
            new = r.apply(word)
            if new is None:
                continue
            forms.add(new)
            suffixed.append((new, cross, r.flags))
            # Segundo nivel de sufijos (clases de continuación).
            for f2 in r.flags:
                e2 = affixes.get(f2)
                if e2 and e2[0]:
                    for r2 in e2[2]:
                        new2 = r2.apply(new)
                        if new2 is not None:
                            forms.add(new2)
    for f in flags:
        entry = affixes.get(f)
        if not entry or entry[0]:
            continue
        _, cross, rules = entry
        for r in rules:
            new = r.apply(word)
            if new is not None:
                forms.add(new)
            if cross:
                for s, s_cross, _ in suffixed:
                    if s_cross:
                        new = r.apply(s)
                        if new is not None:
                            forms.add(new)
    return forms


def main():
    aff, dic = sys.argv[1], sys.argv[2]
    extra = sys.argv[3] if len(sys.argv) > 3 else None
    affixes = parse_aff(aff)
    words = set()
    lines = Path(dic).read_text(encoding='utf-8').splitlines()[1:]
    for line in lines:
        entry = line.split('\t')[0].split(' ')[0].strip()
        if not entry:
            continue
        word, _, flags = entry.partition('/')
        # Siglas (ADN, ABS): no cuentan como palabras.
        if len(word) > 1 and word.isupper():
            continue
        for form in expand(word, flags, affixes):
            n = normalize(form)
            if ONLY_LETTERS.match(n):
                words.add(n)
    if extra:
        for line in Path(extra).read_text(encoding='utf-8').splitlines():
            n = normalize(line)
            if n and not n.startswith('#') and ONLY_LETTERS.match(n):
                words.add(n)
    out = Path(__file__).resolve().parent.parent / 'assets' / 'dictionary' / 'es.txt'
    out.parent.mkdir(parents=True, exist_ok=True)
    # Orden por código de carácter (igual que compara Dart).
    out.write_text('\n'.join(sorted(words)) + '\n', encoding='utf-8', newline='\n')
    print(f'{len(words)} palabras -> {out} ({out.stat().st_size // 1024} KB)')


if __name__ == '__main__':
    main()
