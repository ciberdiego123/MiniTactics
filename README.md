# Mini Tactics

[![CI](https://github.com/ciberdiego123/MiniTactics/actions/workflows/ci.yml/badge.svg)](https://github.com/ciberdiego123/MiniTactics/actions/workflows/ci.yml)

A small turn-based tactics game on an isometric grid, inspired by games like Dofus.
Built with **Godot 4.7**. Everything is drawn in code, so there are no asset files.

> Status: proof of concept. One map, one fight, but the full gameplay loop works.

## The game

You command two heroes against a band of three slimes on a 10x10 isometric battlefield
with rocks scattered across it. Units take turns one at a time, alternating between your
heroes and the monsters. Defeat every slime to win; lose both heroes and it's game over.

Every unit starts its turn with:

- **6 Action Points (AP)**, spent on spells
- **3 Movement Points (MP)**, spent one per tile moved (no diagonals; rocks and other units block the way)

Unused points don't carry over, so each turn is a small puzzle: where to stand, and
which spells to fit into your AP budget.

### Heroes (you)

| Hero | HP | Spells |
|---|---|---|
| **Bram** (knight) | 40 | **Slash**: 3 AP, melee (range 1), 9-13 damage |
| **Luma** (mage) | 28 | **Firebolt**: 4 AP, range 2-5, 6-10 damage<br>**Mend**: 3 AP, range 0-3, heals 7-10 HP (can target herself) |

Bram can Slash twice per turn. Luma can't hit adjacent enemies with Firebolt, so keep
her at a distance and let Bram hold the front line.

### Monsters (AI)

| Monster | HP | Attack |
|---|---|---|
| **Mossy** and **Glob** (slimes) | 26 | **Bite**: 3 AP, melee, 5-8 damage |
| **Fizz** (spitter) | 20 | **Spit**: 4 AP, range 2-4, 4-7 damage |

The monsters move toward the nearest hero, aiming for a tile from which they can attack.
Then they attack the weakest hero in range as many times as their AP allows.

## Run

Open the folder in Godot 4.7+ and press **F5**. On Windows you can also double-click
`Play.bat` to play or `Open in Godot.bat` to open the editor. Both launchers assume Godot
was installed with `winget install GodotEngine.GodotEngine`.

## Controls

| Input | Action |
|---|---|
| Left click | Move to a blue tile / cast on a target |
| A, Z | Select the first / second spell (tiles in range turn red) |
| Right click / Esc | Cancel spell |
| Space | End turn |
| R | Restart after the game ends |

Hover over a reachable tile to preview the path. The left panel shows the round,
the active unit's AP/MP and the turn order. The combat log is at the bottom.

## Tests

Unit tests use [GUT](https://github.com/bitwes/Gut) and live in `test/`. They cover the grid
helpers, movement and pathfinding, spell range and AP rules, damage and healing, deaths,
victory and defeat, and turn order. Game rules roll dice with their own seedable
`rng`, so tests get repeatable results.

- **Windows:** double-click `Run tests.bat`.
- **Any platform:** `godot --headless --path . -s res://addons/gut/gut_cmdln.gd`
  (on a fresh checkout, run `godot --headless --path . --import` once first).
- **In the editor:** open the **GUT** panel at the bottom and click **Run All**.

## Continuous integration

A GitHub Actions workflow (`.github/workflows/ci.yml`) runs on every pull request and every
push to `main`:

1. **Compile and test:** checks that every script compiles, runs the unit tests, then runs a
   smoke test (`ci/smoke_autoplay.gd`) that loads the real game and auto-plays a full match.
2. **Build:** exports the game for Windows and Linux with the presets in `export_presets.cfg`.
   The builds are attached to the workflow run as downloadable artifacts.

## Project layout

| File | Purpose |
|---|---|
| `main.gd` | All game logic: grid, pathfinding, turns, spells, AI, UI and drawing |
| `main.tscn` | Main scene (a single node running `main.gd`) |
| `project.godot` | Godot project settings (1280x720, Compatibility renderer) |
| `Play.bat` / `Open in Godot.bat` | Windows launchers |
| `test/` | Unit tests (GUT) |
| `addons/gut/` | [GUT](https://github.com/bitwes/Gut) 9.7.1 test framework (MIT) |
| `Run tests.bat` | Runs the tests from the command line |
| `.github/workflows/ci.yml` | CI: compile check, tests, smoke test, Windows and Linux builds |
| `ci/` | CI helpers: Godot installer script and the auto-play smoke test |
| `export_presets.cfg` | Export settings for the Windows and Linux builds |

All drawing is done in code, so you can swap in sprites later without changing the game logic.
