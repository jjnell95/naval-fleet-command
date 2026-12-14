"""Two fictional, unarmed logistics trials in the Marianas.

Public platform names and the existing Natural Earth regional chart. Positions, dates,
weather, schedules and aircraft detachments are invented for this single-player campaign.
"""
from build_scenarios import Scenario
from operation_design import reach

BLUE, RED = "BLUE", "RED"
OHIO, SEAWOLF = "USS Ohio", "USS Seawolf"
RIDGE, JOHN = "USS Blue Ridge", "USNS John Lewis"
PULLER, CLARK, SPEARHEAD = "USS Lewis B. Puller", "USNS Lewis and Clark", "USNS Spearhead"
GUAM, SAIPAN = "Andersen Air Force Base", "Saipan International Airport"
FIELD, TILT = "shore_air_station", "usn_cmv22b"
SETTING = ("A fictional joint exercise on the Marianas chart. Both teams fly unarmed. "
           "Ship assignments, aircraft complements and transfer times are game estimates.")


def wing(platform, call, count=1, **kw):
    return dict(platform=platform, callsign=call, count=count, **kw)


def crates(base, count):
    return dict(type="supplies_delivered", callsigns=[base], count=count)


def gate(unit, point, radius, label):
    return dict(reach([unit], point, radius), id="relay", chart_label=label, text=f"Bring {unit} to {label}")


def computer_courses(*assignments):
    """Only an AI commander plots the opening legs. Players have the helm from the start."""
    return dict(id="opening_courses", at_s=0, ai=[dict(units=[unit], patrol_nm=[point])
                                                 for unit, point in assignments])


def move_gate(unit, label, first, second, at_s):
    """The referee changes the check-in point. Only a computer commander gets a new route."""
    shapes = []
    for name, point in (("east", first), ("west", second)):
        shapes.append(dict(id=name, ai=[dict(units=[unit], patrol_nm=[point])],
                           objectives=dict(update={"relay": dict(center_nm=point,
                                           text=f"Bring {unit} to the revised {label}")}),
                           message=f"Race control moved {label} to the {name}. Plot a new course for {unit} to the revised circle."))
    return dict(id="revised_gate", at_s_window=at_s, variants=shapes)


def race(s, rival, start, finish, limit_s, par_s, title, victory, orders):
    """The other team must both carry a load aboard and sail through its finish.

    The umpire reports progress without sharing a track. A time limit still applies
    if the rival aircraft diverts or its receiving deck is lost.
    """
    s.afloat("usns_epf_spearhead", rival, RED, *start, heading=0, speed=28,
             air_wing=[], ai_posture="breakout", patrol=[finish], roe="hold")
    s.d.update(collection="operations", victory_mode="all", pace_par_s=par_s, force_note=SETTING,
               operation_plan=[dict(title=f"{n:02d} / {head}", task=task) for n, (head, task) in enumerate(orders, 1)],
               ai_plans=[dict(id="red_relay", faction=RED, kind="protect_breakout", protect=[rival])])
    halfway = reach([rival], finish, 15)
    s.d["events"].extend([
        dict(id="race_report", when=halfway, message="Race control reports that Red has 15 miles to go. Check F1 for your remaining tasks."),
        dict(id="last_call", at_s=limit_s - 300, message="Race control closes the course in five minutes.")])
    s.objectives(title, victory, [
        dict(id="red_finishes", type="all", of=[reach([rival], finish, 1.5), crates(rival, 2)],
             text="Red delivered its load and crossed the finish first."),
        dict(id="deadline", type="time_elapsed", seconds=limit_s, text="The course closed before the relay was complete.")])
    s.write()


