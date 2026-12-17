class_name CityGrid
extends Node3D
## Remembers what is built on every cell of the map and converts between grid
## cells and positions in the 3D world. Building nodes are children of this node.

signal building_placed(building: Building)
signal building_removed(building: Building)
## Sent when one way roads, traffic lights or roundabouts change.
signal road_rules_changed()

const NEIGHBORS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## North, east, south, west: the order of the bits in a road mask.
const ROAD_SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

## Number of cells along each side of the square map. Must match WorldMap.world_size.
@export var grid_size: int = 256
## Width of one cell in metres.
@export var cell_size: float = 4.0
## Draws all the buildings.
@export var renderer: CityRenderer
## The terrain: heights, water, mountains, forest.
@export var world: WorldMap
## Which plots the city owns. Nothing is built outside them.
@export var plots: LandPlots

@export_group("Traffic")
## Share of a road's flow a crossroads (3 or 4 road neighbours) carries with no control.
@export_range(0.1, 1.0, 0.05) var junction_flow: float = 0.6
## The same with traffic lights.
@export_range(0.1, 1.0, 0.05) var lights_flow: float = 0.85
## The same on a roundabout.
@export_range(0.1, 1.0, 0.05) var roundabout_flow: float = 1.0
## One way roads carry this many times more.
@export_range(1.0, 3.0, 0.1) var one_way_flow: float = 1.5
## Extra dollars for every road cell built over water (a bridge).
@export var bridge_cost: int = 30

@export_group("Terrain costs")
## Building on a hill cell costs this many times the normal price.
@export_range(1.0, 3.0, 0.05) var hill_cost_factor: float = 1.5
## Extra dollars for every forest cell cleared to build.
@export var forest_clear_cost: int = 20

## Which building stands on each cell. Empty cells are simply not in it.
## A big building is stored under every cell it covers, so never loop over
## this to count buildings: use get_all_buildings() or buildings_of_kind().
var buildings: Dictionary[Vector2i, Building] = {}
## Every building once, in the order they were placed.
var _all: Array[Building] = []
## Monthly upkeep of everything on the map, kept up to date on every change.
var total_upkeep: int = 0
## The same buildings sorted by kind, so the simulation never has to search.
## Index = BuildingType.Kind. Read only: change the city with place() and remove().
var _by_kind: Array[Array] = []
## Commuters per month each cell can carry: 0 = no road. Index = y * grid_size + x.
var road_capacity := PackedInt32Array()
## For road cells: which sides are linked to the next road (bits 1 N, 2 E, 4 S, 8 W).
## Roads only link at the same height, or through a ramp. The traffic search reads this.
var road_links := PackedByteArray()
## 0 = two way. 1-4 = one way towards north, east, south or west.
var road_dir := PackedByteArray()
## 0 = nothing, CONTROL_LIGHTS = traffic lights, CONTROL_RING = part of a roundabout.
var road_control := PackedByteArray()
## Sides a car may leave a road cell by (bits like road_links), after one way
## roads and roundabouts. The monthly traffic search and the cars read this.
var road_out := PackedByteArray()
## Commuters per month the cell really carries: capacity x crossroads factor x one way factor.
var road_flow := PackedFloat32Array()
## Bridges: 0 = not a bridge, else the deck height in steps + 1.
var bridge_deck := PackedByteArray()
## Roundabouts: ring cell index -> centre cell index (and centre -> centre).
var _ring_of: Dictionary[int, int] = {}

const CONTROL_LIGHTS: int = 1
const CONTROL_RING: int = 2
## Ring direction (0 N, 1 E, 2 S, 3 W) for each of the 8 cells around a
## roundabout's centre: anticlockwise seen from above (north up).
const RING_DIRS: Dictionary = {
	Vector2i(-1, -1): 2, Vector2i(0, -1): 3, Vector2i(1, -1): 3,
	Vector2i(-1, 0): 2, Vector2i(1, 0): 0,
	Vector2i(-1, 1): 1, Vector2i(0, 1): 1, Vector2i(1, 1): 0,
}


func _init() -> void:
	for kind: int in BuildingType.Kind.size():
		var list: Array[Building] = []
		_by_kind.append(list)


