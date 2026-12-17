# City builder prototype — build brief

## 1. Role and project context
You are a senior Godot 4 developer and a patient teacher. You are helping a beginner build the first playable prototype of a 3D city builder.

**Project**
- Engine: Godot 4.8, statically typed GDScript
- Genre: city building simulation
- View: 3D, top-down angled camera (like a strategy game)
- Platform: PC, mouse and keyboard
- What exists: nothing. Start from a new empty Godot project with the Forward+ renderer.

**Goal of this task.** Build the smallest version of the city builder that is fun to play. The player starts with a small budget on an empty flat map and builds roads, homes, factories and offices. A demand meter shows what the city needs. People move in, buildings level up by themselves, and money comes in from taxes. If the money stays below zero for too long, the game is lost. If the city reaches 1,000 people, the game is won.

### Assumptions
- Building is on a square grid of 64 × 64 cells. Each cell is 4 m × 4 m. Every building fills exactly 1 cell.
- Buildings are placeholder boxes in a different colour for each type. Real 3D models come later.
- Time runs in "months". One month is 10 real seconds at normal speed.
- Every resident is a worker. There are no children, ages or education yet.
- A building only works if it touches a road on one of its 4 sides.

### How to work
- Follow the build order in section 5 exactly. Do one step, then **stop** and tell me what to test. Wait for me before you continue.
- Explain every Godot term the first time you use it, in plain words in brackets.
- Give me editor click paths for anything I must do by hand, for example: Scene dock → + → Node3D.
- Keep each step small (about 30 minutes of work for me).
- Do not create or change files outside this project, and do not add plugins.
- Never invent Godot functions, nodes or settings. If you are not sure a name exists in Godot 4.8, describe what it must do and write "(verify the exact name in Godot 4.8)".

## 2. Player experience
The player looks down at a green, empty map from above, a bit like a model city on a table. A bar at the top shows money, population, the month and three demand bars (Homes, Factories, Offices). Along the bottom is a toolbar: Road, Home, Factory, Office, Bulldoze.

The player drags out a road. Then they click empty cells next to it to place homes. Small green boxes appear. After a few months, people move in and the population counter goes up. The Factories demand bar fills, so the player builds some yellow factories, and later blue offices. Money starts to rise. When a home is full and the area is nice, it grows taller (level 2, then level 3) with a short "pop" animation and a sound. The player learns to keep factories away from homes, because smoke stops homes from growing.

**First 30 seconds**
1. The game starts with 20,000 money, 0 people and the Home demand bar half full.
2. The player presses 1 (Road) and drags a line of road across the map. A ghost preview shows the cost before they let go.
3. The player presses 2 (Home) and clicks 6 cells beside the road. Each one turns green and the money goes down.
4. Ten seconds later, month 2 begins and the first residents move in. The population counter rises: 0 → 4 → 9.
5. The Factories demand bar starts to fill. The player now knows what to build next.

## 3. Exact mechanics

### Building rules
- A building can only be placed on an empty cell. It must touch a road on one of its 4 sides (not diagonally).
- Roads can be placed on any empty cell. A road is placed by dragging: the drag goes in a straight line along one axis.
- Bulldoze removes a road or building and refunds 50% of its cost. A building that loses its road keeps its people but stops paying taxes until it is connected again.

### Building types
| Type | Cost | Holds at level 1 / 2 / 3 | Colour |
|---|---|---|---|
| Road | 10 per cell | – | grey |
| Home | 100 | 4 / 10 / 20 residents | green |
| Factory | 300 | 8 / 16 / 30 jobs | yellow |
| Office | 400 | 6 / 15 / 30 jobs | blue |

### Monthly simulation (runs once every month)
1. **Count up:** population, factory jobs and office jobs (filled and empty).
2. **Demand** (each value runs from -1 to +1 and is shown as a bar):
   - Homes demand = clamp((total jobs − population + 20) / 50, −1, 1). The +20 means people want to come even before there are jobs, so the game can start.
   - Factories demand = clamp((population × 0.6 − factory jobs) / 40, −1, 1)
   - Offices demand = clamp((population × 0.4 − office jobs) / 40, −1, 1)
