# Multi-cell Buildings and Apartment Block — build brief

## 1. Role and project context

Act as a senior Godot 4 gameplay programmer who has shipped grid-based builders. You write statically typed GDScript, keep systems small and testable, and explain every engine term to a beginner the first time it appears.

**Project.** A 3D city builder in Godot 4.8 (repo `danielY0rdan0v/city-builder`, newest code on branch `phase-10-endless-bank`). Top-down camera, PC (mouse and keyboard, gamepad for menus). What exists:

- `CityGrid` (Node3D): a 64 × 64 map of 4 m cells. It keeps a `Dictionary[Vector2i, Building]` from cell to building, lists by kind (`buildings_of_kind`), `total_upkeep` and a `road_capacity` array.
- `BuildingType` (Resource, `.tres` files in `res://data/`): kind (ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE), cost, capacity per level, upkeep, unlock rules, build menu category.
- `Building` (Node3D): one placed thing with `cell`, `level`, `occupants`, `happiness`, `connected`, `facing_angle`, `road_mask`.
- `Builder` (Node3D) with a `Tool` enum: mouse to cell, ghost preview, cost label, placing and bulldozing.
- `Simulation` (Node, monthly): money, demand, taxes, upkeep, level-ups, factory smoke, land value, education, police, fires, traffic with jams, per-home happiness. A `Bank` node handles milestones, loans and debt.
- `CityRenderer`: draws every part of every building with one MultiMesh (a node that draws many copies of one mesh in a single draw call) per shape. Kenney City Kit models via `KenneyModels`.
- `traffic.gd` (cars for show), slide-up build menu, save/load as JSON (`save_game.gd`, `FORMAT_VERSION` 3, F5/F9, autosave F10).

**Goal.** Let a building cover more than one cell. A building type gets a size in cells, the player can turn it in 90° steps, and it is stored under every cell it covers but counted once everywhere. The first big building is a 2 × 2 **Apartment block**; the existing Home is renamed **Small house**.

### Assumptions

- Work on a new branch `phase-11-multi-cell` made from `phase-10-endless-bank`.
- The **anchor** of a building is the cell of its footprint with the smallest x and smallest y. `Building.cell` keeps meaning "anchor", so the many systems that read `building.cell` keep working.
- Area effects (land value, smoke, reach of services, happiness lookups) read the anchor cell. For a 2 × 2 building that is at most one cell off, which is fine for now (see section 9).
- Rotation is stored as an int 0–3 (× 90°). A footprint of size (w, h) becomes (h, w) at rotation 1 and 3.
- 1 × 1 buildings keep turning to face their road automatically. Buildings bigger than 1 × 1 face the direction the player picked.
- The rotate key is **F** on the keyboard and **right-stick click** on a gamepad. Q/E already turn the camera, R is the avenue tool.
- Rename only the display name. The id stays `home`, so saves keep loading.
- Apartment block upkeep: $8 a month (4 cells × $2 like a small house). Colour: light blue `Color(0.45, 0.65, 0.95)`.
- The footprint is centred on the mouse. For an even size, it snaps to the nearest grid corner.
- Saves become `FORMAT_VERSION` 4 with a new field `"rot"`. A missing `"rot"` means 0.
- Bulldozing refunds 50% of the cost once per building ($300 for an apartment block), whichever cell was clicked.

### How to work

- Follow the build order in section 5 one step at a time. Stop after each step so I can test.
- Do not touch files outside this feature without asking. The files in section 4 are the ones you may change.
- Never invent engine APIs. If unsure that a name exists in Godot 4.8, say "(verify the exact name in your engine version)".
- Keep everything statically typed. Put tuning values in `@export` variables or `.tres` files, not in code.

## 2. Player experience

Once the city reaches 300 people, a new card appears in the Homes tab of the build menu: **Apartment block, $600, 30 residents**. The player clicks it, and a 2 × 2 green ghost (8 m × 8 m) follows the mouse with a white line on its front edge. Pressing F turns it a quarter turn with a soft click. Where any of the 4 cells is taken, off the map or not touching a road, the ghost turns red and the label says why ("Taken", "Needs a road"). A click places it: the money drops by $600, a thunk plays and a tall apartment model pops up over the 4 cells. The roads around it keep their straight, corner and T pieces.

Over the next months the block fills up much faster than a small house and grows from 30 to 55 to 80 residents, getting taller each time. Clicking any of its 4 cells opens the same happiness panel as a small house. Bulldozing any one cell removes the whole block and gives back $300.

