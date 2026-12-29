-- WoW Forever dungeon list, with level ranges and group size.
-- fr = French name when known; otherwise the English name is shown.
-- size = 10 for 10-player dungeons (technically raids). Default is 5. raid = true: a raid (its size).
-- bg = true: a battleground (a group of 5 at most: the most the game queues together).
-- entrance = the entrance's name, for tooltips, when the dungeon is named after its wing instead.
-- faction = "Horde" / "Alliance" for dungeons only one faction can reach: hidden from the other.
local ADDON, ns = ...
ns.PerfMark("Dungeons")

ns.Dungeons = {
    -- Names and level ranges as the game's own dungeon finder shows them (frFR client, 2026-11),
    -- except Stratholme: the names players use, the game's (its two gates) as the entrance.
    { key = "HOT",      min = 13, max = 20, en = "The Hall of Thanes",              fr = "La salle des Thanes" },
    { key = "RFC",      min = 13, max = 18, en = "Ragefire Chasm",                  fr = "Gouffre de Ragefeu", faction = "Horde" },
    { key = "ROL",      min = 15, max = 22, en = "Ruins of Lordaeron",              fr = "Ruines de Lordaeron" },
    { key = "WC",       min = 15, max = 24, en = "Wailing Caverns",                 fr = "Cavernes des lamentations" },
    { key = "DM",       min = 17, max = 26, en = "The Deadmines",                   fr = "Mortemines" },
    { key = "SFK",      min = 20, max = 30, en = "Shadowfang Keep",                 fr = "Donjon d’Ombrecroc" },
    { key = "BFD",      min = 24, max = 32, en = "Blackfathom Deeps",               fr = "Profondeurs de Brassenoire" },
    { key = "STOCKS",   min = 24, max = 32, en = "The Stockade",                    fr = "Prison de Stormwind" },
    { key = "EXCAV",    min = 26, max = 33, en = "Excavation Site: Wetlands",       fr = "Excavations : les Paluns" },
    { key = "DALARAN",  min = 28, max = 35, en = "City of Dalaran",                 fr = "Cité de Dalaran" },
    { key = "GNOMER",   min = 29, max = 38, en = "Gnomeregan",                      fr = "Gnomeregan" },
    { key = "RFK",      min = 29, max = 38, en = "Razorfen Kraul",                  fr = "Kraal de Tranchebauge" },
    { key = "SMGY",     min = 30, max = 38, en = "Scarlet Monastery: Graveyard",    fr = "Cimetière Écarlate" },
    { key = "SMLIB",    min = 33, max = 41, en = "Scarlet Monastery: Library",      fr = "Bibliothèque Écarlate" },
    { key = "DROWNED",  min = 35, max = 42, en = "The Drowned City",                fr = "La cité Submergée" },
    { key = "SMARM",    min = 36, max = 44, en = "Scarlet Monastery: Armory",       fr = "Armurerie Écarlate" },
    { key = "RFD",      min = 37, max = 46, en = "Razorfen Downs",                  fr = "Souilles de Tranchebauge" },
    { key = "SMCATH",   min = 38, max = 46, en = "Scarlet Monastery: Cathedral",    fr = "Cathédrale Écarlate" },
    { key = "KROLDOK",  min = 40, max = 47, en = "Krol'dok Stronghold",             fr = "Bastion Krol’dok" },
    { key = "ULDA",     min = 41, max = 51, en = "Uldaman",                         fr = "Uldaman" },
    { key = "ZF",       min = 44, max = 54, en = "Zul'Farrak",                      fr = "Zul’Farrak" },
    { key = "MARA",     min = 46, max = 55, en = "Maraudon",                        fr = "Maraudon" },
    { key = "ALCAZ",    min = 48, max = 55, en = "Alcaz Prison",                    fr = "Prison d’Alcaz" },
    { key = "ST",       min = 50, max = 60, en = "Sunken Temple",                   fr = "Temple Englouti" },
    { key = "BRD",      min = 52, max = 60, en = "Blackrock Depths",                fr = "Profondeurs de Rochenoire" },
    { key = "DMEAST",   min = 54, max = 60, en = "Dire Maul - East",                fr = "Haches-Tripes (est)" },
    { key = "BLACKMAW", min = 55, max = 60, en = "Blackmaw Hold",                   fr = "Repaire des Noiregueules" },
    { key = "LBRS",     min = 55, max = 60, en = "Lower Blackrock Spire",           fr = "Bas du pic Rochenoire" },
    { key = "DMNORTH",  min = 56, max = 60, en = "Dire Maul - North",               fr = "Haches-Tripes (nord)" },
    { key = "DMWEST",   min = 56, max = 60, en = "Dire Maul - West",                fr = "Haches-Tripes (ouest)" },
    { key = "SCHOLO",   min = 58, max = 60, en = "Scholomance",                     fr = "Scholomance" },
    { key = "SHAPER",   min = 58, max = 60, en = "Shaper's Terrace",                fr = "La terrasse du Façonneur" },
    { key = "STRATLIVE",min = 58, max = 60, en = "Stratholme - Living",             fr = "Stratholme (vivants)",
      entrance = { en = "Main Gate", fr = "porte principale" } },
    { key = "STRATUD",  min = 58, max = 60, en = "Stratholme - Undead",             fr = "Stratholme (morts-vivants)",
      entrance = { en = "Service Entrance", fr = "porte de service" } },
    { key = "UBRS",     min = 59, max = 60, en = "Upper Blackrock Spire",           fr = "Sommet du pic Rochenoire", size = 10 },
    -- Raids (raid = true): the Raid type of the create form, smallest first. Versions before them
    -- show an unknown key as "Other (see note)" with the title: a raid's group carries its name.
    -- Level 60 only (the game doesn't let a 59 in): "At my level" takes no margin for them.
    { key = "BARROW",   min = 60, max = 60, en = "Barrow Deeps",                    fr = "Les profondeurs des Saisons", size = 10, raid = true },
    { key = "HYJAL",    min = 60, max = 60, en = "Hyjal Summit",                    fr = "Sommet d’Hyjal",     size = 20, raid = true },
    { key = "ONYXIA",   min = 60, max = 60, en = "Onyxia's Lair",                   fr = "Le repaire d’Onyxia", size = 40, raid = true },
    -- Battlegrounds (bg = true): the Battleground type. Queued as a group of 5 at most, whatever
    -- the battleground's own size (players: each side's). Closed below their first level, open to
    -- everyone from it: no difficulty, only a minimum level. Versions before them show an unknown
    -- key as "Other (see note)" with the title: a battleground's group carries its name.
    { key = "WSG",      min = 10, max = 60, en = "Warsong Gulch",                   fr = "Goulet des Chanteguerres", bg = true, players = 10 },
    { key = "AB",       min = 20, max = 60, en = "Arathi Basin",                    fr = "Bassin Arathi",            bg = true, players = 15 },
    { key = "DARKSPEAR",min = 30, max = 60, en = "Darkspear Islands",               fr = "Îles des Sombrelances",    bg = true, players = 15 },
    { key = "AV",       min = 20, max = 60, en = "Alterac Valley",                  fr = "Vallée d’Alterac",         bg = true, players = 40 },
    -- Also the last activity type (below): kept in this list for the filters and wanted dungeons.
    { key = "OTHER",                        en = "Other (see note)",                fr = "Autre (voir la note)",
      activity = true, short = { en = "Other", fr = "Autre" }, icon = "Interface\\Icons\\INV_Misc_QuestionMark" },
    -- Debug mode only: a group that fills up with two testers (full, in progress, looking again).
    { key = "TEST2",                        en = "Test dungeon",                    fr = "Donjon de test", size = 2, test = true },
}

