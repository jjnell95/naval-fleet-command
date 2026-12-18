# Taiwan Strait and large fleets, 18 December 2026

These tests compare [the updated browser build](https://github.com/jjnell95/naval-fleet-command/commit/e581cbf9f42fa9ef0c41427a45a62036adf3bea7) with [the merge of #187](https://github.com/jjnell95/naval-fleet-command/commit/bc5c6df4c5e89fdb450ed40d0eb52134f3fb97df). [Run the same measurements](../DEVELOPING.md#measure-taiwan-strait-in-chromium).

## What the player sees

On this machine, drawing the game took most of the time. With SwiftShader in Chromium, the new build ran **76% faster at 10×** and **130% faster at 60×** by the mission clock. It still ran below real time. With Mesa’s software renderer, both settings delivered about twice real time. With drawing enabled, the browser usually completed one quarter-second step per frame. At that pace, 60× can run slower than 10× when the frame rate dips.

The chart now reuses the shaded water and coastline while the view stays still. The grid, text and moving symbols still update independently. At 60× on SwiftShader, the median draw count on the last measured frame fell from 904 to 599 calls and the 95th percentile frame time fell from 1,085 to 823 ms. Without drawing, the same browser advanced 8.46 seconds per wall second at 60×. The table covers 48 browser samples and 32 native samples of Taiwan Strait.

| Runtime | Selected | #187 FPS | New FPS | #187 actual | New actual |
| --- | ---: | ---: | ---: | ---: | ---: |
| Chromium, SwiftShader | 10× | 1.10 | 1.90 | 0.265× | 0.466× |
| Chromium, SwiftShader | 60× | 1.10 | 2.55 | 0.272× | 0.627× |
| Chromium, Mesa llvmpipe | 10× | 3.85 | 8.50 | 0.953× | 2.106× |
| Chromium, Mesa llvmpipe | 60× | 4.20 | 7.55 | 1.044× | 1.872× |
| Chromium, drawing disabled | 10× | 31.60 | 31.60 | 7.771× | 7.860× |
| Chromium, drawing disabled | 60× | 29.20 | 29.85 | 7.519× | 8.463× |
| Godot headless | 10× | 58.05 | 58.65 | 9.884× | 9.912× |
| Godot headless | 60× | 28.25 | 27.85 | 19.310× | 20.867× |
| Godot window, drawing disabled | 10× | 56.45 | 55.85 | 9.846× | 9.787× |
| Godot window, drawing disabled | 60× | 34.40 | 34.05 | 14.478× | 15.836× |

At 60× in native headless mode, the update gained 8% in actual speed and lost 0.40 FPS. In the same-size native window it gained 9% in actual speed at 60×, with 0.35 fewer frames per second. At 10× the updated build came within 1% of the requested speed in headless mode and within 3% in the window.

Each performance column reports the median of four samples per build and speed. The builds ran one at a time, with the starting build alternating between trials. FPS counts game frames divided by elapsed wall time. The multiplier is the change in simulation time divided by the same wall time. For instance, 5× means that one minute of play advances five minutes on the mission clock. Automatic returns to 1× are undone on the next frame during this test.

Each sample started a fresh instance from the same Taiwan Strait save, 40 minutes into the mission, with 106 units and both sides under AI control. The game used seed 31, Normal rules and automatic observer quality. The harness waited one second of engine time to warm up and measured at least 25 wall seconds. Time spent fetching the game and loading the save is excluded. The browser ran the exported packs served on loopback, with the save and benchmark switches supplied in memory.

### Test conditions

- Debian 13, Intel Xeon Platinum 8573C, a four-CPU quota, Godot 4.7.2 and windowed Chromium 151.0.7922.173 on Xvfb. Both builds ran on logical CPUs 0–3 for the frame tests. The host had no hardware GPU. Both WebGL paths used the CPU. The tests selected SwiftShader with `--renderer=swiftshader` and desktop OpenGL with Mesa llvmpipe using `--renderer=gl`. The browser runs without drawing used SwiftShader and `--no-draw`. Performance on a device with a GPU is still unmeasured.
- The browser viewport and the native window were 1600 × 900. Godot’s headless display reported 1600 × 1600 even with the same requested size. The two native tests ran with drawing disabled and a 60 FPS cap. The Chromium test with drawing disabled isolates the browser’s game loop.
- [PR #187](https://github.com/jjnell95/naval-fleet-command/pull/187) recorded 33 FPS and 9.2× at 60× with drawing disabled. That single sample used a different environment. The table uses a fresh run of the merged code on this host for each comparison.
- Requests to GitHub Pages returned HTTP 403 on this host. The local server used the repository’s packs. SHA-256 prefixes were `cebd472b053f1f05` for the merged game, `8432f086d5c1ec81` for the updated game and `672c076c33d57379` for the shared save.

## Simulation cost

Mean step time fell by 7% in late Taiwan Strait, 16% in the fleet opening and 15% in the later fleet battle. Taiwan Strait and the later fleet interval also improved at the 95th and 99th percentiles. The fleet opening had a slower 99th percentile. Its fifth-longest step out of 480 sets that value in each run.

| Battle interval | Build | Mean | p95 | p99 | Throughput |
| --- | --- | ---: | ---: | ---: | ---: |
| Taiwan Strait, 40–50 min | #187 | 11.11 ms | 20.37 ms | 38.68 ms | 22.49× |
| Taiwan Strait, 40–50 min | Updated | 10.32 ms | 18.84 ms | 34.85 ms | 24.21× |
| 1,000 hulls, 0–2 min | #187 | 42.78 ms | 76.46 ms | 103.27 ms | 5.84× |
| 1,000 hulls, 0–2 min | Updated | 36.13 ms | 74.63 ms | 114.57 ms | 6.92× |
| 1,000 hulls, 6–8 min | #187 | 147.77 ms | 222.51 ms | 286.82 ms | 1.69× |
| 1,000 hulls, 6–8 min | Updated | 126.19 ms | 190.68 ms | 252.36 ms | 1.98× |

The step benchmark ran on the same logical CPU in every trial. Each time is the median of the per-run values. The test used eight pairs for Taiwan Strait and four for each fleet interval. Taiwan Strait had twice as many trials because the preliminary runs varied by more than the difference between the two builds. Each 0.25-second step advances the battle without a frame budget. The 95th and 99th percentiles show how long the slower steps took. Throughput is 250 ms divided by the reported mean step time, before frame processing and rendering. The time ladder, step interval, frame budget and automatic pauses are unchanged.

For a separate check on host load, both Taiwan Strait builds shared one logical CPU at a time. The test read user and system CPU time from Linux `/proc/<pid>/stat` between the benchmark’s start and timing summary. The updated build used 5.5%, 6.6%, 5.3% and 4.0% less CPU in the four pairs, one per core. The median saving was 5.4%. These diagnostic runs are excluded from the wall times above.

The slowest steps in the fleet opening varied substantially. Four extra pairs that logged every step gave a median p99 of 96.92 ms on #187 and 87.61 ms on the update, reversing the result in the main sample. Of the five longest steps in each updated run, AI took the largest share in 12, sensors in seven and unit updates in one. The single longest step in that trace took 248 ms. Recurring slow steps around 108–118 seconds coincided with both AI and sensor work. There is no consistent improvement in the opening’s 99th percentile yet. The table uses only the original samples without per-step logging.

### The 1,000-ship game loop

The native headless game also ran from the start of the fleet battle in two alternating pairs of 25-second samples per setting, with drawing disabled. The faster build covered more battle time in each sample. Use the fixed intervals above for the cost of the same events.

| Selected | #187 FPS | New FPS | #187 actual | New actual |
| ---: | ---: | ---: | ---: | ---: |
| 10× | 13.20 | 14.75 | 3.29× | 3.68× |
| 60× | 12.95 | 14.85 | 3.23× | 3.71× |

Across the four updated runs the median time spent simulating a frame was 31.39 ms, down from 39.02 ms. Preparing the chart still took 23.80 ms per frame, including 13.18 ms on units and 9.52 ms on labels. Even with no pixels drawn, the game loop has to lay out the plot.

### Where the time went

In the fleet opening, the unit update fell from 18.74 to 14.46 ms per step, air defence from 1.12 to 0.47 ms and sensors from 15.21 to 13.64 ms. Six minutes in, sensor work remained the largest cost at 89.22 ms of a 126.19 ms step. Listening for radar emissions accounted for about 54 ms of that time. Each is the median of the runs for that component.

The generated fleet opens with 1,000 hulls and 1,770 aircraft. From 20 to 120 seconds, each 20-second sample had 1,163 active units and 1,607 parked aircraft. A parked airframe stays on the manifest, follows the deck’s position and heading, and can launch as soon as the deck permits. Movement, sensors, AI and defence use an ordered list of active units. Sensor scheduling uses original unit indices so removing a parked plane from a scan cannot change the order of the random draws. A change in stowage, reassignment while stowed, reinforcement, loss or restore invalidates the list. An unfinished timer keeps the airframe on the list until it expires.

To measure the roster change alone, a separate copy kept every aircraft on the active list by disabling the parked branch in [TickRoster](../scripts/simulation/unit_manager.gd). Everything else was identical to the updated build. In four alternating pairs over the first two minutes, the median of the mean step times fell from 39.44 to 32.78 ms (16.9% less time) with idle planes excluded. The states matched at 0, 60 and 120 seconds.

The electronic support measures (ESM) receiver reuses a report only within one observer’s pass, from the same antenna and origin, and only while no other code holds that report. Each reading still gets its own target, bearing, plotted position and quality. A climb or descent forces a fresh range calculation. Two [sensor tests](../tests/test_sensor_cycle.gd) failed independently when each safeguard was removed and passed with both in place.

## Review of the AI and air defence

The review followed each cached result from the point where it was computed to the next order that could change it. Fourteen regression tests reproduced the failures below and then passed after the fixes. The timer test for parked aircraft caught a separate problem.

| Failure found | Change | Regression coverage |
| --- | --- | --- |
| A later captain could read a superseded designation, miss a new threat or count cancelled shots. | Refresh the shared picture, incoming reports and commitments on their own revisions. Read isolated units’ local pictures separately. | [AI](../tests/test_ai.gd) |
| The first firing report could precede the rest of its reservations. A cancellation issued by a listener could refund a round twice. | Finish reserving a salvo before the first notification. Check that each queued order still exists before processing it. | [Reservations](../tests/test_qc_fixes.gd) |
| A cancelled or defeated round could tie up a guidance channel. | Rebuild the active reservations before notifying listeners. Preserve channels still needed by another round. | [Channels](../tests/test_qc_fixes.gd) |
| A spent inner layer could suppress the remaining weapon. A lost aircraft could block a shot and a landed one could retain an incoming threat. | Check usable ammunition and whether each aircraft is still in play. | [Defence](../tests/test_fix_weapon_2.gd) |
| An order just after load could be missed. Old manual permission could survive a hold, be extended by a report off the link or hide a prompt after its escort was lost. | Listen when the managers are wired, withdraw grants on the order and check the live observer before extending a grant or suppressing a prompt. | [Orders and clearances](../tests/test_fix_weapon_2.gd) |

## Verification

- The regular game and a separate comparison copy each matched the same 67 reference checkpoints across nine scenarios. The comparison copy read the AI picture and commitments directly, recalculated defensive ranges, weapon layers and channels, kept parked aircraft on the full list, rebuilt antenna data on every look and allocated a fresh report per intercept. A fresh Taiwan Strait opening also matched all 11 late checkpoints. The extended 1,000-hull run matched nine checkpoints from 0 through 480 seconds. The new build also opened a save from the merged version at 360 seconds and reproduced uninterrupted play at 360, 420 and 480 seconds.
- All 12 campaign operations reached a result on seeds 2 and 13 without a grounding. Together the 24 runs covered 69.3 simulated hours. All seven save continuations matched the uninterrupted state byte for byte. Northern Passage passed seven policy runs and its replay.
- Compared both scripted openings on seeds 2 and 13 in Taiwan Strait, Carrier Watch and North Cape against the merge of #187. The 12 pairs had identical game results, times, losses, mission events and scores. Taiwan Strait scored 69 and 66 on seed 2, then 71 and 68 on seed 13. The comparison excludes wall time.
- All 2,336 regression tests passed in 21 min 31 s on the files from `e581cbf`, within the workflow’s 40-minute limit. The runner rejected deliberate immediate and deferred errors and missing suites. The scenario rebuild matched the data on disk and all nine pack tests passed.
- All 27 windowed checks from the GitHub workflow passed locally. The recognition viewer hit the six-minute timeout while other checks ran. On its own it passed all 825 checks in 205 seconds with the same timeout.
- The rebuilt packs matched the fresh Godot export for all 4,591 checked resources. The engine, models and portrait packs retain their previous URLs. Only the game pack and loader changed. With caching enabled, Chromium requested each pack once across two visits.
- Chromium saved a game, reloaded the page, reopened the game with its bridge view and deleted the save. The browser also recovered the exact saved coastline and pause timer, a 1,000-hull custom fleet and a seven-aircraft wing. All nine functional checks passed in headless Chromium, including patrol status, the flight queues, restored camera controls and moonlight. They captured 75 screenshots.
- The rendering changes were also checked in screenshots of seven scenarios. Paused Taiwan Strait at 100% and 125% scale differed from the original by at most one level per 8-bit colour channel. Reduced 3D mode uses a simpler terrain mesh and can halve the scene resolution in the wide lower pane. Text and plot symbols remain at display resolution.

These comparisons cover specific seeds and orders. The regression tests exercise edge cases where the corrected behaviour intentionally differs.

<details>
<summary>Measurements by trial</summary>

| Runtime | Selected | Build | FPS by trial | Actual rate by trial | p95 frame time in ms by trial |
| --- | ---: | --- | --- | --- | --- |
| Chromium, SwiftShader | 10× | #187 | 1.2 / 1.0 / 1.1 / 1.1 | 0.293 / 0.250 / 0.271 / 0.258 | 965.9 / 1242.0 / 1097.4 / 1275.0 |
| Chromium, SwiftShader | 10× | Updated | 2.3 / 1.6 / 1.4 / 2.2 | 0.559 / 0.396 / 0.347 / 0.535 | 1003.0 / 1200.0 / 1466.5 / 977.6 |
| Chromium, SwiftShader | 60× | #187 | 1.1 / 1.1 / 1.1 / 1.1 | 0.269 / 0.271 / 0.277 / 0.273 | 1305.4 / 1052.7 / 1116.8 / 1046.6 |
| Chromium, SwiftShader | 60× | Updated | 2.5 / 2.6 / 1.8 / 2.8 | 0.617 / 0.636 / 0.448 / 0.695 | 834.0 / 812.0 / 1019.0 / 731.7 |
| Chromium, Mesa llvmpipe | 10× | #187 | 4.1 / 3.7 / 3.0 / 4.0 | 1.017 / 0.912 / 0.728 / 0.994 | 340.0 / 430.5 / 440.6 / 401.2 |
| Chromium, Mesa llvmpipe | 10× | Updated | 8.4 / 8.6 / 7.0 / 9.2 | 2.083 / 2.129 / 1.737 / 2.279 | 165.8 / 168.3 / 240.4 / 147.8 |
| Chromium, Mesa llvmpipe | 60× | #187 | 3.9 / 4.5 / 3.1 / 5.1 | 0.977 / 1.110 / 0.768 / 1.259 | 362.4 / 291.6 / 430.4 / 241.5 |
| Chromium, Mesa llvmpipe | 60× | Updated | 7.8 / 7.8 / 7.3 / 6.8 | 1.937 / 1.935 / 1.809 / 1.697 | 190.6 / 181.5 / 198.4 / 222.8 |
| Chromium, drawing disabled | 10× | #187 | 33.5 / 28.6 / 29.7 / 36.7 | 8.125 / 7.152 / 7.416 / 8.674 | 45.0 / 50.0 / 49.0 / 38.4 |
| Chromium, drawing disabled | 10× | Updated | 36.1 / 30.7 / 19.7 / 32.5 | 8.605 / 7.671 / 4.877 / 8.048 | 39.4 / 47.1 / 131.5 / 46.9 |
| Chromium, drawing disabled | 60× | #187 | 32.1 / 29.0 / 29.4 / 28.0 | 8.263 / 7.372 / 7.665 / 7.155 | 44.1 / 51.0 / 52.2 / 60.5 |
| Chromium, drawing disabled | 60× | Updated | 29.2 / 30.5 / 25.1 / 33.1 | 8.416 / 8.509 / 6.263 / 9.140 | 54.8 / 59.8 / 68.2 / 41.2 |
| Godot headless | 10× | #187 | 58.0 / 59.0 / 58.1 / 55.7 | 9.890 / 9.900 / 9.877 / 9.816 | 26.0 / 23.7 / 26.1 / 28.8 |
| Godot headless | 10× | Updated | 58.5 / 58.2 / 58.8 / 59.4 | 9.890 / 9.934 / 9.900 / 9.924 | 24.8 / 25.8 / 25.0 / 22.7 |
| Godot headless | 60× | #187 | 28.3 / 28.1 / 28.2 / 28.4 | 20.103 / 19.010 / 18.656 / 19.609 | 44.3 / 45.5 / 46.9 / 45.8 |
| Godot headless | 60× | Updated | 28.2 / 27.7 / 28.0 / 27.7 | 19.677 / 20.525 / 21.957 / 21.208 | 47.4 / 46.9 / 45.2 / 46.0 |
| Godot window, drawing disabled | 10× | #187 | 56.4 / 53.8 / 56.5 / 56.6 | 9.872 / 9.612 / 9.819 / 9.888 | 28.0 / 31.1 / 27.6 / 27.5 |
| Godot window, drawing disabled | 10× | Updated | 54.9 / 56.8 / 57.7 / 54.1 | 9.724 / 9.838 / 9.902 / 9.736 | 28.6 / 28.2 / 26.8 / 29.5 |
| Godot window, drawing disabled | 60× | #187 | 35.1 / 33.0 / 33.7 / 35.2 | 14.729 / 14.148 / 15.973 / 14.226 | 38.8 / 41.2 / 39.0 / 39.0 |
| Godot window, drawing disabled | 60× | Updated | 34.1 / 34.0 / 33.2 / 34.1 | 15.263 / 16.409 / 16.547 / 14.923 | 40.4 / 40.1 / 40.9 / 41.0 |

| Battle interval | Build | Mean step time by trial in ms | p99 step time by trial in ms |
| --- | --- | --- | --- |
| Taiwan Strait, 40–50 min | #187 | 10.487 / 10.372 / 11.606 / 11.123 / 11.105 / 11.502 / 10.711 / 11.600 | 40.181 / 29.689 / 43.344 / 31.529 / 31.721 / 50.674 / 37.174 / 55.529 |
| Taiwan Strait, 40–50 min | Updated | 10.358 / 9.816 / 10.044 / 10.593 / 10.163 / 10.291 / 11.527 / 10.563 | 55.962 / 29.313 / 34.670 / 38.863 / 29.151 / 35.030 / 44.694 / 34.024 |
| 1,000 hulls, 0–2 min | #187 | 42.909 / 42.889 / 42.045 / 42.675 | 105.745 / 100.055 / 104.504 / 102.044 |
| 1,000 hulls, 0–2 min | Updated | 36.778 / 35.487 / 42.549 / 34.625 | 115.554 / 113.590 / 133.105 / 91.716 |
| 1,000 hulls, 6–8 min | #187 | 144.744 / 168.089 / 143.503 / 150.803 | 244.765 / 339.964 / 251.026 / 322.619 |
| 1,000 hulls, 6–8 min | Updated | 155.560 / 141.894 / 109.876 / 110.487 | 297.481 / 276.303 / 212.312 / 228.416 |
| 1,000 hulls, roster comparison | Full list | 40.218 / 37.545 / 40.040 / 38.847 | 100.194 / 91.336 / 104.868 / 103.888 |
| 1,000 hulls, roster comparison | Active list | 33.109 / 34.087 / 32.354 / 32.447 | 93.941 / 93.363 / 89.695 / 84.082 |

</details>
