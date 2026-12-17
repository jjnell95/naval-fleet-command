# Engineering review of Naval Fleet Command

17 December 2026 · Godot 4.7.2 · Linux desktop and Chromium

The review follows a player from the desk into a large engagement, through a save, back to the chart and into the debrief. It also covers the checks used to decide whether a release is ready. See [DEVELOPING.md](../DEVELOPING.md) for prerequisites, the full interface suite and web packaging.

## Findings

| What could go wrong | Change | Evidence to keep |
| --- | --- | --- |
| The web loader's art flag made the running game look like a test. A real player could lose an option and have no recovery save. | Identify the normal browser launcher explicitly. Keep the test and headless profiles separate. | Start with a fresh browser profile, change crew voice, quicksave, quickload and reload the page. Check the stored option and both save types. |
| Updating options rewrote the settings file once per field. A broken time ladder could stop the clock. | Apply one staged update. Keep unrelated settings and leave an unreadable file alone. Use the same finite, increasing speed check for saved settings and the simulation. | Preserve display, campaign and sound choices. Include an interrupted write and invalid values. |
| A failed autosave could still give way to a restart, another operation, the editor or a load. | Await the write result on departure. Keep the current command and focus **Stay here**. Report periodic failures in the radio log. | Force publication to fail in an isolated profile, cancel from both a running and paused watch, then test an explicit discard. |
| Rotation could remove a renamed backup or manual save. Repeated manual names and oversized writes could replace usable files. | Rotate only numbered, verified automatic entries. Reserve free names across both generations. Check the same size limit on write and read. | Copy a manual save under an automatic name, move the clock back, interrupt a replacement and attempt a payload over 256 MiB. |
| A large directory froze the dialog. A delete question could refer to a file another session had replaced. | Check compressed data in 128 KiB blocks, display progress and allow Escape. Compare the stored digest on confirmation and surface storage errors. | Cancel a scan, reopen it, press Enter, replace a slot with another payload under the same label, then try deletion with a read-only folder. |
| A boat with a private report caused a full fleet scan for each request for the contact list. | Start from the local pictures and respect roster order. Recheck communications on every read and retain the full scan when positions cannot be verified. | Swap the reporting order, silence a boat, remove it, change a shared estimate into a fix and compare the track objects in order. |
| The clock could display 1× > 1× while the simulation ran at half speed. A saved fractional step was rounded down throughout the controls. | Share one formatter across menus, labels and the running clock. Show tenths when rounding hides a shortfall. | Exercise a 1.5× saved step, a 0.5× achieved rate, Classic and Normal. Check both the chart and the observer. |
| Every transmitter had its strength calculated before any listener could use it. | Wait for the first eligible receiver in a sensor slice and reuse that result until the next slice. | Start one emitter outside the horizon, then bring it into view and switch the near one off. Compare report order, random streams and saved states. |
| An intact checksum could cover an incomplete track-number entry. The loader had already replaced the active battle when the screen failed to restore. | Check the screen and model before leaving the current engagement. Skip damaged optional chart aids individually. | Load an incomplete number pair at 15 seconds with a group selected. Verify the time, selection, paused state and recovery slots. Also load an older file without a presentation. |
| A broken timer could lock the next tick. Incorrect links in saved units, aircraft and queues could fail during restore. Extra fields could detach scene connections. | Validate elapsed time, cycle remainders, observation plans and typed links before replacing the engagement. Restore only fields the writer owns. | Compare the live roster and captured bytes after each refusal. Exercise active phases, old sensor cycles, immediate resaves, native metadata and manager wiring. |
| A quiet defence cycle sorted weapons and calculated ship velocities for a side that had no inbound report. | Check the reports before calculating velocities. Check for an actual threat before preparing magazines. | Count calls in a quiet cycle and a mixed watch. Check radar shutdown, expired clearances and engagements. |
| Many simultaneous fires or floods caused each damaged ship to search the full fleet for help. | Group surface ships by position for the rest of a busy tick. Check each candidate's current condition, side and exact distance. Stop at the existing two-ship bonus limit. | Include boundary distances, negative coordinates, a helper lost in the same tick and a crowded fleet. Compare random state, losses and event order. |
| An aircraft over its landing spot could show 250 kn while holding position. | Show the approach cycle at the deck or runway and hide the chart speed vector. Keep fuel use and flight calculations unchanged. | Check a moving approach, the last 0.08 nm, a closed deck, a finished cycle, a runway and a go-around. Compare fuel and time on the single and group readouts, hover, 3D view and Air Operations. |
| A scenario sweep could accept the wrong seed, an engine error or zero simulated seconds. | Check the engagement the engine actually ran and the precise tick when it ended. | Exercise the verifier with invalid runs and full logs. A short sample and a campaign result have different stopping rules. |
| A right-click hint could still offer a course when the pointer was over a selected ship. | Update the hint on the next frame when the action changes. Keep the regular refresh for changing flight and communications status. | Move between open water and a group after a timed update. Clear the selection and check the buttons. Repeat with 1,000 ships. |
| The passage test could exit with sound recordings in use. | Share the test runner's existing stop and audio mix checks before shutting down. | An immediate exit with four cues playing leaked resources in two of four trials. Four silent controls and 14 trials using the shared cleanup finished cleanly. Check the real replay logs too. |
| A misspelled test selection, an old file or Python optimization could produce a false success. | Require every selected suite to exist. Verify fresh nonempty output from every replay leg. Check for engine errors and compare results explicitly. | Run the self-check. It includes immediate and deferred failures, missing files, empty output and disagreement between complete runs. |

