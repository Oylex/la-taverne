# Tests still to run in game

Everything here is written but not yet tested in game. What the code can check isn't listed: luacheck
catches misspelled names, and the relay simulator (`tests/`) plays the guild relay's elections (one
relay per guild and job; handovers on logout, disconnect, dungeon, raid and fights; lost messages).
Tests are in priority order: what one player can check alone first, then what needs a second
player running this version. Once a test passes, move it to "Done" in
one line; write down what you saw when it doesn't.

**Before testing:** `/console scriptErrors 1`. After: `/taverne errors`, and for relay tests
`/taverne relay` and `/taverne msglog` on each PC. Test mode (`/taverne test`) uses a private
channel instead of the real guild, so two PCs (or two accounts) in two test guilds can try
everything. A new file in `media/` needs a full game restart, not just `/reload`. How the relay
works and how to set up its tests: `GUILD-RELAY.md`.

To start the vouching tests from a clean slate (keeps every setting):
`/run LaTaverneDB.rosterSnapshots = nil; LaTaverneDB.vouchLedger = nil; ReloadUI()`

## 1. Alone: essential (stability, and the new features doing their main job)
- [ ] Away check (nothing to set up, just play with script errors on): no "secret boolean" error
      from `Vouch.lua` or `Players.lua` after fights and boss encounters.
- [ ] Advanced mode (Options, General): ticked, a small tab with a flare shows right of the
      Alliance tab (not over it, not far from it; Mind vision or a torch if the client has no
      flare), a green dot on it while you relay; unticked, it's gone, and the relay page, if it
      was open, gives way to the Alliance page.
- [ ] Relay page: the guild cards fit (in French too), the folds open and close, the tooltips
      (job rows, the badge, the counts) show, Copy report opens the text over the window.
      `/taverne relay` opens the page without Advanced mode.
- [ ] Minimap button's tooltip: each guild's relay line shows both jobs (chat and map).
- [ ] Recruiting, first: `/dump CanGuildInvite, C_GuildInfo and C_GuildInfo.CanGuildInvite` on a
      character who may invite (one of them must exist, or nobody can recruit).
- [ ] Recruiting, a character who may invite: at a real login (full restart), the question "Are
      you available to recruit for ... [TAG]?" shows about 15 s in; Yes ticks Available to
      recruit, `/reload` keeps it (no question), a logout ends it. Don't ask again: no question at
      the next login, until ticked by hand.
- [ ] Recruiting tab: fits in the side bar (bottom tabs too); the green dot while a flag is on,
      the tooltip's lines (one guild ticked: its name; several: "... of N guilds").
- [ ] Recruiting page layout: "Recruiting for your guild" on top (3 rows of list), a line, then
      "Looking for a recruiter (one or more guilds)" with one box per guild (two columns), the note and
      "Until I turn it off" on one line, "Recruiting now" filling the rest; nothing overlaps with
      4+ guilds. A character who may not invite: the top is one line, the rest moves up.
- [ ] Recruiting, several guilds alone: tick 2 guilds, Start, untick one (the state line follows
      at once), untick the last (stopped), Stop then Start again keeps the same boxes ticked;
      `/taverne recruit` lists the guilds; `/reload` with "Until I turn it off" keeps them.
- [ ] Recruiting from outside the alliance (watching): log in once on a character of the
      alliance, then on an alt of the same realm and faction with no guild. The Recruiting tab
      and the minimap's "Looking for a recruiter..." show; the page names the setup ("With the
      alliance setup of ..., saved ..."). Tick a guild, Start: `/taverne ally` says "on the
      channel yes", `/taverne msglog` shows nothing going out. A recruiter of that guild turning
      on: the popup, Whisper. Stop: the channel is left.
- [ ] No guild, kept minimal: the window's side tabs are only Recruiting (when there's a setup to
      borrow, an old one, or a request) and Options; the Recruiting page has no "Recruiting for
      your guild" part. The minimap's right-click menu: only "Looking for a recruiter..." and
      Options; its tooltip has no "Open groups". `/taverne` (any old page) lands on one of those.
      Joining a guild brings everything back.
