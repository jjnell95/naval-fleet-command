"""Build the three original Blue v Red fleet competitions. All positions are local nautical miles."""
import json
import math
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "data/scenarios"
MERIDIAN = "ex_flagship_meridian"
RAPTOR = "ex_skiff_raptor"
CUTTER = "ex_cutter_breakwater"
FERRY = "ex_ferry_kestrel_bay"
COMET = "ex_air_comet"
MANTA = "ex_air_manta"


def island(name, x, y, width, height, elevation=125, angle=0):
    """Irregular islets on the same fixed chart for every replay."""
    phase = math.radians(angle)
    points = []
    for i in range(60):
        t = i * math.tau / 60
        radius = 1 + .13 * math.cos(3 * t + x) + .14 * math.sin(5 * t - y) + .055 * math.cos(13 * t)
        u, v = width * radius * math.cos(t), height * radius * math.sin(t)
        points.append([round(x + u * math.cos(phase) - v * math.sin(phase), 3),
                       round(y + u * math.sin(phase) + v * math.cos(phase), 3)])
    return {"id": name.lower().replace(" ", "_"), "name": name, "elevation_m": elevation, "points_nm": points}


def racer(platform, callsign, pos, heading=90, route=None):
    entry = {"platform": platform, "callsign": callsign, "position_nm": pos, "heading_deg": heading,
             "faction": "RED" if route else "BLUE", "air_wing": []}
    if route:
        entry.update(patrol_nm=route, ai_posture="breakout")
    return entry


def station(key, name, point, radius, seconds, count, text, after=(), advantage=1):
    return {"id": key, "type": "hold_area", "chart_label": name, "center_nm": point, "radius_nm": radius,
            "count": count, "faction": "BLUE", "opposed_by": "RED", "advantage": advantage,
            "seconds": seconds, "after": list(after), "text": text}


def rival_win(task, seconds):
    return dict(task, id="red_" + task["id"], after=[], count=1, seconds=seconds, advantage=1,
                faction="RED", opposed_by="BLUE", text=f"Red leads at {task['chart_label']} for {seconds} s")


def flypast(event, window, stations, plane=COMET, crosswise=False):
    # Draw both the time and the lane. The plane scores for Red while crossing the
    # circle, then continues outside it and turns at the far end of its circuit.
    variants = []
    for task in stations:
        x, y = task["center_nm"]
        start, heading, route = ([x, -8], 0, [[x, 10], [x, -10]]) if crosswise else ([8, y], 270, [[-10, y], [10, y]])
        variants.append({"id": task["id"], "reinforcements": [racer(plane, "Red Flight", start, heading, route)],
                         "message": f"Red Flight is entering the {task['chart_label']} lane. Aircraft count inside the circle."})
    return {"id": event, "at_s_window": window, "side": "RED", "audience": "BLUE", "variants": variants}


def course(key, name, order, theatre, level, hour, weather, focus, islands, minutes,
           forces, units, story, intent, orders, objectives, losses, events):
    sea, wind, clouds = weather
    return {
        "id": "battle_" + key, "name": name, "order": order, "collection": "battles",
        "theatre": theatre, "difficulty": level, "role": "Blue team captain", "era": "Modern", "year": 2027,
        "player_faction": "BLUE", "duration_minutes": minutes, "start_time_utc": f"2027-09-22T{hour}:00",
        "seed": order * 3, "forces": forces, "description": story, "commander_intent": intent,
        "setting_note": "A fictional fleet competition. Ships and airborne aircraft each count once inside a circle. "
                        "A tie pauses the timer. Falling behind clears your time.",
        "first_orders": orders,
        "map": {"center_nm": [0, 0], "extent_nm": 15, "focus_center_nm": [0, 0], "focus_extent_nm": focus},
        "terrain": {"source": f"Original competition chart of {theatre}.", "land": islands},
        "environment": {"sea_state": sea, "wind_kn": wind, "wind_from_deg": 242,
                        "cloud_cover": clouds, "bottom_m": 105, "visibility_nm": 17},
        "units": units, "events": events,
        "objectives": {"text": intent, "victory": objectives, "loss": losses + [
            {"id": "deadline", "type": "time_elapsed", "seconds": minutes * 60,
             "text": f"Finish the course before the {minutes}-minute horn"}]},
    }


