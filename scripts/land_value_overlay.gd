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
## 256 ready-made colours (RGBA bytes) for land values 0 to 1.
var _palette := PackedByteArray()
## True when land value changed while the overlay was hidden; the picture is
## then redrawn the next time it shows, which keeps busy months cheap.
var _stale: bool = false


func _ready() -> void:
	# The terrain mesh is rebuilt when the world changes, so the material sits
	# on this node (material_override) rather than on the mesh.
	_material = material_override as ShaderMaterial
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
	if target > 0.0 and _stale:
		_redraw(simulation.land_value)
	if _strength_tween != null:
		_strength_tween.kill()
	_strength_tween = create_tween()
	_strength_tween.tween_method(
		func(v: float) -> void: _material.set_shader_parameter("overlay_strength", v),
		_material.get_shader_parameter("overlay_strength"), target, 0.25)


func _on_land_value_changed(values: PackedFloat32Array) -> void:
	if not is_showing() and _material.get_shader_parameter("overlay_strength") == 0.0:
		_stale = true
		return
	_redraw(values)


func _redraw(values: PackedFloat32Array) -> void:
	_stale = false
	# Filling the bytes and making the image in one call is about 20x faster
	# than 65,536 set_pixel calls on the 256 x 256 map.
	var size: int = simulation.grid.grid_size
	if values.size() != size * size:
		return
	if _palette.is_empty():
		for step: int in 256:
			var pc: Color = value_to_color(step / 255.0)
			_palette.append_array([pc.r8, pc.g8, pc.b8, 255])
	var bytes := PackedByteArray()
	bytes.resize(size * size * 4)
	for i: int in values.size():
		var p: int = clampi(int(values[i] * 255.0), 0, 255) * 4
		var o: int = i * 4
		bytes[o] = _palette[p]
		bytes[o + 1] = _palette[p + 1]
		bytes[o + 2] = _palette[p + 2]
		bytes[o + 3] = 255
	_image.set_data(size, size, false, Image.FORMAT_RGBA8, bytes)
	_texture.update(_image)


static func value_to_color(value: float) -> Color:
	if value < 0.5:
		return LOW.lerp(MID, value / 0.5)
	return MID.lerp(HIGH, (value - 0.5) / 0.5)
