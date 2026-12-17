class_name WorldMap
extends Node
## The land the city is built on: a height and a terrain type for every cell,
## made from a seed. The same seed always makes the same world, so saves only
## store the seed (plus the forest the player cleared).
##
## Every array is indexed z * world_size + x, like the other per-cell arrays.

## Sent after generate() or make_flat() filled the arrays.
signal world_changed
## Sent when building on a forest cell removed its trees.
signal forest_cleared(cell: Vector2i)

enum Terrain { OCEAN, RIVER, PLAINS, HILLS, MOUNTAINS }

## Bump this when the generator changes, so old saves can tell (see save_game.gd).
const GENERATOR_VERSION: int = 1

## Cells along each side of the square world.
@export var world_size: int = 256
## Height of one step in metres. Heights are whole steps so Kenney tiles stay flat.
@export_range(0.25, 4.0, 0.25) var step_height: float = 1.0
## 0 = a new random seed every new game. Any other number always makes the same world.
@export var fixed_seed: int = 0

@export_group("Generation")
## Size of the hills: lower = bigger, smoother shapes. Per cell.
@export_range(0.001, 0.05, 0.001) var height_frequency: float = 0.008
## How much the land rises from west (ocean) to east, 0-1 over the whole map.
@export_range(0.0, 1.0) var east_rise: float = 0.35
## The coast sits about this many cells from the west edge.
@export var coast_cells: int = 20
## Thresholds on the 0-1 height value for steps 1 (plains), 2 and 3 (hills).
@export var plains_below: float = 0.48
@export var hills2_below: float = 0.60
@export var hills3_below: float = 0.70
## Highest mountain step.
@export var max_step: int = 8
## Size of the forest patches (per cell) and how much of the land they cover (higher = less).
@export_range(0.001, 0.2, 0.001) var forest_frequency: float = 0.03
@export_range(-1.0, 1.0) var forest_threshold: float = 0.2

## The seed this world was made from.
var world_seed: int = 0
## True for the flat world that old saves load into.
var flat: bool = false
## Height in steps, 0 = water bed.
var heights := PackedByteArray()
## Terrain enum value per cell.
var terrain := PackedByteArray()
## 1 = trees stand here.
var forest := PackedByteArray()
## River cells: their place along the river, 0 at the source, counting up to the sea.
## -1 everywhere else. Stored for later features (bridges, boats, flooding).
var river_order := PackedInt32Array()
## Cells whose forest the player cleared, in the order it happened (saved).
var cleared_forest: Array[int] = []


func _ready() -> void:
	if heights.is_empty():
		generate_new()


func cell_count() -> int:
	return world_size * world_size


func index_of(cell: Vector2i) -> int:
	return cell.y * world_size + cell.x


func is_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < world_size and cell.y < world_size


## Height in steps (0 outside the map, so nothing connects off the edge).
func height_at(cell: Vector2i) -> int:
	if heights.is_empty() or not is_in_bounds(cell):
		return 0
	return heights[index_of(cell)]


## Height of the top of a cell in metres.
func top_at(cell: Vector2i) -> float:
	return height_at(cell) * step_height


func terrain_at(cell: Vector2i) -> Terrain:
	if terrain.is_empty() or not is_in_bounds(cell):
		return Terrain.OCEAN
	return terrain[index_of(cell)] as Terrain


func is_buildable(cell: Vector2i) -> bool:
	var t: Terrain = terrain_at(cell)
	return t == Terrain.PLAINS or t == Terrain.HILLS


func is_hill(cell: Vector2i) -> bool:
	return terrain_at(cell) == Terrain.HILLS


func has_forest(cell: Vector2i) -> bool:
	return not forest.is_empty() and is_in_bounds(cell) and forest[index_of(cell)] == 1


func is_water(cell: Vector2i) -> bool:
	var t: Terrain = terrain_at(cell)
	return t == Terrain.OCEAN or t == Terrain.RIVER


## Removes the trees on a cell for good (building on it clears it).
func clear_forest(cell: Vector2i) -> void:
	if not has_forest(cell):
		return
	var index: int = index_of(cell)
	forest[index] = 0
	cleared_forest.append(index)
	forest_cleared.emit(cell)


## New game: a world from fixed_seed, or from a random seed if it is 0.
func generate_new() -> void:
	var new_seed: int = fixed_seed
	if new_seed == 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		new_seed = rng.randi_range(1, 2_000_000_000)
	generate(new_seed)


