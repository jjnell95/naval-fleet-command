"""Build the self-contained 1990 catalogue and three fictional Cold War missions.

Run: python3 tools/scenarios/build_cold_war.py (shapely==2.1.2, as other chart builders).
The existing modern catalogue is never rewritten. All period systems use cw90_ IDs.
Public identity sources and limitations: docs/COLD_WAR_1990.md.
"""
from pathlib import Path
import json
import math
import geography as g

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ("PUBLIC: period identity and broad fit, docs/COLD_WAR_1990.md. "
          "GAMEPLAY_ESTIMATE: ranges, signatures, hit probability, damage, timings and tactical magazines. "
          "A 1990 recognition model, not measured operational performance.")
PLATFORMS, WEAPONS, SENSORS = {}, {}, {}


def ident(name):
    return "cw90_" + name


def packed(items):
    return "PackedStringArray(" + ", ".join(json.dumps(v) for v in items) + ")"


def resource(kind, key, data, packed_fields=()):
    cls = {"platforms": "PlatformSpec", "weapons": "WeaponSpec", "sensors": "SensorSpec"}[kind]
    script = {"platforms": "platform_spec", "weapons": "weapon_spec", "sensors": "sensor_spec"}[kind]
    output = ROOT / "data" / kind / ("cold_war" if kind == "platforms" else "")
    output.mkdir(parents=True, exist_ok=True)
    fields = {"id": ident(key), **data, "source_status": data.get("source_status", SOURCE)}
    lines = [f'[gd_resource type="Resource" script_class="{cls}" load_steps=2 format=3]', "",
             f'[ext_resource type="Script" path="res://scripts/data/{script}.gd" id="1"]', "",
             '[resource]', 'script = ExtResource("1")']
    for k, v in fields.items():
        if k == "weapon_mount_arcs":
            text = "{" + ", ".join(json.dumps(wid) + ": [" + ", ".join(
                f"Vector2({center}, {half_width})" for center, half_width in arcs) + "]"
                for wid, arcs in v.items()) + "}"
        else:
            text = packed(v) if k in packed_fields else json.dumps(v, ensure_ascii=False)
        lines.append(f"{k} = {text}")
    (output / (ident(key) + ".tres")).write_text("\n".join(lines) + "\n")
    {"platforms": PLATFORMS, "weapons": WEAPONS, "sensors": SENSORS}[kind][ident(key)] = fields


# `surface` is the reach against a large combatant before the horizon cuts it, and a small craft
# is seen at its signature's fraction of that. No warship's suite is rated under 30: beside its
# air-search set every one carries a surface-search radar that sees a boat further than a lookout.
def radar(key, name, surface, air, rate=.8):
    resource("sensors", key, dict(display_name=name, kind="radar", emits=True,
             range_surface_nm=float(surface), range_air_nm=float(air), antenna_height_m=24.0,
             classify_rate=rate))


def sonar(key, name, passive, active, depth=0, hover=False, cz=False):
    resource("sensors", key, dict(display_name=name, kind="sonar", emits=False,
             range_surface_nm=0.0, range_air_nm=0.0, antenna_height_m=0.0, classify_rate=.85,
             passive_sensitivity_nm=float(passive), active_range_nm=float(active),
             bearing_accuracy_deg=1.8, self_noise_tolerance=.45, array_depth_m=float(depth),
             requires_hover=hover, cz_capable=cz))


# What the data display calls each weapon: eleven letters at most (WeaponSpec.short_name).
SHORT_NAMES = {
    "53_65": "53-65K", "65_76": "65-76", "agm84": "AGM-84", "agm88": "HARM", "aim54a": "Phoenix",
    "aim7m": "AIM-7M", "aim9m": "AIM-9M", "ak100": "AK-100",
    "ak130": "AK-130", "ak176": "AK-176", "ak630": "AK-630", "ak726": "AK-726", "asroc": "ASROC", "at1": "AT-1M",
    "fort": "SA-N-6", "granit": "Granit", "harpoon": "Harpoon", "kh22": "Kh-22", "kh23": "Kh-23", "kh58": "Kh-58",
    "kinzhal": "SA-N-9", "ksr5": "KSR-5",
    "mk42": "Mk 42", "mk45": "Mk 45", "mk46": "Mk 46", "mk48": "Mk 48", "mk75": "Mk 75",
    "moskit": "Moskit", "osa_m": "SA-N-4", "p120": "SS-N-9", "p500": "Bazalt",
    "phalanx": "Phalanx", "r27": "R-27R", "r27er": "R-27ER", "r33": "R-33", "r60": "R-60M", "r73": "R-73",
    "rastrub": "SS-N-14", "sea_sparrow": "Sea Sparrow", "set65": "SET-65",
    "shtil": "SA-N-7", "shtorm": "SA-N-3", "sm1mr": "SM-1MR", "sm2mr": "SM-2MR", "test71": "TEST-71M",
}


# How hard each torpedo's seeker is to pull onto a decoy (WeaponSpec.soft_kill_resistance; 1.0 is
# the scale's par, a current digital seeker). These are 1990 weapons: the analogue Soviet seekers
# sit lowest, the American ones of the early 1980s a little under par. A wake-homer does not
# listen at all, so an acoustic decoy has almost nothing to offer it.
ENABLE_MARGIN_NM = .3
DECOY_RESISTANCE = {"mk46": .9, "mk48": .9, "set65": .8, "test71": .85, "at1": .8, "53_65": 4.0, "65_76": 4.0}
# The heavyweights a boat fires down a tube and steers by wire onto the plot it keeps working
# (WeaponSpec.midcourse_updates). The SET-65 and the wake-homer run on their launch setting.
WIRE_GUIDED = {"mk48", "test71"}
# What a naval gun may be laid on: a ship, a contact ashore, or an aircraft.
GUN_TARGETS = ["surface", "land", "air"]


# How each missile flies, on the 2027 catalogue's scale; every missile has to be entered, so none
# takes a shared default (they once all had a Harpoon's radar size and one turn rate per kind).
#   signature: radar size as a search radar sees the round in flight (WeaponSpec.signature_factor;
#     a Harpoon 0.15, an AMRAAM-sized round 0.10 to 0.15, a short-range infrared missile 0.03, a
#     Vulkan or a Kh-32 0.55 to 0.60). The big Soviet rounds are aircraft-sized and seen far out.
#   turn: degrees a second (subsonic sea-skimmers 15, supersonic anti-ship rounds 8 to 12, area
#     missiles 45 to 60, the heavy long-range Phoenix well under a dogfight missile).
#   hard: how hard the round is to shoot down (WeaponSpec.defensive_difficulty; 1.0 is a Harpoon).
#   ceiling: the highest target an area missile reaches, in metres (intercept_max_altitude_m).
#     The point-defence missiles are left open: a Kh-22 holds its 12,000 m to the end in this
#     model (no terminal dive), and a real ceiling would take Sea Sparrow out of a fight it is in.
#   height: where an area missile flies on the way, for who can see it coming (altitude_m).
FLIGHT = {
    "harpoon": dict(signature=.15, turn=15.0), "agm84": dict(signature=.15, turn=15.0),
    "p120": dict(signature=.20, turn=14.0), "moskit": dict(signature=.25, turn=12.0, hard=1.65),
    "p500": dict(signature=.60, turn=10.0, hard=1.55), "kh22": dict(signature=.55, turn=8.0, hard=1.6),
    "granit": dict(signature=.60, turn=10.0, hard=1.6), "ksr5": dict(signature=.50, turn=8.0, hard=1.5),
    "kh23": dict(signature=.06, turn=18.0), "agm88": dict(signature=.08, turn=20.0, hard=1.3),
    "kh58": dict(signature=.13, turn=18.0, hard=1.25), "r33": dict(signature=.11, turn=38.0),
    "aim54a": dict(signature=.10, turn=40.0), "aim9m": dict(signature=.03, turn=55.0),
    "aim7m": dict(signature=.10, turn=45.0), "r27": dict(signature=.10, turn=45.0),
    "r27er": dict(signature=.11, turn=42.0), "r60": dict(signature=.03, turn=60.0),
    "r73": dict(signature=.03, turn=65.0),
    "sm1mr": dict(signature=.15, turn=55.0, ceiling=20000.0, height=6000.0),
    "sm2mr": dict(signature=.15, turn=60.0, ceiling=24000.0, height=8000.0),
    "shtil": dict(signature=.15, turn=55.0, ceiling=15000.0, height=6000.0),
    "fort": dict(signature=.20, turn=45.0, ceiling=25000.0, height=8000.0),
    "shtorm": dict(signature=.18, turn=45.0, ceiling=25000.0, height=7000.0),
    "sea_sparrow": dict(signature=.12, turn=60.0), "kinzhal": dict(signature=.12, turn=60.0),
    "osa_m": dict(signature=.12, turn=50.0),
}


def weapon(key, name, kind, targets, reach, speed, damage, **kw):
    d = dict(display_name=name, short_name=SHORT_NAMES[key], family=name, type=kind, target_types=targets,
             guidance="fire_control_directed" if kind in ["sam", "ciws"] else "active_radar_homing",
             profile="high" if kind in ["sam", "aam"] else "sea_skimming",
             max_range_nm=float(reach), min_range_nm=1.0, speed_kn=float(speed),
             damage=float(damage), base_pk=.58, salvo_default=2, launch_interval_s=3.0,
             seeker_range_nm=5.0, turn_rate_deg_s=60.0 if kind == "ciws" else 16.0)
    if kind in ["asm", "sam", "aam"]:
        flight = FLIGHT[key]
        d.update(turn_rate_deg_s=flight["turn"], signature_factor=flight["signature"])
        if "hard" in flight:
            d["defensive_difficulty"] = flight["hard"]
        if "height" in flight:
            d["altitude_m"] = flight["height"]
        if "ceiling" in flight:
            d["intercept_max_altitude_m"] = flight["ceiling"]
    if kind == "torpedo":
        d.update(guidance="acoustic_homing", profile="subsurface", min_range_nm=.4,
                 seeker_range_nm=2.0, turn_rate_deg_s=12.0, launch_interval_s=20.0,
                 run_to_enable_nm=.7, acoustic_signature=.65,
                 soft_kill_resistance=DECOY_RESISTANCE[key])
        if key in WIRE_GUIDED:
            d["midcourse_updates"] = True
    if kind == "asw_rocket":
        # A missile that carries a torpedo through the air and drops it at the datum. The flight
        # is the rocket's; from water entry everything is the payload's, so the figures a reader
        # sees here are copied from the payload already written above.
        payload = WEAPONS[ident(kw["delivery_payload_id"])]
        kw["delivery_payload_id"] = payload["id"]
        d.update(guidance="inertial_delivery", profile="high", altitude_m=300.0, turn_rate_deg_s=12.0,
                 launch_interval_s=20.0, **{k: payload[k] for k in [
                     "seeker_range_nm", "base_pk", "run_to_enable_nm", "acoustic_signature", "soft_kill_resistance"]})
    if kind in ["gun", "ciws"]:
        d.update(profile="direct", min_range_nm=.1, seeker_range_nm=0.0,
                 guidance="ballistic" if kind == "gun" else "radar_directed", salvo_default=1,
                 launch_interval_s=1.0)
    d.update(kw)
    if kind == "torpedo" and "min_range_nm" not in kw:
        # A torpedo is blind until it has run out to enable, so the shortest shot the fire-control
        # accepts leaves the seeker a short look before the weapon reaches the plot.
        d["min_range_nm"] = round(d["run_to_enable_nm"] + ENABLE_MARGIN_NM, 1)
    resource("weapons", key, d, ["target_types"])


