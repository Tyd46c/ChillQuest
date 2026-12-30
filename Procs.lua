-- ChillQuest - « occasion ! » (demandé le 30/12, l'idée des alertes de WeakAuras en simple) : une grande
-- icône quand le jeu t'offre quelque chose à saisir tout de suite :
--   * un sort dont le jeu allume la bordure (Fulgurance, Riposte, Exécution...) ;
--   * un sort gratuit ou instantané (Idées claires du mage et du druide, Transe de l'ombre du démoniste).
-- Rien à régler ; un seul bouton dans les options. Si le jeu cache les buffs, rien ne s'affiche.
local ADDON, CQ = ...
local C_Timer = CQ.Timer
local T, safe, On = CQ.T, CQ.safe, CQ.On
local DB
CQ.UseDB(function(db) DB = db end)

-- numéro du buff -> ce qu'il offre
local FREE = {
    [12536] = { "Sort gratuit !", "Free spell!" },                 -- Idées claires (mage)
    [16870] = { "Sort gratuit !", "Free spell!" },                 -- Idées claires (druide)
    [17941] = { "Trait de l'ombre instantané !", "Instant Shadow Bolt!" },
}

local box = CreateFrame("Frame", "ChillQuestProc", UIParent)
box:SetSize(64, 64)
box:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
box:SetFrameStrata("HIGH")
box.icon = box:CreateTexture(nil, "ARTWORK")
box.icon:SetAllPoints()
box.text = box:CreateFontString(nil, "OVERLAY")
box.text:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
box.text:SetPoint("TOP", box, "BOTTOM", 0, -4)
box.text:SetTextColor(1, 0.82, 0)
box:Hide()
if CQ.Movable then CQ.Movable(box, "proc", true) end
if CQ.Pop then CQ.Pop(box) end

local token = 0
local function Show(icon, text)
    if not DB or DB.procs == false then return end
    token = token + 1
    local mine = token
    box.icon:SetTexture(icon)
    box.text:SetText(text)
    box:Hide()
    box:Show()
    if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960) end
    C_Timer.After(4, function() if mine == token then box:Hide() end end)
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellInfo then return select(3, GetSpellInfo(id)) end
end

On("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", function(id)
    safe("occasion", function()
        local name = CQ.Plain(id) and SpellName(id)
        if name then Show(SpellIcon(id), string.format(T("%s : maintenant !", "%s: now!"), name)) end
    end)
end)

local had = {}
local function Check()
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
    if not get then return end
    for id, text in pairs(FREE) do
        local name = SpellName(id)
        if name then
            local ok, data = pcall(get, "player", name, "HELPFUL")
            if ok then
                if data and not had[id] then Show(SpellIcon(id), T(text[1], text[2]))
                elseif not data and had[id] then box:Hide() end
                had[id] = data and true or nil
            end
        end
    end
end
-- UNIT_AURA arrive sans arrêt : un cadre à part, pour toi seulement
local watch = CreateFrame("Frame", "ChillQuestProcWatch")
if watch.RegisterUnitEvent then watch:RegisterUnitEvent("UNIT_AURA", "player") else watch:RegisterEvent("UNIT_AURA") end
watch:SetScript("OnEvent", function(_, _, unit) if unit == "player" then safe("occasion", Check) end end)
CQ.ProcCheck = Check
