# Fly & Forge — SPEC V6.1 : journal de progression (équilibrage sur données réelles) + correctifs idle

L'utilisateur va faire un **full reset** (`/ff reset confirm`) et propose : « fais-toi un outil de suivi de progression si tu en as besoin pour équilibrer ».
Il n'y a donc plus besoin de recadrer sa clé +23 : le reset s'en charge.

## 1. Journal : `Telemetry.lua` (Codeur 1, nouveau fichier, déjà dans le .toc après Events.lua)
- **Nouvelle SavedVariable `FlyAndForgeLog`**, déjà déclarée dans le .toc. Elle est **séparée de FlyAndForgeDB**, pour **survivre au HardReset** et garder l'historique complet d'une partie depuis le reset.
- Format **figé** (lu par le script d'analyse du Codeur 3) :
```lua
FlyAndForgeLog = {
  version = 1, enabled = true, sessions = 0,
  entries = {   -- tampon circulaire, MAX 6000 entrées (on supprime les plus anciennes)
    { t = time(), s = n° de session, ev = "...", ... champs selon ev ... },
  },
}
```
| ev | Champs | Quand |
|---|---|---|
| `login` | zone, prestiges, ascensions, version de l'addon | au READY |
| `logout` | zone, gold, total | PLAYER_LOGOUT |
| `snap` | zone, mob (mobKills), gold, total (totalGold), life (lifetimeGold), gps (GPS avec le multiplicateur courant), click (valeur du clic), res, resMax, clicks, shown (fenêtre ouverte), bonus ("taxi,mount,…" ou ""), combat (bool), mythic (clé si une course est en cours, sinon nil) | toutes les **60 s** en jeu |
| `zone` | zone (nouvelle), dur (secondes passées dans la précédente), idle (vrai si le boss a été tué instantanément en idle) | ZONE_CHANGED |
| `boss` | zone, result = "kill"\|"fail"\|"auto", dur, shown (points apparus), hit (points touchés), golden, exhaust (nombre d'épuisements pendant le combat), interrupts, castsMissed, hpMax, trial (bool) ; V7.6 : by = "garrison" (battu par la garnison, result = "auto", hpMax = PV normaux) \| "player" (au moins un point touché) \| "none" (aucun point touché), seen (points apparus fenêtre de boss visible) | fin de chaque combat de boss (zone et essai) |
| `mythic` | key, dungeon, result = "timed"\|"late"\|"abandon", dur, timer, keyDelta, affixes ("id,id"), mobsDur (temps pour les mobs), bossDur, trial | fin de course |
| `prestige` | shards (gagnés), total (or cumulé), zone, dur (depuis le dernier prestige ou le reset) | PRESTIGE |
| `ascend` | relics, shards, dur | ASCENDED |
| `buy` | kind = "building"\|"upgrade"\|"talent"\|"paragon"\|"relic", id, n, cost | **regroupé** : au plus 1 entrée `buy` par minute et par kind, avec un comptage (`n` = total de la minute, `id` = dernier acheté) |
| `rare` | id, caught (bool), reward | à la fin de chaque rare |
| `exhaust` | dur, boss (bool) | à chaque épuisement |
| `reset` | — | HardReset (`/ff reset confirm`) |
| `loot` | rarity, slot, set (id ou nil), source = "boss"\|"mythic"\|"rare" | ITEM_LOOTED |
- S'abonne uniquement aux **callbacks existants** et à des champs qui existent déjà, plus quelques ajouts dans Core/Events pour les compteurs du boss (points apparus et touchés, épuisements, incantations ratées) et du mythique (mobsDur, bossDur). Le coût doit rester **négligeable** : rien à chaque tick, un snapshot par minute.
- `ns.Telemetry` : `:Log(ev, fields)`, `:IsEnabled()`, `:SetEnabled(bool)`, `:Clear()`, `:Count()`.

## 2. Correctifs idle (Codeur 1)
1. **Clé mythique laissée fenêtre fermée** : si le boss d'une clé (vraie ou d'essai) est atteint alors que la fenêtre est fermée, ou si la fenêtre est fermée pendant ce boss, la course est **abandonnée automatiquement** au bout de 10 s (avec la règle d'abandon : clé −1, progression restaurée), et un message l'explique au retour. Pour un essai, la progression est simplement restaurée.
2. **Kill automatique en idle trop exigeant** : la marge de `Econ.CanAutoWinBoss` passe d'environ ×4 réel à environ **×2** (par exemple, un tiers des points → **la moitié**, et `BossHP × 1,5` → `× 1,2`). Documente la formule finale.
3. `/ff abandon` doit aussi arrêter un **combat de boss d'essai** (`F:AbandonTrialBoss()`, ou en généralisant `F:AbandonMythic`). Expose ce que Slash doit appeler.

## 3. Script d'analyse : `tools/analyze_log.py` (Codeur 3)
- Python 3 et bibliothèque standard uniquement. Il lit le fichier SavedVariables : `python tools/analyze_log.py "<chemin>\WTF\Account\<compte>\SavedVariables\FlyAndForge.lua"`, avec par défaut le chemin réel de l'utilisateur. Il parse le Lua de `FlyAndForgeLog` avec un petit parseur, sans `eval`.
- Produit un **rapport texte** (et un CSV optionnel `--csv dossier`) :
  - temps par zone (tableau zone → durée, part du temps en idle), courbe or cumulé / GPS dans le temps ;
  - boss : taux de réussite par zone, durée moyenne, précision sur les points faibles (touchés/apparus), épuisements par combat, kills auto en idle ;
  - mythiques : clé dans le temps, réussite par niveau, marge sur le chrono, affixes les plus durs ;
  - ressource : épuisements par heure ;
  - prestiges : zone, éclats, durée de chaque partie ;
  - temps de jeu : fenêtre ouverte, bonus (taxi, monture, file), combat ;
  - un **diagnostic** : comparaison automatique avec les cibles d'équilibrage (zone 23 à 1 h, 26 à 2 h, boss en 18 à 25 points, mythiques à environ +1 par course, échecs dès +8 à +10…), avec des drapeaux « trop facile » ou « trop dur » par section.
- Il doit fonctionner même avec peu de données (quelques entrées).
- `Slash.lua` (Codeur 3) : `/ff log` (état : activé, nombre d'entrées, depuis quand), `/ff log on|off`, `/ff log clear` (avec confirmation : `/ff log clear confirm`). Rappel dans `/ff help`.

## 4. Messages des combats d'essai (Codeur 2, UI et Sound)
- Boss d'essai : pas de « farme et réessaie ! » à l'échec, ni de « +0 po » à la victoire. À la place : « Combat d'essai terminé : victoire en 14,2 s (19/26 points) » ou « Combat d'essai : échec ». Même chose pour la course mythique d'essai.
- Optionnel : à la fin d'un vrai combat de boss, une petite ligne de stats dans le toast (« 21/29 points · 2 épuisements »), utile pour l'équilibrage ressenti.
