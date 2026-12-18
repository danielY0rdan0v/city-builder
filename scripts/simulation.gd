class_name Simulation
extends Node
## Owns the city's money, population and demand, and runs the monthly
## simulation from section 3 of the design doc once every month.

signal month_passed(stats: Dictionary)
signal money_changed(amount: int)
signal time_state_changed(paused: bool, speed: int)
signal game_over()
## Sent at the end of each real monthly tick (not after loading), with the new month number.
signal month_ended(month: int)
## Sent whenever land value changes. One value (0 to 1) per cell, row by row.
signal land_value_changed(values: PackedFloat32Array)
## Sent once a month after traffic is worked out.
signal traffic_changed()
## Short news for the player, for example "A fire destroyed a home".
signal city_event(text: String)

enum State { PLAYING, PAUSED, GAME_OVER }

@export var grid: CityGrid
@export var sfx: Sfx
## Works out every home's happiness each month (a child node of this one).
@export var happiness: HappinessSystem
## Milestones, loans and the debt counter (see bank/bank.gd).
@export var bank: Bank
## Decides which buildings have power. Optional: without it everything works.
@export var power: PowerGrid
## Pipes, water and sewage. Optional: without it everything has water.
@export var water: WaterSystem

@export_group("Balance")
@export var starting_money: int = 20000
## Real seconds per month at normal speed.
@export var month_length: float = 10.0
## Homes within this many cells of a factory get smoke and can't level up.
@export var smoke_radius: int = 3
@export var max_level_ups_per_month: int = 5
## City population needed before buildings may reach level 2 and level 3.
@export var population_for_level_2: int = 100
@export var population_for_level_3: int = 400
@export var tax_per_resident: int = 2
@export var tax_per_job: int = 3

@export_group("Land value")
## Land value of a cell with nothing special around it.
@export_range(0.0, 1.0) var base_land_value: float = 0.35
## Parks raise land value within this many cells.
@export var park_radius: int = 4
## How much one park adds right next to it. It fades out towards park_radius.
@export var park_bonus: float = 0.3
## Parks together can add at most this much to one cell.
@export var max_park_bonus: float = 0.5
## Smoke from factories lowers land value by this much.
@export var smoke_penalty: float = 0.3
## Homes need at least this land value to reach level 3.
@export_range(0.0, 1.0) var land_value_for_level_3: float = 0.6

@export_group("Education")
## Share of a school's students that finish school each month.
@export_range(0.0, 1.0) var school_graduation_rate: float = 0.15
## Share of a university's students that finish university each month.
@export_range(0.0, 1.0) var university_graduation_rate: float = 0.1
## Offices need at least this share of educated people in the city to reach level 2.
@export_range(0.0, 1.0) var educated_share_for_office_level_2: float = 0.3
## Offices need at least this share of university graduates to reach level 3.
@export_range(0.0, 1.0) var graduate_share_for_office_level_3: float = 0.15
## Extra tax per month from each educated resident, and from each graduate on top.
@export var tax_bonus_educated: int = 1
@export var tax_bonus_graduate: int = 1

@export_group("Government")
## A city hall adds this share to all tax income.
@export_range(0.0, 1.0) var city_hall_tax_bonus: float = 0.1
## Crime and fires only start once the city has this many people.
@export var services_needed_from_population: int = 200
## Chance per month that a building of level 2 or more without fire cover burns down.
@export_range(0.0, 0.1) var fire_chance: float = 0.004
## Gets an "unlocked!" message when the city is big enough.
@export var city_hall_type: BuildingType

@export_group("Electricity")
## Months a new city (or an old save) gets before missing power has any effect.
@export_range(0, 120) var power_grace_start: int = 12
## Months a new city (or an old save) gets before missing water or sewage has any effect.
@export_range(0, 120) var water_grace_start: int = 12

@export_group("Traffic")
## A road counts as jammed when its traffic is above this share of its capacity.
@export var jam_threshold: float = 1.0

var money: int = 0
var month: int = 1
var population: int = 0
var factory_jobs: int = 0
var office_jobs: int = 0
var filled_jobs: int = 0
var demand_homes: float = 0.0
var demand_factories: float = 0.0
var demand_offices: float = 0.0
var state: State = State.PLAYING
var speed: int = 1

