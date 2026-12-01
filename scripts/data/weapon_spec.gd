class_name WeaponSpec
extends Resource
## Data-driven weapon. Real weapon families are named, but every performance number here is a
## GAMEPLAY tuning parameter derived from broad public range bands — not a capability claim.
## Guidance is modelled as an abstraction (aim point + terminal seeker radius), never as real
## seeker logic or engagement doctrine.

@export var id := ""
@export var display_name := ""
## What an operator would call it on a crowded board: "SM-2", "Harpoon", "H/PJ-11". Eleven letters at
## most, so the data display can lay a big ship's weapons out in columns.
@export var short_name := ""
@export var family := ""
## Colour of a fictional exercise signal on the commander's chart.
@export var signal_color := Color.WHITE
@export var type := "asm"  # asm | sam | aam | ciws | gun | torpedo | asw_rocket | bomb
@export var guidance := "inertial_active"  # abstraction label only
@export var profile := "sea_skimming"  # sea_skimming | high | direct | subsurface | ballistic | exoatmospheric
@export var target_types: PackedStringArray = ["surface"]
@export var max_range_nm := 60.0
@export var min_range_nm := 2.0
@export var speed_kn := 480.0
@export var turn_rate_deg_s := 15.0
@export var seeker_range_nm := 8.0  # terminal acquisition radius; <=0 means unguided (gun)
## Terminal search is forward-looking, including the segment crossed between simulation ticks.
## Numeric angles are gameplay estimates, not real seeker field-of-view specifications.
@export var seeker_half_angle_deg := 35.0
## Only authored update-capable weapons receive a new held-track aim point after launch.
## Command/semi-active radar guidance also follows its supported fire-control solution.
@export var midcourse_updates := false
## Torpedoes: 1 steered by wire, 0 not, -1 inferred from the weapon (wire_guided).
@export var wire_guidance := -1
@export var damage := 40.0
@export var base_pk := 0.8  # hit probability once terminal acquisition succeeds
@export var salvo_default := 2
@export var launch_interval_s := 4.0  # spacing between rounds of one salvo
@export var defensive_difficulty := 1.0  # how hard this round is to shoot down (higher = harder)
@export var signature_factor := 0.15  # radar signature vs a ship-sized target (GAMEPLAY_ESTIMATE)
@export var altitude_m := 10.0  # flight altitude used for detection horizon (GAMEPLAY_ESTIMATE)
@export var soft_kill_resistance := 1.0  # resistance to decoys and chaff (higher = harder)

## Torpedoes. A torpedo runs out to `run_to_enable_nm` before its seeker comes on, so a shot at
## very short range can pass a target without ever looking at it. Delivery
## by an ASW rocket uses delivery_payload_id and a separate air-to-water transition.
@export var run_to_enable_nm := 0.0
@export var acoustic_signature := 0.6  # how loud the weapon itself is while running
@export var delivery_payload_id := ""  # rocket-delivered ASW payload after water entry
@export var source_status := ""
@export var vls_pack := 0  # rounds per VLS cell; 0 = not modelled as a VLS round
@export var intercept_min_altitude_m := 0.0
@export var intercept_max_altitude_m := 1000000.0

## Public role, not a claim about actual engagement doctrine. Separate budgets let the
## point-defence layer engage a leaker after the outer layer has spent its allowance.
@export var defence_layer := ""  # area | point; empty derives a conservative range band

## What the warhead does to an airframe, on the scale of `damage` (Damage.air_hit_odds). An
## optional override: negative derives it (damage_to_airframe). GAMEPLAY_ESTIMATE.
@export var airframe_damage := -1.0
## `damage` is set for the weapon's work against missiles and ships, where the catalogue gives a
## beyond-visual-range air-to-air missile the figure of an area-defence missile several times its
## weight. Against an airframe the warhead is what counts, and a missile a fighter carries has
## this share of the surface-launched round's.
const AAM_AIRFRAME_SHARE := 0.7

