-- "Is a recruiter online?", asked in guild chat (Recruit.lua, the how-to): La Taverne notices the
-- question and shows a line with a link; the link, like the Recruiting page's button, opens a
-- window, and its button writes the how-to in guild chat.
--
-- Only one player may write it, even when several click at once. So nobody writes on their own
-- say-so: opening the window asks for the turn on the alliance channel (RCT_ASK), heard by every
-- guild, mine included. The server hands a channel's messages to everyone in the same order,
-- my own among them, so everyone sees the same first one: that player has the turn, the others are
-- told who does. The write button only comes once my own request came back first, and nobody
-- objected for SETTLE (someone who has the turn and hears another request says so again: "held",
-- for a player who missed the first one). No answer from the channel: nothing is written.
--
--   RCT_ASK   anyone -> alliance (own guild included, there only): op = "claim" (the turn, please;
--             c: which try of mine), "held" (I have it), "free" (I'm not writing it after all,
--             c: that try), "done" (it was written lately, at: when; for someone who asks for the
--             turn because they missed it: from who wrote it at once, else from one who knows),
--             "page" (I asked in chat, and my La Taverne shows me the Recruiting page)
local ADDON, ns = ...
ns.PerfMark("RecruitAsk")
local Recruit = ns.Recruit
local when = ns.WhenOn(Recruit)
local L = ns.L

local CLAIM_FOR = 60    -- the turn is theirs this long at most (they closed the game...)
local WRITE_FOR = 45    -- the window closes after this long: well before the others stop waiting
local ECHO_WAIT = 8     -- my own request not back by then: the channel doesn't work now
local SETTLE = 3        -- after it came back first: time for an objection
local NOTICE_AGAIN = 120 -- one line about a question per this long
local TELLS_ITSELF = "2.0.0-alpha2" -- since then, who asks may be shown the Recruiting page, and says so ("page")
local TELL_WAIT = 2.5   -- time for that to come
local LONGEST = 160     -- a longer line isn't that question

-- The question -------------------------------------------------------------------------------

local function Set(words)
    local set = {}
    for word in words:gmatch("%S+") do set[word] = true end
    return set
end
-- (as FoldText leaves them: no capitals, no accents, apostrophes and hyphens as spaces)
local RECRUITER = Set("recruteur recruteurs recruteuse recruteuses recruiter recruiters")
local INVITE = Set("inv invit invite invites inviter invitez invited invitation add ajouter recruter recruit")
local GINVITE = Set("ginv ginvite ginviter")
local ALT = Set("alt alts reroll rerolls mule mules twink twinks toon toons perso persos personnage personnages character char")
local MINE = Set("mon ma mes my")
local THEIRS = Set("ton ta tes votre vos your his her their son leur leurs")
local GUILD = Set("guild guilde")
local GROUP = Set("groupe group grp gr raid donjon dungeon dj party bg instance")
local ASK = Set("? any qui who qqn qqun quelqu anyone someone somebody cherche besoin need looking lf there svp stp pls plz please "
    .. "peut peux peuvent pourrait possible can could dispo disponible available ligne online faudrait aimerais voudrais voudrait veux want "
    .. "demande demander recherche cherchent trouver trouve find ou where faut faudra aide help get")
-- Offers, thanks and stories, not questions.
local NOT = { "suis recruteur", "suis recruteuse", "am a recruiter", "m a recruiter", "je peux inviter", "je peux recruter",
    "i can invite", "i can recruit", "ai invite", "a invite", "ont invite", "invited", "ete invite", "est invite", "merci au", "merci aux", "thanks to",
    "if you need", "if anyone needs", "if someone needs", "si vous cherchez", "si tu cherches", "si vous avez besoin", "si tu as besoin",
    "si quelqu un cherche" }
-- ... and these, in a line that asks nothing ("merci recruteur", "recruiter here").
local THANKS = Set("merci mercii thanks thank thx ty gg bravo welcome bienvenue here ici")

