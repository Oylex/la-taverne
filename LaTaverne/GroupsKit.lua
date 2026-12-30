local ADDON, ns = ...
ns.PerfMark("GroupsKit")

-- The group finder's shared pieces, used by its pages (GroupsPage.lua, AvailabilityPage.lua) and
-- reusable by the next ones: group states and lines, role icons and spots, the "looking for" mix,
-- the dungeon, name and zone pickers, the group, member, pending and player rows, the
-- availability form. Shared with the pages through ns.GroupKit (at the end).

local UI = ns.UI
local L = ns.L
local K = ns.UIKit
local Ago, BoxBackdrop, CROWN, ClassColored, LeaderClass, LevelLine = K.Ago, K.BoxBackdrop, K.CROWN, K.ClassColored, K.LeaderClass, K.LevelLine
local MyClass, NameText, NewButton, NewIconButton, NewInfoIcon = K.MyClass, K.NameText, K.NewButton, K.NewIconButton, K.NewInfoIcon
local NewInput, NewLabel, NewPageTitle, NewScrollList, RoleText, RowBackground = K.NewInput, K.NewLabel, K.NewPageTitle, K.NewScrollList, K.RoleText, K.RowBackground
local SECTION_FONT, ScrollToStart, SetListData, SetPlaceholder, ShowTooltip, Whisper = K.SECTION_FONT, K.ScrollToStart, K.SetListData, K.SetPlaceholder, K.ShowTooltip, K.Whisper

