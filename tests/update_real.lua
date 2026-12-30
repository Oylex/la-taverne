-- Writes tests/sim/real.lua, what the real game has, from what /taverne gameprobe wrote down:
--   luajit tests/update_real.lua "<game folder>/WTF/Account/<account>/SavedVariables/LaTaverne.lua"
-- Only names of the game's own functions, methods and parts go in it.
local here = (arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local env = {}
setfenv(assert(loadfile(arg[1])), env)()
local probe = assert(env.LaTaverneDB and env.LaTaverneDB.gameProbe, "no game probe in this file")
local api, widgets = probe.checks.api.data, probe.checks.widgets.data

-- Other addons' names: there or not depends on the player, not on the game.
local OTHERS = { LibStub = true, BugGrabber = true, OpenMapAPI = true, OpenMapDB = true, MapWiseAPI = true, LaTaverne = true }

local out = {}
local function Line(s) out[#out + 1] = s end
local function Keys(t)
    local list = {}
    for k in pairs(t) do list[#list + 1] = k end
    table.sort(list)
    return list
end
local function Words(indent, key, text)
    Line(indent .. key .. " = [[")
    local line = indent .. "   "
    for w in text:gmatch("%S+") do
        if #line + #w > 110 then Line(line) line = indent .. "   " end
        line = line .. " " .. w
    end
    Line(line .. " ]],")
end

Line("-- What the real game has, written by tests/update_real.lua from /taverne gameprobe: don't edit.")
Line("return {")
Line(("    build = %q,"):format(probe.build))
local absent = {}
for _, k in ipairs(Keys(api)) do if api[k] == "nil" and not OTHERS[k] then absent[#absent + 1] = k end end
Line("    -- Names .luacheckrc knows that this game doesn't have.")
Words("    ", "absent", table.concat(absent, " "))
Line("    -- What each of the game's tables has.")
Line("    tables = {")
for _, k in ipairs(Keys(api)) do
    local names = type(api[k]) == "string" and api[k]:match("^table: (.*)$")
    if names and k:match("^C_") then Words("        ", k, names) end
end
Line("    },")
Line("    -- The methods of each kind of frame.")
Line("    methods = {")
for _, k in ipairs(Keys(widgets)) do
    if type(widgets[k]) == "string" and k:match("^%a+$") and widgets[k]:find(" ", 1, true) and not widgets[k]:find("can't", 1, true) then
        Words("        ", k, widgets[k])
    end
end
Line("    },")
Line("    -- The parts and methods each template adds.")
Line("    templates = {")
for _, k in ipairs(Keys(widgets)) do
    local name = k:match("^template (.+)$")
    if name and type(widgets[k]) == "table" then
        local parts = {}
        for _, p in ipairs(Keys(widgets[k])) do
            local t = widgets[k][p]
            if t ~= "number" and t ~= "boolean" and t ~= "string" then parts[#parts + 1] = p end
        end
        Words("        ", name, table.concat(parts, " "))
    end
end
Line("    },")
Line("}")
local f = assert(io.open(here .. "/sim/real.lua", "wb"))
f:write(table.concat(out, "\n"), "\n")
f:close()
print("tests/sim/real.lua: " .. #out .. " lines, from " .. probe.build)
