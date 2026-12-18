class_name WaterSystem
extends Node
## Water and sewage: the underground pipe layer, which buildings each pipe
## network reaches, who gets water and sewage, and river pollution.
##
## Pipes are not buildings: they are one byte per cell, so they can run under
## roads and houses. Pipe cells join through their 4 edges into networks (a
## union-find, as in PowerGrid). A building joins the network of any pipe
## within pipe_reach cells of its footprint. Pumps make water, outlets and
## treatment plants take sewage; both must touch water and have power.
## When a network is short, the buildings fewest pipe steps from a working
## facility are served first.
##
## Like PowerGrid it recomputes at most once a frame after changes, and the
## Simulation calls recompute() each month right after power.

## used / made for water, used / capacity for sewage, summed over all networks.
signal water_changed(water_used: int, water_made: int, sewage_used: int, sewage_cap: int)
## Sent when pipes are laid or removed (the underground view redraws).
signal pipes_changed()

@export var grid: CityGrid
@export var world: WorldMap
## Pipes only go on owned land. Optional.
@export var plots: LandPlots
## Facilities need power. Optional.
@export var simulation: Simulation
@export var power: PowerGrid

@export_group("Rules")
## Cells between a pipe and a building's footprint that still connect (diagonals count).
@export_range(0, 6) var pipe_reach: int = 2
## River cells (by flow order) that an outlet's pollution reaches downstream.
@export_range(1, 200) var river_spread: int = 40
## Cells around an outlet on the ocean that its pollution reaches.
@export_range(1, 30) var ocean_spread: int = 6
## A pump touching water more polluted than this gives dirty water.
@export_range(0.0, 100.0) var dirty_above: float = 20.0

## 1 where a pipe lies (index = y * size + x).
var pipes := PackedByteArray()
## Pollution points per cell, 0 to 100, worked out with each recompute.
var pollution := PackedFloat32Array()

## Totals after the last recompute.
var water_wanted: int = 0
var water_made: int = 0
var water_used: int = 0
var sewage_wanted: int = 0
var sewage_cap: int = 0
var sewage_used: int = 0
## Buildings that want water and have none.
var dry_count: int = 0
## Working pumps that stand in dirty water.
var dirty_pumps: int = 0
var last_ms: float = 0.0

var _size: int = 0
var _queued: bool = false
var _links_dirty: bool = true
## Pipe cells, as a set of cell indices.
var _pipe_cells: Dictionary[int, bool] = {}
## Network (root pipe cell) of each pipe cell, -1 where there is no pipe.
var _pipe_root := PackedInt32Array()
## Buildings in reach of a pipe and the pipe cell each one hangs on.
var _members: Array[Building] = []
var _member_pipe := PackedInt32Array()
## Network number (0, 1, 2 ...) of each member, and the members of each network.
var _member_net := PackedInt32Array()
var _net_members: Array[PackedInt32Array] = []
## Every building that wants water (to mark the ones out of reach as dry).
var _consumers: Array[Building] = []
## River cells by flow order, for pollution.
var _river_by_order: Dictionary[int, PackedInt32Array] = {}
var _river_cached: bool = false


func _ready() -> void:
	_resize()
	grid.building_placed.connect(_on_grid_changed)
	grid.building_removed.connect(_on_grid_changed)
	if power != null:
		power.power_changed.connect(func(_w: int, _p: int, _u: int) -> void: _queue())
	if world != null:
		world.world_changed.connect(func() -> void:
			_river_by_order.clear()
			_river_cached = false
			_queue())


func _resize() -> void:
	_size = grid.grid_size
	if pipes.size() != _size * _size:
		pipes.resize(_size * _size)
		pipes.fill(0)
		_pipe_cells.clear()
	pollution.resize(_size * _size)


func _on_grid_changed(building: Building) -> void:
	if not building.is_road():
		_links_dirty = true
	_queue()


