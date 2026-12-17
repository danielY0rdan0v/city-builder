class_name LandPlots
extends Node
## The world is cut into square plots (4 x 4 plots of 64 x 64 cells). The city
## starts with one plot next to the river and buys the plots around it.

signal plot_bought(plot: Vector2i)
## Sent when owned plots change in any way (bought, loaded, new game).
signal changed
## Sent when a new start plot is set (new game or a loaded save): the camera jumps there.
signal reset

enum State { OWNED, BUYABLE, LOCKED, FAR }

@export var world: WorldMap
@export var simulation: Simulation
@export var bank: Bank
## Cells along each side of one plot.
@export var plot_cells: int = 64
## Price of the first plot bought, in dollars.
@export var base_price: int = 15000
## Each plot owned multiplies the price by this.
@export_range(1.0, 3.0, 0.05) var price_factor: float = 1.6
## Milestone index (0 Village, 1 Small town, 2 Town, 3 City ...) needed for a
## plot this many plots away from the start plot (diagonal steps count as 1).
@export var milestone_for_distance: Array[int] = [0, 0, 2, 3]

var start_plot: Vector2i = Vector2i.ZERO
## 1 = owned. Index = plot.y * plots_per_side() + plot.x.
var owned := PackedByteArray()


func plots_per_side() -> int:
	return maxi(1, world.world_size / plot_cells)


func plot_of(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x / plot_cells, cell.y / plot_cells)


func plot_index(plot: Vector2i) -> int:
	return plot.y * plots_per_side() + plot.x


func is_valid_plot(plot: Vector2i) -> bool:
	var n: int = plots_per_side()
	return plot.x >= 0 and plot.y >= 0 and plot.x < n and plot.y < n


func is_owned(plot: Vector2i) -> bool:
	return is_valid_plot(plot) and not owned.is_empty() and owned[plot_index(plot)] == 1


func owns_cell(cell: Vector2i) -> bool:
	return is_owned(plot_of(cell))


func owned_count() -> int:
	var count: int = 0
	for value: int in owned:
		count += value
	return count


## The price of the next plot: base x factor^(owned - 1).
func price() -> int:
	return int(round(base_price * pow(price_factor, maxi(0, owned_count() - 1))))


## How far a plot is from the start plot, counting diagonal steps as 1.
func distance(plot: Vector2i) -> int:
	return maxi(absi(plot.x - start_plot.x), absi(plot.y - start_plot.y))


func required_milestone(plot: Vector2i) -> int:
	var d: int = distance(plot)
	if milestone_for_distance.is_empty():
		return 0
	return milestone_for_distance[mini(d, milestone_for_distance.size() - 1)]


func touches_owned(plot: Vector2i) -> bool:
	for offset: Vector2i in CityGrid.NEIGHBORS:
		if is_owned(plot + offset):
			return true
	return false


func state_of(plot: Vector2i) -> State:
	if is_owned(plot):
		return State.OWNED
	if not touches_owned(plot):
		return State.FAR
	if bank != null and bank.milestone_index < required_milestone(plot):
		return State.LOCKED
	return State.BUYABLE


## Why this plot can't be bought right now, or "" if it can.
func problem(plot: Vector2i) -> String:
	match state_of(plot):
		State.OWNED:
			return "Already yours"
		State.FAR:
			return "Buy a plot next to it first"
		State.LOCKED:
			return "Needs %s" % milestone_name(required_milestone(plot))
	if simulation != null and simulation.money < price():
		return "Not enough money"
	return ""


func milestone_name(index: int) -> String:
	if bank != null and bank.milestone_list != null and index < bank.milestone_list.milestones.size():
		return bank.milestone_list.milestones[index].display_name
	return "milestone %d" % index


func buy(plot: Vector2i) -> bool:
	if problem(plot) != "":
		return false
	if not simulation.spend(price()):
		return false
	owned[plot_index(plot)] = 1
	plot_bought.emit(plot)
	changed.emit()
	return true


## New game: own only the plot next to the river with the most buildable land.
func reset_for_new_world() -> void:
	_clear()
	start_plot = _best_start_plot()
	owned[plot_index(start_plot)] = 1
	changed.emit()
	reset.emit()


## Old saves: own only `plot` (the flat world puts the old city there).
func reset_to(plot: Vector2i) -> void:
	_clear()
	start_plot = plot
	owned[plot_index(plot)] = 1
	changed.emit()
	reset.emit()


func get_save_data() -> Dictionary:
	var list: Array[int] = []
	for i: int in owned.size():
		if owned[i] == 1:
			list.append(i)
	return {"start": [start_plot.x, start_plot.y], "owned": list}


func load_save_data(data: Dictionary) -> void:
	_clear()
	var start: Array = data.get("start", [0, 0])
	start_plot = Vector2i(int(start[0]), int(start[1]))
	for value: Variant in data.get("owned", []):
		var i: int = int(value)
		if i >= 0 and i < owned.size():
			owned[i] = 1
	if owned_count() == 0:
		owned[plot_index(start_plot)] = 1
	changed.emit()
	reset.emit()


## The middle of a plot on the ground, in metres (y = 0).
func plot_center(plot: Vector2i, cell_size: float) -> Vector3:
	var half: float = plot_cells * cell_size * 0.5
	return Vector3(plot.x * plot_cells * cell_size + half, 0.0, plot.y * plot_cells * cell_size + half)


func _ready() -> void:
	# A new game: the WorldMap made its world in its own _ready (it comes
	# earlier in the scene), so pick the start plot now.
	if owned.is_empty() and world != null and not world.heights.is_empty():
		reset_for_new_world()


func _clear() -> void:
	var n: int = plots_per_side()
	owned.resize(n * n)
	owned.fill(0)


func _best_start_plot() -> Vector2i:
	var n: int = plots_per_side()
	var best := Vector2i(n / 2, n / 2)
	var best_score: int = -1
	for py: int in n:
		for px: int in n:
			var buildable: int = 0
			var river: int = 0
			for z: int in range(py * plot_cells, (py + 1) * plot_cells):
				for x: int in range(px * plot_cells, (px + 1) * plot_cells):
					var c := Vector2i(x, z)
					if world.is_buildable(c) and not world.has_forest(c):
						buildable += 1
					if world.terrain_at(c) == WorldMap.Terrain.RIVER:
						river += 1
			# Next to the river first, then the most open, buildable land.
			var score: int = buildable + (100000 if river > 0 else 0)
			if score > best_score:
				best_score = score
				best = Vector2i(px, py)
	return best