## Homes that have a factory within the smoke radius, worked out once per month.
var _smoky_homes: Dictionary[Building, bool] = {}
## Land value of every cell, 0 to 1. Index = cell.y * grid_size + cell.x.
var land_value := PackedFloat32Array()
var _land_value_dirty: bool = false
## 1 for every cell that has factory smoke. Worked out together with land value.
var _smoke_map := PackedByteArray()
var educated: int = 0
var graduates: int = 0
## Share of homes inside a police station's range (1 while the city is small).
var safety: float = 1.0
var has_city_hall: bool = false
var rng := RandomNumberGenerator.new()
## Bit flags per cell: which of parks, schools, police and fire reach it.
## One byte per cell keeps the monthly happiness loop fast.
const COVER_PARK: int = 1
const COVER_SCHOOL: int = 2
const COVER_POLICE: int = 4
const COVER_FIRE: int = 8
## Smoke from a coal power plant (any building type with smoke_radius > 0).
const COVER_COAL_SMOKE: int = 16
const UTILITY_NO_POWER: int = 1
const UTILITY_NO_WATER: int = 2
const UTILITY_NO_SEWAGE: int = 4
const UTILITY_DIRTY_WATER: int = 8
var cover_bits := PackedByteArray()
var _cover_dirty: bool = true
var _announced_unlocks: Dictionary[StringName, bool] = {}

## Share of commuters who get to work without a traffic jam (1 = no jams).
## Months left before buildings without power stop working. 0 = power is needed now.
var power_grace_months: int = 12
## Months left before buildings without water or sewage suffer. 0 = needed now.
var water_grace_months: int = 12
var traffic_score: float = 1.0
## Start of the current timing lap in run_month (for the F3 panel).
var _lap_start: int = 0
## Per cell (index = y * grid_size + x), worked out every month:
## traffic_load = commuters passing, traffic_dist = road steps to the nearest
## workplace (-1 = no road or no way to work), traffic_next = the next road cell
## on the way to work (-1 = arrived).
var traffic_load := PackedFloat32Array()
var traffic_dist := PackedInt32Array()
var traffic_next := PackedInt32Array()
var _timer: Timer


func _ready() -> void:
	money = starting_money
	power_grace_months = power_grace_start
	water_grace_months = water_grace_start
	if power != null:
		# Who has power decides which services cover; work it out again later.
		power.power_changed.connect(func(_w: int, _p: int, _u: int) -> void: _cover_dirty = true)
	_timer = Timer.new()
	_timer.wait_time = month_length
	_timer.timeout.connect(_on_month_timer)
	add_child(_timer)
	_timer.start()
	_update_demand(_count())
	if bank != null:
		bank.bank_lost.connect(lose)
	grid.building_placed.connect(_on_grid_changed)
	grid.building_removed.connect(_on_grid_changed)
	_recompute_land_value()
	# Tell the HUD the starting values once everything is ready.
	_emit_stats.call_deferred(0)
	money_changed.emit.call_deferred(money)
	time_state_changed.emit.call_deferred(false, speed)


# --- Money -----------------------------------------------------------------

## True when this building works as far as power goes: it has power, or the
## city is still in its grace months.
func has_power(building: Building) -> bool:
	return power == null or power_grace_months > 0 or building.powered


func has_water(building: Building) -> bool:
	return water == null or water_grace_months > 0 or building.has_water


func has_sewage(building: Building) -> bool:
	return water == null or water_grace_months > 0 or building.has_sewage


func has_dirty_water(building: Building) -> bool:
	return water != null and water_grace_months <= 0 and building.has_water and building.dirty_water


## Bits for the happiness modifiers (see UTILITY_*): what this building lacks right now.
func utility_problems(building: Building) -> int:
	var bits: int = 0
	if not has_power(building):
		bits |= UTILITY_NO_POWER
	if not has_water(building):
		bits |= UTILITY_NO_WATER
	elif has_dirty_water(building):
		bits |= UTILITY_DIRTY_WATER
	if not has_sewage(building):
		bits |= UTILITY_NO_SEWAGE
	return bits


## Jobs a workplace can fill this month: none without water, half without sewage.
func workable_jobs(workplace: Building) -> int:
	if not workplace.connected or not has_power(workplace) or not has_water(workplace):
		return 0
	var jobs: int = workplace.capacity()
	return jobs if has_sewage(workplace) else jobs / 2


func can_afford(amount: int) -> bool:
	return money >= amount


## Takes money away. Returns false (and spends nothing) if there isn't enough.
func spend(amount: int) -> bool:
	if amount > money:
		return false
	money -= amount
	money_changed.emit(money)
	return true


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money)


# --- Time ------------------------------------------------------------------

func can_build() -> bool:
	return state != State.GAME_OVER


func is_paused() -> bool:
	return state == State.PAUSED


func toggle_pause() -> void:
	if state == State.PLAYING:
		set_paused(true)
	elif state == State.PAUSED:
		set_paused(false)


func set_paused(value: bool) -> void:
	if state == State.GAME_OVER:
		return
	state = State.PAUSED if value else State.PLAYING
	_timer.paused = value
	time_state_changed.emit(value, speed)


## 1 = normal, 3 = three times faster. Changing speed also unpauses.
func set_speed(new_speed: int) -> void:
	speed = maxi(1, new_speed)
	# Keep how far we are into the current month, just make the rest go faster.
	var progress: float = 1.0 - _timer.time_left / _timer.wait_time if not _timer.is_stopped() else 0.0
	_timer.start(month_length / speed * (1.0 - progress))
	set_paused(false)
	time_state_changed.emit(is_paused(), speed)


