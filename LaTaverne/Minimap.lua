-- Minimap button (LibDataBroker launcher + LibDBIcon).
-- Left-click opens La Taverne; right-click opens a short menu. Idle: Create a group, I'm
-- available..., then Groups, Availability. In a group of the finder: just My group; available:
-- Groups and Availability (in green). Then a zone call, Professions, recruiting (with an
-- alliance: a recruiter's switch, or for anyone else their request's page), auto-invite (Start,
-- or its page in green while it runs: the Stop button is there), then Options on its own (the
-- map's dots are switched there).
-- The tooltip says where I'm at: my group, my availability, auto-invite, recruiting; the guild
-- relay's lines only in Advanced mode (Options).
-- No guild: only what works there, recruiting from outside the alliance and the options (as the
-- window's side tabs, UI.lua).
-- On the button: a golden pulse with a count when something waits for my answer and I haven't
-- seen it yet (join requests to my group, invitations), a small steady green dot while
-- something of mine is on (my group looking for players, available, auto-invite), and a small
-- speech bubble while I relay my guild's chat for the allied guilds (Relay.lua).
local ADDON, ns = ...
ns.PerfMark("Minimap")
local Minimap = ns.NewModule("Minimap")
local L = ns.L

-- Things that are on right now show in green, so it's clear they can be stopped.
local function On(text) return "|cff20ff20" .. text .. "|r" end

local function Divider(root)
    if root.CreateDivider then root:CreateDivider() end
end

local function OpenPage(page)
    ns.UI:Open()
    ns.UI:ShowPage(page)
end

local function QuickMenu(owner)
    ns.ContextMenu(owner, function(_, root)
        root:CreateTitle("La Taverne")
        -- No guild: nothing of groups, availability, map, professions, auto-invite (all through a
        -- guild). Recruiting from outside the alliance, then Options.
        local guildless = not ns.Guild:InGuild()
        local R = ns.Recruit
        if guildless then
            if R and R:IsAvailable() then
                root:CreateButton(R:GetJoin() and On(L["Looking for a recruiter"]) or L["Looking for a recruiter..."],
                    function() OpenPage("recruiting") end)
                Divider(root)
            end
            root:CreateButton(L["Options"], function() ns.UI:ShowSection("options") ns.UI:Open() end)
            return
        end
        local available = ns.Players:IsActive()
        local inGroup = ns.Groups:GetMine() or ns.Groups:GetJoined()
        if inGroup then
            -- Doing something already: only that.
            root:CreateButton(On(L["My group"]), function() OpenPage("mygroup") end)
        elseif available then
            root:CreateButton(L["Groups"], function() OpenPage("browse") end)
            root:CreateButton(On(L["Availability"]), function() OpenPage("players") end)
        else
            -- Idle: the two ways to start, then the two lists.
            root:CreateButton(L["Create a group"], function() OpenPage("mygroup") end)
            local avail = root:CreateButton(L["I'm available..."], function() ns.UI.OpenAvailability() end)
            if ns.InParty() and avail.SetEnabled then
                avail:SetEnabled(false)
                if avail.SetTooltip then
                    avail:SetTooltip(function(tooltip)
                        GameTooltip_SetTitle(tooltip, L["I'm available..."])
                        GameTooltip_AddErrorLine(tooltip, L["You're in a party: post a group for your party instead."])
                    end)
                end
            end
            Divider(root)
            root:CreateButton(L["Groups"], function() OpenPage("browse") end)
            root:CreateButton(L["Availability"], function() OpenPage("players") end)
        end
        Divider(root)
        -- The Zone tab (ZonePage.lua): who's here, the zone calls; in green while my call is on.
        if ns.Calls then
            root:CreateButton(ns.Calls:Mine() and On(L["Zone"]) or L["Zone"], function() ns.Calls:OpenPage() end)
            Divider(root)
        end
        -- Professions: its page (its settings are there).
        if ns.Recipes then
            root:CreateButton(L["Professions"], function() OpenPage("professions") end)
            Divider(root)
        end
        -- Recruiting (with an alliance, a setup borrowed to watch, or a request to stop): one who
        -- may invite to their allied guild switches recruiting here (the rest is on its page);
        -- anyone else, their request: its page to make one, or (on) the page in green, where it
        -- stops. Shown even with no recruiter online: a request waits.
        if R and R:IsAvailable() then
            if R:CanRecruitHere() then
                root:CreateCheckbox(format(L["Available to recruit for %s"], R.GuildLabel(ns.Guild:GetName())),
                    function() return R:IsRecruiting() end,
                    function() R:SetRecruiting(not R:IsRecruiting(), true) end)
            elseif R:GetJoin() then
                root:CreateButton(On(L["Looking for a recruiter"]), function() OpenPage("recruiting") end)
            else
                root:CreateButton(L["Looking for a recruiter..."], function() OpenPage("recruiting") end)
            end
            Divider(root)
        end
        -- Auto-invite: start it, or (running) its page, where the Stop button is. Not at all
        -- when the officers turned it off for my rank, or its tab is off in Options.
        if not ns.Invites:IsShown() then
            -- nothing
        elseif ns.Invites:IsActive() then
            root:CreateButton(On(L["Auto-invite"]), function() ns.UI:ShowAutoInvite() end)
            Divider(root)
        else
            root:CreateButton(L["Start auto-invite"], function()
                ns.Invites:Toggle()
                ns.UI:ShowAutoInvite()
            end)
            Divider(root)
        end
        root:CreateButton(L["Options"], function() ns.UI:ShowSection("options") ns.UI:Open() end)
    end)
end

local launcher = LibStub("LibDataBroker-1.1"):NewDataObject(ADDON, {
    type = "launcher",
    text = "La Taverne",
    icon = "Interface\\AddOns\\LaTaverne\\media\\lynx_icon",
    OnClick = function(self, button)
        if button == "RightButton" then
            QuickMenu(self)
        else
            ns.UI:Toggle()
        end
    end,
    OnTooltipShow = function(tooltip)
        tooltip:AddLine("La Taverne")
        tooltip:AddLine("Nation du Québec", 0.83, 0.63, 0.09)
        local G = ns.Groups
        -- Me first: my group, the group I'm in, my availability, auto-invite.
        local mine = G:GetMine()
        local joined = not mine and G:GetJoined()
        if mine then
            local requests = G:CountRequests()
            tooltip:AddLine(format(L["Your group: %s"], ns.Groups:Title(mine))
                .. (requests > 0 and (", " .. format(L["%d requests"], requests)) or ""), 1, 0.82, 0)
        elseif joined then
            tooltip:AddLine(format(L["In a group: %s"], ns.Groups:Title(joined)), 1, 0.82, 0)
        end
        local P = ns.Players
        if P:IsActive() then
            local left = P:Remaining()
            tooltip:AddLine(left and format(L["Available for %d more min"], math.max(1, math.ceil(left / 60)))
                or L["Available until you log out"], 0.1, 1, 0.1)
        end
        if ns.Invites:IsActive() then
            tooltip:AddLine(format(L["Auto-invite: %d in the queue"], #ns.Invites:GetQueue()), 0.1, 1, 0.1)
        end
        -- Recruiting: mine, and how many are on the other side.
        local R = ns.Recruit
        if R and R:IsRecruiting() then
            local n = R:CountCandidates()
            tooltip:AddLine(L["Available to recruit"]
                .. (n > 0 and (", " .. format(L["Looking for a recruiter of your guild: %d"], n)) or ""), 0.1, 1, 0.1)
        end
        -- (the guilds it really goes out to: one that left the alliance isn't asked)
        local sent = R and R:JoinGuilds() or {}
        if #sent > 0 then
            local text = #sent > 1 and format(L["Looking for a recruiter of %d guilds"], #sent)
                or format(ns.Guild:IsMyGuild(sent[1]) and L["Looking for a recruiter of %s"] or L["Looking to join %s"],
                    R.GuildLabel(sent[1]))
            local online = R:CountRecruitersForMe()
            tooltip:AddLine(text .. (online > 0 and (", " .. format(L["Recruiting now: %d"], online)) or ""), 0.1, 1, 0.1)
        end
        local invitations = G:CountNewInvitations()
        if invitations > 0 then
            tooltip:AddLine(format(L["Invitations: %d"], invitations), 0.1, 1, 0.1)
        end
        if ns.Guild:InGuild() then -- (no guild: no groups to hear)
            tooltip:AddLine(format(L["Open groups: %d"], G:CountOpen()), 1, 1, 1)
        end
        -- The allied guilds' channel, when the guild is in an alliance (same as the Alliance page).
        if ns.Alliance:IsActive() then
            tooltip:AddLine(L["Alliance channel:"] .. " " .. ns.Comm:AllyStatusText(), 1, 1, 1)
            -- Who passes on each guild's chat and map positions for its members without La
            -- Taverne (Relay.lua), and whether I do: in Advanced mode.
            for _, entry in ipairs(ns.db.advanced and ns.Alliance:GetGuilds() or {}) do
                tooltip:AddLine("|cff8fb8e8[" .. (entry.tag or "?") .. "]|r " .. L["Relay:"] .. " "
                    .. ns.Relay:JobsLine(entry.name), 1, 1, 1)
            end
            if ns.db.advanced and ns.Relay:IsHolding("chat") then tooltip:AddLine(ns.Relay:MyStateText()) end
        end
        if ns.Guild:ShowsSandbox() then
            tooltip:AddLine(format(L["Test guild: %s"], ns.Guild:GetName() or "?"), 1, 0.6, 0)
        end
        tooltip:AddLine(L["Click to open or close. Right-click: quick menu."], 0.6, 0.6, 0.6)
    end,
})

-- Something of mine others can see right now.
local function SomethingOn()
    local mine = ns.Groups:GetMine()
    if mine then
        local state = ns.Groups:GetState(mine)
        if state ~= "running" and state ~= "full" then return true end
    end
    return ns.Players:IsActive() or ns.Invites:IsActive()
        or ns.Recruit:IsRecruiting() or ns.Recruit:IsJoinSent()
end

local function Decorate(button)
    -- Something waits for me: a round gold glow that pulses, like the button. A soft halo behind
    -- the button (it shows around it, the icon stays clear), and its round border lit up.
    local function Pulse(texture)
        local group = texture:CreateAnimationGroup()
        group:SetLooping("BOUNCE")
        local fade = group:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.25)
        fade:SetDuration(0.8)
        return group
    end
    local halo = button:CreateTexture(nil, "BACKGROUND", nil, -8)
    halo:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    halo:SetBlendMode("ADD")
    halo:SetVertexColor(1, 0.82, 0)
    halo:SetSize(56, 56)
    halo:SetPoint("CENTER", 0, 0)
    halo:Hide()
    -- The minimap button's own round border, lit in gold: on LibDBIcon's border itself (50 or
    -- 53 px depending on the client), so it follows its size and place.
    local ring = button:CreateTexture(nil, "OVERLAY", nil, 6)
    ring:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    ring:SetBlendMode("ADD")
    ring:SetVertexColor(1, 0.82, 0)
    if button.border then
        ring:SetAllPoints(button.border)
    else
        ring:SetSize(53, 53)
        ring:SetPoint("TOPLEFT", 0, 0)
    end
    ring:Hide()
    local haloPulse, ringPulse = Pulse(halo), Pulse(ring)
    local glow = {
        Show = function()
            halo:Show()
            ring:Show()
            if not haloPulse:IsPlaying() then haloPulse:Play() end
            if not ringPulse:IsPlaying() then ringPulse:Play() end
        end,
        Hide = function()
            haloPulse:Stop()
            ringPulse:Stop()
            halo:Hide()
            ring:Hide()
        end,
    }

    local count = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    count:SetPoint("BOTTOMRIGHT", 2, -1)
    count:SetTextColor(1, 0.82, 0)

    local dot = button:CreateTexture(nil, "OVERLAY")
    dot:SetTexture("Interface\\FriendsFrame\\StatusIcon-Online")
    dot:SetSize(12, 12)
    dot:SetPoint("TOPRIGHT", 1, 1)
    dot:Hide()

    -- While I relay my guild's chat (Relay.lua): a small speech bubble, bottom left. On a frame
    -- of its own above the button: a minimap skin's mask put on the button's own textures
    -- doesn't cut it off.
    local over = CreateFrame("Frame", nil, button)
    over:SetAllPoints()
    over:SetFrameLevel(button:GetFrameLevel() + 5)
    local badge = over:CreateTexture(nil, "OVERLAY", nil, 7)
    badge:SetTexture("Interface\\GossipFrame\\GossipGossipIcon")
    badge:SetSize(12, 12)
    badge:SetPoint("BOTTOMLEFT", 1, 1)
    badge:Hide()

    local function Update()
        -- The glow and count can be turned off in Options.
        local unseen = ns.db.minimapGlow ~= false and ns.Groups:CountUnseen() or 0
        if unseen > 0 then
            glow:Show()
            count:SetText(unseen)
        else
            glow:Hide()
            count:SetText("")
        end
        dot:SetShown(SomethingOn() and true or false)
        badge:SetShown(ns.Relay:IsHolding("chat") and true or false)
    end
    -- Updated when something changes (my group, requests, invitations, availability,
    -- auto-invite, relaying, or the page that shows them opening), plus a slow check in case
    -- something changes without saying so (a group's state with time).
    Minimap.Update = Update
    ns.Groups:OnChange(Update)
    ns.Players:OnChange(Update)
    ns.Invites:OnChange(Update)
    ns.Relay:OnChange(Update)
    ns.Recruit:OnChange(Update)
    C_Timer.NewTicker(10, Update)
    Update()
end

function Minimap:OnLogin()
    local icon = LibStub("LibDBIcon-1.0")
    icon:Register(ADDON, launcher, ns.db.minimap)
    local button = icon.GetMinimapButton and icon:GetMinimapButton(ADDON)
    if button then Decorate(button) end
    Minimap:SetInDrawer(ns.db.inDrawer ~= false)
    Minimap:RegisterSettings()
end

-- The game's add-on drawer (the button by the minimap that lists add-ons), when the game has one.
function Minimap:HasDrawer()
    local icon = LibStub("LibDBIcon-1.0")
    return icon.IsButtonCompartmentAvailable and icon:IsButtonCompartmentAvailable() or false
end

function Minimap:SetInDrawer(on)
    ns.db.inDrawer = on and true or false
    if not self:HasDrawer() then return end
    local icon = LibStub("LibDBIcon-1.0")
    if on then
        icon:AddButtonToCompartment(ADDON)
        local object = icon.objects and icon.objects[ADDON]
        if object and object.compartmentData then
            object.compartmentData.text = "La Taverne" -- the folder name otherwise
            if AddonCompartmentFrame and AddonCompartmentFrame.UpdateDisplay then AddonCompartmentFrame:UpdateDisplay() end
        end
    else
        icon:RemoveButtonFromCompartment(ADDON)
    end
end

-- A page in the game's options (Options, AddOns): the name, the version, and a button to the
-- options in the La Taverne window.
function Minimap:RegisterSettings()
    local panel = CreateFrame("Frame")
    panel.name = "La Taverne"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("La Taverne")
    local version = panel:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    version:SetPoint("LEFT", title, "RIGHT", 8, -1)
    version:SetText(ns.version or "")
    local by = panel:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    by:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    by:SetText(L["by the Nation du Québec"])
    local logo = panel:CreateTexture(nil, "ARTWORK")
    logo:SetSize(128, 128)
    logo:SetPoint("TOPRIGHT", -16, -16)
    logo:SetTexture("Interface\\AddOns\\LaTaverne\\media\\lynx_logo")
    local notes = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    notes:SetPoint("TOPLEFT", by, "BOTTOMLEFT", 0, -10)
    -- Wraps left of the logo instead of running under it: as wide as the page minus the logo.
    notes:SetJustifyH("LEFT")
    notes:SetWordWrap(true)
    notes:SetWidth(360)
    panel:SetScript("OnSizeChanged", function(_, width)
        if width and width > 0 then notes:SetWidth(math.max(200, width - 16 - 16 - 128 - 16)) end
    end)
    notes:SetText(L["Guild dungeon group finder. Its options are in the La Taverne window."])
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(220, 24)
    open:SetPoint("TOPLEFT", notes, "BOTTOMLEFT", 0, -16)
    open:SetText(L["Open La Taverne options"])
    open:SetScript("OnClick", function() ns.UI:OpenOverSettings("options") end)
    if Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "La Taverne")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end
