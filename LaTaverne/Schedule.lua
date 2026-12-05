local ADDON, ns = ...

-- Scheduled groups: groups posted for later (up to a week ahead), with sign-ups.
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
--
-- Messages (new types: older versions have no handler and drop them):
--   SCH       a version: { id, rev, h, d, fl }. From the leader on every change; from others in
--             answer to a sync. Answers go to everyone, so a player holding an older version hears
--             the newer one too.
--   SCH_SYNC  "I just logged in", with what I hold: { have = { "id:rev:hash", ... } }. Others
--             answer only with what's newer or missing, after a random delay, and stay quiet once
--             two answers for it came. Up to date = no answer at all.
--   SCH_SIGN  a sign-up or a withdrawal, addressed to the leader: { id, to, op, roles, c, l, late }.
--             Kept and sent again (when the leader is heard) until acknowledged.
--   SCH_ACK   the leader's receipt: { id, to, op }.
-- Everything goes to the guild and, when there is one, to the Guild Alliance (allied guilds count
-- as the guild for groups). Test mode: Comm sends "guild" messages to the test channel instead.
--
-- Saved: ns.db.sched[world], world = my guild (with "test:" in test mode, so real and test never
-- mix): { recs = { [id] = rec }, signups = { [character] = { [id] = signup } } }.
local Schedule = ns.NewModule("Schedule")

local AHEAD_MAX = 7 * 24 * 3600   -- how far ahead a group can be planned
Schedule.AHEAD_MAX = AHEAD_MAX
local KEEP_AFTER = 2 * 3600       -- a group is dropped this long after its start time
local MAX_RECS = 300              -- copies kept at most (the oldest starts go first)
local MAX_ROSTER = 60
local NOTE_MAX = 250
local TITLE_BYTES = 80
local WITNESSES = 2               -- players who saw it from the leader, to confirm a copy
local ANSWER_MIN, ANSWER_MAX = 1, 5     -- delay before answering a sync (s)
local HEARD_FOR = 15              -- answers heard this recently count against answering again (s)
local LEADER_RECHECK = 180        -- sign-ups not acknowledged: tried again this often while the leader is online
local REMIND_BEFORE = 600         -- the first reminder, this long before the start (s)
local START_WINDOW = 1800         -- not started this long after its start: the group is over (s)
local REMIND_EVERY = 20           -- reminders checked this often (s)
local OVERLAP = 2 * 3600          -- two planned groups closer than this: asked before being in both
local LEAD_WAIT = 300             -- the leader this late (and not seen offline): a player can take the lead
local LEAD_STEP = 60              -- then one more minute per accepted player before me on the roster
local RESYNC_MIN = 60             -- after a chat lockdown: asked again at most this often (s)

Schedule.AHEAD_MAX = AHEAD_MAX
Schedule.KEEP_AFTER = KEEP_AFTER
Schedule.NOTE_MAX = NOTE_MAX
Schedule.START_WINDOW = START_WINDOW
Schedule.OVERLAP = OVERLAP

