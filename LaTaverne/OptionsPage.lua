-- The Options page: keyboard shortcut, window, minimap button, each module's own section
-- (ns.RegisterOptions, in the module's file), errors.
local ADDON, ns = ...
ns.PerfMark("OptionsPage")
local UI = ns.UI
local L = ns.L
local K = ns.UIKit
local NewPanel, NewPageTitle, NewButton, NewLabel, NewCheckbox = K.NewPanel, K.NewPageTitle, K.NewButton, K.NewLabel, K.NewCheckbox
local NewChoice, NewInfoIcon, NewSectionHeader = K.NewChoice, K.NewInfoIcon, K.NewSectionHeader
local ShowTooltip, WithTooltip, BoxBackdrop = K.ShowTooltip, K.WithTooltip, K.BoxBackdrop
local BINDING = "LATAVERNE_TOGGLE"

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

function ns.BuildOptionsPanel()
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
        L["For example their guild chat lines (Shared guild chat) and their map positions (Map), for the allied guilds' La Taverne players. Nothing is written in the real guild chat."],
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
