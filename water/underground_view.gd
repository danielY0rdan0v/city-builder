class_name UndergroundView
extends Node3D
## The U view: shows the pipes as dark blue bars and colours buildings by
## water and sewage (blue fine, orange no sewage, red no water, purple dirty
## water, cyan for pumps, outlets and treatment plants). It also shows while a
## water tool is picked, and tells the Builder so bulldozing takes pipes.
## Buildings are tinted through tint_override, like the other views.

signal toggled(shown: bool)

@export var water: WaterSystem
@export var grid: CityGrid
@export var builder: Builder
## Views that colour the same buildings; they are turned off when this opens.
@export var happiness_view: HappinessView
@export var power_view: PowerView

@export var ok_color: Color = Color("#4aa3ff")
@export var no_sewage_color: Color = Color("#f2a03a")
@export var no_water_color: Color = Color("#e04a3a")
@export var dirty_color: Color = Color("#a05ad8")
@export var facility_color: Color = Color("#3fd2e0")
## Buildings that use no water fade to this.
@export var other_color: Color = Color(0.85, 0.85, 0.85)
@export var pipe_color: Color = Color("#1f4e9a")
## Pipe bar width and height in metres.
@export_range(0.1, 4.0, 0.05) var pipe_width: float = 0.7
@export_range(0.05, 2.0, 0.05) var pipe_height: float = 0.25

var shown_by_player: bool = false
var _showing: bool = false
var _pipes: MultiMeshInstance3D


func _ready() -> void:
	_pipes = MultiMeshInstance3D.new()
	_pipes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bar := BoxMesh.new()
	bar.size = Vector3.ONE
	var material := StandardMaterial3D.new()
	material.albedo_color = pipe_color
	material.emission_enabled = true
	material.emission = pipe_color * 0.6
	bar.material = material
	_pipes.multimesh = MultiMesh.new()
	_pipes.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_pipes.multimesh.mesh = bar
	_pipes.visible = false
	add_child(_pipes)
	water.pipes_changed.connect(func() -> void:
		if _showing:
			_draw_pipes())
	water.water_changed.connect(func(_a: int, _b: int, _c: int, _d: int) -> void:
		if _showing:
			_paint())
	builder.tool_changed.connect(func(_tool: Builder.Tool) -> void: _update())
	if happiness_view != null:
		happiness_view.toggled.connect(func(on: bool) -> void:
			if on and _showing:
				_hide_for_other_view())
	if power_view != null:
		power_view.toggled.connect(func(on: bool) -> void:
			if on and _showing:
				_hide_for_other_view())


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_underground_view"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	shown_by_player = not shown_by_player
	toggled.emit(shown_by_player)
	_update()


func is_showing() -> bool:
	return shown_by_player or builder.is_water_tool(builder.current_tool)


func _update() -> void:
	var want: bool = is_showing()
	builder.underground = want
	if want:
		if happiness_view != null and happiness_view.shown:
			happiness_view.toggle()
		if power_view != null and power_view.shown_by_player:
			power_view.toggle()
		_paint()
		_draw_pipes()
	elif _showing:
		_clear()
	_showing = want


## Another view opened: drop ours without wiping the colours it paints next.
func _hide_for_other_view() -> void:
	if shown_by_player:
		shown_by_player = false
		toggled.emit(false)
	_showing = false
	builder.underground = false
	_pipes.visible = false


func color_for(building: Building) -> Color:
	if building.type.kind == BuildingType.Kind.WATER:
		return facility_color
	if water.use_of(building) <= 0:
		return other_color
	if not building.has_water:
		return no_water_color
	if building.dirty_water:
		return dirty_color
	if not building.has_sewage:
		return no_sewage_color
	return ok_color


func _paint() -> void:
	for building: Building in grid.get_all_buildings():
		if not building.is_road():
			building.tint_override = color_for(building)


func _draw_pipes() -> void:
	var cells: PackedInt32Array = water.pipe_cells()
	var size: int = grid.grid_size
	var cell_size: float = grid.cell_size
	var mm: MultiMesh = _pipes.multimesh
	# One bar per pipe cell plus one per joint to the east or south neighbour,
	# so straight runs look like one pipe.
	var bars: Array[Transform3D] = []
	for i: int in cells:
		var cell := Vector2i(i % size, i / size)
		var centre: Vector3 = grid.cell_to_world(cell) + Vector3(0.0, 0.3 + pipe_height * 0.5, 0.0)
		bars.append(Transform3D(Basis.from_scale(Vector3(pipe_width * 1.6, pipe_height * 1.4, pipe_width * 1.6)), centre))
		if cell.x + 1 < size and water.pipes[i + 1] == 1:
			bars.append(Transform3D(Basis.from_scale(Vector3(cell_size, pipe_height, pipe_width)),
				centre + Vector3(cell_size * 0.5, 0.0, 0.0)))
		if cell.y + 1 < size and water.pipes[i + size] == 1:
			bars.append(Transform3D(Basis.from_scale(Vector3(pipe_width, pipe_height, cell_size)),
				centre + Vector3(0.0, 0.0, cell_size * 0.5)))
	mm.instance_count = bars.size()
	for k: int in bars.size():
		mm.set_instance_transform(k, bars[k])
	_pipes.visible = true


func _clear() -> void:
	for building: Building in grid.get_all_buildings():
		if not building.is_road():
			building.tint_override = Color(0, 0, 0, 0)
	_pipes.visible = false
