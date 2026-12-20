local ADDON, ns = ...
ns.PerfMark("Tutorial")

-- First-time tutorial: a few quick steps the first time the window opens, each a small popup
-- pointing at one place. Only what players miss on their own (everyone already uses the group
-- list and the shared chat): creating a group (now or planned), being available for several
-- things at once, zone calls, finding who can make a recipe. A title and one short line per
-- step: players don't read much.
--
-- After What's new: while What's new is waiting to show or open, the tutorial waits too.
-- Steps are remembered one by one (per account), so a later release that adds a step for a new
-- feature shows only that step. A step reworded keeps its id: nobody sees it again.
--
-- Saved: ns.db.tutorialSeen = { [step id] = true }. A step counts as seen once shown; closing the
-- window halfway leaves the others for its next opening, Skip marks them all seen.
local Tutorial = ns.NewModule("Tutorial")

local L = ns.L

local WIDTH = 270
local GAP = 34 -- between the popup and what it points at (the arrow goes there)

-- In order. id: never changes once released. target(UI): the frame to point at and the popup's
-- side of it ("below", "above", "left"), or nil (no arrow, the popup in the window's middle).
-- section: shown first.
local STEPS = {
    { id = "create", section = "groups", title = L["Create a group"],
      text = L["Dungeon, raid or battleground, right now or planned for later."],
      target = function(UI)
          local p = UI:Panel("browse")
          if p and p.create and p.create:IsVisible() then return p.create, "below" end
          -- (in a group of the finder: My group is shown, no Create button)
          return UI:SideTab("groups"), "left"
      end },
    -- The one that matters most: barely used, and powerful. On its page, at its button.
    { id = "available", section = "availability", icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",
      title = L["Available for several things"],
      text = L["Dungeons, raids, battlegrounds and activities at once: leaders find you and invite you."],
      target = function(UI)
          local view = UI:Panel("players") and UI:Panel("players").view
          -- (I'm available..., or My availability while available)
          for _, button in ipairs(view and { view.avail, view.change } or {}) do
              if button:IsVisible() then return button, "below" end
          end
          return UI:SideTab("availability"), "left"
      end },
    -- The Zone tab's main button.
    { id = "zonecall", section = "zone", title = L["Zone call"],
      text = L["Ask for help where you are: hard quest, under attack, campfire, quest partner."],
      target = function(UI)
          local view = UI:Panel("zone") and UI:Panel("zone").view
          if view and view.call and view.call:IsVisible() then return view.call, "below" end
          return UI:SideTab("zone"), "left"
      end },
    { id = "professions", section = "professions", title = L["Professions"],
      text = L["Pick a profession to see who has it, or search a recipe to find who can make it."],
      target = function(UI)
          local p = UI:Panel("professions")
          if p and p.search and p.search:IsVisible() then return p.search, "below" end
          return UI:SideTab("professions"), "left"
      end },
}

local popup, run

local function Seen()
    ns.db.tutorialSeen = ns.db.tutorialSeen or {}
    return ns.db.tutorialSeen
end

local function Unseen()
    local seen, list = ns.db.tutorialSeen or {}, {}
    for _, step in ipairs(STEPS) do
        -- (a step whose tab isn't there, its feature off, is skipped, not marked seen)
        if not seen[step.id] and ns.UI:HasSection(step.section) then list[#list + 1] = step end
    end
    return list
end

local function Build(parent)
    local K = ns.UIKit
    local f = CreateFrame("Frame", "LaTaverneTutorial", parent, "BackdropTemplate")
    f:SetWidth(WIDTH)
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(28, 28)
    f.icon:SetPoint("TOPLEFT", 16, -16)
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    f.title = K.NewLabel(f, "", "GameFontNormalLarge")
    f.text = K.NewLabel(f, "", "GameFontHighlight")
    f.text:SetJustifyH("LEFT")
    f.text:SetSpacing(2)
    f.count = K.NewLabel(f, "", "GameFontDisableSmall")
    f.count:SetPoint("BOTTOMLEFT", 18, 20)
    f.next = K.NewButton(f, L["Next"], 90)
    f.next:SetPoint("BOTTOMRIGHT", -14, 14)
    f.skip = K.NewButton(f, L["Skip"], 80)
    f.skip:SetPoint("RIGHT", f.next, "LEFT", -4, 0)
    -- The arrow: the game's yellow tutorial arrow, which points down; turned toward the target.
    f.arrow = f:CreateTexture(nil, "OVERLAY")
    f.arrow:SetSize(32, 32)
    f.arrow:SetTexture("Interface\\Buttons\\UI-MicroStream-Yellow")
    -- A gold frame around the target, pulsing.
    f.glow = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.glow:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 16 })
    f.glow:SetBackdropBorderColor(1, 0.82, 0, 1)
    local pulse = f.glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.3)
    fade:SetDuration(0.6)
    f.glow:SetScript("OnShow", function() pulse:Play() end)
    f.glow:SetScript("OnHide", function() pulse:Stop() end)

    f.next:SetScript("OnClick", function() Tutorial:Next() end)
    f.skip:SetScript("OnClick", function() Tutorial:Skip() end)
    -- Hidden with the window too: it must not come back with it (still "shown" otherwise).
    f:SetScript("OnHide", function(self)
        -- (back on the page the window showed before the tour, if it's still open)
        local from = run and run.from
        run = nil
        if self:IsShown() then self:Hide() end
        local main = ns.UI:MainFrame()
        if from and main and main:IsShown() then ns.UI:ShowPage(from) end
    end)
    f:Hide()
    return f
end

-- Puts the popup beside the target, the arrow between them.
local function Place(f, target, side)
    f:ClearAllPoints()
    f.arrow:ClearAllPoints()
    if not target then
        f:SetPoint("CENTER", f:GetParent(), "CENTER", 0, 40)
        f.arrow:Hide()
        f.glow:Hide()
        return
    end
    local scale = target:GetEffectiveScale()
    local x = target:GetCenter()
    local right = x and x * scale > UIParent:GetWidth() * UIParent:GetEffectiveScale() / 2
    local h = right and "RIGHT" or "LEFT"
    if side == "below" then
        f:SetPoint("TOP" .. h, target, "BOTTOM" .. h, 0, -GAP)
        f.arrow:SetPoint("TOP", target, "BOTTOM", 0, -1)
        f.arrow:SetRotation(math.pi)
    elseif side == "above" then
        f:SetPoint("BOTTOM" .. h, target, "TOP" .. h, 0, GAP)
        f.arrow:SetPoint("BOTTOM", target, "TOP", 0, 1)
        f.arrow:SetRotation(0)
    else -- left
        f:SetPoint("RIGHT", target, "LEFT", -GAP, 0)
        f.arrow:SetPoint("RIGHT", target, "LEFT", -1, 0)
        f.arrow:SetRotation(math.pi / 2)
    end
    f.arrow:Show()
    f.glow:ClearAllPoints()
    f.glow:SetPoint("TOPLEFT", target, "TOPLEFT", -6, 6)
    f.glow:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", 6, -6)
    f.glow:Show()
end

local function ShowStep()
    local UI, f = ns.UI, popup
    local step = run.list[run.at]
    Seen()[step.id] = true
    -- (the tour's own move: PageShown below lets it through)
    run.moving = true
    if step.section then UI:ShowSection(step.section) end
    run.moving = nil
    local target, side = step.target(UI)
    if target and not target:IsVisible() then target = nil end -- (a hidden tab: no guild...)
    f.icon:SetShown(step.icon ~= nil)
    if step.icon then f.icon:SetTexture(step.icon) end
    f.title:ClearAllPoints()
    if step.icon then
        f.title:SetPoint("LEFT", f.icon, "RIGHT", 8, 0)
    else
        f.title:SetPoint("TOPLEFT", 18, -20)
    end
    f.title:SetText(step.title)
    f.title:SetWidth(WIDTH - 36 - (step.icon and 36 or 0))
    f.title:SetJustifyH("LEFT")
    f.text:ClearAllPoints()
    f.text:SetPoint("TOPLEFT", 18, step.icon and -52 or -20 - f.title:GetStringHeight() - 8)
    f.text:SetWidth(WIDTH - 36)
    f.text:SetText(step.text)
    local top = step.icon and 52 or 20 + f.title:GetStringHeight() + 8
    f:SetHeight(top + f.text:GetStringHeight() + 16 + 22 + 14)
    local last = run.at == #run.list
    f.count:SetText(#run.list > 1 and format("%d/%d", run.at, #run.list) or "")
    f.next:SetText(last and L["Got it"] or L["Next"])
    f.skip:SetShown(not last)
    Place(f, target, side)
    f:Show()
    f:Raise()
    -- With a gamepad: A on Next right away.
    if ns.Gamepad and ns.Gamepad.Remember then ns.Gamepad.Remember(f, f.next) end
end

-- Runs these steps from the first one.
local function Start(list)
    if #list == 0 then return end
    local main = ns.UI:MainFrame()
    if not (main and main:IsShown()) then return end
    popup = popup or Build(main)
    run = { list = list, at = 1, from = ns.UI:CurrentPage() }
    ShowStep()
end

function Tutorial:Next()
    if not run then return end
    if run.at >= #run.list then
        popup:Hide()
        return
    end
    run.at = run.at + 1
    ShowStep()
end

function Tutorial:Skip()
    if not run then return end
    local seen = Seen()
    for _, step in ipairs(run.list) do seen[step.id] = true end
    popup:Hide()
end

function Tutorial:IsRunning() return run ~= nil end

-- The player went to another page during the tour: it stops there (the step stays unseen,
-- for the next time the window opens), without coming back.
function Tutorial:PageShown()
    if not run or run.moving then return end
    run.from = nil
    if run.list[run.at] then (ns.db.tutorialSeen or {})[run.list[run.at].id] = nil end
    popup:Hide()
end

-- The same for a click in the window outside the popup (Create, a row, a tab...): the player
-- does something else, the tour waits for the next opening. (Pressed: before the click's own
-- work, which may show another page.)
local clicks = CreateFrame("Frame")
-- (only a click on the window itself: not a bag or another window lying over it, when the game
-- says what's under the mouse)
local function OnMain(main)
    local get = _G.GetMouseFoci or _G.GetMouseFocus
    if not get then return main:IsMouseOver() end
    local ok, a = pcall(get)
    local frame = ok and (type(a) == "table" and a[1] == nil and a or (type(a) == "table" and a[1])) or nil
    for _ = 1, 30 do
        if not frame or type(frame) ~= "table" or not frame.GetParent then return false end
        if frame == main then return true end
        frame = frame:GetParent()
    end
    return false
end
clicks:SetScript("OnEvent", function()
    if not run or not popup or popup:IsMouseOver() then return end
    local main = ns.UI:MainFrame()
    if main and main:IsShown() and main:IsMouseOver() and OnMain(main) then Tutorial:PageShown() end
end)
pcall(clicks.RegisterEvent, clicks, "GLOBAL_MOUSE_DOWN")

-- Opened plainly while What's new was in the way: the tour once that's closed (Resume).
local wanted

-- (not in demo mode, nor without a guild: every step is a guild page)
local function Blocked()
    return run or ns.demo or not ns.Guild:InGuild()
end

-- The window opened plainly (UI:Toggle, What's new's Open La Taverne): the steps not seen yet,
-- if nothing is in the way.
function Tutorial:TryStart()
    if Blocked() or #Unseen() == 0 then return end
    if ns.WhatsNew and ns.WhatsNew:Waiting() then wanted = true return end
    wanted = nil
    -- (the window's page laid out first, and the gamepad started on it)
    C_Timer.After(0.3, function()
        if Blocked() or (ns.WhatsNew and ns.WhatsNew:Waiting()) then return end
        Start(Unseen())
    end)
end

-- What's new closed: the tour if the window was opened plainly meanwhile and is still open.
function Tutorial:Resume()
    local main = ns.UI:MainFrame()
    if wanted and main and main:IsShown() then self:TryStart() end
end

-- The window closed: an opening from before no longer counts.
function Tutorial:Forget() wanted = nil end

-- Options: forget every step seen and start again from the first one (the window is open).
function Tutorial:Reset()
    ns.db.tutorialSeen = nil
    if popup then popup:Hide() end
    -- (not in demo mode, nor without a guild: every step is a guild page)
    if ns.demo or not ns.Guild:InGuild() then return end
    -- (nor over What's new: it starts once that's closed, Resume)
    if ns.WhatsNew and ns.WhatsNew:Waiting() then
        wanted = true
        return
    end
    -- (after the window's page and the gamepad, like TryStart: A then lands on Next)
    C_Timer.After(0.3, function()
        if not Blocked() then Start(Unseen()) end
    end)
end

-- /taverne tutorial: the same, opening the window first.
ns.commands.tutorial = function()
    ns.UI:Open()
    Tutorial:Reset()
end
