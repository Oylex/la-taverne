---
title: What's new – La Taverne
description: Release notes of La Taverne's latest versions for WoW Forever.
---

# What's new

What changed in La Taverne's latest versions. Older ones are on [CurseForge]({{CURSEFORGE}}/files).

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

<section class="release panel" markdown="1">

## La Taverne 1.6.0 {#v1-6-0}

<p class="date">2026-12-02</p>

### New
- **Activities:** groups that aren't dungeons. When creating a group, pick **Dungeon** or **Activity**: an activity has a type (Quests, World boss, Farm, PvP, Other) with its icon, a title, a zone if you like, and any size from 2 to 40 (above 5, a raid). "Other (see note)" is now the Other activity. Players on 1.4.0 or 1.5.0 see activities as "Other (see note)" with their title.
- **Zone calls:** ask for help where you are: **Help: hard quest / elite**, **Help: under attack (PvP)**, **Campfire / buffs** or **Looking for a quest partner**. Make one from the round button on the map, the lynx tab's menu, the minimap button's menu, a key binding or `/taverne call`. Your guild and the allied guilds see an icon on your dot (hover for the call, click to whisper you); players in that zone get a chat line with a [Map] link. A call ends after 3 or 10 minutes, when you cancel it, or when you leave the zone. To skip the chat lines: **Options > Alerts**.
- **Professions:** under the recipe picked, its reagents: how many your bags hold over how many it needs (green when you have enough; every quality of a reagent counts). Hover one for the item, shift-click to link it. The recipe tooltips list them too. Whisper says you have the materials when your bags hold them all. Thanks to Flisher.
- **Alliance:** check a player with the game's /who, proof no player can fake. Right-click a player for **Check with /who**; an allied relay not checked yet gets a **Check identity** button. Thanks to Flisher.
- **Recruiting from an alt outside the alliance:** a character with no guild (or in a guild outside the alliance) can look for a recruiter of an allied guild, using the alliance another character of yours saw (same realm and faction, in the last 14 days). It only listens, then you whisper the recruiter. A request can be stopped from any character (also `/taverne recruit stop`).

### Changes
- Group list: the filters always show, on two lines: **All / Dungeons / Activities** with one menu of dungeons or activity types, then **Needs one of my roles**, **At my level**, **In my zone** (activities) and **Reset**. The Filters button is gone.
- Create form: the size is in the Looking for row (arrows, Shift for 5 at a time, the mouse wheel, or typed); "Default" is now **Recommended roles**. The zone field suggests zones with their level range.
- **Options > Alerts:** **Tell me about new activities**: all, only in my zone, or none.
- Recruiting: while you're available to recruit, you see yourself in **Recruiting now**, marked "(you)". "Looking for a guild" is now **Looking for a recruiter**.
- La Taverne's hidden channels no longer take /1 after a loading screen: they move after the game's channels (General stays /1), each channel keeping its colour.
- Map: **Flash my group** sits in the corner when there's no zone call button.

### Fixes
- No more errors in boss fights from allied guild chat lines ("secret string value", execution tainted by La Taverne).
- An allied chat line with several recipe or item links was cut off and showed codes at the end.
- Allied chat lines go through spam filter addons like guild lines do, and look like guild lines with chat addons that replace the game's chat.
- No more "joined channel" or "left channel" lines for La Taverne's hidden channels.
- Guild relay: a relay the allied guilds didn't hear kept the job; its guildmates now tell it, and it hands over.

</section>
