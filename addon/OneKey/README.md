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
2. Open your spellbook and drag spells into the squares:
   - **1. New target**: each of these is cast once on every new target, as soon as it is ready.
   - **2. Then**: the main row. Choose **In order** or **Best available** at the top right.
   - **3. Hold Alt and press for**: one spell on the held key, usually the wand.
3. Drag a square to move it. Right-click it, or drag it out of the window, to remove it.
4. Press **Put it on my bar**, then click any action bar slot. Bind that slot's key as you normally do
   (Dominos: `/kb`, hover the slot, press the key). Keep pressing that key in a fight.

## In order or Best available

- **In order**: the second row is cast in order, round and round. It only moves on when a spell really
  goes off, so pressing fast does not skip anything. While the spell in turn is not ready, the last spell
  of the row is cast instead.
- **Best available**: every press casts the first spell of the row that is ready. A spell on cooldown, out
  of range or not learnt is passed over on the same press. Good for a few cooldown spells on one button.

## Your own macros in a rotation

- Drag a macro from the macro window (`/macro`) into the second row. The square always runs that macro's
  current text.
- Or press **+ Macro lines** and type commands (for example `/use 13`).
- Macros go in the second row only: the game cannot limit a macro to once per target.
- Still one spell per press: after a spell goes off, the rest of that press cannot cast.
- With a macro in an In order row the game cannot tell whether it cast, so each press moves to the next
  square (pressing very fast can then skip one).
- `#showtooltip` lines do nothing inside a rotation. A rotation's own "1K" macro cannot go inside a rotation.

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
- `/onekey reset`: start every rotation again from its first square (out of combat).

The window's heavy font is Inter Display Black (SIL Open Font License, see `Media/OneKeyHeavy-LICENSE.txt`).
