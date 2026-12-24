extends RefCounted
## Opening plans for the operations, each flown headless to the end of the mission against the AI.
##
## A plan is what a commander orders in the first minutes, given as real orders through
## UnitManager.issue_order (moves, formations, air missions, interceptor policies), plus the few
## standing rules a commander keeps afterwards: engage a contact the plot calls hostile once a
## weapon reaches it (an escort from its station, not by chasing), send something to look at a
## contact report, send fighters after the enemy's airborne early warning, steer for a box a
## tasking update moved. A plan reads
## only what the player's side may read: its own units, its own track picture and the published
## objectives. The opposing side is flown by its AI, so the plans meet the seeded variations.
##
## Arguments after --:
##   --scenario=<id> --plan=<name> --seed=N [--cap=S]   one trial; prints one "[plan] {json}" line
##   --list                                             every plan, one "<scenario> <plan>" a line
##   --trace                                            also print launches, hits and losses

const PLANS := {
	"cold_war_01_convoy": ["close_escort", "scout_ahead"],
	"cold_war_02_barrier": ["forward_barrier", "gate_defence"],
	"cold_war_03_carrier": ["all_cap", "strike_slava"],
	"aegis_bastion": ["forward_picket", "close_screen"],
	"pacific_02_taiwan_strait": ["forward_cap", "strike_group"],
	"gulf_01_hormuz": ["close_convoy", "sweep_ahead"],
	"gulf_02_fujairah": ["swept_lane", "run_the_field"],
	"med_01_tartus": ["direct_transit", "screen_first"],
	"lifeline_01_marianas": ["heavy_pair", "mixed_lift"],
	"lifeline_02_crossdeck": ["two_decks", "single_deck"],
	"lifeline_03_squall": ["coast_guard", "tiltrotors"],
	"arctic_01_ice_edge": ["steady_transit", "late_start"],
	"arctic_02_soundings": ["first_cast", "fast_transit"],
}
## A trial that has not ended by the operation's own watch or deadline, plus a margin, stops there.
## Carrier Watch also needs an aircraft recovered after a sortie, and a CAP kept up with reliefs
## for the whole watch lands its first section after it, so its margin is half an hour.
const CAP_S := {
	"cold_war_01_convoy": 10860.0, "cold_war_02_barrier": 21660.0, "cold_war_03_carrier": 9000.0,
	"aegis_bastion": 14460.0, "pacific_02_taiwan_strait": 18060.0, "gulf_01_hormuz": 36060.0,
	"med_01_tartus": 30000.0, "gulf_02_fujairah": 23460.0,
	"arctic_01_ice_edge": 4860.0, "arctic_02_soundings": 4860.0,
	"lifeline_01_marianas": 3660.0, "lifeline_02_crossdeck": 3360.0, "lifeline_03_squall": 3660.0,
}
## How often the standing rules are applied, in sim seconds.
const STEP_S := 5.0

const STORIS := "USCGC Storis (WAGB 21)"
const ALVIN := "HOV Alvin"
const ATLANTIS := "R/V Atlantis (AGOR 25)"
const CONVOY_CARGO := "MV North Star"
const ELROD := "USS Elrod (FFG 55)"
const NICHOLAS := "USS Nicholas (FFG 47)"
const DALLAS := "USS Dallas (SSN 700)"
const SPRUANCE := "USS Spruance (DD 963)"
const KEFLAVIK := "Keflavik Air Base"
const EISENHOWER := "USS Dwight D. Eisenhower (CVN 69)"
const LUCAS := "USS Jack H. Lucas (DDG 125)"
const GETTYSBURG := "USS Gettysburg (CG 64)"
const TRUXTUN := "USS Truxtun (DDG 103)"
const NANSEN := "HNoMS Fridtjof Nansen (F 310)"
const MAUD := "HNoMS Maud (A 530)"
const REAGAN := "USS Ronald Reagan (CVN 76)"
const KADENA := "Kadena Air Base"
const TAIWAN_SHIPS := ["USS Robert Smalls (CG 62)", "USS Rafael Peralta (DDG 115)", "USS Jack H. Lucas (DDG 125)", "JS Maya (DDG 179)", "JS Akizuki (DD 115)"]
const TANKERS := ["MT Gulf Horizon", "MT Ras Laffan Pride", "MT Aegean Dawn"]
const IGNATIUS := "USS Paul Ignatius (DDG 117)"
const DUNCAN := "HMS Duncan (D 37)"
const LANGUEDOC := "FS Languedoc (D 653)"
const AL_DHAFRA := "Al Dhafra Air Base"
const HORMUZ_LANE: Array[Vector2] = [Vector2(-13.4, 12.0), Vector2(13.4, -3.0), Vector2(48.4, -45.0)]
## Where the Poseidon lays buoys: the Gulf of Oman approaches the convoy has to cross last.
const HORMUZ_EXIT_ASW := Vector2(32.0, -28.0)
const CANBERRA := "USS Canberra (LCS 30)"
const ANCHORAGE_TANKERS := ["MT Dhofar Star", "MT Celtic Reach"]
const PULLER_ESB := "USS Lewis B. Puller (ESB 3)"
## The lane straight in from sea, a little wider than the anchorage is deep.
const FUJAIRAH_LANE := Rect2(-14.6, -4.2, 6.2, 2.4)
const MISTRAL := "FS Mistral (L 9013)"
const DE_GAULLE := "FS Charles de Gaulle (R 91)"
const DORIA := "ITS Andrea Doria (D 553)"
const PROVENCE := "FS Provence (D 652)"
const SUFFREN := "FS Suffren (S 635)"
const AKROTIRI := "RAF Akrotiri"

const ANDERSEN := "Andersen Air Force Base"
const SAIPAN := "Saipan International Airport"
const PULLER := "USS Lewis B. Puller"
const SPEARHEAD := "USNS Spearhead"
const CLARK := "USNS Lewis and Clark"
const MILK := "USNS Harvey Milk"

var sim: Simulation
var clock: Node
var scenario := ""
var plan := ""
var player := "BLUE"
var _done := {}
var _notes: Array = []
var _ended := ""
var _ended_at := -1.0
var _origin := Vector2.ZERO