local callbacks = {}
function Schedule:OnChange(fn) callbacks[#callbacks + 1] = fn end
local function Changed()
    for _, fn in ipairs(callbacks) do fn() end
end

local function MyKey() return ns.NameKey(ns.FullName("player")) end

-- Saved data -----------------------------------------------------------------------------------

-- real: the real guild's groups even in test mode (their reminders still show, as chat lines).
local function World(real)
    local guild
    if real then guild = GetGuildInfo("player") else guild = ns.Guild:GetName() end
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
    return v and v == math.floor(v) and v >= lo and v <= hi and v or nil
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

-- A version's data from the wire (or made here): known fields only, each checked. nil when it
-- isn't a scheduled group at all. The hash is taken on what this returns.
local function CleanData(d)
    if type(d) ~= "table" then return nil end
    local leader = Name(d.leader)
    local start = Int(d.start, 1, 4e9)
    if not leader or not start then return nil end
    if d.cancelled then
        return { leader = leader, start = start, cancelled = true, title = CleanText(d.title, TITLE_BYTES),
            dungeon = type(d.dungeon) == "string" and #d.dungeon <= 20 and d.dungeon or nil }
    end
    local out = {
        leader = leader,
        start = start,
        co = Name(d.co),
        dungeon = type(d.dungeon) == "string" and #d.dungeon <= 20 and d.dungeon or nil,
        title = CleanText(d.title, TITLE_BYTES),
        zone = Int(d.zone, 1, 99999),
        note = CleanText(d.note, NOTE_MAX),
        size = Int(d.size, 2, 40),
        timeRev = Int(d.timeRev, 0, 1000) or 0,
        started = d.started and true or nil,
        newbies = d.newbies and true or nil,
        discord = d.discord and true or nil,
        dc = CleanText(d.dc, 40),
    }
    if not out.dungeon then return nil end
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
                    t = Int(e.t, 0, 1000), late = e.late and true or nil }
            end
        end
    end
    out.roster = roster
    return out
end

-- Versions and trust ---------------------------------------------------------------------------

-- rec = { id, cur = version, pend = version or nil, heard = { [rev..hash] = { at, n } } }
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

local function NewVersion(rev, hash, d) return { rev = rev, hash = hash, d = d, wit = {} } end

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

-- One answer heard for this version (the sync and correction answers count them). The leader's
-- own counts as enough: nobody needs to answer after it.
local function Heard(rec, rev, hash, weight)
    rec.heard = rec.heard or {}
    local k = rev .. ":" .. hash
    local h = rec.heard[k]
    local now = GetTime()
    if not h or now - h.at > HEARD_FOR then h = { at = now, n = 0 } end
    h.n = h.n + (weight or 1)
    h.at = now
    rec.heard[k] = h
end

local function HeardEnough(rec, v, need)
    local h = rec.heard and rec.heard[v.rev .. ":" .. v.hash]
    return h ~= nil and GetTime() - h.at <= HEARD_FOR and h.n >= need
end

-- What I'd show: the version a player sees (confirmed if there is one).
function Schedule:Current(rec) return rec and rec.cur end

-- A version arrived (SCH, or one I made). Returns true when what I hold changed.
local function Take(id, rev, hash, d, sender, fl, isSelf)
    local w = World()
    if not w then return false end
    local rec = w.recs[id]
    local fromLeader = isSelf or FromLeader(rec, d, sender)
    if not rec then
        rec = { id = id }
        w.recs[id] = rec
    end
    local cur, pend = rec.cur, rec.pend
    if not isSelf then Heard(rec, rev, hash, fromLeader and WITNESSES or 1) end

    if not cur then
        rec.cur = NewVersion(rev, hash, d)
        Witness(rec.cur, sender, fl, fromLeader)
        return true
    end
    if Same(cur, { rev = rev, hash = hash }) then
        local was = cur.conf
        Witness(cur, sender, fl, fromLeader)
        return cur.conf ~= was
    end
    if rev == cur.rev then
        -- Same number, other content: only the leader's settles it.
        if fromLeader then
            rec.cur, rec.pend = NewVersion(rev, hash, d), nil
            Witness(rec.cur, sender, fl, true)
            return true
        end
        return false
    end
    if rev < cur.rev then return false end -- an older one
    -- Newer than mine.
    if fromLeader or not cur.conf then
        rec.cur = NewVersion(rev, hash, d)
        if pend and pend.rev <= rev then rec.pend = nil end
        Witness(rec.cur, sender, fl, fromLeader)
        return true
    end
    -- Mine is confirmed, this one isn't: kept aside (shown as "may have changed").
    if not pend or rev > pend.rev or (rev == pend.rev and hash ~= pend.hash and not pend.conf) then
        rec.pend = NewVersion(rev, hash, d)
        pend = rec.pend
    end
    if Same(pend, { rev = rev, hash = hash }) then
        Witness(pend, sender, fl, false)
        if pend.conf then
            rec.cur, rec.pend = pend, nil
        end
    end
    return true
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

local function Broadcast(msgType, payload)
    ns.Comm:Send(msgType, payload)
    if ns.Alliance:IsActive() then
        -- (each scope gets its own table: Comm adds fields to it)
        local copy = {}
        for k, v in pairs(payload) do copy[k] = v end
        ns.Comm:SendAlly(msgType, copy)
    end
end

local function SendVersion(rec, v)
    v = v or rec.cur
    if not v then return end
    local leading = Leads(v.d, ns.FullName("player"))
    Broadcast("SCH", { id = rec.id, rev = v.rev, h = v.hash, d = v.d, fl = (leading or v.fl) and true or nil })
end

-- Leader side: a new version of my group, kept and sent.
local function Publish(id, d)
    local w = World()
    if not w then return nil end
    d = CleanData(d)
    if not d then return nil end
    local rec = w.recs[id]
    local rev = rec and rec.cur and rec.cur.rev + 1 or 1
    local hash = Hash(d)
    Take(id, rev, hash, d, ns.FullName("player"), true, true)
    SendVersion(w.recs[id])
    if Locked() then owed = true end
    Changed()
    return w.recs[id]
end

-- Expiry ---------------------------------------------------------------------------------------

local function Prune()
    local w = World()
    if not w then return end
    local now = GetServerTime()
    local list = {}
    for id, rec in pairs(w.recs) do
        local d = rec.cur and rec.cur.d
        if not d or now > d.start + KEEP_AFTER then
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
end

-- Leader API ---------------------------------------------------------------------------------------

local idSerial = 0
local function NewId()
    idSerial = idSerial + 1
    return format("%s#%d%03d", MyKey(), GetServerTime(), (math.random(0, 999) + idSerial) % 1000)
end

-- Posts a new scheduled group. fields: dungeon, title, zone, note, size, comp, start (server
-- time), co, newbies, discord, dc (Discord channel), me = { r = my role, c = class, l = level }
-- (the leader takes a place, accepted). Returns its id, or nil and why.
function Schedule:Create(fields)
    local now = GetServerTime()
    if type(fields) ~= "table" or not tonumber(fields.start) then return nil, "start" end
    if fields.start <= now or fields.start > now + AHEAD_MAX then return nil, "start" end
    local d = {}
    for k, v in pairs(fields) do d[k] = v end
    d.me = nil
    d.leader, d.timeRev, d.roster = ns.FullName("player"), 0, {}
    local me = fields.me
    if type(me) == "table" and ROLE_SET[me.r] then
        d.roster[1] = { n = d.leader, s = "accepted", r = me.r, roles = { me.r }, c = me.c, l = me.l, t = 0 }
    end
    local id = NewId()
    if not Publish(id, d) then return nil, "data" end
    return id
end

local function MineToChange(id)
    local w = World()
    local rec = w and w.recs[id]
    local v = rec and rec.cur
    if not v or v.d.cancelled or not Leads(v.d, ns.FullName("player")) then return nil end
    local d = {}
    for k, x in pairs(v.d) do d[k] = x end
    local roster = {}
    for i, e in ipairs(v.d.roster or {}) do
        local copy = {}
        for k, x in pairs(e) do copy[k] = x end
        roster[i] = copy
    end
    d.roster = roster
    return d, rec
end

-- What the leader sets (Create's fields, me apart): all of them replaced by Update's all.
local SETTINGS = { "dungeon", "title", "zone", "note", "size", "comp", "newbies", "discord", "dc", "start" }

-- Changes my group: fields as for Create. Only the fields given change, unless fields.all: then
-- every setting is the one given (a missing one cleared). me: my new role (and class, level).
-- A new start time or dungeon (activity type) raises timeRev: members confirm again.
function Schedule:Update(id, fields)
    local d = MineToChange(id)
    if not d then return false end
    local oldStart, oldDungeon = d.start, d.dungeon
    if fields.all then
        for _, k in ipairs(SETTINGS) do d[k] = fields[k] end
        d.start = fields.start or oldStart
    else
        for k, v in pairs(fields) do d[k] = v end
    end
    d.all, d.me = nil, nil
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
    if d.start ~= oldStart then
        local now = GetServerTime()
        if d.start <= now or d.start > now + AHEAD_MAX then return false end
    end
    if d.start ~= oldStart or d.dungeon ~= oldDungeon then
        d.timeRev = (d.timeRev or 0) + 1
        -- (the leader keeps up with their own new time)
        local myKey = MyKey()
        for _, e in ipairs(d.roster) do
            if ns.NameKey(e.n) == myKey then e.t = d.timeRev end
        end
    end
    return Publish(id, d) ~= nil
end

function Schedule:Cancel(id)
    local d = MineToChange(id)
    if not d then return false end
    return Publish(id, { leader = d.leader, start = d.start, cancelled = true, title = d.title, dungeon = d.dungeon }) ~= nil
end

-- Started: it's a normal group now (Groups.lua, its plan field), so the copies leave the planned list.
function Schedule:MarkStarted(id)
    local d = MineToChange(id)
    if not d or d.started then return false end
    d.started = true
    return Publish(id, d) ~= nil
end

-- Accept, set as backup or decline someone who signed up; role: the one I give them (accepted).
function Schedule:Decide(id, name, status, role)
    local d = MineToChange(id)
    if not d or not STATUS_SET[status] then return false end
    local key = ns.NameKey(name)
    for _, e in ipairs(d.roster) do
        if ns.NameKey(e.n) == key then
            e.s = status
            e.r = role or e.r
            return Publish(id, d) ~= nil
        end
    end
    return false
end

-- Member API -------------------------------------------------------------------------------------

-- signup = { leader, op = "join" | "leave", roles, c, l, sent (time), acked }
local function SendSign(id, s)
    s.sent = GetServerTime()
    Broadcast("SCH_SIGN", { id = id, to = s.leader, op = s.op, roles = s.roles, c = s.c, l = s.l, late = s.late })
end

function Schedule:SignUp(id, roles, class, level)
    local w = World()
    local rec = w and w.recs[id]
    local v = rec and rec.cur
    roles = CleanRoles(roles)
    if not v or v.d.cancelled or not roles then return false end
    local mine = MySignups()
    mine[id] = { leader = v.d.leader, op = "join", roles = roles, c = class, l = level }
    SendSign(id, mine[id])
    Changed()
    return true
end

function Schedule:Withdraw(id)
    local mine = MySignups()
    local s = mine and mine[id]
    if not s then return false end
    s.op, s.acked = "leave", nil
    SendSign(id, s)
    Changed()
    return true
end

-- "I'll be late" (or not any more): the leader sees it on the roster. Goes like a sign-up.
function Schedule:SetLate(id, on)
    local mine = MySignups()
    local s = mine and mine[id]
    if not s or s.op ~= "join" then return false end
    s.late, s.acked = on and true or nil, nil
    SendSign(id, s)
    Changed()
    return true
end

-- My sign-up for a group (or nil), and where it stands as the group itself says.
function Schedule:MySignup(id)
    local mine = MySignups()
    return mine and mine[id]
end

-- Sign-ups not acknowledged yet, sent again (the leader was just heard, or a periodic check while
-- the roster says they're online).
local function ResendTo(leaderKey)
    local mine = MySignups()
    if not mine then return end
    for id, s in pairs(mine) do
        if not s.acked and (not leaderKey or ns.NameKey(s.leader) == leaderKey) then SendSign(id, s) end
    end
end

-- Lists ----------------------------------------------------------------------------------------------

-- Every scheduled group I know, not expired: { rec, ... } sorted by start time. Cancelled and
-- started ones included (the UI says so).
function Schedule:List()
    local w = World()
    local out = {}
    if not w then return out end
    for _, rec in pairs(w.recs) do
        if rec.cur then out[#out + 1] = rec end
    end
    table.sort(out, function(a, b) return a.cur.d.start < b.cur.d.start end)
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
-- leader's addon hasn't said it got it), "leaving" (withdrawn, not acknowledged), or nil.
local function StateOf(rec, s)
    local d = rec.cur.d
    if Leads(d, ns.FullName("player")) then return "leader" end
    if s and s.op == "leave" then return "leaving" end
    local key = MyKey()
    for _, e in ipairs(d.roster or {}) do
        if ns.NameKey(e.n) == key then
            if e.s ~= "declined" and (e.t or 0) < (d.timeRev or 0) then return "retime" end
            return e.s
        end
    end
    if s then return "sending" end
    return nil
end

function Schedule:MyState(rec)
    if not rec or not rec.cur then return nil end
    return StateOf(rec, self:MySignup(rec.id))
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

-- A planned group I'm in (or one of my characters is: its name second) starting less than
-- OVERLAP from this time, not counting exceptId. nil when there's none.
function Schedule:Overlap(start, exceptId)
    local w = World()
    if not w or not tonumber(start) then return nil end
    local chars = MyCharacters()
    local signups = w.signups[MyKey()] or {}
    for _, rec in ipairs(self:List()) do
        local d = rec.cur.d
        if rec.id ~= exceptId and not d.cancelled and not d.started and math.abs(d.start - start) < OVERLAP
            and GetServerTime() < d.start + START_WINDOW then
            if IN_IT[StateOf(rec, signups[rec.id])] then return rec, nil end
            local alt = AltIn(w, rec, chars)
            if alt then return rec, alt end
        end
    end
    return nil
end

-- When I may take the lead of a group its leader hasn't started (I'm accepted in it): LEAD_WAIT
-- after the start (at the start when the leader and co-leader are seen offline), plus LEAD_STEP
-- per accepted player before me on the roster who isn't seen offline, so two players rarely
-- start it at once. offline(name): true when that player is known to be offline. nil: not me.
function Schedule:TakeLeadAt(rec, offline)
    local d = rec and rec.cur and rec.cur.d
    if not d then return nil end
    local gone = offline(d.leader) and (not d.co or offline(d.co))
    local at = d.start + (gone and 0 or LEAD_WAIT)
    local me, rank = MyKey(), 0
    for _, e in ipairs(d.roster or {}) do
        local k = ns.NameKey(e.n)
        if k == me then return e.s == "accepted" and at + rank * LEAD_STEP or nil end
        if e.s == "accepted" and not Leads(d, e.n) and not offline(e.n) then rank = rank + 1 end
    end
    return nil
end

-- Reminders --------------------------------------------------------------------------------------
-- 10 min before the start ("soon") and at the start ("start", until START_WINDOW after it), once
-- each per start time (a new time reminds again), for the leader and the players signed up.
-- fn(rec, stage, state, real, alt): real = a real guild's group seen while in test mode; state
-- "alt": I'm not in it, another of my characters is (alt: its name).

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
        if d and not d.cancelled and not d.started then
            local stage
            if now >= d.start and now < d.start + START_WINDOW then
                stage = "start"
            elseif now >= d.start - REMIND_BEFORE and now < d.start then
                stage = "soon"
            end
            local state = stage and StateOf(rec, signups[id])
            local alt
            if stage and not state then
                alt = AltIn(w, rec, chars)
                if alt then state = "alt" end
            end
            if state and REMINDED[state] then
                local e = done[id] or {}
                done[id] = e
                if e[stage] ~= d.start then
                    e[stage] = d.start
                    if stage == "start" then e.soon = d.start end
                    for _, fn in ipairs(reminderFns) do fn(rec, stage, state, real, alt) end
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

-- A group as the group list reads one (Groups.lua listing fields): accepted players are its
-- members. Read only: made again each time.
function Schedule:AsListing(rec)
    local d = rec.cur.d
    local members = {}
    for _, e in ipairs(d.roster or {}) do
        if e.s == "accepted" then
            local key = ns.NameKey(e.n)
            members[key] = { key = key, name = e.n, class = e.c, role = e.r, level = e.l }
        end
    end
    local tag = ns.Groups and ns.Groups.TagFor(d.leader) -- (an allied guild's leader: their guild's tag)
    return { id = rec.id, scheduled = rec, dungeon = d.dungeon, leader = d.leader, tag = tag, shared = tag and true or nil,
        size = d.size or ns.DungeonSize(d.dungeon), composition = d.comp, members = members, pending = {},
        title = d.title, zone = d.zone, note = d.note, newbies = d.newbies, discord = d.discord,
        discordChannel = d.dc, start = d.start, cancelled = d.cancelled }
end

-- Handlers ---------------------------------------------------------------------------------------

local function OnVersion(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or #p.id > 80 then return end
    local rev = Int(p.rev, 1, 1e6)
    local d = CleanData(p.d)
    if not rev or not d then return end
    local hash = Hash(d)
    if hash ~= p.h then return end -- not what the sender says it is: dropped
    -- (the id starts with the leader's name: no one makes versions of another leader's ids)
    if p.id:sub(1, #ns.NameKey(d.leader) + 1) ~= ns.NameKey(d.leader) .. "#" then return end
    if Take(p.id, rev, hash, d, sender, p.fl, false) then Changed() end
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

local function OnSync(sender, p, isSelf)
    if isSelf or type(p) ~= "table" then return end
    local w = World()
    if not w then return end
    local have = ParseHave(p.have)
    ResendTo(ns.NameKey(sender))
    for id, rec in pairs(w.recs) do
        local v = rec.cur
        local theirs = have[id]
        if v and (not theirs or theirs.rev < v.rev) then
            local leading = Leads(v.d, ns.FullName("player"))
            -- The leader answers first; others wait, and stay quiet once two answers came.
            local delay = leading and (0.3 + math.random() * 0.7) or (ANSWER_MIN + math.random() * (ANSWER_MAX - ANSWER_MIN))
            C_Timer.After(delay, function()
                local now = w.recs[id]
                if not now or now.cur ~= v then return end
                if not leading and HeardEnough(now, v, WITNESSES) then return end
                SendVersion(now, v)
            end)
        end
    end
end

local function OnSign(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or not ns.IsMe(p.to) then return end
    local d = MineToChange(p.id)
    if not d then return end
    local key = ns.NameKey(sender)
    local entry, index
    for i, e in ipairs(d.roster) do
        if ns.NameKey(e.n) == key then entry, index = e, i end
    end
    local changed = false
    if p.op == "join" then
        local roles = CleanRoles(p.roles)
        if roles then
            if not entry then
                if #d.roster < MAX_ROSTER then
                    d.roster[#d.roster + 1] = { n = sender, s = "waiting", roles = roles,
                        c = type(p.c) == "string" and p.c or nil, l = Int(p.l, 1, 100), t = d.timeRev,
                        late = p.late and true or nil }
                    changed = true
                end
            elseif entry.s == "declined" then
                -- (declined stays declined: signing up again doesn't undo it)
            else
                local same = table.concat(entry.roles or {}, ",") == table.concat(roles, ",")
                local late = p.late and true or nil
                if not same or entry.t ~= d.timeRev or entry.late ~= late then
                    entry.roles, entry.t, entry.late = roles, d.timeRev, late
                    changed = true
                end
            end
        end
    elseif p.op == "leave" and entry then
        table.remove(d.roster, index)
        changed = true
    end
    if changed then Publish(p.id, d) end
    Broadcast("SCH_ACK", { id = p.id, to = sender, op = p.op })
end

local function OnAck(sender, p, isSelf)
    if isSelf or type(p) ~= "table" or type(p.id) ~= "string" or not ns.IsMe(p.to) then return end
    local mine = MySignups()
    local s = mine and mine[p.id]
    if not s or ns.NameKey(s.leader) ~= ns.NameKey(sender) or s.op ~= p.op then return end
    if s.op == "leave" then mine[p.id] = nil else s.acked = true end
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
    C_Timer.NewTicker(300, function() Prune() end)
    C_Timer.After(15, function() Schedule:CheckReminders() end)
    C_Timer.NewTicker(REMIND_EVERY, function()
        Schedule:CheckReminders()
        Schedule:CheckLockdown()
    end)
    C_Timer.NewTicker(LEADER_RECHECK, function()
        local mine = MySignups()
        if not mine then return end
        for _, s in pairs(mine) do
            local m = not s.acked and ns.Guild:GetMember(s.leader)
            if m and m.online then ResendTo(ns.NameKey(s.leader)) end
        end
    end)
end

-- For the Debug page: copies held (not confirmed, cancelled, mine) and my sign-ups the leader's
-- addon hasn't acknowledged.
function Schedule:Stats()
    local st = { held = 0, unconfirmed = 0, cancelled = 0, mine = 0, unacked = 0 }
    local w = World()
    if not w then return st end
    local me = ns.FullName("player")
    for _, rec in pairs(w.recs) do
        if rec.cur then
            st.held = st.held + 1
            if not rec.cur.conf or rec.pend then st.unconfirmed = st.unconfirmed + 1 end
            if rec.cur.d.cancelled then st.cancelled = st.cancelled + 1 end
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
