# Electricity — build brief

## 1. Role and project context

You are a senior Godot 4 gameplay programmer who has shipped simulation games. You write statically typed GDScript, keep each feature behind a clean boundary, and you explain engine terms in plain words because the developer is a beginner.

**Project.** A 3D top-down city builder for PC in **Godot 4.8**, repo `danielY0rdan0v/city-builder`, newest code on branch `phase-12-generated-world`. It has a 256 × 256 grid of 4 m cells (`CityGrid`) on a generated world with heights, a river and buyable plots (`world/`). Buildings are `BuildingType` resources (`.tres` files in `res://data/`, found automatically by `BuildingCatalog`) with a `Kind` enum, a `Category` enum for the build menu tabs, unlock fields and a `size` in cells. `Simulation` runs one month every 10 s: demand, moving in, education, jobs, traffic, taxes, level-ups, fires, then the `Bank`. `HappinessSystem` gives every home 0–100 points from modifiers. `CityRenderer` draws every building with MultiMeshes from parts made in `KenneyModels`/`BuildingModels`. `Builder` places things with a `Tool` enum. The HUD has a top bar, a slide-up build menu with four tabs, the H happiness view, the L land value view and the K land view. Saves are JSON, format version 5.

**Goal.** Buildings now need electricity. The player builds windmills and a coal power plant in a new **Utilities** tab, links them to the city with wire towers, and keeps production above use. Buildings without power stop working after a 12-month grace period, which gives the city a new thing to plan and pay for.

### Assumptions
- The 12-month grace is **city-wide**: a counter starts at 12 for a new game and for every save made before this phase. While it is above 0, unpowered buildings are shown as unpowered but suffer no penalty. It counts down by 1 each month and is saved.
- "Power spreads between buildings within 2 cells" means: two buildings are on the same network when the gap between their footprints is at most 2 cells (Chebyshev distance, so diagonals count). A wire tower links to any building or tower whose footprint is within 6 cells of it.
- Roads and parks never carry power and never use it. Everything else carries it, including homes, so a dense neighbourhood passes power along by itself.
- "Short networks power the closest first" means: when a network makes less than it needs, buildings get power in order of how many links they are from a power plant (breadth-first from all plants of that network), until the power runs out. A building is either fully powered or not at all.
- The windmill gets 60 instead of 40 when its cell is a hill (`WorldMap.is_hill`).
- The coal plant needs a road and only produces while it touches one. Windmills and wire towers need no road.
- The coal plant unlocks at the Town milestone, 1,000 people (`unlock_population = 1000`).
- Coal smoke is a new happiness modifier "Coal smoke −20" for homes whose cell is within 6 cells of the plant's centre (same circle rule as service reach). It stacks with factory smoke.
- Upkeep: windmill $10, coal plant $150, wire tower $1 a month.
- An unpowered factory or office has 0 filled jobs; an unpowered school, university, police or fire station covers nothing; an unpowered city hall gives no tax bonus. Unpowered factories still make smoke (keeps land value maths unchanged).
- Use per level for buildings without levels (services) is one number for all levels.
- Power is worked out when the city changes (not every frame) and once a month, so the top bar and the P view are always current.
- New keys: **P** power view (gamepad: none; the HUD button works with a mouse). No other inputs are added.

