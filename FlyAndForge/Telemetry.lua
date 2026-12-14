-- Fly & Forge : journal de progression (SPEC_V6_1 §1), pour équilibrer sur données réelles.
-- SavedVariable séparée `FlyAndForgeLog` : survit au HardReset. Format FIGÉ (lu par tools/analyze_log.py) :
--   FlyAndForgeLog = { version = 1, enabled = true, sessions = n, entries = { {t, s, ev, ...}, ... },
--                      meta = { ... état interne : temps joué, repères ... } }
-- Coût : rien à chaque tick. Abonnements aux callbacks de ns.F + un snapshot par minute.
local ADDON, ns = ...
local F = ns.F
local T = {}
ns.Telemetry = T

local MAX_ENTRIES = 6000
local SNAP_EVERY = 60          -- secondes
local BUY_WINDOW = 60          -- regroupement des achats : 1 entrée par minute et par kind

local log                      -- = FlyAndForgeLog après ADDON_LOADED
local sessionStart             -- GetTime() du début de session (temps joué)
local fight                    -- combat de boss de zone en cours (stats)
local mythicT                  -- GetTime() du début de la course
local lastBossAuto = false     -- le dernier boss a été tué instantanément en idle
local pendingBuys = {}         -- [kind] = { start = time(), n, cost, id }

local function Now() return GetTime() end

---------------------------------------------------------------------------
-- Stockage
---------------------------------------------------------------------------
local function Init()
    if type(FlyAndForgeLog) ~= "table" then FlyAndForgeLog = {} end
    log = FlyAndForgeLog
    if log.version == nil then log.version = 1 end
    if log.enabled == nil then log.enabled = true end
    if log.sessions == nil then log.sessions = 0 end
    if type(log.entries) ~= "table" then log.entries = {} end
    if type(log.meta) ~= "table" then log.meta = {} end
    local m = log.meta
    if m.played == nil then m.played = 0 end         -- secondes jouées cumulées (sessions terminées)
    if m.markZone == nil then m.markZone = 0 end     -- temps joué au début de la zone courante
    if m.markRun == nil then m.markRun = 0 end       -- ... au dernier prestige (ou reset)
    if m.markAsc == nil then m.markAsc = 0 end       -- ... à la dernière Ascension (ou reset)
end

-- temps joué total (secondes), session en cours comprise
local function Played()
    local m = log and log.meta
    if not m then return 0 end
    return m.played + (sessionStart and (Now() - sessionStart) or 0)
end

function T:IsEnabled() return log ~= nil and log.enabled ~= false end

function T:SetEnabled(on)
    if not log then return end
    log.enabled = on and true or false
end

function T:Count() return log and #log.entries or 0 end

function T:Clear()
    if log then log.entries = {} end
end

