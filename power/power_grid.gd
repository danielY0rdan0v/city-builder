class_name PowerGrid
extends Node
## Works out which buildings have electricity.
##
## Every building except roads and parks is a node in a power network. Two
## nodes are linked when one of them lies within the other's power_reach
## (2 cells for most buildings, 6 for wire towers), measured from the edge of
## the footprint, diagonals included. A network makes the power of its plants;
## if that is less than its buildings want, the buildings the fewest links away
## from a plant get power first until it runs out.
##
## It recomputes when the city changes (once per frame at most) and when the
## Simulation asks at the start of each month. It knows nothing about the UI:
## the HUD, the icons and the P view listen to power_changed.

## wanted = power all buildings would use, produced = what all plants make,
## unpowered = buildings that want power and don't get it.
signal power_changed(wanted: int, produced: int, unpowered: int)

@export var grid: CityGrid
## For the windmill hill bonus. Optional.
@export var world: WorldMap
@export var sfx: Sfx

## Totals after the last recompute.
var wanted: int = 0
var produced: int = 0
var used: int = 0
var unpowered_count: int = 0
var network_count: int = 0
## Pairs [tower, other building] for the lines in the P view.
var tower_links: Array[Array] = []
## How long the last recompute took, in milliseconds.
var last_ms: float = 0.0

var _queued: bool = false
## True when a building (not a road) was placed or removed since the links were worked out.
var _links_dirty: bool = true
## Network (root node) of each node, kept between recomputes.
var _root_of := PackedInt32Array()
var _size: int = 0
## Working arrays of the last recompute.
var _nodes: Array[Building] = []
var _owner := PackedInt32Array()
var _reach := PackedInt32Array()
var _parent := PackedInt32Array()
## Footprint corners of each node (first and last cell).
var _x0 := PackedInt32Array()
var _y0 := PackedInt32Array()
var _x1 := PackedInt32Array()
var _y1 := PackedInt32Array()
## Links of buildings with a reach other than 2 (wire towers), both ways.
var _extra: Dictionary[int, PackedInt32Array] = {}
## True while the next recompute comes from the player building something
## (it may chime when every building gets power).
var _after_build: bool = false


func _ready() -> void:
	grid.building_placed.connect(_on_grid_changed)
	grid.building_removed.connect(_on_grid_changed)


## Many cells can change in one frame (a long road), so work it out once, later.
func _on_grid_changed(building: Building) -> void:
	_after_build = true
	# Roads don't change who is linked to whom (only whether a coal plant
	# runs), so they skip the expensive link step.
	if not building.is_road():
		_links_dirty = true
	if _queued:
		return
	_queued = true
	_recompute_later.call_deferred()


func _recompute_later() -> void:
	if _queued:
		recompute()


## Power this building makes (0 for everything but plants; a coal plant
## without a road makes nothing).
func output_of(building: Building) -> int:
	var type: BuildingType = building.type
	if type.kind != BuildingType.Kind.POWER or type.power_output <= 0:
		return 0
	if type.needs_road and not building.connected:
		return 0
	if type.power_output_hill > 0 and world != null and world.is_hill(building.cell):
		return type.power_output_hill
	return type.power_output


## Buildings that want power and have none (towers and plants never count).
func dark_buildings() -> Array[Building]:
	var result: Array[Building] = []
	for building: Building in _nodes:
		if not building.powered:
			result.append(building)
	return result


func use_of(building: Building) -> int:
	return building.type.get_power_use(building.level)


## Works out every network and who gets power. Sets Building.powered.
##
## Written for speed, because it runs after every build in a city of 4,000
## buildings: networks come from a union-find (a fast way to merge groups)
## over packed arrays, and neighbour lists are only worked out for networks
## that run short, and only until their power is used up.
func recompute() -> void:
	var start: int = Time.get_ticks_usec()
	_queued = false
	if _links_dirty or _size != grid.grid_size:
		_rebuild_links()
	_share_power()
	last_ms = (Time.get_ticks_usec() - start) / 1000.0
	PerfStats.add("power", last_ms)
	_after_build = false
	power_changed.emit(wanted, produced, unpowered_count)


