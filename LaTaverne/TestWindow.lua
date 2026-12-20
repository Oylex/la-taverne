local ADDON, ns = ...
ns.PerfMark("TestWindow")

-- /taverne test (plan 23): one window with a box per test, Run, one result to copy. The result
-- also goes into the next debug report (Dev.lua, Last test run). The ticks are kept
-- (ns.db.dev.testPicks). Typed forms run at once and open the window on the result:
-- /taverne test all, /taverne test chan...
-- The tests are a list here for now; with plan 20 (R4) each module registers its own.
local T = ns.L
local Log = ns.Log
local K -- ns.UIKit, when the window is first built

local TIMEOUT = 15 -- seconds an async test may take before it's marked FAILED

local tests = {} -- in order: { key, label, tip, default, needsName, testModeOnly, run = function(done, name) }

function ns.RegisterTest(def)
    tests[#tests + 1] = def
end

local function Suite(key)
    return function(done)
        ns.TestSuites[key]()
        done("ok")
    end
end

-- Message handlers: how many handlers each message type must have, per scope (1.9.0's code,
-- read 2026-12-18). Code that moves (plan 20, R2 / R3) must keep these: a handler lost means
-- other players' things silently stop showing; one too many does things twice.
local EXPECTED = {
    guild = {
        GCHAT = 2, POS = 1, CALL = 1, CALL_END = 1, DEV_PING = 1, DEV_PONG = 1,
        HANDOVER = 1, HANDOVER_OK = 1, ANNOUNCE = 1, LIST = 1, DELIST = 1, SYNC_REQ = 1, APPLY = 1,
        APPLY_ACK = 1, APPLY_CANCEL = 1, DECIDE = 1, INVITE_REPLY = 1, ROLE_CHANGE = 1,
        INVITING = 1, INVITING_Q = 1, AVAIL = 1, AVAIL_OFF = 1, WHO = 1, HERE = 1, HI = 2,
        PQ = 1, PA = 1, RQ = 1, RA = 1, RCT = 1, RCT_OFF = 1, JOIN = 1, JOIN_OFF = 1,
        RLY = 1, CHAT = 1, RCHAT = 1, RMAP = 1, OMLOC = 1, VA = 1,
        SCH = 1, SCH_SYNC = 1, SCH_SIGN = 1, SCH_ACK = 1,
    },
    ally = {
        CHAT = 1, RCHAT = 1, POS = 1, RMAP = 1, CALL = 1, CALL_END = 1,
        HANDOVER = 1, HANDOVER_OK = 1, ANNOUNCE = 1, LIST = 1, DELIST = 1, SYNC_REQ = 1, APPLY = 1,
        APPLY_ACK = 1, APPLY_CANCEL = 1, DECIDE = 1, INVITE_REPLY = 1, ROLE_CHANGE = 1,
        INVITING = 1, INVITING_Q = 1, AVAIL = 1, AVAIL_OFF = 1,
        PQ = 1, PA = 1, RQ = 1, RA = 1, RCT = 1, RCT_OFF = 1, JOIN = 1, JOIN_OFF = 1,
        RLY = 1, VQ = 1, VA = 1, HI = 1,
        SCH = 1, SCH_SYNC = 1, SCH_SIGN = 1, SCH_ACK = 1,
    },
}

-- The message types each feature handles (all of their handlers, both channels): none expected
-- while that feature is off (/taverne modules). The rest are the core's.
local FEATURE_TYPES = {
    chat = { "GCHAT", "CHAT", "RCHAT" },
    map = { "POS", "RMAP", "OMLOC" },
    groupfinder = { "CALL", "CALL_END", "HANDOVER", "HANDOVER_OK", "ANNOUNCE", "LIST", "DELIST", "SYNC_REQ",
        "APPLY", "APPLY_ACK", "APPLY_CANCEL", "DECIDE", "INVITE_REPLY", "ROLE_CHANGE", "AVAIL", "AVAIL_OFF",
        "SCH", "SCH_SYNC", "SCH_SIGN", "SCH_ACK" },
    professions = { "PQ", "PA", "RQ", "RA" },
    recruiting = { "RCT", "RCT_OFF", "JOIN", "JOIN_OFF" },
    autoinvite = { "INVITING", "INVITING_Q" },
}

-- EXPECTED, with 0 for the types of the features turned off.
local function Expected(scope)
    local want = {}
    for k, n in pairs(EXPECTED[scope]) do want[k] = n end
    for feature, types in pairs(FEATURE_TYPES) do
        if not ns.FeatureOn(feature) then
            for _, k in ipairs(types) do
                if want[k] then want[k] = 0 end
            end
        end
    end
    return want
end

local function HandlersTest(done)
    local counts = ns.Comm:HandlerCounts()
    local bad = 0
    for _, scope in ipairs({ "guild", "ally" }) do
        local have, want = counts[scope] or {}, Expected(scope)
        local keys = {}
        for k in pairs(want) do keys[#keys + 1] = k end
        for k in pairs(have) do if not want[k] then keys[#keys + 1] = k end end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local n, w = have[k] or 0, want[k]
            if not w then
                Log(format("  %s %s: %d handler(s), not declared", scope, k, n))
                bad = bad + 1
            elseif n < w then
                Log(format("  %s %s: %d handler(s), %d expected: LOST", scope, k, n, w))
                bad = bad + 1
            elseif n > 0 and w == 0 then
                Log(format("  %s %s: %d handler(s), its feature is off: STILL ANSWERS", scope, k, n))
                bad = bad + 1
            elseif n > w then
                Log(format("  %s %s: %d handler(s), %d expected: DOUBLED", scope, k, n, w))
                bad = bad + 1
            end
        end
        Log(format("  %s: %d types checked", scope, #keys))
    end
    if bad > 0 then done("FAILED", format("%d message types differ", bad)) else done("ok") end
end

-- Saved variables: every table and setting of Core.lua's defaults is there, with the right type.
local function SavedTest(done)
    local wrong = {}
    local function Walk(defaults, saved, path)
        for k, v in pairs(defaults) do
            local here = saved[k]
            local name = path .. "." .. tostring(k)
            if type(here) ~= type(v) then
                wrong[#wrong + 1] = format("%s is %s, %s expected", name, type(here), type(v))
            elseif type(v) == "table" then
                Walk(v, here, name)
            end
        end
    end
    Walk(ns.DEFAULTS, ns.db, "LaTaverneDB")
    for _, line in ipairs(wrong) do Log("  " .. line) end
    if #wrong > 0 then done("FAILED", format("%d wrong", #wrong)) else done("ok") end
end

-- Error catching: an error raised in a timer must reach the error report.
local function ErrorTest(done)
    if ns.GamepadUI and ns.GamepadUI() and GetCVarBool and GetCVarBool("scriptErrors") then
        done("skipped", "gamepad UI with Lua errors shown: the game keeps them, not La Taverne")
        return
    end
    local before = ns.Errors:Count()
    C_Timer.After(0, function() error("La Taverne test error (test window, " .. date("%H:%M:%S") .. ")") end)
    C_Timer.After(1, function()
        if ns.Errors:Count() > before then
            done("ok", "the test error is in the error report")
        else
            done("FAILED", "the error report didn't get it")
        end
    end)
end

local function ChannelTest(done)
    local from = #ns.log
    ns.TestSuites.chan()
    C_Timer.After(3.5, function()
        for i = from + 1, #ns.log do
            if ns.log[i]:find("^RECV") then
                done("ok", "its own message came back")
                return
            end
        end
        done("FAILED", "no message came back")
    end)
end

local function PingTest(done)
    local heard = {}
    ns.OnTestPong = function(sender) heard[#heard + 1] = sender end
    local sent = ns.Comm:Send("DEV_PING", { text = "test window" })
    if not sent then
        ns.OnTestPong = nil
        done("FAILED", "test channel not ready")
        return
    end
    C_Timer.After(10, function()
        ns.OnTestPong = nil
        Log("  answered: " .. (#heard > 0 and table.concat(heard, ", ") or "nobody"))
        done("ok", format("%d tester(s) answered", #heard))
    end)
end

local function WhoTest(done, name)
    if ns.TestWho(name) then done("ok") else done("FAILED", "not found in the roster") end
end

local function AskTest(done, name)
    if ns.Vouch:AskAbout(name) then
        done("ok", "asked: the answer shows on the Alliance tab")
    else
        done("skipped", "no Guild Alliance: nobody to ask")
    end
end

local function InviteTest(done, name)
    ns.TestInvite(name)
    done("ok", "did the other player get an invite?")
end

for _, def in ipairs({
    { key = "env", label = T["Game version"], run = Suite("env"), default = true },
    { key = "api", label = T["Game functions"], run = Suite("api"), default = true },
    { key = "names", label = T["Names"], run = Suite("names"), default = true },
    { key = "guild", label = T["Real guild"], run = Suite("guild"), default = true },
    { key = "ui", label = T["UI templates"], run = Suite("ui"), default = true },
    { key = "chan", label = T["Hidden channel"], run = ChannelTest, default = true },
    { key = "lfg", label = T["Dungeon names"], run = Suite("lfg"), default = false,
      tip = T["The game's own list of dungeons, in its language. Long."] },
    { key = "errors", label = T["Error catching"], run = ErrorTest, default = true,
      tip = T["Raises an error in a timer and checks the error report got it (it stays in the report)."] },
    { key = "handlers", label = T["Message handlers"], run = HandlersTest, default = true,
      tip = T["Each message type has the code it needs to answer, once: none lost, none doubled."] },
    { key = "saved", label = T["Saved variables"], run = SavedTest, default = true,
      tip = T["Every setting La Taverne saves is there, with the right type."] },
    { key = "ping", label = T["Test channel ping"], run = PingTest, default = true, testModeOnly = true,
      tip = T["Pings the other testers and lists who answered in 10 seconds."] },
    { key = "who", label = T["Find in the real roster"], run = WhoTest, needsName = true, default = false },
    { key = "ask", label = T["Ask the allied guilds"], run = AskTest, needsName = true, default = false,
      tip = T["Vouching test: each allied guild is asked whether this player is one of theirs. A member online answers from their roster."] },
    { key = "invite", label = T["Send a group invite"], run = InviteTest, needsName = true, default = false,
      tip = T["Sends a real group invite to that player."] },
}) do
    ns.RegisterTest(def)
end

-- Running ----------------------------------------------------------------------------------

local window
local running

local function Picked(def)
    local picks = ns.db.dev.testPicks
    if picks and picks[def.key] ~= nil then return picks[def.key] end
    return def.default
end

local function SkipReason(def, name)
    if def.testModeOnly and not ns.Guild:IsSandbox() then return "test mode only" end
    if def.needsName and (not name or name == "") then return "no player name" end
end

-- Pads a label to a column by characters, not bytes (French labels have accents).
local function Pad(label)
    local _, chars = label:gsub("[^\128-\191]", "")
    return label .. string.rep(" ", math.max(1, 28 - chars))
end

-- Runs the given tests in order (async ones wait), then calls finish(resultText).
local function Run(list, name, finish)
    if running then
        ns.Print(T["Tests are already running."])
        return
    end
    running = true
    local from = #ns.log
    local summary = {}
    Log("LaTaverne", ns.version, "test run", date("%Y-%m-%d %H:%M:%S"))
    local i = 0
    local function Next()
        i = i + 1
        local def = list[i]
        if not def then
            running = false
            local out = { format("La Taverne %s test run, %s", tostring(ns.version), date("%Y-%m-%d %H:%M:%S")) }
            for _, line in ipairs(summary) do out[#out + 1] = line end
            out[#out + 1] = ""
            out[#out + 1] = "Details:"
            for j = from + 1, #ns.log do out[#out + 1] = ns.log[j] end
            local text = table.concat(out, "\n")
            ns.lastTestRun = text
            finish(text)
            return
        end
        local why = SkipReason(def, name)
        if why then
            summary[#summary + 1] = Pad(def.label) .. "skipped (" .. why .. ")"
            Next()
            return
        end
        Log("== " .. def.label .. " ==")
        local finished = false
        local function Done(status, note)
            if finished then return end
            finished = true
            summary[#summary + 1] = Pad(def.label) .. status .. (note and (" - " .. note) or "")
            C_Timer.After(0, Next)
        end
        C_Timer.After(TIMEOUT, function() Done("FAILED", "no answer in " .. TIMEOUT .. " s") end)
        local ok, err = pcall(def.run, Done, name)
        if not ok then Done("FAILED", "error: " .. tostring(err)) end
    end
    Next()
end

-- Window -------------------------------------------------------------------------------------

local function BuildWindow()
    K = ns.UIKit
    local f = CreateFrame("Frame", "LaTaverneTestFrame", UIParent, "ButtonFrameTemplate")
    f:SetSize(860, 540)
    f:SetPoint("CENTER")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
    if f.SetTitle then f:SetTitle(T["La Taverne - tests"]) end
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end
    tinsert(UISpecialFrames, "LaTaverneTestFrame")

    local p = CreateFrame("Frame", nil, f.Inset or f)
    p:SetPoint("TOPLEFT", 8, -8)
    p:SetPoint("BOTTOMRIGHT", -8, 8)

    f.boxes = {}
    local y = -4
    for _, def in ipairs(tests) do
        local cb = K.NewCheckbox(p, def.label, function(self)
            ns.db.dev.testPicks = ns.db.dev.testPicks or {}
            ns.db.dev.testPicks[def.key] = self:GetChecked() and true or false
        end)
        cb:SetPoint("TOPLEFT", 0, y)
        if def.tip then K.WithTooltip(cb, { def.label, def.tip }) end
        cb.def = def
        f.boxes[#f.boxes + 1] = cb
        y = y - 26
    end

    local all = K.NewButton(p, T["Select all / none"], 160)
    all:SetPoint("TOPLEFT", 4, y - 4)
    all:SetScript("OnClick", function()
        local any = false
        for _, cb in ipairs(f.boxes) do if not cb:GetChecked() then any = true end end
        ns.db.dev.testPicks = ns.db.dev.testPicks or {}
        for _, cb in ipairs(f.boxes) do
            cb:SetChecked(any)
            ns.db.dev.testPicks[cb.def.key] = any
        end
    end)

    local nameLabel = K.NewLabel(p, T["Player for the last three:"], "GameFontNormalSmall")
    nameLabel:SetPoint("TOPLEFT", 4, y - 40)
    local nameBox = K.NewInput(p, 170, 60)
    nameBox:SetPoint("TOPLEFT", 10, y - 58)
    K.SetPlaceholder(nameBox, T["Firstname Lastname"])
    local target = K.NewButton(p, T["Fill with my target"], 140)
    target:SetPoint("LEFT", nameBox, "RIGHT", 6, 0)
    target:SetScript("OnClick", function()
        if UnitIsPlayer("target") then nameBox:SetText(ns.FullName("target")) end
    end)
    f.nameBox = nameBox

    local result = K.NewTextArea(p, 480, 440, 0)
    result:SetPoint("TOPRIGHT", 0, 0)
    result:SetPoint("BOTTOM", 0, 36)
    f.result = result

    local runButton = K.NewButton(p, T["Run"], 120)
    runButton:SetPoint("BOTTOMLEFT", result, "BOTTOMLEFT", 0, -32)
    local copy = K.NewButton(p, T["Copy"], 120)
    copy:SetPoint("LEFT", runButton, "RIGHT", 8, 0)
    copy:SetScript("OnClick", function()
        result.edit:SetFocus()
        result.edit:HighlightText()
    end)
    local hint = K.NewLabel(p, T["Copy selects it all: then Ctrl+C. The result also goes into the next debug report."], "GameFontDisableSmall")
    hint:SetPoint("LEFT", copy, "RIGHT", 10, 0)
    hint:SetPoint("RIGHT", p, "RIGHT", -4, 0)
    hint:SetJustifyH("LEFT")

    function f:Refresh()
        for _, cb in ipairs(self.boxes) do
            cb:SetChecked(Picked(cb.def))
            local off = cb.def.testModeOnly and not ns.Guild:IsSandbox()
            cb:SetEnabled(not off)
            cb.Text:SetText(cb.def.label .. (off and (" |cff808080(" .. T["test mode only"] .. ")|r") or ""))
        end
    end

    function f:Open(text)
        if text then self.result.edit:SetText(text) end
        self:Refresh()
        self:SetShown(true)
    end

    runButton:SetScript("OnClick", function()
        local list = {}
        for _, cb in ipairs(f.boxes) do if cb:GetChecked() then list[#list + 1] = cb.def end end
        if #list == 0 then return end
        result.edit:SetText(T["Running..."])
        Run(list, strtrim(nameBox:GetText() or ""), function(text) result.edit:SetText(text) end)
    end)

    f:Hide()
    return f
end

local function Window()
    if not window then window = BuildWindow() end
    return window
end

ns.commands.test = function(arg)
    arg = strtrim((arg or ""):lower())
    if arg == "" then
        local w = Window()
        if w:IsShown() then w:Hide() else w:Open() end
        return
    end
    local list = {}
    for _, def in ipairs(tests) do
        if (arg == "all" and def.default and not def.needsName) or def.key == arg then list[#list + 1] = def end
    end
    if #list == 0 then
        local keys = {}
        for _, def in ipairs(tests) do keys[#keys + 1] = def.key end
        ns.Print("unknown test '" .. arg .. "' - use all, " .. table.concat(keys, ", ") .. ", or nothing for the window")
        return
    end
    local w = Window()
    w:Open(T["Running..."])
    Run(list, strtrim(w.nameBox:GetText() or ""), function(text) w:Open(text) end)
end
