# City Builder

A small 3D city builder prototype made in **Godot 4.8** with statically typed GDScript.
The full design is in [`docs/city-builder-prototype.md`](docs/city-builder-prototype.md).


## Play it (Windows)

**[Download City Builder for Windows, with the F3 performance panel](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-performance-step1-windows.zip)** (newest version, phase 16 step 1, about 40 MB zip)

![A roundabout: cars go round anticlockwise, the arrows show the way](docs/screenshots/traffic/ring.png)

Older versions: [phase 15, traffic improvements](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-traffic-windows.zip), [phase 14, water and sewage](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-water-sewage-windows.zip), [phase 13, electricity](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-electricity-windows.zip), [phase 12, generated world and land plots](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-generated-world-windows.zip), [phase 11, 2×2 apartment blocks](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-multi-cell-windows.zip), [phase 10, endless mode and the bank](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-endless-bank-windows.zip), [phase 9, per-home happiness](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-happiness-windows.zip), [phase 8, build menu](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-build-menu-windows.zip), [phase 7, Kenney look with the old toolbar](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-kenney-windows.zip), [simple block models](https://github.com/danielY0rdan0v/city-builder/raw/windows-build/CityBuilder-windows.zip)

1. Download the zip and unzip it.
2. Double-click **CityBuilder.exe**. You don't need to install anything.
3. If Windows says "Windows protected your PC", click **More info → Run anyway**.

Controls: WASD to move, mouse wheel to zoom, Q/E to turn, B for the build menu, M for the bank, K to buy land, P for the power view, U for pipes. The game never ends unless the bank takes your city.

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
| Build menu | B or the Build button. Z / X switch tabs, Esc closes. Gamepad: Y, bumpers, D-pad, A, B |
| Turn a big building | F (gamepad: right stick click) while placing it |
| Choose tool | 1 Road, 2 Small house, 3 Factory, 4 Office, 5 Bulldoze (or a card in the build menu) |
| Build | Left click (drag for roads and bulldozing) |
| Cancel | Right click or Esc |
| Pause | Space or the Pause button; ×1 and ×3 change the speed |
| Park | 6 |
| Land value view | L (or the Land value button) |
| School / University | 7 / 8 |
| City hall / Police / Fire station | 9 / 0 / - |
| Save / Load | F5 / F9 (or the Save and Load buttons) |
| Load the autosave | F10 (the game autosaves every 12 months) |
| Bank | M or the Bank button; gamepad Back. Left / right change the loan amount, Esc closes |
| Inspect a home | Left click it with no tool picked. Esc or a click elsewhere closes the panel |
| Happiness view | H (or the Happiness button); gamepad X |
| Test keys (editor only) | With a home's panel open: F6 prints its breakdown, F7 sets it to 20, F8 to 90 |
| Avenue / Traffic view | R / T |
| Land view | K (or the Land button). Click a plot to see its price and buy it |
| Power view | P (or the Power button). It also shows while a power tool is picked |
| Underground view | U (or the Pipes button): pipes and water status. It also shows while a water tool is picked; Bulldoze then removes pipes |
| One way roads | Direction card (Roads tab): drag along a road to make it one way in the drag direction, drag the same way again for two way; click a cell to cycle |
| Traffic lights / Roundabout | Cards in the Roads tab: click a crossroads for lights (click again to remove), click the middle of a 3×3 area for a roundabout |
| Bridges | Drag a road or avenue over a river or the sea |
| Performance panel | F3 shows frame rate, draw calls and how long each part of the month took; F4 copies the numbers. Frames over 50 ms are written to `perf_log.txt` in the game's user folder (Windows: `%APPDATA%\Godot\app_userdata\City Builder\`) |

## How to play

Start with $20,000. Drag out a road, then put homes next to it. Every 10 seconds a
month passes: people move in, pay taxes, and the demand bars at the top show what the
city wants next (Homes, Factories, Offices). Full buildings grow taller once the city
has 100 people (level 2) and 400 people (level 3). Homes within 3 cells of a factory
get smoke and never grow. There is no win: the city grows through milestones (Small town
at 300 people, Town 1,000, City 5,000, Big city 20,000, Metropolis 50,000), and each one
pays a bonus and raises how much the bank will lend. Loans cost 5% and are paid back over
24 months. After 3 months in debt the bank warns you; after 6 it sends a final notice, and
if you can't (or won't) borrow back above $0, the bank takes your city.

## Build progress

- [x] Step 1: Ground and camera
- [x] Step 2: Grid and mouse (cell outline under the mouse)
- [x] Step 3: Roads and buildings (straight road drag, road rule, bulldoze)
- [x] Step 4: Money and HUD
- [x] Step 5: Monthly simulation, pause and speed
- [x] Step 6: Level-ups and factory smoke
- [x] Step 7: Win, lose, restart and game feel (pop-in, level-up bounce, sounds, floating money)

