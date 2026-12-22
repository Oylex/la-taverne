local ADDON, ns = ...
ns.PerfMark("GameProbe")

-- /taverne gameprobe on (dev tool, not for players): writes down how the real game answers, for the
-- fake game the tests run the addon in (tests/sim/game.lua). Turned on once, it stays on (saved)
-- through reloads and characters until /taverne gameprobe off. It only looks: nothing sent, clicked
-- or changed. The results are in LaTaverneDB.gameProbe, on disk after a /reload or a logout.
--
-- Each check runs until it has its answer, then stops:
--   api      which of the game's functions and tables exist (once)
--   widgets  the methods of each kind of frame, the parts each template makes (once)
--   values   what the functions La Taverne reads give back, once per situation (Situation)
--   events   what comes with each game event, SAMPLES times per situation, then not listened to
-- Done again when its number in VERSIONS goes up (raise it when a check here changes: something
-- added to its list, or recorded differently), and all of them when the game's build changes (the
-- last build's answers are kept in prev, to compare).
--
-- Private: a text is written down as its length only ("string(12)"), never what it says, except
-- where a call below asks for it (show). A value the game hides from addons is written "secret".
local VERSIONS = { api = 1, widgets = 2, values = 1, events = 1 }

local GameProbe = ns.NewModule("GameProbe")

local SAMPLES = 2       -- of an event, in each situation
local SETTLE = 1.5      -- seconds in a situation before its values are read
local STEP = 0.05       -- seconds between two calls (never all in one frame)
local LOOK = 3          -- seconds between two looks at the situation

-- The game's names the addon may read: .luacheckrc's read_globals (the tests check they match).
GameProbe.NAMES = [[
    AddonCompartmentFrame Ambiguate BackdropTemplateMixin BetterDate BugGrabber ButtonFrameTemplate_HideAttic
    ButtonFrameTemplate_HideButtonBar ButtonFrameTemplate_HidePortrait ButtonFrameTemplate_ShowAttic
    ButtonFrameTemplate_ShowPortrait CANCEL CHAT_GUILD_GET CHAT_TIMESTAMP_FORMAT CLASS_ICON_TCOORDS
    C_AddOnProfiler C_AddOns C_BattleNet C_ChatInfo C_ClassColor C_Club C_DateAndTime C_EventUtils
    C_FriendList C_GuildInfo C_Item C_LFGList C_Map C_PartyInfo C_QuestLog C_RestrictedActions C_SkillInfo
    C_Spell C_Texture C_Timer C_TradeSkillUI C_XMLUtil CanEditGuildInfo CanGuildInvite CanViewOfficerNote
    ChangeChatColor ChatFontNormal ChatFrame1 ChatFrameMixin ChatFrameUtil ChatFrame_AddMessageEventFilter
    ChatFrame_MessageEventHandler ChatFrame_OnEvent ChatFrame_RemoveChannel ChatFrame_SendTell ChatTypeInfo
    ClearOverrideBindings CopyTable CreateAtlasMarkup CreateDataProvider CreateFrame CreateFramePool
    CreateFromMixins CreateScrollBoxListLinearView CreateUnsecuredRegionPoolInstance CreateVector2D
    DEFAULT_CHAT_FRAME ERR_ALREADY_IN_GROUP_S ERR_DECLINE_GROUP_S Enum EventRegistry FlashClientIcon
    FriendsFrame GUILD GameFontHighlight GameTime_GetFormattedTime GameTooltip GameTooltip_AddErrorLine
    GameTooltip_Hide GameTooltip_SetTitle GetAddOnMemoryUsage GetAddOnMetadata GetBindingKey GetBindingText
    GetBuildInfo GetCVar GetCVarBool GetChannelDisplayInfo GetChannelName GetChatTimestampFormat
    GetChatWindowInfo GetCurrentBindingSet GetCurrentKeyBoardFocus GetCursorPosition
    GetFramesRegisteredForEvent GetGameTime GetGuildEventInfo GetGuildInfo GetGuildInfoText
    GetGuildRosterInfo GetGuildRosterLastOnline GetGuildRosterShowOffline GetInstanceInfo GetItemInfo
    GetLocale GetNormalizedRealmName GetNumDisplayChannels GetNumGroupMembers GetNumGuildEvents
    GetNumGuildMembers GetNumSavedInstances GetNumSavedWorldBosses GetPlayerLink GetRealmName
    GetSavedInstanceEncounterInfo GetSavedInstanceInfo GetSavedWorldBossInfo GetServerTime GetSubZoneText
    GetTime GetUnitName GetZoneText GuildControlGetNumRanks GuildControlGetRankName GuildRoster
    ITEM_QUALITY_COLORS InCombatLockdown InputIconTextureSetUtility InputUtil InterfaceOptions_AddCategory
    InviteUnit IsAddOnLoaded IsAltKeyDown IsControlKeyDown IsInGroup IsInGuild IsInInstance IsInRaid
    IsMouseButtonDown IsPlayerSpell IsResting IsShiftKeyDown JoinTemporaryChannel LEVEL
    LE_PARTY_CATEGORY_HOME LOCALIZED_CLASS_NAMES_MALE LeaveChannelByName LibStub MAX_WOW_CHAT_CHANNELS
    MapCanvasDataProviderMixin MapCanvasPinMixin MapWiseAPI MenuUtil Mixin NUM_CHAT_WINDOWS OpenMapAPI
    OpenMapDB OpenWorldMap PlaySound QueryGuildEventLog QuestDifficultyColors RAID_CLASS_COLORS ReloadUI
    RemoveChatWindowChannel RequestRaidInfo RunNextFrame SOUNDKIT SaveBindings ScrollBoxConstants ScrollUtil
    SendChatMessage SendWho SetBinding SetItemRef SetOverrideBindingClick SetPortraitToTexture Settings
    StaticPopup_Hide TimeUtil TooltipDataProcessor UIDropDownMenu_Initialize UIFrameFadeIn UIParent
    UISpecialFrames UNKNOWNOBJECT UninviteUnit UnitAffectingCombat UnitClass UnitExists UnitFactionGroup
    UnitFullName UnitGUID UnitGroupRolesAssigned UnitInParty UnitInRaid UnitIsAFK UnitIsFriend
    UnitIsGroupAssistant UnitIsGroupLeader UnitIsPlayer UnitIsUnit UnitLevel UnitName UpdateAddOnMemoryUsage
    date debugprofilestop debugstack format geterrorhandler hooksecurefunc issecrettable issecretvalue
    seterrorhandler strsplit strtrim time tinsert tremove wipe
]]

