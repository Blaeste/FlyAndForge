-- Fly & Forge : tutoriel guidé dans la vraie fenêtre (première ouverture, puis réglages ou /ff tuto).
-- La visite ne fait que changer d'onglet : un voile prend tous les clics, rien n'est acheté, lancé ni dépensé.
-- État gardé pour le compte dans db.settings.tutorial (conservé par /ff reset) :
--   { s = "new" }                      partie vierge, visite à proposer à la première ouverture par le joueur
--   { s = "old" }                      partie déjà commencée : un message, puis "done"
--   { s = "run", step = n, resumed }   visite commencée ; reprise une seule fois après un /reload
--   { s = "done" }                     vue ou passée
local ADDON, ns = ...
local L = ns.L

local T = {}
ns.Tutorial = T

local BUBBLE_W, GAP, HOLE_PAD, RAIL = 290, 12, 4, 48

local function DB() return ns.F and ns.F.db end
local function Data() return ns.Data or {} end
local function InCombat() return InCombatLockdown and InCombatLockdown() and true or false end
-- 3.85 -> « 3,85 », 1.5 -> « 1,5 » (point en anglais)
local function Mult(v)
    local s = ("%.2f"):format(v or 1):gsub("0$", ""):gsub("%.0$", "")
    if ns.lang ~= "en" then s = s:gsub("%.", ",") end
    return s
end
local function MythicUnlocked()
    local db = DB()
    return db and ns.Econ.MythicUnlocked and ns.Econ.MythicUnlocked(db) or false
end

