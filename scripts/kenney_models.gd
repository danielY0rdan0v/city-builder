class_name KenneyModels
extends RefCounted
## Loads Kenney's 3D models (CC0, see assets/kenney/LICENSE.txt) and turns each
## one into a single mesh that the CityRenderer can draw with a MultiMesh.
##
## Kenney models are 1 x 1 tiles with the bottom at y = 0, so a part made here
## is scaled up to the 4 m cell. Each model gets its own "shape" number in the
## renderer, starting at FIRST_SHAPE so it never clashes with the basic shapes.

const FIRST_SHAPE: int = 16
const STARTER: String = "res://assets/kenney/starter/"
const COMMERCIAL: String = "res://assets/kenney/commercial/"

## Set to false to go back to the simple block models.
static var enabled: bool = true

static var _ids: Dictionary = {}
static var _meshes: Array[Mesh] = []
static var _heights: Array[float] = []


## The renderer shape number for a model file, loading it the first time.
## Returns -1 if the file is missing.
static func shape_for(path: String) -> int:
	if _ids.has(path):
		return _ids[path]
	var mesh: ArrayMesh = _load_mesh(path)
	if mesh == null:
		_ids[path] = -1
		return -1
	_meshes.append(mesh)
	_heights.append(mesh.get_aabb().end.y)
	var id: int = FIRST_SHAPE + _meshes.size() - 1
	_ids[path] = id
	return id


static func is_model_shape(shape: int) -> bool:
	return shape >= FIRST_SHAPE


static func mesh(shape: int) -> Mesh:
	return _meshes[shape - FIRST_SHAPE]


## Height of the model at scale 1.
static func height(shape: int) -> float:
	return _heights[shape - FIRST_SHAPE]


static func has_model(path: String) -> bool:
	return shape_for(path) >= 0


## A part that draws a whole model. `angle` turns it around its own centre,
## `width` is its size across in metres (a full cell is 4).
static func part(path: String, width: float = 4.0, offset: Vector3 = Vector3.ZERO,
		angle: float = 0.0, stretch: float = 1.0) -> Dictionary:
	return {"shape": shape_for(path), "size": Vector3(width, width * stretch, width),
		"offset": offset, "angle": angle, "color": Color.WHITE, "tint": false, "model": true}


## Merges every mesh in the model file into one mesh, and makes its materials
## take the instance colour (white = the model's own colours).
static func _load_mesh(path: String) -> ArrayMesh:
	if not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path) as PackedScene
	if scene == null:
		return null
	var root: Node = scene.instantiate()
	var result := ArrayMesh.new()
	_collect(root, Transform3D.IDENTITY, result, true)
	root.free()
	return result if result.get_surface_count() > 0 else null


static func _collect(node: Node, parent: Transform3D, result: ArrayMesh, is_root: bool) -> void:
	var xform: Transform3D = parent
	if node is Node3D and not is_root:
		xform = parent * (node as Node3D).transform
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		var source: Mesh = instance.mesh
		if source != null:
			for surface: int in source.get_surface_count():
				var tool := SurfaceTool.new()
				tool.append_from(source, surface, xform)
				var material: Material = instance.get_active_material(surface)
				tool.set_material(_instance_material(material))
				tool.commit(result)
	for child: Node in node.get_children():
		_collect(child, xform, result, false)


static var _material_cache: Dictionary = {}


