class_name Building
extends Node3D
## One placed road or building on the grid.
## For homes, `occupants` is the number of residents.
## For factories and offices, `occupants` is the number of filled jobs.

## Height of one building level in metres.
const LEVEL_HEIGHT: float = 3.0
const ROAD_HEIGHT: float = 0.12
const PARK_HEIGHT: float = 0.15
## Buildings fill this share of their cell so you can see the gaps between them.
const BUILDING_FOOTPRINT: float = 0.78

# One box mesh shared by every building. Each building only changes its scale.
static var _box_mesh: BoxMesh
static var _tree_crown: SphereMesh
static var _tree_trunk: CylinderMesh

var type: BuildingType
var cell: Vector2i
var level: int = 1
var occupants: int = 0
## Homes only: how many residents finished school, and how many of those also
## finished university. Always graduates <= educated <= occupants.
var educated: int = 0
var graduates: int = 0
## True when the building touches a road on one of its 4 sides.
var connected: bool = true:
	set = _set_connected

var _mesh: MeshInstance3D
var _width: float = 1.0
var _visual_height: float = 0.0
var _level_tween: Tween


func setup(building_type: BuildingType, grid_cell: Vector2i, cell_size: float) -> void:
	type = building_type
	cell = grid_cell
	if _box_mesh == null:
		_box_mesh = BoxMesh.new()
		_box_mesh.size = Vector3.ONE
	_mesh = MeshInstance3D.new()
	_mesh.mesh = _box_mesh
	_mesh.material_override = type.get_material()
	add_child(_mesh)
	_width = cell_size if (is_road() or is_park()) else cell_size * BUILDING_FOOTPRINT
	_set_visual_height(target_height())
	if is_park():
		_add_trees(cell_size)


func _ready() -> void:
	# "Pop" in: grow from 80% to 100% size with a little overshoot.
	scale = Vector3.ONE * 0.8
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector3.ONE, 0.12) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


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


func target_height() -> float:
	if is_road():
		return ROAD_HEIGHT
	if is_park():
		return PARK_HEIGHT
	if is_service():
		return LEVEL_HEIGHT * type.height_levels
	return LEVEL_HEIGHT * level


## Go to a new level and grow to the new height with a small bounce.
func set_level(new_level: int) -> void:
	level = clampi(new_level, 1, type.max_level())
	if _level_tween != null and _level_tween.is_valid():
		_level_tween.kill()
	_level_tween = create_tween()
	_level_tween.tween_method(_set_visual_height, _visual_height, target_height(), 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _set_visual_height(height: float) -> void:
	_visual_height = height
	_mesh.scale = Vector3(_width, height, _width)
	_mesh.position.y = height * 0.5


## A few simple trees (a cylinder trunk and a sphere crown) on top of a park.
func _add_trees(cell_size: float) -> void:
	if _tree_crown == null:
		_tree_crown = SphereMesh.new()
		_tree_crown.radius = 0.75
		_tree_crown.height = 1.6
		_tree_crown.radial_segments = 10
		_tree_crown.rings = 6
		var leaves := StandardMaterial3D.new()
		leaves.albedo_color = Color(0.16, 0.45, 0.18)
		leaves.roughness = 0.9
		_tree_crown.material = leaves
		_tree_trunk = CylinderMesh.new()
		_tree_trunk.top_radius = 0.12
		_tree_trunk.bottom_radius = 0.15
		_tree_trunk.height = 1.0
		_tree_trunk.radial_segments = 6
		var bark := StandardMaterial3D.new()
		bark.albedo_color = Color(0.4, 0.28, 0.18)
		_tree_trunk.material = bark
	# The same 3 spots in every park, scaled to the cell size, with a random turn.
	var spots: Array[Vector3] = [Vector3(-0.22, 0, -0.2), Vector3(0.24, 0, -0.05), Vector3(-0.05, 0, 0.25)]
	var turn: float = randf() * TAU
	for spot: Vector3 in spots:
		var offset: Vector3 = spot.rotated(Vector3.UP, turn) * cell_size
		var tree_scale: float = randf_range(0.8, 1.2)
		var trunk := MeshInstance3D.new()
		trunk.mesh = _tree_trunk
		trunk.position = offset + Vector3(0, PARK_HEIGHT + 0.5 * tree_scale, 0)
		trunk.scale = Vector3.ONE * tree_scale
		add_child(trunk)
		var crown := MeshInstance3D.new()
		crown.mesh = _tree_crown
		crown.position = offset + Vector3(0, PARK_HEIGHT + 1.5 * tree_scale, 0)
		crown.scale = Vector3.ONE * tree_scale
		add_child(crown)


func _set_connected(value: bool) -> void:
	connected = value
	if _mesh != null and type.needs_road:
		_mesh.material_override = type.get_material(not connected)
