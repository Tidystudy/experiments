#!/usr/bin/env python3
"""fallgleich: compares two fetches of the same data set case by case,
independent of row and column order, delimiter, encoding and number format.
Standard library only. Experiment code, not a product."""
import csv, hashlib, io, json, re, sys, unicodedata
from decimal import Decimal, InvalidOperation, Context, ROUND_HALF_EVEN

# Significant digits kept when comparing numbers. 15 is safe for doubles.
SIG = 15

# A plain number with point or comma as decimal mark. Leading zeros are not
# allowed, so codes such as postal code "01234" stay text.
NUM_STRICT = re.compile(r'^-?(0|[1-9]\d*)([.,]\d+)?([eE][-+]?\d+)?$')

# Date and time, with "T" or a space, optional seconds, zero fractions and "Z".
DT = re.compile(r'^(\d{4})-(\d\d)-(\d\d)[ T](\d\d):(\d\d)(?::(\d\d))?(?:\.0+)?Z?$')


def decode(raw: bytes) -> str:
    """Decodes file bytes by BOM, then as UTF-8, with cp1252 as fallback."""
    if raw[:3] == b'\xef\xbb\xbf':
        return raw[3:].decode('utf-8')
    if raw[:2] in (b'\xff\xfe', b'\xfe\xff'):
        return raw.decode('utf-16')
    try:
        return raw.decode('utf-8')
    except UnicodeDecodeError:
        return raw.decode('cp1252')


def read_table(path):
    """Reads a CSV, TSV or JSON export as a list of dicts (column -> raw text or None)."""
    raw = open(path, 'rb').read()
    text = decode(raw)

    # JSON: keep numbers as their source text, so no float rounding happens.
    if text.lstrip()[:1] in '[{':
        data = json.loads(text, parse_float=lambda s: s, parse_int=lambda s: s)
        if isinstance(data, dict):  # SoSci style: {"data": {"C1": {...}}}
            data = list(data.get('data', data).values())
        return [
            {k: (None if v is None else str(v)) for k, v in row.items()}
            for row in data
        ]

    # CSV or TSV: the delimiter is the one that occurs most often in the header.
    first = text.split('\n', 1)[0]
    delim = max(';,\t', key=first.count)
    rows = list(csv.reader(io.StringIO(text, newline=''), delimiter=delim))
    head = [h.strip() for h in rows[0]]
    # Fully empty rows are skipped.
    return [dict(zip(head, r)) for r in rows[1:] if any(c != '' for c in r)]


def canon_number(s):
    """Returns a number in canonical form, or None if s is not a plain number."""
    s = s.strip()
    if not NUM_STRICT.match(s):
        return None
    try:
        d = Decimal(s.replace(',', '.'))
    except InvalidOperation:
        return None

    # Round to SIG digits, then write without exponent and trailing zeros.
    d = Context(prec=SIG, rounding=ROUND_HALF_EVEN).plus(d)
    if d == 0:
        return '0'  # also covers -0 and 0.000
    t = format(d.normalize(), 'f')
    return t


def canon_text(s):
    """Normalizes text to NFC and all line breaks to LF."""
    s = unicodedata.normalize('NFC', s).replace('\r\n', '\n').replace('\r', '\n')
    return s


def canon_dt(s):
    """Returns a timestamp as YYYY-MM-DDTHH:MM:SS, or None if s is not one."""
    m = DT.match(s.strip())
    if not m:
        return None
    y, mo, d, h, mi, sec = m.groups()
    return f'{y}-{mo}-{d}T{h}:{mi}:{sec or "00"}'


def infer_schema(rows, na_tokens):
    """Assigns each column the type 'datetime', 'number' or 'text'."""
    # Collect all values per column.
    cols = {}
    for r in rows:
        for k, v in r.items():
            cols.setdefault(k, []).append(v)

    # A column gets a type only if all its non-missing values fit it.
    schema = {}
    for k, vals in cols.items():
        vals = [v for v in vals if v is not None and v not in na_tokens]
        if vals and all(canon_dt(v) for v in vals):
            schema[k] = 'datetime'
        elif vals and all(canon_number(v) is not None for v in vals):
            schema[k] = 'number'
        else:
            schema[k] = 'text'
    return schema


def canon_cell(v, typ, na_tokens):
    """Returns a cell as a (kind, value) pair, or None for a missing value."""
    if v is None or v in na_tokens:
        return None

    # A value that does not fit the column type is compared as text.
    if typ == 'number':
        c = canon_number(v)
        return ('n', c) if c is not None else ('t', canon_text(v))
    if typ == 'datetime':
        c = canon_dt(v)
        return ('d', c) if c is not None else ('t', canon_text(v))
    return ('t', canon_text(v))