**First 30 seconds** (city already at 300 people):
1. Press B, the build menu slides up. The Homes tab shows Small house and Apartment block.
2. Click Apartment block. A 2 × 2 ghost appears under the mouse.
3. Move it next to a road. It turns green. Press F twice: the front line moves to the other side.
4. Click. The block pops in, the money goes from $5,000 to $4,400.
5. Press Space twice to wait a month. The people count rises by up to 30.
6. Pick Bulldoze, click the block's far corner. The whole block disappears, +$300.

## 3. Exact mechanics

**Rules**
- A type's footprint is `size` (Vector2i, cells along x and z at rotation 0). Default (1, 1).
- Placing needs every footprint cell to be on the map and free.
- If `needs_road`, at least one cell next to the footprint's outer edge (not diagonal) must be a road.
- The building is stored under every footprint cell and once in a list of all buildings and once in its kind list. Upkeep, population, jobs, taxes, traffic and happiness count it once.
- Bulldozing or a fire on any cell removes the whole building and frees all its cells.
- Roads pick their piece from road neighbours only, so a big building next to a road never changes the road's shape.
- A big building is connected while any edge neighbour is a road. Traffic enters and leaves through the road next to its edge that is closest to work.

**States (Builder, while a multi-cell tool is picked)**

| State | Enters when | Leaves when |
|---|---|---|
| No tool | Start, Esc, right click | A card or tool key is picked |
| Placing, valid (green) | Mouse over a free spot with a road | Spot becomes invalid, tool changes |
| Placing, invalid (red) | Any cell taken, off map, no road, locked or too expensive | Spot becomes valid, tool changes |
| Placed | Left click while valid | Instantly back to Placing (tool stays picked) |

Rotation (0–3) is kept between placements and resets to 0 when the game starts.

**Input**

| Action | Keyboard / mouse | Gamepad | Effect |
|---|---|---|---|
| `rotate_building` (new) | F | Right stick click | Turns the ghost 90° clockwise |
| Place | Left click | — | Places the building |
| Cancel | Right click / Esc | B | Puts the tool away |
| Open build menu | B | Y | Pick Apartment block from the Homes tab |
| Bulldoze | 5 | — | Removes the whole building under the mouse |

**Starting values**

| Value | Number | Edited in | Why |
|---|---|---|---|
| Apartment size | 2 × 2 cells (8 m × 8 m) | `data/apartment.tres` → Size | Smallest size that proves the system |
| Apartment cost | $600 | `apartment.tres` → Cost | 1.5× four small houses, pays back from density |
| Apartment capacity | 30 / 55 / 80 residents | `apartment.tres` → Capacity | About 1.5–2× four small houses (4/10/20 each) |
| Apartment upkeep | $8 a month | `apartment.tres` → Upkeep | Same as four small houses |
| Apartment unlock | 300 people | `apartment.tres` → Unlock Population | Same as the Small town milestone |
| Refund share | 50% | Builder → Refund Share | Same rule as every other building |
| Ghost front line | 0.3 m wide, white | `builder.gd` constant | Visible at max zoom (120 m) |
| Rotate step | 90° (PI / 2 rad) | `builder.gd` | Grid only allows quarter turns |
| Model width | 7.4 m across | `kenney_models.gd` | Leaves a 0.3 m pavement edge on each side |

## 4. Technical plan

| Script / asset | Type | Responsibility | Key members |
|---|---|---|---|
| `scripts/building_type.gd` | Resource | Data | `@export var size: Vector2i = Vector2i.ONE`, `footprint(rotation: int) -> Vector2i`, `is_multi_cell() -> bool` |
| `scripts/building.gd` | Node3D | One placed building | `rotation_steps: int`, `footprint: Vector2i`, `cells() -> Array[Vector2i]`, `around: PackedInt32Array` (cell indices next to the edge, -1 off map), `world_center()` |
| `scripts/city_grid.gd` | Node3D | Stores buildings | `place(type, anchor, play_pop, rotation)`, `remove(any_cell)`, `is_area_free(anchor, size)`, `area_touches_road(anchor, size)`, `_all: Array[Building]`, `get_all_buildings()` returns `_all` |
| `scripts/builder.gd` | Node3D | Placing | `Tool.APARTMENT`, `apartment_type`, `_rotation`, `_anchor_for(mouse_world, size)`, footprint ghost and front line, bulldoze de-duplication |
| `scripts/kenney_models.gd` | RefCounted | Models | `parts_for` scales base tile and building to `4 m × size` for multi-cell types |
| `scripts/simulation.gd` | Node | Monthly sim | Traffic start cells from `building.around`; `homes_served_by` counts each building once |
| `scripts/traffic.gd` | Node3D | Cars | Car start roads from `home.around` |
| `scripts/save_game.gd` | Node | Save/load | `"rot"` field, `FORMAT_VERSION = 4` |
| `data/apartment.tres` | BuildingType | Data | Values in section 3 |
| `data/home.tres` | BuildingType | Data | `display_name = "Small house"` |
| `ui/happiness_panel.tscn` / `.gd` | Control | Panel | Title uses the type's display name |

