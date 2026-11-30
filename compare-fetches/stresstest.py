"""Stress test for fallgleich with 300 random second fetches per scenario.

(a) Only the form changed, plus new cases.
(b) Also ONE real change in an old case.
"""
import random, sys, os, collections
from decimal import Decimal
import make_exports as M, fallgleich as F

out = sys.argv[1]
os.makedirs(out, exist_ok=True)

# First fetch: 300 cases as LimeSurvey CSV.
base = M.make_cases(300)
M.w_limesurvey(base, f'{out}/a.csv')

# conf counts (real change, alarm) pairs; arten counts missed changes per kind.
r = random.Random(7)
conf = collections.Counter()
arten = collections.Counter()


def mutate(rows, r):
    """Makes one random real change to an old completed case and returns its kind."""
    fertig = [x for x in rows[:300] if x['submitdate']]
    x = r.choice(fertig)
    art = r.choice(['zahl_kleinst', 'likert', 'text_leerzeichen', 'plz_null',
                    'loeschen', 'zeit_1s', 'wert_entfernt', 'ids_getauscht'])
    if art == 'zahl_kleinst':
        # Tiny change to a decimal value.
        x['hf_mittel'] = f"{Decimal(x['hf_mittel']) + Decimal('0.0001'):.10f}"
    elif art == 'likert':
        # Next Likert value, 5 wraps to 1. An empty answer becomes 1.
        x['Q01'] = str(int(x['Q01'] or 0) % 5 + 1)
    elif art == 'text_leerzeichen':
        # Trailing space in the free text.
        x['freitext'] = x['freitext'] + ' '
    elif art == 'plz_null':
        # Drop a leading zero of the postal code, or turn the first digit into
        # a zero. The last branch is never reached.
        x['plz'] = (
            x['plz'][1:] if x['plz'][0] == '0'
            else ('0' + x['plz'][1:] if x['plz'][0] != '0' else x['plz'])
        )
    elif art == 'loeschen':
        # Delete the case.
        rows.remove(x)
    elif art == 'zeit_1s':
        # Change the start time by one second in its last digit (9 wraps to 0).
        x['startdate'] = x['startdate'][:-1] + str((int(x['startdate'][-1]) + 1) % 10)
    elif art == 'wert_entfernt':
        # Clear one answered item, or the age if no item is answered.
        k = r.choice([k for k in x if k.startswith('Q') and x[k]] or ['alter'])
        x[k] = ''
    elif art == 'ids_getauscht':
        # Swap the IDs of two completed cases.
        y = r.choice([f for f in fertig if f is not x])
        x['id'], y['id'] = y['id'], x['id']
    return art


# Runs 0 to 299 change only the form. Runs 300 to 599 also make one real change.
for i in range(600):
    echt = i >= 300
    # The old cases plus 0 to 40 new ones.
    rows = [dict(x) for x in base] + M.make_cases(r.randint(0, 40), start=301)
    art = mutate(rows, r) if echt else None

    # Write the second fetch in a random form and compare it with the first.
    form = r.choice(['json', 'cp1252', 'utf-16', 'utf-8'])
    p = f'{out}/b.dat'
    M.w_json(rows, p, r) if form == 'json' else M.w_dekomma(rows, p, r, enc=form)
    res = F.compare(f'{out}/a.csv', p, 'id', open_col='submitdate')

    alarm = res['urteil'] == 'ABWEICHUNG IN ALTEN FAELLEN'
    conf[(echt, alarm)] += 1
    if echt and not alarm:
        arten[art] += 1

print('nur Form geaendert (n=300):  als gleich erkannt', conf[(False, False)],
      ' Fehlalarm', conf[(False, True)])
print('echte Aenderung    (n=300):  erkannt', conf[(True, True)],
      ' uebersehen', conf[(True, False)], dict(arten))
