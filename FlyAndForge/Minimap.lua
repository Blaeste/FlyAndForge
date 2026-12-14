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
end

-- Compartiment d'addons (## AddonCompartmentFunc dans le .toc)
function FlyAndForge_OnCompartmentClick()
    if ns.UI and DB() then ns.UI:Toggle() end
end

if ns.F and ns.F.RegisterCallback then
    ns.F:RegisterCallback("READY", function() MM:Update() end)
end
