local ADDON, ns = ...
ns.PerfMark("Schedule")

-- Scheduled groups: groups posted for later (up to a week ahead), with sign-ups. A group can
-- repeat every week, on one or several weekdays.
--
-- There's no server: every La Taverne that saw a scheduled group keeps a copy (saved), and the
-- copies are kept in step peer to peer, so a group stays listed while its leader is offline.
--
--   version   what a group is at one moment: { rev, hash, d = data }. Only the leader (or the
--             co-leader the leader named) makes a new one, with rev + 1. The hash is over the data,
--             so "the same version" means the same content, not just the same number.
--   cancel    a version too (d.cancelled): it spreads like any other, so a copy kept by someone who
--             was offline never brings a cancelled group back.
--   trust     a version is confirmed when it came from the leader themselves (the game gives the
--             sender's name), or when two different players say they got it from the leader
--             directly (fl). Anything else is "last known": shown, marked not confirmed. A newer
--             version that isn't confirmed never replaces a confirmed one (pend, shown aside).
--   weekly    d.rep: the first week's dates, as offsets from d.start (0 first). Each date comes back
--             every week; everyone works the next one out from these, so it goes on while the
--             leader is offline. The leader's (or co-leader's) addon moves d.start on to the next
--             week once a date is over; a group nobody moved for 4 weeks is dropped.
--             Known limit: dates are a week apart in server time, so after a daylight saving
--             change a weekly group shows an hour off on clocks that changed (the leader sets
--             its time again). Players stay
--             from week to week: a player says "not this week" (out) or "late" for one date, and
--             the leader can call off one date (off).
--
-- Messages (new types: older versions have no handler and drop them):
--   SCH       a version: { id, rev, h, d, fl }. From the leader on every change; from others in
--             answer to a sync. Answers go to everyone, so a player holding an older version hears
--             the newer one too.
--   SCH_SYNC  "I just logged in", with what I hold: { have = { "id:rev:hash", ... } }. Others
--             answer only with what's newer or missing (or the winner of a conflict they missed:
--             the same rev, a higher hash), after a random delay, and stay quiet once two answers
--             for it came. Up to date = no answer at all.
--             A version's data with fields this version doesn't know (a newer version's) is kept
--             and sent on as it came (raw), and a change made here keeps them; data too big or
--             too deep is dropped.
--   SCH_SIGN  a sign-up or a withdrawal, addressed to the leader: { id, to, op, roles, c, l, late,
--             out, sn, tr, at }. at: when I made the change (the roster keeps it as the entry's "a";
--             a withdrawal's goes to the group's "gone" list). tr: the timeRev of the time I said yes to (Sign up, I'm coming):
--             "late" and "not this week" send it unchanged, so they don't confirm a new time. Kept and sent again (when the leader is heard) until acknowledged. The
--             co-leader takes it when the leader is offline.
--   SCH_ACK   the receipt: { id, to, op, sn, full }. sn: the sign-up's serial (SCH_SIGN's sn, a number
--             that grows with each change of mine), so a late receipt for an earlier change
--             doesn't pass for the latest one (from older versions: no sn, op alone; not n: Comm's alliance messages use it).
--             full: the roster is full, the sign-up wasn't taken (it's sent again later; older
--             versions read it as a plain receipt).
--             at: this leader's addon keeps "at" on the roster. Then my addon, on any PC, checks a
--             while later: the roster behind my change, it was lost (sent again); ahead of it, or
--             withdrawn since, it was changed on my other PC (the roster says).
-- Everything goes to the guild and, when there is one, to the Guild Alliance (allied guilds count
-- as the guild for groups). Test mode: Comm sends "guild" messages to the test channel instead.
--
-- Saved: ns.db.sched[world], world = my guild (with "test:" in test mode, so real and test never
-- mix): { recs = { [id] = rec }, signups = { [character] = { [id] = signup } },
-- reminded = { [character] = ... }, notes = { [character] = { [id] = what I last saw } } }.
local Schedule = ns.NewModule("Schedule", "groupfinder")

local WEEK = 7 * 24 * 3600
local AHEAD_MAX = WEEK            -- how far ahead a group can be planned
local DST_SLACK = 3600            -- a weekly date on today's weekday, a week ahead, can be an hour more
                                  -- across a daylight saving change
