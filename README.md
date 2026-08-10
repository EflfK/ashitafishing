# AshitaFishing

AshitaFishing is a small attended fishing control for Ashita v4 and
LuAshitacast. It does not automate fishing: every Cast click issues exactly one
`/fish` command.

## Behavior

- Fishing off: renders no persistent window. Use an AshitaBars button or
  `/afishing toggle` to equip the remembered setup and open the panel.
- Fishing on: displays a compact FFXI-style panel with `Fishing / On`, the
  latest catch and feeling icons, and `Cast` on top. Rod and Bait/Lure
  selectors sit directly below without duplicate labels or counts.
- Change a selector: immediately equips that owned item through `fishrod` or
  `fishbait`.
- Click `Cast`: issues one `/fish` command.
- While Fishing is on, AshitaBars temporarily shows `Cast` on Main button 2
  and binds `2` to it by default. The original button and bind return when
  Fishing is turned off.
- Click `Fishing On`: calls `fishoff`, restores normal LuAshitacast gear, and
  hides the window.
- Catch messages update the latest-catch tile with the caught item's real game
  icon. Hover it for the item name and description.
- Fishing feeling messages select a distinct colored status icon. Hover it for
  the exact message and a short, qualitative catch/tackle-risk explanation.
- A ferocious clamp message displays a red `M` monster icon and keeps it visible
  even if the game follows with a general difficulty feeling.
- Fishing skill gains update a thin progress strip. The whole-number level is
  read from the game; decimal progress is tracked from chat skill-up messages.
- Click `Local` to open a separate, automatically updating window of catches
  configured for the current zone. It shows fishing-area variants, fish skill
  caps, non-fish items, item icons, and the strongest configured bait affinity.
- Message tracking remains active when a replacement chat addon hides the
  original native line; injected display copies are ignored to prevent double
  counting.

The addon scans Inventory and Wardrobes 1-8. It defaults to Halcyon Rod and
Insect Ball when they are owned and no prior selection exists. Selection and
position, last catch/feeling, and tracked skill progress are stored in
`Ashita/config/addons/ashitafishing/state.lua`; active fishing mode always
starts off after addon load.

The decimal skill strip begins tracking with version 0.3.0. Ashita exposes the
current whole-number Fishing skill, but not the hidden decimal progress already
earned before the addon began observing skill-up messages.

## Local catch catalog

The `Local` button and `/afishing catches` toggle a separate zone window. Its
embedded catalog is generated from the public CatsEyeXI `base` branch fishing
SQL rather than retail wiki assumptions. The window is read-only and performs
no network requests in game.

Some zones have multiple fishing areas with different pools, so the table keeps
the server's area names instead of flattening them. `Cap` is the fish's skill
cap; `Item` and `Gil` are possible non-fish results. The bait column shows only
the strongest configured affinity and does not promise a bite or successful
catch. Regenerate `ashitafishing/data/catches.lua` after obtaining current
CatsEyeXI fishing SQL with:

```powershell
python .\scripts\generate_catch_data.py --input-dir <sql-directory> --output .\ashitafishing\data\catches.lua
```

## AshitaBars shortcut

Click `Cfg` while Fishing is on, or use `/afishing config`, to choose:

- `Button`: which Main Bar button temporarily displays `Cast`.
- `Hotkey`: the temporary digit, Ctrl+digit, Alt+digit, or Shift+digit bind.

Button position and hotkey are independent. For example, `Main button 5` with
hotkey `2` displays Cast in button 5 while pressing `2` activates it. This is a
runtime overlay only and never overwrites the saved AshitaBars profile or its
normal keybinds. Reloading AshitaBars requests the active state again from
AshitaFishing. The temporary button calls `/afishing cast`, which refuses to
cast unless fishing mode is currently on.

On first load, an existing AshitaBars `fishing_state.lua` selection is migrated
into the standalone state file.

## Commands

```text
/afishing toggle
/afishing on
/afishing off
/afishing cast
/afishing catches
/afishing config
/afishing button 1-10
/afishing bind 2
/afishing bind Ctrl+2
/afishing move
/afishing lock
/afishing reset
/afishing status
```

Use `/afishing move` to reveal a movable title-bar window even while fishing is
off, followed by `/afishing lock` to save and return to the active-only
frameless display. The default position is directly above a bottom-left map.

## Install

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\install.ps1
```

Then add `/addon load ashitafishing` to `Ashita/scripts/default.txt` and load or
reload the addon in game.
