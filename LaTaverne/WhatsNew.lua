local ADDON, ns = ...
ns.PerfMark("WhatsNew")

-- What's new: a small window the first time a player logs in on a version with a big new feature,
-- with that version's headlines. Not for fixes or small changes: a version gets an entry in
-- RELEASES only when something big came. Shown once per account; a new install sees nothing
-- (there's nothing new to them). Options has a button to see it again, and a setting (also in the
-- window) to turn it off.
--
-- Saved: ns.db.whatsNewSeen = the newest entry's version already shown (or known, on a new install);
-- ns.db.whatsNew = false: not shown after updates.
local WhatsNew = ns.NewModule("WhatsNew")

local L = ns.L

-- Newest first. version: the release it comes with ("1.7.0"). A test build of that release
-- ("1.7.0-beta1") shows it too. Each item: icon, title, text (one short line or two).
local RELEASES = {
    { version = "2.0.0", items = {
        { icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", title = L["Group finder"],
          text = L["Groups, Availability and Zone are now one tab: groups looking for players, players looking for a group and zone calls in one list. Create a group and I'm available, at the top, post yours."] },
        { icon = "Interface\\Icons\\INV_Misc_Horn_01", title = L["Quick calls"],
          text = L["Help, under attack, campfire: the round buttons at the top of the Group finder, or the minimap button's menu. They replace the map's zone call button and its key binding. Join asks the caller for an invite, useful when they're on another layer."] },
        { icon = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", title = L["Favorites and notes"],
          text = L["Right-click a player to add them to your favorites (a star after their name, first in the Alliance tab, and in the Group finder while they're online) or to write a note about them. Only you see both."] },
        { icon = "Interface\\Icons\\INV_Misc_Gear_01", title = L["Modules"],
          text = L["Options: turn each part of La Taverne on or off, and set it up on its own page. Auto-invite is off unless you showed its tab."] },
    } },
    { version = "1.8.0", items = {
        { icon = "Interface\\Icons\\INV_Misc_Map_01", title = L["Zone tab"],
          text = L["Zone calls now have a tab of their own, not just the map button: who's in your zone, their calls for help, and yours in two clicks."] },
        { icon = "Interface\\Icons\\Trade_BlackSmithing", title = L["Professions"],
          text = L["Browse each profession's recipes instead of only searching, and search them in English or French (Options)."] },
        { icon = "Interface\\Icons\\Spell_Holy_BorrowedTime", title = L["Group list"],
          text = L["Planned groups show their role mix, backups and players still waiting; the create form counts the players online at the dungeon's level."] },
        { icon = "Interface\\Icons\\INV_Letter_15", title = L["Side tabs"],
          text = L["Recruiting and Alliance moved to the bottom. The Auto-invite tab is now hidden: turn it on in Options if you use it."] },
    } },
    { version = "1.7.0", items = {
        { icon = "Interface\\Icons\\Spell_Holy_BorrowedTime", title = L["Planned groups"],
          text = L["Plan a group for later, once or every week. Players sign up, you choose who comes, and everyone is reminded when it starts."] },
        { icon = "Interface\\Icons\\INV_Misc_Head_Dragon_01", title = L["Raids"],
          text = L["Barrow Deeps, Hyjal Summit and Onyxia's Lair: post or plan them like a dungeon."] },
        { icon = "Interface\\Icons\\INV_BannerPVP_02", title = L["Battlegrounds"],
          text = L["Warsong Gulch, Arathi Basin, Darkspear Islands and Alterac Valley, in groups of up to 5."] },
        { icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", title = L["Available for more"],
          text = L["Say you're available for dungeons, raids, battlegrounds and activities, each with its own choice."] },
    } },
}