local KEEP_AFTER = 2 * 3600       -- a group is dropped this long after its start time
local ROLL_STOP = 4 * WEEK        -- a weekly group nobody moved on for this long is dropped
local MAX_RECS = 300              -- copies kept at most (the oldest starts go first)
local MAX_ROSTER = 60
local MAX_DATES = 8               -- dates in a "not this week" or "called off" list
local NOTE_MAX = 250
local TITLE_BYTES = 80
local WITNESSES = 2               -- players who saw it from the leader, to confirm a copy
local WIRE_DEPTH = 6              -- tables in tables, at most, in a version's data as it comes
local WIRE_MAX = 32768            -- bytes, about, of a version's data as it comes
local RAW_EXTRA = 2048            -- bytes, about, a newer version's fields may add to what I keep
local ANSWER_MIN, ANSWER_WINDOW = 1, 6  -- delay before answering a sync (s): AnswerDelay
local ANSWER_CROWD = 100          -- players who may answer at once, about: the more, the later most of them wait
local ANSWER_LEADER = 3           -- the leader is online: the others leave them this long to answer first (s)
local ANSWER_SECOND_HAND = 2      -- my copy didn't come from the leader: those whose did go first (s)
local HEARD_FOR = 15              -- versions heard this recently count for the number of my next one (s)
local LEADER_RECHECK = 180        -- sign-ups not acknowledged: tried again this often while the leader is online
local REMIND_BEFORE = 600         -- the first reminder, this long before the start (s)
local START_WINDOW = 1800         -- not started this long after its start: the date is over (s)
local REMIND_EVERY = 20           -- reminders checked this often (s)
local OVERLAP = 2 * 3600          -- two planned groups closer than this: asked before being in both
local RAID_OVERLAP = 4 * 3600     -- the same when one of them is a raid (it lasts longer)
local LEAD_WAIT = 300             -- the leader this late (and not seen offline): a player can take the lead
local LEAD_STEP = 60              -- then one more minute per accepted player before me on the roster
local RESYNC_MIN = 60             -- after a chat lockdown: asked again at most this often (s)
local CATCH_UP = 90               -- after login, changes are gathered this long, then shown at once (s)
local LIVE_EARLY = 6 * 3600       -- a live group for a planned one counts for a date at most this far ahead
local REV_AHEAD = 100             -- a new version numbered past others heard, at most this far past mine
local CANDS = 8                  -- versions waiting to be confirmed, kept at once for a group
local BEHIND_WAIT = 120          -- my copy behind one heard (not confirmed): changes wait this long for it (s)
local LOST_AFTER = 120           -- my sign-up acknowledged this long ago, the roster still behind it: sent again (s)
local GONE_MAX = 20              -- players who withdrew, kept on the group (when), so their other PC knows
local SKEW = 5                   -- change times this close: the same moment (two PCs' clocks differ a little) (s)

Schedule.WEEK = WEEK
Schedule.AHEAD_MAX = AHEAD_MAX
Schedule.KEEP_AFTER = KEEP_AFTER
Schedule.NOTE_MAX = NOTE_MAX
Schedule.START_WINDOW = START_WINDOW
Schedule.OVERLAP = OVERLAP
Schedule.LIVE_EARLY = LIVE_EARLY

local floor = math.floor

local callbacks = {}
function Schedule:OnChange(fn) callbacks[#callbacks + 1] = fn end
local Notice -- (below: what changed for me, told once)
local function Changed()
    Notice()
    for _, fn in ipairs(callbacks) do fn() end
end

local function MyKey() return ns.NameKey(ns.FullName("player")) end

-- Saved data -----------------------------------------------------------------------------------

-- real: the real guild's groups even in test mode (their reminders still show, as chat lines).
local function World(real)
    local guild
    if real then guild = GetGuildInfo("player") else guild = ns.Guild:SavedName() end
    if not guild or guild == "" then return nil end
    local key = (ns.Guild:IsSandbox() and not real and "test:" or "") .. guild:lower()
    ns.db.sched = ns.db.sched or {}
    local w = ns.db.sched[key]
    if not w then
        w = { recs = {}, signups = {} }
        ns.db.sched[key] = w
    end
    return w
end

local function MySignups()
    local w = World()
    if not w then return nil end
    local me = MyKey()
    w.signups[me] = w.signups[me] or {}
    return w.signups[me]
end

-- Content hash -----------------------------------------------------------------------------------

-- One string for a value, the same on every client: keys sorted, types marked.
local function Canon(v, out)
    local t = type(v)
    if t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "number" then
        out[#out + 1] = "n" .. format("%.0f", v) .. ";"
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    elseif t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            out[#out + 1] = "k" .. #k .. ":" .. k
            local x = v[k]
            if x == nil then x = v[tonumber(k)] end
            Canon(x, out)
        end
        out[#out + 1] = "}"
    else
        out[#out + 1] = "_"
    end
    return out
end

-- djb2 over the canonical string: 8 hex digits. Not cryptographic: it only tells two contents apart.
local function Hash(d)
    local s = table.concat(Canon(d, {}))
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 4294967296 end
    return format("%08x", h)
end
Schedule.Hash = Hash

-- The bytes left of budget once v is counted (about its canonical size), or nil when it's over
-- budget or nests deeper than depth tables. Checked before hashing what comes from the wire.
local function Bounded(v, depth, left)
    local t = type(v)
    if t == "table" then
        if depth <= 0 then return nil end
        left = left - 2
        for k, x in pairs(v) do
            left = left - #tostring(k) - 4
            if left < 0 then return nil end
            left = Bounded(x, depth - 1, left)
            if not left then return nil end
        end
    elseif t == "string" then
        left = left - #v - 4
    else
        left = left - 12
    end
    return left >= 0 and left or nil
end

-- Checking what arrives ------------------------------------------------------------------------

local function CleanText(text, maxBytes)
    if type(text) ~= "string" then return nil end
    text = text:gsub("|", ""):gsub("[%c]", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if #text > maxBytes then text = text:sub(1, maxBytes):gsub("[\192-\255][\128-\191]*$", "") end
    return text ~= "" and text or nil
end

local function Name(n)
    return type(n) == "string" and #n <= 48 and n:find("%S") and not n:find("|", 1, true) and n or nil
end

local function Int(v, lo, hi)
    v = tonumber(v)
    return v and v == floor(v) and v >= lo and v <= hi and v or nil
end

local ROLE_SET = { TANK = true, HEALER = true, DAMAGER = true }
local STATUS_SET = { waiting = true, accepted = true, backup = true, declined = true }

local function CleanRoles(list)
    if type(list) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, r in ipairs(list) do
        if ROLE_SET[r] and not seen[r] then
            seen[r] = true
            out[#out + 1] = r
        end
    end
    table.sort(out)
    return #out > 0 and out or nil
end

-- A list of whole numbers in lo..hi: sorted, each once, at most max. nil when empty.
local function CleanInts(list, lo, hi, max)
    if type(list) ~= "table" then return nil end
    local out, seen = {}, {}
    for _, v in ipairs(list) do
        v = Int(v, lo, hi)
        if v and not seen[v] then
            seen[v] = true
            out[#out + 1] = v
        end
    end
    table.sort(out)
    while #out > max do table.remove(out, 1) end -- (the oldest dates go first)
    return #out > 0 and out or nil
end

-- A weekly group's first-week offsets: 0 first, each under a week.
local function CleanRep(list)
    local rep = CleanInts(list, 0, WEEK - 1, 7)
    if not rep or rep[1] ~= 0 then return nil end
    return rep
end

local function Has(list, v)
    for _, x in ipairs(list or {}) do
        if x == v then return true end
    end
    return false
end

-- A version's data from the wire (or made here): known fields only, each checked. nil when it
-- isn't a scheduled group at all. The hash is taken on what this returns.
local function CleanData(d)
    if type(d) ~= "table" then return nil end
    local leader = Name(d.leader)
    local start = Int(d.start, 1, 4e9)
    if not leader or not start then return nil end
    if d.cancelled then
        return { leader = leader, start = start, cancelled = true, title = CleanText(d.title, TITLE_BYTES),
            dungeon = type(d.dungeon) == "string" and #d.dungeon <= 20 and d.dungeon or nil,
            rep = CleanRep(d.rep) }
    end
    local out = {
        leader = leader,
        start = start,
        rep = CleanRep(d.rep),
        off = CleanInts(d.off, 1, 4e9, MAX_DATES),
        co = Name(d.co),
        dungeon = type(d.dungeon) == "string" and #d.dungeon <= 20 and d.dungeon or nil,
        title = CleanText(d.title, TITLE_BYTES),
        zone = Int(d.zone, 1, 99999),
        note = CleanText(d.note, NOTE_MAX),
        size = Int(d.size, 2, 40),
        timeRev = Int(d.timeRev, 0, 1e6) or 0,
        started = Int(d.started, 1, 4e9),
        newbies = d.newbies and true or nil,
        discord = d.discord and true or nil,
        dc = CleanText(d.dc, 40),
    }
    if not out.dungeon then return nil end
    if not out.rep then out.off = nil end
    if type(d.comp) == "table" then
        out.comp = { TANK = Int(d.comp.TANK, 0, 40) or 0, HEALER = Int(d.comp.HEALER, 0, 40) or 0,
            DAMAGER = Int(d.comp.DAMAGER, 0, 40) or 0 }
    end
    local roster = {}
    if type(d.roster) == "table" then
        local n = 0
        for _, e in ipairs(d.roster) do
            local name = type(e) == "table" and Name(e.n)
            if name and STATUS_SET[e.s] and n < MAX_ROSTER then
                n = n + 1
                roster[n] = { n = name, s = e.s, r = ROLE_SET[e.r] and e.r or nil, roles = CleanRoles(e.roles),
                    c = type(e.c) == "string" and #e.c <= 16 and e.c or nil, l = Int(e.l, 1, 100),
                    t = Int(e.t, 0, 1e6), late = Int(e.late, 1, 4e9),
                    out = CleanInts(e.out, 1, 4e9, MAX_DATES), a = Int(e.a, 1, 4e9) }
            end
        end
    end
    out.roster = roster
    -- Who withdrew lately, and when (their sign-up's time): their other PC, with an older
    -- sign-up, then knows it was withdrawn, not lost.
    if type(d.gone) == "table" and not out.cancelled then
        local gone = {}
        for _, g in ipairs(d.gone) do
            local name = type(g) == "table" and Name(g.n)
            local a = name and Int(g.a, 1, 4e9)
            if a and #gone < GONE_MAX then
                gone[#gone + 1] = { n = name, a = a, w = Int(g.w, 1, 4e9) }
            end
        end
        out.gone = #gone > 0 and gone or nil
    end
    -- Declined players who withdrew: signing up again, they're back declined.
    if type(d.nope) == "table" and not out.cancelled then
        local nope = {}
        for _, n in ipairs(d.nope) do
            local name = Name(n)
            if name and #nope < MAX_ROSTER then nope[#nope + 1] = name end
        end
        out.nope = #nope > 0 and nope or nil
    end
    return out
end

-- The fields CleanData knows. Any other is a newer version's: kept as it came, and passed on.
local KNOWN = { leader = true, start = true, rep = true, off = true, co = true, dungeon = true, title = true,
    zone = true, note = true, size = true, comp = true, timeRev = true, started = true, newbies = true,
    discord = true, dc = true, roster = true, cancelled = true, gone = true, nope = true }
local KNOWN_GONE = { n = true, a = true, w = true }
local KNOWN_ENTRY = { n = true, s = true, r = true, roles = true, c = true, l = true, t = true, late = true, out = true, a = true }

-- clean (CleanData's) with the fields it doesn't know taken back from src (the group's and each
-- roster entry's, matched by name), so a change made here doesn't drop a newer version's fields.
-- nil when src has none.
local function WithExtras(clean, src)
    if clean.cancelled or type(src) ~= "table" then return nil end
    local top, any = {}, false
    for k, x in pairs(src) do
        if not KNOWN[k] then top[k], any = x, true end
    end
    local byName = {}
    if type(src.roster) == "table" then
        for _, e in ipairs(src.roster) do
            local name = type(e) == "table" and Name(e.n)
            if name then byName[ns.NameKey(name)] = e end
        end
    end
    local roster = {}
    for i, e in ipairs(clean.roster or {}) do
        local copy = e
        local from = byName[ns.NameKey(e.n)]
        for k, x in pairs(from or {}) do
            if not KNOWN_ENTRY[k] then
                if copy == e then
                    copy = {}
                    for kk, xx in pairs(e) do copy[kk] = xx end
                end
                copy[k], any = x, true
            end
        end
        roster[i] = copy
    end
    -- (the same for those who withdrew, matched by name)
    local gone
    if type(clean.gone) == "table" and type(src.gone) == "table" then
        local from = {}
        for _, g in ipairs(src.gone) do
            local name = type(g) == "table" and Name(g.n)
            if name then from[ns.NameKey(name)] = g end
        end
        gone = {}
        for i, g in ipairs(clean.gone) do
            local copy = g
            for k, x in pairs(from[ns.NameKey(g.n)] or {}) do
                if not KNOWN_GONE[k] then
                    if copy == g then
                        copy = {}
                        for kk, xx in pairs(g) do copy[kk] = xx end
                    end
                    copy[k], any = x, true
                end
            end
            gone[i] = copy
        end
    end
    if not any then return nil end
    local out = {}
    for k, x in pairs(clean) do out[k] = x end
    for k, x in pairs(top) do out[k] = x end
    out.roster = roster
    out.gone = gone or out.gone
    return out
end

-- Dates ----------------------------------------------------------------------------------------

-- The group's places: its size, or its dungeon's.
local function Size(d)
    return d.size or (ns.DungeonSize and ns.DungeonSize(d.dungeon)) or 5
end
Schedule.Size = Size

-- The first date of each weekday, at or after now - START_WINDOW (a date counts until it's over).
local function Upcoming(d, now)
    local list = {}
    for _, off in ipairs(d.rep or { 0 }) do
        local o = d.start + off
        if d.rep and o + START_WINDOW <= now then
            o = o + (floor((now - START_WINDOW - o) / WEEK) + 1) * WEEK
        end
        list[#list + 1] = o
    end
    table.sort(list)
    return list
end

-- The date the group is about now: a one-off group's start; a weekly group's next date not over,
-- not started, not called off. ignoreLive: a date started by a player taking the lead still counts.
local function NextDate(rec, now, ignoreLive)
    local d = rec.cur.d
    if not d.rep then return d.start end
    now = now or GetServerTime()
    local best
    for _, o in ipairs(Upcoming(d, now)) do
        for _ = 1, 5 do
            if o == d.started or Has(d.off, o) or (not ignoreLive and o == rec.liveSeen) then
                o = o + WEEK
            else
                break
            end
        end
        if not best or o < best then best = o end
    end
    return best
end

function Schedule:When(rec, now)
    return rec and rec.cur and NextDate(rec, now) or nil
end

-- The date a live group listed for this planned group now is for: a live group counts for a
-- date from LIVE_EARLY before it (Groups:ForPlan). A weekly group's first date not over yet,
-- started or not; a one-off group's start.
function Schedule:LiveFrom(rec, now)
    local d = rec and rec.cur and rec.cur.d
    if not d then return nil end
    return Upcoming(d, now or GetServerTime())[1] - LIVE_EARLY
end

-- The date starting (or to start) now, to start it: a weekly group's first date not over and
-- not called off, even marked started (its live group may have fallen apart); a one-off group's
-- start. nil: none (a one-off group over).
function Schedule:StartingDate(rec, now)
    local d = rec and rec.cur and rec.cur.d
    if not d then return nil end
    -- (a one-off group past its start window is over: nothing to start)
    if not d.rep then return (now or GetServerTime()) < d.start + START_WINDOW and d.start or nil end
    local best
    for _, o in ipairs(Upcoming(d, now or GetServerTime())) do
        for _ = 1, 5 do
            if Has(d.off, o) then o = o + WEEK else break end
        end
        if not best or o < best then best = o end
    end
    return best
end

function Schedule:IsWeekly(rec)
    return rec and rec.cur and rec.cur.d.rep ~= nil or false
end

-- A weekly group's dates of one week, the next first (for "every Tuesday and Thursday").
function Schedule:WeekDates(rec)
    local d = rec and rec.cur and rec.cur.d
    if not d then return {} end
    return Upcoming(d, GetServerTime())
end

-- Over: a one-off group started, or past its time. A weekly group is never over (its next date
-- comes), until it's dropped.
function Schedule:IsOver(rec, now)
    local d = rec and rec.cur and rec.cur.d
    if not d then return true end
    if d.rep then return false end
    now = now or GetServerTime()
    -- (a live group seen for this start: a group moved to a new time since isn't over)
    return d.started == d.start or rec.liveSeen == d.start or now >= d.start + START_WINDOW
end

-- A cancelled group stays in my list this long after I first see it cancelled (even if I missed
-- the cancel: seen at my next login), then only its record stays, for the sync.
local CANCEL_SHOWN = 30 * 60
Schedule.CANCEL_SHOWN = CANCEL_SHOWN

-- Is this cancelled group still worth showing? Marks when I first saw it cancelled (local, kept).
function Schedule:CancelShown(rec, now)
    local d = rec and rec.cur and rec.cur.d
    if not (d and d.cancelled) then return true end
    now = now or GetServerTime()
    rec.cancelSeen = rec.cancelSeen or now
    return now < rec.cancelSeen + CANCEL_SHOWN
end

-- Versions and trust ---------------------------------------------------------------------------

-- rec = { id, cur = version, pend = version or nil, heard = { [rev..hash] = { at, n } },
--         cands = { [rev:hash] = version } (waiting to be confirmed, each its own witnesses; pend is
--         the newest of them, shown; kept until the next login)
--         liveSeen = a date I saw started (a live group listed for it),
--         cancelSeen = when I first saw it cancelled (in my list) }
-- version = { rev, hash, d, conf = true when confirmed, fl = I got it from the leader myself,
--             wit = { [sender key] = true } (players who said they got it from the leader) }

local function Leads(d, sender)
    local k = ns.NameKey(sender)
    return k == ns.NameKey(d.leader) or (d.co ~= nil and k == ns.NameKey(d.co))
end

local function Same(a, b) return a and b and a.rev == b.rev and a.hash == b.hash end

local function Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

-- raw: the data as it came, when it holds fields this version doesn't know (a newer version's):
-- sent on as it came, so the newer ones still find their hash.
local function NewVersion(rev, hash, d, raw) return { rev = rev, hash = hash, d = d, wit = {}, raw = raw } end

-- Is this sender allowed to make the group's versions? The leader, or the co-leader named in the
-- confirmed version I hold (a version naming its own co-leader proves nothing).
local function FromLeader(rec, d, sender)
    if ns.NameKey(sender) == ns.NameKey(d.leader) then return true end
    local base = rec and rec.cur
    return base ~= nil and base.conf and Leads(base.d, sender) or false
end

local function Witness(v, sender, fl, fromLeader)
    if fromLeader then
        v.conf, v.fl = true, true
    elseif fl then
        v.wit[ns.NameKey(sender)] = true
        if Count(v.wit) >= WITNESSES then v.conf = true end
    end
end

-- One answer heard for this version (the sync and correction answers count them), once per
-- player: an answer comes on the guild and the alliance channels both. The leader's own counts as
-- enough: nobody needs to answer after it. Times are server time: rec.heard is saved, and the
-- game's GetTime starts again from the PC's boot.
-- answered: the same, for this session's sync answers: who sent which version of a group last, and
-- when (GetTime). An answer only helps the askers who were there to hear it: what counts is what was
-- heard since the last of them asked (AnsweredSince), however long my own answer waits.
local answered = {} -- [id] = { key = "rev:hash", who = { [player] = { at, weight } } }
local function Heard(rec, rev, hash, weight, sender)
    local a = answered[rec.id]
    if not a or a.key ~= rev .. ":" .. hash then
        a = { key = rev .. ":" .. hash, who = {} }
        answered[rec.id] = a
    end
    a.who[sender and ns.NameKey(sender) or "?"] = { at = GetTime(), weight = weight or 1 }
    rec.heard = rec.heard or {}
    local k = rev .. ":" .. hash
    local h = rec.heard[k]
    -- (old entries dropped: it's saved, and would only grow)
    for k2, h2 in pairs(rec.heard) do
        if k2 ~= k and (type(h2) ~= "table" or not tonumber(h2.at) or GetServerTime() - h2.at > HEARD_FOR
            or GetServerTime() < h2.at) then rec.heard[k2] = nil end
    end
    local now = GetServerTime()
    if not h or now - h.at > HEARD_FOR or now < h.at or type(h.who) ~= "table" then h = { at = now, n = 0, who = {} } end
    local key = sender and ns.NameKey(sender) or "?"
    if not h.who[key] then
        h.who[key] = true
        h.n = h.n + (weight or 1)
    end
    h.at = now
    rec.heard[k] = h
end

local function AnsweredSince(id, v, since)
    local a = answered[id]
    local n = 0
    if a and a.key == v.rev .. ":" .. v.hash then
        for _, e in pairs(a.who) do
            if e.at >= since then n = n + e.weight end
        end
    end
    return n >= WITNESSES
end

-- What I'd show: the version a player sees (confirmed if there is one).
function Schedule:Current(rec) return rec and rec.cur end

-- The candidate shown (rec.pend): the newest; nil when none.
local function Pending(rec)
    local best
    for _, x in pairs(rec.cands or {}) do
        if not best or x.rev > best.rev or (x.rev == best.rev and Count(x.wit) > Count(best.wit)) then best = x end
    end
    return best
end

-- A new current version: candidates it passed are dropped.
local function Settled(rec)
    for k, x in pairs(rec.cands or {}) do
        if x.rev <= rec.cur.rev then rec.cands[k] = nil end
    end
    if rec.cands and not next(rec.cands) then rec.cands = nil end
    rec.pend = Pending(rec)
end

-- A version arrived (SCH, or one I made). Returns true when what I hold changed.
local function Take(id, rev, hash, d, sender, fl, isSelf, raw)
    local w = World()
    if not w then return false end
    local rec = w.recs[id]
    local fromLeader = isSelf or FromLeader(rec, d, sender)
    if not rec then
        rec = { id = id }
        w.recs[id] = rec
    end
    local cur = rec.cur
    if not isSelf then Heard(rec, rev, hash, fromLeader and WITNESSES or 1, sender) end

    if not cur then
        rec.cur = NewVersion(rev, hash, d, raw)
        Witness(rec.cur, sender, fl, fromLeader)
        return true
    end
    if Same(cur, { rev = rev, hash = hash }) then
        local was = cur.conf
        Witness(cur, sender, fl, fromLeader)
        return cur.conf ~= was
    end
    if rev == cur.rev then
        -- Same number, other content: only the leader's settles it. The leader and the co-leader
        -- both changed it at once: the higher hash wins everywhere, so every copy ends the same.
        if fromLeader and (not cur.conf or isSelf or hash > cur.hash) then
            rec.cur = NewVersion(rev, hash, d, raw)
            Witness(rec.cur, sender, fl, true)
            Settled(rec)
            return true
        end
        -- A copy that missed it (offline then) hears the winner from players: two who got it from
        -- the leader confirm it, like a newer one (below).
        if hash < cur.hash then return false end
    elseif rev < cur.rev then
        return false -- an older one
    elseif fromLeader or not cur.conf then
        -- Newer than mine.
        rec.cur = NewVersion(rev, hash, d, raw)
        Witness(rec.cur, sender, fl, fromLeader)
        Settled(rec)
        return true
    end
    -- Mine is confirmed (or this one is the same number), this one isn't: kept aside, a candidate
    -- (shown as "may have changed"), until two who got it from the leader confirm it. Each
    -- candidate has its own witnesses, whatever its number: the first confirmed wins. (One kept
    -- alone, a made-up one heard first, or with a huge number, would shut the real one out.)
    if rev > cur.rev + REV_AHEAD then return false end -- (a made-up number)
    rec.cands = rec.cands or {}
    local key = rev .. ":" .. hash
    local c = rec.cands[key]
    if not c then
        -- One each: a player's earlier one, witnessed by nobody else, makes room. Full: not
        -- taken (it takes CANDS players lying together to fill them).
        local by = ns.NameKey(sender)
        for k, x in pairs(rec.cands) do
            if x.by == by and (Count(x.wit) == 0 or (Count(x.wit) == 1 and x.wit[by])) then
                rec.cands[k] = nil
            end
        end
        if Count(rec.cands) >= CANDS then return false end
        c = NewVersion(rev, hash, d, raw)
        c.by = by
        rec.cands[key] = c
    end
    local was = Count(c.wit)
    Witness(c, sender, fl, false)
    if c.conf then
        rec.cur = c
        Settled(rec)
        return true
    end
    local before = rec.pend
    rec.pend = Pending(rec)
    return rec.pend ~= before or Count(c.wit) ~= was
end

-- Sending ----------------------------------------------------------------------------------------

-- The game's chat lockdown (a boss encounter, Mythic+...): addon messages sent or due then can be
-- lost. Plain combat doesn't count: messages go through.
local function Locked()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if f then
        local ok, on = pcall(f)
        if ok and on then return true end
    end
    local R, types = C_RestrictedActions, Enum and Enum.AddOnRestrictionType
    if R and R.IsAddOnRestrictionActive and types then
        for name, v in pairs(types) do
            if name ~= "Combat" then
                local ok, on = pcall(R.IsAddOnRestrictionActive, v)
                if ok and on then return true end
            end
        end
    end
    return false
end
local owed = false -- one of my groups changed during a lockdown: sent again once it's over

-- Is this player online? A guildmate: the guild roster says. An allied player: heard from their
-- La Taverne lately.
local function Online(name)
    if not name then return false end
    local m = ns.Guild:GetMember(name)
    if m then return m.online and true or false end
    return ns.Vouch and ns.Vouch:HeardFrom(name) or false
end

local function Broadcast(msgType, payload)
    ns.Comm:Send(msgType, payload)
    if ns.Alliance:IsActive() then
        -- (each scope gets its own table: Comm adds fields to it)
        local copy = {}
        for k, v in pairs(payload) do copy[k] = v end
        -- Sent once more if the alliance channel's throttle refuses it (a login sends a burst
        -- there): a group's version, a sign-up, an ack are state, an old copy is ignored.
        ns.Comm:SendAlly(msgType, copy, nil, nil, nil, true)
    end
end

-- When I last sent each group (any reason): a sync answer waits until SYNC_GAP after it.
local sentAt = {} -- [id] = GetTime()
local function SendVersion(rec, v)
    v = v or rec.cur
    if not v then return end
    sentAt[rec.id] = GetTime()
    local leading = Leads(v.d, ns.FullName("player"))
    Broadcast("SCH", { id = rec.id, rev = v.rev, h = v.hash, d = v.raw or v.d, fl = (leading or v.fl) and true or nil })
end

local Settle -- (below: what I made myself isn't told back to me)

-- Leader side: a new version of my group, kept and sent. mine: a change I made myself (not one a
-- player asked for: those are told to me, like to the co-leader).
local function Publish(id, d, mine)
    local w = World()
    if not w then return nil end
    local clean = CleanData(d)
    if not clean then return nil end
    local raw = WithExtras(clean, d) -- (a newer version's fields, kept)
    if mine then Notice() end -- (what came before it is told first)
    local rec = w.recs[id]
    -- Past every number I know of, not only mine: my copy may be behind one heard from others
    -- and not confirmed yet (my other PC changed it), and a change numbered below it would be
    -- dropped by everyone as older. (At most REV_AHEAD past mine: a made-up huge number can't
    -- push mine past what everyone takes.)
    local own = rec and rec.cur and rec.cur.rev or 0
    local top = own
    local function Consider(r)
        if r and r > top and r <= own + REV_AHEAD then top = r end
    end
    if rec and rec.pend then Consider(rec.pend.rev) end
    for k, h in pairs(rec and rec.heard or {}) do
        -- (heard lately only: the saved list may hold older ones)
        local age = type(h) == "table" and tonumber(h.at) and GetServerTime() - h.at
        if age and age >= 0 and age <= HEARD_FOR then Consider(tonumber(k:match("^(%d+):"))) end
    end
    local rev = top + 1
    local hash = Hash(raw or clean)
    Take(id, rev, hash, clean, ns.FullName("player"), true, true, raw)
    if mine then Settle(w, w.recs[id]) end
    SendVersion(w.recs[id])
    if Locked() then owed = true end
    Changed()
    return w.recs[id]
end

-- Expiry ---------------------------------------------------------------------------------------

local pruned = false -- (the first Prune of the session: the login's)
local function Prune()
    local w = World()
    if not w then return end
    local now = GetServerTime()
    local list = {}
    for id, rec in pairs(w.recs) do
        local d = rec.cur and rec.cur.d
        -- (candidates: kept until the next login, then heard again from the answers)
        if not pruned then rec.cands, rec.pend = nil, nil end
        -- (a cancelled weekly group too: an old copy of it lives that long, and must meet the cancel)
        if not d or now > d.start + (d.rep and ROLL_STOP or 0) + KEEP_AFTER then
            w.recs[id] = nil
        else
            list[#list + 1] = rec
        end
    end
    if #list > MAX_RECS then
        table.sort(list, function(a, b) return a.cur.d.start > b.cur.d.start end)
        for i = MAX_RECS + 1, #list do w.recs[list[i].id] = nil end
    end
    for _, mine in pairs(w.signups) do
        for id in pairs(mine) do
            if not w.recs[id] then mine[id] = nil end
        end
    end
    pruned = true
end

-- Leader API ---------------------------------------------------------------------------------------

-- What the leader sets (Create's fields, me apart): all of them replaced by Update's all.
local SETTINGS = { "dungeon", "title", "zone", "note", "size", "comp", "newbies", "discord", "dc", "start", "rep" }

-- Too far ahead to plan? A weekly date can be an hour more than a week ahead (DST_SLACK).
local function TooFar(start, rep, now)
    return start > now + AHEAD_MAX + (rep and DST_SLACK or 0)
end

local idSerial = 0
local function NewId()
    idSerial = idSerial + 1
    return format("%s#%d%03d", MyKey(), GetServerTime(), (math.random(0, 999) + idSerial) % 1000)
end

-- Posts a new scheduled group. fields: dungeon, title, zone, note, size, comp, start (server
-- time), rep (weekly: the week's dates as offsets from start, 0 first), co, newbies, discord, dc
-- (Discord channel), me = { r = my role, c = class, l = level } (the leader takes a place,
-- accepted). Returns its id, or nil and why.
function Schedule:Create(fields)
    local now = GetServerTime()
    if type(fields) ~= "table" or not tonumber(fields.start) then return nil, "start" end
    if fields.start <= now or TooFar(fields.start, fields.rep, now) then return nil, "start" end
    if fields.rep ~= nil and not CleanRep(fields.rep) then return nil, "rep" end
    local d = { co = fields.co }
    for _, k in ipairs(SETTINGS) do d[k] = fields[k] end
    d.leader, d.timeRev, d.roster = ns.FullName("player"), 0, {}
    local me = fields.me
    if type(me) == "table" and ROLE_SET[me.r] then
        d.roster[1] = { n = d.leader, s = "accepted", r = me.r, roles = { me.r }, c = me.c, l = me.l, t = 0 }
    end
    local id = NewId()
    if not Publish(id, d, true) then return nil, "data" end
    return id
end

-- My group's data, to change and Publish: a copy, with the fields of a newer version it came
-- with (Publish passes them on).
-- nil, nil, "behind": a newer version was heard and isn't confirmed yet (changed on my other
-- PC?). A change built on my older copy would undo it everywhere: for BEHIND_WAIT, it waits
-- while the latest is asked for; then it goes ahead (a made-up newer version can't block me).
local lastBehindAsk
local function MineToChange(id)
    local w = World()
    local rec = w and w.recs[id]
    local v = rec and rec.cur
    if not v or v.d.cancelled or not Leads(v.d, ns.FullName("player")) then return nil end
    if rec.pend and rec.pend.rev > v.rev then
        local now = GetServerTime()
        if not rec.behindSince or now < rec.behindSince then rec.behindSince = now end
        if now - rec.behindSince < BEHIND_WAIT then
            if not lastBehindAsk or GetTime() - lastBehindAsk > 20 then
                lastBehindAsk = GetTime()
                Schedule:Sync(true)
            end
            return nil, nil, "behind"
        end
    else
        rec.behindSince = nil
    end
    local base = v.raw and WithExtras(v.d, v.raw) or v.d
    local d = {}
    for k, x in pairs(base) do d[k] = x end
    local roster = {}
    for i, e in ipairs(base.roster or {}) do
        local copy = {}
        for k, x in pairs(e) do copy[k] = x end
        roster[i] = copy
    end
    d.roster = roster
    -- (copied too: changed in place, it would change the version held, then not match its hash)
    if type(base.nope) == "table" then
        local nope = {}
        for i, n in ipairs(base.nope) do nope[i] = n end
        d.nope = nope
    end
    if type(base.gone) == "table" then
        local gone = {}
        for i, g in ipairs(base.gone) do
            local copy = {}
            for k, x in pairs(type(g) == "table" and g or {}) do copy[k] = x end
            gone[i] = copy
        end
        d.gone = gone
    end
    return d, rec
end

local function Accepted(d)
    local n = 0
    for _, e in ipairs(d.roster or {}) do
        if e.s == "accepted" then n = n + 1 end
    end
    return n
end
Schedule.Accepted = Accepted

-- The co-leader is one of the accepted players: anything else ends it.
local function KeepCo(d)
    if not d.co then return end
    local k = ns.NameKey(d.co)
    for _, e in ipairs(d.roster or {}) do
        if ns.NameKey(e.n) == k and e.s == "accepted" then return end
    end
    d.co = nil
end

local function Joined(list) return table.concat(list or {}, ",") end

local function Split(text)
    local out = {}
    for x in (text or ""):gmatch("[^,]+") do out[#out + 1] = tonumber(x) or x end
    return out
end

-- Two weekly schedules with the same days and times (whatever week each starts on), on my clock:
-- not the same seconds in the week (across a daylight saving change, the same Tuesday 8:30 PM
-- is an hour apart).
local function SameWeek(startA, repA, startB, repB)
    local function Key(start, rep)
        local list = {}
        for _, off in ipairs(rep) do
            local f = ns.Clock.Fields(start + off)
            list[#list + 1] = (f.wday * 24 + f.hour) * 60 + f.min
        end
        table.sort(list)
        return table.concat(list, ",")
    end
    return Key(startA, repA) == Key(startB, repB)
end
Schedule.SameWeek = SameWeek

-- Changes my group: fields as for Create. Only the fields given change, unless fields.all: then
-- every setting is the one given (a missing one cleared). me: my new role (and class, level).
-- co = false: no co-leader. A new day, time or dungeon (activity type) raises timeRev: members
-- confirm again.
function Schedule:Update(id, fields)
    local d, _, why = MineToChange(id)
    if not d then return false, why end
    local oldStart, oldDungeon, oldRep = d.start, d.dungeon, Joined(d.rep)
    if fields.all then
        for _, k in ipairs(SETTINGS) do d[k] = fields[k] end
        d.start = fields.start or oldStart
    else
        for k, v in pairs(fields) do d[k] = v end
    end
    if d.co == false then d.co = nil end
    if d.rep == false then d.rep = nil end -- (rep = false: once, not every week any more)
    d.all, d.me = nil, nil
    if d.rep ~= nil and not CleanRep(d.rep) then return false end
    -- (weekly, the same days and times as before, typed again from another week: not a new time)
    if d.rep and oldRep ~= "" and SameWeek(oldStart, Split(oldRep), d.start, d.rep) then
        d.start, d.rep = oldStart, Split(oldRep)
    end
    local me = fields.me
    if type(me) == "table" and ROLE_SET[me.r] then
        local myKey = MyKey()
        for _, e in ipairs(d.roster) do
            if ns.NameKey(e.n) == myKey then
                e.r, e.roles = me.r, { me.r }
                e.c, e.l = me.c or e.c, me.l or e.l
            end
        end
    end
    KeepCo(d)
    local retimed = d.start ~= oldStart or Joined(d.rep) ~= oldRep
    if retimed then
        local now = GetServerTime()
        if d.start <= now or TooFar(d.start, d.rep, now) then return false end
        -- (a new time: the old dates' marks mean nothing any more)
        d.off, d.started = nil, nil
        for _, e in ipairs(d.roster) do e.late, e.out = nil, nil end
    end
    if retimed or d.dungeon ~= oldDungeon then
        d.timeRev = (d.timeRev or 0) + 1
        -- (the leader keeps up with their own new time)
        local myKey = MyKey()
        for _, e in ipairs(d.roster) do
            if ns.NameKey(e.n) == myKey then e.t = d.timeRev end
        end
    end
    return Publish(id, d, true) ~= nil
end

function Schedule:Cancel(id)
    local d = MineToChange(id)
    if not d then return false end
    return Publish(id, { leader = d.leader, start = d.start, cancelled = true, title = d.title, dungeon = d.dungeon,
        rep = d.rep }, true) ~= nil
end

-- Started: it's a normal group now (Groups.lua, its plan field), so the copies leave the planned
-- list (a weekly group: until its next date). date: the date started (default: the next one).
function Schedule:MarkStarted(id, date)
    local d, rec = MineToChange(id)
    if not d then return false end
    date = date or NextDate(rec, nil, true)
    if d.started == date then return false end
    d.started = date
    return Publish(id, d, true) ~= nil
end

-- A weekly group: call off one date (on), or bring it back.
function Schedule:SetDateOff(id, date, on)
    local d = MineToChange(id)
    if not d or not d.rep or not tonumber(date) then return false end
    local list = {}
    for _, x in ipairs(d.off or {}) do
        if x ~= date then list[#list + 1] = x end
    end
    if on then list[#list + 1] = date end
    d.off = list
    return Publish(id, d, true) ~= nil
end

-- Accept, set as backup or decline someone who signed up; role: the one I give them (accepted).
-- A group full already: accepted goes to the backups. Returns the status given, or false.
function Schedule:Decide(id, name, status, role)
    local d = MineToChange(id)
    if not d or not STATUS_SET[status] or ns.NameKey(name) == ns.NameKey(d.leader) then return false end
    local key = ns.NameKey(name)
    for _, e in ipairs(d.roster) do
        if ns.NameKey(e.n) == key then
            if status == "accepted" and e.s ~= "accepted" and Accepted(d) >= Size(d) then status = "backup" end
            e.s = status
            e.r = role or e.r
            KeepCo(d)
            return Publish(id, d, true) ~= nil and status
        end
    end
    return false
end

-- A weekly group, once a date is over: d.start moves on to the next week (the old dates' marks
-- dropped). Only the leader's or co-leader's addon does it; it also tells everyone they're around.
local function MoveOn(id)
    local d, rec = MineToChange(id)
    if not d or not d.rep then return end
    local now = GetServerTime()
    if d.start + START_WINDOW > now then return end
    local dates = Upcoming(d, now)
    local start = dates[1]
    if start == d.start then return end
    d.start = start
    d.rep = {}
    for i, o in ipairs(dates) do d.rep[i] = o - start end
    local function Recent(list)
        local out = {}
        for _, x in ipairs(list or {}) do
            if x >= start then out[#out + 1] = x end
        end
        return #out > 0 and out or nil
    end
    d.off = Recent(d.off)
    if d.started and d.started < start then d.started = nil end
    for _, e in ipairs(d.roster) do
        if e.late and e.late < start then e.late = nil end
        e.out = Recent(e.out)
    end
    Publish(rec.id, d, true)
end

-- My weekly groups: moved on. A date started by someone taking the lead: marked started.
local function LeaderChores()
    local w = World()
    if not w then return end
    local me = ns.FullName("player")
    local ids = {}
    for id, rec in pairs(w.recs) do
        if rec.cur and not rec.cur.d.cancelled and Leads(rec.cur.d, me) then ids[#ids + 1] = id end
    end
    for _, id in ipairs(ids) do
        MoveOn(id)
        local rec = w.recs[id]
        local d = rec and rec.cur and rec.cur.d
        local now = GetServerTime()
        if d and rec.liveSeen and d.started ~= rec.liveSeen and rec.liveSeen + START_WINDOW > now
            and rec.liveSeen <= now + LIVE_EARLY
            and (d.rep or rec.liveSeen == d.start) then -- (a one-off group moved since: not its date)
            Schedule:MarkStarted(id, rec.liveSeen)
        end
    end
end

-- May this player start the group (list it live)? Its leader, co-leader, or a player accepted in it.
-- members (a live group's, { [key] = { name } }): one of them may, and the group counts too (the
-- party lead passed to someone not on the roster).
function Schedule:MayStart(rec, name, members)
    local d = rec and rec.cur and rec.cur.d
    if not d then return false end
    local ok = {}
    for _, e in ipairs(d.roster or {}) do
        if e.s == "accepted" then ok[ns.NameKey(e.n)] = true end
    end
    local function May(n) return type(n) == "string" and (Leads(d, n) or ok[ns.NameKey(n)] == true) end
    if May(name) then return true end
    for _, m in pairs(type(members) == "table" and members or {}) do
        if type(m) == "table" and May(m.name) then return true end
    end
    return false
end

-- A live group was listed for this planned group (Groups.lua, its plan field): that date has
-- started, whoever started it. Not a date far ahead: a live group still listed once its date is
-- over (a raid lasts) would otherwise mark next week's date started. leader: the live group's
-- leader; only the planned leader, co-leader or an accepted player starts it (anyone else's
-- listing naming the plan counts for nothing).
function Schedule:NoteLive(id, leader, created, members)
    local rec = self:Get(id)
    if not rec or not rec.cur or rec.cur.d.cancelled then return end
    if leader and not self:MayStart(rec, leader, members) then return end
    local now = GetServerTime()
    -- (a live group listed for an earlier date, still up: not this date's)
    if created and created < self:LiveFrom(rec, now) then return end
    if rec.liveSeen and rec.liveSeen + START_WINDOW > now then return end
    local date = NextDate(rec, now, true)
    if rec.liveSeen == date or date > now + LIVE_EARLY then return end
    rec.liveSeen = date
    Changed()
end

-- Member API -------------------------------------------------------------------------------------

-- signup = { leader, op = "join" | "leave", roles, c, l, late (a date), out (dates), sent, acked,
--   at (when I made it), stamped (its leader's addon keeps "at" on the roster) }
-- fresh: a change of mine (its serial goes up), not the same sent again.
local function SendSign(id, s, fresh)
    s.sent = GetServerTime()
    if fresh or not s.n then s.n = (s.n or 0) + 1 end
    -- (when I made this change: the roster keeps it, so my addon, on any PC, knows if the roster
    -- is behind it or ahead of it)
    if fresh or not s.at then s.at = s.sent end
    -- (with the fields modules add: ns.AddFields)
    Broadcast("SCH_SIGN", ns.FillFields("SCH_SIGN", { id = id, to = s.leader, op = s.op, roles = s.roles, c = s.c,
        l = s.l, late = s.late, out = s.out, sn = s.n, tr = s.tr, at = s.at }, id, s))
end

-- My entry on the group's roster, or nil.
local function MyEntry(rec)
    local me = MyKey()
    for _, e in ipairs(rec and rec.cur and rec.cur.d.roster or {}) do
        if ns.NameKey(e.n) == me then return e end
    end
    return nil
end

local MyChangeable -- (below)

function Schedule:SignUp(id, roles, class, level)
    local w = World()
    local rec = w and w.recs[id]
    local v = rec and rec.cur
    roles = CleanRoles(roles)
    if not v or v.d.cancelled or not roles then return false end
    local mine = MySignups()
    local was = MyChangeable(id) or mine[id]
    local keep = was and was.op == "join"
    mine[id] = { leader = v.d.leader, op = "join", roles = roles, c = class, l = level,
        late = keep and was.late or nil, out = keep and was.out or nil, n = was and was.n,
        tr = v.d.timeRev or 0 } -- (the time I say yes to)
    SendSign(id, mine[id], true)
    Changed()
    return true
end

-- My sign-up for this group to change: the one saved here, or, signed up on my other PC (it
-- lives in that PC's saved data), one made from my place on the roster.
-- An acknowledged sign-up, its roster entry as new or newer (changed on my other PC): what
-- the roster says, so a change made here doesn't undo it.
local function FromRoster(s, e)
    s.roles = e.roles or (e.r and { e.r }) or s.roles or { "DAMAGER" }
    s.c, s.l, s.late, s.out, s.tr = e.c or s.c, e.l or s.l, e.late, e.out, e.t or s.tr or 0
    s.at, s.stamped = e.a or s.at, s.stamped or e.a ~= nil
end

function MyChangeable(id)
    local mine = MySignups()
    if not mine then return nil end
    local w = World()
    local rec = w and w.recs[id]
    local d = rec and rec.cur and rec.cur.d
    local s = mine[id]
    local e = d and not d.cancelled and MyEntry(rec)
    if e and (e.s == "declined" or Leads(d, MyKey())) then e = nil end
    if s then
        if e and s.acked and s.op == "join" and (e.a or 0) >= (s.at or 0) then FromRoster(s, e) end
        return s
    end
    if not e then return nil end
    mine[id] = { leader = d.leader, op = "join", acked = true }
    FromRoster(mine[id], e)
    return mine[id]
end

function Schedule:Withdraw(id)
    local s = MyChangeable(id)
    if not s then return false end
    s.op, s.acked = "leave", nil
    SendSign(id, s, true)
    Changed()
    return true
end

-- "I'll be late" (or not any more) for the next date: the leader sees it on the roster. Goes
-- like a sign-up. date: the date (default: the next one).
function Schedule:SetLate(id, on, date)
    local s = MyChangeable(id)
    local rec = self:Get(id)
    if not s or s.op ~= "join" or not rec or not rec.cur then return false end
    s.late, s.acked = on and (date or NextDate(rec)) or nil, nil
    SendSign(id, s, true)
    Changed()
    return true
end

-- A weekly group: "not this week" for one date (on), or coming after all.
function Schedule:SetOut(id, date, on)
    local s = MyChangeable(id)
    if not s or s.op ~= "join" or not tonumber(date) then return false end
    local now = GetServerTime()
    local list = {}
    for _, x in ipairs(s.out or {}) do
        if x ~= date and x + START_WINDOW > now then list[#list + 1] = x end
    end
    if on then list[#list + 1] = date end
    table.sort(list)
    s.out, s.acked = #list > 0 and list or nil, nil
    if s.late == date and on then s.late = nil end
    SendSign(id, s, true)
    Changed()
    return true
end

-- My sign-up for a group (or nil), and where it stands as the group itself says.
function Schedule:MySignup(id)
    local mine = MySignups()
    return mine and mine[id]
end

-- My status on the roster ("accepted", "backup", "waiting", "declined"), whatever a new time
-- asks: "retime" is the same for all of them.
function Schedule:RosterStatus(rec)
    local e = MyEntry(rec)
    return e and e.s
end

-- The "not this week" and "late" that count for me: my sign-up's while the leader hasn't
-- acknowledged it, else the roster's (it has the last said, maybe on my other PC). nil: not in it.
local function OutLate(rec, s)
    if s and s.op == "leave" then return nil end
    if s and not s.acked then return s end
    return MyEntry(rec)
end

function Schedule:IsOut(rec, date)
    local x = rec and OutLate(rec, self:MySignup(rec.id))
    return x ~= nil and Has(x.out, date)
end

-- Late for this date?
function Schedule:IsLate(rec, date)
    local x = rec and OutLate(rec, self:MySignup(rec.id))
    return x ~= nil and x.late == date
end

-- Who takes my sign-ups for this group: its leader, or the co-leader while the leader is away.
local function Takers(id, s)
    local rec = World() and World().recs[id]
    local d = rec and rec.cur and rec.cur.d
    local keys = { [ns.NameKey(s.leader)] = true }
    if d and d.co then keys[ns.NameKey(d.co)] = true end
    return keys
end

-- Sign-ups not acknowledged yet, sent again (the leader or co-leader was just heard).
local function ResendTo(key)
    local mine = MySignups()
    if not mine then return end
    for id, s in pairs(mine) do
        if not s.acked and (not key or Takers(id, s)[key]) then SendSign(id, s) end
    end
end

-- Lists ----------------------------------------------------------------------------------------------

-- Every scheduled group I know, not expired: { rec, ... } sorted by the next date. Cancelled and
-- started ones included (the UI says so).
function Schedule:List()
    local w = World()
    local out = {}
    if not w then return out end
    local now = GetServerTime()
    local at = {}
    for _, rec in pairs(w.recs) do
        if rec.cur then
            out[#out + 1] = rec
            at[rec] = NextDate(rec, now)
        end
    end
    table.sort(out, function(a, b)
        if at[a] ~= at[b] then return at[a] < at[b] end
        return a.id < b.id
    end)
    return out
end

function Schedule:Get(id)
    local w = World()
    return w and w.recs[id]
end

-- Do I lead it (or co-lead it)?
function Schedule:IsMine(rec)
    return rec and rec.cur and Leads(rec.cur.d, ns.FullName("player")) and true or false
end

-- How far to trust what I hold: nil (confirmed, nothing newer heard), "unconfirmed" (only seen
-- from other players, not the leader, and not from two who got it from the leader), or "changed"
-- (a newer version was heard, not confirmed yet: it may have changed).
function Schedule:Mark(rec)
    if not rec or not rec.cur then return nil end
    if rec.pend then return "changed" end
    if not rec.cur.conf then return "unconfirmed" end
    return nil
end

-- My place in a group: "leader", the roster's "accepted" / "backup" / "declined" / "waiting",
-- "retime" (signed up before the time or dungeon changed: to confirm again), "sending" (signed up, the
-- leader's addon hasn't said it got it), "full" (signed up, the leader's addon said the roster is
-- full: not taken), "leaving" (withdrawn, not acknowledged), or nil.
local function StateOf(rec, s)
    local d = rec.cur.d
    if Leads(d, ns.FullName("player")) then return "leader" end
    if s and s.op == "leave" then
        -- (withdrawal acknowledged, no longer on the roster: done)
        if s.acked and not MyEntry(rec) then s = nil else return "leaving" end
    end
    local key = MyKey()
    for _, e in ipairs(d.roster or {}) do
        if ns.NameKey(e.n) == key then
            if e.s ~= "declined" and (e.t or 0) < (d.timeRev or 0) then return "retime" end
            return e.s
        end
    end
    if s then return s.full and "full" or "sending" end
    return nil
end

function Schedule:MyState(rec)
    if not rec or not rec.cur then return nil end
    return StateOf(rec, self:MySignup(rec.id))
end

-- The roster as the next date sees it: players accepted and not out that day ("going"), and the
-- counts of backups and sign-ups waiting.
function Schedule:Counts(rec, date)
    local d = rec.cur.d
    date = date or NextDate(rec)
    local c = { going = 0, out = 0, backup = 0, waiting = 0, size = Size(d) }
    for _, e in ipairs(d.roster or {}) do
        if e.s == "accepted" then
            if Has(e.out, date) then c.out = c.out + 1 else c.going = c.going + 1 end
        elseif e.s == "backup" then
            c.backup = c.backup + 1
        elseif e.s == "waiting" then
            c.waiting = c.waiting + 1
        end
    end
    return c
end

-- My other characters ---------------------------------------------------------------------------

-- The characters of this account that ran La Taverne (ns.db.chars), as { [name key] = name }.
local function MyCharacters()
    local out = {}
    for name in pairs(ns.db.chars or {}) do
        local k = ns.NameKey(name)
        if k then out[k] = name end
    end
    return out
end

-- Another of my characters in this group: its name and "leader" (leads or co-leads it) or
-- "signed" (signed up, not declined), or nil.
local function AltIn(w, rec, chars)
    local d = rec.cur.d
    local me = MyKey()
    for k, name in pairs(chars) do
        if k ~= me then
            if k == ns.NameKey(d.leader) or (d.co and k == ns.NameKey(d.co)) then return name, "leader" end
            for _, e in ipairs(d.roster or {}) do
                if ns.NameKey(e.n) == k and e.s ~= "declined" then return e.n, "signed" end
            end
            local s = w.signups[k] and w.signups[k][rec.id]
            if s and s.op == "join" then return name, "signed" end
        end
    end
    return nil
end

function Schedule:AltIn(rec)
    local w = World()
    if not w or not rec or not rec.cur then return nil end
    return AltIn(w, rec, MyCharacters())
end

local IN_IT = { leader = true, accepted = true, backup = true, waiting = true, retime = true, sending = true }

-- How far apart two dates are; weekly: the closest they come in any week.
local function Apart(a, b, weekly)
    local x = math.abs(a - b)
    if weekly then
        x = x % WEEK
        x = math.min(x, WEEK - x)
    end
    return x
end

-- A planned group I'm in (or one of my characters is: its name second) closer than OVERLAP to
-- this start (RAID_OVERLAP when either is a raid), not counting exceptId. rep: the new group's
-- weekly offsets (it repeats every week); dungeon: its dungeon, raid or activity. nil when
-- there's none.
function Schedule:Overlap(start, exceptId, rep, dungeon)
    local w = World()
    if not w or not tonumber(start) then return nil end
    local chars = MyCharacters()
    local signups = w.signups[MyKey()] or {}
    local mine = {}
    for _, off in ipairs(rep or { 0 }) do mine[#mine + 1] = start + off end
    for _, rec in ipairs(self:List()) do
        local d = rec.cur.d
        if rec.id ~= exceptId and not d.cancelled and not self:IsOver(rec) then
            local weekly = rep ~= nil or d.rep ~= nil
            local theirs = d.rep and Upcoming(d, GetServerTime()) or { d.start }
            local near = false
            local within = ns.IsRaid and (ns.IsRaid(dungeon) or ns.IsRaid(d.dungeon)) and RAID_OVERLAP or OVERLAP
            for _, a in ipairs(mine) do
                for _, b in ipairs(theirs) do
                    if Apart(a, b, weekly) < within then near = true end
                end
            end
            if near then
                if IN_IT[StateOf(rec, signups[rec.id])] then return rec, nil end
                local alt = AltIn(w, rec, chars)
                if alt then return rec, alt end
            end
        end
    end
    return nil
end

-- When I may take the lead of a group its leader hasn't started (I'm accepted in it, and coming
-- that date): LEAD_WAIT after the start (at the start when the leader and co-leader are seen
-- offline), plus LEAD_STEP per accepted player before me on the roster who isn't seen offline (nor
-- out that date), so two players rarely start it at once. offline(name): true when that player is
-- known to be offline. nil: not me.
function Schedule:TakeLeadAt(rec, offline)
    local d = rec and rec.cur and rec.cur.d
    if not d then return nil end
    local date = NextDate(rec)
    local gone = offline(d.leader) and (not d.co or offline(d.co))
    local at = date + (gone and 0 or LEAD_WAIT)
    local me, rank = MyKey(), 0
    for _, e in ipairs(d.roster or {}) do
        local k = ns.NameKey(e.n)
        if k == me then
            return e.s == "accepted" and not Has(e.out, date) and not self:IsOut(rec, date) and at + rank * LEAD_STEP or nil
        end
        if e.s == "accepted" and not Leads(d, e.n) and not offline(e.n) and not Has(e.out, date) then rank = rank + 1 end
    end
    return nil
end

-- Reminders --------------------------------------------------------------------------------------
-- 10 min before the date ("soon") and at it ("start", until START_WINDOW after it), once each per
-- date (a new time reminds again), for the leader and the players signed up (not out that date).
-- fn(rec, stage, state, real, alt, date): real = a real guild's group seen while in test mode;
-- state "alt": I'm not in it, another of my characters is (alt: its name).

local reminderFns = {}
function Schedule:OnReminder(fn) reminderFns[#reminderFns + 1] = fn end

local REMINDED = { leader = true, accepted = true, backup = true, waiting = true, retime = true, sending = true,
    alt = true }

local function RemindIn(w, real)
    local now = GetServerTime()
    local me = MyKey()
    w.reminded = w.reminded or {}
    local done = w.reminded[me] or {}
    w.reminded[me] = done
    local signups = w.signups[me] or {}
    local chars = MyCharacters()
    for id, rec in pairs(w.recs) do
        local d = rec.cur and rec.cur.d
        if d and not d.cancelled and not Schedule:IsOver(rec, now) then
            local date = NextDate(rec, now)
            local stage
            if now >= date and now < date + START_WINDOW then
                stage = "start"
            elseif now >= date - REMIND_BEFORE and now < date then
                stage = "soon"
            end
            local s = signups[id]
            local state = stage and StateOf(rec, s)
            -- (out that date: the sign-up of this world's, or my place on its roster)
            local out = Has((OutLate(rec, s) or {}).out, date)
            if state and state ~= "leader" and out then state = nil end
            local alt
            if stage and not state then
                alt = AltIn(w, rec, chars)
                if alt then state = "alt" end
            end
            if state and REMINDED[state] then
                local e = done[id] or {}
                done[id] = e
                if e[stage] ~= date then
                    e[stage] = date
                    if stage == "start" then e.soon = date end
                    for _, fn in ipairs(reminderFns) do fn(rec, stage, state, real, alt, date) end
                end
            end
        end
    end
    for id in pairs(done) do
        if not w.recs[id] then done[id] = nil end
    end
end

function Schedule:CheckReminders()
    local w = World()
    if w then RemindIn(w) end
    if ns.Guild:IsSandbox() then
        local real = World(true)
        if real and real ~= w then RemindIn(real, true) end
    end
end

-- A group as the group list reads one (Groups.lua listing fields): the players accepted and not
-- out on its next date are its members. Read only: made again each time.
function Schedule:AsListing(rec)
    local d = rec.cur.d
    local date = NextDate(rec)
    local members = {}
    for _, e in ipairs(d.roster or {}) do
        if e.s == "accepted" and not Has(e.out, date) then
            local key = ns.NameKey(e.n)
            members[key] = { key = key, name = e.n, class = e.c, role = e.r, level = e.l }
        end
    end
    local tag = ns.Groups and ns.Groups.TagFor(d.leader) -- (an allied leader: their guild's tag)
    return { id = rec.id, scheduled = rec, dungeon = d.dungeon, leader = d.leader, tag = tag, shared = tag and true or nil,
        size = Size(d), composition = d.comp, members = members, pending = {},
        title = d.title, zone = d.zone, note = d.note, newbies = d.newbies, discord = d.discord,
        discordChannel = d.dc, start = date, weekly = d.rep ~= nil, cancelled = d.cancelled }
end

-- What changed for me -----------------------------------------------------------------------------
-- What I last saw of each group (saved, per character) against what it is now: a player signed
-- up or left my group, the leader accepted me, a new time, a cancel... Each change is told once.
-- After login (CATCH_UP), what changed while I was offline is gathered and told at once;
-- later, each as it comes. What I did myself isn't told back.
-- fn(list, offline): list = { { id, kind, name, roles, role, date, title }, ... }
--   kinds, for a leader or co-leader: "signup" (name, roles), "withdrew" (name), "out" (name,
--   date), "late" (name, date), "confirmed" (name: still coming after a new time).
--   For a player in it: "accepted" (role), "backup", "declined", "role" (role), "retime" (date),
--   "cancelled", "dateoff" (date), "co" (I'm the co-leader now).

local noticeFns = {}
function Schedule:OnNotice(fn) noticeFns[#noticeFns + 1] = fn end

local live = false   -- after the login's catch-up: told at once
local held = {}      -- during it: gathered

local function Snap(rec)
    local d = rec.cur.d
    local me = MyKey()
    local s = { tr = d.timeRev or 0, cx = d.cancelled or nil, off = Joined(d.off) }
    if not d.cancelled and Leads(d, me) then
        s.lead = true
        s.co = (d.co and ns.NameKey(d.co) == me) or nil
        s.roster = {}
        for _, e in ipairs(d.roster or {}) do
            local k = ns.NameKey(e.n)
            if k ~= me then
                s.roster[k] = { n = e.n, s = e.s, roles = Joined(e.roles), late = e.late, out = Joined(e.out), t = e.t or 0 }
            end
        end
    end
    -- My own place (a co-leader too: once no longer co-leader, a change of it is told)
    for _, e in ipairs(d.roster or {}) do
        if ns.NameKey(e.n) == me then s.st, s.r = e.s, e.r end
    end
    return s
end

local WAS_IN = { accepted = true, backup = true, waiting = true }

local function Diff(rec, old, new, out)
    local d = rec.cur.d
    local function Add(kind, extra)
        local e = { id = rec.id, kind = kind, title = d.title, dungeon = d.dungeon }
        for k, v in pairs(extra or {}) do e[k] = v end
        out[#out + 1] = e
    end
    local wasIn = old.lead or WAS_IN[old.st]
    if new.cx then
        if not old.cx and wasIn then Add("cancelled") end
        return
    end
    if new.co and not old.co then Add("co") end
    if new.tr > old.tr and (new.lead or WAS_IN[new.st]) then Add("retime", { date = NextDate(rec) }) end
    if new.off ~= old.off and (new.lead or WAS_IN[new.st]) then
        local before = {}
        for _, x in ipairs(Split(old.off)) do before[x] = true end
        for _, x in ipairs(Split(new.off)) do
            if not before[x] then Add("dateoff", { date = x }) end
        end
    end
    if new.lead and old.lead then
        for k, e in pairs(new.roster) do
            local o = old.roster[k]
            if not o then
                if e.s == "waiting" then Add("signup", { name = e.n, roles = Split(e.roles) }) end
            elseif e.s ~= "declined" then
                if e.out ~= o.out then
                    local before = {}
                    for _, x in ipairs(Split(o.out)) do before[x] = true end
                    for _, x in ipairs(Split(e.out)) do
                        if not before[x] then Add("out", { name = e.n, date = x }) end
                    end
                end
                if e.late and e.late ~= o.late then Add("late", { name = e.n, date = e.late }) end
                -- (behind the time I see now, and caught up: even when the new time came in the
                -- same catch-up as the answer)
                if e.t > o.t and e.t >= new.tr and o.t < new.tr then Add("confirmed", { name = e.n }) end
            end
        end
        for k, o in pairs(old.roster) do
            if not new.roster[k] and o.s ~= "declined" then Add("withdrew", { name = o.n, accepted = o.s == "accepted" }) end
        end
    elseif not new.lead then
        -- (no longer co-leader: compared with my place as co-leader, saved too)
        if new.st ~= old.st then
            if new.st == "accepted" then
                Add("accepted", { role = new.r })
            elseif new.st == "backup" then
                Add("backup")
            elseif new.st == "declined" then
                Add("declined")
            end
        elseif new.st == "accepted" and new.r ~= old.r and new.r then
            Add("role", { role = new.r })
        end
    end
end

local function Fire(list, offline)
    if #list == 0 then return end
    for _, fn in ipairs(noticeFns) do fn(list, offline) end
end

-- Compares every group with what I last saw, keeps what I see now, and tells the changes.
function Notice()
    local w = World()
    if not w then return end
    local me = MyKey()
    w.notes = w.notes or {}
    local notes = w.notes[me] or {}
    w.notes[me] = notes
    local list = {}
    for id, rec in pairs(w.recs) do
        if rec.cur then
            local new = Snap(rec)
            local old = notes[id]
            if old then Diff(rec, old, new, list) end
            notes[id] = new
        end
    end
    for id in pairs(notes) do
        if not w.recs[id] then notes[id] = nil end
    end
    if live then
        Fire(list, false)
    else
        -- (gathered: the same change twice, the last one kept)
        for _, e in ipairs(list) do
            local key = e.id .. ":" .. e.kind .. ":" .. (e.name or "") .. ":" .. tostring(e.date or "")
            for i = #held, 1, -1 do
                local h = held[i]
                if h.id .. ":" .. h.kind .. ":" .. (h.name or "") .. ":" .. tostring(h.date or "") == key then table.remove(held, i) end
            end
            held[#held + 1] = e
        end
    end
end

-- What I just did to my group isn't told back to me.
function Settle(w, rec)
    if not rec or not rec.cur then return end
    local me = MyKey()
    w.notes = w.notes or {}
    w.notes[me] = w.notes[me] or {}
    w.notes[me][rec.id] = Snap(rec)
end

-- Handlers ---------------------------------------------------------------------------------------

local function OnVersion(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or #p.id > 80 then return end
    local rev = Int(p.rev, 1, 1e6)
    -- (too big or too deep: not a group's data, and not worth hashing)
    local rawLeft = Bounded(p.d, WIRE_DEPTH, WIRE_MAX)
    local d = rawLeft and CleanData(p.d)
    if not rev or not d then return end
    -- The hash of what came, before cleaning: a newer version's fields I don't know still count.
    local hash = Hash(p.d)
    if hash ~= p.h then return end -- not what the sender says it is: dropped
    local raw
    if Hash(d) ~= hash then
        -- Kept as it came (and sent on), so only when it holds little more than what I know of it:
        -- anything bigger isn't kept nor passed on by this version.
        if (Bounded(d, WIRE_DEPTH, WIRE_MAX) or 0) - rawLeft > RAW_EXTRA then return end
        raw = p.d
    end
    -- (the id starts with the leader's name: no one makes versions of another leader's ids)
    if p.id:sub(1, #ns.NameKey(d.leader) + 1) ~= ns.NameKey(d.leader) .. "#" then return end
    if Take(p.id, rev, hash, d, sender, p.fl, false, raw) then Changed() end
end

-- What a sync asker holds: { [id] = { rev, hash } }.
local function ParseHave(list)
    local have = {}
    if type(list) ~= "table" then return have end
    for i, s in ipairs(list) do
        if i > MAX_RECS then break end
        local id, rev, hash
        if type(s) == "string" then id, rev, hash = s:match("^(.+):(%d+):(%x+)$") end
        if id then have[id] = { rev = tonumber(rev), hash = hash } end
    end
    return have
end

-- (a sync comes on the guild and the alliance channels both: answered once)
local syncHeard = {}
local SYNC_SAME = 10 -- (s)
-- Several players logging in at once each ask: everyone hears an answer, so one answer covers
-- every asker still waiting for it. answering[id] = { v = the version an answer is waiting to send,
-- since = when the last of its askers asked }. A group sent less than SYNC_GAP ago: the answer waits for the gap (never dropped: the asker may
-- have joined after it). Several groups to answer: SYNC_SPREAD apart, not in the same second
-- (the alliance channel refuses messages past a few a second: code 8).
local answering = {}
-- How long I wait before answering for a version. An answer takes a moment to be heard: with
-- delays spread evenly, dozens of a big guild's players answered in that moment. So few draw a short
-- delay and most a long one (a truncated exponential, as reliable multicast does): the first answers
-- come alone, and the others hear them and stay quiet.
local function AnswerDelay(v, leading)
    if leading then return 0.3 + math.random() * 0.7 end
    local late = 1 + math.log(math.max(math.random(), 1 / ANSWER_CROWD)) / math.log(ANSWER_CROWD) -- 0 to 1
    return ANSWER_MIN + ANSWER_WINDOW * late
        + ((Online(v.d.leader) or Online(v.d.co)) and ANSWER_LEADER or 0)
        + (v.fl and 0 or ANSWER_SECOND_HAND)
end
local SYNC_GAP, SYNC_SPREAD = 10, 1.5 -- (s)
local function OnSync(sender, p, isSelf)
    if isSelf or type(p) ~= "table" then return end
    local who = ns.NameKey(sender)
    if not who then return end
    local t = GetTime()
    if syncHeard[who] and t - syncHeard[who] >= 0 and t - syncHeard[who] < SYNC_SAME then return end
    syncHeard[who] = t
    local w = World()
    if not w then return end
    local have = ParseHave(p.have)
    ResendTo(ns.NameKey(sender))
    local me = ns.FullName("player")
    local list = {}
    for id, rec in pairs(w.recs) do
        local v = rec.cur
        local theirs = have[id]
        -- (the same number with another content: theirs lost a conflict they missed, when mine is
        -- confirmed and its hash the higher: it wins everywhere)
        if v and (not theirs or theirs.rev < v.rev
            or (theirs.rev == v.rev and v.conf and theirs.hash < v.hash)) then
            if answering[id] and answering[id].v == v then
                answering[id].since = t
            else
                list[#list + 1] = { id = id, v = v, leading = Leads(v.d, me), order = math.random() }
            end
        end
    end
    -- The groups I lead first (the others wait for me), the rest in any order: not everyone's
    -- answers for the same group at the same time.
    table.sort(list, function(a, b)
        if a.leading ~= b.leading then return a.leading and true or false end
        return a.order < b.order
    end)
    for i, e in ipairs(list) do
        local id, v = e.id, e.v
        local wait = { v = v, since = t }
        answering[id] = wait
        -- The leader answers first; others wait, and stay quiet once two answers came.
        local delay = AnswerDelay(v, e.leading) + (i - 1) * SYNC_SPREAD
        if sentAt[id] then delay = math.max(delay, sentAt[id] + SYNC_GAP - GetTime()) end
        C_Timer.After(delay, function()
            if answering[id] == wait then answering[id] = nil end
            local now = w.recs[id]
            if not now or now.cur ~= v then return end
            if not e.leading and AnsweredSince(id, v, wait.since) then return end
            SendVersion(now, v)
        end)
    end
end

-- When this player withdrew (the list of those who withdrew lately), or 0.
local function GoneAt(d, key)
    for _, g in ipairs(d.gone or {}) do
        if ns.NameKey(g.n) == key then return g.a or 0 end
    end
    return 0
end

-- Was this player declined when they withdrew? (Signing up again, they stay declined.)
local function WasDeclined(d, key)
    for _, n in ipairs(d.nope or {}) do
        if ns.NameKey(n) == key then return true end
    end
    return false
end

-- A player off the list of those who withdrew (signed up again, or withdrawing again).
local function Ungone(d, key)
    for i = #(d.gone or {}), 1, -1 do
        if ns.NameKey(d.gone[i].n) == key then table.remove(d.gone, i) end
    end
    if d.gone and #d.gone == 0 then d.gone = nil end
end

local function OnSign(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or not Name(p.to) then return end
    local d = MineToChange(p.id)
    local n = Int(p.sn, 1, 1e9)
    if not d then
        -- Cancelled (mine, to me): nothing to change, but a receipt, or it's sent again for weeks.
        local w = World()
        local v = w and w.recs[p.id] and w.recs[p.id].cur
        if v and v.d.cancelled and ns.IsMe(p.to) and Leads(v.d, ns.FullName("player")) then
            Broadcast("SCH_ACK", { id = p.id, to = sender, op = p.op, sn = n })
        end
        return
    end
    if ns.NameKey(p.to) ~= ns.NameKey(d.leader) then return end
    -- (during my login's catch-up, my copy may be older than others': not taken, no receipt; the
    -- player's addon sends it again)
    if not live then return end
    -- (to the leader: the co-leader takes it while the leader is away)
    if not ns.IsMe(p.to) and Online(d.leader) then return end
    local key = ns.NameKey(sender)
    local entry, index
    for i, e in ipairs(d.roster) do
        if ns.NameKey(e.n) == key then entry, index = e, i end
    end
    local now = GetServerTime()
    local changed, full, stale = false, nil, nil
    if p.op == "join" then
        local roles = CleanRoles(p.roles)
        -- The time they said yes to (none from builds before tr: the current one).
        local tr = Int(p.tr, 0, 1e6)
        local said = tr and math.min(tr, d.timeRev or 0) or (d.timeRev or 0)
        local late = Int(p.late, 1, 4e9)
        if late and late + START_WINDOW <= now then late = nil end
        local out = CleanInts(p.out, now - START_WINDOW, 4e9, MAX_DATES)
        if not d.rep then out = nil end
        -- (when they made it; not past now: a made-up time can't win over every later change)
        local at = Int(p.at, 1, 4e9)
        if at and at > now then at = now end
        -- (older than what the roster has from them, or than their withdrawal: a change made
        -- before a later one on their other PC, arriving late. Not taken: the receipt, and my
        -- version so their copy shows the later one.)
        if at and at + SKEW < ((entry and entry.a) or GoneAt(d, key)) then
            SendVersion(World().recs[p.id])
            -- (old: not taken, their addon follows the roster at once)
            Broadcast("SCH_ACK", { id = p.id, to = sender, op = p.op, sn = n, at = true, old = true })
            return
        end
        if roles then
            if not entry then
                if #d.roster < MAX_ROSTER then
                    d.roster[#d.roster + 1] = { n = sender, s = WasDeclined(d, key) and "declined" or "waiting", roles = roles,
                        c = type(p.c) == "string" and p.c or nil, l = Int(p.l, 1, 100), t = said,
                        late = late, out = out, a = at }
                    Ungone(d, key)
                    for i = #(d.nope or {}), 1, -1 do
                        if ns.NameKey(d.nope[i]) == key then table.remove(d.nope, i) end
                    end
                    if d.nope and #d.nope == 0 then d.nope = nil end
                    changed = true
                else
                    -- (no room on the roster: the receipt says so, and they try again later)
                    full = true
                end
            elseif entry.s == "declined" then
                -- (declined stays declined: signing up again doesn't undo it)
            else
                local t = math.max(entry.t or 0, said)
                if Joined(entry.roles) ~= Joined(roles) or entry.t ~= t or entry.late ~= late
                    or Joined(entry.out) ~= Joined(out) then
                    entry.roles, entry.t, entry.late, entry.out = roles, t, late, out
                    -- (the role I was given, not offered any more: the leader gives another)
                    if entry.r and not Has(roles, entry.r) then entry.r = nil end
                    changed = true
                end
                if at and (entry.a or 0) < at then entry.a, changed = at, true end
            end
        end
    elseif p.op == "leave" and entry and Int(p.at, 1, 4e9) and math.min(p.at, now) + SKEW < (entry.a or 0) then
        -- (a withdrawal older than their last sign-up change, made on their other PC: not taken)
        SendVersion(World().recs[p.id])
        stale = true
    elseif p.op == "leave" and entry then
        table.remove(d.roster, index)
        KeepCo(d)
        Ungone(d, key)
        d.gone = d.gone or {}
        -- (w: when I took it)
        table.insert(d.gone, 1, { n = sender, a = Int(p.at, 1, 4e9) and math.min(p.at, now) or now, w = now })
        -- (declined: remembered, so signing up again stays declined)
        if entry.s == "declined" and not WasDeclined(d, key) then
            d.nope = d.nope or {}
            table.insert(d.nope, 1, sender)
            while #d.nope > MAX_ROSTER do table.remove(d.nope) end
        end
        while #d.gone > GONE_MAX do table.remove(d.gone) end -- (the oldest taken goes)
        changed = true
    end
    if changed then
        Publish(p.id, d)
    elseif entry and p.op == "join" then
        -- (sent again, already in: their copy is behind mine, the version that has it is sent)
        SendVersion(World().recs[p.id])
    end
    -- (at: this addon keeps the change's time on the roster)
    Broadcast("SCH_ACK", { id = p.id, to = sender, op = p.op, sn = n, full = full, at = true, old = stale })
end

local function OnAck(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or not ns.IsMe(p.to) then return end
    local mine = MySignups()
    local s = mine and mine[p.id]
    if not s or not Takers(p.id, s)[ns.NameKey(sender)] or s.op ~= p.op then return end
    -- (a receipt for an earlier change; numbers may come as text)
    if p.sn ~= nil and s.n ~= nil and tonumber(p.sn) ~= tonumber(s.n) then return end
    if p.old and (s.op == "leave" or not MyEntry(Schedule:Get(p.id))) then
        -- Older than what the leader has from me (changed on my other PC since): not taken. A
        -- withdrawal: I'm still in. A sign-up, I'm not on the roster: I withdrew there.
        mine[p.id] = nil
    elseif p.old then
        s.acked, s.full, s.stamped = true, nil, true
        FromRoster(s, MyEntry(Schedule:Get(p.id)))
    elseif s.op == "leave" and not p.at then
        mine[p.id] = nil
    elseif s.op == "leave" then
        -- (kept until a version without me comes: if this one loses to another, sent again)
        s.acked, s.stamped = true, p.at and true or nil
        if not MyEntry(Schedule:Get(p.id)) then mine[p.id] = nil end
    elseif p.full then
        -- The roster is full: not taken. Not acknowledged, so it's sent again while the leader is
        -- online (taken once there's room).
        s.full = true
    else
        s.acked, s.full = true, nil
        -- (a leader's addon from before "at": the roster doesn't keep my change's time)
        s.stamped = p.at and true or nil
    end
    Changed()
end

local function Register(msgType, fn)
    ns.Comm:On(msgType, fn)
    ns.Comm:OnAlly(msgType, fn)
end

-- "I just logged in": what I hold, so others send only what I lack. again: the later check
-- (my own groups aren't sent again).
function Schedule:Sync(again)
    local w = World()
    if not w then return end
    Prune()
    local have = {}
    for id, rec in pairs(w.recs) do
        if rec.cur then have[#have + 1] = format("%s:%d:%s", id, rec.cur.rev, rec.cur.hash) end
    end
    Broadcast("SCH_SYNC", { have = have })
    -- My own groups: everyone online confirms their copies with the leader's own message.
    if again then return end
    for _, rec in pairs(w.recs) do
        local v = rec.cur
        if v and Leads(v.d, ns.FullName("player")) and not v.d.cancelled then SendVersion(rec, v) end
    end
    ResendTo(nil)
    -- (not LeaderChores: my saved copy may be older than what others hold; it runs once the
    -- login's catch-up is over)
end

-- After a chat lockdown: what was sent meanwhile may be lost. I ask again (only what's newer
-- comes back), send again my groups changed meanwhile, and my sign-ups not acknowledged.
local wasLocked, lastResync = false, nil
function Schedule:CheckLockdown()
    if Locked() then
        wasLocked = true
        return
    end
    if not wasLocked then return end
    if lastResync and GetTime() - lastResync < RESYNC_MIN then return end
    wasLocked, lastResync = false, GetTime()
    self:Sync(true)
    ResendTo(nil)
    if owed then
        owed = false
        local w = World()
        for _, rec in pairs(w and w.recs or {}) do
            if rec.cur and Leads(rec.cur.d, ns.FullName("player")) then SendVersion(rec) end
        end
    end
end

local syncPending = false
function Schedule:OnLogin()
    ns.db.chars = ns.db.chars or {}
    local me = ns.FullName("player")
    if me then ns.db.chars[me] = ns.db.chars[me] or {} end -- (my other characters see this one)
    Register("SCH", OnVersion)
    Register("SCH_SYNC", OnSync)
    Register("SCH_SIGN", OnSign)
    Register("SCH_ACK", OnAck)
    -- Like Groups: the guild asked 10 s after login, again once the test or alliance channel is
    -- ready (what was sent before it is queued by Comm; answers are counted, so asking twice is cheap).
    local function SyncSoon(delay)
        if syncPending then return end
        syncPending = true
        C_Timer.After(delay, function()
            syncPending = false
            Schedule:Sync()
        end)
    end
    SyncSoon(10)
    -- Once more a bit later: a lost ask or lost answers are caught here (up to date: no answer).
    C_Timer.After(120, function() Schedule:Sync(true) end)
    ns.Comm:OnReady(function(role)
        if role == "sandbox" or role == "ally" then SyncSoon(3) end
    end)
    -- What changed while I was offline: told once the first answers are in.
    C_Timer.After(CATCH_UP, function()
        Notice()
        live = true
        local list = held
        held = {}
        Fire(list, true)
    end)
    -- A live group listed for a planned one: that date started (Groups.lua's plan field).
    if ns.Groups and ns.Groups.OnChange then
        ns.Groups:OnChange(function()
            local mine = ns.Groups:GetMine()
            if mine and mine.plan then Schedule:NoteLive(mine.plan, mine.leader, mine.created, mine.members) end
            for _, l in ipairs(ns.Groups:GetListings()) do
                if l.plan then Schedule:NoteLive(l.plan, l.leader, l.created, l.members) end
            end
        end)
    end
    C_Timer.NewTicker(300, function() Prune() end)
    C_Timer.After(15, function() Schedule:CheckReminders() end)
    C_Timer.NewTicker(REMIND_EVERY, function()
        Schedule:CheckReminders()
        Schedule:CheckLockdown()
        -- (once the login's catch-up is over: by then my copies are the latest others hold)
        if live then LeaderChores() end
    end)
    -- Sign-ups not acknowledged: sent again while the leader (or the co-leader) is online.
    C_Timer.NewTicker(LEADER_RECHECK, function()
        local mine = MySignups()
        if not mine then return end
        for id, s in pairs(mine) do
            Schedule:CheckLost(id, s)
            if not s.acked then
                for key in pairs(Takers(id, s)) do
                    if Online(key) then
                        SendSign(id, s)
                        break
                    end
                end
            end
        end
    end)
end

-- My acknowledged sign-up (or withdrawal), against the roster a while later. The roster keeps
-- the time of my last change it took: behind mine, my change was lost (its version lost to
-- another, the leader and the co-leader at once): sent again. Ahead of mine, or I'm on the list
-- of those who withdrew since: changed on my other PC, the roster says.
function Schedule:CheckLost(id, s)
    local mine = MySignups()
    local rec = self:Get(id)
    local v = rec and rec.cur
    if not (mine and s.acked and s.stamped and s.at and v and v.conf) or v.d.cancelled then return end
    if rec.pend and rec.pend.rev > v.rev then return end -- (my copy is catching up)
    if GetServerTime() - s.at <= LOST_AFTER then return end
    local e = MyEntry(rec)
    if s.op == "leave" then
        if e and (e.a or 0) + SKEW < s.at then s.acked = nil else mine[id] = nil end
        Changed()
    elseif e then
        if e.s ~= "declined" and (e.a or 0) + SKEW < s.at then
            s.acked = nil
            Changed()
        end
    else
        local me = MyKey()
        local gone = v.d.gone or {}
        for _, g in ipairs(gone) do
            if ns.NameKey(g.n) == me and g.a + SKEW >= s.at then
                mine[id] = nil
                Changed()
                return
            end
        end
        -- (the list full, all taken by the leader after my sign-up: mine may have been pushed out of it,
        -- can't tell. Not sent again: it could undo a withdrawal.)
        local oldest = math.huge
        for _, g in ipairs(gone) do oldest = math.min(oldest, g.w or g.a) end
        if #gone >= GONE_MAX and oldest + SKEW > s.at then
            mine[id] = nil
            Changed()
            return
        end
        s.acked = nil
        Changed()
    end
end

-- For the Debug page: copies held (not confirmed, cancelled, mine) and my sign-ups the leader's
-- addon hasn't acknowledged.
function Schedule:Stats()
    local st = { held = 0, unconfirmed = 0, cancelled = 0, mine = 0, unacked = 0, weekly = 0 }
    local w = World()
    if not w then return st end
    local me = ns.FullName("player")
    for _, rec in pairs(w.recs) do
        if rec.cur then
            st.held = st.held + 1
            if not rec.cur.conf or rec.pend then st.unconfirmed = st.unconfirmed + 1 end
            if rec.cur.d.cancelled then st.cancelled = st.cancelled + 1 end
            if rec.cur.d.rep then st.weekly = st.weekly + 1 end
            if Leads(rec.cur.d, me) then st.mine = st.mine + 1 end
        end
    end
    for _, s in pairs(MySignups() or {}) do
        if not s.acked then st.unacked = st.unacked + 1 end
    end
    return st
end

-- For the simulator.
Schedule._Take = Take
Schedule._Notice = function() Notice() end
