local ADDON, ns = ...
ns.PerfMark("PlayerTip")

-- One tooltip for a player, wherever La Taverne shows one (the Group finder's rows, a group's
-- leader, My group, zone calls, the Alliance page...): the same first lines everywhere, then what
-- the modules add (ns.RegisterPlayerLines, Core.lua), then the place's own lines. In blocks, an
-- empty line between them (lines.spaced: ShowTooltip adds none of its own):
--   who: name, level and class, guild; what the row is for (info.entry: a group, what they're
--   available for, a zone call); La Taverne: version, checked or not, last heard, the modules'
--   lines; the place's own lines (PlayerTip.Block); the right-click hint (PlayerTip.Hint).
--   1. name in class colour, allied guild's tag (and the crown for a group's leader);
--   2. level and class, AFK, offline;
--   3. the guild: mine in green with the rank, an allied one in blue;
--   4. La Taverne version (orange when older than mine), or "doesn't have the addon" (an online
--      guildmate never heard from);
--   5. an allied player: checked or not (Vouch);
--   6. last heard from, when the place gives it (info.seen).
-- Only what's known here (Guild roster, Presence, Vouch, versions): nothing is asked or sent.

local L = ns.L

local PlayerTip = {}
ns.PlayerTip = PlayerTip

-- info (all optional, what the place knows better): class, level, tag, guild, crown, afk,
-- offline, seen; noState: no checked-or-not line; stateLines: the place's own lines for it (the
-- Alliance page); entry: a block of lines (its own empty lines inside, entry.nowrap[i]) between
-- who they are and La Taverne's part. Returns the lines, the first one the title (as UIKit's
-- ShowTooltip takes them).
function PlayerTip.Lines(name, info)
    info = info or {}
    local K = ns.UIKit
    local key = ns.NameKey(name)
    local member = ns.Guild:GetMember(name)
    local heard = ns.Presence:Get(name)
    local looks = not member and ns.Vouch:Looks(name) or nil
    local class = info.class or (member and member.class) or (heard and heard.class) or (looks and looks.class)
    local level = tonumber(info.level) or (member and member.level) or (heard and heard.level) or (looks and looks.level)
    local guild = not member and (info.guild or (looks and looks.guild) or ns.Vouch:GetGuild(name)) or nil
    local tag = info.tag or (guild and ns.Alliance:GetTag(guild)) or nil
    local lines = { K.NameText(name, class, tag) .. (info.crown and (" " .. K.CROWN) or ""), spaced = true }

    local second = {}
    if level and level > 0 then second[#second + 1] = format(L["Level %d"], level) end
    local className = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
    if className then second[#second + 1] = className end
    local text = table.concat(second, " ")
    if info.afk then text = text .. "  |cffff9900" .. L["(AFK)"] .. "|r" end
    if info.offline then text = text .. "  |cff808080" .. L["offline"] .. "|r" end
    if text ~= "" then lines[#lines + 1] = "|cffffffff" .. text .. "|r" end
    if guild then
        lines[#lines + 1] = "|cff8fb8e8" .. guild .. "|r"
    elseif member then
        local mine = ns.Guild:GetName()
        if mine then
            lines[#lines + 1] = "|cff40ff40" .. mine .. "|r"
                .. (member.rank and member.rank ~= "" and ("  |cff808080" .. member.rank .. "|r") or "")
        end
    end

    local tav = {}
    local ver = ns.IsMe(name) and ns.version or ns.Comm:GetVersion(name)
    if ver and ver ~= "?" then
        -- (green: the latest known; grey: older)
        tav[#tav + 1] = (ns.Comm:IsLatest(ver) and "|cff40ff40" or "|cff808080") .. "La Taverne v" .. ver .. "|r"
    elseif heard or (looks and looks.seen) then
        tav[#tav + 1] = "|cff808080La Taverne, " .. L["version not heard yet"] .. "|r" -- (a hello remembered, nothing from them this session yet)
    elseif member and member.online then
        tav[#tav + 1] = "|cff808080" .. L["Doesn't have the La Taverne addon"] .. "|r"
    end
    if info.stateLines then
        for _, line in ipairs(info.stateLines) do tav[#tav + 1] = line end
    elseif guild and not info.noState then
        local state = ns.Vouch:Describe(name)
        if state and state ~= "" then tav[#tav + 1] = state end -- (empty: it would leave a gap)
    end
    if info.seen then tav[#tav + 1] = "|cff808080" .. L["Last heard from:"] .. " " .. K.Ago(info.seen) .. "|r" end

    for _, spec in ipairs(ns.ActiveParts(ns.playerLines)) do spec.lines(name, key, tav, info) end
    PlayerTip.Block(lines, info.entry)
    PlayerTip.Block(lines, tav)
    -- My own note on them (Notes, below), a part of its own.
    local note = ns.Notes and ns.Notes.Line(name)
    if note then PlayerTip.Block(lines, { note }) end
    return lines
end

-- A line with colour codes only (a state with no text): shows as one more empty line, left out.
local function Blank(line)
    return line ~= "" and (line:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) == ""
end

-- A block of a place's own lines after the others, an empty line before it (none when empty).
function PlayerTip.Block(lines, block)
    local any = false
    for _, line in ipairs(block or {}) do
        if line ~= "" and not Blank(line) then any = true break end
    end
    if any then
        lines[#lines + 1] = ""
        for i, line in ipairs(block) do
            if not Blank(line) then
                lines[#lines + 1] = line
                -- (block.nowrap[i]: on one line, never cut in two)
                if block.nowrap and block.nowrap[i] then
                    lines.nowrap = lines.nowrap or {}
                    lines.nowrap[#lines] = true
                end
            end
        end
    end
    return lines
end

-- The right-click hint, last, after an empty line.
function PlayerTip.Hint(lines, text)
    lines[#lines + 1] = ""
    lines[#lines + 1] = "|cff808080" .. text .. "|r"
    return lines
end

-- The tooltip on owner: the lines above, then extra (a list of lines, or a function giving one,
-- read when shown).
function PlayerTip.Show(owner, name, info, extra)
    local lines = PlayerTip.Lines(name, info)
    if type(extra) == "function" then extra = extra() end
    PlayerTip.Block(lines, extra)
    if not ns.IsMe(name) then PlayerTip.Hint(lines, L["Right-click: favorite, note, whisper."]) end
    ns.UIKit.ShowTooltip(owner, lines)
end

-- A whole row as one hover area (the Group finder): frame:EnableMouse, its tooltip, and the
-- right-click menu of its player. Buttons on it keep their own (they're above it). Set
-- frame.tipLines (lines, or a function giving them, read when shown) and frame.tipName (the
-- player of the right-click menu, nil for none).
function PlayerTip.Row(frame)
    frame:EnableMouse(true)
    frame:SetScript("OnEnter", function(self)
        local lines = self.tipLines
        if type(lines) == "function" then lines = lines() end
        if lines then ns.UIKit.ShowTooltip(self, lines) end
    end)
    frame:SetScript("OnLeave", GameTooltip_Hide)
    frame:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" and self.tipName and not ns.IsMe(self.tipName) then
            local name, info = self.tipName, self.tipInfo
            PlayerTip.MenuSoon(self, name, info)
        end
    end)
end

-- A player's name in a list, as everywhere: class icon and colour, an allied guild's tag, my star
-- and note. Nothing known of them: the plain name. tag: when the place knows it.
function PlayerTip.Text(name, tag)
    local member = ns.Guild:GetMember(name)
    local heard, looks = ns.Presence:Get(name), not member and ns.Vouch:Looks(name) or nil
    local class = (member and member.class) or (heard and heard.class) or (looks and looks.class) or nil
    local guild = not member and ((looks and looks.guild) or ns.Vouch:GetGuild(name)) or nil
    tag = not member and (tag or (guild and ns.Alliance:GetTag(guild))) or nil
    return strtrim(ns.UIKit.NameText(name, class, tag)) .. (ns.IsMe(name) and "" or PlayerTip.Marks(name))
end

-- Whose row it is now (a frame made with PlayerTip.Row): the usual tooltip and right-click menu.
-- about(): the row's own line in the tooltip, or a list of them, each kept on one line.
function PlayerTip.SetRow(frame, name, tag, about, offline)
    local info = { tag = tag, offline = offline or nil }
    frame.tipName, frame.tipInfo = name, info
    frame.tipLines = function()
        local entry = about()
        if type(entry) ~= "table" then entry = { entry } end
        entry.nowrap = {}
        for i = 1, #entry do entry.nowrap[i] = true end
        info.entry = entry
        local tip = PlayerTip.Lines(name, info)
        if not ns.IsMe(name) then PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
        return tip
    end
end

-- The right-click menu, on the press (the lists are redrawn every few seconds: a redraw between
-- the press and the release lost the release, and the menu didn't open), a frame later (the
-- menu closes on any press elsewhere: not on this one).
function PlayerTip.MenuSoon(owner, name, info)
    GameTooltip:Hide()
    C_Timer.After(0, function()
        if owner:IsVisible() then PlayerTip.Menu(owner, name, info) end
    end)
end

-- Only the modules' lines, added to a tooltip that has its own look (the map's dots).
function PlayerTip.AddModuleLines(tooltip, name)
    local lines = {}
    for _, spec in ipairs(ns.ActiveParts(ns.playerLines)) do spec.lines(name, ns.NameKey(name), lines, {}) end
    local note = ns.Notes and ns.Notes.Line(name)
    if note then lines[#lines + 1] = note end
    for _, line in ipairs(lines) do tooltip:AddLine(line, 1, 1, 1, true) end
end

-- A mouse area over a label (a player's name in a row), as wide as its text: hit:Set(name, info,
-- extra) after the label's text is set; hit:Set(nil) for no tooltip. under: a second label (the
-- line under the name), covered too while it has text: one tooltip for both.
function PlayerTip.Hit(parent, label, under)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetPoint("TOPLEFT", label, "TOPLEFT", -2, 2)
    hit:SetPoint("BOTTOMLEFT", label, "BOTTOMLEFT", -2, -2)
    hit:SetWidth(40)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if self.name then PlayerTip.Show(self, self.name, self.info, self.extra) end
    end)
    hit:SetScript("OnLeave", GameTooltip_Hide)
    hit:SetScript("OnMouseDown", function(self, button)
        if button == "RightButton" and self.name then PlayerTip.MenuSoon(self, self.name, self.info) end
    end)
    function hit:Set(name, info, extra)
        self.name, self.info, self.extra = name, info, extra
        local function Width(l)
            local width, room = l:GetStringWidth() or 0, l:GetWidth() or 0
            if room > 0 and width > room then width = room end
            return width
        end
        local width = Width(label)
        local lower = under and under:IsShown() and (under:GetText() or "") ~= "" and under or nil
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", label, "TOPLEFT", -2, 2)
        self:SetPoint("BOTTOMLEFT", lower or label, "BOTTOMLEFT", -2, -2)
        if lower then width = math.max(width, Width(lower)) end
        self:SetWidth(math.max(20, width + 4))
        self:SetShown(name ~= nil)
    end
    return hit
end

-- Where a player is, to show after their name: the zone they share on the map (AllyMap.lua), else,
-- for a guildmate, the one the guild roster shows. Nil when neither says.
function PlayerTip.ZoneOf(name)
    local zone = ns.AllyMap and ns.AllyMap.ZoneOf and ns.AllyMap:ZoneOf(name)
    if not zone then
        local member = ns.Guild:GetMember(name)
        zone = member and member.zone
    end
    return type(zone) == "string" and zone ~= "" and (zone:gsub("|", "||")) or nil
end

-- Favorites ----------------------------------------------------------------------------------
-- Players I keep an eye on (asked 2026-12-19): a star after their name, their own sections in
-- the Group finder (online, and offline from what was last seen of them). Saved for the account,
-- never sent: nobody knows they're someone's favorite.
-- ns.db.favorites = { [name key] = { name, class, level, tag, seen } }

local Favorites = {}
ns.Favorites = Favorites

-- Where the favorites and notes are: saved, or demo mode's made-up ones (Demo.lua), kept for the
-- session only.
local function Marks() return ns.demoMarks or ns.db end

local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"

function Favorites.Star(size)
    size = size or 14
    return "|T" .. STAR .. ":" .. size .. ":" .. size .. "|t"
end

function Favorites.Is(name)
    local key = name and ns.NameKey(name)
    return key ~= nil and Marks().favorites ~= nil and Marks().favorites[key] ~= nil
end

-- What's known of them now, kept for when they're offline.
local function Info(name, info)
    info = info or {}
    local member = ns.Guild:GetMember(name)
    local heard = ns.Presence:Get(name)
    local looks = not member and ns.Vouch:Looks(name) or nil
    local guild = not member and (info.guild or (looks and looks.guild)) or nil
    return {
        name = name,
        class = info.class or (member and member.class) or (heard and heard.class) or (looks and looks.class),
        level = tonumber(info.level) or (member and member.level) or (heard and heard.level) or (looks and looks.level),
        tag = info.tag or (guild and ns.Alliance:GetTag(guild)) or nil,
    }
end

function Favorites.Set(name, on, info)
    local key = name and ns.NameKey(name)
    if not key then return end
    Marks().favorites = Marks().favorites or {}
    if on then
        local rec = Info(name, info)
        rec.seen = GetServerTime()
        Marks().favorites[key] = rec
        ns.Print(format(L["%s is in your favorites."], name))
    else
        Marks().favorites[key] = nil
        if not next(Marks().favorites) then Marks().favorites = nil end
    end
    if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
end

-- A favorite seen online now (the Group finder's lists): its saved look kept up to date.
function Favorites.Seen(name, class, level, tag)
    local key = name and ns.NameKey(name)
    local rec = key and Marks().favorites and Marks().favorites[key]
    if not rec then return end
    rec.name = name
    rec.class, rec.level, rec.tag = class or rec.class, tonumber(level) or rec.level, tag or rec.tag
    rec.seen = GetServerTime()
end

-- Every favorite: { name, class, level, tag, seen }, by name.
function Favorites.All()
    local out = {}
    for _, rec in pairs(Marks().favorites or {}) do out[#out + 1] = rec end
    table.sort(out, function(a, b) return (a.name or "") < (b.name or "") end)
    return out
end

-- Its line in a right-click menu.
function Favorites.MenuButton(root, name, info)
    if ns.IsMe(name) then return end
    if Favorites.Is(name) then
        root:CreateButton(Favorites.Star(12) .. " " .. L["Remove from favorites"], function() Favorites.Set(name, false) end)
    else
        root:CreateButton(Favorites.Star(12) .. " " .. L["Add to favorites"], function() Favorites.Set(name, true, info) end)
    end
end

-- A player's right-click menu (the name's hover area): favorite, note, whisper.
function PlayerTip.Menu(owner, name, info)
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle(name)
        Favorites.MenuButton(root, name, info)
        ns.Notes.MenuButton(root, name)
        if not ns.IsMe(name) then root:CreateButton(L["Whisper"], function() ns.UIKit.Whisper(name) end) end
        -- (their zone call: into their party, CallJoin.lua)
        local call = ns.FeatureOn("groupfinder") and ns.Calls:Of(ns.NameKey(name))
        local text, can, why = ns.CallJoin:State(call or nil)
        if text then
            local item = root:CreateButton(can and L["Ask to join them"] or text, function() ns.CallJoin:Ask(call) end)
            item:SetEnabled(can)
            item:SetTooltip(function(tip) tip:AddLine(why, 1, 1, 1, true) end)
        end
    end)
end

-- The star line in every player's tooltip.
ns.RegisterPlayerLines({ order = 1, lines = function(name, _, lines)
    if Favorites.Is(name) then lines[#lines + 1] = Favorites.Star(12) .. " |cffffd100" .. L["Favorite"] .. "|r" end
end })

-- Personal notes -----------------------------------------------------------------------------
-- My own note on a player (asked 2026-12-20): written from their right-click menu, shown in
-- their tooltip everywhere (PlayerTip.Lines, the map's dots) and as a small bubble after their
-- name in the lists. Saved for the account (ns.db.notes = { [name key] = { name, text, t } }),
-- never sent, and kept whatever else is forgotten (a player not seen for months who comes back).

local Notes = {}
ns.Notes = Notes

local NOTE_ICON = "Interface\\GossipFrame\\GossipGossipIcon"
local NOTE_MAX = 500

function Notes.Icon(size)
    size = size or 13
    return "|T" .. NOTE_ICON .. ":" .. size .. ":" .. size .. "|t"
end

function Notes.Get(name)
    local key = name and ns.NameKey(name)
    local rec = key and Marks().notes and Marks().notes[key]
    return rec and rec.text or nil
end

function Notes.Set(name, text)
    local key = name and ns.NameKey(name)
    if not key then return end
    text = strtrim(text or "")
    if text == "" then
        if Marks().notes then Marks().notes[key] = nil end
        if Marks().notes and not next(Marks().notes) then Marks().notes = nil end
    else
        Marks().notes = Marks().notes or {}
        Marks().notes[key] = { name = name, text = ns.CutLetters(text, NOTE_MAX), t = GetServerTime() }
    end
    if ns.UI and ns.UI.Refresh then ns.UI:Refresh() end
end

-- Its line in a tooltip: "Your note: ..." (nil without one).
function Notes.Line(name)
    local text = Notes.Get(name)
    if not text then return nil end
    return Notes.Icon(12) .. " |cffffd100" .. L["Your note:"] .. "|r |cffe6e6e6" .. text .. "|r"
end

-- After a name in a list: the favorite's star, then the note's bubble (each with a space before).
function PlayerTip.Marks(name, size)
    size = size or 13
    return (Favorites.Is(name) and (" " .. Favorites.Star(size)) or "")
        .. (Notes.Get(name) and (" " .. Notes.Icon(size)) or "")
end

-- The note window: one, for whoever's note is open.
local noteFrame
local function NoteFrame()
    if noteFrame then return noteFrame end
    local f = CreateFrame("Frame", "LaTaverneNoteDialog", UIParent, "ButtonFrameTemplate")
    f:SetSize(440, 280)
    f:SetPoint("TOP", 0, -135)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end
    tinsert(UISpecialFrames, f:GetName())
    if ns.EscapeFirst then ns.EscapeFirst(f) end
    local inner = f.Inset or f

    f.hint = inner:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.hint:SetPoint("TOPLEFT", 12, -10)
    f.hint:SetPoint("RIGHT", -12, 0)
    f.hint:SetJustifyH("LEFT")
    f.hint:SetText(L["Only you see this note: it's kept on this computer for all your characters, never sent, and stays even if this player isn't seen for a long time."])

    local holder = CreateFrame("Frame", nil, inner, "BackdropTemplate")
    holder:SetPoint("TOPLEFT", f.hint, "BOTTOMLEFT", -2, -10)
    holder:SetPoint("BOTTOMRIGHT", -10, 44)
    if holder.SetBackdrop then
        holder:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        holder:SetBackdropColor(0, 0, 0, 0.5)
        holder:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
    end
    local scroll = CreateFrame("ScrollFrame", nil, holder, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 6, -6)
    scroll:SetPoint("BOTTOMRIGHT", -26, 6)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetFontObject(ChatFontNormal)
    edit:SetWidth(370)
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(NOTE_MAX)
    edit:SetScript("OnEscapePressed", function() f:Hide() end)
    scroll:SetScrollChild(edit)
    holder:EnableMouse(true)
    holder:SetScript("OnMouseDown", function() edit:SetFocus() end)
    f:HookScript("OnHide", function() edit:ClearFocus() end)
    f.edit = edit

    local function Button(text, width)
        local b = CreateFrame("Button", nil, inner, "UIPanelButtonTemplate")
        b:SetSize(width, 24)
        b:SetText(text)
        return b
    end
    f.save = Button(L["Save"], 110)
    f.save:SetPoint("BOTTOMRIGHT", -10, 12)
    f.save:SetScript("OnClick", function()
        Notes.Set(f.name, edit:GetText())
        f:Hide()
    end)
    f.cancel = Button(L["Cancel"], 110)
    f.cancel:SetPoint("RIGHT", f.save, "LEFT", -6, 0)
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.delete = Button(L["Delete the note"], 140)
    f.delete:SetPoint("BOTTOMLEFT", 10, 12)
    f.delete:SetScript("OnClick", function()
        Notes.Set(f.name, nil)
        f:Hide()
    end)
    noteFrame = f
    return f
end

function Notes.Edit(name)
    if not name then return end
    local f = NoteFrame()
    f.name = name
    if f.SetTitle then f:SetTitle(format(L["Note: %s"], name)) end
    f.edit:SetText(Notes.Get(name) or "")
    f.delete:SetShown(Notes.Get(name) ~= nil)
    f:Show()
    f.edit:SetFocus()
    f.edit:SetCursorPosition(#(f.edit:GetText() or ""))
end

-- Its line in a right-click menu: Add a note, or Edit the note.
function Notes.MenuButton(root, name)
    if ns.IsMe(name) then return end
    root:CreateButton(Notes.Icon(12) .. " " .. (Notes.Get(name) and L["Edit the note"] or L["Add a note"]),
        function() Notes.Edit(name) end)
end
