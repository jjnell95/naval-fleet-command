"""Fictional unarmed relief exercises on the North Atlantic chart."""
from build_scenarios import Scenario
from build_pacific_lifeline import BLUE, RED, wing, crates, gate, computer_courses, move_gate
from operation_design import reach

HEALY = "USCGC Healy (WAGB 20)"
STORIS = "USCGC Storis (WAGB 21)"
BERTHOLF = "USCGC Bertholf (WMSL 750)"
SETTING = ("A fictional joint exercise in the Greenland Sea. Both teams are unarmed. "
           "The ships, routes, weather and air detachments represent a training problem. "
           "Snow and loose ice affect the view only.")


def relay(s, start, finish, limit_s, par_s, title, victory, orders):
    """An independent Red helicopter run and surface course put a clock on the exercise."""
    rival = "USNS Pecos (T-AO 197)"
    s.unit("usns_aoe_supply", "USNS Supply (T-AOE 6)", RED, [start[0]+4, start[1]+2], heading=0,
           speed=11, airlift_to=rival, air_wing=[wing("uscg_mh60t", "Red flight")])
    s.unit("usns_tao_kaiser", rival, RED, start, heading=0, speed=18, air_wing=[],
           ai_posture="breakout", patrol=[finish], roe="hold")
    s.d.update(collection="operations", victory_mode="all", pace_par_s=par_s, force_note=SETTING,
               operation_plan=[dict(title=f"{n:02d} / {head}", task=task) for n, (head, task) in enumerate(orders, 1)],
               ai_plans=[dict(id="red_relay", faction=RED, kind="protect_breakout", protect=[rival])])
    s.d["events"].extend([
        dict(id="race_report", when=reach([rival], finish, 6),
             message="Exercise control reports six miles left on the Red course. Check remaining tasks in F1."),
        dict(id="last_call", at_s=limit_s-300, message="Five minutes until the exercise ends.")])
    s.objectives(title, victory, [
        dict(id="red_finishes", type="all", of=[reach([rival], finish, 1.5), crates(rival, 1)],
             text="The Red team landed its cargo and crossed the finish first."),
        dict(id="deadline", type="time_elapsed", seconds=limit_s, text="Time ran out on the exercise.")])
    s.write()


def ice_edge():
    s = Scenario("arctic_01_ice_edge", "ICE EDGE RELAY", 71.0, -8.35, 82, 41,
                 start="2027-05-09T11:00:00", sea_state=2, wind_kn=13, visibility_nm=10,
                 neutral_factions=["NEUTRAL"], seed=9231,
                 description=("West of Jan Mayen, one Jayhawk must do two jobs. Land a crate on Storis and "
                              "bring four people off Bertholf. The flight changes ships when it delivers the crate. "
                              "Across the island the Red team is running a separate relay."))
    s.d["environment"].update(wind_from_deg=210, drift_ice=0.83, snowfall=0.56, cloud_cover=0.81)
    s.meta("Jan Mayen", "Introductory", 12, "Cutter group commander",
           "Fly a cargo transfer, sail to a revised rendezvous and send the same crew back out for a rescue.",
           "Deliver one crate to Storis, bring her to Ice Station and land all four people before Red finishes or 80 minutes pass.",
           ["In F3 select Healy. Use Airlift to send the MH-60T to Storis with one service crate.",
            "Plot Storis to Ice Station. Listen for a change to the rendezvous while the helicopter turns around.",
            "When the Jayhawk is ready aboard Storis, select Storis in F3. Use Rescue to collect four people from Bertholf."], SETTING)
    s.forces("USCGC Healy, Storis and Bertholf with one MH-60T Jayhawk. The Red team has its own ships and aircraft.")
    # The human starts at the helm. Only the computer gets an opening course.
    station = [-19, 3]
    s.unit("uscg_wagb_healy", HEALY, BLUE, [-21, -7], heading=8, speed=10, airlift_to=STORIS,
           air_wing=[wing("uscg_mh60t", "Jayhawk")])
    s.unit("uscg_wagb_storis", STORIS, BLUE, [-17, -6], heading=0, speed=9, rescue_from=BERTHOLF, air_wing=[])
    s.unit("uscg_wmsl_legend", BERTHOLF, BLUE, [-26, 6], heading=245, speed=4, awaiting_rescue=4, air_wing=[])
    s.d["events"] = [
        computer_courses((STORIS, station)),
        move_gate(STORIS, "Ice Station", [-15, 4], [-22, 4], [620, 810]),
        dict(id="ashore", after=["cargo"], message=(
            "Storis has the crate. The Jayhawk is now based aboard Storis. Check its turnaround in F3. "
            "When ready, choose Rescue and send it to Bertholf.")),
        dict(id="flight_check", at_s=2220,
             message="Flight check. Confirm the Jayhawk’s status aboard Storis and collect the four people from Bertholf.")]
    relay(s, [20, -12], [20, 12], 4800, 3380,
          "Four people landed safely, one crate delivered and Storis checked in at Ice Station.",
          [dict(crates(STORIS, 1), id="cargo", text="Land one service crate aboard Storis"),
           gate(STORIS, station, 1.2, "Ice Station"),
           dict(id="crew", type="people_rescued", callsigns=[BERTHOLF], count=4, text="Land all four people from Bertholf safely")],
          [("Change decks", "F3 → Healy → Airlift. Send the Jayhawk to Storis. Watch it land on the forward pad in the 3D view."),
           ("Find Ice Station", "Plot Storis to the circle. Check F1 when exercise control moves it. A visit to the old position does not count."),
           ("Lift the crew", "F3 → Storis → Rescue. When the Jayhawk is ready, send it to Bertholf. The count advances on landing.")])


