# Naval Fleet Command

Command a task force from a four-pane display in this single-player naval game built with Godot 4.7.2. Every contact starts as an uncertain report from radar, sonar, ESM or a lookout, and you decide what it is, where to put your ships and aircraft, and when a salvo is worth the missiles. The operations are fiction on real charts of the North Atlantic, the Western Pacific, the Gulf and the Mediterranean, set in 2027 and in 1990.

It is in the tradition of the late-1990s fleet-command games. The art and code are original, with no assets from any commercial game and no affiliation with one.

![North Cape in Classic, with the tactical chart above the regional map, 3D ship view and data display](docs/2026-12-11-classic-command.png)

Click a ship or positioned contact on the regional map to center its report on the chart. Press **Insert** or choose **Chart → Place or edit chart mark** to label a location. Chart framing, labels and the inspected contact are saved with the engagement. [Chart controls and verification](docs/2026-11-29-chart-navigation.md)

## Play

**In the browser:** [jjnell95.github.io/naval-fleet-command](https://jjnell95.github.io/naval-fleet-command/). Nothing to install. It needs a desktop or laptop with a keyboard and a mouse or trackpad, and a browser with WebGL 2 and WebAssembly (current Chrome, Edge, Firefox and Safari). The first visit downloads the game once and the browser keeps it. A phone is told before the download that the chart is too small to read and that many orders need keys.

**Locally:** on a Mac, open **Launch Preview.command**, which serves the bundled browser build at `http://127.0.0.1:8879/`. The Python 3 launcher opens the bundled game directly with `python3 tools/preview.py` on macOS or Linux, or `py -3 tools/preview.py` on Windows. With Godot 4.7.2 installed, run the project directly:

```sh
godot --headless --path . --import --quit    # once after cloning
godot --path .
```

The screen is laid out for 1600 × 900 or larger. The operations desk's **Options** menu scales text, labels and controls to 100%, 110% or 125%.

For your first mission, choose **First Mission · Northern Passage** at the operations desk. For the Cold War campaign, **Northern Flank 1990** shows your next mission. **Saved Engagements** opens your saved engagements and autosaves.

Choose **Start Paused** in the briefing to plot your first orders before time advances. Press **Space** to start the clock, or choose **Take Command** in the briefing to start immediately at 1×.

New players start with the **Classic** gameplay preset and the default controls. The optional **Classic keys** layout is a separate setting. Existing preferences and saved engagements retain their rules.

## Survey Relay

Open **Training → Survey Relay / The Drift Floats**. Choose **Start Paused** to pick a route. You have ten minutes to recover a sample and land Swift 1. The Inner float is closer. The Outer float adds ten points.

1. Select **Swift 1**, right-click the float and resume. Inside the ring, choose **Orders → Release Signal Dart**. Your first valid mark saves a checkpoint.
2. Select **Survey 1**, right-click the marked ring and choose **Navigation → Depth → Patrol**. Use **Full** in the 3D pane to watch the dive. Drag to orbit and scroll to zoom.
3. Send Swift 1 to **Kite Field** using **Air → Return & Land**. Or stay out for another pass after the wind shifts to shorten the search.
4. Once the sample is aboard, choose **Navigation → Depth → Periscope** for Survey 1 to report it. If the flight misses its deadline, choose **Retry from Handoff** in the debrief.

[See the command screen](docs/survey-command.png) · [Follow Swift 1](docs/swiftwing.png)

![Survey 1 descending below the sunlit surface in the full-screen observer](docs/survey-dive.png)

Survey Relay gives the boat a dedicated training link. In missions with communication windows, the observer switches to the last report when the link drops. The crew log separates requests at the desk from orders the boat has acknowledged.

## Try the new missions

- **Battles → Twin Gates** puts you in command of the flagship Meridian, the cutter Crest and two racing skiffs. Split your ships between two gates and keep a lead at both. In **Reef Run**, a Manta flight can score an extra objective. **Night Relay** opens with a Comet checkpoint flight, then calls for the two teams to meet. The rivals vary their flight lane and arrival time.
- **Training → Storm Watch** gives you 24 minutes to get 26 passengers off a disabled ferry. Start paused. Press **O** and dispatch Breakwater to Rafts, Tideway to Tow Line and Solace to Haven. Keep each ship at 2 knots or less inside its circle. Once the pickup and receiving deck are ready, send Breakwater to Haven for the handover.

![Breakwater crossing Bell Sound at dawn](docs/storm-watch.png)

## The command loop

The [four-pane command display](docs/command-view.jpg) puts the tactical chart across the top two-thirds of the screen. Below it are the regional map, a 3D view of the selected unit and its data display.

1. **Build the picture.** Contacts arrive as uncertain plots or bare bearings. Radar gives a position and a domain; ESM and sonar library matches suggest a class; a visual sighting or the operation's recognition brief gives an identity. A passive bearing has no measured range: manoeuvre, or cross it with another bearing.
2. **Decide what it is.** Right-click a contact of unknown allegiance and the hooked platforms close it until it is classified or lost. A reconnaissance aircraft can do the looking while the escorts keep station. **Designate** in a contact's menu enters it as hostile, neutral, friendly or unknown on your own judgement, and the call stands until you change it.
3. **Position.** Move, patrol, form a screen, put a combat air patrol up. A patrol, a formation slot or an air station is a standing assignment: an investigation, attack or refuelling interrupts it, and **S** sends the platform back.
4. **Engage.** Right-click a hostile and the hooked platforms close to their best weapon's range, fire, wait for the salvo to land and read the plot, and fire again until the contact is destroyed or lost, the magazines are empty or weapons are put on hold. Shift+right-click a contact for a finite salvo, a chosen weapon, a group attack under one round budget or an air strike. No missile or gun is fired on a stale plot (torpedoes, anti-radiation missiles and sites ashore may still use one), and nothing is fired with a held neutral in the seeker's basket.
5. **Defend.** Detected inbound rounds are drawn on the chart. Interceptors fire by themselves under Normal rules; under manual missile defence the area SAMs wait for **X**, while point-defence missiles and close-in guns still fire by themselves. Chaff, flares, acoustic decoys and evasion are under **Defence** in a platform's menu.
6. **Assess and reposition.** A kill is reported only on a plot with a current fix. Radio traffic runs along the bottom of the chart, and **A** opens the boards: orders, task group, track file, comms history and the battle assessment.

### Reports and damage control

When reports stop, the chart shows the age of the last report. Select a contact to check whether the plot is a last bearing, a last position or an estimate based on its previous movement.

Right-click a ship or submarine and choose **Repair priority**. **Balanced** splits work across damaged systems. Pick a system to repair it first. Crews contain fires and flooding before repairs begin. The data display shows progress, and the crew resumes work on the other systems once the priority system reaches 85%.

## Controls

These are the default controls. Press **H** to see the bindings for the layout in use.

**Time**

| Keys | What it does |
|---|---|
| Space | Pause or resume |
| 1–4 in Classic | 1×, 2×, 4× or 8× |
| 1–6 in Normal | 1×, 2×, 5×, 10×, 30× or 60× |

**Chart**

| Keys | What it does |
|---|---|
| Left-click | Hook a platform or contact. Shift-click adds a friendly platform to the group |
| Ctrl-click | Choose from a list of overlapping symbols |
| Ctrl-drag | Zoom into a rectangle on the chart |
| Right-click | Water: transit there. Own platform: orders. Hostile: attack. Unknown: investigate. Inbound weapon: intercept |
| Shift+right-click | Contact menu: weapons, salvos, investigate, cancel fire |
| Right-drag, arrows | Pan |
| Wheel, + / - | Zoom |
| Home / C / F | Fit force / centre / follow |
| [ / ] | Previous / next chart view |
| W | Plot a route. Shift-click each turn, then click the destination |
| Drag a waypoint or patrol corner | Move it and review the revised leg. Esc cancels the edit |
| Shift+W | Patrol area: click two opposite corners |
| S | Return to station after a task or refuelling |
| N / Shift+N | Next / previous priority contact |
| . | Hook the next own platform |
| B | Range circle from the hooked platform |
| Tab | NTDS or graphic symbols |
| Shift+V / K / I | Velocity leaders / track numbers / tags |
| F2 / F4 / F5 / F6 | Symbol key / sensor rings / trails / relief |
| Shift+F4 | Sensor coverage shading (dark beyond your sensors) |
| L | Hooked aircraft return to deck |
| Ctrl+L / S / W | Lat-long readout / scale / radar coverage |

**3D view**

| Keys | What it does |
|---|---|
| Double-click a friendly hull | Select it on the chart |
| Drag in Tether | Orbit the selected platform |
| Wheel / middle-click | Zoom / reset the current camera |
| G | Swap the chart and the 3D view |
| F10 | 3D view full screen |
| T | Cycle cameras |
| F9 / F11 / F12 / F8 | Tether / fly-by / action / detached |

**Command**

| Keys | What it does |
|---|---|
| O | Sailing Orders, ship routes, arrival times and station assignments |
| J | Fleet Operations: task groups and fleet orders |
| D / V | Radar countermeasures / evasive manoeuvre |
| X | Engage inbound weapons with interceptors (manual missile defence) |
| Ctrl+1..9 / Alt+1..9 | Save / recall a fleet selection group |
| Shift+E / Shift+R | Weapon control / weapon ranges by role |
| R / P / E | Radar / active sonar / emission control |
| A | Status boards: orders, task group, track file, comms |
| F3 | Air operations |
| F1 | Orders and briefing during play, or the report and replay from the final chart |
| F7 | Reference for the selected platform or inspected contact |
| Ctrl+K | Actions, a searchable list of every command |
| M / Ctrl+E | Missions / scenario editor |
| Ctrl+F10 | Restart the mission (while it runs, asks first and autosaves it) |
| Ctrl+Shift+S / L | Quicksave / quickload |
| Ctrl+Shift+O | Saved engagements and autosaves |
| Ctrl+M | Sound on or off |
| H | The key commands board |

**Menus.** Right-click menus carry the same commands and more.

- **Your own platform:** the tasks (plot route, assign patrol area, **Return to station**, **Return to deck** for aircraft, **Flight deck**, **Ready alert**, and **Formation** with air defence screen, ASW screen, transit, screen, column, abreast and break); **Navigation** (speed, with patrol, transit and dash for aircraft; course; altitude or depth; snorkel; submarine communications; auto-return to station; clear route); **Sensors** (radar, sonar, dipping sonar, towed array, sonobuoys); **EMCON**; **Weapons state** (free, tight, hold); **Defence** (chaff, flares, acoustic decoy, evade, run away, resume plan, interceptor policy, automatic or manual countermeasures, engage inbound weapons); and **View & status**.
- **A contact:** **Attack track N**, **Identify contact**, a ready **Fire N × weapon**, **Group attack** with two or more ships hooked, **Weapon selection** (attack with a chosen weapon, engage with a finite salvo, weapon control, cancel queued fire), **Designate** (hostile, neutral, friendly or unknown) and **Air strike** against a surface or shore target. A held contact also offers aircraft from the nearest deck: fighters to intercept a hostile aircraft, a strike, or a look at something unidentified. A deck's menu offers **Air tasking**: CAP over a point, search an area, ASW search.
- **An inbound weapon:** engage it with interceptors, evade, or open the defence commands.
- **The chart with nothing hooked:** symbols and symbol controls, **Filters** (hostile, allied, neutral and unknown contacts, routes, range grid), **Chart marks** (a labelled mark, a range circle fixed on the point, a corridor between two points; they are saved with the engagement), map layers, sound (crew voice, ambient sea and machinery), **Gameplay** (the presets, each option, **Classic keys** and the interface size), the **Battle assessment** board, and every screen.
- **The 3D view:** a right-click opens the hooked platform's orders, or a contact's attack and investigate menu when it is on a contact.

**Classic keys.** **Classic keys** in the Gameplay menu (off by default, and remembered) puts a late-1990s key layout in front of the default one: **P** pauses, **T** steps the time scale, **Tab** hooks the next own platform, **B** or **L** sends hooked aircraft home, **E** arms an engage cursor, **R** and **Shift+C** set radar and emission control, the number row **1** to **9** recalls the groups saved with **Ctrl+1** to **9**, **Space** hooks the platform heard last on the radio, **Shift+1** to **3** set a third, two thirds or all of each platform's top speed, **Shift+7** to **9** set aircraft low, cruise or high and boats periscope, patrol or deep, and **Ctrl+click** or **Ctrl+right-click** zooms the chart in or out on the point. Every other key keeps its default meaning. What the layout takes those keys from (the number-key time scales, the range circle, active sonar, the camera cycle, the symbol style) stays in the right-click menus and Actions, and **H** lists the layout in use.

**Gameplay presets.** **NORMAL** has the full time ladder to 60x, automatic missile defence and ships that attack only when ordered. **CLASSIC** has an 8x ceiling, missile defence on your orders (**X**), attacks on orders, submarine communication windows, and crew voice and ambient sound on. **OPTIONS** sets each rule on its own. A saved engagement keeps the rules it was saved under.

**Saves.** The battle is autosaved every ten minutes of simulated time and the newest five autosaves are kept. A restored engagement opens paused, with the chart view, selection and 3D camera it was saved with. Leaving or restarting a running engagement asks first, and leaving, restarting or loading over one autosaves it, so Saved Engagements can bring it back.

## After-action review

Choose **Chart Replay** in the report to see the positions and reports available to you at the time. Press **Play** or drag the time slider, use the wheel to zoom and drag the chart to pan. **Fit** shows the whole route. **Esc** returns to the report. The recording starts at mission launch or the most recent load and stays in memory for that engagement.

![Northern Passage replay showing the reported positions, latest crew message and time slider](docs/2026-12-11-chart-replay.png)

## Missions

Seventeen missions ship. Choose **Operations** for the two eras, **Battles** for three standalone contests and the battle planner, **Training** for guided missions, or **My Missions** for your own creations. Search by name or theatre and filter by year and difficulty. **Reset** restores the full list.

| Shelf | Mission | Year | Sea | Difficulty |
|---|---|---|---|---|
| Operations | North Cape: Ballistic Missile Defence | 2027 | Barents Sea | Advanced |
| Operations | Taiwan Strait: The Picket Line | 2027 | Western Pacific | Advanced |
| Operations | Strait of Hormuz: Tanker Transit | 2027 | Persian Gulf | Advanced |
| Operations | Eastern Mediterranean: The Tartus Line | 2027 | Mediterranean | Advanced |
| Operations | Northern Convoy | 1990 | North Sea | Introductory |
| Operations | The Iceland-Faroe Barrier | 1990 | North Atlantic | Intermediate |
| Operations | Norwegian Sea: Carrier Watch | 1990 | Norwegian Sea | Advanced |
| Battles | Twin Gates | 2027 | Bell Sound | Introductory |
| Battles | Reef Run | 2027 | Glass Atoll | Intermediate |
| Battles | Night Relay | 2027 | Lumen Strait | Advanced |
| Training | Survey Relay / The Drift Floats | 2027 | Kite Sound (fictional) | Introductory |
| Training | Storm Watch / The Last Ferry | 2027 | Bell Sound | Introductory |
| Training | Northern Passage | 2027 | Norwegian Sea | Introductory |
| Training | Flight School / Signal Circuit | 2027 | Kite Sound (fictional) | Introductory |
| Training | Carrier Qualification / Air Operations | 2027 | Norwegian Sea | Introductory |
| Training | Command Practice / Missile Defence | 2027 | Norwegian Sea | Introductory |
| Training | Command Practice / Deliberate Sonar | 2027 | Norwegian Sea | Introductory |

The **Campaigns** shelf takes the seven operations in order as two campaigns, **Northern Flank, September 1990** and **Four Crises, 2027**. An operation opens when the one before it has been won at 60% effectiveness or better. Nothing carries between operations.

Survey Relay awards 50 points for a confirmed sample and 40 for a safe landing. The Outer float bonus brings the total to 100. Both primary goals are required to win.

In regular operations, **mission effectiveness** runs from 0 to 100%. The task is worth 60 (nothing on a defeat), the force you kept 20 and the enemy's losses 20, with up to 10 more for bonus tasks unless the mission was lost. Conduct is charged against that: each hit your weapons land on a neutral (a civilian incident, listed in the debrief's figures) or on your own force costs 10 whatever the damage, each neutral vessel they sink 25 more, pro rata for damage, and rounds spent far beyond what their targets were worth up to 10. A formation escort more than 1.5 nm off her station leaves a hole in the screen, and the share of the mission the screen was short costs up to 20. A mission won without an order that put the force to work (emission, rules of engagement and automation switches do not count), where there was an enemy at sea, earns only a quarter of the task. The commander's log keeps each mission's best result.

