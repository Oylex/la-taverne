-- Keyword auto-invite: guild members (and allied guild members) who type a keyword like "+1"
-- or "inv" in guild chat get a group invite, from a queue.
-- - Easy on/off, never left on by accident: off at every login, turns itself off after a while.
-- - The Auto-invite tab's Queue page is where you follow and send the invites; its side tab
--   shows how many are waiting, and "when I click" mode prints a chat line for each new one.
-- - "Right away" mode invites from the queue on its own; "When I click" mode waits for a click.
--   An allied player not confirmed by vouching (not checked yet, disputed) always waits for a
--   click.
-- - Only whole messages count ("+1", "inv pls"), not words inside a sentence.
-- - Several people can be inviting at once: "already in a group" or a declined invite takes the
--   player off the queue. Typing the keyword again puts them back.
-- - The party becomes a raid when it fills up.
-- Debug mode: listens to the test guild chat only, never the real guild chat, and only invites
-- test guild members.
local ADDON, ns = ...
ns.PerfMark("Invites")
local Invites = ns.NewModule("Invites", "autoinvite")
local when = ns.WhenOn(Invites) -- (handlers registered only while the feature is on)
local L = ns.L

local WORD_MAX = 40       -- a keyword's length (bytes)
local THROTTLE = 0.6      -- seconds between two invites
local INVITE_TIMEOUT = 90 -- an invite with no answer leaves the queue after this
local RECENT_MAX = 12

local active = false
local activeUntil = 0
local queue = {}   -- { name, key, source, tag, time, status = "queued" | "invited", invitedAt }
local recent = {}  -- last results: { name, tag, result, time }
local lastInvite = 0
Invites.blocked = nil -- why invites can't go out right now (text), or nil

local function IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) end

local function Settings() return ns.db.invites end

