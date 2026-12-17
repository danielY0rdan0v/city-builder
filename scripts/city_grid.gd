class_name CityGrid
extends Node3D
## Remembers what is built on every cell of the map and converts between grid
## cells and positions in the 3D world. Building nodes are children of this node.

signal building_placed(building: Building)
signal building_removed(building: Building)

const NEIGHBORS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
## North, east, south, west: the order of the bits in a road mask.
const ROAD_SIDES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]

## Number of cells along each side of the square map.
@export var grid_size: int = 64
## Width of one cell in metres.
@export var cell_size: float = 4.0
## Draws all the buildings.
@export var renderer: CityRenderer

## Which building stands on each cell. Empty cells are simply not in it.
var buildings: Dictionary[Vector2i, Building] = {}
## Monthly upkeep of everything on the map, kept up to date on every change.
var total_upkeep: int = 0
## The same buildings sorted by kind, so the simulation never has to search.
## Index = BuildingType.Kind. Read only: change the city with place() and remove().
var _by_kind: Array[Array] = []
## Commuters per month each cell can carry: 0 = no road. Index = y * grid_size + x.
var road_capacity := PackedInt32Array()


func _init() -> void:
	for kind: int in BuildingType.Kind.size():
		var list: Array[Building] = []
		_by_kind.append(list)


func _ready() -> void:
	road_capacity.resize(grid_size * grid_size)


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


## Centre of a cell, on the ground.
func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * cell_size, 0.0, (cell.y + 0.5) * cell_size)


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


func place(type: BuildingType, cell: Vector2i, play_pop: bool = true) -> Building:
	assert(is_free(cell), "Tried to build on a cell that is taken or off the map.")
	var building := Building.new()
	if type.kind == BuildingType.Kind.ROAD:
		building.road_mask = road_mask_at(cell)
	var facing: float = _facing_for(cell)
	if type.kind == BuildingType.Kind.ROAD and KenneyModels.enabled:
		facing = 0.0  # Kenney road pieces turn themselves (see KenneyModels).
	building.setup(type, cell, renderer, facing)
	building.position = cell_to_world(cell)
	buildings[cell] = building
	_by_kind[type.kind].append(building)
	total_upkeep += type.upkeep
	if building.is_road():
		road_capacity[cell_index(cell)] = maxi(1, type.traffic_capacity)
	add_child(building)
	building.show_in_world(play_pop)
	if building.is_road():
		_refresh_neighbors(cell)
	else:
		building.connected = touches_road(cell) or not type.needs_road
	building_placed.emit(building)
	return building


func remove(cell: Vector2i) -> void:
	var building: Building = get_building(cell)
	if building == null:
		return
	buildings.erase(cell)
	_by_kind[building.type.kind].erase(building)
	total_upkeep -= building.type.upkeep
	if building.is_road():
		road_capacity[cell_index(cell)] = 0
	building.hide_from_world()
	if building.is_road():
		_refresh_neighbors(cell)
	building_removed.emit(building)
	building.queue_free()


## Removes everything at once (used when loading a saved game).
func clear() -> void:
	for cell: Vector2i in buildings.keys():
		var building: Building = buildings[cell]
		building.hide_from_world()
		building.queue_free()
	buildings.clear()
	for list: Array in _by_kind:
		list.clear()
	total_upkeep = 0
	road_capacity.fill(0)


## Angle that turns a model's front towards a neighbouring road (or a random side).
func _facing_for(cell: Vector2i) -> float:
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor != null and neighbor.is_road():
			return atan2(float(offset.x), float(offset.y))
	return PI * 0.5 * ((cell.x + cell.y) % 4)


func get_all_buildings() -> Array[Building]:
	var result: Array[Building] = []
	result.assign(buildings.values())
	return result


## Which sides of a cell have a road: 1 = north (-z), 2 = east (+x), 4 = south (+z), 8 = west (-x).
func road_mask_at(cell: Vector2i) -> int:
	var mask: int = 0
	var bit: int = 1
	for offset: Vector2i in ROAD_SIDES:
		var neighbor: Building = get_building(cell + offset)
		if neighbor != null and neighbor.is_road():
			mask |= bit
		bit <<= 1
	return mask


## After a road is added or removed, re-check the 4 buildings around it.
func _refresh_neighbors(cell: Vector2i) -> void:
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor == null:
			continue
		if neighbor.is_road():
			neighbor.set_road_mask(road_mask_at(neighbor.cell))
		else:
			neighbor.connected = touches_road(neighbor.cell) or not neighbor.type.needs_road
