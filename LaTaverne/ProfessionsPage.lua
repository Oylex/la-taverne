-- The Professions page: who in my guild or the allied guilds can make a recipe.
-- - Left: a search box (a recipe's name, or shift-click an item into it) and a list: the
--   professions to start with; typing searches every recipe (this client's own recipe list,
--   Recipes.lua: nothing is asked while typing); a profession picked lists its recipes (the box
--   filters them), "Who has it?" first: the right side then shows who has the profession, and
--   their skill (asked in the background as for a recipe). "< Professions" goes back.
-- - Right: my last searches when the page opens (a click opens the recipe, nothing is sent). Then
--   the recipe picked and its reagents (read from this client: how many my bags hold of each),
--   Search, and the answers in three parts, by who can help now: this search's, the kept ones of
--   players online now, the other kept ones (dimmed). A row: the player as everywhere, their zone
--   when they share it on the map (or the guild roster shows it), skill or cooldown, another of
--   their characters, available to help, and Whisper (the chat box opened on them, a short text
--   with the item's link, not sent). My own characters are listed at once.
-- - Bottom: share my recipes (answer the questions), available to help.
-- Leaving the page forgets the question; the answers kept are Recipes.lua's.
local ADDON, ns = ...
ns.PerfMark("ProfessionsPage")
local L = ns.L

local function Kit() return ns.UIKit end

local SUGGEST_H = 24     -- a suggestion row
local FRESH_FOR = 600    -- a profession opened isn't asked again within this of its last answers (s)
local PROF_H = 30        -- a profession's row, at least (taller: the professions fill the box)
local TWO_LINES_H = 36   -- a recipe with its name in the other language on a second line
local ANSWER_H = 26      -- an answer row
local PART_H = 24        -- the title of a part of the answers
local RECENT_H = 34      -- a line of my last searches
local SEARCHING_FOR = 15 -- seconds "Searching..." is shown after asking (answers still come after)
local SUGGEST_MAX = 50

local panel
local selected            -- the recipe picked (ID)
local browse              -- the profession picked (its classic skill line), nil: the list of professions
local itemIndex           -- [item ID] = { recipe ID, ... }, built the first time an item is shift-clicked
local itemIndexOf         -- the recipe list it was built from (Recipes.loads): built again after a new one
local Fill                -- (below)

-- A recipe's icon: the item it makes (many recipe spells only have the game's placeholder icon),
-- else the spell's own (enchants make no item). Read from the client, kept once found.
local icons = {}
local function RecipeIcon(id)
    if icons[id] then return icons[id] end
    local ok, icon = pcall(function()
        local out = C_TradeSkillUI.GetRecipeOutputItemData(id)
        local made = type(out) == "table" and out.itemID
        if made and made > 0 then
            return out.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(made))
        end
    end)
    if not (ok and icon) then
        ok, icon = pcall(function() return C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(id) end)
    end
    icon = ok and icon or nil
    if icon then icons[id] = icon end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- A recipe's tooltip: the game's own one for the item it makes (stats, level, binding), else the
-- spell's (enchants make no item), then its profession and whether I know it. Only the names
-- when the client has neither.
-- An item not loaded yet: the game shows "Retrieving item information", then builds the tooltip
-- again once it's there, which drops lines added after it. So my lines are added from the game's
-- own tooltip hook, which runs on every build (each time for the recipe being shown only).
local tipFor -- { owner, entry, added }: the recipe GameTooltip shows now

-- Reagent names: from the client's item cache. One it has never seen comes from the server a
-- moment later (GET_ITEM_INFO_RECEIVED): "..." until then, and the page fills it in.
local waitingItems = {} -- [item ID] = true: asked for, the page shows it again once it's there
local function ItemName(itemID)
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = get and get(itemID)
    if name and name ~= "" then return name end
    waitingItems[itemID] = true
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, itemID) end
    return nil
end

local function ItemIcon(itemID)
    local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(itemID)
    if not icon then waitingItems[itemID] = true end
    return icon or "Interface\\Icons\\INV_Misc_QuestionMark"
end

-- "have/need": green when my bags hold enough, orange when not.
local function HaveColor(have, need)
    if have >= need then return 0.13, 1, 0.13 end
    return 1, 0.6, 0
end

local function AddRecipeLines(tooltip, entry)
    local R = ns.Recipes
    if R:Knows(entry.id) then tooltip:AddLine(L["You know this recipe."], 0.13, 1, 0.13) end
    -- (no reagents: the game's recipe tooltip lists them, and the page shows them with counts)
end

local tipHooked = false
local function HookTooltip()
    if tipHooked or not (TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall) then return end
    tipHooked = true
    TooltipDataProcessor.AddTooltipPostCall(TooltipDataProcessor.AllTypes or "ALL", function(tooltip)
        local t = tipFor
        if tooltip ~= GameTooltip or not t or tooltip:GetOwner() ~= t.owner then return end
        AddRecipeLines(tooltip, t.entry)
        t.added = true
    end)
end

-- spellFirst: the recipe's own tooltip (the list); else the item it makes, when it makes one.
local function RecipeTooltip(owner, entry, spellFirst)
    HookTooltip()
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local t = { owner = owner, entry = entry, spellFirst = spellFirst }
    tipFor = t
    local shown = spellFirst and pcall(GameTooltip.SetSpellByID, GameTooltip, entry.id)
    if not shown then
        local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, entry.id)
        local itemID = ok and type(out) == "table" and out.itemID
        shown = itemID and itemID > 0 and pcall(GameTooltip.SetItemByID, GameTooltip, itemID)
    end
    if not shown then shown = pcall(GameTooltip.SetSpellByID, GameTooltip, entry.id) end
    if not shown or GameTooltip:NumLines() == 0 then
        t.added = false
        GameTooltip:SetText(entry.name)
    end
    -- (only the name, or a client without the hook: added here, once)
    if not t.added then AddRecipeLines(GameTooltip, entry) end
    GameTooltip:Show()
end

local function HideRecipeTooltip()
    tipFor = nil
    GameTooltip:Hide()
end

local function Duration(seconds)
    if seconds >= 3600 then return format(L["%d h"], math.ceil(seconds / 3600)) end
    return format(L["%d min"], math.max(1, math.ceil(seconds / 60)))
end

-- How long ago (server seconds): "5 min", "3 h", "2 d".
local function Ago(seconds)
    if seconds >= 86400 then return format(L["%d d"], math.floor(seconds / 86400)) end
    if seconds >= 3600 then return format(L["%d h"], math.floor(seconds / 3600)) end
    return format(L["%d min"], math.max(1, math.floor(seconds / 60)))
end

-- The item a recipe makes, as a chat link, given to done(link) once the item is loaded (its name
-- comes from the server the first time). An enchant makes no item: the recipe's own link, or its
-- name in brackets.
local function RecipeLink(id, done)
    local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, id)
    local itemID = ok and type(out) == "table" and out.itemID
    if itemID and itemID > 0 then
        local Item = _G.Item
        if Item and Item.CreateFromItemID then
            local item = Item:CreateFromItemID(itemID)
            item:ContinueOnItemLoad(function() done(item:GetItemLink() or out.hyperlink) end)
            return
        end
        if type(out.hyperlink) == "string" and not out.hyperlink:find("[]", 1, true) then
            done(out.hyperlink)
            return
        end
    end
    -- (Two lookups, not a list: Forever has no C_TradeSkillUI.GetRecipeLink, and a nil first in a
    -- list stops ipairs before C_Spell.GetSpellLink.)
    local link
    for _, get in pairs({ recipe = C_TradeSkillUI.GetRecipeLink, spell = C_Spell.GetSpellLink }) do
        if not link then
            local got, value = pcall(get, id)
            if got and type(value) == "string" and value ~= "" then link = value end
        end
    end
    done(link or ("[" .. (C_Spell.GetSpellName(id) or "?") .. "]"))
end

