---
title: La Taverne for officers – linking guilds
description: Step-by-step guide for officers: setting La Taverne up for the guild, linking allied guilds, the guild relay, auto-invite rights and moving from GuildUnion.
---

# Officer guide

This guide is for officers setting La Taverne up for their guild. It takes ten minutes to read, and the work is done once.

<div class="note" markdown="1">
**In short:** inside your own guild there is **nothing to set up**. To link guilds, an officer of the first guild creates the alliance, **exports** it to an officer of each other guild, and each one pastes a few lines into the **Guild Info**. Every member's addon follows on its own.
</div>

## Before you start {#before}

- **Who:** the **Setup** tab only shows for players whose rank can **edit the Guild Info**. They're the ones who follow this guide.
- **Everyone needs the addon** for groups, availability, the map and professions. Give them this site's link, or [CurseForge]({{CURSEFORGE}}) or [WowUp]({{WOWUP}}) directly.
- **Do members without La Taverne see the allied guilds' chat?** No: they only see their own guild chat. But their own lines are passed on to the allies by the [guild relay](#relay).
- **Where La Taverne keeps the guild's settings:** in the **Guild Info**, which only officers can edit and every member can read. La Taverne adds a few short lines starting with `LT:` and leaves the rest alone.

*The screenshots show the French version of the addon; everything is in the same place in English.*

!shot 23-setup | The Setup tab | Setup tab: auto-invite rights, member guilds with their tags, the shared key, the relay boxes and the LT: lines in the Guild Info

## Your guild alone {#one-guild}

Nothing to do: as soon as your members install La Taverne, groups, availability, the map, professions and the Alliance tab work between them.

Two guild settings in **Setup**, if you want:

