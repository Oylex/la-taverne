-- Players: who can I ask?
--
-- "I'm available": a solo player says they want a group, with the roles ticked in the roles
-- bar, for dungeons, raids, battlegrounds and activity types: for each kind none, any (at their
-- level), or the ones chosen in a list (several kinds at once), the zones of those activities
-- (none: anywhere), and a short note. A /reload keeps it (and its choices); a logout ends it.
-- Not available, the note, the choices and the zones start over at each login or reload (every
-- kind on none: something must be chosen; the roles and the length stay). It lasts a chosen
-- time (15 min to 2 h, or until logout); 5 minutes before the end a popup offers to extend
-- it. It stops when joining a party, posting a group, accepting an invitation, or logging out.
-- AFK players stay listed but marked (the time keeps running); in a dungeon it's paused.
-- Shared with the guild and the allied guilds (allied guilds count as the guild).
--
-- Presence: who in the guild runs La Taverne. The Players page asks ("WHO"), clients answer
-- ("HERE") after a short random delay; any guild message counts too.
--
-- Messages:
--   AVAIL      player -> all   I'm available: roles, k (the kinds I want any of, after 1.6.1),
--                              dungeons (the keys I chose, and for older versions those of the
--                              kinds in k at my level; nil = any dungeon at my level), z (zones,
--                              uiMapIDs, for the activities: nil = anywhere), fill (a key in
--                              dungeons only for 1.6.1, which knows no raid nor battleground:
--                              left out), note, afk
--   AVAIL_OFF  player -> all   not available anymore (or paused)
--   WHO        anyone -> guild who runs La Taverne? (Players page open)
--   HERE       player -> guild me, with class and level
local ADDON, ns = ...
ns.PerfMark("Players")
local Players = ns.NewModule("Players")
local L = ns.L

