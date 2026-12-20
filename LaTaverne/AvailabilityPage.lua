local ADDON, ns = ...
ns.PerfMark("AvailabilityPage")

-- The group finder's Availability page: my availability, the dungeons asked for, who's available.
-- Its pieces (the form, the player rows) are in GroupsKit.lua.

local L = ns.L
local K, G = ns.UIKit, ns.GroupKit
local NewButton, NewInput, NewLabel, NewPageTitle, NewPanel, NewScrollList = K.NewButton, K.NewInput, K.NewLabel, K.NewPageTitle, K.NewPanel, K.NewScrollList
local NewSectionHeader, OpenAvailability, SetListData, SetPlaceholder, ShowSection = K.NewSectionHeader, K.OpenAvailability, K.SetListData, K.SetPlaceholder, K.ShowSection
local AvailabilityTooltip, BuildAvailabilityForm, DungeonsShort, InPartyText, InitDemandRow, InitPlayerRow = G.AvailabilityTooltip, G.BuildAvailabilityForm, G.DungeonsShort, G.InPartyText, G.InitDemandRow, G.InitPlayerRow
local PlayerRowHeight, RoleIcons, TOGGLE_ROW, ZoneNames = G.PlayerRowHeight, G.RoleIcons, G.TOGGLE_ROW, G.ZoneNames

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

-- Its first-time tutorial step (Tutorial.lua): being available.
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
