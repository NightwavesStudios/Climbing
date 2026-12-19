# Climbing Simplified

A minimalist, physics-based climbing puzzle game for desktop, built in **Godot 4.5**.
Four limbs, hand-rolled spring physics, four hold modifiers and a procedural
weather system. Shipping on Steam (App ID `4484650`).

---

## Requirements

- **Godot 4.5** (Forward Plus renderer).
- **GodotSteam** is *optional*. The project compiles and runs without it:
  `achievements.gd` and `weekly_leaderboard.gd` resolve the `Steam` singleton at
  runtime into a member named `_steam` (never `Steam` itself — that shadows the
  extension's native class and is a hard error in the editor), and every call is
  guarded.
  Without the extension the game runs normally with achievements and
  leaderboards disabled.

  **One known edge case.** If your `.godot/` cache predates the extension (you
  pulled `addons/godotsteam/` into an existing checkout), Godot's *first* editor
  startup can crash with `signal 11` while registering the new GDExtension.
  It is not this project's code: the crash reproduces with Steam auto-init
  disabled and with the addon's `@tool` script removed, while the game itself
  still starts normally from that same cache. Relaunch the editor and it is
  gone; deleting `.godot/` also clears it. A fresh clone never hits this,
  because its cache is built with the extension already present.

## Running

```bash
godot --path .            # open the editor
godot --path . scenes/menus/splash_screen.tscn   # run directly
```

## Verifying

All checks run headless and are safe in CI:

```bash
# Script lint — compiles every .gd and reports the ones that fail
# (the same class of error the editor shows in Debugger → Errors)
godot --headless --path . --script res://tools/lint_scripts.gd

# Unit tests (modifier state machines, editor core, leaderboard merging,
# content loadability)
godot --headless --path . res://tests/test_runner.tscn

# Content validation (collections, levels, weekly routes, grades, hold/modifier types)
godot --headless --path . --script res://tools/validate_content.gd
```

The test runner exits non-zero on failure. The validator exits non-zero only for
real defects — an unfinished collection is a warning, not an error.

---

## Project layout

```
res://
├── data/
│   ├── collections.json        # collections: order, environment, grades, icon
│   └── levels/<dir>/*.json     # level files, discovered by directory scan
├── scenes/                     # menus, main scene, editor, holds, props
├── scripts/
│   ├── climbing/               # holds, hold modifiers, dynamic wall
│   ├── editor/                 # level editor + level loader
│   ├── environment/            # environments, weather, menu background
│   ├── levels/                 # main scene, level manager, weekly rotation
│   ├── player/                 # character physics, rope system, limb state
│   ├── systems/                # game state, saves, Steam, settings
│   └── ui/                     # menus and UI components
├── tests/                      # headless test suite + runner
└── tools/                      # content validator
```

### Script layers

Large systems use small inheritance layers: a `*_base.gd` file owns state and
constants, middle layers own one method group, and the original script path
remains the leaf class used by scenes and autoloads. Base layers keep short
forward declarations for methods defined in their child layers. Shared editor
widgets live in `editor_widgets.gd`; shared settings keys, option lists, keybind
parsing and input labels live in `SettingsSchema` (`systems/settings_schema.gd`).
The weather indices and names live in one place: `WeatherSchema`
(`environment/weather_schema.gd`), used by weather code, editor, level select
and content validator.

### UI style

`assets/themes/ui_theme.tres` is the single source of truth for the interface.
It defines every widget style and a fixed type scale, exposed as theme type
variations: `DisplayLabel` 40, `TitleLabel` 28, `HeadingLabel` 22,
`SubheadingLabel` 18, `Label` 16, `CaptionLabel` 14, `MicroLabel` 11. Screens
set `theme_type_variation` instead of hard-coded font sizes and colours, so the
whole UI stays consistent when the scale changes.

## Autoloads

| Name | Script | Purpose |
|------|--------|---------|
| `GameState` | `systems/game_state.gd` | Progression, saves, collection data |
| `LevelManager` | `levels/level_manager.gd` | Level discovery (built-in + user) |
| `Transition` | `ui/transition.gd` | Scene transitions with fade |
| `EnvironmentConfig` | `environment/environment_config.gd` | Environment definitions |
| `HoldRegistry` | `climbing/hold_registry.gd` | Hold types and behaviour config |
| `HoldModifierRegistry` | `climbing/hold_modifier_registry.gd` | Modifier factory |
| `WeeklyRotation` / `WeeklyLeaderboard` | `levels/`, `systems/` | Weekly climb + Steam board |
| `Achievements` | `systems/achievements.gd` | Steam achievements |
| `SettingsLoader` | `systems/settings_loader.gd` | Volume, VSync, FPS cap, keybinds |
| `MusicPlayer`, `CustomCursor`, `MenuBackgroundManager`, `InputHelper`, `EditorState` | | Cross-cutting services |

---

## Content model

**Collections are data, not code.** `data/collections.json` is the single source
of truth. Each entry declares its id, display name, order, environment, the
folder its levels live in, a target level count, its grade window, the mechanics
it uses, and its unlock requirement:

```json
{
  "id": "intro-gym",
  "name": "Gym",
  "order": 0,
  "environment": "gym",
  "level_dir": "tutorial",
  "target_levels": 12,
  "grade_range": { "v": ["VB", "V4"], "yds": ["5.5", "5.10"] },
  "mechanics": ["falling"],
  "icon": "res://assets/images/collections/intro-gym.svg",
  "unlock_requirement": { "type": "always" }
}
```

`GameState` loads this file at startup and resolves each collection's levels by
scanning `data/levels/<level_dir>/` (an explicit `levels` array overrides the
scan). **Adding a collection or a level requires no script changes.**

Unlock requirement types: `always`, `collection_complete`, `total_levels`,
`collections_complete`, `specific_levels`.

### Level format

```json
{
  "name": "Shutter Board",
  "grade": "V1",
  "environment": "gym",
  "discipline": "bouldering",
  "weather": 0,
  "weather_intensity": 1.0,
  "holds": [
    { "type": "START", "x": 0.0, "y": 0.0 },
    { "type": "JUG", "x": -96.0, "y": -128.0,
      "modifiers": [{ "type": "falling", "fall_delay": 2.5 }] },
    { "type": "TOP", "x": 0.0, "y": -448.0 }
  ],
  "crashpads": [{ "x": 0.0, "y": 192.0 }],
  "wall_polygon": {
    "enabled": true,
    "ground_left_index": 3,
    "ground_right_index": 2,
    "top_edge_indices": [],
    "points": [{ "x": -222.99, "y": -545.92 }, { "x": 237.93, "y": -544.16 },
               { "x": 244.59, "y": 214.0 }, { "x": -215.29, "y": 214.0 }]
  }
}
```

`environment` is the lowercase display name from `EnvironmentConfig` (e.g.
`"gym"` or `"granite"`). `top_edge_indices` marks wall polygon edges that can
be topped out on directly, instead of using a `TOP` hold.

---

## Hold mechanics

Hold behaviour lives in `HoldRegistry.HOLD_CONFIGS` (difficulty, rest value,
snap, max limbs, wall restrictions). Dynamic behaviour is a **hold modifier** —
a `HoldModifierBase` subclass attached to the hold node.

| Modifier | Effect | Used by |
|---|---|---|
| `falling` | Shakes when grabbed, then falls away. Committed on first grab. | Gym |
| `undercling` | Feet-dependent behaviour, auto-attached | — |
| `soft_hold` | Limited uses — each grab consumes one | — |
| `moving` | Travels between two points, optionally pausing | — |

Only `falling` is exercised by shipped routes. The rest are implemented and
validated, so a new collection can turn them on with level JSON alone.

### How modifiers compose

`ClimbingHold.get_state_pressure()` and `get_recovery_rate()` both pass their
result through `_chain_modifiers()`, which applies every attached modifier's
`modify_pressure()` / `modify_recovery()` **in child order**. This is the only
composition point, so modifiers on one hold stack predictably.

### Adding a modifier

1. Create `scripts/climbing/<name>_hold_modifier.gd` extending `HoldModifierBase`.
2. Add its key to `MODIFIER_DISPLAY_NAMES` and a case in `create_modifier()` in
   `hold_modifier_registry.gd`.
3. Add the key to `KNOWN_MODIFIERS` in `tools/validate_content.gd`.
4. Add it to the relevant collection's `mechanics` list in `collections.json`.
5. Add a test to `tests/`.

## Weather

`WeatherModifier` draws everything procedurally in `_draw()` — no particles or
sprite nodes. Indices in level JSON:

| 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|
| None | Rain | Fog | Sandstorm | Snow | Hail | Lightning |

Weather is **one per level** (a single index), so a route cannot combine rain
and hail simultaneously. The canonical list lives in
`scripts/environment/weather_schema.gd`. Wind stays in the weather code at
index 7 but is reserved for Phase 2.

## Environments

`EnvironmentConfig` defines five playable environments: Gym, Granite, Sandstone,
Ice and Building. `Menu Sunset` exists for the main menu only. Only Gym currently
ships a collection.

---

## Progression

- Collections unlock via their declared `unlock_requirement`.
- Within a collection the first two levels are open; a level unlocks when either
  of the two before it is completed, so a stuck player is never walled in.
- Progress saves to `user://savegame.json` (atomic temp-file write).
- Settings save to `user://settings.cfg`; popup prefs to `user://prefs.cfg`.

## Input

| Action | Key |
|---|---|
| Left / right hand | `Q` / `E` |
| Left / right foot | `A` / `D` |
| Aim | Mouse |
| Rest mode | `Shift` (hold) |
| Reset | `R` |
| Route overview | `Tab` |
| Pause | `Esc` |

All four limb keys are rebindable in Settings.

---

## Status and known gaps

The Phase 1 code work is complete; final art, content and playtesting are not.

- **Phase 1 cleanup is complete.** Cut systems and data are gone, weather and
  route data share one source of truth, and the content validator checks
  collections, weekly routes and ready art files (existence, size, alpha).
- **Final art is still in progress.** The asset manifest lists 20 ready files
  and 14 planned hold/state files, plus 3 optional Free Solo files. Add art to
  the agreed paths in `data/asset_manifest.json`, mark it ready, and run the
  validator.
- **Gym is the only shipped collection.** `collections.json` lists one
  collection — Gym, 12 routes — and `data/levels/` holds those plus two weekly
  challenge routes (`weekly_02` is the Granite sample route). Routes are
  authored in the internal editor; the public editor menu entry is removed for
  release.
- **The other four playable environments carry no content yet.** Sandstone,
  Ice and Building are configured and waiting for their art and routes.
- **`export/` and `extension_api.json` are generated** and are now gitignored.
  They were untracked from the index; commit that removal.
