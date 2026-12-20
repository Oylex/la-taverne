-- /taverne testguild (and /taverne dev): test guild mode, a simulated guild for testing without
-- touching the real one. /taverne debug: the one report.
local ADDON, ns = ...
ns.PerfMark("Dev")
local L = ns.Log

local function q(v) return "[" .. tostring(v) .. "]" end

-- Test guild mode's state, as lines (the debug report's Test guild section, /taverne testguild status).
function ns.TestGuildStatusLines()
    local dev = ns.db.dev
    local lines = { "me " .. q(ns.FullName("player")) }
    if dev.sandbox then
        lines[#lines + 1] = "test guild: ON (nothing is sent to the real guild)"
        lines[#lines + 1] = format("test channel %s, ready %s%s", tostring(ns.Comm:GetChannelName()),
            ns.Comm:IsReady() and "yes" or "no", ns.Comm:JoinFailed() and " (join FAILED - wrong password or banned)" or "")
        lines[#lines + 1] = "fake guild " .. q(dev.guildName)
        lines[#lines + 1] = "fake guild info " .. q(dev.infoText)
        local names = {}
        for _, entry in pairs(dev.roster) do names[#names + 1] = entry.name end
        table.sort(names)
        lines[#lines + 1] = format("fake roster (me + %d): %s", #names, #names > 0 and table.concat(names, ", ") or "nobody else")
    else
        lines[#lines + 1] = "test guild: OFF (real guild)"
        lines[#lines + 1] = format("guild %s, roster %s", q(ns.Guild:GetName()), tostring(ns.Guild:GetRosterCount()))
    end
    local s = ns.Comm.stats
    lines[#lines + 1] = format("messages sent %d, received %d, rejected %d", s.sent, s.received, s.rejected)
    return lines
end

local function Status()
    wipe(ns.log)
    L("LaTaverne", ns.version, "test guild status", date("%Y-%m-%d %H:%M:%S"))
    for _, line in ipairs(ns.TestGuildStatusLines()) do L(line) end
    ns.ShowCopyWindow()
end

-- Switching test mode on or off: asked first, then La Taverne reloads. My group, availability,
-- auto-invite and map position are saved per character, not per mode: they would follow me to
-- the other side (a test group answered to the real guild at the next login there). So they're
-- ended first, on the side I'm leaving, so that side stops showing them. The reload clears
-- the rest: other players' groups and dots, the queues, the channels.
local function EndForSwitch()
    if ns.Groups:GetMine() then ns.Groups:Delist() end
    ns.Players:Stop()
    ns.Invites:Stop()
    if ns.AllyMap.StopSharing then ns.AllyMap:StopSharing() end
    if ns.Calls then ns.Calls:Stop() end
    -- (my relay jobs: handed over now, not lost when the channels are left)
    if ns.Relay and ns.Relay.HandOver then ns.Relay:HandOver() end
end

-- Two steps. The game only lets a reload come from the player's click (ReloadUI is protected),
-- and that click reloads at once: messages sent in it were lost in the queues. So:
-- 1. the question; Continue ends my things and sends them;
-- 2. a second popup waits until nothing is left to send (at most WAIT_MAX seconds), then leaves
--    the channels (a reload keeps them otherwise), saves the new mode and shows Reload: a secure
--    button running the /reload macro, laid over the popup's button.
-- Secure buttons can't be shown or hidden in combat: no switching then, and combat starting
-- closes the popups (then /reload finishes it, if step 1 was done).
local ASK, DIALOG = "LaTaverneConfirm_switchTestMode", "LaTaverneConfirm_switchTestModeReload"
local WAIT_MIN, WAIT_MAX = 0.5, 6
local ready                      -- step 2: everything went out, Reload is showing
local prepared                   -- step 1 done (the mode is switched once ready)
local reloadButton

local function ReloadButton()
    if reloadButton then return reloadButton end
    local b = CreateFrame("Button", "LaTaverneReloadButton", UIParent, "SecureActionButtonTemplate, UIPanelButtonTemplate")
    b:SetSize(120, 24)
    b:SetFrameStrata("FULLSCREEN_DIALOG") -- above the popup, even once a click raises it
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "/reload")
    b:RegisterForClicks("AnyUp", "AnyDown") -- the secure action picks the one the game uses
    b:SetText(ns.L["Reload"])
    b:Hide()
    b:SetScript("PreClick", function()
        -- If the reload didn't happen, say how to finish.
        C_Timer.After(2, function() ns.Print(ns.L["Type /reload to finish switching test mode."]) end)
    end)
    reloadButton = b
    return b
end

local function ShowReload(dialog)
    local slot = dialog.buttons and dialog.buttons[1]
    if not slot or InCombatLockdown() then return end
    local b = ReloadButton()
    slot:Hide()
    b:ClearAllPoints()
    b:SetPoint("CENTER", slot, "CENTER")
    b:SetFrameLevel(dialog:GetFrameLevel() + 20)
    b:Show()
end

-- Step 2: wait for the messages, then switch and offer the reload.
local function Prepare(on)
    local T = ns.L
    EndForSwitch()
    prepared, ready = true, false
    ns.ConfirmDialog({
        kind = "switchTestModeReload",
        text = function()
            return ready and T["Done: everything went out. Reload to finish switching test mode."]
                or T["Ending your group, availability and auto-invite on the side you're leaving..."]
        end,
        buttons = { { text = T["Reload"] } },
    })
    local dialog = _G[DIALOG]
    if not dialog then return end
    dialog.buttons[1]:Disable()
    if not dialog.reloadHooked then
        dialog.reloadHooked = true
        dialog:HookScript("OnHide", function()
            if reloadButton and not InCombatLockdown() then reloadButton:Hide() end
            if prepared then ns.Print(T["Type /reload to finish switching test mode."]) end
        end)
    end
    local started = GetTime()
    local function Check()
        local waited = GetTime() - started
        if waited < WAIT_MAX and (waited < WAIT_MIN or ns.Comm:Pending()) then
            C_Timer.After(0.25, Check)
            return
        end
        ns.Comm:LeaveAllChannels()
        ns.db.dev.sandbox = on
        ns.reloadPending = true -- nothing more goes out before the reload
        ready = true
        dialog.buttons[1]:Enable()
        if dialog:IsShown() then ShowReload(dialog) end
    end
    Check()
end

local function SetSandbox(on)
    on = on and true or false
    if (ns.db.dev.sandbox and true or false) == on then
        ns.Print(on and "test mode is already on." or "test mode is already off.")
        return
    end
    if InCombatLockdown() then
        ns.Print(ns.L["Test mode can't be switched during combat."])
        return
    end
    if prepared then
        ns.Print(ns.L["Type /reload to finish switching test mode."])
        return
    end
    local T = ns.L
    ns.ConfirmDialog({
        kind = "switchTestMode",
        text = on and T["Switch to test mode? La Taverne will reload and use the test guild. Your group, your availability and auto-invite end first, so they don't follow you there."]
            or T["Leave test mode? La Taverne will reload and use your REAL guild. Your test group, your availability and auto-invite end first, so they don't reach your real guild."],
        buttons = { { text = T["Continue"], onClick = function() Prepare(on) end }, { text = CANCEL } },
    })
end
ns.SetSandbox = SetSandbox

-- Combat starting: close the popups while the secure button can still be hidden.
ns.On("PLAYER_REGEN_DISABLED", function()
    for _, name in ipairs({ ASK, DIALOG }) do
        local dialog = _G[name]
        if dialog and dialog:IsShown() then dialog:Hide() end
    end
end)


local subcommands = {}

subcommands[""] = Status
subcommands.status = Status

subcommands.on = function()
    SetSandbox(true)
end

subcommands.off = function()
    SetSandbox(false)
end

subcommands.guild = function(arg)
    if arg == "" then
        ns.Print("usage: /taverne dev guild <fake guild name>")
        return
    end
    ns.db.dev.guildName = arg
    ns.Print("fake guild name: " .. arg)
    ns.Alliance:Refresh()
    if ns.MockGuild then ns.MockGuild:Refresh() end
end

subcommands.info = function(arg)
    ns.db.dev.infoText = arg
    ns.Print(arg == "" and "fake guild info cleared" or ("fake guild info: " .. arg))
    ns.Alliance:Refresh()
    if ns.MockGuild then ns.MockGuild:Refresh() end
end

subcommands.add = function(arg)
    if arg == "" then
        ns.Print("usage: /taverne dev add Firstname Lastname")
        return
    end
    ns.db.dev.roster[ns.NameKey(arg)] = { name = strtrim(arg) }
    ns.Groups:Resync()
    ns.Print("added to the fake roster: " .. strtrim(arg))
end

subcommands.remove = function(arg)
    local key = ns.NameKey(arg)
    if key and ns.db.dev.roster[key] then
        ns.db.dev.roster[key] = nil
        ns.Print("removed from the fake roster: " .. arg)
    else
        ns.Print("not in the fake roster: " .. arg)
    end
end

subcommands.clear = function()
    wipe(ns.db.dev.roster)
    ns.Print("fake roster cleared (only you are left)")
end

subcommands.ping = function(arg)
    local text = arg ~= "" and arg or "ping"
    local sent = ns.Comm:Send("DEV_PING", { text = text })
    L("DEV_PING", q(text), sent and "sent" or "queued (channel not ready yet)")
end

-- A test guild member without La Taverne says a line: the guild relay passes it on to the
-- allied test guilds (two PCs in two test guilds).
subcommands.say = function(arg)
    local name, text = arg:match("^([^:]+):%s*(.+)$")
    if not name or not ns.AllyChat:SendFakeMemberLine(name, text) then
        ns.Print("usage, test mode only: /taverne dev say Firstname Lastname: text (not your own name)")
    end
end

-- A test guild member without La Taverne shares their place through OpenMap, walking a circle
-- around you: the guild relay's map job passes it on to the allied test guilds. Again to stop.
subcommands.walk = function(arg)
    local ok, started = ns.Relay:FakeWalk(arg)
    if not ok then
        ns.Print("usage, test mode only, outside instances: /taverne dev walk Firstname Lastname (again to stop; not your own name)")
    else
        ns.Print((started and "walking around you: " or "stopped: ") .. strtrim(arg))
    end
end

subcommands.expiry = function()
    if ns.Players:DevExpireSoon() then
        ns.Print("availability now ends in 5 min: the popup shows within a few seconds")
    else
        ns.Print("become available first (Je suis disponible...), then try again")
    end
end

-- A made-up open group of any size (2 to 40) in Groups: how this version shows sizes only a later
-- version can post ("Other" with a size). Again with the same size, or 0, removes it.
subcommands.group = function(arg)
    local size, title = arg:match("^(%d+)%s*(.-)$")
    local ok, shown = ns.Groups:FakeGroup(tonumber(size), title ~= "" and title or nil)
    if not ok then
        ns.Print("usage, test mode only: /taverne dev group <size, 2 to 40> [title] (again, or 0, to remove it)")
    else
        ns.Print(shown and ("a fake group of " .. arg .. " is in Groups") or "fake group removed")
    end
end

subcommands.toggle = function()
    SetSandbox(not ns.db.dev.sandbox)
end

local function Help()
    ns.Print("/taverne testguild - test guild mode on or off (asks, then reloads); on | off")
    ns.Print("/taverne testguild status - test guild settings")
    ns.Print("/taverne testguild guild <name> - fake guild name")
    ns.Print("/taverne testguild info <text> - fake guild info text (empty to clear), lines separated by ;")
    ns.Print("/taverne testguild add | remove <Firstname Lastname> - fake roster; clear - empty it")
    ns.Print("/taverne testguild ping [text] - message the other testers, they answer back")
    ns.Print("/taverne testguild say <Firstname Lastname>: <text> - a member without La Taverne says a line (the guild relay passes it on)")
    ns.Print("/taverne testguild walk <Firstname Lastname> - a member without La Taverne shares their place through OpenMap; again to stop")
    ns.Print("/taverne testguild expiry - the availability expiry popup now (be available first)")
    ns.Print("/taverne testguild group <size> [title] - a fake open group of that size (2 to 40); again, or 0, to remove it")
    ns.Print("The same in the test guild window (Test guild button on the main window, in test mode).")
end
subcommands.help = Help

-- /taverne testguild (plan 23): the test guild as its own mode. Nothing after it: switch it.
-- /taverne dev stays as an alias (nothing after it: the status, as before).
local function TestGuildCommand(arg, bare)
    local sub, rest = arg:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "" then sub = bare end
    local handler = subcommands[sub]
    if handler then handler(rest or "") else Help() end
end

ns.commands.testguild = function(arg) TestGuildCommand(arg, "toggle") end

-- La Taverne's features (plan 20), on or off. A feature that's off answers nobody and listens to
-- nothing (Core.lua); its tab and options stay until the Options page offers the switch (R7).
-- For finding what still calls a feature that's off. Takes effect at the next /reload.
ns.commands.modules = function(arg)
    local key, value = strsplit(" ", strtrim(arg or ""):lower(), 2)
    ns.db.modules = ns.db.modules or {}
    if key and key ~= "" then
        local known = false
        for _, k in ipairs(ns.FEATURES) do if k == key then known = true end end
        if not known or (value ~= "on" and value ~= "off") then
            ns.Print("/taverne modules <" .. table.concat(ns.FEATURES, " | ") .. "> on | off")
            return
        end
        -- (off: false, kept; on: nil, the default. Not `value == "off" and false or nil`: always nil)
        if value == "off" then ns.db.modules[key] = false else ns.db.modules[key] = nil end
        if next(ns.db.modules) == nil then ns.db.modules = nil end
        ns.Print(key .. ": " .. value .. " after /reload")
        return
    end
    for _, k in ipairs(ns.FEATURES) do
        local saved = not (ns.db.modules and ns.db.modules[k] == false)
        local now = ns.FeatureOn(k)
        ns.Print(format("%s: %s%s", k, now and "on" or "off",
            saved ~= now and (" (" .. (saved and "on" or "off") .. " after /reload)") or ""))
    end
end
ns.commands.dev = function(arg) TestGuildCommand(arg, "status") end
ns.TestGuildCommand = function(sub, rest) local h = subcommands[sub] if h then h(rest or "") end end

-- Ping / pong between testers, through the real messaging layer.
ns.Comm:On("DEV_PING", function(sender, payload, isSelf)
    if isSelf then return end
    L("PING from", q(sender), q(payload.text))
    ns.Comm:Send("DEV_PONG", { to = sender, text = payload.text })
end)

ns.Comm:On("DEV_PONG", function(sender, payload, isSelf)
    if isSelf or not ns.IsMe(payload.to) then return end
    L("PONG from", q(sender), q(payload.text))
    if ns.MockGuild then ns.MockGuild:AddSystem("PONG from " .. sender) end
    if ns.OnTestPong then ns.OnTestPong(sender) end -- (/taverne test, Test channel ping)
end)

-- /taverne clearcache: forget what La Taverne remembers about other players (vouching evidence,
-- guild rosters saved by my characters, players seen with La Taverne), then reload. Settings,
-- the error report and the allied chat history stay.
ns.commands.clearcache = function()
    ns.ClearCache()
    ns.Print(ns.L["Remembered players forgotten (vouching, guild rosters, players seen). Reloading..."])
    ReloadUI()
end

-- /taverne debug: the one report (plan 23). Everything useful to look into a problem, errors
-- first, in one text to copy. Never the text of chat lines. Its window also holds the recorders:
-- the message log (Record messages, Always record: the same settings as /taverne msglog's window)
-- and the chat watch. Each section in a pcall: one that breaks says so and the rest still comes.
local function Count(t)
    local n = 0
    for _ in pairs(t or {}) do n = n + 1 end
    return n
end

local function DebugText()
    local out = {}
    local function Add(text) out[#out + 1] = text end
    local function Section(title)
        Add("")
        Add("===== " .. title .. " =====")
    end
    local function Try(fn)
        local ok, err = pcall(fn)
        if not ok then Add("(could not read: " .. tostring(err) .. ")") end
    end
    local version, build, _, toc = GetBuildInfo()
    Add(format("La Taverne %s debug report, %s", tostring(ns.version), date("%Y-%m-%d %H:%M:%S")))
    Add(format("Me: %s, guild [%s]%s; game %s (%s, toc %s), %s; gamepad UI %s",
        tostring(ns.FullName("player")), tostring(ns.Guild:GetName()), ns.Guild:IsSandbox() and " (test guild)" or "",
        tostring(version), tostring(build), tostring(toc), GetLocale(), ns.GamepadUI() and "on" or "off"))
    local addons = {}
    for _, name in ipairs({ "GuildUnion", "Chattynator", "OpenMap", "BugSack", "!BugGrabber", "ElvUI", "Prat-3.0" }) do
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
        if loaded then
            local v = C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(name, "Version")
            addons[#addons + 1] = name .. (v and (" " .. v) or "")
        end
    end
    Add("Related addons loaded: " .. (#addons > 0 and table.concat(addons, ", ") or "none"))
    Add(format("Remembered: vouching %d players, guild rosters %d, allied chat lines %d (not listed)",
        Count(ns.db.vouchLedger), Count(ns.db.rosterSnapshots), #(ns.db.allyLog or {})))

    Section("Errors")
    Try(function() Add(ns.Errors:Report()) end)
    if ns.Guild:IsSandbox() then
        Section("Test guild")
        Try(function() for _, line in ipairs(ns.TestGuildStatusLines()) do Add(line) end end)
    end
    Section("Alliance")
    Try(function()
        ns.Alliance.StatusLines(function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            Add(table.concat(parts, " "))
        end)
    end)
    Section("My things")
    Try(function()
        Add(ns.Groups:ListingText())
        Add(ns.Comm:QueueText())
    end)
    Try(function()
        local P = ns.Players
        Add("Available: " .. (P:IsActive() and format("yes%s, %s left", P:IsPaused() and " (paused)" or "",
            P:Remaining() and format("%d min", math.floor(P:Remaining() / 60)) or "no end") or "no"))
    end)
    Try(function()
        local c = ns.Calls and ns.Calls:Mine()
        Add("Zone call: " .. (c and format("%s, %d min left", tostring(c.kind), math.floor((c.ends - GetServerTime()) / 60)) or "none"))
    end)
    Try(function()
        local set = ns.Invites:GetSet()
        Add(format("Auto-invite: %s%s, keyword set %s", ns.Invites:IsActive() and "on" or "off",
            ns.Invites:IsActive() and format(" (%s min left)", tostring(ns.Invites:MinutesLeft())) or "",
            set and format("[%s] (%d keywords)", tostring(set.name), #(set.words or set.keywords or {})) or "none"))
    end)
    Try(function()
        Add(format("Map: sharing my position %s, guild dots %s, allied dots %s", ns.db.allyMap.share and "on" or "off",
            ns.db.allyMap.showGuild and "on" or "off", ns.db.allyMap.showAllies and "on" or "off"))
    end)
    Try(function()
        local R = ns.Recruit
        Add(format("Recruiting: recruiting %s, looking for a guild %s, watching %s", R:IsRecruiting() and "yes" or "no",
            R:GetJoin() and "yes" or "no", R:IsWatching() and "yes" or "no"))
    end)
    Section("Planned groups")
    Try(function()
        local st = ns.Schedule:Stats()
        Add(format("Held %d (mine %d, weekly %d, not confirmed %d, cancelled %d); my sign-ups not acknowledged %d",
            st.held, st.mine, st.weekly or 0, st.unconfirmed, st.cancelled, st.unacked))
    end)
    if ns.Relay and ns.Relay.ReportText then
        Section("Guild relay")
        Try(function() Add(ns.Relay:ReportText()) end)
    end
    Section("Sent")
    Try(function() Add(ns.Comm:SentText()) end)
    if ns.lastTestRun then
        Section("Last test run")
        Add(ns.lastTestRun)
    end
    Section("Message log")
    Try(function()
        if ns.Comm:IsLogging() then
            Add(ns.Comm:LogText({}, {}))
        else
            Add(ns.Comm:UnusualText())
            Add("Not recording. To include the full log: tick Record messages above, let it run a few minutes, then Refresh.")
        end
    end)
    if ns.chatWatchLines and #ns.chatWatchLines > 0 then
        Section("Chat watch")
        for _, line in ipairs(ns.chatWatchLines) do Add(line) end
    end
    return table.concat(out, "\n")
end

ns.commands.debug = function()
    local T = ns.L
    local dev = ns.db.dev
    ns.TextDialog({
        kind = "debug",
        title = T["Debug report"],
        width = 760,
        hint = T["Everything La Taverne can tell about a problem (no chat text). Copy selects it all: then Ctrl+C, and send it to the author."],
        text = DebugText(),
        button = T["Copy"],
        onButton = function()
            ns.SelectTextDialog()
            return false
        end,
        extra = { text = T["Refresh"], fill = DebugText },
        checks = {
            {
                text = T["Record messages"], checked = ns.Comm:IsLogging(),
                onClick = function(on)
                    ns.Comm:SetLogging(on)
                    ns.commands.debug()
                end,
                tooltip = { T["Record messages"],
                    T["Logs every hidden La Taverne message, sent and received, and what happened to it (delivered, held, rejected...). Never what it says."],
                    T["Ticked: the log records now (the last 300 lines, in memory). Unticked: stopped; starting it again starts a new log."] },
            },
            {
                text = T["Always record"], checked = dev.msgLogAlways,
                onClick = function(on)
                    dev.msgLogAlways = on
                    if on and not ns.Comm:IsLogging() then ns.Comm:SetLogging(true) end
                    ns.commands.debug()
                end,
                tooltip = { T["Always record"], T["The log starts on its own at every login and after a /reload (this choice is kept). You get the first messages after logging in, and when something goes wrong the log is already there to copy. It only keeps the last 300 lines, in memory: it costs next to nothing."] },
            },
            {
                text = T["Watch chat"], checked = ns.IsChatWatching(),
                onClick = function(on)
                    if on ~= ns.IsChatWatching() then ns.commands.chatwatch(true) end
                    ns.commands.debug()
                end,
                tooltip = { T["Watch chat"], T["Logs whether chat messages can be read by addons (never their text)."] },
            },
        },
    })
end
