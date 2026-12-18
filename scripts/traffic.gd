class_name Traffic
extends Node3D
## Little cars that drive from homes to work along the roads, and the traffic
## view (press T) that colours roads green, yellow or red by how busy they are.
## Cars are only for show: the simulation works out traffic on its own each month.
## Cars are drawn with one MultiMesh, so hundreds of them cost a single draw call.
##
## Each car keeps a gap to the car in front in its lane, speeds up and brakes
## smoothly, stops at red lights, gives way to the right at crossroads without
## lights, and gives way to cars already on a roundabout.

## Sent when the player turns the traffic view on or off.
signal toggled(shown: bool)

@export var simulation: Simulation
@export var grid: CityGrid
## At most this many cars on the map.
@export var max_cars: int = 300
## One car for this many people.
@export var people_per_car: int = 8
## Car speed on an empty road, in metres per second.
@export var car_speed: float = 9.0
## Cars keep to the right side of the road by this many metres.
@export var lane_offset: float = 0.9

@export_group("Driving")
## Least distance from one car's centre to the next in a lane, in metres.
@export var min_gap: float = 6.0
## Speeding up, in metres per second per second.
@export var acceleration: float = 3.0
## Braking, in metres per second per second.
@export var braking: float = 6.0
## Seconds of green for each direction at traffic lights.
@export var green_seconds: float = 15.0
## The last seconds of green show amber: cars that have not reached the line stop.
@export var amber_seconds: float = 2.0
## A car waiting this long at a crossroads without lights goes anyway (no deadlocks).
@export var give_up_wait: float = 3.0
## Only half the road space is filled with cars, so traffic keeps moving.
@export_range(0.1, 1.0, 0.05) var fill_share: float = 0.5

const CAR_COLORS: Array[Color] = [
	Color(0.85, 0.2, 0.2), Color(0.95, 0.95, 0.95), Color(0.2, 0.35, 0.8),
	Color(0.15, 0.15, 0.17), Color(0.95, 0.75, 0.2), Color(0.3, 0.65, 0.35)]
const FREE := Color(0.1, 0.35, 0.85)
const BUSY := Color(0.95, 0.8, 0.2)
const JAMMED := Color(0.9, 0.2, 0.15)
const LAMP_RED := Color(1.0, 0.15, 0.1)
const LAMP_AMBER := Color(1.0, 0.7, 0.1)
const LAMP_GREEN := Color(0.15, 1.0, 0.3)
## Where a car stops before a crossroads, as a share of the way between two cell centres.
const STOP_AT: float = 0.22
## How many cells ahead a car looks for the car in front (gap + braking distance).
const LOOK_AHEAD: int = 4

var shown: bool = false
## Game seconds since start, for the traffic light phases. Stops while paused.
var clock: float = 0.0

var _multimesh: MultiMesh
var _lamps: MultiMesh
## Each car: its route (grid indexes, home end first), which step of it it is on,
## how far between route[step] and route[step + 1] it is (0-1), its speed in m/s,
## how long it has been stopped, and whether it may cross the next crossroads.
var _routes: Array[PackedInt32Array] = []
var _step := PackedInt32Array()
var _t := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _wait := PackedFloat32Array()
var _passed := PackedByteArray()
var _paint := PackedInt32Array()
var _wanted: int = 0
## Cars that stood at a crossroads last frame: key = cell * 4 + heading.
var _waiting: Dictionary[int, bool] = {}
var _lamp_cells: Array[Vector2i] = []
var _lamps_dirty: bool = true
var _shown_phase: int = -1


