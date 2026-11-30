# Mini Tactics

A small proof of concept for a turn-based tactics game (Dofus-like), built with **Godot 4.7**.

- 10x10 isometric grid with obstacles
- Turn order alternating heroes and monsters
- Action Points (AP) and Movement Points (MP) per turn
- Spells with range and AP cost (melee, ranged, heal)
- Simple enemy AI
- All graphics drawn in code (no assets needed)

## Run

Open the folder in Godot 4.7+ and press **F5**, or on Windows double-click `Play.bat`
(the launchers assume Godot was installed with `winget install GodotEngine.GodotEngine`).

## Controls

| Input | Action |
|---|---|
| Left click | Move to a blue tile / cast on a target |
| 1, 2 | Select a spell |
| Right click / Esc | Cancel spell |
| Space | End turn |
| R | Restart after the game ends |
