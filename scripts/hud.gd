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
@export var bank: Bank
@export var plots: LandPlots
@export var land_view: LandView
@export var power: PowerGrid
@export var power_view: PowerView
@export var water: WaterSystem
@export var underground_view: UndergroundView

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
@onready var _banner: MilestoneBanner = %MilestoneBanner
@onready var _bank_window: BankWindow = %BankWindow
@onready var _final_notice: FinalNotice = %FinalNotice
@onready var _debt_label: Label = %DebtLabel
@onready var _autosave_label: Label = %AutosaveLabel
@onready var _restart_button: Button = %RestartButton
@onready var _info_label: Label = %InfoLabel
@onready var _build_menu: BuildMenu = %BuildMenu
@onready var _build_button: Button = %BuildButton
@onready var _happiness_panel: HappinessPanel = %HappinessPanel
@onready var _smiley: Smiley = %Smiley
@onready var _city_happiness_label: Label = %CityHappinessLabel
@onready var _plot_panel: PlotPanel = %PlotPanel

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

	_setup_bank()
	_setup_land()
	_setup_power()
	_setup_water()

	_build_menu.setup(simulation, builder.sfx)
	_build_button.pressed.connect(_build_menu.toggle)
	_build_menu.open_changed.connect(_build_button.set_pressed_no_signal)
	_build_menu.building_chosen.connect(_on_building_chosen)

	_pause_button.pressed.connect(simulation.toggle_pause)
	_speed1_button.pressed.connect(simulation.set_speed.bind(1))
	_speed3_button.pressed.connect(simulation.set_speed.bind(3))
	(%SaveButton as Button).pressed.connect(func() -> void: save_game.save_game())
	(%LoadButton as Button).pressed.connect(_on_load_pressed)
	_restart_button.pressed.connect(simulation.restart)

	simulation.month_passed.connect(_on_month_passed)
	simulation.money_changed.connect(_on_money_changed)
	simulation.time_state_changed.connect(_on_time_state_changed)
	simulation.game_over.connect(_on_game_over)
	simulation.city_event.connect(show_event)
	builder.tool_changed.connect(_on_tool_changed)

	_end_panel.visible = false
	_shown_money = simulation.starting_money
	_on_tool_changed(builder.current_tool)


func _unhandled_input(event: InputEvent) -> void:
	if _final_notice.visible:
		return  # the final notice waits for an answer; nothing else may unpause
	if event.is_action_pressed("open_bank"):
		_bank_window.toggle()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("pause"):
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


const POWER_OK := Color(1, 1, 1)
const POWER_SHORT := Color("#f2a03a")
const POWER_OUT := Color("#e04a3a")


func _setup_power() -> void:
	var label: Label = %PowerLabel
	var grace: Label = %GraceLabel
	if power == null:
		label.get_parent().visible = false
		return
	var refresh := func() -> void:
		label.text = "⚡ %s / %s" % [_group_digits(power.wanted), _group_digits(power.produced)]
		var short: bool = power.unpowered_count > 0
		var enforced: bool = simulation.power_grace_months <= 0
		label.add_theme_color_override("font_color",
			POWER_OK if not short else (POWER_OUT if enforced else POWER_SHORT))
		if not enforced:
			grace.text = "Power needed in %d month%s" % [simulation.power_grace_months,
				"" if simulation.power_grace_months == 1 else "s"]
		else:
			grace.text = "%d without power" % power.unpowered_count
		grace.visible = not enforced or short
	power.power_changed.connect(refresh.unbind(3))
	simulation.month_passed.connect(refresh.unbind(1))
	refresh.call()
	if power_view != null:
		var button: Button = %PowerButton
		button.pressed.connect(power_view.toggle)
		power_view.toggled.connect(button.set_pressed_no_signal)


func _setup_water() -> void:
	var label: Label = %WaterLabel
	var grace: Label = %WaterGraceLabel
	if water == null:
		label.get_parent().visible = false
		return
	var refresh := func() -> void:
		label.text = "Water %s / %s\nSewage %s / %s" % [_group_digits(water.water_wanted), _group_digits(water.water_made),
			_group_digits(water.sewage_wanted), _group_digits(water.sewage_cap)]
		var short: bool = water.water_wanted > water.water_used or water.sewage_wanted > water.sewage_used \
			or water.dirty_pumps > 0
		var enforced: bool = simulation.water_grace_months <= 0
		label.add_theme_color_override("font_color",
			POWER_OK if not short else (POWER_OUT if enforced else POWER_SHORT))
		if not enforced:
			grace.text = "Water needed in %d month%s" % [simulation.water_grace_months,
				"" if simulation.water_grace_months == 1 else "s"]
		elif water.dirty_pumps > 0:
			grace.text = "Dirty water from %d pump%s" % [water.dirty_pumps, "" if water.dirty_pumps == 1 else "s"]
		else:
			grace.text = "%d without water" % water.dry_count
		grace.visible = not enforced or short
	water.water_changed.connect(refresh.unbind(4))
	simulation.month_passed.connect(refresh.unbind(1))
	refresh.call()
	if underground_view != null:
		var button: Button = %PipesButton
		button.pressed.connect(underground_view.toggle)
		underground_view.toggled.connect(button.set_pressed_no_signal)


