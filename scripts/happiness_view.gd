class_name HappinessView
extends Node
## The H view: tints every home from red (unhappy) through yellow to green
## (happy). It reuses each building's tint_override, the same per-instance
## colour the traffic view uses for roads, so it costs no extra draw calls.
## Colours change only when toggled, after the monthly update, or when a home
## is placed, never every frame.

signal toggled(shown: bool)

@export var simulation: Simulation
@export var grid: CityGrid
## Seconds the colours take to fade in.
@export_range(0.0, 1.0, 0.01) var fade_time: float = 0.2

var shown: bool = false
var _fade: Tween
var _strength: float = 0.0


func _ready() -> void:
	simulation.month_passed.connect(_on_month_passed)
	grid.building_placed.connect(_on_building_placed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_happiness_view"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	shown = not shown
	toggled.emit(shown)
	if _fade != null:
		_fade.kill()
	if shown:
		_fade = create_tween()
		_fade.tween_method(_paint, 0.0, 1.0, fade_time)
	else:
		_clear()


func _on_month_passed(_stats: Dictionary) -> void:
	# Also runs after loading a save, so freshly loaded homes get coloured.
	if shown:
		_paint(_strength)


func _on_building_placed(building: Building) -> void:
	if shown and building.is_home():
		building.tint_override = _tint(building, _strength)


## strength 0 = the normal colours, 1 = the full happiness colours.
func _paint(strength: float) -> void:
	_strength = strength
	for home: Building in grid.buildings_of_kind(BuildingType.Kind.HOME):
		home.tint_override = _tint(home, strength)


func _tint(home: Building, strength: float) -> Color:
	var target: Color = simulation.happiness.config.color_for(home.happiness)
	var tint: Color = Color.WHITE.lerp(target, strength)
	tint.a = 1.0
	return tint


## Puts every home back to its normal colours.
func _clear() -> void:
	_strength = 0.0
	for home: Building in grid.buildings_of_kind(BuildingType.Kind.HOME):
		home.tint_override = Color(0, 0, 0, 0)
