-- ChillQuest : confort pour quêter tranquillement sur WoW Forever, en français et en anglais.
--
-- Ce fichier est le cœur de l'addon : langue, réglages, messages, outils communs, événements,
-- connexion. Les autres fichiers, chargés dans l'ordre de ChillQuest.toc :
--   Errors.lua       attrape-erreurs : erreurs Lua de tous les addons, fenêtre /chill erreurs
--   Quests.lua       rappel des quêtes à rendre, chaînes, bouton « prochaine quête », parcours TomTom,
--                    mode lecture, copie d'une quête pour le programme ChillQuest Claude
--   QuestMobs.lua    mobs de quête en évidence (plaque de nom, infobulle)
--   Session.lua      bilan de session, horloge et temps de jeu, idées, boutons sous l'horloge
--   Corpse.lua       mort : flèche TomTom vers le corps et distance
--   GroundArrow.lua  flèche TomTom au sol, ou boussole fixe
--   Range.lua        cadre de portée de l'ennemi ciblé
--   Trainer.lua      sorts du maître de classe (boutons livre, sablier, barres)
--   Recipes.lua      origine des composants (fenêtre des métiers)
--   Builds.lua       les builds de talents (données, rangées par classe)
--   Talents.lua      guide de talents : prochain point à placer, cadre dans la fenêtre des talents
--   Route.lua        feuille de route : rappels et zones pour ton niveau, build conseillé, macros
--   Marks.lua        barre des marques de cible (tête de mort, lune...), sur la cible ou au sol
--   Pings.lua        pings à la souris (Alt + clic) : monde, barres d'action, cadres d'unité
--   Merchant.lua     chez le marchand : réparation automatique, vente des objets gris
--   Bags.lua         tous les sacs dans une seule fenêtre (recherche, tri, places libres, argent)
--   Mailbox.lua      boîte aux lettres : bouton « Tout prendre »
--   Rares.lua        alerte quand un monstre rare apparaît près de toi
--   Buffs.lua        rappel des buffs de ta classe (et de l'arme), à cliquer pour les lancer
--   Bars.lua         barres d'action : sorts d'un rang trop bas, nouveaux sorts absents des barres
--   Abandon.lua      abandonner d'un coup les quêtes grises (avec confirmation)
--   Thanks.lua       remercier (/merci) le joueur qui te donne un buff
--   Fishing.lua      pêche au double-clic droit, son du bouchon renforcé
--   Options.lua      fenêtre d'options, aide, commandes /chill
-- Le jeu donne la même table à tous les fichiers de l'addon (CQ) : chacun y range ce dont les
-- autres ont besoin. Rien n'est global, sauf les noms des cadres et la sauvegarde ChillQuestDB.

local ADDON, CQ = ...
CQ.ADDON = ADDON

------------------------------------------------------------------ langue
-- Chaque texte affiché est écrit en français et en anglais dans le code : T("texte français", "English text").
-- Les autres langues (1.4.0) sont des tables { [texte anglais] = traduction } dans les fichiers Locale_xx.lua
-- (CQ.L.de, CQ.L.es...) ; un texte pas encore traduit s'affiche en anglais. Liste des textes à traduire :
-- outils\textes.py. La langue est celle choisie avec /chill langue (gardée dans la sauvegarde), sinon
-- celle du jeu (client allemand -> allemand ; langue sans traduction -> anglais).
-- (le russe a été retiré le 22/12 à la demande de l'auteur : un jeu russe s'affiche en anglais)
local LANGS = { "fr", "en", "de", "es", "it", "pt" }
local LANG_NAMES = { fr = "Français", en = "English", de = "Deutsch", es = "Español", it = "Italiano",
                     pt = "Português" }
local LOCALES = { frFR = "fr", deDE = "de", esES = "es", esMX = "es", itIT = "it", ptBR = "pt", ptPT = "pt" }
CQ.L = CQ.L or {}

local function ClientLang()
    return (GetLocale and LOCALES[GetLocale()]) or "en"
end

local LANG = ClientLang()

local function T(fr, en)
    if LANG == "fr" then return fr end
    if LANG == "en" then return en end
    local t = CQ.L[LANG]
    return (t and t[en]) or en
end

-- textes fixes (titres, libellés de boutons...) : posés tout de suite, et réécrits si la langue change
local labels = {}
local function SetL(obj, fr, en)
    labels[#labels + 1] = { obj, fr, en }
    obj:SetText(T(fr, en))
end

-- textes calculés (bouton de quête, sablier, panneaux...) : chaque module donne la fonction qui les refait
local langRefresh = {}
local function OnLanguage(fn) langRefresh[#langRefresh + 1] = fn end

------------------------------------------------------------------ réglages
local DATA_VERSION = 2      -- version des données de la sauvegarde (2 : version bilingue, 1.1.0)

local defaults = {
    clock  = { shown = true, locked = false, h24 = true, scale = 1, point = "TOP", x = 0, y = -24, rested = true,
               xph = true, hearth = true, gph = true, btnReload = true, btnCopy = true, btnIdea = true, btnChat = false },                 -- xph : XP par heure et temps avant le niveau ; hearth : pierre de foyer
    nextq  = { shown = true, point = "TOP", x = 0, y = -110 },
    read   = { enabled = true, scale = 1.25, dim = 0.55 },
    range  = { shown = true, point = "CENTER", x = 0, y = -150 },
    recipes = { shown = true, size = 12, alpha = 0.8 },
    shop = {},
    coinIcons = true,   -- argent avec les pièces dessinées (false = « 12 po 3 pa 4 pc »)
    nextLine = true,    -- bouton sablier avec niveau + prix du prochain lot (clic droit : version courte)
    corpse = true,      -- mort : la flèche TomTom guide vers le corps (false = désactivé)
    corpseUi = { point = "CENTER", x = 0, y = 120 },
    -- flèche au sol sous le personnage (/chill fleche) : hauteur et taille au zoom de référence ;
    -- mode "fixe" = boussole en bas de l'écran, au-dessus des barres d'action (fx/fy : depuis le bas, au milieu)
    arrowFeet = { on = false, y = -62, size = 46, v = 2, mode = "sol", fx = 0, fy = 190, fsize = 34 },
    trainerUi = { on = true },   -- livre et montre sous l'horloge (Trainer.lua)
    nextLevels = 3,     -- infobulle du sablier : 1 = prochain niveau seulement, 3 = trois prochains (Maj + clic)
    remind = true,
    chains = true,
    sound  = true,
    auto   = false,     -- parcours TomTom automatique dès qu'une quête est suivie (n'importe où)
    mobs   = { on = true, tip = true, hint = true },  -- mobs de quête : cadre sur la plaque de nom, ligne dans
                                                      -- l'infobulle, rappel à la connexion si les plaques sont réduites
    -- guide de talents ; choice["Nom-Royaume"] = clé du build choisi ; custom[classe] = builds du joueur
    -- (importés d'un lien Icy Veins, ou arbre enregistré : from = "Nom-Royaume"), { {key, name, steps, ...}, ... } ;
    -- nextId : numéro de la prochaine clé ; log["Nom-Royaume"] = { sort, ... } : ordre des points placés
    talents = { on = true, choice = {}, custom = {}, nextId = 1, log = {} },
    minimap = { shown = true, angle = 200 },     -- bouton de la minicarte (angle en degrés autour d'elle)
    route = { remind = true },  -- feuille de route : rappels et zones dans le tchat au passage de niveau
    -- barre des marques de cible (Marks.lua) ; imported : réglages de QuickMark Forever déjà repris
    marks = { shown = true, horizontal = false, inverted = false, scale = 1, alpha = 0.3,
              point = "BOTTOM", x = -600, y = 85 },
    -- pings à la souris (Pings.lua) : modificateur ALT / CTRL / SHIFT / ALT-CTRL... / NONE, bouton de souris
    ping = { on = true, modifier = "ALT", button = "LeftButton", actionBars = true },
    -- chez le marchand (Merchant.lua) : réparer avec son argent, vendre les objets gris
    merchant = { repair = true, sellJunk = true, sellGear = true, keep = {} },
    -- tchat de WoW caché (bouton Tchat, /tc) ; saved = fenêtres et onglets affichés avant de cacher
    -- confort du tchat (Chat.lua) : bouton copier, liens web, couleurs de classe, canaux courts, heure,
    -- flèches sans Alt, Maj + molette, 1000 lignes gardées ; fontSize 0 = taille réglée dans le jeu
    chat = { hidden = false, saved = {}, copy = true, urls = true, classColors = true, short = true, time = true,
             arrows = true, scroll = true, lines = true, fontSize = 0, levels = true, mention = true, whisperSound = false,
             font = "game", shadow = true, spacing = 0, noFade = false, hideButtons = false,
             spam = true, repeats = true, tab = true,
             replyInfo = true, chanTab = true, bigInput = true, history = true, fix = true, quick = true,
             -- mieux qu'au micro (ChatTalk.lua) : conversations, messages manqués, bulle de réponse, lecture à voix
             -- haute, « je suis ici », infos sur un nom ; keywordList = mots qui préviennent comme ton nom
             talk = true, missed = true, toast = true, here = true, whoTip = true, linkTip = true, speakWhisper = true, speakGroup = false },        -- filtre anti-spam (vendeurs d'or, messages répétés) : Chat.lua
    -- tous les sacs dans une seule fenêtre (Bags.lua) : colonnes, taille, position
    -- hidden[sac] = true : sac caché dans la fenêtre (icônes des sacs : clic, Maj + clic, clic droit)
    bags = { on = true, columns = 10, scale = 1, point = "BOTTOMRIGHT", x = -80, y = 120, hidden = {}, groups = true, special = true, sort = "bag",
             locked = {} },                 -- locked[numéro d'objet] = true : jamais vendu
    mail = { on = true },                        -- bouton « Tout prendre » de la boîte aux lettres (Mailbox.lua)
    rares = { on = true, sound = true },         -- alerte monstre rare (Rares.lua)
    buffs = { on = true, tracking = true, expire = true, expireSec = 60, expireSound = true, scale = 1, point = "CENTER", x = 0, y = -220 },   -- rappel de buffs et de détection (Buffs.lua)
    decurse = { on = true, scale = 1, pets = true, sound = true },
    -- barres d'action (ActionBars.lua) : éteintes tant qu'on ne les allume pas (elles remplacent celles du jeu)
    actionbars = { on = false, hideBlizzard = true, locked = true, hotkeys = true, shortKeys = true, colors = true,
                   cdNumbers = true, macroNames = true, grid = false, bars = {} },
    minibag = { on = true, open = false, perRow = 5, own = false, clock = true },     -- tiroir de la minicarte (MinimapButtons.lua)
    move = { on = true, keep = false, shift = false, frames = {} },    -- fenêtres du jeu déplaçables (MoveFrames.lua)
    salvage = { on = true },
    nav = { scale = 1 },
    mappins = { on = true },
    loot = { on = true, fast = true, force = false, list = true },   -- butin rapide et liste du ramassé (Loot.lua)
    pet = { on = true },                                              -- bonheur du familier, chasseur (Pet.lua)
    questtip = { on = true },
    danger = { on = true, sound = true, drop = 15 },
    usedin = { on = true, map = {} },                                 -- « sert à fabriquer » (UsedIn.lua)
    cons = { on = true, mage = true, hearth = true },
    surv = { breath = true, foe = true, near = true, quest = true, full = true, town = true },   -- Survival.lua
    give = { on = true },
    fsr = { on = true },                   -- règle des 5 secondes, classes à mana (FiveSecond.lua)                  -- mage : bouton « donner eau et nourriture » (MageGive.lua)
    autoq = { accept = false, turnin = false },   -- prendre / rendre les quêtes tout seul (AutoQuest.lua)
    ah = { on = true, prices = {}, profit = true },   -- prix de l'hôtel des ventes (Auction.lua), pour tous les personnages ; profit : métiers (Recipes.lua)
    detip = { on = true },                 -- ce que donne le désenchantement, dans l'infobulle (Disenchant.lua)
    stats = { on = true },                 -- caractéristiques dans l'infobulle de l'horloge (Stats.lua)
    pull = { on = true, sec = 10 },        -- bouton « Pull » en groupe (Pull.lua)
    inspect = { on = true },               -- niveau d'équipement des autres joueurs (Inspect.lua)
    fadebars = { on = false, alpha = 0 },  -- barres d'action du jeu effacées hors combat (FadeBars.lua)
    winterveil = { on = true },            -- fête du Voile d'hiver (WinterVeil.lua)
    dungeonq = { on = true },              -- quêtes de chaque donjon (DungeonQuests.lua)
    gather = { on = true, mini = true, nodes = {}, shared = {}, share = true, gm = true },   -- plantes et filons : les tiens, ceux de la guilde (shared), GatherMate2 lu sur place (Gather.lua)
    inst = { on = true, list = {} },       -- limite de 5 donjons par heure, bilan des passages (Instances.lua)
    mapcoords = { on = true },             -- coordonnées sur la carte du monde (MapCoords.lua)
    threat = { on = true },                -- menace sur ta cible, en groupe (Threat.lua)
    foodmacro = { on = false },            -- macro « CQ Repas » tenue à jour (FoodMacro.lua)
    comfort = { noDuel = false, farCamera = false },   -- refuser les duels, caméra plus loin (Comfort.lua)
    combo = { on = true },                 -- points de combo bien visibles (Combo.lua)
    sellprice = { on = true },                                        -- prix de vente dans l'infobulle (SellPrice.lua)
    ports = { on = true, clock = true },                                            -- portails et téléportations du mage (MagePorts.lua)
    rep = { on = true, watch = true, bar = true, chat = false },      -- réputation : barre à l'écran, tchat, barre du jeu suivie (Reputation.lua)
    -- inventaire de tous tes personnages (Alts.lua) : chars["Nom-Royaume"] = { class, bags = {[id]=n}, bank = {[id]=n} }
    alts = { on = true, chars = {}, warband = {} },
    -- portraits du joueur et de la cible (UnitFrames.lua) : éteints tant qu'on ne les allume pas (ils
    -- remplacent ceux du jeu)
    frames = { on = false, hideBlizzard = true, scale = 1, tot = true, auras = true },   -- tot : cible de la cible ; auras : buffs / debuffs de la cible
    groupwatch = { on = true, sound = true },                         -- quêtes de groupe dans le tchat (GroupWatch.lua)
    tracker = { on = true, hideBlizzard = true, max = 30 },           -- suivi des quêtes (Tracker.lua)                                -- barre des consommables (Consumables.lua)
    plates = { on = true, threat = true, percent = true, otherAlpha = 0.7, classColor = true, classIcon = true },  -- plaques de nom (Plates.lua)                  -- « sors de là ! », GTFO simple (Danger.lua)                                         -- objets de quête dans l'infobulle (QuestItemTip.lua)                                          -- entrées des donjons sur la carte (MapPins.lua)
    score = { on = true, spec = 0 },                                  -- score des objets (ItemScore.lua) ; spec 0 = les trois
    hud = { size = 0.8, scale = 1.4, alpha = 0, rotate = true, cardinal = true, coords = true, mmLetters = true },   -- HUD de récolte (Hud.lua)                                              -- flèche de navigation sans TomTom (Waypoints.lua)                                          -- Alt + clic : désenchanter, crocheter... (Salvage.lua)                                -- dissipation du groupe (Decurse.lua)
    -- barres d'action à jour (Bars.lua) ; seen["Nom-Royaume"][sort] = true : sorts déjà vus (pas « nouveaux »)
    bars = { on = true, seen = {} },
    abandon = { keep = {} },                     -- quêtes grises mises de côté : keep[numéro de quête] = true (Abandon.lua)
    thanks = { on = true, group = false },       -- remerciement automatique des buffs reçus (Thanks.lua)
    fishing = { on = true, sound = true },       -- pêche au double-clic droit, son du bouchon renforcé (Fishing.lua)
    -- attrape-erreurs (Errors.lua) : list = erreurs gardées { message, stack, locals, addon, count, session, time }
    bugs = { on = true, list = {}, session = 0 },
    pos = {},                                               -- places des cadres déplacés à la souris
    -- alertes (Alerts.lua) : usure, sacs presque pleins, munitions et réactifs ; seen[objet] = déjà porté
    -- (on ne prévient que pour un réactif que le joueur a déjà eu sur lui) ; shot = photo au niveau gagné
    alerts = { durability = true, bags = true, reagents = true, shot = true, mage = true, waterMin = 10, foodMin = 10, low = true, lowHealth = 30, lowMana = 20, frameHealth = true, frameMana = true, lowIcons = true, debuffs = true, seen = {} },
    -- lang : "fr", "en", "de", "es", "it", "pt", ou absent = langue du jeu (/chill langue)
}

local function merge(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            merge(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

------------------------------------------------------------------ messages
-- Fil de messages à l'écran : quand le tchat de WoW est caché (/tc), les messages de ChillQuest y
-- apparaissent, restent ~15 s puis s'effacent. Sinon ils vont seulement dans le tchat.
local feed = CreateFrame("ScrollingMessageFrame", "ChillQuestFeed", UIParent)
feed:SetSize(560, 200)
feed:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 24, 230)
feed:SetFrameStrata("MEDIUM")
feed:SetFontObject(GameFontNormal)
feed:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
feed:SetJustifyH("LEFT")
feed:SetMaxLines(60)
feed:SetFading(true)
feed:SetTimeVisible(15)
feed:SetFadeDuration(3)
feed:EnableMouse(false)
feed:EnableMouseWheel(false)

-- « Tchat silencieux » (27/12) : ce que ChillQuest dit de lui-même (événements, minuteurs) n'est plus écrit ;
-- les réponses à tes clics et à tes commandes, elles, le sont toujours
local auto = false
local function RunAs(flag, fn, ...)
    local was = auto
    auto = flag
    local ok, err = pcall(fn, ...)
    auto = was
    if not ok then error(err, 0) end
end
CQ.Auto = function(fn) return function(...) RunAs(true, fn, ...) end end
local Timer = {
    After = function(delay, fn)
        local flag = auto
        return C_Timer.After(delay, function() RunAs(flag, fn) end)
    end,
    NewTimer = function(delay, fn)
        local flag = auto
        return C_Timer.NewTimer(delay, function(...) RunAs(flag, fn, ...) end)
    end,
    NewTicker = function(delay, fn, n)
        return C_Timer.NewTicker(delay, function(...) RunAs(true, fn, ...) end, n)
    end,
}
CQ.Timer = Timer

local function Print(msg, always)
    if auto and not always and type(ChillQuestDB) == "table" and ChillQuestDB.quietChat ~= false then return end
    local line = "|cff66ccffChillQuest|r " .. tostring(msg)
    -- tchat de WoW visible : on écrit dedans seulement (sinon les deux textes se superposent)
    local chat = DEFAULT_CHAT_FRAME
    local okv, vis = pcall(chat.IsVisible, chat)
    if not (okv and vis) then pcall(feed.AddMessage, feed, line) end
    chat:AddMessage(line)
end

-- appelle fn sans risque : une erreur est affichée une seule fois par nom, l'addon continue
local errShown = {}
local function safe(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not errShown[name] then
        errShown[name] = true
        Print("|cffff5555" .. T("erreur", "error") .. " (" .. name .. ")|r " .. tostring(err), true)
        if CQ.ReportError then CQ.ReportError(err) end      -- gardée aussi dans /chill erreurs (Errors.lua)
    end
    return ok
end

-- Liens cliquables dans le tchat (demandé le 20/12 : « le moins possible de commandes à taper ») :
-- CQ.Link("Voir la liste", "courses", fonction) rend « [Voir la liste] » en bleu ; un clic lance la fonction.
-- Lien de type « addon » (prévu par le jeu pour les addons) ; le clic arrive par SetItemRef ou par l'événement
-- « SetItemRef » d'EventRegistry selon la version : les deux sont suivis, un seul clic compté.
local linkActions, lastLink, lastLinkAt = {}, nil, 0
local function Link(fr, en, key, fn)
    linkActions[key] = fn
    return "|cff71d5ff|Haddon:ChillQuest:" .. key .. "|h[" .. T(fr, en) .. "]|h|r"
end
local function OnLink(link)
    local key = type(link) == "string" and link:match("^addon:ChillQuest:(.+)$")
    if not (key and linkActions[key]) then return end
    local now = GetTime()
    if key == lastLink and now - lastLinkAt < 0.3 then return end
    lastLink, lastLinkAt = key, now
    safe("lien", linkActions[key])
end
if hooksecurefunc and SetItemRef then pcall(hooksecurefunc, "SetItemRef", function(link) OnLink(link) end) end
if EventRegistry and EventRegistry.RegisterCallback then
    pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, link) OnLink(link) end, linkActions)
end
CQ.Link, CQ.OnLink = Link, OnLink

-- le jeu écrit parfois le pluriel en code : « 0/10 |4personnage tué:personnages tués; » (vu le 21/12).
-- On garde la bonne forme selon le dernier nombre écrit avant le code.
function CQ.Plural(s)
    if type(s) ~= "string" or not s:find("|4", 1, true) then return s end
    return (s:gsub("([^|]-)|4([^:;]*):([^;]*);", function(before, one, many)
        local num = tonumber(before:match("(%d+)%D*$") or "")
        return before .. ((num == 1) and one or many)
    end))
end

-- réécrit les textes dans la langue en cours ; full = aussi les textes calculés (changement en jeu)
local function ApplyLanguage(full)
    for i = 1, #labels do
        local l = labels[i]
        l[1]:SetText(T(l[2], l[3]))
    end
    if full then
        for i = 1, #langRefresh do safe("langue", langRefresh[i]) end
    end
end

-- choice : "fr", "en", "de"... (LANGS), ou nil = langue du jeu
local function SetLang(choice, full)
    LANG = (choice and LANG_NAMES[choice]) and choice or ClientLang()
    ApplyLanguage(full)
end

------------------------------------------------------------------ petits outils communs
local function FmtDur(sec)
    sec = math.max(0, math.floor(sec or 0))
    local d = math.floor(sec / 86400)
    local h = math.floor((sec % 86400) / 3600)
    local m = math.floor((sec % 3600) / 60)
    if d > 0 then return string.format(T("%dj %dh", "%dd %dh"), d, h) end
    if h > 0 then return string.format("%dh%02d", h, m) end
    return string.format("%d min", m)
end

-- une somme en pièces de cuivre, avec les icônes du jeu (marchand, sacs, courrier)
-- argent : avec les pièces dessinées (or, argent, cuivre) ou en texte « po pa pc » (réglage coinIcons) ;
-- Forever n'a plus GetCoinTextureString global (passé dans C_CurrencyInfo) → pièces dessinées à la main
local COIN = "|TInterface\\MoneyFrame\\UI-%sIcon:0:0:2:0|t"
local function Money(c)
    c = math.max(0, math.floor(c or 0))
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if not (type(ChillQuestDB) == "table" and ChillQuestDB.coinIcons == false) then
        local api = (C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString) or GetCoinTextureString
        local ok, txt = false, nil
        if api then ok, txt = pcall(api, c) end
        if ok and type(txt) == "string" and txt ~= "" then return txt end
        local parts = {}
        if g > 0 then parts[#parts + 1] = g .. COIN:format("Gold") end
        if g > 0 or s > 0 then parts[#parts + 1] = s .. COIN:format("Silver") end
        parts[#parts + 1] = k .. COIN:format("Copper")
        return table.concat(parts, " ")
    end
    if g > 0 then return string.format(T("%d po %d pa %d pc", "%dg %ds %dc"), g, s, k) end
    if s > 0 then return string.format(T("%d pa %d pc", "%ds %dc"), s, k) end
    return string.format(T("%d pc", "%dc"), k)
end

-- tendance d'une distance : -1 = on se rapproche, 1 = on s'éloigne, nil = rien à dire
local function TrendText(t)
    if t == -1 then return "|cff55ff55" .. T("plus près", "closer") .. "|r" end
    if t == 1 then return "|cffff7777" .. T("plus loin", "farther") .. "|r" end
    return ""
end

-- infobulle : propriétaire, titre (bleu clair par défaut)
local function Tip(owner, title, r, g, b, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_BOTTOM")
    if title then GameTooltip:AddLine(title, r or 0.4, g or 0.8, b or 1) end
end
local function TipHide() GameTooltip:Hide() end

local function SavePos(frame, store)
    local p, _, _, x, y = frame:GetPoint(1)
    store.point, store.x, store.y = p, x, y
end

local function ApplyPos(frame, store)
    frame:ClearAllPoints()
    frame:SetPoint(store.point or "TOP", UIParent, store.point or "TOP", store.x or 0, store.y or 0)
end

-- bouton plat de ChillQuest ; fr/en = libellé (nil : pas de libellé, ex. bouton à icône)
local function MakeButton(parent, fr, en, w, r, g, b)
    local btn = CreateFrame("Button", nil, parent)
    btn:SetSize(w, 22)
    btn.bg = btn:CreateTexture(nil, "BACKGROUND")
    btn.bg:SetAllPoints()
    btn.bg:SetColorTexture(r, g, b, 0.9)
    -- allure (24/12) : dégradé (plus clair en haut) plutôt qu'une couleur plate
    if btn.bg.SetGradient and CreateColor then
        btn.bg:SetColorTexture(1, 1, 1, 1)
        if not pcall(btn.bg.SetGradient, btn.bg, "VERTICAL", CreateColor(r * 0.55, g * 0.55, b * 0.55, 0.95),
            CreateColor(math.min(1, r * 1.25), math.min(1, g * 1.25), math.min(1, b * 1.25), 0.95)) then
            btn.bg:SetColorTexture(r, g, b, 0.9)
        end
    end
    btn.txt = btn:CreateFontString(nil, "OVERLAY")
    btn.txt:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    btn.txt:SetShadowOffset(1, -1)
    btn.txt:SetShadowColor(0, 0, 0, 0.9)
    btn.txt:SetPoint("CENTER")
    if fr then SetL(btn.txt, fr, en) else btn.txt:SetText("") end
    -- l'allure du jeu : liseré des infobulles, lueur de survol des boutons du jeu ; assombri au clic
    local okB, edge = pcall(CreateFrame, "Frame", nil, btn, "BackdropTemplate")
    if okB and edge and edge.SetBackdrop then
        edge:SetPoint("TOPLEFT", -2, 2)
        edge:SetPoint("BOTTOMRIGHT", 2, -2)
        edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10 })
        edge:SetBackdropBorderColor(0.6, 0.55, 0.45, 0.9)
        btn.edge = edge
    end
    btn.hl = btn:CreateTexture(nil, "HIGHLIGHT")
    btn.hl:SetAllPoints()
    btn.hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    btn.hl:SetBlendMode("ADD")
    btn:HookScript("OnMouseDown", function(self) self.bg:SetAlpha(0.65) end)
    btn:HookScript("OnMouseUp", function(self) self.bg:SetAlpha(1) end)
    return btn
end

-- bouton discret (sous l'horloge, demandé le 20/12) : sans fond ni liseré, une petite icône à demi
-- transparente qui s'éclaire au survol. icon : image à poser (bouton texte -> icône seule, 18 x 18) ;
-- sans icon, le bouton garde son icône et son texte (un nombre, un niveau...), en plus petit.
local DIM = 0.6
local function Discreet(btn, icon)
    btn.bg:SetColorTexture(0, 0, 0, 0)
    if btn.edge then btn.edge:Hide() end
    btn:SetHeight(18)
    if icon then
        for i = #labels, 1, -1 do                    -- plus de texte : la langue ne doit pas le remettre
            if labels[i][1] == btn.txt then table.remove(labels, i) end
        end
        btn.txt:SetText("")
        btn.txt:Hide()
        btn.icon = btn.icon or btn:CreateTexture(nil, "ARTWORK")
        btn.icon:ClearAllPoints()
        btn.icon:SetAllPoints()
        btn.icon:SetTexture(icon)
        btn:SetWidth(18)
    else
        btn.txt:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
        if btn.icon then btn.icon:SetSize(16, 16) btn.icon:SetPoint("LEFT", 1, 0) end
    end
    btn:SetAlpha(DIM)
    btn:HookScript("OnEnter", function(self) self:SetAlpha(1) end)
    btn:HookScript("OnLeave", function(self) self:SetAlpha(DIM) end)
    btn.cqDiscreet = true
end

-- les petites listes (portails, tiroir des addons) se referment seules après 5 s sans la souris dessus (27/12).
-- Le compte ne tourne que liste ouverte. secure : la liste porte des boutons de sort, pas touchée en combat.
function CQ.AutoClose(panel, anchor, secure)
    local idle = 0
    local function Over(f) return f.IsMouseOver and f:IsMouseOver() end
    panel:HookScript("OnShow", function() idle = 0 end)
    panel:HookScript("OnHide", function() idle = 0 end)
    panel:SetScript("OnUpdate", function(self, elapsed)
        if Over(self) or Over(anchor) then idle = 0 return end
        idle = idle + elapsed
        if idle >= 5 and not (secure and InCombatLockdown and InCombatLockdown()) then
            idle = 0
            self:Hide()
        end
    end)
end

-- habillage des fenêtres avec les pièces du jeu lui-même (celles de ses fenêtres de confirmation) : fond
-- sombre du jeu, cadre doré, titre dans la police dorée du jeu, bouton de fermeture rouge (close = true).
-- Le cadre est seulement un contour (pas de fond) : il ne recouvre pas les textes de la fenêtre.
-- noHead : la fenêtre n'a pas de titre à mettre dans la police du jeu
-- le fond de chaque fenêtre au choix (30/12) : une petite pastille à droite du cadre passe au suivant
-- (clic droit : au précédent). Le premier choix est le fond d'origine.
do
    local ROCK, MARBLE = "Interface\\FrameGeneral\\UI-Background-Rock", "Interface\\FrameGeneral\\UI-Background-Marble"
    -- { français, anglais, couleur de base (nil : d'origine), texture posée dessus }
    local BACKS = {
        { "D'origine", "Original" },
        { "Pierre", "Stone", { 0.30, 0.25, 0.19 }, ROCK },
        { "Marbre", "Marble", { 0.27, 0.27, 0.30 }, MARBLE },
        { "Nuit", "Night", { 0.05, 0.10, 0.30 }, MARBLE },
        { "Bordeaux", "Burgundy", { 0.28, 0.04, 0.07 }, MARBLE },
        { "Forêt", "Forest", { 0.04, 0.21, 0.10 }, MARBLE },
        { "Noir", "Black", { 0.02, 0.02, 0.02 } },
    }
    local store, wins = nil, {}
    local function Paint(frame)
        local b = BACKS[(store and store.backs and store.backs[frame:GetName()]) or 1] or BACKS[1]
        if frame.bg then frame.bg:SetShown(not b[3]) end
        if frame.under then frame.under:SetShown(not b[3]) end   -- le voile noir cachait le fond choisi (31/12)
        if not b[3] then
            if frame.cqBase then frame.cqBase:Hide() frame.cqPattern:Hide() end
            return
        end
        if not frame.cqBase then
            frame.cqBase = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
            frame.cqPattern = frame:CreateTexture(nil, "BACKGROUND", nil, -7)
            for _, t in ipairs({ frame.cqBase, frame.cqPattern }) do
                t:SetPoint("TOPLEFT", 4, -4)
                t:SetPoint("BOTTOMRIGHT", -4, 4)
            end
        end
        frame.cqBase:SetColorTexture(b[3][1], b[3][2], b[3][3], 1)
        frame.cqBase:Show()
        if b[4] then
            local t = frame.cqPattern
            t:SetTexture(b[4], "REPEAT", "REPEAT")
            if t.SetHorizTile then t:SetHorizTile(true) t:SetVertTile(true) end
            t:SetAlpha(0.65)
            t:Show()
        else
            frame.cqPattern:Hide()
        end
    end
    local function Hint(self)
        local b = BACKS[(store and store.backs and store.backs[self.owner:GetName()]) or 1] or BACKS[1]
        CQ.Tip(self, string.format(CQ.T("Fond : %s", "Back: %s"), CQ.T(b[1], b[2])), 1, 0.82, 0)
        GameTooltip:AddLine(CQ.T("Clic : fond suivant. Clic droit : précédent.", "Click: next one. Right-click: previous."), 1, 1, 1)
        GameTooltip:Show()
    end
    CQ.WinBack = function(frame, noHead)
        if not (frame.GetName and frame:GetName()) or frame.cqBackBtn then return end
        local btn = CreateFrame("Button", nil, frame)
        btn.owner = frame
        btn:SetSize(18, 18)
        -- dans la fenêtre, à côté de la croix ; à l'extérieur pour les petites boîtes, et pour les sacs dont
        -- le haut est déjà pris par leurs propres boutons
        local name = frame:GetName()
        if noHead or (frame:GetWidth() or 0) < 300 or name == "ChillQuestBags" or name == "ChillQuestBank" then
            btn:SetPoint("TOPLEFT", frame, "TOPRIGHT", 1, -28)
        else
            btn:SetPoint("TOPRIGHT", frame, "TOPRIGHT", name == "ChillQuestRoute" and -86 or -34, -8)
        end
        btn.icon = btn:CreateTexture(nil, "ARTWORK")
        btn.icon:SetAllPoints()
        btn.icon:SetTexture("Interface\\Icons\\INV_Fabric_Linen_01")
        btn:SetAlpha(0.6)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:SetScript("OnClick", function(self, mouse)
            if not store then return end
            local key = frame:GetName()
            store.backs = store.backs or {}
            local i = (store.backs[key] or 1) + (mouse == "RightButton" and -1 or 1)
            store.backs[key] = (i - 1) % #BACKS + 1
            Paint(frame)
            Hint(self)
        end)
        btn:SetScript("OnEnter", function(self) self:SetAlpha(1) Hint(self) end)
        btn:SetScript("OnLeave", function(self) self:SetAlpha(0.6) GameTooltip:Hide() end)
        frame.cqBackBtn = btn
        wins[#wins + 1] = frame
        frame:HookScript("OnShow", function() if store then Paint(frame) end end)
    end
    -- visibilité de la fenêtre quand la souris n'y est pas (02/01), comme l'horloge : un curseur fin posé sur
    -- le bord droit, montré seulement au survol. 100 % par défaut : rien ne change tant qu'on n'y touche pas.
    local faders, ticking = {}, false
    CQ.WinFade = function(frame, anchor)
        local name = frame.GetName and frame:GetName()
        if not name or frame.cqFade then return end
        anchor = anchor or frame
        local function Get()
            local v = store and store.fade and tonumber(store.fade[name]) or 100
            return math.max(20, math.min(100, v))
        end
        local bar = CreateFrame("Slider", nil, frame)
        frame.cqFade = bar
        bar:SetOrientation("VERTICAL")
        bar:SetPoint("TOPRIGHT", anchor, "TOPRIGHT", -2, -76)    -- sous la croix et les deux petits boutons
        bar:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT", -2, 12)
        bar:SetWidth(8)
        bar:SetFrameLevel((frame:GetFrameLevel() or 1) + 14)
        bar:SetMinMaxValues(20, 100)             -- le jeu met le minimum en haut : la valeur est retournée (120 - v)
        bar:SetValueStep(1)
        if bar.SetObeyStepOnDrag then bar:SetObeyStepOnDrag(true) end
        bar:EnableMouse(true)
        local back = bar:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.05, 0.05, 0.08, 0.85)
        local thumb = bar:CreateTexture(nil, "OVERLAY")
        thumb:SetColorTexture(1, 0.82, 0, 1)
        thumb:SetSize(8, 12)
        bar:SetThumbTexture(thumb)
        bar:Hide()
        local function Tip(self)
            CQ.Tip(self, string.format(CQ.T("Visibilité sans la souris : %d %%", "Visibility without the mouse: %d%%"), Get()))
            GameTooltip:AddLine(CQ.T("Molette : de 1 en 1", "Mouse wheel: one at a time"), 0.7, 0.7, 0.7)
            GameTooltip:Show()
        end
        local function Set(v)
            if not store then return end
            store.fade = store.fade or {}
            store.fade[name] = math.max(20, math.min(100, v))
            if bar:IsMouseOver() then Tip(bar) end
        end
        bar:SetScript("OnValueChanged", function(_, v, byUser) if byUser then Set(math.floor(120 - v + 0.5)) end end)
        bar:EnableMouseWheel(true)
        bar:SetScript("OnMouseWheel", function(self, delta)
            Set(Get() + (delta > 0 and 1 or -1))
            self:SetValue(120 - Get())
        end)
        bar:SetScript("OnEnter", Tip)
        bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- pas de OnUpdate (rien ne doit tourner à chaque image) : une seule minuterie commune passe voir les
        -- fenêtres affichées
        local touched = false
        faders[#faders + 1] = function()
            if not (store and frame:IsVisible()) then return end
            local over = (anchor.IsMouseOver and anchor:IsMouseOver())
                or (bar:IsShown() and bar.IsDraggingThumb and bar:IsDraggingThumb())
            over = over and true or false
            local show = over and (anchor:GetHeight() or 0) >= 150
            if show ~= bar:IsShown() then
                if show then bar:SetValue(120 - Get()) end
                bar:SetShown(show)
            end
            local idle = Get()
            if idle >= 100 and not touched then return end       -- jamais réglée : on ne touche à rien
            local a = over and 1 or idle / 100
            if not over and CQ.combatFaded and name == "ChillQuestTracker" then a = math.min(a, 0.3) end
            touched = idle < 100
            if math.abs((frame:GetAlpha() or 1) - a) > 0.01 then frame:SetAlpha(a) end
        end
        frame.cqFadeCheck = faders[#faders]
    end
    CQ.WinBackLoad = function(db)
        store = db
        if not ticking and CQ.Timer and CQ.Timer.NewTicker then
            ticking = true
            CQ.Timer.NewTicker(0.15, function() for _, check in ipairs(faders) do check() end end)
        end
        for _, f in ipairs(wins) do Paint(f) end
    end
end

local function Skin(frame, close, noHead)
    if frame.cqSkin then return end
    frame.cqSkin = true
    CQ.WinBack(frame, noHead)
    -- les vraies fenêtres (pas les menus ni les petites bulles) ; les options ont déjà leur curseur d'opacité
    if (close or not noHead) and frame.GetName and frame:GetName() ~= "ChillQuestOptions" then CQ.WinFade(frame) end
    if frame.bg then
        frame.bg:ClearAllPoints()
        frame.bg:SetPoint("TOPLEFT", 4, -4)                     -- sous le cadre, sans dépasser des coins
        frame.bg:SetPoint("BOTTOMRIGHT", -4, 4)
        frame.bg:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background-Dark", true, true)
        if frame.bg.SetHorizTile then frame.bg:SetHorizTile(true) frame.bg:SetVertTile(true) end
        frame.bg:SetVertexColor(1, 1, 1, 0.95)
    end
    local ok, border = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if ok and border and border.SetBackdrop then
        border:SetAllPoints()
        border:SetBackdrop({ edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", edgeSize = 24 })
        frame.border = border
    end
    if not noHead and frame.title then                         -- grande police dorée du jeu sur les grandes fenêtres
        local font = ((frame:GetWidth() or 0) >= 560) and GameFontNormalLarge or GameFontNormal
        if font then frame.title:SetFontObject(font) end
    end
    -- petit écran (ou grande échelle d'interface) : la fenêtre rapetisse juste assez pour tenir entière
    frame:HookScript("OnShow", function(self)
        local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
        local w, h = self:GetWidth() or 0, self:GetHeight() or 0
        if sw <= 0 or sh <= 0 or w <= 0 or h <= 0 then return end
        local fit = math.min((sw - 20) / w, (sh - 20) / h)
        local scale = self:GetScale() or 1
        if fit < scale then
            if not self.cqFitted then self.cqScaleWas = scale end   -- l'échelle choisie, remise ensuite
            self:SetScale(fit)
            self.cqFitted = true
        elseif self.cqFitted and fit >= (self.cqScaleWas or 1) then
            self:SetScale(self.cqScaleWas or 1)
            self.cqFitted = nil
        end
    end)
    -- bandeau de titre (02/01) : une bande plus chaude en haut et un trait doré qui s'efface sur les côtés.
    -- Couche BORDER : au-dessus de tous les fonds (y compris celui choisi), sous les textes.
    if not noHead and (close or frame.title) and CreateColor then
        local function Piece(h, y, x1, x2, from, to, dir)
            local t = frame:CreateTexture(nil, "BORDER")
            t:SetPoint("TOPLEFT", x1, y)
            t:SetPoint("TOPRIGHT", x2, y)
            t:SetHeight(h)
            t:SetColorTexture(1, 1, 1, 1)
            if not (t.SetGradient and pcall(t.SetGradient, t, dir, from, to)) then t:SetColorTexture(0, 0, 0, 0) end
        end
        local mid = (frame:GetWidth() or 0) / 2
        if mid < 20 then mid = 150 end
        local function Gold(a) return CreateColor(1, 0.78, 0.25, a) end
        Piece(24, -5, 5, -5, CreateColor(0.35, 0.24, 0.08, 0), CreateColor(0.35, 0.24, 0.08, 0.55), "VERTICAL")
        local left = frame:CreateTexture(nil, "BORDER")
        left:SetPoint("TOPLEFT", 8, -29)
        left:SetPoint("TOPRIGHT", frame, "TOP", 0, -29)
        left:SetHeight(1)
        left:SetColorTexture(1, 1, 1, 1)
        local right = frame:CreateTexture(nil, "BORDER")
        right:SetPoint("TOPLEFT", frame, "TOP", 0, -29)
        right:SetPoint("TOPRIGHT", -8, -29)
        right:SetHeight(1)
        right:SetColorTexture(1, 1, 1, 1)
        if left.SetGradient then
            pcall(left.SetGradient, left, "HORIZONTAL", Gold(0), Gold(0.8))
            pcall(right.SetGradient, right, "HORIZONTAL", Gold(0.8), Gold(0))
        end
    end
    if close then
        local okX, x = pcall(CreateFrame, "Button", nil, frame, "UIPanelCloseButton")
        if not (okX and x) then x = MakeButton(frame, "X", "X", 20, 0.45, 0.14, 0.14) end
        x:SetPoint("TOPRIGHT", -2, -2)
        x:SetScript("OnClick", function() frame:Hide() end)
        frame.closeX = x
    end
end

------------------------------------------------------------------ allure commune (demandée le 24/12 : « la beauté »)
-- Les petits éléments posés sur l'écran (barres, boutons à icône, gros texte, grande icône) ont tous la même
-- allure, celle du jeu : fond sombre dégradé, liseré des infobulles, icône rognée avec son cadre, reflet en haut.
local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local function Edge(frame, r, g, b, a, size, pad)
    local ok, edge = pcall(CreateFrame, "Frame", nil, frame, "BackdropTemplate")
    if not (ok and edge and edge.SetBackdrop) then return end
    pad = pad or 3
    edge:SetPoint("TOPLEFT", -pad, pad)
    edge:SetPoint("BOTTOMRIGHT", pad, -pad)
    edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = size or 12 })
    edge:SetBackdropBorderColor(r or 0.6, g or 0.55, b or 0.45, a or 0.95)
    if edge.SetFrameLevel and frame.GetFrameLevel then edge:SetFrameLevel(frame:GetFrameLevel() + 2) end
    frame.cqEdge = edge
    return edge
end
-- un fond sombre dégradé (plus clair en haut), sous tout le reste
local function Shade(frame, r, g, b)
    local bg = frame.cqShade or frame:CreateTexture(nil, "BACKGROUND", nil, -7)
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 1)
    r, g, b = r or 0.08, g or 0.08, b or 0.1
    if bg.SetGradient and CreateColor then
        pcall(bg.SetGradient, bg, "VERTICAL", CreateColor(r * 0.6, g * 0.6, b * 0.6, 0.92), CreateColor(r, g, b, 0.92))
    else
        bg:SetColorTexture(r, g, b, 0.9)
    end
    frame.cqShade = bg
    return bg
end
-- une barre de progression : texture du jeu, fond sombre, liseré, étincelle au bout, reflet en haut
local function StyleBar(bar, r, g, b)
    if not r and bar.GetStatusBarColor then r, g, b = bar:GetStatusBarColor() end    -- garder sa couleur
    bar:SetStatusBarTexture(BAR_TEX)
    if r then bar:SetStatusBarColor(r, g, b) end
    if bar.bg then bar.bg:Hide() end
    Shade(bar, 0.05, 0.05, 0.07)
    Edge(bar, 0.55, 0.5, 0.42, 0.95, 10, 3)
    local gloss = bar:CreateTexture(nil, "OVERLAY", nil, -1)
    gloss:SetPoint("TOPLEFT") gloss:SetPoint("TOPRIGHT")
    gloss:SetHeight(math.max(2, (bar:GetHeight() or 16) * 0.45))
    gloss:SetColorTexture(1, 1, 1, 0.08)
    local spark = bar:CreateTexture(nil, "OVERLAY")
    spark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
    spark:SetBlendMode("ADD")
    spark:SetSize(16, (bar:GetHeight() or 16) * 2.2)
    bar.cqSpark = spark
    local function MoveSpark(self)
        local min, max = self:GetMinMaxValues()
        local v = self:GetValue()
        if not (min and max and v) or max <= min then spark:Hide() return end
        local f = (v - min) / (max - min)
        if f <= 0.01 or f >= 0.99 then spark:Hide() return end
        spark:ClearAllPoints()
        spark:SetPoint("CENTER", self, "LEFT", (self:GetWidth() or 0) * f, 0)
        spark:Show()
    end
    if bar.HookScript then bar:HookScript("OnValueChanged", MoveSpark) end
    if bar.text then bar.text:SetShadowOffset(1, -1) bar.text:SetShadowColor(0, 0, 0, 1) end
end
-- un bouton à icône et texte (« Bois d'abord ! », « Lui donner ») : fond dégradé teinté, liseré, icône
-- rognée dans son cadre, lueur de survol et assombri au clic
local function StyleAction(btn, r, g, b)
    if btn.bg then btn.bg:Hide() end
    Shade(btn, r, g, b)
    Edge(btn, 0.7, 0.62, 0.45, 0.95, 12, 3)
    if btn.icon then
        btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

        local okB, ib = pcall(CreateFrame, "Frame", nil, btn, "BackdropTemplate")
        if okB and ib and ib.SetBackdrop then
            ib:SetPoint("TOPLEFT", btn.icon, -2, 2)
            ib:SetPoint("BOTTOMRIGHT", btn.icon, 2, -2)
            ib:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
            ib:SetBackdropBorderColor(0, 0, 0, 1)
        end
    end
    if btn.txt then btn.txt:SetShadowOffset(1, -1) btn.txt:SetShadowColor(0, 0, 0, 1) end
    local hl = btn:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetTexture("Interface\\Buttons\\UI-Common-MouseHilight")
    hl:SetBlendMode("ADD")
    btn:HookScript("OnMouseDown", function(self) if self.cqShade then self.cqShade:SetAlpha(0.65) end end)
    btn:HookScript("OnMouseUp", function(self) if self.cqShade then self.cqShade:SetAlpha(1) end end)
end
-- un petit « pop » à l'apparition (grandit un peu puis revient) : animation du jeu, rien ne tourne en Lua
local function Pop(frame)
    if not frame.CreateAnimationGroup then return end
    local ag = frame:CreateAnimationGroup()
    local up = ag:CreateAnimation("Scale")
    if up.SetScale then up:SetScale(1.18, 1.18) elseif up.SetScaleTo then up:SetScaleTo(1.18, 1.18) end
    up:SetDuration(0.09)
    up:SetOrder(1)
    local down = ag:CreateAnimation("Scale")
    if down.SetScale then down:SetScale(1 / 1.18, 1 / 1.18) elseif down.SetScaleTo then down:SetScaleTo(1, 1) end
    down:SetDuration(0.14)
    down:SetOrder(2)
    frame.cqPop = ag
    frame:HookScript("OnShow", function(self) if self.cqPop then self.cqPop:Stop() self.cqPop:Play() end end)
end
-- un fond plat déjà posé (texture) devient un dégradé sombre, avec le liseré des infobulles autour
local function Dress(tex, alpha, noEdge)
    if not tex or tex.cqDressed then return end
    tex.cqDressed = true
    alpha = alpha or 0.8
    if tex.SetGradient and CreateColor then
        tex:SetColorTexture(1, 1, 1, 1)
        if not pcall(tex.SetGradient, tex, "VERTICAL", CreateColor(0.02, 0.02, 0.04, alpha), CreateColor(0.13, 0.12, 0.16, alpha)) then
            tex:SetColorTexture(0, 0, 0, alpha)
        end
    end
    local parent = not noEdge and tex.GetParent and tex:GetParent()
    if parent then
        local ok, edge = pcall(CreateFrame, "Frame", nil, parent, "BackdropTemplate")
        if ok and edge and edge.SetBackdrop then
            edge:SetPoint("TOPLEFT", tex, "TOPLEFT", -3, 3)
            edge:SetPoint("BOTTOMRIGHT", tex, "BOTTOMRIGHT", 3, -3)
            edge:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12 })
            edge:SetBackdropBorderColor(0.55, 0.5, 0.42, 0.85)
            tex.cqEdge = edge
        end
    end
end
CQ.Edge, CQ.Shade, CQ.StyleBar, CQ.StyleAction, CQ.Pop, CQ.Dress = Edge, Shade, StyleBar, StyleAction, Pop, Dress

------------------------------------------------------------------ message flottant (toast)
local toast = CreateFrame("Frame", nil, UIParent)
toast:SetSize(640, 70)
toast:SetPoint("TOP", UIParent, "TOP", 0, -200)
toast:SetFrameStrata("HIGH")
toast.text = toast:CreateFontString(nil, "OVERLAY")
toast.bg = toast:CreateTexture(nil, "BACKGROUND")   -- fond sombre pour bien le voir
toast.bg:SetPoint("TOPLEFT", -12, 10)
toast.bg:SetPoint("BOTTOMRIGHT", 12, -10)
toast.bg:SetColorTexture(0, 0, 0, 0)
-- allure (24/12) : un bandeau sombre qui s'efface sur les côtés, un trait doré en haut et en bas
local function Band(layer, top, bottom, r, g, b, a)
    for i = 1, 2 do
        local tx = toast:CreateTexture(nil, layer)
        if top then tx:SetPoint("TOP", toast.bg, "TOP", 0, top) end
        if bottom then tx:SetPoint("BOTTOM", toast.bg, "BOTTOM", 0, bottom) end
        if top and not bottom then tx:SetHeight(1) elseif bottom and not top then tx:SetHeight(1) end
        if i == 1 then tx:SetPoint("LEFT", toast.bg, "LEFT", -60, 0) tx:SetPoint("RIGHT", toast.bg, "CENTER")
        else tx:SetPoint("LEFT", toast.bg, "CENTER") tx:SetPoint("RIGHT", toast.bg, "RIGHT", 60, 0) end
        tx:SetColorTexture(1, 1, 1, 1)
        local clear, full = CreateColor and CreateColor(r, g, b, 0), CreateColor and CreateColor(r, g, b, a)
        if not (tx.SetGradient and clear and pcall(tx.SetGradient, tx, "HORIZONTAL", i == 1 and clear or full, i == 1 and full or clear)) then
            tx:SetColorTexture(r, g, b, a * 0.6)
        end
    end
end
Band("BACKGROUND", 0, 0, 0, 0, 0, 0.7)
Band("BORDER", 0, nil, 1, 0.82, 0.2, 0.8)
Band("BORDER", nil, 0, 1, 0.82, 0.2, 0.8)
toast.text:SetFont(STANDARD_TEXT_FONT, 24, "OUTLINE")
toast.text:SetShadowOffset(2, -2)
toast.text:SetShadowColor(0, 0, 0, 0.9)
toast.text:SetPoint("CENTER")
toast.text:SetJustifyH("CENTER")
if toast.text.SetWordWrap then toast.text:SetWordWrap(true) end
toast:Hide()
local toastToken = 0
local TOAST_MAX = 760               -- au-delà, le texte passe à la ligne

-- le cadre prend la taille du texte (avant : 640 de large fixe, un long message en dépassait)
local function FitToast()
    local t = toast.text
    t:SetWidth(0)
    local w = (t.GetUnboundedStringWidth and t:GetUnboundedStringWidth()) or t:GetStringWidth() or 0
    w = math.min(math.max(w, 1) + 4, TOAST_MAX)
    t:SetWidth(w)
    toast:SetSize(w, math.max(t:GetStringHeight() or 0, 24))
end

local function Toast(msg)
    toastToken = toastToken + 1
    local mine = toastToken
    toast.text:SetText(msg)
    pcall(FitToast)
    toast:SetAlpha(1)
    toast:Show()
    if Timer then
        Timer.After(10, function()
            if mine == toastToken then
                if UIFrameFadeOut then UIFrameFadeOut(toast, 1.5, 1, 0) end
                Timer.After(1.6, function() if mine == toastToken then toast:Hide() end end)
            end
        end)
    end
end

------------------------------------------------------------------ cartes et TomTom
local function TomTomOK()
    return CQ.TomTom ~= nil and CQ.TomTom.AddWaypoint ~= nil
end

-- carte, x, y (entre 0 et 1) du joueur ; x, y absents si le jeu ne les donne pas (donjon...)
local function PlayerPos()
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local m = C_Map.GetBestMapForUnit("player")
    if not m then return nil end
    if C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
        if ok and pos and pos.GetXY then
            local x, y = pos:GetXY()
            return m, x, y
        end
    end
    return m
end

-- distance (unités du jeu) entre le joueur et un point de carte ; nil si ce n'est pas le même continent
local function DistanceTo(map, x, y)
    if not (C_Map and C_Map.GetBestMapForUnit and C_Map.GetPlayerMapPosition and C_Map.GetWorldPosFromMapPos
            and CreateVector2D) then return nil end
    local pm = C_Map.GetBestMapForUnit("player")
    local pp = pm and C_Map.GetPlayerMapPosition(pm, "player")
    if not pp then return nil end
    local px, py = pp:GetXY()
    if not px then return nil end
    local ok1, c1, w1 = pcall(C_Map.GetWorldPosFromMapPos, pm, CreateVector2D(px, py))
    local ok2, c2, w2 = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if not (ok1 and ok2 and w1 and w2 and c1 == c2) then return nil end
    local dx, dy = w1.x - w2.x, w1.y - w2.y
    return math.sqrt(dx * dx + dy * dy)
end

-- un autre addon est-il chargé ? (pour ne pas faire en double ce qu'il fait déjà)
local function AddOnLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if not fn then return false end
    local ok, loaded = pcall(fn, name)
    return ok and loaded and true or false
end

------------------------------------------------------------------ événements
-- Chaque module s'abonne avec CQ.On(événement, fonction) ; plusieurs modules peuvent suivre le même
-- événement (dans l'ordre des fichiers). Une erreur dans l'un n'empêche pas les autres.
local ev = CreateFrame("Frame")
local handlers = {}

local function On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        pcall(ev.RegisterEvent, ev, event)       -- événement inconnu de ce client : ignoré
    end
    list[#list + 1] = fn
end

ev:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    local was = auto
    auto = true
    for i = 1, #list do safe(event, list[i], ...) end
    auto = was
end)

------------------------------------------------------------------ tout se déplace à la souris
-- Movable(cadre, clé) : glisser avec le clic gauche le déplace ; sa place est gardée dans
-- ChillQuestDB.pos[clé] et remise à la connexion. alt = true : seulement avec Alt enfoncé (pour un grand
-- cadre posé sur l'écran, comme le fil de messages : sans Alt, il laisse passer les clics).
local movables, altMovables = {}, {}
local pendingStop = {}             -- cadres protégés lâchés pendant un combat : posés à la sortie

-- en combat, le jeu interdit de bouger, dimensionner ou rendre cliquable un cadre protégé (bouton de
-- sort, portrait, ou cadre auquel l'un d'eux est accroché)
local function Locked(frame)
    return InCombatLockdown and InCombatLockdown() and frame.IsProtected and frame:IsProtected() and true or false
end
CQ.Locked = Locked

local function SavedPos(key)
    local db = ChillQuestDB
    return type(db) == "table" and type(db.pos) == "table" and db.pos[key] or nil
end

-- remet le cadre à sa place gardée ; renvoie true s'il en avait une
local function PlaceSaved(frame)
    local p = frame.cqPosKey and SavedPos(frame.cqPosKey)
    if not p then return false end
    frame:ClearAllPoints()
    frame:SetPoint(p.point or "CENTER", UIParent, p.point or "CENTER", p.x or 0, p.y or 0)
    return true
end

--- aimant (31/12) : un cadre lâché près d'un autre de ChillQuest se colle à lui ou s'aligne sur lui
do
    local NEAR, GAP = 14, 4                       -- portée et écart entre deux cadres collés
    -- le rectangle à l'écran : celui du fond (celui de l'horloge descend plus bas qu'elle)
    local function Rect(f)
        local r = f.bg or f
        if not (r.GetLeft and f.GetEffectiveScale) then return end
        local l, rt, t, b = r:GetLeft(), r:GetRight(), r:GetTop(), r:GetBottom()
        if not (l and rt and t and b) then return end
        local s = f:GetEffectiveScale()
        return l * s, rt * s, t * s, b * s
    end
    local function Best(best, d)
        if math.abs(d) <= NEAR and (not best or math.abs(d) < math.abs(best)) then return d end
        return best
    end
    CQ.Snap = function(frame)
        local db = ChillQuestDB
        if type(db) == "table" and db.magnet == false then return end
        local l, r, t, b = Rect(frame)
        if not l then return end
        local dx, dy
        local others = { ChillQuestClock }
        for i = 1, #movables do others[#others + 1] = movables[i] end
        for _, o in ipairs(others) do
            if o ~= frame and o.IsVisible and o:IsVisible() and not o.inClock then
                local ol, orr, ot, ob = Rect(o)
                if ol then
                    if b <= ot + NEAR and t >= ob - NEAR then          -- à la même hauteur : collés côte à côte
                        dx = Best(dx, orr + GAP - l)
                        dx = Best(dx, ol - GAP - r)
                    end
                    if l <= orr + NEAR and r >= ol - NEAR then         -- l'un au-dessus de l'autre
                        dy = Best(dy, ob - GAP - t)
                        dy = Best(dy, ot + GAP - b)
                    end
                    if b <= ot + 4 * NEAR and t >= ob - 4 * NEAR then dy = Best(dy, ot - t) dy = Best(dy, ob - b) end
                    if l <= orr + 4 * NEAR and r >= ol - 4 * NEAR then dx = Best(dx, ol - l) dx = Best(dx, orr - r) end
                end
            end
        end
        if not (dx or dy) then return end
        local p, _, rp, x, y = frame:GetPoint(1)
        if not p then return end
        local s = frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint(p, UIParent, rp or p, (x or 0) + (dx or 0) / s, (y or 0) + (dy or 0) / s)
    end
end

-- lâche le cadre et garde sa place
local function Drop(frame, key)
    frame.cqDragging = nil
    -- combat commencé pendant le glisser : le jeu refuse de lâcher un cadre protégé, on le lâche
    -- à la sortie du combat
    if Locked(frame) then pendingStop[frame] = key return end
    frame:StopMovingOrSizing()
    pcall(CQ.Snap, frame)
    local p, _, _, x, y = frame:GetPoint(1)
    local db = ChillQuestDB
    if p and type(db) == "table" and type(db.pos) == "table" then
        db.pos[key] = { point = p, x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
    end
end

-- « Éléments verrouillés » (réglage)
local function Frozen()
    local db = ChillQuestDB
    return type(db) == "table" and type(db.clock) == "table" and db.clock.locked and true or false
end

local function Start(frame)
    if Locked(frame) then return end
    frame.cqDragging = true
    frame:StartMoving()
end

-- (28/12, « plus simple que des raccourcis clavier ») : une petite ancre au coin ; on la tient, on déplace,
-- on lâche. Alt + glisser marche toujours.
-- own (fenêtres du jeu, MoveFrames.lua) : { down, up, reset, shown } remplacent le déplacement habituel
local function Grip(frame, key, own)
    if not own and frame.cqGrip then return end
    local function Release()
        if own then own.up() return end
        if not frame.cqDragging then return end
        frame.cqDragging = nil
        local stop = frame:GetScript("OnDragStop")
        if stop then stop(frame) elseif key then Drop(frame, key) end
    end
    local function Shown()
        if own then return own.shown() and true or false end
        return not Frozen() and not frame.inClock
    end
    local g = CreateFrame("Button", nil, frame)
    g:SetSize(14, 14)
    g:SetPoint("CENTER", frame, "TOPLEFT", 0, 0)
    if frame.GetFrameLevel then g:SetFrameLevel((frame:GetFrameLevel() or 1) + 10) end
    g.bg = g:CreateTexture(nil, "BACKGROUND")              -- visible même sur un fond clair
    g.bg:SetAllPoints()
    g.bg:SetColorTexture(0.05, 0.05, 0.08, 0.85)
    g.dot = g:CreateTexture(nil, "OVERLAY")
    g.dot:SetAllPoints()
    g.dot:SetTexture("Interface\\CURSOR\\UI-Cursor-Move")
    g:SetAlpha(0.8)
    g:SetScript("OnMouseDown", function(_, button)
        if button == "RightButton" then
            if own and own.reset then own.reset() end
        elseif Shown() then
            if own then own.down() else Start(frame) end
        end
    end)
    g:SetScript("OnMouseUp", Release)
    g:SetScript("OnEnter", function(self)
        self:SetAlpha(1)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Frozen() and T("Éléments verrouillés (voir les options)", "Elements locked (see options)")
            or T("Maintiens le clic pour déplacer", "Hold the click to move"), 1, 0.82, 0)
        if own and own.reset then
            GameTooltip:AddLine(T("Clic droit : place d'origine", "Right-click: original place"), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    g:SetScript("OnLeave", function(self) self:SetAlpha(0.8) if GameTooltip then GameTooltip:Hide() end end)
    g:SetShown(Shown())
    if frame.HookScript then
        frame:HookScript("OnShow", function() g:SetShown(Shown()) end)
        frame:HookScript("OnHide", Release)
    end
    if not own then frame.cqGrip = g end
    return g
end

local function Movable(frame, key, alt)
    frame.cqPosKey = key
    local p, rel, rp, x, y = frame:GetPoint(1)
    if p then frame.cqHome = { p, rel or UIParent, rp or p, x or 0, y or 0 } end
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:RegisterForDrag("LeftButton")
    -- un bouton qu'on clique (le verre d'eau du mage...) garde toujours la souris : Alt sert seulement à le
    -- déplacer (vu le 22/12 : après avoir relâché Alt une fois, le bouton ne répondait plus du tout)
    local clickable = alt and frame.GetObjectType and frame:GetObjectType() == "Button"
    if alt and not clickable then altMovables[#altMovables + 1] = frame else frame:EnableMouse(true) end
    if not frame:GetScript("OnDragStart") then
        frame:SetScript("OnDragStart", function(self)
            if clickable and not (IsAltKeyDown and IsAltKeyDown()) then return end
            -- « Éléments verrouillés » : les cadres posés sur l'écran ne bougent plus (les fenêtres, si)
            if alt and Frozen() then return end
            Start(self)
        end)
    end
    if not frame:GetScript("OnDragStop") then
        frame:SetScript("OnDragStop", function(self) Drop(self, key) end)
    end
    -- caché pendant qu'on le déplace : le jeu n'enverrait jamais le « lâcher »
    if frame.HookScript then
        frame:HookScript("OnHide", function(self) if self.cqDragging then Drop(self, key) end end)
    end
    if alt then Grip(frame, key) end
    movables[#movables + 1] = frame
end

-- Alt enfoncé : les grands cadres « Alt + glisser » prennent la souris le temps de les déplacer
On("MODIFIER_STATE_CHANGED", function(key, down)
    if key ~= "LALT" and key ~= "RALT" then return end
    for i = 1, #altMovables do
        local f = altMovables[i]
        if down ~= 1 and f.cqDragging then Drop(f, f.cqPosKey) end
        if not Locked(f) then f:EnableMouse(down == 1) end
    end
end)
-- sortie du combat : on finit ce que le combat a bloqué
On("PLAYER_REGEN_ENABLED", function()
    for f, key in pairs(pendingStop) do
        pendingStop[f] = nil
        f:StopMovingOrSizing()
        local p, _, _, x, y = f:GetPoint(1)
        local db = ChillQuestDB
        if p and type(db) == "table" and type(db.pos) == "table" then
            db.pos[key] = { point = p, x = math.floor((x or 0) + 0.5), y = math.floor((y or 0) + 0.5) }
        end
    end
    local alt = IsAltKeyDown and IsAltKeyDown() and true or false
    for i = 1, #altMovables do altMovables[i]:EnableMouse(alt) end
end)
Movable(feed, "feed", true)                                 -- fil de messages : Alt + glisser
Movable(toast, "toast", true)
-- le cadre colle au texte : l'ancre va au coin du bandeau, pas sur la première lettre (vu le 29/12)
if toast.cqGrip then
    toast.cqGrip:ClearAllPoints()
    toast.cqGrip:SetPoint("CENTER", toast, "TOPLEFT", -14, 10)
end
Pop(toast)                               -- grand message flottant : Alt + glisser

------------------------------------------------------------------ sauvegarde et connexion
-- Chaque module garde sa propre variable DB : elle est remplie à la connexion, quand le jeu a chargé
-- la sauvegarde (ChillQuestDB).
local dbUsers = {}
local function UseDB(fn) dbUsers[#dbUsers + 1] = fn end
UseDB(function(db) CQ.WinBackLoad(db) end)

-- Réglages propres à un personnage (suggestion du 20/12) : coché pour ce personnage, ses réglages sont
-- gardés à part (ChillQuestCharDB, sauvegarde par personnage). À la connexion ils remplacent ceux du
-- compte dans la même table DB (les modules n'y voient rien), et à la déconnexion les réglages du compte
-- reprennent leur place. Ce qui sert à tous les personnages reste commun : liste de courses, « sert à
-- fabriquer », inventaire des personnages, erreurs Lua, langue, bilans.
local SHARED = { shop = true, usedin = true, alts = true, bugs = true, ah = true }
local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local o = {}
    for k, w in pairs(v) do o[k] = DeepCopy(w) end
    return o
end
local accountStash
local function CharDB()
    if type(ChillQuestCharDB) ~= "table" then ChillQuestCharDB = {} end
    return ChillQuestCharDB
end
local function UseCharSettings(DB)
    local C = CharDB()
    if not C.own then return end
    accountStash = {}
    local saved = type(C.settings) == "table" and C.settings or nil
    for k in pairs(defaults) do
        if not SHARED[k] then
            accountStash[k] = DB[k]
            if saved and saved[k] ~= nil then DB[k] = saved[k] else DB[k] = DeepCopy(DB[k]) end
        end
    end
end
local function PutBackAccountSettings()
    local DB = ChillQuestDB
    local C = CharDB()
    if not (accountStash and type(DB) == "table") then return end
    C.settings = {}
    for k, v in pairs(accountStash) do
        C.settings[k] = DB[k]
        DB[k] = v
    end
    accountStash = nil
end
CQ.OwnSettings = function() return CharDB().own == true end
CQ.SetOwnSettings = function(v) CharDB().own = v and true or false end
-- toujours le premier abonné à PLAYER_LOGIN (ce fichier est chargé en premier) : les modules
-- trouvent la sauvegarde prête et la langue choisie
On("PLAYER_LOGIN", function()
    local old = type(ChillQuestDB) == "table" and next(ChillQuestDB) ~= nil
    if type(ChillQuestDB) ~= "table" then ChillQuestDB = {} end
    local DB = ChillQuestDB
    -- sauvegarde d'avant la version bilingue : le joueur avait l'addon en français, on le garde
    if old and not DB.dataVersion and DB.lang == nil then DB.lang = "fr" end
    CQ.freshInstall = not old              -- tout premier lancement : la fenêtre d'accueil (Options.lua)
    DB.dataVersion = DATA_VERSION
    -- ancien réglage de la flèche (la flèche TomTom déplacée, avant la flèche au sol) : on repart des
    -- valeurs par défaut, en gardant seulement le choix marche/arrêt
    if type(DB.arrowFeet) == "table" and DB.arrowFeet.v ~= 2 then
        DB.arrowFeet = { on = DB.arrowFeet.on and true or false, y = -62, size = 46, v = 2 }
    end
    merge(DB, defaults)
    UseCharSettings(DB)
    merge(DB, defaults)
    -- enregistré ici, après les modules : leurs PLAYER_LOGOUT passent avant que le compte reprenne ses réglages
    On("PLAYER_LOGOUT", PutBackAccountSettings)
    CQ.db = DB
    for i = 1, #dbUsers do dbUsers[i](DB) end
    SetLang(DB.lang)
    for i = 1, #movables do PlaceSaved(movables[i]) end
end)

------------------------------------------------------------------ ce que les autres fichiers utilisent
CQ.T, CQ.SetL, CQ.OnLanguage, CQ.SetLang, CQ.ClientLang = T, SetL, OnLanguage, SetLang, ClientLang
-- une valeur que l'addon peut lire et comparer (le jeu peut en rendre certaines « secrètes » en combat)
function CQ.Plain(v)
    if issecretvalue and issecretvalue(v) then return false end
    if canaccessvalue and not canaccessvalue(v) then return false end
    return true
end
CQ.Lang = function() return LANG end
CQ.LANGS, CQ.LANG_NAMES = LANGS, LANG_NAMES
CQ.defaults, CQ.Print, CQ.safe, CQ.Toast, CQ.ToastFrame = defaults, Print, safe, Toast, toast
-- un rappel utile qui arrive tout seul : à l'écran si le tchat est silencieux, sinon dans le tchat
do
    local lines, lineAt = nil, -10
    CQ.Notify = function(msg)
        if auto and not (type(ChillQuestDB) == "table" and ChillQuestDB.quietChat == false) then
            lines = (GetTime() - lineAt < 1 and lines) and (lines .. "\n" .. msg) or msg     -- plusieurs d'un coup
            lineAt = GetTime()
            Toast(lines)
        else
            Print(msg)
        end
    end
end
CQ.FmtDur, CQ.TrendText, CQ.Tip, CQ.TipHide, CQ.Money = FmtDur, TrendText, Tip, TipHide, Money
CQ.SavePos, CQ.ApplyPos, CQ.MakeButton, CQ.Skin, CQ.Discreet = SavePos, ApplyPos, MakeButton, Skin, Discreet
CQ.TomTomOK, CQ.PlayerPos, CQ.DistanceTo = TomTomOK, PlayerPos, DistanceTo
CQ.On, CQ.UseDB, CQ.AddOnLoaded = On, UseDB, AddOnLoaded
CQ.Grip, CQ.Movable, CQ.PlaceSaved, CQ.ApplyLanguage = Grip, Movable, PlaceSaved, ApplyLanguage
-- « Positions par défaut » : oublie les places gardées et remet chaque cadre à sa place d'origine
CQ.ResetMovables = function()
    if type(ChillQuestDB) == "table" then ChillQuestDB.pos = {} end
    for i = 1, #movables do
        local f = movables[i]
        if f.cqHome then
            f:ClearAllPoints()
            f:SetPoint((unpack or table.unpack)(f.cqHome))
        end
    end
end
