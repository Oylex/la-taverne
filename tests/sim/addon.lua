-- The whole addon in a fake game (game.lua): every page opened and every button clicked with each
-- module off, commands of a module that's off, and several players with the real messages between
-- them. Each scenario returns its failures (empty: passed). Names start with "addon:".
local Game = require("game")

local INFO = "LT:g:Alpha:AL\nLT:g:Beta:BE\nLT:k:secret12"
local FEATURES = { "chat", "groupfinder", "map", "professions", "recruiting", "autoinvite" }

local S = {}

local function Player(net, opts, name, guild, more)
    local o = { name = name, guild = guild, info = INFO, addonDir = opts.addonDir, verbose = opts.trace }
    for k, v in pairs(more or {}) do o[k] = v end
    return Game.New(net, o)
end

-- Every error raised so far, once each, with who raised it.
local function Errors(f, ...)
    for _, g in ipairs({ ... }) do
        local seen = {}
        for _, e in ipairs(g.errors) do
            if not seen[e] and #f < 12 then
                seen[e] = true
                f[#f + 1] = g.name .. ": " .. e
            end
        end
    end
    return f
end

local function Check(f, ok, what) if not ok then f[#f + 1] = what end end

-- Pages and buttons ------------------------------------------------------------------------------

-- Every page of the window, then on each: every visible button hovered, clicked left and right.
-- The Options panel (built once shown), the keys of its list, and a row of that list.
local function OptionsPanel(g)
    g:Call(g.ns.UI.ShowPage, g.ns.UI, "options")
    return g.env.LaTaverneOptionsScroll:GetParent()
end
local function OptionKeys(g)
    local keys = { "#general", "#minimap" }
    for _, key in ipairs(g.ns.FEATURES) do keys[#keys + 1] = key end
    return keys
end
local function OptionRow(panel, key)
    local found
    panel.list:ForEachFrame(function(row, item) if item.key == key then found = row.body end end)
    return found
end

S[#S + 1] = { name = "addon: tutorial: the Group finder's steps point at the list, all the quick calls, all the roles", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local g = Player(net, opts, "Ann Tester", "Alpha")
        g:Login()
        net:Run(60)
        g:Call(g.ns.UI.Toggle, g.ns.UI)
        g:Call(g.ns.UI.ShowPage, g.ns.UI, "browse")
        local p, seen = g.ns.UI:Panel("browse"), 0
        local want = { finder = { p.box, "above" }, ["finder-calls"] = { p.quickAll, "below" }, ["finder-roles"] = { p.rolesAll, "below" } }
        for _, step in ipairs(g.ns.tutorialSteps) do
            local w = want[step.id]
            if w then
                seen = seen + 1
                local target, side = step.target(g.ns.UI)
                Check(f, w[1] and target == w[1] and side == w[2], step.id .. " points at something else, " .. tostring(side))
            end
        end
        Check(f, seen == 3, seen .. " of the 3 steps there")
        return Errors(f, g)
    end }

S[#S + 1] = { name = "addon: Options: a greyed Open button says why", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local g = Player(net, opts, "Ann Tester", "Alpha")
        g:Login()
        net:Run(60)
        g:Call(g.ns.UI.Toggle, g.ns.UI)
        local p = OptionsPanel(g)
        for _, can in ipairs({ true, false }) do
            g.ns.UI.CanOpen = function() return can end
            g:Call(p.OpenPage, p, "recruiting")
            local page = p.pages.recruiting
            g:Call(page.Refresh, page)
            Check(f, page.why and (page.why:GetText() == "") == can, "can open: " .. tostring(can) .. ", says: " .. tostring(page.why and page.why:GetText()))
        end
        return Errors(f, g)
    end }

local function UseEverything(g)
    local ns, net = g.ns, g.net
    ns.db.advanced = true -- (the relay's page)
    g:Call(ns.UI.Toggle, ns.UI)
    local clicks = 0
    local function Sweep(Open)
        g:Call(Open)
        net:Run(1)
        local list = {}
        for i, w in ipairs(g.frames) do list[i] = w end
        for _, w in ipairs(list) do
            if w:IsVisible() then
                for _, script in ipairs({ "OnEnter", "OnLeave" }) do
                    local fn = w:GetScript(script)
                    if fn then g:Call(fn, w) end
                end
                if w:GetScript("OnClick") then
                    clicks = clicks + 1
                    g:Call(w.Click, w)
                    if w:IsVisible() then g:Call(w.Click, w, "RightButton") end
                    g:Call(Open)
                end
            end
        end
        net:Run(1)
    end
    for _, tab in ipairs(ns.tabs) do
        for _, page in ipairs(tab.pages or {}) do
            Sweep(function() ns.UI:ShowPage(page) ns.UI:Refresh() end)
        end
    end
    -- Options: each page of its list.
    local options = OptionsPanel(g)
    for _, key in ipairs(OptionKeys(g)) do
        Sweep(function() ns.UI:ShowPage("options") options:OpenPage(key) end)
    end
    return clicks
end

local COMMANDS = { "help", "autoinvite", "call", "call help", "call cancel", "recruit", "recruit on", "recruit stop", "map",
    "map flash", "recipes", "relay", "debug", "test", "roster", "ally", "modules", "msglog", "who Bob" }

local function EveryPage(label, off, more)
    S[#S + 1] = { name = "addon: every page, button and command, " .. label, once = true,
        run = function(seed, opts)
            local f, net = {}, Game.Net(seed)
            local modules = { autoinvite = true }
            for _, key in ipairs(off) do modules[key] = false end
            -- (a guildmate is there first and relays: my own relay state is "ready", not "relaying")
            local mate, ally = Player(net, opts, "Cam Tester", "Alpha"), Player(net, opts, "Bob Tester", "Beta")
            mate:Login()
            ally:Login()
            net:Run(60)
            local me = Player(net, opts, "Ann Tester", "Alpha", { modules = modules, locale = more and more.locale })
            local missing = {}
            if more and more.locale == "frFR" then
                getmetatable(me.ns.L).__index = function(_, k) missing[k] = true return k end
            end
            me:Login()
            net:Run(60)
            if more and more.party then me:Party({ "Cam Tester", "Bob Tester", "Una Stranger" }, more.party) net:Run(5) end
            if more and more.fight then me:Combat(true) net:Run(5) end
            if more and more.boss then
                me:Dungeon(true)
                net:Run(5)
                me:Boss(true)
                me:Target("A Boss")
                net:Run(5)
            end
            local clicks = UseEverything(me)
            Check(f, clicks > 20, "only " .. clicks .. " buttons clicked: the pages didn't open")
            for _, c in ipairs(COMMANDS) do me:Slash(c) net:Run(1) end
            net:Run(30)
            if more and more.boss then
                -- Over: messages go through again, both ways.
                me:Boss(false)
                net:Run(60)
                local from = #me.sent
                me:Call(function() me.ns.Comm:Send("HERE", {}) end)
                net:Run(20)
                Check(f, #me.sent > from, "nothing is sent any more after the boss")
            end
            if more and more.check then more.check(f, me, missing, mate) end
            return Errors(f, me, mate, ally)
        end }
end

EveryPage("all modules on", {})
for _, key in ipairs(FEATURES) do EveryPage(key .. " off", { key }) end
EveryPage("all modules off", FEATURES)
EveryPage("in a fight", {}, { fight = true })
EveryPage("on a dungeon's boss", {}, { boss = true })
EveryPage("leading a party", {}, { party = "Ann Tester" })
EveryPage("in someone else's party", {}, { party = "Bob Tester" })
EveryPage("on a dungeon's boss with a party", {}, { party = "Ann Tester", boss = true })
EveryPage("in French", {}, { locale = "frFR", check = function(f, _, missing)
    local list = {}
    for k in pairs(missing) do if type(k) == "string" and k:find("%a%a") then list[#list + 1] = k end end
    table.sort(list)
    for i = 1, math.min(#list, 15) do f[#f + 1] = "no French for: " .. list[i] end
end })

-- Options -----------------------------------------------------------------------------------------

-- A widget of the page shown, by its text.
local function Shown(g, text, script)
    for _, w in ipairs(g.frames) do
        if w:IsVisible() and w:GetScript(script or "OnClick") and (w:GetText() == text or w.Text and w.Text:GetText() == text) then return w end
    end
end

-- The example addon (examples/), loaded in this player's game.
local function LoadExample(g, opts)
    local chunk = assert(loadfile(opts.addonDir .. "/../examples/LaTaverne_Example/Example.lua"))
    g:Call(setfenv(chunk, g.env), "LaTaverne_Example", {})
end

S[#S + 1] = { name = "addon: Options, each page opens alone, with its settings", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { autoinvite = true } })
        me:Login()
        net:Run(5)
        me:Call(me.ns.UI.Toggle, me.ns.UI)
        local p = OptionsPanel(me)
        Check(f, p.page == "#general", "Options opens on " .. tostring(p.page))
        for _, key in ipairs(OptionKeys(me)) do
            local row = OptionRow(p, key)
            Check(f, row, key .. ": not in the list")
            if row then me:Call(row:GetScript("OnMouseUp"), row, "LeftButton") end
            Check(f, p.page == key and p.pages[key], key .. ": its name doesn't open its page")
            for other, page in pairs(p.pages) do
                Check(f, page.frame:IsVisible() == (other == key), other .. " with " .. key .. " picked: wrongly shown or hidden")
            end
        end
        -- No section of its own: a button to its tab. The others have settings, no button.
        for _, key in ipairs({ "professions", "recruiting", "autoinvite" }) do
            Check(f, p.pages[key].open, key .. ": no button to its page")
        end
        for _, key in ipairs({ "chat", "map", "groupfinder" }) do
            Check(f, not p.pages[key].open and p.pages[key].height > 100, key .. ": no settings")
        end
        me:Call(p.OpenPage, p, "professions")
        me:Call(p.pages.professions.open.Click, p.pages.professions.open)
        Check(f, not p:IsVisible(), "the button doesn't open Professions")
        -- Back: still on the page picked last.
        OptionsPanel(me)
        Check(f, p.page == "professions" and p.pages.professions.frame:IsVisible(), "Options forgot the page picked")
        return Errors(f, me)
    end }

S[#S + 1] = { name = "addon: Options, What's new and the tutorial: two buttons of one width, or the tutorial's alone", once = true,
    run = function(seed, opts)
        local f = {}
        for _, news in ipairs({ true, false }) do
            local net = Game.Net(seed)
            local me = Player(net, opts, "Ann Tester", "Alpha")
            me:Login()
            net:Run(5)
            if not news then me.ns.WhatsNew.HasAny = function() return false end end
            me:Call(me.ns.UI.Toggle, me.ns.UI)
            OptionsPanel(me)
            local new, replay = Shown(me, "What's new"), Shown(me, "Replay the tutorial")
            Check(f, (new ~= nil) == news, "What's new: wrongly there or missing")
            Check(f, replay, "no Replay the tutorial")
            if new and replay then Check(f, new:GetWidth() == replay:GetWidth(), "not the same width") end
            Errors(f, me)
        end
        return f
    end }

S[#S + 1] = { name = "addon: Options, a module turned off then on shows then hides the reload note", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { professions = false } })
        me:Login()
        net:Run(5)
        me:Call(me.ns.UI.Toggle, me.ns.UI)
        local p = OptionsPanel(me)
        local function Tick(key)
            local row = OptionRow(p, key)
            me:Call(row.check.Click, row.check)
            Check(f, p.page == key, key .. ": its box doesn't open its page")
        end
        local function Note(count, what)
            Check(f, p.reload:IsVisible() == (count > 0) and p.reloadNote:IsVisible() == (count > 0), what .. ": Reload now wrongly shown or hidden")
            if count > 1 then Check(f, p.reloadNote:GetText():find(count, 1, true), what .. ": the note says " .. p.reloadNote:GetText()) end
        end
        local function Says(key, text)
            local note = p.pages[key].note
            Check(f, note:IsShown() == (text ~= nil) and (not text or note:GetText():find(text, 1, true)),
                key .. ": the page says " .. (note:IsShown() and note:GetText() or "nothing"))
        end
        Note(0, "at first")
        Tick("map")
        Note(1, "map off")
        Check(f, OptionRow(p, "map").mark:IsShown() and not OptionRow(p, "chat").mark:IsShown(), "map off: the mark isn't on its row only")
        Says("map", "Turned off at the next reload.")
        Check(f, p.pages.map.height > 100, "map off, still running: its settings are gone")
        me:Call(p.OpenPage, p, "professions")
        Says("professions", "This module is off.")
        Tick("professions")
        Note(2, "map off, professions on")
        Says("professions", "Turned on at the next reload")
        Tick("professions")
        Tick("map")
        Note(0, "both back")
        Says("map", nil)
        Check(f, not OptionRow(p, "map").mark:IsShown(), "map back on: its mark stays")
        return Errors(f, me)
    end }

S[#S + 1] = { name = "addon: Options, the example addon's module: off, then on with its section", once = true,
    run = function(seed, opts)
        local f = {}
        for _, on in ipairs({ false, true }) do
            local net = Game.Net(seed)
            local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { Example_Wave = on } })
            LoadExample(me, opts)
            me:Login()
            me:Fire("ADDON_LOADED", "LaTaverne_Example")
            net:Run(5)
            me:Call(me.ns.UI.Toggle, me.ns.UI)
            local p = OptionsPanel(me)
            local row = OptionRow(p, "Example_Wave")
            Check(f, row and row.name:GetText():find("Example: waves", 1, true), "the example isn't in the list")
            me:Call(p.OpenPage, p, "Example_Wave")
            local box = Shown(me, "A chat line when someone waves")
            Check(f, (box ~= nil) == on, on and "on: its box isn't there" or "off: its box shows")
            if box then
                Check(f, box:GetChecked(), "its box isn't ticked")
                me:Call(box.Click, box)
                Check(f, me.env.LaTaverneExampleDB.chat == false, "its box doesn't change its setting")
            end
            Errors(f, me)
        end
        return f
    end }

S[#S + 1] = { name = "addon: Options, the shortcut box never keeps the keyboard", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        me:Login()
        net:Run(5)
        me:Call(me.ns.UI.Toggle, me.ns.UI)
        local p = OptionsPanel(me)
        local bind
        for _, w in ipairs(me.frames) do
            if w:IsVisible() and w:GetScript("OnKeyDown") and w.Update and w:GetScript("OnClick") then bind = w end
        end
        if not bind then return { "no shortcut box" } end
        local function Waits(on, what)
            Check(f, (bind.waiting or false) == on and bind:IsKeyboardEnabled() == on, what .. (on and ": not waiting for a key" or ": still takes the keys"))
        end
        Waits(false, "page just opened")
        for what, Leave in pairs({
            ["another page picked"] = function() p:OpenPage("map") end,
            ["another tab"] = function() me.ns.UI:ShowPage("alliance") end,
            ["window closed"] = function() me.ns.UI:Toggle() end,
        }) do
            me:Call(bind.Click, bind)
            Waits(true, "clicked")
            me:Call(Leave)
            Waits(false, what)
            if not me.env.LaTaverneFrame:IsVisible() then me:Call(me.ns.UI.Toggle, me.ns.UI) end
            OptionsPanel(me)
            me:Call(p.OpenPage, p, "#general")
            Waits(false, what .. ", then back")
        end
        me:Call(bind.Click, bind)
        net:Run(11)
        Waits(false, "after 10 seconds")
        return Errors(f, me)
    end }

S[#S + 1] = { name = "addon: Options, the preview of allied chat follows its boxes", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        me:Login()
        net:Run(30)
        me:Call(me.ns.UI.Toggle, me.ns.UI)
        local p = OptionsPanel(me)
        me:Call(p.OpenPage, p, "chat")
        local function Line(name)
            for _, text in ipairs(Game.Texts(p.pages.chat.frame)) do
                if text:find(name, 1, true) then return text end
            end
            return ""
        end
        local TagText = me.ns.AllyChat.TagText
        for _, label in ipairs({ "", "Show the lynx on allied messages", "Show the guild tag on allied messages", "Mark players who can't see your answers" }) do
            local box = label ~= "" and Shown(me, label)
            if box then me:Call(box.Click, box) end
            Check(f, label == "" or box, label .. ": no such box")
            Check(f, Line("Doran"):find(TagText("BE", false), 1, true), label .. ": the first line doesn't follow")
            Check(f, Line("Bran"):find(TagText("BE", true), 1, true), label .. ": the second line doesn't follow")
        end
        return Errors(f, me)
    end }

-- Modules off --------------------------------------------------------------------------------------

S[#S + 1] = { name = "addon: a module that's off answers nothing", once = true,
    run = function(seed, opts)
        local f = {}
        for _, off in ipairs(FEATURES) do
            local net = Game.Net(seed)
            local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { autoinvite = true, [off] = false } })
            me:Login()
            net:Run(5)
            local counts = me.ns.Comm:HandlerCounts()
            for feature, types in pairs(me.ns.FEATURE_TYPES) do
                for _, t in ipairs(types) do
                    local n = (counts.guild[t] or 0) + (counts.ally[t] or 0)
                    if feature == off then
                        Check(f, n == 0, off .. " off: " .. t .. " still has " .. n .. " handler(s)")
                    else
                        Check(f, n > 0, off .. " off: " .. t .. " (" .. feature .. ") lost its handler")
                    end
                end
            end
            Errors(f, me)
        end
        return f
    end }

S[#S + 1] = { name = "addon: a command whose module is off says so and does nothing", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local off = {}
        for _, key in ipairs(FEATURES) do off[key] = false end
        local me = Player(net, opts, "Ann Tester", "Alpha", { modules = off })
        me:Login()
        net:Run(30)
        for cmd, feature in pairs(me.ns.COMMAND_FEATURES) do
            Check(f, me.ns.commands[cmd], cmd .. ": no such command")
            Check(f, me.ns.FEATURE_INFO[feature], cmd .. ": no such module, " .. feature)
        end
        for _, cmd in ipairs({ "autoinvite", "call help", "call pvp", "recruit on", "map", "recipes", "g hello" }) do
            local from, sent = #me.printed + 1, #me.sent
            me:Slash(cmd)
            net:Run(5)
            Check(f, me:Said("is turned off", from), cmd .. ": doesn't say its module is off")
            Check(f, #me.printed == from, cmd .. ": printed something else too")
            Check(f, #me.sent == sent, cmd .. ": sent a message")
        end
        Check(f, not me.ns.Calls:Mine(), "a zone call started")
        return Errors(f, me)
    end }

S[#S + 1] = { name = "addon: Setup's relay rule keeps both jobs with a module off", once = true,
    run = function(seed, opts)
        local f = {}
        for _, off in ipairs({ "none", "chat", "map" }) do
            local net = Game.Net(seed)
            local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { [off] = false } })
            me:Login()
            net:Run(30)
            me:Call(function() me.ns.UI:Toggle() me.ns.UI:ShowPage("officers") me.ns.UI:Refresh() end)
            local n = 0
            for _, w in ipairs(me.frames) do
                local job = rawget(w, "job")
                if (job == "chat" or job == "map") and w:IsVisible() then n = n + 1 end
            end
            Check(f, n == 2, off .. " off: " .. n .. " boxes on the Setup page, not Guild chat and Map positions")
            local known = me.ns.Relay:GetKnownJobs()
            local rule = me.ns.Alliance.RelayRuleWith(nil, "chat", false, known)
            Check(f, me.ns.Alliance.RelayLine(rule) == "LT:r:map", off .. " off: chat unticked doesn't leave the map")
            Errors(f, me)
        end
        return f
    end }

S[#S + 1] = { name = "addon: the map button's menu offers the Group finder only while it's on", once = true,
    run = function(seed, opts)
        local f = {}
        for _, on in ipairs({ true, false }) do
            local net = Game.Net(seed)
            local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { groupfinder = on } })
            local map = me:Create("GameFrame", "WorldMapFrame")
            me:Login()
            net:Run(30)
            -- The menu's entries, by their text.
            local texts = {}
            local root = setmetatable({}, { __index = function() return function(_, text)
                texts[text or ""] = true
                return Game.MenuRoot()
            end end })
            me.ns.ContextMenu = function(owner, generator) generator(owner, root) end
            for _, w in ipairs(me.frames) do if w:GetParent() == map and w:GetScript("OnClick") then me:Call(w.Click, w) end end
            Check(f, texts["Options"], "the menu didn't open")
            Check(f, (texts["Group finder"] or false) == on, "Group finder " .. (on and "missing" or "offered while it's off"))
            Errors(f, me)
        end
        return f
    end }

-- [Map] in a call's chat line: rings on that call's marker only, for a few seconds or until hovered.
S[#S + 1] = { name = "addon: the call opened from chat stands out on the map", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        local cam, dan = Player(net, opts, "Cam Tester", "Alpha"), Player(net, opts, "Dan Tester", "Alpha")
        local map = me:Create("GameFrame", "WorldMapFrame")
        local pins = {}
        map.pinPools = {}
        map.GetCanvas = function() return map end
        map.GetMapID = function() return 1429 end
        map.AddDataProvider = function(_, p) p.GetMap = function() return map end end
        map.EnumeratePinsByTemplate = function(_, kind)
            local list = {}
            for p, k in pairs(pins) do if k == kind then list[p] = true end end
            return pairs(list)
        end
        map.RemovePin = function(_, p) pins[p] = nil p:OnReleased() end
        map.AcquirePin = function(_, kind, ...)
            local p = map.pinPools[kind].createFunc()
            pins[p] = kind
            p:OnAcquired(...)
            return p
        end
        me.env.MapCanvasPinMixin = { SetPosition = function() end }
        me.env.MapCanvasDataProviderMixin = me.env.MapCanvasDataProviderMixin or {}
        me.env.OpenWorldMap = function() end
        me.env.CreateUnsecuredRegionPoolInstance = function() return {} end
        me:Login() cam:Login() dan:Login()
        net:Run(60)
        for _, g in ipairs({ cam, dan }) do g:Slash("call help") end
        net:Run(5)
        local function Find(name)
            for p in pairs(pins) do if p.waves and p.entry and p.entry.name == name then return p end end
        end
        local function Rings(p) return p and (p.waves[1]:IsShown() or p.waves[2]:IsShown()) or false end
        me:Call(me.ns.Calls.Refresh)
        local c, d = Find("Cam Tester"), Find("Dan Tester")
        Check(f, c and d, "the two calls aren't on the map")
        if not (c and d) then return Errors(f, me) end
        Check(f, not Rings(c) and not Rings(d), "rings before any click")
        me:Call(me.ns.Calls.ShowOnMap, me.ns.Calls, c.entry.key)
        net:Run(1)
        Check(f, Rings(c) and not Rings(d), "the rings aren't on the call opened, or not only on it")
        me:Call(me.ns.Calls.ShowOnMap, me.ns.Calls, d.entry.key)
        net:Run(1)
        Check(f, Rings(d) and not Rings(c), "a second link doesn't move the rings")
        net:Run(7)
        Check(f, not Rings(d), "the rings don't stop")
        me:Call(me.ns.Calls.ShowOnMap, me.ns.Calls, c.entry.key)
        net:Run(1)
        me:Call(c.OnMouseEnter, c)
        net:Run(1)
        Check(f, not Rings(c), "hovering doesn't stop the rings")
        return Errors(f, me, cam, dan)
    end }

-- The Guild Info's relay line: written, read back, the same rule.
S[#S + 1] = { name = "addon: the relay rule survives the Guild Info", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        local A = me.ns.Alliance
        local known = { "chat", "map" }
        local cases = {
            { nil, "chat", false, "LT:r:map" }, { nil, "map", false, "LT:r:chat" },
            { { map = true }, "map", false, "LT:r:off" }, { "off", "chat", true, "LT:r:chat" },
            { { chat = true }, "map", true, "LT:r:chat,map" },
            -- (a job of a newer version, kept)
            { { chat = true, news = true }, "chat", false, "LT:r:news" },
        }
        for i, c in ipairs(cases) do
            local rule = A.RelayRuleWith(c[1], c[2], c[3], known)
            local line = A.RelayLine(rule)
            Check(f, line == c[4], "case " .. i .. ": " .. tostring(line) .. ", expected " .. tostring(c[4]))
        end
        Check(f, A.RelayRuleWith("off", "chat", true, { "chat" }) == nil, "every job ticked: a line is still written")
        for _, job in ipairs(known) do
            Check(f, A.RelayRuleAllows(nil, job) and not A.RelayRuleAllows("off", job), "no line or off misread for " .. job)
        end
        local read = A.Parse(INFO .. "\r\nLT:g:Beta:XX\nWelcome!")
        Check(f, read.count == 2 and read.guilds.beta.tag == "BE" and read.key == "secret12", "the guild lines are misread")
        -- The alliance's language: French without its line, English with it, exported, replaced.
        Check(f, read.lang == nil and A:GetLanguage() == "fr", "no language line isn't French")
        for line, lang in pairs({ ["LT:l:en"] = "en", ["lt:l:EN"] = "en", ["LT:l:fr"] = false, ["LT:l:xx"] = false }) do
            Check(f, (A.Parse(INFO .. "\n" .. line).lang or false) == lang, line .. " is misread")
        end
        local lines = A.BuildLines({ { name = "Alpha", tag = "AL" } }, "secret12", "en")
        Check(f, lines[3] == "LT:l:en" and #A.BuildLines({}, "secret12", "fr") == 1, "the language's line is written wrong")
        Check(f, A.ReplaceLines("Welcome!\nLT:l:en", {}) == "Welcome!", "the old language line stays")
        return Errors(f, me)
    end }

-- Several players -----------------------------------------------------------------------------------

local function Two(seed, opts, more)
    local net = Game.Net(seed)
    local a, b = Player(net, opts, "Ann Tester", "Alpha", more), Player(net, opts, "Bob Tester", "Beta")
    a:Login()
    b:Login()
    net:Run(60)
    return net, a, b
end

S[#S + 1] = { name = "addon: a group and a sign-up between two guilds",
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        a:Call(function()
            a.ns.Groups:Create("QUEST", { [a.ns.NameKey(a.name)] = "TANK" }, nil, "Élite près du pont", nil, { size = 5 })
        end)
        net:Run(20)
        local l = b.ns.Groups:GetListings()[1]
        Check(f, l and l.leader == a.name, "the ally doesn't see the group")
        if l then
            Check(f, l.note == "Élite près du pont", "its note arrived as " .. tostring(l.note))
            -- Its row's tooltip: each player's level in front of their name.
            local lines, tip = {}, b.env.GameTooltip
            tip.AddLine = function(_, text) lines[#lines + 1] = tostring(text) end
            UseEverything(b)
            tip.AddLine = nil
            Check(f, table.concat(lines, "\n"):find("|cffb0b0b040|r [^\n]*Ann Tester"), "no level in front of a name in the group's tooltip")
            b:Call(function() b.ns.Groups:SetMyRole("DAMAGER", true) b.ns.Groups:Apply(l.id, "me voilà") end)
            net:Run(20)
            local mine = a.ns.Groups:GetMine()
            local p = mine and mine.pending[b.ns.NameKey(b.name)]
            Check(f, p and p.status == "request", "the leader doesn't see the sign-up")
            a:Call(function() a.ns.Groups:Delist() end)
            net:Run(20)
            Check(f, #b.ns.Groups:GetListings() == 0, "the removed group stays at the ally's")
        end
        return Errors(f, a, b)
    end }

S[#S + 1] = { name = "addon: a dungeon's name in the other language is a second title in the tooltips", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local a = Player(net, opts, "Ann Tester", "Alpha")
        local b = Player(net, opts, "Bob Tester", "Alpha", { locale = "frFR" })
        a:Login()
        b:Login()
        net:Run(60)
        b.ns.db.dungeonLanguages = { en = true }
        a.ns.db.dungeonLanguages = {}
        -- Every text the tooltips of all the pages show, without colors.
        local function Tips(g)
            local out, tip = {}, g.env.GameTooltip
            local function Keep(_, text) out[#out + 1] = tostring(text):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
            tip.AddLine, tip.SetText = Keep, Keep
            UseEverything(g)
            tip.AddLine, tip.SetText = nil, nil
            return "\n" .. table.concat(out, "\n") .. "\n"
        end
        local function Post(key)
            a:Call(function() a.ns.Groups:Create(key, { [a.ns.NameKey(a.name)] = "TANK" }, nil, "", nil, {}) end)
            net:Run(10)
        end
        Post("UBRS")
        local d = a.ns.DungeonByKey("UBRS")
        local french, english = d.fr .. " (10) 59-60", d.en .. " (10) 59-60"
        Check(f, Tips(b):find("\n" .. french .. "\n" .. english .. "\n", 1, true), "no second title: " .. english)
        Check(f, not Tips(a):find(d.fr, 1, true), "the other language shows, and it's off")
        -- The same name in both languages: once.
        Post("SCHOLO")
        local text = Tips(b)
        Check(f, text:find("\nScholomance 58-60\n", 1, true), "no title for Scholomance")
        Check(f, not text:find("Scholomance 58-60\nScholomance", 1, true), "the same name twice")
        return Errors(f, a, b)
    end }

S[#S + 1] = { name = "addon: a zone call between two guilds, then ended",
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        a:Slash("call help")
        net:Run(10)
        Check(f, #b.ns.Calls:All() == 1, "the ally doesn't get the call")
        a:Slash("call cancel")
        net:Run(30)
        Check(f, #b.ns.Calls:All() == 0, "the ended call stays")
        return Errors(f, a, b)
    end }

-- The confirm window's button that writes the how-to (nil: not there), and a click on it.
local function HowButton(g)
    local d = g.env.LaTaverneConfirm_recruitHow
    local b = d and d:IsVisible() and d.buttons[1]
    return b and b:IsShown() and b:IsEnabled() and b:GetText() == g.ns.L["Write it"] and b or nil
end
local function HowWrite(g)
    local b = HowButton(g)
    if b then g:Call(b.Click, b) end
end

-- Several players click at the same moment, in both guilds: one line, whatever the network does.
S[#S + 1] = { name = "addon: how to find a recruiter: several click at once, one line",
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        local c = Player(net, opts, "Cam Tester", "Alpha")
        c:Login()
        net:Run(60)
        local all, lag = { a, b, c }, 1.2
        -- Each player hears everything late, by a delay of their own that changes with every
        -- message, in the order it was sent (as a channel does). g.deaf: they miss it all.
        for _, g in ipairs(all) do
            local real, last = g.Fire, 0
            g.real = real
            g.Fire = function(self, event, ...)
                if event ~= "CHAT_MSG_ADDON" then return real(self, event, ...) end
                if g.deaf then return end
                local args, n = { ... }, select("#", ...)
                last = math.max(last, net.now + math.random() * lag)
                net:After(last - net.now, function() real(g, event, unpack(args, 1, n)) end, g)
            end
        end
        local function Lines()
            local n = 0
            for _, g in ipairs(all) do
                for _, s in ipairs(g.said) do if s[2] == "GUILD" then n = n + 1 end end
                g.said = {}
            end
            return n
        end
        local function Later() for _, g in ipairs(all) do g.ns.db.recruitHowAt = nil end net:Run(700) for _, g in ipairs(all) do g.ns.db.recruitHowAt = nil end end
        local function Ask(g) g:Call(g.ns.Recruit.AskHow, g.ns.Recruit) end
        local function Buttons() local n = 0 for _, g in ipairs(all) do if HowButton(g) then n = n + 1 end end return n end
        local function Write() for _, g in ipairs(all) do HowWrite(g) end end
        -- All at once, then a hair apart, in every order; everyone writes as soon as they can.
        for round, gap in ipairs({ 0, 0, 0.05, 0.05, 0.15, 1.9, 2.1, 5 }) do
            local first = (round + seed) % 3
            for i = 0, 2 do
                Ask(all[(first + i) % 3 + 1])
                if gap > 0 then net:Run(gap) end
            end
            local most = 0
            for _ = 1, 20 do
                most = math.max(most, Buttons())
                net:Run(0.5)
            end
            Check(f, most == 1, "round " .. round .. ": " .. most .. " can write at the same time")
            Write()
            net:Run(3)
            Write()
            local n = Lines()
            Check(f, n == 1, "round " .. round .. ": " .. n .. " lines")
            Later()
        end
        -- The first one gives up: free for the others at once.
        Ask(a)
        net:Run(5)
        a:Call(a.env.LaTaverneConfirm_recruitHow.Hide, a.env.LaTaverneConfirm_recruitHow)
        net:Run(2)
        Ask(b)
        net:Run(5)
        Check(f, HowButton(b) and not HowButton(a), "given up, and the next one can't write it")
        -- They leave it open: it closes by itself before anyone else gets the turn.
        net:Run(50)
        Check(f, not HowButton(b), "the window stays open for ever")
        Ask(c)
        net:Run(5)
        Check(f, HowButton(c), "nobody can write it after that")
        HowWrite(c)
        net:Run(3)
        Check(f, Lines() == 1, "the last one didn't write one line")
        Later()
        -- One who missed the first request (a loading screen): the one who has the turn says so.
        a.deaf = true
        Ask(c)
        net:Run(5)
        a.deaf = nil
        Check(f, HowButton(c) and not a.ns.Recruit:HowTakenBy(), "it wasn't missed")
        Ask(a)
        net:Run(6)
        Check(f, HowButton(c) and not HowButton(a), "someone who missed the first request can write it too")
        HowWrite(c)
        net:Run(3)
        Check(f, Lines() == 1, "not one line after a missed request")
        -- One who heard nothing of it (just logged in): the one who wrote it says so.
        b.ns.db.recruitHowAt = nil
        Ask(b)
        net:Run(6)
        Check(f, not HowButton(b) and b.ns.Recruit:HowWait() > 0, "someone who missed the line can write it again")
        -- The one who wrote it is gone: another who knows says so, with the time it was written.
        local sendC = c.ns.Comm.SendAlly
        c.deaf, c.ns.Comm.SendAlly = true, function() return false end
        lag = 0.4
        local at = a.ns.db.recruitHowAt
        for _ = 1, 5 do
            b.ns.db.recruitHowAt = nil
            net:Run(5)
            Ask(b)
            local open = false
            for _ = 1, 16 do net:Run(0.5) open = open or HowButton(b) ~= nil end
            Check(f, not open and b.ns.db.recruitHowAt == at, "the writer gone, someone who missed the line can write it again")
        end
        c.deaf, c.ns.Comm.SendAlly = nil, sendC
        -- Closed with Escape at any moment: it never comes back, and the others may write.
        Later()
        for i = 1, 12 do
            Ask(a)
            net:Run(2.5 + i * 0.15)
            local d = a.env.LaTaverneConfirm_recruitHow
            a:Call(d.Hide, d)
            for _ = 1, 8 do
                net:Run(0.25)
                Check(f, not d:IsVisible(), "closed, the window comes back")
            end
            net:Run(2)
            Check(f, not b.ns.Recruit:HowTakenBy(), "closed, the turn isn't given back")
        end
        -- The request goes out late, after the window was closed (the game refused it at first).
        local send, held = a.ns.Comm.SendAlly, nil
        a.ns.Comm.SendAlly = function(self, msgType, p, ...)
            if msgType == "RCT_ASK" and p.op == "claim" then held = { p, ... } return true end
            return send(self, msgType, p, ...)
        end
        Ask(a)
        net:Run(0.2)
        a:Call(a.env.LaTaverneConfirm_recruitHow.Hide, a.env.LaTaverneConfirm_recruitHow)
        net:Run(2)
        a.ns.Comm.SendAlly = send
        a:Call(a.ns.Comm.SendAlly, a.ns.Comm, "RCT_ASK", unpack(held, 1, 5))
        net:Run(5)
        Check(f, not b.ns.Recruit:HowTakenBy(), "a request that went out late keeps the turn")
        -- The alliance channel doesn't answer: nothing, and it says so.
        Later()
        a.ns.Comm.SendAlly = function() return true end
        Ask(a)
        net:Run(12)
        Check(f, not HowButton(a) and not a.env.LaTaverneConfirm_recruitHow:IsVisible(), "it can be written without having asked")
        return Errors(f, a, b, c)
    end }

-- The question, as people ask it in guild chat; and what isn't one.
S[#S + 1] = { name = "addon: someone looking for a recruiter in guild chat: one line with a link", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f, R = {}, a.ns.Recruit
        for _, text in ipairs({ "Y a-tu un recruteur en ligne?", "y'a un recruteur dispo", "Je cherche un recruteur svp", "un recruteur ?",
            "Est-ce que quelqu'un peut inviter mon alt?", "qqn peut inv mon reroll svp", "Quelqu'un pour inviter mon autre perso ?",
            "inv mon alt svp", "ginv svp", "Qui peut inviter dans la guilde", "un inv de guilde pour mon alt", "besoin d'un recruteur",
            "Any recruiter online?", "is there a recruiter on", "can someone invite my alt", "invite my alt pls", "could I get a ginvite please",
            "my alt needs an invite to the guild", "Looking for a recruiter", "test de dem,ande de recruteur de alt", "demande de recruteur", "recruteur alt",
            "can I get a invite for my alt?", "my alt needs a invite to the guild", "can my alt get invited?",
            "est-ce que je peux inviter mon alt ?", "je peux inviter mon alt ?", "comment je peux inviter mon alt", "can someone invite my alt thanks", "qqn peut inviter mon alt merci", "any recruiter here", "recruteur", "où trouver un recruteur", "recruiter for an alt", "faudrait inviter mon alt", "who can invite my toon?" }) do
            Check(f, R.IsAsking(text), "not taken for the question: " .. text)
        end
        for _, text in ipairs({ "Je suis recruteur, chuchotez-moi", "je peux inviter vos alts", "j'ai invité mon alt hier", "merci au recruteur",
            "le recruteur m'a invité", "le recruteur a invité mon alt", "the recruiter invited my alt", "Thanks for the invite on my alt!", "merci pour l'invite de mon alt",
            "merci recruteur", "recruiter here", "if you need a recruiter, whisper me", "si vous cherchez un recruteur, je suis là", "le recruteur a invite mon alt", "le recruteur est parti manger",
            "gg au nouveau recruteur de la guilde", "inv mon alt dans le groupe svp", "invite my alt to the group please", "qui veut faire un donjon ?",
            "I can invite your alts", "I'm a recruiter, whisper me", "gg pour ton alt", "+1", "inv svp", "invite pls", "mon alt est rendu 40",
            "quelqu'un pour Stratholme?", "can someone make me a bag?", "is your alt online?", R.HOW_TEXT.fr, R.HOW_TEXT.en }) do
            Check(f, not R.IsAsking(text), "taken for the question: " .. text)
        end
        local function Notices()
            local n = 0
            for _, line in ipairs(a.printed) do if tostring(line):find("recruithow:ask", 1, true) then n = n + 1 end end
            return n
        end
        local function Line(text, who) a:Fire("CHAT_MSG_GUILD", text, who or "Una Stranger") net:Run(1) end
        Line("Any recruiter online?")
        Check(f, Notices() == 1, "no line for the question: " .. Notices())
        Line("can someone invite my alt?")
        Check(f, Notices() == 1, "two lines within two minutes")
        net:Run(130)
        Line("can someone invite my alt?", a.name)
        Check(f, Notices() == 1, "a line to explain, for my own question")
        local own = 0
        for _, line in ipairs(a.printed) do if tostring(line):find("recruithow:page", 1, true) then own = own + 1 end end
        Check(f, own == 1, "my own question: " .. own .. " links to the page")
        a:Call(a.env.SetItemRef, "addon:LaTaverne:recruithow:page", "", "LeftButton")
        local page = a.ns.UI:Panel("recruiting")
        Check(f, page and page:IsVisible(), "the link doesn't open the Recruiting page")
        a.ns.db.recruitNotice = false
        Line("can someone invite my alt?")
        Check(f, Notices() == 1, "a line with the option off")
        a.ns.db.recruitNotice = nil
        -- From an allied guild, through the shared guild chat (known: their La Taverne's version).
        local known = a.ns.Comm.GetVersion
        local version = "1.9.0"
        a.ns.Comm.GetVersion = function() return version end
        b:Fire("CHAT_MSG_GUILD", "x", "Una Stranger")
        a:Call(R.OnChat, R, b.name, "un recruteur svp")
        net:Run(1)
        Check(f, Notices() == 2, "no line for an ally's question")
        a.ns.Comm.GetVersion = known
        -- The one asking has a La Taverne that shows them the page: said, without a link; and the
        -- next one, who hasn't, still gets the link.
        local function Helped()
            local n = 0
            for _, line in ipairs(a.printed) do if tostring(line):find("shows them the Recruiting page", 1, true) then n = n + 1 end end
            return n
        end
        local function Asks()
            b:Call(b.ns.Recruit.OnChat, b.ns.Recruit, b.name, "un recruteur svp")
            a:Call(R.OnChat, R, b.name, "un recruteur svp")
            net:Run(4)
        end
        net:Run(130)
        Asks()
        Check(f, Helped() == 1 and Notices() == 2, "helped by their own La Taverne: " .. Helped() .. " lines, " .. Notices() - 2 .. " links")
        Line("Any recruiter online?")
        Check(f, Notices() == 3, "no link for someone else who asks right after")
        -- They turned it off: they're shown nothing, so the others can explain.
        net:Run(130)
        b.ns.db.recruitNotice = false
        Asks()
        Check(f, Helped() == 1 and Notices() == 4, "shown nothing, and the others think they were")
        b.ns.db.recruitNotice = nil
        -- Someone who isn't in the guild they say stops nobody.
        local denied = a.ns.Vouch.IsDenied
        a.ns.Vouch.IsDenied = function() return true end
        b:Call(b.ns.Comm.SendAlly, b.ns.Comm, "RCT_ASK", { op = "done", at = b.env.GetServerTime() })
        net:Run(3)
        Check(f, R:HowWait() == 0, "someone denied blocks the how-to")
        a.ns.Vouch.IsDenied = denied
        net:Run(130)
        -- Test mode: a made-up member asks, and my own La Taverne reacts; no wait between two.
        a.ns.db.dev.sandbox = true
        local before = Notices()
        for _ = 1, 2 do
            a:Call(a.env.SlashCmdList.LATAVERNE, "testguild say Zed Tester: un recruteur svp")
            net:Run(1)
        end
        Check(f, Notices() == before + 2, "test mode, a made-up member asks twice: " .. (Notices() - before) .. " lines")
        a.ns.db.dev.sandbox = false
        -- Someone I ignore: the game hides their line, La Taverne says nothing.
        net:Run(130)
        local ignored = a.ns.IsIgnored
        a.ns.IsIgnored = function() return true end
        Line("Any recruiter online?")
        a.ns.IsIgnored = ignored
        Check(f, Notices() == before + 2, "a line about someone I ignore")
        -- Explained (someone's line, whatever wrote it): no more lines for 10 minutes.
        net:Run(130)
        Line(R.HOW_TEXT.fr)
        Check(f, R:HowWait() > 500, "the how-to seen in chat doesn't count")
        Line("Any recruiter online?")
        Check(f, Notices() == before + 2, "a line though it was just explained")
        return Errors(f, a, b)
    end }

-- "How to find a recruiter" in guild chat: one line, then nobody in the alliance can for 10 min,
-- someone who logs in meanwhile included (a recruiter's messages say when).
S[#S + 1] = { name = "addon: how to find a recruiter, in guild chat once per 10 min for the alliance",
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        local function Said(g)
            local n, last = 0, nil
            for _, s in ipairs(g.said) do if s[2] == "GUILD" then n, last = n + 1, s[1] end end
            return n, last
        end
        -- The window, then its button once it's my turn.
        local function Say(g)
            g:Call(g.ns.Recruit.AskHow, g.ns.Recruit)
            net:Run(4)
            HowWrite(g)
        end
        b:Slash("recruit on")
        net:Run(5)
        a:Call(a.ns.UI.Toggle, a.ns.UI)
        a:Call(a.ns.UI.ShowPage, a.ns.UI, "recruiting")
        local how = a.ns.UI:Panel("recruiting").how
        Check(f, how:IsShown() and how:IsEnabled(), "no button to click")
        a:Call(how.Click, how)
        a:Call(how.Click, how)
        Check(f, Said(a) == 0 and not HowButton(a), "written, or can be, before asking the others")
        net:Run(4)
        Check(f, Said(a) == 0 and HowButton(a), "no button to write it once it's my turn")
        HowWrite(a)
        HowWrite(a)
        local n, text = Said(a)
        Check(f, n == 1 and text and #text <= 255 and text:find("/taverne", 1, true), "clicked twice, said " .. n .. " times: " .. tostring(text))
        Check(f, text == a.ns.Recruit.HOW_TEXT.fr, "no language in the Guild Info, not in French: " .. tostring(text))
        for lang, line in pairs(a.ns.Recruit.HOW_TEXT) do Check(f, #line <= 255, lang .. ": too long for the chat, " .. #line) end
        Check(f, not how:IsEnabled(), "still clickable after the line")
        net:Run(10)
        Say(b)
        Check(f, Said(b) == 0, "the allied guild says it again at once")
        -- (later than the message itself: only the recruiter's repeats can tell)
        local c = Player(net, opts, "Cam Tester", "Alpha")
        c:Login()
        net:Run(150)
        Say(c)
        Check(f, Said(c) == 0, "someone who logged in after says it again")
        net:Run(460)
        Check(f, how:IsEnabled(), "10 minutes later, still greyed")
        Say(b)
        Check(f, Said(b) == 1, "10 minutes later, the allied guild can't say it")
        return Errors(f, a, b, c)
    end }

-- Stratholme's two sides: their entrance in the tooltip of the group's row, and only there.
S[#S + 1] = { name = "addon: a Stratholme group's tooltip says which entrance", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f, G = {}, a.ns.Groups
        a:Call(G.Create, G, "STRATUD", { [a.ns.NameKey(a.name)] = "TANK" }, nil, nil, nil, { size = 5 })
        net:Run(20)
        local function Tips(g)
            local text = {}
            g:Call(g.ns.UI.Toggle, g.ns.UI)
            g:Call(g.ns.UI.ShowPage, g.ns.UI, "browse")
            for _, w in ipairs(g.frames) do
                if w:IsVisible() and type(w.tipLines) == "function" then
                    local _, lines = g:Call(w.tipLines)
                    for _, line in ipairs(lines or {}) do text[#text + 1] = tostring(line) end
                end
            end
            return table.concat(text, " / ")
        end
        local text = Tips(b)
        Check(f, text:find("Stratholme - Undead", 1, true) and text:find("Service Entrance", 1, true), "the group's tooltip: " .. text)
        -- A player available for the other side.
        b:Call(b.ns.Players.Apply, b.ns.Players, { roles = { TANK = true }, dungeons = { STRATLIVE = true }, any = {}, zones = {} }, true)
        net:Run(20)
        text = Tips(a)
        Check(f, text:find("Stratholme - Living", 1, true) and text:find("Main Gate", 1, true), "the available player's tooltip: " .. text)
        Check(f, b.ns.DungeonEntrance(b.ns.DungeonByKey("SCHOLO")) == nil, "an entrance for Scholomance")
        return Errors(f, a, b)
    end }

-- Where a recruiter is: their zone, following them, then in a dungeon or a raid.
S[#S + 1] = { name = "addon: the recruiting page says where the recruiters are", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        local c = Player(net, opts, "Cam Tester", "Alpha")
        c:Login()
        net:Run(30)
        b:Slash("recruit on")
        c:Slash("recruit on")
        net:Run(60)
        a:Call(a.ns.UI.Toggle, a.ns.UI)
        a:Call(a.ns.UI.ShowPage, a.ns.UI, "recruiting")
        local p = a.ns.UI:Panel("recruiting")
        local function Line()
            local text
            p.lines:ForEachFrame(function(row, e) if e.name == "Bob Tester" then text = row.label:GetText() end end)
            return text or "no recruiter"
        end
        -- The other guild's tag after the name, none for mine; the tooltip's line never cut.
        local seen = 0
        p.lines:ForEachFrame(function(row, e)
            if e.kind ~= "recruiter" then return end
            seen = seen + 1
            local tips = row.tipLines()
            for _, text in ipairs({ row.label:GetText(), tips[1] }) do
                Check(f, (text:find("[BE]", 1, true) ~= nil) == (e.name == "Bob Tester") and not text:find("[AL]", 1, true), "the tag: " .. text)
            end
            local whole
            for i, line in ipairs(tips) do
                if line:find(a.ns.L["Available to recruit"], 1, true) then whole = tips.nowrap and tips.nowrap[i] end
            end
            Check(f, whole, "the tooltip's line can be cut in two")
        end)
        Check(f, seen == 2, seen .. " recruiters shown")
        local function Has(text) local l = Line() Check(f, l:find(text, 1, true), "not " .. text .. ": " .. l) end
        Has("Map 1429")
        b.env.C_Map.GetBestMapForUnit = function() return b.dungeon and 1416 or 1436 end
        b:Fire("ZONE_CHANGED_NEW_AREA")
        net:Run(60)
        Has("Map 1436")
        b:Dungeon(true)
        net:Run(60)
        Has(a.ns.L["in a dungeon"])
        Check(f, not Line():find("Map ", 1, true), "still a zone: " .. Line())
        b:Dungeon(false)
        net:Run(60)
        b.env.IsInInstance = function() return b.dungeon, b.dungeon and "raid" or "none" end
        b:Dungeon(true)
        net:Run(60)
        Has(a.ns.L["in a raid"])
        return Errors(f, a, b, c)
    end }

-- The alliance's language, set in the Guild Info while playing.
S[#S + 1] = { name = "addon: an alliance in English explains in English", once = true,
    run = function(seed, opts)
        local net = Game.Net(seed)
        local g = Player(net, opts, "Ann Tester", "Alpha", { info = INFO .. "\nLT:l:en" })
        g:Login()
        net:Run(60)
        local f = {}
        Check(f, g.ns.Alliance:GetLanguage() == "en", "LT:l:en, and it's " .. g.ns.Alliance:GetLanguage())
        g:Call(g.ns.Recruit.AskHow, g.ns.Recruit)
        net:Run(4)
        HowWrite(g)
        local said = g.said[#g.said]
        Check(f, said and said[1] == g.ns.Recruit.HOW_TEXT.en, "said: " .. tostring(said and said[1]))
        return Errors(f, g)
    end }

-- My activity group with a zone: leaving the zone doesn't remove it. 2 hours without starting does:
-- said, and the create form comes back filled in, as for the other groups removed on their own.
S[#S + 1] = { name = "addon: my group stays when I leave its zone, and expires after 2 hours", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f, G = {}, a.ns.Groups
        a:Call(G.Create, G, "QUEST", { [a.ns.NameKey(a.name)] = "TANK" }, nil, "Élite près du pont", nil,
            { size = 5, zone = a.ns.MyZone(), title = "Pont" })
        net:Run(20)
        local mine = G:GetMine()
        Check(f, mine and mine.zone, "no group with a zone to try with")
        a.ns.MyZone = function() return nil end
        a:Fire("ZONE_CHANGED_NEW_AREA")
        net:Run(3600)
        Check(f, G:GetMine() == mine and #b.ns.Groups:GetListings() == 1, "out of its zone, the group is gone")
        net:Run(3700)
        Check(f, G:GetMine() == nil and #b.ns.Groups:GetListings() == 0, "still listed after 2 hours")
        local r = G:TakeRepost()
        Check(f, r and r.dungeon == "QUEST" and r.note == "Élite près du pont" and r.zone == mine.zone, "its settings aren't kept for the form")
        return Errors(f, a, b)
    end }

-- Invited to a party that has nothing to do with my group: removed, said, and its settings wait for
-- the end of that party (the form can't post while I'm in it).
S[#S + 1] = { name = "addon: joining another party removes my group and keeps its settings until I leave it", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f, G, UI = {}, a.ns.Groups, a.ns.UI
        a:Call(G.Create, G, "QUEST", { [a.ns.NameKey(a.name)] = "TANK" }, nil, "Une note", nil,
            { size = 5, zone = a.ns.MyZone(), title = "Pont" })
        net:Run(20)
        Check(f, G:GetMine(), "no group to try with")
        a:Party({ "Una Stranger" }, "Una Stranger")
        net:Run(10)
        Check(f, G:GetMine() == nil and #b.ns.Groups:GetListings() == 0, "my group is still listed")
        a:Call(UI.Toggle, UI)
        a:Call(UI.ShowPage, UI, "browse")
        Check(f, not G:HasRepost() and a.ns.db.chars[a.name].repost, "its settings are used up in the other party")
        a:Party({}, nil)
        net:Run(10)
        a:Call(UI.ShowPage, UI, "browse")
        local form = UI:Panel("mygroup").form
        Check(f, form:IsVisible() and form.title:GetText() == "Pont", "the form isn't filled in once I left it")
        return Errors(f, a, b)
    end }

-- "Also in your zone": who shares their place there, folded at the end; favorites in their own part.
S[#S + 1] = { name = "addon: the Group finder ends with who else is in my zone, favorites apart", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local a, b = Player(net, opts, "Ann Tester", "Alpha"), Player(net, opts, "Bob Tester", "Beta")
        local c, d = Player(net, opts, "Cam Tester", "Alpha"), Player(net, opts, "Abe Tester", "Alpha")
        for _, g in ipairs({ a, b, c, d }) do g:Login() end
        net:Run(90)
        local ns, UI = a.ns, a.ns.UI
        a:Call(UI.Toggle, UI)
        a:Call(UI.ShowPage, UI, "browse")
        local p = UI:Panel("browse")
        -- The list as one text: "Title: name, name | Title: ..."
        local function List()
            local out = {}
            local _, list = a:Call(p.Build, p)
            for _, e in ipairs(list) do
                out[#out + 1] = e.separator and ("|" .. e.text .. ":") or (e.name .. (e.inZone and "*" or "") .. (e.tier == "near" and "~" or ""))
            end
            return table.concat(out, " ")
        end
        local function Has(text, what) local l = List() Check(f, l:find(text, 1, true), what .. ": " .. l) end
        local function Not(text, what) local l = List() Check(f, not l:find(text, 1, true), what .. ": " .. l) end
        Has("|Also in your zone (3):", "three players around me")
        Not("Bob Tester", "it isn't folded")
        ns.db.showNear = true
        -- (not checked yet: said in the tooltip and on the Alliance tab, not here; disputed: here too)
        local state, real = nil, ns.Vouch.GetState
        ns.Vouch.GetState = function() return state end
        local function Marked(what)
            a:Call(p.Refresh, p)
            local found = false
            for _, w in ipairs(a.frames) do
                for _, child in ipairs({ w, w:GetChildren() }) do
                    local text = child.IsVisible and child:IsVisible() and child.GetText and child:GetText()
                    if type(text) == "string" and text:find("Bob Tester", 1, true) and text:find(ns.L[what], 1, true) then found = true end
                end
            end
            return found
        end
        state = "unverified"
        Check(f, not Marked("not checked yet"), "not checked yet shows in the Group finder")
        state = "disputed"
        Check(f, Marked("disputed"), "disputed doesn't show in the Group finder")
        ns.Vouch.GetState = real
        Has("|Also in your zone (3): Abe Tester~ Bob Tester~ Cam Tester~", "opened")
        a:Call(p.Refresh, p)
        local invites = 0
        for _, w in ipairs(a.frames) do
            if w:IsVisible() and w.GetText and w:GetText() == "Invite" then invites = invites + 1 end
        end
        Check(f, invites == 0, "an Invite button on players who asked for nothing")

        -- Favorites: in their part, the one in my zone first, and not twice.
        a:Call(ns.Favorites.Set, "Cam Tester", true)
        a:Call(ns.Favorites.Set, "Abe Tester", true)
        d.env.C_Map.GetBestMapForUnit = function() return 1436 end
        d:Fire("ZONE_CHANGED_NEW_AREA")
        net:Run(90)
        -- (the page itself, not built again here)
        Check(f, p.nearSig and not p.nearSig:lower():find("abe", 1, true), "the page didn't follow who left: " .. tostring(p.nearSig))
        Has("|Favorites online (2): Cam Tester* Abe Tester |Also in your zone (1): Bob Tester~", "favorites")
        ns.Groups:GetFilters().zone = true
        Has("|Favorites online (1): Cam Tester* |Also in your zone (1): Bob Tester~", "only in my zone")
        ns.Groups:GetFilters().zone = nil

        -- Available: listed above, so not here; then sharing turned off: in no list.
        b:Call(b.ns.Players.Apply, b.ns.Players, { roles = { TANK = true }, dungeons = {}, any = { dungeons = true }, zones = {} }, true)
        net:Run(10)
        Has("|Players looking for a group (1): Bob Tester", "available")
        Not("Also in your zone", "listed twice")
        b:Call(b.ns.Players.Stop, b.ns.Players)
        net:Run(10)
        Has("|Also in your zone (1): Bob Tester~", "no longer available")
        b.ns.db.allyMap.share = false
        b:Call(b.ns.AllyMap.SettingsChanged, b.ns.AllyMap)
        net:Run(30)
        Not("Bob Tester", "sharing is off")
        a:Party({ "Cam Tester" }, "Ann Tester")
        a:Call(ns.Favorites.Set, "Cam Tester", false)
        net:Run(5)
        Not("Cam Tester", "in my party")
        return Errors(f, a, b, c, d)
    end }

-- The same through the real create form, looking at the button at the top of the Group finder.
S[#S + 1] = { name = "addon: an activity posted from the form: My group, in its zone and out, then an empty form", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f, G, UI = {}, a.ns.Groups, a.ns.UI
        a:Call(UI.Toggle, UI)
        a:Call(UI.ShowPage, UI, "mygroup")
        local form = UI:Panel("mygroup").form
        form.activity, form.activityKey, form.myRole = true, "QUEST", "TANK"
        form.title:SetText("Pont")
        a:Call(form.Refresh, form)
        local function Button(text)
            for _, w in ipairs(a.frames) do
                if w:IsVisible() and w:GetScript("OnClick") and w.GetText and w:GetText() and w:GetText():find(text, 1, true) then return w end
            end
        end
        local post = Button("Post group")
        Check(f, post and post:IsEnabled(), "no Post button to click: " .. tostring(post and post.why))
        if post then a:Call(post.Click, post) end
        net:Run(10)
        local mine = G:GetMine()
        Check(f, mine and mine.zone and mine.title == "Pont", "not posted with its zone")
        local function Shown(when)
            a:Call(UI.ShowPage, UI, "browse")
            net:Run(1)
            Check(f, G:GetMine() == mine and Button("My group") and not Button("Create a group"), when .. ": no My group button")
            Check(f, #b.ns.Groups:GetListings() == 1, when .. ": the ally doesn't see it")
        end
        Shown("in its zone")
        a.env.C_Map.GetBestMapForUnit = function() return 1436 end
        a:Fire("ZONE_CHANGED_NEW_AREA")
        net:Run(900)
        Check(f, a.ns.MyZone() ~= mine.zone, "still in its zone")
        Shown("15 minutes out of its zone")
        a:Call(G.Delist, G)
        a:Call(UI.ShowPage, UI, "mygroup")
        Check(f, form.title:GetText() == "" and not form.activity, "the form still has the last group's fields")
        local text = G:ListingText()
        Check(f, text:find("QUEST  posted", 1, true) and text:find("QUEST  removed: by me", 1, true), "the debug report says: " .. text)
        return Errors(f, a, b)
    end }

-- Join on a call: the caller's card, their click invites. Full, not the leader, an older version.
S[#S + 1] = { name = "addon: joining someone from their zone call", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local c = Player(net, opts, "Cam Tester", "Alpha")
        c:Login()
        net:Run(60)
        local f, invited = {}, {}
        a.env.C_PartyInfo.InviteUnit = function(name) invited[#invited + 1] = name end
        local J = a.ns.CallJoin
        a:Slash("call fire")
        net:Run(10)
        local function Call(g) return g.ns.Calls:All()[1] end
        local function Ask(g) g:Call(g.ns.CallJoin.Ask, g.ns.CallJoin, Call(g)) net:Run(5) end
        local function Button(g) local text, can = g.ns.CallJoin:State(Call(g)) return tostring(text) .. (can and "" or ", greyed") end
        Check(f, Button(b) == "Join" and Button(c) == "Join", "the button: " .. Button(b) .. " / " .. Button(c))
        Check(f, J:State(a.ns.Calls:MineEntry()) == nil, "Join on my own call")
        Ask(b)
        Ask(c)
        Check(f, Button(b) == "Asked, greyed", "asked, the button: " .. Button(b))
        local card = J:Card()
        Check(f, card and card:IsShown() and #J:Requests() == 2, "no card for the two requests: " .. #J:Requests())
        if not card then return Errors(f, a, b, c) end
        Check(f, card.text:GetText():find("Bob Tester", 1, true) and card.text:GetText():find("[BE]", 1, true), "the card says: " .. card.text:GetText())
        Check(f, #invited == 0, "invited without a click")
        a:Call(function() card.invite:Click() card.invite:Click() end)
        Check(f, table.concat(invited, ",") == "Bob Tester", "Invite, clicked twice at once, invites: " .. table.concat(invited, ","))
        net:Run(2)
        a:Call(function() card.ignore:Click() end)
        Check(f, #J:Requests() == 0 and not card:IsShown() and #invited == 1, "Ignore leaves the card, or invites")
        -- Not the leader, then full: they're told, no card.
        net:Run(70)
        a:Party({ "Una Stranger" }, "Una Stranger")
        Ask(b)
        Check(f, #J:Requests() == 0, "not the leader, and asked")
        Check(f, Button(b) == "Asked, greyed", "refused, the button: " .. Button(b))
        net:Run(15)
        Check(f, Button(b) == "Join", "they can't invite, and I can't ask again soon: " .. Button(b))
        a:Party({ "Una Stranger", "Dos Stranger", "Tri Stranger", "Qua Stranger" })
        Ask(b)
        Check(f, #J:Requests() == 0, "a full party, and asked")
        a:Party({})
        -- In a party: greyed. The call over: its request goes.
        c:Party({ "Una Stranger" })
        Check(f, Button(c) == "Join, greyed", "in a party, the button: " .. Button(c))
        c:Party({})
        a:Slash("call cancel")
        net:Run(35)
        a:Slash("call help")
        net:Run(10)
        Ask(c)
        Check(f, #J:Requests() == 1 and card:IsShown(), "no card for the new call")
        a:Slash("call cancel")
        net:Run(1)
        Check(f, #J:Requests() == 0 and not card:IsShown(), "the call is over, and its card stays")
        -- An older La Taverne: the whisper, nothing sent.
        local told
        b.ns.Recruit.Whisper = function(name, text) told = name .. ": " .. tostring(text) end
        b:Call(function() b.ns.CallJoin:Ask({ name = "Old Tester", scope = "ally", id = 1 }) end)
        Check(f, told and told:find("^Old Tester: Hi, could you invite me"), "an older version: " .. tostring(told))
        return Errors(f, a, b, c)
    end }

-- An availability here for Quests also sends 1.9.0's quest partner call, for as long as it lasts.
-- 1.9.0 (and 1.8.0) drop a call whose L (left) or A (age) is over 30 min.
S[#S + 1] = { name = "addon: the copy of an availability here stays within the older versions' limits", once = true,
    run = function(seed, opts)
        local net, a, b = Two(seed, opts)
        local f = {}
        local count, last = 0, nil
        b.ns.Comm:OnAlly("CALL", function(_, p)
            if p.k ~= "PARTNER" then return end
            count, last = count + 1, net.now
            Check(f, type(p.L) == "number" and p.L >= 1 and p.L <= 1800, "L = " .. tostring(p.L))
            Check(f, type(p.A) == "number" and p.A >= 0 and p.A <= 1800, "A = " .. tostring(p.A))
        end)
        a:Call(function()
            local P = a.ns.Players
            a.ns.Groups:SetMyRole("DAMAGER", true)
            local s = P.Settings()
            s.dungeons, s.zones, s.duration = { QUEST = true }, { [a.ns.MyZone()] = true }, 0
            local ok, err = P:Start()
            Check(f, ok, "not available: " .. tostring(err))
        end)
        net:Run(45 * 60)
        Check(f, count >= 40 and last and net.now - last < 90, count .. " copies in 45 min, or they stopped")
        Errors(f, a, b)
        while #f > 6 do table.remove(f) end
        return f
    end }

-- A posted group follows my real party (the game's answers about a party: seen by the game probe).
S[#S + 1] = { name = "addon: a posted group follows the real party, and its lead", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local a, c = Player(net, opts, "Ann Tester", "Alpha"), Player(net, opts, "Cam Tester", "Alpha")
        a:Login()
        c:Login()
        net:Run(60)
        local function Post()
            a:Call(function() a.ns.Groups:Create("QUEST", { [a.ns.NameKey(a.name)] = "TANK" }, nil, "", nil, { size = 5 }) end)
            net:Run(5)
        end
        local function Members(g)
            local l, names = g.ns.Groups:GetListings()[1] or g.ns.Groups:GetMine(), {}
            for _, m in pairs(l and l.members or {}) do names[#names + 1] = m.name:match("^%S+") end
            table.sort(names)
            return l and table.concat(names, " ") or "no group"
        end
        local function Expect(g, names, when) Check(f, Members(g) == names, when .. ", " .. g.name .. " sees: " .. Members(g)) end
        Post()
        Expect(c, "Ann", "just posted")
        a:Party({ "Cam Tester", "Una Stranger" })
        c:Party({ "Ann Tester", "Una Stranger" }, "Ann Tester")
        net:Run(10)
        Expect(a, "Ann Cam Una", "two joined")
        Expect(c, "Ann Cam Una", "two joined")
        a:Party({ "Cam Tester" })
        c:Party({ "Ann Tester" }, "Ann Tester")
        net:Run(10)
        Expect(c, "Ann Cam", "one left")
        -- The lead goes to a La Taverne player: the group goes with it.
        c:Party({ "Ann Tester" })
        a:Party({ "Cam Tester" }, "Cam Tester")
        net:Run(15)
        Check(f, a.ns.Groups:GetMine() == nil, "the lead is passed, and the group is still Ann's")
        local taken = c.ns.Groups:GetMine()
        Check(f, taken and taken.leader == c.name, "the lead is passed, and the group isn't Cam's")
        Expect(c, "Ann Cam", "the lead passed")
        -- Alone again, a new group, then invited to a party that isn't it: the group goes.
        c:Party({})
        a:Party({})
        net:Run(10)
        Post()
        Check(f, a.ns.Groups:GetMine(), "no group posted once alone again")
        a:Party({ "Una Stranger" }, "Una Stranger")
        net:Run(10)
        Check(f, a.ns.Groups:GetMine() == nil, "in another party, and my group is still posted")
        Check(f, not a.ns.Groups:CanPost(), "a group can be posted without the lead")
        return Errors(f, a, c)
    end }

S[#S + 1] = { name = "addon: someone leaves a group in progress: look for more, or remove it", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local a, c = Player(net, opts, "Ann Tester", "Alpha"), Player(net, opts, "Cam Tester", "Alpha")
        a:Login()
        c:Login()
        net:Run(60)
        local FULL = { "Una Stranger", "Dos Stranger", "Tri Stranger", "Qua Stranger" }
        local G = a.ns.Groups
        local function Party(n)
            local names = {}
            for i = 1, n do names[i] = FULL[i] end
            a:Party(names)
            net:Run(1)
        end
        local function Dialog() local w = a.env.LaTaverneConfirm_playerLeft return w and w:IsShown() and w end
        local function Click(i) a:Call(function() local b = Dialog().buttons[i] b:Click() end) net:Run(5) end
        local function Full()
            a:Call(function() G:Create("UBRS", {}, nil, "", { TANK = 0, HEALER = 0, DAMAGER = 5 }, {}) end)
            a:Call(function() G:GetMine().size = 5 G:GetMine().composition = { TANK = 0, HEALER = 0, DAMAGER = 5 } end)
            Party(4)
            net:Run(10)
            Check(f, G:GetState(G:GetMine()) == "running", "a full group isn't in progress")
        end
        Full()
        Check(f, not Dialog(), "asked, and nobody left")
        local posted = G:GetMine().created
        net:Run(600)
        -- One leaves in a fight, another a moment later: one question, after the fight, with both.
        a:Combat(true)
        Party(3)
        Party(2)
        net:Run(20)
        Check(f, not Dialog(), "asked in the fight")
        a:Combat(false)
        net:Run(5)
        Check(f, Dialog(), "not asked after the fight")
        if not Dialog() then return Errors(f, a, c) end
        local text = Dialog().text:GetText()
        Check(f, text:find("Qua Stranger, Tri Stranger have left", 1, true), "the question says: " .. text)
        Click(1)
        local seen = c.ns.Groups:GetListings()[1]
        Check(f, seen and c.ns.Groups:GetState(seen) == "midrun", "the group doesn't look for players again")
        Check(f, seen and c.ns.Groups:ListedAt(seen) > posted + 500, "the group isn't sorted as a fresh one")
        Check(f, seen and seen.created == posted, "when the group was posted is lost")
        Check(f, not Dialog(), "the question stays once answered")
        -- Complete again, then one leaves: asked again. They come back: the question goes.
        Party(4)
        net:Run(10)
        Party(3)
        net:Run(10)
        Check(f, Dialog(), "not asked the second time")
        Party(4)
        Check(f, not Dialog(), "they're back, and the question stays")
        -- Later: the others leaving don't ask again.
        Party(3)
        net:Run(10)
        if Dialog() then Click(3) else f[#f + 1] = "not asked the third time" end
        Check(f, G:GetMine() and G:GetState(G:GetMine()) == "running", "Later changed the group")
        Party(1)
        net:Run(10)
        Check(f, not Dialog(), "asked again after Later")
        a:Call(function() G:Delist() end)
        -- Remove.
        a:Party({})
        Full()
        Party(3)
        net:Run(10)
        if Dialog() then Click(2) else f[#f + 1] = "not asked for the new group" end
        Check(f, G:GetMine() == nil and #c.ns.Groups:GetListings() == 0, "Remove leaves the group listed")
        -- A name the game loses for a moment: nobody left.
        a:Party({})
        Full()
        Party(3)
        Party(4)
        net:Run(10)
        Check(f, not Dialog(), "asked, and they never left")
        -- I leave the party: nobody "left my group".
        a:Party({})
        net:Run(10)
        Check(f, not Dialog(), "asked, and it's me who left")
        -- Every boss dead: the run is over, nobody to look for.
        Full()
        a:Call(function()
            local kills = {}
            for id in pairs((a.ns.DungeonBosses(G:GetMine().dungeon))) do kills[id] = 1 end
            G:GetMine().kills = kills
        end)
        Party(3)
        net:Run(10)
        if Dialog() then
            local said = Dialog().text:GetText()
            Check(f, said:find("Every boss is dead", 1, true), "every boss dead, the question says: " .. said)
            Click(1)
            Check(f, G:GetMine() == nil, "every boss dead: the first button doesn't remove the group")
        else
            f[#f + 1] = "every boss dead: not asked"
        end
        return Errors(f, a, c)
    end }

S[#S + 1] = { name = "addon: auto-invite: a full party, and an old +1", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local on = { modules = { autoinvite = true } }
        local me, mate = Player(net, opts, "Ann Tester", "Alpha", on), Player(net, opts, "Cam Tester", "Alpha")
        local ally = Player(net, opts, "Bob Tester", "Beta")
        me:Login() mate:Login() ally:Login()
        net:Run(60)
        local I, s = me.ns.Invites, me.ns.db.invites
        s.auto, s.allied = true, true
        me:Call(I.Start, I)
        local function Plus(ago)
            ally:Call(function() ally.ns.Comm:SendAlly("CHAT", { m = "+1", t = ally.env.GetServerTime() - ago, c = "WARRIOR" }) end)
            net:Run(5)
        end
        -- Not the leader: said once, not at every try.
        me:Party({ "Una Stranger" }, "Una Stranger")
        Plus(300)
        Check(f, #I:GetQueue() == 0, "a +1 typed 5 minutes ago is invited")
        Plus(0)
        Check(f, #I:GetQueue() == 1, "a +1 typed now isn't in the queue")
        me:Fire("CHAT_MSG_GUILD", "+1", "Cam Tester") -- (a guildmate: invited without a click)
        net:Run(5)
        Check(f, #I:GetQueue() == 2 and I.blocked, "a guildmate's +1 isn't waiting for the lead")
        local changes = 0
        I:OnChange(function() changes = changes + 1 end)
        net:Run(10)
        Check(f, changes <= 1, "blocked, and the page is drawn again " .. changes .. " times in 10 s")
        -- The lead is mine: the reason goes, the invite too.
        me:Party({})
        net:Run(5)
        Check(f, not I.blocked, "alone, and still blocked: " .. tostring(I.blocked))
        return Errors(f, me, ally)
    end }

S[#S + 1] = { name = "addon: a group's bosses are counted, for everyone", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local a, c, d = Player(net, opts, "Ann Tester", "Alpha"), Player(net, opts, "Cam Tester", "Alpha"), Player(net, opts, "Dan Tester", "Alpha")
        for _, g in ipairs({ a, c, d }) do g:Login() end
        net:Run(60)
        a:Call(function() a.ns.Groups:Create("STOCKS", {}, nil, "", nil, {}) end)
        a:Party({ "Cam Tester" })
        c:Party({ "Ann Tester" }, "Ann Tester")
        net:Run(5)
        local function Boss(g, id, won)
            g:Dungeon(true)
            g:Boss(true, id)
            net:Run(30)
            g:Boss(false, id, won)
            net:Run(20)
        end
        local function Expect(what, when)
            local l = d.ns.Groups:GetListings()[1]
            local killed, total = nil, nil
            if l then killed, total = d.ns.Groups:Bosses(l) end
            local got = killed and (killed .. "/" .. total) or "nothing"
            Check(f, got == what, when .. ": " .. got .. ", not " .. what)
        end
        Expect("nothing", "just posted")
        Boss(a, 2756, true)
        Expect("1/5", "one killed")
        Boss(a, 2757, false)
        Expect("1/5", "a wipe")
        Boss(a, 1084, true)
        Expect("1/5", "another dungeon's boss")
        Boss(a, 2757, true)
        Expect("2/5", "two killed")
        -- The lead passed: the count goes with the group.
        c:Party({ "Ann Tester" })
        a:Party({ "Cam Tester" }, "Cam Tester")
        net:Run(15)
        Expect("2/5", "the lead passed")
        Boss(c, 2758, true)
        Expect("3/5", "the new leader's kill")
        net:Run(300)
        Boss(c, 2756, true)
        Expect("1/5", "the first boss again: a new run")
        -- Its row while in progress: said once, after the title, and nothing in the missing button's place.
        d.ns.Groups:GetListings()[1].started = true
        d.ns.db.showBusy = true
        d:Call(d.ns.UI.Toggle, d.ns.UI)
        d:Call(d.ns.UI.ShowPage, d.ns.UI, "browse")
        local shown = 0
        for _, w in ipairs(d.frames) do
            if w.leader and w.status and w.title and w:IsVisible() and w.leader:GetText():find("Cam Tester", 1, true) then
                shown = shown + 1
                Check(f, w.title:GetText():find(d.ns.L["In progress"], 1, true), "no state after the title: " .. w.title:GetText())
                Check(f, not w.button:IsShown() and w.status:GetText() == "", "said twice: " .. w.status:GetText())
            end
        end
        Check(f, shown == 1, shown .. " rows for the group in progress")
        d:Call(d.ns.UI.Toggle, d.ns.UI)
        -- In the list and in its tooltip.
        local lines, tip = {}, d.env.GameTooltip
        tip.AddLine = function(_, text) lines[#lines + 1] = tostring(text) end
        UseEverything(d)
        tip.AddLine = nil
        Check(f, table.concat(lines, "\n"):find("Bosses killed: 1/5", 1, true), "not in the group's tooltip")
        return Errors(f, a, c, d)
    end }

-- Allied chat --------------------------------------------------------------------------------------

-- Lines as they arrive at Ann's: from Bob's own La Taverne (Author) and from relays (Relay).
-- Returns the allied lines she sees, in order.
local function Lines(seed, opts, play)
    local net = Game.Net(seed)
    local a, b = Player(net, opts, "Ann Tester", "Alpha"), Player(net, opts, "Bob Tester", "Beta")
    local r, r2 = Player(net, opts, "Rey Tester", "Beta"), Player(net, opts, "Sam Tester", "Beta")
    for _, g in ipairs({ a, b, r, r2 }) do g:Login() end
    net:Run(60)
    local base = a.env.GetServerTime()
    local from = #a.ns.db.allyLog
    local function Author(text, t) b.ns.Comm:SendAlly("CHAT", { m = text, t = base + t, c = "WARRIOR", f = 1 }) net:Run(2) end
    local function Relay(text, t, second)
        local who = second and r2 or r
        who.ns.Comm:SendAlly("RCHAT", { a = b.name, m = text, t = base + t, c = "WARRIOR", rp = a.ns.Relay.RP })
        net:Run(2)
    end
    play(Author, Relay, function(s) net:Run(s) end)
    local out = {}
    for i = from + 1, #a.ns.db.allyLog do out[#out + 1] = (a.ns.db.allyLog[i].m:gsub(" |cff808080.*$", "")) end
    return table.concat(out, " / "), a, b, r, r2
end

local function ChatCase(name, expected, play)
    S[#S + 1] = { name = "addon: allied chat, " .. name, once = true, run = function(seed, opts)
        local shown, a, b, r, r2 = Lines(seed, opts, play)
        local f = {}
        Check(f, shown == expected, "shown: " .. shown .. "; expected: " .. expected)
        return Errors(f, a, b, r, r2)
    end }
end

ChatCase("a late copy of a relayed line shows once", "pull", function(Author, Relay, Wait)
    Relay("pull", 0) Wait(60) Author("pull", 0)
end)
ChatCase("a late copy the relay's filter changed shows once", "what the ****", function(Author, Relay, Wait)
    Relay("what the ****", 1) Wait(60) Author("what the heck", 0)
end)
ChatCase("a late line the relay missed shows, its neighbour once", "second / first", function(Author, Relay, Wait)
    Relay("second", 5) Wait(60) Author("first", 0) Author("second", 5)
end)
ChatCase("two filtered lines close together, each once", "**** one / **** two", function(Author, Relay, Wait)
    Relay("**** one", 0) Relay("**** two", 2) Wait(60) Author("darn two", 2) Author("darn one", 0)
end)
S[#S + 1] = { name = "addon: allied chat, a line over a minute late says when it was typed", once = true,
    run = function(seed, opts)
        local f = {}
        local _, a, b, r = Lines(seed, opts, function() end)
        -- Sent at this second of a minute, typed so long before: has it the "typed at" note?
        local function Noted(second, late)
            local now = a.env.GetServerTime()
            a.net:Run((second - now) % 60 + 60)
            now = a.env.GetServerTime()
            local log = a.ns.db.allyLog
            local text, from = "line at " .. second .. ", " .. late .. " s late", #log
            r.ns.Comm:SendAlly("RCHAT", { a = b.name, m = text, t = now - late, c = "WARRIOR", rp = a.ns.Relay.RP })
            a.net:Run(2)
            Check(f, #log == from + 1, text .. ": not shown once")
            return #log > from and log[#log].m:find("|cff808080", 1, true) ~= nil
        end
        Check(f, not Noted(45, 30), "a line typed in the same minute has the note")
        Check(f, not Noted(10, 30), "a line typed 30 s ago, the minute before, has the note")
        Check(f, Noted(10, 75), "a line typed 75 s ago has no note")
        return Errors(f, a, b, r)
    end }
ChatCase("the same line typed twice shows twice", "+1 / +1", function(Author, Relay, Wait)
    Author("+1", 0) Author("+1", 3) Wait(5) Relay("+1", 0) Relay("+1", 3)
end)
ChatCase("two relays at once show a line once", "hello", function(_, Relay)
    Relay("hello", 0) Relay("hello", 1, true)
end)

-- Notes --------------------------------------------------------------------------------------------

S[#S + 1] = { name = "addon: a personal note is cut between letters", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        me:Login()
        local N, long = me.ns.Notes, ("é"):rep(500)
        N.Set("Bob Tester", long)
        Check(f, N.Get("Bob Tester") == long, "500 accented letters don't fit")
        N.Set("Bob Tester", "a" .. ("é"):rep(600))
        Check(f, N.Get("Bob Tester") == "a" .. ("é"):rep(499), "cut elsewhere than after 500 letters")
        Check(f, me.ns.Groups.CleanRequestNote(" " .. ("é"):rep(70)) == ("é"):rep(me.ns.Groups.REQUEST_NOTE_MAX), "a join request's note is cut elsewhere")
        N.Set("Bob Tester", "  ")
        Check(f, N.Get("Bob Tester") == nil, "an empty note is kept")
        return Errors(f, me)
    end }

-- The public API (MODULES.md) ------------------------------------------------------------------------

S[#S + 1] = { name = "addon: another addon's module, its messages and its limits", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local function Load(name, guild, on)
            local g = Player(net, opts, name, guild, { modules = { My_Raids = on } })
            g.got = {}
            g.m = g.env.LaTaverne:RegisterModule({ key = "My_Raids", label = "Raids", messages = { "SIGN" } })
            g.m:On("SIGN", function(sender, p, info) g.got[#g.got + 1] = sender .. " " .. tostring(p.x) .. " " .. info.scope end)
            g:Login()
            return g
        end
        local a, b, off = Load("Ann Tester", "Alpha"), Load("Bob Tester", "Beta"), Load("Cam Tester", "Alpha", false)
        net:Run(60)
        Check(f, a.m:Send("SIGN", { x = 1 }, "ally"), "not sent to the allies")
        Check(f, a.m:Send("SIGN", { x = 2 }, "guild"), "not sent to the guild")
        net:Run(10)
        Check(f, table.concat(b.got, ",") == "Ann Tester 1 ally", "the ally got: " .. table.concat(b.got, ","))
        Check(f, #off.got == 0 and not off.m:Send("SIGN", {}, "guild"), "a module that's off sends or receives")
        Check(f, not a.m:Send("SIGN", { x = ("x"):rep(2000) }, "guild"), "a message too big was sent")
        local sent = 0
        for _ = 1, 50 do if a.m:Send("SIGN", { x = 3 }, "guild") then sent = sent + 1 end end
        Check(f, sent == 28, sent .. " more messages in a minute, 28 expected (30 with the first two)")
        for what, spec in pairs({ ["a bad key"] = { key = "a b" }, ["a taken key"] = { key = "chat" }, ["a bad type"] = { key = "Ok", messages = { "a.b" } } }) do
            Check(f, not pcall(a.env.LaTaverne.RegisterModule, a.env.LaTaverne, spec), what .. " is accepted")
        end
        return Errors(f, a, b, off)
    end }

-- The game probe (GameProbe.lua) -----------------------------------------------------------------------

S[#S + 1] = { name = "addon: the game probe asks once per situation, and again when it must", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        local combat, calls, build = false, 0, "60000"
        me.api.InCombatLockdown = function() return combat end
        me.api.GetGuildEventInfo = function() calls = calls + 1 return "invite", "Secretname Player" end
        me.api.GetBuildInfo = function() return "1.60.1", build, "Jan 1 2026", 16001 end
        me:Login()
        net:Run(30)
        Check(f, me.ns.db.gameProbe == nil and calls == 0, "it runs without being turned on")
        me:Slash("gameprobe on")
        net:Run(60)
        local p = me.ns.db.gameProbe
        Check(f, p.checks.api.done and not p.checks.api.err, "api: " .. tostring(p.checks.api.err or "not done"))
        Check(f, p.checks.widgets.done and not p.checks.widgets.err, "widgets: " .. tostring(p.checks.widgets.err or "not done"))
        Check(f, p.checks.values.data.world and p.checks.values.data.world.done, "world: not read")
        Check(f, calls == 1, "asked " .. calls .. " times in one situation, not once")
        Check(f, me:Said('"world" is complete'), "a finished situation isn't said")
        local from = #me.printed + 1
        -- A target shows up later: its calls then, the others not again.
        Check(f, p.checks.values.data.world["UnitLevel(target)"] == nil, "no target, and its level is noted")
        me.api.UnitExists = function(u) return u == "player" or u == "target" end
        net:Run(20)
        Check(f, p.checks.values.data.world["UnitLevel(target)"] ~= nil and calls == 1, "a later target isn't looked at")
        Check(f, not me:Said("is complete", from), "a finished situation is said again")
        me.combat, combat = true, true
        me.api.issecretvalue = function(v) return v == 40 end -- (my level hidden in a fight)
        net:Run(20)
        local fight = p.checks.values.data["world+combat"]
        Check(f, fight and fight.done and fight["UnitLevel(player)"][1] == "secret", "a value hidden in a fight isn't noted")
        Check(f, tostring(fight and fight["GetGuildInfoText()"]):find("not asked"), "the Guild Info is asked for in a fight")
        me.combat, combat = false, false
        for i = 1, 6 do me:Fire("CHAT_MSG_GUILD", "a private line " .. i, "Bob Tester") net:Run(1) end
        net:Run(10)
        for i = 1, 6 do me:Fire("CHAT_MSG_GUILD", "a private line " .. i, "Bob Tester") net:Run(1) end
        local heard = p.checks.events.data.CHAT_MSG_GUILD
        Check(f, heard and heard.world and #heard.world == 2, "an event isn't kept twice, then left alone")
        Check(f, calls == 2, "asked " .. calls .. " times in two situations")
        -- Nobody's name nor words in it.
        local function Search(t, path)
            for k, v in pairs(t) do
                for _, x in ipairs({ k, v }) do
                    if type(x) == "string" and (x:find("Secretname") or x:find("Tester") or x:find("private")) then
                        f[#f + 1] = "written down: " .. path .. " " .. x
                    end
                end
                if type(v) == "table" then Search(v, path .. "." .. tostring(k)) end
            end
        end
        Search(p, "gameProbe")
        -- The next login: still on, nothing asked again; a new build: everything, the old answers kept.
        local function Again()
            me.online = false
            local net2 = Game.Net(seed)
            local g = Player(net2, opts, "Ann Tester", "Alpha", { db = me.env.LaTaverneDB })
            g.api.GetGuildEventInfo, g.api.GetBuildInfo = me.api.GetGuildEventInfo, me.api.GetBuildInfo
            g:Login()
            net2:Run(60)
            Errors(f, g)
            return g
        end
        local g = Again()
        Check(f, calls == 2, "asked again after a reload")
        Check(f, not g:Said("is complete"), "a finished situation is said again after a reload")
        Check(f, g:Said("game probe: on"), "no reminder at login")
        build = "60001"
        Again()
        p = me.env.LaTaverneDB.gameProbe
        Check(f, calls == 3 and p.prev and p.prev.checks.values.data["world+combat"], "a new game build doesn't start over")
        p.checks.values.v = 0
        Again()
        Check(f, calls == 4 and p.checks.api.done, "a check whose number changed isn't redone")
        g = Again()
        g:Slash("gameprobe off")
        local n = #p.checks.values.data
        g.net:Run(30)
        Check(f, not p.on and n == #p.checks.values.data, "off, it still runs")
        return Errors(f, me)
    end }

-- The keyword sets page and the time limit: everything applies at once, and the other inviters
-- hear about the words once.
S[#S + 1] = { name = "addon: auto-invite: keyword sets and the time limit", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local old = { modules = {}, invites = { autoOff = 45, set = 2, sets = {
            { name = "Usual", words = { "+1", "inv" } }, { name = "Raid", words = { "raid" } }, { name = "Two", words = { "+2" } } } } }
        local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { autoinvite = true }, db = old })
        me:Login()
        net:Run(30)
        local ns, I, s = me.ns, me.ns.Invites, me.ns.db.invites
        Check(f, s.autoOff == 45 and s.set == 2 and #s.sets == 3 and s.sets[2].words[1] == "raid", "saved sets or limit changed at login")
        local told, words = 0, nil
        local send = ns.Comm.Send
        ns.Comm.Send = function(self, kind, p, ...)
            if kind == "INVITING" then told, words = told + 1, p.w and table.concat(p.w, ",") or "off" end
            return send(self, kind, p, ...)
        end
        local function Do(fn, ...) me:Call(fn, ...) end
        Do(ns.UI.Toggle, ns.UI)
        Do(ns.UI.ShowPage, ns.UI, "autoinvite")
        local q = ns.UI:Panel("autoinvite")

        -- The time limit: another one saved is in the list; picking one while on extends it.
        local texts, ticked = Game.Pick(q.length)
        Check(f, table.concat(texts, "|") == "15 min|30 min|45 min|60 min|120 min" and ticked == "45 min", "the saved limit isn't in the list: " .. table.concat(texts, "|"))
        Do(I.Start, I)
        net:Run(600)
        Check(f, I:MinutesLeft() == 35, "35 min left expected, " .. I:MinutesLeft())
        Do(Game.Pick, q.length, "60 min")
        Check(f, s.autoOff == 60 and I:MinutesLeft() == 60, "picking a length doesn't extend it")
        Check(f, #Game.Pick(q.length) == 4, "a limit no longer used stays in the list")

        -- Edit opens the set in use. Words: commas, blanks, duplicates, one too long.
        Do(q.edit.Click, q.edit)
        local p = ns.UI:Panel("autoinviteSettings")
        Check(f, p:IsVisible() and p.name:GetText() == "Raid", "Edit doesn't open the set in use")
        told = 0
        Do(Game.Type, p.add, "inv, invite", true)
        Do(Game.Type, p.add, " INV! , ,!, Raid", true)
        Check(f, table.concat(s.sets[2].words, "|") == "raid|inv|invite", "words: " .. table.concat(s.sets[2].words, "|"))
        Check(f, p.add:HasFocus() and p.add:GetText() == "", "the box isn't ready for the next word")
        local long = ("x"):rep(41)
        Do(Game.Type, p.add, "ok, " .. long, true)
        Check(f, #s.sets[2].words == 4 and p.add:GetText() == long and p.note:GetText():find("40"), "a word too long isn't left in the box")
        Do(p.tags[1].remove.Click, p.tags[1].remove)
        Check(f, table.concat(s.sets[2].words, "|") == "inv|invite|ok", "the wrong word was removed")
        Check(f, told == 0, "told before the end of the changes")
        net:Run(3)
        Check(f, told == 1 and words == "inv,invite,ok", "told " .. told .. " times: " .. tostring(words))

        -- Another inviter's words are orange, for the set shown even when it isn't the one in use.
        Do(Game.Type, p.add, "")
        Do(I.FakeRunners, I, true)
        Check(f, p.note:GetText():find("Gaspard Lenoir") and p.tags[1].text:GetText():find("ff9900") and not p.tags[2].text:GetText():find("ff9900"), "shared words aren't marked")
        Do(p.Edit, p, s.sets[3])
        Check(f, p.note:GetText():find("Ysolde Marchal") and s.set == 2, "the set shown isn't the one compared, or it became the one in use")
        Do(I.FakeRunners, I, false)
        Check(f, p.note:GetText() == "", "the line stays without inviters")

        -- The name: kept when another set is picked, on Enter, when the page hides; not empty, not after Escape.
        Do(Game.Type, p.name, "Second")
        Do(p.Edit, p, s.sets[1])
        Check(f, s.sets[3].name == "Second" and s.sets[1].name == "Usual" and p.name:GetText() == "Usual", "a name typed, then another set: lost or on the wrong one")
        Do(Game.Type, p.name, "  ", true)
        Check(f, s.sets[1].name == "Usual" and p.name:GetText() == "Usual", "an empty name was kept")
        Do(Game.Type, p.name, "Nope")
        Do(p.name:GetScript("OnEscapePressed"), p.name)
        Check(f, s.sets[1].name == "Usual" and p.name:GetText() == "Usual", "Escape kept the name")
        Do(Game.Type, p.name, "First")
        Do(ns.UI.ShowPage, ns.UI, "autoinvite")
        Check(f, s.sets[1].name == "First", "the name is lost when the page hides")

        -- Words of a set not in use: nobody is told. Then a stop before the 2 seconds: neither.
        Do(ns.UI.ShowPage, ns.UI, "autoinviteSettings")
        told = 0
        Do(Game.Type, p.add, "one", true)
        net:Run(5)
        Check(f, told == 0, "told about a set that isn't in use")
        Do(p.Edit, p, s.sets[2])
        Do(Game.Type, p.add, "two", true)
        Do(I.Stop, I)
        net:Run(5)
        Check(f, told == 1 and words == "off", "told after a stop")

        -- New set, 25 words, then delete the one in use while on.
        Do(p.newSet.Click, p.newSet)
        Check(f, #s.sets == 4 and p.name:HasFocus() and p.name:GetText() == "Set 4" and s.set == 2, "New set")
        local many = {}
        for i = 1, 25 do many[i] = "word" .. i end
        Do(Game.Type, p.add, table.concat(many, ","), true)
        Check(f, #s.sets[4].words == 25 and p.tags[25]:IsVisible(), "25 words")
        Do(I.Start, I)
        Do(p.Edit, p, s.sets[2])
        told = 0
        Do(p.delete.Click, p.delete)
        Check(f, #s.sets == 4 and ns.IsConfirmDialogShown("deleteKeywordSet"), "deleted without asking")
        local yes = me.env.LaTaverneConfirm_deleteKeywordSet.buttons[1]
        Do(yes.Click, yes)
        Check(f, #s.sets == 3 and s.set == 1 and p.name:GetText() == "Second", "after a delete: " .. p.name:GetText())
        Check(f, told == 1 and words:find("^%+1,inv"), "the others aren't told about the words left")
        for _ = 1, 2 do Do(I.DeleteSet, I, s.sets[#s.sets]) end
        Do(I.DeleteSet, I, s.sets[1])
        Check(f, #s.sets == 1 and not p.delete:IsEnabled(), "the last set can be deleted")
        return Errors(f, me)
    end }

-- Names on the auto-invite page: class icon, the allied guild's tag, the usual tooltip and
-- right-click; a player nothing is known of keeps a plain name. Then the same in demo mode.
S[#S + 1] = { name = "addon: auto-invite: players' names, tags and tooltips", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local more = { modules = { autoinvite = true } }
        local me = Player(net, opts, "Ann Tester", "Alpha", more)
        local mate, ally = Player(net, opts, "Cam Tester", "Alpha", more), Player(net, opts, "Bob Tester", "Beta", more)
        me:Login() mate:Login() ally:Login()
        net:Run(60)
        local ns, I = me.ns, me.ns.Invites
        ns.db.invites.auto, ns.db.invites.allied, ns.db.invites.whispers = false, true, true
        me:Call(ns.UI.Toggle, ns.UI)
        me:Call(ns.UI.ShowPage, ns.UI, "autoinvite")
        me:Call(I.Start, I)
        me:Fire("CHAT_MSG_GUILD", "+1", "Cam Tester")
        ally:Call(function() ally.ns.Comm:SendAlly("CHAT", { m = "+1", t = ally.env.GetServerTime(), c = "WARRIOR" }) end)
        net:Run(10)
        ally:Call(ally.ns.Invites.Start, ally.ns.Invites)
        net:Run(10)
        local p = ns.UI:Panel("autoinvite")
        local function Rows(list)
            local rows = {}
            list:ForEachFrame(function(row, e) rows[e.name] = row end)
            return rows
        end
        local rows = Rows(p.queueList)
        local cam, bob = rows["Cam Tester"], rows["Bob Tester"]
        Check(f, cam and cam.name:GetText():find("UI-Classes-Circles", 1, true) and not cam.name:GetText():find("[AL]", 1, true), "a guildmate's name: " .. tostring(cam and cam.name:GetText()))
        Check(f, bob and bob.name:GetText():find("[BE]", 1, true), "an allied player without their tag: " .. tostring(bob and bob.name:GetText()))
        for name, row in pairs(rows) do
            local tip = table.concat(row.tipLines(), "\n")
            Check(f, row.tipName == name and tip:find(name, 1, true) and tip:find(ns.L["waiting"], 1, true), "the tooltip of " .. name .. ": " .. tip)
        end
        me:Call(I.Remove, I, "Bob Tester")
        bob = Rows(p.resultList)["Bob Tester"]
        Check(f, bob and bob.name:GetText():find("[BE]", 1, true) and bob.tipName == "Bob Tester", "the tag is lost in the results")
        -- The one other inviter on the keyword sets page.
        me:Call(ns.UI.ShowPage, ns.UI, "autoinviteSettings")
        local sets = ns.UI:Panel("autoinviteSettings")
        Check(f, sets.note:GetText():find("[BE]", 1, true) and sets.noteHit.name == "Bob Tester", "the other inviter's name: " .. sets.note:GetText())
        me:Call(I.Stop, I)
        me:Call(ns.UI.ShowPage, ns.UI, "autoinvite")
        me:Call(ns.Demo.Start, ns.Demo)
        me:Call(ns.UI.ShowPage, ns.UI, "autoinvite")
        local tags, classes, plain = 0, 0, 0
        Check(f, ns.demo, "demo mode didn't start")
        p.queueList:ForEachFrame(function(row)
            local text = row.name:GetText()
            tags = tags + (text:find("[", 1, true) and 1 or 0)
            if text:find("|T", 1, true) then classes = classes + 1 else plain = plain + 1 end
            local tip = row.tipLines()
            for i, line in ipairs(tip) do
                Check(f, line ~= "" or tip[i + 1] ~= "", "two empty lines in a row in a tooltip")
                if line:find(ns.L["waiting"], 1, true) then Check(f, tip.nowrap and tip.nowrap[i], "the row's line can wrap in its tooltip") end
            end
        end)
        Check(f, tags == 1 and classes == 2 and plain == 1, "demo queue: " .. tags .. " tags, " .. classes .. " classes, " .. plain .. " plain")
        -- The recruiting page's names have the class icon too, before the name.
        me:Call(ns.UI.ShowPage, ns.UI, "recruiting")
        local r, seen = ns.UI:Panel("recruiting"), 0
        local function Icon(text, name)
            seen = seen + 1
            local icon, at = text:find("UI-Classes-Circles", 1, true), text:find(name, 1, true)
            Check(f, icon and at and icon < at, "recruiting, no class icon: " .. text)
        end
        r.candidates:ForEachFrame(function(row, e) Icon(row.name:GetText(), e.name) end)
        r.lines:ForEachFrame(function(row, e) if e.kind ~= "guild" and e.class then Icon(row.label:GetText(), e.name) end end)
        Check(f, seen >= 4, "recruiting: only " .. seen .. " players in demo mode")
        return Errors(f, me, mate, ally)
    end }

-- Demo mode, for screenshots: no page shows my real guild, its players, my favorites or my notes,
-- and nothing done meanwhile is saved.
S[#S + 1] = { name = "addon: demo mode: nothing real on the pages, nothing saved", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha", { modules = { autoinvite = true } })
        local mate, ally = Player(net, opts, "Cam Tester", "Alpha"), Player(net, opts, "Bob Tester", "Beta")
        me:Login() mate:Login() ally:Login()
        net:Run(60)
        local ns = me.ns
        local db = ns.db
        me:Call(ns.Favorites.Set, "Cam Tester", true)
        me:Call(ns.Favorites.Set, "Bob Tester", true)
        me:Call(ns.Notes.Set, "Cam Tester", "My real note")
        -- What's saved about players and guilds, as text.
        local function Saved()
            local out = {}
            for _, field in ipairs({ "favorites", "notes" }) do
                for key, rec in pairs(db[field] or {}) do out[#out + 1] = field .. " " .. key .. " " .. tostring(rec.text) end
            end
            for _, field in ipairs({ "guildSeen", "allySeen", "sched" }) do
                for key in pairs(db[field] or {}) do out[#out + 1] = field .. " " .. key end
            end
            table.sort(out)
            return table.concat(out, ", ")
        end
        local function Strings(value, word, seen)
            if type(value) == "string" then return value:lower():find(word, 1, true) ~= nil end
            if type(value) ~= "table" or seen[value] then return false end
            seen[value] = true
            for k, v in pairs(value) do if Strings(k, word, seen) or Strings(v, word, seen) then return true end end
            return false
        end
        local before = Saved()
        local dots, real = { guild = 0, ally = 0 }, ns.AllyMap.DemoDots
        ns.AllyMap.DemoDots = function(self, list)
            for _, d in ipairs(list) do dots[d.scope] = dots[d.scope] + 1 end
            return real(self, list)
        end
        me:Call(ns.Demo.Start, ns.Demo)
        Check(f, ns.demo, "demo mode didn't start")
        Check(f, dots.guild > 0 and dots.ally > 0, "on the map: " .. dots.guild .. " guildmates, " .. dots.ally .. " allies")

        local REAL, told, texts = { "Alpha", "Beta", "[AL]", "[BE]", "Cam Tester", "Bob Tester", "My real note", "secret12" }, {}, 0
        local function Look(page)
            local function Text(w)
                local text = w.IsVisible and w:IsVisible() and w.GetText and w:GetText()
                if type(text) ~= "string" then return end
                texts = texts + 1
                for _, word in ipairs(REAL) do
                    if text:find(word, 1, true) and not told[page .. word] then
                        told[page .. word] = true
                        f[#f + 1] = "the page " .. page .. " shows " .. word .. ": " .. text
                    end
                end
            end
            for _, w in ipairs(me.frames) do
                Text(w)
                for _, child in ipairs({ w:GetChildren() }) do Text(child) end
            end
        end
        for _, tab in ipairs(ns.tabs) do
            for _, page in ipairs(tab.pages or {}) do
                me:Call(ns.UI.ShowPage, ns.UI, page)
                if page == "network" then
                    local p = ns.UI:Panel("network")
                    p.open.offline = true
                    me:Call(p.Refresh, p)
                end
                net:Run(1)
                Look(page)
            end
        end
        Check(f, texts > 300, "only " .. texts .. " texts read")

        for _, l in ipairs(ns.Groups:GetListings()) do
            Check(f, not ns.IsBattleground(l.dungeon), "a made-up dungeon group is for a battleground: " .. l.dungeon)
        end

        -- The made-up favorites and notes.
        local all, online = ns.Favorites.All(), 0
        for _, rec in ipairs(all) do
            local m = ns.Guild:GetMember(rec.name)
            if m and m.online then online = online + 1 end
        end
        Check(f, #all == 4 and online == 2, #all .. " favorites, " .. online .. " guildmates online")

        -- A favorite, a note, every button, and the guild's news coming in.
        me:Call(ns.Favorites.Set, "Mira Vallon", true)
        me:Call(ns.Notes.Set, "Mira Vallon", "Made up")
        Check(f, ns.Favorites.Is("Mira Vallon") and ns.Notes.Get("Mira Vallon") == "Made up", "a favorite can't be added in demo mode")
        me:Call(ns.UI.Toggle, ns.UI)
        UseEverything(me)
        me:Fire("GUILD_ROSTER_UPDATE", false)
        me:Fire("PLAYER_GUILD_UPDATE", "player")
        me:Call(ns.Recipes.SaveMine, ns.Recipes)
        net:Run(60)
        Check(f, Saved() == before, "saved before: " .. before .. "; after: " .. Saved())
        for _, word in ipairs({ "compagnons", "veilleurs", "mira vallon" }) do
            Check(f, not Strings(me.env.LaTaverneDB, word, {}), "saved from demo mode: " .. word)
        end
        return Errors(f, me, mate, ally)
    end }

-- Professions -------------------------------------------------------------------------------------

-- Players with a small recipe list (Alchemy, IDs 1001 to 1010) already saved; knows: those a
-- player knows, with a skill of 225/300.
local function Crafter(net, opts, name, guild, knows)
    local ids = "rt,ru,rv,rw,rx,ry,rz,s0,s1,s2" -- (1001 to 1010 in base 36)
    local g = Player(net, opts, name, guild, { db = { modules = {}, recipes = { told = true,
        catalog = { format = 1, build = "1.60.1.71619", profs = { ["171"] = ids }, count = 10 } } } })
    g.env.C_Spell.GetSpellName = function(id) return id > 1000 and id <= 1010 and "Elixir " .. id or nil end
    g.env.C_TradeSkillUI.GetProfessionInfoByRecipeID = function()
        return { parentProfessionID = 171, parentProfessionName = "Alchemy" }
    end
    g.env.IsPlayerSpell = function(id) return knows and knows[id] or false end
    g.env.C_SkillInfo = { GetNumSkillLines = function() return knows and 1 or 0 end,
        GetSkillLineInfo = function() return { skillID = 171, rank = 225, maxRank = 300 } end }
    return g
end

-- The answers on screen: { { title, { [name] = row } }, ... }, and how often the list was set.
local function Parts(p)
    local parts, sets = {}, p.sets or 0
    p.answers:ForEachFrame(function(row, e)
        if e.part then parts[#parts + 1] = { title = row.title:GetText(), rows = {}, n = 0 }
        else
            local part = parts[#parts]
            part.rows[e.from], part.n = row.body, part.n + 1
        end
    end)
    return parts, sets
end

S[#S + 1] = { name = "addon: professions: answers in three parts, by who can help now", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Crafter(net, opts, "Ann Tester", "Alpha", { [1002] = true })
        local mate, ally = Crafter(net, opts, "Cam Tester", "Alpha", { [1001] = true }), Crafter(net, opts, "Bob Tester", "Beta", { [1001] = true })
        me:Login() mate:Login() ally:Login()
        net:Run(60)
        local ns, R = me.ns, me.ns.Recipes
        Check(f, R:IsReady(), "no recipe list")
        me:Call(ns.UI.Toggle, ns.UI)
        me:Call(ns.UI.ShowPage, ns.UI, "professions")
        local p = ns.UI:Panel("professions")
        local set = p.answers.SetDataProvider
        p.answers.SetDataProvider = function(...) p.sets = (p.sets or 0) + 1 return set(...) end
        local skill
        p.suggestions:ForEachFrame(function(row, e) if e.prof == 171 then skill = row.prof:GetText() end end)
        Check(f, skill == "225/300", "my skill beside the profession: " .. tostring(skill))
        Check(f, p.home:IsVisible() and not p.home.header:IsShown() and p.pick:IsVisible(), "the page opens on something else")

        -- Who has it: me first ("(you)", not counted), then the others with their skill.
        me:Call(p.OpenProfession, p, 171)
        net:Run(20)
        local parts = Parts(p)
        Check(f, #parts == 1 and parts[1].title == ns.L["Answered"] .. " (2)" and parts[1].n == 3, "a profession's answers: " .. tostring(parts[1] and parts[1].title))
        local rows = parts[1] and parts[1].rows or {}
        local own, cam, bob = rows["Ann Tester"], rows["Cam Tester"], rows["Bob Tester"]
        if not (own and cam and bob) then f[#f + 1] = "a player is missing" return Errors(f, me, mate, ally) end
        Check(f, own.name:GetText():find(ns.L["(you)"], 1, true) and not own.whisper:IsShown(), "my own row: " .. own.name:GetText())
        Check(f, cam.info:GetText() == "225/300" and cam.name:GetText():find("Map 1429", 1, true), "a guildmate's row: " .. cam.name:GetText())
        Check(f, bob.name:GetText():find("[BE]", 1, true), "an ally without their tag: " .. bob.name:GetText())

        -- A recipe's search, then the same recipe with no search on.
        me:Call(p.OpenRecipe, p, 1001)
        me:Call(p.ask.Click, p.ask)
        net:Run(20)
        parts = Parts(p)
        Check(f, #parts == 1 and parts[1].n == 2, "a recipe's answers")
        me:Call(ns.UI.Toggle, ns.UI)
        me:Call(ns.UI.Toggle, ns.UI)
        me:Call(ns.UI.ShowPage, ns.UI, "professions")
        Check(f, p.home:IsVisible() and not p.answers:IsVisible(), "back on the page, the recipe is still open")
        me:Call(p.OpenRecipe, p, 1001)
        local function Where(name)
            local list = Parts(p)
            for _, part in ipairs(list) do if part.rows[name] then return part.title, part.rows[name] end end
        end
        local ONLINE, EARLIER = ns.L["Online, answered before"], ns.L["Earlier answers"]
        Check(f, Where("Cam Tester") == ONLINE .. " (2)" and Where("Bob Tester") == ONLINE .. " (2)", "kept answers of players online: " .. tostring(Where("Cam Tester")))
        Check(f, p.status:GetText():find("^Last search"), "beside Search: " .. p.status:GetText())
        local _, row = Where("Bob Tester")
        Check(f, row and row.whisper:IsEnabled(), "an ally online can't be whispered")
        local tip = row and table.concat(row.tipLines(), "\n") or ""
        Check(f, tip:find("Elixir 1001", 1, true) and tip:find("Answered 1 min ago", 1, true), "the tooltip: " .. tip)

        -- A plain refresh doesn't set the list again; a player moving does, once.
        p.sets = 0
        net:Run(10)
        Check(f, p.sets == 0, "the list was set again " .. p.sets .. " times with nothing new")
        local function Roster(on)
            mate.online = on
            me:Fire("GUILD_ROSTER_UPDATE", false)
            p.sets = 0
            net:Run(5)
        end
        Roster(false)
        local title
        title, row = Where("Cam Tester")
        Check(f, title == EARLIER .. " (1)" and not row.whisper:IsEnabled() and p.sets == 1, "gone offline: " .. tostring(title) .. ", set " .. p.sets .. " times")
        Check(f, Where("Bob Tester") == ONLINE .. " (1)", "the count after one left")
        Roster(true)
        Check(f, Where("Cam Tester") == ONLINE .. " (2)" and p.sets == 1, "back online: " .. tostring(Where("Cam Tester")))
        ally.online = false
        net:Run(700)
        Check(f, Where("Bob Tester") == EARLIER .. " (1)", "an ally not heard from for 10 minutes: " .. tostring(Where("Bob Tester")))

        -- Demo mode: the three parts.
        me:Call(ns.Demo.Start, ns.Demo)
        me:Call(ns.UI.ShowPage, ns.UI, "professions")
        for _, open in ipairs({ function() p:OpenProfession(171) end, function() p:OpenRecipe(1001) p.ask:Click() end }) do
            me:Call(open)
            Check(f, #Parts(p) == 3, "demo mode: " .. #Parts(p) .. " parts")
        end
        return Errors(f, me, mate, ally)
    end }

S[#S + 1] = { name = "addon: professions: my last searches", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me, mate = Crafter(net, opts, "Ann Tester", "Alpha"), Crafter(net, opts, "Cam Tester", "Alpha", { [1009] = true })
        me:Login() mate:Login()
        net:Run(60)
        local ns, R = me.ns, me.ns.Recipes
        local asked, send, ally = 0, ns.Comm.Send, ns.Comm.SendAlly
        local function Count(kind) if kind == "RQ" or kind == "PQ" then asked = asked + 1 end end
        ns.Comm.Send = function(self, kind, ...) Count(kind) return send(self, kind, ...) end
        ns.Comm.SendAlly = function(self, kind, ...) Count(kind) return ally(self, kind, ...) end
        me:Call(ns.UI.Toggle, ns.UI)
        me:Call(ns.UI.ShowPage, ns.UI, "professions")
        local p = ns.UI:Panel("professions")
        -- Someone else's search isn't mine; one that didn't go out isn't kept.
        mate:Call(mate.ns.Recipes.Ask, mate.ns.Recipes, 1003)
        net:Run(10)
        local ready, allied = ns.Comm.IsReady, ns.Comm.IsAllyReady
        ns.Comm.IsReady, ns.Comm.IsAllyReady = function() return false end, function() return false end
        me:Call(R.Ask, R, 1004)
        ns.Comm.IsReady, ns.Comm.IsAllyReady = ready, allied
        net:Run(10)
        Check(f, #R:Recent() == 0, "a search that didn't go out, or someone else's, is kept")
        -- Nine recipes, the last one twice: eight kept, newest first.
        for i = 1, 10 do
            me:Call(R.Ask, R, 1000 + math.min(i, 9))
            net:Run(10)
        end
        Check(f, #R:Recent() == 8 and R:Recent()[1].id == 1009 and R:Recent()[8].id == 1002, "the searches kept: " .. #R:Recent())
        ns.db.recipes.recent[2].id = 999999 -- (a recipe the game no longer has)
        me:Call(p.Refresh, p)
        local shown = {}
        for _, row in ipairs(p.home.rows) do if row:IsVisible() then shown[#shown + 1] = row end end
        Check(f, #shown == 7 and p.home.header:IsShown() and p.pick:IsVisible(), "shown: " .. #shown)
        Check(f, shown[1].name:GetText() == "Elixir 1009" and shown[1].info:GetText():find(ns.L["1 answer"], 1, true), "the first: " .. tostring(shown[1].info:GetText()))
        Check(f, shown[2].info:GetText():find(ns.L["no answer"], 1, true), "with no answer: " .. shown[2].info:GetText())
        -- A click opens it in its profession, and sends nothing.
        net:Run(10)
        asked = 0
        me:Call(shown[1].Click, shown[1])
        net:Run(10)
        Check(f, asked == 0, "opening a last search sent " .. asked .. " questions")
        Check(f, p.chosenName:GetText() == "Elixir 1009" and p.where:GetText():find("Alchemy", 1, true) and p.back:IsShown(), "opened: " .. p.chosenName:GetText())
        Check(f, Parts(p)[1] and Parts(p)[1].rows["Cam Tester"], "its kept answers aren't there")
        return Errors(f, me, mate)
    end }

-- What the probe wrote down on a real boss, alone (December 2026): the fake one must answer the same.
S[#S + 1] = { name = "addon: a boss hides from the game probe what a real one does", once = true,
    run = function(seed, opts)
        local f, net = {}, Game.Net(seed)
        local me = Player(net, opts, "Ann Tester", "Alpha")
        me:Login()
        me:Slash("gameprobe on")
        me:Dungeon(true)
        net:Run(15)
        me:Boss(true)
        me:Target("A Boss")
        net:Run(15)
        local all = me.ns.db.gameProbe.checks.values.data
        local boss, calm = all["dungeon+boss"] or {}, all.dungeon or {}
        Check(f, boss.done and calm.done, "the dungeon or its boss isn't read")
        for _, key in ipairs({ "UnitName(target)", "UnitClass(target)", "UnitGUID(target)", "UnitIsAFK(player)" }) do
            Check(f, boss[key] and boss[key][1] == "secret", key .. " isn't hidden on a boss")
        end
        Check(f, calm["UnitIsAFK(player)"] and calm["UnitIsAFK(player)"][1] == false, "UnitIsAFK is hidden out of a fight")
        for _, d in ipairs({ boss, calm }) do
            Check(f, d["C_Map.GetBestMapForUnit(player)"] and d["C_Map.GetBestMapForUnit(player)"][1] ~= 1429, "a map in a dungeon")
        end
        Check(f, boss["C_ChatInfo.InChatMessagingLockdown()"] and boss["C_ChatInfo.InChatMessagingLockdown()"][1] == true, "no chat lockdown")
        Check(f, me:Said("dungeon+boss with a group"), "it doesn't ask for a boss with a group")
        me:Boss(false)
        net:Run(5)
        return Errors(f, me)
    end }

return S
