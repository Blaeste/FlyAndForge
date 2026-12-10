# Fly & Forge — SPEC V5 : fin de jeu (Parangon, Ascension, Mythiques, Collections)

Complète SPEC, V2, V3 et V4, et les remplace là où ils diffèrent.
**Question de l'utilisateur** : « une fois qu'on a tous les points de talent, on fait quoi ? » Il a choisi les 4 réponses proposées.

Aujourd'hui, l'arbre de talents compte 63 rangs à 1 éclat, et il est plein après environ 10 prestiges. La V5 ajoute :
1. **Parangon** : un puits **infini** pour les éclats une fois l'arbre plein.
2. **Ascension** : une 2e couche de reset (talents + éclats + parangon) contre des **Reliques des Titans** et un arbre permanent.
3. **Donjons mythiques** : des courses à clé de niveau croissant, avec affixes, chrono global et butin garanti.
4. **Collections** : montures, mascottes et titres à débloquer, chacun avec un petit bonus permanent ; la mascotte et le titre actifs s'affichent.

---

## 1. Fichiers et propriétaires (inchangé)
Codeur 1 : Economy, Core, Events, tests. Codeur 2 : UI, Sound, Minimap. Codeur 3 : Data, Loot, Panels, Bonus, Slash. Pas de nouveau fichier.

## 2. DB V5 (Codeur 1, `version = 5`, migration douce)
```lua
paragon     = {},          -- [paragonId] = rang          (permanent ; remis à zéro à l'Ascension)
relics      = 0,           -- Reliques des Titans gagnées (permanent, jamais remis à zéro)
relicsSpent = 0,
relicTree   = {},          -- [relicId] = rang            (permanent)
ascensions  = 0,
mythic      = { key = 2, best = 0, runs = 0, timed = 0 },  -- permanent
collection  = { mounts = {}, pets = {}, titles = {} },     -- [id] = true (permanent)
active      = { mount = nil, pet = nil, title = nil },
counters.maxZone = 0       -- plus haute zone atteinte, toutes parties confondues (permanent)
settings.autoBuy = true    -- achat automatique (actif seulement avec la relique correspondante)
```
- **Prestige** (inchangé) : remet gold, buildings, upgrades, zone… Ne touche pas paragon, relics*, mythic, collection.
- **Ascension** : fait un prestige complet, et remet aussi à zéro `talents`, `shards`, `shardsSpent` et `paragon`. Garde relics*, relicTree, achievements, collection, mythic, items, equipped, counters et stats.

## 3. Nouveaux types d'effets (s'ajoutent aux listes figées)
```lua
{type="shards",       mult=x}     -- éclats gagnés au prestige × x
{type="relics",       mult=x}     -- reliques gagnées à l'Ascension × x
{type="startZone",    add=n}      -- après un prestige, on repart à la zone 1 + n (bâtiments toujours à 0)
{type="startGold",    gpsSeconds=s} -- or de départ après un prestige = s × production de la partie précédente juste avant le reset (plafonné) — Core calcule
{type="keepUpgrades", flag=true}  -- le prestige garde les améliorations de la boutique
{type="autoBuy",      flag=true}  -- débloque l'achat automatique du bâtiment le plus rentable (toutes les 2 s, si settings.autoBuy)
{type="mythic",       timer=add, reward=mult}  -- + secondes au chrono mythique ; récompenses mythiques × mult
```

