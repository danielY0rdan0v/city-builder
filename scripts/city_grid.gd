class_name CityGrid
extends Node3D
## Remembers what is built on every cell of the map and converts between grid
## cells and positions in the 3D world. Building nodes are children of this node.

signal building_placed(building: Building)
signal building_removed(building: Building)

const NEIGHBORS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

## Number of cells along each side of the square map.
@export var grid_size: int = 64
## Width of one cell in metres.
@export var cell_size: float = 4.0

## Which building stands on each cell. Empty cells are simply not in it.
var buildings: Dictionary[Vector2i, Building] = {}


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


func place(type: BuildingType, cell: Vector2i) -> Building:
	assert(is_free(cell), "Tried to build on a cell that is taken or off the map.")
	var building := Building.new()
	building.setup(type, cell, cell_size)
	building.position = cell_to_world(cell)
	buildings[cell] = building
	add_child(building)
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
	if building.is_road():
		_refresh_neighbors(cell)
	building_removed.emit(building)
	building.queue_free()


func get_all_buildings() -> Array[Building]:
	var result: Array[Building] = []
	result.assign(buildings.values())
	return result


## After a road is added or removed, re-check the 4 buildings around it.
func _refresh_neighbors(cell: Vector2i) -> void:
	for offset: Vector2i in NEIGHBORS:
		var neighbor: Building = get_building(cell + offset)
		if neighbor != null and not neighbor.is_road():
			neighbor.connected = touches_road(neighbor.cell) or not neighbor.type.needs_road
