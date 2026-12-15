-- Fly & Forge : bonus « temps mort » (griffon, monture en mouvement, file d'attente,
-- V7.5 : artisanat de tout métier et pêche).
-- Toutes les API de WoW sont appelées protégées : if X then pcall(X, ...) end.
local ADDON, ns = ...
local B = {}
ns.Bonus = B

local MOUNT_GRACE = 3           -- secondes : une courte pause en monture ne coupe pas le bonus
local REFRESH = 1               -- secondes entre deux rafraîchissements

local NO_BONUS = {}
local active = NO_BONUS         -- remplacée (jamais modifiée) à chaque changement d'état
local mult = 1
local lastMoving = -1000        -- GetTime() du dernier mouvement en monture

-- V7.5 : artisanat et pêche. Le bonus reste actif CAST_GRACE s après la fin d'une incantation, pour couvrir
-- l'enchaînement des crafts en série et le temps entre deux lancers de ligne.
local CAST_GRACE = 3
local lastCraft, lastFish = -1000, -1000
local tradeOpen = false         -- TRADE_SKILL_SHOW / TRADE_SKILL_CLOSE
-- sorts d'artisanat hors fenêtre de métier : Désenchantement, Prospection, Mouture
local CRAFT_SPELLS = { [13262] = true, [31252] = true, [51005] = true }
-- Pêche (toutes extensions : rangs classiques, version MoP+, variantes)
local FISH_SPELLS = { [7620] = true, [7731] = true, [7732] = true, [18248] = true, [33095] = true,
    [51294] = true, [88868] = true, [110410] = true, [131474] = true, [131476] = true, [131490] = true,
    [158743] = true }
