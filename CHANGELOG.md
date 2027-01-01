# Changelog

Most recent first. The earlier history is compressed to a line or two per milestone; the full notes and validation records are in git history.

## Low sun, ship shadows and a sharper Automatic, January 2027

- **Sunrise and sunset over the sea.** A low sun lays a path of light to the horizon, and the distant water keeps the blue of the upper sky. It used to turn brown.
- **Ships sit in the water.** The ship you are watching casts a shadow on the sea and darkens the water beside her with her reflection.
- **Automatic 3D quality has a middle step.** A machine that is a little slow now loses only edge smoothing and keeps full resolution. It used to go straight to half resolution with no shadows.

## Torpedo evasion, sweeping and long watches, January 2027

- **A ship turns away from a torpedo on her own bearing.** With a torpedo between two ships, both used to turn on the bearing of whichever had heard it first, so one could run straight at it. This applies to both sides.
- **A torpedo heard for a long time stays a threat.** A listener's bearing was judged afresh every 20 seconds and for about four of them nobody was taken as the target. A missile going past could be taken as incoming in the same gap.
- **Decoys are kept while a torpedo circles,** also when two ships are warned of it at once.
- **Battles longer than a few hours keep their plots.** Contacts updated less well from about seven hours into an engagement, and stopped moving altogether after about 28.
- **A ship's towed mine sweep gets one try at each mine a pass,** as it was meant to. USS Canberra and her sister ships used to get a new try every second at the edge of the sweep, and a mine they had tried to sweep could not hurt them. They now clear a field more slowly, so allow more passes or bring the helicopters, which are unchanged.
- Older saves load.

## What your ships have seen, December 2026

- **Incoming weapons are reports.** You see what your radars, ESM sets, sonars and lookouts have measured: a number, a broad kind, a place or only a bearing, who it seems to be coming at and how long you have. A **?** marks a guess. The other side's crews now work from the same kind of report. Neither side is told the exact missile or whom its seeker has.
- **A round out of sight is not a kill.** It coasts along its last course, goes stale and is dropped, unless somebody was watching it end. If it is seen again it keeps its number.
- **The Air Defence board says why nobody is firing.** Waiting for your order, radar silent, channels full, launcher cycling, below the horizon or in reach in 40 seconds. Hover over a round for the full reason. The **Defence** tab shows it for the most urgent round.
- **Damage is assessed from evidence.** A hit nobody saw changes nothing on your plot, and a salvo reports only that its result was not observed. Lookouts, sonar and radar can each tell you something. A ship whose radar return vanishes is a probable loss. Send somebody to look for wreckage to be sure.
- **Attacks stop when there is nothing more to learn.** A ship no longer empties her magazines at a contact that nobody can see, nor stops the instant it sinks out of sight.
- **A bearing belongs to the ship that took it.** Every display names that ship, says how old the bearing is and leaves the range unresolved, whichever unit you have selected.
- **Torpedoes are held back from neutrals beside the target.** Your crews used to check only where the target was heading, so one bad fix could let a shot go with a fishing boat right next to a submarine.
- The after-action report separates what you knew during the action from what really happened. Older saves load.

## Assume fast aircraft hostile, December 2026

- Turn on **Assume fast aircraft hostile** in Options to have unidentified aircraft above 500 knots, closing on your ships or bases, marked for you. It is off in both presets.
- The mark is an assumption. Crews wait for proof or your order before firing, patrols go and look, and any real evidence replaces it. **Designate → Unknown** makes the rule leave a contact alone.

## Aimed jamming, December 2026

- Aim a Growler at one radar. Right-click a contact, a bearing included, and choose **Jam this radar**. It loses far more reach than under general jamming and can no longer guide missiles onto distant or small targets. Every other radar is left clear.
- A dashed line on the chart and the data display show what each Growler is jamming. **Sensors → Jam every radar in reach** goes back to general jamming, which is unchanged.

## Mines, December 2026

- Fight a minefield. Moored contact mines, moored influence mines and bottom mines lie where a mission puts them, and nobody sees one until a sonar finds it. A contact mine needs a hull deep enough to touch it. An influence mine is likelier to fire for a big ship at speed.
- Clear a lane. Hook a mine countermeasures platform, choose **Clear mines in an area** and click two corners. The Independence class hunts and sweeps, the MH-53E tows sweeps for every kind, and the MH-60S destroys up to four mines a sortie. Searched water is shaded. No report ever says a lane is clear.
- Ships steer round the mines their side has charted. A warship with active sonar at ten knots or less can find moored mines ahead of her.
- Play **Gulf of Oman: The Fujairah Approach**, a new operation. Two loaded tankers wait off a mined anchorage, the clearance ships are unarmed and fast boats are coming. It sits between Hormuz and Tartus in **Four Crises, 2027**. **On the campaign shelf Tartus now waits for a win at Fujairah.** An earlier Tartus result is kept and counts again after that.
- Lay your own fields with **Mines** in the mission editor. Older missions and saved engagements load unchanged.

## A raid on film, December 2026

- See a raid before you play. The README and the landing page now open with a 23-second recording of The Picket Line: eight ballistic missiles inbound on USS Ronald Reagan, the escorts' intercepts, and the two that get through when nobody is in command.
- Record a clip at the speed it shows. Under Godot's Movie Maker mode the clock counts frames instead of wall time and steps without its frame budget, and the harness's `--pick-own=CALLSIGN` selects a unit without hooking a contact, so the recording command in `DEVELOPING.md` runs without local edits.

## Desktop downloads, December 2026

- Play without a browser. Windows, macOS and Linux builds are attached to each release, with the browser build as a fourth archive for other web hosts.
- The Mac build runs on Apple silicon and Intel. Windows and macOS ask before the first launch, and the release notes say what to choose.

## A shorter introduction and a separate manual, December 2026

- Start with what the game is. The README opens with the pitch, the screenshots, ten keys and the mission list. The full guide to the chart, the observer, air operations and the editors is now [the manual](docs/MANUAL.md).
- Report a bug, correct a catalogue entry or share a mission from a form under **Issues → New issue**.
- A link to the landing page now shows a picture of the chart when it is shared.

## Enemies that hunt, attacks that land and allied ships worth looking at, December 2026

- Send strike groups to search. A ship with a route of its own used to sail it in silence for the whole watch once the plan had nothing to shoot at. After its search window it now looks along that route with its radar on. North Cape's surface pair starts within reach of the pickets, and the two long carrier watches get a last raid in their second half.
- Send Northern Convoy's raiders after the convoy. A raider keeps half its missiles for the merchant instead of emptying its launchers at the first frigate, and closes until it can see whose the merchant is. **The operation is harder.** Keeping both frigates close is now the safe plan.
- Keep a ship that has fired everything out of the fight, and keep one that still has anti-ship missiles in it when only her air-defence missiles are gone.
- Report what a victory achieved. The after-action report used to repeat the opening orders.
- Fire one salvo at an old plot of a site ashore, by Attack or Group Attack, then end the task: nothing is left watching to say what it did. Hold a round for a moment when plot noise puts the target just out of reach, so a strike no longer goes in with half its salvo. An escort held to her screen stays there when the plot goes stale. The Perry's SM-1MR waits for **X** under manual missile defence.
- Follow an aircraft through a turn within about a minute, and admit a larger error when it is lost soon after one. A passive range is shown only once it has settled. Ships judge a clear course by the drawn coast, neutral ships sail their lanes, and a jet short of fuel goes only to a tanker that can get it home.
- Show hits on aircraft at the aircraft and bring ballistic missiles down on their targets. Tomahawks climb out of their cells. The Action camera stands closer to a low intercept and holds its shot while the game is paused.
- Rebuild the Type 45, Aquitaine, Horizon, Maya and Akizuki escorts and HNoMS Maud, with pennant numbers and ensigns.
- Count a salvo on one radio line (**INCOMING — 3 × …**) and keep the radio line, the weapon envelope legend and the symbol key clear of everything else on the chart. The Track File shows whole rows in three columns. Graphic symbols are bright enough to see over deep water. Assessment shows the task in hand.
- Save the engagement when the window is closed. The browser asks before its tab closes on unsaved work, and the mission editor asks before opening or importing over it. Radar coverage moves from Ctrl+W, which closes a browser tab, to **Shift+L**.
- Send another raid in the missile defence lesson when the first is missed.

## Faster electronic reports and fleet displays, December 2026

- File electronic intercepts and radar reports with less repeated work. Captains spend less time scanning unrelated threats and fully armed aircraft.
- Reuse chart label positions when the same symbols occupy the same pixels. Moving radar coverage now passes over a cached regional chart.
- Draw opaque geometry in one pass in the browser. The sea and terrain shaders skip detail that has already faded out.

## Submarine searches and large fleets, December 2026

- Keep search aircraft laying separated sonobuoys while they investigate submarine contacts. Hover over a live buoy to see its depth and remaining life. Crews can replace expired buoys.
- Distinguish active sonar orders from actual transmissions. Show how to deploy a stowed set, indicate blind sectors and account for local conditions on the sonar rings. A stowed set can no longer produce a false range directly above a submarine.
- Let escorts use their rocket-delivered torpedoes. After splashdown the payload searches around the drop point, can trigger its own torpedo warning and can no longer be hit by a coasting surface-to-air missile. The firing board checks for friendly and neutral traffic along the search path.
- Follow a dive through shifting sunlight with a shadow on the seabed, bubbles from the sail and wash that varies with speed and depth.
- Reduce repeated work in large formations, sensor sweeps, bearing estimates and AI decisions. Air Watch keeps counting warnings across all pages while formatting only the visible rows.

## Keep fleet orders current and lighten large battles, December 2026

- Recheck reports, firing permissions and available guidance channels when orders change during the same decision. Cancelling a queued salvo returns each unfired round once. A ship out of contact cannot extend a raid clearance on a report it never received.
- Let idle aircraft ride their deck without running the rest of the simulation for each one. Launches, deck losses and the last seconds of a running timer still count. Large formations also spend less time checking sensors, speed and repairs.
- Reuse the chart background until the view changes. The reduced 3D setting also lightens the wide lower pane. Plot symbols, camera controls and text stay at display resolution.

## Keep sonar displays from changing a battle, December 2026

- Read the depth under an array without changing the simulation’s last sample when opening a panel, drawing sonar rings or watching a helicopter lower its sonar.
- Keep a class confirmed by a lookout when an electronic or acoustic report arrives. A recognition brief can still establish which side the contact belongs to.
- Limit sonobuoy reports to surface ships and submarines. A slow ship that fires an expendable decoy can still try its towed decoy once it picks up speed.

## Show the final landing cycle over a deck or runway, December 2026

- Once a returning aircraft is over its landing spot, the chart, task group, 3D view and Air Operations show the deck or runway cycle. Hide the speed vector until the aircraft moves clear. The displays now round fuel and cycle times consistently.

## Speed up damage control when several ships are hit, December 2026

- In large battles, check nearby ships for help when several crews are fighting fires or flooding. A ship lost earlier in the same tick still cannot help.

## Keep quiet defence cycles light, December 2026

- Keep clearance timers and radar shutdown running on a quiet watch. Prepare an interception only for a side with an inbound threat report.

## Check the saved simulation before replacing an engagement, December 2026

- Refuse damaged clocks, broken flight lists and mismatched equipment or weapon records before loading. A rejected save leaves the current watch at the same time.
- Restore only the fields an engagement can save. Keep the scene's own connections, counters and caches intact when loading older files with extra keys.

## Fly the Marine Corps F-35B from USS America, December 2026

- America now embarks Marine Corps F-35Bs, including in Carrier Qualification. The British aircraft remains available for custom missions and saved engagements.
- Follow a short takeoff or vertical landing to see the lift fan, door and turning exhaust. Distinguish the three F-35B operators in Reference and compare the F-35A with the wider carrier wing of the F-35C.

## Keep group orders in step with the pointer, December 2026

- The command strip updates by the next frame when moving from open water onto a ship or back. Changing the selection also updates the available controls.
- Keep the existing course preview while moving across the same type of water between regular updates. The game still checks the current orders and positions when you click.

## Keep the current watch when a save has broken screen records, December 2026

- Check the saved track numbers, groups, logs and clock before leaving the current engagement. A rejected load keeps the selection, pause state and recovery slots.
- Restore usable chart marks, circles and corridors up to the same 64-item limit as the live chart. Continue numbering from the last valid label.

## Check the engagement that actually ran, December 2026

- The scenario sweep checks the loaded operation, seed, AI mode, terrain and exact finish time. It rejects incomplete runs and engine errors even after a successful process exit.
- Keep the current log on timeout. Separate victories, defeats and samples that are still in progress.

## Read the speed the game is delivering, December 2026

- When a heavy battle drops below real time, the clock now shows the lower rate. A half-speed frame average reads 1× > 0.5×.
- Keep fractional steps from saved time settings consistent in the briefing, options, menus, controls and clock. Preset speeds still use whole numbers.

## Spend less time checking distant fleets, December 2026

