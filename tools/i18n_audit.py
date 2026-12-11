"""Fly & Forge : audit de traduction (SPEC_V8).

Usage : python -I tools/i18n_audit.py [dossier FlyAndForge] [--all]

Signale :
  1. les textes accentués (ou guillemets « ») en dur dans le code, hors L["..."], sans entrée anglaise ;
  2. les clés L["..."] littérales sans entrée anglaise ;
  3. dans Data.lua, les champs affichés (name, desc, noun, suffix, label, hint, where, tierNames,
     suffixes) sans entrée anglaise, accentués ou non (Data est traduit en place par D.Localize) ;
  4. les clés anglaises dont la traduction n'a pas les mêmes %s/%d que la clé.
Les lignes marquées `-- i18n: ignore` (debug assumé) sont ignorées.
Code de sortie 1 s'il reste un problème.
"""
import glob
import os
import re
import sys

ACC = re.compile(r"[éèêëàâäùûüçôöîïœæÉÈÊÀÂÇÔÎŒ«»]")
STR = re.compile(r'(L\s*\[\s*)?"((?:[^"\\]|\\.)*)"')
FMT = re.compile(r"%[-+#0]*\d*(?:\.\d+)?[sdifgxXq%]")
DATA_FIELDS = re.compile(r'\b(name|desc|noun|suffix|label|hint|where)\s*=\s*"((?:[^"\\]|\\.)*)"')
DATA_LISTS = re.compile(r'\b(tierNames|suffixes)\s*=\s*\{([^}]*)\}', re.S)


def strip_comment(line):
    out, q, i = [], False, 0
    while i < len(line):
        c = line[i]
        if c == "\\" and q:
            out.append(line[i:i + 2]); i += 2; continue
        if c == '"':
            q = not q
        if not q and line.startswith("--", i):
            break
        out.append(c); i += 1
    return "".join(out)


def main():
    try:
        sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    except Exception:
        pass
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    show_all = "--all" in sys.argv
    d = args[0] if args else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    d = os.path.abspath(d)
    files = [f for f in glob.glob(os.path.join(d, "**", "*.lua"), recursive=True)
             if os.sep + "tests" + os.sep not in f and os.sep + "tools" + os.sep not in f]
    loc = [f for f in files if os.sep + "Locales" + os.sep in f]
    code = [f for f in files if f not in loc and os.path.basename(f) != "Locale.lua"]

    en = {}
    for f in loc:
        txt = open(f, encoding="utf-8").read()
        for m in re.finditer(r'\[\s*"((?:[^"\\]|\\.)*)"\s*\]\s*=\s*"((?:[^"\\]|\\.)*)"', txt):
            en[m.group(1)] = m.group(2)

    raw, missing, data_missing = [], {}, []
    for f in code:
        rel = os.path.relpath(f, d)
        lines = open(f, encoding="utf-8").read().split("\n")
        in_block = False
        for n, line in enumerate(lines, 1):
            s = line.strip()
            if in_block:
                if "]]" in s:
                    in_block = False
                continue
            if s.startswith("--[["):
                in_block = "]]" not in s
                continue
            if "i18n: ignore" in line:
                continue
            body = strip_comment(line)
            for m in STR.finditer(body):
                t = m.group(2)
                if m.group(1):
                    if t not in en:
                        missing.setdefault(t, f"{rel}:{n}")
                elif ACC.search(t) and t not in en:
                    raw.append(f"{rel}:{n}: {t[:80]}")
        if os.path.basename(f) == "Data.lua":
            txt = "\n".join(strip_comment(l) for l in lines if "i18n: ignore" not in l)
            for m in DATA_FIELDS.finditer(txt):
                t = m.group(2)
                if t and t not in en and re.search(r"[A-Za-zÀ-ÿ]", t):
                    data_missing.append(f"Data.lua {m.group(1)}: {t[:80]}")
            for m in DATA_LISTS.finditer(txt):
                for t in re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(2)):
                    if t not in en:
                        data_missing.append(f"Data.lua {m.group(1)}: {t[:80]}")
    data_missing = sorted(set(data_missing))

    badfmt = [(k, v) for k, v in en.items()
              if sorted(FMT.findall(k)) != sorted(FMT.findall(v))]

    print(f"Fly & Forge i18n : {len(en)} traductions EN")
    print(f"  textes FR en dur hors L[] sans EN : {len(raw)}")
    print(f"  clés L[] sans EN                  : {len(missing)}")
    print(f"  champs Data affichés sans EN      : {len(data_missing)}")
    print(f"  %s/%d différents clé/traduction   : {len(badfmt)}")
    lim = None if show_all else 30
    for r in raw[:lim]:
        print("  en dur  :", r)
    for k, w in list(sorted(missing.items()))[:lim]:
        print("  sans EN :", w, k[:80])
    for r in data_missing[:lim]:
        print("  data    :", r)
    for k, v in badfmt[:lim]:
        print("  format  :", k[:60], "=>", v[:60])
    total = len(raw) + len(missing) + len(data_missing) + len(badfmt)
    print("OK" if total == 0 else f"{total} problème(s)")
    sys.exit(1 if total else 0)


if __name__ == "__main__":
    main()
