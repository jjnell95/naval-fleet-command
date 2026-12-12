"""Build command exercises for the Training shelf, including the fictional Kite Sound flight school."""
import copy
import json
import math
import random
from pathlib import Path
from recognition_brief import apply_recognition_brief

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "data/scenarios"


def task(key, text, after=None):
    return {"id": key, "type": "training_task", "practice": key, "text": text,
            "after": after or []}


def base(sid, name, description, order):
    passage = json.loads((OUT / "northern_passage.json").read_text())
    scenario = {key: copy.deepcopy(passage[key]) for key in ["map", "environment", "terrain"]}
    scenario["map"].update(center_nm=[0, 0], extent_nm=60, focus_center_nm=[0, 0], focus_extent_nm=32)
    scenario["environment"].update(sea_state=2, visibility_nm=8, layer_depth_m=0, layer_strength=0)
    scenario.update(id=sid, name=name, description=description, collection="exercises", order=order,
                    player_faction="BLUE", seed=31, year=2027, era="Modern", theatre="Norwegian Sea",
                    start_time_utc="2027-05-18T08:00:00", difficulty="Introductory", duration_minutes=10,
                    force_note="Fictional controlled exercise; stock platform performance and combat probabilities apply.",
                    setting_note="Original command practice, not a reconstruction of a real exercise.")
    return scenario


def missile_defence():
    s = base("training_missile_defence", "COMMAND PRACTICE / MISSILE DEFENCE",
             "Practice deliberate missile defence with one destroyer. Select manual defence before the exercise opponent enters. "
             "Wait for your radar's inbound report, pause to inspect it, then authorize interception with X. "
             "Credit requires an accepted interception order against a detected inbound and your destroyer surviving its resolution.", 92)
    s.update(forces="USS Practice, a single destroyer under your command.", role="Air-defence commander", learning="Manual interception, detected threat picture and finite defensive magazines",
             commander_intent="Select manual defence, engage the detected inbound, and keep the destroyer afloat.",
             first_orders=["Select USS Practice. Classic starts in manual missile defence; under Normal, open the Normal / Classic options button and enable Manual missile defence (X). The raid waits for manual defence.",
                           "Resume at 1x. When the report arrives, pause with Space or use P with Classic keys. Select USS Practice and press X to authorize interception.",
                           "Defence shows detected threats. Resume and monitor the engagement; the exercise ends when the inbound resolves and the destroyer survives."])
    s["units"] = [{"platform": "usn_ddg_arleigh_burke_iia", "callsign": "USS Practice", "faction": "BLUE", "position_nm": [0, 0], "heading_deg": 90, "speed_kn": 0, "air_wing": []}]
    s["events"] = [{"id": "exercise_raid", "after": ["manual_defence"], "side": "RED", "audience": "BLUE",
                    "message": "Exercise control: opposing missile ship released. Hold radar coverage. Authorize interception when your watch reports an inbound.",
                    "reinforcements": [{"platform": "rfn_ffg_admiral_gorshkov", "callsign": "Exercise Opponent", "faction": "RED", "position_nm": [16, 0], "heading_deg": 270, "speed_kn": 0, "radar_on": True,
                                         "loadout": {"p800_oniks": 1}, "air_wing": []}]}]
    s["objectives"] = {"text": s["commander_intent"], "victory": [task("manual_defence", "Select manual missile defence"), task("manual_intercept", "Authorize interception of a detected inbound", ["manual_defence"]), task("defence_resolved", "Resolve the inbound and keep USS Practice afloat", ["manual_intercept"])],
                       "loss": [{"id": "ship_lost", "type": "unit_lost", "callsigns": ["USS Practice"], "text": "USS Practice was lost; retry and engage earlier"}, {"id": "deadline", "type": "time_elapsed", "seconds": 1800, "text": "Practice window ended; review the incomplete command task"}]}
    return apply_recognition_brief(s)