## Later phases

- [x] **Phase 2: Parks and land value** (branch `phase-2-parks`). Parks cost $150 and $3 a month, need no road, and raise land value within 4 cells. Factory smoke lowers it. Homes on valuable land pay up to 25% more tax, and level 3 homes need land value of at least 60%. Press L to see land value on the map (red = low, yellow = medium, blue = high).
- [x] **Phase 3: Education** (branch `phase-3-education`). Schools ($800, $20 a month) teach up to 60 uneducated residents within 8 cells, and about 15% of them finish each month. A university ($2,000, $50 a month) serves the whole city: up to 120 educated residents, and 10% graduate each month. Educated residents pay $1 more tax, and graduates pay $1 more on top of that. Offices need 30% of people educated to reach level 2, and 15% graduates to reach level 3.
- [x] **Phase 4: Government** (branch `phase-4-government`). The city hall ($1,500, $30 a month) unlocks at 150 people, adds 10% to all taxes, and only one can be built. It unlocks police and fire stations ($600 and $15 a month each, 10-cell range). Once the city has 200 people, homes outside police range lower the city's safety and attractiveness. Level 2+ buildings outside fire range have a small chance each month to burn down. Locked buttons are greyed out, and their tooltip says why.
- [x] **Phase 5: Save and load, building models, MultiMesh** (branch `phase-5-models-save`). Every building now has a simple model made from boxes, roofs, cylinders and spheres: houses with roofs that grow into apartment blocks, factories with chimneys, glass office towers, a domed university and city hall, and police and fire stations. Buildings turn to face their road. Everything is drawn with 4 MultiMeshes (one per shape), so about 2,000 buildings take 4 draw calls. Save with F5 and load with F9. The save file is `user://city_save.json`. The monthly simulation takes about 4 ms with 2,000 buildings plus roads (measured headless), down from about 24 ms before the speed-ups.
- [x] **Phase 6: Traffic and road types** (branch `phase-6-traffic`). Every month, each resident drives to the nearest job along the roads. A small road carries 150 commuters a month, and an avenue ($30, $3 a month) carries 600. Drag an avenue over a road to upgrade it for the difference. Homes whose way to work is jammed, or that can't reach any job, lower the Traffic score, and that lowers attractiveness. Little cars drive the real routes and slow down in jams. Press T to colour roads blue (free), yellow (busy) or red (jammed).

