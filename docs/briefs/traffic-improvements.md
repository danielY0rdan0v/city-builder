# Traffic improvements — build brief

## 1. Role and project context

You are a Godot 4.8 programmer adding a single feature to an existing top-down 3D city builder for PC, written in statically typed GDScript. The game already has roads and avenues on a 256x256 generated world, a monthly simulation that routes commuters from homes to workplaces with a breadth-first search over road cells, a traffic view (T key) that tints roads by congestion, and decorative cars drawn with a MultiMesh. Today those cars drive through each other and often bunch into one long overlapping line, and the monthly simulation treats every road cell the same, so junction design never matters.

This feature fixes the car overlap and gives the player four new road tools whose effect shows up both on screen and in the monthly numbers: a Direction tool for one way streets, Traffic lights, Roundabouts and Bridges over water. The person building it is a beginner, so the plan keeps the new rules in a few small, testable functions.

### Assumptions

- Capacity numbers stay in the existing units of `CityGrid.road_capacity` (cars per month per cell). A junction is any road cell with 3 or 4 road neighbours.
- Effective flow of a cell = capacity × junction factor × direction factor. Junction factor is 0.60 with no control, 0.85 with lights and 1.00 on a roundabout ring. Direction factor is 1.5 for one way cells, 1.0 otherwise. Plain straight or corner cells use junction factor 1.0.
- Traffic lights can only be placed on a junction. If a road is removed so the cell stops being a junction, the lights stay on the cell but do nothing until it is a junction again.
- A roundabout is a 3x3 block: the centre is a small island with a fountain, the 8 cells around it are road with a fixed anticlockwise direction. Seen from above with north up, cars go west along the top row, south down the left column, east along the bottom row and north up the right column.
- Bridges are plain roads or avenues built on water cells. Each water cell costs 30 on top of the road price. A bridge deck sits at height 1, the same as flat land, and only connects to land at height 1 or to more bridge.
- The Direction tool is free. Dragging along a road sets that stretch to one way in the drag direction. Clicking a single cell cycles two way, then one way along the road, then one way the other way.
- One way roads keep their two lanes on screen, but cars on them use both lanes in the same direction.
- Old saves load with every road two way, no lights and no roundabouts.
- Cars are still decoration plus feedback; the monthly simulation decides money and happiness. Car rules (lights, giving way) make the screen honest but do not feed back into the monthly numbers.

### How to work

Work in the order in section 5 and run the game after every step. Keep new road state in `CityGrid` as packed arrays so the simulation and the cars read the same data. Put car movement rules into small helper functions in `traffic.gd` (`_gap_ahead`, `_may_enter`, `_light_green`) so each can be tested alone. Add a headless test script that builds a small road layout and checks the numbers in section 10.

## 2. Player experience

In the first 30 seconds after loading a city, the player sees cars keep a clear gap behind each other. When the car in front stops at a junction, the cars behind slow down smoothly and stop in a short queue instead of driving into each other. Busy crossroads now show orange or red in the traffic view (T), and the monthly report shows those cells as the worst congestion.

The player opens the build menu Roads tab and finds three new cards: Direction, Traffic lights and Roundabout. They pick Traffic lights and click a red crossroads. Four small poles with lamps appear on the corners. Every 15 seconds the lamps swap between green for north–south and green for east–west, and cars queue at the red side. After the next month, that junction turns from red to yellow in the traffic view.

Next they drag the Direction tool along a busy avenue. White arrows appear on the road, the cars all turn to drive the same way, and that road's tint gets lighter at the next month. Finally they build a road across a river: the road cells over water become a bridge on pillars, and the cost shown in the hint includes 30 per water cell.

## 3. Exact mechanics

**Road state per cell** (packed arrays in `CityGrid`, one entry per cell):

- `road_dir`: 0 two way, 1 one way north, 2 east, 3 south, 4 west.
- `road_control`: 0 none, 1 traffic lights, 2 roundabout ring.
- `road_flow`: effective capacity, recomputed whenever a road or its neighbours change.

**Moving between cells** (used by the monthly search and by cars). A move from cell A to neighbour B in direction m is allowed when both cells are connected roads and:

- if A is a ring cell, m equals A's ring direction, or B is not part of the ring (leaving the roundabout);
- else if A is one way, m equals A's direction;
- and if B is one way and not a ring cell, m is not the opposite of B's direction (no driving the wrong way in).