local FISH_NAMES = { ["Pêche"] = true, ["Fishing"] = true }   -- i18n: ignore (noms renvoyés par l'API)

-- statuts de GetLFGMode qui veulent dire « en attente » (pas « déjà dans le donjon »)
local LFG_WAITING = { queued = true, rolecheck = true, proposal = true, suspended = true }
-- statuts de GetBattlefieldStatus qui veulent dire « en attente »
local BG_WAITING = { queued = true, confirm = true }

---------------------------------------------------------------------------
-- Outils
---------------------------------------------------------------------------
local function isSecret(v) return issecretvalue and issecretvalue(v) or false end

local function show(v)
    if v == nil then return "nil" end
    if isSecret(v) then return "<secret>" end
    local ok, s = pcall(tostring, v)
    return ok and s or "?"
end

local function now()
    if GetTime then
        local ok, t = pcall(GetTime)
        if ok and type(t) == "number" then return t end
    end
    return 0
end

local function lfgCategoryCount()
    local n = NUM_LE_LFG_CATEGORYS
    if type(n) == "number" and n > 0 and n < 20 then return n end
    return 7
end

---------------------------------------------------------------------------
-- Détections (chacune renvoie un booléen ; les erreurs comptent comme « non »)
---------------------------------------------------------------------------
-- V8.3 : vrai seulement si fn(...) renvoie exactement true. L'appel ET la comparaison sont dans le pcall,
-- et une valeur secrète (Retail, Midnight) compte comme « non » au lieu de lever une erreur.
local function TrueFlag(fn, ...)
    if not fn then return false end
    local ok, r = pcall(function(...)
        local v = fn(...)
        return not isSecret(v) and v == true
    end, ...)
    return ok and r == true
end

-- V8.3 : formes du druide qui valent une monture (GetShapeshiftFormID) :
-- 3 = voyage, 4 = aquatique, 27 = vol rapide, 29 = vol
local DRUID_TRAVEL_FORMS = { [3] = true, [4] = true, [27] = true, [29] = true }
local function InTravelForm()
    if not GetShapeshiftFormID then return false end
    local ok, r = pcall(function()
        local id = GetShapeshiftFormID()
        return id ~= nil and not isSecret(id) and DRUID_TRAVEL_FORMS[id] == true
    end)
    return ok and r == true
end

-- V8.3 : vol à dos de dragon sans monture (Envol du Dracthyr) : C_PlayerInfo.GetGlidingInfo() dit qu'on plane.
-- Absent sur Forever : la fonction n'existe pas et la détection renvoie simplement « non ».
local function Soaring()
    if not (C_PlayerInfo and C_PlayerInfo.GetGlidingInfo) then return false end
    local ok, r = pcall(function()
        local isGliding = C_PlayerInfo.GetGlidingInfo()
        return not isSecret(isGliding) and isGliding == true
    end)
    return ok and r == true
end

local function DetectTaxi()
    return TrueFlag(UnitOnTaxi, "player")
end

local function IsMovingNow()
    if GetUnitSpeed then
        local ok, moving = pcall(function() return GetUnitSpeed("player") > 0 end)
        if ok and moving then return true end
    end
    -- vol à dos de dragon : GetUnitSpeed peut renvoyer 0 en planant
    if C_PlayerInfo and C_PlayerInfo.GetGlidingInfo then
        local ok, gliding = pcall(function()
            local isGliding, _, forwardSpeed = C_PlayerInfo.GetGlidingInfo()
            return isGliding and (forwardSpeed or 0) > 0
        end)
        if ok and gliding then return true end
    end
    return false
end

local function DetectMount(onTaxi)
    if onTaxi then return false end               -- taxi et monture s'excluent
    -- V8.3 : la forme de voyage / de vol du druide et l'Envol du Dracthyr comptent comme une monture
    local mounted = TrueFlag(IsMounted) or InTravelForm() or Soaring()
    if not mounted then return false end
    if IsMovingNow() then lastMoving = now() end
    return now() - lastMoving <= MOUNT_GRACE
end

local function DetectLFG()
    local n = lfgCategoryCount()
    if GetLFGMode then
        for cat = 1, n do
            local ok, mode = pcall(GetLFGMode, cat)
            if ok and type(mode) == "string" and LFG_WAITING[mode] then return true end
        end
    end
    if GetLFGQueueStats then
        for cat = 1, n do
            local ok, hasData = pcall(GetLFGQueueStats, cat)
            if ok and hasData == true then return true end
        end
    end
    return false
end

local function DetectBattlefield()
    if not GetBattlefieldStatus then return false end
    local max = 3
    if GetMaxBattlefieldID then
        local ok, v = pcall(GetMaxBattlefieldID)
        if ok and type(v) == "number" then max = v end
    end
    for i = 1, max do
        local ok, status = pcall(GetBattlefieldStatus, i)
        if ok and type(status) == "string" and BG_WAITING[status] then return true end
    end
    return false
end

-- Outil de recherche de groupe (C_LFGList), celui qu'utilise LFGForever.
-- V2 (SPEC_V2 §9) : NE COMPTE PLUS comme une file. Affiché seulement par Debug(),
-- pour comparer avec les vraies files LFG/BG lors des tests sur Forever.
local function InfoLFGList()
    local L = C_LFGList
    if not L then return false end
    if L.HasActiveEntryInfo then
        local ok, v = pcall(L.HasActiveEntryInfo)
        if ok and v == true then return true end
    end
    if L.GetApplications and L.GetApplicationInfo then
        local ok, waiting = pcall(function()
            for _, id in ipairs(L.GetApplications() or {}) do
                local _, status = L.GetApplicationInfo(id)
                if status == "applied" or status == "invited" then return true end
            end
            return false
        end)
        if ok and waiting then return true end
    end
    return false
end

-- V7.5 : noms localisés (les noms ajoutés à FISH_NAMES / CRAFT_NAMES couvrent un client dans une autre langue)
local CRAFT_NAMES = {}
local namesReady = false
local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then
        local ok, n = pcall(C_Spell.GetSpellName, id)
        if ok and type(n) == "string" and not isSecret(n) then return n end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, id)
        if ok and type(n) == "string" and not isSecret(n) then return n end
    end
end
local function InitNames()
    if namesReady then return end
    namesReady = true
    for _, id in ipairs({ 7620, 131474 }) do
        local n = SpellName(id)
        if n then FISH_NAMES[n] = true end
    end
    for id in pairs(CRAFT_SPELLS) do
        local n = SpellName(id)
        if n then CRAFT_NAMES[n] = true end
    end
end

-- valeur utilisable (ni secrète ni absente)
local function usable(v) return v ~= nil and not isSecret(v) end

-- incantation en cours : name, isTradeSkill, spellID (ou nil)
local function Casting()
    if not UnitCastingInfo then return nil end
    local ok, name, _, _, _, _, isTrade, _, _, spellID = pcall(UnitCastingInfo, "player")
    if not ok or not usable(name) then return nil end
    return name, usable(isTrade) and isTrade or nil, usable(spellID) and spellID or nil
end
-- canalisation en cours : name, isTradeSkill, spellID (ou nil)
local function Channeling()
    if not UnitChannelInfo then return nil end
    local ok, name, _, _, _, _, isTrade, _, spellID = pcall(UnitChannelInfo, "player")
    if not ok or not usable(name) then return nil end
    return name, usable(isTrade) and isTrade or nil, usable(spellID) and spellID or nil
end

local function TradeWindowOpen()
    if tradeOpen then return true end
    for _, fname in ipairs({ "ProfessionsFrame", "TradeSkillFrame" }) do
        local f = _G[fname]
        if f and f.IsShown then
            local ok, shown = pcall(f.IsShown, f)
            if ok and shown == true then return true end
        end
    end
    return false
