# Water and sewage — build brief

## 1. Role and project context

You are a senior Godot 4 gameplay programmer who has shipped simulation games. You write statically typed GDScript, keep each feature behind a clean boundary, and explain engine terms in plain words because the developer is a beginner.

**Project.** A 3D top-down city builder for PC in **Godot 4.8**, repo `danielY0rdan0v/city-builder`, newest code on branch `phase-13-electricity`. It has a 256 × 256 grid of 4 m cells (`CityGrid`) on a generated world (`world/world_map.gd`) with an ocean in the west and a river that flows from the east edge to the sea; every river cell has a `river_order` (0 at the source, counting up towards the sea). Buildings are `BuildingType` `.tres` files in `res://data/` with a `Kind`, a `Category` (build menu tab) and a `size`. `Simulation` runs a month every 10 s. `HappinessSystem` adds modifiers per home. Electricity lives in `power/`: `PowerGrid` (union-find networks, closest-first sharing, cached links), the P view (`PowerView`, tints through `Building.tint_override`) and flashing icons (`PowerIcons`, one MultiMesh with a billboard shader). There is a 12-month power grace. Saves are JSON version 6.

**Goal.** Buildings now also need water and sewage. The player places water pumps and sewage outlets by the river or the sea, lays one underground pipe network in a new underground view, and keeps water and sewage capacity above use. Outlets pollute the river downstream, so a pump placed below an outlet sends dirty water to the city; the treatment plant is the late-game fix.

### Assumptions
- **Grace:** water and sewage get their own 12-month grace (`Simulation.water_grace_months`), starting at 12 for new games and for saves made before this phase, counted down monthly and saved. Before it ends there are no penalties, only warnings.
- **Next to water** means a footprint cell shares an edge with a river or ocean cell. This applies to the pump, the outlet **and** the treatment plant (it releases cleaned water).
- The pump and the outlet need no road; the treatment plant needs a road (like the coal plant). All three need power (`Simulation.has_power`). Their power use: pump 10, outlet 4, treatment plant 30.
- Unlocks: pump and outlet from the start, treatment plant at the City milestone (5,000 people).
- Upkeep a month: pump $20, outlet $8, treatment plant $200, pipes $0.
- **Pipes** are not buildings. They are a separate layer of cells (`WaterSystem.pipes`, one byte per cell), so they can sit under roads and buildings. They can't be laid on water cells or on land the player doesn't own. Pipe cells connect through their 4 edge neighbours. Dragging lays a straight line like roads; bulldozing in the underground view removes pipes and refunds half ($2 per cell, rounded down per drag).
- A building (consumer or facility) joins a pipe network when any pipe cell is within 2 cells of its footprint (diagonals count). If it is near two networks it joins the one found first; pipes that touch merge into one network anyway.
- **Use:** each building uses as much water as power (`BuildingType.get_power_use`), and makes the same amount of sewage.
- **Sharing:** per network, water made = sum of working pumps (80 each); sewage capacity = working outlets (80) + working treatment plants (400). When short, buildings whose nearest pipe cell is fewest pipe steps from a working facility of that type get served first, until it runs out. Water and sewage are shared separately.
- **Effects after grace:** no water: home −25 happiness and nobody moves in; factory/office gives 0 jobs. No sewage: home −15; factory/office gives half its jobs (rounded down). Dirty water: home −30. Services are not affected (they keep their power rules).
- **Pollution:** each outlet adds `60 × share of its capacity used` pollution points at its water cell; a treatment plant adds 10% of that per point of its own load (`6 × share used`). On the river the points spread to every river cell from that `river_order` down to 40 orders further, fading linearly to 0. On the ocean they spread to ocean cells within 6 cells, fading linearly. Pollution adds up per cell and is capped at 100.
- **Dirty water:** a working pump touching a water cell with pollution above 20 is "dirty"; if any dirty pump feeds a network, every building with water on that network has dirty water.
- The underground view (U) also shows water status: pipes as blue bars, buildings tinted blue (all fine), orange (no sewage), red (no water), purple (dirty water), facilities cyan. Picking the pipe tool or any water card turns it on, like the power view.
- The new tool and view keys are U (underground view). The pipe tool has a card in the Utilities tab; no number key.

