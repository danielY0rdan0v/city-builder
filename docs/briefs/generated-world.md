# Generated World and Land Plots — build brief

## 1. Role and project context

Act as a senior Godot 4 gameplay programmer who has shipped grid-based city builders with generated maps. You write statically typed GDScript, keep systems small and testable, and explain every engine term to a beginner the first time it appears.

**Project.** A 3D city builder in Godot 4.8 (repo `danielY0rdan0v/city-builder`, newest code on branch `phase-11-multi-cell`). Top-down camera, PC. What exists:

- `CityGrid` (Node3D): a 64 × 64 map of 4 m cells (`grid_size = 64`, `cell_size = 4.0`). It stores each building under every cell it covers, plus unique lists. `road_capacity` is a per-cell array.
- `Building` (Node3D) with `cell` (anchor), `footprint`, `around` (edge-neighbour cell indices), `road_mask` (bits 1 N, 2 E, 4 S, 8 W).
- `Builder` (Node3D): mouse ray to a ground plane at y = 0, ghost preview, costs, placing, bulldozing.
- `Simulation` (Node, monthly): per-cell arrays `land_value`, smoke map, `cover_bits`, traffic arrays (`traffic_dist`, `traffic_next`, `traffic_load`), all sized `grid_size * grid_size`. `HappinessSystem` reads them. `Bank` handles milestones (Village 0, Small town 300, Town 1,000, City 5,000 ...) and loans.
- `Ground` (MeshInstance3D with `LandValueOverlay`): a flat PlaneMesh with the `ground_grid.gdshader` (grass, cell lines, overlay texture one pixel per cell). L shows land value, T traffic, H happiness.
- `CameraRig` (Node3D) clamps to `map_size = 256 m`. `traffic.gd` moves cars along road cells.
- Save/load JSON, `FORMAT_VERSION` 4, F5/F9, autosave F10.

**Goal.** Replace the flat 64 × 64 map with a generated 256 × 256 world (1,024 m across) made from a seed that is saved: plains, forest, hills, mountains, a river and an ocean on one side. The world is split into 16 plots of 64 × 64; the player starts with one plot next to the river and buys neighbours in a Land view (K). Every per-cell system scales to the new size, and old saves load as a flat world with the city in a middle plot.

### Assumptions

- Work on a new branch `phase-12-generated-world` made from `phase-11-multi-cell`.
- Heights are whole steps of **1 m**. Step 0 = water bed, 1 = plains, 2–3 = hills, 4–8 = mountains. Kenney tiles stay flat on top of each step.
- The ocean is on the **west** side (low x). The river starts at the east edge and flows west into the ocean. It is 2 cells wide and its water cells are step 0.
- River cells store a flow order (0 at the source, counting up towards the sea) in a `PackedInt32Array`; -1 for other cells. Nothing uses it yet.
- Forest is a flag on plains or hill cells, not its own height. Building on a forest cell clears the forest for good.
- Cost rules: a footprint touching any hill cell costs +50%; each forest cell in it adds $20. Roads pay the same rules per cell.
- Mountains, river and ocean cannot be built on. A building's footprint must be all one height ("Not flat" otherwise). A building only connects to a road at its own height.
- Roads connect at the same height. A **ramp** is a road on the lower cell that rises 1 step towards a road on a higher cell. It forms automatically when a road is placed next to a road one step higher. Two steps or more never connect.
- Plots are numbered (px, pz) with 0–3 on each axis. Price = $15,000 × 1.6^(owned − 1): $15,000 with 1 owned, $24,000 with 2, and so on.
- Milestones for plots, by distance from the start plot (counting diagonal steps as 1): distance 1 needs none, distance 2 needs **Town**, distance 3 needs **City**. Only plots that share an edge with an owned plot can be bought.
- A new game picks a random seed; `WorldMap.fixed_seed` (Inspector) can force one for testing. The world generator has a version number saved with the seed, so a changed generator never silently changes old cities.
- Old saves (version 1–4) load as a **flat** world (all plains, step 1, no river, no forest) with the old 64 × 64 city moved by +64 cells into plot (1, 1). Only that plot is owned.
- Gamepad: the Land view toggles with D-pad down (button 12), which is free while the build menu is closed.
- Saves become `FORMAT_VERSION` 5 with `world` (seed, generator version, flat flag, cleared forest cells) and `plots` (owned list).