-- ... unless they're in one of these ("can I get a invite", "est-ce que je peux inviter mon alt").
local UNLESS = {
    ["a invite"] = { "get a invite", "need a invite", "needs a invite", "want a invite", "wants a invite", "have a invite",
        "for a invite", "me a invite" },
    ["invited"] = { "be invited", "get invited", "getting invited" },
    ["je peux inviter"] = { "est ce que je peux inviter", "comment je peux inviter" },
}
local CAN_I = Set("je i") -- (such a phrase about my own alt, with a question mark, is a question too)

-- Is that line someone looking for a recruiter, or asking to get their alt into the guild?
function Recruit.IsAsking(text)
    if type(text) ~= "string" or #text > LONGEST then return false end
    text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|H.-|h.-|h", " "):gsub("|r", "")
    text = " " .. ns.FoldText(text):gsub("%?", " ? "):gsub("[^%w%?]+", " ") .. " "
    local function Has(set)
        for word in text:gmatch("%S+") do if set[word] then return true end end
        return false
    end
    local function Says(phrase) return text:find(" " .. phrase .. " ", 1, true) ~= nil end
    local mineAsked = Says("?") and Has(MINE)
    for _, phrase in ipairs(NOT) do
        if Says(phrase) then
            local asked = mineAsked and CAN_I[phrase:match("^%S+")]
            for _, longer in ipairs(UNLESS[phrase] or {}) do asked = asked or Says(longer) end
            if not asked then return false end
        end
    end
    local ask, mine = Has(ASK) or text:find(" y a ", 1, true) ~= nil, Has(MINE)
    if Has(THANKS) and not ask then return false end
    -- (a recruiter: asked for, for an alt, or hardly anything else in the line: "recruteur alt")
    if Has(RECRUITER) then return ask or Has(ALT) or select(2, text:gsub("%S+", "")) <= 3 end
    if not (Has(INVITE) or Has(GINVITE)) then return false end
    if Has(THEIRS) and not mine then return false end -- ("j'invite vos alts")
    if Has(GROUP) and not (Has(GUILD) or Has(GINVITE)) then return false end -- (into a group)
    if Has(ALT) then return ask or mine end
    return ask and (Has(GUILD) or Has(GINVITE))
end

-- The how-to itself, written by anyone (its message can be lost, or come from an older version).
local function IsHowTo(text)
    for _, line in pairs(Recruit.HOW_TEXT) do
        if text:sub(1, 60) == line:sub(1, 60) then return true end
    end
    return false
end

local function Link()
    return "|Haddon:LaTaverne:recruithow:ask|h|cff71d5ff[" .. L["Explain in guild chat"] .. "]|r|h"
end

-- I asked myself: the page that answers it, for me only (whether it was just explained or not).
local lastOwn
-- (test mode: no wait between two, to try one phrase after another)
local function TooSoon(at)
    return at ~= nil and not ns.Guild:IsSandbox() and GetTime() - at < NOTICE_AGAIN
