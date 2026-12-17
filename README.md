# City Builder

A small 3D city builder prototype made in **Godot 4.8** with statically typed GDScript.
The full design is in [`docs/city-builder-prototype.md`](docs/city-builder-prototype.md).

## How to open it

1. Install Godot 4.8 (standard version, not .NET) from https://godotengine.org/download.
2. Clone this repo, or download it as a ZIP and unzip it.
3. Open Godot → Project Manager → **Import** → pick the `project.godot` file in this folder → **Import & Edit**.
4. Press **F5** (or the ▶ Play button at the top right) to run the game.

## Controls (so far)

| Action | Input |
|---|---|
| Pan | W A S D, or move the mouse to the screen edge |
| Zoom | Mouse wheel (20 m to 120 m high) |
| Rotate 90° | Q / E |

## Build progress

- [x] **Step 1: Ground and camera.** Green 256 m map, sun, sky, and a strategy camera.
- [ ] Step 2: Grid and mouse (cell outline under the mouse)
- [ ] Step 3: Roads and buildings
- [ ] Step 4: Money and HUD
- [ ] Step 5: Monthly simulation
- [ ] Step 6: Level-ups and smoke
- [ ] Step 7: Win, lose and polish

## Project layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings, including the Input Map (all keys from the design doc are already set up) |
| `main.tscn` | The main scene: ground, light, environment, camera rig |
| `scripts/camera_rig.gd` | Pan, zoom and rotate |
| `data/` | Will hold the building type `.tres` files (step 3) |
| `docs/` | The design brief |
