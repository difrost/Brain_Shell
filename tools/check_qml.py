#!/usr/bin/env python3
"""Static checks for the QML tree that need no Qt/Quickshell installation.

Catches what qmllint can miss and what can be checked on machines without
Qt: unbalanced brackets, singletons used but not registered/importable,
and ids referenced across files (dynamic scoping).

Usage: check_qml.py <repo> [--deleted Name1,Name2,...]
Exit code 1 if any ERROR is reported; WARNs are informational.
"""
import os
import re
import sys

repo = os.path.abspath(sys.argv[1])
deleted = []
if "--deleted" in sys.argv:
    deleted = [x for x in sys.argv[sys.argv.index("--deleted") + 1].split(",") if x]

src = os.path.join(repo, "src")
errors, warns = [], []


def rel(p):
    return os.path.relpath(p, repo)


# ── Tokenizer: strip comments/strings/regex, keep structure ─────────────────
REGEX_PREV = set("(,=:[!&|?{};+-*%<>~^")
KEYWORDS_BEFORE_REGEX = {"return", "typeof", "case", "in", "of", "delete", "void", "throw"}


def strip_code(text):
    """Return text with strings/comments/regex bodies replaced by spaces.
    Template literal ${...} expressions are kept as code."""
    out = []
    i, n = 0, len(text)
    last_sig = ""      # last significant char emitted
    last_word = ""
    tmpl_stack = []    # brace depth markers for template literals
    brace_depth = 0
    while i < n:
        c = text[i]
        nx = text[i + 1] if i + 1 < n else ""
        if c == "/" and nx == "/":
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i)); i = j; continue
        if c == "/" and nx == "*":
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j])); i = j; continue
        if c in "\"'":
            j = i + 1
            while j < n and text[j] != c:
                if text[j] == "\\": j += 1
                elif text[j] == "\n": break
                j += 1
            if j >= n or text[j] != c:
                errors.append(("unterminated string", i))
            out.append(c + " " * (j - i - 1) + c); i = j + 1; last_sig = c; continue
        if c == "`" or (c == "}" and tmpl_stack and tmpl_stack[-1] == brace_depth):
            if c == "}":
                tmpl_stack.pop()
            j = i + 1
            while j < n:
                if text[j] == "\\": j += 2; continue
                if text[j] == "`": break
                if text[j] == "$" and j + 1 < n and text[j + 1] == "{":
                    break
                j += 1
            if j < n and text[j] == "$":
                tmpl_stack.append(brace_depth)
                out.append(" " * (j - i)); out.append("  "); i = j + 2; continue
            out.append(" " * (j - i + 1)); i = j + 1; last_sig = "`"; continue
        if c == "/" and (last_sig in REGEX_PREV or last_sig == "" or last_word in KEYWORDS_BEFORE_REGEX):
            j = i + 1; in_class = False
            while j < n and text[j] != "\n":
                if text[j] == "\\": j += 2; continue
                if text[j] == "[": in_class = True
                elif text[j] == "]": in_class = False
                elif text[j] == "/" and not in_class: break
                j += 1
            if j < n and text[j] == "/":
                j += 1
                while j < n and text[j].isalpha(): j += 1
                out.append(" " * (j - i)); i = j; last_sig = "r"; continue
        if c == "{": brace_depth += 1
        elif c == "}": brace_depth -= 1
        out.append(c)
        if not c.isspace():
            last_sig = c
            if c.isalnum() or c == "_":
                m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", text[i:])
                if m:
                    last_word = m.group(0)
                    out.append(text[i + 1:i + len(last_word)])
                    i += len(last_word); last_sig = "w"; continue
            else:
                last_word = ""
        i += 1
    return "".join(out)


def balance(path, code):
    pairs = {")": "(", "]": "[", "}": "{"}
    stack = []
    for ln, line in enumerate(code.split("\n"), 1):
        for ch in line:
            if ch in "([{":
                stack.append((ch, ln))
            elif ch in ")]}":
                if not stack or stack[-1][0] != pairs[ch]:
                    errors.append(f"{rel(path)}:{ln}: unbalanced '{ch}'")
                    return
                stack.pop()
    if stack:
        errors.append(f"{rel(path)}:{stack[-1][1]}: unclosed '{stack[-1][0]}'")


# ── Collect files ────────────────────────────────────────────────────────────
qml_files = []
for root, dirs, files in os.walk(src):
    for f in files:
        if f.endswith(".qml"):
            qml_files.append(os.path.join(root, f))
shell_qml = os.path.join(repo, "shell.qml")
if os.path.exists(shell_qml):
    qml_files.append(shell_qml)

texts = {p: open(p, encoding="utf-8").read() for p in qml_files}
codes = {}
for p, t in texts.items():
    before = len(errors)
    codes[p] = strip_code(t)
    for k in range(before, len(errors)):
        if isinstance(errors[k], tuple):
            off = errors[k][1]
            errors[k] = f"{rel(p)}:{t.count(chr(10), 0, off) + 1}: unterminated string"
    balance(p, codes[p])

