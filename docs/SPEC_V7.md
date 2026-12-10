# Fly & Forge — SPEC V7 : difficulté NG+ violente et affichée, mythiques plus raides, vrais modèles 3D, avatar +25 %

Complète SPEC à V6.1, et les remplace là où ils diffèrent.

**Retour de l'utilisateur** : « ça va beaucoup trop vite en new game + ; il faut un multiplicateur violent pour chaque +1, +2, +3, etc., avec un affichage clair du niveau de difficulté à côté du titre Fly & Forge. Tu n'as pas réussi à mettre le vrai modèle 3D du boss ? Agrandis aussi de 25 % la taille du perso 3D. »

**Sa sauvegarde** (30/11, 15 h 21, DB v5) : 2 prestiges (donc NG+2), zone 26 dans la 3e partie, zone max 54, 27 éclats, **clé mythique +51 (record +48), 17 courses dans les temps sur 19**, 107 boss tués. Le journal `FlyAndForgeLog` est absent : `Telemetry.lua` n'a pas été chargé, faute de reconnexion complète.

## 1. Niveau de difficulté NG+ (Codeur 1 pour la formule, Codeur 3 pour les valeurs)
- **Niveau NG** = `db.prestiges − db.ngBaseAtAscension`. Il **revient à 0 à chaque Ascension** : nouveau champ `ngBaseAtAscension = prestiges` au moment de l'Ascension, 0 par défaut. Sa sauvegarde est donc en **NG+2**.
- Données (Codeur 3) : `NG = { hpMult = ?, bossHpMult = ?, goldExp = 0.5, mythicHpMult = ? }`. Exemples de départ : hpMult = 6 (PV ×6 par niveau NG), bossHpMult = 1 (les boss héritent déjà des PV des mobs), mythicHpMult = 3.
- Formules (Codeur 1, `Econ`) :
  - `Econ.NGLevel(db)` → entier ≥ 0.
  - `Econ.MobHP` : × `NG.hpMult ^ ng` (les boss en héritent).
  - **L'or des mobs ne suit PAS complètement** : `mobGold = (mobHP sans NG) × goldFactor × NG.hpMult ^ (ng × goldExp)`. Sinon, des mobs plus durs rapporteraient d'autant plus d'or et la difficulté s'annulerait.
  - Mythiques : × `NG.mythicHpMult ^ ng` sur les PV des mobs et du boss mythiques.
