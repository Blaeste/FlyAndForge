# Fly & Forge — SPEC V3 : zones, mobs lambda, boss à chrono, nouveau scaling

Ce document complète `SPEC.md` + `SPEC_V2.md` et **les remplace là où ils diffèrent**.

**Retour de l'utilisateur en jeu (V2)** : le scaling des boss est trop violent. Un boss à 488 M de PV contre des clics à 3 420, c'est un mur.
Il veut des **mobs lambda**, avec **un boss tous les 100 mobs**.

## 1. Le principe

- Le jeu est découpé en **zones**. Une zone = **100 mobs lambda**, puis **1 boss**.
- Les mobs rapportent de l'or à chaque kill. Leurs PV montent **doucement, mob après mob** (environ +2 à 4 % par mob), en continu sur tout le jeu. Le joueur n'est jamais bloqué : plus il farme, plus il se renforce.
- Au 100e mob, le **boss** apparaît (si `settings.autoBoss`) avec un **chrono de 30 s**.
  - Tué à temps : zone suivante, mobs de nouveau à 0/100, butin, `BOSS_KILLED`.
  - Chrono écoulé : **échec**. Retour aux mobs de la zone (compteur bloqué à 100/100, on farme au niveau du 100e mob). Un bouton **« Défier le boss »** relance le combat quand le joueur veut.
- Les PV du boss sont dérivés des PV des mobs de sa zone, et non d'une table fixe. Le boss reste donc à la hauteur de ce que le joueur vient de gagner.
- Après le dernier boss de `BOSSES`, on reboucle (zones et boss) avec le palier `tier + 1`. La courbe continue sans rupture, puisque les PV dépendent du niveau global.

## 2. Formules (figées)

Niveau global d'un mob : `L = (zone - 1) × ZONE_SIZE + min(mobKills, ZONE_SIZE - 1)`
```
mobHP(L)       = MOB.baseHP × MOB.hpGrowth ^ L
mobGold(L)     = mobHP(L) × MOB.goldFactor
bossHP(zone)   = mobHP((zone - 1) × ZONE_SIZE + ZONE_SIZE - 1) × BOSS_FIGHT.hpMult × (bossDef.hpMult or 1)
bossGold(zone) = bossHP(zone) × BOSS_FIGHT.goldFactor
boss de la zone   = BOSSES[(zone - 1) % #BOSSES + 1]
mobs de la zone   = ZONES[(zone - 1) % #ZONES + 1]
tier              = floor((zone - 1) / #BOSSES)
```
Dégâts : inchangés (production passive = dégâts × eff.bossMult ; clic = valeur × CLICK.bossMult × eff.bossMult ; point faible = critique). Les rares, le point faible et les sorts marchent sur les mobs **et** sur le boss ; les **incantations** n'existent que contre le boss.
**Surplus de dégâts** : contre les mobs, le surplus passe au mob suivant, avec au plus `MOB.maxKillsPerHit` (par défaut 10) kills par appel. Contre le boss, pas de surplus.

## 3. Data V3 (Codeur 3, pur)

