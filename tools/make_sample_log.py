#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Génère tools/sample_log.lua : un faux fichier SavedVariables (FlyAndForgeDB + FlyAndForgeLog)
au format écrit par le client WoW, pour tester tools/analyze_log.py.

Usage : python tools/make_sample_log.py [--small]
  --small : journal minuscule (quelques entrées) pour vérifier le cas « peu de données ».
Données inventées : ~2 h 30 de jeu, 1 prestige, quelques boss, mythiques et épuisements.
"""
import os
import random
import sys

random.seed(42)
HERE = os.path.dirname(os.path.abspath(__file__))


def lua(v, indent=1):
    pad = "\t" * indent
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None:
        return "nil"
    if isinstance(v, (int, float)):
        return repr(v) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, list):
        inner = "".join(f"{pad}{lua(x, indent + 1)}, -- [{i}]\n" for i, x in enumerate(v, 1))
        return "{\n" + inner + "\t" * (indent - 1) + "}"
    if isinstance(v, dict):
        inner = "".join(f'{pad}["{k}"] = {lua(x, indent + 1)},\n' for k, x in v.items() if x is not None)
        return "{\n" + inner + "\t" * (indent - 1) + "}"
    raise TypeError(v)


def build(small=False):
    t0 = 1764500000
    entries = []
    t = t0
    session = 1

    def log(ev, **f):
        e = {"t": int(t), "s": session, "ev": ev}
        e.update(f)
        entries.append(e)

    log("reset")
    log("login", zone=1, prestiges=0, ascensions=0, version="0.6.1")
    if small:
        t += 60
        log("snap", zone=1, mob=40, gold=120, total=300, life=300, gps=2.5, click=1, res=80, resMax=100,
            clicks=60, shown=True, bonus="", combat=False)
        t += 70
        log("zone", zone=2, dur=130, idle=False)
        log("boss", zone=1, result="kill", dur=4.2, shown=6, hit=5, golden=0, exhaust=0, interrupts=0,
            castsMissed=0, hpMax=1200, trial=False)
        return entries

    zone, mob, gold, total, gps, clicks = 1, 0, 0.0, 0.0, 1.0, 0
    ng = 0
    cyc = 1
    zone_start = t
    prestiged = False
    key = 2
    minutes = 150
    for minute in range(1, minutes + 1):
        t += 60
        shown = random.random() < 0.7
        bonus = random.choice(["", "", "", "taxi", "mount", "queue,mount"])
        gps *= 1.11 if minute < 60 else 1.04
        earn = gps * 60 * (2.2 if shown else 1.3)
        total += earn
        gold = gold + earn - earn * random.uniform(0.6, 0.95)
        clicks += random.randint(30, 90) if shown else 0
        # avancée des zones : rapide au début, puis ralentit
        pace = 2.0 if zone < 12 else (4.5 if zone < 20 else 9 + 2 * (zone - 20))
        if (t - zone_start) / 60 >= pace:
            hits = random.randint(14, 27)
            res = "kill" if shown and random.random() < 0.85 else ("auto" if not shown else "fail")
            log("boss", zone=zone, result=res, dur=round(random.uniform(9, 26), 1), shown=hits + random.randint(6, 16),
                hit=hits, golden=random.randint(0, 3), exhaust=random.randint(0, 2), interrupts=random.randint(0, 1),
                castsMissed=random.randint(0, 1), hpMax=round(1e3 * 2.4 ** zone), trial=False)
            if res != "fail":
                log("zone", zone=zone + 1, dur=int(t - zone_start), idle=(res == "auto"))
                zone += 1
                zone_start = t
                mob = 0
        mob = min(100, mob + random.randint(10, 40))
        log("snap", zone=zone, mob=mob, gold=round(gold), total=round(total), life=round(total), gps=round(gps, 1),
            click=round(gps * 0.08 + 1, 1), res=random.randint(0, 100), resMax=100, clicks=clicks, shown=shown,
            bonus=bonus, combat=random.random() < 0.05, mythic=None, ng=ng, cycleMax=max(cyc, zone))
        if shown and random.random() < 0.25:
            log("exhaust", dur=round(random.uniform(5, 10), 1), boss=random.random() < 0.3)
        if minute % 3 == 0:
            log("rare", id=random.choice(["golden_murloc", "goblin_thief", "kobold_candle"]), caught=random.random() < 0.8,
                reward=round(gps * 400))
        if minute % 10 == 0:
            log("buy", kind="building", id=random.choice(["peon", "mine", "forge"]), n=random.randint(3, 12), cost=round(gps * 300))
        # mythiques à partir de la zone 20
        if zone >= 20 and minute % 6 == 0:
            timer = 180
            dur = round(timer * random.uniform(0.3, 1.15) * (1 + 0.05 * (key - 2)), 1)
            timed = dur <= timer
            delta = (3 if dur <= 0.25 * timer else 2 if dur <= 0.5 * timer else 1) if timed else -1
            log("mythic", key=key, dungeon=random.choice(["deadmines", "uldaman", "brd"]), result="timed" if timed else "late",
                dur=dur, timer=timer, keyDelta=delta, affixes=random.choice(["fortified", "tyrannical,hasty", "fortified,draining"]),
                mobsDur=round(dur * 0.75, 1), bossDur=round(dur * 0.25, 1), trial=False, cycleMax=max(cyc, zone))
            log("loot", rarity=random.choice([3, 3, 4]), slot="hands", set=random.choice([None, "forgeron"]), source="mythic")
            key = max(2, key + delta)
        if not prestiged and zone >= 24:
            log("prestige", shards=3, total=round(total), zone=zone, dur=int(t - t0), ng=ng, ngNext=ng + 1)
            ng += 1
            cyc = 1
            prestiged = True
            zone, mob, gold, total, gps = 1, 0, 0.0, 0.0, 3.0
            zone_start = t
        if minute == 90:                       # déconnexion / reconnexion (nouvelle session)
            log("logout", zone=zone, gold=round(gold), total=round(total))
            t += 3600 * 5
            session += 1
            log("login", zone=zone, prestiges=1, ascensions=0, version="0.7", ng=ng)
            zone_start = t
    log("logout", zone=zone, gold=round(gold), total=round(total))
    return entries


def main():
    small = "--small" in sys.argv
    entries = build(small)
    log = {"version": 1, "enabled": True, "sessions": max(e["s"] for e in entries), "entries": entries}
    db = {"version": 6, "zone": 5, "gold": 1234.5, "settings": {"minimap": True, "style": "wow"}}
    name = "sample_log_small.lua" if small else "sample_log.lua"
    path = os.path.join(HERE, name)
    with open(path, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\nFlyAndForgeDB = " + lua(db) + "\n")
        fh.write("FlyAndForgeLog = " + lua(log) + "\n")
    print(f"{path} : {len(entries)} entrées")


if __name__ == "__main__":
    main()
