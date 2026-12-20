-- The Recruiting page (Recruit.lua): moving a character between the guilds of the alliance.
-- - Top: recruiting for my guild (members who may invite to the guild): the switch, until I log
--   out, then who's looking for a recruiter of my guild, to whisper.
-- - A line, then below: looking to join one or more guilds of the alliance (ticked, a note, until
--   I turn it off or this session only), then who is recruiting right now in the allied guilds.
--   Outside the alliance: the guilds of the setup borrowed to watch (Alliance.lua), or, with
--   nothing to borrow, only the request's own guilds, to stop it. No guild: no top part at all.
local ADDON, ns = ...
ns.PerfMark("RecruitPage")
local L = ns.L

local function Kit() return ns.UIKit end

local ROW_H = 40
local NOTE_MAX = 80
local CANDIDATE_ROWS = 3   -- rows of the "looking for a recruiter of your guild" list
local LIST_TOP = 106       -- that list's top, under the page's top
local PICK_STEP = 28       -- a line of guild boxes
local PICK_COL = 360       -- a column of guild boxes (two columns)

local panel
local draft = {} -- the guilds ticked before Start: [lowercased name] = true

local function Key(name) return strtrim(name):lower() end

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

local function Who(e)
    local K = Kit()
    return K.ClassColored(e.name, e.class) .. ns.Recruit.Mark(e)
        .. (e.tag and ("  |cff8fb8e8[" .. e.tag .. "]|r") or "")
end

-- Rows ----------------------------------------------------------------------------------------

