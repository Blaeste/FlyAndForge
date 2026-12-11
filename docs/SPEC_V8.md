# Fly & Forge — SPEC V8 : support complet de l'anglais (0.8.0-alpha) — SPEC FIGÉE

Objectif : Fly & Forge s'affiche en anglais sur un client non français et en français sur un client frFR. Un choix manuel `auto / fr / en` est possible. **Le jeu, l'équilibrage (`D.VERSION` reste "7.5") et les SavedVariables (`FlyAndForgeDB`, `FlyAndForgeLog`) ne changent pas** : aucune donnée sauvée ne doit dépendre de la langue. Modèle : RateMe 1.8 (`AddOns\RateMe\SPEC_I18N.md`, `Locale.lua`, `Locales\enUS_*.lua`).

## 1. Socle (écrit par l'orchestrateur, ne pas modifier)
- `Locale.lua`, chargé en premier, expose :
  - `ns.L` : table en lecture seule. `L["texte français"]` renvoie le texte dans la langue active. Une clé sans traduction renvoie le français tel quel.
  - `ns.L_EN` : la table où l'on écrit les traductions (`E["français"] = "English"`).
  - `ns.SetLanguage(lang)` (une seule fois, à ADDON_LOADED), `ns.ResolveLang(lang)`, `ns.lang` (`"fr"` ou `"en"`), `ns.loadedLang` (la langue réellement affichée pendant cette session), `ns.LANGS = { "auto", "fr", "en" }`.
