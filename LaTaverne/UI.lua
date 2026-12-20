-- Main window, built from Blizzard's own templates so it looks like the default UI.
-- Side tabs (sections) on the right edge; a section's other pages open from a button on its page:
-- - Groups: open guild groups (invitations on top) and My group (post / manage / member view),
--           one page for the player: My group while in a group of the finder, the list otherwise
-- - Availability: my availability, the dungeons asked for, who's available
-- - Alliance: the Guild Alliance as members see it; Setup (a button, only for players who can
--             edit the Guild Info)
-- - Auto-invite: the queue, and its Settings (a button) (Invites.lua)
-- - Options: keyboard shortcut, minimap button, new group alerts, shared guild chat, errors
-- - Test guild: a tool button in test mode, opening the test guild window (DebugUI.lua)
-- Every page starts with the same header: title on the left (explanations in a ⓘ tooltip),
-- main actions on the right.
local ADDON, ns = ...
ns.PerfMark("UI")
local UI = ns.NewModule("UI")
-- Planned groups starting soon whose part of Browse I folded by hand: ["id:date"] = true.
UI.plannedFolded = {}
local L = ns.L

local BINDING = "LATAVERNE_TOGGLE"
local frame
local panels = {}

-- Helpers -----------------------------------------------------------------------------

local function ClassColored(name, class)
    local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
    if color and color.colorStr then
        return "|c" .. color.colorStr .. name .. "|r"
    end
    return name
end

-- Class icon from the class circles texture (exists on every client).
function ns.ClassIcon(class)
    local coords = class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class]
    if not coords then return "" end
    return format("|TInterface\\TargetingFrame\\UI-Classes-Circles:14:14:0:0:256:256:%d:%d:%d:%d|t",
        coords[1] * 256, coords[2] * 256, coords[3] * 256, coords[4] * 256)
end

local CROWN = "|TInterface\\GroupFrame\\UI-Group-LeaderIcon:12:12|t"

local function Ago(t)
    local seconds = GetServerTime() - (t or 0)
    if seconds < 60 then return L["just now"] end
    local minutes = math.floor(seconds / 60)
    if minutes < 60 then return format(L["%d min ago"], minutes) end
    local hours = math.floor(minutes / 60)
    if hours < 48 then return format(L["%d h ago"], hours) end
    return format(L["%d d ago"], math.floor(hours / 24))
end

-- isGuest: true ("not in guild"), or an allied guild's tag ("[TA]"), or nothing.
local function GuestTag(isGuest)
    if type(isGuest) == "string" then return " |cff8fb8e8[" .. isGuest .. "]|r" end
    return isGuest and (" |cff808080(" .. L["not in guild"] .. ")|r") or ""
end

local function NameText(name, class, isGuest, isNewbie)
    return ns.ClassIcon(class) .. " " .. ClassColored(name, class) .. GuestTag(isGuest)
        .. (isNewbie and (" " .. ns.NewbieIcon(14)) or "")
end

local function RoleText(role)
    return role and (ns.RoleIcon(role) .. " " .. ns.RoleLabel(role)) or ""
end

-- A player's level, its own tooltip line under their name. nil when unknown.
local function LevelLine(level)
    level = tonumber(level)
    return (level and level > 0) and format(L["Level %d"], level) or nil
end

local function MyClass()
    local _, class = UnitClass("player")
    return class
end

local function LeaderClass(l)
    local m = l.members[ns.NameKey(l.leader)]
    return m and m.class
end

-- Small icons for the group flags. The game's own atlases when the client has them.
local function AtlasIcon(atlas, fallback, size)
    if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas) and CreateAtlasMarkup then
        return CreateAtlasMarkup(atlas, size, size)
    end
    return "|T" .. fallback .. ":" .. size .. ":" .. size .. "|t"
end

-- New player (the newcomer leaf of the game's guide system), Discord (headset).
function ns.NewbieIcon(size)
    return AtlasIcon("newplayerchat-chaticon-newcomer", "Interface\\Icons\\INV_Misc_Herb_Peacebloom", size or 14)
end

function ns.DiscordIcon(size)
    return AtlasIcon("voicechat-icon-headphone-on", "Interface\\Common\\VoiceChat-Speaker", size or 14)
end

-- Where the group is at, as a short colored tag ("" while it's simply looking for players).
-- In progress: grey when complete, orange while it looks for a replacement (still joinable).
local function StateTag(l)
    local state = ns.Groups:GetState(l)
    if state == "running" then return "|cff808080" .. L["In progress"] .. "|r" end
    if state == "full" then return "|cff808080" .. L["Full"] .. "|r" end
    if state == "midrun" then return "|cffff9900" .. L["In progress"] .. "|r" end
    return ""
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
local function DungeonTitle(l, noWhen)
    local size = ns.Groups:GetSize(l)
    local sizeText = size ~= 5 and (" |cffffd100(" .. size .. ")|r") or ""
    local range = ns.DungeonRange(ns.DungeonByKey(l.dungeon))
    if l.scheduled then
        if ns.Groups:IsActivity(l) then
            local zone = ns.Groups:ZoneName(l)
            return ns.ActivityIcon(l.dungeon) .. " " .. ns.Groups:Title(l) .. sizeText
                .. (zone and ("  |cffbfbfbf" .. zone .. "|r") or "") .. (noWhen and "" or ("  " .. Planned.PlannedWhen(l)))
        end
        return ns.Groups:Title(l) .. sizeText .. (range ~= "" and (" " .. range) or "")
            .. (noWhen and "" or ("  " .. Planned.PlannedWhen(l)))
    end
    local state = StateTag(l)
    if ns.Groups:IsActivity(l) then
        -- An activity: its type's icon in front, its zone in place of a level range.
        local zone = ns.Groups:ZoneName(l)
        return ns.ActivityIcon(l.dungeon) .. " " .. ns.Groups:Title(l) .. sizeText
            .. (zone and ("  |cffbfbfbf" .. zone .. "|r") or "")
            .. "  |cff808080" .. Ago(l.created) .. "|r"
            .. (state ~= "" and ("  " .. state) or "")
    end
    return ns.Groups:Title(l) .. sizeText .. (range ~= "" and (" " .. range) or "")
        .. "  |cff808080" .. Ago(l.created) .. "|r"
        .. (state ~= "" and ("  " .. state) or "")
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

local function GuildLine()
    local name = ns.Guild:GetName() or "?"
    if ns.Guild:ShowsSandbox() then
        return "|cffff9900" .. format(L["Test guild: %s"], name) .. "|r"
    end
    return format(L["Guild: %s"], name)
end

-- The usual box: a thin tooltip border around a flat background. bg, border: { r, g, b, a },
-- or nil to set them later.
local function BoxBackdrop(frame, bg, border)
    if not frame.SetBackdrop then return end
    frame:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    if bg then frame:SetBackdropColor(unpack(bg)) end
    if border then frame:SetBackdropBorderColor(unpack(border)) end
end

local function NewPanel()
    local p = CreateFrame("Frame", nil, frame.Inset)
    p:SetPoint("TOPLEFT", 8, -8)
    p:SetPoint("BOTTOMRIGHT", -8, 8)
    p:Hide()
    return p
end

local function NewButton(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, height or 22)
    b:SetText(text)
    return b
end

local function NewLabel(parent, text, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
    if text then fs:SetText(text) end
    return fs
end

local function NewCheckbox(parent, text, onClick)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    local label = cb.Text or cb.text
    if not label then
        label = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        label:SetPoint("LEFT", cb, "RIGHT", 2, 0)
        cb.Text = label
    end
    -- Same size as the other labels (the template's text is smaller).
    label:SetFontObject(GameFontHighlight)
    -- The label is part of the checkbox: clicking or hovering it works like the box itself.
    -- Kept up to date when the label changes (the width depends on the text).
    local function CoverLabel()
        cb:SetHitRectInsets(0, -(label:GetStringWidth() + 4), 0, 0)
    end
    hooksecurefunc(label, "SetText", CoverLabel)
    label:SetText(text)
    cb:SetScript("OnClick", onClick)
    return cb
end

-- Puts a checkbox (or any widget) right after another checkbox's label, whatever the
-- label's length in the player's language.
local function PlaceAfterLabel(widget, checkbox, gap)
    local label = checkbox.Text or checkbox.text
    widget:ClearAllPoints()
    if label then
        widget:SetPoint("LEFT", label, "RIGHT", gap or 24, 0)
    else
        widget:SetPoint("LEFT", checkbox, "RIGHT", 200, 0)
    end
end

local function NewInput(parent, width, maxLetters)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 22)
    box:SetAutoFocus(false)
    box:SetMaxLetters(maxLetters or 80)
    box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

-- Grey hint inside an empty input (instead of a hint line next to it).
local function SetPlaceholder(box, text)
    local ph = box:CreateFontString(nil, "ARTWORK", "GameFontDisable")
    if box:IsMultiLine() then
        ph:SetPoint("TOPLEFT", 1, -1)
    else
        ph:SetPoint("LEFT", 1, 0)
    end
    ph:SetPoint("RIGHT", -4, 0)
    ph:SetJustifyH("LEFT")
    ph:SetWordWrap(false)
    ph:SetText(text)
    local function Update() ph:SetShown((box:GetText() or "") == "" and not box:HasFocus()) end
    box:HookScript("OnEditFocusGained", Update)
    box:HookScript("OnEditFocusLost", Update)
    box:HookScript("OnTextChanged", Update)
    Update()
    return ph
end

-- Several lines of text in a box with a scroll bar (notes, setup lines).
local function NewTextArea(parent, width, height, maxLetters)
    local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    holder:SetSize(width, height)
    BoxBackdrop(holder, { 0, 0, 0, 0.5 }, { 0.5, 0.5, 0.5, 1 })
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(width - 36)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(maxLetters or 1000)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    scroll:SetScrollChild(edit)
    -- Anchored on both sides (full-width note): the text follows the box's width.
    holder:SetScript("OnSizeChanged", function(_, w) if w and w > 40 then edit:SetWidth(w - 36) end end)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() edit:SetFocus() end)
    holder.edit = edit
    return holder
end

local function RowBackground(row)
    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 0, -1)
    bg:SetPoint("BOTTOMRIGHT", 0, 1)
    bg:SetColorTexture(1, 1, 1, 0.04)
end

-- Scrolling list with the modern scroll bar. The caller anchors the returned box.
local function NewScrollList(parent, rowHeight, initializer)
    local box = CreateFrame("Frame", nil, parent, "WowScrollBoxList")
    local bar = CreateFrame("EventFrame", nil, parent, "MinimalScrollBar")
    bar:SetPoint("TOPLEFT", box, "TOPRIGHT", 6, 0)
    bar:SetPoint("BOTTOMLEFT", box, "BOTTOMRIGHT", 6, 0)
    local view = CreateScrollBoxListLinearView()
    -- rowHeight: a number, or function(elementData) for rows of different heights.
    if type(rowHeight) == "function" and view.SetElementExtentCalculator then
        view:SetElementExtentCalculator(function(_, data) return rowHeight(data) end)
    else
        view:SetElementExtent(type(rowHeight) == "function" and rowHeight({}) or rowHeight)
    end
    view:SetElementInitializer("Frame", initializer)
    ScrollUtil.InitScrollBoxListWithScrollBar(box, bar, view)
    -- The scroll bar only shows when the list is longer than its box.
    if ScrollUtil.AddManagedScrollBarVisibilityBehavior then
        ScrollUtil.AddManagedScrollBarVisibilityBehavior(box, bar)
    end
    return box
end

local function SetListData(box, list)
    box:SetDataProvider(CreateDataProvider(list), ScrollBoxConstants and ScrollBoxConstants.RetainScrollPosition)
end

-- A list of dungeons opens on the right part: the first one chosen (chosen(d)), or else the
-- first one that isn't gray for me (green: the easiest still worth it; lower ones are above).
-- dungeonOf(item) gives an item's dungeon (or nil: a line that isn't one).
local function ScrollToStart(box, items, dungeonOf, chosen)
    local first
    for i, item in ipairs(items) do
        local d = dungeonOf(item)
        if d and chosen and chosen(d) then first = i break end
    end
    if not first then
        for i, item in ipairs(items) do
            local d = dungeonOf(item)
            local kind = d and ns.DungeonDifficulty(d)
            if kind and kind ~= "trivial" then first = i break end
        end
    end
    if box.ScrollToElementDataIndex and ScrollBoxConstants then
        box:ScrollToElementDataIndex(first or 1, ScrollBoxConstants.AlignBegin, nil, ScrollBoxConstants.NoScrollInterpolation)
    end
end

