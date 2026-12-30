---
title: What's new – La Taverne
description: Release notes of La Taverne's latest versions for WoW Forever.
---

# What's new

What changed in La Taverne's latest versions. Older ones are on [CurseForge]({{CURSEFORGE}}/files).

<section class="release panel" markdown="1">

## La Taverne 2.0.0 {#v2-0-0}

<p class="date">2026-12-29</p>

### New
- **Group finder:** one tab replaces Groups, Availability and Zone. Groups looking for players, players looking for a group and zone calls are in one list, with one set of filters. **Create a group** and **I'm available** are at the top.
- **Quick calls:** three round buttons (help, under attack, campfire) call the players in your zone in one click; right-click for how long. Also in the minimap button's menu. They replace the map's zone call button and its key binding.
- **Join a zone call:** asks its player to invite you, useful when you're on another layer and don't see their campfire.
- **Available where you are:** for quests, farming or PvP in the zone you're in. Your dot on the map shows it, and players there get one chat line. It replaces the quest partner call.
- **Favorites and personal notes:** right-click a player. A star and a bubble show after their name; favorites come first in the Alliance tab, and show in the Group finder while they're online. Only you see them.
- **Also in your zone:** at the end of the Group finder, the other players around you who share their position on the map. Favorites in your zone come first among your favorites.
- **Someone leaves your group during the run:** a small window asks whether to look for more players or remove the group.
- **Bosses killed:** groups in progress show how far they are ("3/8 bosses").
- **Turn off what you don't use:** each part of La Taverne has its box in Options.
- For addon authors: other addons can add their own modules to La Taverne (MODULES.md on GitHub).

### Changes
- **Alliance** tab: every player in one list, with a search, a guild filter and a sort.
- **Options:** a list of pages on the left, one page at a time. Your settings are kept.
- **Professions:** answers on one line, in three parts; the page opens on your last searches, and shows your own skill.
- **Recruiting:** recruiting for your guild first, then each guild with its recruiters online and where they are (their zone, in a dungeon or in a raid). **Explain in guild chat** tells those who ask how to find one, once per 10 minutes for the whole alliance, in the alliance's language (Setup; French by default). When someone asks in chat, a line with a link offers to do it.
- **Auto-invite:** the time limit is beside Start, and a **Keyword sets** page shows every set. Its tab shows when its box is ticked in Options (it stays on if you showed it).
- Players look the same everywhere: class color, guild tag, one tooltip, one right-click menu.
- In a party, **I'm available** offers to post a group for your party.
- A zone call's **[Map]** link shows rings around the call on the map.
- Shared guild chat: allied lines that arrive late can be left out (Options).
- **Stratholme:** the two sides are now named **Living** and **Undead**; the entrance shows in the tooltip.
- The error report becomes the **Debug report**: one text with everything useful about a problem.

