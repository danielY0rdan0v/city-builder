class_name PowerView
extends Node3D
## The P view: tints buildings blue (powered), red (no power) or yellow (power
## plants and wire towers), and draws a line from each wire tower to what it
## links. It also shows while a Utilities tool is picked. Like the happiness
## view it uses each building's tint_override, so it costs no extra draw calls.

signal toggled(shown: bool)

@export var power: PowerGrid
@export var grid: CityGrid
@export var builder: Builder
## Turned off when the power view opens (both colour the same buildings).
@export var happiness_view: HappinessView

@export var powered_color: Color = Color("#4aa3ff")
@export var unpowered_color: Color = Color("#e04a3a")
@export var plant_color: Color = Color("#ffd23f")
@export var line_color: Color = Color(1.0, 0.95, 0.6)

var shown_by_player: bool = false
var _showing: bool = false
var _lines: MeshInstance3D
var _line_mesh: ImmediateMesh
var _line_material: StandardMaterial3D


func _ready() -> void:
	_line_mesh = ImmediateMesh.new()
	_lines = MeshInstance3D.new()
	_lines.mesh = _line_mesh
	_lines.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lines.visible = false
	add_child(_lines)
	_line_material = StandardMaterial3D.new()
	_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line_material.albedo_color = line_color
	power.power_changed.connect(func(_w: int, _p: int, _u: int) -> void:
		if _showing:
			_paint())
	builder.tool_changed.connect(func(_tool: Builder.Tool) -> void: _update())
	if happiness_view != null:
		happiness_view.toggled.connect(_on_happiness_toggled)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_power_view"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	shown_by_player = not shown_by_player
	toggled.emit(shown_by_player)
	_update()


func is_showing() -> bool:
	return shown_by_player or builder.is_power_tool(builder.current_tool)


func _update() -> void:
	var want: bool = is_showing()
	if want:
		if happiness_view != null and happiness_view.shown:
			happiness_view.toggle()
		_paint()
	elif _showing:
		_clear()
	_showing = want


func _on_happiness_toggled(happy_shown: bool) -> void:
	if not happy_shown or not _showing:
		return
	# The happiness view paints homes after this, so only drop our own state.
	if shown_by_player:
		shown_by_player = false
		toggled.emit(false)
	_clear()
	_showing = false


## Colour for one building in the view.
func color_for(building: Building) -> Color:
	if building.type.kind == BuildingType.Kind.POWER:
		return plant_color
	return powered_color if building.powered else unpowered_color


func _paint() -> void:
	for building: Building in grid.get_all_buildings():
		if building.type.carries_power():
			building.tint_override = color_for(building)
	_line_mesh.clear_surfaces()
	if not power.tower_links.is_empty():
		_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES, _line_material)
		for pair: Array in power.tower_links:
			for b: Building in pair:
				_line_mesh.surface_add_vertex(b.position + Vector3(0.0, _wire_height(b), 0.0))
		_line_mesh.surface_end()
	_lines.visible = true


func _wire_height(building: Building) -> float:
	if building.type.kind == BuildingType.Kind.POWER and building.type.power_output == 0:
		return 5.9  # The top arm of a wire tower.
	return 2.0


func _clear() -> void:
	for building: Building in grid.get_all_buildings():
		if building.type.carries_power():
			building.tint_override = Color(0, 0, 0, 0)
	_lines.visible = false