end
local function OwnQuestion(text)
    if ns.db.recruitNotice == false or TooSoon(lastOwn) or not Recruit.IsAsking(text) then return end
    lastOwn = GetTime()
    ns.Comm:SendAlly("RCT_ASK", { op = "page" }, "ALERT", true) -- (the others needn't explain)
    C_Timer.After(0.5, function()
        ns.Print(L["Looking for a recruiter? The Recruiting tab shows who's online."]
            .. " |Haddon:LaTaverne:recruithow:page|h|cff71d5ff[" .. L["Open"] .. "]|r|h")
    end)
end

local lastNotice, lastHelped -- when I was shown the line with the link, and the one without
local helped = {} -- [name key] = when their La Taverne said it showed them the page (GetTime)
-- A guild chat line of my guild or an allied one, as it was typed (AllyChat.lua gives the allied ones).
function Recruit:OnChat(author, text)
    if not ns.FeatureOn("recruiting") or type(text) ~= "string" or type(author) ~= "string" then return end
    if not ns.Alliance:IsActive() then return end
    if ns.IsMe(author) then return OwnQuestion(text) end
    if IsHowTo(text) then return Recruit.NoteHow(GetServerTime(), author) end
    if ns.db.recruitNotice == false or self:HowBlocked() or not Recruit.IsAsking(text) or ns.IsIgnored(author) then return end
    -- (under their line, not over it; a La Taverne that can show them the page gets the time to say so)
    local key, version = ns.NameKey(author), ns.Comm:GetVersion(author)
    local tells = version and ns.CompareVersions(version, TELLS_ITSELF) >= 0
    C_Timer.After(tells and TELL_WAIT or 0.5, function()
        if helped[key] and GetTime() - helped[key] < NOTICE_AGAIN then
            -- Nothing to explain, only said. (Not counted as the line with the link: the next one
            -- who asks may not have La Taverne.)
            if TooSoon(lastHelped) then return end
            lastHelped = GetTime()
            ns.Print(format(L["%s is looking for a recruiter: their La Taverne shows them the Recruiting page."], author))
        elseif not TooSoon(lastNotice) and not self:HowBlocked() then
            lastNotice = GetTime()
            ns.Print(format(L["%s seems to be looking for a recruiter."], author) .. " " .. Link())
        end
    end)
end

when.Event("CHAT_MSG_GUILD", function(text, author)
    if ns.Guild:IsSandbox() then return end -- (test mode: never the real guild chat)
    if issecretvalue and (issecretvalue(text) or issecretvalue(author)) then return end
    Recruit:OnChat(author, text)
end)

-- The turn -----------------------------------------------------------------------------------

local turn   -- who has it: { key, name, till (GetTime), mine, c }
local asking -- my window: { c, state = "asking" / "mine", till }
local tries   -- (from the clock: still going up after a reload)

local function Turn()
    if turn and GetTime() >= turn.till then turn = nil end
    return turn
end

-- Who else has the turn, by name (nil: nobody).
function Recruit:HowTakenBy()
    local t = Turn()
    return t and not t.mine and t.name or nil
end

-- I have the turn, and may write it now.
function Recruit:HasHowTurn()
    local t = Turn()
    return t ~= nil and t.mine == true and asking ~= nil and asking.state == "mine" and GetTime() < asking.till
end

local function Say(op, c)
    return ns.Comm:SendAlly("RCT_ASK", { op = op, c = c, at = op == "done" and Recruit:HowSaid() or nil }, "ALERT",
        op ~= "free", nil, true)
end

-- My window goes: why (said in chat), or nil. The turn is given back when I had it or may have it.
local function Stop(why)
    if not asking then return end
    local c = asking.c
    asking = nil
    ns.CloseConfirmDialog("recruitHow")
    if turn and turn.mine then turn = nil end
    Say("free", c)
    if why then ns.Print(why) end
    Recruit.HowChanged()
end

local function Lost(name)
    Stop(format(L["%s is already explaining it."], name))
end

local function Dialog(ready)
    -- (both there from the start: a button that came later would move Cancel from under the mouse)
    local buttons = { { text = L["Write it"], disabled = not ready, onClick = function()
        if not Recruit:SayHow() then Stop(Recruit:HowBlocked() or L["That took too long: click again."]) end
    end }, { text = L["Cancel"], onClick = function() Stop() end } }
    ns.ConfirmDialog({ kind = "recruitHow", buttons = buttons, fitFirstLine = true,
        text = L["Write this in guild chat? Your allied guilds see it too."] .. "\n\n|cffffd100\"" .. Recruit.HowText() .. "\"|r\n\n"
            .. (ready and "|cff20ff20" .. L["Nobody else is writing it: your turn."] or "|cffb0b0b0" .. L["Checking that nobody else is writing it..."]) .. "|r" })
end

-- The link and the page's button: the window, and the turn asked for.
function Recruit:AskHow()
    if asking then return Dialog(asking.state == "mine") end
    if not ns.Alliance:IsActive() then return end
    local why = self:HowBlocked()
    if why then return ns.Print(why) end
    tries = math.max((tries or 0) + 1, GetServerTime())
    local c = tries
    asking = { c = c, state = "asking", till = GetTime() + WRITE_FOR }
    Dialog(false)
    local function Failed()
        if asking and asking.c == c and asking.state == "asking" and not asking.back then
            Stop(L["The alliance channel doesn't answer: nothing was written. Try again in a moment."])
        end
    end
    if Say("claim", c) == false then return Failed() end
    C_Timer.After(ECHO_WAIT, Failed)
    -- (Escape and the X only close the window; and it doesn't stay forever)
    local function Watch()
        if not asking or asking.c ~= c then return end
        if not ns.IsConfirmDialogShown("recruitHow") then return Stop() end
        if GetTime() >= asking.till then return Stop(L["That took too long: click again."]) end
        C_Timer.After(0.5, Watch)
    end
    C_Timer.After(0.5, Watch)
end

-- Someone asks for the turn though it was written lately: they missed it. Who wrote it says so at
-- once; if they're gone, one of those who know, each after a different wait (most of them near
-- its end, so few speak at once), and not when another did.
local telling
local function Tell(mine)
    if mine then return Say("done") end
    if telling then return end
    local my = {}
    telling = my
    C_Timer.After(0.5 + 0.8 * math.random() ^ 0.25, function()
        if telling ~= my then return end
        telling = nil
        if Recruit:HowSaid() then Say("done") end
    end)
end

local function OnAsk(sender, p, isSelf)
    local key, t = ns.NameKey(sender), Turn()
    -- (never held back by vouching; but who isn't in the guild they give stops nobody. A claim still
    -- counts: its order must be the same for everyone, and vouching isn't)
    if p.op ~= "claim" and p.op ~= "free" and not isSelf and ns.Vouch and ns.Vouch:IsDenied(sender) then return end
    if p.op == "page" then
        if not isSelf then helped[key] = GetTime() end
    elseif p.op == "free" then
        -- (mine: already forgotten here, and maybe asked for again since)
        -- (p.c: an older try's, sent late, doesn't end the one after it)
        if t and t.key == key and not isSelf and (tonumber(p.c) or math.huge) >= t.c then
            turn = nil
            Recruit.HowChanged()
        end
    elseif p.op == "held" then
        if isSelf or (t and t.key == key) then return end
        turn = { key = key, name = sender, till = GetTime() + CLAIM_FOR, c = 0 }
        if asking then Lost(sender) end
        Recruit.HowChanged()
    elseif p.op == "done" then
        telling = nil
        if not isSelf then Recruit.NoteHow(p.at) end
    elseif p.op == "claim" then
        if isSelf and not (asking and asking.c == p.c) then
            -- (closed since; it may have gone out after my "free", sent again by Comm.lua)
            if not asking then Say("free", p.c) end
            return
        end
        if not isSelf then
            local said, mine = Recruit:HowSaid()
            if said then return Tell(mine) end
        end
        if t and t.key ~= key then
            if isSelf then return Lost(t.name) end
            if t.mine then Say("held") end -- (they didn't hear mine)
            return
        end
        turn = { key = key, name = sender, till = GetTime() + CLAIM_FOR, mine = isSelf or nil,
            c = tonumber(p.c) or 0 }
        Recruit.HowChanged()
        C_Timer.After(CLAIM_FOR + 0.1, Recruit.HowChanged)
        if isSelf then
            asking.back = true
            C_Timer.After(SETTLE, function()
                if not (asking and asking.c == p.c and turn and turn.mine) then return end
                if not ns.IsConfirmDialogShown("recruitHow") then return Stop() end -- (closed: not shown again)
                asking.state = "mine"
                Dialog(true)
            end)
        end
    end
end
when.On("RCT_ASK", OnAsk)
when.OnAlly("RCT_ASK", OnAsk)

-- It was written (Recruit.NoteHow): by me (by = false), or by someone else (their name when known).
function Recruit.HowWritten(by)
    turn = nil
    if not asking then return end
    asking = nil
    ns.CloseConfirmDialog("recruitHow")
    if by then ns.Print(format(L["%s just explained it."], by))
    elseif by == nil then ns.Print(Recruit:HowBlocked()) end
end

-- Its page of Options (the rest is on the Recruiting page: a button to it follows).
ns.RegisterOptions({ feature = "recruiting", order = 50, ownPage = true, build = function(S)
    S.Section(L["Recruiting"])
    S.Check(L["Tell me when someone looks for a recruiter"], { L["Tell me when someone looks for a recruiter"],
        L["Someone asks in guild chat for a recruiter, or to have their alt invited: a chat line with a link to explain how to find one. Only you see that line. When you ask, it opens the Recruiting page instead."] },
        function() return ns.db.recruitNotice ~= false end, function(on) ns.db.recruitNotice = on end)
end })
