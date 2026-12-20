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
ns.PerfMark("ZonePage")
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
    -- (demo mode, Demo.lua: only made-up players, never real guildmates in screenshots)
    if not ns.demo then
        for _, m in ipairs(ns.Guild:GetOnline()) do
            if zoneName and m.zone == zoneName then Add(m.name, m.class, m.level) end
        end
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
    -- (a long name and tag: cut short before the button, never under it)
    row.name:SetPoint("RIGHT", row.button, "LEFT", -10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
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
    -- (mine: green Your call, like Your group on the Groups list; it opens its form)
    row.button:SetText(p.mine and ("|cff20ff20" .. L["Your call"] .. "|r") or L["Whisper"])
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
    -- (the page's whole width: one line)
    v.empty:SetPoint("TOPLEFT", 8, -90)
    v.empty:SetPoint("RIGHT", v, "RIGHT", -8, 0)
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
            self.empty:SetText(inside and L["Zone calls are for outside: not in a dungeon, raid or battleground."]
                or L["You can only call from outside, in a zone."])
            self.empty:Show()
            return
        end
        local people = People(zone)
        -- The same players in the same order (each row as high): redrawn in place. Set again
        -- every 2 s, the rows were rebuilt and a Whisper click between press and release was lost.
        local shown = self.shown
        local same = shown and #shown == #people and self.list.ForEachFrame
        if same then
            for i, p in ipairs(people) do
                local o = shown[i]
                if o.key ~= p.key or o.mine ~= p.mine or RowHeight(o) ~= RowHeight(p) then same = false break end
            end
        end
        if same then
            for i, p in ipairs(people) do
                local o = shown[i]
                for field in pairs(o) do o[field] = nil end
                for field, value in pairs(p) do o[field] = value end
            end
            self.list:ForEachFrame(function(row, data) InitRow(row, data) end)
        else
            self.shown = people
            K.SetListData(self.list, people)
        end
        self.list:Show()
        self.empty:SetText(L["Nobody else from your guild or the allied guilds is in this zone."])
        self.empty:SetShown(#people == 0)
    end
    return v
end

-- My call's form -------------------------------------------------------------------------------

-- Top to bottom: quick calls (one click sends), then a call of my own (call, length, note) with
-- what the others will see; at the bottom, Make the call, and Cancel my call while mine is on
-- (like the availability form's two buttons).

-- A quick call's button: dark with the call's icon, not the red of the button that sends the form.
local function NewQuickButton(f, k)
    local K = Kit()
    local b = CreateFrame("Button", nil, f, "BackdropTemplate")
    b:SetSize(300, 30)
    K.BoxBackdrop(b, { 0, 0, 0, 0.6 }, { 0.6, 0.5, 0.25, 1 })
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(20, 20)
    b.icon:SetPoint("LEFT", 8, 0)
    b.icon:SetTexture(k.icon)
    b.label = K.NewLabel(b, k.text, "GameFontHighlight")
    b.label:SetPoint("LEFT", b.icon, "RIGHT", 8, 0)
    b.label:SetPoint("RIGHT", -8, 0)
    b.label:SetJustifyH("LEFT")
    b.label:SetWordWrap(false)
    b:SetMotionScriptsWhileDisabled(true) -- (greyed: its tooltip says why)
    function b:SetUsable(on)
        self:SetEnabled(on and true or false)
        self:SetAlpha(on and 1 or 0.5)
    end
    return b
end

local DEFAULT_DURATION = 600

local function BuildForm(parent)
    local K = Kit()
    local C = ns.Calls
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f:Hide()
    local back = K.NewButton(f, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() parent:ShowForm(false) end)
    -- Who sees a call: in the title's (i).
    K.NewPageTitle(f, L["Zone call"], { L["Zone call"],
        L["Ask for help where you are. A new call replaces yours."],
        L["Players in this zone: a line in their chat."],
        L["Your guild and the allied guilds: an icon on the map (click it to whisper)."],
        L["To reach everyone, post an activity (Groups tab)."] })
    -- Where I am and my call, under the title.
    f.status = K.NewLabel(f, "", "GameFontHighlight")
    f.status:SetPoint("TOPLEFT", 8, -38)
    f.status:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.status:SetJustifyH("LEFT")
    local TOP = -64
    local LEFT = 110 -- x of the input column

    -- { kind (a KINDS key, nil: none picked yet), duration (seconds), note }
    local draft = { duration = DEFAULT_DURATION, note = "" }
    local Send -- (below)

    -- Quick calls: one click sends that call (its own length, no note), filled in the form too.
    K.NewLabel(f, L["Quick call"], "GameFontNormal"):SetPoint("TOPLEFT", 8, TOP)
    local sub = K.NewLabel(f, L["Sent at once"], "GameFontDisableSmall")
    sub:SetPoint("TOPLEFT", 8, TOP - 16)
    f.quick = {}
    for i, k in ipairs(C.KINDS) do
        local b = NewQuickButton(f, k)
        b:SetPoint("TOPLEFT", LEFT + ((i - 1) % 2) * 306, TOP + 4 - math.floor((i - 1) / 2) * 34)
        b:SetScript("OnEnter", function(self)
            local ok, why = C:CanCall()
            K.ShowTooltip(self, { k.text, ok and format(L["Sends: %s · %d min"], k.text, k.last / 60)
                or ("|cffff4040" .. why .. "|r") })
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b:SetScript("OnClick", function()
            -- (filled in the form once sent; refused, the form keeps what was typed)
            Send({ kind = k.key, duration = k.last, note = "" })
        end)
        f.quick[i] = b
    end

    -- Divider: "or a call of your own".
    local dividerY = TOP - 82
    local orText = K.NewLabel(f, L["or a call of your own"], "GameFontDisableSmall")
    orText:SetPoint("TOP", f, "TOP", 0, dividerY)
    for _, side in ipairs({ -1, 1 }) do
        local line = f:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 1, 1, 0.15)
        line:SetHeight(1)
        if side < 0 then
            line:SetPoint("LEFT", f, "LEFT", 8, 0)
            line:SetPoint("RIGHT", orText, "LEFT", -10, 0)
        else
            line:SetPoint("LEFT", orText, "RIGHT", 10, 0)
            line:SetPoint("RIGHT", f, "RIGHT", -8, 0)
        end
        line:SetPoint("TOP", orText, "CENTER", 0, 0)
    end

    -- The call: a dropdown.
    local F = dividerY - 24
    K.NewLabel(f, L["Call"]):SetPoint("TOPLEFT", 8, F - 6)
    local choices = {}
    for _, k in ipairs(C.KINDS) do choices[#choices + 1] = { text = C.IconText(k) .. "  " .. k.text, value = k.key } end
    f.kind = K.NewChoice(f, 300, choices, function() return draft.kind end, function(key)
        draft.kind = key
        f:Refresh()
    end)
    f.kind:SetPoint("TOPLEFT", LEFT, F)
    f.kind:SetDefaultText(L["Pick a call..."])

    -- Duration: one button per length, the chosen one lit (like the availability form's).
    K.NewLabel(f, L["Duration"]):SetPoint("TOPLEFT", 8, F - 40)
    f.durations = {}
    local previous
    for _, seconds in ipairs(C.DURATIONS) do
        local b = K.NewButton(f, format(L["%d min"], seconds / 60), 64, 22)
        if previous then b:SetPoint("LEFT", previous, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", LEFT, F - 36) end
        b:SetScript("OnClick", function()
            draft.duration = seconds
            f:Refresh()
        end)
        b.seconds = seconds
        f.durations[#f.durations + 1] = b
        previous = b
    end

    -- Note (optional): a few words more ("the elite near the camp").
    K.NewLabel(f, L["Note"]):SetPoint("TOPLEFT", 8, F - 74)
    f.note = K.NewInput(f, 380, C.NOTE_LETTERS)
    f.note:SetPoint("TOPLEFT", LEFT + 4, F - 68)
    K.SetPlaceholder(f.note, L["Note (optional), e.g. the elite near the camp"])
    f.note:HookScript("OnTextChanged", function(self, user)
        if user then
            draft.note = self:GetText()
            f:Refresh()
        end
    end)

    -- What players in this zone will see: the chat line ("—" until a call is picked).
    K.NewLabel(f, L["They will see:"], "GameFontNormal"):SetPoint("TOPLEFT", 8, F - 108)
    local preview = CreateFrame("Frame", nil, f)
    preview:SetPoint("TOPLEFT", 4, F - 126)
    preview:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    preview:SetHeight(28)
    K.RowBackground(preview)
    preview.text = K.NewLabel(preview, "", "GameFontHighlightSmall")
    preview.text:SetPoint("LEFT", 8, 0)
    preview.text:SetPoint("RIGHT", -8, 0)
    preview.text:SetJustifyH("LEFT")
    preview.text:SetWordWrap(false)
    f.preview = preview

    -- Bottom: Make the call on the right, Cancel my call left of it while mine is on, and above
    -- them what a new call does to mine; errors on the left.
    f.confirm = K.NewButton(f, L["Make the call"], 180, 26)
    f.confirm:SetPoint("BOTTOMRIGHT", -2, 6)
    f.confirm:SetMotionScriptsWhileDisabled(true) -- (greyed out: why, in its tooltip)
    f.confirm:SetScript("OnEnter", function(self)
        if self.why then K.ShowTooltip(self, { self:GetText(), "|cffff4040" .. self.why .. "|r" }) end
    end)
    f.confirm:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.cancel = K.NewButton(f, L["Cancel my call"], 160, 26)
    f.cancel:SetPoint("RIGHT", f.confirm, "LEFT", -8, 0)
    f.replaces = K.NewLabel(f, "", "GameFontHighlightSmall")
    f.replaces:SetPoint("BOTTOMRIGHT", f.confirm, "TOPRIGHT", 0, 6)
    f.replaces:SetTextColor(1, 0.6, 0.1)
    f.message = K.NewLabel(f, "", "GameFontHighlightSmall")
    f.message:SetPoint("LEFT", f, "BOTTOMLEFT", 8, 19)
    f.message:SetPoint("RIGHT", f.cancel, "LEFT", -10, 0)
    f.message:SetJustifyH("LEFT")

    -- Sends the draft (or a quick call): back to the list once it's on, or why not (the wait
    -- between two calls).
    Send = function(call)
        call = call or draft
        local ok, why = C:Start(call.kind, call.duration, call.note)
        if ok then
            draft = call
            f.note:SetText(call.note)
            parent:ShowForm(false) -- (the call on top of the list)
        elseif why then
            -- (the wait between two calls: counted down by Refresh, gone once over)
            f.waiting = C:WaitLeft() > 0
            f.message:SetText("|cffff4040" .. why .. "|r")
            f:Refresh()
        end
    end
    f.confirm:SetScript("OnClick", function() Send() end)
    f.cancel:SetScript("OnClick", function()
        C:Stop(L["Your zone call is cancelled."])
        parent:ShowForm(false)
    end)

    -- The form starts from my call each time it opens (none: nothing picked, 10 min).
    function f:Load()
        local c = C:Mine()
        draft = { kind = c and c.kind, duration = c and (c.ends - c.start) or DEFAULT_DURATION, note = c and c.note or "" }
        self.note:SetText(draft.note)
        self.message:SetText("")
        self.waiting = nil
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
        for _, b in ipairs(self.quick) do b:SetUsable(can) end
        self.kind:SetEnabled(can and true or false)
        -- (not while its menu is open: rebuilt every 2 s, it changed under the mouse)
        if not (self.kind.IsMenuOpen and self.kind:IsMenuOpen()) then self.kind:GenerateMenu() end
        for _, b in ipairs(self.durations) do
            b:SetEnabled(can and true or false)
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
            self.preview.text:SetText("|cff808080—|r")
        end
        -- Make the call: greyed with why; with mine on, what it does to mine.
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
        self.confirm:SetEnabled(whyNot == nil)
        self.cancel:SetShown(c ~= nil)
        self.replaces:SetText(c and format(L["Replaces your call on now (%d min left)"],
            math.max(1, math.ceil((c.ends - GetServerTime()) / 60))) or "")
        if self.waiting then
            local wait = C:WaitLeft()
            self.message:SetText(wait > 0 and ("|cffff4040" .. format(L["Wait %d s before a new call."], wait) .. "|r") or "")
            self.waiting = wait > 0 or nil
        end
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

-- Its side tab (UI.lua's window): who's in my zone, the zone calls, my call. Battle Shout:
-- someone shouting (the map's call button too).
ns.RegisterTab({ key = "zone", label = "Zone", feature = "groupfinder", order = 30,
    icon = "Interface\\Icons\\Ability_Warrior_BattleShout",
    pages = { "zone" },
    build = { zone = ns.BuildZonePanel },
    active = function() return ns.Calls:Mine() ~= nil end,
    status = function()
        local lines = {}
        if ns.Calls:Mine() then lines[#lines + 1] = { L["Your zone call is on"], 1, 1, 1 } end
        local zone = ns.MyZone()
        if zone then lines[#lines + 1] = { format(L["Calls in your zone: %d"], #ns.Calls:InZone(zone)), 0.8, 0.8, 0.8 } end
        return lines
    end,
})

-- Its first-time tutorial steps (Tutorial.lua).
-- The Zone tab's main button.
ns.RegisterTutorialStep({ feature = "groupfinder", order = 30, id = "zonecall", section = "zone", title = L["Zone call"],
    text = L["Ask for help where you are: hard quest, under attack, campfire, quest partner."],
    target = function(UI)
        local view = UI:Panel("zone") and UI:Panel("zone").view
        if view and view.call and view.call:IsVisible() then return view.call, "below" end
        return UI:SideTab("zone"), "left"
    end })
