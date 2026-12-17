class_name Building
extends Node3D
## One placed road or building on the grid.
## For homes, `occupants` is the number of residents.
## For factories and offices, `occupants` is the number of filled jobs.

## Rough heights in metres, used by the ghost preview.
const LEVEL_HEIGHT: float = 3.0
const ROAD_HEIGHT: float = 0.12
const PARK_HEIGHT: float = 0.15

var type: BuildingType
## The anchor: the covered cell with the smallest x and y.
var cell: Vector2i
## Quarter turns clockwise seen from above, 0-3. Only big buildings use it.
var rotation_steps: int = 0
## Cells covered along x and z, after turning.
var footprint: Vector2i = Vector2i.ONE
## Indices of the cells just outside the footprint's edges (not diagonal).
## -1 = off the map. 4 entries for a 1 x 1 building, 8 for a 2 x 2. Filled by CityGrid.
var around := PackedInt32Array()
var level: int = 1
var occupants: int = 0
## Homes only: how many residents finished school, and how many of those also
## finished university. Always graduates <= educated <= occupants.
var educated: int = 0
var graduates: int = 0
## Homes only: how happy the residents are, 0 to 100 (see HappinessSystem).
var happiness: float = 50.0
## Homes only: true if a road on the way to work was jammed last month.
var commute_jammed: bool = false
## False when no power reaches it (see PowerGrid). Roads and parks are always true.
var powered: bool = true
## Water and sewage (see WaterSystem). Only buildings that use water change them.
var has_water: bool = true
var has_sewage: bool = true
## True when its water comes from a pump in polluted water.
var dirty_water: bool = false
## True when the building touches a road on one of its 4 sides.
var connected: bool = true:
	set = _set_connected

## The building is drawn by the CityRenderer, not by its own mesh nodes.
var renderer: CityRenderer
## The shapes this building is made of (see BuildingModels).
var parts: Array[Dictionary] = []
## Where each part lives in the renderer. Managed by the renderer.
var render_slots: Array[int] = []
## Turn around the vertical axis so the front faces the road.
var facing_angle: float = 0.0
## Roads only: which sides have a road next to them (1 = north, 2 = east,
## 4 = south, 8 = west). Picks the straight, corner, T or crossing piece.
var road_mask: int = 0
## Roads only: -1 = flat. 0-3 = a ramp rising one step towards north, east,
## south or west (the road on that side is one step higher).
var ramp_dir: int = -1
var _shown_ramp: int = -1
## Roads only: -1 = two way, 0-3 = one way towards north, east, south or west.
var one_way: int = -1
## Roads only: shows traffic light poles.
var shows_lights: bool = false
## Roads only: part of a roundabout.
var on_ring: bool = false
## Roads only: built over water, standing on pillars.
var is_bridge: bool = false
var _shown_code: int = -1
## Used for the "pop" when placed. 1 = normal size.
var pop_scale: float = 1.0:
	set(value):
		pop_scale = value
		_refresh()
## Used for the bounce when levelling up. 1 = normal height.
var height_scale: float = 1.0:
	set(value):
		height_scale = value
		_refresh()

## If its alpha is above 0, the main colour is replaced (used by the traffic view).
var tint_override: Color = Color(0, 0, 0, 0):
	set(value):
		tint_override = value
		_refresh()

var _level_tween: Tween


func setup(building_type: BuildingType, grid_cell: Vector2i, city_renderer: CityRenderer, facing: float) -> void:
	type = building_type
	cell = grid_cell
	renderer = city_renderer
	facing_angle = facing
	parts = BuildingModels.parts_for(type, level, _seed(), _shape_code())


## Call after the building has its position. play_pop = false skips the animation (loading a save).
func show_in_world(play_pop: bool = true) -> void:
	renderer.add_building(self)
	if play_pop:
		# "Pop" in: grow from 80% to 100% size with a little overshoot.
		pop_scale = 0.8
		var tween: Tween = create_tween()
		tween.tween_property(self, "pop_scale", 1.0, 0.12) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Every cell this building covers.
