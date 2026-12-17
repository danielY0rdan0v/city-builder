# Endless Mode, Milestones and Bank — build brief

## 1. Role and project context

You are a senior Godot 4 gameplay programmer with 15 years of shipped games. You are strict about scope, concrete numbers and testable steps. The person you are helping is a BEGINNER, so explain every engine term the first time you use it, in plain words in brackets, and keep each step small (about 30 minutes).

**Project:** a Godot 4.8 city builder (repo danielY0rdan0v/city-builder, newest code on branch `phase-7-kenney-design`). It is 3D with a top-down camera, for PC. Simulation genre.

**What already exists:**
- A 64x64 grid of 4 m cells (`CityGrid`).
- `BuildingType` `.tres` files (a `.tres` is a saved Resource [a data file the editor can edit]) with kinds ROAD, HOME, FACTORY, OFFICE, PARK, SCHOOL, UNIVERSITY, CITY_HALL, POLICE, FIRE, and unlock fields `unlock_population`, `requires_city_hall`, `unique`.
- A monthly Simulation: money, demand, taxes, upkeep, level-ups, factory smoke, land value, education, city hall, police safety, fires, traffic jams, attractiveness, a win at 1,000 people (with "keep playing"), and game over after 3 months in debt.
- A Builder with a `Tool` enum, Kenney City Kit models drawn with MultiMesh (`CityRenderer`), show cars (`traffic.gd`), traffic view (T), land value view (L), avenues.
- A HUD: top bar, Save/Load/Pause/x1/x3 buttons in the upper right, and a 13-button bottom toolbar. Also a build menu and per-home happiness.
- JSON save/load in `save_game.gd` (`FORMAT_VERSION` 1, F5 save, F9 load).

**Goal of this task:** make the game endless by removing the 1,000-person win. Add six population milestones with banners and one-time bonus money. Add a Bank window with up to 3 loans. Replace the 3-month debt game over with a bank warning and a 6-month loss rule. Extend save/load with the new data, a 12-month autosave file, and keep version 1 saves loading.

### Assumptions
- Existing script and node names are only known from the description. Before editing, open the real files and use the real names. Where this brief says "(find in project)", search for it. Never guess.
- Milestone bonus is paid once per save when population first reaches the threshold. The reached milestone index is stored in the save, so it never repeats after loading.
- "Population" means the same number the current win check at 1,000 uses. Reuse that value.
- The loan limit is the total outstanding principal allowed at the highest milestone reached (not per loan). A loan can be any amount in steps of 1,000 up to the remaining room.
- Highest milestone reached is kept even if population later falls (answer given).
- Interest is flat: 5% of the principal, added once. Total owed = principal × 1.05, split into 24 equal monthly payments taken automatically in the monthly tick. Early payoff costs the remaining balance, no penalty.
- Payments are taken even if money goes negative (that is how debt happens).
- Debt counter: counts consecutive months that end with money below 0. It resets to 0 immediately when money is 0 or more (answer given).
- Bank warning at 3 consecutive months below 0. Loss at 6, but only if the player cannot or will not take another loan: at the moment the counter reaches 6, if the player has limit room remaining, the game shows a final choice (take a loan or lose). See section 3.
- A new loan while money is below 0 is allowed if limit room remains (answer given).
- The Bank opens from a new HUD button and the hotkey B, as a modal window [a window that blocks the game behind it until closed].
- Autosave goes to `user://autosave.json` every 12 in-game months. Manual save keeps its current file. `FORMAT_VERSION` becomes 2.
- The existing game over screen is reused for the 6-month loss.
- Money is an integer. Check how the project stores it (int or float) and match it.

### How to work
- Follow the build order in section 5. Stop after each step so I can test.
- Do not touch files outside this feature without asking. Allowed small edits: the win check, the debt game over check, `save_game.gd`, the HUD scene (one button, one banner), the monthly tick call site.
- Never invent engine APIs. If unsure of a name, say so and write "(verify the exact name in Godot 4.8)".
- Use statically typed GDScript everywhere (`var x: int = 0`).
- Keep the new logic in new files so the feature can be reused.