## The bank has taken the city (6 months in debt). Shows the game over screen.
func lose() -> void:
	if state == State.GAME_OVER:
		return
	state = State.GAME_OVER
	_timer.stop()
	game_over.emit()


func restart() -> void:
	# Reloading the scene frees every building and resets every value.
	get_tree().reload_current_scene()


func _on_grid_changed(_building: Building) -> void:
	_cover_dirty = true
	# Many cells can change in one frame (a long road), so work it out once, later.
	if not _land_value_dirty:
		_land_value_dirty = true
		_recompute_land_value.call_deferred()


func get_land_value(cell: Vector2i) -> float:
	if not grid.is_in_bounds(cell) or land_value.is_empty():
		return 0.0
	return land_value[cell.y * grid.grid_size + cell.x]


## Parks add value around them, factory smoke takes it away.
func _recompute_land_value() -> void:
	_land_value_dirty = false
	var size: int = grid.grid_size
	var park_bonuses := PackedFloat32Array()
	park_bonuses.resize(size * size)
	var smoky := PackedByteArray()
	smoky.resize(size * size)
	# Only cells near a park or factory differ from the base value, so the
	# big map is filled in one go and just those cells are worked out.
	var touched := PackedInt32Array()
	for park: Building in grid.buildings_of_kind(BuildingType.Kind.PARK):
		for dx: int in range(-park_radius, park_radius + 1):
			for dy: int in range(-park_radius, park_radius + 1):
				var cell: Vector2i = park.cell + Vector2i(dx, dy)
				if not grid.is_in_bounds(cell):
					continue
				var distance: float = Vector2(dx, dy).length()
				if distance > park_radius + 0.5:
					continue
				var falloff: float = 1.0 - distance / (park_radius + 1.0)
				park_bonuses[cell.y * size + cell.x] += park_bonus * falloff
				touched.append(cell.y * size + cell.x)
	for factory: Building in grid.buildings_of_kind(BuildingType.Kind.FACTORY):
		for dx: int in range(-smoke_radius, smoke_radius + 1):
			for dy: int in range(-smoke_radius, smoke_radius + 1):
				var cell: Vector2i = factory.cell + Vector2i(dx, dy)
				if grid.is_in_bounds(cell):
					smoky[cell.y * size + cell.x] = 1
					touched.append(cell.y * size + cell.x)
	_smoke_map = smoky
	land_value.resize(size * size)
	land_value.fill(clampf(base_land_value, 0.0, 1.0))
	for i: int in touched:
		var value: float = base_land_value + minf(park_bonuses[i], max_park_bonus)
		if smoky[i] == 1:
			value -= smoke_penalty
		land_value[i] = clampf(value, 0.0, 1.0)
	land_value_changed.emit(land_value)


func _on_month_timer() -> void:
	run_month()
	# set_speed may have shortened this one month; make the next ones full length.
	var wanted: float = month_length / speed
	if not is_equal_approx(_timer.wait_time, wanted):
		_timer.start(wanted)


# --- The monthly simulation ------------------------------------------------

