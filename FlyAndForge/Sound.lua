-- Fly & Forge : bruitages. Uniquement des sons du jeu (SOUNDKIT), aucun fichier audio ajouté.
-- Chaque événement a une liste de candidats, le premier disponible est joué :
--   "NOM"         -> SOUNDKIT.NOM s'il existe (PlaySound)
--   nombre        -> identifiant de SoundKit (PlaySound), toujours tenté en dernier recours
--   { file = id } -> PlaySoundFile(fileDataID) dans un pcall
-- Volume : WoW n'a pas de volume par son. On choisit le CANAL (settings.soundChannel) et le joueur
-- règle le volume de ce canal dans Système > Son. Les CVars de volume ne sont JAMAIS modifiées ici.
local ADDON, ns = ...
local L = ns.L
local S = {}
ns.Sound = S

---------------------------------------------------------------------------
-- Réglages : soundMuted, soundLevel ("tout" | "important" | "off"), soundChannel, soundCats
---------------------------------------------------------------------------
S.LEVELS = {
    { id = "tout",      label = "Tout" },
    { id = "important", label = "Important" },
    { id = "off",       label = "Off" },
}
S.CHANNELS = {
    { id = "SFX",      key = "sfx",      label = "Effets sonores" },
    { id = "Master",   key = "master",   label = "Général" },
    { id = "Ambience", key = "ambience", label = "Ambiance" },
    { id = "Dialog",   key = "dialog",   label = "Dialogues" },
    { id = "Music",    key = "music",    label = "Musique" },
}
S.CATS = {
    { id = "clicks",   label = "Clics",       aliases = { "clics", "clic", "clicks" } },
    { id = "mobs",     label = "Mobs",        aliases = { "mobs", "mob" } },
    { id = "boss",     label = "Boss",        aliases = { "boss" } },
    { id = "rares",    label = "Rares",       aliases = { "rares", "rare" } },
    { id = "loot",     label = "Butin",       aliases = { "butin", "loot" } },
    { id = "progress", label = "Progression", aliases = { "progression", "progress", "achats" } },
    { id = "spells",   label = "Sorts",       aliases = { "sorts", "sort", "spells" } },
}

local function DB() return ns.F and ns.F.db end

-- pose les défauts un par un ; reprend proprement les anciens réglages (sound / soundClicks)
function S:Settings()
    local db = DB()
    if not db or not db.settings then return nil end
    local st = db.settings
    if st.soundMuted == nil then st.soundMuted = (st.sound == false) end
    if st.soundLevel == nil then st.soundLevel = "tout" end
    if st.soundChannel == nil then st.soundChannel = "SFX" end
    if type(st.soundCats) ~= "table" then st.soundCats = {} end
    local oldClicks = st.soundClicks
    for _, c in ipairs(S.CATS) do
        if st.soundCats[c.id] == nil then
            st.soundCats[c.id] = not ((c.id == "clicks" or c.id == "mobs") and oldClicks == false)
        end
    end
    st.sound, st.soundClicks = nil, nil          -- remplacés par soundMuted / soundCats
    return st
end