-- Whisper: the chat box opened on them, with the text ready (not sent). With the gamepad UI on,
-- La Taverne doesn't open the game's windows: a clickable name in the chat instead.
local function Whisper(name, id)
    RecipeLink(id, function(link)
        -- Every reagent in my bags: said, they know I bring the materials.
        local text = format(ns.Recipes:HasReagents(id) and L["Hi, could you make %s? I have the materials."]
            or L["Hi, could you make %s?"], link)
        if ns.GamepadUI() then
            local label = "|cff71d5ff[" .. name .. "]|r"
            local player = GetPlayerLink and GetPlayerLink(name, label) or ("|Hplayer:" .. name .. "|h" .. label .. "|h")
            ns.Print(format(L["Click %s to whisper them."], player) .. " " .. text)
            return
        end
        local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
        if not tell then return end
        tell(name)
        local get = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or _G.ChatEdit_GetActiveWindow
        local box = get and get()
        if box and box.Insert then box:Insert(text) end
    end)
end

-- The chat box opened on them, nothing typed (a profession: they say what they can make).
local function WhisperPlain(name)
    if ns.GamepadUI() then
        local label = "|cff71d5ff[" .. name .. "]|r"
        local player = GetPlayerLink and GetPlayerLink(name, label) or ("|Hplayer:" .. name .. "|h" .. label .. "|h")
        ns.Print(format(L["Click %s to whisper them."], player))
        return
    end
    local tell = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
    if tell then tell(name) end
end

-- Shift-clicking an item --------------------------------------------------------------------

-- Which recipes make this item: from the recipe list, the item each one makes (read from the
-- client, no server request: the item's ID only). Built once, the first time.
local function RecipesMaking(itemID)
    if not ns.Recipes:IsReady() then return nil end -- (nothing cached before the list is there)
    if not itemIndex or itemIndexOf ~= ns.Recipes.loads then
        itemIndex = {}
        itemIndexOf = ns.Recipes.loads
        for _, entry in ipairs(ns.Recipes:All()) do
            local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, entry.id)
            local made = ok and type(out) == "table" and out.itemID
            if made and made > 0 then
                itemIndex[made] = itemIndex[made] or {}
                table.insert(itemIndex[made], entry.id)
            end
        end
    end
    return itemIndex[itemID]
end