### How to work
- Follow the build order in section 5. Finish each step, run the game and do its Test line before the next one.
- Stop after each step so I can test (I have asked you to build all steps at once this time, so run each step's test yourself and report).
- Do not touch files outside this feature without saying why in the commit message.
- Never invent engine APIs. If unsure a name exists in Godot 4.8, say so and describe what it must do.

## 2. Player experience

The player opens the build menu and sees a fifth tab, **Utilities**, with three cards: Windmill, Coal power plant (greyed, "Needs 1000 people" until Town) and Wire tower. The top bar gains a lightning label "⚡ 0 / 0" (used / produced) and, during the grace period, a small "Power needed in 12 months" note that counts down each month.

Placing a windmill near the houses makes the label read "⚡ 23 / 40" and turns it white. Every building that is not linked to a plant shows a small flashing red-and-yellow lightning icon above it, so the player sees at a glance which streets are dark. Pressing **P** tints the city: powered buildings blue, unpowered red, plants yellow, and draws thin lines between wire towers and what they reach. While a Utilities tool is picked the power view turns on by itself, the same way the park tool shows land value.

When the city outgrows its windmills the label turns orange ("⚡ 62 / 40") and the buildings furthest from a plant lose power first. After the grace runs out those homes drop 25 happiness and stop getting new residents, factories and offices stop paying jobs, and services stop covering. One coal plant fixes a whole town but its smoke makes nearby homes unhappy, so the player learns to put it away from houses and run a line of wire towers.

**First 30 seconds:** Start a new game. The top bar shows "⚡ 0 / 0" and "Power needed in 12 months". Build ten houses along a road: each shows a flashing icon. Open B → Utilities → Windmill and place it two cells from the houses: icons vanish, the label shows "⚡ 10 / 40". Press P: houses are blue, the windmill yellow. Place a house 10 cells away: it flashes. Put a wire tower between them: it stops flashing.

## 3. Exact mechanics

**Networks.** Every non-road, non-park building is a node. Two nodes are linked when the gap between their footprints is ≤ the larger of their reaches (2 for normal buildings, 6 for wire towers). A network is a connected group. For each network:
- `produced` = sum of plant outputs (windmill 40 or 60 on a hill; coal plant 500 if it touches a road, else 0).
- `wanted` = sum of each building's use at its level.
- If `produced ≥ wanted`, everything is powered. Else run breadth-first from all plants; walk buildings in that order and power each one whose use fits in what is left. Plants and wire towers are always "powered" (use 0).

**Use per level (power units):**

| Building | L1 | L2 | L3 |
|---|---|---|---|
| Small house | 1 | 2 | 3 |
| Apartment block | 6 | 10 | 15 |
| Factory | 8 | 12 | 16 |
| Office | 5 | 8 | 12 |
| School, police, fire station | 4 | 4 | 4 |
| University, city hall | 8 | 8 | 8 |

**Effects (only when the grace counter is 0):** unpowered home: happiness modifier "No power −25" and nobody moves in; unpowered factory/office: 0 jobs; unpowered school/university/police/fire: no cover, no students; unpowered city hall: no tax bonus.

**States of a building's power:** `POWERED` → `UNPOWERED` when it is cut off from every plant, or its network runs short and it comes late in the order; `UNPOWERED` → `POWERED` when a plant or tower links it or production grows. Recomputed when a building is placed or removed and at the start of every month. Grace: `GRACE(n)` → `GRACE(n−1)` each month → `ENFORCED` at 0; never goes back.

**Inputs**

| Action | Keyboard / mouse | Gamepad | Effect |
|---|---|---|---|
| `toggle_power_view` | P | — | Power view on/off |
| Build utility | Left click with a Utilities card picked | A on the card | Places it |
| Open Utilities tab | B, then Z / X | Y, then LB / RB | Shows the three cards |

**Starting values**

| Value | Number | Edited in | Why |
|---|---|---|---|
| Windmill cost / size | $1,000, 1 × 1 | `data/windmill.tres` | Affordable from the start |
| Windmill output | 40 (60 on hills) | `windmill.tres` `power_output`, `power_output_hill` | About 30 small houses |
| Coal plant cost / size | $12,000, 3 × 3 | `data/coal_plant.tres` | A Town-sized investment |
| Coal plant output | 500 | `coal_plant.tres` | Powers a whole Town |
| Coal smoke | −20 within 6 cells | `power_config.tres` / `happiness_config.tres` `coal_smoke_penalty` | Same size as factory smoke, bigger reach |
| Wire tower | $50, reach 6 cells | `data/wire_tower.tres` `power_reach` | Cheap way to cross gaps |
| Normal reach | 2 cells | each `.tres` `power_reach` | Small gaps (a road) are free |
| Grace | 12 months | `Simulation.power_grace_start` | Time to learn the system |
| No power penalty | −25 | `happiness_config.tres` `no_power_penalty` | Strong enough to empty homes |
| Icon blink | 1.2 Hz | `power_icons.gd` `blink_hz` | Noticeable without being frantic |

## 4. Technical plan

| Script / asset | Type | Responsibility |
|---|---|---|
| `BuildingType` (edit) | Resource | New kind `POWER`; new category `UTILITIES`; exports `power_use: Array[int]`, `power_output: int`, `power_output_hill: int`, `power_reach: int = 2`, `is_wire: bool` |
| `data/windmill.tres`, `coal_plant.tres`, `wire_tower.tres` | BuildingType | The three utilities |
| `power/power_grid.gd` (new) | `class_name PowerGrid extends Node` | Builds networks, decides who is powered, stores totals. Signals `power_changed(used: int, produced: int, unpowered: int)`. Functions `recompute()`, `is_working(b: Building) -> bool`, `use_of(b)`, `output_of(b)`, `links_of(b)` |
| `power/power_view.gd` (new) | `class_name PowerView extends Node3D` | P view: tints through the renderer and draws link lines with an `ImmediateMesh` (a mesh you fill with lines in code) |
| `power/power_icons.gd` + `power/power_icon.gdshader` (new) | `class_name PowerIcons extends MultiMeshInstance3D` | One billboard quad per unpowered building, blinking in the shader |
| `Building` (edit) | Node3D | `var powered: bool = true` |
| `Simulation` (edit) | Node | Calls `power.recompute()` at month start; uses `power.is_working()` for jobs, moving in, covers, education, city hall; owns `power_grace_months` (saved); coal smoke bit in `cover_bits` |
| `HappinessSystem` (edit) | Node | "No power" and "Coal smoke" modifiers |
| `Builder` (edit) | Node3D | Tools `WINDMILL`, `COAL_PLANT`, `WIRE_TOWER` |
| `KenneyModels` (edit) | RefCounted | Models made of simple parts: windmill (mast + 3 blades), coal plant (pavement, wide building, 2 chimneys, cooling tower), wire tower (mast + crossbar) |
| `BuildMenu` (edit) + `hud.tscn` | Control | Fifth tab "Utilities" |
| `Hud` (edit) | CanvasLayer | ⚡ label, grace note, "P Power" button |
| `SaveGame` (edit) | Node | Version 6, saves `power_grace` |

**Communication.** `CityGrid.building_placed/removed` → `PowerGrid` marks itself dirty and recomputes at the end of the frame (`call_deferred`, so a 20-cell drag recomputes once). `PowerGrid.power_changed` → HUD label, `PowerIcons`, `PowerView`. `Simulation` calls `power.recompute()` directly at month start because the month needs current answers in order.

**Data layout.** `PowerGrid` keeps `PackedInt32Array` lists per recompute: network id per building (by index in `grid.get_all_buildings()`), and totals per network. Link search scans cells around each footprint with `grid.get_building()`, skipping roads and parks, so the cost is about (w+4)(h+4) lookups per building and 13 × 13 per tower.

### Why this approach
Power is a graph problem on buildings, not on cells. The alternative, flood-filling a per-cell power map every month (like land value), would touch 65,536 cells and could not answer "closest first" without a second pass. Building-to-building links with a breadth-first walk give networks and the "closest first" order in one pass over at most a few thousand buildings. Recomputing on change (deferred to the frame end) rather than every frame keeps the cost near zero while the player is not building.

### Scenes, resources and project settings to create by hand
- **Project → Project Settings → Input Map**: add `toggle_power_view` with key P.
- **FileSystem → `data/` → right-click → New → Resource → BuildingType**: `windmill.tres`, `coal_plant.tres`, `wire_tower.tres` with the numbers above (kind POWER, category UTILITIES).
- **main.tscn**: add `PowerGrid` (Node) under the root after `CityGrid`, `PowerView` (Node3D) and `PowerIcons` (MultiMeshInstance3D). Set their exported references in the Inspector (grid, simulation, world).
- **hud.tscn**: in the build menu's `TabContainer` add a fifth tab `Utilities` with a `CardRow` (HBoxContainer); add a `PowerLabel` (Label) to the top bar and a "P  Power" Button to the bottom bar.
- Physics: not used by this feature (no bodies), so the physics engine setting doesn't matter here.

## 5. Build order

1. **Data and placing.** Add the kind, category and power fields to `BuildingType`, fill `power_use` in the existing `.tres` files, make the three utility `.tres` files, add the Utilities tab and the three builder tools and models.
   Test: B → Utilities shows three cards; a windmill and a wire tower can be placed anywhere buildable without a road; the coal plant card is grey with "Needs 1000 people".
2. **PowerGrid networks.** Write `PowerGrid` with linking, networks, totals and closest-first, and `Building.powered`.
   Test: houses 2 cells from a windmill are powered, 3 cells away are not; a wire tower 5 cells away links them; 50 houses on 40 power leave the furthest ones unpowered.
3. **Top bar and grace.** ⚡ used / produced label, grace counter in `Simulation`, grace note.
   Test: new game shows "Power needed in 12 months"; after one month it says 11; label numbers match the windmill test.
4. **Effects.** Jobs, moving in, cover, education, city hall, "No power" and "Coal smoke" modifiers, only when grace is 0.
   Test: set grace to 0 in the remote inspector; an unpowered home's panel shows "No power −25"; an unpowered factory has 0 jobs; a home 5 cells from a coal plant shows "Coal smoke −20".
5. **Icons and P view.** Flashing icons and the power view with link lines; the view opens with a Utilities tool.
   Test: unpowered buildings blink; P turns powered blue and unpowered red; picking Windmill shows the view.
6. **Save version 6.** Save and load the grace counter; old saves get 12 months.
   Test: F5, F9: the label and grace note are unchanged; a version 5 save loads with 12 months grace.

## 6. Game feel

- **Icon:** 1.6 m wide billboard 1.2 m above the building top, red circle with a yellow bolt, blinks between 100% and 25% opacity at 1.2 Hz. All icons blink together so the city "pulses" where it is dark.
- **Label colour:** white when produced ≥ used, orange (#f2a03a) when short, red (#e04a3a) when short and grace is 0.
- **Power view:** buildings tinted powered #4aa3ff, unpowered #e04a3a, plants #ffd23f; links 0.1 m lines in pale yellow 1.5 m above ground. Turns on and off instantly, like the happiness view.
- **Sound:** reuse `sfx.play_thunk()` on placing; `sfx.play_chime()` once when a network goes from short to fully powered after a placement (at most once a second).
- **Event messages:** "Power is now needed: unpowered buildings stop working." when grace reaches 0; "Coal power plant unlocked" comes from the existing unlock messages.
- **Camera:** no change. **Controller:** the Utilities tab works with LB/RB like the other tabs.

## 7. Edge cases and common bugs

- Big buildings counted twice → iterate the grid's unique building list (`get_all_buildings()`), never cells.
- Recomputing for every cell of a road drag → defer with a dirty flag and `call_deferred`, and ignore roads (they never change power).
- A network with only towers and no plant → it produces 0; every consumer in it is unpowered, towers and plants themselves never flash.
- Coal plant losing its road → output 0; recompute when roads are removed next to a plant (listen to removals of roads too, but only recompute if a plant was adjacent).
- Happiness and the panel disagreeing → both read `building.powered` and the grace counter through the same `_modifiers_at` path.
- Loading a save before the power grid has run → `SaveGame` calls `power.recompute()` after placing all buildings and before the HUD refresh.
- Unlocked tools while grace > 0 still showing "No power" in the panel → only add the modifier when grace is 0; the icon still shows, which is the warning.
- Icons for buildings removed while the MultiMesh still points to them → rebuild the instance list on every `power_changed`, never keep references.

## 8. Performance limits

- PowerGrid recompute: ≤ 8 ms for 4,000 buildings in the release export (runs only on change and once a month). Measure with `Time.get_ticks_usec()` around `recompute()` and print it in debug builds.
- Monthly simulation must stay under 10 ms with 2,000 buildings including power.
- Icons: one MultiMesh, one draw call, at most 4,096 instances.
- Link lines: only built while the P view is on; one `ImmediateMesh`, one draw call.
- Avoid per-frame work: nothing in `_process` except the icon blink, which lives in the shader (`TIME`).
- Use the Debugger → Profiler and Monitors (Frame Time, Draw Calls) in the editor to check.

## 9. Out of scope

- Spinning windmill blades (the renderer draws static MultiMesh parts; animating needs per-instance shader data).
- Power lines drawn in the normal view, brownouts that dim lights, batteries, solar, power import/export.
- Upkeep that grows with output, coal deliveries by truck.
- Water and sewage (next phase, reuses this network pattern).

### Later phases
- Water pumps, sewage and pipes built on the same `PowerGrid`-style network code.
- Animated windmills and smoke particles over the coal plant.

## 10. Acceptance checklist

- [ ] B → Utilities shows Windmill ($1,000), Coal power plant ($12,000, locked until 1,000 people) and Wire tower ($50).
- [ ] A new game shows "⚡ 0 / 0" and "Power needed in 12 months"; after a month it says 11.
- [ ] Houses 2 cells from a windmill stop flashing; a house 3 cells away keeps flashing.
- [ ] A windmill on a hill raises produced by 60 instead of 40.
- [ ] A wire tower bridges a 5-cell gap and the far houses get power.
- [ ] With 50 small houses and one windmill, the houses furthest from it (by links) are the ones without power.
- [ ] P colours powered buildings blue, unpowered red, plants yellow, and draws tower links.
- [ ] Picking any Utilities card shows the power view; Esc hides it again.
- [ ] With grace 0, an unpowered home's panel shows "No power −25" and it gains no residents.
- [ ] With grace 0, an unpowered factory shows 0 jobs and an unpowered school covers nothing.
- [ ] A home within 6 cells of a coal plant shows "Coal smoke −20".
- [ ] F5 then F9 keeps the grace months and the power numbers; an old save loads with 12 months of grace.