func run(tree: SceneTree) -> int:
	var args := {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			args[a.get_slice("=", 0).trim_prefix("--")] = a.get_slice("=", 1)
	if OS.get_cmdline_user_args().has("--list"):
		for id: String in PLANS:
			for name: String in PLANS[id]:
				print("%s %s" % [id, name])
		return 0
	scenario = str(args.get("scenario", ""))
	plan = str(args.get("plan", ""))
	if not PLANS.has(scenario) or not (PLANS[scenario] as Array).has(plan):
		print("[plan] FAIL unknown scenario or plan: %s / %s" % [scenario, plan])
		return 1
	clock = tree.root.get_node("SimClock")
	var debug: Node = tree.root.get_node_or_null("Debug")
	if debug != null:
		debug.log_events = false
	clock.set_paused(true)
	sim = Simulation.new()
	sim.seed_override = int(args.get("seed", "2"))
	tree.root.add_child(sim)
	if not sim.load_scenario("res://data/scenarios/%s.json" % scenario):
		print("[plan] FAIL cannot load %s" % scenario)
		return 1
	player = sim.player_faction
	sim.mission_manager.mission_ended.connect(func(_result: String, summary: String) -> void:
		_ended = summary
		_ended_at = clock.sim_time)
	if OS.get_cmdline_user_args().has("--trace"):
		_trace()
	var cap := float(args.get("cap", str(CAP_S[scenario])))
	_open()
	while sim.mission_manager.result == MissionManager.Result.RUNNING and clock.sim_time < cap:
		clock.advance(STEP_S)
		if sim.mission_manager.result == MissionManager.Result.RUNNING:
			_step()
	var a := sim.mission_manager.assessment()
	var out := {
		"scenario": scenario, "plan": plan, "seed": sim.base_seed,
		"result": ["RUNNING", "VICTORY", "DEFEAT"][sim.mission_manager.result],
		"end_s": snappedf(_ended_at if _ended_at >= 0.0 else clock.sim_time, 1.0), "summary": _ended,
		"percent": a["percent"], "task": snappedf(float(a["task"]), 0.1), "force": snappedf(float(a["force"]), 0.1),
		"attrition": snappedf(float(a["attrition"]), 0.1), "bonus": snappedf(float(a["bonus"]), 0.1),
		"civilian": snappedf(float(a["civilian"]), 0.1), "bonus_done": a["bonus_done"], "bonus_total": a["bonus_total"],
		"variants": sim.director.variant, "fired": sim.director.fired, "skipped": sim.director.skipped,
		"losses": _losses(), "notes": _notes,
	}
	if a.has("pace"):
		out["pace"] = snappedf(float(a["pace"]), 0.1)
	print("[plan] " + JSON.stringify(out))
	return 0


# --- The plans ---------------------------------------------------------------------------

func _open() -> void:
	match "%s/%s" % [scenario, plan]:
		"arctic_01_ice_edge/steady_transit", "arctic_01_ice_edge/late_start":
			_start_relay(STORIS, 15.0 if plan == "steady_transit" else 12.0)
			if plan == "steady_transit":
				_deliver("USCGC Healy (WAGB 20)", "uscg_mh60t", STORIS)
		"arctic_02_soundings/first_cast", "arctic_02_soundings/fast_transit":
			_order(_u(ALVIN), Order.move(_box("shallow")))
			_order(_u(ALVIN), Order.set_speed(4.0 if plan == "fast_transit" else 2.0))
			_order(_u(ALVIN), Order.set_depth(60.0))
			if plan == "first_cast":
				_order(_u(ATLANTIS), Order.move(_box("recovery")))
		"lifeline_03_squall/coast_guard", "lifeline_03_squall/tiltrotors":
			_order(_u("USNS Mercy"), Order.move(_box("roads")))
			_order(_u("USNS Mercy"), Order.set_speed(16.0 if plan == "coast_guard" else 14.0))
			_rescue_sorties()
		"lifeline_01_marianas/heavy_pair", "lifeline_01_marianas/mixed_lift":
			_start_relay("USS Ohio", 19 if plan == "heavy_pair" else 15)
			if plan == "heavy_pair":
				_deliver(ANDERSEN, "usaf_c5m", SAIPAN)
				_deliver(ANDERSEN, "usaf_c17a", SAIPAN)
			else:
				for id: String in ["usaf_c17a", "usaf_c130j30", "usn_c40a"]:
					_deliver(ANDERSEN, id, SAIPAN)
				_deliver("USS Blue Ridge", "usn_cmv22b", "USNS John Lewis")
		"lifeline_02_crossdeck/two_decks", "lifeline_02_crossdeck/single_deck":
			_start_relay("USS Seawolf", 21 if plan == "two_decks" else 16)
			_deliver(PULLER, "usn_cmv22b", SPEARHEAD)
			_deliver(CLARK if plan == "two_decks" else PULLER, "usn_cmv22b", MILK)
			_order(_u(SPEARHEAD), Order.move(_box("roads")))
			_order(_u(SPEARHEAD), Order.set_speed(24.0 if plan == "two_decks" else 18.0))
		"cold_war_01_convoy/close_escort":
			# Both frigates tight on the cargo ship, the Seahawk looking down the route.
			var cargo := _u(CONVOY_CARGO)
			var box := _box("handover")
			_order(cargo, Order.move(box))
			_order(_u(ELROD), Order.form_up(cargo, Vector2(0.0, 3.0)))
			_order(_u(NICHOLAS), Order.form_up(cargo, Vector2(3.0, 0.0)))
			_air(ELROD, AirMission.Kind.RECON, "cw90_sh60b", 1, cargo.position.lerp(box, 0.5), 10.0)
		"cold_war_01_convoy/scout_ahead":
			# Elrod and its Seahawk run ahead to find the corvette; Nicholas stays on the cargo.
			var cargo := _u(CONVOY_CARGO)
			var box := _box("handover")
			_order(cargo, Order.move(box))
			_order(_u(NICHOLAS), Order.form_up(cargo, Vector2(0.0, 2.0)))
			_order(_u(ELROD), Order.move(box + Vector2(2.0, -6.0)))
			_order(_u(ELROD), Order.set_speed(26.0))
			_air(ELROD, AirMission.Kind.RECON, "cw90_sh60b", 1, box, 12.0)
		"cold_war_02_barrier/forward_barrier":
			# Dallas walks a slow line across the lanes six miles north-east of the barrier; the
			# helicopters and the Orion search up the lanes ahead of it; Spruance keeps back.
			_order(_u(DALLAS), Order.patrol([Vector2(-4.95, 13.44), Vector2(12.02, -3.54)] as Array[Vector2]))
			_order(_u(DALLAS), Order.set_speed(5.0))
			_order(_u(SPRUANCE), Order.move(Vector2(2.12, -6.36)))
			_air(SPRUANCE, AirMission.Kind.ASW, "cw90_sh60b", 2, Vector2(7.07, 7.07), 12.0, null, true)
			_air(KEFLAVIK, AirMission.Kind.ASW, "cw90_p3c", 1, Vector2(11.31, 11.31), 16.0)
		"cold_war_02_barrier/gate_defence":
			# Everything back on the near edge of the breakout, south-west of the barrier line;
			# the Orion waits for the array's cue.
			_order(_u(DALLAS), Order.move(Vector2(-5.66, -5.66)))
			_order(_u(SPRUANCE), Order.move(Vector2(0.0, -11.31)))
			_air(SPRUANCE, AirMission.Kind.ASW, "cw90_sh60b", 2, Vector2(-4.24, -4.24), 10.0, null, true)
		"cold_war_03_carrier/all_cap", "cold_war_03_carrier/strike_slava":
			# The Hawkeye and four Tomcats north of the group, toward the raid axes but outside the
			# cruiser's SA-N-6 wherever she waits, with relief from the reserve.
			var cv := _u(EISENHOWER)
			_origin = cv.position
			_air(EISENHOWER, AirMission.Kind.RECON, "cw90_e2c", 1, _origin + Vector2(30.0, 50.0), 20.0)
			_air(EISENHOWER, AirMission.Kind.CAP, "cw90_f14a", 4, _origin + Vector2(0.0, 60.0), 15.0, null, true)
		"aegis_bastion/forward_picket":
			# The two Aegis ships keep their picket line; the carrier and Maud stand off west.
			var cv := _u(EISENHOWER)
			_air(EISENHOWER, AirMission.Kind.RECON, "usn_aew_e2d", 1, Vector2(40.0, 20.0), 30.0)
			_air(EISENHOWER, AirMission.Kind.CAP, "usn_fighter_fa18e", 4, Vector2(60.0, 15.0), 20.0, null, true)
			_air(EISENHOWER, AirMission.Kind.ASW, "usn_helo_mh60r", 2, Vector2(15.0, 28.0), 12.0, null, true)
			_order(cv, Order.move(Vector2(-60.0, 40.0)))
			_order(_u(MAUD), Order.form_up(cv, Vector2(-3.0, -3.0)))
		"aegis_bastion/close_screen":
			# One tight group under the umbrella; the reserve Super Hornets strike the surface group.
			var cv := _u(EISENHOWER)
			_origin = cv.position
			_order(_u(LUCAS), Order.form_up(cv, Vector2(-4.0, 8.0)))
			_order(_u(GETTYSBURG), Order.form_up(cv, Vector2(4.0, 8.0)))
			_order(_u(TRUXTUN), Order.form_up(cv, Vector2(0.0, 4.0)))
			_order(_u(NANSEN), Order.form_up(cv, Vector2(-6.0, 0.0)))
			_order(_u(MAUD), Order.form_up(cv, Vector2(0.0, -4.0)))
			_air(EISENHOWER, AirMission.Kind.RECON, "usn_aew_e2d", 1, _origin + Vector2(50.0, -10.0), 30.0)
			_air(EISENHOWER, AirMission.Kind.CAP, "usn_fighter_fa18f", 4, _origin + Vector2(40.0, -15.0), 20.0, null, true)
			_air(EISENHOWER, AirMission.Kind.ASW, "usn_helo_mh60r", 2, _origin + Vector2(10.0, 0.0), 10.0, null, true)
		"pacific_02_taiwan_strait/forward_cap":
			# The carrier's air defence first, then fighters forward toward the KJ-500's sector.
			var rp := _u(REAGAN).position
			_taiwan_screen()
			_air(REAGAN, AirMission.Kind.RECON, "usn_aew_e2d", 1, rp + Vector2(-60.0, 40.0), 30.0)
			_air(REAGAN, AirMission.Kind.CAP, "usn_fighter_fa18e", 4, rp + Vector2(-90.0, 50.0), 20.0, null, true)
			_air(REAGAN, AirMission.Kind.CAP, "usn_fighter_f35c", 4, rp + Vector2(-30.0, 90.0), 20.0, null, true)
			_air(KADENA, AirMission.Kind.RECON, "usn_mpa_p8a", 1, Vector2(140.0, 170.0), 40.0)
		"pacific_02_taiwan_strait/strike_group":
			# The same air defence, a lighter CAP, and the Super Hornets held for the surface group.
			var rp := _u(REAGAN).position
			_taiwan_screen()
			_air(REAGAN, AirMission.Kind.RECON, "usn_aew_e2d", 1, rp + Vector2(-60.0, 40.0), 30.0)
			_air(REAGAN, AirMission.Kind.CAP, "usn_fighter_fa18f", 4, rp + Vector2(-90.0, 50.0), 20.0, null, true)
			_air(KADENA, AirMission.Kind.RECON, "usn_mpa_p8a", 1, Vector2(140.0, 170.0), 40.0)
			_air(KADENA, AirMission.Kind.CAP, "usaf_fighter_f16c", 4, Vector2(130.0, 60.0), 20.0, null, true)
		"gulf_01_hormuz/close_convoy":
			# The tankers in column down the lane with the escorts round the lead: the destroyer on
			# the Iranian side, the Type 45 close in, the ASW frigate ahead to clear the lane with
			# its towed array; the Poseidon laying buoys over the approaches the convoy crosses last.
			_convoy_lane(15.0)
			_convoy_screen()
			_hormuz_air_defence()
			_air(AL_DHAFRA, AirMission.Kind.ASW, "usn_mpa_p8a", 1, HORMUZ_EXIT_ASW, 15.0)
		"gulf_01_hormuz/sweep_ahead":
			# The destroyers run ahead to Larak, where the swarm comes out, and hold the lane there;
			# the tankers wait a quarter of an hour with Languedoc, then follow at best speed.
			_hormuz_air_defence()
			_order(_u(IGNATIUS), Order.move(HORMUZ_LANE[0]))
			_order(_u(IGNATIUS), Order.set_speed(22.0))
			_order(_u(DUNCAN), Order.move(HORMUZ_LANE[0] + Vector2(3.0, -4.0)))
			_order(_u(DUNCAN), Order.set_speed(22.0))
			for name: String in TANKERS:
				_order(_u(name), Order.set_speed(0.0))
			_order(_u(LANGUEDOC), Order.form_up(_u(TANKERS[0]), Vector2(0.0, -2.0)))
			_air(AL_DHAFRA, AirMission.Kind.ASW, "usn_mpa_p8a", 1, HORMUZ_EXIT_ASW, 15.0)
		"gulf_02_fujairah/swept_lane":
			# Every clearance platform on one lane; the tankers wait for two passes over it.
			_clear_lane(_u(CANBERRA))
			for i in 2:
				_order(_u(PULLER_ESB), Order.launch_aircraft("usn_mh53e"))
				_order(_u(PULLER_ESB), Order.launch_aircraft("usn_helo_mh60s"))
			_order(_u(CANBERRA), Order.launch_aircraft("usn_helo_mh60s"))
			_order(_u(IGNATIUS), Order.move(Vector2(-2.0, 4.0)))
			for i in 2:
				_order(_u(ANCHORAGE_TANKERS[i]), Order.move(Vector2(-4.5 + 1.5 * i, -3.0)))
		"gulf_02_fujairah/run_the_field":
			_enter_anchorage(13.0)
		"med_01_tartus/direct_transit":
			# Mistral goes at once behind Andrea Doria, under the carrier's and Akrotiri's fighters.
			_tartus_transit()
			_air(DE_GAULLE, AirMission.Kind.RECON, "fra_aew_e2c", 1, Vector2(-40.0, 0.0), 30.0)
			_air(DE_GAULLE, AirMission.Kind.CAP, "fra_fighter_rafale_m", 4, Vector2(-40.0, -10.0), 20.0, null, true)
			_air(AKROTIRI, AirMission.Kind.CAP, "raf_fighter_typhoon", 2, Vector2(-10.0, 10.0), 20.0, null, true)
		"med_01_tartus/screen_first":
			# Air cover, the Poseidon and Suffren go first; Mistral waits for the picture.
			_air(DE_GAULLE, AirMission.Kind.RECON, "fra_aew_e2c", 1, Vector2(-40.0, 0.0), 30.0)
			_air(DE_GAULLE, AirMission.Kind.CAP, "fra_fighter_rafale_m", 4, Vector2(-40.0, -10.0), 20.0, null, true)
			_air(AKROTIRI, AirMission.Kind.CAP, "raf_fighter_typhoon", 4, Vector2(-10.0, 10.0), 20.0, null, true)
			_air(AKROTIRI, AirMission.Kind.RECON, "usn_mpa_p8a", 1, Vector2(-10.0, -20.0), 25.0)
			_order(_u(SUFFREN), Order.move(Vector2(-20.0, -20.0)))
			_order(_u(MISTRAL), Order.set_speed(0.0))


func _start_relay(boat: String, speed: float) -> void:
	_order(_u(boat), Order.move(_box("relay")))
	_order(_u(boat), Order.set_speed(speed))
	_follow_box("relay", [boat])


func _deliver(base: String, type: String, destination: String) -> void:
	var order := Order.airlift(type, _u(destination))
	if _order(_u(base), order):
		_note(order.receipt)


func _evacuate(base: String, type: String, from_ship: String) -> void:
	var ship := _u(from_ship)
	var host := _u(base)
	if ship == null or ship.awaiting_rescue <= 0 or host == null:
		return
	if RescueFlight.plan(host, type, ship, sim.air_mission_manager).reason != "":
		return
	var order := Order.rescue(type, ship)
	if _order(host, order):
		_note(order.receipt)


func _rescue_sorties() -> void:
	_evacuate("USS Wasp", "usmc_ch53k", "USNS Alan Shepard")
	if plan == "coast_guard":
		_evacuate("USCGC Bertholf", "uscg_mh60t", "USNS Pecos")
		_evacuate("USCGC Bertholf", "uscg_mh65e", "USNS Pecos")
		_evacuate(ANDERSEN, "usaf_hh60w", "USNS Choctaw County")
	else:
		_evacuate("USS Wasp", "usmc_mv22b", "USNS Pecos")
		_evacuate(ANDERSEN, "usaf_cv22b", "USNS Choctaw County")


func _step() -> void:
	if scenario == "arctic_01_ice_edge":
		if plan == "late_start" and not _done.has("load") and clock.sim_time >= 360.0:
			_done["load"] = true
			_deliver("USCGC Healy (WAGB 20)", "uscg_mh60t", STORIS)
		_follow_box("relay", [STORIS])
		_evacuate(STORIS, "uscg_mh60t", "USCGC Bertholf (WMSL 750)")
		return
	if scenario == "arctic_02_soundings":
		# Give the second crew a few minutes to read the call and turn the aircraft around.
		if plan == "first_cast" or clock.sim_time >= 530.0:
			_evacuate("Svalbard Airport", "usaf_hh60w", "USCGC Polar Star (WAGB 10)")
		if not _done.has("deep") and sim.mission_manager.objective("shallow").complete:
			_done["deep"] = true
			_order(_u(ALVIN), Order.set_depth(200.0))
			if plan == "fast_transit":
				_order(_u(ATLANTIS), Order.move(_box("recovery")))
		return
	if scenario == "lifeline_03_squall":
		_rescue_sorties()
		return
	if scenario == "lifeline_01_marianas":
		_follow_box("relay", ["USS Ohio"])
		return
	if scenario == "lifeline_02_crossdeck":
		_follow_box("relay", ["USS Seawolf"])
		return
	var now: float = clock.sim_time
	match "%s/%s" % [scenario, plan]:
		"cold_war_01_convoy/close_escort":
			_follow_box("handover", [CONVOY_CARGO])
			_engage([ELROD, NICHOLAS], "surface", 60.0)
		"cold_war_01_convoy/scout_ahead":
			_follow_box("handover", [CONVOY_CARGO])
			_engage([ELROD, NICHOLAS], "surface", 60.0)
			_look_at_reports(ELROD)
		"cold_war_02_barrier/forward_barrier":
			_engage([DALLAS, SPRUANCE], "subsurface", 20.0)
		"cold_war_02_barrier/gate_defence":
			for t in _reports():
				if _once("orion_to_cue"):
					_air(KEFLAVIK, AirMission.Kind.ASW, "cw90_p3c", 1, t.position, 12.0)
			if now >= 2400.0 and _once("orion_late"):
				_air(KEFLAVIK, AirMission.Kind.ASW, "cw90_p3c", 1, Vector2(2.83, 2.83), 12.0)
			_engage([DALLAS, SPRUANCE], "subsurface", 20.0)
		"cold_war_03_carrier/all_cap":
			if now >= 1800.0 and _once("second_cap"):
				_air(EISENHOWER, AirMission.Kind.CAP, "cw90_f14a", 4, _origin + Vector2(25.0, 5.0), 15.0, null, true)
		"cold_war_03_carrier/strike_slava":
			# A Viking looks at the Norwegian report; a classified hostile ship is struck by
			# whichever Intruders are ready, while the CAP stays where it is.
			for t in _reports():
				if _once("viking_to_report"):
					_air(EISENHOWER, AirMission.Kind.RECON, "cw90_s3a", 1, t.position, 15.0)
			# A contact the plot already holds gets no report datum (TrackManager.report_intel), and
			# the Hawkeye usually has the cruiser on radar before the Norwegian report is read out.
			# Then the Viking looks at the nearest surface contact nobody has identified.
			if sim.director.fired.has("cruiser_report") and not _done.has("viking_to_report"):
				var nearest: Track = null
				for t: Track in sim.track_manager.get_tracks(player):
					if t.domain == "surface" and t.status == Track.Status.ACTIVE and t.identity == "UNKNOWN" and not t.is_bearing_only():
						if nearest == null or _origin.distance_to(t.position) < _origin.distance_to(nearest.position):
							nearest = t
				if nearest != null and _once("viking_to_report"):
					_air(EISENHOWER, AirMission.Kind.RECON, "cw90_s3a", 1, nearest.position, 15.0)
			_strike(EISENHOWER, "cw90_a6e", 4, func(t: Track) -> bool: return t.domain == "surface", 4)
			if now >= 1800.0 and _once("second_cap"):
				_air(EISENHOWER, AirMission.Kind.CAP, "cw90_f14a", 4, _origin + Vector2(25.0, 5.0), 15.0, null, true)
		"aegis_bastion/forward_picket":
			_engage([LUCAS, GETTYSBURG, TRUXTUN], "surface", 80.0)
		"aegis_bastion/close_screen":
			if now >= 1800.0:
				_strike(EISENHOWER, "usn_fighter_fa18e", 4, func(t: Track) -> bool: return t.domain == "surface")
			_engage([LUCAS, GETTYSBURG, TRUXTUN], "surface", 80.0)
		"pacific_02_taiwan_strait/forward_cap":
			_hunt_aew(["usn_fighter_fa18e", "usn_fighter_f35c"])
			_engage(TAIWAN_SHIPS, "surface", 100.0)
		"pacific_02_taiwan_strait/strike_group":
			_hunt_aew(["usn_fighter_fa18f", "usaf_fighter_f16c"])
			if now >= 1800.0:
				_strike(REAGAN, "usn_fighter_fa18e", 4, func(t: Track) -> bool: return t.domain == "surface" and t.known_category != "replenishment ship")
			_engage(TAIWAN_SHIPS, "surface", 100.0)
		"gulf_01_hormuz/close_convoy":
			_hunt_reported_submarine()
			_relead()
			_sweep_lane_ahead()
			_fire_from_station([IGNATIUS, DUNCAN, LANGUEDOC], "surface", true)
			_fire_from_station([LANGUEDOC, IGNATIUS, DUNCAN], "subsurface")
		"gulf_01_hormuz/sweep_ahead":
			if now >= 900.0 and _once("convoy_sails"):
				_convoy_lane(15.0)
				_convoy_screen()
			if _done.has("convoy_sails"):
				_relead()
				_sweep_lane_ahead()
			_hunt_reported_submarine()
			_fire_from_station([IGNATIUS, DUNCAN, LANGUEDOC], "surface", true)
			_fire_from_station([LANGUEDOC, IGNATIUS, DUNCAN], "subsurface")
		"gulf_02_fujairah/swept_lane":
			for u: Unit in sim.unit_manager.units:
				if u.faction == player and MineManager.capable(u) and u.airborne() and not u.returning and not u.clearing_mines():
					_clear_lane(u)
				elif u.faction == player and MineManager.capable(u) and u.is_aircraft() and u.flight_state == Unit.FlightState.STOWED:
					_order(u.home, Order.launch_aircraft(u.spec.id))
			if now >= 14400.0 and _once("tankers_sail"):
				_enter_anchorage(6.0)
			_engage([IGNATIUS], "surface", 25.0)
			_engage([IGNATIUS], "subsurface", 8.0)
		"gulf_02_fujairah/run_the_field":
			_engage([IGNATIUS], "surface", 25.0)
			_engage([IGNATIUS], "subsurface", 8.0)
		"med_01_tartus/direct_transit":
			_follow_box("holding_box", [MISTRAL])
			_engage([DORIA, PROVENCE], "surface", 60.0)
			_engage([SUFFREN], "subsurface", 15.0)
		"med_01_tartus/screen_first":
			if now >= 2400.0 and _once("mistral_sails"):
				_tartus_transit()
			if _done.has("mistral_sails"):
				_follow_box("holding_box", [MISTRAL])
			_engage([DORIA, PROVENCE], "surface", 60.0)
			_engage([SUFFREN], "subsurface", 15.0)
			_engage([PROVENCE, SUFFREN], "land", 600.0, func(t: Track) -> bool: return t.known_category.contains("battery"))


func _clear_lane(u: Unit) -> void:
	_order(u, Order.mine_clearance(FUJAIRAH_LANE, u.spec, u.position))


func _enter_anchorage(speed_kn: float) -> void:
	for i in 2:
		var tanker := _u(ANCHORAGE_TANKERS[i])
		_order(tanker, Order.move(Vector2(-7.5, -3.0)))
		_order(tanker, Order.move(Vector2(-12.4 - 0.9 * i, -3.2 + 0.4 * i), true))
		_order(tanker, Order.set_speed(speed_kn))


# --- Shared pieces of plans --------------------------------------------------------------

func _convoy_lane(speed_kn: float) -> void:
	var lead := _u(TANKERS[0])
	for i in HORMUZ_LANE.size():
		_order(lead, Order.move(HORMUZ_LANE[i], i > 0))
	_order(lead, Order.set_speed(speed_kn))
	_order(_u(TANKERS[1]), Order.form_up(lead, Vector2(0.0, -1.5)))
	_order(_u(TANKERS[2]), Order.form_up(lead, Vector2(0.0, -3.0)))


## Ballistic rounds (YJ-21, DF-21D) can be met only by SM-6 and SM-3, and the force gives each round
## a limited number of area-defence shots in all: so the ships with them close up round the carrier,
## where they see a round through its last minute, and spend their whole allowance (Saturation);
## the forward picket, which would otherwise spend it on long crossing shots, keeps to Conserve.
func _taiwan_screen() -> void:
	var cv := _u(REAGAN)
	_order(_u("USS Robert Smalls (CG 62)"), Order.form_up(cv, Vector2(0.0, 3.0)))
	_order(_u("USS Jack H. Lucas (DDG 125)"), Order.form_up(cv, Vector2(-3.0, -2.0)))
	_order(_u("USS Rafael Peralta (DDG 115)"), Order.form_up(cv, Vector2(3.0, -2.0)))
	for name: String in ["USS Robert Smalls (CG 62)", "USS Jack H. Lucas (DDG 125)", "USS Rafael Peralta (DDG 115)"]:
		_order(_u(name), Order.set_defence_policy("saturation"))
	_order(_u("JS Maya (DDG 179)"), Order.set_defence_policy("conserve"))


## The enemy's airborne early warning is what finds the carrier: two fighters of these types that
## are airborne and armed for it go after an early-warning contact the plot calls hostile.
func _hunt_aew(types: Array) -> void:
	for t: Track in _hostiles("air"):
		if not t.known_category.contains("early warning"):
			continue
		var on_it := 0
		var free: Array[Unit] = []
		for a: Unit in sim.unit_manager.get_faction_units(player):
			if not a.is_aircraft() or not types.has(a.spec.id) or not a.airborne() or a.returning:
				continue
			if a.attack_track == t:
				on_it += 1
			elif a.attack_track == null and UnitManager.attack_rejection(a, t) == "":
				free.append(a)
		free.sort_custom(func(x: Unit, y: Unit) -> bool: return x.position.distance_to(t.position) < y.position.distance_to(t.position))
		for a in free.slice(0, maxi(2 - on_it, 0)):
			if _order(a, Order.attack(t)):
				_note("%.0f %s sent after %s" % [clock.sim_time, a.callsign, t.label()])


## The convoy's screen: the destroyer on the Iranian (port) side, the Type 45 close on the port
## quarter, the ASW frigate ahead of the lead.
func _convoy_screen() -> void:
	var lead := _u(TANKERS[0])
	_order(_u(IGNATIUS), Order.form_up(lead, Vector2(-3.0, 2.0)))
	_order(_u(DUNCAN), Order.form_up(lead, Vector2(-2.0, -1.0)))
	_order(_u(LANGUEDOC), Order.form_up(lead, Vector2(0.0, 5.0)))


## The Khalij Fars battery's ballistic rounds can be met only by the Type 45's Aster 30, and the
## force allows each round a few area-defence shots in all: the destroyers spend their whole
## allowance (Saturation) from the first minute.
func _hormuz_air_defence() -> void:
	_order(_u(DUNCAN), Order.set_defence_policy("saturation"))
	_order(_u(IGNATIUS), Order.set_defence_policy("saturation"))


## Once the lead is through the narrows, the destroyer's Seahawks search the lane ahead of it for
## the submarine that waits in the Gulf of Oman, and the Poseidon goes back there once it has
## rearmed.
func _sweep_lane_ahead() -> void:
	var lead := _u(TANKERS[0])
	if lead == null or not lead.alive:
		for name: String in TANKERS:
			if _u(name) != null and _u(name).alive:
				lead = _u(name)
				break
	if lead == null or lead.position.x < 8.0:
		return
	var bearing := Geo.bearing_deg(lead.position, HORMUZ_LANE[2])
	var ahead := lead.position + Geo.heading_to_vector(bearing) * 14.0
	# Each is asked again every five minutes until its deck has the airframes for it.
	if _due("lane_asw", 300.0) and _air(IGNATIUS, AirMission.Kind.ASW, "usn_helo_mh60r", 2, ahead, 8.0, null, true):
		_done["lane_asw"] = true
	if _due("lane_poseidon", 300.0) and _air(AL_DHAFRA, AirMission.Kind.ASW, "usn_mpa_p8a", 1, ahead + Geo.heading_to_vector(bearing) * 10.0, 15.0):
		_done["lane_poseidon"] = true


## True once every `interval_s` until `key` is done: for an order worth repeating until accepted.
func _due(key: String, interval_s: float) -> bool:
	if _done.has(key) or clock.sim_time < float(_done.get(key + ":next", 0.0)):
		return false
	_done[key + ":next"] = clock.sim_time + interval_s
	return true



## Escorts fight from their stations: each fires at the nearest contact its picture calls hostile
## in the domain that a weapon of its can reach from where it is, and never leaves the convoy to
## chase. With `guns_only` it uses its gun or nothing: in a strait full of dhows a missile that
## loses its boat finds another (tried with the frigates' missiles at a Moudge 20 nm off: a
## Tomahawk and a Harpoon each found a dhow instead).
func _fire_from_station(shooters: Array, domain: String, guns_only := false) -> void:
	for name: String in shooters:
		var u := _u(name)
		if u == null or not u.alive:
			continue
		var best: Track = null
		var best_spec: WeaponSpec = null
		var best_d := INF
		for t in _hostiles(domain, u):
			if clock.sim_time - float(_done.get("fired:%s:%s" % [name, t.id], -1000.0)) < 90.0:
				continue
			for spec: WeaponSpec in u.weapons_for_track(t):
				if guns_only and not spec.is_gun():
					continue
				if u.magazine_count(spec.id) <= 0 or not sim.weapon_manager.engagement_check(u, spec, t, clock.sim_time)["ok"]:
					continue
				var d := u.position.distance_to(t.position)
				if d < best_d:
					best = t
					best_spec = spec
					best_d = d
				break
		if best != null and _order(u, Order.engage(best, best_spec.id, mini(best_spec.salvo_default, u.magazine_count(best_spec.id)))):
			_done["fired:%s:%s" % [name, best.id]] = clock.sim_time
			if not best_spec.is_gun():
				_note("%.0f %s fires %s at %s" % [clock.sim_time, name, best_spec.short_name, best.label()])


## A convoy whose lead tanker is lost re-forms on the next one, which takes the rest of the lane.
func _relead() -> void:
	var lead := _u(TANKERS[0])
	if lead != null and lead.alive:
		return
	for name: String in TANKERS:
		var u := _u(name)
		if u == null or not u.alive or not _once("lead:" + name):
			continue
		var rest := HORMUZ_LANE.filter(func(p: Vector2) -> bool: return p.x > u.position.x)
		for i in rest.size():
			_order(u, Order.move(rest[i], i > 0))
		_order(u, Order.set_speed(15.0))
		for other: String in TANKERS + [IGNATIUS, DUNCAN, LANGUEDOC]:
			var f := _u(other)
			if f != null and f.alive and f != u and f.formation_leader == lead:
				_order(f, Order.form_up(u, f.formation_offset))
		return


## The dhow's periscope report puts the destroyer's Seahawks and the frigate's NH90 over the datum.
func _hunt_reported_submarine() -> void:
	for t in _reports():
		if _once("hunt:" + t.id):
			_air(IGNATIUS, AirMission.Kind.ASW, "usn_helo_mh60r", 2, t.position, 6.0, null, true)
			_air(LANGUEDOC, AirMission.Kind.ASW, "nato_helo_nh90_nfh", 1, t.position, 6.0)


func _tartus_transit() -> void:
	var mistral := _u(MISTRAL)
	_order(mistral, Order.move(Vector2(-60.0, -34.0)))
	_order(mistral, Order.move(_box("holding_box"), true))
	_order(mistral, Order.set_speed(18.0))
	_done["box:holding_box"] = _box("holding_box")
	_order(_u(DORIA), Order.form_up(mistral, Vector2(0.0, 4.0)))
	_order(_u(PROVENCE), Order.form_up(mistral, Vector2(3.0, -2.0)))


## The box an objective names, as the briefing and the chart show it.
func _box(objective_id: String) -> Vector2:
	var o := sim.mission_manager.objective(objective_id)
	return o.center if o != null else Vector2.ZERO


## A tasking update moved the box: steer the named ships for the new one.
func _follow_box(objective_id: String, ships: Array) -> void:
	var box := _box(objective_id)
	var key := "box:" + objective_id
	if _done.has(key) and (_done[key] as Vector2).is_equal_approx(box):
		return
	var first := not _done.has(key)
	_done[key] = box
	if first:
		return
	for name: String in ships:
		_order(_u(name), Order.move(box))
	_note("%.0f box %s moved, ships re-routed" % [clock.sim_time, objective_id])


## Each named shooter not already on an attack takes the nearest contact its picture calls hostile
## in the domain, within reach, that it may attack. With `guns_only` it shoots with its gun or not
## at all: in a strait full of dhows a missile that loses its boat finds another.
func _engage(shooters: Array, domain: String, reach_nm: float, accept := Callable(), guns_only := false) -> void:
	for name: String in shooters:
		var u := _u(name)
		if u == null or not u.alive or u.attack_track != null:
			continue
		var weapon := ""
		if guns_only:
			for spec: WeaponSpec in u.weapons:
				if spec.is_gun() and spec.target_types.has(domain) and u.magazine_count(spec.id) > 0:
					weapon = spec.id
					break
			if weapon == "":
				continue
		var best: Track = null
		var best_d := reach_nm
		for t in _hostiles(domain, u):
			if accept.is_valid() and not accept.call(t):
				continue
			var d := u.position.distance_to(t.position)
			if d <= best_d and UnitManager.attack_rejection(u, t, weapon) == "":
				best = t
				best_d = d
		if best != null and _order(u, Order.attack(best, weapon)):
			_note("%.0f %s attacks %s" % [clock.sim_time, name, best.label()])


## A strike by `count` of a type on the nearest acceptable hostile contact, one strike at a time,
## once at least `min_ready` of them are on deck: a salvo is what gets through a cruiser's defence.
func _strike(base: String, type: String, count: int, accept: Callable, min_ready := 1) -> void:
	var b := _u(base)
	if b == null or not b.alive:
		return
	var running = _done.get("strike:" + base)
	if running != null:
		var m: AirMission = sim.air_mission_manager.mission_by_id(int(running))
		if m != null and m.active:
			return
	var targets: Array = []
	for t in _hostiles("surface") + _hostiles("land"):
		if accept.call(t):
			targets.append(t)
	if targets.is_empty():
		return
	targets.sort_custom(func(x: Track, y: Track) -> bool: return b.position.distance_to(x.position) < b.position.distance_to(y.position))
	if sim.air_mission_manager.mission_rejection(b, AirMission.Kind.STRIKE, type, Vector2.INF, targets[0]) != "":
		return
	var ready := 0
	for a in b.stowed_aircraft():
		if a.spec.id == type and AirMissionManager.airframe_fit(a, AirMission.Kind.STRIKE, targets[0]):
			ready += 1
	if ready < min_ready:
		return
	var o := Order.air_mission(AirMission.Kind.STRIKE, type, mini(count, ready), Vector2.INF, 0.0, targets[0])
	if sim.unit_manager.issue_order(b, o):
		var missions := sim.air_mission_manager.active_missions(player)
		_done["strike:" + base] = missions.back().id
	_note("%.0f %s strike on %s: %s" % [clock.sim_time, base, targets[0].label(), o.receipt])


## A ship sent to look at the newest contact report it is not already looking at.
func _look_at_reports(name: String) -> void:
	var u := _u(name)
	if u == null or not u.alive or u.attack_track != null or u.investigation_track != null:
		return
	for t in _reports():
		if _once("looked:" + t.id) and _order(u, Order.investigate(t)):
			_note("%.0f %s investigates report %s" % [clock.sim_time, name, t.id])
			return


func _air(base: String, kind: int, type: String, count: int, station: Vector2, radius := 0.0, target: Track = null, relief := false) -> bool:
	var b := _u(base)
	if b == null or not b.alive:
		return false
	var o := Order.air_mission(kind, type, count, station, radius, target, relief)
	var ok := sim.unit_manager.issue_order(b, o)
	_note("%.0f %s: %s" % [clock.sim_time, base, o.receipt])
	return ok


func _order(u: Unit, o: Order) -> bool:
	if u == null or not u.alive:
		return false
	var ok := sim.unit_manager.issue_order(u, o)
	if not ok and o.receipt != "":
		_note("%.0f %s refused: %s" % [clock.sim_time, u.callsign, o.receipt])
	return ok


## Contacts the plot calls hostile in a domain: the side's networked plot, or what one unit holds,
## which for a submerged submarine off the link is its own sonar picture.
func _hostiles(domain: String, holder: Unit = null) -> Array[Track]:
	var out: Array[Track] = []
	var held: Array = sim.track_manager.tracks_for(holder) if holder != null else sim.track_manager.get_tracks(player)
	for t: Track in held:
		if t.status == Track.Status.ACTIVE and t.identity == "HOSTILE" and t.domain == domain:
			out.append(t)
	return out


## Contact reports on the plot that nothing of ours has seen yet.
func _reports() -> Array[Track]:
	var out: Array[Track] = []
	for t: Track in sim.track_manager.get_tracks(player):
		if t.reported and t.status != Track.Status.LOST:
			out.append(t)
	return out


func _u(callsign: String) -> Unit:
	for u in sim.unit_manager.units:
		if u.callsign == callsign:
			return u
	return null


func _once(key: String) -> bool:
	if _done.has(key):
		return false
	_done[key] = true
	return true


func _note(text: String) -> void:
	if _notes.size() < 60:
		_notes.append(text)


## --trace: launches, impacts, losses and ended attacks as they happen, for reading a trial.
func _trace() -> void:
	sim.mine_manager.mine_struck.connect(func(u: Unit, m: NavalMine) -> void:
		print("[trace] %d %s struck a %s mine in %s, %.0f%% hull left" % [int(clock.sim_time), u.callsign, m.kind, m.field_id, 100.0 * u.health / u.spec.health]))
	sim.mine_manager.mine_cleared.connect(func(m: NavalMine, by: Unit, how: String) -> void:
		print("[trace] %d %s %s a %s mine in %s" % [int(clock.sim_time), by.callsign, how, m.kind, m.field_id]))
	var wm := sim.weapon_manager
	wm.weapon_launched.connect(func(shooter: Unit, spec: WeaponSpec, track: Track, rounds: int) -> void:
		print("[trace] %.0f %s fires %d × %s at %s" % [clock.sim_time, shooter.callsign, rounds, spec.short_name, track.label() if track != null else "?"]))
	wm.weapon_impact.connect(func(faction: String, spec: WeaponSpec, target: Unit, hit: bool) -> void:
		print("[trace] %.0f %s %s %s %s" % [clock.sim_time, faction, spec.short_name, "hits" if hit else "misses", target.callsign]))
	wm.weapon_defeated.connect(func(threat: Weapon, reason: String, by_unit: Unit) -> void:
		print("[trace] %.0f %s round from %s defeated (%s) by %s" % [clock.sim_time, threat.spec.short_name, threat.shooter.callsign if threat.shooter != null else "?", reason, by_unit.callsign if by_unit != null else "?"]))
	wm.weapon_resolved.connect(func(w: Weapon) -> void:
		if not w.spec.is_interceptor():
			print("[trace] %.0f %s from %s ended: %s" % [clock.sim_time, w.spec.short_name, w.shooter.callsign if w.shooter != null else "?", w.dead_reason]))
	wm.unit_destroyed.connect(func(u: Unit, killer: String) -> void:
		print("[trace] %.0f %s destroyed by %s" % [clock.sim_time, u.callsign, killer]))
	sim.aviation_manager.aircraft_lost.connect(func(a: Unit, reason: String) -> void:
		print("[trace] %.0f %s lost: %s" % [clock.sim_time, a.callsign, reason]))
	sim.unit_manager.attack_ended.connect(func(u: Unit, t: Track, reason: String) -> void:
		print("[trace] %.0f %s attack on %s ended: %s" % [clock.sim_time, u.callsign, t.label() if t != null else "?", reason]))
	sim.director.message.connect(func(text: String, _position: Vector2) -> void: print("[trace] %.0f radio: %s" % [clock.sim_time, text]))


## What each side lost, by name for ships and by count for aircraft. The player's own side is
## known; the other side's losses are the referee's, reported after the trial like a debrief.
func _losses() -> Dictionary:
	var out := {}
	for u in sim.unit_manager.units:
		if u.alive or u.departed:
			continue
		var side: Dictionary = out.get(u.faction, {"ships": [], "aircraft": 0})
		if u.is_aircraft():
			side["aircraft"] = int(side["aircraft"]) + 1
		else:
			(side["ships"] as Array).append(u.callsign)
		out[u.faction] = side
	return out
