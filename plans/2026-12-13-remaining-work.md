# Naval Fleet Command: remaining work

Written 2026-12-13 as a handoff. It assumes no memory of the session that produced it. Every path, identifier, count and command below was checked against the repository at commit `550fee0`.

## The short version

The owner asked for seven things: make the game more realistic and closer in mechanics to the late-1990s fleet-command games, cut fluff, add naval combat systems, improve the game, improve graphics, fix bugs and streamline the code. One of the seven is done. The fluff cut is finished, reviewed, tested and merged as pull request #59. Everything else is still open, and none of it has been started in a way you can build on, so begin each workstream from the code, not from an earlier analysis.

Do the work in this order: the Battle Plans cleanup, then a read-only audit, then bugs, then combat systems, then graphics, then streamlining last. The reasoning for that order is in "Sequence" below.

## Where things stand

| Item | State |
|---|---|
| Repository | `jjnell95/naval-fleet-command`, Godot 4.7.2, GDScript, `gl_compatibility` renderer |
| Pull request #59 | Merged to `main` on 2026-12-13. Start from `main`. |
| Tests | At `550fee0`, the last code commit of #59: 1,769 headless tests, 0 failed, and every graphical step in `.github/workflows/tests.yml` passed. The only later commits add this plan. |
| Content | 11 missions (7 operations, 4 training), 144 platforms, 148 weapons, 173 sensors |
| Browser build | `docs/play/index.pck` was built from `550fee0`. Any later change to scripts, data or assets makes it stale. |

Read `DEVELOPING.md` before touching anything. It is accurate and its "Conventions that bite" section will save you several failed attempts. Then read the top entry of `CHANGELOG.md`, which records exactly what #59 removed and what it left.

## Rules that are not negotiable

These come from the project and from the owner. Breaking any of them has cost time before.

- **Original work only.** The game is in the tradition of a 1999 commercial title. Bring it closer in mechanics. Do not copy that game's name, scenarios, campaign, art, interface look or text. `assets/README.md` states the asset rule.
- **Simulation and presentation stay separate.** The simulation ticks at 0.25 s and never reads a UI object. The interface changes simulation state only by issuing an `Order` through `UnitManager.issue_order()`. It shows the player's own units at truth and everyone else only as tracks; nothing under `scripts/ui/` reads `Track.truth` except to associate a track with its unit. `Debug.enabled` is the one exception and is off in play.
- **Every new simulation field is saved or listed as transient** in `SimSnapshot`. `tests/test_save.gd` fails otherwise, and `tools/verify_save_continuation.py` checks a save continues identically in a new process.
- **Order types are stored by number.** Queued submarine orders save `Order.type` as an integer in `Unit.comms_pending`. Append new members to `Order.Type`; never insert or remove one. `RETIRED_45` is a deliberate placeholder for that reason.
- **Scenario data is generated.** Change the Python builders in `tools/scenarios/`, run `rebuild_all.py`, commit the result, and `rebuild_all.py --check` must pass. Never hand-edit a generated file.
- **Never skip, disable or weaken a test to get green.** A test that borrowed removed content as a fixture is kept and repointed.
- **All randomness comes from the seeded generators.** `tools/verify_northern_passage.py` replays a seed and compares outcomes; an unseeded call breaks it.
- **The browser build ships with the change.** As the last step of anything that touches scripts, data or assets, run `GODOT=~/godot/godot tools/web/build_web.sh`. It writes `docs/play/index.pck` and the pack size in `docs/play/index.html`; commit both. Then boot it with `NODE_PATH=/opt/node-tools/node_modules node tools/web/browser_check.cjs`. The build needs no export templates. The pack is not byte-reproducible (a cache table changes order), so compare its directory, not its bytes.
- **Shaders must run on WebGL 2.** No Forward+ features, shader globals are declared in `project.godot`, and no `instance uniform` in the 3D view's shaders.

## Decisions to get from the owner first

Ask these once, together, before starting. Each changes what you build.

