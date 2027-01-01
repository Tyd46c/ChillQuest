-- ChillQuest - barre des consommables (comme ForeverConsumables) : une petite barre avec, pour chaque sorte
-- présente dans tes sacs, le meilleur objet utilisable : nourriture, boisson, potion de soins, potion de mana,
-- bandage ; un clic l'utilise, le nombre est écrit dessus. Mage : en plus, après un trait, Invocation d'eau et de nourriture et les gemmes de mana
-- (le plus haut rang connu).
--   * l'objet choisi est celui du plus haut niveau requis que ton personnage peut utiliser ;
--   * la barre ne change qu'hors combat (le jeu l'interdit en combat) ; la poignée à gauche (ou Alt +
--     glisser sur le bord) la déplace.
-- Idée de ForeverConsumables (Loyftwa), écrite pour ChillQuest : rien n'y est recopié.
-- Si ForeverConsumables est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local T, safe = CQ.T, CQ.safe
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE = 32
local KINDS = { "food", "drink", "heal", "mana", "bandage" }
local CONJURE = { water = 5504, food = 587 }
local GEMS = {                           -- de la plus faible à la plus forte
    { item = 5514, spell = 759, fr = "Invocation d'une agate de mana", en = "Conjure Mana Agate" },
    { item = 5513, spell = 3552, fr = "Invocation d'une jade de mana", en = "Conjure Mana Jade" },
    { item = 8007, spell = 10053, fr = "Invocation d'une citrine de mana", en = "Conjure Mana Citrine" },
    { item = 8008, spell = 10054, fr = "Invocation d'un rubis de mana", en = "Conjure Mana Ruby" },
}

-- sort connu : par son numéro, sinon par son nom (sur Forever le numéro ne suffit pas toujours)
local function KnowsSpell(id, name)
    for _, fn in ipairs({ IsPlayerSpell, IsSpellKnown }) do
        local ok, known = pcall(fn or function() end, id)
        if ok and known then return true end
    end
    if type(name) == "string" and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info ~= nil then return true end
    end
    return false
end

local function Deferred() return CQ.AddOnLoaded("ForeverConsumables") end
local function Active() return DB ~= nil and DB.cons.on and not Deferred() end
local function Busy() return InCombatLockdown and InCombatLockdown() end

local function Lower(s) return type(s) == "string" and s:lower() or "" end

-- la sorte d'un objet, ou nil
local function KindOf(id)
    for _, g in ipairs(GEMS) do if g.item == id then return nil end end   -- les gemmes ont leur place à part
    local ok, _, _, _, _, _, classID, subID = pcall(C_Item.GetItemInfoInstant, id)
    if not ok or classID ~= 0 then return nil end
    local name = Lower(C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
    local spell = ""
    if C_Item.GetItemSpell then
        local okS, sname = pcall(C_Item.GetItemSpell, id)
        if okS then spell = Lower(sname) end
    end
    if subID == 7 or name:find("bandage") then return "bandage" end
    if subID == 5 then
        if spell:find("drink") or spell:find("boisson") or spell:find("boire") then return "drink" end
        if spell:find("food") or spell:find("nourriture") or spell:find("manger") or spell:find("refresh") or spell:find("rafraîch") then return "food" end
        return nil
    end
    if subID == 1 then
        if name:find("mana") then return "mana" end
        if name:find("soin") or name:find("heal") or spell:find("soin") or spell:find("heal") then return "heal" end
    end
end
CQ.ConsKindOf = KindOf

local function ReqLevel(id)
    local ok, r = pcall(function() return select(5, C_Item.GetItemInfo(id)) end)
    return (ok and tonumber(r)) or 0
end

-- eau et nourriture invoquées par le mage (tous les rangs) : elles se refont gratuitement
local CONJURED = {}
for _, id in ipairs({ 5350, 2288, 2136, 3772, 8077, 8078, 8079, 5349, 1113, 1114, 1487, 8075, 8076 }) do CONJURED[id] = true end

-- c vaut-il mieux que b ? D'abord le plus haut niveau requis ; à niveau égal (demandé le 20/12, pour vider
-- les sacs) : ce qui est acheté ou ramassé avant l'invoqué, puis la plus petite pile (elle libère une case
-- plus vite)
local function Better(c, b)
    if not b then return true end
    if c.req ~= b.req then return c.req > b.req end
    if c.conj ~= b.conj then return not c.conj end
    if c.count ~= b.count then return c.count < b.count end
    return c.id < b.id
