-- Fly & Forge : commandes /ff et /flyforge.
local ADDON, ns = ...
local L = ns.L

local function Print(msg)
    if ns.F and ns.F.Print then ns.F:Print(msg)
    else DEFAULT_CHAT_FRAME:AddMessage("|cffffcc33Fly & Forge|r: " .. msg) end
end

local function Fmt(n)
    n = n or 0
    if ns.Econ and ns.Econ.Format then return ns.Econ.Format(n) end
    return tostring(math.floor(n))
end

local TEST_KINDS = { rare = "un rare apparaît (fenêtre ouverte, hors combat)", weak = "point faible sur le boss",
                     cast = "le boss incante", loot = "un objet tombe",
                     mythic = "une clé mythique de test est lancée", collection = "un élément de collection au hasard est débloqué",
                     boss = "combat de boss d'essai (points faibles)" }
local TEST_ALIAS = { mythique = "mythic", collection = "collection", collec = "collection" }   -- V5
local SKINS = { auto = "automatique (faction du personnage)", alliance = "Alliance", horde = "Horde", neutral = "neutre" }

local function OnOff(v) return v and L["|cff66ff66activé|r"] or L["|cffff6666désactivé|r"] end

local HELP = {
    { "",              "ouvre ou ferme la fenêtre" },
    { "help",          "cette aide" },
    { "tuto",          "revoit le tutoriel de la fenêtre" },
    { "stats",         "or gagné par source, boss tués, prestiges" },
    { "minimap",       "affiche ou cache le bouton de la minicarte" },
    { "combat",        "cache ou non la fenêtre en combat" },
    { "boss",          "défie le boss de la zone (après 100 mobs)" },
    { "autoboss",      "lance ou non le boss automatiquement au 100e mob" },
    { "mythique",      "lance la clé mythique (ou affiche la course en cours)" },
    { "abandon",       "abandonne la course mythique (clé -1)" },
    { "auto",          "active ou coupe l'achat automatique (relique Ouvriers infatigables)" },
    { "debug",         "état brut de la détection griffon / monture / file" },
    { "debug model",   "quel modèle 3D le boss courant a chargé (et comment)" },
    { "test rare/weak/cast/loot", "fait apparaître un rare, un point faible, une incantation ou un objet" },
    { "test mythique/collection", "lance une clé de test ou débloque un élément de collection" },
    { "test boss",     "lance un combat de boss d'essai (points faibles)" },
    { "titre",         "choisit le titre affiché" },
    { "log",           "journal de progression : état (log on/off, log clear confirm)" },
    { "mute",          "coupe ou remet tous les bruitages (aussi |cffffff00/ffmute|r)" },
    { "son",           "état des bruitages et aide détaillée" },
    { "son tout/important/off", "niveau des bruitages" },
    { "son canal sfx/master/ambience/dialog/music", "canal de lecture (volume : Système > Son)" },
    { "son clics/mobs/boss/rares/butin/progression/sorts", "active ou coupe une catégorie" },
    { "test son",      "fait écouter chaque bruitage, avec son nom" },
    { "skin auto/alliance/horde/neutral", "change l'habillage de la fenêtre" },
    { "taille 0.8 ... 1.2", "taille (échelle) de la fenêtre ; sans valeur : affiche la taille actuelle" },
    { "style wow/moderne", "style visuel de la fenêtre (appliqué après un /reload)" },
    { "lang auto/fr/en", "langue de l'addon (appliquée après un /reload)" },
    { "reset confirm", "efface toute la progression (réglages conservés)" },
}

local function ShowHelp()
    Print(L["commandes (|cffffff00/ff|r ou |cffffff00/flyforge|r) :"])
    for _, h in ipairs(HELP) do
        local cmd = h[1] == "" and "/ff" or ("/ff " .. h[1])
        DEFAULT_CHAT_FRAME:AddMessage(L["  |cffffff00%s|r : %s"]:format(cmd, L[h[2]]))
    end
end