- Prestige : l'aperçu du bouton prévient « Le prochain cycle sera en NG+3 (PV ×6) ».
- Les éclats gagnés ne changent pas. Optionnel (Codeur 3, si l'équilibrage le demande) : `NG.shardBonus` = +x % d'éclats par niveau NG, pour récompenser la difficulté.

## 2. Badge de difficulté (Codeur 2)
- **À côté du titre « Fly & Forge »** dans l'en-tête : un badge très lisible « **NG+2** », de couleur croissante (0 = gris « Normal », 1 = vert, 2 = bleu, 3 = violet, 4 = orange, 5 et plus = rouge qui pulse). Info-bulle : « Nouvelle partie +2 : PV des ennemis ×36. Revient à 0 à l'Ascension. »
- Accès : `F:GetNG()` → `{ level, hpMult (total), mythicMult (total), color }` (Codeur 1).
- Toast au début d'un nouveau cycle (après un prestige) : « Nouvelle partie +3 : les ennemis sont 6 fois plus résistants ».

## 3. Mythiques plus raides (Codeur 3)
- `MYTHIC.hpPerLevel = 1.15` est beaucoup trop faible (clé +51). Cible : environ +1 par course, des échecs dès +8 à +12 pour un joueur au niveau de cette sauvegarde, un mur doux vers +15 à +20. Leviers : hpPerLevel (probablement 1,35 à 1,5), seuils d'`upgrade` plus serrés, chrono, affixes.
- **Sa clé +51 et son record +48 sont absurdes avec la nouvelle courbe**, et il va faire un reset. Rien de spécial à prévoir, mais propose (Codeur 1) une migration v6 → v7 qui ramène `mythic.key` à `min(key, 15)`, au cas où il ne ferait pas le reset.

## 4. Vrais modèles 3D des boss (Codeur 3 pour les ids, Codeur 2 pour le chargement)
- Codeur 3 : ajoute un **`displayId`** (CreatureDisplayID) à chaque boss de zone et de donjon. Il peut y en avoir plusieurs, `displayIds = {a, b}`, à essayer dans l'ordre. N'indique que les ids dont tu es raisonnablement sûr (connaissance de Wowhead, wago.tools). Garde les `npcId`.
- Codeur 2 : chargement robuste dans la fenêtre de boss :
  1. Essaie chaque `displayId` avec `SetDisplayInfo`, puis vérifie au bout d'environ 0,3 s que `GetModelFileID()` n'est pas nul.
  2. Sinon, `SetCreature(npcId)`, et **réessaie jusqu'à 3 fois à 0,6 s d'intervalle**. Le premier appel déclenche souvent la requête de cache de la créature, et les suivants réussissent.
  3. En dernier recours, l'icône.
  4. Ajoute un `/ff debug model` (via Slash, Codeur 3) qui affiche dans le chat, pour le boss courant, quelle méthode a marché et l'id de fichier du modèle, pour qu'on sache quoi corriger.
- Cadrage : `SetPortraitZoom(0)`, `SetCamDistanceScale` pour voir tout le boss, légère rotation.

## 4 bis. Plafond des bâtiments (validé par l'utilisateur : « une fois au max (200), on peut encore upgrade : il faudrait l'enlever pour obliger à faire un NG+ »)
- Data (Codeur 3) : `BUILDING_CAP = 200`. Nouveau type d'effet `{type="cap", add=n}` (le plafond des bâtiments monte de n). Ajoute 2 reliques d'Ascension, « +25 » puis « +50 » (la 2e demande la 1re), et des paliers `TIERS` au-delà de 200 (225 ×2, 250 ×2) pour que le plafond relevé rapporte.
- Economy et Core (Codeur 1) : `Econ.BuildingCap(db, eff)` = BUILDING_CAP + eff.capAdd. `Econ.Buy`, `BulkCost`, `CanAfford` et l'achat auto plafonnent (un achat de 10 à 195 n'en achète que 5). `Econ.AllBuildingsMaxed(db, eff)` → bool. Callback `BUILDINGS_MAXED` émis une fois quand tous les bâtiments atteignent le plafond (de nouveau seulement après un prestige ou une hausse du plafond). Si `Data.BUILDING_CAP` est absent : pas de plafond (comportement actuel).
- UI (Codeur 2) : une ligne au plafond affiche « MAX » en doré, sans coût ni bouton d'achat (info-bulle : « Plafond atteint (200). Les reliques d'Ascension peuvent le relever »). Au `BUILDINGS_MAXED` : toast et lueur sur le bouton de prestige (« Ta garnison est au maximum : la Faveur des Titans t'attend »).

### 4 ter. Plafonds par étapes (ajout de l'utilisateur : « voire même avant : bloquer à 50 → upgrade 100 → talent 150 → 200 → Ascension 200+ »)
- `BUILDING_CAP = 50` (et non plus 200). Le plafond monte par étapes, toujours via l'effet `{type="cap", add=n}`, global pour tous les bâtiments :
  - **50 → 100** : une **amélioration de boutique** (« Plans d'agrandissement », chère, placée pour que le plafond de 50 se fasse sentir vers les zones 8 à 12). Elle est remise à zéro au prestige comme les autres (sauf avec la relique keepUpgrades).
  - **100 → 150** : un **talent** (rang 1), par exemple dans Commerce.
  - **150 → 200** : un **2e talent** plus profond dans l'arbre (ou le rang 2 du même ; au choix du Codeur 3 selon l'arbre).
  - **200+** : les **reliques d'Ascension** (+25, +50), comme au §4 bis.
- Conséquence voulue : la 1re partie plafonne à 100. Le 1er prestige devient donc naturel, et les talents de plafond deviennent une priorité.
- Data (Codeur 3) : `CAP_STEPS = { {cap=50, hint="Boutique : « Plans d'agrandissement »"}, {cap=100, hint="Talent : « … »"}, {cap=150, hint="Talent : « … »"}, {cap=200, hint="Reliques d'Ascension"} }`. L'UI affiche le `hint` de l'étape qui correspond au plafond actuel. Rééquilibrage : tiens compte des plafonds dans la simulation (production des fins de partie, moment du 1er prestige).
- UI (Codeur 2) : l'info-bulle « MAX » affiche le plafond actuel et le hint de l'étape suivante (« Plafond 50. Pour aller à 100 : Boutique, « Plans d'agrandissement » »). La relique ou le talent qui relève le plafond peut avoir un petit badge « Plafond » dans son info-bulle (Codeur 3, via `desc`).
- Moteur (Codeur 1) : rien de nouveau (`BuildingCap = BUILDING_CAP + eff.capAdd`), mais BUILDINGS_MAXED doit pouvoir se déclencher à chaque étape.

## 4 quater. Deux colonnes d'améliorations : Garnison (passif) et Personnage (actif)
Demande de l'utilisateur : « il faudrait deux colonnes pour les améliorations : une sur le passif or (paysan, etc.) et l'autre perso, au clic, mana, sort, crit, etc. »
- **Nouvelles améliorations à niveaux « Personnage »**, achetées avec de l'or, comme les bâtiments. Data (Codeur 3) :
  `PERSONAL = { { id="pers_power", name="Puissance", icon=..., desc="+X % de dégâts au clic par niveau", baseCost=..., growth=1.15..1.25, effect={type="click", mult=1.08}, maxLevel=nil|n }, ... }`
  Environ 6 lignes : puissance du clic, réserve de ressource (resource max), régénération (resource regen), chance de critique (crit chance), puissance des sorts (spell durMult/cdMult), précision ou points faibles (weak mult). Les types d'effets restent ceux de la liste figée, avec le rang = niveau (mult^niveau, add×niveau, comme les talents). Pas de plafond par étapes (c'est réservé aux bâtiments), mais un `maxLevel` est possible pour les effets qui doivent plafonner (critique, coût). **Remis à zéro au prestige**, comme les bâtiments.
- Moteur (Codeur 1) : `db.personal = { [id] = niveau }` (migration douce, remis à zéro au prestige), `Econ.PersonalCost(id, level)`, `Econ.BuyPersonal(db, id, n)` → ok (avec CanAfford et maxLevel), inclus dans `Econ.Effects`, `F:BuyPersonal(id, n)`, callback `PERSONAL_BOUGHT(id, level)`. L'achat auto (relique) ne touche **pas** aux améliorations Personnage. Journal : `buy` avec kind = "personal".
- UI (Codeur 2) : l'onglet **Garnison** passe en **deux colonnes** côte à côte : à gauche « Garnison » (bâtiments, or passif, comme aujourd'hui), à droite « Personnage » (les lignes PERSONAL : icône, nom, niveau, effet actuel, coût, achat 1, ou 10 avec Maj). Lignes compactes et défilement par colonne. Quand la fenêtre est trop étroite pour deux colonnes lisibles (< ~420 px de contenu), bascule possible en sous-onglets « Garnison | Personnage » en haut de l'onglet. Ça suit le resize.
- Panels (Codeur 3) : l'onglet **Boutique** classe aussi ses améliorations en deux colonnes (ou deux sections) : **Passif** (gps, building, synergy, mobGold, offline, bonus, cap) et **Personnage** (click, clickGps, crit, resource, spell, weak, boss, rare, loot, bossTimer). Le classement se déduit de `effect.type`.