## 2. Player experience

The player builds a city with no ending. When population crosses a milestone, a banner slides in at the top of the screen ("Small town reached! +5,000"), money jumps, and new buildings unlock as before through `unlock_population`.

The Bank button in the HUD opens a window. It shows the milestone name, the loan limit, the room left, and a list of up to 3 loans (principal, monthly payment, payments left, remaining balance, Pay off button). A "Take loan" row has an amount selector in 1,000 steps and a confirm button.

When money stays below 0 for 3 months, the bank warns with a banner and a red top-bar indicator: "Bank warning: 3 of 6 months in debt". If it reaches 6 months, the player either gets one last chance to borrow (if room remains) or the game over screen appears.

**First 30 seconds (existing save at 280 people, money 2,000):**
1. Population grows from 299 to 300 at the monthly tick. A banner slides in: "Small town — +5,000". Money rises by 5,000.
2. The player presses B. The Bank opens: "Limit 20,000, room 20,000, no loans".
3. The player picks 10,000 and confirms. Money rises by 10,000. A loan row appears: "10,000 → owe 10,500, 24 × 437 (rounded, see below)".
4. The player closes the window with Esc. Next month, 437 is taken automatically and the row shows 23 payments left.

## 3. Exact mechanics

**Milestones** (data in a Resource, see section 4):

| Index | Name | Population | Bonus | Loan limit |
|---|---|---|---|---|
| 0 | Village | 0 | 0 | 5,000 |
| 1 | Small town | 300 | 5,000 | 20,000 |
| 2 | Town | 1,000 | 15,000 | 50,000 |
| 3 | City | 5,000 | 40,000 | 150,000 |
| 4 | Big city | 20,000 | 100,000 | 400,000 |
| 5 | Metropolis | 50,000 | 250,000 | 1,000,000 |

Rules:
- Checked once per monthly tick, after population is updated. If population ≥ threshold of milestone N+1 and N+1 > current index, advance. If several thresholds are crossed in one tick, advance through each in order and pay every bonus, show one banner per milestone queued one after another.
- Index never decreases.
- Remove the win at 1,000 entirely: the win flag, win screen, "keep playing" button and its save field usage. Keep reading an old `won` field in saves without error (ignore it).
- Unlocks keep using `unlock_population` on the `BuildingType`. Do not change them. Milestones do not gate unlocks.

**Loans:**
- Max 3 active loans.
- Limit room = limit of the current milestone − sum of outstanding principal. Outstanding principal per loan = principal × (payments_left / 24), rounded up to whole money. Use this simple rule: room counts the original principal of each active loan minus the principal already repaid, where principal repaid = principal × payments_made / 24 (integer division).
- New loan amount: multiple of 1,000, minimum 1,000, maximum = room rounded down to 1,000.
- Total owed = principal + principal × 5 / 100 (integer math). Monthly payment = total_owed / 24 (integer division). The last payment (24th) pays the remainder: total_owed − payment × 23.
- Each monthly tick, for each loan: subtract the payment from money, increment `payments_made`. Remove the loan when `payments_made` = 24.
- Early payoff: cost = total_owed − sum of payments already made. Subtract from money. Remove the loan. The player may pay off even if it makes money negative? No: disable Pay off if money < cost (so payoff cannot cause debt).

**Debt rules** (replacing game over after 3 months):
- At the end of the monthly tick, after payments: if money < 0, `debt_months += 1`; else `debt_months = 0`.
- When `debt_months` becomes 3: emit a warning once (a banner and the HUD indicator). The warning repeats as a counter update each month after (4 of 6, 5 of 6).
- When `debt_months` reaches 6: if the player has at least 1,000 of limit room and fewer than 3 loans, pause the game and show a modal "Final notice: take a loan or lose" with two buttons: "Open Bank" and "Give up". Open Bank opens the Bank window; once money is 0 or more the counter resets and the game resumes. If the player closes the Bank with money still below 0 or presses Give up, trigger game over. If no room or already 3 loans, trigger game over directly.
- Game over reuses the existing screen. Change its text to "The bank has taken your city." (one string).

