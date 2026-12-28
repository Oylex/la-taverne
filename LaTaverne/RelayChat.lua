-- The guild relay's chat job (Relay.lua elects one relay per guild and job; this file is what
-- the chat job does). Every candidate keeps the guild lines of the last minute (three in a
-- fight). The holder sends each line from its own queue (RCHAT), at most 8 at once then 1 a
-- second; for an author who runs La Taverne it waits 5 s for their own copy first. A line still
-- owed 8 s later while the holder isn't heard: the job is free, and the new holder sends the
-- owed lines (replay). A line the holder missed while relaying others: one of the others sends
-- it (gap fill). Receivers drop copies (AllyChat.lua).
local ADDON, ns = ...
ns.PerfMark("RelayChat")
local Relay = ns.Relay
local RelayChat = ns.NewModule("RelayChat", "chat")
local when = ns.WhenOn(RelayChat) -- (handlers registered only while the feature is on)
local L = ns.L
local core = Relay.core
local stats, jobs = core.stats, core.jobs
local Measure, MarkFree, Note, SendingPaused, Rank, MyKey, IsSecret, Fighting =
    core.Measure, core.MarkFree, core.Note, core.SendingPaused, core.Rank, core.MyKey, core.IsSecret, core.Fighting
local RP = Relay.RP
local PREFIX = ns.Comm.RELAY_PREFIX
local HOLDER_SILENT, HeardFrom = core.HOLDER_SILENT, core.HeardFrom