-- The situations worth having (the status lists the missing ones). Others are recorded too.
local WANTED = { "city", "world", "world+group", "world+combat", "dungeon", "dungeon+combat", "dungeon+boss" }
local EXTRA = { "raid", "raid+combat", "raid+boss", "battleground", "battleground+combat" }

-- Every event La Taverne listens to (Core.lua) is watched, and these.
local EVENTS = { "ENCOUNTER_START", "ENCOUNTER_END", "PARTY_INVITE_REQUEST", "GROUP_JOINED", "GROUP_LEFT", "READY_CHECK",
    "ZONE_CHANGED", "PLAYER_UPDATE_RESTING", "CHANNEL_UI_UPDATE", "CHAT_MSG_CHANNEL_JOIN", "CHAT_MSG_PARTY",
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "WHO_LIST_UPDATE", "GUILD_EVENT_LOG_UPDATE", "FRIENDLIST_UPDATE" }

local KINDS = { "Frame", "Button", "CheckButton", "EditBox", "ScrollFrame", "StatusBar", "Slider", "Cooldown",
    "ScrollingMessageFrame", "GameTooltip" }
local TEMPLATES = {
    { "Frame", "BackdropTemplate" }, { "Frame", "ButtonFrameTemplate" }, { "Button", "UIPanelButtonTemplate" },
    { "Button", "UIPanelCloseButton" }, { "CheckButton", "UICheckButtonTemplate" }, { "CheckButton", "UIRadioButtonTemplate" },
    { "EditBox", "InputBoxTemplate" }, { "ScrollFrame", "UIPanelScrollFrameTemplate" }, { "Cooldown", "CooldownFrameTemplate" },
    { "Frame", "WowScrollBoxList" }, { "EventFrame", "MinimalScrollBar" },
}

