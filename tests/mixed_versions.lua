-- This version against real older ones, in the tests' fake game: groups, sign-ups, availability,
-- calls and chat both ways, one relay per guild, and the old version's saved data opened by this one.
-- For any change to a message between players, and before every release. From the repo root, <dir>
-- being a folder outside it, with each old version in v<version>/:
--   for v in 1.8.0 1.9.0; do mkdir -p <dir>/v$v; git archive v$v LaTaverne .luacheckrc | tar x -C <dir>/v$v; done
--   luajit tests/mixed_versions.lua <dir>                 those two
--   luajit tests/mixed_versions.lua <dir> 1.9.0           only the ones named
-- (No v1.8.0 in your clone: git fetch --tags.) Exit code 1 when something fails.
local here = (arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
package.path = here .. "/sim/?.lua;" .. package.path
local Game = require("game")

local NEW = here .. "/../LaTaverne"
local INFO = "LT:g:Alpha:AL\nLT:g:Beta:BE\nLT:k:secret12"

local dir, versions = arg[1], { select(2, unpack(arg)) }
if #versions == 0 then versions = { "1.8.0", "1.9.0" } end
if not dir then
    io.stderr:write("usage: luajit tests/mixed_versions.lua <folder of the old versions> [version ...] (see the top of this file)\n")
    os.exit(2)
end
for _, v in ipairs(versions) do
    local toc = io.open(dir .. "/v" .. v .. "/LaTaverne/LaTaverne.toc")
    if not toc then
        io.stderr:write("no " .. dir .. "/v" .. v .. "/LaTaverne: see the top of this file\n")
        os.exit(2)
    end
    toc:close()
end

local passed, failed = 0, 0
local function Ok(what, good)
    if good then passed = passed + 1 else failed = failed + 1 end
    print((good and "ok    " or "FAIL  ") .. what)
end

-- What a does, seen by b (one of them is the old version: a few functions changed name since).
local function Calls(g)
    return g.ns.Calls.All and g.ns.Calls:All() or g.ns.Calls:InZone(g.ns.MyZone())
end
local function Exchange(net, a, b, what, allies)
    local A, B = a.ns, b.ns
    a:Call(function()
        A.Groups:Create("QUEST", { [A.NameKey(a.name)] = "TANK" }, nil, "note", nil, { size = 5 })
    end)
    net:Run(20)
    local l = B.Groups:GetListings()[1]
    Ok(what .. ": group seen", l and l.leader == a.name)
    if l then
        b:Call(function()
            B.Groups:SetMyRole("DAMAGER", true)
            B.Groups:Apply(l.id, "hi")
        end)
        net:Run(20)
        local mine, key = A.Groups:GetMine(), B.NameKey(b.name)
        Ok(what .. ": sign-up arrives", mine and mine.pending[key] and mine.pending[key].status == "request")
        a:Call(function() A.Groups:Accept(key, "DAMAGER") end)
        net:Run(20)
    end
    a:Call(function() A.Groups:Delist() end)
    net:Run(20)
    Ok(what .. ": group removed", #B.Groups:GetListings() == 0)

    a:Call(function()
        local s = A.Players:Settings()
        A.Groups:SetMyRole("DAMAGER", true)
        s.dungeons, s.zones, s.duration = { QUEST = true }, { [A.MyZone()] = true }, 0
        local started, why = A.Players:Start()
        if not started then print("      not available: " .. tostring(why)) end
    end)
    net:Run(20)
    Ok(what .. ": available seen", #B.Players:GetAvailable() == 1)
    a:Call(function() A.Players:Stop() end)
    net:Run(20)
    Ok(what .. ": available gone", #B.Players:GetAvailable() == 0)

    a:Call(function() A.Calls:Start("HELP") end)
    net:Run(20)
    Ok(what .. ": call seen", #Calls(b) == 1)
    a:Call(function() A.Calls:Stop("x") end)
    net:Run(40)
    Ok(what .. ": call gone", #Calls(b) == 0)

    local before = #B.db.allyLog
    a:Call(function() a.env.SendChatMessage("hello " .. what, "GUILD") end)
    net:Run(15)
    if allies then Ok(what .. ": guild chat line once at the ally's", #B.db.allyLog - before == 1) end
end

for _, v in ipairs(versions) do
    for _, sameGuild in ipairs({ false, true }) do
        print("== this version with " .. v .. (sameGuild and ", same guild" or ", allied guild"))
        local net = Game.Net(1)
        local new = Game.New(net, { name = "Ann Tester", guild = "Alpha", info = INFO, addonDir = NEW, version = "2.0.0" })
        local old = Game.New(net, { name = "Bob Tester", guild = sameGuild and "Alpha" or "Beta", info = INFO,
            addonDir = dir .. "/v" .. v .. "/LaTaverne", version = v })
        new:Login()
        old:Login()
        net:Run(90)
        Exchange(net, new, old, "this version posts", not sameGuild)
        Exchange(net, old, new, v .. " posts", not sameGuild)

        -- One relay per guild and job.
        net:Run(300)
        for _, job in ipairs({ "chat", "map" }) do
            local holders = 0
            for _, g in ipairs({ new, old }) do
                if g.ns.Relay:IsHolding(job) then holders = holders + 1 end
            end
            Ok("relays for the " .. job .. ": " .. holders, holders == (sameGuild and 1 or 2))
        end
        for _, g in ipairs({ new, old }) do
            Ok("no Lua error for " .. g.name, #g.errors == 0)
            for i = 1, math.min(3, #g.errors) do print("      " .. g.errors[i]) end
        end

        -- The player on the old version updates: their saved data, every page opened.
        local net2 = Game.Net(2)
        local updated = Game.New(net2, { name = "Bob Tester", guild = "Beta", info = INFO, addonDir = NEW, db = old.env.LaTaverneDB })
        updated:Login()
        net2:Run(30)
        updated:Slash("")
        for _, tab in ipairs(updated.ns.tabs) do
            for _, page in ipairs(tab.pages or {}) do
                updated:Call(function() updated.ns.UI:ShowPage(page) end)
            end
        end
        net2:Run(20)
        Ok("saved data of " .. v .. " opens in this version", #updated.errors == 0)
        if updated.errors[1] then print("      " .. updated.errors[1]) end
    end
end

print(string.format("\n%d ok, %d failed", passed, failed))
os.exit(failed > 0 and 1 or 0)
