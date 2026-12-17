class_name HappinessSystem
extends Node
## Gives every home a happiness score from 0 to 100, worked out once a month
## from things the simulation already knows (parks, services, smoke, jobs,
## traffic). Each month a home moves at most max_change_per_month points
## towards its target, so nothing jumps.
##
## This node is a child of the Simulation. The Simulation calls update_month();
## the HUD listens to city_happiness_changed. It knows nothing about the UI.

## Sent for each home whose rounded happiness changed this month.
signal home_happiness_changed(cell: Vector2i, value: float)
## Sent after every monthly update and after loading a city.
signal city_happiness_changed(value: float)

@export var config: HappinessConfig

## Average happiness of all homes, or 50 when there are none.
var city_happiness: float = 50.0

var _simulation: Simulation
## Share of residents without a job last month, 0 to 1. Same for every home.
var _unemployment: float = 0.0
## Shared empty list for the monthly loop, so it never allocates a new one.
var _no_reasons: Array[Dictionary] = []
# Config numbers copied by _prepare().
var _jobless: int = 0
var _bonus: int = 0
var _land_bonus: int = 0
var _land_threshold: float = 0.6
var _smoke_penalty: int = 0
var _jam_penalty: int = 0
var _no_power_penalty: int = 0
var _coal_penalty: int = 0
var _no_water_penalty: int = 0
var _no_sewage_penalty: int = 0
var _dirty_water_penalty: int = 0


func _ready() -> void:
	_simulation = get_parent() as Simulation
	if config == null:
		config = HappinessConfig.new()
	_simulation.grid.building_placed.connect(_on_building_placed)


func _on_building_placed(building: Building) -> void:
	if building.is_home():
		building.happiness = config.start_happiness


## Step 2 of the monthly simulation. Uses last month's jobs and traffic, and
## this month's land value, smoke, parks and service cover.
func update_month(homes: Array[Building]) -> void:
	_prepare()
	var step: float = config.max_change_per_month
	var base: float = config.base_happiness
	# Fetched once, outside the loop, so each home costs only a few array reads.
	var size: int = _simulation.grid.grid_size
	var cover: PackedByteArray = _simulation.get_cover_bits()
	var land: PackedFloat32Array = _simulation.land_value
	var smoke: PackedByteArray = _simulation.get_smoke_map()
	var total: float = 0.0
	for home: Building in homes:
		var cell: Vector2i = home.cell
		var target: float = clampf(base + _modifiers_at(cell.y * size + cell.x, home.commute_jammed,
			_simulation.utility_problems(home), cover, land, smoke, _no_reasons, false), 0.0, 100.0)
		var before: float = home.happiness
		var after: float = move_toward(before, target, step)
		if after != before:
			home.happiness = after
			if roundi(after) != roundi(before):
				home_happiness_changed.emit(cell, after)
		total += after
	city_happiness = total / homes.size() if not homes.is_empty() else 50.0
	city_happiness_changed.emit(city_happiness)


## Averages all homes and tells the HUD. Also used after loading a save.
func recompute_city(homes: Array[Building]) -> void:
	var total: float = 0.0
	for home: Building in homes:
		total += home.happiness
	city_happiness = total / homes.size() if not homes.is_empty() else 50.0
	city_happiness_changed.emit(city_happiness)


func get_city_happiness() -> float:
	return city_happiness


## The happiness this home is heading for: base + modifiers, kept within 0-100.
func target_for(home: Building) -> float:
	_prepare()
	return clampf(config.base_happiness + _add_modifiers(home, _no_reasons, false), 0.0, 100.0)


## The reasons behind a home's target, for the inspect panel: a list of
## {label: String, value: int}, starting with the base. Uses exactly the same
## maths as the monthly update, so the panel can never disagree with it.
func compute_breakdown(home_cell: Vector2i) -> Array[Dictionary]:
	var reasons: Array[Dictionary] = []
	var home: Building = _simulation.grid.get_building(home_cell)
	if home == null or not home.is_home():
		return reasons
	_prepare()
	reasons.append({"label": "Base", "value": roundi(config.base_happiness)})
	_add_modifiers(home, reasons, true)
	return reasons


