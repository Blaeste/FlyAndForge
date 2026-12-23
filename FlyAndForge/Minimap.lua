-- Fly & Forge : bouton sur la minimap (clic gauche = ouvrir, glisser = déplacer autour de la minimap)
local ADDON, ns = ...
local L = ns.L
local MM = {}            -- surtout PAS « Minimap » : masquerait la frame globale Minimap
ns.Minimap = MM

local function DB() return ns.F and ns.F.db end

local function Position(b)
    local db = DB()
    local angle = math.rad((db and db.settings.minimapAngle) or 210)
    local radius = (Minimap:GetWidth() / 2) + 10
    b:ClearAllPoints()
    b:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

---------------------------------------------------------------------------
-- 0.9 : « À faire » et lueur du bouton
---------------------------------------------------------------------------
local SIGNAL_EVERY = 5      -- s entre deux calculs (jamais en combat)
local MAX_LINES = 3
local todo, todoAt = {}, nil
-- ce que le joueur a déjà vu (fenêtre refermée sans le faire) : la lueur ne revient que s'il y a du nouveau.
-- En mémoire seulement : elle est rappelée une fois par session.
local seen = {}

local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end

local function Compute(duringFight)
    todo, todoAt = ns.F.GetTodo and ns.F:GetTodo(duringFight) or {}, GetTime()
end

local function IsNew(item)
    local s = seen[item.key]
    if not s then return true end
    return item.kind == "buy" and item.gold >= 2 * s       -- achat déjà vu : de nouveau signalé quand l'or a doublé
end

-- forme de la lueur selon l'aspect actuel du bouton : une icône qui remplit le bouton = tuile carrée (MiniDock)
local function ShapeSignal(b)
    local signal, w = b.signal, b:GetWidth()
    local square = b.icon:GetWidth() > 0.75 * w
    signal:SetFrameLevel(math.max(0, b:GetFrameLevel() + (square and 1 or -1)))
    signal.edge:SetSize(w * 1.83, w * 1.83)
    signal.edge:SetShown(square)
    for _, t in ipairs(signal.halo) do
        t:SetSize(w * 2.4, w * 2.4)
        t:SetShown(not square)
    end
end

function MM:RefreshSignal()
    local b, db = self.button, DB()
    if not b or not db or InCombat() then return end
    local on = false
    if db.settings.minimapSignal ~= false and b:IsShown() and not (ns.UI.IsShown and ns.UI:IsShown()) then
        Compute()
        for _, item in ipairs(todo) do
            if IsNew(item) then on = true break end
        end
    end
    if on then ShapeSignal(b) end
    b.signal:SetShown(on)
end

-- fenêtre ouverte : la lueur s'éteint ; refermée : ce qui restait à faire est considéré comme vu
function MM:WindowOpened()
    if self.button then self.button.signal:Hide() end
end

