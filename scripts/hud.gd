class_name Hud
extends CanvasLayer
## The on-screen interface: top bar (money, population, month, demand bars,
## pause and speed), the bottom bar (Build, Bulldoze, Land value, Traffic), the build menu, and the win / game over panel.
## It only listens to signals; it never asks the simulation for data every frame.

@export var simulation: Simulation
@export var builder: Builder
@export var land_value_overlay: LandValueOverlay
@export var save_game: SaveGame
@export var traffic: Traffic
@export var happiness_view: HappinessView

@onready var _money_label: Label = %MoneyLabel
@onready var _population_label: Label = %PopulationLabel
@onready var _month_label: Label = %MonthLabel
@onready var _homes_bar: ProgressBar = %HomesBar
@onready var _factories_bar: ProgressBar = %FactoriesBar
@onready var _offices_bar: ProgressBar = %OfficesBar
@onready var _pause_button: Button = %PauseButton
@onready var _speed1_button: Button = %Speed1Button
@onready var _speed3_button: Button = %Speed3Button
@onready var _float_layer: Control = %FloatLayer
@onready var _end_panel: PanelContainer = %EndPanel
@onready var _end_title: Label = %EndTitle
@onready var _end_text: Label = %EndText
@onready var _keep_playing_button: Button = %KeepPlayingButton
@onready var _restart_button: Button = %RestartButton
@onready var _info_label: Label = %InfoLabel
@onready var _build_menu: BuildMenu = %BuildMenu
@onready var _build_button: Button = %BuildButton
@onready var _happiness_panel: HappinessPanel = %HappinessPanel
@onready var _smiley: Smiley = %Smiley
@onready var _city_happiness_label: Label = %CityHappinessLabel

var _tool_buttons: Dictionary[Builder.Tool, Button] = {}
var _money_pulse: Tween
var _shown_money: int = 0


func _ready() -> void:
	_tool_buttons = {
		Builder.Tool.BULLDOZE: %BulldozeButton,
	}
	var land_value_button: Button = %LandValueButton
	land_value_button.pressed.connect(land_value_overlay.toggle)
	land_value_overlay.toggled.connect(land_value_button.set_pressed_no_signal)
	var traffic_button: Button = %TrafficButton
	traffic_button.pressed.connect(traffic.toggle)
	traffic.toggled.connect(traffic_button.set_pressed_no_signal)
	for tool: Builder.Tool in _tool_buttons:
		var button: Button = _tool_buttons[tool]
		button.pressed.connect(_on_tool_button.bind(tool))

	var happiness_button: Button = %HappinessButton
	happiness_button.pressed.connect(happiness_view.toggle)
	happiness_view.toggled.connect(happiness_button.set_pressed_no_signal)
	_happiness_panel.setup(simulation)
	builder.cell_clicked.connect(_on_cell_clicked)
	simulation.happiness.city_happiness_changed.connect(_on_city_happiness_changed)
	_on_city_happiness_changed(simulation.happiness.city_happiness)

	_build_menu.setup(simulation, builder.sfx)
	_build_button.pressed.connect(_build_menu.toggle)
	_build_menu.open_changed.connect(_build_button.set_pressed_no_signal)
	_build_menu.building_chosen.connect(_on_building_chosen)

	_pause_button.pressed.connect(simulation.toggle_pause)
	_speed1_button.pressed.connect(simulation.set_speed.bind(1))
	_speed3_button.pressed.connect(simulation.set_speed.bind(3))
	_keep_playing_button.pressed.connect(_on_keep_playing)
	(%SaveButton as Button).pressed.connect(func() -> void: save_game.save_game())
	(%LoadButton as Button).pressed.connect(_on_load_pressed)
	_restart_button.pressed.connect(simulation.restart)

	simulation.month_passed.connect(_on_month_passed)
	simulation.money_changed.connect(_on_money_changed)
	simulation.time_state_changed.connect(_on_time_state_changed)
	simulation.game_over.connect(_on_game_over)
	simulation.game_won.connect(_on_game_won)
	simulation.city_event.connect(show_event)
	builder.tool_changed.connect(_on_tool_changed)

	_end_panel.visible = false
	_shown_money = simulation.starting_money
	_on_tool_changed(builder.current_tool)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		simulation.toggle_pause()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("cancel") and _happiness_panel.is_open():
		_happiness_panel.close()
		get_viewport().set_input_as_handled()
	elif OS.is_debug_build() and event is InputEventKey and event.is_pressed() and not event.is_echo():
		_debug_key((event as InputEventKey).keycode)


## Test keys (only when run from the editor), for the home in the inspect panel:
## F6 prints its happiness breakdown, F7 sets its happiness to 20, F8 to 90.
func _debug_key(keycode: Key) -> void:
	if not _happiness_panel.is_open():
		return
	var home: Building = simulation.grid.get_building(_happiness_panel.home_cell)
	if home == null:
		return
	match keycode:
		KEY_F6:
			print("Happiness %.1f at %s: %s" % [home.happiness, home.cell,
				simulation.happiness.compute_breakdown(home.cell)])
		KEY_F7:
			home.happiness = 20.0
		KEY_F8:
			home.happiness = 90.0
		_:
			return
	_happiness_panel.refresh()
	get_viewport().set_input_as_handled()


