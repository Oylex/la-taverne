-- Checks on the files themselves, no game needed: the French translation is complete, the .toc
-- lists every file, the two README pages say the same. Names start with "files:".
local S = {}

local function Read(path)
    local f = io.open(path, "rb")
    if not f then return nil end
    local text = f:read("*a"):gsub("\r\n", "\n")
    f:close()
    return text
end

local function TocFiles(dir)
    local files = {}
    for line in Read(dir .. "/LaTaverne.toc"):gmatch("[^\n]+") do
        local path = line:match("^([%w_\\%-]+%.lua)%s*$")
        if path then files[#files + 1] = (path:gsub("\\", "/")) end
    end
    return files
end

-- The French texts: Locale.lua loaded as a French client does. Every write is kept, to see doubles.
local function French(dir)
    local env = setmetatable({ GetLocale = function() return "frFR" end }, { __index = _G })
    local ns = { PerfMark = function() end }
    setfenv(assert(loadfile(dir .. "/Locale.lua")), env)("LaTaverne", ns)
    return ns.L
end

-- The %s, %d... of a text, sorted ("%2$s" counts as "%s"; "%%" is a percent sign).
local function Formats(text)
    local list = {}
    for spec in text:gsub("%%%%", ""):gsub("%%%d+%$", "%%"):gmatch("%%[%-%+#0]*%d*%.?%d*[a-zA-Z]") do list[#list + 1] = spec end
    table.sort(list)
    return table.concat(list, " ")
end

S[#S + 1] = { name = "files: every text has its French, with the same %s and %d", once = true,
    run = function(_, opts)
        local f, fr = {}, French(opts.addonDir)
        local seen = {}
        for _, file in ipairs(TocFiles(opts.addonDir)) do
            if file ~= "Locale.lua" and not file:match("^Libs/") then
                local n = 0
                for line in (Read(opts.addonDir .. "/" .. file) .. "\n"):gmatch("(.-)\n") do
                    n = n + 1
                    if not line:match("^%s*%-%-") then
                        -- (Note("Demo: ..."): demo mode's made-up notes, looked up in L by Note)
                        local text = line:gsub('\\"', "\1"):gsub('%f[%w_]Note%(("Demo: [^"]*")%)', "L[%1]")
                        for literal in text:gmatch('%f[%w_]L%[("[^"]*")%]') do
                            local key = loadstring("return " .. literal:gsub("\1", '\\"'))()
                            if not seen[key] then
                                seen[key] = true
                                if rawget(fr, key) == nil then f[#f + 1] = file .. ":" .. n .. ": no French for " .. literal end
                            end
                        end
                    end
                end
            end
        end
        for key, text in pairs(fr) do
            if type(text) == "string" and Formats(key) ~= Formats(text) then
                f[#f + 1] = "Locale.lua: \"" .. key .. "\" has " .. Formats(key) .. ", its French " .. Formats(text)
            end
        end
        -- A guild chat line: the game takes 255 bytes at most.
        for key, text in pairs(fr) do
            if type(text) == "string" and key:find("^To find a recruiter:") and #text > 255 then f[#f + 1] = "too long for the chat: " .. text end
        end
        table.sort(f)
        return f
    end }

S[#S + 1] = { name = "files: the game probe knows every game name of .luacheckrc", once = true,
    run = function(_, opts)
        local f, conf, have = {}, {}, {}
        setfenv(assert(loadfile(opts.addonDir .. "/../.luacheckrc")), conf)()
        for name in Read(opts.addonDir .. "/GameProbe.lua"):match("NAMES = %[%[(.-)%]%]"):gmatch("%S+") do have[name] = true end
        for _, name in ipairs(conf.read_globals) do
            if not have[name] then f[#f + 1] = "GameProbe.lua: " .. name .. " isn't in NAMES (then raise VERSIONS.api)" end
        end
        return f
    end }

-- A key written twice: the second silently wins.
S[#S + 1] = { name = "files: no text translated twice differently", once = true,
    run = function(_, opts)
        local f, first = {}, {}
        local n = 0
        for line in (Read(opts.addonDir .. "/Locale.lua") .. "\n"):gmatch("(.-)\n") do
            n = n + 1
            local key, text = line:match('^%s+L%[(".-")%] = (".*")%s*$')
            if line:match('^if GetLocale%(%) ~=') then break end
            if key then
                if first[key] and first[key].text ~= text then
                    f[#f + 1] = "Locale.lua:" .. n .. ": " .. key .. " is also on line " .. first[key].line .. ", with another text"
                end
                first[key] = first[key] or { text = text, line = n }
            end
        end
        return f
    end }

S[#S + 1] = { name = "files: README.md and CURSEFORGE.md say the same", once = true,
    run = function(_, opts)
        local f = {}
        local root = opts.addonDir .. "/../"
        -- What may differ: how things are centered, the video (a linked picture, or a player) and its
        -- captions.
        local function Lines(name)
            local out = {}
            for line in (Read(root .. name) .. "\n"):gmatch("(.-)\n") do
                line = line:gsub(' align="center"', ""):gsub(' style="text%-align: ?center;?"', "")
                if not line:lower():match("youtu") and not line:match("How to install and use La Taverne, in French") then out[#out + 1] = line end
            end
            return out
        end
        local a, b = Lines("README.md"), Lines("CURSEFORGE.md")
        local inB, inA = {}, {}
        for _, l in ipairs(a) do inA[l] = true end
        for _, l in ipairs(b) do inB[l] = true end
        for _, l in ipairs(a) do if not inB[l] then f[#f + 1] = "only in README.md: " .. l:sub(1, 120) end end
        for _, l in ipairs(b) do if not inA[l] then f[#f + 1] = "only in CURSEFORGE.md: " .. l:sub(1, 120) end end
        return f
    end }

return S