-- A link put in the search box (shift-click on an item, an enchant, a recipe): its recipes picked.
local lastLink, lastLinkAt
local function TakeLink(link)
    if not (panel and panel.search and panel.search:HasFocus()) or type(link) ~= "string" then return end
    if link == lastLink and GetTime() - lastLinkAt < 0.2 then return end -- (the same click, by the other hook)
    lastLink, lastLinkAt = link, GetTime()
    local name = link:match("|h%[(.-)%]|h") or ""
    local itemID = tonumber(link:match("|Hitem:(%d+)"))
    local spellID = tonumber(link:match("|Henchant:(%d+)") or link:match("|Hspell:(%d+)"))
    local ids = itemID and RecipesMaking(itemID) or (spellID and ns.Recipes:Get(spellID) and { spellID }) or nil
    -- The name as plain text, the box still being typed in (Backspace, another shift-click). In
    -- every profession: the item's recipe may be in another.
    browse = nil
    panel.search:SetText(name)
    panel.search:SetCursorPosition(#name)
    if ids and ids[1] then
        panel.linked = ids
        selected = ids[1]
    else
        panel.linked = nil
        ns.Print(format(L["No recipe makes %s."], link))
    end
    Fill()
end

local hooked = false
local function HookLinks()
    if hooked then return end
    hooked = true
    -- Whichever the game has: the item link goes to the chat box (or ours, while it has the
    -- focus). Both when both exist (which one a shift-click calls isn't known); one may call the
    -- other, so TakeLink ignores the same link twice in a moment.
    if type(_G.ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", TakeLink) end
    if ChatFrameUtil and type(ChatFrameUtil.InsertLink) == "function" then hooksecurefunc(ChatFrameUtil, "InsertLink", TakeLink) end
end

-- Rows ----------------------------------------------------------------------------------------

local function InitSuggestion(row, entry)
    local K = Kit()
    if not row.init then
        row.init = true
        K.RowBackground(row)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetPoint("LEFT", 4, 0)
        row.name = K.NewLabel(row, "", "GameFontHighlightSmall")
        row.name:SetJustifyH("LEFT")
        row.name:SetWordWrap(false)
        -- The name in the other language, on a second line (Options).
        row.other = K.NewLabel(row, "", "GameFontDisableSmall")
        row.other:SetPoint("TOPLEFT", row.name, "BOTTOMLEFT", 0, -2)
        row.other:SetPoint("RIGHT", -6, 0)
        row.other:SetJustifyH("LEFT")
        row.other:SetWordWrap(false)
        -- Known by me or one of my alts: a check at the right.
        row.known = row:CreateTexture(nil, "ARTWORK")
        row.known:SetSize(14, 14)
        row.known:SetPoint("RIGHT", -6, 0)
        row.known:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
        row.prof = K.NewLabel(row, "", "GameFontDisableSmall")
        row.prof:SetPoint("RIGHT", -6, 0)
        row.prof:SetWidth(84)
        row.prof:SetJustifyH("RIGHT")
        row.prof:SetWordWrap(false)
        row.glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
        row.glow:SetAllPoints()
        row.glow:SetColorTexture(1, 0.82, 0, 0.18)
        -- Under the mouse: lit, as the game's lists.
        row.hover = row:CreateTexture(nil, "HIGHLIGHT")
        row.hover:SetAllPoints()
        row.hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        row.hover:SetBlendMode("ADD")
        row.hover:SetAlpha(0.6)
        row:EnableMouse(true)
        row:SetScript("OnMouseUp", function(self)
            local e = self.entry
            if e.kind == "prof" then
                panel:OpenProfession(e.prof)
                return
            end
            selected = e.kind ~= "who" and e.id or nil
            panel.linked = nil
            Fill()
        end)
        row:SetScript("OnEnter", function(self)
            if not self.entry.kind then RecipeTooltip(self, self.entry, true) end
        end)
        row:SetScript("OnLeave", HideRecipeTooltip)
    end
    row.entry = entry
    local prof = entry.kind == "prof"
    local other = not entry.kind and ns.Recipes:OtherName(entry.id)
    row.icon:SetSize(prof and 24 or 18, prof and 24 or 18)
    row.name:SetFontObject(prof and "GameFontHighlight" or "GameFontHighlightSmall")
    row.name:ClearAllPoints()
    row.name:SetPoint("LEFT", row.icon, "RIGHT", prof and 8 or 6, other and 7 or 0)
    row.name:SetPoint("RIGHT", (entry.kind or browse) and not entry.skill and -6 or -90, 0)
    row.other:SetText(other or "")
    row.other:SetShown(other and true or false)
    if entry.kind then
        -- A profession, or its "Who has it?" line: its icon and name.
        row.icon:SetTexture(entry.icon)
        row.name:SetText(entry.kind == "who" and ("|cffffd100" .. entry.name .. "|r") or entry.name)
        row.prof:SetText(entry.skill or "") -- (my own skill, on this character)
        row.prof:SetPoint("RIGHT", -6, 0)
        row.known:Hide()
        row.glow:SetShown(entry.kind == "who" and selected == nil)
        return
    end
    local known = ns.Recipes:KnownByMine(entry.id)
    row.known:SetShown(known)
    row.prof:SetPoint("RIGHT", known and -24 or -6, 0)
    -- (the name stops before the check, and before the profession moved left of it)
    if known then row.name:SetPoint("RIGHT", browse and -24 or -108, 0) end
    row.icon:SetTexture(RecipeIcon(entry.id))
    row.name:SetText(entry.name)
    row.prof:SetText(browse and "" or (ns.Recipes:ProfessionName(entry.prof) or ""))
    row.glow:SetShown(entry.id == selected)
end

-- A recipe the one who answered (the character to whisper) doesn't know: only other characters of
-- theirs do. The icon says so, its tooltip names them.
local function OtherOnly(answer)
    for _, c in ipairs(answer.chars) do
        if not c.alt then return false end
    end
    return true
end

-- The right side shows who has a profession (no recipe picked), not who can make a recipe.
local function ProfView()
    return browse ~= nil and not (selected and ns.Recipes:Get(selected))
end

-- Where the one who answered is: the zone they share on the map (AllyMap.lua), else, for a
-- guildmate, the one the guild roster shows. Nil when neither says.
local function ZoneOf(name)
    local zone = ns.AllyMap and ns.AllyMap.ZoneOf and ns.AllyMap:ZoneOf(name)
    if zone then return zone end
    local member = ns.Guild:GetMember(name)
    return member and member.zone
end

-- Online now, for a kept answer: a guildmate by the roster, an allied player when their La Taverne
-- was heard lately.
local function OnlineNow(name)
    local member = ns.Guild:GetMember(name)
    if member then return member.online and true or false end
    return ns.Vouch:HeardFrom(name)
end

-- A profession's answer: the skill of the character they're on in the row; their other characters
-- with it behind the icon, with their skills (worth knowing even when the one they're on has it:
-- an alt may be far higher). The skill only when known.
local function SkillText(c)
    return c.rank and (c.max and c.max > 0 and (c.rank .. "/" .. c.max) or tostring(c.rank)) or nil
end
local function SplitChars(answer)
    local own, others = nil, {}
    for _, c in ipairs(answer.chars or {}) do
        if c.alt then others[#others + 1] = c else own = c end
    end
    return own, others
end

-- The parts of the answers, by who can help now. Their titles are rows of the list: the same
-- tables from one refresh to the next (SetAnswers), only their count changes.
local ANSWERED = { part = L["Answered"], count = 0 }
local ONLINE = { part = L["Online, answered before"], count = 0 }
local EARLIER = { part = L["Earlier answers"], count = 0 }

-- A row is one or the other: a part's title, or an answer (row.body).
local function InitTitle(row, part)
    if not row.title then
        row.title = Kit().NewLabel(row, "", "GameFontNormalSmall")
        row.title:SetPoint("LEFT", 4, -1)
        row.line = row:CreateTexture(nil, "ARTWORK")
        row.line:SetColorTexture(1, 0.82, 0, 0.25)
        row.line:SetHeight(1)
        row.line:SetPoint("LEFT", row.title, "RIGHT", 8, 0)
        row.line:SetPoint("RIGHT", -4, 0)
    end
    row.title:SetText(part.part .. " (" .. part.count .. ")")
end

-- The answer's parts, once: at the right, each in its own place so they line up from row to row.
local OTHER_X, INFO_X = -64, -86
local function BuildAnswer(row)
    local K = Kit()
    row = CreateFrame("Frame", nil, row)
    row:SetAllPoints()
    K.RowBackground(row)
    ns.PlayerTip.Row(row) -- (the whole row: the player's tooltip and right-click menu)
    -- Under the mouse: lit, as the list on the left.
    row.hover = row:CreateTexture(nil, "HIGHLIGHT")
    row.hover:SetAllPoints()
    row.hover:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
    row.hover:SetBlendMode("ADD")
    row.hover:SetAlpha(0.6)
    -- The player, then their zone: the end is what's cut ("...").
    row.name = K.NewLabel(row, "")
    row.name:SetPoint("LEFT", 6, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.whisper = K.NewIconButton(row, "whisper", L["Whisper"], 22)
    row.whisper:SetPoint("RIGHT", -10, 0)
    row.whisper:SetScript("OnClick", function(self)
        local a = self:GetParent().answer
        if a and (a.isProf or (a.cached and ProfView())) then WhisperPlain(a.from)
        elseif a and selected then Whisper(a.from, selected) end
    end)
    -- Available to help: a green flag (hover: what it means). Drawn twice, the second added on:
    -- the game's flag alone is dark.
    row.badge = CreateFrame("Frame", nil, row)
    row.badge:SetSize(20, 20)
    row.badge:SetPoint("RIGHT", -38, 0)
    row.badge.icon = row.badge:CreateTexture(nil, "ARTWORK")
    row.badge.icon:SetAllPoints()
    row.badge.icon:SetTexture("Interface\\WorldStateFrame\\AllianceFlag")
    row.badge.icon:SetDesaturated(true)
    row.badge.icon:SetVertexColor(0.3, 1, 0.3)
    row.badge.glow = row.badge:CreateTexture(nil, "OVERLAY")
    row.badge.glow:SetAllPoints()
    row.badge.glow:SetTexture("Interface\\WorldStateFrame\\AllianceFlag")
    row.badge.glow:SetDesaturated(true)
    row.badge.glow:SetVertexColor(0.2, 0.8, 0.2)
    row.badge.glow:SetBlendMode("ADD")
    row.badge:EnableMouse(true)
    row.badge:SetScript("OnEnter", function(self)
        K.ShowTooltip(self, { L["Available to help"],
            L["This player ticked \"Available to help\": ask away."] })
    end)
    row.badge:SetScript("OnLeave", GameTooltip_Hide)
    -- A recipe known only on another of their characters, a profession on others too.
    row.other = CreateFrame("Frame", nil, row)
    row.other:SetSize(16, 16)
    row.other:SetPoint("RIGHT", OTHER_X, 0)
    row.other.icon = row.other:CreateTexture(nil, "ARTWORK")
    row.other.icon:SetAllPoints()
    row.other.icon:SetTexture("Interface\\Icons\\INV_Misc_GroupNeedMore")
    row.other.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.other:EnableMouse(true)
    row.other:SetScript("OnEnter", function(self)
        local row2 = self:GetParent()
        local a = row2.answer
        if not a then return end
        local own, others = SplitChars(a)
        local lines
        if not row2.isProf then
            lines = { L["On another character"],
                L["This player knows it on another of their characters: they'd have to log on it to make it."] }
        elseif own then
            lines = { L["Also on other characters"],
                L["This player has it on other characters too: they'd have to log on one to use it."] }
        else
            lines = { L["On another character"],
                L["This player has it on another of their characters: they'd have to log on it to use it."] }
        end
        for _, c in ipairs(others) do
            local skill = row2.isProf and SkillText(c)
            lines[#lines + 1] = "|cffffffff" .. c.name .. "|r" .. (skill and ("  " .. skill) or "")
        end
        K.ShowTooltip(self, lines)
    end)
    row.other:SetScript("OnLeave", GameTooltip_Hide)
    -- The skill (a profession) or the cooldown (a recipe).
    row.info = K.NewLabel(row, "", "GameFontHighlightSmall")
    row.info:SetPoint("RIGHT", INFO_X, 0)
    row.info:SetJustifyH("RIGHT")
    row.info:SetWordWrap(false)
    return row
end

local function InitAnswer(row, answer)
    if row.title then
        row.title:SetShown(answer.part ~= nil)
        row.line:SetShown(answer.part ~= nil)
    end
    if row.body then row.body:SetShown(not answer.part) end
    if answer.part then
        InitTitle(row, answer)
        return
    end
    if not row.body then row.body = BuildAnswer(row) end
    row = row.body
    row.answer = answer
    -- (a kept answer: dimmed and Whisper grayed out, unless they're online now)
    local cached, name = answer.cached, answer.from
    local away = cached and not OnlineNow(name) or false
    local isProf = answer.isProf or (cached and ProfView()) or false
    local own, others = SplitChars(answer)
    row.isProf = isProf
    local zone = not answer.mine and not cached and ZoneOf(name) or nil
    zone = zone and zone:gsub("|", "||") or nil
    local skill = isProf and own and SkillText(own) or nil
    local ready
    for _, c in ipairs(answer.chars) do
        local left = c.readyAt and c.readyAt - GetTime()
        if left and left > 0 then
            ready = "|cffff9900" .. format(L["ready in %s"], Duration(left)) .. "|r"
            break
        end
    end
    row.name:SetText(ns.PlayerTip.Text(name)
        .. (answer.mine and ("  |cff40ff40" .. L["(you)"] .. "|r") or "")
        .. (zone and ("  |cff808080\194\183  " .. zone .. "|r") or ""))
    row.info:SetText(skill or ready or "")
    row.name:SetPoint("RIGHT", INFO_X - ((skill or ready) and row.info:GetStringWidth() + 10 or 0), 0)
    row.other:SetShown(isProf and #others > 0 or not isProf and OtherOnly(answer))
    row.badge:SetShown(answer.help and true or false)
    row.whisper:SetShown(not answer.mine)
    row.whisper:SetUsable(not away)
    for _, w in ipairs({ row.name, row.info, row.other, row.badge }) do w:SetAlpha(away and 0.6 or 1) end
    -- The row's own lines in the tooltip: what it's about, then where they are and the cooldown,
    -- or when they answered.
    local recipe = selected and ns.Recipes:Get(selected)
    local about = isProf and (ns.Recipes:ProfessionName(browse) or "") .. (skill and ("  " .. skill) or "")
        or (recipe and recipe.name) or ""
    ns.PlayerTip.SetRow(row, name, nil, function()
        local lines = { "|cffffd100" .. about .. "|r" }
        if cached then
            if tonumber(answer.t) then
                lines[2] = "|cff808080" .. format(L["Answered %s ago"], Ago(GetServerTime() - answer.t)) .. "|r"
            end
        elseif zone or ready then
            lines[2] = (zone or "") .. (zone and ready and "  \194\183  " or "") .. (ready or "")
        end
        return lines
    end, away)
end

-- A profession's answer, for its order: the skill of the character they're on, else (lower) the
-- best of their other characters'.
local function SkillKey(a)
    local own, others = SplitChars(a)
    if own then return tonumber(own.rank) or 0 end
    local best = 0
    for _, c in ipairs(others) do best = math.max(best, tonumber(c.rank) or 0) end
    return best - 1000
end

-- The answers' groups, first to last: mine, my favorites, available to help, the others.
local function Group(a)
    return a.mine and 0 or ns.Favorites.Is(a.from) and 1 or a.help and 2 or 3
end

-- In a group: a profession's by skill (SkillKey, highest first), a recipe's alphabetically.
local function Before(a, b, bySkill)
    local ga, gb = Group(a), Group(b)
    if ga ~= gb then return ga < gb end
    if bySkill then
        local ka, kb = SkillKey(a), SkillKey(b)
        if ka ~= kb then return ka > kb end
    end
    return (a.from or ""):lower() < (b.from or ""):lower()
end

-- The answers on screen. Set again only when they changed (another answer, a player in another
-- part), else redrawn in place: set every second, a Whisper click falling between press and
-- release was lost. The rows are compared by identity: an answer is the same table until its
-- player answers again, a part's title always is.
local function SetAnswers(list)
    local p = panel
    local same = p.shownAnswers and #p.shownAnswers == #list and p.answers.ForEachFrame
    if same then
        for i, a in ipairs(list) do
            if p.shownAnswers[i] ~= a then same = false break end
        end
    end
    if same then
        p.answers:ForEachFrame(function(row, data) InitAnswer(row, data) end)
    else
        p.shownAnswers = list
        Kit().SetListData(p.answers, list)
    end
end

-- A question's answers so far, in no order (ShowAnswers sorts them).
local function LiveAnswers(q)
    local list = {}
    for _, key in ipairs(q.order) do
        if q.answers[key] then list[#list + 1] = q.answers[key] end
    end
    return list
end

-- Shows the answers in their parts (ANSWERED, ONLINE, EARLIER: those with someone in them), each
-- in order (Before): live, then the kept ones of players not among them (saved tables: nothing is
-- added to them here). Then the line beside Search. asked: my question about it, if any; what: the
-- texts when nothing was searched, and when nobody has it.
local function ShowAnswers(live, kind, key, asked, what)
    local past = ns.Recipes:Cached(kind, key)
    local heard, online, earlier = {}, {}, {}
    for _, a in ipairs(live) do heard[ns.NameKey(a.from)] = true end
    for _, a in ipairs(past and past.list or {}) do
        if not heard[ns.NameKey(a.from)] then
            local part = OnlineNow(a.from) and online or earlier
            part[#part + 1] = a
        end
    end
    local list = {}
    local function Part(title, answers)
        title.count = 0
        if #answers == 0 then return end
        table.sort(answers, function(a, b) return Before(a, b, kind == "p") end)
        list[#list + 1] = title
        for _, a in ipairs(answers) do
            list[#list + 1] = a
            if not a.mine then title.count = title.count + 1 end
        end
    end
    Part(ANSWERED, live)
    Part(ONLINE, online)
    Part(EARLIER, earlier)
    SetAnswers(list)
    local ago = asked and GetTime() - asked.at
    local text
    if not asked then
        text = past and #past.list > 0 and format(L["Last search %s ago"], Ago(GetServerTime() - past.t)) or what.search
    elseif ago < SEARCHING_FOR then
        text = format(L["Searching... (%d answers)"], ANSWERED.count)
    elseif #live == 0 then
        text = what.nobody
    else
        text = format(L["%d answers, asked %s ago"], ANSWERED.count,
            ago < 60 and format(L["%d s"], math.floor(ago)) or Duration(ago))
    end
    panel.status:SetText(text)
end

local PROF_TEXTS = { search = L["Search for who has it: your guild and the allied guilds answer."],
    nobody = L["Nobody online has it, or nobody who can answer."] }
local RECIPE_TEXTS = { search = L["Search for who can make it: your guild and the allied guilds answer."],
    nobody = L["Nobody online knows it, or nobody who can answer."] }

-- My last searches ------------------------------------------------------------------------------
-- What the right side shows when the page opens. A click opens the recipe with its kept answers:
-- nothing is sent.

local function RecentRow(home, i)
    local row = home.rows[i]
    if row then return row end
    local K = Kit()
    row = CreateFrame("Button", nil, home)
    row:SetHeight(RECENT_H)
    row:SetPoint("TOPLEFT", 0, -28 - (i - 1) * RECENT_H)
    row:SetPoint("RIGHT", -8, 0)
    K.RowBackground(row)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(24, 24)
    row.icon:SetPoint("LEFT", 4, 0)
    row.ago = K.NewLabel(row, "", "GameFontDisableSmall")
    row.ago:SetPoint("RIGHT", -8, 0)
    row.name = K.NewLabel(row, "", "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 8, 1)
    row.info = K.NewLabel(row, "", "GameFontDisableSmall")
    row.info:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 8, -1)
    for _, label in ipairs({ row.name, row.info }) do
        label:SetPoint("RIGHT", row.ago, "LEFT", -8, 0)
        label:SetJustifyH("LEFT")
        label:SetWordWrap(false)
    end
    row:SetScript("OnClick", function(self) panel:OpenRecipe(self.id) end)
    row:SetScript("OnEnter", function(self)
        local entry = ns.Recipes:Get(self.id)
        if entry then RecipeTooltip(self, entry, true) end
    end)
    row:SetScript("OnLeave", HideRecipeTooltip)
    home.rows[i] = row
    return row
end

local function ShowRecent()
    local p, R = panel, ns.Recipes
    local list = R:Recent()
    -- (a small window: those that fit, the hint under them)
    local height = p.home:GetHeight() or 0
    local n = #list
    if height > 100 then n = math.min(n, math.floor((height - 28 - 30) / RECENT_H)) end
    for i = 1, n do
        local r, row = list[i], RecentRow(p.home, i)
        local entry, kept = R:Get(r.id), R:Cached("r", r.id)
        local count = kept and #kept.list or 0
        row.id = r.id
        row.icon:SetTexture(RecipeIcon(r.id))
        row.name:SetText(entry.name)
        row.info:SetText((R:ProfessionName(entry.prof) or "") .. "  \194\183  "
            .. (count == 0 and L["no answer"] or count == 1 and L["1 answer"] or format(L["%d answers"], count)))
        row.ago:SetText(Kit().Ago(r.t))
        row:Show()
    end
    for i = n + 1, #p.home.rows do p.home.rows[i]:Hide() end
    Kit().ShowSection(p.home.header, n > 0)
    p.pick:SetPoint("TOPLEFT", 4, n > 0 and -28 - n * RECENT_H - 10 or -12)
end

-- Reagents under the recipe picked -------------------------------------------------------------
-- One icon per reagent with "have/need" next to it. Hover: the item's tooltip; shift-click: its
-- link in chat (or in the search box while it has the focus: the recipes that make it).

local REAGENT_ICON = 22
local REAGENT_LINE = REAGENT_ICON + 6 -- a line of reagents (they wrap)

local function LinkReagent(itemID)
    local Item = _G.Item
    if not (Item and Item.CreateFromItemID) then return end
    local item = Item:CreateFromItemID(itemID)
    item:ContinueOnItemLoad(function()
        local link = item:GetItemLink()
        if not link then return end
        local insert = (ChatFrameUtil and ChatFrameUtil.InsertLink) or _G.ChatEdit_InsertLink
        if insert and insert(link) then return end
        -- (No chat box open: one is opened with the link.)
        if _G.ChatFrame_OpenChat then _G.ChatFrame_OpenChat(link) end
    end)
end

local function ReagentSlot(strip, i)
    strip.slots = strip.slots or {}
    local slot = strip.slots[i]
    if slot then return slot end
    slot = CreateFrame("Button", nil, strip)
    slot:SetHeight(REAGENT_ICON)
    slot.icon = slot:CreateTexture(nil, "ARTWORK")
    slot.icon:SetSize(REAGENT_ICON, REAGENT_ICON)
    slot.icon:SetPoint("LEFT", 0, 0)
    slot.count = Kit().NewLabel(slot, "", "GameFontHighlightSmall")
    slot.count:SetPoint("LEFT", slot.icon, "RIGHT", 3, 0)
    slot:RegisterForClicks("LeftButtonUp")
    slot:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if not pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID) then
            GameTooltip:SetText(ItemName(self.itemID) or "...")
        end
        if self.bank and self.bank > 0 then
            GameTooltip:AddLine(format(L["In your bank: %d"], self.bank), 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
    end)
    slot:SetScript("OnLeave", GameTooltip_Hide)
    slot:SetScript("OnClick", function(self)
        if IsShiftKeyDown() then LinkReagent(self.itemID) end
    end)
    strip.slots[i] = slot
    return slot
end

-- The strip for the recipe picked: built again when the recipe changes, the counts when the bags
-- change, an icon when its item comes from the server.
-- Places what shows on the right, top to bottom (the item made and the reagents may be hidden).
local function Layout()
    local p = panel
    local y = -48
    p.makes:ClearAllPoints()
    p.makes:SetPoint("RIGHT", -4, 0)
    if p.makes:IsShown() then
        p.makes:SetPoint("TOPLEFT", p.right, "TOPLEFT", 4, y)
        y = y - 30
    end
    p.reagents:ClearAllPoints()
    p.reagents:SetPoint("RIGHT", -4, 0)
    if p.reagents:IsShown() then
        p.reagents:SetPoint("TOPLEFT", p.right, "TOPLEFT", 4, y + 2)
        y = y - p.reagents:GetHeight() - 6
    end
    p.ask:ClearAllPoints()
    p.ask:SetPoint("TOPLEFT", p.right, "TOPLEFT", 4, y - 4)
    p.answers:ClearAllPoints()
    p.answers:SetPoint("TOPLEFT", p.right, "TOPLEFT", 0, y - 40)
    p.answers:SetPoint("BOTTOMRIGHT", -20, 0)
end

-- The item the recipe picked makes (none: an enchant), in the "Makes:" line.
local function ShowMakes()
    local m = panel.makes
    local itemID
    if selected then
        local ok, out = pcall(C_TradeSkillUI.GetRecipeOutputItemData, selected)
        itemID = ok and type(out) == "table" and out.itemID and out.itemID > 0 and out.itemID or nil
    end
    m.itemID = itemID
    m:SetShown(itemID ~= nil)
    if not itemID then return end
    m.icon:SetTexture(ItemIcon(itemID))
    local name = ItemName(itemID)
    local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(itemID)
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    m.name:SetText(name or "...")
    if color then m.name:SetTextColor(color.r, color.g, color.b) else m.name:SetTextColor(1, 1, 1) end
end

local function ShowReagents()
    if not panel then return end
    ShowMakes()
    local strip = panel.reagents
    local reagents, whole = {}, true
    if selected then reagents, whole = ns.Recipes:Reagents(selected) end
    strip:SetShown(#reagents > 0)
    -- (too many for one line, as 7 reagents: they go on under the first, after the label)
    -- (the item made and the reagents start at the same x: after the wider of their labels)
    local start = math.max(strip.label:GetStringWidth(), panel.makes.label:GetStringWidth()) + 10
    panel.makes.icon:ClearAllPoints()
    panel.makes.icon:SetPoint("LEFT", panel.makes, "LEFT", start, 0)
    local width = (panel.right:GetWidth() or 0) - 8
    if width < 100 then width = 400 end
    local x, line = start, 0
    for i, r in ipairs(reagents) do
        local slot = ReagentSlot(strip, i)
        slot.itemID = r.itemID
        slot.icon:SetTexture(ItemIcon(r.itemID))
        -- (more in the bank: "+6" in gray after it; its tooltip says so)
        local have, bank = ns.Recipes:HaveOf(r), ns.Recipes:InBankOf(r)
        slot.bank = bank
        slot.count:SetText(have .. "/" .. r.need .. (bank > 0 and (" |cff808080+" .. bank .. "|r") or ""))
        slot.count:SetTextColor(HaveColor(have, r.need))
        slot:SetWidth(REAGENT_ICON + 3 + slot.count:GetStringWidth())
        if x > start and x + slot:GetWidth() > width then x, line = start, line + 1 end
        slot:ClearAllPoints()
        slot:SetPoint("LEFT", strip, "TOPLEFT", x, -REAGENT_LINE * line - REAGENT_ICON / 2 - 2)
        slot:Show()
        x = x + slot:GetWidth() + 12
    end
    for i = #reagents + 1, #(strip.slots or {}) do strip.slots[i]:Hide() end
    strip:SetHeight(REAGENT_LINE * (line + 1) - 2)
    strip.shownFor = selected
    Layout()
    -- (the recipe not given by the game yet: look again in a moment; at most 10 times for one
    -- recipe)
    if strip.triesFor ~= selected then strip.triesFor, strip.tries = selected, 0 end
    if selected and not whole and not strip.retry and strip.tries < 10 then
        strip.retry, strip.tries = true, strip.tries + 1
        C_Timer.After(1, function()
            strip.retry = false
            -- (another recipe picked meanwhile: looked at too, it couldn't ask for its own)
            if panel and panel:IsShown() then ShowReagents() end
        end)
    end
end

-- Fill ------------------------------------------------------------------------------------------

local FillLive -- (below)

Fill = function()
    if not panel or not panel:IsShown() then return end
    local K, R = Kit(), ns.Recipes
    local p = panel

    -- The list (only here: the live refresh every second leaves it alone): the professions, the
    -- recipes found in all of them, or one profession's ("Who has it?" first).
    local text = p.search:GetText() or ""
    local empty = strtrim(text) == ""
    local list
    if p.linked then
        list = {}
        for _, id in ipairs(p.linked) do list[#list + 1] = R:Get(id) end
    elseif browse then
        list = { { kind = "who", prof = browse, name = L["Who has it?"], icon = R.PROFESSION_ICONS[browse] } }
        for _, entry in ipairs(R:Search(text, 2000, browse)) do list[#list + 1] = entry end
    elseif empty then
        list = {}
        local skills = R:IsReady() and R:MySkills() or {}
        for _, prof in ipairs(R:IsReady() and R:ProfessionList() or {}) do
            local mine = skills[prof.prof]
            list[#list + 1] = { kind = "prof", prof = prof.prof, name = prof.name, icon = prof.icon,
                skill = mine and SkillText({ rank = mine[1], max = mine[2] }) or nil }
        end
        p.profCount = #list
    else
        list = R:Search(text, SUGGEST_MAX)
    end
    -- The same list as shown: its rows redrawn in place (the recipe picked lit). Set again, the
    -- rows were rebuilt, and a click whose press and release fell either side of it was lost:
    -- right after a login the recipe data calls Fill often, and no profession would open.
    local same = p.shownList and #p.shownList == #list and p.suggestions.ForEachFrame
    if same then
        for i, e in ipairs(list) do
            local o = p.shownList[i]
            if o ~= e and (o.kind ~= e.kind or o.prof ~= e.prof or o.id ~= e.id) then same = false break end
            if e.kind == "prof" then o.skill = e.skill end -- (gone up since)
        end
    end
    if same then
        p.suggestions:ForEachFrame(function(row, data) InitSuggestion(row, data) end)
    else
        p.shownList = list
        K.SetListData(p.suggestions, list)
    end
    -- Back at the top when what's listed changed (another profession, back to the list...).
    local shownKey = tostring(browse) .. (empty and "" or "#") .. (p.linked and "linked" or "")
    if p.listKey ~= shownKey then
        p.listKey = shownKey
        if p.suggestions.ScrollToBegin then
            p.suggestions:ScrollToBegin(ScrollBoxConstants and ScrollBoxConstants.NoScrollInterpolation)
        end
    end
    if not R:IsReady() then
        p.hint:SetText(L["The recipe list is being built: a few seconds after login."])
    elseif #list == 0 and not empty then
        p.hint:SetText(L["No recipe by that name."])
    else
        p.hint:SetText("") -- (a profession with nothing found: its "Who has it?" line only)
    end
    -- Above the box: where I am.
    local name = browse and (R:ProfessionName(browse) or "?")
    p.back:SetShown(browse ~= nil)
    p.where:ClearAllPoints()
    if browse then
        p.where:SetPoint("LEFT", p.back, "RIGHT", 8, 0)
        p.where:SetText("|cffffd100" .. name .. "|r")
        p.placeholder:SetText(format(L["Filter %s"], name:lower()))
    else
        p.where:SetPoint("LEFT", p.back, "LEFT", 2, 0)
        p.where:SetText(empty and L["Choose a profession"] or L["Results in every profession"])
        p.placeholder:SetText(L["Search every recipe, or shift-click an item"])
    end

    ShowReagents() -- (the bags may have changed while the page was closed)
    FillLive()
end

-- What changes by itself: the recipe picked, the question, its answers, the options.
FillLive = function()
    if not panel or not panel:IsShown() then return end
    local R = ns.Recipes
    local p = panel

    -- The recipe picked.
    local entry = selected and R:Get(selected)
    -- A profession picked and no recipe: who has it, and their skill.
    if browse and not entry then
        p.chosen:Show()
        p.home:Hide()
        p.answers:Show()
        p.chosenIcon:SetTexture(R.PROFESSION_ICONS[browse])
        p.chosenName:SetText(R:ProfessionName(browse) or "")
        p.chosenProf:SetText(L["Who has it in your guild and the allied guilds, and their skill"])
        -- (two lines: the name at the top, as a recipe's with its other name; a recipe without
        -- one left it centered, over this line)
        p.chosenName:ClearAllPoints()
        p.chosenName:SetPoint("TOPLEFT", p.chosenIcon, "TOPRIGHT", 8, -1)
        p.chosenName:SetPoint("RIGHT", -2, 0)
        p.reagents:Hide()
        p.reagents.shownFor = nil
        p.makes:Hide()
        p.ask:Show()
        Layout()
        local q = R:GetProfQuestion()
        local asked = q and q.p == browse and q or nil
        p.ask:SetEnabled(R:IsReady() and R:ProfAskWait() <= 0)
        local live = {}
        if asked then
            live = LiveAnswers(asked)
            for _, a in ipairs(live) do a.isProf = true end
        elseif p.ownAnswer and p.ownAnswer.prof == browse then
            live[1] = p.ownAnswer.answer
        end
        ShowAnswers(live, "p", browse, asked, PROF_TEXTS)
        p.share:SetChecked(R:IsSharing())
        p.help:SetChecked(R:IsHelping())
        p.help:SetEnabled(R:IsSharing())
        return
    end
    p.chosen:SetShown(entry ~= nil)
    p.home:SetShown(entry == nil)
    p.answers:SetShown(entry ~= nil)
    p.ask:SetShown(entry ~= nil)
    if entry then
        p.chosenIcon:SetTexture(RecipeIcon(entry.id))
        p.chosenName:SetText(entry.name)
        -- Under it: its name in the other language (Options), else nothing (the profession is
        -- known from the left: the one open, or the recipe's own line).
        local other = R:OtherName(entry.id)
        p.chosenProf:SetText(other and ("|cff808080" .. other .. "|r") or "")
        p.chosenName:ClearAllPoints()
        if other then
            p.chosenName:SetPoint("TOPLEFT", p.chosenIcon, "TOPRIGHT", 8, -1)
        else
            p.chosenName:SetPoint("LEFT", p.chosenIcon, "RIGHT", 8, 0)
        end
        p.chosenName:SetPoint("RIGHT", -2, 0)
    end
    if p.reagents.shownFor ~= selected then ShowReagents() end

    -- The question and its answers, when it's about the recipe picked.
    p.ask:SetEnabled(entry ~= nil and R:IsReady() and R:AskWait() <= 0)
    if entry then
        local q = R:GetQuestion()
        local asked = q and q.r == entry.id and q or nil
        ShowAnswers(asked and LiveAnswers(asked) or {}, "r", entry.id, asked, RECIPE_TEXTS)
    else
        SetAnswers({})
        p.status:SetText("")
        ShowRecent()
    end

    -- Options.
    p.share:SetChecked(R:IsSharing())
    p.help:SetChecked(R:IsHelping())
    p.help:SetEnabled(R:IsSharing())
end

-- Page ------------------------------------------------------------------------------------------

function ns.BuildProfessionsPanel()
    local K = Kit()
    local p = K.NewPanel()
    panel = p
    K.NewPageTitle(p, L["Professions"], { L["Professions"],
        L["Find who can make a recipe in your guild and the allied guilds."],
        L["Pick a recipe, then Search: every La Taverne whose character, or one of its alts, knows it answers by itself, in the background. Nothing is written in chat. The last answers for each recipe, to anyone's search, are kept a week, until you search again."],
        L["Your recipes are shared the same way: untick Share my recipes to stop answering."] })

    -- Left: where I am ("< Professions" and the profession picked), the box, the list.
    p.back = K.NewButton(p, "< " .. L["Professions"], 110, 20)
    p.back:SetPoint("TOPLEFT", 10, -44)
    p.back:SetScript("OnClick", function() p:OpenProfession(nil) end)
    p.where = K.NewLabel(p, "", "GameFontNormal")
    p.where:SetJustifyH("LEFT")
    p.search = K.NewInput(p, 296, 60)
    p.search:SetPoint("TOPLEFT", 14, -70)
    p.placeholder = K.SetPlaceholder(p.search, L["Search every recipe, or shift-click an item"])
    -- Escape: the text first; then, in a profession, back to the list; then the box lets go.
    local function ClearSearch()
        p.search:SetText("")
        p.linked = nil
        Fill()
    end
    -- An x in the box, while it holds text: clears it (as Escape).
    p.clear = CreateFrame("Button", nil, p.search)
    p.clear:SetSize(14, 14)
    p.clear:SetPoint("RIGHT", -4, 0)
    p.clear.icon = p.clear:CreateTexture(nil, "ARTWORK")
    p.clear.icon:SetAllPoints()
    p.clear.icon:SetTexture("Interface\\FriendsFrame\\ClearBroadcastIcon")
    p.clear.icon:SetAlpha(0.6)
    p.clear:SetScript("OnEnter", function(self) self.icon:SetAlpha(1) end)
    p.clear:SetScript("OnLeave", function(self) self.icon:SetAlpha(0.6) end)
    p.clear:SetScript("OnClick", ClearSearch)
    p.clear:Hide()
    p.search:SetTextInsets(0, 18, 0, 0)
    p.search:SetScript("OnEscapePressed", function(self)
        if (self:GetText() or "") ~= "" then
            ClearSearch()
        elseif browse then
            p:OpenProfession(nil)
        else
            self:ClearFocus()
        end
    end)
    -- A profession picked (nil: back to the list): the text and the recipe picked cleared, and
    -- who has it asked at once (when a question may go: else its Search button).
    -- Not asked when its answers are fresh (heard in the last FRESH_FOR: they show, Search is
    -- there): every La Taverne with the profession answers each question. Within the 5 s between
    -- two questions: asked once they're up, if it's still the one open.
    local function AskOpened(prof)
        local R = ns.Recipes
        if not prof or not R:IsReady() then return end
        local past = R:Cached("p", prof)
        if past and #past.list > 0 and GetServerTime() - past.t < FRESH_FOR then return end
        local wait = R:ProfAskWait()
        if wait > 0 then
            C_Timer.After(wait + 0.05, function()
                local q = R:GetProfQuestion()
                if p:IsShown() and browse == prof and not selected and not (q and q.p == prof) then
                    R:AskProfession(prof)
                    Fill()
                end
            end)
            return
        end
        R:AskProfession(prof)
    end
    -- My own characters with a profession, shown while no question about it is on (fresh answers,
    -- or the 5 s between two questions): built once, so the list isn't set again every second.
    local function OwnAnswer(prof)
        if not prof or not ns.Recipes:IsReady() then return nil end
        local chars = {}
        for _, w in ipairs(ns.Recipes:WhoHas(prof)) do
            chars[#chars + 1] = { name = w.name, alt = w.alt or false, rank = w.rank, max = w.max }
        end
        if #chars == 0 then return nil end
        return { prof = prof, answer = { from = ns.FullName("player"), chars = chars,
            help = ns.Recipes:IsHelping(), after = 0, mine = true, isProf = true } }
    end
    function p:OpenProfession(prof)
        browse = prof
        selected = nil
        self.linked = nil
        self.search:SetText("")
        self.ownAnswer = OwnAnswer(prof)
        AskOpened(prof)
        Fill()
    end
    -- One of my last searches: the recipe in its profession, with its kept answers. Nothing is
    -- asked, not even who has the profession.
    function p:OpenRecipe(id)
        local entry = ns.Recipes:Get(id)
        if not entry then return end
        browse, selected = entry.prof, id
        self.linked = nil
        self.search:SetText("")
        self.ownAnswer = OwnAnswer(entry.prof)
        Fill()
        local box = self.suggestions
        if box.ScrollToElementDataByPredicate and ScrollBoxConstants then
            box:ScrollToElementDataByPredicate(function(e) return e.id == id end,
                ScrollBoxConstants.AlignCenter, nil, ScrollBoxConstants.NoScrollInterpolation)
        end
    end
    p.search:SetScript("OnTextChanged", function(self, user)
        -- A link the game put in the box itself: kept as its plain name (a link can't be edited
        -- letter by letter).
        local text = self:GetText() or ""
        p.clear:SetShown(text ~= "")
        if text:find("|H", 1, true) then
            local plain = text:gsub("|H.-|h(.-)|h", "%1"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
            self:SetText(plain)
            self:SetCursorPosition(#plain)
            return
        end
        if user then
            p.linked = nil
            Fill()
        end
    end)
    p.search:HookScript("OnEditFocusGained", HookLinks)

    -- (rows: a profession's taller, a recipe's with its other name on two lines)
    p.suggestions = K.NewScrollList(p, function(e)
        if e.kind == "prof" then
            -- (shared out over the box's height, never so tall a scroll bar shows)
            local h = p.suggestions and p.suggestions:GetHeight() or 0
            return math.max(PROF_H, math.floor(h / math.max(1, p.profCount or 12)))
        end
        if e.id and ns.Recipes:OtherName(e.id) then return TWO_LINES_H end
        return SUGGEST_H
    end, InitSuggestion)
    -- (down to the same bottom as the right side, above the checkboxes)
    p.suggestions:SetPoint("TOPLEFT", 8, -100)
    p.suggestions:SetPoint("BOTTOMLEFT", 8, 40)
    p.suggestions:SetWidth(304)
    p.hint = K.NewLabel(p, "", "GameFontDisable")
    p.hint:SetPoint("TOPLEFT", p.suggestions, "TOPLEFT", 6, -6)
    p.hint:SetWidth(290)
    p.hint:SetJustifyH("LEFT")

    -- Right: the recipe picked, Search, the answers.
    local right = CreateFrame("Frame", nil, p)
    right:SetPoint("TOPLEFT", 336, -40)
    right:SetPoint("BOTTOMRIGHT", -4, 40)

    -- Nothing picked: my last searches, then what to do (alone when there's none yet).
    p.home = CreateFrame("Frame", nil, right)
    p.home:SetAllPoints()
    p.home.rows = {}
    p.home.header = K.NewSectionHeader(p.home, L["Your last searches"])
    p.home.header:SetPoint("TOPLEFT", 4, -2)
    p.pick = K.NewLabel(p.home, L["Pick a profession, or type to search every recipe."], "GameFontDisable")
    p.pick:SetPoint("TOPLEFT", 4, -12)
    p.pick:SetPoint("RIGHT", -4, 0)
    p.pick:SetJustifyH("LEFT")

    -- Top to bottom (Layout): the recipe (its name the whole width), the item it makes, its
    -- reagents, Search with what it found beside it, the answers.
    p.chosen = CreateFrame("Frame", nil, right)
    p.chosen:SetPoint("TOPLEFT", 0, 0)
    p.chosen:SetPoint("RIGHT", -4, 0)
    p.chosen:SetHeight(44)
    -- The recipe's tooltip: over its icon only.
    local iconFrame = CreateFrame("Frame", nil, p.chosen)
    iconFrame:SetSize(36, 36)
    iconFrame:SetPoint("LEFT", 4, 0)
    iconFrame:EnableMouse(true)
    iconFrame:SetScript("OnEnter", function(self)
        -- (the recipe's own tooltip, as in the list: the item it makes has its own line below)
        local entry = selected and ns.Recipes:Get(selected)
        if entry then RecipeTooltip(self, entry, true) end
    end)
    iconFrame:SetScript("OnLeave", HideRecipeTooltip)
    p.chosenIcon = iconFrame:CreateTexture(nil, "ARTWORK")
    p.chosenIcon:SetAllPoints()
    p.chosenName = K.NewLabel(p.chosen, "", "GameFontNormalLarge")
    p.chosenName:SetPoint("TOPLEFT", p.chosenIcon, "TOPRIGHT", 8, -1)
    p.chosenName:SetPoint("RIGHT", -2, 0)
    p.chosenName:SetJustifyH("LEFT")
    p.chosenName:SetWordWrap(false)
    p.chosenProf = K.NewLabel(p.chosen, "", "GameFontHighlightSmall")
    p.chosenProf:SetPoint("BOTTOMLEFT", p.chosenIcon, "BOTTOMRIGHT", 8, 2)
    p.chosenProf:SetPoint("RIGHT", -2, 0)
    p.chosenProf:SetJustifyH("LEFT")
    p.chosenProf:SetWordWrap(false)

    -- The item it makes (none for an enchant): its icon and name in its quality's color. Hover:
    -- its tooltip; shift-click: its link in chat.
    p.makes = CreateFrame("Button", nil, right)
    p.makes:SetHeight(REAGENT_ICON)
    p.makes:SetPoint("RIGHT", -4, 0)
    p.makes.label = K.NewLabel(p.makes, L["Makes:"], "GameFontDisableSmall")
    p.makes.label:SetPoint("LEFT", 0, 0)
    p.makes.icon = p.makes:CreateTexture(nil, "ARTWORK")
    p.makes.icon:SetSize(REAGENT_ICON, REAGENT_ICON)
    p.makes.icon:SetPoint("LEFT", p.makes.label, "RIGHT", 8, 0)
    p.makes.name = K.NewLabel(p.makes, "", "GameFontHighlight")
    p.makes.name:SetPoint("LEFT", p.makes.icon, "RIGHT", 6, 0)
    p.makes.name:SetPoint("RIGHT", 0, 0)
    p.makes.name:SetJustifyH("LEFT")
    p.makes.name:SetWordWrap(false)
    p.makes:RegisterForClicks("LeftButtonUp")
    p.makes:SetScript("OnEnter", function(self)
        if not self.itemID then return end
        GameTooltip:SetOwner(self.icon, "ANCHOR_RIGHT")
        if not pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID) then
            GameTooltip:SetText(ItemName(self.itemID) or "...")
        end
        GameTooltip:Show()
    end)
    p.makes:SetScript("OnLeave", GameTooltip_Hide)
    p.makes:SetScript("OnClick", function(self)
        if IsShiftKeyDown() and self.itemID then LinkReagent(self.itemID) end
    end)
    p.makes:Hide()

    p.ask = K.NewButton(right, L["Search"], 140, 24)
    -- (a profession picked and no recipe: who has the profession)
    -- Grayed out: why (the 5 s between two searches, or the recipe list still being built).
    p.ask:SetMotionScriptsWhileDisabled(true)
    p.ask:SetScript("OnEnter", function(self)
        local R = ns.Recipes
        local prof = browse and not selected
        local lines = { L["Search"], prof
            and L["Searches your guild and the allied guilds in the background: nothing is written in chat. Those who have the profession answer within a few seconds, with their skill."]
            or L["Searches your guild and the allied guilds in the background: nothing is written in chat. Those whose characters know the recipe answer within a few seconds."],
            L["One search every 5 seconds."] }
        if not self:IsEnabled() then
            local wait = prof and R:ProfAskWait() or R:AskWait()
            if not R:IsReady() then
                lines[#lines + 1] = "|cffff6060" .. L["The recipe list is being built: a few seconds after login."] .. "|r"
            elseif wait > 0 then
                lines[#lines + 1] = "|cffff6060" .. format(L["You just searched: again in %d s."], math.ceil(wait)) .. "|r"
            end
        end
        K.ShowTooltip(self, lines)
    end)
    p.ask:SetScript("OnLeave", function() GameTooltip:Hide() end)
    p.ask:SetScript("OnClick", function()
        if browse and not selected then
            local ok, sent = ns.Recipes:AskProfession(browse)
            if ok and not sent then ns.Print(L["Nothing was sent: no guild or alliance channel is ready yet."]) end
            Fill()
            return
        end
        if not selected then return end
        local ok, sent = ns.Recipes:Ask(selected)
        if ok and not sent then ns.Print(L["Nothing was sent: no guild or alliance channel is ready yet."]) end
        Fill()
    end)

    -- Its reagents, under it (below the Search button: never over it).
    p.reagents = CreateFrame("Frame", nil, right)
    p.reagents:SetPoint("RIGHT", -4, 0)
    p.reagents:SetHeight(REAGENT_ICON + 4)
    p.reagents.label = K.NewLabel(p.reagents, L["Reagents:"], "GameFontDisableSmall")
    p.reagents.label:SetPoint("LEFT", p.reagents, "TOPLEFT", 0, -REAGENT_ICON / 2 - 2)
    p.reagents:Hide()

    p.status = K.NewLabel(right, "", "GameFontHighlightSmall")
    p.status:SetPoint("LEFT", p.ask, "RIGHT", 10, 0)
    p.status:SetPoint("RIGHT", -4, 0)
    p.status:SetJustifyH("LEFT")

    p.answers = K.NewScrollList(right, function(e) return e.part and PART_H or ANSWER_H end, InitAnswer)
    p.answers:SetPoint("BOTTOMRIGHT", -20, 0)
    p.right = right

    -- Bottom: options.
    p.share = K.NewCheckbox(p, L["Share my recipes"], function(self)
        ns.Recipes:SetSharing(self:GetChecked())
        Fill()
    end)
    p.share:SetPoint("BOTTOMLEFT", 8, 4)
    K.WithTooltip(p.share, { L["Share my recipes"],
        L["When someone in your guild or an allied guild asks who can make a recipe, La Taverne answers for your characters that know it, your alts in the guild or an allied guild included."],
        L["Untick to stop answering."] })
    p.help = K.NewCheckbox(p, L["Available to help"], function(self)
        ns.Recipes:SetHelping(self:GetChecked())
        Fill()
    end)
    p.help:SetPoint("LEFT", p.share, "RIGHT", 220, 0)
    K.WithTooltip(p.help, { L["Available to help"],
        L["Your answers say you're happy to craft for others, and come first in their list."] })

    -- (The recipe list loaded, a question, an answer: the whole page, suggestions included.)
    ns.Recipes:OnChange(function() Fill() end)
    p.Refresh = Fill
    -- Live: "Searching...", the times, the Search button's 5 seconds.
    local wait = 0
    p:SetScript("OnUpdate", function(_, elapsed)
        wait = wait - elapsed
        if wait > 0 then return end
        wait = 1
        FillLive()
    end)
    -- The bags changed: the counts again (once for a burst of bag events). An item came from the
    -- server: its name and icon, in the strip and the recipe tooltip on screen.
    local events = CreateFrame("Frame", nil, p)
    -- (the bank: its counts known once it's opened, and when what's in it changes)
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "BAG_UPDATE", "GET_ITEM_INFO_RECEIVED", "BANKFRAME_OPENED",
        "PLAYERBANKSLOTS_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    local bagsPending = false
    events:SetScript("OnEvent", function(_, event, itemID)
        if not p:IsShown() then return end
        if event == "GET_ITEM_INFO_RECEIVED" then
            if not waitingItems[itemID] then return end
            waitingItems[itemID] = nil
            ShowReagents()
            local t = tipFor
            if t and GameTooltip:IsShown() and GameTooltip:GetOwner() == t.owner then RecipeTooltip(t.owner, t.entry, t.spellFirst) end
        elseif not bagsPending then
            bagsPending = true
            C_Timer.After(0.2, function()
                bagsPending = false
                if p:IsShown() then ShowReagents() end
            end)
        end
    end)
    -- Leaving the page forgets the question, and what was open in a profession: it opens on the
    -- professions and my last searches again. A search of every profession stays as it was.
    p:SetScript("OnHide", function()
        ns.Recipes:Forget()
        -- (a profession's filter text goes with it: kept, it came back as a search of every
        -- profession instead of the list)
        if browse then
            p.search:SetText("")
            p.linked = nil
        end
        if browse or (p.search:GetText() or "") == "" then selected = nil end
        browse = nil
        p.shownList = nil -- (set again on return: the row heights follow Options)
        p.shownAnswers = nil
    end)
    return p
end

-- Its side tab (UI.lua's window): who can make a recipe. An anvil, then a recipe book.
ns.RegisterTab({ key = "professions", label = "Professions", feature = "professions", order = 40,
    icon = { "Interface\\Icons\\Trade_BlackSmithing", "Interface\\Icons\\INV_Misc_Book_11",
        "Interface\\Icons\\INV_Hammer_20" },
    pages = { "professions" },
    build = { professions = ns.BuildProfessionsPanel },
})

-- Its line in the minimap button's menu: its page (its settings are there).
ns.RegisterMinimap({ feature = "professions", order = 40,
    menu = function(root, kit)
        root:CreateButton(L["Professions"], function() kit.OpenPage("professions") end)
        kit.Divider(root)
    end,
})

-- Its first-time tutorial steps (Tutorial.lua).
ns.RegisterTutorialStep({ feature = "professions", order = 40, id = "professions", section = "professions", title = L["Professions"],
    text = L["Pick a profession to see who has it, or search a recipe to find who can make it."],
    target = function(UI)
        local p = UI:Panel("professions")
        if p and p.search and p.search:IsVisible() then return p.search, "below" end
        return UI:SideTab("professions"), "left"
    end })
