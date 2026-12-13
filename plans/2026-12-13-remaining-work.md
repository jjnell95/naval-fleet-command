# Naval Fleet Command: remaining work

Written 2026-12-13 as a handoff. It assumes no memory of the session that produced it.

## The short version

The owner asked for seven things: make the game more realistic and closer in mechanics to the late-1990s fleet-command games, cut fluff, add naval combat systems, improve the game, improve graphics, fix bugs and streamline the code. One of the seven is done. The fluff cut is finished, reviewed, tested and waiting in pull request #59. Everything else is still open, and none of it has been started in a way you can build on, so begin each workstream from the code, not from an earlier analysis.

Do the work in this order: merge-dependent cleanup of Battle Plans, then a read-only audit, then bugs, then combat systems, then graphics, then streamlining last. The reasoning for that order is in "Sequence" below.

## Where things stand

| Item | State |
|---|---|
| Repository | `jjnell95/naval-fleet-command`, Godot 4.7.2, GDScript, `gl_compatibility` renderer |
| Pull request #59 | Branch `claude/wonderful-pasteur-sdb5rv`. CI green, no conflicts with `main`, ready for the owner to merge. Start from `main` once it is merged; if it is not merged yet, branch from #59's head, not from `main`. |
| Tests at #59's head | 1,769 headless tests, 0 failed. Every graphical step in `.github/workflows/tests.yml` passes. |
| Content | 11 missions (7 operations, 4 training), 144 platforms, 148 weapons, 173 sensors |
| Browser build | `docs/play/index.pck` matches #59's head exactly. Any later change to scripts, data or assets makes it stale. |

Read `DEVELOPING.md` before touching anything. It is accurate and its "Conventions that bite" section will save you several failed attempts. Then read the top entry of `CHANGELOG.md`, which records exactly what #59 removed and what it left.

## Rules that are not negotiable

These come from the project and from the owner. Breaking any of them has cost time before.

- **Original work only.** The game is in the tradition of a 1999 commercial title. Bring it closer in mechanics. Do not copy that game's name, scenarios, campaign, art, interface look or text. `assets/README.md` states the asset rule.
- **Simulation and presentation stay separate.** The simulation ticks at 0.25 s and never reads a UI object. The interface changes simulation state only by issuing an `Order` through `UnitManager.issue_order()`. The interface shows the player only tracks, never ground truth.
- **Every new simulation field is saved or listed as transient** in `SimSnapshot`. `tests/test_save.gd` fails otherwise, and `tools/verify_save_continuation.py` checks a save continues identically in a new process.
- **Order types are stored by number.** Queued submarine orders save `Order.type` as an integer. Append new members to `Order.Type`; never insert or remove one. `RETIRED_45` is a deliberate placeholder for that reason.
- **Scenario data is generated.** Change the Python builders in `tools/scenarios/`, run `rebuild_all.py`, commit the result, and `rebuild_all.py --check` must pass. Never hand-edit a generated file.
- **Never skip, disable or weaken a test to get green.** A test that borrowed removed content as a fixture is kept and repointed.
- **All randomness comes from the seeded generators.** `tools/verify_northern_passage.py` replays a seed and compares outcomes; an unseeded call breaks it.
- **The browser build ships with the change.** Rebuild it with `tools/web/build_web.sh` as the last step of anything that touches scripts, data or assets, then boot it with `tools/web/browser_check.cjs`. The build script needs no export templates.
- **Shaders must run on WebGL 2.** No Forward+ features, shader globals are declared in `project.godot`, and no `instance uniform` in the 3D view's shaders.

## Decisions to get from the owner first

Ask these once, together, before starting. Each changes what you build.

