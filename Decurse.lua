-- ChillQuest - dissipation du groupe : un petit carré par membre (toi et ton groupe, ou tout le raid, et
-- leurs familiers), qui s'allume à la couleur du debuff quand TU peux le retirer (malédiction, poison,
-- maladie, magie). Un clic sur le carré lance le bon sort sur ce joueur : clic gauche le premier sort,
-- clic droit le second (le survol les dit).
-- Idée de Decursive (et de Decursive Forever pour ce jeu), écrite pour ChillQuest en simple : rien n'y
-- est recopié ; peu de réglages, pas de touches au choix.
--   * groupe : toi puis les 4 autres sur une ligne ; raid : jusqu'à 40, par lignes de 10 ; les familiers
--     (chasseur, démoniste...) sur les lignes du dessous, chacun sous son maître ;
--   * les carrés sont des boutons sécurisés du jeu : leurs sorts et leur place sont réglés hors combat
--     (sorts appris, passage groupe / raid : mis à jour à la sortie du combat) ; chaque carré apparaît et
--     disparaît tout seul avec son joueur, même en combat ;
--   * en combat, le jeu cache souvent les debuffs aux addons (valeurs « secrètes ») : l'affichage est
--     confié au cadre d'auras du jeu (AuraContainer), qui sait les montrer sans que l'addon les lise.
--     Sans ce cadre (autre version du jeu), on lit les debuffs quand le jeu le permet ;
--   * portée : un voile sombre et une croix rouge quand le joueur est trop loin pour ton sort (si le jeu
--     ne le dit pas, rien n'est affiché : jamais de croix au hasard) ;
--   * son : quand un autre membre reçoit un debuff que tu peux retirer (le jeu dit au moins qu'il y en a
--     un, même quand il en cache le détail) ; une fois toutes les 2 s au plus ;
--   * le carré n'existe que si ta classe connaît un sort pour retirer quelque chose ;
--   * Alt + glisser pour déplacer la barre.
-- Si Decursive ou Decursive Forever est chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, On, Tip, TipHide = CQ.T, CQ.Print, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local SIZE, GAP, PER_ROW = 30, 3, 10
local MAX = 40                                         -- joueurs ; les familiers prennent les n° 41 à 80
local FILTER = "HARMFUL|RAID_PLAYER_DISPELLABLE"      -- les debuffs que tu peux retirer
local TYPES = { "Magic", "Poison", "Disease", "Curse" } -- ordre des clics : le premier type connu = clic gauche
local SOUND_AGAIN = 2

-- sorts (rang 1) ; on lance par le nom : le rang le plus haut que tu connais. better = remplace l'autre
local SPELLS = {
    DRUID = { { id = 2782, types = { "Curse" } }, { id = 8946, types = { "Poison" } },
              { id = 2893, types = { "Poison" }, better = 8946 } },
    MAGE = { { id = 475, types = { "Curse" } } },
    PALADIN = { { id = 1152, types = { "Poison", "Disease" } },
                { id = 4987, types = { "Magic", "Poison", "Disease" }, better = 1152 } },
    PRIEST = { { id = 527, types = { "Magic" } }, { id = 528, types = { "Disease" } },
               { id = 552, types = { "Disease" }, better = 528 } },
    SHAMAN = { { id = 526, types = { "Poison" } }, { id = 2870, types = { "Disease" } } },
}

local function Busy() return InCombatLockdown and InCombatLockdown() end

local Plain = CQ.Plain                 -- valeur lisible (ni « secrète » ni interdite) : ChillQuest.lua

local function Deferred()
    return CQ.AddOnLoaded("Decursive") or CQ.AddOnLoaded("DecursiveForever")
end

local function Knows(id)
    -- (pas ipairs : une fonction absente laisserait un trou qui arrêterait la boucle)
    local fns = { C_SpellBook and C_SpellBook.IsSpellInSpellBook or false, IsPlayerSpell or false, IsSpellKnown or false }
    for k = 1, 3 do
        local fn = fns[k]
        if fn then
            local ok, yes = pcall(fn, id)
            if ok and yes then return true end
        end
    end
    return false
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(id)
        if type(info) == "table" and info.name then return info.name end
    end
    if C_Spell and C_Spell.GetSpellName then
        local name = C_Spell.GetSpellName(id)
        if name then return name end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

-- les sorts que tu connais : { { name, types = { [type] = true } }, ... } dans l'ordre des clics
local function KnownCures()
    local _, class = UnitClass("player")
    local list, replaced = {}, {}
    for _, s in ipairs(SPELLS[class] or {}) do
        if s.better and Knows(s.id) then replaced[s.better] = true end
    end
    for _, s in ipairs(SPELLS[class] or {}) do
        if not replaced[s.id] and Knows(s.id) then
            local name = SpellName(s.id)
            if name then
                local set = {}
                for _, t in ipairs(s.types) do set[t] = true end
                list[#list + 1] = { name = name, types = set }
            end
        end
    end
    local function rank(c) for i, t in ipairs(TYPES) do if c.types[t] then return i end end return 99 end
    table.sort(list, function(a, b) return rank(a) < rank(b) end)
    return list
end

------------------------------------------------------------------ les carrés
local holder = CreateFrame("Frame", "ChillQuestDecurse", UIParent)
holder:SetSize(5 * (SIZE + GAP) - GAP, SIZE)
holder:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 240, -110)
holder:Hide()
if CQ.Movable then CQ.Movable(holder, "decurse", true) end

local tiles, cures, typesKnown = {}, {}, {}
local raidMode                                   -- dernier rangement : true raid, false groupe

-- prénom court (5 lettres), sans couper un caractère accentué
local function Short(name)
    if type(name) ~= "string" then return "" end
    local out, n = {}, 0
    for ch in name:gmatch("[%z\1-\127\194-\244][\128-\191]*") do
        n = n + 1
        if n > 5 then break end
        out[n] = ch
    end
    return table.concat(out)
end

local function NativeAuras(tile)
    if not (Enum and Enum.CustomAuraButtonDispelTypeTextureStyle) then return nil end
    local ok, aura = pcall(CreateFrame, "AuraContainer", nil, tile, "CustomAuraContainerTemplate")
    if not ok or not aura or not aura.AddAuraSlot then return nil end
    aura:SetPoint("CENTER")
    aura:SetSize(16, 16)
    local okSlot = pcall(aura.AddAuraSlot, aura, "cure", FILTER, {
        candidateFilters = { includeDispelTypes = {} },
        initializeFrame = function(button)
            button:SetSize(16, 16)
            button:SetPoint("CENTER", tile, "CENTER", 0, 2)
            button:EnableMouse(false)                 -- le clic reste au carré (bouton sécurisé)
            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetAllPoints()
            if button.SetIcon then button:SetIcon(icon) end
            if button.AddDispelTypeTexture then
                -- fond du carré à la couleur du type de debuff, dessiné par le jeu (marche en combat)
                local glow = button:CreateTexture(nil, "BACKGROUND", nil, 1)
                glow:SetPoint("TOPLEFT", tile, "TOPLEFT", 2, -2)
                glow:SetPoint("BOTTOMRIGHT", tile, "BOTTOMRIGHT", -2, 2)
                glow:SetTexture("Interface\\Buttons\\WHITE8X8")
                glow:SetAlpha(0.6)
                local style = Enum.CustomAuraButtonDispelTypeTextureStyle
                pcall(button.AddDispelTypeTexture, button, glow,
                    { showWhenHarmful = true, showWhenHelpful = false, style = style.PreserveAsset })
                local border = button:CreateTexture(nil, "OVERLAY")
                border:SetAllPoints()
                pcall(button.AddDispelTypeTexture, button, border,
                    { showWhenHarmful = true, showWhenHelpful = false, style = style.BorderWithIcon })
            end
        end,
    })
    if not okSlot then aura:Hide() return nil end
    pcall(aura.SetAuraSlotEnabled, aura, "cure", false)
    return aura
end

local function NewTile(i)
    local b = CreateFrame("Button", "ChillQuestDecurse" .. i, holder, "SecureActionButtonTemplate")
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("checkselfcast", false)
    b:SetAttribute("checkfocuscast", false)
    b.index = i
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0, 0, 0, 0.75)
    if CQ.Edge then CQ.Edge(b, 0.45, 0.42, 0.36, 0.9, 8, 2) end      -- allure commune (24/12) : liseré fin
    b.fill = b:CreateTexture(nil, "BORDER")       -- couleur du debuff, quand on peut la lire nous-mêmes
    b.fill:SetPoint("TOPLEFT", 2, -2)
    b.fill:SetPoint("BOTTOMRIGHT", -2, 2)
    b.fill:SetColorTexture(1, 1, 1, 1)
    b.fill:Hide()
    -- demandé le 24/12 : plus voyant. Un cadre jaune vif qui clignote autour du carré touché (une
    -- animation du jeu : rien ne tourne en Lua), un peu plus grand que le carré.
    b.alert = CreateFrame("Frame", nil, b)
    b.alert:SetPoint("TOPLEFT", -4, 4)
    b.alert:SetPoint("BOTTOMRIGHT", 4, -4)
    b.alert:SetFrameLevel(b:GetFrameLevel() + 5)
    for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT", 0, 3 }, { "BOTTOMLEFT", "BOTTOMRIGHT", 0, 3 },
                         { "TOPLEFT", "BOTTOMLEFT", 3, 0 }, { "TOPRIGHT", "BOTTOMRIGHT", 3, 0 } }) do
        local t = b.alert:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.9, 0.1, 1)
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] > 0 then t:SetWidth(e[3]) else t:SetHeight(e[4]) end
    end
    b.alert.anim = b.alert:CreateAnimationGroup()
    b.alert.anim:SetLooping("BOUNCE")
    local a = b.alert.anim:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.15)
    a:SetDuration(0.35)
    b.alert:Hide()
    b.aura = NativeAuras(b)
    -- voile « hors de portée » : un cadre à part, sans souris, au-dessus de tout
    b.range = CreateFrame("Frame", nil, b)
    b.range:SetAllPoints()
    b.range:SetFrameLevel(b:GetFrameLevel() + 20)
    b.range:EnableMouse(false)
    local shade = b.range:CreateTexture(nil, "OVERLAY")
    shade:SetPoint("TOPLEFT", 2, -2)
    shade:SetPoint("BOTTOMRIGHT", -2, 2)
    shade:SetColorTexture(0, 0, 0, 0.65)
    local cross = b.range:CreateFontString(nil, "OVERLAY")
    cross:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    cross:SetPoint("CENTER", 0, 2)
    cross:SetText("×")
    cross:SetTextColor(1, 0.3, 0.3)
    b.range:SetAlpha(0)
    b.nameHolder = CreateFrame("Frame", nil, b)            -- le nom au-dessus du voile : toujours lisible
    b.nameHolder:SetAllPoints()
    b.nameHolder:SetFrameLevel(b:GetFrameLevel() + 21)
    b.nameHolder:EnableMouse(false)
    b.name = b.nameHolder:CreateFontString(nil, "OVERLAY")
    b.name:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
    b.name:SetPoint("BOTTOM", b, "BOTTOM", 0, 2)
    b:SetScript("OnEnter", function(self)
        local unit = self:GetAttribute("unit")
        local who = unit and UnitName(unit)
        Tip(self, Plain(who) and who or unit, 1, 0.82, 0)
        if cures[1] then GameTooltip:AddLine(T("Clic gauche : ", "Left click: ") .. cures[1].name, 1, 1, 1) end
        if cures[2] then GameTooltip:AddLine(T("Clic droit : ", "Right click: ") .. cures[2].name, 1, 1, 1) end
        GameTooltip:AddLine(T("Le carré s'allume quand tu peux retirer un debuff. Se déplace avec l'ancre au coin.",
            "The square lights up when you can remove a debuff. Move it with the corner anchor."), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", TipHide)
    -- Alt + glisser un carré déplace toute la barre (hors combat : elle porte des boutons sécurisés)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function()
        if not Busy() and IsAltKeyDown and IsAltKeyDown() then holder:StartMoving() end
    end)
    b:SetScript("OnDragStop", function()
        local stop = holder:GetScript("OnDragStop")
        if stop then stop(holder) else holder:StopMovingOrSizing() end
    end)
    if RegisterUnitWatch then RegisterUnitWatch(b) end   -- se montre / se cache avec le joueur, même en combat
    return b
end

-- le joueur suivi par le carré n° i (nil : aucun)
local function UnitFor(i, raid)
    local pet = i > MAX
    local n = pet and i - MAX or i
    if pet and not DB.decurse.pets then return nil end
    if raid then return (pet and "raidpet" or "raid") .. n end
    if n > 5 then return nil end
    if n == 1 then return pet and "pet" or "player" end
    return (pet and "partypet" or "party") .. (n - 1)
end

local function Active()
    return DB ~= nil and DB.decurse.on and not Deferred() and #cures > 0
end

-- régler les sorts, les joueurs et la place des carrés (hors combat seulement : boutons sécurisés)
local pending = false
local function Setup()
    if Busy() then pending = true return end
    pending = false
    if Deferred() then holder:Hide() return end
    cures = KnownCures()
    typesKnown = {}
    for _, c in ipairs(cures) do for t in pairs(c.types) do typesKnown[t] = true end end
    if #cures == 0 then                                    -- plus de sort (ou jamais eu) : carrés sans action
        for _, b in ipairs(tiles) do
            for k = 1, 2 do b:SetAttribute("type" .. k, nil) b:SetAttribute("macrotext" .. k, nil) end
        end
        holder:Hide()
        return
    end
    if #tiles == 0 then for i = 1, 2 * MAX do tiles[i] = NewTile(i) end end
    local raid = IsInRaid and IsInRaid() or false
    raidMode = raid
    local rows = raid and MAX / PER_ROW or 1               -- lignes des joueurs ; les familiers dessous
    for i, b in ipairs(tiles) do
        local unit = UnitFor(i, raid)
        local n = i > MAX and i - MAX or i
        local row = math.floor((n - 1) / PER_ROW) + (i > MAX and rows or 0)
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", holder, "TOPLEFT", ((n - 1) % PER_ROW) * (SIZE + GAP), -row * (SIZE + GAP))
        b:SetAttribute("unit", unit)
        for k = 1, 2 do
            local c = cures[k] or cures[1]
            local macro = (unit and c) and ("/cast [@" .. unit .. ",help,nodead] " .. c.name) or nil
            b:SetAttribute("type" .. k, macro and "macro" or nil)
            b:SetAttribute("macrotext" .. k, macro)
        end
        if b.aura then
            if unit and b.aura.SetUnit then pcall(b.aura.SetUnit, b.aura, unit) end
            pcall(b.aura.SetAuraSlotCandidateFilters, b.aura, "cure", { includeDispelTypes = typesKnown })
            pcall(b.aura.SetAuraSlotEnabled, b.aura, "cure", unit ~= nil and next(typesKnown) ~= nil)
        end
        if not unit then b:Hide() end
    end
    local cols = raid and PER_ROW or 5
    holder:SetSize(cols * (SIZE + GAP) - GAP, (rows * 2) * (SIZE + GAP) - GAP)
    holder:SetScale(DB.decurse.scale or 1)
    if Active() then holder:Show() else holder:Hide() end
end

------------------------------------------------------------------ affichage, portée, son
-- un debuff que tu peux retirer sur ce joueur ? true / false ; nil si le jeu ne dit rien.
-- Même caché (« secret »), un debuff présent n'est pas « rien » : on sait qu'il y en a un.
local function Afflicted(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, 1, FILTER)
    if not ok then return nil end
    if issecretvalue and issecretvalue(aura) then return true end
    return aura ~= nil
end

-- couleur du debuff, quand le jeu laisse lire (sans cadre d'auras du jeu)
local function ReadColor(unit)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    for i = 1, 40 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HARMFUL")
        if not ok or not Plain(aura) or type(aura) ~= "table" then return nil end
        local kind = aura.dispelName
        if Plain(kind) and type(kind) == "string" and typesKnown[kind] then
            return (DebuffTypeColor and DebuffTypeColor[kind]) or { r = 1, g = 1, b = 1 }
        end
    end
end

local had, lastSound = {}, 0
local function Paint(b)
    local unit = b:GetAttribute("unit")
    if not unit then return end
    local who = UnitName(unit)
    b.name:SetText(Plain(who) and Short(who) or "")
    if not b.aura then
        local color = ReadColor(unit)
        if color then b.fill:SetVertexColor(color.r, color.g, color.b) b.fill:SetAlpha(0.6) b.fill:Show()
        else b.fill:Hide() end
    end
    -- son : un autre membre vient d'être touché par un debuff que tu peux retirer
    local now = Afflicted(unit)
    if b.alert then
        if now == true then
            if not b.alert:IsShown() then b.alert:Show() b.alert.anim:Play() end
        elseif now == false then
            b.alert.anim:Stop() b.alert:Hide()
        end
    end
    if now == true and had[unit] == false and unit ~= "player" and UnitExists(unit) and GetTime() - lastSound >= SOUND_AGAIN then
        lastSound = GetTime()
        if DB.decurse.shout ~= false and CQ.Shout then
            -- le gros texte au centre (Assist.lua) ; Shout joue aussi le son, si le son est allumé
            CQ.Shout(string.format(T("%s : à dissiper ! (clique son carré)", "%s: dispel! (click their square)"),
                Plain(who) and who or "?"), 1, 0.9, 0.2, 2.5, nil, nil, not DB.decurse.sound)
        elseif DB.decurse.sound and DB.sound ~= false and PlaySound then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959)
        end
    end
    if now ~= nil then had[unit] = now end
end

local function PaintAll()
    if not holder:IsShown() then return end
    for _, b in ipairs(tiles) do if b:IsShown() then pcall(Paint, b) end end
end

-- portée du sort : true, false, ou nil (le jeu ne dit pas : on n'affiche rien)
local function InRange(unit)
    local c = cures[1]
    if not c or unit == "player" then return nil end
    local ok, r = pcall(function()
        if C_Spell and C_Spell.IsSpellInRange then return C_Spell.IsSpellInRange(c.name, unit) end
        if IsSpellInRange then return IsSpellInRange(c.name, unit) end
    end)
    if not ok or not Plain(r) then return nil end
    if r == true or r == 1 then return true end
    if r == false or r == 0 then return false end
    return nil
end

local elapsed = 0
holder:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.5 then return end
    elapsed = 0
    for _, b in ipairs(tiles) do
        if b:IsShown() then
            local unit = b:GetAttribute("unit")
            b.range:SetAlpha((unit and InRange(unit) == false) and 1 or 0)
        end
    end
end)

local watch = CreateFrame("Frame")
watch:RegisterEvent("UNIT_AURA")
watch:SetScript("OnEvent", CQ.Auto(function(_, _, unit)
    if not holder:IsShown() then return end
    for _, b in ipairs(tiles) do
        if b:IsShown() and b:GetAttribute("unit") == unit then pcall(Paint, b) end
    end
end))

local function Roster()
    -- passage groupe / raid : les carrés changent de joueurs (hors combat), sinon on redessine
    local raid = IsInRaid and IsInRaid() or false
    if raid ~= raidMode or #tiles == 0 then CQ.safe("dissipation", Setup) end
    had = {}
    C_Timer.After(0.2, PaintAll)
end

On("PLAYER_LOGIN", function() C_Timer.After(2, function() CQ.safe("dissipation", Setup) PaintAll() end) end)
On("SPELLS_CHANGED", function() CQ.safe("dissipation", Setup) end)
On("GROUP_ROSTER_UPDATE", Roster)
On("UNIT_PET", function() C_Timer.After(0.2, PaintAll) end)
On("PLAYER_ENTERING_WORLD", PaintAll)
On("PLAYER_REGEN_ENABLED", function() if pending then CQ.safe("dissipation", Setup) end PaintAll() end)

-- /chill dissipation [son | familiers] : allume ou éteint
local function DecurseCommand(arg)
    local function yes(v) return v and T("|cff55ff55oui|r", "|cff55ff55yes|r") or T("|cffff5555non|r", "|cffff5555no|r") end
    if arg == "son" or arg == "sound" then
        DB.decurse.sound = not DB.decurse.sound
    elseif arg == "familiers" or arg == "familier" or arg == "pets" or arg == "pet" then
        DB.decurse.pets = not DB.decurse.pets
        Setup()
    else
        DB.decurse.on = not DB.decurse.on
        Setup()
    end
    Print(string.format(T("Dissipation du groupe : %s (son : %s, familiers : %s).", "Group dispel: %s (sound: %s, pets: %s)."),
        yes(DB.decurse.on), yes(DB.decurse.sound), yes(DB.decurse.pets)))
    local names = {}
    for _, c in ipairs(cures) do names[#names + 1] = c.name end
    if Deferred() then
        Print(T("Decursive est chargé : ChillQuest lui laisse la dissipation.", "Decursive is loaded: ChillQuest leaves dispelling to it."))
    elseif #names == 0 then
        Print(T("Ta classe ne connaît pas encore de sort pour retirer un debuff.", "Your class doesn't know a spell to remove debuffs yet."))
    else
        Print(T("Sorts : ", "Spells: ") .. table.concat(names, ", "))
    end
end

CQ.DecurseCommand, CQ.UpdateDecurse = DecurseCommand, Setup