- [x] **Phase 7: Kenney City Kit look** (branch `phase-7-kenney-design`). Buildings and roads use free CC0 models by [Kenney](https://kenney.nl): the [City Kit (Commercial)](https://kenney.nl/assets/city-kit-commercial) for apartment blocks, shops, office towers and the government buildings, and the road, house, garage and park tiles from Kenney's [Starter Kit City Builder](https://github.com/KenneyNL/Starter-Kit-City-Builder). Roads pick the right straight, corner, T or crossing piece by themselves, and avenues get street lights. Homes start as small houses, then become apartment blocks and towers. Each model still has its own MultiMesh, so big cities stay fast. To go back to the block models, set `KenneyModels.enabled = false` in `scripts/kenney_models.gd`.

- [x] **Phase 8: Build menu** (branch `phase-8-build-menu`, brief in [`docs/briefs/build-menu.md`](docs/briefs/build-menu.md)). The 13-button toolbar is now a bottom bar with Build, Bulldoze, Land value and Traffic. Build (or B) slides up a panel with Roads, Homes, Work and Services tabs and one card per building, with a picture rendered from its real model, its cost and one line of text. Cards grey out when you can't afford them and show a lock with the reason when they are locked. The cards are made from the `.tres` files in `data/`, so a new building file gets a card by itself (set its Category and Description in the Inspector).

- [x] **Phase 9: Per-home happiness** (branch `phase-9-happiness`, brief in [`docs/briefs/happiness.md`](docs/briefs/happiness.md)). Every home has a happiness score from 0 to 100: 50 plus 10 each for a park, school, police and fire station in reach, 5 for land value above 0.6, minus 20 for factory smoke, up to 20 for unemployment and 10 for a jammed commute. It moves at most 10 a month towards that target. Happy homes fill faster (x0.5 at 0, x1.5 at 100), level 2 homes need 70 to reach level 3, and below 30 one resident leaves each month. City happiness (the average) replaces attractiveness, and the top bar shows it with a smiley. Click a home to see the reasons, press H to colour homes red to green, and placing a park, school, police or fire station shows a ring of exactly the cells it will reach. Saves are now version 2; older saves load with every home at 50. Tune everything in `config/happiness_config.tres`.

- [x] **Phase 10: Endless mode, milestones and the bank** (branch `phase-10-endless-bank`, brief in [`docs/briefs/endless-bank.md`](docs/briefs/endless-bank.md)). The 1,000 people win is gone. Six milestones (Village, Small town, Town, City, Big city, Metropolis) each pay a one-time bonus, show a gold banner and raise the bank's loan limit ($5,000 up to $1,000,000). Press M for the bank: up to 3 loans at once, 5% interest, 24 monthly payments, and early pay off of what is left. Debt now has 6 months of grace with warnings at 3, then a final notice that lets you open the bank or give up; with no room to borrow it is game over straight away. The game autosaves every 12 months to `user://autosave.json` (F10 loads it). Saves are now version 3; older saves load with the milestone that fits their population and no bonus. Tune it in `bank/bank_config.tres` and `milestones/*.tres`.

- [x] **Phase 11: Buildings bigger than one cell** (branch `phase-11-multi-cell`, brief in [`docs/briefs/multi-cell-buildings.md`](docs/briefs/multi-cell-buildings.md)). A building type now has a size in cells. Big buildings are stored under every cell they cover but counted once everywhere (upkeep, people, traffic, schools). Home is now called Small house, and the new **Apartment block** (2×2, $600, 30 / 55 / 80 people, unlocks at 300 people, $8 a month) sits in the Homes tab. While placing it, the ghost covers its whole footprint, a white bar marks its front, and F turns it. It needs a road along any edge; bulldozing any of its cells removes all of it and refunds $300 once. Saves are now version 4 and store each building's rotation; older saves still load.

- [x] **Phase 12: Generated world and land plots** (branch `phase-12-generated-world`, brief in [`docs/briefs/generated-world.md`](docs/briefs/generated-world.md)). The map is now 256 × 256 cells, made from a seed: ocean on the west, a river from the east, plains, hills on height steps, mountains and forest. The world is split into 16 plots of 64 × 64 cells; you start owning one plot with the river and buy neighbours in the land view (K): $15,000 for the first, then each costs 1.6 times more, and plots further out need Small town or Town. You can't build on water or mountains. Building on hills costs 1.5 times as much, and building on forest costs $20 more per cell to clear it. Roads between two heights one step apart form a ramp by themselves. Saves are now version 5 and store the seed, cleared forest and owned plots; older saves load on a flat world with the old city in plot (1, 1).

- [x] **Phase 13: Electricity** (branch `phase-13-electricity`, brief in [`docs/briefs/electricity.md`](docs/briefs/electricity.md)). A new Utilities tab has the **Windmill** (1×1, $1,000, 40 power, 60 on a hill), the **Coal power plant** (3×3, $12,000, 500 power, needs a road, unlocks at Town, smoke −20 happiness for homes within 6 cells) and the **Wire tower** ($50, carries power 6 cells). Power jumps between buildings up to 2 cells apart; roads and parks don't carry it. Small houses use 1 / 2 / 3, apartments 6 / 10 / 15, factories 8 / 12 / 16, offices 5 / 8 / 12, schools, police and fire 4, university and city hall 8. When a network makes too little, the buildings fewest links from a plant get power first. A new city has 12 months of grace; after that homes without power lose 25 happiness and get no new residents, workplaces give no jobs and services cover nothing. The top bar shows power used / made, dark buildings get a flashing icon, and P colours the city by power. Saves are now version 6; older saves get the 12 months of grace.

- [x] **Phase 14: Water and sewage** (branch `phase-14-water-sewage`, brief in [`docs/briefs/water-and-sewage.md`](docs/briefs/water-and-sewage.md)). The Utilities tab adds the **Water pump** (2×2, $2,000, 80 water), the **Sewage outlet** (1×1, $800, takes 80 sewage) and the **Treatment plant** (3×3, $15,000, takes 400, unlocks at City). All three must touch the river or the sea and need power. **Water pipes** ($5 a cell) are laid in the underground view (U) and can run under roads and buildings; buildings within 2 cells of a pipe join its network. Each building uses as much water as power and makes as much sewage. After a 12-month grace, homes without water lose 25 happiness and get nobody new, without sewage they lose 15; workplaces without water give no jobs and without sewage half. Outlets pollute the river for 40 cells downstream (a treatment plant a tenth as much); a pump in water polluted above 20 gives its whole network dirty water (−30). The top bar shows water and sewage, dry buildings get a flashing drop, and U colours buildings by water. Saves are now version 7.

- [x] **Phase 15: Traffic improvements** (branch `phase-15-traffic`, brief in [`docs/briefs/traffic-improvements.md`](docs/briefs/traffic-improvements.md)). Cars no longer drive through each other: each keeps 6 m to the car in front in its lane, speeds up at 3 m/s² and brakes at 6 m/s², and only as many cars spawn as fit on half the road space. Crossroads (3 or 4 road neighbours) now carry 60% of a road's commuters with no control, 85% with **Traffic lights** ($300, 15 s green each way, 2 s amber, refund $150) and 100% on a **Roundabout** ($400, 3×3 with a fountain island, anticlockwise, cars on the ring go first). The free **Direction** tool makes one way roads with arrows: they carry 1.5 times as much, and the monthly search and the cars never go against them. Roads and avenues can cross water as **bridges** for $30 more per water cell. Without lights, cars wait for an empty crossroads and give way to the car on their right (after 3 s they go anyway, so it never locks up). Saves are now version 8; older saves load with every road two way.

![One way roads with arrows](docs/screenshots/traffic/one-way.png)
![Traffic lights: green north-south, red east-west](docs/screenshots/traffic/lights.png)

- [ ] **Phase 16: Performance** (branch `phase-16-performance`, brief in [`docs/briefs/performance.md`](docs/briefs/performance.md)). Step 1 is done: **F3** opens a performance panel with FPS, the slowest frame of the last 2 s, draw calls, cars, and how long each part of the last month, the build preview, power, water and the autosave took (orange over 4 ms, red over 16 ms). **F4** copies the numbers. Every frame over 50 ms writes a line such as `SLOW 212 ms at month 37: month 96 ms, month: traffic search 80 ms` to `perf_log.txt`. The fixes (graphics setting, tree chunks, no month freeze, cheaper cars, cheaper build preview) come next, based on the numbers.

![The F3 performance panel](docs/screenshots/perf/panel.png)

Each phase branch includes all the phases before it, so `phase-16-performance` is the newest full game.

## Credits

3D models by Kenney (www.kenney.nl), released under CC0. See `assets/kenney/LICENSE.txt`.

## Project layout

| Path | What it is |
|---|---|
| `project.godot` | Project settings, including the Input Map |
| `main.tscn` | Main scene: ground, light, camera rig, grid, simulation, builder, HUD |
| `hud.tscn` | Top bar, bottom bar, build menu, bank window and game over panel |
| `bank/` | The bank (`bank.gd`), loans, its window, the final notice and `bank_config.tres` |
| `milestones/` | One `.tres` per milestone, the list, and the banner |
| `ui/build_menu.tscn`, `ui/build_card.tscn` | The slide-up build menu and one card |
| `scripts/build_menu.gd`, `scripts/build_card.gd` | Tabs, slide animation, card states |
| `scripts/building_catalog.gd` | Finds every building `.tres` file |
| `scripts/building_icons.gd` | Renders the card pictures at startup |
| `scripts/happiness_system.gd`, `config/happiness_config.tres` | Per-home happiness and all its numbers |
| `ui/happiness_panel.tscn`, `scripts/happiness_panel.gd` | The inspect panel for a home |
| `scripts/happiness_view.gd`, `scripts/smiley.gd` | The H view and the top-bar face |
| `scripts/reach_overlay.gd` | The reach ring while placing parks and services |
| `data/*.tres` | Building types (cost, capacity per level, colour). Edit them in the Inspector |
| `scripts/camera_rig.gd` | Pan, zoom and rotate |
| `scripts/city_grid.gd` | What stands on each cell, road connections |
| `scripts/building.gd` | One placed road or building |
| `scripts/building_models.gd` | The simple models, built from basic shapes |
| `scripts/city_renderer.gd` | Draws all buildings with MultiMeshes |
| `scripts/save_game.gd` | Saving and loading |
| `perf/perf_stats.gd`, `perf/perf_monitor.gd` | Timing reports and the F3 panel / slow-frame log |
| `scripts/traffic.gd` | Cars (gaps, lights, giving way), traffic light lamps and the traffic view |
| `scripts/builder.gd` | Mouse to grid, ghost preview, placing and bulldozing |
| `scripts/simulation.gd` | Money, population, demand and the monthly simulation |
| `scripts/hud.gd` | The interface |
| `scripts/sfx.gd` | Placeholder sounds generated in code |
| `shaders/ground_grid.gdshader` | Grass with faint cell lines and the land value overlay |
| `scripts/land_value_overlay.gd` | Colours the ground by land value |
| `world/` | World generator (`world_map.gd`), terrain and trees (`terrain_view.gd`), land plots and the K view |
| `ui/plot_panel.tscn` | The panel for buying a plot |
| `power/` | Power networks (`power_grid.gd`), the P view and the flashing icons |
| `water/` | Pipes, water and sewage networks and pollution (`water_system.gd`) and the U view |
| `docs/` | The design brief and screenshots |
