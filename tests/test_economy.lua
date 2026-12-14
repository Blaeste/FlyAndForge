-- Tests de Economy.lua (Lua 5.1 pur, hors du jeu).
-- Lancer depuis le dossier de l'addon :  lua tests/test_economy.lua
--
-- Les tests chiffrés tournent sur une table ns.Data FACTICE conforme au §3 de SPEC.md
-- (valeurs connues = résultats exacts). Si Data.lua existe, il est chargé aussi et
-- contrôlé (structure + formules génériques). Economy lit ns.Data à chaque appel,
-- on peut donc changer ns.Data entre deux séries de tests.

---------------------------------------------------------------------------
-- Mini-framework
---------------------------------------------------------------------------
local failures, passed = 0, 0

local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then
        passed = passed + 1
        print("  ok   " .. name)
    else
        failures = failures + 1
        print("  FAIL " .. name .. "\n       " .. tostring(err))
    end
end

local function eq(actual, expected, what)
    if actual ~= expected then
        error((what or "valeur") .. " : attendu " .. tostring(expected) .. ", obtenu " .. tostring(actual), 2)
    end
end

local function approx(actual, expected, what, absTol)
    local tol = absTol or 1e-9 * math.max(1, math.abs(expected))
    if type(actual) ~= "number" or math.abs(actual - expected) > tol then
        error((what or "valeur") .. " : attendu ~" .. tostring(expected) .. ", obtenu " .. tostring(actual), 2)
    end
end