## Below either, a torpedo is a lightweight. GAMEPLAY_ESTIMATE, set between the catalogue's two
## families: lightweights reach 6 nm with 55 to 65, heavyweights 10 nm and more with 70 and up.
const HEAVYWEIGHT_MIN_RANGE_NM := 10.0
const HEAVYWEIGHT_MIN_DAMAGE := 70.0


## The short name where there is one, else the full name.
func compact_name() -> String:
	return short_name if short_name != "" else display_name


func is_exercise_equipment() -> bool:
	return type in ["exercise_signal", "exercise_shield"]


func defensive_layer() -> String:
	if type == "ciws":
		return "close_in"
	if defence_layer != "":
		return defence_layer
	return "area" if max_range_nm >= 40.0 else "point"


## What a crew fires in the ship's own defence without being told: the close-in guns and the
## point-defence missiles. An area missile is the commander's to release under manual defence.
func is_self_defence() -> bool:
	return is_interceptor() and defensive_layer() != "area"


func requires_radar_support() -> bool:
	return type in ["sam", "aam"] and guidance in ["fire_control_directed", "semi_active_radar", "semi_active_radar_homing", "semi_active_abstract", "track_via_missile"]


func supports_midcourse_updates() -> bool:
	return midcourse_updates or requires_radar_support() or wire_guided()


## Whether this torpedo is steered down a wire from the tube it leaves. `wire_guidance` in the data
## says so outright (1 or 0); left at -1 it is read from the weapon: one authored to take updates,
## or an acoustic heavyweight, the class of fish every navy has fired on a wire since the 1970s. A
## wake-homer runs on its own. The wire itself needs a tube and a living firer that holds the
## contact (WeaponManager.takes_updates).
func wire_guided() -> bool:
	if not is_torpedo():
		return false
	if wire_guidance >= 0:
		return wire_guidance == 1
	return midcourse_updates or (is_heavyweight_torpedo() and seeker_band() == "acoustic")


## A submarine's or a destroyer's tube torpedo, as against an aircraft's or a rocket's lightweight:
## by its reach and its warhead.
func is_heavyweight_torpedo() -> bool:
	return is_torpedo() and max_range_nm >= HEAVYWEIGHT_MIN_RANGE_NM and damage >= HEAVYWEIGHT_MIN_DAMAGE


func requires_fire_control_channel() -> bool:
	return type == "sam" and guidance not in ["passive_rf_infrared", "infrared", "infrared_homing", "imaging_infrared"]


func seeker_band() -> String:
	if is_torpedo():
		return "acoustic" if guidance.contains("acoustic") else "none"
	if is_anti_radiation():
		return "none"  # it listens for a radar; chaff and flares give it nothing to look at
	if guidance.contains("infrared"):
		return "infrared"
	if guidance.contains("radar") or guidance == "inertial_active":
		return "radar"
	# Command and semi-active guidance still close on a radar return, and chaff and jamming work on
	# that return: an aircraft's countermeasures get their chance against a ship's SAM too.
	if guidance in ["fire_control_directed", "semi_active_abstract", "track_via_missile"]:
		return "radar"
	return "none"


## An anti-radiation missile: a passive seeker that homes on a radar's own transmission. It needs
## no position, only an emitter somewhere down its bearing, and it is beaten by switching off.
## The warhead's weight against an airframe: the stored figure, or `damage`, scaled down for an
## air-to-air missile (AAM_AIRFRAME_SHARE).
func damage_to_airframe() -> float:
	if airframe_damage >= 0.0:
		return airframe_damage
	return damage * (AAM_AIRFRAME_SHARE if type == "aam" else 1.0)


func is_anti_radiation() -> bool:
	return guidance == "passive_radar_homing"


func is_gun() -> bool:
	return type == "gun"


## True for weapons whose job is shooting down other weapons.
func is_interceptor() -> bool:
	return type == "sam" or type == "ciws"


func is_torpedo() -> bool:
	return type == "torpedo"


func acquisition_radius_nm() -> float:
	return seeker_range_nm if seeker_range_nm > 0.0 else 0.5