## Clicking a home with no tool picked opens its happiness panel; clicking
## anything else closes it.
func _on_cell_clicked(cell: Vector2i) -> void:
	var building: Building = simulation.grid.get_building(cell)
	if building != null and building.is_home():
		_happiness_panel.show_home(cell)
	else:
		_happiness_panel.close()


func _on_city_happiness_changed(value: float) -> void:
	_smiley.mood = simulation.happiness.config.mood_for(value)
	_city_happiness_label.text = str(roundi(value))


func _on_tool_button(tool: Builder.Tool) -> void:
	# Clicking the active tool again puts it away.
	builder.set_tool(Builder.Tool.NONE if builder.current_tool == tool else tool)


## A card in the build menu was clicked: pick the same Builder tool the old
## toolbar button for that building picks.
func _on_building_chosen(type: BuildingType) -> void:
	for tool: Builder.Tool in Builder.Tool.values():
		var tool_type: BuildingType = builder.type_for_tool(tool)
		if tool_type != null and tool_type.resource_path == type.resource_path:
			builder.set_tool(tool)
			return
	push_warning("No build tool places %s yet." % type.display_name)


## Shows a message under the top bar for a few seconds.
func show_event(text: String) -> void:
	var label: Label = %EventLabel
	label.text = text
	var tween: Tween = label.create_tween()
	tween.tween_property(label, "modulate:a", 1.0, 0.2)
	tween.tween_interval(3.5)
	tween.tween_property(label, "modulate:a", 0.0, 0.6)


func _on_tool_changed(tool: Builder.Tool) -> void:
	# A shortcut key (like 2 for Home) while the menu is open starts placing,
	# so the menu gets out of the way.
	if tool != Builder.Tool.NONE:
		_build_menu.close()
	for key: Builder.Tool in _tool_buttons:
		_tool_buttons[key].set_pressed_no_signal(key == tool)



func _on_money_changed(amount: int) -> void:
	_money_label.text = ("-$" if amount < 0 else "$") + _group_digits(absi(amount))
	if amount < 0:
		_money_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
		if _money_pulse == null or not _money_pulse.is_valid():
			_money_pulse = create_tween().set_loops()
			_money_pulse.tween_property(_money_label, "modulate:a", 0.35, 0.4)
			_money_pulse.tween_property(_money_label, "modulate:a", 1.0, 0.4)
	else:
		_money_label.remove_theme_color_override("font_color")
		if _money_pulse != null:
			_money_pulse.kill()
			_money_pulse = null
		_money_label.modulate.a = 1.0


func _on_month_passed(stats: Dictionary) -> void:
	_population_label.text = "%s people" % _group_digits(stats.population)
	_month_label.text = "Month %d" % stats.month
	_tween_bar(_homes_bar, stats.demand_homes)
	_tween_bar(_factories_bar, stats.demand_factories)
	_tween_bar(_offices_bar, stats.demand_offices)
	var people: int = maxi(1, stats.population)
	_info_label.text = "Jobs %d / %d    Happiness %d\nEducated %d%%    Graduates %d%%" % [
		stats.filled_jobs, stats.factory_jobs + stats.office_jobs, roundi(stats.happiness),
		roundi(100.0 * stats.educated / people), roundi(100.0 * stats.graduates / people)]
	_info_label.text += "\nSafety %d%%    Traffic %d%%" % [roundi(stats.safety * 100.0), roundi(stats.traffic * 100.0)]
	var change: int = stats.money_change
	if change != 0:
		_float_money_text(change)


## Demand bars glide to their new value over 0.5 s. Negative demand shows as an empty bar.
func _tween_bar(bar: ProgressBar, demand: float) -> void:
	var tween: Tween = create_tween()
	tween.tween_property(bar, "value", maxf(demand, 0.0), 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Green "+X" or red "-X" that floats up from the money counter.
func _float_money_text(change: int) -> void:
	var label := Label.new()
	label.text = ("+$%s" if change > 0 else "-$%s") % _group_digits(absi(change))
	label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.45) if change > 0 else Color(1.0, 0.4, 0.35))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_font_size_override("font_size", 20)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_float_layer.add_child(label)
	var start: Vector2 = _money_label.global_position + Vector2(0.0, _money_label.size.y + 4.0)
	label.global_position = start
	var tween: Tween = label.create_tween().set_parallel()
	tween.tween_property(label, "global_position:y", start.y + 40.0, 1.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 1.2).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


func _on_time_state_changed(paused: bool, speed: int) -> void:
	_pause_button.set_pressed_no_signal(paused)
	_speed1_button.set_pressed_no_signal(not paused and speed == 1)
	_speed3_button.set_pressed_no_signal(not paused and speed == 3)


func _on_game_over() -> void:
	builder.set_tool(Builder.Tool.NONE)
	_end_title.text = "Game over"
	_end_text.text = "The city was in debt for 3 months in a row.\nThe bank has taken the keys to city hall."
	_keep_playing_button.visible = false
	_end_panel.visible = true


func _on_game_won() -> void:
	_end_title.text = "You win!"
	_end_text.text = "Your city has reached %s people." % _group_digits(simulation.win_population)
	_keep_playing_button.visible = true
	_end_panel.visible = true


func _on_load_pressed() -> void:
	if save_game.load_game():
		_end_panel.visible = false


func _on_keep_playing() -> void:
	_end_panel.visible = false
	simulation.keep_playing()


## 20000 -> "20,000"
static func _group_digits(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	while digits.length() > 3:
		result = "," + digits.substr(digits.length() - 3) + result
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + result