## Runs steps 1 to 8 of the monthly simulation once.
func run_month() -> void:
	if state == State.GAME_OVER:
		return
	var month_start: int = Time.get_ticks_usec()
	_lap_start = month_start

	# 1. Count up.
	var city: Dictionary = _count()
	var homes: Array[Building] = city.homes
	var factories: Array[Building] = city.factories
	var offices: Array[Building] = city.offices
	var total_jobs: int = factory_jobs + office_jobs
	_lap("count")
	if power != null:
		power.recompute()
		_cover_dirty = true
	_lap("power")
	if water != null:
		water.recompute()
	_lap("water")

	if _land_value_dirty or _smoke_map.is_empty():
		_recompute_land_value()
	_smoky_homes.clear()
	var size: int = grid.grid_size
	for home: Building in homes:
		if _smoke_map[home.cell.y * size + home.cell.x] == 1:
			_smoky_homes[home] = true
	_lap("land value")

	_refresh_covers()
	safety = _compute_safety(homes)
	_lap("covers")

	# 2. Demand, then happiness (moving in uses it). Happiness uses last
	# month's jobs and traffic jams, and this month's smoke, land value and cover.
	_update_demand(city)
	happiness.update_month(homes)
	_lap("happiness")

	# 3. Moving in. Happy homes fill faster (x0.5 at happiness 0, x1.5 at 100).
	if demand_homes > 0.0:
		for home: Building in homes:
			var free: int = home.free_space()
			# Nobody moves into a home people are leaving.
			if home.connected and free > 0 and not happiness.is_unhappy(home.happiness) \
					and has_power(home) and has_water(home):
				var arrivals: int = maxi(1, roundi(free * 0.25 * demand_homes * happiness.growth_multiplier(home.happiness)))
				home.occupants += mini(arrivals, free)
	population = _sum_occupants(homes)

	# 3b. Unhappy homes lose residents. An empty home stays and can fill up again.
	for home: Building in homes:
		if happiness.is_unhappy(home.happiness) and home.occupants > 0:
			home.occupants = maxi(0, home.occupants - happiness.config.leave_per_month)
	population = _sum_occupants(homes)

	# 4. Moving out: the fullest homes lose 1 resident each, at most 5% of people.
	if population > total_jobs + 10:
		var by_size: Array[Building] = homes.duplicate()
		by_size.sort_custom(func(a: Building, b: Building) -> bool: return a.occupants > b.occupants)
		var leaving: int = mini(maxi(1, floori(population * 0.05)), by_size.size())
		for i: int in leaving:
			by_size[i].occupants = maxi(0, by_size[i].occupants - 1)
	population = maxi(0, _sum_occupants(homes))
	for home: Building in homes:
		home.clamp_education()
	_lap("moving")

	# 5b. Education: schools and universities teach the people around them.
	_educate(city.services, homes)
	_lap("education")

	# 5. Jobs.
	filled_jobs = _assign_jobs(homes, factories, offices)
	_lap("jobs")

	# 5c. Traffic: everyone drives to the nearest job along the roads.
	_compute_traffic(homes, factories, offices)
	_lap("traffic search")

	# 6. Money. Homes without a road keep their people but pay no tax.
	# People on valuable land pay more: from 75% (land value 0) to 125% (land value 1).
	var resident_tax: float = 0.0
	for home: Building in homes:
		if home.connected:
			resident_tax += home.occupants * tax_per_resident * (0.75 + 0.5 * get_land_value(home.cell))
			resident_tax += home.educated * tax_bonus_educated + home.graduates * tax_bonus_graduate
	var income: int = roundi(resident_tax) + filled_jobs * tax_per_job
	if has_city_hall:
		income = roundi(income * (1.0 + city_hall_tax_bonus))
	var upkeep: int = grid.total_upkeep
	var change: int = income - upkeep
	money += change

	# 7. Level-ups.
	var level_ups: int = _level_up(homes, factories, offices)
	_lap("money and levels")

	# 7b. Fires in buildings that no fire station covers.
	_start_fires(homes, factories, offices)
	_lap("fires")

	# 8. Bank: milestone bonuses, loan payments and the debt counter. The game
	# never ends by itself any more; only the bank can end it (see Bank).
	if bank != null:
		var bank_change: int = bank.on_month_tick(money, population)
		money += bank_change
		change += bank_change
	month += 1
	if power_grace_months > 0:
		power_grace_months -= 1
		if power_grace_months == 0:
			city_event.emit("Power is now needed: buildings without power stop working.")
	if water_grace_months > 0 and water != null:
		water_grace_months -= 1
		if water_grace_months == 0:
			city_event.emit("Water and sewage are now needed.")
	_announce_unlocks()
	_lap("bank")
	_emit_stats(change, income, upkeep, level_ups)
	money_changed.emit(money)
	_lap("signals")
	var month_ms: float = PerfStats.since(month_start)
	PerfStats.set_last("month: total", month_ms)
	PerfStats.add("month", month_ms)
	month_ended.emit(month)


## For the F3 panel: time since the last lap, saved as "month: <label>".
func _lap(label: String) -> void:
	var now: int = Time.get_ticks_usec()
	PerfStats.set_last("month: " + label, (now - _lap_start) / 1000.0)
	_lap_start = now


func _count() -> Dictionary:
	var homes: Array[Building] = grid.buildings_of_kind(BuildingType.Kind.HOME)
	var factories: Array[Building] = grid.buildings_of_kind(BuildingType.Kind.FACTORY)
	var offices: Array[Building] = grid.buildings_of_kind(BuildingType.Kind.OFFICE)
	var services: Array[Building] = []
	services.append_array(grid.buildings_of_kind(BuildingType.Kind.SCHOOL))
	services.append_array(grid.buildings_of_kind(BuildingType.Kind.UNIVERSITY))
	var government: Array[Building] = []
	for kind: BuildingType.Kind in [BuildingType.Kind.CITY_HALL, BuildingType.Kind.POLICE, BuildingType.Kind.FIRE]:
		government.append_array(grid.buildings_of_kind(kind))
	factory_jobs = 0
	office_jobs = 0
	for factory: Building in factories:
		factory_jobs += factory.capacity()
	for office: Building in offices:
		office_jobs += office.capacity()
	population = _sum_occupants(homes)
	# Copies, so buildings that burn down this month don't change the lists mid-loop.
	return {"homes": homes.duplicate(), "factories": factories.duplicate(), "offices": offices.duplicate(),
		"roads": grid.count_of_kind(BuildingType.Kind.ROAD),
		"parks": grid.count_of_kind(BuildingType.Kind.PARK),
		"services": services, "government": government}