---------------------------------------------------------------------------
-- Étapes. tab : onglet ouvert ; sub : bascule Garnison / Personnage ; anchor : élément de UI montré (UI[anchor] ou
-- fonction -> cadre[, cadre du coin opposé]) ; title / text : français, traduits à l'affichage ; args : valeurs de
-- text, lues dans Data. Deux phrases au plus.
---------------------------------------------------------------------------
T.STEPS = {
    { id = "goal", tab = "garrison", anchor = "header", title = "Bienvenue dans Fly & Forge !",
      text = "Ta garnison gagne de l'or toute seule, même déconnecté (plus lentement). Dépense-le pour produire plus et battre des boss de plus en plus forts." },
    { id = "click", tab = "garrison", title = "Clic et ressource",
      anchor = function(UI) return UI.clickBtn, UI.resBar end,
      text = "Clique sur cette icône pour gagner de l'or et blesser le mob. Chaque clic use ta ressource : si elle est vide, tu attends quelques secondes." },
    { id = "spells", tab = "garrison", title = "Sorts",
      anchor = function(UI) local s = UI.spellSlots; return s and s[1], s and s[#s] end,
      text = "Tes sorts cliquent à ta place, doublent la production, donnent de l'or d'un coup ou renforcent tes clics. Ils se débloquent en battant tes premiers boss." },
    { id = "zones", tab = "garrison", anchor = "scene", title = "Zones, mobs et boss",
      text = "Après %d mobs, le boss arrive : clique vite ses points faibles avant la fin du temps pour changer de zone. Fenêtre fermée, ta garnison bat seule les plus faciles.",
      args = function() return Data().ZONE_SIZE or 100 end },
    { id = "garrison", tab = "garrison", sub = "garrison", anchor = "garrisonLeft", title = "Garnison",
      text = "Chaque bâtiment rapporte de l'or par seconde, et chaque palier (%d, %d, %d…) multiplie sa production. Dès que tu as un peu d'or, une ligne dorée te conseille un achat : un clic prend le lot affiché, Maj+clic en prend 10.",
      args = function()
          local t = Data().TIERS or {}
          return t[1] and t[1].count or 10, t[2] and t[2].count or 25, t[3] and t[3].count or 50
      end },
    { id = "personal", tab = "garrison", sub = "personal", anchor = "garrisonRight", title = "Personnage",
      text = "Ici, l'or renforce tes clics, ta ressource, tes critiques, tes sorts et tes points faibles. Clic : 1 niveau, Maj+clic : 10." },
    { id = "shop", tab = "shop", anchor = "tabArea", title = "Boutique",
      text = "Des améliorations à acheter une seule fois, pour la production, les clics ou l'or des mobs. Chaque ligne grisée dit ce qu'il faut pour la débloquer." },
    { id = "talents", tab = "talents", anchor = "tabArea", title = "Talents",
      text = "Trois branches de bonus : Guerre, Commerce et Voyage. Ils coûtent des Éclats des Titans : tu n'en as pas au début, c'est normal." },
    { id = "gear", tab = "gear", anchor = "tabArea", title = "Équipement",
      text = "Les boss laissent parfois un objet, qui arrive dans ce sac. Clic pour l'équiper, Maj+clic pour le vendre." },
    { id = "achievements", tab = "achievements", anchor = "tabArea", title = "Hauts faits",
      text = "Ils se valident tout seuls pendant que tu joues. Chacun augmente un peu ta production, pour toujours." },
    { id = "favor", tab = "garrison", anchor = "footer", title = "Faveur des Titans",
      text = "Quand tu n'avances plus, échange ton or, tes bâtiments, tes améliorations et tes zones contre des Éclats des Titans. Chaque éclat donne +%d %% de production, mais les ennemis deviennent plus forts.",
      args = function() return math.floor(((Data().PRESTIGE or {}).shardBonus or 0.1) * 100 + 0.5) end },
    { id = "ascension", tab = "ascension", anchor = "tabArea", title = "Ascension",
      text = "Pour bien plus tard : avec %d éclats ou tous les talents, tu recommences tout, éclats et talents compris, contre des reliques. Les reliques et leurs bonus restent pour toujours.",
      args = function() return (Data().ASCENSION or {}).minShards or 60 end },
    { id = "mythic", tab = "mythic", anchor = "tabArea", title = "Mythique",
      text = "Un donjon chronométré : %d mobs puis un boss, pour gagner des objets et une clé plus haute. Si le temps est dépassé, la clé peut baisser d'un niveau.",
      args = function() local m = Data().MYTHIC or {}; return m.mobs or 40 end,
      locked = function() return not MythicUnlocked() end,
      lockedText = "Un donjon chronométré : %d mobs puis un boss, pour gagner des objets et une clé plus haute. Encore verrouillé : atteins la zone %d pour y entrer.",
      lockedArgs = function() local m = Data().MYTHIC or {}; return m.mobs or 40, m.unlockZone or 20 end },
    { id = "collection", tab = "collection", anchor = "tabArea", title = "Collection",
      text = "Montures, mascottes et titres se gagnent en jouant : zones, boss, hauts faits… Chacun donne un bonus, plus fort pour la monture et la mascotte actives." },
    { id = "bonus", tab = "garrison", anchor = "pillBar", title = "Bonus en jouant à WoW",
      text = "Ta garnison va plus vite pendant que tu joues : griffon ×%s, monture ×%s, file d'attente ×%s, métier ×%s, pêche ×%s. Les bonus en cours s'affichent ici.",
      args = function()
          local b = Data().BONUS or {}
          local eff = ns.F:GetEffects()              -- avec les bonus du joueur (montures, talents), comme les icônes
          local add = eff and eff.bonus or {}
          local function V(k) return Mult((b[k] or 1) + (add[k] or 0)) end
          return V("taxi"), V("mount"), V("queue"), V("craft"), V("fish")
      end },
    { id = "settings", tab = "garrison", anchor = "gearBtn", title = "Réglages",
      text = "Sons, taille, style et langue se changent ici. Tu peux aussi y revoir ce tutoriel quand tu veux." },
}

-- titre et texte traduits d'une étape
function T:StepText(step)
    local text, args = step.text, step.args
    if step.locked and step.locked() then text, args = step.lockedText, step.lockedArgs end
    text = L[text]
    if args then text = text:format(args()) end
    return L[step.title], text
end

---------------------------------------------------------------------------
-- État
---------------------------------------------------------------------------
local function Saved()
    local db = DB()
    local t = db and db.settings and db.settings.tutorial
    return type(t) == "table" and t or nil
end
local function Save(t) local db = DB(); if db then db.settings.tutorial = t end end

-- partie vierge : jamais rien gagné, construit, battu ni recommencé
local function Fresh(db)
    if (db.clicks or 0) > 0 or (db.lifetimeGold or 0) > 0 or (db.prestiges or 0) > 0 or (db.ascensions or 0) > 0 then return false end
    if (db.bossKills or 0) > 0 or (db.zone or 1) > 1 or (db.counters and (db.counters.bossKillsTotal or 0) > 0) then return false end
    for _, n in pairs(db.buildings or {}) do if n > 0 then return false end end
    return true
end

-- visite à l'écran (faux pendant la pause d'un combat)
function T:IsActive() return self.step ~= nil and not self.paused end
-- visite commencée, en pause ou non
function T:IsRunning() return self.step ~= nil end

