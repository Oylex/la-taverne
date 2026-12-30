local ADDON, ns = ...
ns.PerfMark("Perf")

-- /taverne perf (dev tool, not for players, plan 15 step 1): what La Taverne costs, per file and
-- per future module of plan 20, measured the same way in the same situations (idle in town, a city
-- with many allied players, a raid, the window open on each tab), to decide plan 15's changes and
-- plan 20's step 3. The game gives memory and CPU only for the whole addon, so the split comes from
-- Core.lua's marks: Lua memory and time when each file starts loading, each module's OnInit /
-- OnLogin, and, while measuring, the time spent in game events and messages per file that
-- registered them. Timers, tickers and frames' own scripts aren't split: they're the part of the
-- addon's CPU left unattributed.

local MEASURE_SECONDS = 60

-- Plan 20's split. UI.lua builds the core's window and most of the group finder's pages until R5.
local MODULE_OF = {
    Core = "core", Locale = "core", Menu = "core", Errors = "core", Guild = "core", Comm = "core",
    Zones = "core", Clock = "core", Alliance = "core", Vouch = "core", Presence = "core", Relay = "core (relay)",
    RelayPage = "core (relay)", Lynx = "core", Gamepad = "core", Minimap = "core", WhatsNew = "core",
    Tutorial = "core", GuildExport = "core", PlayerTip = "core", API = "core", Demo = "core (dev)", Dev = "core (dev)", Tests = "core (dev)", GameProbe = "core (dev)",
    DebugUI = "core (dev)", TestWindow = "core (dev)", Perf = "core (dev)", ["(end of files)"] = "saved variables",
    UI = "UI.lua (core + group finder)",
    AllyChat = "shared chat", RelayChat = "shared chat",
    Dungeons = "group finder", Groups = "group finder", Schedule = "group finder", Players = "group finder",
    InviteCard = "group finder", Calls = "group finder", ZonePage = "group finder",
    GroupsKit = "group finder", GroupsPage = "group finder", AvailabilityPage = "group finder", FinderPage = "group finder",
    AllyMap = "map", RelayMap = "map",
    Recipes = "professions", RecipeNames = "professions", ProfessionsPage = "professions",
    Recruit = "recruiting", RecruitAsk = "recruiting", RecruitPage = "recruiting",
    Invites = "auto-invite",
}

local function ModuleOf(file) return MODULE_OF[file] or "?" end

local run -- the measure under way: { label, started, kb = { start, min, max, last, grown }, cpu = {...}, ticker }
local lastReport

local function Kb(v) return format("%.0f KB", v) end
local function Ms(v) return format("%.1f ms", v) end

