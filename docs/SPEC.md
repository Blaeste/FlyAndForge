# Fly & Forge — SPEC (interfaces figées)

Addon WoW idle/clicker sur le thème garnison + raids, pour le serveur **Forever** (client moderne, `## Interface: 16001, 120105, 120107`).
Le jeu tourne quand le joueur est sur un **griffon**, sur une **monture**, en **file d'attente**, et même **hors-ligne**.

Dossier : `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\FlyAndForge\`
Modèle de style et de conventions : l'addon voisin `..\RateMe\` (à lire, **ne pas modifier**, ne pas en dépendre à l'exécution).

> **Règle d'or** : chaque membre ne touche QUE ses fichiers. Les noms, signatures et champs ci-dessous sont **figés**.
> Pour un changement d'interface, demande-le à l'orchestrateur, ne l'invente pas.

---

## 0. Contraintes techniques

- **Lua 5.1** (WoW) : pas de `//`, pas de `goto`, pas d'opérateurs binaires, pas de `utf8`. Utilise `math.floor`, `string.format`.
- Chaque fichier commence par `local ADDON, ns = ...`. **Aucune globale** sauf celles listées ici :
  `FlyAndForge` (= `ns.F`), `FlyAndForgeDB` (SavedVariables), `FlyAndForge_OnCompartmentClick`, `SLASH_FLYANDFORGE1/2`, `SlashCmdList.FLYANDFORGE`, et les noms de frames `FlyAndForgeFrame`, `FlyAndForgeMinimapButton`.
- API moderne disponible : `C_Timer`, `CreateFrame(..., "BackdropTemplate")` (facultatif), `UnitOnTaxi`, `IsMounted`, `GetUnitSpeed`, `InCombatLockdown`.
  L'API de file (`GetLFGQueueStats`, `GetLFGMode`, `GetBattlefieldStatus`) n'est **peut-être pas** fiable sur Forever : appelle-la toujours protégée (`if GetLFGMode then pcall(...) end`).
- Textes affichés **en français**.
- `Economy.lua` et `Data.lua` sont **purs** : aucune API WoW (pas de `CreateFrame`, `time()`, `print`, `C_Timer`…), pour être testables hors du jeu avec un interpréteur Lua.

## 1. Ordre de chargement (`FlyAndForge.toc`, écrit par l'orchestrateur)

```
Data.lua      -- Codeur 3
Economy.lua   -- Codeur 1
Core.lua      -- Codeur 1
Bonus.lua     -- Codeur 3
UI.lua        -- Codeur 2
Minimap.lua   -- Codeur 2
Slash.lua     -- Codeur 3
```

Au chargement d'un fichier, seuls les fichiers **précédents** existent. Toute utilisation d'un module suivant se fait dans une fonction appelée plus tard, par exemple au callback `READY`.

| Fichier | Propriétaire | Module exposé |
|---|---|---|
| `SPEC.md`, `FlyAndForge.toc` | Orchestrateur | — |
| `Economy.lua`, `Core.lua`, `tests/test_economy.lua` | **Codeur 1** | `ns.Econ`, `ns.F` |
| `UI.lua`, `Minimap.lua` | **Codeur 2** | `ns.UI`, `ns.Minimap` |
| `Data.lua`, `Bonus.lua`, `Slash.lua` | **Codeur 3** | `ns.Data`, `ns.Bonus` |

---

## 2. SavedVariables : `FlyAndForgeDB` (initialisée par Core, voir §4)

```lua
FlyAndForgeDB = {
  version      = 1,
  gold         = 0,      -- or disponible
  totalGold    = 0,      -- or gagné depuis le dernier prestige (sert au calcul des éclats)
  lifetimeGold = 0,      -- or gagné depuis toujours
  buildings    = {},     -- [buildingId] = nombre possédé
  bossIndex    = 1,      -- n° du boss courant, 1..∞ (boucle sur Data.BOSSES avec un palier de difficulté)
  bossHP       = nil,    -- PV restants du boss courant ; nil = PV pleins
  bossKills    = 0,      -- boss tués depuis le dernier prestige
  shards       = 0,      -- Éclats des Titans (permanents)
  prestiges    = 0,
  clicks       = 0,
  lastSeen     = 0,      -- time() de la dernière sauvegarde
  stats = { taxiGold = 0, mountGold = 0, queueGold = 0, offlineGold = 0, clickGold = 0 },
  settings = {
    minimap = true, minimapAngle = 210,
    point = nil,            -- { point, relativePoint, x, y } position de la fenêtre
    shown = false,          -- fenêtre ouverte à la dernière déconnexion
    hideInCombat = true,
    floatingText = true,
    scale = 1,
    offlineCapHours = 8,
  },
}
```
Valeurs par défaut posées **une à une** (`if x == nil then x = défaut end`), comme RateMe : une ancienne sauvegarde ne doit jamais casser.