-- décidé une seule fois, à la première connexion avec le tutoriel
function T:Classify()
    local db = DB()
    if not db then return end
    local s = Saved()
    if not s or (s.s ~= "new" and s.s ~= "old" and s.s ~= "run" and s.s ~= "done") then
        Save({ s = Fresh(db) and "new" or "old" })
    end
end

---------------------------------------------------------------------------
-- Voile, mise en évidence, bulle
---------------------------------------------------------------------------
local function Shade(parent)
    local t = parent:CreateTexture(nil, "BACKGROUND")
    t:SetColorTexture(0, 0, 0, 0.72)
    return t
end

function T:Build()
    if self.veil then return end
    local UI, Kit = ns.UI, ns.UI.Kit
    local f = UI.frame
    local wow = Kit.Style() == "wow"

    -- le voile couvre la fenêtre et les icônes d'onglet, et prend toute la souris
    local v = CreateFrame("Frame", "FlyAndForgeTutorial", f)
    v:SetPoint("TOPLEFT", f, "TOPLEFT", wow and -14 or -5, wow and 17 or 5)
    v:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", RAIL, -5)
    v:SetFrameLevel(f:GetFrameLevel() + 200)
    v:EnableMouse(true)
    v:EnableMouseWheel(true)
    v:SetScript("OnMouseWheel", function() end)
    v:Hide()
    self.veil = v

    local hole = CreateFrame("Frame", nil, v)
    hole:SetFrameLevel(v:GetFrameLevel() + 1)
    self.hole = hole
    local Theme = ns.Theme
    local gold = Kit.C.gold
    if Theme and Theme.Border then Theme.Border(hole, { gold[1], gold[2], gold[3], 1 }, 2, "OVERLAY") end

    v.full = Shade(v)
    v.full:SetAllPoints()
    -- quatre bandes autour de l'élément montré
    local top, bottom, left, right = Shade(v), Shade(v), Shade(v), Shade(v)
    top:SetPoint("TOPLEFT")
    top:SetPoint("RIGHT")
    top:SetPoint("BOTTOM", hole, "TOP")
    bottom:SetPoint("BOTTOMLEFT")
    bottom:SetPoint("RIGHT")
    bottom:SetPoint("TOP", hole, "BOTTOM")
    left:SetPoint("LEFT", v, "LEFT")
    left:SetPoint("TOPRIGHT", hole, "TOPLEFT")
    left:SetPoint("BOTTOMRIGHT", hole, "BOTTOMLEFT")
    right:SetPoint("RIGHT", v, "RIGHT")
    right:SetPoint("TOPLEFT", hole, "TOPRIGHT")
    right:SetPoint("BOTTOMLEFT", hole, "BOTTOMRIGHT")
    v.bands = { top, bottom, left, right }

    local b = Kit.Popup(v)
    b:SetSize(BUBBLE_W, 150)
    b:SetFrameLevel(v:GetFrameLevel() + 10)
    b:SetClampedToScreen(true)
    self.bubble = b
    b.title = Kit.Text(b, 14, "gold")
    b.title:SetPoint("TOPLEFT", 14, -12)
    b.title:SetPoint("RIGHT", b, "RIGHT", -30, 0)
    b.text = Kit.Text(b, 12, "text")
    b.text:SetPoint("TOPLEFT", 14, -34)
    b.text:SetWidth(BUBBLE_W - 28)
    b.text:SetWordWrap(true)
    b.count = Kit.Text(b, 11, "muted")
    b.count:SetPoint("BOTTOMLEFT", 14, 44)

    local x = CreateFrame("Button", nil, b)
    x:SetSize(20, 20)
    x:SetPoint("TOPRIGHT", -5, -5)
    local xt = Kit.Text(x, 12, "muted")
    xt:SetPoint("CENTER")
    xt:SetText("X")
    x:SetScript("OnClick", function() T:Finish() end)
    b.close = x

    b.skip = Kit.Button(b, 76, 24, L["Passer"])
    b.skip:SetPoint("BOTTOMLEFT", 14, 12)
    b.skip:SetScript("OnClick", function() T:Finish() end)
    b.next = Kit.Button(b, 84, 24, L["Suivant"], "accent")
    b.next:SetPoint("BOTTOMRIGHT", -14, 12)
    b.next:SetScript("OnClick", function() T:Next() end)
    b.prev = Kit.Button(b, 84, 24, L["Précédent"])
    b.prev:SetPoint("RIGHT", b.next, "LEFT", -6, 0)
    b.prev:SetScript("OnClick", function() T:Previous() end)

    -- Échap cache ce cadre (UISpecialFrames) ; un combat cache la fenêtre entière
    v:SetScript("OnHide", function() T:Hidden() end)
    f:HookScript("OnHide", function()
        T:Hidden()
        if not f:IsShown() and not ns.UI.combatHiding then T.pending = nil end   -- fermée par le joueur : relance oubliée
    end)
    f:HookScript("OnShow", function() T:TryPending() end)
