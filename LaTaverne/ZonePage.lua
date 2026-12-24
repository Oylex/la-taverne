-- Zone calls in the window (Calls.lua): the rows the Group finder lists calls with
-- (ZonePage.InitRow, ZonePage.RowHeight). The calls are made with the Group finder's quick call
-- buttons (FinderPage.lua): the form of before 2.0 is gone (plan 21, step 7).
local ADDON, ns = ...
ns.PerfMark("ZonePage")
local L = ns.L

local ZonePage = {}
ns.ZonePage = ZonePage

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
        row.button = K.NewIconButton(row, "whisper", L["Whisper"], 22)
        row.button:SetPoint("RIGHT", -12, 0)
        row.button:SetScript("OnClick", function(self)
            local who = self:GetParent().person
            if not who then return end
            -- (mine: Stop)
            if who.mine then ns.Calls:Stop(L["Your zone call is cancelled."]) else ns.Recruit.Whisper(who.name) end
        end)
        -- Join: asks the caller to invite me (CallJoin.lua). Greyed: its tooltip says why.
        row.join = K.NewButton(row, L["Join"], 90, 22)
        row.join:SetPoint("RIGHT", row.button, "LEFT", -8, 0)
        row.join:SetMotionScriptsWhileDisabled(true)
        row.join:SetScript("OnClick", function(self)
            local who = self:GetParent().person
            if who and who.call then ns.CallJoin:Ask(who.call) end
        end)
        row.join:SetScript("OnEnter", function(self)
            local who = self:GetParent().person
            local text, _, why = ns.CallJoin:State(who and who.call)
            if text then K.ShowTooltip(self, { text, why }) end
        end)
        row.join:SetScript("OnLeave", function() GameTooltip:Hide() end)
        -- The player first (as a group's leader, an available player), then the call under it:
        -- its icon, then its text.
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.call = K.NewLabel(row, "", "GameFontNormal")
        row.call:SetPoint("LEFT", row.icon, "RIGHT", 4, 0)
        row.call:SetJustifyH("LEFT")
        row.call:SetWordWrap(false)
        -- (its note: a line of its own, as a group's)
        row.note = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.note:SetPoint("TOPLEFT", row.icon, "BOTTOMLEFT", 0, -4)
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
    local text, can = ns.CallJoin:State(not p.mine and p.call or nil)
    row.join:SetShown(text ~= nil)
    if text then
        row.join:SetText(text)
        row.join:SetEnabled(can)
    end
    for _, label in ipairs({ row.name, row.call, row.note }) do
        label:SetPoint("RIGHT", text and row.join or row.button, "LEFT", -10, 0)
    end
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    -- (the class icon before the name, as everywhere else)
    local icon = ns.ClassIcon(p.class)
    -- (mine: "(you)" in green after the name, as on the recruiting list)
    row.name:SetText((icon ~= "" and (icon .. " ") or "")
        .. K.ClassColored(p.name, p.class)
        .. (p.mine and ("  |cff40ff40" .. L["(you)"] .. "|r") or "")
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
    -- (mine: no button; its quick call button, top right, stops it)
    row.button:SetShown(not p.mine)
end
ZonePage.InitRow = InitRow

-- While the Group finder shows (Calls.Refresh, every 2 s and on each call heard): the calls
-- listed move with who comes and goes, the quick call buttons' wait counts down.
function ZonePage.Refresh()
    if ns.FinderPage then ns.FinderPage.Refresh() end
end

-- My call started or ended: the side tab's green dot, and the page.
ns.Calls:OnChange(function() ns.UI:Refresh() end)