# Radiated noise of each surface ship at a crawl (PlatformSpec.acoustic_signature), on the scale
# the submarines are on (Los Angeles 0.12, Victor III 0.20). By type: a destroyer built to hunt
# submarines is the quietest warship, steam plants and old Soviet hulls louder, a carrier louder
# again. Noise grows with the fraction of full speed, so a merchantman, which steams near her
# best speed all day, is the loudest thing in the convoy on a modest figure here.
SURFACE_NOISE = {
    "nanuchka": .20, "spruance": .22, "perry": .25, "ticonderoga": .25, "knox": .28, "merchant": .30,
    "krivak": .31, "udaloy": .32, "chilikin": .34, "slava": .40, "sovremenny": .42, "kirov": .45, "kiev": .46,
    "nimitz": .50,
}


def airframe(health, signature, turn, accel, cruise_m, ceiling_m, climb, decoys):
    return dict(health=float(health), signature_factor=signature, turn_rate_deg_s=float(turn),
                accel_kn_s=float(accel), cruise_altitude_m=float(cruise_m), max_altitude_m=float(ceiling_m),
                altitude_rate_m_s=float(climb), decoy_count=decoys)


# What each aircraft is as a target and in the air, on the 2027 catalogue's scale; every aircraft
# has to be entered, so none takes a shared default (they once all had 25 health, a 0.6 signature,
# a 6 degree turn and a 12,000 m ceiling, a Sea King and a Backfire alike).
#   health: a Western fighter 30, a helicopter about 20, a four-engined patrol aircraft 35, a bomber 40.
#   signature: radar size against a ship's 1.0 (a Super Hornet 0.7, a Seahawk 0.25, an Atlantique
#     1.1, a Backfire 1.4). The Tomcat is a big fighter with big square intakes.
#   turn in degrees a second and acceleration in knots a second: a fighter 6 to 7 and 6, an
#     attack aircraft a little under, a turboprop 3 to 4 and 2, a bomber 3.
#   cruise height and ceiling in metres (the published service ceilings listed in
#     DATA_SOURCES.md, to the nearest hundred), climb in metres a
#     second on the game's scale (a Super Hornet 35, a Hawkeye 15, a helicopter 8).
#   decoys: chaff and flare programmes, eight for a tactical jet, fewer for the rest.
AIRFRAMES = {
    "f14a": airframe(30, .85, 6.5, 6, 9000, 16000, 35, 8),
    "su27": airframe(30, .80, 7.5, 7, 9000, 18500, 45, 8),
    "mig29": airframe(30, .65, 8, 7, 9000, 18000, 50, 8),
    "mig31": airframe(32, .95, 5, 7, 11000, 20600, 45, 8),
    "su24m": airframe(32, .85, 5, 5, 6000, 11000, 30, 8),
    "fa18c": airframe(30, .65, 7, 6, 9000, 15200, 40, 8),
    "yak38": airframe(26, .55, 6, 5, 6000, 11000, 35, 4),
    "a6e": airframe(30, .75, 5.5, 4, 6000, 12900, 25, 8),
    "ea6b": airframe(30, .80, 5, 4, 8000, 11500, 22, 8),
    "e2c": airframe(35, .90, 4, 2, 7500, 10600, 15, 6),
    "a50": airframe(38, 1.60, 2.5, 3, 9000, 12000, 12, 8),
    "s3a": airframe(28, .70, 5, 3, 2500, 12500, 18, 6),
    "p3c": airframe(35, 1.10, 3, 2, 3000, 8600, 10, 6),
    "sh60b": airframe(20, .25, 6, 2, 400, 3700, 8, 4),
    "sh3h": airframe(22, .30, 5, 2, 400, 4500, 7, 4),
    "sh2f": airframe(18, .22, 6, 2, 400, 6900, 8, 4),
    "ka27": airframe(20, .25, 6, 2, 400, 5000, 8, 4),
    "tu22m3": airframe(40, 1.40, 3, 5, 10000, 13300, 25, 8),
    "tu16k": airframe(38, 1.30, 3, 4, 10000, 12800, 20, 6),
    "tu95rts": airframe(40, 1.60, 2.5, 2, 9000, 12000, 10, 6),
}


def platform(key, name, short, nation, category, sensors, weapons, **kw):
    d = dict(display_name=name + " (1990)", short_name=short, nation=nation, category=category,
             domain="surface", max_speed_kn=30.0, cruise_speed_kn=16.0, turn_rate_deg_s=2.5,
             accel_kn_s=.22, health=100.0, signature_factor=1.0, mast_height_m=27.0,
             sensor_ids=[ident(v) for v in sensors], weapon_loadout={ident(k): v for k, v in weapons.items()},
             decoy_count=12, fire_control_channels=2, role=category.capitalize(),
             service_note="Period baseline; only systems represented by the game are listed.")
    # Broad relative mount sectors are gameplay estimates. Opposing mounts form a union;
    # true VLS launchers are unrestricted in Combat.firing_arc_check.
    mount_arcs = {
        "perry": {"sm1mr": [(0, 140)], "harpoon": [(0, 140)], "mk75": [(180, 140)]},
        "ticonderoga": {"mk45": [(0, 140), (180, 140)]},
        "slava": {"ak130": [(0, 140)]}, "udaloy": {"ak100": [(0, 140)]},
        "sovremenny": {"ak130": [(0, 140), (180, 140)]},
        # Kirov's and the Krivak II's two single 100 mm mounts both sit aft.
        "kirov": {"ak100": [(180, 140)]}, "krivak": {"ak100": [(180, 140)]},
        "kiev": {"ak726": [(0, 140), (180, 140)]}, "knox": {"mk42": [(0, 140)]},
    }
    if key in mount_arcs:
        d["weapon_mount_arcs"] = {ident(wid): arcs for wid, arcs in mount_arcs[key].items()}
    if "default_air_wing" in kw:
        kw["default_air_wing"] = {ident(k): v for k, v in kw["default_air_wing"].items()}
    # A shared launcher (the Perry's single-arm Mk 13) sits beside the fire-control channels it limits.
    launcher = {}
    if "launcher_groups" in kw:
        launcher["launcher_groups"] = {ident(k): v for k, v in kw.pop("launcher_groups").items()}
    if "launcher_service_s" in kw:
        launcher["launcher_service_s"] = kw.pop("launcher_service_s")
    if launcher:
        items = list(d.items())
        at = [k for k, _ in items].index("fire_control_channels") + 1
        d = dict(items[:at] + list(launcher.items()) + items[at:])
    d.update(kw)
    if d["domain"] == "surface":
        d["acoustic_signature"] = SURFACE_NOISE[key]
    resource("platforms", key, d, ["sensor_ids"])


