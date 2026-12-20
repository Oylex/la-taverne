-- Zone calls: a quick call tied to where I stand, with no group behind it (help with a hard quest
-- or an elite, someone attacking me, a campfire with buffs, a quest partner).
--
-- Preset calls only, no free text: quick, each player reads them in their own language, nothing
-- to moderate. One call per player: a new one replaces mine. It ends when its time is up (each
-- kind its own), when I cancel it, or when I leave the zone. A short wait between two calls.
-- Sent to my guild (guild channel) and the allied guilds (alliance channel), as CALL, and again
-- every RESEND while it's on (where I stand now), so someone who logs in or reloads sees it;
-- CALL_END when it ends. Older versions drop both quietly (Comm.lua, no handler).
-- Shown on the world map only: an icon per kind over the player's dot (or alone at the call's
-- place when they don't share their position), the call and how long ago in its tooltip, a click
-- whispers them. Players in that zone also get one chat line (Options, Alerts: on by default),
-- with the new group alert's sound (its "With a sound" box). Never guild-wide in chat.
-- Made on the Zone tab (ZonePage.lua): who's in my zone, the calls there, and my call's form.
-- The map (a round button in its corner, the lynx tab's menu) and the minimap button's menu open
-- the tab; the key binding (also set in Options) and /taverne call open its form straight away,
-- or only say why in chat inside a dungeon, raid or battleground.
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

-- The calls: key (sent), text, seconds it lasts by default (the most 1.7.0 takes), its icon,
-- its ring colour on the map.
local KINDS = {
    { key = "HELP", text = L["Help: hard quest / elite"], last = 600,
      icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", color = { 1, 0.82, 0 } },
    { key = "PVP", text = L["Help: under attack (PvP)"], last = 180,
      icon = "Interface\\Icons\\Ability_DualWield", color = { 1, 0.2, 0.2 } },
    { key = "FIRE", text = L["Campfire / buffs"], last = 180,
      icon = "Interface\\Icons\\Spell_Fire_Fire", color = { 1, 0.5, 0.1 } },
    { key = "PARTNER", text = L["Looking for a quest partner"], last = 600,
      icon = "Interface\\GossipFrame\\AvailableQuestIcon", color = { 0.35, 0.75, 1 } },
}
local byKey = {}
for _, k in ipairs(KINDS) do byKey[k.key] = k end
Calls.KINDS = KINDS

-- How long a call lasts: chosen on the Zone tab's form (each kind's own length above by default).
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
    local now = GetServerTime()
    -- left and age stay within the kind's own length: 1.7.0 drops a call outside it. Sent again
    -- every RESEND, so a longer call still lasts there (its end pushed back each time). L and A:
    -- the real ones, for the versions that let the length be chosen.
    local left, age = c.ends - now, now - c.start
    local last = byKey[c.kind].last
    local shortLeft = math.min(left, last)
    local payload = { k = c.kind, z = c.zone, id = c.id, left = shortLeft, age = math.max(0, math.min(age, last - shortLeft)),
        L = left, A = age, note = c.note } -- (not "n" or "g": Comm's own, for the alliance channel)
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
        .. (e.note and (": \"" .. e.note .. "\"") or "") .. " " .. CallLink(e.key))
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
        kind = k.key, zone = p.z, id = p.id, m = m, x = x, y = y, note = CleanNote(p.note),
        start = now - age, ends = now + left, heard = now,
    }
    live[key] = e
    -- (the same call sent again: no second notice, once told)
    if old and old.id == e.id and old.kind == e.kind and old.told then
        e.told = true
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