local HEARTBEAT = 60
local EXPIRE = 150           -- someone else's availability without heartbeat for this long is gone
local WARN_BEFORE = 300      -- popup this long before the end
local PRESENCE_AGE = 20 * 60 -- "has La Taverne": heard from in the last 20 minutes
local WHO_WAIT = 20           -- after asking who's there: online members who didn't answer
local WHO_EVERY = 60          -- nobody asks again this soon after a question (anyone's)
local WHO_SPREAD_MIN, WHO_SPREAD_MAX = 1, 10 -- answers come this many seconds after a question
local NOTE_MAX = 80
local ZONES_MAX = 5 -- zones for the activities (Players.ZONES_MAX)

Players.DURATIONS = { 900, 1800, 3600, 7200, 0 } -- 0: until I log out
Players.DEFAULT_DURATION = 3600
Players.ZONES_MAX = ZONES_MAX

local available = {} -- others: [key] = { name, class, level, roles, dungeons, zones, note, afk, seen, scope, tag }
local present = {}   -- others running La Taverne: [key] = { name, class, level, seen }
local state = { active = false, expires = nil, warned = false, paused = false, sent = false }
local callbacks = {}

function Players:OnChange(fn) callbacks[#callbacks + 1] = fn end
local function Changed()
    for _, fn in ipairs(callbacks) do fn() end
end

-- My settings, per character: { duration, dungeons = { [key] = true } (the ones chosen in the
-- list), any = { [kind] = true } (the kinds I want any of: KINDS), zones = { [uiMapID] = true }
-- (the activities'; empty: anywhere), note }
local function Settings()
    local key = ns.FullName("player")
    ns.db.chars[key] = ns.db.chars[key] or {}
    local db = ns.db.chars[key]
    db.avail = db.avail or {}
    db.avail.dungeons = db.avail.dungeons or {}
    db.avail.zones = db.avail.zones or {}
    -- (Up to 1.6.1, nothing chosen meant any dungeon at my level.)
    if db.avail.any == nil then db.avail.any = next(db.avail.dungeons) and {} or { dungeons = true } end
    if db.avail.duration == nil then db.avail.duration = Players.DEFAULT_DURATION end
    return db.avail
end
Players.Settings = Settings

function Players.DurationText(seconds)
    if not seconds or seconds == 0 then return L["Until I log out"] end
    if seconds >= 3600 then return format(L["%d h"], seconds / 3600) end
    return format(L["%d min"], seconds / 60)
end

-- Scopes, like the group finder ---------------------------------------------------------------

local function OnBoth(msgType, fn)
    ns.Comm:On(msgType, function(sender, p, isSelf) fn(sender, p, isSelf, "guild") end)
    ns.Comm:OnAlly(msgType, function(sender, p, isSelf) fn(sender, p, isSelf, "ally") end)
end

local function Shared()
    return ns.Alliance:IsActive()
end

-- My availability ------------------------------------------------------------------------------

local function InDungeon()
    if not IsInInstance then return false end
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid") or false
end

function Players:IsActive()
    return state.active
end

function Players:IsPaused()
    return state.active and state.paused
end

-- Seconds left, or nil (until logout / not active).
function Players:Remaining()
    if not state.active or not state.expires then return nil end
    return math.max(0, state.expires - GetServerTime())
end

-- "Any dungeon at my level": a dungeon (not a raid, a battleground or an activity) in range of
-- that level.
local function AnyFits(key, level)
    local d = ns.DungeonByKey(key)
    if not d or d.activity or d.raid or d.bg then return false end
    local kind = ns.DungeonDifficulty(d, level)
    return kind ~= "impossible" and kind ~= "trivial"
end

-- An activity group's zone, for the zones a player chose (none chosen, or the group has no
-- zone: it fits).
local function ZoneFits(zones, zone)
    return not zones or not next(zones) or not zone or zones[zone] == true
end

-- The kinds of groups an availability wants, each on its own: none, any of them (AnyFitsKind),
-- or the ones chosen in the list. Several kinds at once.
local KINDS = { "dungeons", "raids", "battlegrounds", "activities" }
Players.KINDS = KINDS
local KIND_SET = {}
for _, kind in ipairs(KINDS) do KIND_SET[kind] = true end
-- Up to 1.6.1 (no kinds sent): nothing chosen meant any dungeon at their level.
local ANY_DUNGEONS = { dungeons = true }

-- What "any" of a kind takes, for a player of this level: a dungeon at that level (not grey or
-- red), a raid or a battleground they can enter, every activity type.
local function AnyFitsKind(kind, key, level)
    if kind == "dungeons" then return AnyFits(key, level) end
    if kind == "activities" then return true end
    return ns.CanEnter(key, level)
end
Players.AnyFitsKind = AnyFitsKind

-- Does "any" of this kind take something at this level? (Raids below 60: no. Level unknown: yes.)
function Players.AnyOpen(kind, level)
    if not level or level == 0 then return true end
    for _, d in ipairs(kind == "activities" and ns.Activities or ns.Dungeons) do
        if not d.test and ns.Groups.KindOf(d.key) == kind and AnyFitsKind(kind, d.key, level) then return true end
    end
    return false
end

-- The first level a kind opens at (its lowest minimum), or nil.
function Players.KindMin(kind)
    local min
    for _, d in ipairs(ns.Dungeons) do
        if not d.test and d.min and ns.Groups.KindOf(d.key) == kind and (not min or d.min < min) then min = d.min end
    end
    return min
end

-- The kinds a player wants any of ({ [kind] = true } or nil).
local function AnyOf(a)
    if a.any then return a.any end
    return a.dungeons == nil and ANY_DUNGEONS or nil
end
Players.AnyOf = AnyOf

-- Does a wish (dungeons chosen, kinds wanted any of, activity zones, level) take this dungeon,
-- raid, battleground or activity, in this zone? Never one closed at that level.
local function Wants(dungeons, any, zones, level, key, zone)
    key = ns.DungeonKey(key)
    if not ns.CanEnter(key, level) then return false end
    local kind = ns.Groups.KindOf(key)
    local ok
    if any and any[kind] then ok = AnyFitsKind(kind, key, level) else ok = dungeons ~= nil and dungeons[key] == true end
    if not ok then return false end
    return kind ~= "activities" or ZoneFits(zones, zone)
end

-- Does my availability want this dungeon, raid, battleground or activity (in this zone)? (Not
-- available: yes.)
function Players:WantsDungeon(key, zone)
    if not state.active then return true end
    local s = Settings()
    return Wants(s.dungeons, s.any, s.zones, UnitLevel("player"), key, zone)
end

-- What I send: k, the kinds I want any of; dungeons, the ones I chose and (for versions up to
-- 1.6.1, which read dungeons alone) the ones each "any" takes at my level, or nil for any dungeon
-- alone (what they read as any dungeon at my level).
local function MyPayload()
    local s = Settings()
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    local dungeons, zones, kinds, fill
    local activity = s.any.activities == true
    for _, kind in ipairs(KINDS) do
        if s.any[kind] then kinds = kinds or {} kinds[#kinds + 1] = kind end
    end
    if not (next(s.dungeons) == nil and kinds and #kinds == 1 and kinds[1] == "dungeons") then
        dungeons = {}
        local seen = {}
        local function Add(key)
            if not seen[key] then seen[key] = true dungeons[#dungeons + 1] = key end
        end
        for key in pairs(s.dungeons) do
            Add(key)
            activity = activity or ns.IsActivity(key)
        end
        for _, kind in ipairs(kinds or {}) do
            for _, d in ipairs(kind == "activities" and ns.Activities or ns.Dungeons) do
                if not d.test and ns.Groups.KindOf(d.key) == kind and AnyFitsKind(kind, d.key, level) then Add(d.key) end
            end
        end
        -- Raids and battlegrounds alone: 1.6.1 knows none of them, drops them all, and reads
        -- nothing left as any dungeon. A key it knows goes with them (fill): PvP for
        -- battlegrounds alone, Other otherwise; it's left out on reading (after 1.6.1).
        local known, pvp = false, #dungeons > 0
        for _, key in ipairs(dungeons) do
            local d = ns.DungeonByKey(key)
            if d and not d.raid and not d.bg then known = true end
            if not (d and d.bg) then pvp = false end
        end
        if not known then
            fill = pvp and "PVP" or "OTHER"
            dungeons[#dungeons + 1] = fill
        end
    end
    if activity and next(s.zones) then
        zones = {}
        for id in pairs(s.zones) do zones[#zones + 1] = id end
    end
    return {
        roles = ns.Groups.RoleList(ns.Groups:GetMyRoles()), dungeons = dungeons, k = kinds, z = zones, fill = fill,
        note = s.note ~= "" and s.note or nil, afk = ns.IsAway() or nil,
        class = class, level = UnitLevel("player"), vis = Shared() and "ally" or nil,
    }
end

local function SendOff(alsoAlly)
    ns.Comm:Send("AVAIL_OFF", {})
    if alsoAlly and ns.Alliance:IsActive() then ns.Comm:SendAlly("AVAIL_OFF", {}) end
end

local broadcastPending = false
function Players:Broadcast()
    if broadcastPending then return end
    broadcastPending = true
    C_Timer.After(1, function()
        broadcastPending = false
        if not state.active then return end
        local wasPaused = state.paused
        state.paused = InDungeon()
        if wasPaused ~= state.paused then Changed() end

        if state.paused then
            if state.sent then SendOff(state.sentAlly) state.sent = false end
            return
        end
        ns.Comm:Send("AVAIL", MyPayload())
        -- Allied guilds: when shared, and once more after unsharing (with vis = nil they drop it).
        if ns.Alliance:IsActive() and (Shared() or state.sentAlly) then
            ns.Comm:SendAlly("AVAIL", MyPayload())
            state.sentAlly = Shared()
        end
        state.sent = true
    end)
end

-- Start. Returns ok, error text, and "choose" when nothing is chosen (the form's job: the chat
-- line's [I'm available...] after a relog, which empties the choices).
function Players:Start()
    if ns.InParty() then return false, L["You're in a party: post a group for your party instead."] end
    if not next(ns.Groups:GetMyRoles()) then return false, L["Tick at least one role you can play first."] end
    -- (nothing chosen would go out as any dungeon, which older versions read it as)
    local s = Settings()
    -- ("any" of a kind closed at my level, raids below 60: nothing either)
    local anyOpen = false
    for kind in pairs(s.any) do
        if Players.AnyOpen(kind, UnitLevel("player")) then anyOpen = true end
    end
    if not next(s.dungeons) and not anyOpen then
        return false, L["Choose something for at least one kind: any, or ticked in its list."], "choose"
    end
    local duration = Settings().duration or Players.DEFAULT_DURATION
    state.active = true
    state.expires = duration > 0 and (GetServerTime() + duration) or nil
    state.warned = false
    self:Broadcast()
    ns.Print(format(L["You're available (%s). Leaders looking for players see you."], Players.DurationText(duration)))
    Changed()
    return true
end

-- Stop. reason: a chat line to show, or nil.
function Players:Stop(reason)
    if not state.active then return end
    state.active, state.expires, state.warned, state.paused = false, nil, false, false
    SendOff(true)
    state.sent, state.sentAlly = false, false
    if Players.HidePopup then Players.HidePopup() end
    if reason then ns.Print(reason) end
    Changed()
end

-- Extend from now, for a new duration (also remembered as my choice).
function Players:Extend(duration)
    Settings().duration = duration
    if not state.active then return end
    state.expires = duration > 0 and (GetServerTime() + duration) or nil
    state.warned = false
    if Players.HidePopup then Players.HidePopup() end
    self:Broadcast()
    Changed()
end

-- Test: bring the end close so the expiry popup shows within a few seconds.
function Players:DevExpireSoon()
    if not state.active then return false end
    state.expires = GetServerTime() + WARN_BEFORE
    state.warned = false
    Changed()
    return true
end

-- From the availability dialog: roles (the roles bar's), dungeons, duration and note in one go,
-- then start (start = true), or update a running availability. Returns ok, error text.
-- d = { roles = { [role] = true }, dungeons = { [key] = true } (chosen), any = { [kind] = true },
-- zones = { [uiMapID] = true }, duration, note }
function Players:Apply(d, start)
    for _, role in ipairs(ns.Groups.ROLES) do ns.Groups:SetMyRole(role, d.roles[role] == true) end
    local s = Settings()
    wipe(s.dungeons)
    for key in pairs(d.dungeons) do s.dungeons[key] = true end
    s.any = {}
    for kind in pairs(d.any or {}) do if KIND_SET[kind] then s.any[kind] = true end end
    wipe(s.zones)
    for id in pairs(d.zones or {}) do s.zones[id] = true end
    s.note = strtrim(d.note or ""):sub(1, NOTE_MAX)
    if start then
        s.duration = d.duration
        return self:Start()
    end
    -- A new length counts from now; the same length keeps the current end.
    if d.duration ~= s.duration then self:Extend(d.duration) end
    self:SettingsChanged()
    return true
end

-- Settings changed while available: tell everyone.
function Players:SettingsChanged()
    if state.active then self:Broadcast() end
    Changed()
end

function Players:SetNote(note)
    Settings().note = strtrim(note or ""):sub(1, NOTE_MAX)
    self:SettingsChanged()
end


-- Other players --------------------------------------------------------------------------------

-- Does a group's dungeon, raid, battleground or activity fit what an available player asked for?
-- One they chose, or one of a kind they want any of (at their level); an activity in one of their
-- zones, if they chose any. zone: the group's (activities).
local function DungeonFits(a, key, zone)
    return Wants(a.dungeons, AnyOf(a), a.zones, a.level, key, zone)
end
Players.DungeonFits = DungeonFits

-- Would an available player fit? A role still missing ({ [role] = n }), and the dungeon is one
-- they want (or at their level).
function Players:FitsNeed(a, dungeon, missing, zone)
    local roleOk = false
    for role in pairs(a.roles or {}) do
        if (missing[role] or 0) > 0 then roleOk = true break end
    end
    return roleOk and DungeonFits(a, dungeon, zone)
end

-- Does an available player fit a group? A role it misses, and a dungeon they want (or at their level).
function Players:FitsGroup(a, l)
    if not l or not ns.Groups:IsOpen(l) then return false end
    return self:FitsNeed(a, l.dungeon, ns.Groups:MissingRoles(l), l.zone)
end

-- Available players (not AFK) who'd fit a group being made: the create form's hint.
function Players:GetFittingFor(dungeon, missing, zone)
    local out = {}
    if not dungeon then return out end
    for _, a in pairs(available) do
        if not a.afk and self:FitsNeed(a, dungeon, missing, zone) then out[#out + 1] = a end
    end
    table.sort(out, function(x, y) return x.name < y.name end)
    return out
end

-- Available players (not me), AFK last.
function Players:GetAvailable()
    local out = {}
    for _, a in pairs(available) do out[#out + 1] = a end
    table.sort(out, function(a, b)
        if (a.afk or false) ~= (b.afk or false) then return not a.afk end
        return a.name < b.name
    end)
    return out
end

function Players:CountAvailable()
    local n = 0
    for _ in pairs(available) do n = n + 1 end
    return n
end

-- Available players who fit my open group.
function Players:CountFitting()
    local mine = ns.Groups:GetMine()
    if not mine then return 0 end
    local n = 0
    for _, a in pairs(available) do
        if not a.afk and self:FitsGroup(a, mine) then n = n + 1 end
    end
    return n
end

-- Wanted groups, from a list of available players: { { dungeon or anyKind, TANK = n, HEALER = n,
-- DAMAGER = n, total, zone } }, most wanted first (zone: an activity's zone the most of them
-- asked for, if any asked for one). Roles: each player counts once per role they offer.
local function Demand(list)
    local byKey = {}
    local function Count(id, row, a, activity)
        local d = byKey[id] or row
        byKey[id] = d
        d.total = d.total + 1
        for role in pairs(a.roles or {}) do d[role] = (d[role] or 0) + 1 end
        if activity and a.zones then
            d.zones = d.zones or {}
            for zid in pairs(a.zones) do d.zones[zid] = (d.zones[zid] or 0) + 1 end
        end
    end
    for _, a in pairs(list) do
        if not a.afk then
            for kind in pairs(AnyOf(a) or {}) do
                -- (Not "any raid" below 60: none of them takes them.)
                if Players.AnyOpen(kind, a.level) then Count("any:" .. kind, { anyKind = kind, total = 0 }, a, kind == "activities") end
            end
            for key in pairs(a.dungeons or {}) do
                Count(key, { dungeon = key, total = 0 }, a, ns.IsActivity(key))
            end
        end
    end
    local out = {}
    for _, d in pairs(byKey) do
        if d.zones then
            local best, most = nil, 0
            for id, n in pairs(d.zones) do
                if n > most or (n == most and best and id < best) then best, most = id, n end
            end
            d.zone, d.zones = best, nil
        end
        out[#out + 1] = d
    end
    -- Most asked first; "any" of a kind before the ones chosen, then by name.
    table.sort(out, function(a, b)
        if a.total ~= b.total then return a.total > b.total end
        if (a.anyKind ~= nil) ~= (b.anyKind ~= nil) then return a.anyKind ~= nil end
        return (a.anyKind or ns.DungeonName(a.dungeon)) < (b.anyKind or ns.DungeonName(b.dungeon))
    end)
    return out
end
Players.Demand = Demand

-- What available players ask for: one row per dungeon, raid, battleground or activity chosen,
-- and per kind wanted any of ({ anyKind }), with how many players and of each role; an
-- activity's with the zone most asked for.
function Players:GetDemand()
    return Demand(available)
end

-- Online guild members, each with: tier "available" | "addon" | "none", and the available entry.
-- Allied available players are added too (tier "available"), and allied players online on the
-- alliance channel (tier "addon"), with their tag.
function Players:GetOnline()
    local out, seen = {}, {}
    local now = GetServerTime()
    for _, m in ipairs(ns.Guild:GetOnline()) do
        local key = ns.NameKey(m.name)
        if not ns.IsMe(m.name) then
            seen[key] = true
            local a = available[key]
            local p = present[key]
            local tier = a and "available" or ((p and now - p.seen < PRESENCE_AGE) and "addon" or "none")
            out[#out + 1] = { key = key, name = m.name, class = m.class or (p and p.class), level = m.level or (p and p.level),
                tier = tier, avail = a }
        end
    end
    for key, a in pairs(available) do
        if not seen[key] then
            seen[key] = true
            out[#out + 1] = { key = key, name = a.name, class = a.class, level = a.level, tier = "available", avail = a, tag = a.tag }
        end
    end
    -- Allied players online on the alliance channel (they run La Taverne), with their guild's
    -- tag; not those shown to be outside the guild they claim.
    if ns.Vouch and ns.Alliance and ns.Alliance:IsActive() then
        for _, item in ipairs(ns.Vouch:GetPlayers()) do
            local key = ns.NameKey(item.name)
            if item.online and not seen[key] and not ns.IsMe(item.name) and item.state ~= "denied" then
                seen[key] = true
                out[#out + 1] = { key = key, name = item.name, class = item.class, level = item.level, tier = "addon",
                    tag = item.tag or item.guild or "?" }
            end
        end
    end
    local order = { available = 1, addon = 2, none = 3 }
    table.sort(out, function(a, b)
        local oa = order[a.tier] + ((a.avail and a.avail.afk) and 0.5 or 0)
        local ob = order[b.tier] + ((b.avail and b.avail.afk) and 0.5 or 0)
        if oa ~= ob then return oa < ob end
        return a.name < b.name
    end)
    return out
end

-- Any guild message from a player: they run La Taverne.
-- Guild members seen with La Taverne, saved so the Alliance page lists them while they're
-- offline too. Per guild of mine (test guilds apart): [nameKey] = { name, class, level, seen }.
local function Memory() return ns.SeenMemory("guildSeen") end

function Players:NoteAddon(name, class, level)
    if not name or ns.IsMe(name) then return end
    local key = ns.NameKey(name)
    local p = present[key] or { name = name }
    present[key] = p
    p.seen = GetServerTime()
    if type(class) == "string" then p.class = class end
    if tonumber(level) then p.level = tonumber(level) end
    local memory = Memory()
    if memory then
        local item = memory[key]
        if item then
            item.name, item.class, item.level, item.seen = name, p.class, p.level, p.seen
            item.missed = nil
        else
            memory[key] = { name = name, class = p.class, level = p.level, seen = p.seen }
        end
    end
end

-- After asking who's there: forget the remembered members who left the guild, and the ones
-- online when asked and still online (the roster says so) who didn't answer: they don't run
-- La Taverne any more. onlineThen: who was online when the question went out (someone who
-- logged in after it never heard it). Silent twice in a row, not once: a busy guild can hold an
-- answer back past the wait.
local function ForgetSilent(asked, onlineThen)
    local memory = Memory()
    if not memory or ns.Guild:GetRosterCount() == 0 then return end
    local changed = false
    for key, item in pairs(memory) do
        local member = ns.Guild:GetMember(item.name)
        if not member then
            memory[key] = nil
            changed = true
        elseif member.online and onlineThen[key] and (item.seen or 0) < asked then
            item.missed = (item.missed or 0) + 1
            ns.Comm:LogNote(format("who's there: no answer from %s (%d in a row)", item.name, item.missed),
                item.missed >= 2 and "guildmate forgotten" or nil)
            if item.missed >= 2 then
                memory[key] = nil
                changed = true
            end
        end
    end
    if changed then Changed() end
end

-- The last question, mine or someone else's: everyone hears the answers, so nobody asks again
-- for a minute (a big guild answers each question with one message per player).
local lastWho = 0
local function WatchAnswers()
    lastWho = GetTime()
    local asked = GetServerTime()
    local onlineThen = {}
    for _, m in ipairs(ns.Guild:GetOnline()) do onlineThen[ns.NameKey(m.name)] = true end
    C_Timer.After(WHO_WAIT, function() ForgetSilent(asked, onlineThen) end)
end

function Players:AskWho()
    if GetTime() - lastWho < WHO_EVERY then return end
    -- The sweep counts on the answers: only when the question went out now (not just queued).
    if not ns.Comm:Send("WHO", {}) then
        lastWho = GetTime()
        return
    end
    WatchAnswers()
end

-- Guild members with La Taverne, online first then most recent: { name, class, level, seen,
-- online }. Online: in the roster as online and heard from lately.
function Players:GetGuildAddonUsers()
    local out, now = {}, GetServerTime()
    local memory = Memory() or {}
    -- Heard from before my guild's name was known (just after login): not saved yet.
    for key, p in pairs(present) do
        if not memory[key] and ns.Guild:IsMember(p.name) then
            local member = ns.Guild:GetMember(p.name)
            out[#out + 1] = { name = p.name, class = member.class or p.class, level = member.level or p.level,
                seen = p.seen, online = member.online and now - p.seen < PRESENCE_AGE or false }
        end
    end
    for key, item in pairs(memory) do
        local member = ns.Guild:GetMember(item.name)
        if member then
            local p = present[key]
            local seen = math.max(item.seen or 0, p and p.seen or 0)
            out[#out + 1] = { name = item.name, class = member.class or item.class, level = member.level or item.level,
                seen = seen, online = member.online and now - seen < PRESENCE_AGE or false }
        end
    end
    table.sort(out, function(a, b)
        if a.online ~= b.online then return a.online end
        return (a.seen or 0) > (b.seen or 0)
    end)
    return out
end

-- Messages ------------------------------------------------------------------------------------

OnBoth("AVAIL", function(sender, p, isSelf, scope)
    if isSelf then return end
    local key = ns.NameKey(sender)
    -- Allied: only when shared with the allied guilds.
    if scope == "ally" and p.vis ~= "ally" then
        if available[key] and available[key].scope == "ally" then
            available[key] = nil
            Changed()
        end
        return
    end
    local roles = ns.Groups.RoleSet(p.roles)
    if not roles then return end
    -- The kinds wanted any of (after 1.6.1); their keys in dungeons are for older versions: left out.
    local any
    if type(p.k) == "table" then
        any = {}
        for _, kind in ipairs(p.k) do
            if KIND_SET[kind] then any[kind] = true end
        end
    end
    local dungeons
    if type(p.dungeons) == "table" then
        for _, k in ipairs(p.dungeons) do
            if type(k) == "string" and ns.DungeonByKey(k) and not (any and any[ns.Groups.KindOf(k)])
                and k ~= p.fill then
                dungeons = dungeons or {}
                dungeons[k] = true
            end
        end
    end
    local zones
    if type(p.z) == "table" then
        for i, id in ipairs(p.z) do
            if i > ZONES_MAX then break end
            if type(id) == "number" then
                zones = zones or {}
                zones[id] = true
            end
        end
    end
    local previous = available[key]
    local a = {
        key = key, name = sender, class = type(p.class) == "string" and p.class or nil,
        level = tonumber(p.level), roles = roles, dungeons = dungeons, any = any, zones = zones,
        note = type(p.note) == "string" and p.note:sub(1, NOTE_MAX) or nil,
        afk = p.afk and true or nil, seen = GetServerTime(), scope = scope,
        tag = scope == "ally" and ns.Alliance:GetTag(p.g) or nil,
    }
    available[key] = a
    if scope == "guild" then Players:NoteAddon(sender, a.class, a.level) end
    -- A leader with an open group hears about a player who just became available and fits.
    local mine = ns.Groups:GetMine()
    if not previous and not a.afk and mine and Players:FitsGroup(a, mine) then
        ns.Print(format(L["%s is available and fits your group (%s). Invite them from the Availability page."],
            sender .. (a.tag and (" [" .. a.tag .. "]") or ""), ns.Groups:Title(mine)))
    end
    Changed()
end)

OnBoth("AVAIL_OFF", function(sender, _, isSelf)
    if isSelf then return end
    local key = ns.NameKey(sender)
    if available[key] then
        available[key] = nil
        Changed()
    end
end)

ns.Comm:On("WHO", function(_, _, isSelf)
    if isSelf then return end
    -- Someone else asked: I hear the answers too.
    if GetTime() - lastWho >= WHO_EVERY then WatchAnswers() end
    -- Spread out, so a big guild's answers don't all arrive in the same second.
    C_Timer.After(WHO_SPREAD_MIN + math.random() * (WHO_SPREAD_MAX - WHO_SPREAD_MIN), function()
        local _, class = UnitClass("player")
        ns.Comm:Send("HERE", { class = class, level = UnitLevel("player") })
    end)
end)

ns.Comm:On("HERE", function(sender, p, isSelf)
    if isSelf then return end
    Players:NoteAddon(sender, p.class, p.level)
    Changed()
end)

-- My guildmates' hellos on the alliance channel (Vouch.lua: when they join it, when they answer
-- an allied hello, every 4-4.5 minutes, and when something they say changes). Comm.lua already
-- counted them as running La Taverne; this keeps what they say about themselves: away (afk), and
-- the relay fields (Relay.lua): rl = relay switch on, cap = jobs they can do, rp = relay protocol,
-- tr = their tier for the chat job (0-3, or "x" can't, then tw = why: a short code).
-- Only while there's an alliance: no alliance channel, no hellos.
ns.Comm:On("HI", function(sender, p, isSelf)
    if isSelf then return end
    local key = ns.NameKey(sender)
    local entry = present[key]
    if not entry then return end -- (Comm.lua noted them just before)
    local old = entry.hello
    local now = GetServerTime()
    entry.hello = {
        t = now,
        afk = p.afk and true or nil,
        rl = (p.rl == 1 or p.rl == true) or nil,
        cap = type(p.cap) == "string" and #p.cap <= 64 and p.cap or nil,
        rp = tonumber(p.rp),
        tr = (p.tr == "x" or tonumber(p.tr)) and p.tr or nil,
        tw = type(p.tw) == "string" and #p.tw <= 16 and p.tw or nil,
    }
    -- Saved too: after my next login, what they said last stands in until they say it again.
    local item = (Memory() or {})[key]
    if item then item.rl, item.cap = entry.hello.rl, entry.hello.cap end
    -- The Players page only cares about someone new, or someone going away or coming back.
    if not old or now - old.t >= PRESENCE_AGE or (old.afk or false) ~= (entry.hello.afk or false) then
        Changed()
    end
end)

-- Right after I join the alliance channel, the guildmates already online haven't said hello yet
-- (they do every 4-4.5 min, 5 at most). For those first minutes, one seen with La Taverne before
-- (the saved memory) and online in the roster counts as running it, and what their last hello
-- said as what it says now. After that, every guildmate who runs it has said hello: only what
-- was heard counts, so a wrong guess never lasts more than 5 minutes.
local HELLO_ROUND = 300
local allyReadyAt -- GetTime() my alliance channel got ready
ns.Comm:OnReady(function(role)
    if role == "ally" then allyReadyAt = GetTime() end
end)

-- Has every guildmate running La Taverne said hello since I joined the alliance channel?
function Players:HellosComplete()
    return allyReadyAt ~= nil and GetTime() - allyReadyAt >= HELLO_ROUND
end

-- Seen with La Taverne before, online now, and not heard yet: the saved memory's entry, during
-- my first minutes on the alliance channel only.
local function Remembered(key, name)
    if Players:HellosComplete() then return nil end
    local item = (Memory() or {})[key]
    local member = item and ns.Guild:GetMember(name or item.name)
    return member and member.online and item or nil
end

-- Does this guildmate run La Taverne (heard from in the last 20 minutes, or remembered while
-- the hellos aren't all in)? Then they share their own guild lines with the allied guilds
-- (AllyChat.lua): the relay only covers for them. A wrong guess costs little: their line 5 s
-- late (the relay waits for their own copy first), or one extra copy, dropped by receivers.
function Players:RunsAddon(name)
    local key = name and ns.NameKey(name)
    if not key then return false end
    local p = present[key]
    if p and p.seen and GetServerTime() - p.seen < PRESENCE_AGE then return true end
    return Remembered(key, name) ~= nil
end

-- Guildmates whose hello I heard in the last maxAge seconds (online in the roster):
-- { name, t, afk, rl, cap, rp, tr, tw }. For Relay.lua (who else can relay right now). While the hellos
-- aren't all in, also those remembered from last time and not heard yet: { name, rl, cap,
-- probable = true }.
function Players:GetGuildHellos(maxAge)
    local out, now = {}, GetServerTime()
    local listed = {}
    for key, entry in pairs(present) do
        local h = entry.hello
        local member = h and now - h.t < maxAge and ns.Guild:GetMember(entry.name)
        if member and member.online then
            out[#out + 1] = { name = entry.name, t = h.t, afk = h.afk, rl = h.rl, cap = h.cap, rp = h.rp,
                tr = h.tr, tw = h.tw }
            listed[key] = true
        end
    end
    if not self:HellosComplete() then
        for key, item in pairs(Memory() or {}) do
            if not listed[key] and type(item) == "table" and item.name and not ns.IsMe(item.name)
                and Remembered(key, item.name) then
                out[#out + 1] = { name = item.name, rl = item.rl, cap = item.cap, probable = true }
            end
        end
    end
    return out
end

-- Expiry popup ---------------------------------------------------------------------------------
-- A confirmation window at the top of the screen like a ready check (ns.ConfirmDialog, not the
-- game's dialog): "+15 min", "+1 h" (the length I chose last comes first) and "Stop". The time
-- left updates while it's open. Escape or doing nothing: it ends at the set time, and the chat
-- line offers to start again.

-- Add time to my availability (from its current end), and remember it as my usual length.
function Players:AddTime(seconds)
    if not state.active or not state.expires then return end
    Settings().duration = seconds
    state.expires = math.max(state.expires, GetServerTime()) + seconds
    state.warned = false
    self:Broadcast()
    Changed()
end

local function PopupText()
    local left = Players:Remaining() or 0
    return format(L["You're still available for %d min (until %s)."], math.max(1, math.ceil(left / 60)),
        date("%H:%M", state.expires or GetServerTime()))
end

local function ShowPopup()
    -- The length I chose last comes first.
    local last = Settings().duration
    local choices = (last == 3600 or last == 7200) and { 3600, 900 } or { 900, 3600 }
    ns.ConfirmDialog({
        kind = "avail",
        -- Only a click on a button adds time or stops: never Escape or the X.
        text = function() if state.active then return PopupText() end end,
        buttons = {
            { text = "+" .. Players.DurationText(choices[1]), onClick = function() Players:AddTime(choices[1]) end },
            { text = "+" .. Players.DurationText(choices[2]), onClick = function() Players:AddTime(choices[2]) end },
            { text = L["Stop"], onClick = function() Players:Stop(L["You're no longer available."]) end },
        },
    })
end

Players.HidePopup = function()
    ns.CloseConfirmDialog("avail")
end

-- Timers and events ------------------------------------------------------------------------------

local function Tick()
    local now = GetServerTime()
    -- Others: gone without heartbeat.
    local removed = false
    for key, a in pairs(available) do
        if now - a.seen > EXPIRE then
            available[key] = nil
            removed = true
        end
    end
    if removed then Changed() end
    -- Mine: warning, then the end.
    if state.active and state.expires then
        local left = state.expires - now
        if left <= 0 then
            -- The time ran out: a link in the chat line starts again with the same settings.
            Players:Stop(L["You're no longer available."]
                .. " |Haddon:LaTaverne:avail:start|h|cff71d5ff[" .. L["I'm available..."] .. "]|r|h")
        elseif left <= WARN_BEFORE and not state.warned then
            state.warned = true
            ShowPopup()
            ns.Sound("notice")
        end
    end
end

-- After a /reload: my availability as it was (saved at PLAYER_LOGOUT, which a /reload fires too),
-- unless it ran out meanwhile. Otherwise (a login, or not available): a blank form, no note,
-- nothing chosen (the roles and the length stay).
local function Resume(reload)
    local s = Settings()
    local saved = s.session
    s.session = nil
    local now = GetServerTime()
    if reload and saved and (saved.ends == 0 or (tonumber(saved.ends) or 0) > now) and not ns.InParty() then
        state.active = true
        state.expires = saved.ends ~= 0 and saved.ends or nil
        state.warned = false
        Players:Broadcast()
        Changed()
        return
    end
    wipe(s.dungeons)
    s.any = {} -- (nothing: each kind on none, to choose on purpose)
    wipe(s.zones)
    s.note = ""
end

function Players:OnLogin()
    ns.PruneSeen("guildSeen")
    ns.On("PLAYER_LOGOUT", function()
        Settings().session = state.active and { ends = state.expires or 0 } or nil
    end)
    -- The first loading screen says whether it's a /reload. A client that doesn't say: taken as
    -- a login (availability lost on /reload, rather than kept past a logout).
    local resumed = false
    ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReloadingUi)
        if resumed then return end
        resumed = true
        Resume(isReloadingUi == true and not isInitialLogin)
    end)
    C_Timer.NewTicker(5, Tick)
    C_Timer.NewTicker(HEARTBEAT, function() if state.active then Players:Broadcast() end end)
    -- Joining any party ends it: in a party, post a group for the party instead.
    ns.On("GROUP_ROSTER_UPDATE", function()
        if state.active and ns.InParty() then
            Players:Stop(L["You joined a party: you're no longer available."])
        end
    end)
    -- AFK shows on my entry (the time keeps running).
    ns.On("PLAYER_FLAGS_CHANGED", function(unit)
        if unit == "player" and state.active then Players:Broadcast() end
    end)
    -- In a dungeon: paused (hidden), back when leaving.
    ns.On("PLAYER_ENTERING_WORLD", function()
        if state.active then Players:Broadcast() Changed() end
    end)
end
