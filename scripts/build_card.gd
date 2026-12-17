class_name BuildCard
extends PanelContainer
## One card in the build menu: picture, name, cost and a short description.
## A see-through button on top of the card catches clicks (and later gamepad focus).

## Sent when the player clicks this card.
signal chosen(type: BuildingType)

## Colour multiplier for cards that can't be built right now.
@export var disabled_tint: Color = Color(0.5, 0.5, 0.5, 1.0)

var type: BuildingType

@onready var _picture: TextureRect = %Picture
@onready var _name_label: Label = %NameLabel
@onready var _cost_label: Label = %CostLabel
@onready var _desc_label: Label = %DescLabel
@onready var _click_button: Button = %ClickButton

static var _placeholder: Texture2D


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


func set_icon(icon: Texture2D) -> void:
	_picture.texture = icon if icon != null else _get_placeholder()


func _on_pressed() -> void:
	chosen.emit(type)


## A plain grey square, made once and shared by every card.
static func _get_placeholder() -> Texture2D:
	if _placeholder == null:
		var image: Image = Image.create(8, 8, false, Image.FORMAT_RGBA8)
		image.fill(Color(0.35, 0.37, 0.4, 1.0))
		_placeholder = ImageTexture.create_from_image(image)
	return _placeholder
