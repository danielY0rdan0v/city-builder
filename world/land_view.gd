class_name LandView
extends Node3D
## The Land view (K): a see-through tile over every plot the city does not own,
## yellow when it can be bought (with its price), red when it waits for a
## milestone, grey when it is too far. Clicking a plot asks the HUD to open the
## buy panel.

## Sent when the view is turned on or off.
signal toggled(shown: bool)

@export var plots: LandPlots
@export var grid: CityGrid
@export var builder: Builder
@export var bank: Bank

const BUYABLE := Color(1.0, 0.85, 0.3, 0.3)
const LOCKED := Color(0.9, 0.3, 0.25, 0.3)
const FAR := Color(0.35, 0.35, 0.38, 0.45)
## Seconds the tiles take to fade in or out.
const FADE_TIME: float = 0.2

var shown: bool = false
var _tiles: Array[MeshInstance3D] = []
var _labels: Array[Label3D] = []
var _materials: Array[StandardMaterial3D] = []
var _fade: float = 0.0
var _fade_tween: Tween


func _ready() -> void:
	visible = false
	plots.changed.connect(refresh)
	plots.world.world_changed.connect(_build)
	if bank != null:
		bank.milestone_reached.connect(func(_d: MilestoneData, _i: int) -> void: refresh())
	builder.tool_changed.connect(_on_tool_changed)
	_build()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_land_view"):
		toggle()
		get_viewport().set_input_as_handled()
	elif shown and event.is_action_pressed("cancel"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	set_shown(not shown)


func set_shown(value: bool) -> void:
	if value == shown:
		return
	shown = value
	if shown:
		builder.set_tool(Builder.Tool.NONE)
		refresh()
		visible = true
	if _fade_tween != null:
		_fade_tween.kill()
	_fade_tween = create_tween()
	_fade_tween.tween_method(_set_fade, _fade, 1.0 if shown else 0.0, FADE_TIME)
	if not shown:
		_fade_tween.tween_callback(func() -> void: visible = false)
	toggled.emit(shown)


## Updates every tile's colour and label (after a purchase, milestone or load).
func refresh() -> void:
	if _tiles.is_empty():
		return
	var n: int = plots.plots_per_side()
	for py: int in n:
		for px: int in n:
			var plot := Vector2i(px, py)
			var i: int = plots.plot_index(plot)
			var state: LandPlots.State = plots.state_of(plot)
			_tiles[i].visible = state != LandPlots.State.OWNED
			_labels[i].visible = state != LandPlots.State.OWNED
			match state:
				LandPlots.State.BUYABLE:
					_materials[i].set_meta("base", BUYABLE)
					_labels[i].text = "$%s" % Hud._group_digits(plots.price())
				LandPlots.State.LOCKED:
					_materials[i].set_meta("base", LOCKED)
					_labels[i].text = "Needs %s" % plots.milestone_name(plots.required_milestone(plot))
				_:
					_materials[i].set_meta("base", FAR)
					_labels[i].text = ""
	_set_fade(_fade)


func _on_tool_changed(tool: Builder.Tool) -> void:
	if tool != Builder.Tool.NONE and shown:
		set_shown(false)


func _set_fade(value: float) -> void:
	_fade = value
	for material: StandardMaterial3D in _materials:
		var base: Color = material.get_meta("base", FAR)
		material.albedo_color = Color(base.r, base.g, base.b, base.a * value)
	for label: Label3D in _labels:
		label.modulate.a = value
		label.outline_modulate.a = value


func _build() -> void:
	for child: Node in get_children():
		child.queue_free()
	_tiles.clear()
	_labels.clear()
	_materials.clear()
	var n: int = plots.plots_per_side()
	var span: float = plots.plot_cells * grid.cell_size
	for py: int in n:
		for px: int in n:
			var plot := Vector2i(px, py)
			# Just above the highest step in the plot, so no hill pokes through.
			var top: int = 0
			for z: int in range(py * plots.plot_cells, (py + 1) * plots.plot_cells, 2):
				for x: int in range(px * plots.plot_cells, (px + 1) * plots.plot_cells, 2):
					top = maxi(top, plots.world.height_at(Vector2i(x, z)))
			var centre: Vector3 = plots.plot_center(plot, grid.cell_size)
			var height: float = (top + 1) * plots.world.step_height + 0.3
			var tile := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(span - 2.0, span - 2.0)
			var material := StandardMaterial3D.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.set_meta("base", FAR)
			plane.material = material
			tile.mesh = plane
			tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			tile.position = centre + Vector3(0.0, height, 0.0)
			add_child(tile)
			var label := Label3D.new()
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.fixed_size = true
			label.pixel_size = 0.0015
			label.font_size = 48
			label.outline_size = 12
			label.no_depth_test = true
			label.position = centre + Vector3(0.0, height + 2.0, 0.0)
			add_child(label)
			_tiles.append(tile)
			_labels.append(label)
			_materials.append(material)
	refresh()
