class_name MilestoneBanner
extends Control
## A banner that slides down from the top, stays a few seconds and fades out.
## Messages wait in a queue, so two milestones in one month never overlap.

## Seconds the banner stays fully visible.
@export_range(0.5, 10.0, 0.1) var hold_time: float = 4.0
## Where the banner stops, in pixels from the top (just under the top bar).
@export var shown_y: float = 76.0

var _queue: Array[Dictionary] = []
var _playing: bool = false

@onready var _label: Label = %BannerLabel
@onready var _bg: PanelContainer = %BannerBg


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Adds a message. `gold` = milestone style; otherwise the red warning style.
func show_message(text: String, gold: bool = true) -> void:
	_queue.append({"text": text, "gold": gold})
	if not _playing:
		_play_next()


func _play_next() -> void:
	if _queue.is_empty():
		_playing = false
		visible = false
		return
	_playing = true
	var message: Dictionary = _queue.pop_front()
	_label.text = message.text
	var gold: bool = message.gold
	_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3) if gold else Color(1.0, 0.55, 0.5))
	visible = true
	modulate.a = 1.0
	position.y = -size.y
	var tween: Tween = create_tween()
	tween.tween_property(self, "position:y", shown_y, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_interval(hold_time)
	tween.tween_property(self, "modulate:a", 0.0, 0.5)
	tween.tween_callback(_play_next)
