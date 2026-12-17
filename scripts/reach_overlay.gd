class_name ReachOverlay
extends Node3D
## A thin see-through ring on the ground that shows how far a park, school,
## police or fire station will reach. Homes whose centre is inside the ring
## are covered. The Builder moves it with the mouse while placing.

## Ring colour: white at 40% alpha.
@export var color: Color = Color(1.0, 1.0, 1.0, 0.4)
## Width of the ring in metres.
@export var thickness: float = 0.15
## Height above the ground, so it never flickers against it.
@export var lift: float = 0.05

var _ring: MeshInstance3D
var _torus: TorusMesh
var _radius: float = -1.0


func _ready() -> void:
	_torus = TorusMesh.new()  # lies flat (around the Y axis) by default
	_torus.rings = 96
	_torus.ring_segments = 4
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.no_depth_test = false
	_torus.material = material
	_ring = MeshInstance3D.new()
	_ring.mesh = _torus
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)
	visible = false


## Shows the ring around `centre` (a point on the ground) with `radius` metres.
func show_at(centre: Vector3, radius: float) -> void:
	if not is_equal_approx(radius, _radius):
		# Rebuild only when the radius changes, so the ring stays 0.15 m wide.
		_radius = radius
		_torus.outer_radius = radius + thickness * 0.5
		_torus.inner_radius = maxf(0.01, radius - thickness * 0.5)
	position = centre + Vector3(0.0, lift, 0.0)
	visible = true


func hide_ring() -> void:
	visible = false
