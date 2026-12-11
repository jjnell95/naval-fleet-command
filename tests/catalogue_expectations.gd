extends RefCounted
## What the tests expect of the catalogue by id, in one place. A new gun, wire-guided torpedo,
## conventional boat or anti-radiation weapon is entered here once and the tests that hold the
## catalogue to these lists (named beside each) follow. Counts are never written down: a test
## that needs one derives it from the files under data/ or from these lists.

## Calibre in millimetres of every gun in the catalogue. A new gun has to be entered here, which
## is the point: its damage is then checked against its calibre (test_fix_data_1.gd).
const GUN_CALIBRE_MM := {
	"mk45_mod4_gun": 127, "cw90_mk45": 127, "cw90_mk42": 127, "a192_130mm_gun": 130, "ak130_gun": 130, "cw90_ak130": 130,
	"pla_hpj45_130mm": 130, "mk8_114mm_gun": 114, "a190_100mm_gun": 100, "ak100_gun": 100, "cw90_ak100": 100,
	"oto_76mm_gun": 76, "cw90_mk75": 76, "cw90_ak176": 76, "cw90_ak726": 76, "pla_hpj26_76mm": 76, "mk110_57mm_gun": 57,
}

## The heavyweights a submarine or a ship fires down a tube and steers by wire. A wire-guided
## round follows the plot its firing unit holds; the others keep the launch solution. An acoustic
## heavyweight is taken to be wire-guided unless its spec says otherwise, so a new torpedo is
## either listed here or sets wire_guidance = 0 (test_fix_data_1.gd).
const WIRE_GUIDED := ["cw90_mk48", "mk48_adcap", "spearfish", "f21_torpedo", "jmsdf_type18_torpedo", "pla_yu6", "ugst_torpedo", "cw90_test71", "irn_test71me", "torpedo62", "torpedo47"]

## Escorts whose only sonar in service is a variable-depth or towed set, so they have no hull
## sonar to list. Any other destroyer, frigate or cruiser without one is a catalogue error
## (test_fix_data_1.gd).
const NO_HULL_SONAR_IN_SERVICE := ["usn_ffg_constellation", "jmsdf_ffm_mogami"]

## The boats that run on a battery: exactly the submarines whose category says diesel or midget,
## each with its battery figures (test_submarine_power.gd). A boat missing from this list with
## such a category, or on it without one, is a catalogue error either way.
const CONVENTIONAL_BOATS := ["rfn_ssk_kilo", "rfn_ssk_kilo_877", "irn_ssk_kilo_877ekm", "irn_ssm_ghadir",
	"pla_ssk_type039a", "jmsdf_ssk_taigei", "swe_ssk_gotland", "cw90_kilo"]

## The weapons that home on a radar (guidance passive_radar_homing), all air-launched
## (test_anti_radiation.gd).
const ANTI_RADIATION_WEAPONS := ["agm88_harm", "kh31p", "pla_yj91", "cw90_agm88", "cw90_kh58"]

## Weapon ids the catalogue dropped and must not grow back under the same name; a saved
## engagement that names one is handled by DataDB.RETIRED_WEAPONS (test_fix_data_1.gd).
const REMOVED_WEAPON_IDS := ["agm_158b_jassm_er", "jsm_missile", "kh38_family"]


## How many resource files sit under a data directory: what DataDB must have registered.
static func resource_files(dir_path: String) -> int:
	var count := 0
	for name in ResourceLoader.list_directory(dir_path):
		if name.ends_with("/"):
			count += resource_files(dir_path.path_join(name.trim_suffix("/")))
		elif name.ends_with(".tres"):
			count += 1
	return count
