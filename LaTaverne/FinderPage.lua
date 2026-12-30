local ADDON, ns = ...
ns.PerfMark("FinderPage")

-- The Group finder tab (plan 21): groups looking for players, players looking for a group and zone
-- calls, in one list with one band of filters. It replaced the Groups, Availability and Zone tabs;
-- its page key is still "browse" (the old group list's), so every link that opened that list (a
-- group's [View] link, the invitation card, the minimap menu) opens this one.
--   - Top: the title, then Create a group and I'm available (each opens its form, a page of its
--     own with Back; My group / My availability in green while on; plan 21 step 8), then the
--     three quick call buttons (step 7). What's mine is on them: green while on, the tooltip says
--     how long; my call's button shows its time left.
--   - The roles I can play and "new player" (what I offer when I ask to join), then the filters:
--     what (all, dungeons, raids, battlegrounds, activities, and one of them), needs my role, at
--     my level, in my zone (strict: only what names the zone I'm in).
--   - The list, top to bottom: invitations; Right now, here ("All" only: calls in my zone, players available
--     who named it); groups looking for players; players looking for a group; folded: planned
--     groups, in progress or full, calls elsewhere, my favorites online (those in my zone first),
--     the other players in my zone, by the place they share on the map ("All" only).
-- Each row is the one its old page had (GroupsKit.lua's group and player rows, ZonePage.lua's call
-- rows), with its own buttons. Nothing new on the wire: the same data, the same messages.

local UI = ns.UI
local L = ns.L
local K, G = ns.UIKit, ns.GroupKit

local FinderPage = {}
ns.FinderPage = FinderPage

local panel

-- Rows: one list, three kinds of rows. Each list row holds one frame per kind (made the first
-- time), only the right one shown: the rows of the old pages, unchanged.
local KINDS = {
    group = { init = G.InitBrowseRow, height = G.BrowseRowHeight },
    player = { init = G.InitPlayerRow, height = G.PlayerRowHeight },
    call = { init = function(row, e) ns.ZonePage.InitRow(row, e) end,
        height = function(e) return ns.ZonePage.RowHeight(e) end },
}

local function RowHeight(e)
    local kind = KINDS[e and e.board or "group"]
    return kind.height(e)
end

local function InitRow(row, e)
    row.parts = row.parts or {}
    for key, part in pairs(row.parts) do part:SetShown(key == e.board) end
    local part = row.parts[e.board]
    if not part then
        part = CreateFrame("Frame", nil, row)
        part:SetAllPoints()
        row.parts[e.board] = part
    end
    KINDS[e.board].init(part, e)
end

-- A separator (a title over a part of the list; onClick: it folds).
local function Separator(text, open, onClick)
    return { board = "group", separator = true, text = text, open = open, onClick = onClick }
end

-- A row's identity, to redraw the list in place when nothing moved (see Refresh).
local function Identity(e)
    if e.separator then return "s" .. e.text end
    if e.board == "group" then return "g" .. tostring(e.listing.id) .. (e.invite and "i" or "") end
    if e.board == "call" then return "c" .. tostring(e.key) .. (e.mine and "m" or "") end
    return "p" .. tostring(e.key)
end

-- A call as a row of ZonePage's: { name, key, class, level, tag, call, where }.
local function CallRow(c, where)
    local member = ns.Guild:GetMember(c.name)
    local p = ns.Presence:Get(c.name)
    -- (an ally: from what's known of them; else the map's dot)
    local looks = not member and ns.Vouch:Looks(c.name) or nil
    local _, _, _, dotClass = ns.AllyMap:Where(c.name)
    return { board = "call", name = c.name, key = c.key or ns.NameKey(c.name), tag = c.tag, call = c,
        class = (member and member.class) or (p and p.class) or (looks and looks.class) or dotClass,
        level = (member and member.level) or (p and p.level) or (looks and looks.level),
        where = where and ns.ZoneName(c.zone) or nil }
end

-- Does an available player pass the filters (what, and "in my zone": one of their zones is mine)?
local function PlayerPasses(a)
    local Gr, P = ns.Groups, ns.Players
    local kind = Gr:GetBrowseKind()
    if kind ~= "all" then
        local any = P.AnyOf(a)
        local sub = Gr:GetSubFilter()
        local ok = any and any[kind]
        if not ok then
            for key in pairs(a.dungeons or {}) do
                if Gr.KindOf(key) == kind and (not sub or key == sub) then ok = true break end
            end
        end
        if not ok then return false end
    end
    if Gr:ZoneFilterOn() and not FinderPage.NamesMyZone(a) then return false end
    return true
end

-- An available player named the zone I'm in for their activities.
function FinderPage.NamesMyZone(a)
    for id in pairs(a.zones or {}) do
        if ns.Groups.IsMyZone(id) then return true end
    end
    return false
end

-- The players in that zone, by the place they share on the map (nobody else: the guild roster's
-- zones aren't used, so not sharing keeps out of the list), and what tells that list from another.
local function PlayersNear(zone)
    if not zone then return {}, "" end
    local near, keys = ns.AllyMap:InZone(zone), {}
    for i, e in ipairs(near) do keys[i] = e.key end
    table.sort(keys)
    return near, zone .. ":" .. table.concat(keys, ",")
end

-- One of them as a player's row.
local function NearRow(e)
    local member = ns.Guild:GetMember(e.name)
    local looks = not member and ns.Vouch:Looks(e.name) or nil
    return { board = "player", kind = "player", tier = "near", key = e.key, name = e.name, tag = e.tag,
        class = (member and member.class) or e.c or (looks and looks.class),
        level = (member and member.level) or e.l or (looks and looks.level) }
end

-- Create a group and I'm available, the top bar's two buttons: what each is, for its tooltip.
local CHOICES = {
    group = { title = L["Create a group"],
      text = L["A dungeon, a raid, a battleground or an activity, now or planned for later. Players ask to join, you choose who comes."] },
    avail = { title = L["I'm available"],
      text = L["No group yet? Say what you'd do (dungeons, raids, battlegrounds, activities, and where) and for how long: leaders see you and invite you."] },
}

-- How a choice stands now: state ("on", "off", "no"), the line under it, what a click does.
local function ChoiceState(key)
    local Gr, P = ns.Groups, ns.Players
    if key == "group" then
        local l = Gr:GetMine() or Gr:GetJoined()
        if l then
            return "on", format(Gr:GetMine() and L["Your group: %s"] or L["In a group: %s"], Gr:Title(l)),
                function() UI:ShowPage("mygroup") end
        end
        return "off", nil, function() UI:ShowPage("mygroup") end
    elseif key == "avail" then
        if P:IsActive() then
            local left = P:Remaining()
            return "on", left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], function() UI.OpenAvailability() end
        end
        if Gr:GetMine() or Gr:GetJoined() then
            return "no", L["You're in a group already: no need to be available."], nil
        end
        if ns.InParty() then
            -- A party that wants more: one click to the create form, Quests where I am (the
            -- usual case: two questing together), all of it can be changed there.
            return "party", L["You're in a party: click to post a group for your party instead (Quests, here)."], function()
                UI.presetDungeon = "QUEST"
                local zone = ns.MyZone()
                UI.presetZone = zone and ns.Zones[zone] and zone or nil
                UI:ShowPage("mygroup")
            end
        end
        return "off", nil, function() UI.OpenAvailability() end
    end
end

-- A quick call's round button (the minimap's look, as the map's buttons): a click makes the call
-- at once with its length (Calls:QuickLength), on my own call it stops it; a right-click picks
-- another length (and calls). Greyed with why when a call can't be made now (Calls:QuickBlocked):
-- the tooltip says it. Lit green while it's my call.
local QUICK_SIZE = 31
function FinderPage.NewQuickButton(parent, k)
    local C = ns.Calls
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(QUICK_SIZE, QUICK_SIZE)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.background = b:CreateTexture(nil, "BACKGROUND")
    b.background:SetSize(24, 24)
    b.background:SetPoint("CENTER")
    b.background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(k.icon)
    local mask = b:CreateMaskTexture()
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b.icon)
    b.icon:AddMaskTexture(mask)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetSize(50, 50)
    b.border:SetPoint("TOPLEFT")
    b.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    b:SetMotionScriptsWhileDisabled(true) -- (greyed: its tooltip says why)
    b.kind = k.key
    -- While it's my call: the time gone darkens the icon, a round sweep (as a spell's cooldown),
    -- and a small badge under the button says the time left.
    b.sweep = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.sweep:SetSize(18, 18)
    b.sweep:SetPoint("CENTER")
    if b.sweep.SetSwipeTexture then b.sweep:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    if b.sweep.SetHideCountdownNumbers then b.sweep:SetHideCountdownNumbers(true) end
    if b.sweep.SetDrawEdge then b.sweep:SetDrawEdge(false) end
    b.sweep.noCooldownCount = true -- (OmniCC and the like: no numbers of their own over it)
    b.sweep:SetReverse(true)
    b.sweep:Hide()
    b.badge = CreateFrame("Frame", nil, b, "BackdropTemplate")
    b.badge:SetHeight(14)
    b.badge:SetPoint("BOTTOM", b, "BOTTOM", 0, 0) -- (on the ring's bottom: nothing under the button covered)
    b.badge:SetFrameLevel(b:GetFrameLevel() + 5)
    K.BoxBackdrop(b.badge, { 0, 0, 0, 0.85 }, { 0.2, 1, 0.2, 0.9 })
    b.badge.text = K.NewLabel(b.badge, "", "GameFontHighlightSmall")
    b.badge.text:SetPoint("CENTER", 0, 0)
    b.badge.text:SetTextColor(0.25, 1, 0.25)
    b.badge:Hide()
    b:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            ns.ContextMenu(self, function(_, root)
                root:CreateTitle(k.text)
                for _, seconds in ipairs(C.DURATIONS) do
                    root:CreateRadio(format(L["%d min"], seconds / 60), function() return C:QuickLength(k.key) == seconds end,
                        function() C:Quick(k.key, seconds) end)
                end
            end)
        else
            C:Quick(k.key)
        end
        if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION) end
    end)
    b:SetScript("OnEnter", function(self)
        local c = C:Mine()
        local why = C:QuickBlocked()
        -- (what it does, a blank line, its state; the clicks in grey, as in the other tooltips)
        local lines = { k.text, L["Players in this zone are told; your guild and the allied guilds see it on the map."], "", spaced = true }
        local GREY = "|cff999999"
        if c and c.kind == k.key then
            lines[#lines + 1] = "|cff20ff20" .. format(L["Your call, ends in %d min."],
                math.max(1, math.ceil((c.ends - GetServerTime()) / 60))) .. "|r"
            lines[#lines + 1] = ""
            lines[#lines + 1] = GREY .. L["Click: stop it."] .. "|r"
        elseif why then
            lines[#lines + 1] = "|cffff4040" .. why .. "|r"
        else
            lines[#lines + 1] = GREY .. format(L["Click: call now, for %d min."], C:QuickLength(k.key) / 60) .. "|r"
            lines[#lines + 1] = GREY .. L["Right-click: another length."] .. "|r"
        end
        K.ShowTooltip(self, lines)
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function b:Update()
        local c = C:Mine()
        local mine = c ~= nil and c.kind == self.kind
        -- (my own call stays clickable, to stop it, even during the wait)
        local usable = mine or C:QuickBlocked() == nil
        self:SetEnabled(usable)
        self.icon:SetDesaturated(not usable)
        self:SetAlpha(usable and 1 or 0.5)
        if mine then self.border:SetVertexColor(0.2, 1, 0.2) else self.border:SetVertexColor(1, 1, 1) end
        if mine then self:LockHighlight() else self:UnlockHighlight() end
        -- My call: the sweep (started again only when the call changes) and the time left.
        if mine then
            local now, server = GetTime(), GetServerTime()
            local id = c.id .. ":" .. c.ends
            if self.sweepFor ~= id then
                self.sweepFor = id
                self.sweep:SetCooldown(now - (server - c.start), c.ends - c.start)
                self.sweep:Show()
            end
            local left = math.max(0, c.ends - server)
            self.badge.text:SetText(left >= 60 and format(L["%d min"], math.ceil(left / 60)) or format(L["%d s"], left))
            self.badge:SetWidth(math.max(30, self.badge.text:GetStringWidth() + 10))
            self.badge:Show()
        else
            self.sweepFor = nil
            if self.sweep.Clear then self.sweep:Clear() else self.sweep:SetCooldown(0, 0) end
            self.sweep:Hide()
            self.badge:Hide()
        end
    end
    return b
end

local function BuildFinderPanel()
    local Gr = ns.Groups
    local p = K.NewPanel()
    panel = p
    p.header = K.NewPageTitle(p, L["Group finder"], { L["Group finder"],
        L["Groups looking for players, players looking for a group, and zone calls: your guild's and the allied guilds'."],
        L["Create a group, or say you're available: the buttons at the top."],
        L["The round buttons: a quick call where you are (help, under attack, campfire)."] })
    p.hidden = K.NewLabel(p, nil, "GameFontDisableSmall")
    p.hidden:SetPoint("LEFT", p.header.info or p.header, "RIGHT", 10, 0)
    -- Quick calls (Calls.lua): a round button each, top right; Create a group and I'm available
    -- left of them (RefreshPost: their text and state).
    p.quick = {}
    for i = #ns.Calls.QUICK, 1, -1 do
        local b = FinderPage.NewQuickButton(p, ns.Calls.QUICK[i])
        if i == #ns.Calls.QUICK then b:SetPoint("TOPRIGHT", -2, -1) else b:SetPoint("RIGHT", p.quick[i + 1], "LEFT", -4, 0) end
        p.quick[i] = b
    end
    p.post = {}
    for i, key in ipairs({ "group", "avail" }) do
        local b = K.NewButton(p, CHOICES[key].title, 140, 22)
        b.key = key
        b:SetMotionScriptsWhileDisabled(true) -- (greyed: its tooltip says why)
        b:SetScript("OnClick", function(self) if self.go then self.go() end end)
        b:SetScript("OnEnter", function(self)
            local lines = { self.title, CHOICES[self.key].text }
            if self.line then lines[#lines + 1] = self.line end
            K.ShowTooltip(self, lines)
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        p.post[i] = b
    end
    p.post[2]:SetPoint("RIGHT", p.quick[1], "LEFT", -10, 0)
    p.post[1]:SetPoint("RIGHT", p.post[2], "LEFT", -6, 0)

    -- What I offer, like the game's group finder: every role I can play (the leader picks one
    -- when accepting), and whether I'm a new player. Saved per character.
    -- (right under the title: my group, my availability and my call show on the top bar's
    -- buttons, green while on)
    local bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
    bar:SetPoint("TOPLEFT", 0, -36)
    bar:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    bar:SetHeight(40)
    if bar.SetBackdrop then
        bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8" })
        bar:SetBackdropColor(1, 1, 1, 0.04)
    end
    p.bar = bar
    K.NewLabel(bar, L["I can play:"]):SetPoint("LEFT", 10, 0)
    p.roleButtons = {}
    for i, role in ipairs(Gr.ROLES) do
        local button = G.NewRoleButton(bar, role, 30, function()
            local mine = Gr:GetMyRoles()
            Gr:SetMyRole(role, not mine[role])
        end)
        button:SetPoint("LEFT", 110 + (i - 1) * 46, 1)
        p.roleButtons[role] = button
    end
    p.newbie = K.NewCheckbox(bar, ns.NewbieIcon(16) .. " " .. L["I'm a new player"], function(self)
        Gr:SetNewPlayer(self:GetChecked())
    end)
    p.newbie:SetPoint("LEFT", 264, 0)
    K.WithTooltip(p.newbie, { L["I'm a new player"], L["Leaders see it with your request."] })

    -- Around the quick calls, and around the roles: what the tutorial frames (no mouse).
    local function Around(first, last, left, bottom)
        local span = CreateFrame("Frame", nil, p)
        span:SetPoint("TOPLEFT", first, "TOPLEFT", -left, 0)
        span:SetPoint("BOTTOMRIGHT", last, "BOTTOMRIGHT", 0, -bottom)
        return span
    end
    p.quickAll = Around(p.quick[1], p.quick[#p.quick], 0, 0)
    p.rolesAll = Around(p.roleButtons[Gr.ROLES[1]], p.roleButtons[Gr.ROLES[#Gr.ROLES]], 6, 6) -- (their boxes stick out)

    -- Filters, on two lines. 1: what (all / dungeons / raids / battlegrounds / activities) and
    -- one of them. 2: the checkboxes, and Reset (with how many filters are on).
    local fp = CreateFrame("Frame", nil, p, "BackdropTemplate")
    fp:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    fp:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    fp:SetHeight(64)
    K.BoxBackdrop(fp, { 1, 0.82, 0, 0.12 }, { 1, 0.82, 0, 0.8 })
    p.filterPanel = fp

    fp.kind = G.NewSwitch(fp, nil, {
        { text = L["All"], value = "all" },
        { text = L["Dungeons"], value = "dungeons" },
        { text = L["Raids"], value = "raids" },
        { text = L["Battlegrounds"], value = "battlegrounds" },
        { text = L["Activities"], value = "activities", tip = L["Groups that aren't dungeons, raids or battlegrounds: quests, world bosses, farming, world PvP..."] },
    }, function() return Gr:GetBrowseKind() end, function(kind) Gr:SetBrowseKind(kind) end)
    fp.kind:SetPoint("TOPLEFT", 8, -7)

    local ALL_TEXT = { raids = L["All raids"], battlegrounds = L["All battlegrounds"] }
    local function AllText() return ALL_TEXT[Gr:GetBrowseKind()] or L["All dungeons"] end
    fp.dungeons = G.NewDungeonPicker(fp, 280, function()
        local sub = Gr:GetSubFilter()
        return sub and ns.DungeonName(sub) or AllText()
    end, {
        withTest = true, noActivities = true,
        only = function(d) return Gr.KindOf(d.key) == Gr:GetBrowseKind() end,
        isSelected = function(key) return Gr:GetSubFilter() == key end,
        selected = function() return Gr:GetSubFilter() end,
        onPick = function(key) Gr:SetSubFilter(key) end,
        clearText = L["All dungeons"],
        onClear = function() Gr:SetSubFilter(nil) end,
    })
    fp.dungeons:SetPoint("LEFT", fp.kind, "RIGHT", 16, 0)
    fp.types = ns.NewDropdown(fp)
    fp.types.large = true
    fp.types:SetWidth(280)
    fp.types:SetPoint("LEFT", fp.kind, "RIGHT", 16, 0)
    fp.types:SetupMenu(function(_, root)
        root:CreateRadio(L["All types"], function() return Gr:GetSubFilter() == nil end, function() Gr:SetSubFilter(nil) end)
        for _, a in ipairs(ns.Activities) do
            root:CreateRadio(ns.ActivityIcon(a.key, 18) .. " " .. ns.ActivityName(a.key),
                function() return Gr:GetSubFilter() == a.key end, function() Gr:SetSubFilter(a.key) end)
        end
    end)

    local function FilterCheck(text, tip, get, set)
        local cb = K.NewCheckbox(fp, text, function(self) set(self:GetChecked()) end)
        cb:SetScript("OnEnter", function(self) K.ShowTooltip(self, { text, tip }) end)
        cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
        cb.get = get
        return cb
    end
    fp.role = FilterCheck(L["Needs one of my roles"], L["Groups that need a role I can play"],
        function() return Gr:GetFilters().role == true end, function(on) Gr:SetFilter("role", on) end)
    fp.role:SetPoint("BOTTOMLEFT", 6, 5)
    fp.level = FilterCheck(L["At my level"], L["Dungeons, and activities in a zone, at my level (a few levels either way). Raids: level 60 only. Battlegrounds: from their first level. An activity without a zone is always shown."],
        function() return Gr:GetFilters().level == true end, function(on) Gr:SetFilter("level", on) end)
    K.PlaceAfterLabel(fp.level, fp.role, 20)
    fp.zone = FilterCheck(L["In my zone"], L["Only what's in the zone you're in: activities and calls there, players available there. Dungeons, raids, battlegrounds and anything without a zone are hidden."],
        function() return Gr:GetFilters().zone == true end, function(on) Gr:SetFilter("zone", on) end)
    K.PlaceAfterLabel(fp.zone, fp.level, 20)
    fp.zone:SetMotionScriptsWhileDisabled(true)

    local reset = K.NewButton(fp, L["Reset"], 120, 22)
    -- (the boxes' row's right end)
    reset:SetPoint("BOTTOMRIGHT", -8, 6)
    reset:SetScript("OnClick", function() Gr:ClearFilters() end)
    K.WithTooltip(reset, { L["Reset"], L["Shows everything again: all, no dungeon or type chosen, every box unticked. Your roles and New player stay."] })
    fp.reset = reset

    function fp:Refresh()
        self.kind:Update()
        local kind = Gr:GetBrowseKind()
        local list = kind ~= "all" and kind ~= "activities"
        self.dungeons:SetShown(list)
        self.types:SetShown(kind == "activities")
        if list then
            self.dungeons.opts.clearText = AllText()
            self.dungeons:Update()
        end
        if kind == "activities" then self.types:GenerateMenu() end
        for _, cb in ipairs({ self.role, self.level, self.zone }) do cb:SetChecked(cb.get()) end
        -- (in an instance: no zone to match; greyed, the tooltip says so)
        local zone = ns.MyZone()
        self.zone:SetEnabled(zone ~= nil)
        if zone == nil then
            self.zone:SetScript("OnEnter", function(b) K.ShowTooltip(b, { L["In my zone"], "|cffff8080" .. L["Not in a zone"] .. "|r" }) end)
        else
            self.zone:SetScript("OnEnter", function(b) K.ShowTooltip(b, { L["In my zone"],
                L["Only what's in the zone you're in: activities and calls there, players available there. Dungeons, raids, battlegrounds and anything without a zone are hidden."] }) end)
        end
        local n = Gr:CountFilters()
        self.reset:SetText(n > 0 and format(L["Reset (%d)"], n) or L["Reset"])
        self.reset:SetAlpha(n > 0 and 1 or 0.5)
    end

    p.empty = K.NewLabel(p, L["Nothing here right now."], "GameFontDisable")
    p.empty:SetPoint("TOP", fp, "BOTTOM", 0, -60)
    p.emptyHint = K.NewLabel(p, L["Create a group or say you're available: the whole guild sees it here."], "GameFontDisableSmall")
    p.emptyHint:SetPoint("TOP", p.empty, "BOTTOM", 0, -6)
    p.box = K.NewScrollList(p, RowHeight, InitRow)
    p.box:SetPoint("TOPLEFT", fp, "BOTTOMLEFT", 0, -4)
    p.box:SetPoint("BOTTOMRIGHT", -20, 0)

    -- "(3 hidden)": a click resets the filters, like Reset.
    local hiddenHit = CreateFrame("Button", nil, p)
    hiddenHit:SetAllPoints(p.hidden)
    hiddenHit:SetScript("OnClick", function() Gr:ClearFilters() end)
    K.WithTooltip(hiddenHit, { L["Hidden by the filters"], L["Click: reset the filters."] })
    p.hiddenHit = hiddenHit

    -- Folded parts opened this session ("Calls elsewhere", "Available, but not
    -- for your group"); planned and in progress keep their saved choice (ns.db).
    p.unfolded = {}
    local function Fold(key, text, n, entries, list)
        local open = p.unfolded[key] == true
        list[#list + 1] = Separator(format(text, n), open, function()
            p.unfolded[key] = not open or nil
            p:Refresh()
        end)
        if open then
            for _, e in ipairs(entries) do list[#list + 1] = e end
        end
    end

    -- Create a group and I'm available: how each stands (ChoiceState, as the minimap menu's
    -- words): on, in green (My group, My availability: its page); can't be used, greyed with why;
    -- in a party, I'm available posts a group for the party (its tooltip says so).
    function p:RefreshPost()
        for _, b in ipairs(self.post) do
            local state, line, go = ChoiceState(b.key)
            local on = state == "on"
            local title = b.key == "group" and (on and L["My group"] or L["Create a group"])
                or (on and L["My availability"] or L["I'm available"])
            b.title, b.go = title, go
            b:SetText(on and ("|cff20ff20" .. title .. "|r") or title)
            b:SetEnabled(go ~= nil)
            b.line = (state == "no" and ("|cffff6060" .. line .. "|r")) or (state == "party" and ("|cffffd100" .. line .. "|r"))
                or (on and line and ("|cff20ff20" .. line .. "|r")) or nil
            local fs = b:GetFontString()
            b:SetWidth(math.max(110, (fs and fs:GetStringWidth() or 100) + 28))
        end
    end

    -- The quick call buttons: usable or not, mine lit (again every 2 s: the wait counts down).
    function p:RefreshQuick()
        for _, b in ipairs(self.quick) do b:Update() end
        -- (a tooltip open on one: its text follows)
        local owner = GameTooltip:GetOwner()
        for _, b in ipairs(self.quick) do
            if owner == b and b:IsMouseOver() then b:GetScript("OnEnter")(b) end
        end
    end

    -- The list, built from the groups, the planned groups, the available players and the calls.
    function p:Build()
        local P, C = ns.Players, ns.Calls
        local kind = Gr:GetBrowseKind()
        local zoneOn = Gr:ZoneFilterOn()
        local zone = ns.MyZone()
        local inside = IsInInstance and IsInInstance()
        local focus = UI.focusGroup
        local filtered = 0
        local list = {}

        -- Groups (and planned groups), as on the old group list.
        local invitations, active, busy, planned, withMe, soon = Gr:GetInvitations(), {}, {}, {}, 0, {}
        do
            local invited = {}
            for _, l in ipairs(invitations) do invited[l.id] = true end
            local later, laterBusy = {}, {}
            for _, l in ipairs(Gr:GetListings()) do
                local state = Gr:GetState(l)
                local mineOrIn = Gr:IsMine(l) or Gr:IsInvolved(l)
                local entry = { board = "group", listing = l }
                if invited[l.id] then
                    -- (on top)
                elseif not Gr:PassesFilters(l) and not (focus and focus.id == l.id) then
                    filtered = filtered + 1
                elseif mineOrIn then
                    -- (mine, or one I'm in: on top of the groups, open or not, when the filters let it)
                    active[#active + 1] = entry
                elseif state ~= "running" and state ~= "full" then
                    -- (activities after dungeons)
                    if Gr:IsActivity(l) then later[#later + 1] = entry else active[#active + 1] = entry end
                else
                    entry.dim = true
                    if Gr:IsActivity(l) then laterBusy[#laterBusy + 1] = entry else busy[#busy + 1] = entry end
                end
            end
            for _, e in ipairs(later) do active[#active + 1] = e end
            for _, e in ipairs(laterBusy) do busy[#busy + 1] = e end
            -- Planned: mine and the ones I signed up for first, then by start time. Cancelled
            -- ones only when I'm in them, for 30 min after I first see them cancelled.
            local others = {}
            local nowTime = GetServerTime()
            for _, rec in ipairs(ns.Schedule:List()) do
                local l = ns.Schedule:AsListing(rec)
                local entry = { board = "group", listing = l, planned = rec, dim = l.cancelled }
                if ns.Schedule:IsOver(rec, nowTime) or Gr:ForPlan(rec.id) then
                    -- (started: in the open groups now; long past its time: over)
                elseif ns.Schedule:MyState(rec) then
                    if not (l.cancelled and not ns.Schedule:CancelShown(rec, nowTime)) then
                        planned[#planned + 1] = entry
                        withMe = withMe + 1
                    end
                elseif l.cancelled then
                    -- (nothing to do with it)
                elseif not Gr:PassesFilters(l) and not (focus and focus.id == l.id) then
                    filtered = filtered + 1
                else
                    others[#others + 1] = entry
                end
            end
            for _, e in ipairs(others) do planned[#planned + 1] = e end
            -- (one listed starts within the hour: the fold opens, see below)
            for _, e in ipairs(planned) do
                local when = not e.listing.cancelled and ns.Schedule:When(e.planned, nowTime)
                if when and when - nowTime <= 3600 then soon[e.planned.id .. ":" .. when] = true end
            end
        end

        -- Players: available ones (here: named my zone), the others online. Calls: in my zone,
        -- elsewhere. Right now, here and the calls: on "All" only, the page's overview; with a
        -- kind chosen, the players available here are in the players' list like the others.
        local here, players = {}, {}
        local listed = {} -- name key -> the available player's entry (a quest partner call joins it)
        local favOnline = {}
        local Fav = ns.Favorites
        local near, nearSig = PlayersNear(not inside and zone or nil)
        self.nearSig = nearSig
        local isNear, favListed = {}, {}
        for _, e in ipairs(near) do isNear[e.key] = true end
        do
            for _, e in ipairs(P:GetOnline()) do
                e.kind, e.board, e.partnerCall = "player", "player", nil
                local fav = Fav.Is(e.name)
                if fav then
                    Fav.Seen(e.name, e.class, e.level, e.tag)
                    e.inZone = isNear[e.key]
                end
                -- (not available: only my favorites, the others are on the Alliance tab)
                if e.tier ~= "available" then
                    if kind == "all" and fav and (not zoneOn or e.inZone) then
                        favOnline[#favOnline + 1] = e
                        favListed[e.key] = true
                    end
                elseif not PlayerPasses(e.avail) then
                    filtered = filtered + 1
                elseif kind == "all" and zone and not inside and FinderPage.NamesMyZone(e.avail) then
                    here[#here + 1] = e
                    listed[ns.NameKey(e.name)] = e
                else
                    players[#players + 1] = e
                    listed[ns.NameKey(e.name)] = e
                end
            end
        end
        -- Me, available (not while paused in a dungeon: the others don't see me then), as the
        -- others see me, first of my part of the list, when the filters let me (as my group).
        do
            local a = not P:IsPaused() and P:MyEntry()
            if a and not PlayerPasses(a) then
                filtered = filtered + 1
            elseif a then
                local e = { kind = "player", board = "player", key = a.key, name = a.name, class = a.class,
                    level = a.level, tier = "available", avail = a, mine = true }
                if kind == "all" and zone and not inside and FinderPage.NamesMyZone(a) then
                    table.insert(here, 1, e)
                else
                    table.insert(players, 1, e)
                end
            end
        end
        -- Favorites first in the lists of available players.
        local function FavoritesFirst(list)
            local first, rest = {}, {}
            for _, e in ipairs(list) do
                if e.mine or Fav.Is(e.name) then first[#first + 1] = e else rest[#rest + 1] = e end -- (me: kept first)
            end
            for _, e in ipairs(rest) do first[#first + 1] = e end
            return first
        end
        local callsHere, callsElsewhere = {}, {}
        if kind == "all" then
            local myCall = C:MineEntry()
            if myCall and zone and not inside then
                local _, class = UnitClass("player")
                callsHere[#callsHere + 1] = { board = "call", name = ns.FullName("player") or UnitName("player"),
                    key = "me", class = class, level = UnitLevel("player"), call = myCall, mine = true }
            end
            for _, c in ipairs(C:All()) do
                local partner = c.kind == "PARTNER" and listed[ns.NameKey(c.name)]
                if partner then
                    -- Available and looking for a quest partner: one row, the player's, with
                    -- the call's icon (and in Right now, here when the call is in my zone).
                    partner.partnerCall = c
                    if zone and not inside and ns.Groups.IsMyZone(c.zone) and not FinderPage.NamesMyZone(partner.avail) then
                        for i, e in ipairs(players) do
                            if e == partner then table.remove(players, i) here[#here + 1] = e break end
                        end
                    end
                elseif not ns.IsMe(c.name) and not C.IsCopy(c) then
                    -- (a copy for 1.9.0 of an availability here the filters hide: hidden with it)
                    if zone and not inside and ns.Groups.IsMyZone(c.zone) then
                        callsHere[#callsHere + 1] = CallRow(c)
                    elseif not zoneOn then
                        callsElsewhere[#callsElsewhere + 1] = CallRow(c, true)
                    end
                end
            end
            table.sort(callsElsewhere, function(a, b) return (a.where or "") .. a.name < (b.where or "") .. b.name end)
        end

        -- Also in my zone: whoever isn't listed above, in my group or ignored. They asked for
        -- nothing: a name and Whisper. A favorite goes with the favorites, those in my zone first.
        local others = {}
        if kind == "all" and #near > 0 then
            local above = {}
            for key in pairs(listed) do above[key] = true end
            for _, e in ipairs(callsHere) do above[ns.NameKey(e.name)] = true end
            for _, groups in ipairs({ active, busy }) do
                for _, e in ipairs(groups) do above[ns.NameKey(e.listing.leader)] = true end
            end
            for _, l in ipairs(invitations) do above[ns.NameKey(l.leader)] = true end
            for _, e in ipairs(near) do
                if above[e.key] or favListed[e.key] or ns.IsMe(e.name) or ns.AllyMap.InMyGroup(e)
                    or ns.IsIgnored(e.name) or ns.Vouch:IsDenied(e.name) then
                    -- (not here)
                elseif Fav.Is(e.name) then
                    -- (without La Taverne: only the map knows they're online)
                    local row = NearRow(e)
                    row.tier, row.inZone = "none", true
                    favOnline[#favOnline + 1] = row
                else
                    others[#others + 1] = NearRow(e)
                end
            end
            table.sort(others, function(a, b) return a.name < b.name end)
            local first, rest = {}, {}
            for _, e in ipairs(favOnline) do
                if e.inZone then first[#first + 1] = e else rest[#rest + 1] = e end
            end
            for _, e in ipairs(rest) do first[#first + 1] = e end
            favOnline = first
        end

        -- 1. Invitations.
        if #invitations > 0 then
            list[#list + 1] = Separator(L["You're invited"])
            for _, l in ipairs(invitations) do list[#list + 1] = { board = "group", listing = l, invite = true } end
        end
        here, players = FavoritesFirst(here), FavoritesFirst(players)
        -- 2. Right now, here: calls in my zone, then players available there.
        if #callsHere + #here > 0 then
            list[#list + 1] = Separator(format(L["Right now in %s"], ns.ZoneName(zone) or "?"))
            for _, e in ipairs(callsHere) do list[#list + 1] = e end
            for _, e in ipairs(here) do list[#list + 1] = e end
        end
        -- 3. Groups looking for players.
        if #active > 0 then
            list[#list + 1] = Separator(format(L["Groups looking for players (%d)"], #active))
            for _, e in ipairs(active) do list[#list + 1] = e end
        end
        -- 4. Players looking for a group (those who fit my group: on My group too).
        if #players > 0 then
            list[#list + 1] = Separator(format(L["Players looking for a group (%d)"], #players))
            for _, e in ipairs(players) do list[#list + 1] = e end
        end
        -- 5. Folded: planned, in progress or full, calls elsewhere, others in my zone.
        if #planned > 0 then
            -- Open when opened (kept), when it holds the group to show, or while one starts
            -- within the hour (folding it by hand then wins, until another one is that close).
            local open = ns.db.showPlanned == true
            for _, e in ipairs(planned) do
                if focus and e.listing.id == focus.id then open = true end
            end
            for key in pairs(soon) do
                if not UI.plannedFolded[key] then open = true end
            end
            list[#list + 1] = Separator(format(L["Planned (%d)"], #planned)
                .. (withMe > 0 and ("  |cff20ff20" .. format(L["(%d with you)"], withMe) .. "|r") or ""), open, function()
                if open then
                    ns.db.showPlanned = nil
                    UI.focusGroup = nil
                    for key in pairs(soon) do UI.plannedFolded[key] = true end
                else
                    ns.db.showPlanned = true
                end
                UI:Refresh()
            end)
            if open then
                for _, e in ipairs(planned) do list[#list + 1] = e end
            end
        end
        if #busy > 0 then
            local open = ns.db.showBusy == true
            for _, e in ipairs(busy) do
                if focus and e.listing.id == focus.id then open = true end
            end
            list[#list + 1] = Separator(format(L["In progress or full (%d)"], #busy), open, function()
                if open then
                    ns.db.showBusy = nil
                    UI.focusGroup = nil -- (a [View] link kept it open)
                else
                    ns.db.showBusy = true
                end
                UI:Refresh()
            end)
            if open then
                for _, e in ipairs(busy) do list[#list + 1] = e end
            end
        end
        if #callsElsewhere > 0 then
            Fold("calls", L["Calls elsewhere (%d)"], #callsElsewhere, callsElsewhere, list)
        end
        -- Favorites online (not available): open unless folded this session. (Offline ones: none
        -- here, as no one else offline is.)
        if #favOnline > 0 then
            local open = not p.favFolded
            list[#list + 1] = Separator(format(L["Favorites online (%d)"], #favOnline), open, function()
                p.favFolded = open or nil
                p:Refresh()
            end)
            if open then
                for _, e in ipairs(favOnline) do list[#list + 1] = e end
            end
        end
        if #others > 0 then
            local open = ns.db.showNear == true
            list[#list + 1] = Separator(format(L["Also in your zone (%d)"], #others), open, function()
                ns.db.showNear = not open or nil
                p:Refresh()
            end)
            if open then
                for _, e in ipairs(others) do list[#list + 1] = e end
            end
        end
        self.callRows = #callsHere > 0 or (#callsElsewhere > 0 and p.unfolded.calls == true)
        self.callCount = #C:All() + (C:Mine() and 1 or 0)
        return list, filtered
    end

    function p:Refresh()
        ns.Presence:AskWho() -- who runs La Taverne (at most once a minute)
        self:RefreshPost()
        self:RefreshQuick()
        local myRoles = Gr:GetMyRoles()
        local class = K.MyClass()
        for role, button in pairs(self.roleButtons) do
            button:SetAllowed(ns.CanTakeRole(class, role))
            button:SetChecked(myRoles[role] == true)
        end
        self.newbie:SetChecked(Gr:IsNewPlayer())
        local list, filtered = self:Build()
        fp:Refresh()
        self.hidden:SetText(filtered > 0 and format(L["(%d hidden)"], filtered) or "")
        self.hiddenHit:SetShown(filtered > 0)
        self.empty:SetText(filtered > 0 and L["Nothing matches your filters."] or L["Nothing here right now."])
        self.empty:SetShown(#list == 0)
        self.emptyHint:SetShown(#list == 0 and filtered == 0)
        -- The same rows in the same order (each as high): redrawn in place. Set again every 2 s
        -- (the calls), the rows were rebuilt and a click between press and release was lost.
        local shown = self.shown
        local same = shown and #shown == #list and self.box.ForEachFrame
        if same then
            for i, e in ipairs(list) do
                local o = shown[i]
                if o.board ~= e.board or Identity(o) ~= Identity(e) or RowHeight(o) ~= RowHeight(e)
                    or (o.open or false) ~= (e.open or false) then
                    same = false
                    break
                end
            end
        end
        if same then
            for i, e in ipairs(list) do
                local o = shown[i]
                -- (e copied first: it can be o itself, an entry the Players list keeps)
                local copy = {}
                for field, value in pairs(e) do copy[field] = value end
                for field in pairs(o) do o[field] = nil end
                for field, value in pairs(copy) do o[field] = value end
            end
            self.box:ForEachFrame(function(row, data) InitRow(row, data) end)
        else
            self.shown = list
            K.SetListData(self.box, list)
        end
    end
    return p
end
ns.BuildFinderPanel = BuildFinderPanel

-- Calls (every 2 s and on each call heard, ZonePage.Refresh): the list, while it shows, when it
-- lists calls ("5 min ago" moves), their number changed (one came or went), or someone came into
-- my zone or left it. Otherwise the groups' and players' own changes refresh it (UI:Refresh).
function FinderPage.Refresh()
    if not (panel and panel:IsVisible()) then return end
    local n = #ns.Calls:All() + (ns.Calls:Mine() and 1 or 0)
    local _, nearSig = PlayersNear(ns.MyZone())
    if panel.callRows or n ~= panel.callCount or nearSig ~= panel.nearSig then panel:Refresh() else panel:RefreshQuick() end
end

-- Its side tab (UI.lua's window). The Group finder, My group, a planned group and the
-- availability form: one tab.
ns.RegisterTab({ key = "groups", label = "Group finder", feature = "groupfinder", order = 10,
    -- Icons: the first file the client has (see SetFirstTexture). The dungeon finder's eye, like
    -- the game's own group finder.
    icon = {
        -- The eye of the queue button (first picture of its animation sheet, 8 x 4 eyes).
        { atlas = "groupfinder-eye-single" },
        { file = "Interface\\LFGFrame\\LFG-Eye", coords = { 0, 0.125, 0, 0.25 } },
        "Interface\\LFGFrame\\UI-LFG-PORTRAIT",
        "Interface\\Icons\\INV_Misc_GroupNeedMore",
    },
    pages = { "browse", "mygroup", "planned", "players" },
    build = {
        browse = BuildFinderPanel,
        mygroup = function() return ns.BuildMyGroupPanel() end,
        planned = function() return ns.BuildPlannedPanel() end,
        players = function() return ns.BuildAvailabilityPage() end,
    },
    badge = function(page)
        if page == "browse" then return ns.Groups:CountNewInvitations() + ns.Players:CountFitting() end
        if page == "mygroup" then return ns.Groups:CountRequests() end
        return 0
    end,
    active = function()
        return (ns.Groups:GetMine() or ns.Groups:GetJoined() or ns.Players:IsActive() or ns.Calls:Mine()) and true or false
    end,
    status = function()
        local Gr, P, lines = ns.Groups, ns.Players, {}
        local mine, joined = Gr:GetMine(), Gr:GetJoined()
        if mine then
            lines[#lines + 1] = { format(L["Your group: %s"], Gr:Title(mine)), 1, 1, 1 }
            local requests = Gr:CountRequests()
            if requests > 0 then lines[#lines + 1] = { format(L["%d requests"], requests), 0.1, 1, 0.1 } end
        elseif joined then
            lines[#lines + 1] = { format(L["In a group: %s"], Gr:Title(joined)), 1, 1, 1 }
        end
        if P:IsActive() then
            local left = P:Remaining()
            lines[#lines + 1] = { left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], 1, 1, 1 }
        end
        if ns.Calls:Mine() then lines[#lines + 1] = { L["Your zone call is on"], 1, 1, 1 } end
        local invitations = Gr:CountNewInvitations()
        if invitations > 0 then lines[#lines + 1] = { format(L["Invitations: %d"], invitations), 0.1, 1, 0.1 } end
        local fitting = P:CountFitting()
        if fitting > 0 then lines[#lines + 1] = { format(L["Players who fit your group: %d"], fitting), 0.1, 1, 0.1 } end
        lines[#lines + 1] = { format(L["Open groups: %d"], Gr:CountOpen()), 0.8, 0.8, 0.8 }
        lines[#lines + 1] = { format(L["Available players: %d"], P:CountAvailable()), 0.8, 0.8, 0.8 }
        local zone = ns.MyZone()
        if zone then lines[#lines + 1] = { format(L["Calls in your zone: %d"], #ns.Calls:InZone(zone)), 0.8, 0.8, 0.8 } end
        return lines
    end,
})

-- Its first-time tutorial steps (Tutorial.lua), one thing each: the list, Create a group, I'm
-- available, the quick calls, the roles I can play. New ids (2.0.0), so players who saw the old
-- tabs' steps (create, available, zone call) see these. Each points at its place on the Group
-- finder, or at the side tab while it isn't shown.
local function FinderStep(order, id, title, text, frame, side)
    ns.RegisterTutorialStep({ feature = "groupfinder", order = order, id = id, section = "groups",
        title = title, text = text,
        target = function()
            local f = panel and frame(panel)
            if f and f:IsVisible() then return f, side or "below" end
            return UI:SideTab("groups"), "left"
        end })
end
FinderStep(10, "finder", L["Group finder"],
    L["Groups, available players and zone calls of your guild and the allied guilds, in one list. Hover a row for everything."],
    function(p) return p.box end, "above")
FinderStep(11, "finder-create", L["Create a group"],
    L["A dungeon, a raid, a battleground or an activity, now or planned for later: players ask to join, you choose."],
    function(p) return p.post and p.post[1] end)
FinderStep(12, "finder-avail", L["I'm available"],
    L["No group yet? Say what you'd like to do and for how long: leaders invite you."],
    function(p) return p.post and p.post[2] end)
FinderStep(13, "finder-calls", L["Quick call"],
    L["Help, under attack, campfire: one click tells the players of your zone, a second click stops it. Right-click: how long."],
    function(p) return p.quickAll end)
FinderStep(14, "finder-roles", L["Roles you can play"],
    L["Tick every role you can play: leaders see them when you ask to join."],
    function(p) return p.rolesAll end)

-- Its page of Options: a table of what La Taverne tells me about (a chat line, a card on screen, a
-- sound for each), then Quiet.
ns.RegisterOptions({ feature = "groupfinder", order = 10, build = function(S)
    S.Section(L["Group finder"])
    S.Title(L["Alerts"])
    -- The columns' middles; the first one is wide (a list).
    local LINE_X, LINE_W, CARD_X, SOUND_X = S.CONTROL_X + 88, 176, S.CONTROL_X + 202, S.CONTROL_X + 270
    local function Put(widget, x, rowY)
        widget:ClearAllPoints()
        widget:SetPoint("CENTER", S.c, "TOPLEFT", x, rowY - 12)
    end
    local rowY = S.Row()
    for text, x in pairs({ [L["Chat line"]] = LINE_X, [L["Popup"]] = CARD_X, [L["Sound"]] = SOUND_X }) do
        Put(S.Label(text, "GameFontNormalSmall"), x, rowY)
    end
    -- One event a row. Its boxes have no label of their own: their tooltip says the row and column.
    local name
    local function Row(text)
        name, rowY = text, S.Row()
        S.Label(text):SetPoint("LEFT", S.c, "TOPLEFT", 16, rowY - 12)
    end
    local function Tip(column, ...) return { name .. "  \194\183  " .. column, ... } end
    local function Box(x, tip, get, set)
        local cb = S.Check("", tip, get, set, rowY)
        cb:SetSize(26, 26)
        Put(cb, x, rowY)
        return cb
    end
    local function Text(x, text) Put(S.Label(text, "GameFontDisableSmall"), x, rowY) end

    -- New groups of every kind (dungeons, activities, leaders' announcements): a chat line for
    -- all of them, only those for my character, or none; the sound goes with it.
    Row(L["New groups"])
    local followed -- (the zone calls' sound)
    Put(S.Choice(rowY, LINE_W, {
            { text = L["All"], value = "all" },
            { text = L["For my character"], value = "fit" },
            { text = L["None"], value = "none" },
        }, function() return ns.Groups:AlertMode() end, function(mode) ns.db.alerts = mode end,
        Tip(L["Chat line"],
            L["A chat line when someone posts a group: dungeons, raids and activities (quests, world bosses, farming, PvP...), and when a leader announces theirs."],
            L["For my character: dungeons that need one of your roles and are at your level; activities in the zone you're in."])), LINE_X, rowY)
    Text(CARD_X, "-")
    Box(SOUND_X, Tip(L["Sound"], L["A sound with each of these chat lines."]), function() return ns.db.alertSound == true end, function(on)
        ns.db.alertSound = on or nil
        followed:SetChecked(on)
    end)
    Row(L["Calls in my zone"])
    Box(LINE_X, Tip(L["Chat line"],
        L["A chat line when a guild member or an ally calls for help in the zone you're in (hard quest, under attack, campfire), or is available for an activity there, with the new groups sound if it's on. They always show on the map."]),
        function() return ns.db.zoneCalls ~= false end, function(on) ns.db.zoneCalls = on end)
    Text(CARD_X, "-")
    followed = Box(SOUND_X, Tip(L["Sound"], L["Same setting as the new groups' sound."]),
        function() return ns.db.alertSound == true end, function() end)
    followed:SetMotionScriptsWhileDisabled(true)
    followed:SetEnabled(false)
    -- The cards on screen (InviteCard.lua).
    Row(L["Requests to join my group"])
    Text(LINE_X, L["always"])
    Box(CARD_X, Tip(L["Popup"],
        L["Who asks, their class, level and roles, and their note if they wrote one, with Accept, Decline and View (My group). Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."],
        L["Also when someone wants to join you from your zone call: that one shows in a fight too."]),
        function() return ns.db.requestCard ~= false end, function(on)
            ns.db.requestCard = on
            ns.CallJoin.Update()
            if ns.InviteCard then ns.InviteCard:Update() end
        end)
    Box(SOUND_X, Tip(L["Sound"], L["Also when a player accepts your invitation. The chat line is always there."]),
        function() return ns.db.requestSound ~= false end, function(on) ns.db.requestSound = on end)
    Row(L["Invitations to a group"])
    Text(LINE_X, L["always"])
    Box(CARD_X, Tip(L["Popup"],
        L["With the chat line's text and a View button that opens the group, like the line's [View]. Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."],
        L["Without a mouse: the key binding Show what's waiting does View (Key Bindings, AddOns)."]),
        function() return ns.db.inviteCard ~= false end, function(on)
            ns.db.inviteCard = on
            if ns.InviteCard then ns.InviteCard:Update() end
        end)
    Box(SOUND_X, Tip(L["Sound"],
        L["Heard even with sound effects turned down, and once more after 2 minutes if you haven't answered. With the game in the background, only if the game's Sound in Background is on."]),
        function() return ns.db.inviteSound ~= false end, function(on) ns.db.inviteSound = on end)

    S.Shift(-12)
    S.Check(L["Quiet in dungeons, raids and combat"], { L["Quiet in dungeons, raids and combat"],
        L["No new group alerts and no sounds there. Join requests and invitations still show in the chat."] },
        function() return ns.db.quiet == true end, function(on) ns.db.quiet = on or nil end)
    S.Note(L["No new group alerts and no sounds there. Join requests and invitations still show in the chat."])
end })