def twin_gates():
    north, south = [0, 1.55], [0, -1.55]
    tasks = [station(key, label, point, .77, 90, 2, f"Lead at {label} with at least two racers for 90 s")
             for key, label, point in [("north", "North Gate", north), ("south", "South Gate", south)]]
    return course(
        "twin_gates", "Twin Gates", 101, "Bell Sound", "Introductory", "09:30", (2, 10, .34), 6.8,
        [island("Spindle", 0, 0, .85, .31, 166), island("Bell Ridge", -.7, 4.9, 5.3, 1.48, 460),
         island("The Sound", -.4, -4.3, 4.85, 1.31, 245), island("Split Rock", -4.8, -.12, .47, .98),
         island("Abbot", 4.4, .29, .65, .7), island("Camp", 5.2, -1, .3, .45)], 14,
        "Meridian flagship, Gull and Tern racing skiffs, Crest rescue cutter",
        [racer(MERIDIAN, "Meridian", [-2.25, 1.12]), racer(RAPTOR, "Gull", [-2.8, 2]),
         racer(CUTTER, "Crest", [-2.4, -1.12]), racer(RAPTOR, "Tern", [-2.8, -2]),
         racer(RAPTOR, "Red Kite", [2, 1.78], 270, [[.21, 1.68]]),
         racer(RAPTOR, "Red Swift", [2.22, -1.5], 270, [[.25, -1.52]])],
        "Two channels split the sound. Red skiffs sprint for both gates and a jet will cross one of the channels.",
        "Win both gates. Red wins by leading at either gate for 240 seconds.",
        ["Start paused. In Sail (O), send Meridian and Gull to North Gate, then Crest and Tern to South Gate.",
         "Resume and hold both pairs in their circles. Each needs two racers and a lead over Red for 90 seconds.",
         "Check progress in Sail. A tie saves time already earned. If Red takes the lead, the timer resets."],
        tasks, [rival_win(t, 240) for t in tasks],
        [flypast("jet_entry", [175, 220], tasks),
         {"id": "north_score", "after": ["north"], "message": "North Gate scored. Keep the southern pair in position."},
         {"id": "south_score", "after": ["south"], "message": "South Gate scored. Watch the lead at North Gate."}])


def reef_run():
    pearl, crown = [-1.7, 1.45], [1.75, -.96]
    opening = station("pearl", "Pearl", pearl, .8, 65, 2, "Lead at Pearl with two racers for 65 s")
    finish = station("crown", "Crown", crown, .89, 100, 3,
                     "After Pearl, lead at Crown with three racers for 100 s", ["pearl"])
    return course(
        "reef_run", "Reef Run", 102, "Glass Atoll", "Intermediate", "15:40", (1, 6, .18), 8,
        [island("Pearl Cay", -1.9, 3.55, 1.33, .59, 48), island("White Sand", -5.3, 1.28, .35, 1.66, 31, 10),
         island("Coral Ramp", -2.92, -1.2, 1.73, .57, 22, -32), island("Arch", 1.32, 2.92, 1.48, .4, 57, -19),
         island("South Reef", .5, -4.03, 2.5, .54, 47, -4), island("Finger", 4.72, .67, .57, 1.04, 51, 9),
         island("Stays", 3.72, 1.85, .43, .34, 30), island("Salt", 3.83, -3.23, .65, .24, 18)], 20,
        "Reef and Dash racing skiffs, Meridian flagship, Piper rescue cutter and one Manta trainer",
        [racer(RAPTOR, "Reef", [-4.08, 1.94]), racer(RAPTOR, "Dash", [-4.04, .87]),
         racer(MERIDIAN, "Meridian", [-.3, -1.45], 75), racer(CUTTER, "Piper", [.84, -2.89], 24),
         racer(MANTA, "Manta 1", [-4.25, 2.93], 90),
         racer(CUTTER, "Red Surf", [.04, 1.54], 270, [[-1.51, 1.56]]),
         racer(RAPTOR, "Red Shell", [4.6, -1.52], 280, [[2, -1.21]])],
        "Pearl opens the final scoring window at Crown. Red can claim Crown from the start and will change course when Pearl falls.",
        "Score Pearl, then Crown. Deny Red a 270-second lead at Crown throughout the race.",
        ["Start paused. Send Reef and Dash to Pearl through Sail (O). Select Meridian and Piper and right-click inside Crown before scoring opens.",
         "For a bonus, select Manta 1 and right-click Sun Ring. Resume. Wait for the Pearl report.",
         "Move the skiffs to Crown. Red will follow, so keep at least three racers in the circle and stay ahead for 100 seconds."],
        [opening, finish, {"id": "sun_ring", "type": "reach_area", "chart_label": "Sun Ring", "center_nm": [.48, 1.35],
                           "radius_nm": .66, "callsigns": ["Manta 1"], "optional": True, "text": "Fly Manta 1 through Sun Ring"}],
        [rival_win(finish, 270)],
        [flypast("wing_entry", [125, 165], [opening, finish], MANTA),
         {"id": "pursuit", "after": ["pearl"], "side": "RED", "audience": "BLUE",
          "ai": [{"units": ["Red Surf"], "patrol_nm": [[1.95, -.71]]}],
          "message": "Pearl scored. Red Surf is heading to Crown. Bring your skiffs across the lagoon."}])