## Adds up the modifiers. With `explain`, also lists each one in `reasons`.
## Reads the simulation's per-cell arrays directly, because this runs for
## every home every month (up to 4,096 of them).
func _add_modifiers(home: Building, reasons: Array[Dictionary], explain: bool) -> int:
	var index: int = home.cell.y * _simulation.grid.grid_size + home.cell.x
	return _modifiers_at(index, home.commute_jammed, _simulation.utility_problems(home), _simulation.get_cover_bits(),
		_simulation.land_value, _simulation.get_smoke_map(), reasons, explain)


func _modifiers_at(index: int, jammed: bool, problems: int, cover: PackedByteArray, land: PackedFloat32Array,
		smoke: PackedByteArray, reasons: Array[Dictionary], explain: bool) -> int:
	var sum: int = 0
	var bits: int = cover[index]
	if bits & Simulation.COVER_PARK:
		sum += _bonus
		if explain: reasons.append({"label": "Park nearby", "value": _bonus})
	if bits & Simulation.COVER_SCHOOL:
		sum += _bonus
		if explain: reasons.append({"label": "School nearby", "value": _bonus})
	if bits & Simulation.COVER_POLICE:
		sum += _bonus
		if explain: reasons.append({"label": "Police cover", "value": _bonus})
	if bits & Simulation.COVER_FIRE:
		sum += _bonus
		if explain: reasons.append({"label": "Fire cover", "value": _bonus})
	if land[index] > _land_threshold:
		sum += _land_bonus
		if explain: reasons.append({"label": "Valuable land", "value": _land_bonus})
	if smoke[index] == 1:
		sum -= _smoke_penalty
		if explain: reasons.append({"label": "Factory smoke", "value": -_smoke_penalty})
	if _jobless > 0:
		sum -= _jobless
		if explain: reasons.append({"label": "Unemployment %d%%" % roundi(_unemployment * 100.0), "value": -_jobless})
	if jammed:
		sum -= _jam_penalty
		if explain: reasons.append({"label": "Traffic jam", "value": -_jam_penalty})
	if bits & Simulation.COVER_COAL_SMOKE:
		sum -= _coal_penalty
		if explain: reasons.append({"label": "Coal smoke", "value": -_coal_penalty})
	if problems != 0:
		if problems & Simulation.UTILITY_NO_POWER:
			sum -= _no_power_penalty
			if explain: reasons.append({"label": "No power", "value": -_no_power_penalty})
		if problems & Simulation.UTILITY_NO_WATER:
			sum -= _no_water_penalty
			if explain: reasons.append({"label": "No water", "value": -_no_water_penalty})
		if problems & Simulation.UTILITY_DIRTY_WATER:
			sum -= _dirty_water_penalty
			if explain: reasons.append({"label": "Dirty water", "value": -_dirty_water_penalty})
		if problems & Simulation.UTILITY_NO_SEWAGE:
			sum -= _no_sewage_penalty
			if explain: reasons.append({"label": "No sewage", "value": -_no_sewage_penalty})
	return sum


## Copies the config numbers (and this month's unemployment) into plain
## variables, so the per-home maths doesn't look them up 4,096 times.
func _prepare() -> void:
	_unemployment = _simulation.unemployment_rate()
	_jobless = roundi(config.max_unemployment_penalty * _unemployment)
	_bonus = config.service_bonus
	_land_bonus = config.land_value_bonus
	_land_threshold = config.land_value_threshold
	_smoke_penalty = config.smoke_penalty
	_jam_penalty = config.jam_penalty
	_no_power_penalty = config.no_power_penalty
	_coal_penalty = config.coal_smoke_penalty
	_no_water_penalty = config.no_water_penalty
	_no_sewage_penalty = config.no_sewage_penalty
	_dirty_water_penalty = config.dirty_water_penalty


## New residents per month are multiplied by this: x0.5 at 0, x1.0 at 50, x1.5 at 100.
func growth_multiplier(happiness: float) -> float:
	return config.growth_min_multiplier + happiness / 100.0


func can_reach_level3(happiness: float) -> bool:
	return happiness >= config.level3_min_happiness


## True when residents move out of a home this unhappy.
func is_unhappy(happiness: float) -> bool:
	return happiness < config.leave_below
