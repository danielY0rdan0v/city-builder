class_name Builder
extends Node3D
## The player's build tool. Turns the mouse into a grid cell, shows the outline
## and ghost preview, checks the rules, charges money and places or removes things.

signal tool_changed(tool: Tool)
## Sent when the player left-clicks a cell with no tool picked (to inspect it).
signal cell_clicked(cell: Vector2i)

enum Tool { NONE, ROAD, HOME, FACTORY, OFFICE, BULLDOZE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, AVENUE, APARTMENT,
	WINDMILL, COAL_PLANT, WIRE_TOWER, WATER_PUMP, SEWAGE_OUTLET, TREATMENT_PLANT, PIPE,
	DIRECTION, LIGHTS, ROUNDABOUT }

@export var grid: CityGrid
@export var simulation: Simulation
@export var camera: Camera3D
@export var sfx: Sfx

@export_group("Building types")
@export var road_type: BuildingType
## A wide road that carries 4 times more traffic. Dragging it over a road upgrades it.
@export var avenue_type: BuildingType
@export var home_type: BuildingType
@export var factory_type: BuildingType
@export var office_type: BuildingType
@export var park_type: BuildingType
@export var school_type: BuildingType
@export var university_type: BuildingType
@export var city_hall_type: BuildingType
@export var police_type: BuildingType
@export var fire_type: BuildingType
## A 2 x 2 home (see data/apartment.tres).
@export var apartment_type: BuildingType
@export var windmill_type: BuildingType
## 3 x 3, unlocks at Town.
@export var coal_plant_type: BuildingType
@export var wire_tower_type: BuildingType
@export var water_pump_type: BuildingType
@export var sewage_outlet_type: BuildingType
## 3 x 3, unlocks at City.
@export var treatment_plant_type: BuildingType
## Only used for its build menu card and cost: pipes live in WaterSystem.
@export var pipe_type: BuildingType
## Pipes and water rules. Optional.
@export var water: WaterSystem
## Card only: makes roads one way.
@export var direction_type: BuildingType
## Card only: price of traffic lights.
@export var lights_type: BuildingType
## The roundabout card, and its island building in the middle.
@export var roundabout_type: BuildingType

@export_group("Rules")
## Share of the cost you get back when you bulldoze something.
@export_range(0.0, 1.0) var refund_share: float = 0.5

const GHOST_OK := Color(0.3, 1.0, 0.4, 0.5)
const GHOST_BAD := Color(1.0, 0.25, 0.2, 0.5)
const BULLDOZE_COLOR := Color(1.0, 0.45, 0.1, 0.5)
## Width in metres of the white bar that marks the front of a big building's ghost.
const FRONT_LINE_WIDTH: float = 0.3

var current_tool: Tool = Tool.NONE
## True while the underground view is on: bulldozing then removes pipes, not buildings.
var underground: bool = false

var _hover_cell: Vector2i = Vector2i(-1, -1)
## Where the mouse ray hits the ground, in metres.
var _hover_world: Vector3 = Vector3.ZERO
## Quarter turns (0-3) for the next big building. Kept between placements.
var _rotation: int = 0
var _front_line: MeshInstance3D
var _hover_on_map: bool = false
var _dragging: bool = false
var _drag_start: Vector2i
var _outline: MeshInstance3D
var _ghosts: Array[MeshInstance3D] = []
var _ghost_mesh: BoxMesh
var _ghost_ok_material: StandardMaterial3D
var _ghost_bad_material: StandardMaterial3D
var _bulldoze_material: StandardMaterial3D
var _cost_label: Label3D
var _reach: ReachOverlay