3. **Moving in:** if Homes demand > 0, each connected home with free space gains max(1, round(free space × 0.25 × Homes demand × attractiveness)) residents.
4. **Moving out:** if population is more than total jobs + 10, the homes with the most residents each lose 1 resident (at most 5% of the population each month).
5. **Jobs:** workers fill factory jobs first, then office jobs, nearest buildings first (straight-line distance is fine for now).
6. **Money:**
   - Income: 2 per resident + 3 per filled job.
   - Upkeep: 1 per road cell, plus 2 per building.
7. **Level-up check:** a building goes up one level (max 3) when all of these are true:
   - it is at least 90% full,
   - it is connected to a road,
   - the city population is at least 100 (for level 2) or 400 (for level 3),
   - for homes only: there is no factory within 3 cells (smoke).
   Levelling up is free. At most 5 buildings level up per month, so the change is gradual.
8. **Lose and win:** if money is below 0 for 3 months in a row, it is game over. If population reaches 1,000, the player wins.

**City attractiveness** (0 to 1) = 0.5 + 0.25 × (share of homes with no factory within 3 cells) + 0.25 × (share of buildings connected to a road). This is the "how well you built the city" score. It speeds up moving in.

### States
| State | Trigger in | Trigger out |
|---|---|---|
| Playing | game starts, or unpause | Space pauses; game over or win |
| Paused | Space or the Pause button | Space or a speed button |
| Game over | money below 0 for 3 months | Restart button |
| Won | population reaches 1,000 | Keep playing, or Restart |

### Input
| Action | Keyboard / mouse | Effect |
|---|---|---|
| Pan camera | W A S D, or the mouse at the screen edge | moves the view |
| Zoom | mouse wheel | camera moves closer or further away |
| Rotate | Q / E | turns the view 90° |
| Choose tool | 1 Road, 2 Home, 3 Factory, 4 Office, 5 Bulldoze | changes the tool |
| Place | left click (drag for roads) | builds |
| Cancel | right click or Esc | clears the tool |
| Pause | Space | pauses or unpauses |
| Speed | buttons ×1 and ×3 | changes the speed |

### Starting values
| Value | Number | Where it is edited | Why |
|---|---|---|---|
| Starting money | 20,000 | Simulation node, Inspector | about 60 homes and a road network, so early mistakes don't end the game |
| Month length | 10 s | Simulation node | fast enough to see growth, slow enough to plan |
| Grid size | 64 × 64 | CityGrid node | enough room without slowing anything down |
| Cell size | 4 m | CityGrid node | readable boxes from the default zoom |
| Smoke radius | 3 cells | Simulation node | forces you to plan zones without being strict |
| Camera height | 20 to 120 m | CameraRig node | close detail up to whole-city view |

## 4. Technical plan

### Scenes and scripts
| File | Root node (type) | What it does |
|---|---|---|
| `main.tscn` | `Node3D` | Holds everything below. Starts the game. |
| `building_type.gd` | `Resource` (class_name `BuildingType`) | Data for one building type: id, name, kind (ROAD, HOME, FACTORY, OFFICE), cost, capacity per level (Array[int]), colour. Saved as `.tres` files in `res://data/`. |
| `city_grid.gd` | `Node3D` (class_name `CityGrid`) | Stores which building is on each cell in a `Dictionary[Vector2i, Building]`. Converts between grid cells and world positions. Checks road connections. Signals: `building_placed(building)`, `building_removed(building)`. |
| `building.gd` | `Node3D` (class_name `Building`) | One placed building: type, cell, level, occupants, connected flag. Has a `MeshInstance3D` child box whose height = level × 3 m. Function: `set_level(new_level)` plays the pop tween. |
| `simulation.gd` | `Node` (class_name `Simulation`) | Owns money, population, demand and the month `Timer`. Runs the monthly steps from section 3. Signals: `month_passed(stats: Dictionary)`, `money_changed(amount: int)`, `game_over()`, `game_won()`. |
| `builder.gd` | `Node3D` (class_name `Builder`) | The player's build tool: reads the mouse, shows the ghost preview, asks CityGrid if a cell is free, charges money through Simulation, and places or removes buildings. |
| `camera_rig.gd` | `Node3D` with a child `Camera3D` | Pan, zoom and 90° rotation. |
| `hud.tscn` / `hud.gd` | `CanvasLayer` with `Control` children | Top bar (money, population, month, 3 demand bars), toolbar, speed buttons, and game over or win panel. |

