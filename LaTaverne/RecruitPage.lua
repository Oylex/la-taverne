-- The Recruiting page (Recruit.lua): moving a character between the guilds of the alliance
-- (plan 24). One page title, then two gold sections, each as tall as what it holds:
-- - Recruiting for [my guild] (only members who may invite, in an alliance): the Available
--   switch on the header's line, then who's looking for a recruiter of my guild (0 to 3 rows,
--   then it scrolls), to whisper.
-- - Find a recruiter (everyone): one list grouped by guild. A guild's line has its box (the
--   request's guilds) and how many recruiters are online; its recruiters right under it. A
--   footer at the bottom: the state, the note, "Keep after I log out", Start / Stop looking.
--   Outside the alliance: the guilds of the setup borrowed to watch (Alliance.lua), or, with
--   nothing to borrow, only the request's own guilds, to stop it.
local ADDON, ns = ...
ns.PerfMark("RecruitPage")
local L = ns.L

local function Kit() return ns.UIKit end

local CANDIDATE_H = 40     -- a candidate: name, then their note
local CANDIDATE_ROWS = 3   -- shown at most, then the list scrolls
local LINE_H = 24          -- a guild's line, a recruiter's line
local NOTE_MAX = 80

local panel
local draft = {} -- the guilds ticked before Start: [lowercased name] = true

local function Key(name) return strtrim(name):lower() end

local function SameGuild(a, b)
    return type(a) == "string" and type(b) == "string" and Key(a) == Key(b)
end

-- "3 d ago" (as on the Alliance page).
local function Ago(t)
    local seconds = GetServerTime() - (t or 0)
    if seconds < 60 then return L["just now"] end
    local minutes = math.floor(seconds / 60)
    if minutes < 60 then return format(L["%d min ago"], minutes) end
    local hours = math.floor(minutes / 60)
    if hours < 48 then return format(L["%d h ago"], hours) end
    return format(L["%d d ago"], math.floor(hours / 24))
end

-- A player's guild tag, nil for my own guild's: as everywhere, only the others show one.
local function OtherTag(e)
    return not ns.Guild:IsMyGuild(e.guild) and e.tag or nil
end

-- A row's tooltip: the usual player tooltip, the row's own part in the middle, the right-click hint.
local function PlayerRowTip(row, e, entry)
    local info = { class = e.class, level = e.level, tag = OtherTag(e), guild = e.guild }
    row.tipLines = function()
        info.entry = entry
        local tip = ns.PlayerTip.Lines(e.name, info)
        if not ns.IsMe(e.name) then ns.PlayerTip.Hint(tip, L["Right-click: favorite, note, whisper."]) end
        return tip
    end
    row.tipName, row.tipInfo = e.name, info
end

-- The class icon, the name in its colour, the tag of another guild than mine, as everywhere else
-- (class unknown: the plain name).
local function ClassName(e)
    local icon = ns.ClassIcon(e.class)
    return (icon ~= "" and (icon .. " ") or "") .. Kit().ClassColored(e.name, e.class)
        .. (OtherTag(e) and (" |cff8fb8e8[" .. OtherTag(e) .. "]|r") or "")
end

-- Where a recruiter is, to know whether to whisper now: in a raid or a dungeon (they say so
-- themselves), the zone when it's known (PlayerTip.ZoneOf: a guildmate's names the dungeon too).
local function WhereText(e)
    local busy = ns.Recruit.BusyText(e)
    local zone = not e.me and ns.PlayerTip.ZoneOf(e.name) or nil
    if busy then return "|cffff9900" .. busy .. (zone and ns.Guild:GetMember(e.name) and (" (" .. zone .. ")") or "") .. "|r" end
    return zone and ("|cff808080" .. zone .. "|r") or nil
end

-- Rows ----------------------------------------------------------------------------------------

