-- Presence: who in my guild runs La Taverne (core: the relay, the alliance's checks and the
-- modules all ask). Any guild message from a player counts (Comm.lua calls NoteAddon). The
-- Alliance page asks ("WHO"); clients answer ("HERE") after a short random delay. My guildmates'
-- hellos on the alliance channel (HI, Vouch.lua) say more: away, and the fields modules add
-- (ns.AddFields: the relay's rl, cap, rp, tr, tw).
--
-- Messages:
--   WHO        anyone -> guild who runs La Taverne? (Alliance page open)
--   HERE       player -> guild me, with class and level (and the fields modules add)
local ADDON, ns = ...
ns.PerfMark("Presence")
local Presence = ns.NewModule("Presence")

local PRESENCE_AGE = 20 * 60 -- "has La Taverne": heard from in the last 20 minutes
local WHO_WAIT = 20           -- after asking who's there: online members who didn't answer
local WHO_EVERY = 60          -- nobody asks again this soon after a question (anyone's)
local WHO_SPREAD_MIN, WHO_SPREAD_MAX = 1, 10 -- answers come this many seconds after a question
local HELLO_ROUND = 300       -- every guildmate running La Taverne says hello within this (4-4.5 min)
Presence.AGE = PRESENCE_AGE

local present = {} -- others running La Taverne: [key] = { name, class, level, seen, hello }
local callbacks = {}

function Presence:OnChange(fn) callbacks[#callbacks + 1] = fn end
local function Changed()
    for _, fn in ipairs(callbacks) do fn() end
end

-- Guild members seen with La Taverne, saved so the Alliance page lists them while they're
-- offline too. Per guild of mine (test guilds apart): [nameKey] = { name, class, level, seen }
-- (and the hello fields modules keep: the relay's rl, cap).
local function Memory() return ns.SeenMemory("guildSeen") end

-- Any guild message from a player: they run La Taverne.
function Presence:NoteAddon(name, class, level)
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

-- What I know of this player running La Taverne (heard this session), or nil:
-- { name, class, level, seen (server time), hello }.
function Presence:Get(name)
    local key = name and ns.NameKey(name)
    return key and present[key] or nil
end

-- Heard from in the last 20 minutes (this session only).
function Presence:HeardLately(name)
    local p = self:Get(name)
    return p ~= nil and p.seen ~= nil and GetServerTime() - p.seen < PRESENCE_AGE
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

function Presence:AskWho()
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
function Presence:GetGuildAddonUsers()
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

ns.Comm:On("WHO", function(_, _, isSelf)
    if isSelf then return end
    -- Someone else asked: I hear the answers too.
    if GetTime() - lastWho >= WHO_EVERY then WatchAnswers() end
    -- Spread out, so a big guild's answers don't all arrive in the same second.
    C_Timer.After(WHO_SPREAD_MIN + math.random() * (WHO_SPREAD_MAX - WHO_SPREAD_MIN), function()
        local _, class = UnitClass("player")
        ns.Comm:Send("HERE", ns.FillFields("HERE", { class = class, level = UnitLevel("player") }))
    end)
end)

ns.Comm:On("HERE", function(sender, p, isSelf)
    if isSelf then return end
    Presence:NoteAddon(sender, p.class, p.level)
    ns.ReadFields("HERE", p, present[ns.NameKey(sender)])
    Changed()
end)

-- My guildmates' hellos on the alliance channel (Vouch.lua: when they join it, when they answer
-- an allied hello, every 4-4.5 minutes, and when something they say changes). Comm.lua already
-- counted them as running La Taverne; this keeps what they say about themselves: away (afk),
-- and the fields modules read (ns.ReadFields "HI": the relay's).
-- Only while there's an alliance: no alliance channel, no hellos.
ns.Comm:On("HI", function(sender, p, isSelf)
    if isSelf then return end
    local key = ns.NameKey(sender)
    local entry = present[key]
    if not entry then return end -- (Comm.lua noted them just before)
    local old = entry.hello
    local now = GetServerTime()
    entry.hello = ns.ReadFields("HI", p, { t = now, afk = p.afk and true or nil })
    -- Saved too: after my next login, what they said last stands in until they say it again.
    local item = (Memory() or {})[key]
    if item then
        for _, spec in ipairs(ns.FieldSpecs("HI")) do
            for _, field in ipairs(spec.keep or {}) do item[field] = entry.hello[field] end
        end
    end
    -- The pages only care about someone new, or someone going away or coming back.
    if not old or now - old.t >= PRESENCE_AGE or (old.afk or false) ~= (entry.hello.afk or false) then
        Changed()
    end
end)

-- Right after I join the alliance channel, the guildmates already online haven't said hello yet
-- (they do every 4-4.5 min, 5 at most). For those first minutes, one seen with La Taverne before
-- (the saved memory) and online in the roster counts as running it, and what their last hello
-- said as what it says now. After that, every guildmate who runs it has said hello: only what
-- was heard counts, so a wrong guess never lasts more than 5 minutes.
local allyReadyAt -- GetTime() my alliance channel got ready
ns.Comm:OnReady(function(role)
    if role == "ally" then allyReadyAt = GetTime() end
end)

-- Has every guildmate running La Taverne said hello since I joined the alliance channel?
function Presence:HellosComplete()
    return allyReadyAt ~= nil and GetTime() - allyReadyAt >= HELLO_ROUND
end

-- Seen with La Taverne before, online now, and not heard yet: the saved memory's entry, during
-- my first minutes on the alliance channel only.
local function Remembered(key, name)
    if Presence:HellosComplete() then return nil end
    local item = (Memory() or {})[key]
    local member = item and ns.Guild:GetMember(name or item.name)
    return member and member.online and item or nil
end

-- Does this guildmate run La Taverne (heard from in the last 20 minutes, or remembered while
-- the hellos aren't all in)? Then they share their own guild lines with the allied guilds
-- (AllyChat.lua): the relay only covers for them. A wrong guess costs little: their line 5 s
-- late (the relay waits for their own copy first), or one extra copy, dropped by receivers.
function Presence:RunsAddon(name)
    local key = name and ns.NameKey(name)
    if not key then return false end
    if self:HeardLately(name) then return true end
    return Remembered(key, name) ~= nil
end

-- Guildmates whose hello I heard in the last maxAge seconds (online in the roster):
-- { name, t, afk, and the fields modules read (rl, cap, rp, tr, tw) }. For Relay.lua (who else
-- can relay right now). While the hellos aren't all in, also those remembered from last time and
-- not heard yet: { name, the fields kept (rl, cap), probable = true }.
function Presence:GetGuildHellos(maxAge)
    local out, now = {}, GetServerTime()
    local listed = {}
    for key, entry in pairs(present) do
        local h = entry.hello
        local member = h and now - h.t < maxAge and ns.Guild:GetMember(entry.name)
        if member and member.online then
            local copy = { name = entry.name }
            for k, v in pairs(h) do copy[k] = v end
            out[#out + 1] = copy
            listed[key] = true
        end
    end
    if not self:HellosComplete() then
        for key, item in pairs(Memory() or {}) do
            if not listed[key] and type(item) == "table" and item.name and not ns.IsMe(item.name)
                and Remembered(key, item.name) then
                local copy = { name = item.name, probable = true }
                for _, spec in ipairs(ns.FieldSpecs("HI")) do
                    for _, field in ipairs(spec.keep or {}) do copy[field] = item[field] end
                end
                out[#out + 1] = copy
            end
        end
    end
    return out
end
