# Fly & Forge — SPEC V4 : ressource de clic (mana / rage / énergie…) + nouveaux perks

Complète SPEC, SPEC_V2 et SPEC_V3, et les remplace là où ils diffèrent.

**Demande de l'utilisateur** : « mets un truc en plus, de la mana / rage / énergie pour les clics souris : ça t'en consomme, et du coup tu ne peux plus spammer à l'infini. Profite-en pour ajouter des perks dans la boutique, les talents et les objets. »

## 1. Principe

- Chaque clic **coûte de la ressource**. La ressource **se régénère** avec le temps. Vide = clic impossible : le bouton se grise, avec un petit message (« Pas assez de rage ») et un son discret.
- Le nom et la couleur dépendent de la **classe** du perso (habillage uniquement, même mécanique pour tous) :
  - Mana (bleu) : MAGE, PRIEST, WARLOCK, PALADIN, SHAMAN, EVOKER, DRUID
  - Rage (rouge) : WARRIOR
  - Énergie (jaune) : ROGUE, MONK
  - Focalisation (orange) : HUNTER
  - Puissance runique (cyan) : DEATHKNIGHT
  - Fureur (violet) : DEMONHUNTER
- **Gratuit** : les clics sur le point faible (c'est déjà une récompense de réactivité), les clics automatiques de Lame-tempête, et l'attrape des rares.
- La ressource n'est **pas** sauvegardée : elle est pleine à la connexion.

## 2. Data V4 (Codeur 3, pur)

```lua
RESOURCE = { max = 100, regen = 8, clickCost = 5 }   -- valeurs de départ : 20 clics d'affilée, puis environ 1,6 clic/s soutenu
RESOURCE_SKINS = {   -- par classFile ; "default" en repli
  default = { name = "Mana", color = {0.20, 0.45, 1.00} },
  WARRIOR = { name = "Rage", color = {0.90, 0.15, 0.15} },
  -- ... toutes les classes du §1
}
```
**Nouveaux types d'effets** (s'ajoutent à la liste figée de SPEC_V2 §3) :
```lua
{type="resource", max=a, regen=r, cost=m}   -- + a au max, + r/s de régén, coût du clic × m (champs optionnels)
{type="crit",     chance=c, mult=x}         -- + c de chance de critique au clic (0.05 = 5 %), + x au multiplicateur de critique (base ×2)
{type="mobGold",  mult=x}                   -- or des mobs × x
{type="bossTimer", add=s}                   -- + s secondes au chrono du boss
{type="loot",     chance=x, rarity=y}       -- chance de butin × x ; décale le tirage de rareté (y > 1 = meilleur)
```
**Nouvelles stats d'objet** : en plus de gps, click, boss et rare, les objets peuvent avoir `regen` (régén en +%), `crit` (chance en +), `mobGold` (+%). Ajoute-les aux `LOOT.slots[].stats` de façon sensée (par exemple bijou : regen ; arme : crit ; anneau : mobGold) et à `Loot.Describe`.

**Nouveaux perks** (~20 au total, à placer intelligemment dans la courbe) :
- **Boutique** : environ 8 à 10 nouvelles améliorations. Ressource (max, régén, coût), critique, or des mobs, chrono du boss, butin.
- **Talents** : environ 1 à 2 talents de plus par branche, avec des effets nouveaux. Guerre : critique et coût du clic. Commerce : or des mobs et butin. Voyage : régén et chrono. Les arbres doivent tenir dans l'onglet Talents (qui défile).
- **Objets** : les nouvelles stats ci-dessus.
- Noms de classe dans `SKINS.class[...].names` pour les nouveaux perks liés à la ressource si c'est amusant (« Concentration du chasseur », « Rage contenue »…), en option.
- Équilibrage : refais la simulation (pessimiste comme en V3.1). Le clic limité réduit le revenu en jeu actif : compense si besoin pour garder les cibles V3.1 (aucun mur sur 2 h, 3 éclats vers 1 h – 1 h 30).

## 3. Economy et Core V4 (Codeur 1)