end

-- Échap ferme la visite sans fermer la fenêtre : son nom prend la place de celui de la fenêtre dans la liste du jeu
local function EscapeTarget(from, to)
    for i, name in ipairs(UISpecialFrames or {}) do
        if name == from then UISpecialFrames[i] = to end
    end
end

local function Visible(o)
    return type(o) == "table" and o.IsVisible and o:IsVisible() and (o:GetWidth() or 0) > 1 and (o:GetHeight() or 0) > 1
end

-- élément montré -> cadre haut gauche, cadre bas droit ; nil : introuvable, caché ou sans taille
function T:Anchor(step)
    local a, b
    if type(step.anchor) == "function" then
        local ok, x, y = pcall(step.anchor, ns.UI)
        if ok then a, b = x, y end
    else
        a = ns.UI[step.anchor or ""]
    end
    b = b or a
    if Visible(a) and Visible(b) then return a, b end
end

-- à côté de la fenêtre si l'écran a la place, sinon au-dessous ou au-dessus de l'élément, sinon au centre
function T:PlaceBubble(found)
    local f, hole, b = ns.UI.frame, self.hole, self.bubble
    b:ClearAllPoints()
    local left, right, top, bottom = f:GetLeft(), f:GetRight(), hole:GetTop(), hole:GetBottom()
    if not (found and left and right and top and bottom) then
        b:SetPoint("CENTER", f, "CENTER")
        return
    end
    local screen = (UIParent:GetWidth() or 0) * (UIParent:GetEffectiveScale() or 1) / (f:GetEffectiveScale() or 1)
    local need = BUBBLE_W + GAP + 16
    local mid = (top + bottom) / 2 - ((f:GetTop() or top) + (f:GetBottom() or bottom)) / 2
    local play = math.max(0, (f:GetHeight() - b:GetHeight()) / 2)      -- jamais plus haut ni plus bas que la fenêtre
    mid = math.max(-play, math.min(play, mid))
    if left >= need then
        b:SetPoint("RIGHT", f, "LEFT", -(GAP + 14), mid)
    elseif screen - right >= need + RAIL then
        b:SetPoint("LEFT", f, "RIGHT", RAIL + GAP, mid)
    elseif bottom - (f:GetBottom() or 0) >= b:GetHeight() + GAP then
        b:SetPoint("TOP", hole, "BOTTOM", 0, -GAP)
    elseif (f:GetTop() or 0) - top >= b:GetHeight() + GAP then
        b:SetPoint("BOTTOM", hole, "TOP", 0, GAP)
    else
        b:SetPoint("CENTER", f, "CENTER")
    end
