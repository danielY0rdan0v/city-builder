# City Builder

A small 3D city builder prototype made in **Godot 4.8** with statically typed GDScript.
The full design is in [`docs/city-builder-prototype.md`](docs/city-builder-prototype.md).


## Play it (Windows)

**[Download City Builder for Windows, with the Kenney City Kit look](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-kenney-windows.zip)** (newest version, 39 MB zip)

![The Kenney City Kit look](https://github.com/danielY0rdan0v/city-builder/raw/phase-7-kenney-design/docs/screenshots/phase-7/k_2_town_wide.png)

Older version with the simple block models: [CityBuilder-windows.zip](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-windows.zip)

1. Download the zip and unzip it.
2. Double-click **CityBuilder.exe**. You don't need to install anything.
3. If Windows says "Windows protected your PC", click **More info → Run anyway**.

3D models by Kenney (www.kenney.nl), CC0. The newest code is on the `phase-7-kenney-design` branch.

Controls: WASD to move, mouse wheel to zoom, Q/E to turn, 1 for roads, 2 for homes. Reach 1,000 people to win.

## How to open it

1. Install Godot 4.8 (standard version, not .NET) from https://godotengine.org/download.
2. Clone this repo, or download it as a ZIP and unzip it.
3. Open Godot → Project Manager → **Import** → pick the `project.godot` file in this folder → **Import & Edit**.
4. Press **F5** (or the ▶ Play button at the top right) to run the game.

![A growing town](docs/screenshots/4_growing_town.png)

## Controls

| Action | Input |
|---|---|
| Pan | W A S D, or move the mouse to the screen edge |
| Zoom | Mouse wheel (20 m to 120 m high) |
| Rotate 90° | Q / E |
| Choose tool | 1 Road, 2 Home, 3 Factory, 4 Office, 5 Bulldoze (or the toolbar) |
| Build | Left click (drag for roads and bulldozing) |
| Cancel | Right click or Esc |
| Pause | Space or the Pause button; ×1 and ×3 change the speed |

## How to play

Start with $20,000. Drag out a road, then put homes next to it. Every 10 seconds a
month passes: people move in, pay taxes, and the demand bars at the top show what the
city wants next (Homes, Factories, Offices). Full buildings grow taller once the city
has 100 people (level 2) and 400 people (level 3). Homes within 3 cells of a factory
get smoke and never grow. Reach 1,000 people to win. Stay in debt for 3 months and
it's game over.

## Build progress

- [x] Step 1: Ground and camera
- [x] Step 2: Grid and mouse (cell outline under the mouse)
- [x] Step 3: Roads and buildings (straight road drag, road rule, bulldoze)
- [x] Step 4: Money and HUD
- [x] Step 5: Monthly simulation, pause and speed
- [x] Step 6: Level-ups and factory smoke
- [x] Step 7: Win, lose, restart and game feel (pop-in, level-up bounce, sounds, floating money)

## Project layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings, including the Input Map |
| `main.tscn` | Main scene: ground, light, camera rig, grid, simulation, builder, HUD |
| `hud.tscn` | Top bar, toolbar and win / game over panel |
| `data/*.tres` | Building types (cost, capacity per level, colour). Edit them in the Inspector |
| `scripts/camera_rig.gd` | Pan, zoom and rotate |
| `scripts/city_grid.gd` | What stands on each cell, road connections |
| `scripts/building.gd` | One placed road or building |
| `scripts/builder.gd` | Mouse to grid, ghost preview, placing and bulldozing |
| `scripts/simulation.gd` | Money, population, demand and the monthly simulation |
| `scripts/hud.gd` | The interface |
| `scripts/sfx.gd` | Placeholder sounds generated in code |
| `shaders/ground_grid.gdshader` | Grass with faint cell lines |
| `docs/` | The design brief and screenshots |