func _ready() -> void:
	var body := BoxMesh.new()
	body.size = Vector3(1.0, 0.7, 1.9)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.4
	body.material = material
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.use_colors = true
	_multimesh.mesh = body
	_multimesh.instance_count = max_cars
	_multimesh.visible_instance_count = 0
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)

	# The lit lamps on traffic light poles: one small glowing ball per corner.
	var lamp := SphereMesh.new()
	lamp.radius = 0.2
	lamp.height = 0.4
	lamp.radial_segments = 8
	lamp.rings = 4
	var lamp_material := StandardMaterial3D.new()
	lamp_material.vertex_color_use_as_albedo = true
	lamp_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lamp.material = lamp_material
	_lamps = MultiMesh.new()
	_lamps.transform_format = MultiMesh.TRANSFORM_3D
	_lamps.use_colors = true
	_lamps.mesh = lamp
	var lamp_instance := MultiMeshInstance3D.new()
	lamp_instance.multimesh = _lamps
	lamp_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lamp_instance)

	simulation.traffic_changed.connect(_on_traffic_changed)
	grid.road_rules_changed.connect(_on_road_rules_changed)
	grid.building_placed.connect(func(_b: Building) -> void: _lamps_dirty = true)
	grid.building_removed.connect(func(_b: Building) -> void: _lamps_dirty = true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_traffic"):
		toggle()


func toggle() -> void:
	shown = not shown
	toggled.emit(shown)
	_paint_roads()


static func congestion_color(congestion: float) -> Color:
	if congestion < 0.6:
		return FREE
	if congestion <= 1.0:
		return BUSY
	return JAMMED


func car_count() -> int:
	return _routes.size()


## How many cars fit on the roads: 2 lanes per cell, one car per min_gap
## metres, and only fill_share of that so traffic can still move.
func cars_that_fit() -> int:
	var cells: int = grid.count_of_kind(BuildingType.Kind.ROAD)
	return int(cells * 2.0 * grid.cell_size / min_gap * fill_share)


func _on_traffic_changed() -> void:
	_wanted = mini(mini(max_cars, simulation.population / people_per_car), cars_that_fit())
	while _routes.size() > _wanted:
		_remove_car(_routes.size() - 1)
	if shown:
		_paint_roads()


func _on_road_rules_changed() -> void:
	_lamps_dirty = true
	# Cars whose way ahead now breaks a one way rule leave the map.
	for i: int in range(_routes.size() - 1, -1, -1):
		if not _route_ok(i):
			_remove_car(i)


func _route_ok(i: int) -> bool:
	var route: PackedInt32Array = _routes[i]
	for s: int in range(_step[i], route.size() - 1):
		var d: int = _heading(route[s], route[s + 1])
		if d < 0 or not grid.can_move(route[s], d):
			return false
	return true


func _paint_roads() -> void:
	for road: Building in grid.buildings_of_kind(BuildingType.Kind.ROAD):
		if shown:
			road.tint_override = congestion_color(simulation.congestion_at(grid.cell_index(road.cell)))
		else:
			road.tint_override = Color(0, 0, 0, 0)


## A route from a random home's road to the nearest workplace, following the
## "next cell" the simulation found for every road.
func _random_route() -> PackedInt32Array:
	var route := PackedInt32Array()
	var homes: Array[Building] = grid.buildings_of_kind(BuildingType.Kind.HOME)
	if homes.is_empty() or simulation.traffic_dist.is_empty():
		return route
	for attempt: int in 8:
		var home: Building = homes[randi() % homes.size()]
		if home.occupants == 0:
			continue
		var start: int = -1
		for index: int in home.around:
			if index >= 0 and simulation.traffic_dist[index] >= 0:
				start = index
				break
		if start == -1:
			continue
		var index: int = start
		while index >= 0 and route.size() < 256:
			route.append(index)
			index = simulation.traffic_next[index]
		if route.size() >= 2:
			return route
		route.clear()
	return route


## 0 N, 1 E, 2 S, 3 W from cell index a to its neighbour b, or -1.
func _heading(a: int, b: int) -> int:
	var diff: int = b - a
	if diff == 1:
		return 1
	if diff == -1:
		return 3
	if diff == grid.grid_size:
		return 2
	if diff == -grid.grid_size:
		return 0
	return -1


## Lane of car i on a cell: one way roads use both lanes.
func _lane_of(i: int, a: int) -> int:
	return (i & 1) if grid.road_dir[a] > 0 else 0


func _lane_key(a: int, heading: int, lane: int) -> int:
	return a * 8 + heading * 2 + lane


# --- Adding and removing cars ------------------------------------------------

## Puts a new car on a random route, but only where its lane has room.
func _try_spawn() -> bool:
	var route: PackedInt32Array = _random_route()
	if route.size() < 2:
		return false
	var step: int = randi() % (route.size() - 1)
	# Where the new car would stand; it needs min_gap of room from every car.
	var start: Vector3 = grid.surface_at(grid.index_to_cell(route[step]))
	for j: int in _routes.size():
		var other: Vector3 = _car_transform(j).origin
		# A metre extra: the spot is the road's middle, cars drive in their lane.
		if Vector2(other.x - start.x, other.z - start.z).length() < min_gap + 1.0:
			return false
	_routes.append(route)
	_step.append(step)
	_t.append(0.0)
	_speed.append(0.0)
	_wait.append(0.0)
	_passed.append(0)
	_paint.append(randi() % CAR_COLORS.size())
	return true


## Removes car i by moving the last car into its place.
func _remove_car(i: int) -> void:
	var last: int = _routes.size() - 1
	if i != last:
		_routes[i] = _routes[last]
		_step[i] = _step[last]
		_t[i] = _t[last]
		_speed[i] = _speed[last]
		_wait[i] = _wait[last]
		_passed[i] = _passed[last]
		_paint[i] = _paint[last]
	_routes.resize(last)
	_step.resize(last)
	_t.resize(last)
	_speed.resize(last)
	_wait.resize(last)
	_passed.resize(last)
	_paint.resize(last)


# --- Traffic lights ------------------------------------------------------------

## 0 = north-south green, 1 = east-west green.
func light_phase() -> int:
	return int(clock / green_seconds) % 2


## True while the lights at a crossroads let cars with this heading go.
## Amber counts as stop for cars that have not reached the line yet.
func light_green(heading: int) -> bool:
	var north_south: bool = heading % 2 == 0
	var into_phase: float = fmod(clock, green_seconds)
	if into_phase > green_seconds - amber_seconds:
		return false
	return (light_phase() == 0) == north_south


func _update_lamps() -> void:
	var into_phase: float = fmod(clock, green_seconds)
	var amber: bool = into_phase > green_seconds - amber_seconds
	var phase: int = light_phase() * 2 + (1 if amber else 0)
	if not _lamps_dirty and phase == _shown_phase:
		return
	if _lamps_dirty:
		_lamp_cells = grid.light_cells()
		_lamps.instance_count = _lamp_cells.size() * 4
		_lamps_dirty = false
	_shown_phase = phase
	var ns_green: bool = light_phase() == 0
	var corners: Array[Vector2] = [Vector2(-1.75, -1.75), Vector2(1.75, -1.75), Vector2(1.75, 1.75), Vector2(-1.75, 1.75)]
	for c: int in _lamp_cells.size():
		var base: Vector3 = grid.cell_to_world(_lamp_cells[c])
		for k: int in 4:
			# North-west and south-east lamps face north-south traffic.
			var serves_ns: bool = k % 2 == 0
			var color: Color = LAMP_RED
			if serves_ns == ns_green:
				color = LAMP_AMBER if amber else LAMP_GREEN
			var corner: Vector2 = corners[k] * (grid.cell_size / 4.0)
			_lamps.set_instance_transform(c * 4 + k, Transform3D(Basis(), base + Vector3(corner.x, 2.95, corner.y)))
			_lamps.set_instance_color(c * 4 + k, color)


# --- Driving -------------------------------------------------------------------

func _process(delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	var running: bool = simulation.state == Simulation.State.PLAYING
	var speed_up: float = float(simulation.speed) if running else 0.0
	var dt: float = minf(delta, 0.1) * speed_up
	clock += dt
	_update_lamps()
	if dt > 0.0:
		var tries: int = 2
		while _routes.size() < _wanted and tries > 0:
			tries -= 1
			if not _try_spawn():
				break
		drive(dt)
	var count: int = _routes.size()
	_multimesh.visible_instance_count = count
	for i: int in count:
		_place_car(i)
	PerfStats.add("cars", PerfStats.since(started))


## Moves every car on by dt game seconds. Public so tests can drive it.
func drive(dt: float) -> void:
	var count: int = _routes.size()
	if count == 0:
		return
	var cs: float = grid.cell_size
	# Bulldozed roads first: cars on them leave.
	for i: int in range(count - 1, -1, -1):
		var route: PackedInt32Array = _routes[i]
		if grid.road_capacity[route[_step[i]]] == 0 or grid.road_capacity[route[_step[i] + 1]] == 0:
			_remove_car(i)
	count = _routes.size()

	# Group the cars by lane, front car first, and note which cell each car is in.
	var lanes: Dictionary[int, Array] = {}
	var lane_key := PackedInt32Array()
	lane_key.resize(count)
	var occupied: Dictionary[int, int] = {}
	for i: int in count:
		var route: PackedInt32Array = _routes[i]
		var a: int = route[_step[i]]
		var b: int = route[_step[i] + 1]
		var key: int = _lane_key(a, _heading(a, b), _lane_of(i, a))
		lane_key[i] = key
		if not lanes.has(key):
			lanes[key] = []
		lanes[key].append(i)
		var inside: int = a if _t[i] < 0.5 else b
		occupied[inside] = occupied.get(inside, 0) + 1
	# Where every car was at the start of the frame: cars ahead are judged by it.
	var t0: PackedFloat32Array = _t.duplicate()
	for key: int in lanes:
		var members: Array = lanes[key]
		if members.size() > 1:
			members.sort_custom(func(x: int, y: int) -> bool: return t0[x] > t0[y])

	var waiting_now: Dictionary[int, bool] = {}
	var finished: Array[int] = []
	for i: int in count:
		var route: PackedInt32Array = _routes[i]
		var step: int = _step[i]
		var a: int = route[step]
		var b: int = route[step + 1]
		var heading: int = _heading(a, b)
		var t: float = _t[i]
		# Room to the car in front: in this lane, or the last car in the next one.
		var room: float = INF
		var members: Array = lanes[lane_key[i]]
		var place: int = members.find(i)
		if place > 0:
			room = (t0[members[place - 1]] - t) * cs - min_gap
		else:
			# Look a few cells ahead along the route for the last car of each lane.
			var along: float = 1.0 - t
			for k: int in range(step + 1, mini(step + LOOK_AHEAD + 1, route.size() - 1)):
				var next_key: int = _lane_key(route[k], _heading(route[k], route[k + 1]), _lane_of(i, route[k]))
				if lanes.has(next_key):
					var ahead: Array = lanes[next_key]
					var last: int = ahead[ahead.size() - 1]
					if last != i:
						room = (along + t0[last]) * cs - min_gap
						break
				along += 1.0
		# The stop line before a crossroads, a roundabout or red lights.
		if _passed[i] == 0 and step + 2 < route.size():
			if t >= STOP_AT:
				_passed[i] = 1
			elif _may_enter(i, a, b, heading, occupied):
				_passed[i] = 1
			else:
				room = minf(room, (STOP_AT - t) * cs)
				if room < 0.5:
					waiting_now[b * 4 + heading] = true
		room = maxf(room, 0.0)
		var congestion: float = simulation.congestion_at(a)
		var top_speed: float = car_speed / maxf(1.0, congestion * 1.5)
		var target: float = minf(top_speed, sqrt(2.0 * braking * room))
		var speed: float = _speed[i]
		if speed < target:
			speed = minf(target, speed + acceleration * dt)
		else:
			speed = maxf(target, speed - braking * dt)
		var move: float = minf(speed * dt, room)
		if dt > 0.0 and move < speed * dt:
			speed = move / dt
		_speed[i] = speed
		_wait[i] = _wait[i] + dt if speed < 0.3 else 0.0
		t += move / cs
		while t >= 1.0:
			t -= 1.0
			step += 1
			_passed[i] = 0
			if step >= route.size() - 1:
				break
		_step[i] = step
		_t[i] = t
		if step >= route.size() - 1:
			finished.append(i)
	_waiting = waiting_now
	# Cars at the end of their trip leave; new ones come in through _try_spawn.
	for k: int in range(finished.size() - 1, -1, -1):
		_remove_car(finished[k])


## May the car cross the stop line into cell b (heading `heading`) now?
func _may_enter(i: int, a: int, b: int, heading: int, occupied: Dictionary[int, int]) -> bool:
	if grid.is_ring(b):
		if grid.is_ring(a):
			return true  # Cars on the roundabout go first.
		var before: int = grid.ring_before(b)
		return occupied.get(b, 0) == 0 and (before < 0 or occupied.get(before, 0) == 0)
	if not grid.is_junction(b):
		return true
	if grid.road_control[b] == CityGrid.CONTROL_LIGHTS:
		return light_green(heading)
	# No lights: wait for an empty crossroads and give way to the car on the right.
	if _wait[i] > give_up_wait:
		return true
	if occupied.get(b, 0) > 0:
		return false
	return not _waiting.has(b * 4 + (heading + 3) % 4)


func _place_car(i: int) -> void:
	_multimesh.set_instance_transform(i, _car_transform(i))
	_multimesh.set_instance_color(i, CAR_COLORS[_paint[i]])


func _car_transform(i: int) -> Transform3D:
	var route: PackedInt32Array = _routes[i]
	var step: int = _step[i]
	var a: int = route[step]
	var b: int = route[step + 1]
	var from: Vector3 = grid.surface_at(grid.index_to_cell(a))
	var to: Vector3 = grid.surface_at(grid.index_to_cell(b))
	var direction: Vector3 = (to - from).normalized()
	var right: Vector3 = direction.cross(Vector3.UP)
	# One way roads use both lanes; slide between lanes over the way.
	var side_a: float = lane_offset * (1.0 if _lane_of(i, a) == 0 else -1.0)
	var side_b: float = lane_offset * (1.0 if _lane_of(i, b) == 0 else -1.0)
	var side: float = lerpf(side_a, side_b, _t[i])
	var position_now: Vector3 = from.lerp(to, _t[i]) + right * side \
		+ Vector3(0.0, 0.57 if KenneyModels.enabled else 0.47, 0.0)
	return Transform3D(Basis.looking_at(direction, Vector3.UP), position_now)


# --- For tests -----------------------------------------------------------------

## Smallest distance in metres between the centres of two cars that drive the
## same way in the same lane (INF with fewer than 2 such cars). Cars inside a
## crossroads, or on both sides of one, are left out: a car that turned in from
## another road may pass closer to a car waiting at the line.
var gap_pair := Vector2i(-1, -1)


func smallest_gap() -> float:
	var best: float = INF
	var spots: Array[Vector3] = []
	var headings := PackedInt32Array()
	for i: int in _routes.size():
		spots.append(_car_transform(i).origin)
		var route: PackedInt32Array = _routes[i]
		var inside: int = route[_step[i]] if _t[i] < 0.5 else route[_step[i] + 1]
		headings.append(-1 if grid.is_junction(inside) or grid.is_ring(inside) else _heading(route[_step[i]], route[_step[i] + 1]))
	for i: int in spots.size():
		for j: int in range(i + 1, spots.size()):
			if headings[i] != headings[j] or headings[i] < 0:
				continue
			# Either side of a crossroads: one may have turned in from another road.
			var ri: PackedInt32Array = _routes[i]
			var rj: PackedInt32Array = _routes[j]
			var ai: int = ri[_step[i]]
			var aj: int = rj[_step[j]]
			if (ri[_step[i] + 1] == aj and grid.is_junction(aj)) or (rj[_step[j] + 1] == ai and grid.is_junction(ai)):
				continue
			var diff: Vector3 = spots[j] - spots[i]
			var across: float = absf(diff.z) if headings[i] % 2 == 1 else absf(diff.x)
			if across < 0.5 and Vector2(diff.x, diff.z).length() < best:
				best = Vector2(diff.x, diff.z).length()
				gap_pair = Vector2i(i, j)
	return best


## Where each car is: [cell it drives from, cell it drives to, t, speed].
func car_states() -> Array[Array]:
	var result: Array[Array] = []
	for i: int in _routes.size():
		result.append([_routes[i][_step[i]], _routes[i][_step[i] + 1], _t[i], _speed[i]])
	return result