**States:**

| State | Enter when | Leave when |
|---|---|---|
| Normal | money ≥ 0 | money < 0 at month end |
| In debt (1–2) | `debt_months` 1–2 | money ≥ 0 → Normal; counter hits 3 |
| Bank warning (3–5) | `debt_months` 3–5 | money ≥ 0 → Normal; counter hits 6 |
| Final notice | `debt_months` = 6 and room remains | money ≥ 0 → Normal; or Give up/close with debt → Game over |
| Game over | see above | player loads or restarts |

**Input:**

| Action | Keyboard/mouse | Gamepad | Effect |
|---|---|---|---|
| `open_bank` | B | Y button | Toggle the Bank window |
| `ui_cancel` (built in) | Esc | B button | Close Bank window |
| Bank button | Left click | — (focus + `ui_accept`) | Open Bank |
| Amount − / + | Click, or Left/Right arrows | D-pad left/right | Change loan amount by 1,000 |

Check existing Input Map for a B or Y conflict first. If B is used, choose another key and tell me.

**Starting values:**

| Value | Number | Where edited | Why |
|---|---|---|---|
| Interest rate | 5 percent | `BankConfig` Resource, `interest_percent` | Requested |
| Term | 24 months | `BankConfig.term_months` | Requested |
| Max loans | 3 | `BankConfig.max_loans` | Requested |
| Loan step | 1,000 money | `BankConfig.loan_step` | Keeps numbers readable |
| Warning month | 3 | `BankConfig.warn_months` | Matches the old game over timing |
| Loss month | 6 | `BankConfig.lose_months` | Requested |
| Autosave interval | 12 months | `SaveGame` `@export_range(1, 60)` | Requested |
| Banner duration | 4.0 s | `MilestoneBanner` export | Long enough to read |

## 4. Technical plan

**New files** (put in `res://bank/` and `res://milestones/`; keep everything in `Node`/`Control`/`Resource` types, no physics involved):

1. `milestone_data.gd` — `class_name MilestoneData extends Resource`. Exports: `display_name: String`, `population: int`, `bonus_money: int`, `loan_limit: int`.
2. `milestone_list.gd` — `class_name MilestoneList extends Resource`. Export `milestones: Array[MilestoneData]`. Saved as `res://milestones/milestones.tres`. Why a list Resource: numbers are editable in the Inspector without touching code.
3. `bank_config.gd` — `class_name BankConfig extends Resource`. Exports with `@export_range`: `interest_percent` (0–50, percent), `term_months` (1–120, months), `max_loans` (1–10), `loan_step` (100–10,000, money), `warn_months` (1–12), `lose_months` (2–24). Saved as `res://bank/bank_config.tres`.
4. `loan.gd` — `class_name Loan extends RefCounted`. Properties: `principal: int`, `total_owed: int`, `monthly_payment: int`, `payments_made: int`. Functions: `remaining_balance() -> int`, `principal_outstanding() -> int`, `take_payment() -> int`, `to_dict() -> Dictionary`, static `from_dict(d: Dictionary) -> Loan`.
5. `bank.gd` — `class_name Bank extends Node`. Child of the existing Simulation node or main scene (find in project). Holds `loans: Array[Loan]`, `milestone_index: int`, `debt_months: int`. Functions: `on_month_tick(money: int, population: int) -> int` (returns money delta), `max_new_loan() -> int`, `take_loan(amount: int) -> bool`, `pay_off(index: int, money: int) -> int`, `current_limit() -> int`, `get_save_data() -> Dictionary`, `load_save_data(d: Dictionary, population: int) -> void`. Signals: `milestone_reached(data: MilestoneData, index: int)`, `loan_taken(loan: Loan)`, `loan_paid_off(loan: Loan)`, `debt_warning(months: int, limit: int)`, `final_notice()`, `bank_lost()`, `debt_cleared()`, `changed()`.
   Why a plain Node and not an autoload [a node Godot creates at startup that is reachable from anywhere]: it only needs to exist while a city exists, and a normal child node can be freed and reloaded cleanly with the city.
