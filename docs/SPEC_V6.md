# Fly & Forge — SPEC V6 : boss en fenêtre 3D à points faibles, avatar 3D, titres stylés, épuisement 5-10 s, courbe plus dure

Complète SPEC à V5, et les remplace là où ils diffèrent.

**Demandes de l'utilisateur (en jeu, V5)** :
1. « Passe le malus de mana à 5-10 s, aléatoire. »
2. « Ajoute l'avatar du joueur en 3D en haut de la fenêtre, pour une plus grande personnification. »
3. « Permets le choix de titres stylés en fonction de la progression du jeu. »
4. « Vérifie la courbe de progression actuelle et regarde si tu peux faire mieux, car là c'est un peu trop facile. »
5. « Pour les boss, si possible : apparition d'une fenêtre avec le modèle 3D, et des points faibles aléatoires qui popent, seul moyen de le tuer. »

**Sa vraie sauvegarde** (29/11, v5) : zone 35, 1 prestige, 12 éclats (tous dépensés en talents), **clé mythique +23 après 7 courses (7/7 dans les temps)**, 1,2e12 d'or en poche, 2,1e12 d'or cumulé, 41 améliorations, 100 péons, 101 mines, 53 scieries, 45 forges, 20 sanctums, 10 tavernes, 10 ateliers, 10 griffons, 2 116 clics, 63 boss tués, 35 objets ramassés.

---

## 1. Épuisement aléatoire 5-10 s
- Data (Codeur 3) : `RESOURCE.exhaustMin = 5`, `RESOURCE.exhaustMax = 10` (`exhaustDelay` reste en repli).
- Core (Codeur 1) : à chaque épuisement, durée = `random(exhaustMin, exhaustMax)` (réel, pas entier) + `eff.resExhaust` (plancher 0,5 s). `RESOURCE_EXHAUSTED(duration)` porte la durée tirée. L'UI (compte à rebours) lit déjà `exhaustedUntil`.

## 2. Boss : fenêtre 3D et points faibles, seul moyen de le tuer
**Règle** : pendant un combat de boss (zone **et** mythique), **ni la production passive ni le bouton de clic n'infligent de dégâts au boss**. L'or passif continue de tomber. Le seul moyen de tuer le boss est de cliquer les **points faibles** qui apparaissent au hasard sur son modèle 3D.

**Data (Codeur 3)** :
```lua
BOSS_SPOTS = { intervalMin = 0.45, intervalMax = 0.9,  -- délai entre deux apparitions
               duration = 1.1,                          -- durée de vie d'un point (s)
               maxActive = 3,                           -- points visibles en même temps au maximum
               size = 34,                               -- taille en px (l'UI peut réduire selon la fenêtre)
               gpsSeconds = 2.0,                        -- dégâts d'un point = (ClickValue + GPS × gpsSeconds) × mult
               mult = 3,
               costsResource = true }                   -- chaque point touché coûte le prix d'un clic
BOSSES[i].displayId = n    -- CreatureDisplayID du modèle (si connu)
BOSSES[i].npcId     = n    -- id de PNJ (repli SetCreature)
DUNGEONS[i].boss.displayId / .npcId   -- idem pour les boss mythiques
-- BOSS_FIGHT.hpMult et MYTHIC.bossHpMult sont à recaler (§5) : un boss « dans la courbe » doit demander environ 18 à 25 points touchés en 30 s.
```
Uniquement des ids réels (Hogger, VanCleef, Onyxia, Ragnaros…), ceux dont tu es sûr. En cas de doute, n'en mets pas : l'UI se rabat sur l'icône.

