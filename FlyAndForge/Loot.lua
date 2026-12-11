-- Fly & Forge : génération et description du butin. Fichier PUR : aucune API WoW
-- (math.random est du Lua standard ; on peut passer son propre rng pour les tests).
local ADDON, ns = ...
-- V8 : textes traduits via ns.L (Locale.lua). Repli identité si Loot.lua est chargé seul (tests hors jeu).
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })
local Loot = {}
ns.Loot = Loot

local floor, max, format = math.floor, math.max, string.format

local RARITY = {
    [2] = { r = 0.12, g = 1.00, b = 0.00, hex = "|cff1eff00", label = "Peu commun" },
    [3] = { r = 0.00, g = 0.44, b = 0.87, hex = "|cff0070dd", label = "Rare" },
    [4] = { r = 0.64, g = 0.21, b = 0.93, hex = "|cffa335ee", label = "Épique" },
    [5] = { r = 1.00, g = 0.50, b = 0.00, hex = "|cffff8000", label = "Légendaire" },
}
Loot.RARITY = RARITY

-- libellés des stats (ordre d'affichage), utilisés par Describe et Panels
Loot.STATS = {
    { key = "gps",   label = "production" },
    { key = "click", label = "valeur du clic" },
    { key = "boss",  label = "dégâts aux ennemis" },
    { key = "rare",  label = "récompenses des rares" },
    { key = "regen", label = "régénération de ressource" },   -- V4
    { key = "crit",  label = "chance de critique" },          -- V4 (points de chance, pas un multiplicateur)
    { key = "mobGold", label = "or des mobs" },               -- V4
}
-- poids pour comparer deux objets (la production vaut plus que les dégâts aux ennemis)
local SCORE_WEIGHT = { gps = 1, click = 0.6, boss = 0.4, rare = 0.5, regen = 0.3, crit = 0.8, mobGold = 0.4 }
-- échelle de puissance par stat (V4) : 2,5 % de chance de critique vaut à peu près 5 % de clic,
-- et la régénération ou l'or des mobs « valent » moins par point que la production
local STAT_SCALE = { crit = 0.5, regen = 3, mobGold = 1.5 }

local function LD() return (ns.Data and ns.Data.LOOT) or {} end

-- -> élément, index (un seul appel à rng, comme avant la V8)
local function pickIdx(list, rng)
    if not list or #list == 0 then return nil end
    local i = floor(rng() * #list) + 1
    if list[i] == nil then i = #list end
    return list[i], i
end
local function pick(list, rng) return (pickIdx(list, rng)) end

-- V8 : copie des noms FRANÇAIS du butin, prise au chargement de Loot.lua (Data.lua est chargé avant et
-- D.Localize ne traduit qu'à ADDON_LOADED). item.name reste ainsi en français quelle que soit la langue :
-- les SavedVariables ne dépendent pas de la langue. Les noms affichés viennent de Loot.ItemName.
local FR = { names = {}, suffixes = {}, legend = {}, noun = {}, slot = {}, set = {} }
do
    local loot = (ns.Data and ns.Data.LOOT) or {}
    for slotId, list in pairs(loot.names or {}) do
        FR.names[slotId] = {}
        for i, b in ipairs(list) do FR.names[slotId][i] = b.name end
    end
    for i, sfx in ipairs(loot.suffixes or {}) do FR.suffixes[i] = sfx end
    for slotId, lg in pairs(loot.legendaries or {}) do FR.legend[slotId] = lg.name end
    for _, sl in ipairs(loot.slots or {}) do FR.noun[sl.id], FR.slot[sl.id] = sl.noun or sl.name, sl.name end
    for _, st in ipairs(loot.sets or {}) do FR.set[st.id] = st.suffix or st.name end
end

local function round3(x) return floor(x * 1000 + 0.5) / 1000 end

local function slotDef(id)
    for _, s in ipairs(LD().slots or {}) do if s.id == id then return s end end
end

local function bossOrder(bossDef)
    if not bossDef or not ns.Data then return 0 end
    for i, b in ipairs(ns.Data.BOSSES or {}) do
        if b == bossDef or b.id == bossDef.id then return i end
    end
    return 0
end

-- rarityMod (V4, lootMods.rarity) : > 1 favorise les raretés hautes (poids × mod^(rareté-2))
local function rollRarity(rng, rarityMin, rarityMod)
    rarityMin = rarityMin or 2
    rarityMod = (type(rarityMod) == "number" and rarityMod > 0) and rarityMod or 1
    local weights, total = LD().rarityWeights or { [2] = 1 }, 0
    local function w(r) return (weights[r] or 0) * rarityMod ^ (r - 2) end
    for r = rarityMin, 5 do total = total + w(r) end
    if total <= 0 then return math.min(5, max(2, rarityMin)) end
    local x = rng() * total
    for r = rarityMin, 5 do
        x = x - w(r)
        if x < 0 then return r end
    end
    return 5
end

-- séparateur décimal : virgule en français, point en anglais (V8)
local function decSep(s)
    if ns.lang == "en" then return s end
    return (s:gsub("%.", ","))
end

local function percent(v)
    local s = format("%.1f", (v or 0) * 100):gsub("%.0$", "")
    return decSep(s)
end

---------------------------------------------------------------------------
-- Génération
---------------------------------------------------------------------------
local function Make(db, bossDef, tier, rarityMin, rng, rarityMod, setChanceMult)
    rng = rng or math.random
    tier = tier or 0
    local loot = LD()
    local rarity = rollRarity(rng, rarityMin, rarityMod)
    local slot = pick(loot.slots, rng) or { id = "trinket", name = "Bijou", stats = { "gps" } }

    -- V4 bis : pièce de set ? (setChance, si un set éligible contient l'emplacement tiré)
    local set
    if loot.sets and rng() < math.min(1, (loot.setChance or 0) * (tonumber(setChanceMult) or 1)) then
        -- Zone où l'objet est gagné. Loot.Roll est appelé au BOSS_KILLED, APRÈS le passage à la
        -- zone suivante (db.zone = zone du boss + 1) : on retire 1 quand il y a un boss, sinon un
        -- set « zone = n » tomberait dès le boss de la zone n-1. Loot.Force (rares, /ff test loot,
        -- sans boss) garde la zone courante.
        local zoneNow
        if db and tonumber(db.zone) then
            zoneNow = tonumber(db.zone) - (bossDef and 1 or 0)
        else
            zoneNow = tier * #((ns.Data and ns.Data.BOSSES) or {}) + bossOrder(bossDef)
        end
        local eligible = {}
        for _, sdef in ipairs(loot.sets) do
            if (sdef.zone or 1) <= max(1, zoneNow) then
                for _, sid in ipairs(sdef.slots or {}) do
                    if sid == slot.id then eligible[#eligible + 1] = sdef; break end
                end
            end
        end
        set = pick(eligible, rng)
        if set and rarity < 3 then rarity = 3 end        -- les pièces de set sont au moins bleues
    end

    -- nom et icône : légendaire dédié, sinon nom de base (+ suffixe pour vert et bleu)
    -- V8 : champs neutres nameIdx / sufIdx / legend (index dans Data, jamais réordonnés) ; name = nom FR
    local base, nameIdx = pickIdx(loot.names and loot.names[slot.id], rng)
    if not base then
        base, nameIdx = { name = slot.name, icon = "Interface\\Icons\\INV_Misc_QuestionMark" }, nil
    end
    local frBase = (nameIdx and FR.names[slot.id] and FR.names[slot.id][nameIdx])
        or (not nameIdx and FR.slot[slot.id]) or base.name
    local name, icon = frBase, base.icon
    local legend = loot.legendaries and loot.legendaries[slot.id]
    local sufIdx, isLegend
    if set then
        name = (FR.noun[slot.id] or slot.noun or slot.name) .. " " .. (FR.set[set.id] or set.suffix or set.name)
    elseif rarity == 5 and legend then
        name, icon = FR.legend[slot.id] or legend.name, legend.icon or icon
        isLegend = true
    elseif rarity <= 3 and loot.suffixes and #loot.suffixes > 0 then
        local sfx
        sfx, sufIdx = pickIdx(loot.suffixes, rng)
        name = name .. " " .. (FR.suffixes[sufIdx] or sfx)
    end

    -- puissance : la 1re stat de l'emplacement reçoit tout, les suivantes la moitié (±15 %)
    local power = ((loot.rarityPower or {})[rarity] or 0.05) * (1 + (loot.tierPower or 0) * tier)
    local stats = {}
    for i, key in ipairs(slot.stats or { "gps" }) do
        local share = (i == 1) and 1 or 0.5
        stats[key] = round3(power * share * (STAT_SCALE[key] or 1) * (0.85 + 0.3 * rng()))
    end

    local uid = 1
    if db then
        uid = db.nextItemId or 1
        db.nextItemId = uid + 1
    end
    return {
        uid = uid, name = name, icon = icon, slot = slot.id, rarity = rarity,
        ilvl = 20 + bossOrder(bossDef) * 5 + tier * 60 + (rarity - 2) * 8 + floor(rng() * 5),
        stats = stats, set = set and set.id or nil,
        nameIdx = nameIdx, sufIdx = sufIdx, legend = isLegend,
    }
end

-- Butin d'un boss : nil si rien ne tombe (Data.LOOT.dropChance)
-- lootMods (V4, facultatif) = { chance = x, rarity = y } : chance de butin × x (plafonnée à 100 %),
-- tirage de rareté décalé par y (> 1 = meilleur).
function Loot.Roll(db, bossDef, tier, rng, rarityMin, lootMods)
    rng = rng or math.random
    local chance, rarityMod = LD().dropChance or 0, 1
    if type(lootMods) == "table" then
        chance = chance * (tonumber(lootMods.chance) or 1)
        rarityMod = tonumber(lootMods.rarity) or 1
    end
    if rng() >= math.min(1, chance) then return nil end
    return Make(db, bossDef, tier, rarityMin, rng, rarityMod)
end

-- Toujours un objet (rare « loot », /ff test loot)
-- setChanceMult (V5.1, facultatif) : chance de pièce de set multipliée (récompenses mythiques).
function Loot.Force(db, tier, rarityMin, rng, setChanceMult)
    return Make(db, nil, tier, rarityMin, rng, 1, setChanceMult)
end

---------------------------------------------------------------------------
-- Comparaison, vente, affichage
---------------------------------------------------------------------------
function Loot.Score(item)
    if not item or not item.stats then return 0 end
    local s = 0
    for key, v in pairs(item.stats) do s = s + (SCORE_WEIGHT[key] or 0.5) * (v or 0) end
    return s + (item.ilvl or 0) * 1e-6        -- départage par niveau d'objet
end

function Loot.SellValue(db, item, eff)
    local secs = ((LD().sellGpsSeconds or {})[item and item.rarity or 2]) or 30
    local gps = 0
    if db and ns.Econ and ns.Econ.GPS then
        local ok, v = pcall(ns.Econ.GPS, db, 1, eff)
        if ok and type(v) == "number" then gps = v end
    end
    return max(10, floor(secs * gps))
end

-- r, g, b, hex ; hex au format Blizzard « |cffRRGGBB » (prêt à concaténer)
function Loot.RarityColor(rarity)
    local c = RARITY[rarity] or RARITY[2]
    return c.r, c.g, c.b, c.hex
end

function Loot.SlotName(slotId)
    local s = slotDef(slotId)
    return s and s.name or slotId or "?"
end

-- V8 : nom affiché d'un objet, recomposé dans la langue active à partir des champs neutres et de Data
-- (déjà traduite par D.Localize). Pièce de set : nom de pièce + suffixe du set ; légendaire dédié ;
-- nom de base (+ suffixe). Ancien objet sans champs neutres : item.name tel qu'il a été sauvegardé.
function Loot.ItemName(item)
    if type(item) ~= "table" then return "?" end
    local loot = LD()
    if item.set then
        local slot, set = slotDef(item.slot), Loot.SetDef(item.set)
        if slot and set then return L["%s %s"]:format(slot.noun or slot.name, set.suffix or set.name) end
    elseif item.legend then
        local lg = loot.legendaries and loot.legendaries[item.slot]
        if lg and lg.name then return lg.name end
    elseif item.nameIdx then
        local list = loot.names and loot.names[item.slot]
        local base = list and list[item.nameIdx]
        if base and base.name then
            local sfx = item.sufIdx and loot.suffixes and loot.suffixes[item.sufIdx]
            if sfx then return L["%s %s"]:format(base.name, sfx) end
            return base.name
        end
    end
    return item.name or "?"
end

-- V8 : appelée par D.Localize (une seule fois, en anglais) : libellés de rareté et de stats traduits en
-- place (Panels lit Loot.RARITY[r].label et Loot.STATS[i].label).
local localized = false
function Loot.Localize()
    if localized or ns.lang ~= "en" then return end
    localized = true
    for _, c in pairs(RARITY) do c.label = L[c.label] end
    for _, st in ipairs(Loot.STATS) do st.label = L[st.label] end
end

---------------------------------------------------------------------------
-- Sets (V4 bis)
---------------------------------------------------------------------------
function Loot.SetDef(id)
    if not id then return nil end
    for _, s in ipairs(LD().sets or {}) do if s.id == id then return s end end
end

-- { [setId] = nombre de pièces équipées }
function Loot.SetCounts(equipped)
    local counts = {}
    for _, item in pairs(equipped or {}) do
        if type(item) == "table" and item.set then counts[item.set] = (counts[item.set] or 0) + 1 end
    end
    return counts
end

-- seuils de bonus d'un set, triés (2, 4, ...)
local function thresholds(set)
    local t = {}
    for n in pairs(set.bonus or {}) do if type(n) == "number" then t[#t + 1] = n end end
    table.sort(t)
    return t
end
Loot.SetThresholds = thresholds

-- Effets de set actifs : { effet, ... } (types d'effets figés, à ajouter à eff par Econ.Effects)
function Loot.SetBonuses(equipped)
    local out = {}
    for id, count in pairs(Loot.SetCounts(equipped)) do
        local set = Loot.SetDef(id)
        if set then
            for _, n in ipairs(thresholds(set)) do
                if count >= n then out[#out + 1] = set.bonus[n] end
            end
        end
    end
    return out
end

-- Texte court d'un effet (rang 1) : « +10 % de production », « +4 de régénération »...
-- V8 : un gabarit traduit par cas (pas de morceaux de phrase concaténés)
local BONUS_TEXT = {
    taxi  = "+%s au multiplicateur en griffon",
    mount = "+%s au multiplicateur en monture",
    queue = "+%s au multiplicateur en file d'attente",
    craft = "+%s au multiplicateur en artisanat",
    fish  = "+%s au multiplicateur à la pêche",
}
local function dec(n)
    if n == floor(n) then return tostring(floor(n)) end
    local s = format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")
    return decSep(s)
end
function Loot.EffectText(e)
    if type(e) ~= "table" then return "?" end
    local function pm(m) return percent((m or 1) - 1) end
    local t = e.type
    if t == "gps" then return L["+%s %% de production"]:format(pm(e.mult))
    elseif t == "click" then return L["+%s %% au clic"]:format(pm(e.mult))
    elseif t == "boss" then return L["+%s %% de dégâts aux ennemis"]:format(pm(e.mult))
    elseif t == "weak" then return L["+%s %% au point faible"]:format(pm(e.mult))
    elseif t == "rare" then
        return (e.freq and L["+%s %% aux rares, plus fréquents"] or L["+%s %% aux rares"]):format(pm(e.reward))
    elseif t == "mobGold" then return L["+%s %% d'or des mobs"]:format(pm(e.mult))
    elseif t == "bossTimer" then return L["+%s s au chrono des boss"]:format(dec(e.add or 0))
    elseif t == "bonus" then return L[BONUS_TEXT[e.target] or "+%s au multiplicateur"]:format(dec(e.add or 0))
    elseif t == "offline" then
        return L["hors-ligne +%s %%, +%s h"]:format(percent(e.rate or 0), dec(e.capHours or 0))
    elseif t == "spell" then return L["recharge des sorts %s %%"]:format(percent((e.cdMult or 1) - 1))
    elseif t == "loot" then
        return ((e.rarity or 1) > 1 and L["+%s %% de butin, meilleure rareté"] or L["+%s %% de butin"]):format(pm(e.chance))
    elseif t == "crit" then
        local p = {}
        if e.chance then p[#p + 1] = L["+%s %% de critique"]:format(percent(e.chance)) end
        if e.mult then p[#p + 1] = L["critiques +%s×"]:format(dec(e.mult)) end
        return table.concat(p, ", ")
    elseif t == "resource" then
        local p = {}
        if e.max then p[#p + 1] = L["+%s de ressource max"]:format(dec(e.max)) end
        if e.regen then p[#p + 1] = L["+%s de régénération/s"]:format(dec(e.regen)) end
        if e.cost then p[#p + 1] = L["coût du clic %s %%"]:format(percent(e.cost - 1)) end
        return table.concat(p, ", ")
    end
    return "?"
end

-- Lignes d'info-bulle : { {text, r, g, b}, ... }
-- equipped (facultatif, V4 bis) : objets équipés, pour afficher « n/5 » et les bonus actifs du set.
function Loot.Describe(item, equipped)
    if not item then return {} end
    local r, g, b = Loot.RarityColor(item.rarity)
    local c = RARITY[item.rarity] or RARITY[2]
    local lines = {
        { Loot.ItemName(item), r, g, b },
        { L["Niveau d'objet %d"]:format(item.ilvl or 0), 1, 0.82, 0 },
        { format("%s - %s", Loot.SlotName(item.slot), c.label), 1, 1, 1 },
    }
    for _, s in ipairs(Loot.STATS) do
        local v = item.stats and item.stats[s.key]
        if v and v ~= 0 then
            lines[#lines + 1] = { L["+%s %% %s"]:format(percent(v), s.label), 0.12, 1, 0 }
        end
    end
    local set = Loot.SetDef(item.set)
    if set then
        local count = equipped and (Loot.SetCounts(equipped)[set.id] or 0) or nil
        lines[#lines + 1] = { " ", 1, 1, 1 }
        lines[#lines + 1] = { count and format("%s (%d/%d)", set.name, count, #(set.slots or {})) or set.name, 0.12, 1, 0 }
        for _, n in ipairs(thresholds(set)) do
            local active = count and count >= n
            local col = active and { 0.12, 1, 0 } or { 0.5, 0.5, 0.5 }
            lines[#lines + 1] = { L["(%d) Bonus : %s"]:format(n, Loot.EffectText(set.bonus[n])), col[1], col[2], col[3] }
        end
    end
    return lines
end

-- (utilitaire, en plus de la SPEC) texte « +2 % production » des écarts avec un autre objet
function Loot.Compare(item, other)
    local out = {}
    for _, s in ipairs(Loot.STATS) do
        local d = ((item and item.stats and item.stats[s.key]) or 0) - ((other and other.stats and other.stats[s.key]) or 0)
        if math.abs(d) >= 0.0005 then
            local good = d > 0
            out[#out + 1] = { L["%s%s %% %s"]:format(good and "+" or "-", percent(math.abs(d)), s.label),
                good and 0.12 or 1, good and 1 or 0.3, good and 0 or 0.3 }
        end
    end
    return out
end
