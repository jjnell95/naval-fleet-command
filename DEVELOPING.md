# Developing Naval Fleet Command

How the code is laid out, how to run and test it, and what to check before calling a change done. What the game is is in [README.md](README.md), and how to play it is in [the manual](docs/MANUAL.md); what changed is in [CHANGELOG.md](CHANGELOG.md).

The [December engineering review](plans/2026-12-17-engineering-review.md) records the save and replay findings, timings for large fleets and a release checklist.

## The one rule

Simulation and presentation are separate, and the separation is load-bearing.

- The simulation runs on fixed 0.25 s ticks from the `SimClock` autoload. It never reads a UI object.
- The presentation runs per frame, reads simulation state, and sends commands back only as `Order` objects through `UnitManager.issue_order()`.
- The presentation shows the player only what the plot holds: own units at truth, everyone else as `Track`s. Nothing under `scripts/ui/` reads `Track.truth` except to associate a track with the unit it holds. `Debug.enabled` (the harness's `--debug`) is the one sanctioned exception, and it is off in play.

Anything under `scripts/ui/`, plus `scripts/core/main.gd` (the wiring), is presentation and can be reworked freely. `scripts/simulation/`, `scripts/systems/`, `scripts/entities/`, `scripts/data/` and `data/` are the model: change them for a model reason, with a test.

## Layers and directories

```
SIMULATION    scripts/simulation, scripts/systems, scripts/entities   tick-based, no rendering
DATA          data/, scripts/data                                     Resources and JSON, no logic
PRESENTATION  scripts/ui, scenes/                                     frame-based, reads sim state
```

```
scenes/main/Main.tscn   the root scene (Control): the CDS screen layout and the Simulation node
scripts/core/           main.gd (the wiring), order.gd, geo.gd, debug.gd, game_options.gd,
                        save_game.gd, commander_log.gd, campaign_book.gd, dev_harness.gd and the
                        interface suites it starts (*_smoke.gd)
scripts/simulation/     Simulation and its managers, SimClock, Track, SensorContact, Sonobuoy,
                        RelativeMotion, MissionObjective, the scenario loader, index and workshop,
                        SimSnapshot, AirMission, GroupAttack
scripts/systems/        static rules and the AI: Movement, Detection, Combat, Damage, AirDefence,
                        TorpedoDefence, DefensiveResponse, Acoustics, Bathymetry, Terrain, Landmass,
                        Formation, BearingSolution, SubmarinePower, SubmarineComms,
                        SubmarineInitiative, TowedArray, DippingSonar, CommandTraining,
                        AIController, AIPlan
scripts/entities/       Unit (ground truth for every platform) and Weapon (a round in flight)
scripts/data/           PlatformSpec, SensorSpec, WeaponSpec and DataDB, which scans data/
scripts/ui/             the chart and its layers, the regional map, the 3D view, the data display,
                        the boards, menus and dialogs, the front end, the theme and the sound
data/platforms/         platform specs in aircraft/, cold_war/, helicopters/, submarines/,
                        surface/ and theatres/ (the nation is a field, not a directory)
data/sensors/ data/weapons/   sensor and weapon specs (.tres), referenced by id
data/scenarios/         the eighteen missions (JSON); data/campaigns.json orders the operations into campaigns
data/bathymetry/        the regional sea-floor and land-height rasters
data/voice/             the crew's phrases
assets/                 models, renders, icons, fonts and audio (see assets/README.md)
tests/                  the headless regression suite
tools/                  interface suites, verification scripts, the data builders (scenarios/),
                        the art pipeline (art/, blender/), audio (audio/) and the browser build (web/)
work/                   exports, screenshots and test output; not committed
docs/                   the GitHub Pages site: the landing page, docs/play/ (the browser build)
                        and the notes the pages and the catalogue cite
```

## The runtime tree

```
Main (Control, main.gd)              theme = UITheme.build(); global keys; routes orders
│                                    owns a DevHarness, which is scaffolding, not gameplay
├── Simulation (Node)                loads a scenario, forwards SimClock.tick to the managers
│   ├── UnitManager                  the units; issue_order(), movement and tasks each tick
│   ├── TrackManager                 each side's tracks: observe, classify, age, drop
│   ├── ThreatManager                each side's reports of inbound rounds (ThreatReport)
│   ├── SensorManager                the 1 s sensor cycle, a quarter of the observers a tick
│   ├── WeaponManager                launches, rounds in flight, seekers, hits, intercepts
│   ├── AviationManager              decks, fuel, recovery, sonobuoys
│   ├── MineManager                  minefields, who has charted what, sweeping and neutralising
│   ├── AirMissionManager            CAP, reconnaissance, ASW search and strike missions
│   ├── GroupAttackManager           attacks shared across several ships
│   ├── MissionManager               objectives, victory and defeat, effectiveness
│   ├── OperationDirector            the operation's events and seeded variations
│   └── AI_<faction> (AIController)  one per computer-commanded side; the sides think in two turns half a second apart
└── Layout (VBox)                    the CDS screen
    ├── Upper                        the top 68%: the chart, or the 3D view when G has swapped them
    │   ├── TacticalMap              the plot in one custom _draw(), with the floor, land, coast and
    │   │                            marks layers as children; zoom, pan, hook, input
    │   └── StatusBoards             the boards on A: OrdersPanel, UnitPanel, ContactPanel, comms,
    │                                assessment
    ├── MapEdge                      the bevel under the chart
    └── BottomStrip                  the bottom 32%, each pane in a BevelFrame
        ├── RegionalFrame            RegionalMap, built in code: the whole battle space
        ├── ViewFrame                WorldView, built in code: the 3D view of the hooked item
        └── DataFrame → DataDisplay  the hooked item's data, watch time, time scale, message lamp
```

The managers under Simulation are created in `simulation.gd`, not in the scene. Main also creates in code the radio traffic (`RadioNet`), the right-click menus (`CdsMenus`), the key board (`KeyCommands`), the crew voice and the full-screen overlays: operations desk, editor, briefing, after-action report, Actions palette, Air Operations, Fleet Operations, Weapon Control, Saved Engagements and Reference. `ConfirmDiscard` is the one question asked before work is thrown away, and `UITheme.dialog_header` gives every dialog the same title and CLOSE. The autoloads are `SimClock`, `Debug` and `SoundFx`.

Units are in nautical miles on a flat plane with y north; speeds in knots, bearings in degrees true, altitude in feet and depth in metres. The scenario's map anchor ties the plane to latitude and longitude.

## Where things are

| File | What it does |
|---|---|
| `scripts/core/main.gd` | the seam: wires simulation signals to the screen, owns the hook, routes orders, the key map and the screens |
| `scripts/ui/tactical_map.gd` | the chart: one `_draw()` for the plot (symbols, leaders, labels, routes, readouts, the radio line), `draw_marks` and `draw_coast` for its two layers, and its input |
| `scripts/ui/chart_marks.gd`, `chart_coast.gd`, `chart_annotations.gd` | the layer of moving marks redrawn every frame, the coastline layer redrawn when the view moves, and the commander's own marks, fixed range circles and corridors |
| `scripts/ui/chart_floor.gd`, `chart_land.gd`, `chart_relief.gd`, `chart_palette.gdshaderinc` | the relief chart under it: sea-floor bands, land heights and hill shading |
| `scripts/ui/map_symbols.gd`, `chart_labels.gd`, `chart_readout.gd`, `sensor_coverage.gd` | NTDS and graphic symbols, track-number placement, the readout's formats, coverage shading |
| `scripts/ui/radio_net.gd`, `radio_line.gd` | message traffic: the radio line, the comms board and the data display's lamp |
| `scripts/ui/commander_picture.gd` | the force's picture the chart and warnings show, whatever is hooked |
| `scripts/ui/world_view.gd`, `world_scene.gd`, `world_camera.gd`, `world_presentation.gd` | the 3D view: what may be shown (`WorldPresentation`), the cameras and the scene |
| `scripts/ui/world_materials.gd`, `world_*.gdshader` | how models look in the 3D view: finishes by navy, waterline, wakes, lights, rotors, plotted and underwater looks |
| `scripts/ui/data_display.gd`, `readout_window.gd` | the data display, bottom right, and its expanded readout |
| `scripts/ui/status_boards.gd` | the boards on A, hosting `orders_panel.gd`, `unit_panel.gd`, `contact_panel.gd`, `defence_board.gd` and the comms history |
| `scripts/ui/cds_menus.gd`, `key_commands.gd`, `command_palette.gd`, `command_bar.gd` | right-click menus, the H board, Ctrl+K and the command strip |
| `scripts/ui/fleet_operations.gd`, `fleet_roster.gd` | task-group readiness, selection, formation and defence orders; the roster and its search |
| `scripts/ui/mission_reports.gd` | Progress from the commander's reports. Use `MissionReports.progress()` for live displays. `MissionObjective.progress()` alone may read unreported damage or positions. |
| `scripts/ui/air_operations.gd`, `weapon_control.gd`, `briefing_panel.gd`, `after_action.gd` | in-mission dialogs |
| `scripts/ui/scenario_menu.gd`, `scenario_editor.gd`, `platform_library.gd`, `saved_engagements.gd` | the front end: operations desk, editor, Reference and saves |
| `scripts/ui/ui_theme.gd`, `jfc_style.gd`, `ui_icons.gd`, `interface_scale.gd` | the theme (built in code, no `.tres`) and the shared dialog header, bevels and lamps, icons, interface size |
| `scripts/ui/confirm_discard.gd` | the shared question before leaving, restarting, clearing or deleting work |
| `scripts/ui/sound_fx.gd`, `crew_voice.gd`, `user_settings.gd` | sound cues and the ambient bed, the bundled crew radio clips, preferences in `user://settings.cfg` |
| `scripts/simulation/sim_snapshot.gd`, `scripts/simulation/snapshot_checks.gd`, `scripts/core/save_game.gd` | saved engagement format, model checks before loading and files on disk |
| `scripts/simulation/mine_manager.gd`, `naval_mine.gd` | the fields a scenario lays, what fires a mine, hunting, sweeping and the berth ships give a charted one. A mine is ground truth: under `scripts/ui/` read it only through `charted_by(player side)` |
| `scripts/simulation/scenario_workshop.gd` | seeded custom fleets, authoring validation and reinforcement export |
| `scripts/systems/ai_controller.gd`, `ai_plan.gd` | the opposing commander: it works from its own tracks and follows the scenario's plan |
| `scripts/core/commander_log.gd`, `campaign_book.gd`, `campaign_force.gd` | best results per mission, campaign gates and optional returning ship condition over `data/campaigns.json` |

## Run the game

Godot 4.7.2 is the engine. The commands below say `godot`; use the path to your binary (on the cloud container it is `~/godot/godot`).

```sh
godot --headless --path . --import --quit    # once after cloning, and after adding a class_name
godot --path .                               # the operations desk
```

## Tests

```sh
godot --headless --path . --script tests/run_tests.gd                                  # the whole suite
godot --headless --path . --script tests/run_tests.gd -- --only=test_attack.gd,test_cds.gd   # a few files
python3 tools/test_runner_self_check.py "$(command -v godot)"                         # check targeted runs and immediate and deferred errors
```

Each run creates a private library under `user://test-run-…` and redirects the default log, saves and settings with it. Tests with their own overrides should restore the previous values when done. The runner discovers every `tests/test_*.gd` file in name order, so a new test file needs no registration. Each file extends `TestCase` (`tests/test_case.gd`) and each `test_*` method is a test. The runner resets the static world state (terrain, sea floor, weather, light, jammers) before each file, so a file starts from open ocean in daylight; within a file, a test that loads a coast or sets the environment should clear it again. An engine error during a test fails it. The full suite takes several minutes. It ends with `N tests, 0 failed`.

The two replay drivers call `tools/replay_run.py` to give each engine process its own output path. A missing or empty result, a script or engine error in the log or a nonzero exit fails that step. An older file in the output directory cannot satisfy it. Northern Passage also checks each requested policy, seed and verdict, including under optimized Python. The runner self-check includes these cases. Run `python3 -O tools/test_replay_verifiers.py` to check the drivers alone without starting the engine.

## Interface suites

For a targeted run, `--only` takes comma-separated filenames from `tests/`. Repeating the flag combines the selections. Files run once each, in discovery order. A missing suite or empty selection stops the run before the first test and exits with code 2.

`.github/workflows/tests.yml` runs on every pull request and on pushes to `main`. It first checks that the scenario data is what the builders write (`rebuild_all.py --check`, under Data builders), imports the project, runs `tools/test_runner_self_check.py` and the regression tests, and then these. The two Python scripts run headless; the rest drive the real game window with mouse and keyboard and need a display, so on a server wrap each in `xvfb-run -a -s "-screen 0 1280x720x24"` with the screen size matching `--resolution`. `$GODOT` is the path to the Godot binary.

```sh
python3 tools/verify_northern_passage.py "$GODOT"                       # Northern Passage outcomes and deterministic replay
python3 tools/verify_save_continuation.py "$GODOT" work/save-continuation --quick   # a save continues identically in a new process
godot --path . --resolution 1280x720 --script tools/passage_playtest.gd -- --policy=escort --seed=31 --capture          # also at 1920x1080
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/command_watch_playtest.gd -- --seed=31 --capture   # also at 1920x1080
godot --path . --resolution 1600x900 -- --cold-war-smoke                                                                # command deck
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --seed=31 --capture   # also at 1920x1080
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --coastal-editor-only --seed=31 --capture --scenario-storage=res://work/ci-coastal-saves --output-dir=res://work/ci-coastal   # the coastal test fixture, from import to the chart
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --views-only --capture --seed=31 --output-dir=res://work/ci-views   # name, preview, recall and remove a view
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --air-wing-only --capture --seed=31 --ui-scale=125 --scenario-storage=res://work/ci-wing-saves --output-dir=res://work/ci-wing  # station group, Enter, capacity and Undo
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --air-watch-only --capture --seed=31 --ui-scale=125 --output-dir=res://work/ci-air-watch  # live queues, Shift-click, Shift+F3, search, airborne fuel, RTB watch, recovery and right-click flight commands
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --broken-signal-only --capture --seed=1 --ui-scale=125 --output-dir=res://work/ci-rescue  # south via Andersen, seed 2 for USS America
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/fleet_command_playtest.gd -- --broken-signal-only --quick-rescue --capture --seed=2 --ui-scale=125 --output-dir=res://work/ci-quick-rescue  # dispatch by right-click
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --tasking-only --capture --seed=2 --ui-scale=125 --output-dir=res://work/ci-orders  # Marianas Relay, changes to USS Ohio's station, locate and revisit
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --comms-only --capture --seed=31 --ui-scale=125 --output-dir=res://work/ci-comms  # filter and hold COMMS through a landing, locate the report and return to live traffic
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --course-only --capture --seed=31 --ui-scale=125 --output-dir=res://work/ci-course  # two ships change course while a flight returns
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --ruler-only --capture --seed=31 --ui-scale=125 --output-dir=res://work/ci-ruler  # chain, undo and dismiss chart measurements
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --timer-only --capture --seed=31 --ui-scale=125 --output-dir=res://work/ci-timer   # set, cancel and run to a scheduled pause
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/deep_command_playtest.gd -- --seed=31 --capture
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/recognition_playtest.gd -- --capture --output-dir=res://work/ci-recognition
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/recognition_playtest.gd -- --compare-only --capture --ui-scale=125 --output-dir=res://work/ci-compare  # linked angles, scale, independent framing, empty search and release
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/recognition_playtest.gd -- --lookup-only --capture --ui-scale=125 --output-dir=res://work/ci-lookup  # keyboard search, ship register, ordnance, focus and return
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --output-dir=res://work/observer   # add --clip for an eight-second PNG sequence at 24 fps
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --dive --output-dir=res://work/dive   # check the wake against a stopped boat, then inspect descent, seabed, depth and night
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --horizon --output-dir=res://work/sky   # check the horizon, night hull contrast, lunar disc and reflected light
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/observer_gallery.gd -- --moon --output-dir=res://work/moon   # just the night sky frames
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --aboard --output-dir=res://work/aboard   # check the observer posts on four ships and both airfields
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --polar --output-dir=res://work/polar   # compare snowfall, drift ice and open water at one instant
godot --audio-driver Dummy --path . --resolution 1600x900 --script tools/observer_gallery.gd -- --splashes --output-dir=res://work/water   # check the spray, foam and return to clear water
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/observer_gallery.gd -- --portraits --output-dir=res://work/mission-portraits   # review before updating assets/ui/operations
godot --audio-driver Dummy --path . --resolution 768x432 --script tools/observer_gallery.gd -- --angles   # check all five Angle menu views for every platform at two ratios
godot --audio-driver Dummy --path . --resolution 768x432 --script tools/observer_gallery.gd -- --airframes   # project the full aircraft catalogue into both observer sizes
godot --audio-driver Dummy --path . --resolution 768x432 --script tools/observer_gallery.gd -- --submerged   # check every boat in both observer sizes at three depths
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/air_mission_playtest.gd -- --output-dir=res://work/ci-air-1280   # also at 1920x1080
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/command_priorities_playtest.gd -- --seed=31 --capture --output-dir=res://work/ci-priorities-720   # also at 1920x1080
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/readout_playtest.gd -- --seed=31 --capture --output-dir=res://work/ci-readout
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/command_training_playtest.gd -- --seed=31 --capture --output-dir=res://work/ci-command-training
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fidelity_playtest.gd -- --seed=31 --ui-scale=125 --capture --output-dir=res://work/ci-fidelity
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/operational_fittings_playtest.gd -- --output-dir=res://work/ci-operational-fittings
godot --path . --resolution 1600x1000 -- --aviation-smoke                                                               # air operations
godot --path . --resolution 1600x900 -- --fleet-workshop-smoke --scenario-storage=res://work/ci-workshop-1600           # also at 1280x720
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --fleet-scale-only --seed=31 --scenario-storage=res://work/scale-missions --output-dir=res://work/fleet-scale --capture
godot --audio-driver Dummy --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --large-workshop-only --seed=31 --scenario-storage=res://work/ci-large-missions --output-dir=res://work/ci-large-workshop   # a 262-hull fleet: build, roster, save, play
godot --path . --resolution 1600x900 -- --weapon-control-smoke --scenario-storage=res://work/ci-weapons-1600            # also at 1280x720
```

`--scenario-storage=res://work/<name>` gives a run its own custom-mission library, so it neither reads nor writes yours. Screenshots and results go under `work/`, which is not committed.

The scenario sweep reads one machine-readable result from the game's `--dump` log. It checks the scenario ID, seed, AI control, landmass count, final grounding count and exact quarter-second time. A sample runs to 6,000 seconds even when a mission ends earlier. A campaign run needs a victory or defeat within 12 simulated hours. The report checks positions at the finish. Engine errors, missing or duplicate reports and timeouts fail the run. The current log stays in the results directory on timeout.

Run `python3 -O tools/test_smoke_scenarios.py` for the controlled failure cases. The runner self-check includes them.

Slower checks that CI does not run:

```sh
python3 tools/smoke_scenarios.py "$GODOT" work/sweep                     # all eighteen missions to 6,000 s, AI on both sides
python3 tools/smoke_scenarios.py "$GODOT" work/watches --through-watch    # thirteen operations until a result, two seeds
python3 tools/opening_plans.py "$GODOT" --seeds=2,13 --jobs=4            # scripted openings against the AI, tabulated (about 20 minutes on four cores)
godot --headless --path . --script tools/measure_sensor_cycle.gd -- --paths=reference,optimized --repeats=3
godot --headless --path . --script tools/measure_save_history.gd  # opening, checking and rotating 70 private saves
godot --headless --path . --script tools/measure_damage_control.gd  # ship damage, from zero to 96 casualties
godot --headless --path . --script tools/autosave_frames.gd -- --autopilot --ff=1500 [--no-worker]   # the longest frame with and without an autosave
godot --path . -- --scenario=... --run=5 --perf=8 --perf-autosave=3 --perf-hold-rate   # the frame budget at 60x, with an autosave forced three seconds into the sample
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs  # boot the browser build, save, reload, load, delete
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-airborne --airborne  # Shift-click a patrol, set an RTB watch, reopen with Shift+F3 and cancel
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-air --air-watch  # compare the flight queues and chart after folding, arming a launch pause and clearing it through F3
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-rescue --rescue  # Send a crew straight from a casualty on the chart
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-orders --tasking  # --start-paused takes command before advancing to the change of orders
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-player --player-session  # toggle crew voice and check quicksave and autosave after reload
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-comms --radio-log  # review a timed call and compare three retained plots after reloading from browser storage
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-drags --chart-drags --pause-timer  # cancel both chart drags and restore a saved coast and timer
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-wing --air-wing  # add a shore group and P-8A, then check the saved aircraft across reload
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-fleet --fleet-builder  # search, assign a class and save 1,000 hulls
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-return --return-visit  # test a second visit with a disk cache
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-moon --moon  # check moonlight and both ways of restoring the 3D controls in WebGL
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-dive --dive  # surface with USS North Dakota and restore the underwater view in WebGL
NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs docs work/browser-escort --escort  # board Roald Amundsen and compare the restored orbit with the opening view
```

Append `--timings` to the `--fleet-scale-only` command to measure pointer movement, regional map updates and 200 individual simulation ticks. The regional samples time 64 CPU updates after reloading the paused fleet, first with one ship selected and then with the full friendly roster. They include preparing the dots and layers. Rendering and presentation to the screen are separate. The JSON report also gives the median, 95th percentile and slowest simulation tick in milliseconds, separately from save and load time. Compare the same seed, build type and machine.

That flag also measures a 60-frame pointer sweep across the paused chart before the ship chooser opens. The `pointer_*` fields report full plot draws and the time spent dispatching input and issuing chart drawing commands. The measurements exclude GPU and 3D render time. To compare redraw counts at the same simulated display rate, put `--fixed-fps 60` before `--script` in the command.

To check underwater framing at 140 m, compare [USS North Dakota in the earlier observer](docs/2026-12-12-underwater-view.png) with [the new WebGL capture](docs/2026-12-18-north-dakota.png). The browser check with `--dive` freezes the mission clock, switches to the surface and returns underwater. It compares the central viewport so the clock and controls stay outside the test. For the wake and seabed checks, run the native observer gallery with `--dive`.

`tools/measure_sensor_cycle.gd` times the shipped sensor cycle against the original pair-by-pair passes in `tools/measure_sensor_cycle_reference.gd`, which `SensorManager` runs instead of its own while its development switch `reference_path` is on. `tests/test_sensor_cycle.gd` uses the same switch to check that both make the same reports in the same order. `tools/autosave_frames.gd` (with `tools/autosave_frames_run.gd`) forces an autosave on the command screen through `SaveGame.force_next_autosave` and prints the longest frame beside the longest without one; `--no-worker` writes it a stage a frame, as the browser build does. The sound mix has its own playback check, `tools/audio/audio_playtest.gd`, described with the audio build in `assets/audio/README.md`; `tools/web/audio_check.cjs` checks sound in the browser build.

## Data builders

The Python builders in `tools/scenarios/` write every scenario, the 1990 catalogue (`data/platforms/cold_war/` and the `cw90_*` weapons and sensors, listed in `data/cold_war_1990_manifest.json`) and the 2027 theatres catalogue (`data/platforms/theatres/` and the entries listed in `data/theatres_2027_manifest.json`). The rest of the catalogue is hand-written resources. Change a builder and rebuild; a hand edit to a generated file is undone by the next rebuild.

```sh
pip install -r tools/scenarios/requirements.txt       # shapely and pyshp
python3 tools/scenarios/rebuild_all.py                # regenerate data/ in dependency order
python3 tools/scenarios/rebuild_all.py --check        # rebuild and compare in a temporary copy
python3 tools/scenarios/test_rebuild_all.py           # verify file isolation and failure handling
```

`--check` runs the builders on a temporary copy of the scripts and data. It compares file contents byte for byte and checks Git for local changes under `data/`. A running game can continue reading the originals even if a builder stops halfway. CI runs this check first. Use the command without `--check` to regenerate the working files. The regional coastlines, sea floor and land heights come from `import_coastlines.py`, `import_bathymetry.py` and `import_relief.py` over the Natural Earth and GMTED2010 downloads named in `regions.py`; their output is committed, so playing and rebuilding scenarios need no network access. `operation_design.py` and `build_command_training.py` apply the recognition briefs in `recognition_brief.py`.

After changing a surface or submarine mesh, run `python3 tools/art/bake_hull_shade.py <platform_id>` with Python, NumPy, SciPy, trimesh and Pillow. Reimport and commit its `assets/observer/shade/` sheet and import sidecar. Use `--check` to compare every ship with its current model.

Changes to flight decks, landing circles or their origins also need `python3 tools/art/bake_deck_masks.py`. Reimport the greyscale masks in `assets/observer/decks/` with mipmaps and 3D compression detection off. Run `python3 tools/art/bake_deck_masks.py --check` and the carrier deck tests.

When changing an angled landing strip, keep the two endpoints in the model manifest with the painted line. Check `tests/test_deck_motion.gd` for the approach, handoff to flight, camera clearance and viewpoint priority. For a transfer in play, open Pacific Lifeline's Marianas exercise, select Andersen, choose **At base → Aircraft** and send the C-5M to Saipan. Switch the post to Saipan to see it arrive. The observer only moves the display models.

After reimporting a ship or aircraft, run `godot --headless --script tools/art/bake_light_points.gd`. Include the resulting `scripts/ui/world_light_points.gd` in the change. The world view reads those positions directly. The test in `tests/test_world_finishes.gd` checks them against the model vertices.

Models and recognition art are built without Blender by `tools/art/` (`rebuild_air_subs.sh` for the revised aircraft and submarines, `render_assets.gd` for the renders); `tools/blender/` is the earlier pipeline, and must not be used to rebuild the entries `tools/art/` maintains. `assets/README.md` and `assets/audio/README.md` describe both pipelines and the audio build.

### Changing orders during an exercise

`training_beacon` shows a search with two possible outcomes. Use a distinct objective ID for each possible fix. The ship arrives only after the objective chosen at the previous check-in is complete. The first legs use `phase_only` so finishing one cannot end the watch. Gate a landing task with `after` if earlier landings should give no credit. The radio and F1 can locate a newly assigned area or a friendly rescue ship visible when the change is issued. A quoted report or a revised station takes priority.

A named wing entry with `callsign` or `squadron` can provide an objective name such as `King 71`. The number starts at `first_modex`, defaulting to 1. A wing with automatic names has no stable name to use here.

### Takeoff and recovery motion

Flight operations step once per `AviationManager.CYCLE_DT`. A roll or recovery timer needs the time since that cycle, including the completed navigation ticks and the fraction of a tick still on the clock. The observer uses the visible landing site and the same approach functions as the simulation. A drawn aircraft cannot change its orders, advance fuel burn or report touchdown. `tests/test_approach_motion.gd` measures launch and landing progress between ticks and checks a stopped catapult.

### Rendering while paused

The observer keeps its process callback active. `world_pause.gd` can stop the 3D viewport after two matching draws. Its key uses the displayed models, camera, terrain and lighting. If a new effect can change while paused, include the value that changes the image or call `_pause_frames.clear()` at its source. Test a saved paused view, a camera move and a return to play. `tests/test_world_view.gd` checks viewport updates separately from visibility.

### Timed exercises

`build_pacific_lifeline.py` writes the two relief exercises. Each has a `pace_par_s` strictly before its unconditional time limit under `objectives.loss`. A win at or before par earns full pace credit. A later win earns the fraction of the interval between par and deadline still remaining. A defeat earns none. Both exercises use the same order, cargo and deck checks as an editor mission.

### Airlift in authored missions

A base with a loaded transport can be given `"airlift_to": "East Field"` to let the computer commander dispatch to a friendly host by callsign. A human commander uses the Airlift tab in F3. The named destination is preselected. The order reserves space using the existing recovery queue. Dispatch is a one-way transfer and cargo is issued only when an aircraft enters the scenario.

The editor's **Deliver supplies by air** task writes `supplies_delivered`. Set a positive whole `count` of crates and either a `faction` or the receiving hosts in `callsigns`. A task with `after` counts deliveries from unlock. The task uses the cumulative `cargo_received` at each base independently of the remaining `service_crates`. Both counters, the remaining cargo and the original destination ID survive a save.

## Save history

A load first checks the file, then validates the command screen in `scripts/ui/saved_presentation.gd` and the model in `SimSnapshot.Checked`. A malformed group, track number, clock or log fails before the current engagement changes or any recovery slot rotates. Missing presentation fields still use their legacy defaults. Optional overlays such as chart aids keep the entries they can draw and ignore unusable ones.

`snapshot_checks.gd` checks the saved timers, observer positions, operational lists and references before the simulation installs the embedded scenario. The reader uses the same entity variables, exceptions and manager field lists as the writer. Native properties, scene connections and retired fields stay out of the restore. Keep the old sensor cycle valid until its first tick, including when a player immediately saves again. When changing the format, run `test_snapshot_validation.gd`, `test_save_migration.gd` and the continuation checks.

Use `SaveGame.next_autosave_slot()` for automatic writes. It returns the next number after all existing numbered slots, including files that cannot be read. Pruning checks the header and checksum before counting a file against the history. Non-canonical numbers and headers tagged as manual or quick are excluded. Older automatic files can lack a kind. Manual saves start with the current millisecond and skip occupied slots, including interrupted writes. File listing and rotation both accept an interrupted replacement with only a `.previous` file.

The file format lives in `scripts/core/engagement_file.gd`. Both loading and listing verify the checksum before decoding any Variant. `SaveGame.Listing` reads compressed data in 128 KiB blocks. The dialog checks one block when opening and aims for 4 ms per subsequent frame. A single block or OS delay can take longer. Closing the dialog releases the reader. Loading reopens and checks the selected file.

The damage control benchmark runs two warmups and twelve measured ticks per layout. It prints the individual times in microseconds, the median in milliseconds and a digest of losses, damage, events and random state. Run the same two scripts on both revisions and compare the digests before interpreting times. The layouts are synthetic and time damage control alone.

The headless history benchmark creates 65 manual saves and five automatic saves in a private directory. Each includes a reproducible 512 KiB byte array. It reports nine runs after two warmups. The timer measures time spent inside the listed calls. Total time to display every row also depends on the frame rate. Compare runs on the same machine under similar load.

## Preferences

Use `UserSettings` for single settings. A group of changes belongs in one read and one write through `read_config()` and `write_config()`. An unreadable file is left alone. The staged writer keeps a previous complete copy readable if a replacement is interrupted. `GameOptions` keeps voice and ambient in the audio section and applies both at runtime before publishing a gameplay choice. Loading a saved engagement leaves the player's preferences intact.

## The dev harness

For a chart regression pass, use [the earlier Classic frame](docs/2026-12-11-classic-command.png) to check the space available to each pane. [The current North Cape frame](docs/2026-12-14-command-chart.png) shows the distance rails, inset readout and ship profile. Check their clearance at both interface scales, then swap the chart and observer. The smaller chart should release the compass and keep its scale bar.

To reach a tactical picture without playing to it, pass flags after a bare `--`. All of them are listed at the top of `scripts/core/dev_harness.gd`.

```sh
godot --path . --resolution 1600x900 -- --scenario=res://data/scenarios/gulf_01_hormuz.json \
  --seed=2 --fastforward=1800 --pick="USS Paul Ignatius (DDG 117)" --hold=2.5 --screenshot=work/shot.png
godot --path . --resolution 1600x900 -- --scenario=res://data/scenarios/pacific_02_taiwan_strait.json \
  --seed=2 --fastforward=2400 --run --perf=8               # the frame budget, printed as [Perf] lines
godot --headless --path . -- --scenario=res://data/scenarios/northern_passage.json --seed=2 --autopilot --fastforward=600 --dump   # state report after ten minutes
```

The ones used most: `--scenario=`, `--seed=` (pins every generator), `--fastforward=S`, `--autopilot` (the AI commands the player's side too), `--no-ai`, `--preset=classic`, `--pick=CALLSIGN` (and `--pick-own=CALLSIGN`, which hooks no track), `--run[=N]`, `--hold=S --screenshot=PATH`, `--dump`, `--perf=S`, `--perf-autosave=S`, `--perf-hold-rate` (keeps the clock at the `--run` rate through the sample when an engagement event would drop it to real time), `--classic-keys`, `--debug` (the truth overlay), `--open-menu[=SHELF]`, `--boards[=N]`, `--world-view=full|swap` and `--world-camera=NAME`. Screenshots need a window and open on the selected scenario. Use `--open-menu` for the desk. Headless runs use `--dump`. A driven run plays under Normal rules unless `--preset=classic` is given, and never reads or saves the player's own options.

### Measure Taiwan Strait in Chromium

Use the same late save for every sample. Run from the repository root with Godot 4.7.2, Node.js 20 or later, Playwright and a Chromium installation. Set `CHROMIUM` to the executable if you use a system browser.

```sh
godot --headless --script tools/sim_bench.gd -- --seed=31 --from=2400 --span=1
node tools/web/measure_taiwan.cjs
```

The tool serves the checked-in `docs/play` packs on loopback and supplies the save and benchmark arguments in memory. It opens a new 1600 × 900 window per speed. After warmup it records 25 wall seconds at 10× and 60× with both sides under AI control. The harness restores the requested rate after automatic slowdowns. Each JSON line records the actual simulated seconds per wall second, FPS, 95th percentile frame interval, draw calls, rate resets, renderer, game pack and save hashes. Keep the window visible. Use `--seconds=60` for a longer sample.

Default renderer selection follows Chromium. Use `--renderer=swiftshader` to measure software WebGL, or `--renderer=gl` to try desktop OpenGL in this temporary browser with Chromium’s GPU blocklist disabled. Check the reported renderer. Both can be software. `--headless` runs Chromium without a window. `--no-draw` keeps the browser game loop running with the viewports disabled, so its frame count measures processing only.

For a comparison with an older checkout, copy the same `.nfcsave` into its `work/bench/` directory. Run Node from the older checkout with the absolute path to the new `measure_taiwan.cjs`. The script reads the game and save from the current working directory. Check that the two outputs have the same `saveHash`, `renderer` and `viewport` and that `gamePack` identifies the intended build.

For the native comparison use the same save and speed indices 3 and 5. The loop measures processing with a 60 FPS cap. The dummy display can report a square viewport. For a matching window, replace `--headless` in the loop with `--audio-driver Dummy --disable-vsync` and keep `--perf-no-draw`.

The last three commands time quarter-second simulation steps over fixed intervals. The 1,000-hull mission uses fleet layout seed 83 and simulation seed 31. To compare versions, keep the same starting saves, alternate the runs and stop other benchmarks first. To check for changed battle outcomes, repeat with `--every=60` in place of `--no-digest` and compare the `[bench] digest` lines.

```sh
for rate in 3 5; do
  godot --headless --resolution 1600x900 -- \
    --scenario=res://data/scenarios/pacific_02_taiwan_strait.json --autopilot --seed=31 \
    --load="$PWD/work/bench/pacific_02_taiwan_strait-s31-t2400.nfcsave" \
    --run="$rate" --perf=25 --perf-hold-rate --perf-no-draw --perf-fps=60
done
godot --headless --script tools/sim_bench.gd -- --from=2400 --span=600 --no-digest --path-max
godot --headless --script tools/sim_bench.gd -- --fleet=1000 --span=120 --no-digest --path-max
godot --headless --script tools/sim_bench.gd -- --fleet=1000 --from=360 --span=120 --no-digest --path-max
# Include step timings for diagnosis in a separate run. Each [bench] step line
# gives the mission time and JSON timings in microseconds. The simulation
# timer excludes printing, but logging can affect scheduling between steps.
godot --headless --script tools/sim_bench.gd -- --fleet=1000 --span=120 --trace-steps
```

The fleet benchmark also writes the generated mission to `work/bench/fleet1000.json`. To measure the game loop from its opening, use the same clock settings as in Taiwan Strait.

```sh
for rate in 3 5; do
  godot --headless --resolution 1600x900 -- \
    --scenario=res://work/bench/fleet1000.json --autopilot --seed=31 \
    --run="$rate" --perf=25 --perf-hold-rate --perf-no-draw --perf-fps=60
done
```

See [the December measurements and review](plans/2026-12-18-fleet-performance.md) for the test conditions and results.

## The browser build

`docs/play/` is the browser build that GitHub Pages serves from `main:/docs`, so merging to `main` publishes it. The engine runtime there (`index.js`, `index.wasm` and the audio worklets) is the official Godot 4.7.2 web build and does not change with the game; the exported data and artwork have separate packs.

```sh
tools/web/build_web.sh                       # build four packs and record sizes and versions
python3 tools/web/split_pack.py --check      # verify the release without Godot
python3 tools/web/split_pack.py --check-export  # compare against a fresh export after import
python3 tools/web/test_split_pack.py         # binary round trips and negative controls
GODOT=/path/to/godot tools/web/build_web.sh
```

The script uses Godot 4.7.2 and Python 3. It exports one temporary web pack, verifies the resource checksums and groups the unchanged files into four regular PCKs. Commit `index.pck`, `models.pck`, `models-2.pck`, `portraits.pck` and `index.html` together. The main pack contains code, data, audio, maps, import paths and UID remaps. The models and recognition artwork load through the first autoload before the desk opens. The web loader passes `--web-art` to mount the artwork. This flag alone on the web is a player session. Additional arguments, headless launches and scripts keep the run separate from player preferences and automatic saves.

A browser may decline to cache a single large file. The two model packs divide the imported scenes by a hash of the model name. A ship and its shading and deck textures travel together. Each pack URL carries a version from the file content. Changes to one model leave the other pack available for reuse.

`--return-visit` opens the desk twice in one temporary Chromium profile. The local server gives packs a ten-minute cache lifetime and counts network requests. It expects one download per pack across the two visits. Cache limits vary by browser and available disk space. This check covers the PCKs only.

CI runs `--check-export` with Godot 4.7.2 after import. It reports missing, obsolete or stale resources without replacing the published files. It compares each UID with its path regardless of table order. Independent imports of GLB models can give the same scene different binary IDs. This check requires those scene paths and compares their import sidecars, but skips comparing the scene payloads across builds. The build itself still compares every byte with its original export. Rebuild and visually check the result after editing GLBs.

The parser in `tools/web/split_pack.py` checks for standalone v4 packs with relative offsets, no encryption and no patch records. A format change fails before publication. Recheck the reader and the writer when upgrading Godot.

Replacing the engine runtime itself is a full export and needs the 4.7.2 web export templates (the `web_*.zip` files and `version.txt` from the official `export_templates.tpz`) in `~/.local/share/godot/export_templates/4.7.2.stable/`. `export_presets.cfg` keeps the tests, tools, docs and the four smoke suites that only their flags load (`cold_war_smoke.gd`, `aviation_smoke.gd`, `fleet_workshop_smoke.gd`, `weapon_control_smoke.gd`) out of the pack, and a test checks that nothing a shipped script names or preloads is left out.

## Desktop builds

`export_presets.cfg` has a preset each for Windows, macOS and Linux beside the Web one. They filter the project exactly as the Web preset does, and `test_fix_junk_1.gd` fails if one drifts. A native export is a single pack, so it takes no `--web-art` flag, and a launch with no arguments is a player session with its own settings and saves.

`.github/workflows/release.yml` builds the downloads. Push a tag such as `v1.0.0`, or run **Desktop builds** from the Actions tab and type the version. The run exports all three, boots the Linux build under a virtual display until it draws the operations desk, packages four archives (the three desktop builds and `docs/play` as a web zip) with their licences and a checksum list, and attaches them to a **draft** release. Download and try the Windows and macOS archives from the draft, then publish it. A pull request that touches `export_presets.cfg`, `project.godot` or the workflow runs the same build without the release and keeps the archives for seven days as a workflow artifact.

To export by hand, install the 4.7.2 export templates and run, after an import:

```sh
godot --headless --path . --export-release "Linux" work/export/linux/NavalFleetCommand.x86_64
godot --headless --path . --export-release "Windows Desktop" work/export/windows/NavalFleetCommand.exe
```

Three things to know before changing any of this:

- **macOS needs a setting the repository does not carry.** Godot refuses a universal or Apple silicon export unless `rendering/textures/vram_compression/import_etc2_astc` is on. Turning it on in `project.godot` changes `project.binary`, which the browser build check compares, so every pack in `docs/play` would have to be rebuilt for a setting no texture here uses. The workflow switches it on for the macOS export alone and restores the file. To export macOS by hand, do the same and do not commit it.
- **Nothing is signed.** The macOS app carries Godot's built-in ad-hoc signature and is not notarized, and the Windows executable is unsigned, so both systems warn on first launch. `.github/release-notes.md` tells players what to click. The Windows executable keeps Godot's icon, since replacing it needs `rcedit`.
- **Only the Linux build is run by CI.** The Windows and macOS archives are checked for their contents and nothing more. Start each on a real machine before publishing a draft.

The macOS app's version is set in its preset and must match `Main.VERSION`; the same test checks it.

## Recording a clip

The clip on the README and the landing page (`docs/2026-12-20-picket-line-raid.gif`, `.mp4` and the `.jpg` poster) is Godot's Movie Maker mode driving the dev harness, 480 frames at 20 a second:

```sh
mkdir -p /tmp/raid
xvfb-run -a -s "-screen 0 1600x1000x24" godot --audio-driver Dummy --path . --resolution 1600x1000 \
  --write-movie /tmp/raid/f.png --fixed-fps 20 --quit-after 480 -- \
  --scenario=res://data/scenarios/pacific_02_taiwan_strait.json --seed=2 --fastforward=2786 \
  --pick-own="USS Ronald Reagan (CVN 76)" --run=1 --world-camera=action --chart-view=85,12,5
ffmpeg -start_number 12 -framerate 20 -i /tmp/raid/f%08d.png -c:v libx264 -pix_fmt yuv420p -crf 23 \
  -preset slow -movflags +faststart -an raid.mp4
ffmpeg -start_number 12 -framerate 20 -i /tmp/raid/f%08d.png -vf "fps=12,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=224:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  -loop 0 raid.gif
```

The first twelve frames are dropped because `--chart-view` settles a few frames after the scene loads. The screen must be as large as the window, or the frames come out cropped. The output folder must exist: Godot does not create it, and with the folder missing it writes no frames and still exits 0.

The command needs no local edits. Three things stand behind it:

- **The clock counts frames, not the wall.** In play `SimClock` measures real elapsed time, so a stalled frame still owes the time it took. The recorder takes a third to half a second to write each 1600 × 1000 frame, and on that clock a 20 fps recording ran the battle roughly ten times faster than the speed on the status bar. In Movie Maker mode (`OS.has_feature("movie")`) the clock takes each frame as the engine's frame delta instead, a twentieth of a second here, so the clip runs at the speed it shows on any machine. `--run=1` is 2×: the mission clock gains two seconds for each second of video, one second every ten frames. Fifteen seconds in, the first hit on the carrier drops the game to 1×, the status bar says so, and the clock gains one second every twenty frames from there.
- **Every frame holds all the ticks it owes.** In play a wall-time budget cuts a heavy frame short and drops its backlog, so the screen keeps moving and the clock runs slower than asked. A recording has no frame rate to protect, so Movie Maker mode steps without the budget, and `--clock-budget` and `--clock-target` do nothing there. At 2× a frame owes one tick at most; at 60× it owes twelve, and the recording runs all of them.
- **`--pick-own` leaves the contacts alone.** `--pick` also hooks the first track, which hands the data panel to a contact that is often stale. `--pick-own` selects the carrier and hooks nothing, so the panel shows the carrier.

## Rescue flights

Set `awaiting_evacuation` on the departure airfield. The optional `evacuate_to` names a different friendly airfield and gives F3 a preferred destination. The computer uses only explicit routes and reserves transports for waiting passengers before assigning cargo. Automatic dispatches are crew orders. A `people_evacuated` objective takes a positive whole `count` and either departure `callsigns` or a `faction`. A gated task starts counting at unlock.

Each `evacuation_seats` value is a game estimate for one group. A booking reserves seats and parking. Takeoff removes the group from the waiting list. Landing back at the origin restores the queue. Any other compatible friendly field credits the origin, including on diversion. Neither landing transfers crates or credits a sea rescue. Save coverage and the F3 playtest live in `test_air_evacuation.gd` and the `--evacuation-only` mode of `tools/air_mission_playtest.gd`.

Set `awaiting_rescue` on the surface ship. A base's optional `rescue_from` is the ship callsign to offer first in F3 and to dispatch to when the computer commands that side. A `people_rescued` objective takes a whole `count` and either a `faction` or source ship `callsigns`. Score the landing once against the source ship even if the aircraft diverts. The editor checks that the people are there. The eight `rescue_seats` values are gameplay estimates.

Use `--rescue-only --capture` after the `--` in the Air Operations playtest to start **After the Squall**, launch a Jayhawk from Bertholf, follow the pickup on the chart, save and reload the **Hoist** view, then verify the landing in flight history. The full save continuation check also reloads the exercise after the late arrival.

`RescueFlight.plan` shares ready aircraft and queue checks with `Airlift`. Only an accepted `Order.rescue` reserves passengers. The saved aircraft owns the reservation, its place at the ship and the party aboard. `tests/test_rescue_flight.gd` exercises recall, loss, concurrent arrivals, landing after a diversion and save continuation both during pickup and on the way home.

## Conventions that bite

- **Order an action, do not perform it.** The presentation never sets a unit's fields; it issues an `Order`.
- **Every new simulation field is saved, or listed as transient.** `SimSnapshot` saves the whole simulation; a field that is neither saved nor listed in `SimSnapshot.MANAGER_TRANSIENT` fails `tests/test_save.gd`. `tools/verify_save_continuation.py` checks that a save continues byte for byte in a new process.
- **A mission is checked against the catalogue before it starts.** `ScenarioLoader.refusal()` names the first unit, reinforcement or air-wing entry whose platform `DataDB` lacks; `Simulation.load_scenario()` and `Main.start_scenario()` refuse such a mission before the running engagement is touched, and the desk turns ACCEPT off with the reason. A saved engagement has the same check in `SimSnapshot.validate()`. Removing a platform therefore never starts a player's own mission with units missing.
- **An inbound round is a `ThreatReport`, never a `Weapon`.** `SensorManager._detect_weapons` and `TorpedoDefence._warn` file what one set measured through `ThreatManager.mark_detected`; `ThreatReport.observe` keeps the best look of the cycle. Displays, the AI and every defence decision read reports. `round_for()` hands the simulation the live round at the moment of launching at it, and only while it is held. `DefenceAnswer` and the banner's count also use it, to look up that clearance and nothing else; `scripts/ui` may not call it, and `tests/test_threat_reports.gd` scans for that. Seekers, guidance, collisions and decoy rolls use the round itself.
- **A round leaves the picture only where it was seen to end.** `ThreatManager.close()` closes the report on pictures that had it placed this cycle, or whose own unit was hit. Everywhere else it coasts, goes stale and is dropped with `threat_lost`, whatever became of it. `forget()` takes it off outright and is for tests and tools.
- **`DefenceAnswer` gives the reasons.** It makes the cycle's own tests on the same report without firing. A new rule that can hold fire needs its reason there too.
- **Threat report abstractions**, all in `threat_report.gd`: measured places carry a stated error but no scatter; a bearing carries a steady error worked from who is listening to what, so nothing is drawn from a random stream; the broad kind is known at first sight; a close-in burst and an anti-torpedo round are not reported at all. An order's clearance to engage is the side's own and is kept on the round (`Weapon.intercept_cleared`); displays learn of it only through `DefenceAnswer` and `AirDefence`.
- **A kill is `Track.confirmed_destroyed`, and it comes from evidence.** `weapon_impact` and `unit_destroyed` are the referee's signals: they feed scoring, own-ship damage and statistics, and leave a record in `TrackManager.pending_effects`. `SensorManager._effects_pass` asks who could have noticed it (`Detection.effect_evidence`, one rule for every side) and `TrackManager.enter_assessment` is the one place `Track.assessment` changes. For anything the player or the AI is to learn about an enemy, listen to `assessment_changed`. Do not infer a kill from `damage_estimate`; it sizes salvos. An attack is paced by when its own rounds were due (`Unit.salvo_due_s`, `GroupAttack.target_salvo`), never by when they ended.
- **`MissionObjective` progress is a referee channel.** A destroy task completes on what happened, not on what was seen. That is deliberate, and the only live exception.
- **A passive bearing is read from `Track.bearing_observation()` and worded by `BearingText`.** `Track.position` on a bearing-only track is a notional point, and `error_axis_deg` can be the axis of an old ellipse. Draw at `TacticalMap.symbol_position()`.
- **Use `Unit.has_route()` to ask whether a unit is idle**, not `waypoints.is_empty()`: a holding pattern or a station has no waypoints.
- **Every label that shows variable-length text needs `clip_text = true`**, or a long name widens the window and pushes panes off screen.
- **Full-screen overlays use `set_anchors_and_offsets_preset`**, not `set_anchors_preset`.
- **The theme is built in code** in `ui_theme.gd`: grey chrome from `build()`, the navy data family from `data_theme()`. A panel of data calls `UITheme.use_data_surface(self)`; a label on the wrong surface is unreadable.
- **The chart's plot is one `_draw()`**, not a node per unit, and hit testing is manual; the floor, land, coast, grid, coordinates, cursor and moving marks each have a shared layer. Track numbers are queued while symbols are drawn and placed afterwards by `ChartLabels`, so a new mark should go through `_queue_label`, not draw its own text.
- **The chart's plot redraws on a simulation tick or a view change, otherwise at `TacticalMap.IDLE_REFRESH_S`; what moves between those (threat rings, flashes, the hit edge, the radio fade) is drawn every frame on the marks layer (`ChartMarks`).** The pointer updates the coordinates and card layers. `ChartHover` reuses only the friendly positions and reports from that plot. A click or release always checks the current picture. A new chart animation goes in `TacticalMap.draw_marks` and `marks_animating`, not in the plot's `_draw`, or it will stutter or redraw the whole chart every frame. Hidden boards do not rebuild, so a test that reads a board's rows must show it first.
- **Command prompts** share the strip with saved groups and the expanded chart clock. Run `test_command_prompts.gd` after changing their wording or spacing. It checks the actual font against the space inside the label margins at 100% and 125% scale.
- **GDScript lambdas capture locals by value.** Use an array or another reference type.
- **The event log is quiet in release builds.** `Debug.event()` prints only in debug builds and scripted runs; a `print()` in gameplay code reaches a player's browser console.
- **Shader globals are declared in `project.godot`** (`[shader_globals]`, the `world_*` values). A shader that reads an undeclared `global uniform` fails to compile, in the browser as well.
- **No `instance uniform` in the 3D view's shaders.** Each instance that has them takes 16 of the renderer's 4096 slots (the WebGL uniform-block limit, on the desktop build too), and pooled models keep theirs while hidden. Use shared material variants, as `WorldMaterials.set_way` does; a test fails if one comes back.
- **The 3D view dresses models by material name.** `WorldMaterials.TABLE` maps each glTF material name to a finish; an unknown name keeps its flat authored colour.
- **Original assets only.** See `assets/README.md`.
- **Verify that a text edit applied.** More than one patch in this project's history silently matched nothing.
- **A headless run with no output at all** is usually a parse error in a script it loads; run the import step to see it.

## Before you call a change done

1. The full regression suite ends `0 failed`.
2. A change under `data/` or `tools/scenarios/` passes `python3 tools/scenarios/rebuild_all.py --check`; CI runs the same check.
3. The interface suites that cover what you touched pass (all of them run in CI).
4. A change to the model: the operations still play to an end with `tools/smoke_scenarios.py`, and a change that could move balance is flown with `tools/opening_plans.py` and compared with `main`.
5. A change to the screen: take a screenshot with the dev harness in at least one operation per theatre and look at it. The tests cover the model and the text of the screen; only a screenshot shows the chart.
6. For a change that ships, rebuild the browser build, boot it with `tools/web/browser_check.cjs`, and commit the updated packs and loader together.
7. Say what changed in [CHANGELOG.md](CHANGELOG.md).

Design notes that still describe the game: [the CDS screen](docs/2026-09-27-cds-screen.md) and [the command loop](docs/2026-10-01-fleet-command-command-loop.md). The catalogue's source ledgers are listed in [DATA_SOURCES.md](DATA_SOURCES.md).

## Battle Plans checks

`scripts/simulation/fleet_classes.gd` assigns ships to stations for the Fleet Builder preview and generator. Optional `blue_classes` and `red_classes` arrays contain ordered rows such as `{"platform":"usn_sub_ohio","count":3}`. An empty list leaves the seeded selection intact. Each reserved place consumes the ordinary draw. Changing one class leaves later automatic picks and positions alone. Check the class, era and remaining places before expanding rows.

The 1,000-hull graphical run searches for Ohio, enters eight boats, applies, reopens and cancels with Escape. It checks both preview classes against the generated lead ships. Pass Escape to the popup window. Sending it to the viewport bypasses the window's cancellation handling.

Fleet Builder sets `us_ship_names` for a new recipe. An absent key means numbered identifiers, preserving existing recipes. `scripts/simulation/ship_names.gd` uses an independent seeded draw. Add names in blocks of consecutive hull numbers. Include the step for nonconsecutive numbers or open a separate block after a gap. The editor offers the same list and excludes names taken in any reinforcement branch. The graphical `--fleet-scale-only` test clicks the switch, renames a guide and checks objective and formation links before the save round trip.

`scripts/simulation/battle_plans.gd` builds ordinary workshop documents. The author preview shows both forces. The desk and briefing show only the player’s side. A battle saved from the planner keeps its `battle_plan` recipe, which is how the desk knows to list it on the Battles shelf as well as on My Missions. The editor still supports contested holds (`opposed_by`, `advantage`). A tie banks hold progress until the lead is restored, and being outnumbered resets it. Keep those rules in MissionObjective so the editor, director and save system share one implementation.

Run the graphical journey under a desktop or Xvfb. Use a test scenario directory for the save and launch path.

```sh
godot --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --battle-plans-only --ui-scale=125 --scenario-storage=res://work/plan-saves --seed=31 --capture
```