-- Where the group is at, as a short colored tag ("" while it's simply looking for players).
-- In progress: grey when complete, orange while it looks for a replacement (still joinable).
-- bosses: with how many it killed, "In progress  3/8 bosses" (the tooltip has its own line).
local function StateTag(l, bosses)
    local state = ns.Groups:GetState(l)
    local killed, total = ns.Groups:Bosses(l)
    local after = bosses and killed and ("  " .. format(L["%d/%d bosses"], killed, total)) or ""
    if state == "running" then return "|cff808080" .. L["In progress"] .. after .. "|r" end
    if state == "full" then return "|cff808080" .. L["Full"] .. after .. "|r" end
    if state == "midrun" then return "|cffff9900" .. L["In progress"] .. after .. "|r" end
    return after ~= "" and ("|cff808080" .. after:sub(3) .. "|r") or ""
end

-- The group's flags, as icons, and the lines for their tooltip.
local function FlagIcons(l)
    local icons = ""
    if l.newbies then icons = icons .. ns.NewbieIcon(16) .. " " end
    if l.discord then icons = icons .. ns.DiscordIcon(16) .. " " end
    return icons
end

local function FlagLines(l)
    local lines = {}
    if l.newbies then lines[#lines + 1] = ns.NewbieIcon(14) .. " " .. L["New players welcome"] end
    if l.discord then
        local channel = l.discordChannel and l.discordChannel ~= "" and (": |cffffffff" .. l.discordChannel .. "|r") or ""
        lines[#lines + 1] = ns.DiscordIcon(14) .. " " .. L["Discord required"] .. channel
    end
    return lines
end

-- Planned groups' helpers (Schedule.lua), in one table: the file is at Lua's limit of 200 locals.
local Planned = {}

-- A planned group (Schedule.lua): when it starts, in the player's clock, and how sure that is.
function Planned.PlannedWhen(l)
    if l.cancelled then return "|cffff4040" .. L["Cancelled"] .. "|r" end
    local mark = ns.Schedule:Mark(l.scheduled)
    return "|cff9fdfff" .. ns.Clock.When(l.start) .. "|r |cff808080(" .. ns.Clock.Until(l.start) .. ")|r"
        .. (l.weekly and ("  |cffb0b0b0" .. L["every week"] .. "|r") or "")
        .. (mark == "unconfirmed" and ("  |cff808080" .. L["not confirmed"] .. "|r") or "")
        .. (mark == "changed" and ("  |cffff9900" .. L["may have changed"] .. "|r") or "")
end

-- A weekly group's days: "Every Tuesday and Thursday at 8:30 PM".
function Planned.PlannedEvery(rec)
    return ns.Clock.Every(ns.Schedule:WeekDates(rec))
end

-- How many are coming on its next date, as everyone sees it (names are for the leader):
-- "Going: 4/5 · Backups: 2 · Waiting: 1".
function Planned.PlannedCounts(rec, date)
    local c = ns.Schedule:Counts(rec, date)
    local parts = { format(L["Going: %d/%d"], c.going, c.size) }
    if c.backup > 0 then parts[#parts + 1] = format(L["Backups: %d"], c.backup) end
    if c.waiting > 0 then parts[#parts + 1] = format(L["Waiting: %d"], c.waiting) end
    if c.out > 0 then parts[#parts + 1] = format(L["Not this week: %d"], c.out) end
    return table.concat(parts, "  \194\183  ")
end

-- Its tooltip lines: when, how many signed up, and what the marks mean.
function Planned.PlannedLines(l)
    local lines = { "|cffffd100" .. L["Starts"] .. ":|r " .. ns.Clock.When(l.start) .. " |cff808080("
        .. ns.Clock.Name() .. ")|r" }
    if l.weekly then lines[#lines + 1] = "|cff9fdfff" .. Planned.PlannedEvery(l.scheduled) .. "|r" end
    lines[#lines + 1] = Planned.PlannedCounts(l.scheduled, l.start)
    if l.weekly and ns.Schedule:IsOut(l.scheduled, l.start) then
        lines[#lines + 1] = "|cffff9900" .. L["You: not this week."] .. "|r"
    end
    local mark = ns.Schedule:Mark(l.scheduled)
    if mark == "unconfirmed" then
        lines[#lines + 1] = "|cff808080" .. L["Not confirmed: seen from other players, not from the leader yet."] .. "|r"
    elseif mark == "changed" then
        lines[#lines + 1] = "|cffff9900" .. L["May have changed: a newer version was heard, not confirmed by the leader yet."] .. "|r"
    end
    return lines
end

-- noWhen: a planned group's time left out (the list's rows show it on a line of its own).
-- bare: any time left out, and the state (a group's tooltip: WhenLine under the title).
-- name: in place of the dungeon's (its name in another language: DungeonTitles).
local function DungeonTitle(l, noWhen, bare, name)
    noWhen = noWhen or bare
    local size = ns.Groups:GetSize(l)
    local sizeText = size ~= 5 and (" |cffffd100(" .. size .. ")|r") or ""
    local range = ns.DungeonRange(ns.DungeonByKey(l.dungeon))
    if l.scheduled then
        if ns.Groups:IsActivity(l) then
            local zone = ns.Groups:ZoneName(l)
            return ns.ActivityIcon(l.dungeon) .. " " .. ns.Groups:Title(l) .. sizeText
                .. (zone and ("  |cffbfbfbf" .. zone .. "|r") or "") .. (noWhen and "" or ("  " .. Planned.PlannedWhen(l)))
        end
        return (name or ns.Groups:Title(l)) .. sizeText .. (range ~= "" and (" " .. range) or "")
            .. (noWhen and "" or ("  " .. Planned.PlannedWhen(l)))
    end
    local state = StateTag(l, true)
    if ns.Groups:IsActivity(l) then
        -- An activity: its type's icon in front, its zone in place of a level range.
        local zone = ns.Groups:ZoneName(l)
        return ns.ActivityIcon(l.dungeon) .. " " .. ns.Groups:Title(l) .. sizeText
            .. (zone and ("  |cffbfbfbf" .. zone .. "|r") or "")
            .. (bare and "" or ("  |cff808080" .. Ago(l.created) .. "|r" .. (state ~= "" and ("  " .. state) or "")))
    end
    return (name or ns.Groups:Title(l)) .. sizeText .. (range ~= "" and (" " .. range) or "")
        .. (bare and "" or ("  |cff808080" .. Ago(l.created) .. "|r" .. (state ~= "" and ("  " .. state) or "")))
end

-- A group's title for its tooltips, then the same with the dungeon's name in each other language
-- (Options): a list, one line each.
local function DungeonTitles(l)
    local out = { DungeonTitle(l, nil, true) }
    for _, name in ipairs(ns.DungeonOtherNames(l.dungeon)) do out[#out + 1] = DungeonTitle(l, nil, true, name) end
    return out
end

-- A group's time, on its own line in its tooltip: a planned group's start (with the clock it's
-- in and how long until), else when it was posted and its state.
local function WhenLine(l)
    if l.scheduled then
        if l.cancelled then return "|cffff4040" .. L["Cancelled"] .. "|r" end
        return "|cff9fdfff" .. ns.Clock.When(l.start) .. "|r |cff808080(" .. ns.Clock.Name() .. ", "
            .. ns.Clock.Until(l.start) .. ")|r"
    end
    local state = StateTag(l)
    return "|cff808080" .. Ago(l.created) .. "|r" .. (state ~= "" and ("  " .. state) or "")
end

-- Under it in the tooltips: since when it looks for players again, the bosses killed.
local function RunLines(l)
    local out = {}
    if not l.scheduled and l.started and type(l.reopened) == "number" then
        out[1] = "|cffff9900" .. format(L["Looking for players again: %s"], Ago(ns.Groups:ListedAt(l))) .. "|r"
    end
    local killed, total = ns.Groups:Bosses(l)
    if killed then out[#out + 1] = format(L["Bosses killed: %d/%d"], killed, total) end
    return out
end

local function MissingLine(l)
    local parts = {}
    local missing = ns.Groups:MissingRoles(l)
    for _, role in ipairs(ns.Groups.ROLES) do
        local n = missing[role] or 0
        if n > 0 then
            parts[#parts + 1] = ns.RoleIcon(role) .. " " .. ns.RoleLabel(role) .. (n > 1 and (" x" .. n) or "")
        end
    end
    if #parts == 0 then return "|cff20ff20" .. L["Complete"] .. "|r" end
    return "|cffffd100" .. L["Missing:"] .. "|r " .. table.concat(parts, "  ")
end

-- Role icons (the dungeon finder texture) ----------------------------------------------

local ROLE_TEXTURE = "Interface\\LFGFrame\\UI-LFG-ICON-ROLES"
local SetRoleTexture
do -- (a block: see NewDungeonPicker's)
local ROLE_COORDS = {
    TANK = { 0, 0.26171875, 0.26171875, 0.5234375 },
    HEALER = { 0.26171875, 0.5234375, 0, 0.26171875 },
    DAMAGER = { 0.26171875, 0.5234375, 0.26171875, 0.5234375 },
}
local QUESTION_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

function SetRoleTexture(texture, role)
    local coords = role and ROLE_COORDS[role]
    if coords then
        texture:SetTexture(ROLE_TEXTURE)
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        texture:SetTexture(QUESTION_ICON)
        texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end
end

-- Role spots: one per place in the composition (tanks, healers, then DPS). Members and accepted
-- players fill the spot of their role (accepted at half opacity). Free spots are drawn small and
-- grey, so taken and free read apart at a glance; "1/5" after the spots says it in words.
-- Invited players who haven't answered don't take a spot here.
local MAX_SLOTS = 10
local SLOT_SIZE = 26      -- a taken spot
local FREE_SIZE = 20      -- a free spot, centered in the same cell, greyed
local SLOT_STEP = 29

local function NewSlot(parent)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(SLOT_SIZE, SLOT_SIZE)
    s:EnableMouse(true)
    s.icon = s:CreateTexture(nil, "ARTWORK")
    s.icon:SetAllPoints()
    s:SetScript("OnEnter", function(self) ShowTooltip(self, self.tooltip) end)
    s:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return s
end

local function BuildSlots(l)
    local slots = {}
    local composition = ns.Groups:GetComposition(l)
    for _, role in ipairs(ns.Groups.ROLES) do
        for _ = 1, composition[role] or 0 do slots[#slots + 1] = { role = role } end
    end
    local people = {}
    for _, m in ipairs(ns.Groups:GetMembers(l)) do people[#people + 1] = { entry = m, kind = "member" } end
    for _, p in ipairs(ns.Groups:GetPending(l)) do
        if p.status == "accepted" then people[#people + 1] = { entry = p, kind = "accepted" } end
    end
    -- Each player takes a spot of their role; players without a matching spot take any free one.
    local leftovers = {}
    for _, person in ipairs(people) do
        local placed = false
        if person.entry.role then
            for _, s in ipairs(slots) do
                if not s.person and s.role == person.entry.role then
                    s.person = person
                    placed = true
                    break
                end
            end
        end
        if not placed then leftovers[#leftovers + 1] = person end
    end
    for _, person in ipairs(leftovers) do
        for _, s in ipairs(slots) do
            if not s.person then
                s.person = person
                s.role = person.entry.role
                break
            end
        end
    end
    return slots
end

local function RenderSlots(frames, l)
    local leaderKey = ns.NameKey(l.leader)
    local slots = BuildSlots(l)
    for i, f in ipairs(frames) do
        local s = slots[i]
        f:SetShown(s ~= nil)
        if s then
            local person = s.person
            if not person then
                SetRoleTexture(f.icon, s.role)
                f.icon:ClearAllPoints()
                f.icon:SetPoint("CENTER")
                f.icon:SetSize(FREE_SIZE, FREE_SIZE)
                f.icon:SetDesaturated(true)
                f.icon:SetAlpha(0.3)
                f.tooltip = { RoleText(s.role), "|cff808080" .. L["Free spot"] .. "|r" }
            else
                local e = person.entry
                SetRoleTexture(f.icon, e.role)
                f.icon:ClearAllPoints()
                f.icon:SetAllPoints()
                f.icon:SetDesaturated(false)
                f.icon:SetAlpha(person.kind == "member" and 1 or 0.5)
                -- Role first, like a free spot: the header never changes, the player is under it
                local name = NameText(e.name, e.class, e.tag or e.guest)
                if e.key == leaderKey then name = name .. " " .. CROWN end
                -- The level right under the name, in the same entry: ShowTooltip would put an
                -- empty line between two entries when the name (with its icon codes) is long.
                local level = LevelLine(e.level)
                if level then name = name .. "\n" .. level end
                f.tooltip = { e.role and RoleText(e.role) or L["Role unknown"], name }
                if person.kind == "accepted" then
                    f.tooltip[#f.tooltip + 1] = L["Accepted, waiting to join"]
                end
            end
        end
    end
    local taken = 0
    for _, s in ipairs(slots) do if s.person then taken = taken + 1 end end
    return #slots, taken
end

-- Role pickers --------------------------------------------------------------------------

local function RoleMenu(owner, title, roles, onPick)
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(title)
        for _, role in ipairs(roles) do
            root:CreateButton(RoleText(role), function() onPick(role) end)
        end
    end)
end

-- Missing roles my class can take. Invitations (allIfNone): if none of those fits,
-- offer every role my class can take.
local function RolesForMe(l, allIfNone)
    local missing = ns.Groups:MissingRoles(l)
    local class = MyClass()
    local out, any = {}, {}
    for _, role in ipairs(ns.Groups.ROLES) do
        if ns.CanTakeRole(class, role) then
            any[#any + 1] = role
            if (missing[role] or 0) > 0 then out[#out + 1] = role end
        end
    end
    if #out == 0 and allIfNone then return any end
    return out
end

-- Role picker for a player. getClass returns their class: roles it can't take are disabled.
-- canPlay(role), when given, decides instead (e.g. only the roles the player offered).
local function NewRoleDropdown(parent, width, getRole, setRole, getClass, canPlay)
    local dd = ns.NewDropdown(parent)
    dd:SetWidth(width)
    if dd.SetDefaultText then dd:SetDefaultText(L["Choose a role"]) end
    dd:SetupMenu(function(_, root)
        local class = getClass and getClass()
        for _, role in ipairs(ns.Groups.ROLES) do
            local option = root:CreateRadio(RoleText(role),
                function() return getRole() == role end,
                function() setRole(role) end)
            local allowed
            if canPlay then allowed = canPlay(role) else allowed = ns.CanTakeRole(class, role) end
            if option and option.SetEnabled then option:SetEnabled(allowed) end
        end
    end)
    return dd
end

local function RefreshDropdown(dd)
    if dd.GenerateMenu then dd:GenerateMenu() end
end

-- Big role button like the dungeon finder: role icon with a checkbox in the bottom-left corner,
-- role name on mouseover. Disabled (greyed) when the class can't take the role.
local function NewRoleButton(parent, role, size, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size, size)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    SetRoleTexture(b.icon, role)
    b.check = CreateFrame("CheckButton", nil, b, "UICheckButtonTemplate")
    b.check:SetSize(24, 24)
    b.check:SetPoint("BOTTOMLEFT", -6, -6)
    -- One element: the icon button takes all the mouse (its hit area covers the checkbox
    -- corner too), and hovering anywhere lights the checkbox, like hovering the box itself.
    b.check:EnableMouse(false)
    b:SetHitRectInsets(-6, 0, 0, -6)

    b:SetScript("OnEnter", function(self)
        if self.allowed then self.check:LockHighlight() end
        local lines = { RoleText(role) }
        if not self.allowed then lines[2] = "|cffff4040" .. L["Your class can't take this role."] .. "|r" end
        ShowTooltip(self, lines)
    end)
    b:SetScript("OnLeave", function(self)
        self.check:UnlockHighlight()
        GameTooltip:Hide()
    end)
    b:SetScript("OnClick", function(self, ...)
        if SOUNDKIT then
            PlaySound(self.check:GetChecked() and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
        end
        onClick(self, ...)
    end)

    -- allowed: the class can take the role.
    function b:SetAllowed(allowed)
        self.allowed = allowed
        self.icon:SetDesaturated(not allowed)
        self.icon:SetAlpha(allowed and 1 or 0.4)
        self:SetEnabled(allowed)
        self.check:SetEnabled(allowed)
    end
    function b:SetChecked(checked)
        self.check:SetChecked(checked)
    end
    b:SetAllowed(true)
    return b
end

-- "Looking for" row: how many of each role the group needs, with what's still missing.
-- Tank and healer have arrows; DPS takes the rest, so the total always equals the group size.
-- onStep(values) gets the new mix after a click (nil from "Default": the default mix).
local function StepMix(values, role, delta)
    local v = CopyTable(values)
    if delta > 0 then
        if (v.DAMAGER or 0) < 1 then return nil end
        v[role] = (v[role] or 0) + 1
        v.DAMAGER = v.DAMAGER - 1
    else
        if (v[role] or 0) < 1 then return nil end
        v[role] = v[role] - 1
        v.DAMAGER = (v.DAMAGER or 0) + 1
    end
    return v
end

local function SameMix(a, b)
    for _, role in ipairs(ns.Groups.ROLES) do
        if (a[role] or 0) ~= (b[role] or 0) then return false end
    end
    return true
end

local function ArrowButton(parent, which)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(20, 20)
    b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Up")
    b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Down")
    b:SetDisabledTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. which .. "Page-Disabled")
    b:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
    return b
end

-- Columns: the row starts at the form's input column; each role is "icon  ‹ 1/3 ›": how many
-- of that role the group has, out of how many it looks for (the arrows change the second one).
-- Fixed widths, so every role starts at the same place.
local MIX_X, MIX_STEP, MIX_ICON, MIX_COUNT = 140, 140, 30, 44
-- Each line of the row is MIX_LINE high. With the size (activities), it's alone on the first
-- line and the roles go on a second one, under the same label.
local MIX_LINE = 34
local function MixLine(line) return -MIX_LINE / 2 - (line - 1) * MIX_LINE end
local MIN_SIZE, MAX_SIZE = 2, 40

-- The mix for a new size: tanks and healers kept, DPS the rest. When they don't fit, healers
-- go first, then tanks.
local function ResizeMix(values, size)
    local v = { TANK = values.TANK or 0, HEALER = values.HEALER or 0 }
    while v.TANK + v.HEALER > size do
        if v.HEALER > 0 then v.HEALER = v.HEALER - 1 else v.TANK = v.TANK - 1 end
    end
    v.DAMAGER = size - v.TANK - v.HEALER
    return v
end

-- onSize(size): when given, a size control (arrows, a box, the mouse wheel) can show first in
-- the row (row:ShowSize).
local function NewMixRow(parent, onStep, onSize)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(MIX_LINE)
    local label = NewLabel(row, L["Looking for"])
    label:SetPoint("LEFT", row, "TOPLEFT", 8, MixLine(1))
    local info = NewInfoIcon(row, { L["Looking for"],
        L["For each role: how many the group has / how many it looks for. Green: complete, orange: still missing."],
        L["Tank and healer: the arrows change how many the group looks for, DPS takes the rest. None is fine (for example no healer, 4 DPS)."],
        L["DPS has no arrows: it's what's left of the size after tanks and healers."],
        L["Recommended roles: 1 tank, 1 healer, 3 DPS; from 10 players, 2 tanks and 2 healers; from 20, 2 tanks and 5 healers; at 40, 2 tanks and 8 healers. DPS for the rest."] })
    info:SetPoint("LEFT", label, "RIGHT", 4, 0)
    row.parts = {}
    for i, role in ipairs(ns.Groups.ROLES) do
        local part = CreateFrame("Frame", nil, row)
        part:SetSize(MIX_STEP - 8, 34)
        part:SetPoint("LEFT", row, "TOPLEFT", MIX_X + (i - 1) * MIX_STEP, MixLine(1))
        part.icon = part:CreateTexture(nil, "ARTWORK")
        part.icon:SetSize(MIX_ICON, MIX_ICON)
        part.icon:SetPoint("LEFT", 0, 0)
        SetRoleTexture(part.icon, role)
        part.minus = ArrowButton(part, "Prev")
        part.minus:SetPoint("LEFT", part.icon, "RIGHT", 4, 0)
        part.count = NewLabel(part, "", "GameFontHighlightLarge")
        part.count:SetPoint("LEFT", part.minus, "RIGHT", 0, 0)
        part.count:SetWidth(MIX_COUNT)
        part.count:SetJustifyH("CENTER")
        part.plus = ArrowButton(part, "Next")
        part.plus:SetPoint("LEFT", part.count, "RIGHT", 0, 0)
        -- DPS: no arrows, it's what the other roles leave (the count stays in place).
        part.minus:SetShown(role ~= "DAMAGER")
        part.plus:SetShown(role ~= "DAMAGER")
        part.minus:SetScript("OnClick", function()
            local v = row.values and StepMix(row.values, role, -1)
            if v then onStep(v) end
        end)
        part.plus:SetScript("OnClick", function()
            local v = row.values and StepMix(row.values, role, 1)
            if v then onStep(v) end
        end)
        row.parts[role] = part
    end
    row.default = NewButton(row, L["Recommended roles"], 150, 20)
    row.default:SetPoint("LEFT", row, "TOPLEFT", MIX_X + 3 * MIX_STEP, MixLine(1))
    row.default:SetScript("OnClick", function() onStep(nil) end)

    -- Size: "Size < 5 > (raid)". Arrows +-1 (Shift: +-5), the wheel over the box +-1, or typed
    -- (kept between 2 and 40; anything else goes back to the last good size).
    if onSize then
        local sp = CreateFrame("Frame", nil, row)
        sp:SetSize(MIX_STEP * 2, MIX_LINE)
        sp:SetPoint("LEFT", row, "TOPLEFT", MIX_X, MixLine(1))
        sp.label = NewLabel(sp, L["Size"])
        sp.label:SetPoint("LEFT", 0, 0)
        sp.minus = ArrowButton(sp, "Prev")
        sp.minus:SetPoint("LEFT", sp.label, "RIGHT", 4, 0)
        sp.box = CreateFrame("EditBox", nil, sp, "InputBoxTemplate")
        sp.box:SetSize(30, 22)
        sp.box:SetPoint("LEFT", sp.minus, "RIGHT", 6, 0)
        sp.box:SetAutoFocus(false)
        sp.box:SetNumeric(true)
        sp.box:SetMaxLetters(2)
        sp.box:SetJustifyH("CENTER")
        sp.box:SetFontObject("GameFontHighlightLarge")
        sp.plus = ArrowButton(sp, "Next")
        sp.plus:SetPoint("LEFT", sp.box, "RIGHT", 2, 0)
        sp.raid = NewLabel(sp, "(" .. L["raid"] .. ")", "GameFontDisableSmall")
        sp.raid:SetPoint("LEFT", sp.plus, "RIGHT", 4, 0)
        local function Set(n)
            n = math.max(MIN_SIZE, math.min(MAX_SIZE, n))
            sp.box:SetText(tostring(n))
            if n ~= row.size then onSize(n) end
        end
        local function Step(delta)
            sp.box:ClearFocus()
            Set((row.size or 5) + delta * (IsShiftKeyDown() and 5 or 1))
        end
        sp.minus:SetScript("OnClick", function() Step(-1) end)
        sp.plus:SetScript("OnClick", function() Step(1) end)
        sp.box:EnableMouseWheel(true)
        sp.box:SetScript("OnMouseWheel", function(_, delta) Step(delta > 0 and 1 or -1) end)
        -- Typed: taken when the box is left (Enter, Tab, a click elsewhere).
        local function Commit()
            local n = tonumber(sp.box:GetText() or "")
            if n then Set(n) else sp.box:SetText(tostring(row.size or 5)) end
        end
        sp.box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
        sp.box:SetScript("OnTabPressed", function(self) self:ClearFocus() end)
        sp.box:SetScript("OnEscapePressed", function(self)
            self:SetText(tostring(row.size or 5))
            self:ClearFocus()
        end)
        sp.box:SetScript("OnEditFocusLost", Commit)
        sp.box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
        local tip = { L["Size"], L["From 2 to 40. Shift-click: 5 at a time; the mouse wheel over the number works too. Above 5, the party becomes a raid."] }
        for _, w in ipairs({ sp.minus, sp.plus, sp.box }) do
            w:SetScript("OnEnter", function(self) ShowTooltip(self, tip) end)
            w:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        sp:Hide()
        row.sizePart = sp
    end

    -- With the size on its own first line, or not: which line the roles and Default go on, and
    -- the row's height (two lines with the size).
    function row:ShowSize(on)
        on = on and self.sizePart ~= nil
        if self.sizeShown == on then return end
        self.sizeShown = on
        if self.sizePart then self.sizePart:SetShown(on) end
        local y = MixLine(on and 2 or 1)
        for i, role in ipairs(ns.Groups.ROLES) do
            local part = self.parts[role]
            part:ClearAllPoints()
            part:SetPoint("LEFT", self, "TOPLEFT", MIX_X + (i - 1) * MIX_STEP, y)
        end
        self.default:ClearAllPoints()
        self.default:SetPoint("LEFT", self, "TOPLEFT", MIX_X + 3 * MIX_STEP, y)
        self:SetHeight(on and 2 * MIX_LINE or MIX_LINE)
    end

    -- values: the mix; size: the group size; missing: [role] = still missing.
    -- Each role reads "have/wanted": grey when the group wants none, green when complete,
    -- orange while some are missing.
    function row:SetMix(values, size, missing)
        self.values = values
        self.size = size
        local sp = self.sizePart
        if sp and sp:IsShown() then
            if not sp.box:HasFocus() then sp.box:SetText(tostring(size)) end
            sp.minus:SetEnabled(size > MIN_SIZE)
            sp.plus:SetEnabled(size < MAX_SIZE)
            sp.raid:SetShown(size > 5)
        end
        for role, part in pairs(self.parts) do
            local n = values[role] or 0
            local m = (missing and missing[role]) or 0
            local color = (n == 0 and "808080") or (m > 0 and "ff9900") or "20ff20"
            part.count:SetText("|cff" .. color .. (n - m) .. "/" .. n .. "|r")
            part.minus:SetEnabled(n > 0)
            part.plus:SetEnabled((values.DAMAGER or 0) > 0)
        end
        local default = ns.Groups.DEFAULT_COMPOSITION[size] or ns.Groups.DEFAULT_COMPOSITION[5]
        self.default:SetShown(not SameMix(values, default))
    end
    return row
end

-- The mix grown to fit the players already there (a list of roles): a role with more players
-- than wanted takes a spot from one with free spots (DPS first). Same rule as the listing.
local function FitMix(values, taken)
    local have = {}
    for _, role in ipairs(taken) do have[role] = (have[role] or 0) + 1 end
    local v = CopyTable(values)
    for _, role in ipairs(ns.Groups.ROLES) do
        while (have[role] or 0) > (v[role] or 0) do
            local took
            for _, r in ipairs({ "DAMAGER", "HEALER", "TANK" }) do
                if r ~= role and (v[r] or 0) > (have[r] or 0) then took = r break end
            end
            if not took then break end
            v[took] = v[took] - 1
            v[role] = (v[role] or 0) + 1
        end
    end
    return v
end

-- [role] = still missing, for a mix and the roles already taken (a list of roles).
local function MissingFor(values, taken)
    local missing = CopyTable(values)
    for _, role in ipairs(taken) do
        if missing[role] then missing[role] = math.max(0, missing[role] - 1) end
    end
    return missing
end

-- Dungeon lists ---------------------------------------------------------------------------
-- One line per dungeon: the name on the left, the level range on the right edge, the whole
-- line in the difficulty color for my level. The game's menus can't align text right, so
-- the pickers use their own list.

-- Fills a dungeon line: row.name and row.range, two font strings across the row.
local function SetDungeonLine(row, d)
    row.name:SetText(ns.DungeonColoredName(d))
    row.range:SetText(ns.DungeonRange(d))
end

local function NewDungeonLine(row, left)
    row.range = NewLabel(row, nil, "GameFontHighlight")
    row.range:SetPoint("RIGHT", -8, 0)
    row.range:SetJustifyH("RIGHT")
    row.name = NewLabel(row, nil, "GameFontHighlight")
    row.name:SetPoint("LEFT", left, 0)
    row.name:SetPoint("RIGHT", row.range, "LEFT", -8, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
end

-- A dungeon's tooltip: its name in the other languages switched on in Options, its entrance
-- (Stratholme), and a battleground's size. Nothing without any. head: the first line instead of the dungeon's name
-- (a group's whole title, which can be cut on screen); then the tooltip always shows.
-- extra: more lines after an empty line (a group's: GroupLines); extra.nowrap[i]: that one on
-- one line, never cut in two (a group's time, its counts).
local function DungeonTip(owner, d, head, extra)
    if type(d) == "string" then d = ns.DungeonByKey(ns.DungeonKey(d)) end
    local others = d and ns.DungeonOtherNames(d) or {}
    -- A battleground: its size, and the group's (5 at most).
    local bg = d and d.bg and d.players
    local entrance = ns.DungeonEntrance(d)
    if not head and #others == 0 and not bg and not entrance and not (extra and #extra > 0) then return end
    -- (its other names under it in the same line of text: a tooltip's first line has bigger letters)
    if not head then
        head = ns.DungeonLabel(d)
        for _, name in ipairs(others) do head = head .. "\n" .. ns.DungeonLabel(d, name) end
    end
    local lines = { head, spaced = true, nowrap = {} }
    if entrance then lines[#lines + 1] = entrance end
    if bg then lines[#lines + 1] = format(L["%d against %d. The game queues a group of 5 at most."], d.players, d.players) end
    if extra and #extra > 0 then
        lines[#lines + 1] = ""
        for i, line in ipairs(extra) do
            lines[#lines + 1] = line
            if extra.nowrap and extra.nowrap[i] then lines.nowrap[#lines] = true end
        end
    end
    ShowTooltip(owner, lines)
end

-- A group's own lines, in its title's tooltip: its note, what it says (new players welcome...),
-- a planned group's start and who's coming.
local function GroupLines(l)
    local out = { nowrap = {} }
    if l.note and l.note ~= "" then out[#out + 1] = "|cffffd100" .. L["Note"] .. ":|r " .. l.note end
    for _, line in ipairs(FlagLines(l)) do out[#out + 1] = line end
    if l.scheduled then
        -- (its start: in WhenLine)
        -- (its counts, "Going: 4/5 · Backups: 2 · Waiting: 1": on one line)
        local counts = Planned.PlannedCounts(l.scheduled, l.start)
        for i, line in ipairs(Planned.PlannedLines(l)) do
            if i > 1 then
                out[#out + 1] = line
                if line == counts then out.nowrap[#out] = true end
            end
        end
    end
    return out
end

-- A group's tooltip: its title, its other names, its time, its own lines; an empty line between.
local function GroupTip(owner, l)
    local extra = { WhenLine(l), nowrap = { true } }
    for _, line in ipairs(RunLines(l)) do
        extra[#extra + 1] = line
        extra.nowrap[#extra] = true
    end
    local own = GroupLines(l)
    if #own > 0 then
        extra[#extra + 1] = ""
        for i, line in ipairs(own) do
            extra[#extra + 1] = line
            if own.nowrap[i] then extra.nowrap[#extra] = true end
        end
    end
    DungeonTip(owner, l.dungeon, table.concat(DungeonTitles(l), "\n"), extra)
end

-- A group's part of its row's tooltip (the leader's tooltip around it, PlayerTip): its whole
-- title in gold, its other names, its entrance, a battleground's size; its time; who's in it (role, name) and
-- what's missing; its own lines (note, flags, a planned group's counts). An empty line between.
local function GroupBlock(l)
    local out = { nowrap = {} }
    local function Add(line, nowrap)
        out[#out + 1] = line
        if nowrap then out.nowrap[#out] = true end
    end
    local d = ns.DungeonByKey(ns.DungeonKey(l.dungeon))
    for _, title in ipairs(DungeonTitles(l)) do Add("|cffffd100" .. title .. "|r", true) end
    local entrance = ns.DungeonEntrance(d)
    if entrance then Add(entrance, true) end
    if d and d.bg and d.players then
        Add(format(L["%d against %d. The game queues a group of 5 at most."], d.players, d.players))
    end
    Add(WhenLine(l), true)
    for _, line in ipairs(RunLines(l)) do Add(line, true) end
    Add("")
    local leaderKey = ns.NameKey(l.leader)
    for _, slot in ipairs(BuildSlots(l)) do
        local person = slot.person
        if person then
            local e = person.entry
            -- (their level in front of the name, when known)
            local level = tonumber(e.level)
            level = level and level > 0 and level or nil
            Add((e.role and ns.RoleIcon(e.role) or "") .. " " .. NameText(e.name, e.class, e.tag or e.guest, nil, level)
                .. (e.key == leaderKey and (" " .. CROWN) or "")
                .. (person.kind == "accepted" and ("  |cff808080" .. L["Accepted, waiting to join"] .. "|r") or ""), true)
        end
    end
    Add(MissingLine(l), true)
    local own = GroupLines(l)
    if #own > 0 then
        Add("")
        for i, line in ipairs(own) do Add(line, own.nowrap[i]) end
    end
    return out
end

-- A hover area over a text that starts with a dungeon's name (titles): as wide as the text.
-- Set hit.dungeon (and hit.listing for a group's title: its whole title in the tooltip), then hit:Fit() after
-- changing the text.
local function NewDungeonHover(parent, fontString)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetPoint("TOPLEFT", fontString, "TOPLEFT")
    hit:SetPoint("BOTTOMLEFT", fontString, "BOTTOMLEFT")
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if self.listing then GroupTip(self, self.listing) elseif self.dungeon then DungeonTip(self, self.dungeon) end
    end)
    hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function hit:Fit()
        local textWidth, lineWidth = fontString:GetStringWidth() or 0, fontString:GetWidth() or 0
        self:SetWidth(math.max(20, (lineWidth > 0 and math.min(textWidth, lineWidth)) or textWidth))
    end
    return hit
end

-- The dungeons I can pick (test dungeon in test mode, my faction's). noActivities: without "Other
-- (see note)", an activity type now (the create form, the group list's filter). only(d): keep
-- those it says (the create form: dungeons or raids).
local function PickableDungeons(withTest, noActivities, only)
    local out = {}
    for _, d in ipairs(ns.Dungeons) do
        if ns.DungeonShown(d) and (withTest or not d.test) and not (noActivities and d.activity)
            and (not only or only(d)) then out[#out + 1] = d end
    end
    return out
end

-- The popup list, shared by every picker: opens under its button, one line per dungeon.
-- opts: multi (checkboxes, stays open) or not (pick one, closes); isSelected(key); onPick(key);
-- clearText (a first line that unticks everything, via onClear; single choice: ticked while
-- nothing is chosen, selected() == nil).
-- (In a do block, with the zone field's and the role icons': the file's main chunk is near Lua's
-- limit of 200 locals. Only NewDungeonPicker comes out.)
local NewDungeonPicker
do
local PICK_ROW, PICK_ROWS = 24, 14
local picker
local function BuildPicker()
    local f = CreateFrame("Frame", "LaTaverneDungeonPicker", UIParent, "BackdropTemplate")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    if f.SetBackdrop then
        f:SetBackdrop({
            bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16,
            insets = { left = 4, right = 4, top = 4, bottom = 4 },
        })
        f:SetBackdropColor(0.05, 0.05, 0.05, 0.97)
    end
    f:EnableMouse(true)
    f.list = NewScrollList(f, PICK_ROW, function(row, item)
        if not row.built then
            row:EnableMouse(true)
            row.hl = row:CreateTexture(nil, "HIGHLIGHT")
            row.hl:SetAllPoints()
            row.hl:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            row.hl:SetBlendMode("ADD")
            row.check = row:CreateTexture(nil, "ARTWORK")
            row.check:SetSize(20, 20)
            row.check:SetPoint("LEFT", 4, 0)
            NewDungeonLine(row, 28)
            row:SetScript("OnMouseUp", function(self) if self.onClick then self.onClick() end end)
            row:SetScript("OnEnter", function(self) if self.dungeon then DungeonTip(self, self.dungeon) end end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.built = true
        end
        local opts = f.opts
        row.dungeon = item.dungeon
        if item.clear then
            row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            row.check:SetShown(not opts.multi and opts.selected and opts.selected() == nil or false)
            row.name:SetText(opts.clearText)
            row.range:SetText("")
            row.onClick = function()
                opts.onClear()
                if opts.multi then f:Refresh() else f:Hide() end
            end
            return
        end
        local d = item.dungeon
        SetDungeonLine(row, d)
        local selected = opts.isSelected(d.key)
        row.check:Show()
        if opts.multi then
            row.check:SetTexture(selected and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
        else
            row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
            row.check:SetShown(selected)
        end
        row.onClick = function()
            opts.onPick(d.key)
            if opts.multi then f:Refresh() else f:Hide() end
        end
    end)
    f.list:SetPoint("TOPLEFT", 6, -6)
    f.list:SetPoint("BOTTOMRIGHT", -24, 6)
    -- Closes on a click outside it (or on its button again), and with Escape.
    f:SetScript("OnUpdate", function(self)
        if IsMouseButtonDown() and not self:IsMouseOver() and not (self.owner and self.owner:IsMouseOver()) then
            self:Hide()
        end
    end)
    tinsert(UISpecialFrames, "LaTaverneDungeonPicker")
    function f:Refresh()
        local items = {}
        if self.opts.clearText then items[1] = { clear = true } end
        for _, d in ipairs(PickableDungeons(self.opts.withTest, self.opts.noActivities, self.opts.only)) do items[#items + 1] = { dungeon = d } end
        self:SetHeight(math.min(#items, PICK_ROWS) * PICK_ROW + 12)
        self.items = items
        SetListData(self.list, items)
        if self.owner and self.owner.Update then self.owner:Update() end
    end
    f:Hide()
    return f
end

local function TogglePicker(owner, opts)
    picker = picker or BuildPicker()
    if picker:IsShown() and picker.owner == owner then picker:Hide() return end
    picker.owner, picker.opts = owner, opts
    picker:ClearAllPoints()
    picker:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, -2)
    picker:SetWidth(math.max(owner:GetWidth(), 340))
    picker:Refresh()
    picker:Show()
    -- On the chosen dungeon, or the first green one.
    ScrollToStart(picker.list, picker.items, function(item) return item.dungeon end,
        opts.isSelected and function(d) return opts.isSelected(d.key) end)
end

-- The button that opens the list: looks like the game's dropdowns (dark, arrow on the right).
-- getText() gives its text; opts as above.
function NewDungeonPicker(parent, width, getText, opts)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 26)
    b.opts = opts -- (the owner may change it: the group list's filter swaps dungeons and raids)
    BoxBackdrop(b, { 0, 0, 0, 0.7 }, { 0.75, 0.6, 0.2, 1 })
    b.arrow = b:CreateTexture(nil, "ARTWORK")
    b.arrow:SetSize(20, 20)
    b.arrow:SetPoint("RIGHT", -4, -1)
    b.arrow:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
    b.text = NewLabel(b, "", "GameFontHighlight")
    b.text:SetPoint("LEFT", 10, 0)
    b.text:SetPoint("RIGHT", b.arrow, "LEFT", -4, 0)
    b.text:SetJustifyH("LEFT")
    b.text:SetWordWrap(false)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b:SetScript("OnClick", function(self) TogglePicker(self, opts) end)
    b:SetScript("OnHide", function(self) if picker and picker.owner == self then picker:Hide() end end)
    -- The chosen dungeon (single choice): its name in the other languages.
    b:SetScript("OnEnter", function(self)
        if not opts.multi and opts.selected then DungeonTip(self, opts.selected()) end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function b:Update() self.text:SetText(getText()) end
    b:Update()
    return b
end
end -- (NewDungeonPicker's block)

-- Name field with guild autocomplete. onPick(member) gets { name, class, level, online }.
local function NewNameInput(parent, width, onPick)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(40)

    local list = CreateFrame("Frame", nil, box, "BackdropTemplate")
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, 2)
    list:SetWidth(width + 12)
    list:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    list:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
    list:Hide()

    local matches = {}
    local selected = 1 -- suggestion picked by Enter or Tab, moved with Up / Down
    local function Pick(member)
        matches = {}
        list:Hide()
        box:SetText("")
        box:ClearFocus()
        onPick(member)
    end

    local buttons = {}
    for i = 1, 6 do
        local b = CreateFrame("Button", nil, list)
        b:SetHeight(18)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 18)
        b:SetPoint("RIGHT", -6, 0)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetPoint("LEFT", 4, 0)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetScript("OnClick", function()
            if matches[i] then Pick(matches[i]) end
        end)
        buttons[i] = b
    end

    local function Update()
        matches = ns.Groups:SearchPlayers(box:GetText(), #buttons)
        for i, b in ipairs(buttons) do
            local m = matches[i]
            if m then
                local offline = m.online and "" or (" |cff808080(" .. L["offline"] .. ")|r")
                b.text:SetText(NameText(m.name, m.class, m.tag) .. offline)
                b:Show()
            else
                b:Hide()
            end
            if i == selected and m then b:LockHighlight() else b:UnlockHighlight() end
        end
        list:SetHeight(12 + #matches * 18)
        list:SetShown(#matches > 0 and box:HasFocus())
    end

    box:SetScript("OnTextChanged", function(_, userInput)
        if userInput then
            selected = 1
            Update()
        end
    end)
    -- Keyboard: Up / Down move in the suggestions, Tab or Enter picks, Escape closes.
    box:SetScript("OnArrowPressed", function(_, key)
        if not list:IsShown() or #matches == 0 then return end
        if key == "UP" then
            selected = selected > 1 and selected - 1 or #matches
        elseif key == "DOWN" then
            selected = selected < #matches and selected + 1 or 1
        else
            return
        end
        Update()
    end)
    box:SetScript("OnTabPressed", function()
        if list:IsShown() and matches[selected] then Pick(matches[selected]) end
    end)
    box:SetScript("OnEnterPressed", function()
        if list:IsShown() and matches[selected] then
            Pick(matches[selected])
        elseif matches[1] then
            Pick(matches[1])
        else
            local text = strtrim(box:GetText() or "")
            if text ~= "" then Pick({ name = text }) end
        end
    end)
    box:SetScript("OnEscapePressed", function()
        list:Hide()
        box:ClearFocus()
    end)
    box:SetScript("OnEditFocusLost", function()
        -- Wait a moment so a click on a suggestion still counts.
        C_Timer.After(0.2, function() list:Hide() end)
    end)
    return box
end

-- Zone field: type part of a zone's name (case and accents don't matter), pick it in the list
-- under it, by click, Up / Down then Enter (or Tab). First in the list: "No zone" and my zone.
-- Only a zone of the list is taken: leaving the field with other text puts the last zone back,
-- an empty field is no zone. get() returns the zone (uiMapID or nil), set(mapID or false).
local ZONE_ROWS = 8
-- adder: a field that adds zones to a list (the availability's): no "No zone" line, my zone
-- picks the zone itself, the field stays empty (get() returns nil) and set(mapID) adds one.
local function NewZoneInput(parent, width, get, set, adder)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(60)

    local list = CreateFrame("Frame", nil, box, "BackdropTemplate")
    list:SetFrameStrata("FULLSCREEN_DIALOG")
    list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", -6, 2)
    list:SetWidth(width + 12)
    list:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    list:SetBackdropColor(0.05, 0.05, 0.05, 0.97)
    list:Hide()

    local ROW_H = 20
    local items = {}
    local selected = 1
    local picked = false -- a choice was just made: leaving the field keeps it
    local focusCount = 0 -- times the field got focus (a late timer of an earlier one does nothing)

    -- What the field shows when not typing: the zone with its range, or nothing.
    function box:ShowChoice()
        local id = get()
        self:SetText(id and (ns.ZoneLabel(id) or "") or "")
        self:SetCursorPosition(0)
    end

    local function Pick(item)
        picked = true
        list:Hide()
        -- (My zone: keeps following me, wherever I go before posting.)
        if adder then
            if item.mapID then set(item.mapID) end
        elseif item.mine then set(nil) else set(item.mapID or false) end
        box:ClearFocus()
        box:ShowChoice()
    end

    local rows = {}
    for i = 1, ZONE_ROWS do
        local b = CreateFrame("Button", nil, list)
        b:SetHeight(ROW_H)
        b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * ROW_H)
        b:SetPoint("RIGHT", -6, 0)
        b.range = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.range:SetPoint("RIGHT", -4, 0)
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        b.text:SetPoint("LEFT", 4, 0)
        b.text:SetPoint("RIGHT", b.range, "LEFT", -8, 0)
        b.text:SetJustifyH("LEFT")
        b.text:SetWordWrap(false)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetScript("OnClick", function() if items[i] then Pick(items[i]) end end)
        rows[i] = b
    end

    -- The list: "No zone", my zone (when it's in the zone table), then the zones whose name
    -- contains what's typed. Right after the field gets focus (it shows the current choice): the
    -- current zone right after those two, then the others; the current choice is highlighted.
    local fixed = 1 -- how many fixed lines (1 or 2)
    local function Update(untouched)
        wipe(items)
        if not adder then items[1] = { mapID = nil, text = "|cffbfbfbf" .. L["No zone"] .. "|r", range = L["any level"] } end
        local mine = ns.MyZone()
        if mine and ns.Zones[mine] and ns.ZoneName(mine) then
            items[#items + 1] = { mapID = mine, mine = true, text = format(L["My zone: %s"], ns.ZoneName(mine)), range = ns.ZoneRangeText(mine) or "" }
        end
        fixed = #items
        local current = get()
        local query = untouched and "" or ns.FoldText(strtrim(box:GetText() or ""))
        local function Add(id, name)
            items[#items + 1] = { mapID = id, text = name, range = ns.ZoneRangeText(id) or "" }
        end
        if untouched and current and current ~= mine and ns.ZoneName(current) then Add(current, ns.ZoneName(current)) end
        for _, z in ipairs(untouched and ns.ZonesAhead(UnitLevel("player") or 1) or ns.ZoneList()) do
            if #items >= ZONE_ROWS then break end
            local already = untouched and (z.mapID == current or z.mapID == mine)
            if not already and (query == "" or z.fold:find(query, 1, true)) then Add(z.mapID, z.name) end
        end
        if untouched then
            selected = 1
            for i, item in ipairs(items) do if current and item.mapID == current then selected = i break end end
        elseif query == "" then
            selected = 1 -- (emptied: Enter is "No zone", as leaving the field would be)
        elseif #items == fixed then
            selected = 0 -- (no zone found: Enter or Tab puts the last zone back, as leaving would)
        elseif selected > #items then
            selected = #items
        end
        for i, b in ipairs(rows) do
            local item = items[i]
            if item then
                b.text:SetText(item.text)
                b.range:SetText("|cffbfbfbf" .. (item.range or "") .. "|r")
                b:Show()
            else
                b:Hide()
            end
            if i == selected and item then b:LockHighlight() else b:UnlockHighlight() end
        end
        list:SetHeight(12 + #items * ROW_H)
        list:SetShown(box:HasFocus())
    end

    -- Never focused yet: untouched too, so Post's Commit leaves the choice alone (my zone keeps
    -- following me, not the zone the form was last shown in).
    box.untouched = true

    box:SetScript("OnEditFocusGained", function(self)
        focusCount = focusCount + 1
        picked = false
        self.untouched = true
        Update(true)
        self:HighlightText() -- typing replaces it
    end)
    box:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self.untouched = false
            selected = fixed + 1 -- the first zone found (none found: nothing, see Update)
            Update(false)
        end
    end)
    box:SetScript("OnArrowPressed", function(_, key)
        if not list:IsShown() or #items == 0 then return end
        if key == "UP" then
            selected = selected > 1 and selected - 1 or #items
        elseif key == "DOWN" then
            selected = selected < #items and selected + 1 or 1
        else
            return
        end
        -- Same list, the highlight moved.
        for i, b in ipairs(rows) do if i == selected and items[i] then b:LockHighlight() else b:UnlockHighlight() end end
    end)
    box:SetScript("OnEnterPressed", function(self)
        if list:IsShown() and items[selected] then Pick(items[selected]) else self:ClearFocus() end
    end)
    box:SetScript("OnTabPressed", function(self)
        if list:IsShown() and items[selected] and not self.untouched then Pick(items[selected]) else self:ClearFocus() end
    end)
    box:SetScript("OnEscapePressed", function(self)
        picked = true -- nothing changes
        list:Hide()
        self:ClearFocus()
        self:ShowChoice()
    end)
    -- Typed and left: empty is no zone, a zone's exact name (or "Name (min-max)") is that zone,
    -- anything else puts the last zone back. Left untouched: nothing changes (my zone keeps
    -- following me). Also called by Post, for a field it leaves.
    function box:Commit()
        if picked or self.untouched then return end
        picked = true
        local text = ns.FoldText(strtrim(self:GetText() or ""))
        if text == "" then
            if not adder then set(false) end
        else
            for _, z in ipairs(ns.ZoneList()) do
                if z.fold == text or ns.FoldText(ns.ZoneLabel(z.mapID)) == text then set(z.mapID) break end
            end
        end
        self:ShowChoice()
    end
    box:SetScript("OnEditFocusLost", function(self)
        self:Commit()
        -- The list stays a moment so a click on a suggestion still counts (unless the field has
        -- focus again by then).
        local count = focusCount
        C_Timer.After(0.2, function()
            if count == focusCount and not self:HasFocus() then list:Hide() end
        end)
    end)
    return box
end

-- Shared list rows ----------------------------------------------------------------------

-- A planned group's backups and the players who signed up, still waiting for an answer: round
-- badges like the role icons (a gold rim, the icon cut round), with their count.
local BACKUP_ICON = "Interface\\Icons\\INV_Misc_PocketWatch_02"
local WAITING_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local BADGE_SIZE = 18 -- (the role icons draw a little inside their 20: the same size seen)
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask" -- (a white disc)

local function NewCountBadge(row, icon, color)
    local b = CreateFrame("Frame", nil, row)
    b:SetHeight(BADGE_SIZE)
    b.rim = b:CreateTexture(nil, "ARTWORK", nil, -2)
    b.rim:SetPoint("LEFT")
    b.rim:SetSize(BADGE_SIZE, BADGE_SIZE)
    b.rim:SetTexture(DISC)
    b.rim:SetVertexColor(0.42, 0.36, 0.22) -- (dark, thin: like the role icons' rim)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER", b.rim)
    b.icon:SetSize(BADGE_SIZE - 2, BADGE_SIZE - 2)
    b.icon:SetTexture(icon)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local mask = b:CreateMaskTexture()
    mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    mask:SetAllPoints(b.icon)
    b.icon:AddMaskTexture(mask)
    b.count = NewLabel(b, "", "GameFontHighlight")
    b.count:SetPoint("LEFT", b.rim, "RIGHT", 4, 0)
    b.count:SetTextColor(color[1], color[2], color[3])
    function b:SetCount(n)
        self.count:SetText(n)
        self:SetWidth(BADGE_SIZE + 4 + math.ceil(self.count:GetStringWidth() or 0))
    end
    b:Hide()
    return b
end

-- Group row: dungeon, level range, age and state; a planned group's time under it; then the
-- leader and the option icons; the note (cut short) on a line of its own under them. Role spots
-- on the right, before the row's button (a planned group: its role mix, then its backups and the
-- players still waiting for an answer). The tooltip on the leader's line has the full note and
-- the options.
local FILL_WIDTH = 34 -- "1/5" after the spots
local function BuildListingRow(row, rightMargin)
    RowBackground(row)
    row.rightMargin = rightMargin
    row.slots = {}
    for i = 1, MAX_SLOTS do row.slots[i] = NewSlot(row) end
    row.fill = NewLabel(row, nil, "GameFontHighlightSmall")
    -- The leader first (the same size as the players' names in the other rows), then what the
    -- group is (its title), a planned group's time, its note: a line each.
    row.leader = NewLabel(row, nil, "GameFontHighlight")
    row.leader:SetPoint("TOPLEFT", 8, -8)
    row.leader:SetJustifyH("LEFT")
    row.leader:SetWordWrap(false)
    row.title = NewLabel(row, nil, "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row.leader, "BOTTOMLEFT", 0, -5)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.when = NewLabel(row, nil, "GameFontHighlightSmall")
    row.when:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
    row.when:SetJustifyH("LEFT")
    row.when:SetWordWrap(false)
    row.note = NewLabel(row, nil, "GameFontHighlightSmall")
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    row.backups = NewCountBadge(row, BACKUP_ICON, { 1, 1, 1 })
    row.waiting = NewCountBadge(row, WAITING_ICON, { 1, 0.25, 0.25 })
    -- One hover area, the whole row (its buttons keep their own): the leader's tooltip with
    -- the group in it (GroupRowTip); right-click: the leader's menu. Its spots: none of their
    -- own (who's in it is in that tooltip).
    for _, slot in ipairs(row.slots) do slot:EnableMouse(false) end
    ns.PlayerTip.Row(row)
end

-- A row's note (a group's, an available player's, a zone call's): its own small line under the
-- row's second, « in quotes », in grey. nil: no note.
local function NoteLine(note)
    note = note and strtrim((note:gsub("\n", " ")))
    if not note or note == "" then return nil end
    return "|cffb0b0b0\194\171 " .. note .. " \194\187|r"
end

-- A group row's tooltip: its leader's, the group in the middle (GroupBlock), the hint last.
local function GroupRowTip(l)
    local leaderMember = l.members[ns.NameKey(l.leader)]
    local entry = GroupBlock(l)
    -- (an allied leader not checked yet, with no state of its own yet: said here, the guild known)
    local vouch = l.tag and ns.Vouch and ns.Vouch:GetState(l.leader)
    local tip = ns.PlayerTip.Lines(l.leader, { class = LeaderClass(l), level = leaderMember and leaderMember.level,
        tag = l.tag, crown = true, entry = entry })
    if vouch == "unverified" and not ns.Vouch:Describe(l.leader) then
        ns.PlayerTip.Block(tip, { format(L["Not checked yet: nobody from [%s] was online to confirm this player is a member."], l.tag) })
    end
    if not ns.IsMe(l.leader) then ns.PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
    return tip
end


-- A group with more spots than a row can draw (MAX_SLOTS), or a planned group: one count per
-- role instead, e.g. "[tank] 2/2  [healer] 1/4  [dps] 5/14   (8/20)". Taken counts the spots
-- filled, as the spots do. counts (a planned group's, Schedule:Counts): its backups and waiting
-- players after the roles, in place of the total.
local function CompactSpots(slots, counts)
    local want, have, taken = {}, {}, 0
    for _, s in ipairs(slots) do
        local role = s.role or "DAMAGER"
        want[role] = (want[role] or 0) + 1
        if s.person then
            have[role] = (have[role] or 0) + 1
            taken = taken + 1
        end
    end
    local parts = {}
    for _, role in ipairs(ns.Groups.ROLES) do
        local w = want[role] or 0
        if w > 0 then
            local h = have[role] or 0
            parts[#parts + 1] = ns.RoleIcon(role, 20) .. " " .. (h >= w and "|cff808080" or "|cffffffff") .. h .. "/" .. w .. "|r"
        end
    end
    if counts then return table.concat(parts, "  ") end -- (the badges follow: FillListingRow)
    return table.concat(parts, "  ") .. "   " .. (taken >= #slots and "|cff808080" or "|cffffffff") .. "(" .. taken .. "/" .. #slots .. ")|r"
end

local function FillListingRow(row, l)
    local slots = BuildSlots(l)
    local first
    row.fill:ClearAllPoints()
    row.backups:Hide()
    row.waiting:Hide()
    if #slots > MAX_SLOTS or l.scheduled then
        for _, slot in ipairs(row.slots) do slot:Hide() end
        local counts = l.scheduled and ns.Schedule:Counts(l.scheduled, l.start)
        -- Right to left: the waiting players, the backups, then the roles' counts.
        local right = row.rightMargin + 4
        local last
        for _, item in ipairs({ { row.waiting, counts and counts.waiting or 0 }, { row.backups, counts and counts.backup or 0 } }) do
            local badge, n = item[1], item[2]
            if n > 0 then
                badge:SetCount(n)
                badge:ClearAllPoints()
                badge:SetPoint("RIGHT", row, "RIGHT", -right, 0)
                badge:Show()
                right = right + badge:GetWidth() + 10
                last = last or badge
            end
        end
        row.fill:SetPoint("RIGHT", row, "RIGHT", -right, 0)
        row.fill:SetFontObject("GameFontHighlight")
        row.fill:SetText(CompactSpots(slots, counts))
        first = row.fill
    else
        local count, taken = RenderSlots(row.slots, l)
        -- Spots right-aligned before the button, "1/5" after them.
        for i, slot in ipairs(row.slots) do
            slot:ClearAllPoints()
            slot:SetPoint("RIGHT", row, "RIGHT", -(row.rightMargin + FILL_WIDTH + (count - i) * SLOT_STEP), 0)
        end
        first = row.slots[1]
        row.fill:SetPoint("LEFT", row.slots[math.max(1, count)], "RIGHT", 6, 0)
        row.fill:SetFontObject("GameFontHighlightSmall")
        row.fill:SetText(count > 0 and ((taken >= count and "|cff808080" or "|cffffffff") .. taken .. "/" .. count .. "|r") or "")
    end
    row.title:SetPoint("RIGHT", first, "LEFT", -12, 0)
    row.when:SetPoint("RIGHT", first, "LEFT", -12, 0)
    row.leader:SetPoint("RIGHT", first, "LEFT", -12, 0)
    row.note:SetPoint("RIGHT", first, "LEFT", -12, 0)

    -- (its icons, new players welcome...: after the title, in its tooltip)
    local icons = FlagIcons(l)
    row.title:SetText(DungeonTitle(l, true) .. (icons ~= "" and ("  " .. icons) or ""))
    -- A planned group's time on its own line under the title; the note under the last one.
    row.when:SetShown(l.scheduled ~= nil)
    row.when:SetText(l.scheduled and Planned.PlannedWhen(l) or "")
    local hasNote = l.note and l.note ~= ""
    row.note:SetShown(hasNote and true or false)
    row.note:SetText(hasNote and NoteLine(l.note) or "")
    row.note:ClearAllPoints()
    row.note:SetPoint("TOPLEFT", l.scheduled and row.when or row.title, "BOTTOMLEFT", 0, -4)
    row.note:SetPoint("RIGHT", first, "LEFT", -12, 0)
    -- The leader, with their favorite star (an allied one: their tag); me: "(you)" in green.
    row.leader:SetText(NameText(l.leader, LeaderClass(l), l.tag)
        .. (ns.IsMe(l.leader) and ("  |cff40ff40" .. L["(you)"] .. "|r") or ns.PlayerTip.Marks(l.leader)))
    -- (the tooltip read when shown: an allied leader's checked state changes while it's listed)
    row.tipLines = function() return GroupRowTip(l) end
    row.tipName = l.leader
end

-- The Group finder's rows share one layout (groups, available players, zone calls): 8 px above
-- the name, the second line 5 px under it in the normal font, 8 px under that; each small line
-- more (a planned group's time, a note) 16. ZonePage.RowHeight follows it.
local LISTING_ROW_HEIGHT = 50
local LISTING_LINE = 16 -- a planned group's time, a note: a line each
-- (a player's row: as a group's; one line: 8 px above and under the name)
local PLAYER_ROW, PLAYER_ROW_SHORT, TOGGLE_ROW, MESSAGE_ROW = LISTING_ROW_HEIGHT, 30, 40, 24

-- A group row's height: its time and its note add a line each.
local function ListingRowHeight(l)
    return LISTING_ROW_HEIGHT + (l.scheduled and LISTING_LINE or 0)
        + ((l.note and l.note ~= "") and LISTING_LINE or 0)
end

-- Member row: name, status, role (dropdown when editable). Invited and accepted players are in
-- the member list too (they take a spot): pendingStatus "invited" / "accepted", with the
-- leader's small buttons (cancel / remove, invite again).
-- canEdit(member) says if the role dropdown is shown; setRole(member, role) applies it;
-- canManage says if the leader's buttons show.
local function MemberRowInitializer(canEdit, setRole, canManage)
    return function(row, m)
        if not row.built then
            RowBackground(row)
            row.name = NewLabel(row)
            row.name:SetPoint("LEFT", 8, 0)
            row.nameHit = ns.PlayerTip.Hit(row, row.name)
            row.status = NewLabel(row, nil, "GameFontDisableSmall")
            row.status:SetPoint("LEFT", 270, 0)
            row.roleText = NewLabel(row)
            row.roleText:SetPoint("LEFT", 400, 0)
            -- Only the roles this player offered (or their class's roles when unknown).
            row.roleDropdown = NewRoleDropdown(row, 150,
                function() return row.member and row.member.role end,
                function(role) if row.member then setRole(row.member, role) end end,
                function() return row.member and row.member.class end,
                function(role) return ns.Groups:CanPlay(row.member, role) end)
            row.roleDropdown:SetPoint("LEFT", 394, 0)
            row.remove = NewIconButton(row, "remove", "")
            row.remove:SetPoint("RIGHT", -10, 0)
            row.remove:SetScript("OnClick", function() if row.member then ns.Groups:RemovePending(row.member.key) end end)
            row.again = NewIconButton(row, "again", L["Invite again"])
            row.again:SetPoint("RIGHT", row.remove, "LEFT", -8, 0)
            row.again:SetScript("OnClick", function() if row.member then ns.Groups:InviteAgain(row.member.key) end end)
            row.built = true
        end
        row.member = m
        row.name:SetText(NameText(m.name, m.class, m.tag or m.guest, m.newbie))
        row.nameHit:Set(m.name, { class = m.class, level = m.level, tag = m.tag },
            m.newbie and { ns.NewbieIcon(12) .. " |cff9fdf7f" .. L["New player"] .. "|r" } or nil)
        local pending = m.pendingStatus
        if pending == "invited" then
            row.status:SetText("|cffb0b0b0" .. L["Invited, no answer yet"] .. "|r")
        elseif pending == "accepted" then
            row.status:SetText("|cff20ff20" .. L["Accepted, on the way"] .. "|r")
        else
            row.status:SetText(m.statusText or "")
        end
        local editable = not pending and canEdit(m)
        row.roleDropdown:SetShown(editable)
        row.roleText:SetShown(not editable)
        if pending == "invited" and not m.role then
            row.roleText:SetText("")
        else
            row.roleText:SetText(m.role and RoleText(m.role) or ("|cff808080" .. L["Role unknown"] .. "|r"))
        end
        if editable then RefreshDropdown(row.roleDropdown) end
        local manage = pending ~= nil and canManage ~= nil and canManage(m)
        row.remove:SetShown(manage and true or false)
        row.again:SetShown(manage and pending == "accepted" or false)
        row.remove.tooltip = pending == "invited" and L["Cancel the invitation"] or L["Remove from the group"]
    end
end

-- "Accept as..." for a request: the roles they offered, the ones the group still needs first,
-- each with how many are missing; roles already full stay possible but say so.
local ROLE_ORDER = { TANK = 1, HEALER = 2, DAMAGER = 3 }

local function SortedOffer(p)
    local offered = ns.Groups.RoleList(p.roles or (p.role and { [p.role] = true }))
    if #offered == 0 then -- unknown (older version): the roles of their class
        for _, role in ipairs(ns.Groups.ROLES) do
            if ns.CanTakeRole(p.class, role) then offered[#offered + 1] = role end
        end
    end
    local mine = ns.Groups:GetMine()
    local missing = mine and ns.Groups:MissingRoles(mine) or {}
    table.sort(offered, function(a, b)
        local ma, mb = (missing[a] or 0) > 0, (missing[b] or 0) > 0
        if ma ~= mb then return ma end
        return ROLE_ORDER[a] < ROLE_ORDER[b]
    end)
    return offered, missing
end

local function AcceptMenu(owner, p)
    local offered, missing = SortedOffer(p)
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(format(L["Accept %s as..."], ClassColored(p.name, p.class)))
        for _, role in ipairs(offered) do
            local n = missing[role] or 0
            local hint = n > 0 and ("  |cff9fdf7f" .. format(L["%d missing"], n) .. "|r")
                or ("  |cff808080" .. L["already full"] .. "|r")
            root:CreateButton(RoleText(role) .. hint, function() ns.Groups:Accept(p.key, role) end)
        end
    end)
end

-- Accept a request: right away when they offered one role, otherwise "Accept as...". My group's
-- request rows and the request card (InviteCard.lua).
function UI.AcceptRequest(owner, p)
    local offered = SortedOffer(p)
    if #offered == 1 then
        ns.Groups:Accept(p.key, offered[1])
    else
        AcceptMenu(owner, p)
    end
end

local InitPlayerRow -- the Players page's row (defined with it, below); My group lists available players with it
local RoleIcons     -- role icons for a set of roles (defined with the Players page); the create form uses it too

-- Pending row, in the member list's columns: name (level and "new player" under it), status,
-- role(s), then the leader's buttons.
local function InitPendingRow(row, p)
    if not row.built then
        RowBackground(row)
        row.name = NewLabel(row)
        row.name:SetPoint("TOPLEFT", 8, -6)
        row.nameHit = ns.PlayerTip.Hit(row, row.name)
        row.detail = NewLabel(row, nil, "GameFontDisableSmall")
        row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 18, -3)
        -- A request's note, on its own line under that (the row is taller then).
        row.note = NewLabel(row, nil, "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", row.detail, "BOTTOMLEFT", 0, -4)
        row.note:SetWidth(360) -- (ends before the role icons)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        row.status = NewLabel(row, nil, "GameFontHighlightSmall")
        row.status:SetPoint("LEFT", 270, 0)
        -- Roles: one icon per role offered. For a request, clicking one accepts in that role.
        row.roleButtons = {}
        for i = 1, 3 do
            local b = CreateFrame("Button", nil, row)
            b:SetSize(22, 22)
            b:SetPoint("LEFT", 398 + (i - 1) * 28, 0)
            b.icon = b:CreateTexture(nil, "ARTWORK")
            b.icon:SetAllPoints()
            b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
            b:SetScript("OnEnter", function(self) ShowTooltip(self, self.tooltip) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row.roleButtons[i] = b
        end
        row.roleLabel = NewLabel(row)
        row.roleLabel:SetPoint("LEFT", row.roleButtons[1], "RIGHT", 6, 0)
        row.second = NewButton(row, L["Decline"], 90)
        row.second:SetPoint("RIGHT", -6, 0)
        row.first = NewButton(row, L["Accept"], 100)
        row.first:SetPoint("RIGHT", row.second, "LEFT", -4, 0)
        row.built = true
    end

    -- Allied players show their guild's tag, and "not checked yet" when nobody from that guild
    -- could confirm them ("disputed" when someone says they aren't in it). Read now: it changes.
    row.name:SetText(NameText(p.name, p.class, p.tag)
        .. (p.tag and ns.Vouch and ns.Vouch:Mark(p.name) or ""))
    local extra = {}
    if p.newbie then extra[#extra + 1] = ns.NewbieIcon(12) .. " |cff9fdf7f" .. L["New player"] .. "|r" end
    if p.status == "request" and p.note then extra[#extra + 1] = "|cffffd100" .. L["Note"] .. ":|r " .. p.note end
    row.nameHit:Set(p.name, { class = p.class, level = p.level, tag = p.tag }, extra)
    -- Under the name: level, and "new player" once, as words (a leader wants to know).
    local detail = {}
    if p.level then detail[#detail + 1] = format(L["Level %d"], p.level) end
    if p.newbie then detail[#detail + 1] = ns.NewbieIcon(12) .. " |cff9fdf7f" .. L["New player"] .. "|r" end
    row.detail:SetText(table.concat(detail, "   "))
    row.note:SetText(p.status == "request" and NoteLine(p.note) or "")

    if p.status == "request" then
        row.status:SetText("|cffffd100" .. L["Wants to join"] .. "|r")
    elseif p.status == "invited" then
        row.status:SetText("|cffb0b0b0" .. L["Invited, no answer yet"] .. "|r")
    else
        row.status:SetText("|cff20ff20" .. L["Accepted, on the way"] .. "|r")
    end

    -- A request: every role offered, the ones the group needs first (greyed when that role is
    -- full). Otherwise the role they'll take. One role also gets its name.
    local canAccept = p.readOnly ~= true and p.status == "request"
    local roles, missing = {}, {}
    if p.status == "request" then roles, missing = SortedOffer(p)
    elseif p.role then roles = { p.role } end
    for i, b in ipairs(row.roleButtons) do
        local role = roles[i]
        b:SetShown(role ~= nil)
        if role then
            SetRoleTexture(b.icon, role)
            local needed = p.status ~= "request" or (missing[role] or 0) > 0
            b.icon:SetDesaturated(not needed)
            b.icon:SetAlpha(needed and 1 or 0.6)
            b:EnableMouse(true)
            if canAccept then
                b.tooltip = { RoleText(role), format(L["Click: accept as %s"], ns.RoleLabel(role)) }
                b:SetScript("OnClick", function() ns.Groups:Accept(p.key, role) end)
            else
                b.tooltip = { RoleText(role) }
                b:SetScript("OnClick", nil)
            end
        end
    end
    row.roleLabel:SetText(#roles == 1 and ns.RoleLabel(roles[1]) or "")

    local key = p.key
    local leader = p.readOnly ~= true
    row.first:SetShown(leader and p.status ~= "invited")
    row.second:SetShown(leader)
    if not leader then return end
    if p.status == "request" then
        row.first:SetText(L["Accept"])
        row.first:SetScript("OnClick", function(button) UI.AcceptRequest(button, p) end)
        row.second:SetText(L["Decline"])
    elseif p.status == "invited" then
        row.second:SetText(L["Cancel"])
    else
        row.first:SetText(L["Invite again"])
        row.first:SetScript("OnClick", function() ns.Groups:InviteAgain(key) end)
        row.second:SetText(L["Remove"])
    end
    row.second:SetScript("OnClick", function() ns.Groups:RemovePending(key) end)
end

-- Groups tab --------------------------------------------------------------------------

-- Why I can't join or accept another group right now, or nil. My own group is listed: alone in
-- it, joining another group is fine (mine is removed once I'm accepted); with anyone else in it
-- (member, invited, request), remove it first. In a party outside the finder: leave it first,
-- the game won't let the leader invite me.
local function JoinBlocked()
    if ns.Groups:GetMine() then
        return not ns.Groups:IsAloneInMine() and L["Remove your group first."] or nil
    end
    if ns.InParty() then return L["Leave your party first."] end
    return nil
end

-- "Remove your group first", but nobody has joined it or is on the way: only players invited or
-- asking. Then the button stays: one click asks, removes it, and goes on.
local function CanRemoveMineFirst()
    return ns.Groups:GetMine() ~= nil and not ns.Groups:IsAloneInMine() and ns.Groups:OnlyPendingInMine()
end

-- The last step of joining or accepting, once the role and the note are chosen: send(), after
-- asking to remove my group when it's in the way. l: the group joined.
-- problem() says why it can't be sent any more
-- (the group filled up meanwhile...), or nil. Everything is read again at the click on Yes: my
-- group only goes when send() follows.
local function SendRemovingMine(l, question, problem, send)
    local why = problem()
    if not why and not CanRemoveMineFirst() then why = JoinBlocked() end
    if why then return ns.Print(why) end
    if not CanRemoveMineFirst() then return send() end
    local mineId = ns.Groups:GetMine().id
    if ns.Groups:IsLeaderAway(l) then
        question = question .. "\n\n|cffff9900" .. L["That group's leader is offline: nothing happens until they're back."] .. "|r"
    end
    ns.ConfirmDialog({
        kind = "removeMine",
        text = question .. "\n\n|cffb0b0b0" .. L["The players you invited and those who asked to join see it closed."] .. "|r",
        buttons = {
            { text = L["Yes"], onClick = function()
                local now = problem()
                if not now and not CanRemoveMineFirst() then now = JoinBlocked() end
                if now then return ns.Print(now) end
                if CanRemoveMineFirst() then
                    -- (another group than the one I was asked about: not that one)
                    if ns.Groups:GetMine().id ~= mineId then return ns.Print(L["Remove your group first."]) end
                    ns.Groups:Delist("to join another group")
                end
                send()
            end },
            { text = L["No"] },
        },
    })
end

-- Accept an invitation with the roles ticked at the top of the list: the one this group needs
-- most goes first, the leader can move me to another of them. Nothing ticked: ask.
local function AcceptInvitation(button, l)
    local function Reply(role, offered)
        SendRemovingMine(l, L["Remove your group and accept the invitation?"], function()
            return not ns.Groups:IsInvitedTo(l.id) and L["You're no longer invited to that group."] or nil
        end, function() ns.Groups:ReplyInvitation(l.id, true, role, offered) end)
    end
    local offered = ns.Groups:GetMyRoles()
    local missing = ns.Groups:MissingRoles(l)
    local first
    for _, role in ipairs(ns.Groups.ROLES) do
        if offered[role] and (missing[role] or 0) > 0 then first = role break end
    end
    first = first or ns.Groups.RoleList(offered)[1]
    if first then
        Reply(first, offered)
    else
        RoleMenu(button, L["Join as..."], RolesForMe(l, true), function(role) Reply(role) end)
    end
end

-- Send my request to join l. role: picked just now (it gets ticked at the top), or nil: the
-- ones ticked there. note: for the leader, or nil.
local function SendRequest(l, role, note)
    SendRemovingMine(l, L["Remove your group and ask to join?"], function()
        -- (the leader invited me while a window was open: they'd ignore a request)
        if ns.Groups:IsInvitedTo(l.id) then return L["You're invited to that group: answer the invitation instead."] end
        if not ns.Groups:TakesRequests(l.id) then return L["That group isn't looking for players any more."] end
        if not role and not next(ns.Groups:GetMyRoles()) then return L["Choose your roles at the top"] end
    end, function()
        if role then ns.Groups:SetMyRole(role, true) end
        ns.Groups:Apply(l.id, note)
    end)
end

-- Shift-click on Join: a short note for the leader, and the role when none is ticked at the top
-- (it gets ticked, as with Join as...), then Send.
local function JoinWithNote(l)
    local ticked = next(ns.Groups:GetMyRoles()) ~= nil
    local buttons = {}
    if ticked then
        buttons[1] = { text = L["Send"], onClick = function(note) SendRequest(l, nil, note) end }
    else
        for _, role in ipairs(RolesForMe(l, true)) do
            buttons[#buttons + 1] = { text = RoleText(role), onClick = function(note) SendRequest(l, role, note) end }
        end
    end
    buttons[#buttons + 1] = { text = L["Cancel"] }
    ns.ConfirmDialog({
        kind = "joinNote",
        text = format(L["Ask to join %s (%s)."], ns.Groups:Title(l), l.leader)
            .. (ticked and "" or ("\n" .. L["Choose your role: it gets ticked at the top."])),
        -- (Enter never picks a role)
        input = { placeholder = L["A note for the leader (optional)"], maxLetters = ns.Groups.REQUEST_NOTE_MAX,
            enter = ticked },
        buttons = buttons,
    })
end

-- Join: with the roles ticked at the top; none ticked, "Join as..." (the role picked gets ticked,
-- so the next Join is one click). shift: the note window instead.
local function Join(button, l, shift)
    if shift then return JoinWithNote(l) end
    if next(ns.Groups:GetMyRoles()) then return SendRequest(l) end
    RoleMenu(button, L["Join as..."], RolesForMe(l, true), function(role) SendRequest(l, role) end)
end

local function EnsureGroupRow(row)
    if not row.built then
        BuildListingRow(row, 116)
        row.button = NewButton(row, L["Join"], 100)
        row.button:SetPoint("RIGHT", -8, 0)
        row.button:SetMotionScriptsWhileDisabled(true)
        row.button:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
        row.button:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- Invitations: Accept, then Decline at the right end.
        row.decline = NewButton(row, L["Decline"], 100)
        row.decline:SetPoint("RIGHT", -8, 0)
        -- Status right above the button it explains.
        row.status = NewLabel(row, nil, "GameFontHighlightSmall")
        row.status:SetPoint("BOTTOMRIGHT", row.button, "TOPRIGHT", 0, 3)
        row.built = true
    end
end

-- A row with nothing to click: its status alone, in the button's place (not above a button that
-- isn't there).
function Planned.JustSay(row, l, text)
    row.button:Hide()
    row.status:ClearAllPoints()
    row.status:SetPoint("RIGHT", row.button, "RIGHT", 0, 0)
    row.status:SetText(text)
    -- Wider than the button ("Vous êtes dans ce groupe"): the spots move left to make room.
    local width = math.ceil(row.status:GetStringWidth())
    if width > row.button:GetWidth() then
        row.rightMargin = width + 16 + 8
        FillListingRow(row, l)
    end
end

local function InitGroupRow(row, l, invite)
    EnsureGroupRow(row)
    local reply = ns.Groups:GetInviteReply(l.id)
    local asInvite = invite and reply ~= "declined"
    row.rightMargin = (asInvite and reply ~= "accepted") and 216 or 116
    row.button:ClearAllPoints()
    if asInvite and reply ~= "accepted" then
        row.button:SetPoint("RIGHT", row.decline, "LEFT", -6, 0)
    else
        row.button:SetPoint("RIGHT", -8, 0)
    end
    FillListingRow(row, l)
    row.status:SetText("")
    row.status:ClearAllPoints()
    row.status:SetPoint("BOTTOMRIGHT", row.button, "TOPRIGHT", 0, 3)
    row.button:Show()
    row.button:Enable()
    row.button.tooltip = nil
    row.button:SetScript("OnClick", nil)
    row.decline:Hide()

    if ns.Groups:IsMine(l) then
        -- (a shortcut to it, green like the My group button at the top)
        row.button:SetText("|cff20ff20" .. L["Your group"] .. "|r")
        row.button:SetScript("OnClick", function() UI:ShowPage("mygroup") end)
        return
    end

    if asInvite then
        if reply == "accepted" then
            Planned.JustSay(row, l, "|cff20ff20" .. L["Accepted: the leader will invite you"] .. "|r")
            return
        end
        row.button:SetText(L["Accept"])
        row.decline:SetText(L["Decline"])
        row.decline:Show()
        row.decline:SetScript("OnClick", function() ns.Groups:ReplyInvitation(l.id, false) end)
        -- (the status over both buttons, at the row's right end)
        row.status:ClearAllPoints()
        row.status:SetPoint("BOTTOMRIGHT", row.decline, "TOPRIGHT", 0, 3)
        local blocked = JoinBlocked()
        if blocked and CanRemoveMineFirst() then
            row.button.tooltip = { L["Accept"], "|cffff9900" .. L["Asks first: your group is removed, then you accept."] .. "|r" }
            row.button:SetScript("OnClick", function(button) AcceptInvitation(button, l) end)
        elseif blocked then
            row.button:Disable()
            row.button.tooltip = { L["Accept"], "|cffff4040" .. blocked .. "|r" }
            row.status:SetText("|cffff9900" .. blocked .. "|r")
        else
            row.button:SetScript("OnClick", function(button) AcceptInvitation(button, l) end)
            if ns.Groups:GetMine() then
                row.button.tooltip = { L["Accept"], "|cffff9900" .. L["Your group will be removed if you're accepted."] .. "|r" }
            end
        end
        return
    end

    if ns.Groups:IsInvolved(l) then
        -- (the green My group button at the top right of the list goes there)
        Planned.JustSay(row, l, "|cff20ff20" .. L["You're in this group"] .. "|r")
        return
    end

    local app = ns.Groups:GetApplication(l.id)
    if app and app.status == "pending" then
        -- Received: the leader's addon has it. Not yet and they're offline: it waits for them.
        if app.acked then
            row.status:SetText("|cffffd100" .. L["Request received"] .. "|r")
        elseif ns.Groups:IsLeaderAway(l) then
            row.status:SetText("|cffff9900" .. L["Request waiting: leader offline"] .. "|r")
        else
            row.status:SetText("|cffffd100" .. L["Request sent"] .. "|r")
        end
        row.button:SetText(L["Cancel"])
        row.button:SetScript("OnClick", function() ns.Groups:CancelApply(l.id) end)
        return
    end
    if app and app.status == "declined" then
        row.status:SetText("|cffff4040" .. L["Declined"] .. "|r")
    elseif app and app.status == "expired" then
        row.status:SetText("|cff808080" .. L["No answer"] .. "|r")
    end
    local state = ns.Groups:GetState(l)
    row.button:SetText(L["Join"])
    if state == "running" or state == "full" then
        -- Nothing to do with it: no greyed-out button. (The state is after the title: only what
        -- became of my request is said here.)
        Planned.JustSay(row, l, row.status:GetText() or "")
    elseif JoinBlocked() and not CanRemoveMineFirst() then
        row.button:Disable()
        row.button.tooltip = { L["Join"], "|cffff4040" .. JoinBlocked() .. "|r" }
    else
        -- No role ticked at the top: Join asks for one. Shift-click: a note for the leader.
        local tip = { L["Join"] }
        if not next(ns.Groups:GetMyRoles()) then tip[#tip + 1] = L["No role ticked at the top: you choose one now, and it gets ticked."] end
        tip[#tip + 1] = L["Shift-click: add a note for the leader."]
        row.button.tooltip = tip
        row.button:SetScript("OnClick", function(button) Join(button, l, IsShiftKeyDown()) end)
        -- (what happens to my group: in the tooltip, not on the row)
        if CanRemoveMineFirst() then
            tip[#tip + 1] = "|cffff9900" .. L["Asks first: your group is removed, then your request is sent."] .. "|r"
        elseif ns.Groups:GetMine() then
            tip[#tip + 1] = "|cffff9900" .. L["Your group will be removed if you're accepted."] .. "|r"
        end
        if ns.Groups:IsLeaderAway(l) then
            -- A request still works: it's sent again when they're back.
            row.status:SetText("|cff808080" .. L["Leader offline"] .. "|r")
        end
    end
end

-- A planned group's row (Browse, Planned part): when it starts, my place in it, and what I can do:
-- sign up (with the roles ticked at the top), withdraw, say I'm still coming at a new time. The
-- leader's Manage opens the group's page.
local function LeaderOffline(l)
    local m = ns.Guild:GetMember(l.leader)
    return m ~= nil and m.online == false
end

function Planned.KnownOffline(name)
    local m = ns.Guild:GetMember(name)
    return m ~= nil and m.online == false
end

-- Already in a planned group close to this start (me, or one of my characters): asked first.
function Planned.AskOverlap(start, exceptId, go, rep, dungeon)
    local other, alt = ns.Schedule:Overlap(start, exceptId, rep, dungeon)
    if not other then
        go()
        return
    end
    local text = format(L["You're already in a planned group close to that time: %s, %s."],
        ns.Groups:Title(ns.Schedule:AsListing(other)),
        ns.Schedule:IsWeekly(other) and Planned.PlannedEvery(other) or ns.Clock.When(ns.Schedule:When(other)))
    if alt then text = text .. " " .. format(L["(with %s)"], alt) end
    ns.ConfirmDialog({ kind = "plannedOverlap", text = text .. "\n\n" .. L["Go on anyway?"],
        buttons = {
            { text = L["Go on"], onClick = go },
            { text = L["Cancel"] },
        } })
end

function Planned.InitPlannedRow(row, l, rec)
    EnsureGroupRow(row)
    local S = ns.Schedule
    local state = S:MyState(rec)
    local mine = S:MySignup(rec.id)
    local resent = state == "retime" and mine and mine.op == "join" and not mine.acked
    local due = not l.cancelled and GetServerTime() >= l.start
    -- (two buttons: "I'm coming" and Withdraw after a new time; a weekly group's "Not this week")
    local weeklyIn = state == "accepted" and l.weekly and not l.cancelled and not due
    local two = (state == "retime" and not resent and not l.cancelled) or weeklyIn
    row.rightMargin = two and 216 or 116
    row.button:ClearAllPoints()
    if two then row.button:SetPoint("RIGHT", row.decline, "LEFT", -6, 0) else row.button:SetPoint("RIGHT", -8, 0) end
    FillListingRow(row, l)
    row.status:ClearAllPoints()
    -- (two buttons: the status over both, at the row's right end)
    row.status:SetPoint("BOTTOMRIGHT", two and row.decline or row.button, "TOPRIGHT", 0, 3)
    row.status:SetText("")
    row.button:Show()
    row.button:Enable()
    row.button.tooltip = nil
    row.button:SetScript("OnClick", nil)
    row.decline:Hide()
    local function Say(text) row.status:SetText(text) end
    local function Withdraw() S:Withdraw(rec.id) end

    if state == "leader" then
        if l.cancelled then
            Planned.JustSay(row, l, "|cffff4040" .. L["Cancelled"] .. "|r")
            return
        end
        if due then
            Say("|cffff9900" .. L["Starts now"] .. "|r")
            row.button:SetText(L["Start now"])
            row.button.tooltip = { L["Start now"], L["Lists the group now and invites the accepted players."] }
            row.button:SetScript("OnClick", function() UI:StartPlanned(rec.id) end)
            return
        end
        Say("|cff20ff20" .. L["Your group"] .. "|r")
        row.button:SetText(L["Manage"])
        row.button:SetScript("OnClick", function() UI:ShowPlanned(rec.id) end)
        return
    end
    if l.cancelled then
        Planned.JustSay(row, l, "|cffff4040" .. L["Cancelled"] .. "|r")
        return
    end
    -- Its time has come and the leader hasn't started it: waiting, or (leader offline, or 5 min
    -- late) a player accepted can take the lead.
    if due and (state == "accepted" or (state == "retime" and S:RosterStatus(rec) == "accepted")) then
        Say("|cffff9900" .. L["Starts now: waiting for the leader"] .. "|r")
        local at = S:TakeLeadAt(rec, Planned.KnownOffline)
        if at and GetServerTime() >= at then
            row.button:SetText(L["Take the lead"])
            row.button.tooltip = { L["Take the lead"], L["The leader hasn't started it: list the group yourself and invite the accepted players."] }
            row.button:SetScript("OnClick", function()
                ns.ConfirmDialog({ kind = "takeLead",
                    text = format(L["Take the lead of %s? You list the group and the accepted players are invited."], ns.Groups:Title(l)),
                    buttons = {
                        { text = L["Take the lead"], onClick = function() UI:StartPlanned(rec.id) end },
                        { text = L["Cancel"] },
                    } })
            end)
        else
            row.button:SetText(L["Withdraw"])
            row.button:SetScript("OnClick", Withdraw)
        end
        return
    end
    if state == "retime" then
        if resent then
            Say("|cffb0b0b0" .. (LeaderOffline(l) and L["Sign-up waiting: leader offline"] or L["Sign-up sent"]) .. "|r")
            row.button:SetText(L["Withdraw"])
            row.button:SetScript("OnClick", Withdraw)
            return
        end
        Say("|cffff9900" .. L["Changed: still coming?"] .. "|r")
        row.button:SetText(L["I'm coming"])
        row.button.tooltip = { L["I'm coming"], L["The day, time or dungeon changed. Tell the leader you're still coming."] }
        row.button:SetScript("OnClick", function()
            local roles = mine and mine.roles or ns.Groups.RoleList(ns.Groups:GetMyRoles())
            S:SignUp(rec.id, roles, MyClass(), UnitLevel("player"))
        end)
        row.decline:SetText(L["Withdraw"])
        row.decline:SetScript("OnClick", Withdraw)
        row.decline:Show()
        return
    end
    if state == "full" then
        -- (sent again on its own: taken once there's room)
        Say("|cffff9900" .. L["Group full: sign-up not taken yet"] .. "|r")
        row.button:SetText(L["Withdraw"])
        row.button:SetScript("OnClick", Withdraw)
        return
    end
    if state == "accepted" or state == "backup" or state == "waiting" or state == "sending" then
        if state == "accepted" then
            local role
            local myKey = ns.NameKey(ns.FullName("player"))
            for _, e in ipairs(rec.cur.d.roster or {}) do
                if ns.NameKey(e.n) == myKey then role = e.r end
            end
            Say("|cff20ff20" .. (role and format(L["Accepted as %s"], ns.RoleLabel(role)) or L["Accepted"]) .. "|r")
        elseif state == "backup" then
            Say("|cffffd100" .. L["Backup"] .. "|r")
        elseif state == "waiting" then
            Say("|cffffd100" .. L["Signed up"] .. "|r")
        else
            Say("|cffb0b0b0" .. (LeaderOffline(l) and L["Sign-up waiting: leader offline"] or L["Sign-up sent"]) .. "|r")
        end
        if weeklyIn then
            -- A regular of a weekly group: out for the next date only, or coming after all.
            local out = S:IsOut(rec, l.start)
            if out then Say("|cffff9900" .. format(L["Not coming %s"], ns.Clock.DayText(l.start)) .. "|r") end
            row.button:SetText(out and L["I'm coming"] or L["Not this week"])
            row.button.tooltip = out and { L["I'm coming"], L["Tell the leader you're coming on this date after all."] }
                or { L["Not this week"], L["You can't come on this date only: you stay in the group for the next ones."] }
            row.button:SetScript("OnClick", function() S:SetOut(rec.id, l.start, not out) end)
            row.decline:SetText(L["Withdraw"])
            row.decline:SetScript("OnClick", Withdraw)
            row.decline:Show()
            return
        end
        row.button:SetText(L["Withdraw"])
        row.button:SetScript("OnClick", Withdraw)
        return
    end
    if state == "declined" then
        Planned.JustSay(row, l, "|cffff4040" .. L["Declined"] .. "|r")
        return
    end
    if state == "leaving" then
        Planned.JustSay(row, l, "|cff808080" .. L["Withdrawing..."] .. "|r")
        return
    end
    -- Not signed up: with the roles ticked at the top of the list.
    row.button:SetText(L["Sign up"])
    local roles = ns.Groups.RoleList(ns.Groups:GetMyRoles())
    if #roles == 0 then
        Say("|cff808080" .. L["Choose your roles at the top"] .. "|r")
        row.button:Disable()
        return
    end
    row.button.tooltip = { L["Sign up"], L["The leader sees your roles and chooses who comes. Until it starts, you can still join other groups."] }
    row.button:SetScript("OnClick", function()
        local d = rec.cur.d
        Planned.AskOverlap(d.rep and d.start or l.start, rec.id, function() S:SignUp(rec.id, roles, MyClass(), UnitLevel("player")) end,
            d.rep, d.dungeon)
    end)
    -- One of my other characters is in it.
    local alt, how = S:AltIn(rec)
    if alt then
        Say("|cffb0b0b0" .. format(how == "leader" and L["Led by your character %s"] or L["Signed up with %s"], alt) .. "|r")
    end
end

-- Browse list rows: a group, an invitation (gold frame), or a line that starts a part of the
-- list ("You're invited", "In progress or full"). Groups in progress or full are dimmed, and
-- come back to full brightness under the mouse.
local SEPARATOR_HEIGHT = 30
local DIMMED = 0.45

local function DimOnHover(self)
    self.body:SetAlpha(self:IsMouseOver() and 1 or DIMMED)
end

local function InitBrowseRow(row, data)
    if not row.body then
        row.body = CreateFrame("Frame", nil, row)
        row.body:SetAllPoints()
        row.gold = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.gold:SetPoint("TOPLEFT", 0, 1)
        row.gold:SetPoint("BOTTOMRIGHT", 0, -1)
        BoxBackdrop(row.gold, { 1, 0.82, 0, 0.07 }, { 1, 0.82, 0, 1 })
        row.gold:SetFrameLevel(math.max(0, row.body:GetFrameLevel() - 1))
        row.sep = CreateFrame("Button", nil, row)
        row.sep:SetAllPoints()
        -- (on the press: the list is rebuilt on each message heard, and a rebuild between the
        -- press and the release loses the click; the same for every folding header)
        row.sep:RegisterForClicks("LeftButtonDown")
        row.sep:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        row.sep.text = NewLabel(row.sep, nil, "GameFontNormal")
        row.sep.text:SetPoint("BOTTOMLEFT", 8, 6)
        local line = row.sep:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("LEFT", row.sep.text, "RIGHT", 10, 0)
        line:SetPoint("RIGHT", row.sep, "RIGHT", -8, 0)
    end
    if data.separator then
        row.body:Hide()
        row.gold:Hide()
        row.sep:Show()
        -- A part of the list that folds ("In progress or full"): the game's +/- icon, a click.
        if data.onClick then
            row.sep.text:SetText((data.open and "|TInterface\\Buttons\\UI-MinusButton-Up:16:16|t "
                or "|TInterface\\Buttons\\UI-PlusButton-Up:16:16|t ") .. data.text)
        else
            row.sep.text:SetText(data.text)
        end
        row.sep:EnableMouse(data.onClick ~= nil)
        row.sep:SetScript("OnClick", data.onClick)
        row:SetScript("OnUpdate", nil)
        return
    end
    row.sep:Hide()
    row.body:Show()
    row.gold:SetShown(data.invite == true)
    if data.planned then
        Planned.InitPlannedRow(row.body, data.listing, data.planned)
    else
        InitGroupRow(row.body, data.listing, data.invite)
    end
    row.body:SetAlpha(data.dim and DIMMED or 1)
    row:SetScript("OnUpdate", data.dim and DimOnHover or nil)
    -- The group the chat's [View] link points to: a gold glow that pulses a few times.
    local focused = UI.focusGroup and data.listing.id == UI.focusGroup.id
    if focused and GetTime() < UI.focusGroup.flashUntil then
        if not row.flash then
            row.flash = row:CreateTexture(nil, "OVERLAY")
            row.flash:SetAllPoints()
            row.flash:SetColorTexture(1, 0.82, 0, 1)
            row.flash:SetBlendMode("ADD")
            row.flash:SetAlpha(0)
            row.flashAnim = row.flash:CreateAnimationGroup()
            local pulse = row.flashAnim:CreateAnimation("Alpha")
            pulse:SetFromAlpha(0)
            pulse:SetToAlpha(0.3)
            pulse:SetDuration(0.45)
            row.flashAnim:SetLooping("BOUNCE")
        end
        row.flash:Show()
        if not row.flashAnim:IsPlaying() then row.flashAnim:Play() end
    elseif row.flash then
        row.flashAnim:Stop()
        row.flash:Hide()
    end
end

local function BrowseRowHeight(data)
    -- (no listing: the fixed height asked of an empty row when the game can't size each row)
    return data.separator and SEPARATOR_HEIGHT or (data.listing and ListingRowHeight(data.listing))
        or LISTING_ROW_HEIGHT
end

-- A row of buttons that work as one switch: the chosen one stays lit. choices: { text, value };
-- get() returns the chosen value, set(value) picks one. width: each button's, or nil: each as
-- wide as its text (in any language; again on each Update, for a text changed meanwhile).
local function NewSwitch(parent, width, choices, get, set)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize((width or 80) * #choices, 22)
    s.buttons = {}
    for i, choice in ipairs(choices) do
        local b = NewButton(s, choice.text, width or 80, 22)
        b:SetPoint("LEFT", (i - 1) * (width or 80), 0)
        b.value = choice.value
        b:SetScript("OnClick", function() set(choice.value) end)
        if choice.tip then
            b:SetScript("OnEnter", function(self) ShowTooltip(self, { choice.text, choice.tip }) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        s.buttons[i] = b
    end
    function s:Layout()
        if width then return end
        local x = 0
        for _, b in ipairs(self.buttons) do
            local w = math.max(56, math.ceil(b:GetFontString():GetStringWidth() or 0) + 24)
            b:SetWidth(w)
            b:ClearAllPoints()
            b:SetPoint("LEFT", x, 0)
            x = x + w
        end
        self:SetWidth(x)
    end
    s:Layout()
    function s:Update()
        self:Layout()
        local value = get()
        for _, b in ipairs(self.buttons) do
            if b.value == value then
                b:LockHighlight()
                b:GetFontString():SetTextColor(1, 1, 1)
            else
                b:UnlockHighlight()
                b:GetFontString():SetTextColor(1, 0.82, 0)
            end
        end
    end
    return s
end

-- Availability page (Groups, next to My group): everything leaders will see, chosen first,
-- then started in one click. Roles (the same as the roles bar), dungeons (any at my level, or
-- a list), duration, note, and a preview of my row. Already available: the same page saves
-- the changes, or stops.

-- What an available player wants, by kind (dungeons, raids, battlegrounds, activities, in
-- that order; only the kinds they want): { kind, name, keys }, keys sorted by name, or
-- "any" ("any dungeon", at their level) for a kind they want any of. dungeons: a set of keys;
-- any: a set of kinds (Players.AnyOf).
local AVAIL_ANY = { dungeons = L["any dungeon"], raids = L["any raid"], battlegrounds = L["any battleground"],
    activities = L["any activity"] }
local AVAIL_KIND = { dungeons = L["Dungeons"], raids = L["Raids"], battlegrounds = L["Battlegrounds"],
    activities = L["Activities"] }
local function WantedByKind(dungeons, any)
    local byKind = {}
    for key in pairs(dungeons or {}) do
        local kind = ns.Groups.KindOf(key)
        byKind[kind] = byKind[kind] or {}
        table.insert(byKind[kind], key)
    end
    local out = {}
    for _, kind in ipairs(ns.Players.KINDS) do
        local keys = byKind[kind]
        if any and any[kind] then
            out[#out + 1] = { kind = kind, any = true }
        elseif keys then
            table.sort(keys, function(a, b) return ns.KindName(a) < ns.KindName(b) end)
            out[#out + 1] = { kind = kind, keys = keys }
        end
    end
    return out
end

-- Up to two names, then "+2 more".
local function TwoAndMore(names)
    if #names <= 2 then return table.concat(names, ", ") end
    local more = #names - 2
    return names[1] .. ", " .. names[2] .. " " .. (more == 1 and L["+1 more"] or format(L["+%d more"], more))
end

-- The same, short enough for one line: each kind's one choice by name ("any dungeon", "Quests"),
-- a kind with more as its count ("Dungeons (3)"); the activity zones after the activities
-- ("Quests - Desolace"). zones: nil for none.
local function DungeonsShort(dungeons, any, zones)
    local parts = {}
    for _, w in ipairs(WantedByKind(dungeons, any)) do
        local text
        if w.any then text = AVAIL_ANY[w.kind]
        elseif #w.keys == 1 then text = ns.KindName(w.keys[1])
        else text = AVAIL_KIND[w.kind] .. " (" .. #w.keys .. ")" end
        if w.kind == "activities" and zones and #zones > 0 then
            text = text .. " |cffbfbfbf– " .. TwoAndMore(zones) .. "|r|cff9fdf7f"
        end
        parts[#parts + 1] = text
    end
    return table.concat(parts, ", ")
end

-- The zones a player chose for their activities, by name: a list, or nil when they chose none
-- (or no activity: the zones are only for activities).
local function ZoneNames(dungeons, any, zones)
    if not zones or not next(zones) then return nil end
    local activity = any ~= nil and any.activities == true
    for key in pairs(dungeons or {}) do if ns.IsActivity(key) then activity = true break end end
    if not activity then return nil end
    local names = {}
    for id in pairs(zones) do names[#names + 1] = ns.ZoneName(id) or tostring(id) end
    table.sort(names)
    return names
end

-- The second line of a player in the Players list: roles, dungeons (short), zones, note.
local function AvailDetail(roles, dungeons, any, zones)
    local icons = ""
    for _, role in ipairs(ns.Groups.ROLES) do
        if roles and roles[role] then icons = icons .. ns.RoleIcon(role) .. " " end
    end
    return icons .. "|cff9fdf7f" .. DungeonsShort(dungeons, any, ZoneNames(dungeons, any, zones)) .. "|r"
end


-- Why I can't be available while in a party, said for where I am: leading my posted group,
-- in someone's group of the finder, or just in a party. onList: the Availability list (where
-- my posted group's fitting players show below).
local function InPartyText(onList)
    local mine = ns.Groups:GetMine()
    if mine then
        return onList and format(L["Your group is posted (%s): the available players who fit it are below."], ns.Groups:Title(mine))
            or format(L["Your group is posted (%s): no need to be available."], ns.Groups:Title(mine))
    end
    local joined = ns.Groups:GetJoined()
    if joined then
        return format(L["You're in %s's group (%s)."], joined.leader, ns.Groups:Title(joined))
    end
    return L["You're in a party: post a group for your party instead."]
end

-- Tooltip lines with everything: roles, what they want by kind (a title, its choices close
-- under it, an empty line before the next; the activities start with their zones), the note.
-- No title: the lines go under the player's own (PlayerTip.Block). A dungeon with its name in
-- the other languages stays on one line (nowrap).
local function AvailTooltip(roles, dungeons, any, note, zones)
    local lines = { spaced = true, nowrap = {} }
    local roleNames = {}
    for _, role in ipairs(ns.Groups.ROLES) do
        if roles and roles[role] then roleNames[#roleNames + 1] = ns.RoleIcon(role) .. " " .. ns.RoleLabel(role) end
    end
    if #roleNames > 0 then lines[#lines + 1] = table.concat(roleNames, "   ") end
    for _, w in ipairs(WantedByKind(dungeons, any)) do
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = "|cffffd100" .. AVAIL_KIND[w.kind] .. ":|r"
        local names = w.kind == "activities" and ZoneNames(dungeons, any, zones)
        if names then
            lines[#lines + 1] = "|cffbfbfbf" .. format(L["Zones: %s"], table.concat(names, ", ")) .. "|r"
        end
        if w.any then lines[#lines + 1] = "|cff9fdf7f" .. (AVAIL_ANY[w.kind]:gsub("^%l", string.upper)) .. "|r" end
        for _, key in ipairs(w.keys or {}) do
            -- With the name in the other languages switched on in Options: on the same line, or
            -- the list would look like twice as many dungeons.
            local both = { ns.KindName(key), unpack(ns.DungeonOtherNames(key)) }
            local entrance = ns.DungeonEntrance(ns.DungeonByKey(key))
            lines[#lines + 1] = "|cff9fdf7f" .. table.concat(both, " / ") .. "|r" .. (entrance and ("  " .. entrance) or "")
            lines.nowrap[#lines] = true
        end
    end
    if note and strtrim(note) ~= "" then
        if #lines > 0 then lines[#lines + 1] = "" end
        lines[#lines + 1] = "\"" .. strtrim(note) .. "\""
    end
    return lines
end

local function NewRadio(parent, text, onClick)
    local b = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
    b:SetSize(18, 18)
    local label = b.text or b.Text
    if not label then
        label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", b, "RIGHT", 4, 0)
    end
    label:SetFontObject(GameFontHighlight)
    label:SetText(text)
    b:SetHitRectInsets(0, -(label:GetStringWidth() + 6), 0, 0)
    b:SetScript("OnClick", onClick)
    b.label = label
    return b
end

-- parent: the Availability page; onDone() goes back to its list (after Save, Stop or Back).
local function BuildAvailabilityForm(parent, onDone)
    local P = ns.Players
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints()
    f:Hide()
    local inner = f
    local back = NewButton(f, L["Back"], 110)
    back:SetPoint("TOPRIGHT", -2, -4)
    back:SetScript("OnClick", function() onDone() end)
    NewPageTitle(f, L["I'm available"], { L["I'm available"],
        L["Tell the guild you want a group: leaders see your roles and the dungeons you want, and can invite you."] })
    -- Where I'm at, under the title.
    f.status = NewLabel(f, "", "GameFontHighlight")
    f.status:SetPoint("TOPLEFT", 8, -38)
    f.status:SetPoint("RIGHT", f, "RIGHT", -8, 0)
    f.status:SetJustifyH("LEFT")
    local TOP = -62  -- the form starts here
    local LEFT = 110 -- x of the input column

    local draft -- { roles = {}, any = bool, dungeons = {}, duration, note }

    -- Roles
    NewLabel(inner, L["Roles"]):SetPoint("TOPLEFT", 8, TOP - 18)
    f.roleButtons = {}
    for i, role in ipairs(ns.Groups.ROLES) do
        local button = NewRoleButton(inner, role, 36, function()
            draft.roles[role] = not draft.roles[role] or nil
            f:Refresh()
        end)
        button:SetPoint("TOPLEFT", LEFT + 6 + (i - 1) * 52, TOP - 6)
        f.roleButtons[role] = button
    end
    local rolesHint = NewLabel(inner, L["The same as the roles bar of the Group finder."], "GameFontDisableSmall")
    rolesHint:SetPoint("TOPLEFT", LEFT + 6 + 3 * 52 + 8, TOP - 20)

    -- Type: dungeons, raids, battlegrounds and activity types, each kind on its own (any mix of
    -- them): none, any (at my level: Players.AnyFitsKind), or the ones ticked in its list. A
    -- switch shows one kind at a time, each button saying its choice ("Raids (1)", "Donjons
    -- (tous)"), so the four show at a glance; under it, the kind's three choices, then its list.
    -- "Any" shows in the list what it takes (ticked, faded); ticking one there starts a list from
    -- that. draft.mode[kind]: "none", "any" or "list"; draft.dungeons keeps the ticks of every
    -- kind (only the "list" kinds' count).
    local KindOf = ns.Groups.KindOf
    local KIND_TEXT = {
        dungeons = { name = L["Dungeons"], anyName = L["Dungeons (any)"], none = L["None"], any = L["Any"],
            tip = L["Any dungeon at your level (not grey or red): the ones ticked in the list."] },
        raids = { name = L["Raids"], anyName = L["Raids (any)"], none = L["None"], any = L["Any"],
            tip = L["Any raid you can enter (level 60): the ones ticked in the list."] },
        battlegrounds = { name = L["Battlegrounds"], anyName = L["Battlegrounds (any)"], none = L["None"], any = L["Any"],
            tip = L["Any battleground open at your level: the ones ticked in the list."] },
        activities = { name = L["Activities"], anyName = L["Activities (any)"], none = L["None (activities)"],
            any = L["Any (activities)"], tip = L["Any type of activity, in the zones below (none: anywhere)."] },
    }
    NewLabel(inner, L["Type"]):SetPoint("TOPLEFT", 8, TOP - 62)
    f.kind = NewSwitch(inner, nil, {
        { text = KIND_TEXT.dungeons.name, value = "dungeons" },
        { text = KIND_TEXT.raids.name, value = "raids" },
        { text = KIND_TEXT.battlegrounds.name, value = "battlegrounds" },
        { text = KIND_TEXT.activities.name, value = "activities" },
    }, function() return f.tab end, function(kind) f.tab = kind f.rescroll = true f:Refresh() end)
    f.kind:SetPoint("TOPLEFT", LEFT, TOP - 58)

    -- Activities wanted and no zone chosen yet: my zone, once per opening of the form (its tag
    -- removes it: "none: anywhere"; not added again). Quests or farming are mostly where I am.
    local function PrefillZone()
        if draft.zonePrefilled or next(draft.zones) then return end
        draft.zonePrefilled = true
        local mine = ns.MyZone()
        if mine and ns.Zones[mine] and ns.ZoneName(mine) then draft.zones[mine] = true end
    end

    -- The shown kind's choice: none, any, or the list.
    local function SetMode(mode)
        draft.mode[f.tab] = mode
        if f.tab == "activities" and mode ~= "none" then PrefillZone() end
        f:Refresh()
    end
    f.modes = {
        NewRadio(inner, "", function() SetMode("none") end),
        NewRadio(inner, "", function() SetMode("any") end),
        NewRadio(inner, L["Chosen in the list"], function() SetMode("list") end),
    }
    f.modes[1].value, f.modes[2].value, f.modes[3].value = "none", "any", "list"
    f.modes[2]:SetScript("OnEnter", function(self)
        local from = not P.AnyOpen(f.tab, UnitLevel("player")) and P.KindMin(f.tab)
        ShowTooltip(self, { self.label:GetText(), KIND_TEXT[f.tab].tip,
            from and ("|cffff2020" .. format(L["None is open at your level: from level %d."], from) .. "|r") or nil })
    end)
    f.modes[2]:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function f:LayoutModes()
        local x = LEFT
        for i, b in ipairs(self.modes) do
            if i == 1 then b.label:SetText(KIND_TEXT[self.tab].none) end
            if i == 2 then
                b.label:SetText(KIND_TEXT[self.tab].any)
                local open = P.AnyOpen(self.tab, UnitLevel("player"))
                b:SetEnabled(open)
                b.label:SetFontObject(open and "GameFontHighlight" or "GameFontDisable")
            end
            local w = math.ceil(b.label:GetStringWidth() or 0)
            b:SetHitRectInsets(0, -(w + 6), 0, 0)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", x, TOP - 86)
            b:SetChecked(draft.mode[self.tab] == b.value)
            x = x + 18 + 4 + w + 22
        end
    end
    -- On the right: the kinds mix (each its own choice).
    f.mixHint = NewLabel(inner, L["Each kind has its own choice: mix them as you like."], "GameFontDisableSmall")
    f.mixHint:SetPoint("TOPRIGHT", inner, "TOPRIGHT", -24, TOP - 84)
    f.mixHint:SetWidth(210)
    f.mixHint:SetJustifyH("RIGHT")

    -- Is this one ticked: chosen in the list, or taken by "any" (at my level)?
    local function Ticked(key)
        local kind = KindOf(key)
        local mode = draft.mode[kind]
        if mode == "any" then return ns.CanEnter(key) and P.AnyFitsKind(kind, key, UnitLevel("player")) end
        return mode == "list" and draft.dungeons[key] == true
    end
    f.list = NewScrollList(inner, 22, function(row, d)
        if not row.built then
            row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            row.check:SetSize(22, 22)
            row.check:SetPoint("LEFT", 4, 0)
            NewDungeonLine(row, 30)
            row.check:SetHitRectInsets(0, -360, 0, 0)
            row.built = true
        end
        SetDungeonLine(row, d)
        if d.activity then row.name:SetText(ns.KindName(d.key)) end
        local ticked = Ticked(d.key)
        row.check:SetChecked(ticked)
        -- A raid or a battleground below its level: can't be ticked (the game won't let me in),
        -- says why.
        local open = ns.CanEnter(d.key)
        row.check:SetEnabled(open or ticked)
        row.check:SetMotionScriptsWhileDisabled(true)
        row.name:SetAlpha(open and 1 or 0.5)
        row.check:SetScript("OnEnter", function()
            if not open then
                ShowTooltip(row, { ns.DungeonLabel(d), format(d.bg and L["From level %d."] or L["Level %d only."], d.min) })
            else
                DungeonTip(row, d)
            end
        end)
        row.check:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.check:SetScript("OnClick", function(self)
            local kind = KindOf(d.key)
            if draft.mode[kind] ~= "list" then
                -- A list from what showed ticked: "any"'s ones, or none.
                local from = {}
                for _, e in ipairs(f:Choices()) do if Ticked(e.key) then from[e.key] = true end end
                for key in pairs(draft.dungeons) do if KindOf(key) == kind then draft.dungeons[key] = nil end end
                for key in pairs(from) do draft.dungeons[key] = true end
                draft.mode[kind] = "list"
            end
            draft.dungeons[d.key] = self:GetChecked() and true or nil
            if d.activity and self:GetChecked() then PrefillZone() end
            f:Refresh()
        end)
    end)
    f.list:SetPoint("TOPLEFT", LEFT + 16, TOP - 110)
    f.list:SetPoint("RIGHT", inner, "RIGHT", -24, 0)
    f.list:SetHeight(22 * 7)

    -- Activities tab, under its five types: the zones of my activities (none: anywhere). A field
    -- to add one (like the create form's zone field), then one tag per zone (a click removes it),
    -- as wide as its name: beside the field, then on the line under it.
    local ZONE_TOP = TOP - 110 - 22 * #ns.Activities - 6
    f.zoneLabel = NewLabel(inner, L["Zones"])
    f.zoneLabel:SetPoint("TOPLEFT", LEFT + 20, ZONE_TOP - 4)
    f.zoneAdd = NewZoneInput(inner, 220, function() return nil end, function(id)
        local n = 0
        for _ in pairs(draft.zones) do n = n + 1 end
        if n < P.ZONES_MAX then draft.zones[id] = true end
        f:Refresh()
    end, true)
    f.zoneAdd:SetPoint("TOPLEFT", LEFT + 80, ZONE_TOP)
    f.zonePlaceholder = SetPlaceholder(f.zoneAdd, L["Add a zone..."])
    f.zoneHint = NewLabel(inner, "", "GameFontDisableSmall")
    f.zoneHint:SetPoint("LEFT", f.zoneAdd, "RIGHT", 10, 0)
    f.zoneTags = {}
    for i = 1, P.ZONES_MAX do
        local tag = NewButton(inner, "", 100, 20)
        tag:SetNormalFontObject("GameFontHighlightSmall")
        tag:SetHighlightFontObject("GameFontHighlightSmall")
        tag:SetScript("OnClick", function(self)
            draft.zones[self.mapID] = nil
            f:Refresh()
        end)
        tag:SetScript("OnEnter", function(self)
            ShowTooltip(self, { ns.ZoneLabel(self.mapID) or "", L["Click: remove this zone."] })
        end)
        tag:SetScript("OnLeave", function() GameTooltip:Hide() end)
        f.zoneTags[i] = tag
    end

    function f:UpdateZones()
        local shown = self.tab == "activities"
        -- (The list leaves the zones' rows free: it would take their clicks.)
        self.list:SetHeight(22 * (shown and #ns.Activities or 7))
        self.zoneLabel:SetShown(shown)
        self.zoneAdd:SetShown(shown)
        self.zoneHint:SetShown(shown)
        local ids = {}
        for id in pairs(draft.zones) do ids[#ids + 1] = id end
        table.sort(ids, function(a, b) return (ns.ZoneName(a) or "") < (ns.ZoneName(b) or "") end)
        -- Two lines: beside the field, then under it (from the label).
        local right = (inner:GetWidth() or 700) - 24
        local lines = { { x = LEFT + 80 + 220 + 10, y = ZONE_TOP - 1 }, { x = LEFT + 20, y = ZONE_TOP - 26 } }
        local line = 1
        for i, tag in ipairs(self.zoneTags) do
            local id = ids[i]
            tag.mapID = id
            if id and shown then
                tag:SetText((ns.ZoneName(id) or tostring(id)) .. "  |cffff6060x|r")
                local width = math.ceil(tag:GetFontString():GetStringWidth()) + 24
                tag:SetWidth(width)
                if lines[line].x + width > right and line < #lines then line = line + 1 end
                tag:ClearAllPoints()
                tag:SetPoint("TOPLEFT", lines[line].x, lines[line].y)
                lines[line].x = lines[line].x + width + 4
            end
            tag:SetShown(id ~= nil and shown)
        end
        local full = #ids >= P.ZONES_MAX
        if full then self.zoneAdd:Disable() else self.zoneAdd:Enable() end
        self.zonePlaceholder:SetText(full and format(L["%d at most"], P.ZONES_MAX) or L["Add a zone..."])
        self.zoneHint:SetText(#ids == 0 and L["None: anywhere"] or "")
        local alpha = draft.mode.activities == "none" and 0.45 or 1
        for _, w in ipairs({ self.zoneLabel, self.zoneAdd, self.zoneHint }) do w:SetAlpha(alpha) end
    end

    -- Duration: one button per length, the chosen one lit.
    NewLabel(inner, L["Duration"]):SetPoint("TOPLEFT", 8, TOP - 280)
    f.durations = {}
    local previous
    for _, seconds in ipairs(P.DURATIONS) do
        -- "Until I log out" is too long for a button: "No time limit", the full words in its tooltip.
        local b = NewButton(inner, seconds == 0 and L["No time limit"] or P.DurationText(seconds), 64, 22)
        b:SetWidth(math.max(64, (b.GetTextWidth and b:GetTextWidth() or 60) + 28))
        if seconds == 0 then
            b:SetScript("OnEnter", function(self) ShowTooltip(self, { L["No time limit"], L["Until I log out"] }) end)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
        if previous then b:SetPoint("LEFT", previous, "RIGHT", 4, 0) else b:SetPoint("TOPLEFT", LEFT, TOP - 276) end
        b:SetScript("OnClick", function() draft.duration = seconds f:Refresh() end)
        b.seconds = seconds
        f.durations[#f.durations + 1] = b
        previous = b
    end

    -- Note
    NewLabel(inner, L["Note"]):SetPoint("TOPLEFT", 8, TOP - 316)
    f.note = NewInput(inner, 380, 80)
    f.note:SetPoint("TOPLEFT", LEFT + 4, TOP - 310)
    SetPlaceholder(f.note, L["Note (optional), e.g. quests in BFD"])
    f.note:HookScript("OnTextChanged", function(self, user) if user then draft.note = self:GetText() f:Refresh() end end)

    -- What leaders will see: my row as the Players page shows it (hover it for everything).
    NewLabel(inner, L["Leaders will see:"], "GameFontNormal"):SetPoint("TOPLEFT", 8, TOP - 350)
    local preview = CreateFrame("Frame", nil, inner)
    preview:SetPoint("TOPLEFT", 4, TOP - 368)
    preview:SetPoint("RIGHT", inner, "RIGHT", -4, 0)
    preview:SetHeight(PLAYER_ROW) -- (as a row in the Players list)
    RowBackground(preview)
    preview.name = NewLabel(preview)
    preview.name:SetPoint("TOPLEFT", 8, -8)
    preview.detail = NewLabel(preview, nil, "GameFontNormal")
    preview.detail:SetPoint("TOPLEFT", preview.name, "BOTTOMLEFT", 0, -5)
    preview.detail:SetPoint("RIGHT", preview, "RIGHT", -8, 0)
    preview.detail:SetJustifyH("LEFT")
    preview.detail:SetWordWrap(false)
    preview.note = NewLabel(preview, nil, "GameFontHighlightSmall")
    preview.note:SetPoint("TOPLEFT", preview.detail, "BOTTOMLEFT", 0, -4)
    preview.note:SetPoint("RIGHT", preview, "RIGHT", -8, 0)
    preview.note:SetJustifyH("LEFT")
    preview.note:SetWordWrap(false)
    preview:EnableMouse(true)
    preview:SetScript("OnEnter", function(self) ShowTooltip(self, self.tooltip) end)
    preview:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.preview = preview

    -- Bottom bar: what's left to do on the left, the main action on the right (like the
    -- create form).
    f.confirm = NewButton(inner, "", 180, 26)
    f.confirm:SetPoint("BOTTOMRIGHT", -2, 6)
    -- Greyed out: why, in its tooltip.
    f.confirm:SetMotionScriptsWhileDisabled(true)
    f.confirm:SetScript("OnEnter", function(self)
        -- (nothing changed: grey, as on My group; a reason: red)
        if self.why then ShowTooltip(self, { self:GetText(),
            (self.why == L["Nothing changed."] and "|cff999999" or "|cffff4040") .. self.why .. "|r" }) end
    end)
    f.confirm:SetScript("OnLeave", function() GameTooltip:Hide() end)
    f.second = NewButton(inner, "", 200, 26)
    f.second:SetPoint("RIGHT", f.confirm, "LEFT", -8, 0)
    f.message = NewLabel(inner, "", "GameFontHighlightSmall")
    f.message:SetPoint("LEFT", inner, "BOTTOMLEFT", 8, 19)
    f.message:SetPoint("RIGHT", f.second, "LEFT", -10, 0)
    f.message:SetJustifyH("RIGHT")

    -- The form starts from my saved choices each time the page opens (and after Save / Stop).
    function f:Load()
        local s = P.Settings()
        draft = { roles = CopyTable(ns.Groups:GetMyRoles()), dungeons = CopyTable(s.dungeons), zones = CopyTable(s.zones),
            duration = s.duration or P.DEFAULT_DURATION, note = s.note or "", mode = {} }
        for _, kind in ipairs(P.KINDS) do draft.mode[kind] = s.any[kind] and "any" or "none" end
        for key in pairs(draft.dungeons) do
            if draft.mode[KindOf(key)] == "none" then draft.mode[KindOf(key)] = "list" end
        end
        -- Opens on the first kind I want something of.
        self.tab = "dungeons"
        for i = #P.KINDS, 1, -1 do
            if draft.mode[P.KINDS[i]] ~= "none" then self.tab = P.KINDS[i] end
        end
        self.rescroll = true
        self.note:SetText(draft.note)
    end
    f:SetScript("OnShow", function(self) self:Load() end)

    -- The list: the dungeons, raids, battlegrounds or activity types (the switch's kind).
    function f:Choices()
        if self.tab == "activities" then return ns.Activities end
        local tab = self.tab
        return PickableDungeons(false, true, function(d) return KindOf(d.key) == tab end)
    end

    -- Changed from what I'm available for now (Save greyed otherwise).
    function f:Dirty(dungeons, any)
        local saved = P.Settings()
        local function Same(a, b)
            for k in pairs(a or {}) do if not (b and b[k]) then return false end end
            for k in pairs(b or {}) do if not (a and a[k]) then return false end end
            return true
        end
        local mine = ns.Groups:GetMyRoles()
        for _, role in ipairs(ns.Groups.ROLES) do
            if (draft.roles[role] == true) ~= (mine[role] == true) then return true end
        end
        -- (zones count only with an activity wanted: the confirm drops them otherwise)
        local activity = any.activities == true
        for key in pairs(dungeons) do if ns.IsActivity(key) then activity = true end end
        return not Same(dungeons, saved.dungeons) or not Same(any, saved.any)
            or not Same(activity and draft.zones or {}, saved.zones)
            or draft.duration ~= saved.duration or strtrim(draft.note or "") ~= (saved.note or "")
    end

    -- What I want, as Players.Apply takes it: the ticks of the "list" kinds, the "any" kinds.
    function f:Wanted()
        local dungeons, any = {}, {}
        for key in pairs(draft.dungeons) do
            if draft.mode[KindOf(key)] == "list" then dungeons[key] = true end
        end
        for kind, mode in pairs(draft.mode) do
            if mode == "any" then any[kind] = true end
        end
        return dungeons, any
    end

    -- The switch: each kind's name with its choice: "(any)", how many are ticked ("Raids (1)"),
    -- or nothing.
    function f:UpdateKinds()
        -- "Any" of a kind with none open at my level (raids below 60): none.
        for kind, mode in pairs(draft.mode) do
            if mode == "any" and not P.AnyOpen(kind, UnitLevel("player")) then draft.mode[kind] = "none" end
        end
        local dungeons = self:Wanted()
        local counts = { dungeons = 0, raids = 0, battlegrounds = 0, activities = 0 }
        for key in pairs(dungeons) do counts[KindOf(key)] = counts[KindOf(key)] + 1 end
        for _, b in ipairs(self.kind.buttons) do
            local n, t = counts[b.value], KIND_TEXT[b.value]
            b:SetText(draft.mode[b.value] == "any" and t.anyName or (t.name .. (n > 0 and (" (" .. n .. ")") or "")))
        end
        self.kind:Update()
        self:LayoutModes()
    end

    function f:Refresh()
        if not draft then self:Load() end
        local active = P:IsActive()
        local class = MyClass()
        if active then
            local left = P:Remaining()
            self.status:SetText("|cff20ff20" .. (left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"]) .. "|r"
                .. (P:IsPaused() and ("  |cffffd100" .. L["(paused: in a dungeon)"] .. "|r") or ""))
        else
            self.status:SetText("|cff808080" .. L["You're not available."] .. "|r")
        end
        for role, button in pairs(self.roleButtons) do
            button:SetAllowed(ns.CanTakeRole(class, role))
            button:SetChecked(draft.roles[role] == true)
        end
        local choices = self:Choices()
        SetListData(self.list, choices)
        -- Opened, or another kind: on the first one ticked, or the first green one.
        if self.rescroll then
            self.rescroll = nil
            ScrollToStart(self.list, choices, function(d) return d end, function(d) return Ticked(d.key) end)
        end
        self:UpdateKinds()
        self:UpdateZones()
        -- Not my own list (none, or what "any" takes): faded, still clickable (a tick starts one).
        self.list:SetAlpha(draft.mode[self.tab] == "list" and 1 or 0.45)
        for _, b in ipairs(self.durations) do
            if b.seconds == draft.duration then b:LockHighlight() else b:UnlockHighlight() end
        end

        -- Preview: the same two lines as in the Players list (and its tooltip with everything).
        local dungeons, any = self:Wanted()
        local me = ns.FullName("player")
        -- (as the row there: no level after the name; the player tooltip with what I'm available for)
        self.preview.name:SetText(NameText(me, class))
        self.preview.detail:SetText(AvailDetail(draft.roles, dungeons, any, draft.zones))
        local note = NoteLine(draft.note)
        self.preview.note:SetText(note or "")
        self.preview:SetHeight(PLAYER_ROW + (note and LISTING_LINE or 0))
        local tip = ns.PlayerTip.Lines(me, { class = class, level = UnitLevel("player") })
        local avail = AvailTooltip(draft.roles, dungeons, any, draft.note, draft.zones)
        self.preview.tooltip = ns.PlayerTip.Block(tip, avail)

        -- Buttons: start (or save), and stop while available.
        local why
        if not next(draft.roles) then
            why = L["Tick at least one role you can play first."]
        elseif not next(dungeons) and not next(any) then
            why = L["Choose something for at least one kind: any, or ticked in its list."]
        elseif not active and (ns.InParty() or ns.Groups:GetMine()) then
            why = InPartyText(false)
        elseif active and not self:Dirty(dungeons, any) then
            why = L["Nothing changed."] -- (greyed, as Save on My group)
        end
        -- Why the button is greyed out: in its tooltip. The bottom line is for errors only.
        self.message:SetText("")
        self.confirm.why = why
        self.confirm:SetText(active and L["Save"] or L["I'm available"])
        self.confirm:SetEnabled(why == nil)
        self.second:SetText(L["Remove my availability"]) -- like "Remove group" on My group
        self.second:SetShown(active)
    end

    f.confirm:SetScript("OnClick", function()
        local active = P:IsActive()
        local d = CopyTable(draft)
        d.dungeons, d.any = f:Wanted()
        -- (Zones are for activities: none wanted, none kept.)
        local activity = d.any.activities == true
        for key in pairs(d.dungeons) do if ns.IsActivity(key) then activity = true end end
        if not activity then wipe(d.zones) end
        local ok, err = P:Apply(d, not active)
        if ok then
            f:Load()
            onDone()
        elseif err then
            f.message:SetText("|cffff4040" .. err .. "|r")
        end
    end)
    f.second:SetScript("OnClick", function()
        P:Stop(L["You're no longer available."])
        f:Load()
        onDone()
    end)
    return f
end

local function AvailabilityTooltip(owner)
    local P = ns.Players
    local lines = { L["I'm available"],
        L["Tell the guild you want a group: leaders see your roles (ticked in the group list) and the dungeons you want, and can invite you."] }
    if not P:IsActive() and (ns.InParty() or ns.Groups:GetMine()) then
        -- Why the button is greyed out.
        lines[#lines + 1] = "|cffff4040" .. InPartyText(false) .. "|r"
    elseif P:IsPaused() then
        lines[#lines + 1] = "|cffffd100" .. L["Paused while you're in a dungeon."] .. "|r"
    end
    ShowTooltip(owner, lines)
end

-- Can I invite this player through La Taverne right now? Returns ok, reason.
local function CanInvite(entry)
    local mine = ns.Groups:GetMine()
    if not mine then return false, L["Post a group first: the invitation is for your group."] end
    if mine.members[entry.key] or (mine.pending[entry.key] and mine.pending[entry.key].status ~= "request") then
        return false, L["Already in your group or invited."]
    end
    if ns.Groups:CountTaken(mine) >= ns.Groups:GetSize(mine) then return false, L["Your group is full."] end
    return true
end

function RoleIcons(roles)
    local out = ""
    for _, role in ipairs(ns.Groups.ROLES) do
        if roles and roles[role] then out = out .. ns.RoleIcon(role) .. " " end
    end
    return out
end

-- Rows: a player, the "Players not looking for a group right now (n)" line that folds the rest,
-- or a message.
-- Section header rows get room above them (spacing before a section, none after it).

function InitPlayerRow(row, e)
    if not row.built then
        row.player = CreateFrame("Frame", nil, row)
        row.player:SetAllPoints()
        RowBackground(row.player)
        row.name = NewLabel(row.player)
        row.name:SetPoint("TOPLEFT", 8, -8)
        row.detail = NewLabel(row.player, nil, "GameFontNormal")
        row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
        row.detail:SetPoint("RIGHT", row.player, "RIGHT", -150, 0)
        row.detail:SetJustifyH("LEFT")
        row.detail:SetWordWrap(false)
        row.note = NewLabel(row.player, nil, "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", row.detail, "BOTTOMLEFT", 0, -4)
        row.note:SetPoint("RIGHT", row.player, "RIGHT", -150, 0)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        -- One hover area, the whole row (its buttons keep their own): the player's tooltip, what
        -- they're available for in it; right-click: favorite, whisper (PlayerTip.lua).
        ns.PlayerTip.Row(row.player)
        row.whisper = NewIconButton(row.player, "whisper", L["Whisper"], 22)
        row.whisper:SetPoint("RIGHT", -12, 0)
        row.invite = NewButton(row.player, L["Invite"], 90, 22)
        row.invite:SetPoint("RIGHT", row.whisper, "LEFT", -10, 0)
        row.invite:SetMotionScriptsWhileDisabled(true)
        row.invite:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- In the invite button's place for someone without the addon (it can't reach them).
        row.noAddon = NewLabel(row.player, L["Doesn't have La Taverne"], "GameFontDisableSmall")
        row.noAddon:SetPoint("RIGHT", row.whisper, "LEFT", -10, 0)

        row.toggle = CreateFrame("Button", nil, row)
        row.toggle:SetAllPoints()
        row.toggle:RegisterForClicks("LeftButtonDown") -- (on the press: see InitBrowseRow)
        -- A section header that folds the list under it ("Available players", "Players not
        -- looking for a group"): its text at the bottom of the row, the room above it.
        row.toggle.text = NewLabel(row.toggle, "", SECTION_FONT)
        row.toggle.text:SetPoint("BOTTOMLEFT", 8, 8)
        row.toggle.line = row.toggle:CreateTexture(nil, "ARTWORK")
        row.toggle.line:SetColorTexture(1, 0.82, 0, 0.25)
        row.toggle.line:SetHeight(1)
        row.toggle.line:SetPoint("TOPLEFT", row.toggle.text, "BOTTOMLEFT", 0, -4)
        row.toggle.line:SetPoint("RIGHT", row.toggle, "RIGHT", 0, 0)
        row.toggle:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

        row.message = NewLabel(row, "", "GameFontDisable")
        row.message:SetPoint("TOPLEFT", 12, -4)
        row.built = true
    end
    row.player:SetShown(e.kind == "player")
    row.toggle:SetShown(e.kind == "toggle")
    row.message:SetShown(e.kind == "message")
    if e.kind == "toggle" then
        -- The game's own +/- icons (the font has no arrow characters).
        row.toggle.text:SetText((e.open and "|TInterface\\Buttons\\UI-MinusButton-Up:16:16|t "
            or "|TInterface\\Buttons\\UI-PlusButton-Up:16:16|t ")
            .. format(e.label, e.count))
        row.toggle:SetScript("OnClick", e.onClick)
        return
    elseif e.kind == "message" then
        row.message:SetText(e.text)
        return
    end

    local a = e.avail
    local tag = e.tag or (a and a.tag)
    local afk = a and a.afk and (" |cffff9900" .. L["(AFK)"] .. "|r") or ""
    -- An allied player: "disputed" after the name, a warning. "Not checked yet" isn't one: only in
    -- the tooltip and on the Alliance tab.
    local vouchMark = tag and ns.Vouch and ns.Vouch:GetState(e.name) == "disputed" and ns.Vouch:Mark(e.name) or ""
    -- Also looking for a quest partner (a zone call): its icon after the name, the call in the
    -- tooltip (the Group finder shows the two as this one row).
    local pc = e.partnerCall
    local pk = pc and ns.Calls.Kind(pc.kind)
    local callMark = pk and (" |T" .. pk.icon .. ":14:14|t") or ""
    -- (their La Taverne version: in the tooltip and on the Alliance tab, not here)
    -- A favorite: the star after the name. Offline (a favorite, from what was last seen): greyed.
    local star = ns.PlayerTip.Marks(e.name)
    local offline = e.tier == "offline"
    row.name:SetText((offline and ("|cff9d9d9d" .. e.name .. "|r" .. (tag and ("  |cff8fb8e8[" .. tag .. "]|r") or ""))
        or NameText(e.name, e.class, tag, nil, e.tier == "near" and tonumber(e.level) or nil)) .. star .. callMark .. vouchMark .. afk
        .. (e.inZone and ("  |cff9fdf7f" .. L["in your zone"] .. "|r") or "")
        .. (e.mine and ("  |cff40ff40" .. L["(you)"] .. "|r") or ""))
    local nameInfo = { class = e.class, level = e.level or (a and a.level), tag = tag, afk = a and a.afk,
        offline = offline or nil, seen = offline and e.seen or nil }
    -- Available: what they're available for (roles, what they want, their note), and their
    -- quest partner call, in the middle of their tooltip.
    local available = e.tier == "available"
    local entry
    if available then entry = AvailTooltip(a.roles, a.dungeons, ns.Players.AnyOf(a), a.note, a.zones) end
    if pk then
        entry = entry or { nowrap = {} }
        if #entry > 0 then entry[#entry + 1] = "" end
        entry[#entry + 1] = "|T" .. pk.icon .. ":14:14|t |cff59bfff" .. pk.text .. "|r  |cffb0b0b0"
            .. (ns.ZoneName(pc.zone) or "") .. ", " .. format(L["%d min left"], math.max(1, math.ceil(((pc.ends or 0) - GetTime()) / 60))) .. "|r"
        entry.nowrap[#entry] = true
    end
    nameInfo.entry = entry
    row.player.tipLines = function()
        local tip = ns.PlayerTip.Lines(e.name, nameInfo)
        if not ns.IsMe(e.name) then ns.PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
        return tip
    end
    row.player.tipName, row.player.tipInfo = e.name, nameInfo
    -- Available: a second line (roles, dungeons, note). The others: one line, the name centered.
    row.name:ClearAllPoints()
    if available then
        row.name:SetPoint("TOPLEFT", 8, -8)
        row.detail:SetText(AvailDetail(a.roles, a.dungeons, ns.Players.AnyOf(a), a.zones))
    else
        row.name:SetPoint("LEFT", 8, 0)
        row.detail:SetText("")
    end
    row.detail:SetShown(available)
    -- (their note: a line of its own, as a group's; PlayerRowHeight counts it)
    row.note:SetText(available and NoteLine(a.note) or "")
    -- (AFK, or without La Taverne: the whole line faded, so they read apart at a glance)
    row.player:SetAlpha((a and a.afk) and 0.5 or (e.tier == "none" and 0.6) or 1)
    -- (mine, on the Group finder: as the others see me, without buttons)
    -- (near: only standing in my zone, they asked for nothing: Whisper alone)
    row.invite:SetShown(e.tier ~= "none" and e.tier ~= "near" and not offline and not e.mine)
    row.whisper:SetShown(not offline and not e.mine)
    -- (offline: when last seen, in the invite button's place)
    row.noAddon:SetText(offline and (e.seen and format(L["Last seen %s"], ns.UIKit.Ago(e.seen)) or L["offline"])
        or L["Doesn't have La Taverne"])
    row.noAddon:ClearAllPoints()
    row.noAddon:SetPoint("RIGHT", offline and row.player or row.whisper, offline and "RIGHT" or "LEFT", offline and -12 or -10, 0)
    row.noAddon:SetShown(e.tier == "none" or offline)
    local ok, reason = CanInvite(e)
    row.invite:SetEnabled(ok)
    row.invite:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Invite"], ok and L["Sends a La Taverne invitation to your group."] or reason })
    end)
    row.invite:SetScript("OnClick", function()
        ns.Groups:InviteMember(e.name, e.class, e.level)
    end)
    row.whisper:SetScript("OnClick", function() Whisper(e.name) end)
    -- Mine (the Group finder): Your availability in Invite's place, green, to its form (as my
    -- group's row has Your group).
    row.invite:ClearAllPoints()
    if e.mine then
        row.invite:SetPoint("RIGHT", row.whisper, "RIGHT", 0, 0)
        row.invite:SetText("|cff20ff20" .. L["Your availability"] .. "|r")
        local fs = row.invite:GetFontString()
        row.invite:SetWidth(math.max(90, (fs and fs:GetStringWidth() or 90) + 24))
        row.invite:SetEnabled(true)
        row.invite:Show()
        row.invite:SetScript("OnEnter", function(self) ShowTooltip(self, { L["Your availability"], L["Change it, or remove it."] }) end)
        row.invite:SetScript("OnClick", function() UI.OpenAvailability() end)
    else
        row.invite:SetPoint("RIGHT", row.whisper, "LEFT", -10, 0)
        row.invite:SetText(L["Invite"])
        row.invite:SetWidth(90)
    end
end

local function PlayerRowHeight(e)
    if e.kind == "toggle" then return TOGGLE_ROW end
    if e.kind == "message" then return MESSAGE_ROW end
    if e.tier ~= "available" then return PLAYER_ROW_SHORT end
    return PLAYER_ROW + ((e.avail and NoteLine(e.avail.note)) and LISTING_LINE or 0)
end

local function InitDemandRow(row, d)
    if not row.built then
        RowBackground(row)
        row.name = NewLabel(row)
        row.name:SetPoint("LEFT", 8, 0)
        row.roles = NewLabel(row, nil, "GameFontHighlightSmall")
        row.roles:SetPoint("LEFT", 300, 0)
        row.create = NewButton(row, L["Create this group"], 150, 20)
        row.create:SetPoint("RIGHT", -4, 0)
        row.built = true
    end
    -- (Any of a kind: "Any battleground", capitalized at the start of the row.)
    row.name:SetText(d.anyKind and (AVAIL_ANY[d.anyKind]:gsub("^%l", string.upper)) or ns.KindName(d.dungeon))
    row.nameHit = row.nameHit or NewDungeonHover(row, row.name)
    row.nameHit.dungeon = d.dungeon
    row.nameHit:Fit()
    local parts = {}
    for _, role in ipairs(ns.Groups.ROLES) do
        if (d[role] or 0) > 0 then parts[#parts + 1] = ns.RoleIcon(role) .. " " .. d[role] end
    end
    row.roles:SetText(table.concat(parts, "   ") .. "   |cff808080" .. format(L["(%d players)"], d.total) .. "|r")
    local free = not ns.Groups:GetMine() and not ns.Groups:GetJoined()
    row.create:SetShown(free and true or false)
    row.create:SetScript("OnClick", function()
        -- (Any of a kind: the form on that kind, nothing chosen yet.)
        UI.presetDungeon, UI.presetZone, UI.presetKind = d.dungeon, d.zone, d.anyKind
        UI:ShowPage("mygroup")
    end)
end

-- For the pages (GroupsPage.lua, AvailabilityPage.lua) and the next ones.
ns.GroupKit = {
    AvailabilityTooltip = AvailabilityTooltip, BrowseRowHeight = BrowseRowHeight, BuildAvailabilityForm = BuildAvailabilityForm, DungeonTitle = DungeonTitle, DungeonsShort = DungeonsShort,
    FitMix = FitMix, FlagIcons = FlagIcons, InPartyText = InPartyText, InitBrowseRow = InitBrowseRow, InitDemandRow = InitDemandRow,
    InitPendingRow = InitPendingRow, InitPlayerRow = InitPlayerRow, LeaderOffline = LeaderOffline, MIX_LINE = MIX_LINE, MemberRowInitializer = MemberRowInitializer,
    MissingFor = MissingFor, MissingLine = MissingLine, NewDungeonHover = NewDungeonHover, NewDungeonPicker = NewDungeonPicker, NewMixRow = NewMixRow,
    NewNameInput = NewNameInput, NewRoleButton = NewRoleButton, NewRoleDropdown = NewRoleDropdown, NewSwitch = NewSwitch, NewZoneInput = NewZoneInput,
    Planned = Planned, PlayerRowHeight = PlayerRowHeight, NoteLine = NoteLine, LISTING_LINE = LISTING_LINE, RefreshDropdown = RefreshDropdown, ResizeMix = ResizeMix, RoleIcons = RoleIcons,
    RoleMenu = RoleMenu, SameMix = SameMix, TOGGLE_ROW = TOGGLE_ROW, ZoneNames = ZoneNames,
}
