-- Fly & Forge V2 : fenêtre principale (cartes, dégradés, skins de faction/classe), sans templates Blizzard
-- (seule exception autorisée par la SPEC : CooldownFrameTemplate pour le balayage des sorts).
-- Uniquement des textures couleur (SetColorTexture) et des icônes du jeu.
local ADDON, ns = ...
local L = ns.L
local UI = {}
ns.UI = UI
local Kit = {}
UI.Kit = Kit

UI.ICON = "Interface\\Icons\\INV_Misc_Coin_02"        -- pièce du jeu : or et icône par défaut des messages
UI.LOGO = "Interface\\AddOns\\FlyAndForge\\Logo"      -- Logo.tga : logo carré (titre, réglages, infobulle), jamais recadré
UI.LOGO_ROUND = UI.LOGO .. "Round"                  -- LogoRound.tga : version ronde, pour le bouton minimap

-- Géométrie compacte (toutes les hauteurs de la fenêtre se déduisent d'ici)
local W = 400
local M = 6                        -- marge extérieure des cartes
local GAP = 6                      -- espace entre cartes
local HEADER_H = 66                -- en-tête : avatar 3D (58 px, V7 : ×1,25) + titre, or et or/s sur une ligne
-- animations des modèles 3D : ids d'AnimationData (ordre officiel : 0 Stand, 1 Death, 6 Dead, 9 CombatWound,
-- 16 AttackUnarmed, 17 Attack1H, 18 Attack2H, 32 SpellCast, 46 AttackBow, 49 AttackRifle, 53 SpellCastDirected,
-- 54 SpellCastOmni, 57 Special1H, 58 Special2H, 67 EmoteWave, 68 EmoteCheer, 87 AttackOff)
local ANIM = { stand = 0, death = 1, dead = 6, wound = 9, attack = 17, wave = 67, cheer = 68 }
-- attaque de l'avatar selon le champ `anim` du sort de la spé (Data.SPEC_SPELLS / CLASS_SPELLS) ;
-- chaque liste = ids à essayer dans l'ordre (le 1er que le modèle possède, si HasAnimation existe)
local ATTACK_ANIMS = {
    cast     = { 53, 32, 2 },        -- SpellCastDirected, SpellCast, Spell
    castOmni = { 54, 32, 2 },        -- SpellCastOmni
    melee1h  = { 17, 16 },           -- Attack1H
    melee2h  = { 18, 17 },           -- Attack2H
    dual     = { 17, 16 },           -- alterné avec AttackOff (87)
    ranged   = { 46, 49, 17 },       -- AttackBow, AttackRifle
    unarmed  = { 16, 17 },           -- AttackUnarmed
}
-- critique : animation plus marquée
local CRIT_ANIMS = {
    cast = { 54, 53, 32 }, castOmni = { 54, 33, 32 }, melee1h = { 57, 17 }, melee2h = { 58, 18 },
    dual = { 57, 87, 17 }, ranged = { 46, 49 }, unarmed = { 57, 16 },
}
-- repli si le sort n'a pas d'`anim` : sort pour les classes à mana, arc pour le chasseur, corps à corps sinon
local MANA_CLASSES = { MAGE = true, PRIEST = true, WARLOCK = true, PALADIN = true, SHAMAN = true, EVOKER = true, DRUID = true }
local PILL_H = 16                  -- pilules de bonus et de buffs
local SPELL_H = 38                 -- barre de sorts (icônes de 28 px)
local PLAY_MOB, PLAY_BOSS = 82, 100 -- zone de jeu : hauteur contre les mobs / pendant un boss (chrono + cast)
local CLICK_W = 92                 -- largeur de la carte du clic
local TABBAR_H, TAB_GAP = 20, 4    -- barre d'onglets
local ROW_H, ROWS = 34, 3          -- Garnison : 3 lignes visibles, le reste à la molette
local TAB_W = W - M * 2            -- conteneur d'onglet à la taille minimum (il grandit avec la fenêtre)
local TAB_H = ROWS * ROW_H + 6     -- hauteur minimum de la zone d'onglets (pendant un boss)
local FOOT_H = 32
-- hauteur fixe hors zone de jeu et zone d'onglets
local CHROME_H = M + HEADER_H + GAP + PILL_H + GAP + SPELL_H + GAP + GAP + TABBAR_H + TAB_GAP + GAP + FOOT_H + M
local H = CHROME_H + PLAY_BOSS + TAB_H        -- taille minimum : W × H (3 lignes visibles même pendant un boss)
local MAX_W, MAX_H = 800, 900
local FLOAT_POOL = 16
local MAX_BUFF_PILLS = 6
local MAX_TOASTS = 4
local REFRESH_MIN = 0.25           -- au plus ~4 rafraîchissements par seconde
local PASSIVE_EVERY = 1            -- un pop de gain passif par seconde, au plus
local FONT = "Fonts\\ARIALN.TTF"
local FRIZ = "Fonts\\FRIZQT__.TTF"
local BFONT = FONT                 -- police des boutons / onglets / titres (Friz Quadrata en style « wow »)

-- Style visuel : "moderne" (défaut, flat sombre) | "wow" (option, textures du jeu). Fixé à la création de la fenêtre.
local STYLE = "moderne"
local function IsWow() return STYLE == "wow" end
local TOOLTIP_BG = "Interface\\Tooltips\\UI-Tooltip-Background"
local TOOLTIP_BORDER = "Interface\\Tooltips\\UI-Tooltip-Border"
local DIALOG_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
local DIALOG_BORDER = "Interface\\DialogFrame\\UI-DialogBox-Border"
local STATUSBAR = "Interface\\TargetingFrame\\UI-StatusBar"
local QUALITY_BORDER = "Interface\\Buttons\\UI-ActionButton-Border"
local PORTRAIT_RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local CHECK_BOX, CHECK_MARK = "Interface\\Buttons\\UI-CheckBox-Up", "Interface\\Buttons\\UI-CheckBox-Check"
-- teinte des bordures selon la faction (style « wow ») : Alliance bleu-or, Horde rouge-bronze
local FACTION_TINT = { Alliance = { 0.62, 0.74, 1.00 }, Horde = { 1.00, 0.62, 0.42 } }
-- Bouton de clic : sort principal de la spé / de la classe (Data.SPEC_SPELLS, CLASS_SPELLS), sinon l'arme équipée,
-- sinon une arme selon la classe, sinon un marteau (repli)
local CLICK_ICON = "Interface\\Icons\\INV_Hammer_20"
local CLASS_WEAPON = {
    WARRIOR = "Interface\\Icons\\INV_Hammer_04", PALADIN = "Interface\\Icons\\INV_Hammer_04",
    SHAMAN = "Interface\\Icons\\INV_Hammer_04",
    ROGUE = "Interface\\Icons\\INV_Sword_04", DEATHKNIGHT = "Interface\\Icons\\INV_Sword_04",
    MONK = "Interface\\Icons\\INV_Sword_04",
    MAGE = "Interface\\Icons\\INV_Staff_08", PRIEST = "Interface\\Icons\\INV_Staff_08",
    WARLOCK = "Interface\\Icons\\INV_Staff_08", DRUID = "Interface\\Icons\\INV_Staff_08",
    EVOKER = "Interface\\Icons\\INV_Staff_08",
    HUNTER = "Interface\\Icons\\INV_Weapon_Bow_07",
    DEMONHUNTER = "Interface\\Icons\\INV_Weapon_Glaive_01",
}
local QUESTION = "Interface\\Icons\\INV_Misc_QuestionMark"
local LOCK = "Interface\\LFGFrame\\UI-LFG-ICON-LOCK"
local COIN = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:2:0|t"
local TC1, TC2 = 0.08, 0.92        -- recadrage des icônes
local CREST = {
    Alliance = "Interface\\Icons\\INV_BannerPVP_02",
    Horde    = "Interface\\Icons\\INV_BannerPVP_01",
}
local ORANGE = { 1.00, 0.60, 0.15 }

---------------------------------------------------------------------------
-- Palette active (Kit.C). Modifiée EN PLACE quand le skin change (les tables gardent leur identité).
---------------------------------------------------------------------------
local C = {
    bg = { 0.050, 0.054, 0.072, 0.97 }, header = { 0.095, 0.100, 0.135, 1 }, panel = { 0.105, 0.112, 0.150, 1 },
    card = { 0.092, 0.098, 0.130, 1 }, cardTop = { 0.118, 0.124, 0.165, 1 },
    row = { 0.125, 0.132, 0.175, 1 }, rowHover = { 0.165, 0.172, 0.228, 1 },
    btn = { 0.160, 0.168, 0.220, 1 }, border = { 0.200, 0.210, 0.275, 1 }, edge = { 1, 1, 1, 0.07 },
    accent = { 0.545, 0.424, 1.000 }, gold = { 1.000, 0.824, 0.353 }, goldSoft = { 0.880, 0.740, 0.420 },
    text = { 0.910, 0.915, 0.950 }, muted = { 0.560, 0.580, 0.660 },
    red = { 1.000, 0.330, 0.330 }, green = { 0.300, 0.850, 0.540 },
    class = { 0.780, 0.610, 0.430 },   -- deuxième accent : couleur de classe
}
local DEFAULT = {}
for k, v in pairs(C) do DEFAULT[k] = { v[1], v[2], v[3], v[4] } end
-- surcharges du style « wow » : textes blancs, titres jaune doré (GameFontNormal), fonds translucides
local DEFAULT_WOW = {
    text = { 1, 1, 1 }, muted = { 0.74, 0.74, 0.74 }, gold = { 1, 0.82, 0 }, goldSoft = { 0.95, 0.80, 0.40 },
    accent = { 1, 0.82, 0 }, border = { 0.62, 0.55, 0.42, 1 }, edge = { 1, 1, 1, 0.10 },
    row = { 0, 0, 0, 0.35 }, rowHover = { 0.32, 0.25, 0.06, 0.55 }, btn = { 0.14, 0.11, 0.08, 1 },
    header = { 0.10, 0.08, 0.05, 1 }, card = { 0.04, 0.035, 0.03, 0.82 }, cardTop = { 0.07, 0.06, 0.045, 0.82 },
}
-- en style « wow », le thème de faction ne teinte que ces clés (les fonds restent ceux du jeu)
local WOW_THEME_KEYS = { accent = true, gold = true, goldSoft = true, red = true, green = true }
Kit.C = C
UI.C = C