func _update_demand(_city: Dictionary) -> void:
	# Floats on purpose: integer division would make these 0 most of the time.
	var people: float = float(population)
	demand_homes = clampf((float(factory_jobs + office_jobs) - people + 20.0) / 50.0, -1.0, 1.0)
	demand_factories = clampf((people * 0.6 - float(factory_jobs)) / 40.0, -1.0, 1.0)
	demand_offices = clampf((people * 0.4 - float(office_jobs)) / 40.0, -1.0, 1.0)


func has_smoke(cell: Vector2i) -> bool:
	if _land_value_dirty or _smoke_map.is_empty():
		_recompute_land_value()
	if not grid.is_in_bounds(cell):
		return false
	return _smoke_map[cell.y * grid.grid_size + cell.x] == 1


## Workers fill factory jobs first, then office jobs, nearest workplaces first.
## "Nearest" means nearest to the middle of where people live (straight line).
## Returns how many jobs were filled.
func _assign_jobs(homes: Array[Building], factories: Array[Building], offices: Array[Building]) -> int:
	var workers: int = population
	var centre := Vector2.ZERO
	if population > 0:
		for home: Building in homes:
			centre += Vector2(home.cell) * home.occupants
		centre /= population
	var filled: int = 0
	for group: Array[Building] in [factories, offices]:
		for workplace: Building in _sorted_by_distance(group, centre):
			var take: int = mini(workers, workable_jobs(workplace))
			workplace.occupants = take
			workers -= take
			filled += take
	return filled


## Buildings sorted from nearest to furthest (whole cells), without a slow custom sort:
## each building goes into a "bucket" for its distance, then the buckets are read in order.
func _sorted_by_distance(group: Array[Building], centre: Vector2) -> Array[Building]:
	var buckets: Array[Array] = []
	buckets.resize(grid.grid_size * 2)
	for building: Building in group:
		var distance: int = mini(int(centre.distance_to(Vector2(building.cell))), buckets.size() - 1)
		if buckets[distance] == null:
			buckets[distance] = []
		buckets[distance].append(building)
	var result: Array[Building] = []
	for bucket: Variant in buckets:
		if bucket != null:
			result.append_array(bucket)
	return result


## Returns how many buildings went up a level this month.
func _level_up(homes: Array[Building], factories: Array[Building], offices: Array[Building]) -> int:
	var candidates: Array[Building] = _join(homes, factories, offices)
	candidates.shuffle()
	var count: int = 0
	for building: Building in candidates:
		if count >= max_level_ups_per_month:
			break
		if can_level_up(building):
			building.set_level(building.level + 1)
			count += 1
	if count > 0 and sfx != null:
		sfx.play_chime()
	return count


func can_level_up(building: Building) -> bool:
	if building.level >= building.type.max_level() or not building.connected:
		return false
	if building.occupants < ceili(building.capacity() * 0.9):
		return false
	var needed_population: int = population_for_level_2 if building.level == 1 else population_for_level_3
	if population < needed_population:
		return false
	if building.type.kind == BuildingType.Kind.OFFICE:
		if building.level == 1 and educated_share() < educated_share_for_office_level_2:
			return false
		if building.level == 2 and graduate_share() < graduate_share_for_office_level_3:
			return false
	if building.is_home() and _smoky_homes.has(building):
		return false
	if building.is_home() and building.level == 2 and get_land_value(building.cell) < land_value_for_level_3:
		return false
	if building.is_home() and building.level == 2 and not happiness.can_reach_level3(building.happiness):
		return false
	return true


# --- Saving -----------------------------------------------------------------

func to_save_data() -> Dictionary:
	return {
		"money": money,
		"month": month,
		"power_grace": power_grace_months,
		"water_grace": water_grace_months,
		"announced": _announced_unlocks.keys().map(func(k: StringName) -> String: return String(k)),
	}


## Restores the numbers from a save, after the buildings are back on the grid.
func from_save_data(data: Dictionary) -> void:
	money = int(data.get("money", starting_money))
	month = int(data.get("month", 1))
	# Saves from before electricity get the full grace, like a new city.
	power_grace_months = int(data.get("power_grace", power_grace_start))
	water_grace_months = int(data.get("water_grace", water_grace_start))
	# Older saves also have "months_in_debt" and "has_won"; the Bank keeps the
	# debt counter now and there is no win, so those are ignored.
	_announced_unlocks.clear()
	for key: Variant in data.get("announced", []):
		_announced_unlocks[StringName(str(key))] = true
	if state == State.GAME_OVER:
		state = State.PLAYING
		_timer.paused = false
		if _timer.is_stopped():
			_timer.start(month_length / speed)
	var city: Dictionary = _count()
	_update_demand(city)
	if power != null:
		power.recompute()
	if water != null:
		water.recompute()
	_refresh_covers()
	educated = 0
	graduates = 0
	for home: Building in city.homes:
		educated += home.educated
		graduates += home.graduates
	_recompute_land_value()
	happiness.recompute_city(city.homes)
	_emit_stats(0)
	money_changed.emit(money)
	time_state_changed.emit(is_paused(), speed)