-- Activities: groups that aren't dungeons. Posted as any group, with the type's key in place of
-- a dungeon, a title, a zone (uiMapID) and any size from 2 to 40. Versions before 1.6 show an
-- unknown key as "Other (see note)" with the title, and never announce it. Never rename a key.
local OTHER_ACTIVITY
for _, d in ipairs(ns.Dungeons) do if d.key == "OTHER" then OTHER_ACTIVITY = d end end
ns.Activities = {
    { key = "QUEST",     en = "Quests",     fr = "Quêtes",       activity = true, icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
    { key = "WORLDBOSS", en = "World boss", fr = "Boss mondial", activity = true, icon = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" },
    { key = "FARM",      en = "Farm",       fr = "Farm",         activity = true, icon = "Interface\\Icons\\INV_Misc_Bag_10" },
    { key = "PVP",       en = "PvP",        fr = "JcJ",          activity = true, icon = "Interface\\Icons\\Ability_DualWield" },
    OTHER_ACTIVITY,
}

local byKey = {}
for _, d in ipairs(ns.Dungeons) do byKey[d.key] = d end
for _, d in ipairs(ns.Activities) do byKey[d.key] = d end

local french = GetLocale() == "frFR"

local function Name(d)
    return (french and d.fr) or d.en
end

-- Dungeon names in the other languages La Taverne knows, for tooltips (Options: one switch per
-- language, the client's own language left out). name = the language's name, a Locale key.
ns.DUNGEON_LANGUAGES = {
    { key = "en", name = "English", get = function(d) return d.en end },
    { key = "fr", name = "French", get = function(d) return d.fr or d.en end },
}
local CLIENT_LANGUAGE = french and "fr" or "en"

-- The languages other than the client's: { key, name, get }.
function ns.OtherDungeonLanguages()
    local out = {}
    for _, lang in ipairs(ns.DUNGEON_LANGUAGES) do
        if lang.key ~= CLIENT_LANGUAGE then out[#out + 1] = lang end
    end
    return out
end

-- A dungeon's (entry or key) name in each language switched on in Options, for its tooltips: each
-- is a second title, the same as the first one but for the name. Not when it's the same name (the
-- title would be there twice). Empty when none.
function ns.DungeonOtherNames(d)
    if type(d) == "string" then d = ns.DungeonByKey(d) end
    local out = {}
    if not d or d.test or d.activity then return out end -- (activities: no other names)
    local shown = ns.db and ns.db.dungeonLanguages or {}
    for _, lang in ipairs(ns.OtherDungeonLanguages()) do
        local name = lang.get(d)
        if shown[lang.key] and name and name ~= Name(d) then out[#out + 1] = name end
    end
    return out
end

-- The bosses of each dungeon and raid: their encounter IDs, as ENCOUNTER_END and BOSS_KILL give
-- them. From the game's own table (DungeonEncounter, build 1.60.1.71619, wago.tools), the normal
-- difficulty; the wings of one instance split by hand. Left out, so that a whole run can reach the
-- total: rare spawns and bosses only summoned with an item.
local BOSSES = {
    HOT = "3493 3495 3494 3496", RFC = "2732 2733 2734 2735", ROL = "3353 3357 3355 3408 3411 3412 3354",
    WC = "585 586 587 588 589 590 591 592", DM = "2741 2742 2743 2744 2745 2746 2747",
    SFK = "2748 2749 2750 2751 2752 2753 2754 2755", BFD = "2916 2915 2914 2913 2912 2911 2910",
    STOCKS = "2756 2757 2758 2759 2760", EXCAV = "3480 3481 3482",
    DALARAN = "3298 3299 3300 3301 3302 3310 3311 3312 3303", GNOMER = "2768 2769 2770 2771 2772",
    RFK = "2773 2774 2775 2776 2777 2778", SMGY = "444 2779", SMLIB = "446 447", SMARM = "448", SMCATH = "449 450",
    DROWNED = "3474 3475 3476 3478 3511 3479", RFD = "2780 2781 2782 2784 2785", KROLDOK = "3450 3452 3453 3449 3451",
    ULDA = "547 548 549 1887 551 552 553 554", ZF = "593 594 595 596 597 598 599 600",
    MARA = "422 423 427 424 425 426 428 429", ALCAZ = "3403 3410 3418 3415 3409",
    ST = "3582 3583 3584 3585 3586 3587 3588 3589",
    BRD = "227 228 229 230 232 234 235 236 237 238 239 240 241 2791 242 243 244 2789 2790",
    DMEAST = "343 344 345 2792 346", DMNORTH = "362 363 364 365 366 367 368", DMWEST = "350 347 348 349 361",
    BLACKMAW = "3315 3316 3327 3322 3334 3323 3336", LBRS = "267 268 269 270 272 274 273 275", UBRS = "3062 3063 3068 3069",
    SCHOLO = "2805 2804 2811 2809 2813 2810 2803 2802 2808 2812 2807 2806 2801",
    SHAPER = "3498 3499 3500 3501 3507 3503 3504 3597 3505 3600 3502",
    STRATLIVE = "473 474 476 475 477 478 472 2797", STRATUD = "479 480 481 482 483 484",
    BARROW = "3491 3483 3484 3489 3486 3485 3487 3490 3488",
    HYJAL = "3337 3338 3339 3340 3341 3342 3343 3344 3345 3346 3347 3348 3349", ONYXIA = "1084",
}

-- A dungeon's bosses, { [encounter ID] = true }, and how many. Nil when it has none (an activity).
local bossSets = {}
function ns.DungeonBosses(key)
    if not BOSSES[key] then return nil, 0 end
    if not bossSets[key] then
        local set, n = {}, 0
        for id in BOSSES[key]:gmatch("%d+") do set[tonumber(id)], n = true, n + 1 end
        bossSets[key] = { set = set, n = n }
    end
    return bossSets[key].set, bossSets[key].n
end

-- Tooltip line for a dungeon's entrance, "Entrance: Main Gate"; nil for a dungeon without one.
function ns.DungeonEntrance(d)
    if not (d and d.entrance) then return nil end
    return format(ns.L["%s: %s"], "|cff808080" .. ns.L["Entrance"] .. "|r", Name(d.entrance))
end

-- The dungeon entry for a key (nil when unknown).
function ns.DungeonByKey(key)
    return byKey[key]
end

-- The key a group's dungeon counts as here: a dungeon this version doesn't know (added later, or
-- a group that isn't a dungeon) counts as "Other (see note)": its name, filters, wanted dungeons.
function ns.DungeonKey(key)
    return byKey[key] and key or "OTHER"
end

function ns.DungeonName(key)
    return Name(byKey[ns.DungeonKey(key)])
end

-- Is this key a raid?
function ns.IsRaid(key)
    local d = byKey[key]
    return d ~= nil and d.raid == true
end

-- Is this key a battleground?
function ns.IsBattleground(key)
    local d = byKey[key]
    return d ~= nil and d.bg == true
end

-- Can a player of this level enter it? Only raids and battlegrounds say no (below their first
-- level: the game won't let them in); a dungeon too hard is still the player's call. level: mine
-- when nil.
function ns.CanEnter(key, level)
    local d = byKey[key]
    if not (d and (d.raid or d.bg) and d.min) then return true end
    return (level or UnitLevel("player") or 0) >= d.min
end

-- Is this key an activity type (Other included)? An unknown key counts as Other.
function ns.IsActivity(key)
    return byKey[ns.DungeonKey(key)].activity == true
end

-- An activity type's name ("Quests", "Other": short, without "(see note)").
function ns.ActivityName(key)
    local d = byKey[ns.DungeonKey(key)]
    return (d.short and Name(d.short)) or Name(d)
end

-- A dungeon's, raid's or activity type's name for lists of them (availability): an activity
-- type's with its icon, and short ("Other").
function ns.KindName(key)
    if ns.IsActivity(key) then return ns.ActivityIcon(key) .. " " .. ns.ActivityName(key) end
    return ns.DungeonName(key)
end

-- An activity type's icon as text, for labels and chat lines.
function ns.ActivityIcon(key, size)
    local d = byKey[ns.DungeonKey(key)]
    return d.icon and format("|T%s:%d:%d|t", d.icon, size or 14, size or 14) or ""
end

-- The zone a map belongs to (a city's or a cave's own map read as its zone): its uiMapID, or nil.
local ZONE_TYPE = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
function ns.ZoneMap(mapID)
    if not (C_Map and C_Map.GetMapInfo) then return nil end
    for _ = 1, 5 do
        if type(mapID) ~= "number" then return nil end
        local ok, info = pcall(C_Map.GetMapInfo, mapID)
        if not ok or not info then return nil end
        local kind = tonumber(info.mapType)
        if not kind or kind <= ZONE_TYPE or not info.parentMapID or info.parentMapID == 0 then
            return kind == ZONE_TYPE and mapID or nil
        end
        mapID = info.parentMapID
    end
    return nil
end

-- The zone I'm in (uiMapID), nil in an instance or when the game doesn't say.
function ns.MyZone()
    if IsInInstance and IsInInstance() then return nil end
    if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
    local ok, mapID = pcall(C_Map.GetBestMapForUnit, "player")
    return ok and ns.ZoneMap(mapID) or nil
end

-- A zone's name in my language, or nil.
function ns.ZoneName(mapID)
    if type(mapID) ~= "number" or not (C_Map and C_Map.GetMapInfo) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    return ok and info and type(info.name) == "string" and info.name ~= "" and info.name or nil
end

-- Text for a search that ignores case and accents: lower case, accented letters to their plain
-- letter, apostrophes and hyphens as spaces ("Marécage d’Âprefange" -> "marecage d aprefange").
local FOLD = {
    ["à"] = "a", ["â"] = "a", ["ä"] = "a", ["á"] = "a", ["À"] = "a", ["Â"] = "a", ["Ä"] = "a", ["Á"] = "a",
    ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["É"] = "e", ["È"] = "e", ["Ê"] = "e", ["Ë"] = "e",
    ["î"] = "i", ["ï"] = "i", ["í"] = "i", ["Î"] = "i", ["Ï"] = "i", ["Í"] = "i",
    ["ô"] = "o", ["ö"] = "o", ["ó"] = "o", ["Ô"] = "o", ["Ö"] = "o", ["Ó"] = "o",
    ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["ú"] = "u", ["Ù"] = "u", ["Û"] = "u", ["Ü"] = "u", ["Ú"] = "u",
    ["ç"] = "c", ["Ç"] = "c", ["ñ"] = "n", ["Ñ"] = "n", ["œ"] = "oe", ["Œ"] = "oe",
    ["’"] = " ", ["'"] = " ", ["-"] = " ",
}
function ns.FoldText(text)
    if type(text) ~= "string" then return "" end
    text = text:gsub("[%z\1-\127\194-\244][\128-\191]*", function(c) return FOLD[c] end)
    return (text:lower():gsub("%s+", " "))
end

-- A level range as text, "40-50"; nil without one.
function ns.ZoneRangeText(mapID)
    local min, max = ns.ZoneRange(mapID)
    return min and (min .. "-" .. max) or nil
end

-- "Tanaris (40-50)": a zone's name with its range, for the zone field.
function ns.ZoneLabel(mapID)
    local name = ns.ZoneName(mapID)
    if not name then return nil end
    local range = ns.ZoneRangeText(mapID)
    return range and (name .. " (" .. range .. ")") or name
end

-- Every zone of Data/Zones.lua the game can name, by name: { mapID, name, fold }. Built once.
local zoneList
function ns.ZoneList()
    if zoneList then return zoneList end
    local out = {}
    for mapID in pairs(ns.Zones or {}) do
        local name = ns.ZoneName(mapID)
        if name then out[#out + 1] = { mapID = mapID, name = name, fold = ns.FoldText(name) } end
    end
    table.sort(out, function(a, b) return a.fold < b.fold end)
    if #out > 0 then zoneList = out end
    return out
end

-- The zones for my level, for the zone field's list before anything is typed: those whose range
-- is on average above my level, lowest first; then (near the level cap) the others, closest
-- first. Zones without a range go last, by name.
function ns.ZonesAhead(level)
    local ahead, behind, none = {}, {}, {}
    for _, z in ipairs(ns.ZoneList()) do
        local min, max = ns.ZoneRange(z.mapID)
        if not min then
            none[#none + 1] = z
        else
            local avg = (min + max) / 2
            local list = avg > level and ahead or behind
            list[#list + 1] = { zone = z, avg = avg }
        end
    end
    table.sort(ahead, function(a, b) if a.avg ~= b.avg then return a.avg < b.avg end return a.zone.fold < b.zone.fold end)
    table.sort(behind, function(a, b) if a.avg ~= b.avg then return a.avg > b.avg end return a.zone.fold < b.zone.fold end)
    local out = {}
    for _, e in ipairs(ahead) do out[#out + 1] = e.zone end
    for _, e in ipairs(behind) do out[#out + 1] = e.zone end
    for _, z in ipairs(none) do out[#out + 1] = z end
    return out
end

-- Can I pick this dungeon? The test dungeon only exists in debug mode, and faction dungeons
-- only for their faction.
function ns.DungeonShown(d)
    if d.test and not ns.Guild:IsSandbox() then return false end
    if d.faction and d.faction ~= UnitFactionGroup("player") then return false end
    return true
end

-- Group size for a dungeon: 5, or 10 for 10-player dungeons.
function ns.DungeonSize(key)
    local d = byKey[key]
    return (d and d.size) or 5
end

-- Difficulty colors of the game's quest log (QuestDifficultyColors), with fallbacks.
local DIFFICULTY_FALLBACK = {
    impossible    = "ff2020", -- red (and skull)
    verydifficult = "ff8040", -- orange
    difficult     = "ffff00", -- yellow
    standard      = "40c040", -- green
    trivial       = "808080", -- gray
}
local function DifficultyHex(kind)
    local c = QuestDifficultyColors and QuestDifficultyColors[kind]
    if c and c.r then
        return format("%02x%02x%02x", c.r * 255, c.g * 255, c.b * 255)
    end
    return DIFFICULTY_FALLBACK[kind]
end

-- The highest level that is gray for a player of this level (none up to level 5), as in the
-- game's mob / quest color table.
local function GrayLevel(level)
    if level <= 5 then return 0 end
    if level < 40 then return level - math.floor(level / 10) - 5 end
    if level < 50 then return level - 9 end
    if level < 60 then return level - math.floor(level / 5) - 1 end
    return level - 9
end

-- The game's "con" color for something of level target, seen by a player of this level:
--   red (impossible)      5 or more levels above (skull from 10: red too)
--   orange (verydifficult) 3 or 4 above
--   yellow (difficult)    2 below to 2 above
--   green (standard)      lower, but above the gray level
--   gray (trivial)        at or under the gray level
function ns.LevelDifficulty(target, level)
    local diff = target - level
    if diff >= 5 then return "impossible" end
    if diff >= 3 then return "verydifficult" end
    if diff >= -2 then return "difficult" end
    if target > GrayLevel(level) then return "standard" end
    return "trivial"
end

-- How hard a dungeon is for a player of this level: the con color of the middle of its range
-- (its mobs are around there). E.g. The Hall of Thanes 13-20 (middle 17): yellow at 15 to 19,
-- orange at 13-14, red under 13, green from 20, gray from 25.
function ns.DungeonDifficulty(d, level)
    if not (d and d.min and d.max) then return nil end
    level = level or UnitLevel("player") or 0
    -- A raid or a battleground: closed below its level, whatever the con color would say.
    if (d.raid or d.bg) and level < d.min then return "impossible" end
    -- A battleground from its level: open, no harder at one level than another. The color of a
    -- raid at 60 (yellow), not a gradient over its range.
    if d.bg then return "difficult" end
    return ns.LevelDifficulty(math.ceil((d.min + d.max) / 2), level)
end

-- The dungeon's difficulty color for me, as "rrggbb" (white when it has no range).
function ns.DungeonColor(d)
    local kind = ns.DungeonDifficulty(d)
    return kind and DifficultyHex(kind) or "ffffff"
end

-- The level range in that color ("" when it has none; one level alone: "60").
function ns.DungeonRange(d)
    if not (d and d.min) then return "" end
    return "|cff" .. ns.DungeonColor(d) .. d.min .. (d.max ~= d.min and ("-" .. d.max) or "") .. "|r"
end

-- Name (and size when it's not 5) without the range, in the difficulty color. name: in place of
-- its own (its name in another language).
function ns.DungeonColoredName(d, name)
    local label = name or Name(d)
    if d.size and d.size ~= 5 then label = label .. " (" .. d.size .. ")" end
    return "|cff" .. ns.DungeonColor(d) .. label .. "|r"
end

-- Name with level range, all in the difficulty color, for one-line texts.
function ns.DungeonLabel(d, name)
    if not d.min then return ns.DungeonColoredName(d, name) end
    return ns.DungeonColoredName(d, name) .. " " .. ns.DungeonRange(d)
end
