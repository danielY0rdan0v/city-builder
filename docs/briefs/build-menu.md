# Slide-up Build Menu — build brief

## 1. Role and project context

You are a senior Godot 4 gameplay and UI programmer with 15 years of shipped games. Be strict about scope, use concrete numbers, and give testable steps. The developer is a **beginner**, so explain engine terms in plain words the first time you use them, keep changes small, and never invent engine APIs.

**Project:** a Godot 4.8 city builder (repo `danielY0rdan0v/city-builder`, work on branch `phase-7-kenney-design`). It is 3D with a top-down camera, runs on PC (Windows export), and is a simulation game.

**What already exists:**
- `CityGrid`: a 64x64 grid of 4 m cells.
- `BuildingType` resources (`.tres` files, i.e. saved data objects) with kinds ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, and unlock fields `unlock_population`, `requires_city_hall`, `unique`.
- `Simulation`: monthly tick, money, demand, taxes, upkeep, land value, traffic, fires and so on. It has `unlock_problem()`, which gives the reason a building is locked.
- `Builder`: has a `Tool` enum and handles placement.
- `CityRenderer`: draws Kenney City Kit models with MultiMesh.
- `traffic.gd`, T traffic view, L land value view.
- HUD: top bar, Save/Load/Pause/x1/x3 buttons in the upper right, and a 13-button bottom toolbar.
- `save_game.gd` (JSON, `FORMAT_VERSION` 1, F5/F9).

**Goal of this task:** replace the 13-button bottom toolbar with a data-driven build menu. It is a panel that slides up from the bottom when the player presses B or clicks a Build button. It has four tabs (Roads, Homes, Work, Services) and one card per building. Cards are generated from the `.tres` files, so adding a new building file adds a card with no menu code changes. The game keeps running while the menu is open.

### Assumptions
- Tab mapping: Roads = ROAD; Homes = HOME; Work = FACTORY, OFFICE; Services = PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE.
- Clicking an affordable, unlocked card closes the menu and keeps the building selected for placement (Builder keeps placing until the player cancels, as it does today).
- Clicking a locked card does nothing. The lock reason is always visible on the card.
- Clicking an unaffordable but unlocked card does nothing (greyed out).
- Building `.tres` files live in one folder. I assume `res://buildings/`; **check the real folder first** and use it.
- Card pictures are rendered once at startup from the Kenney model with a `SubViewport` and cached as textures.
- New `BuildingType` fields: `category` (enum: ROADS, HOMES, WORK, SERVICES) and `description` (String). Fill in existing `.tres` files by hand.
- Card state is refreshed on the monthly tick and when money changes, never every frame.
- Esc closes the panel, B toggles it.
- Bulldoze, Land value (L) and Traffic (T) stay as small buttons next to Build. Old shortcut keys keep working and call the same Builder functions.
- Save format stays at `FORMAT_VERSION 1` because the menu stores no game state.
- Existing signals on `Simulation` and `Builder` may not match the names I use. Inspect them first and add only the signals that are missing. Names in this brief that are marked "(verify)" must be checked.
- Gamepad support is basic focus navigation. The project has no gamepad support today, so keep it minimal.

### How to work
- Follow the build order in section 5 exactly. Stop after each step so I can test.
- Do not touch files outside this feature without asking. Allowed exceptions: adding two fields to `BuildingType`, editing the `.tres` files, removing the old toolbar from the HUD scene, and adding input actions.
- Never invent engine APIs. If unsure of a name, say "(verify the exact name in Godot 4.8)" and check.
- Use statically typed GDScript (`var speed: float = 6.0`).
- Before writing code, read `Builder`, `Simulation`, the HUD scene and script, and one `.tres` file. Summarize the existing signal and function names in your first reply.

## 2. Player experience

The player sees a bottom bar with: **Build**, **Bulldoze**, and two small toggle buttons (**Land value**, **Traffic**). The old 13 buttons are gone, so the screen is less cluttered.

Pressing **B** (or clicking Build) makes a panel slide up from the bottom edge in 0.2 s. It has four tabs across the top and a row of cards below. Each card shows a 3D-rendered picture of the building, its name, its cost, and one line of description. If the player cannot afford a building, its card is greyed out. If it is locked, the card shows a lock icon and the reason text from `Simulation.unlock_problem()`, such as "Needs population 200". The city keeps simulating and cars keep driving behind the panel.

