class_name Smiley
extends Control
## A small face drawn in code (no image file needed): happy, neutral or sad.
## Pulses once (1.0 -> 1.2 -> 1.0 in 0.25 s) when the face changes.

## 0 = sad, 1 = neutral, 2 = happy.
var mood: int = 1:
	set = set_mood

const FACE_COLORS: Array[Color] = [Color("#d9362b"), Color("#f2d338"), Color("#3cb84a")]


func _ready() -> void:
	resized.connect(func() -> void: pivot_offset = size * 0.5)
	pivot_offset = size * 0.5


func set_mood(value: int) -> void:
	if value == mood:
		return
	mood = clampi(value, 0, 2)
	queue_redraw()
	if is_inside_tree():
		var pulse: Tween = create_tween()
		pulse.tween_property(self, "scale", Vector2(1.2, 1.2), 0.125)
		pulse.tween_property(self, "scale", Vector2.ONE, 0.125)


func _draw() -> void:
	var centre: Vector2 = size * 0.5
	var radius: float = minf(size.x, size.y) * 0.5 - 1.0
	var ink := Color(0.1, 0.1, 0.1)
	draw_circle(centre, radius, FACE_COLORS[mood])
	draw_circle(centre, radius, ink, false, 1.5, true)
	var eye_y: float = centre.y - radius * 0.25
	draw_circle(Vector2(centre.x - radius * 0.35, eye_y), radius * 0.12, ink)
	draw_circle(Vector2(centre.x + radius * 0.35, eye_y), radius * 0.12, ink)
	var mouth_y: float = centre.y + radius * 0.3
	var half: float = radius * 0.45
	match mood:
		2:  # smile: the bottom half of a circle
			draw_arc(Vector2(centre.x, mouth_y - radius * 0.2), half, 0.15 * PI, 0.85 * PI, 16, ink, 2.0, true)
		1:
			draw_line(Vector2(centre.x - half, mouth_y), Vector2(centre.x + half, mouth_y), ink, 2.0, true)
		_:  # frown: the top half of a circle
			draw_arc(Vector2(centre.x, mouth_y + radius * 0.25), half, 1.15 * PI, 1.85 * PI, 16, ink, 2.0, true)