-- Badges de bonus (ordre d'affichage). Icônes WoW, pas d'emoji. (utilisé aussi par Minimap.lua)
-- label gardé en français (chargement du fichier) : traduit à l'affichage avec L[info.label]
UI.BONUS_INFO = {
    { key = "taxi",  label = "Vent arrière", icon = "Interface\\Icons\\Ability_Mount_Gryphon_01",  color = { 0.35, 0.75, 1.00 } },
    { key = "mount", label = "Monture",      icon = "Interface\\Icons\\Ability_Mount_RidingHorse", color = { 0.30, 0.85, 0.54 } },
    { key = "queue", label = "File",         icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",   color = { 1.00, 0.65, 0.25 } },
    { key = "craft", label = "Artisanat",    icon = "Interface\\Icons\\Trade_BlackSmithing",       color = { 0.92, 0.72, 0.40 } },
    { key = "fish",  label = "Pêche",        icon = "Interface\\Icons\\Trade_Fishing",             color = { 0.30, 0.85, 0.78 } },
}

---------------------------------------------------------------------------
-- Outils généraux
---------------------------------------------------------------------------
local function DB() return ns.F and ns.F.db end

local function SafeCall(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then
        local h = geterrorhandler and geterrorhandler()
        if h then h(err) end
    end
    return ok
end

local function hex(c)
    local f = math.floor
    return string.format("|cff%02x%02x%02x", f(c[1] * 255 + 0.5), f(c[2] * 255 + 0.5), f(c[3] * 255 + 0.5))
end

-- séparateur décimal : virgule en français, point en anglais
local function Comma(s)
    if ns.lang == "en" then return s end
    return (s:gsub("%.", ","))
end

-- Nombre « joli » : décimales à la française pour les petites valeurs, sinon Econ.Format
local function Num(n)
    n = n or 0
    if n < 100 and n ~= math.floor(n) then
        return Comma(string.format(n < 1 and "%.2f" or "%.1f", n))
    end
    return ns.Econ.Format(math.floor(n))
end

local function Mult(m)
    m = m or 1
    if m == math.floor(m) then return tostring(m) end
    local s = string.format("%.2f", m):gsub("0+$", ""):gsub("%.$", "")
    return Comma(s)
end

local function Duration(sec)
    sec = math.floor(sec or 0)
    if sec >= 3600 then
        return L["%d h %02d"]:format(math.floor(sec / 3600), math.floor((sec % 3600) / 60))
    elseif sec >= 60 then
        return L["%d min"]:format(math.floor(sec / 60))
    end
    return L["moins d'une minute"]
end

-- 75 -> "1:15" ; 9 -> "9 s"
local function Clock(sec)
    sec = math.max(0, sec or 0)
    if sec >= 60 then
        return string.format("%d:%02d", math.floor(sec / 60), math.floor(sec % 60))
    end
    return L["%d s"]:format(math.ceil(sec))
end

-- secondes avec une décimale : « 2,5 s » / « 2.5s »
local function Secs1(sec)
    return L["%s s"]:format(Comma(string.format("%.1f", sec or 0)))
end

UI.Num, UI.Mult = Num, Mult
Kit.Num, Kit.Mult, Kit.Duration = Num, Mult, Duration

local function BonusMult()
    if ns.F and ns.F.GetBonusMult then
        local m, active = ns.F:GetBonusMult()
        return m or 1, active or {}
    end
    return 1, {}
end

local function Eff()
    if ns.F and ns.F.GetEffects then return ns.F:GetEffects() end
    return nil
end

-- multiplicateurs d'affichage : temps mort × buffs
local function Mults()
    if ns.F and ns.F.GetMults then
        local g, c = ns.F:GetMults()
        return g or 1, c or g or 1
    end
    local m = BonusMult()
    return m, m
end

-- nom / icône / description selon le skin (classe > faction > base)
local function Label(kind, def)
    if not def then return "?", QUESTION, nil end
    if ns.F and ns.F.Label then
        local n, i, d = ns.F:Label(kind, def)
        return n or def.name or def.id or "?", i or def.icon or QUESTION, d or def.desc
    end
    return def.name or def.id or "?", def.icon or QUESTION, def.desc
end

-- « BÂTIMENTS » -> « B Â T I M E N T S » (petites capitales espacées, UTF-8 sûr)
local function Spaced(s)
    local out = {}
    for ch in s:gmatch("[%z\1-\127\194-\244][\128-\191]*") do out[#out + 1] = ch end
    return table.concat(out, " ")
end

local function Col(c)
    if type(c) == "string" then return C[c] or C.text end
    return c or C.text
end

local function Lighten(c, k)
    k = k or 0.05
    return { math.min(1, c[1] + k), math.min(1, c[2] + k), math.min(1, c[3] + k), c[4] or 1 }
end

local function Scale(c, k, a)
    return { c[1] * k, c[2] * k, c[3] * k, a or 1 }
end

local function ClearCD(cd)
    if cd.Clear then cd:Clear() else cd:SetCooldown(0, 0) end
end

---------------------------------------------------------------------------
-- Thème : chaque élément enregistre une fonction qui réapplique ses couleurs depuis C
---------------------------------------------------------------------------
local themed = {}
local function Themed(fn)
    fn()
    themed[#themed + 1] = fn
end

local function Tex(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

-- Dégradé (API moderne : SetGradient(orientation, CreateColor, CreateColor)) ; repli en couleur unie.
-- VERTICAL : c1 = bas, c2 = haut. HORIZONTAL : c1 = gauche, c2 = droite.
local function Gradient(tex, orient, c1, c2, keepTexture)
    if not keepTexture then tex:SetColorTexture(1, 1, 1, 1) end
    if CreateColor and tex.SetGradient then
        local ok = pcall(tex.SetGradient, tex, orient,
            CreateColor(c1[1], c1[2], c1[3], c1[4] or 1), CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
        if ok then return end
    end
    if keepTexture then
        tex:SetVertexColor(c2[1], c2[2], c2[3], c2[4] or 1)
    else
        tex:SetColorTexture(c2[1], c2[2], c2[3], c2[4] or 1)
    end
end

-- Kit.Text(parent, size, colorKeyOrRGB, flags, layer) : une clé de C suit le skin, une table RGB est fixe
local function Text(parent, size, color, flags, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFont(FONT, size or 12, flags or "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.75)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    if type(color) == "table" then
        fs:SetTextColor(color[1], color[2], color[3], color[4] or 1)
    else
        local key = color or "text"
        Themed(function()
            local c = C[key] or C.text
            fs:SetTextColor(c[1], c[2], c[3])
        end)
    end
    return fs
end

-- bordure 1px (4 textures) ; ajoute :SetBorderColor
local function Border(f, c)
    local edges = {}
    local spec = {
        { "TOPLEFT", "TOPRIGHT", false }, { "BOTTOMLEFT", "BOTTOMRIGHT", false },
        { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true },
    }
    for i, s in ipairs(spec) do
        local e = f:CreateTexture(nil, "BORDER")
        e:SetPoint(s[1]); e:SetPoint(s[2])
        if s[3] then e:SetWidth(1) else e:SetHeight(1) end
        edges[i] = e
    end
    f.SetBorderColor = function(_, r, g, b, a)
        for _, e in ipairs(edges) do e:SetColorTexture(r, g, b, a or 1) end
    end
    f:SetBorderColor(c[1], c[2], c[3], c[4] or 1)
end

-- Kit.Card(parent) : fond légèrement plus clair que la fenêtre (dégradé discret) + bordure 1 px translucide
-- teinte des bordures « wow » (faction du skin courant)
local function Tint()
    local f = UI.skin and UI.skin.faction
    return FACTION_TINT[f or ""] or { 1, 1, 1 }
end

-- style « wow » : bordure de tooltip Blizzard + fond semi-transparent (BackdropTemplate) ; nil si indisponible
local function WowCard(parent)
    local ok, p = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
    if not ok or not p or not p.SetBackdrop then return nil end
    if not pcall(p.SetBackdrop, p, { bgFile = TOOLTIP_BG, edgeFile = TOOLTIP_BORDER, tile = true, tileSize = 16,
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }) then return nil end
    p.bg = p:CreateTexture(nil, "BACKGROUND", nil, 1)    -- calque libre (dégradés de l'en-tête, etc.)
    p.bg:SetPoint("TOPLEFT", 3, -3)
    p.bg:SetPoint("BOTTOMRIGHT", -3, 3)
    p.bg:SetColorTexture(0, 0, 0, 0)
    p.SetBorderColor = function(self, r, g, b, a) self:SetBackdropBorderColor(r, g, b, a or 1) end
    p.ResetBorder = function(self)
        local t = Tint()
        self:SetBackdropBorderColor(t[1], t[2], t[3], 1)
    end
    Themed(function()
        p:SetBackdropColor(C.card[1], C.card[2], C.card[3], C.card[4] or 0.82)
        p:ResetBorder()
    end)
    return p
end

local function Card(parent)
    if IsWow() then
        local p = WowCard(parent)
        if p then return p end
    end
    local p = CreateFrame("Frame", nil, parent)
    p.bg = p:CreateTexture(nil, "BACKGROUND")
    p.bg:SetAllPoints()
    Border(p, C.edge)
    p.ResetBorder = function(self) self:SetBorderColor(C.edge[1], C.edge[2], C.edge[3], C.edge[4] or 1) end
    Themed(function()
        Gradient(p.bg, "VERTICAL", C.card, C.cardTop)
        p:ResetBorder()
    end)
    return p
end

-- Kit.Icon(parent, size) : frame avec .tex recadrée et un cadre fin ; :SetBorderColor(r, g, b[, a])
local function Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    local bd = f:CreateTexture(nil, "BACKGROUND")
    bd:SetAllPoints()
    bd:SetColorTexture(0, 0, 0, 0.9)
    local ring = f:CreateTexture(nil, "BORDER")
    ring:SetPoint("TOPLEFT", 1, -1)
    ring:SetPoint("BOTTOMRIGHT", -1, 1)
    ring:SetColorTexture(1, 1, 1, 0.12)
    local tex = f:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 2, -2)
    tex:SetPoint("BOTTOMRIGHT", -2, 2)
    tex:SetTexCoord(TC1, TC2, TC1, TC2)
    f.tex, f.ring = tex, ring
    f.SetBorderColor = function(_, r, g, b, a) ring:SetColorTexture(r, g, b, a or 1) end
    if IsWow() then
        -- cadre sombre fin + lueur de qualité (bordure de bouton d'action), teintée par SetBorderColor
        ring:SetColorTexture(0.35, 0.30, 0.20, 1)
        local q = f:CreateTexture(nil, "OVERLAY")
        if q:SetTexture(QUALITY_BORDER) ~= false then
            q:SetBlendMode("ADD")
            q:SetPoint("CENTER")
            q:SetSize(size * 1.75, size * 1.75)
            q:SetVertexColor(1, 1, 1, 0)
            f.quality = q
            f.SetBorderColor = function(_, r, g, b, a)
                a = a or 1
                -- les bordures « neutres » (blanc translucide) restent un simple cadre ; les couleurs franches brillent
                local neutral = (a < 0.3) or (math.abs(r - g) < 0.05 and math.abs(g - b) < 0.05 and r > 0.95)
                q:SetVertexColor(r, g, b, neutral and 0 or math.min(1, a))
                ring:SetColorTexture(r * 0.5, g * 0.5, b * 0.5, 1)
            end
        end
    end
    return f
end

-- Kit.Button(parent, w, h, label, style) ; style = "normal" | "accent" | "danger" ; :SetEnabledState(bool), :SetStyle(style)
-- Survol (fond plus clair) posé avec HookScript : utiliser HookScript pour ajouter OnEnter/OnLeave.
-- style « wow » : UIPanelButtonTemplate (rouge et or) ; nil si le template est indisponible
local function WowButton(parent, w, h, label, style)
    local ok, b = pcall(CreateFrame, "Button", nil, parent, "UIPanelButtonTemplate")
    if not ok or not b then return nil end
    if w and h then b:SetSize(w, h) end
    b:SetText(label or "")
    local fs = b:GetFontString()
    if not fs then return nil end
    fs:SetFont(FRIZ, (h and h < 20) and 10 or 11, "")
    b.bg = b:CreateTexture(nil, "BACKGROUND")      -- compatibilité (inutilisé dans ce style)
    b.bg:SetColorTexture(0, 0, 0, 0)
    b.style, b.enabledState = style or "normal", true
    function b:ApplyStyle()
        local f2 = self:GetFontString()
        if not f2 then return end
        if not self.enabledState then
            f2:SetTextColor(0.5, 0.5, 0.5)
        elseif self.style == "accent" then
            f2:SetTextColor(1, 1, 1)
        elseif self.style == "danger" then
            f2:SetTextColor(1, 0.38, 0.32)
        else
            f2:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        end
        if self.style == "accent" and self.enabledState then self:LockHighlight() else self:UnlockHighlight() end
    end
    function b:SetStyle(s)
        self.style = s or "normal"
        self:ApplyStyle()
    end
    function b:SetEnabledState(on)
        self.enabledState = on and true or false
        if on then self:Enable() else self:Disable() end
        self:ApplyStyle()
    end
    b.SetBorderColor = function() end               -- compatibilité (bordure dessinée par le template)
    b.SetBase = function() end
    b:HookScript("OnEnter", function(s) local f2 = s:GetFontString(); if f2 and s.enabledState then f2:SetTextColor(1, 1, 1) end end)
    b:HookScript("OnLeave", function(s) s:ApplyStyle() end)
    b:HookScript("OnMouseUp", function(s) s:ApplyStyle() end)
    Themed(function() b:ApplyStyle() end)
    return b
end

local function Button(parent, w, h, label, style)
    if IsWow() then
        local wb = WowButton(parent, w, h, label, style)
        if wb then return wb end
    end
    local b = CreateFrame("Button", nil, parent)
    if w and h then b:SetSize(w, h) end
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    Border(b, C.border)
    local fs = Text(b, 13, { 1, 1, 1 })
    fs:SetPoint("CENTER")
    fs:SetJustifyH("CENTER")
    b:SetFontString(fs)
    b:SetText(label or "")
    b.style, b.enabledState = style or "normal", true

    function b:ApplyStyle()
        local base, border, txt
        if not self.enabledState then
            base, border, txt = C.btn, { C.border[1], C.border[2], C.border[3], 0.6 }, C.muted
        elseif self.style == "accent" then
            base, border, txt = Scale(C.accent, 0.8), Lighten(C.accent, 0.15), { 1, 1, 1 }
        elseif self.style == "danger" then
            base, border, txt = Scale(C.red, 0.35), { C.red[1], C.red[2], C.red[3], 0.85 }, Lighten(C.red, 0.2)
        else
            base, border, txt = C.btn, C.border, C.text
        end
        self.base = base
        local c = (self.hovered and self.enabledState) and Lighten(base, 0.07) or base
        self.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
        self:SetBorderColor(border[1], border[2], border[3], border[4] or 1)
        fs:SetTextColor(txt[1], txt[2], txt[3])
    end
    function b:SetStyle(s)
        self.style = s or "normal"
        self:ApplyStyle()
    end
    function b:SetEnabledState(on)
        self.enabledState = on and true or false
        if on then self:Enable() else self:Disable() end
        self:ApplyStyle()
    end
    b:HookScript("OnEnter", function(s) s.hovered = true; s:ApplyStyle() end)
    b:HookScript("OnLeave", function(s) s.hovered = false; s:ApplyStyle() end)
    Themed(function() b:ApplyStyle() end)
    return b
end

-- Kit.Bar(parent, w, h, colorKey) : frame ; :SetProgress(0..1) ; .text centré ; colorKey = clé de C ou RGB
local function Bar(parent, w, h, colorKey)
    local f = CreateFrame("Frame", nil, parent)
    h = h or 12
    if w then f:SetWidth(w) end
    f:SetHeight(h)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.03, 0.03, 0.045, 1)
    Border(f, { 0, 0, 0, 1 })
    local fill = f:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 1, -1)
    fill:SetPoint("BOTTOMLEFT", 1, 1)
    fill:SetWidth(1)
    local sheen = f:CreateTexture(nil, "ARTWORK", nil, 1)
    sheen:SetPoint("TOPLEFT", fill, "TOPLEFT")
    sheen:SetPoint("TOPRIGHT", fill, "TOPRIGHT")
    sheen:SetHeight(math.max(1, math.floor(h / 2)))
    Gradient(sheen, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.12 })
    local top = f:CreateTexture(nil, "OVERLAY")          -- liseré clair en haut
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(1)
    top:SetColorTexture(1, 1, 1, 0.18)
    f.fill, f.progress, f.colorKey = fill, 0, colorKey or "accent"
    f.text = Text(f, math.max(9, math.min(12, h - 3)), "text", "OUTLINE")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetJustifyH("CENTER")

    local wowBar = false
    if IsWow() and fill:SetTexture(STATUSBAR) ~= false then
        -- style « wow » : texture de barre du jeu teintée, bordure fine type barre de cast
        wowBar = true
        sheen:SetAlpha(0)
        if h >= 8 then
            local ok, bd = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
            if ok and bd and bd.SetBackdrop and pcall(bd.SetBackdrop, bd, { edgeFile = TOOLTIP_BORDER, edgeSize = 8 }) then
                bd:SetPoint("TOPLEFT", -3, 3)
                bd:SetPoint("BOTTOMRIGHT", 3, -3)
                bd:SetFrameLevel(f:GetFrameLevel() + 1)
                Themed(function() local t = Tint(); bd:SetBackdropBorderColor(t[1] * 0.8, t[2] * 0.8, t[3] * 0.8, 1) end)
            end
        end
    end
    function f:ApplyColor()
        local c = Col(self.colorKey)
        if wowBar then
            fill:SetVertexColor(c[1], c[2], c[3], 1)
        else
            Gradient(fill, "HORIZONTAL", Scale(c, 0.55), { c[1], c[2], c[3], 1 })
        end
    end
    function f:SetColorKey(k)
        self.colorKey = k
        self:ApplyColor()
    end
    function f:SetProgress(p)
        p = tonumber(p) or 0
        if p < 0 then p = 0 elseif p > 1 then p = 1 end
        self.progress = p
        local inner = (self:GetWidth() or 0) - 2
        local px = p * inner
        if inner <= 0 or px < 0.5 then
            fill:Hide(); sheen:Hide()
        else
            fill:SetWidth(px)
            fill:Show(); sheen:Show()
        end
    end
    f:SetScript("OnSizeChanged", function(s) s:SetProgress(s.progress) end)
    Themed(function() f:ApplyColor() end)
    return f
end

-- Kit.Scroll(parent) -> scrollFrame, content. Le scrollFrame remplit le parent (ré-ancrable) ;
-- l'appelant règle la hauteur de content. Molette + petit indicateur de position.
local function Scroll(parent)
    local sf = CreateFrame("ScrollFrame", nil, parent)
    sf:SetAllPoints(parent)
    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(1, 1)
    -- largeur utilisable tout de suite (sans attendre OnSizeChanged) si le parent a déjà une taille
    local pw = parent.GetWidth and parent:GetWidth() or 0
    if pw and pw > 6 then content:SetWidth(pw - 6) end
    sf:SetScrollChild(content)
    local thumb = sf:CreateTexture(nil, "OVERLAY")
    thumb:SetWidth(3)
    thumb:Hide()
    Themed(function() thumb:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.6) end)
    local function Update()
        local range = sf:GetVerticalScrollRange() or 0
        local hgt = sf:GetHeight() or 0
        if range <= 0 or hgt <= 0 then thumb:Hide() return end
        local th = math.max(16, hgt * hgt / (hgt + range))
        local pos = (sf:GetVerticalScroll() or 0) / range
        thumb:SetHeight(th)
        thumb:ClearAllPoints()
        thumb:SetPoint("TOPRIGHT", sf, "TOPRIGHT", -1, -pos * (hgt - th))
        thumb:Show()
    end
    sf:EnableMouseWheel(true)
    sf:SetScript("OnMouseWheel", function(s, delta)
        local range = s:GetVerticalScrollRange() or 0
        local v = (s:GetVerticalScroll() or 0) - delta * 32
        if v < 0 then v = 0 elseif v > range then v = range end
        s:SetVerticalScroll(v)
        Update()
    end)
    sf:SetScript("OnSizeChanged", function(_, w)
        if w and w > 6 then content:SetWidth(w - 6) end
        Update()
    end)
    sf:SetScript("OnScrollRangeChanged", function(s)
        local range = s:GetVerticalScrollRange() or 0
        if (s:GetVerticalScroll() or 0) > range then s:SetVerticalScroll(range) end
        Update()
    end)
    sf.UpdateThumb = Update
    return sf, content
end

-- Kit.Tooltip(owner, lines) : chaînes (la 1re en or, comme un titre) ou {text, r, g, b}
local function Tooltip(owner, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    for i, l in ipairs(lines or {}) do
        if type(l) == "table" then
            local r, g, b = l.r or l[2], l.g or l[3], l.b or l[4]
            if not r then r, g, b = 1, 1, 1 end
            GameTooltip:AddLine(tostring(l.text or l[1] or ""), r, g, b, true)
        elseif i == 1 then
            GameTooltip:AddLine(tostring(l), C.gold[1], C.gold[2], C.gold[3])
        else
            GameTooltip:AddLine(tostring(l), 1, 1, 1, true)
        end
    end
    GameTooltip:Show()
end

local function Section(parent, label)
    if IsWow() then                                  -- titre jaune doré en Friz Quadrata (GameFontNormal)
        local fs = Text(parent, 10, "gold")
        fs:SetFont(FRIZ, 10, "")
        fs:SetText(label)
        return fs
    end
    local fs = Text(parent, 10, "muted")
    fs:SetText(Spaced(label))
    return fs
end

local function SetCrest(tex, path)
    if IsWow() and SetPortraitToTexture then
        tex:SetTexCoord(0, 1, 0, 1)
        if pcall(SetPortraitToTexture, tex, path) then return end
    end
    tex:SetTexture(path)
    tex:SetTexCoord(TC1, TC2, TC1, TC2)
end

-- onglet façon Blizzard (pièces gauche / centre / droite, retournées : ouverture vers le bas) ; nil si indisponible
local TAB_ATLAS = {
    active = { "uiframe-activetab-left", "uiframe-activetab-center", "uiframe-activetab-right" },
    inactive = { "uiframe-tab-left", "uiframe-tab-center", "uiframe-tab-right" },
}
local TAB_FILE = { active = "Interface\\PaperDollInfoFrame\\UI-Character-ActiveTab",
                   inactive = "Interface\\PaperDollInfoFrame\\UI-Character-InActiveTab" }
local TAB_COORDS = { { 0, 0.15625 }, { 0.15625, 0.84375 }, { 0.84375, 1 } }

local function SetTabPiece(tex, kind, i)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(TAB_ATLAS[kind][i])
    local file = info and (info.file or info.filename)
    if file and tex:SetTexture(file) ~= false then
        tex:SetTexCoord(info.leftTexCoord or 0, info.rightTexCoord or 1, info.bottomTexCoord or 1, info.topTexCoord or 0)
        return true
    end
    if tex:SetTexture(TAB_FILE[kind]) == false then return false end
    tex:SetTexCoord(TAB_COORDS[i][1], TAB_COORDS[i][2], 1, 0)
    return true
end

local function WowTab(parent, h, label)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(h)
    local pw = math.floor(h * 0.6)
    local l, m, r = b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND"), b:CreateTexture(nil, "BACKGROUND")
    l:SetPoint("TOPLEFT"); l:SetPoint("BOTTOMLEFT"); l:SetWidth(pw)
    r:SetPoint("TOPRIGHT"); r:SetPoint("BOTTOMRIGHT"); r:SetWidth(pw)
    m:SetPoint("TOPLEFT", l, "TOPRIGHT"); m:SetPoint("BOTTOMRIGHT", r, "BOTTOMLEFT")
    b.pieces = { l, m, r }
    for i, t in ipairs(b.pieces) do
        if not SetTabPiece(t, "inactive", i) then b:Hide(); return nil end
    end
    local fs = b:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FRIZ, 10, "")
    fs:SetShadowOffset(1, -1)
    fs:SetPoint("CENTER", 0, -1)
    b:SetFontString(fs)
    b:SetText(label or "")
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", pw * 0.5, -3); hl:SetPoint("BOTTOMRIGHT", -pw * 0.5, 2)
    hl:SetColorTexture(1, 0.82, 0, 0.12)
    function b:SetStyle(s)
        self.style = s
        local kind = (s == "accent") and "active" or "inactive"
        for i, t in ipairs(self.pieces) do SetTabPiece(t, kind, i) end
        local c = (s == "accent") and { 1, 1, 1 } or C.gold
        fs:SetTextColor(c[1], c[2], c[3])
    end
    b.SetEnabledState = function(self, on) if on then self:Enable() else self:Disable() end end
    b.SetBorderColor = function() end
    b:SetStyle("normal")
    Themed(function() b:SetStyle(b.style) end)
    return b
end

Kit.Text, Kit.Card, Kit.Icon, Kit.Button = Text, Card, Icon, Button
Kit.Bar, Kit.Scroll, Kit.Tooltip = Bar, Scroll, Tooltip
Kit.Section, Kit.Gradient, Kit.Clock = Section, Gradient, Clock   -- extras (hors SPEC, facultatifs)
Kit.Style = function() return STYLE end                            -- "wow" | "moderne" (extra)

-- animation d'échelle compatible (SetScaleFrom/To moderne, sinon SetScale relatif)
local SCALE_ANIM_MAX = 1.3                         -- garde-fou : aucune animation d'échelle au-delà de ×1,3
local function ScaleAnim(ag, from, to, dur, order)
    local a = ag:CreateAnimation("Scale")
    from = math.min(from, SCALE_ANIM_MAX)
    to = math.min(to, SCALE_ANIM_MAX)
    if a.SetScaleFrom then
        a:SetScaleFrom(from, from)
        a:SetScaleTo(to, to)
    else
        -- ancienne API (échelle relative, qui se cumule) : seulement depuis ×1, sinon pas d'échelle
        -- (un zoom 0,35 → 1 deviendrait un ×2,86 incontrôlé)
        local k = (from == 1) and to or 1
        a:SetScale(k, k)
    end
    a:SetDuration(dur)
    a:SetOrigin("CENTER", 0, 0)
    if order then a:SetOrder(order) end
    return a
end

-- pulsation douce en boucle aller-retour
local function Pulse(frame, aFrom, aTo, sTo, dur)
    local ag = frame:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(aFrom)
    a:SetToAlpha(aTo)
    a:SetDuration(dur)
    a:SetSmoothing("IN_OUT")
    if sTo then ScaleAnim(ag, 1, sTo, dur):SetSmoothing("IN_OUT") end
    return ag
end

local function Bounce(frame, low)
    local ag = frame:CreateAnimationGroup()
    ScaleAnim(ag, 1, low or 0.88, 0.06, 1)
    ScaleAnim(ag, low or 0.88, 1, 0.18, 2):SetSmoothing("OUT")
    return ag
end

-- 0.9 : achat conseillé (Econ.BestSpend) en clair : « 47 × Atelier gobelin », « l'amélioration X »
function UI:SpendText(sp)
    if sp.kind == "upgrades" then
        local def = sp.id and ns.Econ.UpgradeDef(sp.id)
        if def then return (Label("upgrade", def)) end
        return L["%d améliorations de la Boutique"]:format(sp.n)
    end
    local def = sp.kind == "personal" and ns.Econ.PersonalDef(sp.id) or ns.Econ.BuildingDef(sp.id)
    return L["%d × %s"]:format(sp.n, (Label(sp.kind, def)))
end

-- 0.9 : info-bulle « pourquoi la garnison est bloquée » (F:GetBlockInfo) -> lignes pour Tooltip()
-- multiplicateur d'un conseil : « 1,14 », « 7,1 », puis format court (« 1,25 K »)
function UI:GainText(m) return m < 10 and Mult(m) or Num(m) end

function UI:BlockLines(b)
    local lines = {
        L["Pourquoi la garnison est bloquée"],
        { L["Elle ne se bat que si elle est sûre de gagner contre %s."]:format((Label("boss", b.def))), 1, 1, 1 },
        { L["Ses dégâts : %s"]:format(Num(b.have)), 1, 0.6, 0.15 },
        { L["Dégâts nécessaires : %s (×%s)"]:format(Num(b.need), b.have > 0 and self:GainText(math.ceil(b.need / b.have * 10) / 10) or "?"), 1, 0.6, 0.15 },
    }
    local sp = b.spend
    if sp then
        lines[#lines + 1] = { L["Meilleur achat : %s, %s po (dégâts ×%s)"]:format(self:SpendText(sp), Num(sp.cost), self:GainText(sp.mult)), 0.3, 0.85, 0.54 }
        if b.enough then lines[#lines + 1] = { L["Cet achat suffit : elle le battra."], 0.3, 0.85, 0.54 } end
    elseif b.nextId then
        lines[#lines + 1] = { L["Prochain achat utile : %s, %s po"]:format(
            (Label("building", ns.Econ.BuildingDef(b.nextId))), Num(b.nextCost)), 0.7, 0.7, 0.7 }
    end
    lines[#lines + 1] = { b.player and L["Tu peux le battre toi-même : « Défier le boss »."]
        or L["Tu peux aussi le défier toi-même, mais il est encore très solide."], 1, 1, 1 }
    return lines
end

---------------------------------------------------------------------------
-- Rafraîchissement limité
---------------------------------------------------------------------------
local lastRefresh, pending = 0, false

function UI:RequestRefresh()
    if not self.frame or not self.frame:IsShown() then return end
    local wait = REFRESH_MIN - (GetTime() - lastRefresh)
    if wait <= 0 then
        self:Refresh()
    elseif not pending then
        pending = true
        C_Timer.After(wait, function()
            pending = false
            if UI.frame and UI.frame:IsShown() then UI:Refresh() end
        end)
    end
end

---------------------------------------------------------------------------
-- Texte flottant (pool partagé clic / passif / critiques, jamais recréé)
---------------------------------------------------------------------------
local floats = {}

local function NewFloat(parent)
    local fr = CreateFrame("Frame", nil, parent)
    fr:SetSize(220, 24)
    fr:SetFrameLevel(parent:GetFrameLevel() + 60)
    fr.text = Text(fr, 18, { 1, 1, 1 }, "OUTLINE")
    fr.text:SetPoint("CENTER")
    fr.text:SetJustifyH("CENTER")
    fr:Hide()
    local ag = fr:CreateAnimationGroup()
    local up = ag:CreateAnimation("Translation")
    up:SetSmoothing("OUT")
    local fade = ag:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    ag:SetScript("OnFinished", function() fr:Hide() end)
    fr.ag, fr.up, fr.fade = ag, up, fade
    fr.started = 0
    return fr
end

local function FloatsEnabled()
    local db = DB()
    return not (db and db.settings and db.settings.floatingText == false)
end

local function PlayFloat(fr, msg, size, flags, color, alpha, anchor, rel, dx, dy, rise, dur)
    fr.ag:Stop()
    fr.text:SetFont(FONT, size, flags)
    fr.text:SetText(msg)
    fr.text:SetTextColor(color[1], color[2], color[3], alpha)
    fr:ClearAllPoints()
    fr:SetPoint("CENTER", anchor, rel or "CENTER", dx, dy)
    fr.up:SetOffset(0, rise)
    fr.up:SetDuration(dur)
    fr.fade:SetStartDelay(dur * 0.5)
    fr.fade:SetDuration(dur * 0.5)
    fr:SetAlpha(1)
    fr.started = GetTime()
    fr:Show()
    fr.ag:Play()
end

local function PickFloat(steal)
    local oldest
    for _, fr in ipairs(floats) do
        if not fr:IsShown() then return fr end
        if not oldest or fr.started < oldest.started then oldest = fr end
    end
    if steal then return oldest end
end

-- Pop du clic : gros, doré, recycle le plus ancien si le pool est plein.
-- size/anchor/rel/dx/dy facultatifs (par défaut : autour du bouton de clic).
function UI:FloatText(msg, color, size, anchor, rel, dx, dy)
    if not self.clickBtn or not FloatsEnabled() then return end
    local fr = PickFloat(true)
    if not fr then return end
    if anchor then
        PlayFloat(fr, msg, size or 16, "OUTLINE", color or C.gold, 1, anchor, rel, dx or 0, dy or 0, 36, 1.0)
    else
        PlayFloat(fr, msg, size or 16, "OUTLINE", color or C.gold, 1, self.clickBtn, "CENTER",
            math.random(-18, 18), math.random(-6, 6), 34, 0.9)
    end
end

-- Pop du gain passif : petit, doré atténué, translucide ; n'utilise qu'un texte libre (ne vole jamais un pop de clic)
function UI:PassivePop(amount)
    if not self.clickBtn or not FloatsEnabled() or not amount or amount <= 0 then return end
    local fr = PickFloat(false)
    if not fr then return end
    PlayFloat(fr, "+" .. Num(amount), 12, "", C.goldSoft, 0.75, self.clickBtn, "CENTER",
        math.random(-30, 30), math.random(-18, -4), 26, 1.1)
end

---------------------------------------------------------------------------
-- Toasts (empilables, pool réutilisé ; indépendants de la fenêtre)
---------------------------------------------------------------------------
local toastPool, toastActive = {}, {}

local function ToastLayout()
    for i, t in ipairs(toastActive) do
        t:ClearAllPoints()
        t:SetPoint("TOP", UIParent, "TOP", 0, -120 - (i - 1) * 54)
    end
end

local function ToastRelease(t)
    for i, x in ipairs(toastActive) do
        if x == t then table.remove(toastActive, i) break end
    end
    t.token = (t.token or 0) + 1
    t.fadeIn:Stop()
    t.fadeOut:Stop()
    t:Hide()
    toastPool[#toastPool + 1] = t
    ToastLayout()
end

local function NewToast()
    local t = CreateFrame("Button", nil, UIParent)
    t:SetSize(360, 48)
    t:SetFrameStrata("DIALOG")
    t.bg = t:CreateTexture(nil, "BACKGROUND")
    t.bg:SetAllPoints()
    Border(t, C.gold)
    Themed(function() Gradient(t.bg, "VERTICAL", C.card, Lighten(C.cardTop, 0.03)) end)
    t.bar = t:CreateTexture(nil, "ARTWORK")
    t.bar:SetPoint("TOPLEFT", 1, -1)
    t.bar:SetPoint("BOTTOMLEFT", 1, 1)
    t.bar:SetWidth(3)
    t.icon = Icon(t, 32)
    t.icon:SetPoint("LEFT", 12, 0)
    t.text = Text(t, 13, { 1, 1, 1 })
    t.text:SetPoint("LEFT", t.icon, "RIGHT", 10, 0)
    t.text:SetWidth(296)
    t.text:SetWordWrap(true)
    if t.text.SetMaxLines then t.text:SetMaxLines(2) end
    local hl = t:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 1, 1, 0.05)
    hl:SetAllPoints()
    local fin = t:CreateAnimationGroup()
    local a1 = fin:CreateAnimation("Alpha")
    a1:SetFromAlpha(0); a1:SetToAlpha(1); a1:SetDuration(0.25)
    t.fadeIn = fin
    local out = t:CreateAnimationGroup()
    local a2 = out:CreateAnimation("Alpha")
    a2:SetFromAlpha(1); a2:SetToAlpha(0); a2:SetDuration(0.45)
    out:SetScript("OnFinished", function() ToastRelease(t) end)
    t.fadeOut = out
    t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    t:SetScript("OnClick", function(s) ToastRelease(s) end)
    t:Hide()
    return t
end

-- UI:Toast(text, icon, rgb[, seconds]) ; seconds (facultatif, hors SPEC) = durée d'affichage, 4 s par défaut
function UI:Toast(text, icon, rgb, seconds)
    if #toastActive >= MAX_TOASTS then ToastRelease(toastActive[1]) end
    local t = table.remove(toastPool) or NewToast()
    local c = rgb or C.gold
    local r, g, b = c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1
    t.bar:SetColorTexture(r, g, b, 1)
    t:SetBorderColor(r, g, b, 0.55)
    t.icon.tex:SetTexture(icon or UI.ICON)
    t.icon:SetBorderColor(r, g, b, 0.6)
    t.text:SetText(text or "")
    t.text:SetTextColor(math.min(1, r * 0.5 + 0.5), math.min(1, g * 0.5 + 0.5), math.min(1, b * 0.5 + 0.5))
    toastActive[#toastActive + 1] = t
    ToastLayout()
    t:SetAlpha(1)
    t:Show()
    t.fadeIn:Play()
    t.token = (t.token or 0) + 1
    local token = t.token
    C_Timer.After(seconds or 4, function()
        if t.token == token and t:IsShown() then t.fadeOut:Play() end
    end)
end

---------------------------------------------------------------------------
-- Onglets (Panels.lua appelle RegisterTab dès son chargement, avant la création de la fenêtre)
---------------------------------------------------------------------------
local tabs, tabOrder = {}, {}

-- icônes par défaut si l'onglet n'en fournit pas (6e paramètre de RegisterTab)
local TAB_ICONS = {
    garrison = "Interface\\Icons\\INV_Hammer_20", shop = "Interface\\Icons\\INV_Misc_Coin_01",
    talents = "Interface\\Icons\\INV_Misc_Book_09", gear = "Interface\\Icons\\INV_Chest_Chain",
    achievements = "Interface\\Icons\\INV_Misc_Trophy_03",
}
local ICON_TAB_W = 30

-- UI:RegisterTab(id, label, build, refresh, order, icon)  -- icon : chemin Interface\Icons\... (facultatif)
-- label : texte français (appelé au chargement de Panels.lua), traduit à l'affichage avec L[t.label]
function UI:RegisterTab(id, label, build, refresh, order, icon)
    if not id then return end
    local t = tabs[id]
    if not t then
        t = { id = id }
        tabs[id] = t
        tabOrder[#tabOrder + 1] = t
    end
    t.label, t.build, t.refresh, t.order = label or id, build, refresh, order or 100
    t.icon = icon or t.icon or TAB_ICONS[id] or QUESTION
    if t.button and t.button.tabIcon then t.button.tabIcon:SetTexture(t.icon) end
    table.sort(tabOrder, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return tostring(a.id) < tostring(b.id)
    end)
    if self.tabBar then self:LayoutTabs() end
end

-- UI:SetTabLocked(id, locked, reason) : onglet visible mais grisé ; le clic affiche la raison au lieu d'ouvrir.
-- (Panels peut l'appeler ; sans appel explicite, l'onglet « mythic » se verrouille d'après F:GetMythic().unlocked.)
function UI:SetTabLocked(id, locked, reason, auto)
    local t = tabs[id]
    if not t then return end
    if not auto then t.lockManual = true end
    locked = locked and true or false
    if t.locked == locked and t.lockReason == reason then return end
    t.locked, t.lockReason = locked, reason
    if t.button then self:StyleTab(t) end
end

function UI:StyleTab(t)
    local b = t.button
    if not b then return end
    b:SetStyle(t.id == self.currentTab and "accent" or "normal")
    b:SetAlpha(t.locked and 0.5 or 1)
    if b.tabIcon then b.tabIcon:SetDesaturated(t.locked) end
    if t.locked then
        local fs = b:GetFontString()
        if fs then fs:SetTextColor(0.55, 0.55, 0.55) end
    end
end

-- libellés si la place suffit, sinon icônes (avec info-bulle) ; suit la largeur de la fenêtre
function UI:LayoutTabs()
    local bar = self.tabBar
    local avail = (bar:GetWidth() and bar:GetWidth() > 0) and bar:GetWidth() or (self.tabW or TAB_W)
    local need = 0
    for _, t in ipairs(tabOrder) do
        if not t.button then
            local b = IsWow() and WowTab(bar, TABBAR_H + 2, L[t.label])
            if not b then
                b = Button(bar, 60, TABBAR_H, L[t.label])
                b:GetFontString():SetFont(BFONT, IsWow() and 10 or 11, "")
            end
            b.tabIcon = b:CreateTexture(nil, "ARTWORK")
            b.tabIcon:SetSize(16, 16)
            b.tabIcon:SetPoint("CENTER", 0, IsWow() and -1 or 0)
            b.tabIcon:SetTexCoord(TC1, TC2, TC1, TC2)
            b.tabIcon:SetTexture(t.icon or QUESTION)
            b.tabIcon:Hide()
            b:SetScript("OnClick", function()
                if t.locked then
                    UI:Toast(t.lockReason or L["%s : pas encore disponible."]:format(L[t.label]), t.icon, C.muted, 2.5)
                    return
                end
                UI:SelectTab(t.id)
            end)
            b:HookScript("OnEnter", function(s)
                local lines = { L[t.label] }
                if t.locked then lines[2] = { t.lockReason or L["Pas encore disponible."], 1, 0.4, 0.35 } end
                Tooltip(s, lines)
            end)
            b:HookScript("OnLeave", function() GameTooltip:Hide() end)
            t.button = b
        end
        t.button:SetText(L[t.label])
        t.labelW = math.max(54, (t.button:GetFontString():GetStringWidth() or 40) + 18)
        need = need + t.labelW + 3
    end
    local iconMode = (need - 3) > avail
    self.tabIconMode = iconMode
    local x = 0
    for _, t in ipairs(tabOrder) do
        local b = t.button
        if iconMode then
            b:SetText("")
            b.tabIcon:Show()
            b:SetWidth(ICON_TAB_W)
        else
            b:SetText(L[t.label])
            b.tabIcon:Hide()
            b:SetWidth(t.labelW)
        end
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        self:StyleTab(t)
        x = x + b:GetWidth() + 3
    end
end

-- verrouillage automatique de l'onglet Mythique (si Panels ne le gère pas lui-même)
function UI:UpdateAutoLocks()
    local t = tabs.mythic
    if not t or t.lockManual or not (ns.F and ns.F.GetMythic) then return end
    local m = ns.F:GetMythic()
    if not m then return end
    local reason
    if not m.unlocked then
        local need = ns.Data.MYTHIC and ns.Data.MYTHIC.unlockZone or 20
        local db = DB()
        local have = db and db.counters and db.counters.maxZone or 0
        reason = L["Atteins la zone %d pour débloquer les donjons mythiques (record : zone %d)."]:format(need, have)
    end
    self:SetTabLocked("mythic", not m.unlocked, reason, true)
end

-- Le conteneur reçu par build(container) a une taille réelle dès le build (self.tabW × self.tabH) ;
-- il est redimensionné avec la fenêtre (Relayout), puis refresh(container) est rappelé.
function UI:SelectTab(id)
    local t = tabs[id]
    if not t then return end
    self.currentTab = id
    if not self.tabArea then return end            -- appliqué à la création de la fenêtre
    for _, o in ipairs(tabOrder) do
        if o.container and o ~= t then o.container:Hide() end
        if o.button then self:StyleTab(o) end
    end
    if not t.container then
        local c = CreateFrame("Frame", nil, self.tabArea)
        c:SetSize(self.tabW or TAB_W, self.tabH or TAB_H)
        c:SetPoint("TOPLEFT", self.tabArea, "TOPLEFT", 0, 0)
        t.container = c
        if t.build then SafeCall(t.build, c) end
    end
    t.container:Show()
    if t.refresh and self.frame:IsShown() then SafeCall(t.refresh, t.container) end
end

---------------------------------------------------------------------------
-- Construction : en-tête, pilules, sorts, zone de jeu, rare, pied (format compact)
---------------------------------------------------------------------------
function UI:BuildHeader(f)
    local header = Card(f)
    header:SetPoint("TOPLEFT", M, -M)
    header:SetPoint("TOPRIGHT", -M, -M)
    header:SetHeight(HEADER_H)
    local line = header:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", 1, 1); line:SetPoint("BOTTOMRIGHT", -1, 1); line:SetHeight(2)
    Themed(function()
        local top = { C.header[1] + C.accent[1] * 0.10, C.header[2] + C.accent[2] * 0.10, C.header[3] + C.accent[3] * 0.10, 1 }
        Gradient(header.bg, "VERTICAL", Scale(C.header, 0.85), top)
        Gradient(line, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.9 }, { C.accent[1], C.accent[2], C.accent[3], 0.1 })
    end)
    header:EnableMouse(true)
    header:RegisterForDrag("LeftButton")
    header:SetScript("OnDragStart", function() f:StartMoving() end)
    header:SetScript("OnDragStop", function()
        f:StopMovingOrSizing()
        local p, _, rp, x, y = f:GetPoint()
        local db = DB()
        if db and p then db.settings.point = { p, rp, x, y } end
    end)

    -- avatar 3D du perso (V6) : portrait PlayerModel dans un cadre carré ; repli sur le blason seul si indisponible
    local AV = HEADER_H - 8
    local avFrame = CreateFrame("Frame", nil, header)
    avFrame:SetSize(AV, AV)
    avFrame:SetPoint("LEFT", 5, 0)
    local avbg = avFrame:CreateTexture(nil, "BACKGROUND")
    avbg:SetAllPoints()
    avbg:SetColorTexture(0.03, 0.03, 0.05, 1)
    Border(avFrame, C.gold)
    local okM, model = pcall(CreateFrame, "PlayerModel", nil, avFrame)
    if okM and model and model.SetUnit then
        model:SetPoint("TOPLEFT", 1, -1)
        model:SetPoint("BOTTOMRIGHT", -1, 1)
        model:SetScript("OnAnimFinished", function(m) pcall(m.SetAnimation, m, ANIM.stand) end)
        self.avatar = model
        Themed(function()
            if IsWow() then
                local t = Tint()
                avFrame:SetBorderColor(t[1], t[2], t[3], 0.9)
            else
                avFrame:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.7)
            end
        end)
    else
        avFrame:Hide()
        avFrame = nil
    end
    self.avatarFrame = avFrame
    if avFrame and avFrame.SetClipsChildren then pcall(avFrame.SetClipsChildren, avFrame, true) end   -- garde-fou

    -- blason de faction : petit, sur le coin de l'avatar (ou seul, à gauche, sans avatar) ;
    -- portrait rond cerclé d'or en style « wow », icône carrée en style « moderne »
    local crestSize = avFrame and 16 or 28
    local crest
    if IsWow() then
        crest = CreateFrame("Frame", nil, header)
        crest:SetSize(crestSize, crestSize)
        crest.tex = crest:CreateTexture(nil, "ARTWORK")
        crest.tex:SetAllPoints()
        local ring = crest:CreateTexture(nil, "OVERLAY")
        if ring:SetTexture(PORTRAIT_RING) ~= false then
            local k = crestSize / 20                   -- mêmes proportions que les boutons de minicarte
            ring:SetSize(53 * k, 53 * k)
            ring:SetPoint("TOPLEFT", crest, "TOPLEFT", -6 * k, 5 * k)
            crest.ring = ring
        end
        crest.SetBorderColor = function(_, r, g, b) if crest.ring then crest.ring:SetVertexColor(r, g, b) end end
    else
        crest = Icon(header, crestSize)
    end
    if avFrame then
        crest:SetPoint("CENTER", avFrame, "BOTTOMRIGHT", -3, 3)
        crest:SetFrameLevel(avFrame:GetFrameLevel() + 6)
    else
        crest:SetPoint("LEFT", 6, 0)
    end
    SetCrest(crest.tex, UI.ICON)
    Themed(function()
        if IsWow() then
            local t = Tint()
            crest:SetBorderColor(t[1], t[2], t[3], 1)
        else
            crest:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.7)
        end
    end)
    self.crest = crest

    local idAnchor = avFrame or crest
    local title = Text(header, 14)
    title:SetPoint("TOPLEFT", idAnchor, "TOPRIGHT", (IsWow() and 10 or 8) + 24, avFrame and -3 or 1)
    -- logo à gauche du titre : simple texture, elle ne prend pas la souris (on peut glisser la fenêtre dessus)
    local logo = header:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(18, 18)
    logo:SetPoint("RIGHT", title, "LEFT", -6, 0)
    if IsWow() then title:SetFont(FRIZ, 13, "") end
    Themed(function()
        if IsWow() then
            title:SetText("Fly & Forge")
            title:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        else
            title:SetText("Fly " .. hex(C.gold) .. "&|r Forge")
        end
    end)
    self.subtitle = Text(header, 9, "class")
    self.subtitle:SetPoint("BOTTOMLEFT", idAnchor, "BOTTOMRIGHT", IsWow() and 10 or 8, avFrame and 4 or 0)
    self.subtitle:SetWidth(170)                      -- titre actif « Nom le Maître-forge · Horde » tronqué si trop long

    -- clic sur le nom / le titre -> sélecteur de titre (V6) ; on peut aussi y glisser la fenêtre
    local tbtn = CreateFrame("Button", nil, header)
    tbtn:SetPoint("TOPLEFT", self.subtitle, "TOPLEFT", -2, 3)
    tbtn:SetPoint("BOTTOMRIGHT", self.subtitle, "BOTTOMRIGHT", 2, -3)
    tbtn:SetFrameLevel(header:GetFrameLevel() + 4)
    local thl = tbtn:CreateTexture(nil, "HIGHLIGHT")
    thl:SetAllPoints()
    thl:SetColorTexture(1, 1, 1, 0.06)
    tbtn:RegisterForClicks("LeftButtonUp")
    tbtn:RegisterForDrag("LeftButton")
    tbtn:SetScript("OnDragStart", function() f:StartMoving() end)
    tbtn:SetScript("OnDragStop", function() f:StopMovingOrSizing(); UI:SaveGeometry() end)
    tbtn:SetScript("OnClick", function() UI:OpenTitlePicker() end)
    tbtn:SetScript("OnEnter", function(s) Tooltip(s, { L["Titre"], { L["Clic : choisir un titre parmi ceux débloqués."], 1, 1, 1 } }) end)
    tbtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- effet « glow » des titres prestigieux : léger pulse d'alpha du sous-titre
    local glow = CreateFrame("Frame", nil, header)
    glow:Hide()
    glow.t = 0
    glow:SetScript("OnUpdate", function(s, dt)
        s.t = s.t + (dt or 0)
        UI.subtitle:SetAlpha(0.72 + 0.28 * math.sin(s.t * 3.2))
    end)
    glow:SetScript("OnHide", function() UI.subtitle:SetAlpha(1) end)
    self.titleGlow = glow

    -- badge de difficulté NG+ (V7), juste à droite de « Fly & Forge »
    local ng = CreateFrame("Frame", nil, header)
    ng:SetSize(40, 15)
    ng:SetPoint("LEFT", title, "RIGHT", 6, 0)
    ng:SetFrameLevel(header:GetFrameLevel() + 3)
    ng.bg = ng:CreateTexture(nil, "BACKGROUND")
    ng.bg:SetAllPoints()
    Border(ng, { 1, 1, 1, 1 })
    ng.text = ng:CreateFontString(nil, "OVERLAY")
    ng.text:SetFont(IsWow() and FRIZ or FONT, 10, "OUTLINE")
    ng.text:SetPoint("CENTER", 0, 0)
    ng.pulse = Pulse(ng, 0.55, 1, 1.08, 0.5)
    ng:EnableMouse(true)
    ng:SetScript("OnEnter", function(s)
        local info = s.info or {}
        local lines = { info.level and info.level > 0 and L["Nouvelle partie +%d"]:format(info.level) or L["Difficulté normale"] }
        if info.level and info.level > 0 then
            lines[2] = { L["PV des ennemis ×%s, des ennemis mythiques ×%s."]:format(Num(info.hpMult or 1), Num(info.mythicMult or 1)), 1, 1, 1 }
            lines[3] = { L["Monte de 1 à chaque Faveur des Titans ; revient à 0 à l'Ascension."], 0.7, 0.7, 0.7 }
        else
            lines[2] = { L["Chaque Faveur des Titans fait passer en NG+1, NG+2… (ennemis bien plus résistants)."], 0.7, 0.7, 0.7 }
        end
        Tooltip(s, lines)
    end)
    ng:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.ngBadge = ng

    -- montures actives (V5, 1 ou 2 en V7) : petites icônes à droite du titre ; elles s'illuminent pendant un
    -- bonus griffon / monture
    self.mountIcons = {}
    local prev = ng
    for i = 1, 2 do
        local mount = Icon(header, 14)
        mount:SetPoint("LEFT", prev, "RIGHT", i == 1 and 5 or 3, 0)
        mount:SetFrameLevel(header:GetFrameLevel() + 3)
        mount:EnableMouse(true)
        mount.glow = mount:CreateTexture(nil, "BACKGROUND", nil, -1)
        mount.glow:SetPoint("TOPLEFT", -3, 3)
        mount.glow:SetPoint("BOTTOMRIGHT", 3, -3)
        mount.glow:SetColorTexture(0.35, 0.75, 1, 0.55)
        mount.glow:Hide()
        mount.pulse = Pulse(mount, 0.6, 1, 1.12, 0.5)
        mount:SetScript("OnEnter", function(s)
            if s.def then
                Tooltip(s, { s.def.name or L["Monture"], { s.boosting and L["Bonus de voyage actif !"] or L["Monture active"], 0.7, 0.7, 0.7 } })
            end
        end)
        mount:SetScript("OnLeave", function() GameTooltip:Hide() end)
        mount:Hide()
        self.mountIcons[i] = mount
        prev = mount
    end
    self.mountIcon = self.mountIcons[1]

    local close = CreateFrame("Button", nil, header)
    close:SetSize(16, 16)
    close:SetPoint("TOPRIGHT", -4, -3)
    local cbg = Tex(close, "BACKGROUND", C.red, 0)
    cbg:SetAllPoints()
    local cx = Text(close, 12, { C.muted[1], C.muted[2], C.muted[3] })
    cx:SetPoint("CENTER", 0, 0)
    cx:SetJustifyH("CENTER")
    cx:SetText("X")
    close:SetScript("OnEnter", function() cx:SetTextColor(1, 1, 1); cbg:SetColorTexture(C.red[1], C.red[2], C.red[3], 0.55) end)
    close:SetScript("OnLeave", function() cx:SetTextColor(unpack(C.muted)); cbg:SetColorTexture(C.red[1], C.red[2], C.red[3], 0) end)
    close:SetScript("OnClick", function() UI:Hide() end)

    -- 0.9 : engrenage à gauche de la croix : ouvre / ferme les réglages (comme le clic droit sur le haut-parleur)
    local gear = CreateFrame("Button", nil, header)
    gear:SetSize(16, 16)
    gear:SetPoint("RIGHT", close, "LEFT", -3, 0)
    local gi = gear:CreateTexture(nil, "ARTWORK")
    gi:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gi:SetAllPoints()
    local gh = gear:CreateTexture(nil, "HIGHLIGHT")
    gh:SetTexture("Interface\\Buttons\\UI-OptionsButton")
    gh:SetBlendMode("ADD")
    gh:SetAlpha(0.5)
    gh:SetAllPoints()
    gear:SetScript("OnClick", function() GameTooltip:Hide(); UI:ToggleSoundPanel() end)
    gear:SetScript("OnEnter", function(s) Tooltip(s, { L["Réglages"] }) end)
    gear:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.gearBtn = gear

    if IsWow() then                                  -- bouton de fermeture Blizzard, dans le coin du cadre
        local ok, cb = pcall(CreateFrame, "Button", nil, f, "UIPanelCloseButton")
        if ok and cb then
            cb:SetSize(26, 26)
            cb:ClearAllPoints()
            cb:SetPoint("TOPRIGHT", f, "TOPRIGHT", 6, 6)
            cb:SetFrameLevel(f:GetFrameLevel() + 45)
            cb:SetScript("OnClick", function() UI:Hide() end)
            close:Hide()
            gear:ClearAllPoints()
            gear:SetPoint("TOPRIGHT", header, "TOPRIGHT", -20, -3)   -- la croix Blizzard déborde dans l'en-tête
        end
    end

    -- haut-parleur (sous la croix) : clic gauche = couper / remettre, clic droit = réglages
    local spk = CreateFrame("Button", nil, header)
    spk:SetSize(16, 16)
    spk:SetPoint("BOTTOMRIGHT", -4, 4)
    spk.icon = spk:CreateTexture(nil, "ARTWORK")
    spk.icon:SetAllPoints()
    if spk.CreateLine then                          -- trait rouge en diagonale quand c'est coupé
        local ln = spk:CreateLine(nil, "OVERLAY")
        ln:SetThickness(2)
        ln:SetColorTexture(1, 0.3, 0.3, 0.95)
        -- cadre de référence explicite (spk, toujours positionné) : jamais de géométrie dégénérée
        ln:SetStartPoint("TOPLEFT", spk, 1, -1)
        ln:SetEndPoint("BOTTOMRIGHT", spk, -1, 1)
        ln:Hide()
        spk.slash = ln
    end
    local shl = spk:CreateTexture(nil, "HIGHLIGHT")
    shl:SetColorTexture(1, 1, 1, 0.12)
    shl:SetAllPoints()
    spk:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    spk:SetScript("OnClick", function(s, btn)
        if btn == "RightButton" then
            UI:ToggleSoundPanel()
        elseif ns.Sound and ns.Sound.ToggleMute then
            ns.Sound:ToggleMute()
        end
        if GameTooltip:IsOwned(s) then s:GetScript("OnEnter")(s) end
    end)
    spk:SetScript("OnEnter", function(s)
        local S = ns.Sound
        local muted = S and S.IsMuted and S:IsMuted()
        Tooltip(s, {
            L["Bruitages"],
            { muted and L["Coupés"] or L["Actifs"], muted and 1 or 0.3, muted and 0.33 or 0.85, muted and 0.33 or 0.54 },
            { L["Clic gauche : couper / remettre"], 0.8, 0.8, 0.8 },
            { L["Clic droit : réglages (son, taille de la fenêtre)"], 0.8, 0.8, 0.8 },
        })
    end)
    spk:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.speaker = spk

    -- or et or/s sur une seule ligne, à gauche de la colonne croix / haut-parleur
    self.gpsText = Text(header, 10, "muted")
    self.gpsText:SetPoint("RIGHT", header, "RIGHT", -26, 0)
    self.gpsText:SetJustifyH("RIGHT")
    self.goldText = Text(header, 17, "gold")
    self.goldText:SetPoint("RIGHT", self.gpsText, "LEFT", -6, 0)
    self.goldText:SetJustifyH("RIGHT")
    self.header = header
end

local function NewPill(parent, col)
    local b = CreateFrame("Frame", nil, parent)
    b:SetHeight(PILL_H)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    Border(b, col)
    b.glow = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.glow:SetPoint("TOPLEFT", 1, -1); b.glow:SetPoint("TOPRIGHT", -1, -1); b.glow:SetHeight(math.floor(PILL_H / 2))
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(PILL_H - 4, PILL_H - 4)
    b.icon:SetPoint("LEFT", 3, 0)
    b.icon:SetTexCoord(TC1, TC2, TC1, TC2)
    b.text = Text(b, 10, { 1, 1, 1 })
    b.text:SetPoint("LEFT", b.icon, "RIGHT", 4, 0)
    function b:SetColor(c)
        self.bg:SetColorTexture(c[1], c[2], c[3], 0.16)
        self:SetBorderColor(c[1], c[2], c[3], 0.55)
        Gradient(self.glow, "VERTICAL", { c[1], c[2], c[3], 0 }, { c[1], c[2], c[3], 0.18 })
        self.text:SetTextColor(c[1], c[2], c[3])
    end
    b:SetColor(col)
    b:Hide()
    return b
end

function UI:BuildPills(f)
    local bar = CreateFrame("Frame", nil, f)
    bar:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -GAP)
    bar:SetPoint("TOPRIGHT", self.header, "BOTTOMRIGHT", 0, -GAP)
    bar:SetHeight(PILL_H)
    self.pillBar = bar
    self.noBonus = Text(bar, 9, "muted")
    self.noBonus:SetPoint("LEFT", 2, 0)
    self.noBonus:SetWidth(W - M * 2)
    self.noBonus:SetText(L["Aucun bonus : griffon, monture, file, artisanat ou pêche pour accélérer."])
    self.badges = {}
    for _, info in ipairs(UI.BONUS_INFO) do
        local b = NewPill(bar, info.color or C.green)
        b.icon:SetTexture(info.icon)
        self.badges[info.key] = b
    end
    self.buffPills = {}
    for i = 1, MAX_BUFF_PILLS do
        self.buffPills[i] = NewPill(bar, C.class)
    end
end

function UI:BuildSpells(f)
    local card = Card(f)
    card:SetPoint("TOPLEFT", self.pillBar, "BOTTOMLEFT", 0, -GAP)
    card:SetPoint("TOPRIGHT", self.pillBar, "BOTTOMRIGHT", 0, -GAP)
    card:SetHeight(SPELL_H)
    self.spellCard = card
    self.spellSlots = {}
    local spells = ns.Data.SPELLS or {}
    local slotW = math.floor((W - M * 2 - 12) / 4)
    local ICON = SPELL_H - 10
    for i = 1, math.min(4, #spells) do
        local def = spells[i]
        local s = CreateFrame("Button", nil, card)
        s:SetSize(ICON, ICON)
        s:SetPoint("LEFT", card, "LEFT", 6 + (i - 1) * slotW, 0)
        s.def = def
        s.icon = Icon(s, ICON)
        s.icon:SetAllPoints()
        s.cd = CreateFrame("Cooldown", nil, s, "CooldownFrameTemplate")
        s.cd:SetPoint("TOPLEFT", s.icon.tex, "TOPLEFT")
        s.cd:SetPoint("BOTTOMRIGHT", s.icon.tex, "BOTTOMRIGHT")
        if s.cd.SetHideCountdownNumbers then s.cd:SetHideCountdownNumbers(true) end
        if s.cd.SetDrawBling then s.cd:SetDrawBling(false) end   -- pas d'éclat lumineux à la fin des recharges
        local over = CreateFrame("Frame", nil, s)
        over:SetAllPoints()
        over:SetFrameLevel(s.cd:GetFrameLevel() + 2)
        s.lock = over:CreateTexture(nil, "OVERLAY")
        s.lock:SetTexture(LOCK)
        s.lock:SetSize(14, 14)
        s.lock:SetPoint("CENTER")
        s.lock:Hide()
        local hl = s:CreateTexture(nil, "HIGHLIGHT")
        hl:SetColorTexture(1, 1, 1, 0.12)
        hl:SetAllPoints()
        s.name = Text(card, 10, "class")
        s.name:SetPoint("TOPLEFT", s, "TOPRIGHT", 5, -1)
        s.name:SetWidth(slotW - ICON - 10)
        s.status = Text(card, 9, "muted")
        s.status:SetPoint("BOTTOMLEFT", s, "BOTTOMRIGHT", 5, 1)
        s.status:SetWidth(slotW - ICON - 10)
        s.bounce = Bounce(s, 0.85)
        s:RegisterForClicks("LeftButtonUp")
        s:SetScript("OnClick", function(self2)
            local ok, reason = ns.F:CastSpell(self2.def.id)
            if ok then
                self2.bounce:Stop()
                self2.bounce:Play()
            elseif reason then
                local _, icon = Label("spell", self2.def)
                UI:Toast(reason, icon, C.red, 2.5)
            end
            UI:Refresh()
        end)
        s:SetScript("OnEnter", function(self2) UI:SpellTooltip(self2) end)
        s:SetScript("OnLeave", function() GameTooltip:Hide() end)
        s.readyAt = 0
        self.spellSlots[i] = s
    end
end

-- répartit les 4 sorts sur la largeur courante de la fenêtre
function UI:LayoutSpells(width)
    local card = self.spellCard
    if not card or not self.spellSlots then return end
    local slotW = math.floor(((width or W) - M * 2 - 12) / 4)
    local ICON = SPELL_H - 10
    for i, s in ipairs(self.spellSlots) do
        s:ClearAllPoints()
        s:SetPoint("LEFT", card, "LEFT", 6 + (i - 1) * slotW, 0)
        s.name:SetWidth(slotW - ICON - 10)
        s.status:SetWidth(slotW - ICON - 10)
    end
end

local function UnlockText(db, unlock)
    if not unlock then return nil end
    if unlock.bossKillsTotal then
        local have = ns.Econ.Stat and ns.Econ.Stat(db, "bossKillsTotal") or 0
        return L["Se débloque après %d boss vaincus (%d/%d)."]:format(unlock.bossKillsTotal,
            math.min(have, unlock.bossKillsTotal), unlock.bossKillsTotal)
    end
    return L["Pas encore débloqué."]
end

function UI:SpellTooltip(s)
    local db, def = DB(), s.def
    if not db or not def then return end
    local name, _, desc = Label("spell", def)
    local lines = { name }
    if desc then lines[#lines + 1] = desc end
    local eff = Eff() or {}
    local durMult = eff.spellDur or 1
    local kind = def.kind
    local good = { 0.6, 0.9, 0.6 }
    if kind == "gps" then
        lines[#lines + 1] = { L["Production ×%s pendant %s."]:format(Mult(def.mult), Clock((def.duration or 0) * durMult)), good[1], good[2], good[3] }
    elseif kind == "click" then
        lines[#lines + 1] = { L["Clic ×%s pendant %s."]:format(Mult(def.mult), Clock((def.duration or 0) * durMult)), good[1], good[2], good[3] }
    elseif kind == "autoclick" then
        lines[#lines + 1] = { L["%s clics par seconde pendant %s."]:format(Num(def.cps or 0), Clock((def.duration or 0) * durMult)), good[1], good[2], good[3] }
    elseif kind == "instant" then
        lines[#lines + 1] = { L["Rapporte %s de production immédiatement."]:format(Duration(def.gpsSeconds or 0)), good[1], good[2], good[3] }
    end
    lines[#lines + 1] = { L["Recharge : %s"]:format(Clock((def.cooldown or 0) * (eff.spellCd or 1))), 0.7, 0.7, 0.7 }
    local unlocked = not ns.Econ.SpellUnlocked or ns.Econ.SpellUnlocked(db, def.id)
    if not unlocked then
        lines[#lines + 1] = { UnlockText(db, def.unlock) or L["Verrouillé."], 1, 0.33, 0.33 }
    else
        local rem = ns.F.GetSpellCooldown and ns.F:GetSpellCooldown(def.id) or 0
        if rem and rem > 0 then
            lines[#lines + 1] = { L["Prêt dans %s"]:format(Clock(rem)), 1, 0.82, 0.35 }
        else
            lines[#lines + 1] = { L["Prêt ! Clic pour lancer."], 0.3, 0.85, 0.54 }
        end
    end
    Tooltip(s, lines)
end

function UI:BuildPlay(f)
    -- carte du clic -----------------------------------------------------
    local cc = Card(f)
    cc:SetPoint("TOPLEFT", self.spellCard, "BOTTOMLEFT", 0, -GAP)
    cc:SetSize(CLICK_W, PLAY_MOB)
    self.clickCard = cc

    local b = CreateFrame("Button", nil, cc)
    b:SetSize(42, 42)
    b:SetPoint("CENTER", 0, 17)                      -- bouton + 2 lignes centrés ; la barre de ressource reste en bas
    b:SetFrameLevel(cc:GetFrameLevel() + 3)

    -- halo d'accent qui pulse derrière le bouton
    local halo = CreateFrame("Frame", nil, cc)
    halo:SetPoint("CENTER", b, "CENTER")
    halo:SetSize(52, 52)
    halo:SetFrameLevel(cc:GetFrameLevel() + 1)
    local h1 = halo:CreateTexture(nil, "BACKGROUND")
    h1:SetAllPoints()
    local h2 = halo:CreateTexture(nil, "BORDER")
    h2:SetPoint("TOPLEFT", 5, -5); h2:SetPoint("BOTTOMRIGHT", -5, 5)
    Themed(function()
        h1:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.35)
        h2:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.18)
    end)
    halo.ag = Pulse(halo, 0.25, 0.8, 1.08, 1.2)
    self.halo = halo

    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    Border(b, C.gold)
    Themed(function()
        b.bg:SetColorTexture(C.btn[1], C.btn[2], C.btn[3], 1)
        b:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.9)
    end)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(CLICK_ICON)
    icon:SetTexCoord(TC1, TC2, TC1, TC2)
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    local shine = b:CreateTexture(nil, "OVERLAY")
    shine:SetPoint("TOPLEFT", 2, -2); shine:SetPoint("TOPRIGHT", -2, -2); shine:SetHeight(20)
    Gradient(shine, "VERTICAL", { 1, 1, 1, 0 }, { 1, 1, 1, 0.16 })
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 0.9, 0.5, 0.12)
    hl:SetAllPoints()
    b.bounce = Bounce(b, 0.88)

    -- état visuel de l'icône : enfoncée et/ou à court de ressource (grisée, désaturée)
    b.icon = icon
    function b:ApplyIcon()
        local k = self.pressed and 0.8 or 1
        if self.empty or self.bossLock then
            icon:SetDesaturated(true)
            icon:SetVertexColor(0.55 * k, 0.55 * k, 0.55 * k)
        else
            icon:SetDesaturated(false)
            icon:SetVertexColor(k, k, k)
        end
    end
    -- petit tremblement quand le clic est refusé
    local shake = b:CreateAnimationGroup()
    for i, dx in ipairs({ 4, -8, 7, -3 }) do
        local t = shake:CreateAnimation("Translation")
        t:SetOffset(dx, 0)
        t:SetDuration(0.04)
        t:SetOrder(i)
    end
    b.shake = shake

    b:SetScript("OnMouseDown", function(s) s.pressed = true; s:ApplyIcon() end)
    b:SetScript("OnMouseUp", function(s) s.pressed = false; s:ApplyIcon() end)
    b:SetScript("OnHide", function(s) s.pressed = false; s:ApplyIcon() end)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", function(s)
        local value, reason = ns.F:Click()
        if value == nil and reason == "boss" then
            UI:ClickBossLocked()
        elseif value == nil and reason == "noresource" then
            UI:ClickRefused()
        else
            s.bounce:Stop()
            s.bounce:Play()
            -- un critique a déjà affiché son gros pop (callback CLICK_CRIT, dans la même image)
            if value and value > 0 and UI.lastCritAt ~= GetTime() then
                UI:FloatText("+" .. Num(value))
                UI:AvatarAttack(false)               -- l'avatar lance son sort / frappe
            end
        end
        UI:RefreshResource()
        UI:RequestRefresh()
    end)
    b:SetScript("OnEnter", function(s)
        local db = DB()
        local lines = { (s.spell and s.spell.name) or L["Attaque"] }
        if db then
            local eff = Eff()
            local _, cm = Mults()
            local cv = ns.Econ.ClickValue(db, cm, eff)
            local bm = ((ns.Data.CLICK and ns.Data.CLICK.bossMult) or 1) * ((eff and eff.bossMult) or 1)
            lines[#lines + 1] = { L["+%s po par clic  ·  %s dégâts"]:format(Num(cv), Num(cv * bm)), 1, 1, 1 }
        end
        local r = ns.F.GetResource and ns.F:GetResource()
        if r then
            lines[#lines + 1] = { L["Coûte %s %s par clic."]:format(Num(r.cost or 0), ((r.name or L["ressource"]):gsub("^\195\137", "\195\169"):lower())), 0.8, 0.8, 0.8 }
        end
        lines[#lines + 1] = { L["Pendant un boss : vise les points faibles."], 0.56, 0.58, 0.66 }
        Tooltip(s, lines)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.clickBtn = b

    self.clickText = Text(cc, 10, "gold")
    self.clickText:SetPoint("TOP", b, "BOTTOM", 0, -3)
    self.clickText:SetJustifyH("CENTER")
    self.clickDmg = Text(cc, 9, "muted")
    self.clickDmg:SetPoint("TOP", self.clickText, "BOTTOM", 0, 0)
    self.clickDmg:SetJustifyH("CENTER")

    -- mascottes actives (V5, 1 ou 2 en V7) : petites icônes qui gigotent dans les coins hauts de la carte du clic
    self.petIcons = {}
    for i = 1, 2 do
        local pet = CreateFrame("Frame", nil, cc)
        pet:SetSize(18, 18)
        if i == 1 then pet:SetPoint("TOPLEFT", 3, -3) else pet:SetPoint("TOPRIGHT", -3, -3) end
        pet:SetFrameLevel(cc:GetFrameLevel() + 4)
        pet.tex = pet:CreateTexture(nil, "ARTWORK")
        pet.tex:SetAllPoints()
        pet.tex:SetTexCoord(TC1, TC2, TC1, TC2)
        local wig = pet:CreateAnimationGroup()
        wig:SetLooping("BOUNCE")
        local hop = wig:CreateAnimation("Translation")
        hop:SetOffset(0, 3)
        hop:SetDuration(i == 1 and 0.45 or 0.55)     -- rythmes décalés : les deux ne sautent pas ensemble
        hop:SetSmoothing("IN_OUT")
        pet.wig = wig
        pet:EnableMouse(true)
        pet:SetScript("OnEnter", function(s)
            if s.def then Tooltip(s, { s.def.name or L["Mascotte"], { L["Mascotte active"], 0.7, 0.7, 0.7 } }) end
        end)
        pet:SetScript("OnLeave", function() GameTooltip:Hide() end)
        pet:Hide()
        self.petIcons[i] = pet
    end
    self.petIcon = self.petIcons[1]

    -- barre de ressource (mana / rage / énergie… selon la classe), fine, en bas de la carte du clic
    local res = Bar(cc, nil, 9, { 0.20, 0.45, 1.00 })
    res:SetPoint("BOTTOMLEFT", 5, 4)
    res:SetPoint("BOTTOMRIGHT", -5, 4)
    res.text:SetFont(FONT, 8, "OUTLINE")
    res:EnableMouse(true)
    res:SetScript("OnEnter", function(s)
        local r = ns.F.GetResource and ns.F:GetResource()
        if not r then return end
        local per = (r.cost and r.cost > 0) and math.floor((r.cur or 0) / r.cost) or 0
        Tooltip(s, {
            r.name or L["Ressource"],
            { string.format("%s / %s", Num(r.cur or 0), Num(r.max or 0)), 1, 1, 1 },
            { L["Régénération : %s par seconde"]:format(Num(r.regen or 0)), 0.7, 0.7, 0.7 },
            { L["Coût d'un clic : %s (encore %d clics)"]:format(Num(r.cost or 0), per), 0.7, 0.7, 0.7 },
            { L["Point faible, Lame-tempête et rares : gratuits."], 0.56, 0.58, 0.66 },
        })
    end)
    res:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- éclat quand la barre redevient pleine
    local full = CreateFrame("Frame", nil, res)
    full:SetAllPoints()
    full:SetFrameLevel(res:GetFrameLevel() + 3)
    local ftex = full:CreateTexture(nil, "OVERLAY")
    ftex:SetAllPoints()
    ftex:SetColorTexture(1, 1, 1, 0.55)
    full:SetAlpha(0)
    full:Hide()
    local fag = full:CreateAnimationGroup()
    local fa = fag:CreateAnimation("Alpha")
    fa:SetFromAlpha(1)
    fa:SetToAlpha(0)
    fa:SetDuration(0.6)
    fag:SetScript("OnFinished", function() full:Hide() end)
    res.full = full
    res.fullAg = fag
    -- épuisement (V4.2) : voile rouge sombre qui clignote + compte à rebours « Épuisé 2,4 s »
    local ex = CreateFrame("Frame", nil, res)
    ex:SetAllPoints()
    ex:SetFrameLevel(res:GetFrameLevel() + 2)
    local extex = ex:CreateTexture(nil, "OVERLAY")
    extex:SetPoint("TOPLEFT", 1, -1)
    extex:SetPoint("BOTTOMRIGHT", -1, 1)
    extex:SetColorTexture(0.55, 0.05, 0.05, 0.55)
    ex.ag = Pulse(ex, 0.35, 1, nil, 0.35)
    ex:Hide()
    ex:SetScript("OnUpdate", function(s)
        local untilT = s.untilT
        if untilT then
            local left = untilT - GetTime()
            if left <= 0 then UI:EndExhaust() return end
            res.text:SetText(L["Épuisé %s"]:format(Secs1(left)))
        else
            res.text:SetText(L["Épuisé"])
        end
    end)
    res.exhaust = ex
    res:Hide()                                       -- affichée dès que F:GetResource() existe
    self.resBar = res

    -- carte Ennemi (V3) : zone + progression, cible (mob ou boss), chrono, incantation, défi
    local p = Card(f)
    p:SetPoint("TOPLEFT", cc, "TOPRIGHT", GAP, 0)
    p:SetPoint("TOPRIGHT", self.spellCard, "BOTTOMRIGHT", 0, -GAP)
    p:SetHeight(PLAY_MOB)
    self.bossCard = p

    -- en-tête : « Zone 4 · Marais des Chagrins »  ………  « 37 / 100 », barre fine
    self.zoneText = Text(p, 10, "text")
    self.zoneText:SetPoint("TOPLEFT", 8, -6)
    self.zoneText:SetPoint("RIGHT", p, "RIGHT", -58, 0)
    self.zoneCount = Text(p, 10, "muted")
    self.zoneCount:SetPoint("TOPRIGHT", -8, -6)
    self.zoneCount:SetJustifyH("RIGHT")
    local zbar = Bar(p, nil, 4, "accent")
    zbar:SetPoint("TOPLEFT", 8, -19)
    zbar:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    zbar.text:Hide()
    self.zoneBar = zbar

    -- cible : icône (avec halo rouge en boss), nom, sous-titre, PV
    local bossGlow = CreateFrame("Frame", nil, p)
    bossGlow:SetSize(44, 44)
    bossGlow:SetPoint("TOPLEFT", 4, -24)
    Tex(bossGlow, "BACKGROUND", C.red, 0.45):SetAllPoints()
    bossGlow.ag = Pulse(bossGlow, 0.25, 0.85, 1.06, 0.6)
    bossGlow:Hide()
    self.bossGlow = bossGlow

    local bi = Icon(p, 36)
    bi:SetPoint("CENTER", bossGlow, "CENTER")
    bi:SetFrameLevel(bossGlow:GetFrameLevel() + 2)
    self.enemyIcon = bi
    self.bossIcon = bi                     -- alias V2 (point faible, critiques)

    -- effet de kill : l'ancien ennemi glisse à gauche et s'efface, le nouveau apparaît
    local ghost = CreateFrame("Frame", nil, p)
    ghost:SetSize(36, 36)
    ghost:SetPoint("CENTER", bi, "CENTER")
    ghost:SetFrameLevel(bi:GetFrameLevel() + 3)
    ghost.tex = ghost:CreateTexture(nil, "ARTWORK")
    ghost.tex:SetPoint("TOPLEFT", 2, -2)
    ghost.tex:SetPoint("BOTTOMRIGHT", -2, 2)
    ghost.tex:SetTexCoord(TC1, TC2, TC1, TC2)
    local gag = ghost:CreateAnimationGroup()
    local gmove = gag:CreateAnimation("Translation")
    gmove:SetOffset(-24, 0)
    gmove:SetDuration(0.25)
    gmove:SetSmoothing("IN")
    local gfade = gag:CreateAnimation("Alpha")
    gfade:SetFromAlpha(1)
    gfade:SetToAlpha(0)
    gfade:SetDuration(0.25)
    gag:SetScript("OnFinished", function() ghost:Hide() end)
    ghost.ag = gag
    ghost:Hide()
    self.ghost = ghost
    local pop = bi:CreateAnimationGroup()
    local pa = pop:CreateAnimation("Alpha")
    pa:SetFromAlpha(0)
    pa:SetToAlpha(1)
    pa:SetDuration(0.22)
    local ps = pop:CreateAnimation("Scale")
    if ps.SetScaleFrom then
        ps:SetScaleFrom(0.6, 0.6)
        ps:SetScaleTo(1, 1)
    else
        ps:SetScale(1, 1)
    end
    ps:SetOrigin("CENTER", 0, 0)
    ps:SetDuration(0.22)
    ps:SetSmoothing("OUT")
    bi.pop = pop

    self.bossName = Text(p, 13)
    self.bossName:SetPoint("TOPLEFT", bi, "TOPRIGHT", 8, 1)
    self.bossName:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    self.bossTier = Text(p, 9, "muted")
    self.bossTier:SetPoint("TOPLEFT", self.bossName, "BOTTOMLEFT", 0, -1)
    self.bossTier:SetPoint("RIGHT", p, "RIGHT", -8, 0)

    -- barre de PV : dégradé, liseré clair en haut, texte centré
    local hp = Bar(p, nil, 14, { 1.0, 0.36, 0.30 })
    hp:SetPoint("BOTTOMLEFT", bi, "BOTTOMRIGHT", 8, 0)
    hp:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    hp.text:SetFont(FONT, 10, "OUTLINE")
    self.hpBar = hp

    -- chrono du boss (30 s) : barre fine qui se vide, rouge sous 10 s
    local timer = Bar(p, nil, 12, "gold")
    timer:SetPoint("TOPLEFT", 8, -68)
    timer:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    timer.text:SetFont(FONT, 9, "OUTLINE")
    timer:Hide()
    timer:SetScript("OnUpdate", function(s)
        local ends = s.ends
        if not ends then return end
        local left = math.max(0, ends - GetTime())
        local total = s.total or 30
        local frac = total > 0 and left / total or 0
        s:SetProgress(frac)
        if s.marks then
            -- chrono mythique global : or (+3 possible), orange (+2), rouge (+1 puis hors délai)
            local m1, m2 = s.marks[1], s.marks[2]
            local key, tier
            if m1 and frac >= m1.pos then key, tier = "gold", m1.label
            elseif m2 and frac >= m2.pos then key, tier = ORANGE, m2.label
            else key, tier = "red", (left > 0) and "+1" or nil end
            if s.colorKey ~= key then s:SetColorKey(key) end
            if left > 0 then
                s.text:SetText(Clock(left) .. (tier and ("  " .. tier) or ""))
            else
                s.text:SetText(L["Hors délai"])
            end
        else
            local key = left < 10 and "red" or "gold"
            if s.colorKey ~= key then s:SetColorKey(key) end
            s.text:SetText(L["Chrono : %s"]:format(Secs1(left)))
        end
    end)
    -- repères des seuils mythiques (+3 / +2) sur la barre, créés une fois
    timer.markTex, timer.markText = {}, {}
    for i = 1, 2 do
        local mt = timer:CreateTexture(nil, "OVERLAY", nil, 2)
        mt:SetColorTexture(1, 1, 1, 0.85)
        mt:SetWidth(1)
        mt:Hide()
        local ml = timer:CreateFontString(nil, "OVERLAY")
        ml:SetFont(FONT, 7, "OUTLINE")
        ml:SetTextColor(1, 1, 1)
        ml:Hide()
        timer.markTex[i], timer.markText[i] = mt, ml
    end
    self.timerBar = timer

    -- affixes mythiques : petites icônes en haut à droite de la carte (info-bulle), créées une fois
    self.affixIcons = {}
    for i = 1, 4 do
        local a = CreateFrame("Frame", nil, p)
        a:SetSize(12, 12)
        a:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6 - (i - 1) * 14, -5)
        a:SetFrameLevel(p:GetFrameLevel() + 6)
        a.tex = a:CreateTexture(nil, "ARTWORK")
        a.tex:SetAllPoints()
        a.tex:SetTexCoord(TC1, TC2, TC1, TC2)
        a:EnableMouse(true)
        a:SetScript("OnEnter", function(s)
            if s.def then Tooltip(s, { s.def.name or L["Affixe"], s.def.desc or "" }) end
        end)
        a:SetScript("OnLeave", function() GameTooltip:Hide() end)
        a:Hide()
        self.affixIcons[i] = a
    end

    -- défi du boss après un échec (ou si autoBoss est désactivé)
    local chGlow = CreateFrame("Frame", nil, p)
    chGlow:SetFrameLevel(p:GetFrameLevel() + 1)
    local cgt = chGlow:CreateTexture(nil, "BACKGROUND")
    cgt:SetAllPoints()
    Themed(function() cgt:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.45) end)
    chGlow.ag = Pulse(chGlow, 0.2, 0.8, nil, 0.8)
    chGlow:Hide()
    local ch = Button(p, 10, 15, L["Défier le boss"], "accent")
    ch:GetFontString():SetFont(BFONT, 11, "")
    ch:SetPoint("TOPLEFT", 8, -66)
    ch:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    ch:SetFrameLevel(p:GetFrameLevel() + 3)
    chGlow:SetPoint("TOPLEFT", ch, "TOPLEFT", -2, 2)
    chGlow:SetPoint("BOTTOMRIGHT", ch, "BOTTOMRIGHT", 2, -2)
    ch:SetScript("OnClick", function()
        if ns.F.ChallengeBoss and ns.F:ChallengeBoss() then
            UI:RequestRefresh()
        end
    end)
    ch:HookScript("OnEnter", function(s)
        Tooltip(s, { L["Défier le boss"], { L["Tu as 30 secondes pour le vaincre. En cas d'échec, continue de farmer et réessaie."], 1, 1, 1 } })
    end)
    ch:HookScript("OnLeave", function() GameTooltip:Hide() end)
    ch:Hide()

    -- 0.9 : sous « Défier », pourquoi la garnison ne le bat pas (détail au survol) ; la carte prend sa hauteur de boss
    local why = CreateFrame("Frame", nil, p)
    why:SetPoint("TOPLEFT", 8, -83)
    why:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    why:SetHeight(13)
    why:SetFrameLevel(p:GetFrameLevel() + 3)
    why:EnableMouse(true)
    why.text = Text(why, 9, ORANGE)
    why.text:SetPoint("LEFT")
    why.text:SetPoint("RIGHT")
    why.text:SetJustifyH("CENTER")
    why:SetScript("OnEnter", function(s) if s.info then Tooltip(s, UI:BlockLines(s.info)) end end)
    why:SetScript("OnLeave", function() GameTooltip:Hide() end)
    why:Hide()
    self.whyRow = why
    ch.glow = chGlow
    self.challengeBtn = ch

    -- incantation (boss uniquement) : icône + barre de cast + bouton Interrompre
    local castRow = CreateFrame("Frame", nil, p)
    castRow:SetPoint("TOPLEFT", 8, -83)
    castRow:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    castRow:SetHeight(14)
    castRow:Hide()
    local castIcon = Icon(castRow, 14)
    castIcon:SetPoint("LEFT")
    local castBar = Bar(castRow, nil, 14, ORANGE)
    castBar:SetPoint("LEFT", castIcon, "RIGHT", 3, 0)
    castBar:SetPoint("RIGHT", castRow, "RIGHT", -80, 0)
    castBar.text:SetFont(FONT, 9, "OUTLINE")
    local intr = Button(castRow, 76, 14, L["Interrompre"], "danger")
    intr:GetFontString():SetFont(BFONT, 10, "")
    intr:SetPoint("RIGHT")
    intr:SetScript("OnClick", function() ns.F:Interrupt() end)
    castRow:SetScript("OnUpdate", function(row)
        local cast = row.cast
        if not cast then return end
        local now = GetTime()
        local start, stop = cast.start or now, cast.endTime or now
        local total = stop - start
        castBar:SetProgress(total > 0 and (now - start) / total or 1)
        castBar.text:SetText((cast.name or L["Incantation"]) .. "  " .. Secs1(math.max(0, stop - now)))
    end)
    castRow.icon, castRow.bar = castIcon, castBar
    self.castRow = castRow

    -- ligne d'info juste sous l'icône et la barre de PV (masquée pendant un boss : chrono + cast prennent sa place)
    self.bossInfo = Text(p, 9, "muted")
    self.bossInfo:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -68)
    self.bossInfo:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    -- messages courts (boss vaincu, incantation…) : remplacent un instant la ligne de zone, en haut de la carte
    self.bossMsg = Text(p, 11, "gold")
    self.bossMsg:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -5)
    self.bossMsg:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    self.bossMsg:Hide()

    -- point faible des mobs (critique V2) : cible cyan posée AUTOUR du bouton de clic (jamais dessus),
    -- au-dessus de tout ; position choisie par UI:PlaceWeakSpot (anneau de 45 à 80 px, dans la zone de jeu)
    -- CORRECTIF « flashbang bleu » : l'ancien trait (Line) entre le bouton et la cible était affiché alors que
    -- la cible était encore cachée et réduite par le zoom d'apparition ; une Line dont une extrémité vise un
    -- cadre sans position valide donne une géométrie dégénérée qui peut couvrir tout l'écran (aplat cyan).
    -- Le trait est supprimé, et toute la cible vit dans un calque ÉCRÊTÉ aux deux cartes de jeu, avec des
    -- tailles fixes (aucune texture ancrée sur un grand parent) et une intensité douce (alpha ≤ 0,6).
    local WEAK_SIZE = 30
    local WEAK_COL = { 0.30, 0.92, 1.00 }
    local layer = CreateFrame("Frame", nil, f)
    layer:SetPoint("TOPLEFT", cc, "TOPLEFT")
    layer:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT")
    layer:SetFrameLevel(f:GetFrameLevel() + 70)
    if layer.SetClipsChildren then pcall(layer.SetClipsChildren, layer, true) end
    layer:SetScript("OnUpdate", function() UI:UpdateWeakDrift() end)   -- dérive (ne fait rien si la cible est cachée)
    self.weakLayer = layer
    local weak = CreateFrame("Button", nil, layer)
    weak:SetSize(WEAK_SIZE, WEAK_SIZE)
    weak:SetFrameLevel(layer:GetFrameLevel() + 2)
    -- lueur extérieure : taille fixe (42 px), centrée sur la cible ; ne pulse qu'en opacité (pas d'échelle)
    local glow = CreateFrame("Frame", nil, weak)
    glow:SetSize(WEAK_SIZE + 12, WEAK_SIZE + 12)
    glow:SetPoint("CENTER")
    glow:SetFrameLevel(weak:GetFrameLevel() - 1)
    local gtex = glow:CreateTexture(nil, "BACKGROUND")
    gtex:SetSize(WEAK_SIZE + 12, WEAK_SIZE + 12)
    gtex:SetPoint("CENTER")
    gtex:SetColorTexture(WEAK_COL[1], WEAK_COL[2], WEAK_COL[3], 0.22)
    Border(glow, { WEAK_COL[1], WEAK_COL[2], WEAK_COL[3], 0.6 })
    glow.ag = Pulse(glow, 0.45, 1, nil, 0.35)
    local wfill = weak:CreateTexture(nil, "BACKGROUND")
    wfill:SetSize(WEAK_SIZE - 6, WEAK_SIZE - 6)
    wfill:SetPoint("CENTER")
    wfill:SetColorTexture(WEAK_COL[1], WEAK_COL[2], WEAK_COL[3], 0.30)
    Border(weak, { 0.85, 1, 1, 0.6 })
    local inner = CreateFrame("Frame", nil, weak)
    inner:SetSize(WEAK_SIZE - 12, WEAK_SIZE - 12)
    inner:SetPoint("CENTER")
    Border(inner, { WEAK_COL[1], WEAK_COL[2], WEAK_COL[3], 0.6 })
    local dot = weak:CreateTexture(nil, "OVERLAY")
    dot:SetSize(6, 6)
    dot:SetPoint("CENTER")
    dot:SetColorTexture(1, 1, 1, 0.6)
    -- apparition douce : fondu + léger zoom (0,7 → 1)
    local pop = weak:CreateAnimationGroup()
    local pa = pop:CreateAnimation("Alpha")
    pa:SetFromAlpha(0)
    pa:SetToAlpha(1)
    pa:SetDuration(0.16)
    ScaleAnim(pop, 0.7, 1, 0.16):SetSmoothing("OUT")
    weak.pop = pop
    weak.glow = glow
    function weak:HideSpot()
        self.glow.ag:Stop()
        self.pop:Stop()
        self:Hide()
    end
    weak:RegisterForClicks("LeftButtonDown")      -- réactif : compte dès l'appui
    weak:SetScript("OnClick", function(s)
        s.consumed = s.spot                         -- évite de la réafficher avant que Core ne l'efface
        -- un éventuel CLICK_CRIT émis pendant l'appel est seulement noté : un seul nombre, une seule animation
        UI.spotHit, UI.spotCrit = "weak", nil
        local ok, value = pcall(ns.F.HitWeakSpot, ns.F)
        if not ok then value = nil end
        local crit = UI.spotCrit
        UI.spotHit, UI.spotCrit = nil, nil
        if value and value > 0 then
            local m = (type(crit) == "number" and crit > 2) and (" ×" .. Mult(crit)) or ""
            UI:FloatText(L["CRITIQUE%s ! +%s"]:format(m, Num(value)), ORANGE, 18, UI.frame, "TOPLEFT", s.relX or 0, (s.relY or 0) + 10)
            UI:AvatarAttack(true)
        end
        s:HideSpot()
        UI:RequestRefresh()
    end)
    weak:SetScript("OnEnter", function(s) Tooltip(s, { L["Point faible !"], L["Clique vite pour un coup critique."] }) end)
    weak:SetScript("OnLeave", function() GameTooltip:Hide() end)
    weak:Hide()
    self.weak = weak

    -- flash à la mort du boss
    local flash = CreateFrame("Frame", nil, p)
    flash:SetAllPoints()
    flash:SetFrameLevel(p:GetFrameLevel() + 20)
    local ft = flash:CreateTexture(nil, "OVERLAY")
    ft:SetAllPoints()
    Themed(function()
        Gradient(ft, "VERTICAL", { C.gold[1], C.gold[2], C.gold[3], 0.05 }, { C.gold[1], C.gold[2], C.gold[3], 0.45 })
    end)
    flash:SetAlpha(0)
    flash:Hide()
    local fag = flash:CreateAnimationGroup()
    local fa = fag:CreateAnimation("Alpha")
    fa:SetFromAlpha(1)
    fa:SetToAlpha(0)
    fa:SetDuration(0.8)
    fag:SetScript("OnFinished", function() flash:Hide() end)
    flash.ag = fag
    self.flash = flash

    -- zone de jeu (les deux cartes) : les textes flottants y restent, écrêtés à ses bords
    local zone = CreateFrame("Frame", nil, f)
    zone:SetPoint("TOPLEFT", cc, "TOPLEFT")
    zone:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT")
    zone:SetFrameLevel(p:GetFrameLevel() + 25)
    if zone.SetClipsChildren then pcall(zone.SetClipsChildren, zone, true) end
    self.playZone = zone
    for i = 1, FLOAT_POOL do floats[i] = NewFloat(zone) end
end

-- Mob rare : bouton qui traverse la zone de jeu de gauche à droite en `duration` s, avec rebond et halo
function UI:BuildRare(f)
    local r = CreateFrame("Button", nil, f)
    r:SetSize(36, 36)
    r:SetFrameLevel(f:GetFrameLevel() + 50)
    local halo = CreateFrame("Frame", nil, r)
    halo:SetPoint("CENTER")
    halo:SetSize(48, 48)
    halo:SetFrameLevel(math.max(0, r:GetFrameLevel() - 1))
    Tex(halo, "BACKGROUND", C.gold, 0.35):SetAllPoints()
    local h2 = Tex(halo, "BORDER", { 1, 1, 1 }, 0.15)
    h2:SetPoint("TOPLEFT", 7, -7); h2:SetPoint("BOTTOMRIGHT", -7, 7)
    halo.ag = Pulse(halo, 0.3, 0.9, 1.15, 0.45)
    r.halo = halo
    r.icon = Icon(r, 36)
    r.icon:SetAllPoints()
    r.icon:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
    r.name = Text(r, 10, "gold", "OUTLINE")
    r.name:SetPoint("TOP", r, "BOTTOM", 0, -3)
    r.name:SetJustifyH("CENTER")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 1, 1, 0.15)
    hl:SetAllPoints()
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnClick", function(s)
        local inst = s.inst
        if not inst then return end
        s.consumedId = inst.id                       -- évite de le relancer avant que Core ne l'efface
        local ok, text = ns.F:CatchRare(inst.id)
        if not ok and text then UI:Toast(text, s.iconPath, C.red, 2.5) end
        UI:HideRare()
    end)
    r:SetScript("OnEnter", function(s)
        if s.inst then Tooltip(s, { s.label or L["Rare"], L["Attrape-le avant qu'il ne s'enfuie !"] }) end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- trajet : bande au milieu de la zone de jeu
    -- (calculée à chaque image : suit la largeur de la fenêtre et la hauteur de la zone de jeu)
    r:SetScript("OnUpdate", function(s)
        local inst = s.inst
        if not inst then s:Hide() return end
        local now = GetTime()
        local spawned = inst.spawned or now
        local span = (inst.expires or now) - spawned
        local prog = span > 0 and (now - spawned) / span or 1
        if prog >= 1 then UI:HideRare() return end
        local x0, x1 = M + 20, (f:GetWidth() or W) - M - 20
        local yBase = -(M + HEADER_H + GAP + PILL_H + GAP + SPELL_H + GAP + (UI.playH or PLAY_MOB) / 2)
        local x = x0 + (x1 - x0) * prog
        local y = yBase + math.abs(math.sin(prog * math.pi * 7)) * 8
        s.lastX, s.lastY = x, y
        s:ClearAllPoints()
        s:SetPoint("CENTER", f, "TOPLEFT", x, y)
    end)
    r:Hide()
    self.rare = r
end

function UI:StartRare(inst)
    local r = self.rare
    if not r or not inst or inst.id == r.consumedId then return end
    r.inst = inst
    local name, icon = Label("rare", inst.def)
    r.label, r.iconPath = name, icon
    r.icon.tex:SetTexture(icon)
    r.name:SetText(name)
    r:Show()
    r.halo.ag:Play()
end

function UI:HideRare()
    local r = self.rare
    if not r then return end
    r.inst = nil
    r.halo.ag:Stop()
    r:Hide()
end

-- V7 §1 : aperçu du prochain cycle (« Le prochain cycle sera en NG+3 : PV des ennemis ×8 000 »)
local function NextNGLine()
    local p = ns.F and ns.F.GetPrestigeInfo and ns.F:GetPrestigeInfo()
    if type(p) ~= "table" or not p.nextNG then return "" end
    return L["Le prochain cycle sera en NG+%d : PV des ennemis ×%s."]:format(p.nextNG, Num(p.nextHpMult or 1))
end

-- textes en français ici (chargement du fichier) ; traduits juste avant StaticPopup_Show (BuildFooter)
StaticPopupDialogs["FLYANDFORGE_PRESTIGE"] = {
    text = "Implorer la Faveur des Titans ?\n\nTu gagneras %s Éclat(s) des Titans.\n%s\nTon or, tes bâtiments, tes améliorations et ta progression de zone repartiront de zéro.",
    button1 = "Implorer",
    button2 = "Annuler",
    OnAccept = function() ns.F:Prestige() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

function UI:BuildFooter(f)
    local foot = Card(f)
    foot:SetPoint("BOTTOMLEFT", M, M)
    foot:SetPoint("BOTTOMRIGHT", -M, M)
    foot:SetHeight(FOOT_H)

    -- lueur derrière le bouton quand des éclats sont disponibles
    local glow = CreateFrame("Frame", nil, foot)
    glow:SetFrameLevel(foot:GetFrameLevel() + 1)
    local gt = glow:CreateTexture(nil, "BACKGROUND")
    gt:SetAllPoints()
    Themed(function() gt:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 0.45) end)
    glow:Hide()
    glow.ag = Pulse(glow, 0.2, 0.75, nil, 1.0)
    self.prestigeGlow = glow

    local b = Button(foot, 178, FOOT_H - 10, L["Faveur des Titans"])
    b:SetPoint("LEFT", 5, 0)
    b:SetFrameLevel(foot:GetFrameLevel() + 3)
    glow:SetPoint("TOPLEFT", b, "TOPLEFT", -2, 2)
    glow:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 2, -2)
    b:SetScript("OnClick", function()
        local db = DB()
        if not db then return end
        if db.mythic and db.mythic.run then
            ns.F:Print(L["Termine d'abord ta clé mythique."])
            return
        end
        local gain = ns.Econ.PrestigeShards(db)
        if gain <= 0 then
            local P = ns.Data.PRESTIGE or {}
            local minGold = P.minGold or 0
            if P.logMult then   -- V5 : seuil du 1er éclat avec la formule log
                minGold = (P.logMinGold or minGold) * 10 ^ ((1 / P.logMult) ^ (1 / (P.logExp or 1)))
            end
            ns.F:Print(L["Les Titans t'ignorent encore : gagne au moins %s po depuis ta dernière Faveur."]:format(Num(minGold)))
            return
        end
        local dlg = StaticPopupDialogs["FLYANDFORGE_PRESTIGE"]
        dlg.text = L["Implorer la Faveur des Titans ?\n\nTu gagneras %s Éclat(s) des Titans.\n%s\nTon or, tes bâtiments, tes améliorations et ta progression de zone repartiront de zéro."]
        dlg.button1, dlg.button2 = L["Implorer"], L["Annuler"]
        StaticPopup_Show("FLYANDFORGE_PRESTIGE", Num(gain), NextNGLine())
    end)
    b:HookScript("OnEnter", function(s)
        local db = DB()
        if not db then return end
        local P = ns.Data.PRESTIGE or {}
        local lines = {
            L["Faveur des Titans"],
            L["Recommence à zéro en échange d'Éclats des Titans permanents (bonus de production et talents)."],
            { L["Chaque éclat : +%d %% de production."]:format(math.floor((P.shardBonus or 0) * 100 + 0.5)), 0.7, 0.7, 0.7 },
            { L["Éclats gagnables : %s"]:format(Num(ns.Econ.PrestigeShards(db))), 1, 1, 1 },
            { L["Or depuis la dernière Faveur : %s po"]:format(Num(db.totalGold)), 1, 1, 1 },
        }
        local ngLine = NextNGLine()
        if ngLine ~= "" then lines[#lines + 1] = { ngLine, 1, 0.5, 0.25 } end
        if UI.buildingsMaxed then
            lines[#lines + 1] = { L["Ta garnison est au maximum : la Faveur des Titans t'attend."], C.accent[1], C.accent[2], C.accent[3] }
        end
        Tooltip(s, lines)
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    self.prestigeBtn = b

    self.shardText = Text(foot, 11, "text")
    self.shardText:SetPoint("TOPRIGHT", -20, -4)   -- laisse la place à la poignée de redimensionnement
    self.shardText:SetJustifyH("RIGHT")
    self.prestigeText = Text(foot, 9, "muted")
    self.prestigeText:SetPoint("TOPRIGHT", self.shardText, "BOTTOMRIGHT", 0, -2)
    self.prestigeText:SetJustifyH("RIGHT")
end

-- bouton prestige : accent plein et lueur quand des éclats sont disponibles, discret sinon
function UI:SetPrestigeState(gain)
    local b = self.prestigeBtn
    local available = gain > 0
    if available == self.prestigeAvailable and gain == self.prestigeGain and not self.prestigeDirty then return end
    self.prestigeAvailable, self.prestigeGain, self.prestigeDirty = available, gain, false
    local fs = b:GetFontString()
    if available or self.buildingsMaxed then
        -- éclats disponibles, ou garnison au plafond (V7 §4 bis) : bouton mis en avant, lueur
        b:SetStyle("accent")
        fs:SetFont(BFONT, IsWow() and 12 or 13, "")
        b:SetText(L["Faveur des Titans"] .. (available and ("  " .. hex(C.gold) .. "+" .. Num(gain) .. "|r") or ""))
        self.prestigeGlow:Show()
        self.prestigeGlow.ag:Play()
    else
        b:SetStyle("normal")
        b:SetBorderColor(C.accent[1], C.accent[2], C.accent[3], 0.35)
        fs:SetFont(BFONT, IsWow() and 11 or 12, "")
        fs:SetTextColor(unpack(C.muted))
        b:SetText(L["Faveur des Titans"])
        self.prestigeGlow.ag:Stop()
        self.prestigeGlow:Hide()
    end
end

---------------------------------------------------------------------------
-- Onglet « Garnison » (géré ici) : bâtiments dans un Kit.Scroll, 3 lignes visibles
---------------------------------------------------------------------------
local function RowHover(r, on)
    local c = on and C.rowHover or C.row
    r.bg:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
    r.accentBar:SetShown(on)
end

-- V7 §4 quater : deux colonnes « Garnison » (bâtiments, or passif) | « Personnage » (clic, ressource, sorts…),
-- chacune avec sa carte et son défilement ; sous-onglets en haut quand le contenu fait moins de ~420 px de large.
local GARRISON_SPLIT_W = 420
local SUBTAB_H = 18

-- ligne de liste (bâtiment ou amélioration Personnage) : icône, nom, sous-titre, barre de palier, coût, compteur
local function NewListRow(content, i)
    local r = CreateFrame("Button", nil, content)
    r:SetHeight(ROW_H - 3)
    r:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", content, "TOPRIGHT", 0, -(i - 1) * ROW_H)
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    Border(r, C.edge)
    r.accentBar = r:CreateTexture(nil, "ARTWORK")
    r.accentBar:SetPoint("TOPLEFT"); r.accentBar:SetPoint("BOTTOMLEFT"); r.accentBar:SetWidth(3)
    r.accentBar:Hide()
    Themed(function()
        RowHover(r, r:IsShown() and r:IsMouseOver())
        r:SetBorderColor(C.edge[1], C.edge[2], C.edge[3], C.edge[4] or 1)
        r.accentBar:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    end)
    r.icon = Icon(r, 24)
    r.icon:SetPoint("LEFT", 5, 0)
    r.count = Text(r, 15)
    r.count:SetPoint("RIGHT", -8, 0)
    r.count:SetWidth(34)
    r.count:SetJustifyH("RIGHT")
    r.cost = Text(r, 11, "gold")
    r.cost:SetJustifyH("RIGHT")
    r.tierBar = Bar(r, 92, 10, "accent")
    r.tierBar.text:SetFont(FONT, 8, "OUTLINE")
    r.name = Text(r, 12)
    r.sub = Text(r, 9, "muted")
    r:SetScript("OnLeave", function(s) RowHover(s, false); GameTooltip:Hide() end)
    r:SetScript("OnHide", function(s) RowHover(s, false) end)
    return r
end

-- disposition d'une ligne : large (barre de palier à droite) ou compacte (colonne étroite : pas de barre)
local function ApplyRowLayout(r, compact)
    if r.compact == compact then return end
    r.compact = compact
    r.cost:ClearAllPoints()
    r.tierBar:ClearAllPoints()
    r.name:ClearAllPoints()
    r.sub:ClearAllPoints()
    if compact then
        r.tierBar:Hide()
        r.cost:SetPoint("RIGHT", r.count, "LEFT", -4, 0)
        r.cost:SetWidth(70)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, 1)
        r.name:SetPoint("RIGHT", r.cost, "LEFT", -4, 0)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, -1)
        r.sub:SetPoint("RIGHT", r.cost, "LEFT", -4, 0)
    else
        r.tierBar:Show()
        r.cost:SetPoint("BOTTOMRIGHT", r.count, "LEFT", -6, 1)
        r.cost:SetWidth(92)
        r.tierBar:SetPoint("TOPRIGHT", r.count, "LEFT", -6, -2)
        r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 7, 1)
        r.name:SetPoint("RIGHT", r.tierBar, "LEFT", -6, 0)
        r.sub:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 7, -1)
        r.sub:SetPoint("RIGHT", r.tierBar, "LEFT", -6, 0)
    end
end

-- colonne : titre de section + carte + défilement
local function NewColumn(container, title)
    local col = CreateFrame("Frame", nil, container)
    col.title = Section(col, title)
    col.title:SetPoint("TOPLEFT", 4, -1)
    col.card = Card(col)
    col.card:SetPoint("TOPLEFT", 0, -13)
    col.card:SetPoint("BOTTOMRIGHT", 0, 0)
    col.scroll, col.content = Scroll(col.card)
    col.scroll:ClearAllPoints()
    col.scroll:SetPoint("TOPLEFT", 3, -3)
    col.scroll:SetPoint("BOTTOMRIGHT", -3, 3)
    col.rows = {}
    return col
end

function UI:BuildGarrison(container)
    self.garrisonContainer = container
    self.garrisonSub = self.garrisonSub or "garrison"

    -- sous-onglets (mode étroit)
    local sub = CreateFrame("Frame", nil, container)
    sub:SetPoint("TOPLEFT")
    sub:SetPoint("TOPRIGHT")
    sub:SetHeight(SUBTAB_H)
    sub.buttons = {}
    for i, st in ipairs({ { "garrison", "Garnison" }, { "personal", "Personnage" } }) do
        local b = Button(sub, 96, SUBTAB_H, L[st[2]])
        b:GetFontString():SetFont(BFONT, 10, "")
        b:SetPoint("LEFT", sub, "LEFT", (i - 1) * 100, 0)
        b:SetScript("OnClick", function()
            UI.garrisonSub = st[1]
            UI.garrisonLayoutW = nil
            UI:LayoutGarrison()
            UI:RefreshGarrison()
        end)
        b.id = st[1]
        sub.buttons[i] = b
    end
    sub:Hide()
    self.garrisonSubBar = sub

    -- colonne gauche : bâtiments
    local left = NewColumn(container, L["Garnison  ·  or passif"])
    self.garrisonLeft = left
    local nb = #ns.Data.BUILDINGS
    left.content:SetHeight(math.max(1, nb * ROW_H))
    self.garrisonScroll, self.garrisonContent = left.scroll, left.content
    self.rows = left.rows
    for i = 1, nb do
        local r = NewListRow(left.content, i)
        r:RegisterForClicks("LeftButtonUp")
        r:SetScript("OnClick", function(s)
            if not s.id or s.atCap then return end   -- au plafond : pas d'achat
            local n = IsShiftKeyDown() and 10 or 1
            if ns.F:Buy(s.id, n) then
                UI:Refresh()
                if GameTooltip:IsOwned(s) then UI:RowTooltip(s) end
            end
        end)
        r:SetScript("OnEnter", function(s) RowHover(s, true); UI:RowTooltip(s) end)
        left.rows[i] = r
    end

    -- colonne droite : améliorations Personnage (Data.PERSONAL, achat via F:BuyPersonal)
    local right = NewColumn(container, L["Personnage  ·  clic, ressource, sorts"])
    self.garrisonRight = right
    local pers = (ns.Data and ns.Data.PERSONAL) or {}
    right.content:SetHeight(math.max(1, #pers * ROW_H))
    right.empty = Text(right.card, 10, "muted")
    right.empty:SetPoint("CENTER")
    right.empty:SetJustifyH("CENTER")
    right.empty:SetText(L["Améliorations du personnage bientôt disponibles."])
    right.empty:SetShown(#pers == 0)
    self.persRows = right.rows
    for i = 1, #pers do
        local r = NewListRow(right.content, i)
        r.kind = "personal"
        r:RegisterForClicks("LeftButtonUp")
        r:SetScript("OnClick", function(s)
            if not s.pid or s.atMax or not (ns.F and ns.F.BuyPersonal) then return end
            local n = IsShiftKeyDown() and 10 or 1
            if ns.F:BuyPersonal(s.pid, n) then
                UI:Refresh()
                if GameTooltip:IsOwned(s) then UI:PersonalTooltip(s) end
            end
        end)
        r:SetScript("OnEnter", function(s) RowHover(s, true); UI:PersonalTooltip(s) end)
        right.rows[i] = r
    end

    self.garrisonLayoutW = nil
    self:LayoutGarrison()
end

-- met en page selon la largeur du conteneur : 2 colonnes côte à côte, ou sous-onglets (suit le resize)
function UI:LayoutGarrison()
    local c = self.garrisonContainer
    if not c or not self.garrisonLeft then return end
    local w, h = c:GetWidth() or TAB_W, c:GetHeight() or TAB_H
    local key = math.floor(w) .. "x" .. math.floor(h) .. ":" .. tostring(self.garrisonSub)
    if self.garrisonLayoutW == key then return end
    self.garrisonLayoutW = key
    local left, right, sub = self.garrisonLeft, self.garrisonRight, self.garrisonSubBar
    left:ClearAllPoints()
    right:ClearAllPoints()
    local colW
    if w >= GARRISON_SPLIT_W then
        sub:Hide()
        colW = math.floor((w - 6) / 2)
        left:SetPoint("TOPLEFT", c, "TOPLEFT", 0, 0)
        left:SetSize(colW, h)
        right:SetPoint("TOPRIGHT", c, "TOPRIGHT", 0, 0)
        right:SetSize(colW, h)
        left:Show()
        right:Show()
    else
        sub:Show()
        colW = w
        for _, b in ipairs(sub.buttons) do b:SetStyle(b.id == self.garrisonSub and "accent" or "normal") end
        local shown = (self.garrisonSub == "personal") and right or left
        local hidden = (shown == left) and right or left
        shown:SetPoint("TOPLEFT", c, "TOPLEFT", 0, -(SUBTAB_H + 3))
        shown:SetSize(w, h - SUBTAB_H - 3)
        shown:Show()
        hidden:Hide()
    end
    -- largeur du contenu défilant et disposition des lignes
    local inner = colW - 12
    local compact = inner < 300
    left.content:SetWidth(inner)
    right.content:SetWidth(inner)
    for _, r in ipairs(left.rows) do ApplyRowLayout(r, compact) end
    for _, r in ipairs(right.rows) do ApplyRowLayout(r, compact) end
    self.garrisonCompact = compact
end

-- production d'une ligne : par unité et totale (affichage)
local function RowGPS(db, def, owned, eff, gm, perm)
    local Econ = ns.Econ
    if owned > 0 and Econ.BuildingGPS then
        local total = Econ.BuildingGPS(db, def.id, eff) * perm * gm
        return total / owned, total
    end
    local bmul = (eff and eff.building and eff.building[def.id]) or 1
    local unit = (def.gps or 0) * bmul * perm * gm
    return unit, unit * owned
end

-- plafond des bâtiments (V7 §4 bis) : Econ.BuildingCap, sinon Data.BUILDING_CAP (+ eff.capAdd), sinon aucun
local function BuildingCap(db, eff)
    local Econ = ns.Econ
    if Econ.BuildingCap then
        local ok, cap = pcall(Econ.BuildingCap, db, eff)
        if ok then return cap end
    end
    local base = ns.Data and ns.Data.BUILDING_CAP
    if not base then return nil end
    return base + ((eff and eff.capAdd) or 0)
end

-- étape de plafond (V7 §4 ter) : hint de l'étape dont `cap` = plafond actuel, et le plafond suivant s'il est connu
local function CapStep(cap)
    local steps = ns.Data and ns.Data.CAP_STEPS
    if not cap or type(steps) ~= "table" then return nil, nil end
    local hint, nextCap
    for i, s in ipairs(steps) do
        if s.cap == cap then
            hint = s.hint
            nextCap = steps[i + 1] and steps[i + 1].cap or nil
            break
        end
    end
    return hint, nextCap
end

-- « Plafond 50. Pour aller à 100 : Boutique, « Plans d'agrandissement » »
local function CapText(cap)
    local hint, nextCap = CapStep(cap)
    if not hint then
        return L["Plafond atteint (%d). Les reliques d'Ascension peuvent le relever."]:format(cap or 0)
    end
    if nextCap then return L["Plafond %d. Pour aller à %d : %s"]:format(cap, nextCap, hint) end
    return L["Plafond %d. Pour monter : %s"]:format(cap, hint)
end

local function TierInfo(def, owned)
    local Econ = ns.Econ
    if not Econ.BuildingTier then return 0, 1, nil, nil end
    local idx, mult, tname, nextAt = Econ.BuildingTier(def.id, owned)
    return idx or 0, mult or 1, tname, nextAt
end

function UI:RefreshGarrison()
    local db, Econ, Data = DB(), ns.Econ, ns.Data
    if not db or not self.rows then return end
    self:LayoutGarrison()                            -- 2 colonnes / sous-onglets (ne refait rien si la taille n'a pas changé)
    local eff = Eff()
    local gm = Mults()
    local perm = Econ.PermanentMult(db, eff)
    local tiers = Data.TIERS or {}
    local cap = BuildingCap(db, eff)
    for i, r in ipairs(self.rows) do
        local def = Data.BUILDINGS[i]
        if def then
            local owned = db.buildings[def.id] or 0
            local atCap = cap ~= nil and owned >= cap
            r.atCap = atCap
            local ok = atCap or Econ.CanAfford(db, def.id, 1)
            local lname, licon = Label("building", def)
            local tIdx, _, tName, nextAt = TierInfo(def, owned)
            r.id = def.id
            r.icon.tex:SetTexture(licon)
            r.icon.tex:SetDesaturated(not ok)
            if tIdx > 0 then
                r.icon:SetBorderColor(C.class[1], C.class[2], C.class[3], 0.8)
            else
                r.icon:SetBorderColor(1, 1, 1, 0.12)
            end
            r.name:SetText((tIdx > 0 and tName) or lname)
            local unit, total = RowGPS(db, def, owned, eff, gm, perm)
            local sub
            if r.compact then
                -- colonne étroite : pas de barre de palier -> la progression passe dans le sous-titre
                sub = L["%s po/s"]:format(Num(owned > 0 and total or unit)) .. (nextAt and ("  ·  " .. owned .. "/" .. nextAt) or "")
            else
                sub = L["%s po/s chacun"]:format(Num(unit))
                if owned > 0 then sub = sub .. L["  ·  total %s"]:format(Num(total)) end
            end
            r.sub:SetText(sub)
            -- progression vers le palier suivant (« 23/25 »)
            local prev = (tIdx > 0 and tiers[tIdx] and tiers[tIdx].count) or 0
            if nextAt then
                local span = nextAt - prev
                r.tierBar:SetProgress(span > 0 and (owned - prev) / span or 0)
                r.tierBar.text:SetText(owned .. "/" .. nextAt)
            else
                r.tierBar:SetProgress(1)
                r.tierBar.text:SetText(L["MAX"])
            end
            if atCap then
                -- au plafond : « MAX » doré, sans coût ni achat
                r.cost:SetText(L["MAX"])
                r.cost:SetTextColor(unpack(C.gold))
            else
                r.cost:SetText(Num(Econ.BuildingCost(def.id, owned)) .. " " .. COIN)
                r.cost:SetTextColor(unpack(ok and C.gold or C.red))
            end
            r.count:SetText(tostring(owned))
            r.count:SetTextColor(unpack(owned > 0 and C.text or C.muted))
            r.name:SetTextColor(unpack(ok and C.text or C.muted))
            r:SetAlpha(ok and 1 or 0.6)
            r:Show()
        else
            r.id = nil
            r:Hide()
        end
    end
    self:RefreshPersonal(db, eff)
end

---------------------------------------------------------------------------
-- Colonne « Personnage » (V7 §4 quater) : Data.PERSONAL, achat via F:BuyPersonal / Econ.PersonalCost
---------------------------------------------------------------------------
local function PersonalLevel(db, id)
    return (db and db.personal and db.personal[id]) or 0
end

local function PersonalCost(def, level)
    if ns.Econ.PersonalCost then
        local ok, c = pcall(ns.Econ.PersonalCost, def.id, level)
        if ok and c then return c end
    end
    return math.floor((def.baseCost or 0) * ((def.growth or 1.15) ^ level))
end

-- coût de n niveaux (s'arrête au niveau max)
local function PersonalBulk(def, level, n)
    local total, k = 0, 0
    for i = 0, n - 1 do
        if def.maxLevel and level + i >= def.maxLevel then break end
        total = total + PersonalCost(def, level + i)
        k = k + 1
    end
    return total, k
end

-- effet total au niveau lv (rang = niveau : mult^lv, add×lv), en texte court
local function EffectBrief(e, lv)
    if type(e) ~= "table" or lv <= 0 then return nil end
    local t = e.type
    local function M(m) return "×" .. Mult(math.floor(((m or 1) ^ lv) * 100 + 0.5) / 100) end
    local function P(a) return math.floor((a or 0) * lv * 100 + 0.5) end
    if t == "click" then return L["Clic %s"]:format(M(e.mult))
    elseif t == "clickGps" then return L["+%d %% de la prod. au clic"]:format(P(e.add))
    elseif t == "gps" then return L["Production %s"]:format(M(e.mult))
    elseif t == "boss" then return L["Dégâts aux boss %s"]:format(M(e.mult))
    elseif t == "weak" then return L["Points faibles %s"]:format(M(e.mult))
    elseif t == "crit" then
        local parts = {}
        if e.chance then parts[#parts + 1] = L["+%d %% de critique"]:format(P(e.chance)) end
        if e.mult then parts[#parts + 1] = L["+%s au multiplicateur"]:format(Mult(e.mult * lv)) end
        return table.concat(parts, ", ")
    elseif t == "resource" then
        local parts = {}
        if e.max then parts[#parts + 1] = "+" .. Num(e.max * lv) .. " max" end
        if e.regen then parts[#parts + 1] = "+" .. Num(e.regen * lv) .. "/s" end
        if e.cost then parts[#parts + 1] = L["coût %s"]:format(M(e.cost)) end
        return L["Ressource %s"]:format(table.concat(parts, ", "))
    elseif t == "spell" then
        local parts = {}
        if e.cdMult then parts[#parts + 1] = L["recharge %s"]:format(M(e.cdMult)) end
        if e.durMult then parts[#parts + 1] = L["durée %s"]:format(M(e.durMult)) end
        return L["Sorts : %s"]:format(table.concat(parts, ", "))
    end
    return nil
end

function UI:RefreshPersonal(db, eff)
    local rows = self.persRows
    if not rows or #rows == 0 then return end
    local pers = (ns.Data and ns.Data.PERSONAL) or {}
    local canBuy = ns.F and ns.F.BuyPersonal
    for i, r in ipairs(rows) do
        local def = pers[i]
        if def then
            local lv = PersonalLevel(db, def.id)
            local atMax = def.maxLevel ~= nil and lv >= def.maxLevel
            local cost = PersonalCost(def, lv)
            local ok = atMax or (canBuy and (db.gold or 0) >= cost)
            r.pid, r.def, r.level, r.atMax = def.id, def, lv, atMax
            r.icon.tex:SetTexture(def.icon or QUESTION)
            r.icon.tex:SetDesaturated(not ok)
            r.icon:SetBorderColor(1, 1, 1, 0.12)
            r.name:SetText(def.name or def.id)
            r.name:SetTextColor(unpack(ok and C.text or C.muted))
            r.sub:SetText(EffectBrief(def.effect, lv) or (lv == 0 and (def.desc or "") or ""))
            if def.maxLevel then
                r.tierBar:SetProgress(lv / def.maxLevel)
                r.tierBar.text:SetText(lv .. "/" .. def.maxLevel)
            else
                r.tierBar:SetProgress(0)
                r.tierBar.text:SetText(L["niv. %d"]:format(lv))
            end
            if atMax then
                r.cost:SetText(L["MAX"])
                r.cost:SetTextColor(unpack(C.gold))
            elseif not canBuy then
                r.cost:SetText(L["bientôt"])
                r.cost:SetTextColor(unpack(C.muted))
            else
                r.cost:SetText(Num(cost) .. " " .. COIN)
                r.cost:SetTextColor(unpack(ok and C.gold or C.red))
            end
            r.count:SetText(tostring(lv))
            r.count:SetTextColor(unpack(lv > 0 and C.text or C.muted))
            r:SetAlpha(ok and 1 or 0.6)
            r:Show()
        else
            r.pid = nil
            r:Hide()
        end
    end
end

function UI:PersonalTooltip(r)
    local def, db = r.def, DB()
    if not def or not db then return end
    local lv = PersonalLevel(db, def.id)
    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:AddLine(def.name or def.id, unpack(C.gold))
    if def.desc then GameTooltip:AddLine(def.desc, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["Niveau"], def.maxLevel and (lv .. " / " .. def.maxLevel) or tostring(lv), 0.7, 0.7, 0.7, 1, 1, 1)
    local now, nxt = EffectBrief(def.effect, lv), EffectBrief(def.effect, lv + 1)
    if now then GameTooltip:AddDoubleLine(L["Effet actuel"], now, 0.7, 0.7, 0.7, 0.3, 0.85, 0.54) end
    local atMax = def.maxLevel ~= nil and lv >= def.maxLevel
    if atMax then
        GameTooltip:AddLine(L["Niveau maximum atteint."], C.gold[1], C.gold[2], C.gold[3])
    else
        if nxt then GameTooltip:AddDoubleLine(L["Au niveau suivant"], nxt, 0.7, 0.7, 0.7, 1, 1, 1) end
        GameTooltip:AddLine(" ")
        local function col(c) if (db.gold or 0) >= c then return 1, 0.82, 0.35 end return 1, 0.33, 0.33 end
        local c1 = PersonalCost(def, lv)
        local c10, k = PersonalBulk(def, lv, 10)
        GameTooltip:AddDoubleLine(L["Coût ×1"], L["%s po"]:format(Num(c1)), 0.7, 0.7, 0.7, col(c1))
        GameTooltip:AddDoubleLine(k < 10 and L["Coût ×%d (max)"]:format(k) or L["Coût ×10"], L["%s po"]:format(Num(c10)), 0.7, 0.7, 0.7, col(c10))
        if not (ns.F and ns.F.BuyPersonal) then
            GameTooltip:AddLine(L["Achat pas encore disponible."], 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine(L["Clic : acheter 1 · Maj+clic : acheter 10 · molette : défiler"], 0.56, 0.58, 0.66)
        end
    end
    GameTooltip:AddLine(L["Remis à zéro à la Faveur des Titans."], 0.56, 0.58, 0.66)
    GameTooltip:Show()
end

function UI:RowTooltip(r)
    local db, Econ = DB(), ns.Econ
    local def = r.id and Econ.BuildingDef(r.id)
    if not db or not def then return end
    local owned = db.buildings[r.id] or 0
    local eff = Eff()
    local gm = Mults()
    local perm = Econ.PermanentMult(db, eff)
    local unit, total = RowGPS(db, def, owned, eff, gm, perm)
    local all = Econ.GPS(db, gm, eff)
    local lname, _, ldesc = Label("building", def)
    local tIdx, tMult, tName, nextAt = TierInfo(def, owned)
    local tiers = ns.Data.TIERS or {}
    local function col(ok) if ok then return 1, 0.82, 0.35 end return 1, 0.33, 0.33 end

    GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
    GameTooltip:AddLine(lname, unpack(C.gold))
    if ldesc then GameTooltip:AddLine(ldesc, 1, 1, 1, true) end
    GameTooltip:AddLine(" ")
    local cap = BuildingCap(db, eff)
    local atCap = cap ~= nil and owned >= cap
    GameTooltip:AddDoubleLine(L["Possédés"], cap and (owned .. " / " .. cap) or tostring(owned), 0.7, 0.7, 0.7, 1, 1, 1)
    if tIdx > 0 then
        GameTooltip:AddDoubleLine(L["Palier"], string.format("%s (×%s)", tName or "?", Mult(tMult)), 0.7, 0.7, 0.7, C.class[1], C.class[2], C.class[3])
    end
    if nextAt then
        local nt = tiers[tIdx + 1]
        local nname = def.tierNames and def.tierNames[tIdx + 1]
        GameTooltip:AddDoubleLine(L["Prochain palier"], L["%s à %d (×%s)"]:format(nname or L["Palier %d"]:format(tIdx + 1), nextAt,
            Mult(nt and nt.mult or 2)), 0.7, 0.7, 0.7, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine(L["Prod. par unité"], L["%s po/s"]:format(Num(unit)), 0.7, 0.7, 0.7, 1, 1, 1)
    local share = ""
    if all > 0 and owned > 0 then share = string.format(" (%d %%)", math.floor(total / all * 100 + 0.5)) end
    GameTooltip:AddDoubleLine(L["Prod. totale"], L["%s po/s"]:format(Num(total)) .. share, 0.7, 0.7, 0.7, 1, 1, 1)
    GameTooltip:AddLine(" ")
    if atCap then
        GameTooltip:AddLine(CapText(cap), C.gold[1], C.gold[2], C.gold[3], true)
        GameTooltip:AddLine(L["Molette : défiler"], 0.56, 0.58, 0.66)
        GameTooltip:Show()
        return
    end
    local c1, c10 = Econ.BulkCost(r.id, owned, 1), Econ.BulkCost(r.id, owned, 10)
    GameTooltip:AddDoubleLine(L["Coût ×1"], L["%s po"]:format(Num(c1)), 0.7, 0.7, 0.7, col(Econ.CanAfford(db, r.id, 1)))
    local n10 = cap and math.min(10, cap - owned) or 10
    GameTooltip:AddDoubleLine(n10 < 10 and L["Coût ×%d (plafond)"]:format(n10) or L["Coût ×10"], L["%s po"]:format(Num(c10)),
        0.7, 0.7, 0.7, col(Econ.CanAfford(db, r.id, 10)))
    GameTooltip:AddLine(L["Clic : acheter 1 · Maj+clic : acheter 10 · molette : défiler"], 0.56, 0.58, 0.66)
    GameTooltip:Show()
end

-- l'onglet Garnison est enregistré comme les autres (ordre 0 : toujours en premier) ; libellé traduit à l'affichage
UI:RegisterTab("garrison", "Garnison",
    function(container) UI:BuildGarrison(container) end,
    function() UI:RefreshGarrison() end, 0)

---------------------------------------------------------------------------
-- Réglages : icône haut-parleur + petit panneau maison (pas de UIDropDownMenu)
---------------------------------------------------------------------------
local SPEAKER_ATLAS, SPEAKER_MUTE_ATLAS = "voicechat-icon-speaker", "voicechat-icon-speaker-mute"
local SPEAKER_ICON = "Interface\\Icons\\INV_Misc_Bell_01"
local SCALE_MIN, SCALE_MAX, SCALE_STEP = 0.8, 1.2, 0.05
UI.SCALE_MIN, UI.SCALE_MAX = SCALE_MIN, SCALE_MAX

local function HasAtlas(name)
    return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- case à cocher style Kit
local function Check(parent, label)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(104, 16)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(12, 12)
    box:SetPoint("LEFT")
    local bbg = box:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints()
    bbg:SetColorTexture(0.03, 0.03, 0.045, 1)
    Border(box, C.border)
    local fill = box:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    b.text = Text(b, 11, { 1, 1, 1 })
    b.text:SetPoint("LEFT", box, "RIGHT", 6, 0)
    b.text:SetText(label)   -- déjà traduit par l'appelant
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetColorTexture(1, 1, 1, 0.06)
    hl:SetAllPoints()
    -- style « wow » : case à cocher Blizzard (cadre + coche du jeu)
    local wowBox, wowMark
    if IsWow() then
        wowBox = b:CreateTexture(nil, "ARTWORK")
        if wowBox:SetTexture(CHECK_BOX) ~= false then
            wowBox:SetSize(18, 18)
            wowBox:SetPoint("CENTER", box, "CENTER")
            wowMark = b:CreateTexture(nil, "OVERLAY")
            wowMark:SetTexture(CHECK_MARK)
            wowMark:SetAllPoints(wowBox)
            box:SetAlpha(0)
        else
            wowBox = nil
        end
    end
    function b:SetChecked(on)
        self.on = on and true or false
        fill:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
        fill:SetShown(self.on)
        if wowMark then wowMark:SetShown(self.on) end
        local c = self.on and C.text or C.muted
        self.text:SetTextColor(c[1], c[2], c[3])
    end
    Themed(function()
        box:SetBorderColor(C.border[1], C.border[2], C.border[3], 1)
        b:SetChecked(b.on)
    end)
    return b
end

-- échelle de la fenêtre (settings.scale), bornée et arrondie au pas ; renvoie la valeur appliquée
function UI:SetScale(v)
    local db = DB()
    v = tonumber(v)
    if not db or not v then return nil end
    if v < SCALE_MIN then v = SCALE_MIN elseif v > SCALE_MAX then v = SCALE_MAX end
    v = math.floor(v / SCALE_STEP + 0.5) * SCALE_STEP
    db.settings.scale = v
    if self.frame then self.frame:SetScale(v) end
    self:RefreshSound()
    return v
end

function UI:BuildSoundPanel(f)
    local S = ns.Sound
    local p = Card(f)
    p:SetSize(232, 352)                              -- V8 : + sélecteur de langue ; 0.9 : + signal minimap
    p:SetFrameLevel(f:GetFrameLevel() + 80)
    p:SetPoint("TOPRIGHT", self.speaker, "BOTTOMRIGHT", 4, -6)
    p:EnableMouse(true)
    p:Hide()
    self.soundPanel = p

    local title = Section(p, L["RÉGLAGES"])
    local logo = p:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(UI.LOGO)
    logo:SetSize(18, 18)
    logo:SetPoint("TOPLEFT", 10, -5)
    title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
    local x = CreateFrame("Button", nil, p)
    x:SetSize(16, 16)
    x:SetPoint("TOPRIGHT", -5, -5)
    local xt = Text(x, 12, "muted")
    xt:SetPoint("CENTER")
    xt:SetText("X")
    x:SetScript("OnClick", function() p:Hide() end)

    local lvlLabel = Text(p, 10, "muted")
    lvlLabel:SetPoint("TOPLEFT", 10, -26)
    lvlLabel:SetText(L["Bruitages : niveau"])
    p.levels = {}
    for i, lv in ipairs(S and S.LEVELS or {}) do
        local b = Button(p, 68, 20, L[lv.label])
        b:GetFontString():SetFont(BFONT, 11, "")
        b:SetPoint("TOPLEFT", 10 + (i - 1) * 72, -40)
        b:SetScript("OnClick", function() ns.Sound:SetLevel(lv.id) end)
        b.id = lv.id
        p.levels[i] = b
    end

    local chLabel = Text(p, 10, "muted")
    chLabel:SetPoint("TOPLEFT", 10, -66)
    chLabel:SetText(L["Canal de lecture (clic pour changer)"])
    local ch = Button(p, 212, 20, "")
    ch:GetFontString():SetFont(BFONT, 11, "")
    ch:SetPoint("TOPLEFT", 10, -80)
    ch:SetScript("OnClick", function() ns.Sound:CycleChannel() end)
    p.channel = ch
    local hint = Text(p, 9, "muted")
    hint:SetPoint("TOPLEFT", 10, -103)
    hint:SetWidth(212)
    hint:SetText(L["Volume : Système > Son, curseur de ce canal."])

    local catLabel = Text(p, 10, "muted")
    catLabel:SetPoint("TOPLEFT", 10, -120)
    catLabel:SetText(L["Catégories"])
    p.cats = {}
    for i, c in ipairs(S and S.CATS or {}) do
        local cb = Check(p, L[c.label])
        local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
        cb:SetPoint("TOPLEFT", 10 + col * 110, -136 - row * 18)
        cb:SetScript("OnClick", function() ns.Sound:ToggleCat(c.id) end)
        cb.id = c.id
        p.cats[i] = cb
    end

    -- taille de la fenêtre (settings.scale)
    local scLabel = Text(p, 10, "muted")
    scLabel:SetPoint("TOPLEFT", 10, -214)
    scLabel:SetText(L["Taille de la fenêtre"])
    local minus = Button(p, 22, 18, "-")
    minus:SetPoint("TOPRIGHT", p, "TOPRIGHT", -78, -211)
    local plus = Button(p, 22, 18, "+")
    plus:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -211)
    local val = Text(p, 11, "text")
    val:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    val:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    val:SetJustifyH("CENTER")
    local function Cur() local db = DB(); return (db and db.settings.scale) or 1 end
    minus:SetScript("OnClick", function() UI:SetScale(Cur() - SCALE_STEP) end)
    plus:SetScript("OnClick", function() UI:SetScale(Cur() + SCALE_STEP) end)
    p.scaleText = val

    -- style visuel (appliqué après un /reload)
    local stLabel = Text(p, 10, "muted")
    stLabel:SetPoint("TOPLEFT", 10, -238)
    stLabel:SetText(L["Style"])
    p.styles = {}
    for i, st in ipairs({ { "wow", "WoW" }, { "moderne", "Moderne" } }) do
        local b = Button(p, 56, 20, L[st[2]])
        b:GetFontString():SetFont(BFONT, 10, "")
        b:SetPoint("TOPLEFT", 40 + (i - 1) * 60, -234)
        b:SetScript("OnClick", function() UI:SetStylePref(st[1]) end)
        b.id = st[1]
        p.styles[i] = b
    end
    local rl = Button(p, 62, 20, L["Recharger"])
    rl:GetFontString():SetFont(BFONT, 10, "")
    rl:SetPoint("TOPRIGHT", p, "TOPRIGHT", -10, -234)
    rl:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        if ReloadUI then ReloadUI() end
    end)
    rl:HookScript("OnEnter", function(s) Tooltip(s, { L["Recharger l'interface"], L["Applique le nouveau style (/reload)."] }) end)
    rl:HookScript("OnLeave", function() GameTooltip:Hide() end)
    p.reload = rl

    -- V8 : langue (auto = langue du client) ; enregistrée par F:SetLanguageSetting, appliquée au /reload
    local lgLabel = Text(p, 10, "muted")
    lgLabel:SetPoint("TOPLEFT", 10, -262)
    lgLabel:SetText("Langue / Language")                       -- bilingue, identique dans les deux langues
    p.langs = {}
    local LANG_BTNS = { { "auto", "Auto (client)", 76 }, { "fr", "Français", 64 }, { "en", "English", 64 } }   -- i18n: ignore (noms de langue)
    local lx = 10
    for i, lg in ipairs(LANG_BTNS) do
        -- « Français » et « English » ne se traduisent pas ; « Auto (client) » oui
        local b = Button(p, lg[3], 20, lg[1] == "auto" and L[lg[2]] or lg[2])
        b:GetFontString():SetFont(BFONT, 10, "")
        b:SetPoint("TOPLEFT", lx, -276)
        lx = lx + lg[3] + 4
        b:SetScript("OnClick", function()
            if ns.F and ns.F.SetLanguageSetting then ns.F:SetLanguageSetting(lg[1]) end
            UI:RefreshSound()
        end)
        b.id = lg[1]
        p.langs[i] = b
    end
    -- 0.9 : lueur du bouton minimap
    local sig = Check(p, L["Lueur du bouton minimap (à faire)"])
    sig:SetWidth(212)
    sig:SetPoint("TOPLEFT", 10, -302)
    sig:SetScript("OnClick", function()
        local db = DB()
        if not db then return end
        db.settings.minimapSignal = db.settings.minimapSignal == false
        UI:RefreshSound()
        if ns.Minimap and ns.Minimap.RefreshSignal then ns.Minimap:RefreshSignal() end
    end)
    sig:SetScript("OnEnter", function(s)
        Tooltip(s, { L["Lueur du bouton minimap (à faire)"], { L["Le bouton s'éclaire quand un achat important, un boss à combattre ou une Faveur t'attend."], 1, 1, 1 } })
    end)
    sig:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.signal = sig

    local lrl = Button(p, 212, 20, L["Recharger l'interface"], "accent")
    lrl:GetFontString():SetFont(BFONT, 10, "")
    lrl:SetPoint("TOPLEFT", 10, -323)
    lrl:SetScript("OnClick", function()
        if InCombatLockdown and InCombatLockdown() then return end
        if not (StaticPopupDialogs and StaticPopup_Show) then
            if ReloadUI then ReloadUI() end
            return
        end
        if not StaticPopupDialogs.FLYANDFORGE_RELOAD_LANG then
            StaticPopupDialogs.FLYANDFORGE_RELOAD_LANG = {
                OnAccept = function() if ReloadUI then ReloadUI() end end,
                timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
            }
        end
        local dlg = StaticPopupDialogs.FLYANDFORGE_RELOAD_LANG   -- textes posés juste avant StaticPopup_Show
        dlg.text = L["Recharger l'interface pour changer de langue ?"]
        dlg.button1, dlg.button2 = L["Recharger"], L["Annuler"]
        StaticPopup_Show("FLYANDFORGE_RELOAD_LANG")
    end)
    lrl:HookScript("OnEnter", function(s) Tooltip(s, { L["Recharger l'interface"], L["La nouvelle langue s'applique après /reload."] }) end)
    lrl:HookScript("OnLeave", function() GameTooltip:Hide() end)
    lrl:Hide()
    p.langReload = lrl

    if IsWow() then                                  -- croix Blizzard pour fermer le panneau
        local ok, cb = pcall(CreateFrame, "Button", nil, p, "UIPanelCloseButton")
        if ok and cb then
            cb:SetSize(22, 22)
            cb:ClearAllPoints()
            cb:SetPoint("TOPRIGHT", 2, 2)
            cb:SetScript("OnClick", function() p:Hide() end)
            x:Hide()
        end
    end
end

-- préférence de style ; renvoie true si un /reload est nécessaire pour l'appliquer
function UI:SetStylePref(style)
    local db = DB()
    if not db or (style ~= "wow" and style ~= "moderne") then return nil end
    db.settings.style = style
    self:RefreshSound()
    local needReload = (self.frame ~= nil) and style ~= STYLE
    if needReload and ns.F and ns.F.Print then
        ns.F:Print(L["style « %s » enregistré : tape |cffffff00/reload|r (ou le bouton Recharger du panneau) pour l'appliquer."]:format(
            style == "wow" and "WoW" or L["Moderne"]))
    end
    return needReload
end

function UI:ToggleSoundPanel()
    local p = self.soundPanel
    if not p then return end
    if p:IsShown() then
        p:Hide()
    else
        self:RefreshSound()
        p:Show()
    end
end

-- icône (atlas du chat vocal si présent, sinon une cloche + trait rouge) et état du panneau
function UI:RefreshSound()
    local S = ns.Sound
    local spk = self.speaker
    local p = self.soundPanel
    if p and p.scaleText then
        local db = DB()
        p.scaleText:SetText(string.format("%d %%", math.floor(((db and db.settings.scale) or 1) * 100 + 0.5)))
        local pref = (db and db.settings.style) or STYLE
        for _, b in ipairs(p.styles or {}) do b:SetStyle(b.id == pref and "accent" or "normal") end
        if p.reload then p.reload:SetEnabledState(pref ~= STYLE) end
        if p.signal then p.signal:SetChecked(not db or db.settings.minimapSignal ~= false) end   -- 0.9
        -- V8 : langue choisie (surlignée) ; bouton de rechargement si elle diffère de la langue affichée
        local lang = (db and db.settings.lang) or "auto"
        for _, b in ipairs(p.langs or {}) do b:SetStyle(b.id == lang and "accent" or "normal") end
        if p.langReload then
            local resolved = ns.ResolveLang and ns.ResolveLang(lang)
            p.langReload:SetShown(resolved ~= nil and ns.loadedLang ~= nil and resolved ~= ns.loadedLang)
        end
    end
    if not spk or not (S and S.Settings) or not S:Settings() then return end
    local muted = S:IsMuted()
    local tex = spk.icon
    local muteArt = false
    if muted and HasAtlas(SPEAKER_MUTE_ATLAS) then
        tex:SetAtlas(SPEAKER_MUTE_ATLAS)
        muteArt = true
    elseif HasAtlas(SPEAKER_ATLAS) then
        tex:SetAtlas(SPEAKER_ATLAS)
    else
        tex:SetTexture(SPEAKER_ICON)
        tex:SetTexCoord(TC1, TC2, TC1, TC2)
    end
    tex:SetDesaturated(muted)
    if muted then tex:SetVertexColor(0.75, 0.75, 0.75) else tex:SetVertexColor(1, 1, 1) end
    if spk.slash then spk.slash:SetShown(muted and not muteArt) end

    if not p then return end
    local st = S:Settings()
    for _, b in ipairs(p.levels) do
        b:SetStyle((not st.soundMuted and st.soundLevel == b.id) and "accent" or "normal")
    end
    p.channel:SetText(L["Canal : %s   >"]:format(L[S:ChannelInfo().label]))
    for _, cb in ipairs(p.cats) do cb:SetChecked(S:CatOn(cb.id)) end
end

---------------------------------------------------------------------------
-- Création de la fenêtre
---------------------------------------------------------------------------
function UI:Create()
    if self.frame then return end
    local db = DB()
    if not db or not ns.Data or not ns.Econ then return end
    self:InitStyle()                                 -- fixe le style (wow / moderne) avant toute création

    local f = CreateFrame("Frame", "FlyAndForgeFrame", UIParent)
    -- taille : W × H est le minimum ; la taille choisie est restaurée depuis settings.size
    local w0, h0 = W, H
    local sz = db.settings.size
    if type(sz) == "table" then
        w0 = math.max(W, math.min(MAX_W, tonumber(sz[1]) or W))
        h0 = math.max(H, math.min(MAX_H, tonumber(sz[2]) or H))
    end
    f:SetSize(w0, h0)
    f:SetFrameStrata("HIGH")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:SetClampedToScreen(true)
    f:SetResizable(true)
    if f.SetResizeBounds then
        pcall(f.SetResizeBounds, f, W, H, MAX_W, MAX_H)
    else
        pcall(f.SetMinResize, f, W, H)
        pcall(f.SetMaxResize, f, MAX_W, MAX_H)
    end
    if f.SetDontSavePosition then f:SetDontSavePosition(true) end
    f:Hide()
    local pt = db.settings.point
    if type(pt) == "table" and pt[1] then
        f:SetPoint(pt[1], UIParent, pt[2] or pt[1], pt[3] or 0, pt[4] or 0)
    else
        f:SetPoint("CENTER")
    end
    f:SetScale(db.settings.scale or 1)
    tinsert(UISpecialFrames, "FlyAndForgeFrame")
    f.bg = f:CreateTexture(nil, "BACKGROUND")
    f.bg:SetAllPoints()
    local wowFrame = false
    if IsWow() and f.bg:SetTexture(DIALOG_BG, "REPEAT", "REPEAT") ~= false then
        -- style « wow » : fond de boîte de dialogue + bordure dorée Blizzard, dessinée AUTOUR de la fenêtre
        -- (la mise en page compacte 400×416 reste identique)
        if f.bg.SetHorizTile then f.bg:SetHorizTile(true); f.bg:SetVertTile(true) end
        local ok, bf = pcall(CreateFrame, "Frame", nil, f, "BackdropTemplate")
        if ok and bf and bf.SetBackdrop and pcall(bf.SetBackdrop, bf, { edgeFile = DIALOG_BORDER, edgeSize = 24 }) then
            bf:SetPoint("TOPLEFT", -7, 7)
            bf:SetPoint("BOTTOMRIGHT", 7, -7)
            bf:SetFrameLevel(f:GetFrameLevel() + 40)
            Themed(function() local t = Tint(); bf:SetBackdropBorderColor(t[1], t[2], t[3], 1) end)
            wowFrame = true
        end
    end
    if not wowFrame then
        Border(f, { 0, 0, 0, 1 })
        Themed(function() f.bg:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], C.bg[4] or 0.97) end)
    end
    local shadow = Tex(f, "BACKGROUND", { 0, 0, 0, 0.5 })
    shadow:SetDrawLayer("BACKGROUND", -8)
    shadow:SetPoint("TOPLEFT", wowFrame and -10 or -6, wowFrame and 10 or 6)
    shadow:SetPoint("BOTTOMRIGHT", wowFrame and 10 or 6, wowFrame and -10 or -6)

    f:SetScript("OnShow", function()
        local d = DB()
        if d then d.settings.shown = true end
        if UI.halo then UI.halo.ag:Play() end
        UI:Refresh()
        UI:ShowAwaySummary()                         -- 0.9
        ns.F:Fire("WINDOW_OPENED")
        -- avatar : rechargé (les modèles restent parfois vides tant que la fenêtre était cachée) puis salut
        UI:RefreshAvatar()
        C_Timer.After(0.4, function() UI:AvatarAnim(ANIM.wave) end)
    end)
    f:SetScript("OnHide", function()
        -- un masquage dû au combat ne change pas la préférence
        local d = DB()
        if d and not UI.combatHiding then
            d.settings.shown = false
            UI:WindowClosed()                        -- 0.9
        end
        if UI.halo then UI.halo.ag:Stop() end
        UI:HideRare()
        if UI.bossFrame and not UI.bossFrame.dying then UI.bossFrame:Hide() end
    end)
    self.frame = f

    self:BuildHeader(f)
    self:BuildPills(f)
    self:BuildSpells(f)
    self:BuildPlay(f)

    -- barre d'onglets + zone des onglets (tailles explicites, recalculées par Relayout)
    local tabBar = CreateFrame("Frame", nil, f)
    tabBar:SetPoint("TOPLEFT", self.clickCard, "BOTTOMLEFT", 0, -GAP)
    tabBar:SetSize(TAB_W, TABBAR_H)
    self.tabBar = tabBar
    local tabArea = CreateFrame("Frame", nil, f)
    tabArea:SetPoint("TOPLEFT", tabBar, "BOTTOMLEFT", 0, -TAB_GAP)
    tabArea:SetSize(TAB_W, TAB_H)
    self.tabArea = tabArea

    self:BuildFooter(f)
    self:BuildRare(f)
    self:BuildSoundPanel(f)
    if ns.Sound and ns.Sound.OnChange then
        ns.Sound:OnChange(function() UI:RefreshSound() end)
    end
    self:RefreshSound()

    -- poignée de redimensionnement (coin bas droit)
    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -1, 1)
    grip:SetFrameLevel(f:GetFrameLevel() + 46)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetScript("OnMouseDown", function(_, btn)
        if btn == "LeftButton" then f:StartSizing("BOTTOMRIGHT") end
    end)
    grip:SetScript("OnMouseUp", function()
        f:StopMovingOrSizing()
        UI:SaveGeometry()
        UI:Relayout()
    end)
    grip:SetScript("OnEnter", function(s)
        Tooltip(s, { L["Redimensionner"], { L["Glisse pour agrandir la fenêtre (la zone d'onglets récupère la place)."], 1, 1, 1 } })
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    self.grip = grip

    -- relayout pendant le glissé, limité (OnSizeChanged + ~0,05 s)
    f:SetScript("OnSizeChanged", function()
        if UI.layoutPending then return end
        UI.layoutPending = true
        C_Timer.After(0.05, function()
            UI.layoutPending = false
            UI:Relayout()
        end)
    end)

    self.playH = PLAY_MOB
    self:Relayout()                                  -- tailles réelles avant le build des onglets
    self:LayoutTabs()
    self:SelectTab(self.currentTab or "garrison")
end

-- position et taille enregistrées (settings.point, settings.size)
function UI:SaveGeometry()
    local f, db = self.frame, DB()
    if not f or not db then return end
    local p, _, rp, x, y = f:GetPoint()
    if p then db.settings.point = { p, rp, x, y } end
    db.settings.size = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
end

-- met la fenêtre en page selon sa taille : tout s'étire en largeur, la zone d'onglets prend la hauteur en plus
function UI:Relayout()
    local f = self.frame
    if not f or not self.tabArea then return end
    local w, h = f:GetWidth() or W, f:GetHeight() or H
    local playH = self.playH or PLAY_MOB
    local tabW = math.floor(w - M * 2 + 0.5)
    local tabH = math.max(ROW_H, math.floor(h - CHROME_H - playH + 0.5))
    self.tabW, self.tabH = tabW, tabH
    self.clickCard:SetHeight(playH)
    self.bossCard:SetHeight(playH)
    self.tabBar:SetWidth(tabW)
    self.tabArea:SetSize(tabW, tabH)
    for _, t in ipairs(tabOrder) do
        if t.container then t.container:SetSize(tabW, tabH) end
    end
    if self.LayoutGarrison then self:LayoutGarrison() end   -- 2 colonnes ou sous-onglets selon la largeur
    if self.noBonus then self.noBonus:SetWidth(tabW) end
    self:LayoutSpells(w)
    self:LayoutTabs()                                -- libellés ou icônes selon la nouvelle largeur
    if self.LayoutMythicMarks then self:LayoutMythicMarks() end
    if self.garrisonScroll and self.garrisonScroll.UpdateThumb then self.garrisonScroll.UpdateThumb() end
    -- onglet visible : remise en page immédiate (Panels se recale dans refresh)
    local t = tabs[self.currentTab or "garrison"]
    if t and t.container and t.container:IsShown() and t.refresh and f:IsShown() then
        SafeCall(t.refresh, t.container)
    end
end


---------------------------------------------------------------------------
-- Skin : thème de faction dans Kit.C, couleur de classe, blason
---------------------------------------------------------------------------
local function CopyInto(dst, src, defaultAlpha)
    dst[1] = src[1] or src.r or dst[1]
    dst[2] = src[2] or src.g or dst[2]
    dst[3] = src[3] or src.b or dst[3]
    dst[4] = src[4] or src.a or defaultAlpha
end

-- style lu dans settings.style (défaut "moderne") ; appelé avant la création de la fenêtre
function UI:InitStyle()
    local db = DB()
    if not db or not db.settings then return end
    if db.settings.style ~= "wow" and db.settings.style ~= "moderne" then db.settings.style = "moderne" end
    if self.frame then return end                    -- déjà construite : le changement attend un /reload
    STYLE = db.settings.style
    BFONT = IsWow() and FRIZ or FONT
end

function UI:ActiveStyle() return STYLE end

function UI:ApplySkin(skin)
    if not skin and ns.F and ns.F.GetSkin then skin = ns.F:GetSkin() end
    skin = skin or {}
    for k, v in pairs(DEFAULT) do
        if C[k] then CopyInto(C[k], v, v[4]) else C[k] = { v[1], v[2], v[3], v[4] } end
    end
    if IsWow() then
        for k, v in pairs(DEFAULT_WOW) do CopyInto(C[k], v, v[4]) end
    end
    if type(skin.theme) == "table" then
        for k, v in pairs(skin.theme) do
            if type(v) == "table" and (not IsWow() or WOW_THEME_KEYS[k]) then
                if C[k] then
                    CopyInto(C[k], v, DEFAULT[k] and DEFAULT[k][4])
                else
                    C[k] = { v[1] or v.r, v[2] or v.g, v[3] or v.b, v[4] or v.a }
                end
            end
        end
    end
    if type(skin.classColor) == "table" then CopyInto(C.class, skin.classColor, 1) end
    self.skin = skin
    for _, fn in ipairs(themed) do SafeCall(fn) end

    if self.crest then
        SetCrest(self.crest.tex, CREST[skin.faction or ""] or UI.ICON)
        self:RefreshIdentity()
    end
    self:RefreshClickIcon()                          -- arme par défaut selon la classe du skin
    self.prestigeDirty = true
    if self.frame and self.frame:IsShown() then self:Refresh() end
end

---------------------------------------------------------------------------
-- Rafraîchissement
---------------------------------------------------------------------------
function UI:RefreshPills(active)
    local bar = self.pillBar
    local maxW = bar:GetWidth()
    if not maxW or maxW <= 0 then maxW = W - M * 2 end
    local x, any = 0, false
    local function Place(b, text)
        b.text:SetText(text)
        local w = b.text:GetStringWidth() + PILL_H + 10
        if x + w > maxW then b:Hide() return end
        b:SetWidth(w)
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + w + 4
        b:Show()
        any = true
    end
    local eff = Eff()
    for _, info in ipairs(UI.BONUS_INFO) do
        local b = self.badges[info.key]
        if active[info.key] then
            local m = (ns.Data.BONUS and ns.Data.BONUS[info.key] or 1) + ((eff and eff.bonus and eff.bonus[info.key]) or 0)
            Place(b, L[info.label] .. " ×" .. Mult(m))
        else
            b:Hide()
        end
    end
    local buffs = (ns.F.GetBuffs and ns.F:GetBuffs()) or {}
    for i, b in ipairs(self.buffPills) do
        local buff = buffs[i]
        if buff then
            b.icon:SetTexture(buff.icon or QUESTION)
            b:SetColor(C.class)
            local m = (buff.mult and buff.mult ~= 1) and (" ×" .. Mult(buff.mult)) or ""
            Place(b, (buff.name or L["Bonus"]) .. m .. "  " .. Clock(buff.remaining))
        else
            b:Hide()
        end
    end
    self.noBonus:SetShown(not any)
end

function UI:RefreshSpells(db)
    local now = GetTime()
    local buffs = (ns.F.GetBuffs and ns.F:GetBuffs()) or {}
    for _, s in ipairs(self.spellSlots or {}) do
        local def = s.def
        local name, icon = Label("spell", def)
        s.icon.tex:SetTexture(icon)
        s.name:SetText(name)
        s.name:SetTextColor(C.class[1], C.class[2], C.class[3])
        local unlocked = not ns.Econ.SpellUnlocked or ns.Econ.SpellUnlocked(db, def.id)
        local active
        for _, b in ipairs(buffs) do
            if b.id == def.id then active = b break end
        end
        if not unlocked then
            s.icon.tex:SetDesaturated(true)
            s.icon.tex:SetVertexColor(0.6, 0.6, 0.6)
            s.lock:Show()
            s.status:SetText(L["Verrouillé"])
            s.status:SetTextColor(unpack(C.muted))
            s.name:SetTextColor(unpack(C.muted))
            s.icon:SetBorderColor(1, 1, 1, 0.12)
            if s.readyAt ~= 0 then ClearCD(s.cd); s.readyAt = 0 end
        else
            s.icon.tex:SetDesaturated(false)
            s.icon.tex:SetVertexColor(1, 1, 1)
            s.lock:Hide()
            local rem, total = 0, 0
            if ns.F.GetSpellCooldown then rem, total = ns.F:GetSpellCooldown(def.id) end
            rem, total = rem or 0, total or 0
            if active then
                s.status:SetText(L["Actif · %s"]:format(Clock(active.remaining)))
                s.status:SetTextColor(unpack(C.green))
                s.icon:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 1)
            elseif rem > 0 then
                s.status:SetText(Clock(rem))
                s.status:SetTextColor(unpack(C.muted))
                s.icon:SetBorderColor(1, 1, 1, 0.12)
            else
                s.status:SetText(L["Prêt"])
                s.status:SetTextColor(unpack(C.green))
                s.icon:SetBorderColor(C.class[1], C.class[2], C.class[3], 0.9)
            end
            -- balayage : ne relancer que si l'échéance a bougé
            if rem > 0 and total > 0 then
                local readyAt = now + rem
                if math.abs(readyAt - s.readyAt) > 0.5 then
                    s.cd:SetCooldown(readyAt - total, total)
                    s.readyAt = readyAt
                end
            elseif s.readyAt ~= 0 then
                ClearCD(s.cd)
                s.readyAt = 0
            end
        end
    end
end

-- place le point faible des mobs sur un anneau autour du bouton de clic : angle aléatoire, rayon de 45 à 80 px
-- (réduit si la zone est petite), jamais sur le bouton, toujours dans la zone de jeu (donc ni sur les sorts,
-- ni sur les onglets, qui sont hors de cette zone). Coordonnées relatives au coin haut gauche de la fenêtre.
function UI:PlaceWeakSpot()
    local f, weak, b, zone = self.frame, self.weak, self.clickBtn, self.playZone
    if not (f and weak and b) then return end
    local fl, ft = f:GetLeft(), f:GetTop()
    local bx, by = b:GetCenter()
    if not (fl and ft and bx and by) then return end
    local cx, cy = bx - fl, by - ft                  -- centre du bouton (y négatif vers le bas)
    local half = weak:GetWidth() / 2
    local bHalf = math.max(b:GetWidth(), b:GetHeight()) / 2
    local DRIFT = 9                                  -- amplitude maximale de la dérive (px)
    local rMin = bHalf * 1.42 + half + 4 + DRIFT     -- assez loin pour ne jamais chevaucher le bouton, même en bougeant
    local rMax = math.max(rMin + 10, 80)
    -- rectangle autorisé : la zone de jeu (cartes clic + ennemi), moins une marge
    local zl, zr, zt, zb
    if zone and zone:GetLeft() then
        zl, zr = zone:GetLeft() - fl + half + 2, zone:GetRight() - fl - half - 2
        zt, zb = zone:GetTop() - ft - half - 2, zone:GetBottom() - ft + half + 2
    else
        zl, zr, zt, zb = half + 8, f:GetWidth() - half - 8, -half - 8, -f:GetHeight() + half + 8
    end
    local x, y
    for _ = 1, 24 do
        local a = math.random() * 2 * math.pi
        local r = rMin + math.random() * (rMax - rMin)
        local px, py = cx + math.cos(a) * r, cy + math.sin(a) * r
        if px >= zl and px <= zr and py <= zt and py >= zb then x, y = px, py break end
    end
    if not x then                                    -- repli : à droite du bouton, à mi-hauteur de la zone
        x = math.min(zr, cx + rMin + 8)
        y = math.max(zb, math.min(zt, cy))
    end
    weak.relX, weak.relY = x, y                      -- position visuelle courante (mise à jour par la dérive)
    weak.baseX, weak.baseY = x, y                    -- point d'ancrage d'origine (la dérive part toujours d'ici)
    weak.bounds = { zl, zr, zt, zb }
    -- dérive douce (Lissajous) : amplitude 5 à 9 px, vitesse et phase aléatoires
    weak.ampX, weak.ampY = 5 + math.random() * (DRIFT - 5), 5 + math.random() * (DRIFT - 5)
    weak.fx, weak.fy = 1.3 + math.random() * 0.9, 1.6 + math.random() * 0.9
    weak.phx, weak.phy = math.random() * 2 * math.pi, math.random() * 2 * math.pi
    weak.t0 = GetTime()
    weak:ClearAllPoints()
    weak:SetPoint("CENTER", f, "TOPLEFT", x, y)
end

-- dérive du critique des mobs : un seul OnUpdate sur son calque, position recalculée depuis le point d'origine
function UI:UpdateWeakDrift()
    local weak, f = self.weak, self.frame
    if not (weak and f and weak:IsShown() and weak.baseX) then return end
    local t = GetTime() - (weak.t0 or GetTime())
    local x = weak.baseX + weak.ampX * math.sin(weak.fx * t + weak.phx)
    local y = weak.baseY + weak.ampY * math.sin(weak.fy * t + weak.phy)
    local bnd = weak.bounds
    if bnd then                                      -- reste dans les cartes de jeu (zone écrêtée)
        x = math.max(bnd[1], math.min(bnd[2], x))
        y = math.min(bnd[3], math.max(bnd[4], y))
    end
    weak.relX, weak.relY = x, y
    weak:ClearAllPoints()
    weak:SetPoint("CENTER", f, "TOPLEFT", x, y)
end

-- synchronise point faible, incantation et rare avec l'état réel (rattrape un événement manqué)
function UI:SyncLive()
    local F = ns.F
    local spot = F.GetWeakSpot and F:GetWeakSpot()
    local weak = self.weak
    if spot and spot ~= weak.consumed and (spot.expires or math.huge) > GetTime() then
        if weak.spot ~= spot or not weak:IsShown() then
            weak.spot = spot
            self:PlaceWeakSpot()
            weak:Show()
            weak.pop:Stop()
            weak.pop:Play()
            weak.glow.ag:Play()
        end
    elseif weak:IsShown() then
        weak.spot = nil
        weak:HideSpot()
    end

    local cast = F.GetBossCast and F:GetBossCast()
    local row = self.castRow
    if cast then
        if row.cast ~= cast or not row:IsShown() then
            row.cast = cast
            row.icon.tex:SetTexture(cast.icon or QUESTION)
            row:Show()
        end
    elseif row:IsShown() then
        row.cast = nil
        row:Hide()
    end

    local rare = F.GetRare and F:GetRare()
    if rare then
        if not self.rare.inst or self.rare.inst.id ~= rare.id then self:StartRare(rare) end
    elseif self.rare.inst then
        self:HideRare()
    end
end

-- état de l'ennemi courant : F:GetEnemy() (V3), sinon repli sur le boss V2
local function GetEnemy(db)
    if ns.F.GetEnemy then return ns.F:GetEnemy() end
    local def, tier, maxHP, reward = ns.Econ.CurrentBoss(db)
    if not def then return nil end
    return { kind = "boss", def = def, name = def.name, icon = def.icon, tier = tier, maxHP = maxHP,
        hp = db.bossHP or maxHP, reward = reward, zone = db.bossIndex or 1 }
end

local function SetBarColor(bar, key)
    if bar.colorKey ~= key then bar:SetColorKey(key) end
end

function UI:RefreshEnemy(db)
    local e = GetEnemy(db)
    if not e then return end
    local Data = ns.Data
    local isBoss = e.kind == "boss"
    local name, icon = e.name, e.icon
    if isBoss and e.def then name, icon = Label("boss", e.def) end
    name, icon = name or "?", icon or QUESTION
    self.enemyIconPath = icon
    self.enemyIcon.tex:SetTexture(icon)
    self.bossName:SetText(name)

    local my = e.mythic                              -- V5 : course mythique en cours (nil sinon)
    self.inMythic = my ~= nil

    -- en-tête : zone + progression des mobs, ou bandeau du donjon mythique + affixes
    if my then
        local done, tot = my.mobsDone or 0, my.mobsTotal or (Data.MYTHIC and Data.MYTHIC.mobs) or 40
        local dn = (my.dungeon and my.dungeon.name) or L["Donjon mythique"]
        self.zoneText:SetText(string.format("%s%s +%s|r  %s", hex(C.gold), dn, tostring(my.key or "?"),
            isBoss and (hex(C.red) .. "BOSS|r") or (math.min(done, tot) .. " / " .. tot)))
        self.zoneCount:Hide()
        self.zoneBar:SetProgress(isBoss and 1 or (tot > 0 and done / tot or 0))
        SetBarColor(self.zoneBar, isBoss and "red" or "accent")
        local affixes = my.affixes or {}
        for i, a in ipairs(self.affixIcons) do
            local def = affixes[i]
            a.def = def
            if def then
                a.tex:SetTexture(def.icon or QUESTION)
                a:Show()
            else
                a:Hide()
            end
        end
    else
        for _, a in ipairs(self.affixIcons) do a.def = nil; a:Hide() end
        if not self.bossMsg:IsShown() then self.zoneCount:Show() end
        local zt = L["Zone %d"]:format(e.zone or 1)
        if e.zoneName then zt = zt .. "  ·  " .. e.zoneName end
        if e.tier and e.tier > 0 then zt = zt .. "  " .. hex(C.accent) .. L["(palier %d)"]:format(e.tier + 1) .. "|r" end
        self.zoneText:SetText(zt)
        local size = e.zoneSize or Data.ZONE_SIZE or 100
        local kills = math.min(e.mobKills or 0, size)
        if isBoss then
            self.zoneCount:SetText(hex(C.red) .. "BOSS|r")
            self.zoneBar:SetProgress(1)
            SetBarColor(self.zoneBar, "red")
        else
            self.zoneCount:SetText(kills .. " / " .. size)
            self.zoneBar:SetProgress(size > 0 and kills / size or 0)
            SetBarColor(self.zoneBar, kills >= size and "gold" or "accent")
        end
    end

    -- sous-titre et PV
    if my then
        self.bossTier:SetText(isBoss
            and L["%sBOSS|r  ·  Mythique +%s"]:format(hex(C.red), tostring(my.key or "?"))
            or L["%sMythique +%s|r%s"]:format(hex(C.accent), tostring(my.key or "?"),
                e.level and L["  ·  niveau %s"]:format(Num(e.level)) or ""))
    elseif isBoss then
        local kb = (db.bossKills or 0) * (Data.BOSS_KILL_BONUS or 0) * 100
        self.bossTier:SetText(L["%sBOSS|r  ·  butin %s%s po|r  ·  vaincus %d (+%d %%)"]:format(
            hex(C.red), hex(C.gold), Num(e.reward or 0), db.bossKills or 0, math.floor(kb + 0.5)))
    else
        self.bossTier:SetText(L["Niveau %s"]:format(Num(e.level or 0)))
    end
    local maxHP = e.maxHP or 0
    local hp = e.hp or maxHP
    if hp > maxHP then hp = maxHP end
    if hp < 0 then hp = 0 end
    self.hpBar:SetProgress(maxHP > 0 and hp / maxHP or 0)
    self.hpBar.text:SetText(Num(hp) .. " / " .. Num(maxHP))

    -- halo et bordure rouges en boss (bordure réappliquée à chaque fois : le skin la remet à zéro)
    local p = self.bossCard
    if isBoss then
        p:SetBorderColor(C.red[1], C.red[2], C.red[3], 0.8)
        if not self.bossGlow:IsShown() then
            self.bossGlow:Show()
            self.bossGlow.ag:Play()
        end
    else
        p:ResetBorder()
        if self.bossGlow:IsShown() then
            self.bossGlow.ag:Stop()
            self.bossGlow:Hide()
        end
    end

    -- chrono (le texte et la barre sont animés par OnUpdate)
    local timer = self.timerBar
    if my and my.ends then
        -- chrono mythique global, avec les seuils +3 / +2 (fin en ≤ ratio du chrono → +levels)
        timer.ends = my.ends
        timer.total = my.timer or (Data.MYTHIC and Data.MYTHIC.timer) or 180
        local marks = {}
        local up = (Data.MYTHIC and Data.MYTHIC.upgrade) or { { ratio = 0.6, levels = 3 }, { ratio = 0.8, levels = 2 } }
        for _, u in ipairs(up) do
            if u.ratio and u.ratio < 1 and #marks < 2 then
                marks[#marks + 1] = { pos = 1 - u.ratio, label = "+" .. tostring(u.levels or "?") }
            end
        end
        table.sort(marks, function(a, b) return a.pos > b.pos end)
        timer.marks = marks
        self:LayoutMythicMarks()
        timer:Show()
    elseif isBoss and e.bossEnds then
        timer.marks = nil
        self:LayoutMythicMarks()
        timer.ends = e.bossEnds
        timer.total = (ns.Econ.BossTimer and ns.Econ.BossTimer(db, Eff())) or (Data.BOSS_FIGHT and Data.BOSS_FIGHT.timer) or 30
        timer:Show()
    elseif timer:IsShown() then
        timer.ends = nil
        timer.marks = nil
        self:LayoutMythicMarks()
        timer:Hide()
    end

    -- bouton « Défier le boss » (pas en mythique)
    local ch = self.challengeBtn
    if not isBoss and not my and e.canChallenge then
        if not ch:IsShown() then
            ch:Show()
            ch.glow:Show()
            ch.glow.ag:Play()
        end
    elseif ch:IsShown() then
        ch.glow.ag:Stop()
        ch.glow:Hide()
        ch:Hide()
    end

    -- 0.9 : garnison bloquée
    local block = ch:IsShown() and ns.F.GetBlockInfo and ns.F:GetBlockInfo() or nil
    self.whyRow.info = block
    if block then
        self.whyRow.text:SetText(L["Garnison bloquée : %s dégâts sur %s (%d %%)"]:format(Num(block.have), Num(block.need), block.pct))
    end
    self.whyRow:SetShown(block ~= nil)

    -- ligne d'info (mobs) : sous la barre de PV ; masquée pendant un boss ou quand « Défier » s'affiche
    local total = (db.counters and db.counters.mobKills) or 0
    self.bossInfo:SetText(L["%s+%s po|r par mob  ·  Mobs tués : %s"]:format(
        hex(C.gold), Num(e.reward or 0), Num(total)))
    self.bossInfo:SetShown(not isBoss and not my and not ch:IsShown())

    -- V6 : pendant un boss, fenêtre de boss 3D ; le bouton de clic principal est verrouillé
    local b = self.clickBtn
    if b and (b.bossLock or false) ~= isBoss then
        b.bossLock = isBoss
        b:ApplyIcon()
        if self.halo then
            if isBoss then self.halo.ag:Stop(); self.halo:SetAlpha(0.15)
            elseif not b.empty then self.halo:SetAlpha(1); self.halo.ag:Play() end
        end
    end
    if isBoss then
        self.clickText:SetText(L["Vise les points"])
        self.clickDmg:SetText(L["faibles !"])
        self:OpenBossFrame(e)
        self:RefreshBossFrame(e)
    else
        self:CloseBossFrame()
    end

    -- hauteur de la zone de jeu : la carte grandit pendant un boss ou une course mythique (chrono + incantation)
    local playH = (isBoss or my or block) and PLAY_BOSS or PLAY_MOB
    if self.playH ~= playH then
        self.playH = playH
        self:Relayout()
    end
end

-- repères +3 / +2 sur la barre de chrono mythique (repositionnés si la largeur change)
function UI:LayoutMythicMarks()
    local t = self.timerBar
    if not t or not t.markTex then return end
    local w = (t:GetWidth() or 0) - 2
    for i = 1, 2 do
        local m = t.marks and t.marks[i]
        local tex, lab = t.markTex[i], t.markText[i]
        if m and w > 0 then
            local x = 1 + w * m.pos
            tex:ClearAllPoints()
            tex:SetPoint("TOP", t, "TOPLEFT", x, -1)
            tex:SetPoint("BOTTOM", t, "BOTTOMLEFT", x, 1)
            lab:SetText(m.label)
            lab:ClearAllPoints()
            lab:SetPoint("RIGHT", tex, "LEFT", -1, 0)
            tex:Show()
            lab:Show()
        else
            tex:Hide()
            lab:Hide()
        end
    end
end

-- Kill de mob(s) : l'ancien ennemi glisse et s'efface, le nouveau apparaît ; pop d'or discret groupé
local mobAccCount, mobAccGold, lastMobPop, mobFlushPending = 0, 0, 0, false

local function FlushMobPop()
    local self = UI
    if mobAccGold > 0 and FloatsEnabled() and self.enemyIcon and self.frame and self.frame:IsShown() then
        local fr = PickFloat(false)
        if fr then
            local txt = "+" .. L["%s po"]:format(Num(mobAccGold))
            if mobAccCount > 1 then txt = txt .. "  (×" .. mobAccCount .. ")" end
            PlayFloat(fr, txt, 12, "", C.goldSoft, 0.85, self.enemyIcon, "TOP", math.random(-10, 10), 2, 22, 0.9)
        end
    end
    mobAccCount, mobAccGold, lastMobPop = 0, 0, GetTime()
end

function UI:MobKilledFX(count, gold)
    if not self.enemyIcon then return end
    local g = self.ghost
    if self.enemyIconPath then g.tex:SetTexture(self.enemyIconPath) end
    g.ag:Stop()
    g:SetAlpha(1)
    g:Show()
    g.ag:Play()
    self.enemyIcon.pop:Stop()
    self.enemyIcon.pop:Play()
    -- au plus ~2 pops d'or par seconde, le reste est cumulé
    mobAccCount = mobAccCount + (count or 0)
    mobAccGold = mobAccGold + (gold or 0)
    local wait = 0.5 - (GetTime() - lastMobPop)
    if wait <= 0 then
        FlushMobPop()
    elseif not mobFlushPending then
        mobFlushPending = true
        C_Timer.After(wait, function()
            mobFlushPending = false
            FlushMobPop()
        end)
    end
end

---------------------------------------------------------------------------
-- Ressource de clic (V4) : barre, bouton grisé, refus, critique
---------------------------------------------------------------------------
-- barre de ressource + état du bouton ; masquée tant que F:GetResource() n'existe pas
function UI:RefreshResource()
    local bar, b = self.resBar, self.clickBtn
    if not bar or not b then return end
    local r = ns.F and ns.F.GetResource and ns.F:GetResource()
    if not r or not r.max or r.max <= 0 then
        bar:Hide()
        if b.empty then b.empty = false; b:ApplyIcon() end
        return
    end
    bar:Show()
    local cur, max = r.cur or 0, r.max
    bar:SetProgress(cur / max)
    -- épuisement (champs absents si Core n'est pas à jour : jamais épuisé)
    local now = GetTime()
    -- l'échéance fait foi quand elle est fournie (évite un rebond le temps que Core remette le drapeau à faux)
    local exhausted
    if r.exhaustedUntil then exhausted = r.exhaustedUntil > now else exhausted = r.exhausted and true or false end
    if exhausted then
        self:StartExhaust(r.exhaustedUntil)
    elseif bar.exhaust:IsShown() then
        self:EndExhaust(true)
    end
    if not bar.exhaust:IsShown() then
        local col = r.color or { 0.20, 0.45, 1.00 }
        local cr, cg, cb = col[1] or col.r or 0.2, col[2] or col.g or 0.45, col[3] or col.b or 1
        if bar.cr ~= cr or bar.cg ~= cg or bar.cb ~= cb then
            bar.cr, bar.cg, bar.cb = cr, cg, cb
            bar:SetColorKey({ cr, cg, cb })
        end
        local nums = Num(math.floor(cur)) .. " / " .. Num(max)
        bar.text:SetText((r.name or "") .. "  " .. nums)
        if (bar.text:GetStringWidth() or 0) > (bar:GetWidth() or 0) - 4 then bar.text:SetText(nums) end
    end
    -- petit éclat quand elle redevient pleine
    local isFull = cur >= max - 0.001
    if isFull and bar.wasFull == false then
        bar.full:Show()
        bar.fullAg:Stop()
        bar.fullAg:Play()
    end
    bar.wasFull = isFull
    -- bouton grisé et désaturé s'il ne reste pas de quoi payer un clic ; le halo s'éteint
    local empty = cur < (r.cost or 0)
    if empty ~= (b.empty or false) then
        b.empty = empty
        b:ApplyIcon()
        if self.halo then
            if empty then
                self.halo.ag:Stop()
                self.halo:SetAlpha(0.15)
            else
                self.halo:SetAlpha(1)
                if self.frame and self.frame:IsShown() then self.halo.ag:Play() end
            end
        end
    end
end

-- Collections (V5) : définition d'un élément (kind = "mount" | "pet" | "title")
local function FindCollection(kind, id)
    if not id then return nil end
    local cols = ns.Data and ns.Data.COLLECTIONS
    local list = cols and cols[kind .. "s"]
    for _, d in ipairs(list or {}) do
        if d.id == id then return d end
    end
end

local function PlayerName() return (UnitName and UnitName("player")) or "" end

-- nom affiché d'un titre (« %s le Maître-forge » -> « Blaeste le Maître-forge »)
local function TitleName(def)
    local n = def and def.name or "?"
    return (n:gsub("%%s", PlayerName()))
end

-- éléments actifs d'un type, en liste : F:GetActive(kind) (V7), sinon db.active[kind] (liste, ou ancien id simple)
local function ActiveList(kind)
    if ns.F and ns.F.GetActive then
        local ok, list = pcall(ns.F.GetActive, ns.F, kind)
        if ok and type(list) == "table" then return list end
        if ok and list ~= nil then return { list } end
    end
    local db = DB()
    local v = db and db.active and db.active[kind]
    if type(v) == "table" then return v end
    if v ~= nil then return { v } end
    return {}
end

-- sous-titre (titre actif ou nom du perso · faction), mascotte et monture actives
function UI:RefreshIdentity()
    if not self.subtitle then return end
    self:RefreshNG()
    local skin = self.skin or {}
    local who = (ns.F and ns.F.GetTitleText and ns.F:GetTitleText()) or PlayerName()
    local where = (skin.faction == "Alliance" and "Alliance") or (skin.faction == "Horde" and "Horde") or L["Garnison"]
    self.subtitle:SetText((who ~= "" and (who .. "  ·  ") or "") .. where)
    local info = ns.F and ns.F.GetTitleInfo and ns.F:GetTitleInfo()
    if self.titleGlow then self.titleGlow:SetShown(info and info.style == "glow" or false) end
    -- mascottes et montures actives (listes en V7)
    for i, pet in ipairs(self.petIcons or {}) do
        local pd = FindCollection("pet", ActiveList("pet")[i])
        pet.def = pd
        if pd then
            pet.tex:SetTexture(pd.icon or QUESTION)
            pet:Show()
            pet.wig:Play()
        else
            pet.wig:Stop()
            pet:Hide()
        end
    end
    for i, mount in ipairs(self.mountIcons or {}) do
        local md = FindCollection("mount", ActiveList("mount")[i])
        mount.def = md
        if md then
            mount.tex:SetTexture(md.icon or QUESTION)
            mount:Show()
        else
            mount.pulse:Stop()
            mount.glow:Hide()
            mount.boosting = nil
            mount:Hide()
        end
    end
end

-- difficulté NG+ (V7) : F:GetNG() ; repli d'après la SPEC (prestiges − ngBaseAtAscension, PV × NG.hpMult^niveau)
local NG_COLORS = {
    [0] = { 0.60, 0.60, 0.60 }, { 0.12, 1, 0 }, { 0.25, 0.60, 1 }, { 0.70, 0.30, 1 }, { 1, 0.5, 0 },
}
local NG_RED = { 1, 0.15, 0.15 }

function UI:GetNGInfo()
    local info = ns.F and ns.F.GetNG and ns.F:GetNG()
    if type(info) ~= "table" then
        local db = DB()
        local lvl = db and math.max(0, (db.prestiges or 0) - (db.ngBaseAtAscension or 0)) or 0
        local NG = (ns.Data and ns.Data.NG) or {}
        info = { level = lvl, hpMult = (NG.hpMult or 1) ^ lvl, mythicMult = (NG.mythicHpMult or 1) ^ lvl }
    end
    info.level = tonumber(info.level) or 0
    return info
end

function UI:RefreshNG()
    local b = self.ngBadge
    if not b then return end
    local info = self:GetNGInfo()
    b.info = info
    local lvl = info.level
    if b.level == lvl then return end
    b.level = lvl
    local c = (type(info.color) == "table" and info.color) or NG_COLORS[lvl] or NG_RED
    local r, g, bl = c[1] or c.r or 1, c[2] or c.g or 1, c[3] or c.b or 1
    b.text:SetText(lvl > 0 and ("NG+" .. lvl) or L["Normal"])
    b.text:SetTextColor(math.min(1, r * 0.4 + 0.6), math.min(1, g * 0.4 + 0.6), math.min(1, bl * 0.4 + 0.6))
    b.bg:SetColorTexture(r * 0.45, g * 0.45, bl * 0.45, 0.9)
    b:SetBorderColor(r, g, bl, 1)
    b:SetWidth(math.max(34, (b.text:GetStringWidth() or 30) + 10))
    if lvl >= 5 then b.pulse:Play() else b.pulse:Stop(); b:SetAlpha(1) end
end

-- avatar 3D (V6) : modèle du perso, cadrage portrait
function UI:RefreshAvatar()
    local m = self.avatar
    if not m then return end
    -- anti-flash : invisible pendant le rechargement (SetUnit refait le modèle, ex. en montant ou en changeant
    -- de forme), cadrage appliqué avant et après, puis fondu d'apparition
    m:SetAlpha(0)
    if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 0.85) end
    if m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, 1.1) end
    pcall(m.SetUnit, m, "player")
    if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 0.85) end
    if m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, 1.1) end
    self.avatarToken = (self.avatarToken or 0) + 1
    local token = self.avatarToken
    C_Timer.After(0.25, function()
        if token ~= self.avatarToken then return end
        if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 0.85) end
        if UIFrameFadeIn then pcall(UIFrameFadeIn, m, 0.3, 0, 1) else m:SetAlpha(1) end
    end)
end

-- petite animation de l'avatar (salut, attaque, joie) ; revient au repos à la fin (OnAnimFinished)
function UI:AvatarAnim(id)
    local m = self.avatar
    if m and m.SetAnimation and self.frame and self.frame:IsShown() then pcall(m.SetAnimation, m, id) end
end

-- attaque de l'avatar au clic / au point faible, selon le sort de la spé (`anim`, `visualKit`) ;
-- au plus 1 toutes les 0,35 s (sauf critique), puis retour au repos
local lastAttackAt, dualFlip = 0, false

function UI:AvatarAttack(crit)
    local m = self.avatar
    if not m or not m.SetAnimation or not (self.frame and self.frame:IsShown()) then return end
    local now = GetTime()
    if not crit and now - lastAttackAt < 0.35 then return end
    lastAttackAt = now
    local spell = self.clickBtn and self.clickBtn.spell
    local kind = spell and spell.anim
    if not ATTACK_ANIMS[kind or ""] then
        local skin = ns.F and ns.F.GetSkin and ns.F:GetSkin()
        local class = skin and skin.class
        kind = (class == "HUNTER" and "ranged") or (MANA_CLASSES[class or ""] and "cast") or "melee1h"
    end
    local list = (crit and CRIT_ANIMS[kind]) or ATTACK_ANIMS[kind]
    if kind == "dual" and not crit then
        dualFlip = not dualFlip
        if dualFlip then list = { 87, 17 } end       -- AttackOff (main gauche), une frappe sur deux
    end
    local id
    for _, a in ipairs(list) do
        if not m.HasAnimation then id = a break end
        local ok, has = pcall(m.HasAnimation, m, a)
        if ok and has then id = a break end
    end
    pcall(m.SetAnimation, m, id or ANIM.attack)
    -- effet visuel du sort sur l'avatar (protégé)
    local kit = spell and spell.visualKit
    if kit then
        if m.ApplySpellVisualKit then
            pcall(m.ApplySpellVisualKit, m, kit, true)
        elseif m.SetSpellVisualKit then
            pcall(m.SetSpellVisualKit, m, kit)
        end
    end
    -- retour au repos même si OnAnimFinished ne se déclenche pas
    self.attackToken = now
    C_Timer.After(1.2, function()
        if self.attackToken ~= now then return end
        pcall(m.SetAnimation, m, ANIM.stand)
        if kit and not m.ApplySpellVisualKit and m.SetSpellVisualKit then pcall(m.SetSpellVisualKit, m, 0) end
    end)
end

-- la monture active s'illumine pendant un bonus griffon / monture
function UI:RefreshMountGlow(active)
    local boosting = active and (active.taxi or active.mount) and true or false
    for _, mount in ipairs(self.mountIcons or {}) do
        if mount:IsShown() and boosting ~= mount.boosting then
            mount.boosting = boosting
            mount.glow:SetShown(boosting)
            if boosting then mount.pulse:Play() else mount.pulse:Stop() end
        end
    end
end

---------------------------------------------------------------------------
-- Sélecteur de titre (V6) : popup maison, titres possédés triés par rareté, verrouillés grisés
---------------------------------------------------------------------------
local RARITY_RGB = { { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }

local function TitleColor(def)
    if def and type(def.color) == "table" then
        return def.color[1] or def.color.r or 1, def.color[2] or def.color.g or 1, def.color[3] or def.color.b or 1
    end
    local r = def and def.rarity or 1
    if ns.Loot and ns.Loot.RarityColor and r >= 2 then
        local a, b, c = ns.Loot.RarityColor(r)
        if a then return a, b, c end
    end
    local t = RARITY_RGB[r] or RARITY_RGB[1]
    return t[1], t[2], t[3]
end

-- condition de déblocage lisible (source des collections, SPEC_V5 §4.4)
local function SourceText(def)
    if def.sourceText then return def.sourceText end
    local s = def.source or {}
    local t = s.type
    if t == "zone" then return L["Atteindre la zone %s"]:format(tostring(s.zone or "?"))
    elseif t == "prestige" then return L["%s Faveur(s) des Titans"]:format(tostring(s.count or "?"))
    elseif t == "ascension" then return L["%s Ascension(s)"]:format(tostring(s.count or "?"))
    elseif t == "mythic" then return L["Clé mythique +%s dans les temps"]:format(tostring(s.level or "?"))
    elseif t == "paragon" then return L["%s rangs de Parangon"]:format(tostring(s.ranks or "?"))
    elseif t == "achievement" then
        local ad = ns.Econ and ns.Econ.AchievementDef and ns.Econ.AchievementDef(s.id)
        return L["Haut fait : %s"]:format((ad and ad.name) or tostring(s.id or "?"))
    elseif t == "rare" then return L["Attraper un rare (%d %%)"]:format(math.floor((s.chance or 0) * 100 + 0.5))
    elseif t == "boss" then return L["Butin de boss (%d %%)"]:format(math.floor((s.chance or 0) * 100 + 0.5))
    elseif t and s.value then return tostring(t) .. " : " .. Num(s.value)
    end
    return def.desc or L["Condition inconnue"]
end

function UI:BuildTitlePicker()
    local f = self.frame
    local p = Card(f)
    p:SetSize(250, 230)
    p:SetFrameLevel(f:GetFrameLevel() + 85)
    p:SetPoint("TOPLEFT", self.subtitle, "BOTTOMLEFT", -4, -8)
    p:EnableMouse(true)
    p:Hide()
    local title = Section(p, L["TITRES"])
    title:SetPoint("TOPLEFT", 10, -8)
    local x = CreateFrame("Button", nil, p)
    x:SetSize(16, 16)
    x:SetPoint("TOPRIGHT", -5, -5)
    local xt = Text(x, 12, "muted")
    xt:SetPoint("CENTER")
    xt:SetText("X")
    x:SetScript("OnClick", function() p:Hide() end)
    local holder = CreateFrame("Frame", nil, p)
    holder:SetPoint("TOPLEFT", 6, -24)
    holder:SetPoint("BOTTOMRIGHT", -6, 6)
    holder:SetSize(238, 200)
    p.scroll, p.content = Scroll(holder)
    p.content:SetWidth(232)
    p.rows = {}
    self.titlePicker = p
    return p
end

local function TitleRow(p, i)
    local r = p.rows[i]
    if r then return r end
    r = CreateFrame("Button", nil, p.content)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", p.content, "TOPLEFT", 0, -(i - 1) * 19)
    r:SetPoint("TOPRIGHT", p.content, "TOPRIGHT", 0, -(i - 1) * 19)
    r.mark = r:CreateTexture(nil, "ARTWORK")
    r.mark:SetPoint("TOPLEFT"); r.mark:SetPoint("BOTTOMLEFT"); r.mark:SetWidth(3)
    r.mark:SetColorTexture(1, 0.82, 0.1, 1)
    r.text = Text(r, 11, { 1, 1, 1 })
    r.text:SetPoint("LEFT", 8, 0)
    r.text:SetPoint("RIGHT", r, "RIGHT", -96, 0)
    r.cond = Text(r, 9, "muted")
    r.cond:SetPoint("RIGHT", -2, 0)
    r.cond:SetWidth(92)
    r.cond:SetJustifyH("RIGHT")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.07)
    r:SetScript("OnClick", function(s)
        if s.locked then return end
        if ns.F.SetActive then ns.F:SetActive("title", s.titleId) end
        p:Hide()
    end)
    r:SetScript("OnEnter", function(s)
        if s.locked and s.def then
            Tooltip(s, { TitleName(s.def), { L["Verrouillé : %s"]:format(SourceText(s.def)), 1, 0.4, 0.35 } })
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.rows[i] = r
    return r
end

function UI:RefreshTitlePicker()
    local p = self.titlePicker
    if not p then return end
    local db = DB()
    local owned = (db and db.collection and db.collection.titles) or {}
    local active = db and db.active and db.active.title
    local list = (ns.Data and ns.Data.COLLECTIONS and ns.Data.COLLECTIONS.titles) or {}
    local have, locked = {}, {}
    for _, d in ipairs(list) do
        if owned[d.id] then have[#have + 1] = d else locked[#locked + 1] = d end
    end
    local function byRarity(a, b)
        local ra, rb = a.rarity or 1, b.rarity or 1
        if ra ~= rb then return ra > rb end
        return TitleName(a) < TitleName(b)
    end
    table.sort(have, byRarity)
    table.sort(locked, function(a, b)
        local ra, rb = a.rarity or 1, b.rarity or 1
        if ra ~= rb then return ra < rb end
        return TitleName(a) < TitleName(b)
    end)
    local n = 0
    local function Add(def, isLocked, isNone)
        n = n + 1
        local r = TitleRow(p, n)
        r.def, r.locked = def, isLocked
        r.titleId = def and def.id or nil
        r.mark:SetShown((isNone and not active) or (def and def.id == active) or false)
        if isNone then
            r.text:SetText(L["Aucun titre"])
            r.text:SetTextColor(0.75, 0.75, 0.75)
            r.cond:SetText("")
        elseif isLocked then
            r.text:SetText(TitleName(def))
            r.text:SetTextColor(0.45, 0.45, 0.45)
            r.cond:SetText(SourceText(def))
        else
            r.text:SetText(TitleName(def))
            r.text:SetTextColor(TitleColor(def))
            r.cond:SetText(def.style == "glow" and "brille" or "")
        end
        r:SetAlpha(isLocked and 0.8 or 1)
        r:Show()
    end
    Add(nil, false, true)
    for _, d in ipairs(have) do Add(d, false) end
    for _, d in ipairs(locked) do Add(d, true) end
    for i = n + 1, #p.rows do p.rows[i]:Hide() end
    p.content:SetHeight(math.max(1, n * 19))
end

function UI:OpenTitlePicker()
    if not self.frame then return end
    local p = self.titlePicker or self:BuildTitlePicker()
    if p:IsShown() then p:Hide() return end
    self:RefreshTitlePicker()
    p:Show()
end

-- (V7 : l'icône vient d'abord du sort de la spé / de la classe, voir UI:GetClickSpell ci-dessous)
-- Sort du bouton de clic : sort principal de la spé (Data.SPEC_SPELLS[specID]), sinon de la classe
-- (Data.CLASS_SPELLS[classFile]). Entrée = id de sort, ou { spellId=, name=, icon= }. Tout est protégé :
-- le client peut ne pas avoir de spés. Renvoie { id, name, icon } ou nil.
local function SpellEntry(e)
    if type(e) == "number" then return { id = e } end
    if type(e) == "table" then
        return { id = e.spellId or e.id or e.spell, name = e.name, icon = e.icon, anim = e.anim, visualKit = e.visualKit }
    end
    return nil
end

-- V8.3 : id de la spécialisation active. Essaie C_SpecializationInfo (Retail récent), puis les anciennes
-- fonctions globales (Forever, anciens clients) ; nil si aucune ne répond (l'appelant prend l'icône de classe).
local function CurrentSpecID()
    local CSI = C_SpecializationInfo
    local pairsToTry = {
        { CSI and CSI.GetSpecialization, CSI and CSI.GetSpecializationInfo },
        { GetSpecialization, GetSpecializationInfo },
    }
    for _, p in ipairs(pairsToTry) do
        local getIdx, getInfo = p[1], p[2]
        if getIdx and getInfo then
            local ok, specID = pcall(function()
                local idx = getIdx()
                if type(idx) ~= "number" or (issecretvalue and issecretvalue(idx)) then return nil end
                local id = getInfo(idx)
                if type(id) ~= "number" or (issecretvalue and issecretvalue(id)) then return nil end
                return id
            end)
            if ok and specID then return specID end
        end
    end
    return nil
end

function UI:GetClickSpell()
    local Data = ns.Data or {}
    local entry
    if type(Data.SPEC_SPELLS) == "table" then
        local specID = CurrentSpecID()
        if specID then entry = SpellEntry(Data.SPEC_SPELLS[specID]) end
    end
    if not entry and type(Data.CLASS_SPELLS) == "table" then
        local skin = ns.F and ns.F.GetSkin and ns.F:GetSkin()
        local class = skin and skin.class
        if not class and UnitClass then
            local _, cf = UnitClass("player")
            class = cf
        end
        entry = class and SpellEntry(Data.CLASS_SPELLS[class])
    end
    if not entry then return nil end
    if entry.id then
        if C_Spell and C_Spell.GetSpellTexture then
            local ok, tex = pcall(C_Spell.GetSpellTexture, entry.id)
            if ok and tex then entry.icon = tex end
        elseif GetSpellTexture then
            local ok, tex = pcall(GetSpellTexture, entry.id)
            if ok and tex then entry.icon = tex end
        end
        if C_Spell and C_Spell.GetSpellName then
            local ok, n = pcall(C_Spell.GetSpellName, entry.id)
            if ok and n then entry.name = n end
        elseif GetSpellInfo then
            local ok, n = pcall(GetSpellInfo, entry.id)
            if ok and type(n) == "string" then entry.name = n end
        end
    end
    -- (même sans icône, l'entrée sert pour le nom et l'animation de l'avatar)
    return entry
end

-- icône du bouton de clic : sort de la spé / de la classe, sinon l'arme équipée, sinon l'arme de classe ou le marteau ;
-- le cadre garde la couleur de rareté de l'arme équipée
function UI:RefreshClickIcon()
    local b = self.clickBtn
    if not b or not b.icon then return end
    local db = DB()
    local item = db and db.equipped and db.equipped.weapon
    local path, r, g, bl
    if type(item) == "table" and item.rarity and ns.Loot and ns.Loot.RarityColor then
        r, g, bl = ns.Loot.RarityColor(item.rarity)
    end
    local spell = self:GetClickSpell()
    b.spell = spell
    if spell and spell.icon then
        path = spell.icon
    elseif type(item) == "table" and item.icon then
        path = item.icon
    else
        local skin = ns.F and ns.F.GetSkin and ns.F:GetSkin()
        path = CLASS_WEAPON[(skin and skin.class) or ""] or CLICK_ICON
    end
    if b.iconPath ~= path then
        b.iconPath = path
        b.icon:SetTexture(path)
        b.icon:SetTexCoord(TC1, TC2, TC1, TC2)
    end
    -- bordure : rareté de l'arme équipée, sinon l'or habituel
    if r then
        b:SetBorderColor(r, g, bl, 1)
    else
        b:SetBorderColor(C.gold[1], C.gold[2], C.gold[3], 0.9)
    end
end

-- Épuisement (V4.2) : barre rouge sombre qui clignote, compte à rebours ; untilT = GetTime() de fin (ou nil)
function UI:StartExhaust(untilT)
    local bar = self.resBar
    if not bar then return end
    local ex = bar.exhaust
    if untilT then ex.untilT = untilT end
    if ex:IsShown() then return end
    ex:Show()
    ex.ag:Play()
    bar:SetColorKey({ 0.38, 0.10, 0.10 })
    bar.cr = nil                                     -- la couleur de la classe sera réappliquée à la fin
end

function UI:EndExhaust(fromRefresh)
    local bar = self.resBar
    if not bar or not bar.exhaust:IsShown() then return end
    local ex = bar.exhaust
    ex.ag:Stop()
    ex:Hide()
    ex.untilT = nil
    if not fromRefresh then self:RefreshResource() end
end

-- « Pas assez de rage » / « Pas assez d'énergie » (élision devant une voyelle)
local function NotEnough(name)
    local n = name or L["ressource"]
    if n:sub(1, 2) == "\195\137" then n = "\195\169" .. n:sub(3) end          -- É -> é
    n = n:sub(1, 1):lower() .. n:sub(2)
    local vowel = n:match("^[aeiouyh]") or n:sub(1, 2) == "\195\169"
    return (vowel and L["Pas assez d'%s"] or L["Pas assez de %s"]):format(n)   -- EN : « Not enough %s » (les deux)
end

local lastRefusedText = 0
-- clic refusé faute de ressource : tremblement + texte gris (au plus un texte toutes les 0,5 s)
function UI:ClickRefused()
    local b = self.clickBtn
    if not b then return end
    b.shake:Stop()
    b.shake:Play()
    local now = GetTime()
    if now - lastRefusedText < 0.5 then return end
    lastRefusedText = now
    local r = ns.F.GetResource and ns.F:GetResource()
    self:FloatText(NotEnough(r and r.name), { 0.62, 0.62, 0.62 }, 11, b, "CENTER", 30, 4)
end

-- V6 : pendant un boss, le bouton principal n'inflige rien -> « Vise les points faibles ! »
function UI:ClickBossLocked()
    local b = self.clickBtn
    if not b then return end
    b.shake:Stop()
    b.shake:Play()
    local now = GetTime()
    if now - lastRefusedText < 0.5 then return end
    lastRefusedText = now
    self:FloatText(L["Vise les points faibles !"], { 1, 0.82, 0.3 }, 11, b, "CENTER", 34, 4)
    if self.bossFrame and not self.bossFrame:IsShown() then self:RequestRefresh() end
end

-- critique au clic : gros pop doré (le pop normal du clic est alors sauté)
function UI:ClickCrit(value, critMult)
    self.lastCritAt = GetTime()
    if not self.clickBtn then return end
    local m = (critMult and critMult ~= 2) and (" ×" .. Mult(critMult)) or ""
    self:FloatText(L["CRITIQUE%s ! +%s"]:format(m, Num(value or 0)), { 1, 0.78, 0.10 }, 17, self.clickBtn, "CENTER", 40, 6)
end

---------------------------------------------------------------------------
-- Fenêtre de boss (V6) : modèle 3D + points faibles, seul moyen de tuer le boss
---------------------------------------------------------------------------
local BF_W, BF_H, BF_MODEL_H = 300, 312, 196
local SPOT_POOL, BF_POP_POOL = 8, 8

local function SpotsCfg() return (ns.Data and ns.Data.BOSS_SPOTS) or {} end

-- un point faible (créé une fois, dans le pool) : cible rouge (ou dorée) qui pulse et rétrécit
local function NewBossSpot(layer)
    local s = CreateFrame("Button", nil, layer)
    s:SetSize(34, 34)
    s:SetFrameLevel(layer:GetFrameLevel() + 2)
    s.fill = s:CreateTexture(nil, "BACKGROUND")
    s.fill:SetPoint("TOPLEFT", 3, -3)
    s.fill:SetPoint("BOTTOMRIGHT", -3, 3)
    Border(s, { 1, 0.25, 0.2, 1 })
    local inner = CreateFrame("Frame", nil, s)
    inner:SetPoint("TOPLEFT", 5, -5)
    inner:SetPoint("BOTTOMRIGHT", -5, 5)
    Border(inner, { 1, 0.85, 0.3, 0.9 })
    s.inner = inner
    s.dot = s:CreateTexture(nil, "OVERLAY")
    s.dot:SetSize(6, 6)
    s.dot:SetPoint("CENTER")
    s.pulse = Pulse(s, 0.7, 1, nil, 0.28)
    local fade = s:CreateAnimationGroup()
    local fa = fade:CreateAnimation("Alpha")
    fa:SetFromAlpha(1)
    fa:SetToAlpha(0)
    fa:SetDuration(0.18)
    fade:SetScript("OnFinished", function() s:Hide(); s:SetAlpha(1) end)
    s.fade = fade
    function s:SetGolden(g)
        if g then
            self.fill:SetColorTexture(1, 0.82, 0.1, 0.45)
            self:SetBorderColor(1, 0.9, 0.3, 1)
            self.inner:SetBorderColor(1, 1, 0.7, 1)
            self.dot:SetColorTexture(1, 1, 0.8, 1)
        else
            self.fill:SetColorTexture(1, 0.2, 0.15, 0.3)
            self:SetBorderColor(1, 0.25, 0.2, 1)
            self.inner:SetBorderColor(1, 0.85, 0.3, 0.9)
            self.dot:SetColorTexture(1, 0.95, 0.6, 1)
        end
    end
    s:RegisterForClicks("LeftButtonDown")          -- réactif : compte dès l'appui
    s:SetScript("OnClick", function(btn) UI:HitBossSpot(btn) end)
    s:Hide()
    return s
end

local function SaveBossPoint(bf)
    local db = DB()
    local p, _, rp, x, y = bf:GetPoint()
    if db and p then db.settings.bossPoint = { p, rp, x, y } end
end

function UI:BuildBossFrame()
    if self.bossFrame then return self.bossFrame end
    local db = DB()
    if not db then return nil end
    local bf = CreateFrame("Frame", "FlyAndForgeBossFrame", UIParent)
    bf:SetSize(BF_W, BF_H)
    bf:SetFrameStrata("HIGH")
    bf:SetToplevel(true)
    bf:SetMovable(true)
    bf:EnableMouse(true)
    bf:SetClampedToScreen(true)
    if bf.SetDontSavePosition then bf:SetDontSavePosition(true) end
    local pt = db.settings.bossPoint
    if type(pt) == "table" and pt[1] then
        bf:SetPoint(pt[1], UIParent, pt[2] or pt[1], pt[3] or 0, pt[4] or 0)
    elseif self.frame then
        bf:SetPoint("TOPLEFT", self.frame, "TOPRIGHT", 16, 0)
    else
        bf:SetPoint("CENTER", 220, 0)
    end
    bf:SetScale(db.settings.scale or 1)

    -- habillage selon le style (comme la fenêtre principale)
    bf.bg = bf:CreateTexture(nil, "BACKGROUND")
    bf.bg:SetAllPoints()
    local wowOk = false
    if IsWow() and bf.bg:SetTexture(DIALOG_BG, "REPEAT", "REPEAT") ~= false then
        if bf.bg.SetHorizTile then bf.bg:SetHorizTile(true); bf.bg:SetVertTile(true) end
        local ok, bd = pcall(CreateFrame, "Frame", nil, bf, "BackdropTemplate")
        if ok and bd and bd.SetBackdrop and pcall(bd.SetBackdrop, bd, { edgeFile = DIALOG_BORDER, edgeSize = 24 }) then
            bd:SetPoint("TOPLEFT", -7, 7)
            bd:SetPoint("BOTTOMRIGHT", 7, -7)
            bd:SetFrameLevel(bf:GetFrameLevel() + 40)
            Themed(function() local t = Tint(); bd:SetBackdropBorderColor(t[1], t[2], t[3], 1) end)
            wowOk = true
        end
    end
    if not wowOk then
        Border(bf, { 0, 0, 0, 1 })
        Themed(function() bf.bg:SetColorTexture(C.bg[1], C.bg[2], C.bg[3], C.bg[4] or 0.97) end)
    end

    -- en-tête : icône, nom, étiquette ; on y glisse la fenêtre
    local head = Card(bf)
    head:SetPoint("TOPLEFT", 6, -6)
    head:SetPoint("TOPRIGHT", -6, -6)
    head:SetHeight(26)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() bf:StartMoving() end)
    head:SetScript("OnDragStop", function() bf:StopMovingOrSizing(); SaveBossPoint(bf) end)
    bf.icon = Icon(head, 20)
    bf.icon:SetPoint("LEFT", 4, 0)
    bf.name = Text(head, 13, "text")
    bf.name:SetPoint("LEFT", bf.icon, "RIGHT", 6, 0)
    bf.name:SetPoint("RIGHT", head, "RIGHT", -72, 0)
    if IsWow() then bf.name:SetFont(FRIZ, 12, "") end
    bf.tag = Text(head, 9, "red")
    bf.tag:SetPoint("RIGHT", -6, 0)
    bf.tag:SetJustifyH("RIGHT")

    -- zone du modèle 3D (repli : grosse icône)
    local area = Card(bf)
    area:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -4)
    area:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -4)
    area:SetHeight(BF_MODEL_H)
    bf.area = area
    if area.SetClipsChildren then pcall(area.SetClipsChildren, area, true) end   -- garde-fou : rien ne déborde
    local okM, model = pcall(CreateFrame, "PlayerModel", nil, area)
    if okM and model and model.ClearModel then
        model:SetPoint("TOPLEFT", 3, -3)
        model:SetPoint("BOTTOMRIGHT", -3, 3)
        -- fin d'animation : au repos, ou pose morte figée (Dead) après la mort
        model:SetScript("OnAnimFinished", function(m) pcall(m.SetAnimation, m, bf.dying and ANIM.dead or ANIM.stand) end)
        bf.model = model
    end
    bf.fallback = area:CreateTexture(nil, "ARTWORK")
    bf.fallback:SetSize(96, 96)
    bf.fallback:SetPoint("CENTER")
    bf.fallback:SetTexCoord(TC1, TC2, TC1, TC2)
    bf.fallback:Hide()
    local hint = Text(area, 9, "muted")
    hint:SetPoint("BOTTOM", 0, 5)
    hint:SetJustifyH("CENTER")
    hint:SetText(L["Clique les points faibles !"])

    -- couche des points faibles, au-dessus du modèle, + pool de points et de pops
    local layer = CreateFrame("Frame", nil, area)
    layer:SetPoint("TOPLEFT", 3, -3)
    layer:SetPoint("BOTTOMRIGHT", -3, 3)
    layer:SetFrameLevel(area:GetFrameLevel() + 20)
    if layer.SetClipsChildren then pcall(layer.SetClipsChildren, layer, true) end
    bf.layer = layer
    bf.spots, bf.spotById = {}, {}
    for i = 1, SPOT_POOL do bf.spots[i] = NewBossSpot(layer) end
    bf.pops = {}
    for i = 1, BF_POP_POOL do bf.pops[i] = NewFloat(layer) end

    -- PV, chrono, ressource, incantation
    local hp = Bar(bf, nil, 14, { 1.0, 0.36, 0.30 })
    hp:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 0, -6)
    hp:SetPoint("RIGHT", bf, "RIGHT", -6, 0)
    hp.text:SetFont(FONT, 10, "OUTLINE")
    bf.hp = hp
    local timer = Bar(bf, nil, 12, "gold")
    timer:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -4)
    timer:SetPoint("RIGHT", bf, "RIGHT", -6, 0)
    timer.text:SetFont(FONT, 9, "OUTLINE")
    if self.timerBar then timer:SetScript("OnUpdate", self.timerBar:GetScript("OnUpdate")) end
    bf.timer = timer
    local res = Bar(bf, nil, 10, { 0.20, 0.45, 1.00 })
    res:SetPoint("TOPLEFT", timer, "BOTTOMLEFT", 0, -4)
    res:SetPoint("RIGHT", bf, "RIGHT", -6, 0)
    res.text:SetFont(FONT, 8, "OUTLINE")
    bf.res = res
    local castRow = CreateFrame("Frame", nil, bf)
    castRow:SetPoint("TOPLEFT", res, "BOTTOMLEFT", 0, -4)
    castRow:SetPoint("RIGHT", bf, "RIGHT", -6, 0)
    castRow:SetHeight(16)
    local inner = CreateFrame("Frame", nil, castRow)
    inner:SetAllPoints()
    inner:Hide()
    local cIcon = Icon(inner, 16)
    cIcon:SetPoint("LEFT")
    local cBar = Bar(inner, nil, 16, ORANGE)
    cBar:SetPoint("LEFT", cIcon, "RIGHT", 3, 0)
    cBar:SetPoint("RIGHT", inner, "RIGHT", -86, 0)
    cBar.text:SetFont(FONT, 9, "OUTLINE")
    local intr = Button(inner, 82, 16, L["Interrompre"], "danger")
    intr:GetFontString():SetFont(BFONT, 10, "")
    intr:SetPoint("RIGHT")
    intr:SetScript("OnClick", function() ns.F:Interrupt() end)
    local idle = Text(castRow, 9, "muted")
    idle:SetPoint("LEFT", 2, 0)
    idle:SetText(L["Aucune incantation en cours"])
    castRow:SetScript("OnUpdate", function()
        local cast = UI.castRow and UI.castRow.cast
        if not cast then
            if inner:IsShown() then inner:Hide(); idle:Show() end
            return
        end
        if not inner:IsShown() then inner:Show(); idle:Hide() end
        cIcon.tex:SetTexture(cast.icon or QUESTION)
        local now = GetTime()
        local start, stop = cast.start or now, cast.endTime or now
        local total = stop - start
        cBar:SetProgress(total > 0 and (now - start) / total or 1)
        cBar.text:SetText((cast.name or L["Incantation"]) .. "  " .. Secs1(math.max(0, stop - now)))
    end)

    -- mort : animation puis fondu et fermeture
    local die = bf:CreateAnimationGroup()
    local da = die:CreateAnimation("Alpha")
    da:SetFromAlpha(1)
    da:SetToAlpha(0)
    da:SetStartDelay(2.6)                            -- mort (~1 s) puis pose morte ~2 s avant le fondu
    da:SetDuration(0.6)
    local function EndDeath()
        bf.dying = false                             -- avant Hide : OnHide ne doit rien refaire
        bf:Hide()
        bf:SetAlpha(1)
        bf.curDef = nil
        bf.fallback:SetDesaturated(false)
        bf.fallback:SetVertexColor(1, 1, 1)
        if bf.fallAg then bf.fallAg:Stop() end
    end
    die:SetScript("OnFinished", EndDeath)
    bf.die = die
    -- masquée en pleine mort (combat, Alt+Z) : OnFinished peut ne jamais venir ; sans cette remise à zéro,
    -- `dying` resterait vrai et la fenêtre de boss ne se rouvrirait plus avant un /reload
    bf:SetScript("OnHide", function()
        if not bf.dying then return end
        die:Stop()
        EndDeath()
    end)
    -- repli icône : elle se grise et tombe en s'effaçant (animation de région, protégée)
    local okF, fall = pcall(bf.fallback.CreateAnimationGroup, bf.fallback)
    if okF and fall then
        local tr = fall:CreateAnimation("Translation")
        tr:SetOffset(0, -40)
        tr:SetDuration(1.0)
        tr:SetSmoothing("IN")
        local fa2 = fall:CreateAnimation("Alpha")
        fa2:SetFromAlpha(1)
        fa2:SetToAlpha(0.25)
        fa2:SetDuration(1.0)
        if fall.SetToFinalAlpha then fall:SetToFinalAlpha(true) end
        bf.fallAg = fall
    end

    -- rotation douce du modèle, durée de vie des points, resynchronisation avec Core
    bf.t, bf.syncT = 0, 0
    bf:SetScript("OnUpdate", function(s, dt)
        dt = dt or 0
        s.t = s.t + dt
        if s.model and s.model:IsShown() and s.model.SetFacing and not s.dying then
            pcall(s.model.SetFacing, s.model, math.sin(s.t * 0.6) * 0.35)
        end
        local now = GetTime()
        for _, sp in ipairs(s.spots) do
            if sp.spot and sp:IsShown() then
                local rem = (sp.expires or now) - now
                if rem <= 0 then
                    UI:ReleaseBossSpot(sp)
                else
                    local k = 0.45 + 0.55 * math.min(1, rem / (sp.duration or 1.1))
                    sp:SetSize(sp.base * k, sp.base * k)
                    -- dérive douce (Lissajous) autour du point d'origine : recalculée à chaque image, sans cumul
                    local t = now - (sp.t0 or now)
                    local x = sp.baseX + sp.ampX * math.sin(sp.fx * t + sp.phx)
                    local y = sp.baseY + sp.ampY * math.sin(sp.fy * t + sp.phy)
                    local half = sp.base * k / 2
                    local lw, lh = s.layer:GetWidth() or 0, s.layer:GetHeight() or 0
                    x = math.max(half, math.min(lw - half, x))           -- reste dans le modèle (zone écrêtée)
                    y = math.min(-half, math.max(-lh + half, y))
                    sp.curX, sp.curY = x, y
                    sp:ClearAllPoints()
                    sp:SetPoint("CENTER", s.layer, "TOPLEFT", x, y)
                end
            end
        end
        s.syncT = s.syncT + dt
        if s.syncT >= 0.25 then
            s.syncT = 0
            local list = ns.F and ns.F.GetBossSpots and ns.F:GetBossSpots()
            for _, spot in ipairs(list or {}) do UI:ShowBossSpot(spot) end
        end
    end)
    bf:Hide()
    self.bossFrame = bf
    return bf
end

-- modèle 3D (V7) : chaque displayId (SetDisplayInfo, vérifié à 0,3 s), puis SetCreature(npcId) jusqu'à
-- 3 essais à 0,6 s (le 1er appel lance souvent la mise en cache de la créature), sinon la grosse icône.
-- bf.modelInfo garde la méthode qui a marché et l'id de fichier (affichés par UI:DebugModel()).
-- onDone(info) facultatif : appelé une fois le résultat connu.
local DISPLAY_CHECK, NPC_RETRY, NPC_TRIES = 0.3, 0.6, 3

local function ModelFileID(m)
    if not m or not m.GetModelFileID then return nil end
    local ok, id = pcall(m.GetModelFileID, m)
    if ok and id and id ~= 0 then return id end
    return nil
end

function UI:LoadBossModel(def, icon, onDone)
    local bf = self.bossFrame
    if not bf then return end
    bf.loadToken = (bf.loadToken or 0) + 1
    local token = bf.loadToken
    bf.fallback:SetTexture(icon or QUESTION)
    local info = { name = def and def.name, tried = {} }
    bf.modelInfo = info
    local m = bf.model
    local function Fallback()
        if m then m:SetAlpha(0); m:Hide() end
        bf.fallback:Show()
        info.method, info.fileId = "icône (aucun modèle chargé)", nil   -- i18n: ignore (debug /ff debug model)
        if onDone then pcall(onDone, info) end
    end
    if not m then Fallback() return end
    -- ANTI-FLASH : le modèle reste invisible (alpha 0) pendant tous les essais, l'icône sert d'attente ;
    -- il n'apparaît (en fondu) qu'une fois chargé ET cadré. Avant, il s'affichait avant le cadrage et à chaque
    -- réessai de SetCreature : la caméra pouvait se retrouver dans le modèle (auras de givre bleues de
    -- Kel'Thuzad ou du roi-liche) et remplir toute la fenêtre de boss d'un aplat lumineux.
    bf.fallback:Show()
    m:SetAlpha(0)
    m:Show()
    pcall(m.ClearModel, m)
    -- cadrage : boss entier, un peu de recul (appliqué aussi AVANT chaque essai, pas seulement après)
    local function Frame3D()
        if m.SetPortraitZoom then pcall(m.SetPortraitZoom, m, 0) end
        if m.SetCamDistanceScale then pcall(m.SetCamDistanceScale, m, 1.25) end
        if m.SetPosition then pcall(m.SetPosition, m, 0, 0, 0) end
    end
    Frame3D()
    local function Done(method, fileId)
        info.method, info.fileId = method, fileId
        Frame3D()
        -- petit délai (le temps que la caméra se recale sur le modèle chargé), puis fondu d'apparition
        C_Timer.After(0.15, function()
            if token ~= bf.loadToken then return end
            Frame3D()
            bf.fallback:Hide()
            if UIFrameFadeIn then pcall(UIFrameFadeIn, m, 0.35, 0, 1) else m:SetAlpha(1) end
        end)
        if onDone then pcall(onDone, info) end
    end
    -- liste des displayIds à essayer, dans l'ordre
    local ids = {}
    if def and type(def.displayIds) == "table" then
        for _, id in ipairs(def.displayIds) do ids[#ids + 1] = id end
    end
    if def and def.displayId then ids[#ids + 1] = def.displayId end
    local npcId = def and def.npcId

    local function TryNpc(n)
        if not (npcId and m.SetCreature) then Fallback() return end
        info.tried[#info.tried + 1] = "npc " .. tostring(npcId) .. " #" .. n
        pcall(m.SetCreature, m, npcId)
        C_Timer.After(NPC_RETRY, function()
            if token ~= bf.loadToken then return end
            local fid = ModelFileID(m)
            if fid then
                Frame3D()
                Done(string.format("SetCreature(%s), essai %d", tostring(npcId), n), fid)   -- i18n: ignore (debug /ff debug model)
            elseif n < NPC_TRIES then
                TryNpc(n + 1)
            else
                Fallback()
            end
        end)
    end

    local function TryDisplay(i)
        local id = ids[i]
        if not id or not m.SetDisplayInfo then TryNpc(1) return end
        info.tried[#info.tried + 1] = "display " .. tostring(id)
        pcall(m.SetDisplayInfo, m, id)
        C_Timer.After(DISPLAY_CHECK, function()
            if token ~= bf.loadToken then return end
            local fid = ModelFileID(m)
            if fid then
                Frame3D()
                Done(string.format("SetDisplayInfo(%s)", tostring(id)), fid)
            else
                TryDisplay(i + 1)
            end
        end)
    end
    TryDisplay(1)
end

-- /ff debug model : méthode qui a marché et id de fichier du modèle du boss courant (charge-le au besoin)
function UI:DebugModel()
    local F = ns.F
    local function Say(msg) if F and F.Print then F:Print(msg) else DEFAULT_CHAT_FRAME:AddMessage(msg) end end
    local db = DB()
    if not db then return Say("pas encore chargé.") end   -- i18n: ignore (debug /ff debug model)
    local e = GetEnemy(db) or {}
    local def = e.def
    if e.mythic and e.mythic.dungeon then def = e.mythic.dungeon.boss or def end
    if not def or e.kind ~= "boss" then
        local zdef = ns.Econ.CurrentBoss and ns.Econ.CurrentBoss(db)
        if zdef then def = zdef end
    end
    if not def then return Say("aucun boss à tester.") end   -- i18n: ignore (debug /ff debug model)
    local function Report(info)
        local ids = {}
        if type(def.displayIds) == "table" then for _, id in ipairs(def.displayIds) do ids[#ids + 1] = tostring(id) end end
        if def.displayId then ids[#ids + 1] = tostring(def.displayId) end
        Say(string.format("modèle de |cffffff00%s|r : %s", def.name or "?", info.method or "?"))   -- i18n: ignore (debug /ff debug model)
        DEFAULT_CHAT_FRAME:AddMessage(string.format("  id de fichier : %s  ·  displayIds : %s  ·  npcId : %s",   -- i18n: ignore (debug /ff debug model)
            tostring(info.fileId or "aucun"), (#ids > 0) and table.concat(ids, ", ") or "aucun", tostring(def.npcId or "aucun")))   -- i18n: ignore (debug /ff debug model)
        if info.tried and #info.tried > 0 then
            DEFAULT_CHAT_FRAME:AddMessage("  essais : " .. table.concat(info.tried, " → "))   -- i18n: ignore (debug /ff debug model)
        end
    end
    local bf = self:BuildBossFrame()
    if not bf then return Say("fenêtre de boss indisponible.") end   -- i18n: ignore (debug /ff debug model)
    if bf.curDef == def and bf.modelInfo and bf.modelInfo.method then return Report(bf.modelInfo) end
    Say("chargement du modèle de " .. (def.name or "?") .. "…")   -- i18n: ignore (debug /ff debug model)
    local _, icon = Label("boss", def)
    if not bf:IsShown() then bf.curDef = nil end      -- rechargé à la prochaine ouverture réelle
    self:LoadBossModel(def, icon, Report)
end

function UI:ShowBossSpot(spot)
    local bf = self.bossFrame
    if not bf or not bf:IsShown() or bf.dying or not spot or spot.id == nil then return end
    if bf.spotById[spot.id] or (bf.consumed and bf.consumed[spot.id]) then return end
    if spot.expires and spot.expires <= GetTime() then return end
    local s
    for _, sp in ipairs(bf.spots) do
        if not sp:IsShown() then s = sp break end
    end
    if not s then return end
    local cfg = SpotsCfg()
    local w, h = bf.layer:GetWidth() or 0, bf.layer:GetHeight() or 0
    s.base = math.min(cfg.size or 34, math.max(20, w * 0.16))
    s.duration = cfg.duration or 1.1
    s.expires = spot.expires or (GetTime() + s.duration)
    s.spot = spot
    s.golden = spot.golden and true or false
    s:SetGolden(s.golden)
    s:SetSize(s.base, s.base)
    s:ClearAllPoints()
    s:SetPoint("CENTER", bf.layer, "TOPLEFT", (spot.x or 0.5) * w, -(spot.y or 0.5) * h)
    -- paramètres de dérive (Lissajous) propres à ce point : amplitude 6 à 12 px, vitesse et phase aléatoires ;
    -- les points dorés bougent un peu plus vite
    s.baseX, s.baseY = (spot.x or 0.5) * w, -(spot.y or 0.5) * h
    s.curX, s.curY = s.baseX, s.baseY
    s.ampX, s.ampY = 6 + math.random() * 6, 6 + math.random() * 6
    local speed = s.golden and 1.6 or 1
    s.fx, s.fy = (1.4 + math.random() * 1.0) * speed, (1.7 + math.random() * 1.0) * speed
    s.phx, s.phy = math.random() * 2 * math.pi, math.random() * 2 * math.pi
    s.t0 = GetTime()
    s.fade:Stop()
    s:SetAlpha(1)
    s:Show()
    s.pulse:Play()
    bf.spotById[spot.id] = s
end

-- libère un point : instantané (touché) ou petit fondu (raté / expiré)
function UI:ReleaseBossSpot(s, instant)
    local bf = self.bossFrame
    if not bf or not s then return end
    if s.spot then bf.spotById[s.spot.id] = nil end
    s.spot = nil
    s.pulse:Stop()
    if instant then
        s.fade:Stop()
        s:Hide()
        s:SetAlpha(1)
    elseif s:IsShown() then
        s.fade:Play()
    end
end

function UI:HideBossSpot(spot, hit)
    local bf = self.bossFrame
    if not bf or not spot then return end
    local s = bf.spotById[spot.id]
    if s then self:ReleaseBossSpot(s, hit) end
end

local function BossPop(bf, msg, size, color, x, y)
    local fr
    for _, p in ipairs(bf.pops) do
        if not p:IsShown() then fr = p break end
    end
    fr = fr or bf.pops[1]
    PlayFloat(fr, msg, size, "OUTLINE", color, 1, bf.layer, "TOPLEFT", x, y, 30, 0.8)
end

-- clic sur un point faible -> F:HitBossSpot(id)
function UI:HitBossSpot(s)
    local bf, spot = self.bossFrame, s.spot
    if not bf or not spot then return end
    local w, h = bf.layer:GetWidth() or 0, bf.layer:GetHeight() or 0
    local x, y = s.curX or (spot.x or 0.5) * w, s.curY or -(spot.y or 0.5) * h   -- position visuelle actuelle
    local value, reason = nil, nil
    -- CLICK_CRIT est émis PENDANT F:HitBossSpot : on le signale pour que le callback ne fasse qu'enregistrer
    -- le critique (pas de 2e pop « CRITIQUE ! » dans la fenêtre principale, pas de 2e animation d'avatar)
    self.spotHit, self.spotCrit = "boss", nil
    if ns.F.HitBossSpot then
        local ok, v, r = pcall(ns.F.HitBossSpot, ns.F, spot.id)
        if ok then value, reason = v, r end
    end
    local crit = self.spotCrit
    self.spotHit, self.spotCrit = nil, nil
    if value and value > 0 then
        bf.consumed = bf.consumed or {}
        bf.consumed[spot.id] = true                  -- pas de réaffichage avant que Core ne l'efface
        if FloatsEnabled() then
            -- UN SEUL nombre par coup : le pop du point porte aussi le critique et le doré
            local label = (crit and L["CRITIQUE ! "] or "") .. (s.golden and L["DORÉ ! "] or "") .. Num(value)
            local size = (crit and 19 or 15) + (s.golden and 2 or 0)
            local col = (crit or s.golden) and { 1, 0.82, 0.15 } or ORANGE
            BossPop(bf, label, size, col, x, y)
        end
        if bf.model and bf.model:IsShown() then pcall(bf.model.SetAnimation, bf.model, ANIM.wound) end
        self:AvatarAttack(crit and true or false)    -- une seule animation, plus marquée sur un critique
        self:ReleaseBossSpot(s, true)
        self:RequestRefresh()
    elseif reason == "noresource" then
        local r = ns.F.GetResource and ns.F:GetResource()
        BossPop(bf, NotEnough(r and r.name), 11, { 0.65, 0.65, 0.65 }, x, y)
    else
        self:ReleaseBossSpot(s)                      -- expiré
    end
end

function UI:OpenBossFrame(e)
    if not e then return end
    local bf = self:BuildBossFrame()
    if not bf or bf.combatHidden or bf.dying then return end
    local def = e.def or (e.mythic and e.mythic.dungeon and e.mythic.dungeon.boss)
    local name, icon = e.name, e.icon
    if e.def then name, icon = Label("boss", e.def) end
    if def and def.icon and not icon then icon = def.icon end
    if bf.curDef ~= def or not bf:IsShown() then
        bf.curDef = def
        bf.consumed = {}
        for _, sp in ipairs(bf.spots) do self:ReleaseBossSpot(sp, true) end
        bf.icon.tex:SetTexture(icon or QUESTION)
        bf.name:SetText(name or L["Boss"])
        self:LoadBossModel(def, icon)
    end
    if not bf:IsShown() then
        bf:SetAlpha(1)
        bf:Show()
        if ns.Sound and ns.Sound.Play then ns.Sound:Play("bossWindow") end
        self:FightStart(false, e.trial)              -- boss de clé mythique : pas de BOSS_CHALLENGE, on compte d'ici
    end
end

function UI:CloseBossFrame()
    local bf = self.bossFrame
    if not bf or bf.dying or not bf:IsShown() then return end
    for _, sp in ipairs(bf.spots) do self:ReleaseBossSpot(sp, true) end
    bf:Hide()
    bf.curDef = nil
end

function UI:BossFrameDeath()
    local bf = self.bossFrame
    if not bf or not bf:IsShown() or bf.dying then return end
    bf.dying = true
    for _, sp in ipairs(bf.spots) do self:ReleaseBossSpot(sp, true) end
    local m = bf.model
    if m and m:IsShown() then
        -- Death (1), puis pose morte Dead (6) gardée jusqu'au fondu (OnAnimFinished, + filet de sécurité)
        pcall(m.SetAnimation, m, ANIM.death)
        C_Timer.After(1.4, function()
            if bf.dying and m:IsShown() then pcall(m.SetAnimation, m, ANIM.dead) end
        end)
    else
        bf.fallback:SetDesaturated(true)
        bf.fallback:SetVertexColor(0.6, 0.6, 0.6)
        if bf.fallAg then bf.fallAg:Stop(); bf.fallAg:Play() end
    end
    bf.hp:SetProgress(0)
    bf.die:Stop()
    bf.die:Play()
end

-- contenu de la fenêtre de boss (appelé par RefreshEnemy pendant un boss)
function UI:RefreshBossFrame(e)
    local bf = self.bossFrame
    if not bf or not bf:IsShown() or bf.dying then return end
    local maxHP = e.maxHP or 0
    local hp = math.max(0, math.min(e.hp or maxHP, maxHP))
    bf.hp:SetProgress(maxHP > 0 and hp / maxHP or 0)
    bf.hp.text:SetText(Num(hp) .. " / " .. Num(maxHP))
    bf.tag:SetText(e.mythic and L["MYTHIQUE +%s"]:format(tostring(e.mythic.key or "?")) or L["BOSS"])
    local t = self.timerBar
    if t and t.ends then
        bf.timer.ends, bf.timer.total, bf.timer.marks = t.ends, t.total, t.marks
        bf.timer:Show()
    else
        bf.timer.ends = nil
        bf.timer:Hide()
    end
    -- ressource (même lecture que la barre principale)
    local r = ns.F.GetResource and ns.F:GetResource()
    if r and r.max and r.max > 0 then
        bf.res:Show()
        local now = GetTime()
        local ex
        if r.exhaustedUntil then ex = r.exhaustedUntil > now else ex = r.exhausted and true or false end
        local col = ex and { 0.38, 0.10, 0.10 } or (r.color or { 0.2, 0.45, 1 })
        bf.res:SetColorKey({ col[1] or col.r or 0.2, col[2] or col.g or 0.45, col[3] or col.b or 1 })
        bf.res:SetProgress((r.cur or 0) / r.max)
        if ex and r.exhaustedUntil then
            bf.res.text:SetText(L["Épuisé %s"]:format(Secs1(r.exhaustedUntil - now)))
        else
            bf.res.text:SetText((r.name or "") .. "  " .. Num(math.floor(r.cur or 0)) .. " / " .. Num(r.max))
        end
    else
        bf.res:Hide()
    end
end

function UI:Refresh()
    local db, Econ, Data = DB(), ns.Econ, ns.Data
    if not self.frame or not db then return end
    lastRefresh = GetTime()
    local eff = Eff()
    local gm, cm = Mults()
    local _, active = BonusMult()

    -- en-tête
    self.goldText:SetText(Num(db.gold) .. " " .. COIN)
    local s = "+" .. L["%s po/s"]:format(Num(Econ.GPS(db, gm, eff)))
    if gm > 1.0001 then s = s .. "  " .. hex(C.green) .. "×" .. Mult(gm) .. "|r" end
    self.gpsText:SetText(s)
    self:RefreshPills(active)
    self:RefreshMountGlow(active)
    self:UpdateAutoLocks()
    self:RefreshSpells(db)

    -- clic
    local cv = Econ.ClickValue(db, cm, eff)
    local bossMult = (Data.CLICK and Data.CLICK.bossMult or 1) * ((eff and eff.bossMult) or 1)
    self.clickText:SetText("+" .. L["%s po"]:format(Num(cv)))
    self.clickDmg:SetText(L["%s dégâts"]:format(Num(cv * bossMult)))
    self:RefreshResource()

    -- ennemi (mob ou boss, V3)
    self:RefreshEnemy(db)
    self:SyncLive()

    -- onglet visible
    local t = tabs[self.currentTab or "garrison"]
    if t and t.container and t.container:IsShown() and t.refresh then SafeCall(t.refresh, t.container) end

    -- pied
    if Econ.AllBuildingsMaxed then                   -- V7 §4 bis : état retrouvé après un /reload
        local okM, maxed = pcall(Econ.AllBuildingsMaxed, db, eff)
        maxed = okM and maxed and true or false
        if maxed then                                -- même règle que BUILDINGS_MAXED : pas de lueur à la 1re étape
            local cap = BuildingCap(db, eff)
            local hint = CapStep(cap)
            local base = Data.BUILDING_CAP
            if hint and base and cap == base then maxed = false end
        end
        if maxed ~= (self.buildingsMaxed or false) then self.buildingsMaxed, self.prestigeDirty = maxed, true end
    end
    self:SetPrestigeState(Econ.PrestigeShards(db))
    local P = Data.PRESTIGE or {}
    local shards = db.shards or 0
    local avail = Econ.AvailableShards and Econ.AvailableShards(db) or shards
    self.shardText:SetText(L["Éclats : %s%s|r  (+%d %%)"]:format(
        hex(C.accent), Num(shards), math.floor(shards * (P.shardBonus or 0) * 100 + 0.5)))
    self.prestigeText:SetText(L["%s à dépenser en talents  ·  Faveurs : %d"]:format(Num(avail), db.prestiges or 0))

    local sc = db.settings.scale or 1
    if self.frame:GetScale() ~= sc then self.frame:SetScale(sc) end
end

---------------------------------------------------------------------------
-- Messages dans la carte du boss
---------------------------------------------------------------------------
local msgToken = 0
function UI:FlashMessage(msg, color)
    if not self.frame then return end
    msgToken = msgToken + 1
    local token = msgToken
    self.bossMsg:SetText(msg)
    self.bossMsg:SetTextColor(unpack(color or C.gold))
    self.bossMsg:Show()
    self.zoneText:Hide()
    self.zoneCount:Hide()
    C_Timer.After(3, function()
        if token ~= msgToken or not UI.bossMsg then return end
        UI.bossMsg:Hide()
        UI.zoneText:Show()
        if not UI.inMythic then UI.zoneCount:Show() end
    end)
end

---------------------------------------------------------------------------
-- API publique (§8 V1 + §7 V2)
---------------------------------------------------------------------------
function UI:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function UI:Show()
    local db = DB()
    if not db then return end
    if not self.frame then
        self:Create()
        if self.frame then self:ApplySkin() end
    end
    if not self.frame then return end
    if db.settings.hideInCombat and InCombatLockdown() then
        self.reopenAfterCombat = true
        db.settings.shown = true
        if ns.F.Print then ns.F:Print(L["La fenêtre s'ouvrira à la fin du combat."]) end
        return
    end
    self.frame:Show()
end

-- 0.9 : vraie fermeture (pas un masquage dû au combat) : repère du résumé, puis bouton minimap
function UI:WindowClosed()
    ns.F:NoteWindowClosed()
    ns.F:Fire("WINDOW_CLOSED")
end

-- 0.9 : une seule fois par ouverture : « En ton absence (8 h 12) : +2,1 B po » + boss et zone
function UI:ShowAwaySummary()
    local s = ns.F:TakeAwaySummary()
    if not s then return end
    local text = L["En ton absence (%s) : +%s po"]:format(Duration(s.seconds), Num(s.gold))
    local more = {}
    if s.zone then more[#more + 1] = (s.newCycle and L["nouveau cycle, zone %d"] or L["zone %d atteinte"]):format(s.zone) end
    if s.bosses > 0 then more[#more + 1] = L["boss battus : %d"]:format(s.bosses) end
    if s.offline >= 1 then more[#more + 1] = L["dont %s hors ligne"]:format(Num(s.offline)) end   -- en dernier : seul coupé si ça déborde
    if #more > 0 then text = text .. "\n" .. table.concat(more, "  ·  ") end
    self:Toast(text, UI.ICON, C.gold, 10)
end

function UI:Hide()
    local db = DB()
    -- 0.9 : fermée pendant qu'un combat la cachait (un repère déjà là = elle n'avait pas encore été ouverte : on le garde)
    if db and self.reopenAfterCombat and not self:IsShown() and not db.lastClose then self:WindowClosed() end
    self.reopenAfterCombat = false
    if self.frame then self.frame:Hide() end
    if db then db.settings.shown = false end
end

function UI:Toggle()
    if self:IsShown() or self.reopenAfterCombat then self:Hide() else self:Show() end
end

---------------------------------------------------------------------------
-- Callbacks (Core est chargé avant ce fichier : RegisterCallback existe déjà)
---------------------------------------------------------------------------
local passiveAcc, lastPassive = 0, 0

local function Shown() return UI.frame ~= nil and UI.frame:IsShown() end
local function Req() UI:RequestRefresh() end

local F = ns.F
if F and F.RegisterCallback then
    F:RegisterCallback("READY", function()
        UI:Create()
        UI:ApplySkin()
        local db = DB()
        if db and db.settings.shown then UI:Show() end
        -- 0.9 : sauvegarde d'avant (aucun repère) et fenêtre fermée : le résumé part d'ici
        if db and not Shown() and not db.lastClose then ns.F:NoteWindowClosed() end
    end)
    F:RegisterCallback("SKIN_CHANGED", function(skin) UI:ApplySkin(skin) end)

    -- gain passif : cumulé sur les ticks (0,2 s) et affiché environ une fois par seconde
    F:RegisterCallback("TICK", function(gained)
        UI:RequestRefresh()
        if not Shown() then
            passiveAcc = 0
            return
        end
        passiveAcc = passiveAcc + (gained or 0)
        local now = GetTime()
        if now - lastPassive >= PASSIVE_EVERY then
            if passiveAcc > 0 then UI:PassivePop(passiveAcc) end
            passiveAcc, lastPassive = 0, now
        end
    end)

    for _, name in ipairs({ "GOLD_CHANGED", "BUILDING_BOUGHT", "BONUS_CHANGED", "EFFECTS_CHANGED", "UPGRADE_BOUGHT",
        "TALENT_LEARNED", "TALENTS_RESET", "ITEM_SOLD", "PERSONAL_BOUGHT", "BUFF_START", "BUFF_END",
        "WEAKSPOT_SHOW", "WEAKSPOT_HIDE", "BOSS_CAST_START" }) do
        F:RegisterCallback(name, Req)
    end

    F:RegisterCallback("SPELL_CAST", function(id)
        for _, s in ipairs(UI.spellSlots or {}) do
            if s.def.id == id then s.bounce:Stop(); s.bounce:Play() end
        end
        Req()
    end)

    F:RegisterCallback("BOSS_CAST_END", function(interrupted, cast)
        if not Shown() then return end
        UI.castRow.cast = nil
        UI.castRow:Hide()
        if interrupted then
            UI:FlashMessage(L["Incantation interrompue !"], C.green)
        else
            UI:FlashMessage(L["%s : le boss récupère des PV !"]:format((cast and cast.name) or L["L'incantation"]), C.red)
        end
        Req()
    end)

    F:RegisterCallback("RARE_SPAWN", function(inst)
        if not Shown() then return end
        UI:StartRare(inst)              -- le son est joué par Sound.lua
    end)
    F:RegisterCallback("RARE_CAUGHT", function(inst, text, gold)
        local name, icon = Label("rare", inst and inst.def)
        local r = UI.rare
        if Shown() and r and r.lastX and gold and gold > 0 then
            UI:FloatText("+" .. L["%s po"]:format(Num(gold)), C.gold, 18, UI.frame, "TOPLEFT", r.lastX, r.lastY)
        end
        UI:HideRare()
        UI:Toast(text or L["%s attrapé !"]:format(name), icon, C.gold)
        Req()
    end)
    F:RegisterCallback("RARE_ESCAPED", function(inst)
        local name, icon = Label("rare", inst and inst.def)
        UI:HideRare()
        UI:Toast(L["%s s'est enfui..."]:format(name), icon, C.muted, 3)
    end)

    F:RegisterCallback("ITEM_LOOTED", function(item)
        if not item then return end
        local r, g, b = 1, 1, 1
        if ns.Loot and ns.Loot.RarityColor then r, g, b = ns.Loot.RarityColor(item.rarity) end
        local iname = (ns.Loot and ns.Loot.ItemName and ns.Loot.ItemName(item)) or item.name
        UI:Toast(L["Butin : %s"]:format(iname or L["objet"]), item.icon, { r or 1, g or 1, b or 1 })
        Req()
    end)
    F:RegisterCallback("ACHIEVEMENT", function(def)
        if not def then return end
        UI:Toast(L["Haut fait : %s"]:format(def.name or "?"), def.icon, C.gold, 5)
        Req()
    end)
    F:RegisterCallback("TIER_REACHED", function(buildingId, tierIndex, name)
        local def = ns.Econ.BuildingDef and ns.Econ.BuildingDef(buildingId)
        local _, icon = Label("building", def)
        UI:Toast(L["Palier %d atteint : %s"]:format(tierIndex or 0, name or "?"), icon, C.class)
        Req()
    end)

    -- V7 §4 bis : tous les bâtiments au plafond -> toast + bouton de prestige mis en avant
    -- (§4 ter : peut arriver à chaque étape de plafond -> le toast dit comment monter)
    F:RegisterCallback("BUILDINGS_MAXED", function()
        local db = DB()
        local cap = db and BuildingCap(db, Eff())
        local hint, nextCap = CapStep(cap)
        -- la lueur « prestige » n'a de sens que si l'étape suivante passe par les talents ou l'Ascension :
        -- pas à la 1re étape (plafond de départ, levé par une amélioration de boutique)
        local base = ns.Data and ns.Data.BUILDING_CAP
        UI.buildingsMaxed = not (hint and base and cap == base)
        UI.prestigeDirty = true
        local msg
        if hint then
            msg = L["Garnison au plafond (%d). %s : %s"]:format(cap or 0,
                nextCap and L["Pour aller à %d"]:format(nextCap) or L["Pour monter"], hint)
        else
            msg = L["Ta garnison est au maximum : la Faveur des Titans t'attend"]
        end
        UI:Toast(msg, "Interface\\Icons\\INV_Misc_Gem_Variety_02", C.accent, 8)
        if Shown() then UI:FlashMessage(L["Garnison au plafond (%d) !"]:format(cap or 0), C.accent) end
        Req()
    end)

    F:RegisterCallback("RESET", function()
        UI.buildingsMaxed, UI.prestigeDirty = false, true
        UI:RefreshNG()
        if UI.garrisonScroll then UI.garrisonScroll:SetVerticalScroll(0) end
        StaticPopup_Hide("FLYANDFORGE_PRESTIGE")
        if Shown() then UI:Refresh() end
    end)
    -- V3 : mobs, chrono du boss, zones
    -- V5 : fin de jeu (mythiques, collections, Ascension, Parangon)
    -- V6.1 : compteurs du combat de boss en cours, tenus par l'UI à partir des callbacks
    -- (points apparus / touchés / dorés, épuisements, durée) ; trial = combat d'essai
    function UI:FightStart(reset, trial)
        if self.fight and not reset then return end
        self.fight = { start = GetTime(), shown = 0, hit = 0, golden = 0, exhaust = 0, trial = trial and true or false }
    end
    function UI:FightStop()
        local st = self.fight
        self.fight = nil
        return st
    end
    -- « 21/29 points · 1 doré · 2 épuisements » (vide si aucun point n'est apparu)
    local function Plural(n, one, many)
        local pl = (ns.lang == "en") and n ~= 1 or n > 1   -- anglais : « 0 points »
        return n .. " " .. L[pl and many or one]
    end
    local function FightLine(st)
        if not st or st.shown <= 0 then return "" end
        local parts = { L["%d/%d points"]:format(st.hit, st.shown) }
        if st.golden > 0 then parts[#parts + 1] = Plural(st.golden, "doré", "dorés") end
        parts[#parts + 1] = (st.exhaust > 0) and Plural(st.exhaust, "épuisement", "épuisements") or L["aucun épuisement"]
        return table.concat(parts, "  ·  ")
    end
    local function MythicDur(run)
        local d = run and (run.dur or run.elapsed)
        if not d and run and run.started then d = GetTime() - run.started end
        return d and Clock(d) or nil
    end

    F:RegisterCallback("MYTHIC_START", function(run)
        run = run or {}
        local d = run.dungeon or {}
        local key = run.key or (ns.F.GetMythic and (ns.F:GetMythic() or {}).key) or "?"
        if run.test then
            UI:Toast(L["Course d'essai : %s +%s (sans effet sur ta clé)"]:format(d.name or L["donjon"], tostring(key)),
                d.icon or "Interface\\Icons\\INV_Relics_Hourglass", C.muted, 4)
        else
            UI:Toast(L["Clé mythique : %s +%s. Bats le chrono !"]:format(d.name or L["donjon"], tostring(key)),
                d.icon or "Interface\\Icons\\INV_Relics_Hourglass", C.accent, 4)
        end
        if Shown() then
            UI:FlashMessage((run.test and L["Essai +%s : c'est parti !"] or L["Mythique +%s : c'est parti !"]):format(tostring(key)), C.accent)
        end
        Req()
    end)
    F:RegisterCallback("MYTHIC_END", function(timed, run, keyDelta, rewards)
        run = run or {}
        -- boss de clé tué (dans les temps ou non) : animation de mort ; abandon : simple fermeture
        if rewards and rewards.abandoned then UI:CloseBossFrame() else UI:BossFrameDeath() end
        local d = run.dungeon or {}
        local key = tonumber(run.key)
        local delta = tonumber(keyDelta) or 0
        local msg
        if run.test or (rewards and rewards.test) then
            -- course d'essai : ni clé ni or -> pas de « clé +0 » ni de « +0 po »
            local dur = MythicDur(run)
            if rewards and rewards.abandoned then
                msg = L["Course d'essai abandonnée"]
            elseif timed then
                msg = L["Course d'essai terminée : dans les temps"] .. (dur and (" (" .. dur .. ")") or "")
            else
                msg = L["Course d'essai : hors délai"] .. (dur and (" (" .. dur .. ")") or "")
            end
            UI:Toast(msg, d.icon or "Interface\\Icons\\INV_Relics_Hourglass", timed and C.gold or C.muted, 6)
            if Shown() then UI:FlashMessage(timed and L["Essai : dans les temps !"] or L["Essai terminé"], timed and C.gold or C.muted) end
            UI:CloseBossFrame()
            Req()
            return
        end
        if rewards and rewards.abandoned then
            msg = L["Clé abandonnée : clé %s%d"]:format(delta >= 0 and "+" or "−", math.abs(delta))
        elseif timed then
            msg = key and L["Dans les temps ! Clé +%d → +%d"]:format(key, key + delta)
                or L["Dans les temps ! Clé +%d"]:format(delta)
        else
            msg = L["Hors délai : clé %s%d"]:format(delta >= 0 and "+" or "−", math.abs(delta))
        end
        if rewards and rewards.gold and rewards.gold > 0 then msg = msg .. "  ·  +" .. L["%s po"]:format(Num(rewards.gold)) end
        UI:Toast(msg, d.icon or "Interface\\Icons\\INV_Relics_Hourglass", timed and C.gold or C.red, 6)
        if Shown() then UI:FlashMessage(timed and L["Dans les temps !"] or L["Hors délai…"], timed and C.gold or C.red) end
        Req()
    end)
    F:RegisterCallback("COLLECTION_UNLOCKED", function(kind, def)
        local what = { mount = "Nouvelle monture", pet = "Nouvelle mascotte", title = "Nouveau titre" }
        local name = (kind == "title") and TitleName(def) or ((def and def.name) or "?")
        UI:Toast(L["%s : %s !"]:format(L[what[kind] or "Nouvelle collection"], name),
            (def and def.icon) or UI.ICON, C.gold, 5)
        Req()
    end)
    F:RegisterCallback("ACTIVE_CHANGED", function()
        UI:RefreshIdentity()
        if UI.titlePicker and UI.titlePicker:IsShown() then UI:RefreshTitlePicker() end
        Req()
    end)
    F:RegisterCallback("ASCENDED", function(gained, total)
        UI:RefreshNG()                               -- V7 : l'Ascension ramène la difficulté en « Normal »
        UI:Toast(L["Ascension ! +%s Relique(s) des Titans (total %s)"]:format(Num(gained or 0), Num(total or 0)),
            "Interface\\Icons\\INV_Misc_Gem_Variety_02", C.accent, 7)
        if Shown() then
            UI:FlashMessage(L["Les Titans t'élèvent : Ascension !"], C.accent)
            UI.flash.ag:Stop()
            UI.flash:Show()
            UI.flash.ag:Play()
        end
        Req()
    end)
    F:RegisterCallback("PARAGON_LEARNED", function(id, rank)
        local def
        for _, d in ipairs((ns.Data and ns.Data.PARAGON) or {}) do
            if d.id == id then def = d break end
        end
        UI:Toast(L["Parangon : %s, rang %s"]:format((def and def.name) or "?", tostring(rank or "?")),
            (def and def.icon) or UI.ICON, C.class, 2.5)
        Req()
    end)
    F:RegisterCallback("RELIC_LEARNED", Req)

    -- arme équipée -> icône du bouton de clic (même fenêtre fermée : prête à la réouverture)
    F:RegisterCallback("ITEM_EQUIPPED", function()
        UI:RefreshClickIcon()
        Req()
    end)

    -- V4 : ressource de clic
    F:RegisterCallback("RESOURCE_CHANGED", function() if Shown() then UI:RefreshResource() end end)
    F:RegisterCallback("RESOURCE_EMPTY", function() if Shown() then UI:ClickRefused() end end)
    F:RegisterCallback("CLICK_CRIT", function(value, critMult)
        -- critique venu d'un point faible (boss ou mob) : le pop du point l'affiche lui-même -> on le note seulement
        if UI.spotHit then
            UI.spotCrit = critMult or true
            return
        end
        -- pendant un combat de boss, le bouton principal n'inflige rien : pas de pop dans la fenêtre principale
        local db = DB()
        if db and ns.Econ.IsBossStage then
            local ok, boss = pcall(ns.Econ.IsBossStage, db)
            if ok and boss then return end
        end
        if Shown() then
            UI:ClickCrit(value, critMult)
            UI:AvatarAttack(true)                    -- critique : animation plus marquée
        end
    end)
    F:RegisterCallback("RESOURCE_EXHAUSTED", function(duration)
        if UI.fight then UI.fight.exhaust = UI.fight.exhaust + 1 end
        if not Shown() then return end
        local r = ns.F.GetResource and ns.F:GetResource()
        local untilT = (r and r.exhaustedUntil) or (GetTime() + (tonumber(duration) or 3))
        UI:StartExhaust(untilT)
        UI:RefreshResource()
        if UI.clickBtn then
            UI:FloatText(L["Épuisé !"], { 0.85, 0.25, 0.20 }, 14, UI.clickBtn, "CENTER", 24, 8)
        end
    end)

    F:RegisterCallback("MOBS_KILLED", function(count, gold)
        if Shown() then UI:MobKilledFX(count, gold) end
        Req()
    end)
    F:RegisterCallback("BOSS_CHALLENGE", function(enemy, bossEnds, trial)
        UI:FightStart(true, trial)
        if not Shown() then return end
        local secs = bossEnds and math.floor(bossEnds - GetTime() + 0.5) or (ns.Data.BOSS_FIGHT and ns.Data.BOSS_FIGHT.timer) or 30
        UI:FlashMessage((trial and L["Combat d'essai : %d s pour le vaincre !"] or L["Le boss arrive : %d s pour le vaincre !"]):format(secs), C.red)
        UI:Refresh()
    end)
    -- V6 : points faibles du boss (+ compteurs du combat, V6.1)
    F:RegisterCallback("BOSS_SPOT_SHOW", function(spot)
        if UI.fight then UI.fight.shown = UI.fight.shown + 1 end
        UI:ShowBossSpot(spot)
    end)
    F:RegisterCallback("BOSS_SPOT_HIDE", function(spot, hit)
        if UI.fight and hit then
            UI.fight.hit = UI.fight.hit + 1
            if spot and spot.golden then UI.fight.golden = UI.fight.golden + 1 end
        end
        UI:HideBossSpot(spot, hit)
    end)

    F:RegisterCallback("BOSS_FAILED", function(enemy, trial)
        UI:CloseBossFrame()
        local st = UI:FightStop()
        trial = trial or (st and st.trial)
        local _, icon = Label("boss", enemy and enemy.def)
        if enemy and enemy.icon and not (enemy.def and enemy.def.icon) then icon = enemy.icon end
        if trial then
            local line = FightLine(st)
            UI:Toast(L["Combat d'essai : échec"] .. (line ~= "" and (" (" .. line .. ")") or ""), icon, C.muted, 5)
        else
            local line = FightLine(st)
            UI:Toast(L["Échec : le boss s'est enfui, farme et réessaie !"] .. (line ~= "" and ("\n" .. line) or ""), icon, C.red, 6)
        end
        Req()
    end)
    F:RegisterCallback("ZONE_CHANGED", function(zone, zoneName)
        local e = DB() and GetEnemy(DB())
        local zn = zoneName or L["Zone %s"]:format(tostring(zone or "?"))
        local gk = UI.garrisonKill                   -- boss battu par la garnison : un seul message pour les deux
        UI.garrisonKill = nil
        if gk then
            UI:Toast(L["Garnison : %s vaincu, +%s po\nNouvelle zone : %s"]:format(gk.name, Num(gk.reward), zn), gk.icon, C.gold, 6)
        else
            UI:Toast(L["Nouvelle zone : %s"]:format(zn), (e and e.icon) or UI.ICON, C.accent, 5)
        end
        Req()
    end)

    F:RegisterCallback("BOSS_KILLED", function(def, reward, tier, trial, auto)
        UI:BossFrameDeath()                          -- animation de mort puis fermeture de la fenêtre de boss
        local st = UI:FightStop()
        if auto then st = nil end                    -- garnison : pas les compteurs d'un combat précédent (clé mythique)
        trial = trial or (st and st.trial)
        local name, icon = Label("boss", def)
        UI.garrisonKill = auto and { name = name or L["Boss"], icon = icon, reward = reward or 0 } or nil
        local line = FightLine(st)
        if trial then
            -- combat d'essai : ni or ni progression -> pas de « +0 po »
            local dur = st and Secs1(GetTime() - st.start)
            local pts = (st and st.shown > 0) and L[" (%d/%d points)"]:format(st.hit, st.shown) or ""
            UI:Toast(L["Combat d'essai terminé : victoire"] .. (dur and L[" en %s"]:format(dur) or "") .. pts, icon, C.gold, 6)
        elseif st and st.shown > 0 then
            UI:Toast(L["%s vaincu !  +%s po\n%s"]:format(name, Num(reward or 0), line), icon, C.gold, 5)
        end
        if not Shown() then return end
        UI:AvatarAnim(ANIM.cheer)                    -- l'avatar se réjouit
        if trial then
            UI:FlashMessage(L["Combat d'essai : %s est vaincu !"]:format(name), C.gold)
        else
            UI:FlashMessage(L["%s est vaincu ! "]:format(name) .. hex(C.text) .. "+" .. L["%s po"]:format(Num(reward or 0)) .. "|r")
        end
        UI.flash.ag:Stop()
        UI.flash:Show()
        UI.flash.ag:Play()
        UI:FloatText(L["Vaincu !"], C.red)
        UI:Refresh()
    end)
    F:RegisterCallback("PRESTIGE", function(gained, totalShards)
        UI.buildingsMaxed, UI.prestigeDirty = false, true   -- nouveau cycle : bâtiments à 0
        StaticPopup_Hide("FLYANDFORGE_PRESTIGE")
        -- V7 : nouveau cycle -> niveau NG+ affiché et annoncé
        local ng = UI:GetNGInfo()
        if ng.level > 0 then
            local step = (ns.Data and ns.Data.NG and ns.Data.NG.hpMult) or nil
            if not step and ng.level > 0 and (ng.hpMult or 1) > 1 then step = (ng.hpMult) ^ (1 / ng.level) end
            local c = (type(ng.color) == "table" and ng.color) or NG_COLORS[ng.level] or NG_RED
            UI:Toast(L["Nouvelle partie +%d : les ennemis sont %s fois plus résistants"]:format(ng.level,
                Num(math.floor((step or 1) * 10 + 0.5) / 10)), "Interface\\Icons\\Ability_Warrior_Rampage",
                { c[1] or 1, c[2] or 1, c[3] or 1 }, 6)
        end
        UI:RefreshNG()
        if not UI.frame then return end
        if UI.garrisonScroll then UI.garrisonScroll:SetVerticalScroll(0) end
        if Shown() then
            UI:Refresh()
            UI:FlashMessage(L["Les Titans t'accordent %s éclat(s) !"]:format(Num(gained or 0)), C.accent)
        end
    end)
    F:RegisterCallback("OFFLINE_GAIN", function(gold, seconds)
        local db = DB()
        -- 0.9 : la fenêtre se rouvre à la connexion et son résumé contient déjà ce gain : pas deux messages pour le même or
        if db and db.settings.shown and ns.F:GetAwaySummary() then return end
        if gold and gold > 0 then
            UI:Toast(L["Pendant ton absence (%s) : +%s po"]:format(Duration(seconds), Num(gold)), UI.ICON, C.gold, 10)
        end
    end)
end

-- Combat : cacher / réafficher (frames non protégées, rien n'est créé ici)
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event, unit)
    local db = DB()
    if not db or not UI.frame then return end
    if event == "UNIT_MODEL_CHANGED" and unit and unit ~= "player" then return end
    if event == "PLAYER_SPECIALIZATION_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
        UI:RefreshClickIcon()                        -- sort principal de la nouvelle spé
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then UI:RefreshClickIcon() end
    if event == "UNIT_MODEL_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        UI:RefreshAvatar()                           -- changement d'apparence du perso
    elseif event == "PLAYER_REGEN_DISABLED" then
        if db.settings.hideInCombat and UI.frame:IsShown() then
            UI.reopenAfterCombat = true
            UI.combatHiding = true
            UI.frame:Hide()
            UI.combatHiding = false
        end
        if db.settings.hideInCombat and UI.bossFrame and UI.bossFrame:IsShown() then
            UI.bossFrame.combatHidden = true
            UI.bossFrame:Hide()
        end
    else
        if UI.reopenAfterCombat then
            UI.reopenAfterCombat = false
            UI.frame:Show()
        end
        if UI.bossFrame and UI.bossFrame.combatHidden then
            UI.bossFrame.combatHidden = nil
            UI:RequestRefresh()                      -- la fenêtre de boss se rouvre si le combat de boss dure encore
        end
    end
end)
pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "PLAYER_SPECIALIZATION_CHANGED")   -- absents sur certains clients : protégés
pcall(ev.RegisterEvent, ev, "ACTIVE_TALENT_GROUP_CHANGED")
if ev.RegisterUnitEvent then
    pcall(ev.RegisterUnitEvent, ev, "UNIT_MODEL_CHANGED", "player")
else
    pcall(ev.RegisterEvent, ev, "UNIT_MODEL_CHANGED")
end