def marianas_relay():
    s = Scenario("lifeline_01_marianas", "MARIANAS RELAY", 14.3, 145.3, 175, 31,
                 start="2027-09-14T19:40:00", sea_state=3, wind_kn=12, visibility_nm=16,
                 neutral_factions=["NEUTRAL"], seed=9021,
                 description=("Two teams are racing to reopen an island supply line. At dawn your transports are loaded at Andersen. "
                              "Saipan needs nine crates. At sea, Ohio must check in at Relay Gate. Race control will move the gate once. "
                              "Red wins by bringing a load aboard its own transport ship and crossing the finish."))
    s.meta("Mariana Islands", "Introductory", 12, "Joint lift coordinator",
           "Plan a mixed airlift, read the landing log and change a submarine's route during a timed exercise.",
           "Deliver nine crates to Saipan and bring Ohio to Relay Gate before Red finishes or one hour elapses.",
           ["Plot Ohio to Relay Gate. Check the new circle when race control calls.",
            "Open F3 at Andersen and choose Airlift. Dispatch two or more loads to Saipan. The C-5M carries six and the C-17A four.",
            "Check deliveries in F1. For bonus credit send Blue Ridge's CMV-22B to John Lewis."], SETTING)
    s.forces("USS Ohio, USS Blue Ridge, USNS John Lewis and the Andersen airlift detachment. Red runs a separate lane.")
    s.site(FIELD, GUAM, BLUE, 13.584, 144.930, airlift_to=SAIPAN,
           air_wing=[wing("usaf_c5m", "C-5M"), wing("usaf_c17a", "C-17A"), wing("usaf_c130j30", "C-130J"),
                     wing("usn_c40a", "C-40A"), wing("usaf_kc46a", "KC-46A")])
    s.site(FIELD, SAIPAN, BLUE, 15.119, 145.729, air_wing=[])
    relay = [-50, -19]
    s.unit("usn_sub_ohio", OHIO, BLUE, [-50, -29], heading=0, depth_m=35)
    s.unit("usn_lcc_blue_ridge", RIDGE, BLUE, [-42, -5], air_wing=[wing(TILT, "Navy")], airlift_to=JOHN)
    s.unit("usns_tao_john_lewis", JOHN, BLUE, [-31, 14], heading=350, speed=10, air_wing=[])
    rival = "USNS Millinocket"
    s.site(FIELD, "Tinian International Airport", RED, 14.999, 145.619, airlift_to=rival,
           air_wing=[wing(TILT, "Red Lift")])
    s.d["events"] = [
        computer_courses((OHIO, relay)),
        move_gate(OHIO, "Relay Gate", [-46, -19], [-54, -19], [240, 400]),
        dict(id="first_receipt", when=crates(SAIPAN, 1),
             message="Saipan reports the first load on the ground. F1 shows the total received."),
        dict(id="receipt", after=["supply"], message="Saipan has its nine crates. Check Ohio's position at Relay Gate.")]
    race(s, rival, (14.02, 146.05), [43.7, 17.4], 3600, 1770,
         "Saipan received nine crates and Ohio reached Relay Gate.",
         [dict(crates(SAIPAN, 9), id="supply", text="Deliver nine service crates to Saipan"),
          gate(OHIO, relay, 1.6, "Relay Gate"),
          dict(crates(JOHN, 2), id="ship_delivery", optional=True, text="Bonus delivery to John Lewis")],
         [("Load the air bridge", "Dispatch from Andersen in F3. Combine aircraft to carry at least nine crates. A load counts at touchdown."),
          ("Follow Ohio", "Plot a course to Relay Gate. Check Ohio's speed and arrival time again when race control moves the gate."),
          ("Beat the clock", "Finish in 29 min 30 s for full pace credit. Red can finish before the one-hour limit.")])