local function ShowStats(db)
    local s = db.stats or {}
    Print(L["|cffffff00statistiques|r"])
    local po = L["%s po"]
    -- 3e champ : ligne en retrait (détail par source)
    local lines = {
        { L["Or disponible"],            po:format(Fmt(db.gold)) },
        { L["Or depuis le prestige"],    po:format(Fmt(db.totalGold)) },
        { L["Or total (depuis toujours)"], po:format(Fmt(db.lifetimeGold)) },
        { L["en griffon"],               po:format(Fmt(s.taxiGold)), true },
        { L["en monture"],               po:format(Fmt(s.mountGold)), true },
        { L["en file d'attente"],        po:format(Fmt(s.queueGold)), true },
        { L["hors-ligne"],               po:format(Fmt(s.offlineGold)), true },
        { L["sur les mobs"],             po:format(Fmt(s.mobGold)), true },
        { L["par les clics"],            L["%s po (%s clics)"]:format(Fmt(s.clickGold), Fmt(db.clicks)), true },
        { L["Boss tués (ce prestige)"],  Fmt(db.bossKills) },
        { L["Prestiges"],                L["%s (%s Éclats des Titans)"]:format(Fmt(db.prestiges), Fmt(db.shards)) },
    }
    for _, l in ipairs(lines) do
        DEFAULT_CHAT_FRAME:AddMessage(L["%s%s : |cffffffff%s|r"]:format(l[3] and "    " or "  ", l[1], l[2]))
    end
end

---------------------------------------------------------------------------
-- Bruitages (ns.Sound) : /ff mute, /ff son ..., /ffmute
---------------------------------------------------------------------------
local function VolumeHint(ch)
    DEFAULT_CHAT_FRAME:AddMessage(L["  Le volume se règle dans |cffffff00Système > Son|r, curseur « %s » (l'addon ne touche jamais au volume du jeu)."]:format(L[ch.label]))
end

local function MuteToggle()
    local S = ns.Sound
    if not (S and S.ToggleMute) then return Print(L["module de son indisponible."]) end
    local on = S:ToggleMute()
    if on then
        Print(L["bruitages |cff66ff66réactivés|r (canal « %s »)."]:format(L[S:ChannelInfo().label]))
    else
        Print(L["bruitages |cffff6666coupés|r. Retape |cffffff00/ff mute|r pour les remettre."])
    end
end

local function SoundHelp()
    local S = ns.Sound
    Print(S:Describe())
    local lines = {
        { "/ff mute  ou  /ffmute", "coupe ou remet tout" },
        { "/ff son tout | important | off", "niveau (Important : boss, rares, butin épique+, hauts faits, prestige, chrono)" },
        { "/ff son canal sfx | master | ambience | dialog | music", "canal de lecture" },
        { "/ff son clics | mobs | boss | rares | butin | progression | sorts", "active ou coupe une catégorie" },
        { "/ff test son", "écoute chaque bruitage" },
    }
    for _, l in ipairs(lines) do
        DEFAULT_CHAT_FRAME:AddMessage(L["  |cffffff00%s|r : %s"]:format(l[1], L[l[2]]))
    end
    VolumeHint(S:ChannelInfo())
end

local function SoundCommand(rest)
    local S = ns.Sound
    if not (S and S.Settings) then return Print(L["module de son indisponible."]) end
    local word, arg = rest:match("^(%S*)%s*(.-)$")
    if word == "" then return SoundHelp() end
    if word == "tout" or word == "important" or word == "off" then
        S:SetLevel(word)
        local label = word
        for _, v in ipairs(S.LEVELS or {}) do if v.id == word then label = v.label end end
        Print(L["niveau des bruitages : |cffffff00%s|r."]:format(L[label]))
    elseif word == "canal" or word == "channel" then
        local ch = S:SetChannel(arg)
        if not ch then return Print(L["usage : |cffffff00/ff son canal sfx/master/ambience/dialog/music|r"]) end
        Print(L["canal des bruitages : |cffffff00%s|r."]:format(L[ch.label]))
        VolumeHint(ch)
    else
        local cat = S:FindCat(word)
        if not cat then
            Print(L["option inconnue : %s"]:format(word))
            return SoundHelp()
        end
        Print(L["bruitages « %s » : %s."]:format(L[cat.label], OnOff(S:ToggleCat(cat.id))))
    end
end

---------------------------------------------------------------------------
-- V8 : langue de l'addon (/ff lang auto|fr|en, alias /ff langue). Appliquée après un /reload.
---------------------------------------------------------------------------
local LANG_ALIAS = { auto = "auto", fr = "fr", francais = "fr", ["français"] = "fr", en = "en", english = "en", anglais = "en" }   -- i18n: ignore (sous-commandes / noms de langue jamais traduits)
-- « Français » et « English » s'écrivent toujours dans leur propre langue
local LANG_NAME = { fr = "Français", en = "English" }   -- i18n: ignore (sous-commandes / noms de langue jamais traduits)

local function LangLabel(lang)
    if lang == "fr" or lang == "en" then return LANG_NAME[lang] end
    return L["auto (client : %s)"]:format(LANG_NAME[ns.ResolveLang("auto")])
