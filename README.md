# Mini Tactics

[![CI](https://github.com/ciberdiego123/MiniTactics/actions/workflows/ci.yml/badge.svg)](https://github.com/ciberdiego123/MiniTactics/actions/workflows/ci.yml)

A small turn-based tactics game on an isometric grid, inspired by games like Dofus.
Built with **Godot 4.7**. Everything is drawn in code, so there are no asset files.

> Status: 7 playable levels with line of sight, areas, push/pull, status effects, summons,
> traps, a boss, unit cards, spell tooltips and a bestiary (see [docs/DESIGN.md](docs/DESIGN.md)).

## The game

A short campaign of 7 fights. Each level puts a fixed team of heroes against a band of
monsters on its own 10x10 isometric map: a meadow, a graveyard, a goblin camp, beetle
burrows, a marsh, sunken ruins and finally King Gloop's slime pool. Win a level to unlock
the next one; your progress is saved.

Units take turns one at a time, alternating between your heroes and the monsters. Defeat
every monster to win; lose all your heroes and it's game over.

Every unit starts its turn with:

- **Action Points (AP)**, usually 6, spent on spells
- **Movement Points (MP)**, usually 3, spent one per tile moved (no diagonals; rocks, trees,
  gravestones, water and other units block the way)

Unused points don't carry over, so each turn is a small puzzle: where to stand, and
which spells to fit into your AP budget.

### Rules of combat

- **Line of sight:** rocks, trees, gravestones, pillars and other units block spells (water
  doesn't). When you pick a spell, tiles you can target turn red and blocked ones turn grey.
- **Areas:** some spells hit a cross or a 3x3 square. Damage hits everyone inside, your own
  heroes included (never the caster); area heals only heal allies. Hover a target to preview.
- **Push and pull:** pushed units take 3 damage per tile they can't travel because something
  is in the way. Hook pulls a unit (friend or foe) right next to Thorne.
- **Status effects:** poison (damage at the start of each turn, ignores shields), stun (skips
  a turn), slow / haste (-/+ MP next turn) and shields (absorb damage first). They show as
  icons above the unit and in its tooltip.
- **Cooldowns:** strong spells can only be cast every few turns; the button shows how many
  turns are left.
- **Summons:** a summoned unit takes its turn right after its summoner, acts on its own and
  fades away when its summoner dies. Monster summons don't count for victory.
- **Traps:** hidden from the other side. A unit that steps on one (or is pushed onto it)
  takes damage and loses the rest of its movement.

### Heroes (you)

| Hero | Role | HP | Spells |
|---|---|---|---|
| **Bram** | Knight | 40 | **Slash** 3 AP, melee, 9-13 · **Charge** 3 AP, range 2-3 in a line, dashes in and hits 5-8 (every 2 turns) |
| **Luma** | Mage | 28 | **Firebolt** 4 AP, range 2-5, 6-10 · **Fireball** 5 AP, range 3-5, cross area 5-8 (every 2 turns) · **Mend** 3 AP, range 0-3, heals 7-10 |
| **Wren** | Archer | 26 | **Arrow** 3 AP, range 3-7, 6-9 · **Poison Arrow** 4 AP, range 2-6, 3-5 + poison 3 for 3 turns (every 2 turns) · **Recoil Shot** 3 AP, range 1-2, 4-6, pushes back 2 |
| **Thorne** | Guardian | 46 | **Shield Bash** 3 AP, melee, 5-7 + stun (every 3 turns) · **Hook** 3 AP, range 2-4 in a line, pulls the target in (every 2 turns) · **Bulwark** 2 AP, range 0-2, shield of 10 on an ally for 2 turns |
| **Ilse** | Cleric | 30 | **Smite** 3 AP, range 1-3, 4-7 · **Prayer** 4 AP, range 0-3, 3x3 area heals allies 5-8 · **Haste** 2 AP, range 1-3, an ally gets +2 MP next turn (every 2 turns) |
| **Orrin** | Summoner | 24 | **Spark** 3 AP, range 1-4, 5-8 · **Turret** 4 AP, an adjacent empty tile: a 15 HP turret that can't move and shoots range 1-4 for 4-6 (one at a time, every 3 turns) · **Snare Trap** 3 AP, range 1-4 on an empty tile: 8-11 and stops movement (up to 2 traps) |

Spells are cast with **A**, **Z** and **E**.

### Monsters (AI)

| Monster | HP | Attacks | Behaviour |
|---|---|---|---|
| **Slime** (Mossy, Glob) | 26 | **Bite** 3 AP, melee, 5-8 | Walks up and bites |
| **Spitter** (Fizz) | 20 | **Spit** 4 AP, range 2-4, 4-7 | Finds a tile to spit from |
| **Skeleton archer** (Rattle, Bones) | 22 | **Bone Arrow** 4 AP, range 3-6, 5-8 | Shoots, then backs away |
| **Goblin shaman** (Grub) | 24 | **Hex** 3 AP, range 1-4, 3-6 and -1 MP · **Tribal Mend** heals a monster 6-9 · **Ward** shield of 6 on a monster | Stays behind the others, heals and shields them |
| **Bomb beetle** (Tick, Tock) | 14 | **Detonate** 2 AP, 3x3 area around itself, 10-14, and it dies | Runs at groups of heroes. Also explodes when killed! |
| **King Gloop** (boss) | 110 | **Slam** 4 AP, melee, 3x3 area 8-12 and push 1 · **Spawn** 3 AP, a Slimelet on an adjacent tile (up to 3, every 3 turns) · **Bite** | Slow (2 MP), hits very hard (8 AP) and fills the board with Slimelets |
| **Slimelet** (summon) | 10 | **Nibble** 2 AP, melee, 3-5 | Rushes the nearest hero |

Monsters pick the action that does the most good: heal a hurt ally, shield an ally a hero is
standing next to, or the attack that deals the most damage to heroes (preferring the weakest
and avoiding their own side).

## Run

Open the folder in Godot 4.7+ and press **F5**. The game opens on the title screen, where
you pick a level. On Windows you can also double-click
`Play.bat` to play or `Open in Godot.bat` to open the editor. Both launchers assume Godot
was installed with `winget install GodotEngine.GodotEngine`.

## Controls

| Input | Action |
|---|---|
| Left click | Move to a blue tile / cast on a target |
| A, Z, E | Select the first / second / third spell (tiles in range turn red) |
| Right click / Esc | Cancel spell |
| Esc (no spell selected) or the **Menu** button | Pause: resume, restart the level, quit to the level select or quit the game |
| Click a portrait (turn bar or action bar) | Open that unit's card |
| I | Unit card of the unit under the mouse (or the active one) |
| Space | End turn |
| R | Replay the level after the fight ends |
| Enter | Next level after a win |
| Esc | Back to the level select after the fight ends |

Hover over a reachable tile to preview the path, and over a unit for a quick look at its
stats. The top bar shows the round and the turn order, the bottom bar the active unit,
its AP/MP and spells. The combat log is at the bottom left, and the **Menu** button at the
top left pauses the fight.

### Info screens

- **Unit card:** portrait, role, HP/AP/MP, lore, how monsters fight, active status effects,
  and every spell in detail (range, target, area, effect, cooldown) with a small range
  diagram. Esc or a click outside closes it.
- **Spell tooltips:** hover a spell button to read its details and see its range on the
  board before you pick it.
- **Bestiary:** from the title screen. Every hero and monster from the levels you have
  unlocked, with its card and the levels it appears in. The others stay as silhouettes.

## Tests

Unit tests use [GUT](https://github.com/bitwes/Gut) and live in `test/`. They cover the grid
helpers, movement and pathfinding, spell range and AP rules, line of sight, damage and
healing, areas, push and pull, status effects, exploding beetles, deaths, victory and
defeat, turn order, monster decisions and movement, the level and role data, and campaign
progress. Game rules roll dice with their own seedable
`rng`, so tests get repeatable results.

- **Windows:** double-click `Run tests.bat`.
- **Any platform:** `godot --headless --path . -s res://addons/gut/gut_cmdln.gd`
  (on a fresh checkout, run `godot --headless --path . --import` once first).
- **In the editor:** open the **GUT** panel at the bottom and click **Run All**.

## Continuous integration

A GitHub Actions workflow (`.github/workflows/ci.yml`) runs on every pull request and every
push to `main`:

1. **Compile and test:** checks that every script compiles, runs the unit tests, then runs a
   smoke test (`ci/smoke_autoplay.gd`) that loads the real game and auto-plays every level.
2. **Build:** exports the game for Windows and Linux with the presets in `export_presets.cfg`.
   The builds are attached to the workflow run as downloadable artifacts.

## Project layout

| File | Purpose |
|---|---|
| `main.gd` / `main.tscn` | The battle: grid, pathfinding, turns, spells, AI, UI and drawing |
| `menu.gd` / `menu.tscn` | Title screen, level select and bestiary (the main scene) |
| `campaign.gd` | Campaign progress (autoload `Campaign`), saved to `user://save.cfg` |
| `data/roles.gd` | Every spell, hero and monster |
| `data/levels.gd` | Board looks and the 7 levels, with their maps as text |
| `data/info.gd` | Spell and role descriptions built from the data (cards, tooltips, bestiary) |
| `draw/characters.gd` | Draws every character in code, with idle and attack poses |
| `draw/ui_style.gd` | Shared UI look: colours, panels, buttons, portraits |
| `draw/cards.gd` | Unit cards, spell blocks and range diagrams |
| `draw/spell_icons.gd` | Spell icons, drawn in code |
| `project.godot` | Godot project settings (1280x720, Compatibility renderer) |
| `Play.bat` / `Open in Godot.bat` | Windows launchers |
| `test/` | Unit tests (GUT) |
| `addons/gut/` | [GUT](https://github.com/bitwes/Gut) 9.7.1 test framework (MIT) |
| `Run tests.bat` | Runs the tests from the command line |
| `.github/workflows/ci.yml` | CI: compile check, tests, smoke test, Windows and Linux builds |
| `ci/` | CI helpers: Godot installer script and the auto-play smoke test |
| `export_presets.cfg` | Export settings for the Windows and Linux builds |
| `docs/DESIGN.md` | Campaign design: roles, spells, levels and what's planned next |

Adding a level means adding an entry to `data/levels.gd`; adding a monster or hero means
adding a role (and, for a new look, a drawing in `draw/characters.gd`).