**Economy (Codeur 1)** :
```lua
Econ.BossSpotDamage(db, mult, eff, critMult) -> number   -- (ClickValue(db,mult,eff) + GPS(db,mult,eff) × BOSS_SPOTS.gpsSeconds) × BOSS_SPOTS.mult × eff.weakMult × (critMult or 1)
-- Econ.Tick : aucun dégât au boss quand fighting == "boss" (ni en mythique au stade du boss) ; l'or passif continue.
Econ.CanAutoWinBoss(db, mult, eff) -> bool   -- NOUVELLE règle : vrai seulement si BossSpotDamage × (timer / intervalle moyen) × 0,35 ≥ BossHP × 1,5
                                             -- (le joueur écrase le boss même en touchant un tiers des points)
```
**Core / Events (Codeur 1)** :
- Pendant le boss, Events fait apparaître des points (`intervalMin..Max`, `maxActive`), chacun à une position aléatoire `x, y ∈ [0.12, 0.88]` (relative à la zone du modèle), avec un id unique, une durée `duration`, et parfois un point **doré** (10 %) qui fait ×3 dégâts.
- `F:GetBossSpots()` → `{ {id, x, y, expires, golden}, ... }` ; `F:HitBossSpot(id)` → `value | nil, raison` (« noresource » si la ressource manque, `nil` si le point a expiré). Coût en ressource si `costsResource` (déclenche l'épuisement comme un clic). Critique via `Econ.RollCrit`.
- `F:Click()` pendant un boss : refusé, `nil, "boss"`, sans coût (l'UI affiche « Vise les points faibles ! »).
- **Mode idle** : fenêtre fermée au 100e mob, si `Econ.CanAutoWinBoss` est vrai, le boss est tué **instantanément** (BOSS_KILLED, butin, zone suivante), sans fenêtre ni chrono. Sinon, on reste en farm à 100/100 (comme en V3.1). Fenêtre ouverte : le boss démarre et la fenêtre de boss s'ouvre.
- L'ancien point faible V2 sur les **mobs** reste tel quel (critique occasionnel). Les incantations restent pendant les boss (Interrompre fonctionne toujours).
- **Callbacks V6** :

| Nom | Arguments |
|---|---|
| `BOSS_SPOT_SHOW` | spot |
| `BOSS_SPOT_HIDE` | spot, hit (bool), value |

**UI (Codeur 2)** : une **fenêtre de boss** `FlyAndForgeBossFrame` (environ 300×340, déplaçable, position enregistrée dans `settings.bossPoint`) s'ouvre à `BOSS_CHALLENGE` (et au début du boss d'une clé), et se ferme à la mort, à l'échec ou à la fin.
- Modèle 3D : `CreateFrame("PlayerModel")` ou `"ModelScene"`. Essaie `SetDisplayInfo(displayId)`, puis `SetCreature(npcId)`, puis repli sur la grosse icône du boss si aucun modèle n'est chargé (vérifie `GetModelFileID()`, ou un court délai). Légère rotation idle, animation de coup (`SetAnimation`) quand un point est touché, mort (animation ou fondu) au kill.
- Points faibles : des boutons (pool, pas de création à chaque fois) superposés au modèle à (x, y) ; cible rouge qui pulse et rétrécit avec sa durée de vie, version dorée pour `golden`. Clic → `F:HitBossSpot(id)` → pop de dégâts et son. Raté (expiré) → petit fondu.
- Dans la fenêtre : nom et icône du boss, barre de PV, chrono de 30 s, barre de ressource, barre de cast et bouton Interrompre. Le style suit `settings.style`.
- Dans la fenêtre principale pendant le boss, le bouton de clic est grisé avec « Vise les points faibles ! ».
- Combat réel (`InCombatLockdown`) : la fenêtre de boss se cache comme la principale.
- `Sound.lua` : apparition d'un point (discret, limité), point touché (impact), point doré (son spécial), ouverture de la fenêtre de boss (alerte).

## 3. Avatar 3D du joueur
UI (Codeur 2) : en haut de la fenêtre principale, un **portrait 3D** du perso (`PlayerModel`, `SetUnit("player")`, cadrage buste ou visage avec `SetPortraitZoom`), d'environ 56 à 64 px dans l'en-tête, à côté du nom et du titre, dans un cadre rond ou carré selon le style.
- Petites animations : salut à l'ouverture, animation d'attaque au critique, joie (`/cheer`) au kill d'un boss. Rafraîchi au changement d'apparence (`UNIT_MODEL_CHANGED`, `PLAYER_ENTERING_WORLD`).
- En style « wow », il peut remplacer le portrait rond du blason (le blason passe en petit sur le cadre).

## 4. Titres stylés selon la progression
- Data (Codeur 3) : enrichis `COLLECTIONS.titles` pour couvrir **toute la progression**, environ 30 titres au total. Zones (10, 20, 30, 40, 50, 75, 100), prestiges (1, 3, 5, 10, 25), Ascensions (1, 3, 10), clés mythiques (+5, +10, +15, +20, +25, +30), Parangon (10, 50, 100 rangs), hauts faits, rares attrapés, mobs tués (10 k, 100 k, 1 M), boss tués. Chaque titre a un **`rarity`** (1 à 5 : blanc, vert, bleu, violet, orange) ou une **`color = {r,g,b}`** explicite. Les titres les plus prestigieux peuvent avoir **`style = "glow"`** (texte qui brille ou pulse) ou `"gradient"`. Format `name = "%s le Maître-forge"` ou `"Champion %s"`.
- Core (Codeur 1) : `F:GetTitleText()` renvoie le texte **coloré** (code `|cff...|r`) selon la rareté ou la couleur, et `F:GetTitleInfo()` → `{ id, text, rarity, color, style }` pour l'UI.
- UI (Codeur 2) : **clic sur le nom ou le titre** dans l'en-tête → petit sélecteur (popup maison, style Kit) qui liste les titres possédés, triés par rareté, colorés, avec « Aucun titre » en tête et les titres verrouillés grisés en bas avec leur condition. Choix → `F:SetActive("title", id)`. Effet `glow` : léger pulse d'alpha ou de couleur sur le titre dans l'en-tête.
- Panels (Codeur 3) : la grille des titres de l'onglet Collection affiche aussi les couleurs.

## 5. Courbe de progression plus dure (Codeur 3 : Data ; Codeur 1 si une formule doit changer)
Analyse sa sauvegarde réelle ci-dessus et refais une simulation **calée sur ce qu'il a vraiment fait** (1 prestige, zone 35, clé +23). Constats évidents :
- **Mythiques beaucoup trop faciles** : +3 à chaque course (7/7), clé +23 en 7 courses. Cible : +2 au déblocage, puis environ +1 par course en moyenne, avec des échecs à partir de +8 à +10 sans reliques ni Parangon, et un premier vrai mur doux vers +12 à +15 pour un joueur au niveau de sa sauvegarde. Leviers : `MYTHIC.hpPerLevel`, `baseZone` (ou une base qui suit `counters.maxZone`, à proposer au Codeur 1), `timer`, seuils d'`upgrade` (plus serrés), nombre d'affixes.
- **Zones** : zone 35 après 1 seul prestige, avec 1,2e12 d'or qui dort, c'est trop généreux. Cible : sans prestige, ralentissement net vers la zone 22-28 ; le 2e prestige doit être nécessaire pour dépasser la zone 30 environ. Leviers : `lateStart`, `lateGrowth`, coûts tardifs, `goldFactor` des mobs (l'or qui dort indique un revenu trop haut par rapport aux coûts).
- Avec le nouveau boss à points faibles (§2), recale `BOSS_FIGHT.hpMult` et `MYTHIC.bossHpMult` pour environ 18 à 25 points touchés en 30 s dans la courbe (avec environ 70 % des points touchés par un joueur attentif).
- Garde les acquis : début inchangé, aucun mur dur, premier prestige vers la zone 20-25 avec environ 3 éclats.
- Mets le résumé chiffré en tête de Data.lua.