def deck_relay():
    s = Scenario("lifeline_02_crossdeck", "CROSSDECK AT DUSK", 15.0, 146.0, 130, 32,
                 start="2027-09-16T08:10:00", sea_state=5, wind_kn=25, visibility_nm=7,
                 neutral_factions=["NEUTRAL"], seed=9022,
                 description=("A squall has scattered the supply group east of Saipan. The two receiving ships have one spot each. "
                              "Send a loaded Osprey to each, then bring Spearhead into North Roads. "
                              "Seawolf is due at the check-in circle before the course closes. Race control will shift that circle once."))
    s.d["environment"]["rain_intensity"] = 0.65
    s.meta("Mariana Islands", "Intermediate", 15, "Sea base commander",
           "Reserve two moving decks, watch the approaches in poor weather and coordinate a surface arrival with a submarine check-in.",
           "Deliver to both ships, bring the loaded Spearhead to North Roads and check in Seawolf before Red finishes or 55 minutes elapse.",
           ["Plot Seawolf to Sound Gate. Revise the course on the umpire's call.",
            "In F3 dispatch a CMV-22B to Spearhead and another to Harvey Milk. Either source deck can send a load.",
            "Increase Spearhead's speed to reach North Roads in time. The crates must be aboard when the ship checks in."], SETTING)
    s.forces("USS Lewis B. Puller and USNS Lewis and Clark supply the Ospreys. USNS Spearhead and USNS Harvey Milk receive them. USS Seawolf reports at Sound Gate.")
    milk = "USNS Harvey Milk"
    s.unit("usn_esb_puller", PULLER, BLUE, [18, -18], heading=355, airlift_to=SPEARHEAD,
           air_wing=[wing(TILT, "Navy", 2)])
    s.unit("usns_take_lewis_clark", CLARK, BLUE, [27, -15], heading=10, airlift_to=milk, air_wing=[wing(TILT, "Fleet")])
    roads, relay = [6, 22], [24, 16]
    s.unit("usns_epf_spearhead", SPEARHEAD, BLUE, [7, 9], heading=350, speed=9, air_wing=[])
    s.unit("usns_tao_john_lewis", milk, BLUE, [35, 7], heading=12, speed=12, air_wing=[])
    s.unit("usn_sub_seawolf", SEAWOLF, BLUE, [24, 6], heading=0, depth_m=45)
    # These returning units are additional resources. Either can be absent under Carry losses.
    s.unit("usn_sub_ohio", OHIO, BLUE, [-1, -9], heading=45, depth_m=60)
    s.unit("usn_lcc_blue_ridge", RIDGE, BLUE, [4, -12], air_wing=[wing(TILT, "Reserve", ready_after_s=600)])
    rival = "USNS Brunswick"
    s.unit("usns_take_lewis_clark", "USNS Carl Brashear", RED, [55, -31], heading=0,
           air_wing=[wing(TILT, "Red Lift")], airlift_to=rival)
    s.d["events"] = [
        computer_courses((SEAWOLF, relay), (SPEARHEAD, roads)),
        move_gate(SEAWOLF, "Sound Gate", [28, 16], [20, 16], [360, 605]),
        dict(id="spearhead_loaded", after=["fast_load"],
             message="Spearhead has the crates. Bring her inside North Roads for handover."),
        dict(id="fuel_ship_ready", after=["second_load"], message="Harvey Milk confirms receipt. One landing spot is now occupied.")]
    race(s, rival, (14.75, 146.95), [55.1, 17.8], 3300, 1920,
         "Both crews received their supplies. Spearhead made North Roads and Seawolf checked in.",
         [dict(crates(SPEARHEAD, 2), id="fast_load", text="Deliver two crates to Spearhead"),
          dict(crates(milk, 2), id="second_load", text="Deliver two crates to Harvey Milk"),
          dict(reach([SPEARHEAD], roads, 2), id="roads", chart_label="North Roads", after=["fast_load"],
               text="Bring the loaded Spearhead to North Roads"),
          gate(SEAWOLF, relay, 1.7, "Sound Gate")],
         [("Book the decks", "Assign two airlifts in F3. Each destination has a single parking space. Check the chosen destination before dispatching."),
          ("Coordinate arrivals", "The transports follow the receiving ships. Check touchdown in Flight History. A diversion keeps the cargo aboard the aircraft."),
          ("Finish the run", "Adjust Seawolf's course when Sound Gate moves. Finish in 32 minutes for full pace credit. Red can finish before the 55-minute limit.")])


if __name__ == "__main__":
    marianas_relay()
    deck_relay()
