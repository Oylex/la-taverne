local ADDON, ns = ...
ns.PerfMark("API")

-- The public API (plan 20, step 2): other addons add modules to La Taverne. How to write one:
-- MODULES.md at the repo's root; a small example in examples/LaTaverne_Example.
--
--   local LT = LaTaverne
--   if not LT or LT.API < 1 then return end
--   local m = LT:RegisterModule({ key = "MyAddon_Raids", label = "Raid signups", messages = { "SIGN" } })
--   m:On("SIGN", function(sender, payload, info) ... end)
--   m:Send("SIGN", { raid = "ONYXIA" }, "ally")
--
-- A module is a feature like La Taverne's own: a line in Options' Modules section ("from
-- MyAddon"), on or off after a reload; off, its handlers aren't registered and its tab, options,
-- minimap lines and tooltip lines don't show. Its messages go on their own prefix (Comm.EXT_PREFIX)
-- with their types namespaced ("MyAddon_Raids.SIGN"), through the same checks as La Taverne's
-- (from my guild, or from an allied guild on the alliance channel, vouching). The core limits
-- them: size, messages a minute, never queued when the channel isn't ready. A handler's error is
-- reported with the module's name and never stops La Taverne.
--
-- LT.API goes up only when something changes; what works with API 1 keeps working.

local API_VERSION = 1
local MAX_BYTES = 1500     -- a payload, serialized: about 6 messages of the game's 255 bytes
local PER_MINUTE = 30      -- messages a module sends a minute (guild and allies together)
local KEY_PATTERN = "^[%a][%w_]*$"

local AceSerializer = LibStub("AceSerializer-3.0")

local LT = { API = API_VERSION, version = ns.version }
LaTaverne = LT

local modules = {} -- [key] = the module object

local function Fail(what) error("LaTaverne API: " .. what, 3) end

-- The module object --------------------------------------------------------------------------

local Module = {}
Module.__index = Module

-- Is it on (Options, Modules)? Read once at load: a change takes a reload.
function Module:IsOn() return ns.FeatureOn(self.key) end

-- fn(sender, payload, info): a message of this module. info = { scope = "guild" or "ally",
-- guild (the sender's), tag (an allied guild's tag), vouch (an allied sender's state:
-- "confirmed", "unverified", "disputed"... nil before any check), isSelf }. payload's g, ver and n
-- are La Taverne's own fields.
function Module:On(msgType, fn)
    if type(fn) ~= "function" then Fail("On: the handler must be a function") end
    if not self.types[msgType] then Fail("On: " .. tostring(msgType) .. " isn't in the module's messages") end
    local key = self.key
    local full = key .. "." .. msgType
    local function Wrap(scope)
        return function(sender, payload, isSelf)
            local info = { scope = scope, guild = payload.g, isSelf = isSelf and true or false }
            if scope == "guild" then
                info.guild = ns.Guild:GetName()
            else
                info.tag = ns.Alliance:GetTag(payload.g)
                info.vouch = ns.Vouch and ns.Vouch:GetState(sender) or nil
            end
            local ok, err = pcall(fn, sender, payload, info)
            if not ok then
                geterrorhandler()(format("LaTaverne module %s (%s), message %s: %s", key, self.addon or "?", msgType, tostring(err)))
            end
        end
    end
    ns.WhenReady(function()
        if not ns.FeatureOn(key) then return end
        ns.Comm:On(full, Wrap("guild"))
        ns.Comm:OnAlly(full, Wrap("ally"))
    end)
end

-- Send to my guild ("guild") or to the allied guilds ("ally"). priority: "BULK" (default) or
-- "NORMAL". Returns true when it went out (or to the game's own queue), false otherwise (off,
-- not ready, too big, too many this minute).
function Module:Send(msgType, payload, scope, priority)
    if not self.types[msgType] then Fail("Send: " .. tostring(msgType) .. " isn't in the module's messages") end
    if scope ~= "guild" and scope ~= "ally" then Fail("Send: scope must be \"guild\" or \"ally\"") end
    if payload ~= nil and type(payload) ~= "table" then Fail("Send: the payload must be a table") end
    if not ns.db or not ns.FeatureOn(self.key) then return false end
    if scope == "ally" and not ns.Alliance:IsActive() then return false end
    payload = payload or {}
    if #AceSerializer:Serialize(payload) > MAX_BYTES then
        ns.Comm:LogNote(format("module %s: %s not sent, payload over %d bytes", self.key, msgType, MAX_BYTES), "module message too big")
        return false
    end
    local now = GetTime()
    local sent = self.sent
    while #sent > 0 and now - sent[1] > 60 do table.remove(sent, 1) end
    if #sent >= PER_MINUTE then
        ns.Comm:LogNote(format("module %s: %s not sent, over %d messages a minute", self.key, msgType, PER_MINUTE), "module over its rate")
        return false
    end
    local prio = priority == "NORMAL" and "NORMAL" or "BULK"
    local full = self.key .. "." .. msgType
    local ok
    if scope == "guild" then
        ok = ns.Comm:Send(full, payload, prio, true, nil, ns.Comm.EXT_PREFIX)
    else
        ok = ns.Comm:SendAlly(full, payload, prio, true, ns.Comm.EXT_PREFIX)
    end
    if ok then sent[#sent + 1] = now end
    return ok and true or false
end

-- Its parts of La Taverne's window and menus: the same specs as La Taverne's own (Core.lua's
-- comments), shown only while the module is on.
local function Owned(self, spec)
    if type(spec) ~= "table" then Fail("the spec must be a table") end
    spec.feature = self.key
    return spec
end
function Module:RegisterTab(spec)
    Owned(self, spec)
    if type(spec.key) ~= "string" then Fail("RegisterTab: key needed") end
    spec.key = self.key .. "." .. spec.key
    ns.RegisterTab(spec)
end
function Module:RegisterOptions(spec) ns.RegisterOptions(Owned(self, spec)) end
function Module:RegisterMinimap(spec) ns.RegisterMinimap(Owned(self, spec)) end
function Module:RegisterPlayerLines(spec) ns.RegisterPlayerLines(Owned(self, spec)) end
function Module:RegisterTutorialStep(spec)
    Owned(self, spec)
    if type(spec.id) ~= "string" then Fail("RegisterTutorialStep: id needed") end
    spec.id = self.key .. "." .. spec.id
    ns.RegisterTutorialStep(spec)
end

-- Registering -----------------------------------------------------------------------------------

-- spec: key (letters, digits, _; starts with a letter; e.g. "MyAddon_Raids"), label (its name
-- in Options), description (one line), addon (the addon's folder name, shown "from ..."),
-- messages (the message types it sends and receives: { "SIGN", ... }), offByDefault (off until
-- the player turns it on). Returns the module object.
function LT:RegisterModule(spec)
    if type(spec) ~= "table" then Fail("RegisterModule: the spec must be a table") end
    local key = spec.key
    if type(key) ~= "string" or not key:match(KEY_PATTERN) or #key > 40 then
        Fail("RegisterModule: key must be letters, digits and _, starting with a letter (40 at most)")
    end
    if modules[key] or ns.FEATURE_INFO[key] then Fail("RegisterModule: " .. key .. " is already registered") end
    local types = {}
    for _, t in ipairs(spec.messages or {}) do
        if type(t) ~= "string" or not t:match(KEY_PATTERN) or #t > 30 then
            Fail("RegisterModule: message types are letters, digits and _ (30 at most)")
        end
        types[t] = true
    end
    local m = setmetatable({ key = key, addon = spec.addon, types = types, sent = {} }, Module)
    modules[key] = m
    ns.AddFeature(key, {
        name = type(spec.label) == "string" and spec.label or key,
        text = type(spec.description) == "string" and spec.description or "",
        addon = type(spec.addon) == "string" and spec.addon or nil,
        offByDefault = spec.offByDefault and true or nil,
        external = true,
    })
    return m
end

-- What modules read --------------------------------------------------------------------------

function LT:GetMyGuild() return ns.Guild:GetName() end

-- The allied guilds (mine included), in the Guild Info's order: { { name, tag }, ... }. Empty
-- without an alliance.
function LT:GetAlliance()
    local out = {}
    if not ns.Alliance:IsActive() then return out end
    for _, g in ipairs(ns.Alliance:GetGuildsInOrder()) do out[#out + 1] = { name = g.name, tag = g.tag } end
    return out
end

function LT:IsAllied(guildName) return ns.Alliance:IsAllied(guildName) and true or false end

-- A player's allied guild as far as La Taverne knows (nil: unknown, or my guild).
function LT:GetPlayerGuild(name)
    if ns.Guild:IsMember(name) then return ns.Guild:GetName() end
    return ns.Vouch and ns.Vouch:GetGuild(name) or nil
end

-- Does this player run La Taverne (heard lately, or remembered)?
function LT:RunsLaTaverne(name)
    if ns.Presence:RunsAddon(name) then return true end
    local looks = ns.Vouch and ns.Vouch:Looks(name)
    return looks ~= nil and looks.seen ~= nil
end

-- A player's tooltip lines as La Taverne shows them (a copy: name, level and class, guild,
-- version, checked or not, the modules' lines). The first line is the title.
function LT:PlayerLines(name) return ns.PlayerTip.Lines(name) end

-- The pieces La Taverne's pages are made of, for a module's tab and options.
function LT:Kit()
    local K = ns.UIKit
    return {
        NewPanel = K.NewPanel, NewButton = K.NewButton, NewLabel = K.NewLabel, NewCheckbox = K.NewCheckbox,
        NewInput = K.NewInput, NewScrollList = K.NewScrollList, SetListData = K.SetListData,
        RowBackground = K.RowBackground, ShowTooltip = K.ShowTooltip, WithTooltip = K.WithTooltip,
        NewPageTitle = K.NewPageTitle, NewInfoIcon = K.NewInfoIcon, NewSectionHeader = K.NewSectionHeader,
        ClassColored = K.ClassColored, NameText = K.NameText, Ago = K.Ago,
        PlayerTooltip = function(owner, name, info, extra) ns.PlayerTip.Show(owner, name, info, extra) end,
    }
end

-- La Taverne's events: "ALLIANCE_CHANGED" (the allied guilds changed), "PRESENCE_CHANGED" (who
-- runs La Taverne in my guild changed), "READY" (its saved data read: once). fn's errors are
-- reported, never stop La Taverne.
function LT:On(event, fn)
    if type(fn) ~= "function" then Fail("On: the callback must be a function") end
    local function Safe(...) local ok, err = pcall(fn, ...) if not ok then geterrorhandler()(err) end end
    if event == "ALLIANCE_CHANGED" then
        ns.Alliance:OnChange(Safe)
    elseif event == "PRESENCE_CHANGED" then
        ns.Presence:OnChange(Safe)
    elseif event == "READY" then
        ns.WhenReady(Safe)
    else
        Fail("On: unknown event " .. tostring(event))
    end
end

-- Open La Taverne on a module's page (its tab's page key, as given to RegisterTab).
function LT:ShowPage(page) ns.UI:Open() ns.UI:ShowPage(page) end

-- (the debug report lists them)
ns.ExternalModules = modules