-- Someone looking for a recruiter of my guild: name (the tag of the guild they're in now), level,
-- their note under it, Whisper.
local function InitCandidate(row, e)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        ns.PlayerTip.Row(row)
        row.name = K.NewLabel(row, "")
        row.name:SetPoint("TOPLEFT", 6, -4)
        row.name:SetPoint("RIGHT", -44, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.note = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", 6, -22)
        row.note:SetPoint("RIGHT", -44, 0)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        row.whisper = K.NewIconButton(row, "whisper", L["Whisper"], 22)
        row.whisper:SetPoint("RIGHT", -12, 0)
        row.whisper:SetScript("OnClick", function(self) ns.Recruit.Whisper(self:GetParent().entry.name) end)
    end
    row.entry = e
    row.name:SetText(ClassName(e) .. ns.Recruit.Mark(e)
        .. (e.level and ("  |cff808080" .. format(L["Level %d"], e.level) .. "|r") or "") .. ns.PlayerTip.Marks(e.name))
    row.note:SetText(e.note or ("|cff808080" .. L["No note."] .. "|r"))
    PlayerRowTip(row, e, e.note and { "\"" .. e.note .. "\"" } or nil)
end

local OnPick -- (below)

-- The Find a recruiter list: a guild's line (kind "guild": its box, how many are online) or one
-- of its recruiters (kind "recruiter", indented). One frame for both: the list reuses rows.
local function InitLine(row, e)
    local K = Kit()
    if not row.init then
        row.init = true
        ns.PlayerTip.Row(row)
        row.box = K.NewCheckbox(row, "", function(self) OnPick(self:GetParent().entry.name, self:GetChecked()) end)
        row.box:SetPoint("LEFT", 2, 0)
        K.WithTooltip(row.box, { L["The guilds you'd like to join"],
            L["Only the guilds you tick see your request. Once started, a change goes out at once."] })
        row.label = K.NewLabel(row, "")
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row.count = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.count:SetPoint("RIGHT", -8, 0)
        row.whisper = K.NewIconButton(row, "whisper", L["Whisper"], 22)
        row.whisper:SetPoint("RIGHT", -12, 0)
        row.whisper:SetScript("OnClick", function(self) ns.Recruit.Whisper(self:GetParent().entry.name) end)
    end
    row.entry = e
    row.label:ClearAllPoints()
    if e.kind == "guild" then
        -- (a recruiter's guild not in the setup: its line without a box)
        row.box:SetShown(not e.other)
        row.box:SetChecked(e.ticked and true or false)
        row.label:SetPoint("LEFT", e.other and 8 or 32, 0)
        row.label:SetPoint("RIGHT", row.count, "LEFT", -8, 0)
        row.label:SetText(e.other and ("|cff808080" .. L["Other guilds"] .. "|r")
            or (ns.Recruit.GuildLabel(e.name) .. (ns.Guild:IsMyGuild(e.name) and ("  |cff808080" .. L["(your guild)"] .. "|r") or "")))
        row.count:SetText(e.online > 0 and ("|cff20ff20" .. format(L["%d online"], e.online) .. "|r")
            or ("|cff808080" .. L["nobody online"] .. "|r"))
        row.count:Show()
        row.whisper:Hide()
        row.tipLines, row.tipName, row.tipInfo = nil, nil, nil
    else
        row.box:Hide()
        row.count:Hide()
        row.label:SetPoint("LEFT", 44, 0)
        row.label:SetPoint("RIGHT", -44, 0)
        -- (my own line: marked, nobody to whisper; the guild is the line above)
        local where = WhereText(e)
        where = where and ("  |cff808080\194\183|r  " .. where) or ""
        row.label:SetText(ClassName(e)
            .. (e.me and ("  |cff40ff40" .. L["(you)"] .. "|r") or (ns.Recruit.Mark(e) .. ns.PlayerTip.Marks(e.name)))
            .. where)
        row.whisper:SetShown(not e.me)
        -- (on one line, however long the zone's name)
        PlayerRowTip(row, e, { "|cff20ff20" .. L["Available to recruit"] .. "|r" .. where, nowrap = { true } })
    end
end

local function LineHeight() return LINE_H end

-- The request's guilds -----------------------------------------------------------------------

local Fill -- (below)

-- The guilds shown, in the Guild Info's order: the alliance's, mine included; watching, the
-- borrowed setup's; and a request's guilds no setup here lists (this character left the
-- alliance, or nothing to borrow), so that it can be stopped.
local function ShownGuilds()
    local A, j = ns.Alliance, ns.Recruit:GetJoin()
    local guilds = A:IsActive() and A:GetGuildsInOrder() or A:GetBorrowedGuilds()
    if j then
        local listed = {}
        for _, g in ipairs(guilds) do listed[Key(g.name)] = true end
        for _, name in ipairs(j.to) do
            if not listed[Key(name)] then guilds[#guilds + 1] = { name = name } end
        end
    end
    return guilds
end

-- A box ticked or unticked: while looking, the request changes at once (the last one unticked
-- stops it); before Start, only the draft.
OnPick = function(name, on)
    local R = ns.Recruit
    local j = R:GetJoin()
    if j then
        local list = {}
        for _, g in ipairs(j.to) do
            if not SameGuild(g, name) then list[#list + 1] = g end
        end
        if on then list[#list + 1] = name end
        -- (the alliance left: it stops too; guilds already in it stay, see SetJoin)
        if #list == 0 or not R:SetJoin(list, panel.note:GetText(), j.keep) then
            R:StopJoin(L["You're no longer looking for a recruiter."])
        end
    else
        draft[Key(name)] = on and true or nil
    end
    Fill()
end

-- The draft's guilds, in the page's order.
local function DraftGuilds()
    local out = {}
    for _, g in ipairs(ShownGuilds()) do
        if draft[Key(g.name)] then out[#out + 1] = g.name end
    end
    return out
end

-- Fill ------------------------------------------------------------------------------------------

Fill = function()
    if not panel or not panel:IsShown() then return end
    local K, R, A, p = Kit(), ns.Recruit, ns.Alliance, panel
    local y = -40

    -- The how-to in guild chat: in an alliance only (without one, no tab to send anyone to).
    p.how:SetShown(A:IsActive())
    p.how:SetEnabled(R:HowBlocked() == nil)

    -- Recruiting for my guild: only for those who may invite, in an alliance (the others never
    -- see it: the page title's (i) says who can).
    local can = R:CanRecruitHere()
    for _, w in ipairs({ p.recruitHeader, p.recruitHeader.line, p.recruit, p.candidates, p.candidateHint }) do
        w:SetShown(can)
    end
    if can then
        local on = R:IsRecruiting()
        p.recruitHeader:SetText(format(L["Recruiting for %s"], R.GuildLabel(ns.Guild:GetName())))
        p.recruit:SetChecked(on)
        p.recruit.Text:SetText((on and "|cff20ff20" or "|cff808080") .. L["Available"] .. "|r")
        -- (the box left of its label, both at the header line's right end)
        p.recruit:ClearAllPoints()
        p.recruit:SetPoint("RIGHT", p, "TOPRIGHT", -((p.recruit.Text:GetStringWidth() or 60) + 14), y - 8)
        y = y - 28
        local list = R:GetCandidates()
        K.SetListData(p.candidates, list)
        local hint
        if #list == 0 then
            hint = L["Nobody is looking for a recruiter of your guild right now."]
        elseif not on then
            hint = L["You're not available: they don't see you."]
        end
        p.candidateHint:SetText(hint and ("|cff808080" .. hint .. "|r") or "")
        p.candidateHint:SetShown(hint ~= nil)
        if hint then
            p.candidateHint:ClearAllPoints()
            p.candidateHint:SetPoint("TOPLEFT", 14, y)
            y = y - 20
        end
        local rows = math.min(#list, CANDIDATE_ROWS)
        p.candidates:ClearAllPoints()
        p.candidates:SetPoint("TOPLEFT", 8, y)
        p.candidates:SetPoint("TOPRIGHT", -26, y)
        p.candidates:SetHeight(math.max(1, rows * CANDIDATE_H))
        p.candidates:SetShown(rows > 0)
        y = y - rows * CANDIDATE_H - 18
    end

    -- Find a recruiter.
    local j = R:GetJoin()
    p.findHeader:ClearAllPoints()
    p.findHeader:SetPoint("TOPLEFT", 8, y)
    p.looking:SetShown(j ~= nil)
    y = y - 26

    -- Watching from outside the alliance, or nothing to look from: one grey line under it.
    local borrowedFrom = A:GetBorrowed()
    local source
    if not A:IsActive() then
        if borrowedFrom then
            source = format(L["With the alliance setup of %s, saved %s."], borrowedFrom.by, Ago(borrowedFrom.at))
                .. " " .. L["Its recruiters don't see you: whisper them."]
        else
            local old = A:GetStaleBorrow()
            source = old and format(L["The alliance setup of %s is too old (saved %s): log in on a character of the alliance to refresh it."],
                old.by, Ago(old.at))
                or L["To look from here, log in once on a character of the alliance (same realm and faction)."]
        end
    end
    p.source:SetShown(source ~= nil)
    if source then
        p.source:SetText("|cff808080" .. source .. "|r")
        p.source:ClearAllPoints()
        p.source:SetPoint("TOPLEFT", 14, y)
        p.source:SetPoint("RIGHT", -14, 0)
        y = y - (p.source:GetStringHeight() or 14) - 8
    end

    -- The list: each guild, then its recruiters (me too while I'm available, not counted).
    local recruiters = R:GetRecruiters(true)
    local byGuild, rows = {}, {}
    for _, e in ipairs(recruiters) do
        local k = Key(e.guild or "?")
        byGuild[k] = byGuild[k] or {}
        table.insert(byGuild[k], e)
    end
    local function AddGuild(name, other, list)
        local online = 0
        for _, e in ipairs(list or {}) do if not e.me then online = online + 1 end end
        local ticked = false
        if not other then ticked = j and R.Wants(j, name) or (not j and draft[Key(name)]) or false end
        rows[#rows + 1] = { kind = "guild", name = name, other = other, online = online, ticked = ticked }
        for _, e in ipairs(list or {}) do
            local copy = { kind = "recruiter" }
            for k, v in pairs(e) do copy[k] = v end
            rows[#rows + 1] = copy
        end
    end
    local guilds = ShownGuilds()
    local ticked = 0
    for _, g in ipairs(guilds) do
        local k = Key(g.name)
        AddGuild(g.name, false, byGuild[k])
        if rows[#rows - #(byGuild[k] or {})].ticked then ticked = ticked + 1 end
        byGuild[k] = nil
    end
    -- (a recruiter of a guild the setup doesn't list: shouldn't happen, under "Other guilds")
    local others = {}
    for _, list in pairs(byGuild) do
        for _, e in ipairs(list) do others[#others + 1] = e end
    end
    if #others > 0 then AddGuild("", true, others) end
    p.lines:ClearAllPoints()
    p.lines:SetPoint("TOPLEFT", 8, y)
    p.lines:SetPoint("BOTTOMRIGHT", p.footerLine, "TOPRIGHT", -18, 6)
    K.SetListData(p.lines, rows)
    p.noGuild:SetShown(#rows == 0 and not source) -- (the source line already says why)
    p.noGuild:ClearAllPoints()
    p.noGuild:SetPoint("TOPLEFT", 14, y - 4)

    -- The footer: the state, the note, keep, Start / Stop looking.
    if j and not p.note:HasFocus() then p.note:SetText(j.note or "") end
    if j then p.keep:SetChecked(j.keep == true) end
    p.start:SetText(j and L["Stop looking"] or L["Start looking"])
    p.start:SetEnabled(j ~= nil or ticked > 0)
    local state
    if j then
        local sent = R:JoinGuilds()
        if #sent == 0 then
            state = L["None of the guilds you ticked is in the alliance anymore: nothing is sent."]
        elseif R:IsWatching() then
            state = format(#sent > 1 and L["Watching for a recruiter of %d guilds: you're told when one is available. Their recruiters don't see you: whisper them."]
                or L["Watching for a recruiter of %s: you're told when one is available. Its recruiters don't see you: whisper them."],
                #sent > 1 and #sent or R.GuildLabel(sent[1]))
        elseif #sent > 1 then
            state = format(L["Looking for a recruiter of %d guilds: their recruiters see you, and you're told when one is available."], #sent)
        elseif ns.Guild:IsMyGuild(sent[1]) then
            state = format(L["Looking for a recruiter of %s: they see you, and you're told when one is available."], R.GuildLabel(sent[1]))
        else
            state = format(L["Looking to join %s: its recruiters see you, and you're told when one is available."], R.GuildLabel(sent[1]))
        end
    elseif #guilds > 0 then
        state = "|cff808080" .. (R:IsWatching() and L["Nobody online for a guild? Tick it: you're told when one of its recruiters comes."]
            or L["Nobody online for a guild? Tick it: its recruiters see you and you're told when one comes."]) .. "|r"
    end
    p.state:SetText(state or "")
end

-- Page ------------------------------------------------------------------------------------------

function ns.BuildRecruitPanel()
    local K = Kit()
    local p = K.NewPanel()
    panel = p
    K.NewPageTitle(p, L["Recruiting"], { L["Recruiting"],
        L["Move a character from one guild of the alliance to another, without waiting for a recruiter by luck."],
        L["Members who may invite to the guild say they're available to recruit, until they log out. Players looking for a recruiter of a guild (an allied one, or their own) see them, are told when one becomes available, and whisper them."],
        L["Only members who may invite to the guild can recruit."],
        L["Your request isn't written in chat. Only the guilds you tick show your request, on their recruiters' page."] })

    -- Someone asks in guild chat whether a recruiter is online: where to look, in one click. Its
    -- tooltip shows the line first.
    p.how = K.NewButton(p, L["Explain in guild chat"], 200, 22)
    p.how:SetPoint("TOPRIGHT", -8, -8)
    p.how:SetScript("OnClick", function() ns.Recruit:AskHow() end)
    p.how:SetScript("OnEnter", function(self)
        K.ShowTooltip(self, { L["Explain in guild chat"],
            L["Someone asks if a recruiter is online? This writes in guild chat, for you, how to find one, after asking you. Your allied guilds see it too."],
            "\"" .. ns.Recruit.HowText() .. "\"",
            ns.Recruit:HowBlocked() or L["Once every 10 minutes for the whole alliance."] })
    end)
    p.how:SetScript("OnLeave", GameTooltip_Hide)
    if p.how.SetMotionScriptsWhileDisabled then p.how:SetMotionScriptsWhileDisabled(true) end

    -- Recruiting for my guild (placed by Fill): the header, its switch on the header's line, the
    -- candidates.
    p.recruitHeader = K.NewSectionHeader(p, "")
    p.recruitHeader:SetPoint("TOPLEFT", 8, -40)
    p.recruit = K.NewCheckbox(p, "", function(self)
        if not ns.Recruit:SetRecruiting(self:GetChecked(), true) then self:SetChecked(false) end
        Fill()
    end)
    -- (the header's line stops before the switch)
    p.recruitHeader.line:SetPoint("RIGHT", p.recruit, "LEFT", -10, 0)
    K.WithTooltip(p.recruit, { L["Available to recruit"],
        L["Those looking for a recruiter of your guild see you, are told, and whisper you; you see them in the list below. In a dungeon you stay available, marked so."],
        L["Until you log out (a /reload keeps it)."] })
    p.candidateHint = K.NewLabel(p, "", "GameFontHighlightSmall")
    p.candidates = K.NewScrollList(p, CANDIDATE_H, InitCandidate)

    -- Find a recruiter: its header ("Looking" on the right while a request is on), the source
    -- line when watching, the list.
    p.findHeader = K.NewSectionHeader(p, L["Find a recruiter"])
    p.looking = K.NewLabel(p, "|cff20ff20" .. L["Looking"] .. "|r", "GameFontNormal")
    p.looking:SetPoint("BOTTOMRIGHT", p.findHeader.line, "TOPRIGHT", 0, 3)
    p.source = K.NewLabel(p, "", "GameFontHighlightSmall")
    p.source:SetJustifyH("LEFT")
    p.lines = K.NewScrollList(p, LineHeight, InitLine)
    p.noGuild = K.NewLabel(p, "|cff808080" .. L["Recruiting needs a Guild Alliance."] .. "|r", "GameFontHighlightSmall")

    -- The footer, at the bottom: a thin line, the state, the note and keep, the button.
    p.start = K.NewButton(p, L["Start looking"], 150, 22)
    p.start:SetPoint("BOTTOMRIGHT", -8, 8)
    p.start:SetScript("OnClick", function()
        local R = ns.Recruit
        local j = R:GetJoin()
        if j then
            -- (the same boxes stay ticked, to start again)
            wipe(draft)
            for _, g in ipairs(j.to) do draft[Key(g)] = true end
            R:StopJoin(L["You're no longer looking for a recruiter."])
        else
            local ok, err = R:SetJoin(DraftGuilds(), p.note:GetText(), p.keep:GetChecked())
            if ok then wipe(draft) elseif err then ns.Print(err) end
        end
        Fill()
    end)
    -- (greyed with no guild ticked: says why; a disabled button still gets the mouse)
    p.start:SetScript("OnEnter", function(self)
        if not self:IsEnabled() then K.ShowTooltip(self, { L["Start looking"], L["Tick at least one guild."] }) end
    end)
    p.start:SetScript("OnLeave", GameTooltip_Hide)
    if p.start.SetMotionScriptsWhileDisabled then p.start:SetMotionScriptsWhileDisabled(true) end

    p.note = K.NewInput(p, 300, NOTE_MAX)
    p.note:SetPoint("BOTTOMLEFT", 16, 38)
    K.SetPlaceholder(p.note, L["A note for the recruiters (optional)"])
    p.note:HookScript("OnEditFocusLost", function(self)
        local j = ns.Recruit:GetJoin()
        if j and (self:GetText() or "") ~= (j.note or "") then ns.Recruit:SetJoin(j.to, self:GetText(), j.keep) end
    end)
    p.keep = K.NewCheckbox(p, L["Keep after I log out"], function(self)
        local j = ns.Recruit:GetJoin()
        if j then ns.Recruit:SetJoin(j.to, j.note, self:GetChecked()) end
    end)
    p.keep:SetPoint("LEFT", p.note, "RIGHT", 16, 0)
    K.WithTooltip(p.keep, { L["Keep after I log out"],
        L["Ticked: still on after you log out, until you turn it off or join one of those guilds. Unticked: this session only."] })
    p.state = K.NewLabel(p, "", "GameFontHighlightSmall")
    p.state:SetPoint("BOTTOMLEFT", p.note, "TOPLEFT", -6, 8)
    p.state:SetPoint("RIGHT", -8, 0)
    p.state:SetJustifyH("LEFT")
    p.footerLine = p:CreateTexture(nil, "ARTWORK")
    p.footerLine:SetColorTexture(0.42, 0.35, 0.23, 0.6)
    p.footerLine:SetHeight(1)
    p.footerLine:SetPoint("BOTTOMLEFT", p.state, "TOPLEFT", -2, 8)
    p.footerLine:SetPoint("RIGHT", -8, 0)

    -- (Recruit.lua refreshes the window on every change: this page through Refresh.)
    p.Refresh = Fill
    -- The recruiters move: their lines again every few seconds, in place (the list set again would
    -- lose a click).
    C_Timer.NewTicker(5, function()
        if not p:IsVisible() then return end
        p.lines:ForEachFrame(function(row, e) if e.kind == "recruiter" then InitLine(row, e) end end)
    end)
    return p
end

-- Its side tab (UI.lua's window), pinned to the bottom above Alliance: between the guilds of an
-- alliance, or looking from outside it (Recruit.lua). A letter (an application), then a guild
-- charter.
ns.RegisterTab({ key = "recruiting", label = "Recruiting", feature = "recruiting", bottom = true, order = 70,
    icon = { "Interface\\Icons\\INV_Letter_15", "Interface\\Icons\\INV_Misc_Note_02",
        "Interface\\Icons\\INV_Misc_Note_01" },
    pages = { "recruiting" },
    build = { recruiting = ns.BuildRecruitPanel },
    allowed = function() return ns.Recruit:IsAvailable() end,
    badge = function() return ns.Recruit:IsRecruiting() and ns.Recruit:CountCandidates() or 0 end,
    active = function() return ns.Recruit:IsRecruiting() or ns.Recruit:IsJoinSent() end,
    status = function()
        local R, lines = ns.Recruit, {}
        if R:IsRecruiting() then
            lines[#lines + 1] = { L["Available to recruit"], 1, 1, 1 }
            local n = R:CountCandidates()
            if n > 0 then lines[#lines + 1] = { format(L["Looking for a recruiter of your guild: %d"], n), 0.1, 1, 0.1 } end
        end
        -- (the guilds it really goes out to, and their recruiters only; not looking: all of them)
        local sent = R:JoinGuilds()
        if #sent > 1 then
            lines[#lines + 1] = { format(L["Looking for a recruiter of %d guilds"], #sent), 1, 1, 1 }
        elseif #sent == 1 then
            lines[#lines + 1] = { format(ns.Guild:IsMyGuild(sent[1]) and L["Looking for a recruiter of %s"]
                or L["Looking to join %s"], R.GuildLabel(sent[1])), 1, 1, 1 }
        end
        lines[#lines + 1] = { format(L["Recruiting now: %d"], #sent > 0 and R:CountRecruitersForMe() or #R:GetRecruiters()),
            0.8, 0.8, 0.8 }
        return lines
    end,
})

-- Its part of the minimap button. Menu (with an alliance, a setup borrowed to watch, or a request
-- to stop): one who may invite to their allied guild switches recruiting here (the rest is on its
-- page); anyone else, their request: its page to make one, or (on) the page in green, where it
-- stops. Shown even with no recruiter online: a request waits. Without a guild too (looking from
-- outside the alliance).
ns.RegisterMinimap({ feature = "recruiting", order = 50, guildless = true,
    menu = function(root, kit)
        local R = ns.Recruit
        if not R:IsAvailable() then return end
        if ns.Guild:InGuild() and R:CanRecruitHere() then
            root:CreateCheckbox(format(L["Available to recruit for %s"], R.GuildLabel(ns.Guild:GetName())),
                function() return R:IsRecruiting() end,
                function() R:SetRecruiting(not R:IsRecruiting(), true) end)
        elseif R:GetJoin() then
            root:CreateButton(kit.On(L["Looking for a recruiter"]), function() kit.OpenPage("recruiting") end)
        else
            root:CreateButton(L["Looking for a recruiter..."], function() kit.OpenPage("recruiting") end)
        end
        kit.Divider(root)
    end,
    -- Mine, and how many are on the other side.
    tooltip = function(tooltip)
        local R = ns.Recruit
        if R:IsRecruiting() then
            local n = R:CountCandidates()
            tooltip:AddLine(L["Available to recruit"]
                .. (n > 0 and (", " .. format(L["Looking for a recruiter of your guild: %d"], n)) or ""), 0.1, 1, 0.1)
        end
        -- (the guilds it really goes out to: one that left the alliance isn't asked)
        local sent = R:JoinGuilds()
        if #sent > 0 then
            local text = #sent > 1 and format(L["Looking for a recruiter of %d guilds"], #sent)
                or format(ns.Guild:IsMyGuild(sent[1]) and L["Looking for a recruiter of %s"] or L["Looking to join %s"],
                    R.GuildLabel(sent[1]))
            local online = R:CountRecruitersForMe()
            tooltip:AddLine(text .. (online > 0 and (", " .. format(L["Recruiting now: %d"], online)) or ""), 0.1, 1, 0.1)
        end
    end,
    on = function() return ns.Recruit:IsRecruiting() or ns.Recruit:IsJoinSent() end,
    listen = function(update) ns.Recruit:OnChange(update) end,
})