# ── qmldir checks ────────────────────────────────────────────────────────────
qmldirs = {}  # dir -> {name: (file, singleton)}
for root, dirs, files in os.walk(src):
    if "qmldir" in files:
        entries = {}
        for ln, line in enumerate(open(os.path.join(root, "qmldir")), 1):
            parts = line.split()
            if not parts or parts[0].startswith("#") or parts[0] in ("module", "import", "depends", "plugin", "internal"):
                continue
            single = parts[0] == "singleton"
            if single:
                parts = parts[1:]
            if len(parts) < 2:
                continue
            name, fname = parts[0], parts[-1]
            fpath = os.path.normpath(os.path.join(root, fname))
            entries[name] = (fpath, single)
            if not os.path.exists(fpath):
                errors.append(f"{rel(os.path.join(root, 'qmldir'))}:{ln}: missing file {fname}")
            elif single and "pragma Singleton" not in open(fpath, encoding="utf-8").read():
                errors.append(f"{rel(os.path.join(root, 'qmldir'))}:{ln}: {name} registered singleton but file lacks pragma Singleton")
        qmldirs[os.path.normpath(root)] = entries

singleton_files = {p for p, t in texts.items() if re.search(r"^\s*pragma Singleton", t, re.M)}
registered = {e[0] for d in qmldirs.values() for e in d.values() if e[1]}
for p in singleton_files:
    if os.path.normpath(p) not in registered:
        warns.append(f"{rel(p)}: pragma Singleton but not registered as singleton in any qmldir")
singleton_names = {os.path.basename(p)[:-4] for p in singleton_files}


def imported_dirs(path, text):
    dirs = [os.path.dirname(path)]
    for m in re.finditer(r'^\s*import\s+"([^"]+)"', text, re.M):
        dirs.append(os.path.normpath(os.path.join(os.path.dirname(path), m.group(1))))
    return dirs


# ── Singleton resolution ─────────────────────────────────────────────────────
for p, code in codes.items():
    dirs = imported_dirs(p, texts[p])
    used = set(re.findall(r"(?<![\w.])([A-Z][A-Za-z0-9_]*)\s*\.", code))
    for name in used & singleton_names:
        ok = False
        for d in dirs:
            ent = qmldirs.get(d)
            if ent is not None:
                if name in ent and ent[name][1]:
                    ok = True
            elif os.path.exists(os.path.join(d, name + ".qml")):
                ok = True  # implicit dir import without qmldir (Quickshell generates one)
        if not ok:
            errors.append(f"{rel(p)}: singleton '{name}' used but not resolvable from imports")

# ── Cross-file id usage (dynamic scoping) ────────────────────────────────────
ids_by_file = {p: set(re.findall(r"\bid\s*:\s*([A-Za-z_][A-Za-z0-9_]*)", c)) for p, c in codes.items()}
all_ids = {}
for p, s in ids_by_file.items():
    for i in s:
        all_ids.setdefault(i, set()).add(p)
COMMON = {"root", "parent", "modelData", "model", "index", "event", "mouse", "wheel", "item", "delegate",
          "content", "background", "text", "icon", "label", "image", "list", "view", "row", "col", "header",
          "footer", "timer", "proc", "area", "rect", "card", "title", "column", "tabs", "page", "container"}
for p, code in codes.items():
    local = ids_by_file[p]
    props = set(re.findall(r"property\s+[\w<>.]+\s+([A-Za-z_]\w*)", code))
    funcs_params = set()
    for m in re.finditer(r"function\s*\w*\s*\(([^)]*)\)", code):
        funcs_params |= {x.strip().split(":")[0].split("=")[0].strip() for x in m.group(1).split(",") if x.strip()}
    vars_ = set(re.findall(r"\b(?:var|let|const)\s+([A-Za-z_]\w*)", code))
    for m in re.finditer(r"(?<![\w.])([a-z_][A-Za-z0-9_]*)\s*\.\s*[A-Za-z_]", code):
        name = m.group(1)
        if name in local or name in COMMON or name in props or name in funcs_params or name in vars_:
            continue
        if name in all_ids:
            ln = code.count("\n", 0, m.start()) + 1
            warns.append(f"{rel(p)}:{ln}: '{name}' is an id declared only in other files ({', '.join(sorted(rel(x) for x in all_ids[name]))[:120]})")

# ── Deleted type references ──────────────────────────────────────────────────
for p, code in codes.items():
    for name in deleted:
        for m in re.finditer(r"(?<![\w])" + re.escape(name) + r"(?![\w])", code):
            ln = code.count("\n", 0, m.start()) + 1
            errors.append(f"{rel(p)}:{ln}: reference to removed type '{name}'")

# ── Qt.resolvedUrl targets ───────────────────────────────────────────────────
for p, t in texts.items():
    for m in re.finditer(r'Qt\.resolvedUrl\(\s*"([^"]+)"\s*\)', t):
        target = os.path.normpath(os.path.join(os.path.dirname(p), m.group(1)))
        if not os.path.exists(target):
            errors.append(f"{rel(p)}: Qt.resolvedUrl target missing: {m.group(1)}")

# ── Report ───────────────────────────────────────────────────────────────────
for w in sorted(set(warns)):
    print("WARN ", w)
for e in sorted(set(errors)):
    print("ERROR", e)
print(f"\n{len(qml_files)} QML files, {len(set(errors))} errors, {len(set(warns))} warnings")
sys.exit(1 if errors else 0)
