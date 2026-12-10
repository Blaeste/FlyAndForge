# Fly & Forge — SPEC V2 (interfaces figées)

Ce document **complète `SPEC.md`** et **le remplace là où ils diffèrent**. Lis les deux.
Les règles de `SPEC.md` §0 restent valables : Lua 5.1, `local ADDON, ns = ...`, aucune globale hors liste, textes en français, `Data.lua`/`Economy.lua`/`Loot.lua` purs (pas d'API WoW).

**Objectif de la V2** : remplacer le « spam clic » et les upgrades « +1 » par des moments de surprise et des choix.
- **Interactions** : mob rare errant dans la fenêtre, boss vivants (point faible + sorts à interrompre), sorts actifs à recharge, butin équipable.
- **Progression** : paliers de bâtiment, boutique d'améliorations avec synergies, arbre de talents (éclats de prestige), hauts faits.
- **Skins** : thème Alliance ou Horde selon la faction du perso ; noms et icônes de sorts, upgrades et bâtiments selon la faction **et** la classe.

La progression reste **commune au compte** (`FlyAndForgeDB`) : ta garnison te suit sur tous tes persos. Seul l'habillage change selon le perso connecté.

---

## 1. Fichiers et propriétaires

| Fichier | Propriétaire | Module |
|---|---|---|
| `SPEC.md`, `SPEC_V2.md`, `FlyAndForge.toc` | Orchestrateur | — |
| `Economy.lua`, `Core.lua`, **`Events.lua` (nouveau)**, `tests/test_economy.lua` | **Codeur 1** | `ns.Econ`, `ns.F`, `ns.Events` (interne) |
| `UI.lua`, `Minimap.lua` | **Codeur 2** | `ns.UI`, `ns.UI.Kit`, `ns.Minimap` |
| `Data.lua`, **`Loot.lua` (nouveau)**, **`Panels.lua` (nouveau)**, `Bonus.lua`, `Slash.lua` | **Codeur 3** | `ns.Data`, `ns.Loot`, `ns.Panels` |

**Ordre de chargement (`.toc`)** :
```
Data.lua  Loot.lua  Economy.lua  Core.lua  Events.lua  Bonus.lua  UI.lua  Panels.lua  Minimap.lua  Slash.lua
```
`Panels.lua` se charge **après** `UI.lua` : il appelle `ns.UI:RegisterTab(...)` dès son chargement, et c'est autorisé.

---

## 2. SavedVariables V2 (Core, migration douce)

`version = 2`. Ajouter, une à une avec `if x == nil`, sans toucher aux champs V1 :
```lua
upgrades     = {},   -- [upgradeId] = true          (remis à zéro au prestige)
talents      = {},   -- [talentId] = rang           (permanent)
shardsSpent  = 0,    -- éclats dépensés en talents  (éclats dispo = shards - shardsSpent)
items        = {},   -- sac : tableau d'objets (format §6), max Data.LOOT.bagSize
equipped     = {},   -- [slotId] = objet            (permanent, survit au prestige)
nextItemId   = 1,
achievements = {},   -- [achId] = true              (permanent)
spellReady   = {},   -- [spellId] = time() à partir duquel le sort est de nouveau prêt (survit au relog)
counters     = { raresCaught = 0, weakHits = 0, interrupts = 0, spellsCast = 0,
                 itemsLooted = 0, bossKillsTotal = 0 },        -- permanents, pour les hauts faits
settings.skin = "auto",   -- "auto" (faction du perso) | "alliance" | "horde" | "neutral"
settings.rareSound = true,
```
**Prestige V2** : remet aussi à zéro `upgrades`. Ne touche pas à `talents`, `shards*`, `items`, `equipped`, `achievements`, `counters`.
**Bonus d'éclats** : `PermanentMult` utilise le **total** `shards`, même ceux dépensés en talents. Les talents s'ajoutent par-dessus.

---

## 3. Data V2 (Codeur 3, pur) — nouveaux champs figés

```lua
-- Bâtiments : champ optionnel en plus
BUILDINGS[i].tierNames = { "Péon syndiqué", "Contremaître", ... }  -- un nom par entrée de TIERS

TIERS = { {count=10, mult=2}, {count=25, mult=2}, {count=50, mult=2},
          {count=100, mult=3}, {count=150, mult=3}, {count=200, mult=4} }

-- Effets : SEULS types autorisés (utilisés par UPGRADES, TALENTS, objets, hauts faits)
--  {type="gps",      mult=x}                         production globale ×x
--  {type="building", target=id, mult=x}              un bâtiment ×x
--  {type="synergy",  source=id, target=id, perUnit=p} target ×(1 + p × nombre de source)
--  {type="click",    mult=x}                         valeur du clic ×x
--  {type="clickGps", add=a}                          + a à CLICK.gpsFraction
--  {type="boss",     mult=x}                         dégâts aux boss ×x
--  {type="bonus",    target="taxi"|"mount"|"queue", add=a}   + a au multiplicateur temps mort
--  {type="rare",     reward=x, freq=y}               récompense des rares ×x, fréquence ×y (champs optionnels)
--  {type="offline",  rate=a, capHours=h}             + a au taux hors-ligne, + h heures de plafond
--  {type="spell",    cdMult=x, durMult=y}            recharge ×x, durée des buffs ×y
--  {type="weak",     mult=x}                         critique du point faible ×x

UPGRADES = {   -- ~30, ordre d'affichage
  { id="thorium_picks", name="Pioches en thorium", desc="...", icon="Interface\\Icons\\...",
    cost=5000, req={building="mine", count=10}, effect={type="building", target="mine", mult=2} },
}
-- req : nil | {building=id, count=n} | {bossKillsTotal=n} | {clicks=n} | {lifetimeGold=n}

BRANCHES = { {id="war", name="Guerre", icon=...}, {id="trade", name="Commerce", icon=...}, {id="travel", name="Voyage", icon=...} }
TALENTS = {   -- ~5 par branche
  { id="war_1", branch="war", row=1, name="...", desc="...", icon=..., maxRank=5, cost=1,
    req=nil | {talent="war_1", rank=3}, effect={type="click", mult=1.10} },
}
-- Au rang r : mult^r, add*r, perUnit*r. Coût d'un rang = cost éclats (constant).

SPELLS = {   -- 4 sorts, mécaniques figées par « kind »
  { id="heroism",    kind="gps",       mult=2,  duration=30, cooldown=600, unlock={bossKillsTotal=3},  name=..., icon=..., desc=... },
  { id="goldrain",   kind="instant",   gpsSeconds=120,       cooldown=900, unlock={bossKillsTotal=6},  ... },
  { id="bladestorm", kind="autoclick", cps=10, duration=10,  cooldown=300, unlock={bossKillsTotal=1},  ... },
  { id="focus",      kind="click",     mult=5,  duration=20, cooldown=480, unlock={bossKillsTotal=10}, ... },
}

RARE  = { intervalMin=90, intervalMax=240, duration=8 }
RARES = {   -- tirage pondéré par weight
  { id="golden_murloc", name="Murloc doré", icon=..., weight=40, reward={type="gold", gpsSeconds=600, min=200} },
  { id="goblin_thief",  name="Voleur gobelin", icon=..., weight=25, reward={type="frenzy", mult=7, duration=20} },
  { id="kobold_candle", name="Kobold à la bougie", icon=..., weight=25, reward={type="clickFrenzy", mult=10, duration=12} },
  { id="treasure_imp",  name="Diablotin du trésor", icon=..., weight=10, reward={type="loot", rarityMin=4} },
}

BOSS_MECH = { weakEveryMin=15, weakEveryMax=30, weakDuration=3, weakMult=10,
              castEveryMin=40, castEveryMax=80, castTime=4, healFraction=0.25, interruptGpsSeconds=15,
              casts = { {name="Boule de feu", icon=...}, {name="Soins rapides", icon=...}, ... } }

LOOT = {
  dropChance = 0.35, bagSize = 24,
  rarityWeights = { [2]=60, [3]=28, [4]=10, [5]=2 },   -- 2 vert, 3 bleu, 4 violet, 5 orange
  rarityPower   = { [2]=0.05, [3]=0.10, [4]=0.18, [5]=0.30 },
  tierPower     = 0.5,     -- puissance × (1 + tierPower × palier du boss)
  sellGpsSeconds = { [2]=30, [3]=60, [4]=180, [5]=600 },
  slots = { {id="weapon", name="Arme", stats={"click","boss"}}, {id="armor", name="Armure", stats={"gps"}},
            {id="trinket", name="Bijou", stats={"gps","rare"}}, {id="ring", name="Anneau", stats={"click","gps"}} },
  names = { weapon = { {name="Marteau de forge", icon=...}, ... }, armor = {...}, trinket = {...}, ring = {...} },
}

ACHIEVEMENTS = {   -- ~25
  { id="click_1k", name="Index musclé", desc="Cliquer 1 000 fois", icon=..., stat="clicks", value=1000, reward=0.01 },
}
-- stat : "clicks" "lifetimeGold" "bossKillsTotal" "prestiges" "raresCaught" "weakHits" "interrupts"
--        "spellsCast" "itemsLooted" "taxiGold" "mountGold" "queueGold" "offlineGold"
--        "upgrades" (nombre possédé) "talents" (rangs au total) "building:<id>" (nombre possédé)
-- reward : + reward à la production globale (additif entre hauts faits : ×(1 + Σ reward))

-- SKINS : habillage selon la faction et la classe (classFile WoW : "WARRIOR", "MAGE", ...)
SKINS = {
  faction = {
    Alliance = { theme = { accent={...}, header={...}, gold={...}, ... },   -- clés du thème = clés de UI.Kit.C
                 names = { ["building:peon"] = {name="Paysan", icon=...}, ["spell:heroism"] = {name="Héroïsme", icon=...}, ... } },
    Horde    = { theme = {...}, names = { ["spell:heroism"] = {name="Furie sanguinaire", icon=...}, ... } },
  },
  class = {
    MAGE    = { color={0.25,0.78,0.92}, names = { ["spell:goldrain"] = {name="Blizzard d'or", icon=...}, ["upgrade:..."] = {...} } },
    WARRIOR = { ... },  -- les 13 classes : WARRIOR PALADIN HUNTER ROGUE PRIEST DEATHKNIGHT SHAMAN MAGE WARLOCK MONK DRUID DEMONHUNTER EVOKER
  },
}
-- Clés de names : "<kind>:<id>" avec kind ∈ building, spell, upgrade, talent, rare, boss. Valeur : {name=?, icon=?, desc=?} (champs optionnels).
-- Priorité : classe > faction > définition de base. Au minimum : les 4 sorts pour chaque classe, et les bâtiments + Héroïsme pour chaque faction.
```

## 4. Economy V2 (Codeur 1, pur)

`eff` = table d'effets agrégés, calculée par `Econ.Effects(db)` à partir des upgrades, des talents (selon le rang), de l'équipement et des hauts faits :
```lua
eff = { gpsMult, clickMult, clickGps, bossMult, weakMult, rareReward, rareFreq,
        offlineRate, offlineCapHours, spellCd, spellDur,
        building = {[id]=mult}, synergy = { {source,target,perUnit}, ... }, bonus = {taxi=add, mount=add, queue=add} }
```
Les stats d'objets (`item.stats.gps/click/boss/rare`, fractions) s'additionnent entre objets, puis multiplient : `gpsMult × (1 + Σgps)`, etc.

Signatures **nouvelles ou modifiées** (le paramètre `eff` est optionnel : s'il manque, la fonction appelle `Econ.Effects(db)`) :
```lua
Econ.Effects(db)                       -> eff
Econ.BuildingTier(id, count)           -> tierIndex (0 = aucun), multCumulé, nom (tierNames ou nom de base), prochainSeuil|nil
Econ.BuildingGPS(db, id, eff)          -> number   -- count × gps × palier × eff.building × synergies
Econ.BaseGPS(db, eff)                  -> number
Econ.PermanentMult(db, eff)            -> number   -- éclats × boss tués × eff.gpsMult × hauts faits
Econ.GPS(db, mult, eff)                -> number   -- mult = temps mort × buffs (fourni par Core)
Econ.ClickValue(db, mult, eff)         -> number   -- inclut eff.clickMult, eff.clickGps
Econ.BonusMult(active, eff)            -> number   -- Π (Data.BONUS[k] + eff.bonus[k]) pour k actif
Econ.Tick(db, dt, mult, eff)           -> gained, killed, reward, def    -- dégâts boss = gained × eff.bossMult
Econ.Click(db, mult, eff, critMult)    -> value, killed, reward, def     -- critMult (défaut 1) multiplie valeur et dégâts
Econ.HealBoss(db, fraction)            -> nil [muté]
Econ.UpgradeState(db, id)              -> "owned" | "available" | "locked"
Econ.BuyUpgrade(db, id)                -> ok [muté]
Econ.AvailableShards(db)               -> number
Econ.CanLearnTalent(db, id)            -> ok, raison
Econ.LearnTalent(db, id)               -> ok [muté]
Econ.RespecTalents(db)                 -> remboursés [muté]
Econ.SpellUnlocked(db, id)             -> bool
Econ.Stat(db, key)                     -> number    -- clés du §3 ACHIEVEMENTS
Econ.CheckAchievements(db)             -> { id, ... } nouvellement obtenus [muté]
Econ.RareGold(db, reward, mult, eff)   -> number    -- max(min, gpsSeconds × GPS) × eff.rareReward
```
Les signatures V1 inchangées restent valables : `BuildingCost`, `BulkCost`, `CanAfford`, `Buy`, `CurrentBoss`, `AddGold`, `DamageBoss`, `OfflineGain` (utilise maintenant eff.offlineRate et eff.offlineCapHours), `PrestigeShards`, `Prestige`, `Format`.
**Achat en lot** : `Econ.Buy` doit signaler le passage d'un palier. Core compare `BuildingTier` avant et après l'achat, puis émet `TIER_REACHED`.

## 5. API publique `ns.F` V2 (Codeur 1 ; `Core.lua` + `Events.lua`, découpage interne libre)

L'UI et les Panels n'utilisent **que** ceci (plus `F.db`, `ns.Econ`, `ns.Data`, `ns.Loot`) :
```lua
-- V1 (inchangé) : F:Click() F:Buy(id,n) F:Prestige() F:HardReset() F:Print(msg) F:RegisterCallback F:Fire
F:GetBonusMult()          -> mult, active          -- inclut eff.bonus
F:GetEffects()            -> eff (en cache, recalculé à chaque changement)
F:GetMults()              -> gpsMultTotal, clickMultTotal   -- temps mort × buffs, pour l'affichage
F:BuyUpgrade(id)          -> ok
F:LearnTalent(id)         -> ok, raison
F:RespecTalents()         -> remboursés
F:EquipItem(uid)          -> ok            -- l'ancien objet retourne dans le sac
F:SellItem(uid)           -> gold
F:SellJunk(maxRarity)     -> count, gold   -- vend les objets du sac de rareté <= maxRarity
F:CastSpell(id)           -> ok, raison
F:GetSpellCooldown(id)    -> restant, total (secondes ; 0 si prêt)
F:GetBuffs()              -> { {id, name, icon, kind, mult, remaining, duration}, ... }
F:CatchRare(instId)       -> ok, texteRésultat
F:GetRare()               -> nil | {id, def, spawned, expires}       -- temps en GetTime()
F:HitWeakSpot()           -> value
F:GetWeakSpot()           -> nil | {x, y, expires}                   -- x, y ∈ [0,1] relatifs à l'icône du boss
F:Interrupt()             -> ok
F:GetBossCast()           -> nil | {name, icon, start, endTime}
F:Label(kind, def)        -> name, icon, desc   -- applique les SKINS (classe > faction > base)
F:GetSkin()               -> { faction="Alliance"|"Horde"|"Neutral", class="MAGE", classColor={r,g,b}, theme=table|nil }
F:DebugSpawn(what)        -- what = "rare" | "weak" | "cast" | "loot" (pour tester en jeu via /ff test)
```
**Règles de gameplay (Events)** :
- Rares, point faible et incantations n'apparaissent **que si la fenêtre est ouverte** (`ns.UI:IsShown()`) et **hors combat**.
- Rare : délai aléatoire entre `RARE.intervalMin` et `intervalMax`, divisé par `eff.rareFreq`, puis tirage pondéré dans `RARES`. Durée `RARE.duration`.
- Point faible : toutes les `weakEveryMin`..`Max` s, pendant `weakDuration` s. `HitWeakSpot` = `Econ.Click` avec `critMult = weakMult × eff.weakMult`.
- Incantation : toutes les `castEveryMin`..`Max` s. `Interrupt` réussi = or pour `interruptGpsSeconds` × GPS. Raté = `HealBoss(healFraction)`.
- Buffs : `kind` gps/click multiplient la production ou le clic ; autoclick appelle `Econ.Click` `cps` fois par seconde. Les durées sont × `eff.spellDur`, les recharges × `eff.spellCd`. `spellReady` est enregistré en `time()`.
- Butin : à chaque `BOSS_KILLED`, `ns.Loot.Roll` ; si le sac est plein, l'objet le plus faible est vendu automatiquement.
- Hauts faits : `Econ.CheckAchievements` après chaque événement qui change une stat (au plus 1 fois par seconde suffit).

**Nouveaux callbacks (figés)** :

| Nom | Arguments |
|---|---|
| `EFFECTS_CHANGED` | — |
| `UPGRADE_BOUGHT` | id |
| `TIER_REACHED` | buildingId, tierIndex, name |
| `TALENT_LEARNED` | id, rank |
| `TALENTS_RESET` | refunded |
| `ITEM_LOOTED` | item |
| `ITEM_EQUIPPED` | item, slotId, oldItem |
| `ITEM_SOLD` | item, gold |
| `ACHIEVEMENT` | def |
| `RARE_SPAWN` | inst |
| `RARE_CAUGHT` | inst, text, gold |
| `RARE_ESCAPED` | inst |
| `WEAKSPOT_SHOW` | spot |
| `WEAKSPOT_HIDE` | hit (bool) |
| `BOSS_CAST_START` | cast |
| `BOSS_CAST_END` | interrupted (bool), cast |
| `BUFF_START` | buff |
| `BUFF_END` | buff |
| `SPELL_CAST` | id |
| `SKIN_CHANGED` | skin |

## 6. `Loot.lua` — `ns.Loot` (Codeur 3, pur)

Format d'objet **figé** :
```lua
item = { uid=number, name=string, icon=path, slot="weapon"|"armor"|"trinket"|"ring",
         rarity=2..5, ilvl=number, stats={ gps=?, click=?, boss=?, rare=? } }   -- fractions : 0.12 = +12 %
```
```lua
Loot.Roll(db, bossDef, tier, rng, rarityMin) -> item | nil   -- rng() ∈ [0,1) (défaut math.random) ; utilise db.nextItemId [muté]
Loot.Force(db, tier, rarityMin, rng)         -> item         -- toujours un objet (rares « loot », /ff test loot)
Loot.Score(item)                             -> number       -- pour comparer deux objets
Loot.SellValue(db, item, eff)                -> gold         -- sellGpsSeconds[rarity] × GPS (min 10)
Loot.RarityColor(rarity)                     -> r, g, b, hex
Loot.Describe(item)                          -> { {text, r, g, b}, ... }   -- lignes d'info-bulle
```

## 7. `UI.lua` V2 — `ns.UI` + `ns.UI.Kit` (Codeur 2)

**Kit figé** (utilisé par `Panels.lua`). Expose les helpers qui existent déjà dans UI.lua :
```lua
UI.Kit.C                                   -- palette active (mêmes clés qu'aujourd'hui) ; modifiée en place quand le skin change
UI.Kit.Num(n)  UI.Kit.Mult(m)  UI.Kit.Duration(sec)
UI.Kit.Text(parent, size, colorKeyOrRGB, flags, layer) -> fontString
UI.Kit.Card(parent)                        -> frame (fond de carte + bordure 1 px)
UI.Kit.Icon(parent, size)                  -> frame avec .tex (recadrée) ; :SetBorderColor(r,g,b)
UI.Kit.Button(parent, w, h, label, style)  -> bouton ; style = "normal" | "accent" | "danger" ; :SetEnabledState(bool)
UI.Kit.Bar(parent, w, h, colorKey)         -> frame ; :SetProgress(0..1) ; .text
UI.Kit.Scroll(parent)                      -> scrollFrame, content  (molette)
UI.Kit.Tooltip(owner, lines)               -- lines : chaînes ou {text, r, g, b}
UI:Toast(text, icon, rgb)                  -- notification courte, empilable
UI:RegisterTab(id, label, build, refresh, order)   -- build(container) une fois ; refresh(container) au rafraîchissement si l'onglet est visible
UI:SelectTab(id)
```
**Fenêtre V2** (environ 480×680) :
- **Skin** : au `READY` et au `SKIN_CHANGED`, applique `F:GetSkin().theme` (Alliance bleu nuit et or, Horde rouge sombre et bronze, Neutre = thème actuel) dans `Kit.C`, puis rafraîchit. Petit blason de faction dans l'en-tête. La couleur de classe sert de deuxième accent (nom du perso, sorts).
- **En-tête** : comme avant, plus les **buffs actifs** en pilules avec leur temps restant.
- **Barre de sorts** : 4 boutons (icône et nom via `F:Label("spell", def)`), balayage de recharge (`CooldownFrameTemplate`), grisés et cadenassés tant que `Econ.SpellUnlocked` est faux, avec info-bulle de déblocage.
- **Boss vivant** : point faible = cible qui pulse sur l'icône du boss à (x, y), clic → `F:HitWeakSpot()`. Incantation = barre de cast sous les PV + bouton « Interrompre » → `F:Interrupt()`.
- **Mob rare** : bouton icône qui **traverse la fenêtre** (de gauche à droite en `duration` s, léger rebond, halo), clic → `F:CatchRare(inst.id)`, texte de résultat. Son si `settings.rareSound` (`PlaySound(SOUNDKIT.xxx)` protégé).
- **Onglets** sous la zone de jeu : « Garnison » (la liste actuelle, gérée par UI.lua) + les onglets enregistrés par Panels. Lignes de bâtiment V2 : nom du palier via `Econ.BuildingTier`, petite barre de progression vers le palier suivant (« 23/25 »), nom et icône via `F:Label("building", def)`.
- **Toasts** : `ACHIEVEMENT`, `ITEM_LOOTED` (couleur de rareté), `TIER_REACHED`, `RARE_ESCAPED`.

## 8. `Panels.lua` — `ns.Panels` (Codeur 3)

Enregistre 4 onglets via `ns.UI:RegisterTab`, en n'utilisant que `UI.Kit` pour le visuel :
1. **Boutique** (`"shop"`) : upgrades `available` (achetables en surbrillance) puis `locked` (condition affichée), `owned` repliés en bas. Clic = `F:BuyUpgrade`. Noms via `F:Label("upgrade", def)`.
2. **Talents** (`"talents"`) : 3 colonnes (branches), nœuds par rangée avec le rang `r/max`, éclats disponibles, bouton « Réinitialiser » avec confirmation. Clic = `F:LearnTalent`.
3. **Équipement** (`"gear"`) : 4 emplacements équipés et une grille du sac (bordure couleur de rareté, info-bulle `Loot.Describe` avec comparaison à l'objet équipé). Clic = équiper, Maj+clic = vendre, bouton « Vendre les verts ».
4. **Hauts faits** (`"achievements"`) : grille, obtenus en couleur, autres grisés avec leur progression (`Econ.Stat`/value), bonus total affiché.

## 9. `Bonus.lua` et `Slash.lua` V2 (Codeur 3)

- `Bonus.lua` : **corrige** la détection de file : une annonce de groupe active (outil de recherche) **ne compte plus** comme une file. Seules les vraies files LFG/BG comptent.
- `Slash.lua` : ajoute `/ff test rare|weak|cast|loot` → `ns.F:DebugSpawn(what)`, et `/ff skin auto|alliance|horde|neutral` → `settings.skin`, puis `ns.F:Fire("SKIN_CHANGED", ns.F:GetSkin())`.

## 10. Équilibrage (Codeur 3, avec simulation recommandée)

Garder : premier achat < 1 min, premier prestige vers 1 h – 1 h 30. Le premier rare vers 2–4 min de jeu, et la première amélioration de boutique dans les 3 premières minutes.
Un rare « gold » doit valoir environ 10 min de production. Les paliers et la boutique doivent rendre le prestige **plus** tentant qu'en V1 (le reviewer avait noté qu'il l'était peu).
