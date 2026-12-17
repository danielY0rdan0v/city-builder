class_name Traffic
extends Node3D
## Little cars that drive from homes to work along the roads, and the traffic
## view (press T) that colours roads green, yellow or red by how busy they are.
## Cars are only for show: the simulation works out traffic on its own each month.
## Cars are drawn with one MultiMesh, so hundreds of them cost a single draw call.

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

const CAR_COLORS: Array[Color] = [
	Color(0.85, 0.2, 0.2), Color(0.95, 0.95, 0.95), Color(0.2, 0.35, 0.8),
	Color(0.15, 0.15, 0.17), Color(0.95, 0.75, 0.2), Color(0.3, 0.65, 0.35)]
const FREE := Color(0.1, 0.35, 0.85)
const BUSY := Color(0.95, 0.8, 0.2)
const JAMMED := Color(0.9, 0.2, 0.15)

var shown: bool = false

var _multimesh: MultiMesh
## Each car: its route (grid indexes, home end first) and how far along it is (in cells).
var _routes: Array[PackedInt32Array] = []
var _progress := PackedFloat32Array()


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
	simulation.traffic_changed.connect(_on_traffic_changed)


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


func _on_traffic_changed() -> void:
	var wanted: int = mini(max_cars, simulation.population / people_per_car)
	while _routes.size() < wanted:
		var route: PackedInt32Array = _random_route()
		if route.size() < 2:
			break
		_routes.append(route)
		_progress.append(randf() * (route.size() - 1))
	while _routes.size() > wanted:
		_routes.pop_back()
		_progress.resize(_routes.size())
	if shown:
		_paint_roads()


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
		for offset: Vector2i in CityGrid.NEIGHBORS:
			var cell: Vector2i = home.cell + offset
			if grid.is_in_bounds(cell) and simulation.traffic_dist[grid.cell_index(cell)] >= 0:
				start = grid.cell_index(cell)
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


func _process(delta: float) -> void:
	var count: int = _routes.size()
	_multimesh.visible_instance_count = count
	if count == 0:
		return
	var running: bool = simulation.state == Simulation.State.PLAYING
	var speed_up: float = float(simulation.speed) if running else 0.0
	for i: int in count:
		var route: PackedInt32Array = _routes[i]
		var step: int = clampi(int(_progress[i]), 0, route.size() - 2)
		if grid.road_capacity[route[step]] == 0 or grid.road_capacity[route[step + 1]] == 0:
			_replace_route(i)  # The road under this car was bulldozed.
			continue
		var congestion: float = simulation.congestion_at(route[step])
		var slow_down: float = 1.0 / maxf(1.0, congestion * 1.5)
		_progress[i] += delta * speed_up * car_speed * slow_down / grid.cell_size
		if _progress[i] >= route.size() - 1:
			_replace_route(i)
			continue
		_place_car(i, route, _progress[i])


func _replace_route(i: int) -> void:
	var route: PackedInt32Array = _random_route()
	if route.size() < 2:
		_multimesh.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		return
	_routes[i] = route
	_progress[i] = 0.0


func _place_car(i: int, route: PackedInt32Array, progress: float) -> void:
	var step: int = int(progress)
	var t: float = progress - step
	var from: Vector3 = grid.cell_to_world(grid.index_to_cell(route[step]))
	var to: Vector3 = grid.cell_to_world(grid.index_to_cell(route[step + 1]))
	var direction: Vector3 = (to - from).normalized()
	var right: Vector3 = direction.cross(Vector3.UP)
	var position_now: Vector3 = from.lerp(to, t) + right * lane_offset + Vector3(0.0, 0.57 if KenneyModels.enabled else 0.47, 0.0)
	var basis := Basis.looking_at(direction, Vector3.UP)
	_multimesh.set_instance_transform(i, Transform3D(basis, position_now))
	_multimesh.set_instance_color(i, CAR_COLORS[(route[0] + i) % CAR_COLORS.size()])
