-- ChillQuest - tes barres d'action sont-elles à jour ?
--   * rang trop bas : un sort de la barre dont tu connais un rang plus haut (Éclair de givre rang 3 sur la
--     barre, rang 5 appris) ; Maj + clic sur le bouton « barres » de l'horloge les remplace tous (hors combat) ;
--   * nouveau sort absent des barres : un sort appris depuis que ChillQuest regarde (la première fois, tout
--     ce que tu connais déjà est noté comme « vu », pour ne pas te noyer) ; clic droit : « vu », on n'en
--     parle plus.
-- Idée de vanThosBuffReminder (GaRy van Thos), écrite pour ChillQuest : rien n'y est recopié.
-- Le résultat est gardé et recalculé seulement quand les barres, les macros ou les sorts changent.
local ADDON, CQ = ...
local T, Print, On = CQ.T, CQ.Print, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

local MAX_SLOT = 180

local function Busy() return InCombatLockdown and InCombatLockdown() end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- « Rang 3 », « Rank 3 » -> 3 ; un texte sans lettre (le client renvoie parfois un numéro d'icône) : rien
local function ParseRank(s)
    if type(s) ~= "string" then return nil end
    return tonumber(s:match("%a[^%d]*(%d+)%s*$"))
end

local function Passive(id)
    local fn = (C_Spell and C_Spell.IsSpellPassive) or IsPassiveSpell
    if not fn then return false end
    local ok, p = pcall(fn, id)
    return ok and p == true
end

------------------------------------------------------------------ le livre de sorts
-- best[nom] = { rank =, id = } : le plus haut rang connu ; rankOf[id] = rang ; active[nom] = id (sorts de
-- classe non passifs : pas l'onglet « Général », où sont les métiers et la monte)
local function ReadBook()
    local best, rankOf, active = {}, {}, {}
    local function Consider(id, name, sub, passive, classTab)
        if type(id) ~= "number" then return end
        name = name or SpellName(id)
        if not name then return end
        local rank = ParseRank(sub)
        if not rank and C_Spell and C_Spell.GetSpellSubtext then rank = ParseRank(C_Spell.GetSpellSubtext(id)) end
        if rank then
            rankOf[id] = rank
            if not best[name] or rank > best[name].rank then best[name] = { rank = rank, id = id } end
        end
        if classTab then
            if passive == nil then passive = Passive(id) end
            if not passive then active[name] = active[name] or id end
        end
    end
    local book = C_SpellBook
    if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local n = book.GetNumSpellBookSkillLines() or 0
        for line = 1, n do
            local info = book.GetSpellBookSkillLineInfo(line)
            if info and not info.offSpecID and not info.isGuild then
                for i = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local it = book.GetSpellBookItemInfo(i, bank)
                    if it and it.spellID and not it.isOffSpec then
                        Consider(it.spellID, it.name, it.subName, it.isPassive, line > 1)
                    end
                end
            end
        end
        if n > 0 then return best, rankOf, active end
    end
    if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
        local bookType = BOOKTYPE_SPELL or "spell"
        for tab = 1, GetNumSpellTabs() or 0 do
            local _, _, offset, num = GetSpellTabInfo(tab)
            for i = (offset or 0) + 1, (offset or 0) + (num or 0) do
                local kind, id = GetSpellBookItemInfo(i, bookType)
                if kind == "SPELL" and id then
                    local name, sub
                    if GetSpellBookItemName then name, sub = GetSpellBookItemName(i, bookType) end
                    Consider(id, name, sub, nil, tab > 1)
                end
            end
        end
    end
    return best, rankOf, active
end

------------------------------------------------------------------ les barres
local cache                 -- { old = {...}, unbound = {...}, onBars = {...} } ; nil = à recalculer

local function CharKey() return (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end

local function Compute()
    local best, rankOf, active = ReadBook()
    local old, seenOld, onBars = {}, {}, {}
    if GetActionInfo then
        for slot = 1, MAX_SLOT do
            local kind, id = GetActionInfo(slot)
            if kind == "macro" and GetMacroSpell then
                local sid = GetMacroSpell(id)
                if sid then local n = SpellName(sid) if n then onBars[n] = true end end
            elseif kind == "spell" and id then
                local name = SpellName(id)
                if name then
                    onBars[name] = true
                    local b = best[name]
                    local r = rankOf[id]
                    if not r and C_Spell and C_Spell.GetSpellSubtext then r = ParseRank(C_Spell.GetSpellSubtext(id)) end
                    if b and r and r < b.rank then
                        old[#old + 1] = { name = name, current = r, highest = b.rank, slot = slot, id = b.id }
                        seenOld[name] = true
                    end
                end
            end
        end
    end
    -- nouveaux sorts : la première fois, tout ce qui est connu est « vu »
    local key = CharKey()
    local seen = DB.bars.seen[key]
    if not seen then
        seen = {}
        for name in pairs(active) do seen[name] = true end
        DB.bars.seen[key] = seen
    end
    local unbound = {}
    for name, id in pairs(active) do
        if onBars[name] then
            seen[name] = true                -- posé une fois : on n'en parle plus, même s'il est retiré
        elseif not seen[name] then
            unbound[#unbound + 1] = { name = name, id = id }
        end
    end
    table.sort(unbound, function(a, b) return a.name < b.name end)
    -- un même sort sur plusieurs barres : une ligne par sort à l'affichage (BarIssues), toutes les cases
    -- pour la correction (FixRanks)
    return { old = old, unbound = unbound }
end

local function Issues()
    if not DB or not DB.bars.on then return {}, {}, {} end
    if not cache then cache = Compute() end
    local shown, done = {}, {}
    for _, e in ipairs(cache.old) do
        if not done[e.name] then done[e.name] = true shown[#shown + 1] = e end
    end
    return shown, cache.unbound, cache.old
end

local function Dirty() cache = nil end
for _, e in ipairs({ "ACTIONBAR_SLOT_CHANGED", "SPELLS_CHANGED", "LEARNED_SPELL_IN_TAB", "UPDATE_MACROS",
                     "PLAYER_LOGIN", "PLAYER_LEVEL_UP" }) do
    On(e, Dirty)
end

------------------------------------------------------------------ actions
-- Maj + clic : chaque case au rang trop bas reçoit le plus haut rang (le sort pris, posé, l'ancien jeté)
local function FixRanks()
    if Busy() then Print(T("Pas en combat : réessaie après.", "Not in combat: try again afterwards.")) return end
    local _, _, all = Issues()
    local pickup = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    if #all == 0 or not (pickup and PlaceAction and ClearCursor) then
        Print("|cff55ff55" .. T("Tes barres sont à jour.", "Your action bars are up to date.") .. "|r")
        return
    end
    local n = 0
    for _, e in ipairs(all) do
        ClearCursor()
        if pcall(pickup, e.id) and pcall(PlaceAction, e.slot) then n = n + 1 end
        ClearCursor()
    end
    Dirty()
    Print(string.format(T("%d case(s) mise(s) au plus haut rang.", "%d slot(s) updated to the highest rank."), n))
end

-- clic droit : les nouveaux sorts sont « vus »
local function Dismiss()
    local _, unbound = Issues()
    local seen = DB.bars.seen[CharKey()]
    for _, e in ipairs(unbound) do seen[e.name] = true end
    Dirty()
    Print(T("Nouveaux sorts notés comme vus.", "New spells marked as seen."))
end

CQ.BarIssues, CQ.FixBarRanks, CQ.DismissNewSpells = Issues, FixRanks, Dismiss
