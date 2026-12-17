class_name TerrainView
extends Node3D
## Draws the WorldMap: one mesh for all the ground steps (tops and the walls
## between heights, coloured per cell), a flat water plane, and the forests as
## MultiMeshes of Kenney tree tiles. Rebuilt whenever the world changes.

@export var world: WorldMap
## The ground MeshInstance3D (it also carries the land value overlay material).
@export var ground: MeshInstance3D
## Height of the water surface in metres. Water cells are at 0, plains at 1 step.
@export_range(0.1, 1.0, 0.05) var water_height: float = 0.6
@export var water_color: Color = Color(0.2, 0.45, 0.75, 0.8)

const PLAINS := Color(0.36, 0.6, 0.3)
const HILL_2 := Color(0.5, 0.58, 0.3)
const HILL_3 := Color(0.56, 0.6, 0.34)
const ROCK := Color(0.52, 0.5, 0.48)
const SNOW := Color(0.92, 0.93, 0.95)
const SAND := Color(0.72, 0.66, 0.48)
## Walls are this much darker than the top they belong to.
const WALL_SHADE: float = 0.85
const TREE_FILES: Array[String] = ["grass-trees.glb", "grass-trees-tall.glb"]

var _water: MeshInstance3D
var _tree_multimeshes: Array[MultiMesh] = []
## Forest cell index -> [multimesh number, instance number], to hide cleared trees.
var _tree_slots: Dictionary[int, Vector2i] = {}


func _ready() -> void:
	_water = MeshInstance3D.new()
	_water.name = "Water"
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_water)
	world.world_changed.connect(rebuild)
	world.forest_cleared.connect(_on_forest_cleared)
	if not world.heights.is_empty():
		rebuild()


func rebuild() -> void:
	var started: int = Time.get_ticks_msec()
	ground.mesh = build_ground_mesh()
	ground.position = Vector3.ZERO
	_build_water()
	_build_trees()
	print("Terrain drawn in %d ms" % (Time.get_ticks_msec() - started))


## The colour of a cell's top.
func color_of(cell: Vector2i) -> Color:
	match world.terrain_at(cell):
		WorldMap.Terrain.OCEAN, WorldMap.Terrain.RIVER:
			return SAND
		WorldMap.Terrain.MOUNTAINS:
			var h: int = world.height_at(cell)
			return ROCK.lerp(SNOW, clampf((h - 5) / 3.0, 0.0, 1.0))
		WorldMap.Terrain.HILLS:
			return HILL_2 if world.height_at(cell) == 2 else HILL_3
	# Forest cells keep the plain colour: the tree tiles bring their own grass,
	# and clearing a forest then never needs the ground mesh rebuilt.
	return PLAINS


## One mesh for the whole world. Runs of cells in a row with the same height
## and colour share one top quad, which keeps the mesh small.
func build_ground_mesh() -> ArrayMesh:
	var size: int = world.world_size
	var cell: float = world_cell_size()
	var step: float = world.step_height
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for z: int in size:
		var x: int = 0
		while x < size:
			var h: int = world.height_at(Vector2i(x, z))
			var c: Color = color_of(Vector2i(x, z))
			var end: int = x + 1
			while end < size and world.height_at(Vector2i(end, z)) == h and color_of(Vector2i(end, z)) == c:
				end += 1
			var y: float = h * step
			_quad(verts, normals, colors,
				Vector3(x * cell, y, z * cell), Vector3(end * cell, y, z * cell),
				Vector3(end * cell, y, (z + 1) * cell), Vector3(x * cell, y, (z + 1) * cell), Vector3.UP, c)
			x = end
	# Walls where a cell is higher than its neighbour (or the map edge).
	var wall_dirs: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for z: int in size:
		for x: int in size:
			var here := Vector2i(x, z)
			var h: int = world.height_at(here)
			if h == 0:
				continue
			var shade: Color = color_of(here) * WALL_SHADE
			shade.a = 1.0
			for d: Vector2i in wall_dirs:
				var other: Vector2i = here + d
				var oh: int = world.height_at(other) if world.is_in_bounds(other) else 0
				if oh >= h:
					continue
				var top: float = h * step
				var bottom: float = oh * step
				var a: Vector3
				var b: Vector3
				# The edge of this cell facing d, as two corners on the ground plan.
				if d.x == 1:
					a = Vector3((x + 1) * cell, 0, (z + 1) * cell)
					b = Vector3((x + 1) * cell, 0, z * cell)
				elif d.x == -1:
					a = Vector3(x * cell, 0, z * cell)
					b = Vector3(x * cell, 0, (z + 1) * cell)
				elif d.y == 1:
					a = Vector3(x * cell, 0, (z + 1) * cell)
					b = Vector3((x + 1) * cell, 0, (z + 1) * cell)
				else:
					a = Vector3((x + 1) * cell, 0, z * cell)
					b = Vector3(x * cell, 0, z * cell)
				_quad(verts, normals, colors,
					Vector3(a.x, top, a.z), Vector3(b.x, top, b.z),
					Vector3(b.x, bottom, b.z), Vector3(a.x, bottom, a.z), Vector3(d.x, 0, d.y), shade)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func world_cell_size() -> float:
	return 4.0