### Create a battle

1. Select **Battles → New Battle** or **Battle Plans** in the editor. Choose Fleet action, Flagship duel, Breakthrough, Sea control or Hold out. The last three use the time limit.
2. Name the mission or leave the field blank for an automatic title. Choose each side’s fleet, the period, region, weather and UTC start time. Keep the same seed to reuse the roster or choose **Reroll**. Both forces appear in the authoring preview.
3. **Edit Draft** opens an unsaved copy. **Save & Play** writes a new mission and opens its briefing. Copies with the same title are numbered in **My Missions** and in the editor’s **Open** menu. To start with an existing operation, select **Edit Copy** on the desk. **Undo** can bring back the previous draft.
4. In the editor, use **Weather & Time** for cloud, rain, visibility, wind and local sunlight. For a timed hold, choose a duration in seconds and optionally limit speed. A contested hold needs the chosen lead over the other side. A tie freezes earned time. Losing control or leaving the area clears it.
5. Choose **Radio** to write a message for the player. Set the delay in seconds from mission start or choose a task that triggers the message when completed. Use an intermediate task for follow-up instructions, since messages stop when the mission ends. Save the draft to keep the messages.

For a task assigned to named units, check the required count against that list. Scheduled arrivals can take part. Contested stations count surface ships and aircraft, and each unit counts once.