Clicking an available card closes the panel (slides down in 0.15 s) and the player is in placement mode with that building, exactly like clicking the old toolbar button.

**First 30 seconds:**
1. Game loads. The bottom bar shows Build, Bulldoze, Land value, Traffic.
2. Player presses B. The panel slides up, the Roads tab is selected, one Road card is shown.
3. Player clicks the Homes tab and sees the Home card with its cost.
4. Player clicks the Home card. The panel slides down and a placement ghost follows the mouse.
5. Player places two homes, then presses Esc to stop placing.
6. Player presses B, goes to Services, and sees University greyed out with a lock and "Needs population 500" (text comes from the simulation). Clicking it does nothing.

## 3. Exact mechanics

**Rules**
- The menu lists every `BuildingType` found in the buildings folder, grouped by `category`, sorted by `unlock_population` ascending and then by name.
- A card is in exactly one of three states: **Available**, **Unaffordable**, **Locked**. Locked takes priority over Unaffordable (if both apply, show the lock reason).
- Locked means `Simulation.unlock_problem(type)` returns a non-empty String (verify the exact signature; it may take a BuildingType or an enum kind). That string is shown on the card.
- Unaffordable means unlocked and `Simulation.money < type.cost`.
- Only Available cards react to clicks.
- Opening the menu does not pause the game and does not change game speed.

**Menu states**

| State | Meaning | Enter when | Leave when |
|---|---|---|---|
| Closed | Panel off-screen, hidden | Start; close finished | Open requested |
| Opening | Sliding up (0.2 s) | B pressed or Build clicked while Closed | Tween finishes → Open |
| Open | Panel visible, cards interactive | Opening done | B, Esc, Build click, or Available card click → Closing |
| Closing | Sliding down (0.15 s) | Close requested | Tween finishes → Closed |

If Open is requested during Closing (or the reverse), kill the running tween and tween from the current position, so the panel never jumps.

**Card display states**

| State | Look | Click |
|---|---|---|
| Available | Full colour, white text | Selects building, closes menu |
| Unaffordable | Modulate (colour multiplier) 0.5 grey, cost text red | Nothing |
| Locked | Modulate 0.5 grey, lock icon, reason text in amber under the name | Nothing |
| Loading (startup only) | Picture area shows a grey placeholder until the render finishes | Same as underlying state |
| Empty tab | Label "No buildings in this category yet" | n/a |
| Error (bad `.tres`, no model) | Card still appears with placeholder picture, and a `push_warning` line in Output | Same as underlying state |

**Input table**

| Action | Keyboard/Mouse | Gamepad | Effect |
|---|---|---|---|
| `toggle_build_menu` (new) | B | Y button | Open or close the menu |
| `ui_cancel` (built in) | Esc | B button | Close menu if Open; otherwise existing behavior |
| `build_tab_prev` (new) | Q | Left bumper | Previous tab while Open |
| `build_tab_next` (new) | E | Right bumper | Next tab while Open |
| Card click | Left mouse | A button on focused card | Select building (Available only) |
| Focus move | Arrow keys / Tab | D-pad / left stick | Move focus between cards |
| Old shortcuts | unchanged | n/a | Call the same Builder functions as before |

Check that Q and E are not already used by the camera or other shortcuts. If they are, pick other keys and tell me.

**Starting values**

| Value | Number | Where edited | Why |
|---|---|---|---|
| Panel height | 260 px | `BuildMenu` scene, root `custom_minimum_size.y` | Fits one row of cards plus tabs |
| Card size | 150 x 200 px | `BuildCard` scene, root `custom_minimum_size` | Room for 100 px picture and 3 text lines |
| Card picture size | 100 x 100 px | `BuildCard` TextureRect minimum size | Readable and cheap |
| Slide-up time | 0.2 s | `@export_range(0.05, 0.6, 0.01) var open_time: float` in `build_menu.gd` | Quick, not abrupt |
| Slide-down time | 0.15 s | `@export_range(0.05, 0.6, 0.01) var close_time: float` | Closing should feel snappier |
| Locked/unaffordable modulate | Color(0.5, 0.5, 0.5, 1) | `@export var disabled_tint: Color` in `build_card.gd` | Clearly grey, still readable |
| Icon render size | 128 x 128 px | `@export var icon_size: int = 128` in `building_icons.gd` | Slightly above displayed size so it stays sharp |
| Bottom bar button height | 48 px | HUD scene | Easy to click |
| Folder to scan | `res://buildings/` | `@export_dir var buildings_dir: String` | Verify actual path |