## Measurements

Run the two versions on the same host, alternate their order and check the outcome before interpreting the times. Software rendering, cold imports and concurrent jobs all affected this test machine. The individual timings below cover different work and cannot be added together.

| Work measured | Before | After | How it was checked |
| --- | ---: | ---: | --- |
| Simulation step with 1,000 hulls and 2,860 total units | 86.94 ms | 73.82 ms | Six runs per version on one CPU, median of the run medians for 112 opening steps. A separate run compared 15 snapshots through 475 simulated seconds. |
| Fleet validation with 1,000 hulls | 343.0 ms | 65.7 ms | Nine paired trials including reservations for later arrivals. |
| Save and reopen gameplay preferences | 5.93 ms | 0.80 ms | 396 alternating trials with matching choices. |
| Write and rotate one automatic save beside 65 manual files and five automatic files | 1,117 ms | 47 ms | Eight alternating pairs after warmup. Each file included 512 KiB of seeded data. |
| Open the 70-entry save dialog | 389 ms for the full synchronous list | 6.7 ms for the opening call | Nine trials after two warmups. The remaining checksum work took a median 52 calls. The 4 ms target per frame can be exceeded by a block, file operation or scheduling delay. |
| Request a contact picture with 2,860 friendly units, eight reporters and 140 contacts | 4.70 ms | 0.27 ms | Nine alternating samples after two warmups. All 140 track objects matched in order. At 90 reporters among 180 friendly units the two paths took 1.56 and 1.54 ms. |

The opening call measures how soon the dialog returns control. It excludes drawing and the remaining file checks. Reading a selected engagement still checks the entire file before decoding it. A digest identifies the file shown in the question and detects accidental damage. It does not authenticate the writer or lock the folder against concurrent access.

### Sensor timing and consistency

To isolate deferred transmitter calculations, a temporary instrumented build alternated the two implementations across fixed steps, balanced each sensor slice and reversed the order across runs. In the 1,000-ship exercise, 448 samples per version gave 14.31 and 12.80 ms for median sensor setup. The full step moved from 75.97 to 75.20 ms at the median and from 115.32 to 121.60 ms at the 95th percentile. In six separate pairs of processes the median of the run medians went the other way, from 103.76 to 116.71 ms. A whole-frame improvement remains unproven.

The same alternating comparison covered 960 steps per version in Taiwan Strait after 2,400 simulated seconds and 720 per version in the carrier operation. Across all three exercises, 20 checkpoints agreed with the separate runs on state digest, simulation time and track counts. The instrumented switch stays outside the game.

### Air defence

