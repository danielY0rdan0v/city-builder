class_name Builder
extends Node3D
## The player's build tool. Turns the mouse into a grid cell, shows the outline
## and ghost preview, checks the rules, charges money and places or removes things.

signal tool_changed(tool: Tool)

enum Tool { NONE, ROAD, HOME, FACTORY, OFFICE, BULLDOZE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, AVENUE }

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

@export_group("Rules")
## Share of the cost you get back when you bulldoze something.
@export_range(0.0, 1.0) var refund_share: float = 0.5

const GHOST_OK := Color(0.3, 1.0, 0.4, 0.5)
const GHOST_BAD := Color(1.0, 0.25, 0.2, 0.5)
const BULLDOZE_COLOR := Color(1.0, 0.45, 0.1, 0.5)

var current_tool: Tool = Tool.NONE

var _hover_cell: Vector2i = Vector2i(-1, -1)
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
var _range_disc: MeshInstance3D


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

	# A see-through disc that shows how far a school reaches.
	_range_disc = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.05
	disc.radial_segments = 48
	disc.material = _make_ghost_material(Color(1.0, 0.85, 0.4, 0.18))
	_range_disc.mesh = disc
	_range_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range_disc.visible = false
	add_child(_range_disc)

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
	_update_hover(get_viewport().get_mouse_position())
	_update_preview()


func _cancel() -> void:
	if _dragging:
		_dragging = false
	else:
		set_tool(Tool.NONE)


func _on_left_pressed() -> void:
	if current_tool == Tool.NONE or not _hover_on_map:
		return
	if current_tool == Tool.ROAD or current_tool == Tool.AVENUE or current_tool == Tool.BULLDOZE:
		# Roads (and bulldozing) can be dragged; the work happens on release.
		_dragging = true
		_drag_start = _hover_cell
	else:
		_apply(_selected_cells())


# --- Mouse to grid ---------------------------------------------------------

func _update_hover(screen_position: Vector2) -> void:
	var origin: Vector3 = camera.project_ray_origin(screen_position)
	var direction: Vector3 = camera.project_ray_normal(screen_position)
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(origin, direction)
	if hit == null:
		# The ray points away from the ground (for example above the horizon).
		_hover_on_map = false
		return
	var cell: Vector2i = grid.world_to_cell(hit)
	_hover_on_map = grid.is_in_bounds(cell)
	if _hover_on_map:
		_hover_cell = cell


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
			for cell: Vector2i in cells:
				if grid.is_free(cell):
					acting.append(cell)
			result.cost = acting.size() * road_type.cost
			if acting.is_empty():
				result.reason = "Taken"
		Tool.AVENUE:
			# Empty cells get a new avenue; small roads are upgraded for the difference.
			var cost: int = 0
			for cell: Vector2i in cells:
				var existing: Building = grid.get_building(cell)
				if grid.is_free(cell):
					acting.append(cell)
					cost += avenue_type.cost
				elif existing != null and existing.type == road_type:
					acting.append(cell)
					cost += avenue_type.cost - road_type.cost
			result.cost = cost
			if acting.is_empty():
				result.reason = "Taken"
		Tool.HOME, Tool.FACTORY, Tool.OFFICE, Tool.PARK, Tool.SCHOOL, Tool.UNIVERSITY, \
				Tool.CITY_HALL, Tool.POLICE, Tool.FIRE:
			var cell: Vector2i = cells[0]
			var locked: String = simulation.unlock_problem(type_for_tool(current_tool))
			if locked != "":
				result.reason = locked
			elif not grid.is_free(cell):
				result.reason = "Taken"
			elif type_for_tool(current_tool).needs_road and not grid.touches_road(cell):
				result.reason = "Needs a road"
			else:
				acting.append(cell)
			result.cost = type_for_tool(current_tool).cost
		Tool.BULLDOZE:
			for cell: Vector2i in cells:
				var building: Building = grid.get_building(cell)
				if building != null:
					acting.append(cell)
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
	var plan: Dictionary = _evaluate(cells)
	if not plan.valid:
		if sfx != null:
			sfx.play_error()
		return
	var acting: Array[Vector2i] = plan.cells
	if current_tool == Tool.BULLDOZE:
		for cell: Vector2i in acting:
			grid.remove(cell)
		simulation.add_money(-int(plan.cost))
	else:
		if not simulation.spend(plan.cost):
			return
		var type: BuildingType = type_for_tool(current_tool)
		for cell: Vector2i in acting:
			if not grid.is_free(cell):
				grid.remove(cell)  # Upgrading a road to an avenue.
			grid.place(type, cell)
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
	return null


func _refund(building: Building) -> int:
	return floori(building.type.cost * refund_share)


# --- Preview ---------------------------------------------------------------

func _update_preview() -> void:
	_outline.visible = _hover_on_map or _dragging
	if _outline.visible:
		_outline.position = grid.cell_to_world(_hover_cell)

	var show_ghosts: bool = current_tool != Tool.NONE and (_hover_on_map or _dragging)
	var tool_type: BuildingType = type_for_tool(current_tool)
	_range_disc.visible = show_ghosts and tool_type != null and tool_type.service_radius > 0
	if _range_disc.visible:
		var radius: float = (tool_type.service_radius + 0.5) * grid.cell_size
		_range_disc.scale = Vector3(radius, 1.0, radius)
		_range_disc.position = grid.cell_to_world(_hover_cell) + Vector3(0.0, 0.1, 0.0)
	if not show_ghosts:
		_hide_ghosts_from(0)
		_cost_label.visible = false
		return

	var cells: Array[Vector2i] = _selected_cells()
	var plan: Dictionary = _evaluate(cells)
	var acting: Array[Vector2i] = plan.cells
	var ok_material: StandardMaterial3D = _bulldoze_material if current_tool == Tool.BULLDOZE else _ghost_ok_material
	var used: int = 0
	for cell: Vector2i in cells:
		var will_act: bool = acting.has(cell)
		# While dragging a road, skip ghosts on taken cells (they won't be built).
		if _dragging and not will_act:
			continue
		var ghost: MeshInstance3D = _get_ghost(used)
		used += 1
		ghost.material_override = ok_material if plan.valid else _ghost_bad_material
		var size: float = grid.cell_size
		var height: float = _ghost_height(cell)
		ghost.scale = Vector3(size * 1.02, height, size * 1.02)
		ghost.position = grid.cell_to_world(cell) + Vector3(0.0, height * 0.5, 0.0)
	_hide_ghosts_from(used)

	var last_cell: Vector2i = cells[cells.size() - 1]
	_cost_label.visible = true
	_cost_label.position = grid.cell_to_world(last_cell) + Vector3(0.0, _ghost_height(last_cell) + 2.0, 0.0)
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


func _ghost_height(cell: Vector2i) -> float:
	if current_tool == Tool.BULLDOZE:
		var building: Building = grid.get_building(cell)
		return (building.target_height() if building != null else 0.2) + 0.3
	if current_tool == Tool.ROAD or current_tool == Tool.AVENUE:
		return Building.ROAD_HEIGHT + 0.08
	if current_tool == Tool.PARK:
		return 1.0
	var type: BuildingType = type_for_tool(current_tool)
	if type != null and type.kind >= BuildingType.Kind.SCHOOL:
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