def asw():
    s = base("training_asw", "COMMAND PRACTICE / DELIBERATE SONAR",
             "An airborne Seahawk is near a controlled submarine datum. Deploy its dipping sonar and wait for the complete hover/lower/listen cycle. "
             "Inspect the passive bearing before ordering active sonar for range. Authorize a torpedo only after a measured fix, then recover the array deliberately. "
             "The exercise assesses orders and sensor reports; time alone earns no credit.", 93)
    s.update(forces="Seahawk Practice, a single helicopter already airborne.", role="ASW air commander", learning="Deliberate deployment, bearing uncertainty, active localization and attack authorization",
             commander_intent="Listen, inspect the bearing, localize, authorize a torpedo, and recover the array.",
             first_orders=["Select Seahawk Practice, already airborne near the datum. Orders > Sensors > Deploy dipping sonar. Resume until LISTENING appears.",
                           "Inspect the passive contact: POSITION states bearing only. Then select Seahawk and order Active sonar to obtain a measured range.",
                           "Inspect the measured contact and explicitly fire one torpedo. Raise dipping sonar and wait until STOWED. Exercise control's recognition brief identifies the opposing submarine family."])
    s["units"] = [{"platform": "usn_helo_mh60r", "callsign": "Seahawk Practice", "faction": "BLUE", "position_nm": [0, 0], "heading_deg": 90, "speed_kn": 1},
                  {"platform": "rfn_ssk_kilo", "callsign": "Exercise Submarine", "faction": "RED", "position_nm": [1.5, 0], "heading_deg": 0, "speed_kn": 5, "depth_m": 60, "radar_on": False, "loadout": {}, "ai_posture": "breakout", "patrol_nm": [[1.5, 2], [1.5, -2]]}]
    keys = [("dip_listen", "Deploy the array and reach LISTENING"), ("passive_datum", "Inspect the passive bearing and unresolved range"), ("active_fix", "Order active sonar and obtain a measured fix"), ("authorize_attack", "Explicitly authorize a torpedo against the measured fix"), ("recover_array", "Raise the array and wait for STOWED")]
    s["objectives"] = {"text": s["commander_intent"], "victory": [task(key, text, [keys[i - 1][0]] if i else []) for i, (key, text) in enumerate(keys)],
                       "loss": [{"id": "aircraft_lost", "type": "unit_lost", "callsigns": ["Seahawk Practice"], "text": "Seahawk Practice was lost"}, {"id": "deadline", "type": "time_elapsed", "seconds": 1800, "text": "Practice window ended; review the incomplete sonar task"}]}
    return apply_recognition_brief(s)


def flight_school():
    return {
        "id": "flight_school", "name": "Flight School / Signal Circuit", "order": 94,
        "collection": "exercises", "theatre": "Kite Sound", "year": 2027, "era": "Modern",
        "difficulty": "Introductory", "duration_minutes": 7, "role": "Flight instructor",
        "player_faction": "BLUE", "seed": 47, "start_time_utc": "2027-06-18T12:00:00",
        "forces": "Swiftwing trainer, Petrel utility seaplane, Lantern tender and Kestrel Bay ferry",
        "description": "Swift 1 is airborne over Kite Sound. The tender Lantern marks one end of a short practice circuit, and the Kestrel Bay ferry is crossing the sound. The second student, Petrel 2, is ready at Kite Field.",
        "commander_intent": "Fly Swift 1 through Pennant Gate and land it at Kite Field.",
        "first_orders": [
            "Select Swift 1. In Orders, choose Arm Prism Guard to spend its shield charge. Open Orders again and choose Release Signal Dart to leave a practice marker at the aircraft’s position.",
            "With Swift 1 selected, right-click the Pennant Gate circle. Select Lantern and use Orders > Release Beacon Burst for a second marker. Resume time to fly the circuit.",
            "Once Swift 1 passes the gate, select it and press F3. In Airborne & Recovery, choose Kite Field under Land At and press Return & Land. Close the window and resume time if paused. For an extra flight, select Kite Field on the chart and launch Petrel 2 from Air Operations.",
        ],
        "map": {"center_nm": [1, 0], "extent_nm": 40, "focus_center_nm": [1, 0], "focus_extent_nm": 19},
        "terrain": {"source": "Original fictional geography for the Kite Sound flight exercise.", "land": [
            {"id": "kite_island", "name": "Kite Island", "elevation_m": 75,
             "points_nm": [[6, 6], [10, 9], [15, 6], [16, 0], [12, -5], [8, -5], [6, -2], [8, 1], [6, 3]]},
        ]},
        "environment": {"sea_state": 1, "wind_kn": 5, "visibility_nm": 26, "cloud_cover": 0.18, "bottom_m": 85},
        "units": [
            {"platform": "ex_air_swiftwing", "callsign": "Swift 1", "faction": "BLUE",
             "position_nm": [-5, 2], "heading_deg": 20, "speed_kn": 145},
            {"platform": "ex_tender_lantern", "callsign": "Lantern", "faction": "BLUE",
             "position_nm": [-2, -2], "heading_deg": 65, "air_wing": []},
            {"platform": "ex_ferry_kestrel_bay", "callsign": "Kestrel Bay", "faction": "BLUE",
             "position_nm": [2, 5], "heading_deg": 110, "speed_kn": 10, "patrol_nm": [[4, 4], [-2, 5]],
             "follow_route": True, "route_circuit": True},
            {"platform": "shore_air_station", "callsign": "Kite Field", "faction": "BLUE",
             "position_nm": [10, 1], "heading_deg": 255, "air_wing": []},
            {"platform": "ex_air_petrel", "callsign": "Petrel 2", "faction": "BLUE", "home": "Kite Field"},
        ],
        "objectives": {"text": "Complete the Swiftwing circuit at Pennant Gate and recover the trainer ashore.",
                       "victory": [{"id": "pennant_gate", "type": "reach_area", "callsigns": ["Swift 1"],
                                    "center_nm": [1, 0], "radius_nm": 1.45, "chart_label": "Pennant Gate",
                                    "text": "Fly Swift 1 through Pennant Gate"},
                                   {"id": "trainer_landing", "type": "aircraft_recovered", "callsigns": ["Swift 1"],
                                    "facility": "airfield", "after": ["pennant_gate"],
                                    "text": "Land Swift 1 at Kite Field after passing the gate"}],
                       "loss": [{"id": "trainer_lost", "type": "unit_lost", "callsigns": ["Swift 1"],
                                 "text": "Swift 1 was lost"}]},
    }