6. `bank_window.tscn` + `bank_window.gd` — `class_name BankWindow extends Control` (see node tree below).
7. `milestone_banner.tscn` + `milestone_banner.gd` — `class_name MilestoneBanner extends Control`.

**Bank window node tree:**
```
BankWindow (Control, full rect, process mode When Paused)
├─ Dim (ColorRect, full rect, black alpha 0.5, mouse filter Stop)
└─ Panel (PanelContainer, centered, min size 520x420 px)
   └─ VBox (VBoxContainer)
      ├─ Title (Label) "Bank"
      ├─ Info (Label) milestone, limit, room
      ├─ LoanList (VBoxContainer) rows built in code, max 3
      ├─ AmountRow (HBoxContainer: Minus Button, AmountLabel Label, Plus Button)
      ├─ TakeButton (Button) "Take loan"
      └─ CloseButton (Button) "Close"
```
**Banner node tree:**
```
MilestoneBanner (Control, anchors top wide, height 80 px, mouse filter Ignore)
├─ Bg (ColorRect)
├─ Label (Label)
└─ AnimationPlayer (or use a Tween created in code; prefer Tween, see Game feel)
```
Put the banner under the HUD `CanvasLayer` [a node that draws 2D UI on top of the 3D view]. Banners queue in an `Array` and play one at a time.

**Communication:** `Bank` emits signals; HUD connects them to the banner, bank window and top-bar indicator; `Simulation` calls `bank.on_month_tick()` and reacts to `bank_lost`. The window never changes money itself: it calls `bank.take_loan()`, and `Bank` returns or emits the money change that Simulation applies (find how Simulation changes money and use that single path).

**Data layout in the save (version 2), added keys:**
```
"format_version": 2,
"bank": {
  "milestone_index": 2,
  "debt_months": 0,
  "loans": [ {"principal": 10000, "total_owed": 10500, "monthly_payment": 437, "payments_made": 3} ]
}
```
Loading version 1: `bank` key missing → milestone_index = highest milestone whose population ≤ current loaded population, no bonus paid; loans empty; debt_months 0. Ignore the old win fields. Use `Dictionary.get(key, default)` for every new field. Version greater than 2: refuse with a message "Save is from a newer version" and do not crash.

**Autosave:** in `save_game.gd`, add `autosave()` writing the same data to `user://autosave.json`. Trigger it from a month counter: when `total_months % 12 == 0` (add a `total_months` int to Bank save data, default 0 for old saves, or reuse an existing month counter, find in project). Write to a temp file `autosave.tmp` first, then rename over `autosave.json`, so a crash mid-write cannot corrupt it (use `DirAccess.rename_absolute`, verify the exact name in Godot 4.8). Add a "Load autosave" entry (small button or F10) so the file is reachable. Show a small "Autosaved" text for 1.5 s.

**Input Map:** Project → Project Settings → Input Map → type `open_bank` in "Add New Action" → Add → click `+` → press B; `+` → Joypad Button → Y (Joypad Button 3, verify in the picker).

**Physics:** none needed for this feature. Do not change the existing physics engine setting.

### Why this approach
Bank logic lives in one plain `Node` with signals, and numbers live in Resources. An alternative was putting loans, milestones and debt directly into the existing Simulation script. I rejected it because Simulation is already large, and a separate Bank can be tested and reused alone. Another alternative was an autoload singleton; rejected because it would survive city reloads and keep stale loans.