-- The functions read: { name, arguments... }; show: what its texts say may be written down; open: the
-- game blocks it in a fight or on a boss (an error for the player), so it's only asked outside.
local CALLS = {
    { "GetBuildInfo", show = true }, { "GetLocale", show = true }, { "GetTime" }, { "GetServerTime" }, { "GetGameTime" },
    { "UnitName", "player" }, { "UnitFullName", "player" }, { "GetUnitName", "player" }, { "UnitGUID", "player" },
    { "UnitClass", "player", show = true }, { "UnitLevel", "player" }, { "UnitIsAFK", "player" }, { "UnitExists", "player" },
    { "UnitFactionGroup", "player", show = true }, { "UnitAffectingCombat", "player" }, { "UnitIsGroupLeader", "player" },
    { "UnitGroupRolesAssigned", "player", show = true }, { "UnitInParty", "player" }, { "UnitInRaid", "player" },
    { "UnitExists", "target" }, { "UnitName", "target" }, { "UnitIsPlayer", "target" }, { "UnitGUID", "target" },
    { "UnitClass", "target", show = true }, { "UnitLevel", "target" }, { "UnitIsFriend", "player", "target" },
    { "UnitExists", "party1" }, { "UnitName", "party1" }, { "UnitGUID", "party1" }, { "UnitClass", "party1", show = true },
    { "UnitLevel", "party1" }, { "UnitIsAFK", "party1" }, { "UnitGroupRolesAssigned", "party1", show = true },
    { "UnitIsGroupLeader", "party1" }, { "GetGuildInfo", "party1" },
    { "IsInGroup" }, { "IsInRaid" }, { "GetNumGroupMembers" }, { "IsInInstance", show = true }, { "GetInstanceInfo", show = true },
    { "InCombatLockdown" }, { "IsResting" }, { "IsInGuild" }, { "GetGuildInfo", "player" }, { "GetGuildInfoText", open = true },
    { "GetNumGuildMembers" }, { "GetGuildRosterInfo", 1 }, { "GetGuildRosterLastOnline", 1 }, { "GetNumGuildEvents" },
    { "GetGuildEventInfo", 1 }, { "GuildControlGetNumRanks" }, { "CanEditGuildInfo" }, { "CanGuildInvite" },
    { "C_GuildInfo.CanGuildInvite" }, { "C_Club.GetGuildClubId" },
    { "GetChannelName", 1 }, { "GetChannelName", 2 }, { "GetChannelName", 19 }, { "GetChannelName", "NoSuchChannelLT" },
    { "GetNumDisplayChannels" }, { "GetChannelDisplayInfo", 1 }, { "GetChatWindowInfo", 1 }, { "GetChatWindowInfo", 9 },
    { "C_ChatInfo.InChatMessagingLockdown" }, { "C_FriendList.GetNumIgnores" }, { "C_FriendList.GetNumFriends" },
    { "C_FriendList.GetFriendInfoByIndex", 1 },
    { "GetZoneText", show = true }, { "GetSubZoneText", show = true }, { "C_Map.GetBestMapForUnit", "player" },
    { "C_Map.GetMapInfo", 1429, show = true }, { "C_LFGList.GetAvailableActivities" },
    { "GetCVar", "timeMgrUseLocalTime", show = true }, { "GetCVarBool", "timeMgrUseMilitaryTime" },
    { "C_DateAndTime.GetCurrentCalendarTime" }, { "C_AddOns.IsAddOnLoaded", "LaTaverne" }, { "GetNumSavedInstances" },
    { "InputUtil.IsGamepadUIEnabled" }, { "GetCursorPosition" }, { "GetBindingKey", "LATAVERNE_TOGGLE", show = true },
}

-- Writing down ----------------------------------------------------------------------------------

local function Hidden(v)
    if issecretvalue and issecretvalue(v) then return "secret" end
    if issecrettable and type(v) == "table" and issecrettable(v) then return "secret table" end
end

