-- Fly & Forge : données du jeu (V7.5). Fichier PUR : aucune API WoW.
-- Chargeable hors du jeu avec loadfile(path)("FlyAndForge", ns).
--
---------------------------------------------------------------------------
-- V7.6 : la garnison bat seule les boss faciles, jugés sur leurs PV normaux (Econ.CanAutoWinBoss). Aucun chiffre changé.
-- V7.5 : mythiques, plancher des boss, pente tardive (journal de 1 h 14, 294 entrées).
--   ATTENTION : tout le journal tourne en V7.3. Dernier /reload à 17:11, V7.4 écrite à 17:29, aucune connexion
--   ensuite. Preuves : PV des boss de zone (hpMax) cohérents avec lateGrowth 1,6 ; mobs d'une clé +10 tués en
--   2 s, impossible avec la pente V7.4. Les « zones 28-35 en 2-4 min » sont donc des chiffres V7.3 ; la V7.4
--   n'a jamais été jouée. Les réglages ci-dessous sont calés au simulateur (eco8 + myth8) sur la courbe V7.4/V7.5.
--   Avec la pente V7.4/7.5 (×4,3 de PV par zone), une base mythique à 0,75 du record (~7 zones plus bas, soit
--   PV / 30 000) serait encore plus triviale qu'en V7.3. À l'inverse, 0,95-1,0 est injouable : au front, 40 mobs
--   plus un boss ×16 prennent déjà plus de 180 s (échec dès +2).
--   Modèle : une course toutes les 5 min dès la zone 20 ; durée = mobs (dégâts passifs + clics, 10 morts par
--   coup au plus) + boss (plancher minHits, ~1,3 touché/s, ×1,8 de critiques et points dorés) ; affixes du journal.
--                                   journal (V7.3)   V7.4 sans changement (opti)   V7.5 (pess / opti)
--     montée par course (8 1res)    +2,40            +1,4, aucun échec avant +16    +1,25 / +1,12
--     premier échec                 aucun (+11)      +16                            +14 / +12
--     clé atteinte à 2 h            -                +16                            +14 / +10-13
--   Boss : minHits 25 -> 34. Journal : médiane de 14 touchés pour un plancher de 25, car critiques et points
--   dorés valent ×1,8 en moyenne -> ~19 touchés (cible 18-25). 44 points en 30 s, 81 % de précision : ~36 touchés
--   possibles, la marge reste confortable.
--   Pente : lateGrowth 2,4 -> 2,6 (earlyMult recalculé, la bosse tient toujours à 45 jusqu'à la zone 13) :
--                                   V7.4 (pess / opti)       V7.5 (pess / opti)
--     zone à 1 h                    18 / 24                  17 / 23
--     zone à 2 h                    24 / 26                  23 / 26
--     zones 15+ (médiane)           6,8 / 3,3 min            7,2 / 3,4 min (cible 4-7)
--   NG+1 (12 éclats ≈ ×3,1, NG.hpMult 20) : zone à 30 min 16 / 20 (NG+0 : 8 / 16), à 2 h 23 / 24 (NG+0 : 23 / 26).
--   Départ plus rapide, plafond 0 à 2 zones plus bas : cohérent. Mythiques en NG+1 : premier échec +14 à +17 en
--   partant de +2 ; la clé conservée (~+12) reprend donc près de sa limite.
--
---------------------------------------------------------------------------
-- V7.4 : économie recalée sur le vrai journal (50 min de jeu, zone 28 à 47 min, zones 9 à 16 en 16-40 s,
--   208 Md d'or qui dorment) et sur « l'amélioration ×2 de l'auberge arrive quand le sanctum fait déjà bien plus ».
--   Nouveau simulateur (scratchpad/eco8.py) qui lit Data.lua directement ; sa version optimiste reproduit le
--   journal (zones 9-17 en 20-30 s, zone 26 à 50 min). Constat : 65-75 % de l'or vient des mobs et des boss,
--   dont l'or suit les PV ; la production passive ne fait que 6-14 %.
--   1) Améliorations de bâtiment : ×2 à 10 / 25 / 50 / 100 exemplaires (au lieu de 10/40/75/100), coût = 120 s
--      du gain de production mesuré au moment du déblocage (point fixe en 3 itérations, deux profils de joueur).
--                                         avant            après
--        rentabilité au déblocage         10-20 min (méd.), p90 45 min-2 h 40     1,5-3 min (méd.), p90 2-4,5 min
--        « Bière naine » (tavernes ×2)    125 M            8,6 M
--      + 6 synergies descendantes (+4 %/exemplaire du bâtiment de deux rangs au-dessus) et 3 « Fondations »
--        (péons à scieries ×3, péons à tavernes ×3, tout ×2) pour que les premiers bâtiments restent utiles.
--   2) Courbe : lateStart 18 -> 9, lateGrowth 1,6 -> 2,4, earlyMult tenu à 45 jusqu'à la zone 13 (plus de chute
--      après la zone 8), or des mobs 0,30 -> 0,15 (l'or qui suit les PV alimente l'emballement).
--                                         journal   avant (opti / pess)     après (opti / pess)
--        zone à 30 min                     21        20 / 8                  14-15 / 8
--        zone à 1 h                        (28 à 47 min)  29-30 / 22-23     23-24 / 18
--        zone à 2 h  (cible 26)            -         38 / 36                 26 / 24-25
--        zones 9 à 18 (médiane)            16-40 s   20-30 s / 40-60 s       1,5-2 min / 2-2,5 min
--   À revoir : NG.hpMult 20 vaut maintenant ~2,2 zones (au lieu de ~3,1) avec la pente ×2,4 ; éclats à 2 h
--   ~12 au lieu de ~13 (or total plus faible).
--
---------------------------------------------------------------------------
-- V7 : NG+ violent (« ça va beaucoup trop vite en nouvelle partie + »), mythiques plus raides
--   Vraie sauvegarde : NG+2, zone 26 dans la 3e partie, record de zone 54, clé +51 (17/19 dans les temps).
--   Simulation multi-cycles PESSIMISTE : parties de 2 h, prestige à la fin, éclats de la formule
--   logarithmique (× (1 + 0,10 × ng)), éclats dépensés en talents (+3 %/rang). Formules NG du §1 :
--   PV × hpMult^ng, or des mobs × hpMult^(ng × goldExp) seulement.
--
--   Zone atteinte à 2 h, partie par partie (même façon de jouer) :
--                         NG+0  NG+1  NG+2  NG+3  NG+4  NG+5   éclats gagnés par partie
--     sans NG (V6)         30    33    35    36    37    -      7, 9, 11, 11, 12 (chaque partie va PLUS loin)
--     hpMult 6             30    31    30    30    29    -      (presque plat : pas « violent »)
--     hpMult 20 (retenu)   30    29    27    26    24    22     7, 9, 11, 13, 16, 18 -> 74 éclats en 6 parties
--     même réglage, simulation optimiste : 33, 32, 30, 28, 26, 24
--   -> chaque NG plafonne plus bas que le précédent malgré les éclats et talents en plus,
--      le début reste jouable (NG+5 : zone 17 à 30 min), et l'arbre est plein vers la 6e partie.
--   NG.shardBonus 0,10 : sans lui, 56 éclats en 6 parties (l'Ascension recule d'environ 2 parties).
--
--   Améliorations « Personnage » (V7 §4 quater), simulation 2 h (2 et 4 clics/s, pessimiste et optimiste) :
--     - une « Puissance » à ×1,10 par niveau (comme la SPEC l'esquissait) s'emballe : la valeur du clic suit le
--       GPS, donc un multiplicateur composé agit sur tout le revenu (des milliers de niveaux, débordement) ;
--     - sans plafond (clickGps +0,5 %/niv., coût ×1,15) : 22-26 % de l'or dépensé, mais +7 zones à 2 h ;
--     - retenu : 6 lignes plafonnées, coûts de base ×1000 (100 K à 5 M) : 12-17 % de l'or dépensé tout au long
--       de la partie, +2 à +3 zones à 2 h (30 -> 32-33 en pessimiste, 33 -> 35-36 en optimiste).
--     La cible de 25-35 % n'est atteignable qu'avec des effets nettement plus forts (+5 à +7 zones) : à trancher.
--
--   V7.3, plancher des boss (« les boss sont trop rapides ») : minHits 10 -> 25. Monte-Carlo du combat
--   (apparition toutes les 0,45-0,9 s, 3 points max, 1,25 s de vie, 10 % de dorés ×3, 5 % de critiques ×2,
--   ressource pleine au départ : 100, +6,5/s, 5 par point touché, chrono 30 s) :
--     minHits   précision 50 %          60 %                    70 %
--       10      100 %, 11 s, 8 pts      100 %, 9 s, 8 pts       100 %, 8 s, 8 pts      (trop rapide)
--       20       93 %, 22 s, 16 pts      99 %, 19 s, 16 pts     100 %, 16 s, 16 pts
--       25       65 %, 26 s, 19 pts      92 %, 23 s, 20 pts     100 %, 20 s, 20 pts    retenu
--       28       41 %, 27 s, 21 pts      80 %, 25 s, 22 pts      98 %, 22 s, 23 pts
--   (victoire, temps médian, points touchés). ~44 points apparaissent en 30 s : intervalle et maxActive suffisent.
--   La ressource n'est jamais limitante : ~1 point touché par seconde coûte 5/s pour 6,5/s de régénération, et
--   même Épuisant (coût ×1,5) + Nécrotique (régén ×0,7) : 99,6 % de victoires, 0,001 épuisement par combat.
--   L'écart entre 25 et ~20 points touchés vient des points dorés et des critiques.
--
--   V7.2, début de partie (vrai journal après reset : zone 1 en 2 min 50, zone 2 en 29 s, boss des zones 1-2 en
--   1 point, un rare « or » à 2 min = 400 s de production d'un coup -> GPS ×5 en une minute).
--   Simulation des 30 premières minutes (2 clics/s, 2 tirages) :
--                                     zones 1-8 (min)                       zone à 30 / 60 / 120 min
--     actuel (pessimiste)             2,2  0,3  0,2  0,3  0,5  0,7  1,1  1,1   21 / 25 / 28
--     économie ralentie (coûts ×1,2)  zones 2-4 toujours < 1 min, puis zones 7-10 trop longues ; zone 10-12 à 30 min
--     earlyMult B (retenu, pess.)     2,2  1,9  2,2  1,4  2,5  3,9  3,2  2,4   20 / 25 / 28
--     earlyMult B (optimiste)         2,2  2,0  2,1  1,7  2,7  3,3  2,4  1,6   22 / 28 / 32
--   Avec une seule courbe de PV, on ne peut pas ralentir les zones 2-5 sans toucher la zone 1 ou la fin de partie :
--   la « bosse » earlyMult le permet. Les rares « or » ne valent leur plein montant qu'à partir de la zone 10.
--   Boss : plancher de 10 points (minHits) ; points faibles un peu plus longs (1,25 s) et plus gros (38 px).
--   Le simulateur ne sait pas mesurer la précision humaine : à revoir avec tools/analyze_log.py.
--
--   V7.1, mythiques par cycle : la base part du record de zone DU CYCLE en cours (cycleMaxZone, remis à 0 au
--   prestige). Le joueur en NG+n plafonne là où sa puissance vaut les PV × 20^n : pour des clés de même
--   difficulté, il faudrait mythicHpMult ≈ 20 ; un peu moins laisse le mur monter doucement avec les éclats.
--   Mur des clés (estimateur, parties de 2 h, hpPerLevel 1,5, base 0,75 × record du cycle) :
--                          NG+0   NG+1   NG+2   NG+3
--     mythicHpMult 3        +16    +21    +24    +26   (de plus en plus facile)
--     mythicHpMult 10       +16    +18    +18    +17   retenu : stable, monte un peu
--     mythicHpMult 20       +16    +16    +14    +12   (redescend)
--   (V7, base sur le record à vie et mythicHpMult 5 : +13/14, +7, +4 d'après le reviewer.)
--
--   (historique V7) Mythiques : la base suit le record de zone SANS NG (counters.maxZone), alors que le joueur en
--   NG+ plafonne plus bas avec PV ×20 : sa puissance relative à la base monte d'environ ×4-5 par NG.
--   NG.mythicHpMult = 5 garde la même difficulté de clé d'un cycle à l'autre.
--   hpPerLevel 1,15 -> 1,5 ; baseFromMaxZone 0,9 -> 0,75 ; seuils +3/+2 à 10 % / 25 % du chrono.
--   Estimateur (record de zone 30) : +2 +5 +8 +11 +14 +15 +16 puis mur vers +16 à +18 en NG+0, +1 et +2.
--   Les premières clés restent faciles (+3) ; les échecs plus tôt (+8 à +12) viennent des affixes et
--   du jeu réel (le joueur simulé ne rate aucun point). Si le record de zone dépasse nettement le
--   plafond actuel du joueur (ex. record 35 pour un joueur qui plafonne à 30), le mur tombe vers +8/+9.
--
--   Points faibles (donnée réelle : 670 B par point sur un boss de 8 B, en NG+2 zone 26).
--     Econ.BossSpotDamage multiplie par eff.bossMult EN PLUS de weakMult, des critiques et des points dorés,
--     alors que bossMult accélère déjà le farm. Mesuré dans la courbe (boss zone 19+, talents et objets
--     plausibles : bossMult ×7,6 et weakMult ×2,6 en NG+2) :
--                                         NG+0      NG+2
--       formule actuelle, hpMult 5        6,8 pts   4,1 pts   (beaucoup trop facile)
--       sans bossMult, hpMult 5           20,4      31,2      (trop dur plus tard)
--       bossMult^0,5, hpMult 9 (retenu)   21,2      20,4      stable avec la progression
--       repli sans changement moteur : hpMult 18 -> 24,5 / 14,8
--     -> BOSS_SPOTS.bossMultExp = 0,5 (moteur), BOSS_FIGHT.hpMult 5 -> 9, MYTHIC.bossHpMult 9 -> 16.
--     En début de 3e partie, l'utilisateur est bien au-dessus de la courbe : ses boss restent rapides
--     tant qu'il n'a pas rattrapé sa zone de plafond (voulu, comme les boss des zones 1 à 18).
--
--   Plafonds par étapes (V7 §4 ter) : 50 -> 100 (boutique « Plans d'agrandissement », 5 M po, dès 50 péons)
--   -> 150 (talent « Permis de bâtir », Commerce rangée 1) -> 200 (talent « Charte royale », Commerce rangée 4,
--   après « Contrats de nuit » : ~7 éclats au total) -> 225 / 275 (reliques). Paliers TIERS 225 ×2 et 250 ×2.
--   Simulation, 1re partie : bloqué à 50 en zone 12 (11 min pessimiste / 7 min optimiste), Plans achetés
--   3 min plus tard ; bloqué à 100 en zone 29 (56 / 36 min) : signal naturel du 1er prestige.
--   La zone de plafond ne bouge pas (c'est le mur de PV qui la fixe) : NG+0..5 à 2 h = 32, 31, 29, 27, 25, 24
--   (pessimiste), 35, 33, 31, 29, 28, 25 (optimiste), identiques avec et sans plafonds.
--
--   Modèles 3D : displayIds relevés en jeu sur Forever (planche de tous les boss) ; npcId = secours. C'Thun : son œil
--   (15589), car le corps (15727) vu de près n'est qu'une masse. Illidan, le roi-liche, Ymiron et Aile de mort
--   n'existent pas dans le client Forever : icône.
--
-- V6 : courbe plus dure (« un peu trop facile »), calée sur la vraie sauvegarde
--   Vraie sauvegarde V5 : zone 35 après 1 seul prestige (12 éclats), clé +23 en 7 courses (7/7).
--   Simulation (pessimiste = la plus proche du vrai joueur, qui joue surtout en passif ;
--   2 clics/s ; « sauvegarde » = 2e partie avec 12 éclats et 12 talents) :
--
--   Zones (zone atteinte à 1 h / 2 h / 3 h)            V5            ->  V6
--     partie neuve, pessimiste                          27 / 37 / 39  ->  24 / 30 / 32
--     partie neuve, optimiste                           35 / 43 / 44  ->  28 / 33 / 34
--     2e partie, 3 éclats (pessimiste)                  31 / 39 / 42  ->  26 / 32 / 33
--     niveau sauvegarde, 12 éclats (pessimiste)         40 / 44 / 44  ->  32 / 35 / 35
--   -> sans prestige, ça ralentit nettement vers 24-30 ; dépasser 30 demande un 2e prestige.
--   MOB.lateStart 13 -> 18, lateGrowth 1,10 -> 1,6. À la zone 35, PV ×360 par rapport à la V5.
--   Premier prestige : 1-2 éclats en zone 20, 4 en zone 25 (formule logarithmique inchangée).
--
--   Mythiques (7 courses enchaînées)                    V5            ->  V6
--     niveau sauvegarde                                 +23, 7/7      ->  +2 +5 +7 +9 +10 +11 +12 ; échecs dès +13
--     après le 1er prestige                             +23           ->  mur vers +14/+15
--     au déblocage                                      +22           ->  mur vers +15/+16
--   Avec une base fixe (zone 20), les premières clés duraient 6 % du chrono : +3 assuré à chaque fois.
--   MYTHIC.baseFromMaxZone 0,9 (la base suit la zone max), hpPerLevel 1,6 -> 1,15,
--   seuils +3/+2 à 25 % / 50 % du chrono (au lieu de 60 % / 80 %).
--
--   Boss à points faibles (~44 points en 30 s, 70 % touchés, soit ~31 touches possibles) :
--     BOSS_FIGHT.hpMult 6,5 -> 5 : zones 22-28 = 17-29 points (pessimiste), 11-19 (optimiste)
--     MYTHIC.bossHpMult 8 -> 9   : 18-21 points au niveau du mur
--     (les boss des zones 1 à 18 tombent en 1 à 9 points : le début reste rapide)
--   Or qui dort : la V5.1 a déjà réduit l'or des clés (mobGoldMult 0,6, récompense plafonnée) ;
--   la courbe plus dure fait baisser le revenu par rapport aux coûts.
--
-- V5 : fin de jeu (Parangon, Ascension, Mythiques, Collections) — simulation multi-parties
--   (parties d'1 h en simulation optimiste, prestige à la fin de chaque partie ; talents
--   modélisés à +3 % par rang, parangon en production/dégâts, reliques dépensées dans l'ordre
--   auto, production ×2, éclats, dégâts, or de départ).
--
--   Formule des éclats (V5, lue par Econ.PrestigeShards) :
--     éclats = floor(1,2 × log10(or cumulé / 2,5e6) ^ 1,05)
--   L'ancienne formule floor(sqrt(or / minGold)) s'emballait : l'or croît d'environ ×1,82 par zone,
--   donc les éclats de ×1,35 par zone, et chaque éclat rapporte des zones (simulation avec
--   minGold 1,2e8 : 46, puis 10 000, puis 5 millions d'éclats ; arbre plein dès le 2e prestige).
--   Le logarithme casse cette boucle.
--
--   Contrainte V4.2 tenue (or cumulé de la simulation pessimiste) :
--     1er prestige en zone 20 (1,2e8 à 2,7e8 po) -> 2 éclats
--     zone 25 (2,4e9 à 3e9 po)                  -> 3 éclats ; vraie partie en zone 25 (1,1e9 po) -> 3
--     zone 30 (5,5e10) -> 5 ; zone 45 (1e15) -> ~10 ; zone 55 (1e19) -> ~16
--   Multi-parties (parties d'1 h, simulation optimiste) :
--     cycle 1 : +6, +9, +10, +11, +12, +13, +13, +14, +14 éclats
--               arbre plein au 7e prestige, Ascension au 9e avec 102 éclats -> 7 reliques
--               (ASCENSION.exp 0,85 : floor((102 / 10) ^ 0,85) = 7)
--     cycle 2 (achat auto, production ×1,95, éclats +15 %, dégâts +30 %, or de départ) :
--               +11, +13, +14, +15, +16, +17, +18 -> arbre plein au 5e prestige, Ascension au 7e
--   (Le 1er prestige donne 6 éclats en simulation optimiste parce qu'une partie d'1 h y atteint la
--   zone 32 ; un joueur qui prestige en zone 25 en a 3.)
--
--   Parangon : 6 nœuds, coût ceil(1 ou 2 × 1,12-1,15^rang) ; 63 éclats en trop = ~20 rangs.
--   Reliques : 12 nœuds, 43 reliques pour tout prendre (~8-10 Ascensions).
--   Mythiques : hpPerLevel 1,6 (la SPEC proposait 1,25). Une zone vaut ×1,82 de PV ; avec 1,25,
--   un joueur en zone 30 battrait une clé +15 sans effort. Avec 1,6 : clé +2 ≈ niveau de la
--   zone 20 (40 mobs en ~80 s + boss ×8 : faisable au déblocage) ; +10 ≈ zone 26 ; +15 ≈ zone 32.
--   Une clé +10 demande donc la puissance d'une fin de partie avancée, ou des reliques/parangon.
--   V5.1, récompenses mythiques (mesuré sur 10 min, simulations pessimiste et optimiste, 60-90 min) :
--     pendant une course, production passive, clics, rares et or des mobs continuent ; seul l'or des
--     boss de zone manque. Sans réduction, une clé rapporte donc 79 à 105 % du farm, même avec une
--     récompense de 40 s (les 40 à 120 s de récompense ne pèsent que 1 à 3 points).
--     MYTHIC.mobGoldMult = 0,6 (proposé au moteur) -> environ 60 à 80 % du farm ✓.
--     Récompense : 60 s de production (+5 %/niveau, max 120 s), hors éclats ; le vrai butin est
--     l'objet : palier floor(clé × 0,5) (+2 -> 1, +10 -> 5, contre 2 pour un boss de zone 21-30),
--     rareté min bleue/violette/orange à +2/+7/+12, 2e objet dès +10, pièces de set ×3.
--
-- Réglage V4.2 : fin de partie (« en late game c'est facile », sauvegarde réelle en zone 25)
--   MOB.lateStart = 13, lateGrowth = 1,10 : au-delà de la zone 13, PV ×1,10 de plus par zone
--   (×1,82 par zone au lieu de ×1,65). Zones 1 à 13 inchangées. PRESTIGE.minGold 1,2e9 -> 1,2e8.
--
--   Calibrage : la simulation OPTIMISTE (sorts, butin, hauts faits) reproduit le ressenti réel
--   (sauvegarde zone 25 en V4.1 : zones de 2 à 3 min, boss de 4 à 20 s) ; la PESSIMISTE sert
--   au contrôle des murs. Les valeurs fortes testées (1,4 à 1,8) faisaient de la zone 25 un
--   mur de 30-45 min (1,4^12 ≈ 57 fois plus de PV d'un coup) : 1,10^12 ≈ 3,1 suffit.
--
--   Sauvegarde réelle (zone 25, 46/100 mobs, 100 péons, 74 mines, 40 scieries, 25 forges,
--   10 tavernes, 3 griffons, 137 M po, 1 248 clics), 1 h de jeu :
--                                   V4.1                    ->  V4.2
--     optimiste : zones 26-30       2,2 à 5,7 min           ->  3,5 à 6 min
--                 boss              4 à 20 s                ->  14 à 31 s (médiane ~20 s)
--                 échecs            0                       ->  1-2, au pire 2 min de farm
--     pessimiste : zones 26-30      2,9 à 8,6 min           ->  3,9 à 9 min
--                 échecs            0                       ->  2, au pire 2 min de farm
--     prestige maintenant (1,1e9 gagnés) : 0 éclat  ->  3 éclats (+30 % et 3 talents)
--
--   Partie neuve, pessimiste (1 ; 2 clics/s) :
--     zones 15-40, médiane          4,8 ; 3,8 min           ->  5,8 ; 4,5 min
--     boss en zone 15+, médiane     20 ; 18 s               ->  21 ; 21 s
--     pire farm après un échec, 2 h 0,7 ; 0,9 min           ->  aucun échec
--     après 2 h                     zones plus longues, murs de 18 à 29 min : c'est là que
--                                   le prestige devient le bon choix
--     éclats si prestige en zone 22 / 25 / 28 / 30 : ~1-2 / 4 / 11 / 20
--     3 éclats (1,1e9 po cumulés)   vers la zone 24, soit ~60 min ; ~47 min
--   Deuxième partie avec 4-5 éclats (sans compter les talents) : zone 25 atteinte en
--   37-45 min au lieu de 50-66 (environ 30 % plus vite).
--   Limite connue : la simulation optimiste montre encore des attentes de 10-17 min dans
--   les 2 premières heures, déjà présentes en V4.1 ; le jeu réel était jugé « facile », pas
--   bloquant, à ce stade.
--
-- Réglage V4.1 (historique) (« ressource un peu plus contraignante, boss plus durs ») :
-- simulation PESSIMISTE (sans butin, sorts, talents ni hauts faits), clic limité,
-- 1, 2 et 5 clics/s voulus × 6 tirages, sur 2 h.
--
--   RESOURCE.regen 8 -> 6,5 (coût 5) : 1,3 clic/s soutenu, rafale de 20 clics.
--   Second souffle +2 -> +1/s : avec les 3 perks de boutique, 7,5 / 4,25 ≈ 1,76 clic/s.
--   Talents adoucis (sinon ~3,4 clics/s avec tout) : Méditation +2 -> +0,5/s par rang,
--   Discipline coût ×0,90 -> ×0,95 par rang ; tout compris ≈ 2,5 clics/s.
--   BOSS_FIGHT.hpMult 3,5 -> 6,5 ; PRESTIGE.minGold 4e9 -> 1,2e9.
--
--   (1 ; 2 ; 5 clics/s voulus)           V4 avant            ->  V4.1
--     clics refusés, 10 premières min    0 ; 18 ; 67 %       ->  0 ; 33 ; 73 %
--     clics refusés, sur 2 h             0 ; 2 ; 55 %        ->  0 ; 17 ; 67 %
--     clics réellement joués / s         1 ; 1,96 ; 2,2      ->  1 ; 1,65 ; 1,66
--     boss, médiane hors 5 premiers      6-8 ; 6-8 ; 5-8 s   ->  12-14 ; 11-16 ; 10-13 s  (cible 10-20 ✓)
--     boss, 10 % les plus lents          17 ; 14-17 ; 13-15  ->  25-28 ; 24-28 ; 24-26 s
--     échecs de boss sur 2 h             0                   ->  0 à 1 par partie
--     pire farm avant de réussir         —                   ->  1,2 min                 (≤ 3 min ✓)
--     3 éclats                           86-94 ; 68-72 ; 67-69 min  ->  71-77 ; 60-65 ; 60-63 min  (1 h - 1 h 15 ✓)
--     part de l'or des mobs              48-58 %             ->  43-56 %
--   Sauvegarde zone 8 : zones 8-15 en 0,2-1,4 min chacune ; au pire 2 échecs et 2,2 min
--   de farm (1 clic/s), aucun à 2 et 5 clics/s ✓
--
-- Équilibrage V4 (historique) : ressource de clic (mana / rage / énergie...) + 11 perks de boutique
-- + 6 talents. Simulation PESSIMISTE (sans butin, sorts, talents ni hauts faits),
-- 9 parties : 1, 2 et 4 clics/s voulus × 3 tirages, sur 2 h.
--
--   RESOURCE = 100 max, 8/s, 5 par clic : 20 clics d'affilée puis 1,6 clic/s.
--   À 1 clic/s la limite ne joue jamais ; à 2 ou 4 clics/s on tombe à 1,6/s, puis
--   ~2-2,2/s avec les perks de ressource (Réserves profondes, Second souffle,
--   Économie de mouvement).
--   Perks d'or des mobs (×1,25 puis ×1,5) : MOB.goldFactor 0,35 -> 0,30 pour que la
--   part des mobs reste vers 50 %. PRESTIGE.minGold 1e10 -> 4e9 (le clic limité et
--   l'or des mobs plus faible au départ ralentissent un peu l'économie).
--
--   Résultats (1 ; 2 ; 4 clics/s voulus)            V3.1 (sans ressource)  ->  V4
--     clics réellement joués / s                    1 ; 2 ; 4              ->  1 ; 1,96 ; 2,2
--     échecs de boss sur 2 h (9 parties)            0-1 ; 0-1 ; 2-8        ->  0 partout ✓
--     pire attente après un échec                   0 ; 1 ; 8,6 min        ->  aucune ✓
--     3 éclats                                      85 ; 61-66 ; 47 min    ->  86-94 ; 68-72 ; 65-69 min ✓
--     4 éclats                                      92-94 ; 67-71 ; 51-53  ->  92-99 ; 73-76 ; 69-74 min
--     part de l'or des mobs                         32-50 %                ->  48-59 %
--     mob dans la courbe                            2,3 clics à 1 clic/s   ->  2,6-3,2 clics
--   Le spam ne paie plus : 4 clics/s voulus ne battent 2 clics/s que de ~4 min.
--   Sauvegarde zone 8 (46 péons, 26 mines, 14 scieries, 9 forges, 3,3 M) : zones 8-15
--   en 0,3-1,4 min chacune, aucun échec, à 1, 2 et 4 clics/s ✓
--   V4 bis (butin) : 14 emplacements au lieu de 4 -> LOOT.rarityPower ×~0,6 et 6 sets à 2/4
--   pièces (setChance 15 %). Le butin est absent de la simulation pessimiste : il ne fait
--   qu'accélérer une vraie partie.
--
---------------------------------------------------------------------------
-- Justification de la courbe V3.1 : zones de 100 mobs + boss à chrono 30 s
-- Simulation Python PESSIMISTE (comme celle du reviewer) : sans butin, sorts,
-- talents ni hauts faits. Restent les rares, le point faible et les
-- interruptions. Tick 0,25 s, achat glouton, boss auto au 100e mob ; après un
-- échec on farme au niveau du 100e mob et on retente toutes les 30 s.
-- 6 parties par réglage (1 et 2 clics/s, 3 tirages aléatoires chacun).
--
--   Le problème de la V3 (hpGrowth 1,01, boss ×6) : vers 45-50 min, l'économie
--   ne faisait plus que ×1,1 par 5 min. Les bâtiments tardifs étaient trop
--   chers (amortissement de 27 000 s pour la taverne, 71 000 s pour les
--   griffons, 169 000 s pour l'atelier) et il n'y avait plus d'amélioration
--   après 40 exemplaires. Les mobs (×2,7 par zone) prenaient alors le dessus :
--   murs de 5 à 18 min aux zones 12-14, et 3 éclats seulement vers 1 h 35-1 h 57.
--
--   Règle trouvée : à la frontière (PV ≈ ce que l'économie suit), un mob dure
--   τ ≈ 60·ln(hpGrowth)/r s (r = croissance de l'économie par minute), et le
--   boss dure hpMult × τ. Pas d'échec tant que hpMult × τ < ~25 s.
--
--   Corrections :
--   * bâtiments tardifs : l'amortissement ne fait plus que ×~2 d'un palier au
--     suivant (forge 400 000 po / 150, taverne 5 M / 1 100, griffons 60 M / 8 000,
--     atelier 700 M / 55 000, sanctum 8 Md / 380 000) ; la croissance reste
--     ~0,1/min jusqu'à 70 min ;
--   * 16 améliorations de plus : ×2 à 75 exemplaires (1e5 × base) et à 100
--     exemplaires (3e6 × base), pour chaque bâtiment ;
--   * MOB.hpGrowth 1,01 -> 1,005 (×1,65 par zone) ; BOSS_FIGHT.hpMult 6 -> 3,5 ;
--   * rare « or » 600 -> 400 s de production ; PRESTIGE.minGold 1,5e9 -> 1e10.
--
--   Résultats pessimistes, avant -> après (1 clic/s ; 2 clics/s) :
--     échecs de boss sur 2 h         33 ; 21  ->  0 sur les 6 parties
--     pire attente après un échec    18 ; 15 min  ->  aucune
--     zones finies en 1 h            13  ->  28 à 32
--     zone 1                         2,4 ; 2,1 min  ->  2,4 ; 1,9 min      (≈ 2 min ✓)
--     zones 2 à 10                   0,2 à 1,7 min chacune ; zones 11+ : 2,6-3,6 min en médiane, 9,5 max
--     mob « dans la courbe »         2,9 ; 3,9 clics  ->  2,2-2,3 ; 3,1-3,6 clics   (≈ 1 à 2 s ✓)
--     boss                           12 ; 15 s  ->  4-6 s en médiane, 15-19 s pour les 10 % les plus lents
--                                    (en dessous de la cible de 10-25 s : c'est le prix de l'absence de mur)
--     part de l'or des mobs          30 ; 38 %  ->  36-41 %                  (30-50 % ✓)
--     part des rares                 36 ; 25 %  ->  20-23 %
--     première amélioration          1,4 ; 1,1 min  ->  1,4 ; 1,0 min       (< 3 min ✓)
--     3 éclats (cumul 9 × minGold)   117 ; 95 min  ->  78-89 ; 63-66 min  (≤ 1 h 30 ✓)
--     4 éclats                       — ; 118 min  ->  84-95 ; 69-72 min
--   Simulation optimiste (butin, sorts, hauts faits) : 3 éclats vers 40-45 min.
--   Une vraie partie se situe entre les deux.
--
--   Sauvegarde réelle (zone 8, 46 péons, 26 mines, 14 scieries, 9 forges, 3,3 M po,
--   aucune amélioration V2) : prod. ≈ 3 000 po/s, clic ≈ 154, mob niveau 700 ≈ 985 PV,
--   boss zone 8 ≈ 6 800 PV. Zones 8 à 17 en 0,2 à 1,3 min chacune, 0 échec : pas de mur ✓
--   (elle repart même largement en avance sur la courbe).
---------------------------------------------------------------------------
local ADDON, ns = ...
local L = ns.L   -- V8 : utilisé seulement par D.Localize (à ADDON_LOADED), jamais au chargement

local function I(name) return "Interface\\Icons\\" .. name end

local D = {}
ns.Data = D

-- Version de l'équilibrage, loguée par le moteur (champ `ver`). À INCRÉMENTER à chaque recalage
-- (7.6, 7.7…) : tools/analyze_log.py découpe le journal par version.
D.VERSION = "7.6"

---------------------------------------------------------------------------
-- Bâtiments et paliers
---------------------------------------------------------------------------
D.TIERS = { { count = 10, mult = 2 }, { count = 25, mult = 2 }, { count = 50, mult = 2 },
            { count = 100, mult = 3 }, { count = 150, mult = 3 }, { count = 200, mult = 4 },
            { count = 225, mult = 2 }, { count = 250, mult = 2 } }   -- V7 : paliers au-delà du plafond (reliques +25 / +50)
D.BUILDING_CAP = 50    -- V7 §4 ter : plafond par bâtiment, relevé par étapes (voir CAP_STEPS)
-- Étapes du plafond : l'UI affiche le hint de l'étape qui correspond au plafond actuel
D.CAP_STEPS = {
    { cap = 50,  hint = "Boutique : « Plans d'agrandissement »" },
    { cap = 100, hint = "Talent (Commerce) : « Permis de bâtir »" },
    { cap = 150, hint = "Talent (Commerce) : « Charte royale »" },
    { cap = 200, hint = "Reliques d'Ascension : « Fondations des Titans », puis « Citadelle des Titans »" },
}

D.BUILDINGS = {
    { id = "peon", name = "Péon", desc = "Il travaille... travaille.",
      icon = I("Achievement_Character_Orc_Male"), baseCost = 15, growth = 1.15, gps = 0.5,
      tierNames = { "Péon syndiqué", "Contremaître", "Chef d'équipe", "Maître d'œuvre", "Grand bâtisseur", "Légende du chantier" } },
    { id = "mine", name = "Mine", desc = "Du cuivre, du fer, et parfois une pépite d'or.",
      icon = I("Trade_Mining"), baseCost = 600, growth = 1.15, gps = 3,
      tierNames = { "Mine de fer", "Mine de mithril", "Mine de thorium", "Filon d'élémentium", "Veine de titane", "Cœur de la montagne" } },
    { id = "scierie", name = "Scierie", desc = "Les arbres de Talador n'ont qu'à bien se tenir.",
      icon = I("Garrison_Building_Lumbermill"), baseCost = 20000, growth = 1.15, gps = 18,
      tierNames = { "Scierie à vapeur", "Grande scierie", "Chantier forestier", "Coupe industrielle", "Déforesteur gobelin", "Fléau des forêts" } },
    { id = "forge", name = "Forge", desc = "Le marteau chante, les lingots s'empilent.",
      icon = I("INV_Hammer_20"), baseCost = 400000, growth = 1.15, gps = 150,
      tierNames = { "Forge de guerre", "Forge noire", "Forge de Sombrefer", "Forge des Titans", "Forge élémentaire", "Forge du Néant" } },
    { id = "taverne", name = "Taverne", desc = "Une tournée générale rapporte toujours plus qu'elle ne coûte.",
      icon = I("INV_Drink_04"), baseCost = 5000000, growth = 1.15, gps = 1100,
      tierNames = { "Auberge", "Taverne bondée", "Brasserie", "Fête des Brasseurs", "Comptoir de Kezan", "Taverne légendaire" } },
    { id = "griffons", name = "Écurie de griffons", desc = "Des livraisons express aux quatre coins d'Azeroth.",
      icon = I("Ability_Mount_Gryphon_01"), baseCost = 60000000, growth = 1.15, gps = 8000,
      tierNames = { "Relais de vol", "Aire de vol", "Escadrille", "Flotte aérienne", "Route céleste", "Seigneurs du ciel" } },
    { id = "atelier", name = "Atelier gobelin", desc = "Ça explose un peu, mais ça produit beaucoup.",
      icon = I("Garrison_Building_Workshop"), baseCost = 700000000, growth = 1.15, gps = 55000,
      tierNames = { "Atelier bricolé", "Usine à vapeur", "Chaîne de montage", "Méga-usine", "Complexe du Cartel", "Mécanopole" } },
    { id = "sanctum", name = "Sanctum arcanique", desc = "Les mages transmutent le plomb en or. Littéralement.",
      icon = I("Garrison_Building_MageTower"), baseCost = 8000000000, growth = 1.15, gps = 380000,
      tierNames = { "Tour des mages", "Sanctum du Kirin Tor", "Nexus", "Puits de Soleil", "Sanctum de la Lumière", "Ordre des Titans" } },
}

---------------------------------------------------------------------------
-- Boss
---------------------------------------------------------------------------
-- V3 : les PV et récompenses viennent de MOB / BOSS_FIGHT (SPEC_V3 §2). hp et reward
-- sont gardés pour compatibilité mais ne sont plus lus ; hpMult varie un peu la difficulté.
D.BOSSES = {   -- ordre de rencontre ; noms FR officiels
    { id = "hogger",    name = "Lardeur",           icon = I("INV_Misc_Head_Gnoll_01"),             displayId = 384, npcId = 448, hpMult = 0.8,  hp = 1500,       reward = 150 },
    { id = "vancleef",  name = "Edwin VanCleef",    icon = I("Achievement_Boss_EdwinVancleef"),     displayId = 2029, npcId = 639, hpMult = 0.9,  hp = 7500,       reward = 750 },
    { id = "onyxia",    name = "Onyxia",            icon = I("Achievement_Boss_Onyxia"),            displayId = 8570, npcId = 10184, hpMult = 1.0,  hp = 37500,      reward = 3750 },
    { id = "ragnaros",  name = "Ragnaros",          icon = I("Achievement_Boss_Ragnaros"),          displayId = 11121, npcId = 11502, hpMult = 1.1,  hp = 190000,     reward = 19000 },
    { id = "nefarian",  name = "Nefarian",          icon = I("Achievement_Boss_Nefarion"),          displayId = 11380, npcId = 11583, hpMult = 1.0,  hp = 940000,     reward = 94000 },
    { id = "cthun",     name = "C'Thun",            icon = I("Achievement_Boss_CThun"),             displayId = 15556, npcId = 15589, hpMult = 1.15, hp = 4700000,    reward = 470000 },
    { id = "kelthuzad", name = "Kel'Thuzad",        icon = I("Achievement_Boss_KelThuzad_01"),      displayId = 15945, npcId = 15990, hpMult = 1.1,  hp = 23000000,   reward = 2300000 },
    { id = "illidan",   name = "Illidan Hurlorage", icon = I("Achievement_Boss_Illidan"),           displayId = 21135, npcId = 22917, hpMult = 1.2,  hp = 120000000,  reward = 12000000 },
    { id = "lichking",  name = "Le roi-liche",      icon = I("Achievement_Boss_LichKing"),          npcId = 36597, hpMult = 1.25, hp = 590000000,  reward = 59000000 },
    { id = "deathwing", name = "Aile de mort",      icon = I("Achievment_Boss_MadnessOfDeathwing"), hpMult = 1.3,  hp = 2900000000, reward = 290000000 },
}
D.BOSS_TIER_SCALE = 1e7    -- V2, plus utilisé en V3
D.BOSS_KILL_BONUS = 0.05

---------------------------------------------------------------------------
-- Zones et mobs (V3)
---------------------------------------------------------------------------
D.ZONE_SIZE  = 100
D.MOB        = { baseHP = 30, hpGrowth = 1.005, goldFactor = 0.15, maxKillsPerHit = 10,   -- V7.4 : or 0,30 -> 0,15
                 lateStart = 9, lateGrowth = 2.6,      -- V7.5 : ×2,6 (V7.4 : ×2,4 ; V6 : 18e zone, ×1,6)
                 -- V7.2 (lu par Econ.MobHP : PV × earlyMult[zone], l'or suit) : « bosse » des premières zones.
                 -- V7.4 : elle ne retombe plus après la zone 8 ; earlyMult × lateGrowth^(zone - 9) reste à 45 jusqu'à
                 -- la zone 13, puis la croissance tardive prend le relais sans marche (zones 9 à 18 : ~2 min chacune).
                 earlyMult = { 1, 5, 15, 30, 45, 45, 45, 45, 45, 17.3, 6.65, 2.56 } }   -- V7.5 : recalculé pour ×2,6
D.BOSS_FIGHT = { timer = 30, hpMult = 9, goldFactor = 3 }   -- V7 : ~20 points faibles dans la courbe (avec bossMultExp 0,5)

D.ZONES = {   -- une par boss de BOSSES, même ordre ; noms FR officiels
    { id = "elwynn", name = "Forêt d'Elwynn", mobs = {
        { name = "Loup des bois",          icon = I("Ability_Hunter_Pet_Wolf") },
        { name = "Kobold mineur",          icon = I("INV_Misc_Head_Kobold_01") },
        { name = "Gnoll Rivepatte",        icon = I("INV_Misc_Head_Gnoll_01") },
        { name = "Murloc des rivières",    icon = I("INV_Misc_Head_Murloc_01") },
        { name = "Voleur défias",          icon = I("INV_Misc_Bandana_01") },
    } },
    { id = "westfall", name = "Marche de l'Ouest", mobs = {
        { name = "Golem de moisson",       icon = I("INV_Misc_Gear_01") },
        { name = "Ouvrier défias",         icon = I("INV_Misc_Bandana_03") },
        { name = "Charognard des collines", icon = I("Ability_Hunter_Pet_Hyena") },
        { name = "Grand-trotteur",         icon = I("Ability_Hunter_Pet_Tallstrider") },
        { name = "Pirate défias",          icon = I("INV_Misc_Head_Human_01") },
    } },
    { id = "dustwallow", name = "Marécage d'Âprefange", mobs = {
        { name = "Crocilisque des marais", icon = I("Ability_Hunter_Pet_Crocolisk") },
        { name = "Raptor de Bourbefange",  icon = I("Ability_Hunter_Pet_Raptor") },
        { name = "Dragonnet noir",         icon = I("INV_Misc_Head_Dragon_Black") },
        { name = "Araignée des marais",    icon = I("Ability_Hunter_Pet_Spider") },
        { name = "Garde de la couvée",     icon = I("INV_Misc_Head_Dragon_01") },
    } },
    { id = "moltencore", name = "Cœur du Magma", mobs = {
        { name = "Chien du Magma",         icon = I("Ability_Hunter_Pet_CoreHound") },
        { name = "Élémentaire de feu",     icon = I("Spell_Fire_Elemental_Totem") },
        { name = "Rageur de lave",         icon = I("Spell_Shadow_SummonInfernal") },
        { name = "Garde du feu",           icon = I("Spell_Fire_FlameBolt") },
        { name = "Nain Sombrefer",         icon = I("INV_Misc_Head_Dwarf_02") },
    } },
    { id = "blackwing", name = "Repaire de l'Aile noire", mobs = {
        { name = "Draconide de l'Aile noire", icon = I("INV_Misc_Head_Dragon_Black") },
        { name = "Technicien de l'Aile noire", icon = I("INV_Misc_Head_Gnome_01") },
        { name = "Dragonnet chromatique",  icon = I("INV_Misc_Head_Dragon_Bronze") },
        { name = "Chef de guerre de l'Aile noire", icon = I("INV_Misc_Head_Orc_02") },
        { name = "Rejeton de la Mort",     icon = I("INV_Misc_Head_Dragon_Red") },
    } },
    { id = "ahnqiraj", name = "Ahn'Qiraj", mobs = {
        { name = "Guerrier qiraji",        icon = I("INV_Misc_AhnQirajTrinket_01") },
        { name = "Silithide de la ruche",  icon = I("Ability_Hunter_Pet_Silithid") },
        { name = "Essaim d'insectes",      icon = I("Spell_Nature_InsectSwarm") },
        { name = "Obsidienne anubisath",   icon = I("INV_Misc_AhnQirajTrinket_04") },
        { name = "Ver des sables",         icon = I("Ability_Hunter_Pet_Worm") },
    } },
    { id = "naxxramas", name = "Naxxramas", mobs = {
        { name = "Goule de Naxxramas",     icon = I("Spell_Shadow_RaiseDead") },
        { name = "Abomination recousue",   icon = I("Spell_Shadow_AbominationExplosion") },
        { name = "Guerrier nérubien",      icon = I("INV_Misc_Head_Nerubian_01") },
        { name = "Acolyte du Fléau",       icon = I("INV_Misc_Head_Undead_01") },
        { name = "Chauve-souris pestiférée", icon = I("Ability_Hunter_Pet_Bat") },
    } },
    { id = "shadowmoon", name = "Vallée d'Ombrelune", mobs = {
        { name = "Gangregarde",            icon = I("Spell_Shadow_SummonFelGuard") },
        { name = "Orc gangrené",           icon = I("INV_Misc_Head_Orc_01") },
        { name = "Chasseur corrompu",      icon = I("Spell_Shadow_SummonFelHunter") },
        { name = "Raie du Néant",          icon = I("Ability_Hunter_Pet_NetherRay") },
        { name = "Traqueur dimensionnel",  icon = I("Ability_Hunter_Pet_WarpStalker") },
    } },
    { id = "icecrown", name = "La Couronne de glace", mobs = {
        { name = "Vrykul de la Couronne",  icon = I("Achievement_Dungeon_UtgardePinnacle") },
        { name = "Val'kyr",                icon = I("Achievement_Boss_SvalaSorrowgrave") },
        { name = "Chevalier de la mort",   icon = I("Spell_DeathKnight_ClassIcon") },
        { name = "Goule affamée",          icon = I("INV_Misc_Head_Scourge_01") },
        { name = "Nérubien de la Couronne", icon = I("INV_Misc_Head_Nerubian_01") },
    } },
    { id = "twilight", name = "Hautes-terres du Crépuscule", mobs = {
        { name = "Drake du Crépuscule",    icon = I("Ability_Mount_Drake_Twilight") },
        { name = "Dévot du Crépuscule",    icon = I("Spell_Shadow_Twilight") },
        { name = "Élémentaire de terre",   icon = I("Spell_Nature_EarthElemental_Totem") },
        { name = "Dragonnet du Crépuscule", icon = I("Ability_Mount_Drake_Proto") },
        { name = "Orc Gueule-de-dragon",   icon = I("INV_Misc_Head_Orc_02") },
    } },
}

-- V7 : difficulté NG+ (niveau = prestiges depuis la dernière Ascension) ; voir l'en-tête
D.NG = {
    hpMult = 20,        -- PV des mobs (et donc des boss) × 20 par niveau NG
    bossHpMult = 1,     -- les boss héritent déjà des PV des mobs
    goldExp = 0.5,      -- or des mobs × 20^(ng × 0,5) seulement : sinon la difficulté s'annulerait
    mythicHpMult = 10,  -- V7.1 : PV mythiques × 10 par niveau NG (la base suit le record de zone DU CYCLE, sans NG)
    shardBonus = 0.10,  -- +10 % d'éclats par niveau NG : la difficulté est récompensée et l'Ascension arrive
}

D.BOSS_SPOTS = {               -- V6 : boss tué uniquement par les points faibles
    intervalMin = 0.45, intervalMax = 0.9,   -- délai entre deux apparitions (~44 points en 30 s)
    duration = 1.25,                         -- V7.2 : 1,1 -> 1,25 s (précision réelle 2/5, échantillon minuscule)
    maxActive = 3,
    size = 38,                               -- V7.2 : 34 -> 38 px
    minHits = 34,                            -- V7.5 : 25 -> 34 ; critiques et points dorés valent ×1,8 en moyenne (journal : 14 touchés pour 25) -> ~19 touchés
    gpsSeconds = 2.0,                        -- dégâts = (ClickValue + GPS × 2) × mult
    mult = 3,
    -- V7 (à lire par Econ.BossSpotDamage) : × bossMult ^ 0,5 au lieu de × bossMult. Les dégâts aux ennemis
    -- accélèrent déjà le farm (donc des zones plus résistantes) ; les appliquer en entier aux points faibles
    -- les comptait deux fois (un boss tombait en 4 à 7 points dans la courbe).
    bossMultExp = 0.5,
    costsResource = true,
}

D.BOSS_MECH = {
    weakEveryMin = 15, weakEveryMax = 30, weakDuration = 3, weakMult = 10,
    castEveryMin = 40, castEveryMax = 80, castTime = 4, healFraction = 0.25, interruptGpsSeconds = 15,
    casts = {
        { name = "Boule de feu",            icon = I("Spell_Fire_FlameBolt") },
        { name = "Soins rapides",           icon = I("Spell_Holy_FlashHeal") },
        { name = "Éclair de l'ombre",       icon = I("Spell_Shadow_ShadowBolt") },
        { name = "Nova de givre",           icon = I("Spell_Frost_FrostNova") },
        { name = "Peur",                    icon = I("Spell_Shadow_Possession") },
        { name = "Souffle de flammes",      icon = I("Spell_Fire_Fire") },
        { name = "Invocation de serviteurs", icon = I("Spell_Shadow_RaiseDead") },
    },
}

---------------------------------------------------------------------------
-- Constantes V1 conservées
---------------------------------------------------------------------------
D.CLICK    = { base = 1, gpsFraction = 0.05, bossMult = 2 }
D.BONUS    = { taxi = 3, mount = 1.5, queue = 2,
               craft = 2, fish = 2 }   -- V7.5 : artisanat (recette, désenchantement, prospection, mouture) et pêche
-- V7.5 : libellés et icônes des bonus « temps mort » (pour l'affichage ; UI.lua a sa propre liste)
D.BONUS_INFO = {
    taxi  = { label = "Vent arrière",    where = "en griffon",        icon = I("Ability_Mount_Gryphon_01") },
    mount = { label = "En selle",        where = "en monture",        icon = I("Ability_Mount_RidingHorse") },
    queue = { label = "File d'attente",  where = "en file d'attente", icon = I("INV_Misc_PocketWatch_01") },
    craft = { label = "Artisanat",       where = "en artisanat",      icon = I("Trade_BlackSmithing") },
    fish  = { label = "Pêche",           where = "à la pêche",        icon = I("Trade_Fishing") },
}
D.OFFLINE  = { rate = 0.5 }
D.PRESTIGE = { minGold = 1.2e8, shardBonus = 0.10,   -- minGold : ancienne formule (sqrt), gardé pour compatibilité
    -- V5 : éclats = floor(logMult × log10(totalGold / logMinGold) ^ logExp) × eff.shardsMult (voir l'en-tête)
    logMult = 1.2, logExp = 1.05, logMinGold = 2.5e6 }
D.TICK     = 0.2

---------------------------------------------------------------------------
-- Ressource de clic (V4) : même mécanique pour tous, habillage selon la classe
---------------------------------------------------------------------------
D.RESOURCE = { max = 100, regen = 6.5, clickCost = 5,  -- 20 clics d'affilée, puis 1,3 clic/s
               exhaustMin = 5, exhaustMax = 10 }       -- V6 : épuisement de 5 à 10 s (tirage réel)
local MANA = { name = "Mana", color = { 0.20, 0.45, 1.00 } }
D.RESOURCE_SKINS = {
    default     = MANA,
    MAGE = MANA, PRIEST = MANA, WARLOCK = MANA, PALADIN = MANA, SHAMAN = MANA, EVOKER = MANA, DRUID = MANA,
    WARRIOR     = { name = "Rage",              color = { 0.90, 0.15, 0.15 } },
    ROGUE       = { name = "Énergie",           color = { 1.00, 0.90, 0.20 } },
    MONK        = { name = "Énergie",           color = { 1.00, 0.90, 0.20 } },
    HUNTER      = { name = "Focalisation",      color = { 1.00, 0.55, 0.15 } },
    DEATHKNIGHT = { name = "Puissance runique", color = { 0.00, 0.82, 1.00 } },
    DEMONHUNTER = { name = "Fureur",            color = { 0.79, 0.26, 0.99 } },
}

---------------------------------------------------------------------------
-- Boutique (remise à zéro au prestige)
---------------------------------------------------------------------------
local function bReq(id, n) return { building = id, count = n } end
local function bEff(id, m) return { type = "building", target = id, mult = m } end

D.UPGRADES = {
    -- Bâtiments (V7.4) : ×2 à 10, 25, 50 et 100 exemplaires. Coûts calés sur la rentabilité : au moment
    -- où l'amélioration apparaît, elle se rembourse en ~2 min de son gain de production (voir l'en-tête).
    { id = "peon_tools", name = "Outils de péon", desc = "Des pioches qui ne cassent pas au premier coup. Péons ×2.",
      icon = I("INV_Pick_02"), cost = 1300, req = bReq("peon", 10), effect = bEff("peon", 2) },
    { id = "peon_union", name = "Pause syndicale", desc = "Des péons reposés travaillent deux fois mieux. Péons ×2.",
      icon = I("Achievement_Character_Orc_Male"), cost = 14000, req = bReq("peon", 25), effect = bEff("peon", 2) },
    { id = "peon_mastery", name = "Maîtres péons", desc = "Ils savent tout faire, ou presque. Péons ×2.",
      icon = I("Achievement_Character_Orc_Male"), cost = 140000, req = bReq("peon", 50), effect = bEff("peon", 2) },
    { id = "peon_legion", name = "Légion de péons", desc = "Une armée de travailleurs infatigables. Péons ×2.",
      icon = I("INV_Pick_02"), cost = 31000000, req = bReq("peon", 100), effect = bEff("peon", 2) },
    { id = "thorium_picks", name = "Pioches en thorium", desc = "Même la roche la plus dure cède. Mines ×2.",
      icon = I("Trade_Mining"), cost = 9100, req = bReq("mine", 10), effect = bEff("mine", 2) },
    { id = "mine_carts", name = "Wagonnets sur rails", desc = "Le minerai sort tout seul. Mines ×2.",
      icon = I("INV_Ore_Copper_01"), cost = 150000, req = bReq("mine", 25), effect = bEff("mine", 2) },
    { id = "deep_veins", name = "Filons profonds", desc = "On creuse là où même les nains n'osent pas. Mines ×2.",
      icon = I("INV_Ore_Copper_01"), cost = 2800000, req = bReq("mine", 50), effect = bEff("mine", 2) },
    { id = "titan_drills", name = "Foreuses titanesques", desc = "Une technologie des Titans, à peine rouillée. Mines ×2.",
      icon = I("Trade_Mining"), cost = 1.5e9, req = bReq("mine", 100), effect = bEff("mine", 2) },
    { id = "saw_blades", name = "Lames dentelées", desc = "Une scie gobeline, garantie sans doigts perdus. Scieries ×2.",
      icon = I("INV_Axe_01"), cost = 89000, req = bReq("scierie", 10), effect = bEff("scierie", 2) },
    { id = "ironwood", name = "Bois de fer", desc = "Un bois si dense qu'il se vend au poids de l'or. Scieries ×2.",
      icon = I("Garrison_Building_Lumbermill"), cost = 1100000, req = bReq("scierie", 25), effect = bEff("scierie", 2) },
    { id = "goblin_saws", name = "Scies gobelines", desc = "Plus de dents, plus de bruit, plus de planches. Scieries ×2.",
      icon = I("INV_Axe_01"), cost = 33000000, req = bReq("scierie", 50), effect = bEff("scierie", 2) },
    { id = "ancient_wood", name = "Bois des Anciens", desc = "Les Anciens n'en sauront rien. Scieries ×2.",
      icon = I("Garrison_Building_Lumbermill"), cost = 2e10, req = bReq("scierie", 100), effect = bEff("scierie", 2) },
    { id = "dwarven_anvil", name = "Enclume naine", desc = "Forgée à Forgefer, increvable. Forges ×2.",
      icon = I("Trade_BlackSmithing"), cost = 1100000, req = bReq("forge", 10), effect = bEff("forge", 2) },
    { id = "dark_iron", name = "Fer noir", desc = "Le secret des Sombrefer. Forges ×2.",
      icon = I("INV_Hammer_20"), cost = 17000000, req = bReq("forge", 25), effect = bEff("forge", 2) },
    { id = "elemental_fire", name = "Feu élémentaire", desc = "Un élémentaire de feu enchaîné sous l'enclume. Forges ×2.",
      icon = I("Spell_Fire_Elemental_Totem"), cost = 190000000, req = bReq("forge", 50), effect = bEff("forge", 2) },
    { id = "titan_forge", name = "Forge des Titans", desc = "Là où furent forgés les gardiens. Forges ×2.",
      icon = I("Trade_BlackSmithing"), cost = 1.1e11, req = bReq("forge", 100), effect = bEff("forge", 2) },
    { id = "dwarven_stout", name = "Bière naine", desc = "Les clients restent, et commandent. Tavernes ×2.",
      icon = I("INV_Drink_05"), cost = 8600000, req = bReq("taverne", 10), effect = bEff("taverne", 2) },
    { id = "brewfest", name = "Fête des Brasseurs", desc = "Une fête par semaine, c'est raisonnable. Tavernes ×2.",
      icon = I("INV_Drink_04"), cost = 130000000, req = bReq("taverne", 25), effect = bEff("taverne", 2) },
    { id = "brewmaster", name = "Maître brasseur", desc = "Une bière pandarène qui fait des miracles. Tavernes ×2.",
      icon = I("INV_Drink_05"), cost = 3.9e9, req = bReq("taverne", 50), effect = bEff("taverne", 2) },
    { id = "grand_tavern", name = "Grande taverne", desc = "La plus célèbre des Royaumes de l'Est. Tavernes ×2.",
      icon = I("INV_Drink_04"), cost = 8.5e11, req = bReq("taverne", 100), effect = bEff("taverne", 2) },
    { id = "gryphon_saddle", name = "Selles de griffon", desc = "Plus de colis par vol. Écuries ×2.",
      icon = I("Ability_Mount_Gryphon_01"), cost = 65000000, req = bReq("griffons", 10), effect = bEff("griffons", 2) },
    { id = "flight_master", name = "Maître de vol", desc = "Des itinéraires optimisés. Écuries ×2.",
      icon = I("INV_Misc_Map_01"), cost = 670000000, req = bReq("griffons", 25), effect = bEff("griffons", 2) },
    { id = "swift_gryphons", name = "Griffons rapides", desc = "Des montures d'élite, nourries au poisson frais. Écuries ×2.",
      icon = I("Ability_Mount_Gryphon_01"), cost = 1.6e10, req = bReq("griffons", 50), effect = bEff("griffons", 2) },
    { id = "sky_network", name = "Réseau céleste", desc = "Un relais de vol dans chaque hameau. Écuries ×2.",
      icon = I("INV_Misc_Map_01"), cost = 6.4e11, req = bReq("griffons", 100), effect = bEff("griffons", 2) },
    { id = "gnomish_gears", name = "Engrenages gnomes", desc = "Plus précis que les gobelins, moins explosifs. Ateliers ×2.",
      icon = I("INV_Misc_Gear_01"), cost = 480000000, req = bReq("atelier", 10), effect = bEff("atelier", 2) },
    { id = "shredders", name = "Déchiqueteuses", desc = "Elles déchiquettent, donc elles produisent. Ateliers ×2.",
      icon = I("Trade_Engineering"), cost = 6.7e9, req = bReq("atelier", 25), effect = bEff("atelier", 2) },
    { id = "mega_shredder", name = "Méga-déchiqueteuse", desc = "Plus grosse, plus bruyante, plus rentable. Ateliers ×2.",
      icon = I("Trade_Engineering"), cost = 2.1e11, req = bReq("atelier", 50), effect = bEff("atelier", 2) },
    { id = "cartel_lab", name = "Laboratoire du Cartel", desc = "Les meilleurs ingénieurs de Kezan, payés à la pièce. Ateliers ×2.",
      icon = I("INV_Misc_Gear_01"), cost = 8.4e12, req = bReq("atelier", 100), effect = bEff("atelier", 2) },
    { id = "ley_lines", name = "Lignes telluriques", desc = "Le sanctum s'abreuve au cœur d'Azeroth. Sanctums ×2.",
      icon = I("Spell_Arcane_ArcanePotency"), cost = 3.5e9, req = bReq("sanctum", 10), effect = bEff("sanctum", 2) },
    { id = "transmutation", name = "Transmutation parfaite", desc = "Plomb, fer, cuivre : tout finit en or. Sanctums ×2.",
      icon = I("Spell_Arcane_PortalDalaran"), cost = 5.3e10, req = bReq("sanctum", 25), effect = bEff("sanctum", 2) },
    { id = "arcane_well", name = "Puits arcanique", desc = "Une source de magie inépuisable. Sanctums ×2.",
      icon = I("Spell_Arcane_ArcanePotency"), cost = 1e12, req = bReq("sanctum", 50), effect = bEff("sanctum", 2) },
    { id = "kirin_tor", name = "Conseil du Kirin Tor", desc = "Six archimages valent mieux qu'un. Sanctums ×2.",
      icon = I("Spell_Arcane_PortalDalaran"), cost = 4e13, req = bReq("sanctum", 100), effect = bEff("sanctum", 2) },

    -- Synergies montantes (les anciens bâtiments nourrissent les nouveaux)
    { id = "peon_miners", name = "Péons mineurs", desc = "Chaque péon donne un coup de main à la mine : +1 % aux mines par péon.",
      icon = I("INV_Pick_02"), cost = 3900, req = bReq("mine", 10),
      effect = { type = "synergy", source = "peon", target = "mine", perUnit = 0.01 } },
    { id = "ore_to_forge", name = "Minerai pour la forge", desc = "La forge tourne au minerai frais : +1 % aux forges par mine.",
      icon = I("INV_Ore_Copper_01"), cost = 640000, req = bReq("forge", 10),
      effect = { type = "synergy", source = "mine", target = "forge", perUnit = 0.01 } },
    { id = "thirsty_smiths", name = "Forgerons assoiffés", desc = "Après la forge, la taverne : +1 % aux tavernes par forge.",
      icon = I("INV_Drink_05"), cost = 3500000, req = bReq("taverne", 10),
      effect = { type = "synergy", source = "forge", target = "taverne", perUnit = 0.01 } },
    { id = "air_freight", name = "Fret aérien", desc = "Les griffons livrent les pièces détachées : +1 % aux ateliers par écurie.",
      icon = I("Ability_Mount_Gryphon_01"), cost = 180000000, req = bReq("atelier", 10),
      effect = { type = "synergy", source = "griffons", target = "atelier", perUnit = 0.01 } },
    -- V7.4 : synergies descendantes (les nouveaux bâtiments gardent les anciens utiles)
    { id = "scaffolding", name = "Échafaudages", desc = "Les scieries fournissent les échafaudages : +4 % aux péons par scierie.",
      icon = I("Ability_Repair"), cost = 220000, req = bReq("scierie", 10),
      effect = { type = "synergy", source = "scierie", target = "peon", perUnit = 0.04 } },
    { id = "forged_picks", name = "Pics forgés", desc = "Des pics neufs à chaque fournée : +4 % aux mines par forge.",
      icon = I("INV_Pick_05"), cost = 3000000, req = bReq("forge", 10),
      effect = { type = "synergy", source = "forge", target = "mine", perUnit = 0.04 } },
    { id = "thirsty_jacks", name = "Bûcherons désaltérés", desc = "Une chope après la coupe : +4 % aux scieries par taverne.",
      icon = I("INV_Drink_17"), cost = 32000000, req = bReq("taverne", 10),
      effect = { type = "synergy", source = "taverne", target = "scierie", perUnit = 0.04 } },
    { id = "coal_flights", name = "Charbon par les airs", desc = "Les griffons livrent le charbon : +4 % aux forges par écurie.",
      icon = I("INV_Crate_04"), cost = 160000000, req = bReq("griffons", 10),
      effect = { type = "synergy", source = "griffons", target = "forge", perUnit = 0.04 } },
    { id = "goblin_taps", name = "Tireuses gobelines", desc = "La bière coule toute seule : +4 % aux tavernes par atelier.",
      icon = I("INV_Misc_Gear_08"), cost = 3.7e9, req = bReq("atelier", 10),
      effect = { type = "synergy", source = "atelier", target = "taverne", perUnit = 0.04 } },
    { id = "freight_portals", name = "Portails de fret", desc = "Les mages ouvrent des portails aux griffons : +4 % aux écuries par sanctum.",
      icon = I("Spell_Arcane_TeleportDalaran"), cost = 1.1e9, req = bReq("sanctum", 10),
      effect = { type = "synergy", source = "sanctum", target = "griffons", perUnit = 0.04 } },
    -- V7.4 : « Fondations » : tous les bâtiments jusqu'à un rang donné (liste d'effets)
    { id = "solid_foundations", name = "Fondations solides", desc = "Péons, mines et scieries ×3.",
      icon = I("INV_Stone_15"), cost = 44000000, req = bReq("forge", 25),
      effect = { bEff("peon", 3), bEff("mine", 3), bEff("scierie", 3) } },
    { id = "artisans_guild", name = "Guilde des artisans", desc = "Péons, mines, scieries, forges et tavernes ×3.",
      icon = I("Achievement_GuildPerk_WorkingOvertime"), cost = 3.5e9, req = bReq("griffons", 25),
      effect = { bEff("peon", 3), bEff("mine", 3), bEff("scierie", 3), bEff("forge", 3), bEff("taverne", 3) } },
    { id = "grand_work", name = "Grand œuvre d'Azeroth", desc = "Tous les bâtiments ×2.",
      icon = I("Spell_Arcane_Arcane04"), cost = 2e11, req = bReq("sanctum", 25),
      effect = { bEff("peon", 2), bEff("mine", 2), bEff("scierie", 2), bEff("forge", 2), bEff("taverne", 2), bEff("griffons", 2), bEff("atelier", 2), bEff("sanctum", 2) } },

    -- Clic
    { id = "strong_arm",     name = "Bras musclé",             desc = "Clics ×2.",
      icon = I("INV_Gauntlets_04"),          cost = 500,          req = { clicks = 100 },     effect = { type = "click", mult = 2 } },
    { id = "foreman_eye",    name = "Œil du contremaître",     desc = "Chaque clic rapporte en plus 2 % de la production par seconde.",
      icon = I("INV_Misc_Spyglass_02"),      cost = 20000,        req = { clicks = 500 },     effect = { type = "clickGps", add = 0.02 } },
    { id = "titan_grip",     name = "Poigne de titan",         desc = "Clics ×3.",
      icon = I("INV_Gauntlets_29"),          cost = 2000000,      req = { clicks = 2000 },    effect = { type = "click", mult = 3 } },

    -- Boss, point faible, rares, sorts
    { id = "sharpened",      name = "Lames aiguisées",         desc = "Dégâts aux ennemis (mobs et boss) ×1,5.",
      icon = I("INV_Sword_04"),              cost = 1500,         req = { bossKillsTotal = 2 }, effect = { type = "boss", mult = 1.5 } },
    { id = "raid_tactics",   name = "Tactique de raid",        desc = "Dégâts aux ennemis (mobs et boss) ×2.",
      icon = I("Ability_Warrior_BattleShout"), cost = 1000000,    req = { bossKillsTotal = 8 }, effect = { type = "boss", mult = 2 } },
    { id = "weak_spot",      name = "Œil de lynx",             desc = "Coups critiques sur le point faible ×1,5.",
      icon = I("Ability_Hunter_SniperShot"), cost = 8000,         req = { bossKillsTotal = 3 }, effect = { type = "weak", mult = 1.5 } },
    { id = "rare_hunter",    name = "Pisteur de rares",        desc = "Rares 20 % plus fréquents, récompenses ×1,5.",
      icon = I("Ability_Tracking"),          cost = 40000,        req = { bossKillsTotal = 4 }, effect = { type = "rare", reward = 1.5, freq = 1.2 } },
    { id = "arcane_focus",   name = "Focalisation arcanique",  desc = "Recharge des sorts -20 %.",
      icon = I("Spell_Holy_MagicalSentry"),  cost = 400000,       req = { bossKillsTotal = 6 }, effect = { type = "spell", cdMult = 0.8, durMult = 1 } },

    -- V4 : ressource, critique, or des mobs, chrono du boss, butin
    { id = "deep_reserves",   name = "Réserves profondes",     desc = "+50 au maximum de ressource.",
      icon = I("INV_Potion_137"),            cost = 2000,         req = { clicks = 300 },           effect = { type = "resource", max = 50 } },
    { id = "second_wind",     name = "Second souffle",         desc = "+1 de régénération de ressource par seconde.",
      icon = I("Ability_Druid_Dash"),        cost = 50000,        req = { clicks = 1000 },          effect = { type = "resource", regen = 1 } },
    { id = "economy_motion",  name = "Économie de mouvement",  desc = "Les clics coûtent 15 % de ressource en moins.",
      icon = I("Ability_Rogue_Sprint"),      cost = 5000000,      req = { clicks = 3000 },          effect = { type = "resource", cost = 0.85 } },
    { id = "keen_edge",       name = "Fil acéré",              desc = "+5 % de chance de coup critique au clic (×2).",
      icon = I("Ability_CriticalStrike"),    cost = 10000,        req = { bossKillsTotal = 3 },     effect = { type = "crit", chance = 0.05 } },
    { id = "deadly_strikes",  name = "Coups mortels",          desc = "Les critiques font ×3 au lieu de ×2.",
      icon = I("Ability_Warrior_SavageBlow"), cost = 50000000,    req = { bossKillsTotal = 12 },    effect = { type = "crit", mult = 1 } },
    { id = "precision",       name = "Précision chirurgicale", desc = "+5 % de chance de coup critique au clic.",
      icon = I("Ability_Rogue_Eviscerate"),  cost = 1000000000,   req = { clicks = 8000 },          effect = { type = "crit", chance = 0.05 } },
    { id = "looting",         name = "Fouille des dépouilles", desc = "Or des mobs ×1,25.",
      icon = I("INV_Misc_Coin_03"),          cost = 25000,        req = { lifetimeGold = 50000 },   effect = { type = "mobGold", mult = 1.25 } },
    { id = "bounty",          name = "Prime de chasse",        desc = "Or des mobs ×1,5.",
      icon = I("INV_Misc_Coin_05"),          cost = 300000000,    req = { lifetimeGold = 1e9 },     effect = { type = "mobGold", mult = 1.5 } },
    { id = "bronze_hourglass", name = "Sablier de bronze",     desc = "+5 s au chrono des boss.",
      icon = I("INV_Misc_PocketWatch_02"),   cost = 100000,       req = { bossKillsTotal = 5 },     effect = { type = "bossTimer", add = 5 } },
    { id = "borrowed_time",   name = "Temps emprunté",         desc = "+5 s au chrono des boss.",
      icon = I("Spell_Holy_BorrowedTime"),   cost = 1000000000,   req = { bossKillsTotal = 15 },    effect = { type = "bossTimer", add = 5 } },
    { id = "treasure_map",    name = "Carte au trésor",        desc = "Butin des boss 30 % plus fréquent et un peu meilleur.",
      icon = I("INV_Box_02"),                cost = 3000000,      req = { bossKillsTotal = 7 },     effect = { type = "loot", chance = 1.3, rarity = 1.2 } },

    -- V7 : plafond des bâtiments 50 -> 100 (le péon atteint 50 vers la zone 12)
    { id = "expansion_plans", name = "Plans d'agrandissement",  desc = "Plafond : bâtiments limités à 100 au lieu de 50 (+50). Remis à zéro au prestige.",
      icon = I("INV_Misc_Note_01"),          cost = 5000000,      req = { building = "peon", count = 50 }, effect = { type = "cap", add = 50 } },

    -- Global, temps mort, hors-ligne
    { id = "garrison_ledger", name = "Registre de garnison",   desc = "Une comptabilité impeccable. Production globale ×1,25.",
      icon = I("INV_Misc_Book_09"),          cost = 5000000,      req = { lifetimeGold = 20000000 }, effect = { type = "gps", mult = 1.25 } },
    { id = "tailwind",       name = "Vent arrière",            desc = "+1 au multiplicateur en griffon.",
      icon = I("Ability_Mount_Gryphon_01"),  cost = 100000,       req = { lifetimeGold = 200000 },   effect = { type = "bonus", target = "taxi", add = 1 } },
    { id = "queue_snacks",   name = "Casse-croûte de file",    desc = "+0,5 au multiplicateur en file d'attente.",
      icon = I("INV_Misc_PocketWatch_01"),   cost = 1000000,      req = { lifetimeGold = 2000000 },  effect = { type = "bonus", target = "queue", add = 0.5 } },
    { id = "night_shift",    name = "Équipe de nuit",          desc = "+10 % de production hors-ligne et +4 h de plafond.",
      icon = I("Spell_Nature_Sleep"),        cost = 500000,       req = { lifetimeGold = 1000000 },  effect = { type = "offline", rate = 0.10, capHours = 4 } },
}

---------------------------------------------------------------------------
-- Talents (éclats de prestige, permanents)
---------------------------------------------------------------------------
D.BRANCHES = {
    { id = "war",    name = "Guerre",   icon = I("Ability_DualWield") },
    { id = "trade",  name = "Commerce", icon = I("INV_Misc_Coin_04") },
    { id = "travel", name = "Voyage",   icon = I("INV_Misc_Map_01") },
}

D.TALENTS = {
    -- Guerre : clic, boss, sorts
    { id = "war_1", branch = "war", row = 1, name = "Poigne de fer",        desc = "Clics +10 % par rang.",
      icon = I("INV_Gauntlets_04"), maxRank = 5, cost = 1, effect = { type = "click", mult = 1.10 } },
    { id = "war_2", branch = "war", row = 2, name = "Tueur de boss",        desc = "Dégâts aux ennemis +25 % par rang.",
      icon = I("Ability_Warrior_Decisivestrike"), maxRank = 3, cost = 1, req = { talent = "war_1", rank = 2 },
      effect = { type = "boss", mult = 1.25 } },
    { id = "war_3", branch = "war", row = 3, name = "Coup précis",          desc = "Critique du point faible +20 % par rang.",
      icon = I("Ability_Hunter_SniperShot"), maxRank = 3, cost = 1, req = { talent = "war_2", rank = 1 },
      effect = { type = "weak", mult = 1.20 } },
    { id = "war_4", branch = "war", row = 4, name = "Main du maître",       desc = "Chaque clic rapporte +1 % de la production par seconde, par rang.",
      icon = I("Ability_Rogue_Ambush"), maxRank = 3, cost = 1, req = { talent = "war_3", rank = 1 },
      effect = { type = "clickGps", add = 0.01 } },
    { id = "war_5", branch = "war", row = 5, name = "Chef de guerre",       desc = "Recharge des sorts -10 % et durée +10 % par rang.",
      icon = I("Ability_Warrior_BattleShout"), maxRank = 2, cost = 1, req = { talent = "war_4", rank = 1 },
      effect = { type = "spell", cdMult = 0.90, durMult = 1.10 } },
    { id = "war_6", branch = "war", row = 6, name = "Frappe meurtrière",    desc = "+3 % de chance de coup critique au clic par rang.",
      icon = I("Ability_Warrior_Rampage"), maxRank = 3, cost = 1, req = { talent = "war_5", rank = 1 },
      effect = { type = "crit", chance = 0.03 } },
    { id = "war_7", branch = "war", row = 7, name = "Discipline",           desc = "Les clics coûtent 5 % de ressource en moins par rang.",
      icon = I("Ability_Warrior_InnerRage"), maxRank = 3, cost = 1, req = { talent = "war_6", rank = 1 },
      effect = { type = "resource", cost = 0.95 } },
    -- Commerce : production, rares, hors-ligne
    { id = "trade_1", branch = "trade", row = 1, name = "Sens des affaires", desc = "Production +5 % par rang.",
      icon = I("INV_Misc_Coin_02"), maxRank = 5, cost = 1, effect = { type = "gps", mult = 1.05 } },
    { id = "trade_cap1", branch = "trade", row = 1, name = "Permis de bâtir", desc = "Plafond : bâtiments limités à 150 au lieu de 100 (+50).",
      icon = I("Garrison_Building_TradingPost"), maxRank = 1, cost = 1, effect = { type = "cap", add = 50 } },
    { id = "trade_2", branch = "trade", row = 2, name = "Chasseur de primes", desc = "Récompenses des rares +20 % et fréquence +10 % par rang.",
      icon = I("Ability_Tracking"), maxRank = 3, cost = 1, req = { talent = "trade_1", rank = 2 },
      effect = { type = "rare", reward = 1.20, freq = 1.10 } },
    { id = "trade_3", branch = "trade", row = 3, name = "Contrats de nuit",  desc = "Hors-ligne : +5 % de taux et +2 h de plafond par rang.",
      icon = I("Spell_Nature_Sleep"), maxRank = 4, cost = 1, req = { talent = "trade_2", rank = 1 },
      effect = { type = "offline", rate = 0.05, capHours = 2 } },
    { id = "trade_4", branch = "trade", row = 4, name = "Cartel de Kezan",   desc = "Production +10 % par rang.",
      icon = I("Achievement_GoblinHead"), maxRank = 3, cost = 1, req = { talent = "trade_3", rank = 1 },
      effect = { type = "gps", mult = 1.10 } },
    { id = "trade_cap2", branch = "trade", row = 4, name = "Charte royale", desc = "Plafond : bâtiments limités à 200 au lieu de 150 (+50).",
      icon = I("Garrison_Building_Barn"), maxRank = 1, cost = 2, req = { talent = "trade_3", rank = 1 }, effect = { type = "cap", add = 50 } },
    { id = "trade_5", branch = "trade", row = 5, name = "Prince marchand",   desc = "Les péons dopent les ateliers : +1 % aux ateliers par péon.",
      icon = I("INV_Misc_Coin_04"), maxRank = 1, cost = 1, req = { talent = "trade_4", rank = 1 },
      effect = { type = "synergy", source = "peon", target = "atelier", perUnit = 0.01 } },
    { id = "trade_6", branch = "trade", row = 6, name = "Dépeceur",          desc = "Or des mobs +15 % par rang.",
      icon = I("INV_Misc_Pelt_Wolf_01"), maxRank = 3, cost = 1, req = { talent = "trade_5", rank = 1 },
      effect = { type = "mobGold", mult = 1.15 } },
    { id = "trade_7", branch = "trade", row = 7, name = "Œil du collectionneur", desc = "Butin des boss +15 % par rang, et un peu meilleur.",
      icon = I("INV_Misc_Gem_01"), maxRank = 2, cost = 1, req = { talent = "trade_6", rank = 1 },
      effect = { type = "loot", chance = 1.15, rarity = 1.1 } },
    -- Voyage : temps mort
    { id = "travel_1", branch = "travel", row = 1, name = "Vol de nuit",     desc = "+0,5 au multiplicateur en griffon par rang.",
      icon = I("Ability_Mount_Gryphon_01"), maxRank = 3, cost = 1, effect = { type = "bonus", target = "taxi", add = 0.5 } },
    { id = "travel_2", branch = "travel", row = 2, name = "Cavalier",        desc = "+0,25 au multiplicateur en monture par rang.",
      icon = I("Ability_Mount_RidingHorse"), maxRank = 4, cost = 1, req = { talent = "travel_1", rank = 1 },
      effect = { type = "bonus", target = "mount", add = 0.25 } },
    { id = "travel_3", branch = "travel", row = 3, name = "Patience",        desc = "+0,25 au multiplicateur en file d'attente par rang.",
      icon = I("INV_Misc_PocketWatch_01"), maxRank = 4, cost = 1, req = { talent = "travel_2", rank = 1 },
      effect = { type = "bonus", target = "queue", add = 0.25 } },
    { id = "travel_4", branch = "travel", row = 4, name = "Pierre de foyer", desc = "Hors-ligne : +5 % de taux et +1 h de plafond par rang.",
      icon = I("INV_Misc_Rune_01"), maxRank = 3, cost = 1, req = { talent = "travel_3", rank = 1 },
      effect = { type = "offline", rate = 0.05, capHours = 1 } },
    { id = "travel_5", branch = "travel", row = 5, name = "Grand voyageur",  desc = "Production +15 %.",
      icon = I("INV_Misc_Map_01"), maxRank = 1, cost = 1, req = { talent = "travel_4", rank = 1 },
      effect = { type = "gps", mult = 1.15 } },
    { id = "travel_6", branch = "travel", row = 6, name = "Méditation",      desc = "+0,5 de régénération de ressource par seconde, par rang.",
      icon = I("Spell_Nature_Rejuvenation"), maxRank = 3, cost = 1, req = { talent = "travel_5", rank = 1 },
      effect = { type = "resource", regen = 0.5 } },
    { id = "travel_7", branch = "travel", row = 7, name = "Course contre la montre", desc = "+3 s au chrono des boss par rang.",
      icon = I("INV_Misc_PocketWatch_01"), maxRank = 2, cost = 1, req = { talent = "travel_6", rank = 1 },
      effect = { type = "bossTimer", add = 3 } },
}

---------------------------------------------------------------------------
-- Sorts actifs (mécaniques figées par kind)
---------------------------------------------------------------------------
D.SPELLS = {
    { id = "heroism",    kind = "gps",       mult = 2, duration = 30, cooldown = 600, unlock = { bossKillsTotal = 3 },
      name = "Héroïsme",          icon = I("Ability_Shaman_Heroism"),
      desc = "Production ×2 pendant 30 s." },
    { id = "goldrain",   kind = "instant",   gpsSeconds = 120,         cooldown = 900, unlock = { bossKillsTotal = 6 },
      name = "Pluie d'or",        icon = I("INV_Misc_Coin_17"),
      desc = "Gagne immédiatement 2 min de production." },
    { id = "bladestorm", kind = "autoclick", cps = 10, duration = 10,  cooldown = 300, unlock = { bossKillsTotal = 1 },
      name = "Tempête de lames",  icon = I("Ability_Warrior_Bladestorm"),
      desc = "10 clics automatiques par seconde pendant 10 s." },
    { id = "focus",      kind = "click",     mult = 5, duration = 20,  cooldown = 480, unlock = { bossKillsTotal = 10 },
      name = "Concentration",     icon = I("Spell_Holy_MindVision"),
      desc = "Clics ×5 pendant 20 s." },
}

---------------------------------------------------------------------------
-- Mobs rares
---------------------------------------------------------------------------
D.RARE = { intervalMin = 120, intervalMax = 240, duration = 10,
    goldRampZones = 10 }   -- V7.2 (moteur) : or des rares × min(1, zone / 10) ; en zone 1, 40 s de production au lieu de 400
D.RARES = {
    { id = "golden_murloc", name = "Murloc doré",         icon = I("INV_Misc_Head_Murloc_01"), weight = 40,
      reward = { type = "gold", gpsSeconds = 400, min = 200 } },
    { id = "goblin_thief",  name = "Voleur gobelin",      icon = I("Achievement_GoblinHead"),  weight = 25,
      reward = { type = "frenzy", mult = 7, duration = 20 } },
    { id = "kobold_candle", name = "Kobold à la bougie",  icon = I("INV_Misc_Candle_01"),      weight = 25,
      reward = { type = "clickFrenzy", mult = 10, duration = 12 } },
    { id = "treasure_imp",  name = "Diablotin du trésor", icon = I("Spell_Shadow_SummonImp"),  weight = 10,
      reward = { type = "loot", rarityMin = 4 } },
}

---------------------------------------------------------------------------
-- Butin
---------------------------------------------------------------------------
D.LOOT = {
    dropChance = 0.35, bagSize = 24,
    rarityWeights  = { [2] = 60, [3] = 28, [4] = 10, [5] = 2 },
    -- V4 bis : 14 emplacements au lieu de 4 -> puissance par objet réduite (~×0,6) pour que
    -- l'équipement complet ne vaille pas 3,5 fois l'ancien
    rarityPower    = { [2] = 0.03, [3] = 0.06, [4] = 0.11, [5] = 0.18 },
    tierPower      = 0.5,
    sellGpsSeconds = { [2] = 30, [3] = 60, [4] = 180, [5] = 600 },
    -- 14 emplacements façon fiche de perso (ordre d'affichage) ; noun = nom des pièces de set
    slots = {
        { id = "head",     name = "Tête",            noun = "Heaume",      stats = { "gps", "crit" } },
        { id = "neck",     name = "Cou",             noun = "Pendentif",   stats = { "rare", "mobGold" } },
        { id = "shoulder", name = "Épaules",         noun = "Épaulières",  stats = { "boss", "gps" } },
        { id = "back",     name = "Dos",             noun = "Cape",        stats = { "regen", "gps" } },
        { id = "chest",    name = "Torse",           noun = "Cuirasse",    stats = { "gps", "regen" } },
        { id = "wrist",    name = "Poignets",        noun = "Brassards",   stats = { "click", "regen" } },
        { id = "hands",    name = "Mains",           noun = "Gantelets",   stats = { "click", "crit" } },
        { id = "waist",    name = "Taille",          noun = "Ceinture",    stats = { "gps", "mobGold" } },
        { id = "legs",     name = "Jambes",          noun = "Jambières",   stats = { "gps", "boss" } },
        { id = "feet",     name = "Pieds",           noun = "Bottes",      stats = { "regen", "rare" } },
        { id = "ring",     name = "Doigt",           noun = "Anneau",      stats = { "click", "gps", "mobGold" } },
        { id = "trinket",  name = "Bijou",           noun = "Breloque",    stats = { "gps", "rare", "regen" } },
        { id = "weapon",   name = "Arme principale", noun = "Lame",        stats = { "click", "boss", "crit" } },
        { id = "offhand",  name = "Main gauche",     noun = "Tome",        stats = { "boss", "crit" } },
    },
    names = {
        head = {
            { name = "Heaume de contremaître",    icon = I("INV_Helmet_03") },
            { name = "Casque de mineur",          icon = I("INV_Helmet_01") },
            { name = "Capuche de l'enchanteur",   icon = I("INV_Helmet_08") },
            { name = "Couronne de la garnison",   icon = I("INV_Helmet_24") },
        },
        neck = {
            { name = "Pendentif du prospecteur",  icon = I("INV_Jewelry_Necklace_01") },
            { name = "Collier de crocs",          icon = I("INV_Jewelry_Necklace_02") },
            { name = "Médaillon du marchand",     icon = I("INV_Jewelry_Necklace_07") },
            { name = "Amulette de l'aube",        icon = I("INV_Jewelry_Amulet_01") },
        },
        shoulder = {
            { name = "Épaulières de la garde",    icon = I("INV_Shoulder_01") },
            { name = "Spallières du forgeron",    icon = I("INV_Shoulder_02") },
            { name = "Mantelet de l'éclaireur",   icon = I("INV_Shoulder_05") },
            { name = "Épaulières de guerre",      icon = I("INV_Shoulder_10") },
        },
        back = {
            { name = "Cape du voyageur",          icon = I("INV_Misc_Cape_01") },
            { name = "Pèlerine de la garnison",   icon = I("INV_Misc_Cape_02") },
            { name = "Cape du maître de vol",     icon = I("INV_Misc_Cape_05") },
            { name = "Drapé de l'enchanteur",     icon = I("INV_Misc_Cape_18") },
        },
        chest = {
            { name = "Tablier de forgeron",       icon = I("INV_Chest_Cloth_21") },
            { name = "Cotte de mailles de péon",  icon = I("INV_Chest_Chain") },
            { name = "Cuirasse de la garde",      icon = I("INV_Chest_Plate01") },
            { name = "Robe de l'enchanteur",      icon = I("INV_Chest_Cloth_17") },
            { name = "Gilet de cuir clouté",      icon = I("INV_Chest_Leather_01") },
        },
        wrist = {
            { name = "Brassards du mineur",       icon = I("INV_Bracer_07") },
            { name = "Protège-poignets de cuir",  icon = I("INV_Bracer_01") },
            { name = "Bracelets de mithril",      icon = I("INV_Bracer_04") },
        },
        hands = {
            { name = "Gants de forge",            icon = I("INV_Gauntlets_04") },
            { name = "Gantelets du contremaître", icon = I("INV_Gauntlets_05") },
            { name = "Mitaines de l'artisan",     icon = I("INV_Gauntlets_01") },
            { name = "Poignes de titan",          icon = I("INV_Gauntlets_29") },
        },
        waist = {
            { name = "Ceinture de bourse",        icon = I("INV_Belt_01") },
            { name = "Ceinturon de la garde",     icon = I("INV_Belt_03") },
            { name = "Cordelière du marchand",    icon = I("INV_Belt_05") },
            { name = "Sangle à outils",           icon = I("INV_Belt_13") },
        },
        legs = {
            { name = "Pantalon de travail",       icon = I("INV_Pants_01") },
            { name = "Jambières de cuir",         icon = I("INV_Pants_02") },
            { name = "Grègues de l'enchanteur",   icon = I("INV_Pants_06") },
            { name = "Cuissards de la garde",     icon = I("INV_Pants_Plate_05") },
        },
        feet = {
            { name = "Bottes de voyageur",        icon = I("INV_Boots_05") },
            { name = "Bottes de mineur",          icon = I("INV_Boots_01") },
            { name = "Sandales du pèlerin",       icon = I("INV_Boots_03") },
            { name = "Solerets de la garde",      icon = I("INV_Boots_07") },
        },
        ring = {
            { name = "Anneau du marchand",        icon = I("INV_Jewelry_Ring_01") },
            { name = "Chevalière du contremaître", icon = I("INV_Jewelry_Ring_03") },
            { name = "Bague de mithril",          icon = I("INV_Jewelry_Ring_05") },
            { name = "Sceau du Kirin Tor",        icon = I("INV_Jewelry_Ring_26") },
            { name = "Anneau du cartel",          icon = I("INV_Jewelry_Ring_14") },
        },
        trinket = {
            { name = "Patte de lapin",            icon = I("INV_Misc_Foot_Kodo") },
            { name = "Boussole du prospecteur",   icon = I("INV_Misc_PocketWatch_01") },
            { name = "Idole du trésor",           icon = I("INV_Misc_Idol_03") },
            { name = "Rouage porte-bonheur",      icon = I("INV_Misc_Gear_01") },
            { name = "Fiole de chance liquide",   icon = I("INV_Potion_54") },
        },
        weapon = {
            { name = "Marteau de forge",          icon = I("INV_Hammer_20") },
            { name = "Pioche de contremaître",    icon = I("INV_Pick_02") },
            { name = "Lame de la garnison",       icon = I("INV_Sword_04") },
            { name = "Masse de Forgefer",         icon = I("INV_Mace_01") },
            { name = "Bâton du Kirin Tor",        icon = I("INV_Staff_08") },
        },
        offhand = {
            { name = "Bouclier de la garnison",   icon = I("INV_Shield_01") },
            { name = "Pavois de Forgefer",        icon = I("INV_Shield_04") },
            { name = "Rondache du gardien",       icon = I("INV_Shield_06") },
            { name = "Orbe de l'arcaniste",       icon = I("INV_Misc_Orb_01") },
            { name = "Grimoire du Kirin Tor",     icon = I("INV_Misc_Book_11") },
        },
    },
    -- (en plus de la SPEC, facultatif) suffixes « à la WoW » pour les verts et les bleus
    suffixes = { "du singe", "de l'ours", "de l'aigle", "du faucon", "de la baleine",
                 "du tigre", "du sanglier", "du hibou", "du sorcier", "du guérisseur" },
    -- (en plus de la SPEC, facultatif) noms des objets légendaires (orange), par emplacement
    legendaries = {
        weapon  = { name = "Lame-tonnerre, épée bénie du Cherchevent", icon = I("INV_Sword_39") },
        chest   = { name = "Égide des Titans",                          icon = I("INV_Chest_Plate16") },
        trinket = { name = "Cœur de la montagne",                       icon = I("INV_Misc_Gem_Pearl_04") },
        ring    = { name = "Alliance éternelle de Nozdormu",            icon = I("INV_Jewelry_Ring_36") },
        head    = { name = "Couronne du roi-liche",                     icon = I("INV_Helmet_25") },
        offhand = { name = "Égide de Forgefer",                         icon = I("INV_Shield_06") },
    },

    -- V4 bis : sets (comme les sets de tier). suffix = fin du nom des pièces ; zone = zone minimale.
    setChance = 0.15,
    sets = {
        { id = "forgeron", name = "Panoplie du Maître-forgeron", suffix = "du Maître-forgeron",
          slots = { "head", "shoulder", "chest", "hands", "legs" },
          bonus = { [2] = { type = "gps", mult = 1.10 }, [4] = { type = "resource", regen = 4 } } },
        { id = "voyageur", name = "Atours du maître de vol", suffix = "du maître de vol", zone = 2,
          slots = { "neck", "back", "wrist", "waist", "feet" },
          bonus = { [2] = { type = "bonus", target = "taxi", add = 0.5 }, [4] = { type = "offline", rate = 0.10, capHours = 2 } } },
        { id = "prospecteur", name = "Tenue du prospecteur", suffix = "du prospecteur", zone = 3,
          slots = { "head", "wrist", "waist", "feet", "trinket" },
          bonus = { [2] = { type = "mobGold", mult = 1.15 }, [4] = { type = "rare", reward = 1.3, freq = 1.15 } } },
        { id = "pourfendeur", name = "Harnois du pourfendeur", suffix = "du pourfendeur", zone = 5,
          slots = { "shoulder", "chest", "hands", "legs", "weapon" },
          bonus = { [2] = { type = "boss", mult = 1.20 }, [4] = { type = "crit", chance = 0.05, mult = 0.5 } } },
        { id = "kirintor", name = "Régalia du Kirin Tor", suffix = "du Kirin Tor", zone = 7,
          slots = { "head", "neck", "back", "offhand", "ring" },
          bonus = { [2] = { type = "resource", max = 50, cost = 0.9 }, [4] = { type = "spell", cdMult = 0.85, durMult = 1.15 } } },
        { id = "ailenoire", name = "Tenue de l'Aile noire", suffix = "de l'Aile noire", zone = 10,
          slots = { "shoulder", "back", "hands", "legs", "feet" },
          bonus = { [2] = { type = "bossTimer", add = 5 }, [4] = { type = "loot", chance = 1.3, rarity = 1.25 } } },
    },
}

---------------------------------------------------------------------------
-- Hauts faits (permanents) : reward = + reward à la production, additif
---------------------------------------------------------------------------
D.ACHIEVEMENTS = {
    { id = "click_100",    name = "Premier coup de pioche", desc = "Cliquer 100 fois",                icon = I("INV_Pick_02"),                stat = "clicks",         value = 100,    reward = 0.01 },
    { id = "click_1k",     name = "Index musclé",           desc = "Cliquer 1 000 fois",              icon = I("INV_Gauntlets_04"),           stat = "clicks",         value = 1000,   reward = 0.02 },
    { id = "click_10k",    name = "Tendinite",              desc = "Cliquer 10 000 fois",             icon = I("INV_Gauntlets_29"),           stat = "clicks",         value = 10000,  reward = 0.03 },
    { id = "gold_1e4",     name = "Petite bourse",          desc = "Gagner 10 000 po au total",       icon = I("INV_Misc_Coin_01"),           stat = "lifetimeGold",   value = 1e4,    reward = 0.01 },
    { id = "gold_1e6",     name = "Millionnaire",           desc = "Gagner 1 M po au total",          icon = I("INV_Misc_Coin_02"),           stat = "lifetimeGold",   value = 1e6,    reward = 0.02 },
    { id = "gold_1e8",     name = "Banquier gobelin",       desc = "Gagner 100 M po au total",        icon = I("INV_Misc_Coin_04"),           stat = "lifetimeGold",   value = 1e8,    reward = 0.03 },
    { id = "gold_1e10",    name = "Prince marchand",        desc = "Gagner 10 Md po au total",        icon = I("INV_Misc_Coin_17"),           stat = "lifetimeGold",   value = 1e10,   reward = 0.04 },
    { id = "gold_1e12",    name = "Fortune de Kezan",       desc = "Gagner 1 B po au total",          icon = I("Achievement_GoblinHead"),     stat = "lifetimeGold",   value = 1e12,   reward = 0.05 },
    { id = "boss_1",       name = "Lardeur mord la poussière", desc = "Vaincre un boss",              icon = I("INV_Misc_Head_Gnoll_01"),     stat = "bossKillsTotal", value = 1,      reward = 0.01 },
    { id = "boss_10",      name = "Héros d'Azeroth",        desc = "Vaincre 10 boss",                 icon = I("Achievement_Boss_Ragnaros"),  stat = "bossKillsTotal", value = 10,     reward = 0.02 },
    { id = "boss_25",      name = "Vétéran des raids",      desc = "Vaincre 25 boss",                 icon = I("Achievement_Boss_Illidan"),   stat = "bossKillsTotal", value = 25,     reward = 0.03 },
    { id = "boss_50",      name = "Pourfendeur de dieux",   desc = "Vaincre 50 boss",                 icon = I("Achievement_Boss_LichKing"),  stat = "bossKillsTotal", value = 50,     reward = 0.05 },
    { id = "mobs_1k",      name = "Nettoyeur de zone",      desc = "Tuer 1 000 mobs",                 icon = I("Ability_Hunter_Pet_Wolf"),    stat = "mobKills",       value = 1000,   reward = 0.01 },
    { id = "mobs_10k",     name = "Fléau des campagnes",    desc = "Tuer 10 000 mobs",                icon = I("INV_Misc_Head_Kobold_01"),    stat = "mobKills",       value = 10000,  reward = 0.02 },
    { id = "mobs_1m",      name = "Moissonneur",            desc = "Tuer 1 000 000 de mobs",          icon = I("Spell_Shadow_DeathCoil"),     stat = "mobKills",       value = 1000000, reward = 0.04 },
    { id = "mobs_100k",    name = "Exterminateur",          desc = "Tuer 100 000 mobs",               icon = I("Spell_Shadow_RaiseDead"),     stat = "mobKills",       value = 100000, reward = 0.03 },
    { id = "prestige_1",   name = "Faveur des Titans",      desc = "Faire un prestige",               icon = I("Spell_Holy_MagicalSentry"),   stat = "prestiges",      value = 1,      reward = 0.02 },
    { id = "prestige_5",   name = "Élu des Titans",         desc = "Faire 5 prestiges",               icon = I("Spell_Arcane_ArcanePotency"), stat = "prestiges",      value = 5,      reward = 0.04 },
    { id = "rare_1",       name = "Chasseur de rares",      desc = "Attraper un rare",                icon = I("INV_Misc_Head_Murloc_01"),    stat = "raresCaught",    value = 1,      reward = 0.01 },
    { id = "rare_25",      name = "Collectionneur",         desc = "Attraper 25 rares",               icon = I("Ability_Tracking"),           stat = "raresCaught",    value = 25,     reward = 0.02 },
    { id = "rare_100",     name = "Traqueur de légendes",   desc = "Attraper 100 rares",              icon = I("Spell_Shadow_SummonImp"),     stat = "raresCaught",    value = 100,    reward = 0.03 },
    { id = "weak_50",      name = "Œil de faucon",          desc = "Toucher 50 points faibles",       icon = I("Ability_Hunter_SniperShot"),  stat = "weakHits",       value = 50,     reward = 0.02 },
    { id = "interrupt_25", name = "Coup de pied bien placé", desc = "Interrompre 25 incantations",    icon = I("Ability_Kick"),               stat = "interrupts",     value = 25,     reward = 0.02 },
    { id = "spells_50",    name = "Lanceur de sorts",       desc = "Lancer 50 sorts",                 icon = I("Spell_Holy_MindVision"),      stat = "spellsCast",     value = 50,     reward = 0.02 },
    { id = "loot_10",      name = "Ramasse-tout",           desc = "Ramasser 10 objets",              icon = I("INV_Misc_Bag_10"),            stat = "itemsLooted",    value = 10,     reward = 0.01 },
    { id = "loot_50",      name = "Seigneur du butin",      desc = "Ramasser 50 objets",              icon = I("INV_Misc_Bag_11"),            stat = "itemsLooted",    value = 50,     reward = 0.02 },
    { id = "taxi_1e6",     name = "Maître de vol",          desc = "Gagner 1 M po en griffon",        icon = I("Ability_Mount_Gryphon_01"),   stat = "taxiGold",       value = 1e6,    reward = 0.02 },
    { id = "mount_1e6",    name = "Cavalier émérite",       desc = "Gagner 1 M po en monture",        icon = I("Ability_Mount_RidingHorse"),  stat = "mountGold",      value = 1e6,    reward = 0.02 },
    { id = "queue_1e6",    name = "Patience récompensée",   desc = "Gagner 1 M po en file d'attente", icon = I("INV_Misc_PocketWatch_01"),    stat = "queueGold",      value = 1e6,    reward = 0.02 },
    -- V7.5 : stats craftGold / fishGold (Codeur 1)
    { id = "craft_1e6",    name = "Artisan prospère",       desc = "Gagner 1 M po en artisanat",      icon = I("Trade_BlackSmithing"),        stat = "craftGold",      value = 1e6,    reward = 0.02 },
    { id = "craft_1e9",    name = "Grand maître artisan",   desc = "Gagner 1 Md po en artisanat",     icon = I("Trade_Engraving"),            stat = "craftGold",      value = 1e9,    reward = 0.03 },
    { id = "fish_1e6",     name = "Ça mord !",              desc = "Gagner 1 M po à la pêche",        icon = I("INV_Fishingpole_02"),         stat = "fishGold",       value = 1e6,    reward = 0.02 },
    { id = "fish_1e9",     name = "Pêcheur de Norfendre",   desc = "Gagner 1 Md po à la pêche",       icon = I("Achievement_Profession_Fishing_NorthrendAngler"), stat = "fishGold", value = 1e9, reward = 0.03 },
    { id = "offline_1e6",  name = "Dormir, c'est produire", desc = "Gagner 1 M po hors-ligne",        icon = I("Spell_Nature_Sleep"),         stat = "offlineGold",    value = 1e6,    reward = 0.02 },
    { id = "upgrades_20",  name = "Ingénieur en chef",      desc = "Posséder 20 améliorations",       icon = I("Trade_Engineering"),          stat = "upgrades",       value = 20,     reward = 0.02 },
    { id = "talents_10",   name = "Sage des Titans",        desc = "Apprendre 10 rangs de talents",   icon = I("INV_Misc_Book_09"),           stat = "talents",        value = 10,     reward = 0.02 },
    { id = "peon_100",     name = "Syndicat des péons",     desc = "Posséder 100 péons",              icon = I("Achievement_Character_Orc_Male"), stat = "building:peon", value = 100, reward = 0.02 },
}

---------------------------------------------------------------------------
-- Skins : faction (thème + noms) et classe (couleur + sorts). Priorité : classe > faction > base.
-- Les clés de theme sont celles de la palette de UI.lua (UI.Kit.C).
---------------------------------------------------------------------------
local function spells(gps, gpsIcon, instant, instantIcon, auto, autoIcon, click, clickIcon)
    return {
        ["spell:heroism"]    = { name = gps,     icon = I(gpsIcon) },
        ["spell:goldrain"]   = { name = instant, icon = I(instantIcon) },
        ["spell:bladestorm"] = { name = auto,    icon = I(autoIcon) },
        ["spell:focus"]      = { name = click,   icon = I(clickIcon) },
    }
end

D.SKINS = {
    faction = {
        Alliance = {
            theme = {   -- bleu nuit et or
                bg = { 0.035, 0.050, 0.095, 0.97 }, header = { 0.065, 0.092, 0.165, 1 }, panel = { 0.075, 0.104, 0.182, 1 },
                card = { 0.058, 0.084, 0.150, 1 }, cardTop = { 0.080, 0.112, 0.196, 1 },
                row = { 0.088, 0.120, 0.210, 1 }, rowHover = { 0.120, 0.158, 0.268, 1 },
                btn = { 0.112, 0.150, 0.258, 1 }, border = { 0.200, 0.255, 0.400, 1 }, edge = { 1, 0.9, 0.6, 0.08 },
                accent = { 0.960, 0.760, 0.300 }, gold = { 1.000, 0.840, 0.400 }, goldSoft = { 0.880, 0.760, 0.480 },
                text = { 0.920, 0.930, 0.960 }, muted = { 0.560, 0.620, 0.740 },
                red = { 1.000, 0.360, 0.360 }, green = { 0.320, 0.860, 0.560 },
            },
            names = {
                ["building:peon"]     = { name = "Paysan", icon = I("Achievement_Character_Human_Male"), desc = "Il ne rechigne jamais à la tâche." },
                ["building:mine"]     = { name = "Mine de la Vallée" },
                ["building:scierie"]  = { name = "Scierie d'Elwynn" },
                ["building:forge"]    = { name = "Forge naine", icon = I("Trade_BlackSmithing") },
                ["building:taverne"]  = { name = "Auberge du Lion d'or" },
                ["building:griffons"] = { name = "Nid de griffons" },
                ["building:atelier"]  = { name = "Atelier gnome", icon = I("Trade_Engineering"), desc = "Ça n'explose presque jamais." },
                ["building:sanctum"]  = { name = "Tour des mages de Hurlevent" },
                ["spell:heroism"]     = { name = "Héroïsme", icon = I("Ability_Shaman_Heroism") },
                ["upgrade:peon_union"] = { name = "Repas à l'auberge", icon = I("Achievement_Character_Human_Male"),
                                           desc = "Des paysans bien nourris travaillent deux fois mieux. Paysans ×2." },
            },
        },
        Horde = {
            theme = {   -- rouge sombre et bronze
                bg = { 0.085, 0.035, 0.032, 0.97 }, header = { 0.150, 0.060, 0.052, 1 }, panel = { 0.165, 0.070, 0.060, 1 },
                card = { 0.132, 0.056, 0.048, 1 }, cardTop = { 0.172, 0.076, 0.064, 1 },
                row = { 0.185, 0.082, 0.070, 1 }, rowHover = { 0.240, 0.110, 0.092, 1 },
                btn = { 0.230, 0.105, 0.088, 1 }, border = { 0.360, 0.180, 0.140, 1 }, edge = { 1, 0.7, 0.5, 0.08 },
                accent = { 0.820, 0.520, 0.240 }, gold = { 1.000, 0.780, 0.380 }, goldSoft = { 0.860, 0.640, 0.400 },
                text = { 0.950, 0.920, 0.900 }, muted = { 0.700, 0.580, 0.540 },
                red = { 1.000, 0.400, 0.320 }, green = { 0.420, 0.860, 0.460 },
            },
            names = {
                ["building:peon"]     = { name = "Péon" },
                ["building:mine"]     = { name = "Mine de Durotar" },
                ["building:scierie"]  = { name = "Scierie orque" },
                ["building:forge"]    = { name = "Forge de guerre" },
                ["building:taverne"]  = { name = "Auberge d'Orgrimmar" },
                ["building:griffons"] = { name = "Aire des coursiers du vent", icon = I("Ability_Mount_Wyvern_01"),
                                          desc = "Les wyvernes livrent plus vite que les griffons. Évidemment." },
                ["building:atelier"]  = { name = "Atelier gobelin" },
                ["building:sanctum"]  = { name = "Sanctum des Sacrenuits" },
                ["spell:heroism"]     = { name = "Furie sanguinaire", icon = I("Spell_Nature_BloodLust") },
                ["upgrade:gryphon_saddle"] = { name = "Selles de wyverne", icon = I("Ability_Mount_Wyvern_01"),
                                               desc = "Plus de colis par vol. Aires ×2." },
            },
        },
    },
    class = {
        WARRIOR     = { color = { 0.78, 0.61, 0.43 }, names = spells(
            "Cri de guerre", "Ability_Warrior_BattleShout", "Exécution", "INV_Sword_48",
            "Tempête de lames", "Ability_Warrior_Bladestorm", "Témérité", "Ability_CriticalStrike") },
        PALADIN     = { color = { 0.96, 0.55, 0.73 }, names = spells(
            "Courroux vengeur", "Spell_Holy_AvengineWrath", "Imposition des mains", "Spell_Holy_LayOnHands",
            "Tempête divine", "Ability_Paladin_DivineStorm", "Marteau de la justice", "Spell_Holy_SealOfMight") },
        HUNTER      = { color = { 0.67, 0.83, 0.45 }, names = spells(
            "Courroux bestial", "Ability_Druid_FerociousBite", "Volée", "Ability_Marksmanship",
            "Tir rapide", "Ability_Hunter_RunningShot", "Visée", "INV_Spear_07") },
        ROGUE       = { color = { 1.00, 0.96, 0.41 }, names = spells(
            "Poussée d'adrénaline", "Spell_Shadow_ShadowWordDominate", "Vol à la tire", "INV_Misc_Bag_11",
            "Déluge de lames", "Ability_Warrior_PunishingBlow", "Embuscade", "Ability_Rogue_Ambush") },
        PRIEST      = { color = { 1.00, 1.00, 1.00 }, names = spells(
            "Infusion de puissance", "Spell_Holy_PowerInfusion", "Châtiment", "Spell_Holy_HolySmite",
            "Fouet mental", "Spell_Shadow_SiphonMana", "Focalisation intérieure", "Spell_Frost_WindWalkOn") },
        DEATHKNIGHT = { color = { 0.77, 0.12, 0.23 }, names = spells(
            "Armée des morts", "Spell_DeathKnight_ArmyOfTheDead", "Frappe de mort", "Spell_DeathKnight_Butcher2",
            "Mort et décomposition", "Spell_Shadow_DeathAndDecay", "Pilier de givre", "Ability_DeathKnight_PillarOfFrost") },
        SHAMAN      = { color = { 0.00, 0.44, 0.87 }, names = spells(
            "Ascendance", "Spell_Fire_ElementalDevastation", "Salve de guérison", "Spell_Nature_HealingWaveGreater",
            "Chaîne d'éclairs", "Spell_Nature_ChainLightning", "Maîtrise élémentaire", "Spell_Nature_WispHeal") },
        MAGE        = { color = { 0.25, 0.78, 0.92 }, names = spells(
            "Pouvoir des arcanes", "Spell_Nature_Lightning", "Blizzard d'or", "Spell_Frost_IceStorm",
            "Projectiles des arcanes", "Spell_Nature_StarFall", "Combustion", "Spell_Fire_SealOfFire") },
        WARLOCK     = { color = { 0.53, 0.53, 0.93 }, names = spells(
            "Métamorphose démoniaque", "Spell_Shadow_DemonForm", "Drain d'âme", "Spell_Shadow_Haunting",
            "Pluie de feu", "Spell_Shadow_RainOfFire", "Trait du chaos", "Ability_Warlock_ChaosBolt") },
        MONK        = { color = { 0.00, 1.00, 0.60 }, names = spells(
            "Xuen, le Tigre blanc", "Ability_Monk_SummonTigerStatue", "Toucher mortel", "Ability_Monk_TouchOfDeath",
            "Poings de fureur", "Monk_Ability_FistOfFury", "Tempête, Terre et Feu", "Spell_Nature_GiftoftheWild") },
        DRUID       = { color = { 1.00, 0.49, 0.04 }, names = spells(
            "Incarnation", "Spell_Druid_Incarnation", "Tranquillité", "Spell_Nature_Tranquility",
            "Météores", "Ability_Druid_Starfall", "Berserk", "Ability_Druid_Berserk") },
        DEMONHUNTER = { color = { 0.64, 0.19, 0.79 }, names = spells(
            "Métamorphose", "Ability_DemonHunter_MetamorphasisDPS", "Rayon accablant", "Ability_DemonHunter_EyeBeam",
            "Danse des lames", "Ability_DemonHunter_BladeDance", "Frappe du chaos", "Ability_DemonHunter_ChaosStrike") },
        EVOKER      = { color = { 0.20, 0.58, 0.50 }, names = spells(
            "Rage draconique", "Ability_Evoker_Dragonrage", "Souffle de feu", "Ability_Evoker_FireBreath",
            "Désintégration", "Ability_Evoker_Disintegrate", "Éruption", "Ability_Evoker_Eruption") },
    },
}

---------------------------------------------------------------------------
-- V5 : fin de jeu (Parangon, Ascension, Mythiques, Collections)
---------------------------------------------------------------------------
-- 5.1 Parangon : puits infini d'éclats, débloqué quand les 63 rangs de talents sont au max.
-- Coût du rang r (r à partir de 0) = ceil(baseCost × costGrowth^r). Effet au rang r : mult^r / add×r.
D.PARAGON = {
    { id = "par_gps",     name = "Maîtrise de la forge", icon = I("Trade_BlackSmithing"),
      desc = "+2 % de production par rang.",               effect = { type = "gps", mult = 1.02 },         baseCost = 1, costGrowth = 1.12 },
    { id = "par_click",   name = "Poigne éternelle",     icon = I("INV_Gauntlets_29"),
      desc = "+3 % à la valeur du clic par rang.",          effect = { type = "click", mult = 1.03 },       baseCost = 1, costGrowth = 1.12 },
    { id = "par_boss",    name = "Fléau des puissants",  icon = I("Ability_Warrior_Decisivestrike"),
      desc = "+3 % de dégâts aux ennemis par rang.",        effect = { type = "boss", mult = 1.03 },        baseCost = 1, costGrowth = 1.12 },
    { id = "par_mobgold", name = "Butin sans fin",       icon = I("INV_Misc_Coin_05"),
      desc = "+3 % d'or des mobs par rang.",                effect = { type = "mobGold", mult = 1.03 },     baseCost = 1, costGrowth = 1.12 },
    { id = "par_crit",    name = "Œil du faucon",        icon = I("Ability_Hunter_SniperShot"),
      desc = "+0,5 % de chance de critique par rang.",      effect = { type = "crit", chance = 0.005 },     baseCost = 2, costGrowth = 1.15 },
    { id = "par_res",     name = "Puits sans fond",      icon = I("INV_Potion_137"),
      desc = "+0,2 de régénération de ressource par rang.", effect = { type = "resource", regen = 0.2 },    baseCost = 2, costGrowth = 1.15 },
}

-- 5.2 Ascension : reliques = floor((éclats / shardDiv) ^ exp) × eff.relicsMult
D.ASCENSION = { minShards = 60, shardDiv = 10, exp = 0.85 }

D.RELIC_BRANCHES = {
    { id = "titan",  name = "Œuvre des Titans", icon = I("INV_Misc_Gear_01") },
    { id = "order",  name = "Ordre",            icon = I("Spell_Holy_DivineProvidence") },
    { id = "keeper", name = "Gardiens",         icon = I("INV_Misc_Key_14") },
}
D.RELICS = {
    -- Œuvre des Titans : automatisation et redémarrage rapide
    { id = "rel_auto",      branch = "titan", row = 1, name = "Ouvriers infatigables", desc = "Achète automatiquement le bâtiment le plus rentable (/ff auto).",
      icon = I("Achievement_Character_Orc_Male"), maxRank = 1, cost = 1, effect = { type = "autoBuy", flag = true } },
    { id = "rel_startgold", branch = "titan", row = 2, name = "Coffre des Titans",      desc = "Après un prestige, or de départ = 2 min de la production d'avant, par rang.",
      icon = I("INV_Misc_Bag_17"), maxRank = 3, cost = 1, req = { relic = "rel_auto", rank = 1 }, effect = { type = "startGold", gpsSeconds = 120 } },
    { id = "rel_keep",      branch = "titan", row = 3, name = "Mémoire des Titans",     desc = "Le prestige garde les améliorations de la boutique.",
      icon = I("INV_Misc_Book_07"), maxRank = 1, cost = 3, req = { relic = "rel_startgold", rank = 1 }, effect = { type = "keepUpgrades", flag = true } },
    { id = "rel_startzone", branch = "titan", row = 4, name = "Raccourci des Titans",   desc = "Après un prestige, on repart 3 zones plus loin, par rang.",
      icon = I("Spell_Arcane_PortalDalaran"), maxRank = 3, cost = 2, req = { relic = "rel_keep", rank = 1 }, effect = { type = "startZone", add = 3 } },
    -- Ordre : puissance et éclats
    { id = "rel_gps",       branch = "order", row = 1, name = "Bénédiction des Titans", desc = "Production +25 % par rang.",
      icon = I("Spell_Holy_SurgeOfLight"), maxRank = 5, cost = 1, effect = { type = "gps", mult = 1.25 } },
    { id = "rel_shards",    branch = "order", row = 2, name = "Éclats résonnants",      desc = "Éclats gagnés au prestige +15 % par rang.",
      icon = I("INV_Jewelcrafting_Gem_28"), maxRank = 5, cost = 1, req = { relic = "rel_gps", rank = 1 }, effect = { type = "shards", mult = 1.15 } },
    { id = "rel_click",     branch = "order", row = 2, name = "Main des Titans",        desc = "Valeur du clic +30 % par rang.",
      icon = I("INV_Gauntlets_29"), maxRank = 3, cost = 1, req = { relic = "rel_gps", rank = 1 }, effect = { type = "click", mult = 1.30 } },
    { id = "rel_relics",    branch = "order", row = 3, name = "Écho de l'Ascension",    desc = "Reliques gagnées à l'Ascension +20 % par rang.",
      icon = I("Spell_Holy_HolyBolt"), maxRank = 3, cost = 2, req = { relic = "rel_shards", rank = 2 }, effect = { type = "relics", mult = 1.20 } },
    -- V7 : plafond des bâtiments (200) relevé de 25 puis de 50 ; les paliers TIERS 225 et 250 récompensent
    { id = "rel_cap1",      branch = "order", row = 4, name = "Fondations des Titans",  desc = "Plafond : bâtiments limités à 225 au lieu de 200 (+25).",
      icon = I("Garrison_Building_Storehouse"), maxRank = 1, cost = 2, req = { relic = "rel_shards", rank = 1 }, effect = { type = "cap", add = 25 } },
    { id = "rel_cap2",      branch = "order", row = 5, name = "Citadelle des Titans",   desc = "Plafond : bâtiments limités à 275 au lieu de 225 (+50).",
      icon = I("Garrison_Building_Barracks"), maxRank = 1, cost = 4, req = { relic = "rel_cap1", rank = 1 }, effect = { type = "cap", add = 50 } },
    -- Gardiens : mythiques et combat
    { id = "rel_mythic",    branch = "keeper", row = 1, name = "Clé du gardien",        desc = "Mythiques : +20 s au chrono et récompenses +15 % par rang.",
      icon = I("INV_Misc_Key_13"), maxRank = 3, cost = 1, effect = { type = "mythic", timer = 20, reward = 1.15 } },
    { id = "rel_boss",      branch = "keeper", row = 2, name = "Fléau ancestral",       desc = "Dégâts aux ennemis +30 % par rang.",
      icon = I("Ability_Warrior_Decisivestrike"), maxRank = 3, cost = 1, req = { relic = "rel_mythic", rank = 1 }, effect = { type = "boss", mult = 1.30 } },
    { id = "rel_offline",   branch = "keeper", row = 2, name = "Sommeil des Titans",    desc = "Hors-ligne : +15 % de taux et +4 h de plafond par rang.",
      icon = I("Spell_Nature_Sleep"), maxRank = 2, cost = 1, req = { relic = "rel_mythic", rank = 1 }, effect = { type = "offline", rate = 0.15, capHours = 4 } },
    { id = "rel_crit",      branch = "keeper", row = 3, name = "Regard d'Aggramar",     desc = "+3 % de chance de critique et critiques +0,5× par rang.",
      icon = I("Ability_CriticalStrike"), maxRank = 3, cost = 1, req = { relic = "rel_boss", rank = 1 }, effect = { type = "crit", chance = 0.03, mult = 0.5 } },
    -- V7 §4 quinquies : emplacements actifs de collection (1 monture et 1 mascotte au départ)
    { id = "rel_slot_mount", branch = "keeper", row = 4, name = "Écurie des Titans",   desc = "Collection : une 2e monture active (son bonus actif s'applique).",
      icon = I("Ability_Mount_CelestialHorse"), maxRank = 1, cost = 3, req = { relic = "rel_mythic", rank = 1 }, effect = { type = "slots", kind = "mount", add = 1 } },
    { id = "rel_slot_pet",   branch = "keeper", row = 4, name = "Ménagerie des Titans", desc = "Collection : une 2e mascotte active (son bonus actif s'applique).",
      icon = I("Garrison_Building_Menagerie"), maxRank = 1, cost = 3, req = { relic = "rel_mythic", rank = 1 }, effect = { type = "slots", kind = "pet", add = 1 } },
}

-- 5.3 Donjons mythiques
D.MYTHIC = {
    unlockZone = 20, baseZone = 16,   -- V7.5 : plancher 20 -> 16 (débloquée en zone 20, la base valait le front : échec à +2)
    baseFromMaxZone = 0.86,    -- V7.5 : 0,75 -> 0,86 ; zone de base = max(baseZone, floor(cycleMaxZone × 0,86))
    hpPerLevel = 1.45,         -- V7.5 : +45 % de PV par niveau de clé (V7 : 1,5)
    mobs = 40, timer = 180, bossHpMult = 16,  -- V7 : ~20 points faibles au niveau du mur (×1,8 comme les boss de zone)
    affixAt = { 2, 4, 7, 10 },
    upgrade = { { ratio = 0.10, levels = 2 }, { ratio = 1.0, levels = 1 } },   -- V7.5 : plus de +3 ; +2 sous 10 % du chrono, sinon +1
    failLevels = 1, minKey = 2,
    -- V5.1 : une clé rapporte des OBJETS, pas plus d'or que le farm (voir l'en-tête)
    reward = {
        gpsSeconds = 60, perLevel = 0.05, maxGpsSeconds = 120,   -- or = min(60 × (1 + 0,05 × (clé - 2)), 120) s de production, hors éclats
        itemTierPerKey = 0.5,     -- palier de l'objet garanti = floor(clé × 0,5) : +2 -> 1, +10 -> 5, +20 -> 10
        bonusItemAt = 10,         -- 2e objet à partir de +10
        setChanceMult = 3,        -- pièces de set : setChance × 3 (45 % si l'emplacement tiré appartient à un set)
        rarityMinAt = { [2] = 3, [7] = 4, [12] = 5 },
    },
    -- V5.1 (PROPOSITION, champ facultatif à lire par le moteur) : or des mobs mythiques × 0,6.
    -- Sans lui, une course rapporte 79 à 105 % du farm normal quelle que soit la récompense,
    -- car la production passive, les rares et l'or des mobs continuent pendant la course.
    mobGoldMult = 0.6,
}

D.DUNGEONS = {
    { id = "deadmines", name = "Les Mortemines", icon = I("Achievement_Boss_EdwinVancleef"),
      boss = { name = "Edwin VanCleef", displayId = 2029, npcId = 639, icon = I("Achievement_Boss_EdwinVancleef") },
      mobs = { { name = "Ouvrier défias", icon = I("INV_Misc_Bandana_03") }, { name = "Pirate défias", icon = I("INV_Misc_Head_Human_01") },
               { name = "Gobelin artificier", icon = I("Achievement_GoblinHead") }, { name = "Golem de moisson", icon = I("INV_Misc_Gear_01") } } },
    { id = "stockade", name = "La Prison", icon = I("Achievement_Boss_Bazil_Thredd"),
      boss = { name = "Bazil Thredd", displayId = 1621, npcId = 1716, icon = I("Achievement_Boss_Bazil_Thredd") },
      mobs = { { name = "Prisonnier défias", icon = I("INV_Misc_Bandana_01") }, { name = "Détenu", icon = I("INV_Misc_Head_Human_02") },
               { name = "Insurgé défias", icon = I("INV_Misc_Bandana_03") } } },
    { id = "wailing", name = "Cavernes des Lamentations", icon = I("Achievement_Boss_Mutanus_the_Devourer"),
      boss = { name = "Mutanus le Dévoreur", displayId = 4088, npcId = 3654, icon = I("Achievement_Boss_Mutanus_the_Devourer") },
      mobs = { { name = "Raptor déviant", icon = I("Ability_Hunter_Pet_Raptor") }, { name = "Druide du Croc", icon = I("Spell_Nature_Polymorph") },
               { name = "Crocilisque déviant", icon = I("Ability_Hunter_Pet_Crocolisk") }, { name = "Vipère déviante", icon = I("Ability_Hunter_Pet_WindSerpent") } } },
    { id = "gnomeregan", name = "Gnomeregan", icon = I("Achievement_Boss_Mekgineer_Thermaplugg"),
      boss = { name = "Mekgénieur Thermojoncteur", displayId = 6980, npcId = 7800, icon = I("Achievement_Boss_Mekgineer_Thermaplugg") },
      mobs = { { name = "Troggs irradié", icon = I("INV_Misc_Head_Gnome_02") }, { name = "Gnome lépreux", icon = I("Achievement_Character_Gnome_Male") },
               { name = "Robot mécanique", icon = I("INV_Misc_Gear_01") } } },
    { id = "uldaman", name = "Uldaman", icon = I("Achievement_Boss_Archaedas"),
      boss = { name = "Archaedas", displayId = 5988, npcId = 2748, icon = I("Achievement_Boss_Archaedas") },
      mobs = { { name = "Gardien de pierre", icon = I("Spell_Nature_EarthElemental_Totem") }, { name = "Nain Sombrefer", icon = I("INV_Misc_Head_Dwarf_02") },
               { name = "Trogg Grisebrume", icon = I("INV_Misc_Head_Gnoll_01") } } },
    { id = "maraudon", name = "Maraudon", icon = I("Achievement_Boss_PrincessTheradras"),
      boss = { name = "Princesse Theradras", displayId = 12292, npcId = 12201, icon = I("Achievement_Boss_PrincessTheradras") },
      mobs = { { name = "Centaure maudit", icon = I("INV_Misc_Head_Centaur_01") }, { name = "Élémentaire de terre", icon = I("Spell_Nature_EarthElemental_Totem") },
               { name = "Insecte de la Fange", icon = I("Spell_Nature_InsectSwarm") } } },
    { id = "brd", name = "Profondeurs de Rochenoire", icon = I("Achievement_Boss_EmperorDagranThaurissan"),
      boss = { name = "Empereur Dagran Thaurissan", displayId = 8807, npcId = 9019, icon = I("Achievement_Boss_EmperorDagranThaurissan") },
      mobs = { { name = "Garde Sombrefer", icon = I("INV_Misc_Head_Dwarf_02") }, { name = "Élémentaire de feu", icon = I("Spell_Fire_Elemental_Totem") },
               { name = "Chien du Magma", icon = I("Ability_Hunter_Pet_CoreHound") }, { name = "Golem de guerre", icon = I("Trade_BlackSmithing") } } },
    { id = "utgarde", name = "Cime d'Utgarde", icon = I("Achievement_Boss_KingYmiron"),
      boss = { name = "Roi Ymiron", npcId = 26861, icon = I("Achievement_Boss_KingYmiron") },
      mobs = { { name = "Vrykul d'Ymir", icon = I("Achievement_Dungeon_UtgardePinnacle") }, { name = "Proto-drake", icon = I("Ability_Mount_Drake_Proto") },
               { name = "Val'kyr", icon = I("Achievement_Boss_SvalaSorrowgrave") } } },
}

D.AFFIXES = {   -- rotation hebdomadaire (Economy) ; champs optionnels
    { id = "fortified",  name = "Fortifié",    icon = I("Spell_Holy_SealOfSacrifice"),   desc = "Les mobs ont +25 % de PV.",                         mobHpMult = 1.25 },
    { id = "tyrannical", name = "Tyrannique",  icon = I("Achievement_Boss_LichKing"),     desc = "Le boss a +40 % de PV.",                            bossHpMult = 1.40 },
    { id = "hasty",      name = "Pressé",      icon = I("Spell_Nature_TimeStop"),         desc = "Le chrono est 15 % plus court.",                    timerMult = 0.85 },
    { id = "draining",   name = "Épuisant",    icon = I("Spell_Shadow_DeathCoil"),        desc = "Les clics coûtent 50 % de ressource en plus.",       resCostMult = 1.5 },
    { id = "necrotic",   name = "Nécrotique",  icon = I("Spell_Shadow_Shadesofdarkness"), desc = "Régénération de la ressource -30 %.",               regenMult = 0.7 },
    { id = "greedy",     name = "Avare",       icon = I("INV_Misc_Coin_16"),              desc = "Les mobs rapportent 25 % d'or en moins.",           goldMult = 0.75 },
    { id = "volcanic",   name = "Volcanique",  icon = I("Spell_Fire_Volcano"),            desc = "Le point faible est 30 % moins efficace.",          weakMult = 0.7 },
    { id = "bolstering", name = "Galvanisant", icon = I("Ability_Warrior_Bloodfrenzy"),   desc = "Mobs et boss +15 % de PV.",                         mobHpMult = 1.15, bossHpMult = 1.15 },
    { id = "bursting",   name = "Éclatant",    icon = I("Spell_Shadow_BloodBoil"),        desc = "Chrono -10 %, mais or des mobs +20 %.",             timerMult = 0.9, goldMult = 1.2 },
    { id = "inspiring",  name = "Inspirant",   icon = I("Spell_Holy_PrayerOfHealing02"),  desc = "Mobs +20 % de PV, mais +5 % de chance de critique.", mobHpMult = 1.2, critChanceAdd = 0.05 },
}

-- 5.4 Collections : le bonus de chaque élément POSSÉDÉ s'applique ; l'élément actif est cosmétique.
D.COLLECTIONS = {
    mounts = {
        { id = "swift_gryphon",   name = "Griffon rapide",        icon = I("Ability_Mount_Gryphon_01"),       source = { type = "zone", zone = 5 },                    bonus = { type = "bonus", target = "taxi", add = 0.1 }, activeBonus = { type = "bonus", target = "taxi", add = 0.4 } },
        { id = "golden_gryphon",  name = "Griffon doré",          icon = I("Ability_Mount_GoldenGryphon"),    source = { type = "prestige", count = 3 },               bonus = { type = "bonus", target = "taxi", add = 0.15 }, activeBonus = { type = "bonus", target = "taxi", add = 0.6 } },
        { id = "blue_windrider",  name = "Coursier du vent bleu", icon = I("Ability_Mount_BlueWindrider"),    source = { type = "boss", bossId = "onyxia", chance = 0.10 }, bonus = { type = "bonus", target = "taxi", add = 0.1 }, activeBonus = { type = "bonus", target = "taxi", add = 0.4 } },
        { id = "charger",         name = "Destrier",              icon = I("Ability_Mount_Charger"),          source = { type = "achievement", id = "boss_10" },       bonus = { type = "bonus", target = "mount", add = 0.1 }, activeBonus = { type = "bonus", target = "mount", add = 0.4 } },
        { id = "dreadsteed",      name = "Destrier de l'effroi",  icon = I("Ability_Mount_Dreadsteed"),       source = { type = "boss", bossId = "kelthuzad", chance = 0.10 }, bonus = { type = "bonus", target = "mount", add = 0.1 }, activeBonus = { type = "bonus", target = "mount", add = 0.4 } },
        { id = "bronze_drake",    name = "Drake de bronze",       icon = I("Ability_Mount_Drake_Bronze"),     source = { type = "mythic", level = 5 },                 bonus = { type = "bossTimer", add = 2 }, activeBonus = { type = "bossTimer", add = 6 } },
        { id = "twilight_drake",  name = "Drake du Crépuscule",   icon = I("Ability_Mount_Drake_Twilight"),   source = { type = "boss", bossId = "deathwing", chance = 0.05 }, bonus = { type = "boss", mult = 1.05 }, activeBonus = { type = "boss", mult = 1.20 } },
        { id = "celestial_steed", name = "Destrier céleste",      icon = I("Ability_Mount_CelestialHorse"),   source = { type = "ascension", count = 1 },              bonus = { type = "gps", mult = 1.03 }, activeBonus = { type = "gps", mult = 1.12 } },
        { id = "flying_carpet",   name = "Tapis volant",          icon = I("Ability_Mount_FlyingCarpet"),     source = { type = "zone", zone = 20 },                   bonus = { type = "bonus", target = "queue", add = 0.1 }, activeBonus = { type = "bonus", target = "queue", add = 0.4 } },
        { id = "gyrocopter",      name = "Gyrocoptère",           icon = I("Ability_Mount_Gyrocoptor"),       source = { type = "mythic", level = 10 },                bonus = { type = "mythic", timer = 10 }, activeBonus = { type = "mythic", timer = 30 } },
    },
    pets = {
        { id = "mini_murloc", name = "Murloc bébé",        icon = I("INV_Misc_Head_Murloc_01"),     source = { type = "rare", rareId = "golden_murloc", chance = 0.02 }, bonus = { type = "rare", reward = 1.03 }, activeBonus = { type = "rare", reward = 1.12 } },
        { id = "imp",         name = "Diablotin farceur",  icon = I("Spell_Shadow_SummonImp"),      source = { type = "rare", rareId = "treasure_imp", chance = 0.05 },  bonus = { type = "loot", chance = 1.05 }, activeBonus = { type = "loot", chance = 1.20 } },
        { id = "owlet",       name = "Chouette",           icon = I("Ability_Hunter_Pet_Owl"),      source = { type = "zone", zone = 10 },                     bonus = { type = "offline", rate = 0.02 }, activeBonus = { type = "offline", rate = 0.08 } },
        { id = "turtle",      name = "Tortue des marais",  icon = I("Ability_Hunter_Pet_Turtle"),   source = { type = "achievement", id = "offline_1e6" },     bonus = { type = "offline", capHours = 1 }, activeBonus = { type = "offline", capHours = 4 } },
        { id = "crab",        name = "Crabe des rivages",  icon = I("Ability_Hunter_Pet_Crab"),     source = { type = "boss", bossId = "vancleef", chance = 0.10 }, bonus = { type = "mobGold", mult = 1.03 }, activeBonus = { type = "mobGold", mult = 1.12 } },
        { id = "whelp",       name = "Dragonnet azur",     icon = I("INV_Misc_Head_Dragon_Blue"),   source = { type = "boss", bossId = "onyxia", chance = 0.05 },  bonus = { type = "crit", chance = 0.01 }, activeBonus = { type = "crit", chance = 0.04 } },
        { id = "dragonhawk",  name = "Faucon-dragon",      icon = I("Ability_Hunter_Pet_Dragonhawk"), source = { type = "paragon", ranks = 10 },               bonus = { type = "click", mult = 1.03 }, activeBonus = { type = "click", mult = 1.12 } },
        { id = "bat",         name = "Chauve-souris",      icon = I("Ability_Hunter_Pet_Bat"),      source = { type = "boss", bossId = "kelthuzad", chance = 0.10 }, bonus = { type = "weak", mult = 1.05 }, activeBonus = { type = "weak", mult = 1.20 } },
        { id = "sheep",       name = "Mouton polymorphé",  icon = I("Spell_Nature_Polymorph"),      source = { type = "achievement", id = "spells_50" },       bonus = { type = "spell", cdMult = 0.97 }, activeBonus = { type = "spell", cdMult = 0.90 } },
        { id = "raptor",      name = "Raptor bébé",        icon = I("Ability_Hunter_Pet_Raptor"),   source = { type = "mythic", level = 2 },                   bonus = { type = "gps", mult = 1.02 }, activeBonus = { type = "gps", mult = 1.08 } },
    },
    titles = {   -- %s = nom du personnage ; rarity 1-5 (blanc, vert, bleu, violet, orange) ; style "glow"/"gradient" (V6)
        -- Zones
        { id = "explorer",    name = "%s l'Explorateur",            icon = I("INV_Misc_Map_01"),             rarity = 1, source = { type = "zone", zone = 10 },  bonus = { type = "gps", mult = 1.01 } },
        { id = "valiant",     name = "%s le Vaillant",              icon = I("INV_Sword_04"),                rarity = 2, source = { type = "zone", zone = 20 },  bonus = { type = "gps", mult = 1.01 } },
        { id = "champion",    name = "%s le Champion",              icon = I("Achievement_Arena_2v2_7"),     rarity = 3, source = { type = "zone", zone = 30 },  bonus = { type = "gps", mult = 1.02 } },
        { id = "conqueror",   name = "%s le Conquérant",            icon = I("Ability_Warrior_BattleShout"), rarity = 3, source = { type = "zone", zone = 40 },  bonus = { type = "gps", mult = 1.03 } },
        { id = "scourge",     name = "%s, Fléau d'Azeroth",         icon = I("Achievement_Boss_LichKing"),   rarity = 4, source = { type = "zone", zone = 50 },  bonus = { type = "gps", mult = 1.04 } },
        { id = "legendary",   name = "%s le Légendaire",            icon = I("INV_Sword_39"),                rarity = 5, style = "glow",     source = { type = "zone", zone = 75 },  bonus = { type = "gps", mult = 1.05 } },
        { id = "herald",      name = "%s, Héraut des Titans",       icon = I("Spell_Holy_DivineProvidence"), rarity = 5, style = "gradient", source = { type = "zone", zone = 100 }, bonus = { type = "gps", mult = 1.06 } },
        -- Prestiges
        { id = "forgemaster", name = "%s le Maître-forge",          icon = I("Trade_BlackSmithing"),         rarity = 1, source = { type = "prestige", count = 1 },  bonus = { type = "gps", mult = 1.01 } },
        { id = "builder",     name = "%s le Bâtisseur",             icon = I("Garrison_Building_Workshop"),  rarity = 2, source = { type = "prestige", count = 3 },  bonus = { type = "shards", mult = 1.02 } },
        { id = "overseer",    name = "%s le Maître d'œuvre",        icon = I("Garrison_Building_MageTower"), rarity = 3, source = { type = "prestige", count = 5 },  bonus = { type = "shards", mult = 1.03 } },
        { id = "warlord",     name = "Seigneur de guerre %s",       icon = I("Ability_Warrior_Rampage"),     rarity = 4, source = { type = "prestige", count = 10 }, bonus = { type = "shards", mult = 1.04 } },
        { id = "eternal",     name = "%s l'Éternel",                icon = I("Spell_Holy_SurgeOfLight"),     rarity = 5, style = "glow",     source = { type = "prestige", count = 25 }, bonus = { type = "shards", mult = 1.05 } },
        -- Ascensions
        { id = "titanborn",   name = "%s des Titans",               icon = I("Spell_Holy_SurgeOfLight"),     rarity = 4, source = { type = "ascension", count = 1 },  bonus = { type = "gps", mult = 1.03 } },
        { id = "ascendant",   name = "%s l'Ascendant",              icon = I("Spell_Holy_HolyBolt"),         rarity = 5, style = "glow",     source = { type = "ascension", count = 3 },  bonus = { type = "shards", mult = 1.05 } },
        { id = "chosen",      name = "%s, Élu des Titans",          icon = I("INV_Jewelcrafting_Gem_28"),    rarity = 5, style = "gradient", source = { type = "ascension", count = 10 }, bonus = { type = "relics", mult = 1.05 } },
        -- Clés mythiques
        { id = "keyholder",   name = "%s le Gardien des clés",      icon = I("INV_Misc_Key_14"),             rarity = 2, source = { type = "mythic", level = 5 },  bonus = { type = "mythic", timer = 5 } },
        { id = "mythic",      name = "%s le Mythique",              icon = I("INV_Misc_Key_13"),             rarity = 3, source = { type = "mythic", level = 10 }, bonus = { type = "mythic", reward = 1.05 } },
        { id = "keybreaker",  name = "%s, Briseur de clés",         icon = I("Spell_Fire_Volcano"),          rarity = 4, source = { type = "mythic", level = 15 }, bonus = { type = "mythic", timer = 5 } },
        { id = "fearless",    name = "%s le Sans-Peur",             icon = I("Ability_Warrior_Bloodfrenzy"), rarity = 4, source = { type = "mythic", level = 20 }, bonus = { type = "mythic", reward = 1.05 } },
        { id = "keymaster",   name = "%s, Maître des clés",         icon = I("Achievement_Boss_KingYmiron"), rarity = 5, style = "glow",     source = { type = "mythic", level = 25 }, bonus = { type = "mythic", timer = 10 } },
        { id = "dungeonlord", name = "%s, Champion des donjons",    icon = I("Achievement_Boss_EmperorDagranThaurissan"), rarity = 5, style = "gradient", source = { type = "mythic", level = 30 }, bonus = { type = "mythic", reward = 1.10 } },
        -- Parangon
        { id = "paragon",     name = "%s, Main du Parangon",        icon = I("Spell_Holy_DivineProvidence"), rarity = 2, source = { type = "paragon", ranks = 10 },  bonus = { type = "gps", mult = 1.01 } },
        { id = "paragon50",   name = "%s le Parangon éternel",      icon = I("INV_Gauntlets_29"),            rarity = 4, source = { type = "paragon", ranks = 50 },  bonus = { type = "gps", mult = 1.03 } },
        { id = "paragon100",  name = "%s, Parangon des Titans",     icon = I("Trade_BlackSmithing"),         rarity = 5, style = "glow",     source = { type = "paragon", ranks = 100 }, bonus = { type = "gps", mult = 1.05 } },
        -- Combat, mobs, rares
        { id = "hogslayer",   name = "%s, Fléau de Lardeur",        icon = I("INV_Misc_Head_Gnoll_01"),      rarity = 1, source = { type = "achievement", id = "boss_1" },    bonus = { type = "boss", mult = 1.01 } },
        { id = "godslayer",   name = "%s le Pourfendeur de dieux",  icon = I("Achievement_Boss_Illidan"),    rarity = 4, source = { type = "achievement", id = "boss_50" },   bonus = { type = "boss", mult = 1.04 } },
        { id = "dragonslayer", name = "%s le Tueur de dragons",     icon = I("Achievment_Boss_MadnessOfDeathwing"), rarity = 4, source = { type = "boss", bossId = "deathwing", chance = 0.20 }, bonus = { type = "boss", mult = 1.03 } },
        { id = "exterminator", name = "%s l'Exterminateur",         icon = I("INV_Misc_Head_Kobold_01"),     rarity = 2, source = { type = "achievement", id = "mobs_10k" },  bonus = { type = "mobGold", mult = 1.02 } },
        { id = "reaper",      name = "%s, Fléau des campagnes",     icon = I("Spell_Shadow_RaiseDead"),      rarity = 3, source = { type = "achievement", id = "mobs_100k" }, bonus = { type = "mobGold", mult = 1.03 } },
        { id = "harvester",   name = "%s le Moissonneur",           icon = I("Spell_Shadow_DeathCoil"),      rarity = 4, source = { type = "achievement", id = "mobs_1m" },   bonus = { type = "mobGold", mult = 1.05 } },
        { id = "tireless",    name = "%s l'Infatigable",            icon = I("INV_Gauntlets_04"),            rarity = 2, source = { type = "achievement", id = "click_10k" }, bonus = { type = "click", mult = 1.03 } },
        { id = "lucky",       name = "%s le Chanceux",              icon = I("INV_Misc_Ticket_Darkmoon_01"), rarity = 3, source = { type = "rare", rareId = "treasure_imp", chance = 0.05 }, bonus = { type = "rare", reward = 1.05 } },
        -- V7.5 : artisanat et pêche
        { id = "artisan",     name = "%s l'Artisan",                icon = I("Trade_BlackSmithing"),         rarity = 2, source = { type = "achievement", id = "craft_1e6" }, bonus = { type = "bonus", target = "craft", add = 0.25 } },
        { id = "angler",      name = "%s le Pêcheur",               icon = I("Trade_Fishing"),               rarity = 2, source = { type = "achievement", id = "fish_1e6" },  bonus = { type = "bonus", target = "fish", add = 0.25 } },
        { id = "collector",   name = "%s le Collectionneur",        icon = I("Ability_Tracking"),            rarity = 3, source = { type = "achievement", id = "rare_100" },  bonus = { type = "rare", reward = 1.03 } },
    },
}

---------------------------------------------------------------------------
-- V7 : sort de dégâts principal de chaque spécialisation (icône du bouton de clic).
-- spellId réels ; l'UI lit l'icône avec C_Spell.GetSpellTexture(spellId), icon = repli.
-- Soigneurs et tanks : leur sort de dégâts le plus emblématique.
-- anim (V7, pour SetAnimation de l'avatar) : "cast" (incantation dirigée), "castOmni" (sort de zone ou de soin),
-- "melee1h", "melee2h", "dual" (deux armes), "ranged" (arc ou fusil), "unarmed". Pas de visualKit (aucun id assez sûr).
---------------------------------------------------------------------------
D.SPEC_SPELLS = {
    [62] = { spellId = 30451, name = "Déflagration des Arcanes", anim = "cast", icon = I("Spell_Arcane_Blast") },   -- Mage Arcanes
    [63] = { spellId = 133, name = "Boule de feu", anim = "cast", icon = I("Spell_Fire_FlameBolt") },   -- Mage Feu
    [64] = { spellId = 116, name = "Éclair de givre", anim = "cast", icon = I("Spell_Frost_FrostBolt02") },   -- Mage Givre
    [65] = { spellId = 20473, name = "Horion sacré", anim = "castOmni", icon = I("Spell_Holy_SearingLight") },   -- Paladin Sacré
    [66] = { spellId = 31935, name = "Bouclier du vengeur", anim = "melee1h", icon = I("Spell_Holy_AvengersShield") },   -- Paladin Protection
    [70] = { spellId = 85256, name = "Verdict du templier", anim = "melee2h", icon = I("Spell_Paladin_TemplarsVerdict") },   -- Paladin Vindicte
    [71] = { spellId = 12294, name = "Frappe mortelle", anim = "melee2h", icon = I("Ability_Warrior_SavageBlow") },   -- Guerrier Armes
    [72] = { spellId = 23881, name = "Sanguinaire", anim = "dual", icon = I("Spell_Nature_BloodLust") },   -- Guerrier Fureur
    [73] = { spellId = 23922, name = "Heurt de bouclier", anim = "melee1h", icon = I("INV_Shield_05") },   -- Guerrier Protection
    [102] = { spellId = 8921, name = "Éclat lunaire", anim = "cast", icon = I("Spell_Nature_StarFall") },   -- Druide Équilibre
    [103] = { spellId = 5221, name = "Lambeau", anim = "unarmed", icon = I("Spell_Shadow_VampiricAura") },   -- Druide Farouche
    [104] = { spellId = 33917, name = "Mutilation", anim = "unarmed", icon = I("Ability_Druid_Mangle2") },   -- Druide Gardien
    [105] = { spellId = 5176, name = "Colère", anim = "cast", icon = I("Spell_Nature_WrathV2") },   -- Druide Restauration
    [250] = { spellId = 49998, name = "Frappe de mort", anim = "melee2h", icon = I("Spell_DeathKnight_Butcher2") },   -- Chevalier de la mort Sang
    [251] = { spellId = 49143, name = "Frappe de givre", anim = "dual", icon = I("Spell_DeathKnight_EmpowerRuneBlade2") },   -- Chevalier de la mort Givre
    [252] = { spellId = 47541, name = "Voile mortel", anim = "cast", icon = I("Spell_Shadow_DeathCoil") },   -- Chevalier de la mort Impie
    [253] = { spellId = 34026, name = "Ordre de tuer", anim = "ranged", icon = I("Ability_Hunter_KillCommand") },   -- Chasseur Maîtrise des bêtes
    [254] = { spellId = 19434, name = "Visée", anim = "ranged", icon = I("INV_Spear_07") },   -- Chasseur Précision
    [255] = { spellId = 186270, name = "Attaque du raptor", anim = "melee2h", icon = I("Ability_MeleeDamage") },   -- Chasseur Survie
    [256] = { spellId = 47540, name = "Pénitence", anim = "cast", icon = I("Spell_Holy_Penance") },   -- Prêtre Discipline
    [257] = { spellId = 585, name = "Châtiment", anim = "cast", icon = I("Spell_Holy_HolySmite") },   -- Prêtre Sacré
    [258] = { spellId = 8092, name = "Attaque mentale", anim = "cast", icon = I("Spell_Shadow_UnholyFrenzy") },   -- Prêtre Ombre
    [259] = { spellId = 1329, name = "Estropier", anim = "dual", icon = I("Ability_Rogue_ShadowStrikes") },   -- Voleur Assassinat
    [260] = { spellId = 193315, name = "Attaque pernicieuse", anim = "dual", icon = I("Spell_Shadow_RitualOfSacrifice") },   -- Voleur Hors-la-loi
    [261] = { spellId = 53, name = "Attaque sournoise", anim = "dual", icon = I("Ability_BackStab") },   -- Voleur Finesse
    [262] = { spellId = 188196, name = "Éclair", anim = "cast", icon = I("Spell_Nature_Lightning") },   -- Chaman Élémentaire
    [263] = { spellId = 17364, name = "Frappe-tempête", anim = "dual", icon = I("Ability_Shaman_Stormstrike") },   -- Chaman Amélioration
    [264] = { spellId = 188196, name = "Éclair", anim = "cast", icon = I("Spell_Nature_Lightning") },   -- Chaman Restauration
    [265] = { spellId = 980, name = "Agonie", anim = "cast", icon = I("Spell_Shadow_CurseOfSargeras") },   -- Démoniste Affliction
    [266] = { spellId = 686, name = "Trait de l'ombre", anim = "cast", icon = I("Spell_Shadow_ShadowBolt") },   -- Démoniste Démonologie
    [267] = { spellId = 116858, name = "Trait du chaos", anim = "cast", icon = I("Ability_Warlock_ChaosBolt") },   -- Démoniste Destruction
    [268] = { spellId = 121253, name = "Fracasse-tonneau", anim = "melee2h", icon = I("Achievement_Brewery_2") },   -- Moine Maître brasseur
    [269] = { spellId = 107428, name = "Coup de pied du soleil levant", anim = "dual", icon = I("Ability_Monk_RisingSunKick") },   -- Moine Marche-vent
    [270] = { spellId = 100780, name = "Paume du tigre", anim = "unarmed", icon = I("Ability_Monk_TigerPalm") },   -- Moine Tisse-brume
    [577] = { spellId = 162794, name = "Frappe du chaos", anim = "dual", icon = I("Ability_DemonHunter_ChaosStrike") },   -- Chasseur de démons Dévastation
    [581] = { spellId = 228477, name = "Fendoir d'âme", anim = "dual", icon = I("Ability_DemonHunter_SoulCleave") },   -- Chasseur de démons Vengeance
    [1467] = { spellId = 356995, name = "Désintégration", anim = "cast", icon = I("Ability_Evoker_Disintegrate") },   -- Évocateur Dévastation
    [1468] = { spellId = 361469, name = "Flamme vivante", anim = "castOmni", icon = I("Ability_Evoker_LivingFlame") },   -- Évocateur Préservation
    [1473] = { spellId = 395160, name = "Éruption", anim = "cast", icon = I("Ability_Evoker_Eruption") },   -- Évocateur Augmentation
}
-- Repli par classe (spécialisation inconnue ou absente)
D.CLASS_SPELLS = {
    WARRIOR = { spellId = 78, name = "Frappe héroïque", anim = "melee2h", icon = I("Ability_Rogue_Ambush") },
    PALADIN = { spellId = 35395, name = "Frappe du croisé", anim = "melee2h", icon = I("Spell_Holy_CrusaderStrike") },
    HUNTER = { spellId = 185358, name = "Tir des arcanes", anim = "ranged", icon = I("Ability_ImpalingBolt") },
    ROGUE = { spellId = 193315, name = "Attaque pernicieuse", anim = "dual", icon = I("Spell_Shadow_RitualOfSacrifice") },
    PRIEST = { spellId = 585, name = "Châtiment", anim = "cast", icon = I("Spell_Holy_HolySmite") },
    DEATHKNIGHT = { spellId = 47541, name = "Voile mortel", anim = "melee2h", icon = I("Spell_Shadow_DeathCoil") },
    SHAMAN = { spellId = 188196, name = "Éclair", anim = "cast", icon = I("Spell_Nature_Lightning") },
    MAGE = { spellId = 133, name = "Boule de feu", anim = "cast", icon = I("Spell_Fire_FlameBolt") },
    WARLOCK = { spellId = 686, name = "Trait de l'ombre", anim = "cast", icon = I("Spell_Shadow_ShadowBolt") },
    MONK = { spellId = 100780, name = "Paume du tigre", anim = "unarmed", icon = I("Ability_Monk_TigerPalm") },
    DRUID = { spellId = 5176, name = "Colère", anim = "cast", icon = I("Spell_Nature_WrathV2") },
    DEMONHUNTER = { spellId = 162794, name = "Frappe du chaos", anim = "dual", icon = I("Ability_DemonHunter_ChaosStrike") },
    EVOKER = { spellId = 361469, name = "Flamme vivante", anim = "cast", icon = I("Ability_Evoker_LivingFlame") },
}

---------------------------------------------------------------------------
-- V7 §4 quater : améliorations « Personnage » à niveaux (achetées à l'or, remises à zéro au prestige).
-- Effet au niveau n : mult^n / add × n (comme les talents). Coût du niveau n (à partir de 0) = baseCost × growth^n.
-- Toutes plafonnées : la valeur du clic suit la production (5 % du GPS), un niveau sans plafond s'emballe.
---------------------------------------------------------------------------
D.PERSONAL = {
    { id = "pers_power", name = "Puissance",          icon = I("INV_Gauntlets_29"),
      desc = "Chaque clic rapporte +0,1 % de la production par seconde en plus, par niveau.",
      baseCost = 100000,    growth = 1.20, maxLevel = 100, effect = { type = "clickGps", add = 0.001 } },
    { id = "pers_pool",  name = "Réserve",            icon = I("INV_Potion_137"),
      desc = "+10 au maximum de ressource par niveau.",
      baseCost = 300000,    growth = 1.35, maxLevel = 20,  effect = { type = "resource", max = 10 } },
    { id = "pers_regen", name = "Régénération",       icon = I("Spell_Nature_Rejuvenation"),
      desc = "+0,3 de régénération de ressource par seconde, par niveau.",
      baseCost = 800000,    growth = 1.35, maxLevel = 20,  effect = { type = "resource", regen = 0.3 } },
    { id = "pers_crit",  name = "Précision mortelle", icon = I("Ability_CriticalStrike"),
      desc = "+0,4 % de chance de coup critique au clic par niveau (10 % au niveau 25).",
      baseCost = 1500000,   growth = 1.40, maxLevel = 25,  effect = { type = "crit", chance = 0.004 } },
    { id = "pers_spell", name = "Maîtrise des sorts", icon = I("Spell_Holy_MagicalSentry"),
      desc = "Recharge des sorts -2 % et durée +2 % par niveau.",
      baseCost = 5000000,   growth = 1.40, maxLevel = 15,  effect = { type = "spell", cdMult = 0.98, durMult = 1.02 } },
    { id = "pers_weak",  name = "Œil du chasseur",    icon = I("Ability_Hunter_SniperShot"),
      desc = "Points faibles +4 % par niveau.",
      baseCost = 2500000,   growth = 1.40, maxLevel = 25,  effect = { type = "weak", mult = 1.04 } },
}

-- V4 : noms de classe des perks de ressource (classe > faction > base)
local RESOURCE_PERK_NAMES = {
    WARRIOR     = { deep_reserves = "Rage contenue",          second_wind = "Colère grandissante",   economy_motion = "Frappes économes" },
    HUNTER      = { deep_reserves = "Concentration du chasseur", second_wind = "Souffle du traqueur", economy_motion = "Tir posé" },
    ROGUE       = { deep_reserves = "Vigueur",                second_wind = "Second souffle du voleur", economy_motion = "Gestes précis" },
    MONK        = { deep_reserves = "Ascension",              second_wind = "Souffle du tigre",      economy_motion = "Économie du chi" },
    DEATHKNIGHT = { deep_reserves = "Runes gravées",          second_wind = "Puissance runique accrue", economy_motion = "Runes affûtées" },
    DEMONHUNTER = { deep_reserves = "Soif de fureur",         second_wind = "Fureur démoniaque",     economy_motion = "Haine maîtrisée" },
    MAGE        = { deep_reserves = "Intelligence des Arcanes", second_wind = "Évocation",          economy_motion = "Clairvoyance" },
    PRIEST      = { deep_reserves = "Esprit divin",           second_wind = "Méditation",            economy_motion = "Clairvoyance" },
}
for class, perks in pairs(RESOURCE_PERK_NAMES) do
    local skin = D.SKINS.class[class]
    if skin then
        skin.names = skin.names or {}
        for id, name in pairs(perks) do skin.names["upgrade:" .. id] = { name = name } end
    end
end

---------------------------------------------------------------------------
-- V8 : traduction en place des textes affichés (SPEC_V8 §3, Codeur 3)
-- Appelée une fois par Core à ADDON_LOADED, après ns.SetLanguage. En français : ne fait rien.
-- En anglais : remplace chaque champ affiché par L[valeur] (clé = texte français d'origine,
-- traductions dans Locales\enUS_Data.lua). Liste BLANCHE de champs : les ids, type, stat, branch,
-- target, talent, relic, source, kind, bossId, anim, style, building, rareId, icônes, couleurs et
-- clés de tables ne sont jamais touchés. Les noms de sorts de SPEC_SPELLS / CLASS_SPELLS ne sont
-- que des replis d'affichage (l'UI ne s'en sert pour aucune comparaison avec l'API).
---------------------------------------------------------------------------
local LOC_FIELDS = { name = true, desc = true, noun = true, suffix = true, label = true, hint = true, where = true }
local LOC_LISTS = { tierNames = true, suffixes = true }
local LOC_SKIP = { theme = true, color = true }   -- palettes de couleurs : rien à traduire
local localized = false

function D.Localize()
    if localized or ns.lang ~= "en" then return end
    localized = true
    local tr = L or ns.L
    if not tr then return end
    if ns.Loot and ns.Loot.Localize then ns.Loot.Localize() end   -- libellés de rareté et de stats
    local seen = {}
    local function walk(t)
        if seen[t] then return end   -- tables partagées (MANA) : traduites une seule fois
        seen[t] = true
        for k, v in pairs(t) do
            local tv = type(v)
            if tv == "string" then
                if LOC_FIELDS[k] then t[k] = tr[v] end
            elseif tv == "table" and not LOC_SKIP[k] then
                if LOC_LISTS[k] then
                    if not seen[v] then
                        seen[v] = true
                        for i, txt in ipairs(v) do
                            if type(txt) == "string" then v[i] = tr[txt] end
                        end
                    end
                else
                    walk(v)
                end
            end
        end
    end
    walk(D)
end