### How the parts talk
- Parts talk with **signals** (messages a node sends out that other nodes can listen to). The HUD listens to `Simulation.month_passed` and `money_changed`. It never asks for data every frame.
- `Builder` gets references to `CityGrid` and `Simulation` through `@export` variables set in the Inspector. Don't use autoloads (global scripts): with only one scene they are not needed, and they hide where data comes from.

### Mouse to grid
Turn the mouse position into a ray with `Camera3D.project_ray_origin` and `project_ray_normal`. Find where it hits the flat ground with `Plane(Vector3.UP, 0).intersects_ray(...)`. Then do `floor(position / cell_size)` to get the cell. No physics bodies are needed.

### Why this approach
Another way is to use Godot's `GridMap` node with physics collision for clicking. It was rejected because GridMap stores only meshes, not game data like level and occupants, so we would still need our own dictionary. Plain maths on a flat plane is also simpler and faster than physics raycasts. Keeping the numbers in `BuildingType` resources means balance can be changed in the Inspector without touching code.

### Scenes, resources and project settings to create by hand
- Project → Project Settings → Input Map: add `pan_left`, `pan_right`, `pan_up`, `pan_down`, `rotate_left`, `rotate_right`, `tool_road`, `tool_home`, `tool_factory`, `tool_office`, `tool_bulldoze`, `cancel`, `pause` with the keys from section 3.
- FileSystem dock → right-click `res://data/` → New Resource → BuildingType: make `road.tres`, `home.tres`, `factory.tres`, `office.tres` with the values from section 3.
- A `MeshInstance3D` ground plane of 256 m × 256 m with a green `StandardMaterial3D`, plus a `DirectionalLight3D` and a `WorldEnvironment`.
- Project Settings → Application → Run → Main Scene: `main.tscn`.

## 5. Build order
1. **Ground and camera.** Create `main.tscn`, the ground, the light and the camera rig with pan, zoom and rotate.
   Test: press Play. WASD moves the view, the wheel zooms between 20 m and 120 m, and Q/E turn the view 90°.
2. **Grid and mouse.** Add CityGrid and Builder. Show a white outline box on the cell under the mouse.
   Test: move the mouse. The outline snaps from cell to cell and never leaves the 64 × 64 map.
3. **Roads and buildings.** Add the BuildingType resources and placing with tools 1 to 5. Roads drag in a straight line. Buildings need a road next to them. Bulldoze removes things.
   Test: a home next to a road places, a home away from a road shows a red ghost and does nothing, and bulldozing removes it.
4. **Money and HUD.** Add Simulation with starting money and the HUD top bar and toolbar. Placing costs money. Bulldozing refunds 50%.
   Test: start with 20,000. Placing 1 home makes it 19,900. With not enough money, the ghost turns red.
5. **The monthly simulation.** Add the month timer, population, jobs, demand, taxes and upkeep from section 3. Add pause and speed.
   Test: build 10 homes by a road. Within 3 months people move in, the Factories bar rises, and money goes up each month.
6. **Level-ups and smoke.** Add the level-up rules and the factory smoke radius.
   Test: with 100 or more people, full homes grow taller. A home 2 cells from a factory stays at level 1.
7. **Win, lose and polish.** Add game over, win, restart and the game feel items from section 6.
   Test: spend all the money on roads. After 3 months the game over panel shows, and Restart resets everything.