def survey_relay():
    field = "Kite Field"
    return {
        "id": "survey_relay", "name": "Survey Relay / The Drift Floats", "order": 93,
        "collection": "exercises", "theatre": "Kite Sound", "year": 2027, "era": "Modern",
        "difficulty": "Introductory", "duration_minutes": 10, "role": "Research coordinator",
        "player_faction": "BLUE", "seed": 53, "start_time_utc": "2027-06-19T10:00:00",
        "forces": "Swift 1 (Swiftwing trainer), Survey 1 (Virginia-class research exercise boat), Kite Field",
        "description": "Two research floats broke free in the night. A gap in the rain gives Swift 1 ten minutes to mark a float and return to Kite Field. Survey 1 has room for one sample. All three crews are yours.",
        "commander_intent": "Choose one float, confirm its sample at check-in and land Swift 1 before the field closes at 10:10Z. The Outer float is worth ten extra points.",
        "first_orders": [
            "Hook Swift 1 and right-click the Inner or Outer float ring. Pause when the aircraft is inside and choose Orders → Release Signal Dart. Swift carries two darts. The first valid mark assigns that float. Inner offers the shorter recovery circuit.",
            "Hook Survey 1, right-click the center of the marked ring and choose Navigation → Depth → Patrol. A training link keeps the camera and orders live. Allow time to reach the float and search submerged.",
            "Swift 1 can return as soon as it has marked the float. In F3, choose Kite Field under Land at, then Return & Land. A second pass after the wind shifts shortens the boat’s search if you mark again inside the drift ring. Keep time for the flight home.",
            "When Survey 1 reports the sample aboard, choose Navigation → Depth → Periscope to transmit the record. Both the report and the landing are required.",
        ],
        "learning": "One safe landing earns 40 points and a confirmed sample earns 50. An Outer sample adds 10.",
        "map": {"center_nm": [5, 0], "extent_nm": 29, "focus_center_nm": [5.5, 0], "focus_extent_nm": 16},
        "terrain": flight_school()["terrain"],
        "environment": {"sea_state": 2, "wind_kn": 6, "visibility_nm": 24, "cloud_cover": 0.25, "bottom_m": 210},
        "survey_relay": {
            "aircraft": "Swift 1", "boat": "Survey 1",
            "floats": [
                {"id": "near", "name": "Inner float", "center_nm": [3.9, 0.65], "radius_nm": 0.85, "drift_nm": [0.23, -0.15]},
                {"id": "far", "name": "Outer float", "center_nm": [2.2, -0.92], "radius_nm": 1.25, "drift_nm": [0.15, -0.26]},
            ],
            "squall": {"wind_kn": 15, "rain_intensity": 0.40, "cloud_cover": 0.78, "visibility_nm": 13, "sea_state": 3},
        },
        "units": [
            {"platform": "ex_air_swiftwing", "callsign": "Swift 1", "faction": "BLUE", "position_nm": [7.3, 1.5],
             "heading_deg": 259, "speed_kn": 150, "loadout": {"ex_signal_dart": 2}},
            {"platform": "usn_ssn_virginia", "callsign": "Survey 1", "faction": "BLUE", "position_nm": [3.3, -0.2],
             "heading_deg": 270, "speed_kn": 0, "depth_m": 18, "loadout": {}, "torpedo_decoys": 0},
            {"platform": "shore_air_station", "callsign": field, "faction": "BLUE", "position_nm": [10, 1],
             "heading_deg": 255, "air_wing": [], "loadout": {}},
        ],
        "objective_points": {"survey_sample": 50, "survey_landing": 40, "far_bonus": 10},
        "objectives": {
            "text": "Confirm the chosen float’s sample and recover the Swiftwing at Kite Field before 10:10Z.",
            "victory": [
                {"id": "survey_mark", "type": "training_task", "practice": "survey_mark", "phase_only": True,
                 "text": "Mark one float with a Signal Dart"},
                {"id": "survey_sample", "type": "training_task", "practice": "survey_sample", "after": ["survey_mark"],
                 "text": "Confirmed research sample"},
                {"id": "survey_landing", "type": "aircraft_recovered", "callsigns": ["Swift 1"], "facility": "airfield",
                 "after": ["survey_mark"], "text": "Safe return to Kite Field"},
                {"id": "far_bonus", "type": "training_task", "practice": "survey_outer", "optional": True,
                 "after": ["survey_sample"], "text": "Outer float bonus"},
            ],
            "loss": [{"id": "deadline", "type": "time_elapsed", "seconds": 600, "text": "Kite Field closed before the relay finished"},
                     {"id": "crew_lost", "type": "unit_lost", "callsigns": ["Swift 1", "Survey 1"], "text": "A survey crew was lost"}],
        },
    }


