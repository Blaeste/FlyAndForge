-- Fly & Forge : onglets Boutique, Talents, Équipement et Hauts faits (version COMPACTE).
-- Visuel uniquement via ns.UI.Kit (SPEC_V2 §7) ; logique via ns.F / ns.Econ / ns.Data / ns.Loot.
-- Aucune taille de conteneur en dur : tout est calculé depuis la largeur réelle du contenu,
-- et le contenu de chaque onglet défile dans un Kit.Scroll (molette).
local ADDON, ns = ...
local L = ns.L
local P = {}
ns.Panels = P

local floor, format, max, min = math.floor, string.format, math.max, math.min
local PAD = 5          -- marge intérieure
local HEAD_H = 22      -- ligne compacte en haut (Talents, Hauts faits)

---------------------------------------------------------------------------
-- Outils
---------------------------------------------------------------------------
local function Kit() return ns.UI and ns.UI.Kit end
local function DB() return ns.F and ns.F.db end
local function Num(n) local K = Kit(); return (K and K.Num) and K.Num(n or 0) or tostring(floor(n or 0)) end

local function C(key)
    local K = Kit()
    return (K and K.C and K.C[key]) or { 1, 1, 1 }
end
local function Color(fs, key)
    local c = type(key) == "table" and key or C(key)
    fs:SetTextColor(c[1], c[2], c[3])
end
local function Line(text, key)
    local c = type(key) == "table" and key or C(key or "text")
    return { text, c[1], c[2], c[3] }
end

local function Label(kind, def)
    if not def then return "?", nil, nil end
    if ns.F and ns.F.Label then
        local ok, n, i, d = pcall(ns.F.Label, ns.F, kind, def)
        if ok then return n or def.name, i or def.icon, d or def.desc end
    end
    return def.name, def.icon, def.desc
end

local function Toast(text, icon, rgb)
    if ns.UI and ns.UI.Toast then ns.UI:Toast(text, icon, rgb)
    elseif ns.F and ns.F.Print then ns.F:Print(text) end
end

local function Tip(owner, lines)
    local K = Kit()
    if K and K.Tooltip then K.Tooltip(owner, lines) end
end
local function HideTip() if GameTooltip then GameTooltip:Hide() end end
local function Shift() return IsShiftKeyDown and IsShiftKeyDown() end
local function Now() return GetTime and GetTime() or 0 end

-- séparateur décimal : virgule en français, point en anglais
local function Comma(s)
    if ns.lang == "en" then return s end
    return (s:gsub("%.", ","))
end
local function Percent(v)
    local s = format("%.1f", (v or 0) * 100):gsub("%.0$", "")
    return Comma(s)
end
-- pluriel traduit : une clé par forme (many par défaut = one .. "s")
-- pluriel : français = plus de 1, anglais = tout sauf 1 (« 0 shards »)
local function Plural(n, one, many)
    local pl = (ns.lang == "en") and n ~= 1 or n > 1
    return L[pl and (many or (one .. "s")) or one]
end

-- Zone défilante : Kit.Scroll occupe tout son parent. Pour garder une ligne fixe en haut,
-- on lui donne un cadre porteur placé sous cette ligne (top = hauteur réservée en haut).
-- onRefresh : fonction de rafraîchissement de l'onglet, rappelée quand il réapparaît
-- (onglet construit caché puis affiché après un redimensionnement de la fenêtre).
local function MakeScroll(container, top, onRefresh)
    local holder = container
    top = top or 0
    if top > 0 then
        holder = CreateFrame("Frame", nil, container)        -- simple ancre invisible
        holder:SetPoint("TOPLEFT", container, "TOPLEFT", 0, -top)
        holder:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", 0, 0)
    end
    local scroll, content = Kit().Scroll(holder)
    local s = { container = container, holder = holder, scroll = scroll, content = content, top = top }
    if onRefresh and scroll.HookScript then
        -- taille oubliée -> mise en page refaite au prochain refresh (tout de suite ici, protégé)
        scroll:HookScript("OnShow", function() s.lastW = nil; pcall(onRefresh) end)
    end
    return s
end

-- Taille du conteneur comparée à la dernière connue ; si elle a changé, on recale la largeur
-- du contenu du Kit.Scroll (même règle que le Kit : largeur - 6, donc jamais de conflit avec
-- son OnSizeChanged). Renvoie largeur utile, changé(bool).
local function Sync(s)
    local cw = s.container:GetWidth() or 0
    local ch = s.container:GetHeight() or 0
    local changed = false
    if cw ~= s.lastW or ch ~= s.lastH then
        s.lastW, s.lastH, changed = cw, ch, true
        local w = cw - 6
        if w > 10 and math.abs((s.content:GetWidth() or 0) - w) > 0.5 then s.content:SetWidth(w) end
        if s.scroll.UpdateThumb then s.scroll.UpdateThumb() end     -- extra du Kit, facultatif
    end
    local w = s.content:GetWidth() or 0
    if w < 10 then w = max(0, cw - 6) end
    return w, changed
end

local function SetContentHeight(s, h)
    s.content:SetHeight(max(1, h))
    if s.scroll.UpdateThumb then s.scroll.UpdateThumb() end   -- extra du Kit, facultatif
end

-- Texte d'une condition (req des upgrades)
local function ReqText(req)
    if type(req) ~= "table" then return nil end
    if req.building then
        local def = ns.Econ and ns.Econ.BuildingDef and ns.Econ.BuildingDef(req.building)
        local name = def and Label("building", def) or req.building
        return L["Requiert %d × %s"]:format(req.count or 1, name)
    elseif req.bossKillsTotal then
        return L["Requiert %d %s"]:format(req.bossKillsTotal, Plural(req.bossKillsTotal, "boss vaincu", "boss vaincus"))
    elseif req.clicks then
        return L["Requiert %s clics"]:format(Num(req.clicks))
    elseif req.lifetimeGold then
        return L["Requiert %s po gagnés au total"]:format(Num(req.lifetimeGold))
    end
end

-- Description courte d'un effet au rang r (info-bulles de talents) ; BONUS_NAME traduit à l'affichage
local BONUS_NAME = { taxi = "en griffon", mount = "en monture", queue = "en file d'attente",
                     craft = "en artisanat", fish = "à la pêche" }   -- V7.5

-- nombre sans décimale inutile, virgule française (2 -> "2", 0.5 -> "0,5")
local function Dec(n)
    local s = (n == floor(n)) and tostring(floor(n)) or format("%.2f", n):gsub("0+$", ""):gsub("%.$", "")
    return Comma(s)
end
-- nom de la ressource de la classe (mana, rage, énergie...), en minuscules ; « ressource » sinon
local function ResourceName()
    if ns.F and ns.F.GetResource then
        local ok, res = pcall(ns.F.GetResource, ns.F)
        if ok and type(res) == "table" and type(res.name) == "string" then
            local s = res.name:lower():gsub("^\195\137", "\195\169")   -- string.lower ignore « É » (UTF-8) -> « é »
            return s
        end
    end
    return L["ressource"]