### Fixes
- Planned groups: allied guilds could miss an update when several players logged in at once.
- Planned groups: about half as many messages when someone logs in, in a big guild.
- Allied chat: lines from members without La Taverne arrive sooner when the alliance channel is busy, and the time a line was typed only shows when it's over a minute late.
- Shared guild chat: a line typed during a boss fight showed a second time after the fight.
- Auto-invite: a `+1` typed during a boss fight and received long after no longer invites anyone; the page lost clicks while the party was full.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.9.0 {#v1-9-0}

<p class="date">2026-12-13</p>

### New
- **Join request card:** when someone asks to join your group, a small card on screen says who (class, level, roles, new player), with **Accept**, **Decline** and **View**. It can be dragged, waits for the end of a fight, and can be turned off in **Options > Alerts**.
- **A note with your request:** Shift-click **Join** to add a short note for the leader. They see it on the card, in chat and in My group (the leader needs 1.9.0).

### Changes
- **Join** with no role ticked now asks which one, and ticks it for you.
- Joining another group, or accepting an invitation, while your own group only has players invited or asking: La Taverne offers to remove yours and goes on, instead of asking you to remove it first.
- **Planned** groups unfold by themselves when one starts within the hour, and the top of the Groups tab says how many are planned.

### Fixes
- Accepting a request when your group was already full, or when you were no longer the party leader, told the player to wait for an invite that couldn't work. It's now refused, with the reason.
- A planned group's page: "Nobody has signed up yet." was drawn over the leader's own row.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.8.0 {#v1-8-0}

<p class="date">2026-12-10</p>

### New
- **Zone tab:** zone calls now have a tab of their own, not just the map button. It lists who from your guild and the allied guilds is in your zone, their calls first, with **Whisper** on each, and your own call marked **Your call**. Make a call in a click with the quick calls, add a short note, choose how long it lasts, or **Cancel my call**. The map's round button, the minimap button's menu and the key binding open it.
- **Professions:** pick a profession to browse its recipes (with a filter), or search every recipe as before. **Who has it?** at the top of each profession asks your guild and the allied guilds who has it, with their skill. A recipe picked shows the item it makes, its reagents with how many you have (your bank's count too, once you've opened it), then **Search**.
- **Recipe names in English and French:** with the Options setting for names in the other language, recipes show both names and can be searched by either. On a French client, the English names are on by default.
- **Answers kept:** the last answers for each recipe and profession stay for a week, dimmed, until you search again. Answers to other players' searches are kept too. A guildmate back online can be whispered from them.
- In the answers: a green flag for players **Available to help**, an icon when only another of their characters knows the recipe (its tooltip names them), and a check in the list on recipes you or your alts know.
- **First-time tutorial:** a few short steps the first time the window opens: creating a group, being available, zone calls, professions. Clicking elsewhere pauses it until the window opens again. **Reset the tutorial** in Options shows it again.
- **Potential candidates:** the create form shows how many players online are near the dungeon's levels (5 either side; raids: level 60; battlegrounds: their own levels; activities: players in that zone at its levels).

### Changes
- Group list: a planned group's time and a group's note each have their own line. Planned groups show their role mix, their backups and a red **?** with the players still waiting for an answer (the 2/40 count is gone).
- Side tabs: **Recruiting**, **Alliance**, **Setup** and **Options** are at the bottom; **Professions** is under **Zone**.
- The **Auto-invite** tab is hidden unless you tick **Show the Auto-invite tab** in Options. It still shows while auto-invite runs, and its **[View]** link in chat still opens it.
- **Search** greyed out says why in its tooltip (one search every 5 seconds).

### Fixes
- A crafted, epic or mount link in allied guild chat showed as codes instead of a link.
- Shift-clicking a rare or epic item into the Professions search left a code in the box and found nothing.
- Right after a login, clicking a profession sometimes did nothing.
- The map's call button closed La Taverne when it was open behind the map.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.7.0 {#v1-7-0}

<p class="date">2026-12-09</p>

### New
- **Planned groups:** plan a group for later. In the create form, choose **Later**, then **Once** or **Every week** (the days you tick), a day and a time, and **Plan group**. Players sign up with their roles; you accept them, decline them or put them in **Backup**, and can name a **Co-leader**. Changing the time or the dungeon asks the players again: they answer **I'm coming** or **Withdraw**. Players can say **I'll be late** or **I can't come**, and on a weekly group **Not this week**.
- **Reminders and start:** everyone signed up gets a chat line 10 minutes before and at the start. **Start now** (from 6 h before) lists the group and invites the accepted players. If the leader doesn't start it, an accepted player can **Take the lead**.
- Times show in your own game clock (realm or local time, 12 h or 24 h, as the game's clock is set), with the day and month.
- **Raids:** a new kind of group: Barrow Deeps (10), Hyjal Summit (20) and Onyxia's Lair (40), level 60. Post or plan them like a dungeon; Browse has a **Raids** filter.
- **Battlegrounds:** Warsong Gulch, Arathi Basin, Darkspear Islands and Alterac Valley, in groups of up to 5, from their first level. In the create form, Browse's filters and availability.
- **Available for more:** **I'm available** now covers dungeons, raids, battlegrounds and activities, each with **None**, **Any** (at your level) or a list, mixed as you like. Activities can name up to 5 zones. The form starts on **None** for every kind after a login, and a `/reload` keeps your availability. Players on 1.6.1 see raids or battlegrounds alone as Other (battlegrounds: PvP), not as any dungeon.
- **What's new:** after an update with big new features, a small window gives the headlines once. **What's new** in Options shows it again (also `/taverne whatsnew`); turn it off with **Show what's new after an update**, in Options or in the window.
- **Map:** zoomed out to Azeroth, the dots of both continents show together, each on its own continent. With MapWise, zooming out from a zone shows the dots of the whole continent and of the other one at once. Thanks to Flisher.

### Changes
- The available player's tooltip gives their level and their wishes by kind (dungeons, raids, battlegrounds, activities with their zones).
- Browse: **Your group** on your own group's row is a green button that opens **My group**.
- Dungeon lists open on the chosen dungeon, or the first one for your level.
- The create form's activity type starts empty, like the dungeon.
- The window is a bit taller.
- Minimap button: the guild relay lines in its tooltip only in **Advanced mode**; the map's dots switches leave its right-click menu (they're in Options and on the map).

### Fixes
- The folding headers (Groups, Availability, Alliance) sometimes missed a click.
- La Taverne's window opened for the first time from a link or a window (not the minimap button or the key) was empty.

</section>

<section class="release panel" markdown="1">

## La Taverne 1.6.1 {#v1-6-1}

<p class="date">2026-12-03</p>

### Changes
- Map: a zone call is now a ring around the player's dot, in the call's colour, with its icon as a badge on the ring. The icon no longer hides under the player's own icon.

</section>
