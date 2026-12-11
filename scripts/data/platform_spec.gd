class_name PlatformSpec
extends Resource
## Data-driven platform specification. Instances live in data/platforms/**/*.tres.
## Public figures (dimensions, speed band) are used as-is; uncertain performance values are
## GAMEPLAY_ESTIMATE tuning parameters and must be marked in `source_status`.

@export var id := ""
@export var display_name := ""
@export var short_name := ""
@export var nation := ""
@export var category := ""  # carrier, cruiser, destroyer, frigate, corvette, ...
@export var domain := "surface"  # surface | subsurface | air
@export var max_speed_kn := 25.0
@export var cruise_speed_kn := 15.0
@export var turn_rate_deg_s := 3.0  # GAMEPLAY_ESTIMATE
@export var accel_kn_s := 0.25  # GAMEPLAY_ESTIMATE
@export var length_m := 0.0
@export var displacement_t := 0.0
@export var source_status := ""
@export var sensor_ids: PackedStringArray = []  # resolved via DataDB.sensor()
@export var signature_factor := 1.0  # radar signature vs baseline large combatant (GAMEPLAY_ESTIMATE)
@export var mast_height_m := 25.0  # radar-horizon geometry (GAMEPLAY_ESTIMATE)
@export var health := 100.0  # abstract damage pool (GAMEPLAY_ESTIMATE)

## Acoustics. `acoustic_signature` is radiated noise at a crawl, relative to a noisy surface
## combatant at 1.0. Everything here is a GAMEPLAY_ESTIMATE: real signature figures are not public
## and are not being claimed.
@export var acoustic_signature := 1.0
@export var max_depth_m := 0.0  # 0 for anything that cannot submerge
@export var patrol_depth_m := 0.0  # depth the AI holds when nothing is happening
@export var depth_rate_m_s := 0.0  # how fast it changes depth

## Diesel-electric propulsion. A conventional boat runs submerged on a battery that an hour at
## full speed empties and days at a crawl do not, and it recharges by running its diesels with a
## snorkel mast up: loud, and a radar target. `battery_hotel_h` is how long the battery lasts with
## the boat stopped, `battery_sprint_h` how long propulsion alone would take to empty it at full
## speed (the load rises with the cube of speed), `battery_charge_h` a full charge on the diesels.
## An air-independent plant carries the boat up to `aip_speed_kn` for `aip_endurance_h` without
## touching the battery. Zero sprint hours means a nuclear boat or no battery modelled. All
## GAMEPLAY_ESTIMATE, in the shape of public endurance figures; see SubmarinePower.
@export var battery_hotel_h := 0.0
@export var battery_sprint_h := 0.0
@export var battery_charge_h := 0.0
@export var aip_endurance_h := 0.0
@export var aip_speed_kn := 0.0

## Aviation. All GAMEPLAY_ESTIMATE. `endurance_s` is time airborne at cruise; burn scales with
## speed, so a dash costs more than the clock suggests.
@export var cruise_altitude_m := 0.0
@export var max_altitude_m := 0.0
@export var altitude_rate_m_s := 0.0
@export var endurance_s := 0.0
@export var can_hover := false
## Economical station, normal transit and short intercept profiles. Zero derives from cruise.
## GAMEPLAY_ESTIMATE: representative mission speeds, not certified flight envelopes.
@export var patrol_speed_kn := 0.0
@export var transit_speed_kn := 0.0
@export var dash_speed_kn := 0.0
@export var launch_time_s := 120.0
@export var recovery_time_s := 180.0
@export var aircraft_capacity := 0  # how many airframes a ship or base can operate
@export var sonobuoy_count := 0

## Deck cycle. A carrier is not a frigate with a bigger hangar: it launches off several catapults
## at once and recovers down a single angled deck, and everything it recovers has to be refuelled,
## rearmed and respotted before it can go again. Zero means "derive from the flight facility",
## so an ordinary escort needs no entry. GAMEPLAY_ESTIMATE: spot counts stand in for deck handling,
## not for real cyclic operations, air plans or pilot qualification.
@export var launch_spots := 0  # airframes that can be on the catapults / spots at once
@export var recovery_spots := 0  # airframes that can be in the groove at once
@export var turnaround_s := 0.0  # deck time to refuel, rearm and respot after a recovery

