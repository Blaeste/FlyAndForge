-- Tests 0.9 (hors du jeu) : lueur minimap et « À faire », « pourquoi je suis bloqué », résumé au retour.
-- Tout l'addon est chargé dans un faux client (wow_stub.lua). Lancer : python tests/run.py
local HERE = (arg and arg[0] or "tests/test_advice.lua"):match("^(.*)[/\\][^/\\]*$") or "."
local BASE = ADDON_BASE or (HERE .. "/../FlyAndForge/")
local passed, failures = 0, 0
local function test(name, fn)
    local ok, err = pcall(fn)
    if ok then passed = passed + 1; print("  ok   " .. name)
    else failures = failures + 1; print("  FAIL " .. name .. "\n       " .. tostring(err)) end
end
local function eq(a, b, what)
    if a ~= b then error((what or "valeur") .. " : attendu " .. tostring(b) .. ", obtenu " .. tostring(a), 2) end
end
local function near(a, b, what)
    if type(a) ~= "number" or math.abs(a - b) > 1e-9 * math.max(1, math.abs(b)) then
        error((what or "valeur") .. " : attendu ~" .. tostring(b) .. ", obtenu " .. tostring(a), 2)
    end
end
local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copy(x) end
    return o
end
local function same(a, b, path)
    path = path or "db"
    if type(a) ~= "table" or type(b) ~= "table" then
        if a ~= b then error(path .. " a changé : " .. tostring(b) .. " -> " .. tostring(a), 0) end
        return
    end
    for k in pairs(a) do same(a[k], b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(path .. "." .. tostring(k) .. " a disparu", 0) end end
end

local W, ns, F, UI, MM, Econ, db, toasts

local function boot(save, opt)
    opt = opt or {}
    W = assert(loadfile(HERE .. "/wow_stub.lua"))()
    if opt.clock then W.clock = opt.clock end
    if opt.locale then W.locale = opt.locale end
    W.combat = opt.combat or false
    ns = W.Boot(BASE, save, false)
    F, UI, MM, Econ = ns.F, ns.UI, ns.Minimap, ns.Econ
    toasts = {}
    UI.Toast = function(_, text) toasts[#toasts + 1] = text end
    W.Event("PLAYER_LOGIN")
    db = F.db
    if #W.errors > 0 then error("erreur au chargement : " .. W.errors[1], 0) end
end
local function noErrors() if #W.errors > 0 then error("erreur Lua : " .. W.errors[1], 2) end end

-- partie avancée : production et or réglables
local function rich(gold, zone, kills)
    return { version = 8, gold = gold or 0, totalGold = 1e12, lifetimeGold = 1e12, zone = zone or 5, mobKills = kills or 10,
        lastSeen = 0, prestiges = 1, shards = 40, shardsSpent = 40,
        buildings = { peon = 50, mine = 40, scierie = 30, forge = 20, taverne = 10 },
        counters = { bossKillsTotal = 12, maxZone = 20 }, settings = { shown = false } }
end
local function gps() return Econ.GPS(db, 1, F:GetEffects()) end
local function lit() return MM.button.signal:IsShown() end
local function check() W.now = W.now + 6; MM:RefreshSignal() end
local function kinds() local t = {} for i, x in ipairs(F:GetTodo()) do t[i] = x.kind end return table.concat(t, ",") end
-- zone où la garnison est bloquée mais que le joueur peut battre, puis zone hors de portée des deux
local function findZone(player)
    db.mobKills = 100
    for z = 1, 60 do
        db.zone = z
        if not Econ.CanAutoWinBoss(db, 1, F:GetEffects()) and Econ.PlayerCanBeatBoss(db, 1, F:GetEffects()) == player then return z end
    end
    error("aucune zone trouvée")
end

---------------------------------------------------------------------------
print("Calculs")
test("AutoWinCheck : même verdict que CanAutoWinBoss, dégâts et besoin cohérents", function()
    boot(rich())
    local eff, yes, no = F:GetEffects(), 0, 0
    for z = 1, 30 do
        db.zone = z
        for _, m in ipairs({ 1, 3 }) do
            local ok, have, need = Econ.AutoWinCheck(db, m, eff)
            eq(ok, Econ.CanAutoWinBoss(db, m, eff), "verdict zone " .. z)
            eq(ok, have >= need, "verdict = dégâts >= besoin")
            near(need, Econ.BossHP(z, Econ.NGLevel(db)) * 1.2, "besoin")
            if ok then yes = yes + 1 else no = no + 1 end
        end
    end
    eq(yes > 0 and no > 0, true, "les deux cas sont vus")
end)
for _, metric in ipairs({ "gps", "boss" }) do
    test("BestSpend " .. metric .. " : ne modifie pas la sauvegarde, reste abordable, tient sa promesse", function()
        for _, gold in ipairs({ 1e4, 1e6, 1e9, 1e13 }) do
            boot(rich(gold))
            local eff, before = F:GetEffects(), copy(db)
            local sp = Econ.BestSpend(db, eff, metric)
            same(db, before)
            eq(sp ~= nil and sp.mult > 1 and sp.cost <= gold and sp.n >= 1, true, "conseil valable")
            local value = metric == "gps" and Econ.GPS or function(...) return (select(2, Econ.AutoWinCheck(...))) end
            local v0 = value(db, 1, eff)
            if sp.kind == "building" then eq(F:Buy(sp.id, sp.n), true, "achat")
            elseif sp.kind == "personal" then eq(F:BuyPersonal(sp.id, sp.n), true, "achat")
            else
                local n = 0
                local ups = {}
                for _, u in ipairs(ns.Data.UPGRADES) do if before.gold >= u.cost and Econ.UpgradeState(db, u.id) == "available" then ups[#ups + 1] = u end end
                table.sort(ups, function(a, b) if a.cost ~= b.cost then return a.cost < b.cost end return a.id < b.id end)
                for _, u in ipairs(ups) do if n < sp.n and F:BuyUpgrade(u.id) then n = n + 1 end end
                eq(n, sp.n, "améliorations achetées")
            end
            near(before.gold - db.gold, sp.cost, "coût")
            near(value(db, 1, F:GetEffects()) / v0, sp.mult, "gain annoncé")
        end
    end)
end
test("BestSpend : sans or ou bâtiments au plafond sans boutique, rien ; première production : gain infini", function()
    boot(rich(0)); eq(Econ.BestSpend(db, F:GetEffects(), "gps"), nil, "sans or")
    boot({ gold = 50 })
    local sp = Econ.BestSpend(db, F:GetEffects(), "gps")
    eq(sp.id, "peon"); eq(sp.mult, math.huge)
    boot(rich(1e30))
    for _, d in ipairs(ns.Data.BUILDINGS) do db.buildings[d.id] = Econ.BuildingCap(db, F:GetEffects()) end
    for _, u in ipairs(ns.Data.UPGRADES) do db.upgrades[u.id] = true end
    F:InvalidateEffects()
    for _, d in ipairs(ns.Data.BUILDINGS) do db.buildings[d.id] = Econ.BuildingCap(db, F:GetEffects()) end
    eq(Econ.BestSpend(db, F:GetEffects(), "gps"), nil, "tout au plafond")
end)

---------------------------------------------------------------------------
print("Lueur du bouton minimap")
test("petit bâtiment abordable : pas de lueur ; grosse réserve : lueur, puis éteinte après l'achat", function()
    boot(rich())
    db.gold = gps() * 60
    eq(Econ.BestSpend(db, F:GetEffects(), "gps") ~= nil, true, "un achat est abordable")
    check(); eq(lit(), false, "1 min de production")
    db.gold = gps() * 3600 * 200
    check(); eq(lit(), true, "200 h de production"); eq(kinds(), "buy")
    for _ = 1, 50 do
        local sp = Econ.BestSpend(db, F:GetEffects(), "gps")
        if not sp or sp.mult < 1.01 then break end
        if sp.kind == "building" then F:Buy(sp.id, sp.n) else for _, u in ipairs(ns.Data.UPGRADES) do F:BuyUpgrade(u.id) end end
    end
    check(); eq(lit(), false, "tout dépensé")
    noErrors()
end)
test("fenêtre ouverte : éteinte ; refermée sans rien faire : reste éteinte jusqu'au double d'or", function()
    boot(rich()); db.gold = gps() * 3600 * 200
    check(); eq(lit(), true)
    UI:Show(); eq(lit(), false, "ouverte"); check(); eq(lit(), false, "ouverte, calcul suivant")
    UI:Hide(); check(); eq(lit(), false, "déjà vue")
    db.gold = db.gold * 1.9; check(); eq(lit(), false, "x1,9")
    db.gold = db.gold * 1.1; check(); eq(lit(), true, "x2,09")
    noErrors()
end)
test("fermée pendant le combat contre le boss : la lueur ne revient pas à la fin du chrono", function()
    boot(rich(0)); local z = findZone(true); check(); eq(lit(), true)
    UI:Show(); F:ChallengeBoss(); eq(db.fighting, "boss"); UI:Hide()
    db.fighting, db.enemyHP = "mob", nil                     -- chrono expiré, fenêtre fermée
    check(); eq(kinds(), "boss"); eq(lit(), false, "boss déjà vu")
    db.zone = z + 1; db.mobKills = 100
    if kinds() == "boss" then check(); eq(lit(), true, "autre boss : signalé") end
    noErrors()
end)
test("fermée pendant une clé mythique : le boss de zone est quand même considéré comme vu", function()
    boot(rich(0)); findZone(true); db.mythic.run = {}; MM:WindowClosed(); db.mythic.run = nil
    check(); eq(kinds(), "boss"); eq(lit(), false)
end)
test("BestSpend boss : tient compte d'une amélioration qui allonge le chrono", function()
    boot(rich(0))
    local up
    for _, u in ipairs(ns.Data.UPGRADES) do if u.effect.type == "bossTimer" then up = u break end end
    eq(up ~= nil, true, "amélioration de chrono dans Data")
    for _, u in ipairs(ns.Data.UPGRADES) do db.upgrades[u.id] = u ~= up or nil end
    for _, p in ipairs(ns.Data.PERSONAL) do db.personal[p.id] = p.maxLevel end
    F:InvalidateEffects(); db.gold = up.cost
    for _, d in ipairs(ns.Data.BUILDINGS) do db.buildings[d.id] = Econ.BuildingCap(db, F:GetEffects()) end
    if Econ.UpgradeState(db, up.id) == "available" then
        local sp = Econ.BestSpend(db, F:GetEffects(), "boss")
        eq(sp and sp.id, up.id); eq(sp.mult > 1, true)
    else error("amélioration verrouillée : " .. up.id) end
end)
test("combat : l'état ne change pas ; option coupée ou bouton caché : jamais", function()
    boot(rich()); db.gold = gps() * 3600 * 200
    W.combat = true; check(); eq(lit(), false, "pas de calcul en combat")
    W.combat = false; check(); eq(lit(), true)
    local g = db.gold; db.gold = 0
    W.combat = true; check(); eq(lit(), true, "inchangée en combat")
    W.combat = false; check(); eq(lit(), false)
    db.gold = g; db.settings.minimapSignal = false; check(); eq(lit(), false, "option")
    db.settings.minimapSignal = true; db.settings.minimap = false; MM:Update(); eq(lit(), false, "bouton caché")
end)
test("engrenage : ouvre puis ferme les réglages", function()
    boot(rich()); UI:Show()
    local click = UI.gearBtn._scripts.OnClick
    eq(UI.soundPanel:IsShown(), false); click(UI.gearBtn); eq(UI.soundPanel:IsShown(), true)
    click(UI.gearBtn); eq(UI.soundPanel:IsShown(), false); noErrors()
end)
test("option : activée par défaut sur une vieille sauvegarde, case des réglages", function()
    boot(rich()); eq(db.settings.minimapSignal, true)
    db.gold = gps() * 3600 * 200; check(); eq(lit(), true)
    UI.soundPanel.signal._scripts.OnClick(UI.soundPanel.signal)
    eq(db.settings.minimapSignal, false); eq(lit(), false); eq(UI.soundPanel.signal.on, false, "case")
    UI.soundPanel.signal._scripts.OnClick(UI.soundPanel.signal)
    eq(db.settings.minimapSignal, true); eq(UI.soundPanel.signal.on, true, "case")
end)
test("boss : à faire si la garnison perd et que le joueur peut gagner, sinon rien", function()
    boot(rich(0))
    findZone(true); eq(kinds(), "boss"); check(); eq(lit(), true)
    db.mobKills = 99; eq(kinds(), "", "mobs pas finis")
    db.zone, db.mobKills = 1, 100; eq(Econ.CanAutoWinBoss(db, 1, F:GetEffects()), true); eq(kinds(), "", "la garnison s'en charge")
    db.settings.autoBoss = false; eq(kinds(), "boss", "boss automatique coupé : au joueur")
end)
test("prestige : seulement bloqué, sans autre action, et si les éclats valent le coup", function()
    boot(rich(0)); local z = findZone(false)
    db.shards = 10; db.totalGold = 1e30
    eq(Econ.PrestigeShards(db, F:GetEffects()) >= 10, true)
    eq(kinds(), "prestige")
    db.shards = 1e6; F:InvalidateEffects(); findZone(false); eq(kinds(), "", "gain négligeable")
    db.shards = 10; db.zone, db.mobKills = z, 50; eq(kinds(), "", "pas bloqué")
end)
test("infobulle : « À faire », 3 lignes au plus ; rien quand il n'y a rien", function()
    boot(rich(0)); findZone(true); db.gold = gps() * 3600 * 200; W.now = W.now + 6
    MM.button._scripts.OnEnter(MM.button)
    local head, n = nil, 0
    for i, l in ipairs(W.tip) do
        if l == "À faire" then head = i end
        if l:match("^%- ") then n = n + 1 end
    end
    eq(head ~= nil, true, "titre"); eq(n >= 1 and n <= 3, true, "nombre de lignes : " .. n)
    noErrors()
    boot(rich(0)); MM.button._scripts.OnEnter(MM.button)
    for _, l in ipairs(W.tip) do eq(l ~= "À faire", true, "pas de section vide") end
end)
test("MiniDock : icône intacte, la lueur n'est pas une texture du bouton, suit sa taille, sans souris", function()
    boot(rich())
    local b = MM.button
    eq(b.icon:GetTexture(), UI.LOGO_ROUND)
    eq(b.signal:GetParent(), b); eq(b.signal._all, b); eq(b.signal._mouse, false)
    for _, r in ipairs({ b:GetRegions() }) do eq(r ~= b.signal, true) end
    eq(#{ b:GetRegions() }, 2, "textures du bouton : icône et anneau")
    b.SetPoint, b.ClearAllPoints, b.SetParent = function() end, function() end, function() end   -- comme MiniDock
    db.gold = gps() * 3600 * 200; check(); eq(lit(), true); MM:Update(); noErrors()
    -- forme : halo rond sur la minimap, contour carré quand l'icône remplit le bouton (tuile MiniDock)
    local function shape(size, icon)
        b:SetSize(size, size); b.icon:SetSize(icon, icon)
        b.signal:Hide(); MM:RefreshSignal()
        eq(lit(), true, "lueur allumée")
        return b.signal.edge:IsShown(), b.signal.halo[1]:IsShown() and b.signal.halo[2]:IsShown()
    end
    local oldSize, oldIcon = b:GetWidth(), b.icon:GetWidth()
    local edge, halo = shape(36, 36)
    eq(edge, true); eq(halo, false)
    edge, halo = shape(31, 21)
    eq(edge, false); eq(halo, true)
    b:SetSize(oldSize, oldSize); b.icon:SetSize(oldIcon, oldIcon)
end)

---------------------------------------------------------------------------
print("Pourquoi je suis bloqué")
test("GetBlockInfo : chiffres de AutoWinCheck, avec le bonus en cours ; nil si la garnison gagne ou avant 100 mobs", function()
    boot(rich(1e6)); findZone(true)
    local b = F:GetBlockInfo()
    local ok, have, need = Econ.AutoWinCheck(db, (F:GetMults()), F:GetEffects())
    eq(ok, false); eq(b.have, have); eq(b.need, need); eq(b.pct, math.floor(100 * have / need)); eq(b.player, true)
    eq(b.pct < 100, true)
    db.mobKills = 50; eq(F:GetBlockInfo(), nil, "avant 100 mobs")
    db.zone, db.mobKills = 1, 100; W.now = W.now + 2; eq(F:GetBlockInfo(), nil, "gagnable")
end)
test("« cet achat suffit » : vrai exactement quand la garnison gagne après l'achat", function()
    local yes, no = 0, 0
    for _, gold in ipairs({ 1e4, 1e5, 1e6, 1e7, 1e9, 1e11, 1e13 }) do for up = 0, 8 do
        boot(rich(gold)); db.zone = findZone(true) + up
        local b = F:GetBlockInfo()
        if b and b.spend then
            local enough, sp = b.enough, b.spend
            if sp.kind == "building" then F:Buy(sp.id, sp.n)
            elseif sp.kind == "personal" then F:BuyPersonal(sp.id, sp.n)
            else
                local ups, n = {}, 0
                for _, u in ipairs(ns.Data.UPGRADES) do if gold >= u.cost and Econ.UpgradeState(db, u.id) == "available" then ups[#ups + 1] = u end end
                table.sort(ups, function(x, y) if x.cost ~= y.cost then return x.cost < y.cost end return x.id < y.id end)
                for _, u in ipairs(ups) do if n < sp.n and F:BuyUpgrade(u.id) then n = n + 1 end end
            end
            eq(Econ.CanAutoWinBoss(db, (F:GetMults()), F:GetEffects()), enough, "or " .. gold)
            if enough then yes = yes + 1 else no = no + 1 end
        end
    end end
    eq(yes > 0 and no > 0, true, "les deux cas sont vus (" .. yes .. "/" .. no .. ")")
end)
test("fenêtre : ligne visible quand on est bloqué, détail au survol, cachée sinon", function()
    boot(rich(1e9)); db.settings.autoBoss = false; findZone(true)
    UI:Show()
    eq(UI.whyRow:IsShown(), true); eq(UI.whyRow.text:GetText():match("^Garnison bloquée") ~= nil, true)
    UI.whyRow._scripts.OnEnter(UI.whyRow)
    local all = table.concat(W.tip, "\n")
    eq(all:find("Dégâts nécessaires", 1, true) ~= nil, true); eq(all:find("Meilleur achat", 1, true) ~= nil, true)
    eq(all:find("toi-même", 1, true) ~= nil, true, "rappel du combat joué")
    db.mobKills = 10; UI:Refresh(); eq(UI.whyRow:IsShown(), false)
    noErrors()
end)

---------------------------------------------------------------------------
print("Résumé au retour")
local function summary() local t = toasts[#toasts]; toasts = {}; return t end
test("absence de 9 min : rien ; 2 h : or, boss, zone ; une seule fois", function()
    boot(rich()); UI:Show(); UI:Hide(); toasts = {}
    Econ.AddGold(db, 5000); W.clock = W.clock + 540; UI:Show(); eq(summary(), nil, "9 min")
    UI:Hide()
    Econ.AddGold(db, 5000); db.gold = 0; db.counters.bossKillsTotal = 15; db.zone = 8; W.clock = W.clock + 7200
    UI:Show(); eq(summary(), "En ton absence (2 h 00) : +5,00 K po\nzone 8 atteinte  ·  boss battus : 3")
    eq(db.lastClose, nil, "repère consommé")
    UI:Refresh(); eq(summary(), nil); noErrors()
end)
test("rien ne s'est passé : rien", function()
    boot(rich()); UI:Show(); UI:Hide(); W.clock = W.clock + 7200; toasts = {}; UI:Show(); eq(summary(), nil)
end)
test("un combat qui cache la fenêtre n'est ni une fermeture ni un retour", function()
    boot(rich()); UI:Show(); toasts = {}
    W.combat = true; W.Event("PLAYER_REGEN_DISABLED"); eq(UI:IsShown(), false)
    eq(db.lastClose, nil); Econ.AddGold(db, 1e6); W.clock = W.clock + 3600
    W.combat = false; W.Event("PLAYER_REGEN_ENABLED"); eq(UI:IsShown(), true); eq(summary(), nil)
    -- fermée pendant le combat : c'est une vraie fermeture
    W.combat = true; W.Event("PLAYER_REGEN_DISABLED"); UI:Toggle(); eq(db.lastClose ~= nil, true, "repère")
    W.combat = false; W.Event("PLAYER_REGEN_ENABLED"); eq(UI:IsShown(), false)
end)
test("ouverture demandée en combat puis annulée : le résumé attend toujours", function()
    boot(rich()); UI:Show(); UI:Hide(); Econ.AddGold(db, 5000); W.clock = W.clock + 7200; toasts = {}
    W.combat = true; UI:Show(); eq(UI:IsShown(), false); UI:Toggle(); W.combat = false
    UI:Show(); eq((summary() or ""):find("+5,00 K po", 1, true) ~= nil, true)
end)
local function relog(shown, prestige)
    boot(rich()); UI:Show()
    if not shown then UI:Hide() end
    Econ.AddGold(db, 1000)
    if prestige then
        db.totalGold = 1e20
        eq(F:Prestige() > 0, true, "prestige")
        db.buildings = { peon = 50 }
    end
    W.Event("PLAYER_LOGOUT")
    eq(type(db.lastClose), "table", "repère à la déconnexion")
    local life = db.lifetimeGold - (shown and 0 or 1000)
    boot(copy(db), { clock = W.clock + 4 * 3600 })
    return life
end
test("déconnexion fenêtre fermée : gain hors ligne compté une fois", function()
    local life = relog(false)
    local offline = db.stats.offlineGold
    eq(offline > 0, true); eq(#toasts, 1, "message hors ligne habituel"); toasts = {}
    local s = F:GetAwaySummary()
    near(s.gold, db.lifetimeGold - life, "or"); near(s.gold, offline + 1000, "hors ligne + en jeu, une fois")
    UI:Show(); eq(summary():find("dont ", 1, true) ~= nil, true); noErrors()
end)
test("déconnexion fenêtre ouverte : elle se rouvre avec un seul message", function()
    relog(true)
    eq(UI:IsShown(), true); eq(#toasts, 1, "un seul message")
    eq(toasts[1]:find("^En ton absence %(4 h 00%)") ~= nil, true, toasts[1]); noErrors()
end)
test("prestige pendant l'absence : or jamais négatif, nouveau cycle annoncé", function()
    relog(false, true)
    toasts = {}; UI:Show()
    local t = summary()
    eq(t:find("nouveau cycle, zone " .. db.zone, 1, true) ~= nil, true, t); eq(t:find("%-") == nil, true, t); noErrors()
end)
test("vieille sauvegarde sans repère : aucun message, le repère part de la connexion", function()
    boot(rich()); eq(type(db.lastClose), "table"); toasts = {}; UI:Show(); eq(summary(), nil)
    boot({ version = 8, gold = 10, zone = 3 }); eq(db.gold, 10); eq(db.zone, 3); UI:Show(); noErrors()
    local s = rich(); s.settings.shown = true; boot(s); eq(#toasts, 0); eq(db.lastClose, nil); noErrors()
end)
test("repère abîmé : ignoré", function()
    for _, bad in ipairs({ 5, "x", {}, { t = "a" }, { t = 1 } }) do
        local s = rich(); s.lastClose = bad; boot(s); eq(type(db.lastClose.life), "number", "repère réparé à la connexion")
        toasts = {}; UI:Show(); eq(summary(), nil); noErrors()
    end
end)
test("tout effacer : pas de message fantôme", function()
    boot(rich()); UI:Show(); UI:Hide(); toasts = {}; W.clock = W.clock + 7200; F:HardReset(); UI:Show(); eq(summary(), nil); noErrors()
    UI:Hide(); F:HardReset(); Econ.AddGold(db, 5000); W.clock = W.clock + 7200; toasts = {}; UI:Show()
    eq((summary() or ""):find("+5,00 K po", 1, true) ~= nil, true, "le résumé repart de la remise à zéro"); noErrors()
    W.combat = true; W.Event("PLAYER_REGEN_DISABLED"); F:HardReset(); eq(db.lastClose, nil, "cachée par un combat : pas de repère")
    Econ.AddGold(db, 500); W.clock = W.clock + 900; toasts = {}
    W.combat = false; W.Event("PLAYER_REGEN_ENABLED"); eq(UI:IsShown(), true); eq(summary(), nil); noErrors()
end)

---------------------------------------------------------------------------
print("Anglais")
test("messages en anglais", function()
    boot(rich(0), { locale = "enUS" }); db.settings.autoBoss = false; findZone(true); db.gold = gps() * 3600 * 200; W.now = W.now + 6
    MM.button._scripts.OnEnter(MM.button)
    local all = table.concat(W.tip, "\n")
    eq(all:find("To do", 1, true) ~= nil, true); eq(all:find("Fight the zone", 1, true) ~= nil, true)
    UI:Show(); eq(UI.whyRow.text:GetText():match("^Garrison stuck") ~= nil, true)
    UI:Hide(); Econ.AddGold(db, 5000); W.clock = W.clock + 7200; toasts = {}; UI:Show()
    eq(toasts[1]:find("^Since your last visit") ~= nil, true); noErrors()
end)

print(string.format("%d réussis, %d échoués", passed, failures))
if failures > 0 then error(failures .. " test(s) en échec", 0) end
