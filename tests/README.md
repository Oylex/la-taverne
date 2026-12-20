# Relay simulator

The guild relay (`LaTaverne/Relay.lua`, explained in `GUILD-RELAY.md`) elects one player per guild
and job (chat, map) to pass things on to the allied guilds. Getting that wrong rarely shows on one
PC: it takes several players logging in, fighting, entering dungeons and leaving. The simulator
plays that out of the game, in a few seconds.

```
luajit tests/run.lua                         every scenario, seeds 1 to 3 (a few seconds)
luajit tests/run.lua --seeds 20              more seeds, for a change to the election
luajit tests/run.lua --only "busy" -v        one scenario, with its figures
luajit tests/run.lua --seed 7 --only "busy" --trace   every relay event, to see why
```

It needs Lua 5.1 or LuaJIT, the game's Lua: LuaJIT from your package manager (`winget install
DEVCOM.LuaJIT`, `apt install luajit`, `brew install luajit`). The exit code is 1 when a scenario
fails. GitHub runs it on every push and pull request.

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

## Known limitations

A `KNOWN` scenario shows something the relay doesn't handle yet. It's printed and never fails the
run. Once the relay handles it, remove `known = true`, so it can't come back.

No `KNOWN` scenario at the moment. Outside what the simulator plays:

- **Holder on an older version whose alliance messages are lost**: its guildmates tell a holder
  the allied guilds don't hear it (`RLY unseen`) only when its beacon says it follows that
  (`un`). An older holder keeps the job until it's updated, logs out or `/reload`s.

## Adding a scenario

Copy one in `sim/scenarios.lua`. `Settled()` gives two guilds with everyone logged in and the jobs
taken. Players: `c:Login()`, `c:Logout()` (the normal way, with the countdown), `c:Drop()` (game
closed), `c:Fight(seconds)`, `c:Lockdown(seconds)` (a boss fight: the game's chat lockdown, nothing
sent or received), and the fields `inInstance`, `inRaid`, `resting`, `away`,
`faults.allyOutLost` (its alliance messages never arrive), `faults.allyInLost` (it never gets
any). `w:After(seconds, fn)` plans something, `w:Run(seconds)` plays it. End with `Check(rec, limits)`.
