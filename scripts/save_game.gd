class_name SaveGame
extends Node
## Saves the city to a file and loads it back. F5 saves, F9 loads (or use the
## Save and Load buttons). The file is JSON (plain text) in Godot's user folder:
## Project → Open User Data Folder in the editor shows where that is.

## Sent after the city was autosaved (the HUD shows "Autosaved").
signal autosaved()
## Sent after a city was loaded.
signal loaded()

const SAVE_PATH: String = "user://city_save.json"
const AUTOSAVE_PATH: String = "user://autosave.json"
const AUTOSAVE_TEMP_PATH: String = "user://autosave.tmp"
## 2 = homes also save their happiness. 3 = the bank (milestone, loans, debt
## months). 4 = buildings save their rotation ("rot"). Older versions still
## load; newer versions are refused. 5 = the generated world (seed, cleared
## forest) and owned plots; older saves load as a flat world with the city
## moved into plot (1, 1).
const FORMAT_VERSION: int = 8
## Old (64 x 64) cities are moved by this many cells into the middle of the big map.
const OLD_CITY_OFFSET := Vector2i(64, 64)

@export var simulation: Simulation
@export var grid: CityGrid
@export var builder: Builder
@export var bank: Bank
@export var world: WorldMap
@export var plots: LandPlots
## Pipes. Optional.
@export var water: WaterSystem
## Autosave every this many in-game months.
@export_range(1, 60) var autosave_months: int = 12


func _ready() -> void:
	simulation.month_ended.connect(_on_month_ended)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save"):
		save_game()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_load"):
		load_game()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("load_autosave"):
		load_game(AUTOSAVE_PATH)
		get_viewport().set_input_as_handled()


func _on_month_ended(month: int) -> void:
	# month starts at 1, so this runs after months 12, 24, 36 ...
	if (month - 1) % autosave_months == 0 and simulation.state != Simulation.State.GAME_OVER:
		autosave()


## Writes the city to autosave.json. It writes a temporary file first and
## then renames it, so a crash halfway can never leave a broken autosave.
func autosave() -> bool:
	var started: int = Time.get_ticks_usec()
	if not _write(AUTOSAVE_TEMP_PATH, _collect()):
		return false
	var temp: String = ProjectSettings.globalize_path(AUTOSAVE_TEMP_PATH)
	var target: String = ProjectSettings.globalize_path(AUTOSAVE_PATH)
	var error: Error = DirAccess.rename_absolute(temp, target)
	if error != OK:
		# Some systems won't rename over an existing file: remove it and try again.
		DirAccess.remove_absolute(target)
		error = DirAccess.rename_absolute(temp, target)
	if error != OK:
		simulation.city_event.emit("Autosave failed: %s" % error_string(error))
		return false
	var took: float = PerfStats.since(started)
	PerfStats.add("autosave", took)
	print("Autosave took %.1f ms" % took)
	autosaved.emit()
	return true


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game(path: String = SAVE_PATH) -> bool:
	if simulation.state == Simulation.State.GAME_OVER:
		simulation.city_event.emit("You can't save after game over.")
		return false
	var data: Dictionary = _collect()
	if not _write(path, data):
		return false
	simulation.city_event.emit("City saved (%d buildings)." % data.buildings.size())
	return true


## Everything that goes into a save file.
func _collect() -> Dictionary:
	var buildings: Array[Dictionary] = []
	for building: Building in grid.get_all_buildings():
		var entry: Dictionary = {
			"type": String(building.type.id),
			"x": building.cell.x,
			"y": building.cell.y,
			"level": building.level,
			"rot": building.rotation_steps,
			"occupants": building.occupants,
			"educated": building.educated,
			"graduates": building.graduates,
		}
		if building.is_home():
			entry["happiness"] = building.happiness
		buildings.append(entry)
	var data: Dictionary = {
		"version": FORMAT_VERSION,
		"simulation": simulation.to_save_data(),
		"buildings": buildings,
	}
	if bank != null:
		data["bank"] = bank.get_save_data()
	if world != null:
		data["world"] = {
			"seed": world.world_seed,
			"generator": WorldMap.GENERATOR_VERSION,
			"flat": world.flat,
			"cleared_forest": world.cleared_forest,
		}
	if plots != null:
		data["plots"] = plots.get_save_data()
	if water != null:
		data["water"] = water.get_save_data()
	data["traffic"] = grid.get_traffic_save_data()
	return data