### Scenes, resources and project settings to create by hand
1. FileSystem dock → right-click `res://` → New Folder → `bank`; again → `milestones`.
2. `res://milestones/` → right-click → Create New → Resource → search `MilestoneData` → create 6 files (`village.tres` … `metropolis.tres`), fill the table values in the Inspector.
3. Right-click → Create New → Resource → `MilestoneList` → `milestones.tres` → in the Inspector, set Milestones size to 6 and drag the 6 files in order.
4. `res://bank/` → Create New → Resource → `BankConfig` → `bank_config.tres`; keep defaults.
5. Scene → New Scene → User Interface (Control root) → build the `BankWindow` tree → Save as `res://bank/bank_window.tscn`. Same for `milestone_banner.tscn`.
6. Project → Project Settings → Input Map → add `open_bank`.
7. Open the HUD scene → add a `Button` named `BankButton` in the upper right row next to Save/Load.

## 5. Build order

1. **Data and Bank skeleton.** Create `MilestoneData`, `MilestoneList`, `BankConfig`, the six `.tres` files, `Loan`, and `Bank` with milestone logic only. Add `Bank` as a child of the Simulation's parent. Call `on_month_tick` from the monthly tick. Print milestone names to the Output panel.
   Test: load a city with about 300 people; at the next month the Output shows "Small town reached" once, and no repeat after the following month.
2. **Remove the win; milestone bonus and banner.** Remove the 1,000 win and its screen. Pay bonuses through the existing money path. Create the banner and connect `milestone_reached`.
   Test: reach 300 people; money rises by exactly 5,000 and a banner shows for 4 s. Play past 1,000: no win screen appears, and a +15,000 banner appears.
3. **Loans logic and Bank window.** Implement `take_loan`, monthly payments, `pay_off`, the window, the HUD button and B hotkey. The game pauses while open (restore the previous speed on close).
   Test: take a 10,000 loan; money +10,000. Advance one month; money drops by 437 and the row shows 23 left. Try a 4th loan: the button is disabled. Pay off: money drops by the remaining balance and the row disappears.
4. **Debt rules.** Remove the 3-month game over. Add `debt_months`, warning banner, top-bar indicator, final notice and the 6-month loss.
   Test: set money to −1 (debug line or temporary cheat key, remove it after) and run 3 months: warning appears, no game over. At 6 months with room: the Final notice appears. Press Give up: game over screen. Repeat; take a loan to reach money ≥ 0: counter resets and the game continues.
5. **Save and load v2.** Add bank data, `FORMAT_VERSION = 2`, defaults for version 1.
   Test: with 2 loans and `debt_months` 2, press F5, restart, F9: loans, milestone and counter match. Load an old version 1 save: it loads, no bonus is paid again, no errors in Output.
6. **Autosave.** Add the 12-month autosave and a load entry.
   Test: run 12 months at x3 speed; `autosave.json` exists (Project → Open User Data Folder) and "Autosaved" shows. Loading it matches the state.

## 6. Game feel

- Banner: slides down from y = −80 px to y = 16 px in 0.35 s (`Tween`, ease out), holds 4.0 s, fades out in 0.5 s. Gold text on dark panel, font size 32.
- Bonus money: top-bar money label flashes green for 0.6 s.
- Sound: one short chime for a milestone (one `AudioStreamPlayer` [plays a non-positional sound] on the banner), one coin sound on loan taken, one low tone on warning. Volume −8 dB, edited in the Inspector. If there are no assets, leave empty exports and skip.
- Warning: top-bar debt indicator pulses red at 1 Hz (alpha 0.6 to 1.0) from month 3.
- Bank window: opens with a 0.15 s fade; buttons show hover state; Take loan is greyed when invalid, with a tooltip explaining why ("No room", "3 loans max").
- Controller: first focus on the Take loan button; Left/Right change amount; B button closes.
- Autosave text: bottom-left, 1.5 s, alpha 0.7.

