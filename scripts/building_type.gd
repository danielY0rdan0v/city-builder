class_name BuildingType
extends Resource
## Data for one kind of thing the player can build. Each type is saved as a
## .tres file in res://data/, so you can change costs, sizes and colours in the
## Inspector without touching code.

## TRAFFIC = road tools that only change roads (Direction, Traffic lights).
## ISLAND = the middle of a roundabout.
enum Kind { ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, POWER, WATER, PIPE,
	TRAFFIC, ISLAND }
## Which tab of the build menu it appears in.
enum Category { ROADS, HOMES, WORK, SERVICES, UTILITIES }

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
## Roads only: how many commuters per month one cell carries before it jams.
@export var traffic_capacity: int = 0
## How many cells it covers along x and z before it is turned. (1, 1) for most things.
@export var size: Vector2i = Vector2i.ONE
## Box height in building levels (1 level = 3 m). Used for buildings that don't level up.
@export var height_levels: float = 1.0

@export_group("Electricity")
## Power units it uses at level 1, 2 and 3. One number = the same at every level.
## Leave empty for things that use none (roads, parks, power buildings).
@export var power_use: Array[int] = []
## Power units it makes (power buildings only). 0 for wire towers.
@export var power_output: int = 0
## Power units it makes when it stands on a hill. 0 = same as power_output.
@export var power_output_hill: int = 0
## How many cells of gap power can jump from this building to the next one.
@export_range(0, 16) var power_reach: int = 2
## Cells around its middle where its smoke upsets homes (coal plant). 0 = no smoke.
@export_range(0, 16) var smoke_radius: int = 0

@export_group("Water")
## Water it pumps (water pumps only).
@export var water_output: int = 0
## Sewage it takes away (outlets and treatment plants).
@export var sewage_capacity: int = 0
## Pollution points it puts into the water at full load (outlets 60, treatment 6).
@export_range(0.0, 100.0) var pollution: float = 0.0
## If true it must touch a river or ocean cell along an edge.
@export var needs_water_edge: bool = false

@export_group("Build menu")
## The build menu tab this appears in.
@export var category: Category = Category.ROADS
## One short line shown on the build menu card.
@export_multiline var description: String = ""

@export_group("Unlocks")
## The city needs at least this many people before it can be built.
@export var unlock_population: int = 0
## If true, the city needs a city hall before this can be built.
@export var requires_city_hall: bool = false
## If true, only one can exist in the city.
@export var unique: bool = false


func get_capacity(level: int) -> int:
	if capacity.is_empty():
		return 0
	return capacity[clampi(level - 1, 0, capacity.size() - 1)]


func max_level() -> int:
	return maxi(1, capacity.size())


## Power units used at this level (0 for roads, parks and power buildings).
func get_power_use(level: int) -> int:
	if power_use.is_empty():
		return 0
	return power_use[clampi(level - 1, 0, power_use.size() - 1)]


## True for things that are part of a power network (everything but roads and parks).
func carries_power() -> bool:
	return kind != Kind.ROAD and kind != Kind.PARK and kind != Kind.PIPE and kind != Kind.TRAFFIC \
		and kind != Kind.ISLAND


## Cells covered after `rotation` quarter turns (0-3). Odd turns swap x and z.
func footprint(rotation: int) -> Vector2i:
	return Vector2i(size.y, size.x) if rotation % 2 == 1 else size


## True if it covers more than one cell.
func is_multi_cell() -> bool:
	return size.x > 1 or size.y > 1
