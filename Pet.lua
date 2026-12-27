-- ChillQuest - bonheur du familier (chasseur, comme Plumber) :
--   * au survol de l'humeur du familier (à côté de son portrait) : son humeur, les dégâts qu'il fait selon
--     elle, et la nourriture de tes sacs qu'il accepte ;
--   * un clic sur l'humeur nourrit le familier avec cette nourriture (hors combat) ;
--   * un message quand il devient mécontent.
-- Idée de Plumber (Peterodox), écrite pour ChillQuest : rien n'y est recopié.
-- Si Plumber est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, Print, safe = CQ.T, CQ.Print, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local FEED_PET = 6991
local MOODS = {
    [1] = { "|cffff4040mécontent|r", "|cffff4040unhappy|r" },
    [2] = { "|cffffd100satisfait|r", "|cffffd100content|r" },
    [3] = { "|cff40ff40heureux|r", "|cff40ff40happy|r" },
}

local _, class = UnitClass("player")
local function Deferred() return CQ.AddOnLoaded("Plumber") end
local function Active() return class == "HUNTER" and DB ~= nil and DB.pet.on and not Deferred() end
local function Busy() return InCombatLockdown and InCombatLockdown() end

-- la première nourriture des sacs que le familier mange : sac, case, nom, nombre
local function Food()
    if not (C_PetInfo and C_PetInfo.CanPetEatItem) then return end
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local ok, eats = pcall(C_PetInfo.CanPetEatItem, info.itemID)
                if ok and eats == true then
                    return bag, slot, (C_Item.GetItemNameByID(info.itemID) or "?"), C_Item.GetItemCount(info.itemID)
                end
            end
        end
    end
end

local btn                                        -- bouton sécurisé posé sur l'humeur du familier
local function Setup()
    if btn or not Active() then return end
    local parent = _G.PetFrameHappiness
    if not parent or Busy() then return end
    btn = CreateFrame("Button", "ChillQuestPetFeed", parent, "SecureActionButtonTemplate")
    btn:SetAllPoints(parent)
    btn:SetFrameLevel(parent:GetFrameLevel() + 2)
    btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    btn:SetAttribute("useOnKeyDown", false)
    btn:SetAttribute("type", "spell")
    btn:SetAttribute("spell", FEED_PET)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local mood, damage
        if GetPetHappiness then mood, damage = GetPetHappiness() end   -- (corrigé le 24/12 : le 2e résultat était perdu)
        local m = MOODS[mood or 0]
        GameTooltip:AddLine(T("Humeur du familier : ", "Pet mood: ") .. (m and T(m[1], m[2]) or "?"), 1, 1, 1)
        if damage then GameTooltip:AddLine(string.format(T("Dégâts : %d %%", "Damage: %d%%"), damage), 0.8, 0.8, 0.8) end
        local _, _, name, count = Food()
        if name then
            GameTooltip:AddLine(string.format(T("Clic : le nourrir avec %s (%d)", "Click: feed it %s (%d)"), name, count or 0), 0.4, 0.8, 1)
        else
            GameTooltip:AddLine(T("Aucune nourriture qu'il accepte dans tes sacs.", "No food it accepts in your bags."), 1, 0.4, 0.4)
        end
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Refresh()
    Setup()
    if not btn or Busy() then return end
    local bag, slot = Food()
    btn:SetAttribute("target-bag", bag)
    btn:SetAttribute("target-slot", slot)
    btn:SetShown(Active() and bag ~= nil)
end

local lastMood
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "UNIT_PET", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_ENABLED", "UNIT_HAPPINESS" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", CQ.Auto(function(_, event, unit)
    if class ~= "HUNTER" then return end
    if event == "UNIT_HAPPINESS" or event == "UNIT_PET" then
        local mood = GetPetHappiness and GetPetHappiness()
        if Active() and mood == 1 and lastMood and lastMood > 1 then
            Print(T("Ton familier est mécontent : nourris-le (clic sur son humeur).", "Your pet is unhappy: feed it (click its mood)."))
        end
        lastMood = mood
    end
    safe("familier", Refresh)
end))
CQ.UpdatePet = function() safe("familier", Refresh) end