### How to work

- Follow the build order in section 5 one step at a time. Stop after each step so I can test.
- Do not touch files outside this feature without asking. The files in section 4 are the ones you may change.
- Never invent engine APIs. If unsure that a name exists in Godot 4.8, say "(verify the exact name in your engine version)".
- Keep everything statically typed, and put tuning numbers in `@export` variables or a `.tres` file.

## 2. Player experience

A new game opens over a green river valley. To the west the ground drops into a blue ocean; to the east the land climbs in 1 m steps into grey mountains. Dark green forests cover parts of the plains. The player's plot is a clear 256 m square next to the river; everything outside it is land they don't own yet.

They build roads and houses as before. A road dragged up a hill turns into a ramp piece where it climbs a step. Building on a forest costs a little more, and the trees disappear. Hills cost half as much again. A click on a mountain or the water shows a red ghost with "Can't build here".

When the city grows, they press K. The camera stays put and the map gets a plot overlay: owned plots are clear, buyable neighbours glow yellow with their price, and plots still behind a milestone are red with "Needs Town". Clicking a yellow plot opens a small panel "Buy this plot for $15,000?". Buy plays the build thunk, the money drops and the plot turns clear.

**First 30 seconds:**
1. The game starts. The camera looks at the start plot; a river runs through or beside it.
2. Press B, pick Road, drag a road along the river bank. It costs $10 per cell.
3. Drag a road up onto a hill step. The lowest road cell becomes a ramp; the cost label shows the +50% hill price.
4. Try to build on the river: the ghost is red with "Can't build here".
5. Try to build in the next plot: red with "Buy this land first (K)".
6. Press K. Neighbour plots show "$15,000". Click one, then Buy. With $20,000 you can afford it.

## 3. Exact mechanics

**Terrain types**

| Type | Height steps | Buildable | Cost rule | Colour |
|---|---|---|---|---|
| Ocean | 0 | No | — | Blue water above it |
| River | 0 | No | — | Blue water above it |
| Plains | 1 | Yes | Base cost | Grass `(0.36, 0.6, 0.3)` |
| Hills | 2–3 | Yes | +50% | Olive `(0.5, 0.58, 0.3)` |
| Mountains | 4–8 | No | — | Grey to white |
| Forest (flag) | on plains or hills | Yes | +$20 per cell, clears it | Trees on top |

