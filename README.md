# PES 6 AutoClipper

Automated goal clip marker and LosslessCut CSV exporter for **Pro Evolution Soccer 6**, synced in real time with **OBS Studio**.

## Features

- **OBS Studio Sync (`00:00.000`):** Tracks OBS recording state automatically and warns if OBS was already recording before attaching.
- **Pre-Match Demo Filter (`PRE_MATCH`):** Ignores main-menu demo matches by requiring the pre-match formation menu before tracking gameplay.
- **Real-Time Match Tracking:** Detects possessions, set pieces (`Free Kick`, `Throw-In`, `Corner Kick`, `Penalty Kick`, `Offside Free Kick`, `Goal Kick`), goals, own goals (`(OG)`), live score (`[1-0]`), and replay save menus.
- **Pitch-Side Aware Scorer Detection:** Resolves the scorer accurately across regular halves and extra time.
- **Game-Time Stoppage Clock:** Tracks added time scaled to the match clock and freezes automatically while the game is paused.
- **Team Filter (`preferredTeam`):** Optionally export goal clips only for a specific team name (including spaces, e.g. `Tottenham Hotspur`) or side (`Home` / `Away`) while keeping the full match scoreline intact.
- **Persistent Settings (`config.lua`):** Loads saved settings automatically on startup if `config.lua` exists (falling back to built-in defaults otherwise) and writes updates to disk whenever `/config` is changed.
- **OBS-Aligned Auto-Export:** Saves both the LosslessCut `.csv` and the raw `_history.lua` log when recording stops using OBS timestamp naming (`YYYY-MM-DD HH-MM-SS_Home_vs_Away_autoclipper`).

## Requirements

- Windows (64-bit)
- **Pro Evolution Soccer 6** (`pes6.exe`)
- **OBS Studio** (64-bit, `obs64.exe`)
- **LosslessCut** (to import the generated `.csv` cut segments)

## Usage

### Standalone (`LuaRunner.exe`)

1. Download and extract the latest release archive (`PES6-AutoClipper-v1.1.0.zip`), keeping `LuaRunner.exe`, `lua53.dll`, `main.lua`, `shim/`, and `libs/` in the same folder.
2. Launch `LuaRunner.exe`.
3. Start recording in **OBS Studio** before entering the match, then enter the pre-match formation menu in **PES 6**.
4. Stop recording in **OBS Studio** after the match to auto-export the `.csv` and `_history.lua` files.

### Cheat Engine (`main-ce.lua`)

1. Open Cheat Engine and add `lua-engine-console.lua`, `lua-engine-form.lua`, `pes6-match-data-api.lua`, and `pes6-auto-clipper.lua` to the table files.
2. Run `main-ce.lua` to start AutoClipper.
3. Follow the same OBS recording and PES 6 pre-match workflow above.

## Configuration (`config.lua`)

On startup, `ClipConfigStorage` loads `config.lua` if present; if the file does not exist yet, built-in defaults are used and `config.lua` is created automatically on your first `/config` change.

```lua
return {
    autoExportCsv = true,
    autoSaveHistory = true,
    fileName = "pes6_autoclipper_losslesscut.csv",
    historyFileName = "pes6_autoclipper_history.lua",
    includeReplaySaveMenu = false,
    includeSetPieces = true,
    logGameplayActive = false,
    logPhaseChanges = true,
    logPossessions = true,
    logStoppageTime = false,
    opponentPossessionsBeforeGoal = 2,
    outputDir = "C:\\Users\\PC\\Videos",
    postPaddingSec = 0,
    prePaddingSec = 1,
    preferredTeam = "",
}
```

Set `preferredTeam` to a team name (for example `Liverpool` or `Tottenham Hotspur`) or side (`Home` / `Away`) to export only that team's goals, or `""` / `all` to include both teams.

## Console Commands

- `/config [key] [value]` — View all settings, inspect one key, or update and persist a setting to `config.lua` (supports multi-word values and `""` to clear).
- `/rec [start | stop]` — Start, stop, or toggle manual recording sync (`00:00.000`).
- `/preview` — Preview built goal clip segments from the loaded history.
- `/export` — Export the current goal clips to a LosslessCut `.csv` file.
- `/savehistory` — Save the recorded event history to a `.lua` file.
- `/loadhistory [filename]` — Load a saved history file for offline preview or re-export.
- `/padclip <goalIndex> <extraPreSec> [extraPostSec] [filename]` — Adjust pre/post padding on a single row in the exported CSV file (supports filenames with spaces).

## Release Package Layout

```text
PES6-AutoClipper-v1.2.0/
├── pes6-auto-clipper.exe
├── lua53.dll
├── main.lua
├── shim/
└── libs/
    ├── lua-engine-console.lua
    ├── lua-engine-form.lua
    ├── pes6-match-data-api.lua
    └── pes6-auto-clipper.lua
```

> **Note:** External bridge binaries (`pes6-auto-clipper.exe`, `lua53.dll`), `shim/`, local `config.lua`, and release bundles are excluded from the source repository and packaged in the GitHub Release archive.
