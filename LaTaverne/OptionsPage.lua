-- The Options page: a list on the left (General, Minimap, then the modules, each with its switch),
-- the page picked on the right: its name, a line on what it is, its settings. Each module's settings
-- come from its own file (ns.RegisterOptions, Core.lua), other addons' included (API.lua). At the
-- bottom, the error report and the version.
-- A module turns on or off at the next reload (Lua can't unload it live): while one differs from
-- what's running, a note and Reload now show under the list.
local ADDON, ns = ...
ns.PerfMark("OptionsPage")
local UI = ns.UI
local L = ns.L
local K = ns.UIKit
local NewPanel, NewPageTitle, NewButton, NewLabel, NewCheckbox = K.NewPanel, K.NewPageTitle, K.NewButton, K.NewLabel, K.NewCheckbox
local NewChoice, NewInfoIcon, NewSectionHeader = K.NewChoice, K.NewInfoIcon, K.NewSectionHeader
local ShowTooltip, WithTooltip, BoxBackdrop = K.ShowTooltip, K.WithTooltip, K.BoxBackdrop
local BINDING = "LATAVERNE_TOGGLE"

local LIST_W, LIST_ROW = 196, 26
local PAGE_X = LIST_W + 20   -- where the page starts, right of the list
local CONTROL_X = 210        -- on a page: labels on the left, their control here
local OPTION_ROW = 30        -- between two rows
local PAGE_WIDTH = 500       -- a page's width, when the game can't say it yet
local ORANGE = "|cffff9900"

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

-- Keyboard shortcuts: click, then press a key. Dark like the game's key binding buttons.
-- binding: its name in Bindings.xml.
-- (a key set in one box leaves the other binding: both boxes show it at once)
local bindBoxes = {}
local function UpdateBindBoxes()
    for _, box in ipairs(bindBoxes) do box:Update() end
end
local function NewBindBox(parent, rowY, binding, title)
    local bind = CreateFrame("Button", nil, parent, "BackdropTemplate")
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
    -- never waits for long: a click anywhere else, Escape, 10 s, or the box hidden (another page
    -- picked, the window closed) stop it.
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

-- What a page's settings are made with -------------------------------------------------------------

-- The kit given to ns.RegisterOptions' build (its functions: Core.lua, MODULES.md). page: the page
-- it's for; each section has its own frame (kit.c), its rows going down from its top.
local function NewKit(page)
    local c = CreateFrame("Frame", nil, page.body)
    c:SetPoint("TOPLEFT", 0, -page.height)
    c:SetPoint("TOPRIGHT", 0, -page.height)
    c:SetHeight(1)
    local y = 0
    local kit = { c = c, CONTROL_X = CONTROL_X, WithTooltip = WithTooltip, NewInfoIcon = NewInfoIcon }
    -- The first title is the page's name, already there: only its info icon is added.
    function kit.Section(text, info)
        local header = page.name
        local parent = page.frame
        if page.titled then
            header, parent = NewSectionHeader(c, text), c
            header:SetPoint("TOPLEFT", 8, y - 10)
            y = y - 42
        end
        page.titled = true
        if info then
            header.info = NewInfoIcon(parent, info)
            header.info:SetPoint("LEFT", header, "RIGHT", 6, 0)
        end
        return header
    end
    -- A subtitle inside the page: small, gold, a thin line after it.
    function kit.Title(text)
        if y < 0 then y = y - 10 end
        local title = NewLabel(c, text, "GameFontNormal")
        title:SetPoint("TOPLEFT", 8, y - 4)
        local line = c:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(1, 0.82, 0, 0.25)
        line:SetHeight(1)
        line:SetPoint("LEFT", title, "RIGHT", 8, 0)
        line:SetPoint("RIGHT", -8, 0)
        y = y - 26
        return title
    end
    function kit.Row(label)
        local rowY = y
        if label then NewLabel(c, label):SetPoint("TOPLEFT", 16, rowY - 4) end
        y = y - OPTION_ROW
        return rowY
    end
    -- A grey line under the last box, lined up with its text (x: from the left, for another place).
    function kit.Note(text, x)
        x = x or 44
        local note = NewLabel(c, text, "GameFontDisableSmall")
        note:SetPoint("TOPLEFT", x, y - 1)
        note:SetWidth(page.width - x - 8)
        note:SetJustifyH("LEFT")
        y = y - math.max(12, note:GetStringHeight() or 0) - 7
        return note
    end
    function kit.Shift(dy) y = y + dy end
    function kit.Label(text, font) return NewLabel(c, text, font) end
    function kit.OnRefresh(fn) page.refreshers[#page.refreshers + 1] = fn end
    -- A checkbox (on a row of its own unless rowY is given; x: from the left). set(on).
    function kit.Check(text, tooltip, get, set, rowY, x)
        rowY = rowY or kit.Row()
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
    -- title: its tooltip's, when the label is a short one.
    function kit.BindBox(label, binding, title)
        local box = NewBindBox(c, kit.Row(label), binding, title or label)
        kit.OnRefresh(function() box:Update() end)
        return box
    end
    -- The section is done: the next one goes under it.
    function kit.Done()
        c:SetHeight(math.max(1, -y))
        page.height = page.height - y
    end
    return kit
end

-- General and Minimap ------------------------------------------------------------------------------

local SCALES = { 0.8, 0.9, 1, 1.1, 1.2, 1.3 }

local function GeneralPage(S)
    S.Title(L["Window"])
    S.BindBox(L["Shortcut to open"], BINDING, L["Shortcut to open La Taverne"])
    -- Window size, and back to the middle of the screen.
    local scales = {}
    for _, n in ipairs(SCALES) do scales[#scales + 1] = { text = format("%d %%", math.floor(n * 100 + 0.5)), value = n } end
    local scale = S.Choice(S.Row(L["Size"]), 110, scales, function() return ns.db.scale or 1 end, function(n) UI:SetScale(n) end)
    local recenter = NewButton(S.c, L["Recenter"], 120)
    recenter:SetPoint("LEFT", scale, "RIGHT", 10, 0)
    recenter:SetScript("OnClick", function() UI:ResetPosition() end)
    -- The little lynx at the top of the window (on unless turned off).
    S.Check(L["Show the lynx at the top of the window"], { L["Show the lynx at the top of the window"],
        L["A little lynx lives in the band at the top of the window: it sits, looks at you, licks a paw, and wanders now and then."],
        L["Just for fun: it changes nothing else."] },
        function() return ns.db.lynx ~= false end, function(on) ns.Lynx:SetEnabled(on) end)

    S.Title(L["Messages and names"])
    -- Which chat window gets La Taverne's lines. With Chattynator: greyed, and where to choose instead.
    local chatty = ns.UsingChattynator()
    local chatWindow = S.Choice(S.Row(L["La Taverne messages in"]), 180, ChatWindowChoices,
        function() return ns.ChatWindow() and ns.db.chatWindow or 0 end,
        function(i)
            ns.db.chatWindow = i ~= 0 and i or nil
            ns.Print(L["La Taverne messages show here."])
        end,
        { L["La Taverne messages in"], L["New groups, join requests, invitations... Chat windows you made yourself are listed too."] })
    if chatty then
        chatWindow:SetEnabled(false)
        chatWindow.text:SetFontObject("GameFontDisable")
        chatWindow.arrow:SetDesaturated(true)
        local info = NewInfoIcon(S.c, { L["La Taverne messages in"],
            L["Chattynator is installed: its tabs choose what they show. To get La Taverne's lines in a tab, right-click the tab, Tab Settings, then Add-ons: tick La Taverne. Untick it in the other tabs to see them only there."] })
        info:SetPoint("LEFT", chatWindow, "RIGHT", 8, 0)
        S.Note(L["Set in Chattynator's tabs"], CONTROL_X + 4)
    end
    -- Names in the other languages (one switch per language, not the client's own).
    for _, lang in ipairs(ns.OtherDungeonLanguages()) do
        local text = format(L["Also show names in %s: dungeons and recipes"], L[lang.name])
        S.Check(text, { text,
            L["Dungeons: that name too when you hover one (lists, group titles, players)."],
            L["Recipes: found by that name too in Professions, shown in gray."],
            L["Handy with players who use the game in another language."] },
            function() return (ns.db.dungeonLanguages or {})[lang.key] == true end, function(on)
                ns.db.dungeonLanguages = ns.db.dungeonLanguages or {}
                ns.db.dungeonLanguages[lang.key] = on or nil
                UI:Refresh() -- (the names shown elsewhere on this page, if any)
            end)
    end

    S.Title(L["Guild"])
    -- The guild relay (Relay.lua): may I pass on my guild's chat and positions for the members
    -- without La Taverne? Turning it off asks first (how many others can still relay). My state
    -- on the right.
    local relayUI = {}
    relayUI.help = NewCheckbox(S.c, L["Help relay for my guild"], function(self)
        if self:GetChecked() then
            ns.Relay:SetHelp(true)
        elseif not ns.Alliance:IsActive() then
            ns.Relay:SetHelp(false)
        else
            self:SetChecked(true) -- until the popup is answered
            ns.Relay:AskToStop(function()
                ns.Relay:SetHelp(false)
                UI:Refresh()
            end)
        end
    end)
    relayUI.help:SetPoint("TOPLEFT", 12, S.Row() + 2)
    WithTooltip(relayUI.help, { L["Help relay for my guild"],
        L["Your guildmates who don't run La Taverne can't share anything with the allied guilds themselves. One La Taverne player of the guild does it for them: the relay, picked on its own among those who help (in a city first, never in a dungeon or raid)."],
        L["For example their guild chat lines (Shared guild chat) and their map positions (Map), for the allied guilds' La Taverne players. Nothing is written in the real guild chat."],
        L["A few small messages a minute, on their own channel."],
        L["Ready: you take over when your guild needs a relay."],
        L["In a city first, then in the world, then those who fought recently."],
        L["Paused: in a dungeon or raid, or something else stops it (the reason in brackets)."] })
    -- Right after the checkbox's label: "Help relay for my guild: Ready (world)".
    local helpLabel = relayUI.help.Text or relayUI.help.text
    relayUI.state = NewLabel(S.c, "", "GameFontHighlight")
    relayUI.state:SetPoint("LEFT", helpLabel, "RIGHT", 0, 0)
    relayUI.off = NewLabel(S.c, format(L[": %s"], "|cff808080" .. L["Only with a Guild Alliance."] .. "|r"), "GameFontHighlight")
    relayUI.off:SetPoint("LEFT", helpLabel, "RIGHT", 0, 0)
    S.Note(L["Passes on to the allied guilds the chat and positions of members without La Taverne."])
    S.OnRefresh(function()
        local active = ns.Alliance:IsActive()
        relayUI.off:SetShown(not active)
        relayUI.state:SetShown(active)
        relayUI.help:SetChecked(ns.db.relay.help ~= false)
        relayUI.help:SetEnabled(active and (not ns.FeatureOn("chat") or ns.AllyChat.Enabled()))
        relayUI.state:SetText(active and format(L[": %s"], ns.Relay:MyStateShort()) or "")
    end)

    S.Title(L["What's new and tutorial"])
    -- After an update with something big: its headlines in a small window (WhatsNew.lua).
    S.Check(L["Show what's new after an update"], { L["Show what's new after an update"],
        L["A small window with the headlines, the first time you log in after an update that brings something big. Not for fixes. The What's new button shows it again."] },
        function() return ns.db.whatsNew ~= false end, function(on) ns.db.whatsNew = on end)
    -- Under it, side by side, as wide as the wider text: those headlines again, the tutorial again.
    local buttons, width, rowY = {}, 120, S.Row()
    local function AddButton(text, tip, onClick)
        local b = NewButton(S.c, text)
        b:SetScript("OnClick", onClick)
        WithTooltip(b, { text, tip })
        width = math.max(width, (b:GetFontString():GetStringWidth() or 0) + 40)
        buttons[#buttons + 1] = b
    end
    if ns.WhatsNew:HasAny() then
        AddButton(L["What's new"], L["The headlines of the last big update."], function() ns.WhatsNew:ShowLatest() end)
    end
    AddButton(L["Replay the tutorial"], L["Shows the tutorial again from the start."], function() ns.Tutorial:Reset() end)
    for i, b in ipairs(buttons) do
        b:SetWidth(width)
        b:SetPoint("TOPLEFT", 16 + (i - 1) * (width + 8), rowY - 2) -- (16: where the checkbox's square is drawn)
    end
end

local function MinimapPage(S)
    S.Check(L["Show the minimap button"], nil, function() return not ns.db.minimap.hide end, function(on)
        ns.db.minimap.hide = not on
        local icon = LibStub("LibDBIcon-1.0")
        if on then icon:Show(ADDON) else icon:Hide(ADDON) end
    end)
    -- The game's add-on drawer by the minimap (only when the game has one: its row stays, empty).
    local drawer = S.Check(L["Show in the add-on drawer"], { L["Show in the add-on drawer"],
        L["The game's button by the minimap that lists your add-ons."] },
        function() return ns.db.inDrawer ~= false end, function(on) ns.Minimap:SetInDrawer(on) end)
    S.OnRefresh(function() drawer:SetShown(ns.Minimap:HasDrawer()) end)
    S.Check(L["Glow and count on the button when something waits for you"], { L["Glow and count on the button when something waits for you"],
        L["Someone asks to join your group, or a group invites you. Opening the page that shows it stops the glow."] },
        function() return ns.db.minimapGlow ~= false end, function(on)
            ns.db.minimapGlow = on
            if ns.Minimap.Update then ns.Minimap.Update() end
        end)
end

-- The list -----------------------------------------------------------------------------------------

-- Its lines: { key, name, text, build } for General and Minimap, a title, then the modules by name
-- (in the player's language): { key, name, text, module = true }.
local MODULES_TITLE = { title = L["Modules"] }
local function ListItems()
    local items = {
        { key = "#general", name = L["General"], text = L["The window, the messages and your guild."], build = GeneralPage },
        { key = "#minimap", name = L["Minimap"], text = L["La Taverne's button by the minimap."], build = MinimapPage },
        MODULES_TITLE,
    }
    local modules = {}
    for _, key in ipairs(ns.FEATURES) do
        local info = ns.FEATURE_INFO[key]
        modules[#modules + 1] = { key = key, name = L[info.name] or key, module = true,
            -- (another addon's module: "from MyAddon" after its line)
            text = L[info.text] .. (info.addon and ("  |cff8fb8e8" .. format(L["from %s"], info.addon) .. "|r") or "") }
    end
    table.sort(modules, function(a, b) return a.name < b.name end)
    for _, item in ipairs(modules) do items[#items + 1] = item end
    return items
end

-- Differs from what's running: it changes at the next reload.
local function Changes(key) return ns.FeatureSaved(key) ~= ns.FeatureOn(key) end

local function InitListRow(p, row, item)
    if not row.init then
        row.init = true
        row.title = NewLabel(row, "", "GameFontNormal")
        row.title:SetPoint("LEFT", 4, -2)
        row.line = row:CreateTexture(nil, "ARTWORK")
        row.line:SetColorTexture(1, 0.82, 0, 0.25)
        row.line:SetHeight(1)
        row.line:SetPoint("LEFT", row.title, "RIGHT", 8, 0)
        row.line:SetPoint("RIGHT", -4, 0)
        -- (the rows of the Professions list)
        local body = CreateFrame("Frame", nil, row)
        row.body = body
        body:SetAllPoints()
        K.RowBackground(body)
        body.glow = body:CreateTexture(nil, "BACKGROUND", nil, 1)
        body.glow:SetAllPoints()
        body.glow:SetColorTexture(1, 0.82, 0, 0.18)
        body.hover = body:CreateTexture(nil, "HIGHLIGHT")
        body.hover:SetAllPoints()
        body.hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        body.hover:SetBlendMode("ADD")
        body.hover:SetAlpha(0.6)
        body.name = NewLabel(body, "")
        body.name:SetJustifyH("LEFT")
        body.name:SetWordWrap(false)
        body.mark = NewLabel(body, ORANGE .. "*|r", "GameFontNormalLarge")
        body.mark:SetPoint("RIGHT", -6, -3)
        body.check = NewCheckbox(body, "", function(self)
            local key = self:GetParent().item.key
            ns.SetFeature(key, self:GetChecked())
            p:OpenPage(key)
        end)
        body.check:SetSize(24, 24)
        body.check:SetPoint("LEFT", 2, 0)
        body:EnableMouse(true)
        body:SetScript("OnMouseUp", function(self) p:OpenPage(self.item.key) end)
        -- One tooltip for the whole row, its checkbox included: it doesn't blink between them.
        local function Show()
            if GameTooltip:IsShown() and GameTooltip:GetOwner() == body then return end
            local it = body.item
            ShowTooltip(body, { it.name, it.text, it.module and Changes(it.key) and (ORANGE .. L["Changes at the next reload."] .. "|r") or nil })
        end
        local function Hide() if not body:IsMouseOver() then GameTooltip:Hide() end end
        for _, w in ipairs({ body, body.check }) do
            w:SetScript("OnEnter", Show)
            w:SetScript("OnLeave", Hide)
        end
    end
    local title = item.title ~= nil
    row.title:SetShown(title)
    row.line:SetShown(title)
    row.body:SetShown(not title)
    if title then
        row.title:SetText(item.title)
        return
    end
    local body = row.body
    body.item = item
    local on = not item.module or ns.FeatureSaved(item.key)
    body.name:SetText(on and item.name or ("|cff808080" .. item.name .. "|r"))
    body.name:SetPoint("LEFT", item.module and 28 or 8, 0)
    body.name:SetPoint("RIGHT", -18, 0)
    body.check:SetShown(item.module and true or false)
    body.check:SetChecked(on)
    body.mark:SetShown(item.module and Changes(item.key) or false)
    body.glow:SetShown(p.page == item.key)
end

-- A page -------------------------------------------------------------------------------------------

-- A module with no section of its own, or whose section says so (ownPage): where its settings are, with a button there; nothing when
-- it has no tab either.
local function OwnPage(S, key, page)
    local tab
    for _, spec in ipairs(ns.ActiveParts(ns.tabs)) do
        if spec.feature == key and not spec.tool and not tab then tab = spec end
    end
    if not tab then return end
    S.Row(L["Its settings are on its own page."])
    local open = NewButton(S.c, format(L["Open %s"], L[tab.label]), 140)
    open:SetWidth(math.max(140, (open:GetFontString():GetStringWidth() or 0) + 40))
    open:SetPoint("TOPLEFT", 16, S.Row() + 2)
    open:SetScript("OnClick", function() UI:ShowSection(tab.key) end)
    -- (greyed while its tab doesn't show, with why beside it)
    local why = S.Label("", "GameFontDisableSmall")
    why:SetPoint("LEFT", open, "RIGHT", 10, 0)
    S.OnRefresh(function()
        local can = UI:CanOpen(tab.key)
        open:SetEnabled(can)
        why:SetText(can and "" or not ns.Guild:InGuild() and L["Only in a guild."]
            or key == "recruiting" and L["Only with a Guild Alliance."]
            or key == "autoinvite" and L["Turned off by your officers for your rank."] or "")
    end)
    page.why = why
    return open
end

-- Built the first time it's shown: the name, a grey line, a note on the next reload, the settings.
local function BuildPage(scroll, item)
    local width = scroll:GetWidth() or 0
    if width < 200 then width = PAGE_WIDTH end
    local frame = CreateFrame("Frame", nil, scroll)
    frame:SetSize(width, 1)
    local page = { frame = frame, item = item, width = width, height = 0, refreshers = {} }
    page.name = NewLabel(frame, item.name, K.SECTION_FONT)
    page.name:SetPoint("TOPLEFT", 8, -2)
    local text = NewLabel(frame, item.text, "GameFontDisableSmall")
    text:SetPoint("TOPLEFT", 8, -22)
    text:SetWidth(width - 16)
    text:SetJustifyH("LEFT")
    page.top = 22 + math.max(12, text:GetStringHeight() or 0) + 12
    page.note = NewLabel(frame, "")
    page.note:SetPoint("TOPLEFT", 8, -page.top)
    page.note:SetWidth(width - 16)
    page.note:SetJustifyH("LEFT")
    page.body = CreateFrame("Frame", nil, frame)
    local function Section(build, ...)
        local kit = NewKit(page)
        -- (another addon's error doesn't take the page with it)
        local ok, err = pcall(build, kit, ...)
        if not ok then geterrorhandler()(err) end
        kit.Done()
    end
    if item.build then
        page.titled = true
        Section(item.build)
    elseif ns.FeatureOn(item.key) then
        local any, own = false, false
        for _, spec in ipairs(ns.ActiveParts(ns.optionSections)) do
            if spec.feature == item.key then
                any, own = true, own or spec.ownPage
                Section(spec.build)
            end
        end
        if own or not any then Section(function(S) page.open = OwnPage(S, item.key, page) end) end
    end
    page.body:SetHeight(math.max(1, page.height))
    function page:Refresh()
        local note
        if item.module then
            local on, saved = ns.FeatureOn(item.key), ns.FeatureSaved(item.key)
            if on and not saved then note = L["Turned off at the next reload."]
            elseif saved and not on then note = L["Turned on at the next reload: its settings will show here."]
            elseif not on then note = L["This module is off. Tick it in the list to turn it on."] end
        end
        self.note:SetText(note and (ORANGE .. note .. "|r") or "")
        self.note:SetShown(note ~= nil)
        local top = self.top + (note and math.max(14, self.note:GetStringHeight() or 0) + 12 or 0)
        self.body:SetPoint("TOPLEFT", 0, -top)
        self.body:SetPoint("TOPRIGHT", 0, -top)
        self.frame:SetHeight(top + self.height + 8)
        for _, fn in ipairs(self.refreshers) do fn() end
    end
    return page
end

function ns.BuildOptionsPanel()
    local p = NewPanel()
    NewPageTitle(p, L["Options"])
    p.page = "#general"
    p.pages = {}
    local items = ListItems()

    p.list = K.NewScrollList(p, LIST_ROW, function(row, item) InitListRow(p, row, item) end)
    p.list:SetPoint("TOPLEFT", 6, -36)
    p.list:SetWidth(LIST_W)
    -- Under the list, only while a module differs from what's running.
    p.reloadNote = NewLabel(p, "", "GameFontNormalSmall")
    p.reloadNote:SetPoint("TOPLEFT", p.list, "BOTTOMLEFT", 4, -10)
    p.reloadNote:SetWidth(LIST_W - 8)
    p.reloadNote:SetJustifyH("LEFT")
    p.reload = NewButton(p, L["Reload now"], 140)
    -- (as wide as its text, with room on both sides: "Recharger maintenant" filled 140)
    p.reload:SetWidth(math.max(140, (p.reload:GetFontString():GetStringWidth() or 0) + 40))
    p.reload:SetPoint("TOPLEFT", p.reloadNote, "BOTTOMLEFT", 0, -8)
    p.reload:SetScript("OnClick", function() ReloadUI() end)

    -- The page picked, with a scroll bar only when it doesn't fit. The bar's room is always kept:
    -- nothing moves.
    local scroll = CreateFrame("ScrollFrame", "LaTaverneOptionsScroll", p, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", PAGE_X, -34)
    scroll:SetPoint("BOTTOMRIGHT", -26, 44)
    local bar = scroll.ScrollBar or _G["LaTaverneOptionsScrollScrollBar"]
    if bar then bar:Hide() end
    scroll:HookScript("OnScrollRangeChanged", function(_, _, yRange)
        if bar then bar:SetShown((yRange or 0) > 0.5) end
    end)
    local function ScrollTo(to)
        if bar then bar:SetValue(to) else scroll:SetVerticalScroll(to) end
    end
    -- The wheel: two rows a tick (the template's half a page jumped past whole sections).
    scroll:SetScript("OnMouseWheel", function(self, delta)
        ScrollTo(math.max(0, math.min(self:GetVerticalScrollRange(), self:GetVerticalScroll() - delta * 2 * OPTION_ROW)))
    end)

    local shown -- the page on screen
    local function ShowPicked()
        local page = p.pages[p.page]
        if not page then
            for _, item in ipairs(items) do
                if item.key == p.page then page = BuildPage(scroll, item) end
            end
            p.pages[p.page] = page
        end
        if page ~= shown then
            if shown then shown.frame:Hide() end
            shown = page
            scroll:SetScrollChild(page.frame)
            page.frame:Show()
            ScrollTo(0)
        end
        page:Refresh()
        if scroll.UpdateScrollChildRect then scroll:UpdateScrollChildRect() end
    end
    function p:OpenPage(key)
        self.page = key
        self:Refresh()
    end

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
    function p:Refresh()
        -- The list: set once (a click isn't lost to a refresh), then redrawn in place.
        if not self.listed then
            self.listed = true
            K.SetListData(self.list, items)
        else
            self.list:ForEachFrame(function(row, item) InitListRow(self, row, item) end)
        end
        local changing = 0
        for _, item in ipairs(items) do
            if item.module and Changes(item.key) then changing = changing + 1 end
        end
        self.reload:SetShown(changing > 0)
        self.reloadNote:SetShown(changing > 0)
        self.reloadNote:SetText(changing == 0 and "" or ORANGE .. (changing == 1 and L["One module changes at the next reload."]
            or format(L["%d modules change at the next reload."], changing)) .. "|r")
        -- (as tall as its lines; less, and it scrolls, when there are too many)
        local height, room = #items * LIST_ROW, (self:GetHeight() or 0) - 36 - 44 - (changing > 0 and 74 or 0)
        self.list:SetHeight(room > 100 and math.min(height, room) or height)
        ShowPicked()

        local errors = ns.Errors:Count()
        clearErrors:SetShown(errors > 0)
        errorCount:SetText(errors > 0 and L["Errors recorded: %d"]:format(errors) or L["No errors recorded."])
    end
    return p
end