func _ready() -> void:
	_outline = MeshInstance3D.new()
	_outline.mesh = _make_outline_mesh(grid.cell_size)
	_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_outline)

	_ghost_mesh = BoxMesh.new()
	_ghost_mesh.size = Vector3.ONE
	_ghost_ok_material = _make_ghost_material(GHOST_OK)
	_ghost_bad_material = _make_ghost_material(GHOST_BAD)
	_bulldoze_material = _make_ghost_material(BULLDOZE_COLOR)

	# A white bar on the front edge of a big building's ghost.
	_front_line = MeshInstance3D.new()
	_front_line.mesh = _ghost_mesh
	_front_line.material_override = _make_ghost_material(Color(1, 1, 1, 0.9))
	_front_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_front_line.visible = false
	add_child(_front_line)

	# A ring that shows how far a park, school, police or fire station reaches.
	_reach = ReachOverlay.new()
	add_child(_reach)

	_cost_label = Label3D.new()
	_cost_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_cost_label.fixed_size = true
	_cost_label.pixel_size = 0.0012
	_cost_label.font_size = 28
	_cost_label.outline_size = 8
	_cost_label.no_depth_test = true
	_cost_label.render_priority = 10
	_cost_label.visible = false
	add_child(_cost_label)


func set_tool(tool: Tool) -> void:
	current_tool = tool
	_dragging = false
	tool_changed.emit(tool)


func _unhandled_input(event: InputEvent) -> void:
	# _unhandled_input only gets clicks the HUD did not use, so clicking a
	# button never builds something behind it.
	if not simulation.can_build():
		return
	if event.is_action_pressed("tool_road"):
		set_tool(Tool.ROAD)
	elif event.is_action_pressed("tool_home"):
		set_tool(Tool.HOME)
	elif event.is_action_pressed("tool_factory"):
		set_tool(Tool.FACTORY)
	elif event.is_action_pressed("tool_office"):
		set_tool(Tool.OFFICE)
	elif event.is_action_pressed("tool_bulldoze"):
		set_tool(Tool.BULLDOZE)
	elif event.is_action_pressed("tool_park"):
		set_tool(Tool.PARK)
	elif event.is_action_pressed("tool_school"):
		set_tool(Tool.SCHOOL)
	elif event.is_action_pressed("tool_university"):
		set_tool(Tool.UNIVERSITY)
	elif event.is_action_pressed("tool_city_hall"):
		set_tool(Tool.CITY_HALL)
	elif event.is_action_pressed("tool_police"):
		set_tool(Tool.POLICE)
	elif event.is_action_pressed("tool_fire"):
		set_tool(Tool.FIRE)
	elif event.is_action_pressed("tool_avenue"):
		set_tool(Tool.AVENUE)
	elif event.is_action_pressed("rotate_building"):
		rotate_building()
	elif event.is_action_pressed("cancel"):
		_cancel()
	elif event is InputEventMouseButton:
		var mouse: InputEventMouseButton = event
		if mouse.button_index == MOUSE_BUTTON_RIGHT and mouse.pressed:
			_cancel()
			get_viewport().set_input_as_handled()
		elif mouse.button_index == MOUSE_BUTTON_LEFT:
			_update_hover(mouse.position)
			if mouse.pressed:
				_on_left_pressed()
			elif _dragging:
				var cells: Array[Vector2i] = _selected_cells()
				_dragging = false
				_apply(cells)
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	var started: int = Time.get_ticks_usec()
	_update_hover(get_viewport().get_mouse_position())
	_update_preview()
	PerfStats.add("build preview", PerfStats.since(started))


## Turns the next big building a quarter turn clockwise.
func rotate_building() -> void:
	_rotation = (_rotation + 1) % 4
	var type: BuildingType = type_for_tool(current_tool)
	if sfx != null and type != null and type.is_multi_cell():
		sfx.play_click()


func get_rotation_steps() -> int:
	return _rotation


## The anchor (smallest x and y cell) for a footprint centred on the mouse.
## Even sizes snap to the nearest grid corner.
func anchor_for(size: Vector2i) -> Vector2i:
	if size == Vector2i.ONE:
		return _hover_cell
	var x: float = _hover_world.x / grid.cell_size - size.x * 0.5 + 0.5
	var z: float = _hover_world.z / grid.cell_size - size.y * 0.5 + 0.5
	return Vector2i(floori(x), floori(z))


func _cancel() -> void:
	if _dragging:
		_dragging = false
	else:
		set_tool(Tool.NONE)


