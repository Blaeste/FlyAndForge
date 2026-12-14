#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Fly & Forge : analyse du journal de progression (FlyAndForgeLog, SPEC_V6_1 §1 et §3).

Usage :
    python tools/analyze_log.py [fichier SavedVariables] [--csv DOSSIER] [--all] [--ver 7.5]

- Par défaut : le fichier SavedVariables réel de l'utilisateur (voir DEFAULT_PATH).
- Versions (D.VERSION, champ `ver` des entrées login / snap / boss) : affichées en tête avec leurs plages ;
  zones, boss et mythiques ont une colonne « ver » et un résumé par version ; --ver X ne garde que la version X.
  Une entrée sans `ver` hérite de la dernière version vue dans la même session, sinon « ≤7.4 (inconnue) ».
- --csv DOSSIER : écrit aussi zones.csv, bosses.csv, mythics.csv, snaps.csv, prestiges.csv.
- --all : analyse tout le journal (par défaut : seulement depuis le dernier « reset »).

Python 3, bibliothèque standard uniquement. Le Lua est lu par un petit parseur (pas d'eval).
"""
import csv
import math
import os
import sys
from collections import defaultdict

DEFAULT_PATH = os.environ.get("FAF_LOG", "FlyAndForge.lua")

# Cibles d'équilibrage (en-tête de Data.lua V6 et SPEC_V6 §5). Modifiables ici.
TARGETS = {
    "zone_at_1h": 23,          # zone atteinte après 1 h de jeu (sans prestige)
    "zone_at_2h": 26,          # ... après 2 h
    "zone_tolerance": 3,       # écart toléré avant drapeau
    "late_zone_min": (4, 7),   # minutes par zone en fin de partie (zones ≥ 15)
    "boss_hits": (18, 25),     # points faibles touchés pour tuer un boss « dans la courbe »
    "boss_success": (0.70, 0.95),
    "boss_curve_zone": 19,     # les boss des zones 1-18 tombent exprès en quelques points : cibles mesurées à partir d'ici
    "spot_accuracy": (0.55, 0.90),
    "mythic_delta": (0.5, 1.5),  # montée moyenne de clé par course
    "mythic_first_fail": (8, 10),  # premier échec (clé hors délai) attendu vers +8 à +10
    "mythic_wall": (12, 15),
    "exhaust_per_hour": (4, 20),   # épuisements par heure de jeu fenêtre ouverte
    "first_prestige_zone": (20, 25),
    "first_prestige_shards": (2, 4),
    "idle_gold_seconds": 1800,     # or en poche > 30 min de production = « or qui dort »
}

MAX_GAP = 120          # au-delà, un écart entre deux entrées n'est pas compté comme du temps de jeu


# ---------------------------------------------------------------------------
# Parseur Lua minimal (constructeurs de tables, chaînes, nombres, booléens, nil)
# ---------------------------------------------------------------------------
class LuaParseError(Exception):
    pass


class LuaParser:
    def __init__(self, text):
        self.s = text
        self.i = 0
        self.n = len(text)

    def error(self, msg):
        line = self.s.count("\n", 0, self.i) + 1
        raise LuaParseError(f"{msg} (ligne {line})")

    def skip(self):
        s, n = self.s, self.n
        while self.i < n:
            c = s[self.i]
            if c in " \t\r\n":
                self.i += 1
            elif s.startswith("--", self.i):
                if s.startswith("--[[", self.i) or s.startswith("--[=", self.i):
                    end = s.find("]]", self.i)
                    self.i = n if end < 0 else end + 2
                else:
                    end = s.find("\n", self.i)
                    self.i = n if end < 0 else end + 1
            else:
                break

    def peek(self):
        self.skip()
        return self.s[self.i] if self.i < self.n else ""

    def expect(self, ch):
        if self.peek() != ch:
            self.error(f"« {ch} » attendu")
        self.i += 1

    def name(self):
        self.skip()
        j = self.i
        while j < self.n and (self.s[j].isalnum() or self.s[j] == "_"):
            j += 1
        if j == self.i:
            self.error("nom attendu")
        word, self.i = self.s[self.i:j], j
        return word

    def string(self):
        q = self.s[self.i]
        if q == "[":                       # chaîne longue [[...]] ou [==[...]==]
            j = self.i + 1
            level = 0
            while j < self.n and self.s[j] == "=":
                level += 1
                j += 1
            close = "]" + "=" * level + "]"
            end = self.s.find(close, j + 1)
            if end < 0:
                self.error("chaîne longue non fermée")
            text = self.s[j + 1:end]
            self.i = end + len(close)
            return text[1:] if text.startswith("\n") else text
        self.i += 1
        out = []
        esc = {"n": "\n", "t": "\t", "r": "\r", "\\": "\\", '"': '"', "'": "'", "a": "\a", "b": "\b",
               "f": "\f", "v": "\v", "\n": "\n"}
        while self.i < self.n:
            c = self.s[self.i]
            if c == q:
                self.i += 1
                return "".join(out)
            if c == "\\":
                self.i += 1
                d = self.s[self.i] if self.i < self.n else ""
                if d.isdigit():            # \ddd (octet décimal)
                    j = self.i
                    while j < self.n and j < self.i + 3 and self.s[j].isdigit():
                        j += 1
                    out.append(chr(int(self.s[self.i:j])))
                    self.i = j
                    continue
                out.append(esc.get(d, d))
                self.i += 1
                continue
            out.append(c)
            self.i += 1
        self.error("chaîne non fermée")

    def number(self):
        s = self.s
        j = self.i
        if s[j] == "-":
            j += 1
        if s.startswith(("0x", "0X"), j):
            j += 2
            while j < self.n and s[j] in "0123456789abcdefABCDEF":
                j += 1
            txt = s[self.i:j]
            self.i = j
            return int(txt, 16)
        while j < self.n and (s[j].isdigit() or s[j] in ".eE" or (s[j] in "+-" and s[j - 1] in "eE")):
            j += 1
        txt = s[self.i:j]
        self.i = j
        if txt in ("-", ""):
            self.error("nombre invalide")
        low = txt.lower()
        if low.endswith(("inf",)):
            return math.inf
        v = float(txt)
        return int(v) if v.is_integer() and "." not in txt and "e" not in low else v

    def value(self):
        c = self.peek()
        if c == "{":
            return self.table()
        if c in "\"'":
            return self.string()
        if c == "[" and self.s[self.i + 1:self.i + 2] in ("[", "="):
            return self.string()
        if c == "-" or c.isdigit() or (c == "." and self.s[self.i + 1:self.i + 2].isdigit()):
            # 1/0, -1/0 et 0/0 écrits parfois par le client pour inf/nan
            j = self.i
            v = self.number()
            if self.s.startswith("/0", self.i):
                self.i += 2
                return math.nan if v == 0 else (math.inf if v > 0 else -math.inf)
            return v
        word = self.name()
        if word == "true":
            return True
        if word == "false":
            return False
        if word == "nil":
            return None
        self.error(f"valeur inattendue : {word}")

    def table(self):
        self.expect("{")
        arr, hsh = [], {}
        while True:
            c = self.peek()
            if c == "}":
                self.i += 1
                break
            if c == "[" and self.s[self.i + 1:self.i + 2] not in ("[", "="):
                self.i += 1
                key = self.value()
                self.expect("]")
                self.expect("=")
                hsh[key] = self.value()
            else:
                save = self.i
                if c.isalpha() or c == "_":
                    word = self.name()
                    if self.peek() == "=" and self.s[self.i + 1:self.i + 2] != "=":
                        self.i += 1
                        hsh[word] = self.value()
                    else:
                        self.i = save
                        arr.append(self.value())
                else:
                    arr.append(self.value())
            c = self.peek()
            if c in ",;":
                self.i += 1
            elif c != "}":
                self.error("« , » ou « } » attendu")
        # une table purement séquentielle (ou [1]=…, [2]=… contigus) devient une liste
        if not hsh:
            return arr
        if not arr and all(isinstance(k, int) for k in hsh):
            keys = sorted(hsh)
            if keys and keys[0] == 1 and keys[-1] == len(keys):
                return [hsh[k] for k in keys]
        for idx, v in enumerate(arr, 1):
            hsh[idx] = v
        return hsh


def read_saved_variable(path, varname):
    """Renvoie la valeur Lua de `varname = ...` au premier niveau du fichier, ou None."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        text = fh.read()
    p = LuaParser(text)
    while True:
        p.skip()
        if p.i >= p.n:
            return None
        start = p.i
        try:
            word = p.name()
        except LuaParseError:
            p.i = start + 1
            continue
        if p.peek() == "=":
            p.i += 1
            val = p.value()
            if word == varname:
                return val


# ---------------------------------------------------------------------------
# Outils
# ---------------------------------------------------------------------------
def fmt_num(v):
    if v is None:
        return "-"
    try:
        v = float(v)
    except (TypeError, ValueError):
        return str(v)
    a = abs(v)
    for div, suf in ((1e15, " Bd"), (1e12, " B"), (1e9, " Md"), (1e6, " M"), (1e3, " K")):
        if a >= div:
            return f"{v / div:.2f}{suf}".replace(".", ",")
    return f"{v:.0f}" if v == int(v) else f"{v:.1f}".replace(".", ",")


def fmt_dur(sec):
    if sec is None:
        return "-"
    sec = int(round(sec))
    if sec >= 3600:
        return f"{sec // 3600} h {sec % 3600 // 60:02d}"
    if sec >= 60:
        return f"{sec // 60} min {sec % 60:02d}"
    return f"{sec} s"


def pct(a, b):
    return f"{100 * a / b:.0f} %" if b else "-"


def median(xs):
    xs = sorted(x for x in xs if x is not None)
    if not xs:
        return None
    m = len(xs) // 2
    return xs[m] if len(xs) % 2 else (xs[m - 1] + xs[m]) / 2


def mean(xs):
    xs = [x for x in xs if x is not None]
    return sum(xs) / len(xs) if xs else None


def num(v, d=0):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else d


class Flags:
    def __init__(self):
        self.items = []
        self.fresh = True   # le journal contient le début de la partie

    def add(self, section, level, msg):
        self.items.append((section, level, msg))

    def check_range(self, section, label, value, lo, hi, low_is="trop dur", high_is="trop facile", fmt=str):
        if value is None:
            self.add(section, "?", f"{label} : pas assez de données")
        elif value < lo:
            self.add(section, low_is, f"{label} = {fmt(value)} (cible {fmt(lo)} à {fmt(hi)})")
        elif value > hi:
            self.add(section, high_is, f"{label} = {fmt(value)} (cible {fmt(lo)} à {fmt(hi)})")
        else:
            self.add(section, "ok", f"{label} = {fmt(value)} (cible {fmt(lo)} à {fmt(hi)})")


# ---------------------------------------------------------------------------
# Analyse
# ---------------------------------------------------------------------------
UNKNOWN_VER = "≤7.4 (inconnue)"


def ver_key(v):
    """Tri des versions : inconnue d'abord, puis numérique (7.5 < 7.10)."""
    if v == UNKNOWN_VER:
        return (0, ())
    try:
        return (1, tuple(int(x) for x in v.split(".")))
    except ValueError:
        return (2, (v,))


def versions(entries):
    out = {}
    for e in entries:
        v = e.get("_ver", UNKNOWN_VER)
        if v not in out:
            out[v] = [e["_play"], e["_play"], 0, e.get("t"), e.get("t")]
        r = out[v]
        r[1] = e["_play"]; r[2] += 1; r[4] = e.get("t")
    return [(v, *out[v]) for v in sorted(out, key=ver_key)]


def clock(t):
    try:
        import datetime
        return datetime.datetime.fromtimestamp(float(t)).strftime("%d/%m %H:%M")
    except Exception:
        return "?"


def unplayed(b):
    """Combat de boss sans joueur : échec sans un seul point touché (fenêtre refermée, absence)."""
    return b.get("result") == "fail" and num(b.get("hit")) == 0


def played(b):
    """Vrai combat joué : ni essai, ni kill de la garnison (« auto »), ni combat sans joueur."""
    return (b.get("ev") == "boss" and not b.get("trial") and b.get("result") in ("kill", "fail")
            and not unplayed(b))


def starts_fresh(entries):
    """Le journal contient-il le début de la partie ? Faux si le tampon circulaire (6000 entrées) a effacé
    les premières, ou si le journal a été activé en cours de partie : la 1re entrée située n'est pas en
    zone 1, NG 0, sans prestige ni Ascension."""
    for e in entries:
        if e.get("ev") in ("prestige", "ascend"):
            return False
        if e.get("ev") == "snap" and num(e.get("life")) > num(e.get("total")) * 1.01 + 1:
            return False                                   # or à vie > or du cycle : prestige ou Ascension déjà faits
        if e.get("ev") in ("login", "snap"):
            return (num(e.get("zone"), 1) <= 1 and num(e.get("ng")) == 0
                    and num(e.get("prestiges")) == 0 and num(e.get("ascensions")) == 0)
        if e.get("ev") == "zone" and num(e.get("zone"), 1) > 2:
            return False
    return True


def prepare(log, use_all):
    entries = log.get("entries") if isinstance(log, dict) else None
    if isinstance(entries, dict):
        entries = [entries[k] for k in sorted(k for k in entries if isinstance(k, int))]
    entries = [e for e in (entries or []) if isinstance(e, dict)]
    entries.sort(key=lambda e: (num(e.get("t")), num(e.get("s"))))
    if not use_all:
        last_reset = max((i for i, e in enumerate(entries) if e.get("ev") == "reset"), default=None)
        if last_reset is not None:
            entries = entries[last_reset + 1:]
    # horloge de temps de jeu : écarts dans une même session, plafonnés à MAX_GAP
    clock, prev = 0.0, None
    for e in entries:
        if prev is not None and e.get("s") == prev.get("s"):
            clock += max(0.0, min(MAX_GAP, num(e.get("t")) - num(prev.get("t"))))
        e["_play"] = clock
        prev = e
    # version de l'équilibrage : héritée dans la session, remise à « inconnue » à chaque connexion sans `ver`
    ver, prev_s = UNKNOWN_VER, None
    for e in entries:
        if e.get("s") != prev_s or e.get("ev") == "login":
            ver = UNKNOWN_VER
            prev_s = e.get("s")
        v = e.get("ver")
        if v is not None and str(v).strip():
            ver = str(v).strip()
        e["_ver"] = ver
    cur = 0
    for e in entries:
        ev = e.get("ev")
        if ev in ("login", "snap") and isinstance(e.get("ng"), (int, float)):
            cur = int(e["ng"])
        if ev == "prestige":
            e["_ng"] = int(e["ng"]) if isinstance(e.get("ng"), (int, float)) else cur
            cur = int(e["ngNext"]) if isinstance(e.get("ngNext"), (int, float)) else e["_ng"] + 1
            continue
        if ev in ("ascend", "reset"):
            e["_ng"] = cur
            cur = 0
            continue
        e["_ng"] = cur
    return entries


def analyze(entries, flags):
    out = []
    w = out.append
    by_ev = defaultdict(list)
    for e in entries:
        by_ev[e.get("ev")].append(e)
    snaps = by_ev["snap"]
    play_total = entries[-1]["_play"] if entries else 0
    sessions = sorted({e.get("s") for e in entries if e.get("s") is not None})

    w("=" * 72)
    w("FLY & FORGE : rapport de progression")
    w("=" * 72)
    w(f"Entrées analysées : {len(entries)}  |  sessions : {len(sessions)}  |  temps de jeu estimé : {fmt_dur(play_total)}")
    if not entries:
        w("Aucune entrée : active le journal (/ff log on) et joue un peu.")
        return out
    if not flags.fresh:
        w(f"Journal incomplet : il commence le {clock(entries[0].get('t'))}, en cours de partie (les entrées plus anciennes ont été "
          "effacées) : les mesures de début de partie ne sont pas calculées.")
    vers = versions(entries)
    w("Versions de l'équilibrage :" + (f"  (filtre --ver {flags.ver})" if getattr(flags, "ver", None) else ""))
    for v, p0, p1, n, t0, t1 in vers:
        w(f"  {v:<16} temps de jeu {fmt_dur(p0)} -> {fmt_dur(p1)}  |  {clock(t0)} -> {clock(t1)}  |  {n} entrées")
    multi = len(vers) > 1

    # --- Zones -------------------------------------------------------------
    w("")
    w("-- ZONES " + "-" * 63)
    zones = by_ev["zone"]
    snap_by_zone = defaultdict(list)
    for sn in snaps:
        snap_by_zone[num(sn.get("zone"), 0)].append(sn)
    if zones:
        w(f"{'zone':>5} {'durée':>12} {'atteinte à':>12} {'idle':>6} {'kill auto':>9}  ver")
        for z in [e for e in entries if e.get("ev") in ("zone", "prestige", "ascend")]:
            if z.get("ev") != "zone":
                w(f"  ----- {'prestige' if z.get('ev') == 'prestige' else 'ASCENSION'} à {fmt_dur(z['_play'])} de jeu -----")
                continue
            prevz = num(z.get("zone"), 1) - 1
            sz = snap_by_zone.get(prevz, [])
            idle = pct(sum(1 for s in sz if not s.get("shown")), len(sz)) if sz else "-"
            w(f"{prevz:>5} {fmt_dur(z.get('dur')):>12} {fmt_dur(z['_play']):>12} {idle:>6} {'oui' if z.get('idle') else '':>9}  {z.get('_ver')}")
    else:
        w("Aucun changement de zone enregistré.")

    first_pres = next((e["_play"] for e in entries if e.get("ev") in ("prestige", "ascend")), None)
    def zone_at(seconds):
        # 1re partie seulement (les cibles valent « sans prestige »)
        if not flags.fresh:
            return "incomplet"
        if first_pres is not None and first_pres < seconds:
            return "prestige"
        if play_total < seconds:
            return None
        best = None
        for e in entries:
            if e["_play"] <= seconds and e.get("zone") is not None:
                best = num(e.get("zone"))
        return best
    z1, z2 = zone_at(3600), zone_at(7200)
    show = lambda z: "-" if z is None else {"prestige": "prestige avant", "incomplet": "hors du journal"}.get(z, str(z))
    w(f"1re partie : zone à 1 h de jeu : {show(z1)}   |   à 2 h : {show(z2)}")
    tol = TARGETS["zone_tolerance"]
    for label, val, tgt in (("zone à 1 h (1re partie)", z1, TARGETS["zone_at_1h"]), ("zone à 2 h (1re partie)", z2, TARGETS["zone_at_2h"])):
        if val == "incomplet":
            flags.add("zones", "?", f"{label} : début de partie absent du journal, cible non mesurable")
        elif val == "prestige":
            flags.add("zones", "?", f"{label} : prestige fait avant, cible non mesurable")
        else:
            flags.check_range("zones", label, val, tgt - tol, tgt + tol)
    late = [num(z.get("dur")) / 60 for z in zones if num(z.get("zone"), 0) - 1 >= 15 and z.get("dur")]
    lo, hi = TARGETS["late_zone_min"]
    flags.check_range("zones", "minutes par zone (zones ≥ 15, médiane)", median(late), lo, hi,
                      low_is="trop facile", high_is="trop dur", fmt=lambda v: f"{v:.1f}".replace(".", ","))

    # courbe or / GPS
    if snaps:
        w("")
        w(f"{'temps':>10} {'zone':>5} {'rec.':>5} {'or cumulé':>12} {'GPS':>12} {'or en poche':>12} {'poche/GPS':>10}")
        step = max(1, len(snaps) // 12)
        sleeping = 0
        for i, sn in enumerate(snaps):
            ratio = num(sn.get("gold")) / num(sn.get("gps"), 0) if num(sn.get("gps"), 0) > 0 else None
            if ratio is not None and ratio > TARGETS["idle_gold_seconds"]:
                sleeping += 1
            if i % step == 0 or i == len(snaps) - 1:
                w(f"{fmt_dur(sn['_play']):>10} {num(sn.get('zone')):>5} "
                  f"{(str(num(sn.get('cycleMax'))) if sn.get('cycleMax') is not None else '-'):>5} {fmt_num(sn.get('total')):>12} "
                  f"{fmt_num(sn.get('gps')):>12} {fmt_num(sn.get('gold')):>12} {fmt_dur(ratio) if ratio else '-':>10}")
        share = sleeping / len(snaps)
        if share > 0.3:
            flags.add("économie", "trop facile", f"or qui dort : {share * 100:.0f} % des relevés ont plus de "
                      f"{TARGETS['idle_gold_seconds'] // 60} min de production en poche")
        else:
            flags.add("économie", "ok", f"or qui dort : {share * 100:.0f} % des relevés")

    # --- Boss --------------------------------------------------------------
    w("")
    w("-- BOSS " + "-" * 64)
    bosses = [b for b in by_ev["boss"] if not b.get("trial")]
    trials = [b for b in by_ev["boss"] if b.get("trial")]
    if bosses:
        fought = [b for b in bosses if played(b)]
        alone = [b for b in bosses if unplayed(b)]
        auto = [b for b in bosses if b.get("result") == "auto"]
        kills = [b for b in bosses if b.get("result") == "kill"]
        w(f"Combats joués : {len(fought)}  (victoires {len(kills)}, échecs {len(fought) - len(kills)})"
          + (f"  |  essais : {len(trials)}" if trials else ""))
        w(f"Battus par la garnison seule : {len(auto)}" + (f"  (zones {min(num(b.get('zone')) for b in auto)} à "
          f"{max(num(b.get('zone')) for b in auto)})" if auto else ""))
        if alone:
            w(f"Combats sans aucun point touché (joueur sans doute absent ; exclus des échecs et de la précision) : {len(alone)}  "
              f"({', '.join(clock(b.get('t')) for b in alone[-4:])}{' : les 4 derniers' if len(alone) > 4 else ''})")
        blind = [b for b in alone if num(b.get("seen")) >= 20]
        if blind:
            flags.add("boss", "à vérifier", f"{len(blind)} combat(s) avec la fenêtre de boss visible et aucun point touché : "
                      "joueur absent, ou points faibles qui ne réagissent pas ?")
        shown = sum(num(b.get("shown")) for b in fought)
        hit = sum(num(b.get("hit")) for b in fought)
        w(f"Précision sur les points faibles : {hit}/{shown} ({pct(hit, shown)})  |  points dorés : "
          f"{sum(num(b.get('golden')) for b in fought)}")
        w(f"Durée moyenne d'une victoire : {fmt_dur(mean([num(b.get('dur')) for b in kills]))}  |  "
          f"points touchés par victoire (médiane) : {median([num(b.get('hit')) for b in kills]) or '-'}  |  "
          f"épuisements par combat : {(mean([num(b.get('exhaust')) for b in fought]) or 0):.1f}".replace(".", ","))
        per_zone = defaultdict(lambda: [0, 0])
        for b in fought:
            per_zone[num(b.get("zone"))][0 if b.get("result") == "kill" else 1] += 1
        w(f"{'zone':>5} {'victoires':>9} {'échecs':>7}")
        for zn in sorted(per_zone):
            k, f = per_zone[zn]
            w(f"{zn:>5} {k:>9} {f:>7}")
        zc = TARGETS["boss_curve_zone"]
        cf = [b for b in fought if num(b.get("zone")) >= zc]
        ck = [b for b in cf if b.get("result") == "kill"]
        w(f"Boss « dans la courbe » (zone {zc}+) : {len(ck)}/{len(cf)} victoires, points touchés (médiane) : "
          f"{median([num(b.get('hit')) for b in ck]) or '-'}")
        if cf:
            flags.check_range("boss", f"taux de réussite (zone {zc}+)", len(ck) / len(cf), *TARGETS["boss_success"],
                              low_is="trop dur", high_is="trop facile", fmt=lambda v: f"{v * 100:.0f} %")
        else:
            flags.add("boss", "?", f"aucun boss en zone {zc}+ : cibles de difficulté pas encore mesurables")
        if ck:
            flags.check_range("boss", f"points touchés par victoire (zone {zc}+, médiane)",
                              median([num(b.get("hit")) for b in ck]), *TARGETS["boss_hits"],
                              low_is="trop facile", high_is="trop dur")
        if shown:
            flags.check_range("boss", "précision sur les points", hit / shown, *TARGETS["spot_accuracy"],
                              low_is="trop dur", high_is="trop facile", fmt=lambda v: f"{v * 100:.0f} %")
    else:
        w("Aucun combat de boss enregistré." + (f" (essais : {len(trials)})" if trials else ""))

    # --- Mythiques ---------------------------------------------------------
    w("")
    w("-- MYTHIQUES " + "-" * 59)
    w("(rec. = record de zone du cycle en cours, base des PV mythiques depuis la V7.1)")
    runs = [m for m in by_ev["mythic"] if not m.get("trial")]
    if runs:
        w(f"{'#':>3} {'clé':>4} {'donjon':<14} {'résultat':<8} {'durée':>9} {'marge':>6} {'Δclé':>5} {'rec.':>5} {'ver':<6} affixes")
        for i, m in enumerate(runs, 1):
            timer = num(m.get("timer"), 0)
            margin = (1 - num(m.get("dur")) / timer) if timer else None
            w(f"{i:>3} {'+' + str(num(m.get('key'))):>4} {str(m.get('dungeon') or '-')[:14]:<14} "
              f"{str(m.get('result')):<8} {fmt_dur(m.get('dur')):>9} "
              f"{(f'{margin * 100:.0f} %' if margin is not None else '-'):>6} {num(m.get('keyDelta')):>+5} "
              f"{(str(num(m.get('cycleMax'))) if m.get('cycleMax') is not None else '-'):>5} {str(m.get('_ver'))[:6]:<6} {m.get('affixes') or ''}")
        finished = [m for m in runs if m.get("result") in ("timed", "late")]
        deltas = [num(m.get("keyDelta")) for m in runs]
        first_fail = next((num(m.get("key")) for m in runs if m.get("result") == "late"), None)
        best = max((num(m.get("key")) for m in runs if m.get("result") == "timed"), default=None)
        avg = f"{mean(deltas):+.2f}".replace(".", ",")
        w(f"Montée moyenne : {avg} par course  |  meilleure clé dans le temps : "
          f"{'+' + str(best) if best is not None else '-'}  |  premier échec : {'+' + str(first_fail) if first_fail else 'aucun'}")
        # affixes les plus durs (marge moyenne)
        aff = defaultdict(list)
        for m in finished:
            timer = num(m.get("timer"), 0)
            if timer:
                for a in str(m.get("affixes") or "").split(","):
                    if a:
                        aff[a].append(1 - num(m.get("dur")) / timer)
        if aff:
            hardest = sorted(aff.items(), key=lambda kv: mean(kv[1]))
            w("Affixes (marge moyenne sur le chrono, du plus dur au plus facile) : " +
              ", ".join(f"{a} {mean(v) * 100:.0f} %" for a, v in hardest))
        flags.check_range("mythiques", "montée moyenne de clé par course", mean(deltas), *TARGETS["mythic_delta"],
                          low_is="trop dur", high_is="trop facile", fmt=lambda v: f"{v:+.2f}".replace(".", ","))
        lo, hi = TARGETS["mythic_first_fail"]
        if first_fail is None:
            if best is not None and best > TARGETS["mythic_wall"][1]:
                flags.add("mythiques", "trop facile", f"aucun échec jusqu'à +{best} (premier échec attendu vers +{lo} à +{hi})")
            else:
                flags.add("mythiques", "?", "aucun échec pour l'instant : pas encore assez de courses")
        else:
            flags.check_range("mythiques", "clé du premier échec", first_fail, lo, hi,
                              low_is="trop dur", high_is="trop facile", fmt=lambda v: f"+{v}")
    else:
        w("Aucune course mythique enregistrée.")

    # --- Ressource ---------------------------------------------------------
    w("")
    w("-- RESSOURCE " + "-" * 59)
    ex = by_ev["exhaust"]
    shown_time = 60 * sum(1 for s in snaps if s.get("shown"))  # 1 relevé = 60 s de jeu
    w(f"Épuisements : {len(ex)} (dont {sum(1 for e in ex if e.get('boss'))} en combat de boss)  |  "
      f"durée moyenne : {fmt_dur(mean([num(e.get('dur')) for e in ex]))}  |  temps fenêtre ouverte : {fmt_dur(shown_time)}")
    if shown_time >= 600:
        per_h = len(ex) / (shown_time / 3600)
        w(f"Épuisements par heure (fenêtre ouverte) : {per_h:.1f}".replace(".", ","))
        flags.check_range("ressource", "épuisements par heure", per_h, *TARGETS["exhaust_per_hour"],
                          low_is="trop facile", high_is="trop dur", fmt=lambda v: f"{v:.1f}".replace(".", ","))
    else:
        flags.add("ressource", "?", "moins de 10 min de jeu fenêtre ouverte : pas assez de données")

    # --- Prestiges ---------------------------------------------------------
    w("")
    w("-- PRESTIGES ET ASCENSIONS " + "-" * 45)
    pres = by_ev["prestige"]
    if pres:
        w(f"{'#':>3} {'NG':>5} {'zone':>5} {'éclats':>7} {'or cumulé':>12} {'durée réelle':>13} {'temps de jeu':>13}")
        last = 0.0
        for i, p in enumerate(pres, 1):
            w(f"{i:>3} {'+' + str(p.get('_ng', 0)):>5} {num(p.get('zone')):>5} {num(p.get('shards')):>7} {fmt_num(p.get('total')):>12} "
              f"{fmt_dur(p.get('dur')):>13} {fmt_dur(p['_play'] - last):>13}")
            last = p["_play"]
        if flags.fresh:
            flags.check_range("prestige", "zone du 1er prestige", num(pres[0].get("zone")), *TARGETS["first_prestige_zone"],
                              low_is="trop tôt", high_is="trop tard")
            flags.check_range("prestige", "éclats du 1er prestige", num(pres[0].get("shards")), *TARGETS["first_prestige_shards"],
                              low_is="trop peu", high_is="trop")
        else:
            flags.add("prestige", "?", "1er prestige de la partie absent du journal : cibles non mesurables")
    else:
        w("Aucun prestige pour l'instant.")
    for a in by_ev["ascend"]:
        w(f"Ascension : {num(a.get('relics'))} reliques pour {num(a.get('shards'))} éclats, après {fmt_dur(a.get('dur'))}")

    # --- Temps de jeu ------------------------------------------------------
    w("")
    w("-- TEMPS DE JEU (relevés toutes les 60 s) " + "-" * 30)
    if snaps:
        n = len(snaps)
        bonus = defaultdict(int)
        for s in snaps:
            for b in str(s.get("bonus") or "").split(","):
                if b:
                    bonus[b] += 1
        w(f"Fenêtre ouverte : {pct(sum(1 for s in snaps if s.get('shown')), n)}  |  en combat : "
          f"{pct(sum(1 for s in snaps if s.get('combat')), n)}  |  en mythique : {pct(sum(1 for s in snaps if s.get('mythic')), n)}")
        w("Bonus « temps mort » : " + (", ".join(f"{k} {pct(v, n)}" for k, v in sorted(bonus.items())) or "aucun"))
    else:
        w("Aucun relevé (snap) : le journal tourne-t-il ?")
    rares = by_ev["rare"]
    if rares:
        w(f"Rares : {sum(1 for r in rares if r.get('caught'))}/{len(rares)} attrapés")
    loot = by_ev["loot"]
    if loot:
        rar = defaultdict(int)
        for l in loot:
            rar[num(l.get("rarity"), 2)] += 1
        names = {2: "vert", 3: "bleu", 4: "violet", 5: "orange"}
        w(f"Butin : {len(loot)} objets (" + ", ".join(f"{names.get(k, k)} {v}" for k, v in sorted(rar.items()))
          + f"), dont {sum(1 for l in loot if l.get('set'))} pièces de set")

    # --- Par niveau NG (V7) --------------------------------------------------
    ngs = sorted({e.get("_ng", 0) for e in entries})
    w("")
    w("-- PAR NIVEAU NG " + "-" * 55)
    w(f"{'NG':>4} {'temps de jeu':>13} {'zone max':>9} {'zone à 1 h':>11} {'boss z19+':>10} {'clé moy.':>9} {'Δclé':>6} {'éclats':>7}")
    plateaus = []
    for ng in ngs:
        es = [e for e in entries if e.get("_ng", 0) == ng]
        if not es:
            continue
        t0, t1 = es[0]["_play"], es[-1]["_play"]
        zmax = max((num(e.get("zone")) for e in es if e.get("zone") is not None and e.get("ev") != "prestige"), default=None)
        z1h = None
        for e in es:
            if e["_play"] - t0 <= 3600 and e.get("zone") is not None and e.get("ev") != "prestige":
                z1h = num(e.get("zone"))
        if t1 - t0 < 3600 or (ng == ngs[0] and not flags.fresh):   # cycle trop court, ou début absent du journal
            z1h = None
        bz = [b for b in es if played(b)
              and num(b.get("zone")) >= TARGETS["boss_curve_zone"]]
        bk = sum(1 for b in bz if b.get("result") == "kill")
        my = [m for m in es if m.get("ev") == "mythic" and not m.get("trial")]
        keym = mean([num(m.get("key")) for m in my])
        dk = mean([num(m.get("keyDelta")) for m in my])
        sh = sum(num(p.get("shards")) for p in es if p.get("ev") == "prestige")
        w(f"{'+' + str(ng):>4} {fmt_dur(t1 - t0):>13} {zmax if zmax is not None else '-':>9} {z1h if z1h is not None else '-':>11} "
          f"{(f'{bk}/{len(bz)}' if bz else '-'):>10} {(f'+{keym:.1f}' if keym is not None else '-'):>9} "
          f"{(f'{dk:+.2f}' if dk is not None else '-'):>6} {sh if sh else '-':>7}")
        if zmax is not None and t1 - t0 >= 3600:
            plateaus.append((ng, zmax))
    # Un cycle NG+n devrait plafonner plus bas (à temps comparable) que le précédent
    for (a, za), (b, zb) in zip(plateaus, plateaus[1:]):
        if zb > za:
            flags.add("NG+", "trop facile", f"NG+{b} monte plus haut (zone {zb}) que NG+{a} (zone {za})")
        else:
            flags.add("NG+", "ok", f"NG+{b} plafonne à la zone {zb}, sous NG+{a} (zone {za})")

    # --- Par version ------------------------------------------------------
    if multi:
        w("")
        w("-- PAR VERSION " + "-" * 57)
        w("(les diagnostics ci-dessous mélangent les versions : relance avec --ver X pour une seule)")
        zc = TARGETS["boss_curve_zone"]
        w(f"{'version':<16} {'jeu':>9} {'zones':>7} {'min/zone ≥15':>13} {'boss z' + str(zc) + '+':>9} {'touchés':>8} "
          f"{'courses':>8} {'Δclé':>6} {'1er échec':>10}")
        for v, p0, p1, n, t0, t1 in vers:
            es = [e for e in entries if e.get("_ver") == v]
            zs = [num(e.get("zone")) for e in es if e.get("ev") == "zone"]
            late_v = [num(e.get("dur")) / 60 for e in es if e.get("ev") == "zone" and num(e.get("zone"), 0) - 1 >= 15 and e.get("dur")]
            bf = [b for b in es if played(b)
                  and num(b.get("zone")) >= zc]
            bk = [b for b in bf if b.get("result") == "kill"]
            my = [m for m in es if m.get("ev") == "mythic" and not m.get("trial")]
            dk = mean([num(m.get("keyDelta")) for m in my])
            ff = next((num(m.get("key")) for m in my if m.get("result") == "late"), None)
            ml = median(late_v)
            hits = median([num(b.get("hit")) for b in bk])
            w(f"{v:<16} {fmt_dur(p1 - p0):>9} {(f'{min(zs) - 1}-{max(zs) - 1}' if zs else '-'):>7} "
              f"{(f'{ml:.1f}'.replace('.', ',') if ml is not None else '-'):>13} {(f'{len(bk)}/{len(bf)}' if bf else '-'):>9} "
              f"{(f'{hits:g}'.replace('.', ',') if hits is not None else '-'):>8} {len(my):>8} {(f'{dk:+.2f}'.replace('.', ',') if dk is not None else '-'):>6} "
              f"{('+' + str(ff)) if ff else ('aucun' if my else '-'):>10}")

    # --- Diagnostic --------------------------------------------------------
    w("")
    w("-- DIAGNOSTIC " + "-" * 58)
    marks = {"ok": "  ok ", "?": "  ?  "}
    for section, level, msg in flags.items:
        tag = marks.get(level, " /!\\ ")
        w(f"{tag}[{section}] {msg}" + ("" if level in ("ok", "?") else f"  -> {level.upper()}"))
    return out


def write_csv(entries, folder):
    os.makedirs(folder, exist_ok=True)
    groups = {"zones": "zone", "bosses": "boss", "mythics": "mythic", "snaps": "snap", "prestiges": "prestige"}
    for fname, ev in groups.items():
        rows = [e for e in entries if e.get("ev") == ev]
        keys = ["_play"] + sorted({k for r in rows for k in r if k != "_play"})
        with open(os.path.join(folder, fname + ".csv"), "w", newline="", encoding="utf-8") as fh:
            wr = csv.writer(fh, delimiter=";")
            wr.writerow(["temps_jeu_s" if k == "_play" else k for k in keys])
            for r in rows:
                wr.writerow([r.get(k, "") for k in keys])


def main(argv):
    args = list(argv[1:])
    csv_dir, use_all = None, False
    if "--csv" in args:
        i = args.index("--csv")
        csv_dir = args[i + 1] if i + 1 < len(args) else "flyandforge_csv"
        del args[i:i + 2]
    if "--all" in args:
        use_all = True
        args.remove("--all")
    only_ver = None
    if "--ver" in args:
        i = args.index("--ver")
        only_ver = args[i + 1] if i + 1 < len(args) else None
        del args[i:i + 2]
    path = args[0] if args else DEFAULT_PATH
    if not os.path.exists(path):
        print(f"Fichier introuvable : {path}")
        print("Usage : python tools/analyze_log.py [FlyAndForge.lua] [--csv DOSSIER] [--all] [--ver 7.5]")
        return 1
    try:
        log = read_saved_variable(path, "FlyAndForgeLog")
    except LuaParseError as exc:
        print(f"Lecture impossible : {exc}")
        return 1
    if not isinstance(log, dict):
        print("FlyAndForgeLog absent du fichier : le journal n'a encore rien écrit (déconnexion ou /reload nécessaire).")
        return 1
    entries = prepare(log, use_all)
    flags = Flags()
    flags.fresh = starts_fresh(entries)
    if only_ver:
        present = [v for v, *_ in versions(entries)]
        want = UNKNOWN_VER if only_ver.lower() in ("inconnue", "unknown", "?") else only_ver
        entries = [e for e in entries if e.get("_ver") == want]
        flags.ver = want
        if not entries:
            print(f"Aucune entrée pour la version {want}. Versions présentes : {', '.join(present) or 'aucune'}")
            return 1
    for line in analyze(entries, flags):
        print(line)
    if csv_dir:
        write_csv(entries, csv_dir)
        print(f"\nCSV écrits dans {os.path.abspath(csv_dir)}")
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        try:
            sys.stdout.reconfigure(encoding="utf-8")
        except Exception:
            pass
    sys.exit(main(sys.argv))
