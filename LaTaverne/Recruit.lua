-- Recruiting between the guilds of an alliance: moving a character (often an alt) to another
-- guild, without catching a recruiter online by luck.
--
-- Recruiter: a member who may invite to the guild says they're available to recruit. For this
-- session only: a /reload keeps it, a logout ends it. At a real login (not a /reload) a popup asks
-- whether they are: Yes, No, or Don't ask again (until they turn it on themselves). In a dungeon
-- they stay available, marked "in a dungeon". They see who's looking on the page: no popup, the
-- ones looking make the effort of reaching them.
-- Looking for a recruiter: a member ticks one or more guilds of the alliance (their own too),
-- with a short note, until they turn it off or for this session only; they arrange the rest
-- together. It ends by itself once they've joined one of those guilds (not one that was already
-- theirs). Only those guilds' recruiters show it.
-- Popup: the one looking is told when a recruiter of one of those guilds becomes available, and
-- again when that recruiter comes out of a dungeon. Never during a fight, one popup at a time.
-- Watching: a character outside the alliance (often the alt that wants to move) looks too, with
-- the setup another character of mine saved (Alliance.lua). It hears the recruiters and gets the
-- popup, but sends nothing: their recruiters don't see it, it whispers them. A request is shown
-- (and can be stopped) on any character that has one, alliance or not.
--
-- Messages (the sender's guild comes with every allied message):
--   RCT       recruiter -> alliance and own guild   available to recruit: inst (in a dungeon or a raid), raid (after
--             2.0.0-alpha1: it's a raid), class, level
--   RCT_OFF   recruiter -> alliance and own guild   not anymore
--   JOIN      looking -> the alliance for the allied guilds, the guild channel for their own guild:
--             to (a list of guilds), note, class, level
--   JOIN_OFF  looking -> that channel               not anymore (for those guilds)
--   RCT_HOW   anyone -> alliance and own guild      just explained in guild chat how to find a recruiter
--             (SayHow): nobody can again for HOW_AGAIN. RCT and JOIN repeat when (how, a server
--             time) while that lasts, for those who logged in since.
-- Each one again every HEARTBEAT while on; someone silent for EXPIRE is gone.
local ADDON, ns = ...
ns.PerfMark("Recruit")
local Recruit = ns.NewModule("Recruit", "recruiting")
local when = ns.WhenOn(Recruit) -- (handlers registered only while the feature is on)
local L = ns.L

local HEARTBEAT = 60
local EXPIRE = 150
local NOTE_MAX = 80
local ASK_DELAY = 8            -- seconds after the alliance channel is ready: the login question
local ANNOUNCE_AGAIN = 10 * 60 -- the same recruiter (or candidate) shows up again: popup only after this long
local HOW_AGAIN = 10 * 60      -- the how-to in guild chat: once per this long for the whole alliance
local LOGIN_HOLD = 15          -- Yes to the login question: the others hear it this long after (time to settle in)

local recruiters = {} -- others: [key] = { key, name, guild, tag, inst, raid, class, level, seen }
local candidates = {} -- others wanting my guild: [key] = { key, name, guild, tag, to, note, class, level, seen }
local announced = {}  -- [key] = GetTime() of the last popup about them
local pending = { found = {} } -- recruiters to tell about, waiting for the end of a fight or a popup: [key] = true
local callbacks = {}
local sentRct = false
local sentJoin = { guild = false, ally = false } -- my request went out on that channel
local initialLogin -- true after a real login, false after a /reload (nil until the first loading screen)
local rctHoldUntil -- GetTime(): recruiting from the login question goes out only then
local heardFor -- my guild's name when what's above was heard ("" for none; nil until known)

function Recruit:OnChange(fn) callbacks[#callbacks + 1] = fn end
local function Changed()
    for _, fn in ipairs(callbacks) do fn() end
    if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
end

-- Saved per character: recruit = { on, noAsk }, join = { to = { guilds }, note, keep, from }.
local function Store()
    local key = ns.FullName("player")
    ns.db.chars[key] = ns.db.chars[key] or {}
    local db = ns.db.chars[key]
    db.recruit = db.recruit or {}
    return db
end

local function InDungeon()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid") or false
end

local function InRaidInstance()
    if not InDungeon() then return false end
    local _, kind = IsInInstance()
    return kind == "raid"
end

-- Where a recruiter is busy: "in a raid", "in a dungeon" (a raid too, said by 2.0.0-alpha1 and
-- before), or nil.
function Recruit.BusyText(e)
    return e.inst and (e.raid and L["in a raid"] or L["in a dungeon"]) or nil
end

local function Fighting()
    return (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) or false
end

local function ClassLevel(p)
    local _, class = UnitClass("player")
    p.class, p.level = class, UnitLevel("player")
    p.how = Recruit:HowWait() > 0 and ns.db[Recruit.HowKey()] or nil
    return p
end

-- The guild name in a message, checked: a string the alliance knows.
local function GuildOf(p)
    return type(p.g) == "string" and p.g or nil
end

-- A guild's name with its tag after it, "Guild Name [TAG]" (the tag in the allied tags' blue),
-- as everywhere recruiting names a guild.
function Recruit.GuildLabel(name)
    if type(name) ~= "string" then return "?" end
    local tag = ns.Alliance:GetTag(name)
    return name:gsub("|", "||") .. (tag and (" |cff8fb8e8[" .. tag:gsub("|", "||") .. "]|r") or "")
end
local GuildLabel = Recruit.GuildLabel

-- Me ----------------------------------------------------------------------------------------

-- May I invite to my guild? (Everyone may in test mode, like the officer tools.)
function Recruit:CanRecruit()
    if not ns.Guild:InGuild() then return false end
    if ns.Guild:IsSandbox() then return true end
    if type(CanGuildInvite) == "function" then return CanGuildInvite() and true or false end
    if C_GuildInfo and type(C_GuildInfo.CanGuildInvite) == "function" then return C_GuildInfo.CanGuildInvite() and true or false end
    return false
end

-- Recruiting needs the alliance (the candidates are in the allied guilds), or a setup borrowed
-- to watch (Alliance.lua). A request on: always, so that it can be stopped. One too old to
-- borrow: the page says how to refresh it.
function Recruit:IsAvailable()
    return ns.Alliance:IsActive() or ns.Alliance:IsBorrowing() or self:GetJoin() ~= nil
        or ns.Alliance:GetStaleBorrow() ~= nil
end

-- May I recruit here: may invite, and my guild is in an alliance (an outside guild isn't the
-- alliance's business).
function Recruit:CanRecruitHere()
    return ns.Alliance:IsActive() and self:CanRecruit()
end

-- Looking from outside the alliance, with a borrowed setup: heard, but not seen.
function Recruit:IsWatching()
    return not ns.Alliance:IsActive() and ns.Alliance:IsBorrowing()
end

-- A recruiter's mark, as vouching gives it; watching, one not seen in their guild by one of my
-- characters is "not checked yet" (nobody could be asked).
function Recruit.Mark(e)
    local mark = ns.Vouch and ns.Vouch:Mark(e.name) or ""
    if mark == "" and e.unchecked then mark = " |cffff9900(" .. L["not checked yet"] .. ")|r" end
    return mark
end

function Recruit:IsRecruiting()
    return Store().recruit.on == true and self:CanRecruit()
end

-- My candidacy: { to = { guilds }, note, keep, from } or nil.
function Recruit:GetJoin()
    local j = Store().join
    if type(j) ~= "table" then return nil end
    if type(j.to) == "string" then j.to = { j.to } end -- (one guild, saved by an earlier test build)
    if type(j.to) ~= "table" or #j.to == 0 then return nil end
    return j
end

local function SameGuild(a, b)
    return type(a) == "string" and type(b) == "string" and strtrim(a):lower() == strtrim(b):lower()
end

-- Is that guild one of those my candidacy j picked?
function Recruit.Wants(j, guild)
    if not j then return false end
    for _, g in ipairs(j.to) do
        if SameGuild(g, guild) then return true end
    end
    return false
end
local Wants = Recruit.Wants

-- A guild I can look for a recruiter of: one of the alliance, mine included; watching, one of
-- the borrowed setup.
local function InAlliance(name)
    if not ns.Alliance:IsActive() then return ns.Alliance:IsBorrowedGuild(name) end
    return (ns.Alliance:IsAllied(name) or ns.Guild:IsMyGuild(name)) and true or false
end

-- The guilds of my request still in the alliance: those it goes out to.
function Recruit:JoinGuilds()
    local j, out = self:GetJoin(), {}
    if not j then return out end
    for _, g in ipairs(j.to) do
        if InAlliance(g) then out[#out + 1] = g end
    end
    return out
end

-- My request is going out: at least one of its guilds is still in the alliance.
function Recruit:IsJoinSent()
    return #self:JoinGuilds() > 0
end

local broadcastPending = false
function Recruit:Broadcast()
    if broadcastPending then return end
    broadcastPending = true
    C_Timer.After(1, function()
        broadcastPending = false
        local active = ns.Alliance:IsActive()
        -- A recruiter: to the allied guilds and to my own guild (its members look for one too).
        local hold = rctHoldUntil and rctHoldUntil - GetTime() or 0
        if self:IsRecruiting() and active and hold > 0 then
            -- Just said Yes at login: not yet (those looking would whisper at once).
            C_Timer.After(hold + 0.1, function() Recruit:Broadcast() end)
        elseif self:IsRecruiting() and active then
            local p = { inst = InDungeon() and 1 or nil, raid = InRaidInstance() and 1 or nil }
            ns.Comm:SendAlly("RCT", ClassLevel(p))
            ns.Comm:Send("RCT", ClassLevel({ inst = p.inst, raid = p.raid }))
            sentRct = true
        elseif sentRct then
            if active then ns.Comm:SendAlly("RCT_OFF", {}) end
            ns.Comm:Send("RCT_OFF", {})
            sentRct = false
        end
        -- Looking for a recruiter: of my own guild on the guild channel, of the allied ones on the
        -- alliance's (one message for all of them).
        local j, mine, allied = self:GetJoin(), nil, {}
        if active then
            for _, g in ipairs(self:JoinGuilds()) do
                if ns.Guild:IsMyGuild(g) then mine = g else allied[#allied + 1] = g end
            end
        end
        local note = j and j.note ~= "" and j.note or nil
        if mine then
            ns.Comm:Send("JOIN", ClassLevel({ to = { mine }, note = note }))
            sentJoin.guild = true
        elseif sentJoin.guild then
            ns.Comm:Send("JOIN_OFF", {})
            sentJoin.guild = false
        end
        if #allied > 0 then
            ns.Comm:SendAlly("JOIN", ClassLevel({ to = allied, note = note }))
            sentJoin.ally = true
        elseif sentJoin.ally then
            if active then ns.Comm:SendAlly("JOIN_OFF", {}) end
            sentJoin.ally = false
        end
    end)
end

-- Turn recruiting on or off. byHand: turned on from the page or the slash command, which also
-- brings the login question back.
function Recruit:SetRecruiting(on, byHand)
    local s = Store().recruit
    if on and not self:CanRecruit() then return false end
    s.on = on and true or nil
    if on and byHand then s.noAsk = nil end
    -- From the login question: a little time to settle in first. By hand: at once.
    rctHoldUntil = on and not byHand and GetTime() + LOGIN_HOLD or nil
    if ns.CloseConfirmDialog then ns.CloseConfirmDialog("recruitAsk") end
    self:Broadcast()
    ns.Print(on and format(L["You're available to recruit for %s until you log out."], GuildLabel(ns.Guild:GetName()))
        or L["You're no longer available to recruit."])
    Changed()
    return true
end

-- Start (or change) my candidacy. guilds: a list of guild names (or one name). keep: until I
-- turn it off (true) or this session only. Returns ok, error text.
-- A guild already in the request stays even when this character's setup doesn't list it (the
-- request was started on another character): only unticking it takes it out. With no alliance
-- here (none to borrow either), a request can still lose guilds, never gain one.
function Recruit:SetJoin(guilds, note, keep)
    local had = {}
    local old = self:GetJoin()
    for _, g in ipairs(old and old.to or {}) do had[strtrim(g):lower()] = true end
    if not (ns.Alliance:IsActive() or ns.Alliance:IsBorrowing()) then
        for _, g in ipairs(type(guilds) == "table" and guilds or { guilds }) do
            if type(g) ~= "string" or not had[strtrim(g):lower()] then return false, L["Recruiting needs a Guild Alliance."] end
        end
    end
    local to, seen = {}, {}
    for _, g in ipairs(type(guilds) == "table" and guilds or { guilds }) do
        if type(g) == "string" and (InAlliance(g) or had[strtrim(g):lower()]) and not seen[strtrim(g):lower()] then
            seen[strtrim(g):lower()] = true
            to[#to + 1] = g
        end
    end
    if #to == 0 then return false, L["Pick at least one guild of the alliance."] end
    -- from: my guild when I asked (my own guild's recruiters: it doesn't end on being in it).
    local j = { to = to, note = (strtrim(note or ""):gsub("|", "")):sub(1, NOTE_MAX), keep = keep and true or nil,
        from = ns.Guild:GetName() }
    Store().join = j
    self:Broadcast()
    ns.Alliance:UpdateWatch() -- (watching: on the channel while it's on)
    -- Recruiters already available of a guild just added: told at once.
    for _, e in pairs(recruiters) do
        if Wants(j, e.guild) and not Wants(old, e.guild) then Recruit.Announce(e, true) end
    end
    Changed()
    return true
end

function Recruit:StopJoin(reason)
    if not Store().join then return end
    Store().join = nil
    self:Broadcast()
    ns.Alliance:UpdateWatch()
    if reason then ns.Print(reason) end
    Changed()
end

-- The how-to -----------------------------------------------------------------------------------
-- "Is a recruiter online?", asked in guild chat, often by someone without La Taverne: a button
-- writes where to look, as a real guild chat line of mine (the shared guild chat takes it to the
-- allied guilds). ns.db.recruitHowAt: when it was last said in the alliance (server time).

-- In the alliance's language (Alliance:GetLanguage), not this game's: both here, not in Locale.lua.
-- The game takes 255 bytes at most (an accent is 2).
Recruit.HOW_TEXT = {
    fr = "Pour trouver un recruteur : installez l'addon La Taverne (CurseForge ou WowUp), tapez /taverne et ouvrez l'onglet Recrutement (la lettre). Vous y verrez qui est en ligne et pourrez leur écrire.",
    en = "To find a recruiter: get the La Taverne addon (CurseForge or WowUp), type /taverne and open the Recruiting tab (the letter). You'll see who's online and can whisper them.",
}

function Recruit.HowText()
    return Recruit.HOW_TEXT[ns.Alliance:GetLanguage()]
end

-- Where the time it was last said is saved (test mode has its own: the real alliance didn't see it).
function Recruit.HowKey()
    return ns.Guild:IsSandbox() and "recruitHowAtTest" or "recruitHowAt"
end

-- Seconds before anyone may say it again (0: now).
function Recruit:HowWait()
    local at = tonumber(ns.db[self.HowKey()])
    if not at then return 0 end
    return math.max(0, math.min(HOW_AGAIN, at + HOW_AGAIN - GetServerTime()))
end

local howWaiting = false -- the page shows it greyed (Tick brings it back)
-- by: who wrote it, when known; false: me.
local function NoteHow(at, by)
    at = math.min(tonumber(at) or 0, GetServerTime())
    if at <= (tonumber(ns.db[Recruit.HowKey()]) or 0) or GetServerTime() - at >= HOW_AGAIN then return end
    ns.db[Recruit.HowKey()] = at
    howWaiting = true
    Recruit.HowWritten(by) -- (my window about it, if any, closes)
    Changed()
end
Recruit.NoteHow = NoteHow
Recruit.HowChanged = Changed

-- Why it can't be said now, nil when it can.
function Recruit:HowBlocked()
    local wait = self:HowWait()
    if wait > 0 then
        return format(L["Already explained in the alliance: again in %d min."], math.ceil(wait / 60))
    end
    local lockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if lockdown and select(2, pcall(lockdown)) == true then return L["Not during a boss fight."] end
    local other = self:HowTakenBy()
    if other then return format(L["%s is already explaining it."], other) end
end

local wroteAt -- when I wrote it (server time)
-- When it was said, while nobody may say it again yet (nil otherwise); and whether I said it.
function Recruit:HowSaid()
    if self:HowWait() <= 0 then return nil end
    local at = tonumber(ns.db[self.HowKey()])
    return at, at == wroteAt
end

-- Written, from the click on the window's button (RecruitAsk.lua): only when it's my turn.
function Recruit:SayHow()
    if not ns.Alliance:IsActive() or self:HowBlocked() or not self:HasHowTurn() then return false end
    if ns.Guild:IsSandbox() then
        ns.AllyChat:SendTestGuildChat(self.HowText())
    else
        SendChatMessage(self.HowText(), "GUILD")
    end
    ns.Comm:Send("RCT_HOW", {})
    ns.Comm:SendAlly("RCT_HOW", {})
    wroteAt = GetServerTime()
    NoteHow(wroteAt, false)
    return true
end

-- Others ------------------------------------------------------------------------------------

local function Sorted(list)
    local out = {}
    for _, e in pairs(list) do out[#out + 1] = e end
    table.sort(out, function(a, b)
        if (a.guild or "") ~= (b.guild or "") then return (a.guild or "") < (b.guild or "") end
        return a.name < b.name
    end)
    return out
end

-- Available recruiters of the allied guilds, by guild then name. withMe: me too while I'm
-- available to recruit (marked me = true), to see that the others see me; never in the counts
-- or the popups.
function Recruit:GetRecruiters(withMe)
    if not (withMe and self:IsRecruiting() and ns.Alliance:IsActive()) then return Sorted(recruiters) end
    local list = {}
    for key, e in pairs(recruiters) do list[key] = e end
    local name, guild = ns.FullName("player"), ns.Guild:GetName()
    local _, class = UnitClass("player")
    local me = { key = ns.NameKey(name), name = name, guild = guild, tag = guild and ns.Alliance:GetTag(guild),
        inst = InDungeon() or nil, raid = InRaidInstance() or nil, class = class, level = UnitLevel("player"), me = true }
    list[me.key] = me
    return Sorted(list)
end

-- How many of them can help me: recruiters of the guilds my request goes out to.
function Recruit:CountRecruitersForMe()
    local j, n = self:GetJoin(), 0
    if not j then return 0 end
    for _, e in pairs(recruiters) do
        if Wants(j, e.guild) and InAlliance(e.guild) then n = n + 1 end
    end
    return n
end

-- Candidates for my guild (only recruiters see them).
function Recruit:GetCandidates()
    if not self:CanRecruit() then return {} end
    return Sorted(candidates)
end

function Recruit:CountCandidates()
    return #self:GetCandidates()
end

-- Whisper: the chat box opened on them, with that text typed if any (not sent). With the gamepad UI on, a clickable name in the chat
-- instead (opening the chat from addon code then makes the game call protected functions).
function Recruit.Whisper(name, text)
    if ns.GamepadUI() then
        local label = "|cff71d5ff[" .. name .. "]|r"
        local link = GetPlayerLink and GetPlayerLink(name, label) or ("|Hplayer:" .. name .. "|h" .. label .. "|h")
        ns.Print(format(L["Click %s to whisper them."], link) .. (text and (" " .. text) or ""))
        return
    end
    local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    if not tell then return end
    tell(name)
    if not text then return end
    local get = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or _G.ChatEdit_GetActiveWindow
    local box = get and get()
    if box and box.Insert then box:Insert(text) end
end

local function OpenPage()
    if not ns.UI then return end
    ns.UI:Open()
    ns.UI:ShowSection("recruiting")
end
Recruit.OpenPage = OpenPage

-- Popups --------------------------------------------------------------------------------------
-- Only the one looking for a recruiter is told: they make the effort of reaching them. Recruiters
-- just see who's looking, on the page. One popup at a time: the next waits for this one to close.

local ShowPending -- (below)

local function DialogOpen()
    return ns.IsConfirmDialogShown("recruitFound") or ns.IsConfirmDialogShown("recruitAsk")
        or ns.IsConfirmDialogShown("recruitHow")
end

-- The recruiters of the guilds I look for who are waiting to be told about, in one popup.
local function ShowFound()
    local j = Recruit:GetJoin()
    if not j then wipe(pending.found) return end
    local list = {}
    for key in pairs(pending.found) do
        local e = recruiters[key]
        if e and Wants(j, e.guild) then list[#list + 1] = e end -- (a guild unticked since: not anymore)
    end
    wipe(pending.found)
    if #list == 0 then return end
    table.sort(list, function(a, b)
        if (a.guild or "") ~= (b.guild or "") then return (a.guild or "") < (b.guild or "") end
        return a.name < b.name
    end)
    local oneGuild = true
    for _, e in ipairs(list) do
        if not SameGuild(e.guild, list[1].guild) then oneGuild = false end
    end
    local names = {}
    for i, e in ipairs(list) do
        -- (the vouching mark, as on the page: a guild not checked yet doesn't pass for a real one)
        names[i] = e.name .. Recruit.Mark(e)
            .. (oneGuild and "" or (" (" .. GuildLabel(e.guild) .. ")"))
            .. (e.inst and (" |cff808080(" .. Recruit.BusyText(e) .. ")|r") or "")
        announced[e.key] = GetTime()
    end
    local first = list[1].name
    local text
    if #list == 1 then
        text = format(L["%s is recruiting for %s now."], names[1], GuildLabel(list[1].guild))
    elseif oneGuild then
        text = format(L["Recruiting for %s now: %s."], GuildLabel(list[1].guild), table.concat(names, ", "))
    else
        text = format(L["Recruiting now for guilds you picked: %s."], table.concat(names, ", "))
    end
    ns.ConfirmDialog({
        kind = "recruitFound",
        text = text,
        buttons = {
            { text = L["Whisper"], onClick = function() Recruit.Whisper(first) ShowPending() end },
            { text = L["Recruiting"], onClick = function() OpenPage() ShowPending() end },
            { text = L["OK"], onClick = function() ShowPending() end },
        },
    })
    ns.Sound("notice")
end

-- What waits, unless now's not the time: a fight, the quiet option (dungeons, combat), or a
-- popup already open (closed with Escape: the next look, every 5 s, shows what waits).
ShowPending = function()
    if Fighting() or ns.Quiet() or DialogOpen() then return end
    if next(pending.found) then ShowFound() end
end

-- A recruiter of a guild I look for: told (force: I just started looking, they're told about
-- once more).
function Recruit.Announce(e, force)
    local last = announced[e.key]
    if last and not force and GetTime() - last < ANNOUNCE_AGAIN then return end
    pending.found[e.key] = true
    -- (a moment later: a burst of recruiters at login makes one popup)
    C_Timer.After(2, ShowPending)
end

-- The login question: a real login, may recruit, an alliance, not asked to stop asking. The
-- game may not say yet whether I may invite (the guild's ranks come a little after login):
-- asked again a few times before giving up.
local asked, askTries = false, 0
local ASK_TRIES, ASK_RETRY = 6, 10
local function AskAtLogin()
    if asked or not initialLogin then return end
    local s = Store().recruit
    if s.noAsk or s.on or not ns.Alliance:IsActive() then return end
    if not Recruit:CanRecruit() then
        askTries = askTries + 1
        if askTries < ASK_TRIES then C_Timer.After(ASK_RETRY, AskAtLogin) end
        return
    end
    if Fighting() or DialogOpen() then C_Timer.After(5, AskAtLogin) return end
    asked = true
    ns.ConfirmDialog({
        kind = "recruitAsk",
        text = format(L["Are you available to recruit for %s this session?"], GuildLabel(ns.Guild:GetName()))
            .. "\n|cff808080" .. L["Those looking for a recruiter of your guild see you, and whisper you."] .. "|r",
        buttons = {
            { text = L["Yes"], onClick = function() Recruit:SetRecruiting(true) end },
            { text = L["No"] },
            { text = L["Don't ask again"], onClick = function()
                Store().recruit.noAsk = true
                ns.Print(L["La Taverne won't ask again. To recruit: the Recruiting tab."])
            end },
        },
    })
    ns.Sound("notice")
end

-- Messages ----------------------------------------------------------------------------------

local function Note(p)
    if type(p.note) ~= "string" then return nil end
    local note = strtrim((p.note:gsub("|", ""))):sub(1, NOTE_MAX)
    return note ~= "" and note or nil
end

local function Looks(e, p)
    e.class = type(p.class) == "string" and #p.class <= 20 and p.class:match("^%u+$") and p.class or nil
    e.level = tonumber(p.level)
end

-- The sender's guild: the alliance channel says it; the guild channel is my own guild's.
local function SenderGuild(p, scope)
    if scope == "guild" then return ns.Guild:GetName() end
    local guild = GuildOf(p)
    -- (my own guild's members are heard on the guild channel)
    if not guild or ns.Guild:IsMyGuild(guild) then return nil end
    return guild
end

local function OnRecruiter(sender, p, isSelf, scope)
    local guild = SenderGuild(p, scope)
    if isSelf or not guild then return end
    local key = ns.NameKey(sender)
    local old = recruiters[key]
    local e = { key = key, name = sender, guild = guild, tag = ns.Alliance:GetTag(guild), inst = p.inst and true or nil,
        raid = p.inst and p.raid and true or nil,
        seen = GetServerTime() }
    -- (watching: nobody could be asked about them, see Recruit.Mark)
    if Recruit:IsWatching() and ns.Vouch and ns.Vouch:Peek(sender, guild) ~= "confirmed" then e.unchecked = true end
    Looks(e, p)
    recruiters[key] = e
    -- A guild I look for a recruiter of: one who just became available, or came out of a dungeon.
    if Wants(Recruit:GetJoin(), guild) then
        if not old then
            Recruit.Announce(e)
        elseif old.inst and not e.inst then
            announced[key] = nil
            Recruit.Announce(e)
        end
    end
    if not old or (old.inst or false) ~= (e.inst or false) or (old.raid or false) ~= (e.raid or false) then Changed() end
end

local function OnRecruiterOff(sender, _, isSelf)
    if isSelf then return end
    local key = ns.NameKey(sender)
    if recruiters[key] then
        recruiters[key] = nil
        pending.found[key] = nil
        Changed()
    end
end

-- Is my guild among the guilds of a JOIN message (a list, or one name)?
local function ForMyGuild(to)
    if type(to) == "string" then return ns.Guild:IsMyGuild(to) end
    if type(to) ~= "table" then return false end
    for _, g in ipairs(to) do
        if type(g) == "string" and ns.Guild:IsMyGuild(g) then return true end
    end
    return false
end

local function OnCandidate(sender, p, isSelf, scope)
    local guild = SenderGuild(p, scope)
    if isSelf or not guild then return end
    local key = ns.NameKey(sender)
    -- Only for my guild: anyone else's request isn't kept, nor shown.
    if not ForMyGuild(p.to) then
        if candidates[key] and candidates[key].scope == scope then
            candidates[key] = nil
            Changed()
        end
        return
    end
    local old = candidates[key]
    local e = { key = key, name = sender, guild = guild, tag = ns.Alliance:GetTag(guild), to = ns.Guild:GetName(),
        note = Note(p), scope = scope, mine = scope == "guild" or nil, seen = GetServerTime() }
    Looks(e, p)
    candidates[key] = e
    if not old or old.note ~= e.note then Changed() end
end

local function OnCandidateOff(sender, _, isSelf, scope)
    if isSelf then return end
    local key = ns.NameKey(sender)
    -- (the channel it came on only: a guildmate who stops the allied part still looks for mine)
    if candidates[key] and candidates[key].scope == scope then
        candidates[key] = nil
        Changed()
    end
end

for msgType, fn in pairs({ RCT = OnRecruiter, RCT_OFF = OnRecruiterOff, JOIN = OnCandidate, JOIN_OFF = OnCandidateOff }) do
    when.On(msgType, function(sender, p, isSelf) if p.how then NoteHow(p.how) end fn(sender, p, isSelf, "guild") end)
    when.OnAlly(msgType, function(sender, p, isSelf) if p.how then NoteHow(p.how) end fn(sender, p, isSelf, "ally") end)
end
local function OnHow(sender, p, isSelf) if not isSelf then NoteHow(tonumber(p.at) or GetServerTime(), sender) end end
when.On("RCT_HOW", OnHow)
when.OnAlly("RCT_HOW", OnHow)

-- Timers and events -------------------------------------------------------------------------

local CANNOT_TICKS = 12 -- ticks of 5 s: a minute of "may not invite" before recruiting stops
local cannotTicks = 0

local function Tick()
    local now, removed = GetServerTime(), false
    for _, list in ipairs({ recruiters, candidates }) do
        for key, e in pairs(list) do
            if now - e.seen > EXPIRE then
                list[key] = nil
                removed = true
            end
        end
    end
    -- Rank changed and can't invite anymore: not recruiting. Only once the game has said so for
    -- a while: after a /reload the guild's ranks come after the roster, and until then it says
    -- I may not invite. Said in chat. Allowed again (the ranks came): heard at once.
    local s = Store().recruit
    if s.on and not Recruit:CanRecruit() and ns.Guild:GetRosterCount() > 0 then
        cannotTicks = cannotTicks + 1
        if cannotTicks >= CANNOT_TICKS then
            cannotTicks = 0
            s.on = nil
            Recruit:Broadcast()
            ns.Print(L["You're no longer available to recruit: your rank may not invite to the guild."])
            removed = true
        end
    elseif s.on then
        if cannotTicks > 0 then
            Recruit:Broadcast()
            removed = true
        end
        cannotTicks = 0
    end
    if howWaiting and Recruit:HowWait() == 0 then
        howWaiting = false
        removed = true
    end
    if removed then Changed() end
    ShowPending()
end

-- In one of the guilds I wanted: done, for all of them (not when it was already mine when I
-- asked: my own guild's recruiters).
local function CheckJoined()
    local j = Recruit:GetJoin()
    if not j then return end
    for _, g in ipairs(j.to) do
        if ns.Guild:IsMyGuild(g) and not SameGuild(j.from, g) then
            Recruit:StopJoin(format(L["You're in %s now: you're no longer looking for a recruiter."], GuildLabel(g)))
            return
        end
    end
end

function Recruit:OnLogin()
    howWaiting = self:HowWait() > 0
    C_Timer.NewTicker(5, Tick)
    C_Timer.NewTicker(HEARTBEAT, function()
        if Recruit:IsRecruiting() or Recruit:IsJoinSent() then Recruit:Broadcast() end
    end)
    ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReloadingUi)
        if initialLogin == nil then
            -- A real login ends the session's flags (a /reload keeps them). A client that doesn't
            -- say which: taken as a login (a flag lost on /reload, rather than kept past a logout).
            if isInitialLogin == nil and isReloadingUi == nil then
                initialLogin = true
            else
                initialLogin = isInitialLogin and true or false
            end
            if initialLogin then
                local db = Store()
                db.recruit.on = nil
                if db.join and not db.join.keep then db.join = nil end
            end
        end
        -- In or out of a dungeon: said at once; on the way out, what waited.
        if Recruit:IsRecruiting() then Recruit:Broadcast() end
        C_Timer.After(3, ShowPending)
        Changed()
    end)
    ns.On("PLAYER_REGEN_ENABLED", function() C_Timer.After(1, ShowPending) end)
    ns.On("PLAYER_GUILD_UPDATE", function()
        C_Timer.After(2, function()
            -- Another guild (or none): what was heard was for the old one (its candidates, its
            -- recruiters on the guild channel). The new one's come with their next message.
            local guild = ns.Guild:GetName() or ""
            if heardFor and not SameGuild(heardFor, guild) then
                wipe(recruiters)
                wipe(candidates)
                wipe(pending.found)
            end
            heardFor = guild
            CheckJoined()
            Recruit:Broadcast()
            Changed()
        end)
    end)
    ns.Comm:OnReady(function(role)
        if role ~= "ally" then return end
        heardFor = heardFor or ns.Guild:GetName() or ""
        CheckJoined()
        Recruit:Broadcast()
        C_Timer.After(ASK_DELAY, AskAtLogin)
    end)
end

-- /taverne recruit [on | off | stop]: turn recruiting on or off, stop looking for a recruiter
-- (any character, alliance or not), or list what's heard (tests).
ns.commands.recruit = function(arg)
    arg = strtrim(arg or ""):lower()
    if arg == "stop" then
        if Recruit:GetJoin() then
            Recruit:StopJoin(L["You're no longer looking for a recruiter."])
        else
            ns.Print(L["Not looking for a recruiter."])
        end
        return
    end
    if arg == "on" or arg == "off" then
        if not Recruit:SetRecruiting(arg == "on", true) then ns.Print(L["Only members who may invite to the guild can recruit."]) end
        return
    end
    local yes, no = L["yes"], L["no"]
    ns.Print(format(L["Recruiting: %s (may invite: %s), asked at login: %s"], Recruit:IsRecruiting() and L["on"] or L["off"],
        Recruit:CanRecruit() and yes or no, Store().recruit.noAsk and no or yes))
    local j = Recruit:GetJoin()
    if j then
        local labels = {}
        for i, g in ipairs(j.to) do labels[i] = GuildLabel(g) end
        ns.Print(format(L["Looking for a recruiter of %s (%s)%s"], table.concat(labels, ", "),
            j.keep and L["until I turn it off"] or L["this session only"],
            not Recruit:IsJoinSent() and (", " .. L["not sent: not a guild of the alliance"])
            or Recruit:IsWatching() and (", " .. L["watching: their recruiters don't see you"]) or ""))
    else
        ns.Print(L["Not looking for a recruiter."])
    end
    for _, e in ipairs(Recruit:GetRecruiters()) do
        ns.Print(format(L["  recruiter %s [%s]%s, %d s ago"], e.name, e.tag or "?",
            e.inst and (" (" .. Recruit.BusyText(e) .. ")") or "", GetServerTime() - e.seen))
    end
    for _, e in pairs(candidates) do
        ns.Print(format(L["  looking %s [%s] -> %s, %d s ago"], e.name, e.tag or "?", e.to, GetServerTime() - e.seen))
    end
end
