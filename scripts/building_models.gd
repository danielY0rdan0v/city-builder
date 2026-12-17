class_name BuildingModels
extends RefCounted
## Simple placeholder "models" built from a few basic shapes (boxes, roofs,
## cylinders and spheres). Each model is a list of parts. Sizes are in metres
## for a 4 m cell; the renderer scales them if the cell size is different.
##
## A part is a Dictionary: { shape, size: Vector3, offset: Vector3, color: Color,
## tint: bool }. "offset" is the centre of the part. If "tint" is true the part
## uses the building type's own colour (and goes grey when the road is lost).

enum Shape { BOX, ROOF, CYLINDER, SPHERE }

const ROOF_RED := Color(0.62, 0.24, 0.2)
const ROOF_GREY := Color(0.45, 0.45, 0.5)
const DOOR := Color(0.35, 0.24, 0.16)
const GLASS := Color(0.75, 0.88, 0.98)
const METAL := Color(0.55, 0.56, 0.6)
const TRUNK := Color(0.4, 0.28, 0.18)
const LEAVES := Color(0.16, 0.45, 0.18)
const WHITE := Color(0.95, 0.95, 0.92)


static func part(shape: Shape, size: Vector3, offset: Vector3, color: Color = Color.WHITE, tint: bool = false) -> Dictionary:
	return {"shape": shape, "size": size, "offset": offset, "color": color, "tint": tint}