## 4. Technical plan

**Scripts and scenes**

| Name | Node type / parent | Responsibility |
|---|---|---|
| `BuildingType` (existing, edit) | `Resource` | Add `@export var category: Category` (enum `Category { ROADS, HOMES, WORK, SERVICES }`) and `@export_multiline var description: String` |
| `BuildingCatalog` (`building_catalog.gd`) | `RefCounted`, `class_name BuildingCatalog` | Static function `load_all(dir: String) -> Array[BuildingType]` that lists the folder and loads every `.tres` |
| `BuildingIcons` (`building_icons.gd`) | `Node`, `class_name BuildingIcons` | Renders each building's model to a `Texture2D` once, caches in a Dictionary, emits `icons_ready` |
| `BuildCard` (`build_card.tscn`, `build_card.gd`) | root `PanelContainer`, `class_name BuildCard` | One card. `setup(type, icon)`, `refresh(money, problem)`, signal `chosen(type)` |
| `BuildMenu` (`build_menu.tscn`, `build_menu.gd`) | root `Control`, `class_name BuildMenu` | Tabs, card creation, slide animation, state machine, signal `building_chosen(type)` |
| Bottom bar | existing HUD `CanvasLayer`, new `HBoxContainer` | Build, Bulldoze, Land value, Traffic buttons |

**BuildMenu scene tree**
```
BuildMenu (Control)  -- anchored bottom-wide, mouse_filter = Pass
└─ Panel (PanelContainer)  -- this node is moved by the tween
   └─ VBox (VBoxContainer)
      ├─ Tabs (TabBar)  -- or HBoxContainer of 4 toggle Buttons (see below)
      └─ Scroll (ScrollContainer)  -- horizontal scroll only
         └─ CardRow (HBoxContainer)  -- 4 per-tab rows, only one visible
```
Simplest approach for a beginner: use a `TabContainer` (a node that shows one child page at a time and draws tabs). Create four pages named Roads, Homes, Work, Services, each page an `HBoxContainer` inside a `ScrollContainer`. Verify the exact scrolling properties in Godot 4.8 (`horizontal_scroll_mode`, `vertical_scroll_mode`).

**BuildCard scene tree**
```
BuildCard (PanelContainer)
└─ VBox (VBoxContainer)
   ├─ Picture (TextureRect)  -- expand_mode: ignore size, stretch_mode: keep aspect centered
   ├─ NameLabel (Label)
   ├─ CostLabel (Label)
   ├─ DescLabel (Label)  -- autowrap on, max 2 lines
   └─ LockRow (HBoxContainer)
      ├─ LockIcon (TextureRect)
      └─ ReasonLabel (Label)  -- autowrap on
```
The card needs a click target. Add a transparent `Button` (flat) as the last child covering the whole card, via `set_anchors_preset(PRESET_FULL_RECT)`. Using a Button gives free hover, focus and gamepad "accept" support. The card root has `focus_mode = None` and the Button has `focus_mode = All`.

**Signals and data flow (no per-frame polling)**
- `Simulation` should emit `money_changed(new_money: int)` and `month_ticked` (verify which already exist; add only if missing, with minimal edits).
- `BuildMenu` connects both to `_refresh_cards()`. That function loops over cards (about 10) and calls `card.refresh(...)`.
- `BuildMenu.building_chosen(type)` is connected (in HUD script) to the same Builder function the old toolbar buttons called. Find it and reuse it. Do not write new placement logic.
- Also call `_refresh_cards()` when the menu opens, so it is never stale.
- Bottom bar buttons call the same Builder or view functions as before. Old shortcut keys are untouched.