-- Keyword sets: several leaders can invite at once, each with their own words ("+1" for group
-- 1, "+2" for group 2), or all with the same ones (a free-for-all). Every set is editable.
-- sets = { { name, words = { ... } } }, set = the one in use.
local USUAL = { "+1", "inv", "invite", "inv pls", "inv plz", "inv svp", "invite moi", "invite me" }
local function Sets()
    local s = Settings()
    if type(s.sets) ~= "table" or #s.sets == 0 then
        -- First time (or an old version): the usual words, kept as they were edited, then two
        -- examples of a set per group.
        s.sets = {
            { name = L["Usual keywords"], words = type(s.keywords) == "table" and #s.keywords > 0 and s.keywords or CopyTable(USUAL) },
            { name = "+1", words = { "+1" } },
            { name = "+2", words = { "+2" } },
        }
        s.set = 1
    end
    s.keywords = nil
    if type(s.set) ~= "number" or not s.sets[s.set] then s.set = 1 end
    return s.sets
end
Invites.Sets = Sets

-- The sets for a dropdown: { text = name, value = index }.
local function SetChoices()
    local out = {}
    for i, set in ipairs(Sets()) do out[#out + 1] = { text = set.name, value = i } end
    return out
end

-- The set in use.
function Invites:GetSet()
    return Sets()[Settings().set]
end

function Invites:UseSet(i)
    if not Sets()[i] then return end
    Settings().set = i
    if self.onChange then self.onChange() end
    if self.SendRunning and self:IsActive() then self.SendRunning(true) end -- the others see my new words
end

local function Changed()
    if Invites.onChange then Invites.onChange() end
end

-- Keywords ---------------------------------------------------------------------------------

local function Normalize(text)
    text = strtrim(text or ""):lower():gsub("%s+", " ")
    text = text:gsub("[!%.%?]+$", "")
    return strtrim(text)
end

function Invites:IsKeyword(text)
    if type(text) ~= "string" or IsSecret(text) or #text > WORD_MAX then return false end
    local norm = Normalize(text)
    if norm == "" then return false end
    for _, word in ipairs(Invites:GetSet().words) do
        if Normalize(word) == norm then return true end
    end
    return false
end

-- Queue ------------------------------------------------------------------------------------

local function Find(key)
    for i, entry in ipairs(queue) do
        if entry.key == key then return entry, i end
    end
    return nil
end

local function Finish(entry, result)
    local _, index = Find(entry.key)
    if index then table.remove(queue, index) end
    table.insert(recent, 1, { name = entry.name, tag = entry.tag, result = result, time = GetServerTime() })
    while #recent > RECENT_MAX do table.remove(recent) end
    Changed()
end

function Invites:GetQueue() return queue end
function Invites:GetRecent() return recent end

function Invites:Remove(name)
    local entry = Find(ns.NameKey(name))
    if entry then Finish(entry, "removed") end
end

function Invites:Clear()
    wipe(queue)
    Changed()
end

function Invites:ClearResults()
    wipe(recent)
    Changed()
end

-- An allied player their guild isn't confirmed for (not checked yet, disputed) is never invited
-- on its own: they wait for a click, even in "Right away" mode. Read each time (they may be
-- confirmed while they wait).
local function WaitsForClick(entry)
    return entry.source == "ally" and ns.Vouch ~= nil and not ns.Vouch:IsConfirmed(entry.name)
end

local function Add(name, source, tag)
    local key = ns.NameKey(name)
    local entry = Find(key)
    if entry then
        if entry.status ~= "invited" then entry.time = GetServerTime() end
    else
        entry = { name = name, key = key, source = source, tag = tag, time = GetServerTime(), status = "queued" }
        queue[#queue + 1] = entry
        -- Waiting for my click: say so in chat, with a link to the queue.
        if not Settings().auto or WaitsForClick(entry) then
            ns.Print(format(L["%s wants an invite (queue: %d)."], name, #queue)
                .. (source == "ally" and ns.Vouch and ns.Vouch:Mark(name) or "")
                .. " |Haddon:LaTaverne:autoinvite:queue|h|cff71d5ff[" .. L["View"] .. "]|r|h")
        end
    end
    Changed()
    Invites:Process()
end

-- Who is in my group right now (by name key).
local function GroupKeys()
    local keys = {}
    local n = GetNumGroupMembers() or 0
    if IsInRaid() then
        for i = 1, n do
            local name = ns.FullName("raid" .. i)
            if name then keys[ns.NameKey(name)] = true end
        end
    else
        for i = 1, n - 1 do
            local name = ns.FullName("party" .. i)
            if name then keys[ns.NameKey(name)] = true end
        end
    end
    return keys
end

local function CountInvited()
    local n = 0
    for _, entry in ipairs(queue) do
        if entry.status == "invited" then n = n + 1 end
    end
    return n
end

local function CanInvite()
    if not IsInGroup() then return true end
    if UnitIsGroupLeader("player") then return true end
    if IsInRaid() and UnitIsGroupAssistant("player") then return true end
    return false
end

function Invites:InviteNow(entry)
    if not CanInvite() then
        self.blocked = L["Only the group leader (or a raid assistant) can invite."]
        Changed()
        return false
    end
    local capacity = IsInRaid() and 40 or 5
    local used = math.max(GetNumGroupMembers() or 0, 1) + CountInvited()
    if used >= capacity then
        if not IsInRaid() and IsInGroup() and UnitIsGroupLeader("player") and C_PartyInfo.ConvertToRaid then
            C_PartyInfo.ConvertToRaid()
            self.blocked = L["Turning the party into a raid..."]
        else
            self.blocked = IsInRaid() and L["The raid is full."] or L["The party is full: waiting for someone to join before making it a raid."]
        end
        Changed()
        return false
    end
    self.blocked = nil
    C_PartyInfo.InviteUnit(entry.name)
    entry.status = "invited"
    entry.invitedAt = GetTime()
    lastInvite = GetTime()
    Changed()
    return true
end

function Invites:InviteNext()
    for _, entry in ipairs(queue) do
        if entry.status == "queued" then return self:InviteNow(entry) end
    end
    return false
end

-- Right away mode: one invite at a time, a little apart.
-- (Players who wait for a click are skipped: see WaitsForClick.)
function Invites:Process()
    if not active or not Settings().auto then return end
    if GetTime() - lastInvite < THROTTLE then return end
    for _, entry in ipairs(queue) do
        if entry.status == "queued" and not WaitsForClick(entry) then return self:InviteNow(entry) end
    end
end

-- Listening --------------------------------------------------------------------------------

-- source: "guild", "ally" (tag: their guild's) or "whisper". Allied senders are already checked by the messaging layer.
function Invites:OnChat(sender, text, source, tag)
    if not active or type(sender) ~= "string" or IsSecret(sender) then return end
    if ns.IsMe(sender) or not self:IsKeyword(text) then return end
    if source ~= "ally" and not ns.Guild:IsMember(sender) then return end
    -- Allied players only when asked: their "+1" may answer a call in their own guild.
    if source == "ally" and not Settings().allied then return end
    if source == "guild" and Settings().guild == false then return end
    if GroupKeys()[ns.NameKey(sender)] then return end
    Add(sender, source, tag)
end

when.Event("CHAT_MSG_GUILD", function(text, sender)
    if ns.Guild:IsSandbox() then return end -- debug mode: never the real guild chat
    Invites:OnChat(sender, text, "guild")
end)

when.Event("CHAT_MSG_WHISPER", function(text, sender)
    if not Settings().whispers then return end
    Invites:OnChat(sender, text, "whisper")
end)

-- System messages: answers to our invites. Built from the game's own (translated) texts.
local function Pattern(format)
    if type(format) ~= "string" then return nil end
    local s = format:gsub("%%s", "\001")                       -- the name goes where "%s" is
    s = s:gsub("([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")         -- everything else is literal
    s = s:gsub("\001", "(.+)")
    return "^" .. s .. "$"
end

local RESULTS = {
    { "ERR_ALREADY_IN_GROUP_S", "busy" },
    { "ERR_DECLINE_GROUP_S", "declined" },
    { "ERR_BAD_PLAYER_NAME_S", "offline" },
    { "ERR_JOINED_GROUP_S", "joined" },
    { "ERR_RAID_MEMBER_ADDED_S", "joined" },
}

when.Event("CHAT_MSG_SYSTEM", function(text)
    if #queue == 0 or type(text) ~= "string" or IsSecret(text) then return end
    for _, def in ipairs(RESULTS) do
        local pattern = Pattern(_G[def[1]])
        local name = pattern and text:match(pattern)
        if name then
            local entry = Find(ns.NameKey(name))
            if entry then Finish(entry, def[2]) end
            return
        end
    end
end)

when.Event("GROUP_ROSTER_UPDATE", function()
    if #queue == 0 then return end
    local inGroup = GroupKeys()
    for i = #queue, 1, -1 do
        if inGroup[queue[i].key] then Finish(queue[i], "joined") end
    end
end)

-- On / off ---------------------------------------------------------------------------------

function Invites:IsActive() return active end

function Invites:MinutesLeft()
    return math.max(0, math.ceil((activeUntil - GetTime()) / 60 - 0.001)) -- (60 min just picked: not 61)
end

-- Who else is inviting: each runner says so on the hidden addon channel (never in the guild
-- chat people read) when starting, every few minutes while on, when changing keywords and when
-- stopping. The queue page shows "2 others are inviting" (names and keywords in its tooltip).
local RUNNER_BEAT = 120   -- seconds between two "still inviting"
local RUNNER_GONE = 330   -- not heard from for this long: no longer inviting (closed the game)
local runners = {}        -- [nameKey] = { name, words, tag, seen }

-- The words of the set in use changed: told once, a moment after the last change (WordsChanged).
local TELL_AFTER = 2      -- seconds
local tellTimer

local function SendRunning(on)
    if tellTimer then tellTimer:Cancel() tellTimer = nil end -- (this one says it)
    local words = {}
    if on then
        for i, word in ipairs(Invites:GetSet().words) do
            if i > 8 then break end
            words[i] = word:sub(1, 20)
        end
    end
    local payload = { on = on or nil, w = on and words or nil }
    ns.Comm:Send("INVITING", payload)
    if ns.Alliance:IsActive() then ns.Comm:SendAlly("INVITING", payload) end
end

local function OnRunning(sender, p, isSelf, scope)
    if isSelf or type(p) ~= "table" then return end
    local key = ns.NameKey(sender)
    if not p.on then
        if runners[key] then runners[key] = nil Changed() end
        return
    end
    local words = {}
    for i, word in ipairs(type(p.w) == "table" and p.w or {}) do
        if i > 8 then break end
        if type(word) == "string" and word ~= "" then words[#words + 1] = word:sub(1, 20) end
    end
    runners[key] = { name = sender, words = words, seen = GetTime(),
        tag = scope == "ally" and ns.Alliance:GetTag(p.g) or nil }
    Changed()
end
when.On("INVITING", function(sender, p, isSelf) OnRunning(sender, p, isSelf, "guild") end)
when.OnAlly("INVITING", function(sender, p, isSelf) OnRunning(sender, p, isSelf, "ally") end)

-- Who's inviting? Asked when I log in or join a channel, so I don't wait for the next beat
-- (2 min) to see the others. Runners answer a little spread; one answer covers every question
-- that came in while it waited.
local answerTimer
local function OnAskRunning(sender, p, isSelf)
    if isSelf or not active or answerTimer then return end
    answerTimer = C_Timer.NewTimer(0.5 + math.random() * 2.5, function()
        answerTimer = nil
        if active then SendRunning(true) end
    end)
end
when.On("INVITING_Q", OnAskRunning)
when.OnAlly("INVITING_Q", OnAskRunning)

-- Test mode: pretend two others are inviting, to see the queue page: one on "+1" and "inv"
-- (the usual set's words: the orange "also uses"), one on "+2" from an allied guild.
function Invites:FakeRunners(on)
    for key, r in pairs(runners) do
        if r.fake then runners[key] = nil end
    end
    if on then
        local tag = "ALLY"
        for _, g in ipairs(ns.Alliance:GetGuilds()) do
            if not ns.Guild:IsMyGuild(g.name) then tag = g.tag break end
        end
        runners["fake:1"] = { name = "Gaspard Lenoir", words = { "+1", "inv" }, seen = math.huge, fake = true }
        runners["fake:2"] = { name = "Ysolde Marchal", words = { "+2" }, tag = tag, seen = math.huge, fake = true }
    end
    Changed()
end

function Invites:HasFakeRunners()
    for _, r in pairs(runners) do
        if r.fake then return true end
    end
    return false
end

-- The others inviting right now: { name, words, tag, shared = the words they share with that set
-- (nil: the one in use) }.
function Invites:GetRunners(set)
    local out, mine = {}, {}
    for _, word in ipairs((set or self:GetSet()).words) do mine[Normalize(word)] = true end
    for key, r in pairs(runners) do
        if GetTime() - r.seen > RUNNER_GONE then
            runners[key] = nil
        else
            local shared = {}
            for _, word in ipairs(r.words) do
                if mine[Normalize(word)] then shared[#shared + 1] = word end
            end
            out[#out + 1] = { name = r.name, words = r.words, tag = r.tag, shared = shared }
        end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

-- Changing the sets (the keyword sets page) ---------------------------------------------------
-- Each change applies at once.

function Invites.SameWord(a, b) return Normalize(a) == Normalize(b) end

local function WordsChanged(set)
    if active and set == Invites:GetSet() then
        if tellTimer then tellTimer:Cancel() end
        tellTimer = C_Timer.NewTimer(TELL_AFTER, function()
            tellTimer = nil
            if active then SendRunning(true) end
        end)
    end
    Changed()
end

-- Adds the words typed (several: with commas between them), without blanks and those already
-- there. Returns the ones too long to be a keyword, to leave them in the box ("": none).
function Invites:AddWords(set, text)
    local have, long, added = {}, {}, false
    for _, word in ipairs(set.words) do have[Normalize(word)] = true end
    for word in (text or ""):gmatch("[^,]+") do
        word = strtrim(word)
        local norm = Normalize(word)
        if #word > WORD_MAX then
            long[#long + 1] = word
        elseif norm ~= "" and not have[norm] then
            have[norm] = true
            set.words[#set.words + 1] = word
            added = true
        end
    end
    if added then WordsChanged(set) end
    return table.concat(long, ", ")
end

function Invites:RemoveWord(set, word)
    for i, w in ipairs(set.words) do
        if w == word then
            table.remove(set.words, i)
            WordsChanged(set)
            return
        end
    end
end

-- An empty name keeps the old one.
function Invites:RenameSet(set, name)
    name = strtrim(name or "")
    if name == "" or name == set.name then return end
    set.name = name
    Changed()
end

function Invites:NewSet()
    local sets = Sets()
    local set = { name = format(L["Set %d"], #sets + 1), words = {} }
    sets[#sets + 1] = set
    Changed()
    return set
end

-- Its place in the list, or nil (deleted).
function Invites:SetIndex(set)
    for i, other in ipairs(Sets()) do
        if other == set then return i end
    end
    return nil
end

-- Returns the set now in its place (the last one stays).
function Invites:DeleteSet(set)
    local sets, i = Sets(), self:SetIndex(set)
    if not i or #sets <= 1 then return self:GetSet() end
    table.remove(sets, i)
    -- The set in use moves with the list (or goes back to the first).
    local s = Settings()
    local wasInUse = s.set == i
    if wasInUse then s.set = 1 elseif s.set > i then s.set = s.set - 1 end
    -- Inviting with the deleted set: the others see the words I answer to now.
    if wasInUse and active then SendRunning(true) end
    Changed()
    return sets[math.min(i, #sets)]
end

-- Who may use auto-invite: the officers decide in the Guild Info (LT:ai line: some ranks, or
-- nobody; no line: everyone). Players who can edit the Guild Info always may (they set it).
-- Test mode: the rule applies to everyone, with my real rank, so it can be tried.
-- Its tab and the minimap's entry: allowed (the module is on: Options, Modules; off unless
-- turned on, few players use it).
function Invites:IsShown()
    return self:IsAllowed() and true or false
end

function Invites:IsAllowed()
    if not ns.Guild:IsSandbox() and CanEditGuildInfo and CanEditGuildInfo() then return true end
    local rule = ns.Alliance:GetAutoInvite()
    if rule == nil then return true end
    if rule == "off" then return false end
    local _, _, rank = GetGuildInfo("player")
    -- Just after login the game doesn't know my rank yet: the last one seen on this character.
    local key = ns.FullName("player")
    local char = key and ns.db.chars[key]
    if rank ~= nil and key and not ns.Guild:IsSandbox() then
        ns.db.chars[key] = char or {}
        ns.db.chars[key].guildRank = rank
    elseif rank == nil and IsInGuild() and char then
        rank = char.guildRank
    end
    -- Test mode outside a real guild: the test guild has no ranks, count me as guild master.
    if rank == nil and ns.Guild:IsSandbox() then rank = 0 end
    return rank ~= nil and rule[rank] == true
end

-- The time limit, in minutes.
function Invites:GetAutoOff()
    return math.max(1, tonumber(Settings().autoOff) or 30)
end

-- While it's on, the countdown starts again from now with the new length.
function Invites:SetAutoOff(minutes)
    Settings().autoOff = minutes
    if active then activeUntil = GetTime() + self:GetAutoOff() * 60 end
    Changed()
end

function Invites:Start()
    if not self:IsAllowed() then
        ns.Print(L["Your officers have turned auto-invite off for your rank."])
        return
    end
    active = true
    activeUntil = GetTime() + self:GetAutoOff() * 60
    self.blocked = nil
    ns.Print(L["Auto-invite started: guild members who type a keyword get an invite."])
    SendRunning(true)
    Changed()
end

function Invites:Stop(reason)
    if not active then return end
    active = false
    for i = #queue, 1, -1 do
        if queue[i].status == "queued" then table.remove(queue, i) end
    end
    ns.Print(reason or L["Auto-invite stopped."])
    SendRunning(false)
    Changed()
end

function Invites:Toggle()
    if active then self:Stop() else self:Start() end
end

ns.commands.autoinvite = function() Invites:Toggle() end

Invites.SendRunning = SendRunning

function Invites:OnLogin()
    -- Who's inviting? Once the guild can hear me, and on each channel I join.
    C_Timer.After(10, function() ns.Comm:Send("INVITING_Q", {}) end)
    ns.Comm:OnReady(function(role)
        if role == "ally" and ns.Alliance:IsActive() then ns.Comm:SendAlly("INVITING_Q", {})
        elseif role == "sandbox" then ns.Comm:Send("INVITING_Q", {}) end
    end)
    -- The officers took it away while it runs: stop.
    ns.Alliance:OnChange(function()
        if active and not Invites:IsAllowed() then
            Invites:Stop(L["Auto-invite stopped: your officers have turned it off for your rank."])
        end
    end)
    -- Still inviting (so the others don't drop me), and forget runners who went quiet.
    C_Timer.NewTicker(RUNNER_BEAT, function()
        if active then SendRunning(true) end
        local before = 0
        for _ in pairs(runners) do before = before + 1 end
        if #Invites:GetRunners() ~= before then Changed() end
    end)
    C_Timer.NewTicker(0.3, function()
        -- Invites nobody answered (also after a stop: they'd wait forever otherwise)
        for i = #queue, 1, -1 do
            local entry = queue[i]
            if entry.status == "invited" and GetTime() - (entry.invitedAt or 0) > INVITE_TIMEOUT then
                Finish(entry, "noanswer")
            end
        end
        if not active then return end
        if GetTime() >= activeUntil then
            Invites:Stop(L["Auto-invite turned itself off (time limit)."])
            return
        end
        Invites:Process()
    end)
end

-- Auto-invite pages ----------------------------------------------------------------------------
-- Queue (the main one): start / stop, the session options, the queue and the last results.
-- Keyword sets: the sets and their words. No separate window: while it's on, the side tab shows
-- how many are waiting, and in "when I click" mode each new player gets a chat line with a link.

local RESULT_TEXT = {
    joined = "joined", busy = "already in a group", declined = "declined",
    offline = "offline or not found", noanswer = "no answer", removed = "removed",
}
local SOURCE_TEXT = { guild = "guild chat", ally = "allied guild", whisper = "whisper" }

local listeners = {}
function Invites:OnChange(fn) listeners[#listeners + 1] = fn end
Invites.onChange = function()
    for _, fn in ipairs(listeners) do fn() end
end

-- "x min left" and "2 min ago" stay current while a page shows them.
local tickers = {}
C_Timer.NewTicker(15, function()
    for _, p in ipairs(tickers) do if p:IsShown() then p:Refresh() end end
end)

-- A player's name as everywhere else: class icon and colour, an allied guild's tag, my star and
-- note. Nothing known of them: the plain name.
local function PlayerText(name, tag)
    local member = ns.Guild:GetMember(name)
    local heard, looks = ns.Presence:Get(name), not member and ns.Vouch:Looks(name) or nil
    local class = (member and member.class) or (heard and heard.class) or (looks and looks.class) or nil
    local guild = not member and ((looks and looks.guild) or ns.Vouch:GetGuild(name)) or nil
    tag = not member and (tag or (guild and ns.Alliance:GetTag(guild))) or nil
    return strtrim(ns.UIKit.NameText(name, class, tag)) .. (ns.IsMe(name) and "" or ns.PlayerTip.Marks(name))
end

-- The usual player tooltip and right-click menu on a whole row. about(): the row's own line in it.
local function PlayerRow(row, name, tag, about)
    local info = { tag = tag }
    row.tipName, row.tipInfo = name, info
    row.tipLines = function()
        info.entry = { about(), nowrap = { true } } -- (on one line, however long)
        local tip = ns.PlayerTip.Lines(name, info)
        if not ns.IsMe(name) then ns.PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
        return tip
    end
end

-- A dark box with a border around a list and its scroll bar.
local function Framed(parent, list)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", list, "TOPLEFT", -4, 4)
    box:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 18, -4)
    box:SetFrameLevel(parent:GetFrameLevel())
    ns.UIKit.BoxBackdrop(box, { 0, 0, 0, 0.35 }, { 0.4, 0.4, 0.4, 1 })
    return box
end

-- The time limits to pick from, plus the one saved if it's another (typed in an older version).
local LENGTHS = { 15, 30, 60, 120 }
local function LengthChoices()
    local list, now = CopyTable(LENGTHS), Invites:GetAutoOff()
    local known = false
    for _, n in ipairs(list) do known = known or n == now end
    if not known then
        list[#list + 1] = now
        table.sort(list)
    end
    for i, n in ipairs(list) do list[i] = { text = format(L["%d min"], n), value = n } end
    return list
end

function ns.BuildInvitesPanel()
    local K = ns.UIKit
    local p = K.NewPanel()

    K.NewPageTitle(p, L["Auto-invite"], { L["Auto-invite"],
        L["Guild members who type a keyword alone in guild chat (or allied guild chat) get a group invite. Handy for big events: everyone types +1."],
        L["Always off when you log in, and it turns itself off after a while (Stops after)."] })

    -- Start / Stop: the one thing most people come here for. While on it's green and counts
    -- down: "Stop (28 min)".
    local toggle = K.NewButton(p, "", 150, 24)
    toggle:SetPoint("TOPRIGHT", -2, -4)
    toggle:SetScript("OnClick", function() Invites:Toggle() end)
    p.toggle = toggle -- (the tutorial points at it)

    -- The options: a grid of two rows under the title. A gold label column (Keywords, Listen
    -- to), then three columns. Row 1: the keyword set in use, Edit, and the time limit on the
    -- right; the set's words on a small line under it. A thin line under row 2, then the queue.
    local PAD_X, LABEL_W, COL_W = 8, 96, 165
    local ROW1_Y, WORDS_Y, ROW2_Y = -54, -76, -102
    local function ColX(i) return PAD_X + LABEL_W + (i - 1) * COL_W end
    local function Place(widget, x, y)
        widget:ClearAllPoints()
        widget:SetPoint("LEFT", p, "TOPLEFT", x, y) -- LEFT: centered on the row
    end

    -- Right of the "Listen to" row: the others inviting right now ("2 others are inviting"), who
    -- and with which keywords in its tooltip. Orange when one of them uses one of my keywords.
    local others = K.NewLabel(p, "", "GameFontHighlight")
    others:SetPoint("RIGHT", p, "TOPRIGHT", -8, ROW2_Y)
    local othersHit = CreateFrame("Frame", nil, p)
    othersHit:SetAllPoints(others)
    othersHit:EnableMouse(true)
    othersHit:SetScript("OnEnter", function(self)
        local list = Invites:GetRunners()
        if #list == 0 then return end
        local lines, overlap = { L["Inviting right now"] }, false
        for _, r in ipairs(list) do
            local mine = {}
            for _, word in ipairs(r.shared) do mine[word] = true end
            local words = {}
            for i, word in ipairs(r.words) do
                words[i] = (mine[word] and "|cffff9900" or "|cff808080") .. word .. "|r"
            end
            overlap = overlap or #r.shared > 0
            lines[#lines + 1] = PlayerText(r.name, r.tag)
                .. "   " .. (#words > 0 and table.concat(words, ", ") or "?")
        end
        if overlap then
            lines[#lines + 1] = "|cffff9900" .. L["Orange: your keywords too."] .. "|r"
        end
        K.ShowTooltip(self, lines)
    end)
    othersHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Row 1: the keyword set in use, and when it stops.
    local setLabel = K.NewLabel(p, L["Keywords"], "GameFontNormal")
    Place(setLabel, PAD_X, ROW1_Y)
    local setChoice = K.NewChoice(p, 230, SetChoices, function() return Settings().set end, function(i) Invites:UseSet(i) end,
        { L["Keywords"], L["The set of keywords you answer to. Each leader can use their own (+1 for one group, +2 for another), or all the same one. The Edit button changes them."] })
    Place(setChoice, ColX(1), ROW1_Y)
    -- The keyword sets page, in place of this one (Back returns).
    local edit = K.NewButton(p, L["Edit"], 90, 24)
    edit:SetPoint("LEFT", setChoice, "RIGHT", 8, 0)
    edit:SetScript("OnClick", function()
        ns.UI:Panel("autoinviteSettings"):Edit(Invites:GetSet())
        ns.UI:ShowPage("autoinviteSettings")
    end)
    local length = K.NewChoice(p, 100, LengthChoices, function() return Invites:GetAutoOff() end, function(n) Invites:SetAutoOff(n) end,
        { L["Stops after"], L["Auto-invite turns itself off after this long. While it's on, picking a length starts the countdown again from now."] })
    length:SetPoint("RIGHT", p, "TOPRIGHT", -8, ROW1_Y)
    local lengthLabel = K.NewLabel(p, L["Stops after"], "GameFontNormal")
    lengthLabel:SetPoint("RIGHT", length, "LEFT", -8, 0)
    p.edit, p.length = edit, length
    local words = K.NewLabel(p, "", "GameFontDisableSmall")
    words:SetPoint("LEFT", p, "TOPLEFT", ColX(1) + 2, WORDS_Y)
    words:SetPoint("RIGHT", p, "TOPRIGHT", -8, WORDS_Y)
    words:SetJustifyH("LEFT")
    words:SetWordWrap(false) -- ("..." when too long)

    -- Row 2: where to listen. Guild chat, the allied guilds (only with an alliance), whispers.
    local listenLabel = K.NewLabel(p, L["Listen to"], "GameFontNormal")
    Place(listenLabel, PAD_X, ROW2_Y)
    local guild = K.NewCheckbox(p, L["Guild chat"], function(self)
        ns.db.invites.guild = self:GetChecked() and true or false
        Changed()
    end)
    Place(guild, ColX(1) - 4, ROW2_Y)
    local allied = K.NewCheckbox(p, L["Allied guilds"], function(self)
        ns.db.invites.allied = self:GetChecked() and true or false
        Changed()
    end)
    Place(allied, ColX(2) - 4, ROW2_Y)
    local whispers = K.NewCheckbox(p, L["Whispers"], function(self)
        ns.db.invites.whispers = self:GetChecked() and true or false
        Changed()
    end)
    allied:SetScript("OnEnter", function(self)
        K.ShowTooltip(self, { L["Allied guilds"],
            L["A keyword typed by an allied player in the shared guild chat puts them in the queue. Off: only your guild (their +1 may answer someone in their own guild)."] })
    end)
    allied:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Whispers in the third column (also without an alliance).
    Place(whispers, ColX(3) - 4, ROW2_Y)

    local divider = p:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(0.42, 0.35, 0.23, 0.6)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", p, "TOPLEFT", PAD_X, ROW2_Y - 24)
    divider:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD_X, ROW2_Y - 24)

    local blocked = K.NewLabel(p, "", "GameFontRedSmall")
    blocked:SetPoint("TOPLEFT", 8, ROW2_Y - 30)
    blocked:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    blocked:SetJustifyH("LEFT")

    -- Two columns, both the full height: the queue on the left (its buttons under it), the last
    -- results on the right.
    local SPLIT = 0.6 -- share of the width for the queue
    local left = CreateFrame("Frame", nil, p)
    left:SetPoint("TOPLEFT", 0, ROW2_Y - 50)
    left:SetPoint("BOTTOM", p, "BOTTOM", 0, 0)
    local right = CreateFrame("Frame", nil, p)
    right:SetPoint("TOPRIGHT", 0, ROW2_Y - 50)
    right:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT", 16, 0)
    p:SetScript("OnSizeChanged", function(self, w) if w and w > 0 then left:SetWidth(w * SPLIT) end end)
    left:SetWidth(440)

    -- Queue: one row per player, name on top and "invited · guild chat · 2 min ago" under it,
    -- Invite and ✕ on the right.
    local queueHeader = K.NewLabel(left, "", "GameFontNormal")
    queueHeader:SetPoint("TOPLEFT", 8, 0)
    -- Invite right away, at the right end of that line: it decides what the queue does.
    local auto = K.NewCheckbox(left, L["Invite right away"], function(self)
        ns.db.invites.auto = self:GetChecked() and true or false
        Changed()
    end)
    auto:SetSize(26, 26)
    local autoText = auto.Text or auto.text
    autoText:ClearAllPoints()
    autoText:SetPoint("RIGHT", left, "TOPRIGHT", -6, -6)
    auto:ClearAllPoints()
    auto:SetPoint("RIGHT", autoText, "LEFT", -2, 0)
    K.WithTooltip(auto, { L["Invite right away"], L["Ticked: the queue sends the invites on its own. Unticked: they wait for you to click Invite."] })
    local box = K.NewScrollList(left, 38, function(row, entry)
        if not row.init then
            row.init = true
            K.RowBackground(row)
            ns.PlayerTip.Row(row)
            row.name = K.NewLabel(row, "")
            row.name:SetPoint("TOPLEFT", 8, -4)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.info = K.NewLabel(row, "", "GameFontDisableSmall")
            row.info:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
            row.remove = K.NewIconButton(row, "remove", L["Remove from the queue"])
            row.remove:SetPoint("RIGHT", -10, 0)
            row.invite = K.NewButton(row, L["Invite"], 80, 22)
            row.invite:SetPoint("RIGHT", row.remove, "LEFT", -10, 0)
            row.name:SetPoint("RIGHT", row.invite, "LEFT", -8, 0)
            row.info:SetPoint("RIGHT", row.invite, "LEFT", -8, 0)
            row.info:SetJustifyH("LEFT")
            row.info:SetWordWrap(false)
            row.remove:SetScript("OnClick", function() Invites:Remove(row.entry.name) end)
            row.invite:SetScript("OnClick", function() Invites:InviteNow(row.entry) end)
        end
        row.entry = entry
        row.name:SetText(PlayerText(entry.name, entry.tag))
        local status = entry.status == "invited" and ("|cffffd100" .. L["invited"] .. "|r") or L["waiting"]
        -- "Right away" mode: an allied player not confirmed yet waits for the Invite button.
        if entry.status == "queued" and Settings().auto and WaitsForClick(entry) then
            status = "|cffff9900" .. L["waits for your click"] .. "|r"
        end
        local source = L[SOURCE_TEXT[entry.source] or entry.source]
        if entry.source == "ally" and ns.Vouch then source = source .. ns.Vouch:Mark(entry.name) end
        local function About() return status .. "  \194\183  " .. source .. "  \194\183  " .. K.Ago(entry.time) end
        row.info:SetText(About())
        PlayerRow(row, entry.name, entry.tag, About)
        row.invite:SetShown(entry.status == "queued")
    end)
    box:SetPoint("TOPLEFT", 4, -26)
    box:SetPoint("BOTTOMRIGHT", -20, 40)
    Framed(left, box)

    local nextButton = K.NewButton(left, L["Invite next"], 160)
    nextButton:SetPoint("BOTTOMLEFT", 2, 4)
    nextButton:SetScript("OnClick", function() Invites:InviteNext() end)
    local clear = K.NewButton(left, L["Clear the queue"], 160)
    clear:SetPoint("LEFT", nextButton, "RIGHT", 8, 0)
    clear:SetScript("OnClick", function() Invites:Clear() end)

    -- Last results: newest first, the result in color.
    local RESULT_COLOR = { joined = "20ff20", declined = "ff9900", busy = "ff9900", offline = "ff4040",
        noanswer = "808080", removed = "808080" }
    K.NewLabel(right, L["Last results"], "GameFontNormal"):SetPoint("TOPLEFT", 8, 0)
    local recentBox = K.NewScrollList(right, 34, function(row, r)
        if not row.init then
            row.init = true
            K.RowBackground(row)
            ns.PlayerTip.Row(row)
            row.name = K.NewLabel(row, "")
            row.name:SetPoint("TOPLEFT", 8, -3)
            row.name:SetPoint("RIGHT", -8, 0)
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.result = K.NewLabel(row, "", "GameFontHighlightSmall")
            row.result:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        end
        row.name:SetText(PlayerText(r.name, r.tag))
        local text = "|cff808080" .. date("%H:%M", r.time) .. "|r  |cff" .. (RESULT_COLOR[r.result] or "ffffff")
            .. L[RESULT_TEXT[r.result] or r.result] .. "|r"
        row.result:SetText(text)
        PlayerRow(row, r.name, r.tag, function() return text end)
    end)
    p.queueList, p.resultList = box, recentBox
    recentBox:SetPoint("TOPLEFT", 4, -26)
    recentBox:SetPoint("BOTTOMRIGHT", -20, 40)
    Framed(right, recentBox)
    local clearResults = K.NewButton(right, L["Clear the results"], 160)
    clearResults:SetPoint("BOTTOMLEFT", 2, 4)
    clearResults:SetScript("OnClick", function() Invites:ClearResults() end)

    function p:Refresh()
        local s = ns.db.invites
        -- (Through the module, not its locals: demo mode answers these.)
        local queue, recent = Invites:GetQueue(), Invites:GetRecent()
        local queued = 0
        for _, entry in ipairs(queue) do if entry.status == "queued" then queued = queued + 1 end end
        if Invites:IsActive() then
            toggle:SetText("|cff20ff20" .. format(L["Stop (%d min)"], Invites:MinutesLeft()) .. "|r")
        else
            toggle:SetText(L["Start"])
        end
        auto:SetChecked(s.auto)
        if setChoice.GenerateMenu then setChoice:GenerateMenu() end
        if length.GenerateMenu then length:GenerateMenu() end
        local mine = Invites:GetSet().words
        words:SetText(#mine > 0 and table.concat(mine, ", ")
            or "|cffff9900" .. L["This set has no keywords yet: nobody gets in with it."] .. "|r")
        local runners, overlap = Invites:GetRunners(), false
        for _, r in ipairs(runners) do overlap = overlap or #r.shared > 0 end
        local count = #runners == 1 and L["1 other is inviting"] or format(L["%d others are inviting"], #runners)
        others:SetText(#runners == 0 and "" or ((overlap and "|cffff9900" or "|cffd0d0d0") .. count .. "|r"))
        guild:SetChecked(s.guild ~= false)
        whispers:SetChecked(s.whispers)
        allied:SetShown(ns.Alliance:IsActive())
        allied:SetChecked(s.allied == true)
        -- Listening to nothing: say so (it's on, but nobody can get in).
        local deaf = s.guild == false and not s.whispers and not (s.allied and ns.Alliance:IsActive())
        local why = Invites.blocked or (deaf and L["Not listening anywhere: tick guild chat, whispers or allied guilds."]) or ""
        blocked:SetText(why)
        queueHeader:SetText(#queue > 0 and format(L["Queue (%d)"], #queue) or L["Queue"])
        K.SetListData(box, queue)
        nextButton:SetEnabled(queued > 0)
        clear:SetEnabled(#queue > 0)
        K.SetListData(recentBox, recent)
        clearResults:SetEnabled(#recent > 0)
    end
    Invites:OnChange(function() if p:IsShown() then p:Refresh() end end)
    tickers[#tickers + 1] = p
    return p
end

-- The keyword sets: the list on the left, the one picked on the right. No Save: every change
-- applies at once, the name when the player leaves its box.
function ns.BuildInvitesSettingsPanel()
    local K = ns.UIKit
    local p = K.NewPanel()
    K.NewPageTitle(p, L["Keyword sets"])
    local back = K.NewButton(p, L["Back"], 100, 24)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() ns.UI:ShowPage("autoinvite") end)
    local intro = K.NewLabel(p, L["One set per group (+1, +2...) when several leaders invite at once."], "GameFontHighlightSmall")
    intro:SetPoint("TOPLEFT", 8, -32)

    local LEFT_W, TOP_Y = 230, -56
    local ORANGE = "|cffff9900"
    local editing       -- the set shown on the right
    local named         -- the set whose name is in the box
    local tooLong = false -- words too long to add are still in the box

    -- Left: the sets ---------------------------------------------------------------------------
    local list = K.NewScrollList(p, 38, function(row, set)
        if not row.init then
            row.init = true
            K.RowBackground(row)
            row.glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
            row.glow:SetPoint("TOPLEFT", 0, -1)
            row.glow:SetPoint("BOTTOMRIGHT", 0, 1)
            row.glow:SetColorTexture(1, 0.82, 0, 0.18)
            row.hover = row:CreateTexture(nil, "BACKGROUND", nil, 2)
            row.hover:SetAllPoints(row.glow)
            row.hover:SetColorTexture(1, 1, 1, 0.06)
            row.hover:Hide()
            row.used = K.NewLabel(row, "|cff20ff20" .. L["in use"] .. "|r", "GameFontHighlightSmall")
            row.used:SetPoint("TOPRIGHT", -6, -6)
            row.name = K.NewLabel(row, "")
            row.name:SetJustifyH("LEFT")
            row.name:SetWordWrap(false)
            row.words = K.NewLabel(row, "", "GameFontDisableSmall")
            row.words:SetPoint("BOTTOMLEFT", 8, 5)
            row.words:SetPoint("RIGHT", -6, 0)
            row.words:SetJustifyH("LEFT")
            row.words:SetWordWrap(false)
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self) self.hover:Show() end)
            row:SetScript("OnLeave", function(self) self.hover:Hide() end)
            row:SetScript("OnMouseUp", function(self) p:Edit(self.set) end)
        end
        row.set = set
        local used = set == Invites:GetSet()
        row.used:SetShown(used)
        row.name:ClearAllPoints()
        row.name:SetPoint("TOPLEFT", 8, -5)
        if used then row.name:SetPoint("RIGHT", row.used, "LEFT", -6, 0) else row.name:SetPoint("RIGHT", -6, 0) end
        row.name:SetText(set.name or "")
        row.words:SetText(#set.words > 0 and table.concat(set.words, ", ") or L["no keywords"])
        row.glow:SetShown(set == editing)
    end)
    list:SetPoint("TOPLEFT", 12, TOP_Y - 4)
    list:SetPoint("BOTTOMLEFT", 12, 44)
    list:SetWidth(LEFT_W - 22)
    Framed(p, list)
    local newSet = K.NewButton(p, L["New set"], 130, 24)
    newSet:SetPoint("BOTTOMLEFT", 6, 6)

    -- Right: the set picked ----------------------------------------------------------------------
    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPLEFT", 8 + LEFT_W + 20, TOP_Y)
    side:SetPoint("BOTTOMRIGHT", -8, 6)

    K.NewLabel(side, L["Name"], "GameFontNormal"):SetPoint("TOPLEFT", 0, 0)
    local name = K.NewInput(side, 230, 24)
    name:SetPoint("TOPLEFT", 6, -16)
    local inUse = K.NewLabel(side, "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff20ff20" .. L["Set in use"] .. "|r")
    inUse:SetPoint("LEFT", name, "RIGHT", 12, 0)
    local use = K.NewButton(side, L["Use this set"], 140, 24)
    use:SetPoint("LEFT", name, "RIGHT", 10, 0)
    use:SetScript("OnClick", function()
        local i = Invites:SetIndex(editing)
        if i then Invites:UseSet(i) end
    end)

    -- Written to the set it was read from, whichever is shown by then.
    local function KeepName()
        if not named then return end
        Invites:RenameSet(named, name:GetText())
        if name:GetText() ~= named.name then name:SetText(named.name or "") end
    end
    name:HookScript("OnEditFocusLost", KeepName)
    name:SetScript("OnEnterPressed", function(self)
        KeepName()
        self:ClearFocus()
    end)
    name:SetScript("OnEscapePressed", function(self)
        if named then self:SetText(named.name or "") end
        self:ClearFocus()
    end)

    local wordsTitle = K.NewLabel(side, "", "GameFontNormal")
    wordsTitle:SetPoint("TOPLEFT", 0, -54)
    local add = K.NewInput(side, 230, 200) -- (several at once, with commas)
    add:SetPoint("TOPLEFT", 6, -70)
    K.SetPlaceholder(add, L["Add a keyword..."])
    local addButton = K.NewButton(side, L["Add"], 100, 24)
    addButton:SetPoint("LEFT", add, "RIGHT", 10, 0)
    local function AddTyped()
        local rest = Invites:AddWords(editing, add:GetText())
        tooLong = rest ~= ""
        add:SetText(rest)
        p:Refresh()
    end
    addButton:SetScript("OnClick", AddTyped)
    -- (Enter keeps the focus for the next word; with nothing typed, it leaves the box)
    add:SetScript("OnEnterPressed", function(self)
        if strtrim(self:GetText()) == "" then self:ClearFocus() else AddTyped() end
    end)
    add:HookScript("OnTextChanged", function(self, user)
        addButton:SetEnabled(strtrim(self:GetText()) ~= "")
        if user and tooLong then
            tooLong = false
            p:Refresh()
        end
    end)

    -- The words, as tags that wrap, in a box that scrolls when they don't fit.
    local TAG_H, TAG_GAP = 24, 6
    local holder = CreateFrame("Frame", nil, side, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", 0, -100)
    holder:SetPoint("BOTTOMRIGHT", 0, 112)
    K.BoxBackdrop(holder, { 0, 0, 0, 0.35 }, { 0.4, 0.4, 0.4, 1 })
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 8, -8)
    scroll:SetPoint("BOTTOMRIGHT", -28, 8)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(1, 1)
    scroll:SetScrollChild(content)
    if scroll.ScrollBar then scroll.ScrollBar:Hide() end
    scroll:HookScript("OnScrollRangeChanged", function(self, _, range)
        if self.ScrollBar then self.ScrollBar:SetShown((range or 0) > 0.5) end
    end)
    local tags = {}
    local function NewTag()
        local tag = CreateFrame("Frame", nil, content, "BackdropTemplate")
        tag:SetHeight(TAG_H)
        tag.text = K.NewLabel(tag, "")
        tag.text:SetPoint("LEFT", 8, 0)
        tag.text:SetJustifyH("LEFT")
        tag.text:SetWordWrap(false)
        tag.remove = K.NewIconButton(tag, "remove", nil, 16)
        tag.remove:SetPoint("RIGHT", -5, 0)
        tag.remove:SetScript("OnClick", function()
            GameTooltip:Hide() -- (the button is another word's now)
            Invites:RemoveWord(editing, tag.word)
        end)
        tags[#tags + 1] = tag
        return tag
    end
    -- shared: [i] = true, the words another runner uses too.
    local shared = {}
    local function LayoutTags()
        if not editing then return end
        local width = scroll:GetWidth() or 0
        if width < 100 then width = 440 end -- (not laid out yet: again once it is)
        local x, y = 0, 0
        for i, word in ipairs(editing.words) do
            local tag = tags[i] or NewTag()
            tag.word = word
            tag.remove.tooltip = format(L["Remove \"%s\""], word)
            tag.text:SetWidth(0) -- (its own width again)
            tag.text:SetText((shared[i] and ORANGE or "|cffffffff") .. word .. "|r")
            local room = width - 8 - 6 - 16 - 5
            local textW = math.min(room, math.ceil(tag.text:GetStringWidth()) + 1)
            tag.text:SetWidth(textW)
            local w = textW + 8 + 6 + 16 + 5
            if x > 0 and x + w > width then x, y = 0, y + TAG_H + TAG_GAP end
            tag:SetWidth(w)
            tag:ClearAllPoints()
            tag:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
            K.BoxBackdrop(tag, { 0.13, 0.11, 0.09, 1 }, shared[i] and { 1, 0.6, 0, 0.8 } or { 0.5, 0.45, 0.35, 1 })
            tag:Show()
            x = x + w + TAG_GAP
        end
        for i = #editing.words + 1, #tags do tags[i]:Hide() end
        content:SetSize(width, y + TAG_H)
    end
    scroll:HookScript("OnSizeChanged", LayoutTags)

    local note = K.NewLabel(side, "", "GameFontHighlightSmall")
    note:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 2, -6)
    note:SetPoint("RIGHT", side, "RIGHT", -2, 0)
    note:SetJustifyH("LEFT")
    note:SetMaxLines(2)
    local noteHit = ns.PlayerTip.Hit(side, note) -- (one other inviter: their tooltip)
    local rule = K.NewLabel(side, L["The message must be the keyword alone: \"inv\" yes, \"who can inv Bob?\" no. Capitals and a final ! or ? don't count."], "GameFontDisableSmall")
    rule:SetJustifyH("LEFT")

    local delete = K.NewButton(side, L["Delete this set"], 170, 24)
    delete:SetPoint("BOTTOMRIGHT", 0, 0)
    delete:SetScript("OnClick", function()
        KeepName()
        local set = editing
        ns.ConfirmDialog({ kind = "deleteKeywordSet", text = format(L["Delete the set \"%s\"?"], set.name or ""), buttons = {
            { text = L["Delete"], onClick = function()
                local shown = set == editing
                local after = Invites:DeleteSet(set)
                if shown then p:Edit(after) end
            end },
            { text = L["Cancel"] },
        } })
    end)

    -- Shows a set on the right. The name typed for the one before is kept, a word not added isn't.
    function p:Edit(set)
        KeepName()
        name:ClearFocus()
        if set ~= editing then
            tooLong = false
            add:SetText("")
            add:ClearFocus()
            scroll:SetVerticalScroll(0)
        end
        editing = set
        self:Refresh()
    end

    newSet:SetScript("OnClick", function()
        local set = Invites:NewSet()
        p:Edit(set)
        if list.ScrollToElementDataIndex and ScrollBoxConstants then
            list:ScrollToElementDataIndex(#Sets(), ScrollBoxConstants.AlignEnd, nil, ScrollBoxConstants.NoScrollInterpolation)
        end
        name:SetFocus()
        name:HighlightText()
    end)

    p:SetScript("OnHide", function()
        KeepName()
        name:ClearFocus()
        add:ClearFocus()
    end)
    p.name, p.add, p.addButton, p.newSet, p.use, p.delete, p.tags, p.note, p.noteHit = name, add, addButton, newSet, use, delete, tags, note, noteHit

    function p:Refresh()
        if not editing or not Invites:SetIndex(editing) then editing = Invites:GetSet() end
        local set, sets = editing, Sets()
        K.SetListData(list, sets)
        -- (not while it's being typed)
        if named ~= set or not name:HasFocus() then
            named = set
            if name:GetText() ~= set.name then
                name:SetText(set.name or "")
                name:SetCursorPosition(0)
            end
        end
        local used = set == Invites:GetSet()
        inUse:SetShown(used)
        use:SetShown(not used)
        delete:SetEnabled(#sets > 1)
        wordsTitle:SetText(format(L["Keywords (%d)"], #set.words))
        addButton:SetEnabled(strtrim(add:GetText()) ~= "")

        wipe(shared)
        local names, only = {}, nil
        for _, r in ipairs(Invites:GetRunners(set)) do
            if #r.shared > 0 then
                names[#names + 1] = "|r" .. PlayerText(r.name, r.tag) .. ORANGE
                only = r
            end
            for _, theirs in ipairs(r.shared) do
                for i, word in ipairs(set.words) do
                    if Invites.SameWord(word, theirs) then shared[i] = true end
                end
            end
        end
        LayoutTags()

        local text = ""
        if tooLong then
            text = format(L["%d characters at most per keyword."], WORD_MAX)
        elseif #set.words == 0 then
            text = L["This set has no keywords yet: nobody gets in with it."]
        elseif #names == 1 then
            text = format(L["Orange: %s also invites with these keywords."], names[1])
        elseif #names > 1 then
            text = format(L["Orange: %s also invite with these keywords."], table.concat(names, ", "))
        end
        note:SetText(text ~= "" and ORANGE .. text .. "|r" or "")
        local about = not tooLong and #names == 1 and only or nil
        noteHit:Set(about and about.name, about and { tag = about.tag })
        rule:ClearAllPoints()
        if text ~= "" then
            rule:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -6)
        else
            rule:SetPoint("TOPLEFT", holder, "BOTTOMLEFT", 2, -6)
        end
        rule:SetPoint("RIGHT", side, "RIGHT", -2, 0)
    end
    return p
end

-- Who may use auto-invite, a step of the Configuration page (players who can edit the Guild
-- Info): everyone, some ranks, or nobody. The page saves it with the rest (an LT:ai line).
-- box:GetRule() the choice shown, box:Reset() back to the Guild Info, box:Refresh();
-- onChange() when the player changes it. Its height follows the rank list.
function ns.NewAutoInviteRule(parent, onChange)
    local K = ns.UIKit
    local box = CreateFrame("Frame", nil, parent)
    box:SetSize(600, 40)

    local draft -- { mode = "all" | "ranks" | "off", ranks = { [rankIndex] = true } }, nil: the saved one
    local function Saved()
        local rule = ns.Alliance:GetAutoInvite()
        if rule == "off" then return { mode = "off", ranks = {} } end
        if type(rule) == "table" then return { mode = "ranks", ranks = CopyTable(rule) } end
        return { mode = "all", ranks = {} }
    end
    local function Draft()
        draft = draft or Saved()
        return draft
    end

    function box:GetRule()
        local d = Draft()
        return d.mode == "off" and "off" or (d.mode == "ranks" and d.ranks) or nil
    end
    function box:Reset() draft = nil end

    local mode = K.NewChoice(box, 220, {
            { text = L["Everyone"], value = "all" },
            { text = L["Only some ranks"], value = "ranks" },
            { text = L["Nobody"], value = "off" },
        }, function() return Draft().mode end, function(m)
            Draft().mode = m
            onChange()
        end)
    mode:SetPoint("TOPLEFT", 10, 0)

    -- One checkbox per guild rank (the game's names, guild master first), in two columns.
    local RANK_ROW, RANK_COL = 26, 200
    local rankChecks = {}
    for i = 1, 10 do
        local cb = K.NewCheckbox(box, "", function(self)
            Draft().ranks[i - 1] = self:GetChecked() and true or nil
            onChange()
        end)
        cb:SetPoint("TOPLEFT", 6 + ((i - 1) % 2) * RANK_COL, -30 - math.floor((i - 1) / 2) * RANK_ROW)
        cb:Hide()
        rankChecks[i] = cb
    end

    function box:Refresh()
        if mode.GenerateMenu then mode:GenerateMenu() end
        local d = Draft()
        local real = GuildControlGetNumRanks and GuildControlGetNumRanks() or 0
        -- Test mode outside a real guild: five plain ranks to try it with.
        if real == 0 and ns.Guild:IsSandbox() then real = 5 end
        local count = d.mode == "ranks" and math.min(10, real) or 0
        for i, cb in ipairs(rankChecks) do
            local shown = i <= count
            cb:SetShown(shown)
            if shown then
                local name = GuildControlGetRankName and GuildControlGetRankName(i) or ""
                if cb.Text then cb.Text:SetText(name ~= "" and name or format(L["Rank %d"], i - 1)) end
                cb:SetChecked(d.ranks[i - 1] == true)
            end
        end
        self:SetHeight(28 + math.ceil(count / 2) * RANK_ROW)
    end
    return box
end

-- Its side tab (UI.lua's window). Hidden in Options: still opened from its chat link, until
-- another page is shown. A horn, calling people in.
ns.RegisterTab({ key = "autoinvite", label = "Auto-invite", feature = "autoinvite", order = 60,
    icon = { "Interface\\Icons\\INV_Misc_Horn_01", "Interface\\Icons\\Ability_Warrior_BattleShout" },
    pages = { "autoinvite", "autoinviteSettings" },
    build = { autoinvite = ns.BuildInvitesPanel, autoinviteSettings = ns.BuildInvitesSettingsPanel },
    allowed = function() return Invites:IsShown() or (ns.UI.autoInviteAsked and Invites:IsAllowed()) end,
    badge = function(page) return page == "autoinvite" and #Invites:GetQueue() or 0 end,
    active = function() return Invites:IsActive() end,
    status = function()
        if not Invites:IsActive() then return {} end
        return { { format(L["Auto-invite: %d in the queue"], #Invites:GetQueue()), 1, 1, 1 } }
    end,
})

-- Its part of the minimap button. Menu: start it, or (running) its page, where the Stop button
-- is. Not at all when the officers turned it off for my rank, or its tab is off in Options.
-- Its first-time tutorial step (Tutorial.lua): only once the module is on (off by default), and
-- only for players allowed to use it (its tab is there).
ns.RegisterTutorialStep({ feature = "autoinvite", order = 60, id = "autoinvite", section = "autoinvite",
    title = L["Auto-invite"],
    text = L["Start it before an event: guild members who type a keyword like +1 in guild chat get a group invite. It stops on its own after a while."],
    target = function(UI)
        local p = UI:Panel("autoinvite")
        if p and p.toggle and p.toggle:IsVisible() then return p.toggle, "below" end
        return UI:SideTab("autoinvite"), "left"
    end })

ns.RegisterMinimap({ feature = "autoinvite", order = 60,
    menu = function(root, kit)
        if not Invites:IsShown() then return end
        if Invites:IsActive() then
            root:CreateButton(kit.On(L["Auto-invite"]), function() ns.UI:ShowAutoInvite() end)
        else
            root:CreateButton(L["Start auto-invite"], function()
                Invites:Toggle()
                ns.UI:ShowAutoInvite()
            end)
        end
        kit.Divider(root)
    end,
    tooltip = function(tooltip)
        if Invites:IsActive() then
            tooltip:AddLine(format(L["Auto-invite: %d in the queue"], #Invites:GetQueue()), 0.1, 1, 0.1)
        end
    end,
    on = function() return Invites:IsActive() end,
    listen = function(update) Invites:OnChange(update) end,
})
