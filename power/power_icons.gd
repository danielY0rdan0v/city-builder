class_name PowerIcons
extends MultiMeshInstance3D
## A flashing lightning icon over every building that wants power and has
## none. With `water` set it shows a blue drop over buildings without water
## instead (the WaterIcons node uses this same script). All icons are one MultiMesh (one draw call); the blink lives in the
## shader. The list is rebuilt only when PowerGrid says something changed.

@export var power: PowerGrid
## Set this (and leave power empty) for the water drops.
@export var water: WaterSystem
@export var grid: CityGrid
## Blinks per second.
@export_range(0.2, 5.0, 0.1) var blink_hz: float = 1.2
## Width of the icon in metres.
@export_range(0.5, 4.0, 0.1) var icon_size: float = 2.6
## Metres between the top of the building and the bottom of the icon.
@export_range(0.0, 10.0, 0.1) var lift: float = 1.2

const SHADER: Shader = preload("res://power/power_icon.gdshader")

## Buildings that have an icon right now, in instance order (for tests).
var marked: Array[Building] = []


func _ready() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var quad := QuadMesh.new()
	quad.size = Vector2(icon_size, icon_size)
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("icon", make_drop_texture() if water != null else make_icon_texture())
	material.set_shader_parameter("blink_hz", blink_hz)
	material_override = material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = quad
	# Icons sit high above the city; a large box stops the whole MultiMesh
	# from being culled when its first instances are off screen.
	custom_aabb = AABB(Vector3(-10, -10, -10), Vector3.ONE * (grid.grid_size * grid.cell_size + 20.0))
	if water != null:
		water.water_changed.connect(func(_a: int, _b: int, _c: int, _d: int) -> void: _refresh())
	elif power != null:
		power.power_changed.connect(func(_a: int, _b: int, _c: int) -> void: _refresh())


func _refresh() -> void:
	var now: Array[Building] = []
	var source: Array[Building] = water.dark_buildings() if water != null else power.dark_buildings()
	for building: Building in source:
		now.append(building)
	if now == marked:
		return  # Same buildings as before: nothing to move.
	marked = now
	multimesh.instance_count = marked.size()
	for i: int in marked.size():
		var b: Building = marked[i]
		# A quick guess of the roof height; the icon draws on top of
		# everything, so it never hides inside a taller model.
		var top: float = Building.LEVEL_HEIGHT * (b.level + 0.5) + lift + icon_size * 0.5
		multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY,
			b.position + Vector3(0.0, top, 0.0)))


## A 64 x 64 blue disc with a white rim and a white water drop.
static func make_drop_texture() -> ImageTexture:
	const SIZE: int = 64
	var image := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	var centre := Vector2(SIZE, SIZE) * 0.5
	var drop_centre := Vector2(32, 38)
	for y: int in SIZE:
		for x: int in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var d: float = p.distance_to(centre)
			var color := Color(0, 0, 0, 0)
			if d <= 31.0:
				color = Color(1, 1, 1) if d > 27.0 else Color(0.2, 0.45, 0.85)
				# The drop: a circle at the bottom and a point towards the top.
				var q: Vector2 = p - drop_centre
				var in_round: bool = q.length() <= 11.0
				var in_point: bool = p.y >= 12.0 and p.y <= 38.0 and absf(q.x) <= (p.y - 12.0) * 0.42
				if in_round or in_point:
					color = Color(0.95, 0.98, 1.0)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A 64 x 64 red disc with a white rim and a yellow lightning bolt.
static func make_icon_texture() -> ImageTexture:
	const SIZE: int = 64
	var image := Image.create(SIZE, SIZE, true, Image.FORMAT_RGBA8)
	var bolt := PackedVector2Array([Vector2(36, 8), Vector2(18, 36), Vector2(30, 36),
		Vector2(26, 56), Vector2(46, 26), Vector2(34, 26), Vector2(40, 8)])
	var centre := Vector2(SIZE, SIZE) * 0.5
	for y: int in SIZE:
		for x: int in SIZE:
			var p := Vector2(x + 0.5, y + 0.5)
			var d: float = p.distance_to(centre)
			var color := Color(0, 0, 0, 0)
			if d <= 31.0:
				color = Color(1, 1, 1) if d > 27.0 else Color(0.88, 0.22, 0.18)
				if Geometry2D.is_point_in_polygon(p, bolt):
					color = Color(1.0, 0.86, 0.2)
			image.set_pixel(x, y, color)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