---

## 3. `Data.lua` — `ns.Data` (Codeur 3, pur)

Les noms de champs sont figés. Les valeurs numériques sont libres, mais doivent donner une progression agréable : premier bâtiment en moins d'une minute, premier prestige vers 1 à 2 h de jeu actif.

```lua
ns.Data = {
  BUILDINGS = {   -- tableau ordonné (ordre d'affichage), ~8 entrées
    { id = "peon", name = "Péon", desc = "Il travaille... travaille.", icon = "Interface\\Icons\\...",
      baseCost = 15, growth = 1.15, gps = 0.5 },
    -- mine, scierie, forge, taverne, écurie de griffons, atelier gobelin, sanctum arcanique...
  },
  BOSSES = {      -- tableau ordonné, ~10 boss iconiques (noms FR officiels)
    { id = "hogger", name = "Lardeur", icon = "Interface\\Icons\\...", hp = 100, reward = 50 },
  },
  BOSS_TIER_SCALE  = 10,    -- après le dernier boss, on repart au 1er avec PV et récompense ×10^palier
  BOSS_KILL_BONUS  = 0.05,  -- +5 % de production par boss tué (jusqu'au prestige)
  CLICK = { base = 1, gpsFraction = 0.05, bossMult = 2 },  -- clic = base + 5 % de la prod/s ; dégâts au boss ×2
  BONUS = { taxi = 3, mount = 1.5, queue = 2 },            -- multiplicateurs « temps mort »
  OFFLINE = { rate = 0.5 },                                -- hors-ligne : 50 % de la prod de base
  PRESTIGE = { minGold = 1e6, shardBonus = 0.02 },         -- éclats = floor(sqrt(totalGold / minGold)) ; +2 %/éclat
  TICK = 0.2,                                              -- secondes entre deux ticks
}
```
Les icônes doivent être des chemins `Interface\Icons\...` qui existent dans le client moderne : `INV_Misc_Coin_01`, `Trade_Mining`, `INV_Hammer_20`, `Ability_Mount_Gryphon_01`…

---

## 4. `Economy.lua` — `ns.Econ` (Codeur 1, pur)

Toutes les fonctions prennent `db` (la table `FlyAndForgeDB`) et lisent `ns.Data`. Les fonctions marquées **muté** modifient `db`.

```lua
Econ.BuildingDef(id)                  -> def | nil
Econ.BuildingCost(id, owned)          -> number   -- floor(baseCost * growth^owned)
Econ.BulkCost(id, owned, n)           -> number   -- somme de n achats
Econ.CanAfford(db, id, n)             -> bool
Econ.BaseGPS(db)                      -> number   -- Σ count * gps
Econ.PermanentMult(db)                -> number   -- (1 + shards*shardBonus) * (1 + bossKills*BOSS_KILL_BONUS)
Econ.GPS(db, bonusMult)               -> number   -- BaseGPS * PermanentMult * (bonusMult or 1)
Econ.ClickValue(db, bonusMult)        -> number   -- (CLICK.base*PermanentMult + GPS(db,1)*CLICK.gpsFraction) * (bonusMult or 1)
Econ.CurrentBoss(db)                  -> def, tier, maxHP, reward   -- tier = floor((bossIndex-1)/#BOSSES)
Econ.AddGold(db, amount, statKey)     -> nil      [muté] gold, totalGold, lifetimeGold ; + stats[statKey] si statKey
Econ.DamageBoss(db, amount)           -> killed(bool), reward, def   [muté] ; en cas de mort : bossKills+1, bossIndex+1, bossHP=nil, AddGold(reward)
                                                    -- un seul boss tué max par appel (le surplus est perdu)
Econ.Tick(db, dt, bonusMult)          -> gained, killed, reward, def  [muté] gold += GPS*dt, puis DamageBoss(gained)
Econ.Click(db, bonusMult)             -> value, killed, reward, def   [muté] clicks+1, AddGold(value,"clickGold"), DamageBoss(value*CLICK.bossMult)
Econ.Buy(db, id, n)                   -> ok(bool) [muté]
Econ.OfflineGain(db, seconds)         -> gold, effectiveSeconds   -- min(seconds, offlineCapHours*3600) * GPS(db,1) * OFFLINE.rate ; NE MUTE PAS
Econ.PrestigeShards(db)               -> number   -- éclats gagnés si on prestige maintenant
Econ.Prestige(db)                     -> gained (0 = refusé) [muté] remet à zéro gold, totalGold, buildings, bossIndex, bossHP, bossKills ; shards += gained ; prestiges+1
Econ.Format(n)                        -> string   -- "999", "1,23 K", "45,6 M", "7,89 Md", "1,00 B", "1,00 Bd", puis "1,00e18"
```