end
CQ.ConsBetter = Better

-- { sorte = { id, nombre } } : le meilleur de chaque sorte
local function Scan()
    local best, mine = {}, UnitLevel("player") or 1
    local seen = {}
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] then
                seen[id] = true
                local k = KindOf(id)
                local req = ReqLevel(id)
                if k and req <= mine then
                    local c = { id = id, req = req, conj = CONJURED[id] == true, count = C_Item.GetItemCount(id) or 0 }
                    if Better(c, best[k]) then best[k] = c end
                end
            end
        end
    end
    return best
end
CQ.ConsScan = Scan

------------------------------------------------------------------ la barre
-- un fond sombre qui regroupe les boutons, et une poignée à gauche pour la déplacer (vu le 20/12 : sans
-- fond la barre se perdait dans le décor, et les boutons la couvraient en entier, donc « Alt + glisser »
-- n'avait aucune prise)
local PAD, GRIP, GAP = 4, 10, 4
local FIRST = PAD + GRIP + GAP          -- où commence le premier bouton
local bar = CreateFrame("Frame", "ChillQuestConsBar", UIParent)
bar:SetSize(FIRST + SIZE + PAD, SIZE + 2 * PAD)
bar:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 180)
bar:Hide()
if CQ.Movable then CQ.Movable(bar, "consbar", true) end

local bg = bar:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.55)
if CQ.Dress then CQ.Dress(bg, 0.75) end      -- allure commune (24/12)

local grip = CreateFrame("Frame", nil, bar)
grip:SetPoint("TOPLEFT", PAD, -PAD)
grip:SetPoint("BOTTOMLEFT", PAD, PAD)
grip:SetWidth(GRIP)
grip:EnableMouse(true)
grip:RegisterForDrag("LeftButton")
for row = 1, 4 do                        -- quatre paires de points, comme une poignée
    for col = 0, 1 do
        local dot = grip:CreateTexture(nil, "ARTWORK")
        dot:SetColorTexture(1, 0.82, 0, 0.8)
        dot:SetSize(2, 2)
        dot:SetPoint("CENTER", grip, "CENTER", col * 4 - 2, (row - 2.5) * 5)
    end
end
grip:SetScript("OnDragStart", function()
    local start = bar:GetScript("OnDragStart")       -- celui de Movable : respecte « éléments verrouillés »
    if start then start(bar) else bar:StartMoving() end
end)
grip:SetScript("OnDragStop", function()
    local stop = bar:GetScript("OnDragStop")         -- celui de Movable : garde la nouvelle place
    if stop then stop(bar) else bar:StopMovingOrSizing() end
end)
grip:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(T("Barre des consommables", "Consumables bar"))
    GameTooltip:AddLine(T("Glisser ici pour la déplacer.", "Drag here to move it."), 1, 1, 1)
    GameTooltip:Show()
end)
grip:SetScript("OnLeave", function() GameTooltip:Hide() end)

-- un trait entre les objets et les sorts du mage (demandé le 20/12)
local SEP = 9                            -- place prise par le trait (avec ses marges)
local sep = bar:CreateTexture(nil, "ARTWORK")
sep:SetColorTexture(1, 0.82, 0, 0.9)
sep:SetWidth(2)
sep:Hide()

