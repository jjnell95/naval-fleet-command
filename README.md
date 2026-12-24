<div align="center">

<a href="https://jjnell95.github.io/naval-fleet-command/"><img src="docs/social-preview.jpg" alt="Naval Fleet Command. The sea is quiet. The picture isn't. Hostile tracks and inbound missiles converge on a carrier group east of Taiwan." width="100%"></a>

# Naval Fleet Command

**A naval command sim where every contact starts as a guess.<br>Free, in your browser, with nothing to install.**

[![Play now in your browser](https://img.shields.io/badge/PLAY_NOW-in_your_browser-5fd4c6?style=for-the-badge&labelColor=0c161f)](https://jjnell95.github.io/naval-fleet-command/)

[![Tests](https://github.com/jjnell95/naval-fleet-command/actions/workflows/tests.yml/badge.svg)](https://github.com/jjnell95/naval-fleet-command/actions/workflows/tests.yml)
[![Godot 4.7.2](https://img.shields.io/badge/Godot-4.7.2-478cbf?logo=godotengine&logoColor=white)](https://godotengine.org/)
[![Price: free](https://img.shields.io/badge/price-free-c9b07f)](https://jjnell95.github.io/naval-fleet-command/)

[Play](https://jjnell95.github.io/naval-fleet-command/) · [Download](#download-or-run-it-locally) · [Manual](docs/MANUAL.md) · [Missions](#missions) · [What is modelled](#what-is-modelled) · [Changelog](CHANGELOG.md)

</div>

## 22:15 Zulu, east of Taiwan

> Two DF-21D ballistic missiles are inbound on USS Ronald Reagan. The chart gives you 142 seconds.
>
> You have five escorts and magazines that do not refill. You also have a plot full of tracks nobody has identified yet, and two of the ships out there are merchantmen.
>
> Which radars are on? Who shoots, and with how many? What do you still not know?

That is a moment from **Taiwan Strait: The Picket Line**, one of the missions in the box. Here is what happens if you give no orders:

<div align="center">
<a href="docs/2026-12-20-picket-line-raid.mp4"><img src="docs/2026-12-20-picket-line-raid.gif" alt="The Picket Line in the command display at double speed. Red tracks carry countdowns toward the carrier group, the escorts report intercepts, an SM-6 leaves its launcher, and two missiles hit USS Ronald Reagan, which burns in the 3D view." width="100%"></a>
<br><sub>Recorded from the game at double speed, with nobody in command. The escorts' automatic defence stops five of the eight ballistic missiles; two reach the carrier and one is still inbound when the clip ends. Your job is to do better. <a href="docs/2026-12-20-picket-line-raid.mp4">Watch the sharper MP4</a>.</sub>
</div>

Naval Fleet Command is a single-player game about commanding a task force from the plot. You never see the truth. You see what your radars, sonars, ESM and lookouts report, and a report can be late, vague or wrong. You decide what each contact is, where to put your ships and aircraft, and when a salvo is worth the missiles.

It runs in a browser tab on a laptop, and it costs nothing.

**[Play it now](https://jjnell95.github.io/naval-fleet-command/)** and choose **First Mission · Northern Passage** at the operations desk.

![Norwegian Sea: Carrier Watch. USS Dwight D. Eisenhower fires Sea Sparrow at a missile raid while the radio line reports two intercepts](docs/2026-12-12-carrier-watch.png)

## Why it is different

**You fight the picture, not the map.** A contact arrives as an uncertain plot or a bare bearing. A passive sonar bearing has no range until you manoeuvre or cross it with a second one. Tracks age, go stale and are lost. Radar gives you a position, ESM and sonar suggest a class, and only a sighting or the recognition brief gives you a name.

**The enemy has the same problem.** The computer commands from its own held tracks. It has to find you before it can shoot, and it sizes each salvo from what its plot says about the target.

**Restraint is scored.** Missiles and guns do not fire on a stale plot or with a held neutral in the seeker's basket. A hit on a merchant costs you at the debrief. So does spending far more rounds than a target was worth, or letting an escort drift off her station and leave a hole in the screen.

**Then you can go and look.** Press **F10** and the chart gives way to the sea. Stand a bridge watch on a destroyer, look down a carrier's flight deck, follow a Harrier as its nozzles turn for the landing, or ride a Virginia-class boat down through the light. At night the Moon follows the date, the hour and where you are.

**You can build your own war.** The battle planner sets up a fleet action in a minute: pick the era, region, weather and both sides. Fleet Builder scales that to 1,000 hulls. The mission editor adds phased objectives, radio messages and delayed reinforcements, and exports the result as JSON so you can hand it to someone else.

**Not every watch ends in a salvo.** Chase a distress call off Guam across two bearings and bring four people home by helicopter. Land a Jayhawk on an icebreaker off Jan Mayen. Hold the research submersible Alvin within three metres of a sampling depth west of Svalbard. Pacific Lifeline is three unarmed exercises against the clock.

**Afterwards, you replay what you knew.** Chart Replay scrubs back through the positions and reports your crews had at each moment, which is not the same thing as what was really out there.

## What it looks like

<table>
<tr>
<td width="50%"><img src="docs/2026-12-18-submarine-dive.png" alt="A Virginia-class submarine descending through 19 metres with sunlight on the hull"><br><sub>Follow your own boat under water.</sub></td>
<td width="50%"><img src="docs/2026-12-14-flight-deck.png" alt="USS George Washington under way with part of her air wing spotted on deck"><br><sub>USS George Washington with her air wing on deck.</sub></td>
</tr>
<tr>
<td><img src="docs/2026-12-14-command-chart.png" alt="North Cape in the four-pane command display, with sensor rings over the Barents Sea"><br><sub>The command display: chart, regional map, 3D view and data.</sub></td>
<td><img src="docs/2026-12-17-moonrise.png" alt="USS Paul Ignatius at night in the Persian Gulf with moonlight on the water"><br><sub>Night watch in the Gulf. The Moon follows the date and position.</sub></td>
</tr>
<tr>
<td><img src="docs/2026-12-14-fleet-builder.png" alt="Fleet Builder set to 480 surface ships a side with Nimitz and Shandong carriers"><br><sub>Fleet Builder at 1,000 units, 480 surface ships a side.</sub></td>
<td><img src="docs/2026-12-17-harrier.png" alt="An AV-8B+ Harrier on the flight deck of USS America"><br><sub>An AV-8B+ on USS America in Carrier Qualification.</sub></td>
</tr>
</table>

## Start playing

1. Open **[jjnell95.github.io/naval-fleet-command](https://jjnell95.github.io/naval-fleet-command/)** on a desktop or laptop with a keyboard and a mouse or trackpad. Current Chrome, Edge, Firefox and Safari all work. The first visit is a one-time download of roughly 150 MB, and the browser keeps it after that.
2. At the operations desk, choose **First Mission · Northern Passage**. Select **Accept**, then **Start Paused** in the briefing so you can plot your first orders before the clock runs.
3. Press **Space** when you are ready.

Ten keys carry most of a watch:

| Key | What it does |
|---|---|
| Space | Pause or resume. Pause whenever you need to think |
| 1–4 | Time compression, from 1× to 8× in the Classic preset |
| Right-click | Water: go there. A hostile: attack. An unknown: investigate. Your own ship: orders |
| W | Plot a route |
| N | Jump to the next priority contact |
| A | Status boards: orders, task group, track file, radio log and assessment |
| F3 | Air operations |
| F10 | Full-screen 3D |
| Ctrl+K | Search every command by name |
| H | Show every key |

The **[manual](docs/MANUAL.md)** covers the rest: the chart, the 3D observer, air operations, rescue and airlift, the battle planner, Fleet Builder and the mission editor.

## Missions

Eighteen missions ship. Choose **Operations** for the two eras, **Training** for guided missions, **Battles** for the battle planner, or **My Missions** for everything you have built.

| Shelf | Mission | Year | Sea | Difficulty |
|---|---|---|---|---|
| Operations | North Cape: Ballistic Missile Defence | 2027 | Barents Sea | Advanced |
| Operations | Taiwan Strait: The Picket Line | 2027 | Western Pacific | Advanced |
| Operations | Strait of Hormuz: Tanker Transit | 2027 | Persian Gulf | Advanced |
| Operations | Eastern Mediterranean: The Tartus Line | 2027 | Mediterranean | Advanced |
| Operations | Gulf of Oman: The Fujairah Approach | 2027 | Gulf of Oman | Intermediate |
| Operations | Marianas Relay | 2027 | Mariana Islands | Introductory |
| Operations | Crossdeck at Dusk | 2027 | Mariana Islands | Intermediate |
| Operations | After the Squall | 2027 | Mariana Islands | Advanced |
| Operations | Ice Edge Relay | 2027 | Jan Mayen | Introductory |
| Operations | Svalbard Soundings | 2027 | Greenland Sea | Intermediate |
| Operations | Northern Convoy | 1990 | North Sea | Introductory |
| Operations | The Iceland-Faroe Barrier | 1990 | North Atlantic | Intermediate |
| Operations | Norwegian Sea: Carrier Watch | 1990 | Norwegian Sea | Advanced |
| Training | Northern Passage | 2027 | Norwegian Sea | Introductory |
| Training | Carrier Qualification / Air Operations | 2027 | Norwegian Sea | Introductory |
| Training | Broken Signal | 2027 | Mariana Islands | Introductory |
| Training | Command Practice / Missile Defence | 2027 | Norwegian Sea | Introductory |
| Training | Command Practice / Deliberate Sonar | 2027 | Norwegian Sea | Introductory |

The **Campaigns** shelf takes the thirteen operations in order as four campaigns, **Northern Flank, September 1990**, **Four Crises, 2027**, **Pacific Lifeline, September 2027** and **Arctic Service, May 2027**. An operation opens when the one before it has been won at 60% effectiveness or better. Turn on **Carry losses** and a ship you lose stays lost for the rest of the campaign.

Every mission ends with a **mission effectiveness** from 0 to 100%: the task, the force you kept, what the enemy lost, and your conduct. The [manual](docs/MANUAL.md#missions) has the arithmetic.

The operations are fiction on real charts. The 1990 missions are alternate history.

## What is modelled

The catalogues hold 205 platforms, 148 weapons and 175 sensors across the 2027 and 1990 orders of battle, each platform and weapon with a recognition model in the Reference viewer (F7). The ships and aircraft come from the United States, Russia and the Soviet Union, China, Iran, Japan, the United Kingdom, France and six more countries. Public identities and fits are recorded in [DATA_SOURCES.md](DATA_SOURCES.md), the [2027 theatres ledger](docs/THEATRES_2027.md) and the [1990 ledger](docs/COLD_WAR_1990.md). Performance values, signatures, magazines and hit probabilities are game estimates.

- **Sensors and the plot:** radar horizons and terrain masking, ESM, passive and active sonar with a thermal layer and convergence zones, a deaf arc astern of a hull sonar, towed arrays, dipping sonar and sonobuoys, passive ranging from bearing rate, lookouts limited by the light and by cloud, and tracks that carry their uncertainty, go stale and are lost.
- **Jamming:** a Growler dims every hostile radar in reach, or puts everything into one radar and its missile guidance.
- **Weapons:** missiles with seekers that search a basket and can be decoyed, wire-guided heavyweight torpedoes that search about their aim point and can be decoyed, anti-radiation missiles, guns by calibre that engage ships, targets ashore and aircraft, ballistic anti-ship missiles on a single abstract profile, and one-way attack drones.
- **Mines:** moored contact, moored influence and bottom influence mines laid in fields; hunting sonars, sweeps and neutralisers; ships that steer round what has been charted; and searched water that is never reported clear.
- **Defence:** layered missile defence across the force with guidance channels and shoot-look-shoot, close-in guns, chaff and flares against missiles, acoustic decoys, anti-torpedo rounds and turning away against torpedoes, and evasive steering.
- **Platforms:** ship turning by hull length and speed, routing round the coast, formation stations and screens, damage, fire and flooding, coastal and ballistic missile batteries, SAM sites and air stations ashore, and conventional submarines on a battery with a snorkel and, for two classes, an air-independent plant.
- **Aviation:** launch, recovery, fuel, deck cycles and rearming; terrain clearance; CAP, reconnaissance, ASW search and strike missions with relief; fighters that commit only on raids they can shoot inside their leash and break from missiles they see coming; deck ready alerts.
- **The enemy:** an AI that works from its own held tracks, follows a mission plan, sizes its salvos from what its plot says of the target, answers fire and defends itself.
- **Charts:** four regions built from Natural Earth 1:10m land and bathymetry, with GMTED2010 land heights for the relief. This is generalised cartography, not navigation data.

Simplified or absent: datalink latency and topology, illumination detail, mechanical launcher conflicts, logistics and replenishment at sea, and laying mines during a mission.

## Download or run it locally

**Desktop builds** for Windows, macOS and Linux are on the [Releases page](https://github.com/jjnell95/naval-fleet-command/releases). Each is a single archive with nothing to install. They are not signed with a paid developer certificate, so Windows and macOS ask before the first run, and the release notes say what to click.

**From a clone,** the repository carries the browser build, so you can play offline without Godot.

- **macOS:** open **Launch Preview.command**, which serves the bundled build at `http://127.0.0.1:8879/`.
- **macOS or Linux:** `python3 tools/preview.py`
- **Windows:** `py -3 tools/preview.py`

**From source,** with Godot 4.7.2 installed:

```sh
godot --headless --path . --import --quit    # once after cloning
godot --path .
```

The screen is laid out for 1600 × 900 or larger. The operations desk's **Options** menu scales text, labels and controls to 100%, 110% or 125%.

## Under the hood

The game is written in GDScript on Godot 4.7.2. The platform, weapon and sensor catalogues are data files, and so are the missions, which are plain JSON. More than 2,000 regression tests run on every change. CI checks the published browser build against a fresh export of the source, and boots the Linux desktop build whenever the export settings change.

- [DEVELOPING.md](DEVELOPING.md): how the code is laid out, how to run the tests and suites, and what to check before calling a change done.
- [CHANGELOG.md](CHANGELOG.md): what changed, most recent first.
- [DATA_SOURCES.md](DATA_SOURCES.md) and [assets/README.md](assets/README.md): where the catalogue's data and the art come from.

## Feedback

Tell me what broke, what a ship is carrying that it shouldn't be, or what you built. [Open an issue](https://github.com/jjnell95/naval-fleet-command/issues/new/choose) for a bug, a catalogue correction or a mission you want to share. If you would like to see where this goes, star the repository.

## Credits and licence

Naval Fleet Command is in the tradition of the late-1990s fleet-command games. The art and code are original, with no assets from any commercial game and no affiliation with one or with any armed service.

Godot's licence is in `docs/play/GODOT-LICENSE.txt`. No other source licence is granted or implied.
