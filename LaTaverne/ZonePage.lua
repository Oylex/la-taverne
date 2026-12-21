-- Zone calls in the window (Calls.lua): my call's form (the "zone" page, opened from the Group
-- finder's "Looking for..." button, the key binding and /taverne call), and the rows the Group
-- finder lists calls with (ZonePage.InitRow, ZonePage.RowHeight).
-- Inside a dungeon, a raid or a battleground the form says calls are for outside.
local ADDON, ns = ...
ns.PerfMark("ZonePage")
local L = ns.L

local ZonePage = {}
ns.ZonePage = ZonePage

local panel

local function Kit() return ns.UIKit end

-- A call's row: { name, key, class, level, tag, call, mine, where (its zone, for calls elsewhere) }.
-- A row with a call has a second line (the call, how long ago, its note).
-- (a call: as a group's row, the player then the call under it, with the same room)
local function RowHeight(p)
    if not (p and p.call) then return 26 end
    local G = ns.GroupKit
    return 50 + ((G and G.NoteLine(p.call.note)) and G.LISTING_LINE or 0)
end
ZonePage.RowHeight = RowHeight

local function InitRow(row, p)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.name = K.NewLabel(row, "")
        row.button = K.NewButton(row, L["Whisper"], 86)
        row.button:SetPoint("RIGHT", -4, 0)
        row.button:SetScript("OnClick", function(self)
            local who = self:GetParent().person
            if not who then return end
            -- (mine: its form, to change or cancel it)
            if who.mine then ns.UI:ShowZone(true) else ns.Recruit.Whisper(who.name) end
        end)
        -- The player first (as a group's leader, an available player), then the call under it:
        -- its icon, then its text.
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.call = K.NewLabel(row, "", "GameFontNormal")
        row.call:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.call:SetPoint("RIGHT", row.button, "LEFT", -10, 0)
        row.call:SetJustifyH("LEFT")
        row.call:SetWordWrap(false)
        -- (its note: a line of its own, as a group's)
        row.note = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", row.icon, "BOTTOMLEFT", 0, -4)
        row.note:SetPoint("RIGHT", row.button, "LEFT", -10, 0)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        -- One hover area, the whole row (its button keeps its own): the player's tooltip with
        -- the call in it; right-click: favorite, whisper.
        ns.PlayerTip.Row(row)
    end
    row.person = p
    local k = p.call and ns.Calls.Kind(p.call.kind)
    row.icon:SetShown(k ~= nil)
    if k then row.icon:SetTexture(k.icon) end
    row.name:ClearAllPoints()
    if k then row.name:SetPoint("TOPLEFT", 8, -8) else row.name:SetPoint("LEFT", 8, 0) end
    row.icon:ClearAllPoints()
    row.icon:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -5)
    -- (a long name and tag: cut short before the button, never under it)
    row.name:SetPoint("RIGHT", row.button, "LEFT", -10, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    -- (the class icon before the name, as everywhere else)
    local icon = ns.ClassIcon(p.class)
    row.name:SetText((p.mine and ("|cff808080" .. L["You"] .. ":|r ") or "") .. (icon ~= "" and (icon .. " ") or "")
        .. K.ClassColored(p.name, p.class)
        .. (p.tag and ("  |cff8fb8e8[" .. p.tag .. "]|r") or "")
        .. (p.where and ("  |cff808080\194\183 " .. p.where .. "|r") or ""))
    if k then
        row.call:SetText(format("|cff%02x%02x%02x%s|r  |cff808080%s|r", k.color[1] * 255, k.color[2] * 255,
            k.color[3] * 255, k.text, ns.Calls.AgoText(p.call)))
        row.call:Show()
    else
        row.call:Hide()
    end
    local note = k and ns.GroupKit and ns.GroupKit.NoteLine(p.call.note)
    row.note:SetText(note or "")
    row.note:SetShown(note ~= nil)
    -- (its tooltip: the player, the call in the middle (on one line, its zone, how long ago, its
    -- note), then La Taverne's part; read when shown: "4 min ago" moves on)
    local info = { class = p.class, level = p.level, tag = p.tag }
    row.tipLines = function()
        if k then
            local zone = ns.ZoneName(p.call.zone)
            info.entry = { "|T" .. k.icon .. ":14:14|t |cff59bfff" .. k.text .. "|r"
                .. (zone and ("  |cffb0b0b0" .. zone .. "|r") or "") .. "  |cff808080" .. ns.Calls.AgoText(p.call) .. "|r",
                nowrap = { true } }
            if p.call.note then info.entry[2] = "\"" .. p.call.note .. "\"" end
        else
            info.entry = nil
        end
        local tip = ns.PlayerTip.Lines(p.name, info)
        if not ns.IsMe(p.name) then ns.PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
        return tip
    end
    row.tipName, row.tipInfo = p.name, info
    -- (mine: green Your call, like Your group on the Groups list; it opens its form)
    row.button:SetText(p.mine and ("|cff20ff20" .. L["Your call"] .. "|r") or L["Whisper"])
end
ZonePage.InitRow = InitRow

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
        L["To reach everyone, post an activity (Group finder)."] })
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

-- The "zone" page: the form alone. Back (or a call made) returns to the Group finder.
function ns.BuildZonePanel()
    local p = Kit().NewPanel()
    panel = p
    p.form = BuildForm(p)
    p.form:Show()
    function p:ShowForm(on)
        if not on then ns.UI:ShowPage("browse") end
    end
    -- (the form loads my call each time it's shown: its own OnShow)
    function p:Refresh() self.form:Refresh() end
    return p
end

-- While the form or the Group finder shows (Calls.Refresh, every 2 s and on each call heard): the
-- calls listed move with who comes and goes, the form's time left counts down.
function ZonePage.Refresh()
    if panel and panel:IsVisible() then panel:Refresh() end
    if ns.FinderPage then ns.FinderPage.Refresh() end
end

function ZonePage.FormShown()
    return panel ~= nil and panel:IsVisible()
end

-- My call started or ended: the side tab's green dot, and the page.
ns.Calls:OnChange(function() ns.UI:Refresh() end)
