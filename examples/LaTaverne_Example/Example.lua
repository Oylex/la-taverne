-- La Taverne Example module: the smallest module that uses every part of the API (MODULES.md).
-- "Wave": a button sends a wave to my guild and the allied guilds; the module's tab lists who
-- waved, and a player who waved gets a line in La Taverne's tooltips.

local LT = LaTaverne
if not LT or LT.API < 1 then return end

local m = LT:RegisterModule({
    key = "Example_Wave",
    label = "Example: waves",
    description = "Wave at your guild and the allied guilds (an example module).",
    addon = "LaTaverne_Example",
    messages = { "WAVE" },
    offByDefault = true,
})

local waves = {} -- [name] = { name, guild, time }
local list = {}  -- the same, newest first, for the tab
local panel

local function Refresh()
    wipe(list)
    for _, w in pairs(waves) do list[#list + 1] = w end
    table.sort(list, function(a, b) return a.time > b.time end)
    if panel and panel:IsVisible() then LT:Kit().SetListData(panel.box, list) end
end

-- Someone waved (guild or allies). info.scope: "guild" or "ally"; info.tag: the allied guild's tag.
m:On("WAVE", function(sender, payload, info)
    if info.isSelf then return end
    waves[sender] = { name = sender, guild = info.tag or info.guild, time = time(), text = payload.text }
    if LaTaverneExampleDB and LaTaverneExampleDB.chat ~= false then
        print(("|cffffd100La Taverne example:|r %s waves%s"):format(sender, payload.text and (": " .. payload.text) or "."))
    end
    Refresh()
end)

local function Wave()
    local sentGuild = m:Send("WAVE", { text = "o/" }, "guild")
    local sentAlly = m:Send("WAVE", { text = "o/" }, "ally")
    print(("|cffffd100La Taverne example:|r wave sent (guild %s, allies %s)"):format(tostring(sentGuild), tostring(sentAlly)))
end

-- Its tab: a title, a button, the list.
m:RegisterTab({
    key = "waves", label = "Waves", order = 200,
    icon = "Interface\\Icons\\Spell_Holy_PrayerOfSpirit",
    pages = { "example_waves" },
    build = {
        example_waves = function()
            local K = LT:Kit()
            local p = K.NewPanel()
            K.NewPageTitle(p, "Waves", { "Waves", "An example module: who waved at you, newest first." })
            local button = K.NewButton(p, "Wave", 120)
            button:SetPoint("TOPRIGHT", -2, -4)
            button:SetScript("OnClick", Wave)
            p.box = K.NewScrollList(p, 26, function(row, w)
                if not row.name then
                    K.RowBackground(row)
                    row.name = K.NewLabel(row, "")
                    row.name:SetPoint("LEFT", 8, 0)
                    row.when = K.NewLabel(row, "", "GameFontDisableSmall")
                    row.when:SetPoint("RIGHT", -8, 0)
                    row:SetScript("OnEnter", function(self) K.PlayerTooltip(self, self.wave.name) end)
                    row:SetScript("OnLeave", GameTooltip_Hide)
                end
                row.wave = w
                row.name:SetText(w.name .. (w.guild and ("  |cff8fb8e8[" .. w.guild .. "]|r") or ""))
                row.when:SetText(date("%H:%M", w.time))
            end)
            p.box:SetPoint("TOPLEFT", 0, -40)
            p.box:SetPoint("BOTTOMRIGHT", -20, 0)
            function p:Refresh() K.SetListData(self.box, list) end
            panel = p
            return p
        end,
    },
    badge = function() return 0 end,
})

-- Its line in Options (after La Taverne's own sections).
m:RegisterOptions({ order = 200, build = function(S)
    S.Section("Example: waves")
    S.Check("A chat line when someone waves", nil,
        function() return LaTaverneExampleDB.chat ~= false end,
        function(on) LaTaverneExampleDB.chat = on end)
end })

-- A line in every La Taverne tooltip of a player who waved.
m:RegisterPlayerLines({ order = 50, lines = function(name, _, lines)
    local w = waves[name]
    if w then lines[#lines + 1] = "|cff20ff20Waved at " .. date("%H:%M", w.time) .. "|r" end
end })

-- Its own saved data: the game reads it after this file, then says ADDON_LOADED.
LaTaverneExampleDB = {}
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, _, name)
    if name ~= "LaTaverne_Example" then return end
    LaTaverneExampleDB = LaTaverneExampleDB or {}
    self:UnregisterEvent("ADDON_LOADED")
end)
