-- A fake game client, loose enough to run the whole addon: every file of the .toc and its
-- libraries, the windows included. world.lua plays the relay with strict fakes of the other
-- modules; here the modules are all real, and the game around them does just enough: frames
-- remember their text, scripts and visibility, lists build their rows, addon messages go from one
-- player to the others in the same guild or channel.
--   local net = Game.Net(seed)                 the clock, and the players who hear each other
--   local g = Game.New(net, { name =, guild =, modules = { map = false }, db =, addonDir = })
--   g:Combat(true)                         a fight starts
--   g:Dungeon(true)  g:Boss(true)          I'm in a dungeon, on a boss (then false: it's over)
--   g:Party({ "Bob Tester" }, "Bob Tester")  my party, and who leads it (nobody named: me; {}: alone)
--   g:Login()  net:Run(seconds)  g:Slash("call help")  g.ns  g.errors  g.printed
-- An unknown name of the game's API answers nothing (nil) when .luacheckrc knows it, and is nil
-- otherwise, as in the game. What the real game was seen to have or not have is in real.lua
-- (written from /taverne gameprobe): a method, a function or a name it lacks is missing here too.
local Real = require("real")
local Game = {}
Game.__index = Game

local SERVER_BASE = 1770000000

local function Strtrim(s) return (tostring(s):gsub("^%s+", ""):gsub("%s+$", "")) end
local function Nothing() end

-- A value the game hides from addons (a target's name in a dungeon's fight): using it, comparing it
-- to its kind or making a text of it is an error, as in the game. Testing it (if v then) is one
-- too in the game, which can't be done here.
local hidden = setmetatable({}, { __mode = "k" })
local secretMeta = {}
for _, op in ipairs({ "index", "newindex", "concat", "add", "sub", "mul", "div", "mod", "unm", "len", "eq", "lt", "le", "call", "tostring" }) do
    secretMeta["__" .. op] = function() error("a secret value was used", 2) end
end
local function Secret(v)
    local s = setmetatable({}, secretMeta)
    hidden[s] = type(v)
    return s
end

-- The names .luacheckrc lets the addon read.
local known
local function Known(dir)
    if known then return known end
    local f = assert(loadfile(dir .. "/../.luacheckrc"))
    local conf = {}
    setfenv(f, conf)()
    known = {}
    for _, name in ipairs(conf.read_globals) do known[name] = true end
    return known
end

-- Anything the game has that no test looks at: a table of functions that answer nothing.
local function Loose(own)
    return setmetatable(own or {}, { __index = function() return Nothing end, __call = Nothing })
end

local function Set(text)
    local set = {}
    for name in text:gmatch("%S+") do set[name] = true end
    return set
end
local ABSENT = Set(Real.absent)
local TABLES, METHODS, TEMPLATES = {}, {}, {}
for k, text in pairs(Real.tables) do TABLES[k] = Set(text) end
for k, text in pairs(Real.methods) do METHODS[k] = Set(text) end
for k, text in pairs(Real.templates) do TEMPLATES[k] = Set(text) end

-- One of the game's C_ tables: a function it doesn't have is nil.
local function Namespace(name, own)
    local has = TABLES[name]
    if not has then return Loose(own) end
    for k in pairs(own or {}) do assert(has[k], name .. "." .. k .. " isn't in the game: tests/sim/game.lua made it up") end
    return setmetatable(own or {}, { __index = function(_, k) if has[k] then return Nothing end end })
end

-- Widgets --------------------------------------------------------------------------------------

-- What a widget remembers lives in the widget's own table under STATE, out of the addon's way.
local STATE = {}
local W = {} -- the methods with an answer that matters; the others answer nothing

local function St(w) return rawget(w, STATE) end

local function Visible(w)
    while w do
        local s = St(w)
        if not s.shown then return false end
        w = s.parent
    end
    return true
end

local function Fire(w, script, ...)
    local s = St(w)
    if s.scripts[script] then s.scripts[script](w, ...) end
    for _, fn in ipairs(s.hooks[script] or {}) do fn(w, ...) end
end

-- OnShow / OnHide: the widget and what's shown inside it, as the game does.
local function FireTree(w, script)
    Fire(w, script)
    local list = {}
    for i, child in ipairs(St(w).children) do list[i] = child end
    for _, child in ipairs(list) do if St(child).shown then FireTree(child, script) end end
end

local meta = {}
local function NewWidget(kind, parent, game)
    local w = setmetatable({}, meta)
    rawset(w, STATE, { kind = kind, parent = parent, shown = true, scripts = {}, hooks = {}, children = {}, text = "",
        w = 0, h = 0, game = game or (parent and St(parent) and St(parent).game), points = {}, level = 1, scale = 1, attr = {} })
    if parent and St(parent) then table.insert(St(parent).children, w) end
    return w
end