function MM:WindowClosed()
    if not DB() then return end
    Compute(true)
    wipe(seen)
    for _, item in ipairs(todo) do seen[item.key] = item.gold or true end
    -- boss de la zone : vu dans tous les cas (clé mythique, combat d'essai ou bonus passager au moment de fermer)
    local db = DB()
    if db.mobKills >= (ns.Data.ZONE_SIZE or 100) then seen["boss:" .. db.zone] = true end
    if self.button then self.button.signal:Hide() end
end

local function TodoText(item)
    if item.kind == "boss" then return L["Combattre le boss de la zone %d"]:format(item.zone) end
    if item.kind == "prestige" then return L["Implorer la Faveur des Titans : +%s éclats"]:format(ns.UI.Num(item.shards)) end
    local what = ns.UI:SpendText(item.spend)
    if item.spend.mult == math.huge then return L["Acheter %s"]:format(what) end
    return L["Acheter %s : production ×%s"]:format(what, ns.UI:GainText(item.spend.mult))
end

local function AddTodo()
    if not InCombat() and (not todoAt or GetTime() - todoAt >= SIGNAL_EVERY) then Compute() end
    if #todo > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["À faire"], 1, 0.82, 0.35)
        for i = 1, math.min(#todo, MAX_LINES) do GameTooltip:AddLine("- " .. TodoText(todo[i]), 1, 1, 1) end
    end
    local block = not InCombat() and ns.F.GetBlockInfo and ns.F:GetBlockInfo()
    if block then
        local Num = ns.UI.Num
        GameTooltip:AddLine(L["Garnison bloquée : %s dégâts sur %s (%d %%)"]:format(Num(block.have), Num(block.need), block.pct), 1, 0.6, 0.15)
        if block.spend then
            GameTooltip:AddLine(L["Pour avancer : %s (dégâts ×%s)"]:format(
                ns.UI:SpendText(block.spend), ns.UI:GainText(block.spend.mult)), 0.7, 0.7, 0.7)
        end
    end
end

local function Tooltip(owner)
    local db = DB()
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:AddLine("|T" .. ns.UI.LOGO .. ":18|t Fly & Forge")
    if db and ns.Econ then
        local mult, active = 1, {}
        if ns.F.GetBonusMult then
            local m, a = ns.F:GetBonusMult()
            mult, active = m or 1, a or {}
        end
        -- V2 : temps mort × buffs (GetMults) et effets agrégés (GetEffects), s'ils existent
        local eff = ns.F.GetEffects and ns.F:GetEffects() or nil
        if ns.F.GetMults then mult = ns.F:GetMults() or mult end
        GameTooltip:AddDoubleLine(L["Or"], L["%s po"]:format(ns.UI.Num(db.gold)), 0.7, 0.7, 0.7, 1, 0.82, 0.35)
        GameTooltip:AddDoubleLine(L["Production"], L["+%s po/s"]:format(ns.UI.Num(ns.Econ.GPS(db, mult, eff))), 0.7, 0.7, 0.7, 1, 1, 1)
        local names = {}
        for _, info in ipairs(ns.UI.BONUS_INFO) do
            if active[info.key] then
                local m = (ns.Data.BONUS and ns.Data.BONUS[info.key] or 1) + ((eff and eff.bonus and eff.bonus[info.key]) or 0)
                names[#names + 1] = L["%s ×%s"]:format(L[info.label], ns.UI.Mult(m))
            end
        end
        if #names > 0 then
            GameTooltip:AddDoubleLine(L["Bonus"], table.concat(names, ", "), 0.7, 0.7, 0.7, 0.3, 0.85, 0.54)
        else
            GameTooltip:AddDoubleLine(L["Bonus"], L["aucun"], 0.7, 0.7, 0.7, 0.56, 0.58, 0.66)
        end
        AddTodo()
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Clic gauche : ouvrir / fermer"], 1, 1, 1)
    GameTooltip:AddLine(L["Glisser : déplacer le bouton"], 0.7, 0.7, 0.7)
    GameTooltip:Show()
end

function MM:Create()
    if self.button then return end
    local b = CreateFrame("Button", "FlyAndForgeMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ns.UI.LOGO_ROUND)    -- image entière, sans recadrage : elle est déjà ronde
    icon:SetSize(21, 21)
    icon:SetPoint("TOPLEFT", 6, -5)
    b.icon = icon                        -- lu par MiniDock

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    -- lueur « à faire » : cadre enfant sans souris, il suit donc le bouton partout (glissé, MiniDock) ; MiniDock
    -- masque les textures larges posées sur le bouton lui-même, pas celles d'un cadre enfant. Fixe : aucune animation.
    -- Deux formes (ShapeSignal) : halo rond derrière le bouton de la minimap, contour carré sur une tuile de dock.
    local signal = CreateFrame("Frame", nil, b)
    signal:SetAllPoints(b)
    signal:EnableMouse(false)
    signal.halo = {}
    for i = 1, 2 do                      -- deux couches : une seule est trop pâle sur un décor clair
        local t = signal:CreateTexture(nil, "BACKGROUND")
        t:SetTexture("Interface\\GLUES\\Models\\UI_Draenei\\GenericGlow64")
        t:SetPoint("CENTER")
        t:SetBlendMode("ADD")
        t:SetVertexColor(1, 0.82, 0.25)
        signal.halo[i] = t
    end
    local edge = signal:CreateTexture(nil, "OVERLAY")
    edge:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    edge:SetPoint("CENTER")
    edge:SetBlendMode("ADD")
    edge:SetVertexColor(1, 0.82, 0.25)
    signal.edge = edge
    signal:Hide()
    b.signal = signal

    b:SetScript("OnClick", function() ns.UI:Toggle() end)

    b:SetScript("OnDragStart", function(s)
        GameTooltip:Hide()
        s.dragging = true
        s:SetScript("OnUpdate", function()
            local db = DB()
            if not db then return end
            local mx, my = Minimap:GetCenter()
            local cx, cy = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            cx, cy = cx / scale, cy / scale
            db.settings.minimapAngle = math.deg(math.atan2(cy - my, cx - mx))
            Position(s)
        end)
    end)
    b:SetScript("OnDragStop", function(s)
        s.dragging = false
        s:SetScript("OnUpdate", nil)
    end)

    -- info-bulle rafraîchie toutes les 0,5 s tant que la souris est dessus
    b:SetScript("OnEnter", function(s)
        if s.dragging then return end
        Tooltip(s)
        s.tipElapsed = 0
        s:SetScript("OnUpdate", function(self2, elapsed)
            self2.tipElapsed = self2.tipElapsed + elapsed
            if self2.tipElapsed >= 0.5 then
                self2.tipElapsed = 0
                if GameTooltip:IsOwned(self2) then Tooltip(self2) end
            end
        end)
    end)
    b:SetScript("OnLeave", function(s)
        if not s.dragging then s:SetScript("OnUpdate", nil) end
        GameTooltip:Hide()
    end)

    self.button = b
end

function MM:Update()
    local db = DB()
    if not db then return end
    self:Create()
    if db.settings.minimap then
        Position(self.button)
        self.button:Show()
    else
        self.button:Hide()
    end
    self:RefreshSignal()
end

-- Compartiment d'addons (## AddonCompartmentFunc dans le .toc)
function FlyAndForge_OnCompartmentClick()
    if ns.UI and DB() then ns.UI:Toggle() end
end

if ns.F and ns.F.RegisterCallback then
    ns.F:RegisterCallback("READY", function()
        MM:Update()
        if not MM.ticker and C_Timer and C_Timer.NewTicker then
            MM.ticker = C_Timer.NewTicker(SIGNAL_EVERY, function() MM:RefreshSignal() end)
        end
    end)
    ns.F:RegisterCallback("WINDOW_OPENED", function() MM:WindowOpened() end)
    ns.F:RegisterCallback("WINDOW_CLOSED", function() MM:WindowClosed() end)
    ns.F:RegisterCallback("RESET", function() wipe(seen); todoAt = nil; MM:RefreshSignal() end)
end