## Body part in the type colour. y is the bottom of the part.
static func body(size: Vector3, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> Dictionary:
	return part(Shape.BOX, size, Vector3(x, y + size.y * 0.5, z), Color.WHITE, true)


static func box(size: Vector3, color: Color, x: float = 0.0, y: float = 0.0, z: float = 0.0) -> Dictionary:
	return part(Shape.BOX, size, Vector3(x, y + size.y * 0.5, z), color)


static func roof(size: Vector3, color: Color, y: float) -> Dictionary:
	return part(Shape.ROOF, size, Vector3(0.0, y + size.y * 0.5, 0.0), color)


static func cylinder(diameter: float, height: float, color: Color, x: float, y: float, z: float) -> Dictionary:
	return part(Shape.CYLINDER, Vector3(diameter, height, diameter), Vector3(x, y + height * 0.5, z), color)


static func sphere(diameter: float, color: Color, x: float, y: float, z: float, squash: float = 1.0) -> Dictionary:
	return part(Shape.SPHERE, Vector3(diameter, diameter * squash, diameter), Vector3(x, y, z), color)


## The parts for one building type at one level. The front of every model faces +z
## (the renderer turns the model so the front faces the road).
## `seed_value` makes small random differences, such as where park trees stand.
static func parts_for(type: BuildingType, level: int, seed_value: int, road_mask: int = 0) -> Array[Dictionary]:
	if KenneyModels.enabled:
		var kenney: Array[Dictionary] = KenneyModels.parts_for(type, level, seed_value, road_mask)
		if not kenney.is_empty():
			return kenney
	var p: Array[Dictionary] = []
	match type.kind:
		BuildingType.Kind.ROAD:
			p.append(body(Vector3(4.0, 0.12, 4.0)))
			if type.traffic_capacity > 300:
				# Avenue: a green strip down the middle, turned along the road by the renderer.
				p.append(box(Vector3(0.5, 0.18, 4.0), Color(0.35, 0.6, 0.3), 0.0, 0.0, 0.0))
				p.append(box(Vector3(0.08, 0.13, 4.0), WHITE, 1.0, 0.0, 0.0))
				p.append(box(Vector3(0.08, 0.13, 4.0), WHITE, -1.0, 0.0, 0.0))
			p.append_array(road_extras(road_mask, 0.14))
		BuildingType.Kind.TRAFFIC:
			# Only drawn on build menu cards.
			p.append(box(Vector3(4.0, 0.12, 4.0), Color(0.42, 0.42, 0.45)))
			if type.id == &"traffic_lights":
				p.append_array(_light_poles())
				for i: int in 3:
					p.append(sphere(0.5, [Color(0.9, 0.2, 0.15), Color(0.95, 0.75, 0.2), Color(0.2, 0.85, 0.3)][i],
						0.0, 3.4 - i * 0.6, 0.3))
				p.append(box(Vector3(0.8, 2.0, 0.4), Color(0.15, 0.15, 0.17), 0.0, 1.9, 0.0))
			else:
				p.append_array(_arrow(0, 0.14, Vector3.ZERO, 2.0))
		BuildingType.Kind.ISLAND:
			p.append(cylinder(3.6, 0.3, Color(0.75, 0.74, 0.7), 0.0, 0.0, 0.0))
			p.append(cylinder(3.0, 0.35, Color(0.35, 0.6, 0.3), 0.0, 0.0, 0.0))
			p.append(cylinder(1.4, 0.6, Color(0.8, 0.8, 0.78), 0.0, 0.0, 0.0))
			p.append(cylinder(1.1, 0.62, Color(0.35, 0.6, 0.9), 0.0, 0.0, 0.0))
			p.append(cylinder(0.25, 1.4, Color(0.8, 0.8, 0.78), 0.0, 0.0, 0.0))
		BuildingType.Kind.HOME:
			match level:
				1:
					p.append(body(Vector3(2.6, 2.0, 2.4)))
					p.append(roof(Vector3(2.9, 1.2, 2.7), ROOF_RED, 2.0))
					p.append(box(Vector3(0.6, 1.1, 0.1), DOOR, 0.5, 0.0, 1.2))
				2:
					p.append(body(Vector3(3.0, 4.4, 2.8)))
					p.append(roof(Vector3(3.3, 1.4, 3.1), ROOF_RED, 4.4))
					p.append(box(Vector3(0.7, 1.2, 0.1), DOOR, 0.6, 0.0, 1.4))
					p.append(box(Vector3(2.0, 0.6, 0.06), GLASS, 0.0, 2.8, 1.41))
				_:
					p.append(body(Vector3(3.2, 9.0, 3.2)))
					for floor_y: float in [3.0, 6.0]:
						p.append(box(Vector3(3.3, 0.2, 3.3), WHITE, 0.0, floor_y))
					p.append(box(Vector3(1.6, 0.8, 1.6), ROOF_GREY, 0.0, 9.0))
					p.append(box(Vector3(0.9, 1.4, 0.1), DOOR, 0.0, 0.0, 1.6))
		BuildingType.Kind.FACTORY:
			var hall_height: float = [2.4, 3.4, 4.4][level - 1]
			p.append(body(Vector3(3.4, hall_height, 3.0)))
			p.append(roof(Vector3(3.4, 0.8, 1.5), ROOF_GREY, hall_height))
			for i: int in level:
				p.append(cylinder(0.5, hall_height + 2.5 + i, METAL, 1.1 - i * 0.7, 0.0, -1.0))
			if level == 3:
				p.append(cylinder(1.2, 1.6, WHITE, -1.1, hall_height, -1.0))
		BuildingType.Kind.OFFICE:
			var tower_height: float = [3.6, 8.0, 14.0][level - 1]
			var width: float = [3.0, 3.0, 2.8][level - 1]
			p.append(body(Vector3(width, tower_height, width)))
			var bands: int = int(tower_height / 2.0)
			for i: int in bands:
				p.append(box(Vector3(width + 0.06, 0.7, width + 0.06), GLASS, 0.0, 0.9 + i * 2.0))
			p.append(box(Vector3(width * 0.6, 0.6, width * 0.6), ROOF_GREY, 0.0, tower_height))
			if level == 3:
				p.append(cylinder(0.15, 3.0, METAL, 0.0, tower_height + 0.6, 0.0))
		BuildingType.Kind.PARK:
			p.append(body(Vector3(4.0, 0.15, 4.0)))
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			for i: int in 3:
				var tree_x: float = rng.randf_range(-1.3, 1.3)
				var tree_z: float = rng.randf_range(-1.3, 1.3)
				var tree_scale: float = rng.randf_range(0.8, 1.25)
				p.append(cylinder(0.28 * tree_scale, 1.0 * tree_scale, TRUNK, tree_x, 0.15, tree_z))
				p.append(sphere(1.5 * tree_scale, LEAVES, tree_x, 0.15 + 1.6 * tree_scale, tree_z, 1.1))
		BuildingType.Kind.SCHOOL:
			p.append(body(Vector3(3.4, 3.2, 2.4)))
			p.append(roof(Vector3(3.6, 1.2, 2.6), ROOF_RED, 3.2))
			p.append(box(Vector3(0.9, 1.4, 0.1), DOOR, 0.0, 0.0, 1.2))
			p.append(cylinder(0.1, 5.5, METAL, 1.5, 0.0, 1.6))
			p.append(box(Vector3(0.8, 0.5, 0.05), Color(0.95, 0.8, 0.25), 1.9, 4.8, 1.6))
		BuildingType.Kind.UNIVERSITY:
			p.append(body(Vector3(3.4, 5.5, 3.0)))
			for i: int in 4:
				p.append(cylinder(0.35, 5.0, WHITE, -1.2 + i * 0.8, 0.0, 1.7))
			p.append(box(Vector3(3.6, 0.5, 3.6), WHITE, 0.0, 5.0, 0.2))
			p.append(sphere(2.2, Color(0.75, 0.65, 0.9), 0.0, 5.5, 0.0, 0.8))
		BuildingType.Kind.CITY_HALL:
			p.append(body(Vector3(3.6, 4.0, 3.2)))
			for i: int in 4:
				p.append(cylinder(0.35, 3.6, WHITE, -1.2 + i * 0.8, 0.0, 1.8))
			p.append(box(Vector3(1.6, 3.5, 1.6), WHITE, 0.0, 4.0))
			p.append(sphere(1.6, Color(0.85, 0.72, 0.3), 0.0, 7.5, 0.0, 0.9))
		BuildingType.Kind.POLICE:
			p.append(body(Vector3(3.2, 3.4, 3.0)))
			p.append(box(Vector3(3.0, 0.4, 0.06), WHITE, 0.0, 2.7, 1.51))
			p.append(box(Vector3(0.9, 1.4, 0.1), DOOR, 0.0, 0.0, 1.5))
			p.append(box(Vector3(0.5, 0.3, 0.3), Color(0.2, 0.4, 1.0), -0.3, 3.4))
			p.append(box(Vector3(0.5, 0.3, 0.3), Color(1.0, 0.2, 0.2), 0.3, 3.4))
		BuildingType.Kind.FIRE:
			p.append(body(Vector3(3.2, 3.6, 3.0)))
			p.append(box(Vector3(2.4, 2.4, 0.1), Color(0.3, 0.3, 0.32), 0.0, 0.0, 1.5))
			p.append(body(Vector3(1.0, 6.5, 1.0), -1.1, 0.0, -1.0))
			p.append(box(Vector3(1.2, 0.3, 1.2), WHITE, -1.1, 6.5, -1.0))
		BuildingType.Kind.POWER:
			p.append_array(_power_parts(type))
		BuildingType.Kind.WATER:
			p.append_array(_water_parts(type))
		BuildingType.Kind.PIPE:
			# Only drawn on the build menu card: a short length of pipe.
			p.append(box(Vector3(3.6, 0.7, 0.7), Color(0.12, 0.3, 0.6), 0.0, 0.0))
			for x: float in [-1.6, 1.6]:
				p.append(box(Vector3(0.3, 0.9, 0.9), Color(0.2, 0.42, 0.75), x, -0.1))
		_:
			p.append(body(Vector3(3.0, 3.0, 3.0)))
	return p


## Water pump, sewage outlet and treatment plant, made of simple shapes.
static func _water_parts(type: BuildingType) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	const CONCRETE := Color(0.62, 0.62, 0.6)
	const WATER_BLUE := Color(0.25, 0.5, 0.8)
	if type.water_output > 0:
		# Pump (2 x 2 cells): pump house, a blue tank and a pipe to the front.
		p.append(box(Vector3(7.6, 0.2, 7.6), CONCRETE))
		p.append(body(Vector3(4.0, 3.0, 3.4), -1.4, 0.2, -1.6))
		p.append(roof(Vector3(4.2, 1.0, 3.6), ROOF_GREY, 3.2))
		p.append(cylinder(2.6, 3.6, WATER_BLUE, 2.0, 0.2, -1.8))
		p.append(cylinder(2.8, 0.25, METAL, 2.0, 3.8, -1.8))
		p.append(box(Vector3(0.6, 0.6, 4.2), WATER_BLUE, 2.0, 0.2, 1.6))
		p.append(box(Vector3(0.6, 0.6, 3.2), WATER_BLUE, -1.4, 0.2, 2.0))
	elif type.is_multi_cell():
		# Treatment plant (3 x 3 cells): two settling tanks and a control house.
		p.append(box(Vector3(11.6, 0.2, 11.6), CONCRETE))
		for x: float in [-2.8, 2.8]:
			p.append(cylinder(4.6, 1.4, CONCRETE, x, 0.2, -2.6))
			p.append(cylinder(4.0, 0.05, Color(0.35, 0.6, 0.55), x, 1.55, -2.6))
			p.append(box(Vector3(0.2, 0.3, 4.2), METAL, x, 1.6, -2.6))
		p.append(body(Vector3(5.0, 3.2, 3.2), -2.2, 0.2, 3.4))
		p.append(roof(Vector3(5.2, 1.0, 3.4), ROOF_GREY, 3.4))
		p.append(cylinder(2.2, 2.6, Color(0.8, 0.82, 0.8), 3.0, 0.2, 3.4))
	else:
		# Sewage outlet (1 cell): a low concrete block with a dark pipe mouth.
		p.append(body(Vector3(3.0, 0.7, 3.0), 0.0, 0.0, -0.2))
		p.append(box(Vector3(1.4, 1.2, 0.5), CONCRETE, 0.0, 0.0, 1.4))
		p.append(cylinder(0.9, 0.5, Color(0.12, 0.1, 0.08), 0.0, 0.35, 1.5))
		p.append(box(Vector3(0.3, 0.9, 0.3), METAL, -1.0, 0.7, -1.0))
	return p


## Windmill, coal power plant and wire tower, made of simple shapes.
static func _power_parts(type: BuildingType) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	const CONCRETE := Color(0.62, 0.62, 0.6)
	if type.power_output == 0:
		# Wire tower: a steel mast with two cross arms and white insulators.
		p.append(box(Vector3(1.4, 0.2, 1.4), CONCRETE))
		p.append(box(Vector3(0.3, 6.6, 0.3), METAL, 0.0, 0.2))
		for arm: Array in [[5.9, 2.8], [4.9, 2.0]]:
			p.append(box(Vector3(arm[1], 0.16, 0.16), METAL, 0.0, arm[0]))
			for side: float in [-1.0, 1.0]:
				p.append(box(Vector3(0.14, 0.35, 0.14), WHITE, side * (arm[1] * 0.5 - 0.1), arm[0] - 0.35))
	elif not type.is_multi_cell():
		# Windmill: a white mast, a hub and three blades facing the front (+z).
		var hub := Vector3(0.0, 7.2, 0.45)
		p.append(box(Vector3(1.4, 0.25, 1.4), CONCRETE))
		p.append(cylinder(0.45, 7.2, WHITE, 0.0, 0.0, 0.0))
		p.append(box(Vector3(0.6, 0.6, 1.1), WHITE, 0.0, hub.y - 0.3, 0.1))
		for i: int in 3:
			var spin: float = TAU * i / 3.0 + 0.3
			# Turned a quarter around y, the tilt spins the blade in the x-y plane.
			var turn := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, spin)
			var blade := part(Shape.BOX, Vector3(0.12, 3.0, 0.32), hub + turn * Vector3(0.0, 1.5, 0.0), WHITE)
			blade.angle = PI * 0.5
			blade.tilt = spin
			p.append(blade)
		p.append(sphere(0.55, Color(0.85, 0.85, 0.85), hub.x, hub.y, hub.z + 0.1))
	else:
		# Coal power plant (3 x 3 cells): hall, coal pile, two chimneys, cooling tower.
		p.append(box(Vector3(11.6, 0.2, 11.6), Color(0.4, 0.4, 0.42)))
		p.append(body(Vector3(6.0, 4.5, 4.6), -2.4, 0.2, 2.6))
		p.append(roof(Vector3(6.2, 1.2, 4.8), ROOF_GREY, 4.7))
		p.append(box(Vector3(3.0, 1.0, 3.0), Color(0.12, 0.12, 0.13), -3.6, 0.2, -3.4))
		for x: float in [1.6, 3.4]:
			p.append(cylinder(1.1, 13.0, Color(0.72, 0.7, 0.68), x, 0.2, -3.6))
			p.append(cylinder(1.2, 0.8, Color(0.75, 0.2, 0.18), x, 11.4, -3.6))
		p.append(cylinder(4.4, 7.0, Color(0.82, 0.82, 0.8), 2.6, 0.2, 2.6))
		p.append(cylinder(3.4, 0.3, Color(0.3, 0.3, 0.32), 2.6, 7.2, 2.6))
	return p


