# Per-Home Happiness System — build brief

## 1. Role and project context

You are a senior Godot 4 gameplay programmer with 15 years of shipped games. You are strict about scope, concrete numbers and testable steps. The developer is a **beginner**, so explain every engine term the first time you use it, in plain words in brackets, and keep each step small (about 30 minutes).

**Project:** a Godot 4.8 city builder (repo `danielY0rdan0v/city-builder`, work on branch `phase-7-kenney-design`). Genre: simulation. 3D, top-down camera, PC.

**What already exists:**
- A 64x64 grid of 4 m cells (`CityGrid`).
- `BuildingType` resource files (`.tres`, a saved data file) with kinds ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, plus unlock fields.
- A monthly Simulation: money, demand, taxes, upkeep, level-ups, factory smoke, land value from parks, education, city hall, police safety, fires, monthly traffic with jams, city-wide attractiveness, win at 1,000 population with "keep playing", game over after 3 months in debt.
- A Builder with a `Tool` enum.
- Kenney City Kit models drawn with `MultiMesh` (one object that draws many copies of a mesh cheaply) in `CityRenderer`.
- Show-only cars (`traffic.gd`), T traffic view, L land value view, avenues.
- HUD with a top bar, Save/Load/Pause/x1/x3 buttons top right, a 13-button bottom toolbar, and the new build menu (cards from `BuildingType` files).
- JSON save/load in `save_game.gd` (`FORMAT_VERSION` 1, F5 save, F9 load).

**Goal of this task:** give every home its own happiness score (0-100) computed from data the simulation already tracks. Happiness affects growth, level 3 eligibility and resident loss. The average replaces city attractiveness everywhere. Add UI to see it (inspect panel, H overlay, top-bar smiley, reach circles) and save it without breaking old saves.

