-- Faux client WoW minimal pour charger tout l'addon hors du jeu. Horloges à la main : W.now (GetTime), W.clock (time).
local W = { now = 1000, clock = 1700000000, combat = false, tickers = {}, printed = {}, errors = {} }

local M = {}                                          -- méthodes utiles ; toutes les autres ne font rien
local methods = { __index = function(t, k)
    if M[k] then return M[k] end
    if type(k) == "string" and k:match("^%u") then return function() end end
end }
local function New(kind, name, parent)
    local o = setmetatable({ _kind = kind, _shown = true, _w = 100, _h = 20, _level = 1, _alpha = 1, _parent = parent,
        _scripts = {}, _regions = {}, _children = {}, _points = {} }, methods)
    if type(name) == "string" then _G[name] = o; o._name = name end
    if type(parent) == "table" and parent._children then
        table.insert(kind == "region" and parent._regions or parent._children, o)
    end
    return o
end
function M:Show() if not self._shown then self._shown = true; if self._scripts.OnShow then self._scripts.OnShow(self) end end end
function M:Hide() if self._shown then self._shown = false; if self._scripts.OnHide then self._scripts.OnHide(self) end end end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self._shown end
function M:IsVisible() return self._shown and (not self._parent or not self._parent.IsVisible or self._parent:IsVisible()) end
function M:SetScript(k, f) self._scripts[k] = f end
function M:GetScript(k) return self._scripts[k] end
function M:HookScript(k, f)
    local old = self._scripts[k]
    self._scripts[k] = function(...) if old then old(...) end f(...) end
end
function M:SetSize(w, h) self._w, self._h = w, h end
function M:SetWidth(w) self._w = w end
function M:SetHeight(h) self._h = h end
function M:GetWidth() return self._w end
function M:GetHeight() return self._h end
function M:GetSize() return self._w, self._h end
function M:GetFrameLevel() return self._level end
function M:SetFrameLevel(l) self._level = l end
function M:GetName() return self._name end
function M:GetParent() return self._parent end
function M:SetParent(p) self._parent = p end
function M:GetRegions() return unpack(self._regions) end
function M:GetChildren() return unpack(self._children) end
function M:SetText(t) self._text = t end
function M:GetText() return self._text end
function M:SetTexture(t) self._tex = t return true end
function M:GetTexture() return self._tex end
function M:SetAlpha(a) self._alpha = a end
function M:GetAlpha() return self._alpha end
function M:GetScale() return 1 end
function M:GetEffectiveScale() return 1 end
function M:GetCenter() return 0, 0 end
function M:GetLeft() return 0 end
function M:GetRight() return 100 end
function M:GetTop() return 100 end
function M:GetBottom() return 0 end
function M:GetStringWidth() return 40 end
function M:GetStringHeight() return 12 end
function M:GetVerticalScroll() return 0 end
function M:GetVerticalScrollRange() return 0 end
function M:IsMouseOver() return false end
function M:EnableMouse(v) self._mouse = v end
function M:SetPoint(...) table.insert(self._points, { ... }) end
function M:SetAllPoints(o) self._all = o or self._parent end
function M:CreateTexture() return New("region", nil, self) end
function M:CreateMaskTexture() return New("region", nil, self) end
function M:CreateLine() return New("region", nil, self) end
function M:CreateFontString() return New("region", nil, self) end
function M:GetFontString() self._fs = self._fs or New("region", nil, self) return self._fs end
function M:CreateAnimationGroup() return New("anim") end
function M:CreateAnimation() return New("anim") end

function CreateFrame(kind, name, parent) return New(kind, name, parent) end
UIParent, Minimap = New("Frame", "UIParent"), New("Frame", "Minimap")
GameTooltip = New("GameTooltip", "GameTooltip")
W.tip = {}
function GameTooltip:SetOwner(o) W.tip = {}; self._owner = o end
function GameTooltip:AddLine(t) W.tip[#W.tip + 1] = t end
function GameTooltip:AddDoubleLine(a, b) W.tip[#W.tip + 1] = tostring(a) .. " | " .. tostring(b) end
function GameTooltip:IsOwned(o) return self._owner == o end

W.locale = "frFR"
function GetLocale() return W.locale end
function GetTime() return W.now end
time = function() return W.clock end
date = date or os.date
function InCombatLockdown() return W.combat end
function geterrorhandler() return function(e) W.errors[#W.errors + 1] = tostring(e) end end
function wipe(t) for k in pairs(t) do t[k] = nil end return t end
tinsert, tremove = table.insert, table.remove
function hooksecurefunc() end
C_Timer = {
    After = function() end,
    NewTicker = function(every, fn) W.tickers[#W.tickers + 1] = { every = every, fn = fn } return {} end,
}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) W.printed[#W.printed + 1] = m end }
StaticPopupDialogs, SlashCmdList, UISpecialFrames, SOUNDKIT = {}, {}, {}, {}
function StaticPopup_Show() end
function StaticPopup_Hide() end
function UnitName() return "Testeur" end
function UnitClass() return "Mage", "MAGE" end
function UnitFactionGroup() return "Alliance" end
function IsShiftKeyDown() return false end
function IsControlKeyDown() return false end

-- -> ns : l'addon chargé dans l'ordre du .toc, sauvegarde posée, connexion faite
function W.Boot(base, db, login)
    local ns, frames = {}, {}
    local create = CreateFrame
    CreateFrame = function(...)
        local f = create(...)
        frames[#frames + 1] = f
        return f
    end
    FlyAndForgeDB, FlyAndForgeLog = db, nil
    for line in io.lines(base .. "FlyAndForge.toc") do
        line = line:gsub("%s+$", ""):gsub("\\", "/")
        if line:match("%.lua$") then assert(loadfile(base .. line))("FlyAndForge", ns) end
    end
    CreateFrame = create
    function W.Event(ev, ...)
        for _, f in ipairs(frames) do
            local h = f._scripts.OnEvent
            -- les cadres sans rapport ignorent l'événement eux-mêmes ou le reçoivent sans effet
            if h then h(f, ev, ...) end
        end
    end
    W.ns = ns
    W.Event("ADDON_LOADED", "FlyAndForge")
    if login ~= false then W.Event("PLAYER_LOGIN") end
    return ns
end

return W
