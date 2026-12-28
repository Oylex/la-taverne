-- Scheduled groups scenarios (LaTaverne/Schedule.lua): players of two guilds keep copies of the
-- scheduled groups in step peer to peer, with logins, logouts, cancels, sign-ups while the
-- leader is away, and a player who lies. Each scenario returns its failures (empty: passed).
local World = require("world")

local DAY = 24 * 3600

-- Two guilds of five, everyone logged in and on the alliance channel. Saved data kept across
-- logins (a scheduled group lives in the saved copies).
local function Setup(seed, opts, loss)
    local w = World.new({ addonDir = opts.addonDir, seed = seed, trace = opts.trace, loss = loss,
        modules = { "Schedule.lua" }, persist = true })
    w:AddGuild("Alpha", "A")
    w:AddGuild("Beta", "B")
    local p = {}
    for i = 1, 5 do p[#p + 1] = w:AddPlayer("Alpha", "Alpha" .. i) end
    for i = 1, 5 do p[#p + 1] = w:AddPlayer("Beta", "Beta" .. i) end
    for _, c in ipairs(p) do c:Login(1) end
    w:Run(100) -- (past the login catch-up: a leader takes sign-ups from then)
    return w, p
end

local function Now(w) return w.chunks and (1764000000 + math.floor(w.now)) end

local function Post(c, hours, extra)
    local fields = { dungeon = "dm", start = Now(c.world) + math.floor(hours * 3600), note = "test run" }
    for k, v in pairs(extra or {}) do fields[k] = v end
    local id, why = c.ns.Schedule:Create(fields)
    assert(id, "Create refused: " .. tostring(why))
    return id
end

-- What c holds for id: its current version (or nil).
local function Cur(c, id)
    local rec = c.ns.Schedule:Get(id)
    return rec and rec.cur, rec
end

-- Everyone online must hold rev (and confirmed, when conf), with the start time when given.
local function Expect(fails, w, id, rev, conf, check)
    for _, c in ipairs(w:Online()) do
        local v = Cur(c, id)
        if not v then
            fails[#fails + 1] = c.name .. ": doesn't have the group"
        elseif v.rev ~= rev then
            fails[#fails + 1] = string.format("%s: has rev %d, not %d", c.name, v.rev, rev)
        elseif conf and not v.conf then
            fails[#fails + 1] = c.name .. ": has it, not confirmed"
        elseif check then
            local bad = check(v, c)
            if bad then fails[#fails + 1] = c.name .. ": " .. bad end
        end
    end
    return fails
end

local function Sent(w, msgType) return w.sent[msgType] or 0 end

local S = {}

S[#S + 1] = { name = "sched: post reaches everyone, confirmed",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 20)
        w:Run(30)
        return Expect({}, w, id, 1, true)
    end }

S[#S + 1] = { name = "sched: offline player catches up from others",
    about = "the leader posts while a player is offline, then logs out; the player logs in and gets "
        .. "it confirmed by two players who saw it from the leader",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        p[7]:Logout()
        w:Run(30)
        local id = Post(p[1], 20)
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        p[7]:Login(2)
        w:Run(60)
        return Expect({}, w, id, 1, true)
    end }

S[#S + 1] = { name = "sched: a cancel isn't undone by an old copy",
    about = "a player keeps a copy, goes offline; the leader cancels and logs out; the player comes back "
        .. "with the old copy: everyone ends on the cancel",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[8]:Logout()
        w:Run(30)
        p[1].ns.Schedule:Cancel(id)
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        p[8]:Login(2)
        w:Run(90)
        return Expect({}, w, id, 2, true, function(v) return not v.d.cancelled and "not cancelled" or nil end)
    end }

S[#S + 1] = { name = "sched: a new time reaches a player who missed it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[9]:Logout()
        w:Run(30)
        local later = Now(w) + 40 * 3600
        p[1].ns.Schedule:Update(id, { start = later })
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        p[9]:Login(2)
        w:Run(60)
        return Expect({}, w, id, 2, true, function(v)
            if v.d.start ~= later then return "old start time" end
            if v.d.timeRev ~= 1 then return "timeRev not raised" end
        end)
    end }

S[#S + 1] = { name = "sched: one liar can't move a group",
    about = "a player sends a made-up newer version (other time, says it saw it from the leader): "
        .. "nobody takes it as confirmed, the leader's version stays",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[1]:Logout()
        w:Run(30)
        local liar = p[4]
        local v = Cur(liar, id)
        local d = {}
        for k, x in pairs(v.d) do d[k] = x end
        d.start = d.start + 5 * 3600
        local h = liar.ns.Schedule.Hash(d)
        liar.ns.Comm:Send("SCH", { id = id, rev = 7, h = h, d = d, fl = true })
        liar.ns.Comm:SendAlly("SCH", { id = id, rev = 7, h = h, d = d, fl = true })
        w:Run(30)
        -- A newcomer who never saw it: still the leader's version confirmed.
        p[10]:Logout()
        w:Run(30)
        p[10]:Login(2)
        w:Run(60)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            if c ~= liar then
                local cur, rec = Cur(c, id)
                if not cur or cur.rev ~= 1 or not cur.conf then
                    fails[#fails + 1] = c.name .. ": doesn't hold the leader's version, confirmed"
                end
                if rec and rec.pend and rec.pend.conf then fails[#fails + 1] = c.name .. ": the lie got confirmed" end
            end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: sign-up while the leader is offline",
    about = "a player signs up while the leader is away; it's sent when the leader is back, "
        .. "acknowledged, and everyone's copy lists them",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        local m = p[6]
        assert(m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60))
        w:Run(60)
        local fails = {}
        if m.ns.Schedule:MySignup(id).acked then fails[#fails + 1] = "acknowledged while the leader was offline" end
        p[1]:Login(2)
        w:Run(150)
        local s = m.ns.Schedule:MySignup(id)
        if not s or not s.acked then fails[#fails + 1] = "not acknowledged after the leader came back" end
        return Expect(fails, w, id, 2, true, function(v)
            for _, e in ipairs(v.d.roster) do
                if e.n == m.name and e.s == "waiting" then return nil end
            end
            return "the sign-up isn't in the roster"
        end)
    end }

S[#S + 1] = { name = "sched: sign-up sent at the member's next login",
    about = "the member signs up while the leader is away, logs out; the leader comes and goes; the "
        .. "member logs in while the leader is online: sent then",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        local m = p[6]
        m.ns.Schedule:SignUp(id, { "DAMAGER" }, "MAGE", 60)
        w:Run(10)
        m:Logout()
        w:Run(60)
        p[1]:Login(2)
        w:Run(120)
        m:Login(2)
        w:Run(60)
        local s = m.ns.Schedule:MySignup(id)
        return (s and s.acked) and {} or { "not acknowledged" }
    end }

S[#S + 1] = { name = "sched: withdraw, accepted, declined",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 30)
        w:Run(30)
        p[2].ns.Schedule:SignUp(id, { "TANK" }, "WARRIOR", 60)
        p[6].ns.Schedule:SignUp(id, { "DAMAGER" }, "MAGE", 60)
        p[7].ns.Schedule:SignUp(id, { "HEALER" }, "DRUID", 60)
        w:Run(20)
        p[1].ns.Schedule:Decide(id, p[2].name, "accepted", "TANK")
        p[1].ns.Schedule:Decide(id, p[7].name, "declined")
        w:Run(10)
        p[6].ns.Schedule:Withdraw(id)
        w:Run(30)
        local fails = {}
        if p[6].ns.Schedule:MyState(p[6].ns.Schedule:Get(id)) then fails[#fails + 1] = "still in it after withdrawing" end
        w:Run(400)
        if p[6].ns.Schedule:MySignup(id) then fails[#fails + 1] = "the withdrawal wasn't acknowledged" end
        local v = Cur(p[1], id)
        return Expect(fails, w, id, v.rev, true, function(x)
            local by = {}
            for _, e in ipairs(x.d.roster) do by[e.n] = e.s end
            if by[p[2].name] ~= "accepted" then return "tank not accepted" end
            if by[p[7].name] ~= "declined" then return "healer not declined" end
            if by[p[6].name] then return "withdrawn player still listed" end
        end)
    end }

S[#S + 1] = { name = "sched: my place in the group, through a new time",
    about = "the leader is on the roster from the start; a member goes sending, waiting, accepted; "
        .. "a new time asks them to confirm again; signing up again confirms it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 30, { me = { r = "TANK", c = "WARRIOR", l = 60 } })
        w:Run(30)
        local fails = {}
        local function Want(c, state, what)
            local got = c.ns.Schedule:MyState(c.ns.Schedule:Get(id))
            if got ~= state then fails[#fails + 1] = string.format("%s: %s, want %s", what, tostring(got), tostring(state)) end
        end
        Want(lead, "leader", "leader")
        Want(m, nil, "before signing up")
        local v = Cur(m, id)
        if not (v.d.roster[1] and v.d.roster[1].n == lead.name and v.d.roster[1].s == "accepted") then
            fails[#fails + 1] = "the leader isn't on the roster, accepted"
        end
        lead:Logout()
        w:Run(30)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(5)
        Want(m, "sending", "signed up, leader away")
        lead:Login(2)
        w:Run(150)
        Want(m, "waiting", "the leader got it")
        lead.ns.Schedule:Decide(id, m.name, "accepted", "HEALER")
        w:Run(20)
        Want(m, "accepted", "accepted")
        lead.ns.Schedule:Update(id, { start = Now(w) + 40 * 3600 })
        w:Run(20)
        Want(m, "retime", "after a new time")
        Want(lead, "leader", "leader after a new time")
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        Want(m, "accepted", "confirmed again")
        m.ns.Schedule:Withdraw(id)
        -- (no time passes: the acknowledgement takes a moment)
        Want(m, "leaving", "withdrawn, not acknowledged yet")
        w:Run(20)
        Want(m, nil, "withdrawn")
        return fails
    end }

S[#S + 1] = { name = "sched: the leader edits everything",
    about = "an edit replaces every setting (a cleared note or option is cleared), keeps the "
        .. "sign-ups, changes the leader's role; a new dungeon asks members again, a new note doesn't",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 30, { me = { r = "TANK", c = "WARRIOR", l = 60 }, newbies = true, discord = true,
            dc = "raid-1" })
        w:Run(30)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        local start = Cur(lead, id).d.start
        local ok = lead.ns.Schedule:Update(id, { all = true, dungeon = "sm", size = 5, start = start,
            me = { r = "DAMAGER", c = "WARRIOR", l = 60 } })
        local fails = {}
        if not ok then fails[#fails + 1] = "Update refused" end
        w:Run(30)
        Expect(fails, w, id, 3, true, function(v)
            local d = v.d
            if d.dungeon ~= "sm" then return "dungeon " .. tostring(d.dungeon) end
            if d.note or d.newbies or d.discord or d.dc then return "a cleared setting is still there" end
            if d.timeRev ~= 1 then return "a new dungeon: timeRev " .. tostring(d.timeRev) .. ", want 1" end
            if d.all or d.me then return "the edit's own fields were kept" end
            local r1, r2 = d.roster[1], d.roster[2]
            if not (r1 and r1.r == "DAMAGER" and r1.roles[1] == "DAMAGER") then return "the leader's role wasn't changed" end
            if not (r2 and r2.n == m.name) then return "the sign-up was lost" end
        end)
        if m.ns.Schedule:MyState(m.ns.Schedule:Get(id)) ~= "retime" then fails[#fails + 1] = "member not asked after a new dungeon" end
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.ns.Schedule:Update(id, { note = "bring water" })
        w:Run(20)
        local state = m.ns.Schedule:MyState(m.ns.Schedule:Get(id))
        if state == "retime" then fails[#fails + 1] = "member asked again after a new note" end
        return fails
    end }

S[#S + 1] = { name = "sched: reminders before and at the start",
    about = "the leader and the players signed up get one reminder 10 min before and one at the "
        .. "start; a new time reminds again; nobody else gets any; none once it started",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, other = p[1], p[6], p[3]
        local got = {}
        for _, c in ipairs({ lead, m, other }) do
            got[c.name] = {}
            c.ns.Schedule:OnReminder(function(rec, stage, state)
                local list = got[c.name]
                list[#list + 1] = stage .. ":" .. state
            end)
        end
        local id = Post(lead, 0.5, { me = { r = "TANK", c = "WARRIOR", l = 60 } }) -- in 30 min
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.ns.Schedule:Decide(id, m.name, "accepted", "HEALER")
        w:Run(20)
        local fails = {}
        local function Want(c, want, what)
            local have = table.concat(got[c.name], ",")
            if have ~= want then fails[#fails + 1] = string.format("%s, %s: %q, want %q", what, c.name, have, want) end
        end
        Want(lead, "", "nothing yet")
        w:Run(25 * 60) -- 4 min before the start
        Want(lead, "soon:leader", "10 min before")
        Want(m, "soon:accepted", "10 min before")
        Want(other, "", "not signed up")
        w:Run(6 * 60)
        Want(lead, "soon:leader,start:leader", "at the start")
        Want(m, "soon:accepted,start:accepted", "at the start")
        -- A new time: reminded again then, and the member is asked again (retime).
        lead.ns.Schedule:Update(id, { start = Now(w) + 15 * 60 })
        w:Run(10 * 60)
        Want(lead, "soon:leader,start:leader,soon:leader", "new time, 10 min before")
        Want(m, "soon:accepted,start:accepted,soon:retime", "new time, 10 min before")
        lead.ns.Schedule:MarkStarted(id)
        w:Run(10 * 60)
        Want(lead, "soon:leader,start:leader,soon:leader", "started: no more")
        local v = Cur(m, id)
        if not (v and v.d.started) then fails[#fails + 1] = "the member's copy isn't marked started" end
        return fails
    end }

S[#S + 1] = { name = "sched: I'll be late reaches the leader",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[7]
        local id = Post(lead, 2)
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "DAMAGER" }, "MAGE", 60)
        w:Run(20)
        lead.ns.Schedule:Decide(id, m.name, "accepted", "DAMAGER")
        w:Run(20)
        local fails = {}
        local function Late(want, what)
            local d = Cur(lead, id).d
            local entry
            for _, e in ipairs(d.roster) do if e.n == m.name then entry = e end end
            if not entry then fails[#fails + 1] = what .. ": not on the roster" return end
            if (entry.late ~= nil) ~= want then fails[#fails + 1] = what .. ": late " .. tostring(entry.late) end
            if want and entry.late ~= d.start then fails[#fails + 1] = what .. ": late for " .. tostring(entry.late) .. ", not its date" end
            if entry.s ~= "accepted" then fails[#fails + 1] = what .. ": status " .. tostring(entry.s) end
        end
        if not m.ns.Schedule:SetLate(id, true) then fails[#fails + 1] = "SetLate refused" end
        w:Run(20)
        Late(true, "late")
        local s = m.ns.Schedule:MySignup(id)
        if not (s and s.acked) then fails[#fails + 1] = "late not acknowledged" end
        m.ns.Schedule:SetLate(id, false)
        w:Run(20)
        Late(false, "not late any more")
        return fails
    end }

S[#S + 1] = { name = "sched: a change during a boss fight reaches everyone after it",
    about = "the chat lockdown drops what's sent or due meanwhile: the leader sends again a change "
        .. "made in one, a player who was in one asks again after it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[8]
        local id = Post(lead, 5)
        w:Run(30)
        lead:Lockdown(90)
        w:Run(5)
        lead.ns.Schedule:Update(id, { note = "bring water" })
        w:Run(150)
        local fails = Expect({}, w, id, 2, true)
        m:Lockdown(90)
        w:Run(5)
        lead.ns.Schedule:Update(id, { note = "bring food" })
        w:Run(150)
        local v = Cur(m, id)
        if not (v and v.rev == 3) then fails[#fails + 1] = m.name .. ": missed the change made during its fight" end
        return fails
    end }

S[#S + 1] = { name = "sched: taking the lead, one player at a time",
    about = "players accepted get Take the lead a minute apart, in roster order, skipping those seen "
        .. "offline; at the start when the leader is seen offline",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, a, b, c = p[1], p[2], p[3], p[6]
        local id = Post(lead, 1)
        w:Run(20)
        for _, x in ipairs({ a, b, c }) do
            x.ns.Schedule:SignUp(id, { "DAMAGER" }, "MAGE", 60)
            w:Run(20)
        end
        for _, x in ipairs({ a, b, c }) do lead.ns.Schedule:Decide(id, x.name, "accepted", "DAMAGER") end
        w:Run(30)
        local fails = {}
        local start = Cur(a, id).d.start
        local function Off(set) return function(name) return set[name] or false end end
        local function Want(x, offline, want, what)
            local at = x.ns.Schedule:TakeLeadAt(x.ns.Schedule:Get(id), offline)
            local d = at and at - start
            if d ~= want then fails[#fails + 1] = string.format("%s, %s: %s, want %s", what, x.name, tostring(d), tostring(want)) end
        end
        local none = Off({})
        Want(a, none, 300, "leader online")
        Want(b, none, 360, "leader online")
        Want(c, none, 420, "leader online")
        Want(lead, none, nil, "the leader")
        Want(c, Off({ [lead.name] = true, [a.name] = true }), 60, "leader and first offline")
        return fails
    end }

S[#S + 1] = { name = "sched: overlapping groups and my other characters",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, alt = p[1], p[2], p[3]
        local id = Post(lead, 30)
        w:Run(20)
        alt.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(30)
        local fails = {}
        local start = Cur(m, id).d.start
        local S2 = m.ns.Schedule
        if S2:Overlap(start + 3600) then fails[#fails + 1] = "an overlap with a group I'm not in" end
        if S2:AltIn(S2:Get(id)) then fails[#fails + 1] = "an alt before it's mine" end
        -- The other character is mine (same account).
        m.ns.db.chars = m.ns.db.chars or {}
        m.ns.db.chars[alt.name] = {}
        local name, how = S2:AltIn(S2:Get(id))
        if name ~= alt.name or how ~= "signed" then fails[#fails + 1] = "alt: " .. tostring(name) .. " " .. tostring(how) end
        local rec, with = S2:Overlap(start + 3600)
        if not rec or with ~= alt.name then fails[#fails + 1] = "no overlap through my other character" end
        if lead.ns.Schedule:Overlap(start + 3 * 3600) then fails[#fails + 1] = "an overlap 3 h apart" end
        if not lead.ns.Schedule:Overlap(start - 1800) then fails[#fails + 1] = "no overlap for the leader 30 min before" end
        if lead.ns.Schedule:Overlap(start, id) then fails[#fails + 1] = "the group overlaps itself" end
        return fails
    end }

S[#S + 1] = { name = "sched: a login that's up to date gets no answer",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        Post(p[1], 30)
        Post(p[6], 50)
        w:Run(60)
        p[3]:Logout()
        w:Run(30)
        local before = Sent(w, "SCH")
        p[3]:Login(2)
        w:Run(150) -- (both syncs: 10 s and 2 min after login)
        local n = Sent(w, "SCH") - before
        return n == 0 and {} or { n .. " SCH sent for a player who had everything" }
    end }

S[#S + 1] = { name = "sched: a login that lacks a group gets few answers",
    about = "eight players hold the group, the leader is offline: the newcomer needs two answers, "
        .. "not eight",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        p[5]:Logout()
        w:Run(30)
        local id = Post(p[1], 30)
        w:Run(30)
        p[1]:Logout()
        w:Run(60)
        local before = Sent(w, "SCH")
        p[5]:Login(2)
        w:Run(60)
        local n = Sent(w, "SCH") - before
        local fails = Expect({}, w, id, 1, true)
        if n > 4 then fails[#fails + 1] = n .. " answers (4 at most)" end
        return fails
    end }

S[#S + 1] = { name = "sched: several logins at once, no burst of answers",
    about = "three players lacking the leader's two groups ask within a second: everyone hears an "
        .. "answer, so the leader doesn't answer each asker on its own (the alliance channel refuses a "
        .. "burst): never the same group twice within 10 s (an asker who came after an answer gets "
        .. "one after that gap), the groups not in the same second",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        for i = 3, 5 do p[i]:Logout() end
        w:Run(30)
        local a = Post(p[1], 30)
        local b = Post(p[1], 50)
        w:Run(60)
        local sends = {} -- the leader's SCH: { id, at }
        local send = w.SendGuild
        w.SendGuild = function(self, from, msgType, payload)
            if msgType == "SCH" and from == p[1] then sends[#sends + 1] = { id = payload.id, at = self.now } end
            return send(self, from, msgType, payload)
        end
        for i = 3, 5 do
            w:After((i - 3) * 0.4, function() p[i]:Login(2) end)
        end
        w:Run(60)
        local fails = Expect({}, w, a, 1, true)
        Expect(fails, w, b, 1, true)
        if #sends > 4 then fails[#fails + 1] = #sends .. " SCH from the leader (4 at most)" end
        for i = 2, #sends do
            local gap = sends[i].at - sends[i - 1].at
            if gap < 1 then fails[#fails + 1] = string.format("two SCH %.1f s apart", gap) end
            for j = 1, i - 1 do
                if sends[j].id == sends[i].id and sends[i].at - sends[j].at < 9.9 then
                    fails[#fails + 1] = string.format("a group sent twice %.1f s apart", sends[i].at - sends[j].at)
                end
            end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: a big guild, a login that lacks a day of groups gets few answers", once = true,
    about = "70 players in two guilds hold 12 groups (half of their leaders offline). One who lacks "
        .. "them all logs in: about two answers a group, not one from everyone who hasn't heard the "
        .. "others yet, and not all in the same second; all confirmed before the catch-up ends",
    run = function(seed, opts)
        local w = World.new({ addonDir = opts.addonDir, seed = seed, trace = opts.trace,
            modules = { "Schedule.lua" }, persist = true })
        w:AddGuild("Alpha", "A")
        w:AddGuild("Beta", "B")
        local p = {}
        for i = 1, 50 do p[i] = w:AddPlayer("Alpha", "Alpha" .. i) end
        for i = 51, 70 do p[i] = w:AddPlayer("Beta", "Beta" .. i) end
        for i, c in ipairs(p) do if i ~= 50 then c:Login(1) end end
        w:Run(100)
        local ids = {}
        for i = 1, 12 do ids[i] = Post(p[i], 20 + i) w:Run(3) end
        for i = 1, 6 do p[i]:Logout() end
        w:Run(60)
        local times = {}
        local send = w.SendGuild
        w.SendGuild = function(self, from, msgType, payload)
            if msgType == "SCH" then times[#times + 1] = self.now end
            return send(self, from, msgType, payload)
        end
        p[50]:Login(2)
        w:Run(80)
        local fails, most = {}, 0
        for i, t in ipairs(times) do
            local n = 0
            for j = i, #times do if times[j] < t + 1 then n = n + 1 end end
            most = math.max(most, n)
        end
        if #times > 28 then fails[#fails + 1] = #times .. " answers for 12 groups (28 at most)" end
        if most > 12 then fails[#fails + 1] = most .. " answers in the same second (12 at most)" end
        for _, id in ipairs(ids) do
            local v = Cur(p[50], id)
            if not (v and v.conf) then fails[#fails + 1] = "a group is missing or not confirmed" end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: messages lost, a relog catches up",
    about = "10 % of deliveries lost: a player may miss a change (no timer re-sends it), and gets it "
        .. "back at their next login (two syncs: 10 s and 2 min after it)",
    run = function(seed, opts)
        local w, p = Setup(seed, opts, 0.1)
        local id = Post(p[1], 30)
        w:Run(30)
        p[1].ns.Schedule:Update(id, { note = "bring water" })
        w:Run(30)
        for i = 2, #p do
            local v = Cur(p[i], id)
            if not v or v.rev ~= 2 then
                p[i]:Logout()
                w:Run(30)
                p[i]:Login(2)
            end
        end
        w:Run(180)
        return Expect({}, w, id, 2, false)
    end }

S[#S + 1] = { name = "sched: expired groups are dropped",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 1)
        w:Run(30)
        w:Run(3 * 3600 + 600)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            if c.ns.Schedule:Get(id) then fails[#fails + 1] = c.name .. ": still holds it 3 h after the start" end
        end
        return fails
    end }

-- Signs up, then the leader accepts (as DAMAGER unless said).
local function Join(w, lead, id, m, role)
    m.ns.Schedule:SignUp(id, { role or "DAMAGER" }, "MAGE", 60)
    w:Run(20)
    local got = lead.ns.Schedule:Decide(id, m.name, "accepted", role or "DAMAGER")
    w:Run(20)
    return got
end

local function Entry(c, id, name)
    local v = Cur(c, id)
    for _, e in ipairs(v and v.d.roster or {}) do
        if e.n == name then return e end
    end
    return nil
end

S[#S + 1] = { name = "sched: a weekly group comes back every week",
    about = "Tuesday and Thursday: after the first date, everyone's next date is the second one, then the "
        .. "next week's; the leader's addon moves the group on, its marks of past dates dropped",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[7]
        local id = Post(lead, 2, { rep = { 0, 2 * DAY }, me = { r = "TANK", c = "WARRIOR", l = 60 } })
        w:Run(20)
        local first = Cur(m, id).d.start
        local fails = {}
        local function Next(c, want, what)
            local got = c.ns.Schedule:When(c.ns.Schedule:Get(id))
            if got ~= want then fails[#fails + 1] = string.format("%s, %s: next %s, want +%s h", what, c.name,
                tostring(got and (got - first) / 3600), tostring((want - first) / 3600)) end
        end
        Next(m, first, "before")
        if not m.ns.Schedule:IsWeekly(m.ns.Schedule:Get(id)) then fails[#fails + 1] = "not weekly" end
        Join(w, lead, id, m)
        m.ns.Schedule:SetLate(id, true)
        w:Run(20)
        w:Run(3 * 3600) -- the first date is over
        Next(m, first + 2 * DAY, "after the first date")
        Next(lead, first + 2 * DAY, "after the first date")
        local v = Cur(m, id)
        if v.d.start ~= first + 2 * DAY then fails[#fails + 1] = "the leader didn't move it on: start +" .. (v.d.start - first) / 3600 .. " h" end
        if not (v.d.rep and v.d.rep[2] == 5 * DAY) then fails[#fails + 1] = "week dates not moved on" end
        local e = Entry(m, id, m.name)
        if not e or e.s ~= "accepted" then fails[#fails + 1] = "the player didn't stay accepted" end
        if e and e.late then fails[#fails + 1] = "late for a past date kept" end
        w:Run(2 * DAY)
        Next(m, first + 7 * DAY, "after the second date")
        if m.ns.Schedule:IsOver(m.ns.Schedule:Get(id)) then fails[#fails + 1] = "a weekly group is over" end
        return fails
    end }

S[#S + 1] = { name = "sched: a cancelled weekly group doesn't come back",
    about = "a player keeps a weekly group's copy and goes offline; the leader cancels it; the player "
        .. "comes back a day after its date (an old copy lives 4 weeks): nobody ends with it alive again",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[8]
        local id = Post(lead, 2, { rep = { 0, 2 * DAY } })
        w:Run(30)
        m:Logout()
        w:Run(30)
        lead.ns.Schedule:Cancel(id)
        w:Run(DAY)
        m:Login(2)
        w:Run(120)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            local v = Cur(c, id)
            if v and not v.d.cancelled then fails[#fails + 1] = c.name .. ": holds it, not cancelled" end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: a cancelled group shows 30 min after I first see it",
    about = "a player offline during the cancel sees it at login, for 30 min from then; the record stays",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[7]
        local id = Post(lead, 20)
        w:Run(30)
        m:Logout()
        lead.ns.Schedule:Cancel(id)
        w:Run(3600)
        m:Login(2)
        w:Run(60)
        local S = m.ns.Schedule
        local fails = {}
        local rec = S:Get(id)
        if not (rec and rec.cur.d.cancelled) then return { "the player didn't get the cancel" } end
        if not S:CancelShown(rec) then fails[#fails + 1] = "hidden at once" end
        w:Run(25 * 60)
        if not S:CancelShown(rec) then fails[#fails + 1] = "hidden after 25 min" end
        w:Run(10 * 60)
        if S:CancelShown(rec) then fails[#fails + 1] = "still shown after 35 min" end
        if not S:Get(id) then fails[#fails + 1] = "the record was dropped" end
        if not lead.ns.Schedule:CancelShown(lead.ns.Schedule:Get(id)) then fails[#fails + 1] = "the leader, who never looked, has it hidden" end
        return fails
    end }

S[#S + 1] = { name = "sched: a weekly group nobody moves on is dropped",
    about = "its leader (and co-leader) gone for 4 weeks: everyone drops it; until then it stays",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 2, { rep = { 0 } })
        w:Run(20)
        lead:Logout()
        w:Run(3 * 7 * DAY)
        local fails = {}
        if not m.ns.Schedule:Get(id) then fails[#fails + 1] = "dropped after 3 weeks" end
        w:Run(8 * DAY)
        if m.ns.Schedule:Get(id) then fails[#fails + 1] = "still held after 4 weeks without the leader" end
        return fails
    end }

S[#S + 1] = { name = "sched: not this week",
    about = "an accepted player is out for the next date only: not counted, not reminded, can't take the "
        .. "lead; the date after, they're back",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, other = p[1], p[2], p[3]
        local id = Post(lead, 1, { rep = { 0 }, me = { r = "TANK", c = "WARRIOR", l = 60 } })
        w:Run(20)
        Join(w, lead, id, m)
        Join(w, lead, id, other)
        local S2 = m.ns.Schedule
        local rec = S2:Get(id)
        local date = S2:When(rec)
        local reminded = {}
        S2:OnReminder(function(_, stage, _, _, _, at) reminded[#reminded + 1] = stage .. "@" .. (at - date) end)
        S2:SetOut(id, date, true)
        w:Run(30)
        local fails = {}
        local e = Entry(lead, id, m.name)
        if not (e and e.out and e.out[1] == date) then fails[#fails + 1] = "the leader doesn't see the player out" end
        local c = lead.ns.Schedule:Counts(lead.ns.Schedule:Get(id), date)
        if c.going ~= 2 or c.out ~= 1 then fails[#fails + 1] = string.format("counts: %d going, %d out", c.going, c.out) end
        if S2:TakeLeadAt(rec, function() return true end) then fails[#fails + 1] = "out, and may take the lead" end
        w:Run(3600 + 1800)
        if #reminded > 0 then fails[#fails + 1] = "reminded while out: " .. table.concat(reminded, ",") end
        w:Run(7 * DAY - 1800) -- (past the next date: both reminders)
        if table.concat(reminded, ",") ~= "soon@" .. 7 * DAY .. ",start@" .. 7 * DAY then
            fails[#fails + 1] = "the next week: " .. table.concat(reminded, ",")
        end
        return fails
    end }

S[#S + 1] = { name = "sched: a full group fills its backups",
    about = "size 3 with the leader: two players accepted, the third goes to the backups; one moved "
        .. "to the backups makes room",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 3, { size = 3, me = { r = "TANK", c = "WARRIOR", l = 60 } })
        w:Run(20)
        local fails = {}
        local got = { Join(w, lead, id, p[2]), Join(w, lead, id, p[3]), Join(w, lead, id, p[6]) }
        if table.concat(got, ",") ~= "accepted,accepted,backup" then fails[#fails + 1] = "decided: " .. table.concat(got, ",") end
        lead.ns.Schedule:Decide(id, p[3].name, "backup")
        w:Run(20)
        local again = lead.ns.Schedule:Decide(id, p[6].name, "accepted", "DAMAGER")
        if again ~= "accepted" then fails[#fails + 1] = "no room after one moved to the backups: " .. tostring(again) end
        w:Run(20)
        local c = p[8].ns.Schedule:Counts(p[8].ns.Schedule:Get(id))
        if c.going ~= 3 or c.backup ~= 1 then fails[#fails + 1] = string.format("others see %d going, %d backups", c.going, c.backup) end
        return fails
    end }

S[#S + 1] = { name = "sched: the co-leader takes sign-ups while the leader is away",
    about = "a co-leader named, the leader logs out: a sign-up is taken and acknowledged by the "
        .. "co-leader; the leader back holds it; the co-leader moved to the backups isn't co-leader any more",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co, m = p[1], p[2], p[7]
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        lead:Logout()
        w:Run(60)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(30)
        local fails = {}
        local s = m.ns.Schedule:MySignup(id)
        if not (s and s.acked) then fails[#fails + 1] = "the co-leader didn't acknowledge it" end
        if not Entry(m, id, m.name) then fails[#fails + 1] = "not on the roster" end
        lead:Login(2)
        w:Run(60)
        if not Entry(lead, id, m.name) then fails[#fails + 1] = "the leader back doesn't hold it" end
        lead.ns.Schedule:Decide(id, co.name, "backup")
        w:Run(20)
        Expect(fails, w, id, Cur(lead, id).rev, true, function(v) return v.d.co and "still co-leader as a backup" or nil end)
        -- Named again, then withdraws: not co-leader either.
        lead.ns.Schedule:Decide(id, co.name, "accepted", "DAMAGER")
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        co.ns.Schedule:Withdraw(id)
        w:Run(30)
        Expect(fails, w, id, Cur(lead, id).rev, true, function(v) return v.d.co and "still co-leader after leaving" or nil end)
        return fails
    end }

S[#S + 1] = { name = "sched: a sign-up to an allied leader is sent again",
    about = "the allied leader's addon misses the sign-up; it's sent again while the leader is heard "
        .. "on the alliance channel, and acknowledged",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[6], p[2] -- (Beta leads, Alpha signs up)
        local id = Post(lead, 20)
        w:Run(150) -- (past the leader's second sync, which would send it again too)
        lead.faults.allyInLost = true
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.faults.allyInLost = nil
        local fails = {}
        if m.ns.Schedule:MySignup(id).acked then fails[#fails + 1] = "acknowledged though it was lost" end
        w:Run(200)
        local s = m.ns.Schedule:MySignup(id)
        if not (s and s.acked) then fails[#fails + 1] = "not sent again to the allied leader" end
        return fails
    end }

S[#S + 1] = { name = "sched: leader and co-leader change it at once",
    about = "both make the next version at the same moment: every copy ends on the same one",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co = p[1], p[2]
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        lead.ns.Schedule:Update(id, { note = "from the leader" })
        co.ns.Schedule:Update(id, { note = "from the co-leader" })
        w:Run(60)
        local rev, hash = Cur(lead, id).rev, Cur(lead, id).hash
        return Expect({}, w, id, rev, false, function(v) return v.hash ~= hash and ("other content: " .. tostring(v.d.note)) or nil end)
    end }

-- Notices told to c: { "kind:name" or "kind", ... } and whether they came as the login's summary.
local function Listen(c)
    local got = { live = {}, offline = {} }
    c.ns.Schedule:OnNotice(function(list, offline)
        local into = offline and got.offline or got.live
        for _, e in ipairs(list) do into[#into + 1] = e.kind .. (e.name and (":" .. e.name) or "") end
    end)
    return got
end

S[#S + 1] = { name = "sched: what changed is told once, to whom it concerns",
    about = "the leader is told of a sign-up, the player of being accepted; nobody of what they did "
        .. "themselves; a player offline gets the changes at once after login",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, other = p[1], p[6], p[3]
        w:Run(100) -- (past the login's catch-up)
        local gl, gm, go = Listen(lead), Listen(m), Listen(other)
        local id = Post(lead, 20, { me = { r = "TANK", c = "WARRIOR", l = 60 } })
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.ns.Schedule:Decide(id, m.name, "accepted", "HEALER")
        w:Run(20)
        local fails = {}
        local function Want(got, which, want, what)
            local have = table.concat(got[which], ",")
            if have ~= want then fails[#fails + 1] = string.format("%s (%s): %q, want %q", what, which, have, want) end
        end
        Want(gl, "live", "signup:" .. m.name, "leader")
        Want(gm, "live", "accepted", "player")
        Want(go, "live", "", "not in it")
        -- Offline: the group moved (told), another group cancelled (not theirs: not told).
        local id2 = Post(lead, 30)
        w:Run(20)
        m:Logout()
        w:Run(30)
        lead.ns.Schedule:Update(id, { start = Now(w) + 40 * 3600 })
        w:Run(20)
        lead.ns.Schedule:Cancel(id2)
        w:Run(20)
        m:Login(2)
        gm = Listen(m)
        w:Run(60)
        Want(gm, "offline", "", "player, during the catch-up")
        w:Run(60)
        Want(gm, "offline", "retime", "player, after login")
        Want(gm, "live", "", "player, after login")
        if #gl.live ~= 1 then fails[#fails + 1] = "the leader was told of their own changes: " .. table.concat(gl.live, ",") end
        return fails
    end }

S[#S + 1] = { name = "sched: a weekly group edited, same days and time",
    about = "the leader saves the edit form of a weekly group (its dates typed again, now in another "
        .. "week): not a new time, nobody asked again; new days are",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 2, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, m)
        local d = Cur(lead, id).d
        -- The same Tuesday and Thursday, typed from the Thursday: the Thursday first.
        lead.ns.Schedule:Update(id, { all = true, dungeon = d.dungeon, start = d.start + 2 * DAY, rep = { 0, 5 * DAY } })
        w:Run(20)
        local fails = {}
        local v = Cur(m, id)
        if v.d.timeRev ~= 0 then fails[#fails + 1] = "same days: timeRev " .. v.d.timeRev end
        if v.d.start ~= d.start then fails[#fails + 1] = "same days: the start moved" end
        lead.ns.Schedule:Update(id, { start = d.start + DAY, rep = { 0 } })
        w:Run(20)
        if m.ns.Schedule:MyState(m.ns.Schedule:Get(id)) ~= "retime" then fails[#fails + 1] = "new days: not asked again" end
        return fails
    end }

S[#S + 1] = { name = "sched: a regular out and a date called off are told",
    about = "the leader is told a regular can't come on a date; the regular is told the leader called "
        .. "a date off; that date is skipped",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        w:Run(100)
        local id = Post(lead, 2, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, m)
        local gl, gm = Listen(lead), Listen(m)
        local S2 = m.ns.Schedule
        local first = S2:When(S2:Get(id))
        S2:SetOut(id, first + 2 * DAY, true)
        w:Run(20)
        lead.ns.Schedule:SetDateOff(id, first, true)
        w:Run(20)
        local fails = {}
        if table.concat(gl.live, ",") ~= "out:" .. m.name then fails[#fails + 1] = "leader told: " .. table.concat(gl.live, ",") end
        if table.concat(gm.live, ",") ~= "dateoff" then fails[#fails + 1] = "player told: " .. table.concat(gm.live, ",") end
        local nextDate = S2:When(S2:Get(id))
        if nextDate ~= first + 2 * DAY then fails[#fails + 1] = "the date called off isn't skipped" end
        return fails
    end }

S[#S + 1] = { name = "sched: a date started by a player taking the lead",
    about = "a live group is seen for the planned group: the leader's addon marks that date started; "
        .. "a weekly group goes on to its next date",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 1, { rep = { 0 } })
        w:Run(20)
        local date = m.ns.Schedule:When(m.ns.Schedule:Get(id))
        w:Run(3600 + 400)
        for _, c in ipairs(w:Online()) do c.ns.Schedule:NoteLive(id) end
        w:Run(40)
        local fails = {}
        local v = Cur(m, id)
        if not (v and v.d.started == date) then fails[#fails + 1] = "not marked started: " .. tostring(v and v.d.started) end
        local nextDate = m.ns.Schedule:When(m.ns.Schedule:Get(id))
        if nextDate ~= date + 7 * DAY then fails[#fails + 1] = "next date +" .. tostring(nextDate and (nextDate - date) / 3600) .. " h" end
        return fails
    end }

S[#S + 1] = { name = "sched: no group more than a week ahead",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = p[1].ns.Schedule:Create({ dungeon = "dm", start = Now(w) + 8 * DAY })
        local fails = id and { "a group 8 days ahead was accepted" } or {}
        -- A week and half an hour: once, refused; every week, taken (a date on today's weekday a
        -- week ahead, across a daylight saving change).
        if p[1].ns.Schedule:Create({ dungeon = "dm", start = Now(w) + 7 * DAY + 1800 }) then
            fails[#fails + 1] = "a one-off group a week and 30 min ahead was accepted"
        end
        if not p[1].ns.Schedule:Create({ dungeon = "dm", start = Now(w) + 7 * DAY + 1800, rep = { 0 } }) then
            fails[#fails + 1] = "a weekly group a week and 30 min ahead was refused"
        end
        return fails
    end }

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do out[k] = DeepCopy(v) end
    return out
end

-- c sends a version of id as it is, made up (a newer version's, a liar's): d sent as given.
local function SendMadeUp(c, id, rev, d)
    local h = c.ns.Schedule.Hash(d)
    c.ns.Comm:Send("SCH", { id = id, rev = rev, h = h, d = d, fl = true })
    c.ns.Comm:SendAlly("SCH", { id = id, rev = rev, h = h, d = d, fl = true })
end

S[#S + 1] = { name = "sched: a newer version's fields stay through a change made here",
    about = "the leader runs a newer version that adds fields (to the group and a roster entry); the "
        .. "co-leader, on this version, takes a sign-up while the leader is away: the fields stay",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co, m = p[1], p[2], p[7]
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        -- (what a newer leader would send)
        local v = Cur(lead, id)
        local d = DeepCopy(v.d)
        d.voice = "channel 2"
        for _, e in ipairs(d.roster) do
            if e.n == co.name then e.mic = true end
        end
        SendMadeUp(lead, id, v.rev + 1, d)
        w:Run(20)
        lead:Logout()
        w:Run(30)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(30)
        local fails = {}
        if not Entry(m, id, m.name) then fails[#fails + 1] = "the co-leader didn't take the sign-up" end
        return Expect(fails, w, id, v.rev + 2, true, function(x)
            if not (x.raw and x.raw.voice == "channel 2") then return "the newer field was dropped" end
            for _, e in ipairs(x.raw.roster or {}) do
                if e.n == co.name and e.mic then return nil end
            end
            return "the roster entry's newer field was dropped"
        end)
    end }

S[#S + 1] = { name = "sched: data too big isn't kept nor sent on",
    about = "a player makes up a group with a huge field nobody knows: dropped; a small one is kept",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local liar = p[4]
        local key = liar.ns.NameKey(liar.name)
        local function Make(extra)
            return { leader = liar.name, start = Now(w) + 3600, dungeon = "dm", timeRev = 0, roster = {}, junk = extra }
        end
        SendMadeUp(liar, key .. "#1", 1, Make(string.rep("x", 20000)))
        SendMadeUp(liar, key .. "#2", 1, Make(string.rep("x", 100)))
        local deep = {}
        local t = deep
        for _ = 1, 20 do t.x = {}; t = t.x end
        SendMadeUp(liar, key .. "#3", 1, Make(deep))
        w:Run(30)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            if c ~= liar then
                if Cur(c, key .. "#1") then fails[#fails + 1] = c.name .. ": kept the huge one" end
                if Cur(c, key .. "#3") then fails[#fails + 1] = c.name .. ": kept the deep one" end
                local v = Cur(c, key .. "#2")
                if not (v and v.raw and v.raw.junk) then fails[#fails + 1] = c.name .. ": dropped the small one" end
            end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: a copy that missed a conflict hears the winner",
    about = "the leader and co-leader change it at once; a player holds the losing version (missed the "
        .. "settling); both leave; at the player's next sync, others correct it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co, x = p[1], p[2], p[8]
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        lead.ns.Schedule:Update(id, { note = "from the leader" })
        co.ns.Schedule:Update(id, { note = "from the co-leader" })
        local a, b = Cur(lead, id), Cur(co, id)
        local loser = a.hash < b.hash and a or b
        w:Run(60)
        local winner = Cur(lead, id)
        -- (the player holds the loser, confirmed, as if they heard only it, then logged off)
        local rec = x.ns.Schedule:Get(id)
        rec.cur = { rev = loser.rev, hash = loser.hash, d = DeepCopy(loser.d), wit = {}, conf = true, fl = true }
        rec.pend, rec.heard = nil, nil
        lead:Logout()
        co:Logout()
        w:Run(30)
        x.ns.Schedule:Sync(true)
        w:Run(30)
        local fails = {}
        local v = Cur(x, id)
        if v.hash ~= winner.hash then fails[#fails + 1] = "still on the losing version: " .. tostring(v.d.note) end
        if not v.conf then fails[#fails + 1] = "the winner isn't confirmed" end
        return fails
    end }

S[#S + 1] = { name = "sched: a sign-up to a full roster is told, and taken once there's room",
    about = "the roster is full: the player's addon hears it wasn't taken (not acknowledged); room "
        .. "made: sent again, taken",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 20)
        w:Run(20)
        -- (the leader's copy filled up)
        local roster = Cur(lead, id).d.roster
        for i = #roster + 1, 60 do roster[i] = { n = "Filler" .. i .. "-Realm", s = "waiting", t = 0 } end
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        local fails = {}
        local S2 = m.ns.Schedule
        if S2:MyState(S2:Get(id)) ~= "full" then fails[#fails + 1] = "state: " .. tostring(S2:MyState(S2:Get(id))) end
        if S2:MySignup(id).acked then fails[#fails + 1] = "acknowledged, not taken" end
        roster[60] = nil
        w:Run(200)
        if S2:MyState(S2:Get(id)) ~= "waiting" then fails[#fails + 1] = "room made: " .. tostring(S2:MyState(S2:Get(id))) end
        return fails
    end }

S[#S + 1] = { name = "sched: a new time and the answer in one catch-up",
    about = "the leader is away; the co-leader changes the time and a player says they still come: the "
        .. "leader back is told of both",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co, m = p[1], p[2], p[7]
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        Join(w, lead, id, m)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(100)
        lead:Logout()
        w:Run(30)
        co.ns.Schedule:Update(id, { start = Now(w) + 30 * 3600 })
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "DAMAGER" }, "MAGE", 60)
        w:Run(20)
        lead:Login(2)
        local gl = Listen(lead)
        w:Run(150)
        local told = table.concat(gl.offline, ",")
        local fails = {}
        if not told:find("retime", 1, true) then fails[#fails + 1] = "new time not told: " .. told end
        if not told:find("confirmed:" .. m.name, 1, true) then fails[#fails + 1] = "still coming not told: " .. told end
        return fails
    end }

-- The guild holds rev 5 of id (made on the leader's other PC: a title, "five"); the leader's
-- copy has its rev 1, and rev 5 heard but not confirmed. online: who holds rev 5 (default all).
local function Behind(w, lead, id, online)
    local five = DeepCopy(Cur(lead, id).d)
    five.title = "five"
    local h = lead.ns.Schedule.Hash(five)
    for _, c in ipairs(online or w:Online()) do
        local rec = c.ns.Schedule:Get(id)
        local v = { rev = 5, hash = h, d = DeepCopy(five), wit = {}, conf = true, fl = true }
        if c == lead then rec.pend = v else rec.cur = v end
    end
end

S[#S + 1] = { name = "sched: a leader whose copy is behind catches up before changing it",
    about = "the guild holds rev 5 (the leader's other PC), the leader's copy rev 1 with rev 5 not "
        .. "confirmed: the change waits, the leader's copy catches up, then the change keeps rev 5's",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 20)
        w:Run(20)
        Behind(w, lead, id)
        local fails = {}
        local ok, why = lead.ns.Schedule:Update(id, { note = "changed again" })
        if ok or why ~= "behind" then fails[#fails + 1] = "changed on the old copy: " .. tostring(why) end
        w:Run(30)
        if Cur(lead, id).rev ~= 5 then fails[#fails + 1] = "the leader's copy didn't catch up: rev " .. Cur(lead, id).rev end
        lead.ns.Schedule:Update(id, { note = "changed again" })
        w:Run(30)
        return Expect(fails, w, id, 6, true, function(v)
            if v.d.note ~= "changed again" then return "note: " .. tostring(v.d.note) end
            if v.d.title ~= "five" then return "rev 5's change undone" end
        end)
    end }

S[#S + 1] = { name = "sched: a newer version nobody confirms blocks the leader 2 min at most",
    about = "rev 5 heard (made up, or only one player has it): the leader's change waits 2 min, then "
        .. "goes, numbered past it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 20)
        w:Run(20)
        Behind(w, lead, id, { lead })
        local fails = {}
        if lead.ns.Schedule:Update(id, { note = "changed again" }) then fails[#fails + 1] = "not waiting" end
        w:Run(130)
        if not lead.ns.Schedule:Update(id, { note = "changed again" }) then fails[#fails + 1] = "still refused after 2 min" end
        w:Run(30)
        return Expect(fails, w, id, 6, true, function(v) return v.d.note ~= "changed again" and ("note: " .. tostring(v.d.note)) or nil end)
    end }

S[#S + 1] = { name = "sched: only the group's own players start a date",
    about = "a live group naming the planned group, listed by someone not in it: the date isn't "
        .. "started; listed by an accepted player: it is",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, stranger = p[1], p[6], p[8]
        local id = Post(lead, 1)
        w:Run(20)
        Join(w, lead, id, m)
        w:Run(3600 + 60)
        local fails = {}
        local S2 = p[9].ns.Schedule
        S2:NoteLive(id, stranger.name)
        if S2:Get(id).liveSeen then fails[#fails + 1] = "started by a stranger's listing" end
        S2:NoteLive(id, m.name)
        if not S2:Get(id).liveSeen then fails[#fails + 1] = "not started by an accepted player's listing" end
        return fails
    end }

S[#S + 1] = { name = "sched: last date's live group left up doesn't start the next date",
    about = "weekly, two days in a row: the first date's live group is still listed the next day: "
        .. "the second date isn't marked started",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 1, { rep = { 0, DAY } })
        w:Run(20)
        local S2 = p[7].ns.Schedule
        local first = S2:When(S2:Get(id))
        local created = Now(w) + 3600 -- (listed at the first date)
        w:Run(3600 + 60)
        S2:NoteLive(id, lead.name, created)
        w:Run(DAY - 4 * 3600) -- (the next day, 4 h before the second date)
        S2:NoteLive(id, lead.name, created)
        local fails = {}
        local rec = S2:Get(id)
        if rec.liveSeen ~= first then fails[#fails + 1] = "the second date was marked started by the first date's group" end
        if S2:When(rec) ~= first + DAY then fails[#fails + 1] = "the next date isn't the second one" end
        return fails
    end }

S[#S + 1] = { name = "sched: a one-off group moved after its live group was seen",
    about = "a live group was seen for it, then the leader moves it to tomorrow: not over",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 1)
        w:Run(20)
        Join(w, lead, id, m)
        w:Run(3600 + 60)
        for _, c in ipairs(w:Online()) do c.ns.Schedule:NoteLive(id, lead.name) end
        w:Run(20)
        lead.ns.Schedule:Update(id, { start = Now(w) + 20 * 3600 })
        w:Run(30)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            if c.ns.Schedule:IsOver(c.ns.Schedule:Get(id)) then fails[#fails + 1] = c.name .. ": over after moving it" end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: a co-leader declined is told; removed as co-leader only, isn't",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, co = p[1], p[2]
        w:Run(100)
        local id = Post(lead, 20)
        w:Run(20)
        Join(w, lead, id, co)
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        local got = Listen(co)
        lead.ns.Schedule:Update(id, { co = false })
        w:Run(20)
        local fails = {}
        if #got.live ~= 0 then fails[#fails + 1] = "co-leader removed, told: " .. table.concat(got.live, ",") end
        lead.ns.Schedule:Update(id, { co = co.name })
        w:Run(20)
        lead.ns.Schedule:Decide(id, co.name, "declined")
        w:Run(20)
        if table.concat(got.live, ",") ~= "co,declined" then fails[#fails + 1] = "told: " .. table.concat(got.live, ",") end
        return fails
    end }

S[#S + 1] = { name = "sched: signed up on my other PC, I can still say I'm out or withdraw",
    about = "the sign-up lives in the other PC's saved data: made again from the roster",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 2, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, m)
        local S2 = m.ns.Schedule
        -- (my other PC: no sign-up saved here)
        local w2 = m.ns.db.sched
        for _, world in pairs(w2) do
            for _, mine in pairs(world.signups or {}) do mine[id] = nil end
        end
        local fails = {}
        local date = S2:When(S2:Get(id))
        if not S2:SetOut(id, date, true) then fails[#fails + 1] = "Not this week did nothing" end
        w:Run(20)
        local e = Entry(lead, id, m.name)
        if not (e and e.out and e.out[1] == date) then fails[#fails + 1] = "the leader doesn't see it" end
        if e and e.r ~= "DAMAGER" then fails[#fails + 1] = "the role given was lost" end
        if not S2:Withdraw(id) then fails[#fails + 1] = "Withdraw did nothing" end
        w:Run(20)
        if Entry(lead, id, m.name) then fails[#fails + 1] = "still on the roster after withdrawing" end
        return fails
    end }

-- A version made up and put on every copy, confirmed: as if another, made at the same time as
-- the leader's, won everywhere. change(d) edits a copy of the leader's data; rev: its number.
local function Install(w, lead, id, rev, change)
    local d = DeepCopy(Cur(lead, id).d)
    change(d)
    local h = lead.ns.Schedule.Hash(d)
    for _, c in ipairs(w:Online()) do
        local rec = c.ns.Schedule:Get(id)
        rec.cur, rec.pend = { rev = rev, hash = h, d = DeepCopy(d), wit = {}, conf = true, fl = true }, nil
    end
end

local function Drop(d, name)
    for i = #d.roster, 1, -1 do
        if d.roster[i].n == name then table.remove(d.roster, i) end
    end
end

S[#S + 1] = { name = "sched: a sign-up acknowledged but lost is sent again",
    about = "acknowledged, then a version without it wins (the leader and the co-leader at once) and "
        .. "later ones come: the player's addon sends it again; a 'not this week' lost the same way too",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, a = p[1], p[6], p[7]
        local id = Post(lead, 20, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, a)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        local fails = {}
        if not m.ns.Schedule:MySignup(id).acked then fails[#fails + 1] = "not acknowledged" end
        local date = a.ns.Schedule:When(a.ns.Schedule:Get(id))
        a.ns.Schedule:SetOut(id, date, true)
        w:Run(20)
        local old = Entry(lead, id, a.name)
        if not (old and old.out) then fails[#fails + 1] = "(test) the leader didn't take not this week" end
        -- (another version without both changes won, and the number moved on since)
        Install(w, lead, id, Cur(lead, id).rev + 3, function(d)
            Drop(d, m.name)
            for _, e in ipairs(d.roster) do
                if e.n == a.name then e.out, e.a = nil, (e.a or 1) - 100 end
            end
        end)
        w:Run(400)
        if not Entry(p[8], id, m.name) then fails[#fails + 1] = "the sign-up wasn't sent again" end
        local e = Entry(p[8], id, a.name)
        if not (e and e.out and e.out[1] == date) then fails[#fails + 1] = "not this week wasn't sent again" end
        return fails
    end }

S[#S + 1] = { name = "sched: changed on my other PC, this PC follows the roster",
    about = "withdrawn on the other PC: this one doesn't sign up again; 'not this week' said there: "
        .. "'late' said here keeps it",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, a = p[1], p[6], p[7]
        local id = Post(lead, 20, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, a)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        local fails = {}
        -- (later, on their other PCs: m withdrew, a said not this week)
        w:Run(60)
        local S = a.ns.Schedule
        local date = S:When(S:Get(id))
        local later = Now(w)
        Install(w, lead, id, Cur(lead, id).rev + 1, function(d)
            Drop(d, m.name)
            d.gone = { { n = m.name, a = later } }
            for _, e in ipairs(d.roster) do
                if e.n == a.name then e.out, e.a = { date }, later end
            end
        end)
        w:Run(400)
        if Entry(p[8], id, m.name) then fails[#fails + 1] = "signed up again after withdrawing on the other PC" end
        if m.ns.Schedule:MySignup(id) then fails[#fails + 1] = "this PC still holds the sign-up" end
        S:SetLate(id, true, date + 2 * DAY)
        w:Run(20)
        local e = Entry(lead, id, a.name)
        if not (e and e.out and e.out[1] == date) then fails[#fails + 1] = "late said here undid not this week" end
        if not (e and e.late == date + 2 * DAY) then fails[#fails + 1] = "late not taken" end
        return fails
    end }

S[#S + 1] = { name = "sched: an older change arriving late doesn't undo a newer one",
    about = "a change made on one PC, sent after a later one from the other PC: not taken; an old "
        .. "withdrawal neither",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, a = p[1], p[7]
        local id = Post(lead, 20, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, a)
        local S = a.ns.Schedule
        local date = S:When(S:Get(id))
        local fails = {}
        -- (the other PC's change, earlier, kept and sent late)
        local old = DeepCopy(S:MySignup(id))
        S:SetOut(id, date, true)
        w:Run(20)
        old.at, old.out, old.acked = Now(w) - 30, nil, nil
        local mine = S:MySignup(id)
        for k in pairs(mine) do mine[k] = nil end
        for k, x in pairs(old) do mine[k] = x end
        w:Run(400)
        local e = Entry(lead, id, a.name)
        if not (e and e.out and e.out[1] == date) then fails[#fails + 1] = "the older change undid not this week" end
        -- An old withdrawal, the same.
        mine.op, mine.at, mine.acked = "leave", Now(w) - 600, nil
        for _ = 1, 40 do
            w:Run(5)
            if S:MySignup(id) == nil then break end
        end
        if S:MyState(S:Get(id)) == "leaving" then fails[#fails + 1] = "still shows withdrawing after the leader refused it" end
        w:Run(200)
        if not Entry(lead, id, a.name) then fails[#fails + 1] = "an old withdrawal took them off" end
        return fails
    end }

S[#S + 1] = { name = "sched: declined stays declined through withdrawing",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 20)
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.ns.Schedule:Decide(id, m.name, "declined")
        w:Run(20)
        m.ns.Schedule:Withdraw(id)
        w:Run(30)
        local freed = not Entry(lead, id, m.name)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(400)
        local e = Entry(lead, id, m.name)
        return not freed and { "withdrawing didn't free the place" } or (e and e.s == "declined") and {} or { "back as " .. tostring(e and e.s) }
    end }

S[#S + 1] = { name = "sched: a made-up version heard first doesn't shut out the real one",
    about = "the leader away; a made-up version (higher hash) then the real one, with that number, "
        .. "from two players who got it from the leader: the real one is confirmed",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 20)
        w:Run(30)
        local v = Cur(lead, id)
        lead:Logout()
        w:Run(10)
        local real = DeepCopy(v.d)
        real.note = "real"
        local hr = lead.ns.Schedule.Hash(real)
        -- (made-up ones: the first with a higher hash than the real one, then others filling slots)
        local fakes = {}
        for i = 1, 500 do
            local f = DeepCopy(v.d)
            f.note = "fake " .. i
            if #fakes > 0 or lead.ns.Schedule.Hash(f) > hr then fakes[#fakes + 1] = f end
            if #fakes == 5 then break end
        end
        if #fakes < 5 then return { "(test) no made-up version with a higher hash" } end
        for _, f in ipairs(fakes) do
            SendMadeUp(p[9], id, v.rev + 1, f)
            w:Run(2)
        end
        SendMadeUp(p[3], id, v.rev + 1, real)
        w:Run(5)
        SendMadeUp(p[9], id, v.rev + 1, fakes[1])
        w:Run(5)
        SendMadeUp(p[4], id, v.rev + 1, real)
        w:Run(10)
        local got = Cur(p[8], id)
        if not got then return { "no copy" } end
        return (got.hash == hr and got.conf) and {} or { "the real version isn't confirmed (" .. tostring(got.d.note) .. ")" }
    end }

S[#S + 1] = { name = "sched: a made-up huge number doesn't freeze a group",
    about = "a player sends a version numbered far ahead; the leader's next change still reaches "
        .. "everyone and is confirmed",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 20)
        w:Run(30)
        local d = DeepCopy(Cur(lead, id).d)
        d.note = "made up"
        SendMadeUp(p[9], id, 999999, d)
        w:Run(10)
        SendMadeUp(p[9], id, Cur(lead, id).rev + 50, d)
        w:Run(10)
        p[8]:Logout() -- (holds the made-up one; hears the real one from players at login)
        w:Run(5)
        -- (the leader waits 2 min at most, as if their copy were behind: then it goes ahead)
        if not lead.ns.Schedule:Update(id, { note = "real" }) then
            w:Run(130)
            lead.ns.Schedule:Update(id, { note = "real" })
        end
        w:Run(60)
        lead:Logout() -- (the leader away: only players can tell it)
        w:Run(5)
        p[8]:Login(2)
        w:Run(120)
        local fails = {}
        for _, c in ipairs(w:Online()) do
            local v = Cur(c, id)
            if not (v and v.d.note == "real") then
                fails[#fails + 1] = c.name .. ": " .. tostring(v and v.d.note)
            end
        end
        return fails
    end }

S[#S + 1] = { name = "sched: declined is remembered through many withdrawals",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 20)
        w:Run(20)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(20)
        lead.ns.Schedule:Decide(id, m.name, "declined")
        w:Run(20)
        m.ns.Schedule:Withdraw(id)
        w:Run(30)
        -- (others withdraw after: more than the list of who withdrew holds)
        local Sl = lead.ns.Schedule
        for i = 1, 25 do
            local d = Cur(lead, id).d
            d.gone = d.gone or {}
            table.insert(d.gone, 1, { n = "Other" .. i .. "-Realm", a = Now(w), w = Now(w) })
            while #d.gone > 20 do table.remove(d.gone) end
        end
        Sl:Update(id, { note = "n" })
        w:Run(30)
        m.ns.Schedule:SignUp(id, { "HEALER" }, "PRIEST", 60)
        w:Run(400)
        local e = Entry(lead, id, m.name)
        return (e and e.s == "declined") and {} or { "back as " .. tostring(e and e.s) }
    end }

S[#S + 1] = { name = "sched: a live group handed to a player not on the roster still counts",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m, other = p[1], p[6], p[9]
        local id = Post(lead, 1)
        w:Run(20)
        Join(w, lead, id, m)
        w:Run(3600 + 60)
        local S2 = p[7].ns.Schedule
        S2:NoteLive(id, other.name, Now(w), { x = { name = m.name } })
        return S2:Get(id).liveSeen and {} or { "not counted: its leader isn't on the roster, an accepted player is in it" }
    end }

S[#S + 1] = { name = "sched: not this week said on my other PC counts here",
    about = "this PC's sign-up is acknowledged and older: the roster's out wins",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead, m = p[1], p[6]
        local id = Post(lead, 2, { rep = { 0, 2 * DAY } })
        w:Run(20)
        Join(w, lead, id, m)
        local S2 = m.ns.Schedule
        local date = S2:When(S2:Get(id))
        -- (said on the other PC: the roster has it, this PC's sign-up doesn't)
        Entry(m, id, m.name).out = { date }
        local fails = {}
        if not S2:IsOut(S2:Get(id), date) then fails[#fails + 1] = "this PC's old sign-up wins" end
        S2:SetOut(id, date, false)
        if S2:IsOut(S2:Get(id), date) then fails[#fails + 1] = "coming after all, not acknowledged yet: still out" end
        return fails
    end }

S[#S + 1] = { name = "sched: answers heard aren't kept",
    about = "many versions heard: the saved list of answers keeps only the last few seconds'",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local lead = p[1]
        local id = Post(lead, 20)
        w:Run(20)
        for i = 1, 30 do
            lead.ns.Schedule:Update(id, { note = "note " .. i })
            w:Run(20)
        end
        local n = 0
        for _ in pairs(p[7].ns.Schedule:Get(id).heard or {}) do n = n + 1 end
        return n <= 2 and {} or { n .. " answers kept" }
    end }

S[#S + 1] = { name = "sched: answers counted once per player",
    about = "one answer heard on both channels counts once; a saved count from before a PC restart "
        .. "(another clock) doesn't keep a player quiet",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = Post(p[1], 20)
        w:Run(30)
        local c = p[3]
        local rec = c.ns.Schedule:Get(id)
        local v = rec.cur
        rec.heard = nil
        local take = c.ns.Schedule._Take
        take(id, v.rev, v.hash, v.d, p[4].name, true, false)
        take(id, v.rev, v.hash, v.d, p[4].name, true, false)
        local fails = {}
        local h = rec.heard[v.rev .. ":" .. v.hash]
        if h.n ~= 1 then fails[#fails + 1] = "one player's answer counted " .. h.n .. " times" end
        -- (saved from before a restart: GetTime() was far larger than now)
        rec.heard[v.rev .. ":" .. v.hash] = { at = Now(w) + 400000, n = 5, who = {} }
        take(id, v.rev, v.hash, v.d, p[5].name, true, false)
        h = rec.heard[v.rev .. ":" .. v.hash]
        if h.n ~= 1 then fails[#fails + 1] = "an entry from another clock kept counting: " .. h.n end
        return fails
    end }

return S
