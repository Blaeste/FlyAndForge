-- Fly & Forge : génération et description du butin. Fichier PUR : aucune API WoW
-- (math.random est du Lua standard ; on peut passer son propre rng pour les tests).
local ADDON, ns = ...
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

local function L() return (ns.Data and ns.Data.LOOT) or {} end

local function pick(list, rng)
    if not list or #list == 0 then return nil end
    return list[floor(rng() * #list) + 1] or list[#list]
end

local function round3(x) return floor(x * 1000 + 0.5) / 1000 end

local function slotDef(id)
    for _, s in ipairs(L().slots or {}) do if s.id == id then return s end end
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
    local weights, total = L().rarityWeights or { [2] = 1 }, 0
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

local function percent(v)
    local s = format("%.1f", (v or 0) * 100):gsub("%.0$", ""):gsub("%.", ",")
    return s
end

---------------------------------------------------------------------------
-- Génération
---------------------------------------------------------------------------
local function Make(db, bossDef, tier, rarityMin, rng, rarityMod, setChanceMult)
    rng = rng or math.random
    tier = tier or 0
    local loot = L()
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
    local base = pick(loot.names and loot.names[slot.id], rng) or { name = slot.name, icon = "Interface\\Icons\\INV_Misc_QuestionMark" }
    local name, icon = base.name, base.icon
    local legend = loot.legendaries and loot.legendaries[slot.id]
    if set then
        name = (slot.noun or slot.name) .. " " .. (set.suffix or set.name)
    elseif rarity == 5 and legend then
        name, icon = legend.name, legend.icon or icon
    elseif rarity <= 3 and loot.suffixes and #loot.suffixes > 0 then
        name = name .. " " .. pick(loot.suffixes, rng)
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
    }
end

-- Butin d'un boss : nil si rien ne tombe (Data.LOOT.dropChance)
-- lootMods (V4, facultatif) = { chance = x, rarity = y } : chance de butin × x (plafonnée à 100 %),
-- tirage de rareté décalé par y (> 1 = meilleur).
function Loot.Roll(db, bossDef, tier, rng, rarityMin, lootMods)
    rng = rng or math.random
    local chance, rarityMod = L().dropChance or 0, 1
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
    local secs = ((L().sellGpsSeconds or {})[item and item.rarity or 2]) or 30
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

---------------------------------------------------------------------------
-- Sets (V4 bis)
---------------------------------------------------------------------------
function Loot.SetDef(id)
    if not id then return nil end
    for _, s in ipairs(L().sets or {}) do if s.id == id then return s end end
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
local BONUS_NAME = { taxi = "en griffon", mount = "en monture", queue = "en file d'attente" }
local function dec(n)
    if n == floor(n) then return tostring(floor(n)) end
    local s = format("%.2f", n):gsub("0+$", ""):gsub("%.$", ""):gsub("%.", ",")
    return s
end
function Loot.EffectText(e)
    if type(e) ~= "table" then return "?" end
    local function pm(m) return "+" .. percent((m or 1) - 1) .. " %" end
    local t = e.type
    if t == "gps" then return pm(e.mult) .. " de production"
    elseif t == "click" then return pm(e.mult) .. " au clic"
    elseif t == "boss" then return pm(e.mult) .. " de dégâts aux ennemis"
    elseif t == "weak" then return pm(e.mult) .. " au point faible"
    elseif t == "rare" then return pm(e.reward) .. " aux rares" .. (e.freq and ", plus fréquents" or "")
    elseif t == "mobGold" then return pm(e.mult) .. " d'or des mobs"
    elseif t == "bossTimer" then return "+" .. dec(e.add or 0) .. " s au chrono des boss"
    elseif t == "bonus" then return "+" .. dec(e.add or 0) .. " au multiplicateur " .. (BONUS_NAME[e.target] or "")
    elseif t == "offline" then
        return format("hors-ligne +%s %%, +%s h", percent(e.rate or 0), dec(e.capHours or 0))
    elseif t == "spell" then return format("recharge des sorts %s %%", percent((e.cdMult or 1) - 1))
    elseif t == "loot" then return pm(e.chance) .. " de butin" .. ((e.rarity or 1) > 1 and ", meilleure rareté" or "")
    elseif t == "crit" then
        local p = {}
        if e.chance then p[#p + 1] = "+" .. percent(e.chance) .. " % de critique" end
        if e.mult then p[#p + 1] = "critiques +" .. dec(e.mult) .. "×" end
        return table.concat(p, ", ")
    elseif t == "resource" then
        local p = {}
        if e.max then p[#p + 1] = "+" .. dec(e.max) .. " de ressource max" end
        if e.regen then p[#p + 1] = "+" .. dec(e.regen) .. " de régénération/s" end
        if e.cost then p[#p + 1] = "coût du clic " .. percent(e.cost - 1) .. " %" end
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
        { item.name or "?", r, g, b },
        { format("Niveau d'objet %d", item.ilvl or 0), 1, 0.82, 0 },
        { Loot.SlotName(item.slot) .. " - " .. c.label, 1, 1, 1 },
    }
    for _, s in ipairs(Loot.STATS) do
        local v = item.stats and item.stats[s.key]
        if v and v ~= 0 then
            lines[#lines + 1] = { format("+%s %% %s", percent(v), s.label), 0.12, 1, 0 }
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
            lines[#lines + 1] = { format("(%d) Bonus : %s", n, Loot.EffectText(set.bonus[n])), col[1], col[2], col[3] }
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
            out[#out + 1] = { format("%s%s %% %s", good and "+" or "-", percent(math.abs(d)), s.label),
                good and 0.12 or 1, good and 1 or 0.3, good and 0 or 0.3 }
        end
    end
    return out
end
