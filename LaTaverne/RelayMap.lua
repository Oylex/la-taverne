-- The guild relay's map job (Relay.lua elects one relay per guild and job; this file is what the
-- map job does).
local ADDON, ns = ...
ns.PerfMark("RelayMap")
local Relay = ns.Relay
local RelayMap = ns.NewModule("RelayMap", "map")
local when = ns.WhenOn(RelayMap) -- (handlers registered only while the feature is on)
local core = Relay.core
local stats, jobs, meter = core.stats, core.jobs, core.meter
local Measure, MarkFree, Note, Record, Release, HeardFrom, SendingPaused, Hash, IsSecret =
    core.Measure, core.MarkFree, core.Note, core.Record, core.Release, core.HeardFrom, core.SendingPaused,
    core.Hash, core.IsSecret
local RP = Relay.RP
local MAP_PREFIX = ns.Comm.MAP_PREFIX
local OPENMAP_PREFIX = "OpenMapLoc" -- OpenMap's positions (Map/Friends.lua), heard on the guild channel

local MAP_BATCH = 10          -- a batch at most this often (the steps below say who's in it)
local MAP_MOVING = 30         -- a player passed on at most this often while moving...
local MAP_STILL = 120         -- ...and while standing still
local MAP_FULL = 180          -- everyone again, with class and level
local MAP_MOVED = 0.01        -- moved less than this (1 % of the map) since the last place passed on: still
local MAP_GONE = 150          -- no word from their OpenMap this long: gone (OpenMap's own wait)
local MAP_CAP = 20            -- players in one batch, most recently moved first (and as many stops)
local MAP_STALL = 90          -- the holder not heard this long (it beacons every 60 s) while places come in
local MAP_SLOW_BELOW = 50     -- slowed down (steps doubled): back to normal under this % of the budget
local BUDGET_WARN, BUDGET_WARN_FOR = core.BUDGET_WARN, core.BUDGET_WARN_FOR

-- The players behind OpenMap's messages (it sends one every 10 s while moving): [key] = true.
local mapHeardFrom, mapSkippedFrom = {}, {}

-- Every candidate keeps the latest place of each guildmate who shares it through OpenMap (its
-- "Share where you are": OpenMapLoc on the guild channel) and doesn't run La Taverne: those who
-- do share their own place (AllyMap.lua). A state job: the holder sends one batch (RMAP) every
-- MAP_BATCH at most, with up to MAP_CAP players, most recently moved first: whoever moved more
-- than MAP_MOVED since the place it last passed on (at most every MAP_MOVING), or stood still
-- (every MAP_STILL), and everyone with class and level every MAP_FULL. Stopped sharing (OpenMap's
-- L0, or no word for MAP_GONE): in the batch's "off" list. Too busy on the map prefix: slower
-- steps (doubled), then the job goes to someone else. For the allied guilds only: my own guild
-- sees OpenMap's own dots (faster), my guild's RMAP is never drawn (Comm.lua reads it as my
-- guild's, only here).
-- places: [key] = { name, m, x, y, c, l, heard, moved (GetTime of its last move), sent = { m, x,
--   y, at } (the last place I passed on), full (class and level owed: new, changed, full refresh) }
-- gone: [key] = name, an "off" owed by the holder.
local places, gone = {}, {}
local mapBatchAt, mapFullAt = 0, 0
local mapSlow, mapBusySince = false, nil

local function MapStep(seconds) return mapSlow and seconds * 2 or seconds end

local function ValidPlace(m, x, y)
    if type(m) ~= "number" or m < 1 or m > 1000000 or m ~= math.floor(m) then return false end
    if type(x) ~= "number" or type(y) ~= "number" or not (x >= 0 and x <= 1 and y >= 0 and y <= 1) then return false end
    local ok, info = pcall(C_Map.GetMapInfo, m)
    return ok and info ~= nil
end

-- A name that fits in a batch: no separators, codes or link characters.
local function ValidMapName(name)
    return type(name) == "string" and not IsSecret(name) and #name <= 48 and name:find("%S") ~= nil
        and not name:find("[%c|%[%]:,;]")
end

-- A guildmate's place, from their OpenMap (test mode: a walker, /taverne dev walk).
function Relay:MapPlace(author, m, x, y, class, level)
    if not ValidMapName(author) or ns.IsMe(author) or not ns.Alliance:IsActive() then return end
    local key = ns.NameKey(author)
    if not key then return end
    -- They run La Taverne: they share their own place (AllyMap.lua), nothing to pass on.
    if ns.Presence:RunsAddon(author) then
        stats.mapSkipped = stats.mapSkipped + 1
        mapSkippedFrom[key] = true
        places[key] = nil
        return
    end
    m, x, y, level = tonumber(m), tonumber(x), tonumber(y), tonumber(level)
    if not ValidPlace(m, x, y) then
        stats.mapBad = stats.mapBad + 1
        return
    end
    if type(class) ~= "string" or #class > 20 or not class:match("^%u+$") then class = nil end
    if not level or level < 1 or level > 200 or level ~= math.floor(level) then level = nil end
    local now = GetTime()
    local e = places[key]
    if not e then
        e = { name = author, full = true }
        places[key] = e
    end
    if e.m ~= m or math.abs(x - e.x) > 0.002 or math.abs(y - e.y) > 0.002 then e.moved = now end
    if (class and class ~= e.c) or (level and level ~= e.l) then e.full = true end
    e.m, e.x, e.y, e.heard = m, x, y, now
    e.c, e.l = class or e.c, level or e.l
    gone[key] = nil
    stats.mapHeard = stats.mapHeard + 1
    mapHeardFrom[key] = true
end

-- They stopped sharing (OpenMap's L0).
function Relay:MapStop(author)
    if not ValidMapName(author) then return end
    local key = ns.NameKey(author)
    local e = key and places[key]
    if not e then return end
    places[key] = nil
    gone[key] = e.name
end

local function PruneMap(now)
    for key, e in pairs(places) do
        if now - e.heard > MAP_GONE then
            places[key] = nil
            gone[key] = e.name
        end
    end
end

-- x or y (0..1) as 3 base-36 digits (1/46655 of the map).
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local function Coord(v)
    local n = math.floor(v * 46655 + 0.5)
    local a, b, c = math.floor(n / 1296) + 1, math.floor(n / 36) % 36 + 1, n % 36 + 1
    return B36:sub(a, a) .. B36:sub(b, b) .. B36:sub(c, c)
end

local function MapDue(e, now)
    if e.full or not e.sent then return true end
    local s = e.sent
    local moved = s.m ~= e.m or math.abs(e.x - s.x) > MAP_MOVED or math.abs(e.y - s.y) > MAP_MOVED
    return now - s.at >= MapStep(moved and MAP_MOVING or MAP_STILL) - 0.5
end

-- As the holder: the next batch, once it's time and there's something to say. d = "name,map,x,y"
-- (",class,level" added when owed) joined by ";"; o = the names that stopped, joined by ";";
-- q = players still due after this batch.
local function PumpMap()
    local now = GetTime()
    PruneMap(now)
    local st = jobs.map
    if not st.holding then
        wipe(gone)
        return
    end
    if now - mapBatchAt < MapStep(MAP_BATCH) - 0.5 or SendingPaused() or not ns.Comm:IsAllyReady() then return end
    if now - mapFullAt >= MapStep(MAP_FULL) then
        mapFullAt = now
        for _, e in pairs(places) do e.full = true end
    end
    local due = {}
    for _, e in pairs(places) do
        if MapDue(e, now) then due[#due + 1] = e end
    end
    local offs = {}
    for key in pairs(gone) do
        if #offs >= MAP_CAP then break end
        offs[#offs + 1] = key
    end
    if #due == 0 and #offs == 0 then return end
    table.sort(due, function(a, b) return (a.moved or 0) > (b.moved or 0) end)
    local items, names = {}, {}
    for i = 1, math.min(#due, MAP_CAP) do
        local e = due[i]
        local item = format("%s,%d,%s,%s", e.name, e.m, Coord(e.x), Coord(e.y))
        if e.full then item = item .. "," .. (e.c or "") .. "," .. (e.l and tostring(e.l) or "") end
        items[#items + 1] = item
    end
    for i, key in ipairs(offs) do names[i] = gone[key] end
    local waiting = math.max(0, #due - MAP_CAP)
    local payload = { d = #items > 0 and table.concat(items, ";") or nil,
        o = #names > 0 and table.concat(names, ";") or nil, q = waiting, rp = RP }
    if not ns.Comm:SendAlly("RMAP", payload, "BULK", true, MAP_PREFIX) then return end
    Measure("RMAP", "map", ns.Comm.lastSend.parts, ns.Comm.lastSend.bytes)
    mapBatchAt = now
    for i = 1, #items do
        local e = due[i]
        e.sent, e.full = { m = e.m, x = e.x, y = e.y, at = now }, nil
    end
    for _, key in ipairs(offs) do gone[key] = nil end
    stats.mapBatches = stats.mapBatches + 1
    stats.mapSent = stats.mapSent + #items
    stats.mapOffs = stats.mapOffs + #names
    local report = st.report
    report.sent = report.sent + #items
    if waiting > report.maxq then report.maxq = waiting end
end

-- Watching the holder (not me): silent MAP_STALL while places come in (it beacons every minute,
-- and sends a batch whenever someone moves): it may be gone, the job is free (a stall election,
-- void if it's heard again).
local function WatchMap(job, st)
    local h = st.holder
    local now = GetTime()
    if now - h.heard < MAP_STALL then return end
    for _, e in pairs(places) do
        if now - e.heard < MAP_STALL then
            stats.stalls = stats.stalls + 1
            MarkFree(job, true, format("%s silent %d s with places to pass on", h.name, math.floor(now - h.heard)))
            return
        end
    end
end

-- Too busy on the map prefix: slower steps at once, and still busy BUDGET_WARN_FOR later, the job
-- handed over (chat untouched: its own prefix).
local function Busy(pct, now)
    if pct >= BUDGET_WARN then
        mapBusySince = mapBusySince or now
        if not mapSlow then
            mapSlow = true
            Note("map: %d%% of the game's limit: slower steps", pct)
        elseif now - mapBusySince >= BUDGET_WARN_FOR then
            meter.warnings = meter.warnings + 1
            Record("relay busy", "map: still %d%% of the game's limit after %d s: handed over", pct, BUDGET_WARN_FOR)
            Release("map", "busy")
        end
    else
        mapBusySince = nil
        if mapSlow and pct < MAP_SLOW_BELOW then
            mapSlow = false
            Note("map: back to normal steps")
        end
    end
end

-- (the job is the election's only while the feature is on)
function RelayMap:OnEnable()
    Relay:RegisterJob({
        name = "map", cap = "m1", offset = 5, prefix = MAP_PREFIX,
        onTake = function() mapBatchAt, mapFullAt = 0, 0 end, -- everyone at once (a full refresh)
        onRelease = function() mapSlow, mapBusySince = false, nil end,
        watch = WatchMap,
        tick = PumpMap,
        busy = Busy,
        -- OpenMap's positions reach me even without OpenMap.
        onLogin = function()
            if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
                pcall(C_ChatInfo.RegisterAddonMessagePrefix, OPENMAP_PREFIX)
            end
        end,
        State = function()
            local now = GetTime()
            local st = { kept = 0, recent = 0, stops = 0, slow = mapSlow, heardFrom = 0, skippedFrom = 0 }
            for _, e in pairs(places) do
                st.kept = st.kept + 1
                if now - e.heard < 60 then st.recent = st.recent + 1 end
            end
            for _ in pairs(gone) do st.stops = st.stops + 1 end
            for _ in pairs(mapHeardFrom) do st.heardFrom = st.heardFrom + 1 end
            for _ in pairs(mapSkippedFrom) do st.skippedFrom = st.skippedFrom + 1 end
            return st
        end,
    })
end

-- My guild's map relay's batches: it's still there.
when.On("RMAP", function(sender, p, isSelf)
    if isSelf then return end
    Relay:NoteProtocol(p.rp, true)
    HeardFrom("map", ns.NameKey(sender), p.q)
end)

-- OpenMap's messages to my guild: "L1 map x y class level" (tab-separated), "L0" stopped.
-- OpenMap needn't be installed here (OnLogin registers its prefix). Test mode: never the real
-- guild's (walkers stand in, below).
when.Event("CHAT_MSG_ADDON", function(prefix, text, channel, sender)
    if IsSecret(prefix) or IsSecret(text) or IsSecret(channel) or IsSecret(sender) then return end
    if prefix ~= OPENMAP_PREFIX or channel ~= "GUILD" or ns.Guild:IsSandbox() then return end
    if type(text) ~= "string" or #text > 120 or type(sender) ~= "string" then return end
    local kind, m, x, y, class, level = strsplit("\t", text, 6)
    if kind == "L1" then
        Relay:MapPlace(sender, m, x, y, class, level)
    elseif kind == "L0" then
        Relay:MapStop(sender)
    end
end)

-- Test mode: a made-up test guild member without La Taverne who shares through OpenMap, walking
-- a circle around where I stood (/taverne dev walk). Every test guild candidate hears it (OMLOC on
-- the test guild's channel), as OpenMap's messages reach a real guild.
when.On("OMLOC", function(sender, p, isSelf)
    if isSelf or not ns.Guild:IsSandbox() then return end
    if p.off then Relay:MapStop(p.as) else Relay:MapPlace(p.as, p.m, p.x, p.y, p.c, p.l) end
end)

local FAKE_CLASSES = { "WARRIOR", "MAGE", "PRIEST", "HUNTER", "ROGUE", "DRUID", "PALADIN", "WARLOCK", "SHAMAN" }
local walkers = {}
-- Started (true, true), stopped (true, false), or not possible (false: not test mode, a bad name,
-- or the game won't say where I am).
function Relay:FakeWalk(name)
    if not ns.Guild:IsSandbox() then return false end
    name = strtrim(name or "")
    if not ValidMapName(name) or ns.IsMe(name) then return false end
    local key = ns.NameKey(name)
    if walkers[key] then
        walkers[key]:Cancel()
        walkers[key] = nil
        ns.Comm:Send("OMLOC", { as = name, off = true }, "NORMAL")
        Relay:MapStop(name)
        return true, false
    end
    local m, x, y = ns.AllyMap.Here()
    if not m then return false end
    local class = FAKE_CLASSES[Hash(name) % #FAKE_CLASSES + 1]
    local angle = math.random() * 2 * math.pi
    local function Step()
        angle = angle + 0.17 -- (a lap in about 6 minutes, at one place every 10 s like OpenMap)
        local px = math.min(1, math.max(0, x + math.cos(angle) * 0.03))
        local py = math.min(1, math.max(0, y + math.sin(angle) * 0.03))
        ns.Comm:Send("OMLOC", { as = name, m = m, x = px, y = py, c = class, l = 60 }, "BULK", true)
        Relay:MapPlace(name, m, px, py, class, 60)
    end
    Step()
    walkers[key] = C_Timer.NewTicker(10, Step)
    return true, true
end