def fingerprint(rows, schema, id_col, na_tokens=('', 'NA')):
    """Returns {id: {column: canonical value}}. Missing values are left out."""
    out = {}
    for r in rows:
        cid = canon_text(r[id_col]).strip()
        if cid in out:
            raise SystemExit(f'doppelte ID {cid!r}')
        # The inner loop over a one-item list computes each canonical value once.
        out[cid] = {
            k: c
            for k, v in r.items()
            if k != id_col
            for c in [canon_cell(v, schema.get(k, 'text'), na_tokens)]
            if c is not None
        }
    return out


def case_digest(case):
    """Returns the SHA-256 hex digest of one case, independent of column order."""
    return hashlib.sha256(
        json.dumps(sorted(case.items()), ensure_ascii=False, separators=(',', ':'))
        .encode('utf-8')
    ).hexdigest()


def dataset_digest(fp):
    """Returns the SHA-256 hex digest of all cases, in ID order."""
    h = hashlib.sha256()
    for cid in sorted(fp):
        h.update(f'{cid}\t{case_digest(fp[cid])}\n'.encode())
    return h.hexdigest()


def compare(path_a, path_b, id_col, schema=None, open_col=None, na_tokens=('', 'NA')):
    """Compares fetch A with fetch B and returns counts, differences and a verdict."""
    ra, rb = read_table(path_a), read_table(path_b)
    if schema is None:  # The schema is set from the FIRST fetch and then frozen
        schema = infer_schema(ra, na_tokens)
    fa, fb = (
        fingerprint(ra, schema, id_col, na_tokens),
        fingerprint(rb, schema, id_col, na_tokens),
    )

    # Cases only in B are new. Cases only in A are gone.
    new = sorted(set(fb) - set(fa))
    gone = sorted(set(fa) - set(fb))

    # Cases in both fetches whose content differs are either continued or changed.
    changed, continued = {}, {}
    for cid in set(fa) & set(fb):
        if case_digest(fa[cid]) != case_digest(fb[cid]):
            cols = sorted(
                k for k in set(fa[cid]) | set(fb[cid])
                if fa[cid].get(k) != fb[cid].get(k)
            )
            # The case was not yet completed at the first fetch (no completion time)
            # and only gained values
            if (open_col and open_col not in fa[cid]
                    and all(k not in fa[cid] for k in cols)):
                continued[cid] = cols
            else:
                changed[cid] = cols

    res = dict(
        a_faelle=len(fa),
        b_faelle=len(fb),
        unveraendert=len(set(fa) & set(fb)) - len(changed) - len(continued),
        neu=len(new),
        fortgesetzt=continued,
        geaendert=changed,
        verschwunden=gone,
        digest_a=dataset_digest(fa)[:16],
        # Digest of B over only the cases that A already had.
        digest_b_alt=dataset_digest({k: v for k, v in fb.items() if k in fa})[:16],
    )

    # Any changed or vanished old case is a deviation. New and continued
    # cases are expected between two fetches.
    res['urteil'] = (
        ('GLEICH' if not new and not continued else 'GLEICH BIS AUF NEUE/FORTGESETZTE FAELLE')
        if not changed and not gone
        else 'ABWEICHUNG IN ALTEN FAELLEN'
    )
    return res


if __name__ == '__main__':
    import argparse

    p = argparse.ArgumentParser()
    p.add_argument('a')
    p.add_argument('b')
    p.add_argument('--id', default='id')
    p.add_argument(
        '--offen',
        default=None,
        help='Spalte, die erst bei Abschluss gefuellt ist (z. B. submitdate)',
    )
    a = p.parse_args()

    # Short SHA-256 of the raw file bytes.
    sha = lambda f: hashlib.sha256(open(f, 'rb').read()).hexdigest()[:16]
    r = compare(a.a, a.b, a.id, open_col=a.offen)

    # Report: file hashes, case counts, digests, up to 5 examples each, verdict.
    print(f'Datei-SHA256   A={sha(a.a)}  B={sha(a.b)}  '
          f'-> {"gleich" if sha(a.a) == sha(a.b) else "verschieden"}')
    print(f'Faelle         A={r["a_faelle"]}  B={r["b_faelle"]}  '
          f'unveraendert={r["unveraendert"]}  neu={r["neu"]}  '
          f'fortgesetzt={len(r["fortgesetzt"])}  geaendert={len(r["geaendert"])}  '
          f'verschwunden={len(r["verschwunden"])}')
    print(f'Fall-Digest    A={r["digest_a"]}  B(nur alte Faelle)={r["digest_b_alt"]}')
    for cid, cols in sorted(r['geaendert'].items())[:5]:
        print(f'  geaendert    id={cid}: {", ".join(cols)}')
    for cid in r['verschwunden'][:5]:
        print(f'  verschwunden id={cid}')
    print('URTEIL         ' + r['urteil'])
