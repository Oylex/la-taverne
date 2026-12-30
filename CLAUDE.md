# La Taverne

A World of Warcraft addon (the `LaTaverne/` folder) for dungeon groups, availability and guild chat
shared with allied guilds. The game runs Lua 5.1. `README.md` is for players, `GUILD-RELAY.md`
explains the guild relay, `MODULES.md` the public API for other addons' modules (`API.lua`, example in
`examples/`), `TESTING.md` lists what still needs testing in game.

`CURSEFORGE.md` is `README.md` for the CurseForge page (the user pastes it there). Keep both the same:
any change to one goes in the other. They differ only where CurseForge needs it: `style="text-align:center;"`
for centering (GitHub uses `align`), the video as CurseForge's player (an iframe GitHub drops; GitHub
gets a linked thumbnail), and its two captions in one centered paragraph without the YouTube links.
`diff README.md CURSEFORGE.md` must show only those lines. In the French text of these two files (not Locale.lua), the space before : ; ! ?
is a non-breaking space (U+00A0), so the sign never wraps alone onto the next line.

The web guide (lataverne.oylex.com): its text is in `site-src/`, the pages in `site/fr/` and `site/en/` are
generated from it (`site-src/README.md`). A change players can see goes there too, in both languages.

## Before opening a pull request

Both checks must pass. GitHub runs them on every push and pull request too.

1. **luacheck**: `luacheck LaTaverne` from the repo root (config: `.luacheckrc`). It catches a
   misspelled name, which the game would only show as a nil error while playing. A new game
   function or global goes in `read_globals` in `.luacheckrc`: check it exists in the game first,
   a typo looks the same. Install: the `luacheck.exe` of a release at
   https://github.com/lunarmodules/luacheck/releases, or `luarocks install luacheck`.
2. **Tests**: `luajit tests/run.lua` (`--only addon:` or `--only files:` for a quick part). The whole addon
   runs in a fake game: every page opened and every button clicked with each module off, two guilds
   exchanging groups, calls and chat; every `L["..."]` has its French; `README.md` and `CURSEFORGE.md` say
   the same. A bug fixed gets a scenario there when it can. And the relay simulator: players of several guilds log in, fight, leave and
   disconnect, and the guild relay must keep one relay per guild and job. The run first compiles every
   file of the .toc: the game refuses some code luacheck lets through (more than 200 locals in a
   file's main chunk: the whole file doesn't load). The simulator is needed for any change
   to `Relay.lua` or `Schedule.lua`, and to what they call in `Comm.lua`. For a change to the election, run more
   seeds (`--seeds 20`). How it works: `tests/README.md`.

A change to a message between players: also `tests/mixed_versions.lua`, this version against real older
ones (how: its first lines).

Neither replaces trying the change in game (`/console scriptErrors 1`, then `/taverne errors`).

## Code

- `GameProbe.lua` (`/taverne gameprobe`) writes down how the real game answers, for the fake game of the
  tests. New game names, functions read, events or templates: add them to its lists, and raise that
  check's number in its `VERSIONS`, only that one, so it's asked again.
- Every file starts with `local ADDON, ns = ...`; modules are `ns.NewModule("Name")`.
- Player-facing text goes through `L["..."]`, with its French in `Locale.lua`.
- Text stays guild-neutral: other guilds use the addon too.
- Saved variables (`LaTaverneDB`), addon message prefixes and the `LT:` lines in the Guild Info
  never change name: players on older versions depend on them.