def catalogue():
    radar("sps49", "AN/SPS-49 air-search radar", 30, 145)
    radar("sps48c", "AN/SPS-48C air-search radar", 30, 165)
    radar("spy1a", "AN/SPY-1A Aegis radar", 35, 180, 1.1)
    radar("aps124", "AN/APS-124 LAMPS III radar", 65, 35)
    radar("aps115", "AN/APS-115 Orion radar", 100, 95)
    radar("aps125", "AN/APS-series Hawkeye radar (period baseline)", 130, 250, 1.1)
    radar("aps116", "AN/APS-116 Viking radar", 85, 70)
    # The A-6E TRAM's search and attack radar. Ranges are GAMEPLAY_ESTIMATE, set between the
    # Viking's and the Hawkeye's: an attack radar that finds a cruiser, not an AEW set.
    radar("apq156", "AN/APQ-156 TRAM attack radar", 80, 40)
    radar("awg9", "AN/AWG-9 Tomcat radar", 50, 130, 1.0)
    # The Su-27's N001. Public descriptions give it a far shorter reach against a fighter than the
    # AWG-9 (DATA_SOURCES.md); the figures are GAMEPLAY_ESTIMATE on the AWG-9's scale.
    radar("n001", "N001 Myech / Slot Back fighter radar", 30, 70)
    # The MiG-29's set is a smaller N001; the MiG-31's electronically scanned Zaslon is the long
    # arm of the Soviet interceptors, a little under the Tomcat's AWG-9 (130). The Su-24M's
    # Orion-A is an attack radar on the scale of the Intruder's. All GAMEPLAY_ESTIMATE.
    radar("n019", "N019 Rubin / Slot Back fighter radar", 25, 45)
    radar("zaslon", "Zaslon / Flash Dance interceptor radar", 40, 110, 1.0)
    radar("orion_a", "Orion-A attack radar", 70, 25)
    # The Hornet's multi-mode set: a shorter reach than the Tomcat's AWG-9, with a sea-search mode.
    radar("apg65", "AN/APG-65 Hornet radar", 45, 60)
    radar("fregat", "Fregat / Top Plate search radar", 32, 130)
    # The big three-dimensional sets of the Soviet capital ships. Reach is GAMEPLAY_ESTIMATE on the
    # scale of the SPS-48C and SPS-49 (165 and 145); Head Net is the older set of the frigates.
    radar("top_pair", "MR-800 Flag / Top Pair air-search radar", 34, 170)
    radar("top_sail", "MR-600 Voskhod / Top Sail air-search radar", 32, 150)
    radar("head_net", "MR-310A Angara-A / Head Net C radar", 30, 80)
    radar("mr320", "MR-320 Topaz / Strut Pair radar", 30, 55)
    radar("pn_a", "PNA Down Beat bomber radar", 160, 80)
    radar("rubin1", "Rubin-1 / Short Horn bomber radar", 120, 50)
    # The Bear-D exists to carry this: a sea-search radar in a belly radome that finds a task group
    # from far outside its missiles and passes the picture to the ships and bombers that shoot.
    radar("big_bulge", "Uspekh / Big Bulge sea-search radar", 190, 40)
    # The Mainstay's radar, set a little under the Hawkeye's against aircraft (250) and over it at sea.
    radar("shmel", "Shmel airborne early warning radar", 150, 220, 1.0)
    radar("osminog", "Osminog helicopter search radar", 55, 25)
    radar("sps40", "AN/SPS-40 air-search radar", 30, 110)
    radar("ln66", "LN-66 LAMPS I radar", 50, 20)
    radar("don2", "Don-2 navigation radar", 18, 0, .3)
    radar("civil_nav", "Civil navigation radar (period abstraction)", 14, 0, .3)
    sonar("sqs56", "AN/SQS-56 hull sonar", 10, 8)
    sonar("sqs53b", "AN/SQS-53B hull sonar", 13, 12, cz=True)
    # Passive sensitivity is the range at which a set hears a source of noise 1.0; what it hears
    # a quiet boat at is a fraction of that (see Detection.passive_sonar_range_nm). A submarine's
    # suite and a towed array are the long ears, about four times a hull set: a Los Angeles
    # holds a Victor III at patrol speed at nine or ten miles, a hull sonar at two.
    sonar("sqr19", "AN/SQR-19 passive towed array", 44, 0, 120, cz=True)
    sonar("bqq5", "AN/BQQ-5 sonar suite", 50, 13, cz=True)
    sonar("mgk355", "MGK-355 Polinom sonar suite", 15, 12, cz=True)
    sonar("mgk335", "MGK-335 Platina hull sonar", 11, 8)
    sonar("mgk400", "MGK-400 Rubikon sonar", 36, 10, cz=True)
    sonar("mgk540", "MGK-540 Skat-3 sonar suite", 42, 12, cz=True)
    sonar("mg342", "MG-342 Orion hull sonar", 13, 11, cz=True)
    sonar("mg332", "MG-332 Titan-2 hull sonar", 9, 7)
    # Sets lowered or towed below the layer: the Krivak's Vega body, the smallest of the family
    # (a towed or variable-depth set hears 26 to 46), and the Knox's passive towed array, a
    # shorter, older line than the Spruance's SQR-19.
    sonar("mg325", "MG-325 Vega variable-depth sonar", 26, 8, 100)
    sonar("sqs26", "AN/SQS-26CX bow sonar", 12, 11, cz=True)
    sonar("sqr18", "AN/SQR-18A passive towed array", 36, 0, 120, cz=True)
    sonar("aqs13", "AN/AQS-13 Sea King dipping sonar", 13, 9, 90, True)
    sonar("vgs3", "VGS-3 Ros-V dipping sonar", 12, 9, 90, True)
    for key, name in [("slq32", "AN/SLQ-32(V) electronic support"),
                      ("alr45", "AN/ALR-45/50 aircraft warning suite"),
                      ("alr67", "AN/ALR-67 aircraft warning suite"),
                      ("alr66", "AN/ALR-66 helicopter electronic support"),
                      ("alq99r", "AN/ALQ-99 surveillance receivers"),
                      ("spo15", "SPO-15 Beryoza aircraft warning receiver"),
                      ("soviet_esm", "Soviet passive ESM (period abstraction)")]:
        resource("sensors", key, dict(display_name=name, kind="esm", emits=False,
                 range_surface_nm=0.0, range_air_nm=0.0, esm_gain=1.65, classify_rate=.65))

    # Avtomat 3 is listed in the Tu-22M3 Ural defensive suite by Air Power Australia:
    # https://www.ausairpower.net/APA-Backfire.html . Its in-game reach, bearing error,
    # classification rate and broad emitter-library matching are GAMEPLAY_ESTIMATE.
    resource("sensors", "avtomat3", dict(display_name="Avtomat 3 airborne radar warning",
             kind="esm", emits=False, range_surface_nm=0.0, range_air_nm=0.0,
             esm_gain=1.25, classify_rate=.4, bearing_accuracy_deg=4.0,
             source_status="PUBLIC: Avtomat 3 warning receiver in Tu-22M3 Ural defensive suite, https://www.ausairpower.net/APA-Backfire.html. GAMEPLAY_ESTIMATE: intercept reach, bearing accuracy, library coverage and classification rate, not measured operational performance."))

    # The Prowler's jamming pods: noise into hostile radars within reach, which costs them part of
    # their range against anything in the jammer's direction (SensorSpec.jam_range_nm). Set under
    # the 2027 Growler's pods (70 nm, 1.6). GAMEPLAY_ESTIMATE.
    resource("sensors", "alq99", dict(display_name="AN/ALQ-99 tactical jamming system", kind="jammer",
             emits=True, range_surface_nm=0.0, range_air_nm=0.0, antenna_height_m=5.0, classify_rate=0.0,
             jam_range_nm=60.0, jam_strength=1.3))

    weapon("harpoon", "RGM-84 Harpoon Block 1C", "asm", ["surface"], 65, 480, 42,
           salvo_default=4, base_pk=.78, altitude_m=10.0)
    # Air-launched Harpoon for the A-6E. Published air-launch figures are longer than the ship
    # round's (no booster to carry); the game keeps the ship round's 65 nm, speed and warhead as
    # a conservative GAMEPLAY_ESTIMATE, which still outranges Slava's SA-N-6.
    weapon("agm84", "AGM-84 Harpoon Block 1C (air launch)", "asm", ["surface"], 65, 480, 42,
           salvo_default=2, base_pk=.78, altitude_m=10.0)
    weapon("sm1mr", "RIM-66E SM-1MR", "sam", ["missile", "air"], 23, 1800, 38, base_pk=.48)
    weapon("sm2mr", "RIM-66 SM-2MR Block II", "sam", ["missile", "air"], 45, 2000, 40,
           vls_pack=1, base_pk=.54)
    weapon("sea_sparrow", "RIM-7M NATO Sea Sparrow", "sam", ["missile", "air"], 10, 1900, 32,
           base_pk=.49, min_range_nm=.8)
    weapon("mk46", "Mk 46 Mod 5 lightweight torpedo", "torpedo", ["subsurface"], 6, 45, 65,
           seeker_range_nm=1.7, run_to_enable_nm=.3)
    weapon("mk48", "Mk 48 Mod 4 heavyweight torpedo", "torpedo", ["surface", "subsurface"], 22, 50, 92,
           base_pk=.74)
    weapon("aim54a", "AIM-54A Phoenix", "aam", ["air"], 65, 2300, 50,
           guidance="inertial_active", base_pk=.52, min_range_nm=3.0, altitude_m=10000.0, midcourse_updates=True)
    weapon("aim9m", "AIM-9M Sidewinder", "aam", ["air"], 8, 1600, 34,
           guidance="infrared_homing", base_pk=.65, min_range_nm=.5, altitude_m=6000.0)
    # The Soviet short-range missile, a little longer-legged and more agile than the Sidewinder of
    # its day and with a smaller warhead (published figures in DATA_SOURCES.md; the values here are
    # GAMEPLAY_ESTIMATE beside the AIM-9M's).
    weapon("r73", "R-73 / AA-11 Archer", "aam", ["air"], 10, 1650, 32,
           guidance="infrared_homing", base_pk=.66, min_range_nm=.3, altitude_m=6000.0)
    # The medium-range missiles of both sides home on the launching fighter's own radar return
    # (semi-active): the fighter must keep its radar on and the target above its horizon until the
    # round arrives, and the round is lost with the fighter. Published reaches (38 nm for the
    # Sparrow, 39 and 63 for the two Alamos) are compressed as the Phoenix's is, to about two
    # thirds; the warheads are 40 kg against the Phoenix's 60.
    weapon("aim7m", "AIM-7M Sparrow", "aam", ["air"], 26, 2000, 42,
           guidance="semi_active_radar_homing", base_pk=.50, min_range_nm=1.0, altitude_m=8000.0)
    weapon("r27", "R-27R / AA-10 Alamo-A", "aam", ["air"], 25, 2050, 41,
           guidance="semi_active_radar_homing", base_pk=.48, min_range_nm=1.0, altitude_m=8000.0)
    weapon("r27er", "R-27ER / AA-10 Alamo-C", "aam", ["air"], 40, 2200, 41,
           guidance="semi_active_radar_homing", base_pk=.48, min_range_nm=1.5, altitude_m=9000.0)
    # The small dogfight missile of the Yak-38: half the Sidewinder's reach and a 3.5 kg warhead.
    # The MiG-31's long-range missile, the Soviet counterpart of the Phoenix: published at 120 km
    # against the Phoenix's 100 nm, so its reach is about two thirds of the AIM-54A's here. It
    # homes on the Foxhound's own radar to the end.
    weapon("r33", "R-33 / AA-9 Amos", "aam", ["air"], 42, 2200, 46,
           guidance="semi_active_radar_homing", base_pk=.48, min_range_nm=2.5, altitude_m=10000.0)
    weapon("r60", "R-60M / AA-8 Aphid", "aam", ["air"], 4, 1500, 22,
           guidance="infrared_homing", base_pk=.55, min_range_nm=.2, altitude_m=5000.0)
    # The anti-radiation missile of the period: a passive seeker that rides a radar's own
    # transmission in and wrecks the antennas (WeaponSpec.is_anti_radiation). Values follow the
    # 2027 catalogue's HARM, a little shorter for the AGM-88B.
    weapon("agm88", "AGM-88B HARM anti-radiation missile", "asm", ["surface", "land"], 70, 1250, 14,
           guidance="passive_radar_homing", profile="high", base_pk=.75, min_range_nm=5.0,
           seeker_range_nm=30.0, seeker_half_angle_deg=45.0, altitude_m=9000.0)
    # The Soviet anti-radiation missile: bigger and faster than HARM, with less reach in its
    # 1990 form (published at 120 km; the 250 km Kh-58U came a year later).
    weapon("kh58", "Kh-58 / AS-11 Kilter anti-radiation missile", "asm", ["surface", "land"], 55, 1500, 20,
           guidance="passive_radar_homing", profile="high", base_pk=.70, min_range_nm=5.0,
           seeker_range_nm=25.0, seeker_half_angle_deg=45.0, altitude_m=9000.0)
    # Shells are on the missiles' damage scale: a 5-inch round is a sixteenth of a Harpoon, so a gun
    # action is decided by weight of fire over minutes, not by the first few hits. Every one of
    # these mounts is dual-purpose: it may be laid on a contact ashore or on an aircraft, where
    # the fall of accuracy with range and target speed leaves a jet all but safe from it.
    weapon("mk45", "Mk 45 5-inch/54 gun", "gun", GUN_TARGETS, 11, 1500, 2.5, base_pk=.65)
    weapon("mk75", "Mk 75 76 mm gun", "gun", GUN_TARGETS, 8, 1600, 1, base_pk=.65)
    weapon("mk42", "Mk 42 5-inch/54 gun", "gun", GUN_TARGETS, 11, 1500, 2.5, base_pk=.62)
    # The box-launched rocket of the older escorts: a Mk 46 thrown five or six miles, a quarter of
    # the Rastrub's reach. The flight is the rocket's; everything after water entry is the Mk 46's.
    weapon("asroc", "RUR-5 ASROC", "asw_rocket", ["subsurface"], 6, 600, 65,
           min_range_nm=.5, delivery_payload_id="mk46")
    weapon("phalanx", "Phalanx Block 0/1 CIWS", "ciws", ["missile", "air"], 1.2, 2200, 15,
           base_pk=.40)
    weapon("moskit", "P-270 Moskit / SS-N-22 Sunburn", "asm", ["surface"], 60, 1350, 62,
           base_pk=.72, salvo_default=4, altitude_m=15.0)
    weapon("p500", "P-500 Bazalt / SS-N-12 Sandbox", "asm", ["surface"], 220, 1350, 80,
           base_pk=.65, profile="high", altitude_m=4000.0, salvo_default=4)
    # The heavy missile of the Kirovs and the Oscars: published at 300 nm and Mach 2.5 at height
    # with a 750 kg warhead. Its reach is compressed as the Bazalt's is (220 nm in the game for a
    # published 300), so it sits a little beyond it; the flight height is the Bazalt's convention.
    weapon("granit", "P-700 Granit / SS-N-19 Shipwreck", "asm", ["surface"], 250, 1450, 85,
           base_pk=.68, profile="high", altitude_m=5000.0, salvo_default=4)
    weapon("shtil", "M-22 Uragan / SA-N-7 Gadfly", "sam", ["missile", "air"], 19, 1900, 38,
           base_pk=.49)
    # Kiev's area missile, radio-command guided and a generation older than the S-300F. Its
    # published envelope starts at 100 m, so a sea-skimmer is left to the Osa-M and AK-630 layers.
    weapon("shtorm", "M-11 Shtorm / SA-N-3 Goblet", "sam", ["missile", "air"], 26, 1700, 40,
           base_pk=.44, min_range_nm=1.6, intercept_min_altitude_m=100.0)
    # The S-300F's 5V55RM engages nothing below 25 m (published envelope; see DATA_SOURCES.md), so
    # a sea-skimming Harpoon is left to Slava's Osa-M and AK-630 layers.
    weapon("fort", "S-300F Fort / SA-N-6 Grumble", "sam", ["missile", "air"], 45, 2300, 42,
           base_pk=.52, intercept_min_altitude_m=25.0)
    weapon("kinzhal", "3K95 Kinzhal / SA-N-9 Gauntlet", "sam", ["missile", "air"], 7, 1700, 30,
           base_pk=.51, min_range_nm=.6)
    weapon("osa_m", "Osa-M / SA-N-4 Gecko", "sam", ["missile", "air"], 5, 1600, 26,
           base_pk=.43, min_range_nm=.7)
    weapon("ak130", "AK-130 twin 130 mm gun", "gun", GUN_TARGETS, 12, 1500, 3, base_pk=.66)
    weapon("ak100", "AK-100 100 mm gun", "gun", GUN_TARGETS, 10, 1500, 1.5, base_pk=.64)
    weapon("ak176", "AK-176 76 mm gun", "gun", GUN_TARGETS, 8, 1500, 1, base_pk=.64)
    weapon("ak726", "AK-726 twin 76 mm gun", "gun", GUN_TARGETS, 8, 1500, 1, base_pk=.62)
    weapon("ak630", "AK-630 CIWS", "ciws", ["missile", "air"], 1.1, 2100, 14, base_pk=.37)
    weapon("set65", "SET-65 anti-submarine torpedo", "torpedo", ["subsurface"], 8, 40, 68, wire_guidance=0)
    weapon("test71", "TEST-71M torpedo", "torpedo", ["subsurface"], 10, 40, 72)
    weapon("53_65", "53-65K wake-homing torpedo", "torpedo", ["surface"], 10, 45, 90,
           guidance="wake_homing_abstracted", base_pk=.64)
    # The 650 mm torpedo of the big Soviet boats: published at 50 km and 50 kn with a 450 kg
    # warhead, the heaviest in the catalogue, and a wake-homer like the 53-65K.
    weapon("65_76", "65-76 Kit 650 mm wake-homing torpedo", "torpedo", ["surface"], 27, 50, 115,
           guidance="wake_homing_abstracted", base_pk=.64)
    weapon("kh22", "Kh-22 / AS-4 Kitchen", "asm", ["surface"], 180, 1900, 90,
           profile="high", altitude_m=12000.0, base_pk=.59, salvo_default=1)
    # The Badger's missile, a smaller Kh-22: published at 400 km against the Kh-22's 600, so its
    # reach is compressed by the same factor, with a warhead just under the Kitchen's ton.
    weapon("ksr5", "KSR-5 / AS-6 Kingfish", "asm", ["surface"], 120, 1750, 85,
           profile="high", altitude_m=11000.0, base_pk=.57, salvo_default=2)
    # The Forger's short-range missile, steered by the pilot over a radio link: nothing for chaff
    # to work on, little reach and a hundred-kilogram warhead (beside the Maverick's 22 damage).
    weapon("kh23", "Kh-23M / AS-7 Kerry", "asm", ["surface"], 5, 1300, 20,
           guidance="radio_command", profile="direct", base_pk=.50, min_range_nm=1.0,
           seeker_range_nm=2.0, altitude_m=100.0, salvo_default=1)
    weapon("p120", "P-120 Malakhit / SS-N-9 Siren", "asm", ["surface"], 60, 560, 65,
           base_pk=.69, altitude_m=40.0, salvo_default=3)
    weapon("at1", "AT-1M helicopter ASW torpedo", "torpedo", ["subsurface"], 4, 35, 60,
           run_to_enable_nm=.3)
    # A winged missile flown out at just under the speed of sound to drop a lightweight homing
    # torpedo over the contact; the air-dropped AT-1M stands for its torpedo. Twenty-five miles in
    # two and a half minutes, then a short-legged torpedo that has to be put close.
    weapon("rastrub", "Rastrub-B / SS-N-14 ASW missile", "asw_rocket", ["subsurface"], 25, 620, 60,
           min_range_nm=2.0, delivery_payload_id="at1")

    platform("perry", "Oliver Hazard Perry long-hull frigate", "FFG Perry", "USA", "frigate",
             ["sps49", "sqs56", "slq32"], {"sm1mr":32, "harpoon":8, "mk46":12, "mk75":260, "phalanx":60},
             length_m=138.1, displacement_t=4100.0, health=90.0, max_speed_kn=29.0,
             fire_control_channels=1, launcher_groups={"sm1mr": "Mk13", "harpoon": "Mk13"}, launcher_service_s={"Mk13": 8.0},
             aircraft_capacity=2, default_air_wing={"sh60b":1},
             torpedo_decoy="AN/SLQ-25 Nixie", towed_torpedo_decoy=True, torpedo_decoy_effectiveness=0.3, role="Convoy escort / local air defence / ASW", service_note="Long-hull LAMPS III fit: Mk 13 magazine holds 32 SM-1MR plus 8 Harpoon (40 total), Mk 32 torpedoes, one represented SH-60B. No VLS, ASROC or ESSM.")
    platform("spruance", "Spruance-class destroyer, DD-963 fit", "DD Spruance", "USA", "destroyer",
             ["sps49", "sqs53b", "sqr19", "slq32"], {"harpoon":8, "sea_sparrow":24, "mk46":12, "mk45":400, "phalanx":100},
             length_m=171.6, displacement_t=8000.0, health=110.0, aircraft_capacity=2, vls_cells=61,
             default_air_wing={"sh60b":2}, torpedo_decoy="AN/SLQ-25 Nixie", towed_torpedo_decoy=True, torpedo_decoy_effectiveness=0.3, role="ASW screen / surface strike",
             service_note="USS Spruance after its 1986-87 VLS/SQS-53B/SQR-19/LAMPS III refit. Land-attack Tomahawk magazine is outside these missions and omitted. No box ASROC, VL-ASROC, SM-2 or ESSM is fitted in this playable loadout.")
    platform("ticonderoga", "Ticonderoga-class VLS cruiser, CG-52 fit", "CG Ticonderoga", "USA", "cruiser",
             ["spy1a", "sqs53b", "sqr19", "slq32"], {"sm2mr":80, "harpoon":8, "mk46":12, "mk45":400, "phalanx":100},
             length_m=172.8, displacement_t=9600.0, health=135.0, aircraft_capacity=2, vls_cells=122,
             fire_control_channels=4, default_air_wing={"sh60b":2}, torpedo_decoy="AN/SLQ-25 Nixie", towed_torpedo_decoy=True, torpedo_decoy_effectiveness=0.3, role="Aegis area air defence",
             service_note="Bunker Hill CG-52 period VLS fit with SPY-1A and SM-2MR; land-attack stores omitted. No ballistic-missile defence, SM-3, SM-6, ESSM or VL-ASROC.")
    platform("nimitz", "Nimitz-class aircraft carrier", "CVN Nimitz", "USA", "carrier",
             ["sps48c", "slq32"], {"sea_sparrow":24, "phalanx":120},
             length_m=332.8, displacement_t=96500.0, health=400.0, signature_factor=3.0,
             max_speed_kn=30.0, turn_rate_deg_s=1.0, accel_kn_s=.1, mast_height_m=50.0,
             aircraft_capacity=70, aviation_facility="catobar", launch_spots=4, recovery_spots=1,
             default_air_wing={"f14a":4,"e2c":1,"s3a":2,"sh3h":2,"fa18c":4,"a6e":2,"ea6b":1},
             torpedo_decoy="AN/SLQ-25 Nixie", towed_torpedo_decoy=True, torpedo_decoy_effectiveness=0.3, role="Fleet air defence / aviation command",
             service_note="1990 recognition fit: F-14A+, F/A-18C, A-6E, EA-6B, E-2C, S-3A and SH-3H, Sea Sparrow and Phalanx. A custom fleet gets a sixteen-aircraft default detachment; Carrier Watch fields 28, with a four-aircraft A-6E Harpoon element and no Hornets or Prowlers. Neither is the complete historical air wing: the tankers are omitted.")
    platform("los_angeles", "Los Angeles-class attack submarine", "SSN Los Angeles", "USA", "nuclear attack submarine",
             ["bqq5"], {"mk48":20}, domain="subsurface", length_m=110.3, displacement_t=6900.0,
             max_speed_kn=30.0, cruise_speed_kn=7.0, health=70.0, signature_factor=.25,
             acoustic_signature=.12, max_depth_m=300.0, patrol_depth_m=150.0, depth_rate_m_s=2.0,
             has_datalink=False, fire_control_channels=0, decoy_count=0, torpedo_decoy="Acoustic countermeasures", torpedo_decoy_count=12, torpedo_decoy_effectiveness=0.35, role="Barrier patrol / passive ASW",
             service_note="Early Los Angeles-class boat with BQQ-5 and Mk 48 Mod 4. No Virginia-class sensors, VLS or post-1990 torpedo upgrade is inferred.")
    platform("sovremenny", "Sovremennyy-class missile destroyer", "DDG Sovremennyy", "USSR", "destroyer",
             ["fregat","mgk335","soviet_esm"], {"moskit":8,"shtil":48,"ak130":400,"ak630":100,"set65":8},
             length_m=156.5, displacement_t=7900.0, health=112.0, aircraft_capacity=1,
             default_air_wing={"ka27":1}, fire_control_channels=3,
             role="Surface strike / fleet air defence", service_note="Project 956 period baseline: 8 Moskit, two single-arm Uragan launchers, AK-130 and AK-630. No vertical-launch Shtil-1, Kalibr or modern Russian refit.")
    platform("udaloy", "Udaloy I-class ASW destroyer", "DD Udaloy I", "USSR", "destroyer",
             ["fregat","mgk355","soviet_esm"], {"rastrub":8,"kinzhal":64,"ak100":400,"ak630":100,"set65":8},
             length_m=163.5, displacement_t=7600.0, health=108.0, aircraft_capacity=2,
             default_air_wing={"ka27":2}, role="ASW prosecution / local air defence",
             service_note="Late-1980s Udaloy I baseline, represented by Admiral Tributs: Polinom, Rastrub-B, naval Kinzhal and two Ka-27. Rastrub's separate surface mode is omitted.")
    platform("slava", "Slava-class missile cruiser", "CG Slava", "USSR", "cruiser",
             ["fregat","mgk335","soviet_esm"], {"p500":16,"fort":64,"osa_m":40,"ak130":400,"ak630":120,"set65":10},
             length_m=186.4, displacement_t=11200.0, health=145.0, aircraft_capacity=1,
             default_air_wing={"ka27":1}, fire_control_channels=4,
             role="Long-range surface strike / area air defence",
             service_note="Project 1164 period P-500 Bazalt fit. Slava retains its Soviet name; P-1000 Vulkan and the later name Moskva are not used. Targeting support is simplified.")
    platform("victor3", "Victor III-class attack submarine", "SSN Victor III", "USSR", "nuclear attack submarine",
             ["mgk400"], {"test71":12,"53_65":8}, domain="subsurface", length_m=107.1, displacement_t=7000.0,
             max_speed_kn=30.0, cruise_speed_kn=7.0, health=70.0, signature_factor=.25,
             acoustic_signature=.20, max_depth_m=300.0, patrol_depth_m=130.0, depth_rate_m_s=2.0,
             has_datalink=False, fire_control_channels=0, decoy_count=0, torpedo_decoy="Acoustic countermeasures", torpedo_decoy_count=12, torpedo_decoy_effectiveness=0.35, role="Atlantic breakout / submerged attack",
             service_note="Project 671RTM period recognition fit with 533 mm torpedoes. Other carried weapons and wire/wake guidance details are omitted or abstracted.")
    platform("nanuchka", "Nanuchka III missile corvette", "FSG Nanuchka III", "USSR", "corvette",
             ["mr320","soviet_esm"], {"p120":6,"osa_m":20,"ak176":200,"ak630":50},
             length_m=59.3, displacement_t=730.0, health=55.0, signature_factor=.55,
             max_speed_kn=32.0, mast_height_m=18.0, turn_rate_deg_s=4.0, fire_control_channels=1,
             role="Littoral missile ambush",
             service_note="Project 1234.1: six P-120 missiles, Osa-M, AK-176 and AK-630. The corvette's large anti-ship salvo is offset by a small defensive magazine.")
    # The Soviet capital ships and the hulls that sail with them. Dimensions, speeds, fits and
    # air groups are the published ones (DATA_SOURCES.md); health and radar size are placed
    # between Slava's (145, 1.0) and Nimitz's (400, 3.0) by displacement.
    platform("kirov", "Kirov-class nuclear battlecruiser", "CGN Kirov", "USSR", "battlecruiser",
             ["top_pair", "fregat", "mgk355", "soviet_esm"],
             {"granit":20, "fort":96, "osa_m":40, "rastrub":14, "ak100":400, "ak630":160, "set65":10},
             length_m=252.0, displacement_t=28000.0, health=230.0, signature_factor=1.6,
             max_speed_kn=32.0, turn_rate_deg_s=1.8, accel_kn_s=.16, mast_height_m=48.0,
             aircraft_capacity=3, default_air_wing={"ka27":3}, fire_control_channels=6, decoy_count=16,
             role="Flagship surface strike / area air defence",
             recognition_note="The largest surface warship that is not a carrier: a long, clear foredeck of flush missile hatches ahead of one massive pyramid of superstructure. A single broad funnel stands behind the tall mast, and the two small gun mounts and the helicopter deck are right aft.",
             service_note="Project 1144, lead-ship fit: 20 Granit under the foredeck, 96 S-300F in rotary launchers, Osa-M, the twin Metel launcher (represented by Rastrub-B), two single 100 mm guns and eight AK-630. The later ships' twin 130 mm mount, Kinzhal and Kortik are not fitted; the anti-submarine rocket launchers and the reactor plant are not modelled.")
    platform("kiev", "Kiev-class aviation cruiser", "CVHG Kiev", "USSR", "VTOL carrier",
             ["top_sail", "fregat", "mg342", "soviet_esm"],
             {"p500":8, "shtorm":72, "osa_m":36, "ak726":300, "ak630":160, "set65":10},
             length_m=273.0, displacement_t=43500.0, health=260.0, signature_factor=2.2,
             max_speed_kn=32.0, turn_rate_deg_s=1.3, accel_kn_s=.12, mast_height_m=45.0,
             aircraft_capacity=30, aviation_facility="stovl", default_air_wing={"yak38":6, "ka27":4},
             fire_control_channels=4, decoy_count=16,
             role="Anti-submarine aviation group / surface strike",
             recognition_note="Half cruiser, half carrier: the bow is a cruiser's, crowded with missile tubes, launchers and guns, and an angled flight deck runs down the port side from amidships to the stern. The big island with its funnel and radars stands to starboard.",
             service_note="Project 1143 as Kiev and Minsk sailed: eight Bazalt tubes on the foredeck (the reloads below are not counted, as they could not be struck up in action), two Shtorm and two Osa-M launchers, two twin 76 mm mounts and eight AK-630. The default group is six Yak-38M and four Ka-27 of some thirty aircraft; the nuclear anti-submarine rockets are not modelled.")
    platform("krivak", "Krivak II-class frigate", "FF Krivak II", "USSR", "frigate",
             ["head_net", "mg332", "mg325", "soviet_esm"],
             {"rastrub":4, "osa_m":40, "ak100":400, "set65":8},
             length_m=123.0, displacement_t=3575.0, health=82.0, max_speed_kn=32.0, mast_height_m=24.0,
             decoy_count=10, role="Anti-submarine escort / barrier patrol",
             recognition_note="A low, long-bowed frigate with a blunt four-tube missile box on the forecastle and nothing but a wide, squat funnel well aft of amidships. Both gun mounts are on the quarterdeck, one above the other, and there is no helicopter deck.",
             service_note="Project 1135M: four Rastrub-B in the bow launcher with no reloads, two Osa-M launchers, two single 100 mm guns aft and eight torpedo tubes, with a hull sonar and a variable-depth body. No helicopter and no close-in guns; the anti-submarine rocket launchers are not modelled. The Krivak I differs in its twin 76 mm mounts.")
    platform("chilikin", "Boris Chilikin-class replenishment oiler", "AOR Chilikin", "USSR", "replenishment ship",
             ["don2"], {}, length_m=162.3, displacement_t=22460.0, health=125.0, signature_factor=1.7,
             max_speed_kn=16.0, cruise_speed_kn=13.0, turn_rate_deg_s=1.5, accel_kn_s=.1, mast_height_m=30.0,
             fire_control_channels=0, decoy_count=0,
             role="Underway replenishment / protected asset",
             recognition_note="A tanker's hull with the bridge forward of amidships and a second house and funnel right aft. Two pairs of replenishment gantries stand over the cargo deck between them.",
             service_note="Project 1559V fleet oiler, six built in the 1970s. Unarmed in this representation: the light guns some units carried were landed. Her value is the fuel a distant-water group cannot do without; replenishment itself is not modelled.")
    platform("oscar2", "Oscar II-class cruise missile submarine", "SSGN Oscar II", "USSR", "nuclear cruise missile submarine",
             ["mgk540"], {"granit":24, "65_76":8, "test71":12, "53_65":8}, domain="subsurface",
             length_m=155.0, displacement_t=19400.0, max_speed_kn=32.0, cruise_speed_kn=7.0, health=95.0,
             signature_factor=.3, acoustic_signature=.22, max_depth_m=420.0, patrol_depth_m=150.0,
             depth_rate_m_s=2.0, has_datalink=False, fire_control_channels=0, decoy_count=0,
             torpedo_decoy="Acoustic countermeasures", torpedo_decoy_count=12, torpedo_decoy_effectiveness=0.35,
             role="Anti-carrier missile attack from under the screen",
             recognition_note="Very broad and flat-backed for a submarine: the missile tubes lie outside the pressure hull along both sides. The sail is long and low, and the bow planes fold into the hull.",
             service_note="Project 949A: 24 Granit in inclined tubes either side of the sail, with 533 mm and 650 mm torpedoes. She has no link under water in this model, so the targeting for a long shot has to come from her own sonar or from a plot she was handed before she dived. The anti-submarine missiles of her torpedo room are omitted.")
    # The battery figures are those of the catalogue's later Project 877 boats (SubmarinePower).
    platform("kilo", "Kilo-class diesel-electric submarine (Project 877)", "SSK Kilo", "USSR", "diesel-electric attack submarine",
             ["mgk400"], {"test71":10, "53_65":8}, domain="subsurface",
             length_m=72.6, displacement_t=3076.0, max_speed_kn=17.0, cruise_speed_kn=6.0, health=45.0,
             signature_factor=.25, mast_height_m=8.0, acoustic_signature=.06, max_depth_m=240.0,
             patrol_depth_m=90.0, depth_rate_m_s=1.6, battery_hotel_h=180.0, battery_sprint_h=.9,
             battery_charge_h=3.2, has_datalink=False, fire_control_channels=0, decoy_count=0,
             torpedo_decoy="Acoustic countermeasures", torpedo_decoy_count=6, torpedo_decoy_effectiveness=0.3,
             role="Barrier patrol / coastal ambush",
             recognition_note="A short, fat teardrop hull with a long, square-topped sail set well forward. The bow planes are on the hull below the sail, not on it.",
             service_note="Project 877 as built for the Soviet fleets in the 1980s: six tubes and eighteen torpedoes, no missiles. Very quiet on her battery and slow to move far; she must snorkel to recharge.")
    platform("knox", "Knox-class frigate", "FF Knox", "USA", "frigate",
             ["sps40", "sqs26", "sqr18", "slq32"], {"asroc":12, "harpoon":4, "mk46":12, "mk42":300, "phalanx":60},
             length_m=133.5, displacement_t=4130.0, health=88.0, max_speed_kn=27.0, mast_height_m=26.0,
             fire_control_channels=1, launcher_groups={"asroc": "Mk16", "harpoon": "Mk16"}, launcher_service_s={"Mk16": 6.0},
             aircraft_capacity=1, default_air_wing={"sh2f":1},
             torpedo_decoy="AN/SLQ-25 Nixie", towed_torpedo_decoy=True, torpedo_decoy_effectiveness=0.3,
             role="Ocean anti-submarine escort",
             recognition_note="One tall cylindrical mast-and-stack amidships carries the funnel and the radars together. A single gun and a box launcher stand ahead of the bridge, and the small hangar and flight deck are aft.",
             service_note="Late-1980s fit: the eight-cell box launcher fires ASROC and, from two cells, Harpoon (sixteen rounds in all), with a 5-inch gun, Mk 32 tubes, Phalanx in place of the earlier Sea Sparrow, a towed array and one SH-2F. No area air defence: she depends on her consorts.")
    platform("merchant", "North Atlantic merchantman", "Merchant", "Civil", "merchant",
             ["civil_nav"], {}, length_m=160.0, displacement_t=17000.0, max_speed_kn=17.0,
             cruise_speed_kn=14.0, health=95.0, fire_control_channels=0, decoy_count=0,
             has_datalink=False, role="Protected cargo vessel", service_note="Generic period cargo ship with a fictional name. It represents convoy traffic; no particular civilian hull is claimed.")
    # The footprint (modelling value, see DATA_SOURCES.md) draws the air station's model with a
    # 2,400 m runway, a common main runway at a military jet base; it is not Keflavik's survey.
    platform("airfield", "Shore air station", "Air station", "", "shore base", [], {},
             domain="land", max_speed_kn=0.0, cruise_speed_kn=0.0, health=400.0, length_m=2700.0,
             aircraft_capacity=16, aviation_facility="airfield", fire_control_channels=0,
             decoy_count=0, role="Land-based aviation", service_note="Fixed recovery and launch point at a real airfield. No installation layout or actual 1990 deployment is asserted.")

    def aircraft(key, name, short, nation, category, sensors, weapons, speed, **kw):
        values = dict(domain="air", max_speed_kn=float(speed), cruise_speed_kn=float(speed*.65),
                      **AIRFRAMES[key], endurance_s=14400.0, launch_time_s=90.0, recovery_time_s=120.0,
                      fire_control_channels=0, acoustic_signature=0.0)
        values.update(kw)
        platform(key,name,short,nation,category,sensors,weapons,**values)
    aircraft("f14a","F-14A+ Tomcat","F-14A+","USA","fighter",["awg9","alr45"],
             {"aim54a":4,"aim9m":2},1200,launch_requirement="catobar",length_m=19.1,
             endurance_s=9000.0,can_refuel=True,role="Fleet air defence / long-range interception",
             # GAMEPLAY_ESTIMATE: economical station, normal transit, short intercept speeds.
             cruise_speed_kn=480.0,patrol_speed_kn=390.0,transit_speed_kn=480.0,dash_speed_kn=700.0,
             recognition_note="From above, broad triangular wing roots meet the swept wings. From behind, the twin exhausts sit far apart beneath the two tail fins.",
             service_note="F-14A+ was renamed F-14B after 1990. AWG-9, four AIM-54A and two AIM-9M. The normal Sparrow stations are deliberately empty because continuous semi-active AAM illumination is not modelled. No AMRAAM or active-homing Sparrow substitute.")
    # The Soviet fighter of the period, land-based with the air-defence and frontal regiments. Eight
    # of its ten stations are filled: four R-73 and four radar-guided R-27, two of them the
    # long-burn R-27ER. The two stations of the infrared R-27T, which the catalogue lacks, are empty.
    aircraft("su27","Su-27 Flanker-B","Su-27","USSR","fighter",["n001","spo15"],
             {"r27er":2,"r27":2,"r73":4},1350,launch_requirement="runway",length_m=21.9,
             endurance_s=9600.0,role="Air defence interception / raid escort",
             cruise_speed_kn=490.0,patrol_speed_kn=400.0,transit_speed_kn=490.0,dash_speed_kn=720.0,
             recognition_note="From above, the wing blends into a long forebody and a short tail boom shows between two widely spaced engines. From the side, twin upright fins stand outboard of the engines, not canted like the Tomcat's neighbours on deck.",
             service_note="Su-27 (Flanker-B) single-seat interceptor with N001 radar, two R-27ER, two R-27R and four R-73. Land-based: no carrier variant, no in-flight refuelling probe. The R-27 homes on the fighter's own radar, so the Flanker must keep illuminating until it hits. The infrared R-27T and the infrared search-and-track set are not modelled.")
    # The light fighter of Frontal Aviation: agile and short-legged, with two radar missiles
    # where the Flanker carries six.
    aircraft("mig29","MiG-29 Fulcrum-A","MiG-29","USSR","fighter",["n019","spo15"],
             {"r27":2,"r73":4},1320,launch_requirement="runway",length_m=17.3,
             endurance_s=5400.0,role="Point air defence / escort",
             cruise_speed_kn=480.0,patrol_speed_kn=400.0,transit_speed_kn=480.0,dash_speed_kn=720.0,
             recognition_note="A smaller Flanker in outline: twin upright fins, two engines set apart under a flat body and a wing blended into the forebody. There is no tail boom between the exhausts, and the nose is shorter.",
             service_note="MiG-29 (Fulcrum-A) with N019 radar, two R-27R and four R-73. Land-based and short-ranged: it defends a base or a coast, it does not escort a raid far out to sea. The deck-landing MiG-29K was still a prototype in 1990.")
    # The interceptor of the Air Defence Forces: very fast in a straight line, with a radar and a
    # missile built to stop bombers and cruise missiles far from the coast.
    aircraft("mig31","MiG-31 Foxhound","MiG-31","USSR","fighter",["zaslon","spo15"],
             {"r33":4,"r60":2},1620,launch_requirement="runway",length_m=22.7,
             endurance_s=9000.0,role="Long-range interception",
             cruise_speed_kn=500.0,patrol_speed_kn=420.0,transit_speed_kn=500.0,dash_speed_kn=900.0,
             recognition_note="A big, slab-sided two-seater with huge square intakes on the fuselage sides and a high wing. Two tall fins stand above two very large exhausts.",
             service_note="MiG-31 with the Zaslon radar, four R-33 under the fuselage and two R-60M. It turns poorly and is no dogfighter. The R-33 homes on the Foxhound's own radar; the link between aircraft of a flight and the infrared R-40 are not modelled.")
    # Naval Aviation took its first Su-24 regiments over from the air force in 1989-90. It is the
    # Soviet side's radar-killer here, the counterpart of the Prowler's HARM.
    aircraft("su24m","Su-24M Fencer-D","Su-24M","USSR","strike aircraft",["orion_a","spo15"],
             {"kh58":2},890,launch_requirement="runway",length_m=22.5,
             endurance_s=9000.0,role="Low-level strike / radar suppression",
             cruise_speed_kn=470.0,patrol_speed_kn=400.0,transit_speed_kn=470.0,dash_speed_kn=640.0,
             recognition_note="A boxy twin-engined bomber with its two crew side by side under a wide canopy and wings that swing from the shoulder of the fuselage. One tall fin, two exhausts close together and two small fins under the tail.",
             service_note="Su-24M with two Kh-58 anti-radar missiles. The wings are drawn half swept. Bombs, the television-guided missiles and the terrain-following flight that was the type's purpose are not modelled; nor is in-flight refuelling.")
    # The second deck fighter of the 1990 air wing. Sparrow on the fuselage stations, Sidewinder
    # on the tips and two Harpoon under the wings is one swing load; a real one follows the mission.
    aircraft("fa18c","F/A-18C Hornet","F/A-18C","USA","strike fighter",["apg65","alr67"],
             {"aim7m":2,"aim9m":2,"agm84":2},1030,launch_requirement="catobar",length_m=17.1,
             endurance_s=7800.0,can_refuel=True,role="Fleet air defence / anti-ship strike",
             cruise_speed_kn=480.0,patrol_speed_kn=390.0,transit_speed_kn=480.0,dash_speed_kn=680.0,
             recognition_note="Smaller than the Tomcat, with a fixed wing that carries a missile on each tip. Two fins lean outward from between the wing and the tailplane, well forward of the two close-set exhausts.",
             service_note="F/A-18C with AN/APG-65: two AIM-7M, two AIM-9M and two AGM-84. Short-legged beside the Tomcat and the Intruder. The Sparrow homes on the Hornet's own radar, so the fighter must hold its lock until the missile arrives. No AMRAAM, HARM load, bombs or tanking are represented.")
    # The Kiev class's fixed-wing aircraft. No radar: it flies on what the ship and the group's
    # other sensors put on the plot, and its legs are an hour at most.
    aircraft("yak38","Yak-38M Forger-A","Yak-38M","USSR","STOVL fighter",["spo15"],
             {"r60":2,"kh23":2},570,launch_requirement="stovl",length_m=16.4,
             endurance_s=3600.0,launch_time_s=120.0,recovery_time_s=150.0,
             role="Shipborne light attack / local air defence",
             recognition_note="A small, sharp-nosed jet with stubby mid-set wings that droop towards the tips and a tailplane low on the fin. Two doors behind the cockpit cover the lift engines; it rises and lands vertically.",
             service_note="Yak-38M of the Kiev class: no radar, two R-60M and two Kh-23M on four pylons. Subsonic, short-ranged and lightly armed; a fleet fighter in name only, useful against a patrol aircraft or a ship that has lost its air defence. Gun pods, rockets and bombs are omitted.")
    aircraft("e2c","E-2C Hawkeye","E-2C","USA","airborne early warning",["aps125","alr45"],{},
             320,launch_requirement="catobar",length_m=17.6,
             endurance_s=18000.0,role="Airborne radar picture / early warning",
             recognition_note="A round radar dome sits above the fuselage and four fins span the tail. From the front, each propeller on this model has four blades.",
             service_note="Group 0 era radar baseline; exact squadron radar subtype is not asserted. No APY-9, Cooperative Engagement Capability or aerial refuelling.")
    # The Soviet answer to the Hawkeye flies from a runway, not a deck. Speeds, length and
    # endurance are published figures; the picture it gives is GAMEPLAY_ESTIMATE.
    aircraft("a50","A-50 Mainstay","A-50","USSR","airborne early warning",["shmel","soviet_esm"],{},
             460,cruise_speed_kn=420.0,launch_requirement="runway",length_m=46.6,
             endurance_s=25200.0,launch_time_s=300.0,recovery_time_s=420.0,
             role="Airborne radar picture / fighter direction",
             recognition_note="A four-jet transport with a high wing, a T-tail and a large rotating radar disc carried above the fuselage behind the wing. The glazed nose of the freighter it is built from is plated over.",
             service_note="A-50 with the Shmel radar, in service from the mid-1980s. Land-based and scarce; it gives the Soviet side the long-range air picture its ships cannot. No in-flight refuelling is represented.")
    aircraft("s3a","S-3A Viking","S-3A","USA","ASW aircraft",["aps116","alr45"],{"mk46":4},
             430,launch_requirement="catobar",length_m=16.3,sonobuoy_count=30,
             sonobuoy_sensitivity_nm=17.0,sonobuoy_life_s=2700.0,
             role="Carrier-based sonobuoy search / torpedo delivery",
             recognition_note="Two engine pods hang beneath the high wing. The tailplane sits on top of a single fin, forming a T when viewed from behind.",
             service_note="S-3A ASW fit, not S-3B Harpoon upgrade. Acoustic processing is represented by expendable sonobuoys.")
    aircraft("p3c","P-3C Orion","P-3C","USA","maritime patrol aircraft",["aps115","alr45"],{"mk46":6},
             405,launch_requirement="runway",length_m=35.6,sonobuoy_count=60,
             sonobuoy_sensitivity_nm=18.0,sonobuoy_life_s=3600.0,
             endurance_s=28800.0,role="Long-endurance ASW search",
             service_note="Period Orion acoustic patrol fit. Sonobuoys replace the detailed onboard acoustic workstation; no APY-10, Mk 54 or LRASM.")
    # The Bear that finds the target for everyone else's missiles. Unarmed here: shoot it down
    # and the long-range shooters are back to what their own masts can see.
    aircraft("tu95rts","Tu-95RTs Bear-D","Tu-95RTs","USSR","maritime patrol aircraft",["big_bulge","soviet_esm"],{},
             500,cruise_speed_kn=380.0,launch_requirement="runway",length_m=46.2,
             endurance_s=50400.0,launch_time_s=420.0,recovery_time_s=600.0,
             role="Ocean reconnaissance / missile targeting",
             recognition_note="Four turboprops on swept wings, each with two rows of propeller blades turning opposite ways. A large flat radome hangs under the middle of the fuselage.",
             service_note="Tu-95RTs with the Uspekh sea-search radar: a reconnaissance and targeting aircraft that carries no anti-ship weapon. Its plot reaches the ships and aircraft of its side over the link; the dedicated missile-guidance relay and the tail guns are not modelled.")
    for key,name,short,nation,sensors,weapons in [
        ("sh60b","SH-60B Seahawk","SH-60B","USA",["aps124","alr45"],{"mk46":2}),
        ("sh3h","SH-3H Sea King","SH-3H","USA",["aqs13"],{"mk46":2}),
        ("ka27","Ka-27PL Helix","Ka-27PL","USSR",["osminog","vgs3"],{"at1":2})]:
        aircraft(key,name,short,nation,"ASW helicopter",sensors,weapons,145,
                 can_hover=True,launch_requirement="helicopter",length_m=20.0,endurance_s=10800.0,
                 sonobuoy_count=16 if key=="sh60b" else 8,sonobuoy_sensitivity_nm=15.0,
                 role="Shipboard ASW / localization",
                 service_note=("LAMPS III radar, sonobuoys and Mk 46; SH-60B has no dipping sonar. "
                               "Stop over the datum to drop buoys; the aircraft itself cannot listen through a dipping transducer."
                               if key=="sh60b" else "Period dipping-sonar ASW helicopter. Sensor envelopes, buoy count and deck cycle are game estimates."))
    # The period strike element. A-6E TRAM (AN/AAS-33 turret, AN/APQ-156) was Harpoon-capable from
    # 1981; see docs/COLD_WAR_1990.md. Speed, endurance and the two-round load are GAMEPLAY_ESTIMATE,
    # sized for one stand-off attack at Norwegian Sea radius rather than a maximum load.
    aircraft("a6e","A-6E TRAM Intruder","A-6E","USA","strike aircraft",["apq156","alr45"],{"agm84":2},
             560,launch_requirement="catobar",length_m=16.7,
             endurance_s=10800.0,role="Carrier all-weather attack / anti-ship Harpoon",
             service_note="A-6E TRAM with AN/APQ-156 and two AGM-84 Harpoon. No KA-6D tanking, bombs, HARM or SLAM are represented; the TRAM turret's laser designation is outside the game.")
    # The LAMPS I helicopter of the older frigates: smaller and shorter-legged than the Seahawk,
    # with a surface-search radar, sonobuoys and two torpedoes.
    aircraft("sh2f","SH-2F Seasprite","SH-2F","USA","ASW helicopter",["ln66","alr66"],{"mk46":2},
             143,can_hover=True,launch_requirement="helicopter",length_m=16.0,endurance_s=9000.0,
             sonobuoy_count=15,sonobuoy_sensitivity_nm=14.0,
             role="Shipboard ASW / localization",
             recognition_note="A compact helicopter with a round radome under the nose and an engine pod on each side of the rotor mast. The main wheels are forward under the cabin and the tail rotor is on the left.",
             service_note="LAMPS I: LN-66 radar, sonobuoys and two Mk 46; no dipping sonar. The ship processes what its buoys hear. Sensor envelopes, buoy count and deck cycle are game estimates.")
    # The EA-6B is an Intruder stretched for four seats and a load of jamming pods. It carries
    # HARM on the two stations the pods leave free.
    aircraft("ea6b","EA-6B Prowler","EA-6B","USA","electronic attack",["alq99","alq99r"],{"agm88":2},
             566,launch_requirement="catobar",length_m=18.2,
             endurance_s=10800.0,can_refuel=True,role="Stand-off jamming / radar suppression",
             cruise_speed_kn=420.0,patrol_speed_kn=360.0,transit_speed_kn=420.0,dash_speed_kn=520.0,
             recognition_note="An Intruder with a longer nose and two canopies in a row for a crew of four. A bulged pod sits on top of the fin, and jamming pods with small propellers on their noses hang under the wings.",
             service_note="EA-6B with AN/ALQ-99 pods and two AGM-88B. The pods shorten the reach of hostile radars looking its way; they radiate, and are heard. No air-to-air weapon, and the communications jammer is not modelled.")
    aircraft("tu16k","Tu-16K-26 Badger-G","Tu-16K-26","USSR","maritime strike bomber",["rubin1","soviet_esm"],{"ksr5":2},
             567,cruise_speed_kn=430.0,length_m=34.8,endurance_s=21600.0,
             launch_requirement="runway",role="Regimental anti-ship missile strike",
             recognition_note="A swept-wing bomber of the 1950s with its two engines buried in the wing roots against the fuselage. The main wheels fold into pods that trail behind the wing, and a missile hangs under each wing.",
             service_note="Tu-16K-26 of Soviet Naval Aviation with two KSR-5, still numerous in 1990 beside the Backfire. Subsonic, with no in-flight refuelling represented. The anti-radar KSR-5P, the gun turrets and the jamming escorts are omitted.")
    aircraft("tu22m3","Tu-22M3 Backfire-C","Tu-22M3","USSR","maritime strike bomber",["pn_a","avtomat3"],{"kh22":1},
             1050,cruise_speed_kn=490.0,length_m=42.5,
             launch_requirement="runway",role="Long-range anti-carrier strike",
             service_note="One conventional Kh-22 represents an anti-ship sortie. No Kh-32, Kinzhal or inflight refuelling. Raid strength and search geometry are fictional.")