1. **Should force state carry between campaign missions?** `data/campaigns.json` says nothing carries. The games this one follows kept losses and serious damage across a campaign's areas. This is the largest single design choice in the realism work.
2. **How should aircraft losses weigh in the score?** Restoring one-hit aircraft kills roughly doubled the player's aircraft losses in two operations and the effectiveness score moved by two points at most. Either the score should notice, or the owner is content that it does not.
3. **What replaces the Harbor Relief starter?** It is the Fleet Builder's headline button and has no opponent. The intended replacement is a small combat starter of the same shape.
4. **Is multiplayer in scope?** The original had it. This game is single-player and nothing here assumes otherwise.

## Sequence

Six workstreams, each its own pull request or a short series. Keep pull requests small; the fluff cut was 270 files and its review still found four real problems.

### 1. Finish the Battle Plans cleanup

This is the tail of the fluff cut and unblocks three other removals. It is first because it is well understood and small.

- **Generated battles never fight.** A Fleet action generated by `scripts/simulation/battle_plans.gd` and run with the computer on both sides for an hour of simulated time fired no rounds, and every track stayed unknown. The likely cause, traced but not proven: generated documents carry no `recognition_affiliations`, and `TrackManager` assigns a track's allegiance only from that brief, from a visual sighting or from the commander's designation. Shipped scenarios get the brief from `tools/scenarios/recognition_brief.py` at build time; nothing does it at run time. Confirm the cause first by injecting a brief into one generated plan by hand, then fix it at the source so every generated or authored document carries one.
- **Two goals are won without a shot.** `Goal.CONTROL` ("Sea control") and `Goal.PASSAGE` ("Breakthrough") shrink the opening separation to 24 nm and are won in about 25 minutes by driving one ship into a circle. Remove Sea control. Rebuild Breakthrough as a real opposed transit: standard separation, the exit beyond the enemy, a named ship must reach it.
- **Then remove what only they used:** the contested-hold fields on `MissionObjective` (`opposed_by`, `advantage`, `contested`) and their branches in the mission manager, director, editor, chart and Sailing Orders; the "Fleet exercise" fleet group; the stale wording "Fleet exercise N" as the default mission name and "open-water exercise" in the coastline tooltip.
- **Replace the Harbor Relief starter** per the owner's answer. About fifteen tests use it as a fixture for reach-area and aircraft-recovery tasks, so the replacement must include one of each.

Done when a generated Fleet action with the computer on both sides classifies its contacts and exchanges fire, no generated goal can be won before the fleets meet, and the suite and data check pass.

### 2. Audit before building

Nothing below should be built from assumptions. Spend one pass reading the model and writing down, with file and line, what exists. The README's "What is modelled" section is the starting inventory and it is extensive; it also names what is simplified or absent: datalink latency and topology, illumination detail, mechanical launcher conflicts, logistics and replenishment, and mine warfare.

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

- **Two operations may be too hard or their scripted plans too weak.** With `tools/opening_plans.py` on seeds 2 and 13, both Iceland-Faroe Barrier plans and both Hormuz plans fail the tool's own viability test. This is true on `main`, so the cut did not cause it.
- **North Cape can go quiet.** After the air fight ends, no ship fired at a ship for the remaining 2.7 hours of the watch in one traced trial, and two more trials looked the same.
- **Battles between two computer commanders often do not resolve.** In `tools/smoke_scenarios.py` most operations are still open after 6,000 simulated seconds.
- **An unknown weapon in a custom mission is dropped silently.** Platforms are now checked before a mission starts; weapon fits are not.
- **Restart does nothing** after loading a save whose mission file no longer exists.
- **A resource leak at exit** in the Readout graphical suite ("2 resources still in use at exit").
- **Tests write to the real mission library.** `ScenarioIndex` has no storage override except a command-line flag, so some tests create and delete files in `user://scenarios`.

Areas nobody has read line by line: the weapon and defence managers, the sensor and track managers, the opposing commander and aviation, and the interface's order routing and save round-trip.

### 4. Add combat systems

Build from the workstream 2 table, largest player-visible gain first. Each system needs spec fields, manager changes, an order and a menu entry, save support, a test, and a decision on whether the opposing commander uses it. A system the enemy cannot use is half a system.