func _write(path: String, data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		simulation.city_event.emit("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	return true


func load_game(path: String = SAVE_PATH) -> bool:
	var is_autosave: bool = path == AUTOSAVE_PATH
	if not FileAccess.file_exists(path):
		simulation.city_event.emit("There is no autosave yet." if is_autosave
			else "There is no saved city yet. Press F5 to save.")
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.has("buildings") or not parsed.has("simulation"):
		simulation.city_event.emit("Autosave unreadable." if is_autosave
			else "The save file is broken and could not be loaded.")
		return false
	var data: Dictionary = parsed
	if int(data.get("version", 1)) > FORMAT_VERSION:
		simulation.city_event.emit("Save is from a newer version.")
		return false

	var types: Dictionary[String, BuildingType] = {}
	for type: BuildingType in builder.all_types():
		types[String(type.id)] = type

	grid.clear()
	# The land comes first: same seed = same world. Older saves get a flat world
	# and their city moves into plot (1, 1).
	var offset := Vector2i.ZERO
	if world != null:
		var world_data: Variant = data.get("world", null)
		if world_data is Dictionary and not bool(world_data.get("flat", false)):
			if int(world_data.get("generator", 1)) != WorldMap.GENERATOR_VERSION:
				push_warning("Save made with world generator %s; this game uses %d." % [world_data.get("generator"), WorldMap.GENERATOR_VERSION])
			world.generate(int(world_data.get("seed", 1)))
			world.apply_cleared_forest(world_data.get("cleared_forest", []))
		else:
			world.make_flat()
			if not world_data is Dictionary:
				offset = OLD_CITY_OFFSET
	if plots != null:
		var plot_data: Variant = data.get("plots", null)
		if plot_data is Dictionary:
			plots.load_save_data(plot_data)
		else:
			plots.reset_to(plots.plot_of(OLD_CITY_OFFSET))
	# Saves before version 8 have no "traffic": every road is two way.
	var traffic_data: Variant = data.get("traffic", {})
	if not traffic_data is Dictionary:
		traffic_data = {}
	grid.preset_bridges(traffic_data, offset)
	# Roads first, so every building can face its road and sees it is connected.
	var entries: Array = data.buildings
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.type == "road" and b.type != "road")
	var skipped: int = 0
	for entry: Dictionary in entries:
		var cell := Vector2i(int(entry.x), int(entry.y)) + offset
		# Saves before version 4 have no rotation: everything was 1 x 1 then.
		var rotation: int = posmod(int(entry.get("rot", 0)), 4)
		if not types.has(entry.type) or not grid.is_area_free(cell, types[entry.type].footprint(rotation)):
			skipped += 1
			continue
		var building: Building = grid.place(types[entry.type], cell, false, rotation)
		building.set_level(int(entry.get("level", 1)), false)
		building.occupants = int(entry.get("occupants", 0))
		building.educated = int(entry.get("educated", 0))
		building.graduates = int(entry.get("graduates", 0))
		building.clamp_education()
		if building.is_home():
			# Version 1 saves have no happiness: those homes start at 50.
			building.happiness = clampf(float(entry.get("happiness", 50.0)), 0.0, 100.0)
	grid.load_traffic_save_data(traffic_data, offset)
	if water != null:
		# Saves before version 7 have no pipes.
		var water_data: Variant = data.get("water", {})
		water.load_save_data(water_data if water_data is Dictionary else {})
	simulation.from_save_data(data.simulation)
	if bank != null:
		# Version 1 and 2 saves have no "bank": the milestone comes from the population, no bonus.
		var bank_data: Variant = data.get("bank", {})
		bank.load_save_data(bank_data if bank_data is Dictionary else {}, simulation.population)
	loaded.emit()
	var message: String = "Autosave loaded." if is_autosave else "City loaded."
	if skipped > 0:
		message += " %d unknown buildings were skipped." % skipped
	simulation.city_event.emit(message)
	return true
