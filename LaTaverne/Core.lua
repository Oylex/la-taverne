local ADDON, ns = ...

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (GetMeta and GetMeta(ADDON, "Version")) or "?"

-- Chattynator replaces the chat windows with its own and only collects the lines written to the
-- main one: its tabs pick what they show (a tab's settings, Add-ons).
function ns.UsingChattynator()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
    return loaded and loaded("Chattynator") and true or false
end

-- The chat window chosen in Options (its number), when it still exists; nil: the main one
-- (always with Chattynator: a line written to another window would be lost).
function ns.ChatWindow()
    local i = ns.db and ns.db.chatWindow
    if not i or not GetChatWindowInfo or ns.UsingChattynator() then return nil end
    local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
    local f = _G["ChatFrame" .. i]
    if f and f.AddMessage and name and name ~= "" and (shown or docked) then return f end
    return nil
end

function ns.Print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    -- The Nation du Québec lynx, then the addon's name.
    local text = "|TInterface\\AddOns\\LaTaverne\\media\\lynx_icon:0|t |cffd4a017La Taverne|r: " .. table.concat(parts, " ")
    local f = ns.ChatWindow()
    if f then f:AddMessage(text) else print(text) end
end

-- Quiet in dungeons, raids and combat (Options): no new group alerts, no sounds.
function ns.Quiet()
    if not (ns.db and ns.db.quiet) then return false end
    if (InCombatLockdown and InCombatLockdown()) or (UnitAffectingCombat and UnitAffectingCombat("player")) then return true end
    local inside, kind = IsInInstance()
    return (inside and (kind == "party" or kind == "raid")) and true or false
end

-- The gamepad UI is on. Then La Taverne doesn't open or close the game's windows: the gamepad
-- manager follows them, and its protected calls from addon code get blocked (ADDON_ACTION_FORBIDDEN).
function ns.GamepadUI()
    return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() and true or false
end

-- La Taverne's sounds. kind: "group" (a new group alert, if its sound is on), "request" (my
-- group: someone asks to join or accepts, if that sound is on), "notice" (invited, my
-- availability ends), "posted" (I listed a group: the game's joining a queue sound), "invite"
-- (a group invites me, if that sound is on: on the Master channel, like the game's ready
-- check, so it's heard with sound effects turned down). None while quiet.
function ns.Sound(kind)
    if ns.Quiet() or not SOUNDKIT then return end
    if kind == "group" and not ns.db.alertSound then return end
    if kind == "request" and ns.db.requestSound == false then return end
    if kind == "invite" and ns.db.inviteSound == false then return end
    local id
    if kind == "group" then id = SOUNDKIT.UI_GROUP_FINDER_RECEIVE_APPLICATION or SOUNDKIT.READY_CHECK
    elseif kind == "posted" then id = SOUNDKIT.PVP_ENTER_QUEUE
    elseif kind == "invite" then id = SOUNDKIT.LFG_ROLE_CHECK or SOUNDKIT.READY_CHECK
    else id = SOUNDKIT.READY_CHECK end
    if not id then return end
    if kind == "invite" then PlaySound(id, "Master") else PlaySound(id) end
end

-- Names ----------------------------------------------------------------------
-- Forever has no realms: UnitName returns first name and last name, and the game
-- writes a player as "Firstname Lastname" (roster, addon message sender, invites).

function ns.FullName(unit)
    local name, last = UnitName(unit or "player")
    if not name then return nil end
    if last and last ~= "" then
        return name .. " " .. last
    end
    return name
end

-- Am I away (AFK)? true / false, or nil when the game won't say: in some states (a fight, an
-- encounter) it gives a secret value that an addon can't even test.
function ns.IsAway()
    if not UnitIsAFK then return false end
    local afk = UnitIsAFK("player")
    if issecretvalue and issecretvalue(afk) then return nil end
    return afk and true or false
end

-- Comparison key for a name: trimmed, lowercase.
function ns.NameKey(name)
    if not name then return nil end
    return strtrim(name):lower()
end

function ns.IsMe(name)
    return ns.NameKey(name) == ns.NameKey(ns.FullName("player"))
end

-- Players seen with La Taverne, remembered two weeks so the Alliance page lists them while
-- they're offline: ns.db[field][guild of mine][nameKey] = { name, seen, ... }, test guilds
-- apart. field: "guildSeen" (my guild's members), "allySeen" (allied players). Nothing in it
-- is trusted, it's only a name and a time. nil while my guild isn't known yet.
ns.SEEN_KEEP = 14 * 24 * 3600
function ns.SeenMemory(field)
    local mine = ns.Guild:SavedName()
    if not mine or mine == "" then return nil end
    local key = (ns.Guild:IsSandbox() and "test:" or "") .. mine:lower()
    ns.db[field] = ns.db[field] or {}
    ns.db[field][key] = ns.db[field][key] or {}
    return ns.db[field][key]
end

-- Forget the ones not seen for two weeks (left, changed guild, stopped playing). At login.
function ns.PruneSeen(field)
    local now = GetServerTime()
    for _, memory in pairs(ns.db[field] or {}) do
        for key, item in pairs(memory) do
            if type(item) ~= "table" or not item.seen or now - item.seen > ns.SEEN_KEEP then memory[key] = nil end
        end
    end
end

-- In a party or raid I made (not a battleground or the game's dungeon finder group).
function ns.InParty()
    return IsInGroup(LE_PARTY_CATEGORY_HOME or 1) and true or false
end

-- On my in-game ignore list (the game's list, compared by name).
function ns.IsIgnored(name)
    if not name or not C_FriendList or not C_FriendList.GetNumIgnores then return false end
    local key = ns.NameKey(name)
    for i = 1, C_FriendList.GetNumIgnores() or 0 do
        local ignored = C_FriendList.GetIgnoreName(i)
        if ignored and ns.NameKey(ignored) == key then return true end
    end
    return false
end

-- A version's numbers ("1.4.0") and its test-build suffix ("beta1", or "" for a release).
local function SplitVersion(v)
    v = tostring(v)
    local base = v:match("^[%d%.]*") or ""
    local nums = {}
    for n in base:gmatch("%d+") do nums[#nums + 1] = tonumber(n) end
    return nums, (v:sub(#base + 1):gsub("^[%-%.%s]+", ""):lower())
end

-- A test build ("1.4.0-beta1", "1.4.0-alpha"): true when the version has a suffix after its numbers.
function ns.IsTestVersion(v)
    local _, suffix = SplitVersion(v)
    return suffix ~= ""
end

-- Versions: -1, 0 or 1 when a is older, the same, or newer than b ("0.21.0"). A test build comes
-- before its release: 1.3.2 < 1.4.0-alpha < 1.4.0-beta1 < 1.4.0-beta2 < 1.4.0-rc1 < 1.4.0.
function ns.CompareVersions(a, b)
    local pa, sa = SplitVersion(a)
    local pb, sb = SplitVersion(b)
    for i = 1, math.max(#pa, #pb) do
        local x, y = pa[i] or 0, pb[i] or 0
        if x ~= y then return x < y and -1 or 1 end
    end
    if sa == sb then return 0 end
    if sa == "" then return 1 end
    if sb == "" then return -1 end
    local wa, wb = sa:match("^%a*"), sb:match("^%a*")
    if wa ~= wb then return wa < wb and -1 or 1 end
    local na, nb = tonumber(sa:match("%d+")) or 0, tonumber(sb:match("%d+")) or 0
    if na ~= nb then return na < nb and -1 or 1 end
    return sa < sb and -1 or 1
end

-- Measuring (/taverne perf, Perf.lua) ----------------------------------------------
-- Lua memory and time when each file starts loading (ns.PerfMark at the top of every file), and
-- the cost of each module's OnInit / OnLogin. While /taverne perf measures (perf.live), game
-- events and messages are timed per file that registered them. Cheap when not measuring.
ns.perf = { marks = {}, steps = {}, owners = {}, live = nil }

function ns.PerfMark(file)
    local marks = ns.perf.marks
    marks[#marks + 1] = { file = file, kb = collectgarbage("count"), ms = debugprofilestop() }
end
ns.PerfMark("Core")

-- The La Taverne file that called the function calling this one (not Core.lua or Comm.lua).
function ns.CallerFile()
    local stack = debugstack and debugstack(3, 6, 0) or ""
    for file in stack:gmatch("([%w_]+)%.lua") do
        if file ~= "Core" and file ~= "Comm" then return file end
    end
    return "?"
end

local function MeasuredStep(kind, module, fn)
    local kb, ms = collectgarbage("count"), debugprofilestop()
    fn(module)
    local step = ns.perf.steps[module.name] or {}
    ns.perf.steps[module.name] = step
    step[kind .. "Kb"] = collectgarbage("count") - kb
    step[kind .. "Ms"] = debugprofilestop() - ms
end

-- Events and modules -----------------------------------------------------------

local eventFrame = CreateFrame("Frame")
local eventHandlers = {}

function ns.On(event, fn)
    if not eventHandlers[event] then
        eventHandlers[event] = {}
        eventFrame:RegisterEvent(event)
    end
    table.insert(eventHandlers[event], fn)
    ns.perf.owners[fn] = ns.perf.owners[fn] or ns.CallerFile()
end

-- The events listened to (GameProbe.lua).
function ns.EventNames()
    local names = {}
    for event in pairs(eventHandlers) do names[#names + 1] = event end
    return names
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    for _, fn in ipairs(eventHandlers[event]) do
        if ns.perf.live then ns.perf.Timed(fn, "event " .. event, ...) else fn(...) end
    end
end)

-- Modules get OnEnable (saved variables loaded: registers what answers others, the Comm handlers
-- and game events), OnInit (right after: saved data set up) and OnLogin (player in the world).
-- feature: the part of La Taverne the module belongs to (plan 20), nil for the core. A feature
-- that's off (ns.db.modules[key] == false; absent = on) gets OnInit only: its data stays set up,
-- but it answers nobody, listens to no event and starts nothing (OnEnable and OnLogin skipped).
-- Turning one on or off takes a /reload.
ns.modules = {}

-- The features, in this order (plan 20). Keys are saved: never renamed.
ns.FEATURES = { "chat", "groupfinder", "map", "professions", "recruiting", "autoinvite" }
-- Their name and one line on what they do (English: L[...] shown), for the Options' Modules
-- section. offByDefault: off until turned on (ns.db.modules[key] == true).
ns.FEATURE_INFO = {
    chat = { name = "Shared guild chat", text = "The allied guilds' guild chat in yours, and yours in theirs." },
    groupfinder = { name = "Group finder", text = "Groups, availability, planned groups and zone calls." },
    map = { name = "Map", text = "Your guild and the allies as dots on the world map." },
    professions = { name = "Professions", text = "Who can make a recipe, in your guild and the allied guilds." },
    recruiting = { name = "Recruiting", text = "Players looking for a guild, and the guilds recruiting." },
    autoinvite = { name = "Auto-invite", text = "Party invites for guild members who type a keyword.", offByDefault = true },
}

function ns.NewModule(name, feature)
    local module = { name = name, feature = feature }
    ns.modules[#ns.modules + 1] = module
    ns[name] = module
    return module
end

-- Each feature's message types (the test window's expected handlers, the message log's "feature
-- off"). A new message type of a feature goes here.
ns.FEATURE_TYPES = {
    chat = { "GCHAT", "CHAT", "RCHAT" },
    map = { "POS", "RMAP", "OMLOC" },
    groupfinder = { "CALL", "CALL_END", "CALL_JOIN", "CALL_JOIN_NO", "HANDOVER", "HANDOVER_OK", "ANNOUNCE", "LIST", "DELIST", "SYNC_REQ",
        "APPLY", "APPLY_ACK", "APPLY_CANCEL", "DECIDE", "INVITE_REPLY", "ROLE_CHANGE", "AVAIL", "AVAIL_OFF",
        "SCH", "SCH_SYNC", "SCH_SIGN", "SCH_ACK" },
    professions = { "PQ", "PA", "RQ", "RA" },
    recruiting = { "RCT", "RCT_OFF", "RCT_HOW", "RCT_ASK", "JOIN", "JOIN_OFF" },
    autoinvite = { "INVITING", "INVITING_Q" },
}
-- The feature a message type belongs to (nil: the core's). Another addon's module: its key,
-- before the dot ("MyAddon_Raids.SIGN").
function ns.FeatureOfType(msgType)
    local ext = type(msgType) == "string" and msgType:match("^(.-)%.")
    if ext and ns.FEATURE_INFO[ext] then return ext end
    for feature, types in pairs(ns.FEATURE_TYPES) do
        for _, k in ipairs(types) do
            if k == msgType then return feature end
        end
    end
end

-- Is this feature on? (nil: the core, always on.) Read once at load: a change needs a /reload.
local featuresOff -- [key] = true, from ns.db.modules at ADDON_LOADED
function ns.FeatureOn(key)
    if key == nil then return true end
    return not (featuresOff and featuresOff[key])
end

local function ModuleOn(module) return ns.FeatureOn(module.feature) end

-- A feature from another addon (API.lua): listed after La Taverne's own, on or off like them.
-- Registered before La Taverne's saved data is read: its state comes with the others';
-- after: read now (and fixed until the next reload, as the others).
function ns.AddFeature(key, info)
    ns.FEATURE_INFO[key] = info
    ns.FEATURES[#ns.FEATURES + 1] = key
    if featuresOff and ns.db then
        local on = ns.db.modules and ns.db.modules[key]
        if on == false or (on == nil and info.offByDefault) then featuresOff[key] = true end
    end
end

-- Code to run once La Taverne's saved data is read and its modules are on (right away if they
-- are already): other addons' modules (API.lua).
local readyQueue = {}
function ns.WhenReady(fn)
    if readyQueue then readyQueue[#readyQueue + 1] = fn else fn() end
end

-- Its saved switch: what it will be after the next /reload (Options, Modules; /taverne modules).
function ns.FeatureSaved(key)
    local on = ns.db and ns.db.modules and ns.db.modules[key]
    if on == nil then return not (ns.FEATURE_INFO[key] and ns.FEATURE_INFO[key].offByDefault) end
    return on == true
end
function ns.SetFeature(key, on)
    ns.db.modules = ns.db.modules or {}
    ns.db.modules[key] = on and true or false
end

-- For a feature's file: what it registers where it's written (Comm handlers, game events), done
-- only when its feature is on, just before the module's OnEnable.
--   local when = ns.WhenOn(Module)
--   when.On("LIST", fn)  when.OnAlly("LIST", fn)  when.Event("CHAT_MSG_GUILD", fn)
function ns.WhenOn(module)
    module.queue = module.queue or {}
    local function Queue(kind)
        return function(what, fn)
            ns.perf.owners[fn] = ns.CallerFile() -- (the file it's written in, for /taverne perf)
            table.insert(module.queue, { kind = kind, what = what, fn = fn })
        end
    end
    return { On = Queue("On"), OnAlly = Queue("OnAlly"), Event = Queue("Event") }
end

-- What the parts of La Taverne add to the window and the minimap button (plan 20), registered at
-- load, used only while their feature is on (feature nil: the core). Read when the window or the
-- menu is built, after ADDON_LOADED.
--   ns.RegisterTab(spec): a side tab (UI.lua). key, label (English: L[label] shown), icon (a file
--     or a list, the first the client has), pages = { page keys }, build = { [page] = fn() -> the
--     panel }, order (top to bottom; bottom = true: pinned to the bottom, order among those),
--     beside (a small tab beside that one), tool + action + sandboxOnly (a test mode button),
--     allowed(page) -> may it show now, badge(page) -> a count, active() -> my thing running there
--     (a green dot), status() -> its tooltip's lines { text, r, g, b }.
--   ns.RegisterMinimap(spec): its part of the minimap button. order, menu(root, kit) (its lines in
--     the right-click menu; kit.On(text) green, kit.Divider(root), kit.OpenPage(page)), guildless =
--     true (also shown without a guild), tooltip(tooltip), on() -> something of mine others see
--     (the green dot), glow() -> a count of what waits for me, listen(update) (calls update when
--     it changes).
--   ns.RegisterTutorialStep(spec): a step of the first-time tutorial (Tutorial.lua). order, id
--     (never changes once released: a step seen isn't shown again), section (its side tab, shown
--     first), title, text, icon, target(UI) -> the frame to point at and the popup's side of it.
--   ns.RegisterOptions(spec): its settings, on its module's page of Options. order (several of one
--     module: one under the other), build(kit), with the page's kit (OptionsPage.lua): kit.Section
--     (title, info) (the first is the page's name, not drawn twice), kit.Title(text) (a small
--     subtitle), kit.Row(label) -> rowY, kit.Check(text, tooltip, get, set, rowY, x), kit.Note
--     (text) (a grey line under the last box), kit.Choice(rowY, width, choices, get, set, tooltip),
--     kit.BindBox(label, binding), kit.Label(text, font), kit.Shift(dy), kit.OnRefresh(fn),
--     kit.CONTROL_X (where controls start), kit.c (its frame, about 500 wide).
--   ns.RegisterPlayerLines(spec): lines of its own in every player's tooltip (PlayerTip.lua),
--     after the core's (name, level and class, guild, La Taverne version, checked or not). order,
--     lines(name, key, lines, info): appends its lines (strings, colour codes allowed) to lines.
ns.tabs, ns.minimapParts, ns.tutorialSteps, ns.optionSections, ns.playerLines = {}, {}, {}, {}, {}
function ns.RegisterOptions(spec) table.insert(ns.optionSections, spec) end
function ns.RegisterPlayerLines(spec) table.insert(ns.playerLines, spec) end
function ns.RegisterTab(spec) table.insert(ns.tabs, spec) end
function ns.RegisterTutorialStep(spec) table.insert(ns.tutorialSteps, spec) end
function ns.RegisterMinimap(spec) table.insert(ns.minimapParts, spec) end

-- The specs of a list whose feature is on, by order.
function ns.ActiveParts(list)
    local out = {}
    for _, spec in ipairs(list) do
        if ns.FeatureOn(spec.feature) then out[#out + 1] = spec end
    end
    table.sort(out, function(a, b) return (a.order or 0) < (b.order or 0) end)
    return out
end

local function Enable(module)
    for _, q in ipairs(module.queue or {}) do
        if q.kind == "On" then
            ns.Comm:On(q.what, q.fn)
        elseif q.kind == "OnAlly" then
            ns.Comm:OnAlly(q.what, q.fn)
        else
            ns.On(q.what, q.fn)
        end
    end
    if module.OnEnable then module:OnEnable() end
end

-- Fields a module adds to messages another one sends (plan 20): my hellos (HI on the alliance
-- channel, HERE on the guild's), my availability (AVAIL), my sign-ups to planned groups
-- (SCH_SIGN). Older versions ignore fields they don't know. spec (registered at load time):
--   fill = fn(payload, ...): sets its fields on what I send
--   read = fn(payload, into, ...): copies them, checked, into what's kept of the sender
--   keep = { "rl", ... }: (HI) also saved between sessions, in the guildmates' memory (Presence)
-- What the ... are, per message: HI none; HERE none; AVAIL (fill) none, (read) scope;
-- SCH_SIGN (fill) the group's id, my sign-up. SCH_SIGN has no read yet: where the leader keeps
-- such a field (the roster, which every version syncs, or beside it) is for its first user (plan 19).
-- One module's error never stops the message nor the others' fields (it goes to the error report).
local messageFields = {}

function ns.AddFields(msgType, spec)
    messageFields[msgType] = messageFields[msgType] or {}
    table.insert(messageFields[msgType], spec)
end

function ns.FieldSpecs(msgType) return messageFields[msgType] or {} end

local function CallField(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then geterrorhandler()(err) end
end

function ns.FillFields(msgType, payload, ...)
    for _, spec in ipairs(messageFields[msgType] or {}) do
        if spec.fill then CallField(spec.fill, payload, ...) end
    end
    return payload
end

function ns.ReadFields(msgType, payload, into, ...)
    for _, spec in ipairs(messageFields[msgType] or {}) do
        if spec.read then CallField(spec.read, payload, into, ...) end
    end
    return into
end

-- Saved variables ----------------------------------------------------------------

local DEFAULTS = {
    notify = true,    -- chat line when a new group is posted
    advanced = false, -- Advanced mode (Options): the guild relay's tab, beside Alliance
    minimap = {},     -- LibDBIcon position and visibility
    chars = {},       -- per character: [fullName] = { listing = ... }
    allyChat = {
        enabled = true,  -- share guild chat with the allied guilds
        showTag = true,  -- allied guild's tag in front of the name
        showLynx = true, -- the lynx in front of allied lines
        markRelayed = true, -- relayed lines (authors without La Taverne): grey lynx, or a grey dot
        markTold = false,   -- the line explaining that mark was shown once
    },
    allyLog = {},
    allyMap = {       -- guild and allied players on the world map (AllyMap.lua)
        share = true,      -- my position goes to my guild and the allied guilds
        showGuild = true,  -- dots for my guild's members
        showAllies = true, -- dots for the allied guilds' members
        button = true,     -- the lynx button on the game's map (not with OpenMap's map)
        told = false,      -- the "your position is shared" line was shown once
    },
    relay = {         -- guild relay (Relay.lua)
        help = true,         -- I may relay my guild for the allied guilds
        told = false,        -- the "you're relaying" line was shown once
    },
    invites = {       -- keyword auto-invite (always off at login)
        auto = true,      -- invite right away, or wait for a click
        whispers = false, -- also listen to whispers
        allied = false,   -- also listen to the allied guilds (shared guild chat)
        autoOff = 30,     -- minutes before it turns itself off
        -- Keyword sets (sets, set: the one in use) are made in Invites.lua: an array of sets
        -- here would come back after the player deletes one.
        guild = true,     -- listen to guild chat
    },     -- recent allied lines, for the guild window: { t, a, c, g, tag, m }
    dev = {
        -- Sandbox: all traffic goes to a private test channel instead of the guild,
        -- and the guild is simulated (fake name, info text and roster). Off for a new install;
        -- once switched on it's saved and stays on until switched off.
        sandbox = false,
        guildName = "Taverne Test",
        infoText = "",
        roster = {}, -- [nameKey] = { name = "Firstname Lastname", class, level, seen }
        gameChat = true, -- test guild chat also shown in the game's chat windows (only to me)
        lynxFast = false, -- the window's lynx: short pauses between its moves (Debug tab)
        -- Message log window: types and senders not listed ({ [key] = true }), auto-refresh.
        msgLogHiddenTypes = {},
        msgLogHiddenSenders = {},
        msgLogAuto = false,
        msgLogAlways = false, -- the message log records from every login (not only in test mode)
    },
}

ns.DEFAULTS = DEFAULTS -- (/taverne test, Saved variables)

local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if target[key] == nil then
            if type(value) == "table" then
                target[key] = {}
                ApplyDefaults(target[key], value)
            else
                target[key] = value
            end
        elseif type(value) == "table" and type(target[key]) == "table" then
            ApplyDefaults(target[key], value)
        end
    end
end

-- What La Taverne remembers about other players (vouching evidence, guild rosters saved by my
-- characters, players seen with La Taverne): forgotten by /taverne clearcache (Dev.lua), and once
-- by itself when CACHE_VERSION changes. Raise CACHE_VERSION only in a release that changes how
-- these are stored, or when what older versions saved is known to be wrong; not at every version
-- (the vouching evidence takes time to gather again).
ns.CACHE_FIELDS = { "vouchLedger", "rosterSnapshots", "allySeen", "guildSeen" }
local CACHE_VERSION = 1

function ns.ClearCache()
    for _, field in ipairs(ns.CACHE_FIELDS) do ns.db[field] = nil end
end

ns.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    ns.PerfMark("(saved variables)") -- (the game loads them between the last file and this event)
    ns.freshInstall = LaTaverneDB == nil -- (WhatsNew.lua: nothing is new on a first install)
    LaTaverneDB = LaTaverneDB or {}
    ApplyDefaults(LaTaverneDB, DEFAULTS)
    ns.db = LaTaverneDB
    -- Once (on install, or with the update that brought it): a French client also shows and finds
    -- the English names (English is the game's common language); untickable in Options. Not the
    -- other way round: an English client gets the French names only if ticked.
    if not ns.db.englishNamesDefault then
        ns.db.englishNamesDefault = true
        if GetLocale() == "frFR" then
            ns.db.dungeonLanguages = ns.db.dungeonLanguages or {}
            ns.db.dungeonLanguages.en = true
        end
    end
    -- Saved before cache versions existed: taken as the current one (nothing known to be wrong).
    if ns.db.cacheVersion ~= nil and ns.db.cacheVersion ~= CACHE_VERSION then ns.ClearCache() end
    ns.db.cacheVersion = CACHE_VERSION
    -- Auto-invite: its module switch took the place of "Show the Auto-invite tab" (2.0): on
    -- for those who showed the tab, off for the others (once).
    ns.db.modules = ns.db.modules or {}
    if ns.db.modules.autoinvite == nil then ns.db.modules.autoinvite = ns.db.autoInviteTab == true end
    featuresOff = {}
    for _, key in ipairs(ns.FEATURES) do
        local on = ns.db.modules[key]
        if on == false or (on == nil and ns.FEATURE_INFO[key].offByDefault) then featuresOff[key] = true end
    end
    for _, module in ipairs(ns.modules) do
        if (module.OnEnable or module.queue) and ModuleOn(module) then MeasuredStep("enable", module, Enable) end
    end
    for _, module in ipairs(ns.modules) do
        if module.OnInit then MeasuredStep("init", module, module.OnInit) end
    end
    local queued = readyQueue
    readyQueue = nil
    for _, fn in ipairs(queued) do xpcall(fn, geterrorhandler()) end
end)

ns.On("PLAYER_LOGIN", function()
    for _, module in ipairs(ns.modules) do
        if module.OnLogin and ModuleOn(module) then MeasuredStep("login", module, module.OnLogin) end
    end
end)

-- Log buffer: every line is printed to chat and kept for the copy window.
ns.log = {}

function ns.Log(...)
    local parts = {}
    for i = 1, select("#", ...) do
        parts[i] = tostring((select(i, ...)))
    end
    local line = table.concat(parts, " ")
    ns.log[#ns.log + 1] = line
    ns.Print(line)
    ns.UpdateCopyWindow()
end

-- Copy window: a selectable text box so test output can be copied with Ctrl+A, Ctrl+C.
local copyFrame

local function BuildCopyWindow()
    local f = CreateFrame("Frame", "LaTaverneCopyFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(600, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 32,
            insets = { left = 8, right = 8, top = 8, bottom = 8 },
        })
    end

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOP", 0, -16)
    title:SetText("La Taverne - test output (Ctrl+A, Ctrl+C)")

    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)
    close:SetScript("OnClick", function() f:Hide() end)

    local scroll = CreateFrame("ScrollFrame", "LaTaverneCopyScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 18, -40)
    scroll:SetPoint("BOTTOMRIGHT", -36, 18)

    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(540)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)

    f.edit = edit
    tinsert(UISpecialFrames, "LaTaverneCopyFrame")
    copyFrame = f
end

function ns.ShowCopyWindow()
    if not copyFrame then BuildCopyWindow() end
    copyFrame.edit:SetText(table.concat(ns.log, "\n"))
    copyFrame:Show()
    copyFrame.edit:SetFocus()
    copyFrame.edit:HighlightText()
end

function ns.UpdateCopyWindow()
    if copyFrame and copyFrame:IsShown() then
        copyFrame.edit:SetText(table.concat(ns.log, "\n"))
        copyFrame.edit:HighlightText()
    end
end

-- Text dialog: a title, a hint, a text box (to copy from or paste into) and an optional button.
-- opts = { title, hint, text, button, onButton(text), selectAll }
local textDialog

local function BuildTextDialog()
    local f = CreateFrame("Frame", "LaTaverneTextDialog", UIParent, "ButtonFrameTemplate")
    f:SetSize(600, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end
    tinsert(UISpecialFrames, "LaTaverneTextDialog")

    local inner = f.Inset or f
    f.hint = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.hint:SetPoint("TOPLEFT", 12, -10)
    f.hint:SetPoint("RIGHT", -12, 0)
    f.hint:SetJustifyH("LEFT")

    local holder = CreateFrame("Frame", nil, inner, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", -2, -10)
    holder:SetPoint("BOTTOMRIGHT", -10, 44)
    if holder.SetBackdrop then
        holder:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        holder:SetBackdropColor(0, 0, 0, 0.5)
        holder:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
    end
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(530)
    edit:SetAutoFocus(false)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() edit:SetFocus() end)
    f.edit = edit

    f.button = CreateFrame("Button", nil, inner, "UIPanelButtonTemplate")
    f.button:SetSize(160, 24)
    f.button:SetPoint("BOTTOMRIGHT", -10, 12)
    f.button:SetScript("OnClick", function()
        local fn = f.onButton
        if fn and fn(edit:GetText()) ~= false then f:Hide() end
    end)
    -- No Close button: the X in the corner (and Escape) close it.
    f.holder = holder
    f.scroll = scroll
    -- Auto-fill (see TextDialog): a key in the text box pauses it a moment (Ctrl+A, Ctrl+C), and
    -- a text box scrolled to the bottom stays at the bottom when the text grows.
    if edit:HasScript("OnKeyDown") then
        edit:HookScript("OnKeyDown", function() f.keyAt = GetTime() end)
    end
    if scroll:HasScript("OnScrollRangeChanged") then
        scroll:HookScript("OnScrollRangeChanged", function(self, _, yrange)
            if f.followBottom then self:SetVerticalScroll(yrange or self:GetVerticalScrollRange()) end
        end)
    end
    textDialog = f
end

local AUTO_EVERY, AUTO_PAUSE = 2, 5 -- seconds

local function AutoFill(f, elapsed)
    f.autoWait = f.autoWait - elapsed
    if f.autoWait > 0 then return end
    f.autoWait = f.autoEvery or AUTO_EVERY
    -- Not while the player is selecting, scrolling or copying.
    if f.holder:IsMouseOver() or (f.keyAt and GetTime() - f.keyAt < AUTO_PAUSE) then return end
    local text = f.autoFill() or ""
    if text == f.edit:GetText() then return end
    local scroll = f.scroll
    f.followBottom = scroll:GetVerticalScroll() >= scroll:GetVerticalScrollRange() - 2
    f.edit:SetText(text)
end

-- A row under the hint (message log): dropdowns (Menu.lua) and checkboxes.
local function SetupTools(f, opts)
    local menus = opts.menus or {}
    local checks = opts.checks or (opts.check and { opts.check }) or {}
    local tools = f.tools
    if not tools then
        if #menus == 0 and #checks == 0 then return false end
        tools = CreateFrame("Frame", nil, f.Inset or f)
        tools:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", -2, -8)
        tools:SetPoint("RIGHT", -12, 0)
        tools:SetHeight(26)
        tools.menus = {}
        tools.checks = {}
        f.tools = tools
    end
    for i, def in ipairs(menus) do
        local dd = tools.menus[i]
        if not dd then
            dd = ns.NewDropdown(tools)
            dd:SetScript("OnEnter", function(self)
                if self.tooltip and ns.UIKit then ns.UIKit.ShowTooltip(self, self.tooltip) end
            end)
            dd:SetScript("OnLeave", function() GameTooltip:Hide() end)
            tools.menus[i] = dd
        end
        dd:ClearAllPoints()
        if i == 1 then dd:SetPoint("LEFT", 0, 0) else dd:SetPoint("LEFT", tools.menus[i - 1], "RIGHT", 8, 0) end
        dd:SetWidth(def.width or 160)
        dd.tooltip = def.tooltip
        dd:SetDefaultText(def.text)
        dd:SetupMenu(def.generator)
        dd:Show()
    end
    for i = #menus + 1, #tools.menus do tools.menus[i]:Hide() end
    -- Checkboxes after the dropdowns, each after the label of the one before.
    local after = tools.menus[#menus]
    for i, def in ipairs(checks) do
        local cb = tools.checks[i]
        if not cb and ns.UIKit then
            cb = ns.UIKit.NewCheckbox(tools, "", function(self)
                if self.onCheck then self.onCheck(self:GetChecked() and true or false) end
            end)
            cb:SetScript("OnEnter", function(self)
                if self.tip then ns.UIKit.ShowTooltip(self, self.tip) end
            end)
            cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
            tools.checks[i] = cb
        end
        if cb then
            cb:ClearAllPoints()
            local label = after and (after.Text or after.text)
            if label and i > 1 then
                cb:SetPoint("LEFT", label, "RIGHT", 16, 0)
            elseif after then
                cb:SetPoint("LEFT", after, "RIGHT", 12, 0)
            else
                cb:SetPoint("LEFT", 0, 0)
            end
            cb.Text:SetText(def.text)
            cb:SetChecked(def.checked and true or false)
            cb.onCheck, cb.tip = def.onClick, def.tooltip
            cb:Show()
            after = cb
        end
    end
    for i = #checks + 1, #tools.checks do tools.checks[i]:Hide() end
    local shown = #menus > 0 or #checks > 0
    tools:SetShown(shown)
    return shown
end

-- Is the text window showing that kind of text?
function ns.TextDialogShown(kind)
    return textDialog ~= nil and textDialog:IsShown() and textDialog.kind == kind
end

-- Close the text window if it's still showing that kind (opts.kind) of text.
function ns.CloseTextDialog(kind)
    if textDialog and textDialog:IsShown() and textDialog.kind == kind then textDialog:Hide() end
end

-- Select all of the text window's text, ready for Ctrl+C (a Copy button). Its auto-fill waits a
-- moment, as after a key in it, so the selection stays.
function ns.SelectTextDialog()
    if not (textDialog and textDialog:IsShown()) then return end
    textDialog.keyAt = GetTime()
    textDialog.edit:SetFocus()
    textDialog.edit:HighlightText()
end

function ns.TextDialog(opts)
    if not textDialog then BuildTextDialog() end
    local f = textDialog
    f.kind = opts.kind
    if f.SetTitle then f:SetTitle(opts.title or "La Taverne") end
    f.hint:SetText(opts.hint or "")
    f.edit:SetText(opts.text or "")
    f.onButton = opts.onButton
    f.button:SetShown(opts.button ~= nil)
    if opts.button then f.button:SetText(opts.button) end
    -- A checkbox left of that button (message log: Auto-refresh, next to Refresh):
    -- opts.buttonCheck = { text, checked, onClick = function(checked), tooltip = { lines } }.
    local bc = opts.buttonCheck
    if bc and not f.buttonCheck and ns.UIKit then
        f.buttonCheck = ns.UIKit.NewCheckbox(f.button:GetParent(), "", function(self)
            if self.onCheck then self.onCheck(self:GetChecked() and true or false) end
        end)
        f.buttonCheck:SetScript("OnEnter", function(self)
            if self.tip then ns.UIKit.ShowTooltip(self, self.tip) end
        end)
        f.buttonCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    if f.buttonCheck then
        f.buttonCheck:SetShown(bc ~= nil and opts.button ~= nil)
        if bc then
            f.buttonCheck.Text:SetText(bc.text)
            f.buttonCheck:SetChecked(bc.checked and true or false)
            f.buttonCheck.onCheck, f.buttonCheck.tip = bc.onClick, bc.tooltip
            -- Its label ends a little before the button, and the box sits left of its label:
            -- anchored that way, nothing needs measuring (a hidden label can read 0 wide).
            local label = f.buttonCheck.Text
            label:ClearAllPoints()
            label:SetPoint("RIGHT", f.button, "LEFT", -12, 0)
            f.buttonCheck:ClearAllPoints()
            f.buttonCheck:SetPoint("RIGHT", label, "LEFT", -2, 0)
            -- (its label clicks like the box: the area is measured again once the window is shown)
            C_Timer.After(0, function()
                local w = label:GetStringWidth() or 0
                if w > 0 then f.buttonCheck:SetHitRectInsets(0, -(w + 4), 0, 0) end
            end)
        end
    end
    -- A second button, bottom left, that fills the text box (e.g. "From GuildUnion"):
    -- opts.extra = { text, fill = function() return text end, enabled, tooltip = { lines } }.
    if not f.extra then
        f.extra = CreateFrame("Button", nil, f.Inset or f, "UIPanelButtonTemplate")
        f.extra:SetSize(180, 24)
        f.extra:SetPoint("BOTTOMLEFT", 10, 12)
        f.extra:SetMotionScriptsWhileDisabled(true)
        f.extra:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    local extra = opts.extra
    f.extra:SetShown(extra ~= nil)
    if extra then
        f.extra:SetText(extra.text)
        f.extra:SetEnabled(extra.enabled ~= false)
        f.extra:SetScript("OnClick", function()
            f.edit:SetText(extra.fill() or "")
            f.edit:SetFocus()
        end)
        f.extra:SetScript("OnEnter", function(self)
            if extra.tooltip and ns.UIKit then ns.UIKit.ShowTooltip(self, extra.tooltip) end
        end)
    end
    -- A row of tools under the hint (message log): opts.menus = { { text, generator, width,
    -- tooltip = { lines } } } (dropdowns, text: the label), opts.check = { text, checked,
    -- onClick = function(checked), tooltip = { lines } }.
    f:SetWidth(opts.width or 600) -- (the message log asks for more: its row of tools)
    f.edit:SetWidth((opts.width or 600) - 70) -- (the text wraps at the window's width)
    if SetupTools(f, opts) then
        f.holder:SetPoint("TOPLEFT", f.tools, "BOTTOMLEFT", 0, -6)
    else
        f.holder:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", -2, -10)
    end
    -- opts.autoFill = function() return text end: the text box is filled again every AUTO_EVERY
    -- seconds (opts.autoEvery: another period) when the text changed (message log's auto-refresh).
    f.autoEvery = opts.autoEvery
    f.autoFill, f.autoWait, f.followBottom = opts.autoFill, opts.autoEvery or AUTO_EVERY, false
    f:SetScript("OnUpdate", opts.autoFill and AutoFill or nil)
    -- The text box goes down to the bottom when there's no button under it.
    f.holder:SetPoint("BOTTOMRIGHT", -10, opts.button and 44 or 10)
    f:Show()
    f.edit:SetFocus()
    if opts.selectAll then f.edit:HighlightText() end
end

-- Confirmation window: the text window's frame with a message and buttons instead of the text
-- box, at the top of the screen like the game's. Not the game's own dialogs: opened by an addon,
-- they break the gamepad UI (ADDON_ACTION_FORBIDDEN). One window per kind, so one can't replace
-- another. opts = { kind, text, buttons = { { text, onClick } } }; text can be a function, read
-- again while the window is open. A button runs its onClick (if any) and closes the window;
-- Escape and the X only close it. opts.input = { placeholder, maxLetters }: a text box under the
-- text, its text given to the buttons' onClick; Enter in it is the first button (enter = false:
-- it only leaves the box).
local confirmDialogs = {}

-- Escape closes every frame of UISpecialFrames at once: with a menu or a confirm window open
-- over La Taverne's window, Escape closed both. While one of them is open, the main window
-- leaves that list, so Escape closes only the menu or the confirm window.
local escapeHolds = 0
local function MainOnEscape(on)
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == "LaTaverneFrame" then tremove(UISpecialFrames, i) end
    end
    if on and _G.LaTaverneFrame then tinsert(UISpecialFrames, "LaTaverneFrame") end
end
function ns.EscapeFirst(f)
    f:HookScript("OnShow", function()
        escapeHolds = escapeHolds + 1
        MainOnEscape(false)
    end)
    f:HookScript("OnHide", function()
        escapeHolds = math.max(0, escapeHolds - 1)
        if escapeHolds == 0 then MainOnEscape(true) end
    end)
end

local function BuildConfirmDialog(kind)
    local f = CreateFrame("Frame", "LaTaverneConfirm_" .. kind, UIParent, "ButtonFrameTemplate")
    f:SetWidth(440)
    f:SetPoint("TOP", 0, -135)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end
    if f.SetTitle then f:SetTitle("La Taverne") end
    tinsert(UISpecialFrames, f:GetName())
    ns.EscapeFirst(f)

    local inner = f.Inset or f
    f.text = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOP", 0, -14)
    f.text:SetWidth(400)
    f.buttons = {}
    f:SetScript("OnUpdate", function(self)
        local text = type(self.getText) == "function" and self.getText()
        if text then self.text:SetText(text) end
    end)
    confirmDialogs[kind] = f
    return f
end

function ns.ConfirmDialog(opts)
    local f = confirmDialogs[opts.kind] or BuildConfirmDialog(opts.kind)
    f.getText = opts.text
    local text = opts.text
    if type(text) == "function" then text = text() end
    -- (fitFirstLine: as wide as the text's first line needs, whatever the font and the language)
    local width = 400
    if opts.fitFirstLine then
        f.text:SetWidth(0)
        f.text:SetText((text or ""):match("^[^\n]*"))
        width = math.min(640, math.max(width, math.ceil(f.text:GetStringWidth() or 0) + 8))
    end
    f.text:SetWidth(width)
    f.text:SetText(text or "")
    local inner = f.Inset or f
    local n = #opts.buttons
    -- The text box (built once per window, when first asked for).
    local input = opts.input
    if input and not f.input then
        f.input = CreateFrame("EditBox", nil, inner, "InputBoxTemplate")
        f.input:SetSize(360, 22)
        f.input:SetPoint("TOP", f.text, "BOTTOM", 0, -12)
        f.input:SetAutoFocus(false)
        f.input:SetScript("OnEscapePressed", function() f:Hide() end)
        f.input:SetScript("OnEnterPressed", function(self)
            if f.enterClicks then f.buttons[1]:Click() else self:ClearFocus() end
        end)
        -- (the keys go back to the game once the window is gone)
        f:HookScript("OnHide", function() f.input:ClearFocus() end)
        if ns.UIKit and ns.UIKit.SetPlaceholder then
            f.input.placeholder = ns.UIKit.SetPlaceholder(f.input, "")
        end
    end
    if f.input then
        f.input:SetShown(input ~= nil)
        if input then
            f.enterClicks = input.enter ~= false
            f.input:SetMaxLetters(input.maxLetters or 80)
            f.input:SetText("")
            if f.input.placeholder then f.input.placeholder:SetText(input.placeholder or "") end
        end
    end
    for i, spec in ipairs(opts.buttons) do
        local b = f.buttons[i]
        if not b then
            b = CreateFrame("Button", nil, inner, "UIPanelButtonTemplate")
            b:SetSize(120, 24)
            f.buttons[i] = b
        end
        b:SetText(spec.text)
        b:SetEnabled(not spec.disabled)
        b:ClearAllPoints()
        b:SetPoint("BOTTOM", (i - (n + 1) / 2) * 128, 12)
        b:SetScript("OnClick", function()
            local typed = input and f.input:GetText() or nil
            f:Hide()
            if spec.onClick then spec.onClick(typed) end
        end)
        b:Show()
    end
    for i = n + 1, #f.buttons do f.buttons[i]:Hide() end
    -- (four buttons need more than the usual width)
    f:SetWidth(math.max(width + 40, n * 128 + 40))
    f:SetHeight(f.text:GetStringHeight() + 96 + (input and 34 or 0))
    f:Show()
    if input then f.input:SetFocus() end
end

function ns.CloseConfirmDialog(kind)
    local f = confirmDialogs[kind]
    if f and f:IsShown() then f:Hide() end
end

function ns.IsConfirmDialogShown(kind)
    local f = confirmDialogs[kind]
    return f ~= nil and f:IsShown() and true or false
end

-- A text cut to so many letters (letters, not bytes: an accented one takes two, and half of one
-- shows as a broken sign).
function ns.CutLetters(text, max)
    local letters = 0
    for i = 1, #text do
        local b = text:byte(i)
        if b < 128 or b >= 192 then -- (not the second byte of a letter)
            letters = letters + 1
            if letters > max then return text:sub(1, i - 1) end
        end
    end
    return text
end

-- Slash commands: modules add handlers to ns.commands. A feature's command while it's off
-- (Options, Modules): one line says so, nothing runs (its module never started).
ns.commands = {}
ns.COMMAND_FEATURES = { autoinvite = "autoinvite", call = "groupfinder", recruit = "recruiting",
    map = "map", recipes = "professions", g = "chat" }

SLASH_LATAVERNE1 = "/taverne"
SlashCmdList.LATAVERNE = function(msg)
    local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
    cmd = (cmd or ""):lower()
    local handler, feature = ns.commands[cmd], ns.COMMAND_FEATURES[cmd]
    if handler and not ns.FeatureOn(feature) then
        ns.Print(format(ns.L["%s is turned off. To turn it on: Options, Modules, then Reload now."],
            ns.L[ns.FEATURE_INFO[feature].name]))
    elseif handler then
        handler(rest or "")
    elseif cmd == "" then
        ns.UI:Toggle()
    else
        ns.Print("v" .. ns.version .. " - commands:")
        ns.Print("/taverne - open or close the window")
        ns.Print("/taverne autoinvite - turn keyword auto-invite on or off")
        ns.Print("/taverne debug - everything useful about a problem, errors first, in one text to copy and send")
        ns.Print("/taverne test - the test window: checks to run, one result to copy")
        ns.Print("/taverne relay - guild relay report: who relays for each guild, and how it goes")
        ns.Print("/taverne roster - guild roster, notes and roster history, as text to copy")
        ns.Print("/taverne clearcache - forget remembered players (vouching, guild rosters), then reload")
        -- Testing tools: listed only in test mode (they still work outside it).
        if ns.db and ns.db.dev and ns.db.dev.sandbox then
            ns.Print("Test mode:")
            ns.Print("/taverne testguild [on | off | status | <setting>] - test guild mode; /taverne testguild help lists the rest")
            ns.Print("/taverne demo - example players and groups, for screenshots (nothing is sent; /reload to leave)")
            ns.Print("/taverne g <text> - fake guild chat")
            ns.Print("/taverne msglog - the message log window")
            ns.Print("/taverne ally - allied guilds: what was read from the guild info")
            ns.Print("/taverne map - positions on the map: what's shared and shown")
            ns.Print("/taverne recipes [find <text> | ask <id or text> | share | help | save | sweep] - the recipe catalog, my characters' recipes, asking who can make one")
            ns.Print("/taverne recruit [on | off] - recruiting: my flags, and the recruiters and candidates heard")
            ns.Print("/taverne who <name> - look a name up in the guild roster")
            ns.Print("/taverne probe - measurements for the plans (list)")
            ns.Print("/taverne gameprobe [on | off | clear] - writes down how the game answers, for the tests; stays on until off")
            ns.Print("/taverne modules [<feature> on | off] - La Taverne's features, on or off (then /reload)")
        end
    end
end