## 7. Edge cases and common bugs

- Bonus paid again after loading → store `milestone_index` in the save and compute bonuses only when advancing past it.
- Loading an old save at 6,000 people would pay five bonuses → on v1 load set the index silently, with no bonuses or banners.
- Two milestones in one tick → loop in order, queue banners so they do not overlap.
- Integer rounding on payments → last payment pays the remainder so total paid equals total owed exactly.
- Pay off pressed twice or with money too low → disable the button when money < cost; check again in code before subtracting.
- Pausing: Bank window must process while the tree is paused → set Process Mode to "When Paused" on the window (Inspector → Node → Process → Mode), and restore the old game speed (x1/x3) on close, not always x1.
- Debt counter not resetting → reset in the same tick code path when money ≥ 0, and also right after a loan or payoff (call a `recheck_debt(money)` function).
- Final notice shown repeatedly → use a state flag and show once per reaching month 6.
- Autosave while the game over screen is showing → skip autosave if the game is over.
- Old `won` / `keep_playing` fields → read and ignore, never crash on extra keys.
- Hotkey B typed into a text field or conflicting with an existing tool → read it in `_unhandled_input` and check the Input Map for conflicts.
- Corrupt or missing `autosave.json` → check `FileAccess.file_exists`, parse with `JSON`, on error show "Autosave unreadable" and keep the current game.

## 8. Performance limits

- All new logic runs once per game month: under 0.1 ms per tick (3 loans, 6 milestones). No `_process` in `Bank`.
- Frame target 16.6 ms (60 FPS) on a mid PC. The Bank window and banner are plain Controls: under 20 draw calls added.
- Autosave: a JSON write of the whole city must stay under 50 ms; if it is longer, note the size and report it to me. Do not add threads.
- Do not rebuild window rows every frame; rebuild only on the `changed` signal.
- Measure: Debugger → Profiler (check the monthly tick spike) and Debugger → Monitors (FPS, Draw Calls). Time the save with `Time.get_ticks_usec()` printed to Output.

## 9. Out of scope

- Variable interest rates, credit scores, bank fees, bonds: not requested, they would need balance work.
- Milestone-gated buildings (unlocks stay on `unlock_population`).
- Multiple save slots, cloud saves, autosave rotation (one file only).
- Statistics graphs for debt or loans.
- Rebalancing the economy, even if the loans make it easier. Report problems to me instead.
- Localisation of new strings.

### Later phases
- Autosave slot rotation (2–3 files).
- Milestone rewards beyond money (new building skins, advisors).
- Bank history log.

## 10. Acceptance checklist

- [ ] Reaching 1,000 people shows no win screen, and play continues.
- [ ] Reaching 300 people shows a "Small town" banner and adds exactly 5,000 money, once.
- [ ] Saving after a milestone and loading does not pay the bonus again.
- [ ] Pressing B (or clicking the Bank button) opens the Bank window and pauses the game; Esc closes it and restores the previous speed.
- [ ] At Small town, the window shows limit 20,000; taking 10,000 raises money by 10,000 and shows a loan row.
- [ ] After one month, the loan payment (437 for 10,000) is deducted and the row shows 23 payments left.
- [ ] A 4th loan is blocked, and so is any amount above the remaining room.
- [ ] Pay off charges exactly the remaining balance and removes the row.
- [ ] With money below 0 for 3 months, a bank warning shows and the game continues.
- [ ] Money back to 0 or more resets the debt counter immediately (indicator disappears).
- [ ] At 6 months in debt with room left, the Final notice appears; Give up shows game over.
- [ ] At 6 months in debt with no room or 3 loans, game over shows directly.
- [ ] A version 1 save loads without errors, with no loans and the correct milestone name.
- [ ] After 12 in-game months, `autosave.json` appears in the user data folder and can be loaded.
