-- The Zone tab: who's in my zone, the zone calls there, and my own call (Calls.lua).
-- - The list: guild members in my zone (the guild roster, addon or not) and the players who share
--   their place on the map (allied guilds only that way). Calls first, then by name, guilds mixed.
--   Whisper on each row.
-- - Top right: Zone call... opens my call's form in the list's place (Back returns), green My call
--   while mine is on.
-- - Inside a dungeon, a raid or a battleground: no list, the call button greyed; the page says
--   calls are for outside.
-- The key binding and /taverne call open the form; the map's button, its lynx tab and the minimap
-- menu open the list (Calls.lua).
local ADDON, ns = ...
local L = ns.L

local ZonePage = {}
ns.ZonePage = ZonePage

local ROW_H = 26
local panel

local function Kit() return ns.UIKit end

-- Everyone in that zone but me: { name, key, class, level, tag, call }. Calls first, then by name.
local function People(zone)
    local byKey, list = {}, {}
    local function Add(name, class, level, tag)
        if type(name) ~= "string" or ns.IsMe(name) then return nil end
        local key = ns.NameKey(name)
        if not key then return nil end
        local p = byKey[key]
        if not p then
            p = { name = name, key = key }
            byKey[key] = p
            list[#list + 1] = p
        end
        p.class = p.class or class
        p.level = p.level or (tonumber(level) and tonumber(level) > 0 and tonumber(level)) or nil
        p.tag = p.tag or tag
        return p
    end
    local zoneName = ns.ZoneName(zone)
    for _, m in ipairs(ns.Guild:GetOnline()) do
        if zoneName and m.zone == zoneName then Add(m.name, m.class, m.level) end
    end
    for _, e in ipairs(ns.AllyMap:InZone(zone)) do Add(e.name, e.c, e.l, e.tag) end
    for _, c in ipairs(ns.Calls:InZone(zone)) do
        local p = Add(c.name, nil, nil, c.tag)
        if p then p.call = c end
    end
    for _, p in ipairs(list) do p.sort = (p.call and "0" or "1") .. p.name:lower() end
    table.sort(list, function(a, b) return a.sort < b.sort end)
    return list
end

local function InitRow(row, p)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 6, 0)
        row.name = K.NewLabel(row, "")
        row.name:SetPoint("LEFT", 28, 0)
        row.whisper = K.NewButton(row, L["Whisper"], 86)
        row.whisper:SetPoint("RIGHT", -4, 0)
        row.whisper:SetScript("OnClick", function(self)
            local who = self:GetParent().person
            if who then ns.Recruit.Whisper(who.name) end
        end)
        row.call = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.call:SetPoint("RIGHT", row.whisper, "LEFT", -10, 0)
        row.call:SetJustifyH("RIGHT")
    end
    row.person = p
    local k = p.call and ns.Calls.Kind(p.call.kind)
    row.icon:SetShown(k ~= nil)
    if k then row.icon:SetTexture(k.icon) end
    row.name:SetText(K.ClassColored(p.name, p.class)
        .. (p.level and ("  |cff808080" .. p.level .. "|r") or "")
        .. (p.tag and ("  |cff8fb8e8[" .. p.tag .. "]|r") or ""))
    if k then
        row.call:SetText(format("|cff%02x%02x%02x%s|r  |cff808080%s|r", k.color[1] * 255, k.color[2] * 255,
            k.color[3] * 255, k.text, ns.Calls.AgoText(p.call)))
    else
        row.call:SetText("")
    end
end

-- The list ------------------------------------------------------------------------------------