## Finds every node and merges linked nodes into networks.
func _rebuild_links() -> void:
	_links_dirty = false
	_size = grid.grid_size
	_nodes.clear()
	for building: Building in grid.get_all_buildings():
		if building.type.carries_power():
			_nodes.append(building)
	var count: int = _nodes.size()

	# Which node stands on each cell (-1 = none). Footprints are copied into
	# packed arrays because reading them from the Building objects is slow.
	_owner.resize(_size * _size)
	_owner.fill(-1)
	_reach.resize(count)
	_parent.resize(count)
	var x0s: PackedInt32Array = _x0
	var y0s: PackedInt32Array = _y0
	var x1s: PackedInt32Array = _x1
	var y1s: PackedInt32Array = _y1
	x0s.resize(count)
	y0s.resize(count)
	x1s.resize(count)
	y1s.resize(count)
	for i: int in count:
		var b: Building = _nodes[i]
		_parent[i] = i
		_reach[i] = b.type.power_reach
		var cell: Vector2i = b.cell
		var size: Vector2i = b.footprint
		x0s[i] = cell.x
		y0s[i] = cell.y
		x1s[i] = cell.x + size.x - 1
		y1s[i] = cell.y + size.y - 1
		if size == Vector2i.ONE:
			_owner[cell.y * _size + cell.x] = i
		else:
			for dy: int in size.y:
				var row: int = (cell.y + dy) * _size + cell.x
				for dx: int in size.x:
					_owner[row + dx] = i

	# Links. Two reach-2 buildings are linked when they are at most 2 cells
	# apart, which is the same as their footprints grown by 1 cell touching.
	# So each one marks its grown footprint in `halo`, and finding a mark from
	# another building merges the two groups: 9 cells for a house instead of
	# looking at 25. Buildings with another reach (wire towers) look around
	# themselves directly and remember their links.
	var halo := PackedInt32Array()
	halo.resize(_size * _size)
	halo.fill(-1)
	_extra.clear()
	tower_links.clear()
	for i: int in count:
		var r: int = _reach[i]
		if r == 2:
			var x0: int = maxi(0, x0s[i] - 1)
			var x1: int = mini(_size - 1, x1s[i] + 1)
			var y1: int = mini(_size - 1, y1s[i] + 1)
			var last: int = i
			for y: int in range(maxi(0, y0s[i] - 1), y1 + 1):
				var row: int = y * _size
				for x: int in range(x0, x1 + 1):
					var h: int = halo[row + x]
					if h == -1:
						halo[row + x] = i
					elif h != last:
						last = h
						# Cheap check first: most neighbours are already in the same group.
						if _parent[h] != _parent[i]:
							_union(i, h)
		elif r > 0:
			var b: Building = _nodes[i]
			var is_tower: bool = b.type.power_output == 0 and b.type.kind == BuildingType.Kind.POWER
			for j: int in _scan(i):
				var rj: int = _reach[j]
				# The one with the longer reach adds the link (the lower index on a tie).
				if rj > r or (rj == r and j < i):
					continue
				_union(i, j)
				_add_extra(i, j)
				_add_extra(j, i)
				if is_tower:
					tower_links.append([b, _nodes[j]])

	_root_of.resize(count)
	for i: int in count:
		_root_of[i] = _find(i)


