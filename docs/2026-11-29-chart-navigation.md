# Chart navigation and saved engagements

The 1999 *Fleet Command* manual describes clicking a contact on the regional display to center the main chart, dragging the violet viewport to pan, and placing a named location marker. This release brings those interactions to the existing four-pane Godot command screen. [Original manual, Map Control Keys and Regional Map](https://archive.org/stream/Janes_Fleet_Command/Janes_Fleet_Command_djvu.txt)

## At the chart

- **Hover over a regional dot** to see its chart number. Friendly dots also show a name. Click a dot to center its latest plotted position at the current zoom. Click open water outside the violet frame to jump there. The hooked platform stays selected.
- **Drag the violet frame** to pan. The dashed outline marks the old view and the coordinates follow the new center. A drag that starts outside the frame centers the view on the pointer. Press **Esc** or right-click during a drag to cancel it and restore the previous view and follow setting. After release, use **[** to go back and **]** to go forward.
- **Press Insert** or choose **Chart → Place or edit chart mark**. Click a location, enter a label, and press Enter. Use the same tool on the flag or label to edit it or choose **Remove**. Escape cancels placement or discards an edit. Editing pauses the clock and closing the editor restores its previous state.
- **Double-click an own platform in 3D** or press **.** to hook the next own platform. If its symbol was off-screen, the chart brings it into view at the current zoom. The chart and 3D pane use the selected platform's contact reports. A report without a position fix has no precise dot on the regional map.

![A player-written Watch Point on the North Cape chart, with the selected destroyer visible below](2026-11-29-chart-mark.png)

## Keep a few places in reach

Frame the area you want and press **Shift+Z** or choose **Chart → Saved views → Save current view**. Type a name and press **Enter**. The first free letter is selected for a new area. Once all four are in use, choose which one to replace. A saved view keeps its position and zoom as ships move. It travels with the saved engagement.

- Hover over a letter on the regional map to preview that area in gold. The violet box still shows the current chart.
- Click a letter, choose the name from **Chart → Saved views** or press **Z** to cycle through the views. The chart stops following a moving ship. You keep your selection and plotting tool. **[** returns to the previous view.
- Right-click a letter to rename it or remove it. Renaming keeps the original position. To move a view, frame the new area and use **Shift+Z** to replace that letter.
- Use **+** to add another view. The letters disappear when you remove the last view. Both keyboard layouts use the same shortcuts.

![Preview of the Convoy view in gold inside the current violet frame](2026-12-17-chart-views.png)

## Measure a path

Choose **Chart → Measure distance and bearing** or press **Shift+B** on either keyboard layout. Drag from the first point to the second, or click once at each end. The arrow points toward the second mark. The gold label shows nautical miles and bearing clockwise from true north. Long ticks match the scale bar.

Zoom with the wheel and pan with the middle button or **Alt-drag**. The points stay on the chart and the reading stays on the command strip. Start a fresh measurement by clicking again. **Esc** or **right-click** clears the temporary ruler without changing the selection or giving an order.

![A two-point measurement on the North Cape chart](2026-12-14-chart-ruler.png)

To measure around an island, set two points and then **Shift-click** at each turn. The gold label shows the distance and true bearing of the last leg and the total length of the path. It adds the lengths before rounding. The points stay where you put them, even if a ship moves away.

Press **Backspace** to take out the last point. During a drag, the first **Backspace** cancels the unfinished leg. The ruler measures straight lines between your points. It does not check water depth or look for a navigable course.

![Three measured legs on the North Cape chart with a total distance of 70.5 nautical miles](2026-12-17-ruler-legs.png)

## Work with a large fleet

Drag a box from open water to select friendly platforms. The count updates as you drag. Include the centre of a **×10** badge to get all ten ships, or double-click the badge to zoom in and pick individual ships. **Shift-drag** previews how many new platforms will join the existing group. The current lead stays first.

White brackets around a badge mean the whole group is selected. Amber brackets and a bar along the bottom show a partial selection. Hover for the exact number and the group leader. When just one ship from the group would receive your order, the card names it. **Shift-click** fills out that selection without replacing your chosen lead. **Shift-click** the full group to drop it from the selection.

To pick one ship from a group, **Alt-click** its badge and choose a name. This works on both layouts, including **Option-click** on Mac. **Shift+Alt-click** lets you add or remove one ship at a time. Dragging with **Alt** still pans.

**Esc** cancels a selection or a pan. **Ctrl-drag** frames a rectangle on either layout. Use **[** to return to the preceding view. With Classic keys, **Ctrl+click** zooms in on a point and **Ctrl+right-click** zooms out.

## Give a group a course

Point at open water with two or more platforms selected. The command strip shows what a right-click will do. Press **W** to preview a route before you commit to it.

![Two ships can change course. The Seahawk is returning to base.](2026-12-17-course-preview.png)

Here, **2 of 3 eligible** means both ships can take the course. The helicopter is returning to base and stays on its recovery order. An aircraft taking fuel also keeps its assignment. With submarine check-ins enabled, the preview counts instructions that will wait for the next report. A full outbox prevents another order.

A group preview checks each platform and the destination. If land crosses a direct path, the navigator checks for a sea route when you order the move. Ships that decline the order keep their earlier routes. An aircraft can accept a destination ashore.

In route mode, click to commit or press **Esc** to cancel. During normal selection, **right-click** to replace the route or **Shift+right-click** to add a leg. The radio reports how many orders went through and names the first refusal.

## Follow deck activity

The **AIR** panel appears in the top right when there is activity to follow. **Click** a row to select the flights or, for aircraft still on deck, their base. **Right-click** a row to center its first aircraft or base without changing your selection. Press **[** to return to your previous view.

![A carrier patrol and three departure queues on the Norwegian Sea chart](2026-12-17-air-watch.png)

**Shift-click a flight row** to inspect that aircraft in the schedule without changing your chart selection. For a queue this opens the next aircraft. For a mission this opens the airborne member with the least fuel. You can check a different flight without moving a pause you have already set.

The right column tells you what to expect next. An air mission shows the lowest fuel still airborne. A queue shows the next aircraft and how many more are in that group. Point at a row for its full name and status.

| Row | What to watch |
| --- | --- |
| LAUNCH | Time until the next departure |
| AIRBORNE / TANKING | Fuel on the flight you chose to watch in F3 |
| EXITING | Fuel on an aircraft leaving for a base outside this chart |
| INBOUND | Lowest fuel among aircraft returning to that destination |
| FINAL | Time left in the approach cycle. **CLOSING** means the aircraft still needs to reach the deck. |
| SERVICE | Time until the next aircraft finishes turnaround |
| RESERVE | Time left for the reserve aircraft you chose for a flight pause |
| ALERT | Number of fighters ordered on alert. Their availability can change. |
| HOLD | A flight restriction is in force. Point at the row to see the reason. |

Use the arrows or roll the wheel over the panel to change pages. Click **−** to fold it away and **+** to expand it. Click **AIR** or press **F3** to open Air Operations. The panel steps aside when you pick chart points, measure or plot a course.

## Find a flight and pause on its report

Press **Shift+F3** or click **AIR** on the chart to go straight to the schedule when flights are active. If one aircraft is selected, **Shift+F3** opens its row. Within Air Operations, **Shift+F3** switches between the schedule and the launch plan. **Back to plan** returns to the launch board. Time stays stopped while Air Operations is open.

![Two Rafales, a shore-based F-16C and a Seahawk in departure order, with a pause on Marine 12](2026-12-17-flight-schedule.png)

Choose a deck or field, or type part of the aircraft name, callsign, base, activity or mission. Search covers the whole list. Press **Enter** in the search field to return to the rows. **Home** and **End** jump to the first and last matching flights. On lists over 48 entries use **Page Up**, **Page Down** or the page buttons. The up and down arrows cross page boundaries.

Select a row and use **Show on chart** or press **Enter** to see the flight or its deck. **Follow flight** puts the 3D camera on a departing or airborne aircraft. Both leave your chart selection in place.

The **Cycle** column shows the time remaining for deck work or the fuel on a flight. Within the airborne group the flights with the least fuel come first. Select an aircraft to see **bingo**, the fuel level that prompts the crew to seek a tanker or turn for recovery. The time to this check assumes the present speed and range. Changes of course, speed or available landing field can change it.

![A Seahawk on a return watch and three other flights over the Norwegian Sea](2026-12-17-flight-airborne.png)

On the launch board in **F3**, the return button shows how a flight can recover. **Return & Land** assigns a listed deck or runway. **Return & Hold** keeps an aircraft near its temporarily closed base while it waits or diverts. When there is nowhere to land or hold, **Return off map** sends it toward the nearest edge. You can watch for **EXITING** in the schedule and pause when the aircraft leaves. It becomes unavailable after exit. If the aircraft diverts to a newly available landing site first, you can watch for touchdown instead.

Choose **Follow Flight** to watch that airframe in 3D. A flight still below deck comes into view when it reaches the deck. The observer keeps the aircraft in view during launch and recovery. Use the wheel to adjust the zoom and drag to orbit. The ship selection stays on the chart, ready for your next order.

![Following Seahawk 61 just above USS America](2026-12-17-flight-liftoff.png)

**Pause on RTB call** waits for the flight to start its return to base. When the report comes in while you are giving the order in F3, closing the window leaves time paused. Either an automatic return or your own return order triggers the pause. If you see **TANKING**, the flight is joining or taking fuel from a tanker, so the watch stays active. On a flight going off the chart, choose **Pause at exit** to stop as it leaves.

The due time for a launch or release assumes the deck keeps working. **+1d** means tomorrow. A return or final approach has no promised touchdown time.

For a deck cycle choose **Pause at launch**, **Pause at landing** or **Pause when ready**. Resume the game after closing F3 if you were already paused. A closed deck or a diversion can delay the event. The clock stops only when that airframe reports. A cancelled event or lost aircraft clears the pause.

Right-click an aircraft on the chart to open its row or set a pause. Within a selected group the flight command applies only to the aircraft named on the menu. If the flight changes phase while the menu is open, check its new status and choose again.

![Right-clicking Marine 12 to watch its return while a ship is still selected](2026-12-17-flight-commands.png)

After a pause, opening the schedule takes you to the flight that just called in if it still has a row. You can also go directly to a different aircraft.

You can watch one flight at a time. Switch to another row and choose **Move pause to this flight**, or cancel from the schedule or the speed menu. Saving an engagement keeps the flight pause and the separate **Shift+T** interval timer.

## Respond to changed orders

When headquarters changes your assignment, the clock returns to real time and **New orders** appears beneath the compass. The number counts unread changes. The time is the time of the latest dispatch.

![Race control gives USS Ohio a new relay gate](2026-12-17-changed-orders.png)

- **Click the message** or press **F1** to pause and review the changes. The latest order comes first. Older dispatches follow the current tasks and loss conditions.
- Choose **Locate** or **right-click the notice** to center the chart on the reported position or revised station. Zoom, selection and orders stay as you left them. Press `[` to go back.
- **×** dismisses the notice without pausing. You can still choose **Locate** beside a dated order in **F1**. This returns you to the chart at the clock state you had before opening the briefing.

The location belongs to the message. It can be an approximate position. If the report mentions several positions, Locate uses the first one. A later sighting does not move the earlier report. Messages without a reported location have no Locate link.

Try **Training → Broken Signal**. Launch King 71 from Andersen and right-click inside First Report with the aircraft selected. A new bearing arrives when the aircraft reaches the circle. **Locate** centers the revised search while keeping King 71 selected. Right-click inside the new circle to redirect the flight. The next call marks the waiting ship.

![King 71 receives a second bearing off Guam](2026-12-17-broken-signal.png)

Right-click the waiting ship to send the named flight from the top of its menu. **Rescue options** offers other ready crews and opens a preview in **F3**. Pick the aircraft that can carry the group in time. Choosing a flight leaves your existing pause and any selected group containing the ship in place.

![Launching Dragon 53 from the menu on R/V Atlantis](2026-12-17-quick-rescue.png)

## Read the radio log

While a message is on the chart, click **Locate** or right-click the same button to see the position when the call came in. Both clicks keep your selection and zoom. Press **[** to go back. The text alongside the button still accepts normal chart commands.

A long message has one button for all of its lines. A bearing without a fix has none. If a submarine is out of touch, a call can point only to a previously reported position. Open **COMMS** to find the call again later.

![A position report from USS Truxtun with HNoMS Roald Amundsen still selected](2026-12-17-live-report.png)

Click the underlined time of a report to [replay its chart](2026-12-17-radio-replay.png). This pauses the game. The chart uses the most recent sample at or before the call. The **PLOT** time may be earlier than the time on the radio line. A ring marks the position in the report when there is one. Reports from before the recording began have no replay link.

Use **Left** and **Right** to step one plot, **Space** to play or pause, and **Home** or **End** to see the first or last sample. **Esc** returns to the same COMMS page with the original clock setting, selection and filters.

Click **COMMS** or its lamp to open the 120 most recent reports, newest first. With the chart expanded, click the clock. Search by callsign or any part of the message. **Alerts** includes warnings. **Located** limits the list to reports with a recorded position. You can use both filters together.

![Reports of a helicopter launch and landing in Northern Passage](2026-12-17-radio-log.png)

Choose **Locate** to centre the chart on the position at the time of the report. Your selection and chart scale stay the same. The ship or aircraft may have moved since then.

Scroll down or choose **Hold log** to keep the page still while new traffic arrives. The game clock keeps running. **Expand** shows more lines. **Resume log** keeps the current filters and returns to live traffic. The lamp counts warnings and alerts that a filter or hold has hidden. Click the unread count or **Latest** to clear the filters and see the newest reports.

## Arrange the command screen

Drag the ribbed divider under the command keys. The blue line previews where it will settle. Release to resize the panes, press **Esc** to cancel, or double-click the divider to restore its original height.

**G** swaps the chart and 3D view. **Shift+G** or **Chart → Expand chart** gives the chart the entire desk above the command keys. Click the clock to read messages. A dark red dot marks unread alerts. Click **Panes** or press **Shift+G** again to restore the split. **Esc** first cancels an active chart tool or closes an open board.

**F10** takes you to the full 3D view and back, including to an expanded chart. Commands that need a point on the chart bring it back into view. A saved engagement keeps the arrangement and split. A new operation opens on the standard split.

## Change a course in place

Select a single ship. A boxed **+** marks the middle of each long leg. Drag it to add a turn, or click the plus and then click the new position. The dashed lines preview the revised legs. Arrival time is an estimate at the ordered speed. Release to commit a drag or press **Esc** to cancel.

![The chart shows a proposed W6 between W5 and W7. The former course is faint beneath the dashed preview.](2026-12-14-course-edit.png)

On a short leg, right-click its destination and choose **Insert waypoint before this one**. On a patrol, right-click the preceding corner and choose **Add corner after this one**. The last corner connects to the first. A patrol can have 3 to 16 corners. Temporary turns around a coast on the approach stay outside the patrol.

A new course or a change of task can make the old menu obsolete. Reopen it on the current route. A ship ordered to zero speed stays stopped when you edit its waypoints.

## Starting and returning to an operation

Before taking command, Escape or F1 in the briefing returns to the operations desk. During an operation, dismissing the briefing returns to the chart at the previous clock state.

Quicksave with **Ctrl+Shift+S** and quickload with **Ctrl+Shift+L**. A reload opens paused, with the saved time rate ready to resume. The engagement retains chart marks, chart center and zoom, selected platforms, inspected contact, follow setting, pane layout and camera controls. Old saves continue to load with the presentation fields they recorded. Saving over a slot now checks the completed write before replacing the previous copy.

Both local browser launchers use port 8879 so reopening the game finds the same browser storage. Saves made by the older random-port Python launcher belong to the browser origin that created them. Run `python3 tools/preview.py` on Linux or macOS, or `py -3 tools/preview.py` on Windows. On macOS, opening `Launch Preview.command` brings up the overview. The launcher requires Python 3.

## Verification

The checks below run from the project directory with Godot 4.7.2 on the path.

```sh
godot --headless --path . --script tests/run_tests.gd
godot --headless --path . -- --cold-war-smoke
godot --path . --resolution 1280x720 --script tools/fleet_command_playtest.gd -- --seed=31 --capture --output-dir=res://work/chart-review-1280
godot --path . --resolution 1920x1080 --script tools/fleet_command_playtest.gd -- --seed=31 --capture --output-dir=res://work/chart-review-1920
godot --path . --resolution 1280x720 --script tools/deep_command_playtest.gd -- --seed=31
python3 tools/verify_save_continuation.py "$(command -v godot)" work/save-continuation --quick
tools/web/build_web.sh
```

The Godot regression suite passed all 1,047 tests. The Northern Passage graphical test passed all 91 checks at each resolution, including chart-mark editing with a retained selection and a paused clock. The guided operation passed all 33 checks at 1280×720, including restoration through the saved-engagements dialog. The opening briefing passed all 55 command-screen smoke checks. Saved and uninterrupted play produced byte-identical simulation state in Northern Passage and Cold War Carrier Watch across separate processes. [Captured action camera during the same Northern Passage playtest](2026-11-29-command-camera.png)

Chromium loaded the packaged game, saved a written mark, and restored it at the same chart coordinate after a full page reload. Deleting the engagement persisted through a second reload. The browser reported zero errors and warnings. The release data pack has SHA-256 `bcd38c44213b47c6cfb6ccf86a629d7c14a0bac970978aeac424c1016acc4d98`.

The Windows interrupted-replacement branch was exercised on Linux. The native graphical runs used Xvfb and software rendering.
