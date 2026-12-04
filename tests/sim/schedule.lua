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
