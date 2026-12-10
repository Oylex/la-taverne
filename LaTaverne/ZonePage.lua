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

local panel

local function Kit() return ns.UIKit end

-- Everyone in that zone: { name, key, class, level, tag, call, mine }. My call first (as the
-- others see it; me without one: not listed), then the others' calls, then the rest by name.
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
    local mine = ns.Calls:MineEntry()
    if mine then
        local _, class = UnitClass("player")
        list[#list + 1] = { name = ns.FullName("player") or UnitName("player"), class = class,
            level = UnitLevel("player"), call = mine, mine = true }
    end
    for _, p in ipairs(list) do p.sort = (p.mine and "0" or p.call and "1" or "2") .. p.name:lower() end
    table.sort(list, function(a, b) return a.sort < b.sort end)
    return list
end

-- A row with a call has a second line (the call, how long ago, its note).
local function RowHeight(p) return p and p.call and 38 or 26 end

local function InitRow(row, p)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(18, 18)
        row.icon:SetPoint("LEFT", 6, 0)
        row.name = K.NewLabel(row, "")
        row.button = K.NewButton(row, L["Whisper"], 86)
        row.button:SetPoint("RIGHT", -4, 0)
        row.button:SetScript("OnClick", function(self)
            local who = self:GetParent().person
            if not who then return end
            -- (mine: its form, to change or cancel it)
            if who.mine then ns.UI:ShowZone(true) else ns.Recruit.Whisper(who.name) end
        end)
        row.call = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.call:SetPoint("TOPLEFT", 30, -21)
        row.call:SetPoint("RIGHT", row.button, "LEFT", -10, 0)
        row.call:SetJustifyH("LEFT")
        row.call:SetWordWrap(false)
    end
    row.person = p
    local k = p.call and ns.Calls.Kind(p.call.kind)
    row.icon:SetShown(k ~= nil)
    if k then row.icon:SetTexture(k.icon) end
    row.name:ClearAllPoints()
    if k then row.name:SetPoint("TOPLEFT", 30, -5) else row.name:SetPoint("LEFT", 30, 0) end
    row.name:SetText((p.mine and ("|cff808080" .. L["You"] .. ":|r ") or "") .. K.ClassColored(p.name, p.class)
        .. (p.level and ("  |cff808080" .. p.level .. "|r") or "")
        .. (p.tag and ("  |cff8fb8e8[" .. p.tag .. "]|r") or ""))
    if k then
        row.call:SetText(format("|cff%02x%02x%02x%s|r  |cff808080%s|r", k.color[1] * 255, k.color[2] * 255,
            k.color[3] * 255, k.text, ns.Calls.AgoText(p.call))
            .. (p.call.note and ("  \"" .. p.call.note .. "\"") or ""))
        row.call:Show()
    else
        row.call:Hide()
    end
    row.button:SetText(p.mine and L["Change"] or L["Whisper"])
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
    v.list = K.NewScrollList(v, RowHeight, InitRow)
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