-- Rows { name, a, b } sorted by a, biggest first, as text lines.
local function Table(out, rows, fmtA, fmtB)
    table.sort(rows, function(x, y) return x[2] > y[2] end)
    for _, r in ipairs(rows) do
        out[#out + 1] = format("  %-30s %10s %10s", r[1], fmtA(r[2]), r[3] and fmtB(r[3]) or "")
    end
end

local function Profiler(metric)
    local p = C_AddOnProfiler
    if not (p and p.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric) then return nil end
    local id = Enum.AddOnProfilerMetric[metric]
    if id == nil then return nil end
    local ok, mine = pcall(p.GetAddOnMetric, ADDON, id)
    local okAll, all = pcall(p.GetOverallMetric, id)
    return ok and mine or nil, okAll and all or nil
end

local function AddonMemory()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then return nil end
    UpdateAddOnMemoryUsage()
    return GetAddOnMemoryUsage(ADDON)
end

-- Rough size of a saved table (no exact sizes in Lua): strings by length, tables and entries by count.
local function SizeOf(v, seen)
    local t = type(v)
    if t == "string" then return 24 + #v end
    if t ~= "table" then return 8 end
    if seen[v] then return 0 end
    seen[v] = true
    local size = 56
    for k, x in pairs(v) do size = size + 32 + SizeOf(k, seen) + SizeOf(x, seen) end
    return size
end

local function LoadSection(out)
    local marks = ns.perf.marks
    out[#out + 1] = ""
    out[#out + 1] = "===== Load: Lua memory and time from each file to the next (all addons' memory: approximate) ====="
    local byFile, byModule = {}, {}
    for i = 1, #marks - 1 do
        local m, n = marks[i], marks[i + 1]
        local kb, ms = n.kb - m.kb, n.ms - m.ms
        byFile[#byFile + 1] = { m.file, kb, ms }
        local mod = ModuleOf(m.file)
        byModule[mod] = byModule[mod] or { mod, 0, 0 }
        byModule[mod][2], byModule[mod][3] = byModule[mod][2] + kb, byModule[mod][3] + ms
    end
    local rows = {}
    for _, r in pairs(byModule) do rows[#rows + 1] = r end
    out[#out + 1] = "By future module:"
    Table(out, rows, Kb, Ms)
    out[#out + 1] = "By file:"
    Table(out, byFile, Kb, Ms)
    out[#out + 1] = "(\"(end of files)\" is the game loading LaTaverneDB, up to ADDON_LOADED.)"
end

local function StepsSection(out)
    out[#out + 1] = ""
    out[#out + 1] = "===== OnEnable, OnInit and OnLogin, per module (memory grown, time) ====="
    local rows = {}
    for name, s in pairs(ns.perf.steps) do
        if s.enableKb then rows[#rows + 1] = { format("%s enable", name), s.enableKb, s.enableMs } end
        rows[#rows + 1] = { format("%s init", name), s.initKb or 0, s.initMs or 0 }
        if s.loginKb then rows[#rows + 1] = { format("%s login", name), s.loginKb, s.loginMs } end
    end
    Table(out, rows, Kb, Ms)
end

local function SavedSection(out)
    out[#out + 1] = ""
    out[#out + 1] = "===== Saved variables (LaTaverneDB), estimated size per key ====="
    local rows, seen, total = {}, {}, 0
    for k, v in pairs(ns.db or {}) do
        local size = SizeOf(v, seen) / 1024
        total = total + size
        if size >= 1 then rows[#rows + 1] = { tostring(k), size } end
    end
    Table(out, rows, Kb)
    out[#out + 1] = "  total " .. Kb(total)
end

local function LiveSection(out, r)
    out[#out + 1] = ""
    out[#out + 1] = format("===== Measured %d s: %s =====", r.seconds, r.label)
    local kb = r.kb
    out[#out + 1] = format("Lua memory, all addons: start %s, end %s, lowest %s, highest %s; grown in steps %s (garbage made, roughly)",
        Kb(kb.start), Kb(kb.last), Kb(kb.min), Kb(kb.max), Kb(kb.grown))
    if r.addonKb then
        out[#out + 1] = format("La Taverne's memory (game): start %s, end %s", Kb(r.addonKb[1]), Kb(r.addonKb[2] or r.addonKb[1]))
    end
    if r.cpuSamples > 0 then
        out[#out + 1] = format("CPU (game profiler, recent average per frame): La Taverne %.3f ms, all addons %.3f ms (%d samples)",
            r.cpuMine / r.cpuSamples, r.cpuAll / r.cpuSamples, r.cpuSamples)
    else
        out[#out + 1] = "CPU: the game's profiler isn't available"
    end
    local files, labels, total = {}, {}, 0
    for file, f in pairs(r.files) do
        files[#files + 1] = { format("%s (%s)", file, ModuleOf(file)), f.ms, f.calls }
        total = total + f.ms
    end
    for label, f in pairs(r.labels) do labels[#labels + 1] = { label, f.ms, f.calls } end
    out[#out + 1] = format("Game events and messages, per file that handles them: %s in %d s", Ms(total), r.seconds)
    Table(out, files, Ms, tostring)
    out[#out + 1] = "Top events and messages:"
    while #labels > 25 do table.sort(labels, function(x, y) return x[2] > y[2] end) labels[#labels] = nil end
    Table(out, labels, Ms, tostring)
    out[#out + 1] = "(Not split: timers, tickers and frames' own scripts. Compare with the profiler's total.)"
end

local function Report(r)
    local out = {}
    local _, build, _, toc = GetBuildInfo()
    out[#out + 1] = format("La Taverne %s, /taverne perf, %s, game %s (%s), toc %s", tostring(ns.version),
        date("%Y-%m-%d %H:%M"), tostring((GetBuildInfo())), tostring(build), tostring(toc))
    local mem = AddonMemory()
    if mem then out[#out + 1] = "La Taverne's memory now (game): " .. Kb(mem) end
    out[#out + 1] = "Lua memory now, all addons: " .. Kb(collectgarbage("count"))
    local session, all = Profiler("SessionAverageTime")
    if session then
        local peak = Profiler("PeakTime")
        local over5 = Profiler("CountTimeOver5Ms")
        out[#out + 1] = format("CPU since startup (game profiler): %.3f ms per frame on average (all addons %.3f), peak %s, frames over 5 ms %s",
            session, all or 0, peak and Ms(peak) or "?", tostring(over5))
    end
    if r then LiveSection(out, r) end
    LoadSection(out)
    StepsSection(out)
    SavedSection(out)
    return table.concat(out, "\n")
end

local function Show(text)
    lastReport = text
    ns.TextDialog({
        kind = "perf",
        title = "La Taverne perf",
        width = 760,
        hint = "What La Taverne costs (dev tool, plan 15). Copy selects it all.",
        text = text,
        button = ns.L["Copy"],
        onButton = function()
            ns.SelectTextDialog()
            return false
        end,
    })
end

function ns.perf.Timed(fn, label, ...)
    local start = debugprofilestop()
    fn(...)
    local ms = debugprofilestop() - start
    local r = run
    if not r then return end
    local file = ns.perf.owners[fn] or "?"
    local f = r.files[file] or { ms = 0, calls = 0 }
    r.files[file] = f
    f.ms, f.calls = f.ms + ms, f.calls + 1
    local key = file .. ": " .. label
    local l = r.labels[key] or { ms = 0, calls = 0 }
    r.labels[key] = l
    l.ms, l.calls = l.ms + ms, l.calls + 1
end

local function Sample()
    local r = run
    if not r then return end
    local now = collectgarbage("count")
    local kb = r.kb
    if now > kb.last then kb.grown = kb.grown + (now - kb.last) end
    kb.last, kb.min, kb.max = now, math.min(kb.min, now), math.max(kb.max, now)
    local mine, all = Profiler("RecentAverageTime")
    if mine then
        r.cpuMine, r.cpuAll, r.cpuSamples = r.cpuMine + mine, r.cpuAll + (all or 0), r.cpuSamples + 1
    end
end

local function Stop()
    local r = run
    if not r then return end
    run = nil
    ns.perf.live = nil
    if r.ticker then r.ticker:Cancel() end
    r.seconds = math.floor(GetTime() - r.started + 0.5)
    local mem = AddonMemory()
    if mem and r.addonKb then r.addonKb[2] = mem end
    Show(Report(r))
end

local function Start(label)
    local kb = collectgarbage("count")
    local mem = AddonMemory()
    run = {
        label = label ~= "" and label or "no label", started = GetTime(),
        kb = { start = kb, last = kb, min = kb, max = kb, grown = 0 },
        addonKb = mem and { mem } or nil,
        cpuMine = 0, cpuAll = 0, cpuSamples = 0, files = {}, labels = {},
    }
    ns.perf.live = true
    run.ticker = C_Timer.NewTicker(1, Sample)
    local this = run
    C_Timer.After(MEASURE_SECONDS, function() if run == this then Stop() end end)
    ns.Print(format("perf: measuring %d s (%s). /taverne perf stop to end early.", MEASURE_SECONDS, run.label))
end

-- /taverne perf [label]: measure a minute, then the report. stop: end now. report: the report
-- without measuring (load, init, saved). last: the last report again.
ns.commands.perf = function(arg)
    arg = strtrim(arg or "")
    local word = arg:lower()
    if word == "stop" then
        if run then Stop() else ns.Print("perf: not measuring") end
    elseif word == "report" then
        Show(Report(nil))
    elseif word == "last" then
        if lastReport then Show(lastReport) else ns.Print("perf: no report yet") end
    elseif run then
        ns.Print("perf: already measuring. /taverne perf stop to end it.")
    else
        Start(arg)
    end
end

ns.PerfMark("(end of files)") -- (the last file of the .toc: from here to ADDON_LOADED, the saved variables)