1. **Should force state carry between campaign missions?** `data/campaigns.json` says nothing carries. The games this one follows kept losses and serious damage across a campaign's areas. This is the largest single design choice in the realism work.
2. **How should aircraft losses weigh in the score?** Restoring one-hit aircraft kills roughly doubled the player's aircraft losses in North Cape (10 to 20 over four trials) and Tartus (19 to 34), and raised them by half in Taiwan Strait (26 to 40). The Force term of the effectiveness score moved by two points at most. Either the score should notice, or the owner is content that it does not.
3. **Do contested holds stay?** Among generated goals only Sea control uses them, and no shipped scenario does. They are also a documented editor feature (see "Create a battle" in `README.md`) that players' own missions may already use.
4. **What replaces the Harbor Relief starter?** It is the Fleet Builder's headline button and has no opponent. The intended replacement is a small combat starter of the same shape.
5. **Is multiplayer in scope?** The original had it. This game is single-player and nothing here assumes otherwise.

## Sequence

Six workstreams, each its own pull request or a short series. Keep pull requests small; the fluff cut touched about 270 files and its review still found four real problems.

### 1. Finish the Battle Plans cleanup

This is the tail of the fluff cut. It is first because it is small and the generator is the one shipped feature known to be broken.

- **Generated battles never fight.** A Fleet action generated by `scripts/simulation/battle_plans.gd` and run with the computer on both sides for an hour of simulated time fired no rounds, and every track stayed unknown. The cause is not established. The first suspect is that generated documents carry no `recognition_affiliations`. `TrackManager` assigns a track's allegiance from that brief (`configure_recognition`, read near `track_manager.gd:650` and `:666`), from visual markings, from the commander's designation, or from seeing the contact launch (`observe_hostile_launch`), which cannot happen before someone fires. Ten of the eleven shipped scenarios get the brief from `tools/scenarios/recognition_brief.py` at build time, through `operation_design.py` and `build_command_training.py`; `carrier_qualification` has none; nothing writes one at run time.
- **Do not assume the brief is the whole cause.** An earlier attempt appears to have injected a brief into a generated plan and seen the same result: no rounds fired, nothing classified. That run was not recorded well enough to trust either way. Repeat it first. If a brief alone does not make the fleets fight, check that generated opposing units get a plan that closes and engages.
- **Two goals are won without a shot.** `Goal.CONTROL` ("Sea control") and `Goal.PASSAGE` ("Breakthrough") set `race` in `battle_plans.gd`, which shrinks the opening separation from 64 nm to 24 nm and the chart from 155 to 90, and both are won in about 25 minutes by driving one ship into a circle. Remove Sea control. Rebuild Breakthrough, today a plain `reach_area`, as a real opposed transit: standard separation, the exit beyond the enemy, a named ship must reach it.
- **If the owner drops contested holds,** remove `opposed_by`, `advantage` and `contested` from `MissionObjective`, including `contested` in `PROGRESS_FIELDS`, which is saved. Their other references are in `mission_manager.gd`, the validation in `scenario_workshop.gd`, `scenario_editor.gd`, `tactical_map.gd`, `sailing_orders.gd`, `voyage_plan.gd` and a check in `tools/battle_plans_playtest_run.gd`. Players' own missions that use them need a load path.
- **Stale wording:** the label "Fleet exercise" on the largest fleet group (`GROUPS[3]` in `battle_plans.gd`), "Fleet exercise %d" as the default mission name in `scenario_workshop.gd`, and "open-water exercise" in the coastline tooltip in `scenario_editor.gd`. Rename the group; do not remove it. It is the ten-ship size option for every goal and `tests/test_battle_plans.gd` builds plans with it.
- **Replace the Harbor Relief starter** per the owner's answer. Nineteen tests in six files use it. Six in `tests/test_harbor_relief.gd` test the starter itself. Thirteen elsewhere borrow it as a fixture for reach-area and aircraft-recovery tasks, hold and contest editing, weather, radio cues and a coastal chart with an airfield. The CI step `--harbor-relief-only` and `tools/fleet_command_playtest_run.gd` depend on it too. Grep before choosing the replacement's shape.

Done when a generated Fleet action with the computer on both sides classifies its contacts and exchanges fire, no generated goal can be won before the fleets meet, and the suite and data check pass.

### 2. Audit before building

Nothing below should be built from assumptions. Spend one pass reading the model and writing down, with file and line, what exists. The "What is modelled" section of `README.md` is the starting inventory and it is extensive. It also names what is simplified or absent: datalink latency and topology, illumination detail, mechanical launcher conflicts, logistics and replenishment at sea, and mine warfare.