```lua
ZONE_SIZE = 100
MOB        = { baseHP = ?, hpGrowth = ?, goldFactor = ?, maxKillsPerHit = 10 }
BOSS_FIGHT = { timer = 30, hpMult = ?, goldFactor = ? }
ZONES = {   -- une par boss de BOSSES, même ordre ; noms FR officiels
  { id = "elwynn", name = "Forêt d'Elwynn", mobs = {
      { name = "Loup des bois", icon = "Interface\\Icons\\..." }, { name = "Kobold mineur", icon = ... }, ... } },  -- 4 à 6 mobs par zone
}
BOSSES[i].hpMult = ? -- optionnel, petite variation par boss (0.8 .. 1.5)
-- BOSSES[i].hp / .reward et BOSS_TIER_SCALE : plus utilisés (on peut les laisser, ignorés)
-- Nouvelle stat de haut fait : "mobKills" (ajouter 2 à 3 hauts faits dessus)
```
**Cible d'équilibrage** (simulation Python obligatoire, résumée en commentaire en tête de Data.lua) :
- Mob « dans la courbe » (joueur qui achète ce qu'il peut) : environ 1 à 3 clics, ou 0,5 à 2 s de production passive.
- Boss dans la courbe : tué en **10 à 25 s** sur 30 en cliquant normalement (1 à 2 clics/s). Si on vient d'échouer, 1 à 3 min de farm doivent suffire pour réussir.
- Zone 1 en environ 2 min, puis 3 à 6 min par zone dans la première heure.
- Premier prestige toujours vers 1 h – 1 h 30 (ajuste `PRESTIGE.minGold`). Première amélioration de boutique < 3 min.
- L'or des mobs doit être une vraie source de revenus (environ 30 à 50 % du revenu en jeu actif) : farmer doit rapporter.

## 4. Economy et Core V3 (Codeur 1)

**DB** (`version = 3`, migration douce) : ajouter `zone = 1`, `mobKills = 0`, `fighting = "mob"` (ou `"boss"`), `enemyHP = nil` (PV restants de la cible ; nil = pleins), `counters.mobKills = 0`, `settings.autoBoss = true`.
**Migration v1/v2 → v3** : `zone = bossIndex` (les boss déjà tués restent acquis), `mobKills = 0`, `fighting = "mob"`, `enemyHP = nil`. `bossIndex` et `bossHP` deviennent inutilisés (on les garde, sans les lire).
**Au login** : si `fighting == "boss"`, repasser à `"mob"` avec `mobKills = ZONE_SIZE` (le chrono ne survit pas au relog).
**Prestige** : remet aussi `zone = 1`, `mobKills = 0`, `fighting = "mob"`, `enemyHP = nil`.

```lua
Econ.MobHP(L)  Econ.MobGold(L)  Econ.BossHP(zone)  Econ.BossGold(zone)
Econ.ZoneInfo(zone)          -> zoneDef, bossDef, tier
Econ.CurrentEnemy(db)        -> { kind="mob"|"boss", name, icon, def, zone, tier, level, maxHP, hp, reward }
                                -- pour un mob : name/icon tirés de ZONES (choix stable par numéro de mob, ex. (mobKills % #mobs) + 1)
Econ.DamageEnemy(db, amount) -> kills, gold, bossKilled(bool), enemyAvant   [muté]
                                -- remplace DamageBoss dans Tick/Click ; mobs : surplus jusqu'à maxKillsPerHit ;
                                -- or des mobs → AddGold(.., "mobGold") ; counters.mobKills += kills ;
                                -- au 100e mob : si fighting=="mob" et settings.autoBoss → NE démarre PAS le boss ici, renvoie l'info ; c'est Core qui démarre (chrono)
Econ.StartBoss(db)           -- fighting="boss", enemyHP=nil  [muté]
Econ.FailBoss(db)            -- fighting="mob", mobKills=ZONE_SIZE, enemyHP=nil  [muté]
-- boss tué (dans DamageEnemy) : zone+1, mobKills=0, fighting="mob", enemyHP=nil, bossKills+1, counters.bossKillsTotal+1, AddGold(bossGold)
Econ.Tick / Econ.Click       -> mêmes retours qu'en V2, mais `killed/reward/def` = boss tué uniquement ; ajouter en 5e retour `mobKills` (nombre de mobs tués par cet appel)
Econ.CurrentBoss(db)         -> conservé pour compatibilité : renvoie le boss de la zone courante (def, tier, BossHP(zone), BossGold(zone))
```
`stats.mobGold` est une nouvelle stat (ajoute-la aux défauts).

**API `ns.F` V3** :
```lua
F:GetEnemy()        -> enemy (CurrentEnemy) + champs : zoneName, mobKills, zoneSize, bossEnds (GetTime) | nil, canChallenge(bool)
F:ChallengeBoss()   -> ok        -- seulement si mobKills >= ZONE_SIZE et fighting=="mob"
```
**Chrono** : à `StartBoss`, `bossEnds = GetTime() + BOSS_FIGHT.timer`. Il est vérifié à chaque tick : s'il est dépassé, `Econ.FailBoss` puis le callback `BOSS_FAILED`. Le boss démarre automatiquement au 100e mob si `settings.autoBoss` ; sinon le joueur clique « Défier ».

**V3.1 : démarrage automatique du boss** (correctif du reviewer : en vol, fenêtre fermée, le boss partait seul, échouait faute de clics et bloquait la progression).
- Au 100e mob, avec `settings.autoBoss`, le boss ne démarre automatiquement que si :
  **(a)** le joueur regarde (`ns.UI:IsShown()` et hors combat), **ou**
  **(b)** la production passive suffit : `Econ.CanAutoWinBoss(db, mult, eff)`, c'est-à-dire `GPS(db, mult, eff) × eff.bossMult × BOSS_FIGHT.timer ≥ BossHP(zone) × 1.15` (`mult` = multiplicateur de production courant : temps mort × buffs).
  Sinon on reste en farm à 100/100 et l'or continue de tomber.
- Pendant ce farm, Core revérifie (a) et (b) **toutes les 5 s** et **à l'ouverture de la fenêtre**. Le boss démarre dès que l'une des deux est vraie.
- Après un échec, **20 s minimum** avant un nouveau lancement automatique (pas de boucle d'échecs). « Défier le boss » (`F:ChallengeBoss`) n'a pas ce délai.
- Le chrono d'un boss en cours continue même si la fenêtre se ferme (inchangé).
- `Econ.CanAutoWinBoss(db, mult, eff) -> bool` est pure ; `eff` est optionnel, comme partout.

**Nouveaux callbacks** :

| Nom | Arguments | Quand |
|---|---|---|
| `MOBS_KILLED` | count, gold | mobs tués par un tick ou un clic (un seul appel groupé, jamais un par mob) |
| `BOSS_CHALLENGE` | enemy, bossEnds | le boss commence |
| `BOSS_FAILED` | enemy | chrono écoulé |
| `ZONE_CHANGED` | zone, zoneName | après un boss tué |
`BOSS_KILLED` reste inchangé.

## 5. UI V3 (Codeur 2)

La carte « Boss » devient la carte **Ennemi** (via `F:GetEnemy()`) :
- En-tête : nom de la zone et numéro de zone (« Zone 4 · Ragnaros »), barre fine de progression des mobs `37 / 100`.
- Cible : icône, nom et barre de PV du mob ou du boss. Un mob tué → petit effet (disparition rapide, nouvel ennemi qui glisse), pop d'or discret (pas un toast).
- Boss : bordure ou halo rouge, **barre de chrono de 30 s** qui se vide (rouge en dessous de 10 s), et la barre de cast V2 en dessous.
- Farm après un échec : bouton **« Défier le boss »** (accent) bien visible quand `canChallenge`. Toast « Échec : le boss s'est enfui, farme et réessaie ! » au `BOSS_FAILED`.
- Toast au `ZONE_CHANGED` (« Nouvelle zone : Marais des Chagrins »).
- Le point faible marche sur les mobs comme sur le boss. La cible doit suivre l'icône de l'ennemi courant.

## 6. Slash V3 (Codeur 3)

`/ff boss` → `F:ChallengeBoss()`. `/ff autoboss` bascule `settings.autoBoss`.
