class_name BankConfig
extends Resource
## The bank's rules. Edit bank/bank_config.tres in the Inspector.

## Flat interest, added once when the loan is taken, in percent of the loan.
@export_range(0, 50) var interest_percent: int = 5
## Number of monthly payments.
@export_range(1, 120) var term_months: int = 24
## Most loans the city can have at once.
@export_range(1, 10) var max_loans: int = 3
## Loans are taken in steps of this much money.
@export_range(100, 10000, 100) var loan_step: int = 1000
## Months in a row below 0 before the bank warns.
@export_range(1, 12) var warn_months: int = 3
## Months in a row below 0 before the bank takes the city.
@export_range(2, 24) var lose_months: int = 6