Across three exercises, all 20 state checks agreed. During the opening of the 1,000-ship exercise, the median cost of a defence cycle fell from 32.25 to 18.56 ms. The whole step changed little, from 122.64 to 121.68 ms. In Taiwan Strait, starting at 2,400 simulated seconds, the median defence cycle fell from 0.86 to 0.41 ms. In the small carrier exercise it stayed near 0.15 ms. These are local measurements of the simulation, with the order of the two builds reversed in the second pair.

### Damage control

In an alternating comparison on one CPU, 1,000 ships and 1,860 aircraft shared a fixed roster. With nine initial casualties, the median damage control tick fell from 30.48 to 14.31 ms. With 96 spread out it fell from 245.71 to 21.03 ms, and with 96 close together from 290.26 to 21.38 ms. A single casualty took 7.63 and 7.90 ms respectively. All four checkpoints matched for each of the eight cases, including a small fleet. The standalone benchmark covers the seven large layouts. It compares the final state after two warmups and twelve measured ticks.

### Campaign outcomes

At the settings change (#170), the 12 campaign operations ran on seeds 2 and 13 through 69.34 simulated hours in total. All 24 ended, with 21 AI victories and three defeats. Results and displayed finish times matched the earlier #159 sweep. A separate check of each log confirmed the seed, AI mode, elapsed time, expected landmass count and zero ships aground at the finish. These are outcome and end-state checks. They cannot establish that a ship never crossed land during a battle, or that a mission is well balanced for human play.

## Suggested release checks

1. **Prove the checkers work.** Run the runner self-check and the full suite. Keep the original timing thresholds. Record competing work and repeat a marginal timing failure on a quiet host.
2. **Keep a battle reproducible.** Compare a continuous run with a save and a reload in separate processes. Compare Northern Passage with the same seed twice. Run the campaign operations to a result on seeds 2 and 13. An AI defeat counts as a resolved battle. A short smoke run cannot establish that an operation ends.
3. **Exercise a real browser profile.** Test the packaged web build, including a return visit. Reopen a saved battle from the desk. Check its clock, selection, named view and paused state. Look for console errors and verify the files after a second reload.
4. **Measure the large fleet separately.** Use the same seed and camera. Record input and simulation timings separately and note whether the renderer is software or hardware. Compare the same battle states and keep the quarter-second step.

```sh
"$GODOT" --headless --path . --import --quit
python3 tools/test_runner_self_check.py "$GODOT"
"$GODOT" --headless --path . --script tests/run_tests.gd
python3 tools/verify_northern_passage.py "$GODOT" work/review-passage
python3 tools/verify_save_continuation.py "$GODOT" work/review-saves
python3 tools/smoke_scenarios.py "$GODOT" work/review-campaign --through-watch
"$GODOT" --headless --path . --script tools/measure_save_history.gd
"$GODOT" --audio-driver Dummy --path . --resolution 1280x720 \
  --script tools/fleet_command_playtest.gd -- --fleet-scale-only --timings --seed=31 \
  --scenario-storage=res://work/review-missions --output-dir=res://work/review-scale
python3 tools/scenarios/rebuild_all.py --check
python3 tools/web/test_split_pack.py
GODOT="$GODOT" python3 tools/web/split_pack.py --check-export
node tools/web/browser_check.cjs docs work/review-player --player-session
node tools/web/browser_check.cjs docs work/review-views --chart-drags --pause-timer
```

## What still needs attention

- The browser stores progress in a local profile. A completed write inside the game can precede the browser's durable update. Heavy contention in a software-rendered Chromium run delayed the IndexedDB change past a 60-second check. A clean run passed unchanged. Include a reload in web testing and measure storage delay on supported browsers.
- A 1,000-ship exercise can still exceed the time budget for a frame. Look at simulation cost, drawing and input separately. Preserve observation order, fixed steps and seeded outcomes when changing expensive loops.
- Keep UI changes close to the component that owns the state. Good candidates for the next cleanup are chart navigation and save presentation in the main scene. Test cancellation, keyboard focus and pause restoration at the boundaries before moving them.
