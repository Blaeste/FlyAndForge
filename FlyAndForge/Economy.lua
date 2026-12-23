-- Fly & Forge : formules de l'économie (pur, aucune API WoW, testable hors du jeu).
-- Toutes les fonctions lisent ns.Data AU MOMENT DE L'APPEL (jamais au chargement du fichier).
-- V2 : le paramètre `eff` (Econ.Effects) est toujours optionnel ; s'il manque, il est recalculé.
local ADDON, ns = ...
-- V8 : textes traduits au moment de l'appel ; repli identité si Locale.lua n'est pas chargé (tests hors jeu)
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local Econ = {}
ns.Econ = Econ

local floor, sqrt, huge, min = math.floor, math.sqrt, math.huge, math.min
local format = string.format
local EMPTY = {}   -- ne jamais écrire dedans

local function D() return ns.Data or EMPTY end

local function num(v, default)
    if type(v) ~= "number" or v ~= v then return default end
    return v
end

local function list(name)
    local t = D()[name]
    if type(t) ~= "table" then return EMPTY end
    return t
end

local function find(name, id)
    if id == nil then return nil end
    for _, def in ipairs(list(name)) do
        if def.id == id then return def end
    end
    return nil
end

local function owned(db, id)
    return num(db.buildings and db.buildings[id], 0)
end

local function counter(db, key)
    return num(db.counters and db.counters[key], 0)
end

---------------------------------------------------------------------------
-- Définitions
---------------------------------------------------------------------------
function Econ.BuildingDef(id) return find("BUILDINGS", id) end
function Econ.UpgradeDef(id) return find("UPGRADES", id) end
function Econ.TalentDef(id) return find("TALENTS", id) end
function Econ.SpellDef(id) return find("SPELLS", id) end
function Econ.AchievementDef(id) return find("ACHIEVEMENTS", id) end
function Econ.PersonalDef(id) return find("PERSONAL", id) end   -- V7 : améliorations « Personnage »

---------------------------------------------------------------------------
-- Effets agrégés (upgrades, talents, équipement, hauts faits)
---------------------------------------------------------------------------
-- Champs multiplicatifs : 1 par défaut. Champs additifs (clickGps, offlineRate,
-- offlineCapHours, bonus[k]) : écart par rapport à Data, 0 par défaut.
-- achMult (en plus de la SPEC) = 1 + Σ reward des hauts faits obtenus.
local function NewEffects()
    return {
        gpsMult = 1, clickMult = 1, clickGps = 0, bossMult = 1, weakMult = 1,
        rareReward = 1, rareFreq = 1, offlineRate = 0, offlineCapHours = 0,
        spellCd = 1, spellDur = 1, achMult = 1,
        -- V4 : resMax/resRegen/bossTimerAdd/critChance = additifs (0) ; critMult = multiplicateur de
        -- critique ABSOLU (base 2 + Σ mult) ; resRegenMult (en plus de la SPEC) = 1 + Σ stats « regen » des objets.
        resMax = 0, resRegen = 0, resRegenMult = 1, resCostMult = 1,
        critChance = 0, critMult = 2, mobGoldMult = 1, bossTimerAdd = 0,
        lootChanceMult = 1, lootRarity = 1,
        resExhaust = 0,   -- V4.2 : secondes ajoutées à l'épuisement (additif, souvent négatif)
        capAdd = 0,       -- V7 : + n au plafond des bâtiments (effet {type="cap", add=n})
        slots = { mount = 0, pet = 0 },   -- V7 : emplacements actifs en plus (effet {type="slots", kind, add})
        -- V5 : shardsMult/relicsMult/mythicReward multiplicatifs ; startZone/startGoldSeconds/mythicTimer
        -- additifs ; keepUpgrades/autoBuy booléens.
        shardsMult = 1, relicsMult = 1, startZone = 0, startGoldSeconds = 0,
        keepUpgrades = false, autoBuy = false, mythicTimer = 0, mythicReward = 1,
        building = {}, synergy = {}, bonus = { taxi = 0, mount = 0, queue = 0, craft = 0, fish = 0 },   -- toute autre clé marche aussi
    }
end

-- r = rang (talents) : mult^r, add*r, perUnit*r. Accepte aussi une liste d'effets.
local function ApplyEffect(eff, e, r)
    if type(e) ~= "table" then return end
    if e[1] then
        for _, sub in ipairs(e) do ApplyEffect(eff, sub, r) end
        return
    end
    r = num(r, 1)
    if r <= 0 then return end
    local t = e.type
    if t == "gps" then
        eff.gpsMult = eff.gpsMult * num(e.mult, 1) ^ r
    elseif t == "building" then
        if e.target then eff.building[e.target] = (eff.building[e.target] or 1) * num(e.mult, 1) ^ r end
    elseif t == "synergy" then
        if e.source and e.target then
            table.insert(eff.synergy, { source = e.source, target = e.target, perUnit = num(e.perUnit, 0) * r })
        end
    elseif t == "click" then
        eff.clickMult = eff.clickMult * num(e.mult, 1) ^ r
    elseif t == "clickGps" then
        eff.clickGps = eff.clickGps + num(e.add, 0) * r
    elseif t == "boss" then
        eff.bossMult = eff.bossMult * num(e.mult, 1) ^ r
    elseif t == "bonus" then
        if e.target then eff.bonus[e.target] = (eff.bonus[e.target] or 0) + num(e.add, 0) * r end
    elseif t == "rare" then
        eff.rareReward = eff.rareReward * num(e.reward, 1) ^ r
        eff.rareFreq = eff.rareFreq * num(e.freq, 1) ^ r
    elseif t == "offline" then
        eff.offlineRate = eff.offlineRate + num(e.rate, 0) * r
        eff.offlineCapHours = eff.offlineCapHours + num(e.capHours, 0) * r
    elseif t == "spell" then
        eff.spellCd = eff.spellCd * num(e.cdMult, 1) ^ r
        eff.spellDur = eff.spellDur * num(e.durMult, 1) ^ r
    elseif t == "weak" then
        eff.weakMult = eff.weakMult * num(e.mult, 1) ^ r
    -- V4
    elseif t == "resource" then
        eff.resMax = eff.resMax + num(e.max, 0) * r
        eff.resRegen = eff.resRegen + num(e.regen, 0) * r
        eff.resCostMult = eff.resCostMult * num(e.cost, 1) ^ r
        eff.resExhaust = eff.resExhaust + num(e.exhaust, 0) * r   -- V4.2
    elseif t == "crit" then
        eff.critChance = eff.critChance + num(e.chance, 0) * r
        eff.critMult = eff.critMult + num(e.mult, 0) * r
    elseif t == "mobGold" then
        eff.mobGoldMult = eff.mobGoldMult * num(e.mult, 1) ^ r
    elseif t == "bossTimer" then
        eff.bossTimerAdd = eff.bossTimerAdd + num(e.add, 0) * r
    -- V5
    elseif t == "shards" then
        eff.shardsMult = eff.shardsMult * num(e.mult, 1) ^ r
    elseif t == "relics" then
        eff.relicsMult = eff.relicsMult * num(e.mult, 1) ^ r
    elseif t == "startZone" then
        eff.startZone = eff.startZone + num(e.add, 0) * r
    elseif t == "startGold" then
        eff.startGoldSeconds = eff.startGoldSeconds + num(e.gpsSeconds, 0) * r
    elseif t == "keepUpgrades" then
        if e.flag ~= false then eff.keepUpgrades = true end
    elseif t == "autoBuy" then
        if e.flag ~= false then eff.autoBuy = true end
    elseif t == "mythic" then
        eff.mythicTimer = eff.mythicTimer + num(e.timer, 0) * r
        eff.mythicReward = eff.mythicReward * num(e.reward, 1) ^ r
    elseif t == "slots" then   -- V7 : emplacements actifs (monture, mascotte)
        local k = e.kind
        if k == "mount" or k == "pet" then eff.slots[k] = (eff.slots[k] or 0) + num(e.add, 0) * r end
    elseif t == "cap" then   -- V7
        eff.capAdd = eff.capAdd + num(e.add, 0) * r
    elseif t == "loot" then
        eff.lootChanceMult = eff.lootChanceMult * num(e.chance, 1) ^ r
        eff.lootRarity = eff.lootRarity * num(e.rarity, 1) ^ r
    end
end