## Adds up each network and decides who gets power.
func _share_power() -> void:
	var count: int = _nodes.size()
	var root_of: PackedInt32Array = _root_of
	# Totals per network (indexed by the network's root node).
	var made := PackedInt32Array()
	made.resize(count)
	var want := PackedInt32Array()
	want.resize(count)
	var outputs := PackedInt32Array()
	outputs.resize(count)
	var uses := PackedInt32Array()
	uses.resize(count)
	for i: int in count:
		var root: int = root_of[i]
		var b: Building = _nodes[i]
		var type: BuildingType = b.type
		if type.kind == BuildingType.Kind.POWER:
			outputs[i] = output_of(b)
			made[root] += outputs[i]
		elif not type.power_use.is_empty():
			var use: int = type.power_use[clampi(b.level - 1, 0, type.power_use.size() - 1)]
			uses[i] = use
			want[root] += use
	var before_unpowered: int = unpowered_count
	wanted = 0
	produced = 0
	used = 0
	network_count = 0
	# Plants of each network that runs short, by root.
	var short_plants: Dictionary[int, PackedInt32Array] = {}
	for i: int in count:
		var root: int = root_of[i]
		if root == i:
			network_count += 1
			wanted += want[i]
			produced += made[i]
		if made[root] >= want[root]:
			_nodes[i].powered = true
			used += uses[i]
		else:
			# Towers and plants never count as unpowered.
			_nodes[i].powered = uses[i] == 0
			if outputs[i] > 0:
				if not short_plants.has(root):
					short_plants[root] = PackedInt32Array()
				var plants: PackedInt32Array = short_plants[root]
				plants.append(i)
				short_plants[root] = plants
	for root: int in short_plants:
		_share_closest_first(short_plants[root], made[root], uses)
	unpowered_count = 0
	for i: int in count:
		if not _nodes[i].powered:
			unpowered_count += 1
	if _after_build and before_unpowered > 0 and unpowered_count == 0 and sfx != null:
		sfx.play_chime()


## A network that makes too little: walk outwards from its plants, fewest
## links first, and give power to each building whose use still fits. Stops
## as soon as the power is used up, so a big dark city costs little.
func _share_closest_first(plants: PackedInt32Array, budget: int, uses: PackedInt32Array) -> void:
	var seen := PackedByteArray()
	seen.resize(_nodes.size())
	var order: PackedInt32Array = plants.duplicate()
	for n: int in plants:
		seen[n] = 1
	var left: int = budget
	var head: int = 0
	while head < order.size() and left > 0:
		var n: int = order[head]
		head += 1
		var use: int = uses[n]
		if use > left:
			continue
		_nodes[n].powered = true
		left -= use
		used += use
		# Everything within this node's reach, read straight from the owner grid.
		var r: int = _reach[n]
		var x0: int = maxi(0, _x0[n] - r)
		var x1: int = mini(_size - 1, _x1[n] + r)
		var y1: int = mini(_size - 1, _y1[n] + r)
		for y: int in range(maxi(0, _y0[n] - r), y1 + 1):
			var row: int = y * _size
			for x: int in range(x0, x1 + 1):
				var m: int = _owner[row + x]
				if m >= 0 and seen[m] == 0:
					seen[m] = 1
					order.append(m)
		if _extra.has(n):
			for m: int in _extra[n]:
				if seen[m] == 0:
					seen[m] = 1
					order.append(m)


## Nodes within this node's own reach (footprint grown by the reach), once each.
func _scan(i: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	var b: Building = _nodes[i]
	var r: int = _reach[i]
	var x0: int = maxi(0, b.cell.x - r)
	var x1: int = mini(_size - 1, b.cell.x + b.footprint.x - 1 + r)
	for y: int in range(maxi(0, b.cell.y - r), mini(_size - 1, b.cell.y + b.footprint.y - 1 + r) + 1):
		var row: int = y * _size
		for x: int in range(x0, x1 + 1):
			var j: int = _owner[row + x]
			if j >= 0 and j != i and not found.has(j):
				found.append(j)
	return found


func _add_extra(from: int, to: int) -> void:
	if not _extra.has(from):
		_extra[from] = PackedInt32Array()
	var list: PackedInt32Array = _extra[from]
	list.append(to)
	_extra[from] = list


func _find(i: int) -> int:
	while _parent[i] != i:
		_parent[i] = _parent[_parent[i]]  # Path halving keeps the trees flat.
		i = _parent[i]
	return i


func _union(a: int, b: int) -> void:
	var ra: int = _find(a)
	var rb: int = _find(b)
	if ra != rb:
		_parent[maxi(ra, rb)] = mini(ra, rb)
