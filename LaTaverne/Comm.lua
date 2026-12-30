-- Addon-to-addon messaging, two scopes:
--
-- "guild": the group finder and anything only our guild should hear.
--   Normal mode: hidden addon messages on the GUILD channel (AceComm).
--   Sandbox mode: the same messages on a private password-protected test channel.
--   In sandbox mode nothing is ever sent to the guild.
--
-- "ally": allied guild traffic (allied chat). Always on the alliance channel, whose name and
--   password come from the alliance key in the Guild Info (or the fake Guild Info in sandbox).
--   Our own small multipart format, so every part can be checked to come from that channel:
--   anyone can send addon messages on a public channel like General, and must not be able to
--   pose as an allied guild that way.
local ADDON, ns = ...
ns.PerfMark("Comm")
local Comm = ns.NewModule("Comm")

local AceSerializer = LibStub("AceSerializer-3.0")
LibStub("AceComm-3.0"):Embed(Comm)
local CTL = _G.ChatThrottleLib

local PREFIX = "LaTaverne"
local ALLY_PREFIX = "LaTaverneA"
local PROBE_PREFIX = "LaTaverneProbe"
-- The guild relay (Relay.lua) talks on its own prefix, on the same alliance channel and with the
-- same checks: the game limits messages per prefix, so relaying never slows down groups,
-- positions and the chat of La Taverne users. Old versions never registered it: they don't
-- receive any of it. The relay's map job (positions of guildmates who share them through
-- OpenMap without La Taverne) has its own too, so it never slows the relayed chat down.
Comm.RELAY_PREFIX = "LaTaverneR"
Comm.MAP_PREFIX = "LaTaverneM"
-- Profession recipes (Recipes.lua): the questions to the allied guilds and their answers, on
-- their own prefix too, so a burst of answers never slows the allied chat or the relay. (In my
-- guild they go on the guild prefix: few, and small.)
Comm.RECIPE_PREFIX = "LaTaverneT"
-- Modules of other addons (API.lua): their messages on one prefix of their own, in the guild and
-- to the allied guilds, so a busy one never slows La Taverne's. Old versions never registered
-- it: they hear none of it.
Comm.EXT_PREFIX = "LaTaverneX"
local ALLY_PREFIXES = { [ALLY_PREFIX] = true, [Comm.RELAY_PREFIX] = true, [Comm.MAP_PREFIX] = true,
    [Comm.RECIPE_PREFIX] = true, [Comm.EXT_PREFIX] = true }
local PROTOCOL = 1
local JOIN_DELAY = 8   -- seconds after login, so the game's own channels (General, Trade...) keep their numbers
local MAX_QUEUE = 50
local PART_SIZE = 240  -- addon messages are limited to 255 bytes

local handlers = {}      -- ["guild" | "ally"][msgType] = { fn, ... }
local queues = { guild = {}, ally = {} } -- serialized messages waiting for a channel
local loggedIn = false

Comm.stats = { sent = 0, received = 0, rejected = 0, resent = 0 }

-- Message log --------------------------------------------------------------------------
-- Debug tab or /taverne msglog: every hidden message in and out while it's on, and what
-- happened to it. Never what it says: only the payload's field names. The unusual ones are
-- marked "!!" and counted at the top, to spot a bug in a two-PC test. Kept in memory only (the
-- last LOG_MAX lines), cleared on /reload. Costs nothing while off.
-- Test mode: the test guild's channel and the alliance channel (what La Taverne listens to).
-- The real guild's messages are ignored then: only counted.
local LOG_MAX = 300
local RATE_MAX = 30 -- messages in a minute from one sender: unusual
local msgLog = { on = false, lines = {}, unusual = {}, order = {}, rate = {}, realIgnored = 0,
    quiet = { positions = { ["in"] = 0, out = 0 }, relayed = { ["in"] = 0, out = 0 } },
    guildQuiet = { hellos = 0, lines = 0, answers = 0 } }
-- Positions on the map (AllyMap.lua) go every few seconds from everyone, and relayed guild lines
-- (Relay.lua) one per line: only counted, never listed, or they'd push everything else out of
-- the log. [type] = its counter.
local QUIET_TYPES = { POS = "positions", RCHAT = "relayed", RMAP = "positions", OMLOC = "positions" }
-- My guildmates' hellos (Vouch.lua), heard on the alliance channel: one every 4-4.5 minutes from
-- each of them, a lot in a big guild. And their own copies of their guild lines (AllyChat.lua),
-- read only by the relay: one per line. Only counted too. [type] = its counter.
local QUIET_GUILD_TYPES = { HI = "hellos", CHAT = "lines", VA = "answers" }

function Comm:IsLogging() return msgLog.on end

