class_name MilestoneData
extends Resource
## One population milestone, like "Small town" at 300 people.

@export var display_name: String = ""
## People needed to reach it.
@export var population: int = 0
## Money paid once, the first time the city reaches it.
@export var bonus_money: int = 0
## How much the city may owe the bank (outstanding principal of all loans) once reached.
@export var loan_limit: int = 5000