class Mission:
    def __init__(self, sid, name, lat, lon, extent, order, date, difficulty, duration, role, learning, intent, first_orders, description, theatre="North Atlantic"):
        self.lat, self.lon = lat, lon
        self.d = dict(id=sid, name=name, era="Cold War", year=1990, theatre=theatre, order=order,
            difficulty=difficulty, duration_minutes=duration, role=role, learning=learning,
            commander_intent=intent, first_orders=first_orders,
            historical_note="Alternate history, 1990. Real geography and period platform families; the conflict, deployments and named civilian traffic are fictional. See the period notes in the platform library.",
            description=description, start_time_utc=date, player_faction="BLUE", neutral_factions=["NEUTRAL"],
            seed=1990+abs(order), map=dict(center_nm=[0,0],extent_nm=extent,anchor_lat=lat,anchor_lon=lon,
              projection="local_equirectangular",anchor_note="Nautical miles about the chart anchor; longitude uses the cosine of anchor latitude."),
            environment=dict(sea_state=3,wind_kn=16,visibility_nm=8,layer_depth_m=120,layer_strength=.5,cz_range_nm=0),
            units=[],victory_mode="all",
            force_note="Period identities; fictional 1990 deployment. Tactical magazines and reduced air detachments represent weapons available in this mission, not full real-world readiness.")
    def xy(self, lat, lon):
        return g.pos(lat,lon,self.lat,self.lon)
    def latlon(self, p):
        """The chart position of a point given in nautical miles about the anchor."""
        return (self.lat + p[1] / 60.0, self.lon + p[0] / (60.0 * math.cos(math.radians(self.lat))))
    def unit(self, platform_id, name, faction, lat, lon, heading=0, speed=0, **extra):
        # A hull placed ashore, or a field placed at sea, is an authoring error worth failing on.
        ashore = g.is_land(lat, lon)
        domain = PLATFORMS[ident(platform_id)]["domain"]
        if domain in ("surface", "subsurface") and ashore:
            raise ValueError("%s: %s at %.3f, %.3f is ashore" % (self.d["id"], name, lat, lon))
        if domain == "land" and not ashore:
            raise ValueError("%s: %s at %.3f, %.3f is not on charted land" % (self.d["id"], name, lat, lon))
        self.d["units"].append(dict(platform=ident(platform_id),callsign=name,faction=faction,
            position_nm=self.xy(lat,lon),heading_deg=heading,speed_kn=speed,**extra))
        return self
    def heading_to(self, lat, lon, goal):
        p = self.xy(lat,lon)
        return round(math.degrees(math.atan2(goal[0]-p[0],goal[1]-p[1]))%360,3)
    def objectives(self, text, win, lose, mode="all"):
        self.d["victory_mode"]=mode
        self.d["objectives"]=dict(text=text,victory=win,loss=lose)
        return self
    def write(self):
        from operation_design import enhance
        # Focus on commanded ships. A distant patrol base does not shrink the tactical opening.
        m=self.d["map"]
        land,labels=g.chart(self.lat,self.lon,m["center_nm"],m["extent_nm"])
        self.d["terrain"]=dict(land=land,source="Natural Earth 1:10m land 5.1.1; public domain",generalization_nm=.2)
        m.update(labels=labels,charted_nm=g.charted_box(m["center_nm"],m["extent_nm"]),
                 chart_region=g.region_of(self.lat,self.lon),
                 chart_note="Natural Earth coastline and bathymetry / 1990 scenario / not for navigation")
        g.validate_scenario(self.d, lambda pid: PLATFORMS[pid]["domain"])
        enhance(self.d)
        path=ROOT/"data/scenarios"/(self.d["id"]+".json")
        path.write_text(json.dumps(self.d,indent=2,ensure_ascii=False)+"\n")
        return self.d


