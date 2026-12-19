# Fleet step times and browser performance, 19 December 2026

This compares [#189](https://github.com/jjnell95/naval-fleet-command/pull/189) with [the updated game](https://github.com/jjnell95/naval-fleet-command/commit/35fb77caac7a4b81c92b2d4f4def31995288073b). The browser comparison also includes [#188](https://github.com/jjnell95/naval-fleet-command/pull/188), the build before the reported slowdown.

## Time per simulation step

Each row gives the medians of four runs per build, in milliseconds. The last column is the median of four individual maxima. All runs used the same quarter-second simulation step.

| Scenario | Mean | p95 | p99 | Longest step |
| --- | ---: | ---: | ---: | ---: |
| 1,000 ships, first two minutes | 29.86 → 30.08 | 56.51 → 55.23 | 70.66 → 70.06 | 115.37 → 98.73 |
| 1,000 ships, minutes 6–8 | 83.52 → 78.98 | 123.30 → 118.75 | 175.10 → 171.05 | 258.14 → 214.73 |
| Taiwan Strait, minutes 40–50 | 9.62 → 8.93 | 17.62 → 16.27 | 39.28 → 32.12 | 109.07 → 102.18 |

A late fleet step spent 39.53 ms on electronic support measures (ESM) before the change and 36.03 ms after. The mean cost of all sensors fell from 59.41 to 55.21 ms. AI decisions averaged 6.73 and 6.18 ms per step respectively. The late simulation alone advanced from 2.99 to 3.17 simulated seconds per wall second.

The opening mean barely changed. The longest steps came down in both fleet intervals, but p99 moved little and varies between runs. A late step still takes longer than the entire 33 ms frame budget at 30 FPS. These results leave room for visible hitches.

## Taiwan Strait in Chromium

Four runs per build and speed used the same forty-minute save. The table gives median values for frames per second, simulated seconds per wall second and the 95th percentile of frame time. The clock was held at the requested setting through alerts.

| Requested | Build | FPS | Actual speed | Frame p95 |
| --- | --- | ---: | ---: | ---: |
| 10× | #188 | 8.90 | 2.22× | 153.75 ms |
| 10× | #189 | 8.55 | 2.13× | 175.50 ms |
| 10× | Updated | 10.95 | 2.76× | 127.15 ms |
| 60× | #188 | 8.55 | 2.13× | 179.65 ms |
| 60× | #189 | 8.80 | 2.19× | 165.30 ms |
| 60× | Updated | 10.80 | 2.70× | 137.15 ms |

Compared with #189, the median frame rate rose 28% at 10× and 23% at 60×. The new build remained well below both requested simulation speeds. The game advanced about one quarter-second step per rendered frame. The median draw count fell from 655 to 382 at 10× and from 668 to 382 at 60×.

Chromium 151.0.7922.173 ran in a window at 1600 × 900 under Xvfb on Linux, using ANGLE with Mesa llvmpipe and software WebGL 2. The shipped game packs ran from a local server. The measurements include drawing and exclude network downloads. Hardware graphics, other browsers and other machines may differ.

## What changed

- A single receiver can use the horizon already computed for the range check. Mixed installations still choose the first strongest set. Every report updates the evidence even when the plot already has a firmer position.
- AI captains read threats grouped by target and can skip looking for a radar-seeking missile if there are no such reports. A changed threat picture invalidates that shortcut.
- The regional radar tint moves independently of the charted coast. Stationary label positions can be reused until the inputs change. The browser skips a depth pass over the same geometry, and distant terrain and water stop computing detail when it has faded out. The camera draws a half-disc of ocean when every corner of the view lies on that side. It keeps the same wave vertices, with four additional index sets and their vertex buffers using about 1 MB.
- Each standard friendly symbol now uses a shared mesh for both strokes and their antialiased edges. The regional pane groups consecutive solid dots of one colour while preserving report and selection order. Resolution and simulation time budgets stay the same.

The dot comparison covered 15 cases at three display scales, including overlaps and stale or selected reports. All pixels matched. Drawing 500 solid dots of a single colour took 8 calls instead of 500. The friendly frame comparison covered air, surface and submarine shapes at nine scales from 1× to 2×. The largest colour difference was one level out of 255.

## Reproduction and checks

Follow the [benchmark commands](../DEVELOPING.md#measure-taiwan-strait-in-chromium) with Godot 4.7.2. No timing run overlapped another test. The simulation runs alternated build order on one logical CPU. The 1,000-ship fleet contained 2,770 units including aircraft, with layout seed 83 and simulation seed 31. Each fleet run covered 480 steps. Taiwan Strait covered 2,400. Browser runs reversed the order of the three builds on alternate passes, using `--renderer=gl` and 25 seconds per sample on four logical CPUs.

| Resource | SHA-256 prefix |
| --- | --- |
| Six-minute fleet save | `00811a6803c4312b` |
| Forty-minute Taiwan Strait save | `672c076c33d57379` |
| #188 game pack | `8432f086d5c1ec81` |
| #189 game pack | `7e1e18ebe690e2c8` |
| Updated game pack | `bc763857b66aa982` |

Separate runs matched all 67 reference comparisons across the opening fleet battle, Taiwan Strait and seven other missions. All seven checks from the six-minute fleet save and all nine one-minute checkpoints in the uninterrupted eight-minute battle also matched.
