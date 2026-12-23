# Changelog

## 0.9.0-alpha

### New window
- The main window is now a compact character sheet, in both styles (WoW and Modern): boss scene on top, then the challenge button, click, mana and spells, then your lists.
- The eight tabs are icons on the right edge, with their name in the tooltip. They stay on screen when the window is against the right side.
- Boss fights now happen inside the window: weak points, timer and casts replace the separate boss window.
- The best purchase is the first line of the list. Click buys the advised amount, Shift+click 10, Ctrl+click 1.
- A thin line shows progress to the next milestone of each building.
- New guided tutorial: 16 short steps shown on the real window, the first time a new player opens it. Skip it any time, replay it from the settings or with /ff tuto. It never buys or starts anything.
- Boss models are framed from their real size: no more camera stuck inside Onyxia, Ragnaros or C'Thun, no more tiny Ragnaros. C'Thun now shows its eye. Bosses missing from the game client show their icon.
- Your portrait has a frame, with your mount and pet beside it and active bonuses above it. A soft dark fade keeps boss and mob names readable.
- Confirmations (Titans' Favor, Ascension, language) are asked inside the window.
- The window starts at its new default size; its position is kept.
- Fixed: the tooltip of a shop upgrade that raises production could cause a Lua error.

### Help and advice
- Minimap button: a quiet glow when something worthwhile is waiting (a big purchase, a boss to fight yourself, a rewarding Titans' Favor), with a short "To do" list in the tooltip. No sound, no chat message, no animation. Can be turned off in the settings.
- When the garrison is stuck on a boss, the window now says why: its damage, the damage needed, and the best purchase to get closer. You can still fight the boss yourself.
- Opening the window after at least 10 minutes away shows one summary: gold earned (offline gold included), bosses beaten and zone reached.
- A gear button next to the close button opens the settings. Right-clicking the speaker still works.

No balance change. Your save carries over as is. Close WoW completely before updating: this version adds new files.

## 0.8.3-alpha

### Fixed (Retail)
- Druids in travel, flight or aquatic form now get the mount bonus while moving, like on a mount.
- Dracthyr using Soar also get the mount bonus (not yet tested in game).
- The click spell icon now reads your specialization through the newer game function, with the old one and your class icon as fallbacks.
- Taxi and mount checks no longer risk a Lua error if the game hides a value from addons.

Nothing changes on WoW Forever. Your save carries over as is.

## 0.8.2-alpha

### Changed
- New logo: the grumpy winged anvil, on the minimap button, its tooltip, the addon list, the title bar and the settings panel.

Restart the game completely after updating: `/reload` does not load the new images.

## 0.8.1-alpha

### Changed
- Your garrison now defeats easy bosses on its own while the window is closed. Whether it can win is judged on the boss's normal health. Before, the check used the raised health of the fights you play yourself, so the garrison never won.
- It stops at the first boss that is too strong for it, and every zone still needs its 100 mobs first.
- Bosses you fight yourself are unchanged: same health, same timer, same rewards.
- One message tells you which boss your garrison defeated and which zone you reached.

### Fixed
- If the boss window was hidden while the boss death animation was playing (entering combat, hiding the interface), it might not open again until a reload.

### Progress log
- Boss entries now say who fought: the garrison, you, or nobody (no weak spot hit).

Your save carries over as is.

## 0.8.0-alpha

### Added
- Full English interface. The addon follows the language of your game client (English or French).
