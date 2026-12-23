-- Fly & Forge : mécaniques « vivantes » (rares, point faible, incantations, sorts et buffs, butin).
-- Module interne ns.Events ; l'API publique est posée sur ns.F (voir SPEC_V2 §5).
-- Appelé par le ticker de Core : Events:Update(now, dt) avec now = GetTime().
local ADDON, ns = ...
local L = ns.L
local F = ns.F
local Ev = {}
ns.Events = Ev

local random = math.random
local EMPTY = {}

local function D() return ns.Data or EMPTY end
local function Econ() return ns.Econ end

local function Rand(a, b)
    a, b = a or 0, b or a or 0
    return a + random() * (b - a)
end

---------------------------------------------------------------------------
-- État (non sauvegardé, sauf spellReady dans la DB)
---------------------------------------------------------------------------
local rare, rareIn, nextRareId = nil, nil, 1   -- rare = {id, def, spawned, expires}
local weak, weakIn = nil, nil                  -- weak = {x, y, expires}
local cast, castIn = nil, nil                  -- cast = {name, icon, start, endTime}
local buffs = {}                               -- {id, name, icon, kind, mult, cps, remaining, duration, expires}
local autoAcc = 0
local wasOpen = false

local function Now() return GetTime() end

-- Rares, point faible et incantations : uniquement fenêtre ouverte et hors combat.
local function GateOpen()
    local UI = ns.UI
    if not UI or not UI.IsShown then return false end
    local ok, shown = pcall(UI.IsShown, UI)
    if not ok or not shown then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    if ns.Tutorial and ns.Tutorial:IsActive() then return false end   -- clics bloqués par la visite
    return true
end

---------------------------------------------------------------------------
-- Planification (en secondes de « fenêtre ouverte »)
---------------------------------------------------------------------------
local function ScheduleRare()
    local R = D().RARE
    if not R then rareIn = nil return end
    local freq = F:GetEffects().rareFreq or 1
    if freq <= 0 then freq = 1 end
    rareIn = Rand(R.intervalMin or 90, R.intervalMax or 240) / freq
end

local function ScheduleWeak()
    local M = D().BOSS_MECH
    weakIn = M and Rand(M.weakEveryMin or 15, M.weakEveryMax or 30) or nil
end

local function ScheduleCast()
    local M = D().BOSS_MECH
    castIn = M and Rand(M.castEveryMin or 40, M.castEveryMax or 80) or nil
end

---------------------------------------------------------------------------
-- Buffs
---------------------------------------------------------------------------
local function AddBuff(b)
    local now = Now()
    b.expires = now + b.duration
    b.remaining = b.duration
    for i = #buffs, 1, -1 do
        if buffs[i].id == b.id then table.remove(buffs, i) end   -- même buff : rafraîchi
    end
    table.insert(buffs, b)
    F:Fire("BUFF_START", b)
end

local function UpdateBuffs(now)
    for i = #buffs, 1, -1 do
        local b = buffs[i]
        b.remaining = b.expires - now
        if b.remaining <= 0 then
            b.remaining = 0
            table.remove(buffs, i)
            F:Fire("BUFF_END", b)
        end
    end
end

-- -> multiplicateur de production, multiplicateur de clic
function Ev:BuffMults()
    local g, c = 1, 1
    for _, b in ipairs(buffs) do
        if b.kind == "gps" then g = g * (b.mult or 1)
        elseif b.kind == "click" then c = c * (b.mult or 1) end
    end
    return g, c
end

local function AutoClick(dt)
    local cps = 0
    for _, b in ipairs(buffs) do
        if b.kind == "autoclick" then cps = cps + (b.cps or 0) end
    end
    if cps <= 0 then autoAcc = 0 return end
    autoAcc = autoAcc + cps * dt
    local n = 0
    while autoAcc >= 1 and n < 100 do
        autoAcc = autoAcc - 1
        n = n + 1
        F:DoClick(1)
    end
    if n > 0 then F:Fire("GOLD_CHANGED", F.db.gold) end