-- Tooltip: a title, then lines. Paragraphs (a long line, or the one after it) get an empty line
-- between them so they read apart; short lines (a list of dungeons, roles) stay together.
local PARAGRAPH = 50 -- letters (color codes count too: close enough)
local function ShowTooltip(owner, lines)
    if not lines or #lines == 0 then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(lines[1])
    for i = 2, #lines do
        -- lines.spaced: the lines say where the empty lines go (""), none added.
        if not lines.spaced and i > 2 and (#lines[i] > PARAGRAPH or #lines[i - 1] > PARAGRAPH) then
            GameTooltip:AddLine(" ")
        end
        GameTooltip:AddLine(lines[i] == "" and " " or lines[i], 1, 1, 1, true)
    end
    GameTooltip:Show()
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

-- Sets the first texture of the list the client has (SetTexture says false when a file is
-- missing). Returns true when one was found.
-- Each choice is a file path, { atlas = name }, or { file = path, coords = { l, r, t, b } }
-- (one picture out of a sheet).
local function SetFirstTexture(texture, ...)
    for i = 1, select("#", ...) do
        local choice = select(i, ...)
        if type(choice) == "table" and choice.atlas then
            if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(choice.atlas) and texture.SetAtlas then
                texture:SetAtlas(choice.atlas)
                return true
            end
        else
            local file = type(choice) == "table" and choice.file or choice
            local ok = texture:SetTexture(file)
            if ok ~= false then
                local c = type(choice) == "table" and choice.coords
                if c then texture:SetTexCoord(c[1], c[2], c[3], c[4]) else texture:SetTexCoord(0, 1, 0, 1) end
                return true
            end
        end
    end
    return false
end

-- Small icon button for row actions (whisper, remove...), with a tooltip. The red text buttons
-- stay for the one or two things a page is for.
local ICON_PATHS = {
    whisper = { "Interface\\ChatFrame\\UI-ChatIcon-Chat-Up" },
    remove = { "Interface\\Buttons\\UI-GroupLoot-Pass-Up", "Interface\\Buttons\\UI-StopButton" },
    again = { "Interface\\Buttons\\UI-RefreshButton", "Interface\\Buttons\\UI-RotationRight-Button-Up" },
}
local function NewIconButton(parent, kind, tooltip, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(size or 20, size or 20)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    SetFirstTexture(b.icon, unpack(ICON_PATHS[kind]))
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:SetMotionScriptsWhileDisabled(true)
    b.tooltip = tooltip
    b:SetScript("OnEnter", function(self)
        ShowTooltip(self, type(self.tooltip) == "table" and self.tooltip or { self.tooltip })
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function b:SetUsable(on)
        self:SetEnabled(on)
        self.icon:SetDesaturated(not on)
        self.icon:SetAlpha(on and 1 or 0.4)
    end
    return b
end

-- Small ⓘ next to a title: the explanations live in its tooltip instead of paragraphs of text.
local function NewInfoIcon(parent, lines)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(16, 16)
    local tex = b:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    if not SetFirstTexture(tex, "Interface\\FriendsFrame\\InformationIcon", "Interface\\Common\\help-i") then
        local q = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        q:SetPoint("CENTER")
        q:SetText("(?)")
    end
    b.lines = lines
    b:SetScript("OnEnter", function(self) ShowTooltip(self, self.lines) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- A section of a page: a gold header, smaller than the page title, with a thin line under it
-- across the page (header.line, shown and hidden with ShowSection).
local SECTION_FONT = _G.GameFontNormalMed2 and "GameFontNormalMed2" or "GameFontNormal"
local function NewSectionHeader(parent, text)
    local header = NewLabel(parent, text, SECTION_FONT)
    header.line = parent:CreateTexture(nil, "ARTWORK")
    header.line:SetColorTexture(1, 0.82, 0, 0.25)
    header.line:SetHeight(1)
    header.line:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -4)
    header.line:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
    return header
end
local function ShowSection(header, on)
    header:SetShown(on and true or false)
    header.line:SetShown(on and true or false)
end

-- Page title, the same on every page: large, top left. info: tooltip lines for a ⓘ after it.
local function NewPageTitle(parent, text, info)
    local title = NewLabel(parent, text, "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 8, -8)
    if info then
        title.info = NewInfoIcon(parent, info)
        title.info:SetPoint("LEFT", title, "RIGHT", 6, 0)
    end
    return title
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

-- A dungeon's tooltip: its name in the other languages switched on in Options, and a
-- battleground's size. Nothing when there's neither. head: the first line instead of the dungeon's name
-- (a group's whole title, which can be cut on screen); then the tooltip always shows.
local function DungeonTip(owner, d, head)
    if type(d) == "string" then d = ns.DungeonByKey(ns.DungeonKey(d)) end
    local others = d and ns.DungeonOtherNames(d) or {}
    -- A battleground: its size, and the group's (5 at most).
    local bg = d and d.bg and d.players
    if not head and #others == 0 and not bg then return end
    local lines = { head or ns.DungeonLabel(d) }
    for _, line in ipairs(others) do lines[#lines + 1] = line end
    if bg then lines[#lines + 1] = format(L["%d against %d. The game queues a group of 5 at most."], d.players, d.players) end
    ShowTooltip(owner, lines)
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
        local full = self.listing and DungeonTitle(self.listing)
        if self.dungeon or full then DungeonTip(self, self.dungeon, full) end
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
    row.title = NewLabel(row, nil, "GameFontNormal")
    row.title:SetPoint("TOPLEFT", 8, -9)
    row.title:SetJustifyH("LEFT")
    row.title:SetWordWrap(false)
    row.titleHit = NewDungeonHover(row, row.title)
    row.when = NewLabel(row, nil, "GameFontHighlightSmall")
    row.when:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -4)
    row.when:SetJustifyH("LEFT")
    row.when:SetWordWrap(false)
    row.leader = NewLabel(row, nil, "GameFontHighlightSmall")
    row.leader:SetJustifyH("LEFT")
    row.leader:SetWordWrap(false)
    row.note = NewLabel(row, nil, "GameFontHighlightSmall")
    row.note:SetPoint("TOPLEFT", row.leader, "BOTTOMLEFT", 0, -4)
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    row.backups = NewCountBadge(row, BACKUP_ICON, { 1, 1, 1 })
    row.waiting = NewCountBadge(row, WAITING_ICON, { 1, 0.25, 0.25 })
    -- A planned group's counts: what each icon is, in a tooltip.
    row.fillHit = CreateFrame("Frame", nil, row)
    row.fillHit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
    row.fillHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- The hover area covers the text itself (sized in FillListingRow), not the whole line up
    -- to the role spots: the tooltip then opens right next to the text.
    row.leaderHit = CreateFrame("Frame", nil, row)
    row.leaderHit:SetPoint("TOPLEFT", row.leader, "TOPLEFT")
    row.leaderHit:SetPoint("BOTTOMLEFT", row.leader, "BOTTOMLEFT")
    row.leaderHit:EnableMouse(true)
    row.leaderHit:SetScript("OnEnter", function(self) ShowTooltip(self, self.tooltip) end)
    row.leaderHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
    row.fillHit.tooltip = nil
    row.fillHit:EnableMouse(false)
    row.fillHit:ClearAllPoints()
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
        if counts then
            row.fillHit.tooltip = { Planned.PlannedCounts(l.scheduled, l.start) }
            row.fillHit:EnableMouse(true)
            row.fillHit:SetPoint("TOPLEFT", row.fill, "TOPLEFT", 0, 4)
            row.fillHit:SetPoint("BOTTOMRIGHT", last or row.fill, "BOTTOMRIGHT", 0, -4)
        end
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

    row.title:SetText(DungeonTitle(l, true))
    -- A planned group's time on its own line; the leader under it (or under the title).
    row.when:SetShown(l.scheduled ~= nil)
    row.when:SetText(l.scheduled and Planned.PlannedWhen(l) or "")
    row.leader:ClearAllPoints()
    row.leader:SetPoint("TOPLEFT", l.scheduled and row.when or row.title, "BOTTOMLEFT", 0, l.scheduled and -4 or -6)
    row.leader:SetPoint("RIGHT", first, "LEFT", -12, 0)
    row.titleHit.dungeon = l.dungeon
    row.titleHit.listing = l
    row.titleHit:Fit()
    -- An allied leader nobody from their guild could confirm yet, or disputed: said in the
    -- tooltip only (read now: it changes while the listing stays).
    local vouch = l.tag and ns.Vouch and ns.Vouch:GetState(l.leader)
    local hasNote = l.note and l.note ~= ""
    row.note:SetShown(hasNote and true or false)
    row.note:SetText(hasNote and ("|cffb0b0b0\194\171 " .. l.note:gsub("\n", " ") .. " \194\187|r") or "")
    local icons = FlagIcons(l)
    row.leader:SetText(NameText(l.leader, LeaderClass(l), l.tag) .. " " .. CROWN
        .. (icons ~= "" and ("  " .. icons) or ""))
    local tip = { NameText(l.leader, LeaderClass(l), l.tag) .. " " .. CROWN }
    local leaderMember = l.members[ns.NameKey(l.leader)]
    local leaderLevel = LevelLine(leaderMember and leaderMember.level)
    if leaderLevel then tip[#tip + 1] = leaderLevel end
    if vouch == "unverified" then tip[#tip + 1] = format(L["Not checked yet: nobody from [%s] was online to confirm this player is a member."], l.tag) end
    if vouch == "disputed" then tip[#tip + 1] = ns.Vouch:Describe(l.leader) end
    if l.note and l.note ~= "" then tip[#tip + 1] = "|cffffd100" .. L["Note"] .. ":|r " .. l.note end
    for _, line in ipairs(FlagLines(l)) do tip[#tip + 1] = line end
    if l.scheduled then
        for _, line in ipairs(Planned.PlannedLines(l)) do tip[#tip + 1] = line end
    end
    row.leaderHit.tooltip = tip
    -- Down to the note's line when there's one (cut short there: the whole note is in the tooltip),
    -- as wide as the wider text (cut at the line's width).
    row.leaderHit:ClearAllPoints()
    row.leaderHit:SetPoint("TOPLEFT", row.leader, "TOPLEFT")
    row.leaderHit:SetPoint("BOTTOMLEFT", hasNote and row.note or row.leader, "BOTTOMLEFT")
    local textWidth = math.max(row.leader:GetStringWidth() or 0, hasNote and row.note:GetStringWidth() or 0)
    local lineWidth = row.leader:GetWidth() or 0
    row.leaderHit:SetWidth(math.max(20, (lineWidth > 0 and math.min(textWidth, lineWidth)) or textWidth))
end

local LISTING_ROW_HEIGHT = 58
local LISTING_LINE = 16 -- a planned group's time, a note: a line each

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
    -- Under the name: level, and "new player" once, as words (a leader wants to know).
    local detail = {}
    if p.level then detail[#detail + 1] = format(L["Level %d"], p.level) end
    if p.newbie then detail[#detail + 1] = ns.NewbieIcon(12) .. " |cff9fdf7f" .. L["New player"] .. "|r" end
    row.detail:SetText(table.concat(detail, "   "))
    row.note:SetText((p.status == "request" and p.note) and ("|cffd0c8b0\"" .. p.note .. "\"|r") or "")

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
                    ns.Groups:Delist()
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

    -- The group I'm in: just said, in the button's place (the green My group button
    -- at the top right of the list goes there).
    local function JustSay(text)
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
    if ns.Groups:IsMine(l) then
        -- (a shortcut to it, green like the My group button at the top)
        row.button:SetText("|cff20ff20" .. L["Your group"] .. "|r")
        row.button:SetScript("OnClick", function() UI:ShowPage("mygroup") end)
        return
    end

    if asInvite then
        if reply == "accepted" then
            row.status:SetText("|cff20ff20" .. L["Accepted: the leader will invite you"] .. "|r")
            row.button:Hide()
            return
        end
        row.button:SetText(L["Accept"])
        row.decline:SetText(L["Decline"])
        row.decline:Show()
        row.decline:SetScript("OnClick", function() ns.Groups:ReplyInvitation(l.id, false) end)
        local blocked = JoinBlocked()
        if blocked and CanRemoveMineFirst() then
            row.status:SetText("|cffff9900" .. L["Your group will be removed."] .. "|r")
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
        JustSay("|cff20ff20" .. L["You're in this group"] .. "|r")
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
        -- Nothing to do with it: no greyed-out button, the state says it.
        row.status:SetText("|cff808080" .. (state == "running" and L["In progress"] or L["Full"]) .. "|r")
        row.button:Hide()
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
        if CanRemoveMineFirst() then
            tip[#tip + 1] = "|cffff9900" .. L["Asks first: your group is removed, then your request is sent."] .. "|r"
            row.status:SetText("|cffff9900" .. (ns.Groups:IsLeaderAway(l) and (L["Leader offline"] .. " · ") or "")
                .. L["Your group will be removed."] .. "|r")
        elseif ns.Groups:GetMine() then
            row.status:SetText("|cffff9900" .. L["Your group will be removed if you're accepted."] .. "|r")
        elseif ns.Groups:IsLeaderAway(l) then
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
    row.status:SetPoint("BOTTOMRIGHT", row.button, "TOPRIGHT", 0, 3)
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
            Say("|cffff4040" .. L["Cancelled"] .. "|r")
            row.button:Hide()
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
        Say("|cffff4040" .. L["Cancelled"] .. "|r")
        row.button:Hide()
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
        Say("|cffff4040" .. L["Declined"] .. "|r")
        row.button:Hide()
        return
    end
    if state == "leaving" then
        Say("|cff808080" .. L["Withdrawing..."] .. "|r")
        row.button:Hide()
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
local function AvailDetail(roles, dungeons, any, note, zones)
    local icons = ""
    for _, role in ipairs(ns.Groups.ROLES) do
        if roles and roles[role] then icons = icons .. ns.RoleIcon(role) .. " " end
    end
    note = note and strtrim(note) ~= "" and ("  |cffffffff\"" .. strtrim(note) .. "\"|r") or ""
    return icons .. "|cff9fdf7f" .. DungeonsShort(dungeons, any, ZoneNames(dungeons, any, zones)) .. "|r" .. note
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
-- level: nil when unknown.
local function AvailTooltip(title, level, roles, dungeons, any, note, zones)
    local lines = { title, spaced = true }
    if tonumber(level) and tonumber(level) > 0 then lines[#lines + 1] = format(L["Level %d"], level) end
    local roleNames = {}
    for _, role in ipairs(ns.Groups.ROLES) do
        if roles and roles[role] then roleNames[#roleNames + 1] = ns.RoleIcon(role) .. " " .. ns.RoleLabel(role) end
    end
    if #roleNames > 0 then lines[#lines + 1] = table.concat(roleNames, "   ") end
    for _, w in ipairs(WantedByKind(dungeons, any)) do
        if #lines > 1 then lines[#lines + 1] = "" end
        lines[#lines + 1] = "|cffffd100" .. AVAIL_KIND[w.kind] .. ":|r"
        local names = w.kind == "activities" and ZoneNames(dungeons, any, zones)
        if names then
            lines[#lines + 1] = "|cffbfbfbf" .. format(L["Zones: %s"], table.concat(names, ", ")) .. "|r"
        end
        if w.any then lines[#lines + 1] = "|cff9fdf7f" .. (AVAIL_ANY[w.kind]:gsub("^%l", string.upper)) .. "|r" end
        for _, key in ipairs(w.keys or {}) do
            -- With the name in the other languages switched on in Options, in grey.
            local others = {}
            local d = ns.DungeonByKey(key)
            for _, lang in ipairs(ns.OtherDungeonLanguages()) do
                local name = d and lang.get(d)
                if name and (ns.db.dungeonLanguages or {})[lang.key] then
                    others[#others + 1] = name
                end
            end
            lines[#lines + 1] = "|cff9fdf7f" .. ns.KindName(key) .. "|r"
                .. (#others > 0 and ("  |cff808080(" .. table.concat(others, ", ") .. ")|r") or "")
        end
    end
    if note and strtrim(note) ~= "" then
        if #lines > 1 then lines[#lines + 1] = "" end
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
    local rolesHint = NewLabel(inner, L["The same as the roles bar of the Groups tab."], "GameFontDisableSmall")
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

    -- The shown kind's choice: none, any, or the list.
    local function SetMode(mode)
        draft.mode[f.tab] = mode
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
    preview:SetHeight(40)
    RowBackground(preview)
    preview.name = NewLabel(preview)
    preview.name:SetPoint("TOPLEFT", 8, -4)
    preview.detail = NewLabel(preview, nil, "GameFontHighlightSmall")
    preview.detail:SetPoint("TOPLEFT", preview.name, "BOTTOMLEFT", 0, -3)
    preview.detail:SetPoint("RIGHT", preview, "RIGHT", -8, 0)
    preview.detail:SetJustifyH("LEFT")
    preview.detail:SetWordWrap(false)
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
        if self.why then ShowTooltip(self, { self:GetText(), "|cffff4040" .. self.why .. "|r" }) end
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
        self.preview.name:SetText(NameText(me, class) .. " |cff808080" .. format(L["Level %d"], UnitLevel("player")) .. "|r")
        self.preview.detail:SetText(AvailDetail(draft.roles, dungeons, any, draft.note, draft.zones))
        self.preview.tooltip = AvailTooltip(NameText(me, class), UnitLevel("player"), draft.roles, dungeons, any, draft.note, draft.zones)

        -- Buttons: start (or save), and stop while available.
        local why
        if not next(draft.roles) then
            why = L["Tick at least one role you can play first."]
        elseif not next(dungeons) and not next(any) then
            why = L["Choose something for at least one kind: any, or ticked in its list."]
        elseif not active and (ns.InParty() or ns.Groups:GetMine()) then
            why = InPartyText(false)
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

-- "I'm available..." buttons (Availability page, minimap menu): the Availability form.
local function OpenAvailability()
    UI:Open()
    UI:ShowPage("players")
    if panels.players then panels.players:ShowForm(true) end
end
UI.OpenAvailability = OpenAvailability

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

-- In a group of the finder (mine, or someone else's I joined)? Then Groups opens on My group,
-- and Browse is a look around, with a way back.
local function InFinderGroup()
    return (ns.Groups:GetMine() or ns.Groups:GetJoined()) and true or false
end

-- The page the Groups tab opens: My group while in one, Browse otherwise.
local function GroupsHome()
    return InFinderGroup() and "mygroup" or "browse"
end

local function WithTooltip(widget, lines)
    widget:SetScript("OnEnter", function(self) ShowTooltip(self, lines) end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return widget
end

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

-- With the gamepad UI on, opening the chat from addon code makes the gamepad manager call
-- protected functions (ADDON_ACTION_FORBIDDEN): a chat line with the player's name instead, a
-- click on it opens the whisper the game's way.
local function Whisper(name)
    if ns.GamepadUI() then
        local text = "|cff71d5ff[" .. name .. "]|r" -- like La Taverne's other chat links
        local link = GetPlayerLink and GetPlayerLink(name, text) or ("|Hplayer:" .. name .. "|h" .. text .. "|h")
        ns.Print(format(L["Click %s to whisper them."], link))
        return
    end
    local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    if tell then tell(name) end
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
local PLAYER_ROW, PLAYER_ROW_SHORT, TOGGLE_ROW, MESSAGE_ROW = 38, 28, 40, 24

function InitPlayerRow(row, e)
    if not row.built then
        row.player = CreateFrame("Frame", nil, row)
        row.player:SetAllPoints()
        RowBackground(row.player)
        row.name = NewLabel(row.player)
        row.name:SetPoint("TOPLEFT", 8, -4)
        row.detail = NewLabel(row.player, nil, "GameFontHighlightSmall")
        row.detail:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -3)
        row.detail:SetPoint("RIGHT", row.player, "RIGHT", -150, 0)
        row.detail:SetJustifyH("LEFT")
        row.detail:SetWordWrap(false)
        -- Their La Taverne version, in the tooltip of the name.
        row.nameHit = CreateFrame("Frame", nil, row.player)
        row.nameHit:SetAllPoints(row.name)
        row.nameHit:EnableMouse(true)
        row.nameHit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
        row.nameHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- The second line is cut short: its tooltip has every dungeon and the whole note.
        row.detailHit = CreateFrame("Frame", nil, row.player)
        row.detailHit:SetPoint("TOPLEFT", row.detail, "TOPLEFT")
        row.detailHit:SetPoint("BOTTOMLEFT", row.detail, "BOTTOMLEFT")
        row.detailHit:EnableMouse(true)
        row.detailHit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
        row.detailHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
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
        -- "Only those who fit my group", on the Available players header (with my group open).
        row.toggle.fit = NewCheckbox(row.toggle, L["Only those who fit my group"], function(self)
            if row.onFit then row.onFit(self:GetChecked() and true or false) end
        end)
        row.toggle.fit:SetPoint("LEFT", row.toggle.text, "RIGHT", 16, 0)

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
        row.onFit = e.onFit
        row.toggle.fit:SetShown(e.onFit ~= nil)
        row.toggle.fit:SetChecked(e.fitChecked == true)
        return
    elseif e.kind == "message" then
        row.message:SetText(e.text)
        return
    end

    local a = e.avail
    local tag = e.tag or (a and a.tag)
    local level = e.level and (" |cff808080" .. format(L["Level %d"], e.level) .. "|r") or ""
    local afk = a and a.afk and (" |cffff9900" .. L["(AFK)"] .. "|r") or ""
    -- Their La Taverne version: shown only when it's older than mine; always in the tooltip.
    local ver = ns.Comm:GetVersion(e.name)
    local verText = ""
    if ver and ns.version ~= "?" and ns.CompareVersions(ver, ns.version) < 0 then
        verText = "  |cffff9900" .. L["(old version)"] .. "|r"
    end
    -- An allied player: "not checked yet" or "disputed" after the name, the reason in the tooltip.
    local vouchMark = tag and ns.Vouch and ns.Vouch:Mark(e.name) or ""
    row.name:SetText(NameText(e.name, e.class, tag) .. vouchMark .. level .. afk .. verText)
    local nameTip = { NameText(e.name, e.class, tag) }
    nameTip[#nameTip + 1] = ver and ("La Taverne v" .. ver) or ("|cff808080" .. L["Doesn't have the La Taverne addon"] .. "|r")
    if vouchMark ~= "" then nameTip[#nameTip + 1] = ns.Vouch:Describe(e.name) end
    row.nameHit.tooltip = nameTip
    -- Available: a second line (roles, dungeons, note). The others: one line, the name centered.
    local available = e.tier == "available"
    row.name:ClearAllPoints()
    if available then
        row.name:SetPoint("TOPLEFT", 8, -4)
        local any = ns.Players.AnyOf(a)
        row.detail:SetText(AvailDetail(a.roles, a.dungeons, any, a.note, a.zones))
        row.detailHit.tooltip = AvailTooltip(NameText(e.name, e.class, tag), a.level, a.roles, a.dungeons, any, a.note, a.zones)
    else
        row.name:SetPoint("LEFT", 8, 0)
        row.detail:SetText("")
        row.detailHit.tooltip = nil
    end
    row.detail:SetShown(available)
    row.detailHit:SetShown(available)
    row.player:SetAlpha((a and a.afk) and 0.5 or 1)
    -- The hover area covers the text, not the empty end of the line.
    local textWidth, lineWidth = row.detail:GetStringWidth() or 0, row.detail:GetWidth() or 0
    row.detailHit:SetWidth(math.max(20, (lineWidth > 0 and math.min(textWidth, lineWidth)) or textWidth))
    row.invite:SetShown(e.tier ~= "none")
    row.noAddon:SetShown(e.tier == "none")
    local ok, reason = CanInvite(e)
    row.invite:SetEnabled(ok)
    row.invite:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Invite"], ok and L["Sends a La Taverne invitation to your group."] or reason })
    end)
    row.invite:SetScript("OnClick", function()
        ns.Groups:InviteMember(e.name, e.class, e.level)
    end)
    row.whisper:SetScript("OnClick", function() Whisper(e.name) end)
end

local function PlayerRowHeight(e)
    if e.kind == "toggle" then return TOGGLE_ROW end
    if e.kind == "message" then return MESSAGE_ROW end
    return e.tier == "available" and PLAYER_ROW or PLAYER_ROW_SHORT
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

-- The Availability page: the list below (my status, wanted dungeons, players), or the
-- "I'm available" form in its place.
local function BuildPlayersPanel()
    local panel = NewPanel()
    local p = CreateFrame("Frame", nil, panel)
    p:SetAllPoints()
    NewPageTitle(p, L["Availability"])

    -- My availability: one status line, and its buttons on the right of the title.
    -- Not available: "I'm available...". Available: "Change..." (the same menu) and "Stop".
    p.avail = NewButton(p, L["I'm available..."], 170)
    p.avail:SetPoint("TOPRIGHT", -2, -4)
    p.avail:SetMotionScriptsWhileDisabled(true) -- the tooltip says why it's greyed out
    p.avail:SetScript("OnClick", function() OpenAvailability() end)
    p.avail:SetScript("OnEnter", function(self) AvailabilityTooltip(self) end)
    p.avail:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- Available: "My availability" in green at the top right (the form, like My group on the
    -- Groups tab); stopping is done from there ("Remove my availability").
    p.change = NewButton(p, "|cff20ff20" .. L["My availability"] .. "|r", 160)
    p.change:SetPoint("TOPRIGHT", -2, -4)
    p.change:SetScript("OnClick", function() OpenAvailability() end)

    -- While available: a "My availability" section (status line, note). In a group: the status
    -- line alone. Otherwise nothing: the page starts with the lists.
    p.mineHeader = NewSectionHeader(p, L["My availability"])
    p.mineHeader:SetPoint("TOPLEFT", 8, -40)
    p.status = NewLabel(p, "", "GameFontHighlight")
    p.status:SetPoint("RIGHT", p, "RIGHT", -8, 0)
    p.status:SetJustifyH("LEFT")
    p.status:SetWordWrap(false)

    -- Note: only while available (that's when others see it).
    p.noteLabel = NewLabel(p, L["Note"])
    p.noteLabel:SetPoint("TOPLEFT", 8, -98)
    p.note = NewInput(p, 360, 80)
    p.note:SetPoint("TOPLEFT", 80, -94)
    SetPlaceholder(p.note, L["Note (optional), e.g. quests in BFD"])
    p.note:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    p.note:HookScript("OnEditFocusLost", function() ns.Players:SetNote(p.note:GetText()) end)

    -- Wanted groups: the dungeons, raids, battlegrounds and activities available players asked
    -- for. Hidden when nobody asked.
    p.demandHeader = NewSectionHeader(p, L["Wanted groups"])
    p.demand = NewScrollList(p, 24, InitDemandRow)

    -- Players: two folding sections in one list, available players (open) then the others
    -- (folded).
    p.list = NewScrollList(p, PlayerRowHeight, InitPlayerRow)
    p.showAvailable = true
    p.showOthers = false
    p.showMisfits = false

    function p:Layout(available, demandRows, showDemand)
        -- Available: my section (header, status line, note). Otherwise the status line only
        -- when it says something (in a group); not available, it's empty and takes no room.
        ShowSection(self.mineHeader, available)
        self.status:ClearAllPoints()
        self.status:SetPoint("TOPLEFT", 8, available and -68 or -40)
        self.status:SetPoint("RIGHT", self, "RIGHT", -8, 0)
        local y = available and -132 or ((self.status:GetText() or "") ~= "" and -72 or -40)
        ShowSection(self.demandHeader, showDemand)
        self.demand:SetShown(showDemand and demandRows > 0)
        if showDemand then
            self.demandHeader:ClearAllPoints()
            self.demandHeader:SetPoint("TOPLEFT", 8, y)
            y = y - 26
            if demandRows > 0 then
                self.demand:ClearAllPoints()
                self.demand:SetPoint("TOPLEFT", 0, y)
                self.demand:SetPoint("RIGHT", self, "RIGHT", -20, 0)
                self.demand:SetHeight(24 * demandRows)
                y = y - 24 * demandRows
            end
            y = y - 18
        end
        -- The list starts with the Available players header row, its text where y is.
        self.list:ClearAllPoints()
        self.list:SetPoint("TOPLEFT", 0, y + (TOGGLE_ROW - 28)) -- (clear of the buttons at the top)
        self.list:SetPoint("BOTTOMRIGHT", -20, 0)
    end

    function p:Refresh()
        local P = ns.Players
        ns.Presence:AskWho() -- who runs La Taverne (at most once a minute)
        local active = P:IsActive()
        self.avail:SetShown(not active)
        self.avail:SetEnabled(not ns.InParty() and not ns.Groups:GetMine())
        self.change:SetShown(active)
        local s = P.Settings()
        local forText = "|cff9fdf7f" .. DungeonsShort(s.dungeons, s.any, ZoneNames(s.dungeons, s.any, s.zones)) .. "|r"
        if active then
            local left = P:Remaining()
            local timeText = left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"]
            self.status:SetText("|cff20ff20" .. timeText .. "|r  \194\183  " .. RoleIcons(ns.Groups:GetMyRoles())
                .. " \194\183  " .. forText
                .. (P:IsPaused() and ("  |cffffd100" .. L["(paused: in a dungeon)"] .. "|r") or ""))
        elseif ns.Groups:GetMine() or ns.Groups:GetJoined() then
            -- In a group of the finder it's normal (gold). Just in a party: the greyed-out
            -- button's tooltip says why.
            self.status:SetText("|cffffd100" .. InPartyText(true) .. "|r")
        else
            self.status:SetText("") -- not available: nothing to say
        end
        self.noteLabel:SetShown(active)
        self.note:SetShown(active)
        if not self.note:HasFocus() then self.note:SetText(s.note or "") end

        local demand = P:GetDemand()
        SetListData(self.demand, demand)
        self:Layout(active, math.min(#demand, 3), #demand > 0)

        -- Available players first (only those who fit my open group, when ticked), then the
        -- available ones who don't fit, then the rest behind "Players not looking for a group
        -- right now (n)". The last two folded.
        local mine = ns.Groups:GetMine()
        local canFit = mine ~= nil and ns.Groups:IsOpen(mine)
        local fitOnly = canFit and ns.db.playersFitOnly ~= false
        -- Available but not for my group (filter on): their own section.
        local shown, misfits, others = {}, {}, {}
        for _, e in ipairs(P:GetOnline()) do
            e.kind = "player"
            if e.tier ~= "available" then
                others[#others + 1] = e
            elseif not fitOnly or P:FitsGroup(e.avail, mine) then
                shown[#shown + 1] = e
            else
                misfits[#misfits + 1] = e
            end
        end
        local list = { { kind = "toggle", label = L["Available players (%d)"], count = #shown,
            open = self.showAvailable,
            onClick = function() self.showAvailable = not self.showAvailable self:Refresh() end,
            onFit = canFit and function(on) ns.db.playersFitOnly = on self:Refresh() end or nil,
            fitChecked = ns.db.playersFitOnly ~= false } }
        if self.showAvailable then
            for _, e in ipairs(shown) do list[#list + 1] = e end
            if #shown == 0 then
                list[#list + 1] = { kind = "message", text = fitOnly and L["Nobody available fits your group right now."]
                    or L["Nobody is available right now."] }
            end
        end
        if #misfits > 0 then
            list[#list + 1] = { kind = "toggle", label = L["Available, but not for your group (%d)"], count = #misfits,
                open = self.showMisfits,
                onClick = function() self.showMisfits = not self.showMisfits self:Refresh() end }
            if self.showMisfits then
                for _, e in ipairs(misfits) do list[#list + 1] = e end
            end
        end
        if #others > 0 then
            list[#list + 1] = { kind = "toggle", label = L["Players not looking for a group right now (%d)"], count = #others,
                open = self.showOthers,
                onClick = function() self.showOthers = not self.showOthers self:Refresh() end }
            if self.showOthers then
                for _, e in ipairs(others) do list[#list + 1] = e end
            end
        end
        SetListData(self.list, list)
    end
    -- The list, or the form in its place. Coming back to the page shows the list.
    panel.view = p
    panel.form = BuildAvailabilityForm(panel, function() panel:ShowForm(false) end)
    function panel:ShowForm(on)
        self.form:SetShown(on)
        self.view:SetShown(not on)
        self:Refresh()
    end
    function panel:Refresh()
        if self.form:IsShown() then self.form:Refresh() else self.view:Refresh() end
    end
    panel:HookScript("OnHide", function(self) self.form:Hide() self.view:Show() end)
    return panel
end

-- Officers tab --------------------------------------------------------------------------------
-- Shown only to players who can edit the Guild Info (everyone in sandbox). Sets up the allied
-- guilds without typing anything in the Guild Info by hand.

local function BuildOfficerPanel()
    -- The title and Back stay; the rest scrolls under them (the Guild Alliance steps, then who
    -- can use auto-invite): one page for everything La Taverne writes in the Guild Info.
    local outer = NewPanel()
    local scroll = CreateFrame("ScrollFrame", "LaTaverneSetupScroll", outer, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -32)
    scroll:SetPoint("BOTTOMRIGHT", -26, 0)
    local bar = scroll.ScrollBar or _G["LaTaverneSetupScrollScrollBar"]
    if bar then bar:Hide() end
    local p = CreateFrame("Frame", nil, scroll)
    p:SetSize(1, 1)
    scroll:SetScrollChild(p)
    scroll:SetScript("OnSizeChanged", function(_, width) p:SetWidth(width) end)
    scroll:HookScript("OnScrollRangeChanged", function(_, _, yRange)
        if bar then bar:SetShown((yRange or 0) > 0.5) end
    end)
    local TAG_X = 350 -- x of the "Tag" column in the guild rows
    local draft
    local relayDraft -- the relay rule being edited (LT:r line): nil, "off" or { [job] = true }
    local dirty = false
    local allyDirty = false -- the Guild Alliance part changed (not only the auto-invite rule)
    local imported = false -- the list shows an imported setup, not saved yet
    -- After Save: the lines we're waiting to read back from the Guild Info (pasted by the
    -- officer). The page stays "not saved" until then.
    local pending
    local function LinesSig(lines)
        local copy = {}
        for i, line in ipairs(lines) do copy[i] = line end
        table.sort(copy)
        return table.concat(copy, "\n")
    end

    local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t "
    -- A part of a section: gold, or green with a check once done.
    local function PartTitle(text, done)
        if done then return CHECK .. "|cff40ff40" .. text .. "|r" end
        return text
    end

    NewPageTitle(outer, L["Setup"], { L["Setup"],
        L["What La Taverne writes in the Guild Info: who can use auto-invite, the Guild Alliance, and the guild relay."],
        L["Only players who can edit the Guild Info see this tab."],
        L["Set up the guilds once, then send the setup to an officer of each allied guild (Export, then Import on their side)."] })



    -- Four sections: Auto-invite (my guild's own, alliance or not), Guild Alliance (the same
    -- lines in every allied guild), Guild relay (my guild's own), and saving them to the Guild
    -- Info.

    -- Auto-invite: who can use it -------------------------------------------------------------
    local ruleHeader = NewSectionHeader(p, L["Auto-invite"])
    ruleHeader:SetPoint("TOPLEFT", 8, -6)
    local ruleInfo = NewInfoIcon(p, { L["Who can use auto-invite"],
        L["Saved in the Guild Info, for the whole guild. Players who aren't allowed don't see the Auto-invite tab."],
        L["Players who can edit the Guild Info can always use it."],
        L["Only for your guild: Export doesn't send it (ranks differ from one guild to another)."] })
    ruleInfo:SetPoint("LEFT", ruleHeader, "RIGHT", 6, 0)
    local ruleLabel = NewLabel(p, L["Who can use auto-invite"])
    ruleLabel:SetPoint("TOPLEFT", 16, -40)
    local Changed -- set below (the rule calls it)
    local rule = ns.NewAutoInviteRule(p, function() Changed(true) end)
    rule:SetPoint("TOPLEFT", 280, -34)

    -- Guild Alliance: hangs from this anchor, under the rule (whose height follows the ranks).
    local ally = CreateFrame("Frame", nil, p)
    ally:SetHeight(1)
    ally:SetPoint("TOPLEFT", 0, -100)
    ally:SetPoint("RIGHT", p, "RIGHT", 0, 0)
    local allyHeader = NewSectionHeader(p, L["Guild Alliance"])
    allyHeader:SetPoint("TOPLEFT", ally, "TOPLEFT", 8, 0)
    -- Import / Export, right under the section's line: only the alliance's lines (not
    -- auto-invite).
    local exportButton = NewButton(p, L["Export"], 100)
    exportButton:SetPoint("TOPRIGHT", ally, "TOPRIGHT", -26, -28)
    -- Import: a window to paste a setup in (or fill it from GuildUnion).
    local importButton = NewButton(p, L["Import..."], 110)
    importButton:SetPoint("RIGHT", exportButton, "LEFT", -6, 0)

    local message = NewLabel(p, "", "GameFontHighlightSmall")
    local function Say(text, isError)
        message:SetText(text and ((isError and "|cffff4040" or "|cff40ff40") .. text .. "|r") or "")
    end

    Changed = function(ruleOnly)
        dirty = true
        if not ruleOnly then allyDirty = true end
        pending = nil -- changed again after Save: Save again
        p:RefreshDraft()
    end

    -- The guilds
    local step1 = NewLabel(p, "", "GameFontNormal")
    step1:SetPoint("TOPLEFT", ally, "TOPLEFT", 16, -64)
    -- Right of it: Active (the guilds allied with in its tooltip) or Not set up.
    local status = NewLabel(p, "", "GameFontHighlight")
    status:SetPoint("TOPRIGHT", ally, "TOPRIGHT", -28, -64)
    local statusHit = CreateFrame("Frame", nil, p)
    statusHit:SetAllPoints(status)
    statusHit:EnableMouse(true)
    statusHit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
    statusHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The guilds: plain rows, as many as needed (the page scrolls, not this list).
    local GUILD_ROW = 26
    local list = CreateFrame("Frame", nil, p)
    local guildRows = {}
    local function InitGuildRow(row, data)
        if not row.init then
            row.init = true
            RowBackground(row)
            row.name = NewLabel(row, "")
            row.name:SetPoint("LEFT", 6, 0)
            row.name:SetWidth(330)
            row.name:SetJustifyH("LEFT")
            NewLabel(row, L["Tag"], "GameFontNormalSmall"):SetPoint("LEFT", TAG_X, 0)
            row.tag = NewInput(row, 70, 6)
            row.tag:SetPoint("LEFT", TAG_X + 35, 0)
            row.tag:SetScript("OnTextChanged", function(self, user)
                if user and row.data then
                    row.data.tag = strtrim(self:GetText())
                    Changed()
                end
            end)
            row.remove = NewIconButton(row, "remove", L["Remove"])
            row.remove:SetPoint("RIGHT", -10, 0)
            row.remove:SetScript("OnClick", function()
                for i, entry in ipairs(draft.guilds) do
                    if entry == row.data then table.remove(draft.guilds, i) break end
                end
                Changed()
                p:Refresh()
            end)
        end
        row.data = data
        row.name:SetText(data.name .. (data.mine and (" |cff808080(" .. L["your guild"] .. ")|r") or ""))
        if not row.tag:HasFocus() then row.tag:SetText(data.tag or "") end
        row.remove:SetShown(not data.mine)
    end
    list:SetPoint("TOPLEFT", ally, "TOPLEFT", 20, -84)
    list:SetPoint("RIGHT", -20, 0)
    list:SetHeight(GUILD_ROW)
    local function ShowGuilds(guilds)
        for i, data in ipairs(guilds) do
            local row = guildRows[i]
            if not row then
                row = CreateFrame("Frame", nil, list)
                row:SetHeight(GUILD_ROW)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * GUILD_ROW)
                row:SetPoint("RIGHT", list, "RIGHT", 0, 0)
                guildRows[i] = row
            end
            InitGuildRow(row, data)
            row:Show()
        end
        for i = #guilds + 1, #guildRows do guildRows[i]:Hide() end
        list:SetHeight(math.max(1, #guilds) * GUILD_ROW)
    end
    -- What comes under the list hangs from its bottom.
    local below = CreateFrame("Frame", nil, p)
    below:SetHeight(1)
    below:SetPoint("TOPLEFT", list, "BOTTOMLEFT", -20, 0)
    below:SetPoint("RIGHT", p, "RIGHT", 0, 0)

    -- Add a guild: an empty row under the list, same columns (name, tag, button).
    local addName = NewInput(p, 300, 60)
    addName:SetPoint("TOPLEFT", below, "TOPLEFT", 32, -8)
    SetPlaceholder(addName, L["Add a guild..."])
    NewLabel(p, L["Tag"], "GameFontNormalSmall"):SetPoint("LEFT", addName, "LEFT", 20 + TAG_X - 32, 0)
    local addTag = NewInput(p, 70, 6)
    addTag:SetPoint("LEFT", addName, "LEFT", 20 + TAG_X + 35 - 32, 0)
    local addButton = NewButton(p, L["Add"], 90)
    addButton:SetPoint("TOPRIGHT", below, "TOPRIGHT", -26, -8)
    -- An ⓘ right of each field: what the name must be, what the tag is.
    local nameHint = NewInfoIcon(p, { L["Guild name"], L["Exact guild name, as the game writes it (capitals and accents included)."] })
    nameHint:SetPoint("LEFT", addName, "RIGHT", 6, 0)
    local tagHint = NewInfoIcon(p, { L["Tag"], L["Up to 6 letters, no spaces. Shown in front of allied players' names in chat."] })
    tagHint:SetPoint("LEFT", addTag, "RIGHT", 6, 0)
    addButton:SetScript("OnClick", function()
        local name, tag = strtrim(addName:GetText()), strtrim(addTag:GetText())
        if not ns.Alliance.ValidName(name) then Say(L["Type the guild's name."], true) return end
        if not ns.Alliance.ValidTag(tag) then Say(L["The tag must be 1 to 6 letters, no spaces."], true) return end
        for _, entry in ipairs(draft.guilds) do
            if entry.name:lower() == name:lower() then Say(L["This guild is already in the list."], true) return end
        end
        draft.guilds[#draft.guilds + 1] = { name = name, tag = tag }
        addName:SetText("")
        addTag:SetText("")
        Say(nil)
        Changed()
        p:Refresh()
    end)
    addName:SetScript("OnEnterPressed", function() addTag:SetFocus() end)
    addTag:SetScript("OnEnterPressed", function(self) self:ClearFocus() addButton:Click() end)
    -- GuildUnion's allied guilds as setup lines: the guilds already in the list, plus the ones
    -- GuildUnion knows (with its tags), and the current key. They go in the Import window's text
    -- box, to check and import like a pasted setup.
    local function GuildUnionText()
        local guilds = {}
        for _, entry in ipairs(draft.guilds) do guilds[#guilds + 1] = { name = entry.name, tag = entry.tag, mine = entry.mine } end
        for _, gu in ipairs(ns.Alliance.ReadGuildUnion()) do
            local found = false
            for _, entry in ipairs(guilds) do
                if entry.name:lower() == gu.name:lower() then
                    found = true
                    if not entry.tag or entry.tag == "" then entry.tag = gu.tag end
                end
            end
            if not found then guilds[#guilds + 1] = { name = gu.name, tag = gu.tag } end
        end
        return table.concat(ns.Alliance.BuildLines(guilds, draft.key), "\n")
    end

    -- The shared key (small, last before saving: the one officers come back for)
    local step2 = NewLabel(p, "", "GameFontNormal")
    step2:SetPoint("TOPLEFT", below, "TOPLEFT", 16, -48)
    local keyText = NewLabel(p, "", "GameFontHighlight")
    keyText:SetPoint("TOPLEFT", below, "TOPLEFT", 26, -72)
    local keyButton = NewButton(p, "", 170)
    keyButton:SetPoint("LEFT", keyText, "RIGHT", 24, 0)
    keyButton:SetScript("OnClick", function()
        draft.key = ns.Alliance.NewKey()
        Say(nil)
        Changed()
    end)
    local keyHint = NewInfoIcon(p, {})
    keyHint:SetPoint("LEFT", step2, "RIGHT", 6, 0)

    -- Guild relay (Relay.lua): what one La Taverne player of the guild passes on to the allied
    -- guilds for the members without it. My guild's own line (LT:r), like auto-invite's: Export
    -- doesn't send it. A box per job (guild chat for now); all ticked: no line ----------------
    local relayHeader = NewSectionHeader(p, L["Guild relay"])
    relayHeader:SetPoint("TOPLEFT", below, "TOPLEFT", 8, -116)
    NewInfoIcon(p, { L["Guild relay"],
        L["Members who don't run La Taverne can't share their guild chat with the allied guilds themselves. One La Taverne player of your guild passes it on for them (the relay), picked on its own among those online."],
        L["OpenMap positions: the places your members without La Taverne share through OpenMap (its option Share where you are), passed on to the allied guilds' maps. Your own guild already sees them through OpenMap."],
        L["Saved in the Guild Info, for your guild only: Export doesn't send it."],
        L["Each player can also stop relaying, in Options."] }):SetPoint("LEFT", relayHeader, "RIGHT", 6, 0)
    NewLabel(p, L["For members without La Taverne"]):SetPoint("TOPLEFT", below, "TOPLEFT", 16, -150)
    -- (Checked in RefreshDraft from relayDraft: the rule being edited.)
    local relayChecks = {}
    for i, job in ipairs(ns.Relay:GetJobs()) do
        local cb = NewCheckbox(p, ns.Relay.JobText(job), function(self)
            relayDraft = ns.Alliance.RelayRuleWith(relayDraft, job, self:GetChecked(), ns.Relay:GetJobs())
            Changed(true)
        end)
        cb:SetPoint("TOPLEFT", below, "TOPLEFT", 276 + (i - 1) * 180, -144)
        cb.job = job
        relayChecks[i] = cb
    end

    -- Save them to the Guild Info, with a preview of La Taverne's lines ---------------------
    local saveHeader = NewSectionHeader(p, L["Save to your Guild Info"])
    saveHeader:SetPoint("TOPLEFT", below, "TOPLEFT", 8, -186)
    local previewLabel = NewLabel(p, "", "GameFontDisableSmall")
    previewLabel:SetPoint("TOPLEFT", below, "TOPLEFT", 26, -214)
    previewLabel:SetPoint("RIGHT", -8, 0)
    previewLabel:SetJustifyH("LEFT")
    local preview = CreateFrame("Frame", nil, p, "BackdropTemplate")
    preview:SetPoint("TOPLEFT", below, "TOPLEFT", 24, -230)
    preview:SetPoint("RIGHT", -8, 0)
    preview:SetHeight(76)
    BoxBackdrop(preview, { 0, 0, 0, 0.35 }, { 0.4, 0.4, 0.4, 1 })
    local previewText = preview:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    previewText:SetPoint("TOPLEFT", 8, -7)
    previewText:SetPoint("BOTTOMRIGHT", -8, 6)
    previewText:SetJustifyH("LEFT")
    previewText:SetJustifyV("TOP")

    local saveButton = NewButton(p, L["Save"], 160, 24)
    saveButton:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", 0, -10)
    local cancelButton = NewButton(p, L["Cancel"], 160, 24)
    cancelButton:SetPoint("LEFT", saveButton, "RIGHT", 8, 0)
    local countText = NewLabel(p, "", "GameFontDisableSmall")
    countText:SetPoint("LEFT", cancelButton, "RIGHT", 12, 0)
    -- Under Save: unsaved changes or an imported setup, then the result of the last action
    local banner = NewLabel(p, "", "GameFontHighlightSmall")
    banner:SetPoint("TOPLEFT", saveButton, "BOTTOMLEFT", 2, -8)
    banner:SetPoint("RIGHT", -8, 0)
    banner:SetJustifyH("LEFT")
    message:SetPoint("TOPLEFT", banner, "BOTTOMLEFT", 0, -4)
    message:SetPoint("RIGHT", -8, 0)
    message:SetJustifyH("LEFT")

    local function Problem()
        local others = 0
        for _, entry in ipairs(draft.guilds) do
            if not ns.Alliance.ValidTag(entry.tag) then return L["The tag must be 1 to 6 letters, no spaces."] .. " (" .. entry.name .. ")" end
            if not entry.mine then others = others + 1 end
        end
        if others > 0 and not draft.key then return L["Create the shared key first."] end
        -- "Only some ranks" with none ticked would mean nobody: say so instead of saving it.
        local r = rule:GetRule()
        if type(r) == "table" and next(r) == nil then return L["Tick at least one rank, or pick Nobody."] end
        return nil
    end

    saveButton:SetScript("OnClick", function()
        local problem = Problem()
        if problem then Say(problem, true) return end
        local ok, err, paste = ns.Alliance:Save(draft.guilds, draft.key, rule:GetRule(), relayDraft)
        if not ok then
            Say(err, true)
        elseif paste then
            -- Real guild: the game won't let addons write the Guild Info, the officer pastes it.
            -- The page stays unsaved until the Guild Info is read back with the new lines.
            -- Test mode: the same window, pasted in the test guild window's Guild Info instead.
            imported = false
            pending = LinesSig(ns.Alliance.InfoLines(draft.guilds, draft.key, rule:GetRule(), relayDraft))
            Say(nil)
            ns.TextDialog({
                kind = "guildinfo", -- closed on its own once the Guild Info has the lines
                title = L["Paste into the Guild Info"],
                -- Test mode: the same steps, in the test guild window.
                hint = L["The game doesn't let addons write the Guild Info: you paste it yourself. This text is your whole Guild Info, with La Taverne's lines updated and the rest unchanged."]
                    .. "\n\n" .. "1. " .. L["Copy it: Ctrl+C (it's already selected)."]
                    .. "\n" .. "2. " .. (ns.Guild:ShowsSandbox() and L["Open the test guild window (button above La Taverne's window)."]
                        or L["Open the guild window, then the Guild Info."])
                    .. "\n" .. "3. |cffff9900" .. L["Replace everything: Ctrl+A to select all, then Ctrl+V. Don't add it at the end."] .. "|r"
                    .. "\n" .. "4. " .. (ns.Guild:ShowsSandbox() and L["Click Save there."] or L["Accept."])
                    .. "\n\n" .. L["La Taverne sees it within a few seconds, and this page shows it saved."],
                text = paste,
                selectAll = true,
            })
        end
        p:Refresh()
    end)
    cancelButton:SetScript("OnClick", function()
        draft = ns.Alliance:GetDraft()
        rule:Reset()
        relayDraft = ns.Alliance:GetRelayRule()
        dirty, allyDirty, imported, pending = false, false, false, nil
        Say(nil)
        p:Refresh()
    end)

    -- Export / Import dialogs ----------------------------------------------------------------
    exportButton:SetScript("OnClick", function()
        ns.TextDialog({
            title = L["Export the Guild Alliance setup"],
            hint = L["Send this to an officer of each allied guild (whisper, Discord...)."]
                .. "\n\n" .. "1. " .. L["Copy it: Ctrl+C (it's already selected)."]
                .. "\n" .. "2. " .. L["They open La Taverne, Configuration tab, Import..., paste it and click Import."]
                .. "\n" .. "3. " .. L["They check it, then Save (and paste into their Guild Info)."],
            text = table.concat(ns.Alliance.BuildLines(draft.guilds, draft.key), "\n"),
            selectAll = true,
        })
    end)

    local function ImportPasted()
        ns.TextDialog({
            title = L["Import a Guild Alliance setup"],
            hint = L["Paste the setup an officer of an allied guild sent you (Ctrl+V), then click Import."]
                .. "\n\n" .. L["Nothing changes yet: the Configuration page shows it, you check it, then Save."],
            text = "",
            button = L["Import"],
            -- GuildUnion's guilds, written in the text box like a pasted setup.
            extra = {
                text = L["From GuildUnion"],
                fill = GuildUnionText,
                enabled = #ns.Alliance.ReadGuildUnion() > 0,
                tooltip = { L["From GuildUnion"], #ns.Alliance.ReadGuildUnion() > 0
                    and L["Writes the allied guilds GuildUnion knows (with their tags) in the box, added to the ones already in the list. Check them, then Import."]
                    or L["GuildUnion has no allied guilds to import."] },
            },
            onButton = function(text)
                local parsed = ns.Alliance.Parse(text)
                if parsed.count == 0 and not parsed.key then
                    Say(L["No La Taverne lines (LT:) found in the text."], true)
                    return
                end
                local fresh = { guilds = {}, key = parsed.key or draft.key }
                local mineEntry
                for _, entry in pairs(parsed.guilds) do
                    local item = { name = entry.name, tag = entry.tag, mine = ns.Guild:IsMyGuild(entry.name) }
                    if item.mine then mineEntry = item else fresh.guilds[#fresh.guilds + 1] = item end
                end
                table.sort(fresh.guilds, function(a, b) return a.name < b.name end)
                if not mineEntry then
                    for _, entry in ipairs(draft.guilds) do if entry.mine then mineEntry = entry end end
                end
                if mineEntry then table.insert(fresh.guilds, 1, mineEntry) end
                draft = fresh
                imported = true
                Say(nil)
                Changed()
                p:Refresh()
            end,
        })
    end
    importButton:SetScript("OnClick", function() ImportPasted() end)

    -- Display ------------------------------------------------------------------------------------
    function p:RefreshDraft()
        local others = 0
        for _, entry in ipairs(draft.guilds) do
            if not entry.mine then others = others + 1 end
        end
        step1:SetText(PartTitle(L["Member guilds"], others > 0))
        -- The key only means something with an allied guild in the list: greyed until then.
        local needKey = others > 0
        step2:SetText(needKey and PartTitle(L["Shared key"], draft.key ~= nil)
            or ("|cff808080" .. L["Shared key"] .. "|r"))
        -- The rank list sets the height of the Auto-invite section; the rest follows it.
        rule:Refresh()
        ally:SetPoint("TOPLEFT", 0, -34 - rule:GetHeight() - 30)

        if pending then
            banner:SetText("|cffff9900" .. L["Waiting for the Guild Info: paste the text there and accept. This page follows once it's read."] .. "|r")
        elseif imported then
            banner:SetText("|cffff9900" .. L["Imported setup shown below. It is not applied yet: click Save to apply it, or Cancel."] .. "|r")
        elseif dirty then
            banner:SetText("|cffff9900" .. L["Changes not saved yet: click Save to apply them, or Cancel."] .. "|r")
        else
            banner:SetText("")
        end

        keyButton:SetEnabled(needKey)
        if not needKey then
            keyText:SetText("|cff808080" .. L["Add an allied guild first."] .. "|r")
            keyButton:SetText(draft.key and L["Change the key"] or L["Create the key"])
            keyHint.lines = { L["Shared key"], L["Every guild of the Guild Alliance uses the same key. La Taverne makes one for you."] }
        elseif draft.key then
            keyText:SetText(draft.key)
            keyButton:SetText(L["Change the key"])
            keyHint.lines = { L["Shared key"], L["Every guild of the Guild Alliance uses the same key. La Taverne makes one for you."],
                L["Members who leave the guild lose access on their own: La Taverne only reads the key from their current guild's Guild Info. Someone who wrote the key down could still listen with a modified addon, so change it if that matters (for example someone left on bad terms). Then export the new setup to the other guilds."] }
        else
            keyText:SetText("|cff808080" .. L["No key yet."] .. "|r")
            keyButton:SetText(L["Create the key"])
            keyHint.lines = { L["Shared key"], L["Every guild of the Guild Alliance uses the same key. La Taverne makes one for you."] }
        end

        for _, cb in ipairs(relayChecks) do cb:SetChecked(ns.Alliance.RelayRuleAllows(relayDraft, cb.job)) end

        -- Every line La Taverne writes, the auto-invite and relay ones included; the box fits them.
        local lines = ns.Alliance.InfoLines(draft.guilds, draft.key, rule:GetRule(), relayDraft)
        -- Each line in its section's color: my guild's own (auto-invite, relay) gold, alliance
        -- blue (like the tags).
        local shown = {}
        for i, line in ipairs(lines) do
            local own = line:match("^LT:ai:") or line:match("^LT:r:")
            shown[i] = (own and "|cffffd100" or "|cff8fb8e8") .. line .. "|r"
        end
        previewText:SetText(table.concat(shown, "\n"))
        preview:SetHeight(math.max(36, #lines * 14 + 16))
        if dirty then
            previewLabel:SetText(L["Preview of La Taverne's lines in the Guild Info. The rest of the Guild Info stays as it is."])
        else
            previewLabel:SetText(L["La Taverne's lines in the Guild Info now:"])
        end

        if ns.Guild:ShowsSandbox() then
            countText:SetText("")
        else
            local total = #ns.Alliance.ReplaceLines(GetGuildInfoText and GetGuildInfoText() or "", lines)
            countText:SetText(L["Guild Info: %d / %d letters"]:format(total, ns.Alliance.INFO_MAX))
        end
        saveButton:SetEnabled(dirty)
        cancelButton:SetEnabled(dirty)
        -- Export: the alliance as saved (the auto-invite rule isn't in it).
        exportButton:SetEnabled(not allyDirty and not imported and ns.Alliance:IsActive()
            and ns.Alliance:GetKey() == draft.key)
        -- The whole height, for the scroll: the steps down to the two lines under Save.
        self:SetHeight(34 + rule:GetHeight() + 30 + 84 + list:GetHeight() + 230 + preview:GetHeight() + 10 + 24 + 8 + 44)
    end

    function p:Refresh()
        -- The pasted lines are in the Guild Info: saved.
        if pending then
            local now = ns.Alliance:GetDraft()
            if LinesSig(ns.Alliance.InfoLines(now.guilds, ns.Alliance:GetKey(), ns.Alliance:GetAutoInvite(),
                    ns.Alliance:GetRelayRule())) == pending then
                pending, dirty, allyDirty = nil, false, false
                Say(L["Saved: the Guild Info has the new lines."])
                ns.CloseTextDialog("guildinfo")
            end
        end
        if not draft or not dirty then
            draft = ns.Alliance:GetDraft()
            rule:Reset()
            relayDraft = ns.Alliance:GetRelayRule()
        end


        local names = {}
        for _, entry in ipairs(ns.Alliance:GetGuilds()) do
            if not ns.Guild:IsMyGuild(entry.name) then names[#names + 1] = entry.name end
        end
        if ns.Alliance:IsActive() then
            status:SetText("|cff40ff40" .. L["Active"] .. "|r")
            statusHit.tooltip = { L["Active"], L["Allied with: %s"]:format(table.concat(names, ", ")) }
        else
            status:SetText("|cff808080" .. L["Not set up"] .. "|r")
            statusHit.tooltip = nil
        end
        ShowGuilds(draft.guilds)
        self:RefreshDraft()
    end
    outer.Refresh = function() p:Refresh() end
    -- Waiting for the pasted lines: check each time the Guild Info is read, even with La
    -- Taverne's window closed (the guild window is in front while pasting).
    ns.Alliance:OnChange(function() if pending then p:Refresh() end end)
    return outer
end

-- Alliance tab ------------------------------------------------------------------------------
-- The Guild Alliance itself, nothing that belongs to Groups: one card per guild (mine first),
-- and in each allied guild's card the players heard from, with whether their guild confirmed
-- them. The channel's state and my shared chat setting at the top. Officers change the
-- alliance on the Setup page; the shared chat switch is in Options.

-- (The tab's own locals stay in a do block, only BuildNetworkPanel comes out: the file's main
-- chunk would pass Lua's limit of 200 locals.)
local BuildNetworkPanel
do
local READY_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t"
local WAIT_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t"
local NO_ICON = "|TInterface\\RaidFrame\\ReadyCheck-NotReady:14:14|t"

-- A player's vouching state as an icon and one word, plus the full line for the tooltip.
local VOUCH_SHORT = {
    confirmed = { READY_ICON, "20ff20", "confirmed" },
    unverified = { WAIT_ICON, "ff9900", "not checked: nobody from their guild online" },
    disputed = { WAIT_ICON, "ff9900", "disputed" },
    denied = { NO_ICON, "ff4040", "not in this guild" },
}

-- A relayed player's (Vouch.lua: a member without La Taverne, heard through their guild's
-- relay) the same way. confirmed: "talks in their guild chat" when their relay vouched for them.
local RELAYED_SHORT = {
    confirmed = { READY_ICON, "20ff20", "confirmed" },
    unverified = { WAIT_ICON, "ff9900", "not checked: relay not checked yet" },
    disputed = { WAIT_ICON, "ff9900", "disputed" },
    denied = { NO_ICON, "ff4040", "not in this guild" },
}
local LYNX_GREY = "|TInterface\\AddOns\\LaTaverne\\media\\lynx_icon_grey:0|t "

-- Advanced mode (Options): a player's vouching tier (Vouch.lua) as the tooltip's last line.
local function AddTierLine(tip, line)
    if ns.db.advanced and line then tip[#tip + 1] = "|cffa0a0a0" .. line .. "|r" end
end

local CARD_HEADER, CARD_ROW, CARD_GAP = 34, 24, 12

-- A party invite, the game's way (the game says why when it can't).
local function InviteToGroup(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name) elseif InviteUnit then InviteUnit(name) end
end

-- Right-click on a player of the Alliance page: /who (another guild's player not confirmed yet:
-- a confirmed one needs no more proof), whisper, invite.
local function PlayerMenu(name, canWho)
    return function(_, root)
        root:CreateTitle(name)
        if canWho and ns.Vouch:CanWho() then
            local who = root:CreateButton(L["Check with /who"], function() ns.Vouch:WhoPlayer(name) end)
            who:SetEnabled(not ns.Vouch:WhoBusy())
            who:SetTooltip(function(tip)
                tip:SetText(L["Check with /who"], 1, 0.82, 0)
                tip:AddLine(L["The game says which guild this player is in: proof no player can fake. One search every few seconds."], 1, 1, 1, true)
            end)
        end
        root:CreateButton(L["Whisper"], function() Whisper(name) end)
        root:CreateButton(L["Invite to a group"], function() InviteToGroup(name) end)
    end
end

local FOLD_OPEN = "|TInterface\\Buttons\\UI-MinusButton-Up:16:16|t "
local FOLD_CLOSED = "|TInterface\\Buttons\\UI-PlusButton-Up:16:16|t "

-- Rows: a guild's card header (folds the card), its relay (Relay.lua: who passes on its members
-- without La Taverne; mine: me too), a player, a note, or the gap between two cards.
local function InitAllianceRow(row, item)
    if not row.built then
        row.card = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.card:SetPoint("TOPLEFT", 0, 0)
        row.card:SetPoint("BOTTOMRIGHT", 0, 2)
        BoxBackdrop(row.card, { 1, 0.82, 0, 0.08 }, { 1, 0.82, 0, 0.7 })
        row.title = NewLabel(row, nil, "GameFontNormalLarge")
        row.title:SetPoint("LEFT", 10, 1)
        row.side = NewLabel(row, nil, "GameFontHighlightSmall")
        row.side:SetPoint("RIGHT", -12, 1)
        row.name = NewLabel(row)
        row.name:SetPoint("LEFT", 26, 0)
        row.seen = NewLabel(row, nil, "GameFontDisableSmall")
        row.seen:SetPoint("RIGHT", -12, 0)
        row.state = NewLabel(row, nil, "GameFontHighlightSmall")
        row.state:SetPoint("LEFT", 260, 0)
        row.state:SetPoint("RIGHT", row.seen, "LEFT", -10, 0) -- a long state is cut, never over the time
        row.state:SetJustifyH("LEFT")
        row.state:SetWordWrap(false)
        row.note = NewLabel(row, nil, "GameFontDisable")
        row.note:SetPoint("LEFT", 26, 0)
        row.hit = CreateFrame("Button", nil, row)
        row.hit:SetAllPoints()
        row.hit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
        row.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- (folding on the press: see InitBrowseRow)
        row.hit:RegisterForClicks("LeftButtonDown", "RightButtonUp")
        row.hit:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                if self.menu then ns.ContextMenu(self, self.menu) end
            elseif self.onClick then
                self.onClick()
            end
        end)
        -- Another guild's relay not checked yet: a /who of it, next to its name (what it passes on
        -- is only as checked as it is).
        row.who = NewButton(row, L["Check identity"], 120, 18)
        -- (as wide as its text, in any language: the relay's state keeps the rest of the row)
        local text = row.who:GetFontString()
        if text then row.who:SetWidth(math.ceil(text:GetStringWidth()) + 20) end
        row.who:SetPoint("RIGHT", row.seen, "LEFT", -8, 0)
        row.who:SetFrameLevel(row.hit:GetFrameLevel() + 2)
        row.who:SetScript("OnClick", function(self) if self.name then ns.Vouch:WhoPlayer(self.name) end end)
        row.who:SetScript("OnEnter", function(self)
            ShowTooltip(self, { L["Check with /who"],
                L["This relay isn't checked yet: what it passes on isn't either. The game says which guild it is in: proof no player can fake."],
                L["One search every few seconds."] })
        end)
        row.who:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.built = true
    end
    local whoName = item.kind == "relay" and item.whoName or nil
    row.who:SetShown(whoName ~= nil)
    row.who.name = whoName
    row.who:SetEnabled(not ns.Vouch:WhoBusy())
    -- A long state is cut before the button, never under it.
    row.state:SetPoint("RIGHT", whoName and row.who or row.seen, "LEFT", -10, 0)
    local header, player, relay = item.kind == "guild", item.kind == "player", item.kind == "relay"
    local note = item.kind == "note"
    -- Relayed players: their own folded part of the card (sub), then a row each (relayedRow).
    local sub, relayedRow = item.kind == "subhead", item.kind == "relayed"
    row.card:SetShown(header)
    row.title:SetShown(header)
    row.side:SetShown(header)
    row.name:SetShown(player or relay or sub or relayedRow)
    row.state:SetShown(player or relay or relayedRow)
    row.seen:SetShown(player or relay or relayedRow)
    row.note:SetShown(note)
    row.hit:EnableMouse(header or player or relay or sub or relayedRow)
    row.hit.tooltip = nil
    row.hit.onClick = item.onClick
    row.hit.menu = (player or relayedRow)
        and PlayerMenu(item.player.name, not item.mine and item.player.state ~= "confirmed") or nil
    if header then
        row.title:SetText((item.open and FOLD_OPEN or FOLD_CLOSED) .. item.name
            .. "  |cff8fb8e8[" .. (item.tag or "?") .. "]|r"
            .. (item.mine and ("  |cff808080" .. L["your guild"] .. "|r") or ""))
        row.side:SetText(item.side or "")
        row.hit.tooltip = item.tooltip
    elseif relay then
        row.name:SetText("|cffc0c0c0" .. item.label .. "|r")
        row.state:SetText(item.state or "")
        row.seen:SetText(item.heard and Ago(item.heard) or "")
        row.hit.tooltip = item.tooltip
    elseif sub then
        row.name:SetText((item.open and FOLD_OPEN or FOLD_CLOSED) .. "|cffc0c0c0" .. item.text .. "|r")
        row.hit.tooltip = item.tooltip
    elseif relayedRow then
        local p = item.player
        row.name:SetText(LYNX_GREY .. (p.online and p.name or ("|cff9d9d9d" .. p.name .. "|r")))
        local short = RELAYED_SHORT[p.state]
        local label = short and L[short[3]]
        if p.state == "confirmed" and p.source == "relay" then label = L["talks in their guild chat"] end
        row.state:SetText((short and (short[1] .. " |cff" .. short[2] .. label .. "|r")
            or ("|cff808080" .. L["on the map only"] .. "|r"))
            .. ((p.hidden or 0) > 0 and ("  |cffff4040" .. format(L["%d hidden"], p.hidden) .. "|r") or ""))
        local tip = { p.name .. "  |cff8fb8e8[" .. (p.tag or p.guild or "?") .. "]|r", ns.Vouch.StateText(p),
            L["Doesn't run La Taverne: their guild chat and map position reach you through their guild's relay."] }
        if (p.hidden or 0) > 0 then tip[#tip + 1] = format(L["%d messages hidden this session."], p.hidden) end
        if p.seen then tip[#tip + 1] = L["Last heard from:"] .. " " .. Ago(p.seen) end
        AddTierLine(tip, p.tierLine)
        tip[#tip + 1] = "|cff808080" .. ((p.state == "confirmed" or not ns.Vouch:CanWho()) and L["Right-click: whisper, invite."]
            or L["Right-click: /who, whisper, invite."]) .. "|r"
        row.hit.tooltip = tip
        row.seen:SetText(p.seen and Ago(p.seen) or "")
    elseif player then
        local p = item.player
        -- Not heard from lately (or only seen before this session): greyed.
        if item.mine then
            row.name:SetText(p.online and NameText(p.name, p.class) or ("|cff9d9d9d" .. p.name .. "|r"))
            local ver = ns.Comm:GetVersion(p.name)
            local old = ver and ns.version ~= "?" and ns.CompareVersions(ver, ns.version) < 0
            -- The version always, and "(old version)" after it in orange when it's behind mine.
            row.state:SetText(not p.online and ("|cff808080" .. L["offline"] .. "|r")
                or ("|cff808080" .. (ver and ("La Taverne v" .. ver) or "La Taverne") .. "|r"
                    .. (old and ("  |cffff9900" .. L["(old version)"] .. "|r") or "")))
            row.hit.tooltip = { NameText(p.name, p.class),
                ver and ("La Taverne v" .. ver) or "La Taverne",
                p.seen and (L["Last heard from:"] .. " " .. Ago(p.seen)) or nil }
        else
            local short = VOUCH_SHORT[p.state]
            row.name:SetText(p.online and NameText(p.name, p.class) or ("|cff9d9d9d" .. p.name .. "|r"))
            if p.remembered then
                row.state:SetText("|cff808080" .. L["Not heard since you logged in"] .. "|r")
            else
                -- Denied: how many of their messages were hidden this session.
                row.state:SetText((short and (short[1] .. " |cff" .. short[2] .. L[short[3]] .. "|r")
                    or ("|cff808080" .. (p.state and L["Checking..."] or L["online, not checked yet"]) .. "|r"))
                    .. ((p.hidden or 0) > 0 and ("  |cffff4040" .. format(L["%d hidden"], p.hidden) .. "|r") or ""))
            end
            row.hit.tooltip = { NameText(p.name, p.class) .. "  |cff8fb8e8[" .. (p.tag or p.guild or "?") .. "]|r",
                p.remembered and L["Seen before, not heard from since you logged in."] or ns.Vouch.StateText(p) }
            if (p.hidden or 0) > 0 then
                row.hit.tooltip[#row.hit.tooltip + 1] = format(L["%d messages hidden this session."], p.hidden)
            end
            if p.seen then row.hit.tooltip[#row.hit.tooltip + 1] = L["Last heard from:"] .. " " .. Ago(p.seen) end
            if not p.remembered then AddTierLine(row.hit.tooltip, p.tierLine) end
        end
        local level = LevelLine(p.level)
        if level then table.insert(row.hit.tooltip, 2, level) end
        row.hit.tooltip[#row.hit.tooltip + 1] = "|cff808080"
            .. ((item.mine or p.state == "confirmed" or not ns.Vouch:CanWho()) and L["Right-click: whisper, invite."]
                or L["Right-click: /who, whisper, invite."]) .. "|r"
        row.seen:SetText(p.seen and Ago(p.seen) or "")
    else
        row.note:SetText(item.text)
    end
end

local function AllianceRowHeight(item)
    if item.kind == "guild" then return CARD_HEADER end
    if item.kind == "gap" then return CARD_GAP end
    return CARD_ROW
end

function BuildNetworkPanel()
    local p = NewPanel()
    NewPageTitle(p, L["Guild Alliance"], { L["Guild Alliance"],
        L["Guilds linked together: their groups, available players and guild chat are shared, as if it were one guild."],
        L["Their guild is checked: what the game shows (group, target, nameplate), your other characters' guild rosters, or their guild's members. Players shown in another guild are ignored."],
        L["Not checked yet: nobody from their guild was online to confirm them. They still get through, and are checked again later."],
        L["Disputed: someone says they aren't in that guild, but nobody vouches for that someone. They still get through."],
        L["Auto-invite waits for your click for players not checked yet or disputed."] })
    -- Top right: Setup (players who can edit the Guild Info), then the channel left of it.
    local setupPage = NewButton(p, L["Setup"], 130, 24)
    setupPage:SetPoint("TOPRIGHT", -2, -4)
    setupPage:SetScript("OnClick", function() UI:ShowPage("officers") end)
    local status = NewLabel(p, "", "GameFontHighlight")
    local statusHit = CreateFrame("Frame", nil, p)
    statusHit:SetAllPoints(status)
    statusHit:EnableMouse(true)
    statusHit:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Guild Alliance channel"],
            L["The hidden channel the allied guilds talk on. Ready: groups, availability and shared chat go through."] })
    end)
    statusHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- Folded cards, per guild (lowercased name). openRelayed: each card's relayed players' part
    -- (folded by default: a big guild's chat brings many).
    p.open = {}
    p.openRelayed = {}
    -- My guild's members with La Taverne: asked once when the page opens.
    p:SetScript("OnShow", function() ns.Presence:AskWho() end)

    -- Under the title: how the players are sorted (kept), and whether offline ones show, mixed in
    -- (greyed), for every guild at once (kept).
    local SORTS = { { "name", L["Name"] }, { "seen", L["Last heard from"] }, { "version", L["Version"] } }
    local sortLabel = NewLabel(p, L["Sort by"])
    sortLabel:SetPoint("TOPLEFT", 8, -52)
    local sortChoice = ns.NewDropdown(p)
    sortChoice:SetWidth(170)
    sortChoice:SetPoint("LEFT", sortLabel, "RIGHT", 10, 0)
    sortChoice:SetupMenu(function(_, root)
        for _, s in ipairs(SORTS) do
            root:CreateRadio(s[2], function() return (ns.db.allianceSort or "name") == s[1] end, function()
                ns.db.allianceSort = s[1] ~= "name" and s[1] or nil
                wipe(p.order) -- (sorted again at once)
                p:Refresh()
            end)
        end
    end)
    local offlineCheck = NewCheckbox(p, L["Show offline players"], function(self)
        ns.db.allianceOffline = self:GetChecked() and true or nil
        wipe(p.order)
        p:Refresh()
    end)
    offlineCheck:SetPoint("LEFT", sortChoice, "RIGHT", 20, 0)
    offlineCheck:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Show offline players"], L["Players not heard from lately, or only seen before this session, greyed, in the list with the others. For every guild."] })
    end)
    offlineCheck:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- The order stays put for SORT_EVERY seconds (whatever the sort): rows don't jump around as
    -- players answer or move up in "last heard from". Players new in the meantime go at the end
    -- until the next sort. [guild key] = { at = GetTime(), rank = { [name key] = n } }.
    local SORT_EVERY = 10
    p.order = {}
    local function Sorted(players, gkey)
        local mode = ns.db.allianceSort or "name"
        local function ByName(a, b) return a.name < b.name end
        local cached = p.order[gkey]
        if not cached or GetTime() - cached.at >= SORT_EVERY then
            local less = ByName
            if mode == "seen" then
                less = function(a, b)
                    if (a.seen or 0) ~= (b.seen or 0) then return (a.seen or 0) > (b.seen or 0) end
                    return a.name < b.name
                end
            elseif mode == "version" then
                -- Oldest version first (who needs to update), unknown last.
                less = function(a, b)
                    local va, vb = ns.Comm:GetVersion(a.name), ns.Comm:GetVersion(b.name)
                    if va and vb and va ~= vb then return ns.CompareVersions(va, vb) < 0 end
                    if (va ~= nil) ~= (vb ~= nil) then return va ~= nil end
                    return a.name < b.name
                end
            end
            table.sort(players, less)
            local rank = {}
            for i, pl in ipairs(players) do rank[ns.NameKey(pl.name) or pl.name] = i end
            p.order[gkey] = { at = GetTime(), rank = rank }
            -- (Sorted again once it's due, even with nothing new arriving.)
            C_Timer.After(SORT_EVERY + 0.1, function() if p:IsShown() then p:Refresh() end end)
            return players
        end
        local rank, last = cached.rank, #players + 1000
        table.sort(players, function(a, b)
            local ra, rb = rank[ns.NameKey(a.name) or a.name] or last, rank[ns.NameKey(b.name) or b.name] or last
            if ra ~= rb then return ra < rb end
            return a.name < b.name
        end)
        return players
    end

    local list = NewScrollList(p, AllianceRowHeight, InitAllianceRow)
    list:SetPoint("TOPLEFT", 0, -78)
    list:SetPoint("BOTTOMRIGHT", -20, 0)

    -- Not set up yet: a short explanation, and the way to the setup for officers.
    local empty = NewLabel(p, L["Your guild isn't linked to other guilds yet."], "GameFontDisable")
    empty:SetPoint("TOP", 0, -120)
    local emptyHint = NewLabel(p, L["Officers set it up on the Setup tab."], "GameFontDisableSmall")
    emptyHint:SetPoint("TOP", empty, "BOTTOM", 0, -6)
    local setup = NewButton(p, L["Set up the Guild Alliance"], 220)
    setup:SetPoint("TOP", emptyHint, "BOTTOM", 0, -12)
    setup:SetScript("OnClick", function() UI:ShowPage("officers") end)

    -- A guild's relay row tooltip (Relay.lua). entry: its relay, or nil; playersOnline: someone
    -- of that guild with La Taverne is online (who could relay).
    local function RelayTooltip(g, job, entry, playersOnline)
        local lines = { format(L["Relay: %s"], ns.Relay.JobText(job)),
            job == "map" and L["One La Taverne player of the guild passes on to the allied guilds the map positions of its members who share them through OpenMap without La Taverne: the relay. Picked on its own, as for the guild chat."]
            or L["One La Taverne player of the guild passes on the guild chat of its members without La Taverne to the allied guilds: the relay. Picked on its own: players in a city first, then elsewhere, then those who just fought; in a raid group or away for long only as a last resort."] }
        local _, why = ns.Relay:GetStatus(g.name, job)
        if entry then
            if entry.since then lines[#lines + 1] = format(L["Relaying since %s."], date("%H:%M", entry.since)) end
            if entry.sent and job == "map" then
                lines[#lines + 1] = format(L["Lately: %d positions sent, %d waiting at most."], entry.sent, entry.maxq or 0)
            elseif entry.sent then
                lines[#lines + 1] = format(L["Lately: %d lines sent, %d waiting at most."], entry.sent, entry.maxq or 0)
            end
        elseif why == "officers" or (g.mine and ns.Alliance:IsInfoKnown() and not ns.Alliance:RelayAllows(job)) then
            lines[#lines + 1] = L["Turned off by the guild's officers (Guild Info)."]
        elseif g.mine then
            lines[#lines + 1] = L["Nobody relays right now: the allied guilds don't see your members without La Taverne."]
        elseif playersOnline then
            lines[#lines + 1] = L["Nobody relays right now: you don't see their members without La Taverne."]
        else
            lines[#lines + 1] = L["Nobody of this guild with La Taverne is online to relay."]
        end
        -- Advanced mode: how checked another guild's relay is (what it passes on is no more).
        if entry and not g.mine and not ns.IsMe(entry.name) then AddTierLine(lines, ns.Vouch:TierLine(entry.name, g.name)) end
        return lines
    end

    function p:Refresh()
        local active = ns.Alliance:IsActive()
        local officer = ns.Guild:IsOfficer() and ns.Alliance:IsLoaded()
        setupPage:SetShown(officer)
        status:ClearAllPoints()
        if officer then status:SetPoint("RIGHT", setupPage, "LEFT", -14, 0) else status:SetPoint("TOPRIGHT", -8, -12) end
        list:SetShown(active)
        status:SetShown(active)
        sortLabel:SetShown(active)
        sortChoice:SetShown(active)
        offlineCheck:SetShown(active)
        offlineCheck:SetChecked(ns.db.allianceOffline == true)
        if sortChoice.GenerateMenu then sortChoice:GenerateMenu() end
        empty:SetShown(not active)
        emptyHint:SetShown(not active)
        -- Just after login the Guild Info isn't read yet: say so, not "not linked".
        if not ns.Alliance:IsLoaded() then
            empty:SetText(L["Reading the Guild Info..."])
            emptyHint:SetText(L["A few seconds after logging in."])
            setup:Hide()
            return
        end
        empty:SetText(L["Your guild isn't linked to other guilds yet."])
        setup:SetShown(not active and ns.Guild:IsOfficer() and true or false)
        emptyHint:SetText(ns.Guild:IsOfficer() and L["You can set it up: you can edit the Guild Info."]
            or L["Officers set it up on the Setup tab."])
        if not active then return end

        status:SetText(L["Channel:"] .. " " .. ns.Comm:AllyStatusText())

        -- Players heard from, by guild (mine: my guild's members with La Taverne).
        local byGuild = {}
        for _, pl in ipairs(ns.Vouch:GetPlayers()) do
            local key = (pl.guild or ""):lower()
            byGuild[key] = byGuild[key] or {}
            table.insert(byGuild[key], pl)
        end
        -- Their members without La Taverne, heard through their relay (Vouch.lua), apart.
        local relayedByGuild = {}
        for _, pl in ipairs(ns.Vouch:GetRelayed()) do
            local key = (pl.guild or ""):lower()
            relayedByGuild[key] = relayedByGuild[key] or {}
            table.insert(relayedByGuild[key], pl)
        end
        -- Activity per guild: open groups and available players (mine: no tag).
        local byTag = {}
        for _, entry in ipairs(ns.Alliance:GetGuilds()) do
            if entry.tag then byTag[entry.tag:lower()] = entry.name:lower() end
        end
        local mineKey = (ns.Guild:GetName() or ""):lower()
        local activity = {}
        local function Count(tag, field)
            local key = mineKey
            if tag then
                key = byTag[tag:lower()]
                if not key then return end -- a tag no longer in the setup: not my guild's
            end
            activity[key] = activity[key] or { groups = 0, available = 0 }
            activity[key][field] = activity[key][field] + 1
        end
        for _, l in ipairs(ns.Groups:GetListings()) do
            if ns.Groups:IsOpen(l) then Count(l.tag, "groups") end
        end
        for _, a in ipairs(ns.Players:GetAvailable()) do Count(a.tag, "available") end
        if ns.Players:IsActive() then Count(nil, "available") end

        -- My guild first, then the others in the setup's order.
        local guilds = {}
        for _, entry in ipairs(ns.Alliance:GetGuilds()) do
            local item = { kind = "guild", name = entry.name, tag = entry.tag, mine = ns.Guild:IsMyGuild(entry.name) }
            if item.mine then table.insert(guilds, 1, item) else guilds[#guilds + 1] = item end
        end
        local rows = {}
        for i, g in ipairs(guilds) do
            if i > 1 then rows[#rows + 1] = { kind = "gap" } end
            local key = g.name:lower()
            local seen = g.mine and ns.Presence:GetGuildAddonUsers() or byGuild[key] or {}
            local online = {}
            for _, pl in ipairs(seen) do
                if pl.online then online[#online + 1] = pl end
            end
            -- Header: what's going on (groups, available), then who's there.
            local parts = {}
            local act = activity[key]
            if act and act.groups > 0 then
                parts[#parts + 1] = "|cff20ff20" .. (act.groups == 1 and L["1 group"] or format(L["%d groups"], act.groups)) .. "|r"
            end
            if act and act.available > 0 then
                parts[#parts + 1] = "|cff20ff20" .. (act.available == 1 and L["1 available"] or format(L["%d available"], act.available)) .. "|r"
            end
            if #seen > 0 then parts[#parts + 1] = format(L["%d online, %d known"], #online, #seen) end
            g.side = table.concat(parts, "  ·  ")
            -- Folded: my guild by default (its members are on Availability too), the others open.
            if self.open[key] == nil then self.open[key] = not g.mine end
            g.open = self.open[key]
            g.onClick = function() self.open[key] = not self.open[key] self:Refresh() end
            g.tooltip = { g.name .. "  |cff8fb8e8[" .. (g.tag or "?") .. "]|r",
                g.mine and L["Allied players see you with this tag."] or nil }
            rows[#rows + 1] = g
            -- Its relay, folded or not (it's about the guild, not its players); mine: me too.
            for _, job in ipairs(ns.Relay:GetJobs()) do
                local state, entry = ns.Relay:StatusText(g.name, job, g.mine or #online > 0)
                -- Another guild's relay not checked yet (or disputed): a /who of it on its row.
                local whoName = entry and not g.mine and not ns.IsMe(entry.name) and ns.Vouch:CanWho()
                    and ns.Vouch:Mark(entry.name, g.name) ~= "" and entry.name or nil
                rows[#rows + 1] = { kind = "relay", label = format(L["Relay: %s"], ns.Relay.JobText(job)), state = state,
                    heard = entry and entry.heard, tooltip = RelayTooltip(g, job, entry, #online > 0), whoName = whoName }
            end
            if g.mine then
                local tip = { L["Help relay for my guild"], L["On or off in Options, Shared guild chat."] }
                for _, line in ipairs((ns.Relay:OthersLines())) do tip[#tip + 1] = line end
                rows[#rows + 1] = { kind = "relay", label = L["You"], state = ns.Relay:MyStateText(), tooltip = tip }
            end
            local rel = not g.mine and relayedByGuild[key] or {}
            if g.open then
                if #seen == 0 and #rel == 0 then
                    rows[#rows + 1] = { kind = "note", text = g.mine and L["Nobody else from your guild with La Taverne heard from yet."]
                        or L["Nobody from this guild heard from yet."] }
                elseif #seen > 0 then
                    -- Online ones, and (the box at the top) offline ones mixed in, greyed.
                    local shown = {}
                    for _, pl in ipairs(ns.db.allianceOffline and seen or online) do shown[#shown + 1] = pl end
                    if #shown == 0 then
                        rows[#rows + 1] = { kind = "note", text = L["Nobody online right now."] }
                    end
                    for _, pl in ipairs(Sorted(shown, key)) do rows[#rows + 1] = { kind = "player", player = pl, mine = g.mine } end
                end
                -- Members without La Taverne heard through the relay: their own folded part.
                if #rel > 0 then
                    local relOnline = {}
                    for _, pl in ipairs(rel) do
                        if pl.online then relOnline[#relOnline + 1] = pl end
                    end
                    local relOpen = self.openRelayed[key] == true
                    rows[#rows + 1] = { kind = "subhead", open = relOpen,
                        text = format(L["Without La Taverne, passed on by the relay: %d online, %d known"], #relOnline, #rel),
                        onClick = function() self.openRelayed[key] = not relOpen self:Refresh() end,
                        tooltip = { L["Without La Taverne"],
                            L["Members of this guild who don't run La Taverne, heard through its relay this session: their guild chat lines and their OpenMap position."],
                            L["They're only as checked as the relay that passes them on: confirmed when you vouch for that relay, not checked yet otherwise. A map position alone checks nobody."] } }
                    if relOpen then
                        local shown = {}
                        for _, pl in ipairs(ns.db.allianceOffline and rel or relOnline) do shown[#shown + 1] = pl end
                        if #shown == 0 then rows[#rows + 1] = { kind = "note", text = L["Nobody online right now."] } end
                        for _, pl in ipairs(Sorted(shown, key .. "#relayed")) do rows[#rows + 1] = { kind = "relayed", player = pl } end
                    end
                end
            end
        end
        SetListData(list, rows)
    end
    return p
end
end -- (the Alliance tab's block)

-- Options tab ---------------------------------------------------------------------------------

local function BindingText(binding)
    local key = GetBindingKey(binding or BINDING)
    if not key then return "|cff808080" .. L["Not set"] .. "|r" end
    return GetBindingText and GetBindingText(key) or key
end

local function ClearBinding(binding)
    local keys = { GetBindingKey(binding or BINDING) }
    for _, key in ipairs(keys) do SetBinding(key) end
end

local function SaveKeyBindings()
    if SaveBindings and GetCurrentBindingSet then SaveBindings(GetCurrentBindingSet()) end
end

-- Options: one column of sections (General, Minimap, Alerts, Map, Shared guild chat), labels on the
-- left and their control at CONTROL_X; the error report and the version on the bottom line.
local CONTROL_X = 280
local OPTION_ROW, OPTION_GAP = 30, 56 -- between two rows; between a section's last row and the next header (room to breathe: the page scrolls)

-- A dropdown of the game's style: choices = { { text, value } }, get() and set(value).
local function NewChoice(parent, width, choices, get, set, tooltip)
    local dd = ns.NewDropdown(parent)
    dd:SetWidth(width)
    dd:SetupMenu(function(_, root)
        for _, choice in ipairs(type(choices) == "function" and choices() or choices) do
            root:CreateRadio(choice.text, function() return get() == choice.value end, function() set(choice.value) end)
        end
    end)
    if tooltip then
        dd:SetScript("OnEnter", function(self) ShowTooltip(self, tooltip) end)
        dd:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return dd
end

-- The chat windows a line can go to: the main one, then each other window that exists
-- (only the main one with Chattynator: its tabs choose, see the Options note).
local function ChatWindowChoices()
    local out = { { text = L["Main chat window"], value = 0 } }
    if ns.UsingChattynator() then return out end
    for i = 2, (NUM_CHAT_WINDOWS or 10) do
        local name, _, _, _, _, _, shown, _, docked = GetChatWindowInfo(i)
        if name and name ~= "" and (shown or docked) then out[#out + 1] = { text = name, value = i } end
    end
    return out
end

local SCALES = { 0.8, 0.9, 1, 1.1, 1.2, 1.3 }

local function BuildOptionsPanel()
    local p = NewPanel()
    NewPageTitle(p, L["Options"])
    -- The options scroll between the title and the bottom line (error report, version), with a
    -- scroll bar only once they don't fit. The bar's room is always kept: nothing moves.
    local scroll = CreateFrame("ScrollFrame", "LaTaverneOptionsScroll", p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -32)
    scroll:SetPoint("BOTTOMRIGHT", -26, 40)
    local bar = scroll.ScrollBar or _G["LaTaverneOptionsScrollScrollBar"]
    if bar then bar:Hide() end
    local c = CreateFrame("Frame", nil, scroll)
    c:SetSize(1, 1)
    scroll:SetScrollChild(c)
    scroll:SetScript("OnSizeChanged", function(self, width) c:SetWidth(width) end)
    scroll:HookScript("OnScrollRangeChanged", function(_, _, yRange)
        if bar then bar:SetShown((yRange or 0) > 0.5) end
    end)
    local y = -8

    -- Section helpers: a header, then rows going down.
    local function Section(text)
        local header = NewSectionHeader(c, text)
        header:SetPoint("TOPLEFT", 8, y)
        y = y - 32
        return header
    end
    local function Row(label)
        local rowY = y
        if label then NewLabel(c, label):SetPoint("TOPLEFT", 16, rowY - 4) end
        y = y - OPTION_ROW
        return rowY
    end
    local function EndSection() y = y - (OPTION_GAP - OPTION_ROW) end

    -- General ------------------------------------------------------------------
    Section(L["General"])

    -- Keyboard shortcuts: click, then press a key. Dark like the game's key binding buttons.
    -- binding: its name in Bindings.xml.
    -- (a key set in one box leaves the other binding: both boxes show it at once)
    local bindBoxes = {}
    local function UpdateBindBoxes()
        for _, box in ipairs(bindBoxes) do box:Update() end
    end
    local function NewBindBox(rowY, binding, title)
        local bind = CreateFrame("Button", nil, c, "BackdropTemplate")
        bind:SetSize(180, 24)
        bind:SetPoint("TOPLEFT", CONTROL_X, rowY)
        BoxBackdrop(bind, { 0, 0, 0, 0.7 }, { 0.6, 0.6, 0.6, 1 })
        local bindText = bind:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        bindText:SetPoint("CENTER")
        bind:SetFontString(bindText)
        bind:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        bind:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        WithTooltip(bind, { title, L["Click to change, right-click to remove. Escape cancels."] })

        -- While it waits for a key it takes the whole keyboard (nothing else gets the key), so it
        -- never waits for long: a click anywhere else, Escape, closing the page, or 10 s stop it.
        local BIND_WAIT = 10
        local function StopWaiting()
            bind.waiting = false
            bind:EnableKeyboard(false)
            bind:UnregisterEvent("GLOBAL_MOUSE_DOWN")
            if bind.waitTimer then bind.waitTimer:Cancel() bind.waitTimer = nil end
            bind:SetText(BindingText(binding))
            if bind.SetBackdropBorderColor then bind:SetBackdropBorderColor(0.6, 0.6, 0.6, 1) end
        end
        bind:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                ClearBinding(binding)
                SaveKeyBindings()
                StopWaiting()
                return
            end
            self.waiting = true
            self:EnableKeyboard(true)
            if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
            self:RegisterEvent("GLOBAL_MOUSE_DOWN")
            if self.waitTimer then self.waitTimer:Cancel() end
            self.waitTimer = C_Timer.NewTimer(BIND_WAIT, function()
                self.waitTimer = nil
                if self.waiting then StopWaiting() end
            end)
            self:SetText(L["Press a key..."])
            if self.SetBackdropBorderColor then self:SetBackdropBorderColor(1, 0.82, 0, 1) end
        end)
        bind:SetScript("OnKeyDown", function(self, key)
            if not self.waiting then return end
            if key == "ESCAPE" then StopWaiting() return end
            -- A modifier on its own: wait for the actual key.
            if key:find("SHIFT") or key:find("CTRL") or key:find("ALT") then return end
            local combo = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
                .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
            ClearBinding(binding)
            SetBinding(combo, binding)
            SaveKeyBindings()
            StopWaiting()
            UpdateBindBoxes()
        end)
        bind:SetScript("OnHide", StopWaiting)
        -- Giving a frame an OnKeyDown script turns its keyboard on: without this, the box took every
        -- key (movement, Enter, Escape) as soon as the Options page showed.
        bind:EnableKeyboard(false)
        bind:SetScript("OnShow", StopWaiting)
        bind:SetScript("OnEvent", function(self, event)
            if event == "GLOBAL_MOUSE_DOWN" and self.waiting and not self:IsMouseOver() then StopWaiting() end
        end)
        function bind:Update()
            if not self.waiting then self:SetText(BindingText(binding)) end
        end
        bindBoxes[#bindBoxes + 1] = bind
        return bind
    end
    local rowY = Row(L["Shortcut to open La Taverne"])
    local bind = NewBindBox(rowY, BINDING, L["Shortcut to open La Taverne"])
    -- The Zone tab's call form straight away (Calls.lua).
    rowY = Row(L["Shortcut for a zone call"])
    local callBind = NewBindBox(rowY, "LATAVERNE_CALL", L["Shortcut for a zone call"])

    -- Window size, and back to the middle of the screen.
    rowY = Row(L["Window size"])
    local scaleChoices = {}
    for _, s in ipairs(SCALES) do scaleChoices[#scaleChoices + 1] = { text = format("%d %%", math.floor(s * 100 + 0.5)), value = s } end
    local scale = NewChoice(c, 110, scaleChoices, function() return ns.db.scale or 1 end,
        function(s) UI:SetScale(s) end)
    scale:SetPoint("TOPLEFT", CONTROL_X, rowY + 2)
    local resetPos = NewButton(c, L["Recenter the window"], 160)
    resetPos:SetPoint("LEFT", scale, "RIGHT", 10, 0)
    resetPos:SetScript("OnClick", function() UI:ResetPosition() end)

    -- Which chat window gets La Taverne's lines.
    rowY = Row(L["La Taverne messages in"])
    local chatWindow = NewChoice(c, 180, ChatWindowChoices, function() return ns.ChatWindow() and ns.db.chatWindow or 0 end,
        function(i)
            ns.db.chatWindow = i ~= 0 and i or nil
            ns.Print(L["La Taverne messages show here."])
        end,
        { L["La Taverne messages in"], L["New groups, join requests, invitations... Chat windows you made yourself are listed too."] })
    chatWindow:SetPoint("TOPLEFT", CONTROL_X, rowY + 2)
    -- With Chattynator: greyed, and where to choose instead.
    local chattyInfo = NewInfoIcon(c, { L["La Taverne messages in"],
        L["Chattynator is installed: its tabs choose what they show. To get La Taverne's lines in a tab, right-click the tab, Tab Settings, then Add-ons: tick La Taverne. Untick it in the other tabs to see them only there."] })
    chattyInfo:SetPoint("LEFT", chatWindow, "RIGHT", 8, 0)
    local chattyNote = NewLabel(c, L["Set in Chattynator's tabs"], "GameFontDisableSmall")
    chattyNote:SetPoint("LEFT", chattyInfo, "RIGHT", 6, 0)

    -- The little lynx at the top of the window (on unless turned off).
    rowY = Row()
    local lynxCheck = NewCheckbox(c, L["Show the lynx at the top of the window"], function(self)
        ns.Lynx:SetEnabled(self:GetChecked())
    end)
    lynxCheck:SetPoint("TOPLEFT", 12, rowY + 2)

    -- Dungeon names in the other languages (one switch per language, not the client's own).
    local langChecks = {}
    for _, lang in ipairs(ns.OtherDungeonLanguages()) do
        rowY = Row()
        local cb = NewCheckbox(c, format(L["Also show names in %s: dungeons and recipes"], L[lang.name]), function(self)
            ns.db.dungeonLanguages = ns.db.dungeonLanguages or {}
            ns.db.dungeonLanguages[lang.key] = self:GetChecked() and true or nil
            -- (the Professions list shows the other names at once)
            if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
        end)
        cb:SetPoint("TOPLEFT", 12, rowY + 2)
        WithTooltip(cb, { cb.Text and cb.Text:GetText() or "",
            L["Dungeons: their name there too when hovered (lists, group titles, players). Recipes: found by that name too in Professions, and shown in gray. Handy with players who use the game in another language."] })
        cb.key = lang.key
        langChecks[#langChecks + 1] = cb
    end
    -- The Auto-invite tab: off unless turned on (few players use it). (On p: fewer locals here.)
    rowY = Row()
    p.autoInviteTab = NewCheckbox(c, L["Show the Auto-invite tab"], function(self)
        ns.db.autoInviteTab = self:GetChecked() and true or nil
        UI:Refresh()
    end)
    p.autoInviteTab:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(p.autoInviteTab, { L["Show the Auto-invite tab"],
        L["Gives a party invite to the guild members who type a keyword (+1, inv...) in guild chat. From a tab of its own, and the minimap button's menu."],
        L["While it runs, its tab stays to stop it."] })
    -- Advanced mode: the guild relay's tab beside Alliance (its figures; most players don't need
    -- them). (On p: fewer locals here.)
    rowY = Row()
    p.advanced = NewCheckbox(c, L["Advanced mode"], function(self)
        ns.db.advanced = self:GetChecked() and true or false
        UI:Refresh()
    end)
    p.advanced:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(p.advanced, { L["Advanced mode"],
        L["Adds the Guild relay tab beside Alliance: who passes on each guild's chat and OpenMap positions, and how it's going, in detail."],
        L["The relay works the same either way: this only shows it."],
        L["Also adds each allied player's vouching tier to their tooltip on the Alliance tab: 1, seen first-hand; 2, told by someone you vouch for; 3, their claim only."] })
    EndSection()

    -- Minimap ------------------------------------------------------------------
    Section(L["Minimap"])
    rowY = Row()
    local minimap = NewCheckbox(c, L["Show the minimap button"], function(self)
        ns.db.minimap.hide = not self:GetChecked()
        local icon = LibStub("LibDBIcon-1.0")
        if ns.db.minimap.hide then icon:Hide(ADDON) else icon:Show(ADDON) end
    end)
    minimap:SetPoint("TOPLEFT", 12, rowY + 2)
    -- The game's add-on drawer by the minimap (only when the game has one).
    local drawer = NewCheckbox(c, L["Show in the add-on drawer"], function(self)
        ns.Minimap:SetInDrawer(self:GetChecked())
    end)
    drawer:SetPoint("TOPLEFT", CONTROL_X - 4, rowY + 2)
    WithTooltip(drawer, { L["Show in the add-on drawer"], L["The game's button by the minimap that lists your add-ons."] })
    rowY = Row()
    local glow = NewCheckbox(c, L["Glow and count on the button when something waits for you"], function(self)
        ns.db.minimapGlow = self:GetChecked() and true or false
        if ns.Minimap.Update then ns.Minimap.Update() end
    end)
    glow:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(glow, { L["Glow and count on the button when something waits for you"],
        L["Someone asks to join your group, or a group invites you. Opening the page that shows it stops the glow."] })
    EndSection()

    -- Alerts -------------------------------------------------------------------
    Section(L["Alerts"])
    -- New groups: a chat line for all of them, only those that fit me, or none
    rowY = Row(L["Tell me about new groups"])
    local alerts = NewChoice(c, 220, {
            { text = L["All groups"], value = "all" },
            { text = L["Only groups that fit me"], value = "fit" },
            { text = L["None"], value = "none" },
        }, function() return ns.Groups:AlertMode() end, function(mode) ns.db.alerts = mode end,
        { L["Tell me about new groups"],
            L["A chat line when a guild member posts a group. Fit me: it needs one of the roles you ticked in the group list, and the dungeon is at your level."] })
    alerts:SetPoint("TOPLEFT", CONTROL_X, rowY + 2)
    local alertSound = NewCheckbox(c, L["With a sound"], function(self)
        ns.db.alertSound = self:GetChecked() and true or nil
    end)
    alertSound:SetPoint("LEFT", alerts, "RIGHT", 12, 0)
    -- Activities (quests, farming...): their own setting, the whole guild by default.
    rowY = Row(L["Tell me about new activities"])
    local activityAlerts = NewChoice(c, 220, {
            { text = L["All activities"], value = "all" },
            { text = L["Only in my zone"], value = "zone" },
            { text = L["None"], value = "none" },
        }, function() return ns.Groups:ActivityAlertMode() end, function(mode) ns.db.activityAlerts = mode end,
        { L["Tell me about new activities"],
            L["A chat line when someone posts a group that isn't a dungeon (quests, world bosses, farming, PvP...). My zone: only the activities in the zone you're in. Also for leaders' announcements."] })
    activityAlerts:SetPoint("TOPLEFT", CONTROL_X, rowY + 2)
    rowY = Row()
    local announces = NewCheckbox(c, L["Show group announcements from leaders"], function(self)
        ns.db.showAnnounces = self:GetChecked() and true or false
    end)
    announces:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(announces, { L["Show group announcements from leaders"],
        L["A chat line when a group leader clicks Announce in chat, with a link to the group. Not affected by the new groups setting above."] })
    -- Zone calls (Calls.lua): a chat line for the ones made in my zone.
    rowY = Row()
    local zoneCalls = NewCheckbox(c, L["Zone calls in my zone"], function(self)
        ns.db.zoneCalls = self:GetChecked() and true or false
    end)
    zoneCalls:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(zoneCalls, { L["Zone calls in my zone"],
        L["A chat line when a guild member or an ally calls for help in the zone you're in (hard quest, under attack, campfire, quest partner), with the new groups sound if it's on. The calls always show on the map."] })
    rowY = Row()
    local requestSound = NewCheckbox(c, L["A sound when someone asks to join my group"], function(self)
        ns.db.requestSound = self:GetChecked() and true or false
    end)
    requestSound:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(requestSound, { L["A sound when someone asks to join my group"],
        L["Also when a player accepts your invitation. The chat line is always there."] })
    -- After an update with something big: its headlines in a small window (WhatsNew.lua).
    rowY = Row()
    p.whatsNew = NewCheckbox(c, L["Show what's new after an update"], function(self)
        ns.db.whatsNew = self:GetChecked() and true or false
    end)
    p.whatsNew:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(p.whatsNew, { L["Show what's new after an update"],
        L["A small window with the headlines, the first time you log in after an update that brings something big. Not for fixes. The What's new button at the top shows it again."] })
    -- A group invites me (InviteCard.lua): the card on screen, and its sound.
    rowY = Row()
    local inviteCard = NewCheckbox(c, L["A card on screen when a group invites me"], function(self)
        ns.db.inviteCard = self:GetChecked() and true or false
        if ns.InviteCard then ns.InviteCard:Update() end
    end)
    inviteCard:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(inviteCard, { L["A card on screen when a group invites me"],
        L["With the chat line's text and a View button that opens the group, like the line's [View]. Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."],
        L["Without a mouse: the key binding Show what's waiting does View (Key Bindings, AddOns)."] })
    -- Someone asks to join my group (InviteCard.lua): the leader's card.
    rowY = Row()
    local requestCard = NewCheckbox(c, L["A card on screen when someone asks to join my group"], function(self)
        ns.db.requestCard = self:GetChecked() and true or false
        if ns.InviteCard then ns.InviteCard:Update() end
    end)
    requestCard:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(requestCard, { L["A card on screen when someone asks to join my group"],
        L["Who asks, their class, level and roles, and their note if they wrote one, with Accept, Decline and View (My group). Drag it where you like. It waits for the end of a fight, and for the end of a dungeon or raid when Quiet is on."] })
    rowY = Row()
    local inviteSound = NewCheckbox(c, L["A sound when a group invites me"], function(self)
        ns.db.inviteSound = self:GetChecked() and true or false
    end)
    inviteSound:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(inviteSound, { L["A sound when a group invites me"],
        L["Heard even with sound effects turned down, and once more after 2 minutes if you haven't answered. With the game in the background, only if the game's Sound in Background is on."] })
    rowY = Row()
    local quiet = NewCheckbox(c, L["Quiet in dungeons, raids and combat"], function(self)
        ns.db.quiet = self:GetChecked() and true or nil
    end)
    quiet:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(quiet, { L["Quiet in dungeons, raids and combat"],
        L["No new group alerts and no sounds there. Join requests and invitations still show in the chat."] })
    EndSection()

    -- Map (AllyMap.lua): three columns, what I share, who shows on my map, and whether OpenMap
    -- is there (its stitched map gets the dots too) ------------------------------------------
    local MAP_COL3 = CONTROL_X + 240
    Section(L["Map"])
    rowY = Row()
    NewLabel(c, L["Share my location"], "GameFontNormal"):SetPoint("TOPLEFT", 16, rowY - 2)
    NewLabel(c, L["Show on my map"], "GameFontNormal"):SetPoint("TOPLEFT", CONTROL_X, rowY - 2)
    NewLabel(c, "OpenMap", "GameFontNormal"):SetPoint("TOPLEFT", MAP_COL3, rowY - 2)
    y = y + 8 -- (column titles: a shorter row)
    rowY = Row()
    -- OpenMap: detected and on, detected but its map turned off, or not there (Refresh).
    local openMapState = NewLabel(c, "")
    openMapState:SetPoint("TOPLEFT", MAP_COL3, rowY - 4)
    local openMapNote = NewLabel(c, "", "GameFontDisableSmall")
    openMapNote:SetPoint("TOPLEFT", openMapState, "BOTTOMLEFT", 0, -6)
    openMapNote:SetWidth(200)
    openMapNote:SetJustifyH("LEFT")
    local mapShare = NewCheckbox(c, L["With my guild and allies"], function(self)
        ns.db.allyMap.share = self:GetChecked() and true or false
        -- Turned on here: the player knows it's shared (no notice owed, and Tick may send).
        if ns.db.allyMap.share then ns.db.allyMap.told = true end
        ns.AllyMap:SettingsChanged()
    end)
    mapShare:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(mapShare, { L["Share my position on the map"],
        L["Your guild and the allied guilds see you as a dot on their world map (players who run La Taverne). Sent every 10 seconds while you move (the dot glides in between), every minute while you stand still."],
        L["Never from a dungeon, raid or battleground."] })
    local mapGuild = NewCheckbox(c, L["My guild's members"], function(self)
        ns.AllyMap:SetShow("guild", self:GetChecked())
    end)
    mapGuild:SetPoint("TOPLEFT", CONTROL_X - 4, rowY + 2)
    WithTooltip(mapGuild, { L["Show my guild's members on the map"],
        L["Those who run La Taverne and share their position. Those OpenMap already shows are left to it."] })
    rowY = Row()
    -- Under the share switch: where it never goes from (lined up with its label).
    local mapNever = NewLabel(c, L["Never from a dungeon, raid or battleground."], "GameFontDisableSmall")
    mapNever:SetPoint("TOPLEFT", 42, rowY - 2)
    mapNever:SetWidth(CONTROL_X - 60)
    mapNever:SetJustifyH("LEFT")
    local mapAllies = NewCheckbox(c, L["The allied guilds' members"], function(self)
        ns.AllyMap:SetShow("ally", self:GetChecked())
    end)
    mapAllies:SetPoint("TOPLEFT", CONTROL_X - 4, rowY + 2)
    WithTooltip(mapAllies, { L["Show the allied guilds' members on the map"],
        L["Those who run La Taverne and share their position, with their guild's tag."], L["Only with a Guild Alliance."] })
    rowY = Row()
    -- (kept on mapAllies rather than a new local: this function is close to Lua's 200 locals)
    mapAllies.buttonCheck = NewCheckbox(c, L["Button on the game's map"], function(self)
        ns.db.allyMap.button = self:GetChecked() and true or false
        ns.AllyMap:UpdateMapButton()
    end)
    mapAllies.buttonCheck:SetPoint("TOPLEFT", CONTROL_X - 4, rowY + 2)
    WithTooltip(mapAllies.buttonCheck, { L["Button on the game's map"],
        L["A lynx button in the corner of the world map: click it to choose who shows."],
        L["Not with OpenMap: its menu has these switches, and a star puts them on its map."] })
    EndSection()

    -- Shared guild chat: always on. The lynx and tag options, and (only while GuildUnion is
    -- loaded too) a switch to stop it, so allied lines don't show twice --------------------
    local chatHeader = Section(L["Shared guild chat"])
    local chatInfo = NewInfoIcon(c, { L["Shared guild chat"],
        L["Messages from the allied guilds show up in your guild chat, and yours in theirs."],
        L["Only with a Guild Alliance."] })
    chatInfo:SetPoint("LEFT", chatHeader, "RIGHT", 6, 0)
    local chatOff = NewLabel(c, L["Only with a Guild Alliance."], "GameFontDisableSmall")
    chatOff:SetPoint("LEFT", chatInfo, "RIGHT", 10, 0)
    rowY = Row()
    local allyLynx = NewCheckbox(c, L["Show the lynx on allied messages"], function(self)
        ns.db.allyChat.showLynx = self:GetChecked() and true or false
    end)
    allyLynx:SetPoint("TOPLEFT", 12, rowY + 2)
    rowY = Row()
    local allyTag = NewCheckbox(c, L["Show the guild tag on allied messages"], function(self)
        ns.db.allyChat.showTag = self:GetChecked() and true or false
    end)
    allyTag:SetPoint("TOPLEFT", 12, rowY + 2)
    -- Relayed lines' authors (no La Taverne) never see allied answers: a mark says so.
    -- (kept on allyTag rather than a new local: this function has many already)
    rowY = Row()
    allyTag.markCheck = NewCheckbox(c, L["Mark players who can't see your answers"], function(self)
        ns.db.allyChat.markRelayed = self:GetChecked() and true or false
    end)
    allyTag.markCheck:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(allyTag.markCheck, { L["Mark players who can't see your answers"],
        L["Allied players without La Taverne: their guild's relay passes their lines on, but your answers never reach them."],
        L["A grey lynx in front of their lines (a grey dot when the lynx is turned off)."] })
    -- The guild relay (Relay.lua): may I pass on my guild's chat for the members without La
    -- Taverne? Turning it off asks first (how many others can still relay). My state on the right.
    -- (Its widgets in one table: fewer locals here.)
    local relayUI = {}
    rowY = Row()
    relayUI.help = NewCheckbox(c, L["Help relay for my guild"], function(self)
        if self:GetChecked() then
            ns.Relay:SetHelp(true)
        elseif not ns.Alliance:IsActive() then
            ns.Relay:SetHelp(false)
        else
            self:SetChecked(true) -- until the popup is answered
            ns.Relay:AskToStop(function()
                ns.Relay:SetHelp(false)
                p:Refresh()
            end)
        end
    end)
    relayUI.help:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(relayUI.help, { L["Help relay for my guild"],
        L["Members of your guild who don't run La Taverne can't share their guild chat with the allied guilds. One La Taverne player of the guild passes their lines on for them (the relay), picked on its own among those who help: players in a city first, never in a dungeon or raid."],
        L["Only La Taverne players of the allied guilds see the relayed lines. Nothing is written in the real guild chat."],
        L["The relay also passes on, to the allied guilds' maps, the places of your members who share them through OpenMap without La Taverne."],
        L["A few small messages a minute, on their own channel."] })
    relayUI.state = NewLabel(c, "", "GameFontHighlightSmall")
    relayUI.state:SetPoint("TOPLEFT", CONTROL_X, rowY - 4)
    -- Only with GuildUnion loaded (see Refresh): its own row, under the tag.
    rowY = Row()
    local allyChat = NewCheckbox(c, L["Share guild chat with the allied guilds"], function(self)
        ns.db.allyChat.enabled = self:GetChecked() and true or false
        allyTag:SetEnabled(ns.db.allyChat.enabled)
        allyLynx:SetEnabled(ns.db.allyChat.enabled)
        allyTag.markCheck:SetEnabled(ns.db.allyChat.enabled)
    end)
    allyChat:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(allyChat, { L["Share guild chat with the allied guilds"],
        L["Shown because GuildUnion is installed: it shares guild chat too. Keep only one of the two sharing, or allied lines show twice."] })
    local contentHeight = -y + 8

    -- Bottom line: the error report (always there, so players know where to look), and the
    -- version (to say which one you have when reporting a problem).
    local errorCount = NewLabel(p, "", "GameFontHighlightSmall")
    errorCount:SetPoint("BOTTOMLEFT", 16, 12)
    local showErrors = NewButton(p, L["Debug report"], 160)
    showErrors:SetPoint("LEFT", errorCount, "RIGHT", 12, 0)
    showErrors:SetScript("OnClick", function() ns.commands.debug() end)
    WithTooltip(showErrors, { L["Debug report"], L["Errors first, then everything La Taverne can tell about a problem (no chat text): one text to copy and send to the author. Also /taverne debug."] })
    local clearErrors = NewButton(p, L["Clear"], 80)
    clearErrors:SetPoint("LEFT", showErrors, "RIGHT", 6, 0)
    clearErrors:SetScript("OnClick", function()
        ns.Errors:Clear()
        p:Refresh()
    end)
    -- Bottom right: the lynx at its own size (32 px, sharp), then the name and version.
    local version = NewLabel(p, "La Taverne " .. (ns.version or "?") .. "  ·  Nation du Québec", "GameFontDisableSmall")
    version:SetPoint("BOTTOMRIGHT", -12, 8) -- (under the scrolling area, which ends 40 px up)
    -- The text sits on the lynx's bottom line, a few pixels up (its ear tips are dark on dark,
    -- so centering on the picture looks low).
    local lynx = p:CreateTexture(nil, "ARTWORK")
    lynx:SetSize(32, 32)
    lynx:SetPoint("BOTTOMRIGHT", version, "BOTTOMLEFT", -6, -6)
    lynx:SetTexture("Interface\\AddOns\\LaTaverne\\media\\lynx_icon")
    -- What's new: the last big update's headlines again (WhatsNew.lua).
    local news
    if ns.WhatsNew:HasAny() then
        -- (top right, on the title's row, like the other pages' buttons there)
        news = NewButton(p, L["What's new"], 120, 22)
        news:SetPoint("TOPRIGHT", -2, -4)
        news:SetScript("OnClick", function() ns.WhatsNew:ShowLatest() end)
        news:SetScript("OnEnter", function(self) ShowTooltip(self, { L["What's new"], L["The headlines of the last big update."] }) end)
        news:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    -- The first-time tutorial from the start again (Tutorial.lua), left of What's new.
    local tutorial = NewButton(p, L["Reset the tutorial"], 160, 22)
    if news then
        tutorial:SetPoint("RIGHT", news, "LEFT", -4, 0)
    else
        tutorial:SetPoint("TOPRIGHT", -2, -4)
    end
    tutorial:SetScript("OnClick", function() ns.Tutorial:Reset() end)
    tutorial:SetScript("OnEnter", function(self) ShowTooltip(self, { L["Reset the tutorial"], L["Shows the tutorial again from the start."] }) end)
    tutorial:SetScript("OnLeave", function() GameTooltip:Hide() end)

    function p:Refresh()
        bind:Update()
        callBind:Update()
        for _, dd in ipairs({ scale, chatWindow, alerts, activityAlerts }) do
            if dd.GenerateMenu then dd:GenerateMenu() end
        end
        local chatty = ns.UsingChattynator()
        chatWindow:SetEnabled(not chatty)
        chatWindow.text:SetFontObject(chatty and "GameFontDisable" or "GameFontHighlight")
        chatWindow.arrow:SetDesaturated(chatty)
        chattyInfo:SetShown(chatty)
        chattyNote:SetShown(chatty)
        minimap:SetChecked(not ns.db.minimap.hide)
        drawer:SetShown(ns.Minimap:HasDrawer())
        drawer:SetChecked(ns.db.inDrawer ~= false)
        glow:SetChecked(ns.db.minimapGlow ~= false)
        lynxCheck:SetChecked(ns.db.lynx ~= false)
        alertSound:SetChecked(ns.db.alertSound == true)
        announces:SetChecked(ns.db.showAnnounces ~= false)
        zoneCalls:SetChecked(ns.db.zoneCalls ~= false)
        inviteCard:SetChecked(ns.db.inviteCard ~= false)
        requestCard:SetChecked(ns.db.requestCard ~= false)
        inviteSound:SetChecked(ns.db.inviteSound ~= false)
        requestSound:SetChecked(ns.db.requestSound ~= false)
        self.whatsNew:SetChecked(ns.db.whatsNew ~= false)
        quiet:SetChecked(ns.db.quiet == true)
        mapShare:SetChecked(ns.db.allyMap.share)
        mapGuild:SetChecked(ns.db.allyMap.showGuild)
        mapAllies:SetChecked(ns.db.allyMap.showAllies)
        mapAllies.buttonCheck:SetChecked(ns.db.allyMap.button ~= false)
        local omState = ns.AllyMap:OpenMapState()
        if omState == "on" then
            openMapState:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff20ff20" .. L["Detected, on"] .. "|r")
            openMapNote:SetText(L["The dots show on its map too."])
        elseif omState == "off" then
            openMapState:SetText("|TInterface\\RaidFrame\\ReadyCheck-Waiting:14:14|t |cffff9900" .. L["Detected, turned off"] .. "|r")
            openMapNote:SetText(L["Its map is off in its options: the dots show on the game's map."])
        else
            openMapState:SetText("|cff808080" .. L["Not detected"] .. "|r")
            openMapNote:SetText(L["The dots show on the game's map."])
        end
        for _, cb in ipairs(langChecks) do cb:SetChecked((ns.db.dungeonLanguages or {})[cb.key] == true) end
        p.advanced:SetChecked(ns.db.advanced == true)
        p.autoInviteTab:SetChecked(ns.db.autoInviteTab == true)

        local active = ns.Alliance:IsActive()
        chatOff:SetShown(not active)
        allyChat:SetShown(ns.AllyChat:CanTurnOff())
        -- The scroll height: without the GuildUnion switch, its row isn't there.
        c:SetHeight(contentHeight - (ns.AllyChat:CanTurnOff() and 0 or OPTION_ROW))
        allyChat:SetChecked(ns.db.allyChat.enabled)
        allyTag:SetChecked(ns.db.allyChat.showTag)
        allyLynx:SetChecked(ns.db.allyChat.showLynx ~= false)
        allyChat:SetEnabled(active)
        allyTag:SetEnabled(active and ns.AllyChat.Enabled())
        allyLynx:SetEnabled(active and ns.AllyChat.Enabled())
        allyTag.markCheck:SetChecked(ns.db.allyChat.markRelayed ~= false)
        allyTag.markCheck:SetEnabled(active and ns.AllyChat.Enabled())
        relayUI.help:SetChecked(ns.db.relay.help ~= false)
        relayUI.help:SetEnabled(active and ns.AllyChat.Enabled())
        relayUI.state:SetText(active and ns.Relay:MyStateText() or "")

        local errors = ns.Errors:Count()
        clearErrors:SetEnabled(errors > 0)
        errorCount:SetText(errors > 0 and L["Errors recorded: %d"]:format(errors) or L["No errors recorded."])
    end
    return p
end

-- Shared with DebugUI.lua (test mode tab and test guild window).
ns.UIKit = {
    NewPanel = NewPanel, NewButton = NewButton, NewLabel = NewLabel, NewCheckbox = NewCheckbox,
    NewInput = NewInput, NewScrollList = NewScrollList, SetListData = SetListData,
    RowBackground = RowBackground, ClassColored = ClassColored, NewTextArea = NewTextArea,
    SetPlaceholder = SetPlaceholder, BoxBackdrop = BoxBackdrop,
    ShowTooltip = ShowTooltip, Ago = Ago,
    NewIconButton = NewIconButton, NewInfoIcon = NewInfoIcon, NewPageTitle = NewPageTitle, NewChoice = NewChoice, WithTooltip = WithTooltip,
}

-- Window --------------------------------------------------------------------------------
-- Navigation:
-- - side tabs (right edge, like the spellbook / group finder): the sections;
-- - inside a section, its other pages open from a button on the page (Settings, Setup,
--   Create a group), with Back to return.
-- Sections and pages a player can't use are hidden, not greyed out.

-- The side tabs come from ns.RegisterTab (Core.lua): the group finder's and the core's here, the
-- others in their own files (ZonePage, ProfessionsPage, RelayPage, Invites, RecruitPage). Only
-- those whose feature is on (Sections, read when the window is first built).

-- The group finder (the Groups and Availability tabs move to their own files with plan 20 step 1.4).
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

-- The group finder's first-time tutorial steps (Tutorial.lua): creating a group, being available.
ns.RegisterTutorialStep({ feature = "groupfinder", order = 10, id = "create", section = "groups", title = L["Create a group"],
    text = L["Dungeon, raid or battleground, right now or planned for later."],
    target = function(UI)
        local p = UI:Panel("browse")
        if p and p.create and p.create:IsVisible() then return p.create, "below" end
        -- (in a group of the finder: My group is shown, no Create button)
        return UI:SideTab("groups"), "left"
    end })
-- The one that matters most: barely used, and powerful. On its page, at its button.
ns.RegisterTutorialStep({ feature = "groupfinder", order = 20, id = "available", section = "availability", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
    title = L["Available for several things"],
    text = L["Dungeons, raids, battlegrounds and activities at once: leaders find you and invite you."],
    target = function(UI)
        local view = UI:Panel("players") and UI:Panel("players").view
        -- (I'm available..., or My availability while available)
        for _, button in ipairs(view and { view.avail, view.change } or {}) do
            if button:IsVisible() then return button, "below" end
        end
        return UI:SideTab("availability"), "left"
    end })

-- Availability: my availability and who's available. A pocket watch: it lasts a set time.
ns.RegisterTab({ key = "availability", label = "Availability", feature = "groupfinder", order = 20,
    icon = { "Interface\\Icons\\INV_Misc_PocketWatch_01", "Interface\\Icons\\INV_Misc_Note_01" },
    pages = { "players" },
    build = { players = function() return BuildPlayersPanel() end },
    badge = function() return ns.Players:CountFitting() end,
    active = function() return ns.Players:IsActive() and true or false end,
    status = function()
        local P, lines = ns.Players, {}
        if P:IsActive() then
            local left = P:Remaining()
            lines[#lines + 1] = { left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], 1, 1, 1 }
        end
        local fitting = P:CountFitting()
        if fitting > 0 then lines[#lines + 1] = { format(L["Players who fit your group: %d"], fitting), 0.1, 1, 0.1 } end
        lines[#lines + 1] = { format(L["Available players: %d"], P:CountAvailable()), 0.8, 0.8, 0.8 }
        return lines
    end,
})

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

-- The core's, pinned to the bottom of the side bar, last one lowest: (Recruiting,) Alliance,
-- Setup, Options. Setup: players who can edit the Guild Info only; everything La Taverne writes
-- there (the alliance, who can use auto-invite).
ns.RegisterTab({ key = "network", label = "Alliance", icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01",
    pages = { "network" }, bottom = true, order = 80,
    build = { network = function() return BuildNetworkPanel() end } })
ns.RegisterTab({ key = "setup", label = "Setup",
    icon = { "Interface\\Icons\\INV_Scroll_03", "Interface\\Icons\\INV_Misc_Note_01" },
    pages = { "officers" }, bottom = true, order = 90,
    build = { officers = function() return BuildOfficerPanel() end },
    allowed = function() return ns.Guild:IsOfficer() and true or false end })
ns.RegisterTab({ key = "options", label = "Options", icon = "Interface\\Icons\\INV_Misc_Gear_01",
    pages = { "options" }, bottom = true, order = 100,
    build = { options = function() return BuildOptionsPanel() end } })
-- Not a page: opens (or closes) the test guild window, one click away. Test mode only. Test mode
-- tools, set apart: small buttons sitting on top of the window's right corner (not side tabs).
ns.RegisterTab({ key = "testguild", label = "Test guild", icon = "Interface\\Icons\\INV_BannerPVP_02",
    pages = {}, tool = true, sandboxOnly = true, order = 200,
    action = function() ns.MockGuild:Toggle() end,
    status = function() return { { L["Opens the test guild window."], 1, 1, 1, true } } end })

local SECTIONS -- the tabs shown (their feature on), by order: Sections()
local currentPage = "browse"
local lastPage = {}       -- [sectionKey] = last page shown in that section
local sectionOf = {}      -- [pageKey] = section

local function Sections()
    if SECTIONS then return SECTIONS end
    SECTIONS = {}
    -- (the top tabs first, then the bottom ones: the bar is laid out in that order)
    for _, bottom in ipairs({ false, true }) do
        for _, spec in ipairs(ns.ActiveParts(ns.tabs)) do
            if (spec.bottom and true or false) == bottom then SECTIONS[#SECTIONS + 1] = spec end
        end
    end
    for _, section in ipairs(Sections()) do
        for _, page in ipairs(section.pages) do sectionOf[page] = section end
    end
    return SECTIONS
end

-- No guild (outside test mode): groups, availability, the alliance, professions and
-- auto-invite all go through a guild. Only recruiting (looking from outside the alliance,
-- Recruit.lua) and the options stay.
local GUILDLESS_PAGES = { recruiting = true, options = true }

local function PageAllowed(page)
    Sections()
    local section = sectionOf[page]
    if not section then return false end -- (its feature is off)
    if not ns.Guild:InGuild() and not GUILDLESS_PAGES[page] then return false end
    if section.allowed then return section.allowed(page) and true or false end
    return true
end

local function VisiblePages(section)
    local out = {}
    for _, page in ipairs(section.pages) do
        if PageAllowed(page) then out[#out + 1] = page end
    end
    return out
end

local function SectionBadge(section)
    if not section.badge then return 0 end
    local total = 0
    for _, page in ipairs(VisiblePages(section)) do total = total + (section.badge(page) or 0) end
    return total
end

-- Something of mine running in that section (a green dot on its side tab).
local function SectionActive(section)
    return section.active ~= nil and section.active() and true or false
end

-- The side tab's tooltip: what's going on there (white), what waits for me (green).
local function SectionStatus(section)
    return section.status and section.status() or {}
end

-- Side tab: the spellbook's skill line tab look, the section's icon, a count in the corner.
-- Icon size and spacing; the tab's frame texture scales with the icon (64 px for a 32 px icon).
local SIDE_SIZE, SIDE_STEP = 42, 58
local BESIDE_SIZE, BESIDE_GAP = 28, 12 -- a tab beside another (the relay's): size, room between
local TOOL_SIZE = 26 -- test mode tools, above the title bar
local TOOL_RIGHT = 40 -- their gap from the window's right edge (clear of the close button)

local function NewSideTab(section)
    -- A plain button with its own icon and selection glow: a CheckButton's checked texture
    -- was drawn over the icon and left the selected tab blank.
    local b = CreateFrame("Button", nil, frame, section.tool and "BackdropTemplate" or nil)
    if section.tool then
        -- A small icon in a thin dark frame: a tool, not a section of the addon.
        b:SetSize(TOOL_SIZE, TOOL_SIZE)
        if b.SetBackdrop then
            b:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 10,
                insets = { left = 2, right = 2, top = 2, bottom = 2 } })
            b:SetBackdropBorderColor(1, 0.6, 0, 1)
        end
    else
        -- A tab beside another (the relay's, beside Alliance): the same look, smaller.
        local size = section.beside and BESIDE_SIZE or SIDE_SIZE
        local scale = size / 32
        b:SetSize(size, size)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetTexture("Interface\\SpellBook\\SpellBook-SkillLineTab")
        bg:SetSize(64 * scale, 64 * scale)
        bg:SetPoint("TOPLEFT", -3 * scale, 11 * scale)
    end
    b.icon = b:CreateTexture(nil, "ARTWORK")
    if section.tool then
        b.icon:SetPoint("TOPLEFT", 3, -3)
        b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    else
        b.icon:SetAllPoints()
    end
    if type(section.icon) == "table" then
        SetFirstTexture(b.icon, unpack(section.icon))
    else
        b.icon:SetTexture(section.icon)
    end
    b.selected = b:CreateTexture(nil, "OVERLAY")
    b.selected:SetAllPoints()
    b.selected:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.selected:SetBlendMode("ADD")
    b.selected:Hide()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    function b:SetChecked(on) self.selected:SetShown(on and true or false) end
    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", -1, 2)
    -- Something of mine running there: a green dot, top right (like the minimap button's).
    b.dot = b:CreateTexture(nil, "OVERLAY", nil, 2)
    b.dot:SetTexture("Interface\\FriendsFrame\\StatusIcon-Online")
    local dot = section.beside and 16 or 24
    b.dot:SetSize(dot, dot)
    b.dot:SetPoint("TOPRIGHT", dot / 3, dot / 3)
    b.dot:Hide()
    b:SetScript("OnClick", function()
        if section.action then section.action() else UI:ShowSection(section.key) end
        if SOUNDKIT and SOUNDKIT.IG_CHARACTER_INFO_TAB then PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB) end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L[section.label])
        for _, line in ipairs(SectionStatus(section)) do GameTooltip:AddLine(line[1], line[2], line[3], line[4], line[5]) end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.section = section
    return b
end

local function LayoutSideTabs()
    local currentSection = sectionOf[currentPage]
    local y = -36
    local shownBottom, shownTools, shownBeside, byKey = {}, {}, {}, {}
    for _, b in ipairs(frame.SideTabs) do
        byKey[b.section.key] = b
        local section = b.section
        local shown
        if section.action then
            shown = (not section.sandboxOnly or ns.Guild:ShowsSandbox()) and true or false
        else
            shown = #VisiblePages(section) > 0
        end
        b:SetShown(shown)
        b:SetChecked(section == currentSection)
        local badge = shown and SectionBadge(section) or 0
        b.count:SetText(badge > 0 and badge or "")
        if b.dot then b.dot:SetShown(shown and SectionActive(section)) end
        if shown then
            b:ClearAllPoints()
            if section.tool then
                shownTools[#shownTools + 1] = b
            elseif section.beside then
                shownBeside[#shownBeside + 1] = b
            elseif section.bottom then
                shownBottom[#shownBottom + 1] = b
            else
                b:SetPoint("TOPLEFT", frame, "TOPRIGHT", -1, y)
                y = y - SIDE_STEP
            end
        end
    end
    -- Tabs beside another one (the relay's, beside Alliance): to its right, centered on it.
    local besideShown = false
    for _, b in ipairs(shownBeside) do
        local host = byKey[b.section.beside]
        if host and host:IsShown() then
            b:SetPoint("LEFT", host, "RIGHT", BESIDE_GAP, 0)
            besideShown = true
        else
            b:Hide()
        end
    end
    -- Kept on screen with the side tabs, and the one beside when there's one.
    if frame.SetClampRectInsets then
        frame:SetClampRectInsets(0, SIDE_SIZE + 6 + (besideShown and (BESIDE_GAP + BESIDE_SIZE) or 0), TOOL_SIZE + 2, 0)
    end
    -- Bottom group, stacked upwards from the bottom of the frame.
    local by = 24
    for i = #shownBottom, 1, -1 do
        shownBottom[i]:SetPoint("BOTTOMLEFT", frame, "BOTTOMRIGHT", -1, by)
        by = by + SIDE_STEP
    end
    -- Test tools, on top of the window's right corner, the last one rightmost.
    local tx = -TOOL_RIGHT
    for i = #shownTools, 1, -1 do
        shownTools[i]:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", tx, 1)
        tx = tx - TOOL_SIZE - 4
    end
end

-- A page's panel, built the first time it's needed (shown, or asked for: the tutorial), hidden
-- until shown. nil: no such page (its feature is off) or no window yet.
local function BuildPanel(page)
    if panels[page] then return panels[page] end
    local section = Sections() and sectionOf[page]
    local build = section and section.build and section.build[page]
    if not build or not frame then return nil end
    panels[page] = build()
    return panels[page]
end

local function CreateMainFrame()
    frame = CreateFrame("Frame", "LaTaverneFrame", UIParent, "ButtonFrameTemplate")
    -- (36 more than before the portrait: the band beside it; 40 more for the create form's
    -- Later, weekly: its days and the line under them above the Plan button)
    frame:SetSize(780, 656)
    frame:SetPoint("CENTER", -20, 0)
    frame:SetScale(ns.db.scale or 1) -- window size, from Options
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    -- Keep the side tabs and test tools (above the title bar) on screen too.
    if frame.SetClampRectInsets then frame:SetClampRectInsets(0, SIDE_SIZE + 6, TOOL_SIZE + 2, 0) end
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(frame) end
    -- The Nation du Québec lynx in the round portrait, top left, on every page. The pages start
    -- under it (the template's band beside the portrait).
    if ButtonFrameTemplate_ShowPortrait then ButtonFrameTemplate_ShowPortrait(frame) end
    if ButtonFrameTemplate_ShowAttic then ButtonFrameTemplate_ShowAttic(frame) end
    local portrait = frame.GetPortrait and frame:GetPortrait()
        or frame.portrait or (frame.PortraitContainer and frame.PortraitContainer.portrait)
    if portrait then
        if SetPortraitToTexture then
            SetPortraitToTexture(portrait, "Interface\\AddOns\\LaTaverne\\media\\lynx_logo")
        else
            portrait:SetTexture("Interface\\AddOns\\LaTaverne\\media\\lynx_logo")
        end
    end

    -- The little lynx living in the band beside the portrait (right third), on every page.
    ns.Lynx:Attach(frame, frame.Inset)

    local titleText = frame.TitleText or (frame.TitleContainer and frame.TitleContainer.TitleText)
    if frame.SetTitle then
        frame:SetTitle("La Taverne  ·  Nation du Québec")
    elseif titleText then
        titleText:SetText("La Taverne  ·  Nation du Québec")
    end
    -- The template's close button goes through the panel manager, which may ignore addon frames.
    if frame.CloseButton then
        frame.CloseButton:SetScript("OnClick", function() frame:Hide() end)
    end
    tinsert(UISpecialFrames, "LaTaverneFrame")

    -- Test mode, said once for the whole addon: an orange banner on top of the window, left
    -- of the test tools. No other page repeats it.
    local badge = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    badge:SetHeight(TOOL_SIZE)
    badge:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -(TOOL_RIGHT + 2 * (TOOL_SIZE + 4)), 1)
    if badge.SetBackdrop then
        badge:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 },
        })
        badge:SetBackdropColor(0.1, 0.05, 0, 0.85)
        badge:SetBackdropBorderColor(1, 0.6, 0, 1)
    end
    badge.text = NewLabel(badge, "|cffff9900" .. L["Test mode: everything stays in the test guild, nothing reaches your real guild."] .. "|r", "GameFontNormal")
    badge.text:SetPoint("CENTER")
    badge:SetWidth(badge.text:GetStringWidth() + 24)
    badge:EnableMouse(true)
    badge:SetScript("OnEnter", function(self)
        ShowTooltip(self, { L["Test mode"], GuildLine(),
            L["Nothing goes to your real guild: groups, players and chat stay in the test guild."] })
    end)
    badge:SetScript("OnLeave", function() GameTooltip:Hide() end)
    badge:Hide()
    frame.TestBadge = badge


    -- Pages: one side tab per section; a section's other pages open from a button on its page
    -- (Settings, Setup, Create a group), with Back to return. No bottom tabs.
    frame.SideTabs = {}
    -- (a page's panel is built the first time it's shown: BuildPanel)
    for _, section in ipairs(Sections()) do
        frame.SideTabs[#frame.SideTabs + 1] = NewSideTab(section)
    end

    frame:SetScript("OnShow", function() UI:Refresh() end)
    -- Raised above the game's Settings (UI:OpenOverSettings) only until closed.
    frame:SetScript("OnHide", function()
        if frame.normalStrata then
            frame:SetFrameStrata(frame.normalStrata)
            frame.normalStrata = nil
        end
    end)
    frame:HookScript("OnHide", function()
        UI.focusGroup = nil
        if ns.Tutorial then ns.Tutorial:Forget() end
    end)
    frame:Hide()
    -- With the gamepad UI on: the pad's buttons while the window is open (Gamepad.lua).
    if ns.Gamepad then ns.Gamepad.Attach(frame) end
end

-- The page to land on when the current one isn't allowed anymore.
local function Fallback(page)
    local section = sectionOf[page]
    local visible = section and VisiblePages(section) or {}
    -- A tab beside another (the relay's, Advanced mode turned off): back to that one's page.
    if not visible[1] and section and section.beside then
        for _, s in ipairs(Sections()) do
            if s.key == section.beside then visible = VisiblePages(s) end
        end
    end
    if visible[1] then return visible[1] end
    if PageAllowed("browse") then return "browse" end
    -- (no guild: the first page left, Recruiting or Options)
    for _, s in ipairs(Sections()) do
        if not s.tool and VisiblePages(s)[1] then return VisiblePages(s)[1] end
    end
    return "options"
end

local wasInGroup -- in a group of the finder at the last refresh (nil before the first one)

function UI:Refresh()
    if not frame or not frame:IsShown() then return end
    -- Last invitation gone while looking at it, officer rank lost, test mode left...
    if not PageAllowed(currentPage) then
        self:ShowPage(Fallback(currentPage))
        return
    end
    -- Just joined, posted, left or removed a group: Groups goes to My group or Browse.
    local inGroup = InFinderGroup()
    local changed = wasInGroup ~= nil and wasInGroup ~= inGroup
    wasInGroup = inGroup
    if changed and (currentPage == "browse" or currentPage == "mygroup") and currentPage ~= GroupsHome() then
        self:ShowPage(GroupsHome())
        return
    end
    LayoutSideTabs()
    frame.TestBadge:SetShown(ns.Guild:ShowsSandbox() and true or false)
    local panel = panels[currentPage]
    if panel then panel:Refresh() end
    -- Looking at Browse: the invitations on top won't pull me there again.
    if currentPage == "browse" then ns.Groups:MarkInvitationsSeen() end
    if currentPage == "mygroup" then ns.Groups:MarkRequestsSeen() end
end

function UI:ShowPage(page)
    if not frame then CreateMainFrame() end
    if not sectionOf[page] then page = "browse" end
    -- My group was removed on its own: the Groups section opens on the create form, filled in
    -- with it (once).
    if (page == "browse" or page == "mygroup") and frame:IsShown() and not self.fromLink and ns.Groups:HasRepost() then
        self.repost = ns.Groups:TakeRepost()
        page = "mygroup"
    end
    -- /taverne relay without Advanced mode: its page until another one is shown.
    if page ~= "relay" then self.relayAsked = nil end
    if page ~= "autoinvite" and page ~= "autoinviteSettings" then self.autoInviteAsked = nil end
    if not PageAllowed(page) then page = Fallback(page) end
    if page ~= "browse" then self.focusGroup = nil end
    if page ~= "mygroup" then self.editPlanned = nil end
    currentPage = page
    lastPage[sectionOf[page].key] = page
    BuildPanel(page)
    for key, panel in pairs(panels) do
        panel:SetShown(key == page)
    end
    self:Refresh()
    -- (the player moving away during the first-time tutorial ends it, Tutorial.lua)
    if ns.Tutorial then ns.Tutorial:PageShown() end
end

-- The page shown (Gamepad.lua: what the d-pad goes through).
function UI:CurrentPanel()
    return panels[currentPage]
end

-- For the first-time tutorial (Tutorial.lua): the window, a page, the page shown, a section's
-- side tab.
function UI:MainFrame() return frame end

function UI:CurrentPage() return currentPage end

function UI:Panel(page) return BuildPanel(page) end

function UI:SideTab(key)
    for _, tab in ipairs(frame and frame.SideTabs or {}) do
        if tab.section and tab.section.key == key then return tab end
    end
end

-- A side tab is there (its feature on).
function UI:HasSection(key)
    for _, section in ipairs(Sections()) do
        if section.key == key then return true end
    end
    return false
end

-- A section opens on the page last seen there.
function UI:ShowSection(key)
    for _, section in ipairs(Sections()) do
        if section.key == key then
            local page = lastPage[key]
            -- Groups: back on My group while in one (not a Browse look around from before).
            if page == "browse" or page == "mygroup" or page == "planned" then page = GroupsHome() end
            if not page or not PageAllowed(page) then page = VisiblePages(section)[1] end
            if page then self:ShowPage(page) end
            return
        end
    end
end

-- LB / RB (Gamepad.lua): the previous or next section with a side tab, round the end. Not the
-- test mode tools.
function UI:CycleSection(delta)
    local shown, at = {}, nil
    for _, section in ipairs(Sections()) do
        if not section.tool and #VisiblePages(section) > 0 then
            shown[#shown + 1] = section
            if section == sectionOf[currentPage] then at = #shown end
        end
    end
    if #shown == 0 then return end
    local i = at and (at - 1 + delta) % #shown + 1 or (delta > 0 and 1 or #shown)
    self:ShowSection(shown[i].key)
end

-- From the chat's [View] link: Browse, scrolled to that group (My group when it's mine).
function UI:ShowGroup(id)
    if not frame then CreateMainFrame() end
    -- (Not the filled-in form of a removed group of mine: the group the link points to.)
    self.fromLink = true
    frame:Show()
    C_Timer.After(0, function() self.fromLink = nil end)
    local mine = ns.Groups:GetMine()
    if mine and mine.id == id then
        self:ShowPage("mygroup")
        return
    end
    local exists = false
    for _, l in ipairs(ns.Groups:GetListings()) do
        if l.id == id then exists = true break end
    end
    if not exists then
        self.focusGroup = nil
        self:ShowPage("browse")
        ns.Print(L["That group isn't listed any more."])
        return
    end
    -- Shown even if the filters hide it (until I leave the page), and it glows for a moment.
    local FLASH = 3
    self.focusGroup = { id = id, flashUntil = GetTime() + FLASH }
    self:ShowPage("browse")
    local box = panels.browse and panels.browse.box
    if box and box.ScrollToElementDataByPredicate then
        box:ScrollToElementDataByPredicate(function(e) return e.listing and e.listing.id == id end,
            ScrollBoxConstants and ScrollBoxConstants.AlignCenter)
    end
    -- Stop the glow once it's over (a refresh of the rows does it).
    C_Timer.After(FLASH + 0.1, function()
        if self.focusGroup and self.focusGroup.id == id and currentPage == "browse" then self:Refresh() end
    end)
end

-- Shows the window on the page it opens on.
local function ShowWindow()
    frame:Show()
    -- A new invitation I haven't seen yet: open on Browse, where it's on top (once).
    -- Otherwise Groups opens on My group while in one.
    local page = currentPage
    if page == "browse" or page == "mygroup" then page = GroupsHome() end
    UI:ShowPage(ns.Groups:HasUnseenInvitation() and "browse" or page)
end

function UI:Open()
    if not frame then CreateMainFrame() end
    -- No page shown yet (the window's first opening): the one it opens on, or the window was
    -- empty (What's new's Open La Taverne). Otherwise as it was: callers often show a page next.
    local panel = panels[currentPage]
    if not (panel and panel:IsShown()) then
        ShowWindow()
    else
        frame:Show()
    end
end

-- From the button in the game's Settings: its window is on the HIGH strata, so this one goes
-- there too, on top, until closed (then back where it was). The Settings stay open.
function UI:OpenOverSettings(page)
    if not frame then CreateMainFrame() end
    frame.normalStrata = frame.normalStrata or frame:GetFrameStrata()
    frame:SetFrameStrata("HIGH")
    frame:Show()
    frame:Raise()
    self:ShowPage(page)
end

-- Window size (Options): the scale, kept. The window stays centered on the same point.
function UI:SetScale(scale)
    ns.db.scale = scale ~= 1 and scale or nil
    if not frame then return end
    local x, y = frame:GetCenter()
    local old = frame:GetEffectiveScale()
    frame:SetScale(scale)
    if x and y then
        local ratio = old / frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * ratio, y * ratio)
    end
end

-- Back to the middle of the screen (Options).
function UI:ResetPosition()
    if not frame then return end
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", -20, 0)
    if frame.SetUserPlaced then frame:SetUserPlaced(false) end
end

-- The Zone tab (Calls.lua): its list, or my call's form (form). Over the world map when it's
-- open (its button and lynx tab open this), until closed, like UI:OpenOverSettings.
function UI:ShowZone(form)
    if not frame then CreateMainFrame() end
    if WorldMapFrame and WorldMapFrame:IsShown() then
        frame.normalStrata = frame.normalStrata or frame:GetFrameStrata()
        frame:SetFrameStrata("HIGH")
    end
    frame:Show()
    frame:Raise()
    self:ShowPage("zone")
    if currentPage == "zone" and panels.zone then panels.zone:ShowForm(form) end
end

-- The window open but under the world map (opened before the map, not raised over it): not
-- seen, so the map's button and the key bring it up instead of closing it.
function UI:IsUnderMap()
    return frame ~= nil and WorldMapFrame ~= nil and WorldMapFrame:IsShown() and not frame.normalStrata
end

-- The Zone tab's list is the page shown (the map button and the menus close it then).
function UI:IsZoneListShown()
    return frame ~= nil and frame:IsShown() and currentPage == "zone" and not self:IsUnderMap()
        and not (ns.ZonePage and ns.ZonePage.FormShown())
end

function UI:IsZoneFormShown()
    return not self:IsUnderMap() and ns.ZonePage ~= nil and ns.ZonePage.FormShown() or false
end

function UI:ShowAutoInvite()
    if not frame then CreateMainFrame() end
    frame:Show()
    self.autoInviteAsked = true -- (after Show: showing the window may show its last page first)
    self:ShowPage("autoinvite")
end

function UI:Toggle()
    if not frame then CreateMainFrame() end
    if frame:IsShown() then
        frame:Hide()
    else
        ShowWindow()
        -- The first-time tutorial's steps not seen yet (Tutorial.lua): only when the window is
        -- opened plainly (key, minimap button, /taverne), never over a page opened for something
        -- (a call, a [View] link, auto-invite).
        if ns.Tutorial then ns.Tutorial:TryStart() end
    end
end

-- Key binding (Bindings.xml): shown in the game's Key Bindings under AddOns, and set from the Options tab.
BINDING_HEADER_LATAVERNE = "La Taverne"
BINDING_NAME_LATAVERNE_TOGGLE = L["Open / close La Taverne"]
function LaTaverne_Toggle()
    UI:Toggle()
end

function UI:OnInit()
    ns.Groups:OnChange(function()
        UI:Refresh()
        Planned.CheckPlanClash()
    end)
    ns.Schedule:OnChange(function() UI:Refresh() end)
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
    ns.Players:OnChange(function() UI:Refresh() end)
    ns.Presence:OnChange(function() UI:Refresh() end)
    -- The Auto-invite side tab shows the queue count.
    ns.Invites:OnChange(function() UI:Refresh() end)
    -- The alliance is read a few seconds after login, and its channel gets ready later still:
    -- an open window follows both.
    ns.Alliance:OnChange(function() UI:Refresh() end)
    ns.Comm:OnReady(function() UI:Refresh() end)
    -- Who relays for each guild (Alliance page), whether I do (Options).
    ns.Relay:OnChange(function() UI:Refresh() end)
end


function UI:OnLogin()
    -- Party changes update the member list of the create form.
    ns.On("GROUP_ROSTER_UPDATE", function() UI:Refresh() end)
    -- Keep "3 min ago" texts current while the window is open.
    C_Timer.NewTicker(30, function() UI:Refresh() end)
    -- Our chat links: |Haddon:LaTaverne:group:<id>|h (also call:<name key>, a zone call's [Map]). Recent UIs hand "addon" links to
    -- EventRegistry, others only to SetItemRef: listen to both, and handle a click only once
    -- (the same link again within half a second is that same click).
    local lastLink, lastTime
    local function OnLink(link)
        if type(link) ~= "string" then return end
        local kind, data = link:match("^addon:LaTaverne:(%a+):(.+)$")
        if not kind then return end
        if link == lastLink and GetTime() - lastTime < 0.5 then return end
        lastLink, lastTime = link, GetTime()
        if kind == "group" then
            UI:ShowGroup(data)
        elseif kind == "planned" then
            UI:OpenPlanned(data)
        elseif kind == "autoinvite" then
            UI:ShowAutoInvite()
        elseif kind == "call" then
            if ns.Calls then ns.Calls:ShowOnMap(data) end
        elseif kind == "avail" then
            local ok, err, why = ns.Players:Start()
            if why == "choose" then
                OpenAvailability() -- (the form, to choose)
            elseif not ok and err then
                ns.Print(err)
            end
        end
    end
    if EventRegistry and EventRegistry.RegisterCallback then
        EventRegistry:RegisterCallback("SetItemRef", function(_, link) OnLink(link) end, UI)
    end
    if SetItemRef then
        hooksecurefunc("SetItemRef", function(link) OnLink(link) end)
    end
end