func _on_left_pressed() -> void:
	if not _hover_on_map:
		return
	if current_tool == Tool.NONE:
		cell_clicked.emit(_hover_cell)
		return
	if current_tool == Tool.ROAD or current_tool == Tool.AVENUE or current_tool == Tool.BULLDOZE \
			or current_tool == Tool.PIPE or current_tool == Tool.DIRECTION:
		# Roads (and bulldozing) can be dragged; the work happens on release.
		_dragging = true
		_drag_start = _hover_cell
	else:
		_apply(_selected_cells())


# --- Mouse to grid ---------------------------------------------------------

func _update_hover(screen_position: Vector2) -> void:
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	var hit: Variant = _pick_ground(origin, direction)
	if hit == null:
		# The ray points away from the ground (for example above the horizon).
		_hover_on_map = false
		return
	_hover_world = hit
	var cell: Vector2i = grid.world_to_cell(hit)
	_hover_on_map = grid.is_in_bounds(cell)
	if _hover_on_map:
		_hover_cell = cell


## Where the mouse ray meets the stepped ground. Tries each step height from
## the top down: the first plane whose cell really has that height is the top
## the player sees. Returns null if the ray misses the ground.
func _pick_ground(origin: Vector3, direction: Vector3) -> Variant:
	if grid.world == null:
		return Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	var step: float = grid.world.step_height
	for level: int in range(grid.world.max_step, -1, -1):
		var hit: Variant = Plane(Vector3.UP, level * step).intersects_ray(origin, direction)
		if hit == null:
			continue
		var cell: Vector2i = grid.world_to_cell(hit)
		if grid.is_in_bounds(cell) and grid.height_at(cell) == level:
			return hit
	return Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)


func get_hover_cell() -> Vector2i:
	return _hover_cell


## The cells the current click or drag covers. Drags snap to one straight line.
func _selected_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not _dragging:
		cells.append(_hover_cell)
		return cells
	var end: Vector2i = _hover_cell
	var delta: Vector2i = end - _drag_start
	if absi(delta.x) >= absi(delta.y):
		end.y = _drag_start.y
	else:
		end.x = _drag_start.x
	var step: Vector2i = (end - _drag_start).sign()
	var cell: Vector2i = _drag_start
	cells.append(cell)
	while cell != end:
		cell += step
		cells.append(cell)
	return cells


# --- Rules -----------------------------------------------------------------

