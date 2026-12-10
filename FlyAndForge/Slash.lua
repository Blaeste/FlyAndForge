-- Fly & Forge : commandes /ff et /flyforge.
local ADDON, ns = ...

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

local function OnOff(v) return v and "|cff66ff66activé|r" or "|cffff6666désactivé|r" end

local HELP = {
    { "",              "ouvre ou ferme la fenêtre" },
    { "help",          "cette aide" },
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
    { "reset confirm", "efface toute la progression (réglages conservés)" },
}

local function ShowHelp()
    Print("commandes (|cffffff00/ff|r ou |cffffff00/flyforge|r) :")
    for _, h in ipairs(HELP) do
        local cmd = h[1] == "" and "/ff" or ("/ff " .. h[1])
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffff00" .. cmd .. "|r : " .. h[2])
    end
end

local function ShowStats(db)
    local s = db.stats or {}
    Print("|cffffff00statistiques|r")
    local lines = {
        { "Or disponible",            Fmt(db.gold) .. " po" },
        { "Or depuis le prestige",    Fmt(db.totalGold) .. " po" },
        { "Or total (depuis toujours)", Fmt(db.lifetimeGold) .. " po" },
        { "  en griffon",             Fmt(s.taxiGold) .. " po" },
        { "  en monture",             Fmt(s.mountGold) .. " po" },
        { "  en file d'attente",      Fmt(s.queueGold) .. " po" },
        { "  hors-ligne",             Fmt(s.offlineGold) .. " po" },
        { "  sur les mobs",           Fmt(s.mobGold) .. " po" },
        { "  par les clics",          Fmt(s.clickGold) .. " po (" .. Fmt(db.clicks) .. " clics)" },
        { "Boss tués (ce prestige)",  Fmt(db.bossKills) },
        { "Prestiges",                Fmt(db.prestiges) .. " (" .. Fmt(db.shards) .. " Éclats des Titans)" },
    }
    for _, l in ipairs(lines) do
        DEFAULT_CHAT_FRAME:AddMessage("  " .. l[1] .. " : |cffffffff" .. l[2] .. "|r")
    end
end

---------------------------------------------------------------------------
-- Bruitages (ns.Sound) : /ff mute, /ff son ..., /ffmute
---------------------------------------------------------------------------
local function VolumeHint(ch)
    DEFAULT_CHAT_FRAME:AddMessage("  Le volume se règle dans |cffffff00Système > Son|r, curseur « " .. ch.label ..
        " » (l'addon ne touche jamais au volume du jeu).")
end

local function MuteToggle()
    local S = ns.Sound
    if not (S and S.ToggleMute) then return Print("module de son indisponible.") end
    local on = S:ToggleMute()
    if on then
        Print("bruitages |cff66ff66réactivés|r (canal « " .. S:ChannelInfo().label .. " »).")
    else
        Print("bruitages |cffff6666coupés|r. Retape |cffffff00/ff mute|r pour les remettre.")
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
        DEFAULT_CHAT_FRAME:AddMessage("  |cffffff00" .. l[1] .. "|r : " .. l[2])
    end
    VolumeHint(S:ChannelInfo())
end

local function SoundCommand(rest)
    local S = ns.Sound
    if not (S and S.Settings) then return Print("module de son indisponible.") end
    local word, arg = rest:match("^(%S*)%s*(.-)$")
    if word == "" then return SoundHelp() end
    if word == "tout" or word == "important" or word == "off" then
        S:SetLevel(word)
        Print("niveau des bruitages : |cffffff00" .. word .. "|r.")
    elseif word == "canal" or word == "channel" then
        local ch = S:SetChannel(arg)
        if not ch then return Print("usage : |cffffff00/ff son canal sfx/master/ambience/dialog/music|r") end
        Print("canal des bruitages : |cffffff00" .. ch.label .. "|r.")
        VolumeHint(ch)
    else
        local cat = S:FindCat(word)
        if not cat then
            Print("option inconnue : " .. word)
            return SoundHelp()
        end
        Print("bruitages « " .. cat.label .. " » : " .. OnOff(S:ToggleCat(cat.id)) .. ".")
    end
end