### Assumptions
- Godot 4.8 is used exactly; only features existing in 4.x are used. Verify any engine name you are unsure of.
- The project uses statically typed GDScript (no C#). If you find C#, stop and ask.
- Happiness is recalculated once per monthly tick, **after** land value, smoke, police, fire and traffic have updated.
- Happiness moves toward its target by at most 10 per month (up or down).
- "Park in reach" and school/police/fire cover reuse the **same radii and cover checks** the simulation already uses. The placement reach circles draw those same radii (one source of truth).
- Unemployment penalty = 20 × city-wide unemployment rate (0.0 to 1.0), the same for every home.
- Jam penalty applies if any road on that home's commute route was jammed in the last monthly traffic pass. If the traffic code does not store routes per home, store the minimum needed (see Step 4).
- Old saves (FORMAT_VERSION 1) load with every home at happiness 50. `FORMAT_VERSION` becomes 2; a missing `happiness` field is read as 50.
- City happiness = average of all homes' happiness; with zero homes it is 50.
- Smiley thresholds on city happiness: 70 or more happy, 40 to under 70 neutral, under 40 sad.
- Old attractiveness is removed, and city happiness takes its place in all formulas (immigration, demand, etc.).
- A home at 0 residents stays as an empty home and can refill.
- A level 3 home that drops under 70 keeps its level; low happiness only blocks reaching level 3.
- Names of existing files/functions in this brief are guesses from the description. Read the repo first and adapt to the real names.

### How to work
- Follow the build order. Stop after each step so I can test.
- Do not touch files outside this feature without asking; list any file you need to edit that is not obviously related.
- Never invent engine APIs. If unsure of a name, say "(verify the exact name in your engine version)" in a comment and ask.
- Before Step 1, read `simulation.gd` (or equivalent), `city_grid.gd`, `save_game.gd`, `hud` scripts and the Builder, and reply with a short list of where attractiveness, land value, smoke, police, fire and traffic are currently stored. Do not write code in that reply.

## 2. Player experience

The player sees a number of homes growing as before, but now some thrive and some stagnate. They learn why by clicking a home: a panel shows "Happiness 62" and a list of reasons such as "+10 Park nearby", "-20 Factory smoke", "-10 Traffic jam". Pressing **H** tints every home from red (unhappy) through yellow to green (happy). A smiley in the top bar shows the city mood. While placing a park, school, police or fire station, a circle on the ground shows exactly which cells it will cover.

Feel: readable and fair. Every point has a visible cause, and changes are gradual (max 10 per month), so the player never sees sudden swings.

### First 30 seconds
1. Load a city. The top bar shows a smiley and a number (for example "50").
2. Click a home. A panel appears: "Happiness 50", with a reasons list.
3. Press H. Homes turn orange/yellow-green/red depending on score. Press H again to return to normal.
4. Pick the Park tool. A translucent circle follows the cursor on the grid, showing reach.
5. Place the park. After the next month tick, nearby homes' happiness climbs by up to 10 toward their new target, and the smiley may change.

## 3. Exact mechanics

### Happiness target (per home, computed monthly)
`target = clamp(50-free sum below, 0, 100)` is wrong; use this exactly:

`target = clamp(sum_of_modifiers, 0, 100)`, where the modifiers start from **0** and the base is the sum below. A home with no services, no smoke, no unemployment and no jam has a target of 0 plus modifiers. Because a fresh home starts at 50 and only moves 10 a month, it settles toward its target.

| Modifier | Value | Condition |
|---|---|---|
| Park | +10 | at least one park reaches the home (once) |
| School | +10 | school cover reaches the home (once) |
| Police | +10 | police cover reaches the home (once) |
| Fire | +10 | fire cover reaches the home (once) |
| Land value | +5 | land value at the home's cell > 0.6 |
| Factory smoke | -20 | home's cell is in smoke |
| Unemployment | -20 × rate | rate = city unemployment 0.0-1.0 |
| Traffic jam | -10 | any road on its commute was jammed last traffic pass |

Maximum possible target is 45. **Ask the developer to confirm this before Step 2**: with these numbers the top reachable score is 45, so the 70+ level 3 requirement and the happy smiley at 70 would be unreachable. The request lists these exact values, so assume the request wants a **base of 50** added to the modifiers, giving a range of 5 to 95 before clamping. Use `target = clamp(50 + sum_of_modifiers, 0, 100)` (base 50 is an `@export` named `base_happiness`). State this in your first reply and proceed unless the developer objects. Why: without a base, level 3 would be impossible.

### Monthly update order
1. Existing simulation updates (land value, smoke, police, fire, traffic, unemployment).
2. Happiness update for each home: compute target, then `happiness = move_toward(happiness, target, 10)`.
3. Residents growth/loss, level-ups.
4. City happiness = average; emit signal.

### Effects
- **Fill speed:** home resident growth per month is multiplied by `(0.5 + happiness / 100.0)`. Happiness 0 gives ×0.5, 50 gives ×1.0, 100 gives ×1.5.
- **Level 3:** a level 2 home may become level 3 only if happiness ≥ 70 in addition to existing conditions. Existing level 3 homes never lose their level.
- **Resident loss:** a home with happiness < 30 loses 1 resident per month (minimum 0). At 0 it remains an empty home and can refill.
- **Attractiveness:** delete the attractiveness variable and replace every use with city happiness. If old formulas expect a 0-1 or other range, convert (`city_happiness / 100.0`) and keep the old effect size the same. List each replaced use in your reply.

### States of a home's happiness (for UI and logic)
| State | Range | Enters when |
|---|---|---|
| Unhappy | < 30 | monthly update lands under 30; residents decline |
| Neutral | 30-69 | monthly update lands in range |
| Happy | ≥ 70 | monthly update lands at 70+; level 3 allowed |

### Input
| Action | Keyboard/mouse | Gamepad | Effect |
|---|---|---|---|
| `inspect_home` | Left click on a home (Select tool / no tool) | A button on cursor | Shows happiness panel |
| `toggle_happiness_view` | H | Y button | Toggles H overlay |
| `close_panel` | Esc or click empty cell | B button | Closes panel |

Add these in Project Settings → Input Map (type the action name, click Add, click **+**, press the key or button). Read with `Input.is_action_just_pressed` or `_unhandled_input` (a function that receives input not already used by UI).

### Starting values
| Value | Number | Where edited | Why |
|---|---|---|---|
| `start_happiness` | 50 (points) | `HappinessConfig.tres` | Neutral start; old saves match |
| `base_happiness` | 50 (points) | `HappinessConfig.tres` | Makes 70+ reachable |
| `max_change_per_month` | 10 (points) | `HappinessConfig.tres` | Requested; prevents swings |
| `service_bonus` | 10 (points each) | `HappinessConfig.tres` | Requested |
| `land_value_bonus` / threshold | 5 points / 0.6 | `HappinessConfig.tres` | Requested |
| `smoke_penalty` | 20 points | `HappinessConfig.tres` | Requested |
| `max_unemployment_penalty` | 20 points | `HappinessConfig.tres` | Requested |
| `jam_penalty` | 10 points | `HappinessConfig.tres` | Requested |
| `growth_min_multiplier` | 0.5 (×) | `HappinessConfig.tres` | Requested formula |
| `level3_min_happiness` | 70 (points) | `HappinessConfig.tres` | Requested |
| `leave_below` | 30 (points) | `HappinessConfig.tres` | Requested |
| `leave_per_month` | 1 resident | `HappinessConfig.tres` | Requested |
| `smiley_happy_min` / `smiley_neutral_min` | 70 / 40 | `HappinessConfig.tres` | Planned thresholds |
| Overlay colours | red `#d9362b`, yellow `#f2d338`, green `#3cb84a` | `HappinessConfig.tres` | Readable on Kenney palette |

## 4. Technical plan

### Files
| Item | Type / parent | Responsibility |
|---|---|---|
| `happiness_config.gd` | `class_name HappinessConfig extends Resource` | All tuning values as `@export_range` with unit comments |
| `happiness_system.gd` | `class_name HappinessSystem extends Node` | Child of the Simulation node (not an autoload). Computes target, applies change, returns reasons, emits signals |
| `happiness_data` | Dictionary or PackedFloat32Array inside the existing home data | Per-home `happiness` value (use the existing home record if there is one) |
| `reach_overlay.gd` | `class_name ReachOverlay extends Node3D` | Draws circle while placing services |
| `happiness_panel.tscn/.gd` | `PanelContainer` (UI box) in HUD `CanvasLayer` | Shows score and reasons |
| `happiness_view.gd` | Part of `CityRenderer` or a small helper | Applies colour per home for H overlay |
| Smiley | `TextureRect` or `Label` in top bar | Shows face and number |

### Key functions (HappinessSystem)
- `func update_month(sim: Node) -> void`: loops through homes, computes, applies, then emits `city_happiness_changed(value: float)`.
- `func compute_breakdown(home_cell: Vector2i) -> Array[Dictionary]`: returns entries `{label: String, value: int}`. The same function feeds the target and the panel, so the panel never disagrees with the maths (why: one source of truth).
- `func get_city_happiness() -> float`
- `func growth_multiplier(h: float) -> float`
- `func can_reach_level3(h: float) -> bool`
- Signals: `home_happiness_changed(cell: Vector2i, value: float)`, `city_happiness_changed(value: float)`.

### Communication
The Simulation calls `update_month` (direct call downward). The HUD connects to `city_happiness_changed`. The panel asks `compute_breakdown` when a home is clicked. Signals go upward to UI; the system does not know about UI.

### Service reach single source
Find the existing functions that decide "park in reach" and service cover. If they are inline, move them into small functions (for example `is_covered(cell, kind) -> bool` and `get_reach_radius(kind) -> float`) without changing results. The reach overlay calls `get_reach_radius`.

### Save/load
- Add `"happiness"` to each home's saved entry. Bump `FORMAT_VERSION` to 2.
- Loader: `var h: float = entry.get("happiness", 50.0)`. Version 1 and 2 both load.
- After load, recompute city happiness once so the smiley is correct.
- Do not save city attractiveness any more; ignore it if present in old saves.

### Why this approach
Chosen: a `HappinessSystem` node plus one config resource, computing from existing data each month. Rejected alternative 1: each home as a `Node` with its own script; with up to 4,096 cells this costs memory and complicates `MultiMesh` rendering. Rejected alternative 2: an autoload; it is not truly global because it depends on Simulation data, and an autoload hides that dependency.

### Scenes, resources and project settings to create by hand
1. FileSystem dock → right-click the `resources` folder (or where `BuildingType` files live) → **New Resource…** → search `HappinessConfig` → Create → save as `happiness_config.tres`. Fill values from the table.
2. Project → Project Settings → **Input Map** → add `inspect_home`, `toggle_happiness_view`, `close_panel` (steps above).
3. Scene → New Scene → User Interface root is `PanelContainer`, name `HappinessPanel`; child `VBoxContainer` with `Label` (title), `Label` (score), and a `VBoxContainer` for reasons. Save as `happiness_panel.tscn`, attach script, instance it in the HUD scene under the `CanvasLayer`.
4. Top bar: select the top bar container in the HUD scene → Add Child Node → `Label` named `CityHappinessLabel` (and a `TextureRect` named `SmileyIcon` or use emoji text if no art exists).
5. Reach circle: new scene root `Node3D` named `ReachOverlay`, child `MeshInstance3D` using a flat `TorusMesh` or a quad with a circle shader (keep simple: a `TorusMesh` ring, inner radius = outer radius − 0.15 m, lying flat). Use an unshaded translucent `StandardMaterial3D` (Transparency → Alpha, Shading Mode → Unshaded).
6. Physics: this feature needs no physics bodies. Do not change the physics engine (Jolt vs Godot Physics). Clicking homes uses the existing grid raycast/cell lookup in the Builder. Reuse it; do not add colliders.

### Overlay colouring
Per-home colour in a `MultiMesh`: use per-instance colour (`MultiMesh.use_colors = true`, `set_instance_color`; verify the exact names in 4.8) and a material with Vertex Color → "Use as Albedo" enabled. Reset instance colours to white when H is off. If instance colours already tint for L/T views, reuse that mechanism.

## 5. Build order

1. **Data and config.** Create `HappinessConfig`, add per-home `happiness` (default 50), and add `HappinessSystem` with `compute_breakdown` only (no effects). Print the breakdown of one home to the Output panel on F6 or a debug key.
   Test: Run the game, build a home next to a park; the print lists "+10 Park" and the other modifiers with sensible numbers.
2. **Monthly update and city average.** Call `update_month` after the other monthly systems, apply the max-10 step, add `city_happiness_changed`. Replace attractiveness everywhere with city happiness and remove the old variable.
   Test: Start new game; wait months. Print shows homes moving 50 → up/down by no more than 10 per month. Immigration/demand still work with no errors.
3. **Gameplay effects.** Growth multiplier, level 3 requirement, resident loss under 30.
   Test: Use a debug key to force a home to happiness 20; each month it loses exactly 1 resident until 0, then stays and later refills when happiness is raised. A level 2 home at 60 does not reach level 3; at 70+ it can.
4. **Inspect panel.** Click a home to open the panel with score and reasons (including jam). If commute routes are not stored, record per home a bool `jammed_last_month` during the existing traffic pass.
   Test: Click a home near smoke; "-20 Factory smoke" is listed and the sum matches the score target.
5. **Top-bar smiley and H overlay.**
   Test: Smiley shows sad under 40, neutral 40-69, happy 70+. H toggles colours; red/yellow/green match scores; H again restores.
6. **Reach circles.** Show the ring while a park/school/police/fire tool is active, following the snapped cell, radius from `get_reach_radius`.
   Test: Place a park exactly at the ring's edge; a home just inside gets "+10 Park", one just outside does not.
7. **Save/load.** Write version 2 and tolerate version 1.
   Test: Save with F5, change things, load with F9: happiness values match. Load an old v1 save: it loads, every home shows 50, no errors.

## 6. Game feel

- Panel opens in 0.15 s (fade `modulate:a` 0→1 with a `Tween`, a small built-in animation helper). Reasons in green for positive, red for negative.
- Smiley icon does a quick scale pulse 1.0 → 1.2 → 1.0 over 0.25 s when its face changes.
- H overlay colour fades in over 0.2 s.
- Reach ring: colour white at 40% alpha, ring thickness 0.15 m, height 0.05 m above the ground to avoid z-fighting (flickering where two surfaces overlap). Follows the cursor with no smoothing so it feels exact.
- Sound: no new audio required. Optional later: a soft click on opening the panel.
- Controller: panel is navigable with focus; B closes.

## 7. Edge cases and common bugs

- Homes created or demolished mid-month → initialise new homes at `start_happiness` (50) and remove data on demolish, so city average ignores stale entries.
- Zero homes → division by zero in the average; return 50 when there are none.
- Floating-point drift when moving toward target → use `move_toward` and display `roundi(value)`.
- Saved/loaded happiness out of range → `clampf(h, 0.0, 100.0)` when loading.
- Old attractiveness references left behind → search the whole project for `attractiveness` before finishing; zero results expected (except comments or old-save ignoring).
- Panel and logic disagreeing → panel uses `compute_breakdown`, never its own maths.
- Level 3 homes under 70 → must not downgrade; test explicitly.
- Overlay colours stuck after toggling or loading → always reset all instance colours when H turns off or a game loads.
- Reach circle wrong radius vs real cover → both use `get_reach_radius`; the cell-based check uses the same unit (cells vs metres: 1 cell = 4 m, convert once).
- Unemployment rate when no jobs and no residents → treat as 0.

## 8. Performance limits

- Budget: 60 FPS on PC, frame time ≤ 16.6 ms.
- Monthly happiness update for up to 4,096 homes must take ≤ 2 ms total (≈0.5 µs-scale work per home, no allocations in the loop; avoid building reason arrays during the monthly update, only in the panel).
- Overlay recolour: update only when toggled or after the monthly tick, never every frame.
- Draw calls: no new draw calls beyond one ring mesh; keep `MultiMesh` instances as they are.
- Measure: Debugger → Profiler (frame time per function) and Monitors tab (FPS, draw calls). Wrap `update_month` with `Time.get_ticks_usec()` before/after and print once per month during testing.

## 9. Out of scope

- Per-person citizens, moods, events or complaints: too large for this feature.
- New service building types, new art, new sounds.
- Happiness effects on tax income or crime.
- Changing the traffic simulation itself beyond recording jam flags.
- Balancing the whole economy.

### Later phases
- Happiness graph over time in a stats panel.
- Reasons tooltips on hover without clicking.
- Per-office/factory worker satisfaction.

## 10. Acceptance checklist

- [ ] A new home starts at happiness 50 and its inspect panel shows 50.
- [ ] Building a park in reach adds "+10 Park" to the panel, and happiness rises by at most 10 on the next month.
- [ ] A second park in reach does not add another +10.
- [ ] A home inside factory smoke shows "-20 Factory smoke".
- [ ] A home on a jammed commute shows "-10 Traffic jam".
- [ ] No home's happiness changes by more than 10 in a single month.
- [ ] A home forced to 20 loses 1 resident per month and stays as an empty home at 0.
- [ ] A level 2 home with happiness 60 does not reach level 3; at 70+ it does.
- [ ] A level 3 home that drops to 50 keeps level 3.
- [ ] Pressing H colours homes red/yellow/green; pressing it again restores normal colours.
- [ ] The top-bar smiley changes face at city happiness 40 and 70.
- [ ] Placing a park, school, police or fire tool shows a ring that matches the real cover edge.
- [ ] F5 then F9 restores every home's happiness exactly.
- [ ] A version 1 save loads without errors and shows all homes at 50.
- [ ] Searching the project for `attractiveness` finds no live code, and immigration still works.
