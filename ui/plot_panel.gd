class_name PlotPanel
extends PanelContainer
## "Buy this plot?" panel, opened by clicking a plot in the Land view.

signal closed

@onready var _title: Label = %PlotTitle
@onready var _info: Label = %PlotInfo
@onready var _buy_button: Button = %BuyButton
@onready var _close_button: Button = %ClosePlotButton

var plots: LandPlots
var sfx: Sfx
var plot: Vector2i = Vector2i(-1, -1)


func _ready() -> void:
	visible = false
	_buy_button.pressed.connect(_on_buy)
	_close_button.pressed.connect(close)


func setup(land_plots: LandPlots, sounds: Sfx) -> void:
	plots = land_plots
	sfx = sounds
	plots.changed.connect(func() -> void:
		if visible:
			show_plot(plot))


func show_plot(new_plot: Vector2i) -> void:
	plot = new_plot
	var problem: String = plots.problem(plot)
	_title.text = "Plot %d, %d" % [plot.x + 1, plot.y + 1]
	if plots.is_owned(plot):
		_info.text = "This land is yours."
	elif problem == "" or problem == "Not enough money":
		_info.text = "Buy this plot for $%s?" % Hud._group_digits(plots.price())
		if problem != "":
			_info.text += "\n" + problem
	else:
		_info.text = problem
	_buy_button.disabled = problem != ""
	_buy_button.visible = not plots.is_owned(plot)
	visible = true
	if not _buy_button.disabled:
		_buy_button.grab_focus()
	else:
		_close_button.grab_focus()


func is_open() -> bool:
	return visible


func close() -> void:
	if visible:
		visible = false
		closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("cancel") or event.is_action_pressed("ui_cancel")):
		close()
		get_viewport().set_input_as_handled()


func _on_buy() -> void:
	if plots.buy(plot):
		if sfx != null:
			sfx.play_thunk()
		close()
	else:
		if sfx != null:
			sfx.play_error()
		show_plot(plot)