local MAX_ITEMS = 5      -- several versions skipped: the newest headlines, this many at most
local SHOW_AFTER = 8     -- seconds after login (the game's own login windows first)
local WIDTH = 420

-- The version's numbers only: a test build counts as its release.
local function Base(v) return (tostring(v):match("^[%d%.]*%d") or "0") end

-- The entries newer than the one seen, up to the version running: newest first.
local function Unseen(seen)
    local list = {}
    for _, r in ipairs(RELEASES) do
        if (not seen or ns.CompareVersions(r.version, seen) > 0)
            and ns.CompareVersions(r.version, Base(ns.version)) <= 0 then
            list[#list + 1] = r
        end
    end
    return list
end

local function Newest(list) return list[1] and list[1].version end

local frame
local pending -- shown after login in a moment (Tutorial.lua waits for it)

local function Build()
    local K = ns.UIKit
    local f = CreateFrame("Frame", "LaTaverneWhatsNew", UIParent, "BackdropTemplate")
    f:SetWidth(WIDTH)
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    tinsert(UISpecialFrames, "LaTaverneWhatsNew") -- (Escape closes it)
    local lynx = f:CreateTexture(nil, "ARTWORK")
    lynx:SetSize(32, 32)
    lynx:SetPoint("TOPLEFT", 16, -14)
    lynx:SetTexture("Interface\\AddOns\\LaTaverne\\media\\lynx_icon")
    f.title = K.NewLabel(f, L["What's new in La Taverne"], "GameFontNormalLarge")
    f.title:SetPoint("TOPLEFT", lynx, "TOPRIGHT", 8, -2)
    f.version = K.NewLabel(f, "", "GameFontDisableSmall")
    f.version:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -2)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    f.rows = {}
    f.ok = K.NewButton(f, L["Got it"], 100)
    f.ok:SetPoint("BOTTOMRIGHT", -16, 14)
    f.ok:SetScript("OnClick", function() f:Hide() end)
    f.open = K.NewButton(f, L["Open La Taverne"], 150)
    f.open:SetPoint("RIGHT", f.ok, "LEFT", -6, 0)
    f.open:SetScript("OnClick", function()
        f:Hide()
        ns.UI:Open()
        -- (a plain opening: the first-time tutorial's turn, Tutorial.lua)
        if ns.Tutorial then ns.Tutorial:TryStart() end
    end)
    -- Above the buttons: the same setting as in Options.
    f.optIn = K.NewCheckbox(f, L["Show what's new after an update"], function(self)
        ns.db.whatsNew = self:GetChecked() and true or false
    end)
    f.optIn:SetSize(22, 22)
    f.optIn.Text:SetFontObject("GameFontHighlightSmall")
    f.optIn.Text:SetText(L["Show what's new after an update"]) -- (its click area follows the text)
    f.optIn:SetPoint("BOTTOMLEFT", 14, 40)
    -- Closed: the first-time tutorial, if the window was opened plainly meanwhile (Tutorial.lua).
    f:SetScript("OnHide", function() if ns.Tutorial then ns.Tutorial:Resume() end end)
    return f
end

local function Row(f, i)
    local row = f.rows[i]
    if row then return row end
    row = {}
    row.icon = f:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(32, 32)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) -- (the icon's own border cut)
    row.title = ns.UIKit.NewLabel(f, "", "GameFontNormal")
    row.title:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 10, 0)
    row.text = ns.UIKit.NewLabel(f, "", "GameFontHighlightSmall")
    row.text:SetPoint("TOPLEFT", row.title, "BOTTOMLEFT", 0, -3)
    row.text:SetWidth(WIDTH - 32 - 32 - 10 - 16)
    row.text:SetJustifyH("LEFT")
    row.text:SetSpacing(2)
    f.rows[i] = row
    return row
end

-- Shows the headlines of these entries (newest first).
local function Show(list)
    if #list == 0 then return end
    frame = frame or Build()
    local f = frame
    f.version:SetText(format(L["Version %s"], list[1].version))
    local y, n = -62, 0
    for _, r in ipairs(list) do
        for _, item in ipairs(r.items) do
            if n < MAX_ITEMS then
                n = n + 1
                local row = Row(f, n)
                row.icon:SetTexture(item.icon)
                row.icon:ClearAllPoints()
                row.icon:SetPoint("TOPLEFT", 20, y)
                row.title:SetText(item.title)
                row.text:SetText(item.text)
                for _, part in ipairs({ row.icon, row.title, row.text }) do part:Show() end
                local h = 3 + row.title:GetStringHeight() + row.text:GetStringHeight()
                y = y - math.max(32, h) - 12
            end
        end
    end
    for i = n + 1, #f.rows do
        local row = f.rows[i]
        for _, part in ipairs({ row.icon, row.title, row.text }) do part:Hide() end
    end
    f.optIn:SetChecked(ns.db.whatsNew ~= false)
    f:SetHeight(-y + 70)
    f:ClearAllPoints()
    f:SetPoint("CENTER", 0, 80)
    f:SetAlpha(0)
    f:Show()
    UIFrameFadeIn(f, 0.25, 0, 1)
end

-- The last release's headlines (Options, or after a version that had none).
function WhatsNew:ShowLatest()
    local list = Unseen(nil)
    if #list == 0 then list = { RELEASES[1] } end
    Show({ list[1] })
end

function WhatsNew:HasAny() return RELEASES[1] ~= nil end

-- About to show after login, or open: the first-time tutorial waits (What's new first).
function WhatsNew:Waiting()
    return pending or (frame ~= nil and frame:IsShown())
end

local function ShowNow(list)
    pending = nil
    Show(list)
end

function WhatsNew:OnLogin()
    local seen = ns.db.whatsNewSeen
    if ns.freshInstall then
        -- (a new player: nothing is new to them)
        ns.db.whatsNewSeen = Newest(Unseen(nil)) or seen
        return
    end
    local list = Unseen(seen)
    if #list == 0 then return end
    -- Seen once shown: a /reload or a crash doesn't show it again. Turned off in Options: seen
    -- too, so turning it back on doesn't bring old news.
    ns.db.whatsNewSeen = Newest(list)
    if ns.db.whatsNew == false then return end
    pending = true
    C_Timer.After(SHOW_AFTER, function()
        if ns.demo then
            pending = nil
            return
        end
        if InCombatLockdown() then
            local waiting = true
            ns.On("PLAYER_REGEN_ENABLED", function()
                if not waiting then return end
                waiting = false
                ShowNow(list)
            end)
            return
        end
        ShowNow(list)
    end)
end

-- Developer check: /taverne whatsnew (the last release's window, whatever was seen).
ns.commands.whatsnew = function() WhatsNew:ShowLatest() end
