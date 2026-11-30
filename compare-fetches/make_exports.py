#!/usr/bin/env python3
"""Writes synthetic fetches of the same data set in different forms.
No real data. Fixed seed."""
import csv, io, json, random, sys, unicodedata
from decimal import Decimal

# Shared generator with a fixed seed, so every run writes the same cases.
rnd = random.Random(20261129)

# Free-text answers that are hard to export: delimiters, quotes, line breaks,
# accents, a decimal comma, leading zeros and a leading space.
TEXTE = [
    '',
    'Müde; aber ok',
    'Größe "M"',
    'Zeile1\r\nZeile2',
    'naïve café',
    'ok',
    '1,5 Stunden',
    '007',
    ' führendes Leerzeichen',
]


def make_cases(n, start=1):
    """Returns n synthetic survey cases with IDs from start on, all values as text."""
    rows = []
    for i in range(start, start + n):
        # About 8 % of the cases are not completed.
        done = rnd.random() > 0.08
        t0 = (
            f'2026-10-{rnd.randint(1, 28):02d} '
            f'{rnd.randint(7, 22):02d}:{rnd.randint(0, 59):02d}:{rnd.randint(0, 59):02d}'
        )
        r = {
            'id': str(i),
            'token': f'{rnd.randrange(16**8):08x}',
            'startdate': t0,
            'submitdate': t0[:11] + '23:59:59' if done else '',
            'plz': f'{rnd.randint(1000, 99999):05d}',
            'alter': str(rnd.randint(18, 80)),
            # LimeSurvey: decimal(30,10)
            'stimmung': f'{Decimal(rnd.randint(0, 1000)) / 10:.10f}',
            'hf_mittel': f'{Decimal(rnd.randint(450000, 1800000)) / 10000:.10f}',
            'schritte': str(rnd.choice([0, 100000, 12345, 1000000, 8500])),
            'freitext': rnd.choice(TEXTE),
        }

        # 20 Likert items (1 to 5). About 5 % are skipped, and cases that are
        # not completed stop after item 8.
        for q in range(1, 21):
            r[f'Q{q:02d}'] = (
                '' if (rnd.random() < 0.05 or (not done and q > 8))
                else str(rnd.randint(1, 5))
            )
        rows.append(r)
    return rows


def w_limesurvey(rows, path):
    """Writes like the LimeSurvey CsvWriter: BOM, ';', CRLF, all values quoted, id ASC."""
    cols = list(rows[0])
    # Quote every value and double the quotes inside it.
    q = lambda v: '"' + v.replace('"', '""') + '"'
    with open(path, 'wb') as f:
        f.write(b'\xef\xbb\xbf')
        f.write((';'.join(q(c) for c in cols) + '\r\n').encode('utf-8'))
        for r in rows:
            f.write((';'.join(q(r[c]) for c in cols) + '\r\n').encode('utf-8'))


def num(v):
    """Returns an int for a whole number and a float otherwise, as a JSON export does."""
    d = Decimal(v)
    return int(d) if d == d.to_integral_value() else float(d)


# Columns that hold numbers.
NUMCOLS = {'alter', 'stimmung', 'hf_mittel', 'schritte'} | {f'Q{q:02d}' for q in range(1, 21)}


def w_json(rows, path, r2):
    """Writes like a JSON fetch: JSON numbers, no empty values, any order, ISO 'T'."""
    rows = rows[:]
    r2.shuffle(rows)
    out = []
    for r in rows:
        o = {}
        # The key order is shuffled per case as well.
        keys = list(r)
        r2.shuffle(keys)
        for k in keys:
            if r[k] == '':
                continue
            # Numbers become JSON numbers, and dates get a "T" between date and time.
            o[k] = (
                num(r[k]) if k in NUMCOLS
                else (r[k].replace(' ', 'T') if k.endswith('date') else r[k])
            )
        out.append(o)
    json.dump(out, open(path, 'w', encoding='utf-8'), ensure_ascii=True)


def w_dekomma(rows, path, r2, enc='cp1252'):
    """Writes a TSV with decimal comma, the given encoding, shuffled rows and columns, LF."""
    rows = rows[:]
    r2.shuffle(rows)
    cols = list(rows[0])
    r2.shuffle(cols)
    buf = io.StringIO(newline='')
    w = csv.writer(buf, delimiter='\t', lineterminator='\n', quoting=csv.QUOTE_MINIMAL)
    w.writerow(cols)
    for r in rows:
        line = []
        for c in cols:
            v = r[c]
            if c in NUMCOLS and v != '':
                d = Decimal(v).normalize()
                v = format(d, 'f').replace('.', ',')
                # Some decimals get a trailing zero that does not change the value.
                if r2.random() < 0.3 and ',' in v:
                    v += '0'
            elif c == 'freitext' and enc.startswith('utf'):
                # UTF encodings also get the free text in NFD form.
                v = unicodedata.normalize('NFD', v)
            line.append(v)
        w.writerow(line)
    open(path, 'wb').write(buf.getvalue().encode(enc))


if __name__ == '__main__':
    out = sys.argv[1]

    # Fetch 1: 500 cases as LimeSurvey CSV. 37 more cases arrive by fetch 2.
    base = make_cases(500)
    neu = make_cases(37, start=501)
    w_limesurvey(base, f'{out}/abruf1_limesurvey.csv')

    # Separate generator for the shuffling and for the answers added in fetch 2.
    r2 = random.Random(1)

    # Fetch 2: 4 cases not yet completed at the first fetch are now completed
    later = [dict(r) for r in base]
    offen = [r for r in later if r['submitdate'] == ''][:4]
    for r in offen:
        r['submitdate'] = '2026-11-02 08:00:00'
        for q in range(9, 21):
            r[f'Q{q:02d}'] = str(r2.randint(1, 5))
    # The same data in three export forms.
    w_json(later + neu, f'{out}/abruf2_json.json', r2)
    w_dekomma(later + neu, f'{out}/abruf2_dekomma_cp1252.tsv', r2)
    w_dekomma(later + neu, f'{out}/abruf2_dekomma_utf16_nfd.tsv', r2, enc='utf-16')

    # Fetch 3: like fetch 2, but on the server one completed case was changed and one was deleted
    tam = [dict(r) for r in later]
    fertig = [r for r in tam if r['submitdate'] != '' and r not in offen]
    fertig[10]['stimmung'] = f"{Decimal(fertig[10]['stimmung']) + Decimal('0.1'):.10f}"
    fertig[20]['Q03'] = '5' if fertig[20]['Q03'] != '5' else '4'
    weg = fertig[30]['id']
    tam = [r for r in tam if r['id'] != weg]
    w_json(tam + neu, f'{out}/abruf3_manipuliert.json', r2)

    print('geschrieben: 500 Faelle Basis, +37 neue, 4 fortgesetzt; Abruf 3: 2 Werte geaendert (id',
          fertig[10]['id'], fertig[20]['id'], '), 1 Fall geloescht (id', weg, ')')