- [ ] Watching, the same with the alt in a guild outside the alliance; and in a guild that has
      its own alliance: no watching there (the page shows that alliance's guilds).
- [ ] Watching, nothing to borrow (no character of the alliance logged in with this version, or
      only one of the other faction): the page says to log in once on one. Older than 14 days:
      "too old".
- [ ] A request "Until I turn it off" on a character that then leaves the alliance: the tab still
      shows, its guilds ticked; Stop (or unticking them, or `/taverne recruit stop`) ends it.
- [ ] Watching, then the alt joins one of the ticked guilds: the request ends, the alliance works
      as usual (allied chat, map), no "action blocked", `/taverne ally` no longer says watching.
- [ ] Map, in a group (outside instances): the gold ring on the game's map; the round flash
      button in the bottom left corner (only while in a group, clear of OpenMap's own controls
      on its map), the dots beat for 5 s; the lynx tab's menu Flash item and `/taverne map flash`.
- [ ] Zone call, alone: the round button left of Flash my group on the map (Flash my group
      moved right), the lynx tab's menu, the minimap menu, the key binding and `/taverne call`
      open the window (Esc closes it); the four calls with their length; Start: a chat line, my icon on my
      place on the map, its tooltip ("just now", ends in N min), a click on it opens the window.
      A second call within 30 s: "Wait N s". Cancel; leave the zone (call ends with a line); in a
      dungeon the buttons are greyed. `/reload` with a call on: still on.
      Post an activity: the create form on Activity.
- [ ] Map in a fight: open the world map during a fight with dots on it (guild, allies, group):
      `/taverne errors` shows no new ADDON_ACTION_BLOCKED (SetPassThroughButtons).
- [ ] Professions reagents: pick a recipe (an item you make, then an enchant): under it, an icon
      per reagent with "have/need", green or orange, clear of the Search button (it still
      clicks and shows its tooltip). Hover: the item's tooltip; shift-click: its link in chat.
      The recipe list's tooltip lists them under "Reagents:". Loot or sell one: the count
      follows. A reagent the client has never seen: "..." then its name, no error.
- [ ] Whisper with every reagent in the bags: "... I have the materials."; one missing: the
      usual text. French client: « Composants : », « J'ai les composants ».

## 2. Alone: useful, not urgent
- [ ] Probe: `/taverne probe roster` with the guild window's "show offline members" box unticked
      (are offline members still readable? if not, an alt's snapshot is partial).
- [ ] Probe: `/taverne probe who Firstname Lastname` twice within a few seconds: does the second
      get results, or a "wait" line (the server's limit)? Needed before vouching phase 2.
- [ ] Away check: `/afk` and back, out of combat: the relay counts ("N away") follow.
- [ ] Guild relay: right after a `/reload`, the Alliance page "You" row tooltip (and the stop
      popup) say "Probably N more..." for guildmates seen with La Taverne before; after 5
      minutes, only those who said hello count.
- [ ] Vouching: after 7 days without seeing a player (1 day for what others told me), their
      record expires.

## 3. With a second player: essential
Needs two players **in the same guild**, both on this version (the tests across two guilds
passed: see "Done").
- [ ] Relay page, same guild: a handover shows as a planned holder change, a killed game as
      unplanned; the other candidate shows in "Who can relay" within 5 minutes.
- [ ] Guild relay: `/taverne dev say Firstname Lastname: text` (test mode) shows once on the
      allied PC; the La Taverne players' own lines also show once (no double line).
- [ ] Guild relay, handover (who takes over is the simulator's; the lines are the game's): switch
      "Help relay for my guild" off (popup first), `/reload` or log out while guildmates without
      La Taverne talk: the lines said meanwhile reach the allied PC late, not lost.
- [ ] Guild relay in a fight outdoors: lines still go out at once (the relay page says sending
      "ok"). The relay's game killed while someone talks: the other candidate sends the owed lines (~13 s after a line is owed).
- [ ] Zone calls, two PCs: B in the same zone gets one chat line (with the new groups sound if
      on) with [Map], which opens the map on the zone; A's icon over A's dot, tooltip with the
      call and how long ago, a click whispers A. B in another zone: no line, the icon on the map.
      A cancels: gone on B within seconds; A logs out: gone within ~2 min. Options, Alerts unticked
      on B: no line. An allied guild's PC sees it too. A PC on 1.5.0: nothing, no error.
- [ ] Relayed line mark: a relayed line shows a grey lynx instead of the gold one (full game
      restart first: new file `media/lynx_icon_grey.tga`), and once the line "Allied lines
      marked ... can't see your answers".
- [ ] Vouching: someone in my group claiming a guild the game doesn't show for them: denied,
      with one chat line saying why, and a hidden-message count on their Alliance page row.
- [ ] Vouching: auto-invite in "Right away" mode: an allied player not checked yet (or disputed)
      is queued for a click, not invited.
- [ ] Alliance page, /who of a relay: another guild's relay "(not checked yet)" (after
      `/taverne clearcache`, for example) has a "Check identity" button on its row. One click: a chat line
      "/who: ... is in ...", the game's Who window stays closed, the mark goes and the button with
      it. A second click right after (another unchecked relay): greyed while the first runs, then
      "No answer..." if the game refuses it. Your own `/who` still prints in the chat after.
- [ ] Alliance page, right-click on a player: an allied player not confirmed yet gets "Check
      with /who" (one chat line: in which guild, not online, or no guild), Whisper and Invite to
      a group; a confirmed one or a player of your guild, Whisper and Invite only. The relayed
      players (without La Taverne) the same.
- [ ] Recruiting across two guilds (PC A in one guild, PC B in an allied one): B looks for a
      recruiter of A's guild; A ticks Available to recruit: B gets the popup ("... is recruiting
      for ... [TAG] now"), Whisper opens the chat on A. A sees B in its list (no popup), with
      Whisper only. A enters a dungeon: B's list says "in a dungeon"; A leaves it: B gets the
      popup again. A third guild's PC sees nothing of B's request.
- [ ] Recruiting, several guilds: B ticks A's guild and another one (and its own): A still sees
      B; B unticks A's guild: B leaves A's list within a few seconds; `/taverne msglog` shows one
      JOIN on the alliance channel for all the allied guilds. B joins one of them: the whole
      request stops.
- [ ] Recruiting, own guild (two PCs in the same guild): B looks for a recruiter of their own
      guild; A (may invite) ticks Available to recruit: B gets the popup, A sees B in its list,
      B's request doesn't end by itself. B also ticks an allied guild, then unticks it: B stays in
      A's list.
- [ ] Recruiting popups: two recruiters turning on within a few seconds: one popup naming both,
      or the second after the first is closed, never one replacing the other unread.
- [ ] Recruiting, seeing yourself: tick Available to recruit: you appear in your own "Recruiting
      now" list, marked "(you)" (in green), with no Whisper button; in a dungeon, "in a dungeon" like
      the others. Untick it: your row goes away. You never count in "Recruiting now: N" (minimap
      tooltip) and never get a popup about yourself.

## 4. With a second player: later
- [ ] Activity handed to a player on 1.5.0 (lead passed in the party): known, their version can't
      be changed; it posts it again as a 5-player "Other (see note)" group, no title or zone. See
      what they get, and whether the group still shows sensibly on this version's side.
- [ ] A relay the allied guilds don't hear (can't be set up on purpose: watch for it). A
      guildmate's relay page has the self-check "beacons come on the guild channel only": within
      about a minute, one guildmate's page says "told ... the allied guilds don't hear them", the
      holder gives the job up (reason "the allied guilds didn't hear it", for 10 min), and the
      allied guilds see the new relay.
- [ ] Map job, dots: on the allied side, a relayed dot's tooltip says "Shares through OpenMap · passed on by ...", it
      moves about every 30 s, and it's gone within ~10 s once that player stops sharing.
- [ ] A chat line sent again (relay page, Your sending: "sent again" above 0): the allied side
      shows it once.
- [ ] Relayed line mark: the guild window (Communities) and the test guild window show the same
      mark, also after closing and reopening them. With Chattynator: the mark shows there too.
- [ ] Guild relay, real guild, profanity filter on for one player: a La Taverne author's swear
      word shows once on the allied side.
- [ ] Probe: `/taverne probe guildlines` on while someone joins, leaves or is removed from the
      guild: do the lines match (in English and French clients)?

## Done
- 2026-12-05: map across continents, with MapWise: me in the Eastern Kingdoms, an ally on
  Kalimdor. On Azeroth, both continents' dots show, each on its continent. MapWise, zoomed out
  from the zone the map opens on: the dots of the whole continent and of the other one show at
  once, and still after closing and opening the map.
- 2026-11-28: map, in a group: the gold ring round each member's dot shows on OpenMap's map, at
  its fixed size (22, a 16 dot inside).
- 2026-11-28: Recruiting tab, alone: the guild list shows every guild of the alliance with its
  tag, in the Guild Info's order, your own guild too.
- 2026-11-22: guild relay across two real guilds, one relay each side ([NDQ] and [NDQA]): 12
  relayed lines and 176 relayed map positions received from the other guild, none refused; each
  side sees the other relay's figures from its beacon ("last minute", budget, throttled); players
  with La Taverne are never relayed (their own places skipped: 1445 from 60 players).
- 2026-11-22: refused messages in play: game code 8 (channel throttle) on chat lines and
  coordination, mostly in the seconds after taking both jobs; code 9 (general error) twice on a
  holder's signal. Chat lines sent again (2), none lost.
- 2026-11-22: an early test build of the relay in [NDQ] (chat only): it holds that guild's chat,
  its beacon has no load figures and its hello no tier ("tier not said"); [NDQ]'s map then has no
  relay. No errors on either side.
- 2026-11-22: guild relay live window (now the relay page's Copy report), alone, test mode and
  the real guild: fills itself every 3 s (pauses under the mouse), Copy selects it all, you
  counted per tier, your sending and the last events shown; real guild: guild lines counted, 9
  OpenMap sharers without La Taverne relayed (map about 8 % of the game's limit), 47 La Taverne
  users skipped.
- 2026-11-22: map job, alone (test mode, `/taverne dev walk`, a pretend ally in the test Guild
  Info): you hold "Map positions" with chat, places heard every 10 s, a position passed on about
  every 30 s, a stop counted, map budget 5 %, nothing refused. (No dot on your own map: by design.)
- 2026-11-22: vouching, marks in lists: after the clean slate, allied players "online, not
  checked yet"; a nameplate turns one "confirmed" live, no `/reload`.
- 2026-11-22: minimap tooltip: one relay line per guild ("you (city)" for mine, orange "nobody"
  where La Taverne players are online, white elsewhere), "Relaying: Guild chat".
- 2026-11-22: vouching, an alt's guild roster confirms that guild's members on another
  character: tooltip "Seen in [NDQ] by <alt> (guild roster), 7 min ago."
- 2026-11-22: guild relay, one candidate alone takes the relay (after a game restart).
- 2026-11-22: loads without errors in two guilds of the alliance and with no guild (enUS).
- 2026-11-22: vouching, an allied player's nameplate confirms their guild: green check,
  "confirmed", tooltip "Seen in [NDQ] by <my character> (nameplate), just now."
- 2026-11-22, probes: `/who` from a typed command works, from a timer is blocked, from a click on
  a chat link works; exact names with spaces, any case; the guild comes back exactly; the Who
  window stays closed. Nameplates and mouseover give the guild of players outside my group (nil
  = no evidence, sometimes the guild comes 1 s later). The roster lists offline members (box
  ticked). Guild addon messages name the sender "Firstname Lastname".

## Not tested on purpose
Settings switches (the officers' "Guild chat" box in the Guild Info, the relayed-line mark and
lynx options): left to players to report if one doesn't work.