## Arrows, light poles and bridge pillars for a road, from its model code
## (see Building._shape_code). `top` is the height of the road surface.
static func road_extras(code: int, top: float) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	var ramp: int = ((code >> 4) & 7) - 1
	var one_way: int = ((code >> 7) & 7) - 1
	var lights: bool = code & (1 << 10) != 0
	var bridge: bool = code & (1 << 11) != 0
	var ring: bool = code & (1 << 12) != 0
	if one_way >= 0 and ramp < 0:
		var color: Color = Color(1.0, 0.95, 0.6) if ring else WHITE
		# Two arrows, one in each lane: both lanes go the same way.
		var across := Vector3(-_dir_vector(one_way).z, 0.0, _dir_vector(one_way).x)
		for side: float in [-0.9, 0.9]:
			p.append_array(_arrow(one_way, top, across * side, 1.0, color))
	if lights:
		p.append_array(_light_poles())
	if bridge:
		p.append(box(Vector3(4.0, 0.35, 4.0), Color(0.62, 0.6, 0.56), 0.0, -0.33))
		for x: float in [-1.3, 1.3]:
			p.append(cylinder(0.5, 3.0, Color(0.55, 0.53, 0.5), x, -3.3, 0.0))
	return p


## North (-z), east (+x), south (+z), west (-x) as a flat vector.
static func _dir_vector(d: int) -> Vector3:
	return [Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0)][d]


