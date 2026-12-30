-- Clock scenarios (LaTaverne/Clock.lua): times shown and typed in the player's own game clock
-- (realm or local time, 24 h or AM/PM). No world here: Clock.lua is loaded alone with a fake
-- game clock, calendar and PC time zone. Each scenario returns its failures (empty: passed).

-- Independent of Clock.lua's own date math: seconds since 1970 for a UTC date and time.
local function Utc(y, mo, d, h, mi, s)
    local days = 0
    for yy = 1970, y - 1 do days = days + ((yy % 4 == 0 and (yy % 100 ~= 0 or yy % 400 == 0)) and 366 or 365) end
    local leap = (y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0))
    local len = { 31, leap and 29 or 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    for m = 1, mo - 1 do days = days + len[m] end
    days = days + d - 1
    return days * 86400 + (h or 0) * 3600 + (mi or 0) * 60 + (s or 0)
end

-- The game's GameTime_GetFormattedTime (forever UI source), with the English time strings.
local function Formatted(military)
    return function(hour, minute)
        if military then return string.format("%02d:%02d", hour, minute) end
        local pm = hour >= 12
        if hour == 0 then hour = 12 elseif hour > 12 then hour = hour - 12 end
        return string.format(pm and "%d:%02d PM" or "%d:%02d AM", hour, minute)
    end
end

-- g: now (server time), cal (the calendar's date and time, or nil), game ({h, m}, or nil),
-- localOff (the PC's offset from UTC, s), useLocal, military.
local function Load(opts, g)
    local env = setmetatable({}, { __index = _G })
    env.format = string.format
    env.GetServerTime = function() return g.now end
    env.C_DateAndTime = g.cal and { GetCurrentCalendarTime = function() return g.cal end } or nil
    env.GetGameTime = g.game and function() return g.game[1], g.game[2] end or nil
    env.GetCVarBool = function(k)
        if k == "timeMgrUseLocalTime" then return g.useLocal end
        if k == "timeMgrUseMilitaryTime" then return g.military end
    end
    env.GameTime_GetFormattedTime = function(h, m) return Formatted(g.military)(h, m) end
    local off = g.localOff or 0
    env.date = function(fmt, t)
        if fmt == "*t" then
            local f = os.date("!*t", t + off)
            f.isdst = false
            return f
        end
        return os.date(fmt, t)
    end
    env.time = function(f) return Utc(f.year, f.month, f.day, f.hour, f.min, f.sec) - off end
    local chunk = assert(loadfile(opts.addonDir .. "/Clock.lua"))
    setfenv(chunk, env)
    local ns = { commands = {}, L = setmetatable({}, { __index = function(_, k) return k end }) }
    ns.PerfMark = function() end -- (Core.lua: load cost per file, /taverne perf)
    function ns.NewModule(name)
        ns[name] = { name = name }
        return ns[name]
    end
    chunk("LaTaverne", ns)
    return ns.Clock
end

local function Eq(fails, got, want, what)
    if got ~= want then fails[#fails + 1] = string.format("%s: got %s, want %s", what, tostring(got), tostring(want)) end
end

-- Friday 2026-12-04, 19:47:30 UTC; the realm is UTC-6 (13:47), the PC UTC-5 (14:47).
local T = Utc(2026, 12, 4, 19, 47, 30)
local CAL = { year = 2026, month = 12, monthDay = 4, hour = 13, minute = 47 }

local S = {}

S[#S + 1] = { name = "clock: realm time from the calendar",
    run = function(_, opts)
        local f = {}
        local g = { now = T, cal = CAL, military = true }
        local C = Load(opts, g)
        Eq(f, C.RealmOffset(), -6 * 3600, "offset")
        Eq(f, C.TimeText(T), "13:47", "24 h")
        g.military = false
        Eq(f, C.TimeText(T), "1:47 PM", "AM/PM")
        Eq(f, C.Name(), "realm time", "clock name")
        local at = C.FromFields(2026, 12, 4, 20, 30)
        Eq(f, at, Utc(2026, 12, 5, 2, 30), "8:30 PM realm time, in server time")
        local back = C.Fields(at)
        Eq(f, back.day * 10000 + back.hour * 100 + back.min, 42030, "back to the realm clock")
        return f
    end }

S[#S + 1] = { name = "clock: realm offset without the calendar",
    about = "only the game clock's hour and minute: the day is guessed",
    run = function(_, opts)
        local f = {}
        local cases = {
            { Utc(2026, 12, 5, 2, 10), { 20, 10 }, -6 * 3600, "realm still the day before" },
            { Utc(2026, 12, 4, 22, 0), { 8, 0 }, 10 * 3600, "realm already the next day" },
            { T, { 13, 48 }, -6 * 3600, "a minute apart: rounded" },
            { Utc(2026, 12, 4, 12, 0), { 17, 30 }, 5.5 * 3600, "half-hour time zone" },
        }
        for _, c in ipairs(cases) do
            local C = Load(opts, { now = c[1], game = c[2], military = true })
            Eq(f, C.RealmOffset(), c[3], c[4])
        end
        local C = Load(opts, { now = T, cal = { year = 2026, month = 12, monthDay = 4, hour = 13, minute = 48 } })
        Eq(f, C.RealmOffset(), -6 * 3600, "calendar a minute ahead: rounded")
        return f
    end }

S[#S + 1] = { name = "clock: local time follows the PC",
    run = function(_, opts)
        local f = {}
        local C = Load(opts, { now = T, cal = CAL, useLocal = true, localOff = -5 * 3600, military = true })
        Eq(f, C.TimeText(T), "14:47", "shown")
        Eq(f, C.Name(), "local time", "clock name")
        Eq(f, C.FromFields(2026, 12, 4, 20, 30), Utc(2026, 12, 5, 1, 30), "20:30 local, in server time")
        return f
    end }

S[#S + 1] = { name = "clock: today and tomorrow follow the player's clock",
    about = "at 05:30 UTC it's 23:30 on the realm and 00:30 on the PC: an hour later is tomorrow for "
        .. "one, today for the other",
    run = function(_, opts)
        local f = {}
        local now = Utc(2026, 12, 5, 5, 30)
        local realm = Load(opts, { now = now, cal = { year = 2026, month = 12, monthDay = 4, hour = 23, minute = 30 } })
        Eq(f, realm.DayText(now + 3600), "Tomorrow", "realm, an hour later")
        Eq(f, realm.DayText(now), "Today", "realm, now")
        Eq(f, realm.DayText(now + 2 * 86400), "Sunday, December 6", "realm, two days later")
        Eq(f, realm.When(now + 3600), "Tomorrow at 12:30 AM", "realm, when")
        local pc = Load(opts, { now = now, cal = CAL, useLocal = true, localOff = -5 * 3600 })
        Eq(f, pc.DayText(now + 3600), "Today", "local, an hour later")
        Eq(f, pc.DayText(now - 3600), "Yesterday", "local, an hour earlier")
        return f
    end }

S[#S + 1] = { name = "clock: the days a group can be planned on",
    run = function(_, opts)
        local f = {}
        local now = Utc(2026, 12, 5, 5, 30) -- 23:30 Friday on the realm
        local C = Load(opts, { now = now, cal = { year = 2026, month = 12, monthDay = 4, hour = 23, minute = 30 } })
        local days = C.Days()
        Eq(f, #days, 8, "count")
        Eq(f, days[1].day, 4, "first day")
        Eq(f, days[1].text, "Today", "first label")
        Eq(f, days[2].text, "Tomorrow", "second label")
        Eq(f, days[3].text, "Sunday, December 6", "third label")
        Eq(f, days[8].text, "Friday, December 11", "last label")
        local d = days[2]
        Eq(f, C.FromFields(d.year, d.month, d.day, 21, 0), Utc(2026, 12, 6, 3, 0), "tomorrow 21:00 realm")
        -- Across a month's end.
        local C2 = Load(opts, { now = Utc(2026, 12, 29, 12, 0), cal = { year = 2026, month = 12, monthDay = 29, hour = 6, minute = 0 } })
        local last = C2.Days()[8]
        Eq(f, last.year * 10000 + last.month * 100 + last.day, 20270105, "a week after Dec 29")
        return f
    end }

S[#S + 1] = { name = "clock: typed times",
    run = function(_, opts)
        local f = {}
        local C = Load(opts, { now = T, cal = CAL })
        local cases = {
            { "20:30", nil, 20, 30 }, { "20h30", nil, 20, 30 }, { "20.30", nil, 20, 30 },
            { "2030", nil, 20, 30 }, { "830", nil, 8, 30 }, { "20", nil, 20, 0 }, { "20h", nil, 20, 0 },
            { " 8:30 pm ", nil, 20, 30 }, { "8pm", nil, 20, 0 }, { "8 a.m.", nil, 8, 0 },
            { "12am", nil, 0, 0 }, { "12 PM", nil, 12, 0 }, { "8:30", true, 20, 30 },
            { "8:30", false, 8, 30 }, { "12", false, 0, 0 }, { "20:30", true, 20, 30 },
            { "0:15", nil, 0, 15 },
            { "24:00" }, { "20:60" }, { "13pm" }, { "0am" }, { "abc" }, { "" }, { "8:3" },
        }
        for _, c in ipairs(cases) do
            local h, m = C.ParseTime(c[1], c[2])
            local what = string.format("%q (pm %s)", c[1], tostring(c[2]))
            Eq(f, h, c[3], what .. " hour")
            Eq(f, m, c[4], what .. " minute")
        end
        return f
    end }

S[#S + 1] = { name = "clock: how long until",
    run = function(_, opts)
        local f = {}
        local C = Load(opts, { now = T, cal = CAL })
        local cases = {
            { 42 * 60, "in 42 min" }, { 30, "in 1 min" }, { 3 * 3600 + 15 * 60, "in 3 h 15 min" },
            { 2 * 3600, "in 2 h" }, { 20 * 3600 + 40 * 60, "in 21 h" }, { 3 * 86400, "in 3 days" },
            { 7 * 86400 - 3600, "in 7 days" }, { -5 * 60, "started 5 min ago" },
            { -90 * 60, "started 1 h ago" },
        }
        for _, c in ipairs(cases) do Eq(f, C.Until(T + c[1], T), c[2], tostring(c[1]) .. " s") end
        return f
    end }

return S
