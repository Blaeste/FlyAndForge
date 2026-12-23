-- Fly & Forge : cœur de l'addon (base de données, callbacks, effets, actions, skins, ticker, hors-ligne).
-- Les mécaniques « vivantes » (rares, point faible, incantations, sorts, butin) sont dans Events.lua.
local ADDON, ns = ...
local L = ns.L or setmetatable({}, { __index = function(_, k) return k end })   -- V8 (repli : tests hors jeu)
local F = {}
ns.F = F
_G.FlyAndForge = F

local OFFLINE_MIN_SECONDS = 60   -- absence minimale pour un gain hors-ligne
local SAVE_INTERVAL = 10         -- mise à jour de lastSeen (secondes)
local MAX_TICK_DT = 10           -- un tick ne compte jamais plus de 10 s (écran de chargement, gel)

-- clé de bonus (Bonus:GetMultiplier) -> clé de stats
local BONUS_STAT = { taxi = "taxiGold", mount = "mountGold", queue = "queueGold",
    craft = "craftGold", fish = "fishGold" }   -- V7 : craft (tout métier) et pêche

function F:Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffcc33Fly & Forge|r: " .. tostring(msg))
end

---------------------------------------------------------------------------
-- Erreurs et callbacks
---------------------------------------------------------------------------
local reported = {}   -- une même erreur n'est signalée qu'une fois (TICK tourne 5x/s)

-- usage interne (Core + Events)
function F:ReportError(tag, err)
    local key = tostring(tag) .. ":" .. tostring(err)
    if reported[key] then return end
    reported[key] = true
    local handler = geterrorhandler and geterrorhandler()
    if handler then pcall(handler, err) else self:Print(L["erreur (%s) : %s"]:format(tostring(tag), tostring(err))) end
end

local callbacks = {}

function F:RegisterCallback(name, fn)
    if type(fn) ~= "function" then return end
    callbacks[name] = callbacks[name] or {}
    table.insert(callbacks[name], fn)
end

function F:Fire(name, ...)
    local list = callbacks[name]
    if not list then return end
    for _, fn in ipairs(list) do
        local ok, err = pcall(fn, ...)
        if not ok then self:ReportError(name, err) end
    end
end

---------------------------------------------------------------------------
-- Base de données : défauts posés un à un (une vieille sauvegarde ne casse jamais)
---------------------------------------------------------------------------
-- 0.9 : repère de fermeture complet (F:NoteWindowClosed) ?
local function ValidClose(c)
    if type(c) ~= "table" then return false end
    for _, k in ipairs({ "t", "life", "offline", "bosses", "zone", "cycles" }) do
        if type(c[k]) ~= "number" then return false end
    end
    return true
end

local function ApplyDefaults(db)
    if db.version == nil then db.version = 1 end
    if db.gold == nil then db.gold = 0 end
    if db.totalGold == nil then db.totalGold = 0 end
    if db.lifetimeGold == nil then db.lifetimeGold = 0 end
    if type(db.buildings) ~= "table" then db.buildings = {} end
    if db.bossIndex == nil then db.bossIndex = 1 end
    -- db.bossHP : nil = PV pleins, pas de défaut
    if db.bossKills == nil then db.bossKills = 0 end
    if db.shards == nil then db.shards = 0 end
    if db.prestiges == nil then db.prestiges = 0 end
    if db.clicks == nil then db.clicks = 0 end
    if db.lastSeen == nil then db.lastSeen = 0 end

    if type(db.stats) ~= "table" then db.stats = {} end
    local st = db.stats
    if st.taxiGold == nil then st.taxiGold = 0 end
    if st.mountGold == nil then st.mountGold = 0 end
    if st.queueGold == nil then st.queueGold = 0 end
    if st.craftGold == nil then st.craftGold = 0 end   -- V7
    if st.fishGold == nil then st.fishGold = 0 end     -- V7
    if st.offlineGold == nil then st.offlineGold = 0 end
    if st.clickGold == nil then st.clickGold = 0 end
    if st.mobGold == nil then st.mobGold = 0 end
    if st.mythicGold == nil then st.mythicGold = 0 end   -- V5.1

    -- V3 : zones et mobs (db.enemyHP : nil = PV pleins, pas de défaut)
    if db.zone == nil then db.zone = 1 end
    if db.mobKills == nil then db.mobKills = 0 end
    if db.fighting ~= "mob" and db.fighting ~= "boss" then db.fighting = "mob" end

    -- V2
    if type(db.upgrades) ~= "table" then db.upgrades = {} end
    if type(db.talents) ~= "table" then db.talents = {} end
    if db.shardsSpent == nil then db.shardsSpent = 0 end
    if type(db.items) ~= "table" then db.items = {} end
    if type(db.equipped) ~= "table" then db.equipped = {} end
    if db.nextItemId == nil then db.nextItemId = 1 end
    -- V4 §4 bis : l'emplacement « armor » (V2) devient « chest » (à chaque chargement, sans effet si déjà fait)
    for _, item in ipairs(db.items) do
        if type(item) == "table" and item.slot == "armor" then item.slot = "chest" end
    end
    local oldArmor = db.equipped.armor
    if oldArmor ~= nil then
        db.equipped.armor = nil
        if type(oldArmor) == "table" then
            oldArmor.slot = "chest"
            if db.equipped.chest == nil then
                db.equipped.chest = oldArmor
            else
                table.insert(db.items, oldArmor)   -- un torse est déjà équipé : l'ancienne armure va au sac
            end
        end
    end
    for _, item in pairs(db.equipped) do
        if type(item) == "table" and item.slot == "armor" then item.slot = "chest" end
    end
    if type(db.achievements) ~= "table" then db.achievements = {} end
    if type(db.spellReady) ~= "table" then db.spellReady = {} end
    if type(db.counters) ~= "table" then db.counters = {} end
    local c = db.counters
    if c.raresCaught == nil then c.raresCaught = 0 end
    if c.weakHits == nil then c.weakHits = 0 end
    if c.interrupts == nil then c.interrupts = 0 end
    if c.spellsCast == nil then c.spellsCast = 0 end
    if c.itemsLooted == nil then c.itemsLooted = 0 end
    if c.bossKillsTotal == nil then c.bossKillsTotal = 0 end
    if c.mobKills == nil then c.mobKills = 0 end
    if c.maxZone == nil then c.maxZone = 0 end
    if c.cycleMaxZone == nil then c.cycleMaxZone = 0 end   -- V7.1 : record de zone du cycle en cours

    -- V5 : fin de jeu
    if type(db.paragon) ~= "table" then db.paragon = {} end
    if db.relics == nil then db.relics = 0 end
    if db.relicsSpent == nil then db.relicsSpent = 0 end
    if type(db.relicTree) ~= "table" then db.relicTree = {} end
    if type(db.personal) ~= "table" then db.personal = {} end   -- V7 : améliorations « Personnage » [id] = niveau
    if db.ascensions == nil then db.ascensions = 0 end
    if db.ngBaseAtAscension == nil then db.ngBaseAtAscension = 0 end   -- V7 : NG+ = prestiges − ce champ
    if type(db.mythic) ~= "table" then db.mythic = {} end
    local my = db.mythic
    if my.key == nil then my.key = 2 end
    if my.best == nil then my.best = 0 end
    if my.runs == nil then my.runs = 0 end
    if my.timed == nil then my.timed = 0 end
    if type(db.collection) ~= "table" then db.collection = {} end
    for _, kind in ipairs({ "mounts", "pets", "titles" }) do
        if type(db.collection[kind]) ~= "table" then db.collection[kind] = {} end
    end
    if type(db.active) ~= "table" then db.active = {} end
    -- V7 : montures et mascottes actives en listes (l'ancien id unique devient une liste à 1 élément)
    for _, kind in ipairs({ "mount", "pet" }) do
        local v = db.active[kind]
        if type(v) ~= "table" then db.active[kind] = v ~= nil and { v } or {} end
    end

    if type(db.settings) ~= "table" then db.settings = {} end
    local s = db.settings
    if s.minimap == nil then s.minimap = true end
    if s.minimapAngle == nil then s.minimapAngle = 210 end
    -- s.point : nil = position par défaut, pas de défaut
    if s.shown == nil then s.shown = false end
    if s.hideInCombat == nil then s.hideInCombat = true end
    if s.floatingText == nil then s.floatingText = true end
    if s.scale == nil then s.scale = 1 end
    if s.offlineCapHours == nil then s.offlineCapHours = 8 end
    if s.skin == nil then s.skin = "auto" end
    if s.rareSound == nil then s.rareSound = true end
    if s.autoBoss == nil then s.autoBoss = true end
    if s.autoBuy == nil then s.autoBuy = true end
    if s.minimapSignal == nil then s.minimapSignal = true end   -- 0.9 : lueur du bouton minimap
    -- db.lastClose (0.9) : repère de la dernière fermeture de la fenêtre ; nil = pas de repère, pas de défaut
    if db.lastClose ~= nil and not ValidClose(db.lastClose) then db.lastClose = nil end
    if s.lang == nil then s.lang = "auto" end   -- V8 : "auto" | "fr" | "en" (appliqué au /reload)

    -- migration V1 -> V2 : les boss tués de la V1 comptent pour les hauts faits et déblocages
    if db.version < 2 then
        if c.bossKillsTotal < db.bossKills then c.bossKillsTotal = db.bossKills end
        db.version = 2
    end
    -- migration V2 -> V3 : la zone reprend le boss courant (les boss tués restent acquis).
    -- bossIndex et bossHP sont gardés mais plus lus.
    if db.version < 3 then
        local z = math.floor(tonumber(db.bossIndex) or 1)
        db.zone = z >= 1 and z or 1
        db.mobKills = 0
        db.fighting = "mob"
        db.enemyHP = nil
        db.version = 3
    end
    -- migration -> V5 : la plus haute zone connue devient counters.maxZone
    if db.version < 5 then
        local z = tonumber(db.zone) or 1
        if c.maxZone < z then c.maxZone = z end
        db.version = 5
    end
    -- migration -> V7 : les clés mythiques de l'ancienne courbe (jusqu'à +51) sont ramenées à +15 au plus
    if db.version < 7 then
        if (tonumber(my.key) or 2) > 15 then my.key = 15 end
        if (tonumber(my.best) or 0) > 15 then my.best = 15 end
        db.version = 7
    end
    -- migration -> V7.1 (version 8) : le record du cycle part de la zone actuelle (pas du record à vie)
    if db.version < 8 then
        c.cycleMaxZone = math.floor(tonumber(db.zone) or 1)
        db.version = 8
    end
