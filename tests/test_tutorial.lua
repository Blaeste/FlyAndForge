-- Tests du tutoriel guidé (hors du jeu), dans les deux styles. Lancer : python tests/run.py
local HERE = (arg and arg[0] or "tests/test_tutorial.lua"):match("^(.*)[/\\][^/\\]*$") or "."
local BASE = ADDON_BASE or (HERE .. "/../FlyAndForge/")
local passed, failures = 0, 0
local function eq(a, b, what)
    if a ~= b then error((what or "valeur") .. " : attendu " .. tostring(b) .. ", obtenu " .. tostring(a), 2) end
end
local function ok(v, what) if not v then error(what or "faux", 2) end end
local function copy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, x in pairs(v) do o[k] = copy(x) end
    return o
end
local function same(a, b, path)
    if type(a) ~= "table" or type(b) ~= "table" then
        if a ~= b then error(path .. " a changé : " .. tostring(b) .. " -> " .. tostring(a), 0) end
        return
    end
    for k in pairs(a) do same(a[k], b[k], path .. "." .. tostring(k)) end
    for k in pairs(b) do if a[k] == nil then error(path .. "." .. tostring(k) .. " a disparu", 0) end end
end

local W, rect, ns, F, UI, T, db, toasts
local STYLE
local function boot(s, opt)
    opt = opt or {}
    W = assert(loadfile(HERE .. "/wow_stub.lua"))()
    rect = assert(loadfile(HERE .. "/layout_stub.lua"))()(opt.w or 1920, opt.h or 1080)
    if opt.locale then W.locale = opt.locale end
    s = s or {}
    s.settings = s.settings or {}
    s.settings.style = STYLE
    ns = W.Boot(BASE, s)
    F, UI, T = ns.F, ns.UI, ns.Tutorial
    db = F.db
end
-- /reload : même sauvegarde, tout le reste repart
local function reload() boot(copy(db)) end
local function clean() if #W.errors > 0 then error("erreur Lua : " .. W.errors[1], 2) end end
local function old(gold)
    return { version = 8, gold = gold or 5000, totalGold = 1e12, lifetimeGold = 1e12, zone = 5, mobKills = 10, prestiges = 1,
        shards = 40, shardsSpent = 10, buildings = { peon = 50, mine = 40 }, clicks = 500,
        counters = { bossKillsTotal = 12, maxZone = 20 }, settings = {} }
end
local function press(b) b._scripts.OnClick(b) end
local function escape()                               -- CloseSpecialWindows du jeu
    for _, name in pairs(UISpecialFrames) do local f = _G[name]; if f and f:IsShown() then f:Hide() end end
