-- Joining someone from their zone call: the world has layers (copies of a zone), so a campfire lit
-- on another one can't be seen. In the caller's party, the game brings me to their layer. Addons
-- can't know a layer: the button is always there, its tooltip says why it helps.
--
-- Join (on a call's row, its chat line, shift-click on its map marker, the right-click menu) sends
-- CALL_JOIN to the caller. They get a card (Invite / Ignore) and a chat line: nothing is
-- automatic, the invite goes out on their click. A full party, or a party they don't lead: their
-- La Taverne answers CALL_JOIN_NO with why. Ignore tells nobody.
-- A call says whether its La Taverne takes these (CALL's j, Calls.lua). One that doesn't: Join opens
-- the whisper with the question typed, not sent.
-- (The game's own C_PartyInfo.RequestInviteFromUnit only asks to join a party that exists already:
-- a caller is mostly alone.)
local ADDON, ns = ...
ns.PerfMark("CallJoin")
local CallJoin = ns.NewModule("CallJoin", "groupfinder")
local when = ns.WhenOn(CallJoin)
local L = ns.L

local ASK_AGAIN = 60     -- seconds "Asked" stays before I can ask that caller again...
local REFUSED_AGAIN = 15 -- ...and after they couldn't invite me
local KEEP = 120         -- a request nobody answered goes after this
local SAME = 10          -- one player's requests closer than this: the same one
local MAX = 10           -- requests waiting at once

local asked = {}    -- [name key] = { id (their call), untilTime (GetTime) }: whom I asked
local requests = {} -- to me, oldest first: { key, name, scope, tag, class, level, at (GetTime) }
local lastFrom = {} -- [name key] = GetTime() of their last request
local card

local function SendTo(scope, msgType, payload)
    if scope == "ally" then return ns.Comm:SendAlly(msgType, payload) end
    return ns.Comm:Send(msgType, payload)
end

local function InMyParty(name)
    if not IsInGroup() then return false end
    local raid, key = IsInRaid(), ns.NameKey(name)
    for i = 1, raid and GetNumGroupMembers() or 4 do
        local unit = (raid and "raid" or "party") .. i
        local who = UnitExists(unit) and ns.FullName(unit)
        if who and ns.NameKey(who) == key then return true end
    end
    return false
end

-- Asking ------------------------------------------------------------------------------------------

-- The Join button of a call (an entry of Calls.lua): nil when there's nothing to join (mine, or
-- already in my party), else its text, whether it works now, and what its tooltip says.
function CallJoin:State(e)
    if not e or e.mine or e.here or not e.name or InMyParty(e.name) then return nil end
    local a = asked[ns.NameKey(e.name)]
    if a and a.id == e.id and GetTime() < a.untilTime then
        return L["Asked"], false, format(L["You asked %s to invite you. The game's invite shows if they accept."], e.name)
    end
    if IsInGroup() then return L["Join"], false, L["Leave your party first."] end
    return L["Join"], true, L["Asks them to invite you. You don't see them or their campfire? You may be on another layer: in their party, the game brings you to theirs."]
end

function CallJoin:Ask(e)
    local _, can, why = self:State(e)
    if not can then
        if why then ns.Print(why) end
        return
    end
    if ns.demo then
        ns.Print(L["Demo mode: the buttons do nothing."])
        return
    end
    if not e.join then -- (an older La Taverne)
        ns.Recruit.Whisper(e.name, L["Hi, could you invite me? I may be on another layer."])
        return
    end
    local _, class = UnitClass("player")
    SendTo(e.scope, "CALL_JOIN", { to = e.name, id = e.id, cl = class, lv = UnitLevel("player") })
    asked[ns.NameKey(e.name)] = { id = e.id, untilTime = GetTime() + ASK_AGAIN }
    ns.Print(format(L["You asked %s to invite you. The game's invite shows if they accept."], e.name))
    ns.Calls.Refresh()
end

local function OnNo(sender, p, isSelf)
    if isSelf or not ns.IsMe(p.to) then return end
    local a = asked[ns.NameKey(sender)]
    if not a or a.id ~= p.id or a.refused or GetTime() >= a.untilTime then return end
    a.refused, a.untilTime = true, GetTime() + REFUSED_AGAIN
    ns.Print(format(p.why == "full" and L["%s can't invite you: their party is full."]
        or L["%s can't invite you: they don't lead their party."], sender))
    ns.Calls.Refresh()
end

-- Asked -------------------------------------------------------------------------------------------

-- Why I can't invite right now ("lead", "full"), or nil.
local function CantInvite()
    if not IsInGroup() then return nil end
    if not UnitIsGroupLeader("player") and not (IsInRaid() and UnitIsGroupAssistant("player")) then return "lead" end
    if GetNumGroupMembers() >= (IsInRaid() and 40 or 5) then return "full" end
    return nil
end

local function Drop(key)
    for i = #requests, 1, -1 do
        if requests[i].key == key then table.remove(requests, i) end
    end
end

local function Who(r)
    return ns.UIKit.ClassColored(r.name, r.class) .. (r.tag and (" |cff8fb8e8[" .. r.tag .. "]|r") or "")
end

local Update

-- Invite: from the card's button or the chat line's link.
function CallJoin:Invite(key)
    local r
    for _, one in ipairs(requests) do if one.key == key then r = one end end
    if not r then
        ns.Print(L["That request is over."])
        return
    end
    Drop(key)
    local why = CantInvite()
    if why then
        ns.Print(why == "full" and L["Your party is full."] or L["Only the group leader (or a raid assistant) can invite."])
        SendTo(r.scope, "CALL_JOIN_NO", { to = r.name, id = r.id, why = why })
    else
        C_PartyInfo.InviteUnit(r.name)
    end
    Update()
end

function CallJoin:Ignore(key)
    Drop(key)
    Update()
end

-- The next request takes the place of the one just answered, under the same buttons: the second
-- click of a double-click isn't for it.
local SETTLE = 0.5

local function BuildCard()
    local K = ns.UIKit
    local f = ns.InviteCard.NewBox("LaTaverneCallJoinCard", 96, L["Zone call"], "callJoinCardPos")
    local function Settled() return f.key ~= nil and GetTime() - (f.since or 0) >= SETTLE end
    local function Ignore() if Settled() then CallJoin:Ignore(f.key) end end
    f.close:SetScript("OnClick", Ignore)
    f.ignore = K.NewButton(f, L["Ignore"], 90, 22)
    f.ignore:SetPoint("BOTTOMRIGHT", -10, 10)
    f.ignore:SetScript("OnClick", Ignore)
    K.WithTooltip(f.ignore, { L["Ignore"], L["They aren't told."] })
    f.invite = K.NewButton(f, L["Invite"], 90, 22)
    f.invite:SetPoint("RIGHT", f.ignore, "LEFT", -4, 0)
    f.invite:SetScript("OnClick", function() if Settled() then CallJoin:Invite(f.key) end end)
    K.WithTooltip(f.invite, { L["Invite"], L["Invites them to your party. If they're on another layer, it brings them to yours."] })
    return f
end

-- The card up or down: requests too old, for a call that's over, or from someone in my party go.
-- Shown in a fight too (that's when help is called for).
function Update()
    local mine = ns.Calls:Mine()
    for i = #requests, 1, -1 do
        local r = requests[i]
        if not mine or mine.id ~= r.id or GetTime() - r.at > KEEP or InMyParty(r.name) then table.remove(requests, i) end
    end
    local r = requests[1]
    if not r or ns.db.requestCard == false then
        if card then card:Hide() end
        return
    end
    card = card or BuildCard()
    if card.key ~= r.key or not card:IsShown() then card.key, card.since = r.key, GetTime() end
    local text = format(L["%s wants to join you: %s."], Who(r), ns.Calls.Kind(mine.kind).text)
    if r.level then text = text .. "\n|cffb0b0b0" .. format(L["Level %d"], r.level) .. "|r" end
    card.text:SetText(text)
    card.more:SetText(#requests > 1 and format(L["+%d more"], #requests - 1) or "")
    card:SetHeight(math.max(96, 10 + 14 + 4 + (card.text:GetStringHeight() or 14) + 8 + 22 + 10))
    if not card.moving then
        card:ClearAllPoints()
        local pos = ns.db.callJoinCardPos
        if type(pos) == "table" and pos.point then
            card:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
        else
            card:SetPoint("TOP", UIParent, "TOP", 0, -260) -- (under the invitation and request cards)
        end
    end
    card:Show()
end

local function OnJoin(sender, p, isSelf, scope)
    if isSelf or not ns.IsMe(p.to) or ns.IsIgnored(sender) then return end
    local mine = ns.Calls:Mine()
    if not mine or mine.id ~= p.id or InMyParty(sender) then return end
    local key, now = ns.NameKey(sender), GetTime()
    if lastFrom[key] and now - lastFrom[key] < SAME then return end
    lastFrom[key] = now
    local why = CantInvite()
    if why then
        SendTo(scope, "CALL_JOIN_NO", { to = sender, id = p.id, why = why })
        return
    end
    local known = false
    for _, r in ipairs(requests) do if r.key == key then known, r.at = true, now end end
    if known or #requests >= MAX then return end
    local level = tonumber(p.lv)
    local r = { key = key, name = sender, scope = scope, id = p.id, at = now,
        tag = scope == "ally" and (ns.Alliance:GetTag(p.g) or "?") or nil,
        class = type(p.cl) == "string" and p.cl or nil,
        level = level and level >= 1 and level <= 100 and math.floor(level) or nil }
    requests[#requests + 1] = r
    ns.Print(format(L["%s wants to join you: %s."], Who(r), ns.Calls.Kind(mine.kind).text)
        .. " |Haddon:LaTaverne:callinvite:" .. key .. "|h|cff71d5ff[" .. L["Invite"] .. "]|r|h")
    ns.Sound("request")
    Update()
end

when.On("CALL_JOIN", function(sender, p, isSelf) OnJoin(sender, p, isSelf, "guild") end)
when.OnAlly("CALL_JOIN", function(sender, p, isSelf) OnJoin(sender, p, isSelf, "ally") end)
when.On("CALL_JOIN_NO", OnNo)
when.OnAlly("CALL_JOIN_NO", OnNo)

function CallJoin:Requests() return requests end
function CallJoin:Card() return card end
CallJoin.Update = function() Update() end

function CallJoin:OnLogin()
    local function Look()
        if #requests > 0 or (card and card:IsShown()) then Update() end
    end
    ns.Calls:OnChange(Look)
    ns.On("GROUP_ROSTER_UPDATE", function()
        if IsInGroup() then wipe(asked) end -- (I joined someone: done)
        Look()
    end)
    C_Timer.NewTicker(5, Look)
end
