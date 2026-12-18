class_name PerfMonitor
extends CanvasLayer
## The F3 performance panel and the slow-frame log.
##
## Every frame it measures how long the frame took (the time between two of
## its own _process calls) and collects what the game reported to PerfStats.
## A frame over slow_frame_ms writes a SLOW line, naming its biggest costs,
## to the Output panel and to user://perf_log.txt.
## F3 shows the panel, F4 copies its numbers (and adds them to the log).

signal panel_toggled(shown: bool)

## A frame longer than this (ms) is logged as slow. 50 ms = under 20 FPS.
@export_range(16.0, 500.0, 1.0) var slow_frame_ms: float = 50.0
## How often the panel text refreshes, in seconds.
@export_range(0.05, 2.0, 0.05) var refresh_seconds: float = 0.25
## The "slowest frame" is the slowest of this many seconds.
@export_range(0.5, 10.0, 0.5) var window_seconds: float = 2.0
## Costs above this many ms are orange.
@export var warn_ms: float = 4.0
## Costs above this many ms are red.
@export var bad_ms: float = 16.0
## The log file keeps at most this many lines.
@export var max_log_lines: int = 500
## No slow frames are logged this long after the start or a load (shaders compile then).
@export var quiet_after_load_seconds: float = 3.0
## Optional: to write the month number in log lines.
@export var simulation: Simulation
## Optional: to count cars and stay quiet just after a load.
@export var traffic: Traffic
@export var save_game: SaveGame

const LOG_PATH: String = "user://perf_log.txt"
const ORANGE := Color(1.0, 0.7, 0.28)
const RED := Color(1.0, 0.35, 0.31)
## Rows of the panel, in this order. "month: ..." rows are the parts of the last month.
const ROWS: Array[String] = ["month: total", "month: count", "month: power", "month: water",
	"month: land value", "month: covers", "month: happiness", "month: moving", "month: education",
	"month: jobs", "month: traffic search", "month: money and levels", "month: fires", "month: bank",
	"month: signals", "cars", "build preview", "building", "power", "water", "autosave"]

var shown: bool = false

var _panel: PanelContainer
var _text: RichTextLabel
var _last_usec: int = 0
## Recent frames: [end time in usec, length in ms].
var _recent: Array[Vector2] = []
var _refresh_left: float = 0.0
var _quiet_until_usec: int = 0
var _copied_until_usec: int = 0
## The biggest cost of each label seen in the slowest frame window, for the panel.
var _frame_costs: Dictionary[String, float] = {}
var _log_lines: PackedStringArray = []