func _ready() -> void:
	road_capacity.resize(grid_size * grid_size)
	road_links.resize(grid_size * grid_size)
	road_dir.resize(grid_size * grid_size)
	road_control.resize(grid_size * grid_size)
	road_out.resize(grid_size * grid_size)
	road_flow.resize(grid_size * grid_size)
	bridge_deck.resize(grid_size * grid_size)
	if world != null and world.world_size != grid_size:
		push_error("CityGrid.grid_size (%d) and WorldMap.world_size (%d) differ." % [grid_size, world.world_size])


func cell_index(cell: Vector2i) -> int:
	return cell.y * grid_size + cell.x


func index_to_cell(index: int) -> Vector2i:
	return Vector2i(index % grid_size, index / grid_size)


## Every building of one kind. Don't change the array you get back.
func buildings_of_kind(kind: BuildingType.Kind) -> Array[Building]:
	return _by_kind[kind]


func count_of_kind(kind: BuildingType.Kind) -> int:
	return _by_kind[kind].size()


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < grid_size and cell.y < grid_size


func is_free(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and not buildings.has(cell)


func get_building(cell: Vector2i) -> Building:
	return buildings.get(cell, null)


## Centre of a cell, on top of its terrain step.
func cell_to_world(cell: Vector2i) -> Vector3:
	var y: float = height_at(cell) * world.step_height if world != null else 0.0
	return Vector3((cell.x + 0.5) * cell_size, y, (cell.y + 0.5) * cell_size)


## Height (in steps) of a cell's terrain.
## A bridge cell counts at its deck height.
func height_at(cell: Vector2i) -> int:
	if world == null:
		return 0
	if is_in_bounds(cell):
		var deck: int = bridge_deck[cell.y * grid_size + cell.x]
		if deck > 0:
			return deck - 1
	return world.height_at(cell)


## Where a car drives over a cell: half a step higher in the middle of a ramp.
func surface_at(cell: Vector2i) -> Vector3:
	var p: Vector3 = cell_to_world(cell)
	var road: Building = get_building(cell)
	if road != null and road.is_road() and road.ramp_dir >= 0 and world != null:
		p.y += world.step_height * 0.5
	return p


func world_to_cell(world_position: Vector3) -> Vector2i:
	return Vector2i(floori(world_position.x / cell_size), floori(world_position.z / cell_size))


## True if a road is on one of the 4 cells next to this one (not diagonally).
func touches_road(cell: Vector2i) -> bool:
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor != null and neighbor.is_road():
			return true
	return false


## True if a building of this kind is within `radius` cells (a square around the cell).
## Loops over the nearby cells only, so it stays fast in a big city.
func has_kind_within(cell: Vector2i, radius: int, kind: BuildingType.Kind) -> bool:
	for dx: int in range(-radius, radius + 1):
		for dy: int in range(-radius, radius + 1):
			var other: Building = get_building(cell + Vector2i(dx, dy))
			if other != null and other.type.kind == kind:
				return true
	return false


## True if every cell of a `size` footprint starting at `anchor` is on the map and empty.
func is_area_free(anchor: Vector2i, size: Vector2i) -> bool:
	for dy: int in size.y:
		for dx: int in size.x:
			if not is_free(anchor + Vector2i(dx, dy)):
				return false
	return true


## True if a road touches any outer edge of the footprint (not diagonally).
func area_touches_road(anchor: Vector2i, size: Vector2i) -> bool:
	for index: int in _around_indices(anchor, size):
		if index >= 0 and road_capacity[index] > 0:
			return true
	return false


## Why a building can't stand on this footprint, or "" if it can.
func area_problem(anchor: Vector2i, size: Vector2i) -> String:
	if not is_in_bounds(anchor) or not is_in_bounds(anchor + size - Vector2i.ONE):
		return "Off the map"
	var h: int = height_at(anchor)
	var flat: bool = true
	for dy: int in size.y:
		for dx: int in size.x:
			var cell: Vector2i = anchor + Vector2i(dx, dy)
			if plots != null and not plots.owns_cell(cell):
				return "Buy this land first (K)"
			if world != null and not world.is_buildable(cell):
				return "Can't build here"
			if height_at(cell) != h:
				flat = false
	if not flat:
		return "Not flat"
	if not is_area_free(anchor, size):
		return "Taken"
	return ""


## What it costs to build `type` here: hills cost more, forest costs extra to clear.
func build_cost(type: BuildingType, anchor: Vector2i, size: Vector2i) -> int:
	var on_hill: bool = false
	var forest_cells: int = 0
	if world != null:
		for dy: int in size.y:
			for dx: int in size.x:
				var cell: Vector2i = anchor + Vector2i(dx, dy)
				on_hill = on_hill or world.is_hill(cell)
				if world.has_forest(cell):
					forest_cells += 1
	var cost: float = type.cost * (hill_cost_factor if on_hill else 1.0)
	return int(round(cost)) + forest_cells * forest_clear_cost


## The cells just outside a footprint's 4 edges, as cell indices. -1 = off the
## map or at another height (a road there can never connect to this building).
func _around_indices(anchor: Vector2i, size: Vector2i) -> PackedInt32Array:
	var result := PackedInt32Array()
	var outside: Array[Vector2i] = []
	for dx: int in size.x:
		outside.append(anchor + Vector2i(dx, -1))
		outside.append(anchor + Vector2i(dx, size.y))
	for dy: int in size.y:
		outside.append(anchor + Vector2i(-1, dy))
		outside.append(anchor + Vector2i(size.x, dy))
	var h: int = height_at(anchor)
	for cell: Vector2i in outside:
		result.append(cell_index(cell) if is_in_bounds(cell) and height_at(cell) == h else -1)
	return result


## Centre of a footprint, on the ground.
func area_to_world(anchor: Vector2i, size: Vector2i) -> Vector3:
	return cell_to_world(anchor) + Vector3((size.x - 1) * cell_size * 0.5, 0.0, (size.y - 1) * cell_size * 0.5)


## Places a building with its anchor (smallest x and y corner) at `cell`.
## `rotation` is in quarter turns (0-3) and only matters for big buildings.
func place(type: BuildingType, cell: Vector2i, play_pop: bool = true, rotation: int = 0) -> Building:
	var size: Vector2i = type.footprint(rotation)
	assert(is_area_free(cell, size), "Tried to build on a cell that is taken or off the map.")
	var building := Building.new()
	building.rotation_steps = posmod(rotation, 4)
	building.footprint = size
	building.around = _around_indices(cell, size)
	if world != null:
		for dy: int in size.y:
			for dx: int in size.x:
				world.clear_forest(cell + Vector2i(dx, dy))
	var facing: float = _facing_for(cell)
	if type.kind == BuildingType.Kind.ROAD and KenneyModels.enabled:
		facing = 0.0  # Kenney road pieces turn themselves (see KenneyModels).
	elif type.is_multi_cell():
		facing = facing_for_rotation(building.rotation_steps)
	if type.kind == BuildingType.Kind.ROAD and world != null and world.is_water(cell):
		if bridge_deck[cell_index(cell)] == 0:  # A loaded save may have set it already.
			bridge_deck[cell_index(cell)] = _deck_height_for(cell) + 1
		building.is_bridge = true
	building.setup(type, cell, renderer, facing)
	building.position = area_to_world(cell, size)
	for covered: Vector2i in building.cells():
		buildings[covered] = building
	_all.append(building)
	_by_kind[type.kind].append(building)
	total_upkeep += type.upkeep
	if building.is_road():
		road_capacity[cell_index(cell)] = maxi(1, type.traffic_capacity)
		_update_ramp(building)
		_set_links(building)
	add_child(building)
	building.show_in_world(play_pop)
	if building.is_road():
		_refresh_neighbors(cell)
	else:
		building.connected = _is_connected(building)
	building_placed.emit(building)
	return building


## The model turn for a big building: rotation 0 faces +z, each step turns 90 degrees clockwise.
static func facing_for_rotation(rotation: int) -> float:
	return -PI * 0.5 * rotation


## Removes the building on this cell. For a big building any of its cells works,
## and the whole building goes.
func remove(cell: Vector2i) -> void:
	var building: Building = get_building(cell)
	if building == null:
		return
	for covered: Vector2i in building.cells():
		buildings.erase(covered)
	_all.erase(building)
	_by_kind[building.type.kind].erase(building)
	total_upkeep -= building.type.upkeep
	if _ring_of.has(cell_index(building.cell)):
		clear_roundabout(building.cell)
	if building.is_road():
		var index: int = cell_index(building.cell)
		road_capacity[index] = 0
		road_links[index] = 0
		road_dir[index] = 0
		road_control[index] = 0
		road_out[index] = 0
		road_flow[index] = 0.0
		bridge_deck[index] = 0
	building.hide_from_world()
	if building.is_road():
		_refresh_neighbors(building.cell)
	building_removed.emit(building)
	building.queue_free()


## Removes everything at once (used when loading a saved game).
func clear() -> void:
	for building: Building in _all:
		building.hide_from_world()
		building.queue_free()
	_all.clear()
	buildings.clear()
	for list: Array in _by_kind:
		list.clear()
	total_upkeep = 0
	road_capacity.fill(0)
	road_links.fill(0)
	road_dir.fill(0)
	road_control.fill(0)
	road_out.fill(0)
	road_flow.fill(0.0)
	bridge_deck.fill(0)
	_ring_of.clear()


## Angle that turns a model's front towards a neighbouring road (or a random side).
func _facing_for(cell: Vector2i) -> float:
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor != null and neighbor.is_road():
			return atan2(float(offset.x), float(offset.y))
	return PI * 0.5 * ((cell.x + cell.y) % 4)


func get_all_buildings() -> Array[Building]:
	return _all.duplicate()


## Which sides of a road are linked to the road next to it:
## 1 = north (-z), 2 = east (+x), 4 = south (+z), 8 = west (-x).
## Two roads link when their edges meet at the same height (see edge_height).
func road_mask_at(cell: Vector2i) -> int:
	var road: Building = get_building(cell)
	if road == null or not road.is_road():
		return 0
	var mask: int = 0
	for d: int in 4:
		var neighbor: Building = get_building(cell + ROAD_SIDES[d])
		if neighbor == null or not neighbor.is_road():
			continue
		var mine: int = edge_height(road, d)
		if mine >= 0 and mine == edge_height(neighbor, (d + 2) % 4):
			mask |= 1 << d
	return mask


## The height (in steps) of a road's edge on side d (0 N, 1 E, 2 S, 3 W).
## A flat road is the same on every side; a ramp is one step higher on its
## high side, normal on the opposite side, and has no road on the other two.
## -1 = no road leaves on that side.
func edge_height(road: Building, d: int) -> int:
	var h: int = height_at(road.cell)
	if road.ramp_dir < 0:
		return h
	if d == road.ramp_dir:
		return h + 1
	if d == (road.ramp_dir + 2) % 4:
		return h
	return -1


## Turns a flat road into a ramp when a road one step higher is next to it and
## it has no other links that a ramp would break (only one on the opposite side).
## A ramp whose high road went away turns flat again.
func _update_ramp(road: Building) -> void:
	if road.ramp_dir >= 0:
		var high: Building = get_building(road.cell + ROAD_SIDES[road.ramp_dir])
		if high != null and high.is_road() and edge_height(high, (road.ramp_dir + 2) % 4) == height_at(road.cell) + 1:
			return
		road.ramp_dir = -1
	var h: int = height_at(road.cell)
	for d: int in 4:
		var neighbor: Building = get_building(road.cell + ROAD_SIDES[d])
		if neighbor == null or not neighbor.is_road() or edge_height(neighbor, (d + 2) % 4) != h + 1:
			continue
		# Only allowed if every other flat link is on the opposite side.
		var ok: bool = true
		for other: int in 4:
			if other == d or other == (d + 2) % 4:
				continue
			var side: Building = get_building(road.cell + ROAD_SIDES[other])
			if side != null and side.is_road() and edge_height(side, (other + 2) % 4) == h:
				ok = false
		if ok:
			road.ramp_dir = d
			return


func _set_links(road: Building) -> void:
	var mask: int = road_mask_at(road.cell)
	road_links[cell_index(road.cell)] = mask
	road.set_road_shape(mask, road.ramp_dir)
	_update_rules(cell_index(road.cell))


## After a road is added or removed, re-check the roads and buildings around it.
func _refresh_neighbors(cell: Vector2i) -> void:
	var touched: Array[Building] = []
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor == null or touched.has(neighbor):
			continue
		touched.append(neighbor)
		if neighbor.is_road():
			_update_ramp(neighbor)
		else:
			neighbor.connected = _is_connected(neighbor)
	# Links depend on ramps, so set them once every ramp is decided.
	var centre: Building = get_building(cell)
	if centre != null and centre.is_road():
		_set_links(centre)
	for neighbor: Building in touched:
		if neighbor.is_road():
			_set_links(neighbor)


## True if the building works: it touches a road on any edge, or needs none.
func _is_connected(building: Building) -> bool:
	if not building.type.needs_road:
		return true
	for index: int in building.around:
		if index >= 0 and road_capacity[index] > 0:
			return true
	return false


# --- Traffic rules -----------------------------------------------------------

## Offsets in cell indices for north, east, south, west.
func _side_step(d: int) -> int:
	match d:
		0:
			return -grid_size
		1:
			return 1
		2:
			return grid_size
	return -1


## True for a road cell with 3 or 4 linked road neighbours.
func is_junction(index: int) -> bool:
	var links: int = road_links[index]
	return (links & 1) + ((links >> 1) & 1) + ((links >> 2) & 1) + ((links >> 3) & 1) >= 3


## The crossroads factor for a cell: 1 for plain road, less at a crossroads
## unless it has lights or is on a roundabout.
func junction_factor(index: int) -> float:
	if road_control[index] == CONTROL_RING:
		return roundabout_flow
	if not is_junction(index):
		return 1.0
	return lights_flow if road_control[index] == CONTROL_LIGHTS else junction_flow


## True if a car may drive from cell index `from` out of side d (0 N, 1 E, 2 S, 3 W).
func can_move(from: int, d: int) -> bool:
	return road_out[from] & (1 << d) != 0


## Works out road_out and road_flow for one road cell.
func _update_rules(index: int) -> void:
	if road_capacity[index] == 0:
		road_out[index] = 0
		road_flow[index] = 0.0
		return
	var links: int = road_links[index]
	var my_dir: int = road_dir[index] - 1
	var on_ring: bool = road_control[index] == CONTROL_RING
	var out: int = 0
	for d: int in 4:
		if links & (1 << d) == 0:
			continue
		var other: int = index + _side_step(d)
		var other_ring: bool = road_control[other] == CONTROL_RING
		if on_ring:
			# Round the ring the right way, or leave the roundabout.
			if d != my_dir and other_ring:
				continue
		elif my_dir >= 0 and d != my_dir:
			continue
		# Never into a one way road against its arrows.
		var other_dir: int = road_dir[other] - 1
		if other_dir >= 0 and not other_ring and d == (other_dir + 2) % 4:
			continue
		out |= 1 << d
	road_out[index] = out
	var factor: float = junction_factor(index)
	if my_dir >= 0 and not on_ring:
		factor *= one_way_flow
	road_flow[index] = road_capacity[index] * factor


## Updates the rules of a cell and its 4 neighbours, and the road's look.
func _update_rules_around(cell: Vector2i) -> void:
	for offset: Vector2i in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var c: Vector2i = cell + offset
		if not is_in_bounds(c):
			continue
		_update_rules(cell_index(c))
		_update_road_look(c)


## Gives a road building its arrows, light poles and ring flag.
func _update_road_look(cell: Vector2i) -> void:
	var road: Building = get_building(cell)
	if road == null or not road.is_road():
		return
	var index: int = cell_index(cell)
	road.set_traffic_look(road_dir[index] - 1, road_control[index] == CONTROL_LIGHTS and is_junction(index),
		road_control[index] == CONTROL_RING)


## Height of a new bridge deck: the highest land road can meet next to it,
## or the deck of a bridge next to it, or 1.
func _deck_height_for(cell: Vector2i) -> int:
	var best: int = -1
	for offset: Vector2i in NEIGHBORS:
		var c: Vector2i = cell + offset
		if not is_in_bounds(c):
			continue
		var deck: int = bridge_deck[cell_index(c)]
		if deck > 0:
			best = maxi(best, deck - 1)
		elif world != null and not world.is_water(c):
			best = maxi(best, world.height_at(c))
	return best if best >= 0 else 1


## Why a road can't go on this cell, or "". Unlike buildings, roads may cross water.
func road_problem(cell: Vector2i) -> String:
	if world == null or not world.is_water(cell):
		return area_problem(cell, Vector2i.ONE)
	if not is_in_bounds(cell):
		return "Off the map"
	if plots != null and not plots.owns_cell(cell):
		return "Buy this land first (K)"
	if not is_free(cell):
		return "Taken"
	return ""


## Price of one road cell, with the bridge extra over water.
func road_cost(type: BuildingType, cell: Vector2i) -> int:
	if world != null and world.is_water(cell):
		return type.cost + bridge_cost
	return build_cost(type, cell, Vector2i.ONE)


## Sets a road one way (d = 0 N, 1 E, 2 S, 3 W) or two way (d = -1).
## Returns false if the cell is no road or is part of a roundabout.
func set_direction(cell: Vector2i, d: int) -> bool:
	var road: Building = get_building(cell)
	if road == null or not road.is_road():
		return false
	var index: int = cell_index(cell)
	if road_control[index] == CONTROL_RING:
		return false
	road_dir[index] = d + 1 if d >= 0 else 0
	_update_rules_around(cell)
	road_rules_changed.emit()
	return true


func direction_at(cell: Vector2i) -> int:
	return road_dir[cell_index(cell)] - 1 if is_in_bounds(cell) else -1


## Puts traffic lights on a road cell, or takes them away.
func set_lights(cell: Vector2i, on: bool) -> bool:
	var road: Building = get_building(cell)
	if road == null or not road.is_road():
		return false
	var index: int = cell_index(cell)
	if road_control[index] == CONTROL_RING:
		return false
	road_control[index] = CONTROL_LIGHTS if on else 0
	_update_rules_around(cell)
	road_rules_changed.emit()
	return true


func has_lights(cell: Vector2i) -> bool:
	return is_in_bounds(cell) and road_control[cell_index(cell)] == CONTROL_LIGHTS


## Every road cell with traffic lights that is a crossroads now.
func light_cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for road: Building in buildings_of_kind(BuildingType.Kind.ROAD):
		var index: int = cell_index(road.cell)
		if road_control[index] == CONTROL_LIGHTS and is_junction(index):
			result.append(road.cell)
	return result


## Why a roundabout can't be centred here, or "".
func roundabout_problem(centre: Vector2i) -> String:
	var anchor: Vector2i = centre - Vector2i.ONE
	if not is_in_bounds(anchor) or not is_in_bounds(centre + Vector2i.ONE):
		return "Off the map"
	var h: int = height_at(centre)
	for dy: int in 3:
		for dx: int in 3:
			var cell: Vector2i = anchor + Vector2i(dx, dy)
			if plots != null and not plots.owns_cell(cell):
				return "Buy this land first (K)"
			if world != null and not world.is_buildable(cell):
				return "Can't build here"
			if height_at(cell) != h:
				return "Not flat"
			var there: Building = get_building(cell)
			if there != null and (not there.is_road() or bridge_deck[cell_index(cell)] > 0):
				return "Taken"
			if _ring_of.has(cell_index(cell)):
				return "Roundabout already here"
	return ""


## Builds a roundabout: road on the 8 cells around the centre (keeping roads that
## are there), all one way anticlockwise, and an island in the middle.
func make_roundabout(centre: Vector2i, road_type: BuildingType, island_type: BuildingType) -> Building:
	if get_building(centre) != null:
		remove(centre)
	var centre_index: int = cell_index(centre)
	for offset: Vector2i in RING_DIRS:
		var cell: Vector2i = centre + offset
		if get_building(cell) == null:
			place(road_type, cell, true)
		var index: int = cell_index(cell)
		road_dir[index] = int(RING_DIRS[offset]) + 1
		road_control[index] = CONTROL_RING
		_ring_of[index] = centre_index
	_ring_of[centre_index] = centre_index
	var island: Building = place(island_type, centre, true)
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			var c: Vector2i = centre + Vector2i(dx, dy)
			if is_in_bounds(c):
				_update_rules(cell_index(c))
				_update_road_look(c)
	road_rules_changed.emit()
	return island


## Turns a roundabout back into plain two way roads and removes its island.
## `cell` is any of its 9 cells.
func clear_roundabout(cell: Vector2i) -> void:
	var index: int = cell_index(cell)
	if not _ring_of.has(index):
		return
	var centre: Vector2i = index_to_cell(_ring_of[index])
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c: Vector2i = centre + Vector2i(dx, dy)
			var i: int = cell_index(c)
			_ring_of.erase(i)
			if road_control[i] == CONTROL_RING:
				road_control[i] = 0
				road_dir[i] = 0
	var island: Building = get_building(centre)
	if island != null and island.type.kind == BuildingType.Kind.ISLAND:
		remove(centre)
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			var c: Vector2i = centre + Vector2i(dx, dy)
			if is_in_bounds(c):
				_update_rules(cell_index(c))
				_update_road_look(c)
	road_rules_changed.emit()


## Centre cells of every roundabout.
func roundabout_centres() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for index: int in _ring_of:
		if _ring_of[index] == index:
			result.append(index_to_cell(index))
	return result


## The centre of the roundabout this cell belongs to, or (-1, -1).
func roundabout_centre_of(cell: Vector2i) -> Vector2i:
	if not is_in_bounds(cell):
		return Vector2i(-1, -1)
	var index: int = cell_index(cell)
	return index_to_cell(_ring_of[index]) if _ring_of.has(index) else Vector2i(-1, -1)


func is_ring(index: int) -> bool:
	return road_control[index] == CONTROL_RING


## The ring cell whose cars drive into this ring cell, or -1.
func ring_before(index: int) -> int:
	if road_control[index] != CONTROL_RING:
		return -1
	for d: int in 4:
		var other: int = index + _side_step(d)
		if other < 0 or other >= road_control.size() or road_control[other] != CONTROL_RING:
			continue
		if road_dir[other] - 1 == (d + 2) % 4 and _ring_of.get(other, -2) == _ring_of.get(index, -3):
			return other
	return -1


## Save data for one way roads, lights and roundabouts.
func get_traffic_save_data() -> Dictionary:
	var dirs: Array = []
	var lights: Array = []
	for road: Building in buildings_of_kind(BuildingType.Kind.ROAD):
		var index: int = cell_index(road.cell)
		if road_control[index] == CONTROL_RING:
			continue
		if road_dir[index] > 0:
			dirs.append([road.cell.x, road.cell.y, road_dir[index] - 1])
		if road_control[index] == CONTROL_LIGHTS:
			lights.append([road.cell.x, road.cell.y])
	var rings: Array = []
	for centre: Vector2i in roundabout_centres():
		rings.append([centre.x, centre.y])
	var bridges: Array = []
	for road: Building in buildings_of_kind(BuildingType.Kind.ROAD):
		if road.is_bridge:
			bridges.append([road.cell.x, road.cell.y, bridge_deck[cell_index(road.cell)] - 1])
	return {"dir": dirs, "lights": lights, "rings": rings, "bridges": bridges}


## Call before the roads are placed when loading, so bridges keep their deck height.
func preset_bridges(data: Dictionary, offset: Vector2i = Vector2i.ZERO) -> void:
	for entry: Variant in data.get("bridges", []):
		var cell := Vector2i(int(entry[0]), int(entry[1])) + offset
		if is_in_bounds(cell):
			bridge_deck[cell_index(cell)] = clampi(int(entry[2]), 0, 250) + 1


## Puts saved directions, lights and roundabouts back. The island buildings
## and ring roads are already placed by the normal building list.
func load_traffic_save_data(data: Dictionary, offset: Vector2i = Vector2i.ZERO) -> void:
	for entry: Variant in data.get("rings", []):
		var centre := Vector2i(int(entry[0]), int(entry[1])) + offset
		if not is_in_bounds(centre):
			continue
		var centre_index: int = cell_index(centre)
		for ring_offset: Vector2i in RING_DIRS:
			var cell: Vector2i = centre + ring_offset
			var road: Building = get_building(cell)
			if road == null or not road.is_road():
				continue
			var index: int = cell_index(cell)
			road_dir[index] = int(RING_DIRS[ring_offset]) + 1
			road_control[index] = CONTROL_RING
			_ring_of[index] = centre_index
		_ring_of[centre_index] = centre_index
	for entry: Variant in data.get("dir", []):
		var cell := Vector2i(int(entry[0]), int(entry[1])) + offset
		var road: Building = get_building(cell)
		if road != null and road.is_road() and road_control[cell_index(cell)] != CONTROL_RING:
			road_dir[cell_index(cell)] = clampi(int(entry[2]), 0, 3) + 1
	for entry: Variant in data.get("lights", []):
		var cell := Vector2i(int(entry[0]), int(entry[1])) + offset
		var road: Building = get_building(cell)
		if road != null and road.is_road() and road_control[cell_index(cell)] != CONTROL_RING:
			road_control[cell_index(cell)] = CONTROL_LIGHTS
	for road: Building in buildings_of_kind(BuildingType.Kind.ROAD):
		_update_rules(cell_index(road.cell))
		_update_road_look(road.cell)
	road_rules_changed.emit()