## Air-to-air refuelling. `tanker_offload_s` is fuel a tanker can give away, counted in the
## receiver's own endurance-seconds; `can_refuel` says the airframe has a probe or receptacle.
## GAMEPLAY_ESTIMATE: a single transfer rate stands in for basket work, tanker tracks and give.
@export var tanker_offload_s := 0.0
@export var can_refuel := false

## Aircraft a ship or base sails with when a scenario does not say otherwise: platform id -> count.
## This is what puts a helicopter in a destroyer's hangar without every scenario listing it.
@export var default_air_wing: Dictionary = {}
@export var sonobuoy_sensitivity_nm := 0.0
@export var sonobuoy_life_s := 1800.0
@export var weapon_loadout: Dictionary = {}  # weapon id -> rounds carried
@export var has_datalink := true  # a merchant or a boat under water is not on the network
@export var fire_control_channels := 4  # simultaneous air-defence engagements (GAMEPLAY_ESTIMATE)
## Integrated fire control over the link. A ship with this, on the link, can launch a guided
## interceptor at a round or aircraft beyond its own radar's reach when another such ship on the
## link holds it inside its own, and that consort's radar carries the round in. Gameplay
## abstraction of a networked air-defence force; no real system's behaviour or performance is
## represented. Both ships need it: an ordinary consort's plot is a cue, never guidance.
@export var cooperative_engagement := false
@export var decoy_count := 12  # chaff / decoy launches carried (GAMEPLAY_ESTIMATE)
@export var decoy_effectiveness := 0.35  # base chance one salvo of decoys defeats a seeker

## Aircraft survivability. Each is an optional override: left at its default the value is derived
## from what the entry already says (category, speed, turn rate, strength, sensors, expendables),
## so a new aircraft needs none of them. GAMEPLAY_ESTIMATE throughout.
## How a guided round's endgame sees the airframe: "fighter" (an agile tactical jet), "rotary",
## "small" (a small drone) or "large" (patrol, early warning, tanker, transport, bomber). Empty
## derives it (air_class).
@export var air_target_class := ""
## The self-protection suite (jammer, towed decoy, missile warning): the share of a radar-guided
## round's chance it takes away, 0 to about 0.25. Negative derives it (defensive_aids_rating).
@export var defensive_aids := -1.0
## A receiver that warns the crew when a fire-control radar is guiding a round at them: 1 fitted,
## 0 none, -1 derived (has_warning_receiver).
@export var warning_receiver := -1

## Torpedo countermeasures. Chaff does nothing to a torpedo; noise does. A decoy towed astern (the
## U.S. AN/SLQ-25 Nixie, the Royal Navy's Sonar 2170) is streamed for the whole watch and never runs
## out; expendable acoustic decoys (CANTO, Sonar 2170's launchers, a submarine's countermeasure
## canisters) do. A torpedo homing on the ship gets one try from each, the towed decoy first; see
## TorpedoDefence. Hard kill is a weapon, not a field: one whose targets include "torpedo".
## GAMEPLAY_ESTIMATE: counts and effectiveness; which navies fit what is public.
@export var torpedo_decoy := ""  # the system's name, for the unit panel; empty for none
@export var towed_torpedo_decoy := false
@export var torpedo_decoy_count := 0
@export var torpedo_decoy_effectiveness := 0.0

## Recognition and configuration metadata. Performance remains estimated; capacity is physical.
@export var role := ""
@export var recognition_note := ""
@export var service_note := ""
@export var aviation_facility := "auto"  # auto | none | helicopter | stovl | stobar | catobar | airfield
@export var launch_requirement := "auto"  # auto | helicopter | stovl | stobar | catobar | runway
@export var vls_cells := 0
@export var launcher_groups: Dictionary = {}  # weapon id -> physical launch service
@export var launcher_service_s: Dictionary = {}  # service group -> minimum interval (game estimate)
@export var weapon_mount_arcs: Dictionary = {}  # weapon id -> Array[Vector2(relative centre, half width degrees)]; omitted = unrestricted