## Works out what a click on these cells would do.
## Returns { "cells": cells that would change, "cost": money (negative = refund),
## "valid": bool, "reason": text shown when not valid }.
func _evaluate(cells: Array[Vector2i]) -> Dictionary:
	var acting: Array[Vector2i] = []
	var result: Dictionary = {"cells": acting, "cost": 0, "valid": false, "reason": ""}
	match current_tool:
		Tool.ROAD:
			var road_cost: int = 0
			for cell: Vector2i in cells:
				var problem: String = grid.road_problem(cell)
				if problem == "":
					acting.append(cell)
					road_cost += grid.road_cost(road_type, cell)
				elif result.reason == "" or result.reason == "Taken":
					result.reason = problem
			result.cost = road_cost
			if not acting.is_empty():
				result.reason = ""
		Tool.AVENUE:
			# Empty cells get a new avenue; small roads are upgraded for the difference.
			var cost: int = 0
			for cell: Vector2i in cells:
				var existing: Building = grid.get_building(cell)
				var problem: String = grid.road_problem(cell)
				if problem == "":
					acting.append(cell)
					cost += grid.road_cost(avenue_type, cell)
				elif existing != null and existing.type == road_type and not grid.is_ring(grid.cell_index(cell)):
					acting.append(cell)
					cost += avenue_type.cost - road_type.cost
			result.cost = cost
			if acting.is_empty():
				result.reason = "Taken"
		Tool.HOME, Tool.FACTORY, Tool.OFFICE, Tool.PARK, Tool.SCHOOL, Tool.UNIVERSITY, \
				Tool.CITY_HALL, Tool.POLICE, Tool.FIRE, Tool.APARTMENT, \
				Tool.WINDMILL, Tool.COAL_PLANT, Tool.WIRE_TOWER, \
				Tool.WATER_PUMP, Tool.SEWAGE_OUTLET, Tool.TREATMENT_PLANT:
			var type: BuildingType = type_for_tool(current_tool)
			var size: Vector2i = type.footprint(_rotation)
			var anchor: Vector2i = cells[0] if size == Vector2i.ONE else anchor_for(size)
			var locked: String = simulation.unlock_problem(type)
			if locked != "":
				result.reason = locked
			elif grid.area_problem(anchor, size) != "":
				result.reason = grid.area_problem(anchor, size)
			elif type.needs_road and not grid.area_touches_road(anchor, size):
				result.reason = "Needs a road"
			elif type.needs_water_edge and (water == null or not water.touches_water(anchor, size)):
				result.reason = "Must be next to water"
			else:
				acting.append(anchor)
			result.cost = grid.build_cost(type, anchor, size)
		Tool.PIPE:
			for cell: Vector2i in cells:
				var problem: String = water.pipe_problem(cell) if water != null else "No water system"
				if problem == "":
					acting.append(cell)
				elif result.reason == "" or result.reason == "Pipe already here":
					result.reason = problem
			result.cost = acting.size() * pipe_type.cost
			if not acting.is_empty():
				result.reason = ""
		Tool.DIRECTION:
			for cell: Vector2i in cells:
				var road: Building = grid.get_building(cell)
				if road != null and road.is_road() and not grid.is_ring(grid.cell_index(cell)):
					acting.append(cell)
			if acting.is_empty():
				result.reason = "Needs a road"
		Tool.LIGHTS:
			var cell: Vector2i = cells[0]
			var road: Building = grid.get_building(cell)
			if grid.has_lights(cell):
				acting.append(cell)
				result.cost = -floori(lights_type.cost * refund_share)
			elif road == null or not road.is_road() or not grid.is_junction(grid.cell_index(cell)):
				result.reason = "Needs a crossroads"
			elif grid.is_ring(grid.cell_index(cell)):
				result.reason = "Roundabout here"
			else:
				acting.append(cell)
				result.cost = lights_type.cost
		Tool.ROUNDABOUT:
			var problem: String = grid.roundabout_problem(cells[0])
			if problem != "":
				result.reason = problem
			else:
				acting.append(cells[0])
			result.cost = roundabout_type.cost
		Tool.BULLDOZE when underground and water != null:
			# In the underground view the bulldozer only takes pipes.
			for cell: Vector2i in cells:
				if water.has_pipe(cell):
					acting.append(cell)
			result.cost = -acting.size() * floori(pipe_type.cost * refund_share)
			if acting.is_empty():
				result.reason = "No pipe here"
		Tool.BULLDOZE:
			# A drag can cross several cells of one big building: count it once.
			for cell: Vector2i in cells:
				var building: Building = grid.get_building(cell)
				if building != null and not acting.has(building.cell):
					# A roundabout's island goes with any of its ring roads.
					var centre: Vector2i = grid.roundabout_centre_of(cell)
					if centre != building.cell and centre.x >= 0 and not acting.has(centre):
						acting.append(centre)
						result.cost -= _refund(grid.get_building(centre))
					acting.append(building.cell)
					result.cost -= _refund(building)
			if acting.is_empty():
				result.reason = "Nothing here"
		_:
			return result
	if result.reason == "" and not simulation.can_afford(result.cost):
		result.reason = "Not enough money"
	result.valid = result.reason == "" and not acting.is_empty()
	return result


func _apply(cells: Array[Vector2i]) -> void:
	var started: int = Time.get_ticks_usec()
	_apply_plan(cells)
	PerfStats.add("building", PerfStats.since(started))


