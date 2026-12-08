# Mini Tactics: campaign design (draft)

Decisions so far:

- Each level has a fixed team of heroes and fixed enemies, each with set starting tiles.
- 7 levels form a linear campaign: winning a level unlocks the next. There is a level-select screen and progress is saved.
- Not every level introduces a character: some mix what you've already met on a new map.
- Difficulty ramps gently, from 2 heroes vs 3 enemies up to 4 heroes vs a boss with extra monsters.
- Line of sight works like Dofus: rocks, trees, gravestones, pillars **and units** block spells. Water doesn't.
- New mechanics: area of effect, push and pull, status effects, summons and traps.
- Characters stay drawn in code, but each role gets its own silhouette, gear, idle animation and attack pose.
- Info screens: a detailed unit card, spell tooltips, and a bestiary.

Numbers below are starting values to balance through play testing.

## New rules

| Rule | How it works |
|---|---|
| **Cooldowns** | Some spells can only be cast every N turns. |
| **Area of effect** | Shapes: *cross* (target + 4 neighbours), *circle 1* (target + 8 around it), *line* (2-3 tiles in a row). Area spells hit allies too, except heals. |
| **Push / pull** | Moves the target 1-2 tiles in a straight line. Running into a rock, a unit or the map edge deals 3 damage per tile not travelled. |
| **Status effects** | **Poison** (damage at the start of each turn), **Shield** (absorbs damage first), **Stun** (skips the next turn), **Slow** (−MP), **Haste** (+MP). Each lasts N turns and shows as an icon above the unit. |
| **Summons** | A summoned unit joins the turn order right after its summoner and is controlled by AI. It disappears when its summoner dies. |
| **Traps** | Hidden from enemies. A trap fires when an enemy steps on it. |
| **Line of sight** | Rocks, trees, gravestones, pillars and units block spells; water doesn't. A line that only grazes a corner passes if one side of the corner is open. |

## Heroes

| Hero | Role | HP | AP / MP | Spells |
|---|---|---|---|---|
| **Bram** | Knight: melee damage | 40 | 6 / 3 | **Slash** 3 AP, range 1, 9-13 · **Charge** 3 AP, line range 2-3: dash next to the target and hit for 5-8, cooldown 2 |
| **Luma** | Mage: ranged damage | 28 | 6 / 3 | **Firebolt** 4 AP, range 2-5, 6-10 · **Fireball** 5 AP, range 3-5, cross area 5-8, cooldown 2 · **Mend** 3 AP, range 0-3, heals 7-10 |
| **Wren** *(new)* | Archer: long range | 26 | 6 / 3 | **Arrow** 3 AP, range 3-7, 6-9 · **Poison Arrow** 4 AP, range 2-6, 3-5 plus poison 3 per turn for 3 turns · **Recoil Shot** 3 AP, range 1-2, 4-6 and push 2 |
| **Thorne** *(new)* | Guardian: tank | 46 | 6 / 3 | **Shield Bash** 3 AP, range 1, 5-7 plus stun, cooldown 3 · **Hook** 3 AP, line range 2-4, pulls the target next to her · **Bulwark** 2 AP, range 0-2, shield of 10 for 2 turns |
| **Ilse** *(new)* | Cleric: support | 30 | 6 / 3 | **Smite** 3 AP, range 1-3, 4-6 · **Prayer** 4 AP, range 0-3, circle-1 heal 5-8 (allies only) · **Haste** 2 AP, range 1-3, +2 MP to an ally this turn, cooldown 2 |
| **Orrin** *(new)* | Summoner | 24 | 6 / 3 | **Spark** 3 AP, range 1-4, 5-8 · **Turret** 4 AP, an adjacent tile: a 15 HP turret that shoots range 1-4 for 4-6, one at a time, cooldown 3 · **Snare Trap** 3 AP, range 1-4 on an empty tile: 8-11 damage and the unit can't move any further this turn, up to 2 traps |

## Monsters

| Monster | Role | HP | AP / MP | Attacks | AI |
|---|---|---|---|---|---|
| **Mossy, Glob** | Slime: brawler | 26 | 6 / 3 | **Bite** 3 AP, range 1, 5-8 | Rushes the nearest hero |
| **Fizz** | Spitter: ranged | 20 | 6 / 3 | **Spit** 4 AP, range 2-4, 4-7 | Moves into range |
| **Rattle, Bones** *(new)* | Skeleton archer | 22 | 6 / 3 | **Bone Arrow** 4 AP, range 3-6, 5-8 | Kites: steps away when a hero is within 2 tiles, then shoots |
| **Grub** *(new)* | Goblin shaman: support | 24 | 6 / 3 | **Hex** 3 AP, range 1-4, 3-5 plus slow 1 · **Tribal Mend** 3 AP, range 0-4, heals a monster 6-9 · **Ward** 2 AP, shield 6 | Hides behind other monsters, heals the most wounded, shields whoever is under attack |
| **Tick** *(new)* | Bomb beetle | 14 | 4 / 4 | **Detonate** 2 AP, range 1: circle-1 area for 10-14, then Tick dies. It also explodes when killed. | Charges the group with the most heroes packed together. Kill it from a distance! |
| **King Gloop** *(new, boss)* | Slime king | 110 | 8 / 2 | **Slam** 4 AP, range 1, 3x3 area 8-12 plus push 1 · **Spawn** 3 AP, creates a 10 HP Slimelet next to him (up to 3), cooldown 3 · **Bite** 3 AP, 7-10 | Slow but hits hard and fills the board with Slimelets |
| **Slimelet** *(summon)* | Small slime | 10 | 4 / 3 | **Nibble** 2 AP, range 1, 3-5 | Rushes the nearest hero |