-- The calls to show: the others' (my map's show switches) and mine.
local function Shown()
    local out = {}
    local s = ns.db.allyMap
    for _, e in pairs(live) do
        if (e.scope == "guild" and s.showGuild) or (e.scope == "ally" and s.showAllies) then out[#out + 1] = e end
    end
    local c = Calls:Mine()
    if c then
        local m, x, y = ns.AllyMap.Here()
        local now, server = GetTime(), GetServerTime()
        out[#out + 1] = { key = "me", name = ns.FullName("player"), mine = true, kind = c.kind, zone = c.zone,
            note = CleanNote(c.note),
            m = m, x = x, y = y, start = now - (server - c.start), ends = now + (c.ends - server) }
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
    if e.mine then
        GameTooltip:AddLine(L["Click: change or cancel it."], 0.6, 0.6, 0.6)
    else
        GameTooltip:AddLine(L["Click: whisper them."], 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

local PinMixin = {}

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

function PinMixin:OnMouseEnter() ShowTooltip(self) end
function PinMixin:OnMouseLeave() GameTooltip:Hide() end

function PinMixin:OnMouseClickAction(button)
    local e = self.entry
    if button ~= "LeftButton" or not e then return end
    if e.mine then Calls:OpenForm() else ns.Recruit.Whisper(e.name) end
end

function PinMixin:OnAcquired(entry, x, y)
    self:Set(entry)
    self:SetPosition(x, y)
end

function PinMixin:Set(entry)
    self.entry = entry
    local k = byKey[entry.kind]
    self.icon:SetTexture(k.icon)
    self.ring:SetVertexColor(k.color[1], k.color[2], k.color[3])
    self.badge:SetVertexColor(k.color[1], k.color[2], k.color[3])
end

function PinMixin:OnReleased()
    self.entry = nil
end

local provider = CreateFromMixins(MapCanvasDataProviderMixin)
local registered = false

-- Where a call shows on the map shown: over its player's dot while it's fresh, else where the
-- call was made.
local function Place(e, shown)
    local m, x, y
    if e.mine then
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

-- The key binding and /taverne call: the Zone tab's call form. Inside a dungeon, a raid or a
-- battleground (or wherever a call can't be made), only a chat line: a key pressed mid-pull
-- doesn't open the window.
function Calls:OpenForm()
    local ok, why = self:CanCall()
    if not ok then
        ns.Print(why)
        return
    end
    ns.UI:ShowZone(true)
end

-- The map's button, its lynx tab and the minimap menu: the Zone tab's list.
function Calls:OpenPage()
    if not ns.Guild:InGuild() then
        ns.Print(L["Zone calls need a guild."])
        return
    end
    ns.UI:ShowZone(false)
end

BINDING_NAME_LATAVERNE_CALL = L["Zone call"]
function LaTaverne_ZoneCall()
    -- (again on the form: closes the window, as the key that opened it)
    if ns.UI:IsZoneFormShown() then ns.UI:Toggle() else Calls:OpenForm() end
end

-- A round button in the map's bottom left corner (left of Flash my group, AllyMap.lua), as that
-- one: in a guild.
local mapButton
local BUTTON = 31

function Calls:UpdateMapButton()
    if mapButton then mapButton:SetShown(ns.Guild:InGuild() and true or false) end
    -- (Flash my group's place follows: right of this button, or in the corner)
    if ns.AllyMap and ns.AllyMap.UpdateFlashButton then ns.AllyMap:UpdateFlashButton() end
end

local function MakeMapButton()
    local map = WorldMapFrame
    local sc = map and map.ScrollContainer
    if mapButton or not sc then return end
    local b = CreateFrame("Button", nil, map)
    b:SetSize(BUTTON, BUTTON)
    b:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 10, 10)
    b:SetFrameLevel(math.min(sc:GetFrameLevel() + 9300, 9950))
    b.background = b:CreateTexture(nil, "BACKGROUND")
    b.background:SetSize(24, 24)
    b.background:SetPoint("CENTER")
    b.background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture("Interface\\Icons\\Ability_Warrior_BattleShout")
    local mask = b:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b.icon)
    b.icon:AddMaskTexture(mask)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetSize(50, 50)
    b.border:SetPoint("TOPLEFT")
    b.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    b:SetScript("OnMouseDown", function(self) self.icon:SetVertexColor(0.75, 0.75, 0.75) end)
    b:SetScript("OnMouseUp", function(self) self.icon:SetVertexColor(1, 1, 1) end)
    -- (a second click closes the list it opened)
    b:SetScript("OnClick", function()
        if ns.UI:IsZoneListShown() then ns.UI:Toggle() else Calls:OpenPage() end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(L["Zone call"])
        GameTooltip:AddLine(L["Ask for help where you are: players in this zone are told, and the call shows on the map."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    mapButton = b
    map:HookScript("OnShow", function() Calls:UpdateMapButton() end)
    Calls:UpdateMapButton()
end

function Calls:OnLogin()
    Register()
    MakeMapButton()
    if not registered or not mapButton then
        ns.On("ADDON_LOADED", function(name)
            if name == "Blizzard_WorldMap" then
                Register()
                MakeMapButton()
            end
        end)
    end
    -- After a /reload: my call goes out again at once (still mine, same zone: CheckMine).
    if Calls:Mine() then lastSent = -math.huge else Store().call = nil end
    C_Timer.NewTicker(CHECK, function()
        CheckMine()
        Prune()
    end)
    -- The calls move with their players' dots, while the map is open.
    C_Timer.NewTicker(2, Calls.Refresh)
    ns.On("ZONE_CHANGED_NEW_AREA", function() C_Timer.After(1, CheckMine) end)
    ns.On("PLAYER_GUILD_UPDATE", function() Calls:UpdateMapButton() end) -- (joined or left a guild)
end

-- /taverne call: the Zone tab's form; /taverne call cancel: end mine.
ns.commands.call = function(arg)
    if strtrim(arg or ""):lower() == "cancel" then
        if Calls:Mine() then Calls:Stop(L["Your zone call is cancelled."]) else ns.Print(L["You have no zone call on."]) end
        return
    end
    Calls:OpenForm()
end