# --- Traffic ----------------------------------------------------------------

## How busy a road cell is: 0 = empty, 1 = full, above 1 = jammed.
## Uses the road's real flow, so crossroads without lights fill up sooner.
func congestion_at(index: int) -> float:
	if traffic_load.is_empty() or grid.road_capacity[index] == 0:
		return 0.0
	return traffic_load[index] / maxf(1.0, grid.road_flow[index])


## Works traffic out again right now (after one way roads or a roundabout
## changed), so cars use the new routes before the month ends.
func refresh_traffic() -> void:
	_compute_traffic(grid.buildings_of_kind(BuildingType.Kind.HOME),
		grid.buildings_of_kind(BuildingType.Kind.FACTORY), grid.buildings_of_kind(BuildingType.Kind.OFFICE))


## 1. A search ("breadth-first search") spreads out along the roads from every
##    workplace with workers, so each road cell learns the shortest way to a job.
## 2. Each home puts its residents on its own road cell.
## 3. Going from the furthest cells back to the workplaces, each cell passes its
##    commuters on to the next cell. That gives the traffic on every road.
## 4. A home's commute is jammed if any road on its way is over capacity.
func _compute_traffic(homes: Array[Building], factories: Array[Building], offices: Array[Building]) -> void:
	# Local copies are faster to work with in GDScript; they are stored at the end.
	var size: int = grid.grid_size
	var cell_count: int = size * size
	var capacity: PackedInt32Array = grid.road_capacity
	var out: PackedByteArray = grid.road_out
	var flow: PackedFloat32Array = grid.road_flow
	var dist := PackedInt32Array()
	dist.resize(cell_count)
	dist.fill(-1)
	var next_cell := PackedInt32Array()
	next_cell.resize(cell_count)
	next_cell.fill(-1)
	var passing := PackedFloat32Array()
	passing.resize(cell_count)
	var order := PackedInt32Array()

	for group: Array[Building] in [factories, offices]:
		for workplace: Building in group:
			if not workplace.connected or workplace.occupants == 0:
				continue
			# Every road along the building's edges (8 of them for a 2 x 2).
			for index: int in workplace.around:
				if index >= 0 and capacity[index] > 0 and dist[index] == -1:
					dist[index] = 0
					order.append(index)

	var head: int = 0
	while head < order.size():
		var current: int = order[head]
		head += 1
		var x: int = current % size
		var d: int = dist[current] + 1
		# The search runs backwards from the jobs: a neighbour joins if a car
		# may drive from it into this cell (road_out has one way roads and
		# roundabouts in it). Bits: 1 N, 2 E, 4 S, 8 W.
		if x < size - 1 and out[current + 1] & 8 and dist[current + 1] == -1:
			dist[current + 1] = d
			next_cell[current + 1] = current
			order.append(current + 1)
		if x > 0 and out[current - 1] & 2 and dist[current - 1] == -1:
			dist[current - 1] = d
			next_cell[current - 1] = current
			order.append(current - 1)
		if current + size < cell_count and out[current + size] & 1 and dist[current + size] == -1:
			dist[current + size] = d
			next_cell[current + size] = current
			order.append(current + size)
		if current - size >= 0 and out[current - size] & 4 and dist[current - size] == -1:
			dist[current - size] = d
			next_cell[current - size] = current
			order.append(current - size)

	var start_cells := PackedInt32Array()
	var start_people := PackedInt32Array()
	var start_homes: Array[Building] = []
	var commuters: int = 0
	var stranded: int = 0
	for home: Building in homes:
		home.commute_jammed = false
		if home.occupants == 0 or not home.connected:
			continue
		commuters += home.occupants
		var best: int = -1
		for index: int in home.around:
			if index >= 0 and dist[index] >= 0 and (best == -1 or dist[index] < dist[best]):
				best = index
		if best == -1:
			stranded += home.occupants
			continue
		passing[best] += home.occupants
		start_cells.append(best)
		start_people.append(home.occupants)
		start_homes.append(home)

	for i: int in range(order.size() - 1, -1, -1):
		var index: int = order[i]
		if next_cell[index] >= 0:
			passing[next_cell[index]] += passing[index]

	# Worst congestion on the way to work, starting from each road cell.
	var worst := PackedFloat32Array()
	worst.resize(cell_count)
	for index: int in order:
		var here: float = passing[index] / maxf(1.0, flow[index])
		var after: int = next_cell[index]
		worst[index] = maxf(here, worst[after]) if after >= 0 else here

	# Before the first workplace opens nobody has a job to drive to, so nobody is stuck yet.
	if order.is_empty():
		stranded = 0
	var jammed: int = stranded
	for i: int in start_cells.size():
		if worst[start_cells[i]] > jam_threshold:
			jammed += start_people[i]
			# Remembered for happiness: this home's way to work was jammed.
			start_homes[i].commute_jammed = true
	traffic_score = 1.0 - float(jammed) / commuters if commuters > 0 else 1.0
	traffic_dist = dist
	traffic_next = next_cell
	traffic_load = passing
	traffic_changed.emit()