### How to work
- Follow the build order in section 5; finish and test each step before the next.
- Stop after each step so I can test (this time I asked you to build all steps in one go, so run each step's test yourself and report).
- Do not touch files outside this feature without saying why in the commit message.
- Never invent engine APIs. If unsure a name exists in Godot 4.8, say so and describe what it must do.

## 2. Player experience

The Utilities tab gains four cards: Water pump, Sewage outlet, Treatment plant (grey until City) and Water pipe ($5 a cell). The top bar shows a second utility line: "Water 0 / 0 · Sewage 0 / 0" (used / made), with "Water needed in 12 months" under it until the grace ends.

Picking the Water pipe card flips the camera's world into the underground view: buildings fade to pale colours, existing pipes show as dark blue bars on the ground, and the player drags pipe lines under streets for $5 a cell. Placing a pump on the riverbank and an outlet a bit further downstream, then running a pipe between them and the houses, turns the houses blue in the view: they have both. Houses far from any pipe stay red. A small blue drop flashes above every building without water, the same way the power icon flashes.

Later the player notices a dirty-water warning: their new pump sits downstream of an outlet, and the houses it serves turn purple and lose 30 happiness. Moving the pump upstream, or building a treatment plant once the city reaches 5,000 people, fixes it.

**First 30 seconds:** Start a new game. Open B → Utilities: seven cards. Pick Water pump; the ghost is red with "Must be next to water" until it touches the river. Place it. Pick Sewage outlet and place it downstream. Pick Water pipe: the view goes underground; drag a pipe from the pump to the houses. The top bar reads "Water 12 / 80 · Sewage 12 / 80". Press U to leave the view.

## 3. Exact mechanics

**Networks.** Pipe cells are grouped by a union-find over the pipe layer (4-neighbour). Each building with use > 0 or a water facility looks at the 5 × 5 (grown by 2) area around its footprint for a pipe cell and takes that cell's network. Per network: `water_made`, `water_wanted`, `sewage_cap`, `sewage_wanted`. If made ≥ wanted every member is served; else a breadth-first walk over pipe cells from the pipe cells next to working facilities gives each pipe cell a step count, members are sorted by the step count of their nearest pipe cell (bucket sort) and served in that order until the amount runs out.

**Working facility:** placed, next to water, powered (`has_power`), and (treatment plant only) touching a road.

**Building states:** `water` ∈ {OK, NONE}, `sewage` ∈ {OK, NONE}, `dirty` ∈ {false, true}. Recomputed when a pipe or a building is placed or removed (deferred to the end of the frame), after power changes, and at the start of each month after power.

**Grace:** `GRACE(n)` → `GRACE(n−1)` each month → `ENFORCED` at 0, with the event message "Water and sewage are now needed."

**Modifiers (after grace):**

| Modifier | Points | Edited in |
|---|---|---|
| No water | −25 | `happiness_config.tres` `no_water_penalty` |
| No sewage | −15 | `happiness_config.tres` `no_sewage_penalty` |
| Dirty water | −30 | `happiness_config.tres` `dirty_water_penalty` |

**Inputs**

| Action | Keyboard / mouse | Gamepad | Effect |
|---|---|---|---|
| `toggle_underground_view` | U | — | Underground / water view on or off |
| Lay pipe | Left drag with the Water pipe card | A on the card, then the cursor | Straight pipe line, $5 a cell |
| Remove pipe | Bulldoze (5) while the underground view is on | — | Removes pipes, refunds $2 a cell |
| Utilities tab | B, then Z / X | Y, then LB / RB | Shows the seven utility cards |

**Starting values**

| Value | Number | Edited in | Why |
|---|---|---|---|
| Water pump | 2 × 2, $2,000, 80 water, power 10, upkeep $20 | `data/water_pump.tres` | Serves about 60 small houses |
| Sewage outlet | 1 × 1, $800, 80 sewage, power 4, upkeep $8 | `data/sewage_outlet.tres` | Cheap but pollutes |
| Treatment plant | 3 × 3, $15,000, 400 sewage, power 30, upkeep $200, needs 5,000 people | `data/treatment_plant.tres` | City-scale fix with 10% pollution |
| Pipe | $5 a cell, refund $2 | `WaterSystem.pipe_cost`, `Builder.refund_share` | Cheap enough to grid a town |
| Pipe reach | 2 cells | `WaterSystem.pipe_reach` | Pipe under every other street is enough |
| Outlet pollution | 60 points at full load | `water_pump/outlet .tres` `pollution` | Above 20 for ~27 cells downstream |
| River spread | 40 orders, linear fade | `WaterSystem.river_spread` | From the request |
| Ocean spread | 6 cells | `WaterSystem.ocean_spread` | The sea dilutes faster |
| Dirty threshold | 20 points | `WaterSystem.dirty_above` | From the request |
| Grace | 12 months | `Simulation.water_grace_start` | Same as power |

## 4. Technical plan

| Script / asset | Type | Responsibility |
|---|---|---|
| `BuildingType` (edit) | Resource | Kinds `WATER` (facilities) and `PIPE` (the menu card only); exports `water_output`, `sewage_capacity`, `pollution`, `needs_water_edge` |
| `data/water_pump.tres`, `sewage_outlet.tres`, `treatment_plant.tres`, `water_pipe.tres` | BuildingType | The four cards |
| `water/water_system.gd` (new) | `class_name WaterSystem extends Node` | Pipe layer (`pipes: PackedByteArray`), networks, sharing, pollution (`pollution: PackedFloat32Array`), facility checks. Signal `water_changed(water_used, water_made, sewage_used, sewage_cap)`. Functions `can_lay_pipe(cell)`, `lay_pipe(cells)`, `remove_pipe(cells)`, `recompute()`, `touches_water(anchor, size)`, `dark_buildings()`, save/load |
| `water/underground_view.gd` (new) | `class_name UndergroundView extends Node3D` | U view: pipe bars in a `MultiMeshInstance3D`, building tints |
| `power/power_icons.gd` (edit) | MultiMeshInstance3D | Made generic: `source` node, icon `kind` (bolt or drop), height `offset` so the two icon sets don't overlap |
| `Building` (edit) | Node3D | `has_water`, `has_sewage`, `dirty_water` (all `true`/`false` by default) |
| `Simulation` (edit) | Node | Calls `water.recompute()` after power; `has_water()`, `has_sewage()`, `has_dirty_water()`; jobs and moving in; `water_grace_months` (saved) |
| `HappinessSystem` (edit) | Node | Three new modifiers via a bit mask of utility problems |
| `Builder` (edit) | Node3D | Tools `WATER_PUMP`, `SEWAGE_OUTLET`, `TREATMENT_PLANT`, `PIPE`; "Must be next to water"; pipe drag and pipe bulldoze |
| `Hud` (edit) + `hud.tscn` | CanvasLayer | Water line in the top bar, "U Pipes" button |
| `SaveGame` (edit) | Node | Version 7, `"water": {"pipes": [...cell indices], "grace": n}` |

**Communication.** `CityGrid.building_placed/removed`, `WaterSystem.pipes_changed` and `PowerGrid.power_changed` mark the water networks dirty; `WaterSystem` recomputes once at the end of the frame (`call_deferred`). `water_changed` drives the HUD, the drop icons and the underground view. `Simulation.run_month` calls `power.recompute()` then `water.recompute()` directly.

**Data layout.** `pipes: PackedByteArray` (65,536 bytes). Union-find parents in a `PackedInt32Array` over cell indices (only pipe cells are touched). `pollution: PackedFloat32Array` per cell. River cells by order are cached once per world: `Dictionary[int, PackedInt32Array]` from order to cell indices.

### Why this approach
Pipes are a cell layer, not buildings, because they must share cells with roads and houses; adding them to `CityGrid` would break its "one building per cell" rule and every system that reads it. Networks reuse the power pattern (union-find for groups, closest-first only when short, recompute deferred to frame end) so both utilities behave and perform the same. The alternative, treating pipes like roads with road-style links, was rejected because the road tool replaces buildings and the traffic search would pick pipes up. Pollution follows `river_order` instead of simulating flow, which gives "downstream" for free and costs one pass over at most 2 × 40 river cells per outlet.

### Scenes, resources and project settings to create by hand
- **Project → Project Settings → Input Map:** add `toggle_underground_view` with key U.
- **FileSystem → `data/` → right-click → New → Resource → BuildingType:** the four `.tres` files above (category UTILITIES).
- **main.tscn:** add `WaterSystem` (Node) after `PowerGrid`; `UndergroundView` (Node3D); a second `PowerIcons` named `WaterIcons` with kind Drop. Set their references in the Inspector.
- **hud.tscn:** a `WaterLabel` and `WaterGraceLabel` under the power label; a "U  Pipes" toggle Button in the bottom bar.
- Physics: not used (no bodies).

## 5. Build order

1. **Cards and placing.** Kinds, fields and the four `.tres` files; builder tools; "Must be next to water" rule; simple models.
   Test: B → Utilities shows 7 cards; a pump ghost is red away from water and green when touching the river; the treatment plant card says "Needs 5000 people".
2. **Pipes and the underground view.** The pipe layer, the pipe tool (drag, cost, owned land, not on water), pipe bulldoze, the U view with pipe bars and pale buildings.
   Test: drag 10 cells of pipe: −$50; pipes show only in the U view; bulldoze 4 of them in the view: +$8.
3. **Networks and sharing.** Union-find over pipes, buildings within 2 cells, made / wanted, closest-first by pipe steps.
   Test: pump + outlet + pipe + 10 houses: all blue; a house 3 cells from the pipe is red; 100 houses on one pump: the furthest along the pipe go red.
4. **Effects and grace.** Moving in, jobs, the three modifiers, `water_grace_months`, HUD line.
   Test: with grace set to 0 a dry home shows "No water −25"; a factory without sewage fills half its jobs.
5. **Pollution and dirty water.** Outlet and treatment pollution along `river_order` and on the ocean, dirty pumps, "Dirty water −30".
   Test: pump 10 orders downstream of a busy outlet gives dirty water; the same pump 10 orders upstream does not.
6. **Icons and save.** Drop icons for buildings without water; save version 7 with pipes and grace; old saves get 12 months.
   Test: F5/F9 keeps pipes and numbers; a version 6 save loads with 12 months of water grace.

## 6. Game feel

- **Underground view:** buildings tinted at 75% towards their status colour (blue #4aa3ff OK, orange #f2a03a no sewage, red #e04a3a no water, purple #a05ad8 dirty water, cyan #3fd2e0 facilities); pipes as 0.7 m wide, 0.25 m high dark blue (#1f4e9a) bars 0.1 m above the ground, joined along their edges.
- **Drop icon:** same size and blink as the power icon (2.6 m, 1.2 Hz), blue disc with a white drop, drawn 3 m above the bolt when a building has both problems.
- **Sounds:** reuse `play_thunk` for placing and laying pipe, `play_error` for invalid placement.
- **Top bar:** "Water 120 / 160 · Sewage 120 / 80": white when both are covered, orange when short during the grace, red after it.
- **Events:** "Water and sewage are now needed." when the grace ends; "Dirty water: a pump is downstream of sewage." the first time a pump goes dirty (once per game session).

## 7. Edge cases and common bugs

- Pipes under a building that is bulldozed → pipes are a separate layer; bulldozing in the normal view never touches them, and in the underground view never touches buildings.
- Laying pipe across water or unowned land → `can_lay_pipe` checks `world.is_water` and `plots.owns_cell` per cell; the drag lays only the valid cells.
- A facility with power but not next to water (terrain changed, old save) → `is_working` re-checks water edges at every recompute.
- Pollution from an outlet into a river cell that has `river_order` −1 (ocean) → use the ocean spread instead; never index the order dictionary with −1.
- Big buildings counted under every cell → loop over `grid.get_all_buildings()`, never cells.
- Water recompute running before power → `Simulation` calls power first; `WaterSystem` also listens to `power_changed` so a power change outside the month re-runs water.
- Old saves without a `water` key → no pipes, `water_grace_months = 12`.
- Recomputing on every cell of a pipe drag → one deferred recompute per frame.

## 8. Performance limits

- `WaterSystem.recompute()` ≤ 8 ms in the editor build for 4,000 buildings and 3,000 pipe cells when supply is enough; ≤ 12 ms when short. Links (union-find) are cached and only rebuilt on pipe or building changes.
- Pollution pass ≤ 1 ms (at most a few hundred cells per outlet).
- Pipe bars: one MultiMesh, one draw call, built only while the underground view is on.
- Monthly simulation stays under 15 ms with 2,000 buildings in the editor build.
- Measure with `Time.get_ticks_usec()` around `recompute()` (stored in `last_ms`) and with Debugger → Profiler.

## 9. Out of scope

- Pipe capacity limits, pressure, leaks, water towers.
- Flowing-water animation and coloured polluted river (pollution is shown through the dirty-water warnings only).
- Sewage effects on services; garbage.
- Underground rendering of terrain (the view only fades buildings).

### Later phases
- Polluted river tint and a pollution overlay; water towers for storage; garbage and recycling.

## 10. Acceptance checklist

- [ ] B → Utilities shows Water pump, Sewage outlet, Treatment plant (locked until 5,000 people) and Water pipe.
- [ ] A pump can only be placed touching river or ocean ("Must be next to water" elsewhere).
- [ ] Dragging 10 pipe cells costs $50 and the pipes appear in the U view only.
- [ ] Pipes can be laid under roads and houses but not on water or unbought land.
- [ ] A house 2 cells from a pipe joined to a powered pump and outlet has water and sewage; 3 cells away it has neither.
- [ ] An unpowered pump makes no water.
- [ ] The top bar shows "Water used / made · Sewage used / capacity" and "Water needed in 12 months".
- [ ] After the grace, a home without water shows "No water −25" and gets no new residents.
- [ ] After the grace, a factory without sewage fills only half its jobs.
- [ ] A pump 10 river cells downstream of a busy outlet gives its homes "Dirty water −30"; upstream it doesn't.
- [ ] A treatment plant in the same place pollutes a tenth as much (no dirty water).
- [ ] Buildings without water show a flashing blue drop.
- [ ] F5 then F9 keeps the pipes and the water numbers; a version 6 save loads with no pipes and 12 months of water grace.
