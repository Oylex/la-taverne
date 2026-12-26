local ADDON, ns = ...
ns.PerfMark("Recipes")

-- Profession recipes: the catalog of every recipe in the game, and which ones my characters know.
-- Nothing here goes on the network: the Professions tab asks the guild and the allied guilds, and
-- this module answers what this account knows.
--
-- Catalog: every client builds its own from the game's data, with no recipe list shipped with the
-- addon (Forever adds, removes and changes recipes). A sweep of spell IDs 1 to SWEEP_LAST, about
-- 30 s after login, out of combat, a few milliseconds a frame: the name first (C_Spell.GetSpellName,
-- empty for an ID that isn't a spell, or a recipe Forever removed), then its profession
-- (C_TradeSkillUI.GetProfessionInfoByRecipeID, which makes a table: only for spells). Measured in
-- game: 0.7 s of work over about 2 s, no server traffic. Saved with the game build, swept again
-- only when the build changes. Names aren't saved: the client gives them in its own language.
--
-- Known recipes: IsPlayerSpell(recipeID) says it with no profession window open (checked in game:
-- the same count as the profession window). The character I play is asked live; my other
-- characters (alts) can't be, so each one saves the recipes it knows at login, for answering
-- for it from another character.
local Recipes = ns.NewModule("Recipes", "professions")
local when = ns.WhenOn(Recipes) -- (handlers registered only while the feature is on)

local SWEEP_LAST = 1500000 -- recipes go up to about 1330000 (Forever's additions), with gaps
local SWEEP_BUDGET = 4     -- milliseconds of sweeping a frame
local SWEEP_AFTER = 30     -- seconds after login
local SAVE_AFTER = 10      -- seconds after login (when the catalog is ready), and after learning
local CATALOG_FORMAT = 1   -- how the catalog is saved: a new number sweeps again

-- Professions kept, by their classic skill line (parentProfessionID: Forever's own skill lines,
-- 2937 for Alchemy and so on, have the classic one as parent). The gathering ones too: Forever
-- gives them recipes (Camp Chair for Skinning, Fish Bowl for Fishing, smelting). Not Poisons (a
-- rogue skill) or the game's test profession.
Recipes.PROFESSIONS = {
    [171] = true, -- Alchemy
    [164] = true, -- Blacksmithing
    [333] = true, -- Enchanting
    [202] = true, -- Engineering
    [165] = true, -- Leatherworking
    [197] = true, -- Tailoring
    [185] = true, -- Cooking
    [129] = true, -- First Aid
    [186] = true, -- Mining
    [182] = true, -- Herbalism
    [393] = true, -- Skinning
    [356] = true, -- Fishing
}

-- Each profession's icon (the game's own), for the Professions page's list.
Recipes.PROFESSION_ICONS = {
    [171] = "Interface\\Icons\\Trade_Alchemy",
    [164] = "Interface\\Icons\\Trade_BlackSmithing",
    [333] = "Interface\\Icons\\Trade_Engraving",
    [202] = "Interface\\Icons\\Trade_Engineering",
    [165] = "Interface\\Icons\\Trade_LeatherWorking",
    [197] = "Interface\\Icons\\Trade_Tailoring",
    [185] = "Interface\\Icons\\INV_Misc_Food_15",
    [129] = "Interface\\Icons\\Spell_Holy_SealOfSacrifice",
    [186] = "Interface\\Icons\\Trade_Mining",
    [182] = "Interface\\Icons\\Spell_Nature_NatureTouchGrow",
    [393] = "Interface\\Icons\\INV_Misc_Pelt_Wolf_01",
    [356] = "Interface\\Icons\\Trade_Fishing",
}

local entries = {}   -- the catalog in memory: { id, prof, name, fold }, sorted by name
local byID = {}      -- [recipe ID] = its entry
local profNames = {} -- [profession] = its name in the client's language
local ready = false
local sweep          -- while sweeping: { next, found = { [prof] = { ids } }, names, skipped, work, frames, started }
local sweepFrame
local saveTimer

local function Now() return GetServerTime() end

local function Build()
    local version, build = GetBuildInfo()
    return tostring(version) .. "." .. tostring(build)
end

-- IDs as text for the save: base 36, comma-separated.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function ToBase36(n)
    if n == 0 then return "0" end
    local s = ""
    while n > 0 do
        local d = n % 36
        s = DIGITS:sub(d + 1, d + 1) .. s
        n = (n - d) / 36
    end
    return s
end

local function Encode(ids)
    local parts = {}
    for i, id in ipairs(ids) do parts[i] = ToBase36(id) end
    return table.concat(parts, ",")
end

local function Decode(text, into)
    into = into or {}
    for part in tostring(text or ""):gmatch("[^,]+") do
        local id = tonumber(part, 36)
        if id then into[#into + 1] = id end
    end
    return into
end

local function Store()
    ns.db.recipes = ns.db.recipes or {}
    return ns.db.recipes
end

-- Who wants to know when something changes: the catalog loaded, my question, its answers.
local listeners = {}
function Recipes:OnChange(fn) listeners[#listeners + 1] = fn end
local function Changed()
    for _, fn in ipairs(listeners) do fn() end
end

local function ProfessionOf(id)
    local info = C_TradeSkillUI.GetProfessionInfoByRecipeID(id)
    local prof = info and info.parentProfessionID
    if not prof or prof <= 0 then return nil end
    return prof, info.parentProfessionName
end

-- The catalog in memory, from the saved IDs: names from the client, sorted for the search.
local function Load(catalog)
    wipe(entries)
    wipe(byID)
    wipe(profNames)
    for profKey, text in pairs(catalog.profs or {}) do
        local prof = tonumber(profKey)
        for _, id in ipairs(Decode(text)) do
            local name = C_Spell.GetSpellName(id)
            if name and name ~= "" then
                local entry = { id = id, prof = prof, name = name, fold = ns.FoldText(name) }
                entries[#entries + 1] = entry
                byID[id] = entry
                if not profNames[prof] then
                    local _, profName = ProfessionOf(id)
                    profNames[prof] = profName
                end
            end
        end
    end
    table.sort(entries, function(a, b)
        if a.fold ~= b.fold then return a.fold < b.fold end
        return a.id < b.id
    end)
    ready = true
    -- (Counted: what's built from the catalog, the page's item index, is built again.)
    Recipes.loads = (Recipes.loads or 0) + 1
    Changed()
end

local function CatalogCurrent(catalog)
    return catalog and catalog.format == CATALOG_FORMAT and catalog.build == Build() and catalog.profs ~= nil
end

local function ScheduleSave(delay)
    if saveTimer then saveTimer:Cancel() end
    saveTimer = C_Timer.NewTimer(delay, function()
        saveTimer = nil
        Recipes:SaveMine()
    end)
end

-- Sweep ---------------------------------------------------------------------------

local function FinishSweep()
    local profs = {}
    local count = 0
    for prof, ids in pairs(sweep.found) do
        profs[tostring(prof)] = Encode(ids)
        count = count + #ids
    end
    Store().catalog = { format = CATALOG_FORMAT, build = Build(), t = Now(), profs = profs, count = count }
    Recipes.lastSweep = { count = count, skipped = sweep.skipped, work = sweep.work, frames = sweep.frames,
        seconds = GetTime() - sweep.started }
    sweep = nil
    sweepFrame:Hide()
    Load(Store().catalog)
    ScheduleSave(1)
end

local function SweepStep()
    if not sweep then sweepFrame:Hide() return end
    if InCombatLockdown() then return end -- carries on after the fight
    local getName, profOf = C_Spell.GetSpellName, C_TradeSkillUI.GetProfessionInfoByRecipeID
    local started = debugprofilestop()
    local id = sweep.next
    while id <= SWEEP_LAST do
        local name = getName(id)
        if name and name ~= "" then
            local info = profOf(id)
            local prof = info and info.parentProfessionID
            if prof and prof > 0 then
                if Recipes.PROFESSIONS[prof] then
                    local list = sweep.found[prof]
                    if not list then list = {} sweep.found[prof] = list end
                    list[#list + 1] = id
                else
                    sweep.skipped[prof] = (sweep.skipped[prof] or 0) + 1
                end
            end
        end
        id = id + 1
        -- The clock is read every 500 IDs: reading it costs about as much as one ID.
        if id % 500 == 0 and debugprofilestop() - started >= SWEEP_BUDGET then break end
    end
    sweep.next = id
    sweep.work = sweep.work + (debugprofilestop() - started)
    sweep.frames = sweep.frames + 1
    if id > SWEEP_LAST then FinishSweep() end
end

function Recipes:StartSweep()
    if sweep then return false end
    if not (C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoByRecipeID and C_Spell and C_Spell.GetSpellName) then
        return false
    end
    sweep = { next = 1, found = {}, skipped = {}, work = 0, frames = 0, started = GetTime() }
    if not sweepFrame then
        sweepFrame = CreateFrame("Frame")
        sweepFrame:SetScript("OnUpdate", SweepStep)
    end
    sweepFrame:Show()
    return true
end

function Recipes:IsSweeping()
    return sweep ~= nil, sweep and sweep.next or nil, SWEEP_LAST
end

function Recipes:IsReady() return ready end

-- Catalog -------------------------------------------------------------------------

function Recipes:Get(id) return byID[id] end

function Recipes:ProfessionName(prof) return profNames[prof] end

-- A recipe's name in the other language (Data/RecipeNames.lua), when Options shows
-- names in that language (the same setting as the dungeons'): its name, and folded. Nil otherwise.
local CLIENT_FRENCH = GetLocale() == "frFR"
local OTHER_LOCALE, OTHER_KEY = CLIENT_FRENCH and "enUS" or "frFR", CLIENT_FRENCH and "en" or "fr"
local otherFold = {} -- [recipe ID] = its other name, folded (once)
-- (only the other language's list is kept: the client's own names come from the game, and an
-- enGB or deDE client's GetLocale() isn't a key here, so the lists not used go by name)
if ns.RecipeNames then
    for locale in pairs(ns.RecipeNames) do
        if locale ~= OTHER_LOCALE then ns.RecipeNames[locale] = nil end
    end
end
function Recipes:OtherName(id)
    if not (ns.db and ns.db.dungeonLanguages and ns.db.dungeonLanguages[OTHER_KEY]) then return nil end
    local list = ns.RecipeNames and ns.RecipeNames[OTHER_LOCALE]
    local name = list and list[id]
    if not name then return nil end
    local entry = byID[id]
    if entry and name == entry.name then return nil end -- (the same in both: nothing to add)
    otherFold[id] = otherFold[id] or ns.FoldText(name)
    return name, otherFold[id]
end

-- Recipes whose name has the text in it (accents ignored, the other language's name too when
-- shown), those starting with it first. prof: only that profession's; an empty text then lists
-- them all. At most limit (20).
function Recipes:Search(text, limit, prof)
    limit = limit or 20
    local found = {}
    text = ns.FoldText(strtrim(text or ""))
    if (text == "" and not prof) or not ready then return found end
    local later = {}
    for _, entry in ipairs(entries) do
        if not prof or entry.prof == prof then
            local at = text == "" and 1 or entry.fold:find(text, 1, true)
            if not at then
                local _, fold = self:OtherName(entry.id)
                at = fold and fold:find(text, 1, true)
            end
            if at == 1 then
                found[#found + 1] = entry
                if #found >= limit then return found end
            elseif at then
                later[#later + 1] = entry
            end
        end
    end
    for _, entry in ipairs(later) do
        if #found >= limit then break end
        found[#found + 1] = entry
    end
    return found
end

-- The professions the catalog has recipes for, by name: { { prof, name, icon }, ... }.
function Recipes:ProfessionList()
    local _, per = self:Counts()
    local list = {}
    for prof in pairs(per) do
        list[#list + 1] = { prof = prof, name = profNames[prof] or tostring(prof),
            icon = self.PROFESSION_ICONS[prof] or "Interface\\Icons\\INV_Misc_QuestionMark" }
    end
    table.sort(list, function(a, b) return ns.FoldText(a.name) < ns.FoldText(b.name) end)
    return list
end

-- Every recipe of the catalog, sorted by name (don't change the list).
function Recipes:All() return entries end

-- How many recipes the catalog has: in all, and [profession] = count.
function Recipes:Counts()
    local per, total = {}, 0
    for _, entry in ipairs(entries) do
        per[entry.prof] = (per[entry.prof] or 0) + 1
        total = total + 1
    end
    return total, per
end

-- Reagents ------------------------------------------------------------------------
-- What a recipe needs, read from this client (C_TradeSkillUI.GetRecipeSchematic works with no
-- profession window open, enchants included): nothing is sent, the asker's own game knows it.
-- Only the required reagents (reagentType 1, or none given): not the optional ones.

local reagentsOf = {} -- [recipe ID] = { { itemID, need, items }, ... }, read once (the same all session)

-- The reagents of a recipe, { { itemID = , need = , items = }, ... }, in the game's order. itemID:
-- the one shown; items: every item the slot takes (quality tiers, alternatives), itemID first.
-- Empty when the client gives none. Second return: whether the list is whole: not when the client
-- gave no recipe (not kept then, read again next time: it may come later). A required slot with
-- no item (a currency, or none given) isn't listed: list.unread is set then (never "I have the
-- materials", the tooltip shows "...").
function Recipes:Reagents(id)
    if reagentsOf[id] then return reagentsOf[id], true end
    local list = {}
    local ok, schematic = pcall(C_TradeSkillUI.GetRecipeSchematic, id, false)
    if not (ok and type(schematic) == "table") then return list, false end -- (may come later)
    local slots = schematic.reagentSlotSchematics or {}
    for _, slot in ipairs(slots) do
        local need = tonumber(slot.quantityRequired) or 0
        if (slot.reagentType == nil or slot.reagentType == 1) and need > 0 then
            local items, seen = {}, {}
            for _, r in ipairs(type(slot.reagents) == "table" and slot.reagents or {}) do
                if type(r) == "table" and r.itemID and not seen[r.itemID] then
                    seen[r.itemID] = true
                    items[#items + 1] = r.itemID
                end
            end
            if #items > 0 then
                list[#list + 1] = { itemID = items[1], need = need, items = items }
            else
                list.unread = true
            end
        end
    end
    reagentsOf[id] = list
    return list, true
end

-- How many of an item my bags hold (not the bank).
function Recipes:CountInBags(itemID)
    local get = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
    if not get then return 0 end
    local ok, n = pcall(get, itemID, false)
    return ok and tonumber(n) or 0
end

-- How many of a reagent my bags hold: every item its slot takes.
function Recipes:HaveOf(r)
    local n = 0
    for _, itemID in ipairs(r.items or { r.itemID }) do n = n + self:CountInBags(itemID) end
    return n
end

-- How many more my bank holds (as far as the game knows it: once the bank was opened).
function Recipes:InBankOf(r)
    local get = (C_Item and C_Item.GetItemCount) or _G.GetItemCount
    if not get then return 0 end
    local n = 0
    for _, itemID in ipairs(r.items or { r.itemID }) do
        local ok, all = pcall(get, itemID, true)
        n = n + math.max(0, (ok and tonumber(all) or 0) - self:CountInBags(itemID))
    end
    return n
end

-- Do my bags hold every reagent of this recipe? False when its reagents aren't known.
function Recipes:HasReagents(id)
    local list, whole = self:Reagents(id)
    if #list == 0 or not whole or list.unread then return false end
    for _, r in ipairs(list) do
        if self:HaveOf(r) < r.need then return false end
    end
    return true
end

-- My recipes ----------------------------------------------------------------------

-- Does the character I'm playing know this recipe? Read live, no profession window needed.
function Recipes:Knows(id)
    return IsPlayerSpell(id) and true or false
end

-- Known by me or one of my alts (the guild's or the alliance's, as WhoKnows): for the list's
-- marks. My alts' recipes read once every few seconds, not for every row.
local altsKnow, altsKnowAt
function Recipes:KnownByMine(id)
    if self:Knows(id) then return true end
    if not altsKnowAt or GetTime() - altsKnowAt > 5 then
        altsKnow, altsKnowAt = {}, GetTime()
        local me = ns.FullName("player")
        local sandbox = ns.Guild:IsSandbox() and true or nil
        for name, char in pairs(Store().chars or {}) do
            if name ~= me and type(char) == "table" and char.test == sandbox and char.guild
                and (ns.Guild:IsMyGuild(char.guild) or ns.Alliance:IsAllied(char.guild)) then
                for _, known in ipairs(Decode(char.ids)) do altsKnow[known] = true end
            end
        end
    end
    return altsKnow[id] or false
end

-- This character's skill in each profession: { [prof] = { rank, max } }. Read from the game
-- (C_SkillInfo, no window open): the classic skill line, else Forever's own one under it.
function Recipes:MySkills()
    local out = {}
    local info = C_SkillInfo
    if not (info and info.GetNumSkillLines and info.GetSkillLineInfo) then return out end
    pcall(function()
        for i = 1, info.GetNumSkillLines() or 0 do
            local line = info.GetSkillLineInfo(i)
            if type(line) == "table" and not line.isHeader then
                local prof = self.PROFESSIONS[line.skillID] and line.skillID
                    or (self.PROFESSIONS[line.parentSkillLineID] and line.parentSkillLineID)
                if prof and (line.rank or 0) > 0 then
                    local old = out[prof]
                    if not old or line.rank > old[1] then out[prof] = { line.rank, line.maxRank or 0 } end
                end
            end
        end
    end)
    -- (a collapsed header hides its lines: the professions asked by ID too)
    if info.GetSkillLineInfoByID then
        for prof in pairs(self.PROFESSIONS) do
            if not out[prof] then
                local ok, line = pcall(info.GetSkillLineInfoByID, prof)
                if ok and type(line) == "table" and (line.rank or 0) > 0 then out[prof] = { line.rank, line.maxRank or 0 } end
            end
        end
    end
    return out
end

-- Save the recipes this character knows, for answering for it from my other characters. With its
-- guild (the test guild's in test mode, marked), so it answers only to its own guild and allies.
function Recipes:SaveMine()
    if not ready then return false, "not ready" end
    -- In a guild whose name the game hasn't given yet (a slow login): saved a little later, not
    -- without its guild (an alt saved with no guild never answers).
    local guild = ns.Guild:InGuild() and ns.Guild:SavedName() or nil
    if ns.Guild:InGuild() and not guild then
        ScheduleSave(10)
        return false, "no guild yet"
    end
    local mine = {}
    for _, entry in ipairs(entries) do
        if IsPlayerSpell(entry.id) then mine[#mine + 1] = entry.id end
    end
    table.sort(mine)
    local store = Store()
    store.chars = store.chars or {}
    local skills = {}
    for prof, s in pairs(self:MySkills()) do skills[prof] = s[1] .. "/" .. s[2] end
    store.chars[ns.FullName("player")] = { guild = guild, test = ns.Guild:IsSandbox() or nil,
        build = Build(), t = Now(), ids = Encode(mine), count = #mine, skills = skills }
    return true, #mine
end

-- My characters who know this recipe: the one I'm playing (read live), and my alts in my guild or
-- an allied guild (from their saved recipes). { { name, alt = true for an alt }, ... }
function Recipes:WhoKnows(id)
    local who = {}
    local me = ns.FullName("player")
    if self:Knows(id) then who[#who + 1] = { name = me } end
    local sandbox = ns.Guild:IsSandbox() and true or nil
    for name, char in pairs(Store().chars or {}) do
        if name ~= me and type(char) == "table" and char.test == sandbox and char.guild
            and (ns.Guild:IsMyGuild(char.guild) or ns.Alliance:IsAllied(char.guild)) then
            for _, known in ipairs(Decode(char.ids)) do
                if known == id then
                    who[#who + 1] = { name = name, alt = true }
                    break
                end
            end
        end
    end
    return who
end

-- My characters who have this profession: the one I'm playing (read live), and my alts in my
-- guild or an allied guild (their saved skill, or a recipe of it they know). { { name, alt,
-- rank, max }, ... } (rank and max: nil when not known).
function Recipes:WhoHas(prof)
    local who = {}
    local me = ns.FullName("player")
    local mine = self:MySkills()[prof]
    if mine then
        who[#who + 1] = { name = me, rank = mine[1], max = mine[2] }
    else
        -- (its skill not given by the game: a recipe of it known, as for my alts)
        for _, entry in ipairs(entries) do
            if entry.prof == prof and IsPlayerSpell(entry.id) then
                who[#who + 1] = { name = me }
                break
            end
        end
    end
    local sandbox = ns.Guild:IsSandbox() and true or nil
    for name, char in pairs(Store().chars or {}) do
        if name ~= me and type(char) == "table" and char.test == sandbox and char.guild
            and (ns.Guild:IsMyGuild(char.guild) or ns.Alliance:IsAllied(char.guild)) then
            local skill = type(char.skills) == "table" and char.skills[prof]
            local rank, max
            if type(skill) == "string" then rank, max = skill:match("^(%d+)/(%d+)$") end
            local has = rank ~= nil
            if not has then
                for _, known in ipairs(Decode(char.ids)) do
                    local entry = byID[known]
                    if entry and entry.prof == prof then has = true break end
                end
            end
            if has then who[#who + 1] = { name = name, alt = true, rank = tonumber(rank), max = tonumber(max) } end
        end
    end
    return who
end

-- Asking and answering --------------------------------------------------------------
-- "Who can make this?" goes as a hidden question to my guild (the guild prefix) and to the allied
-- guilds (Comm.RECIPE_PREFIX). Every La Taverne whose characters know the recipe answers by
-- itself, after a short random wait, on the side the question came from; the others stay quiet.
-- Nothing is kept: the answers are for the question on screen.
--   RQ { v, q = the question's number, r = recipe ID, b = my game build }
--   RA { v, to = the asker, q, r, k = { { c = character, a = true for an alt, cd = seconds of
--        cooldown left }, ... }, h = true when they're available to help }
--   PQ { v, q, p = profession (its classic skill line) }: who has this profession?
--   PA { v, to, q, p, k = { { c = character, a = true for an alt, s = skill, m = its max }, ... },
--        h }: s and m only when known. (Older versions don't know PQ: they stay quiet.)
-- Named fields: a later version can add some, older ones ignore them.
-- Allied senders go through vouching (Comm.lua), guild ones must be in the guild roster.
local VERSION = 1
local ANSWER_WAIT = { 0.5, 3 } -- seconds before answering, at random: answers don't all come at once
local ASK_EVERY = 5            -- one question every 5 s at most, mine or anyone's (more are ignored)
Recipes.ASK_EVERY = ASK_EVERY
local MAX_CHARS = 20           -- characters in one answer, at most
local NAME_MAX = 60

local asking       -- my question: { q, r, at, answers = { [nameKey] = answer }, order = { nameKey, ... } }
local profAsking   -- my profession question: { q, p, at, answers, order } (as asking)
local lastProfAskAt
local lastProfAsked = {} -- [asker's nameKey] = when they last asked about a profession
local lastAskAt    -- GetTime() of my last question (kept when the question is forgotten: the others
                   -- ignore a question that comes too soon after the one before)
local heard = {} -- [asker's nameKey .. "#" .. q] = when I heard that question (answered once at most)
local lastAsked = {} -- [asker's nameKey] = when they last asked

function Recipes:IsSharing() return Store().share ~= false end
function Recipes:SetSharing(on) Store().share = on and true or false end
function Recipes:IsHelping() return Store().help == true end
function Recipes:SetHelping(on) Store().help = on and true or nil end

-- Seconds before I can ask again (0: now).
function Recipes:AskWait()
    return lastAskAt and math.max(0, lastAskAt + ASK_EVERY - GetTime()) or 0
end

-- Seconds before this recipe can be made again (transmutes, Mooncloth...), or nil when ready or
-- unknown. In a fight the game may give values an addon can't use: then nil.
local function CooldownLeft(id)
    if not (C_Spell and C_Spell.GetSpellCooldown) then return nil end
    local ok, left = pcall(function()
        local info = C_Spell.GetSpellCooldown(id)
        if type(info) ~= "table" then return nil end
        local start, duration = info.startTime, info.duration
        if type(start) ~= "number" or type(duration) ~= "number" or start <= 0 or duration <= 2 then return nil end
        local rest = start + duration - GetTime()
        return rest > 0 and math.floor(rest) or nil
    end)
    return ok and left or nil
end

-- The question I asked last, while it's on screen: { r = recipe ID, at = GetTime() when asked,
-- answers = { [nameKey] = answer }, order = { nameKey, ... } in the order they came }. An answer:
-- { from = who answered (the character to whisper), chars = { { name, alt, readyAt } },
-- help, after = seconds after asking, mine = true for my own characters }.
function Recipes:GetQuestion() return asking end

-- Past answers ------------------------------------------------------------------------------
-- Each recipe and profession keeps the answers of its last search (saved: across logins), so
-- picking it again shows them at once, dimmed, until the next search. A new search starts it
-- over, keeping only the guildmates who are offline then (they couldn't answer); anyone else who
-- doesn't answer again is dropped (gone offline, no longer has it, stopped sharing). Kept
-- CACHE_KEEP at most. My own answer isn't kept: it's made again from my characters.
local CACHE_KEEP = 7 * 86400
local CACHE_MAX = 400 -- recipes and professions kept, at most (the oldest go first)

local function Cache()
    local s = Store()
    if type(s.answered) ~= "table" then s.answered = {} end
    s.answered.r = type(s.answered.r) == "table" and s.answered.r or {}
    s.answered.p = type(s.answered.p) == "table" and s.answered.p or {}
    return s.answered
end

local function OfflineGuildmate(name)
    local m = ns.Guild and ns.Guild.GetMember and ns.Guild:GetMember(name)
    return m ~= nil and not m.online
end

-- Whose answers these are: my guild (test mode's apart). The saved variables are the account's:
-- a character in another guild, not allied, must not see (nor drop) this guild's answers.
local function CacheScope()
    return (ns.Guild:IsSandbox() and "test:" or "") .. (ns.Guild:SavedName() or "")
end

-- Too many recipes and professions kept: the one searched longest ago goes.
local function CacheTrim()
    local n, oldest, oldKind, oldKey = 0, nil, nil, nil
    for _, k in ipairs({ "r", "p" }) do
        for key, e in pairs(Cache()[k]) do
            n = n + 1
            local t = type(e) == "table" and tonumber(e.t) or 0
            if not oldest or t < oldest then oldest, oldKind, oldKey = t, k, key end
        end
    end
    if n > CACHE_MAX and oldKind then Cache()[oldKind][oldKey] = nil end
end

-- A new search of kind ("r": a recipe, "p": a profession) and key: its entry started over.
local function CacheStart(kind, key)
    local c = Cache()[kind]
    local old = c[key]
    local new = old == nil
    local scope = CacheScope()
    local entry = { t = Now(), list = {} }
    for _, a in ipairs(type(old) == "table" and type(old.list) == "table" and old.list or {}) do
        if type(a) == "table" and type(a.from) == "string" and tonumber(a.t) and Now() - a.t < CACHE_KEEP
            and (a.g ~= scope or OfflineGuildmate(a.from)) then
            entry.list[#entry.list + 1] = a
        end
    end
    c[key] = entry
    if new then CacheTrim() end
end

-- An answer heard: kept (in place of an older one from the same player). No cooldowns: they're
-- times of this session.
-- The answers to someone else's question are heard too (they go to the whole guild or alliance
-- channel): kept the same way, but they never drop anyone (not all of them reach me: a guild's
-- answers to its own member stay in that guild).
local function CacheAnswer(kind, key, answer)
    local c = Cache()[kind]
    local entry = c[key]
    -- (saved: anything else there is replaced, not read)
    if type(entry) ~= "table" or type(entry.list) ~= "table" then
        entry = { t = Now(), list = {} }
        c[key] = entry
        CacheTrim()
    end
    entry.t = math.max(tonumber(entry.t) or 0, Now())
    local chars = {}
    for _, ch in ipairs(answer.chars) do
        chars[#chars + 1] = { name = ch.name, alt = ch.alt or nil, rank = ch.rank, max = ch.max }
    end
    local from, scope = ns.NameKey(answer.from), CacheScope()
    for i, a in ipairs(entry.list) do
        if ns.NameKey(a.from) == from and a.g == scope then
            table.remove(entry.list, i)
            break
        end
    end
    entry.list[#entry.list + 1] = { from = answer.from, chars = chars, help = answer.help or nil, t = Now(),
        cached = true, g = scope }
end

-- The last search's answers kept for a recipe ("r", its ID) or a profession ("p", its skill
-- line), heard in my guild's scope (CacheScope): { t = when searched, list = { { from, chars,
-- help, t = when answered, cached } } }, or nil.
function Recipes:Cached(kind, key)
    local entry = Cache()[kind][key]
    if type(entry) ~= "table" or not tonumber(entry.t) or type(entry.list) ~= "table" then return nil end
    -- (t: the newest answer in my scope; the entry's own t is any guild's, as a character of
    -- another guild searching on this account set it)
    local scope, list, t = CacheScope(), {}, nil
    for _, a in ipairs(entry.list) do
        if a.g == scope then
            list[#list + 1] = a
            if tonumber(a.t) and (not t or a.t > t) then t = a.t end
        end
    end
    return { t = t or entry.t, list = list }
end

-- My last recipe searches (saved: s.recent = { { id, t }, ... }, newest first, one per recipe):
-- only those that went out. For the Professions page when it opens.
local RECENT_MAX = 8

local function NoteRecent(id)
    local s = Store()
    local list = { { id = id, t = Now() } }
    for _, r in ipairs(type(s.recent) == "table" and s.recent or {}) do
        if type(r) == "table" and r.id ~= id and #list < RECENT_MAX then list[#list + 1] = r end
    end
    s.recent = list
end

-- { { id, t }, ... }: those the game still has.
function Recipes:Recent()
    local list, saved = {}, Store().recent
    for _, r in ipairs(type(saved) == "table" and saved or {}) do
        if type(r) == "table" and byID[r.id or 0] and tonumber(r.t) then list[#list + 1] = r end
    end
    return list
end

local function PruneCache()
    local now = Now()
    for _, kind in ipairs({ "r", "p" }) do
        local c = Cache()[kind]
        for key, entry in pairs(c) do
            local keep = {}
            if type(entry) == "table" and type(entry.list) == "table" then
                for _, a in ipairs(entry.list) do
                    if type(a) == "table" and tonumber(a.t) and now - a.t < CACHE_KEEP
                        and type(a.from) == "string" and type(a.chars) == "table" then
                        a.cached = true
                        keep[#keep + 1] = a
                    end
                end
            end
            if #keep == 0 or not tonumber(entry.t) or now - entry.t >= CACHE_KEEP then
                c[key] = nil
            else
                entry.list = keep
            end
        end
    end
end

local function AddAnswer(key, answer)
    if not asking.answers[key] then asking.order[#asking.order + 1] = key end
    asking.answers[key] = answer
end

-- Ask my guild and the allied guilds who can make this recipe. My own characters are listed at
-- once, with no message. Returns false, "wait" within ASK_EVERY of my last question; otherwise
-- true, and whether the question could go out (false: no guild or alliance channel ready).
function Recipes:Ask(id)
    if not byID[id] then return false, "unknown" end
    local now = GetTime()
    if self:AskWait() > 0 then return false, "wait" end
    lastAskAt = now
    asking = { q = math.random(1, 1000000000), r = id, at = now, answers = {}, order = {} }
    local me = ns.FullName("player")
    local chars = {}
    local cooldown = CooldownLeft(id)
    for _, w in ipairs(self:WhoKnows(id)) do
        chars[#chars + 1] = { name = w.name, alt = w.alt or false,
            readyAt = not w.alt and cooldown and now + cooldown or nil }
    end
    if #chars > 0 then
        AddAnswer(ns.NameKey(me), { from = me, chars = chars,
            help = self:IsHelping(), after = 0, mine = true })
    end
    local sent = false
    if ns.Comm:IsReady() then
        sent = ns.Comm:Send("RQ", { v = VERSION, q = asking.q, r = id, b = Build() }, "NORMAL", true) or sent
    end
    if ns.Alliance:IsActive() and ns.Comm:IsAllyReady() then
        sent = ns.Comm:SendAlly("RQ", { v = VERSION, q = asking.q, r = id, b = Build() }, "NORMAL", true,
            ns.Comm.RECIPE_PREFIX) or sent
    end
    -- (the past answers start over only once the question went out: unsent, nobody can answer)
    if sent then
        CacheStart("r", id)
        NoteRecent(id)
    end
    Changed()
    return true, sent
end

-- Close the question (the page closed): later answers are ignored.
function Recipes:Forget()
    asking = nil
    profAsking = nil
    Changed()
end

-- Seconds before I can ask about a profession again (0: now).
function Recipes:ProfAskWait()
    return lastProfAskAt and math.max(0, lastProfAskAt + ASK_EVERY - GetTime()) or 0
end

-- My profession question, while it's on screen (as GetQuestion; p = the profession). An answer's
-- chars: { name, alt, rank, max }.
function Recipes:GetProfQuestion() return profAsking end

-- Ask my guild and the allied guilds who has this profession, and their skill. My characters at
-- once. Returns as Ask.
function Recipes:AskProfession(prof)
    if not self.PROFESSIONS[prof] then return false, "unknown" end
    local now = GetTime()
    if self:ProfAskWait() > 0 then return false, "wait" end
    lastProfAskAt = now
    profAsking = { q = math.random(1, 1000000000), p = prof, at = now, answers = {}, order = {} }
    local me = ns.FullName("player")
    local chars = {}
    for _, w in ipairs(self:WhoHas(prof)) do
        chars[#chars + 1] = { name = w.name, alt = w.alt or false, rank = w.rank, max = w.max }
    end
    if #chars > 0 then
        profAsking.order[1] = ns.NameKey(me)
        profAsking.answers[ns.NameKey(me)] = { from = me, chars = chars, help = self:IsHelping(), after = 0, mine = true }
    end
    local sent = false
    local question = { v = VERSION, q = profAsking.q, p = prof }
    if ns.Comm:IsReady() then sent = ns.Comm:Send("PQ", question, "NORMAL", true) or sent end
    if ns.Alliance:IsActive() and ns.Comm:IsAllyReady() then
        sent = ns.Comm:SendAlly("PQ", question, "NORMAL", true, ns.Comm.RECIPE_PREFIX) or sent
    end
    if sent then CacheStart("p", prof) end -- (as Ask)
    Changed()
    return true, sent
end

local function Prune(list, now, keep)
    for key, t in pairs(list) do
        if now - t > keep then list[key] = nil end
    end
end

local function OnQuestion(scope, sender, p, isSelf)
    if isSelf or not ready or not Recipes:IsSharing() then return end
    local id, q = tonumber(p.r), tonumber(p.q)
    if not id or not q or not byID[id] then return end -- (a recipe this game version doesn't have)
    local now = GetTime()
    local key = ns.NameKey(sender)
    Prune(lastAsked, now, 60)
    Prune(heard, now, 120)
    -- The same question again: it comes on both sides, the guild and the alliance (my guildmates
    -- hear the alliance channel too). Not a new question, nothing to log.
    local done = key .. "#" .. q
    if heard[done] then return end
    if lastAsked[key] and now - lastAsked[key] < ASK_EVERY - 1 then
        ns.Comm:LogNote("recipe question from " .. tostring(sender) .. " ignored: asked again too soon", "recipe questions too fast")
        return
    end
    lastAsked[key] = now
    heard[done] = now
    local who = Recipes:WhoKnows(id)
    if #who == 0 then return end
    C_Timer.After(ANSWER_WAIT[1] + math.random() * (ANSWER_WAIT[2] - ANSWER_WAIT[1]), function()
        if not Recipes:IsSharing() then return end
        local k = {}
        for i, w in ipairs(who) do
            if i > MAX_CHARS then break end
            k[#k + 1] = { c = w.name, a = w.alt or nil, cd = not w.alt and CooldownLeft(id) or nil }
        end
        local answer = { v = VERSION, to = sender, q = q, r = id, k = k, h = Recipes:IsHelping() or nil }
        if scope == "guild" then
            ns.Comm:Send("RA", answer, "BULK", true)
        else
            ns.Comm:SendAlly("RA", answer, "BULK", true, ns.Comm.RECIPE_PREFIX)
        end
    end)
end

local function OnAnswer(scope, sender, p, isSelf)
    if isSelf or type(p.k) ~= "table" then return end
    local mine = asking and ns.IsMe(p.to) and tonumber(p.q) == asking.q and tonumber(p.r) == asking.r
    local r = tonumber(p.r)
    if not mine and not (ready and r and byID[r]) then return end
    local now = GetTime()
    local chars = {}
    for i, c in ipairs(p.k) do
        if i > MAX_CHARS then break end
        -- A character's name: no "|" (no colors, icons or links in someone else's list).
        if type(c) == "table" and type(c.c) == "string" and c.c ~= "" and #c.c <= NAME_MAX
            and not c.c:find("|", 1, true) then
            local cd = tonumber(c.cd)
            chars[#chars + 1] = { name = c.c, alt = c.a and true or false, readyAt = cd and cd > 0 and now + cd or nil }
        end
    end
    if #chars == 0 then return end
    if not mine then
        -- (someone else's question: kept for later, nothing shown now)
        CacheAnswer("r", r, { from = sender, chars = chars, help = p.h and true or false })
        return
    end
    -- (No guild: the one who answered may answer for an alt in another guild, and the asker only
    -- needs who to whisper. The alliance messages' g stays, Comm.lua checks the sender with it.)
    AddAnswer(ns.NameKey(sender), { from = sender, chars = chars, help = p.h and true or false, after = now - asking.at })
    CacheAnswer("r", asking.r, asking.answers[ns.NameKey(sender)])
    Changed()
end

local function OnProfQuestion(scope, sender, p, isSelf)
    if isSelf or not ready or not Recipes:IsSharing() then return end
    local prof, q = tonumber(p.p), tonumber(p.q)
    if not prof or not q or not Recipes.PROFESSIONS[prof] then return end
    local now = GetTime()
    local key = ns.NameKey(sender)
    Prune(lastProfAsked, now, 60)
    Prune(heard, now, 120)
    local done = key .. "#p" .. q
    if heard[done] then return end -- (the same question on the other side)
    if lastProfAsked[key] and now - lastProfAsked[key] < ASK_EVERY - 1 then
        ns.Comm:LogNote("profession question from " .. tostring(sender) .. " ignored: asked again too soon", "profession questions too fast")
        return
    end
    lastProfAsked[key] = now
    heard[done] = now
    local who = Recipes:WhoHas(prof)
    if #who == 0 then return end
    C_Timer.After(ANSWER_WAIT[1] + math.random() * (ANSWER_WAIT[2] - ANSWER_WAIT[1]), function()
        if not Recipes:IsSharing() then return end
        local k = {}
        for i, w in ipairs(who) do
            if i > MAX_CHARS then break end
            k[#k + 1] = { c = w.name, a = w.alt or nil, s = w.rank, m = w.max }
        end
        local answer = { v = VERSION, to = sender, q = q, p = prof, k = k, h = Recipes:IsHelping() or nil }
        if scope == "guild" then
            ns.Comm:Send("PA", answer, "BULK", true)
        else
            ns.Comm:SendAlly("PA", answer, "BULK", true, ns.Comm.RECIPE_PREFIX)
        end
    end)
end

local function OnProfAnswer(scope, sender, p, isSelf)
    if isSelf or type(p.k) ~= "table" then return end
    local mine = profAsking and ns.IsMe(p.to) and tonumber(p.q) == profAsking.q and tonumber(p.p) == profAsking.p
    local prof = tonumber(p.p)
    if not mine and not (prof and Recipes.PROFESSIONS[prof]) then return end
    local chars = {}
    for i, c in ipairs(p.k) do
        if i > MAX_CHARS then break end
        if type(c) == "table" and type(c.c) == "string" and c.c ~= "" and #c.c <= NAME_MAX
            and not c.c:find("|", 1, true) then
            local rank, max = tonumber(c.s), tonumber(c.m)
            if rank and (rank < 1 or rank > 1000) then rank = nil end
            if max and (max < 1 or max > 1000) then max = nil end
            chars[#chars + 1] = { name = c.c, alt = c.a and true or false, rank = rank, max = max }
        end
    end
    if #chars == 0 then return end
    if not mine then
        CacheAnswer("p", prof, { from = sender, chars = chars, help = p.h and true or false })
        return
    end
    local key = ns.NameKey(sender)
    if not profAsking.answers[key] then profAsking.order[#profAsking.order + 1] = key end
    profAsking.answers[key] = { from = sender, chars = chars, help = p.h and true or false, after = GetTime() - profAsking.at }
    CacheAnswer("p", profAsking.p, profAsking.answers[key])
    Changed()
end

when.On("PQ", function(sender, p, isSelf) OnProfQuestion("guild", sender, p, isSelf) end)
when.OnAlly("PQ", function(sender, p, isSelf) OnProfQuestion("ally", sender, p, isSelf) end)
when.On("PA", function(sender, p, isSelf) OnProfAnswer("guild", sender, p, isSelf) end)
when.OnAlly("PA", function(sender, p, isSelf) OnProfAnswer("ally", sender, p, isSelf) end)
when.On("RQ", function(sender, p, isSelf) OnQuestion("guild", sender, p, isSelf) end)
when.OnAlly("RQ", function(sender, p, isSelf) OnQuestion("ally", sender, p, isSelf) end)
when.On("RA", function(sender, p, isSelf) OnAnswer("guild", sender, p, isSelf) end)
when.OnAlly("RA", function(sender, p, isSelf) OnAnswer("ally", sender, p, isSelf) end)

-- Login ---------------------------------------------------------------------------

function Recipes:OnLogin()
    PruneCache()
    if not (C_TradeSkillUI and C_TradeSkillUI.GetProfessionInfoByRecipeID and C_Spell and C_Spell.GetSpellName) then
        return
    end
    -- Once: recipes are shared now, and where to turn it off.
    if not Store().told then
        C_Timer.After(SWEEP_AFTER + 10, function()
            if Store().told then return end
            Store().told = true
            ns.Print(ns.L["Profession recipes are now shared: when someone in your guild or an allied guild asks who can make a recipe, La Taverne answers for your characters that know it, your alts in the guild or an allied guild too. To stop: the Professions tab, Share my recipes."])
        end)
    end
    local catalog = Store().catalog
    if CatalogCurrent(catalog) then
        Load(catalog)
        ScheduleSave(SAVE_AFTER)
    else
        C_Timer.After(SWEEP_AFTER, function() Recipes:StartSweep() end)
    end
    -- A recipe learned: saved again a moment later. Which event the game sends isn't known yet
    -- (to check in game): every likely one, those it doesn't have are skipped. (Forever's API
    -- documentation has NEW_RECIPE_LEARNED, LEARNED_SPELL_IN_SKILL_LINE and SKILL_LINES_CHANGED;
    -- LEARNED_SPELL_IN_TAB is the older name, kept in case.)
    local f = CreateFrame("Frame")
    for _, event in ipairs({ "NEW_RECIPE_LEARNED", "LEARNED_SPELL_IN_SKILL_LINE", "LEARNED_SPELL_IN_TAB",
        "SKILL_LINES_CHANGED" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function()
        if ready then ScheduleSave(2) end
    end)
end

-- /taverne recipes ask: each answer printed as it comes (until the next question).
local L = ns.L
local printed = {}
local watching, hold = false, false
local function OnOff(on) return on and L["on"] or L["off"] end
local function PrintAnswers()
    if not asking or hold then return end
    for _, key in ipairs(asking.order) do
        local a = asking.answers[key]
        local line = key .. "#" .. asking.q
        if a and not printed[line] then
            printed[line] = true
            local names = {}
            for _, c in ipairs(a.chars) do
                local left = c.readyAt and c.readyAt - GetTime()
                names[#names + 1] = c.name .. (c.alt and (" " .. L["(alt)"]) or "")
                    .. (left and left > 0 and (" " .. format(L["(ready in %d min)"], math.ceil(left / 60))) or "")
            end
            ns.Print(format(L["%s%s: %s%s (after %.1f s)"], a.mine and L["me: "] or "", a.from,
                table.concat(names, ", "), a.help and (", " .. L["available to help"]) or "", a.after))
        end
    end
end

-- /taverne recipes: what the catalog and my characters hold (test and diagnostics).
ns.commands.recipes = function(arg)
    local sub, rest = strtrim(arg or ""):match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if sub == "ask" and rest ~= "" then
        local entry = Recipes:Get(tonumber(rest)) or Recipes:Search(rest, 1)[1]
        if not entry then
            ns.Print(format(L["No recipe found for \"%s\"."], rest))
            return
        end
        if not watching then
            watching = true
            Recipes:OnChange(PrintAnswers)
        end
        hold = true -- (my own characters come with the question: printed after the line saying it went)
        local ok, sent = Recipes:Ask(entry.id)
        hold = false
        if not ok then
            ns.Print(sent == "wait" and format(L["One search every %d seconds."], ASK_EVERY) or L["Can't ask about that recipe."])
        else
            ns.Print(format(sent and L["Asked who can make %s (%d): answers below as they come."]
                or L["Asked who can make %s (%d): nothing sent, no guild or alliance channel ready."], entry.name, entry.id))
            PrintAnswers()
        end
    elseif sub == "share" or sub == "help" then
        local on = rest:lower() ~= "off"
        if sub == "share" then Recipes:SetSharing(on) else Recipes:SetHelping(on) end
        ns.Print(format(sub == "share" and L["Answering questions about my recipes: %s"] or L["Available to help: %s"], OnOff(on)))
    elseif sub == "skills" then
        -- What the game says of my professions' skill (the Professions page shows it).
        local any = false
        for prof, s in pairs(Recipes:MySkills()) do
            any = true
            ns.Print(format("%s (%d): %d/%d", profNames[prof] or "?", prof, s[1], s[2]))
        end
        if not any then ns.Print(L["No profession skill found on this character."]) end
    elseif sub == "dump" then
        -- Every recipe's name in this client's language, saved for the shipped name list
        -- (Data/RecipeNames.lua is made from it). Run on a French and an English client.
        if not ready then
            ns.Print(L["The recipe list isn't ready yet."])
            return
        end
        local names, profs = {}, {}
        for _, entry in ipairs(entries) do names[entry.id] = entry.name end
        for prof, name in pairs(profNames) do profs[prof] = name end
        ns.db.recipeNameDump = ns.db.recipeNameDump or {}
        ns.db.recipeNameDump[GetLocale()] = { build = Build(), t = Now(), count = #entries, names = names, profs = profs }
        ns.Print(format(L["Recipe names saved for %s: %d recipes. /reload (or log out) writes them to the saved variables."],
            GetLocale(), #entries))
    elseif sub == "sweep" then
        ns.Print(Recipes:StartSweep() and L["Recipe list: building it again..."] or L["Recipe list: already being built, or not possible here."])
    elseif sub == "find" and rest ~= "" then
        local found = Recipes:Search(rest, 20)
        ns.Print(format(L["%d recipe(s) for \"%s\":"], #found, rest))
        for _, entry in ipairs(found) do
            local names = {}
            for _, w in ipairs(Recipes:WhoKnows(entry.id)) do names[#names + 1] = w.name .. (w.alt and (" " .. L["(alt)"]) or "") end
            ns.Print(entry.id, entry.name, "-", Recipes:ProfessionName(entry.prof) or entry.prof,
                #names > 0 and ("- " .. format(L["known by %s"], table.concat(names, ", "))) or "")
        end
    elseif sub == "save" then
        local ok, n = Recipes:SaveMine()
        if ok then
            ns.Print(format(L["Saved: this character knows %d recipe(s)."], n))
        else
            ns.Print(n == "no guild yet" and L["Your guild isn't known yet: saved again in a few seconds."]
                or L["The recipe list isn't ready yet."])
        end
    else
        local sweeping, at, last = Recipes:IsSweeping()
        local catalog = Store().catalog
        if sweeping then
            ns.Print(format(L["Recipe list: being built, %d%%"], math.floor(at / last * 100)))
        elseif not ready then
            ns.Print(format(L["Recipe list: not built yet (starts %d s after login, out of combat)."], SWEEP_AFTER))
        else
            local total, per = Recipes:Counts()
            ns.Print(format(L["Recipe list: %d recipes, game build %s"], total, tostring(catalog and catalog.build)))
            local lines = {}
            for prof, n in pairs(per) do lines[#lines + 1] = (profNames[prof] or prof) .. " " .. n end
            table.sort(lines)
            ns.Print(table.concat(lines, ", "))
        end
        local s = Recipes.lastSweep
        if s then
            local skipped = {}
            for prof, n in pairs(s.skipped) do skipped[#skipped + 1] = prof .. ":" .. n end
            ns.Print(format(L["Last build: %d recipes, %.2f s of work over %d frames, %.1f s in all; other skill lines left out: %s"],
                s.count, s.work / 1000, s.frames, s.seconds, #skipped > 0 and table.concat(skipped, " ") or L["none"]))
        end
        local me = ns.FullName("player")
        for name, char in pairs(Store().chars or {}) do
            if type(char) == "table" then
                ns.Print(format(L["%s: %s recipe(s), guild %s%s, saved %s"], name == me and L["this character"] or name,
                    tostring(char.count), tostring(char.guild), char.test and (" " .. L["(test)"]) or "",
                    date("%Y-%m-%d %H:%M", char.t or 0)))
            end
        end
        ns.Print(format(L["Answering questions: %s, available to help: %s"], OnOff(Recipes:IsSharing()), OnOff(Recipes:IsHelping())))
        ns.Print(L["/taverne recipes find <text> | ask <id or text> | share on|off | help on|off | save | sweep | dump"])
    end
end
