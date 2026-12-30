# Tests

`luajit tests/run.lua` runs them all: the relay simulator (below), scheduled groups, the clock, the
whole addon in a fake game, and checks on the files. GitHub runs them on every push and pull request.

# Relay simulator

The guild relay (`LaTaverne/Relay.lua`, explained in `GUILD-RELAY.md`) elects one player per guild
and job (chat, map) to pass things on to the allied guilds. Getting that wrong rarely shows on one
PC: it takes several players logging in, fighting, entering dungeons and leaving. The simulator
plays that out of the game, in a few seconds.

```
luajit tests/run.lua                         every scenario, seeds 1 to 3 (a few seconds)
luajit tests/run.lua --seeds 20              more seeds, for a change to the election
luajit tests/run.lua --seed 1 --part 2/4       a quarter of the scenarios: run the four at the same time
luajit tests/run.lua --only "busy" -v        one scenario, with its figures
luajit tests/run.lua --seed 7 --only "busy" --trace   every relay event, to see why
```

It needs Lua 5.1 or LuaJIT, the game's Lua: LuaJIT from your package manager (`winget install
DEVCOM.LuaJIT`, `apt install luajit`, `brew install luajit`). The exit code is 1 when a scenario
fails.

## How it works

- `sim/world.lua`: a simulated clock and timers, the guild channel and the alliance channel (with
  latency, and losses when a scenario asks for them), and the players. Each player loads the real
  `Relay.lua` and its jobs (`RelayChat.lua`, `RelayMap.lua`), in its own environment: the game's API and the other La Taverne modules are small
  fakes. A fake that's missing (the relay now calls something new) stops the run with
  `simulator: ... has no fake`: add it there.
- `sim/scenarios.lua`: what happens (logins, logouts, disconnects, fights, dungeons), and what must
  hold, checked every simulated second for each guild and job:
  - **two holders**: how long two players held the job at once (they missed each other's claims);
  - **no holder**: how long nobody held it while someone could;
  - **split**: how long the guild's players didn't all name the same holder;
  - **unseen by allies**: how long the allied guilds didn't see that holder;
  - **changes**: how many times the job changed hands.
- `run.lua`: runs them and prints `ok`, `FAIL` (a limit passed: the figures follow) or `KNOWN`.

The same seed always plays the same way: a failure seen once can be traced (`--seed N --trace`)
until it's understood.

## Scheduled groups

`sim/schedule.lua` plays scheduled groups (`LaTaverne/Schedule.lua`) the same way, the players
loading `Schedule.lua` instead of the relay, their saved data kept across logins: a group posted
while someone is offline, a cancel or a new time they missed, sign-ups while the leader is away,
a player sending a made-up version, lost messages; weekly groups moving on to their next date
(and dropped when nobody moves them on), "not this week", a full group filling its backups, the
co-leader taking sign-ups, leader and co-leader changing it at once, and what each player is told
of the changes (as they come, or at once after login). Each must end with every player online holding
the leader's version (confirmed, unless the scenario says otherwise), and logins must stay quiet
(no answer when nothing is missing, a few when something is). Their names start with `sched:`
(`--only sched`). Needed for any change to `Schedule.lua`; `--seeds 20` for a change to how
copies are answered or trusted.

## Clock

`sim/clock.lua` loads `LaTaverne/Clock.lua` alone, with a fake game clock, calendar and PC time
zone: times shown and typed in the player's own clock (realm or local time, 24 h or AM/PM), today
and tomorrow around midnight, the realm's offset with or without the calendar. Their names start
with `clock:` (`--only clock`).

## The whole addon

`sim/addon.lua` loads every file of the .toc, libraries included, in a fake game (`sim/game.lua`).
Their names start with `addon:` (`--only addon:`, a few seconds):

- every page opened, every visible button hovered and clicked (left and right), the commands typed,
  with all modules on, each one off, all off, and in French: no Lua error;
- a module that's off has no message handler left, and its commands say it's off and do nothing;
- several players with the real messages between them: a group and a sign-up, a zone call, allied
  chat lines that come twice, another addon's module (`MODULES.md`);
- what a fixed bug broke, so it can't come back.

The fake game is loose: frames remember their text, scripts and visibility, lists and menus build
their rows, and a game function nobody looks at answers nothing. So it shows a Lua error or a wrong
message, not how a page looks, nor what the real game refuses. A game function whose answer matters
is added to `NewEnv` in `game.lua`. `--trace` adds where each error comes from.

What the real game answers is written down by `/taverne gameprobe on` (`LaTaverne/GameProbe.lua`), in
`LaTaverneDB.gameProbe`: which functions exist, what they give back in town, in a dungeon or in a
boss fight, and what comes with each event. `luajit tests/update_real.lua <LaTaverne.lua of the
SavedVariables>` writes `sim/real.lua` from it: the functions, frame methods and template parts the
real game has. A name missing there is missing in the fake game too, so a misspelled method fails.

## Files

`sim/files.lua` (`--only files:`): every `L["..."]` has its French in `Locale.lua` with the same `%s`
and `%d`, no text is translated twice differently, and `README.md` and `CURSEFORGE.md` say the same.

## With older versions

`mixed_versions.lua` plays this version against real older ones in the same fake game: groups,
sign-ups, availability, calls and chat both ways, one relay per guild, and the old version's saved
data opened by this one. For any change to a message between players. `run.lua` and GitHub don't run
it: it needs the old versions taken out of git first (how: the top of the file).

## Known limitations

A `KNOWN` scenario shows something the relay doesn't handle yet. It's printed and never fails the
run. Once the relay handles it, remove `known = true`, so it can't come back.

No `KNOWN` scenario at the moment. Outside what the simulator plays:

- **Holder on an older version whose alliance messages are lost**: its guildmates tell a holder
  the allied guilds don't hear it (`RLY unseen`) only when its beacon says it follows that
  (`un`). An older holder keeps the job until it's updated, logs out or `/reload`s.

## Adding a scenario

`once = true`: nothing random in it, only the first seed is played.

For the relay: copy one in `sim/scenarios.lua`. `Settled()` gives two guilds with everyone logged in and the jobs
taken. Players: `c:Login()`, `c:Logout()` (the normal way, with the countdown), `c:Drop()` (game
closed), `c:Fight(seconds)`, `c:Lockdown(seconds)` (a boss fight: the game's chat lockdown, nothing
sent or received), and the fields `inInstance`, `inRaid`, `resting`, `away`,
`faults.allyOutLost` (its alliance messages never arrive), `faults.allyInLost` (it never gets
any). `w:After(seconds, fn)` plans something, `w:Run(seconds)` plays it. End with `Check(rec, limits)`.
