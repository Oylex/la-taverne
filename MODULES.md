# Writing a module for La Taverne

La Taverne connects guilds: a guild alliance, hidden channels between the allied guilds, and checks that a player really is in the guild they claim. Its own features (shared guild chat, group finder, map, professions, recruiting, auto-invite) are modules on top of that. Your addon can add a module of its own: it talks on the same channels, with the same checks, and fits into La Taverne's window, Options and tooltips.

A complete example lives in [`examples/LaTaverne_Example`](examples/LaTaverne_Example): a tab, a line in Options, a tooltip line and one message. Copy it and rename things.

## Getting started

In your TOC:

```
## Dependencies: LaTaverne
```

(or `## OptionalDeps: LaTaverne` if your addon also works without it), then:

```lua
local LT = LaTaverne
if not LT or LT.API < 1 then return end

local m = LT:RegisterModule({
    key = "MyAddon_Raids",               -- unique; letters, digits and _, starting with a letter
    label = "Raid signups",              -- its name in Options, Modules
    description = "Sign up for raids across the allied guilds.",
    addon = "MyAddon",                   -- your addon's folder name ("from MyAddon" in Options)
    messages = { "SIGN", "UNSIGN" },     -- every message type it sends or receives
    offByDefault = false,                -- true: off until the player turns it on
})
```

Register at load (in your files' main chunk), not later: La Taverne lists modules when its window and Options are built.

## On or off

Every module has a line in La Taverne's **Options**, under **Modules**, like La Taverne's own: its box turns it on or off, its name opens its page. A change applies after a reload. While your module is off, its message handlers aren't registered and its tab, options section, minimap lines and tooltip lines don't show. `m:IsOn()` says which it is.

## Messages

```lua
m:On("SIGN", function(sender, payload, info)
    -- info.scope: "guild" (my guild) or "ally" (an allied guild)
    -- info.guild: the sender's guild; info.tag: an allied guild's tag
    -- info.vouch: an allied sender's check ("confirmed", "unverified", "disputed", or nil)
    -- info.isSelf: my own message, back to me
end)

m:Send("SIGN", { raid = "ONYXIA" }, "ally")   -- "guild" or "ally"; returns true when it went out
```

- Payloads are Lua tables (strings, numbers, booleans, nested tables). `g`, `ver` and `n` are La Taverne's own fields: don't use them.
- Before your handler runs, La Taverne has done its usual checks: the message came from my guild, or from an allied guild on the alliance channel, and the sender isn't known to be lying about their guild.
- Your messages go on their own prefix (`LaTaverneX`), with types namespaced by your key (`MyAddon_Raids.SIGN`): a busy module never slows down La Taverne's groups, chat or relay.
- Limits: a payload of at most 1,500 bytes once serialized, at most 30 messages a minute per module (guild and allies together), priority `"BULK"` (default) or `"NORMAL"`. Nothing is queued while a channel isn't ready: `Send` returns false and you try again later.
- An error in your handler is reported (with your module's name) and never stops La Taverne.

## Your parts of La Taverne

Each takes the same spec as La Taverne's own parts; they show only while your module is on.

- `m:RegisterTab(spec)`: a side tab. `key`, `label`, `icon` (a file path), `order` (after La Taverne's: use 200 and up), `pages = { "mypage" }` (page keys are global: prefix them with your addon's name), `build = { mypage = function() return panel end }` (a panel from `Kit().NewPanel()`; its `Refresh` method is called when it shows), `badge(page)` (a number on the tab).
- `m:RegisterOptions({ order, build = function(S) ... end })`: your settings, on your module's page of Options (its name and description are already at the top). `S.Section(title, info)` (the first one is the page's name: not drawn twice), `S.Title(text)` (a small subtitle), `S.Row(label)`, `S.Check(text, tooltip, get, set)`, `S.Note(text)` (a grey line under the last box), `S.Choice(rowY, width, choices, get, set, tooltip)`, `S.Label(text)`, `S.OnRefresh(fn)`. `S.c` is the frame it's all in, about 500 wide; controls start at `S.CONTROL_X`. Without it, your page has a button to your tab.
- `m:RegisterMinimap({ order, menu = function(root, kit) ... end, tooltip = function(tooltip) ... end })`: lines in the minimap button's menu and tooltip.
- `m:RegisterPlayerLines({ order, lines = function(name, key, lines) ... end })`: lines in every player tooltip La Taverne shows (its lists, the map's dots): append strings to `lines`.
- `m:RegisterTutorialStep({ order, id, section, title, text, target })`: a step of La Taverne's first-time tutorial.

## What you can read

| Call | Gives |
|---|---|
| `LT:GetMyGuild()` | my guild's name |
| `LT:GetAlliance()` | the allied guilds, mine included: `{ { name, tag }, ... }` (empty without an alliance) |
| `LT:IsAllied(guildName)` | true for a guild of the alliance |
| `LT:GetPlayerGuild(name)` | a player's guild, when La Taverne knows it (my guild or an allied one) |
| `LT:RunsLaTaverne(name)` | true for a player heard from with La Taverne |
| `LT:PlayerLines(name)` | the lines of that player's La Taverne tooltip |
| `LT:Kit()` | the pieces La Taverne's pages are made of: `NewPanel`, `NewButton`, `NewLabel`, `NewCheckbox`, `NewInput`, `NewScrollList`, `SetListData`, `RowBackground`, `ShowTooltip`, `WithTooltip`, `NewPageTitle`, `NewInfoIcon`, `NewSectionHeader`, `ClassColored`, `NameText`, `Ago`, `PlayerTooltip(owner, name)` |
| `LT:On(event, fn)` | `"ALLIANCE_CHANGED"`, `"PRESENCE_CHANGED"` (who runs La Taverne in my guild), `"READY"` (La Taverne's saved data read) |
| `LT:ShowPage(page)` | opens La Taverne on one of your pages |

## What it doesn't give

The alliance key, the channel names, or a way to send on La Taverne's own prefixes. This isn't a security boundary (an installed addon can do anything), it's so a module can't break the channels by accident.

## Versions

`LT.API` is 1. It goes up only when something new is added; what works with API 1 keeps working. Players on older La Taverne versions, without the API, don't have `LaTaverne`: check for it as above. They never registered the `LaTaverneX` prefix either, so they don't receive your messages.
