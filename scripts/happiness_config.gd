class_name HappinessConfig
extends Resource
## Every number the happiness system uses. Edit data/happiness_config.tres in
## the Inspector to tune it without touching code. Happiness is in points, 0-100.

## Happiness of a brand new home (and of homes from old saves).
@export_range(0.0, 100.0) var start_happiness: float = 50.0
## Points every home gets before the modifiers below are added.
@export_range(0.0, 100.0) var base_happiness: float = 50.0
## Most a home's happiness can move towards its target in one month, in points.
@export_range(0.0, 100.0) var max_change_per_month: float = 10.0

@export_group("Modifiers")
## Points for each of: a park, a school, a police station and a fire station in reach.
@export_range(0, 50) var service_bonus: int = 10
## Points when the land value at the home is above land_value_threshold.
@export_range(0, 50) var land_value_bonus: int = 5
## Land value (0 to 1) needed for land_value_bonus.
@export_range(0.0, 1.0) var land_value_threshold: float = 0.6
## Points lost when the home sits in factory smoke.
@export_range(0, 100) var smoke_penalty: int = 20
## Points lost when nobody in the city has a job. Scales down with the job rate.
@export_range(0, 100) var max_unemployment_penalty: int = 20
## Points lost when a road on the home's commute was jammed last month.
@export_range(0, 100) var jam_penalty: int = 10
## Points lost when the home has no power (only once the grace months are over).
@export_range(0, 100) var no_power_penalty: int = 25
## Points lost when the home is within a coal power plant's smoke.
@export_range(0, 100) var coal_smoke_penalty: int = 20
## Points lost when the home has no water (after the water grace months).
@export_range(0, 100) var no_water_penalty: int = 25
## Points lost when the home's sewage isn't taken away.
@export_range(0, 100) var no_sewage_penalty: int = 15
## Points lost when the home's water comes from a pump in polluted water.
@export_range(0, 100) var dirty_water_penalty: int = 30

@export_group("Effects")
## New residents per month are multiplied by growth_min_multiplier + happiness / 100,
## so 0 gives x0.5, 50 gives x1.0 and 100 gives x1.5.
@export_range(0.0, 2.0) var growth_min_multiplier: float = 0.5
## A level 2 home needs at least this much happiness to reach level 3.
@export_range(0.0, 100.0) var level3_min_happiness: float = 70.0
## Below this, residents move out.
@export_range(0.0, 100.0) var leave_below: float = 30.0
## Residents who move out of an unhappy home each month.
@export_range(0, 20) var leave_per_month: int = 1

@export_group("Display")
## City happiness from this value up shows the happy face.
@export_range(0.0, 100.0) var smiley_happy_min: float = 70.0
## City happiness from this value up (and below smiley_happy_min) shows the neutral face.
@export_range(0.0, 100.0) var smiley_neutral_min: float = 40.0
@export var unhappy_color: Color = Color("#d9362b")
@export var neutral_color: Color = Color("#f2d338")
@export var happy_color: Color = Color("#3cb84a")


## Red at leave_below and under, yellow halfway, green at level3_min_happiness and up.
func color_for(happiness: float) -> Color:
	var middle: float = (leave_below + level3_min_happiness) * 0.5
	if happiness <= middle:
		return unhappy_color.lerp(neutral_color, clampf(inverse_lerp(leave_below, middle, happiness), 0.0, 1.0))
	return neutral_color.lerp(happy_color, clampf(inverse_lerp(middle, level3_min_happiness, happiness), 0.0, 1.0))


## 0 = sad, 1 = neutral, 2 = happy.
func mood_for(city_happiness: float) -> int:
	if city_happiness >= smiley_happy_min:
		return 2
	if city_happiness >= smiley_neutral_min:
		return 1
	return 0