func _queue() -> void:
	if _queued:
		return
	_queued = true
	_recompute_later.call_deferred()


func _recompute_later() -> void:
	if _queued:
		recompute()


# --- Pipes -------------------------------------------------------------------

func has_pipe(cell: Vector2i) -> bool:
	return grid.is_in_bounds(cell) and pipes[cell.y * _size + cell.x] == 1


func pipe_count() -> int:
	return _pipe_cells.size()


## Why a pipe can't go here, or "" if it can.
func pipe_problem(cell: Vector2i) -> String:
	if not grid.is_in_bounds(cell):
		return "Off the map"
	if plots != null and not plots.owns_cell(cell):
		return "Buy this land first (K)"
	if world != null and world.is_water(cell):
		return "Can't lay pipe in water"
	if pipes[cell.y * _size + cell.x] == 1:
		return "Pipe already here"
	return ""


func lay_pipe(cells: Array[Vector2i]) -> void:
	var changed: bool = false
	for cell: Vector2i in cells:
		if pipe_problem(cell) == "":
			var i: int = cell.y * _size + cell.x
			pipes[i] = 1
			_pipe_cells[i] = true
			changed = true
	if changed:
		_links_dirty = true
		pipes_changed.emit()
		_queue()


func remove_pipe(cells: Array[Vector2i]) -> void:
	var changed: bool = false
	for cell: Vector2i in cells:
		if has_pipe(cell):
			var i: int = cell.y * _size + cell.x
			pipes[i] = 0
			_pipe_cells.erase(i)
			changed = true
	if changed:
		_links_dirty = true
		pipes_changed.emit()
		_queue()


func clear_pipes() -> void:
	pipes.fill(0)
	_pipe_cells.clear()
	_links_dirty = true
	pipes_changed.emit()
	_queue()


## Every pipe cell index (for drawing and saving).
func pipe_cells() -> PackedInt32Array:
	return PackedInt32Array(_pipe_cells.keys())


# --- Facilities --------------------------------------------------------------

## True if a cell along the outside edge of this area is river or ocean.
func touches_water(anchor: Vector2i, size: Vector2i) -> bool:
	return _water_cell_next_to(anchor, size) >= 0


## Index of a water cell along the area's outside edge, or -1. Prefers river
## cells (they carry pollution downstream).
func _water_cell_next_to(anchor: Vector2i, size: Vector2i) -> int:
	if world == null:
		return -1
	var found: int = -1
	for x: int in range(anchor.x, anchor.x + size.x):
		for y: int in [anchor.y - 1, anchor.y + size.y]:
			found = _better_water(Vector2i(x, y), found)
	for y: int in range(anchor.y, anchor.y + size.y):
		for x: int in [anchor.x - 1, anchor.x + size.x]:
			found = _better_water(Vector2i(x, y), found)
	return found


func _better_water(cell: Vector2i, found: int) -> int:
	if not grid.is_in_bounds(cell) or not world.is_water(cell):
		return found
	var i: int = cell.y * _size + cell.x
	if found < 0 or (world.river_order[i] >= 0 and world.river_order[found] < 0):
		return i
	return found


## A pump, outlet or treatment plant that does its job right now.
func is_working(building: Building) -> bool:
	var type: BuildingType = building.type
	if type.kind != BuildingType.Kind.WATER:
		return false
	if type.needs_road and not building.connected:
		return false
	if simulation != null and not simulation.has_power(building):
		return false
	return not type.needs_water_edge or touches_water(building.cell, building.footprint)


## Water a building uses (and sewage it makes): the same as its power use.
## Facilities use none.
func use_of(building: Building) -> int:
	var type: BuildingType = building.type
	if type.kind == BuildingType.Kind.WATER or type.kind == BuildingType.Kind.POWER:
		return 0
	return type.get_power_use(building.level)


## Buildings that want water and have none (for the drop icons).
func dark_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for building: Building in _consumers:
		if not building.has_water:
			result.append(building)
	return result


