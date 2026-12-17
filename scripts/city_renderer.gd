class_name CityRenderer
extends Node3D
## Draws every road and building with just 4 MultiMeshes, one per basic shape
## (box, roof, cylinder, sphere). A MultiMesh draws many copies of one mesh in a
## single draw call, which keeps big cities fast. Each copy ("instance") has its
## own transform (position, rotation, size) and colour.
##
## Buildings call add_building / update_building / remove_building. When a
## building is removed, the last instance is moved into its slot so the list
## never has holes.

const START_CAPACITY: int = 1024

## The models are designed for 4 m cells; they are scaled to the real cell size.
@export var cell_size: float = 4.0

var _multimeshes: Array[MultiMesh] = []
## For each shape, for each instance: [Building, part index].
var _owners: Array[Array] = []


func _ready() -> void:
	for shape: int in BuildingModels.Shape.size():
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_colors = true
		multimesh.mesh = _make_mesh(shape)
		multimesh.instance_count = START_CAPACITY
		multimesh.visible_instance_count = 0
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.name = BuildingModels.Shape.keys()[shape]
		add_child(instance)
		_multimeshes.append(multimesh)
		_owners.append([])


func add_building(building: Building) -> void:
	building.render_slots.clear()
	for i: int in building.parts.size():
		var shape: int = building.parts[i].shape
		building.render_slots.append(_allocate(shape, building, i))
	update_building(building)


## Writes the building's current position, turn, scale and colours to its instances.
func update_building(building: Building) -> void:
	if building.render_slots.size() != building.parts.size():
		return
	var model_scale: float = cell_size / 4.0
	var base_basis := Basis(Vector3.UP, building.facing_angle).scaled(
		Vector3(building.pop_scale, building.pop_scale * building.height_scale, building.pop_scale) * model_scale)
	var base := Transform3D(base_basis, building.position)
	var tint: Color = building.type.color if building.connected or not building.type.needs_road \
		else building.type.color.lerp(Color(0.25, 0.25, 0.25), 0.65)
	if building.tint_override.a > 0.0:
		tint = building.tint_override
	for i: int in building.parts.size():
		var part: Dictionary = building.parts[i]
		var shape: int = part.shape
		var local := Transform3D(Basis.from_scale(part.size), part.offset)
		var multimesh: MultiMesh = _multimeshes[shape]
		multimesh.set_instance_transform(building.render_slots[i], base * local)
		multimesh.set_instance_color(building.render_slots[i], tint if part.tint else part.color)


func remove_building(building: Building) -> void:
	# Free the highest slots first so moving instances never touches this building's own slots.
	var order: Array[int] = []
	for i: int in building.render_slots.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return building.render_slots[a] > building.render_slots[b])
	for i: int in order:
		_free(building.parts[i].shape, building.render_slots[i])
	building.render_slots.clear()


func instance_count() -> int:
	var total: int = 0
	for multimesh: MultiMesh in _multimeshes:
		total += multimesh.visible_instance_count
	return total


func _allocate(shape: int, building: Building, part_index: int) -> int:
	var multimesh: MultiMesh = _multimeshes[shape]
	var slot: int = multimesh.visible_instance_count
	if slot >= multimesh.instance_count:
		_grow(multimesh)
	multimesh.visible_instance_count = slot + 1
	_owners[shape].append([building, part_index])
	return slot


func _free(shape: int, slot: int) -> void:
	var multimesh: MultiMesh = _multimeshes[shape]
	var owners: Array = _owners[shape]
	var last: int = multimesh.visible_instance_count - 1
	if slot != last:
		# Move the last instance into the empty slot and tell its building.
		multimesh.set_instance_transform(slot, multimesh.get_instance_transform(last))
		multimesh.set_instance_color(slot, multimesh.get_instance_color(last))
		var moved: Array = owners[last]
		var moved_building: Building = moved[0]
		moved_building.render_slots[moved[1]] = slot
		owners[slot] = moved
	owners.pop_back()
	multimesh.visible_instance_count = last


## Doubles the room in a MultiMesh. Changing instance_count clears the data,
## so the old data is copied back in afterwards.
func _grow(multimesh: MultiMesh) -> void:
	var used: int = multimesh.visible_instance_count
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for i: int in used:
		transforms.append(multimesh.get_instance_transform(i))
		colors.append(multimesh.get_instance_color(i))
	multimesh.instance_count = multimesh.instance_count * 2
	for i: int in used:
		multimesh.set_instance_transform(i, transforms[i])
		multimesh.set_instance_color(i, colors[i])
	multimesh.visible_instance_count = used


func _make_mesh(shape: int) -> Mesh:
	var mesh: PrimitiveMesh
	match shape:
		BuildingModels.Shape.BOX:
			var box := BoxMesh.new()
			box.size = Vector3.ONE
			mesh = box
		BuildingModels.Shape.ROOF:
			var prism := PrismMesh.new()
			prism.size = Vector3.ONE
			mesh = prism
		BuildingModels.Shape.CYLINDER:
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.5
			cylinder.bottom_radius = 0.5
			cylinder.height = 1.0
			cylinder.radial_segments = 10
			cylinder.rings = 1
			mesh = cylinder
		_:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 1.0
			sphere.radial_segments = 12
			sphere.rings = 6
			mesh = sphere
	# Each instance's colour is used as the surface colour.
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	# Colours are picked in sRGB (like in the colour picker), so convert them.
	material.vertex_color_is_srgb = true
	material.roughness = 0.85
	mesh.material = material
	return mesh