-- A missing name starting with a capital: a method of the widget, or a part its template makes
-- (f.CloseButton): both work, it's a widget that can be called. Lower case: the addon's own, nil.
-- With only (a kind and templates the real game's lists have): just what's in those lists.
meta.__index = function(w, k)
    local s = St(w)
    local listed
    if s.only then
        listed = METHODS[s.only.kind][k]
        for _, t in ipairs(s.only.templates) do listed = listed or TEMPLATES[t][k] end
        if not listed then return nil end
    end
    if W[k] then return W[k] end
    if listed or type(k) == "string" and k:match("^%u") then
        s.parts = s.parts or {}
        if not s.parts[k] then s.parts[k] = NewWidget("part", w) end
        return s.parts[k]
    end
end
meta.__call = Nothing

function W:Show()
    local s = St(self)
    if s.shown then return end
    s.shown = true
    if Visible(self) then FireTree(self, "OnShow") end
end
function W:Hide()
    local s = St(self)
    if not s.shown then return end
    local was = Visible(self)
    s.shown = false
    if was then FireTree(self, "OnHide") end
    local focus = s.game and s.game.focus
    if focus and not Visible(focus) then focus:ClearFocus() end
end
function W:SetShown(on) if on then self:Show() else self:Hide() end end
function W:IsShown() return St(self).shown end
function W:IsVisible() return Visible(self) end
function W:SetScript(k, fn)
    if k == "OnKeyDown" and fn then St(self).keyboard = true end
    St(self).scripts[k] = fn
    St(self).hooks[k] = nil
end
function W:GetScript(k) return St(self).scripts[k] end
function W:HasScript() return true end
function W:HookScript(k, fn)
    local s = St(self)
    s.hooks[k] = s.hooks[k] or {}
    table.insert(s.hooks[k], fn)
end
function W:RegisterEvent(event) St(self).game:Register(self, event) return true end
function W:UnregisterEvent(event) St(self).game:Unregister(self, event) end
function W:UnregisterAllEvents() St(self).game:Unregister(self) end
function W:GetParent() return St(self).parent end
function W:SetParent(p) St(self).parent = p end
function W:GetChildren() return unpack(St(self).children) end
function W:GetName() return St(self).name end
function W:GetObjectType() return St(self).kind end
function W:IsObjectType(kind) return St(self).kind == kind end
function W:SetText(t)
    local s = St(self)
    t = t == nil and "" or tostring(t)
    local changed = s.text ~= t
    s.text = t
    if changed and s.kind == "EditBox" then Fire(self, "OnTextChanged", false) end
end
function W:SetFormattedText(...) self:SetText(string.format(...)) end
function W:GetText() return St(self).text end
function W:GetStringWidth() return 6 * #St(self).text end
W.GetTextWidth, W.GetUnboundedStringWidth = W.GetStringWidth, W.GetStringWidth
function W:GetStringHeight() return 12 end
function W:GetFontString()
    local s = St(self)
    s.fontString = s.fontString or NewWidget("FontString", self)
    return s.fontString
end
function W:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
function W:SetChecked(on) St(self).checked = on and true or false end
function W:GetChecked() return St(self).checked or false end
-- (which widget takes the keys: a key script turns its keyboard on, as in the game)
function W:EnableKeyboard(on) St(self).keyboard = on and true or false end
function W:IsKeyboardEnabled() return St(self).keyboard or false end
function W:SetEnabled(on) St(self).disabled = not on end
function W:Enable() St(self).disabled = false end
function W:Disable() St(self).disabled = true end
function W:IsEnabled() return not St(self).disabled end
function W:SetSize(a, b) St(self).w, St(self).h = a, b end
function W:SetWidth(a) St(self).w = a end
function W:SetHeight(a) St(self).h = a end
function W:GetWidth() return St(self).w end
function W:GetHeight() return St(self).h end
function W:GetSize() return St(self).w, St(self).h end
function W:GetRect() return 0, 0, St(self).w, St(self).h end
function W:GetCenter() return 500, 400 end
function W:GetLeft() return 100 end
function W:GetRight() return 100 + St(self).w end
function W:GetTop() return 600 end
function W:GetBottom() return 600 - St(self).h end
function W:SetPoint(...) table.insert(St(self).points, { ... }) end
function W:ClearAllPoints() St(self).points = {} end
function W:GetNumPoints() return #St(self).points end
function W:GetPoint(i)
    local p = St(self).points[i or 1]
    if p then return p[1], UIParent, p[1], 0, 0 end
end
function W:GetScale() return St(self).scale end
function W:SetScale(n) St(self).scale = n end
function W:GetEffectiveScale() return 1 end
function W:GetAlpha() return 1 end
function W:GetFrameLevel() return St(self).level end
function W:SetFrameLevel(n) St(self).level = n end
function W:GetFrameStrata() return St(self).strata or "MEDIUM" end
function W:SetFrameStrata(v) St(self).strata = v end
function W:SetAttribute(k, v) St(self).attr[k] = v end
function W:GetAttribute(k) return St(self).attr[k] end
function W:SetID(n) St(self).id = n end
function W:GetID() return St(self).id or 0 end
function W:IsMouseOver() return false end
function W:IsMouseEnabled() return true end
function W:IsProtected() return false end
function W:IsForbidden() return false end
-- The text box being typed in: one at a time; hiding it takes the focus away.
function W:HasFocus() return St(self).game.focus == self end
function W:SetFocus()
    local g = St(self).game
    if g.focus == self or not Visible(self) then return end
    if g.focus then g.focus:ClearFocus() end
    g.focus = self
    Fire(self, "OnEditFocusGained")
end
function W:ClearFocus()
    local g = St(self).game
    if g.focus ~= self then return end
    g.focus = nil
    Fire(self, "OnEditFocusLost")
end
function W:IsMultiLine() return false end
function W:IsMovable() return true end
function W:IsPlaying() return false end
function W:IsMenuOpen() return false end
function W:GetVerticalScroll() return 0 end
function W:GetVerticalScrollRange() return 0 end
function W:GetScrollPercentage() return 0 end
function W:GetNumLetters() return #St(self).text end
function W:GetCursorPosition() return 0 end
function W:GetNumber() return tonumber(St(self).text) or 0 end
function W:SetValue(v) St(self).value = v; Fire(self, "OnValueChanged", v) end
function W:GetValue() return St(self).value or 0 end
function W:GetTexCoord() return 0, 0, 0, 1, 1, 0, 1, 1 end
function W:GetTextColor() return 1, 1, 1, 1 end
function W:NumLines() return 0 end
function W:SetScrollChild(child) St(self).scrollChild = child; child:SetParent(self) end
function W:GetScrollChild() return St(self).scrollChild end
function W:CreateFontString(name) return St(self).game:Create("FontString", name, self) end
function W:CreateTexture(name) return St(self).game:Create("Texture", name, self) end
function W:CreateMaskTexture(name) return St(self).game:Create("MaskTexture", name, self) end
function W:CreateLine(name) return St(self).game:Create("Line", name, self) end
function W:CreateAnimationGroup(name) return St(self).game:Create("AnimationGroup", name, self) end
function W:CreateAnimation(_, name) return St(self).game:Create("Animation", name, self) end
function W:Click(button)
    if not self:IsEnabled() then return end
    if St(self).kind == "CheckButton" then self:SetChecked(not self:GetChecked()) end -- (before OnClick, as the game does)
    Fire(self, "OnClick", button or "LeftButton")
end
function W:AddMessage(text) table.insert(St(self).game.printed, text) end
-- Dropdowns: the menu's entries are built when it's set up, as when it opens.
function W:SetupMenu(generator) St(self).menu = generator; if generator then generator(self, Game.MenuRoot()) end end
function W:GenerateMenu() if St(self).menu then St(self).menu(self, Game.MenuRoot()) end end
-- Picks an entry of a La Taverne dropdown (ns.NewDropdown) by its text (nil: none). Returns every entry's text and which is ticked.
function Game.Pick(w, text)
    local texts, ticked, pick = {}, nil, nil
    w.generator(w, setmetatable({ CreateRadio = function(_, t, isSelected, set, data)
        texts[#texts + 1] = t
        if isSelected(data) then ticked = t end
        if t == text then pick = function() set(data) end end
    end }, { __index = function() return Nothing end }))
    if pick then pick() end
    return texts, ticked
end
-- Every text written in a widget and in what's inside it, shown ones only.
function Game.Texts(w, out)
    out = out or {}
    for _, child in ipairs(St(w).children) do
        if St(child).shown then
            if St(child).kind == "FontString" then out[#out + 1] = St(child).text end
            Game.Texts(child, out)
        end
    end
    return out
end
-- Types a text in a box, as a player does, then Enter if asked.
function Game.Type(box, text, enter)
    box:SetFocus()
    St(box).text = text
    Fire(box, "OnTextChanged", true)
    if enter then Fire(box, "OnEnterPressed") end
end
-- Lists: every row is built, by its element initializer.
function W:SetDataProvider(provider)
    local s = St(self)
    s.provider = provider
    s.rows = s.rows or {}
    if not s.view then return end
    for i, data in ipairs(provider.list) do
        if s.view.extent then s.view.extent(i, data) end
        s.rows[i] = s.rows[i] or NewWidget("Frame", self)
        s.rows[i].GetElementData = function() return data end
        s.view.init(s.rows[i], data)
    end
    s.count = #provider.list
end
function W:GetDataProvider() return St(self).provider end
function W:HasDataProvider() return St(self).provider ~= nil end
function W:ForEachFrame(fn)
    for i = 1, St(self).count or 0 do fn(St(self).rows[i], St(self).provider.list[i]) end
end

-- A menu being built: every entry's text, state and enabled function is asked, none is clicked.
function Game.MenuRoot()
    return setmetatable({}, { __index = function(_, k)
        if k == "CreateCheckbox" or k == "CreateRadio" then
            return function(_, _, isSelected, _, data) isSelected(data) return Game.MenuRoot() end
        elseif k == "CreateButton" or k == "CreateTitle" or k == "CreateDivider" then
            return function() return Game.MenuRoot() end
        end
        return Nothing
    end })
end

-- The clock and the players ----------------------------------------------------------------------

local Net = {}
Net.__index = Net

function Game.Net(seed)
    math.randomseed(seed or 1)
    return setmetatable({ now = 1000, seq = 0, timers = {}, players = {} }, Net)
end

function Net:After(delay, fn, owner)
    self.seq = self.seq + 1
    local t = { at = self.now + math.max(0.01, delay or 0), seq = self.seq, fn = fn, owner = owner }
    table.insert(self.timers, t)
    return t
end

-- Plays seconds of game: timers in order, OnUpdate of the shown frames twice a second (often
-- enough for the queues, and it keeps the test quick).
function Net:Run(seconds)
    local stop = self.now + seconds
    self.nextFrame = self.nextFrame or self.now
    while true do
        local best
        for i, t in ipairs(self.timers) do
            if not best or t.at < self.timers[best].at or (t.at == self.timers[best].at and t.seq < self.timers[best].seq) then best = i end
        end
        local at = best and self.timers[best].at or math.huge
        if self.nextFrame <= at and self.nextFrame <= stop then
            self.now = self.nextFrame
            self.nextFrame = self.now + 0.5
            for _, g in ipairs(self.players) do if g.online then g:Update(0.5) end end
        elseif at <= stop then
            local t = table.remove(self.timers, best)
            self.now = t.at
            if not t.cancelled and (not t.owner or t.owner.online) then
                if t.owner then t.owner:Call(t.fn) else t.fn() end
            end
        else
            break
        end
    end
    self.now = stop
end

-- One player -----------------------------------------------------------------------------------

-- fn, its error kept like the game's error handler would (and the rest goes on).
function Game:Call(fn, ...)
    local args, n = { ... }, select("#", ...)
    return xpcall(function() return fn(unpack(args, 1, n)) end, function(e) self:Error(e) end)
end

function Game:Error(e)
    self.errors[#self.errors + 1] = tostring(e) .. (self.verbose and "\n" .. debug.traceback() or "")
end

-- A function the game doesn't let addons call now: an error for the player, and no answer.
function Game:Blocked(name)
    self:Error("blocked by the game in a fight: " .. name .. "()\n" .. debug.traceback("", 3):match("LaTaverne/[^\n]*"))
    self:Fire("ADDON_ACTION_BLOCKED", "LaTaverne", "UNKNOWN()")
end

-- In a dungeon or out of it: the map restriction is on all along.
function Game:Dungeon(on)
    self.dungeon = on
    self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 4, on and 1 or 0)
    self:Fire("PLAYER_ENTERING_WORLD", false, false)
    self:Fire("ZONE_CHANGED_NEW_AREA")
end

-- A boss, with its fight: in the order the real game was seen to say it.
-- id: its encounter ID; won: it died (success 1; the real game sent no BOSS_KILL).
function Game:Boss(on, id, won)
    id = id or 2757
    if on then
        self:Combat(true)
        self.boss = true
        self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 1)
        self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 1)
        self:Fire("ENCOUNTER_START", id, "A Boss", 1, 5)
    else
        self.boss = false
        self:Fire("ENCOUNTER_END", id, "A Boss", 1, 5, won and 1 or 0, {})
        self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
        self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 5, 0)
        self:Combat(false)
    end