func _apply_plan(cells: Array[Vector2i]) -> void:
	var plan: Dictionary = _evaluate(cells)
	if not plan.valid:
		if sfx != null:
			sfx.play_error()
		return
	var acting: Array[Vector2i] = plan.cells
	if current_tool == Tool.PIPE:
		if not simulation.spend(plan.cost):
			return
		water.lay_pipe(acting)
	elif current_tool == Tool.BULLDOZE and underground and water != null:
		water.remove_pipe(acting)
		simulation.add_money(-int(plan.cost))
	elif current_tool == Tool.BULLDOZE:
		for cell: Vector2i in acting:
			grid.remove(cell)
		simulation.add_money(-int(plan.cost))
	elif current_tool == Tool.DIRECTION:
		_apply_direction(acting)
		simulation.refresh_traffic()
	elif current_tool == Tool.LIGHTS:
		if not simulation.spend(plan.cost):
			return
		grid.set_lights(acting[0], not grid.has_lights(acting[0]))
	elif current_tool == Tool.ROUNDABOUT:
		if not simulation.spend(plan.cost):
			return
		grid.make_roundabout(acting[0], road_type, roundabout_type)
		simulation.refresh_traffic()
	else:
		if not simulation.spend(plan.cost):
			return
		var type: BuildingType = type_for_tool(current_tool)
		for cell: Vector2i in acting:
			var keep_dir: int = -1
			var keep_lights: bool = false
			if not grid.is_free(cell):
				keep_dir = grid.direction_at(cell)
				keep_lights = grid.has_lights(cell)
				grid.remove(cell)  # Upgrading a road to an avenue.
			grid.place(type, cell, true, _rotation)
			if keep_dir >= 0:
				grid.set_direction(cell, keep_dir)
			if keep_lights:
				grid.set_lights(cell, true)
	if sfx != null:
		sfx.play_thunk()


## Every building type the player can build.
func all_types() -> Array[BuildingType]:
	var types: Array[BuildingType] = []
	for tool: int in Tool.values():
		var type: BuildingType = type_for_tool(tool)
		if type != null:
			types.append(type)
	return types


## The building type a tool places, or null for tools like Bulldoze.
func type_for_tool(tool: Tool) -> BuildingType:
	match tool:
		Tool.ROAD:
			return road_type
		Tool.AVENUE:
			return avenue_type
		Tool.HOME:
			return home_type
		Tool.FACTORY:
			return factory_type
		Tool.OFFICE:
			return office_type
		Tool.PARK:
			return park_type
		Tool.SCHOOL:
			return school_type
		Tool.UNIVERSITY:
			return university_type
		Tool.CITY_HALL:
			return city_hall_type
		Tool.POLICE:
			return police_type
		Tool.FIRE:
			return fire_type
		Tool.APARTMENT:
			return apartment_type
		Tool.WINDMILL:
			return windmill_type
		Tool.COAL_PLANT:
			return coal_plant_type
		Tool.WIRE_TOWER:
			return wire_tower_type
		Tool.WATER_PUMP:
			return water_pump_type
		Tool.SEWAGE_OUTLET:
			return sewage_outlet_type
		Tool.TREATMENT_PLANT:
			return treatment_plant_type
		Tool.PIPE:
			return pipe_type
		Tool.DIRECTION:
			return direction_type
		Tool.LIGHTS:
			return lights_type
		Tool.ROUNDABOUT:
			return roundabout_type
	return null


## Direction tool. A drag sets the road one way in the drag direction (or back
## to two way if it already was). A click cycles two way -> one way -> the
## other way -> two way, along the road.
func _apply_direction(cells: Array[Vector2i]) -> void:
	if cells.size() > 1:
		var step: Vector2i = cells[cells.size() - 1] - cells[0]
		var d: int = 1 if step.x > 0 else 3 if step.x < 0 else 2 if step.y > 0 else 0
		var all_set: bool = cells.all(func(c: Vector2i) -> bool: return grid.direction_at(c) == d)
		for cell: Vector2i in cells:
			grid.set_direction(cell, -1 if all_set else d)
		return
	var cell: Vector2i = cells[0]
	var links: int = grid.road_links[grid.cell_index(cell)]
	var choices: Array[int] = [0, 2]
	if links & 10 and not links & 5:
		choices = [1, 3]
	elif links & 10 and links & 5:
		choices = [0, 1, 2, 3]
	var now: int = grid.direction_at(cell)
	var at: int = choices.find(now)
	grid.set_direction(cell, choices[at + 1] if at < choices.size() - 1 else -1)


