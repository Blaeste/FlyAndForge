-- Tests de la fenêtre « feuille de personnage » (hors du jeu), dans les deux styles : disposition, reprise des anciennes
-- tailles, états de la zone du haut, listes. Lancer : python tests/run.py
local HERE = (arg and arg[0] or "tests/test_sheet.lua"):match("^(.*)[/\\][^/\\]*$") or "."
local BASE = ADDON_BASE or (HERE .. "/../FlyAndForge/")
local passed, failures = 0, 0
local function eq(a, b, what)
    if a ~= b then error((what or "valeur") .. " : attendu " .. tostring(b) .. ", obtenu " .. tostring(a), 2) end
end
local function ok(v, what) if not v then error(what or "faux", 2) end end

local W, rect, ns, F, UI, Econ, db
local STYLE, ATLAS
local PREPARE                                     -- facultatif : modifie le faux client avant le chargement de l'addon

local function save(settings)
    settings = settings or {}
    settings.style, settings.shown = STYLE, true
    return { version = 8, gold = 5000, totalGold = 1e12, lifetimeGold = 1e12, zone = 5, mobKills = 10, lastSeen = 0,
        prestiges = 1, shards = 40, shardsSpent = 40,
        buildings = { peon = 50, mine = 40, scierie = 30, forge = 20, taverne = 10 },
        counters = { bossKillsTotal = 12, maxZone = 20 }, settings = settings }
end
local function boot(s, SW, SH)
    W = assert(loadfile(HERE .. "/wow_stub.lua"))()
    rect = assert(loadfile(HERE .. "/layout_stub.lua"))()(SW or 1920, SH or 1080)
    C_Texture = ATLAS and { GetAtlasInfo = function(n)
        return { file = n, leftTexCoord = 0, rightTexCoord = 1, topTexCoord = 0, bottomTexCoord = 1 }
    end } or nil
    if PREPARE then PREPARE() end
    ns = W.Boot(BASE, s or save())
    F, UI, Econ = ns.F, ns.UI, ns.Econ
    db = F.db
    UI.Toast = function() end
    UI:Refresh()
    if #W.errors > 0 then error("erreur Lua : " .. W.errors[1], 2) end
end
-- or donné, boutique vidée : l'achat conseillé est un bâtiment
local function adviseBuilding(gold)
    for _, u in ipairs(ns.Data.UPGRADES) do db.upgrades[u.id] = true end
    db.gold = gold
    F:InvalidateEffects()
    UI.adviceAt = nil
    UI:Refresh()
end
local function clean() if #W.errors > 0 then error("erreur Lua : " .. W.errors[1], 2) end end

local function test(name, fn)
    for _, m in ipairs({ { "moderne" }, { "wow", true }, { "wow", false } }) do
        STYLE, ATLAS = m[1], m[2]
        local label = name .. " [" .. STYLE .. (m[2] == false and ", sans atlas" or "") .. "]"
        local good, err = pcall(fn)
        if good then passed = passed + 1; print("  ok   " .. label)
        else failures = failures + 1; print("  FAIL " .. label .. "\n       " .. tostring(err)) end
    end
end