**Traffic lights:** cycle of 30 seconds of game time; seconds 0–15 green for north–south movement, 15–30 green for east–west. Cars that are already inside the junction cell always leave it.

**Uncontrolled junctions:** a car waits at the edge of the junction while the junction cell holds another car, or while a car is waiting on the road to its right. If a car has waited over 3 seconds, it goes anyway (breaks four-way deadlocks).

**Roundabouts:** cars on the ring go first. A car entering waits while a ring car is in the entry cell or in the ring cell just before it.

**Car spacing:** each lane keeps at least 6 m between car centres. Acceleration 3 m/s², braking 6 m/s², top speed 9 m/s, slowed further by congestion. Safe speed behind a car = sqrt(2 × 6 × (gap − 6)).

**Spawning:** the number of cars is the smaller of the commuter count / 8, 300, and half of what fits (road cells × 2 lanes × cell length / 6 m × 0.5). A car only spawns if its first lane has no car within 6 m.

**State list:**

- Car: DRIVING, WAITING (stopped by gap, light or give-way), FINISHED (respawned on a new route).
- Light: NS_GREEN, EW_GREEN.
- Tool: IDLE, DRAGGING (Direction and road tools), PREVIEW (Lights, Roundabout hover).

**Input table:**

| Input | Action |
|---|---|
| Build menu Roads tab → Direction | Select Direction tool |
| Left drag with Direction | Set dragged road cells one way in the drag direction (second drag the same way sets them two way) |
| Left click with Direction | Cycle two way → one way → other way → two way |
| Left click with Traffic lights | Place lights on a junction (300); click lights again to remove (refund 150) |
| Left click with Roundabout | Build a 3x3 roundabout centred on the cursor (400) |
| Road / Avenue drag over water | Builds bridge cells (+30 each) |
| Bulldoze on a ring cell or island | Removes the whole roundabout, leaving the ring as plain two way road |
| T | Traffic view (unchanged key, now shows junction congestion) |

**Starting values table:**

| Value | Start |
|---|---|
| Junction factor, no control | 0.60 |
| Junction factor, traffic lights | 0.85 |
| Junction factor, roundabout | 1.00 |
| One way factor | 1.5 |
| Traffic lights price / refund | 300 / 150 |
| Green time per direction | 15 s |
| Roundabout price | 400 |
| Bridge extra per water cell | 30 |
| Minimum gap per lane | 6 m |
| Car acceleration / braking | 3 / 6 m/s² |
| Give-way deadlock timeout | 3 s |
| Save format version | 8 |

## 4. Technical plan

- `CityGrid` gets `road_dir`, `road_control` (PackedByteArray) and `road_flow` (PackedFloat32Array). `_set_links` recomputes `road_flow` for the cell and its neighbours. New helpers: `can_move(a, b, m)`, `set_direction(cell, d)`, `set_lights(cell, on)`, `is_junction(cell)`, `make_roundabout(centre)`, `clear_roundabout(cell)`.
- `Simulation._compute_traffic` keeps its backward search from workplaces, but only uses a link from current to neighbour when `can_move(neighbour, current, …)` is true, and divides by `road_flow` instead of `road_capacity`. `congestion_at` uses `road_flow`.
- `Building` gets `one_way` and `control`; the road shape code grows: bits 0–3 road mask, 4–6 ramp, 7–9 direction, bit 10 lights, bit 11 bridge, bit 12 ring. `KenneyModels._road_parts` adds arrow parts, four lamp poles and pillars under bridges.
- `BuildingType.Kind` gets TRAFFIC (card-only tools) and ISLAND (roundabout centre). New `.tres`: `direction.tres`, `traffic_lights.tres`, `roundabout.tres`.
- `Builder` gets tools DIRECTION, LIGHTS and ROUNDABOUT, and lets ROAD and AVENUE place on water.
- `traffic.gd` rewrite: each car has route, cell index, progress, speed, wait time and lane key `cell*4+heading`. Every frame, cars are grouped by lane, sorted by progress, and each car's speed is limited by the car ahead, a red light, give-way or the ring rule. A second small MultiMesh draws the light lamps, coloured by phase.
- `SaveGame` version 8 saves `dir` and `ctl` per road and the island as a normal building.

### Why this approach

Putting direction and control in grid arrays means one source of truth: the monthly search, the cars, the renderer and the save file all read the same bytes. Limiting gap by lane with a per-frame sort keeps cost at O(n log n) for 300 cars with no physics bodies. The flow factor is a single multiplication in the existing congestion maths, so the monthly cost barely changes.