local function FieldNames(payload)
    if type(payload) ~= "table" then return "" end
    local keys = {}
    for k in pairs(payload) do
        if k ~= "ver" and k ~= "g" and k ~= "n" then keys[#keys + 1] = tostring(k) end
    end
    table.sort(keys)
    return "{" .. table.concat(keys, ",") .. "}"
end

-- Each line keeps its message type (kind) and who it's from (who), for the window's filters:
-- notes (lines that aren't one message) are kind LOG_NOTES and nobody's, what I send is LOG_ME's.
local LOG_NOTES, LOG_ME = "--", "@me"
Comm.LOG_NOTES, Comm.LOG_ME = LOG_NOTES, LOG_ME

-- The unusual ones are counted from login, log on or off (only a count and the last line per
-- kind: nothing per message), so a report made after a problem still shows them.
local function CountUnusual(unusual, line)
    local u = msgLog.unusual[unusual]
    if not u then
        u = { count = 0 }
        msgLog.unusual[unusual] = u
        msgLog.order[#msgLog.order + 1] = unusual
    end
    u.count = u.count + 1
    u.last = line
end

local function AddLine(text, unusual, kind, who)
    local line = date("%H:%M:%S") .. (unusual and " !! " or "    ") .. text
    local lines = msgLog.lines
    lines[#lines + 1] = { text = line, kind = kind or LOG_NOTES, who = who }
    if #lines > LOG_MAX then table.remove(lines, 1) end
    if unusual then CountUnusual(unusual, line) end
end

-- A free line (a question nobody answered...). unusual: a short kind, counted at the top.
function Comm:LogNote(text, unusual)
    if msgLog.on then
        AddLine("-- " .. text, unusual)
    elseif unusual then
        CountUnusual(unusual, date("%H:%M:%S") .. " !! -- " .. text)
    end
end

-- One message. dir: "in" or "out"; scope: "guild" or "ally"; what: what happened to it.
local function Trace(dir, scope, msgType, sender, size, what, payload, unusual)
    if not msgLog.on then
        -- Off: only an unusual one, counted.
        if unusual then
            CountUnusual(unusual .. " (" .. tostring(msgType) .. ")", format("%s !! %s %s %s%s  %s",
                date("%H:%M:%S"), dir, scope, tostring(msgType), dir == "in" and ("  " .. tostring(sender)) or "", what))
        end
        return
    end
    -- Counted once each: in when delivered (not when held for vouching, then again when
    -- delivered, nor a copy from the old channel), out when sent.
    local quiet = QUIET_TYPES[msgType]
    if quiet and not unusual then
        local counter = msgLog.quiet[quiet]
        if what == "delivered" or what == "sent" then counter[dir] = (counter[dir] or 0) + 1 end
        return
    end
    local quietGuild = scope == "guild" and QUIET_GUILD_TYPES[msgType]
    if quietGuild and not unusual then
        if what == "delivered" then msgLog.guildQuiet[quietGuild] = msgLog.guildQuiet[quietGuild] + 1 end
        return
    end
    if scope == "guild" and ns.Guild:IsSandbox() then scope = "test" end
    local from = ""
    if dir == "in" then
        local tag = scope == "ally" and type(payload) == "table" and ns.Alliance:GetTag(payload.g)
        from = "  " .. tostring(sender) .. (tag and (" [" .. tag .. "]") or "")
        -- Their version, when it isn't mine (an old version explains a lot).
        local ver = type(payload) == "table" and payload.ver
        if type(ver) == "string" and ver ~= ns.version then from = from .. " (v" .. ver:sub(1, 16) .. ")" end
        -- One sender sending a lot.
        local key = tostring(sender)
        local r = msgLog.rate[key]
        local now = GetTime()
        if not r or now - r.start > 60 then
            r = { start = now, count = 0 }
            msgLog.rate[key] = r
        end
        r.count = r.count + 1
        if r.count == RATE_MAX + 1 then
            AddLine(format("%s sent more than %d messages in a minute", key, RATE_MAX), "busy sender")
        end
    end
    AddLine(format("%-3s %-5s %-12s%s  %db  %s  %s", dir, scope, tostring(msgType), from, size or 0,
        what, FieldNames(payload)), unusual and (unusual .. " (" .. tostring(msgType) .. ")") or nil,
        tostring(msgType), dir == "in" and tostring(sender) or LOG_ME)
end
Comm.Trace = Trace

function Comm:SetLogging(on)
    if on and not msgLog.on then
        wipe(msgLog.lines)
        wipe(msgLog.rate)
        msgLog.realIgnored = 0
        for _, counter in pairs(msgLog.quiet) do counter["in"], counter.out = 0, 0 end
        for name in pairs(msgLog.guildQuiet) do msgLog.guildQuiet[name] = 0 end
        msgLog.since = date("%H:%M:%S")
    end
    msgLog.on = on and true or false
end

function Comm:ClearLog()
    local on = msgLog.on
    msgLog.on = false
    wipe(msgLog.unusual)
    wipe(msgLog.order)
    self:SetLogging(on)
end

-- The unusual ones, counted since login (or the last Clear), log on or off.
function Comm:UnusualText()
    if #msgLog.order == 0 then return "Unusual (since login or the last Clear): none" end
    local out = { "Unusual (since login or the last Clear):" }
    for _, kind in ipairs(msgLog.order) do
        local u = msgLog.unusual[kind]
        out[#out + 1] = format("  %d x %s   last: %s", u.count, kind, u.last)
    end
    return table.concat(out, "\n")
end

-- The log as text: what's unusual first, then the lines, oldest first.
-- hiddenKinds, hiddenWho: { [type or sender] = true } left out of the lines (the window's
-- filters); the counts at the top stay complete, and the text says what was left out.
function Comm:LogText(hiddenKinds, hiddenWho)
    local out = { format("La Taverne %s, message log %s%s, %s", ns.version,
        msgLog.on and "on" or "off", msgLog.since and (" since " .. msgLog.since) or "",
        ns.Guild:IsSandbox() and "test mode (test guild + alliance)" or "real guild + alliance") }
    if ns.Guild:IsSandbox() and msgLog.realIgnored > 0 then
        out[#out + 1] = format("Real guild: %d messages ignored (test mode)", msgLog.realIgnored)
    end
    out[#out + 1] = format("Queues: guild %d, alliance %d", #queues.guild, #queues.ally)
    local quiet = msgLog.quiet
    out[#out + 1] = format("Map positions (not listed): %d in, %d out", quiet.positions["in"], quiet.positions.out)
    out[#out + 1] = format("Relayed guild lines (not listed): %d in, %d out", quiet.relayed["in"], quiet.relayed.out)
    out[#out + 1] = format("Hellos from my guild (not listed): %d", msgLog.guildQuiet.hellos)
    out[#out + 1] = format("My guild's lines, their authors' copies to the allies (not listed): %d", msgLog.guildQuiet.lines)
    out[#out + 1] = format("My guild's vouching answers (not listed): %d", msgLog.guildQuiet.answers)
    out[#out + 1] = Comm:UnusualText()
    local shown, left = {}, 0
    for _, line in ipairs(msgLog.lines) do
        if (hiddenKinds and hiddenKinds[line.kind]) or (line.who and hiddenWho and hiddenWho[line.who]) then
            left = left + 1
        else
            shown[#shown + 1] = line.text
        end
    end
    local function Names(set, renames)
        local names = {}
        for key in pairs(set or {}) do names[#names + 1] = renames[key] or key end
        table.sort(names)
        return names
    end
    local kinds = Names(hiddenKinds, { [LOG_NOTES] = "notes" })
    local who = Names(hiddenWho, { [LOG_ME] = "me" })
    if #kinds > 0 or #who > 0 then
        out[#out + 1] = format("Not listed (%d lines): types %s; senders %s", left,
            #kinds > 0 and table.concat(kinds, ", ") or "none", #who > 0 and table.concat(who, ", ") or "none")
    end
    out[#out + 1] = format("--- last %d lines (newest at the bottom) ---", LOG_MAX)
    for _, text in ipairs(shown) do out[#out + 1] = text end
    return table.concat(out, "\n")
end

-- How many lines of each type, and from each sender, the log has now (for the filters).
function Comm:LogCounts()
    local kinds, who = {}, {}
    for _, line in ipairs(msgLog.lines) do
        kinds[line.kind] = (kinds[line.kind] or 0) + 1
        if line.who then who[line.who] = (who[line.who] or 0) + 1 end
    end
    return kinds, who
end

-- Versions: every message carries the sender's La Taverne version (payload.ver), so a player on
-- an old version hears that a newer one is in use (once per session), and the Players page can
-- show who's behind. A test build ("1.4.0-beta1") is never announced to a player on a release:
-- most can't get it (their CurseForge app only offers releases).
local versions = {}  -- [name key] = "0.21.0"
local newerSeen

function Comm:GetVersion(name)
    return name and versions[ns.NameKey(name)]
end

-- Is this version the latest known (mine, or a newer one heard from someone)?
function Comm:IsLatest(v)
    if type(v) ~= "string" or ns.version == "?" then return false end
    local latest = ns.version
    if newerSeen and ns.CompareVersions(newerSeen, latest) > 0 then latest = newerSeen end
    return ns.CompareVersions(v, latest) >= 0
end

local function NoteVersion(sender, v)
    if type(v) ~= "string" or #v > 16 or not v:match("^%d+%.%d+") then return end
    versions[ns.NameKey(sender)] = v
    if ns.version == "?" or ns.CompareVersions(v, ns.version) <= 0 then return end
    if ns.IsTestVersion(v) and not ns.IsTestVersion(ns.version) then return end
    if not newerSeen or ns.CompareVersions(v, newerSeen) > 0 then
        newerSeen = v
        ns.Print(format(ns.L["A newer La Taverne (%s) is in use. You have %s: ask for the new version, so everything keeps working together."], v, ns.version))
    end
end

-- Register a handler for the guild scope: fn(sender, payload, isSelf)
function Comm:On(msgType, fn)
    self:OnScope("guild", msgType, fn)
end

-- Register a handler for the allied scope: fn(sender, payload, isSelf)
function Comm:OnAlly(msgType, fn)
    self:OnScope("ally", msgType, fn)
end

-- How many handlers each message type has, per scope: { guild = { LIST = 1, ... }, ally = {...} }
-- (/taverne test, Message handlers: none lost or doubled when code moves).
function Comm:HandlerCounts()
    local counts = { guild = {}, ally = {} }
    for scope, types in pairs(handlers) do
        counts[scope] = counts[scope] or {}
        for msgType, list in pairs(types) do counts[scope][msgType] = #list end
    end
    return counts
end

function Comm:OnScope(scope, msgType, fn)
    handlers[scope] = handlers[scope] or {}
    handlers[scope][msgType] = handlers[scope][msgType] or {}
    table.insert(handlers[scope][msgType], fn)
    ns.perf.owners[fn] = ns.perf.owners[fn] or ns.CallerFile()
end

-- via: "ally" for my guild's messages read from the alliance channel (OnAllyMessage), nil
-- otherwise; handlers get it last (the relay report says which channel a holder is heard on).
local function Dispatch(scope, msgType, sender, payload, protocol, size, via)
    if ns.demo then return end -- demo mode (Demo.lua): the window shows made-up data, real messages are dropped
    local list = handlers[scope] and handlers[scope][msgType]
    local isSelf = ns.IsMe(sender)
    -- (Log off: Trace only counts the unusual ones.)
    if not isSelf then
        local bad = type(payload.ver) ~= "string"
            or (scope == "ally" and (type(payload.g) ~= "string" or type(payload.n) ~= "number"))
        local feature = not list and ns.FeatureOfType(msgType)
        if feature and not ns.FeatureOn(feature) then
            -- (turned off here, /taverne modules: dropped on purpose, not unusual)
            if msgLog.on then Trace("in", scope, msgType, sender, size, "dropped: " .. feature .. " is off", payload) end
        elseif not list then
            local v = type(payload.ver) == "string" and payload.ver or "?"
            Trace("in", scope, msgType, sender, size, "no handler (sender has " .. v .. ")", payload, "unknown type")
        elseif msgLog.on or bad then
            Trace("in", scope, msgType, sender, size, "delivered", payload, bad and "bad field" or nil)
        end
    end
    if not list then return end
    if not isSelf and type(payload) == "table" then NoteVersion(sender, payload.ver) end
    for _, fn in ipairs(list) do
        -- One crashing handler: counted (logged when the log is on), still reported, and the
        -- next ones still run.
        xpcall(function()
            if ns.perf.live then
                ns.perf.Timed(fn, "message " .. msgType, sender, payload, isSelf, protocol, via)
            else
                fn(sender, payload, isSelf, protocol, via)
            end
        end, function(err)
            Comm:LogNote(format("%s handler crashed: %s", msgType, tostring(err)), "handler error (" .. msgType .. ")")
            geterrorhandler()(err)
        end)
    end
end

-- Hidden channels -------------------------------------------------------------------
-- A channel is { role, name, password, ready, failed, tries, expires }.
-- Roles: "sandbox" (test channel), "ally" (current alliance channel), "allyOld" (previous
-- alliance channel, kept for a few minutes after a key change so nothing is lost meanwhile),
-- "watch" (a character outside the alliance looking for a recruiter, with the setup another
-- character of mine saved: listen-only, see OnWatchAddon and Alliance.lua).

local channels = {}

local function ChannelByName(name)
    if not name then return nil end
    local lower = name:lower()
    for _, ch in pairs(channels) do
        if ch.name:lower() == lower then return ch end
    end
    return nil
end

local function ChannelId(ch)
    local id = GetChannelName(ch.name)
    if id and id > 0 then return id end
    return nil
end

-- Off every chat window. The game's own function, never the chat window's Lua
-- (ChatFrame_RemoveChannel writes the window's channel lists: run by La Taverne, that taints
-- the game's handling of channel lines). A window's list may keep the name until the game
-- rebuilds it: its lines and notices are hidden by HideMine below meanwhile.
local function HideChannel(name)
    if not RemoveChatWindowChannel then return end
    for i = 1, NUM_CHAT_WINDOWS or 10 do
        local frame = _G["ChatFrame" .. i]
        if frame and frame.GetID then pcall(RemoveChatWindowChannel, frame:GetID(), name) end
    end
end

-- The game asks for a password with a popup when the channel's password doesn't match.
-- Never leave that popup to the player: close it and report the problem instead. Not with the
-- gamepad UI on: closed by an addon, it makes the gamepad manager call protected functions
-- (ADDON_ACTION_FORBIDDEN). The chat line then says to close it with Cancel.
local function HidePasswordPopup()
    if StaticPopup_Hide and not ns.GamepadUI() then
        StaticPopup_Hide("CHAT_CHANNEL_PASSWORD")
    end
end

local FlushQueue -- defined below

-- In a fight or the game's chat lockdown (a boss): the game refuses joining or leaving a channel
-- then (ADDON_ACTION_BLOCKED, seen in a boss fight; pcall doesn't stop it), and the server's
-- channel list can look wrong. Every join and leave waits until it's over. Not the add-on
-- restriction on through a whole dungeon: channels still get fixed between pulls.
local function ChannelsHeld()
    if InCombatLockdown() then return true end
    local lockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    return lockdown and select(2, pcall(lockdown)) == true or false
end

-- Leave a game channel, now or once the fight is over; not if one of my roles uses it again
-- meanwhile.
local function LeaveGameChannel(name)
    if ChannelByName(name) or GetChannelName(name) == 0 then return end
    if ChannelsHeld() then
        C_Timer.After(5, function() LeaveGameChannel(name) end)
        return
    end
    LeaveChannelByName(name)
end

-- A reload doesn't leave the game's channels: after switching test mode, I'm still in the side
-- I left (the real alliance channel in test mode, the test ones back in the real guild), and
-- its messages keep coming (rejected, but there). Once one of mine is ready, leave every
-- La Taverne channel (LaTaverneA..., LaTaverneT...) that none of my roles uses.
function Comm:LeaveStrayChannels()
    for i = 1, (MAX_WOW_CHAT_CHANNELS or 20) do
        local _, name = GetChannelName(i)
        if type(name) == "string" and not ChannelByName(name) then
            local lower = name:lower()
            if lower:match("^latavernea%w+$") or lower:match("^latavernet%w+$") then
                LeaveGameChannel(name)
                self:LogNote("leaving " .. name .. " (not used any more)")
            end
        end
    end
end

-- Switching test mode, right before the reload: leave the side I'm leaving.
function Comm:LeaveAllChannels()
    for role in pairs(channels) do self:LeaveChannel(role) end
end

-- A La Taverne channel takes the lowest free number when joined: joined while the game's own
-- channels are away (a loading screen, an instance, the chat server dropping), it can become /1
-- and push General further. Once mine are ready, and whenever the game joins a channel, move
-- La Taverne's after every other channel, one swap at a time (the game's Chat Settings >
-- Channels does the same when dragging one), keeping the others in their order. Not in a fight
-- (see ChannelsHeld). At most SWAPS_MAX swaps per session, in case something keeps undoing them.
-- A channel's messages are addressed by its number when queued (ChatThrottleLib): a swap waits
-- until nothing is waiting to go (checked every DRAIN_EVERY; after DRAIN_TRIES checks, every
-- DRAIN_LATER: never while something waits, it would go to the channel taking that number), and
-- nothing goes out on my channels while the game applies it (moving: queued meanwhile, positions
-- dropped, a chat line's resend waits).
local SWAPS_MAX, DRAIN_TRIES, DRAIN_EVERY, DRAIN_LATER = 30, 15, 2, 30
local swaps, orderPending, drainTries = 0, false, 0
local moving = false

-- A channel being moved (about a second): what can't be queued fails meanwhile. The relay's
-- beacon waits it out (owed, as in a chat lockdown); its claims and chat lines are tried again
-- as when the channel isn't ready.
function Comm:IsMoving() return moving end

local function IsMine(name)
    if ChannelByName(name) then return true end
    local lower = name:lower()
    return lower:match("^latavernea%w+$") or lower:match("^latavernet%w+$") or false
end

-- My channels' lines and notices in the chat windows (a window's list may keep one until the
-- game rebuilds it: HideChannel): never shown. A chat filter, the game's way for addons.
local function HideMine(_, _, ...)
    local base = select(9, ...)
    if type(base) == "string" and not (issecretvalue and issecretvalue(base)) and IsMine(base) then return true end
    return false
end
local AddFilter = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
if AddFilter then
    for _, event in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_CHANNEL_NOTICE", "CHAT_MSG_CHANNEL_NOTICE_USER",
        "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_CHANNEL_LEAVE" }) do
        AddFilter(event, HideMine)
    end
end

-- The joined channels in number order: { { id, mine }, ... }
local function JoinedChannels()
    local out = {}
    for i = 1, (MAX_WOW_CHAT_CHANNELS or 20) do
        local ok, id, name = pcall(GetChannelName, i)
        if ok and type(id) == "number" and id > 0 and type(name) == "string" and name ~= "" then
            out[#out + 1] = { id = id, mine = IsMine(name), name = name }
        end
    end
    return out
end

-- Messages already handed to ChatThrottleLib for a channel, by number (any addon's, mine too):
-- a swap would send them to the channel taking that number. (La Taverne's own queues don't
-- matter: their channel is looked up when they go.)
local function ChannelMessagesWaiting()
    local ctl = _G.ChatThrottleLib
    if not (ctl and ctl.Prio and ctl.bQueueing) then return false end
    for _, prio in pairs(ctl.Prio) do
        for _, ring in ipairs({ prio.Ring, prio.Blocked }) do
            local start = ring and ring.pos
            local pipe, n = start, 0
            while pipe do
                for _, msg in ipairs(pipe) do
                    if msg[3] == "CHANNEL" or msg[2] == "CHANNEL" then return true end
                end
                pipe, n = pipe.next, n + 1
                if pipe == start or n > 100 then break end
            end
        end
    end
    return false
end

function Comm:KeepChannelsLast()
    local swap = C_ChatInfo and C_ChatInfo.SwapChatChannelsByChannelIndex
    if not swap or orderPending or swaps >= SWAPS_MAX then return end
    if ChannelsHeld() then
        orderPending = true
        C_Timer.After(5, function() orderPending = false; Comm:KeepChannelsLast() end)
        return
    end
    local list = JoinedChannels()
    for k = 1, #list - 1 do
        local a, b = list[k], list[k + 1]
        if a.mine and not b.mine then
            if ChannelMessagesWaiting() then
                drainTries = drainTries + 1
                orderPending = true
                C_Timer.After(drainTries <= DRAIN_TRIES and DRAIN_EVERY or DRAIN_LATER,
                    function() orderPending = false; Comm:KeepChannelsLast() end)
                return
            end
            drainTries = 0
            if not pcall(swap, a.id, b.id) then return end
            moving = true
            swaps = swaps + 1
            -- Each channel keeps its chat colour: the colours belong to the numbers, so they
            -- swap too, once the game shows the swap done. With ChangeChatColor, whose event the
            -- chat windows apply themselves; never written into ChatTypeInfo here (the game's
            -- swap does, from its own code: run by La Taverne, it would taint the game's handling
            -- of these channels' lines).
            local ta, tb = "CHANNEL" .. a.id, "CHANNEL" .. b.id
            local ia, ib = ChatTypeInfo and ChatTypeInfo[ta], ChatTypeInfo and ChatTypeInfo[tb]
            local colours = ChangeChatColor and ia and ib and (ia.r ~= ib.r or ia.g ~= ib.g or ia.b ~= ib.b)
                and { ia.r, ia.g, ia.b, ib.r, ib.g, ib.b } or nil
            self:LogNote(format("channel order: %s /%d moved after %s (now /%d)", a.name, a.id, b.name, b.id))
            -- (the game applies it a moment later: look again then for the next one)
            orderPending = true
            C_Timer.After(1, function()
                moving = false
                local ok, now = pcall(GetChannelName, a.name)
                if colours and ok and now == b.id then
                    pcall(ChangeChatColor, ta, colours[4], colours[5], colours[6])
                    pcall(ChangeChatColor, tb, colours[1], colours[2], colours[3])
                end
                FlushQueue()
                -- (the next swap a second later: what waited for this one goes first, such as the
                -- relay's beacon, Relay.lua's BeaconWaits)
                C_Timer.After(1, function()
                    orderPending = false
                    Comm:KeepChannelsLast()
                end)
            end)
            return
        end
    end
    drainTries = 0 -- (all in order)
end

-- The game joined or changed a channel (General and Trade come back after a loading screen):
-- check the order a moment later.
ns.On("CHAT_MSG_CHANNEL_NOTICE", function(notice)
    if notice == "YOU_JOINED" or notice == "YOU_CHANGED" then
        C_Timer.After(2, function() if loggedIn then Comm:KeepChannelsLast() end end)
    end
end)

-- ChatThrottleLib's queues, for /taverne debug: one line per priority (messages waiting, how
-- many queues the game's throttle parked, bandwidth left), plus La Taverne's own queues.
function Comm:QueueText()
    local ctl = _G.ChatThrottleLib
    local lines = { format("La Taverne queues: guild %d, alliance %d", #queues.guild, #queues.ally) }
    if not (ctl and ctl.Prio) then
        lines[#lines + 1] = "ChatThrottleLib: not found"
        return table.concat(lines, "\n")
    end
    -- A ring of pipes (one per prefix and destination), each pipe a list of messages.
    local function Count(ring)
        local pipes, msgs = 0, 0
        local start = ring and ring.pos
        local pipe = start
        while pipe do
            pipes = pipes + 1
            msgs = msgs + #pipe
            pipe = pipe.next
            if pipe == start or pipes > 100 then break end
        end
        return pipes, msgs
    end
    lines[#lines + 1] = format("ChatThrottleLib v%s: queueing %s, bandwidth left %d",
        tostring(ctl.version), ctl.bQueueing and "yes" or "no", math.floor(ctl.avail or 0))
    for _, name in ipairs({ "ALERT", "NORMAL", "BULK" }) do
        local prio = ctl.Prio[name]
        if prio then
            local pipes, msgs = Count(prio.Ring)
            local bpipes, bmsgs = Count(prio.Blocked)
            lines[#lines + 1] = format("  %s: %d waiting in %d queues, %d parked by the game's throttle in %d queues, bandwidth %d, sent %d bytes",
                name, msgs, pipes, bmsgs, bpipes, math.floor(prio.avail or 0), prio.nTotalSent or 0)
        end
    end
    return table.concat(lines, "\n")
end

-- Messages waiting in La Taverne's own queue for a scope ("guild" or "ally"): its channel isn't
-- ready yet.
function Comm:Queued(scope)
    return queues[scope] and #queues[scope] or 0
end

-- Messages not gone out yet: waiting for a channel here, or held by the game's throttle.
function Comm:Pending()
    if #queues.guild > 0 or #queues.ally > 0 then return true end
    local ctl = _G.ChatThrottleLib
    return ctl and ctl.bQueueing and true or false
end

ns.On("CHAT_MSG_CHANNEL_NOTICE", function(notice, _, _, _, _, _, _, _, baseName)
    local ch = ChannelByName(baseName)
    if not ch then return end
    if notice == "WRONG_PASSWORD" or notice == "BANNED" then
        ch.failed = true
        ch.ready = false
        HidePasswordPopup()
        C_Timer.After(0.1, HidePasswordPopup)
        ns.Print("could not join the hidden channel " .. ch.name .. " (" .. notice .. "). Messages there are disabled until the next reload."
            .. (ns.GamepadUI() and (" " .. ns.L["Close the password window with Cancel (B)."]) or ""))
    elseif notice == "YOU_LEFT" then
        -- Dropped by the game (not by me: LeaveChannel forgets the channel first, and a ghost
        -- rejoin marks it "leaving"): back in shortly. Every role on that channel.
        local lower = ch.name:lower()
        for _, c in pairs(channels) do
            if c.name:lower() == lower and not c.leaving then
                c.ready = false
                Comm:LogNote("dropped from " .. c.name .. ": joining again")
                C_Timer.After(2, function() Comm:Reconnect(c) end)
            end
        end
    end
end)

-- A freshly joined channel rejects messages for a moment (InvalidChannel), so send a tiny
-- probe on a prefix nobody listens to until the game accepts it. Watching (listen-only, see
-- OnWatchAddon): never a message, not even this one; ready once the game gives the channel.
local function Probe(ch)
    if channels[ch.role] ~= ch or ch.failed then
        ch.probing = false
        return
    end
    -- (a channel being moved, KeepChannelsLast: its number may change under us; once it's done)
    if moving then
        C_Timer.After(1, function() Probe(ch) end)
        return
    end
    local id = ChannelId(ch)
    if id then
        local result = ch.role == "watch" or C_ChatInfo.SendAddonMessage(PROBE_PREFIX, "p", "CHANNEL", id)
        if result == 0 or result == true then
            ch.probing = false
            if ch.lost then Comm:LogNote("back in " .. ch.name) end
            ch.ready, ch.lost = true, nil
            ch.readyAt = GetTime()
            if ch.role == "ally" then Comm:AllyJoined() end
            HideChannel(ch.name)
            FlushQueue()
            Comm:LeaveStrayChannels()
            Comm:KeepChannelsLast()
            if Comm.onReady then Comm.onReady(ch.role) end
            for _, fn in ipairs(Comm.readyListeners) do fn(ch.role) end
            return
        end
    end
    ch.tries = ch.tries + 1
    if ch.tries < 40 then
        C_Timer.After(0.5, function() Probe(ch) end)
    else
        ch.probing = false
        -- Said once; the watchdog (Comm:Reconnect, every 15 s) keeps trying.
        if not ch.warned then
            ch.warned = true
            ns.Print("could not join the hidden channel " .. ch.name .. " (trying again)")
        end
    end
end

-- A channel of mine that isn't ready (the game dropped me, or a send found it gone): join it
-- again if I'm not in it any more, then probe until it takes messages. Not a channel refused
-- for its password or a ban (that would bring the password popup back). Not in a fight (see
-- ChannelsHeld): the watchdog tries again after it.
function Comm:Reconnect(ch)
    if not ch or channels[ch.role] ~= ch or ch.failed or ch.ready or ch.probing then return end
    if ChannelsHeld() then return end
    ch.lost = true
    if GetChannelName(ch.name) == 0 then JoinTemporaryChannel(ch.name, ch.password) end
    ch.tries, ch.probing = 0, true
    C_Timer.After(0.5, function() Probe(ch) end)
end

-- A "ghost" channel: the server dropped me without the game noticing. The game still gives the
-- channel's number by its name (so it looks joined, even "ready"), but it's gone from the list of
-- channels the server sends (the game's Channels window): nothing goes out or comes in. Seen when
-- the game's chat server drops and comes back. Each check looks for it in that list; missing
-- twice in a row: leave it and join again straight away (not asking the game "am I in it?": in
-- this state it says yes). At most once a minute, five times in a row, then given up until it
-- shows in the list again. Notes in the message log only.
local GHOST_CHECKS, REJOIN_GAP, REJOIN_MAX = 2, 60, 5
local GIVE_UP_FOR = 600 -- after REJOIN_MAX tries in a row: try again this much later (never for good)

local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end

-- In the server's channel list? true / false, nil when it can't be told: the list empty or not
-- filled yet (just after login, while the game joins channels again after a chat server drop),
-- or a folded group in the game's Channels window hiding its channels.
local function Listed(id)
    if not id or Secret(id) or not (GetNumDisplayChannels and GetChannelDisplayInfo) then return nil end
    local ok, n = pcall(GetNumDisplayChannels)
    if not ok or type(n) ~= "number" or Secret(n) or n == 0 then return nil end
    local folded, channelsSeen = false, 0
    for i = 1, n do
        local ok2, _, header, collapsed, localID = pcall(GetChannelDisplayInfo, i)
        if ok2 and not (Secret(header) or Secret(collapsed) or Secret(localID)) then
            if header then
                if collapsed then folded = true end
            else
                channelsSeen = channelsSeen + 1
                if localID == id then return true end
            end
        end
    end
    -- Only "not there" when the list has other channels in it, all unfolded.
    if folded or channelsSeen == 0 then return nil end
    return false
end

-- Every one of my roles on this channel (sandbox tests can put two roles on one).
local function SameChannel(name)
    local out, lower = {}, name:lower()
    for _, ch in pairs(channels) do
        if ch.name:lower() == lower then out[#out + 1] = ch end
    end
    return out
end

local LeaveAndJoin -- (below)

local function RejoinGhost(ch)
    local now = GetTime()
    if ch.rejoinAt and now - ch.rejoinAt < REJOIN_GAP then return end
    if (ch.rejoins or 0) >= REJOIN_MAX then
        -- Not given up for good: a longer wait, then the tries start over.
        if not ch.gaveUpAt then
            ch.gaveUpAt = now
            Comm:LogNote("ghost channel " .. ch.name .. ": still not in the server's list after " .. REJOIN_MAX
                .. " tries, trying again in " .. GIVE_UP_FOR / 60 .. " min", "ghost channel")
        end
        if now - ch.gaveUpAt < GIVE_UP_FOR then return end
        ch.rejoins, ch.gaveUpAt = 0, nil
    end
    ch.rejoins, ch.rejoinAt = (ch.rejoins or 0) + 1, now
    Comm:LogNote("ghost channel " .. ch.name .. ": not in the server's list, leaving and joining again (" .. ch.rejoins .. ")", "ghost channel")
    LeaveAndJoin(ch)
end

-- Leave a channel and join it again (every role on it), then probe until it takes messages.
LeaveAndJoin = function(ch)
    if ChannelsHeld() then return end -- (tried again after the fight)
    local same = SameChannel(ch.name)
    -- (leaving: the "you left" notice is mine, not the game's; probing: nothing else joins meanwhile)
    for _, c in ipairs(same) do c.ready, c.lost, c.probing, c.leaving = false, true, true, true end
    pcall(LeaveChannelByName, ch.name)
    -- Join once the leave went through (the game no longer gives the channel's number), so the join
    -- isn't a no-op on a channel the game still thinks it's in; after a few seconds, join anyway.
    local waited = 0
    local function Join()
        local alive = {}
        for _, c in ipairs(same) do
            if channels[c.role] == c and not c.failed then alive[#alive + 1] = c else c.probing, c.leaving = false, nil end
        end
        if #alive == 0 then return end
        -- A fight started since the leave: the join waits for its end (left meanwhile).
        if ChannelsHeld() then
            C_Timer.After(2, Join)
            return
        end
        if GetChannelName(ch.name) ~= 0 and waited < 5 then
            waited = waited + 1
            C_Timer.After(1, Join)
            return
        end
        for _, c in ipairs(alive) do c.leaving = nil end
        pcall(JoinTemporaryChannel, ch.name, ch.password)
        for _, c in ipairs(alive) do
            c.tries = 0
            C_Timer.After(0.5, function() Probe(c) end)
        end
    end
    C_Timer.After(1, Join)
end

-- For /taverne ally: is this channel in the server's list ("yes", "NO (ghost)", "can't tell")?
function Comm:ChannelListed(ch)
    local id = ch and ChannelId(ch)
    if not id then return "not joined" end
    local listed = Listed(id)
    return listed == true and "yes" or listed == false and "NO (ghost)" or "can't tell (list empty or a group folded)"
end

-- Two checks in a row with the channel missing from the list: rejoin it. A check that can't
-- tell, or skips the channel, starts the count over (an old miss doesn't count much later).
-- Not in a fight or chat lockdown (see ChannelsHeld): the count starts over after it.
function Comm:CheckGhosts()
    if ChannelsHeld() then
        for _, ch in pairs(channels) do ch.ghost = 0 end
        return
    end
    local done = {}
    for _, ch in pairs(channels) do
        local lower = ch.name:lower()
        local id = not done[lower] and not ch.failed and not ch.probing and ChannelId(ch)
        local listed = id and Listed(id)
        if listed == true then
            ch.ghost, ch.rejoins, ch.gaveUpAt = 0, 0, nil
        elseif listed == false then
            ch.ghost = (ch.ghost or 0) + 1
            if ch.ghost >= GHOST_CHECKS then
                ch.ghost = 0
                done[lower] = true
                RejoinGhost(ch)
            end
        else
            ch.ghost = 0
        end
    end
end

-- A half-broken alliance channel: in the server's list, "ready", but messages don't get through
-- (seen after the game's chat server drops: the ghost check finds nothing wrong). Two signs:
-- - my guildmates: their La Taverne sends a hello on the alliance channel every 4-4.5 minutes,
--   and I hear them on the guild channel too. Two or more of them heard on the guild channel
--   lately, who did send on the alliance channel earlier, and nothing from any guildmate on the
--   alliance channel for SILENT_FOR: it's my channel, not theirs (works with every allied guild
--   offline);
-- - my own messages: the game hands my channel messages back to me. Once I've seen that happen,
--   ECHO_MISSES sends in a row not back after ECHO_WAIT: I'm not really in the channel.
-- Both need something to have come on it first. Broken from the join on, two more signs:
-- - nothing at all on it for SILENT_FOR since I joined (none of my own messages back, no
--   guildmate) while two or more guildmates are heard on the guild channel (what came on it is
--   forgotten at each join: Comm:AllyJoined);
-- - my guildmates tell me they don't hear my relay beacons on it (Relay.lua, op unseen): joined
--   again at once, even if it was a moment ago (new news).
-- Either one: leave and join again (note in the message log). Still wrong after that: one chat
-- line, once a session, that a /reload or a game restart fixes it.
local SILENT_FOR = 600      -- no guildmate on the alliance channel for this long (seconds)
local SILENT_MIN = 2        -- guildmates heard on the guild channel meanwhile, at least
local ECHO_WAIT, ECHO_MISSES = 20, 3
local HEAL_GAP = 600        -- at most one rejoin this often
local health = { guild = {}, ally = {}, sends = {}, echoSeen = false, lastEcho = 0, healAt = nil, heals = 0, warned = false,
    broken = false, unseenAt = nil }

-- A guildmate's message on the guild channel / their copy on the alliance channel.
local function NoteGuildHeard(sender)
    if ns.IsMe(sender) then return end
    local key = ns.NameKey(sender)
    if key then health.guild[key] = GetTime() end
end
local function NoteAllyHeard(sender)
    if ns.IsMe(sender) then return end
    local key = ns.NameKey(sender)
    if key then health.ally[key] = GetTime() end
end

-- Why the alliance channel looks broken right now, or nil.
local function ChannelSickness(ch, now)
    -- A game restriction (boss, Mythic+, chat lockdown) holds or drops messages: nothing to
    -- judge by meanwhile. And a Guild Info read held back: my guildmates may be on a new key's
    -- channel I don't know yet.
    local lockdown = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    local locked = lockdown and select(2, pcall(lockdown)) == true
    if ns.Guild:Restricted() or locked or ns.Alliance:IsInfoPending() then
        wipe(health.sends)
        return nil
    end
    -- My own messages not coming back.
    if health.echoSeen then
        local missed = 0
        for _, t in ipairs(health.sends) do
            if t > health.lastEcho and now - t >= ECHO_WAIT then missed = missed + 1 end
        end
        if missed >= ECHO_MISSES then return format("%d of my messages never came back", missed) end
    end
    -- My guildmates don't hear me on it (Comm:AllyUnseen), and I haven't joined again since.
    if health.unseenAt and not (health.healAt and health.healAt >= health.unseenAt) then
        return "my guildmates don't hear my relay on it"
    end
    -- My guildmates heard on the guild side, none on the alliance side.
    if ns.Guild:IsSandbox() or not ch.readyAt or now - ch.readyAt < SILENT_FOR then return nil end
    local lastAlly, expected = 0, 0
    for key, t in pairs(health.ally) do
        if t > lastAlly then lastAlly = t end
        local g = health.guild[key]
        if g and now - g < SILENT_FOR then expected = expected + 1 end
    end
    if expected >= SILENT_MIN and now - lastAlly >= SILENT_FOR then
        return format("%d guildmates heard on the guild channel, none of them on the alliance channel for %d min",
            expected, math.floor((now - lastAlly) / 60))
    end
    -- Nothing at all since I joined: not one of my own messages back, no guildmate.
    if not health.echoSeen and next(health.ally) == nil then
        local onGuild = 0
        for _, t in pairs(health.guild) do
            if now - t < SILENT_FOR then onGuild = onGuild + 1 end
        end
        if onGuild >= SILENT_MIN then
            return format("%d guildmates heard on the guild channel, nothing at all on the alliance channel since I joined",
                onGuild)
        end
    end
    return nil
end

function Comm:CheckAllyHealth()
    local ch = channels.ally
    if not (ch and ch.ready) or ch.probing or ch.failed then return end
    -- In a fight the rejoin couldn't happen (see ChannelsHeld): judged again after it, before
    -- anything is counted or said.
    if ChannelsHeld() then return end
    local now = GetTime()
    local why = ChannelSickness(ch, now)
    health.broken = why ~= nil
    if not why then
        if health.healAt and now - health.healAt >= SILENT_FOR then health.heals = 0 end
        return
    end
    -- (Told by my guildmates since my last rejoin: at once, it's new news.)
    local told = health.unseenAt and not (health.healAt and health.healAt >= health.unseenAt)
    if not told and health.healAt and now - health.healAt < HEAL_GAP then return end
    -- (A rejoin my guildmates asked for isn't one more failure of mine: not counted for the warning.)
    if not told then health.heals = health.heals + 1 end
    health.healAt = now
    wipe(health.sends)
    -- (After the rejoin, the guildmates' silence counts from the new join only: readyAt.)
    Comm:LogNote("alliance channel " .. ch.name .. " looks broken (" .. why .. "): leaving and joining again", "channel silent")
    if health.heals >= 2 and not health.warned then
        health.warned = true
        ns.Print(ns.L["The alliance channel doesn't seem to work properly: allied messages may be missing. A /reload, or restarting the game, usually fixes it."])
    end
    LeaveAndJoin(ch)
end

-- The health check found the alliance channel broken (and it isn't joined again yet).
function Comm:AllyLooksBroken()
    return health.broken
end

-- My guildmates say the allied guilds don't hear my relay (Relay.lua, op unseen): broken, for
-- the health check, until it has joined again: now, or after the fight.
function Comm:AllyUnseen()
    health.unseenAt = GetTime()
    Comm:CheckAllyHealth()
end

-- The alliance channel (re)joined and ready (Probe): what came on the one before says nothing
-- about this one.
function Comm:AllyJoined()
    health.echoSeen, health.lastEcho = false, 0
    wipe(health.ally)
    wipe(health.sends)
end

-- A guildmate heard on the alliance channel lately: mine does reach my guild. (Relay.lua tells my
-- guild's holder the allies don't hear it only then: otherwise the fault may be mine.)
function Comm:AllyHearsGuild()
    local now = GetTime()
    for _, t in pairs(health.ally) do
        if now - t < SILENT_FOR then return true end
    end
    return false
end

-- For /taverne ally.
function Comm:AllyHealthText()
    local now, ally, guild = GetTime(), 0, 0
    for _, t in pairs(health.ally) do if now - t < SILENT_FOR then ally = ally + 1 end end
    for _, t in pairs(health.guild) do if now - t < SILENT_FOR then guild = guild + 1 end end
    return format("guildmates heard (last %d min): guild channel %d, alliance channel %d; own messages back: %s; rejoins for silence: %d",
        SILENT_FOR / 60, guild, ally, health.echoSeen and (format("%d s ago", math.floor(now - health.lastEcho))) or "not seen yet",
        health.heals)
end

-- Join (or rejoin) a hidden channel for a role. Replaces what the role had before.
function Comm:JoinChannel(role, name, password)
    local old = channels[role]
    if old and old.name == name and (old.ready or not old.failed) then return end
    if old and old.name ~= name then self:LeaveChannel(role) end
    local ch = { role = role, name = name, password = password, ready = false, failed = false, tries = 0, probing = true }
    channels[role] = ch
    -- (from now on its messages are recognized: the ones held since login go first)
    if role == "ally" then C_Timer.After(0, function() if Comm.ReplayHeldAlly then Comm.ReplayHeldAlly() end end) end
    -- In a fight (an officer changed the Guild Info meanwhile): not joined yet; the watchdog
    -- (Comm:Reconnect) joins it after the fight.
    if ChannelsHeld() then
        ch.probing = false
        return
    end
    if GetChannelName(name) == 0 then
        JoinTemporaryChannel(name, password)
    end
    C_Timer.After(0.5, function() Probe(ch) end)
end

function Comm:LeaveChannel(role)
    local ch = channels[role]
    if not ch then return end
    channels[role] = nil
    -- Another role may use the same channel (sandbox tests): only leave when nobody does. In a
    -- fight: once it's over.
    LeaveGameChannel(ch.name)
end

-- Keep the previous alliance channel around for a while after a key change.
function Comm:RetireAllyChannel(seconds)
    local ch = channels.ally
    if not ch then return end
    channels.ally = nil
    if channels.allyOld then self:LeaveChannel("allyOld") end
    ch.role = "allyOld"
    channels.allyOld = ch
    C_Timer.After(seconds, function()
        if channels.allyOld == ch then Comm:LeaveChannel("allyOld") end
    end)
end

function Comm:GetChannel(role)
    return channels[role]
end

-- The test guild's channel name, for the dev and test commands.
function Comm:GetChannelName()
    return channels.sandbox and channels.sandbox.name or "(none: no LT:t line in the test Guild Info)"
end

function Comm:JoinFailed()
    return channels.sandbox and channels.sandbox.failed or false
end

function Comm:IsReady()
    if ns.Guild:IsSandbox() then return channels.sandbox ~= nil and channels.sandbox.ready end
    return IsInGuild()
end

function Comm:IsAllyReady()
    return channels.ally ~= nil and channels.ally.ready
end

-- The alliance channel's state, with its icon and color: ready, or connecting. Shown on the
-- Alliance page and in the minimap tooltip.
function Comm:AllyStatusText()
    if self:IsAllyReady() then
        return "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff20ff20" .. ns.L["ready"] .. "|r"
    end
    return "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t |cffff9900" .. ns.L["connecting"] .. "|r"
end

-- Guild scope -------------------------------------------------------------------------

-- Where guild messages go right now, or nil if we can't send yet.
local function Route()
    if ns.Guild:IsSandbox() then
        local ch = channels.sandbox
        if not (ch and ch.ready) or moving then return nil end
        local id = ChannelId(ch)
        if not id then
            ch.ready = false
            return nil
        end
        return "CHANNEL", id
    end
    if not IsInGuild() then return nil end
    return "GUILD"
end

-- My last messages out, always kept (few go out: cheap), for /taverne debug: did the game
-- really take them? ChatThrottleLib may hold one a while, refuse it, or never send it when its
-- queue is stuck. { at, time, scope, type, size, state, took, code }. Positions and relayed
-- lines: only counted (too many).
local SENT_MAX = 50
local sentLog, sentQuiet = {}, {}

local function NoteOut(scope, msgType, size)
    if QUIET_TYPES[msgType] then
        sentQuiet[msgType] = (sentQuiet[msgType] or 0) + 1
        return nil
    end
    local e = { at = GetTime(), time = date("%H:%M:%S"), scope = scope, type = msgType, size = size, state = "handed" }
    sentLog[#sentLog + 1] = e
    if #sentLog > SENT_MAX then table.remove(sentLog, 1) end
    return e
end

-- The game took it all (ok true), refused a part (ok false, code: Enum.SendAddonMessageResult),
-- or it's being sent again after a refusal (ok "resent").
local function NoteDone(e, ok, code)
    if not e then return end
    if ok == "resent" then
        e.resent, e.state = true, "resent, not taken yet"
    elseif ok then
        e.state = e.resent and "taken after a resend" or "taken"
        e.took = GetTime()
    else
        e.state, e.code = e.resent and "refused again after a resend" or "refused", code
    end
end

function Comm:SentText()
    local now = GetTime()
    local out = { format("Last %d messages I sent (newest at the bottom):", SENT_MAX) }
    for _, e in ipairs(sentLog) do
        local what
        if e.state == "taken" or e.state == "taken after a resend" then
            what = format("%s after %.1f s", e.state, (e.took or now) - e.at)
        elseif e.state == "handed" then
            what = format("handed to ChatThrottleLib, not taken yet (%d s)", now - e.at)
        elseif e.state == "refused" or e.state == "refused again after a resend" then
            what = (e.state == "refused" and "refused by the game" or "refused by the game again after a resend")
                .. (e.code and format(" (code %s)", tostring(e.code)) or "")
        else
            what = e.state
        end
        out[#out + 1] = format("  %s %-5s %-12s %db  %s", e.time, e.scope, e.type, e.size or 0, what)
    end
    if #sentLog == 0 then out[#out + 1] = "  none" end
    local quiet = {}
    for msgType, n in pairs(sentQuiet) do quiet[#quiet + 1] = msgType .. " " .. n end
    table.sort(quiet)
    if #quiet > 0 then out[#out + 1] = "Also sent (counted only): " .. table.concat(quiet, ", ") end
    return table.concat(out, "\n")
end

-- onDone(ok, code): once the game really took the whole message, or refused a part of it.
local function SendGuildText(text, priority, onDone, prefix)
    local distribution, target = Route()
    if not distribution then return false end
    local callback
    if onDone then
        -- AceComm passes ChatThrottleLib's didSend (true or false), not the game's result code.
        local refused = false -- (a refused part breaks the message: nothing sends it again here)
        callback = function(_, sent, total, didSend)
            if refused then return end
            if didSend == false then
                refused = true
                onDone(false)
            elseif sent >= total then
                onDone(true)
            end
        end
    end
    Comm:SendCommMessage(prefix or PREFIX, text, distribution, target, priority or "NORMAL", callback)
    Comm.stats.sent = Comm.stats.sent + 1
    return true
end

-- Broadcast a message to the guild (or the sandbox channel).
-- priority: "BULK", "NORMAL" (default) or "ALERT" (chat).
-- noQueue: dropped instead of queued when it can't go now (a position: an old one is worth nothing).
-- onSent: called once the game really sent it (SendGuildText). prefix: Comm.EXT_PREFIX for other
-- addons' modules (API.lua), nil otherwise.
function Comm:Send(msgType, payload, priority, noQueue, onSent, prefix)
    if ns.reloadPending then return false end -- test mode switched, the reload comes next
    if ns.demo then return false end -- demo mode: nothing goes out
    payload = payload or {}
    payload.ver = ns.version
    local text = AceSerializer:Serialize(PROTOCOL, msgType, payload)
    local e = NoteOut("guild", msgType, #text)
    local function onDone(ok, code)
        NoteDone(e, ok, code)
        if ok == true and onSent then onSent() end
    end
    if SendGuildText(text, priority, onDone, prefix) then
        Trace("out", "guild", msgType, nil, #text, "sent", payload)
        return true
    end
    if noQueue then
        if e then e.state = "not sent: not ready" end
        Trace("out", "guild", msgType, nil, #text, "not sent: not ready (not queued)", payload)
        return false
    end
    if e then e.state = "queued in La Taverne" end
    if #queues.guild < MAX_QUEUE then
        queues.guild[#queues.guild + 1] = { text = text, priority = priority, msgType = msgType, onDone = onDone, e = e, prefix = prefix }
        Trace("out", "guild", msgType, nil, #text, "queued (" .. #queues.guild .. " waiting)", payload,
            #queues.guild == 10 and "queue growing" or nil)
    else
        if e then e.state = "dropped: queue full" end
        Trace("out", "guild", msgType, nil, #text, "dropped: queue full", payload, "queue full")
    end
    return false
end

-- Just after login or a /reload, messages arrive before La Taverne is ready for them: the guild
-- roster isn't read yet (a guildmate looks like a stranger), and the alliance channel, which a
-- reload doesn't leave, delivers before La Taverne has taken it back (after reading the Guild
-- Info). For EARLY_FOR seconds such messages are held, not dropped, and read again once the
-- roster or the channel is there (going through every check as usual then).
-- Held messages are always read again before any newer one is handled (the moment the roster or
-- the channel is there, and first thing when a live message comes), so an old state never
-- overwrites a newer one and a message in several parts stays whole.
local EARLY_FOR, EARLY_MAX = 60, 300
local loadedAt = GetTime() -- (set again at login: the window counts from entering the world)
local earlyGuild, earlyAlly = {}, {}
local replaying = false
local function Early() return not replaying and GetTime() - loadedAt < EARLY_FOR end
local ReplayGuild, ReplayAlly -- (below)
local function RosterRead() return ns.Guild:GetRosterCount() > 0 end
local PER_SENDER = 20 -- held messages per sender at most (one sender the roster never matches can't fill it; room for a message in parts and a minute of positions)

-- Hold a message, within the limits: past PER_SENDER for that sender, or EARLY_MAX in all, the
-- oldest one goes (never the new one: an old state must not be read after a newer one).
local function Hold(list, entry, sender)
    local n, first = 0, nil
    for i, m in ipairs(list) do
        if m[4] == sender then
            n = n + 1
            first = first or i
        end
    end
    if n >= PER_SENDER then table.remove(list, first) end
    if #list >= EARLY_MAX then table.remove(list, 1) end
    list[#list + 1] = entry
end

-- Other addons' modules (API.lua) only on their own prefix, with their namespaced types
-- ("MyAddon_Raids.SIGN"), and nothing else there: a module can't speak as La Taverne, and
-- La Taverne's prefixes carry no module's message.
local function PrefixFits(prefix, msgType)
    return (prefix == Comm.EXT_PREFIX) == (msgType:find(".", 1, true) ~= nil)
end

local function OnGuildReceive(prefix, text, distribution, sender)
    -- Held ones first, once the roster is read.
    if not replaying and #earlyGuild > 0 and RosterRead() then ReplayGuild() end
    -- Only accept the route that matches the current mode.
    if ns.Guild:IsSandbox() then
        if distribution ~= "CHANNEL" then
            if msgLog.on and distribution == "GUILD" then msgLog.realIgnored = msgLog.realIgnored + 1 end
            return
        end
    elseif distribution ~= "GUILD" then
        return
    end

    local ok, protocol, msgType, payload = AceSerializer:Deserialize(text)
    if not ok or type(msgType) ~= "string" or type(payload) ~= "table" then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "guild", ok and msgType or "?", sender, #text, "rejected: unreadable", nil, "unreadable")
        return
    end
    if not PrefixFits(prefix, msgType) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "guild", msgType, sender, #text, "rejected: wrong prefix (" .. tostring(prefix) .. ")", nil, "wrong prefix")
        return
    end
    if not ns.Guild:IsMember(sender) then
        -- (the roster may not be read yet, or only partly: held, checked again at each roster
        -- update, rejected only at the end of the early minute)
        if not ns.Guild:IsSandbox() and Early() then
            Hold(earlyGuild, { prefix, text, distribution, sender }, sender)
            Trace("in", "guild", msgType, sender, #text,
                RosterRead() and "held: not in the roster read so far" or "held: guild roster not read yet", payload)
            return
        end
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "guild", msgType, sender, #text, "rejected: not in the guild", payload, "sender not in the guild")
        if ns.Guild:IsSandbox() then
            ns.Log("ignored", msgType, "from", "[" .. tostring(sender) .. "]", "(not in the test guild - /taverne dev add " .. tostring(sender) .. ")")
        end
        return
    end
    Comm.stats.received = Comm.stats.received + 1
    ns.Guild:NoteSeen(sender)
    if ns.Presence then ns.Presence:NoteAddon(sender) end -- they run La Taverne
    NoteGuildHeard(sender) -- (the alliance channel's health check)

    Dispatch("guild", msgType, sender, payload, protocol, #text)
end

-- Allied scope ------------------------------------------------------------------------
-- Parts: "1" first of several, "2" middle, "3" last, "0" a whole message in one part. Parts
-- of a message in several carry the message's letter (PART_IDS) after the mark.
local PART_IDS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
local partId = 0

-- What the last SendAlly handed to the game: parts (one addon message each) and bytes (with the
-- prefix), both channels during a key change. Relay.lua reads it to measure its own sending.
Comm.lastSend = { parts = 0, bytes = 0 }

-- Parts on a watched prefix report back once ChatThrottleLib really sends them (it holds them
-- while its budget or the game's throttle says wait): fn(didSend, waited seconds, the game's
-- result code, msg). msg is the same table for every part of one message: msg.kind (its type,
-- with its op if any: "RLY hold"), msg.resent (this is the second sending, below); a watcher
-- may mark it, to count a message once. A message sent again tells onResend(message type,
-- parts, bytes), so its sending is measured too. Relay.lua.
local partWatch, resendWatch = {}, {}
function Comm:WatchParts(prefix, fn, onResend)
    partWatch[prefix] = fn
    resendWatch[prefix] = onResend
end

-- Sent again: a message whose part the game refused for its channel throttle
-- (Enum.SendAddonMessageResult.ChannelThrottle; ChatThrottleLib only waits and tries again for
-- the add-on message throttle) goes out once more, whole, RESEND_DELAY later, when its sender
-- asked for it (a chat line). Receivers drop it if the first one came through (same message
-- number). Comm.stats.resent counts them.
local CHANNEL_THROTTLE = 8
Comm.CHANNEL_THROTTLE = CHANNEL_THROTTLE
local RESEND_DELAY = 2
local SendOnChannel

local function PartDone(arg, didSend, result)
    -- The health check's own messages: counted when the game took them, on my alliance channel.
    if didSend and arg.msg.ch == channels.ally then
        local sends = health.sends
        sends[#sends + 1] = GetTime()
        if #sends > 10 then table.remove(sends, 1) end
    end
    local fn = partWatch[arg.prefix]
    if fn then fn(didSend and true or false, GetTime() - arg.at, result, arg.msg) end
    local msg = arg.msg
    -- The sent log: refused at the first refused part (that sending's later parts say nothing
    -- more: a resend has its own), taken once every part was.
    if msg.onDone and not msg.failed then
        if not didSend then
            msg.failed = true
            msg.onDone(false, result)
        else
            msg.left = msg.left - 1
            if msg.left == 0 then msg.onDone(true) end
        end
    end
    -- retry: true, or a function saying whether it's still wanted (a newer one may have gone).
    local wanted = msg.retry == true or (type(msg.retry) == "function" and msg.retry())
    if not didSend and result == CHANNEL_THROTTLE and wanted and not msg.resent then
        msg.resent = true -- once per message, even when several of its parts are refused
        local function Resend()
            -- (a channel being moved, KeepChannelsLast: once it's done)
            if moving then C_Timer.After(1, Resend) return end
            if ns.reloadPending or not msg.ch.ready then
                Comm:LogNote(format("%s not resent: the channel isn't ready", tostring(msg.kind)))
                return
            end
            local before = Comm.lastSend
            Comm.lastSend = { parts = 0, bytes = 0 }
            -- (Said before: ChatThrottleLib may send it, and call back, right away.)
            if msg.onDone then msg.onDone("resent") end
            if SendOnChannel(msg.ch, msg.text, msg.prio, msg.prefix, { kind = msg.kind, resent = true, onDone = msg.onDone }) then
                Trace("out", "ally", tostring(msg.kind), nil, #msg.text, "resent (the game's channel throttle refused it)")
                Comm.stats.resent = Comm.stats.resent + 1
                local onResend = resendWatch[msg.prefix]
                if onResend then onResend(msg.kind, Comm.lastSend.parts, Comm.lastSend.bytes) end
            end
            Comm.lastSend = before
        end
        C_Timer.After(RESEND_DELAY, Resend)
    end
end

local function SendPart(prio, prefix, msg, id, info)
    CTL:SendAddonMessage(prio, prefix, msg, "CHANNEL", id, nil, PartDone, { prefix = prefix, at = GetTime(), msg = info })
    local sent = Comm.lastSend
    sent.parts, sent.bytes = sent.parts + 1, sent.bytes + #msg + #prefix
end

-- opts: { kind = message type, retry = send it again if the channel throttle refuses it,
-- onDone(ok, code) = the sent log's (PartDone) }.
SendOnChannel = function(ch, text, prio, prefix, opts)
    if moving then return false end -- (a channel being moved: see KeepChannelsLast)
    local id = ChannelId(ch)
    if not id then
        ch.ready = false
        return false
    end
    prefix = prefix or ALLY_PREFIX
    opts = opts or {}
    -- What PartDone needs to send it again, shared by its parts. left: parts not taken yet (set
    -- before the first one goes: ChatThrottleLib may send it, and call back, right away).
    local info = { ch = ch, text = text, prio = prio, prefix = prefix, kind = opts.kind,
        retry = opts.retry or false, resent = opts.resent and true or false,
        onDone = opts.onDone, left = #text <= PART_SIZE and 1 or math.ceil(#text / PART_SIZE) }
    if #text <= PART_SIZE then
        SendPart(prio, prefix, "0" .. text, id, info)
    else
        -- Each message of several parts gets its own letter after the mark, so two of them
        -- sent at once (different priorities, mixed by ChatThrottleLib) stay apart.
        partId = partId % #PART_IDS + 1
        local tag = PART_IDS:sub(partId, partId)
        local pos, len = 1, #text
        while pos <= len do
            local chunk = text:sub(pos, pos + PART_SIZE - 1)
            local mark = (pos == 1) and "1" or ((pos + PART_SIZE > len) and "3" or "2")
            SendPart(prio, prefix, mark .. tag .. chunk, id, info)
            pos = pos + PART_SIZE
        end
    end
    return true
end

-- During a key change, also send on the previous channel, for the guilds that haven't switched
-- yet. Receivers drop the copy (same sender and message number).
local function SendAllyText(text, priority, prefix, opts)
    local ch = channels.ally
    if not (ch and ch.ready) then return false end
    local prio = priority or "NORMAL"
    if not SendOnChannel(ch, text, prio, prefix, opts) then return false end
    local old = channels.allyOld
    -- (The copy on the old channel: not in the sent log, the current channel's is.)
    if old and old.ready then SendOnChannel(old, text, prio, prefix, { kind = opts and opts.kind, retry = opts and opts.retry }) end
    Comm.stats.sent = Comm.stats.sent + 1
    return true
end

local allySerial = 0

-- Send to the allied guilds. Payload always gets the sender's guild name.
-- noQueue: as for Comm:Send. prefix: Comm.RELAY_PREFIX or Comm.MAP_PREFIX for the relay,
-- Comm.RECIPE_PREFIX for the recipes, nil otherwise. retry: send it once more if the game's channel throttle refuses it (chat lines).
-- onSent(ok, code): what the game did with it: true (took it all), false and why (refused a part;
-- with retry, a refusal by the channel throttle is followed by "resent", then the resend's own).
function Comm:SendAlly(msgType, payload, priority, noQueue, prefix, retry, onSent)
    if ns.reloadPending then return false end
    -- Watching with a borrowed setup: never a word on the alliance channel (nor queued for later).
    -- (In the alliance now, before the borrowed setup is dropped: mine counts.)
    if ns.Alliance:IsBorrowing() and not ns.Alliance:IsActive() then return false end
    if ns.demo then return false end
    payload = payload or {}
    payload.g = ns.Guild:GetName()
    payload.ver = ns.version
    allySerial = allySerial + 1
    payload.n = math.random(1, 1000000) * 1000 + allySerial % 1000
    local text = AceSerializer:Serialize(PROTOCOL, msgType, payload)
    Comm.lastSend.parts, Comm.lastSend.bytes = 0, 0
    -- kind: what the part watchers are told, with the payload's op when it has one ("RLY hold").
    local kind = type(payload.op) == "string" and (msgType .. " " .. payload.op) or msgType
    local e = NoteOut("ally", msgType, #text)
    local opts = { kind = kind, retry = retry, onDone = (e or onSent) and function(ok, code)
        NoteDone(e, ok, code)
        if onSent then onSent(ok, code) end
    end or nil }
    if SendAllyText(text, priority, prefix, opts) then
        Trace("out", "ally", msgType, nil, #text, "sent", payload)
        return true
    end
    if noQueue then
        if e then e.state = "not sent: channel not ready" end
        Trace("out", "ally", msgType, nil, #text, "not sent: channel not ready (not queued)", payload)
        return false
    end
    if e then e.state = "queued in La Taverne" end
    if #queues.ally < MAX_QUEUE then
        queues.ally[#queues.ally + 1] = { text = text, priority = priority, msgType = msgType, prefix = prefix, opts = opts, e = e }
        Trace("out", "ally", msgType, nil, #text, "queued (" .. #queues.ally .. " waiting)", payload,
            #queues.ally == 10 and "queue growing" or nil)
    else
        if e then e.state = "dropped: queue full" end
        Trace("out", "ally", msgType, nil, #text, "dropped: queue full", payload, "queue full")
    end
    return false
end

FlushQueue = function()
    while #queues.guild > 0 do
        local item = queues.guild[1]
        -- ("handed" before: ChatThrottleLib may send it, and call back, right away.)
        local before = item.e and item.e.state
        if item.e then item.e.state = "handed" end
        if not SendGuildText(item.text, item.priority, item.onDone, item.prefix) then
            if item.e then item.e.state = before end
            break
        end
        table.remove(queues.guild, 1)
        Trace("out", "guild", item.msgType, nil, #item.text, "sent from the queue")
    end
    while #queues.ally > 0 do
        local item = queues.ally[1]
        local before = item.e and item.e.state
        if item.e then item.e.state = "handed" end
        if not SendAllyText(item.text, item.priority, item.prefix, item.opts) then
            if item.e then item.e.state = before end
            break
        end
        table.remove(queues.ally, 1)
        Trace("out", "ally", item.msgType, nil, #item.text, "sent from the queue")
    end
end

-- Last channel check seen, for /taverne ally status (how the game reports the channel).
Comm.lastAllyCheck = nil

-- The role of the channel of mine an addon message came through, or nil. (One name can have
-- two roles in sandbox tests: an alliance one first.)
local function ChannelRole(target, localID, channelName)
    local candidates = { target, channelName }
    if localID and tonumber(localID) and tonumber(localID) > 0 then
        local _, name = GetChannelName(tonumber(localID))
        candidates[#candidates + 1] = name
    end
    local found
    for _, value in ipairs(candidates) do
        if type(value) == "string" and value ~= "" then
            for _, ch in ipairs(SameChannel(value)) do
                if ch.role == "ally" or ch.role == "allyOld" then return ch.role end
                found = found or ch.role
            end
        end
    end
    return found
end

-- True when an addon message came through one of our alliance channels.
local function FromAllyChannel(target, localID, channelName)
    local role = ChannelRole(target, localID, channelName)
    return role == "ally" or role == "allyOld"
end

local partial = {} -- [sender#channel] = { text, time }
-- Sent by my guild's members on the alliance channel only (no guild copy): AllyMap.lua's
-- positions, the hellos (Vouch.lua), which tell me which guildmates run La Taverne, and what the
-- relay (Relay.lua) needs from its own guild: the relay's messages (RLY, RCHAT) and the authors'
-- own copies of their lines (CHAT), to know which guild lines were already passed on. Read as
-- my guild's messages (guild handlers, not the allied ones: a guildmate's hello is never
-- answered, nothing of my guild goes through vouching, and my guild's lines are never shown
-- twice). "relay": only while something reads it (Relay.lua loaded); otherwise my guild's copy,
-- ignored as before, and not an unknown message in the message log.
-- And my guildmates' vouching answers about our guild (VA): only so that I stay quiet when one
-- of them answered first (Vouch.lua), instead of every member online answering every question.
-- And whose turn it is to explain in guild chat (RCT_ASK, RecruitAsk.lua): one channel, one order.
local OWN_GUILD_ON_ALLY = { POS = true, HI = true, CHAT = "relay", RCHAT = "relay", RLY = "relay", RMAP = "relay",
    VA = true, RCT_ASK = true }
local seen = {}    -- [sender .. "#" .. n] = time, to drop copies sent on two channels

local function AlreadySeen(sender, n)
    if not n then return false end
    local now = GetTime()
    local id = sender .. "#" .. tostring(n)
    if seen[id] and now - seen[id] < 120 then return true end
    seen[id] = now
    if math.random(1, 50) == 1 then
        for key, t in pairs(seen) do
            if now - t > 120 then seen[key] = nil end
        end
    end
    return false
end

local function OnAllyMessage(text, sender, prefix)
    local ok, protocol, msgType, payload = AceSerializer:Deserialize(text)
    if not ok or type(msgType) ~= "string" or type(payload) ~= "table" then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", ok and msgType or "?", sender, #text, "rejected: unreadable", nil, "unreadable")
        return
    end
    if prefix and not PrefixFits(prefix, msgType) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "rejected: wrong prefix (" .. tostring(prefix) .. ")", nil, "wrong prefix")
        return
    end
    -- The sender's guild must be one of ours, and a member of our own guild can't pose as another one.
    local guild = payload.g
    -- My guild's copy (allied guilds get it here, I got it on the guild channel): not logged.
    -- Except what my guild sends only here (OWN_GUILD_ON_ALLY): read as my guild's, from a member.
    if ns.Guild:IsMyGuild(guild) then
        local own = OWN_GUILD_ON_ALLY[msgType]
        if own == "relay" and not (handlers.guild and handlers.guild[msgType]) then own = nil end
        if own and ns.Guild:IsMember(sender) then
            if AlreadySeen(sender, payload.n) then return end
            Comm.stats.received = Comm.stats.received + 1
            ns.Guild:NoteSeen(sender)
            if ns.Presence then ns.Presence:NoteAddon(sender) end -- they run La Taverne
            Dispatch("guild", msgType, sender, payload, protocol, #text, "ally")
            return
        end
        Comm.stats.rejected = Comm.stats.rejected + 1
        return
    end
    if not ns.Alliance:IsAllied(guild) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "rejected: guild not allied (" .. tostring(guild) .. ")", payload, "guild not allied")
        return
    end
    if ns.Guild:IsMember(sender) and not ns.Guild:IsMyGuild(guild) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "rejected: my guild's member says another guild", payload, "guild member posing")
        return
    end
    if AlreadySeen(sender, payload.n) then
        if not ns.IsMe(sender) then Trace("in", "ally", msgType, sender, #text, "copy, already seen (key change)", payload) end
        return
    end
    if ns.MockGuild then ns.MockGuild:NoteAlly(sender, guild) end
    Comm.stats.received = Comm.stats.received + 1
    -- Vouching: is the sender really in that guild? Held until we know, dropped if not.
    if ns.Vouch and not ns.Vouch.EXEMPT[msgType] then
        local passed = ns.Vouch:Gate(sender, guild, function() Dispatch("ally", msgType, sender, payload, protocol, #text) end,
            ns.Vouch.PASSIVE[msgType])
        if not ns.IsMe(sender) then
            if passed == nil then
                Trace("in", "ally", msgType, sender, #text, "held: checking their guild", payload)
            elseif passed == false then
                Trace("in", "ally", msgType, sender, #text, "dropped: their guild says no", payload, "denied sender")
            end
        end
        return
    end
    Dispatch("ally", msgType, sender, payload, protocol, #text)

end

-- Watching (Alliance.lua): on the alliance channel with a setup another character of mine saved,
-- outside the alliance. Only who's available to recruit is heard, from a guild of that setup,
-- in one part (they're small); everything else is dropped unread, so nothing reacts by sending.
-- Vouching: no question asked (it would be a message); what my characters saw decides, and a
-- recruiter seen in another guild is dropped.
local WATCH_TYPES = { RCT = true, RCT_OFF = true }
local function OnWatchAddon(prefix, message, sender)
    if prefix ~= ALLY_PREFIX or type(message) ~= "string" or type(sender) ~= "string" then return end
    if ns.IsMe(sender) or message:sub(1, 1) ~= "0" then return end
    local text = message:sub(2)
    local ok, protocol, msgType, payload = AceSerializer:Deserialize(text)
    if not ok or not WATCH_TYPES[msgType] or type(payload) ~= "table" then return end
    local guild = payload.g
    if not ns.Alliance:IsBorrowedGuild(guild) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "rejected: guild not allied (watching)", payload, "guild not allied")
        return
    end
    -- (a member of my own guild, outside the alliance, saying they recruit for an allied one)
    if ns.Guild:IsMember(sender) then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "rejected: my guild's member says another guild (watching)", payload, "guild member posing")
        return
    end
    if AlreadySeen(sender, payload.n) then return end
    if ns.Vouch and ns.Vouch:Peek(sender, guild) == "denied" then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", msgType, sender, #text, "dropped: seen in another guild (watching)", payload, "denied sender")
        return
    end
    Comm.stats.received = Comm.stats.received + 1
    Dispatch("ally", msgType, sender, payload, protocol, #text)
end

local function OnAllyAddon(prefix, message, distribution, sender, target, zoneChannelID, localID, channelName)
    if not ALLY_PREFIXES[prefix] then return end
    if distribution ~= "CHANNEL" then return end
    -- Held ones first, once my alliance channel is set up.
    if not replaying and #earlyAlly > 0 and channels.ally then ReplayAlly() end
    local role = ChannelRole(target, localID, channelName)
    if role == "watch" then
        OnWatchAddon(prefix, message, sender)
        return
    end
    local fromOurs = role == "ally" or role == "allyOld"
    Comm.lastAllyCheck = { target = target, localID = localID, channelName = channelName, ok = fromOurs }
    -- From a La Taverne alliance channel before mine is set up (just after login): held.
    if not fromOurs and not channels.ally and Early() then
        local name = type(channelName) == "string" and channelName ~= "" and channelName
        if not name and tonumber(localID) and tonumber(localID) > 0 then
            local _, n = GetChannelName(tonumber(localID))
            name = n
        end
        if type(name) == "string" and name:lower():match("^latavernea%w+$") then
            Hold(earlyAlly, { prefix, message, distribution, sender, target, zoneChannelID, localID, channelName }, sender)
            Trace("in", "ally", "?", sender, type(message) == "string" and #message or 0, "held: alliance channel not set up yet")
            return
        end
    end
    if not fromOurs then
        Comm.stats.rejected = Comm.stats.rejected + 1
        Trace("in", "ally", "?", sender, type(message) == "string" and #message or 0,
            "rejected: not from our channel (" .. tostring(channelName or target) .. ")", nil, "wrong channel")
        return
    end
    if type(message) ~= "string" or #message < 1 or type(sender) ~= "string" then return end
    if ns.IsMe(sender) then
        health.echoSeen, health.lastEcho = true, GetTime()
    elseif ns.Guild:IsMember(sender) then
        NoteAllyHeard(sender)
    end
    local mark, body = message:sub(1, 1), message:sub(2)
    if mark == "0" then
        OnAllyMessage(body, sender, prefix)
        return
    end
    -- Parts are put together per sender, per prefix, per channel (two channels during a key
    -- change) and per message letter.
    local slot = sender .. "#" .. prefix .. "#" .. tostring(localID) .. "#" .. body:sub(1, 1)
    body = body:sub(2)
    if mark == "1" then
        partial[slot] = { text = body, time = GetTime() }
    elseif mark == "2" or mark == "3" then
        local p = partial[slot]
        if not p or GetTime() - p.time > 30 then
            partial[slot] = nil
            Trace("in", "ally", "?", sender, #body, p and "part too late: message lost" or "part without its start: message lost",
                nil, "broken parts")
            return
        end
        p.text = p.text .. body
        p.time = GetTime()
        if mark == "3" then
            partial[slot] = nil
            OnAllyMessage(p.text, sender, prefix)
        end
    end
end
ns.On("CHAT_MSG_ADDON", OnAllyAddon)

-- The held messages, read again (once the roster is read, once my alliance channel is ready,
-- and a last time when the early minute is over).
-- One held message, read again; an error goes to the error report with its call stack, like a
-- message handled live, and the rest of the list goes on.
local function ReportError(err)
    local was = replaying
    replaying = false
    pcall(geterrorhandler(), err)
    replaying = was
end
local function Run(fn, ...)
    xpcall(fn, ReportError, ...)
end

-- Guild: the senders the roster knows now go through (in the order they came); the others stay
-- held until a later roster update, or the end of the early minute (final: all read, so the
-- unknown ones are rejected then).
function ReplayGuild(final)
    if #earlyGuild == 0 then return end
    local list, keep = earlyGuild, {}
    earlyGuild = {}
    replaying = true
    for _, m in ipairs(list) do
        if final or ns.Guild:IsMember(m[4]) then Run(OnGuildReceive, m[1], m[2], m[3], m[4]) else keep[#keep + 1] = m end
    end
    replaying = false
    for _, m in ipairs(earlyGuild) do keep[#keep + 1] = m end -- (none expected: held while replaying can't happen)
    earlyGuild = keep
end

-- Alliance: only once my alliance channel is set up. Still not set up when the early minute is
-- over (final: the Guild Info blocked that long, or no alliance any more): dropped and counted,
-- not kept (newer ones from the same players are rejected meanwhile: replayed later, the old ones
-- would bring old states back).
function ReplayAlly(final)
    if #earlyAlly == 0 then return end
    if not channels.ally then
        if final then
            Comm.stats.rejected = Comm.stats.rejected + #earlyAlly
            Comm:LogNote(#earlyAlly .. " held allied message(s) dropped: the alliance channel still isn't set up", "held, no alliance channel")
            earlyAlly = {}
        end
        return
    end
    local list = earlyAlly
    earlyAlly = {}
    replaying = true
    local stale = 0
    for _, m in ipairs(list) do
        -- From a La Taverne channel that isn't mine (the side left by a test mode switch, an old
        -- key): dropped with one note, not a "wrong channel" line each.
        if FromAllyChannel(m[5], m[7], m[8]) then Run(OnAllyAddon, unpack(m, 1, 8)) else stale = stale + 1 end
    end
    replaying = false
    if stale > 0 then
        Comm.stats.rejected = Comm.stats.rejected + stale
        Comm:LogNote(stale .. " held message(s) from a La Taverne channel not mine any more: dropped", "held from an old channel")
    end
end
Comm.ReplayHeldAlly = ReplayAlly -- (for JoinChannel, further up)
-- (Guild.lua rebuilds the roster on the same event, after this handler: checked a moment later.)
ns.On("GUILD_ROSTER_UPDATE", function()
    if #earlyGuild > 0 then
        C_Timer.After(0.5, function() if RosterRead() then ReplayGuild() end end)
    end
end)

-- Sandbox channel ----------------------------------------------------------------

-- Test mode: each test guild has its own hidden channel, from the LT:t line of its fake Guild
-- Info. No line, no channel: testers elsewhere never end up sharing one.
function Comm:JoinSandbox()
    if not loggedIn then return end
    local key = ns.Alliance:GetTestKey()
    if not key then
        self:LeaveChannel("sandbox")
        return
    end
    local name = ns.Alliance.TestChannelFor(key)
    local current = channels.sandbox
    if current and current.name ~= name then self:LeaveChannel("sandbox") end
    self:JoinChannel("sandbox", name, key)
end

-- Other listeners for "a channel is ready" (the window shows the alliance channel's state).
Comm.readyListeners = {}
-- My alliance channel ready: the allied messages held since login are read again.
table.insert(Comm.readyListeners, function(role) if role == "ally" then C_Timer.After(0, ReplayAlly) end end)
function Comm:OnReady(fn) self.readyListeners[#self.readyListeners + 1] = fn end

function Comm:IsLoggedIn()
    return loggedIn
end

-- Test mode: the log is always on from the start (still only the last LOG_MAX lines), so a
-- problem is there to copy without having thought of starting it. It can still be stopped.
function Comm:OnInit()
    if ns.Guild:IsSandbox() or (ns.db.dev and ns.db.dev.msgLogAlways) then self:SetLogging(true) end
end

function Comm:OnLogin()
    loadedAt = GetTime()
    C_Timer.After(EARLY_FOR + 1, function()
        ReplayGuild(true)
        ReplayAlly(true)
    end)
    C_ChatInfo.RegisterAddonMessagePrefix(PROBE_PREFIX)
    for prefix in pairs(ALLY_PREFIXES) do C_ChatInfo.RegisterAddonMessagePrefix(prefix) end
    self:RegisterComm(PREFIX, OnGuildReceive)
    self:RegisterComm(Comm.EXT_PREFIX, OnGuildReceive)
    C_Timer.After(JOIN_DELAY, function()
        loggedIn = true
        ns.Alliance:Refresh() -- joins the test guild channel and the alliance channel
    end)
    -- Watchdog: a channel that stopped being ready (dropped by the game, gone during a loading
    -- screen) joins again; before this it stayed "connecting" until a reload.
    C_Timer.NewTicker(15, function()
        for _, ch in pairs(channels) do Comm:Reconnect(ch) end
        Comm:CheckGhosts()
        Comm:CheckAllyHealth()
    end)
    -- The game's chat server drops and comes back ("You have been disconnected from..."): our
    -- channels can be left as ghosts then. Checked 15, 30 and 45 s after it's back. (Events that
    -- may not exist on every client: registered with care, on a frame of their own.)
    local chatServer = CreateFrame("Frame")
    for _, event in ipairs({ "CHAT_SERVER_DISCONNECTED", "CHAT_SERVER_RECONNECTED" }) do
        pcall(chatServer.RegisterEvent, chatServer, event)
    end
    chatServer:SetScript("OnEvent", function(_, event)
        if event == "CHAT_SERVER_DISCONNECTED" then
            Comm:LogNote("the game's chat server dropped")
            return
        end
        Comm:LogNote("the game's chat server is back: checking the channels")
        -- (the game joins its channels again first: checked a little later, two misses needed as always)
        for _, delay in ipairs({ 15, 30, 45 }) do C_Timer.After(delay, function() Comm:CheckGhosts() end) end
    end)
end

-- /taverne msglog: opens the message log window (on or off: its Recording box, or the Debug tab).
ns.commands.msglog = function()
    if ns.ShowMessageLog then ns.ShowMessageLog() end
end
