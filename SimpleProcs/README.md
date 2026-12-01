# Simple Procs (WoW Forever)

Flashes a spell's icon when it becomes available, then fades it out.

## Install

1. Copy the whole `SimpleProcs` folder into `World of Warcraft\_forever_\Interface\AddOns\`
2. The result should be `...\AddOns\SimpleProcs\SimpleProcs.toc`
3. Close the game completely and start it again.

## Commands

| Command | What it does |
| --- | --- |
| `/simpleprocs` | Opens the settings |
| `/simpleprocs on` | Turns flashing on |
| `/simpleprocs off` | Turns flashing off |

## Using the settings

1. Click **Set My Character's Class**. Your class gets a gold outline.
2. Click a class and tick the spells you want to flash. **Test** previews a spell.
3. Tick **Move / resize the flash icon**. Drag the green box to move it, or drag
   its bottom-right corner to resize it. Untick the box (or close the window) to
   lock it. Nothing stays on screen until a proc happens.

Simple Procs always watches the spells for the class you are playing.

## What can flash

| Class | Options |
| --- | --- |
| Warrior | Overpower (optionally in any stance), Revenge, Execute, Victory Rush |
| Paladin | Hammer of Wrath, Exorcism (off by default) |
| Hunter | Mongoose Bite, Counterattack |
| Rogue | Riposte, Ambush without Stealth (Cutthroat) |
| Priest | Only spells the game itself highlights |
| Shaman | Instant Lightning Bolt (Maelstrom Weapon), Clearcasting |
| Mage | Clearcasting, Missile Barrage, Instant Pyroblast |
| Warlock | Instant Shadow Bolt (Shadow Trance), faster Soul Fire (Decimation) |
| Druid | Clearcasting (Omen of Clarity) |

Every class also has **Other spells the game highlights**.

## Good to know

- WoW Forever hides the combat log and combat buffs from addons. Simple Procs
  instead watches whether a spell becomes usable, free or instant.
- Abilities such as Revenge or Execute flash when you can actually press them, so
  you need enough rage, energy or mana, and the ability must be off cooldown.
- Clearcasting is noticed when a listed spell becomes free: Fireball, Frostbolt
  or Fire Blast (Mage), any Shock (Shaman), Wrath, Healing Touch or Moonfire
  (Druid).
- Instant Lightning Bolt needs the Maelstrom Weapon talent at full rank.
- Exorcism's target check does not work in dungeons or raids.

## Changing the spell list

Abilities are listed in `Spells.lua`.