end

local function IsRecipe(spellID)
    if not (spellID and C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo) then return false end
    local ok, info = pcall(C_TradeSkillUI.GetRecipeInfo, spellID)
    return ok and type(info) == "table"
end

local function IsFishing(name, spellID)
    InitNames()
    return (spellID and FISH_SPELLS[spellID]) or (name and FISH_NAMES[name]) or false
end

-- état instantané (sans la grâce) : craft, fish
local function CastNow()
    local craft, fish = false, false
    local name, isTrade, spellID = Casting()
    if name then
        InitNames()
        craft = isTrade == true or (spellID and CRAFT_SPELLS[spellID]) or CRAFT_NAMES[name]
            or TradeWindowOpen() or IsRecipe(spellID) or false
    end
    local cname, cTrade, cID = Channeling()
    if cname then
        if IsFishing(cname, cID) then fish = true
        elseif cTrade == true then craft = true end
    end
    return craft and true or false, fish and true or false
end

local function DetectCraftFish()
    local craft, fish = CastNow()
    local t = now()
    if craft then lastCraft = t end
    if fish then lastFish = t end
    return t - lastCraft <= CAST_GRACE, t - lastFish <= CAST_GRACE
end

---------------------------------------------------------------------------
-- État
---------------------------------------------------------------------------
local function Compute()
    local taxi = DetectTaxi()
    local mount = DetectMount(taxi)
    local queue = DetectLFG() or DetectBattlefield()   -- vraies files uniquement (SPEC_V2 §9)
    local craft, fish = DetectCraftFish()                -- V7.5
    local bonus = ns.Data and ns.Data.BONUS or {}
    local a, m = {}, 1
    if taxi then a.taxi = true; m = m * (bonus.taxi or 1) end
    if mount then a.mount = true; m = m * (bonus.mount or 1) end
    if queue then a.queue = true; m = m * (bonus.queue or 1) end
    if craft then a.craft = true; m = m * (bonus.craft or 1) end
    if fish then a.fish = true; m = m * (bonus.fish or 1) end
    return m, a
end

local function Same(x, y)
    return (x.taxi == true) == (y.taxi == true)
       and (x.mount == true) == (y.mount == true)
       and (x.queue == true) == (y.queue == true)
       and (x.craft == true) == (y.craft == true)
       and (x.fish == true) == (y.fish == true)
end

function B:Refresh()
    local m, a = Compute()
    if Same(a, active) then return end
    active, mult = a, m
    if ns.F and ns.F.Fire then ns.F:Fire("BONUS_CHANGED", mult, active) end
end

function B:GetMultiplier()
    return mult, active
end

function B:IsActive(key)
    return active[key] == true
end

---------------------------------------------------------------------------
-- Debug : état brut de chaque API
---------------------------------------------------------------------------
local function Out(msg)
    if ns.F and ns.F.Print then ns.F:Print(msg)
    elseif DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cffffcc33Fly & Forge|r: " .. msg) end
end

-- "nom() = résultats" ou "nom : absente" / "nom : erreur ..."
local function Report(label, fn, ...)
    if type(fn) ~= "function" then return Out(label .. " : |cffff6666absente|r") end   -- i18n: ignore
    local function emit(ok, ...)
        if not ok then return Out(label .. " : |cffff6666erreur|r " .. show((...))) end   -- i18n: ignore
        local n = select("#", ...)           -- compte aussi les nil, contrairement à #
        local parts = {}
        for i = 1, n do parts[i] = show((select(i, ...))) end
        Out(label .. " = " .. (n > 0 and table.concat(parts, ", ") or "(rien)"))   -- i18n: ignore
    end
    emit(pcall(fn, ...))
end

