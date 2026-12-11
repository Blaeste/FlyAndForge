-- Fly & Forge : langues. Chargé en premier (voir SPEC_V8.md).
-- Les clés sont le texte FRANÇAIS ; les traductions anglaises sont dans Locales\enUS_*.lua.
-- Une clé sans traduction s'affiche telle quelle (en français) : jamais d'erreur ni de texte vide.
local ADDON, ns = ...

local EN = {}
ns.L_EN = EN
ns.LANGS = { "auto", "fr", "en" }

-- "auto" = langue du client (frFR -> français, tout le reste -> anglais)
function ns.ResolveLang(lang)
    if lang == "fr" or lang == "en" then return lang end
    return GetLocale() == "frFR" and "fr" or "en"
end

ns.lang = ns.ResolveLang("auto")

-- Appelé une seule fois par Core à ADDON_LOADED. Un changement ensuite (/ff lang, réglages)
-- est seulement enregistré dans db.settings.lang et s'applique après /reload.
-- ns.loadedLang = langue réellement affichée pendant cette session.
function ns.SetLanguage(lang)
    if ns.loadedLang then return end
    ns.lang = ns.ResolveLang(lang)
    ns.loadedLang = ns.lang
end

ns.L = setmetatable({}, {
    __index = function(_, k)
        if ns.lang == "en" and k ~= nil then return EN[k] or k end
        return k
    end,
    __newindex = function() error(ADDON .. ": ns.L est en lecture seule, écris dans ns.L_EN", 2) end,
})
