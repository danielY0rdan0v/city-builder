class_name Bank
extends Node
## The city's bank: population milestones (with one-time bonus money), up to 3
## loans paid back monthly, and the debt counter that replaced the old
## "3 months in debt = game over" rule.
##
## A plain Node in the main scene, not an autoload, so it is freed and
## rebuilt together with the city. No _process: everything happens once a
## month, when the Simulation calls on_month_tick(), or when the player uses
## the Bank window. Money only changes through the Simulation (add_money and
## spend, or the delta that on_month_tick returns).

signal milestone_reached(data: MilestoneData, index: int)
signal loan_taken(loan: Loan)
signal loan_paid_off(loan: Loan)
## Sent each month from warn_months on: "months of limit in debt".
signal debt_warning(months: int, limit: int)
## Sent when the counter reaches lose_months and a loan could still save the city.
signal final_notice()
signal bank_lost()
## Sent when money gets back to 0 or more after being in debt.
signal debt_cleared()
## Sent whenever anything the Bank window shows has changed.
signal changed()

@export var simulation: Simulation
@export var config: BankConfig
@export var milestone_list: MilestoneList

var loans: Array[Loan] = []
## Highest milestone reached. Never goes down, even if people move away.
var milestone_index: int = 0
## Months in a row that ended with money below 0.
var debt_months: int = 0
## True while the "take a loan or lose" choice is on screen.
var final_notice_open: bool = false


func _ready() -> void:
	if config == null:
		config = BankConfig.new()
	simulation.money_changed.connect(recheck_debt)


func milestone() -> MilestoneData:
	return milestone_list.milestones[milestone_index]


func next_milestone() -> MilestoneData:
	if milestone_index + 1 < milestone_list.milestones.size():
		return milestone_list.milestones[milestone_index + 1]
	return null


## Called by the Simulation at the end of each month, after income and upkeep.
## Returns the money change (bonuses minus loan payments) for the Simulation to apply.
func on_month_tick(money: int, population: int) -> int:
	var delta: int = 0
	# 1. Milestones: several can be passed in one month; each pays its bonus.
	var next: MilestoneData = next_milestone()
	while next != null and population >= next.population:
		milestone_index += 1
		delta += next.bonus_money
		print("%s reached (+%d)" % [next.display_name, next.bonus_money])
		milestone_reached.emit(next, milestone_index)
		next = next_milestone()
	# 2. Loan payments, taken even if they push money below 0.
	for loan: Loan in loans.duplicate():
		delta -= loan.take_payment()
		if loan.is_paid():
			loans.erase(loan)
			loan_paid_off.emit(loan)
	# 3. Debt counter, on the money the month ends with.
	if money + delta < 0:
		debt_months += 1
		# Sent after the Simulation has applied the money, so screens show the right numbers.
		_announce_debt.call_deferred()
	elif debt_months > 0:
		debt_months = 0
		debt_cleared.emit()
	changed.emit()
	return delta


func _announce_debt() -> void:
	if debt_months >= config.lose_months:
		if can_borrow():
			final_notice_open = true
			final_notice.emit()
		else:
			lose()
	elif debt_months >= config.warn_months:
		debt_warning.emit(debt_months, config.lose_months)


## Money is back at 0 or more: the counter resets at once. Also runs after
## every loan and payoff, because those change money.
func recheck_debt(money: int) -> void:
	if money >= 0 and debt_months > 0:
		debt_months = 0
		final_notice_open = false
		debt_cleared.emit()
		changed.emit()


## The player gave up at the final notice, or closed the Bank still in debt.
func lose() -> void:
	final_notice_open = false
	bank_lost.emit()


func current_limit() -> int:
	return milestone().loan_limit


## The part of all loans not yet paid back (without interest).
func principal_outstanding() -> int:
	var total: int = 0
	for loan: Loan in loans:
		total += loan.principal_outstanding()
	return total


## Biggest new loan allowed now, in whole loan steps. 0 if none.
func max_new_loan() -> int:
	if loans.size() >= config.max_loans:
		return 0
	var room: int = maxi(0, current_limit() - principal_outstanding())
	return room / config.loan_step * config.loan_step


func can_borrow() -> bool:
	return max_new_loan() >= config.loan_step


## Why a loan of this size can't be taken, or "" if it can.
func loan_problem(amount: int) -> String:
	if loans.size() >= config.max_loans:
		return "%d loans max" % config.max_loans
	if max_new_loan() < config.loan_step:
		return "No room under the limit"
	if amount < config.loan_step or amount % config.loan_step != 0:
		return "Loans come in steps of %d" % config.loan_step
	if amount > max_new_loan():
		return "Only %d of room left" % max_new_loan()
	return ""


func take_loan(amount: int) -> bool:
	if loan_problem(amount) != "":
		return false
	var loan: Loan = Loan.create(amount, config.interest_percent, config.term_months)
	loans.append(loan)
	loan_taken.emit(loan)
	changed.emit()
	simulation.add_money(amount)  # also rechecks the debt counter
	return true


## Pays a loan off early. Refused (returns 0) if it would put the city in debt.
## Returns the money change.
func pay_off(index: int, money: int) -> int:
	if index < 0 or index >= loans.size():
		return 0
	var loan: Loan = loans[index]
	var cost: int = loan.remaining_balance()
	if money < cost or not simulation.spend(cost):
		return 0
	loans.remove_at(index)
	loan_paid_off.emit(loan)
	changed.emit()
	return -cost


func get_save_data() -> Dictionary:
	var saved_loans: Array[Dictionary] = []
	for loan: Loan in loans:
		saved_loans.append(loan.to_dict())
	return {"milestone_index": milestone_index, "debt_months": debt_months, "loans": saved_loans}


## Restores the bank from a save. Old saves have no bank: the milestone is set
## from the population silently (no bonuses, no banners), with no loans.
func load_save_data(d: Dictionary, population: int) -> void:
	loans.clear()
	final_notice_open = false
	if d.is_empty():
		milestone_index = 0
		for i: int in milestone_list.milestones.size():
			if population >= milestone_list.milestones[i].population:
				milestone_index = i
		debt_months = 0
	else:
		milestone_index = clampi(int(d.get("milestone_index", 0)), 0, milestone_list.milestones.size() - 1)
		debt_months = maxi(0, int(d.get("debt_months", 0)))
		for entry: Variant in d.get("loans", []):
			if entry is Dictionary and loans.size() < config.max_loans:
				var loan: Loan = Loan.from_dict(entry)
				if not loan.is_paid():
					loans.append(loan)
	changed.emit()
