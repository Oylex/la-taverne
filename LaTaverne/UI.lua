-- Main window, built from Blizzard's own templates so it looks like the default UI, and the
-- widget kit every page uses (ns.UIKit). Side tabs (sections) on the right edge, registered by
-- each feature (ns.RegisterTab); a section's other pages open from a button on its page:
-- - Groups (GroupsPage.lua): open guild groups (invitations on top) and My group (post / manage
--           / member view), one page for the player: My group while in a group of the finder
-- - Availability (AvailabilityPage.lua): my availability, the dungeons asked for, who's available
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
        -- (lines.nowrap[i]: that line on one line, however long: a name, a date)
        GameTooltip:AddLine(lines[i] == "" and " " or lines[i], 1, 1, 1, not (lines.nowrap and lines.nowrap[i]))
    end
    GameTooltip:Show()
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

-- "I'm available..." buttons (Availability page, minimap menu): the Availability form.
local function OpenAvailability()
    UI:Open()
    UI:ShowPage("players")
    if panels.players then panels.players:ShowForm(true) end
end
UI.OpenAvailability = OpenAvailability

-- In a group of the finder (mine, or someone else's I joined)? Then Groups opens on My group,
-- and Browse is a look around, with a way back.
local function InFinderGroup()
    return (ns.Groups:GetMine() or ns.Groups:GetJoined()) and true or false
end

-- The page the Group finder tab opens: My group while in one, the list otherwise.
local function GroupsHome()
    return InFinderGroup() and "mygroup" or "browse"
end

local function WithTooltip(widget, lines)
    widget:SetScript("OnEnter", function(self) ShowTooltip(self, lines) end)
    widget:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return widget
end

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
-- Every player known, in one list: my guild's members (with La Taverne or not), the allied
-- guilds' La Taverne players, their members without it passed on by their relay, and my
-- favorites; online ones, then the offline ones in a part of their own (folded), favorites first
-- in each. A search box and a guild narrow it down, the sort on the right. Above it, one compact
-- row per guild: what's going on there and who relays (a guild never seen last, greyed). The
-- channel's state at the top. Officers change the alliance on the Setup
-- page; the shared chat switch is in Options.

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
    unverified = { WAIT_ICON, "ff9900", "not checked" }, -- (why: in the tooltip)
    disputed = { WAIT_ICON, "ff9900", "disputed" },
    denied = { NO_ICON, "ff4040", "not in this guild" },
}

