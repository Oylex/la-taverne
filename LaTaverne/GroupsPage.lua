local ADDON, ns = ...
ns.PerfMark("GroupsPage")

-- The group finder's Groups pages: Browse (the group list), the create form, a planned group,
-- My group (manage, or a member's view). Their pieces are in GroupsKit.lua.

local UI = ns.UI
local L = ns.L
local K, G = ns.UIKit, ns.GroupKit
local BoxBackdrop, CROWN, LeaderClass, MyClass, NameText, NewButton = K.BoxBackdrop, K.CROWN, K.LeaderClass, K.MyClass, K.NameText, K.NewButton
local NewCheckbox, NewIconButton, NewInfoIcon, NewInput, NewLabel, NewPageTitle = K.NewCheckbox, K.NewIconButton, K.NewInfoIcon, K.NewInput, K.NewLabel, K.NewPageTitle
local NewPanel, NewScrollList, NewSectionHeader, NewTextArea, PlaceAfterLabel, RoleText = K.NewPanel, K.NewScrollList, K.NewSectionHeader, K.NewTextArea, K.PlaceAfterLabel, K.RoleText
local RowBackground, SetListData, SetPlaceholder, ShowTooltip, WithTooltip = K.RowBackground, K.SetListData, K.SetPlaceholder, K.ShowTooltip, K.WithTooltip
local BrowseRowHeight, DungeonTitle, FitMix, FlagIcons, InitBrowseRow, InitPendingRow = G.BrowseRowHeight, G.DungeonTitle, G.FitMix, G.FlagIcons, G.InitBrowseRow, G.InitPendingRow
local InitPlayerRow, LeaderOffline, MIX_LINE, MemberRowInitializer, MissingFor, MissingLine = G.InitPlayerRow, G.LeaderOffline, G.MIX_LINE, G.MemberRowInitializer, G.MissingFor, G.MissingLine
local NewDungeonHover, NewDungeonPicker, NewMixRow, NewNameInput, NewRoleButton, NewRoleDropdown = G.NewDungeonHover, G.NewDungeonPicker, G.NewMixRow, G.NewNameInput, G.NewRoleButton, G.NewRoleDropdown
local NewSwitch, NewZoneInput, Planned, RefreshDropdown, ResizeMix, RoleIcons = G.NewSwitch, G.NewZoneInput, G.Planned, G.RefreshDropdown, G.ResizeMix, G.RoleIcons
local RoleMenu, SameMix = G.RoleMenu, G.SameMix

local function BuildGroupsPanel()
    local p = NewPanel()
    p.header = NewPageTitle(p, "")
    p.hidden = NewLabel(p, nil, "GameFontDisableSmall")
    p.hidden:SetPoint("LEFT", p.header, "RIGHT", 10, 0)
    -- Shortcut to the create form, only when I'm not already in a group of the finder.
    -- (Groups is for groups; "I'm available" lives on the Availability tab.)
    p.create = NewButton(p, L["Create a group"], 160)
    p.create:SetPoint("TOPRIGHT", -2, -4)
    p.create:SetScript("OnClick", function() UI:ShowPage("mygroup") end)
    -- In a group of the finder: back to it, top right (where "Create a group" is otherwise),
    -- green like the minimap menu's entry.
    p.back = NewButton(p, "|cff20ff20" .. L["My group"] .. "|r", 160)
    p.back:SetPoint("TOPRIGHT", -2, -4)
    p.back:SetScript("OnClick", function() UI:ShowPage("mygroup") end)

    -- What I offer, like the game's group finder: every role I can play (the leader picks one
    -- when accepting), and whether I'm a new player. Saved per character.
    local bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 0, -36)
    bar:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    bar:SetHeight(46)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        bar:SetBackdropColor(1, 1, 1, 0.04)
    end
    NewLabel(bar, L["I can play:"]):SetPoint("LEFT", 10, 0)
    p.roleButtons = {}
    for i, role in ipairs(ns.Groups.ROLES) do
        local button = NewRoleButton(bar, role, 34, function()
            local mine = ns.Groups:GetMyRoles()
            ns.Groups:SetMyRole(role, not mine[role])
        end)
        button:SetPoint("LEFT", 110 + (i - 1) * 52, 2)
        p.roleButtons[role] = button
    end
    p.newbie = NewCheckbox(bar, ns.NewbieIcon(16) .. " " .. L["I'm a new player"], function(self)
        ns.Groups:SetNewPlayer(self:GetChecked())
    end)
    p.newbie:SetPoint("LEFT", 284, 0)
    p.newbie:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["I'm a new player"], L["Leaders see it with your request."] })
    end)
    p.newbie:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local G = ns.Groups

    -- Filters, always shown under the bar, on two lines. Line 1: all / dungeons / raids /
    -- battlegrounds / activities (each button as wide as its name), and for the last four one
    -- dropdown of their dungeons, raids, battlegrounds or types. Line 2: the checkboxes, and
    -- Reset (with how many filters are on). Reset leaves the bar above alone (it's about me).
    local fp = CreateFrame("Frame", nil, p, "BackdropTemplate")
    fp:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    fp:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    fp:SetHeight(64)
    -- Set apart from the roles bar above and the list below: a gold frame and a warmer tint.
    BoxBackdrop(fp, { 1, 0.82, 0, 0.12 }, { 1, 0.82, 0, 0.8 })
    p.filterPanel = fp

    fp.kind = NewSwitch(fp, nil, {
        { text = L["All"], value = "all" },
        { text = L["Dungeons"], value = "dungeons" },
        { text = L["Raids"], value = "raids" },
        { text = L["Battlegrounds"], value = "battlegrounds" },
        { text = L["Activities"], value = "activities", tip = L["Groups that aren't dungeons, raids or battlegrounds: quests, world bosses, farming, world PvP..."] },
    }, function() return G:GetBrowseKind() end, function(kind) G:SetBrowseKind(kind) end)
    fp.kind:SetPoint("TOPLEFT", 8, -7)

    -- The dungeons, raids or battlegrounds (their kind): one, or all of them.
    local ALL_TEXT = { raids = L["All raids"], battlegrounds = L["All battlegrounds"] }
    local function AllText() return ALL_TEXT[G:GetBrowseKind()] or L["All dungeons"] end
    fp.dungeons = NewDungeonPicker(fp, 280, function()
        local sub = G:GetSubFilter()
        return sub and ns.DungeonName(sub) or AllText()
    end, {
        withTest = true, noActivities = true,
        only = function(d) return ns.Groups.KindOf(d.key) == G:GetBrowseKind() end,
        isSelected = function(key) return G:GetSubFilter() == key end,
        selected = function() return G:GetSubFilter() end,
        onPick = function(key) G:SetSubFilter(key) end,
        clearText = L["All dungeons"],
        onClear = function() G:SetSubFilter(nil) end,
    })
    fp.dungeons:SetPoint("LEFT", fp.kind, "RIGHT", 16, 0)
    -- The activity types (kind "activities"): one, or all of them. Same place.
    fp.types = ns.NewDropdown(fp)
    fp.types.large = true -- (rows like the dungeon list's)
    fp.types:SetWidth(280)
    fp.types:SetPoint("LEFT", fp.kind, "RIGHT", 16, 0)
    fp.types:SetupMenu(function(_, root)
        root:CreateRadio(L["All types"], function() return G:GetSubFilter() == nil end, function() G:SetSubFilter(nil) end)
        for _, a in ipairs(ns.Activities) do
            root:CreateRadio(ns.ActivityIcon(a.key, 18) .. " " .. ns.ActivityName(a.key),
                function() return G:GetSubFilter() == a.key end, function() G:SetSubFilter(a.key) end)
        end
    end)

    local function FilterCheck(text, tip, get, set)
        local cb = NewCheckbox(fp, text, function(self) set(self:GetChecked()) end)
        cb:SetScript("OnEnter", function(self) ShowTooltip(self, { text, tip }) end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cb.get = get
        return cb
    end
    fp.role = FilterCheck(L["Needs one of my roles"], L["Groups that need a role I can play"],
        function() return G:GetFilters().role == true end, function(on) G:SetFilter("role", on) end)
    fp.role:SetPoint("BOTTOMLEFT", 6, 5)
    fp.level = FilterCheck(L["At my level"], L["Dungeons, and activities in a zone, at my level (a few levels either way). Raids: level 60 only. Battlegrounds: from their first level. An activity without a zone is always shown."],
        function() return G:GetFilters().level == true end, function(on) G:SetFilter("level", on) end)
    PlaceAfterLabel(fp.level, fp.role, 24)
    -- Activities only: shown on the All and Activities tabs.
    fp.zone = FilterCheck(L["In my zone"], L["Activities in the zone you're in. Dungeons, and activities without a zone, are always shown."],
        function() return G:GetFilters().zone == true end, function(on) G:SetFilter("zone", on) end)
    PlaceAfterLabel(fp.zone, fp.level, 24)

    -- Reset: everything back to all. Faded when nothing is on (still clickable).
    local reset = NewButton(fp, L["Reset"], 140, 22)
    reset:SetPoint("BOTTOMRIGHT", -8, 7)
    reset:SetScript("OnClick", function() G:ClearFilters() end)
    WithTooltip(reset, { L["Reset"], L["Shows every group again: all, no dungeon or type chosen, every box unticked. Your roles and New player stay."] })
    fp.reset = reset

    function fp:Refresh()
        self.kind:Update()
        local kind = G:GetBrowseKind()
        local list = kind ~= "all" and kind ~= "activities"
        self.dungeons:SetShown(list)
        self.types:SetShown(kind == "activities")
        if list then
            self.dungeons.opts.clearText = AllText()
            self.dungeons:Update()
        end
        if kind == "activities" then self.types:GenerateMenu() end
        self.zone:SetShown(not list)
        for _, cb in ipairs({ self.role, self.level, self.zone }) do cb:SetChecked(cb.get()) end
        local n = G:CountFilters()
        self.reset:SetText(n > 0 and format(L["Reset (%d)"], n) or L["Reset"])
        self.reset:SetAlpha(n > 0 and 1 or 0.5)
    end

    p.empty = NewLabel(p, L["No open groups right now."], "GameFontDisable")
    p.empty:SetPoint("CENTER", 0, -10)
    p.emptyHint = NewLabel(p, L["Post yours: the whole guild sees it here."], "GameFontDisableSmall")
    p.emptyHint:SetPoint("TOP", p.empty, "BOTTOM", 0, -6)
    p.box = NewScrollList(p, BrowseRowHeight, InitBrowseRow)
    p.box:SetPoint("TOPLEFT", fp, "BOTTOMLEFT", 0, -4)
    p.box:SetPoint("BOTTOMRIGHT", -20, 0)

    -- "(3 hidden)": a click resets the filters, like Reset.
    local hiddenHit = CreateFrame("Button", nil, p)
    hiddenHit:SetAllPoints(p.hidden)
    hiddenHit:SetScript("OnClick", function() G:ClearFilters() end)
    WithTooltip(hiddenHit, { L["Hidden by the filters"], L["Click: reset the filters."] })
    p.hiddenHit = hiddenHit

    function p:Refresh()
        fp:Refresh()
        local myRoles = ns.Groups:GetMyRoles()
        local class = MyClass()
        for role, button in pairs(self.roleButtons) do
            button:SetAllowed(ns.CanTakeRole(class, role))
            button:SetChecked(myRoles[role] == true)
        end
        self.newbie:SetChecked(ns.Groups:IsNewPlayer())

        -- Invitations first, in a gold frame. Then groups I can join (and mine, and the ones
        -- I'm in); groups in progress or full after a separator, dimmed: still there to see,
        -- out of the way. Filters never hide my group, the ones I'm in, or invitations.
        local invitations = ns.Groups:GetInvitations()
        local invited = {}
        for _, l in ipairs(invitations) do invited[l.id] = true end
        local active, busy, filtered = {}, {}, 0
        for _, l in ipairs(ns.Groups:GetListings()) do
            local state = ns.Groups:GetState(l)
            local mineOrIn = ns.Groups:IsMine(l) or ns.Groups:IsInvolved(l)
            if invited[l.id] then
                -- shown at the top
            elseif mineOrIn then
                active[#active + 1] = { listing = l }
            elseif not ns.Groups:PassesFilters(l) and not (UI.focusGroup and UI.focusGroup.id == l.id) then
                filtered = filtered + 1
            elseif state ~= "running" and state ~= "full" then
                active[#active + 1] = { listing = l }
            else
                busy[#busy + 1] = { listing = l, dim = true }
            end
        end
        -- Activities after dungeons (mine and the ones I'm in stay first).
        local function Ordered(entries)
            local out, later = {}, {}
            for _, e in ipairs(entries) do
                local l = e.listing
                if ns.Groups:IsActivity(l) and not (ns.Groups:IsMine(l) or ns.Groups:IsInvolved(l)) then
                    later[#later + 1] = e
                else
                    out[#out + 1] = e
                end
            end
            for _, e in ipairs(later) do out[#out + 1] = e end
            return out
        end
        active, busy = Ordered(active), Ordered(busy)
        -- Planned groups (Schedule.lua): mine and the ones I signed up for first, then by start
        -- time. Cancelled ones only when I'm in them, for 30 min after I first see them cancelled.
        local planned, withMe = {}, 0
        local others = {}
        local nowTime = GetServerTime()
        for _, rec in ipairs(ns.Schedule:List()) do
            local l = ns.Schedule:AsListing(rec)
            local entry = { listing = l, planned = rec, dim = l.cancelled }
            -- (Started: it's in the open groups now. Not started long after its time: over. A
            -- weekly group shows its next date.)
            if ns.Schedule:IsOver(rec, nowTime) or ns.Groups:ForPlan(rec.id) then
                -- (not listed)
            elseif ns.Schedule:MyState(rec) then
                if l.cancelled and not ns.Schedule:CancelShown(rec, nowTime) then
                    -- (seen cancelled long enough)
                else
                    planned[#planned + 1] = entry
                    withMe = withMe + 1
                end
            elseif l.cancelled then
                -- (nothing to do with it)
            elseif not ns.Groups:PassesFilters(l) and not (UI.focusGroup and UI.focusGroup.id == l.id) then
                filtered = filtered + 1
            else
                others[#others + 1] = entry
            end
        end
        for _, e in ipairs(others) do planned[#planned + 1] = e end
        local openCount = #active
        local list = {}
        if #invitations > 0 then
            list[1] = { separator = true, text = L["You're invited"] }
            for _, l in ipairs(invitations) do list[#list + 1] = { listing = l, invite = true } end
            if #active > 0 then list[#list + 1] = { separator = true, text = format(L["Open groups (%d)"], openCount) } end
        end
        for _, entry in ipairs(active) do list[#list + 1] = entry end
        -- Planned: folded unless opened (kept), or when it holds the group to show, or while one
        -- starts within the hour (folding it by hand then wins, until another one is that close).
        if #planned > 0 then
            local open = ns.db.showPlanned == true
            local soon = {}
            for _, entry in ipairs(planned) do
                if UI.focusGroup and entry.listing.id == UI.focusGroup.id then open = true end
                local when = not entry.listing.cancelled and ns.Schedule:When(entry.planned, nowTime)
                if when and when - nowTime <= 3600 then
                    local key = entry.planned.id .. ":" .. when
                    soon[#soon + 1] = key
                    if not UI.plannedFolded[key] then open = true end
                end
            end
            list[#list + 1] = { separator = true, open = open,
                text = format(L["Planned (%d)"], #planned)
                    .. (withMe > 0 and ("  |cff20ff20" .. format(L["(%d with you)"], withMe) .. "|r") or ""),
                onClick = function()
                    if open then
                        ns.db.showPlanned = nil
                        UI.focusGroup = nil
                        for _, key in ipairs(soon) do UI.plannedFolded[key] = true end
                    else
                        ns.db.showPlanned = true
                    end
                    UI:Refresh()
                end }
            if open then
                for _, entry in ipairs(planned) do list[#list + 1] = entry end
            end
        end
        -- In progress or full: folded unless opened (kept), or when a [View] link points in there.
        if #busy > 0 then
            local open = ns.db.showBusy == true
            for _, entry in ipairs(busy) do
                if UI.focusGroup and entry.listing.id == UI.focusGroup.id then open = true end
            end
            list[#list + 1] = { separator = true, text = format(L["In progress or full (%d)"], #busy), open = open,
                onClick = function()
                    if open then
                        ns.db.showBusy = nil
                        UI.focusGroup = nil -- (a [View] link kept it open)
                    else
                        ns.db.showBusy = true
                    end
                    UI:Refresh()
                end }
            if open then
                for _, entry in ipairs(busy) do list[#list + 1] = entry end
            end
        end
        self.header:SetText(format(L["Open groups (%d)"], openCount)
            .. (#planned > 0 and ("  |cffb0b0b0·  " .. format(L["Planned: %d"], #planned) .. "|r") or ""))
        self.hidden:SetText(filtered > 0 and format(L["(%d hidden)"], filtered) or "")
        self.hiddenHit:SetShown(filtered > 0)
        local free = not ns.Groups:GetMine() and not ns.Groups:GetJoined()
        self.create:SetShown(free and true or false)
        self.back:SetShown(not free)
        self.empty:SetShown(#list == 0)
        self.emptyHint:SetShown(#list == 0 and free and true or false)
        SetListData(self.box, list)
    end
    return p
end


-- My group tab: create form -------------------------------------------------------------

local COL = 140        -- x of the input column
local MEMBER_ROW = 30  -- member rows height
local VISIBLE_MEMBERS = 5

-- Day and time of a planned group, read and typed on the player's own game clock (Clock.lua):
-- once (a day: today and the next 7) or every week (one or more weekdays), a time box, AM / PM on
-- a 12 h clock, which clock that is, and the result ("Tomorrow at 8:30 PM (in 21 h)") or what's
-- wrong. picker:Get() gives the server time of the first date and, every week, the week's dates
-- as offsets from it (Schedule.lua's rep), or nil and why; picker:Set(t, rep) shows a group's.
-- onChange() after each change. Until the player changes something, Get() gives the group's own
-- start and rep as Set() had them: an edit that doesn't touch the time keeps it as it is (a
-- weekly group's dates may show different times across a daylight saving change, and a group's
-- time may have passed during its start window).
local function NewWhenPicker(parent, onChanged)
    local C = ns.Clock
    -- Once: today and the next 6 days (a 7th, the same weekday as today, could only take an
    -- earlier time than now: a week ahead at most).
    local function Days() return C.Days(6) end
    local w = CreateFrame("Frame", nil, parent)
    local function onChange()
        w.touched = true
        onChanged()
    end
    w:SetHeight(84)
    w.dayIndex = 1
    w.wdays = {}
    NewLabel(w, L["Repeat"]):SetPoint("TOPLEFT", 8, -8)
    w.repeatSwitch = NewSwitch(w, 110, {
        { text = L["Once"], value = "once" },
        { text = L["Every week"], value = "weekly",
            tip = L["The group comes back every week on the days you tick. Players stay from week to week, and can say they can't come on one date."] },
    }, function() return w.weekly and "weekly" or "once" end, function(v)
        w.weekly = v == "weekly" or nil
        if w.weekly and not next(w.wdays) then
            -- (starts on the day chosen for once)
            local d = Days()[w.dayIndex]
            if d then w.wdays[d.wday] = true end
        end
        onChange()
    end)
    w.repeatSwitch:SetPoint("TOPLEFT", COL, -2)
    w.dayLabel = NewLabel(w, L["Day"])
    w.dayLabel:SetPoint("TOPLEFT", 8, -36)
    w.day = ns.NewDropdown(w)
    w.day:SetWidth(230)
    w.day:SetPoint("TOPLEFT", COL, -30)
    w.day:SetupMenu(function(_, root)
        for i, d in ipairs(Days()) do
            root:CreateRadio(d.text, function() return w.dayIndex == i end, function()
                w.dayIndex = i
                onChange()
            end)
        end
    end)
    -- Every week: a button per weekday, Monday first, lit when ticked.
    w.wdayButtons = {}
    for i, wd in ipairs(C.Weekdays()) do
        local b = NewButton(w, wd.short, 36, 22)
        b:SetPoint("TOPLEFT", COL + (i - 1) * 36, -30)
        b:SetScript("OnClick", function()
            w.wdays[wd.wday] = not w.wdays[wd.wday] or nil
            onChange()
        end)
        b:SetScript("OnEnter", function(self) ShowTooltip(self, { wd.name }) end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        b.wday = wd.wday
        w.wdayButtons[i] = b
    end
    local timeLabel = NewLabel(w, L["Time"])
    w.time = NewInput(w, 70, 10)
    w.time:SetPoint("LEFT", timeLabel, "RIGHT", 12, 0)
    SetPlaceholder(w.time, C.TwelveHour() and "8:30" or "20:30")
    w.time:HookScript("OnTextChanged", function(_, user) if user then onChange() end end)
    w.time:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    w.ampm = NewSwitch(w, 48, { { text = L["AM"], value = "am" }, { text = L["PM"], value = "pm" } },
        function() return w.pm and "pm" or "am" end,
        function(v)
            w.pm = v == "pm"
            onChange()
        end)
    w.ampm:SetPoint("LEFT", w.time, "RIGHT", 8, 0)
    w.clock = NewLabel(w, "", "GameFontDisableSmall")
    w.info = NewInfoIcon(w, { L["Day and time"],
        L["In your game clock's time (the clock by the minimap: realm or local time, 24 h or AM/PM). Everyone sees it in their own clock."] })
    w.result = NewLabel(w, "", "GameFontHighlightSmall")
    w.result:SetPoint("TOPLEFT", COL + 4, -64)
    w.result:SetPoint("RIGHT", w, "RIGHT", -8, 0)
    w.result:SetJustifyH("LEFT")

    -- The typed time: hour and minute, or nil and why.
    local function Typed()
        local text = strtrim(w.time:GetText() or "")
        if text == "" then return nil, nil, L["Type the time it starts."] end
        local pm
        if C.TwelveHour() then pm = w.pm == true end
        local h, m = C.ParseTime(text, pm)
        if not h then
            return nil, nil, format(L["That's not a time: type it like %s."], C.TwelveHour() and "8:30" or "20:30")
        end
        return h, m
    end

    -- First date, week offsets (every week) or nil, and why when there's no date.
    function w:Get()
        if self.setStart and not self.touched then return self.setStart, self.setRep end
        local h, m, why = Typed()
        if not h then return nil, nil, why end
        local now = GetServerTime()
        if self.weekly then
            local dates = {}
            for wday in pairs(self.wdays) do
                local t = C.NextWeekday(wday, h, m, now)
                if t then dates[#dates + 1] = t end
            end
            if #dates == 0 then return nil, nil, L["Tick the days it comes back on."] end
            table.sort(dates)
            local rep = {}
            for i, t in ipairs(dates) do rep[i] = t - dates[1] end
            return dates[1], rep
        end
        local days = Days()
        local d = days[self.dayIndex] or days[1]
        local t = C.FromFields(d.year, d.month, d.day, h, m)
        if t <= now + 60 then return nil, nil, L["That time has already passed."] end
        if t > now + ns.Schedule.AHEAD_MAX then return nil, nil, L["A group can be planned up to a week ahead."] end
        return t
    end

    -- The first date (or nil and why), for what only needs it.
    function w:Start()
        local t, _, why = self:Get()
        return t, why
    end

    function w:Set(t, rep)
        self.setStart, self.setRep, self.touched = t, rep, nil
        local f = C.Fields(t)
        self.dayIndex = 1
        for i, d in ipairs(Days()) do
            if d.year == f.year and d.month == f.month and d.day == f.day then self.dayIndex = i end
        end
        self.weekly = rep and true or nil
        wipe(self.wdays)
        for _, off in ipairs(rep or { 0 }) do self.wdays[C.Wday(t + off)] = true end
        if C.TwelveHour() then
            self.pm = f.hour >= 12
            local h = f.hour % 12
            self.time:SetText(format("%d:%02d", h == 0 and 12 or h, f.min))
        else
            self.time:SetText(format("%02d:%02d", f.hour, f.min))
        end
    end

    function w:Clear()
        self.dayIndex, self.pm, self.weekly = 1, nil, nil
        self.setStart, self.setRep, self.touched = nil, nil, nil
        wipe(self.wdays)
        self.time:SetText("")
        self.time:ClearFocus()
    end

    -- Returns what Get() does.
    function w:Refresh()
        local twelve = C.TwelveHour()
        local weekly = self.weekly == true
        self.repeatSwitch:Update()
        self.dayLabel:SetText(weekly and L["Days"] or L["Day"])
        self.day:SetShown(not weekly)
        for _, b in ipairs(self.wdayButtons) do
            b:SetShown(weekly)
            if self.wdays[b.wday] then
                b:LockHighlight()
                b:GetFontString():SetTextColor(1, 1, 1)
            else
                b:UnlockHighlight()
                b:GetFontString():SetTextColor(1, 0.82, 0)
            end
        end
        timeLabel:ClearAllPoints()
        timeLabel:SetPoint("LEFT", weekly and self.wdayButtons[#self.wdayButtons] or self.day, "RIGHT", 18, 0)
        self.ampm:SetShown(twelve)
        if twelve then self.ampm:Update() end
        self.clock:ClearAllPoints()
        self.clock:SetPoint("LEFT", twelve and self.ampm or self.time, "RIGHT", 10, 0)
        self.clock:SetText("(" .. C.Name() .. ")")
        self.info:ClearAllPoints()
        self.info:SetPoint("LEFT", self.clock, "RIGHT", 6, 0)
        self.day:GenerateMenu()
        local t, rep, why = self:Get()
        if t then
            local text = "|cff9fdfff" .. C.When(t) .. "|r  |cff808080(" .. C.Until(t) .. ")|r"
            if rep then
                local dates = {}
                for i, off in ipairs(rep) do dates[i] = t + off end
                text = "|cff9fdfff" .. C.Every(dates) .. "|r  |cff808080" .. L["first:"] .. "|r " .. text
            end
            self.result:SetText(text)
        elseif strtrim(self.time:GetText() or "") ~= "" then
            self.result:SetText("|cffff4040" .. why .. "|r")
        else
            self.result:SetText("")
        end
        return t, rep, why
    end
    return w
end


-- "Every Tuesday and Thursday at 8:30 PM" from a first date and its week's offsets.
function Planned.WhenText(start, rep)
    local dates = {}
    for i, off in ipairs(rep) do dates[i] = start + off end
    return ns.Clock.Every(dates)
end

-- The same day and time as a planned group's data d (weekly: the same days and times, whatever
-- week the dates fall in).
function Planned.SameWhen(start, rep, d)
    if not rep or not d.rep then return not rep and not d.rep and start == d.start end
    return ns.Schedule.SameWeek(start, rep, d.start, d.rep)
end

local function BuildCreateForm(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f.partyRoles = {} -- [key] = role, for party members
    f.extra = {}      -- typed players to invite: { name, class, level }

    local formTitle = NewPageTitle(f, L["Create a group"])
    f.formTitle = formTitle
    -- The form keeps the last group's choices on purpose (you often post the same again);
    -- this starts it from empty.
    local reset = NewButton(f, L["Reset"], 110, 20)
    reset:SetPoint("LEFT", formTitle, "RIGHT", 14, 0)
    reset:SetScript("OnClick", function() f:Reset() end)
    local back = NewButton(f, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function()
        -- (Editing a planned group: back to its page, the form emptied on the next look.)
        if f.editing then
            UI.editPlanned = nil
            UI:ShowPlanned(f.editing)
            return
        end
        UI:ShowPage("browse")
    end)

    -- Dungeon (or activity, below)
    -- The chosen dungeon shows with its range, in its difficulty color.
    local dropdown = NewDungeonPicker(f, 360, function()
        local d = f.dungeon and ns.DungeonByKey(f.dungeon)
        return d and ns.DungeonLabel(d) or ("|cff808080" .. (f.raid and L["Choose a raid"]
            or f.bg and L["Choose a battleground"] or L["Choose a dungeon"]) .. "|r")
    end, {
        withTest = true, noActivities = true,
        only = function(d) return (d.raid == true) == (f.raid == true) and (d.bg == true) == (f.bg == true) end,
        isSelected = function(key) return f.dungeon == key end,
        selected = function() return f.dungeon end,
        onPick = function(key) f.dungeon = key; f.error = nil; f:Refresh() end,
    })
    dropdown:SetPoint("TOPLEFT", COL, -78)
    -- Right of it: how many players online are near the dungeon's levels (its range, 5 levels
    -- either side), my guild's and the allied ones seen: few, look elsewhere too; many, a better
    -- chance someone joins. An activity: the players in its zone now, right of the zone. Hover:
    -- what it counts.
    local NEAR_LEVELS = 5
    local MAX_LEVEL = 60
    local near = CreateFrame("Frame", nil, f)
    near:SetHeight(22)
    near:SetPoint("LEFT", dropdown, "RIGHT", 10, 0)
    near:EnableMouse(true)
    near.text = NewLabel(near, "", "GameFontHighlightSmall")
    near.text:SetPoint("LEFT")
    dropdown.near = near
    -- (not me, not in my group)
    local function Candidate(name)
        local short = name and Ambiguate(name, "none")
        return short ~= nil and not ns.IsMe(name) and not (UnitInParty(short) or UnitInRaid(short))
    end
    -- Online players in this zone now: guildmates by the roster's zone, allied players by the
    -- position they share (as on the Zone tab); a zone with levels: theirs 5 levels either side.
    -- count, lo, hi (nil: any level); nil: no zone.
    local function NearZone(zone)
        if not zone then return nil end
        local zoneName = ns.ZoneName(zone)
        local min, max = ns.ZoneRange(zone)
        local lo = min and math.max(1, min - NEAR_LEVELS)
        local hi = max and math.min(MAX_LEVEL, max + NEAR_LEVELS)
        local n, seen = 0, {}
        local function Add(name, level)
            local key = name and ns.NameKey(name)
            level = tonumber(level)
            if lo and not (level and level >= lo and level <= hi) then return end
            if key and not seen[key] and Candidate(name) then
                seen[key] = true
                n = n + 1
            end
        end
        for _, m in ipairs(ns.Guild:GetOnline()) do
            if zoneName and m.zone == zoneName then Add(m.name, m.level) end
        end
        for _, e in ipairs(ns.AllyMap:InZone(zone)) do Add(e.name, e.l) end
        return n, lo, hi
    end
    -- Online players (not me, not in my group) from lo to hi: count, lo, hi; nil: no range.
    local function NearLevel(d)
        if not (d and d.min and d.max) then return nil end
        local lo, hi = math.max(1, d.min - NEAR_LEVELS), math.min(MAX_LEVEL, d.max + NEAR_LEVELS)
        if d.raid then lo, hi = MAX_LEVEL, MAX_LEVEL end -- (a raid: the highest level only)
        if d.bg then lo, hi = d.min, d.max end -- (a battleground: its levels exactly, the game's own limits)
        local n, seen = 0, {}
        for _, p in ipairs(ns.Players:GetOnline()) do
            local key = p.key or ns.NameKey(p.name)
            local level = tonumber(p.level)
            if key and not seen[key] and level and level >= lo and level <= hi and Candidate(p.name) then
                seen[key] = true
                n = n + 1
            end
        end
        return n, lo, hi
    end
    function dropdown:UpdateNear()
        local n, lo, hi
        near:ClearAllPoints()
        if f.activity then
            local zone = f:ZoneChoice()
            n, lo, hi = NearZone(zone)
            self.nearZone = zone
            self.nearKind = "zone"
            near:SetPoint("LEFT", f.zoneInfo, "RIGHT", 10, 0)
        else
            local d = f.dungeon and ns.DungeonByKey(f.dungeon)
            n, lo, hi = NearLevel(d)
            self.nearKind = d and (d.raid and "raid" or d.bg and "bg") or nil
            near:SetPoint("LEFT", dropdown, "RIGHT", 10, 0)
        end
        self.nearCount, self.nearLo, self.nearHi = n, lo, hi
        near.text:SetText(n and ((n == 0 and "|cff808080" or "|cff9fdf7f") .. format(n == 1 and L["%d potential candidate online"] or L["%d potential candidates online"], n) .. "|r") or "")
        -- (shown first, then measured: hidden, the text measured 0, the count's hover area was a
        -- pixel wide and "Available: ..." lay over the text)
        near:SetShown(n ~= nil)
        near:SetWidth(math.max(20, near.text:GetStringWidth() or 0))
    end
    near:SetScript("OnEnter", function(self)
        if not dropdown.nearCount then return end
        local kind = dropdown.nearKind
        if kind == "zone" then
            local lines = { format(L["In %s now: %d"], ns.ZoneLabel(dropdown.nearZone) or "?", dropdown.nearCount) }
            if dropdown.nearLo then
                lines[#lines + 1] = format(L["Levels %d to %d: the zone's, 5 levels either side."], dropdown.nearLo, dropdown.nearHi)
            end
            lines[#lines + 1] = L["Counts your guild online in this zone and the allied players who share their position."]
            ShowTooltip(self, lines)
            return
        end
        ShowTooltip(self, {
            dropdown.nearLo == dropdown.nearHi and format(L["Online at level %d: %d"], dropdown.nearLo, dropdown.nearCount)
                or format(L["Online at levels %d to %d: %d"], dropdown.nearLo, dropdown.nearHi, dropdown.nearCount),
            kind == "raid" and L["A raid: the highest level only. Counts your guild online and the allied players seen online with La Taverne."]
                or kind == "bg" and L["A battleground: its levels exactly. Counts your guild online and the allied players seen online with La Taverne."]
                or L["The dungeon's levels, 5 levels either side. Counts your guild online and the allied players seen online with La Taverne."] })
    end)
    near:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Beside it: the available players who'd fit (a missing role, a dungeon they want or at
    -- their level). Hover: who; click: add one to the players invited when the group is posted.
    local availHint = CreateFrame("Button", nil, f)
    availHint:SetHeight(22)
    availHint:SetPoint("LEFT", near, "RIGHT", 14, 0) -- (after the count)
    availHint.text = NewLabel(availHint, nil, "GameFontHighlightSmall")
    availHint.text:SetPoint("LEFT", 0, 0)
    availHint.text:SetWordWrap(false)
    availHint:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    availHint:SetScript("OnEnter", function(self)
        local lines = { L["Available players who fit this group"] }
        for _, a in ipairs(self.players or {}) do
            lines[#lines + 1] = NameText(a.name, a.class, a.tag) .. "  " .. RoleIcons(a.roles)
        end
        lines[#lines + 1] = "|cff9fdf7f" .. L["Click: add one to the players to invite. They get the invitation when you post the group."] .. "|r"
        ShowTooltip(self, lines)
    end)
    availHint:SetScript("OnLeave", function() GameTooltip:Hide() end)
    availHint:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        ns.ContextMenu(self, function(_, root)
            root:CreateTitle(L["Available players who fit this group"])
            for _, a in ipairs(self.players or {}) do
                root:CreateButton(NameText(a.name, a.class, a.tag) .. "  " .. RoleIcons(a.roles), function()
                    f:AddExtra({ name = a.name })
                end)
            end
        end)
    end)
    availHint:Hide()

    -- Type: dungeon, raid, battleground or activity, the first row. A raid or a battleground is a
    -- dungeon picked from its own list (its size with it). An activity hides the dungeon row and
    -- shows its type, title and zone (two rows); everything below moves down (f.body). Each
    -- button as wide as its name, so the four and When fit on the row in French too.
    NewLabel(f, L["Type"]):SetPoint("TOPLEFT", 8, -50)
    f.kind = NewSwitch(f, nil, {
        { text = L["Dungeon"], value = "dungeon" },
        { text = L["Raid"], value = "raid" },
        { text = L["Battleground"], value = "bg" },
        { text = L["Activity"], value = "activity", tip = L["Groups that aren't dungeons, raids or battlegrounds: quests, world bosses, farming, world PvP..."] },
    }, function() return f.activity and "activity" or f.raid and "raid" or f.bg and "bg" or "dungeon" end, function(kind)
        f.activity = kind == "activity" or nil
        local raid, bg = kind == "raid" or nil, kind == "bg" or nil
        -- (a dungeon chosen isn't a raid or a battleground, and the other way)
        if raid ~= f.raid or bg ~= f.bg then f.dungeon = nil end
        f.raid, f.bg = raid, bg
        f.error = nil
        f:Refresh()
    end)
    f.kind:SetPoint("TOPLEFT", COL, -44)

    -- When: now (the group goes up now, with my party and the players to invite), or later (a
    -- day and a time: a planned group, Schedule.lua; players sign up until then). Later swaps
    -- the group members for the day and time. On the right of the Type row.
    f.when = NewSwitch(f, nil, {
        { text = L["Now"], value = "now" },
        { text = L["Later"], value = "later", tip = L["Plan the group for a day and time, up to a week ahead. Players sign up until then."] },
    }, function() return f.later and "later" or "now" end, function(v)
        f.later = v == "later" or nil
        f.error = nil
        f:Refresh()
    end)
    f.when:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -44)
    local whenLabel = NewLabel(f, L["When"])
    whenLabel:SetPoint("RIGHT", f.when, "LEFT", -10, 0)

    f.dungeonLabel = NewLabel(f, L["Dungeon"])
    f.dungeonLabel:SetPoint("TOPLEFT", 8, -84)
    f.activityLabel = NewLabel(f, L["Activity"])
    f.activityLabel:SetPoint("TOPLEFT", 8, -84)
    -- The type, then the title (required).
    f.activityType = ns.NewDropdown(f)
    f.activityType.large = true -- (rows like the dungeon list's)
    f.activityType:SetWidth(190)
    f.activityType:SetPoint("TOPLEFT", COL, -78)
    f.activityType:SetDefaultText("|cff808080" .. L["Choose an activity"] .. "|r")
    f.activityType:SetupMenu(function(_, root)
        for _, a in ipairs(ns.Activities) do
            root:CreateRadio(ns.ActivityIcon(a.key, 18) .. " " .. ns.ActivityName(a.key),
                function() return f.activityKey == a.key end,
                function()
                    f.activityKey = a.key
                    f.error = nil
                    -- PvP: no zone to start with (still the default: mine).
                    if a.key == "PVP" and f.zoneID == nil then f.zoneID = false end
                    f:Refresh()
                end)
        end
    end)
    f.title = NewInput(f, 200, 40)
    f.title:SetPoint("LEFT", f.activityType, "RIGHT", 14, 0)
    f.title:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    SetPlaceholder(f.title, L["Title (required)"])
    f.title:HookScript("OnTextChanged", function(_, user) if user then f:Refresh() end end)

    -- Zone: mine to start with (when it's in the zone table), any other, or none. f.zoneID: nil =
    -- the zone I'm in (follows me until another is picked), false = none, or a uiMapID.
    function f:ZoneChoice()
        if self.zoneID == nil then
            local mine = ns.MyZone()
            return mine and ns.Zones[mine] and mine or nil
        end
        return self.zoneID or nil
    end
    f.zoneLabel = NewLabel(f, L["Zone"])
    f.zoneLabel:SetPoint("TOPLEFT", 8, -118)
    f.zone = NewZoneInput(f, 360, function() return f:ZoneChoice() end, function(id)
        f.zoneID = id
        f:Refresh()
    end)
    f.zone:SetPoint("TOPLEFT", COL + 6, -112)
    SetPlaceholder(f.zone, L["No zone (any level)"])
    f.zoneInfo = NewInfoIcon(f, { L["Zone"], L["Where the activity is. Players can choose to hear only about activities in their zone, and At my level uses its level range."],
        L["Type part of its name and pick it in the list. Empty: no zone, for any level."] })
    f.zoneInfo:SetPoint("LEFT", f.zone, "RIGHT", 8, 0)

    -- Everything under the dungeon or activity rows.
    f.body = CreateFrame("Frame", nil, f)
    f.body:SetPoint("TOPLEFT")
    f.body:SetPoint("BOTTOMRIGHT")
    local body = f.body

    -- My role: big role icons with a checkbox. Starts with the role of the last group I posted
    -- (none the first time); clicking it again unpicks it. Picking one ticks it in the roles bar of the group list too (it
    -- replaces the role ticked there when there's only one, it's added when there are several).
    NewLabel(body, L["My role"]):SetPoint("TOPLEFT", 8, -98)
    f.roleButtons = {}
    for i, role in ipairs(ns.Groups.ROLES) do
        local button = NewRoleButton(body, role, 44, function()
            f.error = nil
            if f.myRole == role then -- unpick (the group still needs one before posting)
                f.myRole = nil
                f:Refresh()
                return
            end
            local ticked = ns.Groups.RoleList(ns.Groups:GetMyRoles())
            f.myRole = role
            if #ticked == 1 and ticked[1] ~= role then ns.Groups:SetMyRole(ticked[1], false) end
            ns.Groups:SetMyRole(role, true)
            f:Refresh()
        end)
        button:SetPoint("TOPLEFT", COL + 8 + (i - 1) * 64, -80)
        f.roleButtons[role] = button
    end

    -- Looking for: the role mix, the default for the size until changed with the arrows.
    local function Size()
        if f.activity then return f.activitySize or 5 end
        return f.dungeon and ns.DungeonSize(f.dungeon) or 5
    end
    -- An activity's size is the first thing of the row; a dungeon's comes with it.
    f.mixRow = NewMixRow(body, function(values)
        f.mix = values or CopyTable(ns.Groups.DEFAULT_COMPOSITION[Size()])
        f:Refresh()
    end, function(size)
        f.activitySize = size
        f:Refresh()
    end)
    f.mixRow:SetPoint("TOPLEFT", 0, -132)
    f.mixRow:SetPoint("RIGHT", f, "RIGHT", -8, 0)

    -- Everything under the Looking for row: one line lower when it has two (activities).
    f.lower = CreateFrame("Frame", nil, body)
    f.lower:SetPoint("TOPLEFT")
    f.lower:SetPoint("BOTTOMRIGHT")
    local lower = f.lower

    -- Note, a few lines
    local Y = -176
    NewLabel(lower, L["Note"]):SetPoint("TOPLEFT", 8, Y - 6)
    local noteArea = NewTextArea(lower, 460, 64, ns.Groups.NOTE_MAX)
    noteArea:SetPoint("TOPLEFT", COL, Y)
    noteArea:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    local note = noteArea.edit
    SetPlaceholder(note, L["Example: chain runs, quests welcome"])

    -- Group options: new players welcome, Discord required (and which channel)
    f.newbies = NewCheckbox(lower, ns.NewbieIcon(16) .. " " .. L["New players welcome"], function() f:Refresh() end)
    f.newbies:SetPoint("TOPLEFT", COL - 4, Y - 70)
    f.discord = NewCheckbox(lower, ns.DiscordIcon(16) .. " " .. L["Discord required"], function() f:Refresh() end)
    PlaceAfterLabel(f.discord, f.newbies, 28)
    f.discordChannel = NewInput(lower, 180, 40)
    PlaceAfterLabel(f.discordChannel, f.discord, 14)
    SetPlaceholder(f.discordChannel, L["Channel name"])

    -- Reset only shows when there's something to clear: a dungeon or activity type, a date, my
    -- role, players added, roles given to party members, a changed mix, a note, an option. Not
    -- the Type or When switches alone: switching back is one click, nothing to clear.
    local function UpdateReset()
        local dirty = f.dungeon or f.activityKey or (f.later and f.picker:Get())
            or strtrim(f.title:GetText() or "") ~= "" or f.myRole ~= ns.Groups:GetLastRole() or next(f.extra) or next(f.partyRoles) or f.mixChanged
            or f.newbies:GetChecked() or f.discord:GetChecked()
            or strtrim(note:GetText() or "") ~= "" or strtrim(f.discordChannel:GetText() or "") ~= ""
        reset:SetShown(dirty and not f.editing and true or false)
    end
    note:HookScript("OnTextChanged", UpdateReset)
    f.discordChannel:HookScript("OnTextChanged", UpdateReset)

    -- Group members: me, my party (role to choose), players to invite (remove button).
    -- Adding a player sits on the header row, right above the list it fills.
    f.membersHeader = NewLabel(lower, L["Group members"], "GameFontNormal")
    f.membersHeader:SetPoint("TOPLEFT", 8, Y - 114)
    f.nameInput = NewNameInput(lower, 240, function(picked) f:AddExtra(picked) end)
    f.nameInput:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    f.nameInput:SetPoint("BOTTOM", f.membersHeader, "BOTTOM", 0, -4)
    SetPlaceholder(f.nameInput, L["Add a guild member..."])

    f.members = NewScrollList(lower, MEMBER_ROW, function(row, e)
        if not row.built then
            RowBackground(row)
            row.name = NewLabel(row)
            row.name:SetPoint("LEFT", 8, 0)
            row.status = NewLabel(row, nil, "GameFontDisableSmall")
            row.status:SetPoint("LEFT", 270, 0)
            row.roleText = NewLabel(row)
            row.roleText:SetPoint("LEFT", 400, 0)
            row.roleDropdown = NewRoleDropdown(row, 150,
                function() return row.entry and f.partyRoles[row.entry.key] end,
                function(role) if row.entry then f.partyRoles[row.entry.key] = role; f:Refresh() end end,
                function() return row.entry and row.entry.class end)
            row.roleDropdown:SetPoint("LEFT", 394, 0)
            row.remove = NewIconButton(row, "remove", L["Remove"])
            row.remove:SetPoint("RIGHT", -10, 0)
            row.remove:SetScript("OnClick", function()
                for idx, x in ipairs(f.extra) do
                    if row.entry and ns.NameKey(x.name) == row.entry.key then table.remove(f.extra, idx) break end
                end
                f:Refresh()
            end)
            row.built = true
        end
        row.entry = e
        row.name:SetText(NameText(e.name, e.class, e.tag or e.guest))
        row.roleDropdown:SetShown(e.kind == "party")
        row.roleText:SetShown(e.kind ~= "party")
        row.remove:SetShown(e.kind == "extra")
        if e.kind == "me" then
            row.status:SetText(L["You"])
            row.roleText:SetText(f.myRole and RoleText(f.myRole) or ("|cff808080" .. L["Choose your role above"] .. "|r"))
        elseif e.kind == "party" then
            row.status:SetText(L["In your party"])
            RefreshDropdown(row.roleDropdown)
        else
            row.status:SetText(L["Will be invited"])
            row.roleText:SetText("")
        end
    end)
    f.members:SetPoint("TOPLEFT", f.membersHeader, "BOTTOMLEFT", -8, -10)
    f.members:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -20, 46)

    -- Later: the day and time, where the group members are otherwise.
    f.laterHeader = NewLabel(lower, L["Day and time"], "GameFontNormal")
    f.laterHeader:SetPoint("TOPLEFT", 8, Y - 114)
    f.picker = NewWhenPicker(lower, function()
        f.error = nil
        f:Refresh()
    end)
    f.picker:SetPoint("TOPLEFT", 0, Y - 136)
    f.picker:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.laterHint = NewLabel(lower, "", "GameFontDisableSmall")
    f.laterHint:SetPoint("TOPLEFT", 8, Y - 232)
    f.laterHint:SetPoint("RIGHT", f, "RIGHT", -24, 0)
    f.laterHint:SetJustifyH("LEFT")

    -- Bottom bar: what's still missing on the left, the main action on the right.
    local post = NewButton(f, L["Post group"], 180, 26)
    post:SetPoint("BOTTOMRIGHT", -2, 6)
    -- Greyed out: what's still missing, in its tooltip.
    post:SetMotionScriptsWhileDisabled(true)
    post:SetScript("OnEnter", function(self)
        if self.why then ShowTooltip(self, { self:GetText(), "|cffff4040" .. self.why .. "|r" }) end
    end)
    post:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.message = NewLabel(f, nil, "GameFontHighlightSmall")
    f.message:SetPoint("LEFT", f, "BOTTOMLEFT", 8, 19)
    f.message:SetPoint("RIGHT", post, "LEFT", -12, 0)
    f.message:SetJustifyH("RIGHT")
    f.message:SetWordWrap(false)
    -- An error about the player just typed stays until the form changes.
    local function Error(text)
        f.error = text
        f.message:SetText("|cffff4040" .. text .. "|r")
    end

    -- Me, then my party (mirrors the real party), then players to invite.
    local function Entries()
        local entries = {}
        local myKey = ns.NameKey(ns.FullName("player"))
        local party = ns.Groups.CurrentParty()
        local me = party[myKey]
        entries[1] = { kind = "me", key = myKey, name = me.name, class = me.class }
        local others = {}
        for key, info in pairs(party) do
            if key ~= myKey then
                if not f.partyRoles[key] and info.assignedRole then f.partyRoles[key] = info.assignedRole end
                if f.partyRoles[key] and not ns.CanTakeRole(info.class, f.partyRoles[key]) then f.partyRoles[key] = nil end
                others[#others + 1] = {
                    kind = "party", key = key, name = info.name, class = info.class,
                    guest = not ns.Guild:IsMember(info.name), tag = ns.Groups.TagFor(info.name, info.guild),
                }
            end
        end
        table.sort(others, function(a, b) return a.name < b.name end)
        for _, e in ipairs(others) do entries[#entries + 1] = e end
        for _, e in ipairs(f.extra) do
            local key = ns.NameKey(e.name)
            if not party[key] then -- they joined the party meanwhile: already listed above
                entries[#entries + 1] = { kind = "extra", key = key, name = e.name, class = e.class, tag = e.tag }
            end
        end
        return entries
    end

    function f:AddExtra(picked)
        local member = ns.Groups:FindPlayer(picked.name)
        if not member then
            Error(format(ns.Alliance:IsActive() and L["%s is not in the guild or the Guild Alliance."]
                or L["%s is not in the guild."], picked.name))
            return
        end
        local entries = Entries()
        local key = ns.NameKey(member.name)
        for _, e in ipairs(entries) do
            if e.key == key then
                Error(format(L["%s is already in the list."], member.name))
                return
            end
        end
        if #entries >= Size() then
            Error(format(L["This group has %d places at most."], Size()))
            return
        end
        self.extra[#self.extra + 1] = { name = member.name, class = member.class, level = member.level, tag = member.tag }
        self.error = nil
        self:Refresh()
    end

    -- Editing a planned group of mine (UI.editPlanned, from its page): the form filled in with it,
    -- Save changes instead of posting. Ends with Save, Back or another page (the form emptied).
    function f:LoadPlanned(id)
        local rec = ns.Schedule:Get(id)
        local d = rec and rec.cur and rec.cur.d
        if not d or d.cancelled or not ns.Schedule:IsMine(rec) then
            UI.editPlanned = nil
            return false
        end
        self.zone:ClearFocus()
        self.editing = id
        self.later = true
        self.activity = ns.IsActivity(d.dungeon) or nil
        self.raid = ns.IsRaid(d.dungeon) or nil
        self.bg = ns.IsBattleground(d.dungeon) or nil
        self.dungeon = not self.activity and d.dungeon or nil
        self.activityKey = self.activity and ns.DungeonKey(d.dungeon) or nil
        self.activitySize = self.activity and d.size or nil
        if self.activity then self.zoneID = d.zone or false else self.zoneID = nil end
        self.title:SetText(self.activity and d.title or "")
        for _, e in ipairs(d.roster or {}) do
            if ns.IsMe(e.n) and e.r then self.myRole = e.r end
        end
        self.roleLoaded = true
        wipe(self.extra)
        wipe(self.partyRoles)
        self.mixSize = self.activity and (d.size or 5) or ns.DungeonSize(d.dungeon)
        self.mix = d.comp and CopyTable(d.comp)
            or CopyTable(ns.Groups.DEFAULT_COMPOSITION[self.mixSize] or ns.Groups.DEFAULT_COMPOSITION[5])
        self.newbies:SetChecked(d.newbies == true)
        self.discord:SetChecked(d.discord == true)
        self.discordChannel:SetText(d.dc or "")
        note:SetText(d.note or "")
        note:ClearFocus()
        self.picker:Set(d.start, d.rep)
        self.error = nil
        return true
    end

    function f:Refresh()
        if UI.editPlanned ~= self.editing then
            if UI.editPlanned and self:LoadPlanned(UI.editPlanned) then
                -- (filled in: go on below)
            elseif self.editing then
                self.editing = nil
                self:Reset()
                return
            end
        end
        local editing = self.editing ~= nil
        -- My group removed on its own: its settings back in the form, ready to post again.
        local r = not editing and UI.repost
        if r then
            UI.repost = nil
            self.activity = ns.IsActivity(r.dungeon) or nil
            self.raid = ns.IsRaid(r.dungeon) or nil
            self.bg = ns.IsBattleground(r.dungeon) or nil
            self.dungeon = not self.activity and r.dungeon or nil
            self.activityKey = self.activity and ns.DungeonKey(r.dungeon) or nil
            self.activitySize = self.activity and r.size or nil
            if self.activity then self.zoneID = r.zone or false else self.zoneID = nil end
            self.title:SetText(self.activity and r.title or "")
            self.myRole = r.myRole or self.myRole
            self.roleLoaded = true
            wipe(self.extra)
            wipe(self.partyRoles)
            for key, role in pairs(r.roles or {}) do self.partyRoles[key] = role end
            self.mixSize = self.activity and (r.size or 5) or ns.DungeonSize(r.dungeon)
            self.mix = (r.composition and next(r.composition)) and CopyTable(r.composition)
                or CopyTable(ns.Groups.DEFAULT_COMPOSITION[self.mixSize] or ns.Groups.DEFAULT_COMPOSITION[5])
            self.newbies:SetChecked(r.newbies == true)
            self.discord:SetChecked(r.discord == true)
            self.discordChannel:SetText(r.discordChannel or "")
            note:SetText(r.note or "")
            note:ClearFocus()
            self.error = nil
        end
        -- "Create this group" from the Players page, for any of a kind: that kind, nothing chosen.
        if UI.presetKind then
            local kind = UI.presetKind
            self.activity = kind == "activities" or nil
            self.raid = kind == "raids" or nil
            self.bg = kind == "battlegrounds" or nil
            self.dungeon, self.activityKey = nil, nil
            UI.presetKind, UI.presetDungeon, UI.presetZone = nil, nil, nil
            self.error = nil
        end
        -- "Create this group" from the Players page: start on that dungeon.
        if UI.presetDungeon then
            -- (Other (see note) is an activity now: the Activity form, on that type.)
            if ns.IsActivity(UI.presetDungeon) then
                self.activity = true
                self.activityKey = ns.DungeonKey(UI.presetDungeon)
                -- (The zone most of those players asked for, when they asked for one.)
                if UI.presetZone then self.zoneID = UI.presetZone end
            else
                self.dungeon = UI.presetDungeon
                self.activity = nil
                self.raid = ns.IsRaid(UI.presetDungeon) or nil
                self.bg = ns.IsBattleground(UI.presetDungeon) or nil
            end
            UI.presetDungeon, UI.presetZone = nil, nil
            self.error = nil
        end
        dropdown:Update()
        dropdown:UpdateNear()
        -- Dungeon or activity: which rows show, and where the rest starts.
        local activity = self.activity == true
        local later = self.later == true
        self.kind:Update()
        self.when:Update()
        self.when:SetShown(not editing)
        whenLabel:SetShown(not editing)
        self.formTitle:SetText(editing and L["Edit the planned group"] or L["Create a group"])
        self.laterHint:SetText(editing
            and L["Players who signed up see the changes. A new day, time or dungeon asks them if they still come."]
            or L["Players sign up with their roles until then, even while you're offline; you choose who comes. Until it starts, you can still lead or join other groups."])
        for _, w in ipairs({ self.membersHeader, self.nameInput, self.members }) do w:SetShown(not later) end
        for _, w in ipairs({ self.laterHeader, self.picker, self.laterHint }) do w:SetShown(later) end
        post:SetText(editing and L["Save changes"] or later and L["Plan group"] or L["Post group"])
        dropdown:SetShown(not activity)
        self.dungeonLabel:SetShown(not activity)
        self.dungeonLabel:SetText(self.raid and L["Raid"] or self.bg and L["Battleground"] or L["Dungeon"])
        for _, w in ipairs({ self.activityLabel, self.activityType, self.title, self.zoneLabel, self.zone, self.zoneInfo }) do
            w:SetShown(activity)
        end
        self.body:SetPoint("TOPLEFT", 0, activity and -68 or -34)
        self.mixRow:ShowSize(activity)
        self.lower:SetPoint("TOPLEFT", 0, activity and -MIX_LINE or 0)
        if activity then
            self.activitySize = self.activitySize or 5
            self.activityType:GenerateMenu() -- (no type to start with, like the dungeon: one must be picked)
            if not self.zone:HasFocus() then self.zone:ShowChoice() end
        end
        local myClass = MyClass()
        -- The first time the form shows: the role of the last group I posted.
        if not self.roleLoaded then
            self.roleLoaded = true
            self.myRole = self.myRole or ns.Groups:GetLastRole()
        end
        if self.myRole and not ns.CanTakeRole(myClass, self.myRole) then self.myRole = nil end
        for role, button in pairs(self.roleButtons) do
            button:SetAllowed(ns.CanTakeRole(myClass, role))
            button:SetChecked(self.myRole == role)
        end

        local size = Size()
        -- (Later: the group is me alone for now; my party and the players to invite are for now.)
        local entries = later and { Entries()[1] } or Entries()
        SetListData(self.members, entries)
        local taken = { self.myRole }
        for _, e in ipairs(entries) do
            if e.kind == "party" and self.partyRoles[e.key] then taken[#taken + 1] = self.partyRoles[e.key] end
        end
        -- A new size: an activity's keeps its tanks and healers (DPS the rest); a dungeon's (5 /
        -- 10 / test) starts from its default mix.
        if self.mixSize ~= size then
            -- (Still the recommended mix of the old size, as fitted to the roles already there:
            -- the new size's recommended one.)
            local old = self.mixSize and ns.Groups.DEFAULT_COMPOSITION[self.mixSize]
            if activity and self.mix and old and not SameMix(self.mix, FitMix(old, taken)) then
                self.mix = ResizeMix(self.mix, size)
            else
                self.mix = CopyTable(ns.Groups.DEFAULT_COMPOSITION[size] or ns.Groups.DEFAULT_COMPOSITION[5])
            end
            self.mixSize = size
        end
        self.discordChannel:SetShown(self.discord:GetChecked())
        self.mix = FitMix(self.mix, taken)
        local missing = MissingFor(self.mix, taken)
        self.mixRow:SetMix(self.mix, size, missing)

        -- Available players who'd fit, not already listed: "Available: 1 Tank, 2 DPS".
        local listed = {}
        for _, e in ipairs(entries) do listed[e.key] = true end
        local players = {}
        for _, a in ipairs(ns.Players:GetFittingFor(activity and self.activityKey or self.dungeon, missing, activity and self:ZoneChoice() or nil)) do
            if not listed[ns.NameKey(a.name)] then players[#players + 1] = a end
        end
        availHint.players = players
        if #players > 0 and not later then
            local parts = {}
            for _, role in ipairs(ns.Groups.ROLES) do
                local n = 0
                if (missing[role] or 0) > 0 then
                    for _, a in ipairs(players) do if a.roles and a.roles[role] then n = n + 1 end end
                end
                if n > 0 then parts[#parts + 1] = n .. " " .. ns.RoleLabel(role) end
            end
            availHint.text:SetText("|cff9fdf7f" .. format(L["Available: %s"], table.concat(parts, ", ")) .. "|r")
            -- Beside the dungeon list, or an activity's zone (its title fills the first row),
            -- after the count of players online.
            local beside = dropdown.near:IsShown() and dropdown.near or (activity and self.zoneInfo or dropdown)
            availHint:ClearAllPoints()
            availHint:SetPoint("LEFT", beside, "RIGHT", 14, 0)
            local room = (self:GetRight() or 0) - (beside:GetRight() or 0) - 38
            local width = availHint.text:GetStringWidth() or 0
            if room > 40 then width = math.min(width, room) end
            availHint.text:SetWidth(width)
            availHint:SetWidth(width + 4)
            availHint:Show()
        else
            availHint:Hide()
        end
        local default = ns.Groups.DEFAULT_COMPOSITION[size] or ns.Groups.DEFAULT_COMPOSITION[5]
        self.mixChanged = not SameMix(self.mix, FitMix(default, taken))
        UpdateReset()

        -- Validation
        local err
        local canPost, why = ns.Groups:CanPost()
        local start, startWhy
        if later then
            canPost = true
            local _
            start, _, startWhy = self.picker:Refresh()
        end
        if not canPost then
            err = why
        elseif activity and not self.activityKey then
            err = L["Choose the type of activity."]
        elseif activity and not ns.Groups.CleanTitle(self.title:GetText()) then
            err = L["Give the activity a title."]
        elseif not activity and not self.dungeon then
            err = self.raid and L["Choose a raid."] or self.bg and L["Choose a battleground."] or L["Choose a dungeon."]
        elseif not activity and not later and not ns.CanEnter(self.dungeon) then
            -- (Now only: planned for later, I may have the level by then.)
            local min = ns.DungeonByKey(self.dungeon).min
            err = self.bg and format(L["This battleground opens at level %d: plan it for later, or let a level %d or more lead it."], min, min)
                or format(L["This raid is for level %d: plan it for later, or let a level %d lead it."], min, min)
        elseif not self.myRole then
            err = L["Choose your role."]
        elseif later and not start then
            err = startWhy
        elseif #entries > size then
            err = format(L["This group has %d places at most."], size)
        else
            for _, e in ipairs(entries) do
                if e.kind == "party" and not self.partyRoles[e.key] then
                    err = format(L["Choose a role for %s."], e.name)
                    break
                end
            end
        end
        -- What's left to do: in the greyed button's tooltip. The bottom line only shows an
        -- error (a player that can't be added).
        self.message:SetText(self.error and ("|cffff4040" .. self.error .. "|r") or "")
        post.why = err
        post:SetEnabled(err == nil)
    end

    function f:Reset()
        -- (Leaving the zone field first: its Commit takes a zone being typed, cleared below.)
        self.zone:ClearFocus()
        self.dungeon = nil
        self.activity = nil
        self.raid, self.bg = nil, nil
        self.activityKey, self.activitySize, self.zoneID = nil, nil, nil
        self.title:SetText("")
        self.title:ClearFocus()
        self.myRole = ns.Groups:GetLastRole() -- back to the role of my last group
        self.later = nil
        self.picker:Clear()
        self.error = nil
        wipe(self.extra)
        wipe(self.partyRoles)
        self.mixSize = nil -- back to the default mix
        self.newbies:SetChecked(false)
        self.discord:SetChecked(false)
        self.discordChannel:SetText("")
        note:SetText("")
        note:ClearFocus()
        dropdown:Update()
        self:Refresh()
    end

    -- (A function, not post:Click(): a button's Click() from its own OnClick seems to do nothing in
    -- game, so "Plan group" did nothing when the overlap check went on at once.)
    local OnPost
    function OnPost()
        local roles = CopyTable(f.partyRoles)
        roles[ns.NameKey(ns.FullName("player"))] = f.myRole
        local default = ns.Groups.DEFAULT_COMPOSITION[Size()]
        local composition = (default and not SameMix(f.mix, default)) and CopyTable(f.mix) or nil

        local activity = f.activity == true
        if f.zone:HasFocus() then f.zone:ClearFocus() end -- (takes a zone being typed)
        f.zone:Commit()
        if f.later then
            local start, rep = f.picker:Get()
            local fields = start and {
                dungeon = activity and f.activityKey or f.dungeon,
                title = activity and ns.Groups.CleanTitle(f.title:GetText()) or nil,
                zone = activity and f:ZoneChoice() or nil,
                size = Size(), comp = composition, note = strtrim(note:GetText() or ""),
                newbies = f.newbies:GetChecked() or nil, discord = f.discord:GetChecked() or nil,
                dc = f.discord:GetChecked() and strtrim(f.discordChannel:GetText() or "") or nil,
                start = start, rep = rep, me = { r = f.myRole, c = MyClass(), l = UnitLevel("player") },
            }
            local was = f.editing and ns.Schedule:Get(f.editing)
            was = was and was.cur and was.cur.d
            if start and not (was and Planned.SameWhen(start, rep, was)) and not f.overlapOk then
                Planned.AskOverlap(start, f.editing, function()
                    f.overlapOk = true
                    OnPost()
                    f.overlapOk = nil
                end, rep, f.activity and f.activityKey or f.dungeon)
                return
            end
            if f.editing then
                local id = f.editing
                fields = fields or {}
                fields.all = true
                local saved, why = false, nil
                if start then saved, why = ns.Schedule:Update(id, fields) end
                if not saved then
                    Error(ns.demo and L["Demo mode: the buttons do nothing."]
                        or why == "behind" and L["This group was changed elsewhere and your copy is catching up: try again in a moment."]
                        or L["The changes couldn't be saved: check the day and time."])
                    return
                end
                ns.Groups:SetLastRole(f.myRole)
                ns.Print(L["Changes saved."])
                UI.editPlanned = nil
                UI:ShowPlanned(id)
                return
            end
            local id = fields and ns.Schedule:Create(fields)
            if not id then
                Error(ns.demo and L["Demo mode: the buttons do nothing."]
                    or L["The group couldn't be planned: check the day and time."])
                return
            end
            ns.Groups:SetLastRole(f.myRole)
            ns.Print(format(L["Group planned: %s."], rep and Planned.WhenText(start, rep) or ns.Clock.When(start)))
            f.later = nil
            f.picker:Clear()
            f.error = nil
            note:SetText("")
            note:ClearFocus()
            -- Browse, the Planned part open on it.
            ns.db.showPlanned = true
            UI:ShowPage("browse")
            UI.focusGroup = { id = id, flashUntil = GetTime() + 3 }
            UI:Refresh()
            return
        end
        local posted = ns.Groups:Create(activity and f.activityKey or f.dungeon, roles, f.extra, strtrim(note:GetText() or ""), composition, {
            newbies = f.newbies:GetChecked(),
            discord = f.discord:GetChecked(),
            discordChannel = f.discordChannel:GetText(),
            title = activity and f.title:GetText() or nil,
            zone = activity and f:ZoneChoice() or nil,
            size = activity and Size() or nil,
        })
        if not posted then return end
        Planned.PlannedSoonNote()
        ns.Groups:SetLastRole(f.myRole) -- the next form starts with it
        -- My group says it went out (see BuildManageView).
        UI.justPosted = GetTime()

        wipe(f.extra)
        f.error = nil
        note:SetText("")
        note:ClearFocus()
    end
    post:SetScript("OnClick", function() OnPost() end)

    return f
end

-- Planned group page (its leader's and co-leader's) -----------------------------------------------
-- When it starts and a new day or time; a weekly group's next date, which can be called off. The
-- players who signed up, in lists: Going (accepted: they're invited at the start), Backups
-- (invited by hand from the group once it's up), Signed up (waiting for an answer), Declined.
-- Each row moves the player from list to list. Others see a planned group in Browse only, with
-- counts, no names.

local ROSTER_ORDER = { accepted = 1, backup = 2, waiting = 3, declined = 4 }

local function BuildPlannedPanel()
    local p = NewPanel()
    local S = ns.Schedule
    p.header = NewPageTitle(p, "")
    local back = NewButton(p, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() UI:ShowPage("browse") end)
    p.cancel = NewButton(p, L["Cancel group"], 150)
    p.cancel:SetPoint("RIGHT", back, "LEFT", -6, 0)
    p.cancel:SetScript("OnClick", function()
        local id = UI.plannedId
        ns.ConfirmDialog({ kind = "cancelPlanned",
            text = L["Cancel this planned group? Everyone sees it cancelled."],
            buttons = {
                { text = L["Cancel group"], onClick = function()
                    S:Cancel(id)
                    UI:ShowPage("browse")
                end },
                { text = L["Keep it"] },
            } })
    end)
    p.edit = NewButton(p, L["Edit"], 110)
    p.edit:SetPoint("RIGHT", p.cancel, "LEFT", -6, 0)
    p.edit:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Edit"], L["Change the dungeon or activity, your role, the roles wanted, the note, the options, the day and time."] })
    end)
    p.edit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.edit:SetScript("OnClick", function()
        UI.editPlanned = UI.plannedId
        UI:ShowPage("mygroup")
    end)
    p.start = NewButton(p, L["Start now"], 120)
    p.start:SetPoint("RIGHT", p.edit, "LEFT", -6, 0)
    p.start:SetMotionScriptsWhileDisabled(true)
    p.start:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Start now"], L["Lists the group now and invites the players going."], L["Up to 6 h before its time."] })
    end)
    p.start:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.start:SetScript("OnClick", function() UI:StartPlanned(UI.plannedId) end)
    p.header:SetPoint("RIGHT", p.start, "LEFT", -10, 0)
    p.header:SetJustifyH("LEFT")
    p.header:SetWordWrap(false)
    -- Co-leader: one of the accepted players, who can start (and change) it too, if I'm away.
    p.co = ns.NewDropdown(p)
    p.co:SetWidth(190)
    p.co:SetPoint("TOPRIGHT", -8, -34)
    p.co:SetupMenu(function(_, root)
        local rec = UI.plannedId and S:Get(UI.plannedId)
        local d = rec and rec.cur and rec.cur.d
        if not d then return end
        root:CreateRadio(L["Nobody"], function() return d.co == nil end,
            function() S:Update(rec.id, { co = false }) end)
        for _, e in ipairs(d.roster or {}) do
            if e.s == "accepted" and not ns.IsMe(e.n) and ns.NameKey(e.n) ~= ns.NameKey(d.leader) then
                root:CreateRadio(NameText(e.n, e.c), function() return d.co ~= nil and ns.NameKey(d.co) == ns.NameKey(e.n) end,
                    function() S:Update(rec.id, { co = e.n }) end)
            end
        end
    end)
    local coLabel = NewLabel(p, L["Co-leader"])
    coLabel:SetPoint("RIGHT", p.co, "LEFT", -8, 0)
    local coInfo = NewInfoIcon(p, { L["Co-leader"], L["One of the accepted players. They can start the group, change it, and answer sign-ups while you're away."] })
    coInfo:SetPoint("RIGHT", coLabel, "LEFT", -6, 0)
    p.when = NewLabel(p, "", "GameFontHighlight")
    p.when:SetPoint("TOPLEFT", 8, -38)
    p.when:SetPoint("RIGHT", coInfo, "LEFT", -8, 0)
    p.when:SetJustifyH("LEFT")
    p.when:SetWordWrap(false)

    -- A new day or time: players who signed up are asked if they still come.
    local timeHeader = NewSectionHeader(p, L["New day or time"])
    timeHeader:SetPoint("TOPLEFT", 8, -66)
    -- A weekly group: call off its next date (or bring back a date called off).
    p.dateOff = NewButton(p, "", 200, 20)
    p.dateOff:SetPoint("TOPRIGHT", -8, -62)
    p.dateOff:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.picker = NewWhenPicker(p, function() p:Refresh() end)
    p.picker:SetPoint("TOPLEFT", 0, -88)
    p.picker:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    p.save = NewButton(p, L["Change the time"], 150, 22)
    p.save:SetPoint("TOPRIGHT", -8, -144)
    p.save:SetMotionScriptsWhileDisabled(true)
    p.save:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Change the time"], L["Players who signed up are asked if they still come (a new dungeon too)."] })
    end)
    p.save:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.save:SetScript("OnClick", function()
        local t, rep = p.picker:Get()
        local id = UI.plannedId
        if not t then return end
        local function Save()
            local ok, why = S:Update(id, { start = t, rep = rep or false })
            if why == "behind" then
                ns.Print(L["This group was changed elsewhere and your copy is catching up: try again in a moment."])
            end
            if ok then
                ns.Print(format(L["New time: %s."], rep and Planned.WhenText(t, rep) or ns.Clock.When(t)))
                p.loaded = nil
                p:Refresh()
            end
        end
        local rec = S:Get(id)
        Planned.AskOverlap(t, id, Save, rep, rec and rec.cur and rec.cur.d.dungeon)
    end)

    -- Who signed up, list by list.
    p.rosterHeader = NewSectionHeader(p, "")
    p.rosterHeader:SetPoint("TOPLEFT", 8, -182)
    p.missing = NewLabel(p, "", "GameFontHighlightSmall")
    p.missing:SetPoint("BOTTOMRIGHT", p.rosterHeader.line, "TOPRIGHT", 0, 4)
    p.empty = NewLabel(p, L["Nobody has signed up yet."], "GameFontDisable")
    p.empty:SetPoint("TOP", 0, -300) -- under the leader's own row (the list: its title, then them)
    p.list = NewScrollList(p, 36, function(row, e)
        if not row.built then
            RowBackground(row)
            row.name = NewLabel(row)
            row.name:SetPoint("TOPLEFT", 8, -5)
            row.detail = NewLabel(row, nil, "GameFontDisableSmall")
            row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
            row.roles = NewLabel(row)
            row.roles:SetPoint("LEFT", 220, 0)
            row.status = NewLabel(row, nil, "GameFontHighlightSmall")
            row.status:SetPoint("LEFT", 300, 0)
            row.decline = NewButton(row, L["Decline"], 84)
            row.decline:SetPoint("RIGHT", -6, 0)
            row.backup = NewButton(row, L["Backup"], 84)
            row.backup:SetPoint("RIGHT", row.decline, "LEFT", -4, 0)
            row.accept = NewButton(row, L["Accept"], 84)
            row.accept:SetPoint("RIGHT", row.backup, "LEFT", -4, 0)
            row.accept:SetMotionScriptsWhileDisabled(true)
            row.accept:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.title = NewLabel(row, nil, "GameFontNormal")
            row.title:SetPoint("BOTTOMLEFT", 8, 6)
            row.built = true
        end
        -- A list's title line.
        local header = e.header ~= nil
        row.title:SetShown(header)
        for _, x in ipairs({ row.name, row.detail, row.roles, row.status }) do x:SetShown(not header) end
        if header then
            row.title:SetText(e.header)
            for _, b in ipairs({ row.accept, row.backup, row.decline }) do b:Hide() end
            return
        end
        local id = UI.plannedId
        local rec = S:Get(id)
        local d = rec and rec.cur and rec.cur.d
        row.name:SetText(NameText(e.n, e.c))
        row.detail:SetText(e.l and format(L["Level %d"], e.l) or "")
        local icons = {}
        for _, role in ipairs(e.roles or {}) do icons[#icons + 1] = ns.RoleIcon(role, 18) end
        row.roles:SetText(table.concat(icons, " "))
        local text
        if e.s == "accepted" then
            text = "|cff20ff20" .. (e.r and format(L["Accepted as %s"], ns.RoleLabel(e.r)) or L["Accepted"]) .. "|r"
        elseif e.s == "backup" then
            text = "|cffffd100" .. L["Backup"] .. "|r"
        elseif e.s == "declined" then
            text = "|cffff4040" .. L["Declined"] .. "|r"
        else
            text = "|cffffffff" .. L["Signed up"] .. "|r"
        end
        if e.s ~= "declined" and e.stale then text = text .. "  |cffff9900" .. L["(change not confirmed)"] .. "|r" end
        if e.s ~= "declined" and e.outNext then text = text .. "  |cffff9900" .. L["Not this week"] .. "|r" end
        if e.s ~= "declined" and e.lateNext then text = text .. "  |cffff9900" .. L["Late"] .. "|r" end
        local me = ns.IsMe(e.n)
        if me then text = "|cff20ff20" .. L["You"] .. "|r" .. (e.r and ("  " .. RoleText(e.r)) or "") end
        row.status:SetText(text)
        -- (no buttons on my row, nor on the leader's: a co-leader doesn't decide for the leader)
        local leaderRow = d and ns.NameKey(e.n) == ns.NameKey(d.leader)
        for _, b in ipairs({ row.accept, row.backup, row.decline }) do b:SetShown(not me and not leaderRow) end
        if me or leaderRow then return end
        -- Going full: Accept puts them in the backups instead (said in its tooltip and in chat).
        local full = d and e.s ~= "accepted" and S.Accepted(d) >= S.Size(d)
        row.accept:SetText(e.s == "backup" and L["Going"] or L["Accept"])
        row.accept:SetEnabled(e.s ~= "accepted" and not (full and e.s == "backup"))
        row.accept:SetScript("OnEnter", function(self)
            if full then ShowTooltip(self, { self:GetText(), L["The group is full: they go to the backups. Move someone to the backups first to make room."] }) end
        end)
        row.backup:SetEnabled(e.s ~= "backup")
        row.decline:SetEnabled(e.s ~= "declined")
        local function Decided(got)
            if got == "backup" and e.s ~= "backup" then
                ns.Print(format(L["The group is full: %s is a backup."], e.n))
            end
        end
        row.accept:SetScript("OnClick", function(button)
            local roles = e.roles or {}
            if #roles == 1 then
                Decided(S:Decide(id, e.n, "accepted", roles[1]))
            elseif #roles > 1 then
                RoleMenu(button, L["Accept as..."], roles, function(role) Decided(S:Decide(id, e.n, "accepted", role)) end)
            end
        end)
        row.backup:SetScript("OnClick", function() S:Decide(id, e.n, "backup") end)
        row.decline:SetScript("OnClick", function() S:Decide(id, e.n, "declined") end)
    end)
    p.list:SetPoint("TOPLEFT", 0, -212)
    p.list:SetPoint("BOTTOMRIGHT", -20, 0)

    function p:Refresh()
        local rec = UI.plannedId and S:Get(UI.plannedId)
        if not rec or not rec.cur or rec.cur.d.cancelled or not S:IsMine(rec) then
            -- Gone (cancelled, expired): back to the list.
            C_Timer.After(0, function() if UI:CurrentPanel() == p then UI:ShowPage("browse") end end)
            return
        end
        local d = rec.cur.d
        local l = S:AsListing(rec)
        local nextDate = l.start
        local size = ns.Groups:GetSize(l)
        self.header:SetText(ns.Groups:Title(l) .. (size ~= 5 and (" |cffffd100(" .. size .. ")|r") or ""))
        local whenText = "|cff9fdfff" .. ns.Clock.When(nextDate) .. "|r  |cff808080(" .. ns.Clock.Until(nextDate)
            .. ", " .. ns.Clock.Name() .. ")|r"
        if d.rep then whenText = "|cff9fdfff" .. Planned.PlannedEvery(rec) .. "|r  |cff808080" .. L["next:"] .. "|r " .. whenText end
        self.when:SetText(whenText)
        self.co:GenerateMenu()
        self.co:SetDefaultText(d.co and NameText(d.co) or L["Nobody"])
        -- (from 6 h before its date: earlier, it would mark a date days away started)
        local from = S:StartingDate(rec)
        self.start:SetEnabled(from ~= nil and not ns.Groups:ForPlan(rec.id) and GetServerTime() >= from - S.LIVE_EARLY)
        -- Weekly: call off the next date, or bring back the first one called off.
        local now = GetServerTime()
        local offDate
        for _, x in ipairs(d.off or {}) do
            if x + S.START_WINDOW > now and (not offDate or x < offDate) then offDate = x end
        end
        self.dateOff:SetShown(d.rep ~= nil)
        if d.rep then
            local target = offDate or nextDate
            self.dateOff:SetText(format(offDate and L["Bring back %s"] or L["Call off %s"], ns.Clock.DayText(target)))
            self.dateOff:SetScript("OnEnter", function(b)
                ShowTooltip(b, { b:GetText(), offDate and L["This date was called off: it's on again, for everyone in the group."]
                    or L["Only this date: the group comes back the next time. Everyone in it is told."] })
            end)
            self.dateOff:SetScript("OnClick", function() S:SetDateOff(rec.id, target, not offDate) end)
        end
        -- The picker starts on the group's time (again after a change).
        local key = rec.id .. ":" .. d.start .. ":" .. table.concat(d.rep or {}, ",")
        if self.loaded ~= key then
            self.loaded = key
            self.picker:Set(d.start, d.rep)
        end
        local t, rep = self.picker:Refresh()
        self.save:SetEnabled(t ~= nil and not Planned.SameWhen(t, rep, d))
        -- The lists, each under its title; the next date's "not this week" and "late" said.
        local entries, counts = {}, { accepted = 0, backup = 0, waiting = 0, declined = 0 }
        for _, e in ipairs(d.roster or {}) do
            local copy = {}
            for k, v in pairs(e) do copy[k] = v end
            copy.stale = (e.t or 0) < (d.timeRev or 0)
            for _, x in ipairs(e.out or {}) do
                if x == nextDate then copy.outNext = true end
            end
            copy.lateNext = e.late == nextDate or nil
            entries[#entries + 1] = copy
            counts[e.s] = (counts[e.s] or 0) + 1
        end
        table.sort(entries, function(a, b)
            local oa, ob = ROSTER_ORDER[a.s] or 9, ROSTER_ORDER[b.s] or 9
            if oa ~= ob then return oa < ob end
            local la, lb = ns.IsMe(a.n), ns.IsMe(b.n)
            if la ~= lb then return la end
            return a.n < b.n
        end)
        local TITLES = {
            accepted = format(L["Going (%d/%d)"], counts.accepted, size),
            backup = format(L["Backups (%d)"], counts.backup),
            waiting = format(L["Signed up, to answer (%d)"], counts.waiting),
            declined = format(L["Declined (%d)"], counts.declined),
        }
        local list, last = {}, nil
        for _, e in ipairs(entries) do
            if e.s ~= last then
                last = e.s
                list[#list + 1] = { header = TITLES[e.s] or "" }
            end
            list[#list + 1] = e
        end
        self.rosterHeader:SetText(format(L["Signed up (%d)"], #entries))
        self.missing:SetText(MissingLine(l) .. "   |cffb0b0b0" .. Planned.PlannedCounts(rec, nextDate) .. "|r")
        self.empty:SetShown(#entries <= 1)
        SetListData(self.list, list)
    end
    return p
end

function UI:ShowPlanned(id)
    self.plannedId = id
    self:ShowPage("planned")
end

-- Starting a planned group, and its reminders (Schedule.lua) --------------------------------------

-- The window open on a planned group: its page (mine), the group it became, or its row.
function UI:OpenPlanned(id)
    local live = ns.Groups:ForPlan(id)
    if live then
        self:ShowGroup(live.id)
        return
    end
    self:Open()
    local rec = ns.Schedule:Get(id)
    if rec and ns.Schedule:IsMine(rec) and not rec.cur.d.cancelled then
        self:ShowPlanned(id)
        return
    end
    ns.db.showPlanned = true
    self:ShowPage("browse")
    self.focusGroup = { id = id, flashUntil = GetTime() + 3 }
    self:Refresh()
end

-- Lists it as a normal group: me (my role on its roster), my party, and the players going that
-- date (accepted, not out) invited with the role they were accepted as; the backups are invited
-- by hand from the group's page. The leader (or co-leader) marks the date started; for a player
-- taking the lead, the leader's addon does when it sees the group (its plan field).
function UI:StartPlanned(id)
    local S, G = ns.Schedule, ns.Groups
    local rec = S:Get(id)
    local d = rec and rec.cur and rec.cur.d
    if not d or d.cancelled then return false end
    if ns.demo then
        ns.Print(L["Demo mode: the buttons do nothing."])
        return false
    end
    if G:ForPlan(id) then
        ns.Print(L["This planned group has already started."])
        return false
    end
    -- (the date starting now, even marked started: its live group may have fallen apart)
    local date = S:StartingDate(rec)
    if not date then
        ns.Print(L["This planned group is over."])
        return false
    end
    if GetServerTime() < date - S.LIVE_EARLY then
        ns.Print(L["A planned group can be started up to 6 h before its time."])
        return false
    end
    local ok, why = G:CanPost()
    if not ok then
        ns.Print(why)
        return false
    end
    local byKey = {}
    for _, e in ipairs(d.roster or {}) do byKey[ns.NameKey(e.n)] = e end
    local party = G.CurrentParty()
    local myKey = ns.NameKey(ns.FullName("player"))
    local roles = {}
    for key in pairs(party) do
        local e = byKey[key]
        if e and e.r then roles[key] = e.r end
    end
    roles[myKey] = roles[myKey] or G:GetLastRole()
    local invites = {}
    for _, e in ipairs(d.roster or {}) do
        local key = ns.NameKey(e.n)
        local out = false
        for _, x in ipairs(e.out or {}) do
            if x == date then out = true end
        end
        if e.s == "accepted" and not out and not party[key] and key ~= myKey then
            invites[#invites + 1] = { name = e.n, class = e.c, level = e.l, role = e.r }
        end
    end
    local posted = G:Create(d.dungeon, roles, invites, d.note or "", d.comp, {
        newbies = d.newbies, discord = d.discord, discordChannel = d.dc,
        title = d.title, zone = d.zone, size = d.size, plan = id,
    })
    if not posted then return false end
    if S:IsMine(rec) then S:MarkStarted(id, date) end
    self:Open()
    self:ShowPage("mygroup")
    return true
end

function Planned.PlannedName(rec)
    return ns.Groups:Title(ns.Schedule:AsListing(rec))
end

function Planned.PlannedLink(id)
    return "|Haddon:LaTaverne:planned:" .. id .. "|h|cff71d5ff[" .. L["View"] .. "]|r|h"
end

-- My state for the start: asked to confirm a new time ("retime"), what the roster says I am:
-- a backup or a player not answered yet isn't treated as going.
function Planned.StartState(rec, state)
    if state ~= "retime" then return state end
    local st = ns.Schedule:RosterStatus(rec)
    if st == "accepted" then return "retime" end
    return st or "waiting"
end

-- At the start: the leader is asked to start it, a player accepted is told the invite is coming.
function Planned.ShowStartPopup(id)
    local S, G = ns.Schedule, ns.Groups
    local rec = S:Get(id)
    local d = rec and rec.cur and rec.cur.d
    if not d or d.cancelled or S:IsOver(rec) or G:ForPlan(id) then return end
    -- (the date starting now, kept: once the group is listed, the next date is next week's)
    local date = S:When(rec)
    if GetServerTime() >= date + S.START_WINDOW then return end
    local name = Planned.PlannedName(rec)
    local state = Planned.StartState(rec, S:MyState(rec))
    if state == "leader" then
        local text = format(L["Your planned group starts now: %s."], name) .. "\n\n"
        if IsInGroup() and not G:IsLeading() then
            ns.ConfirmDialog({ kind = "plannedStart",
                text = text .. L["Only a party leader can start it: leave your party or ask for the lead, then click Start now on its page."],
                buttons = {
                    { text = L["Open its page"], onClick = function() UI:OpenPlanned(id) end },
                    { text = L["Later"] },
                } })
            return
        end
        local busy = IsInGroup() or G:GetMine()
        ns.ConfirmDialog({ kind = "plannedStart",
            text = text .. (busy and L["Start it with your party? The group you have listed now is replaced, and the accepted players are invited."]
                or L["Invite everyone accepted?"]),
            buttons = {
                { text = busy and L["Start"] or L["Invite everyone"], onClick = function() UI:StartPlanned(id) end },
                { text = L["Later"] },
            } })
    elseif state == "accepted" or state == "retime" then
        local text = format(L["A planned group you're in starts now: %s."], name) .. "\n\n" .. L["The leader invites you."]
        if LeaderOffline(S:AsListing(rec)) then
            text = text .. "\n" .. L["Its leader is offline: if nobody starts it, you can take the lead from its row in the group list."]
        end
        ns.ConfirmDialog({ kind = "plannedStart", text = text,
            buttons = {
                { text = L["OK"] },
                { text = L["I'll be late"], onClick = function()
                    if S:SetLate(id, true, date) then ns.Print(L["The leader sees that you'll be late."]) end
                end },
                { text = L["I can't come"], onClick = function()
                    -- (weekly: this date only, still in the group for the next ones)
                    if S:IsWeekly(rec) then
                        if S:SetOut(id, date, true) then ns.Print(L["The leader sees you can't come this time."]) end
                    else
                        S:Withdraw(id)
                    end
                end },
            } })
    end
end

Planned.heldPopups = {} -- start popups held back during a fight: shown when it ends

-- Schedule:OnReminder: 10 min before (chat line, sound), and at the start (chat line, sound, and
-- the popup for the leader and the players accepted; after the fight if there's one). Demo mode
-- and a real guild's group in test mode: the chat line only.
function Planned.OnPlannedReminder(rec, stage, state, real, alt, date)
    state = Planned.StartState(rec, state)
    local name = Planned.PlannedName(rec)
    local tail = real and ("  |cff808080" .. L["(a real guild's group: leave test mode to manage it)"] .. "|r")
        or (" " .. Planned.PlannedLink(rec.id))
    local text
    if state == "alt" then
        -- (another of my characters is in it: I may be on the wrong one)
        local minutes = math.max(1, math.ceil((date - GetServerTime()) / 60))
        text = stage == "soon" and format(L["Your character %s is in a planned group that starts in %d min: %s."], alt, minutes, name)
            or format(L["Your character %s is in a planned group that starts now: %s."], alt, name)
        ns.Print(text .. tail)
        return
    end
    if stage == "soon" then
        local minutes = math.max(1, math.ceil((date - GetServerTime()) / 60))
        if state == "leader" then
            text = format(L["Your planned group starts in %d min: %s."], minutes, name)
        else
            text = format(L["A planned group you signed up for starts in %d min: %s."], minutes, name)
            if state == "backup" then text = text .. " " .. L["You're a backup."] end
        end
    elseif state == "leader" then
        text = format(L["Your planned group starts now: %s."], name)
    elseif state == "accepted" or state == "retime" then
        text = format(L["A planned group you're in starts now: %s."], name)
    elseif state == "backup" then
        text = format(L["A planned group starts now: %s. You're a backup: the leader may invite you."], name)
    else
        text = format(L["A planned group starts now: %s. The leader hasn't answered your sign-up."], name)
    end
    ns.Print(text .. tail)
    ns.Sound("invite")
    if stage ~= "start" or real or ns.demo then return end
    if state ~= "leader" and state ~= "accepted" and state ~= "retime" then return end
    if InCombatLockdown() then
        Planned.heldPopups[rec.id] = true
        return
    end
    Planned.ShowStartPopup(rec.id)
end

-- Two players started the same planned group (took the lead at the same moment, or a message
-- lost): the one whose group comes second is asked once to remove theirs. First = started by the
-- planned group's leader or co-leader, else listed first (then the name, so both sides agree).
Planned.clashAsked = {}
function Planned.CheckPlanClash()
    local G = ns.Groups
    local mine = G:GetMine()
    if ns.demo or not mine or not mine.plan or Planned.clashAsked[mine.id] then return end
    local rec = ns.Schedule:Get(mine.plan)
    local d = rec and rec.cur and rec.cur.d
    local function Rank(l)
        local k = ns.NameKey(l.leader)
        local planned = d and (k == ns.NameKey(d.leader) or (d.co and k == ns.NameKey(d.co)))
        return planned and 0 or 1, l.created or 0, k or ""
    end
    local function Before(a, b)
        local a1, a2, a3 = Rank(a)
        local b1, b2, b3 = Rank(b)
        if a1 ~= b1 then return a1 < b1 end
        if a2 ~= b2 then return a2 < b2 end
        return a3 < b3
    end
    for _, l in ipairs(G:GetListings()) do
        if l.plan == mine.plan and l.id ~= mine.id and Before(l, mine) then
            Planned.clashAsked[mine.id] = true
            local theirs = l.id
            ns.ConfirmDialog({ kind = "plannedClash",
                text = format(L["%s also started this planned group: %s. Remove your group and join theirs?"],
                    l.leader, G:Title(l)),
                buttons = {
                    { text = L["Remove mine"], onClick = function()
                        G:Delist()
                        UI:ShowGroup(theirs)
                    end },
                    { text = L["Keep both"] },
                } })
            return
        end
    end
end

-- What changed in my planned groups (Schedule:OnNotice): a chat line each as it comes; what
-- changed while I was offline, gathered in a small window in the middle of the screen
-- (movable, the place kept), shown once after login, only when there's something.

function Planned.RolesText(roles)
    local parts = {}
    for _, role in ipairs(roles or {}) do parts[#parts + 1] = ns.RoleLabel(role) end
    return table.concat(parts, ", ")
end

function Planned.NoticeText(e, rec)
    local name = e.name and NameText(e.name) or ""
    local when = e.date and ns.Clock.When(e.date) or ""
    local k = e.kind
    if k == "signup" then return format(L["%s signed up (%s)."], name, Planned.RolesText(e.roles)) end
    if k == "withdrew" then return format(e.accepted and L["%s withdrew: a place is free."] or L["%s withdrew."], name) end
    if k == "out" then return format(L["%s can't come on %s."], name, when) end
    if k == "late" then return format(L["%s will be late on %s."], name, when) end
    if k == "confirmed" then return format(L["%s is still coming at the new time."], name) end
    if k == "accepted" then return e.role and format(L["You're going, as %s."], ns.RoleLabel(e.role)) or L["You're going."] end
    if k == "backup" then return L["You're a backup: the leader may invite you if a place is free."] end
    if k == "declined" then return L["The leader declined your sign-up."] end
    if k == "role" then return format(L["Your role is now %s."], ns.RoleLabel(e.role)) end
    if k == "retime" then
        if rec and ns.Schedule:IsMine(rec) then return format(L["New day or time: %s."], when) end
        return format(L["New day or time: %s. Still coming? Say so on its row."], when)
    end
    if k == "cancelled" then return "|cffff4040" .. L["Cancelled."] .. "|r" end
    if k == "dateoff" then return format(L["%s is called off."], when) end
    if k == "co" then return L["You're the co-leader: you can start it, change it and answer sign-ups while the leader is away."] end
    return nil
end

function Planned.NoticeGroup(e, rec)
    if rec and rec.cur then return Planned.PlannedName(rec) end
    return ns.Groups:Title({ dungeon = e.dungeon, title = e.title })
end


function Planned.ShowNoticeSummary(list)
    if InCombatLockdown() then
        Planned.heldNotices = Planned.heldNotices or {}
        for _, e in ipairs(list) do Planned.heldNotices[#Planned.heldNotices + 1] = e end
        return
    end
    local f = Planned.noticeFrame
    if not f then
        f = CreateFrame("Frame", "LaTaverneNotices", UIParent, "BackdropTemplate")
        f:SetSize(460, 200)
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local point, _, relPoint, x, y = self:GetPoint()
            ns.db.noticePos = { point, relPoint, x, y }
        end)
        f:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 6, right = 6, top = 6, bottom = 6 },
        })
        tinsert(UISpecialFrames, "LaTaverneNotices")
        local title = NewLabel(f, L["Planned groups: while you were away"], "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 18, -16)
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -4, -4)
        f.text = NewLabel(f, "", "GameFontHighlight")
        f.text:SetPoint("TOPLEFT", 18, -44)
        f.text:SetWidth(424)
        f.text:SetJustifyH("LEFT")
        f.text:SetSpacing(3)
        f.ok = NewButton(f, L["OK"], 100)
        f.ok:SetPoint("BOTTOMRIGHT", -16, 14)
        f.ok:SetScript("OnClick", function() f:Hide() end)
        f.open = NewButton(f, L["Open La Taverne"], 160)
        f.open:SetPoint("RIGHT", f.ok, "LEFT", -6, 0)
        f.open:SetScript("OnClick", function()
            f:Hide()
            if f.firstId then UI:OpenPlanned(f.firstId) else UI:Open() end
        end)
        Planned.noticeFrame = f
    end
    f:ClearAllPoints()
    local pos = ns.db.noticePos
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", 0, 120) end
    -- One part per group: its name, then a line per change.
    local order, byId = {}, {}
    for _, e in ipairs(list) do
        if not byId[e.id] then
            byId[e.id] = {}
            order[#order + 1] = e.id
        end
        table.insert(byId[e.id], e)
    end
    local lines, shown, MAX = {}, 0, 16
    f.firstId = order[1]
    for _, id in ipairs(order) do
        local rec = ns.Schedule:Get(id)
        local items = byId[id]
        if shown < MAX then
            local whenText = rec and rec.cur and not rec.cur.d.cancelled and ("  |cff9fdfff" .. ns.Clock.When(ns.Schedule:When(rec)) .. "|r") or ""
            lines[#lines + 1] = "|cffffd100" .. Planned.NoticeGroup(items[1], rec) .. "|r" .. whenText
            shown = shown + 1
        end
        for _, e in ipairs(items) do
            local text = Planned.NoticeText(e, rec)
            if text and shown < MAX then
                lines[#lines + 1] = "   \194\183 " .. text
                shown = shown + 1
            end
        end
    end
    local total = 0
    for _, id in ipairs(order) do total = total + 1 + #byId[id] end
    if total > shown then lines[#lines + 1] = "|cff808080" .. format(L["And %d more: see them in La Taverne."], total - shown) .. "|r" end
    f.text:SetText(table.concat(lines, "\n"))
    f:SetHeight(math.max(120, (f.text:GetStringHeight() or 0) + 96))
    f:Show()
end

function Planned.OnPlannedNotice(list, offline)
    -- (demo mode: chat lines only, no window in the screenshots)
    if offline and not ns.demo then
        Planned.ShowNoticeSummary(list)
        return
    end
    for _, e in ipairs(list) do
        local rec = ns.Schedule:Get(e.id)
        local text = Planned.NoticeText(e, rec)
        if text then
            local link = (rec and rec.cur and not rec.cur.d.cancelled) and (" " .. Planned.PlannedLink(e.id)) or ""
            ns.Print("|cffffd100" .. Planned.NoticeGroup(e, rec) .. ":|r " .. text .. link)
        end
    end
end

-- A normal group posted shortly before a planned one I'm in: a reminder, never a block.
function Planned.PlannedSoonNote()
    local now = GetServerTime()
    for _, rec in ipairs(ns.Schedule:List()) do
        local d = rec.cur.d
        local state = ns.Schedule:MyState(rec)
        local date = ns.Schedule:When(rec, now)
        if not d.cancelled and not ns.Schedule:IsOver(rec, now) and date > now and date - now <= 1800
            and (state == "leader" or state == "accepted" or state == "backup") and not ns.Schedule:IsOut(rec, date) then
            local minutes = math.ceil((date - now) / 60)
            ns.Print((state == "leader" and format(L["Your planned group starts in %d min: %s."], minutes, Planned.PlannedName(rec))
                or format(L["A planned group you signed up for starts in %d min: %s."], minutes, Planned.PlannedName(rec)))
                .. " " .. Planned.PlannedLink(rec.id))
        end
    end
end

-- My group tab: leader view -----------------------------------------------------------------

-- The backups of the planned group my live group was started from, not in it or invited yet.
function Planned.PlanBackups(mine)
    local rec = ns.Schedule:Get(mine.plan)
    local d = rec and rec.cur and rec.cur.d
    local out = {}
    for _, e in ipairs(d and d.roster or {}) do
        local key = ns.NameKey(e.n)
        if e.s == "backup" and not mine.members[key] and not mine.pending[key] then out[#out + 1] = e end
    end
    return out
end

local function MemberEntries(l)
    local leaderKey = ns.NameKey(l.leader)
    local out = {}
    for _, m in ipairs(ns.Groups:GetMembers(l)) do
        local entry = CopyTable(m)
        entry.statusText = m.key == leaderKey and (CROWN .. " " .. L["Leader"]) or L["In the group"]
        out[#out + 1] = entry
    end
    -- Invited and accepted players take a spot: they're listed with the members.
    for _, p in ipairs(ns.Groups:GetPending(l)) do
        if p.status ~= "request" then
            local entry = CopyTable(p)
            entry.pendingStatus = p.status
            out[#out + 1] = entry
        end
    end
    return out
end

local function Requests(l)
    local out = {}
    for _, p in ipairs(ns.Groups:GetPending(l)) do
        if p.status == "request" then out[#out + 1] = p end
    end
    return out
end

-- The member list is as tall as the group (up to 5 rows, it scrolls for a raid).
local function MemberRows(entries)
    return math.max(1, math.min(#entries, VISIBLE_MEMBERS))
end


local function BuildManageView(parent)
    local m = CreateFrame("Frame", nil, parent)
    m:SetAllPoints()

    -- Header: the group on the left, "See the other groups" (My group panel) and Remove group
    -- on the right.
    local delist = NewButton(m, L["Remove group"], 150)
    delist:SetPoint("TOPRIGHT", -2, -4)
    delist:SetScript("OnClick", function() ns.Groups:Delist() end)
    m.delist = delist
    -- A La Taverne line about the group for the players who run it (not guild chat), on demand,
    -- not in the group's first 5 minutes, then once every 5: bottom left (away from where Post group was, under the mouse right
    -- after posting).
    m.guildPost = NewButton(m, L["Announce in chat"], 180)
    m.guildPost:SetPoint("BOTTOMLEFT", 2, 2)
    m.guildPost:SetMotionScriptsWhileDisabled(true)
    m.guildPost:SetScript("OnClick", function() ns.Groups:PostInGuild() end)
    m.guildPost:SetScript("OnEnter", function(self)
        local mine = ns.Groups:GetMine()
        local lines = { L["Announce in chat"],
            L["A La Taverne message for the players who run it, in your guild and the allied guilds. Not in guild chat. Not in the group's first 5 minutes, then once every 5 minutes at most."] }
        local text = mine and ns.Groups:GuildPostText(mine)
        if text then lines[#lines + 1] = "|cffffffff" .. text .. "|r" end
        local ok, why = ns.Groups:CanPostInGuild()
        if not ok then lines[#lines + 1] = "|cffff4040" .. why .. "|r" end

        ShowTooltip(self, lines)
    end)
    m.guildPost:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Started from a planned group: its backups, invited by hand (a place free, someone missing).
    m.backups = NewButton(m, "", 150)
    m.backups:SetPoint("BOTTOMRIGHT", -2, 2)
    m.backups:SetScript("OnEnter", function(self)
        ShowTooltip(self, { self:GetText(), L["The planned group's backups: click to invite one, with the role you accepted them as."] })
    end)
    m.backups:SetScript("OnLeave", function() GameTooltip:Hide() end)
    m.backups:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        local mine = ns.Groups:GetMine()
        local list = mine and Planned.PlanBackups(mine) or {}
        ns.ContextMenu(self, function(_, root)
            root:CreateTitle(L["Invite a backup"])
            for _, e in ipairs(list) do
                local icons = {}
                for _, role in ipairs(e.roles or {}) do icons[#icons + 1] = ns.RoleIcon(role, 16) end
                root:CreateButton(NameText(e.n, e.c) .. "  " .. table.concat(icons, " "), function()
                    if not ns.Groups:InviteMember(e.n, e.c, e.l, e.r or (e.roles and e.roles[1])) then
                        ns.Print(L["The group is full."])
                    end
                end)
            end
        end)
    end)

    m.title = NewLabel(m, nil, "GameFontNormalLarge")
    m.titleHit = NewDungeonHover(m, m.title)
    m.title:SetPoint("TOPLEFT", 8, -8)
    m.title:SetPoint("RIGHT", delist, "LEFT", -10, 0) -- then left of "See the other groups"
    m.title:SetJustifyH("LEFT")
    m.title:SetWordWrap(false)

    -- State notice, under the title, only once the group has started: icon, what happened,
    -- what it means, and the action in the box itself.
    local banner = CreateFrame("Frame", nil, m, "BackdropTemplate")
    banner:SetPoint("TOPLEFT", 2, -36)
    banner:SetPoint("RIGHT", m, "RIGHT", -2, 0)
    banner:SetHeight(58)
    BoxBackdrop(banner)
    banner.icon = banner:CreateTexture(nil, "ARTWORK")
    banner.icon:SetSize(26, 26)
    banner.icon:SetPoint("LEFT", 12, 0)
    banner.action = NewButton(banner, "", 210, 24)
    banner.action:SetPoint("RIGHT", -10, 0)
    banner.title = NewLabel(banner, "", "GameFontNormal")
    banner.title:SetPoint("TOPLEFT", 48, -9)
    banner.text = NewLabel(banner, "", "GameFontHighlightSmall")
    banner.text:SetPoint("TOPLEFT", banner.title, "BOTTOMLEFT", 0, -4)
    banner.text:SetPoint("RIGHT", banner.action, "LEFT", -12, 0)
    banner.text:SetJustifyH("LEFT")
    banner.text:SetWordWrap(true)
    if banner.text.SetMaxLines then banner.text:SetMaxLines(2) end
    m.banner = banner

    -- kind: "left" (someone left a started group), "looking" (looking for a replacement),
    -- "complete" (started, everyone's there), nil (not started: no notice).
    local BANNERS = {
        left = { icon = "Interface\\DialogFrame\\UI-Dialog-Icon-AlertNew", border = { 1, 0.55, 0 }, bg = { 1, 0.5, 0, 0.10 },
            title = "Someone left the group",
            text = "Look for a replacement: the group shows as in progress, open to requests. Say in the note where you're at.",
            action = "Find a replacement", onClick = function() ns.Groups:Reopen() end },
        looking = { icon = "Interface\\Icons\\INV_Misc_Spyglass_02", border = { 1, 0.82, 0 }, bg = { 1, 0.82, 0, 0.06 },
            title = "Looking for a replacement",
            text = "Your group shows as in progress, open to requests. Say in the note where you're at.",
            action = "Stop looking", onClick = function() ns.Groups:StopReopen() end },
        complete = { icon = "Interface\\RaidFrame\\ReadyCheck-Ready", border = { 0.5, 0.5, 0.5 }, bg = { 1, 1, 1, 0.03 },
            title = "Group complete",
            text = "It shows as in progress and takes no more requests." },
    }
    function m:SetBanner(kind)
        local b = kind and BANNERS[kind]
        banner:SetShown(b ~= nil)
        if not b then return end
        banner.icon:SetTexture(b.icon)
        if banner.SetBackdrop then
            banner:SetBackdropBorderColor(b.border[1], b.border[2], b.border[3], 1)
            banner:SetBackdropColor(b.bg[1], b.bg[2], b.bg[3], b.bg[4])
        end
        banner.title:SetText(L[b.title])
        banner.text:SetText(L[b.text])
        banner.action:SetShown(b.action ~= nil)
        if b.action then
            banner.action:SetText(L[b.action])
            banner.action:SetScript("OnClick", b.onClick)
        end
    end

    -- Bottom line: errors (red, a few seconds), or "Group posted" right after posting (green).
    m.message = NewLabel(m, nil, "GameFontHighlightSmall")
    m.message:SetPoint("LEFT", m.guildPost, "RIGHT", 16, 0)
    m.message:SetPoint("RIGHT", m, "RIGHT", -8, 0)
    m.message:SetJustifyH("LEFT")
    local function ShowError(text)
        m.errorText, m.errorAt = text, GetTime()
        C_Timer.After(6.1, function() if m:IsShown() then UI:Refresh() end end)
        UI:Refresh()
    end

    -- Looking for: the role mix, changed right away with the arrows.
    m.mixRow = NewMixRow(m, function(values)
        local mine = ns.Groups:GetMine()
        if not mine then return end
        values = values or CopyTable(ns.Groups.DEFAULT_COMPOSITION[ns.Groups:GetSize(mine)])
        local ok, err = ns.Groups:SetComposition(values)
        if not ok and err then ShowError(err) end
    end)

    -- Note, a few lines, editable. Saving shows: a Save button (under the "Note" label) while
    -- there are unsaved changes, then "Note saved" for a moment. Leaving the field still saves;
    -- Escape puts the saved note back.
    local noteLabel = NewLabel(m, L["Note"])
    local noteArea = NewTextArea(m, 460, 52, ns.Groups.NOTE_MAX)
    m.note = noteArea.edit

    local saveNote = NewButton(m, L["Save"], 110, 22)
    saveNote:SetPoint("TOPLEFT", noteLabel, "BOTTOMLEFT", -2, -8)
    saveNote:Hide()
    local savedText = NewLabel(m, "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff40ff40" .. L["Note saved"] .. "|r", "GameFontHighlightSmall")
    savedText:SetPoint("LEFT", saveNote, "LEFT", 2, 0)
    savedText:Hide()
    local savedAt = 0

    local function SavedNote()
        local mine = ns.Groups:GetMine()
        return mine and mine.note or ""
    end
    local function Typed() return strtrim(m.note:GetText() or "") end
    local function UpdateSave()
        local dirty = Typed() ~= SavedNote()
        saveNote:SetShown(dirty)
        if dirty then savedText:Hide() end
    end
    local function SaveNote()
        if Typed() == SavedNote() then return end
        ns.Groups:SetNote(Typed())
        saveNote:Hide()
        savedText:Show()
        savedAt = GetTime()
        local stamp = savedAt
        C_Timer.After(3, function() if savedAt == stamp then savedText:Hide() end end)
    end

    m.note:SetScript("OnEditFocusLost", SaveNote)
    m.note:SetScript("OnEscapePressed", function(self)
        self:SetText(SavedNote())
        self:ClearFocus()
    end)
    saveNote:SetScript("OnClick", function()
        SaveNote()
        m.note:ClearFocus()
    end)
    -- (after SetScript: SetScript would drop the hooks)
    m.note:HookScript("OnTextChanged", UpdateSave)
    SetPlaceholder(m.note, L["Example: chain runs, quests welcome"])

    -- Options, changed right away
    local function SaveOptions()
        ns.Groups:SetOptions(m.newbies:GetChecked(), m.discord:GetChecked(), m.discordChannel:GetText())
    end
    m.newbies = NewCheckbox(m, ns.NewbieIcon(16) .. " " .. L["New players welcome"], SaveOptions)
    m.discord = NewCheckbox(m, ns.DiscordIcon(16) .. " " .. L["Discord required"], SaveOptions)
    PlaceAfterLabel(m.discord, m.newbies, 28)
    m.discordChannel = NewInput(m, 180, 40)
    PlaceAfterLabel(m.discordChannel, m.discord, 14)
    m.discordChannel:SetScript("OnEditFocusLost", SaveOptions)
    m.discordChannel:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    SetPlaceholder(m.discordChannel, L["Channel name"])

    -- Members (with invited and accepted players): mirror of the real party, role editable by
    -- the leader. Inviting someone sits on the header row, like in the create form.
    m.membersHeader = NewLabel(m, nil, "GameFontNormal")
    m.nameInput = NewNameInput(m, 240, function(picked)
        local member = ns.Groups:FindPlayer(picked.name)
        if not member then
            ShowError(format(ns.Alliance:IsActive() and L["%s is not in the guild or the Guild Alliance."]
                or L["%s is not in the guild."], picked.name))
        elseif not ns.Groups:InviteMember(member.name, member.class, member.level) then
            ShowError(format(L["Can't invite %s: already listed, or the group is full."], member.name))
        end
    end)
    m.nameInput:SetPoint("RIGHT", m, "RIGHT", -24, 0)
    m.nameInput:SetPoint("BOTTOM", m.membersHeader, "BOTTOM", 0, -4)
    SetPlaceholder(m.nameInput, L["Invite a guild member..."])

    m.members = NewScrollList(m, MEMBER_ROW, MemberRowInitializer(
        function() return true end,
        function(member, role) ns.Groups:SetMemberRole(member.key, role) end,
        function() return true end))

    -- Requests: players asking to join, waiting for my answer.
    -- Under them, while the group looks for players: the available players who'd fit it, each
    -- with Invite (the Players page's rows), so the leader doesn't have to go looking.
    m.requestsHeader = NewLabel(m, L["Requests"], "GameFontNormal")
    m.box = NewScrollList(m, function(d)
        if d.status then return (d.status == "request" and d.note) and 54 or 40 end -- a request (its note: one more line)
        if d.kind == "message" then return 24 end
        if d.kind == "toggle" then return 40 end
        return 38                                 -- an available player
    end, function(row, d)
        if not row.parts then
            row.parts = true
            row.pendingPart = CreateFrame("Frame", nil, row)
            row.pendingPart:SetAllPoints()
            row.playerPart = CreateFrame("Frame", nil, row)
            row.playerPart:SetAllPoints()
        end
        local pending = d.status ~= nil
        row.pendingPart:SetShown(pending)
        row.playerPart:SetShown(not pending)
        if pending then InitPendingRow(row.pendingPart, d) else InitPlayerRow(row.playerPart, d) end
    end)
    m.showAvailable = true

    -- Everything under the title moves down when there's a state notice to show, and the
    -- requests follow the member list, which is as tall as the group.
    function m:Place(withHint, rows)
        if self.placed == withHint and self.placedRows == rows then return end
        self.placed, self.placedRows = withHint, rows
        local y = withHint and -100 or -38
        self.mixRow:ClearAllPoints()
        self.mixRow:SetPoint("TOPLEFT", 0, y)
        self.mixRow:SetPoint("RIGHT", self, "RIGHT", -8, 0)
        y = y - 40
        noteLabel:ClearAllPoints()
        noteLabel:SetPoint("TOPLEFT", 8, y - 6)
        noteArea:ClearAllPoints()
        noteArea:SetPoint("TOPLEFT", COL, y)
        noteArea:SetPoint("RIGHT", self, "RIGHT", -24, 0)
        self.newbies:ClearAllPoints()
        self.newbies:SetPoint("TOPLEFT", COL - 4, y - 56)
        self.membersHeader:ClearAllPoints()
        self.membersHeader:SetPoint("TOPLEFT", 8, y - 96)
        local listTop = y - 116
        self.members:ClearAllPoints()
        self.members:SetPoint("TOPLEFT", 0, listTop)
        self.members:SetPoint("RIGHT", self, "RIGHT", -20, 0)
        self.members:SetHeight(MEMBER_ROW * rows)
        local after = listTop - MEMBER_ROW * rows
        self.requestsHeader:ClearAllPoints()
        self.requestsHeader:SetPoint("TOPLEFT", 8, after - 14)
        self.box:ClearAllPoints()
        self.box:SetPoint("TOPLEFT", 0, after - 34)
        self.box:SetPoint("BOTTOMRIGHT", -20, 30) -- clear of "Announce in chat" below
    end

    function m:Refresh(mine)
        self.title:SetText(DungeonTitle(mine))
        self.titleHit.dungeon = mine.dungeon
        self.titleHit.listing = mine
        self.titleHit:Fit()
        if not self.note:HasFocus() then self.note:SetText(mine.note or "") end
        self.newbies:SetChecked(mine.newbies == true)
        self.discord:SetChecked(mine.discord == true)
        self.discordChannel:SetShown(mine.discord == true)
        if not self.discordChannel:HasFocus() then self.discordChannel:SetText(mine.discordChannel or "") end

        local state = ns.Groups:GetState(mine)
        local kind
        if mine.started and not mine.reopened and not ns.Groups:IsComplete(mine) then
            kind = "left"
        elseif state == "midrun" then
            kind = "looking"
        elseif state == "running" then
            kind = "complete"
        end
        self:SetBanner(kind)
        local size = ns.Groups:GetSize(mine)
        self.mixRow:SetMix(ns.Groups:GetComposition(mine), size, ns.Groups:MissingRoles(mine))

        local entries = MemberEntries(mine)
        self:Place(kind ~= nil, MemberRows(entries))
        self.membersHeader:SetText(format(L["Members (%d/%d)"], #entries, size))
        SetListData(self.members, entries)

        local full = ns.Groups:CountTaken(mine) >= size
        self.nameInput:SetShown(not full)
        local backups = mine.plan and Planned.PlanBackups(mine) or {}
        self.backups:SetShown(#backups > 0)
        self.backups:SetText(format(L["Backups (%d)"], #backups))
        self.message:SetPoint("RIGHT", #backups > 0 and self.backups or self, #backups > 0 and "LEFT" or "RIGHT", -8, 0)
        self.guildPost:SetEnabled(ns.Groups:CanPostInGuild())
        -- Greyed for a while (the group's first 5 minutes, or since the last announce): back on
        -- by itself.
        local wait = ns.Groups:GuildPostWait()
        if wait > 0 and not self.announceTimer then
            self.announceTimer = true
            C_Timer.After(wait + 0.2, function() self.announceTimer = nil UI:Refresh() end)
        end

        -- Bottom line: not leading (stays), a recent error, or "posted" right after posting.
        if not ns.Groups:IsLeading() then
            self.message:SetText("|cffff4040" .. L["You're not the party leader: La Taverne can't invite. Get the lead back, or remove your group."] .. "|r")
        elseif self.errorText and GetTime() - self.errorAt < 6 then
            self.message:SetText("|cffff4040" .. self.errorText .. "|r")
        elseif UI.justPosted and GetTime() - UI.justPosted < 8 then
            self.message:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff40ff40" .. L["Group posted: the guild sees it in Groups."] .. "|r")
            if not self.postedTimer then
                self.postedTimer = true
                C_Timer.After(8.1, function() self.postedTimer = nil UI:Refresh() end)
            end
        else
            self.message:SetText("")
        end

        local requests = Requests(mine)
        self.requestsHeader:SetText(#requests > 0 and format(L["Requests (%d)"], #requests) or L["Requests"])
        local list = {}
        for _, p in ipairs(requests) do list[#list + 1] = p end
        if #requests == 0 then
            list[1] = { kind = "message", text = L["No requests yet. Guild members can see your group now."] }
        end
        -- Available players who fit, not already in the group, invited or asking.
        if ns.Groups:IsOpen(mine) then
            local fitting = {}
            for _, e in ipairs(ns.Players:GetOnline()) do
                if e.tier == "available" and not mine.members[e.key] and not mine.pending[e.key]
                    and ns.Players:FitsGroup(e.avail, mine) then
                    e.kind = "player"
                    fitting[#fitting + 1] = e
                end
            end
            if #fitting > 0 then
                list[#list + 1] = { kind = "toggle", label = L["Available for this group (%d)"], count = #fitting,
                    open = self.showAvailable,
                    onClick = function() self.showAvailable = not self.showAvailable UI:Refresh() end }
                if self.showAvailable then
                    for _, e in ipairs(fitting) do list[#list + 1] = e end
                end
            end
        end
        SetListData(self.box, list)
    end
    return m
end

-- My group tab: member view (someone else's group I'm in) -------------------------------------

local function BuildMemberView(parent)
    local v = CreateFrame("Frame", nil, parent)
    v:SetAllPoints()

    v.title = NewLabel(v, nil, "GameFontNormalLarge")
    v.titleHit = NewDungeonHover(v, v.title)
    v.title:SetPoint("TOPLEFT", 8, -8)
    v.title:SetPoint("RIGHT", v, "RIGHT", -8, 0)
    v.title:SetJustifyH("LEFT")
    v.title:SetWordWrap(false)
    v.leader = NewLabel(v)
    v.leader:SetPoint("TOPLEFT", v.title, "BOTTOMLEFT", 0, -6)
    v.note = NewLabel(v, nil, "GameFontDisable")
    v.note:SetPoint("TOPLEFT", v.leader, "BOTTOMLEFT", 0, -6)
    v.note:SetPoint("RIGHT", v, "RIGHT", -8, 0)
    v.note:SetJustifyH("LEFT")
    v.note:SetMaxLines(2)

    -- My role, the only thing a member changes. Follows the note, which takes 0 to 2 lines.
    v.roleDropdown = NewRoleDropdown(v, 160,
        function()
            local me = v.listing and v.listing.members[ns.NameKey(ns.FullName("player"))]
            return me and me.role
        end,
        function(role) if v.listing then ns.Groups:ChangeMyRole(v.listing.id, role) end end,
        MyClass)
    v.roleDropdown:SetPoint("TOP", v.note, "BOTTOM", 0, -12)
    v.roleDropdown:SetPoint("LEFT", v, "LEFT", COL, 0)
    NewLabel(v, L["My role"]):SetPoint("LEFT", v.roleDropdown, "LEFT", -(COL - 8), 0)
    NewLabel(v, L["You can change your role. The leader manages the rest of the group."], "GameFontDisableSmall")
        :SetPoint("LEFT", v.roleDropdown, "RIGHT", 12, 0)

    -- Members, with invited and accepted players. Requests are the leader's business: just
    -- how many, as a line.
    v.membersHeader = NewLabel(v, nil, "GameFontNormal")
    v.membersHeader:SetPoint("TOP", v.roleDropdown, "BOTTOM", 0, -16)
    v.membersHeader:SetPoint("LEFT", v, "LEFT", 8, 0)
    v.members = NewScrollList(v, MEMBER_ROW, MemberRowInitializer(function() return false end, function() end))
    v.members:SetPoint("TOP", v.membersHeader, "BOTTOM", 0, -8)
    v.members:SetPoint("LEFT", v, "LEFT", 0, 0)
    v.members:SetPoint("RIGHT", v, "RIGHT", -20, 0)
    v.requests = NewLabel(v, "", "GameFontDisable")
    v.requests:SetPoint("TOPLEFT", v.members, "BOTTOMLEFT", 8, -10)

    function v:Refresh(l)
        self.listing = l
        self.title:SetText(DungeonTitle(l) .. "  " .. FlagIcons(l))
        self.titleHit.dungeon = l.dungeon
        self.titleHit.listing = l
        self.titleHit:Fit()
        self.leader:SetText(NameText(l.leader, LeaderClass(l), l.tag) .. " " .. CROWN)

        self.note:SetText(l.note or "")
        RefreshDropdown(self.roleDropdown)
        local entries = MemberEntries(l)
        self.membersHeader:SetText(format(L["Members (%d/%d)"], #entries, ns.Groups:GetSize(l)) .. "   " .. MissingLine(l))
        self.members:SetHeight(MEMBER_ROW * math.max(1, math.min(#entries, 10)))
        SetListData(self.members, entries)
        local requests = #Requests(l)
        self.requests:SetText(requests > 0 and format(L["%d requests waiting for the leader"], requests) or "")
    end
    return v
end

local function BuildMyGroupPanel()
    local p = NewPanel()
    p.form = BuildCreateForm(p)
    p.manage = BuildManageView(p)
    p.member = BuildMemberView(p)

    -- In the header, top right: the other groups, and the invitations waiting there (leader:
    -- left of Remove group; member: in the corner). Browse has "My group" in that corner.
    p.others = NewButton(p, "", 180)
    p.others:SetScript("OnClick", function() UI:ShowPage("browse") end)
    p.others:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["See the other groups"],
            L["Open groups and invitations. Your group stays as it is."] })
    end)
    p.others:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.manage.title:SetPoint("RIGHT", p.others, "LEFT", -10, 0)
    p.member.title:SetPoint("RIGHT", p.others, "LEFT", -10, 0)

    function p:Refresh()
        local mine = ns.Groups:GetMine()
        -- (only look for a joined group when I don't lead one: "false" here would count as shown)
        local joined = (not mine) and ns.Groups:GetJoined() or nil
        -- Editing a planned group: the form, even while in a group.
        if UI.editPlanned then mine, joined = nil, nil end
        self.manage:SetShown(mine ~= nil)
        self.member:SetShown(joined ~= nil)
        self.form:SetShown(mine == nil and joined == nil)
        self.others:SetShown(mine ~= nil or joined ~= nil)
        self.others:ClearAllPoints()
        if mine then
            self.others:SetPoint("RIGHT", self.manage.delist, "LEFT", -6, 0)
        else
            self.others:SetPoint("TOPRIGHT", -2, -4)
        end
        local invites = #ns.Groups:GetInvitations()
        self.others:SetText(invites > 0
            and ("|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t " .. format(L["Invitations waiting (%d): see the groups"], invites))
            or L["See the other groups"])
        self.others:SetWidth(math.max(170, self.others:GetFontString():GetStringWidth() + 30))
        if mine then
            self.manage:Refresh(mine)
        elseif joined then
            self.member:Refresh(joined)
        else
            self.form:Refresh()
        end
    end
    return p
end

-- Players tab -----------------------------------------------------------------------------------
-- Who can I ask: my availability, the dungeons available players want, and the online guild
-- members: available players first, the others folded away, with Invite and Whisper.

-- The planned groups' popups and notices (Schedule.lua), and the clash check when my groups change.
-- Only while the group finder is on.
local GroupsPage = ns.NewModule("GroupsPage", "groupfinder")
function GroupsPage:OnEnable()
    ns.Groups:OnChange(function() Planned.CheckPlanClash() end)
    ns.Schedule:OnReminder(Planned.OnPlannedReminder)
    ns.Schedule:OnNotice(Planned.OnPlannedNotice)
    ns.On("PLAYER_REGEN_ENABLED", function()
        for id in pairs(Planned.heldPopups) do
            Planned.heldPopups[id] = nil
            Planned.ShowStartPopup(id)
        end
        if Planned.heldNotices then
            local list = Planned.heldNotices
            Planned.heldNotices = nil
            Planned.ShowNoticeSummary(list)
        end
    end)
end

-- Its side tab (UI.lua's window). Browse, My group and a planned group: one tab.
ns.RegisterTab({ key = "groups", label = "Groups", feature = "groupfinder", order = 10,
    -- Icons: the first file the client has (see SetFirstTexture). The dungeon finder's eye, like
    -- the game's own group finder.
    icon = {
        -- The eye of the queue button (first picture of its animation sheet, 8 x 4 eyes).
        { atlas = "groupfinder-eye-single" },
        { file = "Interface\\LFGFrame\\LFG-Eye", coords = { 0, 0.125, 0, 0.25 } },
        "Interface\\LFGFrame\\UI-LFG-PORTRAIT",
        "Interface\\Icons\\INV_Misc_GroupNeedMore",
    },
    -- Browse and My group are one page for the player: My group while in a group of the finder.
    pages = { "browse", "mygroup", "planned" },
    build = {
        browse = function() return BuildGroupsPanel() end,
        mygroup = function() return BuildMyGroupPanel() end,
        planned = function() return BuildPlannedPanel() end,
    },
    badge = function(page)
        if page == "browse" then return ns.Groups:CountNewInvitations() end
        if page == "mygroup" then return ns.Groups:CountRequests() end
        return 0
    end,
    active = function() return (ns.Groups:GetMine() or ns.Groups:GetJoined()) and true or false end,
    status = function()
        local G, lines = ns.Groups, {}
        local mine, joined = G:GetMine(), G:GetJoined()
        if mine then
            lines[#lines + 1] = { format(L["Your group: %s"], G:Title(mine)), 1, 1, 1 }
            local requests = G:CountRequests()
            if requests > 0 then lines[#lines + 1] = { format(L["%d requests"], requests), 0.1, 1, 0.1 } end
        elseif joined then
            lines[#lines + 1] = { format(L["In a group: %s"], G:Title(joined)), 1, 1, 1 }
        end
        local invitations = G:CountNewInvitations()
        if invitations > 0 then lines[#lines + 1] = { format(L["Invitations: %d"], invitations), 0.1, 1, 0.1 } end
        lines[#lines + 1] = { format(L["Open groups: %d"], G:CountOpen()), 0.8, 0.8, 0.8 }
        return lines
    end,
})

-- Its first-time tutorial step (Tutorial.lua): creating a group.
ns.RegisterTutorialStep({ feature = "groupfinder", order = 10, id = "create", section = "groups", title = L["Create a group"],
    text = L["Dungeon, raid or battleground, right now or planned for later."],
    target = function(UI)
        local p = UI:Panel("browse")
        if p and p.create and p.create:IsVisible() then return p.create, "below" end
        -- (in a group of the finder: My group is shown, no Create button)
        return UI:SideTab("groups"), "left"
    end })
-- The one that matters most: barely used, and powerful. On its page, at its button.

-- The group finder's part of the minimap button (Minimap.lua): menu, tooltip, dot and glow.
ns.RegisterMinimap({ feature = "groupfinder", order = 10,
    menu = function(root, kit)
        local available = ns.Players:IsActive()
        local inGroup = ns.Groups:GetMine() or ns.Groups:GetJoined()
        if inGroup then
            -- Doing something already: only that.
            root:CreateButton(kit.On(L["My group"]), function() kit.OpenPage("mygroup") end)
        elseif available then
            root:CreateButton(L["Groups"], function() kit.OpenPage("browse") end)
            root:CreateButton(kit.On(L["Availability"]), function() kit.OpenPage("players") end)
        else
            -- Idle: the two ways to start, then the two lists.
            root:CreateButton(L["Create a group"], function() kit.OpenPage("mygroup") end)
            local avail = root:CreateButton(L["I'm available..."], function() UI.OpenAvailability() end)
            if ns.InParty() and avail.SetEnabled then
                avail:SetEnabled(false)
                if avail.SetTooltip then
                    avail:SetTooltip(function(tooltip)
                        GameTooltip_SetTitle(tooltip, L["I'm available..."])
                        GameTooltip_AddErrorLine(tooltip, L["You're in a party: post a group for your party instead."])
                    end)
                end
            end
            kit.Divider(root)
            root:CreateButton(L["Groups"], function() kit.OpenPage("browse") end)
            root:CreateButton(L["Availability"], function() kit.OpenPage("players") end)
        end
        kit.Divider(root)
        -- The Zone tab (ZonePage.lua): who's here, the zone calls; in green while my call is on.
        root:CreateButton(ns.Calls:Mine() and kit.On(L["Zone"]) or L["Zone"], function() ns.Calls:OpenPage() end)
        kit.Divider(root)
    end,
    tooltip = function(tooltip)
        local G = ns.Groups
        local mine = G:GetMine()
        local joined = not mine and G:GetJoined()
        if mine then
            local requests = G:CountRequests()
            tooltip:AddLine(format(L["Your group: %s"], G:Title(mine))
                .. (requests > 0 and (", " .. format(L["%d requests"], requests)) or ""), 1, 0.82, 0)
        elseif joined then
            tooltip:AddLine(format(L["In a group: %s"], G:Title(joined)), 1, 0.82, 0)
        end
        local P = ns.Players
        if P:IsActive() then
            local left = P:Remaining()
            tooltip:AddLine(left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], 0.1, 1, 0.1)
        end
        local invitations = G:CountNewInvitations()
        if invitations > 0 then
            tooltip:AddLine(format(L["Invitations: %d"], invitations), 0.1, 1, 0.1)
        end
        if ns.Guild:InGuild() then -- (no guild: no groups to hear)
            tooltip:AddLine(format(L["Open groups: %d"], G:CountOpen()), 1, 1, 1)
        end
    end,
    -- My group posted and not yet running or full, or my availability: others see it.
    on = function()
        local mine = ns.Groups:GetMine()
        if mine then
            local state = ns.Groups:GetState(mine)
            if state ~= "running" and state ~= "full" then return true end
        end
        return ns.Players:IsActive() and true or false
    end,
    glow = function() return ns.Groups:CountUnseen() end,
    listen = function(update)
        ns.Groups:OnChange(update)
        ns.Players:OnChange(update)
    end,
})
