local ADDON, ns = ...
ns.PerfMark("PlayerTip")

-- One tooltip for a player, wherever La Taverne shows one (the Group finder's rows, a group's
-- leader, My group, zone calls, the Alliance page...): the same first lines everywhere, then what
-- the modules add (ns.RegisterPlayerLines, Core.lua), then the place's own lines.
--   1. name in class colour, allied guild's tag (and the crown for a group's leader);
--   2. level and class, AFK, offline;
--   3. the allied guild's name;
--   4. La Taverne version (orange when older than mine), or "doesn't have the addon" (an online
--      guildmate never heard from);
--   5. an allied player: checked or not (Vouch);
--   6. last heard from, when the place gives it (info.seen).
-- Only what's known here (Guild roster, Presence, Vouch, versions): nothing is asked or sent.

local L = ns.L

local PlayerTip = {}
ns.PlayerTip = PlayerTip

-- info (all optional, what the place knows better): class, level, tag, guild, crown, afk,
-- offline, seen; noState: the place says the checked-or-not line itself (the Alliance page). Returns the lines, the first one the title (as UIKit's ShowTooltip takes them).
function PlayerTip.Lines(name, info)
    info = info or {}
    local K = ns.UIKit
    local key = ns.NameKey(name)
    local member = ns.Guild:GetMember(name)
    local heard = ns.Presence:Get(name)
    local looks = not member and ns.Vouch:Looks(name) or nil
    local class = info.class or (member and member.class) or (heard and heard.class) or (looks and looks.class)
    local level = tonumber(info.level) or (member and member.level) or (heard and heard.level) or (looks and looks.level)
    local guild = not member and (info.guild or (looks and looks.guild) or ns.Vouch:GetGuild(name)) or nil
    local tag = info.tag or (guild and ns.Alliance:GetTag(guild)) or nil
    local lines = { K.NameText(name, class, tag) .. (info.crown and (" " .. K.CROWN) or "") }

    local second = {}
    if level and level > 0 then second[#second + 1] = format(L["Level %d"], level) end
    local className = class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
    if className then second[#second + 1] = className end
    local text = table.concat(second, " ")
    if info.afk then text = text .. "  |cffff9900" .. L["(AFK)"] .. "|r" end
    if info.offline then text = text .. "  |cff808080" .. L["offline"] .. "|r" end
    if text ~= "" then lines[#lines + 1] = "|cffffffff" .. text .. "|r" end
    if guild then lines[#lines + 1] = "|cff8fb8e8" .. guild .. "|r" end

    local ver = ns.IsMe(name) and ns.version or ns.Comm:GetVersion(name)
    if ver and ver ~= "?" then
        local old = ns.version ~= "?" and ns.CompareVersions(ver, ns.version) < 0
        lines[#lines + 1] = "|cff808080La Taverne v" .. ver .. "|r" .. (old and ("  |cffff9900" .. L["(old version)"] .. "|r") or "")
    elseif heard or (looks and looks.seen) then
        lines[#lines + 1] = "|cff808080La Taverne|r"
    elseif member and member.online then
        lines[#lines + 1] = "|cff808080" .. L["Doesn't have the La Taverne addon"] .. "|r"
    end
    if guild and not info.noState then
        local state = ns.Vouch:Describe(name)
        if state then lines[#lines + 1] = state end
    end
    if info.seen then lines[#lines + 1] = "|cff808080" .. L["Last heard from:"] .. " " .. K.Ago(info.seen) .. "|r" end

    for _, spec in ipairs(ns.ActiveParts(ns.playerLines)) do spec.lines(name, key, lines, info) end
    return lines
end

-- The tooltip on owner: the lines above, then extra (a list of lines, or a function giving one,
-- read when shown).
function PlayerTip.Show(owner, name, info, extra)
    local lines = PlayerTip.Lines(name, info)
    if type(extra) == "function" then extra = extra() end
    for _, line in ipairs(extra or {}) do lines[#lines + 1] = line end
    ns.UIKit.ShowTooltip(owner, lines)
end

-- Only the modules' lines, added to a tooltip that has its own look (the map's dots).
function PlayerTip.AddModuleLines(tooltip, name)
    local lines = {}
    for _, spec in ipairs(ns.ActiveParts(ns.playerLines)) do spec.lines(name, ns.NameKey(name), lines, {}) end
    for _, line in ipairs(lines) do tooltip:AddLine(line, 1, 1, 1, true) end
end

-- A mouse area over a label (a player's name in a row), as wide as its text: hit:Set(name, info,
-- extra) after the label's text is set; hit:Set(nil) for no tooltip.
function PlayerTip.Hit(parent, label)
    local hit = CreateFrame("Frame", nil, parent)
    hit:SetPoint("TOPLEFT", label, "TOPLEFT", -2, 2)
    hit:SetPoint("BOTTOMLEFT", label, "BOTTOMLEFT", -2, -2)
    hit:SetWidth(40)
    hit:EnableMouse(true)
    hit:SetScript("OnEnter", function(self)
        if self.name then PlayerTip.Show(self, self.name, self.info, self.extra) end
    end)
    hit:SetScript("OnLeave", GameTooltip_Hide)
    function hit:Set(name, info, extra)
        self.name, self.info, self.extra = name, info, extra
        local width = label:GetStringWidth() or 0
        local room = label:GetWidth() or 0
        if room > 0 and width > room then width = room end
        self:SetWidth(math.max(20, width + 4))
        self:SetShown(name ~= nil)
    end
    return hit
end
