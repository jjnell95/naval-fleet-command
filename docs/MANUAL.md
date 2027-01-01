# Naval Fleet Command: the manual

Everything the game does and how to drive it. For what the game is, the mission list and what the simulation models, start with the [README](../README.md). To play, open [jjnell95.github.io/naval-fleet-command](https://jjnell95.github.io/naval-fleet-command/).

| Section | What is in it |
|---|---|
| [The chart](#the-chart) | Reading the main display, saved views, chart marks and the ruler |
| [Play](#play) | Browser and local play, the operations desk, your first mission |
| [The 3D observer](#the-3d-observer) | Orbit, bridge, deck, tower, flight and underwater cameras |
| [The command loop](#the-command-loop) | Building the picture, identifying, positioning, engaging and defending |
| [Controls](#controls) | Every default key, the menus, sonar, groups, courses, presets and saves |
| [Air Operations and the deck](#air-operations-and-the-deck) | Launches, the schedule, airlift, evacuation, rescue and rearming |
| [After-action review](#after-action-review) | Chart Replay |
| [Missions](#missions) | Campaigns, carried losses, the support missions and how effectiveness is scored |
| [Create a battle](#create-a-battle) | The battle planner, weather, timed holds and radio messages |
| [Sailing Orders](#sailing-orders) | Routes, arrival times and station pauses |
| [Build a custom fleet](#build-a-custom-fleet) | Fleet Builder, the mission editor, class choices and ship names |
| [Platforms to try in the editor](#platforms-to-try-in-the-editor) | Submarines, flight decks, shore air stations, transports, cutters and research craft |

## The chart

![North Cape in Classic, with the tactical chart above the regional map, 3D ship view and data display](2026-12-14-command-chart.png)

The main chart is north-up. The longer ticks along its edges are one scale bar apart, with five equal subdivisions. The upper-left compass shows the theatre and the sea state, wind and visibility supplied by the mission. **Ctrl+S** hides these instruments and the scale bar. The compact chart keeps just the bar and position readout. On charts with depth data, thin contours trace the seabed. The data panel shows a side view of a single selected friendly unit whenever it fits beside the text.

Hover over a regional dot to see its chart number. Click it to center the report. Drag the violet frame to pan, press **Esc** to cancel or use **[** to return to the previous view. Press **Insert** or choose **Chart → Place or edit chart mark** to label a location. Use **Shift+B** to measure a distance and true bearing without moving the selected ship. **Shift-click** to add legs and read the total, or **Backspace** to undo a point. Chart framing, labels and the inspected contact are saved with the engagement. [Chart controls and verification](2026-11-29-chart-navigation.md)

**Shift+Z** saves a named view. Keep up to four per engagement. Hover over a letter on the regional map to preview the area, click it to return there or press **Z** to cycle through your [saved views](2026-12-17-chart-views.png). Your ships stay selected. Right-click a letter to rename or remove it.
## Play

**In the browser:** [jjnell95.github.io/naval-fleet-command](https://jjnell95.github.io/naval-fleet-command/). Nothing to install. It needs a desktop or laptop with a keyboard and a mouse or trackpad, and a browser with WebGL 2 and WebAssembly (current Chrome, Edge, Firefox and Safari). The first visit downloads the game once and the browser keeps it. A phone is told before the download that the chart is too small to read and that many orders need keys.

**Locally:** on a Mac, open **Launch Preview.command**, which serves the bundled browser build at `http://127.0.0.1:8879/`. The Python 3 launcher opens the bundled game directly with `python3 tools/preview.py` on macOS or Linux, or `py -3 tools/preview.py` on Windows. With Godot 4.7.2 installed, run the project directly:

```sh
godot --headless --path . --import --quit    # once after cloning
godot --path .
```

The screen is laid out for 1600 × 900 or larger. The operations desk's **Options** menu scales text, labels and controls to 100%, 110% or 125%.

For your first mission, choose **First Mission · Northern Passage** at the operations desk. For the Cold War campaign, **Northern Flank 1990** shows your next mission. **Saved Engagements** opens your saved engagements and autosaves.

Choose a mission to preview the area and your own starting force. Each grid square matches the scale bar. Select **Accept** to open the briefing. **Battles** and **My Missions** offer **New Battle** and **Mission Editor** when you have no saved missions there.

![Operations desk with starting positions off North Cape](2026-12-14-operations.png)

Choose **Start Paused** in the briefing to plot your first orders before time advances. Press **Space** to start the clock, or choose **Take Command** in the briefing to start immediately at 1×.

When [**New orders**](2026-11-29-chart-navigation.md#respond-to-changed-orders) appears under the compass, click the message to review your updated mission. Right-click it or choose **Locate** to center the chart on a reported position. `[` takes you back. Your group and its orders stay intact.

During play, **F1** puts the latest change of orders, success conditions and risks above the opening plan. Earlier changes are dated in UTC. For a group arrival, check how many ships are inside the area and how far the next one has to travel. A silent boat’s last report can be out of date. An unconfirmed ship’s position or condition stays unknown.

New players start with the **Classic** gameplay preset and the default controls. The optional **Classic keys** layout is a separate setting. Existing preferences and saved engagements retain their rules.

## The 3D observer

Select a ship and press **F10** to open the full-screen observer. Drag to orbit and turn the wheel to zoom. Both modern Arleigh Burke variants and Ticonderoga have new hulls, bridges, hangars and detailed decks. On your own ships the observer can also show the number from the mission callsign and a flag that moves with the wind.

In **Northern Passage**, select **HNoMS Roald Amundsen** and choose **On deck**. Look forward from the bridge, stand on the helicopter deck, or watch the wake astern. Choose **Orbit** to return to the same view. The Fridtjof Nansen has a broad square tower. The Admiral Gorshkov has a tall tapering mast and the smaller Steregushchiy a round white dome.

![The Norwegian frigate Roald Amundsen in Northern Passage with F311 on the hull](2026-12-17-northern-escorts.png)

Use **Prev** and **Next** to step through friendly platforms. When you return to the chart, it stays put if your selection is visible. Otherwise the chart centres on the last platform you picked. Press **[** to go back one view.

Watch the water at the bow. Foam traces the hull below an overhanging deck. A catamaran parts the sea at each bow and leaves two wakes that merge astern. Click the clock for messages, or step through friendly platforms with **Prev** and **Next**.

![USS Jack H. Lucas in the North Cape observer with her own bow number, bridge and wake](2026-12-14-ship-view.png)

For an [unobstructed view](2026-12-17-clear-watch.png), press **Shift+H** or choose **Hide** in full-screen 3D. You can still turn the camera, zoom, pause and change subject. Press **Esc** or **Shift+H** to bring the controls back, or move to the top edge and click **Show controls**. During a turn, the first **Esc** cancels the turn.

**Night watch.** The Moon follows the date, time and position of the 3D view. Look across the water toward a low full Moon to see the reflection move with the waves. A crescent casts less light. Heavy cloud dims the reflection. The stars turn with the sky, using an illustrative pattern. The lunar position is approximate.

![USS Paul Ignatius at night in the Persian Gulf, with the 3D sky advanced for this demonstration](2026-12-17-moonrise.png)

Watch one of your [Nimitz or Ford carriers](2026-12-14-flight-deck.png) or Wasp in **Tether**. The observer shows a selection of the air wing. A departure leaves an empty spot until the aircraft returns. Open **Air Operations** with **F3** for the full roster and readiness times.

In **Pacific Lifeline** select Andersen Air Force Base. With **Tether** active, click **At base** for a view from the [tower](2026-12-14-tower.png). Use **Apron** for a closer look at parked aircraft or **Runway** to watch departures. **Orbit** returns to the previous view. Each field shows a sample of its own roster. The layout and last few seconds on the ground are illustrations. Chart positions, delivery times and quantities come from the simulation.

![A C-5M parked at Andersen under the apron lights](2026-12-14-apron.png)

To watch the next flight, keep the ship or airfield selected. Choose **On deck** or **At base**, then **Aircraft**. The camera follows a [departure or arrival](2026-12-14-landing.png) and shows a parked aircraft between flights. The lower left corner gives its callsign. Switch to **Orbit** to leave the post.

Follow a friendly aircraft in **Tether** to see the change from [a helicopter just above the water](2026-12-14-jayhawk.png) to [an aircraft above the cloud tops](2026-12-14-cloud-tops.png). The camera keeps both wings in the pane at default zoom. Cloud cover, height and drift follow the mission weather.

Select one of your submarines and choose **Full** in the 3D pane to watch the boat under water. In the **Tether** camera the view follows a connected boat beneath the waves. Drag to orbit and scroll to zoom. Select **Surface** to watch from above the water, and **Dive** to go back under.

Watch the light move across the hull on the way down. At [140 metres in North Cape](2026-12-18-north-dakota.png), the surface pattern fades. Slow to a stop and the wash behind the stern disappears.

![Virginia descending through 19 metres in the underwater observer](2026-12-18-submarine-dive.png)

In **Tether**, open [**Angle**](2026-12-14-camera-angles.png) for a side, bow, stern or overhead view. On a submerged boat, **High view** stops below the surface. Switch to another ship to see it from the same side. **Previous angle** restores your view and zoom while keeping the current selection. **Reset camera** restores the starting view.

In **Tether**, choose **On deck** for a bridge watch on your own ship. Switch to **Deck** to stand near the aircraft or **Astern** to watch the wake. Drag to look around, use the wheel for magnification and middle-click to reset. During a drag, **Esc** or right-click restores the previous angle without leaving the view. **Orbit** takes you back to your previous view. If the pane is too narrow for the button, press **F10**. The full view adds a compass.

![On deck aboard USS George Washington](2026-12-14-aboard.png)

The camera is available on both Arleigh Burke variants, both Ticonderoga entries, Zumwalt, Freedom, Independence, Wasp, Whidbey Island, Harpers Ferry, Ford, both Nimitz entries, Oliver Hazard Perry, Spruance, America, Queen Elizabeth, Charles de Gaulle, Mistral, Legend, Henry J. Kaiser, Supply, San Antonio, Mercy, Lewis B. Puller, Blue Ridge, Spearhead, John Lewis and Lewis and Clark. The icebreakers, Atlantis and Pigeon have their own posts too.

When you control a civilian vessel, you can also look out from the bridge, working deck or stern. The [modern bulk carrier](2026-12-14-bulk-carrier.png) has five covered holds and four deck cranes. The period freighter carries containers alongside its derricks. Try the tanker for a view down the catwalk or the trawler to see the net drum and stern gantry.

The eight large flight decks above show a sample of the assigned air wing, with an empty space when that aircraft is away. A [single helicopter pad](2026-12-14-helicopter-pad.png) clears for a departure or arrival. Puller can show four aircraft on its working deck. San Antonio, Whidbey Island and Harpers Ferry have two marked spots each. Aircraft cast a soft shadow where they meet the deck. It fades as they lift off and stops at the ship's edge. Low lights mark deck edges after dark. These are views of the assigned aircraft. The number of visible spots does not change the ship's capacity.

Select a submerged friendly boat such as [USS Ohio](2026-12-14-ohio.png) and turn on **Tether**. The underwater camera adjusts for hull length, depth and the angle of the view. Use the wheel to move closer.

In missions with communication windows, the observer switches to the last report when the link drops. The crew log separates requests at the desk from orders the boat has acknowledged.

In **Carrier Qualification**, select USS America and open **F3**. Launch an [**AV-8B+**](2026-12-17-harrier.png). Choose **Follow Flight** on its schedule row. After takeoff use **Return & Land** to bring it home. At 1×, watch the four nozzles turn as the Harrier slows alongside and slides over the flight deck. The same guest aircraft can complete the ship landing objective.

Aircraft bank, pitch and lower their gear in the 3D view. Open **Air Operations** (**F3**) and choose **Follow Flight** to watch an aircraft while another unit stays selected on the chart. When the aircraft is visible on deck, the camera follows it even if another flight is due out first. The observer keeps a [closer view near the ship](2026-12-17-flight-liftoff.png) and returns to the chart selection after landing.

## The command loop

The [four-pane command display](command-view.jpg) puts the tactical chart across the top two-thirds of the screen. Below it are the regional map, a 3D view of the selected unit and its data display.

1. **Build the picture.** Contacts arrive as uncertain plots or bare bearings. Radar gives a position and a domain; ESM and sonar library matches suggest a class; a visual sighting or the operation's recognition brief gives an identity. A passive bearing has no measured range: manoeuvre, or cross it with another bearing. Every display names the unit that took the bearing and how long ago, whichever unit you have selected, and the line on the chart stays where it was taken.
2. **Decide what it is.** Right-click a contact of unknown allegiance and the hooked platforms close it until it is classified or lost. A reconnaissance aircraft can do the looking while the escorts keep station. **Designate** in a contact's menu enters it as hostile, neutral, friendly or unknown on your own judgement, and the call stands until you change it.
3. **Position.** Move, patrol, form a screen, put a combat air patrol up. A patrol, a formation slot or an air station is a standing assignment: an investigation, attack or refuelling interrupts it, and **S** sends the platform back.
4. **Engage.** Right-click a hostile and the hooked platforms close to their best weapon's range, fire, wait for the salvo to land and read the plot, and fire again until the contact is destroyed, reckoned lost or out of sight, the magazines are empty or weapons are put on hold. See [Did we hit it?](#did-we-hit-it). Shift+right-click a contact for a finite salvo, a chosen weapon, a group attack under one round budget or an air strike. No missile or gun is fired on a stale plot (torpedoes, anti-radiation missiles and sites ashore may still use one), and nothing is fired with a held neutral in the seeker's basket.
5. **Defend.** Reported inbound rounds are drawn on the chart. Interceptors fire by themselves under Normal rules; under manual missile defence the area SAMs wait for **X**, while point-defence missiles and close-in guns still fire by themselves. Chaff, flares, acoustic decoys and evasion are under **Defence** in a platform's menu. See [Inbound weapons](#inbound-weapons).
6. **Assess and reposition.** Watch the radio traffic along the bottom of the chart. **A** opens the orders, task group, track file, COMMS and Assessment boards. An enemy loss reaches the live board when somebody has seen or confirmed it. Probable losses are listed beside it.

![Norwegian Sea: Carrier Watch in Classic, with USS Dwight D. Eisenhower firing Sea Sparrow at a missile raid while the radio line reports two intercepts](2026-12-12-carrier-watch.png)

### Inbound weapons

What you see of an incoming weapon is a report: what your ships and aircraft have measured, and when. The other side's defences work from the same kind of report.

- **Radar** places a round. One look gives a place, and the second look, a second later, gives a course, a speed and a time to arrival.
- **ESM** hears a missile's own radar and **sonar** hears a torpedo. Each gives a bearing with no range, drawn as a dashed line from where it was heard. Two listeners' bearings cross to give a place. A torpedo-defence fit places a torpedo inside three miles.
- **A lookout** places a round inside three miles, less at night or in thick weather.

Every round has your side's own number and a broad kind: missile, ballistic missile, torpedo, gunfire or anti-air missile. An ESM set that has listened to a missile's radar for ten seconds adds a probable type.

The ship named as the target is a judgement from the round's course. A **?** marks a guess, and a round that turns may turn out to be for someone else. A ship that hears a torpedo listens for a few seconds before she takes it as meant for her. A time such as **30-50s** shows how much the report allows, and **--** means nobody has measured a range and speed.

When nobody can see a round it is marked **COASTING** and carried along its last course inside a growing circle. Then it goes **STALE** and is dropped. That is not a kill. Your side calls a round intercepted or decoyed only when somebody was watching it end. A round found again keeps its number.

The Air Defence board in the **Track File** lists each round with its target, its time and who has it. When nobody does, it says why: **X TO ENGAGE**, **RADAR SILENT**, **CHANNELS FULL**, **CYCLING 3s**, **REACH IN 40s**, **BELOW HORIZON** and so on. Hover over a round on the chart for the same in full. The **Defence** tab of the orders board shows it for the most urgent round.

A ship out of touch with the force defends herself on what she sees and passes on her reports when she is back. Automatic decoys follow what was heard: chaff against a radar seeker, flares when a listening set hears none. Nobody can hear what guides a torpedo, so noise decoys also go out against a wake-homer, which ignores them.

### Did we hit it?

Nobody is told the result of a shot. The **%DAMAGE** line, the radio and the Assessment board say what your side has evidence for, who supplied it and how old it is.

| What you read | What it rests on |
|---|---|
| Attacked, result not observed | The salvo was due and nobody saw or heard anything |
| Possible hit | Sonar heard an underwater explosion, or a tracked ship slowed sharply after the attack |
| Hit, with light, moderate or heavy damage | A lookout saw it |
| Smoke or fire seen, heavy damage seen | A lookout can see smoke, fire or a list |
| Probable loss | The radar return vanished, or sonar heard a hull breaking up |
| Destroyed | A lookout saw it go or found the wreckage, or an aircraft fell on radar |

- The orders line shows how many rounds are fired and when they are due, not how many are still flying. The next salvo waits for that time and a short look.
- A long-range salvo at a contact nobody is watching ends with its result not observed. The attack stops there instead of emptying the magazines. Keep a helicopter or a patrol aircraft in sight of the target if you want to know.
- To settle a probable loss, send someone to look. Wreckage stays about half an hour. A contact that is picked up again goes back to a possible hit.
- A submarine out of touch keeps her own conclusions until she checks in.
- Whose hit it was is a judgement too: it is put down to you when it comes as your rounds were due.
- One of your own missiles still leaves the chart when it is shot down out of sight.
- Mission objectives are the exception. The exercise staff announce them from what really happened.

The after-action report lists what you observed during the action first, then the actual results under **Post-mission adjudication**. Chart Replay marks each assessment at the time it was made.

### Jamming

An airborne EA-18G Growler that is transmitting jams every hostile radar within 70 miles. Each one loses reach on the bearing of the jammer, which hides whatever flies in along it.

Right-click a contact and choose **Jam this radar** to put all of it into one. That radar loses much more on the jammer's bearing and some all round, and it can no longer guide a missile onto a distant or small target. Close in, the radar burns through. The price is that every other radar is left clear, so bring a second Growler for a second radar. A dashed line shows which contact you are jamming.

- A bearing from ESM is enough to jam on. You do not need a position.
- The game does not tell you whether the radar is switched on or whether the jamming is working. Watch what they shoot at.
- Jamming is loud. ESM hears it from far off and an anti-radiation missile can follow it home. The order switches the emitters on even under **EMCON Silent**.
- To go back, choose **Sensors → Jam every radar in reach**. It also happens by itself when the contact is lost.

### Mines

A mined area appears on the chart as a dashed magenta box, if someone has reported it. The box is where to be afraid, and it can be much larger than the field inside it. No mine is drawn until one of your own platforms finds it, and the game never tells you how many are left.

![Clearing a lane into the Fujairah anchorage: searched water shaded, cleared mines crossed out, charted mines still live in magenta](2026-12-23-mine-clearance.png)

- **Three kinds.** A moored contact mine has to be touched by a hull deep enough to reach it. A moored influence mine and a bottom mine listen for a ship, so a big ship at speed is far likelier to fire one than a small slow one. Bottom mines are the hardest to find.
- **Clearing.** Hook a mine countermeasures platform and choose **Clear mines in an area** from its right-click menu or from Actions. Click two corners. The preview shows the lanes and the time for one pass. Several hooked platforms share the box in strips. They work it over and over until you give another order or an aircraft has to land.
- **Who does what.** USS Canberra and her sister ships hunt with sonar and sweep for influence mines at eight knots. The MH-53E hunts and sweeps all three kinds at twenty. The MH-60S finds mines and destroys them with four neutralisers a sortie, reloaded on deck.
- **Shaded water has been searched at least once.** One pass misses some, bottom mines most of all. Decide for yourself how many passes are enough.
- **Ships steer round charted mines** by themselves and then return to course. They cannot avoid a mine nobody has found.
- **Without a mine hunter,** a warship with **Sonar active** at ten knots or less can find moored mines a few hundred metres ahead. She will not find a bottom mine.
- **A strike** floods the ship and usually costs her a system. The water around her is marked on your chart as dangerous.

The side that laid a field knows it and sails through it safely. Neutral ships do not.

### Reports and damage control

At **1×** with **Crew voice** enabled, listen for different replies to course, speed, patrol and launch orders. The pilot reports takeoff separately, then calls the return and landing. A revised tasking waits for the channel to clear. Urgent warnings can break in. With time accelerated, follow routine traffic in **COMMS**.

Click **Locate** beside a live radio message to centre the chart on its reported position. Your group stays selected. Press **[** to go back. Once the message fades, the same fix is available in **COMMS**.

Open **COMMS** to [search radio traffic](2026-11-29-chart-navigation.md#read-the-radio-log). Scroll to hold a page while the watch continues. **Locate** centres the chart on the recorded position and keeps your selection. Click an underlined time to [replay the call](2026-12-17-radio-replay.png) on the chart. **Esc** returns to the same page and clock setting. **Latest** returns to live reports with all filters cleared.

When reports stop, the chart shows the age of the last report. Select a contact to check whether the plot is a last bearing, a last position or an estimate based on its previous movement.

Right-click a ship or submarine and choose **Repair priority**. **Balanced** splits work across damaged systems. Pick a system to repair it first. Crews contain fires and flooding before repairs begin. The data display shows progress, and the crew resumes work on the other systems once the priority system reaches 85%.

## Controls

These are the default controls. Press **H** to see the bindings for the layout in use.

**Time**

| Keys | What it does |
|---|---|
| Space | Pause or resume |
| Shift+T | Set, change or clear a pause timer |
| 1–4 in Classic | 1×, 2×, 4× or 8× |
| 1–6 in Normal | 1×, 2×, 5×, 10×, 30× or 60× |

Choose **Set pause timer** from the speed menu or press **Shift+T** in either keyboard layout. Enter whole minutes or use minutes and seconds, such as `0:30` or `7:35`. The [timer](2026-12-17-pause-timer.png) shows the time the watch will stop. Setting it leaves a paused game paused.

The countdown appears on **Pause** or **Resume**, including in full-screen 3D. It uses game time and survives a save. Speed changes leave the deadline in place. At **00:00** the watch stops once. Resume when ready.

**Chart**

| Keys | What it does |
|---|---|
| Left-click | Hook a platform or contact. Shift-click adds a friendly platform to the group |
| Left-drag | Box-select friendly platforms and preview the count. Shift adds to your group. Esc cancels |
| Alt-click | Choose one symbol or one ship in a group. Hold Shift to change an existing selection |
| Ctrl-click | List nearby symbols. With Classic keys on, zoom in at the pointer |
| Ctrl-drag | Zoom into a rectangle on either keyboard layout |
| Shift+B | Drag or click twice to measure. Shift-click adds a leg. Backspace removes a point. Esc or right-click puts the ruler away |
| Right-click | Water: transit there. Own platform: orders. Hostile: attack. Unknown: investigate. Inbound weapon: intercept |
| Shift+right-click | Add a waypoint on open water. On a contact, open the menu for weapons, salvos, investigation or cancel fire |
| Right-drag, arrows | Pan |
| Wheel, + / - | Zoom |
| Home / C / F | Fit force / centre / follow |
| Shift+Z / Z | Save the chart position and zoom / cycle through saved views |
| [ / ] | Previous / next chart view |
| W | Plot a route. Shift-click each turn, then click the destination |
| Click or drag a boxed + on the selected route | Insert a turn and preview the arrival time. Right-click a waypoint to insert a turn on a short leg |
| Drag a waypoint or patrol corner | Move it and review the revised leg. Esc cancels the edit |
| Shift+W | Patrol area: click two opposite corners |
| S | Return to station after a task or refuelling |
| N / Shift+N | Next / previous priority contact |
| , / . | Previous / next friendly platform, including in full-screen 3D |
| B | Range circle from the hooked platform |
| Tab | NTDS or graphic symbols |
| Shift+V / K / I | Velocity leaders / track numbers / tags |
| F2 / F4 / F5 / F6 | Symbol key / sensor rings / trails / relief |
| Shift+F4 | Sensor coverage shading (dark beyond your sensors) |
| L | Hooked aircraft return to deck |
| Shift+L | Radar coverage on the regional map |
| Ctrl+L / S | Lat-long readout / scale |

**3D view**

| Keys | What it does |
|---|---|
| Double-click a friendly hull | Select it on the chart |
| Drag in Tether | Orbit the selected platform. Escape or right-click cancels a turn |
| Angle ▾ in Tether | Jump to a side, ahead, astern or overhead. Previous angle returns to your framing and zoom |
| Wheel / middle-click | Zoom / reset the current camera |
| Drag the divider below the command keys | Resize the panes. Double-click to reset |
| G | Swap the chart and the 3D view |
| Shift+G | Expand the chart or return to the previous split. The clock opens messages |
| F10 | Full-screen 3D. Use Prev and Next to change subject, Find to search the roster and the clock to open messages. Choose speed or pause at bottom right |
| Shift+H | Hide or show the full-screen 3D controls |
| T | Cycle cameras |
| F9 / F11 / F12 / F8 | Tether / fly-by / action / detached |

**Command**

| Keys | What it does |
|---|---|
| O | Sailing Orders, ship routes, arrival times and station assignments |
| J | Fleet Operations: task groups and fleet orders |
| D / V | Radar countermeasures / evasive manoeuvre |
| X | Engage inbound weapons with interceptors (manual missile defence) |
| Groups ▾ · Ctrl+1..9 / Alt+1..9 | Save / recall a fleet selection group |
| Shift+E / Shift+R | Weapon control / weapon ranges by role |
| R / P / E | Radar / active sonar / emission control |
| Shift+F | Find friendly unit by name, class or #number |
| A | Status boards: orders, task group, track file, comms |
| F3 | Air operations |
| F1 | [Current orders and progress](2026-12-17-mission-status.png) during play, or the report and replay from the final chart |
| F7 | Reference for the selected platform or inspected contact |
| Ctrl+K | Actions, a searchable list of every command |
| M / Ctrl+E | Missions / scenario editor |
| Ctrl+F10 | Restart the mission (while it runs, asks first and autosaves it) |
| Ctrl+Shift+S / L | Quicksave / quickload |
| Ctrl+Shift+O | Saved engagements and autosaves |
| Ctrl+M | Sound on or off |
| H | Show the current key commands. In a short window use the wheel or Page Up and Page Down. Press Esc or click to close |

**Menus.** Right-click menus carry the same commands and more.

- **Your own platform:** the tasks (plot route, assign patrol area, **Return to station**, **Return to deck** for aircraft, **Flight deck**, **Ready alert**, and **Formation** with air defence screen, ASW screen, transit, screen, column, abreast and break); **Navigation** (speed, with patrol, transit and dash for aircraft; course; altitude or depth; snorkel; submarine communications; auto-return to station; clear route); **Sensors** (radar, sonar, dipping sonar, towed array, sonobuoys); **EMCON**; **Weapons state** (free, tight, hold); **Defence** (chaff, flares, acoustic decoy, evade, run away, resume plan, interceptor policy, automatic or manual countermeasures, engage inbound weapons); and **View & status**.
- **A contact:** **Attack track N**, **Identify contact**, a ready **Fire N × weapon**, **Group attack** with two or more ships hooked, **Weapon selection** (attack with a chosen weapon, engage with a finite salvo, weapon control, cancel queued fire), **Designate** (hostile, neutral, friendly or unknown) and **Air strike** against a surface or shore target. A held contact also offers aircraft from the nearest deck: fighters to intercept a hostile aircraft, a strike, or a look at something unidentified. A deck's menu offers **Air tasking**: CAP over a point, search an area, ASW search.
- **An inbound weapon:** engage it with interceptors, evade, or open the defence commands.
- **The chart with nothing hooked:** symbols and symbol controls, **Filters** (hostile, allied, neutral and unknown contacts, routes, range grid), **Chart marks** (a labelled mark, a range circle fixed on the point, a corridor between two points; they are saved with the engagement), map layers, sound (crew voice, ambient sea and machinery), **Gameplay** (the presets, each option, **Classic keys** and the interface size), the **Battle assessment** board, and every screen.
- **The 3D view:** a right-click opens the hooked platform's orders, or a contact's attack and investigate menu when it is on a contact.

**Listening for submarines.** Select an aircraft carrying sonobuoys over water. Choose **BUOY** or **Orders → Sensors → Drop sonobuoy**. Hover over a buoy ring to see its listening depth and time remaining. A single passive report gives a bearing. Separated listeners can give you a position when the bearings cross.

**Using active sonar.** The **SONAR** button or **P** with the default keys changes the setting. **PING PENDING** means the unit has yet to transmit. For a helicopter, choose **Orders → Sensors → Deploy dipping sonar**. For a ship with a stowed tow, choose **ASW search** in the same menu. **F4** shows estimated reach and blind sectors. A quiet target or a temperature layer can shorten the range. A ping can give you a range and reveal your position to other listeners.

**3D quality.** In **Options → 3D quality**, **Automatic** starts at full detail. After sustained slow frames it first drops edge smoothing and keeps full resolution. If that is not enough, or play is very slow, it drops to the Performance picture. It restores detail for inspection on pause and returns to the previous setting on resume. **Full detail** keeps smooth edges and shadows in large views. Even in the small pane, the selected ship or submarine shows soft shading where surfaces meet. **Performance** skips the extra lighting and edge smoothing. It halves the width and height of the 3D render target in large views. Small panes keep every pixel. The chart, text and controls stay sharp. The setting is saved on this device and applies across missions.

**Ship groups.** At wide zoom, a badge such as **×10** represents nearby ships in formation. White brackets mean all members are selected. [Amber brackets and a short bar](2026-12-17-partial-group.png) mean some are selected. Hover for the count. If you selected just one member, the card also names it. **Shift-click** adds the rest or removes a fully selected group.

**Finding a unit.** **Shift+F** opens the Task Group search. Enter part of a callsign or class, or type a chart number like `#8` or `#0008`. Choose **In flight**, **Submarines** or another filter to narrow the results. **Rescue** shows ships waiting for a pickup and aircraft on the job. Press **Enter** to select a unique result or exact callsign, then **Enter** again to center the chart. **Select listed** replaces the selection with all matches. With more than 20 selected, the chart omits automatic previews and the data display summarizes the group. **Details** still lists every unit. Select one unit and open **Readiness** to see its status bars. **Previous** and **Next** page through the details of a large selection without changing who receives an order.

**Editing a course.** Select one ship and drag a boxed **+** to add a turn. The old leg fades while the new course appears in blue dashes. You can also click the **+**, then click the new position. To edit a short leg, right-click its destination and choose **Insert waypoint before this one**. On a patrol, right-click the preceding corner and choose **Add corner after this one**. **Esc** cancels. A patrol needs at least three corners. Choose **Clear patrol** to end it.

**Group courses.** With a group selected, point at water to see how many can take a course. **Right-click** to send the order. **Shift+right-click** adds a leg. Press **W** to [preview a route and see why a platform will stay on task](2026-11-29-chart-navigation.md#give-a-group-a-course).

**Saved groups.** Select the lead ship first. Shift-click to add other platforms, then open **Groups** and choose an empty slot. Click its number on the command strip to recall and centre it. The strip highlights matching groups and keeps room for the active order or measurement. Hover over a short prompt for the full instructions. **Groups** always lists all nine slots, including any hidden at larger interface sizes. Use the same menu to replace or clear a group. Clearing a slot leaves your selection and orders alone.

**Ctrl+1** through **Ctrl+9** save a group and **Alt+1** through **Alt+9** recall it. If your browser reserves these shortcuts, use **Groups**. Recalling a group keeps the original order, skips unavailable members and includes a landed flight when it returns to the air. Saved engagements keep the groups.

**Classic keys.** **Classic keys** in the Gameplay menu (off by default, and remembered) puts a late-1990s key layout in front of the default one: **P** pauses, **T** steps the time scale, **Tab** hooks the next own platform, **B** or **L** sends hooked aircraft home, **E** arms an engage cursor, **R** and **Shift+C** set radar and emission control, the number row **1** to **9** recalls the groups saved with **Ctrl+1** to **9**, **Space** hooks the platform heard last on the radio, **Shift+1** to **3** set a third, two thirds or all of each platform's top speed, **Shift+7** to **9** set aircraft low, cruise or high and boats periscope, patrol or deep, and **Ctrl+click** or **Ctrl+right-click** zooms the chart in or out on the point. Every other key keeps its default meaning. What the layout takes those keys from (the number-key time scales, the range circle, active sonar, the camera cycle, the symbol style) stays in the right-click menus and Actions, and **H** lists the layout in use.

**Gameplay presets.** **NORMAL** has the full time ladder to 60x, automatic missile defence and ships that attack only when ordered. **CLASSIC** has an 8x ceiling, missile defence on your orders (**X**), attacks on orders, submarine communication windows, and crew voice and ambient sound on. **OPTIONS** sets each rule on its own. A saved engagement keeps the rules it was saved under.

Two crew switches in **Options** start off in both presets. **Aircraft initiative** lets an idle flight act on an identified hostile in its own current picture. It leaves assigned flights, routes and returns alone. Cancel Fire pauses initiative for that sortie. **Automatic towed arrays** lets crews handle their arrays at low speed. A manual recovery keeps that array stowed until you order a new search or turn the option off and on. Turning the option off preserves searches you started yourself.

**Assume fast aircraft hostile** also starts off. An unidentified aircraft held above 500 knots for 25 seconds, heading for one of your ships or bases, is marked hostile and reads **ASSUMED HOSTILE** in its data. A right-click attacks it as usual and alert fighters launch. Your crews do not fire on it by themselves, ships on Weapons Tight refuse it, and a patrol goes to look at it first. A sighting, a radar match or a launch settles the question. If you know better, choose **Designate → Unknown** and the rule leaves that contact alone. The speed comes from your plot, so a poor track or a fast civil flight can be marked by mistake.

**Browser profiles.** A first visit starts in Classic with crew voice on. Your gameplay, sound and display choices and saved engagements stay in that browser profile. Clearing site data removes them.

**Saves.** Press **Ctrl+Shift+O** to browse saved engagements. You can close the list while it checks your files. Load and Delete become available when the check finishes. The battle is autosaved every ten minutes of simulated time and the newest five autosaves are kept. A restored engagement opens paused, with the chart view, selection and 3D camera it was saved with. Leaving or restarting a running engagement asks first, and leaving, restarting, loading over or closing the game window autosaves it, so Saved Engagements can bring it back. A browser cannot save as its tab closes, so the page asks first. If that write fails, the game keeps your current engagement unless you choose **Leave unsaved**. A failed periodic save shows a message on the chart. Check storage and use **Ctrl+Shift+S** to try a quicksave.

### Air Operations and the deck

The [**AIR** display](2026-11-29-chart-navigation.md#follow-deck-activity) shows missions, alert orders, launch queues, inbound flights, final approaches and turnaround work. Click a row to select its aircraft or base. Right-click to center the chart and keep your current selection. The arrows and mouse wheel change pages.

Open **Air Operations** with **F3**. Choose [**Schedule**](2026-11-29-chart-navigation.md#find-a-flight-and-pause-on-its-report) to find a flight from launch through turnaround. Select an airborne aircraft to check its fuel, follow it in 3D or choose **Pause on RTB call**. The clock stops when that aircraft actually starts back. Use **Shift+F3** for the schedule, or **Shift-click** a flight row in **AIR** to open that aircraft and keep your ship selection. Right-click a friendly aircraft on the chart to watch its next report.

The launch board shows deck condition and extra cycle time. Rough water affects ship decks. Rain, low visibility and darkness also affect airfields. The board estimates the last departure of the selected group, including the queue. A launch, approach or turnaround keeps the conditions it started under.

Fire or a badly damaged deck can close flight operations. Departures and turnaround work pause. An aircraft on approach goes around and diverts when possible. If its only landing site is temporarily closed, **Return & Hold** keeps it nearby while it waits. It still burns fuel. A ship can give **Flight Deck** priority in the repair menu. These timings and damage rules are estimates for play.

If no landing site is available and there is nowhere to hold, **Return off map** in **F3** sends a flight toward the nearest chart edge. A compatible site opening before exit can take the flight. After exit, the aircraft is unavailable for the rest of the mission.

On **Airlift**, select **Cargo to**, a loaded transport and a friendly destination. Choose **Dispatch**. Check the callsign, crates and estimated time first. The flight reserves parking at once and moves to that base on landing. If the aircraft diverts, the cargo stays aboard. Dispatch it again after turnaround.

Each transport starts with a fixed load.

| Service crates | Aircraft |
| ---: | --- |
| 6 | C-5M |
| 4 | C-17A, C-141B |
| 3 | C-130H, LC-130H, C-130J-30, KC-130J, HC-130J, CH-53K, MH-53E |
| 2 | C-9B, C-27J, CH-46D, C-40A, CMV-22B, CV-22B, MV-22B |
| 1 | C-2A, HC-144B, HH-3F, HH-60W, HH-65A, MH-60T, MH-65E |

These are game values. A delivery spends the load once. Each crate shortens one subsequent non-transport turnaround at the receiving base by 25%. A base's delivery total still counts after crates are used.

Press **F7** and type a class, a Fleet Builder ship name or a hull number. Try [`USS Nevada`](2026-12-17-ship-lookup.png), `DDG-79`, `F35` or `Air Force F15EX`. Names take priority over mentions in other descriptions. Press **Enter** to move into the list and use the arrow keys. **Ordnance** also understands designations such as `AIM120`. The ship register spans each class’s history. It does not indicate which ships are at sea or available in a particular year.

In **F7**, select a platform and choose **Compare**. Type the second name or click another row. Try **Profile** with [Ohio and Los Angeles](2026-12-17-compare-boats.png), or **Plan** with [F-35A and F-35C](2026-12-17-compare-wings.png). Drag either view to turn both. The wheel zooms both together. The scale bars use each class’s listed length, so the comparison is approximate. Clear **Same scale** to fit each model independently. **Unpin** returns to the selected entry and its fit.

Aircraft fill the width of the display in **Front** and **Profile**. Try **Front** with the MQ-25 and MQ-4C to see the difference between a carrier tanker’s refuelling pod and the Triton’s high engine. In **Plan** compare the Fire Scout’s four blades to the Skeldar’s two. With **Same scale** on, both the wings and the rotors show how much space an aircraft takes up.

[Compare the KJ-500 and Y-8Q](2026-12-17-patrol-profiles.png) in **Plan**, then switch to **Profile**. Pin the **KJ-500** and search for `Y8Q` to try it. Both have a high wing and four engines. The KJ-500 has a fixed disc above the wing, while the Y-8Q has a long boom in the tail. Switch to **Front** and compare either aircraft with the low-wing Il-38N.

[Compare the SH-3H and SH-60K](2026-12-17-shipboard-helicopters.png) to see the difference between the Sea King’s twin floats and the patrol helicopter’s shallow belly. In **Plan**, pin the Ka-27PL from 1990 and search for `Ka31`. The stacked rotors leave an unobstructed view of the twin fins.

In F7, search for `Z18` and compare the two results in **Profile**. The Z-18F’s dome sits under the nose and the Z-18J’s folded panel sits below the rear ramp. The smaller Z-9C has a circular fan inside its tail fin.

To find an aircraft, press **F7** and search for `evacuate 1990`, `evacuate 2027`, `crates` or `sea rescue`. The flight options below the model show each unarmed transport’s capacity in the game.

For passengers, select the departure airfield and open **F3 → Airlift → Evacuate to**. Pick another friendly airfield. Check the aircraft, destination and group size, then choose **Evacuate**. The board reserves seats and parking immediately. Only the people who land at a different field count. A flight that turns back puts its group back on the waiting list. Crates stay with the aircraft until a cargo delivery, and an empty transport can still take people.

Each flight moves one group. The game uses groups of up to 40 on the C-5M, 32 on the C-17A, 22 on the C-141B, 20 on the C-9B or C-40A, 18 on the C-9A, C-130H or C-130J-30, 12 on the C-27J or LC-130H, and 6 on the C-37A or C-37B. **Shift+F → Rescue** finds fields with people waiting and flights carrying them.

[Right-click a friendly ship with people waiting](2026-12-17-quick-rescue.png). The first **Rescue** command sends the named flight straight away and leaves the clock alone. The minutes estimate covers launch, pickup and the flight home. For another crew, open **Rescue options**. The chart lists the five quickest available combinations of base and aircraft type. **Plan rescue in F3** opens the board for the suggested crew and ship without committing a flight.

On [**Rescue**](2026-12-14-rescue.png), select the ship that needs help. The board shows how many people still need a flight, how many have one on the way and how many have landed. Review the aircraft and round-trip estimate, then choose **Rescue** to send it. The aircraft follows the moving ship, waits clear if another pickup is in progress, then brings the group home. Check **Flight History** for the pickup and the safe landing.

During a pickup, select the aircraft and choose **Tether**. On a ship with a marked deck, the view widens to show both aircraft and landing spot. Choose [**Hoist**](2026-12-14-hoist.png) to follow the basket. Drag to look around, use the wheel to zoom and middle-click to reset. Choose **Orbit** to return to your earlier view. The camera returns automatically when the last passenger boards.

**Return & Land** cancels a pickup before boarding. After boarding you can divert to another compatible deck or field. Only a safe landing counts. Losing the ship after boarding does not undo the pickup. Losing the aircraft before touchdown earns no credit. Rescue flights can also fly after delivering their cargo.

| People per flight in the game | Aircraft |
| ---: | --- |
| 2 | HH-65A, MH-65E |
| 4 | MH-60T, HH-60W |
| 5 | HH-3F |
| 6 | CH-46D, CV-22B, MV-22B, CMV-22B |
| 8 | CH-53K, MH-53E |

On **Rearm**, choose a role and a quantity. The rows marked **NEXT** show which ready aircraft will change. Check the completion time and how much stock goes into or comes back from the group. Rearming takes half a normal turnaround by default. A closed deck pauses the work.

Each role uses only part or all of the aircraft’s original mission loadout. **Standard** restores that loadout. The next landing keeps the chosen role. A shortage refuses the whole group, and aircraft needed for a queued launch keep their assignment. The computer can use the same order when supplies become available for an empty aircraft.

## After-action review

Choose **Chart Replay** in the report to see the positions and reports available to you at the time. Press **Space** to play or pause. Step with **Left** and **Right** or go to the opening and last plots with **Home** and **End**. Drag the slider to scrub, use the wheel to zoom and drag the chart to pan. **Fit** shows the whole route. **Esc** returns to the report. New saves keep the earlier plots and reports with the engagement. A save made before this feature starts its recording when loaded. Long missions retain the opening and progressively space out the samples.

![Northern Passage replay showing the reported positions, latest crew message and time slider](2026-12-11-chart-replay.png)

## Missions

The [mission list](../README.md#missions) is in the README. Choose **Operations** for the two eras, **Training** for guided missions, **Battles** for the battle planner and the battles you have saved from it, or **My Missions** for everything you have built. Search by name or theatre and filter by year and difficulty. **Reset** restores the full list.

**[Broken Signal](2026-12-17-broken-signal.png)** is a search and rescue exercise off Guam. Select Andersen, open **F3** and launch the HC-130J. Once King 71 clears the runway, send it to **First Report**. Read the second bearing in **New orders** and use **Locate** to plot the next leg. Choose the nearer rescue helicopter when the ship calls in. You have 75 simulated minutes to bring four people to safety and land King 71. Finish within 45 for full pace credit.

The **Campaigns** shelf takes the operations in order as campaigns: **Northern Flank, September 1990**, **Four Crises, 2027**, **Pacific Lifeline, September 2027** and **Arctic Service, May 2027**. An operation opens when the one before it has been won at 60% effectiveness or better. Each operation starts fresh by default. Turn on **Carry losses** on the Campaigns shelf to keep lost ships out of later operations and retain hull or system condition at 50% or below. This applies only when the same named ship returns in the same campaign. Spruance returns in Carrier Watch, Jack H. Lucas in Taiwan Strait, and Ohio and Blue Ridge in Crossdeck at Dusk. The roster appears in the briefing. Aircraft, stocks and orders start fresh.

The most recent qualifying campaign victory sets the returning force. A loss or a win under 60% leaves it alone. Replay a step with carryover on to replace its result for returning ships. The log still keeps your best score. The Northern Flank shortcut uses your campaign setting. The Operations shelf always starts fresh and can unlock later steps without changing the returning force. A saved engagement and its restart keep the roster you accepted.

**Arctic Service** opens off Jan Mayen with [**Ice Edge Relay**](2026-12-14-healy.png). In **F3 → Airlift**, send Healy’s Jayhawk to Storis with one crate. Watch the visiting aircraft land on the bow. While it turns around, follow the change to Ice Station. Launch the rescue from Storis. The four people from Bertholf count when they land.

In **Svalbard Soundings**, select [Alvin](2026-12-14-alvin.png) and open [**Sailing Orders**](2026-12-14-sampling.png) with **O**. Dispatch to Bottle Cast and choose **Set 60 m**. Enable station pauses to catch the end of the first sample. Then choose the 200 m task and **Set 200 m**. Keep Alvin in the circle and within 3 m of each depth. Send Atlantis to Recovery and use **F3 → Rescue** to fly the HH-60W from Svalbard Airport when Polar Star calls. These are fictional training flights, and the two sampling depths are game settings.

**Pacific Lifeline** has three unarmed timed exercises. In the first two, open **F3 → Airlift** to send loaded transports. Plot the submarine to the named circle and watch for a revised gate. The other team sails and flies its own course. Its finish can end the exercise before the time limit. In **After the Squall**, choose **F3 → Rescue**. Bertholf can send two helicopters for the six people on Pecos. Wasp’s King Stallion can pick up all eight on Alan Shepard. Keep a crew ready at Andersen for Choctaw County’s call. Plot Mercy to South Roads while the aircraft are away.

All three missions award up to 20 points for **Pace** in place of enemy losses. Finish by the time in the operation plan for full points. Credit then falls steadily to zero at the deadline.

During the watch, [**A → Assessment**](2026-12-17-assessment.png) shows current tasks and risks alongside provisional points for tasks, your own force and bonuses. A submarine out of contact counts at its last report unless its loss is witnessed. Enemy losses on the board are those confirmed to your command. The debrief accounts for attrition or pace, conduct and other adjustments. When you load an older save without a separate record of confirmed losses, the board starts with the next report. Earlier results still count at debrief.

Every mission ends with a **mission effectiveness** from 0 to 100%. In a combat operation the task is worth 60 (nothing on a defeat), the force you kept 20 and the enemy's losses 20, with up to 10 more for bonus tasks unless the mission was lost. Conduct is charged against that: each hit your weapons land on a neutral (a civilian incident, listed in the debrief's figures) or on your own force costs 10 whatever the damage, each neutral vessel they sink 25 more, pro rata for damage, and rounds spent far beyond what their targets were worth up to 10. A formation escort more than 1.5 nm off her station leaves a hole in the screen, and the share of the mission the screen was short costs up to 20. A mission won without an order that put the force to work (emission, rules of engagement and automation switches do not count), where there was an enemy at sea, earns only a quarter of the task. Aircraft losses cost twice their usual platform value in the **Force** term, which stays between 0 and 20. Only new damage counts against a returning ship. The commander's log keeps each mission's best result.

### Create a battle

1. Select **Battles → New Battle** or **Battle Plans** in the editor. Choose Fleet action, Flagship duel, Breakthrough or Hold out. In Breakthrough, take BLUE 01 to Passage, 80 nm away, within four to six hours. In Hold out, keep BLUE 01 afloat for 15 to 120 minutes after your first fix on a hostile surface ship.
2. Name the mission or leave the field blank for an automatic title. Choose each side’s fleet, the period, region, weather and UTC start time. Keep the same seed to reuse the roster or choose **Reroll**. Both forces appear in the authoring preview.
3. **Edit Draft** opens an unsaved copy. **Save & Play** writes a new mission and opens its briefing. A saved battle is listed on **Battles** and in **My Missions**. Copies with the same title are numbered in **My Missions** and in the editor’s **Open** menu. To start with an existing operation, select **Edit Copy** on the desk. **Undo** can bring back the previous draft.
4. In the editor, use **Weather & Time** for cloud, rain, snow, drift ice, visibility, wind and local sunlight. For a timed hold, choose a duration in seconds. Select a named research craft to require a water sample at 60 or 200 m. Sampling requires an uncontested hold. A contested hold needs the chosen lead over the other side. A tie freezes earned time. Losing control or leaving the area clears it.
5. Choose **Radio** to write a message for the player. Set the delay in seconds from mission start or choose a task that triggers the message when completed. Use an intermediate task for follow-up instructions, since messages stop when the mission ends. Save the draft to keep the messages.

For a task assigned to named units, check the required count against that list. Scheduled arrivals can take part. Contested stations count surface ships and aircraft, and each unit counts once.

![Building a battle from the mission desk](battle-planner.png)

### Sailing Orders

**Sail** or **O** pauses the watch. Select a surface ship or research craft to see its route and speed. A solid course shows the current plan. The dashed course previews the new route to a mission station. **Dispatch** replaces the selected ship’s route and releases it from formation. Use **Locate** to return to the ship on the chart. Closing the board restores the clock.

Arrival times assume ordered speed, so allow time for acceleration, turns and the final stop. For a mission with station tasks you can ask the game to pause each time one is complete. This setting stays with your saved watch. Opening Sailing Orders cancels unfinished chart commands and keeps the route you already plotted.

### Build a custom fleet

Open the [Scenario Editor](2026-12-14-editor.png) with **Ctrl+E**, then choose [**Fleet Builder**](2026-12-14-fleet-builder.png). Choose **Set fleet size** for 14, 100, 300 or 1,000 hulls, then adjust either side. Both sides share **1,000 authored units**, including reinforcements. Each can have up to ten carriers within the surface total and up to 48 submarines. Embarked aircraft use the host’s hangar capacity. A thousand hulls can put several thousand units into play. At this size the clock may run below the requested speed, especially on a busy watch or in a browser.

The editor shows a mission’s own seafloor and land relief where regional data is available. Move the pointer to read its coordinates below the chart. With no geographic anchor you see distances from the chart origin in nautical miles. Right-drag to pan, use the wheel or **−** and **+** to zoom, and press **Fit** to restore the mission’s original framing. The box marks its opening extent. A dashed line shows a patrol route and **(P)** marks a protected unit.

Choose **Coast** and click three or more points to trace an island. **Finish** closes it. Click inside a closed island to select it again. **Undo Point** removes the last vertex and **Delete** removes the selected island. Use **Ctrl+Z** and **Ctrl+Y** to step back and forward without losing your place on the chart. A label change keeps the island's original ID.

Choose **Mines** and click two corners to lay a minefield. Set the kind, the side that laid it, the rows and columns (up to 100 mines a field, 300 a mission) and the depth. **Reported to the other side** marks the box as a danger area on their chart. The editor draws the grid. When the mission starts, each mine is scattered about its own place in it, so no two seeds leave the same gaps.

In the unit inspector, **Protect** makes a loss end the mission immediately. The editor checks every unconditional protection list. An imported rule that depends on an earlier task or a particular cause stays separate. Use **Undo** and **Redo** for protection changes, chart width, the victory setting or a text field. Typing a name or briefing counts as one edit until you leave that field.

Select [**Choose Classes**](2026-12-14-fleet-classes.png) on either side to reserve hulls. For example, set BLUE to eight submarines, search for **Ohio**, and enter **3**. The builder assigns three Ohio-class boats and fills the five remaining places automatically. **Fill** gives every unused place in that category to the selected class. Automatic picks can include classes you have already chosen.

Search by class, country, type or a historical ship name. Enter opens the matching list, then Enter again adds one hull. **Apply Classes** keeps the choices. **Escape** cancels the edit. Both eras keep their own drafts. If a smaller preset no longer fits, reduce quantities or use **Clear All** in that side’s picker. **Reload Settings** restores the original choices from an open builder mission. The chart keeps your later edits until you generate another fleet.

**Use U.S. ship names** starts on for new fleets. It draws from the history of each class, including retired ships. Extra hulls use a class name and an exercise number. Clear the box to use BLUE 01, BLUE 02 and so on. The choice leaves the seed, stations and aircraft counts alone. Select a U.S. ship on the chart and open **Names** next to its callsign to choose another available name. Ships reserved for later arrivals count as taken. You can always type a custom callsign.

When one side has more than 48 surface ships the builder divides them into independent groups of up to ten. The chart expands to include the outer stations. On a crowded chart, a stack marked **×10** stands for ten nearby ships. Click the stack to select its group, Shift-click to add or remove a group, double-click to zoom in, or Alt-click to pick an individual ship on either keyboard layout. **Fleet Operations** (**J**) lists each group and independent boat. The chart shows ships individually again when you zoom in or a group spreads out.

Set **Place / clone quantity** to place or clone several units with one click. The editor checks the whole batch before adding it, and one **Undo** removes it. In **Unit Roster**, search by callsign, class, side or arrival time, then inspect a row to edit that unit on the chart. Renaming a unit updates its linked objectives, home assignments and formation references.

Select an individual unit to edit its opening ammunition, empty its magazines or restore its **Standard fit**. **Save and Play** opens your mission at its briefing.

A flight assigned to a home ship or airfield reserves its place even if it arrives later. The default air wing uses the remaining spaces. In a mission with alternative arrivals the editor checks the largest possible group for each host. In play, the active wave reserves space until it arrives or is canceled.

To build your own support fleet, search the modern palette for **San Antonio**, **Mercy**, **Greyhound** or **HC-130J**. The aircraft’s home selector shows free berths on compatible ships and airfields available by its arrival time. Click an aircraft beside its host on the editor chart to inspect it. Dragging a ship in **Move** mode takes one undo step. For a reach or hold task, enter an **Area name on chart** and use **Area** to place it. The name follows the objective onto the command chart.

## Platforms to try in the editor

Use **Build a Fleet / Edit Mission** to add **Ohio**, **Seawolf** and **Los Angeles** submarines for submerged transits and patrols. Switch the palette to 1990 for **Sturgeon**, the original period Los Angeles entry or the research craft **USS Dolphin** and **NR-1**. Select a friendly submerged boat in **Tether** view to follow it underwater. **Surface** takes the observer back above the water. Ohio, Seawolf, Sturgeon and the modern Los Angeles share an unarmed game movement model.

For a moving flight deck, try **Wasp** with its starting detachment of King Stallions and Ospreys. **Whidbey Island**, **Harpers Ferry**, **Independence** and **Zumwalt** have two open places each. **Freedom** has one. These six ships are unarmed in the game. The Zumwalt entry appears under training ships for flight deck exercises. Their visiting flight capacity is a gameplay estimate.

For a land-based air watch in the **2027** editor, give a shore air station an [**E-3 Sentry**](2026-12-17-air-force.png) and a pair of **F-15EX Eagle II** or **F-35A Lightning II** fighters. Use **F3** to launch and recover them. In **F7** compare the A's short wing and refuelling door with the B's lift-fan cover and the C's wide folding wing. The E-3, F-15EX and F-35A all need a runway.

For a short takeoff and vertical landing, open **Carrier Qualification** and select **USS America**. Send the Marine Corps [**F-35B**](2026-12-17-lightning.png) up with **F3**. Follow the flight with **Shift+F3**. Watch the fan door behind the cockpit as the aircraft rolls and the nozzle turns. The door closes in flight and opens on the way back to the deck. British and Japanese F-35Bs have their own markings and loads in the editor.

Select a shore air station and scroll to [**Air wing**](2026-12-17-air-wing.png). In 2027, **USAF watch → Add 6** gives you one E-3, two F-15EXs, two F-35As and one KC-46A. Check the preview for maritime patrol, rescue and 1990 groups. Adding a group takes one edit. If it needs more places than the field has free, the button stays disabled.

To add a single aircraft, type a name, nation or role and press **Enter**. For example, try `p8a` or `air force sentry`. If several match, pick one in **Add aircraft**. Adjust each type’s count beside its name.

The Air Force C-5M, C-17A and C-130J-30 transports, KC-135R and KC-46A tankers and Navy C-40A operate from runways. The Navy CMV-22B can also use helicopter decks, including the Lewis B. Puller sea base, Blue Ridge command ship, Spearhead fast transport, Lewis and Clark dry cargo ship and John Lewis fleet oiler.

For an evacuation, place two friendly airfields. Select the departure field, set **Awaiting evacuation** and assign a transport. Choose **Evacuate by air**, then set **People to evacuate**. The task counts people from the selected departure field or faction, including those who land at an alternate field.

To build a rescue, select a friendly surface ship and set **Awaiting rescue**. Assign a rescue aircraft at another friendly base. Add a **Rescue people at sea** task and set **People to rescue**. Count everyone on your side or choose the ship they leave. Each task counts people who land after it opens.

The [**Legend** cutter](2026-12-14-cutter.png) starts with an MH-65E and room for a second small helicopter. **Henry J. Kaiser** has one open spot and **Supply** has two. Use **On deck** on each to see arrivals.

For 1990 evacuation flights, use the Air Force **C-9A Nightingale** or the Navy **C-9B Skytrain II**. The Skytrain can also deliver cargo. In a modern mission the Air Force **C-37A Gulfstream V** and Navy **C-37B Gulfstream 550** can shuttle small groups. All four need a runway.

In the **1990** palette, add a shore air station and select **Add aircraft** for the C-130H Hercules, C-141B Starlifter or KC-10A Extender. The first two carry cargo. The KC-10A serves as a tanker. The CH-46D Sea Knight and HH-3F Pelican can deliver cargo or pick up survivors. Both helicopters can also operate from a deck with at least four places.

For a Coast Guard exercise, place **Polar Star** with an MH-65E or **Healy** with an MH-60T. **Storis** starts with its single forward pad free for a visitor. In the 1990 palette the **Polar** class offers **Polar Star** and **Polar Sea** with an HH-65A. Open **Air Operations** with **F3** to send a helicopter carrying supplies or to collect people from a ship that needs help. These are unarmed support ships. For a polar view open **Weather & Time**. Try **Drift ice** at 80% and **Snowfall** at 40%. Both controls start at zero. They affect the 3D picture only. Set visibility separately. Ships still handle as they would in open water.

The ski-equipped Air National Guard LC-130H Hercules and Coast Guard C-27J Spartan fly cargo from modern runways. The Marine Corps KC-130J, Air Force HC-130J Combat King II and Coast Guard HC-144B Ocean Sentry carry cargo between shore stations. For ship deliveries, the CH-53K King Stallion needs a deck rated for at least four aircraft in the game, even when flying alone. The MV-22B, CV-22B and MH-53E also need a large deck. The Air Force HH-60W Jolly Green II and Coast Guard MH-60T Jayhawk and MH-65E Dolphin can deliver to smaller decks with an open spot.

In the modern editor, pair **R/V Atlantis** with **HOV Alvin**. The 1990 equivalents are the **Pigeon** rescue tender and **Mystic**. Place both units in the water and plot their routes separately. Set a depth for the submersible, then use **Full** and **Tether** to follow it underwater. The work lights follow the model when it turns. On the tender, choose **On deck → Astern** to see the A-frame or the open well between the hulls.

Every platform and weapon has a recognition model in the Reference viewer (**F7**). The catalogue counts, what the simulation models and what it leaves out are in the [README](../README.md#what-is-modelled). Public identities and fits are recorded in [DATA_SOURCES.md](../DATA_SOURCES.md), the [2027 theatres ledger](THEATRES_2027.md) and the [1990 ledger](COLD_WAR_1990.md). Performance values, signatures, magazines and hit probabilities are game estimates.

## Where to go next

- [README](../README.md): what the game is, the mission list and what is modelled.
- [DEVELOPING.md](../DEVELOPING.md): how the code is laid out, how to run the tests and suites, and what to check before calling a change done.
- [CHANGELOG.md](../CHANGELOG.md): what changed, most recent first.
- [DATA_SOURCES.md](../DATA_SOURCES.md) and [assets/README.md](../assets/README.md): where the catalogue's data and the art come from.