end

local function LangCommand(rest)
    local F = ns.F
    local lang = LANG_ALIAS[rest]
    if rest == "" or not lang then
        if rest ~= "" then Print(L["langue inconnue : %s"]:format(rest)) end
        local cur = F.db.settings.lang or "auto"
        Print(L["langue : |cffffff00%s|r (affichée : %s). Choix : |cffffff00/ff lang auto|r, |cffffff00fr|r ou |cffffff00en|r."]:format(
            LangLabel(cur), LANG_NAME[ns.loadedLang or ns.lang] or "?"))
        return
    end
    local ok, resolved = F:SetLanguageSetting(lang)
    if not ok then return Print(L["langue inconnue : %s"]:format(rest)) end
    if resolved ~= (ns.loadedLang or ns.lang) then
        Print(L["langue : |cffffff00%s|r (après |cffffff00/reload|r). Tape |cffffff00/reload|r pour l'appliquer."]:format(LangLabel(lang)))
    else
        Print(L["langue : |cffffff00%s|r."]:format(LangLabel(lang)))
    end
end

SLASH_FLYANDFORGEMUTE1 = "/ffmute"
SlashCmdList.FLYANDFORGEMUTE = function()
    if not (ns.F and ns.F.db) then return Print(L["pas encore chargé, réessaie dans un instant."]) end
    MuteToggle()
end

