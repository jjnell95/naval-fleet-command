"""Build command exercises for the Training shelf, including the fictional Kite Sound flight school."""
import copy
import json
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
    s.update(role="Air-defence commander", learning="Manual interception, detected threat picture and finite defensive magazines",
             commander_intent="Select manual defence, engage the detected inbound, and keep the destroyer afloat.",
             first_orders=["Select USS Practice. Classic starts in manual missile defence; under Normal, open the Normal / Classic options button and enable Manual missile defence (X). The raid waits for manual defence.",
                           "Resume at 1x. When an inbound is reported, Space pauses. Select USS Practice and press X to authorize interception.",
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
    s.update(role="ASW air commander", learning="Deliberate deployment, bearing uncertainty, active localization and attack authorization",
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
            "Once Swift 1 passes the gate, select it and press F3. In Airborne, choose Kite Field and Return & Land. For an extra flight, select Kite Field on the chart and launch Petrel 2 from Air Operations.",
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


if __name__ == "__main__":
    for scenario in [missile_defence(), asw(), flight_school()]:
        path = OUT / f"{scenario['id']}.json"
        path.write_text(json.dumps(scenario, indent=2) + "\n")
        print(path.relative_to(ROOT))
