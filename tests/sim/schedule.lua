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
    w:Run(30)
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
        w:Run(90)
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
        w:Run(90)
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
            if (entry.late or false) ~= want then fails[#fails + 1] = what .. ": late " .. tostring(entry.late) end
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

S[#S + 1] = { name = "sched: no group more than a week ahead",
    run = function(seed, opts)
        local w, p = Setup(seed, opts)
        local id = p[1].ns.Schedule:Create({ dungeon = "dm", start = Now(w) + 8 * DAY })
        return id and { "a group 8 days ahead was accepted" } or {}
    end }

return S