def night_relay():
    west, east = [-2.65, 0], [2.65, 0]
    first = station("west", "West Light", west, .9, 80, 2,
                    "After the flight, lead at West Light with two racers for 80 s", ["flash"])
    last = station("east", "East Light", east, 1.04, 105, 4,
                   "After West Light, lead by two at East Light with at least four racers for 105 s", ["west"], 2)
    return course(
        "night_relay", "Night Relay", 103, "Lumen Strait", "Advanced", "23:20", (3, 16, .4), 8.8,
        [island("Lantern Point", -4.2, 3.41, 3.74, .94, 250, 7), island("East Bluff", 4.71, 3.29, 3.5, .88, 440, -15),
         island("Narrows", 0, -2.97, 2.34, 1.25, 270), island("Whale", 4.27, -3.38, 1.6, .80, 120, 19),
         island("Pier Head", -4.03, -3.42, 1.36, .77, 153, -17), island("Whitecap", -6.55, .34, .42, .92, 77),
         island("Point", 6.68, .45, .71, 1.16, 120)], 23,
        "Comet 1, two racing skiffs, Meridian flagship, Lark cutter and Drift ferry",
        [racer(MERIDIAN, "Meridian", [4.8, -.39], 280), racer(CUTTER, "Lark", [4.52, 1.28], 235),
         racer(FERRY, "Drift", [4.02, -1.86], 325), racer(RAPTOR, "Flare", [-5.1, .48]),
         racer(RAPTOR, "Spark", [-4.96, -.89]), racer(COMET, "Comet 1", [-5.1, 1.94], 120),
         racer(RAPTOR, "Red Ember", [-.32, -.2], 270, [[-2.59, .26]]),
         racer(RAPTOR, "Red Dusk", [.35, .3], 90, [[2.57, .31]])],
        "A flight through Flash starts the relay. The west team must join the east team before the final horn. Red will switch crews in the strait.",
        "Pass Flash, then score West Light and East Light in order. Red wins with a 300-second lead at East Light.",
        ["Start paused. Select airborne Comet 1 and right-click Flash. Send Flare and Spark to West Light with chart orders.",
         "Select Meridian, Lark and Drift and right-click East Light before resuming. Stay in both circles until West Light scores.",
         "Use Sail (O) to send both skiffs east. Keep a two-racer lead at East Light for 105 seconds. Red aircraft count too."],
        [{"id": "flash", "type": "reach_area", "chart_label": "Flash", "callsigns": ["Comet 1"],
          "center_nm": [0, 2.35], "radius_nm": .76, "text": "Pass Flash with Comet 1"}, first, last],
        [rival_win(last, 300)],
        [flypast("relay_flight", [150, 190], [first, last], crosswise=True),
         {"id": "flight_time", "after": ["flash"], "message": "Flash confirmed. West Light is open for scoring."},
         {"id": "changeover", "after": ["west"], "side": "RED", "audience": "BLUE",
          "ai": [{"units": ["Red Ember"], "patrol_nm": [[2.76, -.39]]}],
          "message": "West Light scored. Release both skiffs for East Light. Build a lead of two there."}])


if __name__ == "__main__":
    for scenario in (twin_gates(), reef_run(), night_relay()):
        path = OUT / f"{scenario['id']}.json"
        path.write_text(json.dumps(scenario, indent=2) + "\n")
        print(path.name)