function Econ.Effects(db)
    local eff = NewEffects()
    if type(db) ~= "table" then return eff end

    for id, has in pairs(db.upgrades or EMPTY) do
        local def = has and Econ.UpgradeDef(id)
        if def then ApplyEffect(eff, def.effect, 1) end
    end

    for id, rank in pairs(db.talents or EMPTY) do
        local def = Econ.TalentDef(id)
        rank = num(rank, 0)
        if def and rank > 0 then
            ApplyEffect(eff, def.effect, min(rank, num(def.maxRank, rank)))
        end
    end

    -- objets : les stats s'additionnent entre objets, puis multiplient
    local g, c, b, r = 0, 0, 0, 0
    local regen, crit, mobGold = 0, 0, 0                -- V4
    for _, item in pairs(db.equipped or EMPTY) do
        if type(item) == "table" then
            local s = type(item.stats) == "table" and item.stats or EMPTY
            g = g + num(s.gps, 0)
            c = c + num(s.click, 0)
            b = b + num(s.boss, 0)
            r = r + num(s.rare, 0)
            regen = regen + num(s.regen, 0)
            crit = crit + num(s.crit, 0)
            mobGold = mobGold + num(s.mobGold, 0)
            ApplyEffect(eff, item.effect, 1)   -- champ facultatif, hors format §6
        end
    end
    eff.gpsMult = eff.gpsMult * (1 + g)
    eff.clickMult = eff.clickMult * (1 + c)
    eff.bossMult = eff.bossMult * (1 + b)
    eff.rareReward = eff.rareReward * (1 + r)
    eff.resRegenMult = eff.resRegenMult * (1 + regen)
    eff.critChance = eff.critChance + crit
    eff.mobGoldMult = eff.mobGoldMult * (1 + mobGold)

    -- V4 §4 bis : bonus de sets (Loot.SetBonuses, pur, écrit par le Codeur 3) ; appel protégé
    local L = ns.Loot
    if L and L.SetBonuses then
        local ok, bonuses = pcall(L.SetBonuses, db.equipped or {})
        if ok and type(bonuses) == "table" then
            for _, e in ipairs(bonuses) do ApplyEffect(eff, e, 1) end
        end
    end

    local ach = 0
    for id, got in pairs(db.achievements or EMPTY) do
        local def = got and Econ.AchievementDef(id)
        if def then
            ach = ach + num(def.reward, 0)
            ApplyEffect(eff, def.effect, 1)    -- champ facultatif
        end
    end
    eff.achMult = 1 + ach

    -- V7 : améliorations « Personnage » (rang = niveau, plafonné à maxLevel s'il existe)
    for id, level in pairs(db.personal or EMPTY) do
        local def = find("PERSONAL", id)
        level = num(level, 0)
        if def and level > 0 then ApplyEffect(eff, def.effect, min(level, num(def.maxLevel, level))) end
    end

    -- V5 : parangon (rangs sans plafond), arbre des reliques (rang plafonné), collections possédées
    for id, rank in pairs(db.paragon or EMPTY) do
        local def = find("PARAGON", id)
        rank = num(rank, 0)
        if def and rank > 0 then ApplyEffect(eff, def.effect, rank) end
    end
    for id, rank in pairs(db.relicTree or EMPTY) do
        local def = find("RELICS", id)
        rank = num(rank, 0)
        if def and rank > 0 then ApplyEffect(eff, def.effect, min(rank, num(def.maxRank, rank))) end
    end
    local coll = D().COLLECTIONS
    if type(coll) == "table" and type(db.collection) == "table" then
        for kind, ids in pairs(db.collection) do
            if type(ids) == "table" and type(coll[kind]) == "table" then
                for _, def in ipairs(coll[kind]) do
                    if ids[def.id] then ApplyEffect(eff, def.bonus, 1) end
                end
            end
        end
        -- V7 : activeBonus des montures et mascottes ACTIVES (possédées), dans la limite des emplacements
        local active = type(db.active) == "table" and db.active or EMPTY
        for kind, collKind in pairs({ mount = "mounts", pet = "pets" }) do
            local list = active[kind]
            local owned = db.collection[collKind]
            if type(list) == "table" and type(owned) == "table" then
                local slots = Econ.ActiveSlots(db, eff, kind)
                local n = 0
                for _, id in ipairs(list) do
                    if n >= slots then break end
                    if owned[id] then
                        local def = Econ.CollectionDef(collKind, id)
                        if def then
                            n = n + 1
                            ApplyEffect(eff, def.activeBonus, 1)
                        end
                    end
                end
            end
        end
    end
    return eff
end

local function E(db, eff) return eff or Econ.Effects(db) end

---------------------------------------------------------------------------
-- Bâtiments
---------------------------------------------------------------------------
-- floor(baseCost * growth^owned) ; bâtiment inconnu = coût infini (jamais achetable)
function Econ.BuildingCost(id, have)
    local def = Econ.BuildingDef(id)
    if not def then return huge end
    return floor(def.baseCost * def.growth ^ (have or 0))
end

-- V7 : plafond des bâtiments = Data.BUILDING_CAP + eff.capAdd ; Data.BUILDING_CAP absent = aucun plafond (huge)
function Econ.BuildingCap(db, eff)
    local cap = D().BUILDING_CAP
    if type(cap) ~= "number" then return huge end
    return cap + num(E(db, eff).capAdd, 0)
end

-- V7 : nombre réellement achetable (n plafonné : un achat de 10 à 195 sur 200 n'en achète que 5)
function Econ.BuyCount(db, id, n, eff)
    n = floor(n or 1)
    local room = Econ.BuildingCap(db, eff) - owned(db, id)
    if room < n then n = floor(room) end
    if n < 0 then n = 0 end
    return n
end

---------------------------------------------------------------------------
-- V7 (§4 quater) : améliorations « Personnage » à niveaux, payées en or (Data.PERSONAL)
---------------------------------------------------------------------------
-- coût du niveau `level` -> niveau level + 1 = floor(baseCost × growth^level) ; inconnue = coût infini
function Econ.PersonalCost(id, level)
    local def = Econ.PersonalDef(id)
    if not def then return huge end
    return floor(num(def.baseCost, 1) * num(def.growth, 1.15) ^ num(level, 0))
end

function Econ.PersonalLevel(db, id)
    return num(db.personal and db.personal[id], 0)
end

-- nombre réellement achetable (plafonné à maxLevel)
function Econ.PersonalBuyCount(db, id, n)
    n = floor(n or 1)
    local def = Econ.PersonalDef(id)
    if not def then return 0 end
    if def.maxLevel then
        local room = num(def.maxLevel, 0) - Econ.PersonalLevel(db, id)
        if room < n then n = floor(room) end
    end
    if n < 0 then n = 0 end
    return n
end

function Econ.PersonalBulkCost(id, level, n)
    local total = 0
    for i = 0, floor(n or 1) - 1 do total = total + Econ.PersonalCost(id, num(level, 0) + i) end
    return total
end

function Econ.CanAffordPersonal(db, id, n)
    n = Econ.PersonalBuyCount(db, id, n)
    if n < 1 then return false end
    return num(db.gold, 0) >= Econ.PersonalBulkCost(id, Econ.PersonalLevel(db, id), n)
end

-- -> ok, niveauAprès, nAchetés, coût
function Econ.BuyPersonal(db, id, n)
    n = Econ.PersonalBuyCount(db, id, n)
    if n < 1 or not Econ.CanAffordPersonal(db, id, n) then return false end
    local level = Econ.PersonalLevel(db, id)
    local cost = Econ.PersonalBulkCost(id, level, n)
    db.gold = num(db.gold, 0) - cost
    db.personal = db.personal or {}
    db.personal[id] = level + n
    return true, level + n, n, cost
end

-- V7 (§4 quinquies) : nombre d'éléments actifs possibles : 1 (+ effet slots pour les montures et mascottes)
function Econ.ActiveSlots(db, eff, kind)
    if kind ~= "mount" and kind ~= "pet" then return 1 end
    eff = E(db, eff)
    local n = 1 + floor(num(eff.slots and eff.slots[kind], 0))
    if n < 1 then n = 1 end
    return n
end

-- V7 (§4 ter) : étape de plafond correspondant au plafond actuel : la plus haute de Data.CAP_STEPS
-- dont cap ≤ plafond -> step { cap, hint } | nil
function Econ.CapStep(db, eff)
    local cap = Econ.BuildingCap(db, eff)
    local best
    for _, st in ipairs(list("CAP_STEPS")) do
        if num(st.cap, huge) <= cap and (not best or st.cap > best.cap) then best = st end
    end
    return best
end

-- V7 : tous les bâtiments au plafond ? (faux sans plafond ; au-dessus du plafond compte comme au max)
function Econ.AllBuildingsMaxed(db, eff)
    local cap = Econ.BuildingCap(db, eff)
    if cap == huge then return false end
    local any = false
    for _, def in ipairs(list("BUILDINGS")) do
        any = true
        if owned(db, def.id) < cap then return false end
    end
    return any
end

-- cap (facultatif, V7) : n plafonné à cap − have
function Econ.BulkCost(id, have, n, cap)
    have = have or 0
    n = floor(n or 1)
    if cap and n > cap - have then n = floor(cap - have) end
    local total = 0
    for i = 0, n - 1 do
        total = total + Econ.BuildingCost(id, have + i)
    end
    return total
end

-- V7 : n plafonné (Econ.BuyCount) ; faux si plus rien n'est achetable
function Econ.CanAfford(db, id, n)
    if not Econ.BuildingDef(id) then return false end
    n = Econ.BuyCount(db, id, n)
    if n < 1 then return false end
    return num(db.gold, 0) >= Econ.BulkCost(id, owned(db, id), n)
end

-- -> tierIndex (0 = aucun), multCumulé, nom, prochainSeuil | nil
function Econ.BuildingTier(id, count)
    local def = Econ.BuildingDef(id)
    local tiers = list("TIERS")
    count = num(count, 0)
    local index, mult = 0, 1
    for i, t in ipairs(tiers) do
        if count >= num(t.count, huge) then
            index, mult = i, mult * num(t.mult, 1)
        else
            break
        end
    end
    local name = def and def.name
    if def and index > 0 and type(def.tierNames) == "table" and def.tierNames[index] then
        name = def.tierNames[index]
    end
    local nxt = tiers[index + 1]
    return index, mult, name, nxt and nxt.count or nil
end

-- -> ok, palierAvant, palierAprès (les deux derniers en plus de la SPEC)
-- V7 : n plafonné ; 4e retour = nombre réellement acheté
function Econ.Buy(db, id, n)
    n = Econ.BuyCount(db, id, n)
    if n < 1 or not Econ.CanAfford(db, id, n) then return false end
    db.buildings = db.buildings or {}
    local have = owned(db, id)
    local before = Econ.BuildingTier(id, have)
    db.gold = num(db.gold, 0) - Econ.BulkCost(id, have, n)
    db.buildings[id] = have + n
    return true, before, (Econ.BuildingTier(id, have + n)), n
end

---------------------------------------------------------------------------
-- Production
---------------------------------------------------------------------------
-- count × gps × palier × eff.building × Π synergies
function Econ.BuildingGPS(db, id, eff)
    local def = Econ.BuildingDef(id)
    local count = owned(db, id)
    if not def or count <= 0 then return 0 end
    eff = E(db, eff)
    local _, tierMult = Econ.BuildingTier(id, count)
    local g = count * def.gps * tierMult * num((eff.building or EMPTY)[id], 1)
    for _, s in ipairs(eff.synergy or EMPTY) do
        if s.target == id then g = g * (1 + num(s.perUnit, 0) * owned(db, s.source)) end
    end
    return g
end

function Econ.BaseGPS(db, eff)
    eff = E(db, eff)
    local total = 0
    for _, def in ipairs(list("BUILDINGS")) do
        total = total + Econ.BuildingGPS(db, def.id, eff)
    end
    return total
end

-- éclats (total, même dépensés) × boss tués × eff.gpsMult × hauts faits
function Econ.PermanentMult(db, eff)
    eff = E(db, eff)
    local data = D()
    local shardBonus = data.PRESTIGE and data.PRESTIGE.shardBonus or 0
    local killBonus = data.BOSS_KILL_BONUS or 0
    return (1 + num(db.shards, 0) * shardBonus) * (1 + num(db.bossKills, 0) * killBonus)
        * num(eff.gpsMult, 1) * num(eff.achMult, 1)
end

function Econ.GPS(db, mult, eff)
    eff = E(db, eff)
    return Econ.BaseGPS(db, eff) * Econ.PermanentMult(db, eff) * num(mult, 1)
end

function Econ.ClickValue(db, mult, eff)
    eff = E(db, eff)
    local c = D().CLICK
    local base = c.base * Econ.PermanentMult(db, eff)
    local fromGps = Econ.GPS(db, 1, eff) * (c.gpsFraction + num(eff.clickGps, 0))
    return (base + fromGps) * num(eff.clickMult, 1) * num(mult, 1)
end

-- Π (Data.BONUS[k] + eff.bonus[k]) pour chaque k actif
function Econ.BonusMult(active, eff)
    local bonus = D().BONUS or EMPTY
    local add = eff and eff.bonus or EMPTY
    local m = 1
    for k, on in pairs(active or EMPTY) do
        if on then m = m * (num(bonus[k], 1) + num(add[k], 0)) end
    end
    return m
end

---------------------------------------------------------------------------
-- Ressource de clic et critique (V4)
---------------------------------------------------------------------------
-- V4.2 : durée de l'épuisement = RESOURCE.exhaustDelay (défaut 3) + eff.resExhaust, plancher 0,5 s
Econ.EXHAUST_FLOOR = 0.5
-- V6 : bornes de la durée d'épuisement -> min, max (avec eff.resExhaust, plancher 0,5 s).
-- RESOURCE.exhaustMin / exhaustMax si présents, sinon exhaustDelay (défaut 3) pour les deux.
function Econ.ExhaustRange(db, eff)
    eff = E(db, eff)
    local R = D().RESOURCE or EMPTY
    local add = num(eff.resExhaust, 0)
    local lo, hi
    if R.exhaustMin and R.exhaustMax then
        lo, hi = num(R.exhaustMin, 5), num(R.exhaustMax, 10)
        if hi < lo then lo, hi = hi, lo end
    else
        lo = num(R.exhaustDelay, 3)
        hi = lo
    end
    lo, hi = lo + add, hi + add
    if lo < Econ.EXHAUST_FLOOR then lo = Econ.EXHAUST_FLOOR end
    if hi < Econ.EXHAUST_FLOOR then hi = Econ.EXHAUST_FLOOR end
    return lo, hi
end

-- V6 : durée d'UN épuisement, tirée au hasard (réel) entre les bornes ; rng() ∈ [0,1) (défaut math.random)
function Econ.ExhaustDelay(db, eff, rng)
    local lo, hi = Econ.ExhaustRange(db, eff)
    if hi <= lo then return lo end
    return lo + (rng or math.random)() * (hi - lo)
end

-- -> max, régénération par seconde, coût d'un clic, durée d'épuisement (4e retour, V4.2)
-- max = RESOURCE.max + eff.resMax ; regen = (RESOURCE.regen + eff.resRegen) × (1 + Σ regen des objets)
-- coût = RESOURCE.clickCost × eff.resCostMult
function Econ.ResourceStats(db, eff)
    eff = E(db, eff)
    local R = D().RESOURCE or EMPTY
    local max = num(R.max, 100) + num(eff.resMax, 0)
    local regen = (num(R.regen, 8) + num(eff.resRegen, 0)) * num(eff.resRegenMult, 1)
    local cost = num(R.clickCost, 5) * num(eff.resCostMult, 1)
    local affixes = Econ.RunAffixes and Econ.RunAffixes(db)   -- V5 : affixes de la course mythique
    if affixes and #affixes > 0 then
        cost = cost * Econ.AffixMult(affixes, "resCostMult")
        regen = regen * Econ.AffixMult(affixes, "regenMult")
    end
    if max < 0 then max = 0 end
    if regen < 0 then regen = 0 end
    if cost < 0 then cost = 0 end
    local lo, hi = Econ.ExhaustRange(db, eff)
    return max, regen, cost, (lo + hi) / 2   -- 4e retour : durée MOYENNE d'épuisement (V6 : tirage aléatoire)
end

-- -> multiplicateur de critique (eff.critMult, base 2) ou 1. rng() ∈ [0,1) (défaut math.random).
-- Sans eff : jamais de critique (pas de db pour recalculer les effets).
function Econ.RollCrit(eff, rng)
    if type(eff) ~= "table" then return 1 end
    local chance = num(eff.critChance, 0)
    if chance <= 0 then return 1 end
    if (rng or math.random)() < chance then
        local m = num(eff.critMult, 2)
        if m < 1 then m = 1 end
        return m
    end
    return 1
end

---------------------------------------------------------------------------
-- Zones, mobs et boss (V3)
---------------------------------------------------------------------------
-- Niveau global d'un mob : L = (zone - 1) × ZONE_SIZE + min(mobKills, ZONE_SIZE - 1)
local function ZoneSize() return num(D().ZONE_SIZE, 100) end

local function ZoneOf(db)
    local z = floor(num(db.zone, 1))
    if z < 1 then z = 1 end
    return z
end

local function MobLevel(db)
    local size = ZoneSize()
    local k = floor(num(db.mobKills, 0))
    if k > size - 1 then k = size - 1 end
    if k < 0 then k = 0 end
    return (ZoneOf(db) - 1) * size + k
end

-- Seule source des PV : MobGold, BossHP (donc BossGold, CanAutoWinBoss, HealBoss), CurrentEnemy
-- et DamageEnemy passent tous par ici.
-- V4.2 : × lateGrowth ^ max(0, zoneOf(L) − lateStart), zoneOf(L) = floor(L / ZONE_SIZE) + 1.
-- MOB.lateStart / MOB.lateGrowth absents = aucun changement.
-- V7 : niveau de difficulté NG+ = prestiges − ngBaseAtAscension (revient à 0 à chaque Ascension)
function Econ.NGLevel(db)
    if type(db) ~= "table" then return 0 end
    local ng = floor(num(db.prestiges, 0) - num(db.ngBaseAtAscension, 0))
    if ng < 0 then ng = 0 end
    return ng
end

-- V7 : paramètres NG (Data.NG absent = aucun effet)
local function NG() return D().NG or EMPTY end
function Econ.NGHpMult(ng) return num(NG().hpMult, 1) ^ num(ng, 0) end
function Econ.NGGoldMult(ng) return num(NG().hpMult, 1) ^ (num(ng, 0) * num(NG().goldExp, 0.5)) end
function Econ.NGBossMult(ng) return Econ.NGHpMult(ng) * num(NG().bossHpMult, 1) ^ num(ng, 0) end
function Econ.NGMythicMult(ng) return num(NG().mythicHpMult, 1) ^ num(ng, 0) end

-- ng (facultatif, V7) : niveau NG+ -> PV × NG.hpMult ^ ng
-- noEarly (facultatif, V7.2) : ignore MOB.earlyMult (base des PV mythiques)
function Econ.MobHP(L, ng, noEarly)
    local m = D().MOB or EMPTY
    L = num(L, 0)
    local hp = num(m.baseHP, 10) * num(m.hpGrowth, 1.03) ^ L
    local lateStart, lateGrowth = num(m.lateStart, huge), num(m.lateGrowth, 1)
    if lateGrowth ~= 1 and lateStart < huge then
        local extra = floor(L / ZoneSize()) + 1 - lateStart
        if extra > 0 then hp = hp * lateGrowth ^ extra end
    end
    -- V7.2 : « bosse » de début de partie : × MOB.earlyMult[zoneOf(L)] si la table et l'entrée existent
    -- (zones normales seulement ; l'or des mobs et les boss en héritent)
    if not noEarly and type(m.earlyMult) == "table" then
        local em = m.earlyMult[floor(L / ZoneSize()) + 1]
        if type(em) == "number" then hp = hp * em end
    end
    if ng and ng > 0 then hp = hp * Econ.NGHpMult(ng) end
    return hp
end

-- V7 : l'or ne suit PAS complètement la difficulté : (PV sans NG) × goldFactor × NG.hpMult ^ (ng × goldExp)
function Econ.MobGold(L, ng)
    local g = Econ.MobHP(L) * num((D().MOB or EMPTY).goldFactor, 0.1)
    if ng and ng > 0 then g = g * Econ.NGGoldMult(ng) end
    return g
end

-- -> zoneDef (nil si Data.ZONES absent), bossDef, tier
function Econ.ZoneInfo(zone)
    zone = floor(num(zone, 1))
    if zone < 1 then zone = 1 end
    local bosses, zones = list("BOSSES"), list("ZONES")
    local bossDef = bosses[(zone - 1) % #bosses + 1]
    local zoneDef = #zones > 0 and zones[(zone - 1) % #zones + 1] or nil
    return zoneDef, bossDef, floor((zone - 1) / #bosses)
end

-- ng (facultatif, V7) : PV × NG.hpMult ^ ng (hérité des mobs) × NG.bossHpMult ^ ng
function Econ.BossHP(zone, ng)
    zone = floor(num(zone, 1))
    if zone < 1 then zone = 1 end
    local size = ZoneSize()
    local _, bossDef = Econ.ZoneInfo(zone)
    local bf = D().BOSS_FIGHT or EMPTY
    local hp = Econ.MobHP((zone - 1) * size + size - 1) * num(bf.hpMult, 10) * num(bossDef and bossDef.hpMult, 1)
    if ng and ng > 0 then hp = hp * Econ.NGBossMult(ng) end
    return hp
end

-- V7 : comme l'or des mobs, l'or du boss ne suit la difficulté qu'avec goldExp
function Econ.BossGold(zone, ng)
    local g = Econ.BossHP(zone) * num((D().BOSS_FIGHT or EMPTY).goldFactor, 1)
    if ng and ng > 0 then g = g * Econ.NGGoldMult(ng) end
    return g
end

-- -> { kind="mob"|"boss", name, icon, def, zone, zoneDef, tier, level, maxHP, hp, reward }
-- V4 : eff optionnel ; l'or d'un mob (reward) inclut eff.mobGoldMult.
function Econ.CurrentEnemy(db, eff)
    if db.mythic and db.mythic.run then return Econ._MythicEnemy(db, E(db, eff)) end   -- V5
    local zone = ZoneOf(db)
    local zoneDef, bossDef, tier = Econ.ZoneInfo(zone)
    local e = { zone = zone, zoneDef = zoneDef, tier = tier }
    if db.fighting == "boss" then
        local size = ZoneSize()
        e.kind, e.def = "boss", bossDef
        e.name, e.icon = bossDef and bossDef.name, bossDef and bossDef.icon
        e.level = (zone - 1) * size + size - 1
        local normalHP = Econ.BossHP(zone, Econ.NGLevel(db))
        e.maxHP = num(db.bossMaxHP, normalHP)   -- V7.2 : PV max figés au démarrage (plancher minHits)
        e.hpFloor = e.maxHP > normalHP
        e.reward = Econ.BossGold(zone, Econ.NGLevel(db))
    else
        local mobs = zoneDef and type(zoneDef.mobs) == "table" and zoneDef.mobs or EMPTY
        local pick = #mobs > 0 and mobs[floor(num(db.mobKills, 0)) % #mobs + 1] or EMPTY
        e.kind, e.def = "mob", pick
        e.name = pick.name or L["Monstre"]
        e.icon = pick.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
        e.level = MobLevel(db)
        e.maxHP = Econ.MobHP(e.level, Econ.NGLevel(db))
        e.reward = Econ.MobGold(e.level, Econ.NGLevel(db)) * num(E(db, eff).mobGoldMult, 1)
    end
    e.hp = num(db.enemyHP, e.maxHP)
    return e
end

-- Le boss est-il gagnable à coup sûr sans le joueur ? (sert au kill instantané en idle, V3.1 puis V6)
-- V6 : le boss ne se tue qu'aux points faibles.
-- V6.1 (marge réelle ramenée d'environ ×4 à ×2) : vrai seulement si, en touchant la MOITIÉ des points
-- pendant tout le chrono, on fait 1,2 fois ses PV :
-- BossSpotDamage × (chrono / intervalle moyen) × 0,5 ≥ BossHP × 1,2
-- V7.6 : jugé sur les PV NORMAUX, sans le plancher minHits (il suit la puissance du joueur : 34 points × 1,2
-- demandaient 55 s de chrono, donc aucun boss n'était jamais gagnable). Les combats joués gardent le plancher.
Econ.AUTO_WIN_MARGIN = 1.2
Econ.AUTO_WIN_HIT_RATIO = 0.5
-- 0.9 : le détail du calcul est rendu par AutoWinCheck (« pourquoi je suis bloqué ») ; c'est LA formule,
-- CanAutoWinBoss n'en lit que le verdict.
-- -> gagnable, dégâts de la garnison sur tout le chrono, dégâts nécessaires
function Econ.AutoWinCheck(db, mult, eff)
    eff = E(db, eff)
    local S = D().BOSS_SPOTS or EMPTY
    local interval = (num(S.intervalMin, 0.45) + num(S.intervalMax, 0.9)) / 2
    if interval <= 0 then interval = 0.675 end
    local spots = Econ.BossTimer(db, eff) / interval
    local dmg = Econ.BossSpotDamage(db, mult, eff) * spots * Econ.AUTO_WIN_HIT_RATIO
    local need = Econ.BossHP(ZoneOf(db), Econ.NGLevel(db)) * Econ.AUTO_WIN_MARGIN
    return dmg >= need, dmg, need
end

function Econ.CanAutoWinBoss(db, mult, eff)
    return (Econ.AutoWinCheck(db, mult, eff))
end

-- 0.9 : le JOUEUR a-t-il de bonnes chances de battre ce boss ? Estimation d'affichage seulement (conseil,
-- bouton minimap) : ne décide jamais d'un combat. Points touchés = 70 % des apparitions (journal réel : 9 sur 10),
-- limités par la ressource ; critiques et points dorés en moyenne. Comparé aux PV du combat joué (plancher compris).
Econ.PLAYER_HIT_RATIO = 0.7
function Econ.PlayerCanBeatBoss(db, mult, eff)
    eff = E(db, eff)
    local S = D().BOSS_SPOTS or EMPTY
    local timer = Econ.BossTimer(db, eff)
    local interval = (num(S.intervalMin, 0.45) + num(S.intervalMax, 0.9)) / 2
    if interval <= 0 then interval = 0.675 end
    local hits = timer / interval * Econ.PLAYER_HIT_RATIO
    local max, regen, cost = Econ.ResourceStats(db, eff)
    if S.costsResource ~= false and cost > 0 then hits = min(hits, (max + regen * timer) / cost) end
    local chance = min(1, math.max(0, num(eff.critChance, 0)))
    local crit = 1 + chance * (math.max(1, num(eff.critMult, 2)) - 1)
    local golden = 1 + num(S.goldenChance, 0.10) * (num(S.goldenMult, 3) - 1)
    return Econ.BossSpotDamage(db, mult, eff) * hits * crit * golden >= Econ.BossFightHP(db, mult, eff)
end

-- V7.2 : plancher de PV d'un boss = BOSS_SPOTS.minHits × dégâts d'un point (non critique, non doré)
-- avec le multiplicateur courant (minHits absent = 1 : comportement d'avant).
function Econ.BossFloorHP(db, mult, eff)
    return num((D().BOSS_SPOTS or EMPTY).minHits, 1) * Econ.BossSpotDamage(db, mult, eff, 1)
end

-- V7.2 : PV max d'un combat de boss de zone qui démarre = max(BossHP normal, plancher) ; figé ensuite
-- (db.bossMaxHP) pour tout le combat. L'or du boss reste sur BossHP normal (BossGold).
function Econ.BossFightHP(db, mult, eff)
    eff = E(db, eff)
    local hp = Econ.BossHP(ZoneOf(db), Econ.NGLevel(db))
    local fl = Econ.BossFloorHP(db, mult, eff)
    if fl > hp then hp = fl end
    return hp
end

-- V7.2 : idem pour le boss d'une course mythique (figé dans run.bossMaxHP)
function Econ.MythicFightHP(db, mult, eff)
    local run = db.mythic and db.mythic.run
    if not run then return 0 end
    eff = E(db, eff)
    local hp = Econ.MythicBossHP(run.key, run.affixes, run.baseZone, run.ng)
    local fl = Econ.BossFloorHP(db, mult, eff)
    if fl > hp then hp = fl end
    return hp
end

-- V6 : dégâts d'un point faible du boss
-- (ClickValue + GPS × BOSS_SPOTS.gpsSeconds) × BOSS_SPOTS.mult × eff.weakMult × eff.bossMult ^ bossMultExp × critMult
-- V7 : eff.bossMult ^ (BOSS_SPOTS.bossMultExp, défaut 1) au lieu de × eff.bossMult : les dégâts aux boss
-- accélèrent déjà le farm (donc l'arrivée dans des zones plus résistantes), les appliquer en entier aux
-- points faibles les comptait deux fois (Data : 0,5).
function Econ.BossSpotDamage(db, mult, eff, critMult)
    eff = E(db, eff)
    local S = D().BOSS_SPOTS or EMPTY
    local base = Econ.ClickValue(db, mult, eff) + Econ.GPS(db, mult, eff) * num(S.gpsSeconds, 2)
    local bossMult = num(eff.bossMult, 1) ^ num(S.bossMultExp, 1)
    return base * num(S.mult, 3) * num(eff.weakMult, 1) * bossMult * num(critMult, 1)
end

-- V6 : combat de boss en cours (zone, ou étape du boss d'une course mythique) ?
function Econ.IsBossStage(db)
    local run = db.mythic and db.mythic.run
    if run then return run.fighting == "boss" and not run.done end
    return db.fighting == "boss"
end

-- V4 (en plus de la SPEC) : durée du chrono = BOSS_FIGHT.timer + eff.bossTimerAdd
function Econ.BossTimer(db, eff)
    return num((D().BOSS_FIGHT or EMPTY).timer, 30) + num(E(db, eff).bossTimerAdd, 0)
end

-- fighting = "boss", PV pleins
-- maxHP (facultatif, V7.2) : PV max figés pour tout le combat (Econ.BossFightHP)
function Econ.StartBoss(db, maxHP)
    db.fighting = "boss"
    db.enemyHP = nil
    db.bossMaxHP = maxHP
end

-- chrono écoulé : retour aux mobs, compteur bloqué à ZONE_SIZE
function Econ.FailBoss(db)
    db.fighting = "mob"
    db.mobKills = ZoneSize()
    db.enemyHP = nil
    db.bossMaxHP = nil
end

-- -> kills (mobs), gold (mobs ou boss), bossKilled, enemyAvant   [muté]
-- Mobs : le surplus passe au suivant (au plus MOB.maxKillsPerHit kills). Le surplus s'arrête
-- aussi en atteignant le 100e mob si settings.autoBoss (c'est Core qui lance le boss).
-- Boss : pas de surplus ; tué = zone suivante.
-- V4 : eff optionnel (or des mobs × eff.mobGoldMult).
function Econ.DamageEnemy(db, amount, eff)
    eff = E(db, eff)
    local goldMult = num(eff.mobGoldMult, 1)
    local before = Econ.CurrentEnemy(db, eff)
    amount = num(amount, 0)
    if amount <= 0 then return 0, 0, false, before end
    if before.mythic then return Econ._DamageMythic(db, amount, eff, before) end   -- V5

    if before.kind == "boss" then
        local hp = before.hp - amount
        if hp > 0 then
            db.enemyHP = hp
            return 0, 0, false, before
        end
        db.zone = before.zone + 1
        db.mobKills = 0
        db.fighting = "mob"
        db.enemyHP = nil
        db.bossMaxHP = nil
        db.bossKills = num(db.bossKills, 0) + 1
        db.counters = db.counters or {}
        db.counters.bossKillsTotal = num(db.counters.bossKillsTotal, 0) + 1
        if num(db.counters.maxZone, 0) < db.zone then db.counters.maxZone = db.zone end   -- V5
        if num(db.counters.cycleMaxZone, 0) < db.zone then db.counters.cycleMaxZone = db.zone end   -- V7.1
        Econ.AddGold(db, before.reward)
        return 0, before.reward, true, before
    end

    local size = ZoneSize()
    local maxKills = num((D().MOB or EMPTY).maxKillsPerHit, 10)
    local autoBoss = not (db.settings and db.settings.autoBoss == false)
    local kills, gold = 0, 0
    local hp = before.hp
    while true do
        if amount < hp then
            db.enemyHP = hp - amount
            break
        end
        amount = amount - hp
        gold = gold + Econ.MobGold(MobLevel(db), Econ.NGLevel(db)) * goldMult
        kills = kills + 1
        local k = floor(num(db.mobKills, 0))
        local reached = k < size and k + 1 >= size
        if k < size then db.mobKills = k + 1 end   -- bloqué à ZONE_SIZE (farm après un échec)
        db.enemyHP = nil
        if kills >= maxKills or (reached and autoBoss) or amount <= 0 then break end
        hp = Econ.MobHP(MobLevel(db), Econ.NGLevel(db))
    end
    db.counters = db.counters or {}
    db.counters.mobKills = num(db.counters.mobKills, 0) + kills
    Econ.AddGold(db, gold, "mobGold")
    return kills, gold, false, before
end

-- Compatibilité V1/V2 : boss de la zone courante -> def, tier, PV max, récompense
function Econ.CurrentBoss(db)
    local zone = ZoneOf(db)
    local _, bossDef, tier = Econ.ZoneInfo(zone)
    return bossDef, tier, Econ.BossHP(zone, Econ.NGLevel(db)), Econ.BossGold(zone, Econ.NGLevel(db))
end

-- V5.1 : noTotal (facultatif) = ne compte pas dans totalGold, donc pas dans les éclats (or mythique)
function Econ.AddGold(db, amount, statKey, noTotal)
    amount = num(amount, 0)
    if amount <= 0 then return end
    db.gold = num(db.gold, 0) + amount
    if not noTotal then db.totalGold = num(db.totalGold, 0) + amount end
    db.lifetimeGold = num(db.lifetimeGold, 0) + amount
    if statKey then
        db.stats = db.stats or {}
        db.stats[statKey] = num(db.stats[statKey], 0) + amount
    end
end

-- Compatibilité : dégâts à l'ennemi courant -> bossKilled, récompense du boss, bossDef
function Econ.DamageBoss(db, amount)
    local _, gold, bossKilled, before = Econ.DamageEnemy(db, amount)
    local _, bossDef = Econ.ZoneInfo(before.zone)
    return bossKilled, bossKilled and gold or 0, bossDef
end

-- Rend fraction × PV max au boss en cours (plafonné). Sans effet contre un mob.
function Econ.HealBoss(db, fraction)
    local run = db.mythic and db.mythic.run   -- V5 : boss mythique
    if run then
        if run.fighting ~= "boss" or run.enemyHP == nil then return end
        local maxHP = num(run.bossMaxHP, Econ.MythicBossHP(run.key, run.affixes, run.baseZone, run.ng))
        local hp = num(run.enemyHP, maxHP) + maxHP * num(fraction, 0)
        if hp >= maxHP then run.enemyHP = nil else run.enemyHP = hp end
        return
    end
    if db.fighting ~= "boss" or db.enemyHP == nil then return end
    local maxHP = num(db.bossMaxHP, Econ.BossHP(ZoneOf(db), Econ.NGLevel(db)))
    local hp = num(db.enemyHP, maxHP) + maxHP * num(fraction, 0)
    if hp >= maxHP then db.enemyHP = nil else db.enemyHP = hp end
end

-- dégâts = gained × eff.bossMult
-- -> gained, bossKilled, bossReward, bossDef, mobKills
function Econ.Tick(db, dt, mult, eff)
    eff = E(db, eff)
    local gained = Econ.GPS(db, mult, eff) * num(dt, 0)
    if gained < 0 then gained = 0 end
    Econ.AddGold(db, gained)
    if Econ.IsBossStage(db) then   -- V6 : la production ne blesse pas le boss (or passif seulement)
        local _, bossDef = Econ.ZoneInfo(ZoneOf(db))
        return gained, false, 0, bossDef, 0
    end
    local kills, gold, bossKilled, before = Econ.DamageEnemy(db, gained * num(eff.bossMult, 1), eff)
    local _, bossDef = Econ.ZoneInfo(before.zone)
    return gained, bossKilled, bossKilled and gold or 0, bossDef, kills
end

-- critMult (défaut 1) multiplie la valeur et donc les dégâts
-- -> value, bossKilled, bossReward, bossDef, mobKills
function Econ.Click(db, mult, eff, critMult)
    eff = E(db, eff)
    local value = Econ.ClickValue(db, mult, eff) * num(critMult, 1)
    db.clicks = num(db.clicks, 0) + 1
    Econ.AddGold(db, value, "clickGold")
    if Econ.IsBossStage(db) then   -- V6 : un clic (autoclic, point faible des mobs) ne blesse pas le boss
        local _, bossDef = Econ.ZoneInfo(ZoneOf(db))
        return value, false, 0, bossDef, 0
    end
    local dmg = value * D().CLICK.bossMult * num(eff.bossMult, 1)
    local kills, gold, bossKilled, before = Econ.DamageEnemy(db, dmg, eff)
    local _, bossDef = Econ.ZoneInfo(before.zone)
    return value, bossKilled, bossKilled and gold or 0, bossDef, kills
end

---------------------------------------------------------------------------
-- Conditions (req des upgrades, unlock des sorts)
---------------------------------------------------------------------------
-- req : nil | {building=id, count=n} | {bossKillsTotal=n} | {clicks=n} | {lifetimeGold=n}
-- (plusieurs clés dans la même table = toutes requises)
function Econ.ReqMet(db, req)
    if type(req) ~= "table" then return true end
    if req.building and owned(db, req.building) < num(req.count, 1) then return false end
    if req.bossKillsTotal and counter(db, "bossKillsTotal") < req.bossKillsTotal then return false end
    if req.clicks and num(db.clicks, 0) < req.clicks then return false end
    if req.lifetimeGold and num(db.lifetimeGold, 0) < req.lifetimeGold then return false end
    return true
end

---------------------------------------------------------------------------
-- Boutique d'améliorations
---------------------------------------------------------------------------
function Econ.UpgradeState(db, id)
    local def = Econ.UpgradeDef(id)
    if not def then return "locked" end
    if db.upgrades and db.upgrades[id] then return "owned" end
    if Econ.ReqMet(db, def.req) then return "available" end
    return "locked"
end

function Econ.BuyUpgrade(db, id)
    if Econ.UpgradeState(db, id) ~= "available" then return false end
    local cost = num(Econ.UpgradeDef(id).cost, 0)
    if num(db.gold, 0) < cost then return false end
    db.gold = num(db.gold, 0) - cost
    db.upgrades = db.upgrades or {}
    db.upgrades[id] = true
    return true
end

---------------------------------------------------------------------------
-- Talents (éclats de prestige)
---------------------------------------------------------------------------
function Econ.AvailableShards(db)
    local n = num(db.shards, 0) - num(db.shardsSpent, 0)
    if n < 0 then n = 0 end
    return n
end

local function rankOf(db, id)
    return num(db.talents and db.talents[id], 0)
end

function Econ.CanLearnTalent(db, id)
    local def = Econ.TalentDef(id)
    if not def then return false, L["Talent inconnu."] end
    if rankOf(db, id) >= num(def.maxRank, 1) then return false, L["Rang maximum atteint."] end
    local req = def.req
    if type(req) == "table" and req.talent and rankOf(db, req.talent) < num(req.rank, 1) then
        local rdef = Econ.TalentDef(req.talent)
        return false, L["Requiert %s (rang %d)."]:format(rdef and rdef.name or req.talent, num(req.rank, 1))
    end
    if Econ.AvailableShards(db) < num(def.cost, 1) then return false, L["Pas assez d'Éclats des Titans."] end
    return true
end

function Econ.LearnTalent(db, id)
    if not Econ.CanLearnTalent(db, id) then return false end
    local def = Econ.TalentDef(id)
    db.talents = db.talents or {}
    db.talents[id] = rankOf(db, id) + 1
    db.shardsSpent = num(db.shardsSpent, 0) + num(def.cost, 1)
    return true
end

-- -> nombre d'éclats remboursés
-- V5 : ne rembourse que les rangs de talents (le Parangon, payé aussi en éclats, n'est pas remboursé)
function Econ.RespecTalents(db)
    local refunded = 0
    for id, rank in pairs(db.talents or EMPTY) do
        local def = Econ.TalentDef(id)
        refunded = refunded + num(rank, 0) * num(def and def.cost, 1)
    end
    local spent = num(db.shardsSpent, 0)
    if refunded > spent then refunded = spent end
    db.talents = {}
    db.shardsSpent = spent - refunded
    return refunded
end

---------------------------------------------------------------------------
-- Sorts, statistiques, hauts faits, rares
---------------------------------------------------------------------------
function Econ.SpellUnlocked(db, id)
    local def = Econ.SpellDef(id)
    if not def then return false end
    return Econ.ReqMet(db, def.unlock)
end

local DB_STAT = { clicks = true, lifetimeGold = true, prestiges = true }
local COUNTER_STAT = { raresCaught = true, weakHits = true, interrupts = true, spellsCast = true,
    itemsLooted = true, bossKillsTotal = true, mobKills = true }
local GOLD_STAT = { taxiGold = true, mountGold = true, queueGold = true, offlineGold = true,
    mobGold = true, clickGold = true, mythicGold = true, craftGold = true, fishGold = true }   -- + V7 : craft, pêche

function Econ.Stat(db, key)
    if type(key) ~= "string" then return 0 end
    if DB_STAT[key] then return num(db[key], 0) end
    if COUNTER_STAT[key] then return counter(db, key) end
    if GOLD_STAT[key] then return num(db.stats and db.stats[key], 0) end
    if key == "upgrades" then
        local n = 0
        for _, has in pairs(db.upgrades or EMPTY) do if has then n = n + 1 end end
        return n
    end
    if key == "talents" then
        local n = 0
        for _, rank in pairs(db.talents or EMPTY) do n = n + num(rank, 0) end
        return n
    end
    local bid = key:match("^building:(.+)$")
    if bid then return owned(db, bid) end
    return 0
end

-- -> { id, ... } obtenus par cet appel
function Econ.CheckAchievements(db)
    local new = {}
    db.achievements = db.achievements or {}
    for _, def in ipairs(list("ACHIEVEMENTS")) do
        if not db.achievements[def.id] and Econ.Stat(db, def.stat) >= num(def.value, huge) then
            db.achievements[def.id] = true
            new[#new + 1] = def.id
        end
    end
    return new
end

-- max(min, gpsSeconds × GPS) × eff.rareReward
function Econ.RareGold(db, reward, mult, eff)
    eff = E(db, eff)
    reward = reward or EMPTY
    local g = num(reward.gpsSeconds, 0) * Econ.GPS(db, mult, eff)
    local floorGold = num(reward.min, 0)
    if g < floorGold then g = floorGold end
    -- V7.2 : × min(1, zone / RARE.goldRampZones) (zone normale : db.zone n'est pas touchée pendant une clé)
    local ramp = (D().RARE or EMPTY).goldRampZones
    if type(ramp) == "number" and ramp > 0 then
        local f = num(db.zone, 1) / ramp
        if f < 1 then g = g * f end
    end
    return g * num(eff.rareReward, 1)
end

---------------------------------------------------------------------------
-- Hors-ligne et prestige
---------------------------------------------------------------------------
-- NE MUTE PAS db : c'est Core qui applique le gain.
function Econ.OfflineGain(db, seconds, eff)
    eff = E(db, eff)
    local capHours = num(db.settings and db.settings.offlineCapHours, 8) + num(eff.offlineCapHours, 0)
    local rate = num(D().OFFLINE and D().OFFLINE.rate, 0) + num(eff.offlineRate, 0)
    local secs = num(seconds, 0)
    if secs > capHours * 3600 then secs = capHours * 3600 end
    if secs < 0 then secs = 0 end
    return secs * Econ.GPS(db, 1, eff) * rate, secs
end

-- V5 : × eff.shardsMult (eff optionnel), seulement si la formule de base donne au moins 1 éclat.
-- Formule de base :
--   PRESTIGE.logMult présent : floor(logMult × max(0, log10(totalGold / logMinGold)) ^ logExp)
--     (logExp défaut 1, logMinGold défaut minGold) : l'or cumulé est exponentiel par zone, la racine
--     carrée faisait s'emballer les éclats sur plusieurs parties.
--   sinon (ancienne formule) : floor(sqrt(totalGold / minGold))
function Econ.PrestigeShards(db, eff)
    local P = D().PRESTIGE
    local total = num(db.totalGold, 0)
    if total <= 0 then return 0 end
    local base
    if P.logMult then
        local ratio = total / num(P.logMinGold, P.minGold)
        if ratio <= 1 then return 0 end
        local lg = math.log(ratio) / math.log(10)   -- pas de math.log10 garanti en Lua 5.1
        base = floor(num(P.logMult, 1) * lg ^ num(P.logExp, 1) + 1e-9)
    else
        base = floor(sqrt(total / P.minGold))
    end
    if base <= 0 then return 0 end
    return floor(base * num(E(db, eff).shardsMult, 1) * Econ.NGShardMult(db))
end

-- V7 : NG.shardBonus facultatif = +x éclats (fraction) par niveau NG du cycle en cours
function Econ.NGShardMult(db)
    return 1 + num(NG().shardBonus, 0) * Econ.NGLevel(db)
end

-- V5.1 : or cumulé (totalGold) nécessaire pour le 1er éclat, avec la formule active (log ou racine)
-- et eff.shardsMult. Arrondi au supérieur : PrestigeShards(seuil) ≥ 1 malgré les arrondis du logarithme.
function Econ.PrestigeThreshold(db, eff)
    local P = D().PRESTIGE
    local mult = num(E(db, eff).shardsMult, 1) * Econ.NGShardMult(db)
    local b = 1                                  -- base nécessaire pour floor(base × mult) ≥ 1
    if mult > 0 and mult < 1 then b = math.ceil(1 / mult - 1e-9) end
    if P.logMult then
        local lg = (b / num(P.logMult, 1)) ^ (1 / num(P.logExp, 1))
        return math.ceil(num(P.logMinGold, P.minGold) * 10 ^ lg)
    end
    return math.ceil(P.minGold * b * b)
end

-- Garde : talents, shards*, items, equipped, achievements, counters, stats, lifetimeGold.
-- V5 : eff optionnel (effets AVANT le reset) : shardsMult, keepUpgrades, startZone, startGold.
-- Refusé pendant une course mythique.
function Econ.Prestige(db, eff)
    if db.mythic and db.mythic.run then return 0 end
    eff = E(db, eff)
    local gained = Econ.PrestigeShards(db, eff)
    if gained <= 0 then return 0 end
    Econ.ResetRun(db, eff)
    db.shards = num(db.shards, 0) + gained
    db.prestiges = num(db.prestiges, 0) + 1
    return gained
end

---------------------------------------------------------------------------
-- V5 : Parangon, Ascension, reliques, mythiques, collections, achat auto
---------------------------------------------------------------------------
function Econ.ParagonDef(id) return find("PARAGON", id) end
function Econ.RelicDef(id) return find("RELICS", id) end
function Econ.DungeonDef(id) return find("DUNGEONS", id) end
function Econ.AffixDef(id) return find("AFFIXES", id) end

-- tous les TALENTS au rang max (faux s'il n'y a aucun talent)
function Econ.TalentsMaxed(db)
    local talents = list("TALENTS")
    if #talents == 0 then return false end
    for _, def in ipairs(talents) do
        if num(db.talents and db.talents[def.id], 0) < num(def.maxRank, 1) then return false end
    end
    return true
end

-- Parangon ---------------------------------------------------------------
-- coût du rang r (r à partir de 0) = ceil(baseCost × costGrowth^r)
function Econ.ParagonCost(id, rank)
    local def = Econ.ParagonDef(id)
    if not def then return huge end
    return math.ceil(num(def.baseCost, 1) * num(def.costGrowth, 1) ^ num(rank, 0) - 1e-9)
end

function Econ.ParagonRanks(db)
    local n = 0
    for _, r in pairs(db.paragon or EMPTY) do n = n + num(r, 0) end
    return n
end

function Econ.LearnParagon(db, id)
    local def = Econ.ParagonDef(id)
    if not def then return false, L["Nœud de Parangon inconnu."] end
    if not Econ.TalentsMaxed(db) then return false, L["Termine l'arbre de talents pour débloquer le Parangon."] end
    local rank = num(db.paragon and db.paragon[id], 0)
    local cost = Econ.ParagonCost(id, rank)
    if Econ.AvailableShards(db) < cost then return false, L["Pas assez d'Éclats des Titans."] end
    db.paragon = db.paragon or {}
    db.paragon[id] = rank + 1
    db.shardsSpent = num(db.shardsSpent, 0) + cost
    return true
end

-- Remise à zéro d'une partie (prestige et Ascension) ------------------------
-- Avec eff (effets AVANT le reset) : keepUpgrades garde la boutique, startZone fait repartir à la
-- zone 1 + n, startGold donne s × la production d'avant le reset, plafonnée à PRESTIGE.minGold.
-- L'or de départ ne compte pas dans totalGold / lifetimeGold.
local function ResetRun(db, eff)
    local gpsBefore = Econ.GPS(db, 1, eff)
    db.gold = 0
    db.totalGold = 0
    db.buildings = {}
    if not eff.keepUpgrades then db.upgrades = {} end
    db.bossIndex = 1          -- inutilisés depuis la V3, remis à zéro par propreté
    db.bossHP = nil
    db.bossKills = 0
    local z = 1 + floor(num(eff.startZone, 0))
    if z < 1 then z = 1 end
    db.zone = z
    db.mobKills = 0
    db.fighting = "mob"
    db.enemyHP = nil
    db.counters = db.counters or {}
    if num(db.counters.maxZone, 0) < z then db.counters.maxZone = z end
    db.counters.cycleMaxZone = z > 1 and z or 0   -- V7.1 : nouveau cycle (prestige, Ascension)
    db.bossMaxHP = nil
    db.personal = {}   -- V7 : améliorations « Personnage » remises à zéro, comme les bâtiments
    local startGold = num(eff.startGoldSeconds, 0) * gpsBefore
    local cap = num((D().PRESTIGE or EMPTY).minGold, huge)
    if startGold > cap then startGold = cap end
    if startGold > 0 then db.gold = startGold end
end
Econ.ResetRun = ResetRun

-- Ascension --------------------------------------------------------------
function Econ.CanAscend(db)
    local A = D().ASCENSION or EMPTY
    if db.mythic and db.mythic.run then return false, L["Termine d'abord ta clé mythique."] end
    if num(db.shards, 0) >= num(A.minShards, 60) or Econ.TalentsMaxed(db) then return true end
    return false, L["Il faut %d Éclats des Titans ou l'arbre de talents complet."]:format(num(A.minShards, 60))
end

-- floor((shards / shardDiv) ^ exp) × eff.relicsMult (arrondi à l'inférieur)
function Econ.AscensionRelics(db, eff)
    eff = E(db, eff)
    local A = D().ASCENSION or EMPTY
    local base = floor((num(db.shards, 0) / num(A.shardDiv, 10)) ^ num(A.exp, 0.6))
    return floor(base * num(eff.relicsMult, 1))
end

-- prestige complet + talents, éclats et parangon remis à zéro. Garde reliques, arbre des reliques,
-- hauts faits, collections, mythique, objets, compteurs et stats.
function Econ.Ascend(db, eff)
    if not Econ.CanAscend(db) then return 0 end
    eff = E(db, eff)
    local gained = Econ.AscensionRelics(db, eff)
    ResetRun(db, eff)
    db.talents = {}
    db.shards = 0
    db.shardsSpent = 0
    db.paragon = {}
    db.ngBaseAtAscension = num(db.prestiges, 0)   -- V7 : NG+0 après l'Ascension
    db.relics = num(db.relics, 0) + gained
    db.ascensions = num(db.ascensions, 0) + 1
    return gained
end

-- Reliques (même format que les talents, payées en relics - relicsSpent) ---------
function Econ.AvailableRelics(db)
    local n = num(db.relics, 0) - num(db.relicsSpent, 0)
    if n < 0 then n = 0 end
    return n
end

function Econ.RelicCost(id, rank)
    local def = Econ.RelicDef(id)
    if not def then return huge end
    return num(def.cost, 1)
end

function Econ.CanLearnRelic(db, id)
    local def = Econ.RelicDef(id)
    if not def then return false, L["Relique inconnue."] end
    local rank = num(db.relicTree and db.relicTree[id], 0)
    if rank >= num(def.maxRank, 1) then return false, L["Rang maximum atteint."] end
    local req = def.req
    local reqId = type(req) == "table" and (req.relic or req.talent)
    if reqId and num(db.relicTree and db.relicTree[reqId], 0) < num(req.rank, 1) then
        local rdef = Econ.RelicDef(reqId)
        return false, L["Requiert %s (rang %d)."]:format(rdef and rdef.name or reqId, num(req.rank, 1))
    end
    if Econ.AvailableRelics(db) < Econ.RelicCost(id, rank) then return false, L["Pas assez de Reliques des Titans."] end
    return true
end

function Econ.LearnRelic(db, id)
    if not Econ.CanLearnRelic(db, id) then return false end
    local rank = num(db.relicTree and db.relicTree[id], 0)
    db.relicTree = db.relicTree or {}
    db.relicsSpent = num(db.relicsSpent, 0) + Econ.RelicCost(id, rank)
    db.relicTree[id] = rank + 1
    return true
end

-- Mythiques --------------------------------------------------------------
local function M() return D().MYTHIC or EMPTY end

function Econ.MythicUnlocked(db)
    return num(db.counters and db.counters.maxZone, 0) >= num(M().unlockZone, 20)
end

-- nombre d'affixes = nombre de seuils de affixAt ≤ clé ; rotation hebdomadaire déterministe :
-- affixes consécutifs de la liste à partir de l'indice weekIndex (tous différents).
function Econ.MythicAffixes(key, weekIndex)
    local all = list("AFFIXES")
    local count = 0
    for _, t in ipairs(M().affixAt or EMPTY) do
        if num(key, 0) >= t then count = count + 1 end
    end
    if count > #all then count = #all end
    local out = {}
    local start = floor(num(weekIndex, 0)) % math.max(1, #all)
    for j = 0, count - 1 do
        out[#out + 1] = all[(start + j) % #all + 1]
    end
    return out
end

-- produit (ou somme) d'un champ des affixes ; les éléments peuvent être des defs ou des ids
local function AffixList(affixes)
    local out = {}
    for _, a in ipairs(affixes or EMPTY) do
        local def = type(a) == "table" and a or Econ.AffixDef(a)
        if def then out[#out + 1] = def end
    end
    return out
end

function Econ.AffixMult(affixes, field)
    local m = 1
    for _, a in ipairs(AffixList(affixes)) do m = m * num(a[field], 1) end
    return m
end

function Econ.AffixAdd(affixes, field)
    local s = 0
    for _, a in ipairs(AffixList(affixes)) do s = s + num(a[field], 0) end
    return s
end

-- V6 : zone de base des PV mythiques = MYTHIC.baseZone, ou max(baseZone, floor(cycleMaxZone × baseFromMaxZone))
-- si MYTHIC.baseFromMaxZone est présent. Figée dans run.baseZone au lancement d'une course.
-- V7.1 : cycleMaxZone (record du cycle en cours, remis à 0 au prestige et à l'Ascension) au lieu de maxZone
-- (record à vie) : chaque NG plafonne plus bas, la base ne doit pas suivre l'ancien record.
-- Le déblocage (Econ.MythicUnlocked) reste sur maxZone : une fois débloqué, c'est pour toujours.
function Econ.MythicBaseZone(db)
    local base = num(M().baseZone, 20)
    local frac = M().baseFromMaxZone
    if frac and db then
        local dyn = floor(num(db.counters and db.counters.cycleMaxZone, 0) * num(frac, 0))
        if dyn > base then base = dyn end
    end
    return base
end

local function MythicBaseHP(key, baseZone, ng)
    local base = Econ.MobHP((num(baseZone, num(M().baseZone, 20)) - 1) * ZoneSize(), nil, true)   -- sans NG.hpMult ni earlyMult
    local over = num(key, 2) - num(M().minKey, 2)
    if over < 0 then over = 0 end
    return base * num(M().hpPerLevel, 1.25) ^ over * Econ.NGMythicMult(ng)   -- V7 : × NG.mythicHpMult ^ ng
end

-- baseZone (facultatif, V6) : zone de base (Econ.MythicBaseZone / run.baseZone), défaut MYTHIC.baseZone
-- ng (facultatif, V7) : niveau NG+ (run.ng pendant une course)
function Econ.MythicMobHP(key, affixes, baseZone, ng)
    return MythicBaseHP(key, baseZone, ng) * Econ.AffixMult(affixes, "mobHpMult")
end

function Econ.MythicBossHP(key, affixes, baseZone, ng)
    return MythicBaseHP(key, baseZone, ng) * num(M().bossHpMult, 8) * Econ.AffixMult(affixes, "bossHpMult")
end

function Econ.MythicTimer(key, affixes, eff)
    local t = num(M().timer, 180) * Econ.AffixMult(affixes, "timerMult") + num(eff and eff.mythicTimer, 0)
    if t < 10 then t = 10 end
    return t
end

-- -> keyDelta, rewards { gold, items, tier, rarityMin (nil si hors délai), timed }   (pur)
-- Dans les temps : + levels du premier palier de `upgrade` tel que elapsed ≤ ratio × timer.
-- Hors délai : − failLevels (jamais sous minKey), or réduit de moitié, pas d'objet.
-- V5.1 : or = min(gpsSeconds + perLevel × (clé − 2) × gpsSeconds, maxGpsSeconds) × GPS × eff.mythicReward
--        (défauts 120 / 0,05 / 240) ; objets : 1, ou 2 à partir de bonusItemAt (10) ;
--        tier = floor(clé × itemTierPerKey (0,5)).
function Econ.MythicResult(db, key, elapsed, timer, eff)
    eff = E(db, eff)
    local my = M()
    key = num(key, 2)
    local timed = num(elapsed, huge) <= num(timer, 0)
    local delta = 0
    if timed then
        local ups = {}
        for _, u in ipairs(my.upgrade or EMPTY) do ups[#ups + 1] = u end
        table.sort(ups, function(a, b) return num(a.ratio, 1) < num(b.ratio, 1) end)
        for _, u in ipairs(ups) do
            if elapsed <= num(u.ratio, 1) * timer then delta = num(u.levels, 1) break end
        end
        if delta == 0 then delta = 1 end
    else
        local minKey = num(my.minKey, 2)
        delta = -num(my.failLevels, 1)
        if key + delta < minKey then delta = minKey - key end
        if delta > 0 then delta = 0 end
    end
    local R = my.reward or EMPTY
    local over = key - 2
    if over < 0 then over = 0 end
    local base = num(R.gpsSeconds, 120)
    local secs = base + num(R.perLevel, 0.05) * over * base
    local cap = num(R.maxGpsSeconds, 240)
    if secs > cap then secs = cap end
    local gold = secs * Econ.GPS(db, 1, eff) * num(eff.mythicReward, 1)
    local items = key >= num(R.bonusItemAt, 10) and 2 or 1
    local tier = floor(key * num(R.itemTierPerKey, 0.5))
    local rarityMin
    if timed then
        local bestAt = -huge
        for at, r in pairs(R.rarityMinAt or EMPTY) do
            if key >= at and at > bestAt then bestAt, rarityMin = at, r end
        end
        rarityMin = rarityMin or 2
    else
        gold = gold * 0.5
        items = 0
    end
    return delta, { gold = gold, items = items, tier = tier, rarityMin = rarityMin, timed = timed }
end

-- Course : db.mythic.run = { key, dungeon, affixes = {ids}, mobsDone, mobsTotal, fighting, enemyHP,
--          timer, done, saved = {zone, mobKills, fighting, enemyHP} }   (la progression normale est en pause)
-- test (facultatif) : course d'essai, sans effet durable (voir EndMythic / AbandonMythic)
function Econ.StartMythic(db, dungeonId, affixIds, timer, test)
    db.mythic = db.mythic or {}
    local run = {
        key = num(db.mythic.key, num(M().minKey, 2)), dungeon = dungeonId, affixes = affixIds or {},
        mobsDone = 0, mobsTotal = num(M().mobs, 40), fighting = "mob", enemyHP = nil,
        timer = timer, done = false, test = test and true or nil, baseZone = Econ.MythicBaseZone(db), ng = Econ.NGLevel(db),
        saved = { zone = db.zone, mobKills = db.mobKills, fighting = db.fighting, enemyHP = db.enemyHP },
    }
    db.mythic.run = run
    return run
end

local function RestoreRun(db, run)
    local s = run.saved or EMPTY
    db.zone = s.zone or db.zone
    db.mobKills = s.mobKills or db.mobKills
    db.fighting = s.fighting or db.fighting
    db.enemyHP = s.enemyHP
    db.mythic.run = nil
end

-- fin de course (boss tué) : clé, record, compteurs, or ; restaure la progression normale
-- -> keyDelta, rewards, run
function Econ.EndMythic(db, elapsed, eff)
    local run = db.mythic and db.mythic.run
    if not run then return 0, nil, nil end
    eff = E(db, eff)
    local delta, rewards = Econ.MythicResult(db, run.key, elapsed, run.timer or Econ.MythicTimer(run.key, run.affixes, eff), eff)
    if run.test then   -- course d'essai : clé, record et compteurs inchangés, aucune récompense
        RestoreRun(db, run)
        return 0, { gold = 0, items = 0, tier = rewards.tier, timed = rewards.timed, test = true,
            label = L["Course d'essai"] }, run
    end
    local my = db.mythic
    my.runs = num(my.runs, 0) + 1
    if rewards.timed then
        my.timed = num(my.timed, 0) + 1
        if run.key > num(my.best, 0) then my.best = run.key end   -- best = plus haute clé finie dans les temps
    end
    my.key = run.key + delta
    RestoreRun(db, run)
    Econ.AddGold(db, rewards.gold, "mythicGold", true)   -- V5.1 : hors totalGold (pas d'éclats)
    return delta, rewards, run
end

-- abandon (ou relog) : clé − 1 (jamais sous minKey), pas de récompense
function Econ.AbandonMythic(db)
    local run = db.mythic and db.mythic.run
    if not run then return false end
    if run.test then RestoreRun(db, run) return true end   -- course d'essai : rien ne change
    local minKey = num(M().minKey, 2)
    local key = run.key - 1
    if key < minKey then key = minKey end
    db.mythic.key = key
    db.mythic.runs = num(db.mythic.runs, 0) + 1
    RestoreRun(db, run)
    return true
end

local function RunAffixes(db)
    local run = db.mythic and db.mythic.run
    return run and run.affixes or EMPTY
end
Econ.RunAffixes = RunAffixes

-- ennemi courant d'une course (appelé par CurrentEnemy)
local function MythicEnemy(db, eff)
    local run = db.mythic.run
    local dungeon = Econ.DungeonDef(run.dungeon) or EMPTY
    local e = { zone = ZoneOf(db), tier = 0, mythic = true, dungeonDef = dungeon, level = run.key }
    if run.fighting == "boss" then
        local b = dungeon.boss or EMPTY
        e.kind, e.def = "boss", b
        e.name, e.icon = b.name or "Boss", b.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
        local normalHP = Econ.MythicBossHP(run.key, run.affixes, run.baseZone, run.ng)
        e.maxHP = num(run.bossMaxHP, normalHP)   -- V7.2 : figé à l'arrivée du boss (Core)
        e.hpFloor = e.maxHP > normalHP
        e.reward = 0
    else
        local mobs = type(dungeon.mobs) == "table" and dungeon.mobs or EMPTY
        local pick = #mobs > 0 and mobs[run.mobsDone % #mobs + 1] or EMPTY
        e.kind, e.def = "mob", pick
        e.name = pick.name or L["Monstre"]
        e.icon = pick.icon or "Interface\\Icons\\INV_Misc_QuestionMark"
        e.maxHP = Econ.MythicMobHP(run.key, run.affixes, run.baseZone, run.ng)
        e.reward = e.maxHP * num((D().MOB or EMPTY).goldFactor, 0.1) * num(eff.mobGoldMult, 1)
            * Econ.AffixMult(run.affixes, "goldMult") * num(M().mobGoldMult, 1)   -- V5.1 : MYTHIC.mobGoldMult
    end
    e.hp = num(run.enemyHP, e.maxHP)
    return e
end

-- dégâts en course : surplus entre mobs (maxKillsPerHit), puis boss au dernier mob ; boss tué -> run.done
local function DamageMythic(db, amount, eff, before)
    local run = db.mythic.run
    if run.done then return 0, 0, false, before end
    if before.kind == "boss" then
        local hp = before.hp - amount
        if hp > 0 then run.enemyHP = hp else run.enemyHP, run.done = nil, true end
        return 0, 0, false, before
    end
    local maxKills = num((D().MOB or EMPTY).maxKillsPerHit, 10)
    local kills, gold = 0, 0
    local hp = before.hp
    while true do
        if amount < hp then
            run.enemyHP = hp - amount
            break
        end
        amount = amount - hp
        gold = gold + before.reward
        kills = kills + 1
        run.mobsDone = run.mobsDone + 1
        run.enemyHP = nil
        if run.mobsDone >= run.mobsTotal then
            run.fighting = "boss"   -- le surplus ne passe pas au boss
            break
        end
        if kills >= maxKills or amount <= 0 then break end
        hp = Econ.MythicMobHP(run.key, run.affixes, run.baseZone, run.ng)   -- mob suivant : PV pleins
    end
    if run.test then return kills, 0, false, before end   -- course d'essai : ni or ni compteur (aucun effet durable)
    db.counters = db.counters or {}
    db.counters.mobKills = num(db.counters.mobKills, 0) + kills
    Econ.AddGold(db, gold, "mobGold")
    return kills, gold, false, before
end
Econ._DamageMythic = DamageMythic
Econ._MythicEnemy = MythicEnemy

-- Collections ------------------------------------------------------------
local COLLECTION_KINDS = { "mounts", "pets", "titles" }
Econ.COLLECTION_KINDS = COLLECTION_KINDS

function Econ.CollectionDef(kind, id)
    local c = D().COLLECTIONS
    if type(c) ~= "table" or type(c[kind]) ~= "table" then return nil end
    for _, def in ipairs(c[kind]) do
        if def.id == id then return def end
    end
    return nil
end

local function SourceMet(db, src, ctx, rng)
    if type(src) ~= "table" then return false end
    local t = src.type
    if t == "rare" or t == "boss" then
        local wantId = t == "rare" and src.rareId or src.bossId
        if ctx.event ~= t or ctx.id ~= wantId then return false end
        return rng() < num(src.chance, 1)
    elseif t == "achievement" then
        return db.achievements ~= nil and db.achievements[src.id] == true
    elseif t == "mythic" then
        return num(db.mythic and db.mythic.best, 0) >= num(src.level, huge)
    elseif t == "zone" then
        return num(db.counters and db.counters.maxZone, 0) >= num(src.zone, huge)
    elseif t == "ascension" then
        return num(db.ascensions, 0) >= num(src.count, huge)
    elseif t == "prestige" then
        return num(db.prestiges, 0) >= num(src.count, huge)
    elseif t == "paragon" then
        return Econ.ParagonRanks(db) >= num(src.ranks, huge)
    end
    return false
end

-- ctx = { event = "rare"|"boss"|"check"|..., id = ..., rng = fn } ; les sources d'état (haut fait,
-- zone, mythique, prestige, ascension, parangon) sont vérifiées à chaque appel, les sources à chance
-- seulement sur l'événement correspondant. -> { {kind, def}, ... } nouvellement débloqués [muté]
function Econ.CheckCollections(db, ctx)
    ctx = ctx or EMPTY
    local rng = ctx.rng or math.random
    local new = {}
    local c = D().COLLECTIONS
    if type(c) ~= "table" then return new end
    db.collection = db.collection or {}
    for _, kind in ipairs(COLLECTION_KINDS) do
        db.collection[kind] = db.collection[kind] or {}
        local owned = db.collection[kind]
        for _, def in ipairs(c[kind] or EMPTY) do
            if not owned[def.id] and SourceMet(db, def.source, ctx, rng) then
                owned[def.id] = true
                new[#new + 1] = { kind = kind, def = def }
            end
        end
    end
    return new
end

-- Achat auto -------------------------------------------------------------
-- -> id du bâtiment au meilleur rapport (gain de production / coût), et ce coût ; nil si aucun
function Econ.BestBuilding(db, eff)
    eff = E(db, eff)
    db.buildings = db.buildings or {}
    local bestId, bestRatio, bestCost
    local cap = Econ.BuildingCap(db, eff)   -- V7 : les bâtiments au plafond sont ignorés
    for _, def in ipairs(list("BUILDINGS")) do
        local id = def.id
        local have = owned(db, id)
        local cost = Econ.BuildingCost(id, have)
        if cost > 0 and cost < huge and have < cap then
            local before = Econ.BaseGPS(db, eff)
            db.buildings[id] = have + 1
            local after = Econ.BaseGPS(db, eff)
            db.buildings[id] = have > 0 and have or nil
            local ratio = (after - before) / cost
            if not bestRatio or ratio > bestRatio then bestId, bestRatio, bestCost = id, ratio, cost end
        end
    end
    return bestId, bestCost
end

-- Conseils (0.9) -----------------------------------------------------------
-- BestBuilding répond « quel est le prochain exemplaire le plus rentable » (achat auto) : en partie avancée c'est
-- toujours un petit bâtiment à +0,1 %. Ici : que rapporterait l'OR EN POCHE, dépensé d'un seul type d'achat ?
-- Ne modifie jamais db (les essais se font sur une copie superficielle).
local function With(db, key, value) return setmetatable({ [key] = value }, { __index = db }) end

local function CopyWith(t, id, value)
    local out = {}
    for k, v in pairs(t or EMPTY) do out[k] = v end
    if id ~= nil then out[id] = value end
    return out
end

-- nombre d'exemplaires achetables avec `gold`, et leur coût
local function BulkFor(def, have, room, gold)
    local n, total = 0, 0
    while n < room do
        local cost = floor(def.baseCost * def.growth ^ (have + n))
        if cost <= 0 or total + cost > gold then break end
        n, total = n + 1, total + cost
    end
    return n, total
end

-- dégâts de la garnison sur tout le chrono : la valeur même de AutoWinCheck (chrono et points faibles compris)
local function GarrisonDamage(db, mult, eff)
    local _, dmg = Econ.AutoWinCheck(db, mult, eff)
    return dmg
end

-- metric "gps" (production) ou "boss" (dégâts de la garnison contre le boss)
-- -> { kind = "building" | "personal" | "upgrades", id (nil si plusieurs améliorations), n, cost, mult } | nil
--    mult = valeur après l'achat / valeur actuelle (> 1 ; math.huge s'il n'y a encore aucune production)
function Econ.BestSpend(db, eff, metric)
    eff = E(db, eff)
    local gold = num(db.gold, 0)
    local value = metric == "boss" and GarrisonDamage or Econ.GPS
    local base = value(db, 1, eff)
    if gold <= 0 then return nil end
    local best
    local function Try(kind, id, n, cost, after)
        local m = base > 0 and after / base or (after > 0 and huge or 1)
        if m > 1 and (not best or m > best.mult) then best = { kind = kind, id = id, n = n, cost = cost, mult = m } end
    end

    local cap = Econ.BuildingCap(db, eff)
    for _, def in ipairs(list("BUILDINGS")) do
        local have = owned(db, def.id)
        local n, cost = BulkFor(def, have, cap - have, gold)
        if n > 0 then
            Try("building", def.id, n, cost, value(With(db, "buildings", CopyWith(db.buildings, def.id, have + n)), 1, eff))
        end
    end

    -- améliorations de boutique débloquées et abordables : les moins chères d'abord, jugées ensemble (un seul calcul d'effets)
    local avail = {}
    for _, def in ipairs(list("UPGRADES")) do
        if num(def.cost, 0) <= gold and Econ.UpgradeState(db, def.id) == "available" then avail[#avail + 1] = def end
    end
    if #avail > 0 then
        table.sort(avail, function(a, b)
            if num(a.cost, 0) ~= num(b.cost, 0) then return num(a.cost, 0) < num(b.cost, 0) end
            return a.id < b.id
        end)
        local ups, n, cost = CopyWith(db.upgrades), 0, 0
        for _, def in ipairs(avail) do
            if cost + num(def.cost, 0) > gold then break end
            cost, n, ups[def.id] = cost + num(def.cost, 0), n + 1, true
        end
        local db2 = With(db, "upgrades", ups)
        Try("upgrades", n == 1 and avail[1].id or nil, n, cost, value(db2, 1, Econ.Effects(db2)))
    end

    -- « Personnage » : seulement ce qui joue sur ces dégâts
    if metric == "boss" then
        for _, def in ipairs(list("PERSONAL")) do
            local t = def.effect and def.effect.type
            if t == "clickGps" or t == "click" or t == "weak" or t == "boss" then
                local have = Econ.PersonalLevel(db, def.id)
                local n, cost = BulkFor(def, have, num(def.maxLevel, huge) - have, gold)
                if n > 0 then
                    local db2 = With(db, "personal", CopyWith(db.personal, def.id, have + n))
                    Try("personal", def.id, n, cost, value(db2, 1, Econ.Effects(db2)))
                end
            end
        end
    end
    return best
end

---------------------------------------------------------------------------
-- Affichage des nombres (français : virgule décimale ; anglais (V8) : point décimal)
---------------------------------------------------------------------------
-- FR : K = mille, M = million, Md = milliard, B = billion (10^12), Bd = billiard (10^15)
-- EN : K = thousand, M = million, B = billion (10^9), T = trillion (10^12), Qa = quadrillion (10^15)
local SUFFIXES_FR = {
    { 1e3, "K" }, { 1e6, "M" }, { 1e9, "Md" }, { 1e12, "B" }, { 1e15, "Bd" },
}
local SUFFIXES_EN = {
    { 1e3, "K" }, { 1e6, "M" }, { 1e9, "B" }, { 1e12, "T" }, { 1e15, "Qa" },
}

local function comma(s)
    if ns.lang == "en" then return s end
    return (s:gsub("%.", ","))
end

-- 3 chiffres significatifs : "1,23" / "45,6" / "123"
local function sig3(v)
    if v < 9.995 then return format("%.2f", v) end
    if v < 99.95 then return format("%.1f", v) end
    return format("%.0f", v)
end

local function sci(n)
    local e = floor(math.log(n) / math.log(10))
    if 10 ^ (e + 1) <= n then e = e + 1 end   -- corrige les imprécisions du logarithme
    if 10 ^ e > n then e = e - 1 end
    local m = n / 10 ^ e
    if m >= 9.995 then e, m = e + 1, 1 end     -- "9,995" s'arrondirait en "10,00"
    return comma(format("%.2f", m)) .. "e" .. e
end

function Econ.Format(n)
    n = num(n, 0)
    if n < 0 then return "-" .. Econ.Format(-n) end
    if n == huge then return "inf" end
    if n < 1000 then
        -- petites valeurs non entières (ex. 0,5 or/s) : une décimale, tronquée
        if n < 10 then
            local t = floor(n * 10 + 1e-9) / 10
            if t ~= floor(t) then return comma(format("%.1f", t)) end
        end
        return format("%d", floor(n))
    end
    local SUFFIXES = ns.lang == "en" and SUFFIXES_EN or SUFFIXES_FR
    for i = #SUFFIXES, 1, -1 do
        local base, suffix = SUFFIXES[i][1], SUFFIXES[i][2]
        if n >= base then
            local v = n / base
            if v >= 999.5 then                     -- "999,5 K" s'afficherait "1000 K" : on passe au suffixe suivant
                local nxt = SUFFIXES[i + 1]
                if not nxt then return sci(n) end
                return comma(sig3(n / nxt[1])) .. " " .. nxt[2]
            end
            return comma(sig3(v)) .. " " .. suffix
        end
    end
    return format("%d", floor(n))
end
