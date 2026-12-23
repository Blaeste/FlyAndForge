-- Complète wow_stub.lua : résout vraiment les ancres (SetPoint, tailles, textes) pour vérifier la mise en page hors du jeu.
-- Usage : local W = dofile("wow_stub.lua"); local rect = dofile("layout_stub.lua")(largeur de l'écran, hauteur)
-- rect(cadre) -> { gauche, haut, droite, bas }, y vers le bas.
local GEN = 0
local REGION
local function dirty() GEN = GEN + 1 end
local H = { LEFT = 0, TOPLEFT = 0, BOTTOMLEFT = 0, CENTER = .5, TOP = .5, BOTTOM = .5, RIGHT = 1, TOPRIGHT = 1, BOTTOMRIGHT = 1 }
local V = { TOP = 0, TOPLEFT = 0, TOPRIGHT = 0, CENTER = .5, LEFT = .5, RIGHT = .5, BOTTOM = 1, BOTTOMLEFT = 1, BOTTOMRIGHT = 1 }
local function Install(m, measure, SW, SH)
    function m:SetPoint(p, a, b, c, d)
        if not H[p] then error("SetPoint : point inconnu " .. tostring(p)) end   -- comme le jeu
        local rel, rp, x, y
        if type(a) == "table" then rel = a; if type(b) == "string" then rp, x, y = b, c, d else x, y = b, c end
        elseif type(a) == "number" then x, y = a, b
        elseif type(a) == "string" then rp, x, y = a, b, c
        elseif a == nil and type(b) == "string" then rp, x, y = b, c, d end
        self._all = nil
        local pt = { p, rel or self._parent, rp or p, x or 0, y or 0 }
        for i, q in ipairs(self._points) do if q[1] == p then self._points[i] = pt; dirty(); return end end
        table.insert(self._points, pt); dirty()
    end
    function m:ClearAllPoints() self._points = {}; self._all = nil; dirty() end
    function m:SetAllPoints(o) self._points = {}; self._all = (type(o) == "table" and o) or self._parent; dirty() end
    function m:GetPoint() local q = self._points[1]; if q then return q[1], q[2], q[3], q[4], q[5] end end
    local function sz(self) local s = self._scripts.OnSizeChanged; if s and not self._insz then self._insz = true; s(self, self:GetWidth(), self:GetHeight()); self._insz = nil end end
    function m:SetSize(w, h) self._w, self._h = w, h; self._sw, self._sh = true, true; dirty(); sz(self) end
    function m:SetWidth(w) self._w = w; self._sw = w ~= 0; dirty(); sz(self) end
    function m:SetHeight(h) self._h = h; self._sh = h ~= 0; dirty(); sz(self) end
    function m:SetScale(s) self._scale = s end
    function m:GetScale() return self._scale or 1 end
    function m:SetFont(f, s, fl) self._font, self._size, self._flags = f, s, fl; dirty() return true end
    function m:SetText(t) self._text = t; if self._fs and self._kind ~= "region" then self._fs:SetText(t) end; dirty() end
    function m:SetFontString(fs) self._fs = fs end
    function m:SetTextColor(r, g, b, a) self._tc = { r, g, b, a or 1 } end
    function m:SetJustifyH(j) self._jh = j end
    function m:SetWordWrap(v) self._wrap = v end
    local rect
    local function strip(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "OO")) end
    function m:GetUnboundedStringWidth()
        local w = 0
        for l in (strip(self._text) .. "\n"):gmatch("(.-)\n") do w = math.max(w, measure(l, self._size or 12)) end
        return w
    end
    function m:GetStringWidth() local w = self:GetUnboundedStringWidth(); if self._sw then return math.min(w, self._w) end return w end
    local function high(o, W0)
        local n = 0
        for l in (strip(o._text) .. "\n"):gmatch("(.-)\n") do
            n = n + ((o._wrap ~= false and W0 and W0 > 0) and math.max(1, math.ceil(measure(l, o._size or 12) / W0)) or 1)
        end
        return n * (o._size or 12) * 1.15
    end
    function m:GetStringHeight() local r = rect(self) return high(self, r[3] - r[1]) end
    function m:SetColorTexture(r, g, b, a) self._col = { r, g, b, a or 1 }; self._tex = nil; self._grad = nil end
    function m:SetVertexColor(r, g, b, a) self._vc = { r, g, b, a or 1 } end
    function m:SetGradient(o, a, b) self._grad = { o, a, b } end
    function m:SetTexture(t) self._tex = t; self._col = nil return true end
    function m:SetAtlas(t) self._tex = "atlas:" .. t end
    function m:SetDesaturated(v) self._des = v end
    function m:SetBlendMode(v) self._blend = v end
    function m:SetFrameLevel(l) local d = l - self._level; self._level = l; for _, c in ipairs(self._children) do if c._kind ~= "region" then c:SetFrameLevel(c._level + d) end end end
    function m:CreateTexture(_, layer, _, sub) local o = REGION(self); o._t = "tex"; o._layer = layer or "ARTWORK"; o._sub = sub or 0; o._w, o._h = 0, 0 return o end
    function m:CreateFontString(_, layer) local o = REGION(self); o._t = "fs"; o._layer = layer or "OVERLAY"; o._sub = 0; o._w, o._h = 0, 0 return o end
    function m:SetClipsChildren(v) self._clip = v end
    function rect(o)
        if o._gen == GEN and o._r then return o._r end
        if o._busy then error("ancre circulaire") end
        o._busy = true
        local r
        if o == UIParent then r = { 0, 0, SW, SH }
        elseif o._all then local q = rect(o._all); r = { q[1], q[2], q[3], q[4] }
        else
            local l, rr, t, b, cx, cy
            for _, q in ipairs(o._points) do
                local a = rect(q[2] or UIParent)
                local x = a[1] + (a[3] - a[1]) * H[q[3]] + q[4]
                local y = a[2] + (a[4] - a[2]) * V[q[3]] - q[5]
                local h, v = H[q[1]], V[q[1]]
                if h == 0 then l = x elseif h == 1 then rr = x elseif q[1] == "CENTER" or q[1] == "TOP" or q[1] == "BOTTOM" then cx = x end
                if v == 0 then t = y elseif v == 1 then b = y else cy = y end
            end
            local w, h = o._sw and o._w or nil, o._sh and o._h or nil
            if o._t == "fs" then w = w or o:GetUnboundedStringWidth(); if l and rr then w = rr - l end; h = h or high(o, (o._sw or (l and rr)) and w) end
            w, h = w or 0, h or 0
            if l and rr then elseif l then rr = l + w elseif rr then l = rr - w elseif cx then l, rr = cx - w / 2, cx + w / 2 else l, rr = nil, nil end
            if t and b then elseif t then b = t + h elseif b then t = b - h elseif cy then t, b = cy - h / 2, cy + h / 2 end
            r = { l or 0, t or 0, rr or 0, b or 0, not l }
        end
        o._busy = nil; o._gen, o._r = GEN, r
        return r
    end
    function m:GetWidth() if self == UIParent then return SW end if self._sw and not self._all then local n = #self._points; if n < 2 then return self._w end end local r = rect(self) return r[3] - r[1] end
    function m:GetHeight() if self == UIParent then return SH end if self._sh and not self._all and #self._points < 2 then return self._h end local r = rect(self) return r[4] - r[2] end
    -- comme le jeu : y vers le haut, nil si le cadre n'a pas de place
    function m:GetLeft() local r = rect(self) return not r[5] and r[1] or nil end
    function m:GetRight() local r = rect(self) return not r[5] and r[3] or nil end
    function m:GetTop() local r = rect(self) return not r[5] and SH - r[2] or nil end
    function m:GetBottom() local r = rect(self) return not r[5] and SH - r[4] or nil end
    function m:GetEffectiveScale() return 1 end
    -- comme le jeu : OnShow / OnHide suivent la visibilité réelle, enfants compris
    local function tell(o, what)
        if o._scripts[what] then o._scripts[what](o) end
        for _, c in ipairs(o._children) do if c._shown then tell(c, what) end end
    end
    function m:Show() if not self._shown then self._shown = true; if self:IsVisible() then tell(self, "OnShow") end end end
    function m:Hide() if self._shown then local v = self:IsVisible(); self._shown = false; if v then tell(self, "OnHide") end end end
    function m:SetScrollChild(c) self._child = c; c:SetPoint("TOPLEFT", self, "TOPLEFT") ; c._parent = self end
    function m:GetVerticalScrollRange() return self._child and math.max(0, self._child:GetHeight() - self:GetHeight()) or 0 end
    return rect
end

return function(SW, SH)
    local M
    for i = 1, 5 do                                   -- table des méthodes du faux client
        local k, v = debug.getupvalue(getmetatable(UIParent).__index, i)
        if k == "M" then M = v end
    end
    REGION = M.CreateMaskTexture
    local make = CreateFrame
    CreateFrame = function(kind, name, parent, ...)
        local o = make(kind, name, parent, ...)
        if parent and parent._level then o._level = parent._level + 1 end
        o._w, o._h = 0, 0
        return o
    end
    -- largeur moyenne d'un caractère d'Arial Narrow : 0,42 fois la taille
    return Install(M, function(t, size) return #(t:gsub("[\128-\191]", "")) * size * 0.42 end, SW, SH)
end