end

---------------------------------------------------------------------------
-- Effets (cache)
---------------------------------------------------------------------------
local effCache

function F:GetEffects()
    if not effCache then
        effCache = ns.Econ.Effects(self.db)
    end
    return effCache
end

-- usage interne : à appeler après tout changement d'upgrades, talents, équipement ou hauts faits
function F:InvalidateEffects()
    effCache = nil
    self:Fire("EFFECTS_CHANGED")
    -- V7 (§4 ter) : le plafond des bâtiments peut avoir changé (boutique, talent, relique, respec)
    if self.db and ns.Econ and self.CheckBuildingsMaxed then self:CheckBuildingsMaxed() end
end

---------------------------------------------------------------------------
-- Multiplicateurs
---------------------------------------------------------------------------
-- Bonus.lua est chargé après Core : appel défensif. Le multiplicateur est recalculé
-- avec eff.bonus (celui que renvoie Bonus ne connaît que Data.BONUS).
function F:GetBonusMult()
    local B = ns.Bonus
    local active
    if B and B.GetMultiplier then
        local ok, _, a = pcall(B.GetMultiplier, B)
        if ok and type(a) == "table" then active = a end
    end
    if not active then return 1, {} end
    local mult = 1
    if self.db and ns.Econ then mult = ns.Econ.BonusMult(active, self:GetEffects()) end
    return mult, active
end

local function BuffMults()
    local E = ns.Events
    if E and E.BuffMults then return E:BuffMults() end
    return 1, 1
end

-- -> gpsMultTotal, clickMultTotal (temps mort × buffs)
function F:GetMults()
    local bonus = self:GetBonusMult()
    local g, c = BuffMults()
    return bonus * g, bonus * c
end

---------------------------------------------------------------------------
-- Boss tué (tick, clic, point faible, autoclic) : point d'entrée unique
---------------------------------------------------------------------------
-- usage interne : tier = palier du boss tué (lu AVANT le coup)
local instantKill = false   -- V6.1 : vrai pendant un kill instantané en idle (5e argument de BOSS_KILLED)

function F:OnBossKilled(def, reward, tier)
    self:Fire("BOSS_KILLED", def, reward, tier, nil, instantKill or nil)   -- (def, reward, tier, essai, auto)
    local E = ns.Events
    if E and E.OnBossKilled then
        local ok, err = pcall(E.OnBossKilled, E, def, reward, tier)
        if not ok then self:ReportError("OnBossKilled", err) end
    end
    self:CheckCollections({ event = "boss", id = def and def.id })   -- V5
end

---------------------------------------------------------------------------
-- Zones, mobs et boss à chrono (V3)
---------------------------------------------------------------------------
local bossEnds        -- GetTime() de fin du chrono ; nil hors combat de boss
local lastBossFail    -- GetTime() du dernier échec (V3.1)
local AUTO_RETRY_DELAY = 20   -- s minimum entre un échec et un relancement automatique
local AUTO_CHECK_EVERY = 5    -- s entre deux vérifications pendant le farm à 100/100
local lastAutoCheck, wasWatching = 0, false

local function ZoneSize() return ns.Data.ZONE_SIZE or 100 end

local function ResetBossState() bossEnds, lastBossFail = nil, nil end   -- V5 (Ascension)

local function InMythic() return F.db.mythic and F.db.mythic.run ~= nil end

-- V6 : combat de boss d'essai (/ff test boss). La progression normale est sauvegardée dans db.trialBoss
-- (persistée : un relog la restaure) et rétablie telle quelle à la fin (kill, échec, abandon).
local function TrialActive() return F.db ~= nil and F.db.trialBoss ~= nil end

local function RestoreTrial()
    local db = F.db
    local t = db and db.trialBoss
    if not t then return false end
    db.zone, db.mobKills, db.fighting, db.enemyHP = t.zone, t.mobKills, t.fighting, t.enemyHP
    db.trialBoss, db.bossMaxHP = nil, nil
    bossEnds = nil
    return true
end

local function ZoneName(zoneDef, zone)
    return zoneDef and zoneDef.name or L["Zone %s"]:format(tostring(zone))
end

-- -> CurrentEnemy + zoneName, mobKills, zoneSize, bossEnds, canChallenge
function F:GetEnemy()
    local db = self.db
    if not db or not ns.Econ then return nil end
    local e = ns.Econ.CurrentEnemy(db, self:GetEffects())
    e.zoneName = ZoneName(e.zoneDef, e.zone)
    e.mobKills = db.mobKills
    e.zoneSize = ZoneSize()
    e.bossEnds = db.fighting == "boss" and bossEnds or nil
    e.canChallenge = db.fighting == "mob" and db.mobKills >= ZoneSize() and not InMythic()
    e.trial = TrialActive() or nil   -- V6 : combat d'essai
    if e.mythic then   -- V5 : course mythique en cours
        e.mythic = self:MythicInfo()
        e.zoneName = e.dungeonDef and e.dungeonDef.name or L["Donjon mythique"]
        e.bossEnds = nil
    end
    return e
end

-- usage interne : lance le combat de boss et son chrono
function F:StartBossFight()
    local db = self.db
    local _, clickMult = self:GetMults()
    ns.Econ.StartBoss(db, ns.Econ.BossFightHP(db, clickMult, self:GetEffects()))   -- V7.2 : PV max figés (plancher)
    bossEnds = GetTime() + ns.Econ.BossTimer(db, self:GetEffects())   -- V4 : + eff.bossTimerAdd
    self:RefillResourceForBoss()   -- V7.2 : plein de ressource juste avant BOSS_CHALLENGE
    self:Fire("BOSS_CHALLENGE", self:GetEnemy(), bossEnds, TrialActive() or nil)   -- 3e argument : essai (V6)
end

-- V6 : combat d'essai sur le boss de la zone courante, même avant 100/100. Comme un vrai combat
-- (points faibles, chrono, coût, incantations), mais sans effet durable. -> ok, raison
function F:StartBossTrial()
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    if InMythic() then return false, L["Impossible pendant une clé mythique."] end
    if db.fighting == "boss" or TrialActive() then return false, L["Un combat de boss est déjà en cours."] end
    db.trialBoss = { zone = db.zone, mobKills = db.mobKills, fighting = db.fighting, enemyHP = db.enemyHP }
    self:StartBossFight()
    self:Print(L["Combat d'essai : vise les points faibles ! (aucun effet sur ta progression)"])
    return true
end

-- V6.1 : /ff abandon -> F:Abandon() : abandonne la clé mythique en cours, sinon le combat de boss d'essai.
-- -> "mythic" | "trial" | false
function F:Abandon()
    if InMythic() then return self:AbandonMythic() and "mythic" or false end
    if TrialActive() then return self:AbandonBossTrial() and "trial" or false end
    return false
end

function F:AbandonTrialBoss() return self:AbandonBossTrial() end   -- alias (SPEC_V6_1 §2.3)

-- V6 : abandon d'un combat d'essai -> BOSS_FAILED(enemy, true)
function F:AbandonBossTrial()
    if not TrialActive() then return false end
    local enemy = self:GetEnemy()
    RestoreTrial()
    self:Fire("BOSS_FAILED", enemy, true)
    return true
end

function F:ChallengeBoss()
    local db = self.db
    if not db or db.fighting ~= "mob" or db.mobKills < ZoneSize() or InMythic() then return false end
    self:StartBossFight()
    return true
end

