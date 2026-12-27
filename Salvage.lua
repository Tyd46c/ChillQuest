-- ChillQuest - en un clic (comme Molinari) : Alt + survol d'un objet des sacs, puis clic, et le bon sort part
-- sur cet objet :
--   * désenchanter un objet vert, bleu ou violet (arme ou armure) si tu es enchanteur ;
--   * crocheter un coffre verrouillé (voleur), ou l'ouvrir avec une clé squelette ;
--   * nourrir ton familier (chasseur) avec ce qu'il mange.
-- Un cadre lumineux entoure l'objet quand le clic est prêt. Hors combat seulement (le jeu l'interdit en combat).
-- Idée de Molinari (p3lim), écrite pour ChillQuest : rien n'y est recopié. Les coffres verrouillés sont
-- reconnus à la ligne « Verrouillé » de leur infobulle (pas de liste d'objets à tenir à jour).
-- Si Molinari est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local DISENCHANT, PICK_LOCK, FEED_PET = 13262, 1804, 6991
local KEYS = { 15869, 15870, 15871, 15872 }       -- clés squelettes d'argent, d'or, de vrai-argent, d'arcanite

local function Busy() return InCombatLockdown and InCombatLockdown() end
local function Deferred() return CQ.AddOnLoaded("Molinari") end
local function Active() return DB ~= nil and DB.salvage.on and not Deferred() end

local function Known(id)
    if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(id) end
    if IsSpellKnown then return IsSpellKnown(id) end
end
local function SpellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id)) or "?"
end

-- l'infobulle de l'objet dit-elle « Verrouillé » ?
local function Locked(bag, slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetBagItem) then return false end
    local ok, data = pcall(C_TooltipInfo.GetBagItem, bag, slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    local word = LOCKED or "Locked"
    for _, line in ipairs(data.lines) do
        if line.leftText == word then return true end
    end
    return false
end

local function Disenchantable(id)
    local _, _, quality, _, _, _, _, _, equip, _, _, class = C_Item.GetItemInfo(id)
    if type(quality) ~= "number" or quality < 2 or quality > 4 then return false end
    if class ~= 2 and class ~= 4 then return false end                          -- arme, armure
    if equip == "INVTYPE_BODY" or equip == "INVTYPE_TABARD" then return false end   -- chemise, tabard
    return true
end

-- ce qu'un clic ferait sur cet objet : "spell", sort  ou  "item", clé ; nil : rien
local function WhatFor(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    local id = info and info.itemID
    if not id then return end
    if Known(DISENCHANT) and Disenchantable(id) then return "spell", DISENCHANT end
    if Locked(bag, slot) then
        if Known(PICK_LOCK) then return "spell", PICK_LOCK end
        for _, key in ipairs(KEYS) do
            if (C_Item.GetItemCount(key) or 0) > 0 then return "item", key end
        end
    end
    if Known(FEED_PET) and C_PetInfo and C_PetInfo.CanPetEatItem then
        local ok, eats = pcall(C_PetInfo.CanPetEatItem, id)
        if ok and eats == true then return "spell", FEED_PET end
    end
end

------------------------------------------------------------------ le bouton posé sur l'objet
local btn = CreateFrame("Button", "ChillQuestSalvage", UIParent, "SecureActionButtonTemplate")
btn:SetFrameStrata("TOOLTIP")
btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
btn:SetAttribute("useOnKeyDown", false)
btn:Hide()
btn.glow = btn:CreateTexture(nil, "OVERLAY")
btn.glow:SetPoint("TOPLEFT", -3, 3)
btn.glow:SetPoint("BOTTOMRIGHT", 3, -3)
btn.glow:SetColorTexture(0.5, 0.6, 1, 0.35)

local owner
local function HideBtn()
    if Busy() then return end
    btn:Hide()
    btn:SetAttribute("type", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("item", nil)
    owner = nil
end

local function Place(frame, bag, slot)
    if not Active() or Busy() or not (IsAltKeyDown and IsAltKeyDown()) then return end
    if type(bag) ~= "number" or bag < 0 or bag > 5 then return end
    local kind, what = WhatFor(bag, slot)
    if not kind then return end
    btn:SetAttribute("type", kind)
    btn:SetAttribute("spell", kind == "spell" and what or nil)
    btn:SetAttribute("item", kind == "item" and ("item:" .. what) or nil)
    btn:SetAttribute("target-bag", bag)
    btn:SetAttribute("target-slot", slot)
    btn.what = kind == "spell" and SpellName(what) or (C_Item.GetItemNameByID(what) or "?")
    btn.bag, btn.slot = bag, slot
    local left, bottom, w, h = frame:GetScaledRect()
    if not left then return end
    local k = 1 / (UIParent:GetEffectiveScale() or 1)
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left * k, bottom * k)
    btn:SetSize(w * k, h * k)
    owner = frame
    btn:Show()
end

btn:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if self.bag then GameTooltip:SetBagItem(self.bag, self.slot) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(string.format(T("Clic : %s", "Click: %s"), self.what or "?"), 0.4, 0.8, 1)
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", function() GameTooltip:Hide() HideBtn() end)
btn:HookScript("PostClick", function() C_Timer.After(0, HideBtn) end)

-- l'objet survolé : la case qui porte l'infobulle (sacs ChillQuest ou du jeu)
local function SlotOf(frame)
    if not frame then return end
    if frame.GetSlotAndBagID then
        local ok, slot, bag = pcall(frame.GetSlotAndBagID, frame)
        if ok and slot and bag then return bag, slot end
    end
    local parent = frame.GetParent and frame:GetParent()
    if frame.cqBagSlot and parent then return parent:GetID(), frame:GetID() end
    if frame.GetID and parent and parent.GetID and frame.GetName and (frame:GetName() or ""):find("^ContainerFrame%d+Item") then
        return parent:GetID(), frame:GetID()
    end
end

local function Check()
    if not Active() or Busy() then return end
    if not (IsAltKeyDown and IsAltKeyDown()) then if btn:IsShown() then HideBtn() end return end
    if btn:IsShown() or not GameTooltip:IsShown() or GameTooltip:IsForbidden() then return end
    local frame = GameTooltip:GetOwner()
    if not frame or frame == btn or not frame.IsMouseOver or not frame:IsMouseOver() then return end
    if frame.IsAnchoringRestricted and frame:IsAnchoringRestricted() then return end
    local bag, slot = SlotOf(frame)
    if bag then Place(frame, bag, slot) end
end
CQ.SalvageCheck = Check

local ev = CreateFrame("Frame")
ev:RegisterEvent("MODIFIER_STATE_CHANGED")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "MODIFIER_STATE_CHANGED" then safe("en un clic", Check)
    elseif btn:IsShown() then
        if event == "PLAYER_REGEN_DISABLED" then btn:Hide() else HideBtn() end
    end
end))
-- infobulle d'un objet qui s'affiche avec Alt déjà enfoncé
if TooltipDataProcessor and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item then
    TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tip)
        if tip == GameTooltip then safe("en un clic", Check) end
    end)
end