# --- Networks ----------------------------------------------------------------

func recompute() -> void:
	var start: int = Time.get_ticks_usec()
	_queued = false
	_resize()
	if _links_dirty:
		_rebuild_links()
	_share()
	last_ms = (Time.get_ticks_usec() - start) / 1000.0
	PerfStats.add("water", last_ms)
	water_changed.emit(water_used, water_made, sewage_used, sewage_cap)


## Groups pipe cells into networks and finds which pipe each building hangs on.
func _rebuild_links() -> void:
	_links_dirty = false
	var size: int = _size
	_pipe_root.resize(size * size)
	_pipe_root.fill(-1)
	var parent: Dictionary[int, int] = {}
	for i: int in _pipe_cells:
		parent[i] = i
	# Union with the pipe to the west and to the north: that covers every edge once.
	for i: int in _pipe_cells:
		if i % size > 0 and pipes[i - 1] == 1:
			_union(parent, i, i - 1)
		if i >= size and pipes[i - size] == 1:
			_union(parent, i, i - size)
	for i: int in _pipe_cells:
		_pipe_root[i] = _find(parent, i)

	# Each pipe marks the cells around it (pipe_reach) with its own index, so a
	# building only has to read its own footprint cells.
	var near := PackedInt32Array()
	near.resize(size * size)
	near.fill(-1)
	# Distance to the pipe stored in `near` (255 = none yet).
	var near_dist := PackedByteArray()
	near_dist.resize(size * size)
	near_dist.fill(255)
	var r: int = pipe_reach
	for i: int in _pipe_cells:
		var px: int = i % size
		var py: int = i / size
		var x0: int = maxi(0, px - r)
		var x1: int = mini(size - 1, px + r)
		for y: int in range(maxi(0, py - r), mini(size - 1, py + r) + 1):
			var row: int = y * size
			var dy: int = absi(y - py)
			for x: int in range(x0, x1 + 1):
				# Closer pipes win: a pipe right under a cell beats one 2 away.
				var d: int = maxi(absi(x - px), dy)
				if d < near_dist[row + x]:
					near_dist[row + x] = d
					near[row + x] = i

	_members.clear()
	_consumers.clear()
	_member_pipe.clear()
	_member_net.clear()
	_net_members.clear()
	var net_of_root: Dictionary[int, int] = {}
	for building: Building in grid.get_all_buildings():
		var type: BuildingType = building.type
		var is_facility: bool = type.kind == BuildingType.Kind.WATER
		if not is_facility:
			if type.kind == BuildingType.Kind.POWER or type.power_use.is_empty():
				continue  # Roads, parks, plants and towers use no water.
			_consumers.append(building)
		var pipe: int = -1
		var best: int = 255
		for dy: int in building.footprint.y:
			var row: int = (building.cell.y + dy) * size + building.cell.x
			for dx: int in building.footprint.x:
				if near_dist[row + dx] < best:
					best = near_dist[row + dx]
					pipe = near[row + dx]
		if pipe >= 0:
			var root: int = _pipe_root[pipe]
			if not net_of_root.has(root):
				net_of_root[root] = _net_members.size()
				_net_members.append(PackedInt32Array())
			var net: int = net_of_root[root]
			_net_members[net].append(_members.size())
			_member_net.append(net)
			_members.append(building)
			_member_pipe.append(pipe)


func _dist(a: int, b: int) -> int:
	return maxi(absi(a % _size - b % _size), absi(a / _size - b / _size))


static func _find(parent: Dictionary[int, int], i: int) -> int:
	while parent[i] != i:
		parent[i] = parent[parent[i]]
		i = parent[i]
	return i


static func _union(parent: Dictionary[int, int], a: int, b: int) -> void:
	var ra: int = _find(parent, a)
	var rb: int = _find(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)