`tests/test_economy.lua` (Codeur 1) : un script Lua pur qui charge `Data.lua` et `Economy.lua` via `loadfile(path)("FlyAndForge", ns)`, puis vérifie les formules avec `assert`. On le lance avec `lua tests/test_economy.lua` depuis le dossier de l'addon.

---

## 5. `Core.lua` — `ns.F` / `_G.FlyAndForge` (Codeur 1)

```lua
F.db                                  -- = FlyAndForgeDB après ADDON_LOADED
F:Print(msg)                          -- "|cffffcc33Fly & Forge|r: " .. msg dans DEFAULT_CHAT_FRAME
F:RegisterCallback(name, fn)          -- fn(...) ; plusieurs abonnés possibles
F:Fire(name, ...)                     -- appelle chaque abonné dans un pcall (une erreur d'UI ne casse pas le jeu)
F:Click()                             -> value, killed, reward, def
F:Buy(id, n)                          -> ok
F:Prestige()                          -> gained
F:HardReset()                         -- réinitialise tout sauf settings
F:GetBonusMult()                      -> mult, active   -- délègue à ns.Bonus:GetMultiplier() s'il existe, sinon 1, {}
```

**Événements WoW** : `ADDON_LOADED` (init de la DB et des défauts), `PLAYER_LOGIN`, `PLAYER_LOGOUT` (met à jour `lastSeen`).

**Au `PLAYER_LOGIN`** :
1. Si `lastSeen > 0` et `time() - lastSeen > 60` : calcule `Econ.OfflineGain`, applique `AddGold(gold, "offlineGold")`, puis `Fire("OFFLINE_GAIN", gold, effectiveSeconds)` si gold > 0.
2. Démarre `C_Timer.NewTicker(Data.TICK, ...)` : `Econ.Tick(db, dt, mult)`. Chaque or gagné pendant qu'un bonus est actif est ajouté **aussi** à `stats.taxiGold`, `mountGold` ou `queueGold`, selon les clés de `active`.
3. Met à jour `lastSeen = time()` toutes les 10 s.
4. `Fire("READY")`.

**Callbacks émis (figés)** :

| Nom | Arguments | Quand |
|---|---|---|
| `READY` | — | DB prête et monde chargé (PLAYER_LOGIN) |
| `TICK` | gained | à chaque tick |
| `GOLD_CHANGED` | gold | après un clic, un achat, un prestige ou un gain hors-ligne |
| `BUILDING_BOUGHT` | id, count | achat réussi |
| `BOSS_KILLED` | def, reward, tier | boss tué (tick ou clic) |
| `PRESTIGE` | gained, totalShards | prestige réussi |
| `OFFLINE_GAIN` | gold, seconds | au login |
| `BONUS_CHANGED` | mult, active | **émis par Bonus.lua** via `ns.F:Fire` |
| `RESET` | — | après HardReset |

---

## 6. `Bonus.lua` — `ns.Bonus` (Codeur 3)