## 4. Data V5 (Codeur 3, pur) — champs figés
```lua
-- 4.1 Parangon : débloqué quand les 63 rangs (tous les TALENTS) sont au max
PARAGON = {   -- 5 à 7 nœuds, rangs infinis
  { id="par_gps", name="Maîtrise de la forge", icon=..., desc="+2 % de production par rang",
    effect={type="gps", mult=1.02}, baseCost=1, costGrowth=1.12 },   -- coût du rang r (r à partir de 0) = ceil(baseCost × costGrowth^r)
}
-- 4.2 Ascension
ASCENSION = { minShards = 60, shardDiv = 10, exp = 0.6 }  -- condition : shards ≥ minShards OU tous les talents au max
                                                          -- reliques = floor((shards / shardDiv) ^ exp) × eff.relicsMult
RELICS = {    -- ~12 nœuds, arbre permanent (même format que TALENTS : branch/row/maxRank/cost/req/effect)
  { id="rel_auto", branch="titan", row=1, name="Ouvriers infatigables", desc="Achète automatiquement le meilleur bâtiment",
    icon=..., maxRank=1, cost=1, effect={type="autoBuy", flag=true} },
}
RELIC_BRANCHES = { {id=..., name=..., icon=...}, ... }   -- 2 ou 3 branches
-- 4.3 Mythiques
MYTHIC = { unlockZone = 20,          -- débloqué quand counters.maxZone ≥ unlockZone
           baseZone = 20,            -- les PV mythiques partent du niveau du 1er mob de cette zone
           hpPerLevel = 1.25,        -- × par niveau de clé au-delà de +2
           mobs = 40, timer = 180,   -- mobs à tuer, puis boss ; chrono global (secondes)
           bossHpMult = 8,           -- boss = PV d'un mob mythique × bossHpMult
           affixAt = {2, 4, 7, 10},  -- nombre d'affixes = nombre de seuils ≤ clé
           upgrade = { {ratio=0.6, levels=3}, {ratio=0.8, levels=2}, {ratio=1.0, levels=1} },  -- fini en ≤ ratio du chrono → +levels
           failLevels = 1, minKey = 2,
           reward = { gpsSeconds = 300, rarityMinAt = { [2]=3, [7]=4, [12]=5 } } }   -- or + objet garanti (rareté min selon la clé)
DUNGEONS = {  -- 6 à 8 donjons (noms FR officiels), tirés au hasard à chaque course : nom, icône, boss {name, icon}, mobs {...}
  { id="deadmines", name="Les Mortemines", icon=..., boss={name="Edwin VanCleef", icon=...}, mobs={ {name=..., icon=...}, ... } },
}
AFFIXES = {   -- 8 à 10 ; champs optionnels (multiplicateurs)
  { id="fortified", name="Fortifié", icon=..., desc="Les mobs ont +25 % de PV", mobHpMult=1.25 },
  { id="tyrannical", name="Tyrannique", ..., bossHpMult=1.4 },
  { id="hasty", name="Pressé", ..., timerMult=0.85 },
  { id="draining", name="Épuisant", ..., resCostMult=1.5 },
  -- champs possibles : mobHpMult, bossHpMult, timerMult, resCostMult, regenMult, goldMult, weakMult, critChanceAdd
}
-- 4.4 Collections
COLLECTIONS = {
  mounts = { { id="swift_gryphon", name="Griffon rapide", icon=..., source={...}, bonus={type="bonus", target="taxi", add=0.1} }, ... },  -- ~10
  pets   = { { id="mini_murloc", name="Murloc bébé", icon=..., source={...}, bonus={type="rare", reward=1.03} }, ... },              -- ~10
  titles = { { id="forgemaster", name="%s le Maître-forge", source={...}, bonus={type="gps", mult=1.01} }, ... },                   -- ~12, %s = nom du perso
}
-- source : {type="rare", rareId=id, chance=c} | {type="boss", bossId=id, chance=c} | {type="achievement", id=id}
--          {type="mythic", level=n} (finir une clé ≥ n dans le temps) | {type="zone", zone=n} (counters.maxZone)
--          {type="ascension", count=n} | {type="prestige", count=n} | {type="paragon", ranks=n}
-- Le bonus de chaque élément POSSÉDÉ s'applique (pas besoin qu'il soit actif). L'actif est cosmétique.
```
Équilibrage : simulation sur plusieurs parties. L'arbre est plein vers le 8e–12e prestige, puis l'Ascension est rentable environ 1 à 3 prestiges plus tard. Une 2e Ascension doit être nettement plus rapide. Mythiques : une clé +2 faisable dès le déblocage, et vers +10 il faut des reliques ou du parangon.