## Who gets water and sewage, then pollution and dirty water.
func _share() -> void:
	for building: Building in _consumers:
		building.has_water = false
		building.has_sewage = false
		building.dirty_water = false
	var count: int = _members.size()
	var nets: int = _net_members.size()
	var made := PackedInt32Array()
	made.resize(nets)
	var cap := PackedInt32Array()
	cap.resize(nets)
	var wanted := PackedInt32Array()
	wanted.resize(nets)
	# Each member's use (0 for facilities), worked out once.
	var uses := PackedInt32Array()
	uses.resize(count)
	var pumps: Array[int] = []
	var drains: Array[int] = []
	var reached_use: int = 0
	for k: int in count:
		var building: Building = _members[k]
		var net: int = _member_net[k]
		var type: BuildingType = building.type
		if type.kind == BuildingType.Kind.WATER:
			if is_working(building):
				made[net] += type.water_output
				cap[net] += type.sewage_capacity
				if type.water_output > 0:
					pumps.append(k)
				if type.sewage_capacity > 0:
					drains.append(k)
		else:
			uses[k] = use_of(building)
			wanted[net] += uses[k]
			reached_use += uses[k]
	# Buildings no pipe reaches count towards what the city needs too.
	var all_use: int = 0
	for building: Building in _consumers:
		all_use += use_of(building)
	water_wanted = all_use
	sewage_wanted = all_use
	water_made = 0
	sewage_cap = 0
	water_used = 0
	sewage_used = 0
	var served_sewage := PackedInt32Array()
	served_sewage.resize(nets)
	for net: int in nets:
		water_made += made[net]
		sewage_cap += cap[net]
		water_used += _serve(net, made[net], wanted[net], pumps, uses, true)
		served_sewage[net] = _serve(net, cap[net], wanted[net], drains, uses, false)
		sewage_used += served_sewage[net]

	_pollute(drains, cap, served_sewage)

	# Dirty pumps spoil the water of their whole network.
	dirty_pumps = 0
	var dirty_nets: Dictionary[int, bool] = {}
	for k: int in pumps:
		var pump: Building = _members[k]
		var spot: int = _water_cell_next_to(pump.cell, pump.footprint)
		if spot >= 0 and pollution[spot] > dirty_above:
			dirty_pumps += 1
			dirty_nets[_member_net[k]] = true
	for net: int in dirty_nets:
		for k: int in _net_members[net]:
			var building: Building = _members[k]
			if building.has_water and uses[k] > 0:
				building.dirty_water = true
	dry_count = 0
	for building: Building in _consumers:
		if not building.has_water:
			dry_count += 1


## Serves the buildings of one network with `amount` of water (or sewage).
## Returns how much was used.
func _serve(net: int, amount: int, wanted: int, sources: Array[int], uses: PackedInt32Array, is_water: bool) -> int:
	var members: PackedInt32Array = _net_members[net]
	if amount >= wanted:
		for k: int in members:
			if uses[k] > 0:
				if is_water:
					_members[k].has_water = true
				else:
					_members[k].has_sewage = true
		return wanted
	if amount <= 0:
		return 0
	# Short: pipe steps from the pipes the working facilities hang on.
	var steps: Dictionary[int, int] = {}
	var queue := PackedInt32Array()
	for k: int in sources:
		var p: int = _member_pipe[k]
		if _member_net[k] == net and not steps.has(p):
			steps[p] = 0
			queue.append(p)
	var head: int = 0
	var size: int = _size
	while head < queue.size():
		var p: int = queue[head]
		head += 1
		var next: int = steps[p] + 1
		var x: int = p % size
		if x > 0 and pipes[p - 1] == 1 and not steps.has(p - 1):
			steps[p - 1] = next
			queue.append(p - 1)
		if x < size - 1 and pipes[p + 1] == 1 and not steps.has(p + 1):
			steps[p + 1] = next
			queue.append(p + 1)
		if p >= size and pipes[p - size] == 1 and not steps.has(p - size):
			steps[p - size] = next
			queue.append(p - size)
		if p + size < pipes.size() and pipes[p + size] == 1 and not steps.has(p + size):
			steps[p + size] = next
			queue.append(p + size)
	# Buckets by step count, then serve in that order.
	var buckets: Dictionary[int, PackedInt32Array] = {}
	for k: int in members:
		if uses[k] <= 0:
			continue
		var step: int = steps.get(_member_pipe[k], 1 << 20)
		if not buckets.has(step):
			buckets[step] = PackedInt32Array()
		var list: PackedInt32Array = buckets[step]
		list.append(k)
		buckets[step] = list
	var left: int = amount
	var keys: Array = buckets.keys()
	keys.sort()
	for step: int in keys:
		for k: int in buckets[step]:
			if uses[k] <= left:
				left -= uses[k]
				if is_water:
					_members[k].has_water = true
				else:
					_members[k].has_sewage = true
		if left <= 0:
			break
	return amount - left