- **Auto-invite:** who may use it: everyone, only some ranks, or nobody.
- **Guild relay:** on by default. See [below](#relay).

After a change, **Save**, then paste the text into the Guild Info (see step 3 below).

## Linking guilds {#link}

A **Guild Alliance** joins several guilds: shared guild chat, groups, availability, map, professions and recruiting between them. It's done in two parts: one guild creates it, then each other guild imports it.

### 1. Add the guilds {#link-1 data-menu="1"}

In **Setup**, under **Guild Alliance**:

- add **every guild of the alliance, your own included**, with a short **tag** for each (for example `NDQ`). The tag shows in front of allied lines in chat;
- type each guild's name **exactly** as in the game (capitals and accents included).

### 2. Create the key {#link-2 data-menu="1"}

- **Create the key** (the button then becomes **Change the key**). It's the password of the hidden channel the guilds talk over.
- **Keep it among officers**: don't post it in a public message or in plain text on Discord. Members don't need to know it: their addon reads it from the Guild Info.

- **Alliance language**, just below: French or English, for what La Taverne writes in guild chat (the **Explain in guild chat** button of the Recruiting tab). French if you don't touch it.

### 3. Save and paste into the Guild Info {#link-3 data-menu="1"}

- Click **Save**. The game doesn't let addons change the Guild Info, so La Taverne shows **the whole new text** to copy: your current text with the `LT:` lines added or updated.
- **Copy it** (Ctrl+A, Ctrl+C), open the guild window, **Guild Info**, replace all the text with it (Ctrl+A, Ctrl+V), and accept.
- The Guild Info is limited to **500 characters**: La Taverne shows the length. If it's too long, shorten your own text (not the `LT:` lines).

!shot 24-setup-guildinfo | The text to copy into the Guild Info after Save | Window with four numbered steps and the selected text to copy into the Guild Info

The lines look like this (you don't have to type them yourself):

```
LT:g:Nation du Québec:NDQ
LT:g:Other Guild:OG
LT:k:the-alliance-key
```

An alliance in English also has the line `LT:l:en`. No line means French.

### 4. Export to the other guilds {#link-4 data-menu="1"}

- Click **Export**: La Taverne shows a text with the guilds, the tags, the key and the language.
- Send it **privately** to an officer of each allied guild (whisper, Discord direct message).

!shot 25-setup-export | The Export window | Export window: the steps for the other officer and the selected text with the guilds, tags and key

### 5. In each allied guild {#link-5 data-menu="1"}

An officer of each allied guild, with La Taverne installed:

1. opens **Setup**, **Import**, and pastes the text they got;
2. checks the guild list, then **Save**;
3. pastes the text shown into their guild's **Guild Info**, as in step 3.

### 6. Check {#link-6 data-menu="1"}

- Every member's addon reads the Guild Info and joins the alliance on its own. A member already logged in can `/reload` to get it right away.
- Open the **Alliance** tab: one line per guild, then the players online. Type a line in guild chat: the allies see it with your tag.
- Nobody online for a guild? See [If it doesn't work](#troubleshooting).

## Changing the alliance later {#changes}

- **Adding a guild:** every guild of the alliance must know it. An officer adds it in **Setup**, **Save**, pastes the text into their Guild Info, then **Exports** to an officer of each guild (the new one included), who **Imports**, **Saves** and pastes too.
- **Removing a guild:** the same without it, in each guild that stays. Change the key too (below), or the removed guild still knows it.
- **Changing the key** (if it got around, or after a guild leaves): **Setup**, create a new key, **Save**, paste, then **Export** to every guild. The addons move to the new channel on their own; the old one stays open 10 minutes for the switch.
- **A member leaves the guild:** they can't read the Guild Info any more, but they may still have the key (their addon saved it). If they leave on bad terms, change the key (above); otherwise there's nothing to do.

## Guild relay {#relay}

Members without La Taverne can't share their guild chat themselves. A La Taverne player of the guild does it for them, picked on its own (in a city first, never in a dungeon or raid). It also passes on the map positions of members who share them through OpenMap. Nothing is written in the real guild chat.

- **On by default**, with two boxes: **Guild chat** and **OpenMap positions**. To turn one off for the whole guild: **Setup**, **Guild relay**, untick it, **Save**, then paste into the Guild Info.
- Each player can also stop helping in **Options > General**.
- The Alliance tab shows who relays for each guild.

## Moving from GuildUnion {#guildunion}

- **Import > From GuildUnion** takes GuildUnion's guilds and tags (its `GU:` lines in the Guild Info). Add the key, **Save**, and paste: both addons' lines fit side by side in the Guild Info.
- **While both addons are installed** on a player's game, only one should share guild chat, or allied lines show twice. In La Taverne, the switch is in **Options > Shared guild chat** (it only shows while GuildUnion is loaded).
- Once everyone has La Taverne, your members can uninstall GuildUnion, and you can remove its `GU:` lines from the Guild Info.

## Telling your members {#announce}

A message to copy into your Discord or message of the day:

<div class="panel" markdown="1">
The guild now uses **La Taverne**: shared guild chat with our allied guilds, group finder, who's available, map and professions. Install it with CurseForge or WowUp, and read the guide: https://lataverne.oylex.com/en/
</div>

## If it doesn't work {#troubleshooting}

<details class="faq panel" markdown="1"><summary>An allied guild is missing from the Alliance tab, or nobody of it ever shows</summary><div markdown="1">

- Does its Guild Info have the `LT:` lines? An officer may have forgotten to paste the text after **Save**.
- Do both guilds have **the same key** and **the same guild list** (each one lists itself too)? Simplest: export again from one guild and import into the other.
- Is the guild's name typed exactly as in the game?
- At least one player of that guild must be online with La Taverne.
</div></details>

<details class="faq panel" markdown="1"><summary>Allied lines show twice</summary><div markdown="1">

GuildUnion is still installed and shares guild chat too. Turn sharing off in one of the two (see [GuildUnion](#guildunion)).
</div></details>

<details class="faq panel" markdown="1"><summary>An allied player is marked "(not checked yet)"</summary><div markdown="1">

Nobody of their guild is online to confirm they belong to it. It sorts itself out when one of their guildmates logs in. To check right away: Alliance tab, right-click the player, **Check with /who**.
</div></details>

<details class="faq panel" markdown="1"><summary>The text is too long for the Guild Info</summary><div markdown="1">

The game's limit is 500 characters. Shorten your own text, or the tags. The `LT:` lines are already short.
</div></details>

Another problem? See [Help](help.html), or open an [issue on GitHub]({{ISSUES}}).
