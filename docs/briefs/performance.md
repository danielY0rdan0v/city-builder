# Performance pass — build brief

## 1. Role and project context

You are a senior Godot 4.8 developer who has shipped PC simulation games and knows the Godot profiler well. You work in statically typed GDScript in an existing top-down 3D city builder for PC (repository danielY0rdan0v/city-builder, newest code on branch `phase-15-traffic`). The project has a 256 × 256 generated world with river, forest and land plots; buildings and roads drawn with Kenney models through one MultiMesh (a node that draws many copies of one mesh in a single draw call) per model in `CityRenderer`; a monthly `Simulation` whose `run_month()` does everything in one frame; power and water networks that recompute after each build; up to 300 show cars in `traffic.gd`; SSAO (screen-space ambient occlusion: soft contact shadows), glow, MSAA 2× (multisample anti-aliasing: smooth edges) and sun shadows out to 400 m; and a JSON autosave every 12 months.

The goal: the game lags, and we fix it by measuring first. Step 1 adds an F3 performance panel and a slow-frame log, then you stop so the developer can send real numbers from their PC. The later steps fix what those numbers show, without changing any gameplay rule or the save format.

### Assumptions

- "Lag" means two things: a low steady frame rate (rendering cost) and single long frames (spikes at month change, autosave or after building). The panel measures both separately.
- A frame over **50 ms** counts as slow (under 20 FPS for that frame). It is logged with the biggest measured cost in it as the cause; if no measured cost is above 50% of the frame, the cause is "render or other".
- The slow-frame log goes to the Output panel and to `user://perf_log.txt` (on Windows: `%APPDATA%\Godot\app_userdata\City Builder\perf_log.txt`). The file keeps the newest 500 lines.
- F4 (only while the panel is open) copies the current panel text to the clipboard and adds it to the log, so the developer can paste the numbers into a message. No gamepad binding: this is a developer tool.
- The panel is off by default and its state is not saved.
- The Graphics setting (step 2) is stored in `user://settings.cfg` with ConfigFile (Godot's built-in INI-style file class), not in the save game, so old saves load unchanged. Default: **Medium**.
- Month target: **under 8 ms** for the whole `run_month()` with 2,000 buildings, measured in the exported release build.
- Car target: **under 1.5 ms** per frame for 300 cars in the exported release build.
- No gameplay numbers change. Tests that passed on phase 15 must still pass.

### How to work

- Follow the build order in section 5. **Stop after step 1** and wait for the developer's numbers before starting step 2. After that, stop after each step so it can be tested.
- Do not touch files outside this feature without asking; the only edits to existing systems in step 1 are timing calls.
- Never invent engine APIs. Where a name is not certain, say "(verify the exact name in your engine version)".
- Measure before and after every fix with the panel and write the numbers in the commit message.

## 2. Player experience

The player presses **F3** and a dark, semi-transparent panel appears in the top-left corner under the top bar. It shows the frame rate, the slowest frame of the last 2 seconds, draw calls, and a table of costs in milliseconds: each part of the last month, the cars, the build preview, power, water and the last autosave. Values over budget turn orange (over 4 ms) or red (over 16 ms), so the problem is visible without reading every number. Pressing **F4** copies everything to the clipboard and shows "Numbers copied" for 2 seconds.

When a frame takes longer than 50 ms, a line like `SLOW 212 ms at month 37: traffic search 96 ms, happiness 31 ms` is printed and written to the log file.

After the later steps, the player picks **Graphics: Low / Medium / High** (button in the top bar next to ×3), months pass without a visible hitch, and zooming out over the forest stays smooth.

**First 30 seconds:** load a big city, press F3 and see 40 FPS and a slowest frame of 180 ms. Wait for the month to end: the month row reads "traffic search 90 ms" in red and a SLOW line appears in the log. Press F4, paste the numbers into a message.

## 3. Exact mechanics

**Measured costs** (milliseconds, from `Time.get_ticks_usec()` before and after each part):

| Row | What it times |
|---|---|
| Month: power, water, land value, covers, happiness, moving, education, jobs, traffic search, money and levels, fires, bank, total | Each block of `Simulation.run_month()` |
| Cars | `Traffic.drive()` plus placing the car instances, this frame |
| Build preview | `Builder._update_preview()` this frame |
| Power / Water | Last `PowerGrid.recompute()` / `WaterSystem.recompute()` (`last_ms`, already there) |
| Autosave | Last `SaveGame.autosave()` |
| Render | FPS, slowest frame, draw calls, objects in frame (from Godot's `Performance` monitors) |

**Panel states:** HIDDEN → (F3) → SHOWN → (F3) → HIDDEN. While SHOWN the text refreshes every **0.25 s** (not every frame, so the panel itself costs almost nothing). Slow frames are logged in both states.

**Input table:**

| Action | Keyboard / mouse | Gamepad | Effect |
|---|---|---|---|
| `toggle_perf_panel` | F3 | none | Show or hide the panel |
| `copy_perf_numbers` | F4 | none | Copy panel text to clipboard and log, only while shown |
| Graphics button (step 2) | Click | — | Cycle Low → Medium → High |

**Starting values:**

| Value | Number | Where it is edited | Why |
|---|---|---|---|
| Slow frame threshold | 50 ms | `PerfMonitor.slow_frame_ms` (@export) | Below 20 FPS a single frame is a visible hitch |
| Panel refresh | 0.25 s | `PerfMonitor.refresh_seconds` | Readable, and cheap |
| Slowest-frame window | 2.0 s | `PerfMonitor.window_seconds` | Long enough to catch a month change at ×1 speed |
| Orange / red | 4 ms / 16 ms | `PerfMonitor.warn_ms`, `bad_ms` | 16 ms is a whole 60 FPS frame |
| Log lines kept | 500 | `PerfMonitor.max_log_lines` | Small file, still a long session |
| Month budget | 8 ms | Acceptance test | Half a 60 FPS frame |
| Cars budget | 1.5 ms for 300 | Acceptance test | Under 10% of a frame |
| Tree chunk size (step 3) | 32 × 32 cells | `TerrainView.chunk_cells` | 64 chunks: few draw calls, good culling |
| Shadow distance (step 2) | camera height × 3, 60–400 m | `GraphicsSettings` | Shadows only where the player looks |

**Graphics presets (step 2):**

| Setting | Low | Medium | High |
|---|---|---|---|
| SSAO | off | off | on |
| Glow | off | on | on |
| MSAA 3D | off | 2× | 4× |
| Sun shadows | off | on | on |
| Trees cast shadows | no | no | no |

## 4. Technical plan

- **`PerfStats`** (`perf/perf_stats.gd`, `class_name PerfStats extends RefCounted`, static functions only). `PerfStats.add(label: String, ms: float)` adds to this frame's costs; `PerfStats.set_last(label, ms)` stores the latest value of a cost that happens rarely (month parts, autosave); `PerfStats.take_frame() -> Dictionary` returns and clears the frame's costs. Why static: any system can report a time with one line and no node path, and it needs no autoload (a scene that is always loaded, set in Project Settings → Globals).
- **`PerfMonitor`** (`perf/perf_monitor.gd`, `class_name PerfMonitor extends CanvasLayer` (a layer that draws UI above the 3D view), `layer = 20`). Builds its own `PanelContainer` → `Label` in `_ready()`. `process_priority = 1000` so its `_process` runs after the game's scripts. Each `_process` it measures the time since its last call with `Time.get_ticks_usec()`, keeps the slowest of the last 2 s, takes `PerfStats.take_frame()`, and if the interval was over 50 ms writes a SLOW line naming the biggest costs. Reads `Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)` and `RENDER_TOTAL_OBJECTS_IN_FRAME` and `Engine.get_frames_per_second()`. Signal `panel_toggled(shown: bool)`.
- **Timing calls** (step 1, only additions): `Simulation.run_month()` records each block with `PerfStats.set_last("month: <part>", ms)` and `PerfStats.add("month", total)`; `Traffic._process` adds "cars"; `Builder._process` adds "build preview"; `PowerGrid.recompute()` and `WaterSystem.recompute()` add "power"/"water"; `SaveGame.autosave()` adds "autosave".
- **`GraphicsSettings`** (step 2, `perf/graphics_settings.gd`, `class_name GraphicsSettings extends Node`, child of Main): applies a preset to the `WorldEnvironment`'s Environment (`ssao_enabled`, `glow_enabled`), the viewport (`get_viewport().msaa_3d`), the Sun (`shadow_enabled`, `directional_shadow_max_distance`), saves to `user://settings.cfg`, and follows the camera height each frame for the shadow distance.
- **Tree chunks** (step 3): `TerrainView` makes one `MultiMeshInstance3D` per tree model per 32 × 32 chunk, with `cast_shadow = SHADOW_CASTING_SETTING_OFF`. Godot culls (skips drawing) each instance node whose bounding box is off screen, which it cannot do for one map-wide MultiMesh.
- **Month spike** (step 4): `_compute_traffic` keeps `dist`, `next_cell`, `passing`, `worst` as member arrays sized once, filled with `fill()` each month, instead of four new 65,536-entry arrays. Other blocks are fixed in the order the numbers rank them.
- **Cars** (step 5): pack lane membership into PackedInt32Arrays, skip `_car_transform` for cars off screen, and update the MultiMesh with one `multimesh.buffer` write (verify the exact name in your engine version) instead of 300 calls.
- **Preview** (step 6): `Builder` caches the last evaluated (tool, hover cell, drag start, rotation, money) and re-runs `_evaluate()` only when one of them changes.

### Why this approach

Measuring first beats guessing: the month, the cars, the shadows and the forest are all suspects, and fixing the wrong one wastes a day. Godot's built-in Profiler (Debugger → Profiler) was considered and rejected as the main tool because the developer tests the exported game, where the editor profiler is not attached, and because it cannot name "traffic search" inside one long function. A threaded month (WorkerThreadPool) was rejected for now: the simulation touches nodes and signals, and making it thread-safe is a big risk for a beginner; reusing arrays and cheaper loops come first.

### Scenes, resources and project settings to create by hand

- Project Settings → Input Map: add `toggle_perf_panel` (F3) and `copy_perf_numbers` (F4).
- `main.tscn`: add a `CanvasLayer` named `PerfMonitor` with script `perf/perf_monitor.gd` (Scene dock → + → CanvasLayer → drag the script onto it).
- Step 2: add a `Node` named `GraphicsSettings` and assign the WorldEnvironment, Sun and Camera3D in the Inspector.

## 5. Build order

1. **F3 panel and slow-frame log.** Create `PerfStats` and `PerfMonitor`, add the input actions and the timing calls listed in section 4. **Stop here and wait for the numbers.** Test: press F3 in a city with 500+ buildings; the panel shows FPS, slowest frame and draw calls; after a month ends every month row has a number; F4 copies the text; forcing a slow month writes a SLOW line to `user://perf_log.txt`.
2. **Graphics setting.** Add `GraphicsSettings`, the top-bar button, the three presets and zoom-based shadow distance; trees never cast shadows. Test: switch Low → High; SSAO, glow and edge smoothing visibly change and FPS in the panel changes; restart the game and the choice is kept.
3. **Tree chunks.** Split trees into 32 × 32 chunks. Test: zoomed in on a corner, the panel's draw calls and objects drop compared with step 2; clearing forest by building still removes the right tree.
4. **No freeze at month change.** Reuse traffic arrays, then fix the next biggest month rows. Test: with 2,000 buildings, "month: total" in the panel stays under 8 ms in the exported build and no SLOW line appears at month change.
5. **Cheaper cars.** Test: 300 cars, "cars" row under 1.5 ms in the exported build; cars still keep 6 m gaps and stop at red lights.
6. **Preview only on change.** Test: hold the mouse still with a road tool; "build preview" reads about 0 ms; moving to a new cell updates the ghost and cost at once.

## 6. Game feel

- Panel: 12 px monospace-looking font (the default theme font at size 13), black background at 70% opacity, 8 px padding, top-left at (12, 84) px below the top bar. Values over 4 ms orange `#FFB347`, over 16 ms red `#FF5A4F`.
- F4 shows "Numbers copied" in the panel title for 2.0 s; no sound (it is a developer tool).
- The Graphics button label reads "Gfx: Medium"; switching applies at once with no restart and no loading pause over 100 ms.
- Shadow distance changes with a smooth follow (lerp 20% per frame) so shadows don't pop while zooming.

## 7. Edge cases and common bugs

- Timing the panel itself → refresh text only every 0.25 s and never build strings when hidden.
- `PerfStats` never cleared → `take_frame()` clears every frame; rare costs use `set_last` so they stay visible.
- Paused game makes every frame look idle but the first frame after unpausing is long → log it with cause "render or other"; it is still a useful number.
- First frames after loading are always slow (shader compile) → do not log during the first 3 seconds after start or after a load.
- Log file growing forever → keep 500 lines; write once per slow frame, never per frame.
- Clipboard on some systems is empty in headless runs → F4 must also append to the log file so the numbers are never lost.
- Graphics preset applied before the WorldEnvironment is ready → apply in `_ready()` of Main's child after `await get_tree().process_frame`.
- Tree chunks and `_on_forest_cleared` → keep a lookup from cell to (chunk, model, slot) so a cleared tree hides the right instance.
- Reused traffic arrays shared with `Traffic` → `traffic_next` is read by cars between months; fill new values into a second buffer and swap, so cars never see half a month.

## 8. Performance limits

- Target: 60 FPS (16.7 ms) on a mid-range PC at Medium with a 2,000-building city; never a frame over 50 ms during normal play.
- Month: total under 8 ms; traffic search under 3 ms; no new arrays of 65,536 entries per month.
- Cars: under 1.5 ms per frame for 300.
- Build preview: under 0.3 ms per frame while the mouse moves, 0 when still.
- Draw calls: under 400 at default zoom with Medium.
- Panel: under 0.1 ms per frame when shown, 0 when hidden.
- Measure with the F3 panel in the exported build, and in the editor with Debugger → Profiler and Debugger → Monitors (Rendering → Draw Calls).

## 9. Out of scope

- Moving the month to a thread: too risky now (see section 4).
- Changing any gameplay rule, number or the save format.
- Level-of-detail models for buildings: needs new art.
- An options menu (there is no Esc menu yet); the Graphics button is enough.

### Later phases

- Spread the month over several frames (one block per frame) if step 4 is not enough.
- Thread the traffic search with WorkerThreadPool once the data is separated from nodes.

## 10. Acceptance checklist

- [ ] F3 shows and hides the panel; it shows FPS, slowest frame and draw calls.
- [ ] After a month ends, every month part has a number in ms.
- [ ] Rows over 4 ms are orange and over 16 ms red.
- [ ] F4 copies the numbers and adds them to `perf_log.txt`.
- [ ] A frame over 50 ms writes one SLOW line naming its biggest costs.
- [ ] Graphics Low / Medium / High changes SSAO, glow, MSAA and shadows, and is kept after a restart.
- [ ] Trees cast no shadows; zoomed in, draw calls are lower than before the tree chunks.
- [ ] With 2,000 buildings, "month: total" stays under 8 ms and no SLOW line appears at month change.
- [ ] 300 cars cost under 1.5 ms and still keep their gaps.
- [ ] The build preview costs about 0 ms with the mouse still.
- [ ] An old phase 15 save loads and plays the same.
- [ ] All earlier test suites pass.