---------------------------------------------------------------------------
-- Chargement des fichiers
---------------------------------------------------------------------------
local function findBase()
    local candidates = {}
    local script = arg and arg[0]
    if script then
        local dir = script:match("^(.*)[/\\][^/\\]*$")
        if dir then candidates[#candidates + 1] = dir .. "/../" end
    end
    candidates[#candidates + 1] = ""
    candidates[#candidates + 1] = "../"
    for _, base in ipairs(candidates) do
        local f = io.open(base .. "Economy.lua", "r")
        if f then f:close() return base end
    end
    error("Economy.lua introuvable : lance le test depuis le dossier de l'addon")
end

local BASE = findBase()
local ns = {}

local globalsBefore = {}
for k in pairs(_G) do globalsBefore[k] = true end

-- -> true | false, raison. Ne lève jamais d'erreur : un fichier d'un autre codeur en
-- cours de réécriture ne doit pas empêcher de tester Economy.
local function load(file)
    local chunk, err = loadfile(BASE .. file)
    if not chunk then return false, err end
    local ok, err2 = pcall(chunk, "FlyAndForge", ns)
    if not ok then return false, file .. " : " .. tostring(err2) end
    return true
end

local hasData, dataErr = load("Data.lua")
local REAL_DATA = hasData and ns.Data or nil
local hasLoot, lootErr = load("Loot.lua")       -- facultatif : seulement pour le contrôle des globales
local econOk, econErr = load("Economy.lua")
if not econOk then error(econErr) end
local Econ = ns.Econ
-- Le vrai Loot.lua (s'il est chargé) est mis de côté pendant les tests sur données factices :
-- Econ.Effects appelle ns.Loot.SetBonuses, que les tests remplacent par un stub au besoin.
local REAL_LOOT = ns.Loot
ns.Loot = nil

local leaked = {}
for k in pairs(_G) do
    if not globalsBefore[k] then leaked[#leaked + 1] = tostring(k) end
end

---------------------------------------------------------------------------
-- Données factices (§3)
---------------------------------------------------------------------------
local FAKE = {
    BUILDINGS = {
        { id = "peon", name = "Péon", desc = "", icon = "Interface\\Icons\\INV_Misc_Coin_01", baseCost = 15, growth = 1.15, gps = 0.5,
          tierNames = { "Péon syndiqué", "Contremaître" } },
        { id = "mine", name = "Mine", desc = "", icon = "Interface\\Icons\\Trade_Mining", baseCost = 100, growth = 1.15, gps = 4 },
    },
    BOSSES = {
        { id = "a", name = "Boss A", icon = "", hp = 100, reward = 50 },
        { id = "b", name = "Boss B", icon = "", hp = 500, reward = 200, hpMult = 1.5 },
        { id = "c", name = "Boss C", icon = "", hp = 2000, reward = 1000 },
    },
    BOSS_TIER_SCALE = 10,
    BOSS_KILL_BONUS = 0.05,
    CLICK = { base = 1, gpsFraction = 0.05, bossMult = 2 },
    BONUS = { taxi = 3, mount = 1.5, queue = 2 },
    OFFLINE = { rate = 0.5 },
    PRESTIGE = { minGold = 1e6, shardBonus = 0.02 },
    TICK = 0.2,

    -- V2 (SPEC_V2 §3). Les comptes de bâtiments des tests V1 restent < 10 : aucun palier ne les touche.
    TIERS = { { count = 10, mult = 2 }, { count = 25, mult = 3 } },
    UPGRADES = {
        { id = "u_gps",   name = "U gps",   cost = 100,  req = nil,                             effect = { type = "gps", mult = 2 } },
        { id = "u_mine",  name = "U mine",  cost = 500,  req = { building = "mine", count = 10 }, effect = { type = "building", target = "mine", mult = 2 } },
        { id = "u_syn",   name = "U syn",   cost = 1000, req = { bossKillsTotal = 2 },           effect = { type = "synergy", source = "peon", target = "mine", perUnit = 0.01 } },
        { id = "u_click", name = "U click", cost = 50,   req = { clicks = 10 },                  effect = { type = "click", mult = 3 } },
        { id = "u_life",  name = "U life",  cost = 1,    req = { lifetimeGold = 1000 },          effect = { type = "clickGps", add = 0.05 } },
        -- V4
        { id = "u_res",     name = "U res",     cost = 1, effect = { type = "resource", max = 50, regen = 2, cost = 0.8 } },
        { id = "u_crit",    name = "U crit",    cost = 1, effect = { type = "crit", chance = 0.1, mult = 1 } },
        { id = "u_critall", name = "U critall", cost = 1, effect = { type = "crit", chance = 1, mult = 1 } },
        { id = "u_mobgold", name = "U mobgold", cost = 1, effect = { type = "mobGold", mult = 2 } },
        { id = "u_timer",   name = "U timer",   cost = 1, effect = { type = "bossTimer", add = 10 } },
        { id = "u_loot",    name = "U loot",    cost = 1, effect = { type = "loot", chance = 1.5, rarity = 1.2 } },
        -- V4.2
        { id = "u_exh",     name = "U exh",     cost = 1, effect = { type = "resource", exhaust = -1 } },
        { id = "u_exhbig",  name = "U exhbig",  cost = 1, effect = { type = "resource", exhaust = -10 } },
        -- V7
        { id = "u_cap",     name = "U cap",     cost = 1, effect = { type = "cap", add = 5 } },
        { id = "u_slot",    name = "U slot",    cost = 1, effect = { type = "slots", kind = "mount", add = 1 } },
    },
    BRANCHES = { { id = "war", name = "Guerre" }, { id = "trade", name = "Commerce" }, { id = "travel", name = "Voyage" } },
    TALENTS = {
        { id = "t_click",  branch = "war",    row = 1, name = "Poigne",   maxRank = 5, cost = 1, effect = { type = "click", mult = 1.1 } },
        { id = "t_click2", branch = "war",    row = 2, name = "Fureur",   maxRank = 1, cost = 2, req = { talent = "t_click", rank = 3 },
          effect = { type = "boss", mult = 1.5 } },
        { id = "t_bonus",  branch = "travel", row = 1, name = "Vent",     maxRank = 3, cost = 1, effect = { type = "bonus", target = "taxi", add = 0.5 } },
        { id = "t_off",    branch = "travel", row = 2, name = "Repos",    maxRank = 3, cost = 1, effect = { type = "offline", rate = 0.1, capHours = 2 } },
        { id = "t_spell",  branch = "war",    row = 3, name = "Arcanes",  maxRank = 2, cost = 1, effect = { type = "spell", cdMult = 0.9, durMult = 1.2 } },
        { id = "t_weak",   branch = "war",    row = 4, name = "Œil",      maxRank = 1, cost = 1, effect = { type = "weak", mult = 1.5 } },
        { id = "t_rare",   branch = "trade",  row = 1, name = "Flair",    maxRank = 2, cost = 1, effect = { type = "rare", reward = 1.2, freq = 1.5 } },
        { id = "t_cg",     branch = "trade",  row = 2, name = "Négoce",   maxRank = 5, cost = 1, effect = { type = "clickGps", add = 0.01 } },
        { id = "t_res",    branch = "travel", row = 3, name = "Souffle",  maxRank = 3, cost = 1, effect = { type = "resource", regen = 1, cost = 0.9 } },
    },
    SPELLS = {
        { id = "heroism", kind = "gps", mult = 2, duration = 30, cooldown = 600, unlock = { bossKillsTotal = 3 } },
        { id = "free",    kind = "instant", gpsSeconds = 120, cooldown = 900 },
    },
    -- V3 (SPEC_V3 §3) : petites valeurs, puissances de 2 = calculs exacts
    ZONE_SIZE = 10,
    MOB = { baseHP = 10, hpGrowth = 2, goldFactor = 0.5, maxKillsPerHit = 3 },
    BOSS_FIGHT = { timer = 30, hpMult = 4, goldFactor = 0.25 },
    ZONES = {
        { id = "z1", name = "Zone Un", mobs = { { name = "M1", icon = "i1" }, { name = "M2", icon = "i2" } } },
        { id = "z2", name = "Zone Deux", mobs = { { name = "M3", icon = "i3" } } },
    },
    -- V4 (SPEC_V4 §2)
    RESOURCE = { max = 100, regen = 8, clickCost = 5 },
    RESOURCE_SKINS = {
        default = { name = "Mana", color = { 0.20, 0.45, 1.00 } },
        WARRIOR = { name = "Rage", color = { 0.90, 0.15, 0.15 } },
    },
    -- V5 (SPEC_V5 §4) : petites valeurs pour des calculs exacts
    PARAGON = {
        { id = "par_gps",    name = "Maîtrise", effect = { type = "gps", mult = 1.02 },   baseCost = 1, costGrowth = 1.5 },
        { id = "par_shards", name = "Éclats",   effect = { type = "shards", mult = 1.5 }, baseCost = 2, costGrowth = 2 },
    },
    ASCENSION = { minShards = 60, shardDiv = 10, exp = 0.6 },
    RELIC_BRANCHES = { { id = "titan", name = "Titan" } },
    RELICS = {
        { id = "rel_auto",   branch = "titan", row = 1, name = "Auto",    maxRank = 1, cost = 1, effect = { type = "autoBuy", flag = true } },
        { id = "rel_keep",   branch = "titan", row = 2, name = "Garde",   maxRank = 1, cost = 2, req = { relic = "rel_auto", rank = 1 },
          effect = { type = "keepUpgrades", flag = true } },
        { id = "rel_zone",   branch = "titan", row = 3, name = "Zone",    maxRank = 3, cost = 1, effect = { type = "startZone", add = 1 } },
        { id = "rel_gold",   branch = "titan", row = 4, name = "Or",      maxRank = 1, cost = 1, effect = { type = "startGold", gpsSeconds = 100 } },
        { id = "rel_relics", branch = "titan", row = 5, name = "Reliques", maxRank = 2, cost = 1, effect = { type = "relics", mult = 2 } },
        { id = "rel_myth",   branch = "titan", row = 6, name = "Mythe",   maxRank = 1, cost = 1, effect = { type = "mythic", timer = 20, reward = 2 } },
    },
    MYTHIC = { unlockZone = 3, baseZone = 2, hpPerLevel = 2, mobs = 4, timer = 100, bossHpMult = 8,
               affixAt = { 2, 4, 7 },
               upgrade = { { ratio = 0.8, levels = 2 }, { ratio = 0.6, levels = 3 }, { ratio = 1.0, levels = 1 } },   -- désordonné exprès
               failLevels = 1, minKey = 2,
               reward = { gpsSeconds = 120, perLevel = 0.05, maxGpsSeconds = 240, itemTierPerKey = 0.5,
                          bonusItemAt = 10, setChanceMult = 3, rarityMinAt = { [2] = 3, [7] = 4 } } },   -- V5.1
    DUNGEONS = {
        { id = "dm", name = "Les Mortemines", icon = "d", boss = { name = "Edwin VanCleef", icon = "b" },
          mobs = { { name = "Mineur", icon = "m1" }, { name = "Pirate", icon = "m2" } } },
    },
    AFFIXES = {
        { id = "fortified",  name = "Fortifié",   mobHpMult = 1.25 },
        { id = "tyrannical", name = "Tyrannique", bossHpMult = 1.5 },
        { id = "hasty",      name = "Pressé",     timerMult = 0.8 },
        { id = "draining",   name = "Épuisant",   resCostMult = 2, regenMult = 0.5 },
        { id = "bounty",     name = "Prime",      goldMult = 2, weakMult = 3, critChanceAdd = 1 },
    },
    COLLECTIONS = {
        mounts = {
            { id = "gryph", name = "Griffon", source = { type = "rare", rareId = "golden_murloc", chance = 0.5 },
              bonus = { type = "bonus", target = "taxi", add = 0.1 }, activeBonus = { type = "bonus", target = "taxi", add = 0.4 } },
            { id = "zone_mount", name = "Cheval", source = { type = "zone", zone = 5 }, bonus = { type = "gps", mult = 1.05 },
              activeBonus = { type = "gps", mult = 1.2 } },
        },
        pets = {
            { id = "pet_boss", name = "Mini A", source = { type = "boss", bossId = "a", chance = 1 }, bonus = { type = "rare", reward = 1.1 } },
            { id = "pet_ach",  name = "Mini haut fait", source = { type = "achievement", id = "a1" }, bonus = { type = "click", mult = 1.1 } },
        },
        titles = {
            { id = "t_myth",  name = "%s le Héros", source = { type = "mythic", level = 5 }, bonus = { type = "gps", mult = 1.01 } },
            { id = "t_asc",   name = "%s l'Ascendant", source = { type = "ascension", count = 1 }, rarity = 4, style = "glow" },
            { id = "t_prest", name = "Prestigieux %s", source = { type = "prestige", count = 2 }, color = { 1, 0, 0 } },
            { id = "t_par",   name = "%s du Parangon", source = { type = "paragon", ranks = 3 } },
        },
    },
    ACHIEVEMENTS = {
        { id = "a1", name = "A1", stat = "clicks",         value = 10, reward = 0.01 },
        { id = "a2", name = "A2", stat = "building:peon",  value = 5,  reward = 0.02 },
        { id = "a3", name = "A3", stat = "bossKillsTotal", value = 1,  reward = 0.05 },
    },
}

local function newDB()
    return {
        version = 1, gold = 0, totalGold = 0, lifetimeGold = 0, buildings = {},
        bossIndex = 1, bossHP = nil, bossKills = 0, shards = 0, prestiges = 0, clicks = 0, lastSeen = 0,
        zone = 1, mobKills = 0, fighting = "mob", enemyHP = nil,
        stats = { taxiGold = 0, mountGold = 0, queueGold = 0, offlineGold = 0, clickGold = 0, mobGold = 0 },
        settings = { minimap = true, minimapAngle = 210, shown = false, hideInCombat = true,
            floatingText = true, scale = 1, offlineCapHours = 8 },
    }
end

---------------------------------------------------------------------------
print("Fly & Forge - tests de Economy.lua")
print("Base : '" .. BASE .. "'  |  Data.lua : " .. (hasData and "chargé" or ("absent (" .. tostring(dataErr) .. ")"))
    .. "  |  Loot.lua : " .. (hasLoot and "chargé" or ("absent (" .. tostring(lootErr) .. ")")))
---------------------------------------------------------------------------

test("aucune globale créée par Data.lua / Loot.lua / Economy.lua", function()
    eq(#leaked, 0, "globales créées (" .. table.concat(leaked, ", ") .. ")")
end)

ns.Data = FAKE

test("BuildingDef", function()
    eq(Econ.BuildingDef("peon"), FAKE.BUILDINGS[1], "peon")
    eq(Econ.BuildingDef("mine"), FAKE.BUILDINGS[2], "mine")
    eq(Econ.BuildingDef("nope"), nil, "inconnu")
end)

test("BuildingCost = floor(baseCost * growth^owned)", function()
    eq(Econ.BuildingCost("peon", 0), 15, "peon x0")
    eq(Econ.BuildingCost("peon", 1), 17, "peon x1 (17,25)")
    eq(Econ.BuildingCost("peon", 2), 19, "peon x2 (19,8375)")
    eq(Econ.BuildingCost("peon", 10), 60, "peon x10 (60,68)")
    eq(Econ.BuildingCost("mine", 0), 100, "mine x0")
    eq(Econ.BuildingCost("nope", 0), math.huge, "inconnu")
end)

test("BulkCost = somme de n achats", function()
    eq(Econ.BulkCost("peon", 0, 3), 15 + 17 + 19, "peon 0..2")
    eq(Econ.BulkCost("peon", 1, 2), 17 + 19, "peon 1..2")
    eq(Econ.BulkCost("peon", 0, 1), 15, "n = 1")
    eq(Econ.BulkCost("peon", 0, 0), 0, "n = 0")
end)

test("CanAfford", function()
    local db = newDB()
    db.gold = 50
    eq(Econ.CanAfford(db, "peon", 3), false, "3 péons (51)")
    eq(Econ.CanAfford(db, "peon", 2), true, "2 péons (32)")
    eq(Econ.CanAfford(db, "peon"), true, "n par défaut = 1")
    eq(Econ.CanAfford(db, "peon", 0), false, "n = 0")
    eq(Econ.CanAfford(db, "nope", 1), false, "inconnu")
end)

test("Buy", function()
    local db = newDB()
    db.gold = 50
    eq(Econ.Buy(db, "peon", 3), false, "trop cher")
    eq(db.gold, 50, "or inchangé après refus")
    eq(Econ.Buy(db, "peon", 2), true, "2 péons")
    eq(db.gold, 18, "or après achat")
    eq(db.buildings.peon, 2, "péons possédés")
    eq(Econ.Buy(db, "peon"), false, "3e péon (19) trop cher")
    db.gold = 19
    eq(Econ.Buy(db, "peon"), true, "3e péon")
    eq(db.gold, 0, "or")
    eq(db.buildings.peon, 3, "péons")
    eq(Econ.Buy(db, "nope"), false, "inconnu")
    eq(Econ.Buy(db, "peon", 0), false, "n = 0")
    eq(db.totalGold, 0, "un achat ne touche pas totalGold")
end)

test("BaseGPS, PermanentMult, GPS", function()
    local db = newDB()
    eq(Econ.BaseGPS(db), 0, "aucun bâtiment")
    approx(Econ.PermanentMult(db), 1, "mult sans éclats ni kills")
    db.buildings = { peon = 2, mine = 1, oldthing = 3 }   -- oldthing : bâtiment disparu de Data
    approx(Econ.BaseGPS(db), 5, "2*0,5 + 1*4")
    db.shards, db.bossKills = 10, 4
    approx(Econ.PermanentMult(db), 1.2 * 1.2, "(1+10*0,02)*(1+4*0,05)")
    approx(Econ.GPS(db), 7.2, "GPS sans bonus")
    approx(Econ.GPS(db, 1), 7.2, "GPS bonus 1")
    approx(Econ.GPS(db, 3), 21.6, "GPS bonus 3")
end)

test("ClickValue", function()
    local db = newDB()
    approx(Econ.ClickValue(db), 1, "sans rien")
    db.buildings = { peon = 2, mine = 1 }
    db.shards, db.bossKills = 10, 4
    approx(Econ.ClickValue(db), 1.44 + 7.2 * 0.05, "1*1,44 + 7,2*0,05")
    approx(Econ.ClickValue(db, 2), 3.6, "avec bonus x2")
end)

test("AddGold", function()
    local db = newDB()
    Econ.AddGold(db, 100)
    eq(db.gold, 100, "gold") eq(db.totalGold, 100, "totalGold") eq(db.lifetimeGold, 100, "lifetimeGold")
    Econ.AddGold(db, 30, "offlineGold")
    eq(db.gold, 130, "gold") eq(db.stats.offlineGold, 30, "stats.offlineGold")
    eq(db.stats.clickGold, 0, "autre stat intacte")
    Econ.AddGold(db, 0) Econ.AddGold(db, -5)
    eq(db.gold, 130, "montants nuls ou négatifs ignorés")
end)

test("OfflineGain : formule, plafond, aucune mutation", function()
    local db = newDB()
    db.buildings.peon = 2                                  -- GPS 1
    local gold, secs = Econ.OfflineGain(db, 3600)
    approx(gold, 1800, "1 h à 50 %") eq(secs, 3600, "secondes")
    gold, secs = Econ.OfflineGain(db, 100000)
    approx(gold, 14400, "plafond 8 h") eq(secs, 28800, "secondes plafonnées")
    eq(db.gold, 0, "ne mute pas l'or") eq(db.stats.offlineGold, 0, "ne mute pas les stats")
    gold, secs = Econ.OfflineGain(db, -5)
    eq(gold, 0, "secondes négatives") eq(secs, 0, "secondes négatives")
    db.settings.offlineCapHours = 1
    gold, secs = Econ.OfflineGain(db, 1e6)
    approx(gold, 1800, "plafond 1 h") eq(secs, 3600, "secondes")
    db.settings = nil
    gold, secs = Econ.OfflineGain(db, 1e6)
    eq(secs, 28800, "plafond par défaut 8 h sans settings")
    db.shards = 10                                         -- le multiplicateur permanent compte
    gold = Econ.OfflineGain(db, 100)
    approx(gold, 100 * 1.2 * 0.5, "avec éclats")
end)

test("PrestigeShards = floor(sqrt(totalGold / minGold))", function()
    local db = newDB()
    eq(Econ.PrestigeShards(db), 0, "0 or")
    db.totalGold = 999999 eq(Econ.PrestigeShards(db), 0, "juste sous 1 M")
    db.totalGold = 1e6    eq(Econ.PrestigeShards(db), 1, "1 M")
    db.totalGold = 4e6    eq(Econ.PrestigeShards(db), 2, "4 M")
    db.totalGold = 1.5e7  eq(Econ.PrestigeShards(db), 3, "15 M")
end)

test("Prestige : refus puis remise à zéro et éclats", function()
    local db = newDB()
    db.totalGold, db.gold = 999999, 5
    eq(Econ.Prestige(db), 0, "refusé sous le minimum")
    eq(db.gold, 5, "rien n'a changé") eq(db.prestiges, 0, "prestiges")

    db.gold, db.totalGold, db.lifetimeGold = 123, 4e6, 5e6
    db.buildings = { peon = 5, mine = 2 }
    db.bossIndex, db.bossHP, db.bossKills = 7, 3, 6
    db.shards, db.clicks = 1, 42
    db.stats.clickGold = 77
    local gained = Econ.Prestige(db)
    eq(gained, 2, "éclats gagnés")
    eq(db.gold, 0, "gold") eq(db.totalGold, 0, "totalGold") eq(next(db.buildings), nil, "bâtiments vidés")
    eq(db.bossIndex, 1, "bossIndex") eq(db.bossHP, nil, "bossHP") eq(db.bossKills, 0, "bossKills")
    eq(db.shards, 3, "shards cumulés") eq(db.prestiges, 1, "prestiges")
    eq(db.lifetimeGold, 5e6, "lifetimeGold conservé") eq(db.clicks, 42, "clicks conservés")
    eq(db.stats.clickGold, 77, "stats conservées")
    approx(Econ.PermanentMult(db), 1.06, "bonus des éclats actif")
end)

test("Format", function()
    eq(Econ.Format(0), "0", "0")
    eq(Econ.Format(7), "7", "7")
    eq(Econ.Format(0.5), "0,5", "0,5")
    eq(Econ.Format(999), "999", "999")
    eq(Econ.Format(999.9), "999", "999,9 tronqué")
    eq(Econ.Format(1000), "1,00 K", "1 K")
    eq(Econ.Format(1234), "1,23 K", "1,23 K")
    eq(Econ.Format(123456), "123 K", "123 K")
    eq(Econ.Format(999999), "1,00 M", "arrondi qui passe au suffixe suivant")
    eq(Econ.Format(45600000), "45,6 M", "45,6 M")
    eq(Econ.Format(7.89e9), "7,89 Md", "7,89 Md")
    eq(Econ.Format(1e12), "1,00 B", "1 B")
    eq(Econ.Format(1e15), "1,00 Bd", "1 Bd")
    eq(Econ.Format(1e18), "1,00e18", "1e18")
    eq(Econ.Format(2.5e20), "2,50e20", "2,5e20")
    eq(Econ.Format(-1234), "-1,23 K", "négatif")
    eq(Econ.Format(nil), "0", "nil")
end)

---------------------------------------------------------------------------
-- V2 (SPEC_V2 §4)
---------------------------------------------------------------------------
print("-- V2")

test("Effects : base neutre", function()
    for _, eff in ipairs({ Econ.Effects(newDB()), Econ.Effects(nil) }) do
        eq(eff.gpsMult, 1, "gpsMult") eq(eff.clickMult, 1, "clickMult") eq(eff.clickGps, 0, "clickGps")
        eq(eff.bossMult, 1, "bossMult") eq(eff.weakMult, 1, "weakMult") eq(eff.rareReward, 1, "rareReward")
        eq(eff.rareFreq, 1, "rareFreq") eq(eff.offlineRate, 0, "offlineRate") eq(eff.offlineCapHours, 0, "offlineCapHours")
        eq(eff.spellCd, 1, "spellCd") eq(eff.spellDur, 1, "spellDur") eq(eff.achMult, 1, "achMult")
        eq(next(eff.building), nil, "building") eq(#eff.synergy, 0, "synergy")
        eq(eff.bonus.taxi, 0, "bonus.taxi") eq(eff.bonus.mount, 0, "bonus.mount") eq(eff.bonus.queue, 0, "bonus.queue")
    end
end)

test("Effects : upgrades + talents (rangs) + objets + hauts faits", function()
    local db = newDB()
    db.upgrades = { u_gps = true, u_click = true, u_mine = false, ghost = true }
    db.talents = { t_click = 2, t_bonus = 1, t_off = 3, t_spell = 1, t_weak = 1, t_rare = 2, t_cg = 2, ghost = 4 }
    db.equipped = {
        weapon  = { uid = 1, stats = { click = 0.1, boss = 0.2 } },
        armor   = { uid = 2, stats = { gps = 0.1 } },
        ring    = { uid = 3, stats = { click = 0.1, gps = 0.05 } },
        trinket = { uid = 4, stats = { rare = 0.5 } },
    }
    db.achievements = { a1 = true, a2 = true, zz = true }
    local eff = Econ.Effects(db)
    approx(eff.gpsMult, 2 * 1.15, "gps : upgrade x2, objets +10 % +5 %")
    approx(eff.clickMult, 3 * 1.1 ^ 2 * 1.2, "clic : upgrade x3, talent 1,1^2, objets +20 %")
    approx(eff.bossMult, 1.2, "boss : arme +20 %")
    approx(eff.clickGps, 0.02, "clickGps : 2 x 0,01")
    approx(eff.bonus.taxi, 0.5, "bonus taxi") eq(eff.bonus.mount, 0, "bonus monture")
    approx(eff.offlineRate, 0.3, "taux hors-ligne +3 x 0,1") approx(eff.offlineCapHours, 6, "plafond +3 x 2 h")
    approx(eff.spellCd, 0.9, "recharge") approx(eff.spellDur, 1.2, "durée")
    approx(eff.weakMult, 1.5, "point faible")
    approx(eff.rareReward, 1.2 ^ 2 * 1.5, "rares : talent 1,2^2, bijou +50 %") approx(eff.rareFreq, 1.5 ^ 2, "fréquence")
    approx(eff.achMult, 1.03, "hauts faits 1 % + 2 % (inconnu ignoré)")
    eq(eff.building.mine, nil, "upgrade à false ignorée")
    approx(Econ.PermanentMult(db, eff), 2.3 * 1.03, "PermanentMult = gpsMult x hauts faits")
    approx(Econ.PermanentMult(db), 2.3 * 1.03, "eff optionnel")

    db = newDB()
    db.talents = { t_click = 9 }
    approx(Econ.Effects(db).clickMult, 1.1 ^ 5, "rang plafonné à maxRank")
end)

test("BuildingTier et paliers de production", function()
    local i, m, name, nxt = Econ.BuildingTier("peon", 0)
    eq(i, 0, "0 : palier") eq(m, 1, "0 : mult") eq(name, "Péon", "0 : nom de base") eq(nxt, 10, "0 : prochain")
    i, m, name, nxt = Econ.BuildingTier("peon", 9)
    eq(i, 0, "9 : palier") eq(nxt, 10, "9 : prochain")
    i, m, name, nxt = Econ.BuildingTier("peon", 10)
    eq(i, 1, "10 : palier") eq(m, 2, "10 : mult") eq(name, "Péon syndiqué", "10 : tierNames[1]") eq(nxt, 25, "10 : prochain")
    i, m, name, nxt = Econ.BuildingTier("peon", 30)
    eq(i, 2, "30 : palier") eq(m, 6, "30 : mult cumulé 2 x 3") eq(name, "Contremaître", "30 : nom") eq(nxt, nil, "30 : dernier palier")
    i, m, name = Econ.BuildingTier("mine", 10)
    eq(i, 1, "mine 10") eq(name, "Mine", "sans tierNames : nom de base")

    local db = newDB()
    db.buildings.peon = 10
    approx(Econ.BuildingGPS(db, "peon"), 10, "10 x 0,5 x 2")
    approx(Econ.BaseGPS(db), 10, "BaseGPS")
    db.buildings.peon = 25
    approx(Econ.BuildingGPS(db, "peon"), 75, "25 x 0,5 x 6")
    eq(Econ.BuildingGPS(db, "mine"), 0, "aucune mine")
    eq(Econ.BuildingGPS(db, "nope"), 0, "inconnu")

    db = newDB()
    db.gold, db.buildings.peon = 1e6, 9
    local ok, before, after = Econ.Buy(db, "peon", 1)
    eq(ok, true, "achat") eq(before, 0, "palier avant") eq(after, 1, "palier après")
    ok, before, after = Econ.Buy(db, "peon", 20)
    eq(before, 1, "lot : avant") eq(after, 2, "lot : après (30 péons)")
end)

test("Synergies et bonus par bâtiment", function()
    local db = newDB()
    db.buildings = { peon = 20, mine = 1 }
    db.upgrades = { u_syn = true, u_mine = true }
    local eff = Econ.Effects(db)
    eq(eff.building.mine, 2, "eff.building.mine")
    eq(#eff.synergy, 1, "une synergie") eq(eff.synergy[1].source, "peon", "source") eq(eff.synergy[1].target, "mine", "cible")
    approx(Econ.BuildingGPS(db, "mine", eff), 1 * 4 * 2 * (1 + 0.01 * 20), "mine : x2 et +1 %/péon")
    approx(Econ.BuildingGPS(db, "peon", eff), 20 * 0.5 * 2, "péons : palier 1, pas de synergie")
    approx(Econ.BaseGPS(db, eff), 9.6 + 20, "BaseGPS")
    approx(Econ.GPS(db, 1, eff), 29.6, "GPS")
    db.buildings.peon = 0
    approx(Econ.BuildingGPS(db, "mine"), 8, "synergie sans source = x1")
end)

test("BonusMult = Π (Data.BONUS[k] + eff.bonus[k])", function()
    local eff = Econ.Effects({ talents = { t_bonus = 2 } })
    approx(Econ.BonusMult({ taxi = true, queue = true }, eff), (3 + 1) * 2, "taxi + file avec talent")
    approx(Econ.BonusMult({ taxi = true }), 3, "sans eff")
    approx(Econ.BonusMult({ mount = true, taxi = false }, eff), 1.5, "clé à false ignorée")
    eq(Econ.BonusMult({}, eff), 1, "aucun bonus")
    eq(Econ.BonusMult(nil), 1, "active nil")
end)

test("ClickValue V2 : clickGps et clickMult", function()
    local db = newDB()
    db.buildings.peon = 2
    db.upgrades = { u_click = true }
    db.talents = { t_cg = 5 }
    approx(Econ.ClickValue(db), (1 + 1 * (0.05 + 0.05)) * 3, "clickGps et clickMult")
    approx(Econ.ClickValue(db, 2), 6.6, "mult")
end)

test("Boutique : UpgradeState et BuyUpgrade", function()
    local db = newDB()
    eq(Econ.UpgradeState(db, "u_gps"), "available", "sans condition")
    eq(Econ.UpgradeState(db, "u_mine"), "locked", "10 mines requises")
    eq(Econ.UpgradeState(db, "u_click"), "locked", "10 clics requis")
    eq(Econ.UpgradeState(db, "nope"), "locked", "inconnue")
    db.clicks = 10
    eq(Econ.UpgradeState(db, "u_click"), "available", "10 clics")

    db.gold = 99
    eq(Econ.BuyUpgrade(db, "u_gps"), false, "trop cher") eq(db.gold, 99, "or intact")
    db.gold = 100
    eq(Econ.BuyUpgrade(db, "u_gps"), true, "achat") eq(db.gold, 0, "or")
    eq(db.upgrades.u_gps, true, "possédée") eq(Econ.UpgradeState(db, "u_gps"), "owned", "état owned")
    db.gold = 1e6
    eq(Econ.BuyUpgrade(db, "u_gps"), false, "déjà possédée")
    eq(Econ.BuyUpgrade(db, "u_mine"), false, "verrouillée")
    db.buildings.mine = 10
    eq(Econ.BuyUpgrade(db, "u_mine"), true, "débloquée") eq(db.gold, 1e6 - 500, "or")

    eq(Econ.UpgradeState(db, "u_syn"), "locked", "sans compteurs")
    db.counters = { bossKillsTotal = 2 }
    eq(Econ.UpgradeState(db, "u_syn"), "available", "2 boss tués")
    eq(Econ.UpgradeState(db, "u_life"), "locked", "lifetimeGold 0")
    db.lifetimeGold = 1000
    eq(Econ.UpgradeState(db, "u_life"), "available", "lifetimeGold 1000")
    eq(Econ.Stat(db, "upgrades"), 2, "Stat upgrades")
end)

test("Talents : apprendre, prérequis, rang max, éclats, respec", function()
    local db = newDB()
    db.talents, db.shardsSpent, db.shards = {}, 0, 5
    eq(Econ.AvailableShards(db), 5, "éclats dispo")
    local ok, reason = Econ.CanLearnTalent(db, "t_click2")
    eq(ok, false, "prérequis manquant") eq(type(reason), "string", "raison")
    for i = 1, 3 do eq(Econ.LearnTalent(db, "t_click"), true, "rang " .. i) end
    eq(db.talents.t_click, 3, "rang 3") eq(db.shardsSpent, 3, "dépensés") eq(Econ.AvailableShards(db), 2, "dispo")
    eq((Econ.CanLearnTalent(db, "t_click2")), true, "prérequis rempli")
    eq(Econ.LearnTalent(db, "t_click2"), true, "coût 2")
    eq(db.talents.t_click2, 1, "rang") eq(Econ.AvailableShards(db), 0, "plus d'éclats")
    eq(Econ.LearnTalent(db, "t_click"), false, "pas assez d'éclats")
    ok, reason = Econ.CanLearnTalent(db, "t_click")
    eq(ok, false, "refus") eq(type(reason), "string", "raison")
    eq((Econ.CanLearnTalent(db, "nope")), false, "inconnu")
    db.shards = 10
    eq(Econ.LearnTalent(db, "t_click2"), false, "rang max (1)")
    eq(Econ.Stat(db, "talents"), 4, "Stat talents = somme des rangs")
    local eff = Econ.Effects(db)
    approx(eff.clickMult, 1.1 ^ 3, "effet au rang 3") approx(eff.bossMult, 1.5, "effet t_click2")

    eq(Econ.RespecTalents(db), 5, "remboursés")
    eq(next(db.talents), nil, "talents vidés") eq(db.shardsSpent, 0, "dépensés") eq(Econ.AvailableShards(db), 10, "dispo")
    db.shardsSpent = 5
    approx(Econ.PermanentMult(db), 1 + 10 * 0.02, "bonus d'éclats sur le TOTAL, même dépensés")
    db.shardsSpent = 50
    eq(Econ.AvailableShards(db), 0, "jamais négatif")
end)

test("SpellUnlocked", function()
    local db = newDB()
    eq(Econ.SpellUnlocked(db, "heroism"), false, "sans compteurs")
    db.counters = { bossKillsTotal = 2 }
    eq(Econ.SpellUnlocked(db, "heroism"), false, "2 boss")
    db.counters.bossKillsTotal = 3
    eq(Econ.SpellUnlocked(db, "heroism"), true, "3 boss")
    eq(Econ.SpellUnlocked(db, "free"), true, "sans unlock")
    eq(Econ.SpellUnlocked(db, "nope"), false, "inconnu")
end)

test("Stat", function()
    local db = newDB()
    db.clicks, db.lifetimeGold, db.prestiges = 5, 100, 2
    db.counters = { raresCaught = 3, bossKillsTotal = 7 }
    db.stats.taxiGold = 7
    db.upgrades = { a = true, b = true, c = false }
    db.talents = { x = 2, y = 3 }
    db.buildings.peon = 4
    eq(Econ.Stat(db, "clicks"), 5, "clicks") eq(Econ.Stat(db, "lifetimeGold"), 100, "lifetimeGold")
    eq(Econ.Stat(db, "prestiges"), 2, "prestiges") eq(Econ.Stat(db, "raresCaught"), 3, "raresCaught")
    eq(Econ.Stat(db, "bossKillsTotal"), 7, "bossKillsTotal") eq(Econ.Stat(db, "weakHits"), 0, "compteur absent")
    eq(Econ.Stat(db, "taxiGold"), 7, "taxiGold") eq(Econ.Stat(db, "offlineGold"), 0, "offlineGold")
    eq(Econ.Stat(db, "upgrades"), 2, "upgrades possédées") eq(Econ.Stat(db, "talents"), 5, "rangs")
    eq(Econ.Stat(db, "building:peon"), 4, "building:peon") eq(Econ.Stat(db, "building:mine"), 0, "building:mine")
    eq(Econ.Stat(db, "nope"), 0, "inconnue") eq(Econ.Stat(db, nil), 0, "nil")
end)

test("CheckAchievements", function()
    local db = newDB()
    db.clicks, db.buildings.peon = 10, 4
    local new = Econ.CheckAchievements(db)
    eq(#new, 1, "un nouveau") eq(new[1], "a1", "a1") eq(db.achievements.a1, true, "enregistré")
    eq(#Econ.CheckAchievements(db), 0, "pas deux fois")
    db.buildings.peon = 5
    new = Econ.CheckAchievements(db)
    eq(#new, 1, "a2") eq(new[1], "a2", "a2 (building:peon)")
    approx(Econ.PermanentMult(db), 1.03, "récompenses additives")
    db.fighting = "boss"
    Econ.DamageEnemy(db, 1e12)                              -- boss tué
    new = Econ.CheckAchievements(db)
    eq(new[1], "a3", "a3 (bossKillsTotal)")
    approx(Econ.PermanentMult(db), (1 + 0.05) * 1.08, "1 boss tué x hauts faits")
end)

test("RareGold = max(min, gpsSeconds x GPS) x rareReward", function()
    local reward = { type = "gold", gpsSeconds = 600, min = 200 }
    local db = newDB()
    db.buildings.peon = 2                                   -- GPS 1
    approx(Econ.RareGold(db, reward), 600, "600 s de prod")
    approx(Econ.RareGold(db, reward, 3), 1800, "avec mult")
    approx(Econ.RareGold(newDB(), reward), 200, "minimum")
    db.equipped = { trinket = { uid = 1, stats = { rare = 1.0 } } }
    approx(Econ.RareGold(db, reward), 1200, "bijou +100 %")
end)

test("OfflineGain V2 : taux et plafond des effets", function()
    local db = newDB()
    db.buildings.peon = 2
    db.talents = { t_off = 3 }                              -- +0,3 de taux, +6 h
    local gold, secs = Econ.OfflineGain(db, 1e6)
    eq(secs, 14 * 3600, "plafond 8 h + 6 h") approx(gold, 14 * 3600 * 0.8, "taux 0,5 + 0,3")
    gold, secs = Econ.OfflineGain(db, 1e6, Econ.Effects(db))
    approx(gold, 14 * 3600 * 0.8, "eff explicite")
    eq(db.gold, 0, "ne mute pas")
end)

test("Prestige V2 : remet les upgrades à zéro, garde talents et équipement", function()
    local db = newDB()
    db.totalGold = 4e6
    db.upgrades = { u_gps = true }
    db.talents, db.shards, db.shardsSpent = { t_click = 2 }, 3, 2
    db.items = { { uid = 1, slot = "ring", rarity = 2 } }
    db.equipped = { weapon = { uid = 2, slot = "weapon", stats = { click = 0.1 } } }
    db.achievements = { a1 = true }
    db.counters = { bossKillsTotal = 9, raresCaught = 2 }
    eq(Econ.Prestige(db), 2, "éclats")
    eq(next(db.upgrades), nil, "upgrades remises à zéro")
    eq(db.talents.t_click, 2, "talents gardés") eq(db.shards, 5, "shards") eq(db.shardsSpent, 2, "shardsSpent gardé")
    eq(Econ.AvailableShards(db), 3, "dispo")
    eq(#db.items, 1, "sac gardé") eq(db.equipped.weapon.uid, 2, "équipement gardé")
    eq(db.achievements.a1, true, "hauts faits gardés")
    eq(db.counters.bossKillsTotal, 9, "compteurs gardés") eq(db.counters.raresCaught, 2, "compteurs")
end)

---------------------------------------------------------------------------
-- V3 (SPEC_V3 §2 et §4) : zones, mobs, boss à chrono
-- Données factices : ZONE_SIZE 10, mob 10 PV x2 par niveau, or = PV/2, boss = 100e mob x4.
---------------------------------------------------------------------------
print("-- V3")

test("V3 : MobHP, MobGold, BossHP, BossGold, ZoneInfo", function()
    approx(Econ.MobHP(0), 10, "MobHP(0)") approx(Econ.MobHP(3), 80, "MobHP(3)")
    approx(Econ.MobGold(3), 40, "MobGold(3) = PV x goldFactor")
    approx(Econ.BossHP(1), 5120 * 4, "boss 1 = mob niveau 9 x4")
    approx(Econ.BossGold(1), 5120, "or du boss 1 = PV x 0,25")
    approx(Econ.BossHP(2), Econ.MobHP(19) * 4 * 1.5, "boss 2 : hpMult 1,5")
    approx(Econ.BossHP(4), Econ.MobHP(39) * 4, "zone 4 : boss A palier 1, sans table fixe")
    local z, b, t = Econ.ZoneInfo(1)
    eq(z.id, "z1", "zone 1") eq(b.id, "a", "boss A") eq(t, 0, "palier 0")
    z, b, t = Econ.ZoneInfo(2)
    eq(z.id, "z2", "zone 2") eq(b.id, "b", "boss B") eq(t, 0, "palier 0")
    z, b, t = Econ.ZoneInfo(3)
    eq(z.id, "z1", "ZONES boucle sur #ZONES") eq(b.id, "c", "boss C") eq(t, 0, "palier 0")
    z, b, t = Econ.ZoneInfo(4)
    eq(z.id, "z2", "zone 4") eq(b.id, "a", "BOSSES boucle") eq(t, 1, "palier 1")
    z, b, t = Econ.ZoneInfo(7)
    eq(b.id, "a", "zone 7") eq(t, 2, "palier 2")
    local def, tier, hp, gold = Econ.CurrentBoss({ zone = 2 })
    eq(def.id, "b", "CurrentBoss (compat)") eq(tier, 0, "palier") approx(hp, Econ.BossHP(2), "PV") approx(gold, Econ.BossGold(2), "or")
end)

test("V3 : CurrentEnemy (mob, compteur bloqué, boss)", function()
    local db = newDB()
    local e = Econ.CurrentEnemy(db)
    eq(e.kind, "mob", "mob") eq(e.name, "M1", "1er mob de la zone") eq(e.icon, "i1", "icône")
    eq(e.zone, 1, "zone") eq(e.tier, 0, "palier") eq(e.level, 0, "niveau")
    approx(e.maxHP, 10, "PV max") approx(e.hp, 10, "PV pleins") approx(e.reward, 5, "or")
    db.mobKills = 3
    e = Econ.CurrentEnemy(db)
    eq(e.name, "M2", "choix stable : (3 % 2) + 1") eq(e.level, 3, "niveau") approx(e.maxHP, 80, "PV")
    db.mobKills = 10
    e = Econ.CurrentEnemy(db)
    eq(e.level, 9, "100/100 : on farme au niveau du 100e mob")
    db.zone, db.mobKills, db.enemyHP = 2, 5, 1000
    e = Econ.CurrentEnemy(db)
    eq(e.name, "M3", "mobs de la zone 2") eq(e.level, 15, "niveau global") approx(e.hp, 1000, "PV restants")
    db.zone, db.fighting, db.enemyHP = 1, "boss", nil
    e = Econ.CurrentEnemy(db)
    eq(e.kind, "boss", "boss") eq(e.name, "Boss A", "nom") eq(e.def, FAKE.BOSSES[1], "def")
    approx(e.maxHP, 20480, "PV du boss") approx(e.reward, 5120, "or du boss")
end)

test("V3 : DamageEnemy sur les mobs (surplus, maxKillsPerHit)", function()
    local db = newDB()
    local kills, gold, bk, before = Econ.DamageEnemy(db, 5)
    eq(kills, 0, "pas de kill") eq(gold, 0, "pas d'or") eq(bk, false, "pas de boss") eq(before.kind, "mob", "ennemi avant")
    approx(db.enemyHP, 5, "PV restants")
    kills, gold = Econ.DamageEnemy(db, 5)
    eq(kills, 1, "tué pile") approx(gold, 5, "or du mob") eq(db.mobKills, 1, "compteur") eq(db.enemyHP, nil, "suivant à PV pleins")
    eq(Econ.DamageEnemy(db, 0), 0, "0 dégât")
    kills, gold = Econ.DamageEnemy(db, 20 + 40 + 10)       -- tue le niveau 1 et 2, entame le 3
    eq(kills, 2, "surplus : 2 mobs") approx(gold, 10 + 20, "or") eq(db.mobKills, 3, "compteur") approx(db.enemyHP, 70, "3e mob entamé")
    db.enemyHP = nil
    kills, gold = Econ.DamageEnemy(db, 1e9)
    eq(kills, 3, "plafond maxKillsPerHit = 3") approx(gold, 40 + 80 + 160, "or") eq(db.mobKills, 6, "compteur")
    eq(db.enemyHP, nil, "surplus perdu au plafond")
    eq(db.counters.mobKills, 6, "counters.mobKills") approx(db.stats.mobGold, 315, "stats.mobGold")
    approx(db.gold, 315, "l'or des mobs est ajouté") approx(db.totalGold, 315, "et compte pour le prestige")
end)

test("V3 : 100e mob (autoBoss), farm à 100/100", function()
    local db = newDB()
    db.mobKills = 8
    local kills, gold = Econ.DamageEnemy(db, 1e9)
    eq(kills, 2, "s'arrête au 100e mob") approx(gold, 1280 + 2560, "or") eq(db.mobKills, 10, "10/10")
    eq(db.fighting, "mob", "Econ ne lance PAS le boss (c'est Core)")
    kills, gold = Econ.DamageEnemy(db, 1e9)
    eq(kills, 3, "farm après le 100e") approx(gold, 3 * 2560, "au niveau du 100e mob") eq(db.mobKills, 10, "compteur bloqué")

    db = newDB()
    db.mobKills, db.settings.autoBoss = 8, false
    kills, gold = Econ.DamageEnemy(db, 1e9)
    eq(kills, 3, "sans autoBoss, le surplus continue") approx(gold, 1280 + 2560 + 2560, "or") eq(db.mobKills, 10, "bloqué")
end)

test("V3 : boss (pas de surplus, soin, mort, zone suivante)", function()
    local db = newDB()
    db.mobKills = 10
    Econ.StartBoss(db)
    eq(db.fighting, "boss", "StartBoss") eq(db.enemyHP, nil, "PV pleins")
    local kills, gold, bk = Econ.DamageEnemy(db, 480)
    eq(kills, 0, "pas de mob") eq(bk, false, "vivant") approx(db.enemyHP, 20000, "PV")
    Econ.HealBoss(db, 0.25)
    eq(db.enemyHP, nil, "soin plafonné aux PV max")
    Econ.DamageEnemy(db, 10480)
    Econ.HealBoss(db, 0.25)
    approx(db.enemyHP, 15120, "soin de 25 % des PV max")
    local goldBefore = db.gold
    local before
    kills, gold, bk, before = Econ.DamageEnemy(db, 1e12)
    eq(bk, true, "boss tué") eq(kills, 0, "pas de surplus sur les mobs") approx(gold, 5120, "or du boss")
    eq(before.kind, "boss", "ennemi avant") eq(before.zone, 1, "zone avant")
    eq(db.zone, 2, "zone suivante") eq(db.mobKills, 0, "0/10") eq(db.fighting, "mob", "retour aux mobs")
    eq(db.enemyHP, nil, "PV pleins") eq(db.bossKills, 1, "bossKills") eq(db.counters.bossKillsTotal, 1, "bossKillsTotal")
    approx(db.gold - goldBefore, 5120, "or ajouté") eq(db.stats.mobGold, 0, "l'or du boss n'est pas du mobGold")
    eq(Econ.CurrentEnemy(db).name, "M3", "mobs de la zone 2")
    db.enemyHP = 5
    Econ.HealBoss(db, 0.5)
    eq(db.enemyHP, 5, "HealBoss sans effet sur un mob")
end)

test("V3 : FailBoss", function()
    local db = newDB()
    db.mobKills = 10
    Econ.StartBoss(db)
    Econ.DamageEnemy(db, 100)
    Econ.FailBoss(db)
    eq(db.fighting, "mob", "retour aux mobs") eq(db.mobKills, 10, "bloqué à ZONE_SIZE")
    eq(db.enemyHP, nil, "PV pleins") eq(db.zone, 1, "même zone")
end)

test("V3 : Tick et Click passent par DamageEnemy (5e retour = mobs tués)", function()
    local db = newDB()
    db.buildings.peon = 2                                    -- GPS 1
    local gained, killed, reward, def, kills = Econ.Tick(db, 10, 1)
    approx(gained, 10, "gain") eq(killed, false, "pas de boss") eq(reward, 0, "reward") eq(def.id, "a", "boss de la zone")
    eq(kills, 1, "1 mob tué") approx(db.gold, 10 + 5, "prod + or du mob")
    local value
    value, killed, reward, def, kills = Econ.Click(db)
    approx(value, 1.05, "valeur") eq(kills, 0, "mob entamé") approx(db.enemyHP, 20 - 2.1, "dégâts x CLICK.bossMult")
    value, killed, reward, def, kills = Econ.Click(db, 1, nil, 100)
    eq(kills, 3, "critique : surplus jusqu'au plafond") eq(db.mobKills, 4, "compteur")

    db = newDB()
    db.buildings.peon = 2
    db.mobKills, db.fighting, db.enemyHP = 10, "boss", 5
    gained, killed, reward, def, kills = Econ.Tick(db, 10, 1)
    approx(gained, 10, "V6 : l'or passif continue pendant le boss") eq(killed, false, "V6 : le tick ne blesse pas le boss")
    eq(db.enemyHP, 5, "PV du boss intacts") eq(def.id, "a", "boss A") eq(kills, 0, "aucun mob") eq(db.zone, 1, "zone 1")
    local cval, ckilled = Econ.Click(db)
    eq(ckilled, false, "V6 : un clic ne blesse pas le boss") eq(db.enemyHP, 5, "PV intacts") assert(cval > 0, "or du clic")

    db = newDB()
    db.buildings.peon = 2
    db.equipped = { weapon = { uid = 1, stats = { boss = 1.0 } } }   -- dégâts x2 (mobs compris)
    gained, killed, reward, def, kills = Econ.Tick(db, 10, 1, Econ.Effects(db))
    eq(kills, 1, "20 dégâts : 1 mob") approx(db.enemyHP, 10, "le 2e entamé")
end)

test("V3 : DamageBoss (compatibilité)", function()
    local db = newDB()
    local killed, reward, def = Econ.DamageBoss(db, 1)
    eq(killed, false, "contre un mob") eq(reward, 0, "reward") eq(def.id, "a", "boss de la zone")
    db.fighting, db.enemyHP = "boss", 10
    killed, reward, def = Econ.DamageBoss(db, 100)
    eq(killed, true, "boss tué") approx(reward, 5120, "or") eq(def.id, "a", "def")
end)

test("V3 : Prestige remet la zone à zéro, garde bossKillsTotal", function()
    local db = newDB()
    db.zone, db.mobKills, db.fighting, db.enemyHP = 5, 7, "boss", 3
    db.counters = { bossKillsTotal = 4, mobKills = 400 }
    db.totalGold = 1e6
    eq(Econ.Prestige(db), 1, "prestige")
    eq(db.zone, 1, "zone 1") eq(db.mobKills, 0, "0 mob") eq(db.fighting, "mob", "mobs") eq(db.enemyHP, nil, "PV pleins")
    eq(db.counters.bossKillsTotal, 4, "bossKillsTotal gardé") eq(db.counters.mobKills, 400, "counters.mobKills gardé")
end)

test("V3 : Stat mobKills / mobGold", function()
    local db = newDB()
    db.counters = { mobKills = 12 }
    db.stats.mobGold = 99
    eq(Econ.Stat(db, "mobKills"), 12, "mobKills") eq(Econ.Stat(db, "mobGold"), 99, "mobGold")
end)

-- V6.1 : seuil de CanAutoWinBoss pour une partie à 2 péons (GPS 1, clic 1,05) sans autre effet :
-- BossSpotDamage(m) = 9,15 m ; points = chrono / 0,675 ; × 0,5 ≥ PV × 1,2
local function autoWinNeed(bossHP, timer)
    return bossHP * 1.2 / (9.15 * (timer / 0.675) * 0.5)
end

test("V6.1 : CanAutoWinBoss = BossSpotDamage x (chrono / intervalle) x 0,5 >= BossHP x 1,2", function()
    local db = newDB()
    db.buildings.peon = 2
    approx(autoWinNeed(20480, 30), 120.87, "seuil zone 1 ~120,9", 0.01)
    eq(Econ.CanAutoWinBoss(db, 120), false, "120 : sous le seuil")
    eq(Econ.CanAutoWinBoss(db, 121), true, "121 : au-dessus")
    db.equipped = { weapon = { uid = 1, stats = { boss = 1.0 } } }   -- bossMult x2
    eq(Econ.CanAutoWinBoss(db, 60), false, "bossMult x2 : 60")
    eq(Econ.CanAutoWinBoss(db, 61, Econ.Effects(db)), true, "bossMult x2 : 61 (eff explicite)")
    db.equipped = {}
    db.zone = 2
    eq(Econ.CanAutoWinBoss(db, 121), false, "dépend de la zone")
    eq(Econ.CanAutoWinBoss(newDB()), false, "sans production : jamais")
end)

---------------------------------------------------------------------------
-- V4 (SPEC_V4 §3) : ressource de clic, critique, or des mobs, chrono, butin
---------------------------------------------------------------------------
print("-- V4")

test("V4 : champs neutres de eff et ResourceStats de base", function()
    local eff = Econ.Effects(newDB())
    eq(eff.resMax, 0, "resMax") eq(eff.resRegen, 0, "resRegen") eq(eff.resRegenMult, 1, "resRegenMult")
    eq(eff.resCostMult, 1, "resCostMult") eq(eff.critChance, 0, "critChance") eq(eff.critMult, 2, "critMult de base x2")
    eq(eff.mobGoldMult, 1, "mobGoldMult") eq(eff.bossTimerAdd, 0, "bossTimerAdd")
    eq(eff.lootChanceMult, 1, "lootChanceMult") eq(eff.lootRarity, 1, "lootRarity")
    local max, regen, cost = Econ.ResourceStats(newDB())
    eq(max, 100, "max") eq(regen, 8, "régén") eq(cost, 5, "coût")
end)

test("V4 : nouveaux effets (upgrades, talents par rang, stats d'objet)", function()
    local db = newDB()
    db.upgrades = { u_res = true, u_crit = true, u_mobgold = true, u_timer = true, u_loot = true }
    db.talents = { t_res = 2 }
    db.equipped = {
        trinket = { uid = 1, stats = { regen = 0.25 } },
        weapon  = { uid = 2, stats = { crit = 0.05 } },
        ring    = { uid = 3, stats = { mobGold = 0.5 } },
    }
    local eff = Econ.Effects(db)
    approx(eff.resMax, 50, "resMax") approx(eff.resRegen, 2 + 1 * 2, "resRegen : upgrade + talent x2")
    approx(eff.resRegenMult, 1.25, "bijou +25 % de régén") approx(eff.resCostMult, 0.8 * 0.9 ^ 2, "coût x0,8 x0,9^2")
    approx(eff.critChance, 0.15, "10 % + arme 5 %") approx(eff.critMult, 3, "2 + 1")
    approx(eff.mobGoldMult, 2 * 1.5, "x2 puis anneau +50 %") approx(eff.bossTimerAdd, 10, "+10 s")
    approx(eff.lootChanceMult, 1.5, "chance de butin") approx(eff.lootRarity, 1.2, "rareté")
    local max, regen, cost = Econ.ResourceStats(db, eff)
    approx(max, 150, "max 100 + 50") approx(regen, (8 + 4) * 1.25, "régén (8 + 4) x 1,25") approx(cost, 5 * 0.648, "coût")
    local max2 = Econ.ResourceStats(db)
    approx(max2, 150, "eff optionnel")
end)

test("V4 : RollCrit", function()
    local eff = Econ.Effects({ upgrades = { u_crit = true } })   -- 10 %, x3
    eq(Econ.RollCrit(eff, function() return 0.05 end), 3, "sous la chance : critique x3")
    eq(Econ.RollCrit(eff, function() return 0.1 end), 1, "pile la chance : pas de critique (rng < chance)")
    eq(Econ.RollCrit(eff, function() return 0.9 end), 1, "au-dessus : pas de critique")
    eq(Econ.RollCrit(Econ.Effects(newDB()), function() return 0 end), 1, "0 % de chance : jamais")
    eq(Econ.RollCrit(nil), 1, "sans eff : jamais")
    eq(Econ.RollCrit(Econ.Effects({ upgrades = { u_critall = true } })), 3, "100 % avec math.random par défaut")
end)

test("V4 : or des mobs x mobGoldMult", function()
    local db = newDB()
    db.upgrades = { u_mobgold = true }
    local kills, gold = Econ.DamageEnemy(db, 10)
    eq(kills, 1, "1 mob") approx(gold, 5 * 2, "or x2") approx(db.stats.mobGold, 10, "stats.mobGold")
    approx(Econ.CurrentEnemy(db).reward, 10 * 2, "reward affiché x2 (mob niveau 1)")
    db.equipped = { ring = { uid = 1, stats = { mobGold = 0.5 } } }
    kills, gold = Econ.DamageEnemy(db, 20, Econ.Effects(db))
    approx(gold, 10 * 3, "x2 x1,5 avec eff explicite")
    db.fighting, db.enemyHP = "boss", 1
    kills, gold = Econ.DamageEnemy(db, 10)
    approx(gold, Econ.BossGold(1), "l'or du boss n'est pas multiplié")
end)

test("V4 §4 bis : Effects ajoute les bonus de sets (Loot.SetBonuses)", function()
    local db = newDB()
    db.equipped = { chest = { uid = 1, slot = "chest", set = "forgeron", stats = {} } }
    local seen
    ns.Loot = { SetBonuses = function(equipped)
        seen = equipped
        return { { type = "gps", mult = 1.1 }, { type = "resource", regen = 4 } }
    end }
    local ok, err = pcall(function()
        local eff = Econ.Effects(db)
        eq(seen, db.equipped, "reçoit db.equipped")
        approx(eff.gpsMult, 1.1, "bonus de set gps") approx(eff.resRegen, 4, "bonus de set régén")
        ns.Loot = { SetBonuses = function() error("boum") end }
        eff = Econ.Effects(db)
        eq(eff.gpsMult, 1, "SetBonuses en erreur : ignoré (appel protégé)")
        ns.Loot = { SetBonuses = function() return nil end }
        eq(Econ.Effects(db).gpsMult, 1, "retour nil : ignoré")
    end)
    ns.Loot = nil
    if not ok then error(err, 0) end
end)

test("V4.2 : durée d'épuisement (ExhaustDelay, 4e retour de ResourceStats)", function()
    eq(Econ.Effects(newDB()).resExhaust, 0, "resExhaust neutre")
    eq(Econ.ExhaustDelay(newDB()), 3, "RESOURCE.exhaustDelay absent : 3 s")
    local _, _, _, delay = Econ.ResourceStats(newDB())
    eq(delay, 3, "4e retour de ResourceStats")
    local db = newDB()
    db.upgrades = { u_exh = true }
    eq(Econ.Effects(db).resExhaust, -1, "effet resource.exhaust")
    eq(Econ.ExhaustDelay(db), 2, "3 - 1 s")
    db.upgrades = { u_exhbig = true }
    eq(Econ.ExhaustDelay(db), 0.5, "plancher 0,5 s")
    local saved = FAKE.RESOURCE.exhaustDelay
    FAKE.RESOURCE.exhaustDelay = 5
    local d = Econ.ExhaustDelay(newDB())
    FAKE.RESOURCE.exhaustDelay = saved
    eq(d, 5, "valeur de Data")
end)

test("V4.2 : MobHP sans lateStart/lateGrowth = formule V3 inchangée", function()
    approx(Econ.MobHP(25), 10 * 2 ^ 25, "MobHP(25)")
    approx(Econ.MobHP(39), 10 * 2 ^ 39, "MobHP(39)")
    approx(Econ.BossHP(4), 10 * 2 ^ 39 * 4, "BossHP(4)")
end)

test("V4.2 : facteur de fin de partie, seulement après lateStart", function()
    local saved = FAKE.MOB
    local ok, err = pcall(function()
        FAKE.MOB = { baseHP = 10, hpGrowth = 2, goldFactor = 0.5, maxKillsPerHit = 3, lateStart = 3, lateGrowth = 5 }
        -- ZONE_SIZE 10 : niveaux 0-9 = zone 1, 20-29 = zone 3, 30-39 = zone 4
        approx(Econ.MobHP(19), 10 * 2 ^ 19, "zone 2 : avant lateStart")
        approx(Econ.MobHP(29), 10 * 2 ^ 29, "zone 3 = lateStart : pas encore")
        approx(Econ.MobHP(30), 10 * 2 ^ 30 * 5, "zone 4 : x5")
        approx(Econ.MobHP(45), 10 * 2 ^ 45 * 25, "zone 5 : x5^2")
        approx(Econ.MobGold(30), 10 * 2 ^ 30 * 5 * 0.5, "l'or des mobs suit")
        approx(Econ.BossHP(3), 10 * 2 ^ 29 * 4, "boss 3 (niveau 29) inchangé")
        approx(Econ.BossHP(4), 10 * 2 ^ 39 * 5 * 4, "boss 4 hérite du facteur")
        local db = newDB()
        db.zone = 4
        approx(Econ.CurrentEnemy(db).maxHP, 10 * 2 ^ 30 * 5, "CurrentEnemy passe par MobHP")
        db.buildings.peon = 2                                -- GPS 1 : seuil = BossHP(4) x 1,15 / 30
        local need = autoWinNeed(Econ.BossHP(4), 30)
        eq(Econ.CanAutoWinBoss(db, need * 0.99), false, "CanAutoWinBoss suit BossHP (sous le seuil)")
        eq(Econ.CanAutoWinBoss(db, need * 1.01), true, "CanAutoWinBoss suit BossHP (au-dessus)")
        FAKE.MOB.lateGrowth = nil
        approx(Econ.MobHP(45), 10 * 2 ^ 45, "lateStart seul : aucun effet")
        FAKE.MOB.lateGrowth, FAKE.MOB.lateStart = 5, nil
        approx(Econ.MobHP(45), 10 * 2 ^ 45, "lateGrowth seul : aucun effet")
    end)
    FAKE.MOB = saved
    if not ok then error(err, 0) end
end)

test("V4 : BossTimer et CanAutoWinBoss avec bossTimerAdd", function()
    eq(Econ.BossTimer(newDB()), 30, "chrono de base")
    local db = newDB()
    db.upgrades = { u_timer = true }
    eq(Econ.BossTimer(db), 40, "30 + 10 s")
    db.buildings.peon = 2                                    -- GPS 1, seuil 23552
    eq(Econ.CanAutoWinBoss(db, 90), false, "V6.1 : chrono 40 s -> seuil ~90,6")
    eq(Econ.CanAutoWinBoss(db, 91), true, "V6.1 : 91")
end)

---------------------------------------------------------------------------
-- V5 (SPEC_V5 §2, §3, §5) : Parangon, Ascension, reliques, mythiques, collections
---------------------------------------------------------------------------
print("-- V5")

local function maxTalents(db)
    db.talents = {}
    local spent = 0
    for _, t in ipairs(FAKE.TALENTS) do
        db.talents[t.id] = t.maxRank
        spent = spent + t.maxRank * t.cost
    end
    return spent                                             -- 26 éclats avec les données factices
end

test("V5 : nouveaux effets (reliques, parangon, collections)", function()
    local eff = Econ.Effects(newDB())
    eq(eff.shardsMult, 1, "shardsMult") eq(eff.relicsMult, 1, "relicsMult") eq(eff.startZone, 0, "startZone")
    eq(eff.startGoldSeconds, 0, "startGoldSeconds") eq(eff.keepUpgrades, false, "keepUpgrades") eq(eff.autoBuy, false, "autoBuy")
    eq(eff.mythicTimer, 0, "mythicTimer") eq(eff.mythicReward, 1, "mythicReward")
    local db = newDB()
    db.relicTree = { rel_auto = 1, rel_keep = 1, rel_zone = 2, rel_gold = 1, rel_relics = 1, rel_myth = 1 }
    db.paragon = { par_gps = 3, par_shards = 1 }
    db.collection = { mounts = { gryph = true }, pets = {}, titles = { t_asc = true } }
    eff = Econ.Effects(db)
    eq(eff.autoBuy, true, "autoBuy") eq(eff.keepUpgrades, true, "keepUpgrades") eq(eff.startZone, 2, "startZone rang 2")
    eq(eff.startGoldSeconds, 100, "startGold") eq(eff.relicsMult, 2, "relicsMult") eq(eff.mythicTimer, 20, "mythicTimer")
    eq(eff.mythicReward, 2, "mythicReward") approx(eff.gpsMult, 1.02 ^ 3, "parangon : rang 3 sans plafond")
    approx(eff.shardsMult, 1.5, "parangon éclats") approx(eff.bonus.taxi, 0.1, "bonus de la monture possédée")
    db.relicTree.rel_zone = 9
    eq(Econ.Effects(db).startZone, 3, "relique plafonnée à maxRank")
end)

test("V5 : TalentsMaxed, ParagonCost, LearnParagon, respec qui garde le parangon", function()
    eq(Econ.ParagonCost("par_gps", 0), 1, "rang 0") eq(Econ.ParagonCost("par_gps", 1), 2, "ceil(1,5)")
    eq(Econ.ParagonCost("par_gps", 2), 3, "ceil(2,25)") eq(Econ.ParagonCost("par_gps", 3), 4, "ceil(3,375)")
    eq(Econ.ParagonCost("par_shards", 1), 4, "2 x 2") eq(Econ.ParagonCost("nope", 0), math.huge, "inconnu")
    local db = newDB()
    db.shards = 100
    eq(Econ.TalentsMaxed(db), false, "arbre vide")
    local ok, why = Econ.LearnParagon(db, "par_gps")
    eq(ok, false, "parangon verrouillé") eq(type(why), "string", "raison")
    local spent = maxTalents(db)
    eq(spent, 26, "coût total de l'arbre factice")
    db.shards, db.shardsSpent = spent + 10, spent
    eq(Econ.TalentsMaxed(db), true, "arbre plein")
    for rank = 1, 4 do eq(Econ.LearnParagon(db, "par_gps"), true, "rang " .. rank) end
    eq(db.paragon.par_gps, 4, "rang 4") eq(Econ.AvailableShards(db), 0, "1 + 2 + 3 + 4 = 10 éclats")
    ok, why = Econ.LearnParagon(db, "par_gps")
    eq(ok, false, "plus d'éclats") eq(type(why), "string", "raison")
    eq(Econ.ParagonRanks(db), 4, "ParagonRanks")
    eq(Econ.RespecTalents(db), 26, "respec : seuls les talents sont remboursés")
    eq(db.shardsSpent, 10, "le parangon reste payé") eq(db.paragon.par_gps, 4, "parangon gardé")
end)

test("V5 : prestige (shardsMult, keepUpgrades, startZone, startGold)", function()
    local db = newDB()
    db.totalGold, db.buildings.peon = 4e6, 2
    db.upgrades = { u_gps = true }                           -- GPS = 2 x 0,5 x 2 = 2
    db.relicTree = { rel_auto = 1, rel_keep = 1, rel_zone = 2, rel_gold = 1 }
    db.paragon = { par_shards = 1 }
    eq(Econ.PrestigeShards(db), 3, "floor(2 x 1,5)")
    eq(Econ.Prestige(db), 3, "prestige")
    approx(db.gold, 200, "or de départ = 100 s x 2 po/s") eq(db.totalGold, 0, "l'or de départ ne compte pas dans totalGold")
    eq(db.upgrades.u_gps, true, "keepUpgrades") eq(db.zone, 3, "startZone : zone 1 + 2") eq(db.mobKills, 0, "0 mob")
    eq(next(db.buildings), nil, "bâtiments à 0") eq(db.counters.maxZone, 3, "maxZone suit startZone") eq(db.shards, 3, "éclats")
    db = newDB()
    db.totalGold, db.buildings.peon = 4e6, 1e9
    db.relicTree = { rel_gold = 1 }
    Econ.Prestige(db)
    eq(db.gold, FAKE.PRESTIGE.minGold, "or de départ plafonné à PRESTIGE.minGold")
    db = newDB()
    db.totalGold, db.paragon = 999999, { par_shards = 5 }
    eq(Econ.PrestigeShards(db), 0, "sous le minimum : 0 même avec shardsMult")
end)

test("V5 : PrestigeShards logarithmique (PRESTIGE.logMult)", function()
    local P = FAKE.PRESTIGE
    local db = newDB()
    db.totalGold = 1e8
    eq(Econ.PrestigeShards(db), 10, "sans logMult : ancienne formule floor(sqrt(1e8 / 1e6))")
    local ok, err = pcall(function()
        P.logMult, P.logExp, P.logMinGold = 10, 1.5, 1e6
        db.totalGold = 1e7
        eq(Econ.PrestigeShards(db), 10, "floor(10 x log10(10)^1,5)")
        db.totalGold = 1e8
        eq(Econ.PrestigeShards(db), 28, "floor(10 x 2^1,5 = 28,28)")
        db.totalGold = 1e6
        eq(Econ.PrestigeShards(db), 0, "pile logMinGold : 0")
        db.totalGold = 5e5
        eq(Econ.PrestigeShards(db), 0, "sous logMinGold : 0")
        db.totalGold, db.paragon = 1e8, { par_shards = 1 }
        eq(Econ.PrestigeShards(db), 42, "x shardsMult 1,5 (floor(28 x 1,5))")
        db.paragon = {}
        P.logExp, P.logMinGold = nil, nil
        db.totalGold = 1e9
        eq(Econ.PrestigeShards(db), 30, "logExp défaut 1, logMinGold défaut minGold : 10 x 3")
        db.totalGold = 1e9
        eq(Econ.Prestige(db), 30, "Prestige utilise la nouvelle formule")
    end)
    P.logMult, P.logExp, P.logMinGold = nil, nil, nil
    if not ok then error(err, 0) end
end)

test("V5 : Ascension", function()
    local db = newDB()
    db.shards = 59
    local ok, why = Econ.CanAscend(db)
    eq(ok, false, "59 éclats") eq(type(why), "string", "raison")
    db.shards = 60
    eq((Econ.CanAscend(db)), true, "60 éclats")
    db.shards = 100
    eq(Econ.AscensionRelics(db), 3, "floor(10^0,6 = 3,98)")
    db.relicTree = { rel_relics = 1 }
    eq(Econ.AscensionRelics(db), 6, "x2")
    db.shardsSpent, db.talents, db.paragon = 20, { t_click = 2 }, { par_gps = 1 }
    db.relics, db.relicsSpent = 1, 1
    db.achievements, db.collection = { a1 = true }, { mounts = {}, pets = { pet_ach = true }, titles = {} }
    db.items, db.equipped = { { uid = 1 } }, { weapon = { uid = 2, stats = {} } }
    db.counters, db.prestiges = { bossKillsTotal = 9 }, 4
    db.totalGold, db.upgrades, db.zone = 5, { u_gps = true }, 7
    db.mythic = { key = 6, best = 5, runs = 3, timed = 2 }
    eq(Econ.Ascend(db), 6, "reliques gagnées")
    eq(db.relics, 7, "reliques") eq(db.relicsSpent, 1, "relicsSpent gardé") eq(db.ascensions, 1, "ascensions")
    eq(next(db.talents), nil, "talents remis à zéro") eq(db.shards, 0, "éclats") eq(db.shardsSpent, 0, "shardsSpent")
    eq(next(db.paragon), nil, "parangon") eq(db.zone, 1, "zone 1") eq(next(db.upgrades), nil, "boutique")
    eq(db.relicTree.rel_relics, 1, "arbre des reliques gardé") eq(db.achievements.a1, true, "hauts faits gardés")
    eq(db.collection.pets.pet_ach, true, "collection gardée") eq(#db.items, 1, "sac gardé") eq(db.equipped.weapon.uid, 2, "équipement")
    eq(db.counters.bossKillsTotal, 9, "compteurs") eq(db.prestiges, 4, "prestiges") eq(db.mythic.key, 6, "mythique gardé")
    db.shards = 100
    db.mythic.run = { key = 2 }
    eq((Econ.CanAscend(db)), false, "pas pendant une course mythique")
    eq(Econ.Ascend(db), 0, "Ascend refusé")
end)

test("V5 : reliques (coût, prérequis, rang max)", function()
    local db = newDB()
    db.relics = 3
    eq(Econ.AvailableRelics(db), 3, "dispo")
    local ok, why = Econ.CanLearnRelic(db, "rel_keep")
    eq(ok, false, "prérequis rel_auto") eq(type(why), "string", "raison")
    eq(Econ.LearnRelic(db, "rel_auto"), true, "rel_auto (1)")
    eq(Econ.LearnRelic(db, "rel_keep"), true, "rel_keep (2)")
    eq(Econ.AvailableRelics(db), 0, "plus de reliques") eq(db.relicsSpent, 3, "relicsSpent")
    eq(Econ.LearnRelic(db, "rel_zone"), false, "pas assez")
    db.relics = 10
    eq(Econ.LearnRelic(db, "rel_auto"), false, "rang max")
    eq((Econ.CanLearnRelic(db, "nope")), false, "inconnue")
    eq(Econ.RelicCost("rel_keep", 0), 2, "RelicCost")
end)

test("V5 : MythicAffixes (rotation hebdo), PV, chrono", function()
    local function ids(list) local t = {} for i, a in ipairs(list) do t[i] = a.id end return table.concat(t, ",") end
    eq(ids(Econ.MythicAffixes(1, 0)), "", "clé 1 : aucun affixe")
    eq(ids(Econ.MythicAffixes(2, 0)), "fortified", "clé 2 : 1 affixe")
    eq(ids(Econ.MythicAffixes(4, 0)), "fortified,tyrannical", "clé 4 : 2 affixes")
    eq(ids(Econ.MythicAffixes(7, 1)), "tyrannical,hasty,draining", "semaine 1")
    eq(ids(Econ.MythicAffixes(7, 4)), "bounty,fortified,tyrannical", "rotation qui boucle")
    eq(ids(Econ.MythicAffixes(7, 5)), ids(Econ.MythicAffixes(7, 0)), "déterministe (semaine 5 = semaine 0)")
    approx(Econ.MythicMobHP(2, {}), 10240, "mob +2 = 1er mob de la zone 2")
    approx(Econ.MythicMobHP(4, { "fortified" }), 10240 * 4 * 1.25, "x2 par niveau au-delà de +2, Fortifié")
    approx(Econ.MythicBossHP(2, { "fortified" }), 10240 * 8, "boss : Fortifié ne compte pas")
    approx(Econ.MythicBossHP(2, { "tyrannical" }), 10240 * 8 * 1.5, "Tyrannique")
    approx(Econ.MythicTimer(2, { "hasty" }), 80, "Pressé x0,8")
    approx(Econ.MythicTimer(2, { "hasty" }, { mythicTimer = 20 }), 100, "+20 s (relique)")
    eq(Econ.MythicUnlocked(newDB()), false, "verrouillé")
    eq(Econ.MythicUnlocked({ counters = { maxZone = 3 } }), true, "maxZone 3 = unlockZone")
end)

test("V5.1 : MythicResult (paliers, or plafonné, objets, tier)", function()
    local db = newDB()
    db.buildings.peon = 2                                    -- GPS 1
    local d, r = Econ.MythicResult(db, 4, 50, 100)
    eq(d, 3, "≤ 60 % : +3") approx(r.gold, 120 + 0.05 * 2 * 120, "or = 132 s de prod (clé 4)")
    eq(r.items, 1, "1 objet") eq(r.tier, 2, "tier = floor(4 x 0,5)") eq(r.rarityMin, 3, "rareté min") eq(r.timed, true, "timed")
    eq((Econ.MythicResult(db, 4, 70, 100)), 2, "≤ 80 % : +2")
    eq((Econ.MythicResult(db, 4, 95, 100)), 1, "≤ 100 % : +1")
    eq((Econ.MythicResult(db, 4, 100, 100)), 1, "pile le chrono : dans les temps")
    d, r = Econ.MythicResult(db, 20, 10, 100)
    approx(r.gold, 120 + 0.05 * 18 * 120, "clé 20 : 228 s") eq(r.items, 2, "2 objets dès bonusItemAt") eq(r.tier, 10, "tier 10")
    d, r = Econ.MythicResult(db, 30, 10, 100)
    approx(r.gold, 240, "plafond maxGpsSeconds")
    eq(select(2, Econ.MythicResult(db, 9, 10, 100)).items, 1, "clé 9 : 1 objet")
    eq(select(2, Econ.MythicResult(db, 10, 10, 100)).items, 2, "clé 10 : 2 objets")
    d, r = Econ.MythicResult(db, 4, 101, 100)
    eq(d, -1, "hors délai : -1") approx(r.gold, 66, "or / 2") eq(r.items, 0, "pas d'objet") eq(r.rarityMin, nil, "pas de rareté")
    eq((Econ.MythicResult(db, 2, 500, 100)), 0, "jamais sous minKey")
    eq(select(2, Econ.MythicResult(db, 7, 10, 100)).rarityMin, 4, "clé 7 : rareté 4")
    approx(select(2, Econ.MythicResult(db, 4, 50, 100, { mythicReward = 2 })).gold, 264, "x mythicReward")
    eq(select(2, Econ.MythicResult(newDB(), 20, 10, 100)).gold, 0, "sans production : pas d'or")
    local saved = FAKE.MYTHIC.reward
    FAKE.MYTHIC.reward = { rarityMinAt = saved.rarityMinAt }
    local ok, err = pcall(function()
        d, r = Econ.MythicResult(db, 4, 50, 100)
        approx(r.gold, 132, "défauts 120 / 0,05") eq(r.tier, 2, "défaut itemTierPerKey 0,5")
        approx(select(2, Econ.MythicResult(db, 30, 10, 100)).gold, 240, "défaut maxGpsSeconds 240")
        eq(select(2, Econ.MythicResult(db, 10, 10, 100)).items, 2, "défaut bonusItemAt 10")
    end)
    FAKE.MYTHIC.reward = saved
    if not ok then error(err, 0) end
end)

test("V5.1 : MYTHIC.mobGoldMult et course d'essai", function()
    local db = newDB()
    local my = FAKE.MYTHIC
    local ok, err = pcall(function()
        my.mobGoldMult = 0.6
        Econ.StartMythic(db, "dm", {}, 100)
        approx(Econ.CurrentEnemy(db).reward, 10240 * 0.5 * 0.6, "or d'un mob mythique x 0,6")
        local kills, gold = Econ.DamageEnemy(db, 10240)
        eq(kills, 1, "1 mob") approx(gold, 10240 * 0.5 * 0.6, "or gagné x 0,6")
        Econ.AbandonMythic(db)
        my.mobGoldMult = nil
        Econ.StartMythic(db, "dm", {}, 100)
        approx(Econ.CurrentEnemy(db).reward, 10240 * 0.5, "champ absent : x1")
        Econ.AbandonMythic(db)
    end)
    my.mobGoldMult = nil
    if not ok then error(err, 0) end

    db = newDB()
    db.zone, db.mobKills, db.buildings.peon = 3, 4, 2
    db.mythic = { key = 5, best = 3, runs = 2, timed = 1 }
    local goldBefore, totalBefore = db.gold, db.totalGold
    local run = Econ.StartMythic(db, "dm", {}, 100, true)
    eq(run.test, true, "course d'essai")
    run.done = true
    local delta, rewards, endedRun = Econ.EndMythic(db, 10)
    eq(delta, 0, "clé inchangée") eq(rewards.test, true, "rewards.test") eq(rewards.label, "Course d'essai", "libellé")
    eq(rewards.gold, 0, "pas d'or") eq(rewards.items, 0, "pas d'objet") eq(rewards.rarityMin, nil, "pas de rareté")
    eq(endedRun, run, "run renvoyé")
    eq(db.mythic.key, 5, "key") eq(db.mythic.best, 3, "best") eq(db.mythic.runs, 2, "runs") eq(db.mythic.timed, 1, "timed")
    eq(db.gold, goldBefore, "or inchangé") eq(db.totalGold, totalBefore, "totalGold") eq(db.stats.mythicGold or 0, 0, "mythicGold")
    eq(db.mythic.run, nil, "course terminée") eq(db.zone, 3, "progression restaurée") eq(db.mobKills, 4, "mobKills")
    Econ.StartMythic(db, "dm", {}, 100, true)
    eq(Econ.AbandonMythic(db), true, "abandon de l'essai")
    eq(db.mythic.key, 5, "abandon : clé inchangée") eq(db.mythic.runs, 2, "abandon : runs inchangé") eq(db.mythic.run, nil, "fini")
end)

test("V5.1 : AddGold(noTotal) et PrestigeThreshold", function()
    local db = newDB()
    Econ.AddGold(db, 100, "mythicGold", true)
    eq(db.gold, 100, "gold") eq(db.lifetimeGold, 100, "lifetimeGold") eq(db.totalGold, 0, "PAS dans totalGold")
    eq(db.stats.mythicGold, 100, "stats.mythicGold")
    Econ.AddGold(db, 50)
    eq(db.totalGold, 50, "sans noTotal : totalGold")
    eq(Econ.PrestigeThreshold(newDB()), 1e6, "racine : minGold")
    db = newDB()
    db.totalGold = Econ.PrestigeThreshold(db)
    eq(Econ.PrestigeShards(db), 1, "1 éclat au seuil")
    local P = FAKE.PRESTIGE
    local ok, err = pcall(function()
        P.logMult, P.logExp, P.logMinGold = 10, 1.5, 1e6
        local t = Econ.PrestigeThreshold(newDB())
        approx(t, math.ceil(1e6 * 10 ^ (0.1 ^ (1 / 1.5))), "log : logMinGold x 10^((1/logMult)^(1/logExp))")
        db = newDB()
        db.totalGold = t
        eq(Econ.PrestigeShards(db), 1, "log : 1 éclat au seuil")
        db.totalGold = t * 0.999
        eq(Econ.PrestigeShards(db), 0, "log : 0 juste en dessous")
    end)
    P.logMult, P.logExp, P.logMinGold = nil, nil, nil
    if not ok then error(err, 0) end
end)

test("V5 : course mythique (pause, mobs, boss, fin, abandon, affixes)", function()
    local db = newDB()
    db.zone, db.mobKills, db.enemyHP, db.counters = 3, 4, 7, { maxZone = 3 }
    local run = Econ.StartMythic(db, "dm", { "fortified" }, 100)
    eq(run.key, 2, "clé par défaut") eq(run.mobsTotal, 4, "mobs") eq(db.mythic.run, run, "run enregistré")
    local e = Econ.CurrentEnemy(db)
    eq(e.mythic, true, "ennemi mythique") eq(e.kind, "mob", "mob") eq(e.name, "Mineur", "nom du donjon")
    approx(e.maxHP, 12800, "PV x Fortifié") approx(e.reward, 6400, "or du mob")
    local kills, gold = Econ.DamageEnemy(db, 12800 * 2 + 100)
    eq(kills, 2, "surplus") approx(gold, 12800, "or") eq(run.mobsDone, 2, "mobsDone") approx(run.enemyHP, 12700, "PV")
    eq(db.zone, 3, "progression normale en pause : zone") eq(db.mobKills, 4, "mobKills") eq(db.enemyHP, 7, "enemyHP")
    kills = Econ.DamageEnemy(db, 1e12)
    eq(kills, 2, "les 2 derniers mobs") eq(run.fighting, "boss", "boss") eq(run.enemyHP, nil, "le surplus ne passe pas au boss")
    e = Econ.CurrentEnemy(db)
    eq(e.kind, "boss", "boss") eq(e.name, "Edwin VanCleef", "nom") approx(e.maxHP, 81920, "PV du boss")
    Econ.DamageEnemy(db, 1000)
    Econ.HealBoss(db, 0.25)
    eq(run.enemyHP, nil, "HealBoss sur le boss mythique (plafonné)")
    local _, killed = Econ.DamageEnemy(db, 1e12)
    eq(run.done, true, "boss tué : course finie") eq(killed, 0, "pas d'or de boss normal")
    eq(Econ.Prestige(db), 0, "pas de prestige pendant une course")
    db.buildings.peon = 2                                    -- GPS 1 : or de fin = 120 s (clé 2)
    local totalBefore = db.totalGold
    local delta, rewards = Econ.EndMythic(db, 50)
    eq(delta, 3, "+3") eq(db.mythic.key, 5, "clé 5") eq(db.mythic.best, 2, "record") eq(db.mythic.timed, 1, "timed")
    eq(db.mythic.runs, 1, "runs") eq(db.mythic.run, nil, "course terminée") approx(rewards.gold, 120, "or")
    eq(db.totalGold, totalBefore, "V5.1 : or mythique hors totalGold") approx(db.stats.mythicGold, 120, "stats.mythicGold")
    eq(rewards.items, 1, "1 objet") eq(rewards.tier, 1, "tier floor(2 x 0,5)")
    db.buildings = {}
    eq(db.zone, 3, "zone restaurée") eq(db.mobKills, 4, "mobKills restauré") eq(db.enemyHP, 7, "enemyHP restauré")

    Econ.StartMythic(db, "dm", {}, 100)
    eq(Econ.AbandonMythic(db), true, "abandon")
    eq(db.mythic.key, 4, "abandon : clé - 1") eq(db.mythic.runs, 2, "runs") eq(db.mythic.run, nil, "plus de course")
    db.mythic.key = 2
    Econ.StartMythic(db, "dm", {}, 100)
    Econ.AbandonMythic(db)
    eq(db.mythic.key, 2, "abandon : jamais sous minKey")
    db.mythic.key = 4
    Econ.StartMythic(db, "dm", {}, 100)
    db.mythic.run.done = true
    eq((Econ.EndMythic(db, 200)), -1, "hors délai") eq(db.mythic.key, 3, "clé 3") eq(db.mythic.best, 2, "record inchangé")

    Econ.StartMythic(db, "dm", { "draining" }, 100)
    local _, regen, cost = Econ.ResourceStats(db)
    eq(cost, 10, "Épuisant : coût x2") eq(regen, 4, "régén x0,5")
    Econ.AbandonMythic(db)
    _, regen, cost = Econ.ResourceStats(db)
    eq(cost, 5, "coût normal après la course") eq(regen, 8, "régén normale")
    Econ.StartMythic(db, "dm", { "bounty" }, 100)
    eq(db.mythic.key, 2, "Épuisant abandonné : clé 3 -> 2")
    approx(Econ.CurrentEnemy(db).reward, 10240 * 0.5 * 2, "Prime : or du mob x2")
    Econ.AbandonMythic(db)
end)

test("V5 : CheckCollections (sources d'état et à chance)", function()
    local db = newDB()
    db.achievements, db.counters, db.prestiges, db.ascensions = { a1 = true }, { maxZone = 5 }, 2, 1
    db.paragon, db.mythic = { par_gps = 3 }, { best = 5 }
    local new = Econ.CheckCollections(db, { event = "check" })
    local got = {}
    for _, n in ipairs(new) do got[#got + 1] = n.kind .. ":" .. n.def.id end
    table.sort(got)
    eq(table.concat(got, ","), "mounts:zone_mount,pets:pet_ach,titles:t_asc,titles:t_myth,titles:t_par,titles:t_prest",
        "sources d'état (zone, haut fait, mythique, ascension, prestige, parangon)")
    eq(#Econ.CheckCollections(db, { event = "check" }), 0, "pas deux fois")
    eq(#Econ.CheckCollections(db, { event = "rare", id = "golden_murloc", rng = function() return 0.6 end }), 0, "rare raté (0,6 ≥ 0,5)")
    new = Econ.CheckCollections(db, { event = "rare", id = "golden_murloc", rng = function() return 0.4 end })
    eq(#new, 1, "rare réussi") eq(new[1].def.id, "gryph", "Griffon") eq(db.collection.mounts.gryph, true, "possédé")
    eq(#Econ.CheckCollections(db, { event = "boss", id = "b", rng = function() return 0 end }), 0, "mauvais boss")
    new = Econ.CheckCollections(db, { event = "boss", id = "a", rng = function() return 0.99 end })
    eq(#new, 1, "boss A (chance 1)") eq(new[1].kind, "pets", "mascotte")
    local eff = Econ.Effects(db)
    approx(eff.bonus.taxi, 0.1, "bonus monture") approx(eff.gpsMult, 1.05 * 1.01 * 1.02 ^ 3, "bonus possédés (+ parangon)")
    local saved = FAKE.COLLECTIONS
    FAKE.COLLECTIONS = nil
    local n = #Econ.CheckCollections(newDB(), { event = "check" })
    FAKE.COLLECTIONS = saved
    eq(n, 0, "Data.COLLECTIONS absent : rien")
end)

test("V5 : BestBuilding (achat auto)", function()
    local db = newDB()
    local id, cost = Econ.BestBuilding(db)
    eq(id, "mine", "4/100 > 0,5/15") eq(cost, 100, "coût")
    db.buildings.peon = 9                                    -- le 10e péon double tous les péons (palier)
    id = Econ.BestBuilding(db)
    eq(id, "peon", "palier : le péon devient le meilleur")
    eq(db.buildings.peon, 9, "bâtiments restaurés") eq(db.buildings.mine, nil, "pas de mine fantôme")
end)

---------------------------------------------------------------------------
-- V6 (SPEC_V6 §1, §2, §4, §5)
---------------------------------------------------------------------------
print("-- V6")

test("V6 : épuisement aléatoire (ExhaustRange / ExhaustDelay)", function()
    local lo, hi = Econ.ExhaustRange(newDB())
    eq(lo, 3, "sans exhaustMin/Max : exhaustDelay (3)") eq(hi, 3, "idem")
    eq(Econ.ExhaustDelay(newDB(), nil, function() return 0.7 end), 3, "durée fixe")
    local R = FAKE.RESOURCE
    local ok, err = pcall(function()
        R.exhaustMin, R.exhaustMax = 5, 10
        local db = newDB()
        eq(Econ.ExhaustDelay(db, nil, function() return 0 end), 5, "rng 0 : 5 s")
        approx(Econ.ExhaustDelay(db, nil, function() return 0.5 end), 7.5, "rng 0,5 : 7,5 s (réel)")
        approx(Econ.ExhaustDelay(db, nil, function() return 0.999 end), 9.995, "rng 0,999")
        local d = Econ.ExhaustDelay(db)
        assert(d >= 5 and d <= 10, "math.random : entre 5 et 10 (" .. d .. ")")
        local _, _, _, mean = Econ.ResourceStats(db)
        approx(mean, 7.5, "4e retour de ResourceStats : durée moyenne")
        db.upgrades = { u_exh = true }
        lo, hi = Econ.ExhaustRange(db)
        eq(lo, 4, "- 1 s") eq(hi, 9, "- 1 s")
        db.upgrades = { u_exhbig = true }
        lo, hi = Econ.ExhaustRange(db)
        eq(lo, 0.5, "plancher 0,5 s") eq(hi, 0.5, "plancher 0,5 s")
    end)
    R.exhaustMin, R.exhaustMax = nil, nil
    if not ok then error(err, 0) end
end)

test("V6 : BossSpotDamage et IsBossStage", function()
    local db = newDB()
    db.buildings.peon = 2                                    -- GPS 1, clic 1,05
    approx(Econ.BossSpotDamage(db), (1.05 + 1 * 2) * 3, "(clic + GPS x 2) x 3 (défauts)")
    approx(Econ.BossSpotDamage(db, 2), 9.15 * 2, "mult")
    approx(Econ.BossSpotDamage(db, 1, nil, 2), 9.15 * 2, "critique")
    db.talents = { t_weak = 1 }
    approx(Econ.BossSpotDamage(db), 9.15 * 1.5, "x eff.weakMult")
    db.talents = {}
    db.equipped = { weapon = { uid = 1, stats = { boss = 1.0 } } }
    approx(Econ.BossSpotDamage(db), 9.15 * 2, "x eff.bossMult (bossMultExp absent = 1)")
    local savedSpots = FAKE.BOSS_SPOTS
    FAKE.BOSS_SPOTS = { bossMultExp = 0.5 }
    local vExp = Econ.BossSpotDamage(db)
    db.equipped = { weapon = { uid = 1, stats = { boss = 3.0 } } }   -- bossMult x4
    local vExp4 = Econ.BossSpotDamage(db)
    FAKE.BOSS_SPOTS = savedSpots
    approx(vExp, 9.15 * math.sqrt(2), "V7 : x bossMult ^ 0,5 (bossMult 2)")
    approx(vExp4, 9.15 * 2, "V7 : bossMult 4 -> x2")
    db.equipped = {}
    local saved = FAKE.BOSS_SPOTS
    FAKE.BOSS_SPOTS = { gpsSeconds = 1, mult = 2 }
    local v = Econ.BossSpotDamage(db)
    FAKE.BOSS_SPOTS = saved
    approx(v, (1.05 + 1) * 2, "BOSS_SPOTS.gpsSeconds / mult")

    eq(Econ.IsBossStage(newDB()), false, "mobs")
    db = newDB()
    db.fighting = "boss"
    eq(Econ.IsBossStage(db), true, "boss de zone")
    db.fighting = "mob"
    Econ.StartMythic(db, "dm", {}, 100)
    eq(Econ.IsBossStage(db), false, "mobs mythiques")
    db.mythic.run.fighting = "boss"
    eq(Econ.IsBossStage(db), true, "boss mythique")
    db.mythic.run.done = true
    eq(Econ.IsBossStage(db), false, "boss mythique mort")
end)

test("V6/V7.1 : base mythique dynamique (MYTHIC.baseFromMaxZone, sur cycleMaxZone)", function()
    local db = newDB()
    db.counters = { maxZone = 40, cycleMaxZone = 10 }
    eq(Econ.MythicBaseZone(db), 2, "sans baseFromMaxZone : baseZone")
    local my = FAKE.MYTHIC
    local ok, err = pcall(function()
        my.baseFromMaxZone = 0.8
        eq(Econ.MythicBaseZone(db), 8, "max(2, floor(cycleMaxZone 10 x 0,8)) : le record à vie (40) est ignoré")
        eq(Econ.MythicBaseZone({ counters = { maxZone = 40, cycleMaxZone = 1 } }), 2, "début de cycle : baseZone")
        approx(Econ.MythicMobHP(2, {}, 8), Econ.MobHP(70), "PV au niveau du 1er mob de la zone 8")
        approx(Econ.MythicMobHP(2, {}), Econ.MobHP(10), "sans baseZone : MYTHIC.baseZone")
        local run = Econ.StartMythic(db, "dm", {}, 100)
        eq(run.baseZone, 8, "base figée dans la course")
        db.counters.cycleMaxZone = 50
        approx(Econ.CurrentEnemy(db).maxHP, Econ.MobHP(70), "la course garde sa base")
        db.mythic.run.fighting = "boss"
        approx(Econ.CurrentEnemy(db).maxHP, Econ.MobHP(70) * 8, "boss mythique sur la même base")
        Econ.AbandonMythic(db)
    end)
    my.baseFromMaxZone = nil
    if not ok then error(err, 0) end
end)

---------------------------------------------------------------------------
-- V7 (SPEC_V7 §1) : difficulté NG+
---------------------------------------------------------------------------
print("-- V7")

test("V7 : NGLevel", function()
    eq(Econ.NGLevel(newDB()), 0, "nouvelle partie")
    eq(Econ.NGLevel({ prestiges = 3 }), 3, "3 prestiges = NG+3")
    eq(Econ.NGLevel({ prestiges = 3, ngBaseAtAscension = 2 }), 1, "depuis l'Ascension")
    eq(Econ.NGLevel({ prestiges = 3, ngBaseAtAscension = 5 }), 0, "jamais négatif")
    eq(Econ.NGLevel(nil), 0, "sans db")
end)

test("V7 : PV, or, boss et mythiques en NG+ (Data.NG)", function()
    approx(Econ.MobHP(10, 2), Econ.MobHP(10), "sans Data.NG : aucun effet (PV)")
    approx(Econ.MobGold(10, 2), Econ.MobGold(10), "sans Data.NG : aucun effet (or)")
    approx(Econ.BossHP(1, 2), Econ.BossHP(1), "sans Data.NG : aucun effet (boss)")
    local ok, err = pcall(function()
        FAKE.NG = { hpMult = 6, goldExp = 0.5, mythicHpMult = 3 }
        approx(Econ.MobHP(10, 2), Econ.MobHP(10) * 36, "PV x 6^2")
        approx(Econ.MobGold(10, 2), Econ.MobGold(10) * 6, "or x 6^(2 x 0,5) seulement")
        approx(Econ.BossHP(1, 2), Econ.BossHP(1) * 36, "boss : hérite des PV des mobs")
        approx(Econ.BossGold(1, 2), Econ.BossGold(1) * 6, "or du boss x 6")
        local db = newDB()
        db.prestiges = 2
        local e = Econ.CurrentEnemy(db)
        approx(e.maxHP, 10 * 36, "CurrentEnemy : PV du mob en NG+2") approx(e.reward, 5 * 6, "or du mob en NG+2")
        local _, _, bossHP = Econ.CurrentBoss(db)
        approx(bossHP, Econ.BossHP(1) * 36, "CurrentBoss en NG+2")
        db = newDB()
        db.prestiges = 1
        local kills, gold = Econ.DamageEnemy(db, 60)
        eq(kills, 1, "mob NG+1 : 60 PV") approx(gold, 5 * math.sqrt(6), "or x 6^0,5")
        FAKE.NG.bossHpMult = 2
        approx(Econ.BossHP(1, 2), Econ.BossHP(1) * 36 * 4, "NG.bossHpMult ^ ng en plus")
        FAKE.NG.bossHpMult = nil
        approx(Econ.MythicMobHP(2, {}, nil, 2), 10240 * 9, "mythique x 3^2 (mythicHpMult, pas hpMult)")
        approx(Econ.MythicBossHP(2, {}, nil, 2), 10240 * 8 * 9, "boss mythique x 3^2")
        db = newDB()
        db.prestiges = 2
        local run = Econ.StartMythic(db, "dm", {}, 100)
        eq(run.ng, 2, "niveau NG figé dans la course")
        approx(Econ.CurrentEnemy(db).maxHP, 10240 * 9, "course en NG+2")
        Econ.AbandonMythic(db)
        db = newDB()
        db.totalGold, db.prestiges = 4e6, 2
        eq(Econ.PrestigeShards(db), 2, "éclats inchangés sans shardBonus")
        FAKE.NG.shardBonus = 0.5
        eq(Econ.PrestigeShards(db), 4, "NG.shardBonus : floor(2 x (1 + 0,5 x 2))")
        FAKE.NG.shardBonus = 0.10                            -- valeur de Data : +10 % par niveau NG
        db.totalGold = 1e8                                   -- base floor(sqrt(100)) = 10
        eq(Econ.PrestigeShards(db), 12, "NG+2 : floor(10 x 1,2)")
        db.prestiges = 0
        eq(Econ.PrestigeShards(db), 10, "NG+0 : pas de bonus")
        db.totalGold, db.prestiges = 4e6, 2
        FAKE.NG.shardBonus = nil
        db = newDB()
        db.prestiges, db.shards = 4, 100
        Econ.Ascend(db)
        eq(db.ngBaseAtAscension, 4, "Ascension : base = prestiges") eq(Econ.NGLevel(db), 0, "NG+0 après l'Ascension")
    end)
    FAKE.NG = nil
    if not ok then error(err, 0) end
end)

test("V7 : plafond des bâtiments (Data.BUILDING_CAP, effet cap)", function()
    local db = newDB()
    eq(Econ.BuildingCap(db), math.huge, "sans BUILDING_CAP : pas de plafond")
    eq(Econ.AllBuildingsMaxed(db), false, "sans plafond : jamais au max")
    db.gold, db.buildings.peon = 1e12, 20
    eq((Econ.Buy(db, "peon", 10)), true, "sans plafond : achat libre") eq(db.buildings.peon, 30, "30")
    local ok, err = pcall(function()
        FAKE.BUILDING_CAP = 20
        db = newDB()
        db.gold, db.buildings.peon = 1e12, 15
        eq(Econ.BuildingCap(db), 20, "plafond 20")
        eq(Econ.BuyCount(db, "peon", 10), 5, "10 demandés, 5 achetables")
        eq(Econ.BulkCost("peon", 15, 10, 20), Econ.BulkCost("peon", 15, 5), "BulkCost plafonné (4e paramètre)")
        local gold0 = db.gold
        local bok, _, _, bought = Econ.Buy(db, "peon", 10)
        eq(bok, true, "achat") eq(bought, 5, "5 achetés") eq(db.buildings.peon, 20, "20/20")
        approx(gold0 - db.gold, Econ.BulkCost("peon", 15, 5), "seuls 5 sont payés")
        eq((Econ.Buy(db, "peon", 1)), false, "au plafond : refusé") eq(Econ.CanAfford(db, "peon", 1), false, "CanAfford faux")
        eq(Econ.AllBuildingsMaxed(db), false, "la mine n'est pas au max")
        eq((Econ.BestBuilding(db)), "mine", "achat auto : ignore le péon au plafond")
        db.buildings.mine = 20
        eq(Econ.AllBuildingsMaxed(db), true, "tout au plafond")
        eq(Econ.BestBuilding(db), nil, "achat auto : plus rien à acheter")
        db.upgrades = { u_cap = true }
        eq(Econ.Effects(db).capAdd, 5, "effet cap") eq(Econ.BuildingCap(db), 25, "plafond 25")
        eq(Econ.AllBuildingsMaxed(db), false, "plafond relevé : plus au max")
        eq((Econ.Buy(db, "peon", 1)), true, "achat possible au-delà de 20")

        -- §4 ter : plafond redescendu sous le nombre possédé (amélioration perdue, respec)
        db = newDB()
        db.gold, db.buildings.peon, db.buildings.mine = 1e12, 25, 20
        local gpsBefore = Econ.BuildingGPS(db, "peon")
        eq(Econ.BuyCount(db, "peon", 10), 0, "possédés > plafond : 0 achetable")
        eq(Econ.CanAfford(db, "peon", 1), false, "CanAfford faux") eq((Econ.Buy(db, "peon", 1)), false, "achat refusé")
        eq(db.buildings.peon, 25, "rien ne change") eq(Econ.BulkCost("peon", 25, 10, 20), 0, "BulkCost : 0")
        eq(Econ.AllBuildingsMaxed(db), true, "au-dessus du plafond = au max") eq(Econ.BestBuilding(db), nil, "achat auto : rien")
        approx(Econ.BuildingGPS(db, "peon"), gpsBefore, "la production n'est pas plafonnée")
        FAKE.CAP_STEPS = { { cap = 20, hint = "A" }, { cap = 25, hint = "B" } }
        eq(Econ.CapStep(db).hint, "A", "étape du plafond 20")
        db.upgrades = { u_cap = true }
        eq(Econ.CapStep(db).hint, "B", "étape du plafond 25")
        FAKE.BUILDING_CAP = 30
        eq(Econ.CapStep(db).hint, "B", "plus haute étape <= plafond")
        FAKE.CAP_STEPS = nil
        eq(Econ.CapStep(db), nil, "sans CAP_STEPS : nil")
    end)
    FAKE.BUILDING_CAP, FAKE.CAP_STEPS = nil, nil
    if not ok then error(err, 0) end
end)

test("V7.1 : cycleMaxZone (record du cycle) : boss tué, prestige, Ascension, déblocage", function()
    local db = newDB()
    db.counters = { maxZone = 30, cycleMaxZone = 2 }
    db.mobKills, db.fighting, db.zone = 10, "boss", 3
    Econ.DamageEnemy(db, math.huge)
    eq(db.zone, 4, "zone 4") eq(db.counters.cycleMaxZone, 4, "cycleMaxZone suit la progression")
    eq(db.counters.maxZone, 30, "maxZone (record à vie) inchangé")
    db.totalGold = 4e6
    Econ.Prestige(db)
    eq(db.counters.cycleMaxZone, 0, "prestige : cycleMaxZone remis à 0") eq(db.counters.maxZone, 30, "maxZone gardé")
    eq(Econ.MythicUnlocked(db), true, "déblocage mythique sur maxZone : définitif")
    db.relicTree = { rel_zone = 2 }
    db.totalGold = 4e6
    Econ.Prestige(db)
    eq(db.zone, 3, "startZone +2") eq(db.counters.cycleMaxZone, 3, "cycle qui démarre en zone 3")
    db.counters.cycleMaxZone, db.shards, db.relicTree = 12, 100, {}
    Econ.Ascend(db)
    eq(db.counters.cycleMaxZone, 0, "Ascension : cycleMaxZone remis à 0") eq(db.counters.maxZone, 30, "maxZone gardé")
end)

test("V7.2 : plancher de PV des boss (BOSS_SPOTS.minHits), figé au démarrage", function()
    local db = newDB()
    db.buildings.peon = 1e6
    local spot = Econ.BossSpotDamage(db, 1, nil, 1)
    approx(Econ.BossFightHP(db, 1), math.max(Econ.BossHP(1), spot), "sans minHits : plancher = 1 point")
    local saved = FAKE.BOSS_SPOTS
    local ok, err = pcall(function()
        FAKE.BOSS_SPOTS = { minHits = 10 }
        approx(Econ.BossFloorHP(db, 1), spot * 10, "plancher = 10 points")
        assert(spot * 10 > Econ.BossHP(1), "le plancher dépasse les PV normaux")
        db.mobKills = 10
        Econ.StartBoss(db, Econ.BossFightHP(db, 1))
        local e = Econ.CurrentEnemy(db)
        approx(e.maxHP, spot * 10, "PV max = plancher") eq(e.hpFloor, true, "hpFloor")
        approx(e.reward, Econ.BossGold(1), "or du boss sur les PV normaux")
        db.buildings.peon = 2e6                              -- « buff » en plein combat
        approx(Econ.CurrentEnemy(db).maxHP, spot * 10, "PV max figés pour tout le combat")
        local _, _, killed = Econ.DamageEnemy(db, spot)
        eq(killed, false, "un point ne suffit plus") approx(db.enemyHP, spot * 9, "9 points restants")
        Econ.HealBoss(db, 0.05)
        approx(db.enemyHP, spot * 9.5, "soin relatif aux PV max figés")
        local gold
        _, gold, killed = Econ.DamageEnemy(db, spot * 100)
        eq(killed, true, "boss tué") approx(gold, Econ.BossGold(1), "or normal") eq(db.bossMaxHP, nil, "PV figés effacés")
        db.mobKills = 10
        Econ.StartBoss(db, 123)
        Econ.FailBoss(db)
        eq(db.bossMaxHP, nil, "échec : PV figés effacés")
        db = newDB()
        db.buildings.peon = 1e6
        eq(Econ.CanAutoWinBoss(db, 1), true, "10 points x 1,2 < moitié de 44 points : gagnable")
        FAKE.BOSS_SPOTS = { minHits = 20 }
        eq(Econ.CanAutoWinBoss(db, 1), true, "V7.6 : CanAutoWinBoss ignore le plancher (PV normaux)")
        approx(Econ.BossFightHP(db, 1), spot * 20, "V7.6 : les combats joués gardent le plancher")
        db = newDB()
        Econ.StartMythic(db, "dm", {}, 100)
        db.mythic.run.fighting = "boss"
        approx(Econ.MythicFightHP(db, 1), 81920, "boss mythique : PV normaux si le plancher est plus bas")
        db.mythic.run.bossMaxHP = 1e9
        local me = Econ.CurrentEnemy(db)
        eq(me.maxHP, 1e9, "boss mythique : PV figés (run.bossMaxHP)") eq(me.hpFloor, true, "hpFloor")
        Econ.AbandonMythic(db)
    end)
    FAKE.BOSS_SPOTS = saved
    if not ok then error(err, 0) end
end)

test("V7.2 : MOB.earlyMult (zones normales) et RARE.goldRampZones", function()
    local hp0, hp10, hp20 = Econ.MobHP(0), Econ.MobHP(10), Econ.MobHP(20)
    local boss2, myth = Econ.BossHP(2), Econ.MythicMobHP(2, {})
    local reward = { type = "gold", gpsSeconds = 600, min = 200 }
    local db = newDB()
    db.buildings.peon = 2                                    -- GPS 1
    approx(Econ.RareGold(db, reward), 600, "sans goldRampZones : inchangé")
    local ok, err = pcall(function()
        FAKE.MOB.earlyMult = { 1, 5 }
        approx(Econ.MobHP(0), hp0, "zone 1 : x1")
        approx(Econ.MobHP(10), hp10 * 5, "zone 2 : x5")
        approx(Econ.MobHP(20), hp20, "zone 3 : pas d'entrée -> x1")
        approx(Econ.MobGold(10), Econ.MobHP(10) * 0.5, "l'or des mobs suit")
        approx(Econ.BossHP(2), boss2 * 5, "le boss de la zone 2 en hérite")
        approx(Econ.MythicMobHP(2, {}), myth, "base mythique (zone 2) : pas d'earlyMult")
        FAKE.RARE = { goldRampZones = 10 }
        db.zone = 1
        approx(Econ.RareGold(db, reward), 60, "zone 1 : x0,1")
        db.zone = 5
        approx(Econ.RareGold(db, reward), 300, "zone 5 : x0,5")
        db.zone = 12
        approx(Econ.RareGold(db, reward), 600, "zone 12 : plein montant")
        db.zone = 2
        Econ.StartMythic(db, "dm", {}, 100)
        approx(Econ.RareGold(db, reward), 120, "en mythique : zone normale du cycle (2)")
        Econ.AbandonMythic(db)
    end)
    FAKE.MOB.earlyMult, FAKE.RARE = nil, nil
    if not ok then error(err, 0) end
end)

local FAKE_PERSONAL = {
    { id = "pers_power", name = "Puissance", baseCost = 10, growth = 2, effect = { type = "click", mult = 1.5 } },
    { id = "pers_crit", name = "Précision", baseCost = 100, growth = 1, effect = { type = "crit", chance = 0.05 }, maxLevel = 3 },
}

test("V7 : améliorations « Personnage » (Data.PERSONAL)", function()
    local db = newDB()
    db.gold = 1e6
    eq((Econ.BuyPersonal(db, "pers_power", 1)), false, "Data.PERSONAL absent : rien à acheter")
    eq(Econ.PersonalCost("pers_power", 0), math.huge, "absent : coût infini")
    db.personal = { pers_power = 3 }
    eq(Econ.Effects(db).clickMult, 1, "absent : niveaux ignorés")
    local ok, err = pcall(function()
        FAKE.PERSONAL = FAKE_PERSONAL
        eq(Econ.PersonalCost("pers_power", 0), 10, "niveau 0 -> 1 : 10") eq(Econ.PersonalCost("pers_power", 3), 80, "10 x 2^3")
        db = newDB()
        db.gold = 75
        local bok, level, bought, cost = Econ.BuyPersonal(db, "pers_power", 3)
        eq(bok, true, "achat x3") eq(level, 3, "niveau 3") eq(bought, 3, "3 achetés") eq(cost, 70, "10 + 20 + 40")
        eq(db.gold, 5, "or restant") eq(db.personal.pers_power, 3, "db.personal")
        eq((Econ.BuyPersonal(db, "pers_power", 1)), false, "trop cher (80)")
        eq(Econ.CanAffordPersonal(db, "pers_power", 1), false, "CanAffordPersonal")
        approx(Econ.Effects(db).clickMult, 1.5 ^ 3, "effet au rang = niveau")
        approx(Econ.ClickValue(db), 1.5 ^ 3, "valeur du clic")
        db.gold = 1e6
        bok, level, bought = Econ.BuyPersonal(db, "pers_crit", 10)
        eq(bok, true, "critique") eq(bought, 3, "plafonné à maxLevel 3") eq(level, 3, "niveau 3")
        eq((Econ.BuyPersonal(db, "pers_crit", 1)), false, "niveau max")
        approx(Econ.Effects(db).critChance, 0.15, "3 x 5 %")
        db.personal.pers_crit = 9
        approx(Econ.Effects(db).critChance, 0.15, "effet plafonné à maxLevel")
        eq((Econ.BuyPersonal(db, "nope", 1)), false, "inconnue")
        db.totalGold = 4e6
        Econ.Prestige(db)
        eq(next(db.personal), nil, "prestige : remis à zéro")
        db.personal, db.relicTree, db.totalGold = { pers_power = 2 }, { rel_keep = 1, rel_auto = 1 }, 4e6
        Econ.Prestige(db)
        eq(next(db.personal), nil, "remis à zéro même avec keepUpgrades")
        eq(Econ.BestBuilding(db) ~= "pers_power", true, "l'achat auto ne regarde que les bâtiments")
    end)
    FAKE.PERSONAL = nil
    if not ok then error(err, 0) end
end)

test("V7 : emplacements actifs (ActiveSlots, effet slots, activeBonus)", function()
    local db = newDB()
    eq(Econ.ActiveSlots(db, nil, "mount"), 1, "1 monture") eq(Econ.ActiveSlots(db, nil, "pet"), 1, "1 mascotte")
    eq(Econ.ActiveSlots(db, nil, "title"), 1, "1 titre")
    db.upgrades = { u_slot = true }
    eq(Econ.Effects(db).slots.mount, 1, "effet slots") eq(Econ.ActiveSlots(db, nil, "mount"), 2, "2 montures")
    eq(Econ.ActiveSlots(db, nil, "pet"), 1, "mascottes inchangées")
    db = newDB()
    db.collection = { mounts = { gryph = true, zone_mount = true }, pets = {}, titles = {} }
    local eff = Econ.Effects(db)
    approx(eff.bonus.taxi, 0.1, "possédé, inactif : petit bonus") approx(eff.gpsMult, 1.05, "possédé")
    db.active = { mount = { "gryph" } }
    approx(Econ.Effects(db).bonus.taxi, 0.5, "actif : 0,1 + 0,4")
    db.active = { mount = { "gryph", "zone_mount" } }
    approx(Econ.Effects(db).gpsMult, 1.05, "1 emplacement : seul le 1er actif compte")
    db.upgrades = { u_slot = true }
    approx(Econ.Effects(db).gpsMult, 1.05 * 1.2, "2 emplacements : les deux comptent")
    db.active = { mount = { "nope", "gryph" } }
    db.upgrades = {}
    approx(Econ.Effects(db).bonus.taxi, 0.5, "un id inconnu n'occupe pas d'emplacement")
    db.collection.mounts.gryph = nil
    approx(Econ.Effects(db).bonus.taxi, 0, "non possédé : aucun bonus")
end)

test("V7 : bonus temps mort craft et pêche (clés génériques), stats", function()
    local saved = { craft = FAKE.BONUS.craft, fish = FAKE.BONUS.fish }
    local ok, err = pcall(function()
        eq(Econ.BonusMult({ craft = true }), 1, "BONUS.craft absent : x1")
        FAKE.BONUS.craft, FAKE.BONUS.fish = 2, 1.5
        approx(Econ.BonusMult({ craft = true }), 2, "craft x2")
        approx(Econ.BonusMult({ craft = true, fish = true, taxi = true }), 2 * 1.5 * 3, "cumul avec taxi")
        approx(Econ.BonusMult({ craft = true, fish = true }, { bonus = { craft = 0.5 } }), 2.5 * 1.5, "eff.bonus.craft")
        local eff = Econ.Effects(newDB())
        eq(eff.bonus.craft, 0, "eff.bonus.craft = 0") eq(eff.bonus.fish, 0, "eff.bonus.fish = 0")
        local db = newDB()
        db.stats.craftGold, db.stats.fishGold, db.stats.mythicGold = 12, 34, 56
        eq(Econ.Stat(db, "craftGold"), 12, "Stat craftGold") eq(Econ.Stat(db, "fishGold"), 34, "Stat fishGold")
        eq(Econ.Stat(db, "mythicGold"), 56, "Stat mythicGold")
    end)
    FAKE.BONUS.craft, FAKE.BONUS.fish = saved.craft, saved.fish
    if not ok then error(err, 0) end
end)

---------------------------------------------------------------------------
-- Core.lua chargé avec des stubs WoW : migration, login, chrono, callbacks
---------------------------------------------------------------------------
test("V3 Core : migration v1 (bossIndex 8), login, défi, chrono, callbacks", function()
    local clock, tickFn, callbackErrors = 1000, nil, {}
    local frames = {}
    local function NewFrame()
        local fr = { scripts = {} }
        function fr:RegisterEvent() end
        function fr:UnregisterEvent() end
        function fr:SetScript(name, fn) self.scripts[name] = fn end
        frames[#frames + 1] = fr
        return fr
    end
    local STUBS = {
        CreateFrame = NewFrame,
        time = function() return 5000000 end,
        GetLocale = function() return "frFR" end,
        GetTime = function() return clock end,
        C_Timer = { NewTicker = function(_, fn) if not tickFn then tickFn = fn end return {} end },
        DEFAULT_CHAT_FRAME = { AddMessage = function() end },
        geterrorhandler = function() return function(e) callbackErrors[#callbackErrors + 1] = tostring(e) end end,
    }
    for k, v in pairs(STUBS) do _G[k] = v end
    local ok, err = pcall(function()
        ns.Data = FAKE
        local loaded, why = load("Locale.lua")                -- V8 : ns.SetLanguage (français = clés)
        assert(loaded, why)
        loaded, why = load("Core.lua")
        assert(loaded, why)
        _G.FlyAndForgeLog = nil
        loaded, why = load("Telemetry.lua")                   -- V6.1 : le journal suit tout le test
        assert(loaded, why)
        local F = ns.F
        local function fire(event, ...)
            for _, fr in ipairs(frames) do
                if fr.scripts.OnEvent then fr.scripts.OnEvent(fr, event, ...) end
            end
        end

        -- la vraie sauvegarde de l'utilisateur : v1, bossIndex = 8
        _G.FlyAndForgeDB = { version = 1, gold = 500, bossIndex = 8, bossHP = 123, bossKills = 7,
            buildings = { peon = 3 }, lastSeen = 0, settings = { minimap = false },
            items = { { uid = 1, slot = "armor" }, { uid = 2, slot = "ring" } },
            equipped = { armor = { uid = 3, slot = "armor" } },
            active = { mount = "gryph", title = "t_asc" } }
        fire("ADDON_LOADED", "FlyAndForge")
        local db = F.db
        eq(db, _G.FlyAndForgeDB, "F.db") eq(db.version, 8, "version 8 (V7.1)")
        eq(db.counters.cycleMaxZone, 8, "V7.1 : cycleMaxZone = zone actuelle")
        eq(db.ngBaseAtAscension, 0, "V7 : ngBaseAtAscension")
        eq(db.counters.maxZone, 8, "V5 : maxZone = zone migrée") eq(db.mythic.key, 2, "V5 : clé +2")
        eq(type(db.collection.titles), "table", "V5 : collection") eq(db.settings.autoBuy, true, "V5 : autoBuy")
        eq(db.relics, 0, "V5 : reliques") eq(type(db.paragon), "table", "V5 : parangon")
        eq(type(db.active.mount), "table", "V7 : montures actives en liste") eq(db.active.mount[1], "gryph", "ancien id gardé")
        eq(#db.active.pet, 0, "mascottes : liste vide") eq(db.active.title, "t_asc", "titre gardé (id)")
        eq(db.zone, 8, "zone = bossIndex") eq(db.mobKills, 0, "0 mob") eq(db.fighting, "mob", "mobs") eq(db.enemyHP, nil, "PV pleins")
        eq(db.counters.bossKillsTotal, 7, "bossKillsTotal (migration v2)") eq(db.counters.mobKills, 0, "counters.mobKills")
        eq(db.stats.mobGold, 0, "stats.mobGold") eq(db.settings.autoBoss, true, "autoBoss")
        eq(db.settings.minimap, false, "réglage gardé") eq(db.gold, 500, "or gardé") eq(db.buildings.peon, 3, "bâtiments gardés")
        eq(db.bossIndex, 8, "bossIndex gardé (plus lu)")
        eq(db.equipped.armor, nil, "V4 : plus d'emplacement armor") eq(db.equipped.chest.uid, 3, "armor -> chest")
        eq(db.equipped.chest.slot, "chest", "slot de l'objet équipé") eq(db.items[1].slot, "chest", "slot dans le sac")
        eq(db.items[2].slot, "ring", "autres objets intacts") eq(#db.items, 2, "rien d'ajouté au sac")

        -- une sauvegarde v3 coupée en plein boss : retour au farm à 100/100
        _G.FlyAndForgeDB = { version = 3, zone = 4, mobKills = 10, fighting = "boss", enemyHP = 50,
            buildings = { peon = 3 }, lastSeen = 0,
            items = {}, equipped = { armor = { uid = 4, slot = "armor" }, chest = { uid = 5, slot = "chest" } },
            mythic = { key = 51, best = 48, runs = 19, timed = 17 } }
        fire("ADDON_LOADED", "FlyAndForge")
        db = F.db
        eq(db.zone, 4, "v3 : la zone n'est pas écrasée par la migration")
        eq(db.counters.cycleMaxZone, 4, "V7.1 : cycleMaxZone = zone actuelle (4), pas maxZone")
        eq(db.mythic.key, 15, "V7 : clé +51 ramenée à +15") eq(db.mythic.best, 15, "V7 : record ramené à +15")
        eq(db.mythic.runs, 19, "V7 : courses gardées") eq(db.mythic.timed, 17, "V7 : dans les temps gardées")
        eq(db.equipped.chest.uid, 5, "torse existant gardé") eq(db.equipped.armor, nil, "armor retiré")
        eq(#db.items, 1, "ancienne armure au sac") eq(db.items[1].uid, 4, "uid") eq(db.items[1].slot, "chest", "slot converti")
        local events = {}
        for _, name in ipairs({ "READY", "BOSS_CHALLENGE", "BOSS_FAILED", "MOBS_KILLED", "ZONE_CHANGED", "BOSS_KILLED",
            "CLICK_CRIT", "RESOURCE_EMPTY", "RESOURCE_CHANGED", "RESOURCE_EXHAUSTED",
            "MYTHIC_START", "MYTHIC_END", "COLLECTION_UNLOCKED", "ACTIVE_CHANGED", "ASCENDED", "RELIC_LEARNED",
            "PARAGON_LEARNED", "BOSS_SPOT_SHOW", "BOSS_SPOT_HIDE", "BUILDINGS_MAXED", "BUILDING_BOUGHT" }) do
            F:RegisterCallback(name, function(...) events[#events + 1] = { name = name, args = { ... } } end)
        end
        fire("PLAYER_LOGIN")
        eq(db.fighting, "mob", "login : plus de boss") eq(db.mobKills, 10, "100/100") eq(db.enemyHP, nil, "PV pleins")
        local function last(name)                              -- dernier évènement de ce nom (RESOURCE_CHANGED s'intercale)
            for i = #events, 1, -1 do if events[i].name == name then return events[i] end end
        end
        assert(last("READY"), "READY")
        local e = F:GetEnemy()
        eq(e.kind, "mob", "GetEnemy") eq(e.zoneName, "Zone Deux", "zoneName") eq(e.zoneSize, 10, "zoneSize")
        eq(e.mobKills, 10, "mobKills") eq(e.bossEnds, nil, "pas de chrono") eq(e.canChallenge, true, "canChallenge")

        eq(F:ChallengeBoss(), true, "défi")
        eq(db.fighting, "boss", "combat de boss") assert(last("BOSS_CHALLENGE"), "BOSS_CHALLENGE")
        eq(last("BOSS_CHALLENGE").args[2], 1030, "bossEnds = GetTime() + 30")
        eq(F:GetEnemy().bossEnds, 1030, "GetEnemy().bossEnds") eq(F:GetEnemy().canChallenge, false, "plus de défi")
        eq(F:ChallengeBoss(), false, "pas deux défis")

        clock = 1031                                            -- chrono dépassé
        assert(tickFn, "ticker non démarré")
        tickFn()
        eq(db.fighting, "mob", "échec : retour aux mobs") eq(db.mobKills, 10, "bloqué à 10")
        local failed
        for _, ev in ipairs(events) do if ev.name == "BOSS_FAILED" then failed = ev end end
        assert(failed, "BOSS_FAILED non émis") eq(failed.args[1].kind, "boss", "BOSS_FAILED(enemy du boss)")

        -- V3.1 : 20 s minimum entre un échec et un relancement auto, même fenêtre ouverte
        local shown = true
        ns.UI = { IsShown = function() return shown end }
        clock = 1040
        tickFn()
        eq(db.fighting, "mob", "9 s après l'échec : pas de relance")
        clock = 1052
        tickFn()
        eq(db.fighting, "boss", "21 s après l'échec, fenêtre ouverte : relance auto")
        eq(F:GetEnemy().bossEnds, 1082, "nouveau chrono")

        -- clics : MOBS_KILLED groupé, boss auto au 100e mob, boss tué -> ZONE_CHANGED
        F:HardReset()
        db = F.db
        eq(db.zone, 1, "HardReset : zone 1")
        events = {}
        db.enemyHP = 1
        F:Click()
        eq(events[1] and events[1].name, "MOBS_KILLED", "MOBS_KILLED") eq(events[1].args[1], 1, "1 mob")
        approx(events[1].args[2], 5, "or des mobs du clic")
        db.mobKills, db.enemyHP = 9, 1
        events = {}
        F:Click()
        eq(db.fighting, "boss", "boss auto au 100e mob (autoBoss)")
        local order = {}
        for _, ev in ipairs(events) do
            if ev.name == "MOBS_KILLED" or ev.name == "BOSS_CHALLENGE" then order[#order + 1] = ev.name end
        end
        eq(table.concat(order, ","), "MOBS_KILLED,BOSS_CHALLENGE", "MOBS_KILLED puis BOSS_CHALLENGE")
        db.enemyHP = 1
        events = {}
        local killSpot = F:SpawnBossSpot(false)                -- V6 : seuls les points faibles blessent le boss
        F:HitBossSpot(killSpot.id)
        local names, bossEvs = {}, {}
        for _, ev in ipairs(events) do
            if ev.name == "BOSS_KILLED" or ev.name == "ZONE_CHANGED" then   -- (V5 : COLLECTION_UNLOCKED peut s'intercaler)
                names[#names + 1] = ev.name
                bossEvs[#bossEvs + 1] = ev
            end
        end
        eq(table.concat(names, ","), "BOSS_KILLED,ZONE_CHANGED", "callbacks du boss tué")
        eq(bossEvs[2].args[1], 2, "ZONE_CHANGED zone") eq(bossEvs[2].args[2], "Zone Deux", "ZONE_CHANGED nom")
        eq(bossEvs[1].args[1].id, "a", "BOSS_KILLED def") approx(bossEvs[1].args[2], 5120, "reward") eq(bossEvs[1].args[3], 0, "tier")
        local petUnlocked = false
        for _, ev in ipairs(events) do
            if ev.name == "COLLECTION_UNLOCKED" and ev.args[2].id == "pet_boss" then petUnlocked = true end
        end
        eq(petUnlocked, true, "V5 : boss A tué -> mascotte (source boss, chance 1)")

        db.settings.autoBoss = false
        db.mobKills, db.enemyHP = 9, 1
        F:Click()
        eq(db.fighting, "mob", "sans autoBoss : pas de boss auto") eq(F:GetEnemy().canChallenge, true, "bouton Défier")

        -- V3.1 (a) : fenêtre fermée et production trop faible -> farm à 100/100
        db.settings.autoBoss = true
        shown = false
        db.mobKills, db.enemyHP = 9, 1
        F:Click()
        eq(db.mobKills, 10, "100e mob") eq(db.fighting, "mob", "fenêtre fermée, prod faible : pas de boss")
        clock = 1060
        tickFn()
        eq(db.fighting, "mob", "vérification périodique : toujours pas")
        shown = true
        clock = 1061                                            -- 1 s plus tard : c'est l'ouverture qui déclenche
        events = {}
        tickFn()
        eq(db.fighting, "boss", "ouverture de la fenêtre : le boss démarre")
        local challenged = false
        for _, ev in ipairs(events) do if ev.name == "BOSS_CHALLENGE" then challenged = true end end
        eq(challenged, true, "BOSS_CHALLENGE")

        -- V3.1 (b) : fenêtre fermée mais la production tue le boss à coup sûr -> boss auto
        ns.Econ.FailBoss(db)
        shown = false
        db.buildings.peon = 1e9
        db.mobKills, db.enemyHP = 9, 1
        events = {}
        F:Click()
        eq(db.fighting, "mob", "V6 : prod suffisante, fenêtre fermée : boss tué instantanément") eq(db.zone, 3, "zone suivante")
        local instantKill, instantFight = false, false
        for _, ev in ipairs(events) do
            if ev.name == "BOSS_KILLED" then instantKill = true end
            if ev.name == "BOSS_CHALLENGE" then instantFight = true end
        end
        eq(instantKill, true, "BOSS_KILLED") eq(instantFight, false, "pas de combat en idle")

        -- V4 : ressource de clic, critique, chrono + bossTimerAdd
        ns.Econ.FailBoss(db)
        db.buildings = {}
        local res = F:GetResource()
        eq(res.max, 100, "ressource max") eq(res.cost, 5, "coût") eq(res.regen, 8, "régén")
        eq(res.name, "Mana", "nom par défaut (classe inconnue)") eq(res.color.r, 0.20, "couleur")

        db.upgrades = { u_critall = true }
        F:InvalidateEffects()
        events = {}
        local v = F:Click()
        local crit
        for _, ev in ipairs(events) do if ev.name == "CLICK_CRIT" then crit = ev end end
        assert(crit, "CLICK_CRIT non émis") eq(crit.args[2], 3, "critMult = 2 + 1") approx(crit.args[1], v, "valeur du critique")

        db.upgrades = { u_timer = true }
        F:InvalidateEffects()
        eq(F:ChallengeBoss(), true, "défi")
        eq(F:GetEnemy().bossEnds, clock + 40, "chrono 30 + 10 s")
        ns.Econ.FailBoss(db)
        db.upgrades = {}
        F:InvalidateEffects()

        local n = 0
        while F:Click() do
            n = n + 1
            assert(n < 100, "la ressource ne s'épuise pas")
        end
        res = F:GetResource()
        assert(n >= 1 and res.cur < res.cost, "ressource vide après " .. n .. " clics")
        -- V4.2 : le clic payant qui vide la ressource déclenche l'épuisement (3 s), une seule fois
        local exh = {}
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_EXHAUSTED" then exh[#exh + 1] = ev end end
        eq(#exh, 1, "RESOURCE_EXHAUSTED émis une fois") eq(exh[1].args[1], 3, "durée 3 s")
        eq(res.exhausted, true, "épuisé") eq(res.exhaustedUntil, clock + 3, "exhaustedUntil = GetTime() + 3")
        local free = F:DoClick(1)                               -- clic gratuit (point faible, autoclic)
        assert(free and free > 0, "clic gratuit possible pendant l'épuisement")
        local exh2 = 0
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_EXHAUSTED" then exh2 = exh2 + 1 end end
        eq(exh2, 1, "le clic gratuit ne relance pas l'épuisement")
        clock = clock + 0.6                                    -- délai du RESOURCE_EMPTY passé
        events = {}
        local why
        v, why = F:Click()
        eq(v, nil, "clic refusé") eq(why, "noresource", "raison")
        F:Click()
        local empties = 0
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_EMPTY" then empties = empties + 1 end end
        eq(empties, 1, "RESOURCE_EMPTY limité (1 pour 2 refus rapprochés)")
        local before = res.cur
        clock = clock + 1                                      -- 1062,6 : épuisé jusqu'à 1064
        tickFn()
        approx(F:GetResource().cur, before, "épuisé : aucune régén")
        eq(F:GetResource().exhausted, true, "toujours épuisé")
        local changed
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_CHANGED" then changed = ev end end
        eq(changed, nil, "pas de RESOURCE_CHANGED pendant l'épuisement")
        clock = 1065                                           -- dt = 2,4 s dont 1 s après la fin (1064)
        tickFn()
        approx(F:GetResource().cur, before + 8 * 1, "régén seulement après la fin de l'épuisement")
        eq(F:GetResource().exhausted, false, "fin de l'épuisement") eq(F:GetResource().exhaustedUntil, nil, "exhaustedUntil nil")
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_CHANGED" then changed = ev end end
        assert(changed, "RESOURCE_CHANGED reprend à la fin")
        approx(changed.args[1], before + 8, "cur") eq(changed.args[2], 100, "max")
        F:HardReset()
        eq(F:GetResource().cur, 100, "pleine après HardReset")

        -- V5 : mythique, collections, Ascension, reliques, achat auto, parangon (via le vrai Core)
        db = F.db
        db.counters.maxZone = 3                                -- débloque les mythiques (unlockZone 3)
        local my = F:GetMythic()
        eq(my.unlocked, true, "mythiques débloqués") eq(my.key, 2, "clé +2")
        eq(#my.affixes, 1, "1 affixe à +2") eq(my.affixes[1].id, "draining", "semaine 8 (time() factice) : Épuisant")
        events = {}
        eq(F:StartMythic(), true, "lancement")
        eq(events[#events].name, "MYTHIC_START", "MYTHIC_START")
        e = F:GetEnemy()
        eq(e.mythic.key, 2, "GetEnemy().mythic.key") eq(e.mythic.mobsTotal, 4, "mobsTotal") eq(e.mythic.ends, clock + 100, "ends")
        eq(e.zoneName, "Les Mortemines", "zoneName") eq(e.canChallenge, false, "pas de défi") eq(F:ChallengeBoss(), false, "pas de boss normal")
        eq(F:Prestige(), 0, "pas de prestige pendant la course")
        eq(F:GetResource().cost, 10, "Épuisant : coût du clic x2")
        local ok2, why2 = F:StartMythic()
        eq(ok2, false, "pas deux courses") eq(type(why2), "string", "raison")
        db.buildings.peon = 1e9                                -- clics énormes
        F:Click() F:Click()
        eq(db.mythic.run.fighting, "boss", "3 + 1 mobs, puis le boss")
        local refused, refusedWhy = F:Click()
        eq(refused, nil, "V6 : clic refusé au boss mythique") eq(refusedWhy, "boss", "raison")
        events = {}
        local mSpot = F:SpawnBossSpot(false)
        assert(F:HitBossSpot(mSpot.id), "point faible du boss mythique")
        local ended
        for _, ev in ipairs(events) do if ev.name == "MYTHIC_END" then ended = ev end end
        assert(ended, "MYTHIC_END non émis")
        eq(ended.args[1], true, "dans les temps") eq(ended.args[3], 3, "+3") assert(ended.args[4].gold > 0, "or")
        eq(db.mythic.key, 5, "clé 5") eq(db.mythic.run, nil, "course finie") eq(db.zone, 1, "progression restaurée")
        F:StartMythic()
        events = {}
        eq(F:AbandonMythic(), true, "abandon")
        eq(db.mythic.key, 4, "clé - 1") eq(events[1].name, "MYTHIC_END", "MYTHIC_END à l'abandon") eq(events[1].args[1], false, "pas timed")
        F:StartMythic()
        fire("PLAYER_LOGIN")
        eq(db.mythic.run, nil, "relog : course abandonnée") eq(db.mythic.key, 3, "clé - 1")
        -- V5.1 : course d'essai (/ff test mythique -> F:DebugSpawn("mythic", "test") -> F:StartMythic(true, true))
        local runsBefore, mythicGoldBefore = db.mythic.runs, db.stats.mythicGold
        eq(F:StartMythic(true, true), true, "course d'essai")
        eq(db.mythic.run.test, true, "run.test")
        events = {}
        F:Click() F:Click()
        local tSpot = F:SpawnBossSpot(false)
        F:HitBossSpot(tSpot.id)
        local trial
        for _, ev in ipairs(events) do if ev.name == "MYTHIC_END" then trial = ev end end
        assert(trial, "MYTHIC_END de l'essai")
        eq(trial.args[3], 0, "keyDelta 0") eq(trial.args[4].test, true, "rewards.test") eq(trial.args[4].label, "Course d'essai", "libellé")
        eq(db.mythic.key, 3, "clé inchangée") eq(db.mythic.runs, runsBefore, "runs inchangé")
        eq(db.stats.mythicGold, mythicGoldBefore, "pas d'or de fin") eq(db.mythic.run, nil, "course finie")
        db.buildings = {}

        -- collections, objet actif, titre
        eq(F:SetActive("title", "t_asc"), false, "titre non possédé")
        db.collection.titles.t_asc = true
        events = {}
        eq(F:SetActive("title", "t_asc"), true, "titre actif") eq(events[1].name, "ACTIVE_CHANGED", "ACTIVE_CHANGED")
        eq(F:GetTitleText(), "|cffa335eeToi l'Ascendant|r", "GetTitleText coloré (UnitName absent : « Toi »)")
        eq(F:SetActive("title", nil), true, "retirer") eq(F:GetTitleText(), nil, "plus de titre")
        eq(F:SetActive("bogus", "x"), false, "kind inconnu")
        db.prestiges = 2
        events = {}
        F:CheckCollections({ event = "check" })
        local unlocked
        for _, ev in ipairs(events) do if ev.name == "COLLECTION_UNLOCKED" and ev.args[2].id == "t_prest" then unlocked = ev end end
        assert(unlocked, "COLLECTION_UNLOCKED (t_prest)") eq(unlocked.args[1], "titles", "kind")

        -- Ascension, relique d'achat auto
        db.shards = 100
        events = {}
        eq(F:Ascend(), 3, "Ascension : 3 reliques")
        local asc
        for _, ev in ipairs(events) do if ev.name == "ASCENDED" then asc = ev end end
        assert(asc, "ASCENDED") eq(asc.args[1], 3, "gagnées") eq(asc.args[2], 3, "total")
        eq(F:LearnRelic("rel_auto"), true, "relique achat auto")
        db.gold, db.buildings = 1000, {}
        clock = clock + 3
        tickFn()
        eq(db.buildings.mine, 1, "achat auto : la mine (meilleur rapport)")

        -- parangon
        maxTalents(db)
        db.shards, db.shardsSpent = 100, 26
        events = {}
        eq(F:LearnParagon("par_gps"), true, "parangon")
        local par
        for _, ev in ipairs(events) do if ev.name == "PARAGON_LEARNED" then par = ev end end
        assert(par, "PARAGON_LEARNED") eq(par.args[2], 1, "rang 1")
        approx(F:GetEffects().gpsMult, 1.02, "effet du parangon")

        -- V6 : boss aux points faibles (clic refusé, apparitions, doré, kill, ressource), titres colorés
        db = F.db
        ns.Econ.FailBoss(db)                                   -- 100/100, aux mobs
        shown = true
        eq(F:ChallengeBoss(), true, "boss")
        local curBefore = F:GetResource().cur
        local cv, cwhy = F:Click()
        eq(cv, nil, "F:Click refusé pendant le boss") eq(cwhy, "boss", "raison") eq(F:GetResource().cur, curBefore, "sans coût")
        events = {}
        clock = clock + 1
        tickFn()
        local spots = F:GetBossSpots()
        assert(#spots >= 1, "des points apparaissent au tick")
        for _, sp in ipairs(spots) do
            assert(sp.x >= 0.12 and sp.x <= 0.88 and sp.y >= 0.12 and sp.y <= 0.88, "position dans [0,12 ; 0,88]")
            assert(sp.expires > clock, "expires futur")
        end
        local shows = 0
        for _, ev in ipairs(events) do if ev.name == "BOSS_SPOT_SHOW" then shows = shows + 1 end end
        eq(shows, #spots, "BOSS_SPOT_SHOW par point")
        clock = clock + 10
        tickFn()
        eq(#F:GetBossSpots(), 3, "maxActive = 3 (défaut)")
        local old = F:GetBossSpots()[1]
        clock = old.expires + 0.01
        events = {}
        eq(F:HitBossSpot(old.id), nil, "point expiré : nil")
        eq(events[1] and events[1].name, "BOSS_SPOT_HIDE", "BOSS_SPOT_HIDE") eq(events[1].args[2], false, "raté")
        local plain, golden = F:SpawnBossSpot(false), F:SpawnBossSpot(true)
        local d1 = F:HitBossSpot(plain.id)
        local d2 = F:HitBossSpot(golden.id)
        assert(d1 and d1 > 0, "dégâts d'un point") approx(d2, d1 * 3, "point doré : x3")
        local hpBefore = db.enemyHP
        assert(hpBefore, "le boss a perdu des PV")
        db.enemyHP = 1
        events = {}
        local kill = F:SpawnBossSpot(false)
        F:HitBossSpot(kill.id)
        local killedEv, hideHit
        for _, ev in ipairs(events) do
            if ev.name == "BOSS_KILLED" then killedEv = ev end
            if ev.name == "BOSS_SPOT_HIDE" and ev.args[1].id == kill.id then hideHit = ev.args[2] end
        end
        assert(killedEv, "BOSS_KILLED par un point faible") eq(hideHit, true, "BOSS_SPOT_HIDE touché")
        eq(db.fighting, "mob", "boss mort") eq(#F:GetBossSpots(), 0, "points nettoyés")

        db.mobKills = 10
        eq(F:ChallengeBoss(), true, "nouveau boss")
        events = {}
        local why, n = nil, 0
        repeat
            local sp = F:SpawnBossSpot(false)
            local v
            v, why = F:HitBossSpot(sp.id)
            n = n + 1
        until why or n > 60
        eq(why, "noresource", "ressource vide : noresource")
        local exh = false
        for _, ev in ipairs(events) do if ev.name == "RESOURCE_EXHAUSTED" then exh = true end end
        eq(exh, true, "les points faibles déclenchent l'épuisement")
        ns.Econ.FailBoss(db)
        clock = clock + 1
        tickFn()
        eq(#F:GetBossSpots(), 0, "plus de boss : points nettoyés")

        -- titres colorés
        db.collection.titles.t_asc, db.collection.titles.t_prest = true, true
        F:SetActive("title", "t_asc")
        eq(F:GetTitleText(), "|cffa335eeToi l'Ascendant|r", "rarity 4 : violet")
        local info = F:GetTitleInfo()
        eq(info.id, "t_asc", "id") eq(info.text, "Toi l'Ascendant", "texte brut") eq(info.rarity, 4, "rarity")
        eq(info.style, "glow", "style") approx(info.color[1], 163 / 255, "couleur")
        F:SetActive("title", "t_prest")
        eq(F:GetTitleText(), "|cffff0000Prestigieux Toi|r", "color explicite")
        F:SetActive("title", nil)
        eq(F:GetTitleInfo(), nil, "sans titre")

        -- V6 : combat de boss d'essai (/ff test boss -> F:DebugSpawn("boss") -> F:StartBossTrial())
        fire("PLAYER_LOGIN")                                   -- ressource pleine
        db.zone, db.mobKills, db.fighting, db.enemyHP = 2, 3, "mob", 7
        local kills0, total0, gold0 = db.bossKills, db.counters.bossKillsTotal, db.gold
        events = {}
        eq(F:StartBossTrial(), true, "essai lancé avant 100/100")
        local chal
        for _, ev in ipairs(events) do if ev.name == "BOSS_CHALLENGE" then chal = ev end end
        assert(chal, "BOSS_CHALLENGE") eq(chal.args[3], true, "3e argument : essai")
        eq(F:GetEnemy().kind, "boss", "boss") eq(F:GetEnemy().trial, true, "GetEnemy().trial")
        local tv, twhy = F:Click()
        eq(tv, nil, "clic refusé") eq(twhy, "boss", "raison")
        eq((F:StartBossTrial()), false, "pas deux essais")
        local ts = F:SpawnBossSpot(false)
        assert(F:HitBossSpot(ts.id) > 0, "point faible") assert(db.enemyHP and db.enemyHP > 1, "PV entamés")
        eq(db.gold, gold0, "essai : pas d'or de clic")
        db.enemyHP = 1
        events = {}
        ts = F:SpawnBossSpot(false)
        F:HitBossSpot(ts.id)
        local tk, tz
        for _, ev in ipairs(events) do
            if ev.name == "BOSS_KILLED" then tk = ev end
            if ev.name == "ZONE_CHANGED" then tz = ev end
        end
        assert(tk, "BOSS_KILLED") eq(tk.args[2], 0, "pas d'or de boss") eq(tk.args[4], true, "4e argument : essai")
        eq(tz, nil, "pas de ZONE_CHANGED")
        eq(db.zone, 2, "zone restaurée") eq(db.mobKills, 3, "mobKills restauré") eq(db.fighting, "mob", "fighting")
        eq(db.enemyHP, 7, "enemyHP restauré") eq(db.bossKills, kills0, "bossKills inchangé")
        eq(db.counters.bossKillsTotal, total0, "bossKillsTotal inchangé") eq(db.trialBoss, nil, "essai terminé")
        eq(db.gold, gold0, "aucun or")
        F:StartBossTrial()
        clock = F:GetEnemy().bossEnds + 1
        events = {}
        tickFn()
        local tf
        for _, ev in ipairs(events) do if ev.name == "BOSS_FAILED" then tf = ev end end
        assert(tf, "BOSS_FAILED") eq(tf.args[2], true, "2e argument : essai")
        eq(db.mobKills, 3, "échec : pas de 100/100 forcé") eq(db.fighting, "mob", "fighting") eq(db.enemyHP, 7, "enemyHP")
        F:StartBossTrial()
        fire("PLAYER_LOGIN")
        eq(db.trialBoss, nil, "relog : essai annulé") eq(db.mobKills, 3, "progression restaurée") eq(db.fighting, "mob", "mobs")
        F:StartBossTrial()
        eq(F:AbandonBossTrial(), true, "abandon") eq(db.enemyHP, 7, "restauré")
        db.mobKills = 10
        F:ChallengeBoss()
        local rok, rwhy = F:StartBossTrial()
        eq(rok, false, "refusé pendant un vrai boss") eq(type(rwhy), "string", "raison")
        ns.Econ.FailBoss(db)

        -- V6.1 : F:Abandon (/ff abandon) : clé mythique, sinon boss d'essai
        eq(F:Abandon(), false, "rien à abandonner")
        F:StartBossTrial()
        eq(F:Abandon(), "trial", "abandon du boss d'essai") eq(db.trialBoss, nil, "essai fini")
        F:StartMythic(true)
        eq(F:Abandon(), "mythic", "abandon de la clé") eq(db.mythic.run, nil, "course finie")

        -- V6.1 : boss d'une clé atteint fenêtre fermée -> abandon automatique au bout de 10 s
        fire("PLAYER_LOGIN")                                   -- ressource pleine
        db.buildings.peon = 1e9
        local keyBefore = db.mythic.key
        eq(F:StartMythic(true), true, "clé")
        F:Click() F:Click()
        eq(db.mythic.run.fighting, "boss", "boss de la clé atteint")
        assert(db.mythic.run.bossT, "run.bossT noté (journal : mobsDur)")
        shown = false
        events = {}
        clock = clock + 1
        tickFn()
        assert(db.mythic.run, "encore en course après 1 s")
        clock = clock + 10
        tickFn()
        eq(db.mythic.run, nil, "abandon automatique après 10 s fenêtre fermée")
        eq(db.mythic.key, math.max(2, keyBefore - 1), "règle d'abandon : clé - 1")
        local autoEnd
        for _, ev in ipairs(events) do if ev.name == "MYTHIC_END" then autoEnd = ev end end
        assert(autoEnd, "MYTHIC_END") eq(autoEnd.args[4].abandoned, true, "abandoned")
        db.buildings = {}
        shown = true

        -- V7.6 : garnison seule (fenêtre fermée) : une seule récompense, même si le joueur arrive juste après
        do
            local spots = FAKE.BOSS_SPOTS
            FAKE.BOSS_SPOTS = { minHits = 34 }                  -- plancher réel : ne doit plus bloquer la garnison
            shown = false
            local function setup()
                F:HardReset()
                db = F.db
                db.buildings.peon = 1000
                db.mobKills, db.fighting, db.enemyHP, events = 10, "mob", nil, {}
                F:InvalidateEffects()
            end
            local function count(name)
                local n = 0
                for _, ev in ipairs(events) do if ev.name == name then n = n + 1 end end
                return n
            end
            setup()
            clock = clock + 100                                 -- clock avance : pas de délai d'échec en cours
            local before, reward = db.gold, Econ.BossGold(1)
            tickFn()
            eq(db.zone, 2, "garnison : zone 1 battue") eq(count("BOSS_KILLED"), 1, "un seul BOSS_KILLED")
            eq(count("ZONE_CHANGED"), 1, "un seul ZONE_CHANGED") eq(count("BOSS_CHALLENGE"), 0, "pas de combat joué")
            for _, ev in ipairs(events) do
                if ev.name == "BOSS_KILLED" then eq(ev.args[5], true, "auto") approx(ev.args[2], reward, "or normal du boss") end
            end
            assert(db.gold >= before + reward, "or reçu")
            eq(db.counters.bossKillsTotal, 1, "1 boss compté") eq(db.counters.maxZone, 2, "record de zone + 1")
            local gold1 = db.gold
            eq(F:ChallengeBoss(), false, "bouton Défier juste après : refusé") eq(db.zone, 2, "zone inchangée")
            eq(F:HitBossSpot(1), nil, "clic sur un point faible juste après : refusé") eq(db.gold, gold1, "aucun or en plus")
            shown = true                                        -- la fenêtre s'ouvre au tick suivant
            db.buildings = {}
            F:InvalidateEffects()
            clock = clock + 0.2
            tickFn()
            eq(count("BOSS_KILLED"), 1, "fenêtre ouverte juste après : pas de 2e récompense") eq(db.fighting, "mob", "farm")

            setup()                                             -- combat lancé par le joueur, puis fenêtre fermée
            eq(F:ChallengeBoss(), true, "combat joué lancé")
            assert(db.bossMaxHP > Econ.BossHP(1), "le combat joué garde le plancher")
            shown = false
            clock = clock + 6
            tickFn()
            eq(db.fighting, "boss", "la garnison n'intervient pas dans un combat en cours") eq(count("BOSS_KILLED"), 0, "rien donné")
            clock = clock + 60
            tickFn()                                            -- chrono dépassé : échec, puis 20 s d'attente
            eq(count("BOSS_FAILED"), 1, "échec") eq(db.zone, 1, "pas de kill juste après l'échec")
            clock = clock + 25
            tickFn()
            eq(count("BOSS_KILLED"), 1, "20 s après : battu par la garnison, une fois") eq(db.zone, 2, "zone 2")

            setup()                                             -- fenêtre ouverte : toujours un combat joué
            shown = true
            clock = clock + 6
            tickFn()
            eq(db.fighting, "boss", "fenêtre ouverte : combat joué, pas la garnison") eq(count("BOSS_KILLED"), 0, "rien donné")
            FAKE.BOSS_SPOTS = spots
            F:HardReset()
            db = F.db
        end

        -- V6.1 : journal (Telemetry.lua) : entrées attendues, snapshot, tampon circulaire, survit au HardReset
        local T = ns.Telemetry
        fire("PLAYER_LOGOUT")
        local logT = _G.FlyAndForgeLog
        assert(type(logT) == "table" and logT.version == 1 and logT.enabled == true, "FlyAndForgeLog créé")
        assert(logT.sessions >= 1, "sessions comptées")
        local byEv, bossRes, mythRes = {}, {}, {}
        for _, en in ipairs(logT.entries) do
            assert(type(en.t) == "number" and type(en.s) == "number" and type(en.ev) == "string", "champs t, s, ev")
            byEv[en.ev] = (byEv[en.ev] or 0) + 1
            if en.ev == "boss" then bossRes[en.result .. (en.trial and "-essai" or "")] = en end
            if en.ev == "mythic" then mythRes[en.result] = en end
        end
        for _, ev in ipairs({ "login", "logout", "zone", "boss", "mythic", "ascend", "buy", "exhaust", "reset" }) do
            assert(byEv[ev], "entrée « " .. ev .. " » absente du journal")
        end
        assert(bossRes.kill and bossRes.fail and bossRes.auto, "boss : kill, fail et auto")
        eq(bossRes.auto.by, "garrison", "V7.6 : by = garrison") assert(bossRes.auto.hpMax > 0, "V7.6 : PV normaux notés")
        eq(bossRes.kill.by, "player", "V7.6 : by = player")
        assert(bossRes["kill-essai"] and bossRes["fail-essai"], "boss d'essai : trial = true")
        assert(bossRes.kill.shown >= 1 and bossRes.kill.hit >= 1, "points apparus et touchés comptés")
        assert(bossRes.kill.hpMax and bossRes.kill.hpMax > 0, "hpMax")
        assert(mythRes.timed and mythRes.abandon, "mythique : timed et abandon")
        assert(type(mythRes.timed.affixes) == "string", "affixes « id,id »")
        local buyEntry
        for _, en in ipairs(logT.entries) do if en.ev == "buy" and en.kind == "building" then buyEntry = en end end
        assert(buyEntry and buyEntry.n >= 1 and buyEntry.cost > 0, "achat regroupé (n, coût)")
        T:Snapshot()
        local snap = logT.entries[#logT.entries]
        eq(snap.ev, "snap", "snapshot") eq(snap.zone, db.zone, "snap.zone") eq(snap.mob, db.mobKills, "snap.mob")
        assert(type(snap.gps) == "number" and type(snap.click) == "number" and snap.resMax, "snap : gps, click, resMax")
        eq(type(snap.bonus), "string", "snap.bonus") eq(snap.shown, true, "snap.shown")
        eq(snap.cycleMax, db.counters.cycleMaxZone, "V7.1 : snap.cycleMax")
        eq(snap.ver, "?", "V7.5 : snap.ver (Data.VERSION absent)") eq(snap.addon, "?", "V7.5 : snap.addon (pas d'API)")
        assert(bossRes.kill.ver and bossRes.kill.addon, "V7.5 : boss.ver / boss.addon")
        local loginEntry
        for _, en in ipairs(logT.entries) do if en.ev == "login" then loginEntry = en end end
        eq(loginEntry and loginEntry.ver, "?", "V7.5 : login.ver")
        FAKE.VERSION = "7.5"
        T:Snapshot()
        eq(logT.entries[#logT.entries].ver, "7.5", "V7.5 : ver = Data.VERSION")
        FAKE.VERSION = nil
        assert(mythRes.timed.cycleMax ~= nil, "V7.1 : mythic.cycleMax")
        local before = T:Count()
        F:HardReset()
        eq(T:Count(), before + 1, "le journal survit au HardReset (+ entrée reset)")
        eq(logT.entries[#logT.entries].ev, "reset", "entrée reset")
        T:Clear()
        for i = 1, 6100 do T:Log("test", { i = i }) end
        eq(T:Count(), 6000, "tampon circulaire : 6000 entrées max") eq(logT.entries[1].i, 101, "les plus anciennes supprimées")
        T:SetEnabled(false)
        T:Log("test", { i = 0 })
        eq(T:Count(), 6000, "désactivé : rien n'est ajouté") eq(T:IsEnabled(), false, "IsEnabled")
        T:SetEnabled(true)
        T:Clear()
        eq(T:Count(), 0, "Clear")

        -- V7 : F:GetNG, aperçu du prestige, niveau NG dans le journal
        FAKE.NG = { hpMult = 6, goldExp = 0.5, mythicHpMult = 3 }
        db = F.db
        db.prestiges, db.ngBaseAtAscension = 2, 0
        local ngi = F:GetNG()
        eq(ngi.level, 2, "NG+2") eq(ngi.label, "NG+2", "label") approx(ngi.hpMult, 36, "PV x36")
        approx(ngi.mythicMult, 9, "mythiques x9") approx(ngi.goldMult, 6, "or x6") eq(ngi.pulse, false, "pas de pulse")
        approx(ngi.color.b, 221 / 255, "bleu") eq(ngi.next.level, 3, "prochain cycle NG+3") approx(ngi.next.hpMult, 216, "x216")
        local pin = F:GetPrestigeInfo()
        eq(pin.ng, 2, "aperçu : ng") eq(pin.nextNG, 3, "aperçu : NG+3") approx(pin.nextHpMult, 216, "aperçu : PV x216")
        approx(F:GetEnemy().maxHP, ns.Econ.MobHP(F:GetEnemy().level) * 36, "GetEnemy en NG+2")
        T:Snapshot()
        eq(logT.entries[#logT.entries].ng, 2, "snap.ng")
        fire("PLAYER_LOGIN")
        local lastLogin
        for _, en in ipairs(logT.entries) do if en.ev == "login" then lastLogin = en end end
        eq(lastLogin and lastLogin.ng, 2, "login.ng")
        db.totalGold = 4e6
        assert(F:Prestige() > 0, "prestige")
        local pe = logT.entries[#logT.entries]
        for _, en in ipairs(logT.entries) do if en.ev == "prestige" then pe = en end end
        eq(pe.ev, "prestige", "entrée prestige") eq(pe.ng, 2, "prestige.ng = cycle fini") eq(pe.ngNext, 3, "prestige.ngNext")
        eq(F:GetNG().level, 3, "NG+3 après le prestige")
        db.prestiges = 7
        eq(F:GetNG().pulse, true, "NG+5 et plus : pulse") approx(F:GetNG().color.r, 1, "rouge")
        FAKE.NG = nil
        approx(F:GetNG().hpMult, 1, "sans Data.NG : aucun effet")

        -- V7 : plafond des bâtiments et BUILDINGS_MAXED (une fois, puis après prestige ou hausse du plafond)
        FAKE.BUILDING_CAP = 3
        db.prestiges, db.buildings, db.gold, db.upgrades = 0, {}, 1e12, {}
        F:InvalidateEffects()
        local function count(name)
            local n = 0
            for _, ev in ipairs(events) do if ev.name == name then n = n + 1 end end
            return n
        end
        events = {}
        eq(F:Buy("peon", 10), true, "achat plafonné") eq(db.buildings.peon, 3, "3/3")
        local bb
        for _, ev in ipairs(events) do if ev.name == "BUILDING_BOUGHT" then bb = ev end end
        eq(bb.args[3], 3, "BUILDING_BOUGHT : n réel = 3")
        eq(count("BUILDINGS_MAXED"), 0, "pas encore tout au max")
        eq(F:Buy("mine", 5), true, "mine")
        eq(count("BUILDINGS_MAXED"), 1, "BUILDINGS_MAXED émis")
        eq(F:Buy("mine", 1), false, "au plafond") eq(count("BUILDINGS_MAXED"), 1, "pas deux fois")
        db.totalGold = 4e6
        assert(F:Prestige() > 0, "prestige")
        db.gold = 1e12
        events = {}
        F:Buy("peon", 3) F:Buy("mine", 3)
        eq(count("BUILDINGS_MAXED"), 1, "de nouveau après un prestige")
        FAKE.BUILDING_CAP = 4
        events = {}
        F:Buy("peon", 1) F:Buy("mine", 1)
        eq(count("BUILDINGS_MAXED"), 1, "de nouveau après une hausse du plafond")
        -- §4 ter : étape suivante via une amélioration de boutique (effet cap), puis plafond qui redescend
        db.gold = 1e12
        events = {}
        eq(F:BuyUpgrade("u_cap"), true, "amélioration +5 (plafond 9)")
        eq(count("BUILDINGS_MAXED"), 0, "plafond relevé : plus au max")
        F:Buy("peon", 10) F:Buy("mine", 10)
        eq(db.buildings.peon, 9, "9/9") eq(count("BUILDINGS_MAXED"), 1, "BUILDINGS_MAXED à la nouvelle étape")
        db.upgrades = {}
        F:InvalidateEffects()                                 -- amélioration perdue : plafond 4 < 9 possédés
        eq(count("BUILDINGS_MAXED"), 2, "plafond redescendu : de nouveau au max (achats bloqués)")
        eq(F:Buy("peon", 1), false, "achat refusé au-dessus du plafond") eq(db.buildings.peon, 9, "rien ne change")
        FAKE.BUILDING_CAP = nil

        -- V7.2 : plancher de PV figé au démarrage du boss, journal hpFloor
        fire("PLAYER_LOGIN")                                   -- ressource pleine
        FAKE.BOSS_SPOTS = { minHits = 10 }
        db.buildings = { peon = 1e9 }
        F:InvalidateEffects()
        ns.Econ.FailBoss(db)                                   -- 100/100, aux mobs
        local _, cm = F:GetMults()
        local spot1 = ns.Econ.BossSpotDamage(db, cm, F:GetEffects(), 1)
        eq(F:ChallengeBoss(), true, "boss")
        local en = F:GetEnemy()
        approx(en.maxHP, spot1 * 10, "PV max = 10 points") eq(en.hpFloor, true, "hpFloor")
        db.buildings.peon = 4e9
        F:InvalidateEffects()
        approx(F:GetEnemy().maxHP, spot1 * 10, "figés malgré la hausse de puissance")
        local fs = F:SpawnBossSpot(false)
        F:HitBossSpot(fs.id)
        eq(db.fighting, "boss", "plus de one-shot")
        db.enemyHP = 1
        fs = F:SpawnBossSpot(false)
        F:HitBossSpot(fs.id)
        eq(db.fighting, "mob", "boss tué")
        local lastBoss
        for _, en2 in ipairs(logT.entries) do if en2.ev == "boss" then lastBoss = en2 end end
        eq(lastBoss and lastBoss.hpFloor, true, "journal : boss.hpFloor") eq(lastBoss.resFull, true, "journal : boss.resFull")
        FAKE.BOSS_SPOTS = nil

        -- V7.2 : plein de ressource (et fin de l'épuisement) à l'apparition de tout boss
        local function drain()
            local guard = 0
            while F:Click() and guard < 100 do guard = guard + 1 end
            assert(F:GetResource().exhausted, "épuisé avant le boss")
        end
        db.buildings = {}
        ns.Econ.FailBoss(db)
        drain()
        events = {}
        eq(F:ChallengeBoss(), true, "boss de zone")
        local r = F:GetResource()
        eq(r.cur, r.max, "ressource pleine") eq(r.exhausted, false, "épuisement annulé")
        local iChanged, iChal
        for i, ev in ipairs(events) do
            if ev.name == "RESOURCE_CHANGED" and not iChanged then iChanged = i end
            if ev.name == "BOSS_CHALLENGE" then iChal = i end
        end
        assert(iChanged and iChal and iChanged < iChal, "RESOURCE_CHANGED avant BOSS_CHALLENGE")
        eq(events[iChanged].args[1], r.max, "RESOURCE_CHANGED(max)")
        ns.Econ.FailBoss(db)
        drain()
        F:StartBossTrial()
        eq(F:GetResource().cur, F:GetResource().max, "boss d'essai : ressource pleine")
        F:Abandon()
        F:StartMythic(true)
        drain()                                                -- clics sans tuer (aucun bâtiment)
        db.mythic.run.mobsDone = db.mythic.run.mobsTotal - 1   -- dernier mob : le prochain coup amène le boss
        db.buildings = { peon = 1e9 }
        clock = clock + 1                                      -- encore épuisé (3 s)
        tickFn()                                               -- la production tue le dernier mob
        assert(db.mythic.run.fighting == "boss", "boss de la clé atteint (tick)")
        eq(F:GetResource().cur, F:GetResource().max, "boss de la clé : ressource pleine")
        eq(F:GetResource().exhausted, false, "boss de la clé : pas épuisé")
        F:Abandon()
        db.buildings = {}

        -- V7 : améliorations « Personnage » via Core (callback, effets, journal, achat auto qui n'y touche pas)
        FAKE.PERSONAL = FAKE_PERSONAL
        db.gold = 1e6
        events = {}
        local persEv = {}
        F:RegisterCallback("PERSONAL_BOUGHT", function(...) persEv[#persEv + 1] = { ... } end)
        local cmBefore = F:GetEffects().clickMult
        eq(F:BuyPersonal("pers_power", 2), true, "F:BuyPersonal")
        eq(persEv[1][1], "pers_power", "PERSONAL_BOUGHT id") eq(persEv[1][2], 2, "niveau") eq(persEv[1][3], 2, "n")
        eq(persEv[1][4], 30, "coût 10 + 20")
        approx(F:GetEffects().clickMult, cmBefore * 1.5 ^ 2, "effets recalculés (x1,5^2)")
        eq(F:BuyPersonal("nope", 1), false, "inconnue")
        db.settings.autoBuy = true
        clock = clock + 3
        tickFn()
        eq(db.personal.pers_power, 2, "achat auto : niveaux Personnage inchangés")
        fire("PLAYER_LOGOUT")
        local persBuy
        for _, en in ipairs(logT.entries) do if en.ev == "buy" and en.kind == "personal" then persBuy = en end end
        assert(persBuy, "journal : buy kind = personal") eq(persBuy.id, "pers_power", "id") eq(persBuy.n, 2, "n")
        FAKE.PERSONAL = nil

        -- V7 : montures actives (bascule, remplacement du plus ancien, 2e emplacement), titre en bascule
        db.collection.mounts.gryph, db.collection.mounts.zone_mount = true, true
        db.active.mount = {}
        db.upgrades = {}
        F:InvalidateEffects()
        local gps0 = F:GetEffects().gpsMult
        events = {}
        eq(F:SetActive("mount", "gryph"), true, "activer") eq(F:IsActive("mount", "gryph"), true, "IsActive")
        eq(events[1] and events[1].name, "ACTIVE_CHANGED", "ACTIVE_CHANGED")
        eq(F:SetActive("mount", "zone_mount"), true, "2e monture, 1 emplacement")
        eq(table.concat(F:GetActive("mount"), ","), "zone_mount", "le plus ancien est remplacé")
        approx(F:GetEffects().gpsMult, gps0 * 1.2, "activeBonus appliqué (effets recalculés)")
        eq(F:SetActive("mount", "zone_mount"), true, "bascule") eq(#F:GetActive("mount"), 0, "retirée")
        db.upgrades = { u_slot = true }
        F:InvalidateEffects()
        F:SetActive("mount", "gryph") F:SetActive("mount", "zone_mount")
        eq(table.concat(F:GetActive("mount"), ","), "gryph,zone_mount", "2 emplacements")
        local copy = F:GetActive("mount")
        copy[1] = "x"
        eq(F:GetActive("mount")[1], "gryph", "GetActive renvoie une copie")
        eq(F:SetActive("mount", "nope"), false, "non possédée")
        eq(F:SetActive("mount", nil), true, "tout retirer") eq(#F:GetActive("mount"), 0, "vide")
        db.collection.titles.t_asc = true
        F:SetActive("title", "t_asc")
        eq(F:IsActive("title", "t_asc"), true, "titre actif") eq(F:GetActive("title")[1], "t_asc", "GetActive(title)")
        assert(F:GetTitleText():find("Ascendant"), "GetTitleText avec le nouveau format")
        eq(F:GetTitleInfo().id, "t_asc", "GetTitleInfo")
        F:SetActive("title", "t_asc")
        eq(F:GetTitleText(), nil, "titre : bascule (retiré)")
        db.upgrades = {}
        F:InvalidateEffects()

        -- V7 : craft et pêche : multiplicateur, or gagné pendant ces bonus (stats), journal
        FAKE.BONUS.craft, FAKE.BONUS.fish = 2, 1.5
        ns.Bonus = { GetMultiplier = function() return 1, { craft = true, fish = true } end }
        approx((F:GetBonusMult()), 3, "GetBonusMult : 2 x 1,5")
        eq(db.stats.craftGold ~= nil and db.stats.fishGold ~= nil, true, "stats.craftGold / fishGold par défaut")
        db.buildings = { peon = 2 }
        local craft0, fish0 = db.stats.craftGold, db.stats.fishGold
        clock = clock + 1
        tickFn()
        assert(db.stats.craftGold > craft0, "stats.craftGold augmente pendant le craft")
        approx(db.stats.fishGold - fish0, db.stats.craftGold - craft0, "stats.fishGold : même gain (bonus cumulés)")
        T:Snapshot()
        eq(logT.entries[#logT.entries].bonus, "craft,fish", "journal : snap.bonus")
        ns.Bonus = nil
        FAKE.BONUS.craft, FAKE.BONUS.fish = nil, nil
        db.buildings = {}
        eq(#callbackErrors, 0, "erreurs dans les callbacks : " .. table.concat(callbackErrors, " | "))
    end)
    for k in pairs(STUBS) do _G[k] = nil end
    _G.FlyAndForge, _G.FlyAndForgeDB, _G.FlyAndForgeLog = nil, nil, nil
    ns.Data, ns.UI, ns.Telemetry = FAKE, nil, nil
    FAKE.NG, FAKE.BUILDING_CAP, FAKE.BOSS_SPOTS, FAKE.PERSONAL = nil, nil, nil, nil
    if not ok then error(err, 0) end
end)

---------------------------------------------------------------------------
-- Contrôles sur le vrai Data.lua / Loot.lua (s'ils existent)
---------------------------------------------------------------------------
local function present(err) return not tostring(err):find("cannot open", 1, true) end
if not hasData and present(dataErr) then
    test("Data.lua se charge", function() error(dataErr) end)
end
if not hasLoot and present(lootErr) then
    test("Loot.lua se charge", function() error(lootErr) end)
end

ns.Loot = REAL_LOOT
if REAL_DATA then
    ns.Data = REAL_DATA
    local D = REAL_DATA

    test("Data.lua : structure conforme au §3", function()
        assert(type(D.BUILDINGS) == "table" and #D.BUILDINGS > 0, "BUILDINGS vide")
        local seen = {}
        for i, b in ipairs(D.BUILDINGS) do
            local w = "BUILDINGS[" .. i .. "]"
            assert(type(b.id) == "string" and not seen[b.id], w .. ".id manquant ou en double")
            seen[b.id] = true
            assert(type(b.name) == "string", w .. ".name")
            assert(type(b.desc) == "string", w .. ".desc")
            assert(type(b.icon) == "string", w .. ".icon")
            assert(type(b.baseCost) == "number" and b.baseCost > 0, w .. ".baseCost")
            assert(type(b.growth) == "number" and b.growth > 1, w .. ".growth")
            assert(type(b.gps) == "number" and b.gps > 0, w .. ".gps")
        end
        assert(type(D.BOSSES) == "table" and #D.BOSSES > 0, "BOSSES vide")
        for i, b in ipairs(D.BOSSES) do
            local w = "BOSSES[" .. i .. "]"
            assert(type(b.id) == "string" and type(b.name) == "string" and type(b.icon) == "string", w .. " id/name/icon")
            if b.hpMult ~= nil then assert(type(b.hpMult) == "number" and b.hpMult > 0, w .. ".hpMult") end
        end
        assert(type(D.BOSS_KILL_BONUS) == "number", "BOSS_KILL_BONUS")
        assert(type(D.CLICK) == "table" and D.CLICK.base and D.CLICK.gpsFraction and D.CLICK.bossMult, "CLICK")
        assert(type(D.BONUS) == "table" and D.BONUS.taxi and D.BONUS.mount and D.BONUS.queue, "BONUS")
        assert(type(D.OFFLINE) == "table" and D.OFFLINE.rate, "OFFLINE")
        assert(type(D.PRESTIGE) == "table" and D.PRESTIGE.minGold and D.PRESTIGE.shardBonus, "PRESTIGE")
        assert(type(D.TICK) == "number" and D.TICK > 0, "TICK")
    end)

    if D.TIERS or D.UPGRADES or D.TALENTS then
        test("Data.lua : champs V2 conformes à SPEC_V2 §3", function()
            local EFFECT_TYPES = { gps = true, building = true, synergy = true, click = true, clickGps = true,
                boss = true, bonus = true, rare = true, offline = true, spell = true, weak = true,
                resource = true, crit = true, mobGold = true, bossTimer = true, loot = true,   -- + V4
                shards = true, relics = true, startZone = true, startGold = true, keepUpgrades = true,
                autoBuy = true, mythic = true, cap = true, slots = true }   -- + V5
            local buildingIds = {}
            for _, b in ipairs(D.BUILDINGS) do buildingIds[b.id] = true end
            local checkEffect
            function checkEffect(e, where)
                assert(type(e) == "table", where .. " : effect manquant")
                if e[1] then for _, x in ipairs(e) do checkEffect(x, where) end return end   -- V7 : liste d'effets
                assert(EFFECT_TYPES[e.type], where .. " : type d'effet inconnu « " .. tostring(e.type) .. " »")
                if e.type == "building" then assert(buildingIds[e.target], where .. " : target inconnu") end
                if e.type == "synergy" then
                    assert(buildingIds[e.source] and buildingIds[e.target], where .. " : source/target inconnu")
                end
                if e.type == "bonus" then
                    assert(e.target == "taxi" or e.target == "mount" or e.target == "queue" or e.target == "craft"
                        or e.target == "fish", where .. " : bonus target")
                end
            end
            local prev = 0
            for i, t in ipairs(D.TIERS or {}) do
                assert(type(t.count) == "number" and t.count > prev, "TIERS[" .. i .. "].count croissant")
                assert(type(t.mult) == "number" and t.mult > 0, "TIERS[" .. i .. "].mult")
                prev = t.count
            end
            for _, b in ipairs(D.BUILDINGS) do
                if b.tierNames then assert(#b.tierNames <= #(D.TIERS or {}), b.id .. " : trop de tierNames") end
            end
            local seen = {}
            for i, u in ipairs(D.UPGRADES or {}) do
                local w = "UPGRADES[" .. i .. "] (" .. tostring(u.id) .. ")"
                assert(type(u.id) == "string" and not seen[u.id], w .. " : id manquant ou en double")
                seen[u.id] = true
                assert(type(u.cost) == "number" and u.cost >= 0, w .. " : cost")
                checkEffect(u.effect, w)
                if u.req then
                    local r = u.req
                    assert(r.building or r.bossKillsTotal or r.clicks or r.lifetimeGold, w .. " : req inconnu")
                    if r.building then assert(buildingIds[r.building], w .. " : req.building inconnu") end
                end
            end
            local branches, talents = {}, {}
            for _, b in ipairs(D.BRANCHES or {}) do branches[b.id] = true end
            for _, t in ipairs(D.TALENTS or {}) do talents[t.id] = true end
            for i, t in ipairs(D.TALENTS or {}) do
                local w = "TALENTS[" .. i .. "] (" .. tostring(t.id) .. ")"
                assert(branches[t.branch], w .. " : branche inconnue")
                assert(type(t.maxRank) == "number" and t.maxRank >= 1, w .. " : maxRank")
                assert(type(t.cost) == "number" and t.cost >= 1, w .. " : cost")
                if t.req then assert(talents[t.req.talent], w .. " : req.talent inconnu") end
                checkEffect(t.effect, w)
            end
            local KINDS = { gps = true, instant = true, autoclick = true, click = true }
            for i, s in ipairs(D.SPELLS or {}) do
                assert(KINDS[s.kind], "SPELLS[" .. i .. "] : kind inconnu")
                assert(type(s.cooldown) == "number", "SPELLS[" .. i .. "] : cooldown")
            end
            local STATS = { clicks = true, lifetimeGold = true, bossKillsTotal = true, prestiges = true,
                raresCaught = true, weakHits = true, interrupts = true, spellsCast = true, itemsLooted = true,
                taxiGold = true, mountGold = true, queueGold = true, offlineGold = true, upgrades = true, talents = true,
                mobKills = true, mobGold = true, clickGold = true, mythicGold = true, craftGold = true, fishGold = true }
            for i, a in ipairs(D.ACHIEVEMENTS or {}) do
                local w = "ACHIEVEMENTS[" .. i .. "] (" .. tostring(a.id) .. ")"
                local bid = type(a.stat) == "string" and a.stat:match("^building:(.+)$")
                assert(STATS[a.stat] or (bid and buildingIds[bid]), w .. " : stat inconnue « " .. tostring(a.stat) .. " »")
                assert(type(a.value) == "number", w .. " : value")
                assert(type(a.reward) == "number", w .. " : reward")
            end
        end)
    end

    if D.MOB or D.ZONES or D.BOSS_FIGHT then
        test("Data.lua : champs V3 conformes à SPEC_V3 §3", function()
            assert(type(D.ZONE_SIZE) == "number" and D.ZONE_SIZE >= 2, "ZONE_SIZE")
            local m = D.MOB
            assert(type(m) == "table", "MOB")
            assert(type(m.baseHP) == "number" and m.baseHP > 0, "MOB.baseHP")
            assert(type(m.hpGrowth) == "number" and m.hpGrowth > 1, "MOB.hpGrowth")
            assert(type(m.goldFactor) == "number" and m.goldFactor > 0, "MOB.goldFactor")
            assert(m.maxKillsPerHit == nil or (type(m.maxKillsPerHit) == "number" and m.maxKillsPerHit >= 1), "MOB.maxKillsPerHit")
            local bf = D.BOSS_FIGHT
            assert(type(bf) == "table", "BOSS_FIGHT")
            assert(type(bf.timer) == "number" and bf.timer > 0, "BOSS_FIGHT.timer")
            assert(type(bf.hpMult) == "number" and bf.hpMult > 0, "BOSS_FIGHT.hpMult")
            assert(type(bf.goldFactor) == "number" and bf.goldFactor > 0, "BOSS_FIGHT.goldFactor")
            assert(type(D.ZONES) == "table", "ZONES")
            eq(#D.ZONES, #D.BOSSES, "une zone par boss")
            for i, z in ipairs(D.ZONES) do
                local w = "ZONES[" .. i .. "]"
                assert(type(z.id) == "string" and type(z.name) == "string", w .. " id/name")
                assert(type(z.mobs) == "table" and #z.mobs >= 1, w .. ".mobs vide")
                for j, mob in ipairs(z.mobs) do
                    assert(type(mob.name) == "string" and type(mob.icon) == "string", w .. ".mobs[" .. j .. "] name/icon")
                end
            end
        end)
    end

    if D.RESOURCE or D.RESOURCE_SKINS then
        test("Data.lua : champs V4 conformes à SPEC_V4 §2", function()
            local R = D.RESOURCE
            assert(type(R) == "table", "RESOURCE")
            assert(type(R.max) == "number" and R.max > 0, "RESOURCE.max")
            assert(type(R.regen) == "number" and R.regen > 0, "RESOURCE.regen")
            assert(type(R.clickCost) == "number" and R.clickCost > 0, "RESOURCE.clickCost")
            local S = D.RESOURCE_SKINS
            assert(type(S) == "table" and type(S.default) == "table", "RESOURCE_SKINS.default")
            for _, cls in ipairs({ "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN",
                "MAGE", "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER", "default" }) do
                local sk = S[cls] or S.default
                assert(type(sk.name) == "string" and type(sk.color) == "table" and #sk.color >= 3, "RESOURCE_SKINS." .. cls)
            end
        end)
    end

    if D.PARAGON or D.RELICS or D.MYTHIC or D.COLLECTIONS then
        test("Data.lua : champs V5 conformes à SPEC_V5 §4", function()
            local EFFECT_TYPES = { gps = true, building = true, synergy = true, click = true, clickGps = true,
                boss = true, bonus = true, rare = true, offline = true, spell = true, weak = true,
                resource = true, crit = true, mobGold = true, bossTimer = true, loot = true,
                shards = true, relics = true, startZone = true, startGold = true, keepUpgrades = true,
                autoBuy = true, mythic = true, cap = true, slots = true }
            local function checkEffect(e, w)
                assert(type(e) == "table" and EFFECT_TYPES[e.type], w .. " : effet invalide (" .. tostring(e and e.type) .. ")")
            end
            for i, p in ipairs(D.PARAGON or {}) do
                local w = "PARAGON[" .. i .. "]"
                assert(type(p.id) == "string", w .. ".id") checkEffect(p.effect, w)
                assert(type(p.baseCost) == "number" and p.baseCost > 0, w .. ".baseCost")
                assert(type(p.costGrowth) == "number" and p.costGrowth >= 1, w .. ".costGrowth")
            end
            local branches, relics = {}, {}
            for _, b in ipairs(D.RELIC_BRANCHES or {}) do branches[b.id] = true end
            for _, r in ipairs(D.RELICS or {}) do relics[r.id] = true end
            for i, r in ipairs(D.RELICS or {}) do
                local w = "RELICS[" .. i .. "] (" .. tostring(r.id) .. ")"
                assert(branches[r.branch], w .. " : branche inconnue")
                assert(type(r.maxRank) == "number" and r.maxRank >= 1 and type(r.cost) == "number", w .. " : maxRank/cost")
                local reqId = r.req and (r.req.relic or r.req.talent)
                if r.req then assert(relics[reqId], w .. " : req inconnu") end
                checkEffect(r.effect, w)
            end
            local my = D.MYTHIC
            if my then
                for _, k in ipairs({ "unlockZone", "baseZone", "hpPerLevel", "mobs", "timer", "bossHpMult", "failLevels", "minKey" }) do
                    assert(type(my[k]) == "number", "MYTHIC." .. k)
                end
                assert(type(my.affixAt) == "table" and type(my.upgrade) == "table" and type(my.reward) == "table", "MYTHIC tables")
                assert(type(D.DUNGEONS) == "table" and #D.DUNGEONS >= 1, "DUNGEONS")
                for i, d in ipairs(D.DUNGEONS) do
                    assert(type(d.id) == "string" and type(d.boss) == "table" and type(d.mobs) == "table" and #d.mobs >= 1,
                        "DUNGEONS[" .. i .. "]")
                end
                assert(type(D.AFFIXES) == "table" and #D.AFFIXES >= 1, "AFFIXES")
            end
            local SOURCES = { rare = true, boss = true, achievement = true, mythic = true, zone = true,
                ascension = true, prestige = true, paragon = true }
            for kind, list in pairs(D.COLLECTIONS or {}) do
                assert(kind == "mounts" or kind == "pets" or kind == "titles", "COLLECTIONS." .. tostring(kind))
                for i, c in ipairs(list) do
                    local w = "COLLECTIONS." .. kind .. "[" .. i .. "]"
                    assert(type(c.id) == "string" and type(c.name) == "string", w .. " id/name")
                    assert(type(c.source) == "table" and SOURCES[c.source.type], w .. " : source inconnue")
                    if c.bonus then checkEffect(c.bonus, w) end
                end
            end
        end)
    end

    test("Data.lua : formules génériques", function()
        local first = D.BUILDINGS[1]
        eq(Econ.BuildingCost(first.id, 0), math.floor(first.baseCost), "coût du 1er bâtiment")
        local db = newDB()
        db.buildings[first.id] = 1
        approx(Econ.GPS(db), first.gps, "GPS d'un seul bâtiment")
        local def, tier, hp = Econ.CurrentBoss(db)
        eq(def, D.BOSSES[1], "1er boss") eq(tier, 0, "palier 0") approx(hp, Econ.BossHP(1), "PV = BossHP(1)")
        db.zone = #D.BOSSES + 1
        def, tier = Econ.CurrentBoss(db)
        eq(def, D.BOSSES[1], "boucle") eq(tier, 1, "palier 1")
        print(string.format("       info : mob 1 = %s PV, 100e mob zone 1 = %s PV, boss 1 = %s PV (%s po), boss 2 = %s PV",
            Econ.Format(Econ.MobHP(0)), Econ.Format(Econ.MobHP((D.ZONE_SIZE or 100) - 1)),
            Econ.Format(Econ.BossHP(1)), Econ.Format(Econ.BossGold(1)), Econ.Format(Econ.BossHP(2))))
        local clicks = math.ceil(first.baseCost / Econ.ClickValue(newDB()))
        print("       info : 1er bâtiment après " .. clicks .. " clics")
    end)
end

---------------------------------------------------------------------------
print(string.format("%d réussis, %d échoués", passed, failures))
if failures > 0 then os.exit(1) end