-- Laid out like the availability and create forms: labels on the left, choices on the right,
-- what the others will see, the main action at the bottom right.
local function BuildForm(parent)
    local K = Kit()
    local C = ns.Calls
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f:Hide()
    local back = K.NewButton(f, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() parent:ShowForm(false) end)
    K.NewPageTitle(f, L["Zone call"], { L["Zone call"],
        L["Zone call: ask for help where you are. Players in this zone get a chat line, and your guild and the allied guilds see it on their map."] })
    -- Where I am and my call, under the title.
    f.status = K.NewLabel(f, "", "GameFontHighlight")
    f.status:SetPoint("TOPLEFT", 8, -38)
    f.status:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.status:SetJustifyH("LEFT")
    local TOP = -62  -- the form starts here
    local LEFT = 110 -- x of the input column

    -- { kind (a KINDS key, nil: none picked yet), duration (seconds), picked (the duration was
    -- chosen: picking another call keeps it) }
    local draft = {}

    -- The call: a dropdown.
    K.NewLabel(f, L["Call"]):SetPoint("TOPLEFT", 8, TOP - 18)
    local choices = {}
    for _, k in ipairs(C.KINDS) do choices[#choices + 1] = { text = C.IconText(k) .. "  " .. k.text, value = k.key } end
    f.kind = K.NewChoice(f, 300, choices, function() return draft.kind end, function(key)
        draft.kind = key
        -- (the call's own length, until one is chosen)
        if not draft.picked then draft.duration = C.Kind(key).last end
        f:Refresh()
    end)
    f.kind:SetPoint("TOPLEFT", LEFT, TOP - 12)
    f.kind:SetDefaultText(L["Pick a call..."])

    -- Duration: one button per length, the chosen one lit (like the availability form's).
    K.NewLabel(f, L["Duration"]):SetPoint("TOPLEFT", 8, TOP - 54)
    f.durations = {}
    local previous
    for _, seconds in ipairs(C.DURATIONS) do
        local b = K.NewButton(f, format(L["%d min"], seconds / 60), 64, 22)
        if previous then b:SetPoint("LEFT", previous, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", LEFT, TOP - 50) end
        b:SetScript("OnClick", function()
            draft.duration, draft.picked = seconds, true
            f:Refresh()
        end)
        b.seconds = seconds
        f.durations[#f.durations + 1] = b
        previous = b
    end

    -- Note (optional): a few words more ("the elite near the camp").
    K.NewLabel(f, L["Note"]):SetPoint("TOPLEFT", 8, TOP - 90)
    f.note = K.NewInput(f, 380, C.NOTE_LETTERS)
    f.note:SetPoint("TOPLEFT", LEFT + 4, TOP - 84)
    K.SetPlaceholder(f.note, L["Note (optional), e.g. the elite near the camp"])
    f.note:HookScript("OnTextChanged", function(self, user)
        if user then
            draft.note = self:GetText()
            f:Refresh()
        end
    end)

    -- Who sees it.
    local whoY = TOP - 126
    K.NewLabel(f, L["Who sees it"]):SetPoint("TOPLEFT", 8, whoY)
    local who = K.NewLabel(f, L["Players in this zone: a line in their chat."] .. "\n"
        .. L["Your guild and the allied guilds: an icon on your dot on their map, and a click on it whispers you."],
        "GameFontHighlightSmall")
    who:SetPoint("TOPLEFT", LEFT + 4, whoY)
    who:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    who:SetJustifyH("LEFT")
    who:SetSpacing(3)

    -- What players in this zone will see: the chat line.
    local seeY = whoY - 48
    K.NewLabel(f, L["They will see:"], "GameFontNormal"):SetPoint("TOPLEFT", 8, seeY)
    local preview = CreateFrame("Frame", nil, f)
    preview:SetPoint("TOPLEFT", 4, seeY - 18)
    preview:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    preview:SetHeight(28)
    K.RowBackground(preview)
    preview.text = K.NewLabel(preview, "", "GameFontHighlightSmall")
    preview.text:SetPoint("LEFT", 8, 0)
    preview.text:SetPoint("RIGHT", -8, 0)
    preview.text:SetJustifyH("LEFT")
    preview.text:SetWordWrap(false)
    f.preview = preview

    -- Quick calls: one click starts the call at once, its own length, no note (like the small
    -- window zone calls had before the tab).
    local quickY = seeY - 64
    K.NewLabel(f, L["Quick call"], "GameFontNormal"):SetPoint("TOPLEFT", 8, quickY)
    f.quick = {}
    for i, k in ipairs(C.KINDS) do
        local b = K.NewButton(f, C.IconText(k) .. "  " .. k.text, 250, 26)
        b:SetPoint("TOPLEFT", LEFT + ((i - 1) % 2) * 256, quickY + 4 - math.floor((i - 1) / 2) * 30)
        b:SetMotionScriptsWhileDisabled(true)
        b:SetScript("OnEnter", function(self)
            local ok, why = C:CanCall()
            K.ShowTooltip(self, { k.text, ok and format(L["Starts it right away: %d min, no note."], k.last / 60)
                or ("|cffff4040" .. why .. "|r") })
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function()
            local ok, why = C:Start(k.key)
            if ok then
                parent:ShowForm(false)
            elseif why then
                f.message:SetText("|cffff4040" .. why .. "|r")
            end
        end)
        f.quick[i] = b
    end

    -- To reach everyone: an activity (it shows in every guild's group list).
    local hint = K.NewLabel(f, L["Only players in this zone get a chat line; your guild and the allied guilds see the call on their map. To reach everyone, post an activity: it shows in every guild's group list."],
        "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 8, quickY - 74)
    hint:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    hint:SetJustifyH("LEFT")
    f.activity = K.NewButton(f, L["Post an activity"], 160, 22)
    f.activity:SetPoint("TOPLEFT", hint, "BOTTOMLEFT", -2, -8)
    f.activity:SetScript("OnClick", function()
        ns.UI.presetDungeon = "QUEST"
        ns.UI:ShowPage("mygroup")
    end)

    -- Bottom bar: the main action on the right, cancelling mine left of it, errors on the left.
    f.confirm = K.NewButton(f, "", 180, 26)
    f.confirm:SetPoint("BOTTOMRIGHT", -2, 6)
    f.confirm:SetMotionScriptsWhileDisabled(true) -- (greyed out: why, in its tooltip)
    f.confirm:SetScript("OnEnter", function(self)
        if self.why then K.ShowTooltip(self, { self:GetText(), "|cffff4040" .. self.why .. "|r" }) end
    end)
    f.confirm:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.second = K.NewButton(f, L["Cancel my call"], 160, 26)
    f.second:SetPoint("RIGHT", f.confirm, "LEFT", -8, 0)
    f.message = K.NewLabel(f, "", "GameFontHighlightSmall")
    f.message:SetPoint("LEFT", f, "BOTTOMLEFT", 8, 19)
    f.message:SetPoint("RIGHT", f.second, "LEFT", -10, 0)
    f.message:SetJustifyH("LEFT")

    f.confirm:SetScript("OnClick", function()
        local ok, why = C:Start(draft.kind, draft.duration, draft.note)
        if ok then
            parent:ShowForm(false) -- (called: back to the list, the call on top of the page)
        elseif why then
            f.message:SetText("|cffff4040" .. why .. "|r")
        end
    end)
    f.second:SetScript("OnClick", function()
        C:Stop(L["Your zone call is cancelled."])
        parent:ShowForm(false)
    end)

    -- The form starts from my call each time it opens (none: nothing picked).
    function f:Load()
        local c = C:Mine()
        draft = { kind = c and c.kind, duration = c and (c.ends - c.start), picked = c ~= nil, note = c and c.note or "" }
        self.note:SetText(draft.note)
        self.message:SetText("")
    end
    f:SetScript("OnShow", function(self) self:Load() end)

    function f:Refresh()
        local c = C:Mine()
        local can, why = C:CanCall()
        local zone = ns.MyZone()
        local where = can and format(L["In %s"], ns.ZoneLabel(zone) or "?") or ("|cffff8080" .. why .. "|r")
        if c then
            local k = C.Kind(c.kind)
            where = where .. "  ·  " .. format(L["Your call: %s, ends in %d min."], C.IconText(k) .. " " .. k.text,
                math.max(1, math.ceil((c.ends - GetServerTime()) / 60)))
        end
        self.status:SetText(where)
        self.kind:SetEnabled(can and true or false)
        self.kind:GenerateMenu()
        for _, b in ipairs(self.durations) do
            b:SetEnabled((can and draft.kind) and true or false)
            if b.seconds == draft.duration then b:LockHighlight() else b:UnlockHighlight() end
        end
        -- The chat line, as players in this zone get it.
        local k = draft.kind and C.Kind(draft.kind)
        if k and zone then
            local note = C.CleanNote(draft.note)
            self.preview.text:SetText(format(L["Zone call in %s: %s %s by %s"], ns.ZoneLabel(zone) or "?", C.IconText(k), k.text,
                ns.FullName("player") or UnitName("player")) .. (note and (": \"" .. note .. "\"") or "")
                .. " |cff71d5ff[" .. L["Map"] .. "]|r")
        else
            self.preview.text:SetText("|cff808080" .. L["Pick a call: a new one replaces yours."] .. "|r")
        end
        -- Buttons: make the call (or change it), cancel mine while it's on.
        local whyNot
        if not can then
            whyNot = why
        elseif not draft.kind then
            whyNot = L["Pick a call first."]
        elseif c and c.kind == draft.kind and c.ends - c.start == draft.duration
            and (C.CleanNote(c.note) or "") == (C.CleanNote(draft.note) or "") then
            whyNot = L["That's your call already."]
        end
        self.confirm.why = whyNot
        self.confirm:SetText(c and L["Change my call"] or L["Make the call"])
        self.confirm:SetEnabled(whyNot == nil)
        self.second:SetShown(c ~= nil)
        self.activity:SetEnabled(not ns.Groups:GetMine() and not ns.Groups:GetJoined())
        for _, b in ipairs(self.quick) do b:SetEnabled(can and true or false) end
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
