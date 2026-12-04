local ADDON, ns = ...

-- Times shown and typed the way the player's own game clock is set. Times are kept and sent
-- as server time (GetServerTime: seconds since 1970, the same for everyone); only what the
-- player sees changes:
--   * "Use local time" (CVar timeMgrUseLocalTime) on: the PC's time zone, off: the realm's.
--   * 24 h or AM/PM (CVar timeMgrUseMilitaryTime), through the game's own GameTime_GetFormattedTime.
-- The realm's offset from UTC is measured from the game's calendar clock, rounded to 15 min.
-- Known limit: in realm time, a day after a daylight saving change is shown with today's offset
-- (one hour off) until the change happens; local time follows the PC and has no such limit.
local Clock = {}
ns.Clock = Clock

local L = ns.L
local floor = math.floor

local MEASURE_EVERY = 600  -- the realm's offset is measured again after this long (s)

-- Days since 1970-01-01 for a calendar date (any time zone: it's only the calendar).
local function DaysFromCivil(y, m, d)
    if m <= 2 then y = y - 1 end
    local era = floor(y / 400)
    local yoe = y - era * 400
    local doy = floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
    return era * 146097 + yoe * 365 + floor(yoe / 4) - floor(yoe / 100) + doy - 719468
end

local function Epoch(y, mo, d, h, mi)
    return DaysFromCivil(y, mo, d) * 86400 + (h or 0) * 3600 + (mi or 0) * 60
end

local function Wrap(o)
    while o < -12 * 3600 do o = o + 86400 end
    while o >= 14 * 3600 do o = o - 86400 end
    return o
end

local offset, measuredAt

-- The realm's clock minus UTC, in seconds (a multiple of 15 min).
function Clock.RealmOffset()
    local now = GetServerTime()
    if offset and now - measuredAt < MEASURE_EVERY and now >= measuredAt then return offset end
    local o
    local cal = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime and C_DateAndTime.GetCurrentCalendarTime()
    if cal and cal.year and cal.year > 2000 and cal.month and cal.monthDay then
        o = Epoch(cal.year, cal.month, cal.monthDay, cal.hour, cal.minute) - now
        if o < -12 * 3600 or o > 14 * 3600 then o = nil end
    end
    if not o and GetGameTime then
        -- Only hours and minutes: the day is guessed (an offset between -12 h and +14 h).
        local h, m = GetGameTime()
        local u = date("!*t", now)
        if h and m then o = Wrap(((h * 60 + m) - (u.hour * 60 + u.min)) * 60) end
    end
    o = floor((o or 0) / 900 + 0.5) * 900
    offset, measuredAt = o, now
    return o
end

function Clock.UsesLocal()
    return GetCVarBool("timeMgrUseLocalTime") and true or false
end

function Clock.TwelveHour()
    return not GetCVarBool("timeMgrUseMilitaryTime")
end

-- "local time" or "realm time": which clock the player reads and types times in.
function Clock.Name()
    return Clock.UsesLocal() and L["local time"] or L["realm time"]
end

-- The player's clock at server time t: { year, month, day, hour, min, wday (1 = Sunday) }.
function Clock.Fields(t)
    if Clock.UsesLocal() then return date("*t", t) end
    return date("!*t", t + Clock.RealmOffset())
end

-- Server time for a day and time read on the player's clock.
function Clock.FromFields(y, mo, d, h, mi)
    if Clock.UsesLocal() then
        return time({ year = y, month = mo, day = d, hour = h, min = mi, sec = 0 })
    end
    return Epoch(y, mo, d, h, mi) - Clock.RealmOffset()
end

local function DayNum(f) return DaysFromCivil(f.year, f.month, f.day) end

local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" }

local function DayLabel(diff, wday, day)
    if diff == 0 then return L["Today"] end
    if diff == 1 then return L["Tomorrow"] end
    if diff == -1 then return L["Yesterday"] end
    return format(L["%s %d"], L[WEEKDAYS[wday]], day) -- "Friday 12"
end

-- "8:30 PM" or "20:30", as the game clock shows it.
function Clock.TimeText(t)
    local f = Clock.Fields(t)
    return GameTime_GetFormattedTime(f.hour, f.min, true)
end

-- "Today", "Tomorrow", or "Friday 12".
function Clock.DayText(t, now)
    local f = Clock.Fields(t)
    local diff = DayNum(f) - DayNum(Clock.Fields(now or GetServerTime()))
    return DayLabel(diff, f.wday, f.day)
end

-- "Today at 8:30 PM".
function Clock.When(t, now)
    return format(L["%s at %s"], Clock.DayText(t, now), Clock.TimeText(t))
end

-- "in 42 min", "in 3 h 15 min", "in 2 days", or "started 5 min ago".
function Clock.Until(t, now)
    local s = t - (now or GetServerTime())
    if s < 0 then
        local m = floor(-s / 60)
        if m < 60 then return format(L["started %d min ago"], m) end
        return format(L["started %d h ago"], floor(m / 60))
    end
    local m = math.ceil(s / 60)
    if m < 60 then return format(L["in %d min"], m) end
    if m < 10 * 60 then
        if m % 60 == 0 then return format(L["in %d h"], m / 60) end
        return format(L["in %d h %d min"], floor(m / 60), m % 60)
    end
    if m < 48 * 60 then return format(L["in %d h"], floor((m + 30) / 60)) end
    return format(L["in %d days"], floor((m + 12 * 60) / (24 * 60)))
end

-- The days a group can be planned on, read on the player's clock: today and the next count
-- days (default 7). Each { year, month, day, text } ("Today", "Tomorrow", "Friday 12").
function Clock.Days(count, now)
    local f = Clock.Fields(now or GetServerTime())
    local base = DayNum(f)
    local list = {}
    for i = 0, count or 7 do
        local c = date("!*t", (base + i) * 86400 + 12 * 3600) -- noon UTC that day: only its calendar
        list[#list + 1] = { year = c.year, month = c.month, day = c.day, text = DayLabel(i, c.wday, c.day) }
    end
    return list
end

-- A typed time: "20:30", "20h30", "20.30", "2030", "20", "8:30 pm", "8pm", "8 a.m.".
-- pm: the AM/PM choice next to the box (12 h clocks), used when the text has neither.
-- Returns hour (0-23) and minute, or nil when it isn't a time.
function Clock.ParseTime(text, pm)
    if type(text) ~= "string" then return nil end
    local s = text:lower():gsub("%s+", "")
    local ampm
    local body, suffix = s:match("^(.-)([ap])%.?m?%.?$")
    if body then s, ampm = body, suffix end
    local h, m = s:match("^(%d%d?)[:h%.](%d%d)$")
    if not h then h, m = s:match("^(%d%d?)h?$"), "0" end
    if not h then h, m = s:match("^(%d%d?)(%d%d)$") end
    if not h then return nil end
    h, m = tonumber(h), tonumber(m)
    if m > 59 then return nil end
    if ampm then
        if h < 1 or h > 12 then return nil end
        h = h % 12 + (ampm == "p" and 12 or 0)
    elseif pm ~= nil and h >= 1 and h <= 12 then
        h = h % 12 + (pm and 12 or 0)
    end
    if h > 23 then return nil end
    return h, m
end

Clock._Epoch = Epoch

-- Developer check: /taverne clock [time], e.g. /taverne clock 8:30pm
ns.commands.clock = function(rest)
    offset = nil -- measure again
    local now = GetServerTime()
    local o = Clock.RealmOffset()
    ns.Print(format("Clock: %s, %s; realm UTC%+g h; server time %d", Clock.Name(),
        Clock.TwelveHour() and "AM/PM" or "24 h", o / 3600, now))
    ns.Print(format("Now: %s (realm %s, PC %s, UTC %s)", Clock.When(now), date("!%H:%M", now + o),
        date("%H:%M", now), date("!%H:%M", now)))
    local days = Clock.Days()
    local names = {}
    for _, d in ipairs(days) do names[#names + 1] = d.text end
    ns.Print("Days: " .. table.concat(names, ", "))
    if rest ~= "" then
        local h, m = Clock.ParseTime(rest)
        if not h then
            ns.Print("Not a time: " .. rest)
            return
        end
        for i = 1, 2 do
            local d = days[i]
            local t = Clock.FromFields(d.year, d.month, d.day, h, m)
            ns.Print(format("%s %02d:%02d -> server time %d -> %s, %s", d.text, h, m, t, Clock.When(t), Clock.Until(t)))
        end
    end
end