def condition(oid, kind, text, **kwargs):
    return dict(id=oid,type=kind,text=text,**kwargs)


def loss(names, text="Protected vessel lost"):
    return condition("protected","unit_lost",text,callsigns=names)


def destroyed(names):
    return condition("neutralize","all_units_lost","Neutralize the named opposing combatants",callsigns=names)


def deadline(seconds):
    return condition("deadline","time_elapsed","Mission deadline passed",seconds=seconds)


def hold(seconds):
    return condition("watch","time_elapsed","Complete the watch with protected units intact",seconds=seconds)


def area(oid,names,center,text,radius=3,count=1):
    return condition(oid,"reach_area",text,callsigns=names,center_nm=center,radius_nm=radius,count=count)


def scenarios():
    # A small opening command: escorts have radar contacts within minutes, and the merchant has
    # an exact initial course to its gate so the player can concentrate on protection.
    s=Mission("cold_war_01_convoy","NORTHERN CONVOY",61.15,1.6,125,-40,"1990-09-14T05:30:00",
      "Introductory",20,"Convoy escort commander","Radar picture, identification, coordinated Harpoon salvos",
      "Get MV North Star through the handover box. The cargo matters more than a pursuit.",
      ["Select Elrod and inspect the track list; keep its air-search radar radiating.",
       "Keep Nicholas between the convoy and the eastern threat axis; identify contacts before a Harpoon salvo.",
       "MV North Star already steers for the handover box at 14 kn. Keep it alive; use time compression between contacts."],
      "14 September 1990, northern North Sea. A Soviet missile corvette has slipped past the outer screen. Two long-hull Perry frigates cover one final reinforcement ship on the leg toward Norway. A neutral merchant crosses the operating area. The corvette has six heavy anti-ship missiles; your Mk 13 launchers share their magazines between Standard and Harpoon.",
      theatre="North Sea")
    gate=s.xy(61.43,1.95)
    cargo="MV North Star"
    s.unit("perry","USS Elrod (FFG 55)","BLUE",61.13,1.50,35,16)
    s.unit("perry","USS Nicholas (FFG 47)","BLUE",61.04,1.52,35,16,air_wing=[])
    s.unit("merchant",cargo,"BLUE",60.99,1.36,s.heading_to(60.99,1.36,gate),14)
    s.unit("nanuchka","Soviet missile corvette (Nanuchka III)","RED",61.49,2.10,220,16,
           patrol_nm=[s.xy(61.10,1.60),s.xy(61.5,2.20)])
    s.unit("merchant","MV Skagen Trader","NEUTRAL",61.35,.82,145,12,
           patrol_nm=[s.xy(60.9,1.3)],radar_on=True)
    s.objectives("Escort North Star to the marked handover box before the 3-hour deadline. Losing either merchant or both escorts fails the mission.",
       [area("handover",[cargo],gate,"North Star reached the handover box",radius=3)],
       [loss([cargo,"MV Skagen Trader"],"Cargo or neutral merchant lost"),
        condition("screen_lost","all_units_lost","Both escorts lost",callsigns=["USS Elrod (FFG 55)","USS Nicholas (FFG 47)"]),deadline(10800)])
    s.d["forces"]="NATO: 2 Perry frigates, 1 cargo ship, 1 SH-60B / USSR: 1 missile corvette / neutral shipping"
    yield s.write()

    # The barrier is laid out at sea scale. A Victor III on its quiet 7 kn transit is heard by
    # Dallas at about ten miles and by Spruance's array at about six, and a Mk 48 reaches 22; so
    # the boat opens more than twenty miles up its lane from both barrier ships, unheard, and its
    # three lanes cross the barrier line 22 miles apart, more than one listener or one torpedo
    # covers. The breakout is a broad exit south of the line, not a point every lane converges on,
    # so a ship parked on it does not hold all three. Six hours is what the longest lane takes at
    # that speed, with half an hour in hand: the watch is long enough for an unfound boat to break
    # out, so holding it is not a formality.
    WATCH_S=21600
    def lane(along, across):
        """A point in the boat's frame: `along` miles down its south-westerly transit from the
        barrier line, `across` miles to the west of the direct lane."""
        a=math.radians(225.0)
        c=math.radians(315.0)
        return [round(along*math.sin(a)+across*math.sin(c),2),round(along*math.cos(a)+across*math.cos(c),2)]
    s=Mission("cold_war_02_barrier","THE ICELAND-FAROE BARRIER",63.12,-11.65,720,-30,"1990-09-16T01:10:00",
      "Intermediate",40,"ASW barrier commander","Passive bearings, sonobuoys, layer depth and firing solutions",
      "Deny the Victor III its southern exit. Hold the barrier for six hours, or neutralize the boat.",
      ["Select Dallas to view its local sonar picture. Keep it slow and passive; build a solution before committing a Mk 48.",
       "Launch a Spruance SH-60B up the transit lanes north-east of the barrier and drop sonobuoys. It has no dipping sonar.",
       "Use Keflavik's P-3C to extend the search. Protect Spruance and prevent the submarine reaching the southern gate."],
      "16 September 1990, Iceland-Faroe Ridge. An unidentified Soviet Victor III is attempting an Atlantic breakout down one of the lanes across the ridge's southern flank. USS Dallas and USS Spruance hold a barrier more than twenty miles wide, with a P-3C detachment at Keflavik. The boat is somewhere up the lanes, beyond either ship's hearing. A seasonal acoustic layer complicates the search; below-layer listening and deliberate localization matter more than speed. This is a submarine search, not a radar duel.",
      theatre="North Atlantic")
    s.d["environment"].update(sea_state=4,wind_kn=23,visibility_nm=6,layer_depth_m=140,layer_strength=.55,cz_range_nm=30)
    exit_gate=lane(18,0)
    EXIT_RADIUS=12
    red="Soviet submarine (Victor III)"
    dallas_line=[lane(-3,13),lane(-3,-3)]
    spruance_line=[lane(3,-1),lane(3,-17)]
    s.unit("los_angeles","USS Dallas (SSN 700)","BLUE",*s.latlon(lane(0,5)),315,6,depth_m=170,radar_on=False,
           patrol_nm=dallas_line)
    s.unit("spruance","USS Spruance (DD 963)","BLUE",*s.latlon(lane(3,-9)),135,8,radar_on=False,
           patrol_nm=spruance_line,
           air_wing=[dict(platform=ident("sh60b"),count=2,callsign="Spruance",first_modex=60,
                          patrol_nm=[lane(-12,14),lane(-12,-14)])])
    s.unit("airfield","Keflavik Air Base","BLUE",63.985,-22.605,
           air_wing=[dict(platform=ident("p3c"),count=1,callsign="Orion",squadron="Scenario patrol detachment",first_modex=21,patrol_nm=[lane(-18,18),lane(-18,-18)])])
    start=lane(-24,2)
    s.unit("victor3",red,"RED",*s.latlon(start),round(math.degrees(math.atan2(exit_gate[0]-start[0],exit_gate[1]-start[1]))%360,3),7,
           depth_m=160,radar_on=False,ai_posture="breakout",patrol_nm=[exit_gate])
    # The lanes and the second boat's approach, in the same frame, for the operation pass.
    s.d["_barrier_lanes"]=dict(western=[lane(0,11),lane(16,8)],eastern=[lane(0,-11),lane(16,-8)],
                              second=[lane(-22,16),lane(0,7),lane(16,4)],exit_radius_nm=EXIT_RADIUS)
    s.objectives("Deny the southern gate for 6 hours or neutralize the Victor III. A breakout or the loss of either barrier ship fails the mission.",
       [hold(WATCH_S),destroyed([red])],[loss(["USS Dallas (SSN 700)","USS Spruance (DD 963)"],"Barrier ship lost"),
       area("breakout",[red],exit_gate,"Victor III crossed the southern barrier",radius=EXIT_RADIUS)],mode="any")
    s.d["map"].update(focus_center_nm=[0,0],focus_extent_nm=110)
    s.d["forces"]="NATO: Dallas, Spruance, 2 SH-60B, 1 Keflavik P-3C / USSR: 1 Victor III"
    yield s.write()

    s=Mission("cold_war_03_carrier","NORWEGIAN SEA: CARRIER WATCH",68.1,4.2,600,-20,"1990-09-18T04:45:00",
      "Advanced",30,"Carrier group commander","Early warning, fighter interception and layered air defence",
      "Keep Eisenhower afloat through the two-hour air watch. Preserve the cruiser as the inner missile screen.",
      ["Launch the E-2C Hawkeye, then a pair of F-14A+ Tomcats from Eisenhower.",
       "Send the Hawkeye and fighters northeast of the group; keep Bunker Hill's radar on.",
       "Reserve SM-2 for leakers and recall aircraft before fuel exhaustion. No task requires chasing the cruiser into its missile envelope."],
      "18 September 1990, Norwegian Sea. A fictional crisis has brought Eisenhower north and a Soviet cruiser into the Norwegian Sea. Two Backfire-C aircraft are inbound from the northeast with conventional Kh-22 missiles. The carrier has a small playable detachment of Tomcats, Hawkeye, Vikings and Sea Kings. Airborne radar buys warning time; the screen must stop any missiles that get through the fighter patrol.",
      theatre="Norwegian Sea")
    s.d["environment"].update(sea_state=4,wind_kn=20,visibility_nm=10,layer_depth_m=170,cz_range_nm=30)
    cv="USS Dwight D. Eisenhower (CVN 69)"
    cg="USS Bunker Hill (CG 52)"
    s.unit("nimitz",cv,"BLUE",67.83,3.55,250,18)
    s.unit("ticonderoga",cg,"BLUE",68.01,3.85,250,18)
    s.unit("spruance","USS Spruance (DD 963)","BLUE",67.82,4.15,250,18)
    s.unit("slava","Slava","RED",69.05,8.1,225,16,patrol_nm=[s.xy(68.5,6.3),s.xy(69.2,8.4)])
    for i,lat in enumerate([71.40,71.48]):
        s.unit("tu22m3","Backfire raid %d"%(i+1),"RED",lat,9.1+i*.2,215,490,
               patrol_nm=[s.xy(68.15,4.4)],ai_posture="breakout")
    s.objectives("Survive the 2-hour carrier watch, or neutralize Slava and both raiders. Eisenhower or Bunker Hill lost means defeat.",
       [hold(7200),destroyed(["Slava","Backfire raid 1","Backfire raid 2"])],
       [loss([cv,cg],"Carrier or air-defence commander lost")],mode="any")
    s.d["map"].update(focus_center_nm=s.xy(68.0,4.0),focus_extent_nm=210)
    s.d["forces"]="NATO: Eisenhower, Bunker Hill, Spruance; F-14A+, E-2C, S-3A, SH-3H and SH-60B / USSR: Slava, 2 Backfire-C"
    yield s.write()