### Scenes, resources and project settings to create by hand

- Create `data/direction.tres`, `data/traffic_lights.tres`, `data/roundabout.tres` (BuildingType, category ROADS) with icons.
- No new input actions: the tools are reached from the build menu. No new scene nodes; Traffic keeps its node in `main.tscn`.

## 5. Build order

1. **Car following.** Rewrite traffic.gd with per-car speed, lane gaps, smooth acceleration and the spawn cap. Test: on a long straight road with a jam, no two cars in a lane are closer than 6 m, and cars stop and start without jumping.
2. **Grid road state and flow.** Add road_dir, road_control, road_flow and junction factors; use road_flow in the monthly search and congestion. Test: a four-way crossroads with the same load as a straight cell shows 1/0.6 times the congestion.
3. **Direction tool.** Add the tool, arrows and the move rule in the search and in car routes. Test: a one way road carries 1.5× and no route goes against the arrows.
4. **Traffic lights.** Tool, poles and lamps, 15 s phases, cars stop at red. Test: junction flow factor becomes 0.85 and cars on the red axis wait.
5. **Roundabouts.** 3x3 build, island, ring directions, give-way on entry, bulldoze removes it. Test: ring cells are anticlockwise, factor 1.0, routes around it reach all four exits.
6. **Bridges.** Roads on water, +30 per cell, pillars, deck at height 1. Test: a road across a 2-cell river connects both banks and costs road + 60.
7. **Save and load.** Version 8 with dir and ctl; old saves load as two way. Test: save, clear, load gives the same arrays and the same congestion.

## 6. Game feel

Cars ease in and out; braking is quicker than speeding up, so queues tighten and then spread out like real traffic. Lamps are bright, unlit sides are dark, so the phase reads from far away. Arrows are white and pale enough not to hide the road, but drawn every cell so the direction is always clear. The roundabout island has a fountain so it looks like a place, not a hole. Bridges sit on thin pillars so the river stays visible underneath.

## 7. Edge cases and common bugs

- Direction cut-offs: a one way road can make homes unreachable. They then count as unconnected in the next month, like a missing road, which the player sees in the existing warnings.
- A one way cell with a ramp or a bridge still needs arrows drawn at the deck height.
- Lights placed and then the junction removed: keep the lights flag but use factor 1.0; rebuilding the junction brings them back.
- Bulldozing a single ring cell must dissolve the whole roundabout, otherwise one-way ring cells are left pointing into nothing.
- Roundabout on uneven land, on water, outside owned plots or over buildings is refused with a clear hint.
- Car arrays must be rebuilt when roads change, or cars keep driving on removed roads.
- A four-way junction where every side has a waiting car would lock forever; the 3 second timeout fixes it.
- Bridge cells must not place on water in the middle of the sea away from land if no road leads there; they follow normal road rules (connect to a road or the edge).
- Old saves without `dir` must default to 0, not crash.

## 8. Performance limits

- 300 cars at 60 fps: car update under 1 ms per frame.
- Monthly traffic search with 2,000 buildings must stay within 2 ms of the phase 14 time.
- Flow recompute is per changed cell only; never a full 65,536-cell pass during play.
- Light lamps: one MultiMesh, updated only when the phase flips.

## 9. Out of scope

- Turn lanes, pedestrians, buses, trams and parking.
- Players adjusting light timing.
- Car rules feeding back into the monthly simulation.
- Bridges with height or that ships pass under.

### Later phases

- Public transport (bus lines and stops) using the same direction rules.
- Smarter commuters that spread over several routes instead of the single shortest one.

## 10. Acceptance checklist

- [ ] No two cars in the same lane are ever closer than 6 m.
- [ ] Cars accelerate and brake smoothly; no sudden jumps.
- [ ] The number of cars never exceeds what fits on the roads.
- [ ] A crossroads with no control has 60% of the cell's flow, 85% with lights, 100% on a roundabout.
- [ ] The Direction tool makes one way roads with arrows; they carry 1.5× and routes respect them.
- [ ] Traffic lights cost 300, switch every 15 s and cars stop at red.
- [ ] Roundabouts cost 400, are 3x3, run anticlockwise and ring cars go first.
- [ ] Roads can cross water as bridges for 30 extra per water cell.
- [ ] Cars give way to the right at junctions without lights.
- [ ] Save and load keep directions, lights and roundabouts; old saves load as two way.
- [ ] All earlier test suites still pass.