## 5. Economy et Core V5 (Codeur 1)
```lua
Econ.TalentsMaxed(db)               -> bool
Econ.ParagonCost(id, rank)          -> éclats
Econ.LearnParagon(db, id)           -> ok, raison  [muté] (paie avec Econ.AvailableShards)
Econ.CanAscend(db)                  -> ok, raison
Econ.AscensionRelics(db, eff)       -> number
Econ.Ascend(db, eff)                -> gagnées  [muté]
Econ.RelicCost / Econ.CanLearnRelic / Econ.LearnRelic   -- comme pour les talents, payé en (relics - relicsSpent)
Econ.MythicAffixes(key, weekIndex)  -> { affixDef, ... }   -- rotation hebdo déterministe (weekIndex = floor(time()/604800), passé en paramètre)
Econ.MythicMobHP(key, affixes) / Econ.MythicBossHP(key, affixes) / Econ.MythicTimer(key, affixes, eff)
Econ.MythicResult(db, key, elapsed, timer, eff) -> keyDelta, rewards {gold, rarityMin}   -- pur
Econ.CheckCollections(db, ctx)      -> { {kind, def}, ... } nouvellement débloqués [muté]   -- ctx = {event="rare"|"boss"|..., id=..., rng=...}
-- Econ.Effects ajoute : paragon (rang), relicTree (rang), bonus des collections possédées, nouveaux types §3
```
**API `ns.F` V5** :
```lua
F:LearnParagon(id) -> ok, raison         F:Ascend() -> reliques        F:LearnRelic(id) -> ok, raison
F:GetMythic()      -> { unlocked, key, best, runs, timed, affixes (cette semaine, pour la clé actuelle), active, run }
F:StartMythic()    -> ok, raison         F:AbandonMythic()
F:SetActive(kind, id)                    -- kind = "mount" | "pet" | "title" ; id = nil pour retirer
F:GetTitleText()   -> "Blaeste le Maître-forge" | nil
F:GetEnemy()       -- en mythique, ajoute : mythic = { key, dungeon, affixes, mobsDone, mobsTotal, ends, timer }
```
**Course mythique** : pendant la course, la progression normale est **en pause et sauvegardée** (zone, mobKills, fighting), puis restaurée à la fin. Les mobs suivent `MythicMobHP`, puis le boss arrive quand `mobsDone == mobs`. Le chrono est global et les affixes s'appliquent (PV, coût de la ressource, régénération, or, chrono). Fin : chrono tenu → clé + levels selon `upgrade`, récompenses, objet garanti ; chrono dépassé → la course continue jusqu'au boss, puis clé − failLevels (au moins minKey) et récompense réduite (or seulement). Abandon → clé − 1. Un relog pendant une course l'abandonne (même règle que le boss). Rares, point faible et incantations fonctionnent aussi en mythique.
**Achat auto** (relique autoBuy et settings.autoBuy) : toutes les 2 s, achète le bâtiment au meilleur rapport production/coût s'il est abordable.
**Callbacks V5** :

| Nom | Arguments |
|---|---|
| `PARAGON_LEARNED` | id, rank |
| `ASCENDED` | gained, total |
| `RELIC_LEARNED` | id, rank |
| `MYTHIC_START` | run |
| `MYTHIC_END` | timed (bool), run, keyDelta, rewards |
| `COLLECTION_UNLOCKED` | kind, def |
| `ACTIVE_CHANGED` | kind, id |

## 5 bis. V5.1 : récompenses mythiques (revue V5 : les clés rapportaient trop d'or, environ 7 fois le revenu normal à +20, et cet or gonflait les éclats)

