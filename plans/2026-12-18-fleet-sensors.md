# Fleet sensors, frame spikes and submarine play, 18 December 2026

This comparison starts at [the merge of #188](https://github.com/jjnell95/naval-fleet-command/commit/4bfdc0ef3b5b6b31c141d5f724064aeb7ef87e4e). The [tested game pack](https://github.com/jjnell95/naval-fleet-command/commit/a5572ba3efb554b6487b5f7aa49551757ebca669) keeps the model and portrait downloads unchanged.

## Simulation step times

The 99th percentile fell **35% in the opening** and **33% in the later interval** of the 1,000-ship battle. Each column shows the old and new values. Times are in milliseconds.

| Battle | Mean | p95 | p99 | Longest step | Simulation throughput |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fleet, 0–2 min | 30.04 → 25.69 | 60.16 → 48.83 | 86.76 → 56.26 | 146.32 → 79.85 | 8.32 → 9.73 |
| Fleet, 6–8 min | 99.50 → 74.78 | 144.66 → 102.44 | 189.19 → 126.52 | 243.84 → 175.93 | 2.51 → 3.34 |
| Taiwan Strait, 40–50 min | 9.25 → 8.91 | 16.88 → 16.02 | 26.91 → 25.35 | 107.85 → 105.42 | 27.01 → 28.06 |

Each row compares the medians of four runs per build. For the longest step, the table gives the median of the four maxima. A 0.25-second step takes the same amount of simulation time on both builds. Throughput is 250 ms divided by the mean step time. A value of 3.5 means the engine can advance 3.5 seconds per wall second before frame and drawing work. The game’s speed settings and time budget are unchanged.

## Where the time went

The paths below give mean milliseconds per step for the 1,000-ship fleet. Sonar and electronic support measures (ESM) are parts of the sensor total.

| Work | Opening | Minutes 6–8 |
| --- | ---: | ---: |
| All sensors | 11.39 → 9.59 | 70.34 → 52.85 |
| Sonar | 3.29 → 1.72 | 13.27 → 2.49 |
| ESM | 1.87 → 1.77 | 42.30 → 35.31 |
| AI decisions | 5.15 → 3.97 | 11.26 → 6.04 |
| Unit updates | 12.03 → 10.80 | 16.28 → 14.28 |

One overdue depth sample used to put every opposing target back on a listener’s list. The ordered search now adds only the units needed to refresh samples or make a report. The first unmasked noisy target can still cause a listener to sample the bottom, even when it is beyond detection range.

The ESM pass still dominates the later battle. The track manager reuses scratch geometry and avoids constructing solutions that lose to a better report. The AI can discard whole blocks of distant reports when finding the nearest contact. Reports stay in their original order for ties, and a changed picture invalidates the search. Formations reuse heading vectors but read each guide’s live speed and position.

Large battles still hitch. A single late step can take more than the entire 33 ms budget for a 30 FPS frame. The faster opening and the frame rate on a busy chart are different measurements.

## Reproduction

Follow the [benchmark commands](../DEVELOPING.md#measure-taiwan-strait-in-chromium). The runs used Godot 4.7.2 on Linux with the same logical CPU for both builds. Each pair alternated which build ran first. Seed 31 controlled the simulation. The generated fleet used layout seed 83, 1,000 hulls and 2,770 units including aircraft. Both builds read identical six-minute fleet and forty-minute Taiwan Strait saves. Each fleet interval covered 480 steps, and Taiwan Strait covered 2,400. The timing runs disabled fingerprints and per-step printing.

Separate runs matched all 67 reference fingerprints across the fleet opening, Taiwan Strait and seven more missions. Seven additional checks from the six-minute fleet save also matched. The performance changes alone matched an uninterrupted eight-minute fleet run at all nine one-minute checkpoints. These checks cover the benchmark routes. The gameplay fixes intentionally change cases such as a stowed receiver claiming a fix and a torpedo reaching its drop point without finding the target.

## Underwater observer

[Virginia descending](../docs/2026-12-18-submarine-dive.png) shows the shallow light and wash. [USS North Dakota in Chromium](../docs/2026-12-18-north-dakota.png) shows the deeper water in North Cape. The camera framing check covered 22 boats at 11,880 combinations of depth, orientation, aspect ratio and zoom. A paused, fixed-camera test compared a stopped boat with the same boat making 15 knots. The wake changed 1,184 pixels aft and none forward in the sampled regions. The WebGL check surfaced and returned to an identical underwater view.