![Building a battle from the mission desk](docs/battle-planner.png)

### Sailing Orders

**Sail** or **O** pauses the watch. Select a surface ship to see its route and speed. A solid course shows the current plan. The dashed course previews the new route to a mission station. **Dispatch** replaces the selected ship’s route and releases it from formation. Use **Locate** to return to the ship on the chart. Closing the board restores the clock.

Arrival times assume ordered speed, so allow time for acceleration, turns and the final stop. For a mission with station tasks you can ask the game to pause each time one is complete. This setting stays with your saved watch. Opening Sailing Orders cancels unfinished chart commands and keeps the route you already plotted.

### Build a custom fleet

Open the [Scenario Editor](docs/2026-09-29-workshop-editor.png) with **Ctrl+E**, then choose **Fleet Builder**. Both sides share a budget of **300 authored units**, including reinforcements. Carriers count toward their side’s surface total. Aircraft embarked through a ship’s air wing use its hangar capacity and can take the live fleet above 300.

Set **Place / clone quantity** to place or clone several units with one click. The editor checks the whole batch before adding it, and one **Undo** removes it. In **Unit Roster**, search by callsign, class, side or arrival time, then inspect a row to edit that unit on the chart. Renaming a unit updates its linked objectives, home assignments and formation references.

Choose **Start with empty magazines** for a 30-minute watch with empty hull and aircraft magazines. Select an individual unit to edit its opening ammunition or restore its **Standard fit**. **Save and Play** opens your mission at its briefing.

