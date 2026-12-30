local ADDON, ns = ...
ns.PerfMark("Demo")

-- Demo mode (/taverne demo): the window fills with made-up players, groups and guilds, to take
-- screenshots of La Taverne in use. Display only: nothing goes out and nothing that comes in is
-- handled (Comm), the buttons do nothing, and the real data (saved or not) is never touched:
-- the window just asks these made-up answers instead. For the session: a /reload ends it.
-- Every page shows made-up data only (groups, activities, availability, the alliance and its
-- relays, recruiting, professions answers, auto-invite, the setup, the map's dots and zone
-- calls, my guild's name, my favorites and notes): only my own character and the game's own
-- things (my party, the guild's ranks) are real. The Guild relay tab hides (a diagnostic page). Works with or without test mode (the test badge and
-- the Debug tab hide while it's on).

local Demo = ns.NewModule("Demo")
local L = ns.L

-- Made-up names ("Firstname Lastname", like WoW Forever's) and classes.
local NAMES = {
    { "Aldren Corbeau", "WARRIOR" }, { "Mira Vallon", "PRIEST" }, { "Thoren Brisefer", "PALADIN" },
    { "Elsa Moreau", "MAGE" }, { "Kael Ombrelune", "ROGUE" }, { "Brann Pierrefeu", "WARRIOR" },
    { "Lysa Clairval", "DRUID" }, { "Doran Grisaile", "HUNTER" }, { "Nora Beaulieu", "WARLOCK" },
    { "Garrick Hautemont", "PALADIN" }, { "Ysolde Marchand", "SHAMAN" }, { "Fenn Rivelame", "ROGUE" },
    { "Aurel Dumont", "PRIEST" }, { "Sable Noirbois", "HUNTER" }, { "Tobin Lacroix", "MAGE" },
    { "Maelis Fontaine", "DRUID" }, { "Ivo Brumeval", "WARLOCK" }, { "Rhea Solmont", "SHAMAN" },
    { "Corin Valdor", "WARRIOR" }, { "Anouk Duval", "PRIEST" }, { "Edric Montclair", "MAGE" },
    { "Tessa Roncevaux", "HUNTER" }, { "Bastien Lefort", "PALADIN" }, { "Oriane Belcourt", "ROGUE" },
    { "Hugo Ferrand", "DRUID" }, { "Clara Mistral", "MAGE" }, { "Joran Dutertre", "WARRIOR" },
    { "Lina Vasseur", "SHAMAN" }, { "Pell Ardoise", "WARLOCK" }, { "Sienne Godard", "PRIEST" },
    { "Marek Duchesne", "PALADIN" }, { "Iris Lamarre", "DRUID" }, { "Gaspard Vernier", "ROGUE" },
    { "Elowen Castel", "MAGE" }, { "Roland Gerbault", "WARRIOR" }, { "Nina Courtois", "HUNTER" },
    { "Silas Darnel", "WARLOCK" }, { "Agathe Morin", "SHAMAN" }, { "Quentin Rosier", "PRIEST" },
    { "Basile Fournel", "WARRIOR" }, { "Celeste Aubry", "MAGE" }, { "Victor Lanoue", "HUNTER" },
    { "Armand Clairmont", "PALADIN" }, { "Leonie Chastel", "DRUID" }, { "Odin Ravenel", "WARRIOR" },
    { "Perrine Gautier", "PRIEST" }, { "Mathis Bellerose", "ROGUE" }, { "Zoe Lambert", "MAGE" },
    { "Cyprien Valois", "WARLOCK" }, { "Romane Delorme", "HUNTER" }, { "Eliott Faure", "SHAMAN" },
    { "Margaux Picard", "PRIEST" }, { "Tristan Larue", "WARRIOR" }, { "Faustine Renard", "DRUID" },
    { "Gabin Moulin", "PALADIN" }, { "Heloise Garnier", "MAGE" }, { "Jules Barbier", "ROGUE" },
    { "Ninon Lemaire", "WARLOCK" }, { "Octave Brunet", "HUNTER" }, { "Pauline Roussel", "SHAMAN" },
    { "Remi Charpentier", "WARRIOR" }, { "Solene Marchal", "PRIEST" }, { "Theo Guerin", "MAGE" },
    { "Ursule Perrot", "DRUID" }, { "Valentin Royer", "PALADIN" }, { "Yvette Dufour", "ROGUE" },
    { "Axel Morvan", "HUNTER" }, { "Berenice Colin", "WARLOCK" },
}
local MY_GUILD, MY_TAG = "Les Compagnons de l'Aube", "AUBE"
local ALLY_GUILD, ALLY_TAG = "Les Veilleurs du Nord", "VEIL"
local DEMO_KEY = "k7Rq2vXm9TbL4wNe" -- (made up: shown on the Setup page)

local data       -- the made-up world, built when demo mode starts
local patched = false

local function Now() return GetServerTime() end

-- A made-up note (its English text starts with "Demo: " so it can't clash with a real one).
local function Note(key) return (L[key]:gsub("^Demo: ", ""):gsub("^%l", string.upper)) end

local function RoleFor(class, prefer)
    for _, role in ipairs(prefer or { "TANK", "HEALER", "DAMAGER" }) do
        if ns.CanTakeRole(class, role) then return role end
    end
    return "DAMAGER"
end

local function RoleSet(class, ...)
    local set = {}
    for _, role in ipairs({ ... }) do
        if ns.CanTakeRole(class, role) then set[role] = true end
    end
    if not next(set) then set.DAMAGER = true end
    return set
end

-- The dungeons closest to my level (the ones a group would really run), shown for my faction.
local function NearDungeons(count)
    local level = UnitLevel("player") or 60
    local list = {}
    for _, d in ipairs(ns.Dungeons) do
        if d.min and d.max and not d.test and not d.raid and not d.bg and ns.DungeonShown(d) and ns.DungeonSize(d.key) == 5 then
            list[#list + 1] = d
        end
    end
    table.sort(list, function(a, b)
        return math.abs((a.min + a.max) / 2 - level) < math.abs((b.min + b.max) / 2 - level)
    end)
    local out = {}
    for i = 1, math.min(count, #list) do out[i] = list[i].key end
    return out
end

local function Level(around)
    local level = UnitLevel("player") or 60
    return math.max(1, math.min(level + (around or 0), 60))
end

-- One made-up world: my group (with requests), other groups (one an invitation, one in
-- progress, some allied), available players, the guild's and the allied guild's players with
-- La Taverne, an auto-invite queue.
local function Build()
    local now = Now()
    local me = ns.FullName("player")
    local myKey = ns.NameKey(me)
    local _, myClass = UnitClass("player")
    local dungeons = NearDungeons(6)
    local nextName = 0
    local people = {} -- everyone in a group or available, for the Alliance page
    local function Person(tag)
        nextName = nextName % #NAMES + 1
        local n = NAMES[nextName]
        local p = { name = n[1], key = ns.NameKey(n[1]), class = n[2], tag = tag }
        people[#people + 1] = p
        return p
    end
    local function Member(p, role, level)
        return { key = p.key, name = p.name, class = p.class, level = level or Level(math.random(-2, 1)),
            role = role, tag = p.tag, guest = p.tag ~= nil }
    end
    local function Pending(p, status, roles, level)
        return { key = p.key, name = p.name, class = p.class, level = level or Level(math.random(-2, 1)),
            roles = roles, status = status, tag = p.tag, time = now + 86400 } -- (never expires)
    end
    local function Listing(leader, dungeon, minutesAgo, note, extra)
        local l = {
            id = leader.name .. "#demo" .. dungeon, leader = leader.name, dungeon = dungeon, note = note or "",
            created = now - minutesAgo * 60, seen = now, size = 5,
            composition = { TANK = 1, HEALER = 1, DAMAGER = 3 }, members = {}, pending = {},
            tag = leader.tag, shared = leader.tag and true or nil,
        }
        for k, v in pairs(extra or {}) do l[k] = v end
        return l
    end

    -- My group: me, a tank already in, two requests, one invited.
    local mine = Listing({ name = me }, dungeons[1], 4, Note("Demo: chain runs, quests welcome"), { newbies = true })
    mine.members[myKey] = { key = myKey, name = me, class = myClass, level = UnitLevel("player"),
        role = RoleFor(myClass, { "HEALER", "DAMAGER", "TANK" }) }
    local tank = Person()
    mine.members[tank.key] = Member(tank, "TANK")
    local r1, r2, inv = Person(), Person(ALLY_TAG), Person()
    mine.pending[r1.key] = Pending(r1, "request", RoleSet(r1.class, "DAMAGER"))
    mine.pending[r2.key] = Pending(r2, "request", RoleSet(r2.class, "DAMAGER", "HEALER"))
    mine.pending[inv.key] = Pending(inv, "invited", RoleSet(inv.class, "DAMAGER"))
    mine.pending[inv.key].role = "DAMAGER"

    -- Other groups.
    local others = {}
    local function Add(l, people)
        for _, entry in ipairs(people) do l.members[entry[1].key] = Member(entry[1], entry[2]) end
        others[#others + 1] = l
    end
    local lead1 = Person()
    local invitation = Listing(lead1, dungeons[2] or dungeons[1], 6, Note("Demo: one more DPS and we go"))
    invitation.pending[myKey] = { key = myKey, name = me, class = myClass, level = UnitLevel("player"),
        status = "invited", role = "DAMAGER", time = now + 86400 }
    Add(invitation, { { lead1, RoleFor(lead1.class) }, { Person(), "HEALER" }, { Person(), "DAMAGER" } })
    local lead2 = Person(ALLY_TAG)
    Add(Listing(lead2, dungeons[3] or dungeons[1], 2, Note("Demo: new players welcome, we explain the fights"), { newbies = true }),
        { { lead2, RoleFor(lead2.class) }, { Person(ALLY_TAG), "DAMAGER" } })
    local lead3 = Person()
    Add(Listing(lead3, dungeons[4] or dungeons[1], 12, Note("Demo: full run, Discord for the calls"),
        { discord = true, discordChannel = "Donjons" }),
        { { lead3, RoleFor(lead3.class) }, { Person(), "HEALER" }, { Person(), "DAMAGER" }, { Person(), "DAMAGER" } })
    local lead4 = Person(ALLY_TAG)
    Add(Listing(lead4, dungeons[5] or dungeons[1], 1, ""), { { lead4, RoleFor(lead4.class) } })
    -- Activities: quests in my zone, a world boss (any zone: the "In my zone" filter keeps it).
    local zone = ns.MyZone()
    local lead6 = Person()
    Add(Listing(lead6, "QUEST", 3, Note("Demo: elite quests, then the next zone"),
        { title = Note("Demo: elite quest chain"), zone = zone, size = 3, composition = ns.Groups:ValidComposition(3) }),
        { { lead6, RoleFor(lead6.class) }, { Person(), "HEALER" } })
    local lead7 = Person(ALLY_TAG)
    Add(Listing(lead7, "WORLDBOSS", 8, Note("Demo: everyone welcome"), { title = "Azuregos", size = 40,
        composition = ns.Groups:ValidComposition(40) }),
        { { lead7, "TANK" }, { Person(ALLY_TAG), "TANK" }, { Person(), "HEALER" }, { Person(ALLY_TAG), "HEALER" },
          { Person(), "DAMAGER" }, { Person(), "DAMAGER" }, { Person(ALLY_TAG), "DAMAGER" } })
    -- In progress (complete).
    local lead5 = Person()
    Add(Listing(lead5, dungeons[6] or dungeons[1], 35, "", { started = true }),
        { { lead5, "TANK" }, { Person(), "HEALER" }, { Person(), "DAMAGER" }, { Person(), "DAMAGER" }, { Person(), "DAMAGER" } })

    -- Planned groups (Schedule.lua): mine tomorrow evening (sign-ups to answer), an allied one
    -- tonight I'm accepted in, a weekly one I'm a regular of, a world boss in two days and an
    -- allied group not confirmed yet (both to sign up to). Times on my own clock, like the real ones.
    local planned, signups, plannedTags = {}, {}, {}
    local C = ns.Clock
    local days = C.Days()
    local function At(day, hour, minute)
        local d = days[day] or days[#days]
        return C.FromFields(d.year, d.month, d.day, hour, minute)
    end
    local function Entry(p, status, role, roles)
        return { n = p.name, s = status, r = role, roles = roles or { role }, c = p.class, l = Level(math.random(-2, 1)), t = 0 }
    end
    local function Planned(leader, dungeon, start, note, roster, extra)
        local id = leader.name .. "#demoplan" .. (#planned + 1)
        local d = { leader = leader.name, dungeon = dungeon, start = start, note = note ~= "" and note or nil,
            size = 5, timeRev = 0, roster = roster }
        for k, v in pairs(extra or {}) do d[k] = v end
        planned[#planned + 1] = { id = id, cur = { rev = 1, hash = "demo", d = d, conf = d.conf ~= false, wit = {} } }
        d.conf = nil
        plannedTags[leader.name] = leader.tag
        return id
    end
    local myEntry = { n = me, s = "accepted", c = myClass, l = UnitLevel("player"), t = 0 }
    local function Me(role)
        local e = CopyTable(myEntry)
        e.r, e.roles = role, { role }
        return e
    end
    local pt, pw1, pw2, pb = Person(), Person(ALLY_TAG), Person(), Person()
    local myPlannedRole = RoleFor(myClass, { "HEALER", "DAMAGER", "TANK" })
    Planned({ name = me }, dungeons[2] or dungeons[1], At(2, 20, 30), Note("Demo: tomorrow evening, quests shared"), {
        Me(myPlannedRole), Entry(pt, "accepted", RoleFor(pt.class)),
        Entry(pw1, "waiting", nil, ns.Groups.RoleList(RoleSet(pw1.class, "DAMAGER", "HEALER"))),
        Entry(pw2, "waiting", nil, { "DAMAGER" }), Entry(pb, "backup", nil, { "DAMAGER" }),
    }, { newbies = true })
    local pl2 = Person(ALLY_TAG)
    local tonight = math.floor((now + 3 * 3600) / 900) * 900
    local id2 = Planned(pl2, dungeons[3] or dungeons[1], tonight, Note("Demo: one run, then the next if all goes well"), {
        Entry(pl2, "accepted", RoleFor(pl2.class)), Me(RoleFor(myClass, { "DAMAGER", "HEALER", "TANK" })),
        Entry(Person(ALLY_TAG), "accepted", "HEALER"), Entry(Person(), "waiting", nil, { "DAMAGER" }),
    }, { discord = true, dc = "Donjons" })
    signups[id2] = { leader = pl2.name, op = "join", acked = true }
    local pl5 = Person()
    local id5 = Planned(pl5, dungeons[5] or dungeons[1], At(2, 20, 0), Note("Demo: every week, same team"), {
        Entry(pl5, "accepted", RoleFor(pl5.class)), Me(myPlannedRole), Entry(Person(), "accepted", "TANK"),
        Entry(Person(ALLY_TAG), "accepted", "DAMAGER"), Entry(Person(), "backup", nil, { "DAMAGER" }),
    }, { rep = { 0, 2 * 24 * 3600 } })
    signups[id5] = { leader = pl5.name, op = "join", acked = true }
    local pl3 = Person()
    Planned(pl3, "WORLDBOSS", At(3, 21, 0), "", {
        Entry(pl3, "accepted", "TANK"), Entry(Person(), "accepted", "TANK"), Entry(Person(ALLY_TAG), "accepted", "HEALER"),
        Entry(Person(), "accepted", "HEALER"), Entry(Person(), "waiting", nil, { "DAMAGER" }),
        Entry(Person(ALLY_TAG), "waiting", nil, { "DAMAGER" }),
    }, { title = "Azuregos", size = 40, comp = ns.Groups:ValidComposition(40) })
    local pl4 = Person(ALLY_TAG)
    Planned(pl4, dungeons[4] or dungeons[1], At(5, 19, 0), "", { Entry(pl4, "accepted", RoleFor(pl4.class)) },
        { conf = false })

    -- Available players: roles, some for chosen dungeons, a note, one AFK.
    local available = {}
    local notes = { Note("Demo: free all evening"), "", Note("Demo: need the quest inside"), "", Note("Demo: first time there"), "" }
    for i = 1, 12 do
        local p = Person(i % 3 == 0 and ALLY_TAG or nil)
        local roles = i % 4 == 1 and RoleSet(p.class, "TANK", "DAMAGER") or i % 4 == 2 and RoleSet(p.class, "HEALER")
            or RoleSet(p.class, "DAMAGER")
        local chosen
        if i % 2 == 0 then chosen = { [dungeons[1]] = true, [dungeons[(i % 3) + 2] or dungeons[1]] = true } end
        available[#available + 1] = { key = p.key, name = p.name, class = p.class, level = Level(math.random(-3, 2)),
            roles = roles, dungeons = chosen, note = notes[(i % #notes) + 1] ~= "" and notes[(i % #notes) + 1] or nil,
            afk = i == 11 or nil, seen = now, scope = p.tag and "ally" or "guild", tag = p.tag }
    end
    table.sort(available, function(a, b)
        if (a.afk or false) ~= (b.afk or false) then return not a.afk end
        return a.name < b.name
    end)

    -- Players with La Taverne: the people above, by guild (all online), and a few more not
    -- heard from lately.
    local guildUsers, allyUsers = {}, {}
    local inUse = {}
    for _, p in ipairs(people) do
        if not inUse[p.key] then
            inUse[p.key] = true
            if p.tag then
                allyUsers[#allyUsers + 1] = { name = p.name, guild = ALLY_GUILD, tag = ALLY_TAG, state = "confirmed",
                    by = me, class = p.class, level = Level(math.random(-3, 1)), seen = now - #allyUsers * 60, online = true }
            else
                guildUsers[#guildUsers + 1] = { name = p.name, class = p.class, level = Level(math.random(-3, 1)),
                    seen = now - #guildUsers * 60, online = true }
            end
        end
    end
    -- Online but not available (Availability page, under the available players); the last one
    -- without La Taverne.
    local onlineOthers = {}
    for i = 1, 4 do
        local p = Person()
        local e = { key = p.key, name = p.name, class = p.class, level = Level(math.random(-10, 0)),
            tier = i <= 3 and "addon" or "none" }
        onlineOthers[#onlineOthers + 1] = e
        if e.tier == "addon" then
            guildUsers[#guildUsers + 1] = { name = e.name, class = e.class, level = e.level, seen = now - i * 60, online = true }
        end
    end
    for i = 1, 3 do
        local p = Person(i == 3 and ALLY_TAG or nil)
        if p.tag then
            allyUsers[#allyUsers + 1] = { name = p.name, guild = ALLY_GUILD, tag = ALLY_TAG, state = "confirmed",
                by = me, class = p.class, level = Level(-4), seen = now - 3 * 3600, online = false }
        else
            guildUsers[#guildUsers + 1] = { name = p.name, class = p.class, level = Level(math.random(-8, 0)),
                seen = now - i * 5400, online = false }
        end
    end
    -- Auto-invite queue: a guildmate, an allied player, and a guildmate nothing is known of.
    local queue, invitees = {}, {}
    local function Invitee(tag)
        local p = Person(tag)
        invitees[#invitees + 1] = { name = p.name, class = p.class, level = Level(math.random(-8, 0)),
            guild = tag and ALLY_GUILD or nil, seen = now - 60 }
        return p
    end
    for i = 1, 3 do
        local p = i == 3 and Person() or Invitee(i == 2 and ALLY_TAG or nil)
        queue[#queue + 1] = { name = p.name, key = p.key, tag = p.tag, source = i == 3 and "whisper" or i == 2 and "ally" or "guild",
            time = now - (4 - i) * 20, status = "queued" }
    end
    -- Last results.
    local recent = {}
    for i, result in ipairs({ "joined", "joined", "declined", "joined" }) do
        local p = Invitee(i == 2 and ALLY_TAG or nil)
        recent[#recent + 1] = { name = p.name, tag = p.tag, result = result, time = now - i * 90 }
    end

    -- Allied members without La Taverne, passed on by their relay (Alliance page).
    local relayed = {}
    for i = 1, 4 do
        local p = Person(ALLY_TAG)
        relayed[#relayed + 1] = { name = p.name, guild = ALLY_GUILD, tag = ALLY_TAG, state = "confirmed", source = "relay",
            seen = now - i * 120, t = now - i * 120, online = i <= 3, relayed = true }
    end

    -- Recruiting: two allied players looking for a recruiter of my guild, and the allied
    -- guild's recruiters.
    local candidates, recruiters = {}, {}
    local wishes = { Note("Demo: looking for a guild that raids on weekends"), Note("Demo: my friends are in your guild") }
    for i = 1, 2 do
        local p = Person(ALLY_TAG)
        candidates[#candidates + 1] = { key = p.key, name = p.name, guild = ALLY_GUILD, tag = ALLY_TAG, class = p.class,
            level = Level(math.random(-6, 0)), note = wishes[i], scope = "ally", seen = now - i * 300 }
    end
    for i = 1, 2 do
        local p = Person(ALLY_TAG)
        -- (the second one in a dungeon: still available, marked so)
        recruiters[#recruiters + 1] = { key = p.key, name = p.name, guild = ALLY_GUILD, tag = ALLY_TAG, class = p.class,
            level = Level(0), seen = now - i * 60, inst = i == 2 or nil }
    end

    -- The relay of each guild (both jobs): one of its players online.
    local function Online(list, skip)
        for i, u in ipairs(list) do if u.online and i > (skip or 0) then return u.name end end
        return nil
    end
    local guildRelay, allyRelay = Online(guildUsers, 1), Online(allyUsers)
    for _, r in ipairs(relayed) do r.by = allyRelay end

    -- Map dots: some of the online players, in my zone (none in an instance).
    local dots = {}
    local dotZone = ns.MyZone()
    if dotZone then
        local spots = { { 0.42, 0.38 }, { 0.47, 0.40 }, { 0.55, 0.52 }, { 0.31, 0.61 }, { 0.62, 0.30 }, { 0.68, 0.66 },
            { 0.25, 0.35 }, { 0.50, 0.72 }, { 0.38, 0.48 }, { 0.73, 0.45 } }
        local n = 0
        local function Dot(u, scope)
            n = n + 1
            local spot = spots[n]
            if not spot then return end
            dots[#dots + 1] = { key = ns.NameKey(u.name), name = u.name, scope = scope, m = dotZone, x = spot[1], y = spot[2],
                c = u.class, l = u.level, guild = scope == "ally" and ALLY_GUILD or nil, tag = scope == "ally" and ALLY_TAG or nil }
        end
        -- (7 at most: the last spots are the allies')
        for i, u in ipairs(guildUsers) do if u.online and i % 2 == 0 and n < 7 then Dot(u, "guild") end end
        for i, u in ipairs(allyUsers) do if u.online and i % 2 == 1 then Dot(u, "ally") end end
    end

    -- (and the first recruiter's, last: the zone after their name on the Recruiting page)
    local recruiter = dotZone and recruiters[1]
    for _, d in ipairs(dots) do if recruiter and d.key == recruiter.key then recruiter = nil end end
    if recruiter then
        dots[#dots + 1] = { key = recruiter.key, name = recruiter.name, scope = "ally", m = dotZone, x = 0.58, y = 0.42,
            c = recruiter.class, l = recruiter.level, guild = ALLY_GUILD, tag = ALLY_TAG }
    end

    -- Zone calls: one of each quick call, on some of the dots (in my zone).
    local calls = {}
    local kinds = { { "HELP", 240, 360 }, { "FIRE", 60, 120 }, { "PVP", 30, 150 } }
    for i, kind in ipairs(kinds) do
        local d = dots[i * 2 - 1]
        if d then
            calls[#calls + 1] = { key = d.key, name = d.name, scope = d.scope, guild = d.guild, tag = d.tag,
                kind = kind[1], zone = d.m, id = i, m = d.m, x = d.x, y = d.y, age = kind[2], left = kind[3] }
        end
    end
    -- Available here: a player on a dot of my zone, available for Quests in it (the quest icon on
    -- the dot, in Right now, here; plan 21 step 7).
    local hereDot = dots[2]
    if hereDot then
        local a
        for _, e in ipairs(available) do if e.key == hereDot.key then a = e end end
        if not a then
            a = { key = hereDot.key, name = hereDot.name, class = hereDot.c, level = hereDot.l,
                roles = RoleSet(hereDot.c, "DAMAGER", "HEALER"), seen = now, scope = hereDot.scope, tag = hereDot.tag }
            table.insert(available, 1, a)
        end
        a.dungeons, a.any, a.afk = { QUEST = true }, nil, nil
        a.zones = { [hereDot.m] = true }
        a.note = Note("Demo: elite quest chain")
    end

    -- My availability form's saved choices (never my real note): two dungeons and a note.
    local mySettings = { dungeons = { [dungeons[1]] = true, [dungeons[2] or dungeons[1]] = true },
        any = {}, zones = {}, duration = ns.Players.DEFAULT_DURATION, note = Note("Demo: free after dinner, happy to help with quests") }

    -- My favorites (one online, one available, an allied player, one offline) and notes on two.
    local marks = { favorites = {}, notes = {} }
    local function Favorite(u, note)
        if not u then return end
        local key = ns.NameKey(u.name)
        marks.favorites[key] = { name = u.name, class = u.class, level = u.level, tag = u.tag, seen = u.seen or now }
        if note then marks.notes[key] = { name = u.name, text = note, t = now - 86400 } end
    end
    local freeMate
    for _, a in ipairs(available) do if not a.tag and not a.afk then freeMate = freeMate or a end end
    Favorite(onlineOthers[1])
    Favorite(freeMate, Note("Demo: patient, explains the fights"))
    Favorite(allyUsers[1])
    Favorite(guildUsers[#guildUsers], Note("Demo: crafts for everyone, bring the materials"))

    return {
        mine = mine, invitation = invitation, others = others, available = available,
        guildUsers = guildUsers, allyUsers = allyUsers, onlineOthers = onlineOthers, queue = queue, recent = recent, invitees = invitees,
        relayed = relayed, candidates = candidates, recruiters = recruiters, dots = dots, calls = calls,
        relays = { guild = guildRelay, ally = allyRelay }, mySettings = mySettings,
        planned = planned, signups = signups, plannedTags = plannedTags,
        myGuild = MY_GUILD, myTag = MY_TAG, marks = marks, started = now,
    }
end

-- The made-up answers ---------------------------------------------------------------------------

local function Patch(tbl, name, fn)
    if tbl and tbl[name] ~= nil then tbl[name] = fn end
end
local function Nothing() end

local function FitsMine(a)
    return not a.afk and ns.Players:FitsGroup(a, data.mine)
end

local function PatchAll()
    if patched then return end
    patched = true
    local G, P, I, A, V, C = ns.Groups, ns.Players, ns.Invites, ns.Alliance, ns.Vouch, ns.Comm

    -- Groups: what the window reads.
    Patch(G, "GetMine", function() return data.mine end)
    Patch(G, "GetJoined", function() return nil end)
    Patch(G, "GetListings", function()
        local out = { data.mine }
        for _, l in ipairs(data.others) do out[#out + 1] = l end
        return out
    end)
    Patch(G, "GetInvitations", function() return { data.invitation } end)
    Patch(G, "GetApplication", function() return nil end)
    Patch(G, "GetInviteReply", function() return nil end)
    Patch(G, "IsLeaderAway", function() return false end)
    Patch(G, "IsLeading", function() return true end)
    Patch(G, "CountOpen", function() return 1 + #data.others end)
    Patch(G, "CountNewInvitations", function() return 1 end)
    Patch(G, "HasUnseenInvitation", function() return false end)
    Patch(G, "HasRepost", function() return false end)
    Patch(G, "TakeRepost", function() return nil end)
    Patch(G, "CanPost", function() return true end)
    Patch(G, "CanPostInGuild", function() return true end)
    Patch(G, "GuildPostWait", function() return 0 end)
    -- Groups: what the buttons do (nothing), and what runs on its own (nothing goes out anyway).
    for _, name in ipairs({ "Accept", "RemovePending", "InviteMember", "InviteAgain", "ReplyInvitation", "Apply",
        "CancelApply", "Create", "Delist", "Reopen", "StopReopen", "SetNote", "SetOptions", "SetComposition",
        "SetMemberRole", "ChangeMyRole", "PostInGuild", "Broadcast", "SyncParty" }) do
        Patch(G, name, Nothing)
    end

    -- Players: I'm available (45 minutes left), the others, who runs La Taverne.
    -- (never both, as in the game: leading my posted group, I'm not available)
    Patch(P, "IsActive", function() return data.mine == nil end)
    Patch(P, "IsPaused", function() return false end)
    Patch(P, "Remaining", function() return 45 * 60 - (Now() - data.started) % (45 * 60) end)
    Patch(P, "GetAvailable", function() return data.available end)
    Patch(P, "Settings", function() return data.mySettings end)
    Patch(P, "CountAvailable", function() return #data.available end)
    Patch(P, "CountFitting", function()
        local n = 0
        for _, a in ipairs(data.available) do if FitsMine(a) then n = n + 1 end end
        return n
    end)
    Patch(P, "GetFittingFor", function(_, dungeon, missing, zone)
        local out = {}
        for _, a in ipairs(data.available) do
            if not a.afk and dungeon and P:FitsNeed(a, dungeon, missing, zone) then out[#out + 1] = a end
        end
        return out
    end)
    Patch(P, "GetOnline", function()
        local out = {}
        for _, a in ipairs(data.available) do
            out[#out + 1] = { key = a.key, name = a.name, class = a.class, level = a.level, tier = "available", avail = a, tag = a.tag }
        end
        for _, e in ipairs(data.onlineOthers) do out[#out + 1] = e end
        return out
    end)
    Patch(P, "GetDemand", function() return P.Demand(data.available) end)
    Patch(ns.Presence, "GetGuildAddonUsers", function() return data.guildUsers end)
    -- (the Alliance tab's whole roster: the made-up guildmates, not the real guild)
    Patch(ns.Guild, "GetMembers", function()
        local out = {}
        for _, u in ipairs(data.guildUsers) do
            out[#out + 1] = { name = u.name, class = u.class, level = u.level, online = u.online ~= false }
        end
        for _, e in ipairs(data.onlineOthers) do -- (the one without La Taverne; the others are above)
            if e.tier == "none" then out[#out + 1] = { name = e.name, class = e.class, level = e.level, online = true } end
        end
        return out
    end)
    Patch(ns.Presence, "AskWho", Nothing)
    for _, name in ipairs({ "Start", "Stop", "Extend", "Broadcast" }) do Patch(P, name, Nothing) end

    -- Auto-invite: on, with a queue.
    Patch(I, "IsActive", function() return true end)
    Patch(I, "IsAllowed", function() return true end)
    Patch(I, "GetQueue", function() return data.queue end)
    Patch(I, "GetRecent", function() return data.recent end)
    Patch(I, "MinutesLeft", function() return 25 end)
    -- (another inviter, from the allied guild, on one of the usual keywords)
    Patch(I, "GetRunners", function(self, set)
        local u, shared = data.allyUsers[1], {}
        if not u then return {} end
        for _, word in ipairs((set or self:GetSet()).words) do
            if self.SameWord(word, "+1") then shared[1] = "+1" end
        end
        return { { name = u.name, tag = u.tag, words = { "+1" }, shared = shared } }
    end)
    for _, name in ipairs({ "InviteNow", "InviteNext", "Remove", "Clear", "ClearResults", "Start", "Stop", "Toggle", "Process" }) do
        Patch(I, name, Nothing)
    end

    -- Alliance: my guild and one allied guild, the channel ready.
    local guilds = { { name = data.myGuild, tag = data.myTag }, { name = ALLY_GUILD, tag = ALLY_TAG } }
    -- (The real Guild Info isn't read again: it would be followed as the made-up guild's.)
    Patch(A, "Refresh", Nothing)
    Patch(A, "UpdateWatch", Nothing)
    Patch(A, "IsActive", function() return true end)
    Patch(A, "IsLoaded", function() return true end)
    Patch(A, "GetGuilds", function() return guilds end)
    Patch(A, "GetTag", function(_, name)
        if type(name) ~= "string" then return nil end
        if name:lower() == ALLY_GUILD:lower() then return ALLY_TAG end
        if name:lower() == data.myGuild:lower() then return data.myTag end
        return nil
    end)
    Patch(A, "IsAllied", function(_, name) return type(name) == "string" and name:lower() == ALLY_GUILD:lower() end)
    Patch(V, "GetPlayers", function() return data.allyUsers end)
    Patch(V, "GetState", function() return "confirmed" end)
    Patch(C, "AllyStatusText", function()
        return "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t |cff20ff20" .. L["ready"] .. "|r"
    end)
    Patch(C, "GetVersion", function() return ns.version end) -- everyone up to date

    Patch(V, "GetRelayed", function() return data.relayed end)
    Patch(V, "Mark", function() return "" end)
    Patch(V, "Describe", function() return "" end)
    Patch(V, "TierLine", function() return nil end)
    Patch(ns.AllyChat, "CanTurnOff", function() return false end)

    -- Setup (officers): the made-up alliance and key; Save does nothing.
    Patch(A, "GetDraft", function()
        return { guilds = { { name = data.myGuild, tag = data.myTag, mine = true }, { name = ALLY_GUILD, tag = ALLY_TAG } },
            key = DEMO_KEY }
    end)
    Patch(A, "GetGuildsInOrder", function() return guilds end)
    Patch(A, "GetKey", function() return DEMO_KEY end)
    Patch(A, "GetAutoInvite", function() return nil end)
    Patch(A, "GetRelayRule", function() return nil end)
    Patch(A, "IsInfoKnown", function() return true end)
    Patch(A, "RelayAllows", function() return true end)
    Patch(A, "IsBorrowing", function() return false end)
    Patch(A, "Save", function() return false, L["Demo mode: the buttons do nothing."] end)

    -- Guild relay: each guild has one, I'm ready to relay.
    local R = ns.Relay
    local function Holder(guild)
        if type(guild) ~= "string" then return nil end
        if guild:lower() == ALLY_GUILD:lower() then return data.relays.ally end
        if guild:lower() == data.myGuild:lower() then return data.relays.guild end
        return nil
    end
    Patch(R, "GetStatus", function(_, guild)
        local name = Holder(guild)
        if not name then return nil end
        return { name = name, tier = 0, since = data.started - 50 * 60, heard = Now(), sent = 84, maxq = 2 }
    end)
    Patch(R, "StatusText", function(self, guild, job)
        local entry = self:GetStatus(guild, job)
        if not entry then return "|cff808080" .. L["nobody"] .. "|r", nil end
        return format("%s (%s)", entry.name, R.TierText(entry.tier)), entry
    end)
    Patch(R, "HasPlayersOnline", function() return true end)
    Patch(R, "IsHolding", function() return false end)
    Patch(R, "MyStateText", function() return format(L["Ready to relay (%s)"], R.TierText(1)) end)
    Patch(R, "OthersLines", function()
        return { format(L["Others in your guild who can relay right now: %d."], 3) }, true
    end)
    for _, name in ipairs({ "SetHelp", "AskToStop" }) do Patch(R, name, Nothing) end

    -- Recruiting: I recruit for my guild (two candidates), the allied guild's recruiters.
    local Rc = ns.Recruit
    Patch(Rc, "CanRecruit", function() return true end)
    Patch(Rc, "IsAvailable", function() return true end)
    Patch(Rc, "CanRecruitHere", function() return true end)
    Patch(Rc, "IsWatching", function() return false end)
    Patch(Rc, "IsRecruiting", function() return true end)
    Patch(Rc, "GetJoin", function() return nil end)
    Patch(Rc, "JoinGuilds", function() return {} end)
    Patch(Rc, "IsJoinSent", function() return false end)
    -- (me too, available for my guild, as GetRecruiters(true) gives it: not counted)
    Patch(Rc, "GetRecruiters", function(_, withMe)
        if not withMe then return data.recruiters end
        local list = { unpack(data.recruiters) }
        local _, class = UnitClass("player")
        list[#list + 1] = { key = ns.NameKey(ns.FullName("player")), name = ns.FullName("player"), guild = ns.Guild:GetName(),
            tag = ns.Alliance:GetTag(ns.Guild:GetName() or ""), class = class, level = UnitLevel("player"), me = true }
        return list
    end)
    Patch(Rc, "CountRecruitersForMe", function() return 0 end)
    Patch(Rc, "GetCandidates", function() return data.candidates end)
    Patch(Rc, "CountCandidates", function() return #data.candidates end)
    Patch(Rc, "Whisper", Nothing)
    for _, name in ipairs({ "SetRecruiting", "SetJoin", "StopJoin", "Broadcast", "SayHow", "AskHow" }) do Patch(Rc, name, Nothing) end

    -- Professions: a search gets made-up answers (guildmates and allies, one on an alt, one
    -- available to help), a recipe or a profession has kept ones (players online and not), and I
    -- searched for a few recipes; sharing and helping on.
    local Rp = ns.Recipes
    local question, profQuestion
    local lastGuild, lastAlly = #data.guildUsers, #data.allyUsers
    local function Answer(u, i, prof)
        local chars = { { name = u.name, alt = i == 3, rank = prof and 300 - (i - 1) * 18 or nil, max = prof and 300 or nil } }
        if i == 3 then chars[1].name = NAMES[#NAMES][1] end
        return { from = u.name, chars = chars, help = i == 2 or nil, after = i }
    end
    local function Question(prof)
        local q = { q = 1, at = GetTime() - 40, answers = {}, order = {} }
        for i, u in ipairs({ data.guildUsers[1], data.allyUsers[2], data.guildUsers[4], data.allyUsers[1] }) do
            local key = ns.NameKey(u.name)
            q.answers[key] = Answer(u, i, prof)
            q.order[#q.order + 1] = key
        end
        return q
    end
    Patch(Rp, "GetQuestion", function() return question end)
    Patch(Rp, "GetProfQuestion", function() return profQuestion end)
    Patch(Rp, "AskWait", function() return 0 end)
    Patch(Rp, "ProfAskWait", function() return 0 end)
    Patch(Rp, "Ask", function(_, id)
        if not Rp:Get(id) then return false, "unknown" end
        question = Question(false)
        question.r = id
        return true, true
    end)
    Patch(Rp, "AskProfession", function(_, prof)
        profQuestion = Question(true)
        profQuestion.p = prof
        return true, true
    end)
    Patch(Rp, "Forget", function() question, profQuestion = nil, nil end)
    -- (the same tables each time: the page compares them)
    local kept = {}
    Patch(Rp, "Cached", function(_, kind, key)
        local id = kind .. key
        if not kept[id] then
            local now, list = GetServerTime(), {}
            local people = { data.guildUsers[3], data.guildUsers[lastGuild], data.allyUsers[3], data.allyUsers[lastAlly],
                data.guildUsers[lastGuild - 1] }
            for i = 1, #people - key % 3 do
                local a = Answer(people[i], i, kind == "p")
                a.cached, a.t = true, now - ({ 2, 72, 26, 74, 120 })[i] * 3600
                list[i] = a
            end
            kept[id] = { t = now - 7200, list = list }
        end
        return kept[id]
    end)
    local recent
    Patch(Rp, "Recent", function()
        if not recent then
            local all, now = Rp:All(), GetServerTime()
            if #all == 0 then return {} end
            recent = {}
            for i, minutes in ipairs({ 5, 70, 1500, 4400, 8700 }) do
                local entry = all[math.floor(#all * i / 6) + 1]
                if entry then recent[#recent + 1] = { id = entry.id, t = now - minutes * 60 } end
            end
        end
        return recent
    end)
    Patch(Rp, "IsSharing", function() return true end)
    Patch(Rp, "IsHelping", function() return true end)
    for _, name in ipairs({ "SetSharing", "SetHelping" }) do Patch(Rp, name, Nothing) end

    -- Planned groups: the made-up ones (never the real ones, saved or not); the buttons do nothing.
    local S = ns.Schedule
    if S then
        local byId = {}
        for _, rec in ipairs(data.planned) do byId[rec.id] = rec end
        Patch(S, "List", function()
            local out = {}
            for _, rec in ipairs(data.planned) do out[#out + 1] = rec end
            return out
        end)
        Patch(S, "Get", function(_, id) return byId[id] end)
        Patch(S, "MySignup", function(_, id) return data.signups[id] end)
        local asListing = S.AsListing
        Patch(S, "AsListing", function(self, rec)
            local l = asListing(self, rec)
            l.tag = data.plannedTags[l.leader]
            return l
        end)
        local function No() return false end
        for _, name in ipairs({ "Create", "Update", "Cancel", "Decide", "SignUp", "Withdraw", "SetLate", "SetOut",
            "SetDateOff", "MarkStarted", "NoteLive", "Sync" }) do
            Patch(S, name, No)
        end
    end

    -- Groups and availability: my choices aren't saved.
    for _, name in ipairs({ "SetMyRole", "SetLastRole", "SetNewPlayer" }) do Patch(G, name, Nothing) end
    Patch(P, "SetNote", Nothing)
    -- (the availability form's Save: it writes to my real choices)
    Patch(P, "Apply", function() return false, L["Demo mode: the buttons do nothing."] end)

    -- The map: the made-up players' dots instead of the real ones.
    if ns.AllyMap and ns.AllyMap.DemoDots then ns.AllyMap:DemoDots(data.dots) end

    -- Zone calls: the made-up ones on the map (and one chat line); mine can't start.
    local Cl = ns.Calls
    if Cl then
        Patch(Cl, "Mine", function() return nil end)
        Patch(Cl, "Start", function() return false, L["Demo mode: the buttons do nothing."] end)
        Patch(Cl, "Stop", Nothing)
        if Cl.DemoCalls then Cl:DemoCalls(data.calls) end
    end

    -- The made-up players in every player tooltip (PlayerTip: the roster, the allies' records):
    -- guildmates as members, allies as heard from. Real players as before.
    local byKey = {}
    for _, u in ipairs(data.guildUsers) do byKey[ns.NameKey(u.name)] = { u = u } end
    for _, e in ipairs(data.onlineOthers) do byKey[e.key] = byKey[e.key] or { u = e } end
    for _, u in ipairs(data.allyUsers) do byKey[ns.NameKey(u.name)] = { u = u, ally = true } end
    for _, u in ipairs(data.invitees) do
        local key = ns.NameKey(u.name)
        byKey[key] = byKey[key] or { u = u, ally = u.guild ~= nil }
    end
    local realMember, realLooks, realGuild = ns.Guild.GetMember, V.Looks, V.GetGuild
    Patch(ns.Guild, "GetMember", function(self, name)
        local d = byKey[ns.NameKey(name) or ""]
        if d and not d.ally then return { name = d.u.name, class = d.u.class, level = d.u.level, online = d.u.online ~= false } end
        return realMember(self, name)
    end)
    Patch(V, "Looks", function(self, name)
        local d = byKey[ns.NameKey(name) or ""]
        if d and d.ally then
            return { name = d.u.name, guild = d.u.guild, class = d.u.class, level = d.u.level, seen = d.u.seen }
        end
        return realLooks(self, name)
    end)
    local realHeard = V.HeardFrom
    Patch(V, "HeardFrom", function(self, name)
        local d = byKey[ns.NameKey(name) or ""]
        if d and d.ally then return d.u.online ~= false end
        return realHeard(self, name)
    end)
    Patch(V, "GetGuild", function(self, name)
        local d = byKey[ns.NameKey(name) or ""]
        if d and d.ally then return d.u.guild end
        return realGuild(self, name)
    end)

    -- My favorites and notes: the made-up ones, and those added meanwhile (never saved).
    ns.demoMarks = data.marks

    -- A made-up guild, not mine nor test mode's (whose badge and Debug tab hide: ShowsSandbox).
    -- What's saved by guild asks Guild:SavedName instead.
    -- (IsSandbox stays: messages already waiting still go to the test channel, not the guild.)
    Patch(ns.Guild, "GetName", function() return data.myGuild end)
end

-- On -----------------------------------------------------------------------------------------------

function Demo:IsOn() return ns.demo == true end

function Demo:Start()
    if ns.demo then
        ns.Print(L["Demo mode is on. Type /reload to leave it."])
        return
    end
    -- My real things would stop going out while it's on: not with any of them running.
    if ns.Groups:GetMine() or ns.Groups:GetJoined() or ns.Players:IsActive() or ns.Invites:IsActive()
        or (ns.Calls and ns.Calls:Mine()) then
        ns.Print(L["Demo mode: first remove your group, leave the one you joined, stop your availability, auto-invite and zone call."])
        return
    end
    local ok, built = pcall(Build)
    if not ok or type(built) ~= "table" then
        ns.Print(format(L["Demo mode couldn't start: %s"], tostring(built)))
        return
    end
    data = built
    -- My relay jobs: handed over while messages still go out (nothing goes out from now on).
    if ns.Relay and ns.Relay.HandOver then ns.Relay:HandOver() end
    ns.demo = true
    PatchAll()
    ns.Print(L["Demo mode: La Taverne shows made-up players and groups, for screenshots. Nothing is sent, the buttons do nothing. Type /reload to leave it."])
    if ns.UI then
        ns.UI:Open()
        ns.UI:ShowPage("mygroup")
    end
    if ns.Minimap and ns.Minimap.Update then ns.Minimap.Update() end
end

ns.commands.demo = function() Demo:Start() end