end

---------------------------------------------------------------------------
-- Mob rare
---------------------------------------------------------------------------
local function PickRare()
    local total = 0
    for _, r in ipairs(D().RARES or EMPTY) do total = total + (r.weight or 1) end
    if total <= 0 then return nil end
    local roll = random() * total
    for _, r in ipairs(D().RARES) do
        roll = roll - (r.weight or 1)
        if roll < 0 then return r end
    end
    return D().RARES[#D().RARES]
end

local function SpawnRare()
    local def = PickRare()
    if not def then return false end
    local now = Now()
    rare = { id = nextRareId, def = def, spawned = now, expires = now + ((D().RARE or EMPTY).duration or 8) }
    nextRareId = nextRareId + 1
    rareIn = nil
    F:Fire("RARE_SPAWN", rare)
    return true
end

---------------------------------------------------------------------------
-- Point faible
---------------------------------------------------------------------------
local function ShowWeak()
    local M = D().BOSS_MECH or EMPTY
    weak = { x = Rand(0.2, 0.8), y = Rand(0.2, 0.8), expires = Now() + (M.weakDuration or 3) }
    weakIn = nil
    F:Fire("WEAKSPOT_SHOW", weak)
end

local function HideWeak(hit)
    if not weak then return end
    weak = nil
    ScheduleWeak()
    F:Fire("WEAKSPOT_HIDE", hit and true or false)
end

---------------------------------------------------------------------------
-- Incantations du boss
---------------------------------------------------------------------------
local function StartCast()
    local M = D().BOSS_MECH or EMPTY
    local list = M.casts or EMPTY
    local pick = list[random(1, math.max(1, #list))] or { name = L["Incantation"], icon = "Interface\\Icons\\Spell_Fire_FlameBolt" }
    local now = Now()
    cast = { name = pick.name, icon = pick.icon, start = now, endTime = now + (M.castTime or 4) }
    castIn = nil
    F:Fire("BOSS_CAST_START", cast)
end

-- interrupted = false et heal = false : annulation (boss mort, fenêtre fermée, combat)
local function EndCast(interrupted, heal)
    if not cast then return end
    local c = cast
    cast = nil
    ScheduleCast()
    if heal then
        Econ().HealBoss(F.db, (D().BOSS_MECH or EMPTY).healFraction or 0.25)
    end
    F:Fire("BOSS_CAST_END", interrupted and true or false, c, heal and true or false)   -- 3e : raté et soigné (V6.1)
end

---------------------------------------------------------------------------
-- Boucle (appelée par le ticker de Core)
---------------------------------------------------------------------------
-- V5 : contre un boss (normal ou mythique) ?
local function VsBoss()
    local db = F.db
    local run = db.mythic and db.mythic.run
    if run then return run.fighting == "boss" and not run.done end
    return db.fighting == "boss"
end
local wasBoss = false

function Ev:Update(now, dt)
    if not F.db then return end
    UpdateBuffs(now)
    AutoClick(dt)

    -- V5 : un boss qui commence sans BOSS_CHALLENGE (boss mythique) -> 1re incantation sous 5 à 15 s
    local vsBoss = VsBoss()
    if vsBoss and not wasBoss and not castIn and not cast then castIn = Rand(5, 15) end
    wasBoss = vsBoss

    -- expirations (même fenêtre fermée : un rare déjà apparu finit par s'enfuir)
    if rare and now >= rare.expires then
        local r = rare
        rare = nil
        ScheduleRare()
        F:Fire("RARE_ESCAPED", r)
    end
    if weak and now >= weak.expires then HideWeak(false) end
    if cast and not VsBoss() then   -- plus de boss (prestige, reset, fin de course...) : cast annulé
        EndCast(false, false)
        castIn = nil
    end
    if cast and now >= cast.endTime then EndCast(false, true) end

    local open = GateOpen()
    if not open then
        if wasOpen then
            -- fenêtre fermée ou entrée en combat : on retire ce qui demande une réaction
            HideWeak(false)
            EndCast(false, false)
        end
        wasOpen = false
        return
    end
    wasOpen = true

    if not rare then
        if not rareIn then ScheduleRare() end
        if rareIn then
            rareIn = rareIn - dt
            if rareIn <= 0 then SpawnRare() end
        end
    end
    -- V6 : l'ancien point faible ne concerne que les mobs (le boss a ses propres points, dans Core)
    if weak and VsBoss() then HideWeak(false) end
    if not weak and not VsBoss() then
        if not weakIn then ScheduleWeak() end
        if weakIn then
            weakIn = weakIn - dt
            if weakIn <= 0 then ShowWeak() end
        end
    end
    -- incantations : uniquement contre le boss (V3)
    if VsBoss() and not cast then
        if not castIn then ScheduleCast() end
        if castIn then
            castIn = castIn - dt
            if castIn <= 0 then StartCast() end
        end
    end
end

-- V3 : le combat de boss dure BOSS_FIGHT.timer s, plus court que castEveryMin..Max.
-- La première incantation tombe donc pendant le combat : entre 5 s et (chrono - durée du cast - 3 s).
F:RegisterCallback("BOSS_CHALLENGE", function(_, bossEnds)
    local timer = bossEnds and (bossEnds - Now()) or (D().BOSS_FIGHT or EMPTY).timer or 30   -- V4 : + bossTimerAdd
    local castTime = (D().BOSS_MECH or EMPTY).castTime or 4
    local latest = timer - castTime - 3
    if latest < 6 then latest = 6 end
    castIn = D().BOSS_MECH and Rand(5, latest) or nil
end)

-- Boss tué ou chrono écoulé : plus d'incantation en cours, ni en attente
local function StopCasts()
    EndCast(false, false)
    castIn = nil
end
F:RegisterCallback("BOSS_FAILED", StopCasts)

-- Butin à chaque boss tué ; une incantation en cours est annulée (le boss est mort).
function Ev:OnBossKilled(def, reward, tier)
    StopCasts()
    local L = ns.Loot
    if L and L.Roll then
        local eff = F:GetEffects()
        local lootMods = { chance = eff.lootChanceMult or 1, rarity = eff.lootRarity or 1 }   -- V4
        local ok, item = pcall(L.Roll, F.db, def, tier, nil, nil, lootMods)
        if not ok then return F:ReportError("Loot.Roll", item) end
        if item then F:AddItem(item, "boss") end
    end
end

-- après F:HardReset
function Ev:Reset()
    rare, weak, cast = nil, nil, nil
    rareIn, weakIn, castIn = nil, nil, nil
    for i = #buffs, 1, -1 do buffs[i] = nil end
    autoAcc = 0
end

---------------------------------------------------------------------------
-- API publique (ns.F)
---------------------------------------------------------------------------
local function CurrentTier()
    local _, tier = Econ().CurrentBoss(F.db)
    return tier
end

local function ForceLoot(rarityMin)
    local L = ns.Loot
    if not L or not L.Force then return nil end
    local ok, item = pcall(L.Force, F.db, CurrentTier(), rarityMin)
    if not ok then F:ReportError("Loot.Force", item) return nil end
    return item
end

function F:GetRare()
    return rare
end

function F:CatchRare(instId)
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    if not rare or rare.id ~= instId or Now() >= rare.expires then return false, L["Trop tard !"] end
    local inst = rare
    rare = nil
    ScheduleRare()

    local def = inst.def
    local reward = def.reward or EMPTY
    local name = self:Label("rare", def) or def.name or "?"
    local Fmt = Econ().Format
    local text, gold = L["%s t'échappe des mains."]:format(name), 0

    if reward.type == "gold" then
        local gpsMult = self:GetMults()
        gold = Econ().RareGold(db, reward, gpsMult, self:GetEffects())
        Econ().AddGold(db, gold)
        text = L["%s : +%s po !"]:format(name, Fmt(gold))
    elseif reward.type == "frenzy" or reward.type == "clickFrenzy" then
        local kind = reward.type == "frenzy" and "gps" or "click"
        local _, icon = self:Label("rare", def)
        local dur = reward.duration or 10
        AddBuff({ id = "rare:" .. tostring(def.id), name = name, icon = icon, kind = kind,
            mult = reward.mult or 2, duration = dur })
        local fmt = kind == "gps" and L["%s : production ×%s pendant %d s !"] or L["%s : clics ×%s pendant %d s !"]
        text = fmt:format(name, Fmt(reward.mult or 2), dur)
    elseif reward.type == "loot" then
        local item = ForceLoot(reward.rarityMin)
        if item then
            self:AddItem(item, "rare")
            local Loot = ns.Loot
            local iname = (Loot and Loot.ItemName and Loot.ItemName(item)) or item.name or L["un objet"]
            text = L["%s lâche : %s"]:format(name, iname)
        end
    end

    db.counters.raresCaught = (db.counters.raresCaught or 0) + 1
    if self.CheckCollections then self:CheckCollections({ event = "rare", id = def.id }) end   -- V5
    self:Fire("RARE_CAUGHT", inst, text, gold)
    if gold > 0 then self:Fire("GOLD_CHANGED", db.gold) end
    return true, text
end

function F:GetWeakSpot()
    return weak
end

-- Econ.Click avec critMult = weakMult × eff.weakMult -> value (0 si raté)
function F:HitWeakSpot()
    local db = self.db
    if not db or not weak or Now() >= weak.expires then return 0 end
    local M = D().BOSS_MECH or EMPTY
    local crit = (M.weakMult or 10) * (self:GetEffects().weakMult or 1)
        * Econ().AffixMult(Econ().RunAffixes(db), "weakMult")   -- V5 : affixe mythique
    weak = nil   -- avant le clic : un boss tué ne doit pas revoir ce point faible
    local roll = Econ().RollCrit(self:GetEffects())   -- V4 : le critique du clic s'ajoute au point faible
    local value = self:DoClick(crit * roll)
    if roll > 1 then self:Fire("CLICK_CRIT", value, roll) end
    db.counters.weakHits = (db.counters.weakHits or 0) + 1
    ScheduleWeak()
    self:Fire("WEAKSPOT_HIDE", true)
    self:Fire("GOLD_CHANGED", db.gold)
    return value
end

function F:GetBossCast()
    return cast
end

-- Réussi : or = interruptGpsSeconds × GPS (au moins la valeur d'un clic)
function F:Interrupt()
    local db = self.db
    if not db or not cast or Now() >= cast.endTime then return false end
    local eff = self:GetEffects()
    local gpsMult, clickMult = self:GetMults()
    local secs = (D().BOSS_MECH or EMPTY).interruptGpsSeconds or 15
    local gold = secs * Econ().GPS(db, gpsMult, eff)
    local minGold = Econ().ClickValue(db, clickMult, eff)
    if gold < minGold then gold = minGold end
    Econ().AddGold(db, gold)
    db.counters.interrupts = (db.counters.interrupts or 0) + 1
    EndCast(true, false)
    self:Fire("GOLD_CHANGED", db.gold)
    return true
end

-- Sorts ------------------------------------------------------------------
function F:GetSpellCooldown(id)
    local def = Econ().SpellDef(id)
    if not def or not self.db then return 0, 0 end
    local total = (def.cooldown or 0) * (self:GetEffects().spellCd or 1)
    local remaining = (self.db.spellReady[id] or 0) - time()
    if remaining < 0 then remaining = 0 end
    return remaining, total
end

function F:CastSpell(id)
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    local def = Econ().SpellDef(id)
    if not def then return false, L["Sort inconnu."] end
    if not Econ().SpellUnlocked(db, id) then return false, L["Pas encore débloqué."] end
    if self:GetSpellCooldown(id) > 0 then return false, L["Pas encore prêt."] end

    local eff = self:GetEffects()
    local name, icon = self:Label("spell", def)
    local dur = (def.duration or 0) * (eff.spellDur or 1)
    local kind = def.kind
    if kind == "gps" or kind == "click" then
        AddBuff({ id = def.id, name = name, icon = icon, kind = kind, mult = def.mult or 2, duration = dur })
    elseif kind == "autoclick" then
        AddBuff({ id = def.id, name = name, icon = icon, kind = "autoclick", mult = 1, cps = def.cps or 10, duration = dur })
    elseif kind == "instant" then
        local gpsMult, clickMult = self:GetMults()
        local gold = (def.gpsSeconds or 60) * Econ().GPS(db, gpsMult, eff)
        local minGold = Econ().ClickValue(db, clickMult, eff)
        if gold < minGold then gold = minGold end
        Econ().AddGold(db, gold)
        self:Fire("GOLD_CHANGED", db.gold)
    else
        return false, L["Sort inconnu."]
    end

    db.spellReady[id] = time() + (def.cooldown or 0) * (eff.spellCd or 1)
    db.counters.spellsCast = (db.counters.spellsCast or 0) + 1
    self:Fire("SPELL_CAST", id)
    return true
end

-- -> { {id, name, icon, kind, mult, remaining, duration}, ... } (cps en plus pour l'autoclic)
function F:GetBuffs()
    local now = Now()
    local out = {}
    for i, b in ipairs(buffs) do
        b.remaining = math.max(0, b.expires - now)
        out[i] = b
    end
    return out
end

-- Tests en jeu ----------------------------------------------------------
function F:DebugSpawn(what, arg)
    if not self.db then return end
    if what == "rare" then
        rare = nil
        if not SpawnRare() then self:Print(L["aucun rare dans Data.RARES."]) end
    elseif what == "weak" then
        ShowWeak()
    elseif what == "cast" then
        if not VsBoss() then
            return self:Print(L["les incantations n'arrivent que contre un boss : défie-le d'abord (/ff boss)."])
        end
        if cast then EndCast(false, false) end
        StartCast()
    elseif what == "mythic" or what == "mythique" then   -- V5 : clé de test, même si les mythiques ne sont pas débloqués
        local ok, reason = self:StartMythic(true, arg == "test")   -- "test" : course d'essai sans effet durable
        if not ok then self:Print(reason) end
    elseif what == "collection" then   -- V5 : débloque un élément de collection au hasard
        local pool = {}
        local coll = D().COLLECTIONS or EMPTY
        for _, kind in ipairs(Econ().COLLECTION_KINDS) do
            for _, def in ipairs(coll[kind] or EMPTY) do
                if not self.db.collection[kind][def.id] then pool[#pool + 1] = { kind = kind, def = def } end
            end
        end
        if #pool == 0 then return self:Print(L["collection complète (ou Data.COLLECTIONS absent)."]) end
        local pick = pool[random(1, #pool)]
        self.db.collection[pick.kind][pick.def.id] = true
        self:InvalidateEffects()
        self:Fire("COLLECTION_UNLOCKED", pick.kind, pick.def)
    elseif what == "boss" then   -- V6 : combat de boss d'essai, sans effet durable
        local ok, reason = self:StartBossTrial()
        if not ok then self:Print(reason) end
    elseif what == "loot" then
        local item = ForceLoot(2)
        if item then self:AddItem(item, "test") else self:Print(L["Loot.lua indisponible."]) end
    else
        self:Print(L["usage : /ff test rare | weak | cast | loot | boss | mythique | collection"])
    end
end