**Icon rendering (BuildingIcons)**
1. For each `BuildingType`, create a `SubViewport` (an off-screen mini screen), size 128x128, `transparent_bg = true`, `render_target_update_mode` set to update once (verify the exact enum name in 4.8).
2. Inside it: a `Node3D` with the building's model scene instanced (check how `BuildingType` references its Kenney model, which may be a mesh or a PackedScene; if it is a mesh, use a `MeshInstance3D`), a `Camera3D` (orthogonal or perspective, angled about 35 degrees down, looking at the model's bounding box center), and a `DirectionalLight3D`.
3. Await two `RenderingServer.frame_post_draw` signals (verify), then take `viewport.get_texture().get_image()`, convert with `ImageTexture.create_from_image(...)`, store it, and free the SubViewport. Using an Image copy means the texture stays valid after the viewport is freed.
4. Process one building per frame so startup does not hitch.
5. Emit `icons_ready` at the end. Until then cards show the grey placeholder (Loading state).

**Why the model is framed by bounding box:** Kenney models have different sizes (a road tile versus a university). Use the mesh `get_aabb()` to compute camera distance so each picture fills the frame.

**Exported build safety (important)**
In an exported game, `.tres` files are packed inside the `.pck` file, and `DirAccess` listing can show them as `name.tres.remap` or only the imported name. Required approach:
- List the folder with `DirAccess.get_files_at(dir)`.
- For each file name, strip a trailing `.remap` suffix, keep only names ending in `.tres`, and `load(dir.path_join(name))`.
- Do **not** use `FileAccess` on the files and do not use `OS.get_executable_path()` paths.
- Do not use a hard-coded list of building files.
- Test in the exported Windows build (section 5, step 6).

**Communication summary:** `Simulation` → signals → `BuildMenu` → `building_chosen` → HUD script → `Builder`. No autoload is added. `Simulation` is already global (existing); the menu reads it through the same reference the HUD already has. Do not create new autoloads, because the menu is only used in one scene.

**Input**
- Project Settings → Input Map: add `toggle_build_menu` (B key, gamepad Y = `JOY_BUTTON_Y`), `build_tab_prev` (Q, left shoulder), `build_tab_next` (E, right shoulder).
- Handle in `_unhandled_input(event)` of `BuildMenu`. Use `_unhandled_input` rather than `_input` so a text box or other UI that consumes the key goes first. Call `get_viewport().set_input_as_handled()` after handling.
- For Esc: if state is Open, close and mark handled. If not, do nothing so the existing Esc behavior (cancel placement) still works.

**UI layering and mouse**
- The BuildMenu lives in the HUD `CanvasLayer`. While the panel is visible, it must block mouse clicks from reaching the 3D world: set the Panel's `mouse_filter` to Stop. When Closed, set `visible = false` so it cannot block anything.
- The outer BuildMenu `Control` uses `mouse_filter = Ignore` so the area above the panel still clicks through to the map.
- Check how the existing code stops clicks on the toolbar from placing buildings (probably `gui_get_hovered_control` or a mouse-over flag) and keep that working for the new panel.

**Physics:** not applicable, no physics change. The project keeps its current physics engine.

### Scenes, resources and project settings to create by hand

1. FileSystem dock → right-click `res://ui/` → New Scene → Other Node → `PanelContainer` → save as `build_card.tscn`. Build the tree above. Attach `build_card.gd` (right-click root → Attach Script).
2. FileSystem dock → right-click → New Scene → `Control` → save as `build_menu.tscn`. Build the tree above, attach `build_menu.gd`.
3. Open the HUD scene. Select the old 13-button toolbar node → note which functions each button called → delete the node (after step 4 is working, not before). Add the new bottom bar `HBoxContainer` with four Buttons.
4. Instance `build_menu.tscn` into the HUD scene: right-click the HUD root → Instantiate Child Scene.
5. Project → Project Settings → Input Map → type the action name → Add → click the `+` on the row → press the key or button.
6. Select each `.tres` in `res://buildings/` → Inspector → set Category and Description.
7. Project → Export → Windows Desktop → Resources tab: make sure the export filter includes `.tres` files (default "Export all resources" is fine). If you use a custom filter, add `*.tres`.

