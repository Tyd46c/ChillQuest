-- ChillQuest - la quête lue à voix haute (demandé le 30/12, l'idée de Voiceover en simple) : un bouton sur
-- la fenêtre du donneur de quête fait lire le texte par la voix de synthèse de l'ordinateur. Recliquer, ou
-- fermer la fenêtre : la lecture s'arrête.
local ADDON, CQ = ...
local T, safe, On, Tip, TipHide = CQ.T, CQ.safe, CQ.On, CQ.Tip, CQ.TipHide
local DB
CQ.UseDB(function(db) DB = db end)

local LONG = 1500                   -- lettres au plus : un texte de quête entier
local btn, speaking

local function Shown(name) local p = _G[name] return p and p:IsShown() end
local function Get(fn) if type(fn) ~= "function" then return "" end local ok, v = pcall(fn) return ok and type(v) == "string" and v or "" end

local function Text()
    if Shown("QuestFrameRewardPanel") then return Get(GetTitleText) .. ". " .. Get(GetRewardText) end
    if Shown("QuestFrameProgressPanel") then return Get(GetTitleText) .. ". " .. Get(GetProgressText) end
    if Shown("QuestFrameGreetingPanel") then return Get(GetGreetingText) end
    return Get(GetTitleText) .. ". " .. Get(GetQuestText) .. " " .. Get(GetObjectiveText)
end

local function Stop()
    speaking = false
    if C_VoiceChat and C_VoiceChat.StopSpeakingText then pcall(C_VoiceChat.StopSpeakingText) end
end
local function Read()
    if speaking then Stop() return end
    speaking = CQ.ChatSpeak and CQ.ChatSpeak(Text(), LONG) or false
    if not speaking then
        CQ.Toast(T("La voix de synthèse n'est pas disponible.", "Text to speech is not available."))
    end
end
CQ.QuestVoiceRead = Read

local function Build()
    if btn or not (QuestFrame and CQ.MakeButton) then return end
    btn = CQ.MakeButton(QuestFrame, "Lire à voix haute", "Read aloud", 130, 0.2, 0.22, 0.34)
    btn:SetPoint("BOTTOMRIGHT", QuestFrame, "TOPRIGHT", -20, 4)
    btn:SetScript("OnClick", function() safe("lecture à voix haute", Read) end)
    btn:SetScript("OnEnter", function(self)
        Tip(self, T("Lire à voix haute", "Read aloud"), 1, 0.82, 0)
        GameTooltip:AddLine(T("Voix de synthèse de ton ordinateur. Recliquer : arrêter.",
            "Your computer's synthetic voice. Click again: stop."), 1, 1, 1, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", TipHide)
    QuestFrame:HookScript("OnShow", function() btn:SetShown(not DB or DB.questVoice ~= false) end)
    QuestFrame:HookScript("OnHide", function() if speaking then Stop() end end)
    btn:SetShown(not DB or DB.questVoice ~= false)
    CQ.QuestVoiceButton = btn
end
On("PLAYER_LOGIN", function() safe("lecture à voix haute", Build) end)