SLASH_FLYANDFORGE1 = "/ff"
SLASH_FLYANDFORGE2 = "/flyforge"
SlashCmdList.FLYANDFORGE = function(msg)
    local cmd, rest = (msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    rest = (rest or ""):lower()

    if cmd == "help" or cmd == "aide" or cmd == "?" then
        return ShowHelp()
    elseif cmd == "debug" and (rest == "model" or rest == "modele" or rest == "modèle") then   -- i18n: ignore (sous-commandes / noms de langue jamais traduits)
        -- V7 : diagnostic du modèle 3D du boss courant (fonction de l'UI, si présente)
        if ns.UI and ns.UI.DebugModel then return ns.UI:DebugModel() end
        return Print(L["diagnostic du modèle indisponible (UI sans DebugModel)."])
    elseif cmd == "debug" then
        if ns.Bonus and ns.Bonus.Debug then return ns.Bonus:Debug() end
        return Print(L["module de bonus indisponible."])
    end

    local db = ns.F and ns.F.db
    if not db then return Print(L["pas encore chargé, réessaie dans un instant."]) end
    local s = db.settings

    if cmd == "" then
        if ns.UI and ns.UI.Toggle then ns.UI:Toggle() else Print(L["fenêtre indisponible."]) end
    elseif cmd == "tuto" or cmd == "tutoriel" or cmd == "tutorial" then
        if ns.Tutorial then ns.Tutorial:Replay() end
    elseif cmd == "stats" then
        ShowStats(db)
    elseif cmd == "minimap" then
        s.minimap = not s.minimap
        if ns.Minimap and ns.Minimap.Update then ns.Minimap:Update() end
        Print(L["bouton de la minicarte %s."]:format(OnOff(s.minimap)))
    elseif cmd == "combat" then
        s.hideInCombat = not s.hideInCombat
        Print(L["masquer la fenêtre en combat : %s."]:format(OnOff(s.hideInCombat)))
    elseif cmd == "boss" then
        if not ns.F.ChallengeBoss then return Print(L["défi indisponible."]) end
        if ns.F:ChallengeBoss() then
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            local secs = (e and e.bossEnds) and math.floor(e.bossEnds - GetTime() + 0.5) or 30
            Print(L["le combat commence : %d secondes pour le vaincre !"]:format(secs))
        else
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            if e and e.kind == "boss" then
                Print(L["tu combats déjà le boss."])
            elseif e and e.zoneSize then
                Print(L["pas encore : %d/%d mobs tués dans cette zone."]:format(e.mobKills or 0, e.zoneSize))
            else
                Print(L["impossible de défier le boss pour l'instant."])
            end
        end
    elseif cmd == "autoboss" then
        s.autoBoss = (s.autoBoss == false)        -- nil (défaut) compte comme activé
        Print((s.autoBoss and L["boss automatique au 100e mob : %s."]
            or L["boss automatique au 100e mob : %s. Tape |cffffff00/ff boss|r pour le défier."]):format(OnOff(s.autoBoss)))
    elseif cmd == "mute" then
        MuteToggle()
    elseif cmd == "son" or cmd == "sound" then
        SoundCommand(rest)
    elseif cmd == "test" and (rest == "son" or rest == "sound") then
        if ns.Sound and ns.Sound.Test then ns.Sound:Test() else Print(L["module de son indisponible."]) end
    elseif cmd == "mythique" or cmd == "mythic" or cmd == "mm" then
        local m = ns.F.GetMythic and ns.F:GetMythic()
        if not m then return Print(L["donjons mythiques indisponibles."]) end
        if m.active then
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            local r = e and e.mythic
            if r then
                local dname = type(r.dungeon) == "table" and r.dungeon.name or tostring(r.dungeon or "?")
                local left = math.max(0, (r.ends or 0) - GetTime())
                return Print(L["course en cours : %s +%d, %d/%d mobs, %d:%02d restant. |cffffff00/ff abandon|r pour abandonner."]:format(
                    dname, r.key or m.key or 0, r.mobsDone or 0, r.mobsTotal or 0, math.floor(left / 60), math.floor(left % 60)))
            end
            return Print(L["course mythique en cours."])
        end
        if not m.unlocked then
            local z = ns.Data and ns.Data.MYTHIC and ns.Data.MYTHIC.unlockZone or 20
            return Print(L["donjons mythiques verrouillés : atteins la zone %d."]:format(z))
        end
        local ok, why = false, nil
        if ns.F.StartMythic then ok, why = ns.F:StartMythic() end
        if ok then Print(L["clé mythique +%d lancée !"]:format(m.key or 2))
        elseif why then Print(L["impossible de lancer la clé : %s"]:format(why))
        else Print(L["impossible de lancer la clé."]) end
    elseif cmd == "abandon" then
        -- V6.1 : un combat de boss d'essai s'arrête aussi avec /ff abandon (fonction du moteur, si présente)
        if ns.F.AbandonTrialBoss then
            local ok = ns.F:AbandonTrialBoss()
            if ok then return Print(L["combat de boss d'essai arrêté."]) end
        end
        local m = ns.F.GetMythic and ns.F:GetMythic()
        if not (m and m.active) then return Print(L["aucune course mythique ni combat d'essai en cours."]) end
        local before = m.key or 0
        local test = m.run and m.run.test
        if ns.F.AbandonMythic then ns.F:AbandonMythic() end
        local after = (ns.F:GetMythic() or {}).key or before
        if test then
            Print(L["course d'essai abandonnée : la clé reste à +%d."]:format(after))
        elseif after < before then
            Print(L["course abandonnée : clé +%d -> +%d."]:format(before, after))
        else
            Print(L["course abandonnée : la clé reste à +%d (minimum)."]:format(after))
        end
    elseif cmd == "log" or cmd == "journal" then
        local T = ns.Telemetry
        if not T then return Print(L["journal de progression indisponible."]) end
        if rest == "on" or rest == "off" then
            T:SetEnabled(rest == "on")
            return Print(L["journal de progression : %s."]:format(OnOff(rest == "on")))
        elseif rest == "clear confirm" then
            T:Clear()
            return Print(L["journal de progression vidé."])
        elseif rest == "clear" then
            return Print(L["|cffff6666attention|r : %d entrées seront effacées. Tape |cffffff00/ff log clear confirm|r pour confirmer."]:format(T:Count()))
        end
        local first = FlyAndForgeLog and FlyAndForgeLog.entries and FlyAndForgeLog.entries[1]
        local since = (first and first.t and date) and date(L["%d/%m/%Y %H:%M"], first.t) or "-"
        Print(L["journal de progression : %s, %d entrées (max 6000), depuis le %s."]:format(OnOff(T:IsEnabled()), T:Count(), since))
        Print(L["analyse hors du jeu : |cffffff00python tools/analyze_log.py|r (après une déconnexion ou un /reload). |cffffff00/ff log on|r, |cffffff00/ff log off|r, |cffffff00/ff log clear|r."])
    elseif cmd == "titre" or cmd == "title" or cmd == "titres" then
        if ns.UI and ns.UI.OpenTitlePicker then
            ns.UI:OpenTitlePicker()
        else
            -- repli : liste des titres possédés dans le chat
            local owned = db.collection and db.collection.titles or {}
            local names = {}
            for _, def in ipairs((ns.Data and ns.Data.COLLECTIONS and ns.Data.COLLECTIONS.titles) or {}) do
                if owned[def.id] then names[#names + 1] = def.id end
            end
            Print(#names > 0 and L["titres possédés : %s (onglet Collection pour en choisir un)."]:format(table.concat(names, ", "))
                or L["aucun titre pour l'instant."])
        end
    elseif cmd == "auto" then
        s.autoBuy = (s.autoBuy == false)          -- nil (défaut) compte comme activé
        local has = db.relicTree and (db.relicTree.rel_auto or 0) > 0
        Print((has and L["achat automatique : %s."]
            or L["achat automatique : %s (il faut d'abord la relique |cffffff00Ouvriers infatigables|r, onglet Ascension)."]):format(OnOff(s.autoBuy)))
    elseif cmd == "test" then
        rest = TEST_ALIAS[rest] or rest
        if not TEST_KINDS[rest] then
            return Print(L["usage : |cffffff00/ff test rare/weak/cast/loot/boss/mythique/collection/son|r"])
        end
        if not (ns.F.DebugSpawn) then return Print(L["test indisponible."]) end
        -- 2e argument « test » : course de test sans effet sur la clé ni récompense, si le moteur le gère
        ns.F:DebugSpawn(rest, rest == "mythic" and "test" or nil)
        Print(L["test : %s."]:format(L[TEST_KINDS[rest]]))
    elseif cmd == "taille" or cmd == "scale" or cmd == "size" then
        local lo, hi = (ns.UI and ns.UI.SCALE_MIN) or 0.8, (ns.UI and ns.UI.SCALE_MAX) or 1.2
        local v = tonumber((rest:gsub(",", ".")))           -- accepte 0,9 comme 0.9 ; 90 = 90 %
        if v and v > 5 then v = v / 100 end
        if not v then
            return Print(L["taille de la fenêtre : |cffffff00%d %%|r. Usage : |cffffff00/ff taille %s ... %s|r (ou le panneau clic droit sur le haut-parleur)."]:format(
                math.floor((s.scale or 1) * 100 + 0.5), tostring(lo), tostring(hi)))
        end
        local applied
        if ns.UI and ns.UI.SetScale then
            applied = ns.UI:SetScale(v)
        else
            applied = math.max(lo, math.min(hi, v))
            s.scale = applied
        end
        Print(L["taille de la fenêtre : |cffffff00%d %%|r%s."]:format(math.floor((applied or 1) * 100 + 0.5),
            (v < lo or v > hi) and L[" (bornée entre %s et %s)"]:format(tostring(lo), tostring(hi)) or ""))
    elseif cmd == "style" then
        local names = { wow = "WoW", moderne = "Moderne" }
        if rest == "modern" then rest = "moderne" end
        if not names[rest] then
            local active = ns.UI and ns.UI.ActiveStyle and ns.UI:ActiveStyle()
            return Print(L["style : |cffffff00%s|r%s. Usage : |cffffff00/ff style wow|r ou |cffffff00/ff style moderne|r."]:format(
                L[names[s.style or "moderne"] or "WoW"],
                (active and active ~= (s.style or "moderne")) and L[" (actif : %s, /reload pour appliquer)"]:format(L[names[active] or active]) or ""))
        end
        if ns.UI and ns.UI.SetStylePref then
            if not ns.UI:SetStylePref(rest) then
                Print(L["style |cffffff00%s|r : déjà actif."]:format(L[names[rest]]))
            end
        else
            s.style = rest
            Print(L["style |cffffff00%s|r enregistré : tape |cffffff00/reload|r pour l'appliquer."]:format(L[names[rest]]))
        end
    elseif cmd == "lang" or cmd == "langue" or cmd == "language" then
        LangCommand(rest)
    elseif cmd == "skin" then
        if rest == "" then
            local cur = ns.F.GetSkin and ns.F:GetSkin()
            return Print(L["habillage : |cffffff00%s|r%s. Choix : auto, alliance, horde, neutral."]:format(
                s.skin or "auto", cur and cur.faction and (" (" .. cur.faction .. ")") or ""))
        end
        if not SKINS[rest] then
            return Print(L["usage : |cffffff00/ff skin auto/alliance/horde/neutral|r"])
        end
        s.skin = rest
        if ns.F.GetSkin then ns.F:Fire("SKIN_CHANGED", ns.F:GetSkin()) end
        Print(L["habillage : |cffffff00%s|r."]:format(L[SKINS[rest]]))
    elseif cmd == "reset" then
        if rest == "confirm" then
            if ns.F.HardReset then ns.F:HardReset() end
            Print(L["progression remise à zéro."])
        else
            Print(L["|cffff6666attention|r : tout sera effacé (or, bâtiments, boss, éclats). Tape |cffffff00/ff reset confirm|r pour confirmer."])
        end
    else
        Print(L["commande inconnue : %s"]:format(cmd))
        ShowHelp()
    end
end
