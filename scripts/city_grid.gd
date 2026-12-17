class_name CityGrid
extends Node3D
## Remembers what is built on every cell of the map and converts between grid
## cells and positions in the 3D world. Building nodes are children of this node.

signal building_placed(building: Building)
signal building_removed(building: Building)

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


func _init() -> void:
	for kind: int in BuildingType.Kind.size():
		var list: Array[Building] = []
		_by_kind.append(list)


func _ready() -> void:
	road_capacity.resize(grid_size * grid_size)
	road_links.resize(grid_size * grid_size)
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
	var y: float = world.top_at(cell) if world != null else 0.0
	return Vector3((cell.x + 0.5) * cell_size, y, (cell.y + 0.5) * cell_size)


## Height (in steps) of a cell's terrain.
func height_at(cell: Vector2i) -> int:
	return world.height_at(cell) if world != null else 0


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
	if building.is_road():
		road_capacity[cell_index(building.cell)] = 0
		road_links[cell_index(building.cell)] = 0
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