-- A value as it's kept: numbers and yes / no as they are, a text's length, a table's fields.
local function Describe(v, show, depth)
    local hidden = Hidden(v)
    if hidden then return hidden end
    local t = type(v)
    if t == "number" or t == "boolean" then return v end
    if t == "nil" then return "nil" end
    if t == "string" then return show and v:sub(1, 60) or format("string(%d)", #v) end
    if t ~= "table" then return t end
    if type(rawget(v, 0)) == "userdata" then return "frame" end
    if (depth or 0) >= 2 then return "table" end
    local out, n = {}, 0
    for k, x in pairs(v) do
        if Hidden(k) then return "table with secret keys" end
        n = n + 1
        -- (a list: its first two, and how many)
        if type(k) == "string" and n <= 40 or type(k) == "number" and k <= 2 then out[k] = Describe(x, show, (depth or 0) + 1) end
    end
    out["#"] = n
    return out
end

local function DescribeAll(show, ...)
    local out = {}
    for i = 1, math.min(select("#", ...), 24) do out[i] = Describe((select(i, ...)), show) end
    out.n = select("#", ...)
    return out
end

local function Find(path)
    local v = _G
    for part in path:gmatch("[^%.]+") do
        if type(v) ~= "table" then return nil end
        v = v[part]
    end
    return v
end

-- The names in a table, sorted, in one text.
local function Names(t)
    local list = {}
    for k in pairs(t) do if type(k) == "string" then list[#list + 1] = k end end
    table.sort(list)
    return table.concat(list, " ")
end

-- What's saved ------------------------------------------------------------------------------------

local function Build()
    local version, build = GetBuildInfo()
    return tostring(version) .. " (" .. tostring(build) .. ")"
end

local function Store() return ns.db.gameProbe end

-- The checks whose number went up lose their answers; a new build: all of them, the old ones in prev.
local function Prepare()
    local p = Store()
    local build = Build()
    if p.build ~= build then
        if p.build and p.checks then p.prev = { build = p.build, checks = p.checks } end
        p.build, p.checks = build, {}
    end
    p.checks = p.checks or {}
    for key, v in pairs(VERSIONS) do
        if not p.checks[key] or p.checks[key].v ~= v then p.checks[key] = { v = v, data = {} } end
    end
end

local function Check(key) return Store().checks[key] end

-- The situation ---------------------------------------------------------------------------------------

local PLACES = { party = "dungeon", raid = "raid", pvp = "battleground", arena = "arena", scenario = "scenario" }
local encounter = false

local function Situation()
    local inside, kind = IsInInstance()
    local place = inside and (PLACES[kind] or "instance") or (IsResting() and "city" or "world")
    local locked = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown and C_ChatInfo.InChatMessagingLockdown()
    if Hidden(locked) or locked or encounter then return place .. "+boss" end
    if InCombatLockdown() then return (inside and place or "world") .. "+combat" end
    if not inside and IsInGroup() then return "world+group" end
    return place
end

-- The checks --------------------------------------------------------------------------------------------

local function CheckApi(data)
    for name in GameProbe.NAMES:gmatch("%S+") do
        local v = _G[name]
        data[name] = type(v)
        if type(v) == "table" and (name:match("^C_") or name:match("Util$") or name == "EventRegistry" or name == "Settings") then
            data[name] = "table: " .. Names(v)
        end
    end
    for _, name in ipairs({ "SendAddonMessageResult", "AddOnRestrictionType", "ClubStreamType", "ClubType", "UIMapType" }) do
        data["Enum." .. name] = Describe(Enum and Enum[name])
    end
end

local function Methods(w)
    local meta = getmetatable(w)
    local index = meta and meta.__index
    return type(index) == "table" and Names(index) or "?"
end

local function Parts(w)
    local out = {}
    for k, v in pairs(w) do
        if type(k) == "string" then out[k] = type(v) == "table" and v.GetObjectType and v:GetObjectType() or type(v) end
    end
    return out
end

-- (methods the game wrote in Lua are on the frame itself: a ScrollingMessageFrame's AddMessage)
local function AllMethods(w)
    local own = {}
    for k, v in pairs(w) do if type(v) == "function" then own[k] = v end end
    return Methods(w) .. " " .. Names(own)
end

local function CheckWidgets(data)
    local frame
    for _, kind in ipairs(KINDS) do
        local ok, w = pcall(CreateFrame, kind)
        data[kind] = ok and AllMethods(w) or "can't be made"
        if ok then
            if w.SetAutoFocus then w:SetAutoFocus(false) end -- (a text box: never takes the keyboard)
            w:Hide()
            frame = frame or w
        end
    end
    local group = frame:CreateAnimationGroup()
    data.FontString, data.Texture = Methods(frame:CreateFontString()), Methods(frame:CreateTexture())
    data.AnimationGroup, data.Animation = Methods(group), Methods(group:CreateAnimation("Alpha"))
    data.MaskTexture = Methods(frame:CreateMaskTexture())
    for _, name in ipairs({ "MapCanvasPinMixin", "MapCanvasDataProviderMixin", "BackdropTemplateMixin", "ChatFrameMixin",
        "WorldMapFrame", "AddonCompartmentFrame", "GameTooltip", "ChatFrame1", "CommunitiesFrame" }) do
        local t = _G[name]
        data["own " .. name] = type(t) == "table" and Names(t) or type(t)
    end
    for _, t in ipairs(TEMPLATES) do
        local ok, w = pcall(CreateFrame, t[1], nil, UIParent, t[2])
        if ok and w.SetAutoFocus then w:SetAutoFocus(false) end
        if ok then w:Hide() end
        data["template " .. t[2]] = ok and Parts(w) or "can't be made"
    end
    if CreateScrollBoxListLinearView then data["list view"] = Names(CreateScrollBoxListLinearView()) end
    if CreateDataProvider then data["data provider"] = Names(CreateDataProvider({})) end
end

-- Once each, out of a fight (a frame made from a template can be refused in one).
local function RunOnce()
    if InCombatLockdown() then return end
    for key, fn in pairs({ api = CheckApi, widgets = CheckWidgets }) do
        local c = Check(key)
        if not c.done then
            local ok, err = pcall(fn, c.data)
            c.done, c.err = true, not ok and tostring(err) or nil
        end
    end
end

local function Missing(list)
    local out, values = {}, Check("values").data
    for _, s in ipairs(list) do
        local data = values[s]
        if not (data and data.done) then
            out[#out + 1] = s
        elseif s:match("^dungeon") and data.waits and data.waits.party1 then
            out[#out + 1] = s .. " with a group" -- (seen alone: what the game says of the others isn't known)
        end
    end
    return out
end

-- A situation's values are all there: said once.
local function SayDone(situation)
    local missing = Missing(WANTED)
    ns.Print(format("game probe: \"%s\" is complete. /reload or log out to save it, then it's ready to be looked at. %s", situation,
        #missing > 0 and "Still to see: " .. table.concat(missing, ", ") .. "." or "Everything needed is seen."))
end

-- Nobody there (no target, no party): its calls wait for someone, the rest is done meanwhile.
local function NobodyAt(call)
    for i = 2, #call do
        if call[i] == "target" or call[i] == "party1" then
            local there = UnitExists(call[i])
            if not Hidden(there) and not there then return call[i] end
        end
    end
end

local function Answer(call, ok, ...)
    if not ok then return "error: " .. (Hidden((...)) or tostring((...))) end
    return DescribeAll(call.show, ...)
end

-- The calls not made yet in this situation, one every STEP; stops when the situation changes (the
-- rest the next time).
local reading = false
local asking -- the call being made: the one the game blocks, if it does
local function ReadValues(situation)
    local c = Check("values")
    local data = c.data[situation] or {}
    if reading then return end
    if data.done then
        local someone = false
        for unit in pairs(data.waits or {}) do
            local there = UnitExists(unit)
            if Hidden(there) or there then someone = true end
        end
        if not someone then return end
    end
    c.data[situation] = data
    local hadNoGroup = data.done and situation:match("^dungeon") and data.waits and data.waits.party1
    data.waits = nil
    reading = true
    local i = 0
    local function Next()
        if not Store().on or Situation() ~= situation then reading = false return end
        i = i + 1
        local call = CALLS[i]
        if not call then
            -- (done before: only the calls that waited for a target or a party were made now; said for the party)
            local first = not data.done
            data.done, reading = true, false
            if first or hadNoGroup and not (data.waits and data.waits.party1) then SayDone(situation) end
            return
        end
        local args = {}
        for a = 2, #call do args[#args + 1] = tostring(call[a]) end
        local key = call[1] .. "(" .. table.concat(args, ", ") .. ")"
        local nobody = data[key] == nil and NobodyAt(call)
        if nobody then
            data.waits = data.waits or {}
            data.waits[nobody] = true
        elseif data[key] == nil then
            local fn = Find(call[1])
            local blocked = Store().blocked and Store().blocked[key]
            if (call.open or blocked) and ns.Guild:Restricted() then
                data[key] = "not asked: blocked by the game now"
            elseif type(fn) ~= "function" then
                data[key] = "no such function"
            else
                asking = key
                data[key] = Answer(call, pcall(fn, select(2, unpack(call))))
                asking = nil
            end
        end
        C_Timer.After(STEP, Next)
    end
    Next()
end

-- Events ------------------------------------------------------------------------------------------------

local eventFrame
local here -- the situation now
local started = 0

local function Samples(event, situation)
    local data = Check("events").data
    data[event] = data[event] or {}
    data[event][situation] = data[event][situation] or {}
    return data[event][situation]
end

-- Listens only to the events with an answer missing in this situation.
local function ListenHere()
    local names, seen = ns.EventNames(), {}
    for _, e in ipairs(EVENTS) do names[#names + 1] = e end
    for _, event in ipairs(names) do
        if not seen[event] then
            seen[event] = true
            local data = Check("events").data[event]
            local have = data and data[here] and #data[here] or 0
            if have < SAMPLES then
                if not pcall(eventFrame.RegisterEvent, eventFrame, event) then Check("events").data[event] = { refused = true } end
            else
                eventFrame:UnregisterEvent(event)
            end
        end
    end
end

-- A call of mine the game blocked: its name kept, and never made again in a fight.
local function OnBlocked(addon)
    if addon ~= ADDON or not asking then return end
    Store().blocked = Store().blocked or {}
    Store().blocked[asking] = here
end

local function OnEvent(_, event, ...)
    local list = Samples(event, here)
    if #list < SAMPLES then
        local sample = DescribeAll(event:match("^ADDON_ACTION") ~= nil, ...)
        sample.at = math.floor((GetTime() - started) * 100) / 100 -- (seconds since login: their order and gaps)
        list[#list + 1] = sample
    end
    if #list >= SAMPLES then eventFrame:UnregisterEvent(event) end
end

local function Look()
    if not Store().on then return end
    RunOnce()
    local now = Situation()
    if now ~= here then
        here = now
        ListenHere()
        C_Timer.After(SETTLE, function() if Store().on and here == now then ReadValues(now) end end)
    elseif not reading then
        ReadValues(now)
    end
end

-- On and off --------------------------------------------------------------------------------------------------

local ticker
local function Begin()
    Prepare()
    if not eventFrame then
        eventFrame = CreateFrame("Frame")
        eventFrame:SetScript("OnEvent", OnEvent)
    end
    here = nil
    ticker = ticker or C_Timer.NewTicker(LOOK, Look)
    Look()
end

local function End()
    if ticker then ticker:Cancel() ticker = nil end
    if eventFrame then eventFrame:UnregisterAllEvents() end
end

local function Status()
    local p = Store()
    if not (p and p.on) then return "game probe: off. /taverne gameprobe on" end
    local missing, extra = Missing(WANTED), Missing(EXTRA)
    local text = #missing > 0 and "still to see: " .. table.concat(missing, ", ") or "everything needed is seen"
    if #extra > 0 then text = text .. "; if it happens: " .. table.concat(extra, ", ") end
    return "game probe: on. " .. text .. ". /reload or log out to save."
end

-- /taverne gameprobe [on | off | clear]: nothing: how far it is.
ns.commands.gameprobe = function(arg)
    arg = strtrim(arg or ""):lower()
    if arg == "on" then
        ns.db.gameProbe = ns.db.gameProbe or {}
        Store().on = true
        Begin()
    elseif arg == "off" then
        if Store() then Store().on = false end
        End()
    elseif arg == "clear" then
        local on = Store() and Store().on
        End()
        ns.db.gameProbe = on and { on = true } or nil
        if on then Begin() end
    end
    ns.Print(Status())
end

function GameProbe:OnLogin()
    started = GetTime()
    ns.On("ADDON_ACTION_BLOCKED", OnBlocked)
    ns.On("ADDON_ACTION_FORBIDDEN", OnBlocked)
    ns.On("ENCOUNTER_START", function() encounter = true if Store() and Store().on then Look() end end)
    ns.On("ENCOUNTER_END", function() encounter = false end)
    ns.On("PLAYER_ENTERING_WORLD", function() encounter = false end)
    ns.On("PLAYER_REGEN_DISABLED", function() if Store() and Store().on then Look() end end)
    if not (Store() and Store().on) then return end
    Begin()
    C_Timer.After(10, function() if Store() and Store().on then ns.Print(Status()) end end)
end