## The flat world that saves from before the generated world load into:
## all plains at step 1, no water, no forest.
func make_flat() -> void:
	world_seed = 0
	flat = true
	_resize()
	heights.fill(1)
	terrain.fill(Terrain.PLAINS)
	forest.fill(0)
	river_order.fill(-1)
	cleared_forest.clear()
	world_changed.emit()


## Makes the whole world from a seed. Only the seeded noise and RNG are used,
## so the same seed always gives the same world.
func generate(new_seed: int) -> void:
	var started: int = Time.get_ticks_msec()
	world_seed = new_seed
	flat = false
	_resize()
	cleared_forest.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = new_seed

	var height_noise := FastNoiseLite.new()
	height_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	height_noise.seed = new_seed
	height_noise.frequency = height_frequency
	height_noise.fractal_octaves = 4
	var coast_noise := FastNoiseLite.new()
	coast_noise.seed = new_seed + 1
	coast_noise.frequency = 0.03
	var forest_noise := FastNoiseLite.new()
	forest_noise.seed = new_seed + 2
	forest_noise.frequency = forest_frequency
	var river_noise := FastNoiseLite.new()
	river_noise.seed = new_seed + 3
	river_noise.frequency = 0.04

	var size: int = world_size
	# 1-3. Heights, ocean, plains, hills, mountains.
	for z: int in size:
		var coast: float = coast_cells + 8.0 * coast_noise.get_noise_1d(z)
		for x: int in size:
			var i: int = z * size + x
			if x < coast:
				heights[i] = 0
				terrain[i] = Terrain.OCEAN
				continue
			if x < coast + 4.0:
				heights[i] = 1
				terrain[i] = Terrain.PLAINS
				continue
			var e: float = (height_noise.get_noise_2d(x, z) + 1.0) * 0.5 + east_rise * float(x) / size - east_rise * 0.5
			var step: int
			if e < plains_below:
				step = 1
			elif e < hills2_below:
				step = 2
			elif e < hills3_below:
				step = 3
			else:
				step = mini(4 + int((e - hills3_below) * 25.0), max_step)
			heights[i] = step
			terrain[i] = Terrain.PLAINS if step == 1 else (Terrain.HILLS if step <= 3 else Terrain.MOUNTAINS)

	# 4. The river: from the east edge, one cell west at a time, into the ocean.
	var z_now: int = rng.randi_range(size / 4, size * 3 / 4)
	var order: int = 0
	for x: int in range(size - 1, -1, -1):
		var target: int = clampi(z_now + int(round(river_noise.get_noise_1d(x) * 1.5)), 4, size - 6)
		var step_z: int = signi(target - z_now)
		# A sideways move adds its own cells first, so the river stays joined by edges.
		if step_z != 0:
			z_now += step_z
		var reached_sea: bool = terrain[z_now * size + x] == Terrain.OCEAN
		for dz: int in 2:
			var i: int = (z_now + dz) * size + x
			if terrain[i] == Terrain.OCEAN:
				continue
			heights[i] = 0
			terrain[i] = Terrain.RIVER
			river_order[i] = order
		# Corner fill for the sideways move: the cell we came from in this column.
		if step_z != 0 and x + 1 < size:
			var back: int = (z_now + (1 if step_z < 0 else 0)) * size + x + 1
			if terrain[back] != Terrain.OCEAN and terrain[back] != Terrain.RIVER:
				heights[back] = 0
				terrain[back] = Terrain.RIVER
				river_order[back] = order
		order += 1
		if reached_sea:
			break

	# 5. Forest on plains and hills.
	for i: int in size * size:
		var t: int = terrain[i]
		if (t == Terrain.PLAINS or t == Terrain.HILLS) \
				and forest_noise.get_noise_2d(i % size, i / size) > forest_threshold:
			forest[i] = 1
	print("World %d generated in %d ms" % [new_seed, Time.get_ticks_msec() - started])
	world_changed.emit()


## Re-applies forest the player cleared (after generating the same seed on load).
func apply_cleared_forest(indices: Array) -> void:
	for value: Variant in indices:
		var i: int = int(value)
		if i >= 0 and i < forest.size():
			forest[i] = 0
			cleared_forest.append(i)
	world_changed.emit()


func _resize() -> void:
	var count: int = cell_count()
	heights.resize(count)
	terrain.resize(count)
	forest.resize(count)
	forest.fill(0)
	river_order.resize(count)
	river_order.fill(-1)
