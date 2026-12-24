"""Four 2027 operations in the Western Pacific, the Gulf and the Mediterranean.

    python3 tools/scenarios/build_theatres.py     # rebuilds the 2027 theatre catalogue, then the missions

Real geography from the regional Natural Earth extractions, real class names and squadron
identities, fictional situations. Nothing here is a plan or a prediction; each mission is a
tactical problem built from public platform families. Sources and model limits: docs/THEATRES_2027.md.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import geography as g
import theatres_2027 as cat
from build_scenarios import Scenario, hold, targets, protected, arrival, lost


def cvw5(fighters=6, lightnings=4, growlers=2, hawkeyes=2, asw=3, suw=1):
    """Carrier Air Wing Five, the forward-deployed wing, sized for one scenario."""
    return [
        {"platform": "usn_fighter_fa18e", "count": fighters, "squadron": "VFA-27", "callsign": "Mace", "first_modex": 201},
        {"platform": "usn_fighter_fa18f", "count": 2, "squadron": "VFA-102", "callsign": "Diamondback", "first_modex": 101},
        {"platform": "usn_fighter_f35c", "count": lightnings, "squadron": "VFA-147", "callsign": "Argonaut", "first_modex": 301},
        {"platform": "usn_ea_ea18g", "count": growlers, "squadron": "VAQ-141", "callsign": "Shadowhawk", "first_modex": 501},
        {"platform": "usn_aew_e2d", "count": hawkeyes, "squadron": "VAW-125", "callsign": "Torch", "first_modex": 601},
        {"platform": "usn_helo_mh60r", "count": asw, "squadron": "HSM-77", "callsign": "Saberhawk", "first_modex": 701},
        {"platform": "usn_helo_mh60s", "count": suw, "squadron": "HSC-12", "callsign": "Golden Falcon", "first_modex": 611},
    ]


def pla_field(j16=0, kj500=0, y8q=0, h6j=0, isr_patrol=None, strike_patrol=None):
    out = []
    if h6j:
        out.append({"platform": "pla_bomber_h6j", "count": h6j, "squadron": "Naval aviation bomber regiment", "callsign": "Badger", "first_modex": 11})
    if j16:
        out.append({"platform": "pla_fighter_j16", "count": j16, "squadron": "Naval aviation fighter regiment", "callsign": "Flanker", "first_modex": 21})
    if kj500:
        out.append({"platform": "pla_aew_kj500", "count": kj500, "squadron": "Early warning regiment", "callsign": "Eye", "first_modex": 31})
    if y8q:
        out.append({"platform": "pla_mpa_y8q", "count": y8q, "squadron": "Patrol regiment", "callsign": "Skate", "first_modex": 41})
    for entry in out:
        if isr_patrol and entry["platform"] in ("pla_aew_kj500", "pla_mpa_y8q"):
            entry["patrol_nm"] = isr_patrol
        if strike_patrol and entry["platform"] in ("pla_bomber_h6j", "pla_fighter_j16"):
            entry["patrol_nm"] = strike_patrol
    return out


# ==============================================================================================

def taiwan_strait():
    s = Scenario("pacific_02_taiwan_strait", "TAIWAN STRAIT: THE PICKET LINE", 24.0, 123.0, 560, 22,
                 layer=(150, 0.5), cz_range_nm=30, sea_state=4, wind_kn=22, visibility_nm=8, start="2027-04-07T21:30:00",
                 neutral_factions=["NEUTRAL"], seed=42,
                 description=("Ronald Reagan, Robert Smalls, the Flight III destroyer Jack H. Lucas and Rafael Peralta hold a picket east of Taiwan while a PLAN surface group led by the Type 055 "
                              "Nanchang works south along the Ryukyu chain. Two Japanese destroyers extend the line to the north-east. "
                              "A bomber raid is already airborne from the mainland, a KJ-500 is directing it, a coastal battery on the "
                              "Fujian shore covers the strait itself, and a ballistic-missile battery inland will fire at anything the "
                              "network classifies. Five hours of watch; the carrier and the cruiser must survive them."))
    s.meta("Western Pacific", "Advanced", 35, "Carrier strike group commander",
           "Layered air defence against a coordinated raid, ballistic missile defence, emissions discipline against an early-warning aircraft, and the cost of moving west into a coastal battery's reach",
           "Keep Reagan and Robert Smalls afloat for five hours. Break the raid before it launches; hold the picket east of the island.",
           ["Launch a Hawkeye and a Lightning section early; the picture is worth more than the missiles.",
            "Keep the Aegis ships between the group and the north-east, where the H-6Js and the Type 055 both are. Robert Smalls and Maya carry the SM-3s; Jack H. Lucas the SM-6s. That is the ballistic-missile defence.",
            "Everything west of Taiwan is inside the Pingtan battery's reach. The carrier does not go there."],
           setting_note="A fictional April 2027 crisis in the Western Pacific. Real geography, real class names; the deployment and the engagement are invented.")
    s.afloat("usn_cvn_nimitz", "USS Ronald Reagan (CVN 76)", "BLUE", 23.4, 124.6, 30, 20,
             air_wing=cvw5(fighters=6, lightnings=4, growlers=2, hawkeyes=2, asw=3, suw=1))
    s.afloat("usn_cg_ticonderoga", "USS Robert Smalls (CG 62)", "BLUE", 23.55, 124.85, 30, 20)
    s.afloat("usn_ddg_arleigh_burke_iia", "USS Rafael Peralta (DDG 115)", "BLUE", 23.3, 124.3, 30, 20)
    s.afloat("usn_ddg_burke_iii", "USS Jack H. Lucas (DDG 125)", "BLUE", 23.7, 124.4, 30, 20)
    s.afloat("jmsdf_ddg_maya", "JS Maya (DDG 179)", "BLUE", 24.5, 125.1, 40, 18,
             patrol=[s.xy(24.3, 124.9), s.xy(25.0, 126.2)])
    s.afloat("jmsdf_dd_akizuki", "JS Akizuki (DD 115)", "BLUE", 24.85, 125.6, 40, 18,
             patrol=[s.xy(24.6, 125.3), s.xy(25.4, 126.2)])
    s.afloat("usn_ssn_virginia", "USS Vermont (SSN 792)", "BLUE", 24.9, 124.0, 350, 8, depth_m=160, radar_on=False)
    s.site("shore_air_station", "Kadena Air Base", "BLUE", 26.356, 127.768,
           air_wing=[{"platform": "usaf_fighter_f16c", "count": 4, "squadron": "14th FS det", "callsign": "Samurai", "first_modex": 11},
                     {"platform": "usn_mpa_p8a", "count": 1, "squadron": "VP-47", "callsign": "Golden Sword", "first_modex": 41},
                     {"platform": "usn_uav_mq4c", "count": 1, "squadron": "VUP-19 det", "callsign": "Triton", "first_modex": 51}])
    # PLAN surface group coming down the Ryukyu chain toward the picket.
    # The surface group starts in the East China Sea a little beyond YJ-18 reach of the picket and
    # works south along the Ryukyus. Its ballistic rounds and the raid arrive first; the group's
    # own missiles become the problem in the second hour, which is the time the air wing has to
    # find it. Started inside reach, it emptied its magazines at the carrier before the player
    # had given an order.
    s.afloat("pla_ddg_type055", "Nanchang (101)", "RED", 28.6, 125.8, 200, 18, patrol=[s.xy(26.8, 125.6), s.xy(25.6, 125.3)])
    s.afloat("pla_ddg_type052d", "Xi'an (153)", "RED", 28.75, 126.05, 200, 18, patrol=[s.xy(27.0, 125.85), s.xy(25.8, 125.55)])
    s.afloat("pla_ffg_type054a", "Xuzhou (530)", "RED", 28.45, 125.55, 200, 18, patrol=[s.xy(26.6, 125.35), s.xy(25.4, 125.05)])
    s.afloat("pla_aor_type903a", "Qiandaohu (886)", "RED", 29.0, 125.9, 200, 14, patrol=[s.xy(27.6, 125.8), s.xy(28.8, 125.6)])
    s.afloat("pla_ssn_type093b", "Type 093B (Shang II)", "RED", 23.85, 123.5, 120, 8, depth_m=170, radar_on=False,
             patrol=[s.xy(23.6, 124.6), s.xy(23.9, 123.4)])
    # The raid: already up over the interior and heading for the group, searching with its own
    # radars. It starts far enough west that its launch point is an hour away: the ballistic
    # salvo arrives first, the picket has time to recover its channels and get its fighters and
    # the early-warning aircraft out, and then the raid comes.
    for i in range(4):
        s.unit("pla_bomber_h6j", "Badger %d" % (i + 1), "RED", s.xy(29.7 + i * 0.08, 115.6 + i * 0.15), 135, 430,
                 ai_posture="breakout", patrol=[s.xy(24.4, 125.2), s.xy(23.6, 125.0)])
    s.site("shore_air_station", "Huian Air Base", "RED", 25.033, 118.821,
           air_wing=pla_field(j16=6, kj500=1,
                              isr_patrol=[s.xy(25.6, 122.4), s.xy(24.4, 123.6), s.xy(25.8, 123.4)],
                              strike_patrol=[s.xy(25.2, 123.2), s.xy(24.0, 124.4)]))
    s.site("pla_battery_yj12b", "Pingtan coastal battery", "RED", 25.52, 119.80)
    s.site("pla_asbm_df21d", "PLARF battery, Fujian interior", "RED", 24.80, 116.50)
    s.afloat("civ_merchant_bulk", "MV Keelung Express", "NEUTRAL", 24.9, 123.0, 60, 13, patrol=[s.xy(25.6, 124.8), s.xy(24.4, 121.9)])
    s.afloat("civ_merchant_bulk", "MV Pacific Meridian", "NEUTRAL", 23.0, 125.5, 20, 14, patrol=[s.xy(26.0, 126.6), s.xy(22.0, 124.8)])
    s.d["victory_mode"] = "any"
    s.objectives("Sustain a five-hour watch east of Taiwan, or neutralize Nanchang and Xi'an. Losing the carrier or the cruiser fails the mission.",
        [hold(5), targets(["Nanchang (101)", "Xi'an (153)"], "Neutralize the surface group's air-defence ships")],
        [protected(["USS Ronald Reagan (CVN 76)", "USS Robert Smalls (CG 62)", "MV Keelung Express", "MV Pacific Meridian"])])
    s.forces("US/Japan: 1 carrier (CVW-5 det), 1 cruiser, 1 Flight III and 1 Flight IIA destroyer, 2 JMSDF destroyers, 1 submarine, Kadena det  ·  PLAN: 1 Type 055, 1 Type 052D, 1 Type 054A, 1 replenishment ship, 1 submarine, 4 H-6J airborne, Huian fighter and early-warning det, 2 coastal batteries  ·  Neutral shipping")
    return s


def hormuz():
    s = Scenario("gulf_01_hormuz", "STRAIT OF HORMUZ: TANKER TRANSIT", 26.3, 56.6, 240, 25,
                 layer=(30, 0.3), cz_range_nm=0, sea_state=2, wind_kn=12, visibility_nm=9, start="2027-05-19T02:00:00",
                 neutral_factions=["NEUTRAL"], seed=45,
                 description=("Escort at least two of the three tankers through the Strait of Hormuz. Keep them in the Gulf of Oman handover area for five minutes before the ten-hour deadline. A US destroyer, a British "
                              "Type 45 and a French frigate escort them past Qeshm and Larak against an IRGC swarm, a midget submarine "
                              "in the lane, a Kilo waiting outside, drones from the coast and two mobile shore batteries in their hides: "
                              "a Qader battery on Qeshm, expected to come out within the first quarter hour, and a ballistic-missile "
                              "battery behind Bandar Abbas that fires on whatever the drones report. A P-8A detachment at "
                              "Al Dhafra can help. The destroyer's Tomahawks and Languedoc's MdCN can reach a battery once it shows itself; "
                              "your rules of engagement decide whether they do before it fires again."))
    s.meta("Persian Gulf", "Advanced", 30, "Escort group commander",
           "Convoy defence in confined water: fast-attack-craft swarms, one-way attack drones, a midget submarine, shore-based cruise and ballistic missiles, and neutral traffic everywhere",
           "Bring at least two of the three tankers out into the Gulf of Oman. The escorts survive by shooting early; the tankers survive by your station-keeping.",
           ["Paul Ignatius is formed ahead of the convoy in the outbound lane, Duncan on the Iranian side and Languedoc astern, where her sonar meets the Ghadir; Return to Station puts any of them back.",
            "The swarm comes from Qeshm at fifty knots. Radar on, weapons free, and guns for anything inside five miles: a Harpoon or an Exocet that loses a boat in the strait will find a dhow, and a neutral sunk by your fire ends the mission.",
            "The Khalij Fars battery fires on drone reports. Killing the drones early is cheaper than stopping the missiles late."],
           setting_note="A fictional May 2027 crisis. Real geography and traffic lanes, real class names; the deployment and the engagement are invented.")
    convoy = [("MT Gulf Horizon", 26.45, 55.92), ("MT Ras Laffan Pride", 26.42, 55.80), ("MT Aegean Dawn", 26.48, 55.72)]
    exit_box = s.xy(25.55, 57.5)
    route = [s.xy(26.5, 56.35), s.xy(26.25, 56.85), exit_box]
    for name, lat, lon in convoy:
        s.afloat("civ_tanker_vlcc", name, "BLUE", lat, lon, 100, 13, radar_on=True, patrol=route)
    s.afloat("usn_ddg_arleigh_burke_iia", "USS Paul Ignatius (DDG 117)", "BLUE", 26.47, 56.08, 100, 13)
    s.afloat("rn_ddg_type45", "HMS Duncan (D 37)", "BLUE", 26.52, 55.98, 100, 13)
    s.afloat("fra_ffg_fremm", "FS Languedoc (D 653)", "BLUE", 26.38, 55.62, 100, 13)
    s.site("shore_air_station", "Al Dhafra Air Base", "BLUE", 24.248, 54.548,
           air_wing=[{"platform": "usn_mpa_p8a", "count": 1, "squadron": "VP-45 det", "callsign": "Pelican", "first_modex": 31}])
    for i in range(6):
        s.afloat("irn_fac_peykaap3", "Peykaap %d" % (i + 1), "RED", 26.98 + (i % 2) * 0.02, 56.28 + i * 0.025, 200, 30,
                 ai_posture="breakout", patrol=[s.xy(26.95, 56.6), s.xy(26.65, 56.62), s.xy(26.3, 56.8)])
    s.afloat("irn_pgg_houdong", "Thondor 1", "RED", 27.05, 56.2, 120, 18, patrol=[s.xy(26.96, 56.62), s.xy(26.62, 56.7)])
    s.afloat("irn_pgg_houdong", "Thondor 2", "RED", 27.03, 56.12, 120, 18, patrol=[s.xy(26.97, 56.58), s.xy(26.66, 56.6)])
    s.afloat("irn_ssm_ghadir", "Ghadir", "RED", 26.46, 56.55, 270, 3, depth_m=28, radar_on=False, patrol=[s.xy(26.5, 56.3), s.xy(26.4, 56.7)])
    s.afloat("irn_ssk_kilo_877ekm", "Tareq (901)", "RED", 25.7, 57.25, 300, 4, depth_m=100, radar_on=False,
             patrol=[s.xy(25.9, 57.0), s.xy(25.5, 57.6)])
    s.afloat("irn_ffg_moudge", "Dena (75)", "RED", 26.2, 56.9, 250, 14, patrol=[s.xy(26.0, 57.1), s.xy(26.35, 56.6)])
    s.afloat("irn_ffg_alvand", "Alborz (72)", "RED", 25.5, 57.7, 300, 14, patrol=[s.xy(25.35, 57.95), s.xy(25.45, 57.4)])
    s.site("irn_battery_qader", "Qeshm coastal battery", "RED", 26.76, 55.88)
    s.site("irn_asbm_khalij_fars", "Bandar Abbas ballistic battery", "RED", 27.30, 56.42)
    s.site("irn_drone_site_shahed", "Minab drone site", "RED", 27.10, 56.95)
    s.site("irn_sam_bavar373", "Bandar Abbas SAM site", "RED", 27.25, 56.20)
    s.site("shore_air_station", "Bandar Abbas Air Base", "RED", 27.22, 56.37,
           air_wing=[{"platform": "irn_uav_mohajer6", "count": 2, "squadron": "UAV group", "callsign": "Mohajer", "first_modex": 81,
                      "patrol_nm": [s.xy(26.5, 56.4), s.xy(26.2, 57.0), s.xy(26.6, 56.0)]}])
    s.afloat("civ_merchant_bulk", "MV Khor Fakkan Trader", "NEUTRAL", 26.15, 56.75, 300, 12, patrol=[s.xy(26.45, 56.45), s.xy(26.4, 55.9), s.xy(26.35, 55.0)])
    s.afloat("civ_fishing_trawler", "Dhow Al Noor", "NEUTRAL", 26.4, 56.45, 60, 6, patrol=[s.xy(26.6, 56.6), s.xy(26.3, 56.2)])
    s.objectives("Bring at least two tankers into the Gulf of Oman box within ten hours. Losing all three, or Paul Ignatius, fails the mission; neutral traffic is protected.",
        [arrival("transit", [c[0] for c in convoy], exit_box, 8, "Two tankers cleared the strait")],
        [{"id": "convoy_lost", "type": "all_units_lost", "callsigns": [c[0] for c in convoy], "text": "Every tanker was lost"},
         protected(["USS Paul Ignatius (DDG 117)"]),
         # Neutral traffic is protected by the rules of engagement, not by the escort: a round
         # that loses its target in the strait and finds a dhow ends the mission, and the failure
         # has to say so.
         {"id": "neutral_sunk", "type": "unit_lost", "caused_by": "BLUE", "callsigns": ["MV Khor Fakkan Trader", "Dhow Al Noor"],
          "text": "Neutral vessel sunk by own fire"},
         {"id": "deadline", "type": "time_elapsed", "seconds": 36000, "text": "The transit window closed"}])
    s.d["objectives"]["victory"][0]["count"] = 2
    s.forces("US/UK/France: 1 destroyer, 1 air-defence destroyer, 1 frigate, 3 tankers, Al Dhafra patrol det  ·  Iran: 6 fast attack craft, 2 missile boats, 1 midget submarine, 1 Kilo, 2 frigates, 2 UAVs, coastal, ballistic, drone and SAM sites  ·  Neutral traffic")
    return s


def fujairah_approach():
    s = Scenario("gulf_02_fujairah", "GULF OF OMAN: THE FUJAIRAH APPROACH", 25.3, 56.7, 130, 27,
                 layer=(30, 0.3), cz_range_nm=0, sea_state=2, wind_kn=10, visibility_nm=9, start="2027-06-02T02:30:00",
                 neutral_factions=["NEUTRAL"], seed=47,
                 description=("Someone has mined the anchorage off Fujairah. Two loaded tankers wait to seaward with nowhere else to go. "
                              "Open a lane, bring both of them into the anchorage and hold them there for five minutes, inside six and a half hours. "
                              "USS Canberra hunts mines and sweeps for them with offboard vehicles. USS Lewis B. Puller has two Sea Dragons that tow sweeps. "
                              "The three Knighthawks destroy what is found, four mines a sortie. USS Paul Ignatius guards all of them, because none of them can guard herself. "
                              "The port authority has marked the water it fears. It does not know where the mines are, how many there are or what kind."))
    s.meta("Gulf of Oman", "Intermediate", 45, "Mine countermeasures commander",
           "Mine hunting, sweeping and neutralising; choosing where to cut a lane, how wide to make it and when it is safe enough to use",
           "Bring both tankers into the anchorage. You will never be told the lane is clear; decide how sure you need to be.",
           ["Hook Canberra and choose Clear mines in an area. Click two corners of a box across the lane you want. The preview gives the time for one pass.",
            "Launch the helicopters from Puller and Canberra (F3), hook them once airborne and give them a box of their own, ahead of the ship. Sea Dragons sweep every kind of mine; Canberra's sweep does nothing to a contact mine. Knighthawks carry four neutralisers and go back for more.",
            "Shaded water has been searched once. A bottom mine is hard to find and one pass misses some. A big ship at speed is what sets it off, so bring the tankers through slowly.",
            "Fast boats will come from the north for the tankers and Canberra. Put Paul Ignatius in their way and attack them once they are identified; nobody else here can. She can also feel her way through a field with active sonar below ten knots, but only for moored mines."],
           setting_note="A fictional June 2027 crisis. Real geography and class names; the deployment and the minefields are invented. The Sea Dragons left the region in 2025 and are brought back for this one. In August 1987 the loaded tanker Texaco Caribbean struck a mine approaching this anchorage.")
    anchorage = [-13.0, -3.0]
    # Not the Hormuz convoy: a tanker lost there would be missing here with Carry losses on.
    tankers = ["MT Dhofar Star", "MT Celtic Reach"]
    s.unit("civ_tanker_vlcc", tankers[0], "BLUE", [8.0, -5.0], 270, 0, radar_on=True)
    s.unit("civ_tanker_vlcc", tankers[1], "BLUE", [10.0, -7.5], 270, 0, radar_on=True)
    s.unit("usn_lcs_independence", "USS Canberra (LCS 30)", "BLUE", [-3.5, -3.5], 270, 6, air_wing=[
        {"platform": "usn_helo_mh60s", "count": 1, "squadron": "HSC det", "callsign": "Archer", "first_modex": 11}])
    s.unit("usn_esb_puller", "USS Lewis B. Puller (ESB 3)", "BLUE", [1.0, -9.0], 270, 0, air_wing=[
        {"platform": "usn_mh53e", "count": 2, "squadron": "AMCM det", "callsign": "Dragon", "first_modex": 1},
        {"platform": "usn_helo_mh60s", "count": 2, "squadron": "HSC det", "callsign": "Knight", "first_modex": 21}])
    s.unit("usn_ddg_arleigh_burke_iia", "USS Paul Ignatius (DDG 117)", "BLUE", [-4.0, 5.0], 0, 10)
    for i in range(4):
        s.unit("irn_fac_peykaap3", "Peykaap %d" % (i + 1), "RED", [4.0 + 1.2 * i, 52.0 + 1.0 * (i % 2)], 190, 25,
               ai_posture="breakout", patrol=[[2.0, 20.0], [4.0, -4.0]])
    s.unit("irn_ssm_ghadir", "Ghadir", "RED", [6.0, 14.0], 200, 3, depth_m=28, radar_on=False, patrol=[[2.0, 4.0], [9.0, -2.0]])
    s.unit("civ_fishing_trawler", "Dhow Al Bahr", "NEUTRAL", [3.0, 16.0], 180, 6, patrol=[[12.0, 6.0], [14.0, 24.0]])
    s.unit("civ_merchant_bulk", "MV Sohar Trader", "NEUTRAL", [22.0, -20.0], 340, 12, patrol=[[18.0, 40.0], [24.0, -24.0]])
    # Four fields round one anchorage, each a different problem. The east side, straight in from
    # sea, is thick with moored influence mines. The north is bottom mines, the hardest to find. The
    # south is contact mines a hunter sees easily. A few more lie in the anchorage itself, so a lane
    # that stops at its edge is not finished.
    s.d["minefields"] = [
        dict(id="east", faction="RED", kind="moored", depth_m=16, rows=8, columns=10, corners_nm=[[-11.2, -5.5], [-9.2, -0.5]],
             reported_to="BLUE", reported_nm=[[-17.0, -8.5], [-7.5, 2.5]], label="PORT AUTHORITY: MINES REPORTED"),
        dict(id="north", faction="RED", kind="bottom", rows=4, columns=8, corners_nm=[[-15.0, -0.8], [-11.5, 1.2]]),
        dict(id="south", faction="RED", kind="contact", depth_m=5, rows=5, columns=10, corners_nm=[[-15.5, -7.4], [-11.2, -5.6]]),
        dict(id="anchorage", faction="RED", kind="bottom", rows=3, columns=4, corners_nm=[[-14.4, -4.6], [-11.6, -1.6]]),
    ]
    s.d["map"].update(focus_center_nm=[-3.5, -1.0], focus_extent_nm=34)
    s.objectives("Bring both tankers into the Fujairah anchorage. A holed tanker or the loss of Canberra fails the mission.",
        [arrival("anchorage", tankers, anchorage, 1.8, "Both tankers reached the anchorage")],
        [protected(tankers + ["USS Canberra (LCS 30)"]),
         # One mine does not sink a tanker this size, but it closes the port. Without this a rush
         # through the field was worth the gamble.
         {"id": "tanker_holed", "type": "unit_damaged", "callsigns": tankers, "health_below": 0.8, "text": "A loaded tanker was holed and the port closed"},
         {"id": "neutral_sunk", "type": "unit_lost", "caused_by": "BLUE", "callsigns": ["Dhow Al Bahr", "MV Sohar Trader"], "text": "Neutral vessel sunk by own fire"},
         {"id": "deadline", "type": "time_elapsed", "seconds": 23400, "text": "The tankers were ordered away"}])
    s.d["objectives"]["victory"][0]["count"] = 2
    s.forces("US: 1 littoral combat ship with 1 helicopter, 1 expeditionary base with 4 helicopters, 1 destroyer, 2 chartered tankers  ·  Iran: 4 fast attack craft, 1 midget submarine, minefields of unknown extent  ·  Neutral traffic")
    return s


def tartus_line():
    s = Scenario("med_01_tartus", "EASTERN MEDITERRANEAN: THE TARTUS LINE", 34.4, 33.8, 300, 26,
                 layer=(90, 0.5), cz_range_nm=25, sea_state=3, wind_kn=14, visibility_nm=10, start="2027-10-06T04:10:00",
                 neutral_factions=["NEUTRAL"], seed=46,
                 description=("Mistral must reach a holding box south of Cyprus with the Charles de Gaulle group screening her, on a sea "
                              "lane full of neutral traffic. The Russian Mediterranean squadron is at sea between you and the Syrian coast: "
                              "the frigate Admiral Grigorovich with Kalibr, a Buyan-M, the Kilo Krasnodar, Su-34s and Su-35s at Khmeimim "
                              "under an S-400 umbrella, and a Bastion battery above Tartus. Typhoons and a Poseidon fly from Akrotiri."))
    s.meta("Mediterranean", "Advanced", 30, "Task force commander",
           "Screening a high-value unit through neutral traffic, fighting a land-based air threat under a long-range SAM umbrella, and a coastal battery that only shows itself when it radiates",
           "Deliver Mistral to the box south of Cyprus. Identify before engaging; the lane is full of ships that are nobody's enemy.",
           ["Launch an E-2C and a Rafale section; keep them west of the Syrian coast and its S-400.",
            "Suffren goes east first, to find Krasnodar before Krasnodar finds Mistral.",
            "The Bastion battery reaches 130 miles when it has a track. Stay outside its radar, or make sure nothing else is giving it one.",
            "Provence and Suffren carry MdCN. Once the battery shows itself on the plot it can be struck from far outside its reach, through the S-400."],
           setting_note="A fictional October 2027 crisis. Real geography, real class and unit names; the deployment and the engagement are invented.")
    s.afloat("fra_lhd_mistral", "FS Mistral (L 9013)", "BLUE", 34.15, 31.4, 80, 16, patrol=[s.xy(33.85, 33.6)])
    s.afloat("fra_cvn_charles_de_gaulle", "FS Charles de Gaulle (R 91)", "BLUE", 34.35, 31.8, 80, 18,
             air_wing=[{"platform": "fra_fighter_rafale_m", "count": 6, "squadron": "Flottille 11F", "callsign": "Rafale", "first_modex": 11},
                       {"platform": "fra_aew_e2c", "count": 1, "squadron": "Flottille 4F", "callsign": "Hawkeye", "first_modex": 1},
                       {"platform": "nato_helo_nh90_nfh", "count": 2, "squadron": "Flottille 33F", "callsign": "Caiman", "first_modex": 31},
                       {"platform": "fra_helo_panther", "count": 1, "squadron": "Flottille 36F", "callsign": "Panther", "first_modex": 41}])
    s.afloat("ita_ddg_horizon", "ITS Andrea Doria (D 553)", "BLUE", 34.45, 32.15, 80, 18)
    s.afloat("fra_ffg_fremm", "FS Provence (D 652)", "BLUE", 34.05, 31.95, 80, 18, radar_on=False)
    s.afloat("fra_ssn_suffren", "FS Suffren (S 635)", "BLUE", 34.5, 32.6, 90, 10, depth_m=160, radar_on=False)
    s.site("shore_air_station", "RAF Akrotiri", "BLUE", 34.590, 32.988,
           air_wing=[{"platform": "raf_fighter_typhoon", "count": 4, "squadron": "903 EAW", "callsign": "Typhoon", "first_modex": 21},
                     {"platform": "usn_mpa_p8a", "count": 1, "squadron": "120 Sqn det", "callsign": "Poseidon", "first_modex": 1}])
    s.afloat("rfn_ffg_admiral_grigorovich", "Admiral Grigorovich (494)", "RED", 34.7, 34.9, 240, 16,
             patrol=[s.xy(34.2, 34.2), s.xy(34.9, 35.2)])
    s.afloat("rfn_fsg_buyan_m", "Vyshny Volochyok (609)", "RED", 34.85, 35.15, 240, 14, patrol=[s.xy(34.4, 34.5), s.xy(35.0, 35.4)])
    s.afloat("rfn_ssk_kilo", "Krasnodar (B-265)", "RED", 34.3, 34.1, 250, 5, depth_m=110, radar_on=False,
             patrol=[s.xy(33.9, 33.7), s.xy(34.5, 34.4)])
    s.site("shore_air_station", "Khmeimim Air Base", "RED", 35.401, 35.949,
           air_wing=[{"platform": "rfn_strike_su34", "count": 4, "squadron": "Aviation group", "callsign": "Fullback", "first_modex": 21,
                      "patrol_nm": [s.xy(34.6, 34.6), s.xy(34.0, 33.4)]},
                     {"platform": "rfn_fighter_su35s", "count": 2, "squadron": "Aviation group", "callsign": "Flanker", "first_modex": 41,
                      "patrol_nm": [s.xy(34.7, 34.4), s.xy(34.3, 33.6)]},
                     {"platform": "rfn_mpa_il38n", "count": 1, "squadron": "Aviation group", "callsign": "May", "first_modex": 51,
                      "patrol_nm": [s.xy(34.4, 34.0), s.xy(33.9, 32.8), s.xy(34.8, 33.4)]}])
    # The battery starts silent and listens on its ESM until its side's picture gives it a target;
    # Akrotiri's ELINT report (operation_design's bastion_located) waits for its radar to come on.
    s.site("rfn_battery_bastion", "Tartus coastal battery", "RED", 34.87, 35.93, radar_on=False)
    s.site("rfn_sam_s400_site", "Khmeimim SAM site", "RED", 35.38, 35.98)
    s.afloat("civ_merchant_bulk", "MV Piraeus Voyager", "NEUTRAL", 34.0, 32.6, 100, 13, patrol=[s.xy(34.4, 35.4), s.xy(33.6, 30.6)])
    s.afloat("civ_merchant_bulk", "MV Port Said Trader", "NEUTRAL", 33.6, 33.4, 320, 12, patrol=[s.xy(34.7, 34.7), s.xy(32.2, 31.8)])
    s.afloat("civ_tanker_vlcc", "MT Levant Crown", "NEUTRAL", 34.5, 33.0, 265, 12, patrol=[s.xy(34.9, 34.9), s.xy(34.1, 31.3)])
    s.objectives("Bring Mistral into the holding box south of Cyprus. Losing Mistral or Charles de Gaulle fails the mission; neutral traffic is protected.",
        [arrival("holding_box", ["FS Mistral (L 9013)"], s.xy(33.85, 33.6), 8, "Mistral reached the holding box")],
        [protected(["FS Mistral (L 9013)", "FS Charles de Gaulle (R 91)", "MV Piraeus Voyager", "MV Port Said Trader", "MT Levant Crown"])])
    s.forces("France/Italy/UK: 1 carrier (air group det), 1 amphibious ship, 1 destroyer, 1 frigate, 1 submarine, Akrotiri det  ·  Russia: 1 frigate, 1 missile corvette, 1 submarine, Khmeimim strike and patrol det, coastal battery and SAM site  ·  Neutral traffic")
    return s


BUILDERS = [taiwan_strait, hormuz, tartus_line, fujairah_approach]


if __name__ == "__main__":
    cat.catalogue()
    ids = []
    for build in BUILDERS:
        s = build()
        s.write()
        ids.append(s.d["id"])
    cat.validate_and_write_manifest(ids)
    print(f"2027 theatres: {len(ids)} missions, {len(cat.PLATFORMS)} platforms, {len(cat.WEAPONS)} weapons, {len(cat.SENSORS)} sensors")