function B:Debug()
    Out("|cffffff00--- Détection des bonus ---|r")   -- i18n: ignore
    Report("UnitOnTaxi(player)", UnitOnTaxi, "player")   -- i18n: ignore
    Report("IsMounted()", IsMounted)   -- i18n: ignore
    Report("GetUnitSpeed(player)", GetUnitSpeed, "player")   -- i18n: ignore
    Report("C_PlayerInfo.GetGlidingInfo()", C_PlayerInfo and C_PlayerInfo.GetGlidingInfo)   -- i18n: ignore
    local n = lfgCategoryCount()
    for cat = 1, n do Report("GetLFGMode(" .. cat .. ")", GetLFGMode, cat) end   -- i18n: ignore
    for cat = 1, n do Report("GetLFGQueueStats(" .. cat .. ") [1-3]", GetLFGQueueStats and function(c)   -- i18n: ignore
        local a, b, c2 = GetLFGQueueStats(c)
        return a, b, c2
    end, cat) end
    Report("GetMaxBattlefieldID()", GetMaxBattlefieldID)   -- i18n: ignore
    local max = 3
    if GetMaxBattlefieldID then
        local ok, v = pcall(GetMaxBattlefieldID)
        if ok and type(v) == "number" then max = v end
    end
    for i = 1, max do Report("GetBattlefieldStatus(" .. i .. ") [1]", GetBattlefieldStatus and function(x)   -- i18n: ignore
        return (GetBattlefieldStatus(x))
    end, i) end
    local L = C_LFGList
    Report("C_LFGList.HasActiveEntryInfo()", L and L.HasActiveEntryInfo)   -- i18n: ignore
    Report("C_LFGList.GetApplications() #", L and L.GetApplications and function()   -- i18n: ignore
        return #(L.GetApplications() or {})
    end)
    Out(string.format("Détections : taxi=%s monture=%s (grâce %ds) LFG=%s BG=%s | rechercheGroupe=%s (ne compte pas)",   -- i18n: ignore
        show(DetectTaxi()), show(DetectMount(DetectTaxi())), MOUNT_GRACE,
        show(DetectLFG()), show(DetectBattlefield()), show(InfoLFGList())))
    -- V7.5 : artisanat et pêche
    Report("UnitCastingInfo(player) [nom, métier, sort]", UnitCastingInfo and function()   -- i18n: ignore
        local n, _, _, _, _, tr, _, _, id = UnitCastingInfo("player")
        return n, tr, id
    end)
    Report("UnitChannelInfo(player) [nom, métier, sort]", UnitChannelInfo and function()   -- i18n: ignore
        local n, _, _, _, _, tr, _, id = UnitChannelInfo("player")
        return n, tr, id
    end)
    local cNow, fNow = CastNow()
    local t = now()
    Out(string.format("Artisanat : fenêtre de métier=%s (événement=%s) maintenant=%s, actif=%s (grâce %ds, dernier il y a %s s)",   -- i18n: ignore
        show(TradeWindowOpen()), show(tradeOpen), show(cNow), show(t - lastCraft <= CAST_GRACE), CAST_GRACE,
        lastCraft > 0 and string.format("%.1f", t - lastCraft) or "-"))
    Out(string.format("Pêche : maintenant=%s, actif=%s (dernier lancer il y a %s s)",   -- i18n: ignore
        show(fNow), show(t - lastFish <= CAST_GRACE), lastFish > 0 and string.format("%.1f", t - lastFish) or "-"))
    local keys = {}
    for k in pairs(active) do keys[#keys + 1] = k end
    table.sort(keys)
    Out(string.format("Actifs : %s ; multiplicateur ×%s",   -- i18n: ignore
        #keys > 0 and table.concat(keys, ", ") or "aucun", show(mult)))
end

---------------------------------------------------------------------------
-- Rafraîchissement : ticker 1 s + événements (enregistrés au PLAYER_LOGIN)
---------------------------------------------------------------------------
local EVENTS = {
    "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "PLAYER_MOUNT_DISPLAY_CHANGED",
    "LFG_UPDATE", "UPDATE_BATTLEFIELD_STATUS",
    -- en plus de la SPEC : réactivité, sans risque (pcall)
    "LFG_QUEUE_STATUS_UPDATE", "PLAYER_STARTED_MOVING", "PLAYER_STOPPED_MOVING",
    -- V7.5 : artisanat (fenêtre de métier)
    "TRADE_SKILL_SHOW", "TRADE_SKILL_CLOSE",
}
-- V7.5 : incantations du joueur (RegisterUnitEvent si disponible, sinon filtrées par unité)
local UNIT_EVENTS = {
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
}

local ticker
local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:SetScript("OnEvent", function(self, event, unit, _, spellID)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        for _, ev in ipairs(EVENTS) do pcall(self.RegisterEvent, self, ev) end
        for _, ev in ipairs(UNIT_EVENTS) do
            local ok = self.RegisterUnitEvent and pcall(self.RegisterUnitEvent, self, ev, "player")
            if not ok then pcall(self.RegisterEvent, self, ev) end
        end
        if not ticker and C_Timer and C_Timer.NewTicker then
            ticker = C_Timer.NewTicker(REFRESH, function() B:Refresh() end)
        end
    elseif event == "TRADE_SKILL_SHOW" then tradeOpen = true
    elseif event == "TRADE_SKILL_CLOSE" then tradeOpen = false
    elseif type(event) == "string" and event:find("^UNIT_SPELLCAST") and unit ~= "player" then
        return
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" and usable(spellID) then
        -- recettes instantanées : plus rien dans UnitCastingInfo, on regarde le sort réussi
        if CRAFT_SPELLS[spellID] or IsRecipe(spellID) or TradeWindowOpen() then lastCraft = now() end
    end
    B:Refresh()
end)
