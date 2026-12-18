# OneKey Rotations

One key, one spell per press. Made for WoW Forever. You build a rotation by dragging spells into
squares, then put it on any action bar (Dominos too).

## Install

Copy the `OneKey` folder into `World of Warcraft\_forever_\Interface\AddOns`, then close the game
completely and start it again (a reload is not enough the first time: the window's font is a new file).

## Use

1. Type `/onekey` (or `/1k`). Your rotations are listed on the left. A priest gets four ready-made:
   - **Shadow levelling**: Shadow Word: Pain, Devouring Plague and Mind Blast once per target, then Mind Flay.
   - **Shadow shield pull**: Power Word: Shield on yourself first, then the same.
   - **Priest before 20**: Shadow Word: Pain and Mind Blast, then Smite.
   - **Cooldowns**: one button for Mind Blast, Devouring Plague and Vampiric Embrace, whichever is ready.

   A hunter gets **Hunter levelling**: Hunter's Mark and Serpent Sting once per target, then on every
   press Arcane Shot when it is ready, Auto Shot (written `!Auto Shot`, so spamming the key never switches
   it off) and Raptor Strike, which only goes off when the mob is in melee range. Hold Alt and press for
   Wing Clip (from level 12). The red "Out of range" text from Raptor Strike at range is hidden by the
   tick box **Hide the "not ready yet" voice and red text**.
2. Open your spellbook and drag spells into the squares:
   - **1. New target**: each of these is cast once on every new target, as soon as it is ready.
   - **2. Then**: the main row. Choose **In order** or **Best available** at the top right.
   - **3. Hold Alt and press for**: one spell on the held key, usually the wand.
3. Drag a square to move it. Right-click it, or drag it out of the window, to remove it.
4. Press **Put it on my bar**, then click any action bar slot (the game's bars or Dominos). Bind that
   slot's key as you normally do (Dominos: `/kb`, hover the slot, press the key). Keep pressing that
   key in a fight. The first line of **Checks** says which key presses the rotation and how many of
   your presses arrived.

## How the key reaches the rotation

- WoW Forever does not let a macro on a bar press a hidden button that casts. So the bar button is only
  the picture: OneKey points every key bound to that bar button straight at the rotation, and makes the
  bar button press the rotation when you click it with the mouse. This happens by itself, out of combat,
  whenever you move the macro or change a key.
- Take the macro off the bar and the key goes back to what it was.
- A bar addon OneKey cannot read (it reads the game's own bars and Dominos)? Give the rotation a key of
  its own: open `/onekey`, click the rotation, then type `/onekey key F` (any key; `/onekey key none`
  takes it away).
- If Checks says presses arrive but no spell follows, and you had an enemy in range, press
  **Try other way** there: your macros are then run by name instead of as written-out lines.

## In order or Best available

- **In order**: the second row is cast in order, round and round. It only moves on when a spell really
  goes off, so pressing fast does not skip anything. While the spell in turn is not ready, the last spell
  of the row is cast instead.
- **Best available**: every press casts the first spell of the row that is ready. A spell on cooldown, out
  of range or not learnt is passed over on the same press. Good for a few cooldown spells on one button.

## The picture on the bar

- The bar button shows the spell the next press will try, and changes as the rotation moves on.
  Hold Alt and it shows the wand.
- Before the first press it shows the first spell a new target gets.
- For one of your own macros it shows the spell that macro casts (what its `#showtooltip` line names,
  else its first `/cast` line). A macro with no spell in it (only `/use 13`, say) has no picture.

## Your own macros in a rotation

- Drag a macro from the macro window (`/macro`) into the second row. The square always runs that macro's
  current text (its lines are written into the press; a very long macro is run by its name).
- Or press **+ Macro lines** and type commands (for example `/use 13`).
- Macros go in the second row only: the game cannot limit a macro to once per target.
- Still one spell per press: after a spell goes off, the rest of that press cannot cast.
- **A row of macros: use In order.** Each press then runs the next macro, round and round, and the bar
  button shows which spell comes next. The game cannot tell whether a macro cast, so a press made while
  a spell is still casting moves on without it: press once per spell and watch the bar button.
- Best available cannot see inside a macro: every press tries the first macro again, so the ones after
  it rarely get a turn. The Checks box offers **Cycle them** when it sees this.
- Mouseover macros work: with no target, an enemy under the mouse keeps the rotation going.
- A rotation's own "1K" macro cannot go inside a rotation.

## What it does for you

- Pressing while Mind Flay (or any channel) is going does nothing, so the channel is never cut short.
- The opener starts again on every new target, also when you switch between two living enemies.
- Spells you have not learnt yet are skipped (red outline) and join in by themselves when you learn them.
- **What each press does** says, in plain words, what the rotation will do.
- **Checks** points out likely mistakes (a spell with no cooldown blocking a Best available row, the wand
  inside a rotation, a spell in a row twice, a deleted macro) and offers a one-press fix where it can.

## What it cannot do

- It cannot see debuffs, cooldowns or health during a fight: the game does not let addons act on them.
  "Best available" works because the game itself refuses a spell that is not ready.
- A spell with no cooldown is always "ready". Put such a spell in the top row (once per target) or last.
- "Once per target" means once: on a very long fight, re-cast a damage-over-time spell by hand.

## Commands

- `/onekey` or `/1k`: open or close the window.
- `/onekey macros`: write your class's macro sheet and put its rotation on your key (`/onekey macros undo`
  puts everything back).
- `/onekey reset`: start every rotation again from its first square (out of combat).
- `/onekey key F`: give the rotation open in the window its own key (`/onekey key F shadow levelling`
  names it; `/onekey key none` takes the key away).

## Spells that switch on and off

- Auto Shot, the wand (Shoot) and Attack switch off when pressed again. Put a `!` in front of the name
  (type `!Auto Shot` in a row's box) and every press only ever switches it on. As the last square of an
  In order row it goes on every press, after the spell in turn. Checks offers **Keep it on** when it
  sees plain Auto Shot in a row.

## Changes

- **0.5.1**: Hunter levelling now also casts Serpent Sting once per target and Raptor Strike whenever the
  mob is in melee range (Best available: every press tries Arcane Shot, Auto Shot, Raptor Strike). Alt is
  Wing Clip. The 0.5.0 hunter rotations are updated by themselves unless you changed them; **Hunter with
  Sting** becomes the same as Hunter levelling, so one can be deleted.
- **0.5.0**: ready-made hunter rotations (**Hunter levelling**, **Hunter with Sting**). A spell name can
  start with `!` to keep it switched on (`!Auto Shot`); Checks offers that for plain Auto Shot.
- **0.4.0**: the level 60 Shadow sheet is built in. Two new ready-made rotations: **Shadow Solo 60**
  (Shadow Word: Pain, then six Mind Flays; Alt = wand) and **Shadow Raid 60** (Mind Blast, Mind Flay,
  Mind Flay; Pain, Plague, Death and Embrace by hand; never picks a target). A priest of level 40 or more
  gets the sheet's 21 macros written by OneKey a few seconds after logging in (once per character, never
  in combat): macros of the same name get the new text, missing ones are made, the heals drop Shadowform
  first. Shadow Solo 60 then takes the bar slots where Shadow levelling's macro sat, so the same keys
  press it. `/onekey macros` does it again; `/onekey macros undo` puts your old texts and bar back.
- **0.3.2**: the rotation's first spell is loaded on its button before you press, so a press casts
  even if the part that picks each press does not run. The game's red error text and "not ready"
  voice are back on (once) while OneKey is being tested on WoW Forever, because they say why a press
  did not cast; the tick box in the window hides them again.
- **0.3.1**: OneKey keeps a record of the last ten times you played in its saved file: for each
  rotation, which keys and bar button reach it, how many presses arrived, how many casts followed and
  which spells, plus anything the game refused or any OneKey error. Nothing changes on screen; it lets
  a check afterwards say whether the key works without you looking at the window.
- **0.3.0**: fixes "I press the button and nothing casts" on WoW Forever. The game refuses a bar macro
  that presses a hidden button, which is how every earlier version was wired. The key bound to the bar
  button now goes straight to the rotation, the bar button presses it on a mouse click, and a macro in
  a square is written into the press instead of going through a second hidden button. Checks shows the
  key and counts presses and casts. A top row too long for one press is cast strictly in order instead
  of through a second button. New: `/onekey key`.
- **0.2.1**: the bar button shows the spell the next press will cast (it showed a question mark for a
  rotation made of macros). A Best available row holding nothing but macros is switched to In order,
  once, so it cycles one macro per press. Mouseover macros cycle without a target. Every rotation
  starts from its first square when combat ends. The Delete button's label fits.
- **0.2.0**: drag-in squares, Best available, your own macros in a rotation, the new look, Checks.

The window's heavy font is Inter Display Black (SIL Open Font License, see `Media/OneKeyHeavy-LICENSE.txt`).