end

function T:Render()
    local step, UI = self.STEPS[self.step], ns.UI
    if UI.currentTab ~= step.tab then UI:SelectTab(step.tab) end
    if step.tab == "garrison" then UI:SetGarrisonSub(step.sub or "garrison") end

    local a, z = self:Anchor(step)
    local hole, v, b = self.hole, self.veil, self.bubble
    hole:ClearAllPoints()
    if a then
        hole:SetPoint("TOPLEFT", a, "TOPLEFT", -HOLE_PAD, HOLE_PAD)
        hole:SetPoint("BOTTOMRIGHT", z, "BOTTOMRIGHT", HOLE_PAD, -HOLE_PAD)
    else
        hole:SetPoint("CENTER", v, "CENTER")
        hole:SetSize(1, 1)
    end
    hole:SetShown(a ~= nil)
    v.full:SetShown(a == nil)
    for _, t in ipairs(v.bands) do t:SetShown(a ~= nil) end

    local title, text = self:StepText(step)
    b.title:SetText(title)
    b.text:SetText(text)
    b.count:SetText(("%d / %d"):format(self.step, #self.STEPS))
    b.prev:SetEnabledState(self.step > 1)
    b.next:SetText(self.step < #self.STEPS and L["Suivant"] or L["Terminer"])
    b:SetHeight(34 + math.ceil(b.text:GetStringHeight() or 60) + 68)
    self:PlaceBubble(a ~= nil)
    if self.first then Save({ s = "run", step = self.step, resumed = self.resumed }) end
end

---------------------------------------------------------------------------
-- Déroulé
---------------------------------------------------------------------------
-- combat de boss ou clé mythique en cours : le chrono tourne, on ne bloque pas les clics du joueur
local function Busy()
    local db = DB()
    return db.fighting == "boss" or (db.mythic and db.mythic.run) and true or false
end

local function Open()
    T.paused = false
    GameTooltip:Hide()
    local UI = ns.UI
    if UI.soundPanel then UI.soundPanel:Hide() end
    if UI.titlePicker then UI.titlePicker:Hide() end
    UI:HideConfirm()
    for _, t in ipairs(UI:TakeToasts()) do t.keep = true; T.held[#T.held + 1] = t end
    EscapeTarget("FlyAndForgeFrame", "FlyAndForgeTutorial")
    T.veil:Show()
    T:Render()
end

-- first : visite du premier lancement (progression enregistrée) ; sinon simple relecture
function T:Start(first, step, resumed)
    local UI = ns.UI
    if self.step or not (UI.frame and UI.frame:IsShown()) or InCombat() or Busy() then return false end
    self:Build()
    self.pending = nil
    self.first, self.resumed, self.held = first, resumed, {}
    self.back = { tab = UI.currentTab or "garrison", sub = UI.garrisonSub or "garrison" }
    self.step = math.max(1, math.min(#self.STEPS, math.floor(tonumber(step) or 1)))
    Open()
    return true
end

function T:Next()
    if not self:IsActive() then return end
    if self.step >= #self.STEPS then return self:Finish() end
    self.step = self.step + 1
    self:Render()
end

function T:Previous()
    if not self:IsActive() or self.step <= 1 then return end
    self.step = self.step - 1
    self:Render()
end

local function CloseVeil()
    EscapeTarget("FlyAndForgeTutorial", "FlyAndForgeFrame")
    T.quiet = true
    T.veil:Hide()
    T.quiet = false
end

-- 4 messages au plus à l'écran : ceux déjà là à l'ouverture (résumé au retour) d'abord, puis les plus récents
local function ReleaseToasts()
    local held, room = T.held or {}, 4
    T.held = {}
    for _, keep in ipairs({ true, false }) do
        for i = #held, 1, -1 do
            local t = held[i]
            if (t.keep or false) == keep and room > 0 then t.show, room = true, room - 1 end
        end
    end
    for _, t in ipairs(held) do if t.show then ns.UI:Toast(unpack(t, 1, 4)) end end
end

-- finie, passée ou fermée : même chose, elle ne revient pas toute seule
function T:Finish()
    if not self.step then return end
    self.step, self.paused = nil, false
    CloseVeil()
    if self.first then Save({ s = "done" }) end
    local UI, back = ns.UI, self.back
    if UI.currentTab ~= back.tab then UI:SelectTab(back.tab) end
    UI:SetGarrisonSub(back.sub)
    ReleaseToasts()
end

function T:Pause()
    if not self:IsActive() then return end
    self.paused = true
    CloseVeil()                                      -- messages gardés : la visite reprend, ou se termine
end

-- le voile ou la fenêtre vient de disparaître
function T:Hidden()
    if self.quiet or not self:IsActive() then return end
    -- voile et fenêtre toujours « affichés » : c'est toute l'interface qui est cachée (Alt+Z, cinématique)
    local all = ns.UI.frame:IsShown() and self.veil:IsShown()
    if all or ns.UI.combatHiding then self:Pause() else self:Finish() end
end

-- message à retenir jusqu'à la fin de la visite ?
function T:HoldToast(...)
    if not self:IsActive() then return false end
    self.held[#self.held + 1] = { ... }
    return true
end

-- fin de combat, ou fenêtre rouverte après un combat
function T:TryPending()
    local UI = ns.UI
    if InCombat() or not UI.frame or Busy() then return end
    if not UI.frame:IsShown() then
        if self.pending ~= "replay" or self.step then return end
        self.pending = nil
        UI:Show(true)
        self:Start(false)
    elseif self.step then
        if self.paused then Open() end
    elseif self.pending then
        local p = self.pending
        self.pending = nil
        if p == "replay" then self:Start(false) else self:OnPlayerOpen() end
    end
end

-- le JOUEUR ouvre la fenêtre (bouton, commande) ; jamais appelé quand l'addon la rouvre seul à la connexion
function T:OnPlayerOpen()
    local s = Saved()
    if self.step or not s or s.s == "done" then return end
    if InCombat() then self.pending = "open" return end
    if s.s == "old" then
        Save({ s = "done" })
        ns.F:Print(L["un tutoriel existe maintenant : réglages (engrenage) ou |cffffff00/ff tuto|r."])
    elseif s.s == "new" then
        self:Start(true, 1)
    elseif s.resumed then
        Save({ s = "done" })                         -- déjà reprise une fois : on n'insiste pas
    else
        self:Start(true, s.step, true)
    end
end

-- réglages ou /ff tuto
function T:Replay()
    if self:IsActive() then return end
    if InCombat() then
        if not self.step then self.pending = "replay" end
        ns.F:Print(L["le tutoriel s'ouvrira à la fin du combat."])
        return
    end
    if Busy() then return ns.F:Print(L["termine d'abord ton combat, puis relance le tutoriel."]) end
    if not ns.UI:IsShown() then ns.UI:Show(true) end
    if self.step then return self:TryPending() end   -- visite en pause : elle reprend
    local s = Saved()
    self:Start(s ~= nil and s.s ~= "done")
end

if ns.F and ns.F.RegisterCallback then
    ns.F:RegisterCallback("READY", function()
        T:Classify()
        if ns.UI.frame then T:Build() end
    end)
    ns.F:RegisterCallback("RESET", function() T:Finish() end)
    -- combat lancé par une commande pendant la visite : les clics reviennent au joueur, reprise à la prochaine ouverture
    ns.F:RegisterCallback("BOSS_CHALLENGE", function() T:Pause() end)
    ns.F:RegisterCallback("MYTHIC_START", function() T:Pause() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_DISABLED" then T:Pause()
    elseif event == "PLAYER_REGEN_ENABLED" and DB() then T:TryPending() end
end)