-- usage interne : chrono vérifié à chaque tick
local function CheckBossTimer(now)
    local db = F.db
    if db.fighting ~= "boss" then bossEnds = nil return end
    if not bossEnds then   -- combat sans chrono (ne devrait pas arriver) : on en démarre un
        bossEnds = now + ns.Econ.BossTimer(db, F:GetEffects())
        return
    end
    if now >= bossEnds and TrialActive() then   -- V6 : essai raté, progression restaurée telle quelle
        local enemy = F:GetEnemy()
        RestoreTrial()
        F:Fire("BOSS_FAILED", enemy, true)
        F:Print(L["Combat d'essai : le boss t'échappe."])
        return
    end
    if now >= bossEnds then
        local enemy = F:GetEnemy()
        ns.Econ.FailBoss(db)
        bossEnds = nil
        lastBossFail = now
        F:Fire("BOSS_FAILED", enemy)
    end
end

-- V3.1 : le joueur regarde-t-il ? (fenêtre ouverte et hors combat)
local function PlayerWatching()
    local UI = ns.UI
    if not UI or not UI.IsShown then return false end
    local ok, shown = pcall(UI.IsShown, UI)
    if not ok or not shown then return false end
    if InCombatLockdown and InCombatLockdown() then return false end
    return true
end