## At or below this strength an airframe is a small drone: one hit of anything destroys it.
const SMALL_AIRFRAME_HEALTH := 10.0
## A jet at least this fast and this quick in the turn is a tactical aircraft, unless its category
## names a bigger job.
const TACTICAL_MIN_SPEED_KN := 550.0
const TACTICAL_MIN_TURN_DEG_S := 5.0
const LARGE_CATEGORY_WORDS := ["bomber", "patrol", "early warning", "transport", "refuelling", "tanker", "seaplane", "asw aircraft"]
## The derived self-protection ratings, by kind of airframe (defensive_aids_rating).
const AIDS_FIGHTER := 0.12
const AIDS_LOW_OBSERVABLE := 0.04  # added for a signature at or under LOW_OBSERVABLE_SIGNATURE
const AIDS_JAMMER := 0.20
const AIDS_LARGE := 0.10
const AIDS_ROTARY := 0.06
const AIDS_LEGACY_FACTOR := 0.65  # the 1990 catalogue's suites
const LOW_OBSERVABLE_SIGNATURE := 0.35


## What kind of target this airframe is to a guided round: the stored class, or one read from the
## entry. A helicopter is "rotary"; anything at or under SMALL_AIRFRAME_HEALTH is "small"; a fast,
## agile jet whose category does not name a bomber or a patrol type is "fighter"; the rest (patrol,
## early warning, tanker, transport, bomber, a big drone) are "large". Empty for anything that
## does not fly.
func air_class() -> String:
	if domain != "air":
		return ""
	if air_target_class != "":
		return air_target_class
	if health <= SMALL_AIRFRAME_HEALTH:
		return "small"
	if can_hover:
		return "rotary"
	var named := category.to_lower()
	for word: String in LARGE_CATEGORY_WORDS:
		if named.contains(word):
			return "large"
	if max_speed_kn >= TACTICAL_MIN_SPEED_KN and turn_rate_deg_s >= TACTICAL_MIN_TURN_DEG_S:
		return "fighter"
	return "large"


func _has_sensor_kind(kind: String) -> bool:
	for sid: String in sensor_ids:
		var s := DataDB.sensor(sid)
		if s != null and s.kind == kind:
			return true
	return false


## The self-protection rating a round's hit chance is reduced by (Combat.air_hit_terms): the stored
## figure, or one derived. An airframe that carries no expendables has no suite at all (a drone, a
## transport, a trainer); an electronic-attack aircraft has the best; a fighter a good one, better
## still when it is low-observable, since a small return leaves a jammer less to hide; big aircraft
## and helicopters a modest one. The 1990 catalogue's suites are worth about two thirds of today's.
func defensive_aids_rating() -> float:
	if defensive_aids >= 0.0:
		return defensive_aids
	if domain != "air" or decoy_count <= 0 or air_class() == "small":
		return 0.0
	var rating := AIDS_LARGE
	match air_class():
		"fighter":
			rating = AIDS_FIGHTER + (AIDS_LOW_OBSERVABLE if signature_factor <= LOW_OBSERVABLE_SIGNATURE else 0.0)
		"rotary":
			rating = AIDS_ROTARY
	if _has_sensor_kind("jammer"):
		rating = maxf(rating, AIDS_JAMMER)
	return rating * (AIDS_LEGACY_FACTOR if id.begins_with("cw90_") else 1.0)


## Whether the crew is warned when a fire-control radar guides a round at them: the stored answer,
## or derived: an ESM set does it, and so does the receiver that cues any airframe's chaff and
## flares. A drone or a transport with neither is warned only by what it can see.
func has_warning_receiver() -> bool:
	if warning_receiver >= 0:
		return warning_receiver > 0
	return domain == "air" and (decoy_count > 0 or _has_sensor_kind("esm"))


func flight_speed(profile: String) -> float:
	if domain != "air":
		return cruise_speed_kn
	var transit := transit_speed_kn if transit_speed_kn > 0.0 else cruise_speed_kn
	match profile:
		"patrol": return minf(max_speed_kn, patrol_speed_kn if patrol_speed_kn > 0.0 else transit * (0.78 if can_hover else 0.82))
		"dash": return minf(max_speed_kn, dash_speed_kn if dash_speed_kn > 0.0 else transit * (1.2 if can_hover else 1.45))
	return minf(transit, max_speed_kn)