`eff` gagne : `resMax`, `resRegen`, `resCostMult`, `critChance`, `critMult`, `mobGoldMult`, `bossTimerAdd`, `lootChanceMult`, `lootRarity`. Les stats d'objet `regen` (+% de régén), `crit` (+chance) et `mobGold` (+%) s'y ajoutent.
```lua
Econ.ResourceStats(db, eff)   -> max, regenParSeconde, coûtParClic       -- pur
Econ.RollCrit(eff, rng)       -> critMult (1 si pas de critique)          -- pur, rng() ∈ [0,1)
```
Core :
```lua
F:GetResource()   -> { cur, max, regen, cost, name, color }   -- name et color via RESOURCE_SKINS + classe du perso
F:Click()         -> value, killed, reward, def, mobKills  OU  nil, "noresource"
                     -- consomme `cost` ; applique Econ.RollCrit (le critique s'ajoute au critMult existant du point faible s'il y en a un)
```
- Régénération dans le tick (au prorata de dt), plafonnée à max. Ressource pleine au login et au READY.
- Point faible, Lame-tempête et rares : pas de coût.
- `BOSS_FIGHT.timer + eff.bossTimerAdd` pour le chrono. `eff.mobGoldMult` appliqué à l'or des mobs. `eff.lootChanceMult` et `lootRarity` passés à `Loot.Roll` (paramètre optionnel ajouté à la fin : `Loot.Roll(db, bossDef, tier, rng, rarityMin, lootMods)`, avec `lootMods = {chance=x, rarity=y}`).

**Callbacks V4** :

| Nom | Arguments |
|---|---|
| `RESOURCE_CHANGED` | cur, max (au plus ~10 par seconde) |
| `RESOURCE_EMPTY` | — (clic refusé ; au plus 1 toutes les 0,5 s) |
| `CLICK_CRIT` | value, critMult |

## 4. UI V4 (Codeur 2)

- **Barre de ressource** fine, sous ou dans la carte du bouton de clic : couleur et nom de la ressource de la classe, `cur / max`. Petite animation quand elle remonte pleine.
- Bouton de clic **grisé et désaturé** quand `cur < cost`. Au clic refusé : petit tremblement et texte flottant gris « Pas assez de <ressource> ».
- Critique au clic : pop plus gros, doré, « CRITIQUE ! » (même style que le point faible).
- Dans les deux styles (moderne et wow). Garde la mise en page compacte et redimensionnable.
- `Sound.lua` : `RESOURCE_EMPTY` → petit son d'erreur discret (catégorie clics, limité) ; `CLICK_CRIT` → son de critique.

## 4 bis. Plus d'emplacements et de types d'objets (demande ajoutée par l'utilisateur)

**Emplacements** (V2 : weapon, armor, trinket, ring) → **12 emplacements façon fiche de perso WoW** :
`head` Tête, `neck` Cou, `shoulder` Épaules, `back` Dos, `chest` Torse, `wrist` Poignets, `hands` Mains, `waist` Taille, `legs` Jambes, `feet` Pieds, `ring` Doigt, `trinket` Bijou, `weapon` Arme principale, `offhand` Main gauche.
(14 ids au total. `armor` (V2) est converti en `chest` : la conversion se fait dans le moteur au chargement, voir plus bas.)
Chaque emplacement a ses stats favorites (`LOOT.slots[].stats`, au moins 2 parmi gps, click, boss, rare, regen, crit, mobGold) et 3 à 5 noms d'objets à la WoW avec de vraies icônes `Interface\Icons\...`.