## Levels

| # | Name | Board | Your team | Enemies | New |
|---|---|---|---|---|---|
| 1 | **Mossy Meadow** | Grass, rocks | Bram, Luma | Mossy, Glob, Fizz | The basics: moving, AP, melee vs range |
| 2 | **Old Graveyard** | Gravestones, a pond | Bram, Luma, Wren | Rattle, Mossy, Glob, Fizz | Wren (archer), skeleton archer |
| 3 | **Goblin Camp** | Dirt, trees | Bram, Wren, Ilse | Grub, Rattle, Bones, Glob | Ilse (cleric), goblin shaman: focus the healer |
| 4 | **Beetle Burrows** | Sand, rocks | Thorne, Luma, Ilse | Tick, Tock, Grub, Fizz | Thorne (guardian), bomb beetles: spread out |
| 5 | **Foggy Marsh** | Water channels, trees | Bram, Thorne, Wren, Ilse | Rattle, Bones, Grub, Tick, Mossy | Nothing new: everything you've met, on a harder map |
| 6 | **Sunken Ruins** | Stone floor, pillars | Thorne, Luma, Wren, Orrin | Grub, Rattle, Glob, Tick, Bones | Orrin (summoner) |
| 7 | **Gloop's Pool** | Slime pools | Thorne, Luma, Wren, Orrin | King Gloop, Mossy, Tick, Glob | Boss fight |

Each level has its own map (written as a 10x10 text grid in `data/levels.gd`), its own board
look (grass, dirt, sand, stone, water, decorations, background colours) and a short intro.

## Appearance (drawn in code)

Each role gets a distinct silhouette, readable at a glance:

- **Knight:** helmet with a visor plume, sword and small round shield
- **Mage:** pointed hat, staff with a glowing tip, robe
- **Archer:** hood, bow, quiver on the back
- **Guardian:** wide body, big tower shield, horned helmet
- **Cleric:** white and gold robe, halo, holy symbol
- **Summoner:** cloak with floating runes and an orb
- **Skeleton:** bone ribs, skull with glowing eyes, bow
- **Goblin shaman:** big ears, mask, totem staff with feathers
- **Bomb beetle:** shell with a lit fuse that sparks
- **King Gloop:** a big slime with a crown that wobbles

Every character also gets an idle "breathing" bob, a wind-up pose before attacking, a hit recoil, and status icons above the head.

## Info screens

- **Unit card:** click a unit's portrait (turn bar or action bar) to see its portrait, role, HP/AP/MP, every spell with its cost, range, area, damage, effect and cooldown, and its active status effects.
- **Spell tooltips:** hover a spell button. When aiming, the area shape is previewed on the board.
- **Bestiary:** a menu page listing every hero and monster you have met, with stats, spells and a line of lore.

## Code structure

- `data/roles.gd`: every hero and monster role and every spell, stored as data.
- `data/levels.gd`: map layouts, teams and starting positions.
- `main.gd`: rules and drawing. Units and levels are built from the data, so adding a role or a level means adding data rather than code.
- `menu.gd`: title screen, level select and bestiary. `campaign.gd` keeps progress in `user://save.cfg`.
- `data/info.gd` turns spell and role data into text; `draw/cards.gd` builds the unit cards and spell blocks shared by the fight and the bestiary.
- Tests are extended for each new mechanic, and CI keeps running all of them.

## Delivery in phases

1. **Levels and looks** *(done)*. Roles and levels as data, the campaign (title screen, level select, unlocks, save), the 7 levels with their own boards, and the new drawn characters with idle and attack animations. New roles only have their first spells: see `data/roles.gd`.
2. **Mechanics** *(done)*. Line of sight, cooldowns, area of effect, push and pull, dash, status effects, the full spell sets (except Orrin's summons), the new AI behaviours (skeletons kite, the shaman hides, heals and shields, beetles charge and explode, King Gloop slams), and a first balance pass.
3. **Summons, traps and the boss** *(done)*. Orrin's turret and traps, King Gloop's Spawn and the Slimelets, AI for summons, traps triggered by moves, pushes and dashes.
4. **Info** *(done)*. Unit card (click a portrait in the turn bar or action bar, or press I), spell tooltips with a range diagram and the range shown on the board, and the bestiary on the title screen (silhouettes for roles not met yet).
