class_name BankWindow
extends Control
## The Bank window: milestone, loan limit and room, the active loans with a
## Pay off button each, and a row to take a new loan in steps of 1,000.
## It never changes money itself: it asks the Bank, which uses the
## Simulation's money functions. The game is paused while it is open, and
## goes back to how it was (paused or not, x1 or x3) when it closes.

signal closed()

var _bank: Bank
var _simulation: Simulation
var _amount: int = 1000
var _was_paused: bool = false
var _fade: Tween

@onready var _info: Label = %Info
@onready var _loan_list: VBoxContainer = %LoanList
@onready var _amount_label: Label = %AmountLabel
@onready var _loan_terms: Label = %LoanTerms
@onready var _take_button: Button = %TakeButton


func _ready() -> void:
	visible = false
	(%MinusButton as Button).pressed.connect(_change_amount.bind(-1))
	(%PlusButton as Button).pressed.connect(_change_amount.bind(1))
	_take_button.pressed.connect(_on_take_pressed)
	(%CloseButton as Button).pressed.connect(close)


func setup(bank: Bank, simulation: Simulation) -> void:
	_bank = bank
	_simulation = simulation
	# Rows are rebuilt only when something changes, never every frame.
	_bank.changed.connect(_refresh)
	_simulation.money_changed.connect(func(_money: int) -> void:
		if visible:
			_refresh())


func is_open() -> bool:
	return visible


func open() -> void:
	if visible or _simulation.state == Simulation.State.GAME_OVER:
		return
	_was_paused = _simulation.is_paused()
	_simulation.set_paused(true)
	_amount = clampi(_amount, _bank.config.loan_step, maxi(_bank.config.loan_step, _bank.max_new_loan()))
	_refresh()
	visible = true
	modulate.a = 0.0
	if _fade != null:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.15)
	_take_button.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	_simulation.set_paused(_was_paused)
	closed.emit()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	# Left / Right change the amount (before focus navigation sees them).
	if event.is_action_pressed("ui_left"):
		_change_amount(-1)
		accept_event()
	elif event.is_action_pressed("ui_right"):
		_change_amount(1)
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("cancel") or event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _change_amount(steps: int) -> void:
	var step: int = _bank.config.loan_step
	var top: int = maxi(step, _bank.max_new_loan())
	_amount = clampi(_amount + steps * step, step, top)
	_refresh()


func _on_take_pressed() -> void:
	if _bank.take_loan(_amount):
		var sfx: Sfx = _simulation.sfx
		if sfx != null:
			sfx.play_thunk()


func _refresh() -> void:
	if _bank == null:
		return
	var milestone: MilestoneData = _bank.milestone()
	var room: int = maxi(0, _bank.current_limit() - _bank.principal_outstanding())
	var next: MilestoneData = _bank.next_milestone()
	var text: String = "%s  ·  Limit %s  ·  Room %s" % [milestone.display_name,
		_money(_bank.current_limit()), _money(room)]
	if next != null:
		text += "\nNext: %s at %s people (+%s, limit %s)" % [next.display_name,
			Hud._group_digits(next.population), _money(next.bonus_money), _money(next.loan_limit)]
	_info.text = text

	for child: Node in _loan_list.get_children():
		child.queue_free()
	if _bank.loans.is_empty():
		var none := Label.new()
		none.text = "No loans."
		none.add_theme_color_override("font_color", Color(0.7, 0.74, 0.8))
		_loan_list.add_child(none)
	for i: int in _bank.loans.size():
		_loan_list.add_child(_make_row(i, _bank.loans[i]))

	var max_loan: int = _bank.max_new_loan()
	if max_loan >= _bank.config.loan_step:
		_amount = clampi(_amount, _bank.config.loan_step, max_loan)
	_amount_label.text = _money(_amount)
	var preview: Loan = Loan.create(_amount, _bank.config.interest_percent, _bank.config.term_months)
	_loan_terms.text = "Pay back %s: %d × %s a month (%d%% interest)" % [_money(preview.total_owed),
		preview.term_months, _money(preview.monthly_payment), _bank.config.interest_percent]
	var problem: String = _bank.loan_problem(_amount)
	_take_button.disabled = problem != ""
	_take_button.tooltip_text = problem if problem != "" else "Adds %s now" % _money(_amount)


func _make_row(index: int, loan: Loan) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text = "%s → owe %s\n%s a month · %d payments left · balance %s" % [_money(loan.principal),
		_money(loan.total_owed), _money(loan.next_payment()), loan.payments_left(), _money(loan.remaining_balance())]
	row.add_child(label)
	var pay := Button.new()
	var cost: int = loan.remaining_balance()
	pay.text = "Pay off %s" % _money(cost)
	pay.custom_minimum_size = Vector2(150, 40)
	pay.disabled = _simulation.money < cost
	pay.tooltip_text = "Not enough money" if pay.disabled else "No penalty"
	pay.pressed.connect(func() -> void: _bank.pay_off(index, _simulation.money))
	row.add_child(pay)
	return row


static func _money(amount: int) -> String:
	return ("-$" if amount < 0 else "$") + Hud._group_digits(absi(amount))
