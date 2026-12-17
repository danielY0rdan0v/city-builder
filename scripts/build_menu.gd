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

@onready var _tabs: TabContainer = %Tabs
## One card row per BuildingType.Category, in the same order as the enum.
@onready var _rows: Array[HBoxContainer] = [
	$Panel/Tabs/Roads/CardRow, $Panel/Tabs/Homes/CardRow,
	$Panel/Tabs/Work/CardRow, $Panel/Tabs/Services/CardRow,
]


func _ready() -> void:
	visible = false
	_build_cards()


func is_open() -> bool:
	return visible


func open() -> void:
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
		_cards.append(card)
	for row: HBoxContainer in _rows:
		if row.get_child_count() == 0:
			var empty_label := Label.new()
			empty_label.text = "No buildings in this category yet"
			row.add_child(empty_label)


func _on_card_chosen(type: BuildingType) -> void:
	building_chosen.emit(type)
	close()
