class_name BuildingType
extends Resource
## Data for one kind of thing the player can build. Each type is saved as a
## .tres file in res://data/, so you can change costs, sizes and colours in the
## Inspector without touching code.

enum Kind { ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE }

@export var id: StringName
@export var display_name: String = ""
@export var kind: Kind = Kind.HOME
## Money it costs to build one cell of it.
@export var cost: int = 100
## How many residents (homes) or jobs (factories, offices) it holds at level 1, 2 and 3.
## Leave empty for roads.
@export var capacity: Array[int] = []
@export var color: Color = Color.WHITE
## Money it costs every month to keep one of these.
@export var upkeep: int = 2
## If true, it can only be built next to a road (and only works while it touches one).
@export var needs_road: bool = true
## For service buildings: how many cells around it they reach. 0 = the whole city.
@export var service_radius: int = 0
## Box height in building levels (1 level = 3 m). Used for buildings that don't level up.
@export var height_levels: float = 1.0

@export_group("Unlocks")
## The city needs at least this many people before it can be built.
@export var unlock_population: int = 0
## If true, the city needs a city hall before this can be built.
@export var requires_city_hall: bool = false
## If true, only one can exist in the city.
@export var unique: bool = false

# Materials are made once per type and shared by every building of that type.
var _material: StandardMaterial3D
var _dim_material: StandardMaterial3D


func get_capacity(level: int) -> int:
	if capacity.is_empty():
		return 0
	return capacity[clampi(level - 1, 0, capacity.size() - 1)]


func max_level() -> int:
	return maxi(1, capacity.size())


## The normal material, or a greyed-out one for buildings that lost their road.
func get_material(dimmed: bool = false) -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = color
		_material.roughness = 0.85
		_dim_material = StandardMaterial3D.new()
		_dim_material.albedo_color = color.lerp(Color(0.25, 0.25, 0.25), 0.65)
		_dim_material.roughness = 1.0
	return _dim_material if dimmed else _material