## 4 quinquies. Collections : sélection claire et emplacements actifs qui comptent
Demande de l'utilisateur : « la sélection dans la collection n'est pas évidente, peut-être ajouter un cadre actif ? On peut avoir un de chaque type ? Peut-être 2, avec une amélioration d'Ascension ? »
- **Bonus à deux niveaux** (Codeur 3, Data) : chaque monture et chaque mascotte garde `bonus` (petit, appliqué dès qu'il est possédé) et gagne **`activeBonus`** (nettement plus fort, environ ×3 à ×5 le bonus possédé, appliqué seulement quand l'élément est **actif**). Le choix de l'actif devient ainsi un vrai choix de build. Les titres restent cosmétiques plus leur petit bonus possédé (1 seul titre actif, affiché).
- **Emplacements actifs** : 1 monture et 1 mascotte au départ. Nouveau type d'effet `{type="slots", kind="mount"|"pet", add=1}`, et 1 ou 2 **reliques d'Ascension** qui donnent la 2e monture et la 2e mascotte actives (Codeur 3).
- Moteur (Codeur 1) : `db.active = { mount = {id, ...}, pet = {id, ...}, title = id }` (migration : l'ancien id unique devient une liste à 1 élément). `Econ.ActiveSlots(db, eff, kind)` → max. `F:SetActive(kind, id)` **bascule** : retire l'élément s'il est actif, sinon l'ajoute ; si c'est plein, remplace le plus ancien. `F:IsActive(kind, id)`, `F:GetActive(kind)` → liste. `Econ.Effects` applique `activeBonus` pour les actifs. Callback ACTIVE_CHANGED inchangé (kind, id).
- Panels (Codeur 3), onglet Collection : un élément actif est **impossible à rater** : épais cadre doré lumineux, badge « ACTIF » (ou une coche), léger fond doré. En-tête de chaque section : « Montures actives 1/2 », « Mascottes actives 1/1 », « Titre : … ». Info-bulle : bonus possédé et bonus actif (en vert si actif, en gris sinon), plus « Clic : activer / retirer ». Un élément possédé mais inactif est en couleur, sans cadre ; un élément non possédé est grisé.
- UI (Codeur 2) : l'en-tête affiche les mascottes actives (1 ou 2 petites icônes animées) et les montures actives, via `F:GetActive`.

## 5. Avatar du joueur +25 % (Codeur 2)
- La taille du portrait 3D dans l'en-tête passe à environ ×1,25 (par exemple 54 → 68 px). Ajuste l'en-tête en gardant la mise en page compacte, et adapte la taille minimum de la fenêtre si besoin.