local OWN_COPY_WAIT = 5       -- the author runs La Taverne: wait this long for their own copy
local STALL_OWED = 8          -- a line owed this long (the holder not heard HOLDER_SILENT): stalled
local GAP_FILL = 15           -- a line owed this long while the holder relays others: missed
local BUFFER_AGE, BUFFER_MAX = 60, 40             -- guild lines kept
local BUFFER_AGE_FIGHT, BUFFER_MAX_FIGHT = 180, 100 -- in or just after my fight: lines wait longer
local COPY_WINDOW = 10        -- two copies of one line: their times differ by this much at most
local EARLY_COPY_KEEP = 30    -- a copy heard before the guild line itself: kept this long
local REFUSED_WAIT = 2        -- the game refused a line and its resend: sent again this much later
local REFUSED_MAX = 3         -- ... this many times at most (then the others' gap fill)
local BURST, REFILL = 8, 1    -- my own budget on the relay prefix: 8 at once, then 1 a second

-- buffer: my guild's lines, oldest first (not mine: AllyChat.lua sends those):
--   { author, akey, key (AllyChat.TextKey), text, class, guid, t (server time), seen, due
--     (GetTime when the holder owes it), runs (the author has La Taverne), covered, by, queued }
-- earlyCopies: copies heard before the guild line itself (the author's own copy is sent as they
-- type, so it often comes first): { akey, key, t, at, by }
-- queue: the lines I still have to send, as the holder.
local buffer, earlyCopies, queue = {}, {}, {}
local tokens, lastRefill = BURST, 0

-- A copy of this line: the same author, about then, my text or the text of the copy that already
-- covered it (copyKey, when it differed: UseLeftovers), so its other copies stay with it.
local function Matches(e, akey, key, t)
    return e.akey == akey and (e.key == key or e.copyKey == key) and math.abs((t or e.t) - e.t) <= COPY_WINDOW
end

-- The same author at about the same time, whatever the text: a copy's text can differ from
-- mine (the game's profanity filter changes the lines I get, not what the author typed). Only
-- when no line matches the text.
local function Near(e, akey, t)
    return e.akey == akey and math.abs((t or e.t) - e.t) <= COPY_WINDOW
end

local function CountCovered(e)
    if e.counted then return end -- (a refused line, sent again)
    e.counted = true
    if e.by == "author" then
        stats.byAuthor = stats.byAuthor + 1
    elseif not e.runs then
        if e.covered - e.due <= STALL_OWED then stats.onTime = stats.onTime + 1 else stats.late = stats.late + 1 end
    end
end

-- A copy of one of my guild's lines went out (the author's own, or a relay's): covered.
local function Cover(author, text, t, by)
    if IsSecret(author) or IsSecret(text) or type(author) ~= "string" or type(text) ~= "string" then return end
    local akey, key = ns.NameKey(author), ns.AllyChat.TextKey(text)
    if not key then return end
    t = tonumber(t)
    for _, e in ipairs(buffer) do
        if Matches(e, akey, key, t) then
            if not e.covered then
                e.covered, e.by = GetTime(), by
                CountCovered(e)
                return
            end
        end
    end
    for _, e in ipairs(buffer) do
        if Matches(e, akey, key, t) then -- a second copy of a covered line
            e.others = true
            return
        end
    end
    -- No line with this text (yet): kept. Its own line usually comes a moment later
    -- (TakeEarlyCopy); a copy still unmatched after that covers another line (UseLeftovers).
    earlyCopies[#earlyCopies + 1] = { akey = akey, key = key, t = t, at = GetTime(), by = by }
end

-- The guild line a copy was waiting for: only the same text. (Another text from the same author
-- may be a different line, typed just before; see UseLeftovers.)
local function TakeEarlyCopy(e)
    for i, c in ipairs(earlyCopies) do
        if Matches(e, c.akey, c.key, c.t) then
            table.remove(earlyCopies, i)
            return c.by
        end
    end
    return nil
end

-- A copy no guild line matched for LEFTOVER_AFTER: its text differs from mine (the game's
-- profanity filter changes the lines I get, not what the author typed). It covers the author's
-- oldest line still owed from about then. Only once it had time to meet its own line: earlier,
-- it could cover a different line of the same author (one whose own copy was lost) and that
-- line would never be passed on.
local LEFTOVER_AFTER = 2
local function UseLeftovers(now)
    local i = 1
    while i <= #earlyCopies do
        local c, used = earlyCopies[i], false
        if now - c.at >= LEFTOVER_AFTER then
            -- Another copy of a line a leftover already covered (the relay's and a gap fill, the
            -- author's and a relay's): it stays with that line, never covers the next one.
            for _, e in ipairs(buffer) do
                if Matches(e, c.akey, c.key, c.t) then
                    if not e.covered then
                        e.covered, e.by = now, c.by
                        CountCovered(e)
                    end
                    used = true
                    break
                end
            end
            if not used then
                for _, e in ipairs(buffer) do
                    if not e.covered and Near(e, c.akey, c.t) then
                        e.covered, e.by, e.copyKey = now, c.by, c.key
                        CountCovered(e)
                        used = true
                        break
                    end
                end
            end
        end
        if used then table.remove(earlyCopies, i) else i = i + 1 end
    end
end

local function Prune()
    local now = GetTime()
    local lastFight = core.LastFight()
    local inFight = Fighting() or (lastFight and now - lastFight < BUFFER_AGE_FIGHT)
    local age, max = inFight and BUFFER_AGE_FIGHT or BUFFER_AGE, inFight and BUFFER_MAX_FIGHT or BUFFER_MAX
    UseLeftovers(now)
    while #buffer > 0 and (#buffer > max or now - buffer[1].seen > age) do
        local e = table.remove(buffer, 1)
        -- (Still in my queue as the relay: not lost yet, Pump sends it or counts it.)
        if not e.covered and not e.runs and not e.queued then stats.lost = stats.lost + 1 end
    end
    while #earlyCopies > 0 and now - earlyCopies[1].at > EARLY_COPY_KEEP do table.remove(earlyCopies, 1) end
end

local function QueueDue()
    local now = GetTime()
    for _, e in ipairs(buffer) do
        if not e.covered and not e.queued and e.due <= now and (e.again or 0) <= now then
            e.queued = true
            queue[#queue + 1] = e
        end
    end
    if #queue > stats.maxQueue then stats.maxQueue = #queue end
    local report = jobs.chat.report
    if #queue > report.maxq then report.maxq = #queue end
end

local function Refill()
    local now = GetTime()
    tokens = math.min(BURST, tokens + (now - lastRefill) * REFILL)
    lastRefill = now
end

-- Messages a line costs: about 140 bytes go with any text (names, fields), and a message holds
-- 240 (Comm.lua's parts): a longer line is two.
local function Cost(e)
    return #e.text > 90 and 2 or 1
end

-- The game refused my line for good (the alliance channel busy: a login's burst of answers there), and
-- nobody else passed it on meanwhile: still owed, I send it again a moment later. (Taken as sent, the
-- allied guilds only got it once another player saw it missing: GAP_FILL, or never.)
local function GiveBack(e)
    if not jobs.chat.holding or e.by ~= "me" or e.others then return end
    e.refused = (e.refused or 0) + 1
    if e.refused > REFUSED_MAX then return end
    e.covered, e.by = nil, nil
    e.again = GetTime() + REFUSED_WAIT
end

-- One line to the allied guilds. waiting: lines still in my queue after it (q). gapFill: I'm
-- not the holder, it missed this one.
local function SendLine(e, waiting, gapFill)
    local payload = { a = e.author, m = e.text, c = e.class, id = e.guid, t = e.t, q = waiting or 0, rp = RP,
        gf = gapFill and 1 or nil }
    local resent = false
    local function OnSent(ok, code)
        if ok == "resent" then
            resent = true
        elseif not ok and (resent or code ~= ns.Comm.CHANNEL_THROTTLE) then
            GiveBack(e)
        end
    end
    if not ns.Comm:SendAlly("RCHAT", payload, "ALERT", true, PREFIX, true, OnSent) then return false end
    Measure("RCHAT", "chat", ns.Comm.lastSend.parts, ns.Comm.lastSend.bytes)
    local now = GetTime()
    if not e.covered then
        e.covered, e.by = now, "me"
        CountCovered(e)
    end
    stats.sent = stats.sent + 1
    if gapFill then stats.gapFills = stats.gapFills + 1 end
    local wait = math.max(0, now - e.due)
    stats.waitTotal = stats.waitTotal + wait
    if wait > stats.waitMax then stats.waitMax = wait end
    -- The beacon's report: what I sent as the relay (not a gap fill for another one).
    if jobs.chat.holding then
        local report = jobs.chat.report
        report.sent = report.sent + 1
    end
    return true
end

-- Send what's owed, as the holder, within my budget. Nothing during the lockdown: the lines wait.
local function Pump()
    if not jobs.chat.holding then
        for _, e in ipairs(queue) do e.queued = nil end
        wipe(queue)
        return
    end
    QueueDue()
    if #queue == 0 or SendingPaused() or not ns.Comm:IsAllyReady() then return end
    Refill()
    local now = GetTime()
    while #queue > 0 and tokens >= Cost(queue[1]) do
        local e = table.remove(queue, 1)
        e.queued = nil
        -- Still owed (someone else may have covered it meanwhile), and not too old.
        if not e.covered and now - e.seen <= BUFFER_AGE_FIGHT then
            if not SendLine(e, #queue) then
                e.queued = true
                table.insert(queue, 1, e)
                break
            end
            tokens = tokens - Cost(e)
        elseif not e.covered and not e.runs then
            stats.lost = stats.lost + 1
        end
    end
end

-- A line in my guild's chat (CHAT_MSG_GUILD; test mode: the test guild's chat).
function Relay:GuildLine(author, text, class, guid)
    if IsSecret(author) or IsSecret(text) or type(author) ~= "string" or type(text) ~= "string" then return end
    if text == "" or ns.IsMe(author) or not ns.Alliance:IsActive() then return end
    -- A |K...|k code (a Discord line the check below missed): only my client can draw it as words.
    -- (A "|" typed by a player comes as "||": not a code.)
    if text:gsub("||", ""):find("|K", 1, true) then return end
    if IsSecret(guid) or type(guid) ~= "string" then guid = nil end
    local key = ns.AllyChat.TextKey(text)
    if not key then return end
    if type(class) ~= "string" then
        local member = ns.Guild:GetMember(author)
        class = member and member.class or nil
    end
    local now = GetTime()
    local runs = ns.Presence:RunsAddon(author)
    local e = { author = author, akey = ns.NameKey(author), key = key, text = text, class = class, guid = guid,
        t = GetServerTime(), seen = now, due = now + (runs and OWN_COPY_WAIT or 0), runs = runs }
    local by = TakeEarlyCopy(e)
    if by then
        e.covered, e.by = now, by
        CountCovered(e)
    end
    buffer[#buffer + 1] = e
    stats.lines = stats.lines + 1
    if not runs then stats.needed = stats.needed + 1 end
    Prune()
    if jobs.chat.holding then Pump() end
end

-- Gap fill: how long a watcher waits past GAP_FILL. By tier, then spread over 6 s by rank: the
-- watchers check once a second, the first one's line must reach the others before their turn.
local function GapDelay(job, tier)
    return tier * 3 + (Rank(MyKey(), job) % 1000) / 1000 * 6
end

-- Watching the holder (not me), every second: stalled, or missed a line?
-- - A line still owed while the holder is silent: it may be gone, the job is free (a stall
--   election, void if it's heard again). Once per line: a holder that answers the election but
--   still doesn't send that line only missed it, a new election wouldn't change that.
-- - Missed: the holder has nothing waiting but relays later lines (or answered the stall
--   election), and not this one. One of us sends it, by tier and rank (the others hear it and
--   drop theirs), the holder keeps the job.
-- The holder's own lines are its to share as their author, like anyone's: never owed by the relay.
local function WatchChat(job, st, tier)
    local h = st.holder
    local now = GetTime()
    for _, e in ipairs(buffer) do
        if not e.covered and e.akey ~= h.key then
            local owed = now - e.due
            if not e.stalled and owed >= STALL_OWED and now - h.heard >= HOLDER_SILENT then
                e.stalled = true
                stats.stalls = stats.stalls + 1
                MarkFree(job, true, format("%s silent with a line owed %d s", h.name, math.floor(owed)))
                return
            end
            if tier and owed >= GAP_FILL + GapDelay(job, tier) and (h.q or 0) == 0
                and (e.stalled or (h.lastLine and h.lastLine > e.seen)) and not SendingPaused() then
                Refill()
                if tokens >= Cost(e) and SendLine(e, 0, true) then
                    tokens = tokens - Cost(e)
                    Note("%s missed a line from %s: sent it", h.name, e.author)
                end
            end
        end
    end
end

-- (the job is the election's only while the feature is on)
function RelayChat:OnEnable()
    Relay:RegisterJob({
        name = "chat", cap = "c1", offset = 0, prefix = PREFIX,
        -- (shared guild chat turned off: not my guild's chat to carry)
        canDo = function()
            if not ns.AllyChat.Enabled() then return "chat" end
        end,
        onTake = function()
            if not ns.db.relay.told then
                ns.db.relay.told = true
                ns.Print(L["You're relaying your guild's chat to the allied guilds, for the members without La Taverne. You can turn this off in Options."])
            end
            Pump() -- the owed lines first (replay)
        end,
        onRelease = function() Pump() end, -- (empties the queue)
        watch = WatchChat,
        beforeTick = Prune,
        tick = Pump,
        fightOver = Pump,
        onLogin = function() lastRefill = GetTime() end,
        State = function()
            local owed = 0
            for _, e in ipairs(buffer) do
                if not e.covered then owed = owed + 1 end
            end
            return { kept = #buffer, owed = owed, queue = #queue, tokens = tokens, burst = BURST, stallOwed = STALL_OWED }
        end,
    })
end

-- The authors' own copies and the relay's lines, from my guild: covered.
when.On("CHAT", function(sender, p, isSelf)
    if isSelf then return end
    Cover(sender, p.m, p.t, "author")
end)

when.On("RCHAT", function(sender, p, isSelf)
    if isSelf then return end
    Relay:NoteProtocol(p.rp, true)
    HeardFrom("chat", ns.NameKey(sender), p.q, true)
    if type(p.a) == "string" then Cover(p.a, p.m, p.t, "relay") end
end)

-- Test mode: the test guild's chat stands in for the real guild chat (never read then). as: a
-- test guild member without La Taverne said it (/taverne dev say), the sender only typed it.
when.On("GCHAT", function(sender, p, isSelf)
    if isSelf or not ns.Guild:IsSandbox() then return end
    if p.as ~= nil then
        Relay:GuildLine(p.as, p.m, p.c, nil)
    else
        Relay:GuildLine(sender, p.m, p.c, p.id)
    end
end)

-- A line from the guild's linked Discord (discordInfo, the event's 18th value: a userID other than
-- 0, the game's own test): its text is a |K...|k code that only my guild's players see as words
-- (the game draws them, Lua only gets the code). The allied guilds would see the code itself: not
-- passed on.
when.Event("CHAT_MSG_GUILD", function(text, author, _, _, _, _, _, _, _, _, _, guid, _, _, _, _, _, discordInfo)
    if ns.Guild:IsSandbox() then return end
    -- In a chat lockdown the event's values are hidden: GuildLine would drop the line anyway, and
    -- reading a hidden discordInfo's field could error (stopping the other guild chat handlers).
    if IsSecret(text) or IsSecret(discordInfo) then return end
    if type(discordInfo) == "table" and issecrettable and issecrettable(discordInfo) then return end
    if type(discordInfo) == "table" and not IsSecret(discordInfo.userID)
        and discordInfo.userID ~= nil and discordInfo.userID ~= 0 then
        return
    end
    Relay:GuildLine(author, text, nil, guid)
end)