## A flat arrow lying on the road, pointing towards side d (0 N, 1 E, 2 S, 3 W).
static func _arrow(d: int, top: float, centre: Vector3, length: float = 1.0, color: Color = WHITE) -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	var forward: Vector3 = _dir_vector(d)
	var angle: float = -PI * 0.5 * d
	var shaft: Dictionary = part(Shape.BOX, Vector3(0.32, 0.04, 1.3) * length,
		centre + forward * (-0.35 * length) + Vector3(0.0, top, 0.0), color)
	shaft["angle"] = angle
	shaft["tilt"] = 0.0
	p.append(shaft)
	# A prism's point is its +y; tipped forward it points north, then turned.
	var head: Dictionary = part(Shape.ROOF, Vector3(0.95, 0.8, 0.04) * length,
		centre + forward * (0.65 * length) + Vector3(0.0, top, 0.0), color)
	head["angle"] = angle
	head["tilt"] = -PI * 0.5
	p.append(head)
	return p


## Four thin poles with dark lamp boxes on the corners of a crossroads.
## The lit lamps on top are drawn by Traffic so they can change colour.
static func _light_poles() -> Array[Dictionary]:
	var p: Array[Dictionary] = []
	for corner: Vector2 in [Vector2(-1.75, -1.75), Vector2(1.75, -1.75), Vector2(1.75, 1.75), Vector2(-1.75, 1.75)]:
		p.append(cylinder(0.14, 2.5, Color(0.25, 0.25, 0.27), corner.x, 0.0, corner.y))
		p.append(box(Vector3(0.36, 0.5, 0.36), Color(0.12, 0.12, 0.13), corner.x, 2.4, corner.y))
	return p


## Height of the tallest part, used to animate level-ups.
static func model_height(parts: Array[Dictionary]) -> float:
	var top: float = 0.0
	for p: Dictionary in parts:
		var offset: Vector3 = p.offset
		var size: Vector3 = p.size
		if p.get("model", false):
			top = maxf(top, offset.y + KenneyModels.height(p.shape) * size.y)
		else:
			top = maxf(top, offset.y + size.y * 0.5)
	return top
