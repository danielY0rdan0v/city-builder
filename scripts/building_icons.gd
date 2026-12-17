class_name BuildingIcons
extends Node
## Takes a picture of each building's 3D model once, at startup, for the build
## menu cards. Each picture is drawn in a SubViewport (an off-screen mini
## screen with its own little 3D world), copied into an image and kept, then
## the SubViewport is freed. One building per frame, so the game never hitches.
##
## The model comes from the same BuildingModels.parts_for() and CityRenderer
## code the city uses, so a picture always matches what gets built.

## Sent once every picture is ready. Keys are BuildingType resource paths.
signal icons_ready(icons: Dictionary)

## Picture size in pixels. A bit above the 100 px the card shows, so it stays sharp.
@export var icon_size: int = 128
## How far the camera looks down, in degrees.
@export_range(10.0, 80.0) var camera_pitch: float = 35.0
## Turn around the model, in degrees, so two sides show.
@export_range(0.0, 360.0) var camera_yaw: float = 45.0

## BuildingType resource path -> Texture2D
var icons: Dictionary = {}


## Renders every type, one per frame, then sends icons_ready.
func render_all(types: Array[BuildingType]) -> void:
	for type: BuildingType in types:
		var texture: Texture2D = await _render(type)
		if texture != null:
			icons[type.resource_path] = texture
		await get_tree().process_frame
	icons_ready.emit(icons)


func _render(type: BuildingType) -> Texture2D:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(icon_size, icon_size)
	viewport.transparent_bg = true
	# Its own 3D world, so the picture never shows the city or its sun.
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)

	var renderer := CityRenderer.new()
	viewport.add_child(renderer)
	var building := Building.new()
	viewport.add_child(building)
	# Roads show as a straight north-south piece.
	building.road_mask = 1 | 4
	building.setup(type, Vector2i.ZERO, renderer, 0.0)
	if building.parts.is_empty():
		push_warning("BuildingIcons: %s has no model, the card keeps its placeholder." % type.display_name)
		viewport.queue_free()
		return null
	building.show_in_world(false)

	var height: float = maxf(BuildingModels.model_height(building.parts), 0.3)
	# Big buildings span several 4 m cells.
	var half := Vector2(type.size) * 2.0
	var bounds := AABB(Vector3(-half.x, 0.0, -half.y), Vector3(half.x * 2.0, height, half.y * 2.0))
	viewport.add_child(_make_camera(bounds))
	viewport.add_child(_make_light())
	viewport.add_child(_make_environment())

	# Wait until the SubViewport has really drawn (verified name in Godot 4.8:
	# RenderingServer.frame_post_draw), then copy the picture out.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	viewport.queue_free()
	if image == null or image.is_empty():
		# Happens with the headless (no screen) test runner, which draws nothing.
		return null
	return ImageTexture.create_from_image(image)


## An orthographic camera (no perspective, like a technical drawing) angled
## down at the model, zoomed so the whole bounding box fills the picture.
func _make_camera(bounds: AABB) -> Camera3D:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var basis := Basis.from_euler(Vector3(deg_to_rad(-camera_pitch), deg_to_rad(camera_yaw), 0.0))
	var centre: Vector3 = bounds.get_center()
	camera.transform = Transform3D(basis, centre + basis.z * 30.0)
	# Measure the box as the camera sees it: its corners along the camera's
	# right and up directions.
	var right_extent: float = 0.0
	var up_extent: float = 0.0
	for i: int in 8:
		var corner: Vector3 = bounds.get_endpoint(i) - centre
		right_extent = maxf(right_extent, absf(corner.dot(basis.x)))
		up_extent = maxf(up_extent, absf(corner.dot(basis.y)))
	# camera.size is the visible height in metres; the picture is square.
	camera.size = maxf(right_extent, up_extent) * 2.0 * 1.06
	camera.near = 0.1
	camera.far = 80.0
	return camera


func _make_light() -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	light.light_energy = 1.1
	return light


func _make_environment() -> WorldEnvironment:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	return world_environment