**Communication.** `CityGrid` keeps emitting `building_placed(building)` and `building_removed(building)` once per building (not per cell). The simulation, happiness and traffic already listen to those, so they stay correct. The Builder only talks to `CityGrid` and `Simulation`.

**Data layout.** `buildings[cell]` points to the same `Building` for each of its cells. `_all` and `_by_kind` hold each building once. `Building.around` is filled at placement: for each footprint edge cell, its outside neighbours, de-duplicated. 1 × 1 buildings get 4 entries, 2 × 2 get 8. The world position is the centre of the footprint: `cell_to_world(anchor) + Vector3((w - 1) * 2.0, 0, (h - 1) * 2.0)` for 4 m cells.

### Scenes, resources and project settings to create by hand

1. **Project → Project Settings → Input Map** → type `rotate_building` → Add. Click + → Key → press F. Click + → Joypad Button → Right Stick (button 8). Close.
2. **FileSystem** → right-click `data/home.tres` → Duplicate → `apartment.tres`. Open it in the Inspector (the panel on the right that shows a resource's values) and set: Id `apartment`, Display Name `Apartment block`, Size (2, 2), Cost 600, Capacity [30, 55, 80], Upkeep 8, Color light blue, Category Homes, Description "Big block for 30 to 80 people. Needs 300 people.", Unlock Population 300.
3. Open `data/home.tres` → Display Name `Small house`.
4. Open `main.tscn` → select Builder → Inspector → Building Types → drag `apartment.tres` into Apartment Type.

### Why this approach

Storing the same building under every cell keeps every "what is on this cell?" question (clicks, smoke, coverage, bulldozing) a single dictionary lookup, which the existing code already does everywhere. The alternative was to store a big building only at its anchor and make every lookup search nearby anchors; that would touch every system and slow down per-cell loops. The second risk of the chosen approach is counting a building more than once, so the grid keeps one list of unique buildings, and every loop over buildings uses that list or the kind lists, never the dictionary's values. Keeping `cell` as the anchor (rather than adding a new name) means the 40+ places that read it need no change.

## 5. Build order

1. **Footprint data, rename.** Add `size`, `footprint()` and `is_multi_cell()` to `BuildingType`. Add `rotation_steps`, `footprint`, `cells()` and `around` to `Building`. Rename Home to Small house in `home.tres` and in the happiness panel title.
   Test: run the game. Everything plays as before; the build menu card says "Small house"; clicking a house shows "Small house · level 1".
2. **Grid stores big buildings.** Change `CityGrid.place/remove/clear/get_all_buildings`, add `is_area_free`, `area_touches_road`, fill `around`, and refresh `connected` of every building next to a changed road (once each).
   Test: build roads and houses, bulldoze them, save and load. The upkeep and building count are the same as before.
3. **Apartment block and placing.** Add `apartment.tres`, `Tool.APARTMENT`, the 2 × 2 model, the footprint ghost with its front line, the F rotation and the centred anchor.
   Test: at 300+ people, pick Apartment block, press F 4 times and watch the front line go round. Place it next to a road: money −$600. Try on a taken cell: red, "Taken".
4. **Remove as one.** Bulldoze and fires remove the whole building, the refund is paid once even when a drag covers 2 of its cells, and the bulldoze ghost covers the whole footprint.
   Test: drag Bulldoze over two cells of a block. One refund of $300, all 4 cells empty, roads unchanged.
5. **Count once.** Traffic, cars and `homes_served_by` use `around` and unique buildings.
   Test: place one block, wait 3 months. Population rises by at most 30 a month, the traffic view (T) shows cars leaving from the road beside it, and upkeep went up by $8 only.
6. **Save and load.** Write `"rot"`, read it with default 0, `FORMAT_VERSION = 4`, check `is_area_free` on load.
   Test: place a turned block, F5, bulldoze it, F9. It is back, turned the same way. Load a phase 10 save: it loads.

## 6. Game feel

- **Animation:** the existing pop (80% → 100% in 0.12 s, back-out) and level-up bounce (0.4 s) play on the whole model.
- **Ghost:** the footprint box is 2% larger than the footprint, 50% alpha, green `(0.3, 1, 0.4)` or red `(1, 0.25, 0.2)`. The front line is a 0.3 m white bar along the front edge, 0.1 m above the ghost's base.
- **Rotation:** a turn snaps instantly (no tween, so the player can turn quickly) and plays the click sound at −6 dB.
- **Sound:** reuse `Sfx`: thunk on place, error buzz on an invalid click.
- **Camera:** no change. 2 × 2 buildings are easy to read from the default 60 m height.
- **UI:** the cost label floats 2 m above the ghost's centre, not above a corner. The card shows "2×2" in its corner.
- **Controller:** right-stick click turns, D-pad and A in the menu as before.

## 7. Edge cases and common bugs

- Looping over `buildings.values()` counts a 2 × 2 building 4 times → always loop over `get_all_buildings()` or `buildings_of_kind()`.
- `clear()` frees the same node 4 times → clear from the unique list, then empty the dictionary.
- A drag-bulldoze refunds once per cell → collect unique buildings first, then refund and remove each once.
- Placing half off the map → `is_area_free` checks bounds for every cell before any money is spent.
- Footprint at rotation 1 or 3 not swapped → always use `type.footprint(rotation)`, never `type.size` directly, when placing.
- A road removed next to a block leaves it "connected" → when a road changes, re-check every building next to it with `area_touches_road`.
- Kenney roads changing shape next to a block → `road_mask_at` only counts roads; keep it that way and test it.
- A fire removes `building.cell` while other code still holds the building → keep using `grid.remove(cell)`, which emits `building_removed` once.
- Loading an old save where a 1 × 1 entry has no `"rot"` → `int(entry.get("rot", 0))`.
- A newer saved block overlapping something on load → skip it and count it in the "unknown buildings were skipped" message.

## 8. Performance limits

- Frame time: 16.6 ms (60 fps) on a mid PC; the Builder preview must stay under 0.2 ms per frame.
- Monthly simulation: stays under 7 ms with 2,000 buildings (now about 4–7 ms). `around` is computed once at placement, never per month.
- Draw calls: no new MultiMesh per apartment; each block adds 2 instances (base and building) to existing shapes.
- Placement and removal: O(cells in the footprint), under 0.1 ms for a 2 × 2.
- Measure with **Debugger → Profiler** (Start, place 50 blocks, check `_process` of Builder) and with the existing printed month time in the Output panel.

## 9. Out of scope

- Area effects measured from the footprint's centre or edge instead of the anchor: not needed for 2 × 2.
- Big factories, offices or services: the system supports them, but balancing them is a later task.
- Rotating 1 × 1 buildings by hand: they already face their road.
- Placing big buildings by dragging a line of them.
- Roads that go under or through buildings.

### Later phases

- Use the footprint centre for reach and smoke.
- 2 × 2 and 3 × 3 factories, offices and a stadium.
- Model variety per rotation and per seed for apartments.

## 10. Acceptance checklist

- [ ] The build menu Homes tab shows "Small house" and, at 300+ people, "Apartment block $600".
- [ ] Below 300 people the Apartment block card is locked and says it needs 300 people.
- [ ] The apartment ghost covers 2 × 2 cells and turns red when any cell is taken.
- [ ] Pressing F turns the ghost 90°; four presses bring it back.
- [ ] A block placed with no road next to any edge is refused with "Needs a road".
- [ ] A block placed next to a road costs exactly $600 and appears over 4 cells.
- [ ] The road pieces next to the block keep the same shape as before it was placed.
- [ ] Clicking any of the 4 cells with no tool opens the block's happiness panel.
- [ ] Bulldozing any cell removes the whole block and refunds exactly $300, also when dragging over 2 of its cells.
- [ ] After a month, the upkeep rose by exactly $8 and the population by at most 30 for one new block.
- [ ] F5, bulldoze, F9: the block comes back with the same rotation and residents.
- [ ] A save from phase 10 loads without errors.