local function BuildView(parent)
    local K = Kit()
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()
    v.title = K.NewPageTitle(v, L["Zone"], { L["Zone"],
        L["Your guild and the allied guilds in this zone, calls first. Allied players show when they share their position on the map."],
        L["Zone call: ask for help where you are. Players in this zone get a chat line, and your guild and the allied guilds see it on their map."] })
    -- My call: the page's main button.
    v.call = K.NewButton(v, L["Zone call..."], 160)
    v.call:SetPoint("TOPRIGHT", -2, -4)
    v.call:SetMotionScriptsWhileDisabled(true) -- (its tooltip says why it's greyed out)
    v.call:SetScript("OnClick", function() parent:ShowForm(true) end)
    v.call:SetScript("OnEnter", function(self)
        local ok, why = ns.Calls:CanCall()
        K.ShowTooltip(self, { L["Zone call"], ok and L["Ask for help where you are: your guild and the allied guilds see it on their map."]
            or ("|cffff8080" .. why .. "|r") })
    end)
    v.call:SetScript("OnLeave", function() GameTooltip:Hide() end)
    v.empty = K.NewLabel(v, "", "GameFontDisable")
    v.empty:SetPoint("TOP", 0, -90)
    v.empty:SetWidth(420)
    v.empty:SetJustifyH("CENTER")
    v.list = K.NewScrollList(v, ROW_H, InitRow)
    v.list:SetPoint("TOPLEFT", 0, -40)
    v.list:SetPoint("BOTTOMRIGHT", -20, 0)

    function v:Refresh()
        local zone = ns.MyZone()
        local name = zone and ns.ZoneName(zone)
        self.title:SetText(name and format(L["Zone: %s"], name) or L["Zone"])
        local mine = ns.Calls:Mine()
        self.call:SetText(mine and ("|cff20ff20" .. L["My call"] .. "|r") or L["Zone call..."])
        local can = ns.Calls:CanCall()
        self.call:SetEnabled(can and true or false)
        local inside = IsInInstance and IsInInstance()
        if inside or not zone then
            self.list:Hide()
            self.empty:SetText(L["Zone calls are for outside: not in a dungeon, raid or battleground."])
            self.empty:Show()
            return
        end
        local people = People(zone)
        K.SetListData(self.list, people)
        self.list:Show()
        self.empty:SetText(L["Nobody else from your guild or the allied guilds is in this zone."])
        self.empty:SetShown(#people == 0)
    end
    return v
end

-- My call's form -------------------------------------------------------------------------------

local function BuildForm(parent)
    local K = Kit()
    local C = ns.Calls
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f:Hide()
    local back = K.NewButton(f, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() parent:ShowForm(false) end)
    K.NewPageTitle(f, L["Zone call"])
    f.where = K.NewLabel(f, "", "GameFontHighlight")
    f.where:SetPoint("TOPLEFT", 8, -38)

    f.buttons = {}
    for i, k in ipairs(C.KINDS) do
        local b = K.NewButton(f, C.IconText(k) .. "  " .. C.KindLabel(k), 320, 28)
        b:SetPoint("TOPLEFT", 8, -64 - (i - 1) * 32)
        b.kind = k
        b.on = b:CreateTexture(nil, "OVERLAY")
        b.on:SetSize(16, 16)
        b.on:SetPoint("RIGHT", -8, 0)
        b.on:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        b:SetScript("OnClick", function()
            local ok, why = C:Start(k.key)
            if not ok and why then ns.Print(why) end
            -- (called: back to the list, the call on top of the page)
            if ok then parent:ShowForm(false) else parent:Refresh() end
        end)
        f.buttons[i] = b
    end
    local below = -64 - #C.KINDS * 32 - 6
    f.status = K.NewLabel(f, "", "GameFontHighlightSmall")
    f.status:SetPoint("TOPLEFT", 10, below)
    f.cancel = K.NewButton(f, L["Cancel my call"], 140, 22)
    f.cancel:SetPoint("TOPLEFT", 8, below - 20)
    f.cancel:SetScript("OnClick", function()
        C:Stop(L["Your zone call is cancelled."])
        parent:ShowForm(false)
    end)
    local hint = K.NewLabel(f, L["Only players in this zone get a chat line; your guild and the allied guilds see the call on their map. To reach everyone, post an activity: it shows in every guild's group list."],
        "GameFontHighlightSmall")
    hint:SetPoint("TOPLEFT", 10, below - 56)
    hint:SetWidth(420)
    hint:SetJustifyH("LEFT")
    hint:SetTextColor(0.75, 0.75, 0.75)
    f.activity = K.NewButton(f, L["Post an activity"], 160, 22)
    f.activity:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", -2, -10)
    f.activity:SetScript("OnClick", function()
        ns.UI.presetDungeon = "QUEST"
        ns.UI:ShowPage("mygroup")
    end)

    function f:Refresh()
        local c = C:Mine()
        local can, why = C:CanCall()
        local zone = ns.MyZone()
        self.where:SetText(can and format(L["In %s"], ns.ZoneLabel(zone) or "?") or ("|cffff8080" .. why .. "|r"))
        for _, b in ipairs(self.buttons) do
            b:SetEnabled(can and true or false)
            b.on:SetShown(c ~= nil and c.kind == b.kind.key)
        end
        if c then
            local k = C.Kind(c.kind)
            self.status:SetText(format(L["Your call: %s, ends in %d min."], C.IconText(k) .. " " .. k.text,
                math.max(1, math.ceil((c.ends - GetServerTime()) / 60))))
        else
            self.status:SetText(L["Pick a call: a new one replaces yours."])
        end
        self.cancel:SetEnabled(c ~= nil)
        self.activity:SetEnabled(not ns.Groups:GetMine() and not ns.Groups:GetJoined())
    end
    return f
end

function ns.BuildZonePanel()
    local p = Kit().NewPanel()
    panel = p
    p.view = BuildView(p)
    p.form = BuildForm(p)
    function p:ShowForm(on)
        self.form:SetShown(on and true or false)
        self.view:SetShown(not on)
        self:Refresh()
    end
    function p:Refresh()
        if self.form:IsShown() then self.form:Refresh() else self.view:Refresh() end
    end
    -- Coming back to the tab shows the list.
    p:HookScript("OnHide", function(self) self.form:Hide() self.view:Show() end)
    return p
end

-- While the page shows (Calls.Refresh, every 2 s and on each call heard): the list moves with
-- who comes and goes, the form's time left counts down.
function ZonePage.Refresh()
    if panel and panel:IsVisible() then panel:Refresh() end
end

function ZonePage.FormShown()
    return panel ~= nil and panel:IsVisible() and panel.form:IsShown()
end

-- My call started or ended: the side tab's green dot, and the page.
ns.Calls:OnChange(function() ns.UI:Refresh() end)