## True for the water tools (they show the underground view).
func is_water_tool(tool: Tool) -> bool:
	return tool == Tool.WATER_PUMP or tool == Tool.SEWAGE_OUTLET or tool == Tool.TREATMENT_PLANT \
		or tool == Tool.PIPE


## True for the tools in the Utilities tab (they show the power view).
func is_power_tool(tool: Tool) -> bool:
	return tool == Tool.WINDMILL or tool == Tool.COAL_PLANT or tool == Tool.WIRE_TOWER


func _refund(building: Building) -> int:
	return floori(building.type.cost * refund_share)


# --- Preview ---------------------------------------------------------------

func _update_preview() -> void:
	var tool_type: BuildingType = type_for_tool(current_tool)
	var placing_big: bool = tool_type != null and tool_type.is_multi_cell() and current_tool != Tool.PIPE
	var size: Vector2i = tool_type.footprint(_rotation) if placing_big else Vector2i.ONE
	var anchor: Vector2i = anchor_for(size)
	_outline.visible = _hover_on_map or _dragging
	if _outline.visible:
		_outline.position = grid.area_to_world(anchor, size)
		_outline.scale = Vector3(size.x, 1.0, size.y)

	var show_ghosts: bool = current_tool != Tool.NONE and (_hover_on_map or _dragging)
	var reach: int = simulation.get_reach_radius(tool_type) if tool_type != null and tool_type.kind != BuildingType.Kind.ROAD else 0
	if show_ghosts and reach > 0:
		# Same radius the simulation uses for cover, converted from cells to metres once.
		_reach.show_at(grid.cell_to_world(anchor), reach * grid.cell_size)
	else:
		_reach.hide_ring()
	_front_line.visible = false
	if not show_ghosts:
		_hide_ghosts_from(0)
		_cost_label.visible = false
		return

	var cells: Array[Vector2i] = _selected_cells()
	var plan: Dictionary = _evaluate(cells)
	var acting: Array[Vector2i] = plan.cells
	var ok_material: StandardMaterial3D = _bulldoze_material if current_tool == Tool.BULLDOZE else _ghost_ok_material
	var material: StandardMaterial3D = ok_material if plan.valid else _ghost_bad_material
	# Each box: [anchor cell, size in cells, height in metres].
	var boxes: Array[Array] = []
	if current_tool == Tool.BULLDOZE and underground and water != null:
		for cell: Vector2i in acting:
			boxes.append([cell, Vector2i.ONE, 0.5])
		if acting.is_empty() and not _dragging:
			boxes.append([_hover_cell, Vector2i.ONE, 0.5])
	elif current_tool == Tool.BULLDOZE:
		for cell: Vector2i in cells:
			var building: Building = grid.get_building(cell)
			if building != null:
				if acting.has(building.cell) and not boxes.any(func(b: Array) -> bool: return b[0] == building.cell):
					boxes.append([building.cell, building.footprint, building.target_height() + 0.3])
			elif not _dragging:
				boxes.append([cell, Vector2i.ONE, 0.5])
	elif current_tool == Tool.ROUNDABOUT:
		boxes.append([_hover_cell - Vector2i.ONE, Vector2i(3, 3), 0.4])
	elif tool_type != null and tool_type.kind != BuildingType.Kind.ROAD and current_tool != Tool.PIPE \
			and tool_type.kind != BuildingType.Kind.TRAFFIC:
		boxes.append([anchor, size, _ghost_height(anchor)])
	else:
		for cell: Vector2i in cells:
			# While dragging a road, skip ghosts on taken cells (they won't be built).
			if _dragging and not acting.has(cell):
				continue
			boxes.append([cell, Vector2i.ONE, _ghost_height(cell)])
	for i: int in boxes.size():
		var box: Array = boxes[i]
		var box_size: Vector2i = box[1]
		var height: float = box[2]
		var ghost: MeshInstance3D = _get_ghost(i)
		ghost.material_override = material
		ghost.scale = Vector3(box_size.x * grid.cell_size * 1.02, height, box_size.y * grid.cell_size * 1.02)
		ghost.position = grid.area_to_world(box[0], box_size) + Vector3(0.0, height * 0.5, 0.0)
	_hide_ghosts_from(boxes.size())
	if placing_big:
		_show_front_line(anchor, size)

	var label_box: Array = boxes[boxes.size() - 1] if not boxes.is_empty() else [_hover_cell, Vector2i.ONE, 0.5]
	_cost_label.visible = true
	_cost_label.position = grid.area_to_world(label_box[0], label_box[1]) + Vector3(0.0, float(label_box[2]) + 2.0, 0.0)
	var cost: int = plan.cost
	if not plan.valid and plan.reason != "":
		_cost_label.text = plan.reason
		_cost_label.modulate = Color(1.0, 0.55, 0.5)
	elif cost < 0:
		_cost_label.text = "+%s" % _format_money(-cost)
		_cost_label.modulate = Color(0.7, 1.0, 0.7)
	else:
		_cost_label.text = "-%s" % _format_money(cost)
		_cost_label.modulate = Color.WHITE