func cells() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for dy: int in footprint.y:
		for dx: int in footprint.x:
			result.append(cell + Vector2i(dx, dy))
	return result


func is_multi_cell() -> bool:
	return footprint != Vector2i.ONE


func hide_from_world() -> void:
	if renderer != null:
		renderer.remove_building(self)


func is_road() -> bool:
	return type.kind == BuildingType.Kind.ROAD


func is_home() -> bool:
	return type.kind == BuildingType.Kind.HOME


func is_park() -> bool:
	return type.kind == BuildingType.Kind.PARK


## Schools, universities and government buildings: they serve the people around them.
func is_service() -> bool:
	return type.kind in [BuildingType.Kind.SCHOOL, BuildingType.Kind.UNIVERSITY,
		BuildingType.Kind.CITY_HALL, BuildingType.Kind.POLICE, BuildingType.Kind.FIRE]


## Makes sure educated and graduates never exceed the number of residents.
func clamp_education() -> void:
	educated = clampi(educated, 0, occupants)
	graduates = clampi(graduates, 0, educated)


func is_workplace() -> bool:
	return type.kind == BuildingType.Kind.FACTORY or type.kind == BuildingType.Kind.OFFICE


func capacity() -> int:
	return type.get_capacity(level)


func free_space() -> int:
	return maxi(0, capacity() - occupants)


## Height of the current model in metres.
func target_height() -> float:
	return BuildingModels.model_height(parts) * (renderer.cell_size / 4.0 if renderer != null else 1.0)


## Go to a new level: swap to the bigger model, then let it grow from the old
## height to the new one with a small bounce.
func set_level(new_level: int, animate: bool = true) -> void:
	var old_height: float = BuildingModels.model_height(parts)
	level = clampi(new_level, 1, type.max_level())
	var new_parts: Array[Dictionary] = BuildingModels.parts_for(type, level, _seed(), _shape_code())
	var shown: bool = not render_slots.is_empty()
	if shown:
		renderer.remove_building(self)
	parts = new_parts
	if shown:
		renderer.add_building(self)
	if _level_tween != null and _level_tween.is_valid():
		_level_tween.kill()
	var new_height: float = BuildingModels.model_height(parts)
	if not animate or new_height <= 0.0:
		height_scale = 1.0
		return
	height_scale = old_height / new_height
	_level_tween = create_tween()
	_level_tween.tween_property(self, "height_scale", 1.0, 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Roads: pick the piece again after a neighbouring road was added or removed.
func set_road_mask(mask: int) -> void:
	set_road_shape(mask, ramp_dir)


## Roads: which sides link (mask) and whether it is a ramp (ramp_dir, -1 = flat).
func set_road_shape(mask: int, ramp: int) -> void:
	road_mask = mask
	ramp_dir = ramp
	_shown_ramp = ramp
	_rebuild_road_model()


## Roads: arrows for one way, light poles and the roundabout look.
func set_traffic_look(direction: int, lights: bool, ring: bool) -> void:
	one_way = direction
	shows_lights = lights
	on_ring = ring
	_rebuild_road_model()


func _rebuild_road_model() -> void:
	var code: int = _shape_code()
	if code == _shown_code:
		return
	_shown_code = code
	var shown: bool = not render_slots.is_empty()
	if shown:
		renderer.remove_building(self)
	parts = BuildingModels.parts_for(type, level, _seed(), _shape_code())
	if shown:
		renderer.add_building(self)


## The model code for roads: mask in bits 0-3, ramp side + 1 in bits 4-6,
## one way direction + 1 in bits 7-9, lights bit 10, bridge bit 11, ring bit 12.
func _shape_code() -> int:
	return road_mask | ((ramp_dir + 1) << 4) | ((one_way + 1) << 7) | (int(shows_lights) << 10) \
		| (int(is_bridge) << 11) | (int(on_ring) << 12)


func _refresh() -> void:
	if renderer != null and not render_slots.is_empty():
		renderer.update_building(self)


## A number that is always the same for this cell, for small random differences.
func _seed() -> int:
	return cell.x * 7919 + cell.y * 104729


func _set_connected(value: bool) -> void:
	connected = value
	_refresh()