**Types d'objets : les SETS** (comme les sets de tier) :
```lua
LOOT.sets = {
  { id="forgeron", name="Panoplie du Maître-forgeron", slots={"head","shoulder","chest","hands","legs"},
    bonus = { [2] = {type="gps", mult=1.10}, [4] = {type="resource", regen=4} } },   -- effets : types figés
  -- 4 à 6 sets, liés à des zones ou boss (champ optionnel zone=n : ne tombe qu'à partir de cette zone)
}
LOOT.setChance = 0.15    -- chance qu'un objet tiré soit une pièce de set (si l'emplacement tiré appartient à un set éligible)
```
- Format d'objet : champ optionnel `set = "forgeron"`. Les pièces de set sont au moins bleues (rareté ≥ 3).
- `Loot.Describe` affiche le nom du set en vert, le nombre de pièces équipées (`n/5`) et les bonus, actifs en vert et inactifs en gris.
- `Loot.SetBonuses(equipped) -> { effet, ... }` (pur, Codeur 3) : liste des effets de set actifs. **Codeur 1** : `Econ.Effects` ajoute ces effets à `eff`.
- **Migration (Codeur 1)** : au chargement, un objet équipé ou dans le sac avec `slot == "armor"` passe en `"chest"`.
- **Panels (Codeur 3)** : l'onglet Équipement affiche les 14 emplacements en grille compacte façon fiche de perso (2 colonnes de part et d'autre, ou grille de 7×2 selon la largeur, et ça suit le resize), puis le sac. Les sets actifs sont listés sous les emplacements (une ligne par set, `nom n/5`).

## 4 ter. V4.2 : courbe de fin de partie (retour en jeu : « en late game c'est facile, je fais le boss en 2 min », zone 25)

Formule des PV des mobs **étendue** (Codeur 1, `Econ.MobHP`) ; `BossHP` en hérite puisqu'il en dépend :
```
zoneOf(L) = floor(L / ZONE_SIZE) + 1
mobHP(L)  = MOB.baseHP × MOB.hpGrowth ^ L × (MOB.lateGrowth or 1) ^ max(0, zoneOf(L) − (MOB.lateStart or huge))
```
- `MOB.lateStart` (zone où l'accélération commence) et `MOB.lateGrowth` (multiplicateur de PV en plus par zone au-delà) : nouveaux champs optionnels de Data (Codeur 3). Absents = aucun changement.
- L'or des mobs suit (`mobGold = mobHP × goldFactor`), donc le farm rapporte plus là où c'est plus dur.
- But de design : en fin de partie, la progression **ralentit nettement** pour que le prestige devienne le bon choix (c'est la boucle classique d'un idle game), mais sans mur dur : il reste toujours possible d'avancer en farmant.

## 4 quater. V4.2 : épuisement (« si on fait l'erreur de vider la ressource à 0, il faut être puni, genre 3 s avant la régén »)

- Quand un clic payant fait tomber la ressource **sous le coût d'un clic** (on ne peut plus cliquer), la ressource est **épuisée** : la régénération est **bloquée pendant `RESOURCE.exhaustDelay` secondes** (défaut 3), puis reprend normalement.
- `RESOURCE.exhaustDelay = 3` dans Data (Codeur 3). Si le champ est absent, Core utilise 3. Le nouveau champ d'effet optionnel `{type="resource", exhaust=-0.5}` (secondes, additif, avec un plancher à 0,5 s) permettra plus tard un perk qui réduit la punition.
- Core (Codeur 1) : `F:GetResource()` ajoute `exhaustedUntil` (GetTime, ou nil) et `exhausted` (bool). Nouveau callback **`RESOURCE_EXHAUSTED`** (duration), émis une fois à l'entrée en épuisement. RESOURCE_CHANGED reprend à la fin. Les clics gratuits (point faible, Lame-tempête, rares) ne déclenchent pas d'épuisement et restent possibles pendant.
- UI (Codeur 2) : pendant l'épuisement, la barre devient grise ou rouge sombre, avec un petit compte à rebours (« Épuisé 2,4 s ») et un léger clignotement. Texte flottant « Épuisé ! » à l'entrée. Sound : un son d'épuisement (catégorie clics, important = non).

## 5. Panels V4 (Codeur 3)

- L'onglet Talents doit accueillir les talents supplémentaires (il défile déjà).
- Les info-bulles et descriptions affichent correctement les nouveaux effets et les nouvelles stats d'objet (via `Loot.Describe` et les `desc` des perks).