## A thin white bar along the front edge of a big building's ghost, so the
## player can see which way it will face.
func _show_front_line(anchor: Vector2i, size: Vector2i) -> void:
	var angle: float = CityGrid.facing_for_rotation(_rotation)
	var forward := Vector3(sin(angle), 0.0, cos(angle))
	var half := Vector2(size.x * grid.cell_size * 0.5, size.y * grid.cell_size * 0.5)
	var along_x: bool = absf(forward.z) > 0.5  # The front edge runs along x.
	var depth: float = half.y if along_x else half.x
	_front_line.visible = true
	# Just outside the ghost, so the see-through box doesn't wash it out.
	_front_line.scale = Vector3(half.x * 2.0 if along_x else FRONT_LINE_WIDTH, 0.25,
		FRONT_LINE_WIDTH if along_x else half.y * 2.0)
	_front_line.position = grid.area_to_world(anchor, size) + forward * (depth + FRONT_LINE_WIDTH * 0.5 + 0.1) \
		+ Vector3(0.0, 0.2, 0.0)


func _ghost_height(cell: Vector2i) -> float:
	if current_tool == Tool.BULLDOZE:
		var building: Building = grid.get_building(cell)
		return (building.target_height() if building != null else 0.2) + 0.3
	if current_tool == Tool.ROAD or current_tool == Tool.AVENUE:
		return Building.ROAD_HEIGHT + 0.08
	if current_tool == Tool.PIPE or current_tool == Tool.DIRECTION:
		return 0.4
	if current_tool == Tool.LIGHTS:
		return 3.0
	if current_tool == Tool.PARK:
		return 1.0
	var type: BuildingType = type_for_tool(current_tool)
	if type != null and (type.kind >= BuildingType.Kind.SCHOOL or type.is_multi_cell()):
		return Building.LEVEL_HEIGHT * type.height_levels
	return Building.LEVEL_HEIGHT


func _get_ghost(index: int) -> MeshInstance3D:
	while _ghosts.size() <= index:
		var ghost := MeshInstance3D.new()
		ghost.mesh = _ghost_mesh
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ghost)
		_ghosts.append(ghost)
	_ghosts[index].visible = true
	return _ghosts[index]


func _hide_ghosts_from(index: int) -> void:
	for i: int in range(index, _ghosts.size()):
		_ghosts[i].visible = false


static func _format_money(amount: int) -> String:
	return "$" + String.num_int64(amount).replace("-", "")


func _make_ghost_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


## A white square outline the size of one cell, drawn with lines.
func _make_outline_mesh(size: float) -> ArrayMesh:
	var h: float = size * 0.5
	var y: float = 0.08
	var corners: Array[Vector3] = [
		Vector3(-h, y, -h), Vector3(h, y, -h), Vector3(h, y, h), Vector3(-h, y, h)]
	var lines := PackedVector3Array()
	for i: int in 4:
		lines.append(corners[i])
		lines.append(corners[(i + 1) % 4])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = lines
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.WHITE
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.no_depth_test = true
	mesh.surface_set_material(0, material)
	return mesh
