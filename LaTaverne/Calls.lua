-- Zone calls: a quick call tied to where I stand, with no group behind it (help with a hard quest
-- or an elite, someone attacking me, a campfire with buffs), and "available here": an
-- availability for an activity in the zone I'm in (plan 21, step 7).
--
-- Quick calls: preset, no text of their own: quick, each player reads them in their own
-- language, nothing to moderate. One call per player: a new one replaces mine. It ends when its
-- time is up (each kind its own, or a length chosen with a right-click), when I stop it, or when
-- I leave the zone. A short wait between two calls. Sent to my guild (guild channel) and the
-- allied guilds (alliance channel), as CALL, and again every RESEND while it's on (where I stand
-- now), so someone who logs in or reloads sees it; CALL_END when it ends.
-- Made with the three round buttons of the Group finder (FinderPage.lua), the minimap menu's
-- Quick call part, or /taverne call help|pvp|fire.
-- Shown on the world map only: an icon per kind over the player's dot (or alone at the call's
-- place when they don't share their position), the call and how long ago in its tooltip, a click
-- whispers them, a shift-click asks to join them (CallJoin.lua). Players in that zone also get one chat line (Options, Group finder: on by default),
-- with the new group alert's sound (Options, Group finder). Never guild-wide in chat.
--
-- Available here: an availability (Players.lua) for an activity type whose zones hold the zone
-- its player stands in (their map dot, AllyMap.lua) shows the activity's icon on that dot, and
-- players in that zone get one chat line, when it starts or when its player comes back into the
-- zone (same option as the calls'). Nothing new on the wire: the availability and the position
-- are enough. For 1.9.0, which knows the quest partner call (PARTNER) and not this, an
-- availability here for Quests also sends that call (the compatibility copy), resent as calls
-- are, ended with it. A PARTNER call from someone available here is that copy: not shown again.
-- A PARTNER call from someone who isn't (1.9.0, its own call): shown as a call, as before.
local ADDON, ns = ...
ns.PerfMark("Calls")
local Calls = ns.NewModule("Calls", "groupfinder")
local when = ns.WhenOn(Calls) -- (handlers registered only while the feature is on)
local L = ns.L

local RESEND = 60       -- seconds between two sends of my call while it's on
local WAIT = 30         -- seconds between two calls of mine (a cancel doesn't reset it)
local CHECK = 5         -- seconds between looks at my call (time up, zone left) and the others'
-- A call not heard again for this long is gone (its player went offline). Well over RESEND: a
-- resend can be late (a send queue, the game holding addon messages in an instance fight).
local GRACE = 200
local RING = 32         -- the ring around the player's dot on the map (wider than a group member's)
local ICON = 16         -- the call's icon, a badge on the ring
local BADGE_AT = 11     -- the badge's centre, right and up from the dot's
local PIN = "LaTaverneZoneCallPin"
local PING_FOR = 6      -- seconds the call opened from chat ([Map]) sends rings out on the map
local PING_WAVE = 1.5   -- seconds a ring takes to spread and fade; two at a time
local PING_WIDE = 4     -- how wide it gets, times the marker's ring

-- The calls: key (sent), text, seconds it lasts by default (the most 1.7.0 takes), its icon,
-- its ring colour on the map. fixed: its marker stays where it was called (the elite's camp, the
-- fire), not on its player's dot; the others follow their player (someone attacked runs).
local KINDS = {
    { key = "HELP", text = L["Help: hard quest / elite"], last = 600, fixed = true,
      icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", color = { 1, 0.82, 0 } },
    { key = "PVP", text = L["Help: under attack (PvP)"], last = 180,
      icon = "Interface\\Icons\\Ability_DualWield", color = { 1, 0.2, 0.2 } },
    { key = "FIRE", text = L["Campfire / buffs"], last = 180, fixed = true,
      icon = "Interface\\Icons\\Spell_Fire_Fire", color = { 1, 0.5, 0.1 } },
    -- (from 1.9.0, and sent only as the compatibility copy of an availability here: never offered)
    { key = "PARTNER", text = L["Looking for a quest partner"], last = 600, legacy = true,
      icon = "Interface\\GossipFrame\\AvailableQuestIcon", color = { 0.35, 0.75, 1 } },
}
-- The calls offered: the quick calls' buttons, in this order.
Calls.QUICK = { KINDS[1], KINDS[2], KINDS[3] }
local byKey = {}
for _, k in ipairs(KINDS) do byKey[k.key] = k end
Calls.KINDS = KINDS

-- How long a call lasts: each kind's own length above, or one of these chosen with a right-click
-- on its button (remembered per kind).
local DURATIONS = { 180, 300, 600, 900, 1800 }
local LONGEST = 1800
Calls.DURATIONS = DURATIONS

-- An optional note with the call (the form's box takes NOTE_LETTERS letters).
local NOTE_LETTERS = 60
Calls.NOTE_LETTERS = NOTE_LETTERS

-- A note as it may be kept and shown: one line, trimmed, no "|" codes (shown as text); nil when
-- empty, not text or too long (more bytes than NOTE_LETTERS letters can take).
local function CleanNote(note)
    if type(note) ~= "string" or #note > NOTE_LETTERS * 4 then return nil end
    -- (a "|" typed in the form's box comes as "||": one, not escaped twice)
    note = strtrim((note:gsub("||", "|"):gsub("%c", " ")))
    if note == "" then return nil end
    return (note:gsub("|", "||"))
end

local function IconText(k)
    return "|T" .. k.icon .. ":0|t"
end
Calls.IconText = IconText
function Calls.Kind(key) return byKey[key] end

-- Mine ----------------------------------------------------------------------------------------

-- My call, kept per character so a /reload doesn't lose it (server time):
-- { kind, zone, id, start, ends }.
local function Store()
    local key = ns.FullName("player")
    ns.db.chars[key] = ns.db.chars[key] or {}
    return ns.db.chars[key]
end

local lastSent = -math.huge -- (GetTime) my call last sent
local endAgain = nil -- { id, tries }: my ended call's CALL_END, sent again (Stop)

function Calls:Mine()
    local c = ns.db and Store().call
    if c and GetServerTime() < c.ends then return c end
    return nil
end

local function Send(c)
    local m, x, y = ns.AllyMap.Here()
    -- (a fixed call: where it was called, each time it's sent again)
    if byKey[c.kind].fixed and c.m then m, x, y = c.m, c.x, c.y end
    local now = GetServerTime()
    -- left and age stay within the kind's own length: 1.7.0 drops a call outside it. Sent again
    -- every RESEND, so a longer call still lasts there (its end pushed back each time). L and A:
    -- the real ones, for the versions that let the length be chosen. They drop an age over LONGEST:
    -- the copy of an availability here (PARTNER) goes on longer than any call, its age stops there.
    local left, age = c.ends - now, now - c.start
    local last = byKey[c.kind].last
    local shortLeft = math.min(left, last)
    local payload = { k = c.kind, z = c.zone, id = c.id, left = shortLeft, age = math.max(0, math.min(age, last - shortLeft)),
        L = left, A = math.max(0, math.min(age, LONGEST)), note = c.note, j = 1 } -- (j: I take CALL_JOIN, CallJoin.lua; not "n" or "g": Comm's own, for the alliance channel)
    if m then payload.p = format("%d %d %d", m, math.floor(x * 10000 + 0.5), math.floor(y * 10000 + 0.5)) end
    -- (a copy for each: the guild channel, and the alliance channel when there is one)
    ns.Comm:Send("CALL", payload, "NORMAL")
    if ns.Alliance:IsActive() then ns.Comm:SendAlly("CALL", CopyTable(payload), "NORMAL") end
    lastSent = GetTime()
end

local listeners = {}
function Calls:OnChange(fn) listeners[#listeners + 1] = fn end
local function Changed()
    for _, fn in ipairs(listeners) do fn() end
end

-- Seconds left before a new call may start (0: now). Saved: a reload doesn't skip the wait.
function Calls:WaitLeft()
    return math.max(0, math.ceil(WAIT - (GetServerTime() - (Store().lastStart or 0))))
end

-- Start a call (a KINDS key) for that long (seconds, one of DURATIONS; nil: the kind's own),
-- with an optional note. Returns ok, or false and why.
function Calls:Start(kindKey, seconds, note)
    local k = byKey[kindKey]
    if not k then return false end
    local last = k.last
    for _, d in ipairs(DURATIONS) do if d == seconds then last = d end end
    if not ns.Guild:InGuild() then return false, L["Zone calls need a guild."] end
    local zone = ns.MyZone()
    if not zone or not ns.AllyMap.Here() then return false, L["You can only call from outside, in a zone."] end
    local wait = self:WaitLeft()
    if wait > 0 then return false, format(L["Wait %d s before a new call."], wait) end
    local now = GetServerTime()
    local s = Store()
    s.callId = ((s.callId or 0) % 100000) + 1
    -- (kept as typed; cleaned where it's shown)
    note = type(note) == "string" and strtrim(note) ~= "" and strtrim(note) or nil
    s.call = { kind = k.key, zone = zone, id = s.callId, start = now, ends = now + last, note = note }
    if k.fixed then s.call.m, s.call.x, s.call.y = ns.AllyMap.Here() end -- (kept: a /reload keeps the place)
    s.lastStart = now
    endAgain = nil -- (the new call replaces the old one on the others' maps)
    Send(s.call)
    ns.Print(format(L["Your zone call is on in %s: %s. Players in this zone are told, and your guild and the allied guilds see it on their map."],
        ns.ZoneName(zone) or "?", k.text))
    Changed()
    Calls.Refresh()
    return true
end

local function SendEnd(id)
    ns.Comm:Send("CALL_END", { id = id }, "NORMAL")
    if ns.Alliance:IsActive() then ns.Comm:SendAlly("CALL_END", { id = id }, "NORMAL") end
end

-- End my call. why: a chat line to say why (nil: none). Its CALL_END goes again at the next two
-- checks, in case the first was lost (a full queue): the others drop an extra one.
function Calls:Stop(why)
    local s = Store()
    local c = s.call
    if not c then return end
    s.call = nil
    SendEnd(c.id)
    endAgain = { id = c.id, tries = 2 }
    if why then ns.Print(why) end
    Changed()
    Calls.Refresh()
end

-- Available here (mine) --------------------------------------------------------------------------

-- The activity type an availability shows on the map: Quests when it takes Quests (any
-- activity does), else the first of the activity types it chose; nil without one.
local function AvailActivity(any, dungeons)
    if any and any.activities then return "QUEST" end
    if not dungeons then return nil end
    for _, d in ipairs(ns.Activities) do
        if dungeons[d.key] then return d.key end
    end
    return nil
end

-- Is that zone (uiMapID) among an availability's zones (a city's or a cave's map read as its
-- zone)?
local function ZoneIn(zones, zone)
    if not zones or not zone then return false end
    if zones[zone] then return true end
    for id in pairs(zones) do
        if ns.ZoneMap(id) == zone then return true end
    end
    return false
end

-- Am I available here: the zone and the activity type (nil: not available, paused in a dungeon,
-- no activity, anywhere, or not in one of its zones).
function Calls:MyHere()
    local P = ns.Players
    if not (P and P:IsActive()) or P:IsPaused() then return nil end
    local a = P.Settings()
    local activity = AvailActivity(a.any, a.dungeons)
    local zone = ns.MyZone()
    if not activity or not zone or not next(a.zones or {}) or not ZoneIn(a.zones, zone) then return nil end
    return zone, activity
end

-- The compatibility copy for 1.9.0: today's quest partner call while I'm available here for
-- Quests and have no call of my own (a call of mine replaces it there: one call per player).
-- { id, zone, start, sent (GetTime) }; nil while not sent.
local copy

local function CheckCopy()
    if ns.demo then return end
    local zone, activity = Calls:MyHere()
    local want = zone and activity == "QUEST" and not Calls:Mine() and ns.Guild:InGuild()
    if copy and (not want or copy.zone ~= zone) then
        SendEnd(copy.id)
        copy = nil
    end
    if not want then return end
    local now = GetServerTime()
    if not copy then
        local st = Store()
        st.callId = ((st.callId or 0) % 100000) + 1
        copy = { kind = "PARTNER", zone = zone, id = st.callId, start = now }
    end
    if not copy.sent or GetTime() - copy.sent >= RESEND then
        -- (ends a while after each send: it lasts while sent again, as long as I'm here)
        copy.ends = now + byKey.PARTNER.last
        local was = lastSent
        Send(copy)
        lastSent = was -- (my own call's resend keeps its own pace)
        copy.sent = GetTime()
    end
end

-- Every CHECK: my call's time up, the zone left, or time to send it again.
local function CheckMine()
    if ns.demo then return end -- (demo mode, Demo.lua: my real call is left alone until the reload)
    local s = ns.db and Store()
    local c = s and s.call
    if endAgain and not c then
        SendEnd(endAgain.id)
        endAgain.tries = endAgain.tries - 1
        if endAgain.tries <= 0 then endAgain = nil end
    end
    if not c then return end
    if GetServerTime() >= c.ends then
        s.call = nil
        ns.Print(L["Your zone call has ended."])
        Changed()
        Calls.Refresh()
        return
    end
    local zone = ns.MyZone()
    if zone ~= c.zone then
        -- (nil: a loading screen or an instance; an instance ends it too, but a loading screen
        -- alone doesn't: looked at again next time)
        if zone == nil and not (IsInInstance and IsInInstance()) then return end
        Calls:Stop(format(L["You left %s: your zone call has ended."], ns.ZoneName(c.zone) or "?"))
        return
    end
    if GetTime() - lastSent >= RESEND then Send(c) end
end

local function CheckMineAndCopy()
    CheckMine()
    CheckCopy()
end

-- The others' ----------------------------------------------------------------------------------

-- [nameKey] = { key, name, scope, guild, tag, kind, zone, id, m, x, y, start, ends, heard }
-- (start, ends, heard: GetTime)
local live = {}

local function Between(v, lo, hi)
    return type(v) == "number" and v == v and v >= lo and v <= hi
end

local function ReadPlace(p)
    if type(p) ~= "string" or #p > 32 then return nil end
    local m, x, y = p:match("^(%d+) (%d+) (%d+)$")
    if not m then return nil end
    m, x, y = tonumber(m), tonumber(x) / 10000, tonumber(y) / 10000
    if not Between(x, 0, 1) or not Between(y, 0, 1) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, m)
    if not ok or not info then return nil end
    return m, x, y
end

local function CallLink(key)
    return "|Haddon:LaTaverne:call:" .. key .. "|h|cff71d5ff[" .. L["Map"] .. "]|r|h"
end

-- Returns whether it was told (not quiet, in that zone): if not, the call's next send tells it.
local function Notice(e)
    if ns.db.zoneCalls == false or ns.Quiet() then return false end
    if e.zone ~= ns.MyZone() then return false end
    local k = byKey[e.kind]
    local who = e.name .. (e.tag and (" [" .. e.tag .. "]") or "")
    ns.Print(format(L["Zone call in %s: %s %s by %s"], ns.ZoneLabel(e.zone) or "?", IconText(k), k.text, who)
        .. (e.note and (": \"" .. e.note .. "\"") or "") .. " " .. CallLink(e.key)
        .. " |Haddon:LaTaverne:calljoin:" .. e.key .. "|h|cff71d5ff[" .. L["Join"] .. "]|r|h")
    ns.Sound("group")
    return true
end

local function OnCall(sender, p, isSelf, scope)
    if isSelf or type(sender) ~= "string" or type(p) ~= "table" then return end
    if ns.IsIgnored(sender) then return end
    local k = byKey[p.k]
    if not k or not Between(p.left, 1, k.last) or not Between(p.age, 0, k.last) then return end
    -- (a length chosen on the form: the real time left and age)
    local left, age = p.left, p.age
    if p.L ~= nil or p.A ~= nil then
        if not Between(p.L, 1, LONGEST) or not Between(p.A, 0, LONGEST) then return end
        left, age = p.L, p.A
    end
    if not Between(p.id, 1, 100000) or not Between(p.z, 1, 1000000) or not ns.ZoneName(p.z) then return end
    local key = ns.NameKey(sender)
    local old = live[key]
    local now = GetTime()
    local m, x, y = ReadPlace(p.p)
    local e = {
        key = key, name = sender, scope = scope,
        guild = scope == "ally" and type(p.g) == "string" and p.g:gsub("|", "||") or nil,
        tag = scope == "ally" and (ns.Alliance:GetTag(p.g) or "?") or nil,
        kind = k.key, zone = p.z, id = p.id, m = m, x = x, y = y, note = CleanNote(p.note), join = p.j == 1,
        start = now - age, ends = now + left, heard = now,
    }
    live[key] = e
    -- (the same call sent again: no second notice, once told. A quest partner call: told at the
    -- next check, once its player's availability is known: the copy of an availability here is
    -- told as that, CheckHere)
    if old and old.id == e.id and old.kind == e.kind and old.told then
        e.told = true
    elseif e.kind == "PARTNER" then
        e.told = false
    else
        e.told = Notice(e)
    end
    Calls.Refresh()
end

local function OnCallEnd(sender, p, isSelf)
    if isSelf or type(sender) ~= "string" or type(p) ~= "table" then return end
    local key = ns.NameKey(sender)
    local e = live[key]
    if e and e.id == p.id then
        live[key] = nil
        Calls.Refresh()
    end
end

when.On("CALL", function(sender, p, isSelf) OnCall(sender, p, isSelf, "guild") end)
when.OnAlly("CALL", function(sender, p, isSelf) OnCall(sender, p, isSelf, "ally") end)
when.On("CALL_END", OnCallEnd)
when.OnAlly("CALL_END", OnCallEnd)

local function Prune()
    local now, gone = GetTime(), false
    for key, e in pairs(live) do
        if e.demo then
            -- (demo mode: as old and as long to go as when it started, for screenshots any time)
            e.start, e.ends, e.heard = now - e.age, now + e.left, now
        elseif now >= e.ends or now - e.heard > GRACE then
            live[key] = nil
            gone = true
        end
    end
    if gone then Calls.Refresh() end
end

-- Available here (the others') -----------------------------------------------------------------

local HERE_COLOR = { 0.35, 0.75, 1 }

-- An activity type's icon file.
local function ActivityFile(key)
    local d = ns.DungeonByKey(key)
    return d and d.icon or byKey.PARTNER.icon
end

-- The availabilities here: { key, name, scope, tag, avail, activity, zone, m, x, y, here = true }.
-- Where its player is: their map dot; without one, their quest partner call's place (the copy
-- sent for 1.9.0 says it too).
local function HereList()
    local out = {}
    local P = ns.Players
    if not P then return out end
    for _, a in ipairs(P:GetAvailable()) do
        local activity = a.zones and next(a.zones) and AvailActivity(P.AnyOf(a), a.dungeons)
        if activity then
            local m, x, y = ns.AllyMap and ns.AllyMap:Where(a.name)
            local zone = m and ns.ZoneMap(m)
            if not ZoneIn(a.zones, zone) then
                local c = live[a.key]
                m, x, y, zone = nil, nil, nil, nil
                if c and c.kind == "PARTNER" and ZoneIn(a.zones, c.zone) then m, x, y, zone = c.m, c.x, c.y, c.zone end
            end
            if zone then
                out[#out + 1] = { key = "avail:" .. a.key, name = a.name, scope = a.scope, tag = a.tag, avail = a,
                    activity = activity, zone = zone, m = m, x = x, y = y, here = true }
            end
        end
    end
    return out
end

-- A quest partner call that is the copy of its player's availability here (shown as that).
local function IsCopy(e)
    if e.kind ~= "PARTNER" then return false end
    local a = ns.Players and ns.Players:GetEntry(e.name)
    return a ~= nil and a.zones ~= nil and AvailActivity(ns.Players.AnyOf(a), a.dungeons) ~= nil and ZoneIn(a.zones, e.zone)
end

Calls.IsCopy = IsCopy

local function WhisperLink(name)
    return "|Haddon:LaTaverne:whisper:" .. name .. "|h|cff71d5ff[" .. L["Whisper"] .. "]|r|h"
end

-- The zone each availability here was told in ([key] = uiMapID): told once while its player
-- stays; forgotten when they leave it, so their coming back tells it again.
local toldHere = {}

-- Every CHECK: the chat line of an availability here (players in its zone), and of the quest
-- partner calls that aren't a copy (1.9.0's own: as a call).
local function CheckHere()
    local seen = {}
    for _, e in ipairs(HereList()) do
        seen[e.key] = true
        if toldHere[e.key] ~= e.zone and ns.Groups.IsMyZone(e.zone) and ns.db.zoneCalls ~= false and not ns.Quiet() then
            toldHere[e.key] = e.zone
            local who = e.name .. (e.tag and (" [" .. e.tag .. "]") or "")
            ns.Print(format(L["%s is available for %s here."], who, ns.ActivityIcon(e.activity) .. " " .. ns.ActivityName(e.activity))
                .. " " .. WhisperLink(e.name))
            ns.Sound("group")
        end
    end
    for key in pairs(toldHere) do
        if not seen[key] then toldHere[key] = nil end
    end
    for _, e in pairs(live) do
        if e.kind == "PARTNER" and not e.told and not e.demo then
            if IsCopy(e) then e.told = true else e.told = Notice(e) end
        end
    end
end

-- Demo mode (Demo.lua): these made-up calls instead of everyone's, for the session (nothing real
-- comes in meanwhile: Comm drops it), and the chat line of the first one. Each entry: key, name,
-- scope, guild, tag, kind, zone, id, m, x, y, and age, left (seconds).
function Calls:DemoCalls(list)
    wipe(live)
    local now = GetTime()
    for _, e in ipairs(list) do
        e.demo = true
        e.start, e.ends, e.heard = now - e.age, now + e.left, now
        live[e.key] = e
    end
    if list[1] then Notice(list[1]) end
    Calls.Refresh()
end

-- The calls to show: the others' (my map's show switches) and mine, then the availabilities here
-- (a player's call of their own shows over theirs: one pin per player).
local function Shown()
    local out = {}
    local s = ns.db.allyMap
    local function Wanted(e) return (e.scope == "guild" and s.showGuild) or (e.scope == "ally" and s.showAllies) end
    local called = {}
    for key, e in pairs(live) do
        if Wanted(e) and not IsCopy(e) then
            out[#out + 1] = e
            called[key] = true
        end
    end
    local c = Calls:Mine()
    local m, x, y = ns.AllyMap.Here()
    if c then
        local now, server = GetTime(), GetServerTime()
        local fixed = byKey[c.kind].fixed and c.m
        out[#out + 1] = { key = "me", name = ns.FullName("player"), mine = true, kind = c.kind, zone = c.zone,
            note = CleanNote(c.note),
            m = fixed and c.m or m, x = fixed and c.x or x, y = fixed and c.y or y,
            start = now - (server - c.start), ends = now + (c.ends - server) }
    else
        local zone, activity = Calls:MyHere()
        if zone then
            out[#out + 1] = { key = "me", name = ns.FullName("player"), mine = true, here = true, activity = activity,
                zone = zone, m = m, x = x, y = y }
        end
    end
    for _, e in ipairs(HereList()) do
        if Wanted(e) and not called[e.avail.key] then out[#out + 1] = e end
    end
    return out
end

-- The map -------------------------------------------------------------------------------------

local function Ago(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds < 60 then return L["just now"] end
    return format(L["%d min ago"], math.floor(seconds / 60))
end

local function ClassColor(class)
    local c = class and ((C_ClassColor and C_ClassColor.GetClassColor(class)) or (RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]))
    if c then return c.r, c.g, c.b end
    return 1, 1, 1
end

local function ShowTooltip(pin)
    local e = pin.entry
    if not e then return end
    local k = byKey[e.kind]
    local _, _, _, class = ns.AllyMap:Where(e.name)
    if e.here then
        -- An availability here: who, what and where, their note, how to reach them.
        local a = e.avail or {}
        if e.mine then _, class = UnitClass("player") end
        class = class or a.class
        GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
        GameTooltip:AddLine(e.mine and L["You"] or e.name, ClassColor(class))
        GameTooltip:AddLine(ns.ActivityIcon(e.activity) .. " " .. format(L["Available here: %s – %s"],
            ns.ActivityName(e.activity), ns.ZoneName(e.zone) or "?"), HERE_COLOR[1], HERE_COLOR[2], HERE_COLOR[3])
        if e.scope == "ally" then GameTooltip:AddLine("[" .. (e.tag or "?") .. "]", 0.56, 0.72, 0.91) end
        local note = a.note and strtrim(a.note) ~= "" and a.note
        if note then GameTooltip:AddLine("\194\171 " .. note .. " \194\187", 0.8, 0.8, 0.8, true) end
        GameTooltip:AddLine(e.mine and L["Click: open the Group finder."] or L["Click: whisper them."], 0.6, 0.6, 0.6)
        GameTooltip:Show()
        return
    end
    if not class and e.scope == "guild" then
        local member = ns.Guild:GetMember(e.name)
        class = member and member.class
    end
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    GameTooltip:AddLine(e.mine and L["Your zone call"] or e.name, ClassColor(class))
    GameTooltip:AddLine(IconText(k) .. " " .. k.text, k.color[1], k.color[2], k.color[3])
    if e.note then GameTooltip:AddLine("\"" .. e.note .. "\"", 1, 1, 1, true) end
    if e.scope == "ally" then
        GameTooltip:AddLine((e.tag and ("[" .. e.tag .. "] ") or "") .. (e.guild or ""), 0.56, 0.72, 0.91)
    end
    GameTooltip:AddLine(ns.ZoneLabel(e.zone) or "?", 1, 1, 1)
    local now = GetTime()
    GameTooltip:AddLine(format(L["Called %s, ends in %d min"], Ago(now - e.start), math.max(1, math.ceil((e.ends - now) / 60))),
        0.8, 0.8, 0.8)
    if k.fixed and e.m then GameTooltip:AddLine(L["Where it was called: they may have moved since."], 0.8, 0.8, 0.8, true) end
    if e.mine then
        GameTooltip:AddLine(L["Click: open the Group finder."], 0.6, 0.6, 0.6)
    else
        GameTooltip:AddLine(L["Click: whisper them."], 0.6, 0.6, 0.6)
        if ns.CallJoin:State(e) then GameTooltip:AddLine(L["Shift-click: ask to join them."], 0.6, 0.6, 0.6) end
    end
    GameTooltip:Show()
end

local PinMixin = {}

-- The call opened from its chat link: rings in its colour spread from its marker for a few
-- seconds, to tell it from the others. Hovering it stops them (found).
local ping = CreateFrame("Frame")
ping:Hide()
local function StopPing()
    ping.key = nil
    ping:Hide()
end

function PinMixin:OnLoad()
    if self.icon then return end
    if self.UseFrameLevelType then self:UseFrameLevelType("PIN_FRAME_LEVEL_GOSSIP") end -- (over the dots)
    if self.SetScalingLimits then self:SetScalingLimits(1, 1.0, 1.2) end
    -- A hollow ring around the player's dot (the dot, or an icon over it, stays seen in the
    -- middle) and the call's icon as a badge on its top right corner.
    self:SetSize(RING, RING)
    self.ring = self:CreateTexture(nil, "BORDER")
    self.ring:SetPoint("CENTER")
    self.ring:SetSize(RING, RING)
    self.ring:SetTexture("Interface\\AddOns\\LaTaverne\\media\\call_ring")
    self.waves = {}
    for i = 1, 2 do
        local wave = self:CreateTexture(nil, "BACKGROUND")
        wave:SetPoint("CENTER")
        wave:SetTexture("Interface\\AddOns\\LaTaverne\\media\\call_ring")
        wave:SetBlendMode("ADD")
        wave:Hide()
        self.waves[i] = wave
    end
    self.badge = self:CreateTexture(nil, "ARTWORK", nil, -2)
    self.badge:SetPoint("CENTER", BADGE_AT, BADGE_AT)
    self.badge:SetSize(ICON, ICON)
    local atlas = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo("WhiteCircle-RaidBlips")
    if atlas then self.badge:SetAtlas("WhiteCircle-RaidBlips") else self.badge:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    self.back = self:CreateTexture(nil, "ARTWORK", nil, -1)
    self.back:SetPoint("CENTER", self.badge)
    self.back:SetSize(ICON - 3, ICON - 3)
    self.back:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask")
    self.back:SetVertexColor(0, 0, 0, 0.85)
    self.icon = self:CreateTexture(nil, "ARTWORK")
    self.icon:SetPoint("CENTER", self.badge)
    self.icon:SetSize(ICON - 4, ICON - 4)
    local mask = self:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(self.icon)
    self.icon:AddMaskTexture(mask)
    local out = BADGE_AT + ICON / 2 - RING / 2 -- (the badge sticks out of the ring: hovered too)
    self:SetHitRectInsets(0, -out, -out, 0)
    self:EnableMouse(true) -- (a click whispers: OnMouseClickAction)
end

-- As AllyMap's dots: the game's own only outside a fight (it's blocked for addons in one).
function PinMixin:SetPassThroughButtons(...)
    if InCombatLockdown() then return end
    local widget = getmetatable(self)
    local original = widget and type(widget.__index) == "table" and widget.__index.SetPassThroughButtons
    if original then original(self, ...) end
end

function PinMixin:OnMouseEnter()
    ShowTooltip(self)
    if self.entry and self.entry.key == ping.key then
        self:Waves(nil)
        StopPing()
    end
end
function PinMixin:OnMouseLeave() GameTooltip:Hide() end

function PinMixin:OnMouseClickAction(button)
    local e = self.entry
    if button ~= "LeftButton" or not e then return end
    if e.mine then
        Calls:OpenPage()
    elseif not e.here and IsShiftKeyDown() then
        ns.CallJoin:Ask(e)
    else
        ns.Recruit.Whisper(e.name)
    end
end

function PinMixin:OnAcquired(entry, x, y)
    self:Set(entry)
    self:SetPosition(x, y)
end

function PinMixin:Set(entry)
    self.entry = entry
    local k = byKey[entry.kind]
    local icon, color
    if entry.here then icon, color = ActivityFile(entry.activity), HERE_COLOR else icon, color = k.icon, k.color end
    self.icon:SetTexture(icon)
    self.ring:SetVertexColor(color[1], color[2], color[3])
    self.badge:SetVertexColor(color[1], color[2], color[3])
    for _, wave in ipairs(self.waves) do wave:SetVertexColor(color[1], color[2], color[3]) end
end

function PinMixin:OnReleased()
    self.entry = nil
    self:Waves(nil)
end

-- The rings, seconds after they started (nil: none).
function PinMixin:Waves(seconds)
    for i, wave in ipairs(self.waves or {}) do
        local t = seconds and seconds - (i - 1) * PING_WAVE / 2
        -- (no new ring that wouldn't have the time to fade)
        local on = t and t >= 0 and t - t % PING_WAVE + PING_WAVE <= PING_FOR
        wave:SetShown(on and true or false)
        if on then
            local part = t % PING_WAVE / PING_WAVE
            local size = RING * (1 + (PING_WIDE - 1) * part)
            wave:SetSize(size, size)
            wave:SetAlpha(1 - part)
        end
    end
end

local provider = CreateFromMixins(MapCanvasDataProviderMixin)
local registered = false

-- Where a call shows on the map shown: over its player's dot while it's fresh, else where the
-- call was made.
local function Place(e, shown)
    local m, x, y
    local k = e.kind and byKey[e.kind]
    if k and k.fixed and e.m and not e.here then
        -- (a fixed call: its own place; its player's dot shows where they are now)
        m, x, y = e.m, e.x, e.y
    elseif e.mine then
        m, x, y = ns.AllyMap.Here()
    else
        m, x, y = ns.AllyMap:Where(e.name)
    end
    if not m then m, x, y = e.m, e.x, e.y end
    if not m then return nil end
    return ns.AllyMap.PinPosition({ m = m, x = x, y = y }, shown)
end

function provider:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(PIN)
end

-- Pins moved, added or taken off (not all redrawn: the tooltip under the mouse stays).
function provider:RefreshAllData()
    local map = self:GetMap()
    local shown = map and map:GetMapID()
    if not shown then return end
    local want = {}
    for _, e in ipairs(Shown()) do
        local x, y = Place(e, shown)
        if x then want[e.key] = { e = e, x = x, y = y } end
    end
    local remove = {}
    for p in map:EnumeratePinsByTemplate(PIN) do
        local w = p.entry and want[p.entry.key]
        if w then
            p:Set(w.e)
            p:SetPosition(w.x, w.y)
            want[w.e.key] = nil
            if GameTooltip:GetOwner() == p then ShowTooltip(p) end
        else
            remove[#remove + 1] = p
        end
    end
    for _, p in ipairs(remove) do map:RemovePin(p) end
    for _, w in pairs(want) do ns.AllyMap.Lift(map:AcquirePin(PIN, w.e, w.x, w.y), 1) end
end

ping:SetScript("OnUpdate", function(self)
    local seconds = GetTime() - self.start
    local over = seconds >= PING_FOR
    local map = registered and provider:GetMap()
    if map then
        for p in map:EnumeratePinsByTemplate(PIN) do
            local mine = p.entry and p.entry.key == self.key
            p:Waves(mine and not over and seconds or nil)
        end
    end
    if over then StopPing() end
end)

local function MapShown()
    return registered and WorldMapFrame and WorldMapFrame:IsShown()
end

function Calls.Refresh()
    if MapShown() then provider:RefreshAllData() end
    if ns.ZonePage then ns.ZonePage.Refresh() end -- (its list: who's here, the calls)
end

local function Register()
    if registered or not (WorldMapFrame and WorldMapFrame.AddDataProvider and WorldMapFrame.pinPools and MapCanvasPinMixin) then return end
    -- (made in code, as AllyMap's dots)
    local pool = CreateUnsecuredRegionPoolInstance and CreateUnsecuredRegionPoolInstance(PIN) or CreateFramePool("FRAME")
    pool.parent = WorldMapFrame:GetCanvas()
    pool.createFunc = function()
        local frame = CreateFrame("Frame", nil, WorldMapFrame:GetCanvas())
        frame:SetSize(1, 1)
        local pin = Mixin(frame, MapCanvasPinMixin, PinMixin)
        pin:OnLoad()
        return pin
    end
    pool.resetFunc = function(_, pin)
        pin:Hide()
        pin:ClearAllPoints()
        pin:OnReleased()
        pin.pinTemplate = nil
        pin.owningMap = nil
    end
    pool.creationFunc, pool.resetterFunc = pool.createFunc, pool.resetFunc
    WorldMapFrame.pinPools[PIN] = pool
    WorldMapFrame:AddDataProvider(provider)
    registered = true
end

-- [Map] in a notice: the world map, on that call's zone. Not in a fight, nor with the gamepad UI
-- (La Taverne doesn't open the game's windows then).
function Calls:ShowOnMap(key)
    local e = live[key]
    if not e then
        ns.Print(L["That zone call has ended."])
        return
    end
    if InCombatLockdown() or ns.GamepadUI() or not OpenWorldMap then
        ns.Print(format(L["Open your map: %s's call is in %s."], e.name, ns.ZoneName(e.zone) or "?"))
        return
    end
    OpenWorldMap(e.zone)
    Calls.Refresh()
    ping.key, ping.start = key, GetTime()
    ping:Show()
end

-- The Zone tab (ZonePage.lua) ------------------------------------------------------------------

-- The others' calls in that zone (uiMapID), fresh: { name, scope, tag, guild, kind, start, ends }.
function Calls:InZone(zone)
    local out = {}
    if not zone then return out end
    local now = GetTime()
    for _, e in pairs(live) do
        if e.zone == zone and now < e.ends then out[#out + 1] = e end -- (ended: Prune drops it soon)
    end
    return out
end

-- That player's call (their name key), or nil: none, or ended.
function Calls:Of(key)
    local e = live[key]
    return e and GetTime() < e.ends and not IsCopy(e) and e or nil
end

-- Every call on now (not mine): the Group finder's Calls elsewhere.
function Calls:All()
    local out = {}
    local now = GetTime()
    for _, e in pairs(live) do
        if now < e.ends then out[#out + 1] = e end
    end
    return out
end

-- My call as a list row's (ZonePage.lua): { kind, note, start (GetTime), mine }; nil without one.
function Calls:MineEntry()
    local c = self:Mine()
    if not c then return nil end
    return { kind = c.kind, note = CleanNote(c.note), start = GetTime() - (GetServerTime() - c.start), mine = true }
end
Calls.CleanNote = CleanNote

-- "5 min ago" for a call (its start: GetTime).
function Calls.AgoText(e)
    return Ago(GetTime() - e.start)
end

-- Whether a call can be made here: ok, or false and why.
function Calls:CanCall()
    if not ns.Guild:InGuild() then return false, L["Zone calls need a guild."] end
    if IsInInstance and IsInInstance() then
        return false, L["Zone calls are for outside: not in a dungeon, raid or battleground."]
    end
    if not ns.MyZone() or not ns.AllyMap.Here() then return false, L["You can only call from outside, in a zone."] end
    return true
end

-- The length of a quick call: the one last chosen for its kind (right-click), else its own.
function Calls:QuickLength(kindKey)
    local chosen = ns.db.callLengths and ns.db.callLengths[kindKey]
    for _, d in ipairs(DURATIONS) do if d == chosen then return d end end
    local k = byKey[kindKey]
    return k and k.last or 600
end

-- A quick call's button (Group finder, minimap menu, /taverne call help): that call now, for
-- seconds (nil: QuickLength; a length given is remembered for that kind). The same call again,
-- with no length given: it stops. Why it can't be done goes to the chat.
function Calls:Quick(kindKey, seconds)
    local k = byKey[kindKey]
    if not k or k.legacy then return end
    if ns.demo then
        ns.Print(L["Demo mode: the buttons do nothing."])
        return
    end
    local c = self:Mine()
    if c and c.kind == kindKey and not seconds then
        self:Stop(L["Your zone call is cancelled."])
        return
    end
    if seconds then
        ns.db.callLengths = ns.db.callLengths or {}
        ns.db.callLengths[kindKey] = seconds
    end
    local ok, why = self:CanCall()
    if ok then ok, why = self:Start(kindKey, seconds or self:QuickLength(kindKey)) end
    if not ok and why then ns.Print(why) end
end

-- Why a quick call can't be made now (nil: it can): no guild, not outside in a zone, the wait
-- between two calls.
function Calls:QuickBlocked()
    local ok, why = self:CanCall()
    if not ok then return why end
    local wait = self:WaitLeft()
    if wait > 0 then return format(L["Wait %d s before a new call."], wait) end
    return nil
end

-- The lynx tab's Group finder entry and a click on my own pin: the Group finder (the calls of
-- my zone on top).
function Calls:OpenPage()
    if not ns.Guild:InGuild() then
        ns.Print(L["Zone calls need a guild."])
        return
    end
    ns.UI:ShowZone()
end

function Calls:OnLogin()
    Register()
    if not registered then
        ns.On("ADDON_LOADED", function(name)
            if name == "Blizzard_WorldMap" then Register() end
        end)
    end
    -- After a /reload: my call goes out again at once (still mine, same zone: CheckMine).
    if Calls:Mine() then lastSent = -math.huge else Store().call = nil end
    C_Timer.NewTicker(CHECK, function()
        CheckMineAndCopy()
        Prune()
        CheckHere()
    end)
    -- The calls move with their players' dots, while the map is open.
    C_Timer.NewTicker(2, Calls.Refresh)
    ns.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, CheckMineAndCopy) end)
    -- (my availability started, changed or stopped: its copy for 1.9.0 follows at once)
    if ns.Players then ns.Players:OnChange(function() C_Timer.After(0.5, CheckCopy) end) end
end

-- /taverne call: the Group finder; /taverne call help|pvp|fire: that call (the same one again
-- stops it); /taverne call cancel: end mine.
local SLASH_KINDS = { help = "HELP", pvp = "PVP", fire = "FIRE" }
ns.commands.call = function(arg)
    arg = strtrim(arg or ""):lower()
    if arg == "cancel" then
        if Calls:Mine() then Calls:Stop(L["Your zone call is cancelled."]) else ns.Print(L["You have no zone call on."]) end
        return
    end
    if SLASH_KINDS[arg] then
        Calls:Quick(SLASH_KINDS[arg])
        return
    end
    Calls:OpenPage()
end