Choose **Open Harbor Relief Starter** in Fleet Builder for a six-unit mission at dawn. Send Mercy and San Antonio to their marked anchorages, launch the Greyhound and Coast Guard HC-130J from Gull Harbor Field with **F3**, and bring them home. A helicopter can visit either ship for a bonus. Choose **Save and Play** to fly the mission as written, or move ships, change tasks and add units first. **Undo** restores the draft you had open before the starter.

To build your own support fleet, search the modern palette for **San Antonio**, **Mercy**, **Greyhound** or **HC-130J**. The aircraft’s home selector shows free berths on compatible ships and airfields available by its arrival time. Click an aircraft beside its host on the editor chart to inspect it. Dragging a ship in **Move** mode takes one undo step. For a reach or hold task, enter an **Area name on chart** and use **Area** to place it. The name follows the objective onto the command chart.

## What is modelled

The catalogues hold 155 platforms, 151 weapons and 173 sensors across the 2027 and 1990 orders of battle, each platform and weapon with a recognition model in the Reference viewer (F7). Public identities and fits are recorded in [DATA_SOURCES.md](DATA_SOURCES.md), the [2027 theatres ledger](docs/THEATRES_2027.md) and the [1990 ledger](docs/COLD_WAR_1990.md). Performance values, signatures, magazines and hit probabilities are game estimates.