Principe : une clé doit rapporter **autre chose**, pas plus d'or que le jeu normal.
- **Or plafonné et hors éclats** : or = `min(gpsSeconds + perLevel × (key − 2) × gpsSeconds, maxGpsSeconds) × GPS`, avec par défaut `gpsSeconds = 120`, `perLevel = 0.05` et `maxGpsSeconds = 240`. Ajouté avec `Econ.AddGold(db, amount, "mythicGold", true)`. Le **4e paramètre `noTotal = true`** n'ajoute **pas** cet or à `totalGold` (donc pas aux éclats), mais l'ajoute à `gold`, `lifetimeGold` et `stats.mythicGold`.
- **Objets meilleurs avec la clé** : l'objet garanti est tiré avec `tier = floor(key × MYTHIC.reward.itemTierPerKey)` (puissance via LOOT.tierPower) et `rarityMin` selon `rarityMinAt`. À partir de `MYTHIC.reward.bonusItemAt` (par défaut +10), un **2e objet** est tiré. Les pièces de set peuvent tomber en mythique (setChance × `MYTHIC.reward.setChanceMult`).
- Champs Data (Codeur 3) : `MYTHIC.reward = { gpsSeconds, perLevel, maxGpsSeconds, itemTierPerKey, bonusItemAt, setChanceMult, rarityMinAt }`.
- `Econ.MythicResult` renvoie `rewards = { gold, items = n, tier, rarityMin }` ; Core tire les objets avec `Loot.Force` et ce tier.
- Hors délai : or seulement, divisé par 2, pas d'objet (inchangé).

## 6. UI V5 (Codeur 2)
- **Onglets** : il y en aura 8 (Garnison, Boutique, Talents, Équipement, Hauts faits, Ascension, Mythique, Collection) dans 388 px de large. `UI:RegisterTab(id, label, build, refresh, order, icon)` prend un **6e paramètre optionnel `icon`**. Quand la place manque, les onglets s'affichent **en icônes** (avec info-bulle), et ils reprennent leur libellé quand la fenêtre est assez large (resize). Les onglets verrouillés (Mythique pas encore débloqué…) sont visibles mais grisés, avec la condition en info-bulle.
- **Carte Ennemi en mythique** : bandeau « Les Mortemines +7 », icônes des affixes (avec info-bulle), barre de progression des mobs `23 / 40`, barre de chrono global (or, puis orange, puis rouge), et seuils +3 / +2 marqués sur la barre. Toast et son à MYTHIC_START et MYTHIC_END (« Dans les temps ! Clé +2 → +9 » / « Hors délai : clé −1 »).
- **En-tête** : titre actif sous le nom du perso (`F:GetTitleText()`), petite icône de mascotte active qui gigote près du bouton de clic, icône de monture active (si griffon ou monture, petit bonus visuel).
- Toast et son à COLLECTION_UNLOCKED (« Nouvelle monture : Griffon rapide ! »), ASCENDED (gros son), PARAGON_LEARNED (discret).
- Sound : sons pour MYTHIC_START, MYTHIC_END (timed / pas timed), COLLECTION_UNLOCKED, ASCENDED.

## 7. Panels V5 (Codeur 3)
- **Talents** : section **Parangon** sous les 3 branches (ou 4e colonne si la largeur le permet), visible et grisée tant que l'arbre n'est pas plein (« Termine l'arbre pour débloquer le Parangon »). Chaque nœud affiche son rang (sans plafond), son coût et l'effet total.
- **Ascension** (nouvel onglet, icône relique) : reliques disponibles et totales, arbre des reliques, et un gros bouton « Ascension » avec aperçu (« Tu gagneras 4 reliques. Tu perdras : talents, éclats, parangon ») et une double confirmation (StaticPopup).
- **Mythique** (nouvel onglet) : clé actuelle, record, courses tenues, affixes de la semaine pour la clé actuelle (icônes et texte), bouton « Lancer la clé +N » (ou « Abandonner » pendant une course), récompense prévue (or, rareté minimum).
- **Collection** (nouvel onglet) : 3 sous-sections Montures, Mascottes et Titres en grille. Les éléments possédés sont en couleur et cliquables (ils deviennent actifs, avec un cadre doré). Les autres sont grisés avec leur source en info-bulle (« Rare : Murloc doré, 2 % »). Bonus total des collections en haut.
- Tous les onglets passent leur icône au 6e paramètre de `RegisterTab`.
- `Slash.lua` : `/ff mythique` (lance ou affiche), `/ff abandon`, `/ff auto` (bascule settings.autoBuy), `/ff test mythique` (lance une clé de test, via un `F:DebugSpawn("mythic")` que le Codeur 1 ajoute), `/ff test collection` (débloque un élément au hasard, via `F:DebugSpawn("collection")`).
