#!/usr/bin/env python3
"""pixeldiff.py APPLE.txt OURS.txt: compares the SCENE dumps of window_probe (one 8-hex-digit pixel per column).
Prints per scene: pixels differing, the largest channel difference and the first differing pixel; exit 1 if any pixel differs."""
import sys
def load(p):
    s, cur = {}, None
    for l in open(p):
        l = l.rstrip("\n")
        if l.startswith("SCENE "): cur = l.split()[1]; s[cur] = []
        elif l.startswith("EXCEPTION") or l.startswith("MISSING"): s.setdefault("!" + l.split()[1], []).append(l)
        elif l.startswith(("DISP ", "PATH ")): pass
        elif cur is not None and l: s[cur].append([int(l[i:i+8], 16) for i in range(0, len(l), 8)])
    return s
a, b = load(sys.argv[1]), load(sys.argv[2])
pa = [l for l in open(sys.argv[1]) if l.startswith("PATH ")]; pb = [l for l in open(sys.argv[2]) if l.startswith("PATH ")]
pdiff = [(x, y) for x, y in zip(pa, pb) if x != y] + ([("lines apple %d" % len(pa), "ours %d" % len(pb))] if len(pa) != len(pb) else [])
da = [l for l in open(sys.argv[1]) if l.startswith("DISP ") or l.startswith("EXCEPTION")]; db = [l for l in open(sys.argv[2]) if l.startswith("DISP ") or l.startswith("EXCEPTION")]
ddiff = [(x, y) for x, y in zip(da, db) if x != y] + ([("lines apple %d" % len(da), "ours %d" % len(db))] if len(da) != len(db) else [])
pdiff += ddiff
print("path lines identical: %d of %d" % (len(pa) - (len(pdiff) - len(ddiff)), len(pa)))
if da or db: print("display lines identical: %d of %d" % (len(da) - len(ddiff), len(da)))
for x, y in pdiff[:60]: print("  apple", x.strip()); print("  ours ", y.strip())
bad = 0; total = 0; same = 0
for k in sorted(a):
    if k.startswith("!"): print(k, "apple:", a[k]); continue
    total += 1
    if k not in b: print(k, "missing in ours"); bad += 1; continue
    n = 0; mx = 0; first = None
    for y, (ra, rb) in enumerate(zip(a[k], b[k])):
        for x, (pa, pb) in enumerate(zip(ra, rb)):
            if pa != pb:
                n += 1; d = max(abs(((pa >> s) & 255) - ((pb >> s) & 255)) for s in (0, 8, 16, 24)); mx = max(mx, d)
                if first is None: first = (x, y, "%08x" % pa, "%08x" % pb)
    npx = sum(len(r) for r in a[k])
    print("%-16s %5d of %d pixels differ, max channel delta %3d %s" % (k, n, npx, mx, ("first at %s apple %s ours %s" % (first[:2], first[2], first[3])) if first else ""))
    if n == 0: same += 1
    else: bad += 1
for k in sorted(b):
    if k.startswith("!"): print(k, "ours:", b[k])
print("scenes identical: %d of %d" % (same, total))
sys.exit(1 if bad or pdiff else 0)