```lua
Bonus:GetMultiplier()  -> mult, active   -- active = { taxi=true?, mount=true?, queue=true? } ; mult = produit des Data.BONUS actifs
Bonus:IsActive(key)    -> bool
Bonus:Debug()          -- affiche dans le chat l'état brut de chaque détection (pour /ff debug)
```
- **taxi** : `UnitOnTaxi("player")`.
- **mount** : `IsMounted()` et `GetUnitSpeed("player") > 0`, **et pas** sur un taxi (les deux s'excluent).
- **queue** : en file LFG (`GetLFGMode` ou `GetLFGQueueStats`, protégés) **ou** en file de BG (`GetBattlefieldStatus(i) == "queued"` pour i = 1..`GetMaxBattlefieldID()`, protégé). Se cumule avec taxi ou mount.
- Rafraîchissement : `C_Timer.NewTicker(1, ...)`, plus les événements `PLAYER_CONTROL_LOST`, `PLAYER_CONTROL_GAINED`, `PLAYER_MOUNT_DISPLAY_CHANGED`, `LFG_UPDATE`, `UPDATE_BATTLEFIELD_STATUS` (enregistrés au `PLAYER_LOGIN`, chacun dans un pcall au cas où l'événement n'existerait pas).
- Émet `ns.F:Fire("BONUS_CHANGED", mult, active)` **uniquement quand l'état change**.

## 7. `Slash.lua` (Codeur 3)

`/ff` et `/flyforge` (`SLASH_FLYANDFORGE1 = "/ff"`, `SLASH_FLYANDFORGE2 = "/flyforge"`) :

| Commande | Effet |
|---|---|
| *(vide)* | `ns.UI:Toggle()` |
| `help` | liste des commandes |
| `stats` | or total, or gagné en griffon/monture/file/hors-ligne/clics, boss tués, prestiges |
| `minimap` | bascule `settings.minimap`, puis `ns.Minimap:Update()` |
| `combat` | bascule `settings.hideInCombat` |
| `debug` | `ns.Bonus:Debug()` |
| `reset` | demande de taper `/ff reset confirm` ; `reset confirm` lance `ns.F:HardReset()` |

> `/idle` est volontairement évité (risque de conflit). `/ff` peut entrer en conflit avec un autre addon : `/flyforge` reste toujours valable.

---

## 8. `UI.lua` — `ns.UI` (Codeur 2)

```lua
UI:Toggle()  UI:Show()  UI:Hide()  UI:IsShown() -> bool
UI:Refresh()                         -- recalcule tous les textes (appelé au plus ~4×/s)
UI.ICON = "Interface\\Icons\\INV_Misc_Coin_02"   -- icône de l'addon (utilisée par Minimap.lua)
```
- Frame `FlyAndForgeFrame`, environ 440×560, **design flat sombre** dans l'esprit de RateMe (copie et adapte le thème « violet » ou « classic » de `RateMe\UI.lua` ; pas de dépendance à RateMe). Déplaçable, position dans `settings.point`, fermeture avec Échap (`tinsert(UISpecialFrames, "FlyAndForgeFrame")`), échelle `settings.scale`.
- **En-tête** : titre, or (`Econ.Format`), or/s avec le bonus courant, badges de bonus actifs (« ✈ Vent arrière ×3 », « 🐎 Monture ×1,5 », « ⏳ File ×2 » ; utiliser des icônes WoW, pas d'emoji).
- **Bouton de clic** : grosse icône (coffre ou minerai), petit effet d'enfoncement, texte flottant « +123 » qui monte et disparaît (si `settings.floatingText`). Appelle `ns.F:Click()`.
- **Boss** : icône, nom, palier, barre de PV (`Econ.CurrentBoss` + `db.bossHP`), message ou flash au `BOSS_KILLED`.
- **Liste des bâtiments** : une ligne par `Data.BUILDINGS` avec icône, nom, possédés, coût, prod. La ligne est grisée si on ne peut pas payer. Clic = acheter 1, Maj+clic = acheter 10. Info-bulle avec la description et la prod totale.
- **Pied** : bouton « Faveur des Titans » qui affiche les éclats gagnables, avec une confirmation (`StaticPopupDialogs["FLYANDFORGE_PRESTIGE"]`), et le total des éclats avec leur bonus.
- **Gain hors-ligne** : au callback `OFFLINE_GAIN`, petite fenêtre ou toast « Pendant ton absence (3 h 12) : +45,2 K po ».
- **Combat** : si `settings.hideInCombat`, cacher au `PLAYER_REGEN_DISABLED` et réafficher au `PLAYER_REGEN_ENABLED` si elle était ouverte. Ne jamais créer ou montrer de frame protégée en combat.
- Au `READY` : construit la fenêtre et la rouvre si `settings.shown`. `settings.shown` est mis à jour à chaque Show ou Hide.
- Abonnements : `TICK` (rafraîchissement limité), `GOLD_CHANGED`, `BUILDING_BOUGHT`, `BOSS_KILLED`, `PRESTIGE`, `BONUS_CHANGED`, `OFFLINE_GAIN`, `RESET`.

## 9. `Minimap.lua` — `ns.Minimap` (Codeur 2)

```lua
Minimap:Update()      -- crée si besoin ; montre ou cache selon settings.minimap ; positionne selon minimapAngle
```
- Même mécanique que `RateMe\Minimap.lua` (glisser autour de la minimap), avec l'icône `ns.UI.ICON`. Clic gauche : `ns.UI:Toggle()`. Info-bulle : or actuel, or/s, bonus actif.
- Définit la globale `function FlyAndForge_OnCompartmentClick() ns.UI:Toggle() end`.
- Appelle `Update()` au callback `READY`. **Attention** : la variable locale du module ne doit pas s'appeler `Minimap`, sinon elle masque la frame globale `Minimap`. Utiliser `local MM = {}` ; `ns.Minimap = MM`.

---

## 10. Définition de « fini »

- Chaque fichier se charge sans erreur (`/reload`), et aucune globale n'est créée hors de la liste du §0.
- Codeur 1 : `lua tests/test_economy.lua` passe (si un interpréteur Lua est installé ; sinon le test est écrit et relu).
- Chaque codeur termine par un court rapport : fichiers écrits, écarts éventuels avec la SPEC, points à tester en jeu.
