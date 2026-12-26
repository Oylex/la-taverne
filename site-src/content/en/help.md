---
title: Help – La Taverne
description: Common questions about La Taverne for WoW Forever, and how to report a bug.
---

# Help

The questions that come up most. Officers, see also [If it doesn't work](officers.html#troubleshooting).

## Installing and opening {#install}

<details class="faq panel" markdown="1"><summary>Where do I get La Taverne?</summary><div markdown="1">

On [CurseForge]({{CURSEFORGE}}) or with [WowUp]({{WOWUP}}). It's free, in English and French, for WoW Forever. After installing it, restart the game fully (a `/reload` isn't enough for a new addon).
</div></details>

<details class="faq panel" markdown="1"><summary>I can't find the window</summary><div markdown="1">

The lynx button on the minimap, the `/taverne` command, the game's add-on menu, or a key binding (game Options > Key Bindings > AddOns).
</div></details>

<details class="faq panel" markdown="1"><summary>A tab is missing (Auto-invite, Recruiting, Setup)</summary><div markdown="1">

- **Auto-invite:** off by default; tick its box in Options, then **Reload now**.
- **Recruiting:** only when your guild is part of a Guild Alliance.
- **Setup:** only for ranks that can edit the Guild Info.
- **Another one:** its box may be unticked in **Options**.
- **Groups, Availability and Zone:** since 2.0.0 they are one tab, the **Group finder**.
</div></details>

<details class="faq panel" markdown="1"><summary>Does my guild have to do anything?</summary><div markdown="1">

Inside your own guild, no: everything works as soon as members have the addon. To link allied guilds, an officer follows the [Officers page](officers.html).
</div></details>

## Chat and allies {#chat}

<details class="faq panel" markdown="1"><summary>Allied lines show twice</summary><div markdown="1">

GuildUnion is still installed and shares guild chat too. In La Taverne, **Options > Shared guild chat**: keep only one of the two sharing. See [GuildUnion](officers.html#guildunion).
</div></details>

<details class="faq panel" markdown="1"><summary>A player is marked "(not checked yet)"</summary><div markdown="1">

Nobody of their guild is online to confirm they belong to it. It sorts itself out when one of their guildmates logs in. To check right away: **Alliance** tab, right-click them, **Check with /who**.
</div></details>

<details class="faq panel" markdown="1"><summary>A player is marked "Doesn't have La Taverne"</summary><div markdown="1">

They're in your guild but don't run the addon: you can invite or whisper them, but they see neither groups nor allies. Their chat lines still reach the allies through the [guild relay](guide.html#relay).
</div></details>

<details class="faq panel" markdown="1"><summary>Nothing goes through during a boss fight</summary><div markdown="1">

That's the game: during a boss fight in a dungeon or raid, it blocks addon messages and hides chat. La Taverne picks up again as soon as the fight is over.
</div></details>

## Map {#map}

<details class="faq panel" markdown="1"><summary>I don't see my dot, or a friend's</summary><div markdown="1">

- Sharing may be off: **Options > Map**.
- Nothing is shared from inside a dungeon, raid or battleground.
- A player without La Taverne has no dot, unless they share their position through OpenMap.
- The guild's and allies' dots may be hidden: the lynx tab on the map.
</div></details>

<details class="faq panel" markdown="1"><summary>I'm at a zone call, but nobody's there</summary><div markdown="1">

You may be on another layer (the game splits a zone into several copies). Click **Join** on the call: its player can invite you, and the game brings you to their layer. See [Zone calls](guide.html#zone-calls).
</div></details>

## Groups {#groups}

<details class="faq panel" markdown="1"><summary>A planned group's time isn't the same as my friend's</summary><div markdown="1">

Everyone sees the time in their own game clock (realm or local time, 12 h or 24 h). It's the same start time.
</div></details>

<details class="faq panel" markdown="1"><summary>The leader doesn't answer my request</summary><div markdown="1">

If they're offline, your request waits and is sent again when they're back. You can also whisper them, or cancel and join another group.
</div></details>

<details class="faq panel" markdown="1"><summary>I don't get alerts for new groups</summary><div markdown="1">

See **Options > Group finder**: new groups (all, those for your character, or none), chat line, sound, and **Quiet in dungeons, raids and combat**.
</div></details>

## Reporting a bug {#bugs}

1. In La Taverne, **Options > Debug report** (or `/taverne debug`): copy the text.
2. Open an [issue on GitHub]({{ISSUES}}), or leave a comment on [CurseForge]({{CURSEFORGE}}), with that text and what you were doing.

An idea or a suggestion? Same way: they're all read.

<p class="center"><img src="../img/thumbsup.webp" alt="The lynx, thumbs up" width="220" height="220" loading="lazy"></p>
