local ADDON, ns = ...
ns.PerfMark("FinderPage")

-- The Group finder tab (plan 21): groups looking for players, players looking for a group and zone
-- calls, in one list with one band of filters. It replaced the Groups, Availability and Zone tabs;
-- its page key is still "browse" (the old group list's), so every link that opened that list (a
-- group's [View] link, the invitation card, the minimap menu) opens this one.
--   - Top: the title and "Looking for..." (post a group, I'm available, a zone call: the forms,
--     each a page of its own with Back); under it, my things on now (my group, my availability,
--     my call), each a button to its page.
--   - The roles I can play and "new player" (what I offer when I ask to join), then the filters:
--     what (all, dungeons, raids, battlegrounds, activities, and one of them), who (groups and
--     players, groups, players), needs my role, at my level, in my zone (strict: only what names
--     the zone I'm in), only players who fit my group (while I lead an open one).
--   - The list, top to bottom: invitations; Right now, here (calls in my zone, players available
--     who named it); groups looking for players; players looking for a group; folded: planned
--     groups, in progress or full, calls elsewhere, others online.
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

-- The "Looking for..." page: three big choices, each with its icon, a short line saying what it
-- is, and how it stands (on now, in green: opens it; can't be used now: greyed, with why). Each
-- opens its form (a page of its own, Back returns to the Group finder). One form for the three
-- may replace it later (plan 21, step 6).
local CHOICES = {
    { key = "group", icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", title = L["Post a group"],
      text = L["A dungeon, a raid, a battleground or an activity, now or planned for later. Players ask to join, you choose who comes."] },
    { key = "avail", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", title = L["I'm available"],
      text = L["No group yet? Say what you'd do (dungeons, raids, battlegrounds, activities, and where) and for how long: leaders see you and invite you."] },
    { key = "call", icon = "Interface\\Icons\\Ability_Warrior_BattleShout", title = L["Zone call"],
      text = L["A quick call where you are: help with a quest, under attack, a campfire, a quest partner. Players in this zone get a chat line; your guild and the allied guilds see it on the map."] },
}

-- How a choice stands now: state ("on", "off", "no"), the line under it, what a click does.
local function ChoiceState(key)
    local Gr, P, C = ns.Groups, ns.Players, ns.Calls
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
    else
        local c = C:Mine()
        if c then
            local k = C.Kind(c.kind)
            return "on", format(L["Your call: %s, ends in %d min."], k and k.text or "?",
                math.max(1, math.ceil((c.ends - GetServerTime()) / 60))), function() UI:ShowZone(true) end
        end
        local ok, why = C:CanCall()
        if not ok then return "no", why, nil end
        return "off", nil, function() UI:ShowZone(true) end
    end
end

local CARD_HEIGHT, CARD_GAP = 112, 12

local function BuildLookingForPanel()
    local p = K.NewPanel()
    K.NewPageTitle(p, L["Looking for..."])
    local back = K.NewButton(p, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() UI:ShowPage("browse") end)
    p.cards = {}
    for i, choice in ipairs(CHOICES) do
        local card = CreateFrame("Button", nil, p, "BackdropTemplate")
        card:SetPoint("TOPLEFT", 4, -48 - (i - 1) * (CARD_HEIGHT + CARD_GAP))
        card:SetPoint("RIGHT", p, "RIGHT", -4, 0)
        card:SetHeight(CARD_HEIGHT)
        K.BoxBackdrop(card, { 0, 0, 0, 0.55 }, { 0.6, 0.5, 0.25, 1 })
        card:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        card.icon = card:CreateTexture(nil, "ARTWORK")
        card.icon:SetSize(64, 64)
        card.icon:SetPoint("LEFT", 20, 0)
        card.icon:SetTexture(choice.icon)
        card.title = K.NewLabel(card, choice.title, "GameFontNormalLarge")
        card.title:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 18, -2)
        card.text = K.NewLabel(card, choice.text, "GameFontHighlight")
        card.text:SetPoint("TOPLEFT", card.title, "BOTTOMLEFT", 0, -8)
        card.text:SetPoint("RIGHT", card, "RIGHT", -20, 0)
        card.text:SetJustifyH("LEFT")
        card.text:SetWordWrap(true)
        card.state = K.NewLabel(card, "", "GameFontHighlightSmall")
        card.state:SetPoint("BOTTOMLEFT", card.icon, "BOTTOMRIGHT", 18, -6)
        card.state:SetPoint("RIGHT", card, "RIGHT", -20, 0)
        card.state:SetJustifyH("LEFT")
        card.state:SetWordWrap(false)
        card:SetScript("OnClick", function(self)
            if self.go then
                self.go()
                if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION) end
            end
        end)
        card.key = choice.key
        p.cards[i] = card
    end
    function p:Refresh()
        for _, card in ipairs(self.cards) do
            local state, line, go = ChoiceState(card.key)
            card.go = go
            card:SetEnabled(go ~= nil)
            card:SetAlpha(state == "no" and 0.55 or 1)
            card.icon:SetDesaturated(state == "no")
            if state == "on" then
                card.state:SetText("|cff20ff20" .. line .. "|r  |cffb0b0b0" .. L["(click: open it)"] .. "|r")
                card:SetBackdropBorderColor(0.13, 1, 0.13, 1)
            elseif state == "party" then
                card.state:SetText("|cffffd100" .. line .. "|r")
                card:SetBackdropBorderColor(1, 0.82, 0, 1)
            elseif state == "no" then
                card.state:SetText("|cffff6060" .. line .. "|r")
                card:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
            else
                card.state:SetText("")
                card:SetBackdropBorderColor(0.6, 0.5, 0.25, 1)
            end
        end
    end
    return p
end

local function BuildFinderPanel()
    local Gr = ns.Groups
    local p = K.NewPanel()
    panel = p
    p.header = K.NewPageTitle(p, L["Group finder"], { L["Group finder"],
        L["Groups looking for players, players looking for a group, and zone calls: your guild's and the allied guilds'."],
        L["Looking for...: post a group, say you're available, or call for help where you are."] })
    p.hidden = K.NewLabel(p, nil, "GameFontDisableSmall")
    p.hidden:SetPoint("LEFT", p.header.info or p.header, "RIGHT", 10, 0)
    p.looking = K.NewButton(p, L["Looking for..."], 170)
    p.looking:SetPoint("TOPRIGHT", -2, -4)
    p.looking:SetScript("OnClick", function() UI:ShowPage("lookingfor") end)
    K.WithTooltip(p.looking, { L["Looking for..."], L["Post a group, say you're available, or call for help where you are."] })

    -- My things on now: one green button each (my group, my availability, my call).
    p.me = CreateFrame("Frame", nil, p)
    p.me:SetPoint("TOPLEFT", 0, -36)
    p.me:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    p.me:SetHeight(26)
    p.me.buttons = {}
    for i = 1, 3 do
        local b = K.NewButton(p.me, "", 240, 22)
        if i == 1 then b:SetPoint("LEFT", 4, 0) else b:SetPoint("LEFT", p.me.buttons[i - 1], "RIGHT", 6, 0) end
        p.me.buttons[i] = b
    end

    -- What I offer, like the game's group finder: every role I can play (the leader picks one
    -- when accepting), and whether I'm a new player. Saved per character.
    local bar = CreateFrame("Frame", nil, p, "BackdropTemplate")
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

    -- Filters, on three lines. 1: what (all / dungeons / raids / battlegrounds / activities) and
    -- one of them. 2: who. 3: the checkboxes, and Reset (with how many filters are on).
    local fp = CreateFrame("Frame", nil, p, "BackdropTemplate")
    fp:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -2)
    fp:SetPoint("RIGHT", p, "RIGHT", -2, 0)
    fp:SetHeight(92)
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

    fp.who = G.NewSwitch(fp, nil, {
        { text = L["Groups and players"], value = "all" },
        { text = L["Groups"], value = "groups", tip = L["Only groups looking for players."] },
        { text = L["Players"], value = "players", tip = L["Only players looking for a group."] },
    }, function() return Gr:GetWho() end, function(who) Gr:SetWho(who) end)
    fp.who:SetPoint("TOPLEFT", 8, -36)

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
    -- While I lead an open group: available players who don't fit it fold away.
    fp.fit = FilterCheck(L["Only those who fit my group"], L["Available players who could fill a spot in your group: a role it misses, and a dungeon they want."],
        function() return ns.db.playersFitOnly ~= false end, function(on) ns.db.playersFitOnly = on UI:Refresh() end)
    K.PlaceAfterLabel(fp.fit, fp.zone, 20)

    local reset = K.NewButton(fp, L["Reset"], 120, 22)
    -- (on the Groups / Players row's right end: the boxes' row is full with a long language)
    reset:SetPoint("TOPRIGHT", -8, -37)
    reset:SetScript("OnClick", function() Gr:ClearFilters() end)
    K.WithTooltip(reset, { L["Reset"], L["Shows everything again: all, no dungeon or type chosen, every box unticked. Your roles and New player stay."] })
    fp.reset = reset

    function fp:Refresh(canFit)
        self.kind:Update()
        self.who:Update()
        local kind = Gr:GetBrowseKind()
        local list = kind ~= "all" and kind ~= "activities"
        self.dungeons:SetShown(list)
        self.types:SetShown(kind == "activities")
        if list then
            self.dungeons.opts.clearText = AllText()
            self.dungeons:Update()
        end
        if kind == "activities" then self.types:GenerateMenu() end
        for _, cb in ipairs({ self.role, self.level, self.zone, self.fit }) do cb:SetChecked(cb.get()) end
        -- (in an instance: no zone to match; greyed, the tooltip says so)
        local zone = ns.MyZone()
        self.zone:SetEnabled(zone ~= nil)
        if zone == nil then
            self.zone:SetScript("OnEnter", function(b) K.ShowTooltip(b, { L["In my zone"], "|cffff8080" .. L["Not in a zone"] .. "|r" }) end)
        else
            self.zone:SetScript("OnEnter", function(b) K.ShowTooltip(b, { L["In my zone"],
                L["Only what's in the zone you're in: activities and calls there, players available there. Dungeons, raids, battlegrounds and anything without a zone are hidden."] }) end)
        end
        self.fit:SetShown(canFit and Gr:GetWho() ~= "groups")
        local n = Gr:CountFilters()
        self.reset:SetText(n > 0 and format(L["Reset (%d)"], n) or L["Reset"])
        self.reset:SetAlpha(n > 0 and 1 or 0.5)
    end

    p.empty = K.NewLabel(p, L["Nothing here right now."], "GameFontDisable")
    p.empty:SetPoint("TOP", fp, "BOTTOM", 0, -60)
    p.emptyHint = K.NewLabel(p, L["Looking for...: post a group or say you're available, the whole guild sees it here."], "GameFontDisableSmall")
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

    -- Folded parts opened this session ("Calls elsewhere", "Others online", "Available, but not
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

    -- My things on now, each a green button to its page.
    function p:RefreshMe()
        local items = {}
        local mine, joined = Gr:GetMine(), Gr:GetJoined()
        if mine or joined then
            local l = mine or joined
            local state = Gr:GetState(l)
            local text = format(mine and L["Your group: %s"] or L["In a group: %s"], Gr:Title(l))
            if mine and (state == "running" or state == "full") then text = text .. "  |cffb0b0b0(" .. (state == "full" and L["Full"] or L["In progress"]) .. ")|r" end
            items[#items + 1] = { text = text, go = function() UI:ShowPage("mygroup") end }
        end
        local P = ns.Players
        if P:IsActive() then
            local left = P:Remaining()
            items[#items + 1] = { text = left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], go = function() UI.OpenAvailability() end }
        end
        local c = ns.Calls:Mine()
        if c then
            local k = ns.Calls.Kind(c.kind)
            items[#items + 1] = { text = format(L["Your call: %s, ends in %d min."], k and k.text or "?",
                math.max(1, math.ceil((c.ends - GetServerTime()) / 60))), go = function() UI:ShowZone(true) end }
        end
        for i, b in ipairs(self.me.buttons) do
            local item = items[i]
            b:SetShown(item ~= nil)
            if item then
                b:SetText("|cff20ff20" .. item.text .. "|r")
                b:SetWidth(math.min(250, (b:GetFontString() and b:GetFontString():GetStringWidth() or 200) + 24))
                b:SetScript("OnClick", item.go)
            end
        end
        self.me:SetShown(#items > 0)
        self.bar:ClearAllPoints()
        self.bar:SetPoint("TOPLEFT", 0, #items > 0 and -64 or -36)
        self.bar:SetPoint("RIGHT", self, "RIGHT", -2, 0)
    end

    -- The list, built from the groups, the planned groups, the available players and the calls.
    function p:Build()
        local P, C = ns.Players, ns.Calls
        local who = Gr:GetWho()
        local kind = Gr:GetBrowseKind()
        local zoneOn = Gr:ZoneFilterOn()
        local zone = ns.MyZone()
        local inside = IsInInstance and IsInInstance()
        local focus = UI.focusGroup
        local filtered = 0
        local list = {}

        -- Groups (and planned groups), as on the old group list.
        local invitations, active, busy, planned, withMe, soon = {}, {}, {}, {}, 0, {}
        if who ~= "players" then
            invitations = Gr:GetInvitations()
            local invited = {}
            for _, l in ipairs(invitations) do invited[l.id] = true end
            local later, laterBusy = {}, {}
            for _, l in ipairs(Gr:GetListings()) do
                local state = Gr:GetState(l)
                local mineOrIn = Gr:IsMine(l) or Gr:IsInvolved(l)
                local entry = { board = "group", listing = l }
                if invited[l.id] then
                    -- (on top)
                elseif mineOrIn then
                    active[#active + 1] = entry
                elseif not Gr:PassesFilters(l) and not (focus and focus.id == l.id) then
                    filtered = filtered + 1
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
        -- elsewhere (activities and all only: a call is no dungeon).
        local here, players, misfits, offline = {}, {}, {}, {}
        local listed = {} -- name key -> the available player's entry (a quest partner call joins it)
        local favOnline, favOffline, favSeen = {}, {}, {}
        local Fav = ns.Favorites
        local mine = Gr:GetMine()
        local canFit = mine ~= nil and Gr:IsOpen(mine)
        local fitOnly = canFit and ns.db.playersFitOnly ~= false
        if who ~= "groups" then
            for _, e in ipairs(P:GetOnline()) do
                e.kind, e.board, e.partnerCall = "player", "player", nil
                local fav = Fav.Is(e.name)
                if fav then
                    favSeen[ns.NameKey(e.name)] = true
                    Fav.Seen(e.name, e.class, e.level, e.tag)
                end
                if e.tier ~= "available" then
                    if kind == "all" and not zoneOn then
                        if fav then favOnline[#favOnline + 1] = e else offline[#offline + 1] = e end
                    end
                elseif not PlayerPasses(e.avail) then
                    filtered = filtered + 1
                elseif fitOnly and not P:FitsGroup(e.avail, mine) then
                    misfits[#misfits + 1] = e
                elseif zone and not inside and FinderPage.NamesMyZone(e.avail) then
                    here[#here + 1] = e
                    listed[ns.NameKey(e.name)] = e
                else
                    players[#players + 1] = e
                    listed[ns.NameKey(e.name)] = e
                end
            end
        end
        -- Favorites not online: from what was last seen of them.
        if who ~= "groups" and kind == "all" and not zoneOn then
            for _, rec in ipairs(Fav.All()) do
                local key = ns.NameKey(rec.name)
                if key and not favSeen[key] and not ns.IsMe(rec.name) then
                    favOffline[#favOffline + 1] = { kind = "player", board = "player", tier = "offline", key = key,
                        name = rec.name, class = rec.class, level = rec.level, tag = rec.tag, seen = rec.seen }
                end
            end
        end
        -- Favorites first in the lists of available players.
        local function FavoritesFirst(list)
            local first, rest = {}, {}
            for _, e in ipairs(list) do
                if Fav.Is(e.name) then first[#first + 1] = e else rest[#rest + 1] = e end
            end
            for _, e in ipairs(rest) do first[#first + 1] = e end
            return first
        end
        local callsHere, callsElsewhere = {}, {}
        if kind == "all" or kind == "activities" then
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
                elseif not ns.IsMe(c.name) then
                    if zone and not inside and ns.Groups.IsMyZone(c.zone) then
                        callsHere[#callsHere + 1] = CallRow(c)
                    elseif not zoneOn then
                        callsElsewhere[#callsElsewhere + 1] = CallRow(c, true)
                    end
                end
            end
            table.sort(callsElsewhere, function(a, b) return (a.where or "") .. a.name < (b.where or "") .. b.name end)
        end

        -- 1. Invitations.
        if #invitations > 0 then
            list[#list + 1] = Separator(L["You're invited"])
            for _, l in ipairs(invitations) do list[#list + 1] = { board = "group", listing = l, invite = true } end
        end
        here, players, misfits = FavoritesFirst(here), FavoritesFirst(players), FavoritesFirst(misfits)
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
        -- 4. Players looking for a group (those who don't fit my group: folded after them).
        if #players > 0 then
            list[#list + 1] = Separator(format(L["Players looking for a group (%d)"], #players))
            for _, e in ipairs(players) do list[#list + 1] = e end
        end
        if #misfits > 0 then
            Fold("misfits", L["Available, but not for your group (%d)"], #misfits, misfits, list)
        end
        -- 5. Folded: planned, in progress or full, calls elsewhere, others online.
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
        -- Favorites online (not available): open unless folded this session; offline: folded.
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
        if #offline > 0 then
            Fold("others", L["Others online (%d)"], #offline, offline, list)
        end
        if #favOffline > 0 then
            Fold("favOffline", L["Favorites offline (%d)"], #favOffline, favOffline, list)
        end
        self.callRows = #callsHere > 0 or (#callsElsewhere > 0 and p.unfolded.calls == true)
        self.callCount = #C:All() + (C:Mine() and 1 or 0)
        return list, filtered, canFit
    end

    function p:Refresh()
        ns.Presence:AskWho() -- who runs La Taverne (at most once a minute)
        self:RefreshMe()
        local myRoles = Gr:GetMyRoles()
        local class = K.MyClass()
        for role, button in pairs(self.roleButtons) do
            button:SetAllowed(ns.CanTakeRole(class, role))
            button:SetChecked(myRoles[role] == true)
        end
        self.newbie:SetChecked(Gr:IsNewPlayer())
        local list, filtered, canFit = self:Build()
        fp:Refresh(canFit)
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
-- lists calls ("5 min ago" moves) or their number changed (one came or went). Otherwise the
-- groups' and players' own changes refresh it (UI:Refresh).
function FinderPage.Refresh()
    if not (panel and panel:IsVisible()) then return end
    local n = #ns.Calls:All() + (ns.Calls:Mine() and 1 or 0)
    if panel.callRows or n ~= panel.callCount then panel:Refresh() end
end

-- Its side tab (UI.lua's window). The Group finder, My group, a planned group and the forms (I'm
-- available, zone call): one tab.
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
    pages = { "browse", "lookingfor", "mygroup", "planned", "players", "zone" },
    build = {
        browse = BuildFinderPanel,
        lookingfor = BuildLookingForPanel,
        mygroup = function() return ns.BuildMyGroupPanel() end,
        planned = function() return ns.BuildPlannedPanel() end,
        players = function() return ns.BuildAvailabilityPage() end,
        zone = function() return ns.BuildZonePanel() end,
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

-- Its first-time tutorial step (Tutorial.lua): a new id, so players who saw the old tabs' steps
-- (create, available, zone call) see this one.
ns.RegisterTutorialStep({ feature = "groupfinder", order = 10, id = "finder", section = "groups",
    title = L["Group finder"],
    text = L["Groups, available players and zone calls in one list. Looking for...: post a group, say you're available, or call for help where you are."],
    target = function()
        if panel and panel.looking and panel.looking:IsVisible() then return panel.looking, "below" end
        return UI:SideTab("groups"), "left"
    end })

-- Its section of Options (UI.lua's page): the zone call shortcut, then the alerts (chat lines,
-- cards, sounds) of the groups, activities and calls.
ns.RegisterOptions({ feature = "groupfinder", order = 10, build = function(S)
    S.Section(L["Group finder"])
    S.BindBox(L["Shortcut for a zone call"], "LATAVERNE_CALL")
    -- New groups: a chat line for all of them, only those that fit me, or none.
    local rowY = S.Row(L["Tell me about new groups"])
    local alerts = S.Choice(rowY, 220, {
            { text = L["All groups"], value = "all" },
            { text = L["Only groups that fit me"], value = "fit" },
            { text = L["None"], value = "none" },
        }, function() return ns.Groups:AlertMode() end, function(mode) ns.db.alerts = mode end,
        { L["Tell me about new groups"],
            L["A chat line when a guild member posts a group. Fit me: it needs one of the roles you ticked in the group list, and the dungeon is at your level."] })
    local sound = S.Check(L["With a sound"], nil, function() return ns.db.alertSound == true end,
        function(on) ns.db.alertSound = on or nil end, rowY)
    sound:ClearAllPoints()
    sound:SetPoint("LEFT", alerts, "RIGHT", 12, 0)
    -- Activities (quests, farming...): their own setting, the whole guild by default.
    rowY = S.Row(L["Tell me about new activities"])
    S.Choice(rowY, 220, {
            { text = L["All activities"], value = "all" },
            { text = L["Only in my zone"], value = "zone" },
            { text = L["None"], value = "none" },
        }, function() return ns.Groups:ActivityAlertMode() end, function(mode) ns.db.activityAlerts = mode end,
        { L["Tell me about new activities"],
            L["A chat line when someone posts a group that isn't a dungeon (quests, world bosses, farming, PvP...). My zone: only the activities in the zone you're in. Also for leaders' announcements."] })
    S.Check(L["Show group announcements from leaders"], { L["Show group announcements from leaders"],
        L["A chat line when a group leader clicks Announce in chat, with a link to the group. Not affected by the new groups setting above."] },
        function() return ns.db.showAnnounces ~= false end, function(on) ns.db.showAnnounces = on end)
    S.Check(L["Zone calls in my zone"], { L["Zone calls in my zone"],
        L["A chat line when a guild member or an ally calls for help in the zone you're in (hard quest, under attack, campfire, quest partner), with the new groups sound if it's on. The calls always show on the map."] },
        function() return ns.db.zoneCalls ~= false end, function(on) ns.db.zoneCalls = on end)
    S.Check(L["A sound when someone asks to join my group"], { L["A sound when someone asks to join my group"],
        L["Also when a player accepts your invitation. The chat line is always there."] },
        function() return ns.db.requestSound ~= false end, function(on) ns.db.requestSound = on end)
    -- The cards on screen (InviteCard.lua): a group invites me; someone asks to join mine.
    S.Check(L["A card on screen when a group invites me"], { L["A card on screen when a group invites me"],
        L["With the chat line's text and a View button that opens the group, like the line's [View]. Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."],
        L["Without a mouse: the key binding Show what's waiting does View (Key Bindings, AddOns)."] },
        function() return ns.db.inviteCard ~= false end, function(on)
            ns.db.inviteCard = on
            if ns.InviteCard then ns.InviteCard:Update() end
        end)
    S.Check(L["A card on screen when someone asks to join my group"], { L["A card on screen when someone asks to join my group"],
        L["Who asks, their class, level and roles, and their note if they wrote one, with Accept, Decline and View (My group). Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."] },
        function() return ns.db.requestCard ~= false end, function(on)
            ns.db.requestCard = on
            if ns.InviteCard then ns.InviteCard:Update() end
        end)
    S.Check(L["A sound when a group invites me"], { L["A sound when a group invites me"],
        L["Heard even with sound effects turned down, and once more after 2 minutes if you haven't answered. With the game in the background, only if the game's Sound in Background is on."] },
        function() return ns.db.inviteSound ~= false end, function(on) ns.db.inviteSound = on end)
    S.Check(L["Quiet in dungeons, raids and combat"], { L["Quiet in dungeons, raids and combat"],
        L["No new group alerts and no sounds there. Join requests and invitations still show in the chat."] },
        function() return ns.db.quiet == true end, function(on) ns.db.quiet = on or nil end)
end })
