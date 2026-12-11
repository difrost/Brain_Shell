#!/usr/bin/env python3
"""Check that every relative QML import directory exists and that every
locally defined component type used in a file is reachable from its
imports (same directory, imported directory or qmldir, or a qualified
import). Usage: check_imports.py <repo>
"""
import os, re, sys
root = sys.argv[1]; src = os.path.join(root, "src")
files = []
for d, _, fs in os.walk(src):
    for f in fs:
        if f.endswith(".qml"): files.append(os.path.join(d, f))
files.append(os.path.join(root, "shell.qml"))
local = {}
for f in files: local.setdefault(os.path.basename(f)[:-4], []).append(f)
def dir_types(d):
    t = set()
    if not os.path.isdir(d): return None
    for f in os.listdir(d):
        if f.endswith(".qml"): t.add(f[:-4])
    q = os.path.join(d, "qmldir")
    if os.path.exists(q):
        for line in open(q):
            p = line.split()
            if len(p) >= 2 and p[0] == "singleton": t.add(p[1])
            elif len(p) >= 2 and p[0][0].isupper(): t.add(p[0])
    return t
errs = 0
imp_re = re.compile(r'^\s*import\s+["\']([^"\']+)["\'](?:\s+as\s+(\w+))?', re.M)
use_re = re.compile(r'(?<![\w.])([A-Z]\w*)\s*\{')
qual_re = re.compile(r'\b(\w+)\.([A-Z]\w*)\s*\{')
for f in files:
    s = open(f).read()
    fd = os.path.dirname(f)
    avail = set(dir_types(fd) or [])
    quals = {}
    for m in imp_re.finditer(s):
        d = os.path.normpath(os.path.join(fd, m.group(1)))
        t = dir_types(d)
        if t is None:
            print(f"ERROR {os.path.relpath(f, root)}: import dir not found: {m.group(1)}"); errs += 1; continue
        if m.group(2): quals[m.group(2)] = t
        else: avail |= t
    body = re.sub(r'//.*', '', s)
    body = re.sub(r'/\*.*?\*/', '', body, flags=re.S)
    body = re.sub(r'"(?:\\.|[^"\\])*"', '""', body)
    for m in qual_re.finditer(body):
        q, n = m.group(1), m.group(2)
        if q in quals and n not in quals[q]:
            print(f"ERROR {os.path.relpath(f, root)}: {q}.{n} not in that import"); errs += 1
    for m in use_re.finditer(body):
        n = m.group(1)
        start = m.start(1)
        if start > 0 and body[start-1] == '.': continue
        if n in local and n not in avail and n != os.path.basename(f)[:-4]:
            # component keyword: "component X: Base {" defines locally
            if re.search(r'component\s+' + n + r'\b', body): continue
            print(f"ERROR {os.path.relpath(f, root)}: type {n} not reachable (defined in {', '.join(os.path.relpath(x, root) for x in local[n])})"); errs += 1
print(f"{len(files)} files, {errs} import/type errors")
sys.exit(1 if errs else 0)