# --- Government -------------------------------------------------------------

## Can this type be built right now? Returns "" if yes, or the reason why not.
func unlock_problem(type: BuildingType) -> String:
	if population < type.unlock_population:
		return "Needs %d people" % type.unlock_population
	if type.requires_city_hall and not _city_has(BuildingType.Kind.CITY_HALL):
		return "Build a city hall first"
	if type.unique:
		for building: Building in grid.buildings_of_kind(type.kind):
			if building.type == type:
				return "Only one allowed"
	return ""


func _city_has(kind: BuildingType.Kind) -> bool:
	return grid.count_of_kind(kind) > 0


func is_covered_by_police(cell: Vector2i) -> bool:
	return is_covered(cell, BuildingType.Kind.POLICE)


func is_covered_by_fire(cell: Vector2i) -> bool:
	return is_covered(cell, BuildingType.Kind.FIRE)


# --- Reach and cover (one rule for parks, schools, police and fire) ----------

## How far a building reaches, in cells. Parks use park_radius; services use
## their type's service_radius (0 = the whole city). The placement ring uses
## this too, so the ring always matches the real cover.
func get_reach_radius(type: BuildingType) -> int:
	if type.kind == BuildingType.Kind.PARK:
		return park_radius
	return type.service_radius


## The one reach rule: a cell is reached when its centre is within `radius`
## cells of the building's centre.
static func in_reach(offset: Vector2i, radius: int) -> bool:
	return offset.x * offset.x + offset.y * offset.y <= radius * radius


## Is this cell reached by a park, school, police or fire station?
func is_covered(cell: Vector2i, kind: BuildingType.Kind) -> bool:
	if _cover_dirty:
		_refresh_covers()
	if not grid.is_in_bounds(cell):
		return false
	return cover_bits[cell.y * grid.grid_size + cell.x] & cover_bit(kind) != 0


static func cover_bit(kind: BuildingType.Kind) -> int:
	match kind:
		BuildingType.Kind.PARK:
			return COVER_PARK
		BuildingType.Kind.SCHOOL:
			return COVER_SCHOOL
		BuildingType.Kind.POLICE:
			return COVER_POLICE
		BuildingType.Kind.FIRE:
			return COVER_FIRE
	return 0


## Up-to-date cover flags for every cell (see cover_bits).
func get_cover_bits() -> PackedByteArray:
	if _cover_dirty:
		_refresh_covers()
	return cover_bits


## Up-to-date smoke map: 1 where a factory's smoke reaches, else 0.
func get_smoke_map() -> PackedByteArray:
	if _land_value_dirty or _smoke_map.is_empty():
		_recompute_land_value()
	return _smoke_map


## Works out which cells parks, schools, police and fire stations reach.
## Parks need no road; schools and stations only work while they touch a road.
func _refresh_covers() -> void:
	_cover_dirty = false
	has_city_hall = grid.buildings_of_kind(BuildingType.Kind.CITY_HALL).any(has_power)
	var size: int = grid.grid_size
	var bits := PackedByteArray()
	bits.resize(size * size)
	for kind: BuildingType.Kind in [BuildingType.Kind.PARK, BuildingType.Kind.SCHOOL,
			BuildingType.Kind.POLICE, BuildingType.Kind.FIRE]:
		var bit: int = cover_bit(kind)
		for building: Building in grid.buildings_of_kind(kind):
			if kind != BuildingType.Kind.PARK and (not building.connected or not has_power(building)):
				continue
			var radius: int = get_reach_radius(building.type)
			if radius <= 0:
				# Reaches the whole city.
				for i: int in bits.size():
					bits[i] |= bit
				continue
			for dx: int in range(-radius, radius + 1):
				for dy: int in range(-radius, radius + 1):
					var cell: Vector2i = building.cell + Vector2i(dx, dy)
					if in_reach(Vector2i(dx, dy), radius) and grid.is_in_bounds(cell):
						bits[cell.y * size + cell.x] |= bit
	# Coal smoke: a circle around the middle of the plant.
	for plant: Building in grid.buildings_of_kind(BuildingType.Kind.POWER):
		var smoke: int = plant.type.smoke_radius
		if smoke <= 0:
			continue
		var middle: Vector2i = plant.cell + plant.footprint / 2
		for dx: int in range(-smoke, smoke + 1):
			for dy: int in range(-smoke, smoke + 1):
				var cell: Vector2i = middle + Vector2i(dx, dy)
				if in_reach(Vector2i(dx, dy), smoke) and grid.is_in_bounds(cell):
					bits[cell.y * size + cell.x] |= COVER_COAL_SMOKE
	cover_bits = bits


