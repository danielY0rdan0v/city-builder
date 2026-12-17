class_name CameraRig
extends Node3D
## Strategy-style camera: pan with WASD or the screen edge, zoom with the
## mouse wheel, and turn the view 90° with Q / E.
##
## How it works: this node (the "rig") sits on the ground and is the point the
## camera looks at. The Camera3D child hangs above and behind it. Panning moves
## the rig, rotating turns the rig, and zooming changes how high the camera hangs.

## Lowest and highest camera height in metres.
@export var min_height: float = 20.0
@export var max_height: float = 120.0
## Height the game starts at.
@export var start_height: float = 60.0
## How much one wheel click changes the height (as a share of the current height).
@export var zoom_step: float = 0.12
## Pan speed in metres per second, per metre of height. Higher up = faster pan.
@export var pan_speed_per_height: float = 1.0
## Distance in pixels from the window edge that starts edge panning.
@export var edge_margin: float = 8.0
@export var edge_pan_enabled: bool = true
## Camera tilt, in degrees below the horizon.
@export_range(20.0, 89.0) var pitch_degrees: float = 55.0
## The rig is kept inside this square on the ground (the 256 × 256 map of 4 m cells).
@export var map_size: float = 1024.0
## The camera jumps to the start plot when a game starts or loads.
@export var plots: LandPlots

@onready var _camera: Camera3D = $Camera3D

var _height: float
var _target_height: float
var _target_yaw: float


func _ready() -> void:
	_height = clampf(start_height, min_height, max_height)
	_target_height = _height
	_target_yaw = rotation.y
	_update_camera_offset()
	if plots != null:
		plots.reset.connect(_on_plots_reset)
		if not plots.owned.is_empty():
			_on_plots_reset()


## Moves the view straight to a point on the ground.
func focus(world_position: Vector3) -> void:
	position = Vector3(clampf(world_position.x, 0.0, map_size), 0.0, clampf(world_position.z, 0.0, map_size))


func _on_plots_reset() -> void:
	focus(plots.plot_center(plots.start_plot, map_size / plots.world.world_size))


func _unhandled_input(event: InputEvent) -> void:
	# Mouse wheel zoom. Using _unhandled_input means the HUD gets the wheel first.
	if event is InputEventMouseButton and event.pressed:
		var mouse_event: InputEventMouseButton = event
		if mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_height = clampf(_target_height * (1.0 - zoom_step), min_height, max_height)
		elif mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_height = clampf(_target_height * (1.0 + zoom_step), min_height, max_height)
	elif event.is_action_pressed("rotate_left"):
		_target_yaw += PI / 2.0
	elif event.is_action_pressed("rotate_right"):
		_target_yaw -= PI / 2.0


func _process(delta: float) -> void:
	_pan(delta)
	# Smooth zoom and rotation: move a fixed share of the remaining distance
	# each frame. With these numbers it settles in about 0.15 s.
	var weight: float = 1.0 - exp(-delta * 20.0)
	_height = lerpf(_height, _target_height, weight)
	rotation.y = lerp_angle(rotation.y, _target_yaw, weight)
	_update_camera_offset()


func _pan(delta: float) -> void:
	# x = right, y = forward (away from the camera).
	var input := Vector2(
		Input.get_axis("pan_left", "pan_right"),
		Input.get_axis("pan_down", "pan_up"))
	if edge_pan_enabled and input == Vector2.ZERO:
		input = _edge_pan_input()
	if input == Vector2.ZERO:
		return
	input = input.limit_length(1.0)

	# Turn "right" and "forward" into ground directions that follow the rig's rotation.
	var right: Vector3 = global_basis.x
	var forward: Vector3 = -global_basis.z
	right.y = 0.0
	forward.y = 0.0
	var move: Vector3 = (right.normalized() * input.x + forward.normalized() * input.y)
	position += move * pan_speed_per_height * _height * delta
	position.x = clampf(position.x, 0.0, map_size)
	position.z = clampf(position.z, 0.0, map_size)


func _edge_pan_input() -> Vector2:
	# Only edge-pan while the mouse is really inside the game window.
	if not get_window().has_focus():
		return Vector2.ZERO
	var viewport: Viewport = get_viewport()
	var size: Vector2 = viewport.get_visible_rect().size
	var mouse: Vector2 = viewport.get_mouse_position()
	if mouse.x < 0.0 or mouse.y < 0.0 or mouse.x > size.x or mouse.y > size.y:
		return Vector2.ZERO
	var result := Vector2.ZERO
	if mouse.x <= edge_margin:
		result.x = -1.0
	elif mouse.x >= size.x - edge_margin:
		result.x = 1.0
	if mouse.y <= edge_margin:
		result.y = 1.0
	elif mouse.y >= size.y - edge_margin:
		result.y = -1.0
	return result


func _update_camera_offset() -> void:
	# Place the camera above and behind the rig, then aim it at the rig.
	var pitch: float = deg_to_rad(pitch_degrees)
	var back: float = _height / tan(pitch)
	_camera.position = Vector3(0.0, _height, back)
	_camera.rotation = Vector3(-pitch, 0.0, 0.0)