- Work out transmitter strength when a receiver can first use it. Reuse it within the same sensor update and discard it before the next one. Keep report order and the quarter-second clock unchanged.

## Delete only the saved engagement you confirmed, December 2026

- Check that the selected slot still contains the version shown when you pressed Delete. If another session replaced it, refresh the list and leave the newer file alone.
- Explain a missing file or a failed deletion. When an older backup cannot be removed, keep the current version in place.

## Keep the contact plot responsive with a large fleet, December 2026

- Use the ships and aircraft with local reports to assemble the commander's picture. Preserve fleet order when two reports describe the same contact. Recheck the link and voice communications each time.
- Look up a shared contact once and skip searching the whole plot for missing contacts when the index covers it.

## Browse long save histories without waiting on every file, December 2026

- Open Saved Engagements immediately. Show progress while checking the files, keep the dialog dismissible and enable Load and Delete when the complete list is ready.
- If a save is in progress, wait for the new history without blocking the screen. Reject damaged files and preserve the selection order, newest first.

## Keep automatic saves separate from player files, December 2026

- Keep the last five readable automatic saves. Leave damaged entries and renamed backups in place, including manual saves with an `autosave-` prefix.
- Choose the next slot from file names. Rotating automatic saves no longer reads every manual engagement twice.
- **Save Now** always picks a free slot, even if the computer clock has moved backwards.
- Refuse incomplete saves and engagements above the 256 MiB decompressed size limit before replacing a good file. Keep pending reports and labels as they were at the moment of capture.

## Save gameplay options as one change, December 2026

- Write a complete preference update in one operation. A stored campaign choice, interface size or display setting survives a gameplay change and recovery from an interrupted replacement.
- Reject non-numeric or non-finite steps in a saved time ladder and use the Normal speeds. A bad step could stop the simulation clock when selected.

## Keep browser options and autosaves, December 2026

- A first browser visit now starts in Classic with crew voice on, matching the desktop. A returning player gets their stored gameplay, sound, keyboard, interface scale and observer choices.
- The browser launcher passes a flag to load the artwork. The game used to mistake it for an automated test, disabling the player profile and autosaves. Actual test launches stay isolated.

## Protect an engagement when saving fails, December 2026

- A failed autosave before restart, quickload, loading from the list, or changing operation leaves the current engagement in place. Choose **Stay here** to keep it or **Leave unsaved** to proceed. The clock waits while you decide.
- Failed periodic saves now give a chart warning. Closing the command screen finishes its pending write.

## Locate on the radio line, December 2026

