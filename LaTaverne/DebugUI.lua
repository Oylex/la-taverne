-- Test guild mode's home (plan 23), so testers don't need slash commands: the test guild window
-- (Test guild button on the main window, /taverne testguild): the simulated guild's name, members,
-- Guild Info and guild chat; Settings, Fakes, and Leave test mode. Also the message log window.
-- (Tests: TestWindow.lua, /taverne test. The report: /taverne debug.)
-- In test mode everything La Taverne does goes to that test guild, never to the real one.
-- (The game's own guild chat, /g, still goes to the real guild: use the test guild chat here.)
local ADDON, ns = ...
ns.PerfMark("DebugUI")
local L = ns.L
local K -- ns.UIKit, filled when the window is first built

local MockGuild = ns.NewModule("MockGuild")

local CHAT_MAX = 200
local chatLines = {}  -- this session's test guild chat: { t, author, class, tag, text } or { t, system }
local allies = {}     -- [name] = { guild, time } allied testers seen this session

local window

-- Data from the rest of the addon ----------------------------------------------------------

local function TimeText(t)
    return "|cff808080" .. date("%H:%M", t) .. "|r "
end

local function FormatChat(line)
    if line.system then
        return TimeText(line.t) .. "|cffffd100" .. line.system .. "|r"
    end
    -- Same as the real chat: the lynx, then the tag if that option is on (Options, Shared guild chat).
    local tag = ns.AllyChat.TagText(line.tag, line.relayed)
    return TimeText(line.t) .. tag .. "[" .. K.ClassColored(line.author, line.class) .. "]: " .. line.text
end

local function Append(line)
    chatLines[#chatLines + 1] = line
    if #chatLines > CHAT_MAX then table.remove(chatLines, 1) end
    if window and window.chat then
        local info = ChatTypeInfo and ChatTypeInfo.GUILD
        window.chat:AddMessage(FormatChat(line), info and info.r or 0.25, info and info.g or 1, info and info.b or 0.25)
    end
end

function MockGuild:AddChat(author, class, text, tag, relayed)
    Append({ t = time(), author = author, class = class, text = text, tag = tag, relayed = relayed })
end

function MockGuild:AddSystem(text)
    Append({ t = time(), system = text })
end

function MockGuild:NoteAlly(name, guild)
    allies[name] = { guild = guild, time = GetServerTime() }
end

function MockGuild:Refresh()
    if not window then return end
    if not ns.Guild:IsSandbox() then
        window:Hide()
    elseif window:IsShown() then
        window:Refresh()
    end
end

-- Test guild window --------------------------------------------------------------------------

local function SeenText(seen)
    if not seen then return "|cff808080" .. L["not seen yet"] .. "|r" end
    return "|cff40ff40" .. L["seen %s"]:format(K.Ago(seen)) .. "|r"
end

local function BuildWindow()
    local f = CreateFrame("Frame", "LaTaverneTestGuildFrame", UIParent, "ButtonFrameTemplate")
    f:SetSize(1340, 580)
    f:SetPoint("CENTER", 60, -30)
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ButtonFrameTemplate_HidePortrait then ButtonFrameTemplate_HidePortrait(f) end
    if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
    if ButtonFrameTemplate_HideAttic then ButtonFrameTemplate_HideAttic(f) end
    local title = L["La Taverne - test guild"]
    if f.SetTitle then f:SetTitle(title)
    elseif f.TitleText then f.TitleText:SetText(title) end
    if f.CloseButton then f.CloseButton:SetScript("OnClick", function() f:Hide() end) end
    tinsert(UISpecialFrames, "LaTaverneTestGuildFrame")

    local p = CreateFrame("Frame", nil, f.Inset or f)
    p:SetPoint("TOPLEFT", 8, -8)
    p:SetPoint("BOTTOMRIGHT", -8, 8)

    local message = K.NewLabel(p, "", "GameFontHighlightSmall")
    message:SetPoint("BOTTOMLEFT", 4, 2)
    message:SetPoint("RIGHT", -4, 0)
    message:SetJustifyH("LEFT")
    local function Say(text, isError)
        message:SetText(text and ((isError and "|cffff4040" or "|cff40ff40") .. text .. "|r") or "")
    end

    -- Left column: name and members --------------------------------------------------------
    K.NewLabel(p, L["Guild name"], "GameFontNormal"):SetPoint("TOPLEFT", 4, -4)
    local nameBox = K.NewInput(p, 200, 40)
    nameBox:SetPoint("TOPLEFT", 10, -22)
    local nameSave = K.NewButton(p, L["Rename"], 80)
    nameSave:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    local function SaveName()
        local name = strtrim(nameBox:GetText())
        if name == "" then Say(L["Type a guild name."], true) return end
        ns.db.dev.guildName = name
        nameBox:ClearFocus()
        ns.Alliance:Refresh()
        Say(L["Test guild renamed."])
        f:Refresh()
    end
    nameSave:SetScript("OnClick", SaveName)
    nameBox:SetScript("OnEnterPressed", SaveName)

    K.NewLabel(p, L["Members"], "GameFontNormal"):SetPoint("TOPLEFT", 4, -54)
    local hint = K.NewLabel(p, L["Testers must be listed on both sides to see each other's groups."], "GameFontDisableSmall")
    hint:SetPoint("TOPLEFT", 4, -70)
    hint:SetWidth(400)
    hint:SetJustifyH("LEFT")

    local members = K.NewScrollList(p, 34, function(row, data)
        if not row.init then
            row.init = true
            K.RowBackground(row)
            row.name = K.NewLabel(row, "")
            row.name:SetPoint("TOPLEFT", 6, -3)
            row.info = K.NewLabel(row, "", "GameFontHighlightSmall")
            row.info:SetPoint("TOPLEFT", 6, -18)
            row.remove = K.NewButton(row, L["Remove"], 80)
            row.remove:SetPoint("RIGHT", -4, 0)
            row.remove:SetScript("OnClick", function()
                ns.db.dev.roster[ns.NameKey(row.data.name)] = nil
                f:Refresh()
            end)
        end
        row.data = data
        row.name:SetText(ns.ClassIcon(data.class) .. " " .. K.ClassColored(data.name, data.class)
            .. (data.me and (" |cff808080(" .. L["You"] .. ")|r") or ""))
        local level = data.level and (L["Level %d"]:format(data.level) .. "  ") or ""
        row.info:SetText(data.me and level or (level .. SeenText(data.seen)))
        row.remove:SetShown(not data.me)
    end)
    members:SetPoint("TOPLEFT", 0, -96)
    members:SetSize(400, 34 * 7)

    local addBox = K.NewInput(p, 170, 60)
    addBox:SetPoint("TOPLEFT", 10, -344)
    local addButton = K.NewButton(p, L["Add"], 70)
    addButton:SetPoint("LEFT", addBox, "RIGHT", 6, 0)
    local addTarget = K.NewButton(p, L["Add my target"], 120)
    addTarget:SetPoint("LEFT", addButton, "RIGHT", 4, 0)
    local function AddMember(name)
        name = strtrim(name or "")
        if not name:find("%S+ %S+") then Say(L["Type the full name: Firstname Lastname."], true) return end
        if ns.IsMe(name) then Say(L["You're always in the test guild."], true) return end
        ns.db.dev.roster[ns.NameKey(name)] = ns.db.dev.roster[ns.NameKey(name)] or { name = name }
        ns.Groups:Resync()
        addBox:SetText("")
        Say(L["%s added to the test guild."]:format(name))
        f:Refresh()
    end
    addButton:SetScript("OnClick", function() AddMember(addBox:GetText()) end)
    K.SetPlaceholder(addBox, L["Firstname Lastname"])
    addBox:SetScript("OnEnterPressed", function() AddMember(addBox:GetText()) end)
    addTarget:SetScript("OnClick", function()
        if not UnitIsPlayer("target") then Say(L["Target a player first."], true) return end
        AddMember(ns.FullName("target"))
    end)

    local clearButton = K.NewButton(p, L["Remove everyone"], 180)
    clearButton:SetPoint("TOPLEFT", 10, -376)
    clearButton:SetScript("OnClick", function()
        wipe(ns.db.dev.roster)
        Say(L["Only you are left in the test guild."])
        f:Refresh()
    end)

    -- Allied testers seen this session
    K.NewLabel(p, L["Allied testers seen"], "GameFontNormal"):SetPoint("TOPLEFT", 4, -418)
    -- Vouching with 2 PCs: the only member of my test guild online is me, and nobody answers
    -- about themselves. This lets me answer questions about me, to test both answers.
    local VOUCH_SELF = {
        { key = nil, text = L["Stay quiet (normal)"] },
        { key = "yes", text = L["Answer: yes, in my guild"] },
        { key = "no", text = L["Answer: no, not in my guild"] },
    }
    local vouchSelf = ns.NewDropdown(p)
    vouchSelf:SetPoint("TOPLEFT", 250, -412)
    vouchSelf:SetWidth(150)
    vouchSelf:SetupMenu(function(_, root)
        root:CreateTitle(L["Questions about me"])
        for _, mode in ipairs(VOUCH_SELF) do
            root:CreateRadio(mode.text,
                function() return ns.db.dev.vouchSelf == mode.key end,
                function() ns.db.dev.vouchSelf = mode.key end)
        end
    end)
    vouchSelf:SetScript("OnEnter", function(self)
        K.ShowTooltip(self, { L["Questions about me"],
            L["Allied testers ask whether you're in your test guild. Normally only another member online answers, never you. With 2 PCs there's nobody else: pick an answer here to test it."] })
    end)
    vouchSelf:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local vouchLabel = K.NewLabel(p, L["Questions about me"], "GameFontHighlightSmall")
    vouchLabel:SetPoint("RIGHT", vouchSelf, "LEFT", -6, 0)
    local alliesText = K.NewLabel(p, "", "GameFontHighlightSmall")
    alliesText:SetPoint("TOPLEFT", 8, -436)
    alliesText:SetWidth(400)
    alliesText:SetJustifyH("LEFT")

    -- Third column: settings, fakes, leaving -------------------------------------------------
    local side = CreateFrame("Frame", nil, p)
    side:SetPoint("TOPRIGHT", 0, 0)
    side:SetPoint("BOTTOMRIGHT", 0, 40)
    side:SetWidth(300)
    local sy = -4
    local function SideTitle(text)
        K.NewLabel(side, text, "GameFontNormal"):SetPoint("TOPLEFT", 4, sy)
        sy = sy - 20
    end
    local function SideCheck(text, onClick)
        local cb = K.NewCheckbox(side, text, onClick)
        cb:SetPoint("TOPLEFT", 0, sy)
        cb.Text:SetWidth(260)
        cb.Text:SetJustifyH("LEFT")
        sy = sy - 34
        return cb
    end
    local function SideButton(text, tip, onClick)
        local b = K.NewButton(side, text, 290, 22)
        b:SetPoint("TOPLEFT", 4, sy)
        if tip then K.WithTooltip(b, { text, tip }) end
        b:SetScript("OnClick", onClick)
        sy = sy - 26
        return b
    end
    -- An input and its button on one line: run(text) says what happened (nil: nothing).
    local function SideInput(placeholder, buttonText, tip, run)
        local box = K.NewInput(side, 190, 80)
        box:SetPoint("TOPLEFT", 10, sy)
        K.SetPlaceholder(box, placeholder)
        local b = K.NewButton(side, buttonText, 88, 22)
        b:SetPoint("LEFT", box, "RIGHT", 6, 0)
        if tip then K.WithTooltip(b, { buttonText, tip }) end
        local function Go()
            local said, isError = run(strtrim(box:GetText() or ""))
            if said then Say(said, isError) end
            box:ClearFocus()
        end
        b:SetScript("OnClick", Go)
        box:SetScript("OnEnterPressed", Go)
        sy = sy - 28
        return box
    end

    SideTitle(L["Settings"])
    local gameChat = SideCheck(L["Also show the test guild chat in the game's chat windows (only you see it)"], function(self)
        ns.db.dev.gameChat = self:GetChecked() and true or false
    end)
    local lynxFast = SideCheck(L["Lynx: short pauses (to see all its moves quickly)"], function(self)
        ns.Lynx:SetFast(self:GetChecked())
    end)

    sy = sy - 6
    SideTitle(L["Fakes"])
    local fakeRunners = SideButton("", L["Two made-up players inviting, one on +1 and inv, one on +2 (auto-invite page)."], function()
        ns.Invites:FakeRunners(not ns.Invites:HasFakeRunners())
        f:Refresh()
    end)
    local fakeInvite = SideButton("", L["A made-up leader's group invites you: the chat line, the sound and the invitation card, as for a real one. No party invite comes. Accepting still does what it does for a real one: your own group is removed if you're alone in it, and your availability ends."], function()
        ns.Groups:FakeInvitation(not ns.Groups:HasFakeInvitation())
        f:Refresh()
    end)
    SideInput(L["Size [title]"], L["Fake group"], L["A made-up open group of that size (2 to 40), with that title if given. Again with the same size, or 0, removes it."], function(text)
        local size, title = text:match("^(%d+)%s*(.-)$")
        local ok, shown = ns.Groups:FakeGroup(tonumber(size), title ~= "" and title or nil)
        if not ok then return L["Type a size from 2 to 40, then a title if you want."], true end
        return shown and L["Fake group shown in Groups."] or L["Fake group removed."]
    end)
    SideInput(L["Firstname Lastname: text"], L["Say"], L["A test guild member without La Taverne says a line: the guild relay passes it on to the allied test guilds."], function(text)
        local name, line = text:match("^([^:]+):%s*(.+)$")
        if not name or not ns.AllyChat:SendFakeMemberLine(name, line) then
            return L["Type: Firstname Lastname: text (not your own name)."], true
        end
    end)
    SideInput(L["Firstname Lastname"], L["Walk"], L["A test guild member without La Taverne shares their place through OpenMap, walking around you: the guild relay passes it on. Again to stop."], function(text)
        local ok, started = ns.Relay:FakeWalk(text)
        if not ok then return L["Type a full name (not yours), outside instances."], true end
        return (started and L["Walking around you: %s"] or L["Stopped: %s"]):format(text)
    end)
    SideButton(L["Availability ends in 5 min"], L["Shows the availability expiry popup within a few seconds (be available first)."], function()
        if ns.Players:DevExpireSoon() then
            Say(L["Availability now ends in 5 min: the popup shows within a few seconds."])
        else
            Say(L["Become available first, then try again."], true)
        end
    end)
    local plannedSync = SideButton("", nil, function()
        ns.Schedule:Sync(true)
        Say(L["Asked for missing planned groups."])
    end)
    plannedSync:SetScript("OnEnter", function(self)
        local st = ns.Schedule:Stats()
        K.ShowTooltip(self, { L["Planned groups"],
            L["Held: %d (mine %d, not confirmed %d, cancelled %d). My sign-ups not acknowledged: %d."]:format(
                st.held, st.mine, st.unconfirmed, st.cancelled, st.unacked),
            L["Click: send what this character holds; players with a newer or missing planned group answer (the check made 2 min after login)."] })
    end)
    plannedSync:SetScript("OnLeave", function() GameTooltip:Hide() end)

    local leave = K.NewButton(side, L["Leave test mode"], 160, 24)
    leave:SetPoint("BOTTOMLEFT", 4, 4)
    leave:SetScript("OnClick", function() ns.SetSandbox(false) end)
    local leaveHint = K.NewLabel(side, L["To come back: /taverne testguild"], "GameFontDisableSmall")
    leaveHint:SetPoint("LEFT", leave, "RIGHT", 8, 0)

    -- Right column: guild info and chat ------------------------------------------------------
    local RIGHT = 440
    K.NewLabel(p, L["Guild Info"], "GameFontNormal"):SetPoint("TOPLEFT", RIGHT, -4)
    local info = K.NewTextArea(p, 440, 96)
    info:SetPoint("TOPLEFT", RIGHT, -22)
    local infoSave = K.NewButton(p, L["Save"], 100)
    infoSave:SetPoint("TOPLEFT", info, "TOPRIGHT", 6, 0)
    infoSave:SetScript("OnClick", function()
        ns.db.dev.infoText = info.edit:GetText()
        info.edit:ClearFocus()
        ns.Alliance:Refresh()
        Say(L["Guild Info saved."])
        f:Refresh()
    end)
    local allianceText = K.NewLabel(p, "", "GameFontHighlightSmall")
    allianceText:SetPoint("TOPLEFT", RIGHT, -122)
    allianceText:SetPoint("RIGHT", side, "LEFT", -12, 0)
    allianceText:SetJustifyH("LEFT")

    -- The test guild's own hidden channel (LT:t line): testers of one test guild share it.
    local testKeyButton = K.NewButton(p, L["New debug channel"], 220)
    testKeyButton:SetPoint("TOPLEFT", RIGHT, -140)
    testKeyButton:SetScript("OnClick", function()
        ns.db.dev.infoText = ns.Alliance.WithNewTestKey(ns.db.dev.infoText)
        info.edit:ClearFocus()
        ns.Alliance:Refresh()
        Say(L["New debug channel made. Copy the Guild Info (LT:t line) to the other testers of this test guild."])
        f:Refresh()
    end)
    local testKeyText = K.NewLabel(p, "", "GameFontHighlightSmall")
    testKeyText:SetPoint("LEFT", testKeyButton, "RIGHT", 10, 0)
    testKeyText:SetPoint("RIGHT", side, "LEFT", -12, 0)
    testKeyText:SetJustifyH("LEFT")

    K.NewLabel(p, L["Guild chat"], "GameFontNormal"):SetPoint("TOPLEFT", RIGHT, -172)
    local chatBg = CreateFrame("Frame", nil, p, "BackdropTemplate")
    chatBg:SetPoint("TOPLEFT", RIGHT, -190)
    -- Room under the chat for the input and its 2-line hint, above the status line.
    chatBg:SetPoint("BOTTOM", 0, 96)
    chatBg:SetPoint("RIGHT", side, "LEFT", -12, 0)
    if chatBg.SetBackdrop then
        chatBg:SetBackdrop({
            bgFile = "Interface\\Buttons\\WHITE8x8",
            edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        chatBg:SetBackdropColor(0, 0, 0, 0.5)
        chatBg:SetBackdropBorderColor(0.5, 0.5, 0.5, 1)
    end
    local chat = CreateFrame("ScrollingMessageFrame", nil, chatBg)
    chat:SetPoint("TOPLEFT", 8, -6)
    chat:SetPoint("BOTTOMRIGHT", -8, 6)
    chat:SetFontObject(ChatFontNormal)
    chat:SetJustifyH("LEFT")
    chat:SetFading(false)
    chat:SetMaxLines(CHAT_MAX)
    chat:SetHyperlinksEnabled(true)
    chat:EnableMouseWheel(true)
    chat:SetScript("OnMouseWheel", function(self, delta)
        if delta > 0 then self:ScrollUp() else self:ScrollDown() end
    end)
    f.chat = chat
    for _, line in ipairs(chatLines) do
        local ci = ChatTypeInfo and ChatTypeInfo.GUILD
        chat:AddMessage(FormatChat(line), ci and ci.r or 0.25, ci and ci.g or 1, ci and ci.b or 0.25)
    end

    local chatInput = K.NewInput(p, 290, 255)
    chatInput:SetPoint("TOPLEFT", chatBg, "BOTTOMLEFT", 6, -6)
    local send = K.NewButton(p, L["Send"], 90)
    send:SetPoint("LEFT", chatInput, "RIGHT", 6, 0)
    local function Send()
        if ns.AllyChat:SendTestGuildChat(chatInput:GetText()) then chatInput:SetText("") end
    end
    send:SetScript("OnClick", Send)
    chatInput:SetScript("OnEnterPressed", Send)
    local ping = K.NewButton(p, L["Ping testers"], 150)
    ping:SetPoint("LEFT", send, "RIGHT", 6, 0)
    ping:SetScript("OnClick", function()
        local sent = ns.Comm:Send("DEV_PING", { text = "ping" })
        MockGuild:AddSystem(sent and L["Ping sent: testers running La Taverne answer."] or L["Debug channel not ready yet."])
    end)
    local chatHint = K.NewLabel(p, L["Stands in for guild chat: goes to the test guild and the allied test guilds. Your normal /g still goes to your real guild."], "GameFontDisableSmall")
    chatHint:SetPoint("TOPLEFT", chatInput, "BOTTOMLEFT", -6, -4)
    chatHint:SetPoint("RIGHT", side, "LEFT", -12, 0)
    chatHint:SetJustifyH("LEFT")

    local statusHolder = CreateFrame("Frame", nil, p)
    statusHolder:SetPoint("BOTTOMLEFT", message, "TOPLEFT", 0, 4)
    statusHolder:SetPoint("RIGHT", -4, 0)
    statusHolder:SetHeight(14)
    statusHolder:EnableMouse(true)
    statusHolder:SetScript("OnEnter", function(self)
        K.ShowTooltip(self, {
            L["Hidden channels"],
            L["Debug channel: replaces the guild for your test guild (groups, invitations, guild chat). Made from the LT:t line."],
            L["Guild Alliance channel: talks with the allied guilds, in debug mode and for real. Made from the LT:k key that the Alliance Setup page saves."],
        })
    end)
    statusHolder:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local statusText = K.NewLabel(statusHolder, "", "GameFontHighlightSmall")
    statusText:SetAllPoints()
    statusText:SetJustifyH("LEFT")

    function f:Refresh()
        gameChat:SetChecked(ns.db.dev.gameChat)
        lynxFast:SetChecked(ns.db.dev.lynxFast)
        fakeRunners:SetText(ns.Invites:HasFakeRunners() and L["Remove the fake inviters"] or L["Fake others inviting"])
        fakeInvite:SetText(ns.Groups:HasFakeInvitation() and L["Remove the fake invitation"] or L["Fake an invitation"])
        plannedSync:SetText(L["Ask for missing planned groups (%d held)"]:format(ns.Schedule:Stats().held))
        if not nameBox:HasFocus() then nameBox:SetText(ns.db.dev.guildName or "") end
        if not info.edit:HasFocus() then info.edit:SetText(ns.db.dev.infoText or "") end

        local list = {}
        local _, myClass = UnitClass("player")
        list[1] = { name = ns.FullName("player"), class = myClass, level = UnitLevel("player"), me = true }
        local others = {}
        for _, entry in pairs(ns.db.dev.roster) do others[#others + 1] = entry end
        table.sort(others, function(a, b) return a.name < b.name end)
        for _, entry in ipairs(others) do list[#list + 1] = entry end
        K.SetListData(members, list)

        local names = {}
        for name, a in pairs(allies) do
            local state = ns.Vouch and ns.Vouch:Describe(name)
            names[#names + 1] = name .. " |cff808080(" .. tostring(a.guild) .. ", " .. K.Ago(a.time) .. ")|r"
                .. (state and ("  " .. state) or "")

        end
        table.sort(names)
        if vouchSelf.GenerateMenu then vouchSelf:GenerateMenu() end
        alliesText:SetText(#names > 0 and table.concat(names, "\n") or ("|cff808080" .. L["nobody yet"] .. "|r"))

        local guilds = {}
        for _, entry in ipairs(ns.Alliance:GetGuilds()) do
            if not ns.Guild:IsMyGuild(entry.name) then guilds[#guilds + 1] = entry.name .. " [" .. entry.tag .. "]" end
        end
        if ns.Alliance:IsActive() then
            allianceText:SetText("|cff40ff40" .. L["Allied with: %s"]:format(table.concat(guilds, ", ")) .. "|r")
        else
            allianceText:SetText("|cff808080" .. L["No Guild Alliance: set it up on the Setup tab, or type LT: lines here."] .. "|r")
        end

        if ns.Alliance:GetTestKey() then
            testKeyText:SetText(L["Debug channel: on (LT:t line). Testers of this test guild need the same line."])
        else
            testKeyText:SetText("|cffff9900" .. L["No debug channel yet: click New debug channel, or paste another tester's LT:t line in the Guild Info."] .. "|r")
        end

        local function yes(v) return v and ("|cff40ff40" .. L["ready"] .. "|r") or ("|cffff4040" .. L["not ready"] .. "|r") end
        local s = ns.Comm.stats
        local parts = {
            L["Debug channel"] .. ": " .. (ns.Alliance:GetTestKey() and yes(ns.Comm:IsReady()) or ("|cff808080" .. L["off"] .. "|r")),
            L["Guild Alliance channel"] .. ": " .. (ns.Alliance:IsActive() and yes(ns.Comm:IsAllyReady()) or ("|cff808080" .. L["off"] .. "|r")),
            L["Messages sent %d, received %d, ignored %d"]:format(s.sent, s.received, s.rejected),
        }
        statusText:SetText(table.concat(parts, "    "))
    end

    f:SetScript("OnShow", function(self)
        self:Refresh()
        self.ticker = C_Timer.NewTicker(2, function() if self:IsShown() then self:Refresh() end end)
    end)
    f:SetScript("OnHide", function(self)
        if self.ticker then self.ticker:Cancel() self.ticker = nil end
    end)
    f:Hide()
    return f
end

function MockGuild:Toggle()
    K = K or ns.UIKit
    if not window then window = BuildWindow() end
    window:SetShown(not window:IsShown())
end

-- Message log window (Debug tab, /taverne msglog): Refresh reads it again, Clear starts over.
-- Two filters, Types and Senders: what's unticked is left out of the lines (saved). Auto-refresh:
-- read again every 2 seconds (saved).
local function MsgLogText()
    return ns.Comm:LogText(ns.db.dev.msgLogHiddenTypes, ns.db.dev.msgLogHiddenSenders)
end

local function CountHidden(set)
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    return n
end

-- One filter's menu: Show all, Hide all, then a checkbox per key (with its number of lines).
-- Keys hidden earlier and not in the log now are still listed, to show them again.
local function FilterMenu(root, title, hidden, counts, labels, tips)
    local keys = {}
    for key in pairs(counts) do keys[#keys + 1] = key end
    for key in pairs(hidden) do if not counts[key] then keys[#keys + 1] = key end end
    table.sort(keys, function(a, b)
        if labels[a] or labels[b] then return labels[a] ~= nil and labels[b] == nil end
        return a < b
    end)
    root:CreateTitle(title)
    if #keys == 0 then
        root:CreateButton(L["Nothing logged yet"]):SetEnabled(false)
        return
    end
    root:CreateButton(L["Show all"], function() wipe(hidden) ns.ShowMessageLog() end)
    root:CreateButton(L["Hide all"], function()
        for _, key in ipairs(keys) do hidden[key] = true end
        ns.ShowMessageLog()
    end)
    root:CreateDivider()
    for _, key in ipairs(keys) do
        local item = root:CreateCheckbox((labels[key] or key) .. "  |cff808080" .. (counts[key] or 0) .. "|r",
            function() return not hidden[key] end,
            function()
                hidden[key] = not hidden[key] or nil
                ns.ShowMessageLog()
            end)
        if tips[key] then
            item:SetTooltip(function(tooltip)
                tooltip:SetText(labels[key] or key)
                tooltip:AddLine(tips[key], 1, 1, 1, true)
            end)
        end
    end
end

local function TypesMenu(_, root)
    local kinds = ns.Comm:LogCounts()
    FilterMenu(root, L["Message types"], ns.db.dev.msgLogHiddenTypes, kinds,
        { [ns.Comm.LOG_NOTES] = L["Notes"] },
        { [ns.Comm.LOG_NOTES] = L["Lines that aren't a message: a question nobody answered, an error, a player sending a lot."] })
end

local function SendersMenu(_, root)
    local _, who = ns.Comm:LogCounts()
    FilterMenu(root, L["Senders"], ns.db.dev.msgLogHiddenSenders, who,
        { [ns.Comm.LOG_ME] = L["Me (sent)"] },
        { [ns.Comm.LOG_ME] = L["What you send. The others are what you receive, by player."] })
end

function ns.ShowMessageLog()
    local dev = ns.db.dev
    local types, senders = CountHidden(dev.msgLogHiddenTypes), CountHidden(dev.msgLogHiddenSenders)
    local FILTER_TIP = L["Untick what you don't want to see. The counts at the top stay complete, and the text says what's left out. Kept for next time."]
    local hint
    if not ns.Comm:IsLogging() then
        hint = L["Off: tick Recording to start it. Copy with Ctrl+A, Ctrl+C."]
    elseif dev.msgLogAuto then
        hint = L["On: new messages show by themselves. Copy with Ctrl+A, Ctrl+C."]
    else
        hint = L["On: new messages show when you click Refresh. Copy with Ctrl+A, Ctrl+C."]
    end
    ns.TextDialog({
        kind = "msglog",
        title = L["Message log"],
        width = 720,
        hint = hint,
        text = MsgLogText(),
        button = L["Refresh"],
        onButton = function() ns.ShowMessageLog() return false end,
        extra = { text = L["Clear"], fill = function() ns.Comm:ClearLog() return MsgLogText() end },
        menus = {
            { text = types == 0 and L["Types: all"] or L["Types: %d hidden"]:format(types),
              generator = TypesMenu, width = 160, tooltip = { L["Message types"], FILTER_TIP } },
            { text = senders == 0 and L["Senders: all"] or L["Senders: %d hidden"]:format(senders),
              generator = SendersMenu, width = 160, tooltip = { L["Senders"], FILTER_TIP } },
        },
        checks = {
            -- Recording: on or off right now (the ticked box says it), first.
            {
                text = L["Recording"], checked = ns.Comm:IsLogging(),
                onClick = function(on)
                    ns.Comm:SetLogging(on)
                    ns.ShowMessageLog()
                end,
                tooltip = { L["Recording"], L["Ticked: the log records now (the last 300 lines, in memory). Unticked: stopped; starting it again starts a new log."] },
            },
            {
                text = L["Always record"], checked = dev.msgLogAlways,
                onClick = function(on)
                    dev.msgLogAlways = on
                    if on and not ns.Comm:IsLogging() then ns.Comm:SetLogging(true) end
                    ns.ShowMessageLog()
                end,
                tooltip = { L["Always record"], L["The log starts on its own at every login and after a /reload (this choice is kept). You get the first messages after logging in, and when something goes wrong the log is already there to copy. It only keeps the last 300 lines, in memory: it costs next to nothing."] },
            },
        },
        -- Auto-refresh: at the bottom, next to Refresh.
        buttonCheck = {
            text = L["Auto-refresh"], checked = dev.msgLogAuto,
            onClick = function(on) dev.msgLogAuto = on ns.ShowMessageLog() end,
            tooltip = { L["Auto-refresh"], L["New messages show by themselves, every 2 seconds. It waits while the mouse is over the text, or a moment after a key in it, so you can select and copy."] },
        },
        autoFill = dev.msgLogAuto and MsgLogText or nil,
    })
end
