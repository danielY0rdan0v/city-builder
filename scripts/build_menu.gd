class_name BuildMenu
extends Control
## The build menu: a panel with one tab per category (Roads, Homes, Work,
## Services) and one card per building. The cards are made at startup from
## every BuildingType file in `buildings_dir`, so a new .tres file gets a card
## without any change here.
##
## The panel slides up from the bottom edge with a Tween (a small built-in
## helper that animates a value over time). The game keeps running meanwhile.

## Sent when the player picks a building to place.
signal building_chosen(type: BuildingType)
## Sent when the menu starts opening (true) or closing (false).
signal open_changed(is_open: bool)

enum State { CLOSED, OPENING, OPEN, CLOSING }

const CARD_SCENE: PackedScene = preload("res://ui/build_card.tscn")

## Folder with the BuildingType .tres files.
@export_dir var buildings_dir: String = "res://data/"
## Seconds the panel takes to slide up.
@export_range(0.05, 0.6, 0.01) var open_time: float = 0.2
## Seconds the panel takes to slide down. Closing should feel snappier.
@export_range(0.05, 0.6, 0.01) var close_time: float = 0.15

var state: State = State.CLOSED

var _cards: Array[BuildCard] = []
var _simulation: Simulation
var _sfx: Sfx
var _refresh_queued: bool = false
var _slide: Tween

@onready var _panel: PanelContainer = %Panel
@onready var _tabs: TabContainer = %Tabs
## One card row per BuildingType.Category, in the same order as the enum.
@onready var _rows: Array[HBoxContainer] = [
	$Panel/Tabs/Roads/CardRow, $Panel/Tabs/Homes/CardRow,
	$Panel/Tabs/Work/CardRow, $Panel/Tabs/Services/CardRow,
	$Panel/Tabs/Utilities/CardRow,
]


func _ready() -> void:
	# The outer box lets clicks through; only the panel itself blocks them.
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_cards()
	# Cards show a grey placeholder until the pictures are rendered.
	var renderer := BuildingIcons.new()
	add_child(renderer)
	renderer.icons_ready.connect(set_icons)
	renderer.render_all.call_deferred(card_types())


## Called once by the HUD. The menu listens to the simulation's signals, so it
## never has to check money or population every frame.
func setup(simulation: Simulation, sfx: Sfx) -> void:
	_simulation = simulation
	_sfx = sfx
	_simulation.money_changed.connect(_queue_refresh.unbind(1))
	_simulation.month_passed.connect(_queue_refresh.unbind(1))
	_refresh_cards()


## True while the panel is opening or open.
func is_open() -> bool:
	return state == State.OPEN or state == State.OPENING


func open() -> void:
	if is_open():
		return
	_refresh_cards()
	if state == State.CLOSED:
		# Start just below the bottom edge of the screen.
		_panel.position.y = _hidden_y()
	visible = true
	state = State.OPENING
	open_changed.emit(true)
	_slide_to(0.0, open_time, Tween.EASE_OUT, State.OPEN)


func close() -> void:
	if not is_open():
		return
	state = State.CLOSING
	open_changed.emit(false)
	_slide_to(_hidden_y(), close_time, Tween.EASE_IN, State.CLOSED)


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	# _unhandled_input runs only for input no UI control used first, so typing
	# "b" into a text box would never open the menu.
	if event.is_action_pressed("toggle_build_menu"):
		toggle()
		get_viewport().set_input_as_handled()
	elif not is_open():
		return  # Esc and the tab keys keep their normal job while closed.
	elif event.is_action_pressed("cancel") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_menu_select"):
		# Gamepad A on the focused card (Godot's ui_accept has no gamepad button).
		var focused: Control = get_viewport().gui_get_focus_owner()
		if focused is Button and _panel.is_ancestor_of(focused):
			(focused as Button).pressed.emit()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("build_tab_prev"):
		_switch_tab(-1)
	elif event.is_action_pressed("build_tab_next"):
		_switch_tab(1)


func _switch_tab(step: int) -> void:
	_tabs.current_tab = posmod(_tabs.current_tab + step, _tabs.get_tab_count())
	get_viewport().set_input_as_handled()
	# The focused card was on the old tab, which is now hidden: move focus along.
	_focus_first_card()


## Panel y (relative to this box) that puts it fully below the screen. Uses the
## current sizes, so it stays right after the window is resized.
func _hidden_y() -> float:
	return get_viewport_rect().size.y - global_position.y


## Moves the panel from wherever it is now, so a quick B-B-B never makes it jump.
func _slide_to(target_y: float, duration: float, ease_type: Tween.EaseType, end_state: State) -> void:
	if _slide != null:
		_slide.kill()
	_slide = create_tween()
	_slide.set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)
	_slide.tween_property(_panel, "position:y", target_y, duration)
	_slide.tween_callback(_on_slide_finished.bind(end_state))


func _on_slide_finished(end_state: State) -> void:
	state = end_state
	if state == State.CLOSED:
		# Hidden controls can't block clicks or take focus.
		visible = false
	elif state == State.OPEN:
		_focus_first_card()


## Makes the cards once. Called from _ready, never again, so re-opening the
## menu never makes duplicates.
func _build_cards() -> void:
	for type: BuildingType in BuildingCatalog.load_all(buildings_dir):
		var category: int = type.category
		if category < 0 or category >= _rows.size():
			push_warning("BuildMenu: %s has an unknown category %d, shown under Services." % [type.display_name, category])
			category = BuildingType.Category.SERVICES
		var card: BuildCard = CARD_SCENE.instantiate()
		_rows[category].add_child(card)
		card.setup(type, null)
		card.chosen.connect(_on_card_chosen)
		card.denied.connect(_on_card_denied)
		_cards.append(card)
	for row: HBoxContainer in _rows:
		if row.get_child_count() == 0:
			var empty_label := Label.new()
			empty_label.text = "No buildings in this category yet"
			row.add_child(empty_label)


## Gives each card its picture once the pictures are rendered.
func set_icons(icons: Dictionary) -> void:
	for card: BuildCard in _cards:
		var icon: Texture2D = icons.get(card.type.resource_path)
		if icon != null:
			card.set_icon(icon)


## Every card's type, for the icon renderer.
func card_types() -> Array[BuildingType]:
	var types: Array[BuildingType] = []
	for card: BuildCard in _cards:
		types.append(card.type)
	return types


## Gamepad and keyboard: focus starts on the first card of the open tab.
func _focus_first_card() -> void:
	# Only grab focus for a gamepad user; with a mouse a focus frame is noise.
	if Input.get_connected_joypads().is_empty():
		return
	var row: HBoxContainer = _rows[_tabs.current_tab]
	for child: Node in row.get_children():
		if child is BuildCard:
			(child as BuildCard).focus_card()
			return


## Money can change several times in one frame (and a city hall is placed just
## after it is paid for), so the refresh runs once, at the end of the frame.
func _queue_refresh() -> void:
	if _refresh_queued:
		return
	_refresh_queued = true
	_refresh_cards.call_deferred()


## Puts every card in its Available, Unaffordable or Locked state.
func _refresh_cards() -> void:
	_refresh_queued = false
	if _simulation == null:
		return
	for card: BuildCard in _cards:
		card.refresh(_simulation.money, _simulation.unlock_problem(card.type))


func _on_card_chosen(type: BuildingType) -> void:
	if _sfx != null:
		_sfx.play_thunk()
	building_chosen.emit(type)
	close()


func _on_card_denied() -> void:
	if _sfx != null:
		_sfx.play_error()