end

-- My party: the others' names (a player of this net, or anyone), and its leader's (nil: me). An
-- empty list: I'm alone again. Events in the order the real game was seen to send them.
function Game:Party(names, leader)
    local was, led = #self.party > 0, self.leader
    self.party = {}
    for i, name in ipairs(names) do
        local mate = { name = name, level = 53 }
        for _, o in ipairs(self.net.players) do if o.name == name then mate.guild, mate.level = o.guild, o.level end end
        self.party[i] = mate
    end
    local is = #names > 0
    self.leader = is and (leader or self.name) or nil
    if is and not was then self:Fire("GROUP_JOINED", 1, "Party-1-1") end
    if was and not is then self:Fire("GROUP_LEFT", 1, "Party-1-1") end
    self:Fire("GROUP_ROSTER_UPDATE")
    if is and self.leader ~= led then self:Fire("PARTY_LEADER_CHANGED") end
end

-- Targets a monster (nil: nobody).
function Game:Target(name)
    self.target = name
    self:Fire("PLAYER_TARGET_CHANGED")
end

-- A fight starts or ends.
function Game:Combat(on)
    self.combat = on
    self:Fire("ADDON_RESTRICTION_STATE_CHANGED", 0, on and 1 or 0)
    self:Fire(on and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
end

function Game:Create(kind, name, parent, template)
    local w = NewWidget(kind, parent, self)
    St(w).name, St(w).template = name, template
    if name then self.env[name] = w end
    local only = METHODS[kind] and { kind = kind, templates = {} }
    for t in (template or ""):gmatch("[%w_]+") do
        if not TEMPLATES[t] then only = nil end
        if only then only.templates[#only.templates + 1] = t end
    end
    St(w).only = only or nil
    if not (kind == "FontString" or kind:match("Texture$") or kind == "Line" or kind:match("^Animation")) then
        self.frames[#self.frames + 1] = w
    end
    return w
end

function Game:Register(w, event)
    self.events[event] = self.events[event] or {}
    for _, o in ipairs(self.events[event]) do if o == w then return end end
    table.insert(self.events[event], w)
end
function Game:Unregister(w, event)
    for e, list in pairs(self.events) do
        if not event or e == event then
            for i = #list, 1, -1 do if list[i] == w then table.remove(list, i) end end
        end
    end
end
function Game:Fire(event, ...)
    local list = {}
    for i, w in ipairs(self.events[event] or {}) do list[i] = w end
    for _, w in ipairs(list) do self:Call(Fire, w, "OnEvent", event, ...) end
end
function Game:Update(elapsed)
    for _, w in ipairs(self.frames) do
        local s = St(w)
        if (s.scripts.OnUpdate or s.hooks.OnUpdate) and Visible(w) then self:Call(Fire, w, "OnUpdate", elapsed) end
    end
end

-- An addon message, heard by its guild, its channel or its target (and by its sender).
local function SendAddon(self, prefix, text, dist, target)
    if self.boss then return 11 end -- (AddOnMessageLockdown: by its name, not seen yet)
    self.sent[#self.sent + 1] = { prefix = prefix, text = text, dist = dist, target = target, at = self.net.now }
    local channel = dist == "CHANNEL" and self.channels[tonumber(target)]
    for _, o in ipairs(self.net.players) do
        local hears
        if dist == "GUILD" then hears = o.guild and o.guild == self.guild
        elseif dist == "CHANNEL" then hears = channel and o:ChannelId(channel) > 0
        elseif dist == "WHISPER" then hears = o.name:lower() == tostring(target):lower() end
        if hears and o.online then
            self.net:After(0.1, function()
                if o.boss then return end -- (none came during a boss, in the real game)
                if channel then
                    local id = o:ChannelId(channel)
                    if id > 0 then o:Fire("CHAT_MSG_ADDON", prefix, text, dist, self.name, "", 0, id, channel, 0) end
                else
                    o:Fire("CHAT_MSG_ADDON", prefix, text, dist, self.name, "", 0, 0, "", 0)
                end
            end, o)
        end
    end
    return 0
end

function Game:ChannelId(name)
    for id, ch in pairs(self.channels) do if ch:lower() == tostring(name):lower() then return id end end
    return 0
end

-- The game's API as this player's client answers it.
local function NewEnv(self)
    local net, env = self.net, {}
    local names = Known(self.addonDir)
    local first, last = self.name:match("^(%S+)%s+(%S+)$")
    local guildmates = function()
        local list = {}
        for _, o in ipairs(net.players) do if o.guild and o.guild == self.guild then list[#list + 1] = o end end
        return list
    end
    local function Me(unit) return unit == "player" end
    -- v about my target: hidden in a dungeon's fight.
    local function Seen(v) if self.dungeon and self.combat then return Secret(v) end return v end
    local function Target(unit) return unit == "target" and self.target end
    -- party1 to party4. Seen in the real game in the open world, in a fight there too; whether a
    -- boss hides them isn't known yet: here it doesn't.
    local function Mate(unit) return type(unit) == "string" and self.party[tonumber(unit:match("^party(%d)$"))] or nil end
    local function MateName(unit) local m = Mate(unit) if m then return m.name:match("^(%S+)%s+(%S+)$") end end
    local RESTRICTED = { [0] = "combat", [1] = "boss", [4] = "dungeon", [5] = "boss" }
    local function Restricted(t) return RESTRICTED[t] and self[RESTRICTED[t]] or false end
    local function Timer(delay, fn, count)
        local t = { left = count }
        local function Step()
            if t.cancelled then return end
            if t.left then
                t.left = t.left - 1
                if t.left <= 0 then t.cancelled = true end
            end
            if not t.cancelled then net:After(delay, Step, self) end
            fn(t)
        end
        net:After(delay, Step, self)
        function t.Cancel() t.cancelled = true end
        function t.IsCancelled() return t.cancelled or false end
        return t
    end
    local api = {
        _G = env, format = string.format, strtrim = Strtrim, tinsert = table.insert, tremove = table.remove,
        strlower = string.lower, strupper = string.upper, strsub = string.sub, strfind = string.find, strmatch = string.match,
        strbyte = string.byte, strchar = string.char, strlen = string.len, gsub = string.gsub, max = math.max, min = math.min, floor = math.floor,
        wipe = function(t) for k in pairs(t) do t[k] = nil end return t end,
        table = setmetatable({ wipe = function(t) for k in pairs(t) do t[k] = nil end return t end }, { __index = table }),
        strsplit = function(sep, text, max)
            local out, from = {}, 1
            while true do
                local at = (not max or #out < max - 1) and text:find(sep, from, true)
                if not at then break end
                out[#out + 1] = text:sub(from, at - 1)
                from = at + #sep
            end
            out[#out + 1] = text:sub(from)
            return unpack(out)
        end,
        CopyTable = function(t)
            local function Copy(v)
                if type(v) ~= "table" then return v end
                local o = {}
                for k, x in pairs(v) do o[k] = Copy(x) end
                return o
            end
            return Copy(t)
        end,
        Mixin = function(t, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end,
        CreateFromMixins = function(...) return env.Mixin({}, ...) end,
        hooksecurefunc = function(t, name, fn)
            if type(t) == "string" then t, name, fn = env, t, name end
            local old = t[name]
            t[name] = function(...)
                local r = { old(...) }
                fn(...)
                return unpack(r)
            end
        end,
        securecall = function(fn, ...) if type(fn) == "string" then fn = env[fn] end return fn(...) end,
        securecallfunction = function(fn, ...) return fn(...) end,
        issecurevariable = function() return true end, -- (AceComm's queue)
        issecretvalue = function(v) return type(v) == "table" and hidden[v] ~= nil end,
        type = function(...)
            if select("#", ...) == 0 then return type() end
            local v = (...)
            return type(v) == "table" and hidden[v] or type(v)
        end, issecrettable = function() return false end,
        geterrorhandler = function() return function(e) self:Error(e) end end,
        seterrorhandler = Nothing,
        debugstack = function() return "" end, debugprofilestop = function() return os.clock() * 1000 end,
        print = function(...)
            local parts = {}
            for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
            self.printed[#self.printed + 1] = table.concat(parts, " ")
        end,
        RunNextFrame = function(fn) net:After(0, fn, self) end,
        GameTime_GetFormattedTime = function(hour, minute, wantAMPM) -- (the 12-hour clock, as GetCVarBool says)
            local text = string.format("%d:%02d", (hour + 11) % 12 + 1, minute)
            return wantAMPM and text .. (hour < 12 and " AM" or " PM") or text
        end,
        date = function(f, t) return os.date(f or "%c", t or (SERVER_BASE + math.floor(net.now))) end,
        time = function(t) return t and os.time(t) or SERVER_BASE + math.floor(net.now) end,
        GetTime = function() return net.now end,
        GetServerTime = function() return SERVER_BASE + math.floor(net.now) end,
        GetGameTime = function() return 20, 15 end,
        GetFramerate = function() return 60 end,
        GetLocale = function() return self.locale end,
        GetBuildInfo = function() return "1.60.1", "71619", "Dec 21 2026", 16001, "", " " end,
        GetRealmName = function() return "Realm" end, GetNormalizedRealmName = function() return "Realm" end,
        GetCVar = function() return "0" end, GetCVarBool = function() return false end,
        C_AddOns = Namespace("C_AddOns", { GetAddOnMetadata = function(_, k) return k == "Version" and self.version or nil end,
            IsAddOnLoaded = function(n) return n == "LaTaverne", n == "LaTaverne" end }),
        C_Timer = {
            After = function(delay, fn) net:After(delay, fn, self) end,
            NewTimer = function(delay, fn) return Timer(delay, fn, 1) end,
            NewTicker = function(delay, fn, count) return Timer(delay, fn, count) end,
        },
        -- Frames
        CreateFrame = function(kind, name, parent, template) return self:Create(kind, name, parent, template) end,
        CreateDataProvider = function(list) return Loose({ list = list or {}, GetSize = function(p) return #p.list end }) end,
        CreateScrollBoxListLinearView = function()
            return Loose({ SetElementInitializer = function(v, _, fn) v.init = fn end,
                SetElementExtentCalculator = function(v, fn) v.extent = fn end })
        end,
        ScrollUtil = Loose({ InitScrollBoxListWithScrollBar = function(box, _, view) St(box).view = view end }),
        MenuUtil = Loose({ CreateContextMenu = function(owner, generator) generator(owner, Game.MenuRoot()) end }),
        UISpecialFrames = {}, ScrollBoxConstants = { RetainScrollPosition = true },
        CreateVector2D = function(x, y) return { x = x, y = y, GetXY = function() return x, y end } end,
        GetCursorPosition = function() return 0, 0 end,
        GameTooltip_Hide = Nothing,
        PlaySound = function(id) self.sounds[#self.sounds + 1] = id end,
        SOUNDKIT = setmetatable({}, { __index = function(_, k) return k end }),
        Settings = Loose({ RegisterCanvasLayoutCategory = function() return Loose({ GetID = function() return 1 end }) end }),
        -- Me
        UnitName = function(unit)
            if Me(unit) then return first, last end
            if Target(unit) then return Seen(self.target), nil end
            return MateName(unit)
        end,
        UnitIsAFK = function(unit) if self.boss then return Secret(false) end return Me(unit) and self.afk or false end,
        UnitFullName = function(unit) if Me(unit) then return first, last end return MateName(unit) end,
        GetUnitName = function(unit) if Me(unit) then return self.name end return Mate(unit) and Mate(unit).name end,
        UnitGUID = function(unit) if Me(unit) then return "Player-1-" .. first end
            if Target(unit) then return Seen("Creature-0-1-1-1-1") end
            if Mate(unit) then return "Player-1-" .. (MateName(unit)) end end,
        UnitClass = function(unit) if Me(unit) then return "Warrior", "WARRIOR", 1 end
            if Target(unit) then return Seen("Warrior"), Seen("WARRIOR"), Seen(1) end
            if Mate(unit) then return "Mage", "MAGE", 8 end end,
        UnitLevel = function(unit) return Me(unit) and self.level or Mate(unit) and Mate(unit).level or 0 end,
        UnitExists = function(unit) return Me(unit) or (Target(unit) or Mate(unit)) and true or false end,
        UnitIsPlayer = function(unit) return Me(unit) or Mate(unit) ~= nil end, UnitIsConnected = function(unit) return Me(unit) or Mate(unit) ~= nil end,
        UnitIsUnit = function(a, b) return a == b end,
        UnitFactionGroup = function() return "Alliance", "Alliance" end,
        IsInGroup = function() return #self.party > 0 end, IsInRaid = function() return false end,
        GetNumGroupMembers = function() return #self.party > 0 and #self.party + 1 or 0 end,
        UnitInParty = function(unit) return #self.party > 0 and (Me(unit) or Mate(unit) ~= nil) end,
        UnitIsGroupLeader = function(unit)
            return self.leader ~= nil and self.leader == (Me(unit) and self.name or Mate(unit) and Mate(unit).name)
        end,
        UnitGroupRolesAssigned = function(unit) return #self.party > 0 and (Me(unit) or Mate(unit)) and "DAMAGER" or "NONE" end,
        IsInInstance = function() return self.dungeon, self.dungeon and "party" or "none" end, InCombatLockdown = function() return self.combat end,
        UnitAffectingCombat = function(unit) return Me(unit) and self.combat end,
        C_RestrictedActions = Namespace("C_RestrictedActions", {
            IsAddOnRestrictionActive = Restricted,
            GetAddOnRestrictionState = function(t) return Restricted(t) and 1 or 0 end }),
        IsResting = function() return false end, Ambiguate = function(n) return n end,
        -- Guild
        IsInGuild = function() return self.guild ~= nil end,
        GetGuildInfo = function(unit)
            local guild = self.guild
            if unit and not Me(unit) then guild = Mate(unit) and Mate(unit).guild end
            if guild then return guild, "Officer", 1, nil end
            return nil, nil, 0, nil
        end,
        GetGuildInfoText = function()
            if self.combat or self.boss then return self:Blocked("GetGuildInfoText") end
            return self.guild and self.info or ""
        end,
        GetNumGuildMembers = function() local n = #guildmates() return n, n end,
        GetGuildRosterInfo = function(i)
            local o = guildmates()[i]
            if o then return o.name, "Officer", 1, o.level, "Warrior", "Elwynn Forest", "", "", o.online, 0, "WARRIOR",
                0, 1, false, false, 3, "Player-1-" .. o.name:match("^%S+") end
        end,
        GetNumGuildEvents = function() return 0 end, GuildControlGetNumRanks = function() return 3 end,
        GuildControlGetRankName = function(i) return "Rank " .. i end,
        CanEditGuildInfo = function() return true end, CanGuildInvite = function() return true end,
        C_GuildInfo = Namespace("C_GuildInfo", { CanViewOfficerNote = function() return true end,
            GuildRoster = function() net:After(0.5, function() self:Fire("GUILD_ROSTER_UPDATE", false) end, self) end }),
        -- Chat and channels
        C_ChatInfo = Namespace("C_ChatInfo", {
            InChatMessagingLockdown = function() return self.boss end,
            RegisterAddonMessagePrefix = function() return 0 end,
            IsAddonMessagePrefixRegistered = function() return true end,
            SendAddonMessage = function(...) return SendAddon(self, ...) end,
            SendAddonMessageLogged = function(...) return SendAddon(self, ...) end,
            SwapChatChannelsByChannelIndex = function(a, b)
                self.channels[a], self.channels[b] = self.channels[b], self.channels[a]
            end,
        }),
        JoinTemporaryChannel = function(name)
            if self:ChannelId(name) == 0 then
                local id = 1
                while self.channels[id] do id = id + 1 end
                self.channels[id] = name
                net:After(0.1, function() self:Fire("CHAT_MSG_CHANNEL_NOTICE", "YOU_JOINED", "", "", "", "", "", 0, id, name) end, self)
            end
        end,
        LeaveChannelByName = function(name) local id = self:ChannelId(name) if id > 0 then self.channels[id] = nil end end,
        GetChannelName = function(which)
            local id = type(which) == "number" and which or self:ChannelId(which)
            if self.channels[id] then return id, self.channels[id], 0, false end
            return 0, nil, 0, false
        end,
        GetNumDisplayChannels = function() return 0 end,
        GetChatWindowInfo = function(i) return i == 1 and "General" or "", 0, 0, 0, 0, 0.16, i == 1, true, i == 1 and 1 or nil, false end,
        NUM_CHAT_WINDOWS = 10, MAX_WOW_CHAT_CHANNELS = 20,
        SendChatMessage = function(...) self.said[#self.said + 1] = { ... } end,
        CHAT_GUILD_GET = "|Hchannel:GUILD|h[Guild]|h %s: ", GUILD = "Guild", LEVEL = "Level", CANCEL = "Cancel", UNKNOWNOBJECT = "Unknown",
        ERR_ALREADY_IN_GROUP_S = "%s is already in a group.", ERR_DECLINE_GROUP_S = "%s declines your group invitation.",
        ChatTypeInfo = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end }),
        RAID_CLASS_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, colorStr = "ffffffff" } end }),
        CLASS_ICON_TCOORDS = setmetatable({}, { __index = function() return { 0, 1, 0, 1 } end }),
        ITEM_QUALITY_COLORS = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1, hex = "|cffffffff" } end }),
        QuestDifficultyColors = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end }),
        LOCALIZED_CLASS_NAMES_MALE = setmetatable({}, { __index = function(_, k) return k:sub(1, 1) .. k:sub(2):lower() end }),
        LE_PARTY_CATEGORY_HOME = 1, UIParent = NewWidget("Frame", nil, self),
        DEFAULT_CHAT_FRAME = NewWidget("ScrollingMessageFrame", nil, self),
        Minimap = NewWidget("Frame", nil, self), GetMinimapShape = function() return "ROUND" end, -- (LibDBIcon)
        -- The map: in Elwynn Forest
        GetZoneText = function() return "Elwynn Forest" end, GetSubZoneText = function() return "" end,
        C_Map = Namespace("C_Map", { GetBestMapForUnit = function() return self.dungeon and 1416 or 1429 end,
            GetPlayerMapPosition = function() return { x = 0.4, y = 0.6, GetXY = function() return 0.4, 0.6 end } end,
            GetMapInfo = function(id) return { mapID = id, name = "Map " .. tostring(id), mapType = 3, parentMapID = 1415 } end }),
        Enum = { ClubType = { BattleNet = 0, Character = 1, Guild = 2, Other = 3 },
            ClubStreamType = { General = 0, Guild = 1, Officer = 2, Discord = 3, Other = 4 },
            UIMapType = { Cosmic = 0, World = 1, Continent = 2, Zone = 3, Dungeon = 4, Micro = 5, Orphan = 6 },
            AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 },
            SendAddonMessageResult = { Success = 0, InvalidPrefix = 1, InvalidMessage = 2, AddonMessageThrottle = 3, InvalidChatType = 4,
                NotInGroup = 5, TargetRequired = 6, InvalidChannel = 7, ChannelThrottle = 8, GeneralError = 9, NotInGuild = 10,
                AddOnMessageLockdown = 11, TargetOffline = 12 } },
        C_XMLUtil = Loose({ GetTemplateInfo = function() return { type = "Frame" } end }),
        InputUtil = Loose({ IsGamepadUIEnabled = function() return false end }),
        TimeUtil = { BetterDate = function(f, t) return os.date(f, t) end, GetRecentTimeDate = Nothing },
        C_EventUtils = Namespace("C_EventUtils", { IsEventValid = function() return true end }),
        -- None of these: other addons.
        BugGrabber = false, OpenMapAPI = false, OpenMapDB = false, MapWiseAPI = false,
        LibStub = false, LaTaverne = false,
        ChatFrameMixin = {}, AddonCompartmentFrame = Loose({ registeredAddons = {} }),
        MapCanvasDataProviderMixin = {}, MapCanvasPinMixin = {}, BackdropTemplateMixin = {},
        SlashCmdList = {},
    }
    self.api = api
    setmetatable(env, { __index = function(_, k)
        local v = api[k]
        if v == false then return nil end
        if v ~= nil then return v end
        v = _G[k]
        if v ~= nil and k ~= "arg" and k ~= "require" then return v end
        if not names[k] or ABSENT[k] then return nil end
        -- A namespace, a frame or a function nobody looks at.
        v = k:match("^C_") and Namespace(k) or k:match("Frame%d*$") and self:Create("GameFrame", nil, api.UIParent) or Nothing
        if k == "GameTooltip" or k == "ChatFontNormal" or k == "GameFontHighlight" then v = self:Create("GameTooltip", nil, api.UIParent) end
        if k == "EventRegistry" or k == "ChatFrameUtil" then v = Loose() end
        if k == "ChatFrame1" then v = api.DEFAULT_CHAT_FRAME end
        api[k] = v
        return v
    end })
    return env
end

-- opts: name ("First Last"), guild, info (the Guild Info), modules ({ [key] = false or true }),
-- db (saved data to start with), locale, addonDir.
function Game.New(net, opts)
    local self = setmetatable({ net = net, name = opts.name or "Ann Tester", guild = opts.guild, info = opts.info or "",
        level = opts.level or 40, locale = opts.locale or "enUS", version = opts.version or "9.9.9", addonDir = opts.addonDir,
        errors = {}, printed = {}, sent = {}, said = {}, sounds = {}, events = {}, frames = {}, channels = {},
        online = true, combat = false, dungeon = false, boss = false, party = {}, verbose = opts.verbose }, Game)
    net.players[#net.players + 1] = self
    self.env = NewEnv(self)
    self.env.LaTaverneDB = opts.db or { modules = {} }
    for key, on in pairs(opts.modules or {}) do self.env.LaTaverneDB.modules[key] = on end
    self.ns = {}
    self.files = Game.Files(opts.addonDir)
    for _, file in ipairs(self.files) do
        local chunk = assert(loadfile(opts.addonDir .. "/" .. file))
        self:Call(setfenv(chunk, self.env), "LaTaverne", self.ns)
    end
    return self
end

-- The Lua files the .toc loads, in order, those named in its .xml files included.
function Game.Files(dir)
    local files = {}
    for line in io.lines(dir .. "/LaTaverne.toc") do
        local path = (line:gsub("%s+$", "")):match("^[^#%s].*$")
        if path then
            path = path:gsub("\\", "/")
            if path:match("%.xml$") then
                local folder = path:match("^(.*/)") or ""
                for xml in io.lines(dir .. "/" .. path) do
                    local script = xml:match('<Script file="([^"]+)"')
                    if script then files[#files + 1] = folder .. script:gsub("\\", "/") end
                end
            else
                files[#files + 1] = path
            end
        end
    end
    return files
end

function Game:Login()
    self:Fire("ADDON_LOADED", "LaTaverne")
    self:Fire("PLAYER_LOGIN")
    self:Fire("PLAYER_ENTERING_WORLD", true, false)
    self.net:Run(0.1)
end

function Game:Slash(text) self:Call(self.env.SlashCmdList.LATAVERNE, text) end

-- Did a chat line with this text come (plain text, since line `from`)?
function Game:Said(text, from)
    for i = from or 1, #self.printed do
        if tostring(self.printed[i]):find(text, 1, true) then return true end
    end
    return false
end

return Game