-- les blocs se suivent de haut en bas, sans se chevaucher, dans la fenêtre
local function checkLayout()
    local f = rect(UI.frame)
    local blocks = { { "en-tête", UI.header }, { "scène", UI.scene }, { "barre", UI.hpBar } }
    if not UI.band then blocks[#blocks + 1] = { "défi", UI.actionSlot } end
    blocks[#blocks + 1] = { "clic", UI.clickCard }
    blocks[#blocks + 1] = { "onglet", UI.tabArea }
    blocks[#blocks + 1] = { "pied", UI.footer }
    local y = f[2]
    for _, b in ipairs(blocks) do
        local r = rect(b[2])
        ok(r[2] >= y - 0.01, b[1] .. " chevauche le bloc du dessus")
        ok(r[4] > r[2] and r[3] > r[1], b[1] .. " : taille nulle")
        ok(r[1] >= f[1] - 0.01 and r[3] <= f[3] + 0.01, b[1] .. " dépasse sur les côtés")
        y = r[4]
    end
    ok(y <= f[4] + 0.01, "le pied dépasse en bas")
    if UI.band then
        local a, s = rect(UI.actionSlot), rect(UI.scene)
        ok(a[1] >= s[1] and a[3] <= s[3] and a[2] >= s[2] and a[4] <= s[4], "bouton hors de la bande")
        ok(rect(UI.bossName)[3] <= a[1], "nom du boss sous le bouton")
    end
end
local function screenOK(SW, SH)
    local r = rect(UI.frame)
    ok(r[4] - r[2] <= SH, "plus haute que l'écran")
    ok(r[3] - r[1] >= 440 and r[3] - r[1] <= SW, "largeur")
end
local TABS = { "garrison", "shop", "talents", "gear", "achievements", "ascension", "mythic", "collection" }
-- zone où la garnison est bloquée
local function blockedZone()
    db.mobKills = 100
    for z = 5, 60 do
        db.zone = z
        W.now = W.now + 5
        if F:GetBlockInfo() then return z end
    end
    error("aucune zone bloquée")
end

print("Disposition")
test("440 de large par défaut, blocs dans l'ordre, tous les onglets", function()
    boot()
    local r = rect(UI.frame)
    eq(r[3] - r[1], 440, "largeur")
    for _, id in ipairs(TABS) do
        UI:SelectTab(id)
        UI:Refresh()
        eq(UI.currentTab, id)
        eq(UI.band, id ~= "garrison", "bande dans " .. id)
        checkLayout()
    end
    clean()
end)
test("un autre onglet a plus de hauteur que la garnison", function()
    boot()
    UI:SelectTab("garrison"); local a = rect(UI.tabArea)
    UI:SelectTab("shop"); local b = rect(UI.tabArea)
    ok((b[4] - b[2]) - (a[4] - a[2]) > 120, "gain de hauteur trop faible")
end)
test("taille minimum, maximum et élargie", function()
    boot()
    local minH = UI:SheetHeights()
    for _, s in ipairs({ { 440, minH }, { 520, 760 }, { 640, 1000 } }) do
        UI.frame:SetSize(s[1], s[2]); UI:Relayout()
        for _, id in ipairs({ "garrison", "gear" }) do UI:SelectTab(id); checkLayout() end
        UI:SelectTab("garrison")
        ok(rect(UI.garrisonLeft)[4] - rect(UI.garrisonLeft)[2] >= 3 * 46 - 0.01, "moins de 3 lignes")
    end
    clean()
end)
test("les 8 icônes d'onglet : contre le bord droit, comptées dans la zone qui reste à l'écran", function()
    local clamp
    boot()
    UI.frame.SetClampRectInsets = function(_, l, r, t, b) clamp = { l, r, t, b } end
    UI:LayoutTabs()
    local f, n, last = rect(UI.frame), 0, nil
    for _, b in ipairs(UI.frame._children) do
        if b.mark and b.dot then
            local r = rect(b)
            n = n + 1
            ok(r[1] >= f[3] - 0.01, "icône dans la fenêtre")
            ok(r[3] <= f[3] + clamp[2] + 0.01, "icône hors de la zone gardée à l'écran")
            ok(r[4] <= f[4], "icône sous la fenêtre")
            if last then ok(r[2] >= last, "icônes superposées") end
            last = r[4]
            b._scripts.OnEnter(b)
            ok(W.tip[1] and #W.tip[1] > 2, "pas de nom en infobulle")
        end
    end
    eq(n, 8, "icônes")
    local minH = UI:SheetHeights()
    ok(last - f[2] <= minH, "icônes plus basses que la fenêtre minimum")
end)

print("Anciennes tailles")
test("une ancienne taille (800 × 900, 400 × 300) est ignorée et laissée telle quelle ; la position est reprise", function()
    for _, s in ipairs({ { 800, 900 }, { 400, 300 } }) do
        boot(save({ size = { s[1], s[2] }, point = { "TOPLEFT", "TOPLEFT", 100, -50 }, bossPoint = { "CENTER", "CENTER", 1, 2 } }))
        local r = rect(UI.frame)
        eq(r[3] - r[1], 440); eq(r[1], 100); eq(r[2], 50)
        eq(db.settings.size[1], s[1]); eq(db.settings.bossPoint[4], 2); eq(db.settings.sheet, nil)
        checkLayout()
    end
end)
test("tailles enregistrées absurdes ou abîmées", function()
    for _, s in ipairs({ { 5000, 5000 }, { 10, 10 }, { "x", {} }, "abc", { 0 / 0, 0 / 0 }, {} }) do
        boot(save({ sheet = s, point = { "NIMPORTE" } }))
        screenOK(1920, 1080)
        checkLayout()
    end
end)
test("petit écran et grande échelle : jamais plus haute que l'écran", function()
    boot(save(), 1366, 768); screenOK(1366, 768); checkLayout()
    boot(save({ scale = 1.2 }), 1366, 768)
    local r = rect(UI.frame)
    ok((r[4] - r[2]) * 1.2 <= 768 or r[4] - r[2] == UI:SheetHeights(), "trop haute à 120 %")
end)
test("déplacer garde la taille automatique ; redimensionner l'enregistre et la retrouve", function()
    boot()
    UI:SaveGeometry(true); eq(db.settings.sheet, nil); ok(db.settings.point)
    UI.frame:SetSize(500, 700); UI:SaveGeometry()
    eq(db.settings.sheet[1], 500); eq(db.settings.sheet[2], 700)
    local s = save({ sheet = { 500, 700 } })
    boot(s); eq(UI.frame:GetWidth(), 500); eq(UI.frame:GetHeight(), 700); checkLayout()
end)

print("Zone du haut")
test("mob en cours : PV, compteur, défi grisé", function()
    boot(); UI:Refresh()
    eq(UI.sceneState, "mob"); eq(UI.zoneCount:GetText(), "10 / 100"); eq(UI.mobCard:IsShown(), true)
    eq(UI.challengeBtn.enabledState, false); ok(UI.challengeBtn:GetFontString():GetText():find("90", 1, true), "mobs restants")
    eq(UI.whyRow:IsShown(), false); eq(UI.timerBar:IsShown(), false); eq(UI.bossFrame:IsShown(), false)
    ok(UI.bossName:GetText() ~= UI.mobName:GetText(), "la scène montre le boss de la zone")
end)
test("boss disponible : barre dorée, défi actif", function()
    boot(); db.settings.autoBoss = false; db.zone = 1; db.mobKills = 100
    for _, b in ipairs(ns.Data.BUILDINGS) do db.buildings[b.id] = 50 end
    W.now = W.now + 5; UI:Refresh()
    eq(F:GetBlockInfo(), nil); eq(UI.sceneState, "boss"); eq(UI.hpBar.colorKey, "gold"); eq(UI.hpBar.progress, 1)
    eq(UI.challengeBtn.enabledState, true); eq(UI.whyRow:IsShown(), false)
end)
test("garnison bloquée : texte dans la barre, part des dégâts, défi actif", function()
    boot(); db.settings.autoBoss = false; blockedZone(); UI:Refresh()
    eq(UI.sceneState, "blocked"); eq(UI.whyRow:IsShown(), true); ok(UI.whyRow.text:GetText():find("^Garnison bloquée"))
    local b = F:GetBlockInfo()
    ok(math.abs(UI.hpBar.progress - math.min(1, b.have / b.need)) < 1e-9, "remplissage")
    eq(UI.challengeBtn.enabledState, true); clean()
end)
test("combat : dans la scène, même depuis un autre onglet ; mort puis boss suivant", function()
    boot(); db.settings.autoBoss = false; db.mobKills = 100; UI:SelectTab("talents"); UI:Refresh()
    eq(UI.band, true)
    UI.challengeBtn._scripts.OnClick(UI.challengeBtn); UI:Refresh()
    eq(UI.sceneState, "fight"); eq(UI.band, false, "scène entière"); eq(UI.bossFrame:IsVisible(), true); eq(UI.timerBar:IsShown(), true)
    eq(UI.challengeBtn:IsShown(), false); eq(UI.castIdle:IsShown(), true); eq(UI.clickBtn.bossLock, true); checkLayout()
    ok(UI.fight, "compteurs du combat")
    -- les points faibles, partout où Core peut les placer, restent dans la scène
    local s = rect(UI.scene)
    for i, p in ipairs({ { 0.12, 0.12 }, { 0.88, 0.12 }, { 0.12, 0.88 }, { 0.88, 0.88 } }) do
        UI:ShowBossSpot({ id = 1000 + i, x = p[1], y = p[2], expires = W.now + 1 })
        local r = rect(UI.bossFrame.spotById[1000 + i])
        ok(r[1] >= s[1] and r[3] <= s[3] and r[4] <= s[4] and r[2] >= rect(UI.bossName)[4] - 1, "point faible hors de la scène")
    end
    -- incantation
    local cast = { name = "Test", start = W.now, endTime = W.now + 3 }
    local get = F.GetBossCast
    F.GetBossCast = function() return cast end
    UI:SyncLive(); eq(UI.castRow:IsShown(), true); eq(UI.castIdle:IsShown(), false)
    F.GetBossCast = get; UI:SyncLive(); eq(UI.castRow:IsShown(), false)
    -- mort : la scène reste entière le temps de l'animation, puis revient à la bande
    UI:BossFrameDeath(); eq(UI.bossFrame:IsShown(), false); eq(UI.scene.dying, true)
    db.fighting = "mob"; db.mobKills = 0; UI:Refresh(); eq(UI.band, false)
    W.now = W.now + 5; UI:EndBossDeath(); UI:Refresh(); ok(not UI.scene.dying); eq(UI.band, true); checkLayout(); clean()
end)
test("fenêtre cachée en pleine mort du boss : le combat suivant s'ouvre normalement", function()
    boot(); db.settings.autoBoss = false; db.mobKills = 100; UI:Refresh(); F:ChallengeBoss(); UI:Refresh()
    UI:BossFrameDeath(); UI:Hide(); ok(not UI.scene.dying)
    db.fighting = "boss"; UI:Show(); UI:Refresh(); eq(UI.bossFrame:IsShown(), true); clean()
end)
test("cachée par un combat du jeu en plein boss : le combat reprend à la réouverture", function()
    boot(); db.settings.autoBoss, db.settings.hideInCombat = false, true; db.mobKills = 100; UI:Refresh(); F:ChallengeBoss(); UI:Refresh()
    W.combat = true; W.Event("PLAYER_REGEN_DISABLED"); eq(UI:IsShown(), false); eq(UI.bossFrame:IsShown(), false)
    W.combat = false; W.Event("PLAYER_REGEN_ENABLED"); UI:Refresh()
    eq(UI:IsShown(), true); eq(UI.bossFrame:IsShown(), true); clean()
end)
test("clé mythique : compteur, chrono et affixes, en bande comme en entier", function()
    boot(); db.counters.maxZone = 40; db.zone = 30
    F:StartMythic(true, true); UI:Refresh()
    eq(UI.sceneState, "mythic"); ok(UI.zoneCount:GetText():find("^0 / ")); eq(UI.timerBar:IsShown(), true); eq(UI.challengeBtn:IsShown(), false)
    UI:SelectTab("mythic"); UI:Refresh(); eq(UI.band, true); checkLayout()
    ok(UI.zoneText:GetText():find("0 / ", 1, true), "compteur dans la bande"); clean()
end)
test("point faible des mobs : dans la scène, jamais sur le bouton de la bande", function()
    boot()
    UI.weak:Show()
    for _, id in ipairs({ "garrison", "shop" }) do
        UI:SelectTab(id)
        for _ = 1, 200 do
            UI:PlaceWeakSpot(); W.now = W.now + 0.37; UI:UpdateWeakDrift()
            local r, s = rect(UI.weak), rect(UI.scene)
            ok(r[1] >= s[1] and r[3] <= s[3] and r[2] >= s[2] and r[4] <= s[4], "hors de la scène")
            if UI.band then ok(r[3] <= rect(UI.actionSlot)[1], "sur le bouton de défi") end
        end
    end
end)

print("Listes et pied")
test("achat conseillé : en tête, prix du lot, un clic l'achète, Ctrl = 1", function()
    boot(); adviseBuilding(1e6)
    local sp = Econ.BestSpend(db, F:GetEffects(), "gps")
    ok(sp and sp.kind == "building", "conseil attendu : un bâtiment")
    local r = UI.rows[1]
    eq(r.id, sp.id); eq(r.best, true); eq(r.adviceN, sp.n); eq(UI.rows[2].best, false)
    ok(r.sub:GetText():find("^Acheter " .. sp.n), r.sub:GetText())
    r._scripts.OnEnter(r); ok(W.tip[#W.tip]:find("Achat conseillé", 1, true))
    local had = db.buildings[sp.id] or 0
    IsControlKeyDown = function() return true end
    r._scripts.OnClick(r); eq(db.buildings[sp.id], had + 1, "Ctrl+clic")
    IsControlKeyDown = function() return false end
    UI.garrisonOrder = nil; UI:Refresh(); r = UI.rows[1]
    local id, n = r.id, r.adviceN; had = db.buildings[id] or 0
    r._scripts.OnClick(r); eq(db.buildings[id], had + n, "clic"); clean()
end)
test("chaque bâtiment une fois ; ordre figé sous la souris ; « palier à N »", function()
    boot(); UI:Refresh()
    local seen, n = {}, 0
    for _, r in ipairs(UI.rows) do ok(not seen[r.id], "doublon"); seen[r.id] = true; n = n + 1 end
    eq(n, #ns.Data.BUILDINGS)
    local found
    for _, r in ipairs(UI.rows) do if r.sub:GetText():find(", palier à %d") then found = true end end
    ok(found, "aucun palier")
    local first = UI.rows[1].id
    UI.garrisonLeft.IsMouseOver = function() return true end
    db.gold = 1e9; UI.adviceAt = nil; UI:Refresh(); eq(UI.rows[1].id, first, "ordre figé")
end)
test("bascule Personnage ; point doré sur l'onglet de l'achat conseillé", function()
    boot(); adviseBuilding(1e6)
    local b = UI.garrisonSubBar.buttons
    b[2]._scripts.OnClick(b[2]); eq(UI.garrisonRight:IsShown(), true); eq(UI.garrisonLeft:IsShown(), false); eq(b[1].dot:IsShown(), true)
    ok(UI.persRows[1].name:GetText()); clean()
    UI:SelectTab("talents")
    local dots = 0
    for _, c in ipairs(UI.frame._children) do if c.mark and c.dot and c.dot:IsShown() then dots = dots + 1 end end
    eq(dots, 1)
end)
test("Faveur et Ascension : question dans la fenêtre, aucune StaticPopup", function()
    boot()
    eq(next(StaticPopupDialogs), nil)
    local gain, done = Econ.PrestigeShards, 0
    Econ.PrestigeShards = function() return 3 end
    F.Prestige = function() done = done + 1 end
    UI.prestigeBtn._scripts.OnClick(UI.prestigeBtn); eq(UI.confirm:IsShown(), true); eq(done, 0)
    UI.confirm.no._scripts.OnClick(UI.confirm.no); eq(UI.confirm:IsShown(), false); eq(done, 0)
    UI.prestigeBtn._scripts.OnClick(UI.prestigeBtn); UI.confirm.yes._scripts.OnClick(UI.confirm.yes); eq(done, 1)
    -- une question qui en ouvre une autre (Ascension)
    local two
    UI:Confirm("a", "oui", function() UI:Confirm("b", "oui", function() two = true end) end)
    UI.confirm.yes._scripts.OnClick(UI.confirm.yes); eq(UI.confirm:IsShown(), true); eq(two, nil)
    UI.confirm.yes._scripts.OnClick(UI.confirm.yes); eq(two, true); eq(UI.confirm:IsShown(), false)
    UI:Confirm("c", "oui", function() error("ne doit pas partir") end); UI:Hide(); eq(UI.confirm:IsShown(), false)
    Econ.PrestigeShards = gain; clean()
end)
test("bonus en cours : icônes avec nom, multiplicateur et temps restant en infobulle", function()
    boot()
    F.GetBuffs = function() return { { id = "x", name = "Rage", icon = "i", mult = 3, remaining = 12 } } end
    UI:RefreshPills({ taxi = true })
    eq(UI.badges.taxi:IsShown(), true); eq(UI.buffPills[1]:IsShown(), true); eq(UI.noBonus:IsShown(), false)
    UI.buffPills[1]._scripts.OnEnter(UI.buffPills[1]); ok(W.tip[1]:find("Rage ×3", 1, true)); ok(W.tip[2])
    F.GetBuffs = function() return {} end
    UI:RefreshPills({}); eq(UI.noBonus:IsShown(), true); clean()
end)
test("boutique : infobulle d'une amélioration qui rapporte (temps de rentabilité)", function()
    boot(); db.gold = 1e9; UI:SelectTab("shop"); UI:Refresh()
    local n = 0
    local function walk(o)
        for _, c in ipairs(o._children) do
            if c.def and c.kind == "available" and c._scripts.OnEnter then c._scripts.OnEnter(c); n = n + 1 end
            walk(c)
        end
    end
    walk(UI.tabArea); ok(n > 0, "aucune ligne"); clean()
end)

print("Relecture")
test("ligne conseillée : prix du lot affiché, Maj+clic = 10", function()
    boot(); adviseBuilding(1e6)
    local r = UI.rows[1]
    local sp = Econ.BestSpend(db, F:GetEffects(), "gps")
    ok(sp.n > 1, "lot attendu"); ok(sp.cost > Econ.BuildingCost(r.id, db.buildings[r.id] or 0))
    eq(r.cost:GetText():match("^%S+ ?%S*"):gsub("%s*|.*", ""), (UI.Kit.Num(sp.cost)):match("^%S+ ?%S*"), "prix du lot")
    db.gold = 1e9; local id, had = r.id, db.buildings[r.id] or 0
    IsShiftKeyDown = function() return true end
    r._scripts.OnClick(r); IsShiftKeyDown = function() return false end
    eq(db.buildings[id], had + 10, "Maj+clic")
end)
test("souris sur la liste : aucune ligne ne devient conseillée, l'infobulle suit", function()
    boot(); adviseBuilding(1e6)
    local first = UI.rows[1].id
    local over = true
    UI.garrisonLeft.IsMouseOver = function() return over end
    local sp = { kind = "building", id = UI.rows[4].id, n = 10, cost = 100, mult = 2 }
    local real = Econ.BestSpend
    Econ.BestSpend = function() return sp end
    GameTooltip.IsOwned = function(_, r) return r == UI.rows[1] end
    UI.adviceAt = nil; W.tip = {}; UI:Refresh()
    for i, r in ipairs(UI.rows) do eq(r.adviceN, nil, "ligne " .. i) end
    eq(UI.rows[1].id, first); ok(W.tip[1], "infobulle non mise à jour")
    over = false; UI.adviceAt = nil; UI:Refresh(); eq(UI.rows[1].id, sp.id); eq(UI.rows[1].adviceN, 10)
    -- même ligne conseillée : son lot peut encore changer sous la souris
    over = true; sp = { kind = "building", id = sp.id, n = 12, cost = 120, mult = 2 }; UI.adviceAt = nil; UI:Refresh(); eq(UI.rows[1].adviceN, 12)
    Econ.BestSpend = real; GameTooltip.IsOwned = nil; clean()
end)
test("achat refusé (l'or vient de baisser) : rien d'acheté, la ligne se corrige aussitôt", function()
    boot(); adviseBuilding(1e6)
    local r = UI.rows[1]
    local n, id, had = r.adviceN, r.id, db.buildings[r.id] or 0
    db.gold = 20
    r._scripts.OnClick(r); eq(db.buildings[id] or 0, had); eq(db.gold, 20)
    for _, x in ipairs(UI.rows) do ok(x.adviceN ~= n or x.id ~= id, "ancien lot encore affiché") end
end)
test("échelle agrandie en cours de jeu : la fenêtre reste dans l'écran", function()
    boot(nil, 1366, 768)
    for _, v in ipairs({ 1.1, 1.2, 1, 0.8 }) do
        UI:SetScale(v); ok(math.abs(UI.frame:GetScale() - v) < 1e-6, "échelle")
        ok(UI.frame:GetHeight() * v <= 768 or UI.frame:GetHeight() == UI:SheetHeights(), "trop haute à " .. v); checkLayout()
    end
    eq(db.settings.sheet, nil); clean()
end)
test("changement d'onglet : la scène est juste tout de suite, sans attendre le rafraîchissement", function()
    boot(); UI:Refresh()
    UI:SelectTab("shop"); eq(UI.mobCard:IsShown(), false); eq(UI.zoneCount:IsShown(), false)
    UI:SelectTab("garrison"); eq(UI.mobCard:IsShown(), true); eq(UI.zoneCount:IsShown(), true)
end)
test("rare : dans la scène ; pendant un boss, au-dessus des points faibles", function()
    boot(); db.settings.autoBoss = false; db.mobKills = 100; UI:Refresh()
    local function path(check)
        UI:StartRare({ id = 5000 + W.now, def = ns.Data.RARES[1], spawned = W.now, expires = W.now + 10 })
        for _ = 1, 19 do W.now = W.now + 0.5; UI.rare._scripts.OnUpdate(UI.rare); check(rect(UI.rare), rect(UI.scene)) end
        UI:HideRare()
    end
    path(function(r, s) ok(r[2] >= s[2] and r[4] <= s[4] and r[1] >= rect(UI.frame)[1] and r[3] <= rect(UI.frame)[3], "hors de la scène") end)
    F:ChallengeBoss(); UI:Refresh()
    UI:ShowBossSpot({ id = 1, x = 0.5, y = 0.12, expires = W.now + 100 })
    local top = rect(UI.bossFrame.spotById[1])[2]
    path(function(r, s) ok(r[2] >= s[2] - 0.01, "sur l'en-tête"); ok(r[4] <= top + 6, "sur les points faibles : " .. r[4] .. " / " .. top) end); clean()
end)
test("question ouverte : fermée par le début d'un boss et par une Faveur", function()
    boot(); db.settings.autoBoss = false; db.mobKills = 100; UI:Refresh()
    UI:Confirm("a", "oui", function() end); eq(UI.confirm:IsShown(), true); F:ChallengeBoss(); eq(UI.confirm:IsShown(), false)
    UI:Confirm("a", "oui", function() end); F:Fire("PRESTIGE", 1, 1); eq(UI.confirm:IsShown(), false)
end)
test("boss tué par de vrais points faibles : mort jouée, zone suivante", function()
    boot(); db.settings.autoBoss = false; db.zone = 1; db.mobKills = 100; UI:Refresh(); F:ChallengeBoss(); UI:Refresh()
    for _ = 1, 400 do
        if db.zone > 1 then break end
        F:HitBossSpot(F:SpawnBossSpot(true).id); W.now = W.now + 0.02
        local r = F.GetResource and F:GetResource(); if r and r.exhausted then W.now = W.now + 11 end
    end
    eq(db.zone, 2, "boss pas vaincu"); eq(UI.scene.dying, true); clean()
end)
test("bouton Interrompre, onglet verrouillé", function()
    boot(); local n = 0
    F.Interrupt = function() n = n + 1 end
    local b = UI.castRow.button; b._scripts.OnClick(b); eq(n, 1)
    db.counters.maxZone = 3; UI:UpdateAutoLocks(); UI:SelectTab("garrison")
    local rail = {}
    for _, c in ipairs(UI.frame._children) do if c.mark and c.dot then rail[#rail + 1] = c end end
    rail[7]._scripts.OnClick(rail[7]); eq(UI.currentTab, "garrison"); rail[2]._scripts.OnClick(rail[2]); eq(UI.currentTab, "shop")
end)

print("Scène du boss")
-- faux ModelScene : `boxes[displayId]` = modèles connus du client, avec leur taille ; six nombres ou deux vecteurs
local function withScene(boxes, vectors, fn)
    local cam, queue, real = {}, {}, C_Timer
    PREPARE = function()
        local create = CreateFrame
        CreateFrame = function(kind, ...)
            local f = create(kind, ...)
            if kind == "ModelScene" then
                local a = { yaw = 0 }
                function a:SetModelByCreatureDisplayID(id) self.id = id end
                function a:ClearModel() self.id = nil end
                function a:GetModelFileID() return boxes[self.id] and self.id or nil end
                function a:GetActiveBoundingBox()
                    local b = boxes[self.id]
                    if not b then return nil end
                    if vectors then return { x = b[1], y = b[2], z = b[3] }, { x = b[4], y = b[5], z = b[6] } end
                    return unpack(b)
                end
                function a:SetAnimation() end
                function a:SetYaw() end
                function a:SetAlpha() end
                function a:SetScript() end
                function f:CreateActor() return a end
                function f:SetCameraPosition(x, y, z) cam.x, cam.y, cam.z = x, y, z end
                cam.actor = a
            end
            return f
        end
        C_Timer = { NewTicker = real.NewTicker, After = function(_, fnc) queue[#queue + 1] = fnc end }
    end
    local good, err = pcall(fn, cam, function()
        for _ = 1, 40 do local q = queue; queue = {}; for _, c in ipairs(q) do c() end end
    end)
    PREPARE = nil
    if not good then error(err, 0) end
end
test("modèle du boss : recul selon sa taille, le même cadrage pour un petit et un géant", function()
    for _, vectors in ipairs({ false, true }) do
        withScene({ [1] = { -1, -1, 0, 1, 1, 2 }, [2] = { -20, -20, -10, 20, 20, 30 } }, vectors, function(cam, run)
            boot(); ok(UI.scene.model.Fit, "ModelScene attendue")
            UI:LoadBossModel({ name = "petit", displayId = 1 }, "i"); run()
            local d1 = cam.x; ok(d1 and d1 > 1); eq(cam.z, 1, "hauteur de la caméra"); eq(UI.scene.fallback:IsShown(), false)
            UI:LoadBossModel({ name = "géant", displayId = 2 }, "i"); run()
            ok(math.abs(cam.x / d1 - 20) < 0.01, "recul proportionnel : " .. tostring(cam.x / d1)); eq(cam.z, 10); clean()
        end)
    end
end)
test("modèle du boss absent du client : icône, jamais le boss d'avant", function()
    withScene({ [1] = { -1, -1, 0, 1, 1, 2 } }, false, function(_, run)
        boot(); UI:LoadBossModel({ name = "connu", displayId = 1 }, "i"); run(); eq(UI.scene.model:IsShown(), true)
        UI:LoadBossModel({ name = "inconnu", displayId = 99, npcId = 5 }, "ico"); run()
        eq(UI.scene.model:IsShown(), false); eq(UI.scene.fallback:IsShown(), true); eq(UI.scene.fallback:GetTexture(), "ico"); clean()
    end)
end)
test("créature sans displayId : le modèle caché donne le bon", function()
    withScene({ [7] = { -1, -1, 0, 1, 1, 2 } }, false, function(cam, run)
        boot(); UI.scene.model.probe.GetDisplayInfo = function() return 7 end
        UI:LoadBossModel({ name = "créature", npcId = 5 }, "i"); run()
        eq(cam.actor.id, 7); eq(UI.scene.modelInfo.fileId, 7); eq(UI.scene.fallback:IsShown(), false); clean()
    end)
end)
test("portrait : encadré, bonus au-dessus, montures et mascottes à gauche, sans se chevaucher", function()
    boot(); UI:SelectTab("garrison"); UI:RefreshPills({ taxi = true, mount = true })
    local av, s = rect(UI.avatarFrame), rect(UI.scene)
    ok(av[1] >= s[1] and av[3] <= s[3] and av[2] >= s[2] and av[4] <= s[4], "portrait hors de la scène")
    local pill = rect(UI.badges.taxi)
    ok(pill[4] <= av[2] and pill[3] <= s[3] and pill[2] >= s[2], "bonus au-dessus du portrait")
    for i = 1, 2 do
        local m, p = rect(UI.mountIcons[i]), rect(UI.petIcons[i])
        ok(m[3] <= av[1] and p[3] <= av[1] and m[4] <= p[2], "monture ou mascotte mal placée")
    end
    eq(UI.nameFade:IsShown(), true); eq(UI.mobFade:IsShown(), true)
    -- autre onglet : scène réduite, les bonus repartent dans l'en-tête
    UI:SelectTab("shop"); eq(UI.nameFade:IsShown(), false); eq(UI.mobFade:IsShown(), false)
    local h2 = rect(UI.header); pill = rect(UI.badges.taxi)
    ok(UI.badges.taxi:IsShown() and pill[2] >= h2[2] and pill[4] <= h2[4] + 0.01, "bonus hors de l'en-tête")
    UI:SelectTab("garrison"); ok(rect(UI.badges.taxi)[4] <= rect(UI.avatarFrame)[2]); clean()
end)

print(string.format("%d réussis, %d échoués", passed, failures))
if failures > 0 then error(failures .. " test(s) en échec", 0) end