func _ready() -> void:
	layer = 20
	process_priority = 1000  # After the game's scripts, so their costs are in.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	_panel.position = Vector2(12, 84)
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.7)
	style.set_content_margin_all(8)
	style.set_corner_radius_all(4)
	_panel.add_theme_stylebox_override("panel", style)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.custom_minimum_size = Vector2(330, 0)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Liberation Mono", "monospace"])
	_text.add_theme_font_override("normal_font", mono)
	_text.add_theme_font_override("bold_font", mono)
	_text.add_theme_font_size_override("normal_font_size", 13)
	_text.add_theme_font_size_override("bold_font_size", 13)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_text)
	add_child(_panel)
	_panel.visible = false
	_last_usec = Time.get_ticks_usec()
	_quiet_until_usec = _last_usec + int(quiet_after_load_seconds * 1000000.0)
	if save_game != null:
		save_game.loaded.connect(_on_loaded)
	if FileAccess.file_exists(LOG_PATH):
		_log_lines = FileAccess.get_file_as_string(LOG_PATH).split("\n", false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_perf_panel"):
		toggle()
		get_viewport().set_input_as_handled()
	elif shown and event.is_action_pressed("copy_perf_numbers"):
		copy_numbers()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	shown = not shown
	_panel.visible = shown
	_refresh_left = 0.0
	panel_toggled.emit(shown)


func _on_loaded() -> void:
	_quiet_until_usec = Time.get_ticks_usec() + int(quiet_after_load_seconds * 1000000.0)


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var frame_ms: float = (now - _last_usec) / 1000.0
	_last_usec = now
	var costs: Dictionary[String, float] = PerfStats.take_frame()
	note_frame(frame_ms, costs, now)
	if shown:
		_refresh_left -= delta
		if _refresh_left <= 0.0:
			_refresh_left = refresh_seconds
			_text.text = panel_text(true)


## Records one frame. Public so tests can feed it made-up frames.
func note_frame(frame_ms: float, costs: Dictionary[String, float], now_usec: int) -> void:
	_recent.append(Vector2(now_usec, frame_ms))
	var oldest: int = now_usec - int(window_seconds * 1000000.0)
	while not _recent.is_empty() and _recent[0].x < oldest:
		_recent.pop_front()
	if frame_ms > slow_frame_ms and now_usec >= _quiet_until_usec:
		log_line(slow_line(frame_ms, costs))


## "SLOW 212 ms at month 37: traffic search 96 ms, happiness 31 ms"
func slow_line(frame_ms: float, costs: Dictionary[String, float]) -> String:
	var parts: Array[String] = []
	var labels: Array = costs.keys()
	labels.sort_custom(func(a: String, b: String) -> bool: return costs[a] > costs[b])
	var measured: float = 0.0
	for label: String in labels:
		measured += costs[label]
		if costs[label] >= 1.0 and parts.size() < 4:
			parts.append("%s %.0f ms" % [label, costs[label]])
	if costs.has("month"):
		# Name the slowest parts of the month too.
		var month_parts: Array[String] = []
		for row: String in ROWS:
			if row.begins_with("month: ") and row != "month: total" and PerfStats.last.get(row, 0.0) >= 1.0:
				month_parts.append(row)
		month_parts.sort_custom(func(a: String, b: String) -> bool: return PerfStats.last[a] > PerfStats.last[b])
		for k: int in mini(3, month_parts.size()):
			parts.append("%s %.0f ms" % [month_parts[k], PerfStats.last[month_parts[k]]])
	if measured < frame_ms * 0.5:
		parts.append("render or other %.0f ms" % (frame_ms - measured))
	var when: String = (" at month %d" % simulation.month) if simulation != null else ""
	return "SLOW %.0f ms%s: %s" % [frame_ms, when, ", ".join(parts)]


## Prints a line and adds it to user://perf_log.txt (keeping the newest lines).
func log_line(line: String) -> void:
	var stamped: String = "%s  %s" % [Time.get_datetime_string_from_system(), line]
	print(stamped)
	for part: String in stamped.split("\n"):
		_log_lines.append(part)
	if _log_lines.size() > max_log_lines:
		_log_lines = _log_lines.slice(_log_lines.size() - max_log_lines)
	var file: FileAccess = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string("\n".join(_log_lines) + "\n")
		file.close()


func slowest_frame_ms() -> float:
	var worst: float = 0.0
	for frame: Vector2 in _recent:
		worst = maxf(worst, frame.y)
	return worst


## The panel's text. With colours = true it has BBCode colour tags.
func panel_text(colours: bool) -> String:
	var lines: Array[String] = []
	var title: String = "Performance (F3 hide, F4 copy)"
	if Time.get_ticks_usec() < _copied_until_usec:
		title = "Numbers copied"
	lines.append(("[b]%s[/b]" % title) if colours else title)
	lines.append("FPS %d   slowest frame %.1f ms" % [Engine.get_frames_per_second(), slowest_frame_ms()])
	lines.append("Draw calls %d   objects %d" % [
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	if traffic != null:
		lines.append("Cars %d" % traffic.car_count())
	if simulation != null:
		lines.append("Month %d   buildings %d" % [simulation.month, simulation.grid.get_all_buildings().size()])
	lines.append("Last time each took (ms):")
	for row: String in ROWS:
		if not PerfStats.last.has(row):
			continue
		var ms: float = PerfStats.last[row]
		var text: String = "  %-24s %7.2f" % [row, ms]
		if colours and ms > bad_ms:
			text = "[color=#%s]%s[/color]" % [RED.to_html(false), text]
		elif colours and ms > warn_ms:
			text = "[color=#%s]%s[/color]" % [ORANGE.to_html(false), text]
		lines.append(text)
	lines.append("Video: %s, %s" % [RenderingServer.get_video_adapter_name(), OS.get_name()])
	return "\n".join(lines)


## Copies the numbers to the clipboard and adds them to the log.
func copy_numbers() -> void:
	var text: String = panel_text(false)
	DisplayServer.clipboard_set(text)
	log_line("NUMBERS\n" + text)
	_copied_until_usec = Time.get_ticks_usec() + 2000000
	_refresh_left = 0.0
