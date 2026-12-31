-- ChillQuest - rappel de buffs : hors combat, une icône apparaît quand un buff de ta classe manque ou va
-- bientôt finir (mage : Intelligence des Arcanes, armure...), ou quand ton arme n'a plus son enchantement
-- (poisons du voleur, armes du chaman). Un clic sur l'icône le lance. Aussi : la détection (plantes,
-- Idées de SmartBuff et de vanThosBuffReminder, écrites pour ChillQuest en simple (rien n'y est recopié) :
-- seulement tes propres buffs, sans réglage par groupe, sans consommables.
--   * un « groupe » = des buffs qui se remplacent (une seule armure de mage à la fois) : si l'un d'eux est
--     sur toi, rien ne manque ; sinon on propose le premier de la liste que tu connais ;
--   * « bientôt fini » : moins de 60 s sur un buff d'au moins 5 minutes (ou un poison) ;
--   * le sort est lancé par son nom, donc au rang le plus haut que tu connais ; un poison : le meilleur de
--     tes sacs, posé sur l'arme (macro « /use poison » puis « /use 16 ») ;
--   * l'icône est un bouton sécurisé du jeu : elle n'est ni montrée, ni cachée, ni changée en combat
--     (elle se cache quand le combat commence) ;
--   * rien en monture, en vol, mort ou fantôme.
-- Le jeu peut cacher les buffs dans certaines situations : si on ne peut pas les lire, on ne rappelle rien.
-- Si SmartBuff est encore chargé, ChillQuest le laisse faire.
local ADDON, CQ = ...
local C_Timer = CQ.Timer        -- garde « message automatique » (tchat silencieux)
local T, Print, safe, On, Tip, TipHide = CQ.T, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local SOON, LONG = 60, 300          -- « bientôt fini » : moins de 60 s, sur un buff d'au moins 5 min

-- numéros de sorts (rang 1) ; have = ceux qui comptent comme « déjà là », cast = à lancer, dans l'ordre ;
-- weapon = enchantement d'arme (16 : main droite, 17 : main gauche) : cast = sorts, items = objets (poisons)
local INSTANT = { 8928, 8927, 8926, 6950, 6949, 6947 }      -- poisons instantanés, du meilleur au premier
local DEADLY = { 8985, 8984, 2893, 2892 }                    -- poisons mortels
-- démoniste : pierres de soins et d'âme (objets créés), démons du plus utile au plus simple
local HEALTHSTONES = { 5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012, 19013 }
local SOULSTONES = { 5232, 16892, 16893, 16895, 16896 }
local IMP, SHARD = 688, 6265
local GROUPS = {
    WARRIOR = {
        -- Cri de guerre : seulement quand tu as la rage pour le lancer
        { have = { 6673 }, cast = { 6673 }, rage = 10 },
    },
    MAGE = {
        -- Intelligence / Illumination des Arcanes. L'élixir « Intelligence supérieure » (+25) ne se cumule pas
        -- et passe devant (vu en jeu le 31/12) : pas d'alerte, sauf avec le rang 5 (+31), plus fort que lui
        { have = { 1459, 23028 }, cast = { 1459 }, stronger = 11396, unless = 10157 },
        { have = { 7302, 168, 6117 }, cast = { 7302, 168, 6117 } },        -- Armure de glace, de givre, du mage
        -- Barrière de glace (demandé le 24/12) : un bouclier d'1 min, 30 s de recharge. Rappelé seulement
        -- quand il manque et que le sort est prêt (jamais « bientôt fini »). Option « Rappeler Barrière de glace ».
        { have = { 11426 }, cast = { 11426 }, short = true, opt = "barrier" },
    },
    PRIEST = {
        { have = { 1243, 21562 }, cast = { 1243 } },                       -- Robustesse / Prière de robustesse
        { have = { 588 }, cast = { 588 } },                                -- Feu intérieur
    },
    DRUID = {
        { have = { 1126, 21849 }, cast = { 1126 } },                       -- Marque / Don du fauve
    },
    WARLOCK = {
        { have = { 706, 687 }, cast = { 706, 687 } },                      -- Armure démoniaque, Peau de démon
        { pet = true, cast = { 691, 712, 697, IMP } },                    -- aucun démon sorti
        { make = 6201, items = HEALTHSTONES },                             -- pierre de soins
        { make = 693, items = SOULSTONES },                                -- pierre d'âme
    },
    HUNTER = {
        { have = { 13165, 13163, 5118, 13159, 20043, 13161 }, cast = { 13165, 13163 } }, -- un aspect (tous comptent)
    },
    SHAMAN = {
        { have = { 324 }, cast = { 324 } },                                -- Bouclier de foudre
        { weapon = 16, cast = { 8232, 8024, 8017 } },                      -- Furie-des-vents, Langue de feu, Croque-roc
    },
    PALADIN = {
        -- une bénédiction : les simples, les « supérieures » (autres noms) et les courtes (liberté, protection)
        { have = { 19740, 19742, 20217, 19977, 1038, 20911, 25782, 25894, 25898, 25895, 25890, 25899,
                   1044, 1022, 6940 }, cast = { 19740, 19742 } },
        { have = { 465, 7294, 19746, 19876, 19888, 19891, 20218 }, cast = { 465, 7294 } }, -- une aura
    },
    ROGUE = {
        { weapon = 16, items = INSTANT },
        { weapon = 17, items = { DEADLY[1], DEADLY[2], DEADLY[3], DEADLY[4], unpack(INSTANT) } },
    },
}

local function Active() return DB ~= nil and DB.buffs.on and not CQ.AddOnLoaded("SmartBuff") end
local function Busy() return InCombatLockdown and InCombatLockdown() end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
    if GetSpellInfo then return select(3, GetSpellInfo(id)) end
end
local function ItemName(id)
    return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
end
local function ItemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
end
local function ItemCount(id)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    return fn and fn(id) or 0
end

-- le buff (par son nom) sur toi : false = absent, nombre = secondes restantes (math.huge : sans fin),
-- nil = impossible à savoir
local function AuraLeft(name)
    local data
    if C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
        local ok, d = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
        if not ok then return nil end
        data = d
    elseif AuraUtil and AuraUtil.FindAuraByName then
        local ok, n, _, _, _, duration, expires = pcall(AuraUtil.FindAuraByName, name, "player", "HELPFUL")
        if not ok then return nil end
        data = n and { duration = duration, expirationTime = expires }
    else
        return nil
    end
    if not data then return false end
    local ok, left = pcall(function()
        if not data.duration or data.duration < LONG or not data.expirationTime or data.expirationTime == 0 then
            return math.huge                                    -- sans fin, ou trop court pour en parler
        end
        return data.expirationTime - GetTime()
    end)
    return ok and left or math.huge
end

-- enchantement de l'arme : false = aucun, nombre = secondes restantes ; nil = pas d'arme dans cette main
local function WeaponLeft(slot)
    if not GetWeaponEnchantInfo then return nil end
    local item = GetInventoryItemID and GetInventoryItemID("player", slot)
    if not item then return nil end
    if slot == 17 and C_Item and C_Item.GetItemInfoInstant then
        local classID = select(6, C_Item.GetItemInfoInstant(item))
        if classID ~= 2 then return nil end                     -- bouclier, livre : pas une arme
    end
    local ok, hasMain, mainMs, _, _, hasOff, offMs = pcall(GetWeaponEnchantInfo)
    if not ok then return nil end
    local has, ms = hasMain, mainMs
    if slot == 17 then has, ms = hasOff, offMs end
    if not has then return false end
    return (ms or 0) / 1000
end

-- ce qu'il faut faire : { spell = id } ou { item = id, slot = 16 } ; why = "missing" / "soon" / "weapon" ;
-- nextCheck : dans combien de secondes un buff présent passera sous la barre des 60 s
local nextCheck
-- la rage peut être cachée aux addons (« secrète ») : dans ce cas on ne propose rien
local function HasRage(n)
    local ok, v = pcall(UnitPower, "player", 1)
    return ok and CQ.Plain(v) and type(v) == "number" and v >= n
end
-- only : ne regarder que ce groupe ; 2e valeur true : les buffs sont illisibles
local refused = {}                               -- nom du sort -> pas de rappel avant cette heure
local function Need(only)
    nextCheck = nil
    local function Watch(left)
        if left and left ~= math.huge and left > SOON then
            local d = left - SOON
            if not nextCheck or d < nextCheck then nextCheck = d end
        end
    end
    local class = select(2, UnitClass("player"))
    for _, g in ipairs(only and { only } or GROUPS[class] or {}) do
        if g.pet then
            if not (UnitExists and UnitExists("pet")) then
                for _, id in ipairs(g.cast) do
                    -- les autres démons coûtent un fragment d'âme
                    if IsPlayerSpell(id) and (id == IMP or ItemCount(SHARD) > 0) then return { spell = id, why = "pet" } end
                end
            end
        elseif g.make then
            local have = false
            for _, id in ipairs(g.items) do
                if ItemCount(id) > 0 then have = true break end
            end
            if not have and IsPlayerSpell(g.make) and ItemCount(SHARD) > 0 then return { spell = g.make, why = "make" } end
        elseif g.rage and not HasRage(g.rage) then
            -- pas assez de rage : rien à proposer
        elseif g.weapon then
            local left = WeaponLeft(g.weapon)
            if left ~= nil and (left == false or left <= SOON) then
                for _, id in ipairs(g.cast or {}) do
                    if IsPlayerSpell(id) then return { spell = id, why = left and "soon" or "weapon" } end
                end
                for _, id in ipairs(g.items or {}) do
                    if ItemCount(id) > 0 then return { item = id, slot = g.weapon, why = left and "soon" or "weapon" } end
                end
            end
            Watch(left)
        elseif g.opt and DB.buffs[g.opt] == false then
            -- éteint dans les options
        elseif g.short then
            local spell
            for _, id in ipairs(g.cast) do
                if IsPlayerSpell(id) then spell = id break end
            end
            local name = spell and SpellName(spell)
            if name then
                local left = AuraLeft(name)
                if left == nil then return nil, true end
                if not left then
                    local cd = 0
                    if C_Spell and C_Spell.GetSpellCooldown then
                        local ok, c = pcall(C_Spell.GetSpellCooldown, spell)
                        if ok and type(c) == "table" and CQ.Plain(c.startTime) and CQ.Plain(c.duration)
                            and c.startTime > 0 and c.duration > 1.5 then
                            cd = c.startTime + c.duration - GetTime()
                        end
                    end
                    if cd <= 0 then return { spell = spell, why = "missing" } end
                    Watch(cd + SOON + 0.5)                    -- revoir quand il sera prêt
                end
            end
        else
            local spell
            for _, id in ipairs(g.cast) do
                if IsPlayerSpell(id) then spell = id break end
            end
            if spell then
                local best = false
                local ids = g.have
                if g.stronger and not IsPlayerSpell(g.unless) then ids = { g.stronger, unpack(g.have) } end
                for _, id in ipairs(ids) do
                    local name = SpellName(id)
                    if name then
                        local left = AuraLeft(name)
                        if left == nil then return nil, true end  -- buffs illisibles : on ne rappelle rien
                        if left and (not best or left > best) then best = left end
                    end
                end
                -- le jeu vient de refuser ce sort (« un sort plus puissant est actif ») : on se tait un moment
                local quiet = refused[SpellName(spell) or ""]
                if quiet and quiet > GetTime() then Watch(quiet - GetTime() + SOON)
                elseif not best then return { spell = spell, why = "missing" }
                elseif best <= SOON then return { spell = spell, why = "soon" }
                else Watch(best) end
            end
        end
    end
end

------------------------------------------------------------------ détection (plantes, minerais...)
-- Le jeu l'éteint à chaque mort. Si tu connais un sort de détection et qu'aucune n'est allumée, l'icône
-- propose de la rallumer : la dernière que tu as utilisée, sinon la première de la liste que tu connais.
local TRACKING = {
    2383,   -- Découverte d'herbes (herboriste)
    2580,   -- Découverte de gisements (mineur)
    2481,   -- Découverte de trésors (nain)
    1494,   -- Pistage des bêtes (chasseur)
    19883,  -- Pistage des humanoïdes (chasseur)
    19878, 19879, 19880, 19882, 19884, 19885, 5225,   -- autres pistages (chasseur ; druide en félin)
}
local IS_TRACK = {}
for _, id in ipairs(TRACKING) do IS_TRACK[id] = true end

-- la détection allumée : numéro du sort, ou true si on sait seulement qu'il y en a une ; false = aucune ;
-- nil = le jeu ne permet pas de le savoir (on ne rappelle rien)
local function ActiveTracking()
    local mm = C_Minimap
    if mm and mm.GetNumTrackingTypes and mm.GetTrackingInfo then
        local okN, n = pcall(mm.GetNumTrackingTypes)
        if okN and type(n) == "number" then
            -- (le menu de la minicarte a aussi des suivis toujours allumés : banquier, réparateur... ; on ne
            -- compte que nos sorts de détection, par numéro ou, si le jeu ne le donne pas, par nom)
            local byName = {}
            for _, id in ipairs(TRACKING) do
                local name = SpellName(id)
                if name then byName[name] = id end
            end
            for i = 1, n do
                local ok, a, b, c, d, e, f = pcall(mm.GetTrackingInfo, i)
                if ok then
                    local name, active, spell
                    if type(a) == "table" then name, active, spell = a.name, a.active, a.spellID
                    else name, active, spell = a, c, f end
                    if active then
                        if spell and IS_TRACK[spell] then return spell end
                        if name and byName[name] then return byName[name] end
                    end
                end
            end
            return false
        end
    end
    if GetTrackingTexture then
        local ok, tex = pcall(GetTrackingTexture)
        if ok then return tex ~= nil and true or false end
    end
    return nil
end

local function TrackNeed()
    if not (DB and DB.buffs.tracking) then return nil end
    local active = ActiveTracking()
    if type(active) == "number" then DB.buffs.lastTrack = active end    -- retenue pour la prochaine fois
    if active ~= false then return nil end
    local last = DB.buffs.lastTrack
    if last and IsPlayerSpell(last) then return { spell = last, why = "track" } end
    for _, id in ipairs(TRACKING) do
        if IsPlayerSpell(id) then return { spell = id, why = "track" } end
    end
end

local function Quiet()
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if IsMounted and IsMounted() then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    return false
end

------------------------------------------------------------------ l'icône
local holder = CreateFrame("Frame", "ChillQuestBuffs", UIParent)
holder:SetSize(44, 44)
holder:SetMovable(true)
holder:SetClampedToScreen(true)

local btn = CreateFrame("Button", "ChillQuestBuffButton", holder, "SecureActionButtonTemplate")
btn:SetAllPoints()
btn:RegisterForClicks("AnyUp", "AnyDown")
btn:RegisterForDrag("LeftButton")
btn.icon = btn:CreateTexture(nil, "ARTWORK")
btn.icon:SetAllPoints()
btn.border = btn:CreateTexture(nil, "BACKGROUND")
btn.border:SetPoint("TOPLEFT", -3, 3)
btn.border:SetPoint("BOTTOMRIGHT", 3, -3)
btn.border:SetColorTexture(1, 0.82, 0, 0.9)
btn.label = btn:CreateFontString(nil, "OVERLAY")
btn.label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
btn.label:SetPoint("TOP", btn, "BOTTOM", 0, -4)
btn.label:SetTextColor(1, 0.82, 0)
holder:Hide()

btn:SetScript("OnDragStart", function()
    if DB and not DB.clock.locked and not Busy() then holder:StartMoving() end
end)
btn:SetScript("OnDragStop", function()
    holder:StopMovingOrSizing()
    if DB then CQ.SavePos(holder, DB.buffs) end
end)
btn:SetScript("OnEnter", function(self)
    if not self.cqName then return end
    Tip(self, self.cqName, 1, 0.82, 0, "ANCHOR_RIGHT")
    GameTooltip:AddLine(self.cqItem and T("Clic : le poser sur ton arme.", "Click: apply it to your weapon.")
        or T("Clic : le lancer sur toi.", "Click: cast it on yourself."), 1, 1, 1)
    if DB and not DB.clock.locked then
        GameTooltip:AddLine(T("Glisser : déplacer l'icône", "Drag: move the icon"), 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end)
btn:SetScript("OnLeave", TipHide)

-- un buff plus fort sous un autre nom (élixir, autre effet) : le jeu le dit quand on clique
local clickedAt, clickedName = -10, nil
btn:HookScript("PostClick", function(self) clickedAt, clickedName = GetTime(), self.cqName end)
On("UI_ERROR_MESSAGE", function(_, msg)
    if not (clickedName and SPELL_FAILED_AURA_BOUNCED and CQ.Plain(msg)) then return end
    if msg == SPELL_FAILED_AURA_BOUNCED and GetTime() - clickedAt < 2 then
        refused[clickedName] = GetTime() + 600
        btn:Hide()
    end
end)

local LABEL = {
    missing = { "Manque : %s", "Missing: %s" },
    soon = { "Bientôt fini : %s", "Running out: %s" },
    weapon = { "Arme : %s", "Weapon: %s" },
    track = { "Détection éteinte : %s", "Tracking off: %s" },
    pet = { "Aucun démon : %s", "No demon: %s" },
    make = { "À créer : %s", "To create: %s" },
}

------------------------------------------------------------------ combat engagé sans ses buffs (demandé le 30/12)
-- L'icône disparaît au combat (le jeu l'impose) : un grand message et un son disent ce qui manque.
local ALARM = { missing = true, weapon = true, pet = true }
local lastMissing = {}              -- par groupe : ce qui manquait au dernier regard hors combat
local function Lacking(g)
    local need, hidden = Need(g)
    if hidden then return nil, true end
    if not (need and ALARM[need.why]) then return nil end
    return need.spell and SpellName(need.spell) or need.item and (ItemName(need.item) or ("item:" .. need.item))
end
local function Remember()
    for _, g in ipairs(GROUPS[select(2, UnitClass("player"))] or {}) do
        local name, hidden = Lacking(g)
        if not hidden then lastMissing[g] = name end
    end
end
local function CombatWarn()
    if not Active() or DB.buffs.combat == false or Quiet() then return end
    local names = {}
    for _, g in ipairs(GROUPS[select(2, UnitClass("player"))] or {}) do
        local name, hidden = Lacking(g)
        if hidden then name = lastMissing[g] end      -- le jeu cache les buffs en combat
        if name then names[#names + 1] = name end
    end
    if #names == 0 then return end
    local msg = string.format(T("Combat sans : %s !", "Fighting without: %s!"), table.concat(names, ", "))
    if CQ.Toast then CQ.Toast("|cffff5555" .. msg .. "|r") end
    if DB.sound and PlaySound then pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959) end
end

local pending = false
local Soon
local recheck = 0                   -- jeton : seule la dernière vérification programmée compte
local function Update()
    if not DB then return end
    if Busy() then pending = true return end
    pending = false
    if Active() then Remember() end
    local need = not Quiet() and ((Active() and Need()) or TrackNeed())
    if nextCheck then                -- un buff passera sous les 60 s : on revient à ce moment-là
        recheck = recheck + 1
        local mine = recheck
        C_Timer.After(nextCheck + 0.5, function() if mine == recheck then Soon() end end)
    end
    local name = need and (need.spell and SpellName(need.spell) or need.item and (ItemName(need.item) or ("item:" .. need.item)))
    if not name then
        holder:Hide()
        btn.cqKey, btn.cqName, btn.cqItem = nil, nil, nil
        return
    end
    local key = (need.spell or need.item) .. ":" .. need.why
    if btn.cqKey ~= key then
        btn.cqKey, btn.cqName, btn.cqItem = key, name, need.item
        if need.spell then
            btn:SetAttribute("type", "spell")
            btn:SetAttribute("spell", name)
            btn:SetAttribute("unit", "player")
            btn:SetAttribute("macrotext", nil)
            btn.icon:SetTexture(SpellIcon(need.spell))
        else
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("spell", nil)
            btn:SetAttribute("macrotext", "/use item:" .. need.item .. "\n/use " .. need.slot)
            btn.icon:SetTexture(ItemIcon(need.item))
        end
        local l = LABEL[need.why]
        btn.label:SetText(string.format(T(l[1], l[2]), name))
    end
    holder:SetScale(DB.buffs.scale or 1)
    holder:Show()
end

------------------------------------------------------------------ tous tes buffs qui vont finir (demandé le 20/12)
-- Un message (et un petit son) quand un buff d'au moins 5 minutes passe sous le seuil, y compris ceux que les
-- autres te donnent. Une seule fois par buff ; le jeu ne prévient pas quand le temps passe, alors on
-- programme le prochain passage sous le seuil. Durées illisibles (valeurs secrètes) : rien.
local warned, expToken = {}, 0
local function LeftText(s)
    if s >= 60 then return string.format(T("%d min", "%d min"), math.floor(s / 60 + 0.5)) end
    return string.format(T("%d s", "%d s"), math.floor(s + 0.5))
end
local function WarnExpiring(name, left, icon)
    local msg = string.format(T("%s : fin dans %s", "%s: ends in %s"), name, LeftText(left))
    local ic = icon and ("|T" .. tostring(icon) .. ":16:16:0:0|t ") or ""
    if CQ.Toast then CQ.Toast("|cffffaa33" .. ic .. msg .. "|r") end
    Print("|cffffaa33" .. msg .. "|r")
    if DB.sound and DB.buffs.expireSound and PlaySound then
        pcall(PlaySound, (SOUNDKIT and SOUNDKIT.ALARM_CLOCK_WARNING_2) or 12867)
    end
end
local function CheckExpiring()
    if not (DB and DB.buffs.expire) or not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
    local lim, now = DB.buffs.expireSec or 60, GetTime()
    local nextIn, seen = nil, {}
    for i = 1, 40 do
        local okA, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if not okA or not a then break end
        local ok, left, key = pcall(function()
            if not a.duration or a.duration < LONG or not a.expirationTime or a.expirationTime == 0 then return nil end
            return a.expirationTime - now, tostring(a.name) .. ":" .. math.floor(a.expirationTime)
        end)
        if ok and left then
            seen[key] = true
            if left <= lim then
                if left > 1 and not warned[key] then
                    warned[key] = true
                    WarnExpiring(tostring(a.name), left, a.icon)
                end
            elseif not nextIn or left - lim < nextIn then
                nextIn = left - lim
            end
        end
    end
    for k in pairs(warned) do if not seen[k] then warned[k] = nil end end
    expToken = expToken + 1
    if nextIn then
        local mine = expToken
        C_Timer.After(nextIn + 0.2, function() if mine == expToken then safe("buffs finissants", CheckExpiring) end end)
    end
end
CQ.CheckExpiringBuffs = CheckExpiring

-- les changements de buffs arrivent en rafale : on regarde une fois, un instant après
local queued = false
Soon = function()
    if queued then return end
    queued = true
    C_Timer.After(0.3, function() queued = false safe("buffs", Update) safe("buffs finissants", CQ.CheckExpiringBuffs) end)
end

local function Place()
    if DB and not Busy() then CQ.ApplyPos(holder, DB.buffs) end
end

On("PLAYER_LOGIN", function() Place() C_Timer.After(3, function() safe("buffs", Update) end) end)
-- UNIT_AURA arrive des centaines de fois par seconde en groupe (tous les joueurs, toutes les plaques) :
-- un cadre à part qui ne l'écoute que pour toi (et l'équipement : enchantement d'arme posé ou fini)
local auraWatch = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_AURA", "UNIT_INVENTORY_CHANGED" }) do
    if auraWatch.RegisterUnitEvent then auraWatch:RegisterUnitEvent(e, "player") else auraWatch:RegisterEvent(e) end
end
auraWatch:SetScript("OnEvent", CQ.Auto(function(_, _, unit) if unit == "player" then Soon() end end))
On("PLAYER_REGEN_DISABLED", function()
    holder:Hide()                                                 -- dernier moment où le jeu le permet
    safe("buffs au combat", CombatWarn)
end)
On("PLAYER_REGEN_ENABLED", Soon)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED", "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_ALIVE",
                     "PLAYER_UNGHOST", "PLAYER_DEAD", "PLAYER_CONTROL_GAINED", "PLAYER_CONTROL_LOST",
                     "BAG_UPDATE_DELAYED", "MINIMAP_UPDATE_TRACKING", "UNIT_PET" }) do
    On(e, Soon)
end

-- /chill buffs : marche / arrêt ; reset : place par défaut
local function BuffsCommand(arg)
    if arg == "reset" then
        local d = CQ.defaults.buffs
        DB.buffs.point, DB.buffs.x, DB.buffs.y = d.point, d.x, d.y
        Place()
    else
        DB.buffs.on = not DB.buffs.on
        Print(T("Rappel de buffs ", "Buff reminder ") .. (DB.buffs.on and T("|cff55ff55activé|r", "|cff55ff55on|r")
            or T("|cffff5555désactivé|r", "|cffff5555off|r")))
    end
    Update()
end

CQ.BuffsCommand, CQ.UpdateBuffs, CQ.PlaceBuffs = BuffsCommand, Update, Place
CQ.BuffButton = btn