- Click **Locate** beside a live radio report to centre the chart on the position sent with that report. Press **[** to return. The ship or group stays selected and the clock keeps its current setting.
- Messages without a fix, including bearing-only calls, stay plain. Use **COMMS** to locate a report again once it has faded.

## Harrier deck landings, December 2026

- Launch Harrier 101 or 102 from USS America in Carrier Qualification. Both are optional guests. The exercise still asks for one landing at sea and one ashore.
- Watch the new AV-8B+ roll off the deck with four swivelling nozzles. On return, it slows alongside, moves over an open spot and descends. The F-35B also finishes vertically on a modelled flight deck.
- Two returning aircraft now keep separate landing spots on America, Wasp, Queen Elizabeth and Mistral. Changing the camera or landing a neighbour leaves the second aircraft in place.

## Z-series flight decks, December 2026

- Look through the Z-9C’s moving tail fan, count the five blades on the Z-20F or follow either six-bladed Z-18 on its way back to the carrier.
- In F7, compare the folded panel behind the Z-18J cabin with the Z-18F's broad chin dome and short wings. Each entry has a new model, recognition views and spotting notes.

## Shipboard helicopters, December 2026

- Compare the SH-3H Sea King, SH-60K, Ka-27PL and Ka-31 in F7. New models have their own cabins, wheels, windows and blade counts. Both periods of the Ka-27 now appear at the same size.
- The Ka-27 and Ka-31 have two rotors turning in opposite directions. Look underneath for the Ka-31’s folded panel. The Sea King’s main wheels retract into the floats and its tailwheel stays down.

## Rescue from the chart, December 2026

- Right-click a friendly ship with people waiting. The first command sends the quickest ready rescue flight. Check the crew, number of people and estimated round trip before choosing it.
- **Rescue options** compares up to four alternatives. **Plan rescue in F3** opens the board on the waiting ship and the suggested crew without sending an order.
- The menu excludes people already assigned a lift. If the crew or the number of people has changed when you click, the game asks you to choose again.

## Broken Signal, December 2026

- A fifth Training exercise pairs an Air Force HC-130J with an HH-60W at Andersen and a Navy MH-53E on USS America. Trace a broken distress call east of Guam. The next bearing changes from one draw to the next, and the nearer rescue helicopter changes with it.
- **Locate** in a change of orders can take you to a newly assigned search circle or a friendly ship calling for rescue. The original report stays put if the ship moves.
- A mission can give an objective to an individual aircraft in a named air wing. The editor checks the squadron or callsign, the starting number and the number of aircraft available.
- A chart menu left open as an exercise ends now closes before the report appears.

## Landing on the spot, December 2026

- The observer shows vertical departures and arrivals on the same marked circle aboard America, Wasp, Mistral and Queen Elizabeth.
- **Follow Flight** raises the camera over the ship’s island or deckhouse when it would block the view. It keeps your orbit angle as a helicopter turns over the pad. A normal orbit around a ship is unchanged.

## Smoother takeoffs and landings, December 2026

- Aircraft now roll down the launch lane and runway throughout each flight deck cycle. A suspended launch stays put until the deck reopens.
- Helicopters descend onto moving decks between altitude reports. The observer also follows the final approach of friendly aircraft at sea and ashore. The simulation still decides when each flight takes off or lands.

## Flight deck camera, December 2026

- **Follow Flight** in F3 can pick out an individual aircraft on a busy deck. The camera keeps the airframe in view through departure and landing with a narrower field of view near the hull. Turning the wheel still changes zoom.
- The chart selection and flight watch stay in place. After landing the observer returns to the selected ship or group.

## Returning beyond the chart, December 2026

- Select an airborne flight in F3 to see **Return off map** when it has no landing site. A flight sent off the chart remains on the schedule until it leaves. If a compatible destination opens first, the aircraft can divert.
- F3 reports the accepted destination correctly. Closing Air Operations keeps time paused if your return order just triggered a flight watch.

## Calls from the bridge and the flight deck, December 2026

- The crew has 48 new radio clips. Listen for speed, course and patrol acknowledgements, revised tasking, launch preparations and the pilot’s airborne report. The landing call distinguishes a flight deck from a runway.
- Flights joining a tanker, picking up survivors or delivering supplies report what happened. Return calls follow the actual destination after a diversion. The group return shortcut identifies the first aircraft that accepted the order.
- A change of orders waiting on a busy channel survives routine acknowledgements. Urgent warnings retain priority. The clips play locally on desktop and in the browser.

## Flight commands from the chart, December 2026

- Shift-click a launch, approach or other flight row in **AIR** to open the displayed aircraft. On a mission row, this takes you to the airborne member with the least fuel. Your ships stay selected.
- **Shift+F3** opens the schedule directly. A right-click on one of your aircraft lets you set or cancel a pause for that particular flight, including when it belongs to a selected group.
- The next time you open the schedule after a flight pause, it shows the aircraft that called in. An explicit choice still takes priority.

## Following a flight from launch to recovery, December 2026

- The F3 schedule keeps aircraft on the list between takeoff and recovery. See fuel, mission, tanker rendezvous and off-chart returns. Select a flight to check its current bingo fuel level and estimated time to reach it.
- **Pause on RTB call** stops the clock when the pilot starts the return, including a return you order yourself. A tanker rendezvous keeps the watch active. You can then watch for landing or departure from the chart.
- The AIR panel on the chart shows the selected watch without listing every aircraft aloft. Saving and resuming keep the watch with the aircraft.

## Patrol and early warning aircraft, December 2026

- The Atlantique 2, Il-38N, Kawasaki P-1, KJ-500 and Y-8Q have new models and recognition pictures. F7 points out the differences in their noses, wings and tails.
- The KJ-500 has a fixed disc above the wing. The four turboprop types show their own blade counts in the observer. All five aircraft retract their landing gear in flight.

## Recognising uncrewed aircraft, December 2026

- All eight drones have their own 3D models, updated recognition pictures and visual cues in F7. Look under the MQ-25’s port wing for the hose pod or compare the Fire Scout and Skeldar from above.
- Nose and pusher propellers turn in the observer. The MQ-25, Triton and Orion lower their wheels on approach. The blur above a helicopter matches the number of blades on its model.

## Compare models in Reference, December 2026

- Pin one platform in F7 and choose another. Aircraft sit side by side in 3D and Plan. Front and Profile give each aircraft the full width. Hulls stack in Profile. Both display the same angle and zoom.
- Scale the pair by listed length or fit each model separately. Each has a metric scale bar. Stationary pairs redraw only when their framing changes.
- Unpin to see the current platform’s full dossier. Closing F7, opening ordnance or inspecting a contact clears the comparison.

## Find a class by ship name or hull number, December 2026

- F7, Fleet Builder and the mission editor accept names from the ship register, including numbers where recorded. Type `ddg79` for USS Oscar Austin, or `USS Nevada` for the Ohio class.
- F7 highlights a matching aircraft ahead of ships that mention it. Press Enter to browse the results with the arrow keys. The list keeps its national headings and an ambiguous contact still requires a choice.
- Searching by designation accepts or omits punctuation on aircraft, platforms and ordnance.

## Air wings in the mission editor, December 2026

- Choose a complete air group, review the aircraft and add them together at a shore station. One Undo removes just that addition. Each era has its own choices.
- Search for an aircraft by name, nation, service or flight role. Press Enter to add the only match.
- Ship and airfield counts show occupied and free places, including reservations for incoming flights. Editing one type keeps the names and loadouts on the others.

## Reserve space for later flights, December 2026

- A later aircraft keeps its place and callsign when its ship takes a default detachment. A canceled wave releases its parking spaces. Saving and reloading preserves the reservations.
- Count aircraft assignments once when validating a mission with hundreds of ships. The deck picker and validator allow mutually exclusive waves to share space and reject a wing that would overfill the host.

## Air Force watch, December 2026

- Add the E-3 Sentry, F-15EX Eagle II and F-35A Lightning II to modern air stations. All three can launch, take fuel in flight and return to a runway in custom missions. Existing operations keep their assigned flights.
- Inspect the Sentry's turning radar dome, the Eagle's twin jets and the Lightning's short wing in the 3D observer. Each has a new recognition model, chart symbol and reference card.

## Review a radio call, December 2026

- Click an underlined time in COMMS to pause the watch and review the latest plot available when the call arrived. A ring marks a reported position. Escape returns to the same group, radio page and clock setting.
- Jumping to an event in the debrief now uses the preceding plot when a call falls between samples. The call keeps its exact time and position. A resize no longer loses the selected location.
- Step through plots with the arrow buttons or keys. Home and End show the first and last samples. Space plays or pauses the recording.

## Chart Replay across saves, December 2026

- Reload an engagement and review the opening of the mission in the debrief. The replay keeps earlier flight reports and shows the positions, identities and radio messages available at the time.
- A long watch still spaces out samples as it fills. Older saves begin recording when loaded.

## Large fleet movement, December 2026

- Aircraft aboard a ship follow the deck without running through the full order and steering checks when idle. Returning flights keep their approach, and any remaining timers still run.
- Formation leaders still pace their escorts after a loss, repair or change of station. The simulation now revisits just the members when it calculates the speed limits.

## Changed orders on the chart, December 2026

- New orders stay under the compass until you review them with **F1** or dismiss the notice. Saving keeps the read state.
- Choose **Locate** or right-click the notice to see a revised station or a reported position. `[` returns to the earlier view. Your group stays selected.
- F1 retains dated locations for earlier orders. COMMS can locate the first position named in an incoming report. It stays where it was reported even if the contact moves.

## A provisional assessment, December 2026

- **A → Assessment** shows points earned for tasks, bonuses and the condition of your force. Changing the health of an undetected ship no longer changes the running score.
- The board lists losses confirmed on the watch and remembers them across saves. Older saves keep their full debrief record and collect new reports from the time you resume.
- The final grade, campaign results and aircraft loss weighting are unchanged.

## Mission status during the watch, December 2026

- **F1** shows changed orders with the time in UTC, then the conditions for success and defeat. Scroll down for earlier orders and the original plan.
- Current tasks take priority over locked and optional work. Group arrivals show the count inside and the distance left for the next ship.
- The briefing, task readout and station displays no longer reveal opposing positions, health, strength or hold times. A silent submarine’s last report is marked as such.

## Northern Passage escorts, December 2026

- The Fridtjof Nansen, Admiral Gorshkov and Steregushchiy have distinct silhouettes, boat bays, bridge glazing, hangars and marked flight decks. The identification cards use the new models.
- On a friendly escort, choose **On deck** to see the bridge, flight deck, wake or aircraft. Hull numbers come from the ship’s own callsign. Norwegian and Russian ensigns move with the wind.

## Review the radio log, December 2026

- Search recent reports by callsign or text, filter for warnings and alerts or recorded positions, and expand the board for a longer read.
- Scroll or choose **Hold log** to read without pausing the game. New reports are counted while you read. Alerts hidden by a hold or filter light the COMMS lamp.
- The COMMS label and lamp both open the log. A wheel or middle click over a lamp no longer opens a board or changes the selection.

## A flight schedule for the fleet, December 2026

- Open **F3 → Schedule** to find a flight, base, aircraft type or mission. Follow a departure in 3D or locate the aircraft or its deck without changing your command group.
- Choose a flight to pause at its actual launch, landing or release from turnaround or reserve. The pause follows a delay or diversion and survives saving and reloading. It runs independently of **Shift+T**.
- The list keeps aircraft numbers in view even when a generated squadron name includes the ship. The selected row stays readable in Air Operations, Sailing Orders and Weapon Control.

## Air activity at a glance, December 2026

- The AIR display now includes individual launches, inbound flights, final approach and turnaround alongside patrols and alert orders. A closed deck shows a hold and its cause.
- Page through every row, fold the display, or click AIR to open Air Operations. Right-click a flight to see its position without replacing the command group or sending orders to the water underneath.

## Giving a group a course, December 2026

- With several platforms selected, point at open water to see how many can take a course. Press **W** for a route preview. It counts returning or refuelling aircraft, crews waiting for a submarine check-in, full order queues and ships that need open water.
- A flight can cross a coastline at the edge of a chart without sending its ships inland. A ship that declines an order keeps its previous route.
- The radio acknowledgement comes from a crew that took the order. A refusal from another unit can no longer replace it or trigger a false detour call.

## Smoother plotting with large fleets, December 2026

- Pan and inspect a group of hundreds of ships with less work between ticks. The regional map refreshes friendly positions and radar coverage on movement and orders. Changes to contact reports, filters and selection still appear immediately.
- The observer can follow a ship or flight without rebuilding the entire force list each frame. A restart also starts a new chart trail straight away.
- A headless command session no longer allocates a pause dialog it never displays.

## Measuring a path on the chart, December 2026

- Press **Shift+B**, drag or click twice, then **Shift-click** to measure around a headland or along a proposed route. The chart shows the last leg's length and true bearing alongside the total distance.
- **Backspace** takes out the last point. **Esc** or right-click clears the ruler. Measuring never sends the selected ship an order.

## Unobstructed view, December 2026

- In full-screen 3D, **Hide** or **Shift+H** clears the controls while you follow the action. Camera movement and pause still work.
- **Esc**, **Shift+H** or **Show controls** at the top edge restores the controls. They also return after leaving full-screen 3D or loading an engagement.

## Moonlight at sea, December 2026

- The 3D observer shows the Moon at its approximate position and phase for the mission date and location. Its reflection follows the waves and fades under heavy cloud. The stars turn with the sky.
- Ship sides stay visible against the wake before moonrise. The lighting changes affect the observer only.

## Selecting part of a fleet, December 2026

- A partially selected group has amber brackets and a bar showing how many ships are selected. Hover for the count, the group leader and the name of a single selected member.
- Both charts now check which ships are selected in one pass. This cuts the cost of displaying hundreds of selected ships.

## Pause timer, December 2026

- Set a one-time pause from the speed menu or with **Shift+T**. The timer follows the game clock across changes of speed, manual pauses and saves.
- The pause button counts down in both chart layouts and in full-screen 3D. It reads **00:00** at the stop until you resume.
- The key commands board fits both keyboard layouts at 125%. Shorter windows can scroll through every shortcut while the close button stays in reach.

## Named chart views, December 2026

- Keep up to four named views with an engagement. **Shift+Z** saves the current position and zoom. **Z** cycles through them. The regional map previews each area when you hover over its letter.
- Use **[** to return after panning the main chart. A cancelled drag leaves the history alone.
- Saving during a chart drag or a 3D camera turn keeps the position from before the gesture. If you were following a ship when you started dragging, the save remembers that too.

## Returning to the browser game, December 2026

- The browser now downloads the 3D models in two smaller files. A browser that skipped caching the previous 50 MB file can reuse both parts on a return visit. The first visit still downloads the full artwork.

## Escape during a drag, December 2026

- Escape cancels a chart drag, pane resize or camera turn even when the browser receives the mouse release in the same frame. It no longer drops the selection after a cancelled pan.
- You can keep Shift or Ctrl held while pressing Escape to cancel a selection or a zoom.
- Panning keeps the exact chart position shown under the pointer when you release it, even when the browser skips a frame.

## Returning from the observer, December 2026

- Cycling ships in full-screen 3D leaves the chart where you put it. When you come back, the chart moves only if the last ship you selected is outside the visible area. Press **[** to undo that one move.
- Saving in the observer keeps that choice. A new selection or a direct chart command takes precedence.

## Interrupted chart gestures, December 2026

- When the system cancels a right-click, the selected ship keeps its course. A cancelled selection, zoom or divider drag also leaves the desk as it was.
- If the pointer returns without the button that started a drag, both charts cancel the drag and restore the starting view. A late button release cannot apply the abandoned edit.

## Observer angles, December 2026

- Choose **Angle** in Tether to see the selected platform from port, starboard, ahead, astern or overhead. Underwater, **High view** looks down as far as the water depth allows. The blue marker on each icon shows the camera position. Choose **Full** if the pane is too narrow for the key.
- **Previous angle** switches between the last two views, including zoom. **Reset camera** restores the default angle. A save keeps the active view. The previous angle clears when you load or start an engagement.

## Camera handling, December 2026

- Tether, the bridge and the rescue camera take the last part of a turn from the mouse release, even on a busy frame. Escape and right-click cancel a turn without opening a menu or leaving full screen.
- Changing posts, switching panes or losing focus releases the mouse and restores the starting angle.

## Regional navigation, December 2026

- Hover over a regional dot for its number and, for friendly ships, its name. During a pan the old frame stays visible as a dashed outline. The coordinates show the new chart center.
- A fast drag ends at the release position. Esc and right-click cancel the drag without moving a ship, changing selection or closing another chart tool. Losing focus or moving the pane also restores the view. Use **[** and **]** to revisit a completed pan.

## Command prompts, December 2026

- The command strip keeps the active step and Escape key readable alongside saved groups and the clock. A finished measurement keeps its distance and bearing. Hover over a shortened prompt for the full text.
- The patrol prompt switches to the opposite corner after the first click. The ruler asks for its end point immediately.

## Regression checks, December 2026

- The test runner lets Godot finish each test’s queued work before checking for errors. This prevents long runs from filling the engine’s message queue and makes delayed failures visible in the test that triggered them.

## Chart performance, December 2026

- Moving the mouse over a paused fleet now updates the coordinates, depth, route highlights and hover card without redrawing every ship for every movement. The readout follows the cursor even during a box selection or measurement.
- A ship takes priority over a route handle directly beneath it. Moving the pointer off a row of the air board clears its highlight. Clicks still use current positions.

## Choosing ships in a group, December 2026

- **Alt-click** a fleet badge or overlapping symbols to choose an individual ship on either layout. The hover card and key guide give the same shortcut. Classic **Ctrl-click** keeps its zoom.
- **Shift+Alt-click** adds or removes a ship even if you release Shift before the mouse button. The Normal **Ctrl-click** picker also remembers Shift.

## Chart ruler, December 2026

- Press **Shift+B** or open **Chart → Measure distance and bearing**. Drag or click two points. The ruler stays fixed to the chart while you zoom or pan. The command strip keeps the reading visible when both points are off screen.
- Pressing the active ruler, course or patrol shortcut from full-screen 3D now brings back the chart and preserves the point or corner already placed.

## Ships under way, December 2026

- Foam follows the shape of every surface hull at the waterline. Waves start under the bow even when the deck overhangs the water. A stopped ship shades the water in close-up.
- Twin bows part the water separately. On catamarans the two wakes spread and merge astern. The water remains visible between the hulls.

## Full-screen observer, December 2026

- Step through friendly platforms with **Prev** and **Next** or the comma and period keys. Classic **Tab** also advances in full-screen 3D. **Find** opens the task group search.
- The observer now shows the clock, unread messages, time scale and pause control. Click the clock to read messages. **Esc** dismisses an open board first and a second press returns to the chart.
- A dark plate keeps subject names legible against bright skies. Long captions fit inside the observer at every split. The chart guide clears as soon as the view changes.

## Chart gestures, December 2026

- Drag a box to see how many friendly platforms it will select. At overview scale the count and selection include every ship in each group badge. Shift keeps your current lead and adds new members once.
- **Esc** cancels a selection or pan without dropping your group. A quick pan still reaches the release point if the last mouse movement was skipped. Dragging off the chart cannot select hidden ships beyond the edge.
- Classic **Ctrl+click** zooms on the point. **Ctrl+drag** now frames a rectangle under either layout. Clicking on a board no longer zooms the chart behind it.

## Command screen, December 2026

- Drag the divider below the command strip to resize both rows. Double-click it to reset. **Shift+G** expands the chart and keeps the clock, messages and command keys in reach. Use **Panes** to restore the split. Saved engagements remember the layout.
- Plotting a course, picking a point in Air Operations, centering the selection and finding the fleet from full-screen 3D now reveal the chart. Selecting a camera brings a hidden observer back into view.
- The hidden 3D pane stops rendering while the chart is expanded.

## Course editing, December 2026

- Insert a waypoint by clicking or dragging the **+** on a route, or by right-clicking a waypoint. The preview shows the revised legs, waypoint numbers and arrival estimate. Patrols also have a handle on the closing leg.
- Moving or deleting a waypoint keeps a stopped ship stopped. Editing a patrol preserves its name and no longer turns it into a one-way trip when only three corners remain.
- A waypoint menu opened on an earlier route can no longer clear a newer course. Crew-managed routes stay under their task's controls.

## Saved groups and Classic keys, December 2026

- Save and recall selections from **Groups** on the command strip. Numbered keys light up for the current selection. All nine slots stay in the menu when the strip has less room.
- A recalled group keeps the lead ship you chose, including after a reload. Previously the first ship in roster order took the lead.
- The clock, command strip, Actions and help text now show the active Classic or default keys and the available time scales.

## Browser release checks, December 2026

- Published the rescue, freight and objective fixes below in the browser game. A new release check compares the committed game with a fresh Godot export.

## Rescue landings and gated tasks, December 2026

- People set back down on the ship they were lifted from wait for rescue again. Before, a helicopter sent back to that ship, or diverted there when its own deck closed, scored them as landed safely.
- The computer's side flies freight again once its evacuation field is lost. It still keeps seats free while that route can be flown.
- A gated **all** or **any** task now starts its parts' landing counts when it opens. A mission whose part carries its own `after` is refused with the reason, because that part could never open.

## Passenger jets and flight reference, December 2026

- Added the C-9A Nightingale and C-9B Skytrain II to the 1990 editor and the Air Force C-37A and Navy C-37B to the modern roster. All four have original models, service markings and moving landing gear.
- F7 lists passenger groups, service crates and rescue seats on unarmed aircraft. Search by flight and era, for example `evacuate 1990`. Empty sensor headings are hidden.

## Evacuation flights, December 2026

- Choose **F3 → Airlift → Evacuate to** to send passengers between friendly airfields. Eight transports can take a group. The board shows waiting, booked and evacuated counts.
- Build evacuation tasks in the editor. A diversion can still take people to safety. Turning back puts the group back in the queue.
- Automatic cargo and evacuation flights no longer count as player orders. The computer keeps seats free until everyone on its evacuation route has a flight.

## Paused observer, December 2026

- The observer now keeps a still frame while paused. Panning, zooming, changing the hook, changing light or weather, and stepping time all update the picture. The chart, labels and controls stay live.
- Resuming play restores continuous rendering. Moving cameras and sinking ships keep updating even on pause.

## Mission editor history, December 2026

- Protect now shows all units whose loss would immediately end the mission. Adding one keeps named and conditional rules separate. Removing a unit clears its name from the relevant loss lists.
- Undo and Redo cover protection, mission name, briefing, statement, chart width, victory mode and the first task on an empty list. A rejected patrol leg or a delete with no selection keeps the redo history.

## Watching the flight line, December 2026

- Choose Aircraft at a friendly airfield or aboard a ship with a landing area to see the next flight at close range. The chart selection stays with the ship or base. Saving a game also saves this post and its zoom.
- A returning fixed-wing aircraft now follows the painted centreline on the four angled decks. The animation accounts for roll and pitch and keeps the same wingspan through lift-off.
- During a transfer, the observer checks camera clearance against the nearer friendly ship in view.

## Civilian traffic, December 2026

- The two freighters, tanker and fishing vessel have distinct original hulls, deck fittings and matching Reference illustrations. The tanker appears in the briefing with its new silhouette.
- On a ship you control, choose On deck to look forward from the bridge, along the working deck or over the stern. Nearby rails, supports and winches stay in view.
- The observer measures the wake at these ships' waterlines and keeps their names and camera posts private when sighted.

## Moving flight decks, December 2026

- Contact shadows now follow the hull as it pitches and rolls. Watch the wheels settle on return and the shadow soften as an aircraft lifts away.
- One reusable batch covers both airfields and ships. Each ship's own deck outline keeps the shadows off open water.

## Ship lighting, December 2026

- Soft shading gives the selected ship or submarine more depth around deckhouses, rails and other surfaces that meet. The effect is visible even in the small observer. Performance mode keeps the lower-cost materials.
- Each ship's shading is built from its own mesh. The game loads it for a single camera subject, keeps it through speed changes and releases it when the pane closes. Web builds cache these textures with the models.

## Coastline editing, December 2026

- Tracing, renaming, changing height and deleting land can be undone and redone. Return to a partial coast at the same zoom, even if it has fewer than three points.
- Changed vertices snap to the chart grid. Imported coordinates, island IDs and extra fields survive edits elsewhere.
- Charts with a width and no centre open at the local origin. A hold or reach task can also be created on those charts.

## Mission charts, December 2026

- Mission Editor now draws the same regional terrain as the briefing and command chart. A draft can show another part of the world without changing the game in progress.
- Check cursor coordinates and distance on the ruler. Use **Fit** to go back to the mission extent. Opening a different mission resets the property panel to the top.
- Battle Plans and the editor share the operations desk’s controls. Chart names have stronger outlines over land.

## Transport aircraft, December 2026

- Sixteen transport and tanker models now have individual wheels, hubs and braces. The Galaxy has four main trucks and a four-wheel nose unit. The LC-130H carries wheels in its skis.
- Watch the wheels settle onto the strip under the runway lights. A single batch of soft shadows grounds aircraft as they park, roll, lift off and touch down, even with sun shadows off.
- Added service markings to five aircraft and moved lettering clear of windows, doors and wheel housings.
- Avoid allocating sky textures for an observer that closes before its first rendered frame.

## Airfield observer, December 2026

- Select a friendly airfield in Tether and choose **At base**. The Tower, Apron and Runway views remember the chosen post, zoom and direction in a saved engagement.
- The observer parks a selection of the assigned wing at painted stands. At dusk the hangar lights illuminate the aircraft. Both eras have new pavement, smaller lights, service vehicles and building details.
- Departures roll along the strip and arriving flights settle on it. A helicopter uses the taxiway. A change in chart elevation no longer skips the visual climb after takeoff. This affects only the observer.

## Fleet Builder class selection, December 2026

- Choose ships and submarines by class on either side. Search the register by ship name, type or country, reserve quantities or fill all open places in a category. The preview shows each lead ship.
- Keep browser popups open when keyboard focus moves between the search box and its result list.
- Reload the original builder settings from a saved mission. Switching eras keeps the current draft for each period. The builder flags a smaller fleet size that cannot accommodate the chosen classes.
- Tested the original automatic selection against 64 saved reference fleets and exercised the picker through a 1,000-hull save and reload.

## Arctic Service, December 2026

- Added Ice Edge Relay and Svalbard Soundings. Change flight decks, retrieve four people in a single lift and collect two water samples with HOV Alvin. Each fictional exercise has an independent Red relay and a time limit.
- Sailing Orders now shows research craft. Dispatch to a sampling station, set its depth and pause on completion. The chart shows the active depth and time remaining. The editor can set sampling depths on named research craft.
- Both sides use the same flight and sampling rules. Computer crews keep the assigned scientific depth. The player retains manual control of the dive.

## Polar weather, December 2026

- **Weather & Time** in the mission editor now has separate controls for snowfall and drift ice. Snow falls below the clouds, floes ride the swell and loose ice parts around ships. Both effects follow the mission clock. Existing missions and ship speeds are unchanged.

## Coast Guard icebreakers, December 2026

- Sail Polar Star, Healy and Storis in the modern editor. The 1990 palette includes the Polar class and the white and orange HH-65A Dolphin. Use the visiting pad above the bow on Storis or watch a relief flight from the bridge or deck.
- Fixed a landing animation that could carry a helicopter through the bridge. The aircraft lines up above the landing circle before the vertical descent. Course, timing and saved flight positions are unchanged.

## Browser downloads, December 2026

- The browser downloads code, models and recognition artwork in separate packs. Changes to the game can reuse cached artwork. The first download includes the same models and image quality. Saved engagements stay in the same local browser library.
- A failed download now names the part that was interrupted. Choose **Try again** to reload it.

## Deep-sea craft, December 2026

- Place R/V Atlantis and [Alvin](docs/2026-12-14-alvin.png) in a modern mission or a Pigeon-class tender and Mystic in 1990. Select a submersible to see its work lights underwater. Each tender adds three deck views.
- The observer gallery now fails on a shader or engine error even if the camera framed every model correctly.

## Relief aircraft, December 2026

- Add the C-141B Starlifter, C-130H Hercules, KC-10A Extender, [CH-46D Sea Knight](docs/2026-12-14-sea-knight.png) and HH-3F Pelican to custom 1990 missions. The two helicopters can pick up survivors as well as deliver supplies.
- Fly the Coast Guard C-27J Spartan or the ski-equipped LC-130H in the modern airlift roster. The 3D view shows the skis lowering on approach.
- Refit the engine mounts on transport jets so the pods meet the wings, including the inboard pair on the C-17A.

## Finding units in large fleets, December 2026

- Press **Shift+F** to find a friendly unit by callsign, class or chart number. Filter by ship, submarine, flight, parked aircraft, shore unit or active rescue. Select every match together. The [Task Group](docs/2026-12-14-finder.png) pages through large selections in groups of twenty, with the finder always visible. The chart omits automatic previews for larger selections. **Details** still lists every unit.

## Following a rescue, December 2026

- The aircraft observer widens to keep a friendly ship's deck in view during pickup. **Hoist** follows the moving basket from the landing circle to the cabin and counts each lift. The crew, cable and work lights move with the aircraft and ship. Saves remember the close view and your previous orbit.

## After the Squall, December 2026

- Bring 18 people home from three ships and guide Mercy into South Roads in the third Pacific Lifeline exercise. Read the late call in the radio log. Both the rival and the clock can end the exercise.
- Five helicopter types and three tiltrotor variants can fly rescues. Use **F3 → Rescue** to assign a crew and check how many people still need a flight. A ship can take one pickup at a time. The score counts each person once, when the flight lands safely. The editor supports passengers, rescue goals and computer assignments.
- The fleet adds the Legend, Henry J. Kaiser and Supply classes, the research submarines Dolphin and NR-1, and five aircraft for transport and rescue work. The MV-22B, CV-22B, HC-130J, HC-144B and MH-53E have original models.
- Visit ten more bridges including the cutter and the hospital ship. Large decks can show more than one aircraft and their moving landing spots. The underwater observer now keeps the entire hull in frame as it surfaces or dives.

## Mission selection and the air wing, December 2026

- The operations desk pairs the starting chart with a still from the 3D observer. The small chart shows relief in the selected region without moving the map of an engagement in progress. Campaign progress fits at 1280 × 720. Empty Battles and My Missions shelves open directly into creation choices.
- The bridge, deck and astern cameras now work on 19 ships. Oliver Hazard Perry, Spruance and the 1990 Ticonderoga get new hulls and an SH-60B on deck.
- America, Queen Elizabeth, Charles de Gaulle and Mistral show aircraft from the player's own air wing. Their decks have new crews, night lighting, bridges and ensigns. The F-35B, F-35C and Rafale M lower their landing gear. Five more shipboard helicopters have new models and moving rotors.
- The regression runner lets the last sounds finish before quitting, including when a test raises an error.

## Aboard ship, December 2026

- In Tether, select one of twelve supported friendly ships and choose **On deck**. Look out from the bridge, stand beside the parked aircraft or watch the wake. Drag, zoom and reset each view without changing the chart selection or orbit. Saved games remember the view.
- A single helicopter can occupy the marked pad on eight smaller decks. It clears the circle for an arriving flight, even one from another ship. Parked helicopters sit on both sets of wheels, including on a listing deck.
- Carrier crews have new jerseys, helmets and tractors. The MH-60S has a new model. Seven more aircraft lower their wheels on approach.

## Spray and smoke, December 2026

- Water splashes throw up spray and leave foam that breaks up on the waves. A single batch draws up to twelve splashes. A high miss leaves the water undisturbed.
- Smoke trails keep the last visible piece when they start to fade. The edges stay in order through a bend. Smoke spreads and thins more gradually.

## Carrier decks, December 2026

- Nimitz, the 1990 Nimitz and Gerald R. Ford have new hulls, islands, galleries, deck crews and flight-deck markings. The ship name supplies the deck and island numbers. The wake meets the hull below the overhang.
- Watch one of those ships or Wasp to see a selection of its own air wing. Departures leave a space until the aircraft returns. Deck lights come up at dusk.
- Ospreys sit on their wheels after landing. A flight transferring between two ships follows the sending deck at lift-off and the receiving deck at touchdown, even when the camera follows the aircraft.

## Open water and aircraft views, December 2026

- The sea has broken wind crests, a sharper horizon from deck height and finer foam in the stern wake. The grid that showed through the water under aircraft is gone.
- Clouds drift with the wind. Climb above the mission's cloud base to see the tops below the aircraft in Tether view.
- The aircraft camera now fits nose, wings, tail and moving rotors to the pane at default zoom. It follows the outline through a turn and eases away from the wider deck view during departure.

## U.S. ship names, December 2026

- Fleet Builder can assign historical U.S. ship names and hull numbers. Extra ships in large exercises get class labels. Existing saves, authored missions and numbered Battle Plans keep their names.
- Select a ship on the editor chart to see its controls. **Names** offers unused names from that ship's class. Renaming a guide updates its followers and named objectives.
- Embarked flights with the same shortened ship name no longer share a callsign. Explicitly named flights keep priority.

## Fleet Builder hulls, December 2026

- Add a Wasp flight deck or a Whidbey Island, Harpers Ferry, Independence, Freedom or Zumwalt ship to a mission. The new decks can receive Airlift deliveries.
- The modern palette has a Los Angeles patrol boat. The 1990 palette gains Sturgeon alongside its existing Los Angeles. Each new entry has separate art for the chart, the reference viewer and the observer.

## Maritime aviation, December 2026

- Assign the HH-60W, MH-60T, MH-65E, CH-53K or KC-130J in the Mission Editor. Each can deliver cargo through Airlift.
- The CH-53K needs a large flight deck. The editor, departure check and diversion choices use the same rule.
- Each model has its own reference views. The Dolphin's tail fan turns inside its shroud.

## Large fleets, December 2026

- The clock does less work on large formations and on groups far apart. A save is checked once when you load it. Leaving a mission now uses one copy for both the autosave and recovery if loading fails.
- Fleet Builder supports 1,000 authored units across both sides. Four starting sizes set the force counts while leaving the theatre, seed and weather alone. Embarked aircraft are additional units.
- Large fleets start in independent task groups. Their chart fits the entire opening roster, and a displacement around land is reflected in the ship’s assigned station.
- In a wide view, the number on a stack shows how many ships are together. Click to select that group, double-click to zoom in, or Ctrl-click to choose one ship. The editor uses the same counts and indexes label positions by screen area.

## 3D quality, December 2026

- Choose **Options → 3D quality** or search for “3D quality” in the command palette. Automatic adjusts the observer after sustained slow frames and restores full detail on pause. Full detail and Performance hold a fixed setting.
- Chart symbols, text and controls keep their normal resolution in every mode. Selection and right-click menus follow the displayed model, even on an odd-sized pane.

## Shore air stations, December 2026

- Modern and Cold War airfields have distinct hangars, aprons, towers and service roads. Painted thresholds, worn paving and rows of lights make the runway easier to see as the sun sets.
- The ground slopes away near the edge of a site. Large airfields no longer sit on a shelf extending hundreds of meters beyond the runway.

## Weather and visibility in the 3D view, December 2026

- The coast, sky and water now meet in a common layer of haze from a ship or an aircraft. Distant lights fade without drawing bright rectangles.
- Winds move the cloud layers and turn the rain across the camera. High-altitude views show broad changes in water color under the clouds. Breaking waves concentrate foam on the crests.
- Stars have soft edges. Aircraft beacons keep their timing through pause, load and model reuse.
- Lights follow the mast, deck corners, wingtips and tail of each model. Soft fill light and warm windows keep a ship visible at night. A faint reflection moves over a submerged boat as the camera turns.
- Water close to the camera follows the swell more closely. Wide wakes keep a continuous band of broken foam across the crests.

## Pacific Lifeline campaign, December 2026

- **Marianas Relay** pairs the Guam–Saipan air bridge with a patrol by USS Ohio. **Crossdeck at Dusk** sends Ospreys to two moving decks while USS Seawolf checks in at sea. Both exercises are original and unarmed.
- The computer runs the other lane. Race control moves the submarine checkpoint once per exercise. Pace takes the place of attrition in these debriefs.
- Accepted airlift orders now earn command credit. A refused dispatch leaves the order count unchanged. Radio reports distinguish airfields from ships.
- With Carry losses on, Ohio and Blue Ridge can return in the second operation. Both are optional there.

## Airlift, December 2026

- Use **Air Operations → Airlift** to send one loaded transport to a friendly field or flight deck. See the load, time estimate, delivery and any diversion in the air board.
- A service crate shortens a later turnaround by a quarter. Each transport has a finite load. A diversion keeps the cargo aboard.
- Fleet Builder can set a delivery goal for a named base or the entire side. The computer follows a mission's airlift assignment when a suitable flight and parking space become available.

## Pacific Lifeline fleet, December 2026

- Fleet Builder adds Ohio and Seawolf submarines for patrols, plus Blue Ridge, Lewis B. Puller, Spearhead, Lewis and Clark and John Lewis support ships. All have original 3D models and reference views.
- Naval aviation adds the CMV-22B and C-40A. The Air Force adds the C-5M, C-17A, C-130J-30, KC-46A and KC-135R. The Osprey's nacelles turn as it lifts off, accelerates and comes home.
- A shore air station can now choose aircraft in the wing inspector. Previously its empty nation field hid the national aircraft.
- Invalid briefing fields and malformed nested objectives are caught before the current engagement is replaced. The editor shares those checks. Screenshots open on the selected mission unless the desk is requested.

## Sortie loadouts, December 2026

- **Air Operations → Rearm** changes the role of a ready group without launching it. The preview shows the time and stock required. Standard restores the original mission loadout.
- The whole group must fit the available stock. Its aircraft stay unavailable during service. An engagement saved during rearming keeps the chosen roles, remaining time and stock already reserved.

## Flight deck conditions, December 2026

- Rough seas, rain, restricted visibility and night change deck times on both sides. The air board reports the delay and includes the existing queue in launch estimates.
- A closed flight deck pauses departures and deck work. Aircraft go around and divert, or wait nearby when there is no open alternative. The board offers **Return & Hold** in that case.
- Flight decks have their own condition and can receive repair priority aboard ship. The condition, aircraft timers and recovery reservations continue through a save.

## Optional crew actions, December 2026

- **Aircraft initiative** lets idle flights act on identified hostiles in their own current picture. Assigned tasks and return flights keep priority. Cancel Fire pauses the option for that sortie.
- **Automatic towed arrays** lets crews handle their arrays at low speed. A manual recovery keeps the array stowed.
- Both options start off in Normal and Classic. The desk, command menu and action list share these choices. Saved engagements retain them and their manual overrides.

## Moved stations, December 2026

- In Northern Convoy and Tartus a revised handover also updates the computer commander's route. Your own course remains yours to plot.
- The scenario smoke tool now offers a full watch check in addition to its short sample.

## Campaign losses and Force scoring, December 2026

- Select **Carry losses** on Campaigns to retain losses and serious damage on returning ships. It starts off. The desk, briefing and debrief show the effects. A save or restart keeps the accepted roster.
- The most recent campaign win at 60% or better sets that operation's returning ships. Score records still keep the best result. Single operations always start fresh.
- Each aircraft lost costs double its usual value in Force. The 20-point total and enemy Attrition are unchanged. The assessment only charges damage suffered on this watch.

## Mission files and restarts, December 2026

- A mission that names unknown equipment now tells you which entry needs attention. The check includes embarked aircraft, stock and alternate arrivals. An unavailable mission leaves the current game untouched.
- After loading a saved engagement, Restart can use the copy inside the save if its source mission was removed. An available source still takes precedence.
- Headless tests run with their own library, log, saves and settings.

## Opposed Battle Plans, December 2026

- The two computer commanders in a generated battle now have a recognition brief and routes that bring the fleets together. They still need their own sightings. A class that either side might use in 1990 has no automatic allegiance.
- Breakthrough sends BLUE 01 past the opposing column to an exit 80 nm away. Choose a four to six hour deadline. Hold out starts its countdown at the first hostile surface fix and saves that start time.
- Sea control leaves the generator. Contested holds remain available in the editor and in saved missions. The largest fleet size is now Task force.
- Fleet Builder no longer offers Harbor Relief. Missions you saved or edited continue to open. The coastal chart used by the editor tests is a private fixture outside the game.

## Filler content removed, December 2026

The no-opponent missions, toy equipment and invented craft that arrived over the last few releases are cut, Survey Relay among them. They were not fleet command: nothing in them fought back, and one rule written for them had changed air combat everywhere.

- **Six missions are gone:** Twin Gates (`battle_twin_gates`), Reef Run (`battle_reef_run`), Night Relay (`battle_night_relay`), Storm Watch (`storm_watch`), Flight School (`flight_school`) and Survey Relay (`survey_relay`). They were skiff races, a rescue, a signal circuit and a float survey with no enemy. Eleven missions ship: the seven operations and four training missions. The Battles shelf stays as the home of the battle planner and lists the battles you save from it.
- **Eleven invented craft are gone** from the editor and Reference: the Meridian flagship (`ex_flagship_meridian`), Breakwater cutter (`ex_cutter_breakwater`), Raptor racing catamaran (`ex_skiff_raptor`), Kestrel Bay ferry (`ex_ferry_kestrel_bay`), Lantern tender (`ex_tender_lantern`), Tideway tug (`ex_tug_tideway`), Solace hospital ship (`ex_hospital_solace`), and the Comet, Manta, Petrel and Swiftwing aircraft (`ex_air_comet`, `ex_air_manta`, `ex_air_petrel`, `ex_air_swiftwing`). The catalogue is 144 platforms and 148 weapons. The real support platforms stay: San Antonio, USNS Mercy, the C-2A and the HC-130J.
- **San Antonio carries her class’s self-defence fit.** She was added as a relief ship with nothing aboard. She now has two RAM launchers (42 rounds), an AN/SPS-48 air-search radar, AN/SLQ-32, decoys and a towed Nixie, recorded as the America class records them. Her 30 mm guns and the HC-130J’s surface-search radar are not in the catalogue, so they are left out and the HC-130J keeps its navigation radar. In the Harbor Relief starter, and in a mission of your own that places her without editing her fit, she sails with the RAM magazine; a saved engagement keeps what it was saved with.
- **Three pieces of exercise equipment are gone:** Prism Guard (`ex_prism_guard`), a shield that absorbed one hit, and the Signal Dart (`ex_signal_dart`) and Beacon Burst (`ex_beacon_burst`) chart markers, with the **Arm Prism Guard** order, the two menu items that released a marker and the signal marks they left on the chart.
- **Survey Relay’s own rules are gone with it:** the float rings on the chart, the wind shift that moved them, the checkpoint saved at the first mark and **Retry from Handoff** in the debrief, the briefing that opened on **Start Paused**, the training link that kept its boat in contact, and the points-per-objective score (`objective_points`). Every mission is scored by mission effectiveness again.
- **Two station-task options are gone,** both used only by Storm Watch: the speed limit inside a hold area (`max_speed_kn`) and the life rafts drawn in the 3D view (`scene_marker`). Timed, counted and contested holds, named areas and Sailing Orders are unchanged.
- **Fleet Builder no longer offers Start with empty magazines,** which stripped every magazine and replaced the victory condition with a 30-minute wait. Emptying one unit’s magazines, editing its rounds and restoring its **Standard fit** are unchanged.
- Every hull sits at the standard waterline in the 3D view again. The per-class draught existed only for five of the removed hulls.
- **Restored: one hit brings an aircraft down.** Since November an airborne aircraft above half health kept 30% of its health after any hit, a damaged crew turned for home by itself and finishing turnaround repaired the airframe. The rule was written for Flight School but applied to every operation, so every surface-to-air and air-to-air engagement needed two hits and magazines and salvo sizes were out. The earlier rule is back: a warhead that reaches an aircraft destroys it, whatever its rating against a hull. Aircraft no longer return for repairs by themselves, and turnaround refuels and rearms without repairing.

Saved engagements and your own missions:

- A saved engagement from any of the six removed missions, a Survey Relay handoff checkpoint included, or from a mission of your own that used a removed craft, is refused when you load it, and the reason is given (“Saved engagement uses platform 'ex_…', which this build does not have”). Nothing else is affected.
- Every other saved engagement loads and continues. A shield flag on an aircraft, a signal mark on the chart and a speed limit or scene marker on a station task are dropped on loading and the rest is kept. An aircraft saved damaged stays damaged.
- The commander’s log keeps its entries for the removed missions. The desk and the campaigns ignore them.
- A mission of your own that places a removed craft stays on **My Missions** but is not started with those units missing. **Accept** is off and the desk names the platform and the unit (“Mission uses platform 'ex_…' (Swift 1), which this build does not have”). **Edit Copy** opens it in the editor, which names the unit (“Unknown platform on …”) when you save until it is replaced or deleted. The engagement you were commanding is left as it was.
- A mission built with **Start with empty magazines** keeps its empty magazines and its 30-minute objective, and is still playable and editable.

Not changed in this pass:

- Everything else that arrived with Survey Relay stays and is described in the next two entries: the underwater view, aircraft that bank and lower their gear, the observer’s sound, the new Virginia, F-14A and Seahawk models, following a flight, replay links in the debrief, submarine request review, repair priorities and stale-report ages.
- The Battle Plans generator is untouched, including its Sea control and Breakthrough goals. It has a known problem: a generated battle can pass without either side identifying the other, so no shot is fired.
- The Harbor Relief starter remains in Fleet Builder.

## Underwater views and animated aircraft, December 2026

- Virginia, F-14A and Seahawk have new models and matching reference art. Aircraft bank, pitch and lower their gear. The large observer changes its sound as you move between aircraft and submarines.
- Follow a connected boat beneath the waves. Select **Surface** to return above the water. The observer switches to the last report if the link drops.
- Use **Air Operations** to follow a flight while keeping another unit selected. Select a flight report or an objective in the debrief to open that moment in Chart Replay.
- Review submarine requests by name and time, withdraw pending requests and compare repair estimates before changing priorities.
- Fixed a WebGL error when expanding or shrinking the 3D view on a chart with islands.

## Damage control and contact reports, December 2026

- Choose a repair priority for a ship or submarine. Saved engagements keep that choice.
- Check the age of a stale report and compare its last measured position with the estimate on the chart.
- Hulls follow the same swell as the sea surface. Wakes scale with ship width.
- The operations desk now groups the first mission, campaign and saved engagements together. Switching from Air Operations to another chart tool releases the planning pause.

## Battle Plans and Storm Watch, December 2026

- Select **Battles → New Battle** to build a match. Name it, choose one of five goals, set both fleets, preview the chart and play or edit the draft. Keep the seed to repeat the same draw. My Missions numbers copies that share a title.
- Try Twin Gates, Reef Run and Night Relay against a rival fleet. In Storm Watch, coordinate three ships to rescue 26 passengers before time runs out.
- Search the mission desk and use **Edit Copy** to make a new scenario from a favorite. All 12 earlier missions keep their original IDs and have revised briefings.
- Set weather, time of day and wind in the editor. Add a speed limit or a contest between fleets to a station task. Schedule radio messages by time or completion of an earlier objective.
- The editor now warns when a task needs more ships or aircraft than you selected. Scheduled arrivals count toward the total.
- Press **O** for Sailing Orders. Check arrival estimates, preview a route and dispatch a ship to a station. The game remembers the option to pause at completed stations when you save and reload a watch.
- Five original ships and two aircraft join the exercise fleet. The 3D view adds life rafts, revised wakes, new water and sky shading and clearer shorelines.
- Fixed detours on small charts, incorrect chart widths in the editor and a drawing error when opening a copied mission.

## Classic command and chart replay, December 2026

- New players start with Classic gameplay. Your saved rules and your choice of keyboard layout stay in place.
- Start Paused opens the chart for planning. The operations desk offers Saved Games and shows your next Northern Flank mission.
- Drag a waypoint or patrol corner to revise a route. Press Esc to abandon the edit. Completing a route keeps earlier turns, and ships and helicopters slow before their final stop.
- With the standard controls, Ctrl-drag frames an area of the chart. Place names and range captions leave room for track numbers.
- Each 3D camera keeps its own zoom. Middle-click resets the active camera.
- Chart Replay lets you play or scrub through the reports you had during a mission. Loading a save starts a new recording. Long watches use wider sampling intervals to limit memory use.

## Aircraft survival and Flight School, November 2026

- Healthy airborne aircraft survive their first heavy hit. Light hits do their ordinary game damage, and a crew at half health or less calls for a return. Finishing turnaround repairs the airframe and its systems.
- Flight School opens with a Swiftwing trainer already airborne. Fly the circuit, try its single-charge Prism Guard, mark the chart using the aircraft’s Signal Dart or the tender’s Beacon Burst, and recover at the runway.
- Four original Exercise Fleet platforms are available in the editor and Reference viewer. The Petrel operates from shore, the Swiftwing also fits catapult decks, and the Lantern tender hosts two helicopters. The Kestrel Bay is a twin-hull expedition ferry.

## Harbor Relief and scenario editing, November 2026

- Fleet Builder opens an editable six-unit harbor relief mission. Bring the ships to station, survey the approach, recover both transports and make an optional helicopter deck visit.
- Aircraft can be selected directly on the editor chart. Home assignments show available berths and respect arrival times. An empty search clears the placement tool.
- A ship drag or objective-area move takes one undo step. Reach and hold areas can carry names on the editor and command charts. Changing one task setting preserves its named units, recovery facility and optional status.

## Support fleet and recognition graphics, November 2026

- Four modern platforms join the editor and F7 Reference. The San Antonio-class transport dock and Mercy-class hospital ship can host helicopters. The C-2A Greyhound can use a catapult carrier or runway, and the Coast Guard HC-130J flies from shore.
- Aircraft in the live view are scaled from nose to tail, and the camera accounts for their wingspan. The two new transports have individual propellers that turn in flight and freeze when paused.
- A softer grid, shaded backdrop and studio lighting make pale flight decks and dark hulls easier to read in Reference. Moving ships leave a broken foam trail that fades into disturbed water.

## Fleet workshop and ship view, November 2026

- Fleet Builder accepts up to 300 authored units across both sides and displays the total as you edit. Unit Roster finds individual hulls and arrivals. Batch placement and cloning use one undo step and report when the whole batch cannot fit.
- A generated fleet can start a timed watch with empty magazines. Individual hulls have empty and standard-fit presets. Editing an aircraft type’s total preserves the settings of its separate squadrons.
- Opening or importing a mission starts its own undo history. Renaming a ship updates references to it. Scenario saves use staged writes so a failed overwrite can recover the previous file.
- The debrief counts offensive and defensive rounds, decoys expended, detected incoming rounds and rounds stopped by the force.
- The 3D sea, clouds, rain, hull motion and foam follow the mission clock through pause, time compression and restore. Clouds and surface patterns drift downwind.

## Overhaul, November 2026

A review of the whole game after M43, fixed area by area and then in rounds of repairs. Each line is one change a player or developer would notice.

### Orders and the clock

- An attack or investigation no longer stops the ship: she fires when in reach without touching her plan, closes briskly, keeps way on and goes back to the interrupted route, speed or station when the task ends. The radio says when a platform resumes its route, and task results stay on the readout after a return to station.
- The standing attack chooses the weapon a captain would: the gun at small craft inside its reach, otherwise the cheapest round meant for the target that reaches with margin.
- A salvo is sized to what the plot's reported class and damage estimate say is left of the contact, allowing for the class's close-in and area defences: a defended corvette still gets a full salvo, a badly hurt one a pair and an undefended boat one round. A group attack's default budget is sized once for the group, never more than a salvo from each ship.
- Right-click investigates any contact of unknown allegiance, and **Identify contact** is offered on all of them, including an unknown of known class.
- A contact's menu has **Designate**: the commander can enter it as hostile, neutral, friendly or unknown, and the call stands until changed.
- With land in the line of fire a ship moves to the nearest point she can reach that clears it, and a standing attack whose line of fire holds a neutral holds fire and keeps the task while the traffic clears, and says so.
- A torpedo attack begun too close first opens beyond the weapon's enable run and a margin, and Weapon Control's range column starts a torpedo at that range.
- A move routed round a coast says so instead of warning of land on the course, a refused move or group order names the platform and gives the reason, and the radio says when chaff, flares or a decoy are fired with no seeker of their kind in reach.
- The Orders board's COURSE box shows the course the hooked ship, or a group's lead, is steering, leaving alone a figure the commander is setting.
- An optional **Classic keys** layout, off by default, turned on from the Gameplay menu and kept in the user settings: P pauses, T steps the time scale, Tab hooks the next platform, B or L sends aircraft home, E arms an engage cursor, Shift+C sets emission control, Shift+1 to 3 set a third, two thirds or all of each platform's top speed, Shift+7 to 9 set height or depth, the number row recalls the groups saved with Ctrl+1 to 9, Space hooks the platform heard last on the radio, and Ctrl+click or Ctrl+right-click zooms the chart in or out on the point. The H board and the Actions shortcuts follow the layout in use.
- The command bar and the data display show the rate the clock is achieving beside the rate asked for when it falls under nine tenths of it (60x > 18x).
- Time compression drops to real time once per engagement. A new electronic-support line not held hostile is called and plotted without dropping it; inbound weapons, hits, radar, sonar and visual contacts and anything hostile still do.
- Once a mission has ended its clock stays stopped after the debrief is put away: Space, the Classic P, the pause action, the watch time button and a closing board no longer start it, and the radio says why.
- Command keys are not taken from a focused text field.

### The chart and the command screen

- The chart, the inbound warnings and the opening hook show the force's picture, whatever is hooked, and the hook stays on a contact as one picture hands it to another.
- The chart opens on the player's ships at command scale unless the scenario sets a focus, **Home** fits the same frame, and the coverage layer starts off.
- A bearing-only contact is drawn as a line from the unit that hears it, with its number at the end.
- A **Filters** submenu shows or hides hostile, allied, neutral and unknown contacts, routes and the range grid.
- A **Chart marks** submenu lays labelled marks, range circles fixed on a chosen point and corridors of a chosen width; they are kept with the saved picture.
- The radio line has a band of its own in a light wash: chart names, captions and track numbers are placed clear of it, and a number that would fall under it stands clear on a leader.
- Patrol, ring, CPA and time-to-go captions are placed with alternatives instead of printed over each other, as are the caption of a boat awaiting check-in and the label of a fixed range circle; contacts on one spot share one label, and an airframe on a mission station leaves the naming to the mission's ring. A caption whose place changes between placements is placed afresh, which ends a crash in the label placer.
- The hooked platform's number stands six pixels clear of its brackets, and chart numbers keep five pixels above and below each other, so two in neighbouring corners no longer stack between both symbols.
- An intercept is drawn as a line from the deck to its contact, as a strike is, with no hold ring to drag; a torpedo's minimum-range ring and legend give the range inside which the shot is refused.
- A right-click on the regional display sends the hooked platforms there, **Shift** adding a leg, and says why when it cannot.
- A right-click in the 3D view opens the hooked platform's menu, hooking an own ship under the cursor first as the chart does; on a contact it opens that contact's attack and investigate menu.
- Shore installations in the 3D view keep their earthworks and hardstand, stand on a graded earth platform at the highest ground under their footprint, and are drawn at the size their models are built to, an air station with a 2,400 m runway.
- Every status board on every tab docks on the foot of the chart at its content's height and fits inside it at 100, 110 and 125 percent interface size, scrolling where a page does not fit, so the plot stays in view while orders are given. The key list wraps to fit the window.
- An **Assessment** board, also offered in the chart menu and Actions, shows the running mission effectiveness, both sides' losses and each task's state.
- The air-defence board names rounds by their short names, shows as many inbound rows as it has room for, counts ballistic-capable rounds beside the SAMs and calls gunfire gunfire.
- Weapon Control, Fleet Operations, Air Operations, the status boards, Actions and the key list share one dialog header with one CLOSE at the right, and Fleet Operations and Weapon Control stand as tall as their rows.
- The weapons posture, mixed states and comms severities on the grey chrome use inks that read at 4.5:1.
- The data display credits a plot to the sensor and evidence that made it, and the readout has its own right-click menu.
- The rounds of a salvo shot down, decoyed or missed at one contact are one radio line, sent once none of that weapon from its shooters is still queued or flying at it. The salvo receipt says what is away and what is on the launcher, and the firing board keeps the running group's budget.
- Gunfire on the force is called once a shoot as UNDER GUNFIRE, without the missile alarm; the command guide then says the ship is under gunfire and how to answer it, and the **X** cue counts the rounds held waiting for clearance.
- A hit on a contact held as neutral or friendly, or an own round hitting an unidentified ship it was not fired at, is an alert naming it.
- A ship of the force on fire or flooding reports her damage-control state and hull every three minutes until the casualty is over. The coast, self-defence emission, torpedo decoy, towed array, dipping sonar and submarine initiative reports of the commander's own ships are on the radio.
- A unit that is deep or off the link reports the contacts on its own picture on the radio, once per contact, and a boat calls her own contacts without waiting for a signal.

### Sensors

- Passive contacts are ranged from the reach they were heard at and from bearing rate across a turn, with an uncertainty to match, and a contact's last range is carried forward on new bearings instead of jumping to a nominal guess.
- A lost bearing range comes back only from a solution that has stood 20 s, a marginal one is closed on at the contact's pace, giving a range up never shrinks the ellipse, and a one-listener range is withheld when the bearings show the contact has turned.
- Within one sensor cycle a bare bearing never displaces a range, a marginal first range waits five seconds before it is taken, and a plot that a range put beyond the end of a bearing line stays there, so crossed intercepts on an aircraft no longer throw the plot a hundred miles out along the line and back.
- A measured plot has its domain on the first look, so weapons can be laid on it at once; a missile-quality plot needs a sound range solution. Aircraft are fixed from intercepts only on lines taken together, and the first radar plot is taken outright.
- Lost contacts age by what they are. A contact found again where it was keeps what was known of it, one found elsewhere gets a new number, and a stale plot that is hit leaves a datum.
- Fixed sites and contacts known to stand ashore get no course or speed and are never dead-reckoned, and an estimated plot closes on a reworked solution no faster than the contact could travel.
- Lookouts recognise along the sight line, class before name. A look reads a contact's colours only close enough to read its name, or from further off once the lookout has held it in sight for 20 s, and broken cloud hides what is above its base from a lookout below. The track file says what evidence would classify a contact.
- A pinging dipping sonar can be heard, sea state and damage affect ping intercepts and sonobuoys, a submerged boat's ESM is deaf, and a contact's radiating state expires.
- A ship with her radar off is warned of inbound missiles by ESM on a searching seeker and by eye at close range.
- An aircraft with a datalink keeps no private picture, and a dipping helicopter localises its own bearing from the dip.
- The Mohajer-6's radar signature is rated by the fourth-root radar law, so a radiating destroyer holds the drone at about 60 nm instead of 16.
- The escorts carry the hull sonars they are built with, every surface ship has her own radiated noise, submarine and towed-array hearing is longer, dipping sets are shorter, and a lookout no longer out-sees a radar against boats.

### Weapons and defence

- Seekers take the designated contact or the unit nearest the aim point, never their own side, and look before they lock; a seeker that opens on the rail is range-gated on its aim point, so a merchant crossing beside the shooter is not taken.
- A shot with a held neutral or ally in the seeker basket is refused. Automatic Weapons Free SAM fire holds for an own aircraft in the basket only when she shares the hostile plot's height band.
- A missile or gun shot at a stale plot is refused with NO CURRENT FIX; torpedoes, anti-radiation rounds and sites ashore may still fire on one.
- A round whose target is gone searches a few seeker radii on, then ends TARGET LOST; a missile at an aircraft coasts through a short break in guidance; an anti-radiation round homing on an emitter that went silent ends when its range is spent.
- Every naval gun from 57 mm to 130 mm can be laid on a ship, a contact ashore or an aircraft. Shells are on the missiles' damage scale by calibre, accuracy depends on range and target speed and falls to a quarter at full reach, and a shell resolves where it passes its target instead of circling it.
- Ballistic missiles dive and can miss. The shared launcher timer is split into salvo spacing and a short cell service, so interceptors are not held behind a queued strike.
- A tube-launched heavyweight is steered down its wire on the firer's held track while the firer is afloat and holds the contact. A torpedo with nothing in its seeker weaves either side of its course, and one that reaches its aim point empty searches a figure of eight about it for 150 s and ends NO ACQUISITION instead of running out its battery.
- A torpedo shot from inside its enable run is refused as TOO CLOSE, and every torpedo's minimum range is beyond its enable run. Decoy resistance is rated by seeker generation, and the Rastrub and Yu-8 fly out as rocket-thrown weapons.
- A torpedo's hit chance falls for the target's speed only when her side has heard it and she is running from it. Decoys break an acoustic torpedo's lock instead of deleting it: it circles where it lost the ship and usually ends DECOYED. Wake-homers ignore decoys.
- A ship's torpedo-defence fit warns of a torpedo inside three miles, sonar or none. On automatic countermeasures she turns away as soon as she holds a torpedo coming at her, and lays acoustic decoys each reload while it is still homing on her.
- Missile defence limits interceptors in the air at a round across the force, not rounds ever fired: leakers are re-engaged, shoot-look-shoot, cheapest layer first, ballistic-capable rounds are kept back, and guns fire every cycle. A detected round with no lock is engaged on detection if its course brings a ship inside its seeker's reach.
- Weapons Hold stops attacks only: a holding ship still fires interceptors, guns and anti-torpedo rounds at weapons threatening the force.
- Manual missile defence leaves the point-defence missiles and guns to the crew, and its summary on the desk, the briefing and Actions says that only the area SAMs wait for the order. **X** with no round named clears the whole raid until the sky is quiet or weapons are put on hold, and goes to the whole force when no missile-defence ship is hooked.
- Weapons Free against aircraft keeps one round in the air at a track across the force, a pair only at a fast closing jet.
- The crew lights a radar the commander put out only against a round coming at that ship, says so, and puts it out again once the threat has passed unless the commander has ordered the radar since; under a silent emissions order she holds fire and says so once a raid.
- A hull with ASW rockets and tubes states one anti-submarine reach on the weapons line.

### Aircraft

- A CAP turns on a hostile coming in on it and commits on a raid closing on it or on what it covers only when it can shoot inside its leash and out of hostile ship missile cover; the same test recalls it, with a break-off. It is sent only 5 nm inside the reach it is kept to, kept on a closing raid until the raid's course opens, never sent on an air position worked up from bearings alone, and a fighter just recalled is not sent out again until it is back on station or two minutes have passed, so it no longer flaps. A fighter busy with one hostile turns to another only for one well nearer, and a CAP's look at an unknown aircraft is sent only on a radar fix.
- A CAP fighter breaks once a missile it can see coming is 40 s from it, a break called on the net as a warning, and takes up its attack again afterwards. A raid that would have its shot away first is waited for over the station instead of flown out to meet.
- A CAP circuit moved out of a ship's missile cover is laid 3 nm wider than it need be and moved again only when it is no longer clear, so a wandering plot no longer flips the airframe on it between on station and transiting.
- A CAP ordered without a pursuit may chase 60 nm past its ring, a revision that names no pursuit keeps the mission's own, and a CAP flies a square inscribed in its ring, a section on offset circuits.
- **Intercept with fighters** keeps the raid: the fighters go for that contact at dash, fire and come home, with no station ring.
- The ready alert scrambles on a raid closing inside 220 nm, with a pursuit that reaches it, even while a CAP is up that is not going for that raid.
- Reconnaissance leaves hostile contacts alone, an unarmed sensor aircraft flies at least 40 nm off any ship not known to be harmless, and a scouting or shadowing aircraft keeps outside the known missile cover of the ships it watches. A quick look at a ship goes to a helicopter or an armed jet.
- Strike aircraft hold off after release and hold where a task ends, turn for home once a fire-and-forget salvo is away, and a fixed-wing aircraft held from firing by a neutral in the line of fire or a busy launcher holds off on its own side instead of flying over the target. Aircraft fly their tasks at no less than cruise speed.
- The deck calls down the waiting aircraft with the least fuel to spare first, and a carrier lands helicopters on a spot of their own close astern, so a recall runs nobody dry. A helicopter queued behind a busy carrier deck waits for the flight deck, not the catapults.
- Fixed-wing aircraft leave the deck with flying speed and a little height on the ship's heading, and a section goes off 15 s apart, so the wingman is a second symbol. Aircraft of a section that finish a task together hold on their own patterns 2 nm apart, along the diagonal as their station circuits are.
- An aircraft keeps her terrain clearance over every raster cell of her next two minutes of track, and altitude orders are held to a per-type minimum above the sea.
- A refused launch names the deck's facility (runways, flight deck, launch spots, catapults), and a mission whose aircraft were all lost ends 'All aircraft lost'.
- The Air Operations dialog stands as tall as what it shows, with the mission plan beside the deck list, both at least six rows deep at 1600 x 900 and at 125 percent, and the order receipt in a fixed footer; on a window too narrow for both the deck goes under the plan.
- In Air Operations a mission the chosen aircraft cannot fly opens on a type on deck that can, an assigned station or target is spent with its mission, options a strike cannot use show clear as well as greyed, the button names the type after an accepted launch, and a new engagement opens on a clean receipt.

### Ships and submarines

- Ships route round the coast by sea. A hull the coast holds stops and reports it, and a line of fire is cleared against the coastline itself.
- A hull coming round with the shore on the short side of her turn comes round the other way, and one held against a coast is not laid back along it, so holding a range off Musandam no longer leaves a destroyer creeping along the beach.
- Station keeping steers for a station led by the guide's velocity, and the guide paces the group a few knots under its slowest consort.
- A screen escort fires on an attack from her station and closes only while the firing point lies within 3 nm of it, and a hull gives up a chase the plot says she cannot win, so an attack never takes her out of the screen for the rest of the mission.
- A helm order to a formation escort interrupts her station instead of ending it, so **S** takes her back and **Rejoin formation** is offered. A speed order to a consort keeping station is refused with a reason, and a consort firing from her station inherits a lost guide's route.
- A course order to a ship lying stopped gets way on, and a last waypoint inside the turning circle is reached by coming round to it, not dropped.
- A unit on a scenario's two-corner patrol line can go back to it after a task and take a new speed on it; only a circuit the commander lays needs three corners.
- A helm or task order keeps a towed array streamed; only evasion or too much speed recovers it, and an unordered recovery is reported.
- Under Classic rules a boat out of touch turns away from a torpedo she hears and snorkels by herself at a critical battery, reporting it at her next check-in. Evade and decoy orders are never queued, and a snorkel order delivered in a check-in window keeps her up to charge.
- A boat on a breakout route gets out of the way of a torpedo running at her, then takes up the route again, and a boat already found may shoot back beyond the transit's torpedo range.
- A boat holding only a bearing works legs either side of it for a solution, and a wire-guided torpedo goes on a rough range well inside its reach.

### The enemy

- An AI ship under fire answers any hostile it holds and can reach, whatever its plan is waiting for, and keeps shooting while it turns away from a round.
- The AI picks shots with the launcher's own test and falls through to the next weapon when one is refused.
- A ship patrolling with her radar off that is hit, or sees a round coming, radiates until the shooting has stopped for a while.
- The enemy fires on a range worked from bearings only while its crew's solution still gives it and once the range has stood a minute, not on one carried on after the solution fell apart.
- The enemy trims its doctrine volley when its own plot says fewer rounds will do, sizing it from the reported class and damage estimate as the player's ships do, so a crippled ship is sent a round or two.

### Missions

- Mission effectiveness grades conduct as well as outcome. A victory won with no order that put the force to work, while an enemy was at sea, earns a quarter of the task; emission, rules-of-engagement and automation settings do not count as command.
- Each hit the force lands on a neutral is a civilian incident and each on its own ships fratricide, 10 apiece whatever the damage; rounds far beyond what their targets were worth cost up to 10; and the share of the mission a formation escort spent more than 1.5 nm off her station costs up to 20.
- The debrief lists every civilian incident by vessel, as the plot knew her when she was hit, with the weapon and the mission minute, beside the neutrals sunk; such a hit is not also counted as a hit scored, and an uncommanded victory is marked "(no orders)" on the effectiveness line.
- A scenario unit can start with weapons held or tight, and an operation's event can set a side's weapons posture, so a battery can be in the battle from the start with weapons tight until an event frees it.
- Every operation opens with its guide on her route (a watch carrier on a 25 nm circuit), the escorts formed on her where the builder placed them and the pickets on their own lines, so **Return to Station** means something from the first second.
- In Hormuz the Qeshm battery comes out of its hide after 10-15 minutes and the ballistic battery after 15-25 minutes, once a drone has reported a tanker (by 40-50 minutes at the latest), so the convoy forms before the first salvo; the UKMTO fire-mission warning follows the ballistic battery.
- In Hormuz, shooting down both Mohajer drones is a bonus task from the first second, so killing them early, as the first orders advise, is credited as a late kill is; killing both before the ballistic battery comes up still calls off the drone-spotted fire mission, though the battery can still fire on what its own plot holds.
- The Iceland-Faroe Barrier is laid out at sea scale: the Victor III opens 24 nm up one of three lanes 22 nm apart, beyond either ship's hearing, and breaks out into a broad exit inside a six-hour watch.
- Nicholas in the convoy and Spruance in the carrier watch open radiating, and the North Cape Kilo starts inside the screen, as the briefing says.

### The front end

- One shared question comes before work is thrown away: leaving or restarting a running engagement from the desk, SAVE AND PLAY in the editor, **Ctrl+F10** (one press, as the key list now says), the Actions restart and the debrief's RESTART ask first and autosave the engagement; deleting a saved engagement asks; the editor's NEW asks and is an undo step; a quickload or load autosaves the engagement it replaces.
- A question left on a screen that closes goes with it, keeping the work, and takes no keys while unseen.
- **Esc** or **F1** returns from the pre-mission briefing to the desk; the debrief stays up under **Space** and reopens with **F1**, the chart menu or Actions.
- The desk's ACCEPT and CANCEL are worded buttons, a disabled one is visibly out, a locked campaign step names the win that opens it, and the GAMEPLAY summary wraps. The operation list stands as tall as its rows and hands the spare height to the orders box.
- The Reference runs by nation and kind under headings, with the air stations of no one navy under SHORE AND SHARED after every navy, opens scrolled to the flagship, counts in words, and gives every platform a general block (speed, reach, ceiling or depth, countermeasures) and every weapon its speed, warhead and seeker in words. The 1990 merchantman stands with the other civil shipping under one heading. On a short screen it takes a compact sheet, as the desk and briefing do.
- The debrief card is sized from the screen, its results and the exchange-and-log column read side by side, tile notes wrap, the results take the focus, and a short screen's tighter spacing keeps the results whole.
- The overview map on the desk and the briefing places the own force before the place names, so a name moves a line clear of the ships instead of printing across them.
- The front end's dialogs and the confirmation share the in-mission dialog header, the briefing guide is a tick box beside its words, the editor's mission drop-down is the height of its other controls, and the F3 help line names the Air Operations dialog's real controls.

### Performance

- The sensor cycle weighs a sonar or lookout pair only inside some reach, files a linked unit's reports once in the shared plot, finds bearing samples through a per-track index, trims crossed fixes and lets pairs beyond every horizon go; the profiler shows its set-up and lookout pass.
- The sensor cycle is spread over the four ticks of its second, its observers dealt to the ticks by the reports each filed last time, heaviest first, and merged as one cycle; a cycle with little work runs whole in its first slice, and jammers are looked for only among the units fitted with one.
- A fast contact's bearings are crossed once for all the lines filed at one moment instead of once per listener, and again once half its listeners have filed since the last fix, so a raid heard by a whole force no longer costs the square of its listeners.
- The air defence step works the player's side with the rest of the defence step and the other sides half a second later, and the AI commanders think in two turns half a second apart, so neither step lands whole in one tick of a large battle.
- Each per-tick unit step runs only for the units it applies to. Seeded state dumps of two scenarios were byte-identical before and after that change.
- The chart's moving marks (threat rings, flashes, the red edge of a hit, the radio fade) are drawn on a layer of their own every frame, and the plot under them only on a simulation tick, a view change or the idle rate. The coastline is stroked on its own layer when the view moves, shifted rather than re-projected on a pan, and the own-unit list is built once per chart draw.
- The 3D view builds entries and sight-line tests only for the nearest units within its reach (a 321-unit fleet: 13.8 ms average, 77 ms worst before; 5.8 and 11 ms after), and the readiness bars and recognition card redraw only on a change.
- An autosave captures the engagement in one frame and encodes, compresses and writes it over the next ones, on a worker thread where there are threads and a stage a frame where there are none (Taiwan Strait at 1500 s: longest frame 172 ms before, 136 ms after). A capture reads each script's variable list once and copies a dictionary of plain values whole, so a 48-a-side fleet is captured in about 50 ms instead of 200.
- The `--perf` report says what rate the clock showed beside what was delivered. `--perf-autosave=S` forces an autosave inside the sample, after the harness has taken command, and says why when one is not written; `--perf-hold-rate` keeps the clock at the rate `--run` set through the sample, so an operation whose events drop it to real time can still be measured at speed.

### Measured

Before (the code ahead of the overhaul) against after (the release), on one otherwise idle 4-core machine, one process at a time, each timing taken twice (run 1 / run 2). The battles are not the same battles: the overhaul changed what ships and the AI do, so where a difference is the simulation doing different work rather than running faster, it says so. The battle counts come from the state dump of the same seeded run, and both runs of each tree dumped the same counts.

Headless, an hour from the start of each scenario (seed 2, both sides on the AI, `--fastforward=3600 --dump`), in simulated seconds per wall second:

| Scenario | Before | After | Note |
|---|---|---|---|
| aegis_bastion | 35.9 / 33.5 | 58.3 / 58.4 | Not like for like: after, the hour holds 10 weapon commits, 8 own and 8 hostile rounds against 29, 37 and 16 before (16 rounds still in flight at the end before, 2 after). Much of the gain is less fighting. |
| pacific_02_taiwan_strait | 17.2 / 17.7 | 27.4 / 29.6 | A comparable battle with more defending after (35 commits against 38, 38 own rounds against 44, but 28 hostile rounds against 18 and 28 missile-defence launches against 0), so the gain is real. |
| gulf_01_hormuz | 89.3 / 93.7 | 111.4 / 119.5 | Different work: after, 7 commits against 12, 12 own rounds against 14, 12 hostile rounds and 8 contacts against none, but 18 defence launches against 46, and the two Mohajer drones are still up where before they were shot down. Probably a real gain, not a clean one. |
| med_01_tartus | 56.6 / 63.0 | 53.4 / 59.1 | A similar battle (29 commits against 31, 27 own rounds against 25, 24 hostile each). No gain: after is a few per cent slower in both runs, about the size of the run-to-run spread. |
| cold_war_03_carrier | 86.7 / 101.3 | 141.0 / 140.7 | A similar battle, a little busier after (10 commits against 7, 7 own rounds against 5, 14 hostile against 13, 50 defence launches against 48). Real gain. |

The sensor cycle late in the Taiwan Strait (`tools/measure_sensor_cycle.gd --paths=optimized --repeats=3`: seed 42, from 2400 s; the median of three, run 1 / run 2; the after save rebuilt from the release with `--fresh`). The saves at 2400 s are different battles: after, the side's reports go into 4 shared track pictures (59 tracks) instead of 68 per-unit pictures (501 tracks), RED has 14 engageable units against 10 (8 radiating against 3), and 8 weapons are in flight against 1.

| | Before | After |
|---|---|---|
| sensor cycle mean, ms | 18.89 / 18.51 | 23.22 / 24.65 |
| sensor cycle p95, ms | 26.37 / 24.70 | 35.11 / 37.87 |
| radar / ESM / sonar / tracks / weapons, ms per cycle (run 1) | 4.10 / 6.11 / 1.71 / 0.91 / 0.19 | 4.10 / 13.97 / 0.73 / 0.09 / 0.87 |
| tick mean, ms | 16.62 / 16.18 | 11.01 / 11.68 |
| tick p95, ms | 58.96 / 58.19 | 22.21 / 23.89 |
| stepped, 600 s | 15.0x / 15.5x | 22.7x / 21.4x |
| 60x clock, frame budget on | 14.6x / 15.5x | 19.1x / 18.1x |
| 60x clock, no budget | 14.3x / 15.9x | 19.6x / 18.8x |
| order to next frame, budget on, mean ms | 66 / 64 | 58 / 58 |
| tick carrying an order batch, ms | 3.87 / 4.24 | 12.39 / 12.47 |

The cycle itself costs about a quarter to a third more in this battle and its tail is longer, almost all of it ESM, which costs more than twice as much with more than twice as many RED emitters and eight rounds in the air; radar is unchanged and sonar and the track pictures are cheaper. The tick as a whole takes about 0.7 of the time and its 95th percentile about 0.4, so the battle steps about 1.45 times faster and the 60x clock about 1.2 to 1.4 times faster. The tick that carries an order batch is dearer after (about 12 ms against 4); it is still well inside the frame budget, and the wait from an order to the next frame is shorter. Every repeat ended in the same state, and every clocked run replayed tick by tick to the same state.

The 48-a-side fleet (`tests/test_fix_perf_v.gd`, after only: the code before has no such test), two minutes tick by tick with the AI on both sides: tick mean 19.1 / 19.2 ms, median 17.2 / 17.2, p95 38.8 / 37.9, p99 50.4 / 50.1, worst 84.9 / 70.7; the capture for an autosave at 100 s takes 60.6 / 65.4 ms (against 183.9 / 199.6 ms for the generic walk) and the frame after it 5.1 / 5.7 ms. All nine tests in the file pass in both runs.

With a window (xvfb, software renderer, 1600 x 900, `--run=5 --perf=8`; the Taiwan Strait and Hormuz from 2400 s, Northern Passage from 120 s), script time per frame, run 1 / run 2:

| | Taiwan Strait before | after | Hormuz before | after | Northern Passage before | after |
|---|---|---|---|---|---|---|
| clock during the sample | 60x (10.7 / 8.8 achieved) | 60x, dropped to 1x during the sample (8.6 / 8.6 achieved) | 60x (30.5 / 25.0 achieved) | 1x throughout: dropped before the sample began (1.0 / 1.0) | 60x (52.1 / 51.1 achieved) | 60x (59.2 / 59.0 achieved) |
| chart, ms | 3.30 / 3.51 | 2.09 / 2.30 | 2.43 / 2.69 | 2.64 / 2.43 | 1.96 / 2.00 | 1.56 / 1.75 |
| data display, ms | 0.80 / 0.83 | 0.75 / 0.88 | 0.59 / 0.58 | 1.81 / 1.52 | 0.93 / 0.97 | 0.92 / 1.12 |
| 3D view, ms | 2.12 / 2.26 | 1.27 / 1.40 | 2.04 / 2.36 | 2.10 / 1.92 | 1.47 / 1.53 | 1.44 / 1.55 |
| simulation, ms | 54.98 / 54.41 | 24.64 / 29.22 | 51.00 / 50.96 | 1.58 / 1.33 | 49.45 / 49.31 | 30.86 / 34.77 |
| draw calls | 431 / 434 | 439 / 439 | 319 / 319 | 351 / 351 | 347 / 347 | 349 / 349 |

In the Taiwan Strait and at Hormuz a combat event drops the clock to real time, as the game now does; before, it stayed at 60x. In the Taiwan Strait the drop came part way through the sample; at Hormuz inbound anti-ship missiles were detected in the settling second, so the whole sample ran at 1x. Those simulation figures therefore compare a partly or wholly 1x clock with a 60x one and say nothing about speed, and at Hormuz the after picture holds contacts and rounds the before one never saw, hence its busier data display and extra draw calls. Northern Passage is the like-for-like sample: both clocks stayed at 60x through a quiet opening, the after clock kept up with it, and the simulation cost about 3.8 / 4.0 ms of script per simulated second against 5.8 / 5.8 before. The chart and the 3D view cost about the same or less after in every sample, Hormuz included, where the after chart has more to draw.

### Repository

- The test runner discovers `tests/test_*.gd` instead of keeping a list, and resets the static world state between files.
- The performance tests bound cost by ratios measured in the same run (many listeners against few, the capture against the generic walk, one quarter of the second against another, the 95th percentile tick against the median), so a busy machine cannot fail them.
- The data builders run again, `python3 tools/scenarios/rebuild_all.py --check` proves `data/` is what they write, and CI now runs that check, so a hand edit under `data/` fails the build.
- 165 dated milestone notes, screenshots and validation records (49 MB) are deleted from `docs/`; they stay in git history. Unused tools, dead code and the assets of retired weapons are gone, and tests check that every asset, tool and link is reachable.
- Weapon and sensor definitions that nothing carries are deleted, with their models and renders. An older save that names a retired Sidewinder id still loads.
- The interface suites are kept out of the browser pack, the cold-war and aviation smoke suites among them, loaded by path when their flags ask for them.
- The art loader and its tests name `tools/art` as the pipeline for the revised models, with `tools/blender` kept for the platforms only it builds.
- `tools/web/browser_check.cjs` finds whichever Chromium build is installed under the Playwright directory, and `CHROMIUM` still overrides it; it answers the question the game now asks before deleting a save.
- The documentation is three files: README.md, CHANGELOG.md and DEVELOPING.md, beside DATA_SOURCES.md and assets/README.md.

## Earlier history

- **M43, commanding a large fleet:** stack pickers for overlapping symbols, roster search, Show on Chart and Locate with back and forward through chart views, clearer fleet and defence boards, kills as held reports, a starting distance for custom fleets, F7 on whatever is displayed, less rendering work per frame and saved views.
- **Command bug fixes, crew radio and sound:** attacks respect confirmed kills and close to usable air-target range; bundled radio performances replace device speech, weapons have their own firing sounds, and the sea and machinery beds duck under crew reports.
- **M42, ships against the light, fire and the baffles:** hull lighting that keeps a ship's shape on its shadowed side, relit fire and smoke, no banding on the sea; hull sonars deaf astern, shown on the chart, and AI captains who clear their baffles.
- **M41, a softer horizon, a dark night and holds that fit:** the sea pales into the sky; lookouts identify at a fraction of their daylight range at night; an inbound anti-radiation missile is named; holding patterns fit the airframe's turn.
- **M40, diesel boats, anti-radiation missiles and a core review:** conventional submarines on a battery with a snorkel and air-independent plants; the AGM-88, Kh-31P and YJ-91; seven defects found reading the simulation core.
- **M39, air combat regressions:** shots at aircraft held to a no-escape range from the reported type's performance; fighters crank instead of turning tail; rounds that miss their aim point search on.
- **M38, sensor coverage and air tasking:** the chart lit where own sensors reach; air combat measured end to end and fixed; one-click CAP, search and strike from a deck's or contact's menu; a live air board.
- **M37, integrated air defence and flight operations:** the force allocates interceptors as one, networked guidance between fitted ships, holds and marshal stacks, deck ready alerts, refused fire orders say why.
- **Command and recognition passes after M36:** revised original models for 22 aircraft and all 14 submarines; Classic at 1x, 2x, 4x and 8x with manual missile defence; a command guide in Northern Passage; movable air stations, CAP over a group, AAW and ASW screens, aircraft speed profiles, submarine check-ins, interface scaling, and the two command practice exercises.
- **M36, missions, saves and an enemy with a plan:** CAP, reconnaissance, ASW and strike missions; standing stations and return to station; exact saves and autosaves; group attacks; enemy mission plans; the Classic preset; operations that vary by seed; a sensor cycle a third of the cost.
- **M35, nine missions, a crew and campaigns:** the mission list cut from 23 through the generators; two campaigns gated on the commander's log; crew voice and an ambient bed; contact source and estimated damage; an Action camera that follows a strike to its impact.
- **M34, the command loop:** the standing attack, right-click defaults with cursor feedback, the authored operations back on the front door, mission effectiveness and the commander's log.
- **M33, command intent:** inspecting a contact keeps the shooters selected; persistent investigate orders; direct finite salvos; chart, time and camera menus; scenario clouds and rain. A combat cleanup added Attack and Defence controls and corrected interceptor guidance.
- **M32, Command Watch:** a calmer relief chart, larger track numbers, a persistent command strip, repeating patrol areas and rebuilt Nansen, Gorshkov and Steregushchiy models.
- **M31, Northern Passage:** an introductory escort mission from the desk, with civilian accountability in the debrief.
- **M30, weapon control and track solutions:** one firing board for mixed weapons with per-system quantities, launcher queues and reservations; last-fix age, uncertainty and seeker baskets on the board and chart; role-coloured weapon ranges.
- **M29, fleet workshop and defensive command:** a seeded fleet builder and a fuller editor; player-ordered countermeasures, evasion and interceptor policies.
- **M28, the live view, deep strike and torpedo defence:** runtime finishes by navy, sky lighting, wakes and bow waves; land-attack strikes; acoustic decoys and anti-torpedo rounds.
- **M27, ship fits and the reach line:** every loadout audited against its class's public fit, seven hulls corrected; each hull's reach on the data display.
- **M26, final QC and optimisation:** every screen reviewed, the frame budget measured with `--perf`, the chart's script cost roughly halved.
- **M25, fleet operations:** expanded operations with staged objectives, reserve aircraft, follow-on raids and finite reloads; area and point-defence budgets.
- **M24, the CDS screen:** the command screen rebuilt as a late-1990s CDS layout: relief chart above, regional map, 3D view and data display below, orders through right-click menus and keys.
- **M23, world theatres and shore batteries:** four chart regions from Natural Earth, a 2027 catalogue for the PLAN, Japan and Iran, coastal batteries and SAM sites ashore, and a 3D world view.
- **M22, command deck redesign and browser release:** the interface rebuilt around the chart, twelve defects fixed, and a browser build on GitHub Pages; CI on every pull request.
- **M21, Cold War 1990:** four alternate-history 1990 operations with their own period catalogue.
- **M20, air operations:** aircraft type selection, explicit landing destinations, recovery and turnaround, and the Carrier Qualification exercise.
- **M19, contact fidelity and stability:** better report fusion and reacquisition, relative-motion plotting, and the contact solution's age and uncertainty.
- **M18, sea floor, water column and damage control:** Natural Earth bathymetry under the chart, layers, shelf losses and convergence zones, and fire and flooding.
- **M17, command deck UX:** the notice, focus, act and acknowledge flow, the Actions palette, Natural Earth coastlines for every chart, and corrected class fits.
- **Between M12 and M17:** recognition art from Blender models, a CIC interface, 83 inspectable 3D models, a real air war with air wings and deck cycles, and charts and fits corrected against public sources.
- **M12, coastlines:** land polygons, terrain masking, grounding and a scenario editor.
- **M11, Aegis Command II:** ballistic missile defence, electronic attack, sea state and damage control.
- **M0 to M10:** the project, the tactical sandbox, radar contacts and tracks, surface combat, missile defence, the enemy AI, the mission framework, submarines and sonar, aviation, ESM, datalinks, EMCON, formations and rules of engagement, and a first presentation pass.