Check specifically whether each of these exists, because the owner's reference for "like the original" names them and nobody has verified them here:

- Aircraft that engage hostiles without an order, as a doctrine the player can switch, alongside the existing automatic missile defence option in `scripts/core/game_options.gd`.
- Mission loadouts the player selects on the deck (air defence, anti-ship, anti-submarine, strike) with a rearm time.
- Automatic identification of contacts from behaviour and emissions, as distinct from the recognition brief and manual designation.
- Weather, sea state and time of day changing what sensors and flight decks can do.
- A damaged flight deck stopping launch and recovery.
- Towed arrays that deploy by themselves at low speed.

Write the result as a short table of present, partial and absent, each with its evidence. That table is the specification for workstream 4 and should go to the owner before you build from it.

### 3. Fix bugs

Hunt by area, and reproduce before fixing. A fix without a test that failed first does not count.

Known leads, none yet investigated to a cause:

- **Two operations may be too hard or their scripted plans too weak.** With `tools/opening_plans.py` on seeds 2 and 13, both Iceland-Faroe Barrier plans (`forward_barrier`, `gate_defence`) and both Hormuz plans (`close_convoy`, `sweep_ahead`) are defeated on at least one seed. The tool prints no verdict; its docstring calls a plan viable when it wins or holds a reasonable effectiveness on both seeds. This is true on the commit before #59 too, so the cut did not cause it.
- **Long watches still have quiet stretches.** Strike groups on a route of their own now search it, and Carrier Watch and Taiwan Strait have a late raid. North Cape's surface pair starts closer. Measure the longest gap between rounds before adding more events.
- **Whether two computer commanders resolve a battle is untested.** `tools/smoke_scenarios.py` stops every run at 6,000 simulated seconds, which is shorter than any operation runs (7,200 s to about 32,000 s in the baseline). Its "still open" results prove nothing. Run each operation with `--autopilot` past its watch or deadline, for example `--fastforward=20000 --dump` through the dev harness.
- **An unknown weapon in a custom mission is dropped silently.** Platforms are checked before a mission starts (`ScenarioLoader.refusal`); weapon fits are not.
- **Restart may do nothing** after loading a save whose mission file no longer exists. Reported in passing, not reproduced.
- **Resource leaks at exit.** The Harbor Relief suite prints "4 resources still in use at exit" locally and in CI. The Readout suite prints "2 resources still in use at exit" in local Xvfb runs but not in CI.
- **Tests write to the real mission library.** `ScenarioIndex` has no storage override except the `--scenario-storage` flag, so some tests create and delete files in `user://scenarios`.

Areas nobody has read line by line: `WeaponManager` and `ThreatManager` with the defence rules in `scripts/systems/` (`air_defence.gd`, `torpedo_defence.gd`, `defensive_response.gd`); `SensorManager` and `TrackManager`; the opposing commander (`ai_controller.gd`, `ai_plan.gd`); aviation (`aviation_manager.gd`, `air_mission_manager.gd`); and the interface's order routing and save round-trip.

### 4. Add combat systems

Build from the workstream 2 table, largest player-visible gain first. Each system needs spec fields, manager changes, an order and a menu entry, save support, a test, and a decision on whether the opposing commander uses it. A system the enemy cannot use is half a system.

Two catalogue gaps are already known: the San Antonio has no 30 mm guns or SPQ-9B, and the HC-130J has no surface-search radar, because the catalogue has no specs for them.

After any change that could move balance, rerun `tools/opening_plans.py` and compare with the baseline below.

### 5. Improve graphics

Start by taking screenshots, because the 3D view changed after the only assessment anyone made. Pull request #57 changed the ocean, swell and wake shaders. Pull request #58 changed the hull, ocean, sky and rotor shaders and added underwater views and aircraft animation. Before both, the dusk view showed near-black hulls with no fill light, blotchy foam across the whole sea, stray white sprites at the horizon, a hard-edged wake strip and flat cloud decals. Some of that is probably fixed. Find out which.