end
local function EffectText(e, r)
    if type(e) ~= "table" then return nil end
    r = r or 1
    local function pm(m) return L["+%s %%"]:format(Percent((m or 1) ^ r - 1)) end
    local t = e.type
    if t == "gps" then return L["%s de production"]:format(pm(e.mult))
    elseif t == "building" then
        local def = ns.Econ and ns.Econ.BuildingDef and ns.Econ.BuildingDef(e.target)
        return L["%s pour %s"]:format(pm(e.mult), def and Label("building", def) or tostring(e.target))
    elseif t == "synergy" then return L["+%s %% par unité source"]:format(Percent((e.perUnit or 0) * r))
    elseif t == "click" then return L["%s au clic"]:format(pm(e.mult))
    elseif t == "clickGps" then return L["clic +%s %% de la prod./s"]:format(Percent((e.add or 0) * r))
    elseif t == "boss" then return L["%s de dégâts aux ennemis"]:format(pm(e.mult))
    elseif t == "weak" then return L["%s au point faible"]:format(pm(e.mult))
    elseif t == "bonus" then
        local add = Comma(tostring((e.add or 0) * r))
        return L["+%s au multiplicateur %s"]:format(add, L[BONUS_NAME[e.target] or ""])
    elseif t == "rare" then return L["%s aux rares"]:format(pm(e.reward))
    elseif t == "offline" then
        return L["hors-ligne +%s %%, +%s h"]:format(Percent((e.rate or 0) * r), tostring((e.capHours or 0) * r))
    elseif t == "spell" then return L["recharge %s %%"]:format(Percent((e.cdMult or 1) ^ r - 1))
    -- V4
    elseif t == "resource" then
        local res = ResourceName()
        local parts = {}
        if e.max then parts[#parts + 1] = format("+%s %s max", Dec(e.max * r), res) end
        if e.regen then parts[#parts + 1] = format("+%s %s/s", Dec(e.regen * r), res) end
        if e.cost then parts[#parts + 1] = L["coût du clic %s %%"]:format(Percent((e.cost or 1) ^ r - 1)) end
        return table.concat(parts, ", ")
    elseif t == "crit" then
        local parts = {}
        if e.chance then parts[#parts + 1] = L["+%s %% de chance de critique"]:format(Percent(e.chance * r)) end
        if e.mult then parts[#parts + 1] = L["critiques +%s×"]:format(Dec(e.mult * r)) end
        return table.concat(parts, ", ")
    elseif t == "mobGold" then return L["%s d'or des mobs"]:format(pm(e.mult))
    elseif t == "bossTimer" then return L["+%s s au chrono des boss"]:format(Dec((e.add or 0) * r))
    elseif t == "loot" then
        if e.rarity and e.rarity ~= 1 then return L["%s de chance de butin, rareté améliorée"]:format(pm(e.chance)) end
        return L["%s de chance de butin"]:format(pm(e.chance))
    -- V5
    elseif t == "shards" then return L["%s d'éclats au prestige"]:format(pm(e.mult))
    elseif t == "relics" then return L["%s de reliques à l'Ascension"]:format(pm(e.mult))
    elseif t == "startZone" then return L["départ en zone %d après un prestige"]:format(1 + (e.add or 0) * r)
    elseif t == "startGold" then return L["or de départ : %s s de production"]:format(Dec((e.gpsSeconds or 0) * r))
    elseif t == "keepUpgrades" then return L["le prestige garde les améliorations"]
    elseif t == "autoBuy" then return L["achat automatique du meilleur bâtiment"]
    elseif t == "cap" then return L["plafond des bâtiments +%s"]:format(Dec((e.add or 0) * r))   -- V7
    elseif t == "slots" then                                                                      -- V7 §4 quinquies
        return format("+%s %s", Dec((e.add or 0) * r), e.kind == "pet" and L["mascotte active"] or L["monture active"])
    elseif t == "mythic" then
        local parts = {}
        if e.timer then parts[#parts + 1] = L["+%s s au chrono mythique"]:format(Dec(e.timer * r)) end
        if e.reward then parts[#parts + 1] = L["%s de récompenses mythiques"]:format(pm(e.reward)) end
        return table.concat(parts, ", ")
    end
end
P.EffectText = EffectText

---------------------------------------------------------------------------
-- 1. Boutique : lignes fines (32 px, icône 24), achetables en premier
---------------------------------------------------------------------------
local ROW_H, OWNED_H, ROW_GAP, SHOP_ICON = 32, 22, 3, 24
local shop = { rows = {}, ownedOpen = false }

local function ShopRow(i)
    local row = shop.rows[i]
    if row then return row end
    local K, content = Kit(), shop.s.content
    row = K.Card(content)
    row:EnableMouse(true)
    row.icon = K.Icon(row, SHOP_ICON)
    row.icon:SetPoint("LEFT", 4, 0)
    row.cost = K.Text(row, 11, "gold")
    row.cost:SetPoint("TOPRIGHT", -5, -4)
    row.cost:SetJustifyH("RIGHT")
    row.state = K.Text(row, 9, "muted")
    row.state:SetPoint("BOTTOMRIGHT", -5, 4)
    row.state:SetJustifyH("RIGHT")
    row.name = K.Text(row, 11, "text")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 5, 0)
    row.name:SetPoint("RIGHT", row.cost, "LEFT", -4, 0)
    row.desc = K.Text(row, 9, "muted")
    row.desc:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 5, 0)
    row.desc:SetPoint("RIGHT", row.state, "LEFT", -4, 0)
    row:SetScript("OnMouseUp", function(self, button)
        if button ~= "LeftButton" or not self.def or self.kind ~= "available" then return end
        if ns.F and ns.F.BuyUpgrade and ns.F:BuyUpgrade(self.def.id) then
            local name, icon = Label("upgrade", self.def)
            HideTip()
            Toast(L["Amélioration : %s"]:format(name), icon, C("green"))
            P:RefreshShop()
        end
    end)
    row:SetScript("OnEnter", function(self)
        if not self.def then return end
        local name, _, desc = Label("upgrade", self.def)
        local lines = { Line(name, "gold") }
        if desc then lines[#lines + 1] = Line(desc, { 1, 1, 1 }) end
        if self.kind ~= "owned" then lines[#lines + 1] = Line(L["Coût : %s po"]:format(Num(self.def.cost)), "gold") end
        if self.gain and self.gain > 0 then
            lines[#lines + 1] = Line(L["Gain : +%s po/s%s, rentabilisée en %s"]:format(Num(self.gain),
                (self.gpsNow and self.gpsNow > 0) and L[" (+%s %%)"]:format(Percent(self.gain / self.gpsNow)) or "",
                DurText((self.def.cost or 0) / self.gain)), "green")
        end
        if self.best then lines[#lines + 1] = Line(L["Meilleure rentabilité de la boutique"], "gold") end
        local rt = ReqText(self.def.req)
        if rt then lines[#lines + 1] = Line(rt, self.kind == "locked" and "red" or "green") end
        if self.kind == "owned" then lines[#lines + 1] = Line(L["Possédée"], "green")
        elseif self.kind == "available" then lines[#lines + 1] = Line(L["Clic : acheter"], "muted") end
        Tip(self, lines)
    end)
    row:SetScript("OnLeave", HideTip)
    shop.rows[i] = row
    return row
end

-- V7 §4 quater : deux sections, « Passif » (or passif) et « Personnage » (clic, ressource, sorts, critique…),
-- côte à côte quand la place le permet, l'une sous l'autre sinon. Classement d'après effect.type.
-- label gardé en français, traduit à l'affichage (L[sec.label]).
local PASSIVE_TYPES = { gps = true, building = true, synergy = true, mobGold = true, offline = true, bonus = true, cap = true }
local SECTIONS = { { key = "passive", label = "PASSIF" }, { key = "personal", label = "PERSONNAGE" } }
local TWO_COLS_MIN = 560          -- largeur de contenu minimale pour deux colonnes lisibles
local function EffType(def)
    local e = def.effect
    if type(e) ~= "table" then return nil end
    if e[1] and type(e[1]) == "table" then return e[1].type end   -- liste d'effets (V7.4 : « Fondations »)
    return e.type
end
local function SectionOf(def)
    local t = EffType(def)
    return (t and PASSIVE_TYPES[t]) and "passive" or "personal"
end

-- V7.4 : gain de production d'une amélioration (po/s) et rentabilité (s). Econ.UpgradeGain s'il existe,
-- sinon calcul direct : GPS avec l'amélioration moins GPS sans (Econ.GPS recalcule les effets, sans cache).
local GAIN_TYPES = { gps = true, building = true, synergy = true }
local function DurText(sec)
    local K = Kit()
    if K and K.Duration then return K.Duration(sec) end
    if sec < 60 then return L["%d s"]:format(sec) end
    if sec < 3600 then return L["%d min"]:format(floor(sec / 60 + 0.5)) end
    return L["%d h %02d"]:format(floor(sec / 3600), floor(sec % 3600 / 60))
end
local function UpgradeGain(db, def)
    local Econ = ns.Econ
    if not (Econ and def and GAIN_TYPES[EffType(def) or ""]) then return nil end
    if Econ.UpgradeGain then
        local ok, g = pcall(Econ.UpgradeGain, db, def.id)
        if ok and tonumber(g) then return tonumber(g) end
    end
    if not Econ.GPS or (db.upgrades and db.upgrades[def.id]) then return nil end
    local ok0, before = pcall(Econ.GPS, db)
    db.upgrades = db.upgrades or {}
    db.upgrades[def.id] = true
    local ok1, after = pcall(Econ.GPS, db)
    db.upgrades[def.id] = nil                       -- toujours restauré, même si le calcul a échoué
    if not (ok0 and ok1 and tonumber(before) and tonumber(after)) then return nil end
    return max(0, after - before), before
end
P.UpgradeGain = UpgradeGain
P.ShopSectionOf = SectionOf

local function BuildShop(container)
    local K = Kit()
    shop.s = MakeScroll(container, 0, function() P:RefreshShop() end)
    local content = shop.s.content
    shop.titles, shop.ownedHeaders, shop.openSec = {}, {}, {}
    for _, sec in ipairs(SECTIONS) do
        local t = K.Text(content, 10, "muted")
        t:SetText(L[sec.label])
        shop.titles[sec.key] = t
        local hdr = K.Card(content)                      -- en-tête repliable des possédées (par section)
        hdr:EnableMouse(true)
        hdr.text = K.Text(hdr, 10, "muted")
        hdr.text:SetPoint("LEFT", 6, 0)
        hdr:SetScript("OnMouseUp", function()
            shop.openSec[sec.key] = not shop.openSec[sec.key]
            P:RefreshShop()
        end)
        shop.ownedHeaders[sec.key] = hdr
    end
    shop.empty = K.Text(content, 10, "muted")
    shop.empty:SetPoint("TOP", 0, -PAD * 2)
    shop.empty:SetText(L["Aucune amélioration pour l'instant."])
end

function P:RefreshShop()
    local db, Econ, Data = DB(), ns.Econ, ns.Data
    if not (db and Econ and Data and shop.s) then return end
    local w = Sync(shop.s)
    local content = shop.s.content
    local gold = db.gold or 0
    local twoCols = w >= TWO_COLS_MIN
    local colGap = 8
    local colW = twoCols and floor((w - colGap) / 2) or w
    local stateW = max(60, floor(colW * 0.42))   -- la condition ne mange jamais toute la ligne

    -- tri par section : achetables, disponibles trop chères, verrouillées, possédées
    local groups = {}
    for _, sec in ipairs(SECTIONS) do groups[sec.key] = { afford = {}, avail = {}, locked = {}, owned = {} } end
    for _, def in ipairs(Data.UPGRADES or {}) do
        local g = groups[SectionOf(def)]
        local st = Econ.UpgradeState and Econ.UpgradeState(db, def.id) or "locked"
        if st == "owned" then g.owned[#g.owned + 1] = def
        elseif st == "available" then
            if gold >= (def.cost or 0) then g.afford[#g.afford + 1] = def else g.avail[#g.avail + 1] = def end
        else g.locked[#g.locked + 1] = def end
    end
    local byCost = function(a, b) return (a.cost or 0) < (b.cost or 0) end
    -- V7.4 : gain et rentabilité des améliorations disponibles ; achetables triées par rentabilité
    local gains, gpsNow, payback, bestId, bestPb = {}, nil, {}, nil, nil
    for _, sec in ipairs(SECTIONS) do
        for _, list in ipairs({ groups[sec.key].afford, groups[sec.key].avail }) do
            for _, def in ipairs(list) do
                local g, before = UpgradeGain(db, def)
                if g and g > 0 then
                    gains[def.id], gpsNow = g, gpsNow or before
                    payback[def.id] = (def.cost or 0) / g
                end
            end
        end
        for _, def in ipairs(groups[sec.key].afford) do
            local pb = payback[def.id]
            if pb and (not bestPb or pb < bestPb) then bestId, bestPb = def.id, pb end
        end
    end
    local byPayback = function(a, b)
        local pa, pb = payback[a.id], payback[b.id]
        if pa and pb then return pa < pb end
        if pa or pb then return pa ~= nil end            -- celles qui rapportent de la production d'abord
        return (a.cost or 0) < (b.cost or 0)
    end

    local n, total = 0, 0
    local function place(def, kind, x, y)
        n = n + 1
        local row = ShopRow(n)
        local h = kind == "owned" and OWNED_H or ROW_H
        local name, icon, desc = Label("upgrade", def)
        row.def, row.kind = def, kind
        row.gain, row.gpsNow, row.best = gains[def.id], gpsNow, (kind == "available" and def.id == bestId)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
        row:SetWidth(colW)
        row:SetHeight(h)
        row.icon:SetSize(h - 8, h - 8)
        row.icon.tex:SetTexture(icon)
        row.state:SetWidth(stateW)
        row.name:SetText(name)
        if kind == "owned" then
            row.desc:SetText(""); row.cost:SetText(""); row.state:SetText(L["possédée"])
            Color(row.name, "green"); Color(row.state, "green")
            row.icon.tex:SetDesaturated(false)
            row.icon:SetBorderColor(unpack(C("border")))
        else
            local ok = gold >= (def.cost or 0)
            row.desc:SetText(desc or "")
            row.cost:SetText(L["%s po"]:format(Num(def.cost)))
            Color(row.cost, ok and "gold" or "red")
            if kind == "available" then
                local g = gains[def.id]
                if g then        -- V7.4 : « +X po/s · 45 s » (rentabilité), la meilleure en doré
                    row.state:SetText(L["%s+%s po/s · %s"]:format(row.best and L["MEILLEURE · "] or "", Num(g),
                        DurText((def.cost or 0) / g)))
                else
                    row.state:SetText(ok and L["clic : acheter"] or L["trop cher"])
                end
                Color(row.name, ok and "gold" or "text")
                Color(row.state, row.best and "gold" or (ok and "green" or "muted"))
                row.icon.tex:SetDesaturated(false)
                if row.best then row.icon:SetBorderColor(1, 0.85, 0.25)
                else row.icon:SetBorderColor(unpack(C(ok and "accent" or "border"))) end
            else
                row.state:SetText(ReqText(def.req) or L["verrouillée"])
                Color(row.name, "muted"); Color(row.state, "muted")
                row.icon.tex:SetDesaturated(true)
                row.icon:SetBorderColor(unpack(C("border")))
            end
        end
        row:Show()
        return y + h + ROW_GAP
    end

    local yStack, maxY = 0, 0
    for i, sec in ipairs(SECTIONS) do
        local g = groups[sec.key]
        table.sort(g.afford, byPayback); table.sort(g.avail, byCost); table.sort(g.locked, byCost)
        local x = twoCols and (i - 1) * (colW + colGap) or 0
        local y = twoCols and 0 or yStack
        local title = shop.titles[sec.key]
        title:ClearAllPoints()
        title:SetPoint("TOPLEFT", content, "TOPLEFT", x + 2, -y)
        local count = #g.afford + #g.avail + #g.locked + #g.owned
        title:SetText(format("%s  (%d)", L[sec.label], count))
        Color(title, "muted")
        y = y + 14
        for _, def in ipairs(g.afford) do y = place(def, "available", x, y) end
        for _, def in ipairs(g.avail) do y = place(def, "available", x, y) end
        for _, def in ipairs(g.locked) do y = place(def, "locked", x, y) end
        local hdr = shop.ownedHeaders[sec.key]
        if #g.owned > 0 then
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            hdr:SetWidth(colW)
            hdr:SetHeight(18)
            hdr.text:SetText(L["%s Possédées (%d)"]:format(shop.openSec[sec.key] and "-" or "+", #g.owned))
            Color(hdr.text, "muted")
            hdr:Show()
            y = y + 18 + ROW_GAP
            if shop.openSec[sec.key] then for _, def in ipairs(g.owned) do y = place(def, "owned", x, y) end end
        else
            hdr:Hide()
        end
        total = total + count
        maxY = max(maxY, y)
        yStack = y + 6
    end
    for i = n + 1, #shop.rows do shop.rows[i]:Hide(); shop.rows[i].def = nil end
    shop.empty:SetShown(total == 0)
    SetContentHeight(shop.s, twoCols and maxY or yStack)
end

---------------------------------------------------------------------------
-- 2. Talents : ligne compacte en haut, 3 colonnes étroites dans le scroll, nœuds 24 px
---------------------------------------------------------------------------
local NODE, NODE_ROW_H, BRANCH_H = 24, 30, 18
local tal = { nodes = {}, heads = {} }

local function BuildTalents(container)
    local K = Kit()
    tal.shards = K.Text(container, 11, "gold")
    tal.shards:SetPoint("TOPLEFT", PAD, -PAD)
    tal.reset = K.Button(container, 84, 18, L["Réinitialiser"], "normal")
    tal.reset:SetPoint("TOPRIGHT", -PAD, -2)
    tal.confirm = K.Button(container, 72, 18, L["Confirmer"], "danger")
    tal.confirm:SetPoint("RIGHT", tal.reset, "LEFT", -4, 0)
    tal.confirm:Hide()
    tal.shards:SetPoint("RIGHT", tal.confirm, "LEFT", -4, 0)
    tal.reset:SetScript("OnClick", function()
        tal.confirm:Show()
        tal.confirmUntil = Now() + 5
        if C_Timer and C_Timer.After then C_Timer.After(5.1, function() P:RefreshTalents() end) end
    end)
    tal.confirm:SetScript("OnClick", function()
        tal.confirm:Hide(); tal.confirmUntil = nil
        if ns.F and ns.F.RespecTalents then
            local refunded = ns.F:RespecTalents() or 0
            Toast(L["Talents réinitialisés : %d %s"]:format(refunded, Plural(refunded, "éclat rendu", "éclats rendus")),
                "Interface\\Icons\\Spell_Holy_MagicalSentry", C("accent"))
        end
        P:RefreshTalents()
    end)

    tal.s = MakeScroll(container, HEAD_H, function() P:RefreshTalents() end)
    local content = tal.s.content
    for b, branch in ipairs((ns.Data and ns.Data.BRANCHES) or {}) do
        local head = K.Card(content)
        head:SetHeight(BRANCH_H)
        head.icon = K.Icon(head, 14)
        head.icon:SetPoint("LEFT", 3, 0)
        head.icon.tex:SetTexture(branch.icon)
        head.points = K.Text(head, 10, "muted")
        head.points:SetPoint("RIGHT", -4, 0)
        head.points:SetJustifyH("RIGHT")
        head.text = K.Text(head, 10, "text")
        head.text:SetPoint("LEFT", head.icon, "RIGHT", 4, 0)
        head.text:SetPoint("RIGHT", head.points, "LEFT", -2, 0)
        head.text:SetText(branch.name)
        head.branch = branch.id
        tal.heads[b] = head
    end
    for _, def in ipairs((ns.Data and ns.Data.TALENTS) or {}) do
        local node = K.Icon(content, NODE)
        node:EnableMouse(true)
        node.def = def
        node.rank = K.Text(node, 9, "text", "OUTLINE")
        node.rank:SetPoint("BOTTOMRIGHT", node, "BOTTOMRIGHT", 3, -2)
        node:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" or not ns.F or not ns.F.LearnTalent then return end
            local ok, why = ns.F:LearnTalent(self.def.id)
            if not ok and why then Toast(why, nil, C("red")) end
            P:RefreshTalents()
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
        node:SetScript("OnEnter", function(self)
            local d, db = self.def, DB()
            local name, _, desc = Label("talent", d)
            local r = (db and db.talents and db.talents[d.id]) or 0
            local lines = { Line(name, "gold"), Line(L["Rang %d/%d"]:format(r, d.maxRank or 1), { 1, 1, 1 }) }
            if desc then lines[#lines + 1] = Line(desc, { 0.9, 0.9, 0.9 }) end
            if r > 0 then
                local t = EffectText(d.effect, r)
                if t then lines[#lines + 1] = Line(L["Actuel : %s"]:format(t), "green") end
            end
            if r < (d.maxRank or 1) then
                local t = EffectText(d.effect, r + 1)
                if t then lines[#lines + 1] = Line(L["Rang suivant : %s"]:format(t), { 1, 1, 1 }) end
                lines[#lines + 1] = Line(L["Coût : %s %s"]:format(d.cost or 1, Plural(d.cost or 1, "éclat")), "gold")
                if ns.Econ and ns.Econ.CanLearnTalent and db then
                    local ok, why = ns.Econ.CanLearnTalent(db, d.id)
                    if not ok and why then lines[#lines + 1] = Line(why, "red")
                    elseif ok then lines[#lines + 1] = Line(L["Clic : apprendre"], "muted") end
                end
            end
            Tip(self, lines)
        end)
        node:SetScript("OnLeave", HideTip)
        tal.nodes[#tal.nodes + 1] = node
    end
    if P.BuildParagon then P.BuildParagon(content) end      -- V5
end

-- Placement selon la largeur réelle (refait seulement si elle change)
local function LayoutTalents()
    local w, changed = Sync(tal.s)
    if w < 30 or (not changed and w == tal.laidOut) then return end
    tal.laidOut = w
    local nb = #tal.heads
    if nb == 0 then return end
    local colW = (w - PAD * 2) / nb
    local branchIndex = {}
    for b, head in ipairs(tal.heads) do
        branchIndex[head.branch] = b
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", tal.s.content, "TOPLEFT", PAD + (b - 1) * colW + 1, 0)
        head:SetWidth(colW - 2)
    end
    -- V7 : plusieurs talents sur la même rangée d'une branche (ex. talents de plafond) -> répartis dans la colonne
    local slots = {}
    for _, node in ipairs(tal.nodes) do
        local key = (node.def.branch or "?") .. ":" .. (node.def.row or 1)
        slots[key] = (slots[key] or 0) + 1
        node.slotIndex = slots[key]
    end
    local rows = 1
    for _, node in ipairs(tal.nodes) do
        local b = branchIndex[node.def.branch] or 1
        local row = node.def.row or 1
        rows = max(rows, row)
        local n = slots[(node.def.branch or "?") .. ":" .. row]
        local cx = PAD + (b - 1) * colW + colW * (node.slotIndex - 0.5) / n
        node:ClearAllPoints()
        node:SetPoint("TOP", tal.s.content, "TOPLEFT", cx, -(BRANCH_H + 6) - (row - 1) * NODE_ROW_H)
    end
    local y = BRANCH_H + 6 + rows * NODE_ROW_H + 6
    y = P.LayoutParagon and P.LayoutParagon(tal.s.content, w, y) or y   -- V5 : section Parangon sous l'arbre
    SetContentHeight(tal.s, y)
end

function P:RefreshTalents()
    local db, Econ = DB(), ns.Econ
    if not (db and Econ and tal.s) then return end
    LayoutTalents()
    local avail = Econ.AvailableShards and Econ.AvailableShards(db) or 0
    tal.shards:SetText(L["Éclats : %s %s / %s"]:format(Num(avail), Plural(avail, "disponible"), Num(db.shards or 0)))
    Color(tal.shards, "gold")
    if tal.confirmUntil and Now() > tal.confirmUntil then tal.confirm:Hide(); tal.confirmUntil = nil end
    tal.reset:SetEnabledState((db.shardsSpent or 0) > 0)

    local perBranch = {}
    for _, node in ipairs(tal.nodes) do
        local d = node.def
        local r = (db.talents and db.talents[d.id]) or 0
        local maxR = d.maxRank or 1
        perBranch[d.branch] = (perBranch[d.branch] or 0) + r
        local _, icon = Label("talent", d)
        node.tex:SetTexture(icon)
        node.rank:SetText(format("%d/%d", r, maxR))
        local can = Econ.CanLearnTalent and Econ.CanLearnTalent(db, d.id)
        if r >= maxR then
            node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("gold"))); Color(node.rank, "gold")
        elseif can then
            node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("green"))); Color(node.rank, "green")
        elseif r > 0 then
            node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("accent"))); Color(node.rank, "text")
        else
            node.tex:SetDesaturated(true); node:SetBorderColor(unpack(C("border"))); Color(node.rank, "muted")
        end
    end
    for _, head in ipairs(tal.heads) do
        head.points:SetText(tostring(perBranch[head.branch] or 0))
    end
    if P.RefreshParagon then P.RefreshParagon() end         -- V5
end

---------------------------------------------------------------------------
-- 3. Équipement (V4 bis) : 14 emplacements en grille (14×1 ou 7×2 selon la largeur),
-- sets actifs (une ligne par set), bonus d'équipement, puis le sac. Tout dans le scroll.
---------------------------------------------------------------------------
local SLOT, CELL, CELL_GAP, LINE_H = 28, 26, 4, 13
local gear = { slots = {}, cells = {}, setLines = {} }

local function Equipped() local db = DB(); return db and db.equipped or {} end

local function ItemTip(owner, item, extra)
    local lines = {}
    for _, l in ipairs(ns.Loot.Describe(item, Equipped())) do lines[#lines + 1] = l end
    for _, l in ipairs(extra or {}) do lines[#lines + 1] = l end
    Tip(owner, lines)
end

local function BagCell(i)
    local cell = gear.cells[i]
    if cell then return cell end
    cell = Kit().Icon(gear.s.content, CELL)
    cell:EnableMouse(true)
    cell:SetScript("OnMouseUp", function(self, button)
        local item = self.item
        if button ~= "LeftButton" or not item or not ns.F then return end
        HideTip()
        if Shift() then
            local g = ns.F.SellItem and ns.F:SellItem(item.uid)
            if g and g > 0 then Toast(L["Vendu : %s (+%s po)"]:format(ns.Loot.ItemName(item), Num(g)), item.icon, C("gold")) end
        elseif ns.F.EquipItem and ns.F:EquipItem(item.uid) then
            local r, g, b = ns.Loot.RarityColor(item.rarity)
            Toast(L["Équipé : %s"]:format(ns.Loot.ItemName(item)), item.icon, { r, g, b })
        end
        P:RefreshGear()
    end)
    cell:SetScript("OnEnter", function(self)
        local item, db = self.item, DB()
        if not item then
            return Tip(self, { Line(L["Case vide"], "muted"), Line(L["Les boss lâchent du butin (35 %)."], "muted") })
        end
        local extra = { Line(" ", { 1, 1, 1 }) }
        local cur = db and db.equipped and db.equipped[item.slot]
        if cur then
            extra[#extra + 1] = Line(L["Par rapport à l'objet équipé (%s) :"]:format(ns.Loot.ItemName(cur)), "muted")
            local diff = ns.Loot.Compare and ns.Loot.Compare(item, cur) or {}
            if #diff == 0 then extra[#extra + 1] = Line(L["identique"], "muted") end
            for _, l in ipairs(diff) do extra[#extra + 1] = l end
        else
            extra[#extra + 1] = Line(L["Emplacement vide : à équiper !"], "green")
        end
        extra[#extra + 1] = Line(" ", { 1, 1, 1 })
        local value = ns.Loot.SellValue(db, item, ns.F and ns.F.GetEffects and ns.F:GetEffects())
        extra[#extra + 1] = Line(L["Clic : équiper   Maj+clic : vendre (%s po)"]:format(Num(value)), "muted")
        ItemTip(self, item, extra)
    end)
    cell:SetScript("OnLeave", HideTip)
    gear.cells[i] = cell
    return cell
end

local function BuildGear(container)
    local K = Kit()
    gear.s = MakeScroll(container, 0, function() P:RefreshGear() end)
    local content = gear.s.content
    -- les 14 emplacements (positionnés au refresh selon la largeur)
    for i, slot in ipairs((ns.Data and ns.Data.LOOT and ns.Data.LOOT.slots) or {}) do
        local icon = K.Icon(content, SLOT)
        icon:EnableMouse(true)
        icon.slot = slot
        icon:SetScript("OnEnter", function(self)
            local item = Equipped()[self.slot.id]
            if item then ItemTip(self, item, { Line(" ", { 1, 1, 1 }), Line(L["Emplacement : %s"]:format(self.slot.name), "muted") })
            else Tip(self, { Line(self.slot.name, { 1, 1, 1 }), Line(L["Aucun objet équipé"], "muted") }) end
        end)
        icon:SetScript("OnLeave", HideTip)
        gear.slots[i] = icon
    end
    -- une ligne par set porté (réserve d'autant de lignes qu'il y a de sets)
    for i = 1, #((ns.Data and ns.Data.LOOT and ns.Data.LOOT.sets) or {}) do
        local fs = K.Text(content, 10, "green")
        fs:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
        gear.setLines[i] = fs
    end
    gear.summary = K.Text(content, 10, "green")
    gear.summary:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    gear.sellJunk = K.Button(content, 104, 18, L["Vendre les verts"], "normal")
    gear.sellJunk:SetScript("OnClick", function()
        if not (ns.F and ns.F.SellJunk) then return end
        local count, g = ns.F:SellJunk(2)
        if (count or 0) > 0 then
            Toast(L["%d %s : +%s po"]:format(count, Plural(count, "objet vendu", "objets vendus"), Num(g)),
                "Interface\\Icons\\INV_Misc_Coin_02", C("gold"))
        end
        P:RefreshGear()
    end)
    gear.bagTitle = K.Text(content, 10, "muted")
    gear.bagTitle:SetPoint("RIGHT", gear.sellJunk, "LEFT", -4, 0)
end

-- Place un élément texte à la hauteur y (depuis le haut du contenu)
local function PlaceAt(region, y, x)
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", gear.s.content, "TOPLEFT", x or PAD, -y)
    if region ~= gear.sellJunk then region:SetPoint("RIGHT", gear.s.content, "RIGHT", -PAD, 0) end
end

function P:RefreshGear()
    local db, Loot, Data = DB(), ns.Loot, ns.Data
    if not (db and Loot and Data and gear.s) then return end
    local w, changed = Sync(gear.s)
    local content = gear.s.content
    local equipped = db.equipped or {}

    -- emplacements : 14 sur une ligne si ça tient, sinon 7 par ligne (ou moins si très étroit)
    local n = #gear.slots
    local step = SLOT + CELL_GAP
    local fit = max(1, floor((w - PAD * 2 + CELL_GAP) / step))
    local slotCols = (fit >= n) and n or min(fit, math.ceil(n / 2))
    local slotRows = math.ceil(n / max(1, slotCols))

    local sum = {}
    for i, icon in ipairs(gear.slots) do
        local item = equipped[icon.slot.id]
        if item then
            icon.tex:SetTexture(item.icon); icon.tex:SetDesaturated(false)
            local r, g, b = Loot.RarityColor(item.rarity)
            icon:SetBorderColor(r, g, b)
            for k, v in pairs(item.stats or {}) do sum[k] = (sum[k] or 0) + v end
        else
            icon.tex:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark"); icon.tex:SetDesaturated(true)
            icon:SetBorderColor(unpack(C("border")))
        end
    end

    -- sets portés : « Panoplie du Maître-forgeron 3/5 · (2) +10 % de production »
    local counts = Loot.SetCounts and Loot.SetCounts(equipped) or {}
    local shown = {}
    for _, set in ipairs(Data.LOOT.sets or {}) do
        local c = counts[set.id] or 0
        if c > 0 then
            local active = {}
            for _, th in ipairs(Loot.SetThresholds(set)) do
                if c >= th then active[#active + 1] = format("(%d) %s", th, Loot.EffectText(set.bonus[th])) end
            end
            shown[#shown + 1] = { text = format("%s %d/%d%s", set.name, c, #(set.slots or {}),
                #active > 0 and ("  ·  " .. table.concat(active, "  ")) or ""), on = #active > 0 }
        end
    end

    local parts = {}
    for _, st in ipairs(Loot.STATS or {}) do
        if (sum[st.key] or 0) > 0 then parts[#parts + 1] = L["+%s %% %s"]:format(Percent(sum[st.key]), L[st.label]) end
    end
    gear.summary:SetText(#parts > 0 and table.concat(parts, "  ") or L["Aucun bonus d'équipement."])
    Color(gear.summary, #parts > 0 and "green" or "muted")

    local items = db.items or {}
    local size = (Data.LOOT and Data.LOOT.bagSize) or 24
    gear.bagTitle:SetText(L["SAC %d/%d  ·  clic : équiper, Maj+clic : vendre"]:format(#items, size))
    Color(gear.bagTitle, "muted")

    local cols = max(1, floor((w - PAD * 2 + CELL_GAP) / (CELL + CELL_GAP)))
    -- mise en page refaite seulement si la largeur, le nombre de colonnes ou de sets change
    local sig = format("%d:%d:%d", slotCols, cols, #shown)
    local relayout = changed or sig ~= gear.sig
    gear.sig = sig

    if relayout then
        for i, icon in ipairs(gear.slots) do
            local r, c = floor((i - 1) / slotCols), (i - 1) % slotCols
            icon:ClearAllPoints()
            icon:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + c * step, -PAD - r * step)
        end
    end
    local y = PAD + slotRows * step + 2
    for i, fs in ipairs(gear.setLines) do
        local line = shown[i]
        if line then
            if relayout then PlaceAt(fs, y) end
            fs:SetText(line.text); Color(fs, line.on and "green" or "muted"); fs:Show()
            y = y + LINE_H
        else
            fs:Hide()
        end
    end
    if relayout then PlaceAt(gear.summary, y) end
    y = y + LINE_H + 4
    if relayout then
        gear.sellJunk:ClearAllPoints()
        gear.sellJunk:SetPoint("TOPRIGHT", content, "TOPRIGHT", -PAD, -y)
        gear.bagTitle:ClearAllPoints()
        gear.bagTitle:SetPoint("LEFT", content, "TOPLEFT", PAD, -y - 9)
        gear.bagTitle:SetPoint("RIGHT", gear.sellJunk, "LEFT", -4, 0)
    end
    y = y + 22
    gear.gridTop = y

    local hasJunk = false
    for i = 1, size do
        local cell = BagCell(i)
        if relayout or not cell.placed then
            local r, c = floor((i - 1) / cols), (i - 1) % cols
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + c * (CELL + CELL_GAP), -y - r * (CELL + CELL_GAP))
            cell.placed = true
        end
        local item = items[i]
        cell.item = item
        if item then
            cell.tex:SetTexture(item.icon); cell.tex:SetDesaturated(false)
            local r, g, b = Loot.RarityColor(item.rarity)
            cell:SetBorderColor(r, g, b)
            if (item.rarity or 2) <= 2 then hasJunk = true end
        else
            cell.tex:SetTexture(nil)
            cell:SetBorderColor(unpack(C("border")))
        end
        cell:Show()
    end
    for i = size + 1, #gear.cells do gear.cells[i]:Hide() end
    gear.sellJunk:SetEnabledState(hasJunk)
    SetContentHeight(gear.s, y + math.ceil(size / cols) * (CELL + CELL_GAP) + PAD)
end

---------------------------------------------------------------------------
-- 4. Hauts faits : bonus total sur une ligne en haut, grille compacte (28 px) dans le scroll
---------------------------------------------------------------------------
local ACH, ACH_GAP, ACH_BAR = 28, 5, 3
local ach = { cells = {} }

local function BuildAchievements(container)
    local K = Kit()
    ach.total = K.Text(container, 11, "gold")
    ach.total:SetPoint("TOPLEFT", PAD, -PAD)
    ach.total:SetPoint("RIGHT", container, "RIGHT", -PAD, 0)
    ach.s = MakeScroll(container, HEAD_H, function() P:RefreshAchievements() end)
    for i, def in ipairs((ns.Data and ns.Data.ACHIEVEMENTS) or {}) do
        local cell = K.Icon(ach.s.content, ACH)
        cell:EnableMouse(true)
        cell.def = def
        cell.tex:SetTexture(def.icon)
        cell.bar = K.Bar(ach.s.content, ACH, ACH_BAR, "accent")
        cell.bar:SetPoint("TOP", cell, "BOTTOM", 0, -1)
        if cell.bar.text then cell.bar.text:SetText(""); cell.bar.text:Hide() end
        cell:SetScript("OnEnter", function(self)
            local d, db = self.def, DB()
            local done = db and db.achievements and db.achievements[d.id]
            local lines = { Line(d.name, "gold"), Line(d.desc or "", { 1, 1, 1 }) }
            if done then
                lines[#lines + 1] = Line(L["Obtenu"], "green")
            elseif db and ns.Econ and ns.Econ.Stat then
                local v = ns.Econ.Stat(db, d.stat) or 0
                lines[#lines + 1] = Line(L["Progression : %s / %s"]:format(Num(min(v, d.value)), Num(d.value)), "muted")
            end
            lines[#lines + 1] = Line(L["Récompense : +%s %% de production"]:format(Percent(d.reward or 0)), "green")
            Tip(self, lines)
        end)
        cell:SetScript("OnLeave", HideTip)
        ach.cells[i] = cell
    end
end

function P:RefreshAchievements()
    local db, Econ = DB(), ns.Econ
    if not (db and Econ and ach.s) then return end
    local w, changed = Sync(ach.s)
    local step = ACH + ACH_GAP
    local cols = max(1, floor((w - PAD * 2 + ACH_GAP) / step))
    local got, total, bonus = 0, #ach.cells, 0
    for i, cell in ipairs(ach.cells) do
        local d = cell.def
        if changed or cols ~= ach.cols then
            local r, c = floor((i - 1) / cols), (i - 1) % cols
            cell:ClearAllPoints()
            cell:SetPoint("TOPLEFT", ach.s.content, "TOPLEFT", PAD + c * step, -2 - r * (step + ACH_BAR))
        end
        if db.achievements and db.achievements[d.id] then
            got, bonus = got + 1, bonus + (d.reward or 0)
            cell.tex:SetDesaturated(false)
            cell:SetBorderColor(unpack(C("gold")))
            cell.bar:SetProgress(1); cell.bar:SetAlpha(0.35)
        else
            cell.tex:SetDesaturated(true)
            cell:SetBorderColor(unpack(C("border")))
            local v = Econ.Stat and Econ.Stat(db, d.stat) or 0
            cell.bar:SetProgress(max(0, min(1, v / max(d.value or 1, 1e-9))))
            cell.bar:SetAlpha(1)
        end
    end
    ach.cols = cols
    SetContentHeight(ach.s, math.ceil(total / cols) * (step + ACH_BAR) + 4)
    ach.total:SetText(L["Hauts faits : %d/%d   ·   bonus +%s %% de production"]:format(got, total, Percent(bonus)))
    Color(ach.total, "gold")
end

---------------------------------------------------------------------------
-- V5. Parangon (dans l'onglet Talents), Ascension, Mythique, Collection
---------------------------------------------------------------------------
local function Eff() return ns.F and ns.F.GetEffects and ns.F:GetEffects() or nil end
local function Call(obj, fn, ...)            -- appel protégé d'une fonction facultative de ns.F / ns.Econ
    if obj and type(obj[fn]) == "function" then
        local ok, a, b, c = pcall(obj[fn], ...)
        if ok then return a, b, c end
    end
end
local function PlayerName()
    local n = UnitName and UnitName("player")
    return (type(n) == "string" and n ~= "") and n or L["Toi"]
end

-- 5.1 Parangon : cartes compactes (icône + rang/coût + effet total), 2 colonnes ou plus selon la largeur
local PARA_H, PARA_GAP = 30, 3
local para = { cards = {} }

function P.BuildParagon(content)
    local K = Kit()
    para.title = K.Text(content, 10, "muted")
    para.title:SetText(L["PARANGON"])
    para.lock = K.Text(content, 10, "muted")
    para.lock:SetText(L["Termine l'arbre pour débloquer le Parangon (rangs infinis)."])
    for i, def in ipairs((ns.Data and ns.Data.PARAGON) or {}) do
        local card = K.Card(content)
        card:EnableMouse(true)
        card:SetHeight(PARA_H)
        card.def = def
        card.icon = K.Icon(card, PARA_H - 6)
        card.icon:SetPoint("LEFT", 3, 0)
        card.icon.tex:SetTexture(def.icon)
        card.top = K.Text(card, 10, "text")
        card.top:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 4, 0)
        card.top:SetPoint("RIGHT", card, "RIGHT", -3, 0)
        card.bottom = K.Text(card, 9, "green")
        card.bottom:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 4, 0)
        card.bottom:SetPoint("RIGHT", card, "RIGHT", -3, 0)
        card:SetScript("OnMouseUp", function(self, button)
            if button ~= "LeftButton" then return end
            local ok, why = Call(ns.F, "LearnParagon", ns.F, self.def.id)
            if not ok and why then Toast(why, nil, C("red")) end
            P:RefreshTalents()
            if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
        end)
        card:SetScript("OnEnter", function(self)
            local d, db = self.def, DB()
            local r = (db and db.paragon and db.paragon[d.id]) or 0
            local cost = Call(ns.Econ, "ParagonCost", d.id, r) or 0
            local lines = { Line(d.name, "gold"), Line(L["Rang %d (sans plafond)"]:format(r), { 1, 1, 1 }) }
            if d.desc then lines[#lines + 1] = Line(d.desc, { 0.9, 0.9, 0.9 }) end
            if r > 0 then lines[#lines + 1] = Line(L["Total : %s"]:format(EffectText(d.effect, r) or "?"), "green") end
            lines[#lines + 1] = Line(L["Rang suivant : %s"]:format(EffectText(d.effect, r + 1) or "?"), { 1, 1, 1 })
            lines[#lines + 1] = Line(L["Coût : %s %s"]:format(Num(cost), Plural(cost, "éclat")), "gold")
            if db and not Call(ns.Econ, "TalentsMaxed", db) then
                lines[#lines + 1] = Line(L["Termine l'arbre de talents pour débloquer le Parangon."], "red")
            else
                lines[#lines + 1] = Line(L["Clic : apprendre"], "muted")
            end
            Tip(self, lines)
        end)
        card:SetScript("OnLeave", HideTip)
        para.cards[i] = card
    end
end

-- Place la section à partir de y ; renvoie le y du bas
function P.LayoutParagon(content, w, y)
    if not para.title then return y end
    para.title:ClearAllPoints(); para.title:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
    para.lock:ClearAllPoints()
    para.lock:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(y + 13))
    para.lock:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    y = y + 28
    local cols = max(1, floor((w - PAD * 2) / 170))
    local colW = (w - PAD * 2 - (cols - 1) * PARA_GAP) / cols
    for i, card in ipairs(para.cards) do
        local r, c = floor((i - 1) / cols), (i - 1) % cols
        card:ClearAllPoints()
        card:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + c * (colW + PARA_GAP), -y - r * (PARA_H + PARA_GAP))
        card:SetWidth(colW)
    end
    return y + math.ceil(#para.cards / cols) * (PARA_H + PARA_GAP) + PAD
end

function P.RefreshParagon()
    local db = DB()
    if not (db and para.title) then return end
    local open = Call(ns.Econ, "TalentsMaxed", db) and true or false
    para.lock:SetText(open and L["Rangs infinis : chaque rang coûte un peu plus cher."] or L["Termine l'arbre pour débloquer le Parangon (rangs infinis)."])
    Color(para.lock, open and "gold" or "muted"); Color(para.title, "muted")
    local avail = Call(ns.Econ, "AvailableShards", db) or 0
    for _, card in ipairs(para.cards) do
        local d = card.def
        local r = (db.paragon and db.paragon[d.id]) or 0
        local cost = Call(ns.Econ, "ParagonCost", d.id, r) or 0
        card.top:SetText(L["%s  ·  rang %d  ·  %s %s"]:format(d.name, r, Num(cost), Plural(cost, "éclat")))
        card.bottom:SetText(r > 0 and L["Total : %s"]:format(EffectText(d.effect, r) or "") or (d.desc or ""))
        card.icon.tex:SetDesaturated(not open)
        local afford = open and avail >= cost
        card.icon:SetBorderColor(unpack(C(afford and "green" or (r > 0 and "accent" or "border"))))
        Color(card.top, open and (afford and "gold" or "text") or "muted")
        Color(card.bottom, r > 0 and "green" or "muted")
    end
end

-- 5.2 Arbre générique (reliques) : colonnes par branche, nœuds par rangée
local function BuildTree(t, content, branches, defs, rankOf, onClick, onTip)
    local K = Kit()
    t.heads, t.nodes = {}, {}
    for b, branch in ipairs(branches or {}) do
        local head = K.Card(content)
        head:SetHeight(BRANCH_H)
        head.icon = K.Icon(head, 14); head.icon:SetPoint("LEFT", 3, 0); head.icon.tex:SetTexture(branch.icon)
        head.text = K.Text(head, 10, "text"); head.text:SetPoint("LEFT", head.icon, "RIGHT", 4, 0)
        head.text:SetPoint("RIGHT", head, "RIGHT", -3, 0); head.text:SetText(branch.name)
        head.branch = branch.id
        t.heads[b] = head
    end
    for _, def in ipairs(defs or {}) do
        local node = K.Icon(content, NODE)
        node:EnableMouse(true)
        node.def = def
        node.tex:SetTexture(def.icon)
        node.rank = K.Text(node, 9, "text", "OUTLINE")
        node.rank:SetPoint("BOTTOMRIGHT", node, "BOTTOMRIGHT", 3, -2)
        node:SetScript("OnMouseUp", function(self, button) if button == "LeftButton" then onClick(self) end end)
        node:SetScript("OnEnter", onTip)
        node:SetScript("OnLeave", HideTip)
        t.nodes[#t.nodes + 1] = node
    end
end

local function LayoutTree(t, content, w, y)
    local nb = #t.heads
    if nb == 0 then return y end
    local colW = (w - PAD * 2) / nb
    local idx = {}
    for b, head in ipairs(t.heads) do
        idx[head.branch] = b
        head:ClearAllPoints()
        head:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + (b - 1) * colW + 1, -y)
        head:SetWidth(colW - 2)
    end
    -- plusieurs nœuds sur la même rangée d'une branche : répartis dans la colonne
    local slots = {}
    for _, node in ipairs(t.nodes) do
        local key = (node.def.branch or "?") .. ":" .. (node.def.row or 1)
        slots[key] = (slots[key] or 0) + 1
        node.slotIndex = slots[key]
    end
    local rows = 1
    for _, node in ipairs(t.nodes) do
        local b, row = idx[node.def.branch] or 1, node.def.row or 1
        rows = max(rows, row)
        local n = slots[(node.def.branch or "?") .. ":" .. row]
        local cx = PAD + (b - 1) * colW + colW * (node.slotIndex - 0.5) / n
        node:ClearAllPoints()
        node:SetPoint("TOP", content, "TOPLEFT", cx, -(y + BRANCH_H + 6) - (row - 1) * NODE_ROW_H)
    end
    return y + BRANCH_H + 6 + rows * NODE_ROW_H + PAD
end

local function TreeNodeStyle(node, r, maxR, can)
    node.rank:SetText(format("%d/%d", r, maxR))
    if r >= maxR then
        node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("gold"))); Color(node.rank, "gold")
    elseif can then
        node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("green"))); Color(node.rank, "green")
    elseif r > 0 then
        node.tex:SetDesaturated(false); node:SetBorderColor(unpack(C("accent"))); Color(node.rank, "text")
    else
        node.tex:SetDesaturated(true); node:SetBorderColor(unpack(C("border"))); Color(node.rank, "muted")
    end
end

-- 5.3 Onglet Ascension
local asc = { tree = {} }

local function EnsureAscendPopups()
    if not StaticPopupDialogs or StaticPopupDialogs.FLYANDFORGE_ASCEND1 then return end
    StaticPopupDialogs.FLYANDFORGE_ASCEND1 = {
        text = "Ascension : tu gagneras %s.\n\nTu perdras : talents, éclats et parangon (en plus du prestige habituel).",
        button1 = "Continuer", button2 = "Annuler", timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        OnAccept = function()   -- textes traduits posés juste avant StaticPopup_Show
            local d2 = StaticPopupDialogs.FLYANDFORGE_ASCEND2
            d2.text = L["Vraiment ? Cette Ascension ne peut pas être annulée."]
            d2.button1, d2.button2 = L["Ascension !"], L["Annuler"]
            if StaticPopup_Show then StaticPopup_Show("FLYANDFORGE_ASCEND2") end
        end,
    }
    StaticPopupDialogs.FLYANDFORGE_ASCEND2 = {
        text = "Vraiment ? Cette Ascension ne peut pas être annulée.",
        button1 = "Ascension !", button2 = "Annuler", timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
        OnAccept = function()
            local gained = Call(ns.F, "Ascend", ns.F)
            if gained and gained > 0 then
                Toast(L["Ascension ! +%d %s"]:format(gained, Plural(gained, "relique")), "Interface\\Icons\\Spell_Holy_SurgeOfLight", C("gold"))
            end
            P:RefreshAscension()
        end,
    }
end

local function RelicTip(self)
    local d, db = self.def, DB()
    local r = (db and db.relicTree and db.relicTree[d.id]) or 0
    local lines = { Line(d.name, "gold"), Line(L["Rang %d/%d"]:format(r, d.maxRank or 1), { 1, 1, 1 }) }
    if d.desc then lines[#lines + 1] = Line(d.desc, { 0.9, 0.9, 0.9 }) end
    if r > 0 then lines[#lines + 1] = Line(L["Actuel : %s"]:format(EffectText(d.effect, r) or ""), "green") end
    if r < (d.maxRank or 1) then
        lines[#lines + 1] = Line(L["Coût : %s %s"]:format(d.cost or 1, Plural(d.cost or 1, "relique")), "gold")
        local ok, why = Call(ns.Econ, "CanLearnRelic", db, d.id)
        if not ok and why then lines[#lines + 1] = Line(why, "red")
        elseif ok then lines[#lines + 1] = Line(L["Clic : apprendre"], "muted") end
    end
    Tip(self, lines)
end

local function BuildAscension(container)
    local K = Kit()
    asc.s = MakeScroll(container, 0, function() P:RefreshAscension() end)
    local content = asc.s.content
    asc.relics = K.Text(content, 11, "gold")
    asc.relics:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -PAD)
    asc.relics:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    asc.button = K.Button(content, 120, 26, L["Ascension"], "accent")
    asc.button:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 16))
    asc.button:SetScript("OnClick", function()
        local db = DB()
        local ok, why = Call(ns.Econ, "CanAscend", db)
        if not ok then return Toast(why or L["Ascension impossible pour l'instant."], nil, C("red")) end
        EnsureAscendPopups()
        local n = Call(ns.Econ, "AscensionRelics", db, Eff()) or 0
        local d1 = StaticPopupDialogs and StaticPopupDialogs.FLYANDFORGE_ASCEND1
        if d1 then   -- textes traduits posés juste avant StaticPopup_Show
            d1.text = L["Ascension : tu gagneras %s.\n\nTu perdras : talents, éclats et parangon (en plus du prestige habituel)."]
            d1.button1, d1.button2 = L["Continuer"], L["Annuler"]
        end
        if StaticPopup_Show then
            StaticPopup_Show("FLYANDFORGE_ASCEND1", format("%d %s", n, Plural(n, "relique")))
        end
    end)
    asc.preview = K.Text(content, 10, "text")
    asc.preview:SetPoint("TOPLEFT", asc.button, "TOPRIGHT", 6, -1)
    asc.preview:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    asc.preview2 = K.Text(content, 9, "muted")
    asc.preview2:SetPoint("TOPLEFT", asc.preview, "BOTTOMLEFT", 0, -2)
    asc.preview2:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    BuildTree(asc.tree, content, ns.Data and ns.Data.RELIC_BRANCHES, ns.Data and ns.Data.RELICS,
        nil,
        function(node)
            local ok, why = Call(ns.F, "LearnRelic", ns.F, node.def.id)
            if not ok and why then Toast(why, nil, C("red")) end
            P:RefreshAscension()
            if node:IsMouseOver() then RelicTip(node) end
        end, RelicTip)
end

function P:RefreshAscension()
    local db = DB()
    if not (db and asc.s) then return end
    local w, changed = Sync(asc.s)
    if changed or not asc.laidOut then
        asc.laidOut = true
        SetContentHeight(asc.s, LayoutTree(asc.tree, asc.s.content, w, PAD + 50))
    end
    local total, spent = db.relics or 0, db.relicsSpent or 0
    asc.relics:SetText(L["Reliques des Titans : %d %s / %d   ·   Ascensions : %d"]:format(
        total - spent, Plural(total - spent, "disponible"), total, db.ascensions or 0))
    Color(asc.relics, "gold")
    local ok, why = Call(ns.Econ, "CanAscend", db)
    local n = Call(ns.Econ, "AscensionRelics", db, Eff()) or 0
    asc.button:SetEnabledState(ok and true or false)
    if ok then
        asc.preview:SetText(L["Tu gagneras %d %s."]:format(n, Plural(n, "relique")))
        Color(asc.preview, "green")
    else
        local minS = ns.Data and ns.Data.ASCENSION and ns.Data.ASCENSION.minShards or 60
        asc.preview:SetText(why or L["Il faut %d éclats ou l'arbre de talents complet."]:format(minS))
        Color(asc.preview, "muted")
    end
    local pending = Call(ns.Econ, "PrestigeShards", db) or 0
    if ok and pending >= 1 then
        asc.preview2:SetText(L["Fais un prestige juste avant (+%d %s) pour convertir l'or de cette partie en éclats. Tu perdras : talents, éclats, parangon."]:format(
            pending, Plural(pending, "éclat")))
        Color(asc.preview2, "gold")
    else
        asc.preview2:SetText(L["Tu perdras : talents, éclats, parangon. Tu gardes : reliques, objets, hauts faits, collection."])
        Color(asc.preview2, "muted")
    end
    for _, node in ipairs(asc.tree.nodes) do
        local d = node.def
        local r = (db.relicTree and db.relicTree[d.id]) or 0
        TreeNodeStyle(node, r, d.maxRank or 1, Call(ns.Econ, "CanLearnRelic", db, d.id))
    end
end

-- 5.4 Onglet Mythique
local myth = { affixes = {} }

local function RarityName(r)
    local c = ns.Loot and ns.Loot.RARITY and ns.Loot.RARITY[r]
    return c and L[c.label] or "?"
end
local function MythicRarityMin(key)
    local at = ns.Data and ns.Data.MYTHIC and ns.Data.MYTHIC.reward and ns.Data.MYTHIC.reward.rarityMinAt or {}
    local best, bestKey = 2, -1
    for k, r in pairs(at) do if key >= k and k > bestKey then best, bestKey = r, k end end
    return best
end

local function BuildMythic(container)
    local K = Kit()
    myth.s = MakeScroll(container, 0, function() P:RefreshMythic() end)
    local content = myth.s.content
    myth.status = K.Text(content, 11, "gold")
    myth.status:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -PAD)
    myth.status:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    myth.button = K.Button(content, 140, 24, L["Lancer la clé"], "accent")
    myth.button:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 16))
    myth.button:SetScript("OnClick", function()
        local m = Call(ns.F, "GetMythic", ns.F) or {}
        if m.active then
            Call(ns.F, "AbandonMythic", ns.F)
        else
            local ok, why = Call(ns.F, "StartMythic", ns.F)
            if not ok and why then Toast(why, nil, C("red")) end
        end
        P:RefreshMythic()
    end)
    myth.progress = K.Text(content, 10, "text")
    myth.progress:SetPoint("LEFT", myth.button, "RIGHT", 6, 0)
    myth.progress:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    myth.affixTitle = K.Text(content, 10, "muted")
    myth.affixTitle:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 46))
    myth.affixNames = K.Text(content, 10, "text")
    myth.affixNames:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 88))
    myth.affixNames:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    myth.reward = K.Text(content, 10, "green")
    myth.reward:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 104))
    myth.reward:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    myth.rules = K.Text(content, 9, "muted")
    myth.rules:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 118))
    myth.rules:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    myth.rules2 = K.Text(content, 9, "muted")
    myth.rules2:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -(PAD + 130))
    myth.rules2:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
    for i = 1, 4 do   -- au plus 4 affixes (MYTHIC.affixAt)
        local icon = K.Icon(content, 24)
        icon:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + (i - 1) * 28, -(PAD + 60))
        icon:EnableMouse(true)
        icon:SetScript("OnEnter", function(self)
            if self.def then Tip(self, { Line(self.def.name, "gold"), Line(self.def.desc or "", { 1, 1, 1 }) }) end
        end)
        icon:SetScript("OnLeave", HideTip)
        myth.affixes[i] = icon
    end
    SetContentHeight(myth.s, PAD + 146)
end

function P:RefreshMythic()
    local db = DB()
    if not (db and myth.s) then return end
    Sync(myth.s)
    local M = (ns.Data and ns.Data.MYTHIC) or {}
    local m = Call(ns.F, "GetMythic", ns.F) or {}
    local key = m.key or (db.mythic and db.mythic.key) or M.minKey or 2
    myth.status:SetText(L["Clé actuelle : +%d   ·   Record : +%d   ·   Tenues : %d / %d"]:format(key, m.best or 0, m.timed or 0, m.runs or 0))
    Color(myth.status, "gold")

    if not m.unlocked then
        local maxZone = db.counters and db.counters.maxZone or 0
        myth.button:SetText(L["Verrouillé"])
        myth.button:SetEnabledState(false)
        myth.progress:SetText(L["Atteins la zone %d pour débloquer (record : zone %d)."]:format(M.unlockZone or 20, maxZone))
        Color(myth.progress, "muted")
    elseif m.active then
        myth.button:SetText(L["Abandonner"])
        if myth.button.SetStyle then myth.button:SetStyle("danger") end
        myth.button:SetEnabledState(true)
        local e = Call(ns.F, "GetEnemy", ns.F)
        local r = e and e.mythic
        if r then
            local dname = type(r.dungeon) == "table" and r.dungeon.name or tostring(r.dungeon or "")
            local left = max(0, (r.ends or 0) - Now())
            myth.progress:SetText(L["%s +%d : %d/%d mobs, %d:%02d restant"]:format(dname, r.key or key,
                r.mobsDone or 0, r.mobsTotal or (M.mobs or 40), floor(left / 60), floor(left % 60)))
        else
            myth.progress:SetText(L["Course en cours…"])
        end
        Color(myth.progress, "text")
    else
        myth.button:SetText(L["Lancer la clé +%d"]:format(key))
        if myth.button.SetStyle then myth.button:SetStyle("accent") end
        myth.button:SetEnabledState(true)
        myth.progress:SetText(L["%d mobs puis le boss, en %d s."]:format(M.mobs or 40, M.timer or 180))
        Color(myth.progress, "muted")
    end

    local affixes = m.affixes or {}
    myth.affixTitle:SetText(L["AFFIXES DE LA SEMAINE (+%d)"]:format(key))
    Color(myth.affixTitle, "muted")
    local names = {}
    for i, icon in ipairs(myth.affixes) do
        local def = affixes[i]
        icon.def = def
        if def then
            icon.tex:SetTexture(def.icon); icon:SetBorderColor(unpack(C("red"))); icon:Show()
            names[#names + 1] = def.name
        else
            icon:Hide()
        end
    end
    myth.affixNames:SetText(#names > 0 and table.concat(names, ", ") or L["Aucun affixe à ce niveau."])
    Color(myth.affixNames, #names > 0 and "text" or "muted")

    local rw = M.reward or {}
    local secs = min((rw.gpsSeconds or 120) * (1 + (rw.perLevel or 0) * max(0, key - (M.minKey or 2))), rw.maxGpsSeconds or 240)
    local gold = secs * (Call(ns.Econ, "GPS", db, 1, Eff()) or 0)
    local tier = floor(key * (rw.itemTierPerKey or 0))
    local nItems = (rw.bonusItemAt and key >= rw.bonusItemAt) and 2 or 1
    myth.reward:SetText(L["Récompense : %d %s %s min. (palier %d%s) + ~%s po"]:format(
        nItems, Plural(nItems, "objet"), RarityName(MythicRarityMin(key)), tier,
        (rw.setChanceMult or 1) > 1 and format(", sets ×%s", Dec(rw.setChanceMult)) or "", Num(gold)))
    Color(myth.reward, "green")
    local up = M.upgrade or {}
    local parts = {}
    for _, u in ipairs(up) do parts[#parts + 1] = L["≤ %d %% du chrono : +%d"]:format(floor((u.ratio or 1) * 100 + 0.5), u.levels or 1) end
    myth.rules:SetText(table.concat(parts, "  ·  "))
    myth.rules2:SetText(L["Hors délai : clé -%d (or seulement). Abandon : clé -1."]:format(M.failLevels or 1))
end

-- 5.5 Onglet Collection
local COL_ICON, COL_GAP = 28, 5
local KINDS = {
    { key = "mounts", kind = "mount", label = "MONTURES" },
    { key = "pets",   kind = "pet",   label = "MASCOTTES" },
    { key = "titles", kind = "title", label = "TITRES" },
}
local col = { sections = {} }   -- KINDS[].label, STYLE_LABEL, KIND_PLURAL : traduits à l'affichage

local function SourceText(src)
    if type(src) ~= "table" then return L["Source inconnue"] end
    local D = ns.Data or {}
    local function find(list, id) for _, d in ipairs(list or {}) do if d.id == id then return d end end end
    local pct = src.chance and L[", %s %%"]:format(Percent(src.chance)) or ""
    if src.type == "rare" then local d = find(D.RARES, src.rareId); return L["Rare : %s%s"]:format(d and d.name or "?", pct)
    elseif src.type == "boss" then local d = find(D.BOSSES, src.bossId); return L["Boss : %s%s"]:format(d and d.name or "?", pct)
    elseif src.type == "achievement" then local d = find(D.ACHIEVEMENTS, src.id); return L["Haut fait : %s"]:format(d and d.name or "?")
    elseif src.type == "mythic" then return L["Finir une clé +%d dans le temps"]:format(src.level or 2)
    elseif src.type == "zone" then return L["Atteindre la zone %d"]:format(src.zone or 1)
    elseif src.type == "ascension" then return format("%d %s", src.count or 1, Plural(src.count or 1, "Ascension"))
    elseif src.type == "prestige" then return format("%d %s", src.count or 1, Plural(src.count or 1, "prestige"))
    elseif src.type == "paragon" then return L["%d rangs de Parangon"]:format(src.ranks or 1)
    end
    return L["Source inconnue"]
end
P.SourceText = SourceText

-- V6 : couleur d'un titre (color explicite, sinon rareté 1-5 : blanc, vert, bleu, violet, orange)
local TITLE_RARITY = { { 1, 1, 1 }, { 0.12, 1, 0 }, { 0, 0.44, 0.87 }, { 0.64, 0.21, 0.93 }, { 1, 0.5, 0 } }
local function TitleColor(def)
    if type(def.color) == "table" then return def.color end
    return TITLE_RARITY[def.rarity or 1] or TITLE_RARITY[1]
end
P.TitleColor = TitleColor
local STYLE_LABEL = { glow = "titre lumineux", gradient = "titre en dégradé" }

local function ItemName(sec, def)
    if sec.kind == "title" then return ((def.name or "%s"):gsub("%%s", PlayerName())) end
    return def.name
end

-- V7 §4 quinquies : éléments actifs (1 ou 2 montures et mascottes, 1 titre), impossibles à rater.
local KIND_PLURAL = { mount = "Montures actives", pet = "Mascottes actives" }

local function ActiveList(kind)
    local list = Call(ns.F, "GetActive", ns.F, kind)
    if type(list) == "table" then return list end
    local db = DB()
    local v = db and db.active and db.active[kind]
    if type(v) == "table" then return v end
    return v ~= nil and { v } or {}
end
local function IsActive(kind, id)
    if ns.F and ns.F.IsActive then
        local ok, r = pcall(ns.F.IsActive, ns.F, kind, id)
        if ok then return r and true or false end
    end
    for _, v in ipairs(ActiveList(kind)) do if v == id then return true end end
    return false
end
local function ActiveSlots(kind)
    if kind == "title" then return 1 end
    local db = DB()
    local n = db and Call(ns.Econ, "ActiveSlots", db, Eff(), kind)
    return tonumber(n) or 1
end
local function Owned(sec, id)
    local db = DB()
    return db and db.collection and db.collection[sec.key] and db.collection[sec.key][id] and true or false
end

local function BuildCollection(container)
    local K = Kit()
    col.total = K.Text(container, 10, "gold")
    col.total:SetPoint("TOPLEFT", PAD, -PAD)
    col.total:SetPoint("RIGHT", container, "RIGHT", -PAD, 0)
    col.s = MakeScroll(container, HEAD_H, function() P:RefreshCollection() end)
    local content = col.s.content
    for si, sec in ipairs(KINDS) do
        local section = { def = sec, icons = {} }
        section.title = K.Text(content, 10, "muted")
        section.title:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
        for i, def in ipairs((ns.Data and ns.Data.COLLECTIONS and ns.Data.COLLECTIONS[sec.key]) or {}) do
            local icon = K.Icon(content, COL_ICON)
            icon:EnableMouse(true)
            icon.def, icon.sec = def, sec
            icon.tex:SetTexture(def.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            -- halo doré derrière l'icône (cadre épais + fond doré) quand l'élément est actif
            icon.glow = content:CreateTexture(nil, "BACKGROUND")
            icon.glow:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 3)
            icon.glow:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
            icon.glow:SetColorTexture(1, 0.78, 0.2, 0.55)
            icon.glow:Hide()
            icon.badge = K.Text(icon, 8, "gold", "OUTLINE")
            icon.badge:SetPoint("BOTTOM", icon, "BOTTOM", 0, 1)
            icon.badge:SetJustifyH("CENTER")
            icon.badge:SetText(L["ACTIF"])
            icon.badge:Hide()
            icon:SetScript("OnMouseUp", function(self, button)
                if button ~= "LeftButton" or not Owned(self.sec, self.def.id) then return end
                Call(ns.F, "SetActive", ns.F, self.sec.kind, self.def.id)   -- bascule (activer / retirer)
                P:RefreshCollection()
                if self:IsMouseOver() then self:GetScript("OnEnter")(self) end
            end)
            icon:SetScript("OnEnter", function(self)
                local sc, d = self.sec, self.def
                local owned, active = Owned(sc, d.id), IsActive(sc.kind, d.id)
                local nameColor = owned and "gold" or "muted"
                if sc.kind == "title" then nameColor = owned and TitleColor(d) or { 0.5, 0.5, 0.5 } end
                local lines = { Line(ItemName(sc, d), nameColor) }
                if active then lines[#lines + 1] = Line(L["ACTIF"], "gold") end
                if sc.kind == "title" and d.style and STYLE_LABEL[d.style] then
                    lines[#lines + 1] = Line(L[STYLE_LABEL[d.style]], TitleColor(d))
                end
                lines[#lines + 1] = Line(L["Bonus possédé : %s"]:format(EffectText(d.bonus, 1) or "?"), owned and "green" or "muted")
                if d.activeBonus then
                    lines[#lines + 1] = Line(L["Bonus actif : %s"]:format(EffectText(d.activeBonus, 1) or "?"),
                        active and "green" or { 0.55, 0.55, 0.55 })
                end
                if owned then
                    local full = not active and sc.kind ~= "title" and #ActiveList(sc.kind) >= ActiveSlots(sc.kind)
                    lines[#lines + 1] = Line(active and L["Clic : retirer"] or (full and L["Clic : activer (remplace le plus ancien)"] or L["Clic : activer"]), "muted")
                else
                    lines[#lines + 1] = Line(SourceText(d.source), "red")
                end
                Tip(self, lines)
            end)
            icon:SetScript("OnLeave", HideTip)
            section.icons[i] = icon
        end
        col.sections[si] = section
    end
end

function P:RefreshCollection()
    local db = DB()
    if not (db and col.s) then return end
    local w, changed = Sync(col.s)
    local content = col.s.content
    local step = COL_ICON + COL_GAP + 2          -- +2 : place pour le halo
    local cols = max(1, floor((w - PAD * 2 + COL_GAP) / step))
    if changed or cols ~= col.cols then
        col.cols = cols
        local y = 2
        for _, section in ipairs(col.sections) do
            section.title:ClearAllPoints()
            section.title:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
            section.title:SetPoint("RIGHT", content, "RIGHT", -PAD, 0)
            y = y + 16
            for i, icon in ipairs(section.icons) do
                local r, c = floor((i - 1) / cols), (i - 1) % cols
                icon:ClearAllPoints()
                icon:SetPoint("TOPLEFT", content, "TOPLEFT", PAD + 3 + c * step, -y - 3 - r * step)
            end
            y = y + math.ceil(#section.icons / cols) * step + 8
        end
        SetContentHeight(col.s, y)
    end
    -- possession, actifs, bonus total
    local got, total = 0, 0
    local agg = { gps = 1, click = 1, boss = 1, mobGold = 1 }
    local others = 0
    for _, section in ipairs(col.sections) do
        local sec = section.def
        local n, activeNames = 0, {}
        for _, icon in ipairs(section.icons) do
            total = total + 1
            local d = icon.def
            local has, act = Owned(sec, d.id), IsActive(sec.kind, d.id)
            if has then
                got, n = got + 1, n + 1
                for _, b in ipairs({ d.bonus or {}, act and d.activeBonus or {} }) do
                    if agg[b.type] and b.mult then agg[b.type] = agg[b.type] * b.mult elseif b.type then others = others + 1 end
                end
            end
            if act then activeNames[#activeNames + 1] = ItemName(sec, d) end
            icon.tex:SetDesaturated(not has)
            icon:SetAlpha(has and 1 or 0.45)
            icon.glow:SetShown(act)
            icon.badge:SetShown(act)
            if act then
                icon:SetBorderColor(1, 0.85, 0.25)
            else
                icon:SetBorderColor(1, 1, 1, 0.12)     -- neutre : simple cadre, sans lueur (possédé inactif / non possédé)
            end
        end
        if sec.kind == "title" then
            section.title:SetText(L["TITRE : %s   ·   possédés %d/%d"]:format(
                activeNames[1] or L["aucun"], n, #section.icons))
        else
            section.title:SetText(L["%s %d/%d   ·   possédées %d/%d"]:format(L[KIND_PLURAL[sec.kind] or sec.label],
                #activeNames, ActiveSlots(sec.kind), n, #section.icons))
        end
        Color(section.title, #activeNames > 0 and "gold" or "muted")
    end
    local parts = {}
    local labels = { gps = "production", click = "clic", boss = "dégâts", mobGold = "or des mobs" }
    for _, k in ipairs({ "gps", "click", "boss", "mobGold" }) do
        if agg[k] > 1.0001 then parts[#parts + 1] = L["+%s %% %s"]:format(Percent(agg[k] - 1), L[labels[k]]) end
    end
    if others > 0 then parts[#parts + 1] = format("+%d %s", others, Plural(others, "autre bonus", "autres bonus")) end
    col.total:SetText(L["Collection %d/%d%s"]:format(got, total, #parts > 0 and ("  ·  " .. table.concat(parts, ", ")) or ""))
    Color(col.total, "gold")
end

---------------------------------------------------------------------------
-- Enregistrement des onglets (UI.lua est chargé avant Panels.lua)
---------------------------------------------------------------------------
local reported = {}   -- une même erreur n'est signalée qu'une fois (le rafraîchissement tourne ~4×/s)
local function Safe(fn)
    return function(container)
        if not Kit() then return end
        local ok, err = pcall(fn, container)
        if not ok and not reported[tostring(err)] then
            reported[tostring(err)] = true
            if geterrorhandler then geterrorhandler()(err) end
        end
    end
end

if ns.UI and ns.UI.RegisterTab then
    local I = function(n) return "Interface\\Icons\\" .. n end
    -- 6e paramètre (V5) : icône de l'onglet, affichée quand la place manque
    -- libellés gardés en français (chargement du fichier) : UI.lua les traduit à l'affichage (L[tab.label])
    ns.UI:RegisterTab("shop",         "Boutique",    Safe(BuildShop),         Safe(function() P:RefreshShop() end),         2, I("INV_Misc_Coin_02"))
    ns.UI:RegisterTab("talents",      "Talents",     Safe(BuildTalents),      Safe(function() P:RefreshTalents() end),      3, I("Spell_Holy_MagicalSentry"))
    ns.UI:RegisterTab("gear",         "Équipement",  Safe(BuildGear),         Safe(function() P:RefreshGear() end),         4, I("INV_Chest_Plate01"))
    ns.UI:RegisterTab("achievements", "Hauts faits", Safe(BuildAchievements), Safe(function() P:RefreshAchievements() end), 5, I("Achievement_Level_80"))
    ns.UI:RegisterTab("ascension",    "Ascension",   Safe(BuildAscension),    Safe(function() P:RefreshAscension() end),    6, I("Spell_Holy_SurgeOfLight"))
    ns.UI:RegisterTab("mythic",       "Mythique",    Safe(BuildMythic),       Safe(function() P:RefreshMythic() end),       7, I("INV_Misc_Key_13"))
    ns.UI:RegisterTab("collection",   "Collection",  Safe(BuildCollection),   Safe(function() P:RefreshCollection() end),   8, I("Ability_Mount_Gryphon_01"))
end