**Generation (in this order, all from one `RandomNumberGenerator` and `FastNoiseLite` (Godot's built-in noise generator) seeded with the seed):**
1. Height noise: `FastNoiseLite`, Simplex, frequency 0.008, 4 octaves. Value e in 0–1, plus a rise of 0.35 × x / 256 towards the east.
2. Coast line: x < 20 + 8 × noise(y) is ocean (step 0). Cells within 4 cells of the coast are plains.
3. Steps: e < 0.48 → 1, < 0.60 → 2, < 0.70 → 3, otherwise 4 + (e − 0.70) × 25, capped at 8.
4. River: starts at x = 255, z from the RNG between 64 and 192. Each step moves one cell west; z wanders by at most 1 cell, following a 1D noise. Side steps add an extra cell so the river is always connected through edges. Every river cell and the cell south of it become River, step 0, with the next flow order.
5. Forest: a second noise (frequency 0.03) above 0.2 on plains and hills.
6. Start plot: the plot with river cells and the most buildable cells.

**Plots: state list**

| State | Enters when | Leaves when |
|---|---|---|
| Owned | Start plot, or bought | Never |
| Buyable | Shares an edge with an owned plot and its milestone is reached | Bought |
| Locked by milestone | Shares an edge but the milestone is missing | Milestone reached → Buyable |
| Far | Shares no edge with an owned plot | A neighbour is bought |

**Land view (K)**

| State | Enters when | Leaves when |
|---|---|---|
| Off | Start, K, Esc | K pressed |
| On | K pressed | K or Esc; picking a build tool also turns it off |
| Buy panel open | Click a Buyable plot in the Land view | Buy, Close, Esc |

**Input**

| Action | Keyboard / mouse | Gamepad | Effect |
|---|---|---|---|
| `toggle_land_view` (new) | K | D-pad down | Land view on/off |
| Pick a plot | Left click in the Land view | — | Opens the buy panel |
| Buy | Buy button | A on the focused button | Pays and owns the plot |
| Close | Close button / Esc | B | Closes the panel |

**Starting values**

| Value | Number | Edited in | Why |
|---|---|---|---|
| World size | 256 × 256 cells (1,024 m) | `WorldMap.world_size` | 16 plots of 64 |
| Plot size | 64 × 64 cells | `LandPlots.plot_cells` | Same as the old map |
| Height step | 1.0 m | `WorldMap.step_height` | Low enough for ramps, clear to read |
| First plot price | $15,000 | `LandPlots.base_price` | Below the $20,000 start money |
| Price factor | × 1.6 per plot owned | `LandPlots.price_factor` | Requested |
| Milestone at distance 2 / 3 | Town / City | `LandPlots.milestone_for_distance` [0, 0, 2, 3] | Ties growth to land |
| Hill cost | +50% | `CityGrid.hill_cost_factor` = 1.5 | Requested |
| Forest clearing | $20 per cell | `CityGrid.forest_clear_cost` | Requested |
| Water level | 0.6 m | `TerrainView.water_height` | Covers step 0, below plains |
| Camera max height | 200 m | `CameraRig.max_height` | Sees about one plot and its neighbours |

## 4. Technical plan

| Script / asset | Type | Responsibility | Key members |
|---|---|---|---|
| `world/world_map.gd` (new) | Node, `class_name WorldMap` | Holds and generates the terrain | `world_size`, `step_height`, `seed`, `heights: PackedByteArray`, `terrain: PackedByteArray`, `forest: PackedByteArray`, `river_order: PackedInt32Array`, `generate(seed)`, `make_flat()`, `height_at(cell)`, `is_buildable(cell)`, `clear_forest(cell)`, signals `world_changed`, `forest_cleared(cell)` |
| `world/terrain_view.gd` (new) | Node3D, `class_name TerrainView` | Draws the world | Builds one ArrayMesh (a mesh made from arrays of points in code) of step tops and side walls with vertex colours, a water plane, and a MultiMesh of trees |
| `world/land_plots.gd` (new) | Node, `class_name LandPlots` | Plot ownership and prices | `owned: PackedByteArray(16)`, `start_plot`, `plot_of(cell)`, `state_of(plot)`, `price()`, `problem(plot) -> String`, `buy(plot) -> bool`, signal `plot_bought(plot)` |
| `world/land_view.gd` (new) | Node3D, `class_name LandView` | K overlay | 16 tinted quads and 16 Label3D price tags; `toggle()`, `plot_clicked(plot)` |
| `ui/plot_panel.tscn` + `.gd` (new) | PanelContainer | Buy panel | Label, Buy, Close |
| `scripts/city_grid.gd` | Node3D | Grid at 256 | `world`, `plots`, `cell_to_world` uses the height, `buildable_problem(anchor, size)`, `extra_cost(anchor, size)`, ramp logic, `road_links` per cell |
| `scripts/building.gd` | Node3D | Ramp data | `ramp_dir: int` (-1 = flat, 0–3 = N, E, S, W rises) |
| `scripts/kenney_models.gd` | RefCounted | Ramp model | A tilted road slab part |
| `scripts/city_renderer.gd` | Node3D | Parts with tilt | Optional `"tilt"` in a part |
| `scripts/builder.gd` | Node3D | Ray to terrain, rules | Ray steps up to the cell's height; uses the grid's problems and costs |
| `scripts/simulation.gd` | Node | Traffic | The search only moves between linked road cells |
| `scripts/land_value_overlay.gd` | MeshInstance3D | Overlay at 256 | Fills the image from bytes in one call |
| `scripts/camera_rig.gd` | Node3D | 1,024 m map | `map_size`, `focus(world_position)` |
| `scripts/save_game.gd` | Node | Save v5 | `world`, `plots`, old-save shift |

**Communication.** `WorldMap.world_changed` → `TerrainView` rebuilds, `CameraRig` re-centres, `LandView` rebuilds. `WorldMap.forest_cleared(cell)` → `TerrainView` hides that tree. `LandPlots.plot_bought(plot)` → `LandView` refreshes, HUD shows "Plot bought". `Bank.milestone_reached` → `LandView` refreshes. The Builder asks `CityGrid` for the reason a spot can't be built and the extra cost; it never reads terrain arrays itself.

**Data layout.** Every per-cell array is indexed `z * 256 + x` and sized `world_size²` = 65,536 entries. Heights, terrain and forest are `PackedByteArray` (64 KB each), river order is `PackedInt32Array` (256 KB). `road_links[i]` holds the road mask bits of road cell i so the traffic search can check links without touching nodes.

### Scenes, resources and project settings to create by hand

1. **Project → Project Settings → Input Map** → add `toggle_land_view` → + Key K → + Joypad Button → D-pad Down.
2. Open `main.tscn`. Select the root → right-click → Add Child Node → Node → rename `WorldMap`, attach `world/world_map.gd`. Add Node3D `TerrainView` (script `world/terrain_view.gd`), Node `LandPlots` (`world/land_plots.gd`) and Node3D `LandView` (`world/land_view.gd`).
3. In the Inspector, drag `WorldMap` into CityGrid → World, TerrainView → World, LandPlots → World; drag `LandPlots` into CityGrid → Plots and HUD → Plots; drag `Bank` into LandPlots → Bank.
4. Set CityGrid → Grid Size to 256 and CameraRig → Map Size to 1024, Max Height to 200.
5. Open `hud.tscn` → instance `ui/plot_panel.tscn` under the HUD root, hidden.
6. Physics: none needed. The mouse ray is computed by hand against the step heights, so no collision shapes are added and Jolt settings stay as they are.

### Why this approach

The terrain lives in flat byte arrays, not in nodes, because 65,536 cells as nodes would cost far too much memory and time. Drawing it as one generated mesh with vertex colours keeps it to one draw call. The alternative was a GridMap (Godot's node for placing tiles on a 3D grid) with Kenney tiles per cell: it would look nicer up close, but 65,536 tiles plus cliff pieces are slow to build and hard to keep in sync with the arrays. Whole-number heights were chosen over smooth slopes because Kenney models are flat tiles; smooth ground would need tilted buildings. Saving the seed, not the terrain, keeps saves small (the terrain is 200 KB per city otherwise); the cleared forest cells are saved because they are the only change the player makes.

## 5. Build order

1. **WorldMap at 256.** Create `WorldMap` with flat generation only, set the grid, simulation arrays, overlay and camera to 256 / 1,024 m, and move the start view to plot (1, 1).
   Test: start the game. The grass reaches 1,024 m; build anywhere; L, T and H views cover the whole map; a month takes under 15 ms.
2. **Generation and terrain mesh.** Heights, ocean, hills, mountains, river with flow order, forest, the step mesh, water plane and trees.
   Test: start 3 times with `fixed_seed` 0 (random): 3 different worlds. Set `fixed_seed` 42 twice: the same world.
3. **Heights for building.** `cell_to_world` uses the height, the mouse ray finds the right step, footprints must be flat and buildable, hills +50%, forest +$20 and cleared.
   Test: build a house on a hill: cost $150 and it stands on top of the step. Try a mountain: "Can't build here".
4. **Roads, ramps and traffic links.** Same-height links, automatic ramps, tilted ramp model, traffic search uses `road_links`.
   Test: drag a road from plains up a 1-step hill: one ramp piece appears and cars drive over it. A 2-step cliff stays unconnected.
5. **Plots and ownership.** `LandPlots`, start plot by the river, building only on owned plots.
   Test: build at the edge of the start plot (works) and one cell across it ("Buy this land first (K)").
6. **Land view and buying.** K overlay, price tags, milestone locks, buy panel.
   Test: press K, click a neighbour: "Buy this plot for $15,000?". Buy: money −15,000, the next one costs $24,000.
7. **Save and load.** Version 5 with seed, cleared forest and owned plots; old saves flat with the city in plot (1, 1).
   Test: F5, F9: same world, same plots, cleared forest stays cleared. Load a phase 11 save: flat world, the city sits in plot (1, 1) and works.

## 6. Game feel

- **Terrain:** step walls are 15% darker than their top colour, so each height reads at a glance from 200 m.
- **Water:** a flat plane at 0.6 m, colour `(0.2, 0.45, 0.75)` with 80% alpha.
- **Trees:** Kenney `grass-trees.glb` and `grass-trees-tall.glb` alternating by cell, drawn with one MultiMesh each; cleared trees vanish instantly.
- **Ramps:** a 4 m road slab tilted 14° (1 m over 4 m), same asphalt colour as the roads.
- **Land view:** quads 0.3 m above the highest step in the plot. Owned: no quad. Buyable: yellow `(1, 0.85, 0.3)` at 30%. Locked: red `(0.9, 0.3, 0.25)` at 30%. Far: grey at 45%. Price labels 48 px, always facing the camera. The overlay fades in over 0.2 s.
- **Sound:** buying plays the thunk; a refused buy plays the error buzz.
- **Camera:** the start view is the start plot's centre at 80 m height; K does not move the camera.
- **UI:** the buy panel shows price, plot number and the reason it's locked if any, centred at the bottom above the bottom bar.

## 7. Edge cases and common bugs

- A per-cell array still sized 64 × 64 → always size from `grid.grid_size`; search the project for `64` and `256.0` and replace numbers with the grid's values.
- Mouse picks the wrong cell on a high step → intersect the ray with y = 0, read that cell's height, intersect again at that height; repeat 3 times.
- A building half on a hill step floats or sinks → require every footprint cell to have the same height.
- A ramp joins two roads two steps apart → only link when the edge heights match exactly.
- A T-junction turns into a ramp when a higher road is placed next to it → only turn a road into a ramp if its other links are only on the opposite side.
- Traffic drives up a cliff → the search must check `road_links` bits, not just "both cells are roads".
- Forest cleared by a building comes back after loading → save the cleared cells and apply them after generating.
- Old save shifted twice or not at all → shift only when `version < 5`, before placing the buildings.
- Same seed gives a different world → use only the seeded RNG and noise, never `randf()` during generation.
- The land value overlay update loops 65,536 `set_pixel` calls (about 40 ms) → build a `PackedByteArray` and create the image from it in one call.

## 8. Performance limits

- Frame time: 16.6 ms at 60 fps on a mid PC with the whole world in view at 200 m.
- Generation: under 1.5 s for the whole world in the exported game (checked with `Time.get_ticks_msec()` before and after, printed to the Output panel).
- Terrain draw calls: 1 for the ground, 1 for water, 2 for trees. Up to about 15,000 tree instances.
- Monthly simulation: under 15 ms with 2,000 buildings on the 256 map (was 4–9 ms on 64; per-cell arrays are 16× bigger).
- Memory: per-cell arrays under 2 MB in total.
- Avoid: per-cell nodes, per-frame loops over all cells, `set_pixel` loops.
- Measure with **Debugger → Profiler** and **Debugger → Monitors** (FPS, draw calls, video memory).

## 9. Out of scope

- Bridges over the river, tunnels and terraforming: big features on their own.
- Water flowing, flooding or boats: the river flow order is only stored for later.
- Smooth or diagonal slopes: whole steps only, so Kenney tiles stay flat.
- Selling plots, plot-specific prices or resources.
- Mountain and beach models: colours and steps only for now.

### Later phases

- Bridges and water-side land value bonus using the flow order.
- Ports on the ocean, plot resources (wood from forest).
- Nicer cliffs and rocks with Kenney nature models.

## 10. Acceptance checklist

- [ ] A new game shows a 1,024 m world with ocean on the west, a river from the east and grey mountains.
- [ ] Two new games give two different worlds; with a fixed seed they are identical.
- [ ] The start plot is next to the river and the camera starts over it.
- [ ] Clicking water or a mountain with a build tool shows "Can't build here".
- [ ] A small house on a hill costs $150 (+50%) and stands on top of the step.
- [ ] A small house on a forest cell costs $120 and its trees disappear.
- [ ] A road dragged up one step gets one ramp piece and cars use it; a two-step cliff never connects.
- [ ] Building outside owned plots shows "Buy this land first (K)".
- [ ] K shows owned, buyable (price), locked ("Needs Town") and far plots.
- [ ] Buying the first neighbour costs $15,000, the next $24,000.
- [ ] A distance-2 plot is locked until the Town milestone, then buyable.
- [ ] L, T and H views and land value cover the whole 256 × 256 map.
- [ ] F5 then F9 restores the same world, cleared forest and owned plots.
- [ ] A phase 11 save loads as a flat world with the city in plot (1, 1).
