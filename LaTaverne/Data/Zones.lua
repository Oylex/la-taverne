-- Zones of both continents, by uiMapID (the same in every client language: names come from the
-- game, C_Map.GetMapInfo), with their level ranges where they have one.
--
-- The level ranges come from OpenMap (Data/Forever/Levels.lua), which took them from the Warcraft
-- Wiki's "Zones by level (original)" page and each WoW Forever zone's own page. The game's
-- tables don't carry them. Its notice:
--
--   MIT License
--
--   Copyright (c) 2026 OpenMap contributors
--
--   Permission is hereby granted, free of charge, to any person obtaining a copy
--   of this software and associated documentation files (the "Software"), to deal
--   in the Software without restriction, including without limitation the rights
--   to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
--   copies of the Software, and to permit persons to whom the Software is
--   furnished to do so, subject to the following conditions:
--
--   The above copyright notice and this permission notice shall be included in all
--   copies or substantial portions of the Software.
--
--   THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
--   IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
--   FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
--   AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
--   LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
--   OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
--   SOFTWARE.
--
-- A zone missing here (a city...) still works where a uiMapID is enough: it has no range, so it
-- fits any level.
local ADDON, ns = ...
ns.PerfMark("Zones")

-- [uiMapID] = { min, max }
ns.Zones = {
    -- Eastern Kingdoms
    [1416] = { 30, 40 },   -- Alterac Mountains
    [1417] = { 30, 40 },   -- Arathi Highlands
    [1418] = { 35, 45 },   -- Badlands
    [1419] = { 45, 55 },   -- Blasted Lands
    [1420] = { 1, 10 },    -- Tirisfal Glades
    [1421] = { 10, 20 },   -- Silverpine Forest
    [1422] = { 51, 58 },   -- Western Plaguelands
    [1423] = { 53, 60 },   -- Eastern Plaguelands
    [1424] = { 20, 30 },   -- Hillsbrad Foothills
    [1425] = { 40, 50 },   -- The Hinterlands
    [1426] = { 1, 10 },    -- Dun Morogh
    [1427] = { 45, 50 },   -- Searing Gorge
    [1428] = { 50, 58 },   -- Burning Steppes
    [1429] = { 1, 10 },    -- Elwynn Forest
    [1430] = { 55, 60 },   -- Deadwind Pass
    [1431] = { 18, 30 },   -- Duskwood
    [1432] = { 10, 20 },   -- Loch Modan
    [1433] = { 15, 25 },   -- Redridge Mountains
    [1434] = { 30, 45 },   -- Stranglethorn Vale
    [1435] = { 35, 45 },   -- Swamp of Sorrows
    [1436] = { 10, 20 },   -- Westfall
    [1437] = { 20, 30 },   -- Wetlands
    -- Kalimdor
    [1411] = { 1, 10 },   -- Durotar
    [1412] = { 1, 10 },   -- Mulgore
    [1413] = { 10, 25 },  -- The Barrens
    [1438] = { 1, 10 },   -- Teldrassil
    [1439] = { 10, 20 },  -- Darkshore
    [1440] = { 18, 30 },  -- Ashenvale
    [1441] = { 25, 35 },  -- Thousand Needles
    [1442] = { 15, 27 },  -- Stonetalon Mountains
    [1443] = { 30, 40 },  -- Desolace
    [1444] = { 40, 50 },  -- Feralas
    [1445] = { 35, 45 },  -- Dustwallow Marsh
    [1446] = { 40, 50 },  -- Tanaris
    [1447] = { 45, 55 },  -- Azshara
    [1448] = { 48, 55 },  -- Felwood
    [1449] = { 48, 55 },  -- Un'Goro Crater
    [1450] = { 55, 60 },  -- Moonglade
    [1451] = { 55, 60 },  -- Silithus
    [1452] = { 55, 60 },  -- Winterspring
    -- WoW Forever's own (OpenMap, from each zone's Warcraft Wiki page)
    [2548] = { 35, 45 },             -- Riverglades
    [2521] = { 1, 12 },              -- Zephras Isle
}

-- A zone's level range: min, max, or nil (a city, a zone without one, an unknown zone).
function ns.ZoneRange(mapID)
    local z = type(mapID) == "number" and ns.Zones[mapID]
    if z and z[1] and z[2] then return z[1], z[2] end
    return nil
end
