-- ChillQuest - boîte aux lettres : un bouton « Tout prendre » qui récupère l'argent et les objets de
-- tous les courriers, l'un après l'autre (idée de Postal, écrite pour ChillQuest en simple).
--   * les courriers contre remboursement sont laissés (il faudrait payer) ;
--   * on prend une chose à la fois, avec une petite pause : le serveur n'aime pas les rafales ;
--   * on commence par le dernier courrier : quand un courrier vidé disparaît, les autres ne changent pas
--     de numéro ;
--   * sacs pleins : on s'arrête et on le dit ; fermer la boîte arrête aussi.
-- Si PostalForever est encore chargé, ChillQuest le laisse faire (pas deux boutons).
local ADDON, CQ = ...
local T, Print, safe, On, Tip, TipHide = CQ.T, CQ.Print, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local PAUSE = 0.6
local Mail = C_Mail or {}
local function Api(name) return Mail[name] or _G[name] end

local function Active() return DB ~= nil and DB.mail.on and not CQ.AddOnLoaded("PostalForever") end

local function Count()
    local fn = Api("GetInboxNumItems")
    return fn and (fn() or 0) or 0
end

-- en-tête d'un courrier : argent, remboursement, nombre d'objets
local function Header(i)
    local fn = Api("GetInboxHeaderInfo")
    if not fn then return nil end
    local _, _, sender, subject, money, cod, _, items, _, _, _, _, isGM = fn(i)
    return { sender = sender, subject = subject, money = money or 0, cod = cod or 0, items = items or 0, gm = isGM }
end

local function Collectable(h) return h and h.cod == 0 and not h.gm and (h.money > 0 or h.items > 0) end

-- objets encore à prendre (courriers sans remboursement)
local function ItemsLeft()
    local n = 0
    for i = 1, Count() do
        local h = Header(i)
        if h and h.cod == 0 and not h.gm then n = n + h.items end
    end
    return n
end

local function Money(c)
    if GetCoinTextureString then return GetCoinTextureString(c) end
    return string.format("%d po %d pa %d pc", math.floor(c / 10000), math.floor(c / 100) % 100, c % 100)
end

------------------------------------------------------------------ tout prendre
local running, cursor, startMoney, startItems, mailOpen = false, 0, 0, 0, false
local btn

local function Label()
    if not btn then return end
    local n = 0
    for i = 1, Count() do if Collectable(Header(i)) then n = n + 1 end end
    btn.txt:SetText(running and T("Arrêter", "Stop") or string.format(T("Tout prendre (%d)", "Take all (%d)"), n))
end

local function Finish(reason)
    if not running then return end
    running = false
    local money = math.max(0, (GetMoney() or 0) - startMoney)
    local items = math.max(0, startItems - ItemsLeft())
    if money > 0 or items > 0 then
        Print(string.format(T("Courrier : %s et %d objet(s) pris.", "Mail: %s and %d item(s) taken."), Money(money), items))
    end
    if reason then Print(reason) end
    Label()
end

local Step
local function Later() C_Timer.After(PAUSE, function() safe("courrier", Step) end) end

Step = function()
    if not running then return end
    if not mailOpen then Finish() return end
    local n = Count()
    if cursor > n then cursor = n end
    while cursor >= 1 do
        local h = Header(cursor)
        if Collectable(h) then
            if h.money > 0 then
                Api("TakeInboxMoney")(cursor)
                Later()
                return
            end
            if (CQ.FreeBagSlots and CQ.FreeBagSlots() or 1) == 0 then
                Finish("|cffff5555" .. T("Sacs pleins : le reste attend dans la boîte.", "Bags full: the rest waits in the mailbox.") .. "|r")
                return
            end
            local getItem = Api("GetInboxItem")
            for slot = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
                if getItem and getItem(cursor, slot) then
                    Api("TakeInboxItem")(cursor, slot)
                    Later()
                    return
                end
            end
        end
        cursor = cursor - 1
    end
    Finish()
end

local function TakeAll()
    if running then Finish() return end
    if not (Api("TakeInboxMoney") and Api("TakeInboxItem")) then return end
    running, cursor = true, Count()
    startMoney, startItems = GetMoney() or 0, ItemsLeft()
    Label()
    Step()
end

local function BuildButton()
    if btn then return end
    local anchor = MailFrame or InboxFrame or UIParent
    btn = CQ.MakeButton(anchor, nil, nil, 150, 0.18, 0.49, 0.29)
    btn:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 4, -30)
    btn:SetFrameStrata("HIGH")
    btn:SetScript("OnClick", function() safe("courrier", TakeAll) end)
    btn:SetScript("OnEnter", function(self)
        Tip(self, T("Tout prendre", "Take all"), 1, 0.82, 0, "ANCHOR_RIGHT")
        GameTooltip:AddLine(T("L'argent et les objets de tous les courriers.", "Money and items from every mail."), 1, 1, 1)
        GameTooltip:AddLine(T("Les courriers contre remboursement sont laissés.", "Cash-on-delivery mail is left alone."), 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", TipHide)
end

On("MAIL_SHOW", function()
    mailOpen = true
    if not Active() then if btn then btn:Hide() end return end
    BuildButton()
    btn:Show()
    Label()
end)
On("MAIL_INBOX_UPDATE", function() if mailOpen and btn and Active() then Label() end end)
On("MAIL_CLOSED", function()
    mailOpen = false
    Finish()
    if btn then btn:Hide() end
end)

CQ.MailTakeAll = TakeAll