## Share of residents without a job last month, 0 to 1 (0 when nobody lives here).
func unemployment_rate() -> float:
	if population <= 0:
		return 0.0
	return clampf(1.0 - float(filled_jobs) / population, 0.0, 1.0)


func _compute_safety(homes: Array[Building]) -> float:
	if population < services_needed_from_population or homes.is_empty():
		return 1.0
	var safe: int = 0
	for home: Building in homes:
		if is_covered(home.cell, BuildingType.Kind.POLICE):
			safe += 1
	return float(safe) / homes.size()


func _start_fires(homes: Array[Building], factories: Array[Building], offices: Array[Building]) -> void:
	if population < services_needed_from_population:
		return
	for building: Building in _join(homes, factories, offices):
		if building.level < 2 or is_covered(building.cell, BuildingType.Kind.FIRE):
			continue
		if rng.randf() < fire_chance:
			city_event.emit("A fire destroyed a %s. Build a fire station nearby!" % building.type.display_name.to_lower())
			grid.remove(building.cell)


func _announce_unlocks() -> void:
	var type: BuildingType = city_hall_type
	if type != null and not _announced_unlocks.has(type.id) and population >= type.unlock_population:
		_announced_unlocks[type.id] = true
		city_event.emit("%s unlocked!" % type.display_name)


func educated_share() -> float:
	return float(educated) / population if population > 0 else 0.0


func graduate_share() -> float:
	return float(graduates) / population if population > 0 else 0.0


## Homes a service building reaches: within its radius, or the whole city if the radius is 0.
func homes_served_by(service: Building, homes: Array[Building]) -> Array[Building]:
	var radius: int = get_reach_radius(service.type)
	if radius <= 0:
		return homes
	var result: Array[Building] = []
	for dx: int in range(-radius, radius + 1):
		for dy: int in range(-radius, radius + 1):
			if not in_reach(Vector2i(dx, dy), radius):
				continue
			var other: Building = grid.get_building(service.cell + Vector2i(dx, dy))
			# A big home covers several cells: add it once.
			if other != null and other.is_home() and (not other.is_multi_cell() or not result.has(other)):
				result.append(other)
	return result


## Each school takes uneducated residents near it as students (up to its seats),
## and each month some of them finish school. Universities do the same with
## educated residents anywhere in the city, turning them into graduates.
func _educate(services: Array[Building], homes: Array[Building]) -> void:
	for service: Building in services:
		service.occupants = 0
		if not service.connected or not has_power(service):
			continue
		var is_university: bool = service.type.kind == BuildingType.Kind.UNIVERSITY
		var seats: int = service.capacity()
		var learners: Array[Building] = []
		var counts: Array[int] = []
		for home: Building in homes_served_by(service, homes):
			if seats <= 0:
				break
			var can_learn: int = (home.educated - home.graduates) if is_university else (home.occupants - home.educated)
			var take: int = mini(can_learn, seats)
			if take > 0:
				learners.append(home)
				counts.append(take)
				seats -= take
		service.occupants = service.capacity() - seats
		var rate: float = university_graduation_rate if is_university else school_graduation_rate
		var finishing: int = ceili(service.occupants * rate)
		for i: int in learners.size():
			if finishing <= 0:
				break
			var done: int = mini(counts[i], finishing)
			if is_university:
				learners[i].graduates += done
			else:
				learners[i].educated += done
			finishing -= done
	educated = 0
	graduates = 0
	for home: Building in homes:
		home.clamp_education()
		educated += home.educated
		graduates += home.graduates


func _join(a: Array[Building], b: Array[Building], c: Array[Building]) -> Array[Building]:
	var result: Array[Building] = []
	result.append_array(a)
	result.append_array(b)
	result.append_array(c)
	return result


func _sum_occupants(buildings: Array[Building]) -> int:
	var total: int = 0
	for building: Building in buildings:
		total += building.occupants
	return total


func _emit_stats(money_change: int, income: int = 0, upkeep: int = 0, level_ups: int = 0) -> void:
	month_passed.emit({
		"month": month,
		"money": money,
		"money_change": money_change,
		"income": income,
		"upkeep": upkeep,
		"population": population,
		"factory_jobs": factory_jobs,
		"office_jobs": office_jobs,
		"filled_jobs": filled_jobs,
		"demand_homes": demand_homes,
		"demand_factories": demand_factories,
		"demand_offices": demand_offices,
		"happiness": happiness.city_happiness,
		"level_ups": level_ups,
		"months_in_debt": bank.debt_months if bank != null else 0,
		"educated": educated,
		"graduates": graduates,
		"safety": safety,
		"traffic": traffic_score,
		"has_city_hall": has_city_hall,
	})