# --- Pollution ---------------------------------------------------------------

func _pollute(drains: Array[int], caps: PackedInt32Array, served: PackedInt32Array) -> void:
	pollution.fill(0.0)
	if world == null or drains.is_empty():
		return
	if not _river_cached:
		_river_cached = true
		for i: int in world.river_order.size():
			var order: int = world.river_order[i]
			if order >= 0:
				if not _river_by_order.has(order):
					_river_by_order[order] = PackedInt32Array()
				var cells: PackedInt32Array = _river_by_order[order]
				cells.append(i)
				_river_by_order[order] = cells
	for k: int in drains:
		var drain: Building = _members[k]
		var net: int = _member_net[k]
		var cap: int = caps[net]
		if cap <= 0:
			continue
		var load: float = float(served[net]) / cap
		var amount: float = drain.type.pollution * load
		if amount <= 0.0:
			continue
		var spot: int = _water_cell_next_to(drain.cell, drain.footprint)
		if spot < 0:
			continue
		var order: int = world.river_order[spot]
		if order >= 0:
			for step: int in river_spread:
				var cells: PackedInt32Array = _river_by_order.get(order + step, PackedInt32Array())
				var value: float = amount * (1.0 - float(step) / river_spread)
				for i: int in cells:
					pollution[i] = minf(100.0, pollution[i] + value)
		else:
			var sx: int = spot % _size
			var sy: int = spot / _size
			for dy: int in range(-ocean_spread, ocean_spread + 1):
				for dx: int in range(-ocean_spread, ocean_spread + 1):
					var cell := Vector2i(sx + dx, sy + dy)
					if not grid.is_in_bounds(cell) or not world.is_water(cell):
						continue
					var d: float = Vector2(dx, dy).length()
					if d > ocean_spread:
						continue
					var i: int = cell.y * _size + cell.x
					pollution[i] = minf(100.0, pollution[i] + amount * (1.0 - d / (ocean_spread + 1.0)))


## Pollution at a cell, 0 to 100.
func pollution_at(cell: Vector2i) -> float:
	if not grid.is_in_bounds(cell):
		return 0.0
	return pollution[cell.y * _size + cell.x]


## True when this pump draws polluted water.
func is_dirty_pump(pump: Building) -> bool:
	var spot: int = _water_cell_next_to(pump.cell, pump.footprint)
	return spot >= 0 and pollution[spot] > dirty_above


# --- Saving ------------------------------------------------------------------

func get_save_data() -> Dictionary:
	var cells: Array = Array(pipe_cells())
	cells.sort()
	return {"pipes": cells}


func load_save_data(data: Dictionary) -> void:
	_resize()
	pipes.fill(0)
	_pipe_cells.clear()
	for value: Variant in data.get("pipes", []):
		var i: int = int(value)
		if i >= 0 and i < pipes.size():
			pipes[i] = 1
			_pipe_cells[i] = true
	_links_dirty = true
	pipes_changed.emit()