**Why this approach:** I chose cards built at runtime from the `.tres` folder, so the menu needs no code changes when you add a building. Alternative 1: hand-placed cards in the scene. Rejected because every new building would need editor work and could be forgotten. Alternative 2: pre-rendered PNG icons saved to disk. Rejected because they go stale when you change a model and require manual re-export. Alternative 3: polling `Simulation` in `_process`. Rejected because the data only changes on the monthly tick or money change, so signals are cheaper and simpler to reason about.

## 5. Build order

1. **Data fields.** Add `category` and `description` to `BuildingType`, fill in all existing `.tres` files per the tab mapping. Write `BuildingCatalog.load_all()` and print the loaded names to Output. Test: run the game, Output lists every building name and category; the game plays exactly as before.
2. **Static panel and cards (no icons, no animation).** Create `BuildCard` and `BuildMenu`. Add the four tabs, generate cards from the catalog, and show name, cost and description. Add the Build button to the old HUD (keep the old toolbar for now). Build opens and closes the panel with no animation. Test: click Build, see four tabs, each with the right cards; click an Available card and the building is selected for placement like with the old button.
3. **States and signals.** Implement Available/Unaffordable/Locked using `Simulation.unlock_problem()` and money. Connect to `money_changed` and the monthly tick (add the signals if missing). Test: spend money below a card's cost and the card greys within the same frame as the money change; a locked card shows the real reason; clicking it does nothing.
4. **Slide animation, B/Esc, close-on-choose, bottom bar.** Add the tween, the input actions, tab keys, and the mouse blocking. Add Bulldoze, Land value and Traffic buttons to the new bar, wired to the existing functions. Test: B slides the panel up in about 0.2 s; Esc and B close it; the city's cars keep moving while it is open; clicking the panel does not place a building underneath.
5. **Icons.** Write `BuildingIcons` and show the pictures on cards. Test: every card shows its Kenney model picture, framed fully; startup has no visible freeze longer than 0.5 s.
6. **Remove old toolbar and verify old shortcuts, then export.** Delete the 13-button toolbar. Press every old shortcut key. Export for Windows (Project → Export → Export Project). Test: run the `.exe`; the menu shows all cards with pictures; all old shortcut keys still work.
7. **Gamepad focus (optional, 30 min).** Set focus neighbours and test with a controller. Test: D-pad moves focus across cards, A selects, B closes.

## 6. Game feel

