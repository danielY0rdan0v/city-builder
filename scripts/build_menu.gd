class_name BuildMenu
extends Control
## The build menu: a panel with one tab per category (Roads, Homes, Work,
## Services) and one card per building. The cards are made at startup from
## every BuildingType file in `buildings_dir`, so a new .tres file gets a card
## without any change here.

## Sent when the player picks a building to place.
signal building_chosen(type: BuildingType)

const CARD_SCENE: PackedScene = preload("res://ui/build_card.tscn")

## Folder with the BuildingType .tres files.
@export_dir var buildings_dir: String = "res://data/"

var _cards: Array[BuildCard] = []
var _simulation: Simulation
var _sfx: Sfx
var _refresh_queued: bool = false

@onready var _tabs: TabContainer = %Tabs
## One card row per BuildingType.Category, in the same order as the enum.
@onready var _rows: Array[HBoxContainer] = [
	$Panel/Tabs/Roads/CardRow, $Panel/Tabs/Homes/CardRow,
	$Panel/Tabs/Work/CardRow, $Panel/Tabs/Services/CardRow,
]


func _ready() -> void:
	visible = false
	_build_cards()


## Called once by the HUD. The menu listens to the simulation's signals, so it
## never has to check money or population every frame.
func setup(simulation: Simulation, sfx: Sfx) -> void:
	_simulation = simulation
	_sfx = sfx
	_simulation.money_changed.connect(_queue_refresh.unbind(1))
	_simulation.month_passed.connect(_queue_refresh.unbind(1))
	_refresh_cards()


func is_open() -> bool:
	return visible


func open() -> void:
	_refresh_cards()
	visible = true


func close() -> void:
	visible = false


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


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