- .toc (déjà modifié) : `Locale.lua`, `Locales\enUS_Core.lua`, `Locales\enUS_UI.lua`, `Locales\enUS_Data.lua`, puis les fichiers habituels. `## Notes:` en anglais, `## Notes-frFR:` en français, `## Version: 0.8.0-alpha`.
- `tools\i18n_audit.py` : `python -I tools\i18n_audit.py` (depuis le dossier de l'addon). Il signale les textes accentués en dur hors `L[]` sans entrée EN, les clés `L["…"]` sans entrée EN, les champs affichés de Data.lua sans entrée EN, et les `%s`/`%d` différents entre une clé et sa traduction. Une ligne marquée `-- i18n: ignore` est ignorée (debug assumé). **Cible : « OK ».** Attention, il ne voit pas les mots français sans accent (« Forge », « Mine », « Boss », « Garnison », « po »…) hors Data.lua : cherche-les aussi à l'œil.

## 2. Règles pour tous les codeurs
1. **La clé est le texte français d'origine, à l'identique** (accents, ponctuation, espaces insécables, codes `|cff…|r` et `|T…|t`). La clé et sa traduction gardent les mêmes codes et les mêmes `%s`/`%d`, dans le même ordre. S'il faut changer l'ordre en anglais, reformule plutôt que d'utiliser `%1$s` (non supporté par `string.format` en Lua 5.1).
2. **Concaténations → format** : `"Butin : " .. name` devient `L["Butin : %s"]:format(name)`. Ne traduis jamais des morceaux de phrase séparés.
3. **Pluriels** : garde la logique existante, avec une clé par forme.
4. **Aucun `L[...]` au chargement d'un fichier.** La langue n'est connue qu'à ADDON_LOADED. Appelle `L[]` dans les fonctions, au moment de l'affichage. Les tables de constantes en haut de fichier gardent le français et sont traduites à l'affichage (`L[t.label]`). Exception : Data.lua, traduit en place par `D.Localize()` (§3, Codeur 3).
5. **Ne jamais traduire** :
   - les ids, les clés de données et tout ce qui est écrit dans `FlyAndForgeDB` ou `FlyAndForgeLog` (kind, type, id, réglages, champs du journal) ;
   - les commandes slash et leurs sous-commandes. Garde les alias FR et EN existants ; on traduit seulement l'aide et les messages ;
   - les noms renvoyés par l'API (sorts via `C_Spell.GetSpellName`/`GetSpellInfo`, zones, classes), déjà localisés par le jeu.
6. Le symbole de l'or « po » devient « g » (`L["%s po"]` → `"%sg"` ou `"%s g"`, au choix, mais la même chose partout). Les suffixes de nombres FR (K, M, Md, B, Bd) deviennent EN (K, M, B, T, Qa).
7. Chaque codeur écrit ses traductions **uniquement** dans son fichier `Locales\enUS_<Partie>.lua` :
   ```lua
   local _, ns = ...
   local E = ns.L_EN
   E["Butin : %s"] = "Loot: %s"
   ```
   Une même clé française peut se retrouver chez deux codeurs : mets la même traduction (voir le glossaire §4).
8. Anglais naturel, court, style interface WoW. Les boutons doivent tenir dans leur largeur actuelle : raccourcis la traduction plutôt que d'élargir.
9. En tête de chaque fichier modifié : `local L = ns.L` (après `local ADDON, ns = ...`). **Loot.lua** a déjà une fonction locale `L()` (données LOOT) : renomme-la `LD()` (Codeur 3).
10. Les messages de debug que ne voit jamais un joueur normal (`/ff debug…`, traces de développement) peuvent rester en FR : marque leur ligne `-- i18n: ignore` et liste-les dans ton rapport. Les messages de `/ff log` et de `/ff stats`, eux, sont vus par les testeurs : ils se traduisent.
11. Ne touche pas au .toc, à `Locale.lua`, à `tools\`, ni aux fichiers des autres codeurs. Tu peux lire tout le reste.

## 3. Répartition (fichiers disjoints)

| Codeur | Fichiers | Traductions | ~textes FR |
|---|---|---|---|
| 1 | `Core.lua`, `Economy.lua`, `Events.lua`, `Telemetry.lua`, `Bonus.lua`, `Slash.lua`, `Sound.lua`, `Minimap.lua` | `Locales\enUS_Core.lua` | 125 |
| 2 | `UI.lua`, `Panels.lua` | `Locales\enUS_UI.lua` | 170 |
| 3 | `Data.lua`, `Loot.lua` | `Locales\enUS_Data.lua` | 360 + champs non accentués |

### Codeur 1 (moteur, slash)
- `ApplyDefaults` : `if s.lang == nil then s.lang = "auto" end`.
- `handlers.ADDON_LOADED`, juste après `F.db = FlyAndForgeDB` : `ns.SetLanguage(F.db.settings.lang)`, puis `if ns.Data and ns.Data.Localize then ns.Data.Localize() end`. Rien n'est affiché avant.
- `F:SetLanguageSetting(lang)` → enregistre `db.settings.lang` (auto|fr|en, sinon refusé), renvoie `ok, resolved` (`ns.ResolveLang(lang)`). L'UI (Codeur 2) l'utilise.
- `/ff lang [auto|fr|en]` (alias `/ff langue`) : enregistre via `F:SetLanguageSetting`, affiche « Langue : English (après /reload) ». Si la langue retenue diffère de `ns.loadedLang`, propose de taper `/reload`. Sans argument : affiche la langue actuelle et les choix. À ajouter à l'aide.
- `Econ` : suffixes de nombres et `F:Print`/messages traduits ; les messages d'erreur renvoyés par `Econ` (ex. « Requiert %s (rang %d). ») passent par `L[]` au moment où ils sont construits (dans la fonction, donc après ADDON_LOADED : OK).
- Telemetry : aucun libellé affiché ne doit dépendre de la langue dans le journal (champs = ids). `tools\analyze_log.py` n'est pas touché.

### Codeur 2 (UI, Panels)
- Tous les textes affichés, info-bulles, toasts, onglets, boutons et en-têtes passent par `L[]`.
- **Objets** : les noms d'objets s'affichent via `ns.Loot.ItemName(item)` (fourni par le Codeur 3), jamais `item.name` directement (UI.lua ~5103, Panels.lua ~653/656 et partout ailleurs).
- **Réglages** (UI.lua, panneau ~2783) : un sélecteur « Langue / Language » avec les choix `Auto (client)`, `Français`, `English` (« Français » et « English » ne se traduisent pas). Au changement : `F:SetLanguageSetting(v)`. Si la langue résolue diffère de `ns.loadedLang`, affiche un bouton « Recharger l'interface » (`ReloadUI()`, confirmation via StaticPopup dont le `.text` est posé juste avant `StaticPopup_Show`).
- Les textes venant de Data (noms de bâtiments, talents, boss, zones…) sont déjà traduits en place par `D.Localize()` : **ne les repasse pas dans `L[]`**.
- Les dates et durées affichées (« 3 h 05 », « 12 min », « il y a… ») passent par des formats traduits.

### Codeur 3 (Data, Loot)
- **`D.Localize()`** (dans Data.lua), appelée une fois par Core à ADDON_LOADED. Si `ns.lang ~= "en"`, elle ne fait rien. Sinon elle parcourt toutes les tables de Data et remplace en place les champs affichés (`name`, `desc`, `noun`, `suffix`, `label`, `hint`, `where`, les listes `tierNames` et `suffixes`, et tout autre champ affiché que tu trouves) par `L[valeur]`. Elle est protégée contre un second appel. **Elle ne touche jamais** aux ids, `type`, `stat`, `branch`, `target`, `talent`, `relic`, `source`, `kind`, `bossId`, `anim`, `style`, `building`, `rareId`, ni aux chemins d'icônes, ni à un nom servant à comparer avec l'API.
- Vérifie (grep dans tous les fichiers, lecture seule) qu'aucun code n'utilise un nom de Data comme clé de table, comme valeur sauvegardée ou pour une comparaison. Signale chaque cas dans ton rapport (fichier:ligne) et dis qui doit le corriger.
- Les textes de Data construits au chargement par concaténation (`desc = "+" .. x .. " %…"`) : remplace-les par un texte fixe qui sert de clé, ou par un gabarit, pour que `L[]` les trouve.
- Noms officiels : boss, zones et donjons prennent leur nom anglais officiel (Hogger, Edwin VanCleef, Ragnaros, The Lich King, Deathwing, Molten Core…) ; bâtiments, talents, reliques, objets et hauts faits sont traduits naturellement.
- **Loot, noms indépendants de la langue** : `Make` ajoute aux nouveaux objets des champs neutres (`nameIdx` = index dans `loot.names[slot]`, `sufIdx` = index dans `loot.suffixes`, `legend = true` pour un légendaire dédié ; `set` existe déjà). Il garde `name` (le nom FR au moment du tirage) pour la compatibilité. Nouvelle fonction **`Loot.ItemName(item)`** : recompose le nom à partir des champs neutres et de Data (déjà traduite), avec un gabarit traduit pour l'assemblage (`L["%s %s"]`, ou un gabarit par cas). Si les champs neutres manquent (ancien objet), elle renvoie `item.name`. Loot.lua utilise elle-même `ItemName` dans ses info-bulles. Ne réordonne jamais `loot.names` ni `loot.suffixes` (les index sont sauvegardés) : on ajoute toujours à la fin.
- `Loot.SlotName`, `SetDef`, les noms de sets et les textes des bonus de set passent par Data, donc ils sont traduits.

## 4. Glossaire commun (même traduction partout)
Garnison = Garrison · or / po = gold / g · Prestige / Faveur des Titans = Prestige / Titans' Favor · Éclats = Shards · Ascension = Ascension · Reliques = Relics · Parangon = Paragon · Talents = Talents · Améliorations = Upgrades · Boutique = Shop · Bâtiments = Buildings · Personnage = Character · Clé mythique = Mythic keystone · Mythique+ = Mythic+ · Affixes = Affixes · Points faibles = Weak points · Boss = Boss · Zone = Zone · Rare = Rare · Butin = Loot · Équipé = Equipped · Vendre = Sell · Collection = Collection · Montures = Mounts · Mascottes = Pets · Titres = Titles · Actif / ACTIF = Active / ACTIVE · Hauts faits = Achievements · Hors ligne = Offline · Épuisement = Exhaustion · Ressource = Resource · Critique = Critical · Plafond = Cap · Nouvelle partie +N = New Game +N (badge « NG+N », identique) · Normal = Normal · Griffon = Flight · Monture = Mount · File d'attente = Queue · Pêche = Fishing · Artisanat = Crafting.

## 5. Fin de travail (chaque codeur)
- `python -I tools\i18n_audit.py` : plus aucune ligne qui concerne tes fichiers (sauf debug assumé, marqué).
- `luacheck` (or any Lua syntax checker) on your files: balanced blocks and brackets.
- Note de passation : fichiers modifiés, nombre de clés, textes volontairement non traduits et pourquoi, interfaces ajoutées, points à vérifier en jeu.
- Comparer avec la release 0.7.5-alpha (tag `v0.7.5-alpha`).