def storm_watch():
    """Three service stations in one inlet. The hospital ship can prepare before the cutter arrives."""
    def shore(key, name, elevation, points):
        # Add short ledges between the hand-plotted headlands. A seed per shore
        # keeps the chart stable when another island is edited.
        rng = random.Random(key)
        for _ in range(3):
            refined = []
            for a, b in zip(points, points[1:] + points[:1]):
                refined.append(a)
                length = math.dist(a, b)
                if not 0.09 < length < 2.0:
                    continue
                offset = rng.uniform(-1, 1) * min(0.16, 0.065 / length)
                refined.append([round((a[0] + b[0]) / 2 + offset * (a[1] - b[1]), 3),
                                round((a[1] + b[1]) / 2 + offset * (b[0] - a[0]), 3)])
            points = refined
        return {"id": key, "name": name, "elevation_m": elevation, "points_nm": points}

    def hold(key, name, ships, center, radius, seconds, text, after=None):
        return {"id": key, "type": "hold_area", "chart_label": name, "callsigns": ships,
                "count": len(ships), "center_nm": center, "radius_nm": radius, "seconds": seconds,
                "max_speed_kn": 2, "after": after or [], "text": text}

    # The ferry lies between two work areas. Keep the cutter clear of the tug’s approach
    # and use the same circle for the hospital ship’s preparations and the handover.
    haven = [1.95, 0.55]
    stations = [
        hold("pickup", "Rafts", ["Breakwater"], [-0.15, 0.85], 0.31, 45,
             "Breakwater at Rafts for 45 s to recover the passengers"),
        hold("tow", "Tow Line", ["Tideway"], [0.5, -0.3], 0.31, 75,
             "Tideway at Tow Line for 75 s to secure the ferry"),
        hold("standby", "Haven", ["Solace"], haven, 0.42, 45,
             "Solace at Haven for 45 s to prepare the receiving deck"),
        hold("transfer", "Haven", ["Breakwater", "Solace"], haven, 0.42, 60,
             "After pickup and preparations, keep Breakwater and Solace together at Haven for 60 s",
             ["pickup", "standby"]),
    ]
    stations[0]["scene_marker"] = "liferafts"
    return {
        "id": "storm_watch", "name": "Storm Watch / The Last Ferry", "order": 95,
        "collection": "exercises", "theatre": "Bell Sound", "year": 2027, "era": "Modern",
        "difficulty": "Introductory", "duration_minutes": 24, "role": "Rescue coordinator",
        "player_faction": "BLUE", "neutral_factions": ["NEUTRAL"], "seed": 53,
        "start_time_utc": "2027-09-22T06:05:00",
        "forces": "Rescue cutter Breakwater, salvage tug Tideway and hospital ship Solace",
        "description": "The last ferry out of Bell Sound lost power at dawn. Its crew have put 26 passengers "
                       "into two rafts north of the ferry. The master and three deckhands stayed aboard to take a tow. "
                       "A squall will close the inlet at 06:29 UTC.",
        "commander_intent": "Get all 26 passengers to Solace and secure the ferry within 24 minutes.",
        "first_orders": [
            "Start paused. Open Sail (O) and send Tideway to Tow Line, Breakwater to Rafts and Solace to Haven. "
            "Or select each ship and right-click inside its circle.",
            "Resume time. Let each ship stop at its destination. Leaving a circle or exceeding 2 knots resets its timer.",
            "Once Breakwater and Solace both report ready, send Breakwater to Haven. Keep both ships there for the transfer. "
            "Leave Tideway at Tow Line until the ferry is secure.",
        ],
        "learning": "Plan parallel transits, stop on station and coordinate a two-ship transfer.",
        "setting_note": "Bell Sound and its rescue service are fictional. The exercise models rescue work with timed stops.",
        "map": {"center_nm": [0, 0], "extent_nm": 9, "focus_center_nm": [0.18, 0], "focus_extent_nm": 5.5},
        "environment": {"sea_state": 4, "wind_kn": 21, "wind_from_deg": 287, "visibility_nm": 10,
                        "cloud_cover": 0.77, "cloud_base_m": 690, "rain_intensity": 0.26, "bottom_m": 92},
        "terrain": {"source": "Original fictional coastline of Bell Sound, drawn for Storm Watch.", "land": [
            shore("bell_fell", "Bell Fell", 510, [
                [-10, 8], [6, 8], [6.4, 4.5], [5.6, 3.9], [5.7, 3.2], [5.2, 3.6], [5, 3.1],
                [4.6, 3.05], [4, 2.25], [3.6, 2.34], [3.05, 1.75], [2.68, 1.81], [2.54, 1.52],
                [2.32, 1.68], [2.5, 2.27], [2.21, 2.54], [1.87, 2.22], [1.58, 2.34], [1.23, 1.84],
                [0.94, 1.95], [0.75, 1.56], [0.51, 1.47], [0.24, 1.66], [0.39, 2.03], [0.15, 2.39],
                [-0.47, 2.07], [-0.81, 2.19], [-1.36, 1.72], [-1.94, 1.79], [-2.47, 2.62],
                [-2.97, 2.38], [-3.44, 2.91], [-3.67, 2.61], [-4.04, 2.82], [-4.55, 2.11],
                [-4.71, 2.34], [-5.21, 2.05], [-5.89, 1.96], [-5.78, 2.49], [-6.77, 3.17],
                [-7.11, 2.74], [-7.4, 3.22], [-8.1, 3.14], [-9.34, 3.91], [-10, 3.7]]),
            shore("south_head", "South Head", 320, [
                [-10, -8], [-10, -3.7], [-8.67, -3.34], [-7.92, -2.18], [-7.7, -2.71], [-6.6, -2.44],
                [-6.1, -1.36], [-5.45, -1.12], [-5.2, -1.6], [-4.7, -1.44], [-4.45, -1.91], [-4.04, -1.91],
                [-3.51, -2.39], [-3.07, -2.15], [-2.52, -2.47], [-2.09, -2.2], [-1.7, -2.26],
                [-1.32, -1.76], [-1.01, -1.92], [-0.77, -1.64], [-0.35, -1.73], [0.35, -1.18],
                [0.52, -1.23], [0.83, -0.96], [1.24, -1.15], [1.04, -1.72], [1.35, -2.05],
                [1.05, -2.21], [1.32, -2.7], [2.2, -2.46], [2.55, -2.9], [3.4, -2.84],
                [3.8, -3.6], [4.08, -3.47], [4.75, -4.4], [4.16, -5.95], [5.21, -8]]),
            shore("long_hook", "Long Hook", 370, [
                [11, 6], [8.2, 4.1], [8.55, 3.64], [7.18, 2.2], [6.7, 2.36], [6.45, 1.86],
                [5.64, 2.14], [5.05, 1.62], [4.5, 1.7], [4.2, 1.19], [4.54, 0.87], [3.98, 0.54],
                [3.9, 0.02], [3.57, -0.35], [3.71, -0.46], [4.16, -0.17], [4.64, -0.39],
                [5.31, 0.22], [5.57, -0.21], [6.21, -0.07], [6.7, -0.81], [7.06, -0.56],
                [7.41, -1.01], [8.12, -0.8], [9.4, -2.04], [11, -1.72]]),
            shore("the_bell", "The Bell", 174, [
                [-3.27, 1.52], [-3.11, 1.13], [-2.76, 1.07], [-2.54, 0.72], [-2.15, 0.7],
                [-2.22, 1.06], [-2.53, 1.19], [-2.83, 1.74], [-3.03, 1.58]]),
            shore("keel_rock", "", 32, [[-2.28, 0.5], [-2.07, 0.36], [-1.91, 0.54], [-2.15, 0.64]]),
            shore("ferry_isle", "Ferry Isle", 112, [
                [1.57, -0.46], [1.77, -0.67], [2.12, -0.53], [2.25, -0.71], [2.43, -0.41],
                [2.17, -0.22], [1.97, -0.3], [1.81, -0.15]]),
            shore("two_brothers", "The Brothers", 97, [
                [-4.9, 0.2], [-4.87, 0.67], [-4.18, 1.21], [-4.02, 0.85], [-3.86, 0.91],
                [-3.94, 0.37], [-4.15, 0.18], [-4.33, 0.35], [-4.73, 0.13]]),
            shore("west_brother", "", 58, [[-5.66, 0.21], [-5.61, 0.51], [-5.16, 0.38], [-5.23, 0.08]]),
            shore("beacon", "Beacon", 146, [
                [4.22, -2.12], [4.32, -1.7], [4.87, -1.56], [5.14, -1.27], [5.52, -1.41],
                [5.05, -1.89], [4.74, -1.84], [4.49, -2.18]]),
        ]},
        "units": [
            {"platform": "ex_cutter_breakwater", "callsign": "Breakwater", "faction": "BLUE",
             "position_nm": [-2.45, -0.17], "heading_deg": 66},
            {"platform": "ex_tug_tideway", "callsign": "Tideway", "faction": "BLUE",
             "position_nm": [-2.45, -1.4], "heading_deg": 70},
            {"platform": "ex_hospital_solace", "callsign": "Solace", "faction": "BLUE",
             "position_nm": [3.3, -1.05], "heading_deg": 320, "air_wing": []},
            {"platform": "ex_ferry_kestrel_bay", "callsign": "Kestrel Bay", "faction": "NEUTRAL",
             "position_nm": [0.27, 0.34], "heading_deg": 151, "speed_kn": 0, "radar_on": False},
        ],
        "events": [
            {"id": "distress", "at_s": 5,
             "intel": [{"target": "Kestrel Bay", "error_nm": 0.03, "source": "Bell Sound Radio"}],
             "message": "Kestrel Bay calling. Our anchor is holding. Two orange rafts northwest of us, 26 people in all."},
            {"id": "raft_report", "after": ["pickup"],
             "message": "Breakwater ready. All 26 accounted for. Two need urgent care."},
            {"id": "deck_ready", "after": ["standby"],
             "message": "Solace at Haven. Our receiving deck is ready."},
            {"id": "transfer_call", "after": ["pickup", "standby"],
             "message": "Bell Sound Radio to Breakwater. Proceed to Haven now. Hold alongside Solace for one minute."},
            {"id": "line_secured", "after": ["tow"],
             "message": "Tideway here. Tow line secure. The ferry crew can stay aboard."},
            {"id": "all_aboard", "after": ["transfer"],
             "message": "Solace to Bell Sound Radio. All 26 passengers are on the ward. How is the ferry?"},
            {"id": "warning", "at_s": 1200,
             "message": "Bell Sound Radio to all stations. Four minutes until the inlet closes. Check the remaining tasks in Sail."},
        ],
        "objectives": {
            "text": "All 26 passengers are safe aboard Solace. Tideway has the ferry secure.",
            "victory": stations,
            "loss": [{"id": "deadline", "type": "time_elapsed", "seconds": 1440,
                      "text": "The squall closed Bell Sound before the rescue was complete."}],
        },
    }


if __name__ == "__main__":
    for scenario in [missile_defence(), asw(), flight_school(), storm_watch(), survey_relay()]:
        path = OUT / f"{scenario['id']}.json"
        path.write_text(json.dumps(scenario, indent=2) + "\n")
        print(path.relative_to(ROOT))