SLASH_FLYANDFORGEMUTE1 = "/ffmute"
SlashCmdList.FLYANDFORGEMUTE = function()
    if not (ns.F and ns.F.db) then return Print("pas encore chargé, réessaie dans un instant.") end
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
    elseif cmd == "debug" and (rest == "model" or rest == "modele" or rest == "modèle") then
        -- V7 : diagnostic du modèle 3D du boss courant (fonction de l'UI, si présente)
        if ns.UI and ns.UI.DebugModel then return ns.UI:DebugModel() end
        return Print("diagnostic du modèle indisponible (UI sans DebugModel).")
    elseif cmd == "debug" then
        if ns.Bonus and ns.Bonus.Debug then return ns.Bonus:Debug() end
        return Print("module de bonus indisponible.")
    end

    local db = ns.F and ns.F.db
    if not db then return Print("pas encore chargé, réessaie dans un instant.") end
    local s = db.settings

    if cmd == "" then
        if ns.UI and ns.UI.Toggle then ns.UI:Toggle() else Print("fenêtre indisponible.") end
    elseif cmd == "stats" then
        ShowStats(db)
    elseif cmd == "minimap" then
        s.minimap = not s.minimap
        if ns.Minimap and ns.Minimap.Update then ns.Minimap:Update() end
        Print("bouton de la minicarte " .. OnOff(s.minimap) .. ".")
    elseif cmd == "combat" then
        s.hideInCombat = not s.hideInCombat
        Print("masquer la fenêtre en combat : " .. OnOff(s.hideInCombat) .. ".")
    elseif cmd == "boss" then
        if not ns.F.ChallengeBoss then return Print("défi indisponible.") end
        if ns.F:ChallengeBoss() then
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            local secs = (e and e.bossEnds) and math.floor(e.bossEnds - GetTime() + 0.5) or 30
            Print("le combat commence : " .. secs .. " secondes pour le vaincre !")
        else
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            if e and e.kind == "boss" then
                Print("tu combats déjà le boss.")
            elseif e and e.zoneSize then
                Print(string.format("pas encore : %d/%d mobs tués dans cette zone.", e.mobKills or 0, e.zoneSize))
            else
                Print("impossible de défier le boss pour l'instant.")
            end
        end
    elseif cmd == "autoboss" then
        s.autoBoss = (s.autoBoss == false)        -- nil (défaut) compte comme activé
        Print("boss automatique au 100e mob : " .. OnOff(s.autoBoss) ..
            (s.autoBoss and "." or ". Tape |cffffff00/ff boss|r pour le défier."))
    elseif cmd == "mute" then
        MuteToggle()
    elseif cmd == "son" or cmd == "sound" then
        SoundCommand(rest)
    elseif cmd == "test" and (rest == "son" or rest == "sound") then
        if ns.Sound and ns.Sound.Test then ns.Sound:Test() else Print("module de son indisponible.") end
    elseif cmd == "mythique" or cmd == "mythic" or cmd == "mm" then
        local m = ns.F.GetMythic and ns.F:GetMythic()
        if not m then return Print("donjons mythiques indisponibles.") end
        if m.active then
            local e = ns.F.GetEnemy and ns.F:GetEnemy()
            local r = e and e.mythic
            if r then
                local dname = type(r.dungeon) == "table" and r.dungeon.name or tostring(r.dungeon or "?")
                local left = math.max(0, (r.ends or 0) - GetTime())
                return Print(string.format("course en cours : %s +%d, %d/%d mobs, %d:%02d restant. |cffffff00/ff abandon|r pour abandonner.",
                    dname, r.key or m.key or 0, r.mobsDone or 0, r.mobsTotal or 0, math.floor(left / 60), math.floor(left % 60)))
            end
            return Print("course mythique en cours.")
        end
        if not m.unlocked then
            local z = ns.Data and ns.Data.MYTHIC and ns.Data.MYTHIC.unlockZone or 20
            return Print(string.format("donjons mythiques verrouillés : atteins la zone %d.", z))
        end
        local ok, why = false, nil
        if ns.F.StartMythic then ok, why = ns.F:StartMythic() end
        if ok then Print(string.format("clé mythique +%d lancée !", m.key or 2))
        else Print("impossible de lancer la clé" .. (why and (" : " .. why) or ".")) end
    elseif cmd == "abandon" then
        -- V6.1 : un combat de boss d'essai s'arrête aussi avec /ff abandon (fonction du moteur, si présente)
        if ns.F.AbandonTrialBoss then
            local ok = ns.F:AbandonTrialBoss()
            if ok then return Print("combat de boss d'essai arrêté.") end
        end
        local m = ns.F.GetMythic and ns.F:GetMythic()
        if not (m and m.active) then return Print("aucune course mythique ni combat d'essai en cours.") end
        local before = m.key or 0
        local test = m.run and m.run.test
        if ns.F.AbandonMythic then ns.F:AbandonMythic() end
        local after = (ns.F:GetMythic() or {}).key or before
        if test then
            Print(string.format("course d'essai abandonnée : la clé reste à +%d.", after))
        elseif after < before then
            Print(string.format("course abandonnée : clé +%d -> +%d.", before, after))
        else
            Print(string.format("course abandonnée : la clé reste à +%d (minimum).", after))
        end
    elseif cmd == "log" or cmd == "journal" then
        local T = ns.Telemetry
        if not T then return Print("journal de progression indisponible.") end
        if rest == "on" or rest == "off" then
            T:SetEnabled(rest == "on")
            return Print("journal de progression : " .. OnOff(rest == "on") .. ".")
        elseif rest == "clear confirm" then
            T:Clear()
            return Print("journal de progression vidé.")
        elseif rest == "clear" then
            return Print(string.format("|cffff6666attention|r : %d entrées seront effacées. Tape |cffffff00/ff log clear confirm|r pour confirmer.", T:Count()))
        end
        local first = FlyAndForgeLog and FlyAndForgeLog.entries and FlyAndForgeLog.entries[1]
        local since = (first and first.t and date) and date("%d/%m/%Y %H:%M", first.t) or "-"
        Print(string.format("journal de progression : %s, %d entrées (max 6000), depuis le %s.", OnOff(T:IsEnabled()), T:Count(), since))
        Print("analyse hors du jeu : |cffffff00python tools/analyze_log.py|r (après une déconnexion ou un /reload). "
            .. "|cffffff00/ff log on|r, |cffffff00/ff log off|r, |cffffff00/ff log clear|r.")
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
            Print(#names > 0 and ("titres possédés : " .. table.concat(names, ", ") .. " (onglet Collection pour en choisir un).")
                or "aucun titre pour l'instant.")
        end
    elseif cmd == "auto" then
        s.autoBuy = (s.autoBuy == false)          -- nil (défaut) compte comme activé
        local has = db.relicTree and (db.relicTree.rel_auto or 0) > 0
        Print("achat automatique : " .. OnOff(s.autoBuy) ..
            (has and "." or " (il faut d'abord la relique |cffffff00Ouvriers infatigables|r, onglet Ascension)."))
    elseif cmd == "test" then
        rest = TEST_ALIAS[rest] or rest
        if not TEST_KINDS[rest] then
            return Print("usage : |cffffff00/ff test rare/weak/cast/loot/boss/mythique/collection/son|r")
        end
        if not (ns.F.DebugSpawn) then return Print("test indisponible.") end
        -- 2e argument « test » : course de test sans effet sur la clé ni récompense, si le moteur le gère
        ns.F:DebugSpawn(rest, rest == "mythic" and "test" or nil)
        Print("test : " .. TEST_KINDS[rest] .. ".")
    elseif cmd == "taille" or cmd == "scale" or cmd == "size" then
        local lo, hi = (ns.UI and ns.UI.SCALE_MIN) or 0.8, (ns.UI and ns.UI.SCALE_MAX) or 1.2
        local v = tonumber((rest:gsub(",", ".")))           -- accepte 0,9 comme 0.9 ; 90 = 90 %
        if v and v > 5 then v = v / 100 end
        if not v then
            return Print(string.format("taille de la fenêtre : |cffffff00%d %%|r. Usage : |cffffff00/ff taille %s ... %s|r (ou le panneau clic droit sur le haut-parleur).",
                math.floor((s.scale or 1) * 100 + 0.5), tostring(lo), tostring(hi)))
        end
        local applied
        if ns.UI and ns.UI.SetScale then
            applied = ns.UI:SetScale(v)
        else
            applied = math.max(lo, math.min(hi, v))
            s.scale = applied
        end
        Print(string.format("taille de la fenêtre : |cffffff00%d %%|r%s.", math.floor((applied or 1) * 100 + 0.5),
            (v < lo or v > hi) and string.format(" (bornée entre %s et %s)", tostring(lo), tostring(hi)) or ""))
    elseif cmd == "style" then
        local names = { wow = "WoW", moderne = "Moderne" }
        if rest == "modern" then rest = "moderne" end
        if not names[rest] then
            local active = ns.UI and ns.UI.ActiveStyle and ns.UI:ActiveStyle()
            return Print(string.format("style : |cffffff00%s|r%s. Usage : |cffffff00/ff style wow|r ou |cffffff00/ff style moderne|r.",
                names[s.style or "moderne"] or "WoW",
                (active and active ~= (s.style or "moderne")) and (" (actif : " .. (names[active] or active) .. ", /reload pour appliquer)") or ""))
        end
        if ns.UI and ns.UI.SetStylePref then
            if not ns.UI:SetStylePref(rest) then
                Print("style |cffffff00" .. names[rest] .. "|r : déjà actif.")
            end
        else
            s.style = rest
            Print("style |cffffff00" .. names[rest] .. "|r enregistré : tape |cffffff00/reload|r pour l'appliquer.")
        end
    elseif cmd == "skin" then
        if rest == "" then
            local cur = ns.F.GetSkin and ns.F:GetSkin()
            return Print(string.format("habillage : |cffffff00%s|r%s. Choix : auto, alliance, horde, neutral.",
                s.skin or "auto", cur and cur.faction and (" (" .. cur.faction .. ")") or ""))
        end
        if not SKINS[rest] then
            return Print("usage : |cffffff00/ff skin auto/alliance/horde/neutral|r")
        end
        s.skin = rest
        if ns.F.GetSkin then ns.F:Fire("SKIN_CHANGED", ns.F:GetSkin()) end
        Print("habillage : |cffffff00" .. SKINS[rest] .. "|r.")
    elseif cmd == "reset" then
        if rest == "confirm" then
            if ns.F.HardReset then ns.F:HardReset() end
            Print("progression remise à zéro.")
        else
            Print("|cffff6666attention|r : tout sera effacé (or, bâtiments, boss, éclats). Tape |cffffff00/ff reset confirm|r pour confirmer.")
        end
    else
        Print("commande inconnue : " .. cmd)
        ShowHelp()
    end
end