local buttons = {}
local function Button(i)
    local b = buttons[i]
    if b then return b end
    b = CreateFrame("Button", "ChillQuestConsButton" .. i, bar, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.count = b:CreateFontString(nil, "OVERLAY")
    b.count:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    -- la recharge (vu le 28/12 : après une potion, rien ne disait quand reboire)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, b, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints()
        if cd.SetHideCountdownNumbers then pcall(cd.SetHideCountdownNumbers, cd, false) end
        b.cooldown = cd
    end
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if self.item then GameTooltip:SetItemByID(self.item) elseif self.spell then GameTooltip:SetSpellByID(self.spell) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    buttons[i] = b
    return b
end

-- permis en combat : la roue n'est pas un bouton protégé ; valeurs passées telles quelles au jeu
local function Cooldowns()
    local get = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
    if not get then return end
    for _, b in ipairs(buttons) do
        if b.cooldown then
            if b.item and b:IsShown() then
                local ok, start, duration = pcall(get, b.item)
                if ok then pcall(b.cooldown.SetCooldown, b.cooldown, start, duration) end
            else
                pcall(b.cooldown.SetCooldown, b.cooldown, 0, 0)
            end
        end
    end
end

local dirty = false
local function Refresh()
    if Busy() then dirty = true return end
    dirty = false
    if not Active() then bar:Hide() return end
    local list = {}
    local best = Scan()
    for _, k in ipairs(KINDS) do
        local b = best[k]
        if b then list[#list + 1] = { item = b.id, count = b.count } end
    end
    -- la pierre de foyer, après les objets (demandé le 01/01 : tout ce qui sauve au même endroit)
    if DB.cons.hearth ~= false and (C_Item.GetItemCount and C_Item.GetItemCount(6948) or 0) > 0 then
        list[#list + 1] = { item = 6948 }
    end
    local _, class = UnitClass("player")
    if class == "MAGE" and DB.cons.mage then
        for _, key in ipairs({ "water", "food" }) do
            local sid = CONJURE[key]
            local known = IsSpellKnown and IsSpellKnown(sid)
            if known then list[#list + 1] = { spell = sid, mage = true } end
        end
        -- gemmes de mana (demandé le 20/12) : la gemme si elle est dans les sacs (un clic la boit), sinon
        -- son sort d'invocation, en gris (un clic la fabrique)
        for _, g in ipairs(GEMS) do
            local n = C_Item.GetItemCount and C_Item.GetItemCount(g.item) or 0
            if n > 0 then
                list[#list + 1] = { item = g.item, count = n > 1 and n or nil, mage = true }
            elseif KnowsSpell(g.spell, T(g.fr, g.en)) then
                list[#list + 1] = { spell = g.spell, spellName = T(g.fr, g.en), gemItem = g.item, missing = true, mage = true }
            end
        end
    end
    local x = FIRST
    sep:Hide()
    for i, e in ipairs(list) do
        if e.mage and i > 1 and not list[i - 1].mage then    -- première case du mage après les objets : le trait
            sep:ClearAllPoints()
            sep:SetPoint("TOPLEFT", bar, "TOPLEFT", x - GAP + math.floor(SEP / 2), -PAD - 2)
            sep:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", x - GAP + math.floor(SEP / 2), PAD + 2)
            sep:Show()
            x = x + SEP - GAP
        end
        local b = Button(i)
        b.item, b.spell = e.item, e.spell
        if e.item then
            b:SetAttribute("type", "item")
            b:SetAttribute("item", "item:" .. e.item)
            b.icon:SetTexture(C_Item.GetItemIconByID(e.item))
            b.count:SetText(e.count or "")
        else
            local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(e.spell)
            b:SetAttribute("type", "spell")
            b:SetAttribute("spell", name or e.spellName or e.spell)  -- par le nom : le jeu prend le plus haut rang
            local tex = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(e.spell)
            if not tex and e.missing then tex = C_Item.GetItemIconByID(e.gemItem or 0) end
            b.icon:SetTexture(tex)
            b.count:SetText("")
        end
        if b.icon.SetDesaturated then b.icon:SetDesaturated(e.missing and true or false) end
        b:ClearAllPoints()
        b:SetPoint("LEFT", bar, "LEFT", x, 0)
        b:Show()
        x = x + SIZE + GAP
    end
    for i = #list + 1, #buttons do buttons[i]:Hide() end
    bar:SetWidth(math.max(FIRST + SIZE, x - GAP) + PAD)
    bar:SetShown(#list > 0)
    Cooldowns()
end
CQ.UpdateConsBar = function() safe("consommables", Refresh) end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED" }) do
    pcall(ev.RegisterEvent, ev, e)
end
pcall(ev.RegisterEvent, ev, "BAG_UPDATE_COOLDOWN")
ev:SetScript("OnEvent", CQ.Auto(function(_, event)
    if event == "BAG_UPDATE_COOLDOWN" then
        if bar:IsShown() then safe("consommables", Cooldowns) end
        return
    end
    if event == "PLAYER_REGEN_ENABLED" and not dirty then return end
    CQ.UpdateConsBar()
end))
