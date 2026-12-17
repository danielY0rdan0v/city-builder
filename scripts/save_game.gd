class_name SaveGame
extends Node
## Saves the city to a file and loads it back. F5 saves, F9 loads (or use the
## Save and Load buttons). The file is JSON (plain text) in Godot's user folder:
## Project → Open User Data Folder in the editor shows where that is.

const SAVE_PATH: String = "user://city_save.json"
## 2 = homes also save their happiness. Version 1 saves still load (happiness 50).
const FORMAT_VERSION: int = 2

@export var simulation: Simulation
@export var grid: CityGrid
@export var builder: Builder


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("quick_save"):
		save_game()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("quick_load"):
		load_game()
		get_viewport().set_input_as_handled()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game(path: String = SAVE_PATH) -> bool:
	if simulation.state == Simulation.State.GAME_OVER:
		simulation.city_event.emit("You can't save after game over.")
		return false
	var buildings: Array[Dictionary] = []
	for building: Building in grid.get_all_buildings():
		var entry: Dictionary = {
			"type": String(building.type.id),
			"x": building.cell.x,
			"y": building.cell.y,
			"level": building.level,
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
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		simulation.city_event.emit("Could not save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	simulation.city_event.emit("City saved (%d buildings)." % buildings.size())
	return true


func load_game(path: String = SAVE_PATH) -> bool:
	if not FileAccess.file_exists(path):
		simulation.city_event.emit("There is no saved city yet. Press F5 to save.")
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary or not parsed.has("buildings") or not parsed.has("simulation"):
		simulation.city_event.emit("The save file is broken and could not be loaded.")
		return false
	var data: Dictionary = parsed

	var types: Dictionary[String, BuildingType] = {}
	for type: BuildingType in builder.all_types():
		types[String(type.id)] = type

	grid.clear()
	# Roads first, so every building can face its road and sees it is connected.
	var entries: Array = data.buildings
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.type == "road" and b.type != "road")
	var skipped: int = 0
	for entry: Dictionary in entries:
		var cell := Vector2i(int(entry.x), int(entry.y))
		if not types.has(entry.type) or not grid.is_free(cell):
			skipped += 1
			continue
		var building: Building = grid.place(types[entry.type], cell, false)
		building.set_level(int(entry.get("level", 1)), false)
		building.occupants = int(entry.get("occupants", 0))
		building.educated = int(entry.get("educated", 0))
		building.graduates = int(entry.get("graduates", 0))
		building.clamp_education()
		if building.is_home():
			# Version 1 saves have no happiness: those homes start at 50.
			building.happiness = clampf(float(entry.get("happiness", 50.0)), 0.0, 100.0)
	simulation.from_save_data(data.simulation)
	var message: String = "City loaded."
	if skipped > 0:
		message += " %d unknown buildings were skipped." % skipped
	simulation.city_event.emit(message)
	return true