-- V3.1 : démarrage automatique du boss au 100e mob (settings.autoBoss), seulement si le joueur
-- regarde OU si la production passive le tue à coup sûr. Sinon : farm à 100/100.
-- Jamais moins de AUTO_RETRY_DELAY s après un échec (pas de boucle d'échecs en vol).
-- V6 : en idle (fenêtre fermée), un boss gagnable à coup sûr est tué instantanément :
-- BOSS_KILLED, butin, zone suivante, sans fenêtre ni chrono.
local function KillBossInstant()
    local db = F.db
    local _, tier = ns.Econ.CurrentBoss(db)
    ns.Econ.StartBoss(db)
    local prevKills, prevGold = db.mobKills, db.stats.mobGold or 0
    local kills, gold, killed, before = ns.Econ.DamageEnemy(db, math.huge, F:GetEffects())
    instantKill = true
    local ok, err = pcall(F.AfterHit, F, prevKills, prevGold, killed, gold, before.def, kills, tier)
    instantKill = false
    if not ok then F:ReportError("KillBossInstant", err) end
    F:Fire("GOLD_CHANGED", db.gold)
end

local function TryAutoBoss(now)
    local db = F.db
    if ns.Tutorial and ns.Tutorial:IsActive() then return false end   -- les clics sont pris par la visite : le boss attend
    if not db.settings.autoBoss or db.fighting ~= "mob" or db.mobKills < ZoneSize() or InMythic() then return false end
    if lastBossFail and now - lastBossFail < AUTO_RETRY_DELAY then return false end
    if PlayerWatching() then
        F:StartBossFight()   -- fenêtre ouverte : combat aux points faibles
        return true
    end
    local gpsMult = F:GetMults()
    if not ns.Econ.CanAutoWinBoss(db, gpsMult, F:GetEffects()) then return false end
    KillBossInstant()
    return true
end

-- usage interne : suite commune d'un tick ou d'un clic (Econ.Tick / Econ.Click)
-- prevMobKills et prevMobGold sont lus AVANT l'appel ; tier = palier de la zone avant l'appel.
function F:AfterHit(prevMobKills, prevMobGold, killed, reward, def, mobKills, tier)
    local db = self.db
    if mobKills and mobKills > 0 then
        self:Fire("MOBS_KILLED", mobKills, (db.stats.mobGold or 0) - prevMobGold)
    end
    if killed then
        bossEnds = nil
        self:OnBossKilled(def, reward, tier)
        local zoneDef = ns.Econ.ZoneInfo(db.zone)
        self:Fire("ZONE_CHANGED", db.zone, ZoneName(zoneDef, db.zone))
    elseif prevMobKills < ZoneSize() and db.mobKills >= ZoneSize() then
        TryAutoBoss(GetTime())   -- 100e mob : boss si le joueur regarde ou si la prod suffit
    end
    self:FinishMythicIfDone()   -- V5 : boss mythique tué
end

-- usage interne : un clic quelconque (joueur, point faible, autoclic). Ne déclenche pas GOLD_CHANGED.
-- -> value, killed, reward, def, mobKills
function F:DoClick(critMult)
    local db = self.db
    local _, clickMult = self:GetMults()
    local _, tier = ns.Econ.CurrentBoss(db)
    local prevKills, prevGold = db.mobKills, db.stats.mobGold or 0
    local value, killed, reward, def, kills = ns.Econ.Click(db, clickMult, self:GetEffects(), critMult)
    self:AfterHit(prevKills, prevGold, killed, reward, def, kills, tier)
    return value, killed, reward, def, kills
end

---------------------------------------------------------------------------
-- Ressource de clic (V4) : en mémoire seulement, pleine au login
---------------------------------------------------------------------------
local resCur                                  -- nil = pleine
local resDirty = false
local lastResFire, lastEmptyFire = -math.huge, -math.huge
local RES_FIRE_EVERY = 0.1                    -- RESOURCE_CHANGED : au plus ~10 par seconde
local EMPTY_FIRE_EVERY = 0.5                  -- RESOURCE_EMPTY : au plus 1 toutes les 0,5 s
local exhaustedUntil                          -- V4.2 : GetTime() de fin d'épuisement (régén bloquée) ; nil sinon

local function ResStats()
    return ns.Econ.ResourceStats(F.db, F:GetEffects())
end

local function CurRes(max)
    if resCur == nil or resCur > max then return max end
    return resCur
end

-- émet RESOURCE_CHANGED si la valeur a changé et que le délai est passé (sinon au tick suivant)
local function FlushResource(now, force)
    if not resDirty then return end
    if not force and now - lastResFire < RES_FIRE_EVERY then return end
    resDirty, lastResFire = false, now
    local max = ResStats()
    F:Fire("RESOURCE_CHANGED", CurRes(max), max)
end

local function RefillResource()
    resCur, resDirty, exhaustedUntil = nil, true, nil
end

-- V7.2 : plein de ressource à l'apparition d'un boss (zone, clé, essai) : max, épuisement annulé,
-- RESOURCE_CHANGED émis tout de suite
function F:RefillResourceForBoss()
    RefillResource()
    FlushResource(GetTime(), true)
end

-- V4.2 : pendant l'épuisement, aucune régénération ; à la sortie, seule la part de dt
-- postérieure à exhaustedUntil compte (et RESOURCE_CHANGED reprend).
local function RegenResource(now, dt)
    if exhaustedUntil then
        if now < exhaustedUntil then return end
        local after = now - exhaustedUntil
        if after < dt then dt = after end
        exhaustedUntil = nil
        resDirty = true
    end
    if resCur ~= nil then
        local max, regen = ResStats()
        local v = resCur + regen * dt
        if v >= max then resCur = nil else resCur = v end
        resDirty = true
    end
    FlushResource(now)
end

-- -> { cur, max, regen, cost, name, color, exhausted, exhaustedUntil }
-- name/color selon RESOURCE_SKINS et la classe du perso ; exhaustedUntil en GetTime() (nil hors épuisement)
function F:GetResource()
    if not self.db or not ns.Econ then return nil end
    local max, regen, cost = ResStats()
    local untilT = exhaustedUntil and GetTime() < exhaustedUntil and exhaustedUntil or nil
    local skins = ns.Data.RESOURCE_SKINS or {}
    local class = self:GetSkin().class
    local skin = (class and skins[class]) or skins.default or {}
    local c = type(skin.color) == "table" and skin.color or { 0.20, 0.45, 1.00 }
    return {
        cur = CurRes(max), max = max, regen = regen, cost = cost,
        name = skin.name or L["Mana"],
        color = { c[1], c[2], c[3], r = c[1], g = c[2], b = c[3] },
        exhausted = untilT ~= nil,
        exhaustedUntil = untilT,
    }
end

---------------------------------------------------------------------------
-- Actions du joueur
---------------------------------------------------------------------------
-- -> value, killed, reward, def, mobKills  OU  nil, "noresource"
-- Coûte `cost` de ressource ; critique possible (Econ.RollCrit). Point faible, Lame-tempête
-- et rares passent par F:DoClick et ne coûtent rien.
-- coût d'un clic payant (clic, point faible du boss) -> true | nil, "noresource"
-- V4.2 : si ce clic laisse moins que le coût d'un clic -> épuisement (V6 : durée aléatoire)
local function SpendClick(now)
    local db = F.db
    local max, _, cost = ResStats()
    local cur = CurRes(max)
    if cur < cost then
        if now - lastEmptyFire >= EMPTY_FIRE_EVERY then
            lastEmptyFire = now
            F:Fire("RESOURCE_EMPTY")
        end
        return nil, "noresource"
    end
    resCur, resDirty = cur - cost, true
    if resCur < cost and not exhaustedUntil then
        local delay = ns.Econ.ExhaustDelay(db, F:GetEffects())
        exhaustedUntil = now + delay
        F:Fire("RESOURCE_EXHAUSTED", delay)
    end
    return true
end

-- critique d'un clic payant (V5 : + affixe mythique critChanceAdd)
local function RollClickCrit(db)
    local critEff = F:GetEffects()
    local critAdd = ns.Econ.AffixAdd(ns.Econ.RunAffixes(db), "critChanceAdd")
    if critAdd ~= 0 then
        critEff = { critChance = (critEff.critChance or 0) + critAdd, critMult = critEff.critMult }
    end
    return ns.Econ.RollCrit(critEff)
end

-- V6 : pendant un boss, le clic est refusé sans coût (nil, "boss") : seuls les points faibles blessent le boss
function F:Click()
    local db = self.db
    if not db then return nil, "notready" end
    if ns.Econ.IsBossStage(db) then return nil, "boss" end
    local now = GetTime()
    local spent, why = SpendClick(now)
    if not spent then return nil, why end
    local crit = RollClickCrit(db)
    local value, killed, reward, def, kills = self:DoClick(crit)
    if crit > 1 then self:Fire("CLICK_CRIT", value, crit) end
    self:Fire("GOLD_CHANGED", db.gold)
    FlushResource(now)
    return value, killed, reward, def, kills
end

---------------------------------------------------------------------------
-- V6 : points faibles du boss (seul moyen de le blesser)
---------------------------------------------------------------------------
local bossSpots, nextSpotId, spotIn = {}, 1, nil
local GOLDEN_CHANCE, GOLDEN_MULT = 0.10, 3

local function SpotCfg() return ns.Data.BOSS_SPOTS or {} end
local function SpotRand(a, b) return a + math.random() * (b - a) end

-- usage interne (et tests) : fait apparaître un point ; golden = nil -> 10 % de chance
function F:SpawnBossSpot(golden)
    local S = SpotCfg()
    if golden == nil then golden = math.random() < GOLDEN_CHANCE end
    local spot = {
        id = nextSpotId, x = SpotRand(0.12, 0.88), y = SpotRand(0.12, 0.88),
        expires = GetTime() + (S.duration or 1.1), golden = golden and true or false,
    }
    nextSpotId = nextSpotId + 1
    table.insert(bossSpots, spot)
    self:Fire("BOSS_SPOT_SHOW", spot)
    return spot
end

local function FindSpot(id)
    for i, s in ipairs(bossSpots) do
        if s.id == id then return i, s end
    end
    return nil
end

local function HideSpot(index, hit, value)
    local spot = table.remove(bossSpots, index)
    if spot then F:Fire("BOSS_SPOT_HIDE", spot, hit and true or false, value or 0) end
end

local function ClearBossSpots()
    for i = #bossSpots, 1, -1 do HideSpot(i, false, 0) end
    spotIn = nil
end

-- tick : expirations, apparitions (intervalMin..Max, maxActive) pendant un boss ; nettoyage sinon
local function UpdateBossSpots(now, dt)
    if not ns.Econ.IsBossStage(F.db) then
        if #bossSpots > 0 then ClearBossSpots() end
        spotIn = nil
        return
    end
    for i = #bossSpots, 1, -1 do
        if now >= bossSpots[i].expires then HideSpot(i, false, 0) end
    end
    local S = SpotCfg()
    local lo, hi = S.intervalMin or 0.45, S.intervalMax or 0.9
    if not spotIn then spotIn = SpotRand(lo, hi) end
    spotIn = spotIn - dt
    local n = 0
    while spotIn <= 0 and n < 10 do
        n = n + 1
        if #bossSpots < (S.maxActive or 3) then F:SpawnBossSpot() end
        spotIn = spotIn + SpotRand(lo, hi)
    end
end

-- -> { {id, x, y, expires, golden}, ... }  (x, y ∈ [0,12 ; 0,88], expires en GetTime())
function F:GetBossSpots()
    local out = {}
    for i, s in ipairs(bossSpots) do out[i] = s end
    return out
end

-- -> dégâts | nil (point expiré ou inconnu) | nil, "noresource" | nil, "noboss"
-- Coûte un clic si BOSS_SPOTS.costsResource (défaut vrai, épuisement compris) ; critique possible ;
-- rapporte l'or d'un clic ; point doré : dégâts x3.
function F:HitBossSpot(id)
    local db = self.db
    if not db or not ns.Econ.IsBossStage(db) then return nil, "noboss" end
    local now = GetTime()
    local index, spot = FindSpot(id)
    if not spot then return nil end
    if now >= spot.expires then
        HideSpot(index, false, 0)
        return nil
    end
    if SpotCfg().costsResource ~= false then
        local spent, why = SpendClick(now)
        if not spent then return nil, why end
    end
    local eff = self:GetEffects()
    local _, clickMult = self:GetMults()
    local crit = RollClickCrit(db)
    local dmg = ns.Econ.BossSpotDamage(db, clickMult, eff, crit) * (spot.golden and GOLDEN_MULT or 1)
    if TrialActive() then   -- V6 : combat d'essai : ni or, ni clics, ni zone, ni butin
        local enemy = ns.Econ.CurrentEnemy(db, eff)
        local _, tier = ns.Econ.CurrentBoss(db)
        index = FindSpot(id)
        if index then HideSpot(index, true, dmg) end
        if crit > 1 then self:Fire("CLICK_CRIT", dmg, crit) end
        local hp = enemy.hp - dmg
        if hp > 0 then
            db.enemyHP = hp
        else
            RestoreTrial()
            ClearBossSpots()
            self:Fire("BOSS_KILLED", enemy.def, 0, tier, true)   -- 4e argument : essai
            self:Print(L["Combat d'essai : boss vaincu !"])
        end
        FlushResource(now)
        return dmg
    end
    if not (db.mythic.run and db.mythic.run.test) then   -- course mythique d'essai : ni or ni clic compté
        db.clicks = (db.clicks or 0) + 1
        ns.Econ.AddGold(db, ns.Econ.ClickValue(db, clickMult, eff) * crit, "clickGold")
    end
    local _, tier = ns.Econ.CurrentBoss(db)
    local prevKills, prevGold = db.mobKills, db.stats.mobGold or 0
    local kills, gold, killed, before = ns.Econ.DamageEnemy(db, dmg, eff)
    index = FindSpot(id)
    if index then HideSpot(index, true, dmg) end
    if crit > 1 then self:Fire("CLICK_CRIT", dmg, crit) end
    self:AfterHit(prevKills, prevGold, killed, gold, before.def, kills, tier)
    if not ns.Econ.IsBossStage(db) then ClearBossSpots() end   -- boss mort (zone ou mythique)
    self:Fire("GOLD_CHANGED", db.gold)
    FlushResource(now)
    return dmg
end

function F:Buy(id, n)
    local db = self.db
    if not db then return false end
    local goldBefore = db.gold
    local ok, before, after, bought = ns.Econ.Buy(db, id, n or 1)
    if not ok then return false end
    self:Fire("BUILDING_BOUGHT", id, db.buildings[id], bought or n or 1, goldBefore - db.gold)   -- n (réel, V7), coût : V6.1
    local tiers = ns.Data.TIERS or {}
    for i = (before or 0) + 1, after or 0 do
        local _, _, name = ns.Econ.BuildingTier(id, tiers[i].count)
        self:Fire("TIER_REACHED", id, i, name)
    end
    self:Fire("GOLD_CHANGED", db.gold)
    self:CheckBuildingsMaxed()
    return true
end

-- V7 : BUILDINGS_MAXED une seule fois par plafond atteint ; de nouveau après un prestige, une Ascension,
-- un HardReset (db.maxedAtCap remis à nil) ou une hausse du plafond (valeur différente).
function F:CheckBuildingsMaxed()
    local db = self.db
    if not db then return false end
    local eff = self:GetEffects()
    if not ns.Econ.AllBuildingsMaxed(db, eff) then return false end
    local cap = ns.Econ.BuildingCap(db, eff)
    if db.maxedAtCap == cap then return false end
    db.maxedAtCap = cap
    self:Fire("BUILDINGS_MAXED", cap)
    return true
end

function F:Prestige()
    local db = self.db
    if not db then return 0 end
    RestoreTrial()   -- V6 : un combat d'essai en cours est clos avant le prestige
    local totalBefore, zoneBefore = db.totalGold, db.zone
    local gained = ns.Econ.Prestige(db, self:GetEffects())   -- V5 : shardsMult, keepUpgrades, startZone, startGold
    if gained > 0 then
        bossEnds, lastBossFail = nil, nil   -- retour en zone 1, aux mobs
        db.maxedAtCap = nil                 -- V7 : BUILDINGS_MAXED pourra être émis à nouveau
        self:InvalidateEffects()   -- les upgrades sont remises à zéro
        self:Fire("PRESTIGE", gained, db.shards, totalBefore, zoneBefore)   -- or cumulé et zone d'avant : V6.1
        self:Fire("GOLD_CHANGED", db.gold)
    end
    return gained
end

-- Tout remettre à zéro sauf les réglages. La table est vidée sur place pour que
-- toute référence à F.db reste valide.
function F:HardReset()
    local db = self.db
    if not db then return end
    for k in pairs(db) do
        if k ~= "settings" then db[k] = nil end
    end
    ApplyDefaults(db)
    db.lastSeen = time()
    bossEnds, lastBossFail = nil, nil
    RefillResource()
    local E = ns.Events
    if E and E.Reset then pcall(E.Reset, E) end
    self:InvalidateEffects()
    self:Fire("RESET")
    self:Fire("GOLD_CHANGED", db.gold)
    -- 0.9 : fenêtre fermée (pas seulement cachée par un combat) : le résumé repart d'ici
    local UI = ns.UI
    if not (UI and UI.IsShown and (UI:IsShown() or UI.reopenAfterCombat)) then self:NoteWindowClosed() end
end

-- V8 : langue choisie ("auto" | "fr" | "en"), enregistrée dans db.settings.lang, appliquée au /reload.
-- -> ok, resolved ("fr" | "en") ; false si la valeur est refusée
function F:SetLanguageSetting(lang)
    local db = self.db
    if not db then return false end
    if lang ~= "auto" and lang ~= "fr" and lang ~= "en" then return false end
    db.settings.lang = lang
    return true, ns.ResolveLang(lang)
end

---------------------------------------------------------------------------
-- Boutique, talents
---------------------------------------------------------------------------
-- V7 : amélioration « Personnage » (n niveaux, plafonnés à maxLevel) -> ok
-- PERSONAL_BOUGHT(id, niveau, nAchetés, coût) ; l'achat auto (relique) n'y touche pas
function F:BuyPersonal(id, n)
    local db = self.db
    if not db or not ns.Econ then return false end
    local ok, level, bought, cost = ns.Econ.BuyPersonal(db, id, n or 1)
    if not ok then return false end
    self:InvalidateEffects()
    self:Fire("PERSONAL_BOUGHT", id, level, bought, cost)
    self:Fire("GOLD_CHANGED", db.gold)
    return true
end

function F:BuyUpgrade(id)
    local db = self.db
    local goldBefore = db and db.gold
    if not db or not ns.Econ.BuyUpgrade(db, id) then return false end
    self:InvalidateEffects()
    self:Fire("UPGRADE_BOUGHT", id, goldBefore - db.gold)   -- coût : V6.1
    self:Fire("GOLD_CHANGED", db.gold)
    return true
end

function F:LearnTalent(id)
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    local ok, reason = ns.Econ.CanLearnTalent(db, id)
    if not ok then return false, reason end
    local spentBefore = db.shardsSpent or 0
    ns.Econ.LearnTalent(db, id)
    self:InvalidateEffects()
    self:Fire("TALENT_LEARNED", id, db.talents[id], (db.shardsSpent or 0) - spentBefore)   -- coût : V6.1
    return true
end

function F:RespecTalents()
    local db = self.db
    if not db then return 0 end
    local refunded = ns.Econ.RespecTalents(db)
    self:InvalidateEffects()
    self:Fire("TALENTS_RESET", refunded)
    return refunded
end

---------------------------------------------------------------------------
-- Équipement et sac
---------------------------------------------------------------------------
local function FindInBag(db, uid)
    for i, item in ipairs(db.items) do
        if item.uid == uid then return i, item end
    end
    return nil
end

local function Score(item)
    local L = ns.Loot
    if L and L.Score then
        local ok, s = pcall(L.Score, item)
        if ok and type(s) == "number" then return s end
    end
    return (item.rarity or 0) * 1000 + (item.ilvl or 0)
end

-- usage interne : valeur de revente (Loot.SellValue, sinon même formule en secours)
function F:SellValue(item)
    local L = ns.Loot
    local eff = self:GetEffects()
    if L and L.SellValue then
        local ok, g = pcall(L.SellValue, self.db, item, eff)
        if ok and type(g) == "number" then return g end
    end
    local secs = ((ns.Data.LOOT or {}).sellGpsSeconds or {})[item.rarity or 2] or 30
    local g = secs * ns.Econ.GPS(self.db, 1, eff)
    if g < 10 then g = 10 end
    return g
end

local function SellAt(db, index)
    local item = table.remove(db.items, index)
    local gold = F:SellValue(item)
    ns.Econ.AddGold(db, gold)
    F:Fire("ITEM_SOLD", item, gold)
    return gold
end

-- usage interne (butin des boss, rares « loot », /ff test loot) : sac plein = le plus faible est vendu
-- source (V6.1, facultatif) : "boss" | "mythic" | "rare" | "test" -> 2e argument de ITEM_LOOTED
function F:AddItem(item, source)
    local db = self.db
    if not db or type(item) ~= "table" then return end
    table.insert(db.items, item)
    db.counters.itemsLooted = (db.counters.itemsLooted or 0) + 1
    self:Fire("ITEM_LOOTED", item, source)
    local bagSize = (ns.Data.LOOT or {}).bagSize or 24
    local sold = false
    while #db.items > bagSize do
        local worst, worstScore = 1, Score(db.items[1])
        for i = 2, #db.items do
            local s = Score(db.items[i])
            if s < worstScore then worst, worstScore = i, s end
        end
        SellAt(db, worst)
        sold = true
    end
    if sold then self:Fire("GOLD_CHANGED", db.gold) end
end

function F:EquipItem(uid)
    local db = self.db
    if not db then return false end
    local index, item = FindInBag(db, uid)
    if not index or not item.slot then return false end
    table.remove(db.items, index)
    local slot = item.slot
    local old = db.equipped[slot]
    db.equipped[slot] = item
    if old then table.insert(db.items, old) end   -- une place vient de se libérer
    self:InvalidateEffects()
    self:Fire("ITEM_EQUIPPED", item, slot, old)
    return true
end

function F:SellItem(uid)
    local db = self.db
    if not db then return 0 end
    local index = FindInBag(db, uid)
    if not index then return 0 end
    local gold = SellAt(db, index)
    self:Fire("GOLD_CHANGED", db.gold)
    return gold
end

-- vend les objets du sac de rareté <= maxRarity -> count, gold
function F:SellJunk(maxRarity)
    local db = self.db
    if not db then return 0, 0 end
    maxRarity = maxRarity or 2
    local count, gold = 0, 0
    for i = #db.items, 1, -1 do
        if (db.items[i].rarity or 0) <= maxRarity then
            gold = gold + SellAt(db, i)
            count = count + 1
        end
    end
    if count > 0 then self:Fire("GOLD_CHANGED", db.gold) end
    return count, gold
end

---------------------------------------------------------------------------
-- V5 : Parangon, Ascension, reliques, mythiques, collections, achat auto
---------------------------------------------------------------------------
local mythicStart   -- GetTime() du début de la course en cours (le relog abandonne la course)

local function WeekIndex() return math.floor(time() / 604800) end

local function SafeCallName()
    local ok, n = pcall(UnitName, "player")
    if ok and type(n) == "string" and n ~= "" then return n end
    return L["Toi"]
end

local function AffixDefs(ids)
    local out = {}
    for _, id in ipairs(ids or {}) do
        local def = ns.Econ.AffixDef(id)
        if def then out[#out + 1] = def end
    end
    return out
end

-- Collections : débloque ce qui doit l'être (ctx : voir Econ.CheckCollections) -> liste
function F:CheckCollections(ctx)
    local db = self.db
    if not db then return {} end
    local new = ns.Econ.CheckCollections(db, ctx)
    if #new > 0 then
        self:InvalidateEffects()
        for _, n in ipairs(new) do self:Fire("COLLECTION_UNLOCKED", n.kind, n.def) end
    end
    return new
end

local ACTIVE_KIND = { mount = "mounts", pet = "pets", title = "titles" }

-- V7 : kind = "mount" | "pet" | "title". BASCULE : un élément actif est retiré, sinon il est ajouté ;
-- si c'est plein (Econ.ActiveSlots), le plus ancien est remplacé. id = nil : tout retirer pour ce kind.
-- Seul un élément possédé peut être activé. Titre : 1 seul, gardé comme id (db.active.title).
function F:SetActive(kind, id)
    local db = self.db
    local coll = ACTIVE_KIND[kind]
    if not db or not coll then return false end
    if id ~= nil and not (db.collection[coll] and db.collection[coll][id]) then return false end
    if kind == "title" then
        if id ~= nil and db.active.title == id then id = nil end   -- bascule
        db.active.title = id
    else
        local list = db.active[kind]
        if type(list) ~= "table" then list = {} db.active[kind] = list end
        if id == nil then
            for i = #list, 1, -1 do list[i] = nil end
        else
            local found
            for i, v in ipairs(list) do if v == id then found = i end end
            if found then
                table.remove(list, found)
            else
                local slots = ns.Econ.ActiveSlots(db, self:GetEffects(), kind)
                while #list >= slots do table.remove(list, 1) end   -- remplace le plus ancien
                list[#list + 1] = id
            end
        end
        self:InvalidateEffects()   -- activeBonus
    end
    self:Fire("ACTIVE_CHANGED", kind, id)
    return true
end

-- V7 : l'élément est-il actif ?
function F:IsActive(kind, id)
    local db = self.db
    if not db or id == nil then return false end
    if kind == "title" then return db.active.title == id end
    for _, v in ipairs(type(db.active[kind]) == "table" and db.active[kind] or {}) do
        if v == id then return true end
    end
    return false
end

-- V7 : liste (copie) des éléments actifs d'un kind ; titre : { id } ou {}
function F:GetActive(kind)
    local db = self.db
    local out = {}
    if not db then return out end
    if kind == "title" then
        if db.active.title then out[1] = db.active.title end
        return out
    end
    for i, v in ipairs(type(db.active[kind]) == "table" and db.active[kind] or {}) do out[i] = v end
    return out
end

-- -> "Blaeste le Maître-forge" | nil
-- V6 : couleur d'un titre : def.color = {r,g,b} (ou {r=,g=,b=}), sinon def.rarity (1 blanc .. 5 orange)
local RARITY_RGB = {
    -- couleurs de qualité WoW : ffffff, 1eff00, 0070dd, a335ee, ff8000
    [1] = { 1, 1, 1 }, [2] = { 30 / 255, 1, 0 }, [3] = { 0, 112 / 255, 221 / 255 },
    [4] = { 163 / 255, 53 / 255, 238 / 255 }, [5] = { 1, 128 / 255, 0 },
}
local function TitleColor(def)
    local c = def.color
    if type(c) == "table" then
        local r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
        if r and g and b then return { r, g, b } end
    end
    local rc = RARITY_RGB[tonumber(def.rarity) or 0]
    if rc then return { rc[1], rc[2], rc[3] } end
    return nil
end

local function Hex(v)
    v = math.floor(math.max(0, math.min(1, v)) * 255 + 0.5)
    return string.format("%02x", v)
end

-- -> { id, text (sans couleur), coloredText, rarity, color = {r,g,b} | nil, style } | nil
function F:GetTitleInfo()
    local db = self.db
    local id = db and db.active and db.active.title
    if not id or not (db.collection.titles and db.collection.titles[id]) then return nil end
    local def = ns.Econ.CollectionDef("titles", id)
    if not def or type(def.name) ~= "string" then return nil end
    local name = SafeCallName()
    local text = def.name:gsub("%%s", function() return name end)
    local color = TitleColor(def)
    local colored = text
    if color then colored = "|cff" .. Hex(color[1]) .. Hex(color[2]) .. Hex(color[3]) .. text .. "|r" end
    return { id = id, text = text, coloredText = colored, rarity = def.rarity, color = color, style = def.style }
end

-- -> "|cffa335eeBlaeste le Maître-forge|r" (coloré selon rarity ou color) | nil
function F:GetTitleText()
    local info = self:GetTitleInfo()
    return info and info.coloredText or nil
end

-- Parangon / Ascension / reliques -----------------------------------------
function F:LearnParagon(id)
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    local spentBefore = db.shardsSpent or 0
    local ok, reason = ns.Econ.LearnParagon(db, id)
    if not ok then return false, reason end
    self:InvalidateEffects()
    self:Fire("PARAGON_LEARNED", id, db.paragon[id], (db.shardsSpent or 0) - spentBefore)   -- coût : V6.1
    self:CheckCollections({ event = "paragon" })
    return true
end

function F:Ascend()
    local db = self.db
    if not db then return 0 end
    local ok = ns.Econ.CanAscend(db)
    if not ok then return 0 end
    RestoreTrial()   -- V6
    local shardsBefore = db.shards
    local gained = ns.Econ.Ascend(db, self:GetEffects())
    ResetBossState()
    db.maxedAtCap = nil   -- V7
    self:InvalidateEffects()
    self:Fire("ASCENDED", gained, db.relics, shardsBefore)   -- éclats d'avant : V6.1
    self:Fire("GOLD_CHANGED", db.gold)
    self:CheckCollections({ event = "ascension" })
    return gained
end

function F:LearnRelic(id)
    local db = self.db
    if not db then return false, L["Pas encore chargé."] end
    local ok, reason = ns.Econ.CanLearnRelic(db, id)
    if not ok then return false, reason end
    local spentBefore = db.relicsSpent or 0
    ns.Econ.LearnRelic(db, id)
    self:InvalidateEffects()
    self:Fire("RELIC_LEARNED", id, db.relicTree[id], (db.relicsSpent or 0) - spentBefore)   -- coût : V6.1
    return true
end

-- Mythiques --------------------------------------------------------------
-- -> { unlocked, key, best, runs, timed, affixes (cette semaine, clé actuelle), active, run }
function F:GetMythic()
    local db = self.db
    if not db then return nil end
    local my = db.mythic
    return {
        unlocked = ns.Econ.MythicUnlocked(db),
        key = my.key, best = my.best, runs = my.runs, timed = my.timed,
        affixes = ns.Econ.MythicAffixes(my.key, WeekIndex()),
        active = my.run ~= nil, run = my.run,
    }
end

-- usage interne (GetEnemy) : { key, dungeon, affixes, mobsDone, mobsTotal, ends, timer }
function F:MythicInfo()
    local run = self.db and self.db.mythic.run
    if not run then return nil end
    return {
        key = run.key, dungeon = ns.Econ.DungeonDef(run.dungeon), affixes = AffixDefs(run.affixes),
        mobsDone = run.mobsDone, mobsTotal = run.mobsTotal,
        ends = mythicStart and run.timer and (mythicStart + run.timer) or nil, timer = run.timer,
    }
end

local function StartMythicRun(force, test)
    local db = F.db
    if not db then return false, L["Pas encore chargé."] end
    if db.mythic.run then return false, L["Une clé est déjà en cours."] end
    if not force and not ns.Econ.MythicUnlocked(db) then
        return false, L["Atteins la zone %d pour débloquer les mythiques."]:format((ns.Data.MYTHIC or {}).unlockZone or 20)
    end
    if db.fighting ~= "mob" then return false, L["Termine d'abord le combat de boss."] end
    local dungeons = ns.Data.DUNGEONS or {}
    if #dungeons == 0 then return false, L["Aucun donjon disponible."] end
    local dungeon = dungeons[math.random(1, #dungeons)]
    local key = db.mythic.key
    local affixDefs = ns.Econ.MythicAffixes(key, WeekIndex())
    local ids = {}
    for i, a in ipairs(affixDefs) do ids[i] = a.id end
    local timer = ns.Econ.MythicTimer(key, affixDefs, F:GetEffects())
    local run = ns.Econ.StartMythic(db, dungeon.id, ids, timer, test)
    mythicStart = GetTime()
    F:Fire("MYTHIC_START", run)
    return true
end

-- force (en plus de la SPEC) : ignore le déblocage ; test : course d'essai sans effet durable
-- (clé, record et compteurs inchangés, aucune récompense) — /ff test mythique
function F:StartMythic(force, test) return StartMythicRun(force == true, test == true) end

-- clé − 1, pas de récompense (course d'essai : clé inchangée)
function F:AbandonMythic()
    local db = self.db
    local run = db and db.mythic.run
    if not run then return false end
    ns.Econ.AbandonMythic(db)
    mythicStart = nil
    self:Fire("MYTHIC_END", false, run, db.mythic.key - run.key,
        { gold = 0, items = 0, abandoned = true, test = run.test or nil, label = run.test and L["Course d'essai"] or nil })
    self:Fire("GOLD_CHANGED", db.gold)
    return true
end

-- V5.1 : objet mythique au palier de la clé (rewards.tier), chance de set × MYTHIC.reward.setChanceMult
local function ForceMythicItem(db, tier, rarityMin)
    local L = ns.Loot
    if not (L and L.Force) then return nil end
    local mult = ((ns.Data.MYTHIC or {}).reward or {}).setChanceMult
    local ok, item = pcall(L.Force, db, tier, rarityMin, nil, mult)
    if not ok then F:ReportError("Loot.Force", item) return nil end
    return item
end

-- usage interne (AfterHit) : boss mythique tué -> résultat, clé, récompenses, objet garanti
function F:FinishMythicIfDone()
    local db = self.db
    local run = db.mythic.run
    if run and run.fighting == "boss" and not run.bossT and mythicStart then
        run.bossT = GetTime() - mythicStart   -- V6.1 : secondes passées sur les mobs (journal : mobsDur)
    end
    if run and run.fighting == "boss" and not run.bossMaxHP then   -- V7.2 : PV max du boss figés (plancher)
        local _, clickMult = self:GetMults()
        run.bossMaxHP = ns.Econ.MythicFightHP(db, clickMult, self:GetEffects())
        self:RefillResourceForBoss()   -- V7.2 : plein de ressource à l'arrivée du boss de la clé
    end
    if not run or not run.done then return end
    local elapsed = GetTime() - (mythicStart or GetTime())
    local delta, rewards = ns.Econ.EndMythic(db, elapsed, self:GetEffects())
    mythicStart = nil
    -- V5.1 : rewards.items objets, au palier rewards.tier ; liste dans rewards.lootItems (rewards.item = le 1er)
    rewards.lootItems = {}
    if rewards.rarityMin then
        for _ = 1, rewards.items or 1 do
            local item = ForceMythicItem(db, rewards.tier or 0, rewards.rarityMin)
            if item then
                rewards.lootItems[#rewards.lootItems + 1] = item
                rewards.item = rewards.item or item
                self:AddItem(item, "mythic")
            end
        end
    end
    self:Fire("MYTHIC_END", rewards.timed, run, delta, rewards)
    self:Fire("GOLD_CHANGED", db.gold)
    if not run.test then self:CheckCollections({ event = "mythic", id = run.dungeon, level = run.key }) end
end

-- Achat auto (relique autoBuy + settings.autoBuy) : le meilleur bâtiment, s'il est abordable
local function AutoBuy()
    local db = F.db
    local eff = F:GetEffects()
    if not eff.autoBuy or not db.settings.autoBuy then return end
    local id, cost = ns.Econ.BestBuilding(db, eff)
    if id and cost and db.gold >= cost then F:Buy(id, 1) end
end

---------------------------------------------------------------------------
-- V7 : difficulté NG+ (affichage) et aperçu du prestige
---------------------------------------------------------------------------
local NG_COLORS = {
    [0] = { 0.62, 0.62, 0.62 }, [1] = { 30 / 255, 1, 0 }, [2] = { 0, 112 / 255, 221 / 255 },
    [3] = { 163 / 255, 53 / 255, 238 / 255 }, [4] = { 1, 128 / 255, 0 },
}
local NG_RED = { 1, 0.2, 0.2 }

local function NGEntry(level)
    local c = NG_COLORS[level] or NG_RED
    return {
        level = level,
        label = level == 0 and L["Normal"] or L["NG+%d"]:format(level),
        hpMult = ns.Econ.NGHpMult(level),            -- PV des mobs (et des boss, qui en héritent)
        bossMult = ns.Econ.NGBossMult(level),        -- PV des boss (avec NG.bossHpMult)
        mythicMult = ns.Econ.NGMythicMult(level),    -- PV des mythiques
        goldMult = ns.Econ.NGGoldMult(level),        -- or des mobs et des boss
        color = { c[1], c[2], c[3], r = c[1], g = c[2], b = c[3] },
        pulse = level >= 5,
    }
end

-- -> { level, label ("Normal" | "NG+2"), hpMult, bossMult, mythicMult, goldMult, color = {r,g,b}, pulse,
--      shardMult, next = { même format pour le cycle suivant (après un prestige) } }
function F:GetNG()
    local db = self.db
    if not db or not ns.Econ then return nil end
    local info = NGEntry(ns.Econ.NGLevel(db))
    info.shardMult = ns.Econ.NGShardMult(db)
    info.next = NGEntry(info.level + 1)
    return info
end

-- -> { shards (gagnables maintenant), threshold (or cumulé pour le 1er éclat), totalGold,
--      ng (niveau actuel), nextNG (niveau du prochain cycle), nextHpMult, nextMythicMult }
function F:GetPrestigeInfo()
    local db = self.db
    if not db or not ns.Econ then return nil end
    local eff = self:GetEffects()
    local ng = ns.Econ.NGLevel(db)
    return {
        shards = ns.Econ.PrestigeShards(db, eff), threshold = ns.Econ.PrestigeThreshold(db, eff),
        totalGold = db.totalGold, ng = ng, nextNG = ng + 1,
        nextHpMult = ns.Econ.NGHpMult(ng + 1), nextMythicMult = ns.Econ.NGMythicMult(ng + 1),
    }
end

---------------------------------------------------------------------------
-- 0.9 : conseils (« À faire » du bouton minimap, « pourquoi je suis bloqué »)
---------------------------------------------------------------------------
-- Un achat n'est « utile » que si l'or en poche, dépensé d'un coup, augmente la production d'au moins 25 %
-- ET vaut au moins 30 min de production : un petit bâtiment toujours abordable n'allume donc rien.
local TODO_BUY_GAIN, TODO_BUY_SECONDS = 1.25, 1800
local TODO_PRESTIGE_GAIN = 1.25     -- la Faveur doit multiplier le bonus permanent des éclats par 1,25 au moins

-- boss prêt (100 mobs) mais pas en cours, hors clé mythique
local function BossWaiting(db)
    return db.fighting == "mob" and db.mobKills >= ZoneSize() and not InMythic() and not TrialActive()
end

-- chances du joueur sans les bonus passagers (monture, file...) : le conseil ne change pas à chaque trajet
local function PlayerCanBeat(db, eff) return ns.Econ.PlayerCanBeatBoss(db, 1, eff) end

-- La garnison est-elle arrêtée par le boss de la zone ? Même calcul que TryAutoBoss (Econ.AutoWinCheck).
-- -> nil | { zone, def, have, need, pct, player, spend = Econ.BestSpend | nil, enough, nextId, nextCost }
local blockCache, blockAt
function F:GetBlockInfo()
    local db = self.db
    if not db or not ns.Econ or not BossWaiting(db) then return nil end
    local now = GetTime()
    if blockCache and now >= blockAt and now - blockAt < 1 and blockCache.zone == db.zone then return blockCache end   -- 1 s : la fenêtre se redessine 4 fois par seconde
    local eff = self:GetEffects()
    local ok, have, need = ns.Econ.AutoWinCheck(db, (self:GetMults()), eff)
    if ok then blockCache = nil return nil end
    local spend = ns.Econ.BestSpend(db, eff, "boss")
    if spend and spend.mult < 1.01 then spend = nil end        -- moins de 1 % : ce n'est pas un conseil
    local info = {
        zone = db.zone, def = (ns.Econ.CurrentBoss(db)), have = have, need = need,
        pct = math.floor(100 * have / need), player = PlayerCanBeat(db, eff), spend = spend,
        enough = spend ~= nil and have * spend.mult >= need,
    }
    if not spend then
        local id, cost = ns.Econ.BestBuilding(db, eff)
        if id and cost > db.gold then info.nextId, info.nextCost = id, cost end   -- pour quoi économiser
    end
    blockCache, blockAt = info, now
    return info
end

-- -> liste (la plus utile d'abord) de { key, kind = "boss" | "buy" | "prestige", ... }
-- duringFight : compte aussi le boss de zone en cours de combat (à la fermeture : le joueur l'a sous les yeux)
function F:GetTodo(duringFight)
    local db = self.db
    local out = {}
    if not db or not ns.Econ then return out end
    local Econ, eff = ns.Econ, self:GetEffects()
    local waiting = BossWaiting(db)
        or (duringFight and db.fighting == "boss" and not InMythic() and not TrialActive())
    local garrison = waiting and Econ.CanAutoWinBoss(db, (self:GetMults()), eff)
    local player = waiting and (garrison or PlayerCanBeat(db, eff))
    -- boss que la garnison ne battra pas (trop fort, ou boss automatique coupé) et que le joueur peut battre
    if player and (not garrison or not db.settings.autoBoss) then
        out[#out + 1] = { key = "boss:" .. db.zone, kind = "boss", zone = db.zone }
    end
    if db.gold > 0 and db.gold >= TODO_BUY_SECONDS * Econ.GPS(db, 1, eff) then
        local spend = Econ.BestSpend(db, eff, "gps")
        if spend and spend.mult >= TODO_BUY_GAIN then
            out[#out + 1] = { key = "buy", kind = "buy", spend = spend, gold = db.gold }
        end
    end
    -- Faveur des Titans : seulement quand plus rien d'autre ne fait avancer
    if waiting and not garrison and #out == 0 then
        local gain = Econ.PrestigeShards(db, eff)
        local bonus = ns.Data.PRESTIGE and ns.Data.PRESTIGE.shardBonus or 0
        local shards = db.shards or 0
        if gain > 0 and (1 + (shards + gain) * bonus) >= TODO_PRESTIGE_GAIN * (1 + shards * bonus) then
            out[#out + 1] = { key = "prestige:" .. (db.prestiges or 0), kind = "prestige", shards = gain }
        end
    end
    return out
end

---------------------------------------------------------------------------
-- 0.9 : résumé au retour (depuis la dernière fermeture de la fenêtre)
---------------------------------------------------------------------------
-- Le repère est pris à la fermeture (ou à la déconnexion si la fenêtre est ouverte) sur des compteurs qui ne
-- redescendent jamais (or gagné à vie, boss tués au total) : ni un prestige ni un achat ne faussent la différence.
-- Le gain hors ligne passe par lifetimeGold comme le reste : il est compté une fois, « dont » n'est qu'un détail.
local AWAY_MIN_SECONDS = 600

function F:NoteWindowClosed()
    local db = self.db
    if not db then return end
    db.lastClose = { t = time(), life = db.lifetimeGold or 0, offline = db.stats.offlineGold or 0,
        bosses = db.counters.bossKillsTotal or 0, zone = db.zone, cycles = (db.prestiges or 0) + (db.ascensions or 0) }
end

-- -> nil | { seconds, gold, offline, bosses, zone (nil si inchangée), newCycle }
function F:GetAwaySummary()
    local db = self.db
    local c = db and db.lastClose
    if not ValidClose(c) then return nil end
    local seconds = time() - c.t
    if c.t <= 0 or seconds < AWAY_MIN_SECONDS then return nil end
    local newCycle = (db.prestiges or 0) + (db.ascensions or 0) ~= c.cycles
    local s = {
        seconds = seconds, newCycle = newCycle,
        gold = math.max(0, (db.lifetimeGold or 0) - c.life),
        offline = math.max(0, (db.stats.offlineGold or 0) - c.offline),
        bosses = math.max(0, (db.counters.bossKillsTotal or 0) - c.bosses),
        zone = (newCycle or db.zone ~= c.zone) and db.zone or nil,
    }
    if s.gold < 1 and s.bosses == 0 and not s.zone then return nil end
    return s
end

-- à l'ouverture : rend le résumé et efface le repère (rien de plus si la fenêtre se cache pour un combat puis revient)
function F:TakeAwaySummary()
    local s = self:GetAwaySummary()
    if self.db then self.db.lastClose = nil end
    return s
end

---------------------------------------------------------------------------
-- Skins (faction + classe)
---------------------------------------------------------------------------
local FORCED_FACTION = { alliance = "Alliance", horde = "Horde", neutral = "Neutral" }
local skinCache, skinCacheSetting

local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if ok then return a, b end
    return nil
end

function F:GetSkin()
    local setting = self.db and self.db.settings.skin or "auto"
    if skinCache and skinCacheSetting == setting then return skinCache end

    local faction = FORCED_FACTION[setting]
    if not faction then
        faction = SafeCall(UnitFactionGroup, "player")
        if faction ~= "Alliance" and faction ~= "Horde" then faction = "Neutral" end
    end

    local _, classFile = SafeCall(UnitClass, "player")
    local skins = ns.Data and ns.Data.SKINS or {}
    local classSkin = classFile and skins.class and skins.class[classFile]

    local r, g, b
    local cc = C_ClassColor and classFile and SafeCall(C_ClassColor.GetClassColor, classFile)
    if type(cc) == "table" and cc.r then
        r, g, b = cc.r, cc.g, cc.b
    elseif classFile and type(RAID_CLASS_COLORS) == "table" and RAID_CLASS_COLORS[classFile] then
        local c = RAID_CLASS_COLORS[classFile]
        r, g, b = c.r, c.g, c.b
    elseif classSkin and type(classSkin.color) == "table" then
        r, g, b = classSkin.color[1], classSkin.color[2], classSkin.color[3]
    end
    r, g, b = r or 1, g or 1, b or 1

    local factionSkin = skins.faction and skins.faction[faction]
    skinCache = {
        faction = faction,
        class = classFile,
        classColor = { r, g, b, r = r, g = g, b = b },
        theme = factionSkin and factionSkin.theme or nil,
    }
    skinCacheSetting = setting
    return skinCache
end

-- -> name, icon, desc ; priorité classe > faction > définition de base
function F:Label(kind, def)
    if type(def) ~= "table" then return nil end
    local name, icon, desc = def.name, def.icon, def.desc
    local key = tostring(kind) .. ":" .. tostring(def.id)
    local skin = self:GetSkin()
    local skins = ns.Data and ns.Data.SKINS or {}
    local fs = skins.faction and skins.faction[skin.faction]
    local cs = skin.class and skins.class and skins.class[skin.class]
    for _, layer in ipairs({ fs, cs }) do       -- la classe passe en dernier, donc gagne
        local o = layer and layer.names and layer.names[key]
        if o then
            name = o.name or name
            icon = o.icon or icon
            desc = o.desc or desc
        end
    end
    return name, icon, desc
end

---------------------------------------------------------------------------
-- Ticker
---------------------------------------------------------------------------
local lastTick, lastAchCheck, lastAutoBuy = nil, 0, 0
local AUTO_BUY_EVERY = 2   -- V5

local function CheckAchievements()
    local db = F.db
    local new = ns.Econ.CheckAchievements(db)
    if #new == 0 then return end
    F:InvalidateEffects()
    for _, id in ipairs(new) do
        F:Fire("ACHIEVEMENT", ns.Econ.AchievementDef(id))
    end
end

-- V6.1 : boss d'une clé (vraie ou d'essai) avec la fenêtre fermée pendant 10 s -> abandon automatique
local MYTHIC_IDLE_ABANDON = 10
local mythicClosedSince

local function UIShown()
    local UI = ns.UI
    if not UI or not UI.IsShown then return false end
    local ok, shown = pcall(UI.IsShown, UI)
    return ok and shown and true or false
end

local function CheckMythicIdle(now)
    local db = F.db
    local run = db.mythic and db.mythic.run
    if not run or run.fighting ~= "boss" or run.done or UIShown() then
        mythicClosedSince = nil
        return
    end
    mythicClosedSince = mythicClosedSince or now
    if now - mythicClosedSince < MYTHIC_IDLE_ABANDON then return end
    mythicClosedSince = nil
    local test, key = run.test, run.key
    F:AbandonMythic()
    if test then
        F:Print(L["Course d'essai interrompue : le boss a été atteint fenêtre fermée."])
    else
        F:Print(L["Clé +%d abandonnée : le boss a été atteint fenêtre fermée (clé -1, progression restaurée)."]:format(key))
    end
end

local function OnTick()
    local db = F.db
    if not db then return end
    local now = GetTime()
    local dt = now - (lastTick or now)
    lastTick = now
    if dt < 0 then dt = 0 elseif dt > MAX_TICK_DT then dt = MAX_TICK_DT end

    local eff = F:GetEffects()
    local _, active = F:GetBonusMult()
    local gpsMult = F:GetMults()
    local _, tier = ns.Econ.CurrentBoss(db)
    local prevKills, prevGold = db.mobKills, db.stats.mobGold or 0
    local gained, killed, reward, def, kills = ns.Econ.Tick(db, dt, gpsMult, eff)
    if gained > 0 then
        for key, on in pairs(active) do
            local stat = on and BONUS_STAT[key]
            if stat then db.stats[stat] = (db.stats[stat] or 0) + gained end
        end
    end
    F:Fire("TICK", gained)
    F:AfterHit(prevKills, prevGold, killed, reward, def, kills, tier)
    CheckBossTimer(now)
    CheckMythicIdle(now)   -- V6.1
    UpdateBossSpots(now, dt)   -- V6
    RegenResource(now, dt)

    -- V3.1 : farm à 100/100 -> nouvelle tentative auto toutes les 5 s et à l'ouverture de la fenêtre
    local watching = PlayerWatching()
    if (watching and not wasWatching) or now - lastAutoCheck >= AUTO_CHECK_EVERY then
        lastAutoCheck = now
        TryAutoBoss(now)
    end
    wasWatching = watching

    local E = ns.Events
    if E and E.Update then
        local ok, err = pcall(E.Update, E, now, dt)
        if not ok then F:ReportError("Events", err) end
    end

    if now - lastAchCheck >= 1 then
        lastAchCheck = now
        CheckAchievements()
        F:CheckCollections({ event = "check" })   -- V5 : sources d'état (zone, haut fait, prestige...)
    end

    if now - lastAutoBuy >= AUTO_BUY_EVERY then   -- V5
        lastAutoBuy = now
        AutoBuy()
    end
end

local function ApplyOfflineGain()
    local db = F.db
    local now = time()
    local away = now - (db.lastSeen or 0)
    if (db.lastSeen or 0) > 0 and away > OFFLINE_MIN_SECONDS then
        local gold, seconds = ns.Econ.OfflineGain(db, away, F:GetEffects())
        if gold > 0 then
            ns.Econ.AddGold(db, gold, "offlineGold")
            F:Fire("OFFLINE_GAIN", gold, seconds)
            F:Fire("GOLD_CHANGED", db.gold)
        end
    end
    db.lastSeen = now
end

---------------------------------------------------------------------------
-- Événements
---------------------------------------------------------------------------
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name ~= ADDON then return end
    if type(FlyAndForgeDB) ~= "table" then FlyAndForgeDB = {} end
    ApplyDefaults(FlyAndForgeDB)
    F.db = FlyAndForgeDB
    -- V8 : langue fixée pour la session, puis Data traduite en place (rien n'est affiché avant)
    ns.SetLanguage(F.db.settings.lang)
    if ns.Data and ns.Data.Localize then ns.Data.Localize() end
    effCache = nil
    frame:UnregisterEvent("ADDON_LOADED")
end

function handlers.PLAYER_LOGIN()
    if not F.db then return end
    if not ns.Data or not ns.Econ then
        F:Print(L["données manquantes (Data.lua ou Economy.lua ne s'est pas chargé)."])
        return
    end
    skinCache = nil   -- faction et classe sont connues à partir d'ici
    -- le chrono ne survit pas au relog : un boss en cours redevient « farm à 100/100 »
    if F.db.mythic.run then ns.Econ.AbandonMythic(F.db) end   -- V5 : le relog abandonne la clé (clé − 1)
    RestoreTrial()   -- V6 : un combat d'essai interrompu par le relog est annulé
    if F.db.fighting == "boss" then ns.Econ.FailBoss(F.db) end
    bossEnds = nil
    ApplyOfflineGain()
    if not F.ticker then
        lastTick = GetTime()
        F.ticker = C_Timer.NewTicker(ns.Data.TICK or 0.2, OnTick)
        F.saveTicker = C_Timer.NewTicker(SAVE_INTERVAL, function()
            if F.db then F.db.lastSeen = time() end
        end)
    end
    RefillResource()
    F:Fire("READY")
    FlushResource(GetTime(), true)
end

function handlers.PLAYER_LOGOUT()
    if not F.db then return end
    F.db.lastSeen = time()
    if not F.db.lastClose then F:NoteWindowClosed() end   -- 0.9 : fenêtre encore ouverte (ou cachée par un combat)
end

frame:SetScript("OnEvent", function(_, event, ...)
    local h = handlers[event]
    if h then h(...) end
end)
