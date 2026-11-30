# Independent check: sees only pub/ (2 of 5 files), knows neither the names
# nor the hashes of the others.
import json, hashlib, sys, os
from cryptography.hazmat.primitives.serialization import load_pem_public_key

d = sys.argv[1]
raw = open(f"{d}/beleg.json", "rb").read()
b = json.loads(raw)

# The signature must cover the exact bytes of beleg.json.
try:
    load_pem_public_key(open(f"{d}/pub.pem", "rb").read()).verify(
        open(f"{d}/beleg.sig", "rb").read(), raw
    )
    print("Signatur: ok")
except Exception as e:
    print("Signatur: FALSCH")
    sys.exit(1)

h = lambda x: hashlib.sha256(x).hexdigest()

# The root is the hash of all leaf hashes joined in order.
print("Wurzel aus Blaettern:",
      "ok" if h("".join(b["blaetter"]).encode()) == b["wurzel"] else "FALSCH")

# Each disclosed file must match its recorded hash, and its leaf
# (salt|path|file hash) must be one of the signed leaves.
for o in b["offen"]:
    fh = h(open(os.path.join(d, os.path.basename(o["pfad"])), "rb").read())
    print(o["pfad"], "Datei=Beleg:", fh == o["sha256"],
          "| im Stand enthalten:", h(f'{o["salz"]}|{o["pfad"]}|{fh}'.encode()) in b["blaetter"])

# Files that were not disclosed show up only as a number of leaves.
print("nicht offengelegt:", len(b["blaetter"]) - len(b["offen"]), "Dateien (nur Anzahl sichtbar)")
