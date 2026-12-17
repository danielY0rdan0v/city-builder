class_name FinalNotice
extends Control
## "Take a loan or lose": shown once when the city reaches 6 months in debt
## while the bank could still lend. The game stays paused meanwhile.

signal open_bank_pressed()
signal give_up_pressed()


func _ready() -> void:
	visible = false
	(%OpenBankButton as Button).pressed.connect(func() -> void:
		visible = false
		open_bank_pressed.emit())
	(%GiveUpButton as Button).pressed.connect(func() -> void:
		visible = false
		give_up_pressed.emit())


func open() -> void:
	visible = true
	(%OpenBankButton as Button).grab_focus()