Two catalogue gaps are already known: the San Antonio has no 30 mm guns or SPQ-9B, and the HC-130J has no surface-search radar, because the catalogue has no specs for them.

After any change that could move balance, rerun `tools/opening_plans.py` and compare with the baseline below.

### 5. Improve graphics

Start by taking screenshots, because the 3D view changed after the only assessment anyone made. Pull request #58 reworked the ocean, sky, hull and wake shaders and added underwater views and aircraft animation. Before that work the dusk view showed near-black hulls with no fill light, blotchy foam across the whole sea, stray white sprites at the horizon, a hard-edged wake strip and flat cloud decals. Some of that is probably fixed. Find out which.

Use the dev harness under Xvfb at 1600x900 and look at every picture you take; `DEVELOPING.md` lists the flags. Cover noon, dusk and night, several camera modes, a launch, a hit and a sinking. Judge composition, lighting and legibility, not frame rate, since the test machines render in software.

### 6. Streamline last

Refactoring before the feature work would be redone. Candidates to verify, none confirmed as safe:

- `scripts/core/main.gd` and `scripts/ui/tactical_map.gd` are each over 4,000 lines.
- 45 of the 133 test files are named `test_fix_*`, which suggests duplication.
- `tools/blender/` is described as the earlier art pipeline.
- `SensorManager.reference_path` keeps a second sensor cycle for measurement only.
- Four smoke suites live in `scripts/core/` and are excluded from the shipped pack by name.

GDScript calls methods and signals by string, so grep for the bare name before calling anything unreferenced.

## How to verify

```sh
godot --headless --path . --import --quit
godot --headless --path . --script tests/run_tests.gd
godot --headless --path . --script tests/run_tests.gd -- --only=test_attack.gd,test_cds.gd
python3 tools/scenarios/rebuild_all.py --check
python3 tools/test_runner_self_check.py "$GODOT"
python3 tools/verify_northern_passage.py "$GODOT"
python3 tools/verify_save_continuation.py "$GODOT" work/save-continuation --quick
python3 tools/smoke_scenarios.py "$GODOT" work/sweep
python3 tools/opening_plans.py "$GODOT" --seeds=2,13 --jobs=3
```

The full suite takes about 20 minutes in one process. The graphical suites need a display; wrap each in `xvfb-run -a -s "-screen 0 1280x720x24"` and run them exactly as `tests.yml` does. A headless run that prints nothing is usually a parse error, and the import step shows it.

## Balance baseline

From `tools/opening_plans.py` on #59 at commit `8a5be1c`, seeds 2 and 13, two plans per operation. The later commits on #59 do not touch the operations. Use it to tell whether a change moved an operation.

| Operation | Results across the four trials | Effectiveness |
|---|---|---|
| Northern Convoy | 4 wins | 69% to 84% |
| Iceland-Faroe Barrier | 1 win, 3 defeats | 4% to 100% |
| Carrier Watch | 4 wins | 81% to 85% |
| North Cape | 4 wins | 58% to 77% |
| Taiwan Strait | 4 wins | 68% to 72% |
| Hormuz | 2 wins, 2 defeats | 3% to 77% |
| Tartus | 4 wins | 73% to 76% |

The simulation is deterministic for a seed, so any difference from this table is caused by your change. Two seeds cannot tell you a win rate; they can tell you something moved.

## What went wrong last time

Three things cost the previous session most of its time. Plan around them.

- **`main` moved underneath the work.** Two pull requests merged mid-session, one of them adding the kind of content being cut. Fetch `main` before each workstream and again before opening a pull request.
- **Fixture coupling hid the real cost of removals.** Removed missions had become the default fixtures for about twenty unrelated tests. Before deleting anything, grep the tests for it.
- **Reviews found what tests did not.** A full green suite still let through a mission that started with units missing and a test that had quietly stopped covering the code it was written for. Have every change read by someone who did not write it.