def validate(cases):
    # This inventory is an explicit era boundary. Scenario overrides and embarked aircraft are
    # checked recursively, preventing modern defaults from leaking into a period mission.
    for pid,p in PLATFORMS.items():
        assert all(s in SENSORS for s in p["sensor_ids"]),pid
        assert all(w in WEAPONS for w in p["weapon_loadout"]),pid
        assert all(a in PLATFORMS for a in p.get("default_air_wing",{})),pid
    for s in cases:
        assert s["year"]==1990 and s["start_time_utc"].startswith("1990-")
        names={u["callsign"] for u in s["units"]}
        for unit in s["units"]:
            p=PLATFORMS[unit["platform"]]
            assert all(w in WEAPONS for w in unit.get("loadout",p["weapon_loadout"]))
            for a in unit.get("air_wing",[]):
                assert a["platform"] in PLATFORMS and PLATFORMS[a["platform"]]["domain"]=="air"
        # Units that enter by event are period units too, and objectives may name them.
        arriving=[]
        for e in s.get("events",[]):
            for shape in [e]+e.get("variants",[]):
                arriving.extend(shape.get("reinforcements",[]))
        for unit in arriving:
            assert unit["platform"] in PLATFORMS,unit["callsign"]
        names|={u["callsign"] for u in arriving}
        added=[]
        for e in s.get("events",[]):
            for shape in [e]+e.get("variants",[]):
                update=shape.get("objectives",{})
                added.extend(update.get("add",[])+update.get("add_loss",[]))
        for o in s["objectives"]["victory"]+s["objectives"]["loss"]+added:
            assert all(n in names for n in o.get("callsigns",[]))
    manifest=dict(year=1990,scenario_ids=[s["id"] for s in cases],
        platforms=sorted(PLATFORMS),weapons=sorted(WEAPONS),sensors=sorted(SENSORS),
        note="Explicit period inventory. All performance values remain gameplay estimates.")
    (ROOT/"data/cold_war_1990_manifest.json").write_text(json.dumps(manifest,indent=2)+"\n")


if __name__=="__main__":
    catalogue()
    cases=list(scenarios())
    validate(cases)
    print(f"1990 pack: {len(cases)} missions, {len(PLATFORMS)} platforms, {len(WEAPONS)} weapons, {len(SENSORS)} sensors")