- **Slide:** `create_tween()` with `set_trans(Tween.TRANS_CUBIC)` and `set_ease(Tween.EASE_OUT)`, animating the Panel's `position.y` from (viewport height) to (viewport height − 260 px) in 0.2 s. Closing is `EASE_IN`, 0.15 s.
- **Card hover:** scale to 1.04 in 0.08 s (set `pivot_offset` to the card's centre) and brighten by 10%. No hover effect on locked cards.
- **Card press:** scale to 0.97 for 0.05 s before the menu closes.
- **Sound:** tiny "whoosh" on open (0.15 s), soft click on card choose, and a short low "denied" blip (0.1 s) when clicking a locked or unaffordable card. If the project has no audio bus setup, add one `AudioStreamPlayer` (a node that plays a sound) in `BuildMenu`. Skip if no sound assets exist yet and tell me.
- **Locked card:** lock icon 20 x 20 px, reason text 12 px amber (`Color("#e0a030")`).
- **Tab change:** instant, with the selected tab highlighted by the default theme.
- **Controller:** focused card gets a 3 px white outline (via a `StyleBoxFlat` focus style on the Button).
- **Camera:** unchanged. Do not zoom or pan when the menu opens.

## 7. Edge cases and common bugs to avoid

- **Clicks fall through to the map** → the Panel `mouse_filter` is Stop while visible, and reuse the project's existing "mouse over UI" check for placement. Test by clicking on a card over a buildable cell.
- **Export shows an empty menu** → in exported builds `DirAccess` lists `.remap` names. Strip `.remap`, then `load()` the `.tres` path (see section 4). Always test the exported `.exe`, not only the editor.
- **Icons blank or black** → the SubViewport has not rendered yet. Await two frames and copy the image before freeing. Give the viewport its own `World3D` (set `own_world_3d = true`) so the icon scene does not show the city or get lit by the city's lights.
- **Icons rendered in the main city world** → same fix: `own_world_3d = true`.
- **Stale card states** → refresh on open as well as on signals, in case a signal was missed while the panel was hidden.
- **Tween fights** → when B is pressed rapidly, kill the old tween (`tween.kill()`) before creating a new one.
- **B typed into a text field** (e.g. a save name box, if any) → handle B in `_unhandled_input` so focused text controls consume it first.
- **Old shortcut keys also trigger while the menu is open** → this is intended (placement mode can start from a key). If so, close the menu when the Builder's tool changes (connect to its tool-changed signal, verify name).
- **Unique building already built (e.g. City Hall)** → `unlock_problem()` should return a reason; if it does not, show "Already built" via that function and report it to me rather than adding a second check in the menu.
- **Unknown category or missing model** → the card goes to a tab by its category; with no model use the placeholder and `push_warning`. Never crash.
- **Window resize** → anchor the BuildMenu to the bottom with full width; the tween target uses the Panel's current parent size, not a cached number.
- **Duplicate cards on re-open** → build cards once at startup, not every time the menu opens.

## 8. Performance limits

- Frame time: 16.6 ms (60 fps) on a mid-range PC. The menu must add under 0.2 ms per frame while Open and 0 ms while Closed.
- Card count: up to 40 cards total with no problem; this brief expects about 10. Each card has about 9 nodes, so under 400 nodes.
- Refresh cost: `_refresh_cards()` loops over the cards and does string and number checks only; it must finish in under 1 ms. It runs only on money change, monthly tick, or open. If money changes very often, limit refresh to once per frame with a dirty flag (set a bool, refresh in `_process` if set, then clear).
- Icon generation: 1 SubViewport alive at a time, one building per frame, 128x128. Total icon memory: about 10 x 64 KB = under 1 MB.
- No `_process` polling of `Simulation` and no `get_node()` calls per frame. Store references in `@onready` variables.
- Measure: Debug → Monitors for FPS, Process time and Object count; Debugger → Profiler tab for the cost of `_refresh_cards`. Compare Object/Node count with the menu on and off.

## 9. Out of scope

- Building placement logic changes: it works already, the menu only selects.
- Search box, favourites, hotkeys per card, drag and drop: not requested, adds scope.
- Rotating 3D previews or animated icons: a static render is enough.
- Tooltips with detailed stats: the card has one line only.
- Save format changes: the menu keeps no game state, so `FORMAT_VERSION` stays 1.
- Full gamepad support for the rest of the game: only the menu gets focus support.
- Localisation: strings stay in English.

### Later phases
- Phase 2: tooltips with upkeep and effects, per-card hotkeys.
- Phase 3: category icons on tabs, search, animated card hover.
- Phase 4: remember last used tab, and open on it.

## 10. Acceptance checklist

- [ ] Start the game: the bottom bar shows only Build, Bulldoze, Land value, Traffic; the 13-button toolbar is gone.
- [ ] Press B: the panel slides up in about 0.2 s with tabs Roads, Homes, Work, Services; press B again and it slides down.
- [ ] Press Esc while the panel is open: it closes; press Esc while it is closed: the previous Esc behavior (cancel placement) still works.
- [ ] Each tab shows the right buildings (Work has Factory and Office; Services has the six service buildings).
- [ ] Every card shows a model picture, name, cost, and one-line description.
- [ ] Reduce money below a building's cost: that card turns grey within the same frame and clicking it does nothing.
- [ ] A locked building shows a lock and the exact text from `Simulation.unlock_problem()`; clicking it does nothing.
- [ ] Click an Available card: the menu closes and the placement ghost for that building follows the mouse; placing works as before.
- [ ] While the menu is open, cars keep moving and the month timer still advances.
- [ ] Clicking a card over a buildable cell does not place a building under the panel.
- [ ] Bulldoze, Land value and Traffic buttons work, and the L and T keys still toggle the same views.
- [ ] Press every old shortcut key: each still selects its tool or view.
- [ ] Copy a `.tres` building, set a new name and category, run: a new card appears with no code change.
- [ ] Export for Windows and run the `.exe`: all cards and pictures appear, and everything above still works.
- [ ] Save with F5, load with F9: the game loads fine and the menu works afterwards.