## Endurance is measured at transit speed. Patrol saves fuel; high-speed dashes consume it
## disproportionately. Hover costs more than forward helicopter flight. All coefficients estimated.
func fuel_burn_rate(speed_kn: float) -> float:
	var fraction := maxf(speed_kn, 0.0) / maxf(flight_speed("transit"), 1.0)
	var burn := 0.7 + 0.3 * fraction * fraction + 3.0 * pow(maxf(fraction - 1.0, 0.0), 2.0)
	if can_hover:
		burn += 0.6 * maxf(1.0 - fraction / 0.6, 0.0)
	return burn


func flight_facility() -> String:
	if aviation_facility != "auto":
		return aviation_facility
	if aircraft_capacity <= 0:
		return "none"
	if domain == "land":
		return "airfield"
	return "catobar" if category.contains("carrier") else "helicopter"


## How many airframes can be going off at once. A CATOBAR deck works several catapults in
## parallel; a frigate has one spot and that is the whole story.
func launch_capacity() -> int:
	if launch_spots > 0:
		return launch_spots
	match flight_facility():
		"catobar": return 4
		"stobar": return 2
		"stovl": return 2
		"airfield": return 4
		"helicopter": return 1
	return 0


## How many can be coming aboard at once. One angled deck means one at a time however big the
## ship is; a field with parallel runways and a STOVL deck with several landing spots do better.
## A ski-jump carrier recovers into arrester wires like a catapult ship: one at a time.
func recovery_capacity() -> int:
	if recovery_spots > 0:
		return recovery_spots
	match flight_facility():
		"catobar": return 1
		"stobar": return 1
		"stovl": return 2
		"airfield": return 3
		"helicopter": return 1
	return 0


## Spots a carrier keeps for helicopters clear of its angled deck, so a helicopter coming home is
## not held behind every jet in the stack. Other decks land helicopters on their ordinary spots.
func helicopter_recovery_spots() -> int:
	return 1 if flight_facility() in ["catobar", "stobar"] else 0


## Deck time between coming aboard and being fit to launch again. An airframe that lands is not
## a round in a magazine: it has to be struck below, fuelled, rearmed and brought back up.
func turnaround_time_s() -> float:
	if turnaround_s > 0.0:
		return turnaround_s
	match flight_facility():
		"catobar": return 2700.0
		"stobar": return 2700.0
		"stovl": return 2700.0
		"airfield": return 3600.0
		"helicopter": return 1800.0
	return 0.0


## What kind of deck this airframe needs. Carrier aircraft say so on their own spec; anything
## that can hover works off a flight deck, and everything else needs a runway. There is
## deliberately no list of ids here: a new carrier aircraft that forgot to declare itself would
## quietly become a land-based one, and nothing would fail until a scenario refused to launch it.
func flight_requirement() -> String:
	if launch_requirement != "auto":
		return launch_requirement
	if can_hover:
		return "helicopter"
	return "runway"


func can_operate(aircraft: PlatformSpec) -> bool:
	if aircraft == null or aircraft_capacity <= 0 or aircraft.domain != "air":
		return false
	var facility := flight_facility()
	var required := aircraft.flight_requirement()
	if facility == "airfield":
		return true
	if required == "helicopter":
		return facility in ["helicopter", "stovl", "stobar", "catobar"]
	# A ski-jump carrier flies its own ski-jump aircraft and jump jets. A catapult deck can also
	# recover a ski-jump aircraft into its wires and launch it from the bow, so it takes those too.
	if facility == "catobar":
		return required in ["catobar", "stovl", "stobar"]
	if facility == "stobar":
		return required in ["stobar", "stovl"]
	return facility == required


func occupied_vls_cells() -> int:
	var count := 0
	for wid in weapon_loadout:
		var w := DataDB.weapon(wid)
		if w != null and w.vls_pack > 0:
			count += ceili(float(weapon_loadout[wid]) / float(w.vls_pack))
	return count
