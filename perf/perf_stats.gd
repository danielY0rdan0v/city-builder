class_name PerfStats
extends RefCounted
## One place where every system reports how long its work took, in
## milliseconds. Only static functions: any script can call
## PerfStats.add("cars", ms) without a node path. PerfMonitor reads it.

## Costs measured during the current frame: label -> ms (added up).
static var _frame: Dictionary[String, float] = {}
## The latest value of costs that happen now and then (month parts, autosave).
static var last: Dictionary[String, float] = {}


## Adds `ms` to this frame's cost for `label`, and remembers it as the latest.
static func add(label: String, ms: float) -> void:
	_frame[label] = _frame.get(label, 0.0) + ms
	last[label] = ms


## Remembers a cost that does not happen every frame, without counting it
## towards this frame (used for the parts of the month; "month" itself is added).
static func set_last(label: String, ms: float) -> void:
	last[label] = ms


## Milliseconds since `start_usec` (from Time.get_ticks_usec()).
static func since(start_usec: int) -> float:
	return (Time.get_ticks_usec() - start_usec) / 1000.0


## This frame's costs; clears them for the next frame.
static func take_frame() -> Dictionary[String, float]:
	var result: Dictionary[String, float] = _frame
	_frame = {}
	return result