-- A relayed player's (Vouch.lua: a member without La Taverne, heard through their guild's
-- relay) the same way. (only the states that aren't verified show).
local RELAYED_SHORT = {
    confirmed = { READY_ICON, "20ff20", "confirmed" },
    unverified = { WAIT_ICON, "ff9900", "not checked" },
    disputed = { WAIT_ICON, "ff9900", "disputed" },
    denied = { NO_ICON, "ff4040", "not in this guild" },
}
local LYNX_GREY = "|TInterface\\AddOns\\LaTaverne\\media\\lynx_icon_grey:0|t "

-- Advanced mode (Options): a player's vouching tier (Vouch.lua) as the tooltip's last line.
local function AddTierLine(tip, line)
    if ns.db.advanced and line then tip[#tip + 1] = "|cffa0a0a0" .. line .. "|r" end
end

-- (a part's title as the Group finder's: room above it, its text at the bottom, a line after it)
local HEAD_ROW, GUILD_ROW, PLAYER_ROW, NOTE_ROW, GAP_ROW = 30, 42, 24, 24, 10

-- A party invite, the game's way (the game says why when it can't).
local function InviteToGroup(name)
    if C_PartyInfo and C_PartyInfo.InviteUnit then C_PartyInfo.InviteUnit(name) elseif InviteUnit then InviteUnit(name) end
end

-- Right-click on a player of the Alliance page: /who (another guild's player not confirmed yet:
-- a confirmed one needs no more proof), favorite, whisper, invite.
local function PlayerMenu(name, canWho, info)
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
        ns.Favorites.MenuButton(root, name, info)
        ns.Notes.MenuButton(root, name)
        root:CreateButton(L["Whisper"], function() Whisper(name) end)
        root:CreateButton(L["Invite to a group"], function() InviteToGroup(name) end)
    end
end

local FOLD_OPEN = "|TInterface\\Buttons\\UI-MinusButton-Up:16:16|t "
local FOLD_CLOSED = "|TInterface\\Buttons\\UI-PlusButton-Up:16:16|t "

-- A player of the list (Collect): { key, name, class, level, guild, tag, seen, online, and one
-- of: mine (my guild; addon when they run La Taverne), ally (an allied La Taverne player, with
-- Vouch's state, reason, hidden, remembered, tierLine), relayed (an allied member without La
-- Taverne, through their relay), favorite (only known as one of my favorites) }.

-- The middle column: what La Taverne knows of them.
local function StateText(p)
    if p.relayed then
        -- "Without La Taverne" as for guildmates, then only a state that isn't verified (the
        -- tooltip says how they were, or that they're only on the map).
        local short = p.state ~= "confirmed" and RELAYED_SHORT[p.state]
        return LYNX_GREY .. "|cff808080" .. L["Without La Taverne"] .. "|r"
            .. (short and ("  " .. short[1] .. " |cff" .. short[2] .. L[short[3]] .. "|r") or "")
            .. ((p.hidden or 0) > 0 and ("  |cffff4040" .. format(L["%d hidden"], p.hidden) .. "|r") or "")
    elseif p.mine then
        if not p.addon then
            return "|cff808080" .. (p.online and L["Without La Taverne"] or L["offline"]) .. "|r"
        end
        if not p.online then return "|cff808080" .. L["offline"] .. "|r" end
        local ver = ns.Comm:GetVersion(p.name)
        -- The version always: green when it's the latest known, grey otherwise.
        if ver and ns.Comm:IsLatest(ver) then return "|cff40ff40La Taverne v" .. ver .. "|r" end
        return "|cff808080" .. (ver and ("La Taverne v" .. ver) or ("La Taverne, " .. L["version not heard yet"])) .. "|r"
    elseif p.ally then
        if p.remembered then return "|cff808080" .. L["offline"] .. "|r" end
        -- Verified: nothing to say on the row (the tooltip says how); only what isn't is shown.
        local short = p.state ~= "confirmed" and VOUCH_SHORT[p.state]
        -- Their La Taverne version first (as for guildmates), then whether they're checked.
        local ver = p.online and ns.Comm:GetVersion(p.name)
        return (ver and ((ns.Comm:IsLatest(ver) and "|cff40ff40" or "|cff808080") .. "La Taverne v" .. ver .. "|r  ") or "")
            .. ((short and (short[1] .. " |cff" .. short[2] .. L[short[3]] .. "|r"))
            or (p.state == "confirmed" and "")
            or ("|cff808080" .. (p.state and L["Checking..."] or L["not checked yet"]) .. "|r"))
            .. ((p.hidden or 0) > 0 and ("  |cffff4040" .. format(L["%d hidden"], p.hidden) .. "|r") or "")
    end
    return "|cff808080" .. L["offline"] .. "|r"
end

local function PlayerTooltip(p)
    local tip
    if p.relayed then
        local state = { ns.Vouch.StateText(p),
            L["Doesn't run La Taverne: their guild chat and map position reach you through their guild's relay."] }
        if (p.hidden or 0) > 0 then state[#state + 1] = format(L["%d messages hidden this session."], p.hidden) end
        if p.seen then state[#state + 1] = L["Last heard from:"] .. " " .. Ago(p.seen) end
        AddTierLine(state, p.tierLine)
        tip = ns.PlayerTip.Lines(p.name, { class = p.class, level = p.level, tag = p.tag, guild = p.guild,
            offline = not p.online, stateLines = state })
    elseif p.ally then
        local state = { not p.remembered and ns.Vouch.StateText(p) or nil } -- (offline: the tooltip says so, and when they were last heard)
        if (p.hidden or 0) > 0 then state[#state + 1] = format(L["%d messages hidden this session."], p.hidden) end
        if p.seen then state[#state + 1] = L["Last heard from:"] .. " " .. Ago(p.seen) end
        if not p.remembered then AddTierLine(state, p.tierLine) end
        tip = ns.PlayerTip.Lines(p.name, { class = p.class, level = p.level, tag = p.tag, guild = p.guild,
            offline = not p.online, stateLines = state })
    else
        tip = ns.PlayerTip.Lines(p.name, { class = p.class, level = p.level, tag = p.tag,
            offline = not p.online, seen = (p.addon or p.favorite) and p.seen or nil })
    end
    local canWho = (p.ally or p.relayed) and p.state ~= "confirmed" and ns.Vouch:CanWho()
    return ns.PlayerTip.Hint(tip, canWho and L["Right-click: /who, favorite, note, whisper, invite."]
        or L["Right-click: favorite, note, whisper, invite."])
end

-- Rows: a part's title (head: folds the Guilds part), a guild (its activity, then its relays
-- under it), a player, a note, the gap between two parts.
local function InitAllianceRow(row, item)
    if not row.built then
        row.card = CreateFrame("Frame", nil, row, "BackdropTemplate")
        row.card:SetPoint("TOPLEFT", 0, 0)
        row.card:SetPoint("BOTTOMRIGHT", 0, 2)
        BoxBackdrop(row.card, { 1, 0.82, 0, 0.06 }, { 1, 0.82, 0, 0.5 })
        row.head = NewLabel(row, nil, "GameFontNormal")
        row.head:SetPoint("BOTTOMLEFT", 8, 6)
        row.headLine = row:CreateTexture(nil, "ARTWORK")
        row.headLine:SetColorTexture(1, 0.82, 0, 0.25)
        row.headLine:SetHeight(1)
        row.headLine:SetPoint("LEFT", row.head, "RIGHT", 10, 0)
        row.headLine:SetPoint("RIGHT", row, "RIGHT", -8, 0)
        row.title = NewLabel(row, nil, "GameFontNormal")
        row.title:SetPoint("TOPLEFT", 10, -6)
        row.side = NewLabel(row, nil, "GameFontHighlightSmall")
        row.side:SetPoint("TOPRIGHT", -12, -7)
        row.relay = NewLabel(row, nil, "GameFontHighlightSmall")
        row.relay:SetPoint("TOPLEFT", 26, -24)
        row.relay:SetJustifyH("LEFT")
        row.relay:SetWordWrap(false)
        row.name = NewLabel(row)
        row.name:SetPoint("LEFT", 10, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.seen = NewLabel(row, nil, "GameFontDisableSmall")
        row.seen:SetPoint("RIGHT", -12, 0)
        row.state = NewLabel(row, nil, "GameFontHighlightSmall")
        row.state:SetPoint("LEFT", 300, 0)
        row.state:SetPoint("RIGHT", row.seen, "LEFT", -10, 0) -- a long state is cut, never over the time
        row.state:SetJustifyH("LEFT")
        row.state:SetWordWrap(false)
        row.name:SetPoint("RIGHT", row.state, "LEFT", -8, 0) -- a long name and tag: cut, never over it
        row.note = NewLabel(row, nil, "GameFontDisable")
        row.note:SetPoint("LEFT", 26, 0)
        row.hit = CreateFrame("Button", nil, row)
        row.hit:SetAllPoints()
        -- (a part's title lights up under the mouse, as the Group finder's)
        row.headGlow = row.hit:CreateTexture(nil, "HIGHLIGHT")
        row.headGlow:SetAllPoints()
        row.headGlow:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.headGlow:SetBlendMode("ADD")
        row.hit:SetScript("OnEnter", function(self) if self.tooltip then ShowTooltip(self, self.tooltip) end end)
        row.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- (folding on the press: see InitBrowseRow)
        -- (the right-click on the press too, its menu a frame later: see PlayerTip.MenuSoon)
        row.hit:RegisterForClicks("LeftButtonDown", "RightButtonDown")
        row.hit:SetScript("OnClick", function(self, button)
            if button == "RightButton" then
                local menu = self.menu
                if menu then
                    GameTooltip:Hide()
                    C_Timer.After(0, function() if self:IsVisible() then ns.ContextMenu(self, menu) end end)
                end
            elseif self.onClick then
                self.onClick()
            end
        end)
        -- Another guild's relay not checked yet: a /who of it, at the end of its relays' line
        -- (what it passes on is only as checked as it is).
        row.who = NewButton(row, L["Check identity"], 120, 18)
        -- (as wide as its text, in any language)
        local text = row.who:GetFontString()
        if text then row.who:SetWidth(math.ceil(text:GetStringWidth()) + 20) end
        row.who:SetPoint("BOTTOMRIGHT", -10, 5)
        row.who:SetFrameLevel(row.hit:GetFrameLevel() + 2)
        -- (on the press: the list is redrawn often, a redraw between the press and the release
        -- lost the click)
        row.who:RegisterForClicks("LeftButtonDown")
        row.who:SetScript("OnClick", function(self) if self.name then ns.Vouch:WhoPlayer(self.name) end end)
        row.who:SetScript("OnEnter", function(self)
            ShowTooltip(self, { L["Check with /who"],
                L["This relay isn't checked yet: what it passes on isn't either. The game says which guild it is in: proof no player can fake."],
                L["One search every few seconds."] })
        end)
        row.who:SetScript("OnLeave", function() GameTooltip:Hide() end)
        row.built = true
    end
    local head, guild, player, note = item.kind == "head", item.kind == "guild", item.kind == "player", item.kind == "note"
    local whoName = guild and item.whoName or nil
    row.who:SetShown(whoName ~= nil)
    row.who.name = whoName
    row.who:SetEnabled(not ns.Vouch:WhoBusy())
    row.relay:SetPoint("RIGHT", whoName and row.who or row, whoName and "LEFT" or "RIGHT", -10, 0)
    row.card:SetShown(guild)
    row.head:SetShown(head)
    row.headLine:SetShown(head)
    row.headGlow:SetShown(head)
    row.title:SetShown(guild)
    row.side:SetShown(guild)
    row.relay:SetShown(guild)
    row.name:SetShown(player)
    row.state:SetShown(player)
    row.seen:SetShown(player)
    row.note:SetShown(note)
    row.hit:EnableMouse(head or guild or player)

    row.hit.tooltip = item.tooltip
    row.hit.onClick = item.onClick
    row.hit.menu = nil
    row:SetAlpha(1)
    if head then
        row.head:SetText((item.onClick and (item.open and FOLD_OPEN or FOLD_CLOSED) or "") .. item.text)
    elseif guild then
        -- (a guild nobody of was ever seen: greyed)
        if item.never then row:SetAlpha(0.5) end
        row.title:SetText(item.name .. "  |cff8fb8e8[" .. (item.tag or "?") .. "]|r"
            .. (item.mine and ("  |cff20ff20" .. L["your guild"] .. "|r") or "")) -- (green, like the activity and the channel)
        row.side:SetText(item.side or "")
        row.relay:SetText(item.relay or "")
    elseif player then
        local p = item.player
        -- Offline: greyed. Without La Taverne (online): the whole line faded, as in the Group finder.
        local tag = not p.mine and p.tag or nil
        local name = p.online and NameText(p.name, p.class, tag)
            or (ns.ClassIcon(p.class) .. " |cff9d9d9d" .. p.name .. "|r" .. (tag and ("  |cff8fb8e8[" .. tag .. "]|r") or ""))
        row.name:SetText(name .. ns.PlayerTip.Marks(p.name))
        row.state:SetText(StateText(p))
        -- (offline and nothing known: "unknown", so the column never looks broken)
        row.seen:SetText(p.seen and Ago(p.seen) or (not p.online and ("|cff808080" .. L["unknown"] .. "|r")) or "")
        if p.online and not p.addon then row:SetAlpha(0.6) end
        row.hit.tooltip = PlayerTooltip(p)
        row.hit.menu = PlayerMenu(p.name, (p.ally or p.relayed) and p.state ~= "confirmed",
            { class = p.class, level = p.level, tag = p.tag, guild = p.guild })
    elseif note then
        row.note:SetText(item.text)
    end
end

local function AllianceRowHeight(item)
    if item.kind == "head" then return HEAD_ROW end
    if item.kind == "guild" then return GUILD_ROW end
    if item.kind == "gap" then return GAP_ROW end
    if item.kind == "note" then return NOTE_ROW end
    return PLAYER_ROW
end

-- Everyone known, once each (the first source wins): my guild's La Taverne players, the rest of
-- my guild's roster, the allied La Taverne players, their members heard through their relay, my
-- favorites not among them. Me left out.
local function Collect()
    local list, byKey = {}, {}
    local function Add(p)
        local key = p.name and ns.NameKey(p.name)
        if not key or byKey[key] or ns.IsMe(p.name) then return end
        p.key = key
        byKey[key] = p
        list[#list + 1] = p
    end
    local function Copy(t, extra)
        local out = {}
        for k, v in pairs(t) do out[k] = v end
        for k, v in pairs(extra) do out[k] = v end
        return out
    end
    local myGuild = ns.Guild:GetName()
    for _, u in ipairs(ns.Presence:GetGuildAddonUsers()) do
        Add({ name = u.name, class = u.class, level = u.level, seen = u.seen, online = u.online,
            mine = true, addon = true, guild = myGuild })
    end
    for _, m in ipairs(ns.Guild:GetMembers()) do
        -- (the game's last online for an offline one, kept on their La Taverne row when it's later)
        local had = m.name and byKey[ns.NameKey(m.name) or ""]
        if had and m.seen and not had.online and (had.seen or 0) < m.seen then had.seen = m.seen end
        Add({ name = m.name, class = m.class, level = m.level, online = m.online, seen = m.seen, mine = true, guild = myGuild })
    end
    for _, pl in ipairs(ns.Vouch:GetPlayers()) do Add(Copy(pl, { ally = true, addon = true })) end
    for _, pl in ipairs(ns.Vouch:GetRelayed()) do Add(Copy(pl, { relayed = true })) end
    for _, rec in ipairs(ns.Favorites.All()) do
        Add({ name = rec.name, class = rec.class, level = rec.level, tag = rec.tag, seen = rec.seen,
            online = false, favorite = true })
    end
    return list, byKey
end

function BuildNetworkPanel()
    local p = NewPanel()
    -- (Short: what the page is, what to do on it, and the one mark that needs explaining.)
    NewPageTitle(p, L["Guild Alliance"], { L["Guild Alliance"],
        L["Allied guilds share their groups and guild chat, as if they were one guild. Every player La Taverne knows is listed here."],
        L["Right-click a player: favorite, personal note, whisper."],
        L["In orange: not yet confirmed as a member of their guild. Their tooltip says why."] })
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
    -- Advanced mode, left of the channel (what it adds is on this page): the Guild relay tab
    -- beside Alliance and each ally's vouching tier in their tooltip.
    local advanced = NewCheckbox(p, L["Advanced mode"], function(self)
        ns.db.advanced = self:GetChecked() and true or false
        UI:Refresh()
    end)
    WithTooltip(advanced, { L["Advanced mode"],
        L["Adds the Guild relay tab beside Alliance: who passes on each guild's chat and OpenMap positions, and how it's going, in detail."],
        L["The relay works the same either way: this only shows it."],
        L["Also adds each allied player's vouching tier to their tooltip on the Alliance tab: 1, seen first-hand; 2, told by someone you vouch for; 3, their claim only."] })

    -- My guild's members with La Taverne: asked once when the page opens.
    p:SetScript("OnShow", function() ns.Presence:AskWho() end)
    -- For the session: the guild shown alone (nil: all; lowercased name), each part folded or not
    -- (Guilds and Players open, Offline folded).
    p.guildFilter = nil
    p.open = { guilds = true, favorites = true, players = true, offline = false }
    p.neverSeen = {} -- [lowercased guild name] = true: nobody of it ever seen (Refresh)

    -- One line: the search box and the guild on the left, the sort on the right.
    local search = NewInput(p, 200, 40)
    search:SetPoint("TOPLEFT", 14, -50)
    SetPlaceholder(search, L["Search a player..."])
    local guildChoice = ns.NewDropdown(p)
    guildChoice:SetWidth(220)
    guildChoice:SetPoint("LEFT", search, "RIGHT", 12, 0)
    -- (saved keys: "name" is the default, saved as nil)
    local SORTS = {
        { "name", L["Name (A to Z)"] }, { "name_za", L["Name (Z to A)"] },
        { "seen", L["Last heard from (newest first)"] }, { "seen_old", L["Last heard from (oldest first)"] },
        { "version", L["Version (oldest first)"] }, { "version_new", L["Version (newest first)"] },
    }
    local sortChoice = ns.NewDropdown(p)
    sortChoice:SetWidth(200)
    sortChoice:SetPoint("TOPRIGHT", -24, -48)
    local sortLabel = NewLabel(p, L["Sort by"])
    sortLabel:SetPoint("RIGHT", sortChoice, "LEFT", -10, 0)
    sortChoice:SetupMenu(function(_, root)
        for _, s in ipairs(SORTS) do
            root:CreateRadio(s[2], function() return (ns.db.allianceSort or "name") == s[1] end, function()
                ns.db.allianceSort = s[1] ~= "name" and s[1] or nil
                wipe(p.order) -- (sorted again at once)
                p:Refresh()
            end)
        end
    end)

    -- The order stays put for SORT_EVERY seconds (whatever the sort): rows don't jump around as
    -- players answer or move up in "last heard from". Players new in the meantime go at the end
    -- until the next sort. Favorites first, always. p.order[part] = { at, rank = { [key] = n } }.
    local SORT_EVERY = 10
    p.order = {}
    local function Sorted(players, part)
        local mode = ns.db.allianceSort or "name"
        local fav = {}
        for _, pl in ipairs(players) do fav[pl.key] = ns.Favorites.Is(pl.name) end
        local cached = p.order[part]
        if not cached or GetTime() - cached.at >= SORT_EVERY then
            table.sort(players, function(a, b)
                if fav[a.key] ~= fav[b.key] then return fav[a.key] end
                -- Each way up and down; what's unknown (never heard, no version) always last.
                if mode == "seen" or mode == "seen_old" then
                    if (a.seen ~= nil) ~= (b.seen ~= nil) then return a.seen ~= nil end
                    if a.seen and a.seen ~= b.seen then
                        if mode == "seen" then return a.seen > b.seen end
                        return a.seen < b.seen
                    end
                elseif mode == "version" or mode == "version_new" then
                    local va, vb = ns.Comm:GetVersion(a.name), ns.Comm:GetVersion(b.name)
                    if va and vb and va ~= vb then
                        if mode == "version" then return ns.CompareVersions(va, vb) < 0 end
                        return ns.CompareVersions(va, vb) > 0
                    end
                    if (va ~= nil) ~= (vb ~= nil) then return va ~= nil end
                end
                if mode == "name_za" then return a.name > b.name end
                return a.name < b.name
            end)
            local rank = {}
            for i, pl in ipairs(players) do rank[pl.key] = i end
            p.order[part] = { at = GetTime(), rank = rank }
            -- (Sorted again once it's due, even with nothing new arriving.)
            C_Timer.After(SORT_EVERY + 0.1, function() if p:IsShown() then p:Refresh() end end)
            return players
        end
        local rank, last = cached.rank, #players + 100000
        table.sort(players, function(a, b)
            if fav[a.key] ~= fav[b.key] then return fav[a.key] end
            local ra, rb = rank[a.key] or last, rank[b.key] or last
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

    -- A guild's relay, in a few words: who it is (me: "you" in green; another guild's not
    -- checked yet: its mark), nobody, or turned off by the officers.
    local RELAY_LABEL = { chat = "Chat relay: %s", map = "Map relay: %s" }
    local function RelayWho(g, job)
        local entry, why = ns.Relay:GetStatus(g.name, job)
        local text
        if entry then
            text = ns.IsMe(entry.name) and ("|cff40ff40" .. L["you"] .. "|r")
                or (entry.name .. (not g.mine and ns.Vouch:Mark(entry.name, g.name) or ""))
        elseif why == "officers" or (g.mine and ns.Alliance:IsInfoKnown() and not ns.Alliance:RelayAllows(job)) then
            text = "|cff808080" .. L["turned off"] .. "|r"
        else
            text = "|cff808080" .. L["nobody"] .. "|r"
        end
        -- The label in gold, the name after it as is: easy to tell apart at a glance.
        local label = L[RELAY_LABEL[job] or "Relay: %s"]:gsub("%%s", "|r%%s")
        return format("|cffffd100" .. label, text), entry
    end

    -- The guilds of the setup, mine first then the setup's order: { name, tag, mine, key }.
    local function Guilds()
        local guilds = {}
        for _, entry in ipairs(ns.Alliance:GetGuilds()) do
            local item = { name = entry.name, tag = entry.tag, mine = ns.Guild:IsMyGuild(entry.name), key = entry.name:lower() }
            if item.mine then table.insert(guilds, 1, item) else guilds[#guilds + 1] = item end
        end
        return guilds
    end

    guildChoice:SetupMenu(function(_, root)
        root:CreateRadio(L["All guilds"], function() return p.guildFilter == nil end, function()
            p.guildFilter = nil
            wipe(p.order)
            p:Refresh()
        end)
        -- (the guilds never seen last, as in the list below)
        local guilds = {}
        for _, g in ipairs(Guilds()) do
            if not p.neverSeen[g.key] then guilds[#guilds + 1] = g end
        end
        for _, g in ipairs(Guilds()) do
            if p.neverSeen[g.key] then guilds[#guilds + 1] = g end
        end
        for _, g in ipairs(guilds) do
            local radio = root:CreateRadio(g.name .. "  |cff8fb8e8[" .. (g.tag or "?") .. "]|r", function() return p.guildFilter == g.key end, function()
                p.guildFilter = g.key
                wipe(p.order)
                p:Refresh()
            end)
            -- A guild nobody of was ever seen (greyed in the list): nothing to show, greyed here too.
            if p.neverSeen[g.key] and p.guildFilter ~= g.key then
                radio:SetEnabled(false)
                radio:SetTooltip(function(tip)
                    tip:SetText(g.name, 1, 0.82, 0)
                    tip:AddLine(L["Nobody of this guild seen yet. Its players show up here once one of them is online."], 1, 1, 1, true)
                end)
            end
        end
    end)
    -- An x in the box while it holds text: clears it (as Escape, the Professions page's way).
    local clear = CreateFrame("Button", nil, search)
    clear:SetSize(14, 14)
    clear:SetPoint("RIGHT", -4, 0)
    clear.icon = clear:CreateTexture(nil, "ARTWORK")
    clear.icon:SetAllPoints()
    clear.icon:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
    clear.icon:SetAlpha(0.6)
    clear:SetScript("OnEnter", function(self) self.icon:SetAlpha(1) end)
    clear:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.6) end)
    clear:Hide()
    search:SetTextInsets(0, 18, 0, 0)
    local function ClearSearch()
        search:SetText("")
        clear:Hide()
        wipe(p.order)
        p:Refresh()
    end
    clear:SetScript("OnClick", ClearSearch)
    search:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then ClearSearch() else self:ClearFocus() end
    end)
    search:SetScript("OnTextChanged", function(self, user)
        clear:SetShown((self:GetText() or "") ~= "")
        if user then wipe(p.order) p:Refresh() end
    end)

    -- A part's title: folds it (for the session).
    local function Head(rows, part, text)
        rows[#rows + 1] = { kind = "head", text = text, open = p.open[part],
            onClick = function() p.open[part] = not p.open[part] p:Refresh() end }
        return p.open[part]
    end

    function p:Refresh()
        local active = ns.Alliance:IsActive()
        local officer = ns.Guild:IsOfficer() and ns.Alliance:IsLoaded()
        setupPage:SetShown(officer)
        status:ClearAllPoints()
        if officer then status:SetPoint("RIGHT", setupPage, "LEFT", -14, 0) else status:SetPoint("TOPRIGHT", -8, -12) end
        for _, w in ipairs({ list, status, search, guildChoice, sortLabel, sortChoice, advanced }) do w:SetShown(active) end
        -- (its label to the right of the box: the box goes left of the label's width)
        advanced:ClearAllPoints()
        advanced:SetPoint("RIGHT", status, "LEFT", -((advanced.Text and advanced.Text:GetStringWidth() or 80) + 24), 0)
        advanced:SetChecked(ns.db.advanced == true)
        sortChoice:GenerateMenu()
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
        local guilds = Guilds()
        -- (a guild no longer in the setup: all again)
        local filterKnown = false
        for _, g in ipairs(guilds) do if g.key == self.guildFilter then filterKnown = true end end
        if not filterKnown then self.guildFilter = nil end

        -- Everyone, then each guild's counts.
        local everyone = Collect()
        local guildOf = {} -- lowercased tag -> lowercased guild name
        for _, g in ipairs(guilds) do if g.tag then guildOf[g.tag:lower()] = g.key end end
        local mineKey = (ns.Guild:GetName() or ""):lower()
        local function GuildKey(pl)
            if pl.mine then return mineKey end
            if pl.guild then return pl.guild:lower() end
            return pl.tag and guildOf[pl.tag:lower()] or nil
        end
        local counts = {}
        for _, pl in ipairs(everyone) do
            local key = GuildKey(pl)
            if key then
                local c = counts[key] or { online = 0, addon = 0, known = 0, seen = 0 }
                counts[key] = c
                c.known = c.known + 1
                if pl.online then
                    c.online = c.online + 1
                    if pl.addon then c.addon = c.addon + 1 end
                end
                if (pl.seen or 0) > c.seen then c.seen = pl.seen end
            end
        end
        wipe(self.neverSeen)
        for _, g in ipairs(guilds) do
            if not g.mine and not (counts[g.key] and counts[g.key].known > 0) then self.neverSeen[g.key] = true end
        end
        guildChoice:GenerateMenu()
        -- Activity per guild: open groups and available players (mine: no tag).
        local activity = {}
        local function Count(tag, field)
            local key = mineKey
            if tag then
                key = guildOf[tag:lower()]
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

        local rows = {}
        -- The Guilds part: one row each; a guild nobody of was ever seen last, greyed.
        if Head(rows, "guilds", format(L["Guilds (%d)"], #guilds)) then
            local seenGuilds, unseen = {}, {}
            for _, g in ipairs(guilds) do
                local c = counts[g.key]
                if g.mine or (c and c.known > 0) then seenGuilds[#seenGuilds + 1] = g else unseen[#unseen + 1] = g end
            end
            for _, g in ipairs(unseen) do seenGuilds[#seenGuilds + 1] = g end
            for _, g in ipairs(seenGuilds) do
                local c = counts[g.key] or { online = 0, addon = 0, known = 0, seen = 0 }
                local act = activity[g.key] or { groups = 0, available = 0 }
                local never = not g.mine and c.known == 0
                local parts = {}
                if act.groups > 0 then
                    parts[#parts + 1] = "|cff20ff20" .. (act.groups == 1 and L["1 group"] or format(L["%d groups"], act.groups)) .. "|r"
                end
                if act.available > 0 then
                    parts[#parts + 1] = "|cff20ff20" .. (act.available == 1 and L["1 available"] or format(L["%d available"], act.available)) .. "|r"
                end
                parts[#parts + 1] = never and L["never seen"] or format(L["%d online"], c.online)
                -- Its relays on the second line, in a few words.
                local relay, whoName = {}, nil
                for _, job in ipairs(ns.Relay:GetJobs()) do
                    local text, entry = RelayWho(g, job)
                    relay[#relay + 1] = text
                    -- Another guild's relay not checked yet (or disputed): a /who of it on its row.
                    if not whoName and entry and not g.mine and not ns.IsMe(entry.name) and ns.Vouch:CanWho()
                        and ns.Vouch:Mark(entry.name, g.name) ~= "" then
                        whoName = entry.name
                    end
                end
                -- Its tooltip: a few things worth knowing, not how the relay works.
                local tip = { g.name .. "  |cff8fb8e8[" .. (g.tag or "?") .. "]|r", spaced = true }
                if never then
                    tip[#tip + 1] = L["Nobody of this guild seen yet. Its players show up here once one of them is online."]
                else
                    tip[#tip + 1] = format(L["%d online now, %d of them with La Taverne."], c.online, c.addon)
                    tip[#tip + 1] = format(L["%d players known."], c.known)
                    if c.online == 0 and c.seen > 0 then tip[#tip + 1] = L["Last heard from:"] .. " " .. Ago(c.seen) end
                    if act.groups + act.available > 0 then
                        tip[#tip + 1] = format(L["Right now: %d open groups, %d available players."], act.groups, act.available)
                    end
                end
                if g.mine then
                    tip[#tip + 1] = ""
                    tip[#tip + 1] = "|cff808080" .. L["Allied players see you with this tag."] .. "|r"
                else
                    tip[#tip + 1] = ""
                    tip[#tip + 1] = "|cff808080" .. L["The relay passes on the guild chat and map positions of their members without La Taverne."] .. "|r"
                end
                rows[#rows + 1] = { kind = "guild", name = g.name, tag = g.tag, mine = g.mine, never = never,
                    side = table.concat(parts, "  ·  "), relay = table.concat(relay, "   ·   "), tooltip = tip, whoName = whoName }
            end
        end

        -- The players: the filters, then the favorites (online then offline, "(3 / 4)": online
        -- of all), then the others online, then offline (folded). While searching: offline
        -- matches too, unfolded.
        local needle = ns.NameKey(strtrim(search:GetText() or "")) or ""
        local online, offline, favOn, favOff, anyFav = {}, {}, {}, {}, false
        for _, pl in ipairs(everyone) do
            local fav = ns.Favorites.Is(pl.name)
            if fav then anyFav = true end
            if (not self.guildFilter or GuildKey(pl) == self.guildFilter)
                and (needle == "" or pl.key:find(needle, 1, true)) then
                if fav then
                    if pl.online then favOn[#favOn + 1] = pl else favOff[#favOff + 1] = pl end
                elseif pl.online then
                    online[#online + 1] = pl
                else
                    offline[#offline + 1] = pl
                end
            end
        end
        if anyFav and Head(rows, "favorites", format(L["Favorites (%d / %d)"], #favOn, #favOn + #favOff)) then
            if #favOn + #favOff == 0 then rows[#rows + 1] = { kind = "note", text = L["No player matches."] } end
            for _, pl in ipairs(Sorted(favOn, "favOn")) do rows[#rows + 1] = { kind = "player", player = pl } end
            for _, pl in ipairs(Sorted(favOff, "favOff")) do rows[#rows + 1] = { kind = "player", player = pl } end
        end
        if Head(rows, "players", format(L["Players (%d)"], #online)) then
            if #online == 0 then
                rows[#rows + 1] = { kind = "note", text = (needle ~= "" or self.guildFilter) and L["No player matches."]
                    or L["Nobody online right now."] }
            end
            for _, pl in ipairs(Sorted(online, "online")) do rows[#rows + 1] = { kind = "player", player = pl } end
        end
        if #offline > 0 then
            local searching = needle ~= ""
            local open = Head(rows, "offline", format(L["Offline (%d)"], #offline))
            if searching and not open then
                -- (searching: shown anyway; its fold stays as it was for after)
                rows[#rows].open = true
                open = true
            end
            if open then
                for _, pl in ipairs(Sorted(offline, "offline")) do rows[#rows + 1] = { kind = "player", player = pl } end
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

-- Options: one column of sections (Modules, General, Minimap, then each feature's own, registered
-- with ns.RegisterOptions in its file, then Guild relay), labels on the left and their control at
-- CONTROL_X; the error report and the version on the bottom line.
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
    -- The wheel: two rows a tick (the template's half a page jumped past whole sections).
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local to = math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 2 * OPTION_ROW))
        if bar then bar:SetValue(to) else self:SetVerticalScroll(to) end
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

    -- Modules: each feature on or off (Core.lua, ns.FEATURES), applied at the next reload (a
    -- module that's off answers nobody: Lua can't unload it live). The button shows once one
    -- differs from what's running.
    Section(L["Modules"])
    p.modChecks = {}
    -- (by name, in the player's language: the modules' sections below follow the same order)
    local byName = {}
    for _, key in ipairs(ns.FEATURES) do byName[#byName + 1] = key end
    local function ModName(key) return L[ns.FEATURE_INFO[key].name] or key end
    table.sort(byName, function(a, b) return ModName(a) < ModName(b) end)
    -- A box per module, three to a row, all the same size: the checkbox with its name, then its
    -- line, three lines at most (cut with "..."; the tooltip has it whole). Their width follows the
    -- page's.
    local MOD_COLS, MOD_H, MOD_GAP = 3, 78, 8
    local boxes = {}
    local top = y
    for i, key in ipairs(byName) do
        local info = ns.FEATURE_INFO[key]
        local box = CreateFrame("Frame", nil, c, "BackdropTemplate")
        BoxBackdrop(box, { 0, 0, 0, 0.35 }, { 0.45, 0.45, 0.45, 1 })
        box:SetHeight(MOD_H)
        box.col, box.row = (i - 1) % MOD_COLS, math.floor((i - 1) / MOD_COLS)
        boxes[#boxes + 1] = box
        local tip = { L[info.name], L[info.text] }
        local cb = NewCheckbox(box, L[info.name], function(self)
            ns.SetFeature(key, self:GetChecked())
            p:Refresh()
        end)
        cb:SetPoint("TOPLEFT", 6, -5)
        cb.key = key
        -- One tooltip for the whole box, the checkbox included: it doesn't move or blink between
        -- them (leaving one for the other inside the box keeps it).
        box:EnableMouse(true)
        local function Show() if not (GameTooltip:IsShown() and GameTooltip:GetOwner() == box) then ShowTooltip(box, tip) end end
        local function Hide() if not box:IsMouseOver() then GameTooltip:Hide() end end
        for _, w in ipairs({ box, cb }) do
            w:SetScript("OnEnter", Show)
            w:SetScript("OnLeave", Hide)
        end
        -- (another addon's module: "from MyAddon" after its line)
        local text = NewLabel(box, L[info.text] .. (info.addon and ("  |cff8fb8e8" .. format(L["from %s"], info.addon) .. "|r") or ""),
            "GameFontDisableSmall")
        text:SetPoint("TOPLEFT", 12, -33)
        text:SetPoint("RIGHT", -10, 0)
        text:SetHeight(38)
        text:SetJustifyH("LEFT")
        text:SetJustifyV("TOP")
        text:SetWordWrap(true)
        if text.SetMaxLines then text:SetMaxLines(3) end
        p.modChecks[#p.modChecks + 1] = cb
    end
    local function PlaceModules(width)
        local w = math.floor(((width or 0) - 24 - (MOD_COLS - 1) * MOD_GAP) / MOD_COLS)
        if w < 100 then w = 200 end
        for _, box in ipairs(boxes) do
            box:ClearAllPoints()
            box:SetWidth(w)
            box:SetPoint("TOPLEFT", 12 + box.col * (w + MOD_GAP), top - box.row * (MOD_H + MOD_GAP))
        end
    end
    PlaceModules(c:GetWidth())
    c:HookScript("OnSizeChanged", function(_, width) PlaceModules(width) end)
    y = top - math.ceil(#boxes / MOD_COLS) * (MOD_H + MOD_GAP) - 4
    local reloadY = Row()
    p.reload = NewButton(c, L["Reload now"], 140)
    -- (as wide as its text, with room on both sides: "Recharger maintenant" filled 140)
    p.reload:SetWidth(math.max(140, (p.reload:GetFontString():GetStringWidth() or 0) + 40))
    p.reload:SetPoint("TOPLEFT", 16, reloadY + 2)
    p.reload:SetScript("OnClick", function() ReloadUI() end)
    p.reloadNote = NewLabel(c, "", "GameFontNormalSmall")
    p.reloadNote:SetPoint("LEFT", p.reload, "RIGHT", 10, 0)
    EndSection()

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
    WithTooltip(lynxCheck, { L["Show the lynx at the top of the window"],
        L["A little lynx lives in the band at the top of the window: it sits, looks at you, licks a paw, and wanders now and then."],
        L["Just for fun: it changes nothing else."] })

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
            L["Dungeons: that name too when you hover one (lists, group titles, players)."],
            L["Recipes: found by that name too in Professions, shown in gray."],
            L["Handy with players who use the game in another language."] })
        cb.key = lang.key
        langChecks[#langChecks + 1] = cb
    end
    -- After an update with something big: its headlines in a small window (WhatsNew.lua).
    rowY = Row()
    p.whatsNew = NewCheckbox(c, L["Show what's new after an update"], function(self)
        ns.db.whatsNew = self:GetChecked() and true or false
    end)
    p.whatsNew:SetPoint("TOPLEFT", 12, rowY + 2)
    WithTooltip(p.whatsNew, { L["Show what's new after an update"],
        L["A small window with the headlines, the first time you log in after an update that brings something big. Not for fixes. The What's new button at the top shows it again."] })
    -- The guild relay (Relay.lua): may I pass on my guild's chat and positions for the members
    -- without La Taverne? Turning it off asks first (how many others can still relay). My state
    -- on the right. (Its widgets in one table: fewer locals here.)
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
        L["Your guildmates who don't run La Taverne can't share anything with the allied guilds themselves. One La Taverne player of the guild does it for them: the relay, picked on its own among those who help (in a city first, never in a dungeon or raid)."],
        L["For example their guild chat lines (Shared guild chat) and their OpenMap positions (Map), for the allied guilds' La Taverne players. Nothing is written in the real guild chat."],
        L["A few small messages a minute, on their own channel."],
        L["Ready: you take over when your guild needs a relay."],
        L["In a city first, then in the world, then those who fought recently."],
        L["Paused: in a dungeon or raid, or something else stops it (the reason in brackets)."] })
    -- Right after the checkbox's label: "Help relay for my guild: Ready (world)".
    local helpLabel = relayUI.help.Text or relayUI.help.text
    relayUI.state = NewLabel(c, "", "GameFontHighlight")
    relayUI.state:SetPoint("LEFT", helpLabel, "RIGHT", 0, 0)
    relayUI.off = NewLabel(c, format(L[": %s"], "|cff808080" .. L["Only with a Guild Alliance."] .. "|r"), "GameFontHighlight")
    relayUI.off:SetPoint("LEFT", helpLabel, "RIGHT", 0, 0)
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
    -- The game's add-on drawer by the minimap (only when the game has one: its row stays, empty).
    rowY = Row()
    local drawer = NewCheckbox(c, L["Show in the add-on drawer"], function(self)
        ns.Minimap:SetInDrawer(self:GetChecked())
    end)
    drawer:SetPoint("TOPLEFT", 12, rowY + 2)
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

    -- Each feature's section (ns.RegisterOptions, in its own file), while its feature is on.
    local refreshers = {}
    local kit = { c = c, CONTROL_X = CONTROL_X, WithTooltip = WithTooltip, NewInfoIcon = NewInfoIcon }
    function kit.Section(text, info)
        -- A module's first header says it's a module: "Module: Map".
        if kit.moduleTitle then
            text = format(L["Module: %s"], text)
            kit.moduleTitle = nil
        end
        local header = Section(text)
        if info then
            header.info = NewInfoIcon(c, info)
            header.info:SetPoint("LEFT", header, "RIGHT", 6, 0)
        end
        return header
    end
    kit.Row = Row
    function kit.Shift(dy) y = y + dy end
    function kit.Label(text, font) return NewLabel(c, text, font) end
    function kit.OnRefresh(fn) refreshers[#refreshers + 1] = fn end
    -- A checkbox (on a row of its own unless rowY is given; x: from the left). set(on).
    function kit.Check(text, tooltip, get, set, rowY, x)
        rowY = rowY or Row()
        local cb = NewCheckbox(c, text, function(self) set(self:GetChecked() and true or false) end)
        cb:SetPoint("TOPLEFT", x or 12, rowY + 2)
        if tooltip then WithTooltip(cb, tooltip) end
        if get then kit.OnRefresh(function() cb:SetChecked(get() and true or false) end) end
        return cb, rowY
    end
    function kit.Choice(rowY, width, choices, get, set, tooltip)
        local dd = NewChoice(c, width, choices, get, set, tooltip)
        dd:SetPoint("TOPLEFT", CONTROL_X, rowY + 2)
        kit.OnRefresh(function() if dd.GenerateMenu then dd:GenerateMenu() end end)
        return dd
    end
    function kit.BindBox(label, binding)
        local box = NewBindBox(Row(label), binding, label)
        kit.OnRefresh(function() box:Update() end)
        return box
    end
    -- In the Modules list's order (by name).
    local rank = {}
    for i, key in ipairs(byName) do rank[key] = i end
    local specs = ns.ActiveParts(ns.optionSections)
    table.sort(specs, function(a, b)
        local ra, rb = rank[a.feature] or 999, rank[b.feature] or 999
        if ra ~= rb then return ra < rb end
        return (a.order or 0) < (b.order or 0)
    end)
    local lastFeature
    for _, spec in ipairs(specs) do
        kit.moduleTitle = spec.feature ~= lastFeature or nil
        lastFeature = spec.feature
        spec.build(kit)
        kit.moduleTitle = nil
        EndSection()
    end
    c:SetHeight(-y + 8)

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
        local pending = false
        for _, cb in ipairs(self.modChecks) do
            cb:SetChecked(ns.FeatureSaved(cb.key))
            if ns.FeatureSaved(cb.key) ~= ns.FeatureOn(cb.key) then pending = true end
        end
        self.reload:SetEnabled(pending)
        self.reloadNote:SetText(pending and L["A module was turned on or off: it changes after a reload."] or "")
        bind:Update()
        for _, dd in ipairs({ scale, chatWindow }) do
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
        self.whatsNew:SetChecked(ns.db.whatsNew ~= false)
        for _, cb in ipairs(langChecks) do cb:SetChecked((ns.db.dungeonLanguages or {})[cb.key] == true) end
        for _, fn in ipairs(refreshers) do fn() end
        local active = ns.Alliance:IsActive()
        relayUI.off:SetShown(not active)
        relayUI.state:SetShown(active)
        relayUI.help:SetChecked(ns.db.relay.help ~= false)
        relayUI.help:SetEnabled(active and (not ns.FeatureOn("chat") or ns.AllyChat.Enabled()))
        relayUI.state:SetText(active and format(L[": %s"], ns.Relay:MyStateShort()) or "")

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
    -- (the group finder's files: GroupsKit.lua, GroupsPage.lua, AvailabilityPage.lua)
    CROWN = CROWN, LeaderClass = LeaderClass, LevelLine = LevelLine, MyClass = MyClass, NameText = NameText,
    NewSectionHeader = NewSectionHeader, OpenAvailability = OpenAvailability, PlaceAfterLabel = PlaceAfterLabel, RoleText = RoleText, SECTION_FONT = SECTION_FONT,
    ScrollToStart = ScrollToStart, ShowSection = ShowSection, Whisper = Whisper,
}

-- Window --------------------------------------------------------------------------------
-- Navigation:
-- - side tabs (right edge, like the spellbook / group finder): the sections;
-- - inside a section, its other pages open from a button on the page (Settings, Setup,
--   Create a group), with Back to return.
-- Sections and pages a player can't use are hidden, not greyed out.

-- The side tabs come from ns.RegisterTab (Core.lua): the core's here, the others in their own
-- files (GroupsPage, AvailabilityPage, ZonePage, ProfessionsPage, RelayPage, Invites, RecruitPage). Only
-- those whose feature is on (Sections, read when the window is first built).

-- The group finder (the Groups and Availability tabs move to their own files with plan 20 step 1.4).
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
            -- Group finder: back on My group while in one (not a look around from before), the
            -- list otherwise; never a form left open (I'm available, zone call).
            if page == "browse" or page == "mygroup" or page == "planned" or page == "players" or page == "zone"
                or page == "lookingfor" then
                page = GroupsHome()
            end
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
    -- (the call form, or the Group finder: the calls in my zone on top)
    self:ShowPage(form and "zone" or "browse")
end

-- The window open but under the world map (opened before the map, not raised over it): not
-- seen, so the map's button and the key bring it up instead of closing it.
function UI:IsUnderMap()
    return frame ~= nil and WorldMapFrame ~= nil and WorldMapFrame:IsShown() and not frame.normalStrata
end

-- The Group finder is the page shown (the map's call button closes it then).
function UI:IsZoneListShown()
    return frame ~= nil and frame:IsShown() and currentPage == "browse" and not self:IsUnderMap()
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
    ns.Groups:OnChange(function() UI:Refresh() end)
    ns.Schedule:OnChange(function() UI:Refresh() end)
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
