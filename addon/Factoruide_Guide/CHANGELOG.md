# Factoruide Guide

What changes for players in each version of this addon, shown on its CurseForge and Wago pages.
Same rules as the app's CHANGELOG.md: one short line per change, what the player sees. New lines go
under Unreleased; `scripts/release.sh` gives them the release's version.

## Unreleased

- Action bar and minimap style (on by default, Immersion in the options): the game's own action buttons become rounded smoked glass slots with an ember rim, on a glass panel behind the two bottom bars, with a thin amber XP bar under them (rested XP in blue, numbers on hover); the minimap becomes a translucent parchment globe with a thin gold ring, the time above it (click: clock, right click: calendar), the zone's name below and its buttons as gold coins on the left. Bars and minimap stay where Edit Mode puts them and keep everything they do; left alone when ElvUI, Bartender4, ClassicUI, SexyMap or BasicMinimap draw them. `/fg check` says what it found.
- With the Factoruide_Ready addon loaded before this one (the game does not always load it after), the addon no longer stops half way at the start: the guide list in the options and the ready-made guide work again ("Options.lua: attempt to call a nil value" at login).
- Dungeon prep: when a dungeon of the guide comes near, the chat lists the quests to have in your log going in (in it already, to pick up first and from whom, or starting inside), with its level and time. `/fg dungeon` shows it at any time, and `/fg lfg` writes a group message ("LF4M The Deadmines, level 18, quests: ...") in the chat's input line, for you to send with Enter. On by default (Advice).
- `/fg check`: a self-check of what the addon sees in this game client, a line each, ok or to look at: the client's version, the guide followed and where it comes from, your position on the map, the XP buff spells and items it knows by number, your auras now with their numbers, the quest log, the add-ons it works with and the errors counted. The report is kept in the SavedVariables to send along with a problem.
- The addons also load on the next WoW Forever client version (interface 16002), so that launch day does not need "Load out of date AddOns".
- Re-plan from here: when your XP gets ahead of the guide or behind it by more than half a level (more mobs killed on the way than planned, deaths, a dungeon), or you stay far from the next step for two minutes, a bar on the guide offers to re-plan. The guide then picks up at the best step for your level and where you stand, leaving out what is no longer worth it (kept chains, class quests, planned rewards and training stay). `/fg replan` at any time, `/fg replan undo` to put the steps back, a key binding too. The gap and an automatic mode are in the options (Advice).
- With the Factoruide app open, "Re-plan + app" also has it compute the whole route again from your character in the background: the app says when it is ready, and the next /reload follows it.
- The addon counts where your XP comes from at each level: quests, the guide's quest mobs, mobs killed off the guide and the rest, and compares the kills off the guide with what the guide planned (`/fg xp`, or the "XP sources" key binding).
- With the new Factoruide_Ready addon installed, a character with no guide of its own follows the ready-made guide of its race and class: no app needed. A guide made in the app for it still comes first.
- A step's tooltip says why it is in the guide: the XP its quest gives, the reward planned for you, the quests it opens, or what a trainer, flight, inn or grind step is for.
- A step killing mobs below your level shows the XP each kill gives against a mob of your level ("65% XP" in green, "0% XP" in grey once they give none), with WoW Forever's lower XP for such mobs.
- Off the guide's planned walk (after a death, a detour or a hearth), the compass and the 3D arrow lead you back to the walk a bit ahead of where it is closest, up to 1000 yards away, instead of straight at the step across the ground the walk goes round; close to the step, they still go straight to it.
- Gear advice follows your talents: a balance or restoration druid, an elemental or restoration shaman, a holy or protection paladin, a holy or discipline priest and a protection warrior are told about the gear their spec wants (intellect, spell damage, healing, mana or stamina), not the leveling spec's; a reward the guide picked for another spec is no longer chosen for you.
- Logging out away from an inn or a city warns that it banks no rested XP and points the compass at the closest innkeeper (Advice, "Rested XP reminder at logout").
- WoW Forever: after a fight, a reminder of each XP bonus you are missing (Well Fed from cooked food, your Cozy Sleeping Bag when ready, a leatherworker's Camp Tent), at most every 10 minutes each (Advice, "Reminder of missing XP buffs").
- WoW Forever: a guide that counts on Well Fed or the Sleeping Bag warns about them itself, so the "Reminder of missing XP buffs" no longer repeats those two for it (it still covers the Camp Tent, and the buffs of guides that don't count on them). Forever's own Well Fed XP aura is recognised.
- WoW Forever: at your first Legacy point (level 25), the Legacy perks that save the most leveling time, best first, in the chat; again any time with a button in the options (Advice, "Legacy perk advice").

## 0.19.0 (2026-11-12)

- Steps show how their quest is taken or their objective done, and a yellow, orange or red mark when a note tells more about the quest; the step's tooltip lists the notes.
- A quest handed in far ahead of the guide no longer marks the merchants, trainers and flight masters before it as visited.

## 0.18.0 (2026-11-10)

- No more blocked-action errors from the quest panel during a fight; its layout catches up afterwards.
- Guides pasted on Windows no longer fail to import on large numbers.

## 0.17.0 (2026-11-09)

- An objective guide done below the level its quests ask says so on the current step until you reach it.
- World map pins and the walk's dots keep their size on a map enlarged by another addon.

## 0.16.0 (2026-11-07)

- WoW Forever: no more "ADDON_ACTION_BLOCKED: SetPassThroughButtons" message when the world map is open during a fight.
- A dungeon's quests show together until each is done, even after leaving it; "Skip the dungeon" leaves the ones not finished aside.
- WoW Forever: the Sleeping Bag XP reminder starts after its reward quest is completed.

## 0.15.0 (2026-11-01)

- Two flights in a row: taking the first no longer counts the next one as done; each is done by its own take-off.
- Group guides: quest XP counts each player's own reward, including its Sleeping Bag bonus.
- WoW Forever: a guide made with the food or Sleeping Bag XP bonus warns when that buff is missing (out of combat, at most every ten minutes).
- Logging in (or reloading) puts the guide back on the step you were on, instead of the first step the game cannot tell is done (GitHub #81).
- The addon's separators are a bullet (•), which every client font has: the dot they used was a missing glyph in Russian (GitHub #78).
- Death skip steps: done once back at the spirit healer.
- A quest that needs a number of other quests done (ten library books) is offered once enough of them are.
- Group guides: each player follows its own profession curve.
- Group guides made for characters the app had no profile of: the addon finds yours by race and class; when several match, choose yours in /fg, Guides ("Player: …").
- The wind guide (a gust of wind towards the step instead of the compass) is gone, with its settings and key binding; the compass stays.
- Objectives done in the same area (mobs next to each other) are shown together in Now, and a level checkpoint between them no longer cuts them apart: it comes after them (GitHub #41).
- Merchant, trainer, flight master and inn steps before the last quest you handed in are done on their own when a guide is loaded or reset, instead of each needing a right click.
- The 3D arrow next to the compass has its own size (a setting, or Ctrl + mouse wheel over it), can turn green, yellow or red as you head towards or away from the step, shows how to move it on mouse-over, and can be put back in its place from the options.

## 0.14.0 (2026-10-20)

- The guide's XP bars show a hollow gold box over the XP the current steps give, from where the guide expects you before them to after them.
- In the game's addon list, the Factoruide addons are under Quests, with their own icon, Guide and Data grouped under Profile.
- The full and minimal guides each keep their own layout: moving or resizing the quest panel or the compass in one mode no longer changes the other.
- No mark on the game's XP bar any more, and the game's XP tooltip is back: the guide's own XP bar shows where you should be (GitHub #36).
- A step to sell your loot at a vendor on the way, ticked when the merchant's window opens.
- A kind of step this version does not know yet (a guide from a newer app) is shown and passed on its own.

## 0.13.0 (2026-10-19)

- First version on CurseForge and Wago: the guide made in the Factoruide app, its compass, quest automation and fast loot. Needs Factoruide Profile.
