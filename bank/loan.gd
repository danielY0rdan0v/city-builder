class_name Loan
extends RefCounted
## One bank loan. Flat interest: the city owes the loan plus interest_percent,
## paid back in term_months equal monthly payments. The last payment pays
## whatever rounding left over, so the total paid is exactly total_owed.

var principal: int = 0
var total_owed: int = 0
var monthly_payment: int = 0
var payments_made: int = 0
var term_months: int = 24


static func create(amount: int, interest_percent: int, months: int) -> Loan:
	var loan := Loan.new()
	loan.principal = amount
	loan.term_months = months
	loan.total_owed = amount + amount * interest_percent / 100
	loan.monthly_payment = loan.total_owed / months
	return loan


func payments_left() -> int:
	return term_months - payments_made


func is_paid() -> bool:
	return payments_made >= term_months


## What is still owed, interest included. This is the early payoff cost.
func remaining_balance() -> int:
	return total_owed - monthly_payment * payments_made


## The part of the loan itself (no interest) not yet paid back. Counts against the limit.
func principal_outstanding() -> int:
	return principal - principal * payments_made / term_months


## The payment due this month. The last one pays the remainder.
func next_payment() -> int:
	if payments_made >= term_months - 1:
		return total_owed - monthly_payment * (term_months - 1)
	return monthly_payment


## Takes this month's payment and returns how much it was.
func take_payment() -> int:
	var amount: int = next_payment()
	payments_made += 1
	return amount


func to_dict() -> Dictionary:
	return {"principal": principal, "total_owed": total_owed, "monthly_payment": monthly_payment,
		"payments_made": payments_made, "term_months": term_months}


static func from_dict(d: Dictionary) -> Loan:
	var loan := Loan.new()
	loan.principal = int(d.get("principal", 0))
	loan.total_owed = int(d.get("total_owed", loan.principal))
	loan.term_months = maxi(1, int(d.get("term_months", 24)))
	loan.monthly_payment = int(d.get("monthly_payment", loan.total_owed / loan.term_months))
	loan.payments_made = clampi(int(d.get("payments_made", 0)), 0, loan.term_months)
	return loan