static func _instance_material(source: Material) -> Material:
	if _material_cache.has(source):
		return _material_cache[source]
	var material: StandardMaterial3D
	if source is StandardMaterial3D:
		material = (source as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		material = StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = maxf(material.roughness, 0.7)
	# The colour map has an alpha channel, which would make the models
	# see-through and sort badly against the ground. They are all solid.
	material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	_material_cache[source] = material
	return material


## Size across (x and z) of the model at scale 1.
static func footprint(shape: int) -> Vector2:
	var box: AABB = _meshes[shape - FIRST_SHAPE].get_aabb()
	return Vector2(box.size.x, box.size.z)


## A model scaled so it fits inside `room` metres, but never above `max_scale`.
static func fit(path: String, room: float = 3.5, max_scale: float = 4.0,
		offset: Vector3 = Vector3.ZERO, color: Color = Color.WHITE) -> Dictionary:
	var shape: int = shape_for(path)
	if shape < 0:
		return {}
	var size: Vector2 = footprint(shape)
	var scale: float = minf(max_scale, room / maxf(0.01, maxf(size.x, size.y)))
	var p: Dictionary = part(path, scale, offset)
	if color != Color.WHITE:
		p["model_color"] = color
	return p


static func _pick(names: Array, seed_value: int) -> String:
	return names[absi(seed_value) % names.size()]


## Kenney parts for a building, or an empty list to use the block models.
static func parts_for(type: BuildingType, level: int, seed_value: int, road_mask: int) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	var base: Dictionary = {}
	var main: Dictionary = {}
	match type.kind:
		BuildingType.Kind.ROAD:
			return _road_parts(road_mask, type.traffic_capacity > 300)
		BuildingType.Kind.HOME when type.is_multi_cell():
			# Big homes: one larger model scaled over the whole footprint, on a
			# pavement tile stretched to the footprint. Sizes are before turning.
			var across: Vector2 = Vector2(type.size) * 4.0
			base = part(STARTER + "pavement.glb")
			if base.shape >= 0:
				base.size = Vector3(across.x, 4.0, across.y)
			var room: float = minf(across.x, across.y) - 0.6
			main = fit(COMMERCIAL + ["building-i.glb", "building-l.glb", "building-m.glb"][clampi(level - 1, 0, 2)],
				room, room)
		BuildingType.Kind.HOME:
			match level:
				1:
					base = part(STARTER + "grass.glb")
					main = fit(STARTER + _pick(["building-small-a.glb", "building-small-b.glb",
						"building-small-c.glb", "building-small-d.glb"], seed_value), 3.4, 3.4)
				2:
					base = part(STARTER + "pavement.glb")
					main = fit(COMMERCIAL + _pick(["building-a.glb", "building-b.glb",
						"building-d.glb", "building-h.glb"], seed_value))
				_:
					base = part(STARTER + "pavement.glb")
					main = fit(COMMERCIAL + _pick(["building-f.glb", "building-g.glb",
						"building-l.glb", "building-m.glb"], seed_value))
		BuildingType.Kind.OFFICE:
			base = part(STARTER + "pavement.glb")
			match level:
				1:
					main = fit(COMMERCIAL + _pick(["building-c.glb", "building-e.glb"], seed_value))
				2:
					main = fit(COMMERCIAL + _pick(["building-i.glb", "building-k.glb", "building-j.glb"], seed_value))
				_:
					main = fit(COMMERCIAL + _pick(["building-skyscraper-a.glb", "building-skyscraper-b.glb",
						"building-skyscraper-c.glb", "building-skyscraper-d.glb", "building-skyscraper-e.glb"], seed_value),
						3.4, 2.8)
		BuildingType.Kind.FACTORY:
			base = part(STARTER + "pavement.glb")
			if level == 1:
				main = fit(STARTER + "building-garage.glb", 3.4, 3.4)
			else:
				main = fit(COMMERCIAL + ("low-detail-building-wide-a.glb" if level == 2 else "low-detail-building-wide-b.glb"),
					3.4, 3.4, Vector3(0.0, 0.0, 0.4), Color(0.85, 0.8, 0.72))
			if not main.is_empty():
				var top: float = height(main.shape) * main.size.y
				for i: int in level:
					p.append(BuildingModels.cylinder(0.5, top + 1.5 + i, BuildingModels.METAL, 1.1 - i * 0.7, 0.0, -1.4))
		BuildingType.Kind.PARK:
			main = part(STARTER + _pick(["grass-trees.glb", "grass-trees-tall.glb", "grass-trees.glb",
				"pavement-fountain.glb"], seed_value), 4.0, Vector3(0.0, 0.02, 0.0))
		BuildingType.Kind.ISLAND:
			main = part(STARTER + "pavement-fountain.glb", 4.0, Vector3(0.0, 0.02, 0.0))
		BuildingType.Kind.SCHOOL:
			base = part(STARTER + "pavement.glb")
			main = fit(COMMERCIAL + "building-c.glb", 3.3, 4.0, Vector3.ZERO, Color(1.0, 0.92, 0.75))
			p.append(BuildingModels.cylinder(0.1, 5.5, BuildingModels.METAL, 1.6, 0.0, 1.6))
			p.append(BuildingModels.box(Vector3(0.8, 0.5, 0.05), Color(0.95, 0.8, 0.25), 2.0, 4.8, 1.6))
		BuildingType.Kind.UNIVERSITY:
			base = part(STARTER + "pavement.glb")
			main = fit(COMMERCIAL + "building-n.glb", 3.8, 4.0, Vector3.ZERO, Color(0.92, 0.88, 1.0))
		BuildingType.Kind.CITY_HALL:
			base = part(STARTER + "pavement-fountain.glb")
			main = fit(COMMERCIAL + "building-i.glb", 3.0, 4.0, Vector3(0.0, 0.0, -0.3), Color(1.0, 0.95, 0.82))
			if not main.is_empty():
				var hall_top: float = height(main.shape) * main.size.y
				p.append(BuildingModels.sphere(1.6, Color(0.85, 0.72, 0.3), 0.0, hall_top + 0.4, -0.3, 0.9))
		BuildingType.Kind.POLICE:
			base = part(STARTER + "pavement.glb")
			main = fit(COMMERCIAL + "building-h.glb", 3.4, 4.0, Vector3.ZERO, Color(0.88, 0.92, 1.0))
			if not main.is_empty():
				var police_top: float = height(main.shape) * main.size.y
				p.append(BuildingModels.box(Vector3(0.5, 0.3, 0.3), Color(0.2, 0.4, 1.0), -0.3, police_top))
				p.append(BuildingModels.box(Vector3(0.5, 0.3, 0.3), Color(1.0, 0.2, 0.2), 0.3, police_top))
		BuildingType.Kind.FIRE:
			base = part(STARTER + "pavement.glb")
			main = fit(COMMERCIAL + "building-e.glb", 3.6, 4.0, Vector3.ZERO, Color(1.0, 0.62, 0.55))
		_:
			return p
	if main.is_empty() or main.shape < 0:
		return [] as Array[Dictionary]
	var result: Array[Dictionary] = []
	if not base.is_empty() and base.shape >= 0:
		base.offset = base.offset + Vector3(0.0, 0.02, 0.0)
		result.append(base)
		# Lift the building onto the pavement or grass tile.
		var lift: float = height(base.shape) * base.size.y
		main.offset = main.offset + Vector3(0.0, lift, 0.0)
	result.append(main)
	result.append_array(p)
	return result


## The road piece for which sides have roads (1 = north, 2 = east, 4 = south, 8 = west).
static func _road_parts(code: int, avenue: bool) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	var mask: int = code & 15
	var ramp: int = ((code >> 4) & 7) - 1
	if ramp >= 0:
		# A straight piece tilted up 1 m over its 4 m (about 14 degrees), its
		# high end towards the ramp side. Stretched a little so it reaches.
		var slope: Dictionary = part(STARTER + ("road-straight-lightposts.glb" if avenue else "road-straight.glb"),
			4.0, Vector3(0.0, 0.54, 0.0), -PI * 0.5 * ramp)
		if slope.shape < 0:
			return p
		slope.size = Vector3(4.0, 4.0, 4.12)
		slope["tilt"] = atan2(1.0, 4.0)
		p.append(slope)
		p.append_array(BuildingModels.road_extras(code, 0.27))
		return p
	var count: int = 0
	for bit: int in [1, 2, 4, 8]:
		if mask & bit:
			count += 1
	var file: String = "road-straight.glb"
	var angle: float = 0.0
	match count:
		0, 1, 2:
			if mask == 1 | 4 or mask == 1 or mask == 4 or mask == 0:
				file = "road-straight-lightposts.glb" if avenue else "road-straight.glb"
				angle = ROAD_STRAIGHT_NS
			elif mask == 2 | 8 or mask == 2 or mask == 8:
				file = "road-straight-lightposts.glb" if avenue else "road-straight.glb"
				angle = ROAD_STRAIGHT_NS + PI * 0.5
			else:
				file = "road-corner.glb"
				angle = _corner_angle(mask)
		3:
			file = "road-split.glb"
			angle = _split_angle(mask)
		_:
			file = "road-intersection.glb"
	# The asphalt sits at the model's y = 0, the same height as the ground, so
	# lift it a little to stop the two from flickering through each other.
	var road: Dictionary = part(STARTER + file, 4.0, Vector3(0.0, 0.04, 0.0), angle)
	if road.shape < 0:
		return p
	p.append(road)
	p.append_array(BuildingModels.road_extras(code, 0.27))
	return p


## Turns that line the pieces up with the grid. Found by looking at the models
## from above: see docs/screenshots/phase-7 for the check.
const ROAD_STRAIGHT_NS: float = 0.0
## Mask of the two sides the corner model joins when not turned.
const ROAD_CORNER_MASK: int = 4 | 8
## Mask of the three sides the T model joins when not turned.
const ROAD_SPLIT_MASK: int = 2 | 4 | 8


## Turning by +90 degrees around y (counter-clockwise from above) moves
## north (-z) to west (-x), west to south, south to east, east to north.
static func _rotate_mask(mask: int) -> int:
	var result: int = 0
	if mask & 1: result |= 8
	if mask & 8: result |= 4
	if mask & 4: result |= 2
	if mask & 2: result |= 1
	return result


static func _angle_for(mask: int, base_mask: int) -> float:
	var m: int = base_mask
	for turn: int in 4:
		if m == mask:
			return PI * 0.5 * turn
		m = _rotate_mask(m)
	return 0.0


static func _corner_angle(mask: int) -> float:
	return _angle_for(mask, ROAD_CORNER_MASK)


static func _split_angle(mask: int) -> float:
	return _angle_for(mask, ROAD_SPLIT_MASK)
