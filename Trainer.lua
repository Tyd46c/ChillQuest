-- ChillQuest - sorts à apprendre chez le maître de classe.
-- Le jeu ne donne la liste des sorts du maître que fenêtre ouverte : on la mémorise à chaque visite
-- (nom, niveau requis, état), puis on rappelle ceux qui sont apprenables au passage de niveau, à la
-- connexion, ou avec /chill sorts. Boutons sous l'horloge : livre (sorts à apprendre), barres (sorts à
-- corriger sur les barres d'action, voir Bars.lua), sablier (prochain lot de sorts).
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, Toast, On = CQ.T, CQ.Print, CQ.safe, CQ.Toast, CQ.On
local Tip, TipHide, MakeButton = CQ.Tip, CQ.TipHide, CQ.MakeButton
local clock, reloadBtn = CQ.clock, CQ.reloadBtn         -- (Session.lua est chargé avant ce fichier)
local DB
CQ.UseDB(function(db) DB = db end)

local function CharKey()
    return (UnitName("player") or "?") .. "-" .. ((GetRealmName and GetRealmName()) or "?")
end

local function CoinText(c)
    if not c or c <= 0 then return T("gratuit", "free") end
    -- icônes de pièces (comme dans le sac) ; on n'affiche que les unités non nulles
    local g, s, cu = math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100
    local t = {}
    if g > 0 then t[#t + 1] = g .. "|TInterface\\MoneyFrame\\UI-GoldIcon:14:14:2:0|t" end
    if s > 0 then t[#t + 1] = s .. "|TInterface\\MoneyFrame\\UI-SilverIcon:14:14:2:0|t" end
    if cu > 0 or #t == 0 then t[#t + 1] = cu .. "|TInterface\\MoneyFrame\\UI-CopperIcon:14:14:2:0|t" end
    return table.concat(t, " ")
end

local trainerOpen = false    -- vrai entre TRAINER_SHOW et TRAINER_CLOSED
local trainerIgnoreUntil = 0 -- nos propres changements de filtres déclenchent TRAINER_UPDATE : on les ignore
local TRAINER_TYPES = { "available", "unavailable", "used" }
local TRAINER_STATES = { available = true, unavailable = true, used = true, header = true }

local function ClassKey()
    local _, token = UnitClass("player")
    return token or "?"
end

-- rang lisible (« Rang 2 ») ; le client Forever renvoie parfois un numéro d'icône à la place : on l'ignore
local function CleanRank(r)
    if type(r) ~= "string" or r:match("^%d+$") or r == "available" or r == "unavailable" or r == "used" then
        return ""
    end
    return r
end

-- clé d'un sort dans la sauvegarde : nom + rang, ou nom + niveau quand le rang est inconnu (sinon les rangs
-- s'écraseraient). « niv » fait partie de la clé enregistrée : ne pas le traduire.
local function SpellKey(e)
    local r = CleanRank(e.r)
    return e.n .. "|" .. (r ~= "" and r or ("niv" .. tostring(e.l or 0)))
end

local function SpellLabel(e) return e.n .. (((e.r or "") ~= "") and (" " .. e.r) or "") end

-- maître de métier (cuisine, secourisme...) : ses recettes ne sont pas des sorts de classe
local function IsProfessionTrainer()
    if IsTradeskillTrainer then
        local ok, r = pcall(IsTradeskillTrainer)
        if ok and r then return true end
    end
    return false
end

-- catalogue de la classe : tous les sorts vus chez les maîtres, cumulés (sert à tous les personnages de la classe)
local function MergeClassCatalog(list)
    DB.classSpells = DB.classSpells or {}
    local cat = DB.classSpells[ClassKey()] or {}
    DB.classSpells[ClassKey()] = cat
    for _, e in ipairs(list) do
        cat[SpellKey(e)] = { n = e.n, r = CleanRank(e.r), l = e.l, c = e.c }
    end
end

-- fiche du personnage (niveau, classe) gardée dans la sauvegarde : utile pour comprendre un souci à distance
local function RememberChar(level)
    if not DB then return end
    DB.chars = DB.chars or {}
    local _, token = UnitClass("player")
    DB.chars[CharKey()] = { lvl = level or UnitLevel("player") or 0, class = token or "?", t = time() }
end

-- ménage des données enregistrées par les versions précédentes : recettes de métier (niveau 0) mélangées
-- aux sorts de classe, et numéros d'icône pris pour des rangs
local function CleanTrainerData()
    for class, cat in pairs(DB.classSpells or {}) do
        local clean = {}
        for _, e in pairs(cat) do
            if type(e) == "table" and e.n and (e.l or 0) > 0 then
                e.r = CleanRank(e.r)
                clean[SpellKey(e)] = e
            end
        end
        DB.classSpells[class] = clean
    end
    for char, rec in pairs(DB.trainer or {}) do
        local list = type(rec) == "table" and rec.list or {}
        local keep = {}
        for _, e in ipairs(list) do
            if (e.l or 0) > 0 then e.r = CleanRank(e.r) keep[#keep + 1] = e end
        end
        if #list > 0 and #keep == 0 then
            DB.trainer[char] = nil          -- c'était la liste d'un maître de métier : on l'oublie
        elseif type(rec) == "table" then
            rec.list = keep
        end
    end
end

local savedFilters                -- filtres du joueur à remettre après notre lecture complète
local ReadTrainer

-- On coche un instant tous les filtres du maître (disponibles, trop haut niveau, déjà appris) pour tout
-- lire, puis on remet les filtres du joueur. Le jeu ne remplit la liste qu'un peu APRÈS le changement de
-- filtre (vu sur Forever le 19/12 : seuls les sorts « disponibles » étaient lus, donc aucun prochain sort) :
-- on attend un instant avant de lire.
local function ScanTrainer()
    if not DB or not GetNumTrainerServices or not GetTrainerServiceInfo then return end
    if not trainerOpen then return end            -- fenêtre fermée : les données du jeu ne veulent plus rien dire
    if IsProfessionTrainer() then return end      -- maître de métier : on ne touche pas aux sorts de classe
    if savedFilters then return end               -- lecture déjà en route
    local changed = false
    if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
        local saved = {}
        for _, ty in ipairs(TRAINER_TYPES) do
            local okGet, on = pcall(GetTrainerServiceTypeFilter, ty)
            saved[ty] = (okGet and on) and true or false
            if not saved[ty] and pcall(SetTrainerServiceTypeFilter, ty, 1) then changed = true end
        end
        if changed then savedFilters = saved end
    end
    if changed then
        trainerIgnoreUntil = GetTime() + 0.6
        C_Timer.After(0.5, function() safe("maitre", ReadTrainer) end)
    else
        ReadTrainer()
    end
end

ReadTrainer = function()
    if not (DB and trainerOpen) then savedFilters = nil return end
    local saved = savedFilters
    local n = GetNumTrainerServices() or 0
    local list = {}
    for i = 1, n do
        local name, sub, cat = GetTrainerServiceInfo(i)
        -- selon le client, l'état (available/unavailable/used/header) est en 2e ou 3e position
        if TRAINER_STATES[sub or ""] then sub, cat = cat, sub end
        if name and cat ~= "header" then
            local lvl = GetTrainerServiceLevelReq and GetTrainerServiceLevelReq(i) or 0
            local cost = GetTrainerServiceCost and GetTrainerServiceCost(i) or 0
            list[#list + 1] = { n = name, r = CleanRank(sub), l = lvl or 0, c = cost or 0, s = cat or "" }
        end
    end
    if saved then
        for _, ty in ipairs(TRAINER_TYPES) do
            if not saved[ty] then pcall(SetTrainerServiceTypeFilter, ty, 0) end
        end
        trainerIgnoreUntil = GetTime() + 0.5
        savedFilters = nil
    end
    -- liste vide pendant que la fenêtre est ouverte = plus rien à apprendre : on l'enregistre, sinon des
    -- sorts déjà appris resteraient affichés sur le bouton
    DB.trainer = DB.trainer or {}
    local first = DB.trainer[CharKey()] == nil
    DB.trainer[CharKey()] = { t = time(), list = list, lvl = UnitLevel("player") or 0 }
    RememberChar()
    MergeClassCatalog(list)
    -- aucun sort de plus haut niveau vu : la liste du maître était filtrée ; on dit comment la montrer
    -- « plus tard » : niveau requis au-dessus du nôtre, ou état « indisponible » donné par le jeu (sur Forever
    -- le niveau requis d'un sort indisponible peut manquer)
    local lvl, later = UnitLevel("player") or 1, false
    local diag = { t = time(), n = n, lvl = lvl, filters = {}, states = {} }
    for _, ty in ipairs(TRAINER_TYPES) do
        local okGet, on = pcall(GetTrainerServiceTypeFilter or function() end, ty)
        diag.filters[ty] = okGet and tostring(on) or "?"
    end
    for _, e in ipairs(list) do
        diag.states[e.s] = (diag.states[e.s] or 0) + 1
        if (e.l or 0) > lvl or e.s == "unavailable" then later = true end
    end
    DB.trainerDiag = diag                                  -- relevé pour comprendre un message « que les sorts de maintenant »
    if lvl < 60 and not later then
        Print("|cffff9900" .. T("Je n'ai vu que les sorts que tu peux apprendre maintenant.",
            "I only saw the spells you can learn now.") .. "|r "
            .. T("Pour que je connaisse aussi les prochains : dans la fenêtre du maître, ouvre le menu des filtres et coche aussi les sorts « indisponibles ».",
                 "So I also know the next ones: in the trainer window, open the filter menu and also tick the \"unavailable\" spells."))
    elseif first then
        Print("|cff55ff55" .. T("C'est noté : je connais maintenant les sorts de ton maître, y compris les prochains.",
            "Got it: I now know your trainer's spells, including the next ones.") .. "|r")
    end
end

-- un sort vient d'être appris (chez le maître ou ailleurs) : on le retire de la liste sans attendre la
-- prochaine visite (sinon le livre continuait à le compter)
local function MarkLearned(name)
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    if not (rec and type(name) == "string" and name ~= "") then return end
    local lvl, best = UnitLevel("player") or 1, nil
    for _, e in ipairs(rec.list) do
        if e.n == name and e.s ~= "used" and (e.l or 0) <= lvl and (not best or (e.l or 0) < (best.l or 0)) then
            best = e
        end
    end
    if best then best.s = "used" end
end

-- sorts déjà connus mais encore comptés (appris avant la 1.3.2, ou sans que le jeu le signale) : pour un
-- sort à un seul rang (ex. Invocation d'une jade de mana), le connaître par son nom suffit. Un sort à
-- plusieurs rangs (Trait de feu) ne peut pas être tranché ainsi : la prochaine visite au maître le fera.
local function KnownByName(name)
    if C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok then return info ~= nil end
    end
    if GetSpellInfo then
        local ok, n = pcall(GetSpellInfo, name)
        if ok then return n ~= nil end
    end
    return false
end

local function CleanKnown()
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    if not rec then return end
    local ranks = {}
    for _, e in pairs(DB.classSpells and DB.classSpells[ClassKey()] or {}) do ranks[e.n] = (ranks[e.n] or 0) + 1 end
    for _, e in ipairs(rec.list) do ranks[e.n] = math.max(ranks[e.n] or 0, 1) end
    for _, e in ipairs(rec.list) do
        -- (un rang écrit, « Rang 2 », dit qu'il y en a d'autres : on ne tranche pas)
        if e.s ~= "used" and ranks[e.n] == 1 and (e.r or "") == "" and KnownByName(e.n) then e.s = "used" end
    end
end

-- tri par niveau, puis par nom
local function ByLevelName(a, b)
    if a.l ~= b.l then return a.l < b.l end
    return a.n < b.n
end

-- prochains sorts (niveau supérieur au niveau actuel), d'après la liste du personnage, sinon le catalogue de la classe
local function UpcomingSpells(max)
    -- la liste de la dernière visite ET le catalogue de la classe (sorts vus par tous tes personnages de
    -- cette classe) : avant, une liste filtrée sur les seuls sorts disponibles cachait tous les prochains
    local lvl = UnitLevel("player") or 1
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    local out, seen = {}, {}
    for _, e in ipairs(rec and rec.list or {}) do
        seen[SpellKey(e)] = true
        if (e.l or 0) > lvl and e.s ~= "used" then out[#out + 1] = e end
    end
    for _, e in pairs(DB and DB.classSpells and DB.classSpells[ClassKey()] or {}) do
        if not seen[SpellKey(e)] and (e.l or 0) > lvl then out[#out + 1] = e end
    end
    table.sort(out, ByLevelName)
    while max and #out > max do table.remove(out) end
    return out
end

local function Learnable()
    local rec = DB and DB.trainer and DB.trainer[CharKey()]
    if not rec then return nil end
    local lvl = UnitLevel("player") or 1
    local out = {}
    for _, e in ipairs(rec.list) do
        -- tout ce qui n'est pas déjà appris et dont le niveau requis est atteint (le jeu ne donne pas toujours
        -- le même texte d'état selon la version du client)
        local used = (e.s == "used" or e.r == "used")
        if type(e.r) ~= "string" or e.r == "available" or e.r == "unavailable" or e.r == "used" then e.r = "" end  -- anciennes données / numéro d'icône
        -- « indisponible » alors que le niveau est atteint : il manque le rang d'avant, donné par un talent
        -- que le personnage n'a pas (vu le 19/12 : Explosion pyrotechnique chez un mage givre) : pas à apprendre
        -- (seulement si son niveau était déjà atteint à la visite : sinon il devient disponible en montant)
        local locked = e.s == "unavailable" and (e.l or 0) <= (rec.lvl or 0)
        if not used and not locked and (not e.l or e.l <= lvl) then
            out[#out + 1] = e
        end
    end
    return out, rec
end

local function VisitTrainer() return "|cffffd100" .. T("Va voir ton maître de classe", "Visit your class trainer") .. "|r" end

local function PlaySoundOk(id)
    if DB.sound and PlaySound and id then PlaySound(id) end
end

local function PrintUpcoming(max)
    local up = UpcomingSpells(max)
    if #up == 0 then return end
    Print("|cffffd100" .. T("Prochains sorts :", "Next spells:") .. "|r")
    for _, e in ipairs(up) do
        Print(string.format(T("  niv %d : %s |cff999999(%s)|r", "  lvl %d: %s |cff999999(%s)|r"), e.l, SpellLabel(e), CoinText(e.c)))
    end
end

-- tout le catalogue de la classe, par niveau, avec l'état pour ce personnage
local function PrintClassCatalog()
    local cat = DB.classSpells and DB.classSpells[ClassKey()]
    if not cat or not next(cat) then
        Print("|cffff9900" .. T("Catalogue vide :", "Catalog empty:") .. "|r |cffffd100"
            .. T("va voir ton maître de classe", "visit your class trainer") .. "|r "
            .. T("et ouvre sa liste de sorts, je les retiendrai tous.", "and open the spell list, I will remember them all."))
        Toast("|cffff9900" .. T("Catalogue de sorts vide", "Spell catalog empty") .. "|r\n" .. VisitTrainer())
        return
    end
    local state = {}
    local rec = DB.trainer and DB.trainer[CharKey()]
    for _, e in ipairs(rec and rec.list or {}) do state[SpellKey(e)] = e.s end
    local all = {}
    for _, e in pairs(cat) do all[#all + 1] = e end
    table.sort(all, ByLevelName)
    local lvl = UnitLevel("player") or 1
    -- on range chaque sort dans un groupe, puis on affiche une ligne par niveau (et pas une ligne par sort)
    local now, later, unknown, learned = {}, {}, {}, 0
    for _, e in ipairs(all) do
        local s = state[SpellKey(e)]
        if s == "used" then learned = learned + 1
        elseif (e.l or 0) > lvl then later[#later + 1] = e
        elseif s == "unavailable" and (e.l or 0) <= (rec and rec.lvl or 0) then -- talent manquant
        elseif s then now[#now + 1] = e
        else unknown[#unknown + 1] = e end
    end
    local function byLevel(list, maxGroups)
        local groups, order = {}, {}
        for _, e in ipairs(list) do
            local l = e.l or 0
            if not groups[l] then groups[l] = { names = {}, cost = 0 } order[#order + 1] = l end
            groups[l].names[#groups[l].names + 1] = SpellLabel(e)
            groups[l].cost = groups[l].cost + (e.c or 0)
        end
        for i, l in ipairs(order) do
            if maxGroups and i > maxGroups then
                local rest = 0
                for j = i, #order do rest = rest + #groups[order[j]].names end
                Print(string.format(T("    |cff999999... et %d autre(s) sort(s) jusqu'au niveau %d|r",
                    "    |cff999999... and %d more spell(s) up to level %d|r"), rest, order[#order]))
                break
            end
            local g = groups[l]
            Print(string.format(T("  |cffffd100niv %d|r : %s |cff999999(%s)|r", "  |cffffd100lvl %d|r: %s |cff999999(%s)|r"),
                l, table.concat(g.names, ", "), CoinText(g.cost)))
        end
    end
    Print(string.format(T("|cffffd100Sorts de ta classe :|r %d connus de ChillQuest - |cff999999%d appris|r, |cff55ff55%d à apprendre|r, %d plus tard",
        "|cffffd100Your class spells:|r %d known to ChillQuest - |cff999999%d learned|r, |cff55ff55%d to learn|r, %d later"),
        #all, learned, #now, #later))
    if #now > 0 then
        Print("|cff55ff55" .. T("À apprendre maintenant :", "Learn now:") .. "|r")
        byLevel(now)
    end
    if #later > 0 then
        Print("|cffaaaaaa" .. T("Plus tard :", "Later:") .. "|r")
        byLevel(later, 8)
    end
    if #unknown > 0 then
        local names = {}
        for _, e in ipairs(unknown) do names[#names + 1] = SpellLabel(e) end
        Print("|cffaaaaaa" .. T("Pas encore vérifiés avec ce personnage", "Not checked yet with this character") .. "|r "
            .. T("(va voir ton maître) : ", "(visit your trainer): ") .. table.concat(names, ", "))
    end
end

local function PrintLearnable(quietIfNone, withToast)
    local out, rec = Learnable()
    if not out then
        if not quietIfNone then
            Print("|cffff9900" .. T("Je ne connais pas encore les sorts de ton maître :", "I don't know your trainer's spells yet:")
                .. "|r |cffffd100" .. T("va le voir une fois", "visit them once") .. "|r"
                .. T(", je les mémoriserai.", ", I will remember them."))
            Toast("|cffff9900" .. T("Sorts du maître inconnus", "Trainer spells unknown") .. "|r\n" .. VisitTrainer())
            PrintUpcoming(5)         -- d'après le catalogue de la classe (autres personnages)
        end
        return
    end
    if #out == 0 then
        if not quietIfNone then
            Print(string.format(T("Aucun sort à apprendre d'après ta dernière visite chez ton maître (%s).",
                "No spell to learn since your last visit to your trainer (%s)."), date(T("%d/%m", "%b %d"), rec.t)))
            PrintUpcoming(5)
        end
        return
    end
    local head = string.format(T("Tu as %d sort(s) à apprendre auprès de ton maître :", "You have %d spell(s) to learn from your trainer:"), #out)
    Print("|cffffd100" .. head .. "|r")
    local total = 0
    for _, e in ipairs(out) do
        total = total + (e.c or 0)
        Print(string.format(T("  - %s |cff999999(niv %s, %s)|r", "  - %s |cff999999(lvl %s, %s)|r"), SpellLabel(e),
            tostring(e.l or "?"), CoinText(e.c)))
    end
    Print("  |cffffd100" .. T("Total : ", "Total: ") .. CoinText(total) .. "|r")
    local have = GetMoney() or 0
    if have >= total then
        Print("  |cff55ff55" .. T("Tu as assez d'argent pour tout acheter.", "You have enough money to buy everything.") .. "|r")
    else
        Print("  |cffff5555" .. T("Il te manque ", "You are missing ") .. CoinText(total - have) .. "|r |cff999999"
            .. string.format(T("(tu as %s)", "(you have %s)"), CoinText(have)) .. "|r")
    end
    if not quietIfNone then PrintUpcoming(5) end
    if withToast then Toast(head .. "\n" .. VisitTrainer()) end
    PlaySoundOk(SOUNDKIT and SOUNDKIT.IG_QUEST_LIST_COMPLETE)
end

------------------------------------------------------------------ bouton « livre » : sorts à apprendre
-- visible seulement s'il y a des sorts à apprendre, avec leur nombre. Survol = liste + prix + total ;
-- clic = même liste dans le tchat.
local sortsBtn = MakeButton(clock, nil, nil, 40, 0.55, 0.4, 0.1)
sortsBtn:SetHeight(18)
sortsBtn:SetPoint("TOPLEFT", reloadBtn, "BOTTOMLEFT", 0, -3)   -- 2e rangée, pour ne pas chevaucher le bouton Idée
sortsBtn.icon = sortsBtn:CreateTexture(nil, "ARTWORK")
sortsBtn.icon:SetSize(13, 13)
sortsBtn.icon:SetPoint("LEFT", 3, 0)
sortsBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
sortsBtn.txt:ClearAllPoints()
sortsBtn.txt:SetPoint("RIGHT", -4, 0)
sortsBtn:Hide()

local wasAffordable   -- nil = pas encore évalué (pas de « ding » à la connexion)
local shownCount     -- nombre déjà affiché sur le bouton
local function TrainerUiOff() return DB and DB.trainerUi and DB.trainerUi.on == false end
local function RefreshSortsBtn()
    if TrainerUiOff() then sortsBtn:Hide() wasAffordable = nil return end
    local out = DB and Learnable()
    if DB and not out and (UnitLevel("player") or 1) >= 2 then
        -- jamais allé chez le maître avec ce personnage : un « ? » pour le dire (survol = explication)
        if shownCount ~= "?" then shownCount = "?" sortsBtn.txt:SetText("?") end
        sortsBtn:Show()
        wasAffordable = nil
        return
    end
    if out and #out > 0 then
        if shownCount ~= #out then
            shownCount = #out
            sortsBtn.txt:SetText(#out)
        end
        sortsBtn:Show()
        local total = 0
        for _, e in ipairs(out) do total = total + (e.c or 0) end
        local ok = (GetMoney() or 0) >= total
        if ok and wasAffordable == false then      -- on vient de passer le cap : « ding »
            Print("|cff55ff55" .. string.format(T("Tu as maintenant assez d'argent pour tes %d sort(s) !",
                "You now have enough money for your %d spell(s)!"), #out) .. "|r")
            Toast(T("Tu as assez d'argent", "You have enough money") .. "\n" .. VisitTrainer())
            if SOUNDKIT then
                PlaySoundOk(SOUNDKIT.LEVELUP or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.UI_70_ARTIFACT_FORGE_TRAIT_RANKUP)
            end
        end
        wasAffordable = ok
    else
        sortsBtn:Hide()
        wasAffordable = nil
    end
end

sortsBtn:SetScript("OnClick", function() safe("sorts", PrintLearnable, false, false) end)
sortsBtn:SetScript("OnEnter", function(self)
    local out = Learnable()
    Tip(self, T("Sorts à apprendre chez ton maître", "Spells to learn from your trainer"), 1, 0.82, 0)
    if not out then
        GameTooltip:AddLine(T("Première fois : va voir ton maître de classe et ouvre sa liste de sorts.",
            "First time: visit your class trainer and open the spell list."), 1, 1, 1, true)
        GameTooltip:AddLine(T("Je retiendrai les sorts à apprendre maintenant et les prochains, avec leur prix.",
            "I will remember the spells to learn now and the next ones, with their price."), 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
        return
    end
    local total = 0
    for _, e in ipairs(out or {}) do
        total = total + (e.c or 0)
        GameTooltip:AddDoubleLine(SpellLabel(e), CoinText(e.c), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddDoubleLine("Total", CoinText(total), 1, 0.82, 0, 1, 1, 1)
    local have = GetMoney() or 0
    if have >= total then
        GameTooltip:AddLine(T("Tu as assez d'argent", "You have enough money"), 0.3, 1, 0.3)
    else
        GameTooltip:AddDoubleLine(T("Il te manque", "You are missing"), CoinText(total - have), 1, 0.3, 0.3, 1, 0.3, 0.3)
    end
    local up = UpcomingSpells(3)
    if #up > 0 then
        GameTooltip:AddLine(T("Prochains sorts :", "Next spells:"), 1, 0.82, 0)
        for _, e in ipairs(up) do
            GameTooltip:AddDoubleLine(string.format(T("niv %d : %s", "lvl %d: %s"), e.l, e.n), CoinText(e.c), 0.8, 0.8, 0.8, 0.8, 0.8, 0.8)
        end
    end
    GameTooltip:AddLine(T("Clic : afficher dans le tchat", "Click: show in chat"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
sortsBtn:SetScript("OnLeave", TipHide)

------------------------------------------------------------------ bouton « barres »
-- sorts d'un rang trop faible sur les barres, ou nouveaux sorts absents des barres (Bars.lua).
-- Caché s'il n'y a rien. Clic : la liste ; Maj + clic : mettre les rangs à jour ; clic droit : « vus ».
local barsBtn = MakeButton(clock, nil, nil, 40, 0.7, 0.2, 0.2)
barsBtn:SetHeight(18)
barsBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
barsBtn.icon = barsBtn:CreateTexture(nil, "ARTWORK")
barsBtn.icon:SetSize(13, 13)
barsBtn.icon:SetPoint("LEFT", 3, 0)
barsBtn.icon:SetTexture("Interface\\Icons\\Ability_Marksmanship")
barsBtn.txt:ClearAllPoints()
barsBtn.txt:SetPoint("RIGHT", -4, 0)
barsBtn:Hide()

local function BarIssues()
    if not CQ.BarIssues then return {}, {} end
    return CQ.BarIssues()
end

------------------------------------------------------------------ bouton « sablier » : prochain lot de sorts
-- niveau du prochain lot et son coût, pour économiser à l'avance
local hourBtn = MakeButton(clock, nil, nil, 48, 0.25, 0.35, 0.55)
hourBtn:SetHeight(18)
hourBtn.icon = hourBtn:CreateTexture(nil, "ARTWORK")
hourBtn.icon:SetSize(13, 13)
hourBtn.icon:SetPoint("LEFT", 3, 0)
hourBtn.icon:SetTexture("Interface\\Icons\\INV_Misc_PocketWatch_01")
hourBtn.txt:ClearAllPoints()
hourBtn.txt:SetPoint("RIGHT", -4, 0)
hourBtn:Hide()

-- prochains sorts regroupés par niveau : { {l=, spells={...}, cost=}, ... }
local function UpcomingGroups(maxGroups)
    local groups, byL = {}, {}
    for _, e in ipairs(UpcomingSpells()) do
        local g = byL[e.l]
        if not g then
            if maxGroups and #groups >= maxGroups then break end
            g = { l = e.l, spells = {}, cost = 0 }
            byL[e.l] = g
            groups[#groups + 1] = g
        end
        g.spells[#g.spells + 1] = e
        g.cost = g.cost + (e.c or 0)
    end
    return groups
end

local function PrintNextSpells()
    local groups = UpcomingGroups(5)
    if #groups == 0 then
        Print(T("Aucun prochain sort connu.", "No upcoming spell known.") .. " " .. VisitTrainer() .. " "
            .. T("pour que je lise sa liste.", "so I can read the list."))
        return
    end
    local have, cumul = GetMoney() or 0, 0
    Print("|cffffd100" .. T("Prochains sorts et leur coût :", "Next spells and their cost:") .. "|r")
    for _, g in ipairs(groups) do
        cumul = cumul + g.cost
        local names = {}
        for _, e in ipairs(g.spells) do names[#names + 1] = SpellLabel(e) end
        Print(string.format(T("  |cffffd100niv %d|r : %s", "  |cffffd100lvl %d|r: %s"), g.l, table.concat(names, ", ")))
        Print(string.format(T("     |cff999999total %s, cumulé %s|r", "     |cff999999total %s, cumulative %s|r"),
            CoinText(g.cost), CoinText(cumul)))
    end
    local first = groups[1].cost
    if have >= first then
        Print("|cff55ff55" .. string.format(T("Tu as déjà de quoi payer les sorts du niveau %d.",
            "You can already pay for the level %d spells."), groups[1].l) .. "|r")
    else
        Print(string.format(T("|cffff9900Pour le niveau %d, il te manque %s.|r", "|cffff9900For level %d, you are missing %s.|r"),
            groups[1].l, CoinText(first - have)))
    end
end

-- le bouton affiche en permanence le prochain lot : « Niv 24 - 2 po 58 pa », orange s'il manque de
-- l'argent, vert sinon (clic droit : version courte « 24 »). Texte et largeur refaits seulement s'ils changent.
local shownHour
local function RefreshNextBtn()
    if TrainerUiOff() then hourBtn:Hide() return end
    local groups = DB and UpcomingGroups(1) or {}
    local g = groups[1]
    if not g then hourBtn:Hide() return end
    local txt
    if DB.nextLine then
        local color = (GetMoney() or 0) >= g.cost and "|cff55ff55" or "|cffffaa33"
        txt = string.format(T("%sNiv %d|r - %s", "%sLvl %d|r - %s"), color, g.l, CoinText(g.cost))
    else
        txt = tostring(g.l)
    end
    if txt ~= shownHour then
        shownHour = txt
        hourBtn.txt:SetText(txt)
        local w = tonumber(hourBtn.txt:GetStringWidth()) or 30
        hourBtn:SetWidth(math.max(48, w + 24))
    end
    hourBtn:Show()
end

hourBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
hourBtn:SetScript("OnClick", function(self, button)
    if IsShiftKeyDown and IsShiftKeyDown() then
        DB.nextLevels = (DB.nextLevels == 1) and 3 or 1
        Print(DB.nextLevels == 1 and T("Sablier : infobulle avec le prochain niveau seulement.", "Hourglass: tooltip with the next level only.")
            or T("Sablier : infobulle avec les 3 prochains niveaux.", "Hourglass: tooltip with the next 3 levels."))
        if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
        return
    end
    if button == "RightButton" then
        DB.nextLine = not DB.nextLine
        safe("prochains sorts", RefreshNextBtn)
        Print(DB.nextLine and T("Sablier : niveau et prix du prochain lot.", "Hourglass: level and price of the next batch.")
            or T("Sablier : version courte (clic droit pour remettre le prix).", "Hourglass: short version (right-click to show the price again)."))
        return
    end
    safe("prochains sorts", PrintNextSpells)
end)
hourBtn:SetScript("OnEnter", function(self)
    Tip(self, T("Prochains sorts (pas encore disponibles)", "Next spells (not available yet)"), 1, 0.82, 0)
    -- ce qu'on peut apprendre tout de suite, d'après la dernière visite chez le maître
    local nowList = Learnable()
    if nowList and #nowList > 0 then
        GameTooltip:AddLine(string.format(T("Maintenant : %d sort(s) à apprendre (bouton livre)", "Now: %d spell(s) to learn (book button)"), #nowList), 0.3, 1, 0.3)
    else
        GameTooltip:AddLine(T("Maintenant : rien à apprendre", "Now: nothing to learn"), 0.7, 0.7, 0.7)
    end
    local myLvl = UnitLevel("player") or 1
    local have, cumul = GetMoney() or 0, 0
    local groups = UpcomingGroups(DB.nextLevels == 1 and 1 or 3)
    for i, g in ipairs(groups) do
        cumul = cumul + g.cost
        local dl = g.l - myLvl
        GameTooltip:AddDoubleLine(string.format(dl > 1 and T("Niveau %d (dans %d niveaux)", "Level %d (in %d levels)") or T("Niveau %d (au prochain niveau)", "Level %d (next level)"), g.l, dl),
            CoinText(g.cost), 1, 0.82, 0, 1, 1, 1)
        for _, e in ipairs(g.spells) do
            GameTooltip:AddDoubleLine("   " .. SpellLabel(e), CoinText(e.c), 0.85, 0.85, 0.85, 0.7, 0.7, 0.7)
        end
        if i > 1 then GameTooltip:AddDoubleLine("   " .. T("cumulé", "cumulative"), CoinText(cumul), 0.6, 0.6, 0.6, 0.6, 0.6, 0.6) end
    end
    if groups[1] then
        local need = groups[1].cost
        if have >= need then
            GameTooltip:AddLine(string.format(T("Tu auras de quoi payer au niveau %d", "You will be able to pay at level %d"), groups[1].l), 0.3, 1, 0.3)
        else
            GameTooltip:AddDoubleLine(string.format(T("Il te manque (niv %d)", "You are missing (lvl %d)"), groups[1].l),
                CoinText(need - have), 1, 0.6, 0, 1, 0.6, 0)
        end
    end
    GameTooltip:AddLine(T("Clic : détail dans le tchat", "Click: details in chat"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(T("Clic droit : version courte / avec le prix", "Right-click: short version / with price"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine(DB.nextLevels == 1 and T("Maj + clic : voir les 3 prochains niveaux", "Shift-click: show the next 3 levels")
        or T("Maj + clic : voir le prochain niveau seulement", "Shift-click: show the next level only"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
hourBtn:SetScript("OnLeave", TipHide)

-- 2e rangée : Barres, Sorts, Prochains sorts, sans trou quand l'un est caché ; replacée seulement quand
-- un bouton apparaît ou disparaît (les boutons s'accrochent l'un à l'autre : leur largeur suit toute seule)
local ROW2 = { barsBtn, sortsBtn, hourBtn }
for _, b in ipairs(ROW2) do CQ.Discreet(b) end           -- discrets, comme les icônes de l'horloge (20/12)
local row2Shown
-- à la suite des petites icônes de l'horloge (Session.lua), sur la même rangée
local function LayoutRow2(force)
    local sig = (barsBtn:IsShown() and 1 or 0) + (sortsBtn:IsShown() and 2 or 0) + (hourBtn:IsShown() and 4 or 0)
    if sig == row2Shown and not force then return end
    row2Shown = sig
    local above = (CQ.ClockRowLast and CQ.ClockRowLast()) and 1 or 0
    local prev
    local host, rel = clock, "BOTTOMLEFT"
    if CQ.ClockSlot then host, rel = CQ.ClockSlot() end
    for _, b in ipairs(ROW2) do
        if b.GetParent and b:GetParent() ~= host then b:SetParent(host) end
        b:ClearAllPoints()
        if prev then
            b:SetPoint("LEFT", prev, "RIGHT", 6, 0)
        else
            b:SetPoint("TOPLEFT", host, rel, 8, -5 - 22 * above)
        end
        if b:IsShown() then prev = b end
    end
    if CQ.ClockFoot then CQ.ClockFoot(above + (prev and 1 or 0)) end
end
CQ.LayoutClockRow2 = function(force) safe("horloge", LayoutRow2, force) end

local shownBars
local function RefreshBarsBtn()
    local old, unb = BarIssues()
    local n = #old + #unb
    if n > 0 then
        if shownBars ~= n then
            shownBars = n
            barsBtn.txt:SetText(n)
        end
        barsBtn:Show()
    else
        barsBtn:Hide()
    end
    RefreshNextBtn()
    LayoutRow2()
end

barsBtn:SetScript("OnClick", function(_, button)
    if button == "RightButton" then CQ.DismissNewSpells() RefreshBarsBtn() return end
    if IsShiftKeyDown() then CQ.FixBarRanks() RefreshBarsBtn() return end
    local old, unb = BarIssues()
    if #old + #unb == 0 then Print("|cff55ff55" .. T("Tes barres sont à jour.", "Your action bars are up to date.") .. "|r") return end
    for _, e in ipairs(old) do
        Print(string.format(T("  - %s : rang %s sur la barre, tu connais le rang %s", "  - %s: rank %s on the bar, you know rank %s"),
            e.name, tostring(e.current), tostring(e.highest)))
    end
    for _, e in ipairs(unb) do Print(string.format(T("  - %s : connu mais sur aucune barre", "  - %s: known but on no bar"), e.name)) end
end)
barsBtn:SetScript("OnEnter", function(self)
    local old, unb = BarIssues()
    Tip(self, T("Barres d'action à corriger", "Action bars to fix"), 1, 0.82, 0)
    for _, e in ipairs(old) do
        GameTooltip:AddDoubleLine(e.name, string.format(T("rang %s -> %s", "rank %s -> %s"), tostring(e.current), tostring(e.highest)),
            1, 1, 1, 1, 0.4, 0.4)
    end
    for _, e in ipairs(unb) do
        GameTooltip:AddDoubleLine(e.name, T("nouveau, absent des barres", "new, not on your bars"), 1, 1, 1, 1, 0.8, 0.2)
    end
    if #old > 0 then
        GameTooltip:AddLine(T("Maj + clic : mettre les rangs à jour (hors combat)", "Shift + click: update the ranks (out of combat)"),
            0.4, 1, 0.4)
    end
    if #unb > 0 then
        GameTooltip:AddLine(T("Glisse le sort du grimoire vers ta barre ; clic droit : vu, n'en parle plus",
            "Drag the spell from your spellbook to your bar; right-click: seen, stop showing it"), 0.6, 0.6, 0.6)
    end
    GameTooltip:AddLine(T("Clic : la liste dans le tchat", "Click: the list in the chat"), 0.6, 0.6, 0.6)
    GameTooltip:Show()
end)
barsBtn:SetScript("OnLeave", TipHide)

-- /chill sorts debug : ce qui a été mémorisé chez le maître
local function TrainerDebug()
    local rec = DB.trainer and DB.trainer[CharKey()]
    if not rec then Print(T("Aucune donnée de maître mémorisée.", "No trainer data saved.")) return end
    Print(string.format(T("Niveau %d | %d entrée(s) mémorisée(s) le %s", "Level %d | %d entry(ies) saved on %s"),
        UnitLevel("player") or 0, #rec.list, date(T("%d/%m %H:%M", "%b %d %H:%M"), rec.t)))
    for i, e in ipairs(rec.list) do
        if i > 14 then Print("  ...") break end
        Print(string.format(T("  %s [%s] niv=%s état=%s prix=%s", "  %s [%s] lvl=%s state=%s cost=%s"),
            e.n, e.r, tostring(e.l), tostring(e.s), tostring(e.c)))
    end
end

------------------------------------------------------------------ événements
On("PLAYER_LOGIN", function()
    safe("menage sorts", CleanTrainerData)
    safe("sorts connus", CleanKnown)
    safe("fiche perso", RememberChar)
    C_Timer.NewTicker(5, function() safe("sortsbtn", RefreshSortsBtn) safe("barresbtn", RefreshBarsBtn) end)
    safe("sortsbtn", RefreshSortsBtn)
    C_Timer.After(8, function() safe("barresbtn", RefreshBarsBtn) end)
end)

On("PLAYER_LEVEL_UP", function(newLevel)
    safe("fiche perso", RememberChar, tonumber(newLevel))
    if DB then C_Timer.After(4, function() safe("sorts", PrintLearnable, true, true) end) end
end)

-- fenêtre du maître ouverte : on mémorise sa liste de sorts (nouvelle lecture après chaque apprentissage)
On("TRAINER_SHOW", function()
    trainerOpen = true
    if DB then C_Timer.After(0.6, function() safe("maitre", ScanTrainer) end) end
end)
On("TRAINER_CLOSED", function()
    trainerOpen = false
    safe("sortsbtn", RefreshSortsBtn)
end)
-- sort appris : par son numéro (événements du jeu) ou par le message « Vous avez appris un nouveau sort : X »
local function LearnedId(id)
    local name = id and ((C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id))
        or (GetSpellInfo and GetSpellInfo(id)))
    MarkLearned(name)
    RefreshSortsBtn()
end
On("SPELLS_CHANGED", function()
    C_Timer.After(1, function() safe("sorts connus", function() CleanKnown() RefreshSortsBtn() end) end)
end)
On("LEARNED_SPELL_IN_TAB", function(id) safe("sort appris", LearnedId, id) end)
On("LEARNED_SPELL_IN_SKILL_LINE", function(id) safe("sort appris", LearnedId, id) end)
local learnPattern
On("CHAT_MSG_SYSTEM", function(msg)
    if type(msg) ~= "string" or type(ERR_LEARN_SPELL_S) ~= "string" then return end
    if not learnPattern then
        learnPattern = "^" .. ERR_LEARN_SPELL_S:gsub("([%^%$%(%)%.%[%]%*%+%-%?%%])", "%%%1"):gsub("%%%%s", "(.+)") .. "$"
    end
    local found = msg:match(learnPattern)
    if found then
        found = found:match("|h%[(.-)%]|h") or found          -- le nom peut venir sous forme de lien
        safe("sort appris", function() MarkLearned(found) RefreshSortsBtn() end)
    end
end)

On("TRAINER_UPDATE", function()
    if GetTime() < trainerIgnoreUntil then return end     -- causé par nos propres changements de filtres
    if DB then safe("maitre", ScanTrainer) end
end)

CQ.OnLanguage(function() if DB then RefreshBarsBtn() end end)
CQ.RefreshBarsBtn, CQ.SortsBtn = RefreshBarsBtn, sortsBtn
CQ.RefreshTrainerButtons = function() safe("sortsbtn", RefreshSortsBtn) safe("barresbtn", RefreshBarsBtn) end
CQ.PrintLearnable, CQ.PrintClassCatalog, CQ.PrintNextSpells, CQ.TrainerDebug =
    PrintLearnable, PrintClassCatalog, PrintNextSpells, TrainerDebug
