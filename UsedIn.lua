-- ChillQuest - « sert à fabriquer » dans l'infobulle des objets (comme CallipsoUsedIn) : au survol d'un
-- composant, les recettes qui l'utilisent et le métier.
--   * pas de grosse base fournie : ChillQuest apprend en lisant la fenêtre de métier quand tu l'ouvres (toutes
--     les recettes qu'elle montre, apprises ou non), pour chacun de tes personnages ; c'est gardé pour le compte ;
--   * Maj enfoncé : la liste complète au lieu des premières.
-- Idée de CallipsoUsedIn (MrCallipsoUa), écrite pour ChillQuest : ni son code ni ses données ne sont repris.
-- Si CallipsoUsedIn est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local SHORT = 4

local function Deferred() return CQ.AddOnLoaded("CallipsoUsedIn") end
local function Active() return DB ~= nil and DB.usedin.on and not Deferred() end

------------------------------------------------------------------ apprendre depuis la fenêtre de métier
local function Learn()
    if not (C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs and C_TradeSkillUI.GetRecipeSchematic) then return end
    local okL, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if not okL or type(ids) ~= "table" or #ids == 0 then return end
    local prof = "?"
    if C_TradeSkillUI.GetBaseProfessionInfo then
        local okP, info = pcall(C_TradeSkillUI.GetBaseProfessionInfo)
        if okP and type(info) == "table" and info.professionName then prof = info.professionName end
    end
    local map = DB.usedin.map
    for _, rid in ipairs(ids) do
        local ok, s = pcall(C_TradeSkillUI.GetRecipeSchematic, rid, false)
        if ok and type(s) == "table" and s.reagentSlotSchematics then
            local name = s.name or ("#" .. rid)
            for _, slot in ipairs(s.reagentSlotSchematics) do
                local r = slot.reagents and slot.reagents[1]
                local id = r and r.itemID
                if id then
                    map[id] = map[id] or {}
                    map[id][rid] = { name, prof, slot.quantityRequired or 1, s.outputItemID }
                end
            end
        end
    end
end
CQ.UsedInLearn = function() if Active() then safe("sert à", Learn) end end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
local pending = false
ev:SetScript("OnEvent", CQ.Auto(function()
    if pending or not Active() then return end
    pending = true
    C_Timer.After(1, function() pending = false CQ.UsedInLearn() end)
end))

------------------------------------------------------------------ l'infobulle
local function Lines(itemID)
    local m = DB.usedin.map[itemID]
    if not m then return nil end
    local list = {}
    for _, r in pairs(m) do list[#list + 1] = r end
    if #list == 0 then return nil end
    table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[1] < b[1] end)
    return list
end
CQ.UsedInList = Lines

-- composant d'artisanat (classe 7) : les métiers qui s'en servent, d'après son type (ajouté le 20/12 : la
-- viande de crocilisque ne disait rien tant que la fenêtre de Cuisine n'avait jamais été ouverte). Ce n'est
-- qu'une indication : la liste exacte vient de la fenêtre du métier (Forever a ses propres recettes, une base
-- toute faite serait fausse par endroits).
local BY_TYPE = {
    [1] = { { "Ingénierie", "Engineering" } },                                   -- pièces
    [2] = { { "Ingénierie", "Engineering" } },                                   -- explosifs
    [3] = { { "Ingénierie", "Engineering" } },                                   -- appareils
    [4] = { { "Joaillerie", "Jewelcrafting" } },
    [5] = { { "Couture", "Tailoring" }, { "Secourisme", "First Aid" } },         -- tissu
    [6] = { { "Travail du cuir", "Leatherworking" } },
    [7] = { { "Forge", "Blacksmithing" }, { "Ingénierie", "Engineering" } },     -- métal et pierre
    [8] = { { "Cuisine", "Cooking" } },                                          -- viande
    [9] = { { "Alchimie", "Alchemy" } },                                         -- herbe
    [10] = { { "Alchimie", "Alchemy" }, { "Forge", "Blacksmithing" }, { "Travail du cuir", "Leatherworking" }, { "Couture", "Tailoring" } },  -- élémentaire
    [12] = { { "Enchantement", "Enchanting" } },
    [16] = { { "Calligraphie", "Inscription" } },
}

local function Professions(id)
    local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, id)
    if not ok or classID ~= 7 then return nil end
    local list = BY_TYPE[subID]
    if not list then return nil end
    local names = {}
    for _, p in ipairs(list) do names[#names + 1] = T(p[1], p[2]) end
    return names
end
CQ.UsedInProfessions = Professions

local function AddLines(tip)
    if not Active() or not tip.GetItem then return end
    local _, link = tip:GetItem()
    if not link then return end
    local id = tonumber(link:match("item:(%d+)"))
    local list = id and Lines(id)
    if not list then
        local profs = id and Professions(id)
        if not profs then return end
        tip:AddLine(" ")
        tip:AddLine(T("Sert en : ", "Used in: ") .. "|cffffffff" .. table.concat(profs, ", ") .. "|r", 0.4, 0.8, 1)
        tip:AddLine(T("Les recettes exactes : ouvre une fois la fenêtre du métier (sur n'importe quel personnage).",
            "Exact recipes: open the profession window once (on any character)."), 0.6, 0.6, 0.6, true)
        tip:Show()
        return
    end
    tip:AddLine(" ")
    tip:AddLine(string.format(T("Sert à fabriquer (%d) :", "Used to craft (%d):"), #list), 0.4, 0.8, 1)
    local full = IsShiftKeyDown and IsShiftKeyDown()
    for i, r in ipairs(list) do
        if not full and i > SHORT then
            tip:AddLine(string.format(T("  ... et %d autres (Maj pour tout voir)", "  ... and %d more (Shift to see all)"), #list - SHORT), 0.6, 0.6, 0.6)
            break
        end
        tip:AddDoubleLine("  " .. r[1] .. ((r[3] or 1) > 1 and (" ×" .. r[3]) or ""), r[2], 1, 1, 1, 0.6, 0.6, 0.6)
    end
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip == GameTooltip or tip == ItemRefTooltip then safe("sert à", AddLines, tip) end
    end)
end