## Two triangles a-b-c and a-c-d, wound so they face `normal`.
static func _quad(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray,
		a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, color: Color) -> void:
	# Godot draws the side whose corners go clockwise when you look at it.
	var face: Vector3 = (b - a).cross(c - a)
	if face.dot(normal) > 0.0:
		verts.append_array([a, c, b, a, d, c])
	else:
		verts.append_array([a, b, c, a, c, d])
	for i: int in 6:
		normals.append(normal)
		colors.append(color)


func _build_water() -> void:
	var span: float = world.world_size * world_cell_size()
	var plane := PlaneMesh.new()
	plane.size = Vector2(span, span)
	var material := StandardMaterial3D.new()
	material.albedo_color = water_color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.15
	material.metallic_specular = 0.6
	plane.material = material
	_water.mesh = plane
	_water.position = Vector3(span * 0.5, water_height, span * 0.5)
	# The flat world of old saves has no water at all.
	_water.visible = not world.flat


func _build_trees() -> void:
	for child: Node in get_children():
		if child is MultiMeshInstance3D:
			child.queue_free()
	_tree_multimeshes.clear()
	_tree_slots.clear()
	var lists: Array[Array] = [[], []]
	var size: int = world.world_size
	for i: int in world.forest.size():
		if world.forest[i] == 1:
			lists[(i * 7 + i / size) % 2].append(i)
	var cell: float = world_cell_size()
	for m: int in TREE_FILES.size():
		var shape: int = KenneyModels.shape_for(KenneyModels.STARTER + TREE_FILES[m])
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		if shape >= 0:
			multimesh.mesh = KenneyModels.mesh(shape)
		var list: Array = lists[m]
		multimesh.instance_count = list.size()
		for n: int in list.size():
			var index: int = list[n]
			var c := Vector2i(index % size, index / size)
			var turn: float = PI * 0.5 * (index % 4)
			var position := Vector3((c.x + 0.5) * cell, world.top_at(c) + 0.01, (c.y + 0.5) * cell)
			multimesh.set_instance_transform(n, Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * cell), position))
			_tree_slots[index] = Vector2i(m, n)
		var instance := MultiMeshInstance3D.new()
		instance.name = "Trees%d" % m
		instance.multimesh = multimesh
		add_child(instance)
		_tree_multimeshes.append(multimesh)


func _on_forest_cleared(cell: Vector2i) -> void:
	var index: int = world.index_of(cell)
	if not _tree_slots.has(index):
		return
	var slot: Vector2i = _tree_slots[index]
	# A zero-size transform hides one instance without rebuilding the MultiMesh.
	_tree_multimeshes[slot.x].set_instance_transform(slot.y, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_tree_slots.erase(index)
