class_name LandValueOverlay
extends MeshInstance3D
## Colours the ground by land value: red = low, yellow = medium, blue = high.
## Toggle it with L or the HUD button. It also shows while the Park tool is out.

## Sent when the player turns the overlay on or off.
signal toggled(shown: bool)

@export var simulation: Simulation
@export var builder: Builder

const LOW := Color(0.85, 0.22, 0.18)
const MID := Color(0.95, 0.85, 0.3)
const HIGH := Color(0.2, 0.55, 0.95)

var shown_by_player: bool = false
var _image: Image
var _texture: ImageTexture
var _material: ShaderMaterial
var _strength_tween: Tween


func _ready() -> void:
	var plane: PlaneMesh = mesh
	_material = plane.material
	var size: int = simulation.grid.grid_size
	_image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	_texture = ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("overlay_texture", _texture)
	_material.set_shader_parameter("overlay_strength", 0.0)
	_material.set_shader_parameter("map_size", size * simulation.grid.cell_size)
	simulation.land_value_changed.connect(_on_land_value_changed)
	builder.tool_changed.connect(func(_tool: Builder.Tool) -> void: _refresh_visibility())
	if not simulation.land_value.is_empty():
		_on_land_value_changed(simulation.land_value)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_overlay"):
		toggle()


func toggle() -> void:
	shown_by_player = not shown_by_player
	toggled.emit(shown_by_player)
	_refresh_visibility()


func is_showing() -> bool:
	return shown_by_player or builder.current_tool == Builder.Tool.PARK


func _refresh_visibility() -> void:
	var target: float = 1.0 if is_showing() else 0.0
	if _strength_tween != null:
		_strength_tween.kill()
	_strength_tween = create_tween()
	_strength_tween.tween_method(
		func(v: float) -> void: _material.set_shader_parameter("overlay_strength", v),
		_material.get_shader_parameter("overlay_strength"), target, 0.25)


func _on_land_value_changed(values: PackedFloat32Array) -> void:
	var size: int = simulation.grid.grid_size
	for y: int in size:
		for x: int in size:
			_image.set_pixel(x, y, value_to_color(values[y * size + x]))
	_texture.update(_image)


static func value_to_color(value: float) -> Color:
	if value < 0.5:
		return LOW.lerp(MID, value / 0.5)
	return MID.lerp(HIGH, (value - 0.5) / 0.5)
