<p align="center">
  <img src="logo-512.png" alt="Fly & Forge" width="128" height="128">
</p>

<h1 align="center">Fly & Forge</h1>

<p align="center">
  <b>An idle garrison minigame inside World of Warcraft.</b><br>
  Your garrison produces gold while you fly, ride, queue, craft, fish, and even while you are logged out.
</p>

<p align="center">
  Retail (Midnight, 12.1.7) and WoW Forever (1.60.1) · <b>alpha 0.9.0</b> · English and French
</p>

![The two window styles, WoW and Modern](gallery/ff-1-window.png)

## What it is

Fly & Forge turns the dead time of an MMO into progress. Buy buildings that mint gold every second, let the addon multiply your production when you take a flight path, ride your mount or wait in a queue, beat raid bosses by clicking their weak points, loot gear, then prestige with the Favor of the Titans to start over stronger.

## Features

- **Garrison**: 8 buildings with tier milestones and level caps, character upgrades (click power, resource, crit, spells, weak points), a shop with dozens of upgrades, offline earnings
- **Dead time bonus**: flight path ×3, mount ×1.5, LFG or battleground queue ×2, crafting and fishing ×2
- **Combat**: endless zones (100 mobs, then a boss), 10 iconic bosses from Hogger to Deathwing, weak points with a 30-second timer, casts to interrupt, rare mobs, 4 spells and a class-themed click resource; while the window is closed, your garrison beats the bosses it is strong enough for
- **Mythic dungeons**: timed keys, weekly affixes, key upgrades (unlocked at zone 20)
- **Loot**: 14 equipment slots, 4 rarities, item levels, 6 sets with 2- and 4-piece bonuses, a 24-slot bag
- **Progression**: prestige for Titan Shards, 23 talents (War, Trade, Travel), harder NG+ cycles, Ascension relics, Paragon ranks, 37 achievements, a collection of mounts, pets and titles
- **Guided tutorial**: 16 short steps on the real window the first time you open it, `/ff tuto` to replay it
- **Comfort**: compact resizable window, scale, modern or WoW style, faction skins, minimap button, Addon Compartment entry, sound settings, hide in combat

## Installation

1. Download `FlyAndForge-0.9.0-alpha.zip` from the [Releases](../../releases) page.
2. Close WoW completely (also when updating: `/reload` does not load new images).
3. Extract the `FlyAndForge` folder into `World of Warcraft\_retail_\Interface\AddOns\` (Retail) or `World of Warcraft\_forever_\Interface\AddOns\` (WoW Forever).
   You should get `...\Interface\AddOns\FlyAndForge\FlyAndForge.toc` (not a doubled `FlyAndForge\FlyAndForge` folder).
4. Start the game, enable **Fly & Forge** in the AddOns list, then click the minimap button or type `/ff`.

## Commands

`/ff` or `/flyforge`

| Command | Effect |
|---|---|
| `/ff` | Open or close the window |
| `/ff help` | List all commands |
| `/ff tuto` | Replay the guided tutorial |
| `/ff stats` | Gold earned by source, bosses killed, prestiges |
| `/ff minimap` | Show or hide the minimap button |
| `/ff combat` | Hide the window in combat (toggle) |
| `/ff boss` | Challenge the zone boss (after 100 mobs) |
| `/ff autoboss` | Automatic boss at the 100th mob, garrison included (toggle) |
| `/ff mythic` | Start your mythic key, or show the current run |
| `/ff abandon` | Abandon the mythic run (key -1) |
| `/ff auto` | Toggle auto-buy (needs the Tireless Workers relic) |
| `/ff title` | Choose your displayed title |
| `/ff mute` or `/ffmute` | Mute or unmute all sound effects |
| `/ff sound` | Sound status and options |
| `/ff skin auto/alliance/horde/neutral` | Window skin |
| `/ff scale 0.8 … 1.2` | Window scale |
| `/ff style wow/modern` | Visual style (after `/reload`) |
| `/ff log` | Local progress log (`on`, `off`, `clear confirm`) |
| `/ff lang auto/fr/en` | Interface language (applied after `/reload`) |
| `/ff reset confirm` | Erase all progress (settings are kept) |

## Alpha status

Fly & Forge is in **alpha**. Balance changes often and progress may be reset between versions. Feedback is very welcome: open an issue and tell what felt too slow, too fast, confusing or buggy.

Everything is stored locally in SavedVariables (`FlyAndForgeDB`, `FlyAndForgeLog`). The addon sends nothing over the network.

## Screenshots

![Raid bosses](gallery/ff-2-bosses.png)

![Talents, gear and collection](gallery/ff-3-progress.png)

![Guided tutorial](gallery/ff-4-tutorial.png)

## More addons from the same author

- [Bag Rat](https://github.com/Blaeste/BagRat): bags, bank and inventory sorting, with quest items marked keep or toss.

## License

MIT © Blaeste
