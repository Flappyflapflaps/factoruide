# OneKey Rotations

One key, one spell per press. Made for WoW Forever.

## Install

Copy the `OneKey` folder into `World of Warcraft\_forever_\Interface\AddOns` and restart the game (or `/reload`).

## Use

1. Type `/onekey` (or `/1k`). The window lists your class's rotations. A priest gets three ready-made ones:
   - **Shadow levelling**: Shadow Word: Pain, Devouring Plague, Mind Blast once per target, then Mind Flay.
   - **Shadow shield pull**: Power Word: Shield on yourself first, then the same.
   - **Priest before 20**: Shadow Word: Pain, Mind Blast, then Smite.
2. Pick one and press **Put it on my bar**, then click any action bar slot (Dominos or Blizzard's).
3. Bind that slot's key the way you normally do (Dominos: `/kb`, hover the slot, press the key).
4. Keep pressing that key in a fight.

## What it does on each press

- Casts **one** spell (the game's rule) and moves to the next one.
- "Start each fight with" spells run once per target, in order. Then "Then keep casting" repeats.
- If a spell is on cooldown, the last "keep casting" spell (Mind Flay) is cast on the same press instead.
- Pressing while Mind Flay (or any channel) is going does nothing, so the channel is never cut short.
- Starts again from the top when your target dies, when you drop it, and when combat ends.
- Holding **Alt** and pressing casts the "Hold Alt" spell (the wand) instead. Change the key in the window (Alt, Ctrl, Shift or Off). Pressing it again while wanding stops the wand (the game's own toggle).
- Spells you have not learnt yet are skipped (shown grey), and added by themselves when you learn them.
- "Pick the nearest enemy when I have no target" is on for the ready-made rotations.

## What it cannot do

- It cannot see debuffs or the target's health: the game does not let addons check them in a fight.
- Switching to another living target in the middle of a fight does not restart the list (the game gives no
  way to tell two living targets apart in a fight). `/onekey reset` restarts every list by hand out of combat.

## Commands

- `/onekey` or `/1k`: open or close the window.
- `/onekey reset`: start every rotation again from its first spell.