-- ajoute une entrée { t, s, ev, ...fields } ; tampon circulaire de MAX_ENTRIES
function T:Log(ev, fields)
    if not self:IsEnabled() then return end
    local e = {}
    if type(fields) == "table" then
        for k, v in pairs(fields) do e[k] = v end
    end
    e.t, e.s, e.ev = time(), log.sessions, ev
    local entries = log.entries
    entries[#entries + 1] = e
    while #entries > MAX_ENTRIES do table.remove(entries, 1) end
    return e
end

---------------------------------------------------------------------------
-- Aides
---------------------------------------------------------------------------
local function DB() return F.db end

local function Round(v, step)
    if type(v) ~= "number" then return v end
    step = step or 0.01
    return math.floor(v / step + 0.5) * step
end

local function UIShown()
    local UI = ns.UI
    if not UI or not UI.IsShown then return false end
    local ok, shown = pcall(UI.IsShown, UI)
    return ok and shown and true or false
end

local function BonusList()
    local _, active = F:GetBonusMult()
    local keys = {}
    for k, on in pairs(active or {}) do
        if on then keys[#keys + 1] = k end
    end
    table.sort(keys)
    return table.concat(keys, ",")
end

-- V7.5 : versions dans login, snap et boss (« ? » si absentes) : ver = Data.VERSION, addon = version du .toc
local function DataVersion()
    local v = ns.Data and ns.Data.VERSION
    return v ~= nil and tostring(v) or "?"
end

local function AddonVersion()
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if type(get) ~= "function" then return nil end
    local ok, v = pcall(get, ADDON, "Version")
    return ok and v or nil
end

local function FlushBuys(force)
    local now = time()
    for kind, b in pairs(pendingBuys) do
        if force or now - b.start >= BUY_WINDOW then
            T:Log("buy", { kind = kind, id = b.id, n = b.n, cost = Round(b.cost, 1) })
            pendingBuys[kind] = nil
        end
    end
end

local function NoteBuy(kind, id, n, cost)
    local b = pendingBuys[kind]
    if b and time() - b.start >= BUY_WINDOW then
        FlushBuys(false)
        b = nil
    end
    if not b then
        b = { start = time(), n = 0, cost = 0 }
        pendingBuys[kind] = b
    end
    b.n = b.n + (tonumber(n) or 1)
    b.cost = b.cost + (tonumber(cost) or 0)
    b.id = id
end

---------------------------------------------------------------------------
-- Snapshot (toutes les 60 s)
---------------------------------------------------------------------------
function T:Snapshot()
    local db = DB()
    if not db or not ns.Econ or not self:IsEnabled() then return end
    local eff = F:GetEffects()
    local gpsMult, clickMult = F:GetMults()
    local res = F:GetResource() or {}
    local run = db.mythic and db.mythic.run
    self:Log("snap", {
        zone = db.zone, mob = db.mobKills, gold = Round(db.gold, 1), total = Round(db.totalGold, 1),
        life = Round(db.lifetimeGold, 1), gps = Round(ns.Econ.GPS(db, gpsMult, eff)),
        click = Round(ns.Econ.ClickValue(db, clickMult, eff)), res = Round(res.cur, 0.1), resMax = res.max,
        clicks = db.clicks, shown = UIShown(), bonus = BonusList(),
        combat = (InCombatLockdown and InCombatLockdown()) and true or false,
        mythic = run and run.key or nil,
        ng = ns.Econ.NGLevel(db),   -- V7
        cycleMax = db.counters and db.counters.cycleMaxZone,   -- V7.1
        ver = DataVersion(), addon = AddonVersion() or "?",   -- V7.5
    })
    FlushBuys(false)
end

---------------------------------------------------------------------------
-- Abonnements
---------------------------------------------------------------------------
local snapTicker

F:RegisterCallback("READY", function()
    if not log then Init() end
    log.sessions = log.sessions + 1
    sessionStart = Now()
    local db = DB()
    T:Log("login", { zone = db and db.zone, prestiges = db and db.prestiges, ascensions = db and db.ascensions,
        ng = db and ns.Econ and ns.Econ.NGLevel(db) or 0,   -- V7
        version = AddonVersion(), ver = DataVersion(), addon = AddonVersion() or "?" })   -- ver, addon : V7.5
    if not snapTicker and C_Timer and C_Timer.NewTicker then
        snapTicker = C_Timer.NewTicker(SNAP_EVERY, function() T:Snapshot() end)
    end
end)

-- zones : durée jouée dans la précédente ; idle = boss tué instantanément fenêtre fermée
F:RegisterCallback("ZONE_CHANGED", function(zone)
    if not log then return end
    local p = Played()
    T:Log("zone", { zone = zone, dur = Round(p - log.meta.markZone, 0.1), idle = lastBossAuto })
    log.meta.markZone = p
end)

-- boss de zone (vrai ou d'essai) : stats du combat
F:RegisterCallback("BOSS_CHALLENGE", function(enemy, bossEnds, trial)
    fight = {
        start = Now(), zone = enemy and enemy.zone, hpMax = enemy and enemy.maxHP, trial = trial and true or false,
        hpFloor = enemy and enemy.hpFloor and true or false,   -- V7.2
        resFull = true,                                         -- V7.2 : ressource remise au max au démarrage
        shown = 0, seen = 0, hit = 0, golden = 0, exhaust = 0, interrupts = 0, castsMissed = 0,
    }
end)

F:RegisterCallback("BOSS_SPOT_SHOW", function()
    if not fight then return end
    fight.shown = fight.shown + 1
    local bf = ns.UI and ns.UI.bossFrame   -- V7.6 : seen = points apparus fenêtre de boss visible
    if bf and bf.IsVisible and bf:IsVisible() then fight.seen = fight.seen + 1 end
end)

F:RegisterCallback("BOSS_SPOT_HIDE", function(spot, hit)
    if fight and hit then
        fight.hit = fight.hit + 1
        if spot and spot.golden then fight.golden = fight.golden + 1 end
    end
end)

-- BOSS_CAST_END(interrupted, cast, healed) : healed (3e argument, V6.1) = incantation ratée qui a soigné le boss
F:RegisterCallback("BOSS_CAST_END", function(interrupted, cast, healed)
    if not fight then return end
    if interrupted then fight.interrupts = fight.interrupts + 1 elseif healed then fight.castsMissed = fight.castsMissed + 1 end
end)

-- V7.6 : by = qui a mené le combat. "garrison" : battu par la garnison (result = "auto", hpMax = PV normaux) ;
-- "player" : au moins un point touché ; "none" : aucun point touché (fenêtre refermée en plein combat, absence)
local function EndFight(result, zone)
    local f = fight
    fight = nil
    local auto, hpMax = result == "auto", f and f.hpMax or nil
    if auto and ns.Econ and DB() then hpMax = ns.Econ.BossHP(zone, ns.Econ.NGLevel(DB())) end
    T:Log("boss", {
        zone = (f and f.zone) or zone, result = result, dur = f and Round(Now() - f.start, 0.1) or 0,
        shown = f and f.shown or 0, hit = f and f.hit or 0, golden = f and f.golden or 0,
        exhaust = f and f.exhaust or 0, interrupts = f and f.interrupts or 0, castsMissed = f and f.castsMissed or 0,
        by = auto and "garrison" or (f and f.hit > 0 and "player" or "none"), seen = f and f.seen or 0,   -- V7.6
        hpMax = hpMax, trial = f and f.trial or false, hpFloor = f and f.hpFloor or false, resFull = f and f.resFull or false,
        ver = DataVersion(), addon = AddonVersion() or "?",   -- V7.5
    })
end

-- BOSS_KILLED(def, reward, tier, essai, auto) : auto (5e, V6.1) = tué instantanément en idle
-- (un BOSS_KILLED sans BOSS_CHALLENGE est aussi compté "auto")
F:RegisterCallback("BOSS_KILLED", function(def, reward, tier, trial, auto)
    if auto then fight = nil end
    lastBossAuto = fight == nil
    local db = DB()
    local zone = db and (trial and db.zone or (db.zone or 2) - 1)
    EndFight(fight and "kill" or "auto", zone)
end)

F:RegisterCallback("BOSS_FAILED", function(enemy)
    lastBossAuto = false
    EndFight("fail", enemy and enemy.zone)
end)

-- mythiques
F:RegisterCallback("MYTHIC_START", function()
    mythicT = Now()
end)

F:RegisterCallback("MYTHIC_END", function(timed, run, keyDelta, rewards)
    run = run or {}
    rewards = rewards or {}
    local dur = mythicT and (Now() - mythicT) or 0
    mythicT = nil
    local mobsDur = run.bossT or dur          -- run.bossT : secondes écoulées à l'arrivée du boss (Core)
    local result = rewards.abandoned and "abandon" or (timed and "timed" or "late")
    T:Log("mythic", {
        key = run.key, dungeon = run.dungeon, result = result, dur = Round(dur, 0.1), timer = run.timer,
        keyDelta = keyDelta, affixes = table.concat(run.affixes or {}, ","),
        mobsDur = Round(mobsDur, 0.1), bossDur = Round(math.max(0, dur - mobsDur), 0.1), trial = run.test and true or false,
        cycleMax = DB() and DB().counters and DB().counters.cycleMaxZone, baseZone = run.baseZone,   -- V7.1
    })
end)

-- PRESTIGE(gained, totalShards, totalGoldAvant, zoneAvant) : les 2 derniers ajoutés en V6.1
F:RegisterCallback("PRESTIGE", function(gained, totalShards, totalBefore, zoneBefore)
    if not log then return end
    local p = Played()
    fight = nil
    local ngNext = ns.Econ.NGLevel(DB())
    -- V7 : ng = niveau NG+ du cycle qui vient de finir ; ngNext = celui du cycle qui commence
    T:Log("prestige", { shards = gained, total = Round(totalBefore, 1), zone = zoneBefore, dur = Round(p - log.meta.markRun, 0.1),
        ng = math.max(0, ngNext - 1), ngNext = ngNext })
    log.meta.markRun, log.meta.markZone = p, p
end)

-- ASCENDED(gained, totalRelics, éclatsAvant) : le 3e ajouté en V6.1
F:RegisterCallback("ASCENDED", function(gained, total, shardsBefore)
    if not log then return end
    local p = Played()
    fight = nil
    T:Log("ascend", { relics = gained, shards = shardsBefore, dur = Round(p - log.meta.markAsc, 0.1) })
    log.meta.markAsc, log.meta.markRun, log.meta.markZone = p, p, p
end)

-- achats (regroupés par minute et par kind) : le coût est le dernier argument ajouté en V6.1
F:RegisterCallback("BUILDING_BOUGHT", function(id, count, n, cost) NoteBuy("building", id, n or 1, cost) end)
F:RegisterCallback("UPGRADE_BOUGHT", function(id, cost) NoteBuy("upgrade", id, 1, cost) end)
F:RegisterCallback("TALENT_LEARNED", function(id, rank, cost) NoteBuy("talent", id, 1, cost) end)
F:RegisterCallback("PARAGON_LEARNED", function(id, rank, cost) NoteBuy("paragon", id, 1, cost) end)
F:RegisterCallback("RELIC_LEARNED", function(id, rank, cost) NoteBuy("relic", id, 1, cost) end)
F:RegisterCallback("PERSONAL_BOUGHT", function(id, level, n, cost) NoteBuy("personal", id, n or 1, cost) end)   -- V7

-- rares
F:RegisterCallback("RARE_CAUGHT", function(inst, text, gold)
    T:Log("rare", { id = inst and inst.def and inst.def.id, caught = true, reward = Round(gold or 0, 1) })
end)
F:RegisterCallback("RARE_ESCAPED", function(inst)
    T:Log("rare", { id = inst and inst.def and inst.def.id, caught = false, reward = 0 })
end)

-- épuisements (et comptage pendant un combat de boss)
F:RegisterCallback("RESOURCE_EXHAUSTED", function(dur)
    local db = DB()
    local boss = db and ns.Econ and ns.Econ.IsBossStage(db) or false
    if fight then fight.exhaust = fight.exhaust + 1 end
    T:Log("exhaust", { dur = Round(dur, 0.01), boss = boss and true or false })
end)

-- HardReset : le journal survit, on note le reset et on remet les repères à zéro
F:RegisterCallback("RESET", function()
    fight, mythicT, lastBossAuto = nil, nil, false
    if not log then return end
    FlushBuys(true)
    T:Log("reset", {})
    local p = Played()
    log.meta.markZone, log.meta.markRun, log.meta.markAsc = p, p, p
end)

-- ITEM_LOOTED(item, source) : source (2e argument, V6.1) = "boss" | "mythic" | "rare" | "test"
F:RegisterCallback("ITEM_LOOTED", function(item, source)
    if type(item) ~= "table" then return end
    T:Log("loot", { rarity = item.rarity, slot = item.slot, set = item.set, source = source })
end)

---------------------------------------------------------------------------
-- Chargement et déconnexion
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == ADDON then
            Init()
            frame:UnregisterEvent("ADDON_LOADED")
        end
    elseif event == "PLAYER_LOGOUT" and log then
        FlushBuys(true)
        local db = DB()
        T:Log("logout", { zone = db and db.zone, gold = db and Round(db.gold, 1), total = db and Round(db.totalGold, 1) })
        log.meta.played = Played()
        sessionStart = nil
    end
end)
