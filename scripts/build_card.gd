class_name BuildCard
extends PanelContainer
## One card in the build menu: picture, name, cost and a short description.
## A see-through button on top of the card catches clicks (and later gamepad focus).

## Sent when the player clicks this card.
signal chosen(type: BuildingType)
## Sent when the player clicks this card while it is locked or too expensive.
signal denied()

## Colour multiplier for cards that can't be built right now.
@export var disabled_tint: Color = Color(0.5, 0.5, 0.5, 1.0)

var type: BuildingType
## True when the card can be clicked: unlocked and affordable.
var available: bool = true

@onready var _picture: TextureRect = %Picture
@onready var _name_label: Label = %NameLabel
@onready var _cost_label: Label = %CostLabel
@onready var _desc_label: Label = %DescLabel
@onready var _click_button: Button = %ClickButton
@onready var _lock_row: HBoxContainer = %LockRow
@onready var _lock_icon: TextureRect = %LockIcon
@onready var _reason_label: Label = %ReasonLabel

const COST_COLOR := Color(0.55, 0.9, 0.55)
const TOO_EXPENSIVE_COLOR := Color(1.0, 0.4, 0.35)

static var _placeholder: Texture2D
static var _lock_texture: Texture2D


func _ready() -> void:
	_click_button.pressed.connect(_on_pressed)


## Fills the card in. `icon` may be null: then a grey placeholder is shown.
func setup(new_type: BuildingType, icon: Texture2D) -> void:
	type = new_type
	_name_label.text = type.display_name
	var cost_text: String = "$%s" % Hud._group_digits(type.cost)
	if type.kind == BuildingType.Kind.ROAD:
		cost_text += " per cell"
	_cost_label.text = cost_text
	_desc_label.text = type.description
	set_icon(icon)
	_lock_icon.texture = _get_lock_texture()


## Shows Available, Unaffordable or Locked. `problem` is the text from
## Simulation.unlock_problem(): empty means unlocked. Locked wins over Unaffordable.
func refresh(money: int, problem: String) -> void:
	var locked: bool = problem != ""
	var affordable: bool = money >= type.cost
	available = not locked and affordable
	_lock_row.visible = locked
	_reason_label.text = problem
	var tint: Color = Color.WHITE if available else disabled_tint
	# Grey the picture and text, but keep the cost and lock reason easy to read.
	_picture.modulate = tint
	_name_label.modulate = tint
	_desc_label.modulate = tint
	var cost_color: Color = TOO_EXPENSIVE_COLOR if (not locked and not affordable) else COST_COLOR
	_cost_label.add_theme_color_override("font_color", cost_color)
	_cost_label.modulate = disabled_tint if locked else Color.WHITE
	_click_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if available else Control.CURSOR_ARROW


func set_icon(icon: Texture2D) -> void:
	_picture.texture = icon if icon != null else _get_placeholder()


func _on_pressed() -> void:
	if available:
		chosen.emit(type)
	else:
		denied.emit()


## A small padlock, drawn in code so the project needs no image file.
static func _get_lock_texture() -> Texture2D:
	if _lock_texture == null:
		var image: Image = Image.create(20, 20, false, Image.FORMAT_RGBA8)
		var amber := Color("#e0a030")
		image.fill_rect(Rect2i(3, 9, 14, 10), amber)  # body
		image.fill_rect(Rect2i(5, 2, 2, 8), amber)  # shackle, left side
		image.fill_rect(Rect2i(13, 2, 2, 8), amber)  # shackle, right side
		image.fill_rect(Rect2i(5, 2, 10, 2), amber)  # shackle, top
		image.fill_rect(Rect2i(9, 12, 2, 4), Color(0.16, 0.19, 0.24))  # keyhole
		_lock_texture = ImageTexture.create_from_image(image)
	return _lock_texture


## A plain grey square, made once and shared by every card.
static func _get_placeholder() -> Texture2D:
	if _placeholder == null:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.35, 0.37, 0.4, 1.0))
		_placeholder = ImageTexture.create_from_image(image)
	return _placeholder