An airborne aircraft above half health keeps at least 30% health after a hit. Light hits chip away at its health. At half health or below, the crew returns for repairs, and another heavy hit can bring it down. Finishing turnaround on a friendly ship or runway restores the airframe and its damaged systems. This rule applies to both sides.

In **Training → Flight School / Signal Circuit**, select the airborne **Swift 1** and open **Orders → Arm Prism Guard** to spend one charge and absorb one incoming hit. Its **Signal Dart** puts a cyan practice mark at its position. The tender **Lantern** can mark its own position with an amber **Beacon Burst**. Fly the circuit and land at Kite Field, or open the exercise in the editor to use the Swiftwing trainer, Petrel utility aircraft, Kestrel Bay ferry and Lantern tender in a custom fleet.

- **Sensors and the plot:** radar horizons and terrain masking, ESM, passive and active sonar with a thermal layer and convergence zones, a deaf arc astern of a hull sonar, towed arrays, dipping sonar and sonobuoys, passive ranging from bearing rate, lookouts limited by the light and by cloud, and tracks that carry their uncertainty, go stale and are lost.
- **Weapons:** missiles with seekers that search a basket and can be decoyed, wire-guided heavyweight torpedoes that search about their aim point and can be decoyed, anti-radiation missiles, guns by calibre that engage ships, targets ashore and aircraft, ballistic anti-ship missiles on a single abstract profile, and one-way attack drones.
- **Defence:** layered missile defence across the force with guidance channels and shoot-look-shoot, close-in guns, chaff and flares against missiles, acoustic decoys, anti-torpedo rounds and turning away against torpedoes, and evasive steering.
- **Platforms:** ship turning by hull length and speed, routing round the coast, formation stations and screens, damage, fire and flooding, coastal and ballistic missile batteries, SAM sites and air stations ashore, and conventional submarines on a battery with a snorkel and, for two classes, an air-independent plant.
- **Aviation:** launch, recovery, fuel, deck cycles and rearming; terrain clearance; CAP, reconnaissance, ASW search and strike missions with relief; fighters that commit only on raids they can shoot inside their leash and break from missiles they see coming; deck ready alerts.
- **The enemy:** an AI that works from its own held tracks, follows a mission plan, sizes its salvos from what its plot says of the target, answers fire and defends itself.
- **Charts:** four regions built from Natural Earth 1:10m land and bathymetry, with GMTED2010 land heights for the relief. This is generalised cartography, not navigation data.

Simplified or absent: datalink latency and topology, illumination detail, mechanical launcher conflicts, logistics and replenishment at sea, and mine warfare.

## Where to go next

- [DEVELOPING.md](DEVELOPING.md): how the code is laid out, how to run the tests and suites, and what to check before calling a change done.
- [CHANGELOG.md](CHANGELOG.md): what changed, most recent first.
- [DATA_SOURCES.md](DATA_SOURCES.md) and [assets/README.md](assets/README.md): where the catalogue's data and the art come from.

Godot's licence is in `docs/play/GODOT-LICENSE.txt`. No other source licence is granted or implied.
