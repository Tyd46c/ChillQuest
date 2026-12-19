-- ChillQuest - objets de quête dans l'infobulle (comme Plumber) : au survol d'un objet des sacs qui sert à
-- une quête (ou qui en commence une), le titre de la quête et où tu en es : en cours, prête à rendre, déjà
-- faite.
-- Idée de Plumber (Peterodox), écrite pour ChillQuest : rien n'y est recopié.
-- Si Plumber est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local function Title(id)
    if C_QuestLog and C_QuestLog.GetTitleForQuestID then
        local ok, t = pcall(C_QuestLog.GetTitleForQuestID, id)
        if ok and type(t) == "string" and t ~= "" then return t end
    end
end

local function AddLines(tip)
    if not (DB and DB.questtip.on) or CQ.AddOnLoaded("Plumber") then return end
    local info = tip.processingInfo
    if not (info and info.getterName == "GetBagItem" and info.getterArgs) then return end
    local bag, slot = info.getterArgs[1], info.getterArgs[2]
    if not (bag and slot and C_Container.GetContainerItemQuestInfo) then return end
    local q = C_Container.GetContainerItemQuestInfo(bag, slot)
    local id = q and q.questID
    if not id then return end
    local title = Title(id)
    if not title then return end
    tip:AddLine(" ")
    tip:AddLine(T("Quête : ", "Quest: ") .. title, 1, 0.82, 0, true)
    if C_QuestLog.IsOnQuest and C_QuestLog.IsOnQuest(id) then
        if C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(id) then
            tip:AddLine(T("Prête à rendre", "Ready to turn in"), 0.1, 1, 0.1)
        else
            tip:AddLine(T("En cours", "In progress"), 0.1, 1, 0.1)
        end
    elseif C_QuestLog.IsQuestFlaggedCompleted and C_QuestLog.IsQuestFlaggedCompleted(id) then
        tip:AddLine(T("Déjà faite", "Already done"), 0.5, 0.5, 0.5)
    elseif not q.isActive then
        tip:AddLine(T("Commence une quête", "Starts a quest"), 1, 0.82, 0)
    end
    tip:Show()
end

if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip == GameTooltip then safe("objet de quête", AddLines, tip) end
    end)
end