Use the dev harness under Xvfb at 1600x900 and look at every picture you take. `DEVELOPING.md` lists the common flags; the full list is the header of `scripts/core/dev_harness.gd`, including `--world-hours=H` for dusk and night, `--world-camera=tether|flyby|action|detached`, `--world-azimuth`, `--log-launches`, `--engage-after=S` for a launch and `--sink-after=S` for a sinking. Judge composition, lighting and legibility, not frame rate, since the test machines render in software.

### 6. Streamline last

Refactoring before the feature work would be redone. Candidates to verify, none confirmed as safe:

- `scripts/core/main.gd` and `scripts/ui/tactical_map.gd` are each over 4,000 lines.
- 45 of the 131 test files are named `test_fix_*`, which suggests duplication. (133 files match `tests/test_*.gd`; `test_case.gd` and `test_error_log.gd` are helpers.)
- `tools/blender/` is described as the earlier art pipeline.
- Four smoke suites live in `scripts/core/` and are excluded from the shipped pack by name in `export_presets.cfg`.
- `SensorManager.reference_path` is not dead code. It switches the sensor cycle to the original passes in `tools/measure_sensor_cycle_reference.gd`, and three test files use it as a parity check. Removing it removes their reference.

GDScript calls methods and signals by string, so grep for the bare name before calling anything unreferenced.

## How to verify

Run from the repository root. `rebuild_all.py` needs `pip install -r tools/scenarios/requirements.txt` first.

```sh
GODOT=~/godot/godot    # or the path to a Godot 4.7.2 binary
"$GODOT" --headless --path . --import --quit
"$GODOT" --headless --path . --script tests/run_tests.gd
"$GODOT" --headless --path . --script tests/run_tests.gd -- --only=test_attack.gd,test_cds.gd
python3 tools/scenarios/rebuild_all.py --check
python3 tools/test_runner_self_check.py "$GODOT"
python3 tools/verify_northern_passage.py "$GODOT"
python3 tools/verify_save_continuation.py "$GODOT" work/save-continuation --quick
python3 tools/smoke_scenarios.py "$GODOT" work/sweep
python3 tools/opening_plans.py "$GODOT" --seeds=2,13 --jobs=3 --out=work/outcomes.jsonl
```

The full suite takes about 20 minutes in one process. The graphical suites need a display: wrap each in `xvfb-run -a -s "-screen 0 WxHx24"` with the screen size matching that step's `--resolution`, exactly as `tests.yml` does. A headless run that prints nothing is usually a parse error, and the import step shows it.

## Balance baseline

From `tools/opening_plans.py` at commit `8a5be1c`, seeds 2 and 13, two plans per operation. The later commits of #59 do not touch the operations. The tool prints scenario ids, shown here beside the short names. The raw trials were not committed; `--out` writes a comparable file.

| Operation | Scenario id | Results across the four trials | Effectiveness |
|---|---|---|---|
| Northern Convoy | `cold_war_01_convoy` | 4 wins | 69% to 84% |
| Iceland-Faroe Barrier | `cold_war_02_barrier` | 1 win, 3 defeats | 4% to 100% |
| Carrier Watch | `cold_war_03_carrier` | 4 wins | 81% to 85% |
| North Cape | `aegis_bastion` | 4 wins | 58% to 77% |
| Taiwan Strait | `pacific_02_taiwan_strait` | 4 wins | 68% to 72% |
| Hormuz | `gulf_01_hormuz` | 2 wins, 2 defeats | 3% to 77% |
| Tartus | `med_01_tartus` | 4 wins | 73% to 76% |

The simulation is deterministic for a seed, so any difference from this table is caused by your change. Two seeds cannot tell you a win rate; they can tell you something moved.

## What went wrong last time

Three things cost the previous session most of its time. Plan around them.

- **`main` moved underneath the work.** Two pull requests merged while the cut was in progress, one of them adding the kind of content being cut. Fetch `main` before each workstream and again before opening a pull request.
- **Fixture coupling hid the real cost of removals.** Removed missions had become the default fixtures for unrelated tests; the mission removal alone touched 19 test files. Before deleting anything, grep the tests for it.
- **Reviews found what tests did not.** A full green suite still let through a mission that started with units missing and a test that had quietly stopped covering the code it was written for. Have every change read by someone who did not write it. The same applies to this plan: its first draft had 22 factual errors that a check against the repository caught.