local function InitCandidate(row, e)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.name = K.NewLabel(row, "")
        row.name:SetPoint("TOPLEFT", 6, -4)
        row.name:SetPoint("RIGHT", -80, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.nameHit = ns.PlayerTip.Hit(row, row.name)
        row.note = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", 6, -22)
        row.note:SetPoint("RIGHT", -80, 0)
        row.note:SetJustifyH("LEFT")
        row.note:SetWordWrap(false)
        row.whisper = K.NewButton(row, L["Whisper"], 70)
        row.whisper:SetPoint("RIGHT", -4, 0)
        row.whisper:SetScript("OnClick", function(self) ns.Recruit.Whisper(self:GetParent().entry.name) end)
    end
    row.entry = e
    row.name:SetText(Who(e) .. (e.level and ("  |cff808080" .. format(L["Level %d"], e.level) .. "|r") or ""))
    row.note:SetText(e.note or ("|cff808080" .. L["No note."] .. "|r"))
    row.nameHit:Set(e.name, { class = e.class, level = e.level, tag = e.tag })
end

local function InitRecruiter(row, e)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.name = K.NewLabel(row, "")
        row.name:SetPoint("TOPLEFT", 6, -4)
        row.name:SetPoint("RIGHT", -80, 0)
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        row.nameHit = ns.PlayerTip.Hit(row, row.name)
        row.info = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.info:SetPoint("TOPLEFT", 6, -22)
        row.info:SetPoint("RIGHT", -80, 0)
        row.info:SetJustifyH("LEFT")
        row.info:SetWordWrap(false)
        row.whisper = K.NewButton(row, L["Whisper"], 70)
        row.whisper:SetPoint("RIGHT", -4, 0)
        row.whisper:SetScript("OnClick", function(self) ns.Recruit.Whisper(self:GetParent().entry.name) end)
    end
    row.entry = e
    -- (my own row: marked, nobody to whisper)
    row.name:SetText(e.me and (K.ClassColored(e.name, e.class) .. "  |cff40ff40" .. L["(you)"] .. "|r"
        .. (e.tag and ("  |cff8fb8e8[" .. e.tag .. "]|r") or "")) or Who(e))
    row.whisper:SetShown(not e.me)
    row.nameHit:Set(not e.me and e.name or nil, { class = e.class, level = e.level, tag = e.tag, guild = e.guild })
    row.info:SetText((e.guild or "?"):gsub("|", "||") .. (e.inst and ("  |cff808080(" .. L["in a dungeon"] .. ")|r") or ""))
end

-- The guild boxes -----------------------------------------------------------------------------

-- The guilds ticked on the page, in the Guild Info's order.
local function CheckedGuilds()
    local out = {}
    for _, cb in ipairs(panel.picks) do
        if cb:IsShown() and cb:GetChecked() then out[#out + 1] = cb.guild end
    end
    return out
end

local Fill -- (below)

-- A box ticked or unticked: while looking, the request changes at once (the last one unticked
-- stops it); before Start, only the draft.
local function OnPick(self)
    local R = ns.Recruit
    local j = R:GetJoin()
    if j then
        local list = CheckedGuilds()
        -- (the alliance left: it stops too; guilds already in it stay, see SetJoin)
        if #list == 0 or not R:SetJoin(list, panel.note:GetText(), j.keep) then
            R:StopJoin(L["You're no longer looking for a recruiter."])
        end
    else
        draft[Key(self.guild)] = self:GetChecked() and true or nil
    end
    Fill()
end

local function Pick(i)
    local K = Kit()
    local cb = panel.picks[i]
    if cb then return cb end
    cb = K.NewCheckbox(panel.bottom, "", OnPick)
    cb:SetPoint("TOPLEFT", 8 + ((i - 1) % 2) * PICK_COL, -24 - math.floor((i - 1) / 2) * PICK_STEP)
    K.WithTooltip(cb, { L["The guilds you'd like to join"],
        L["Only the guilds you tick see your request. Once started, a change goes out at once."] })
    panel.picks[i] = cb
    return cb
end

-- Fill ------------------------------------------------------------------------------------------

Fill = function()
    if not panel or not panel:IsShown() then return end
    local K, R, p = Kit(), ns.Recruit, panel
    local guild = R.GuildLabel(ns.Guild:GetName())

    -- Top: recruiting for my guild (in an alliance). No guild: not even its title.
    local lone = not ns.Guild:InGuild()
    p.recruitTitle:SetShown(not lone)
    p.leftHint:SetShown(not lone)
    p.divider:SetShown(not lone)
    local can = R:CanRecruitHere()
    p.recruit:SetShown(can)
    p.candidates:SetShown(can)
    p.candidatesTitle:SetShown(can)
    p.recruit.Text:SetText(format(L["Available to recruit for %s"], guild))
    p.recruit:SetChecked(R:IsRecruiting())
    local list = can and R:GetCandidates() or {}
    K.SetListData(p.candidates, list)
    p.leftHint:ClearAllPoints()
    if not can then
        p.leftHint:SetPoint("TOPLEFT", 14, -60)
        p.leftHint:SetText(not ns.Alliance:IsActive() and L["This character isn't in a guild of a Guild Alliance."]
            or L["Only members who may invite to the guild can recruit."])
    else
        p.leftHint:SetPoint("TOPLEFT", 14, -(LIST_TOP + 4))
        p.leftHint:SetText(#list == 0 and L["Nobody is looking for a recruiter of your guild right now."] or "")
    end
    p.leftHint:SetPoint("RIGHT", -14, 0)

    -- The line between them, and the lower part under it (higher when the top is one line).
    local top = can and -(LIST_TOP + CANDIDATE_ROWS * ROW_H + 10) or lone and -26 or -84
    p.divider:ClearAllPoints()
    p.divider:SetPoint("TOPLEFT", 8, top)
    p.divider:SetPoint("TOPRIGHT", -8, top)
    p.bottom:ClearAllPoints()
    p.bottom:SetPoint("TOPLEFT", 0, top - 10)
    p.bottom:SetPoint("BOTTOMRIGHT", 0, 0)

    -- Below: looking to join. One box per guild of the alliance, mine too (its own recruiters).
    local j = R:GetJoin()
    local A = ns.Alliance
    local guilds
    if A:IsActive() then
        guilds = A:GetGuildsInOrder()
    else
        guilds = A:GetBorrowedGuilds() -- (watching: another character's setup; none: empty)
    end
    -- A request's guilds not in any setup here (this character left the alliance, or nothing to
    -- borrow): still shown, ticked, so that it can be stopped.
    if j then
        local listed = {}
        for _, g in ipairs(guilds) do listed[Key(g.name)] = true end
        for _, name in ipairs(j.to) do
            if not listed[Key(name)] then guilds[#guilds + 1] = { name = name } end
        end
    end
    local ticked = 0
    for i, g in ipairs(guilds) do
        local cb = Pick(i)
        cb.guild = g.name
        cb.Text:SetText(R.GuildLabel(g.name) .. (ns.Guild:IsMyGuild(g.name) and (" " .. L["(your guild)"]) or ""))
        local on
        if j then on = R.Wants(j, g.name) else on = draft[Key(g.name)] and true or false end
        cb:SetChecked(on)
        if on then ticked = ticked + 1 end
        cb:Show()
    end
    for i = #guilds + 1, #p.picks do p.picks[i]:Hide() end
    p.pickHint:SetShown(#guilds == 0)
    local lines = math.max(1, math.ceil(#guilds / 2))
    p.note:ClearAllPoints()
    p.note:SetPoint("TOPLEFT", p.bottom, "TOPLEFT", 14, -24 - lines * PICK_STEP - 6)

    if j and not p.note:HasFocus() then p.note:SetText(j.note or "") end
    if j then p.keep:SetChecked(j.keep == true) end
    p.start:SetText(j and L["Stop"] or L["Start"])
    p.start:SetEnabled(j ~= nil or ticked > 0)
    local borrowedFrom = A:GetBorrowed()
    local source = borrowedFrom and format(L["With the alliance setup of %s, saved %s."], borrowedFrom.by, Ago(borrowedFrom.at))
    if not A:IsActive() and not borrowedFrom then
        -- Nothing to look from here: why, and what to do.
        local old = A:GetStaleBorrow()
        local why = old and format(L["The alliance setup of %s is too old (saved %s): log in on a character of the alliance to refresh it."],
            old.by, Ago(old.at))
            or L["To look from here, log in once on a character of the alliance (same realm and faction)."]
        p.joinState:SetText(j and (L["None of the guilds you ticked is in the alliance anymore: nothing is sent."] .. "\n" .. why) or why)
    elseif j and R:IsWatching() and #R:JoinGuilds() > 0 then
        local sent = R:JoinGuilds()
        p.joinState:SetText(format(#sent > 1 and L["Watching for a recruiter of %d guilds: you're told when one is available. Their recruiters don't see you: whisper them."]
            or L["Watching for a recruiter of %s: you're told when one is available. Its recruiters don't see you: whisper them."],
            #sent > 1 and #sent or R.GuildLabel(sent[1])) .. "\n|cff808080" .. source .. "|r")
    elseif not j and source then
        p.joinState:SetText("|cff808080" .. source .. " " .. L["Recruiters won't see you: you're told when one is available, and you whisper them."] .. "|r")
    elseif j then
        local sent = R:JoinGuilds()
        if #sent == 0 then
            p.joinState:SetText(L["None of the guilds you ticked is in the alliance anymore: nothing is sent."])
        elseif #sent > 1 then
            p.joinState:SetText(format(L["Looking for a recruiter of %d guilds: their recruiters see you, and you're told when one is available."], #sent))
        elseif ns.Guild:IsMyGuild(sent[1]) then
            p.joinState:SetText(format(L["Looking for a recruiter of %s: they see you, and you're told when one is available."], R.GuildLabel(sent[1])))
        else
            p.joinState:SetText(format(L["Looking to join %s: its recruiters see you, and you're told when one is available."], R.GuildLabel(sent[1])))
        end
    else
        p.joinState:SetText(" ") -- (one line high even when empty: the list's title goes under it)
    end

    local recruiters = R:GetRecruiters(true) -- (me too while I'm available)
    K.SetListData(p.recruiters, recruiters)
    p.rightHint:SetShown(#recruiters == 0)
end

-- Page ------------------------------------------------------------------------------------------

function ns.BuildRecruitPanel()
    local K = Kit()
    local p = K.NewPanel()
    panel = p
    p.picks = {}
    K.NewPageTitle(p, L["Recruiting"], { L["Recruiting"],
        L["Move a character from one guild of the alliance to another, without waiting for a recruiter by luck."],
        L["Members who may invite to the guild say they're available to recruit, until they log out. Players looking for a recruiter of a guild (an allied one, or their own) see them, are told when one becomes available, and whisper them."],
        L["Nothing is written in chat. Only the guilds you tick show your request, on their recruiters' page."] })

    -- Top: recruiting for my guild.
    local recruitTitle = K.NewLabel(p, L["Recruiting for your guild"], "GameFontNormalLarge")
    recruitTitle:SetPoint("TOPLEFT", 12, -36)
    p.recruitTitle = recruitTitle
    p.recruit = K.NewCheckbox(p, "", function(self)
        if not ns.Recruit:SetRecruiting(self:GetChecked(), true) then self:SetChecked(false) end
        Fill()
    end)
    p.recruit:SetPoint("TOPLEFT", 8, -54)
    K.WithTooltip(p.recruit, { L["Available to recruit"],
        L["Those looking for a recruiter of your guild see you, are told, and whisper you; you see them in the list below. In a dungeon you stay available, marked so."],
        L["Until you log out (a /reload keeps it)."] })
    p.candidatesTitle = K.NewLabel(p, L["Looking for a recruiter of your guild"], "GameFontNormal")
    p.candidatesTitle:SetPoint("TOPLEFT", 12, -(LIST_TOP - 18))
    p.candidates = K.NewScrollList(p, ROW_H, InitCandidate)
    p.candidates:SetPoint("TOPLEFT", 8, -LIST_TOP)
    p.candidates:SetPoint("TOPRIGHT", -26, -LIST_TOP)
    p.candidates:SetHeight(CANDIDATE_ROWS * ROW_H)
    p.leftHint = K.NewLabel(p, "", "GameFontDisable") -- (placed by Fill)
    p.leftHint:SetJustifyH("LEFT")

    -- The line between recruiting and looking to join (placed by Fill).
    p.divider = p:CreateTexture(nil, "ARTWORK")
    p.divider:SetColorTexture(0.42, 0.35, 0.23, 0.6)
    p.divider:SetHeight(1)

    -- Below: looking to join (placed by Fill, under the line).
    local bottom = CreateFrame("Frame", nil, p)
    p.bottom = bottom

    local joinTitle = K.NewLabel(bottom, L["Looking for a recruiter (one or more guilds)"], "GameFontNormalLarge")
    joinTitle:SetPoint("TOPLEFT", 12, -2)

    p.start = K.NewButton(bottom, L["Start"], 100, 22)
    p.start:SetPoint("TOPRIGHT", -8, 2)
    p.start:SetScript("OnClick", function()
        local R = ns.Recruit
        local j = R:GetJoin()
        if j then
            -- (the same boxes stay ticked, to start again)
            wipe(draft)
            for _, g in ipairs(j.to) do draft[Key(g)] = true end
            R:StopJoin(L["You're no longer looking for a recruiter."])
        else
            local ok, err = R:SetJoin(CheckedGuilds(), p.note:GetText(), p.keep:GetChecked())
            if ok then wipe(draft) elseif err then ns.Print(err) end
        end
        Fill()
    end)

    p.pickHint = K.NewLabel(bottom, L["Recruiting needs a Guild Alliance."], "GameFontDisable")
    p.pickHint:SetPoint("TOPLEFT", 14, -30)

    p.note = K.NewInput(bottom, 260, NOTE_MAX)
    K.SetPlaceholder(p.note, L["A note for the recruiters (optional)"])
    p.note:HookScript("OnEditFocusLost", function(self)
        local j = ns.Recruit:GetJoin()
        if j and (self:GetText() or "") ~= (j.note or "") then ns.Recruit:SetJoin(j.to, self:GetText(), j.keep) end
    end)

    p.keep = K.NewCheckbox(bottom, L["Until I turn it off"], function(self)
        local j = ns.Recruit:GetJoin()
        if j then ns.Recruit:SetJoin(j.to, j.note, self:GetChecked()) end
    end)
    p.keep:SetPoint("LEFT", p.note, "RIGHT", 16, 0)
    K.WithTooltip(p.keep, { L["Until I turn it off"],
        L["Ticked: still on after you log out, until you turn it off or join one of those guilds. Unticked: this session only."] })

    p.joinState = K.NewLabel(bottom, "", "GameFontHighlightSmall")
    p.joinState:SetPoint("TOPLEFT", p.note, "BOTTOMLEFT", -6, -10)
    p.joinState:SetPoint("RIGHT", -8, 0)
    p.joinState:SetJustifyH("LEFT")

    local nowTitle = K.NewLabel(bottom, L["Recruiting now"], "GameFontNormal")
    -- (under the state line, which may take two or three lines: watching says more)
    nowTitle:SetPoint("TOPLEFT", p.joinState, "BOTTOMLEFT", 0, -16)
    p.recruiters = K.NewScrollList(bottom, ROW_H, InitRecruiter)
    p.recruiters:SetPoint("TOPLEFT", nowTitle, "BOTTOMLEFT", -4, -6)
    p.recruiters:SetPoint("BOTTOMRIGHT", -26, 0)
    p.rightHint = K.NewLabel(bottom, L["Nobody in the allied guilds is recruiting right now."], "GameFontDisable")
    p.rightHint:SetPoint("TOPLEFT", nowTitle, "BOTTOMLEFT", 2, -10)
    p.rightHint:SetPoint("RIGHT", -8, 0)
    p.rightHint:SetJustifyH("LEFT")

    -- (Recruit.lua refreshes the window on every change: this page through Refresh.)
    p.Refresh = Fill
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