## 6. Game feel
- **Placing:** the box scales from 0.8 to 1.0 in 0.12 s (Tween, ease out back), with a short soft "thunk" sound and a slightly different pitch each time (0.9 to 1.1).
- **Level-up:** the box grows to its new height over 0.4 s with a small bounce, plus a light "chime" sound.
- **Ghost preview:** 50% see-through, green when valid and red when not. Shows the cost next to the mouse.
- **Money:** green "+X" text floats up from the top bar each month when money rises, and red "−X" when it falls. When money is below 0, the counter turns red and pulses.
- **Camera:** pan speed grows with zoom height (fast when far away). Zoom is smoothed with lerp over about 0.15 s.
- **Demand bars:** they move smoothly to the new value over 0.5 s, never jump.

## 7. Edge cases and common bugs to avoid
- Clicking a button on the HUD also places a building underneath it → check for the GUI first (handle building in `_unhandled_input`, and set the HUD's background Controls to Mouse Filter = Pass or Stop correctly).
- Dragging a road over existing buildings → skip cells that are taken. Charge only for the cells actually placed.
- Integer division making demand always 0 → use floats in the demand formulas.
- Bulldozing a road disconnects buildings but they keep paying → recheck connections for the 4 neighbours of any removed road.
- Speed ×3 makes the simulation skip months → change `Timer.wait_time`, don't run the month code several times per frame.
- Pressing Restart leaves old nodes behind → free all Building nodes and clear the Dictionary, or simply reload the scene.
- Population going negative when people move out → clamp to 0.
- Mouse ray parallel to the ground returns null → check for null before using the hit point.

## 8. Performance limits
- Target 60 fps (16.6 ms per frame) on a mid-range PC.
- Up to 4,096 cells and about 2,000 buildings. Each building is one `MeshInstance3D`, which is fine at this size.
- The monthly simulation must take under 2 ms. Do the smoke check with a loop over nearby cells (7 × 7), not over every factory in the city.
- No code in `_process` except the camera and the ghost preview.
- Measure with Debugger (bottom panel) → Profiler and Monitors (watch "Process time" and "Draw calls").

## 9. Out of scope
- Parks, government buildings, schools, education and intelligence → planned for later phases, after the core loop is fun.
- Real 3D models, traffic, cars and people walking → too much work for a prototype.
- Save and load, menus, settings → not needed to test whether the game is fun.
- Gamepad support → PC with a mouse first.

### Later phases
- **Phase 2:** parks and land value. Parks raise the value of nearby cells, and level 3 homes need high land value.
- **Phase 3:** education. Schools and a university give citizens an education level ("intelligence"). Level 2 and 3 offices need educated workers.
- **Phase 4:** government buildings. City hall, police and fire stations with a service radius, monthly upkeep and unlocks.
- **Phase 5:** save and load, real building models, and MultiMesh rendering for big cities.
- **Phase 6:** traffic and road types (small road, avenue).

## 10. Acceptance checklist
- [ ] WASD pans, the mouse wheel zooms, and Q/E rotate the camera.
- [ ] The cell outline follows the mouse and snaps to the grid.
- [ ] Dragging with the road tool places a straight road and charges 10 per cell.
- [ ] A home can't be placed away from a road (red ghost, no money spent).
- [ ] Bulldoze removes a building and refunds 50%.
- [ ] Clicking the HUD never places a building behind it.
- [ ] 10 homes by a road gain residents within 3 months.
- [ ] The Factories demand bar rises as population grows.
- [ ] Money changes once per month and matches taxes minus upkeep.
- [ ] A full home grows to level 2 once the city has 100 people.
- [ ] A home within 3 cells of a factory stays at level 1.
- [ ] Space pauses the game, and ×3 makes months pass 3 times faster.
- [ ] 3 months below 0 money shows game over, and Restart resets the city.
- [ ] Reaching 1,000 people shows the win panel.
