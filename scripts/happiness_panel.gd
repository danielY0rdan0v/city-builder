class_name HappinessPanel
extends PanelContainer
## The inspect panel: click a home (with no tool picked) to see its happiness
## and every reason behind it. The reasons come from
## HappinessSystem.compute_breakdown(), the same maths the monthly update
## uses, so the panel can never disagree with the game.

const PLUS_COLOR := Color(0.45, 0.95, 0.5)
const MINUS_COLOR := Color(1.0, 0.45, 0.4)

## Seconds the panel takes to fade in.
@export_range(0.0, 1.0, 0.01) var fade_time: float = 0.15

var _simulation: Simulation
## The cell of the home being shown.
var home_cell: Vector2i = Vector2i(-1, -1)
var _fade: Tween

@onready var _title_label: Label = %TitleLabel
@onready var _score_label: Label = %ScoreLabel
@onready var _target_label: Label = %TargetLabel
@onready var _reasons: VBoxContainer = %Reasons


func _ready() -> void:
	(%CloseButton as Button).pressed.connect(close)
	visible = false


func setup(simulation: Simulation) -> void:
	_simulation = simulation
	# Refresh once a month while open; never every frame.
	_simulation.month_passed.connect(func(_stats: Dictionary) -> void:
		if visible:
			refresh())


func is_open() -> bool:
	return visible


func show_home(cell: Vector2i) -> void:
	home_cell = cell
	refresh()
	if not visible:
		visible = true
		modulate.a = 0.0
		if _fade != null:
			_fade.kill()
		_fade = create_tween()
		_fade.tween_property(self, "modulate:a", 1.0, fade_time)


func close() -> void:
	visible = false


func refresh() -> void:
	var home: Building = _simulation.grid.get_building(home_cell)
	if home == null or not home.is_home():
		close()  # bulldozed or burned down
		return
	var config: HappinessConfig = _simulation.happiness.config
	_title_label.text = "%s · level %d · %d residents" % [home.type.display_name, home.level, home.occupants]
	_score_label.text = "Happiness %d" % roundi(home.happiness)
	_score_label.add_theme_color_override("font_color", config.color_for(home.happiness))

	for child: Node in _reasons.get_children():
		child.queue_free()
	var total: int = 0
	for reason: Dictionary in _simulation.happiness.compute_breakdown(home_cell):
		var value: int = reason.value
		total += value
		_reasons.add_child(_make_row(reason.label, value, reason.label == "Base"))
	var target: int = clampi(total, 0, 100)
	var note: String = "Target %d" % target
	if roundi(home.happiness) != target:
		note += ", moving up to %d a month" % roundi(config.max_change_per_month)
	if home.happiness < config.leave_below:
		note += ". Residents are moving out."
	elif home.level == 2 and home.happiness < config.level3_min_happiness:
		note += ". Needs %d to reach level 3." % roundi(config.level3_min_happiness)
	_target_label.text = note
	# Let the panel shrink again when the list gets shorter.
	reset_size()


func _make_row(text: String, value: int, neutral: bool) -> HBoxContainer:
	var row := HBoxContainer.new()
	var name_label := Label.new()
	name_label.text = text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value_label := Label.new()
	value_label.text = str(value) if neutral else ("%+d" % value)
	if not neutral:
		value_label.add_theme_color_override("font_color", PLUS_COLOR if value > 0 else MINUS_COLOR)
	row.add_child(name_label)
	row.add_child(value_label)
	return row