local listeners = {}
function S:OnChange(fn) listeners[#listeners + 1] = fn end
local function Changed()
    for _, fn in ipairs(listeners) do pcall(fn) end
end

local function Find(list, field, value)
    for _, x in ipairs(list) do
        if x[field] == value then return x end
    end
end

function S:IsMuted()
    local st = self:Settings()
    return st and (st.soundMuted or st.soundLevel == "off") or false
end
function S:ToggleMute()
    local st = self:Settings()
    if not st then return end
    if self:IsMuted() then
        st.soundMuted = false
        if st.soundLevel == "off" then st.soundLevel = "tout" end   -- « réactiver » depuis le niveau Off
    else
        st.soundMuted = true
    end
    Changed()
    return not self:IsMuted()
end
function S:SetLevel(id)
    local st = self:Settings()
    if not st or not Find(S.LEVELS, "id", id) then return false end
    st.soundLevel = id
    if id ~= "off" then st.soundMuted = false end
    Changed()
    return true
end
function S:SetChannel(keyOrId)
    local st = self:Settings()
    local ch = Find(S.CHANNELS, "key", tostring(keyOrId):lower()) or Find(S.CHANNELS, "id", keyOrId)
    if not st or not ch then return nil end
    st.soundChannel = ch.id
    Changed()
    return ch
end
function S:CycleChannel()
    local st = self:Settings()
    if not st then return end
    for i, ch in ipairs(S.CHANNELS) do
        if ch.id == st.soundChannel then
            return self:SetChannel(S.CHANNELS[i % #S.CHANNELS + 1].id)
        end
    end
    return self:SetChannel("SFX")
end
function S:ChannelInfo()
    local st = self:Settings()
    return Find(S.CHANNELS, "id", st and st.soundChannel or "SFX") or S.CHANNELS[1]
end
function S:FindCat(word)
    word = tostring(word or ""):lower()
    for _, c in ipairs(S.CATS) do
        if c.id == word then return c end
        for _, a in ipairs(c.aliases) do
            if a == word then return c end
        end
    end
end
function S:ToggleCat(id)
    local st = self:Settings()
    if not st or st.soundCats[id] == nil then return nil end
    st.soundCats[id] = not st.soundCats[id]
    Changed()
    return st.soundCats[id]
end
function S:CatOn(id)
    local st = self:Settings()
    return st and st.soundCats[id] ~= false
end

---------------------------------------------------------------------------
-- Catalogue des sons
---------------------------------------------------------------------------
-- class : "click" (fenêtre ouverte), "normal" (fenêtre ouverte), "big" (joué même fenêtre fermée)
-- cat   : catégorie activable ; important : joué au niveau « Important » ; gap : intervalle minimal (s)
local SOUNDS = {
    click     = { class = "click",  cat = "clicks",   gap = 0.08, label = "Clic",
                  variants = { { "LOOT_WINDOW_COIN_SOUND", 120 }, { "IG_BACKPACK_COIN_SELECT", 120 }, { "IG_BACKPACK_COIN_OK", 120 } } },
    mob       = { class = "click",  cat = "mobs",     gap = 0.33, label = "Mob tué",           { "MONEY_FRAME_OPEN", 891 } },
    noRes     = { class = "click",  cat = "clicks",   gap = 0.5,  label = "Clic refusé (plus de ressource)", { "UI_ERROR_MESSAGE", "IG_MAINMENU_OPTION_CHECKBOX_OFF", 857 } },
    bossWindow  = { class = "normal", cat = "boss",   gap = 2,    important = true, label = "Fenêtre de boss (alerte)", { "RAID_WARNING", 8959 } },
    spotShow    = { class = "normal", cat = "boss",   gap = 0.25, label = "Point faible : apparition", { "IG_MAINMENU_OPTION_CHECKBOX_ON", 856 } },
    spotHit     = { class = "normal", cat = "boss",   gap = 0.05, label = "Point faible : touché", { "UI_GARRISON_MISSION_THREAT_COUNTERED", "LOOT_WINDOW_COIN_SOUND", 120 } },
    spotGold    = { class = "normal", cat = "boss",   gap = 0.1,  label = "Point faible doré", { "UI_EPICLOOT_TOAST", "UI_IG_STORE_PURCHASE_DELIVERED_TOAST_01", 31578 } },
    mythicStart = { class = "normal", cat = "boss",   gap = 1,    important = true, label = "Mythique : départ", { "PVP_THROUGH_QUEUE", "READY_CHECK", 8960 } },
    mythicTimed = { class = "big",    cat = "boss",   gap = 1,    important = true, label = "Mythique : dans les temps", { "UI_WORLDQUEST_COMPLETE", "UI_EPICLOOT_TOAST", 31578 } },
    mythicFail  = { class = "normal", cat = "boss",   gap = 1,    important = true, label = "Mythique : hors délai", { "UI_LOSS_OF_CONTROL_START", "IG_QUEST_LOG_ABANDON_QUEST", 846 } },
    collection  = { class = "big",    cat = "progress", gap = 0.5, important = true, label = "Collection débloquée", { "UI_IG_STORE_PURCHASE_DELIVERED_TOAST_01", "UI_EPICLOOT_TOAST", 31578 } },
    ascend      = { class = "big",    cat = "progress", gap = 2,  important = true, label = "Ascension", { "UI_LEGENDARY_LOOT_TOAST", "LEVELUPSOUND", "LEVELUP", 888 } },
    paragon     = { class = "normal", cat = "progress", gap = 0.3, label = "Parangon (rang)", { "IG_QUEST_LIST_COMPLETE", "MONEY_FRAME_OPEN", 891 } },
    exhaust   = { class = "click",  cat = "clicks",   gap = 1.5,  label = "Épuisement (ressource vidée)", { "UI_LOSS_OF_CONTROL_START", "IG_QUEST_LOG_ABANDON_QUEST", 846 } },
    clickCrit = { class = "click",  cat = "clicks",   gap = 0.12, label = "Critique au clic",  { "UI_GARRISON_MISSION_THREAT_COUNTERED", "UI_EPICLOOT_TOAST", "LOOT_WINDOW_COIN_SOUND", 120 } },
    challenge = { class = "normal", cat = "boss",     gap = 1,    important = true, label = "Boss : début du combat", { "RAID_WARNING", 8959 } },
    tick      = { class = "normal", cat = "boss",     gap = 0.5,  important = true, label = "Chrono : 5 dernières secondes", { "ALARM_CLOCK_WARNING_3", "IG_MAINMENU_OPTION_CHECKBOX_ON", 856 } },
    bossKill  = { class = "big",    cat = "boss",     gap = 1,    important = true, label = "Boss vaincu",       { "UI_WORLDQUEST_COMPLETE", "READY_CHECK", 8960 } },
    bossFail  = { class = "normal", cat = "boss",     gap = 1,    important = true, label = "Boss : échec",      { "UI_LOSS_OF_CONTROL_START", "IG_QUEST_LOG_ABANDON_QUEST", 846 } },
    weak      = { class = "normal", cat = "boss",     gap = 0.5,  label = "Point faible",      { "IG_MAINMENU_OPTION_CHECKBOX_ON", 856 } },
    crit      = { class = "normal", cat = "boss",     gap = 0.1,  label = "Coup critique",     { "UI_GARRISON_MISSION_THREAT_COUNTERED", "LOOT_WINDOW_COIN_SOUND", 120 } },
    cast      = { class = "normal", cat = "boss",     gap = 0.5,  label = "Boss : incantation", { "UI_LOSS_OF_CONTROL_START", "IG_PLAYER_INVITE", 880 } },
    interrupt = { class = "normal", cat = "boss",     gap = 0.3,  label = "Interruption réussie", { "IG_MAINMENU_OPTION_CHECKBOX_OFF", 857 } },
    rare      = { class = "normal", cat = "rares",    gap = 1,    important = true, label = "Rare : apparition", { "UI_RAID_BOSS_WHISPER_WARNING", "RAID_WARNING", 8959 } },
    rareCatch = { class = "normal", cat = "rares",    gap = 0.5,  important = true, label = "Rare : attrapé (jackpot)", { "UI_EPICLOOT_TOAST", "LOOT_WINDOW_COIN_SOUND", 120 } },
    rareFlee  = { class = "normal", cat = "rares",    gap = 0.5,  important = true, label = "Rare : enfui",      { "IG_QUEST_LIST_CLOSE", "IG_MAINMENU_CLOSE", 851 } },
    loot      = { class = "normal", cat = "loot",     gap = 0.3,  label = "Butin (vert/bleu)", { "IG_BACKPACK_OPEN", 862 } },
    lootEpic  = { class = "big",    cat = "loot",     gap = 0.5,  important = true, label = "Butin épique",      { "UI_EPICLOOT_TOAST", 31578 } },
    lootLeg   = { class = "big",    cat = "loot",     gap = 0.5,  important = true, label = "Butin légendaire",  { "UI_LEGENDARY_LOOT_TOAST", 63971, "UI_EPICLOOT_TOAST", 31578 } },
    building  = { class = "normal", cat = "progress", gap = 0.15, label = "Bâtiment acheté",   { "IG_BACKPACK_COIN_OK", "LOOT_WINDOW_COIN_SOUND", 120 } },
    upgrade   = { class = "normal", cat = "progress", gap = 0.2,  label = "Amélioration achetée", { "UI_IG_STORE_PURCHASE_DELIVERED_TOAST_01", "MONEY_FRAME_OPEN", 891 } },
    tier      = { class = "normal", cat = "progress", gap = 0.5,  label = "Palier atteint",    { "UI_BONUS_LOOT_ROLL_END", "IG_QUEST_LIST_COMPLETE", "MONEY_FRAME_OPEN", 891 } },
    achieve   = { class = "big",    cat = "progress", gap = 0.5,  important = true, label = "Haut fait",         { "UI_ACHIEVEMENT_EARNED", "ACHIEVEMENT_MENU_OPEN", "READY_CHECK", 8960 } },
    prestige  = { class = "normal", cat = "progress", gap = 1,    important = true, label = "Faveur des Titans", { "LEVELUPSOUND", "LEVELUP", 888 } },
    zone      = { class = "normal", cat = "progress", gap = 1,    label = "Nouvelle zone",     { "UI_WORLDQUEST_START", "IG_QUEST_LIST_OPEN", 875 } },
    spell     = { class = "normal", cat = "spells",   gap = 0.2,  label = "Sort lancé",        { "IG_SPELLBOOK_OPEN", "IG_ABILITY_OPEN", 829 } },
}
-- ordre de /ff test son
local ORDER = { "click", "clickCrit", "noRes", "exhaust", "mob", "building", "upgrade", "tier", "spell", "weak", "crit", "cast", "interrupt",
                "rare", "rareCatch", "rareFlee", "challenge", "tick", "bossKill", "bossFail",
                "loot", "lootEpic", "lootLeg", "achieve", "zone", "prestige",
                "mythicStart", "mythicTimed", "mythicFail", "collection", "paragon", "ascend",
                "bossWindow", "spotShow", "spotHit", "spotGold" }
S.SOUNDS, S.ORDER = SOUNDS, ORDER

local last = {}
local variantIndex = 0

local function WindowShown()
    return ns.UI and ns.UI.IsShown and ns.UI:IsShown() or false
end

-- joue le premier candidat disponible sur le canal choisi ; renvoie ce qui a été joué (pour /ff test son)
local function PlayList(list, channel)
    if type(list) ~= "table" then return nil end
    for _, c in ipairs(list) do
        if type(c) == "string" then
            local id = SOUNDKIT and SOUNDKIT[c]
            if id and PlaySound then
                local ok = pcall(PlaySound, id, channel)
                if ok then return c end
            end
        elseif type(c) == "number" then
            if PlaySound then
                local ok, willPlay = pcall(PlaySound, c, channel)
                if ok and willPlay ~= false then return "SoundKit " .. c end
            end
        elseif type(c) == "table" and c.file then
            if PlaySoundFile then
                local ok, willPlay = pcall(PlaySoundFile, c.file, channel)
                if ok and willPlay ~= false then return L["fichier %s"]:format(tostring(c.file)) end
            end
        end
    end
    return nil
end

local function Candidates(def)
    if def.variants then
        variantIndex = variantIndex % #def.variants + 1
        return def.variants[variantIndex]
    end
    return def[1]
end

-- Règles : coupé / niveau Off -> rien ; niveau Important -> seulement les sons « important » ;
-- catégorie désactivée -> rien ; en combat, rien si la fenêtre est fermée ;
-- fenêtre fermée : seulement les « big » ; clics, mobs et sons normaux : fenêtre ouverte.
function S:Allowed(def)
    local st = self:Settings()
    if not st then return false end
    if st.soundMuted or st.soundLevel == "off" then return false end
    if st.soundLevel == "important" and not def.important then return false end
    if def.cat and st.soundCats[def.cat] == false then return false end
    local shown = WindowShown()
    if InCombatLockdown and InCombatLockdown() and not shown then return false end
    if def.class == "big" then return true end
    return shown
end

function S:Play(key, force)
    local def = SOUNDS[key]
    if not def then return nil end
    if not force then
        if not self:Allowed(def) then return nil end
        local now = GetTime()
        if last[key] and now - last[key] < (def.gap or 0) then return nil end
        last[key] = now
    end
    return PlayList(Candidates(def), self:ChannelInfo().id)
end

local function Say(msg)
    if ns.F and ns.F.Print then ns.F:Print(msg) else DEFAULT_CHAT_FRAME:AddMessage(msg) end
end

-- /ff test son : joue chaque son à la suite (toutes les 0,7 s) avec son nom dans le chat (ignore les filtres)
function S:Test()
    local ch = self:ChannelInfo()
    Say(L["test des bruitages : %d sons, un toutes les 0,7 s, sur le canal « %s »."]:format(#ORDER, L[ch.label]))
    for i, key in ipairs(ORDER) do
        C_Timer.After((i - 1) * 0.7, function()
            local used = S:Play(key, true)
            Say(string.format("%d/%d  |cffffff00%s|r  (%s)", i, #ORDER, L[SOUNDS[key].label],
                used or L["|cffff6666aucun son disponible|r"]))
        end)
    end
end

-- résumé lisible de l'état (pour /ff son)
function S:Describe()
    local st = self:Settings()
    if not st then return L["pas encore chargé."] end
    local lvl = Find(S.LEVELS, "id", st.soundLevel) or S.LEVELS[1]
    local cats = {}
    for _, c in ipairs(S.CATS) do
        cats[#cats + 1] = (st.soundCats[c.id] ~= false and "|cff66ff66" or "|cffff6666") .. L[c.label] .. "|r"
    end
    return L["bruitages %s  ·  niveau |cffffff00%s|r  ·  canal |cffffff00%s|r\n  catégories : %s"]:format(
        st.soundMuted and L["|cffff6666coupés|r"] or L["|cff66ff66actifs|r"], L[lvl.label], L[self:ChannelInfo().label],
        table.concat(cats, ", "))
end

---------------------------------------------------------------------------
-- Chrono du boss : un tic par seconde pendant les 5 dernières secondes
---------------------------------------------------------------------------
local countdown = CreateFrame("Frame")
countdown:Hide()
countdown:SetScript("OnUpdate", function(self)
    if not self.ends then self:Hide() return end
    local left = self.ends - GetTime()
    if left <= 0 then
        self.ends = nil
        self:Hide()
        return
    end
    local sec = math.ceil(left)
    if sec <= 5 and sec ~= self.lastSec then
        self.lastSec = sec
        S:Play("tick")
    end
end)

local function StopCountdown()
    countdown.ends = nil
    countdown:Hide()
end

---------------------------------------------------------------------------
-- Abonnements
---------------------------------------------------------------------------
local F = ns.F
if F and F.RegisterCallback then
    F:RegisterCallback("READY", function() S:Settings(); Changed() end)

    F:RegisterCallback("MOBS_KILLED", function(count) if (count or 0) > 0 then S:Play("mob") end end)
    -- V4 : ressource de clic
    F:RegisterCallback("RESOURCE_EMPTY", function() S:Play("noRes") end)
    F:RegisterCallback("CLICK_CRIT", function() S:Play("clickCrit") end)
    F:RegisterCallback("RESOURCE_EXHAUSTED", function() S:Play("exhaust") end)
    -- V5 : fin de jeu
    F:RegisterCallback("MYTHIC_START", function() S:Play("mythicStart") end)
    -- V6 : points faibles du boss (l'ouverture de la fenêtre de boss joue « bossWindow », appelé par UI.lua)
    F:RegisterCallback("BOSS_SPOT_SHOW", function() S:Play("spotShow") end)
    F:RegisterCallback("BOSS_SPOT_HIDE", function(spot, hit)
        if hit then S:Play((spot and spot.golden) and "spotGold" or "spotHit") end
    end)
    F:RegisterCallback("MYTHIC_END", function(timed) S:Play(timed and "mythicTimed" or "mythicFail") end)
    F:RegisterCallback("COLLECTION_UNLOCKED", function() S:Play("collection") end)
    F:RegisterCallback("ASCENDED", function() S:Play("ascend") end)
    F:RegisterCallback("PARAGON_LEARNED", function() S:Play("paragon") end)
    F:RegisterCallback("BOSS_CHALLENGE", function(enemy, bossEnds)
        -- V6 : l'alerte est jouée à l'ouverture de la fenêtre de boss (son « bossWindow »)
        if bossEnds then
            countdown.ends, countdown.lastSec = bossEnds, nil
            countdown:Show()
        end
    end)
    F:RegisterCallback("BOSS_KILLED", function() StopCountdown(); S:Play("bossKill") end)
    F:RegisterCallback("BOSS_FAILED", function() StopCountdown(); S:Play("bossFail") end)
    F:RegisterCallback("RESET", StopCountdown)
    F:RegisterCallback("PRESTIGE", function() StopCountdown(); S:Play("prestige") end)

    F:RegisterCallback("RARE_SPAWN", function()
        local db = DB()
        if db and db.settings and db.settings.rareSound == false then return end   -- réglage V2 respecté
        S:Play("rare")
    end)
    F:RegisterCallback("RARE_CAUGHT", function() S:Play("rareCatch") end)
    F:RegisterCallback("RARE_ESCAPED", function() S:Play("rareFlee") end)

    F:RegisterCallback("WEAKSPOT_SHOW", function() S:Play("weak") end)
    F:RegisterCallback("WEAKSPOT_HIDE", function(hit) if hit then S:Play("crit") end end)
    F:RegisterCallback("BOSS_CAST_START", function() S:Play("cast") end)
    F:RegisterCallback("BOSS_CAST_END", function(interrupted) if interrupted then S:Play("interrupt") end end)

    F:RegisterCallback("ITEM_LOOTED", function(item)
        local r = item and item.rarity or 2
        if r >= 5 then S:Play("lootLeg")
        elseif r >= 4 then S:Play("lootEpic")
        else S:Play("loot") end
    end)
    F:RegisterCallback("UPGRADE_BOUGHT", function() S:Play("upgrade") end)
    F:RegisterCallback("BUILDING_BOUGHT", function() S:Play("building") end)
    F:RegisterCallback("TIER_REACHED", function() S:Play("tier") end)
    F:RegisterCallback("ACHIEVEMENT", function() S:Play("achieve") end)
    F:RegisterCallback("SPELL_CAST", function() S:Play("spell") end)
    F:RegisterCallback("ZONE_CHANGED", function() S:Play("zone") end)

    -- clic : pas de callback dédié dans Core, on se greffe après F:Click (sans le modifier).
    -- V4 : un clic refusé (plus de ressource) ne change pas db.clicks -> pas de son de clic.
    local lastClicks
    if type(F.Click) == "function" and hooksecurefunc then
        hooksecurefunc(F, "Click", function()
            local db = DB()
            local c = db and db.clicks
            if c == nil or c ~= lastClicks then S:Play("click") end
            lastClicks = c
        end)
    end
end