ALVIN = "HOV Alvin"
STAR = "USCGC Polar Star (WAGB 10)"
TENDER = "R/V Atlantis (AGOR 25)"
FIELD = "Svalbard Airport"


def soundings():
    """Two casts at one station. A rescue helicopter also has to return safely."""
    s = Scenario("arctic_02_soundings", "SVALBARD SOUNDINGS", 78.18, 12.6, 134, 42,
                 start="2027-05-21T20:00:00", sea_state=1, wind_kn=7, visibility_nm=18,
                 neutral_factions=["NEUTRAL"], seed=9232,
                 description=("In the midnight sun west of Spitsbergen, Alvin is ready to sample two layers "
                              "of open water. Bring Atlantis to the recovery mark. A call from Polar Star "
                              "will need the visiting Air Force crew at Svalbard Airport."))
    s.d["environment"].update(wind_from_deg=265, drift_ice=0.20, cloud_cover=0.32)
    s.meta("Svalbard", "Intermediate", 15, "Expedition commander",
           "Keep a research submersible on station at two depths while coordinating an independent air rescue.",
           "Take both water samples, bring Atlantis to the recovery mark and land four people before Red or the 80-minute limit.",
           ["Open Sailing Orders (O). Select HOV Alvin and the 60 m task. Dispatch to Bottle Cast and choose Set 60 m. Hold for three minutes.",
            "Plot R/V Atlantis to Recovery. When Polar Star calls, open Rescue in F3 and send the HH-60W from Svalbard Airport.",
            "After the first sample, choose the 200 m task in Sailing Orders. Set 200 m and hold the same circle for four minutes."],
           SETTING + " The airport marker is shifted about one mile inland to match the chart.")
    s.forces("HOV Alvin and R/V Atlantis, USCGC Polar Star and one Air Force HH-60W based at Svalbard Airport. "
             "A separate Red relay runs farther west.")
    # Resolve both stations at the opening zoom. The airport is available in F3.
    s.d["map"].update(focus_center_nm=[-23.5, -0.65], focus_extent_nm=3.7)
    station, recovery = [-24, 0], [-23, -0.5]
    s.unit("us_hov_alvin", ALVIN, BLUE, [-24, -1.3], heading=0, speed=0, depth_m=0)
    s.unit("us_agor_atlantis", TENDER, BLUE, [-24, -1.5], heading=340, speed=0)
    # Natural Earth's generalized shore cuts through the runway.
    s.site("shore_air_station", FIELD, BLUE, 78.230, 15.465, rescue_from=STAR,
           air_wing=[wing("usaf_hh60w", "Jolly")])
    s.d["events"] = [
        dict(id="science_route", at_s=0, ai=[
            dict(units=[ALVIN], patrol_nm=[station], sample_depth_m=60),
            dict(units=[TENDER], patrol_nm=[recovery])]),
        dict(id="ice_call", at_s_window=[185, 355],
             reinforcements=[dict(platform="uscg_wagb_polar_star", callsign=STAR, faction=BLUE,
                                  position_nm=[-15, -6], heading_deg=345, speed_kn=7, awaiting_rescue=4, air_wing=[])],
             message="Polar Star reports four people ready. F3 → Svalbard Airport → Rescue. Send the HH-60W to Polar Star."),
        dict(id="next_cast", after=["shallow"], ai=[dict(units=[ALVIN], sample_depth_m=200)],
             message="First sample complete. Press O and select the second task for Alvin. Set 200 m and hold Bottle Cast for four minutes."),
        dict(id="sample_report", after=["deep"], message="Samples sealed. Check F1 for the recovery ship and rescue flight.")]
    def sample(key, depth, seconds, after):
        return dict(id=key, type="hold_area", chart_label="Bottle Cast", callsigns=[ALVIN], count=1,
                    center_nm=station, radius_nm=0.35, seconds=seconds, after=after, sample_depth_m=depth,
                    text=f"Keep Alvin at {depth} m for {seconds//60} min at Bottle Cast")
    relay(s, [-43, -13], [-43, 13], 4800, 3880,
          "Both samples sealed, Atlantis at Recovery and four people safely ashore.",
          [sample("shallow", 60, 180, []), sample("deep", 200, 240, ["shallow"]),
           dict(reach([TENDER], recovery, 0.4), id="recovery", chart_label="Recovery", text="Bring Atlantis to Recovery"),
           dict(id="crew", type="people_rescued", callsigns=[STAR], count=4, text="Land all four people from Polar Star safely")],
          [("First cast", "Open Sailing Orders (O). Dispatch Alvin to Bottle Cast and choose Set 60 m. Stay within 3 m of the sample depth."),
           ("Meet the ship", "Bring Atlantis to Recovery. Use Rescue in F3 to send the Svalbard Airport crew when Polar Star calls."),
           ("Deep cast", "Select the 200 m task and choose Set 200 m. Leaving the circle or sample depth resets that timer.")])


if __name__ == "__main__":
    ice_edge()
    soundings()