end
local function combat(on) W.combat = on; W.Event(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED") end
local function state() return db.settings.tutorial and db.settings.tutorial.s end

local function test(name, fn)
    for _, st in ipairs({ "moderne", "wow" }) do
        STYLE = st
        local good, err = pcall(fn)
        if good then passed = passed + 1; print("  ok   " .. name .. " [" .. st .. "]")
        else failures = failures + 1; print("  FAIL " .. name .. " [" .. st .. "]\n       " .. tostring(err)) end
    end
end

print("Premier lancement")
test("nouveau joueur : rien à la connexion, visite à la première ouverture, une seule fois", function()
    boot(); eq(state(), "new"); eq(UI:IsShown(), false); eq(T:IsRunning(), false)
    UI:Toggle(); eq(T:IsActive(), true); eq(T.step, 1); eq(T.bubble.count:GetText(), "1 / " .. #T.STEPS)
    T:Finish(); eq(state(), "done"); eq(UI:IsShown(), true); eq(UI.currentTab, "garrison")
    UI:Toggle(); UI:Toggle(); eq(T:IsRunning(), false)
    reload(); UI:Hide(); UI:Show(); eq(T:IsRunning(), false, "autre personnage ou autre session"); clean()
end)
test("nouveau joueur qui se reconnecte sans avoir ouvert la fenêtre : toujours proposé", function()
    boot(); reload(); eq(state(), "new"); UI:Show(); eq(T:IsActive(), true)
end)
test("joueur existant : pas de visite, un seul message", function()
    boot(old()); eq(state(), "old"); W.printed = {}
    local n = 0
    F.Print = function(_, m) if m:find("/ff tuto", 1, true) then n = n + 1 end end
    UI:Show(); eq(T:IsRunning(), false); eq(n, 1); eq(state(), "done")
    UI:Hide(); UI:Show(); eq(n, 1); clean()
end)
test("fenêtre rouverte par l'addon à la connexion : pas de visite ni de message", function()
    local s = { settings = { shown = true } }
    boot(s); eq(UI:IsShown(), true); eq(T:IsRunning(), false); eq(state(), "new")
end)

print("Déroulé")
test("toutes les étapes : 8 onglets, élément montré visible, texte court et complet, bulle à l'écran", function()
    for _, sc in ipairs({ { 1920, 1080 }, { 1024, 768 }, { 700, 768 } }) do
        boot(nil, { w = sc[1], h = sc[2] }); UI:Show()
        local seen = {}
        for i, step in ipairs(T.STEPS) do
            eq(T.step, i); eq(UI.currentTab, step.tab, step.id); seen[step.tab] = true
            ok(T:Anchor(step), "élément introuvable : " .. step.id); eq(T.hole:IsShown(), true); eq(T.veil.full:IsShown(), false)
            local h, f = rect(T.hole), rect(T.veil)
            ok(h[1] >= f[1] - 1 and h[3] <= f[3] + 1 and h[2] >= f[2] - 1 and h[4] <= f[4] + 1, "mise en évidence hors du voile : " .. step.id)
            local b = rect(T.bubble)
            ok(b[1] >= 0 and b[3] <= sc[1], "bulle hors de l'écran sur les côtés : " .. step.id .. " " .. b[1] .. " " .. b[3])
            local win = rect(UI.frame)
            ok(b[2] >= win[2] - 0.01 and b[4] <= win[4] + 0.01, "bulle plus haute ou plus basse que la fenêtre : " .. step.id)
            local title, text = T:StepText(step)
            ok(#title > 0 and not text:find("%%[ds]"), "texte incomplet")
            local _, n = (text .. " "):gsub("[%.!%?] ", "")
            ok(n >= 1 and n <= 2, step.id .. " : " .. n .. " phrases")
            ok(rect(T.bubble.text)[4] <= rect(T.bubble.count)[2] + 0.01, "texte sur les boutons : " .. step.id)
            if i < #T.STEPS then press(T.bubble.next) end
        end
        local n = 0
        for _ in pairs(seen) do n = n + 1 end
        eq(n, 8, "onglets vus"); eq(T.bubble.next:GetText() or T.bubble.next:GetFontString():GetText(), "Terminer")
        press(T.bubble.next); eq(T:IsRunning(), false); eq(state(), "done"); clean()
    end
end)
test("Précédent, Suivant, Passer ; Précédent grisé au début", function()
    boot(); UI:Show(); eq(T.bubble.prev.enabledState, false)
    press(T.bubble.prev); eq(T.step, 1); press(T.bubble.next); press(T.bubble.next); press(T.bubble.prev); eq(T.step, 2)
    press(T.bubble.skip); eq(T:IsRunning(), false); eq(state(), "done"); eq(T.veil:IsShown(), false); clean()
end)
test("Échap ferme la visite et laisse la fenêtre ; ensuite Échap ferme la fenêtre", function()
    boot(); UI:Show(); T:Next(); escape()
    eq(T:IsRunning(), false); eq(UI:IsShown(), true); eq(state(), "done")
    escape(); eq(UI:IsShown(), false); clean()
end)
test("la croix, ou la fenêtre fermée par une commande, termine proprement", function()
    boot(); UI:Show(); press(T.bubble.close); eq(T:IsRunning(), false); eq(state(), "done")
    T:Replay(); eq(T:IsActive(), true); UI:Toggle(); eq(UI:IsShown(), false); eq(T:IsRunning(), false)
    escape(); UI:Show(); eq(T:IsRunning(), false); escape(); eq(UI:IsShown(), false); clean()
end)
test("onglet Mythique verrouillé : expliqué avec sa condition, jamais déverrouillé ; autre texte une fois ouvert", function()
    local function mythic() for i, s in ipairs(T.STEPS) do if s.id == "mythic" then return i, s end end end
    boot(); UI:Show(); local i, s = mythic()
    while T.step < i do T:Next() end
    ok(T.bubble.text:GetText():find("atteins la zone 20", 1, true)); eq(ns.Econ.MythicUnlocked(db), false); eq(UI.currentTab, "mythic")
    T:Finish(); eq(UI.currentTab, "garrison")
    boot(old()); _, s = mythic(); local _, text = T:StepText(s); ok(not text:find("verrouillé")); ok(text:find("la clé peut baisser", 1, true))
end)
test("élément introuvable, caché ou en erreur : bulle centrée, aucune erreur", function()
    boot(); UI:Show()
    local s = T.STEPS[1]
    local keep = s.anchor
    for _, a in ipairs({ "nexistepas", function() error("x") end, function() return nil end, "castRow" }) do
        s.anchor = a; T:Render()
        eq(T.hole:IsShown(), false); eq(T.veil.full:IsShown(), true)
        local b, f = rect(T.bubble), rect(UI.frame)
        ok(math.abs((b[1] + b[3]) - (f[1] + f[3])) < 1, "pas centrée")
    end
    s.anchor = keep; clean()
end)

print("Interruptions")
test("/reload au milieu : pas de relance seule, reprise une fois à la même étape, puis plus rien", function()
    boot(); UI:Show(); T:Next(); T:Next(); T:Next(); eq(T.step, 4)
    reload(); eq(UI:IsShown(), true); eq(T:IsRunning(), false, "relancée seule à la connexion")
    UI:Hide(); UI:Show(); eq(T.step, 4); T:Next()
    reload(); UI:Hide(); UI:Show(); eq(T:IsRunning(), false, "relancée en boucle"); eq(state(), "done"); clean()
end)
test("ouverte en combat : la visite attend la fin, fenêtre cachée ou non en combat", function()
    for _, hide in ipairs({ true, false }) do
        boot({ settings = { hideInCombat = hide } }); combat(true)
        UI:Show(); eq(T:IsRunning(), false); eq(state(), "new")
        combat(false); eq(UI:IsShown(), true); eq(T:IsActive(), true); clean()
    end
end)
test("ouverte puis refermée pendant le combat : rien à la fin", function()
    boot(); combat(true); UI:Show(); UI:Hide(); combat(false); eq(UI:IsShown(), false); eq(T:IsRunning(), false); eq(state(), "new")
end)
test("combat pendant la visite : pause, puis reprise à la même étape", function()
    for _, hide in ipairs({ true, false }) do
        boot({ settings = { hideInCombat = hide } }); UI:Show(); T:Next(); T:Next()
        combat(true); eq(T:IsActive(), false); eq(T.veil:IsShown(), false); eq(UI:IsShown(), not hide)
        combat(false); eq(T:IsActive(), true); eq(T.step, 3); eq(T.veil:IsShown(), true); clean()
    end
end)
test("messages retenus pendant la visite, montrés après", function()
    boot(); UI:Show(); UI:Toast("a"); UI:Toast("b"); eq(#T.held, 2); eq(#UI:TakeToasts(), 0)
    T:Finish(); local t = UI:TakeToasts(); eq(#t, 2); eq(t[1][1], "a")
    -- déjà à l'écran quand la visite commence (résumé au retour)
    UI:Toast("résumé"); T:Replay(); eq(#UI:TakeToasts(), 0); T:Finish(); eq(UI:TakeToasts()[1][1], "résumé"); clean()
end)
test("remise à zéro pendant la visite", function()
    boot(); UI:Show(); T:Next(); F:HardReset(); eq(T:IsRunning(), false); eq(state(), "done"); clean()
end)

print("Relance")
test("bouton des réglages et /ff tuto ; retour à l'onglet de départ", function()
    boot(old()); UI:Show(); UI:SelectTab("talents"); UI:ToggleSoundPanel(); press(UI.soundPanel.tutorial)
    eq(T:IsActive(), true); eq(T.step, 1); eq(UI.soundPanel:IsShown(), false)
    T:Next(); eq(state(), "done", "une relecture ne change rien d'enregistré"); T:Finish(); eq(UI.currentTab, "talents")
    UI:Hide(); SlashCmdList.FLYANDFORGE("tuto"); eq(UI:IsShown(), true); eq(T:IsActive(), true); clean()
end)
test("relance en combat, pendant un boss ou une clé : reportée ou refusée", function()
    boot(old()); UI:Show(); combat(true); T:Replay(); eq(T:IsRunning(), false); combat(false); UI:Show()
    db.settings.autoBoss = false; db.mobKills = 100; T:Finish(); T.pending = nil
    F:ChallengeBoss(); eq(db.fighting, "boss"); T:Replay(); eq(T:IsRunning(), false); clean()
end)
test("relance demandée en combat : la visite s'ouvre à la fin", function()
    for _, hide in ipairs({ true, false }) do
        boot(old()); db.settings.hideInCombat = hide; UI:Show(); combat(true); T:Replay(); eq(T:IsRunning(), false)
        combat(false); eq(T:IsActive(), true); clean()
    end
end)

test("relance demandée en combat, fenêtre fermée : elle s'ouvre à la fin ; oubliée si le joueur referme", function()
    boot(old()); combat(true); T:Replay(); eq(UI:IsShown(), false); combat(false)
    eq(UI:IsShown(), true); eq(T:IsActive(), true); T:Finish()
    db.settings.hideInCombat = false; combat(true); T:Replay(); escape(); combat(false)
    eq(UI:IsShown(), false); UI:Show(); eq(T:IsRunning(), false); clean()
end)
test("Alt+Z ou cinématique : pause, puis reprise à la même étape", function()
    boot(); UI:Show(); T:Next(); T:Next()
    UIParent:Hide(); eq(T:IsActive(), false); eq(state(), "run")
    UIParent:Show(); eq(T:IsActive(), true); eq(T.step, 3); eq(T.veil:IsShown(), true); clean()
end)
test("boss lancé par commande pendant la visite : les clics sont rendus, reprise ensuite", function()
    boot(); db.settings.autoBoss = false; UI:Show(); T:Next(); db.mobKills = 100
    F:ChallengeBoss(); eq(T:IsActive(), false); eq(T.veil:IsShown(), false); eq(state(), "run")
    UI:Hide(); UI:Show(); eq(T:IsActive(), false, "combat encore en cours")
    db.fighting = "mob"; db.mobKills = 0; T:Replay(); eq(T:IsActive(), true); eq(T.step, 2); clean()
end)
test("clé mythique en cours : relance refusée ; question ouverte : fermée par la visite", function()
    boot(old()); db.counters.maxZone = 40; UI:Show(); F:StartMythic(true, true); T:Replay(); eq(T:IsRunning(), false)
    boot(old()); UI:Show(); UI:Confirm("a", "oui", function() end); T:Replay(); eq(T:IsActive(), true); eq(UI.confirm:IsShown(), false)
end)
test("bascule Garnison / Personnage rétablie à la fin", function()
    boot(old()); UI:Show(); UI:SetGarrisonSub("personal"); T:Replay(); eq(UI.garrisonLeft:IsShown(), true)
    T:Finish(); eq(UI.garrisonSub, "personal"); eq(UI.garrisonRight:IsShown(), true); eq(UI.garrisonLeft:IsShown(), false)
end)
test("résumé au retour jamais perdu, 4 messages au plus", function()
    boot(old()); UI:Show(); UI:TakeToasts(); UI:Toast("résumé"); T:Replay()
    for i = 1, 6 do UI:Toast("m" .. i) end
    T:Finish()
    local t = {}
    for i, x in ipairs(UI:TakeToasts()) do t[i] = x[1] end
    eq(table.concat(t, ","), "résumé,m4,m5,m6")
end)
test("aucun rare, point faible ni incantation pendant la visite", function()
    boot(old()); UI:Show(); T:Replay()
    local n = 0
    for _, e in ipairs({ "RARE_SPAWN", "WEAK_SPAWN", "BOSS_CAST_START" }) do F:RegisterCallback(e, function() n = n + 1 end) end
    local function run(s) for _ = 1, s do W.now = W.now + 1; ns.Events:Update(W.now, 1) end end
    run(600); eq(n, 0); eq(F:GetRare(), nil); T:Finish(); run(600); ok(n > 0, "les rares reviennent après"); clean()
end)
test("bonus affichés : ceux du joueur", function()
    boot(old())
    local s; for _, x in ipairs(T.STEPS) do if x.id == "bonus" then s = x end end
    local _, a = T:StepText(s); ok(a:find("griffon ×3,", 1, true))
    F:GetEffects().bonus.taxi = 0.85; local _, b = T:StepText(s); ok(b:find("griffon ×3,85", 1, true), b)
end)

print("Partie intacte")
test("visite complète : sauvegarde identique ; la souris est prise par le voile", function()
    for _, s in ipairs({ {}, old(1e9) }) do
        boot(s); UI:Show()
        if T:IsRunning() then T:Finish() end
        local before = copy(db)
        T:Replay(); eq(T:IsActive(), true)
        ok(T.veil:GetFrameLevel() > UI.frame:GetFrameLevel() + 100); eq(T.veil._mouse, true, "clics bloqués")
        for _ = 1, #T.STEPS do T:Next() end
        eq(T:IsRunning(), false); same(db, before, "db"); clean()
    end
end)
test("aucun boss lancé pendant la visite, lancement automatique repris ensuite", function()
    boot(old()); db.zone = 5; db.mobKills = 100; T:Classify(); db.settings.tutorial = { s = "done" }; db.settings.autoBoss = false
    UI:Show(); T:Replay(); db.settings.autoBoss = true
    for _ = 1, 40 do W.now = W.now + 1; for _, t in ipairs(W.tickers) do pcall(t.fn or t[1] or t) end end
    eq(db.fighting, "mob"); eq(db.zone, 5)
    T:Finish()
    for _ = 1, 10 do W.now = W.now + 1; for _, t in ipairs(W.tickers) do pcall(t.fn or t[1] or t) end end
    eq(db.fighting, "boss", "lancement automatique après la visite"); clean()
end)

print("Langues")
test("chaque titre, texte et bouton est traduit en anglais", function()
    boot(nil, { locale = "enUS" }); UI:Show()
    for _, s in ipairs(T.STEPS) do
        for _, k in ipairs({ s.title, s.text, s.lockedText }) do
            local v = rawget(ns.L, k) or ns.L[k]
            ok(v and (v ~= k or k == "Collection" or k == "Ascension" or k == "Talents"), "non traduit : " .. k)
        end
        local _, text = T:StepText(s); ok(not text:find("%%[ds]"), s.id)
    end
    eq(T.bubble.skip:GetFontString():GetText(), "Skip"); clean()
end)

print(string.format("%d réussis, %d échoués", passed, failures))
if failures > 0 then error(failures .. " test(s) en échec", 0) end
