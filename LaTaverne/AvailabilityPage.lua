local ADDON, ns = ...
ns.PerfMark("AvailabilityPage")

-- The "players" page: the "I'm available" form alone (GroupsKit.lua's), opened from the Group
-- finder's "Looking for..." button, my availability on its Me line, the minimap menu and the
-- [Available] chat link. Back (or done) returns to the Group finder, where available players are
-- listed.

local K, G = ns.UIKit, ns.GroupKit

local function BuildAvailabilityPage()
    local panel = K.NewPanel()
    panel.form = G.BuildAvailabilityForm(panel, function() ns.UI:ShowPage("browse") end)
    panel.form:Show()
    -- (UI.OpenAvailability: ShowPage("players") then ShowForm(true); false: back to the list)
    function panel:ShowForm(on)
        if not on then ns.UI:ShowPage("browse") end
    end
    function panel:Refresh() self.form:Refresh() end
    return panel
end
ns.BuildAvailabilityPage = BuildAvailabilityPage
