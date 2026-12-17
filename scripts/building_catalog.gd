class_name BuildingCatalog
extends RefCounted
## Finds every BuildingType (.tres file) in a folder, so menus can list them
## without a hand-written list. Adding a new .tres file adds it everywhere.


## Loads every BuildingType in `dir`, sorted by unlock population, then by name.
static func load_all(dir: String) -> Array[BuildingType]:
	var types: Array[BuildingType] = []
	# In an exported game the files are packed and listed as "name.tres.remap",
	# so strip that ending before loading. load() still finds the packed file.
	for file_name: String in DirAccess.get_files_at(dir):
		var clean_name: String = file_name.trim_suffix(".remap")
		if not clean_name.ends_with(".tres"):
			continue
		var path: String = dir.path_join(clean_name)
		var resource: Resource = load(path)
		var type: BuildingType = resource as BuildingType
		if type == null:
			push_warning("BuildingCatalog: %s is not a BuildingType, skipped." % path)
			continue
		types.append(type)
	types.sort_custom(_sort_types)
	return types


static func _sort_types(a: BuildingType, b: BuildingType) -> bool:
	if a.unlock_population != b.unlock_population:
		return a.unlock_population < b.unlock_population
	return a.display_name.naturalnocasecmp_to(b.display_name) < 0