func _setup_land() -> void:
	if plots == null or land_view == null:
		return
	_plot_panel.setup(plots, builder.sfx)
	var land_button: Button = %LandButton
	land_button.pressed.connect(land_view.toggle)
	land_view.toggled.connect(func(shown: bool) -> void:
		land_button.set_pressed_no_signal(shown)
		if not shown:
			_plot_panel.close())
	plots.plot_bought.connect(func(plot: Vector2i) -> void:
		show_event("Plot %d, %d bought. Next plot: $%s" % [plot.x + 1, plot.y + 1, _group_digits(plots.price())]))


## Clicking a home with no tool picked opens its happiness panel; clicking
## anything else closes it. In the Land view a click picks a plot instead.
func _on_cell_clicked(cell: Vector2i) -> void:
	if land_view != null and land_view.shown:
		_happiness_panel.close()
		_plot_panel.show_plot(plots.plot_of(cell))
		return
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
	_bank_window.close()
	_final_notice.visible = false
	_end_title.text = "Game over"
	_end_text.text = "The bank has taken your city."
	_end_panel.visible = true


# --- Bank, milestones and autosave ------------------------------------------

func _setup_bank() -> void:
	_bank_window.setup(bank, simulation)
	(%BankButton as Button).pressed.connect(_bank_window.toggle)
	_bank_window.closed.connect(_on_bank_window_closed)
	bank.milestone_reached.connect(_on_milestone_reached)
	bank.debt_warning.connect(_on_debt_warning)
	bank.debt_cleared.connect(_update_debt_label)
	bank.changed.connect(_update_debt_label)
	bank.final_notice.connect(_on_final_notice)
	_final_notice.open_bank_pressed.connect(_bank_window.open)
	_final_notice.give_up_pressed.connect(_on_give_up)
	save_game.autosaved.connect(_on_autosaved)
	save_game.loaded.connect(func() -> void:
		_final_mode = false
		_final_notice.visible = false
		_bank_window.close())
	_update_debt_label()


func _on_milestone_reached(data: MilestoneData, _index: int) -> void:
	var text: String = "%s reached!" % data.display_name
	if data.bonus_money > 0:
		text += "  +$%s" % _group_digits(data.bonus_money)
	_banner.show_message(text)
	if builder.sfx != null:
		builder.sfx.play_chime()
	# The money label flashes green for 0.6 s.
	var flash: Tween = create_tween()
	_money_label.modulate = Color(0.5, 1.0, 0.5)
	flash.tween_property(_money_label, "modulate", Color.WHITE, 0.6)


func _on_debt_warning(months: int, limit: int) -> void:
	_banner.show_message("Bank warning: %d of %d months in debt" % [months, limit], false)
	if builder.sfx != null:
		builder.sfx.play_error()
	_update_debt_label()


## The red "Bank warning 3/6" next to the money, pulsing once a second.
var _debt_pulse: Tween


func _update_debt_label() -> void:
	var months: int = bank.debt_months
	var warn: bool = months >= bank.config.warn_months
	_debt_label.visible = warn
	if warn:
		_debt_label.text = "Bank warning %d/%d" % [months, bank.config.lose_months]
		if _debt_pulse == null or not _debt_pulse.is_valid():
			_debt_pulse = create_tween().set_loops()
			_debt_pulse.tween_property(_debt_label, "modulate:a", 0.6, 0.5)
			_debt_pulse.tween_property(_debt_label, "modulate:a", 1.0, 0.5)
	elif _debt_pulse != null:
		_debt_pulse.kill()
		_debt_pulse = null


## True from the final notice until the player has answered it.
var _final_mode: bool = false


func _on_final_notice() -> void:
	_bank_window.close()
	simulation.set_paused(true)
	_final_mode = true
	_final_notice.open()


func _on_give_up() -> void:
	_final_mode = false
	bank.lose()


## Closing the Bank after the final notice: back to 0 or more saves the city.
func _on_bank_window_closed() -> void:
	if not _final_mode:
		return
	_final_mode = false
	if simulation.money >= 0:
		bank.recheck_debt(simulation.money)
		simulation.set_paused(false)
	else:
		bank.lose()


func _on_autosaved() -> void:
	_autosave_label.visible = true
	_autosave_label.modulate.a = 0.7
	var tween: Tween = create_tween()
	tween.tween_interval(1.2)
	tween.tween_property(_autosave_label, "modulate:a", 0.0, 0.3)
	tween.tween_callback(func() -> void: _autosave_label.visible = false)


func _on_load_pressed() -> void:
	if save_game.load_game():
		_end_panel.visible = false


## 20000 -> "20,000"
static func _group_digits(value: int) -> String:
	var digits: String = str(absi(value))
	var result: String = ""
	while digits.length() > 3:
		result = "," + digits.substr(digits.length() - 3) + result
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + result
