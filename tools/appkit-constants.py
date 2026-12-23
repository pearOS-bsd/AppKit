#!/usr/bin/env python3
"""List the data constants (string and floating point) that the public headers of AppKit declare.
usage: appkit-constants.py SDK_PATH > names.tsv      (lines: NAME<TAB>string|double)
Only names and types are read from the headers that the Xcode on the runner provides; nothing of them is copied."""
import os, re, sys
sdk = sys.argv[1]
fw = lambda n: os.path.join(sdk, "System/Library/Frameworks", n + ".framework/Headers")
def headers(n):
    d = fw(n)
    return [os.path.join(d, f) for f in sorted(os.listdir(d)) if f.endswith(".h")] if os.path.isdir(d) else []
def text(p):
    s = open(p, errors="replace").read()
    s = re.sub(r"/\*.*?\*/", " ", s, flags=re.S)
    return re.sub(r"//[^\n]*", " ", s)
strtypes = {"NSString"}
dbltypes = {"CGFloat", "double", "float"}
for n in ("Foundation", "AppKit", "CoreFoundation"):
    for p in headers(n):
        for m in re.finditer(r"typedef\s+NSString\s*\*\s*(?:_Nonnull\s+|_Nullable\s+)?(?:const\s+)?(\w+)", text(p)):
            strtypes.add(m.group(1))
for n in ("Foundation", "AppKit", "CoreGraphics"):
    for p in headers(n):
        for m in re.finditer(r"typedef\s+(?:CGFloat|double|float)\s+(\w+)", text(p)):
            dbltypes.add(m.group(1))
out = {}
for p in headers("AppKit"):
    t = text(p)
    for m in re.finditer(r"\b(?:APPKIT_EXTERN|extern)\b([^;{}]*);", t):
        st = m.group(1)
        if "(" in st:
            st = re.sub(r"\b[A-Z_a-z0-9]+\([^)]*\)", " ", st)      # availability macros with arguments
            if "(" in st:
                continue
        st = re.sub(r"\b(?:NS_|API_|APPKIT_|__)[A-Za-z0-9_]*\b", " ", st)
        toks = re.findall(r"[A-Za-z_][A-Za-z0-9_]*|\*", st)
        if not toks:
            continue
        name = toks[-1]
        if name == "*" or not re.match(r"(NS|IB)", name):
            continue
        head = toks[:-1]
        if any(x in strtypes for x in head) and "*" in head or ("NSString" in head and "*" in head) or any(x in strtypes for x in head):
            out[name] = "string"
        elif any(x in dbltypes for x in head) and "*" not in head:
            out[name] = "double"
for k in sorted(out):
    print(f"{k}\t{out[k]}")
