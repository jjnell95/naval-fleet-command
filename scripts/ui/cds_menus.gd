class_name CdsMenus
extends Node
## Right-click menus for the command screen, in the manner of the late-1990s fleet-command games:
## the Orders menu on your own platform, Engage With on a contact, the route menu on a waypoint,
## and the CDS menu (symbols, overlays, boards, screens) with nothing hooked.
##
## The menu content is data: `orders_items`, `engage_items`, `waypoint_items` and `cds_items`
## return item dictionaries, which keeps the wording and the enabled/disabled rules testable
## without opening a window. `open` turns them into PopupMenus, and a chosen item's `action`
## dictionary goes back to Main through `action_chosen`, which is where orders are actually issued.
##
## Item: {text, action?, children?, disabled?, tooltip?, checked? (-1 none, 0 off, 1 on), separator?}
## Action kinds: order, unit_orders, formation, engage, attack, investigate, palette, hook,
## waypoint_delete, layer, symbols, board, inspect, group_attack.

signal action_chosen(action: Dictionary)
## The menu went away, chosen from or dismissed.
signal menu_closed

const SPEEDS_KN := [5.0, 10.0, 15.0, 20.0, 25.0]
const DEPTHS := [["Surface", 0.0], ["Periscope", 18.0], ["Shallow", 60.0], ["Patrol", -1.0], ["Deep", 200.0], ["Under the layer", -2.0]]
const ALTITUDES := [["Low", 150.0], ["Cruise", -1.0], ["High", -2.0]]

## The skin the menus wear. Popups are windows, and a plain Node parent breaks theme inheritance,
## so Main hands its theme over explicitly.
var theme_source: Theme
var _root: PopupMenu
var _actions: Dictionary = {}  # popup instance id -> {item id -> action}


# --- Menu content -------------------------------------------------------------------------

static func sep() -> Dictionary:
	return {"separator": true}


static func item(text: String, action: Dictionary, disabled := false, tooltip := "", checked := -1) -> Dictionary:
	return {"text": text, "action": action, "disabled": disabled, "tooltip": tooltip, "checked": checked}


static func submenu(text: String, children: Array, disabled := false, tooltip := "") -> Dictionary:
	return {"text": text, "children": children, "disabled": disabled or children.is_empty(), "tooltip": tooltip}


static func symbol_stack_items(symbols: Array, map: TacticalMap, additive: bool) -> Array:
	var items: Array = [{"text": "Choose chart symbol", "disabled": true}, sep()]
	for symbol: RefCounted in symbols:
		var number := map.track_number_text(symbol)
		var label := ""
		var checked := -1
		if symbol is Unit:
			var u := symbol as Unit
			label = "%s   %s  ·  Own %s" % [number, u.callsign, u.spec.short_name]
			checked = 1 if map.selected.has(u) else 0
		else:
			var t := symbol as Track
			var description := t.description()
			label = "%s   %s" % [number if number != "" else t.id, description if description != "" else "Contact"]
			if t.identity != "UNKNOWN" or description != "UNKNOWN CONTACT":
				label += "  ·  " + t.identity.capitalize()
			checked = 1 if t == map.inspection_track() else -1
		items.append(item(label, {"kind": "choose_symbol", "symbol": symbol, "additive": additive}, false, "", checked))
	return items


## These entries apply to one named flight, even when the chart still
## has an entire group hooked. Record both the event and existing watch
## so a stale popup cannot silently arm a different phase or flight.
static func flight_items(a: Unit, side: String, watch: FlightPause, ended: bool) -> Array:
	var entry := FlightSchedule.event_for(a, side)
	if entry == null:
		return []
	var result := [item("Flight schedule · " + entry.flight_name(), {"kind": "show_flight", "flight": a}, false, "Find this flight in F3. Keep the current chart selection.")]
	var event := FlightPause.action_for(a, side)
	if event != "" and not ended:
		var label := FlightPause.button_text(event)
		var hint := "One flight pause at a time. The interval timer is independent."
		if watch.aircraft == a:
			label = "Clear flight pause"
		elif watch.armed():
			hint = "Replace the watch on " + watch.caption()
			label = "Move pause here · " + label
		result.append(item(label + " · " + entry.flight_name(), {"kind": "flight_pause", "flight": a, "event": event, "previous": watch.aircraft, "previous_event": watch.event}, false, hint))
	result.append(sep())
	return result


## A quick launch never silently changes crews. The action keeps the
## quotation shown when the menu opened and Main rechecks it on selection.
static func rescue_items(ship: Unit, side: String, air: AirMissionManager) -> Array:
	# Keep a large fleet's menu within the shortest command screen.
	var options := RescueFlight.options(ship, side, air, 5)
	if options == null:
		return []
	if options.waiting == 0:
		return [item("Rescue · all pickups assigned", {}, true), sep()]
	if options.flights.is_empty():
		var why := options.refusal if options.refusal != "" else "No other friendly base has a ready rescue helicopter or tiltrotor."
		return [item("Rescue · %d waiting · no flight ready" % options.waiting, {}, true, why), sep()]
	var items: Array = []
	for flight: RescueFlight in options.flights:
		var a := flight.aircraft
		var minutes := ceili(flight.eta_s / 60.0)
		var label := "Rescue %s · %s (%s) · ~%d min" % [RescueFlight.passengers(flight.party), a.callsign, a.spec.short_name, minutes]
		var hint := "Launch from %s to pick up %s on %s. The estimate includes the flight home." % [a.home.callsign, RescueFlight.passengers(flight.party), ship.callsign]
		items.append(item(label, {"kind": "rescue_now", "base": a.home, "ship": ship, "flight": a, "party": flight.party}, false, hint))
	var first: Dictionary = items.pop_front()
	var plan: Dictionary = first.action.duplicate()
	plan.kind = "plan_rescue"
	if not items.is_empty():
		items.append(sep())
	items.append(item("Plan rescue in F3...", plan, false, "Review the quickest flight or choose a different base."))
	return [first, submenu("Rescue options · %d waiting" % options.waiting, items), sep()]


static func order_action(o: Order) -> Dictionary:
	return {"kind": "order", "order": o}


## The dock and the Orders menu offer the same drop, even when only part of a flight can do it.
static func buoy_item(units: Array) -> Dictionary:
	var reason := ""
	for u: Unit in units:
		if not u.is_aircraft() or (u.spec.sonobuoy_count <= 0 and u.sonobuoys <= 0):
			continue
		reason = AviationManager.sonobuoy_rejection(u)
		if reason == "":
			return item("Drop sonobuoy", order_action(Order.deploy_sonobuoy()), false,
				"Drop a passive listener here. Cross bearings from separated buoys to estimate a position.")
	return item("Drop sonobuoy", {}, true, reason) if reason != "" else {}


## The Orders menu for the hooked own units. `target` is the hooked contact, if any.
static func orders_items(units: Array, target: Track, controllable: bool, movable: bool, weapon_manager: WeaponManager = null) -> Array:
	var items: Array = []
	var tasks: Array = []
	var navigation: Array = []
	var view: Array = []
	var ships: Array = []
	var aircraft: Array = []
	var diving: Array = []
	var any_radar := false
	var any_sonar := false
	var any_deck := false
	var any_route := false
	for u: Unit in units:
		if u.is_aircraft():
			if u.in_flight():
				aircraft.append(u)
		elif u.spec.max_speed_kn > 0.0:
			ships.append(u)
		if u.spec.max_depth_m > 0.0:
			diving.append(u)
		any_radar = any_radar or u.has_radar()
		any_sonar = any_sonar or u.has_sonar()
		any_deck = any_deck or u.spec.aircraft_capacity > 0 or u.is_aircraft()
		any_route = any_route or not u.waypoints.is_empty()
	var why := "" if controllable else "These platforms are not under your command."
	if target != null and controllable:
		items.append(item("Weapon control...  [Shift+E]", {"kind": "palette", "id": "weapon_control"}))
		items.append(submenu("Engage with", engage_weapon_items(units, target, weapon_manager), false, "Weapons that suit track %s." % DataDisplay.track_number_for_track(target)))
		items.append(item("Cancel queued fire for this contact", order_action(Order.cancel_fire(target)), false, "Refund unfired rounds for this contact and end any standing attack on it. Weapons already away continue."))
	if movable:
		var speeds: Array = []
		if not ships.is_empty():
			speeds.append(item("Stop", order_action(Order.stop())))
			for kn in SPEEDS_KN:
				speeds.append(item("%d knots" % int(kn), order_action(Order.set_speed(kn))))
			speeds.append(item("Flank", order_action(Order.set_speed(999.0))))
		if not aircraft.is_empty():
			if not speeds.is_empty(): speeds.append(sep())
			for profile: String in ["patrol", "transit", "dash"]:
				var pairs: Array = []
				for a: Unit in aircraft:
					pairs.append([a, Order.set_speed(a.spec.flight_speed(profile))])
				speeds.append(item("Aircraft " + profile.capitalize(), {"kind": "unit_orders", "pairs": pairs}, false, "Economical station speed." if profile == "patrol" else ("Cruise to the assigned area." if profile == "transit" else "Maximum speed; higher fuel consumption.")))
		navigation.append(submenu("Speed", speeds))
		navigation.append(item("Course...", {"kind": "board", "board": StatusBoards.BOARD_ORDERS, "tab": 0}, false, "Set an exact course on the orders board."))
	if not aircraft.is_empty():
		var alts: Array = []
		for a in ALTITUDES:
			alts.append(item(a[0], {"kind": "altitude", "metres": a[1]}))
		navigation.append(submenu("Altitude", alts, not controllable, why))
	if not diving.is_empty():
		var depths: Array = []
		var under := -1.0
		var floor_m := -1.0
		for u: Unit in diving:
			var d := Acoustics.below_layer_depth_m(u, true)
			if d > under:
				under = d
				floor_m = Acoustics.bottom_m(u, true)
			elif floor_m < 0.0:
				floor_m = Acoustics.bottom_m(u, true)
		for d in DEPTHS:
			var blocked: bool = d[1] == -2.0 and under < 0.0
			depths.append(item(d[0], {"kind": "depth", "metres": d[1]}, blocked, under_layer_reason(under, floor_m) if d[1] == -2.0 else ""))
		navigation.append(submenu("Depth", depths, not controllable, why))
		var diesel := diving.filter(func(u: Unit) -> bool: return SubmarinePower.fitted(u))
		if not diesel.is_empty():
			var can_raise := diesel.any(func(u: Unit) -> bool: return UnitManager.can_accept_order(u, Order.snorkel(true)))
			var can_secure := diesel.any(func(u: Unit) -> bool: return UnitManager.can_accept_order(u, Order.snorkel(false)))
			var why_not: String = SubmarinePower.snorkel_rejection(diesel[0], true)
			navigation.append(item("Snorkel and charge", order_action(Order.snorkel(true)), not controllable or not can_raise, "Come to %d m and charge on the diesels: loud, a radar target, and no faster than %d knots. The crew secures by itself when the charge is complete or the boat has to evade." % [int(SubmarinePower.SNORKEL_DEPTH_M), int(SubmarinePower.SNORKEL_SPEED_KN)] if can_raise else why_not))
			navigation.append(item("Secure snorkel", order_action(Order.snorkel(false)), not controllable or not can_secure, "Lower the mast and go back to the depth the boat came up from."))
		var communicating := diving.filter(func(u: Unit) -> bool: return u.comms_enabled)
		if not communicating.is_empty():
			var windows: Array = [item("Request check-in now", order_action(Order.request_sub_checkin()), false, "Transmit a brief receive-only summons. The boat comes to communication depth before receiving detailed orders.")]
			var waiting: Array = []
			for boat: Unit in communicating:
				for request in SubmarineComms.pending(boat):
					var title := "#%d  %s" % [request.comms_ticket, request.label]
					if communicating.size() > 1:
						title = boat.callsign + " · " + title
					var withdrawal := Order.withdraw_sub_order(request.comms_ticket)
					waiting.append(item(title, {"kind": "unit_orders", "pairs": [[boat, withdrawal]]}, false,
						"Queued at %s. Withdraw this request before delivery." % SubmarineComms.stamp(request.queued_s)))
			if not waiting.is_empty():
				windows.append(submenu("Withdraw pending order", waiting))
			for seconds: float in SubmarineComms.INTERVALS:
				var label := "On demand" if seconds == 0.0 else "Every %d hour%s" % [int(seconds / 3600.0), "" if seconds == 3600.0 else "s"]
				windows.append(item(label, order_action(Order.set_sub_comms_interval(seconds)), false, "New intervals are delivered at the next communication window. The existing task continues while deep.", _all(communicating, func(u: Unit) -> bool: return u.comms_interval_s == seconds)))
			navigation.append(submenu("Communications", windows, not controllable, "Full reports and orders at 150 ft / 46 m or shallower: a Classic gameplay abstraction."))
	var sensors: Array = []
	if any_radar:
		sensors.append(item("Radar on", order_action(Order.activate_radar())))
		sensors.append(item("Radar off", order_action(Order.silence_radar())))
	if any_sonar:
		sensors.append(item("Sonar passive", order_action(Order.passive_sonar())))
		sensors.append(item("Sonar active", order_action(Order.active_sonar())))
	var aimed := units.filter(func(u: Unit) -> bool: return u.jam_track != null)
	if not aimed.is_empty():
		sensors.append(item("Jam every radar in reach", {"kind": "unit_orders", "pairs": aimed.map(func(u: Unit) -> Array: return [u, Order.jam()])}, false, "Stop aiming at one contact and cover all of them, less deeply."))
	var dip_units := units.filter(func(u: Unit) -> bool: return DippingSonar.capable(u))
	if not dip_units.is_empty():
		var can_deploy := dip_units.any(func(u: Unit) -> bool: return DippingSonar.rejection(u) == "")
		var can_recover := dip_units.any(func(u: Unit) -> bool: return UnitManager.can_accept_order(u, Order.recover_dipping_sonar()))
		sensors.append(item("Deploy dipping sonar", order_action(Order.deploy_dipping_sonar()), not can_deploy, "Hover, lower the array, then listen. New navigation orders raise it first." if can_deploy else DippingSonar.rejection(dip_units[0])))
		sensors.append(item("Raise dipping sonar", order_action(Order.recover_dipping_sonar()), not can_recover, "Raise the array, then resume the current route or station."))
	var array_units := units.filter(func(u: Unit) -> bool: return TowedArray.capable(u))
	if not array_units.is_empty():
		var search_ready := array_units.any(func(u: Unit) -> bool: return TowedArray.rejection(u, true) == "")
		var recover_ready := array_units.any(func(u: Unit) -> bool: return UnitManager.can_accept_order(u, Order.recover_towed_array()))
		sensors.append(item("ASW search", order_action(Order.asw_search()), not search_ready, "Stream the towed array and slow to listen while keeping this route."))
		sensors.append(item("Recover towed array", order_action(Order.recover_towed_array()), not recover_ready, "Recover the array before resuming the latest navigation order."))
	var buoy := buoy_item(units)
	if not buoy.is_empty():
		sensors.append(buoy)
	if not sensors.is_empty():
		items.append(submenu("Sensors", sensors, not controllable, why))
	items.append(submenu("EMCON", [
		item("Radiate", order_action(Order.set_emcon(false)), false, "", _all(units, func(u: Unit) -> bool: return u.emcon == Unit.Emcon.FREE)),
		item("Silent", order_action(Order.set_emcon(true)), false, "", _all(units, func(u: Unit) -> bool: return u.emcon == Unit.Emcon.SILENT)),
	], not controllable, why))
	items.append(submenu("Weapons state", [
		item("Free", order_action(Order.set_roe(Unit.Roe.FREE)), false, "", _all(units, func(u: Unit) -> bool: return u.roe == Unit.Roe.FREE)),
		item("Tight", order_action(Order.set_roe(Unit.Roe.TIGHT)), false, "", _all(units, func(u: Unit) -> bool: return u.roe == Unit.Roe.TIGHT)),
		item("Hold", order_action(Order.set_roe(Unit.Roe.HOLD)), false, "", _all(units, func(u: Unit) -> bool: return u.roe == Unit.Roe.HOLD)),
	], not controllable, why))
	items.append(submenu("Defence", defence_items(units, movable), not controllable, why))
	var hulls := units.filter(func(u: Unit) -> bool: return u.alive and u.needs_sea_room())
	if not hulls.is_empty():
		var repairs: Array = []
		var common := Unit.DECK_COMPONENTS if _all(hulls, func(u: Unit) -> bool: return u.spec.aircraft_capacity > 0) else Unit.COMPONENTS
		for priority: String in ["balanced"] + common:
			var tip := "Repair damaged systems together." if priority == "balanced" else "Repair %s first, then resume work on the other systems." % priority.replace("_", " ")
			if hulls.size() == 1:
				var ship: Unit = hulls[0]
				if SubmarineComms.connected(ship):
					tip += " " + Damage.repair_forecast(ship, priority)
				else:
					tip += " Awaiting the next damage report."
			repairs.append(item(priority.capitalize(), order_action(Order.set_repair_priority(priority)), false, tip,
				_all(hulls, func(u: Unit) -> bool: return u.repair_priority == priority)))
		items.append(submenu("Repair priority", repairs, not controllable, "Crews contain fire and flooding before repairing systems. At-sea repairs can restore a system to 85%."))
	if movable:
		tasks.append(item("Plot route  [W]", {"kind": "palette", "id": "plot_move"}))
		tasks.append(item("Assign patrol area  [Shift+W]", {"kind": "palette", "id": "plot_patrol"}, false, "Click two corners; repeat the circuit until retasked or returning for fuel."))
	var hunters := units.filter(func(u: Unit) -> bool: return MineManager.capable(u))
	if movable and not hunters.is_empty():
		tasks.append(item("Clear mines in an area", {"kind": "palette", "id": "plot_clearance"}, false, "Click two corners. Lanes are laid across the box and shared among the hooked mine countermeasures platforms."))
	var stationed := units.filter(func(u: Unit) -> bool: return u.has_station())
	if movable and not stationed.is_empty():
		var can_return := stationed.filter(func(u: Unit) -> bool: return UnitManager.station_rejection(u) == "")
		var reason := "" if not can_return.is_empty() else UnitManager.station_rejection(stationed[0])
		tasks.append(item("Return to station  [S]", order_action(Order.return_to_station()), can_return.is_empty(), reason if reason != "" else "Resume the patrol, screen or air station an investigation, attack or refuelling interrupted."))
	if not aircraft.is_empty():
		var homeward := aircraft.filter(func(a: Unit) -> bool: return a.airborne() and not a.returning)
		tasks.append(item("Return to deck  [L]", order_action(Order.return_to_base()), homeward.is_empty() or not controllable, "Land at home, or the nearest deck that can take it." if not homeward.is_empty() else "Already returning"))
	if any_deck:
		tasks.append(item("Flight deck...", {"kind": "palette", "id": "air_operations"}, false, "Launch aircraft, or choose where an aircraft lands."))
		var alert_decks := units.filter(func(u: Unit) -> bool: return not u.is_aircraft() and AirMissionManager.alert_fighter_type(u) != "")
		if not alert_decks.is_empty():
			var alerts: Array = []
			for count in [0, 2, 4]:
				alerts.append(item("Off" if count == 0 else "%d fighters" % count, order_action(Order.set_ready_alert(count)), false, "Stand the alert down." if count == 0 else "Hold fighters on deck alert; the deck scrambles them into a CAP toward a hostile raid when one appears.", _all(alert_decks, func(u: Unit) -> bool: return u.ready_alert == count)))
			tasks.append(submenu("Ready alert", alerts, not controllable, why))
	if ships.size() >= 2:
		var forms: Array = []
		for pattern in ["aaw_screen", "asw_screen", "transit", "screen", "column", "abreast"]:
			forms.append(item({"aaw_screen": "Air defence screen", "asw_screen": "ASW screen", "transit": "Transit formation"}.get(pattern, pattern.capitalize()), {"kind": "formation", "pattern": pattern}))
		forms.append(item("Break", order_action(Order.break_formation())))
		tasks.append(submenu("Formation", forms, not controllable, why))
	elif ships.size() == 1 and (ships[0] as Unit).in_formation():
		tasks.append(item("Break formation", order_action(Order.break_formation()), not controllable, why))
	elif ships.size() == 1 and (ships[0] as Unit).station_kind == "formation":
		var rejoin_why := UnitManager.station_rejection(ships[0]) if controllable else why
		tasks.append(item("Rejoin formation", order_action(Order.return_to_station()), rejoin_why != "", rejoin_why if rejoin_why != "" else "Take up the formation station again."))
	if movable:
		navigation.append(submenu("Auto-return to station", [
			item("On", order_action(Order.set_auto_return(true)), false, "Go back to station once an identification, interception or attack ends. A newer order always stands.", _all(units, func(u: Unit) -> bool: return u.auto_return)),
			item("Off", order_action(Order.set_auto_return(false)), false, "Hold where the task ends until ordered back with S.", _all(units, func(u: Unit) -> bool: return not u.auto_return)),
		], not controllable, why))
	if any_route:
		navigation.append(item("Clear route", order_action(Order.clear_waypoints()), not controllable, why))
	view.append(item("Follow  [F]", {"kind": "palette", "id": "follow_selection"}))
	view.append(item("Centre  [C]", {"kind": "palette", "id": "focus_selection"}))
	if units.size() == 1:
		view.append(item("Reference  [F7]", {"kind": "inspect", "id": (units[0] as Unit).spec.id}))
	view.append(item("Status boards  [A]", {"kind": "board", "board": StatusBoards.BOARD_ORDERS}))
	view.append(item("Fleet operations  [J]", {"kind": "palette", "id": "fleet_operations"}))
	if units.is_empty():
		return [item("Hook a platform to give orders", {}, true), view[-2], view[-1]]
	if not tasks.is_empty():
		tasks.append(sep())
	if not navigation.is_empty():
		tasks.append(submenu("Navigation", navigation))
	tasks.append_array(items)
	tasks.append(sep())
	tasks.append(submenu("View & status", view))
	return tasks


## Defence actions sit beside navigation and attack in the own-platform menu. Mixed settings
## leave every policy unmarked instead of claiming that the first selected ship speaks for all.
static func defence_items(units: Array, movable: bool) -> Array:
	var items: Array = []
	for entry in [["radar", "Chaff / RF  [D]"], ["infrared", "Flares / IR"], ["acoustic", "Acoustic decoy"]]:
		var ready := 0
		for u: Unit in units:
			if DefensiveResponse.can_deploy(u, entry[0]):
				ready += 1
		items.append(item(entry[1], order_action(Order.deploy_countermeasures(entry[0])), ready == 0,
			"%d of %d platforms ready. One pack per eligible platform; 20 s active, 25 s between deployments." % [ready, units.size()]))
	var evading := units.any(func(u: Unit) -> bool: return u.evasion_remaining_s > 0.0)
	items.append(item("Evade  [V]", order_action(Order.evade()), not movable, "Requires a detected inbound weapon and room to turn; the route resumes after the maneuver."))
	items.append(item("Run away", order_action(Order.evade("away")), not movable, "Turn away from a detected inbound weapon; the route resumes after the maneuver."))
	items.append(item("Resume plan", order_action(Order.resume_plan()), not evading, "End temporary evasion and resume the existing route or formation."))
	var policies: Array = []
	for policy: String in ["conserve", "balanced", "saturation"]:
		policies.append(item(policy.capitalize(), order_action(Order.set_defence_policy(policy)), false, "", _all(units, func(u: Unit) -> bool: return u.defence_policy == policy)))
	items.append(submenu("Interceptor policy", policies))
	items.append(submenu("Countermeasures", [
		item("Automatic", order_action(Order.set_auto_countermeasures(true)), false, "", _all(units, func(u: Unit) -> bool: return u.auto_countermeasures)),
		item("Manual", order_action(Order.set_auto_countermeasures(false)), false, "", _all(units, func(u: Unit) -> bool: return not u.auto_countermeasures)),
	]))
	var why := ""
	for u: Unit in units:
		why = AirDefence.intercept_rejection(u)
		if why == "":
			break
	items.append(item("Engage inbound weapons  [X]", order_action(Order.intercept()), why != "",
		why if why != "" else "Fire interceptors at every inbound round the hooked ships hold. With manual missile defence, the SAMs fire only on this order."))
	return items


## A detected inbound weapon under the cursor: intercept it with the hooked ships, or turn away.
static func weapon_items(r: ThreatReport, units: Array, controllable: bool, movable: bool) -> Array:
	# With no missile-defence ship hooked the order is the force's, and Main sends it there.
	var hooked := units.any(func(u: Unit) -> bool: return carries_interceptors(u))
	var why := ""
	if hooked:
		why = "Hook your ships first" if not controllable else "No hooked ship can engage it"
		for u: Unit in units:
			if controllable and AirDefence.intercept_rejection(u) == "":
				why = ""
				break
	return [
		{"text": "Inbound %s  %s (%s)" % [r.tag(), r.label(), ThreatText.status_word(r)], "disabled": true},
		item("Engage with interceptors  [X]", order_action(Order.intercept_report(r)), why != "", why if why != "" else ("Fire interceptors at this round from the hooked ships, within their channels and magazines." if hooked else "No missile-defence ship is hooked: every ship of the force that holds this round engages it.")),
		item("Evade  [V]", order_action(Order.evade()), not movable, "Turn the hooked ships to open the round's approach; the route resumes after."),
		item("Defence commands", {"kind": "palette", "id": "open_defence"}, not controllable),
	]


## A ship the intercept order is meant for: one that carries anti-missile weapons, loaded or not.
static func carries_interceptors(u: Unit) -> bool:
	if u == null or not u.is_engageable():
		return false
	for spec: WeaponSpec in u.weapons:
		if spec.is_interceptor() and (spec.target_types.has("missile") or spec.target_types.has("ballistic")):
			return true
	return false


## The gameplay options, as a menu: the two presets and the options one at a time. Shared by the
## command bar's chip and the CDS menu. `state["options"]` is the GameOptions in effect (Main's
## _cds_state); voice and ambient are checked as heard, like the Sound submenu.
static func options_items(state: Dictionary) -> Array:
	var o: GameOptions = state["options"] if state.get("options") is GameOptions else GameOptions.normal(bool(state.get("voice", false)), bool(state.get("ambient", true)))
	var preset := o.preset()
	var items: Array = [
		item("Normal", {"kind": "palette", "id": "preset_normal"}, false, GameOptions.preset_description(GameOptions.NORMAL) + ".", 1 if preset == GameOptions.NORMAL else 0),
		item("Classic", {"kind": "palette", "id": "preset_classic"}, false, GameOptions.preset_description(GameOptions.CLASSIC) + ".", 1 if preset == GameOptions.CLASSIC else 0),
		sep(),
	]
	for key: String in GameOptions.OPTION_KEYS:
		if key == "":
			items.append(sep())
			continue
		var sound := key in ["voice", "ambient"]
		var on := bool(state.get(key, o.option_on(key))) if sound else o.option_on(key)
		items.append(item(GameOptions.option_text(key), {"kind": "palette", "id": key if sound else "option_" + key}, false, GameOptions.option_tooltip(key), 1 if on else 0))
	items.append(sep())
	items.append(item("Classic keys", {"kind": "palette", "id": "classic_keys"}, false, "P pauses, T steps the time scale, Tab hooks the next platform, B sends aircraft home, Shift+C sets emission control, Shift+1 to 3 and 7 to 9 set speed and height, Ctrl+click zooms. H lists them.", 1 if bool(state.get("classic_keys", false)) else 0))
	items.append(sep())
	var quality: Array = []
	for mode: String in ObserverQuality.LABELS:
		var checked := 1 if state.get("observer_quality", ObserverQuality.AUTO) == mode else 0
		quality.append(item(ObserverQuality.LABELS[mode], {"kind": "palette", "id": ObserverQuality.ACTION_PREFIX + mode}, false, ObserverQuality.HINTS[mode], checked))
	items.append(submenu("3D quality", quality))
	for percent: int in InterfaceScale.PERCENTAGES:
		items.append(item("Interface size: %d%%" % percent, {"kind": "palette", "id": "ui_scale_%d" % percent}, false, "Scale text, chart labels and controls together.", 1 if InterfaceScale.percent == percent else 0))
	return items


## The orders board's wording for the under-the-layer preset, so the menu and the board agree.
static func under_layer_reason(under_m: float, floor_m: float) -> String:
	if under_m >= 0.0:
		return "Run at %d m, under the %d m layer." % [int(under_m), int(Acoustics.layer_depth_m())]
	if Acoustics.layer_depth_m() <= 0.0:
		return "No layer in this water: it is mixed from the surface down."
	return "The %d m layer is below what this boat can reach here (floor %s)." % [int(Acoustics.layer_depth_m()), Bathymetry.format_depth(floor_m)]


## 1 when every unit passes, 0 otherwise; used for the check marks on state submenus.
static func _all(units: Array, test: Callable) -> int:
	if units.is_empty():
		return -1
	for u: Unit in units:
		if not test.call(u):
			return 0
	return 1


## Weapons the hooked units carry that suit the target, each with its rounds and a salvo choice.
static func engage_weapon_items(units: Array, target: Track, weapon_manager: WeaponManager = null) -> Array:
	var items: Array = []
	var seen := {}
	for u: Unit in units:
		for spec: WeaponSpec in u.weapons_for_track(target):
			if seen.has(spec.id):
				continue
			seen[spec.id] = true
			var rounds := 0
			var ready := false
			var reason := ""
			for v: Unit in units:
				if v.get_weapon(spec.id) == null:
					continue
				rounds += v.magazine_count(spec.id)
				var check := weapon_manager.engagement_check(v, spec, target, weapon_manager.now_s) if weapon_manager != null else Combat.check_engagement(v, spec, target)
				if check["ok"]:
					ready = true
				else:
					reason = str(check["reason"])
			var salvos: Array = []
			var sizes := [1, spec.salvo_default, spec.salvo_default * 2]
			var added := {}
			for n: int in sizes:
				n = maxi(n, 1)
				if added.has(n):
					continue
				added[n] = true
				salvos.append(item("%d round%s%s%s" % [n, "" if n == 1 else "s", " per platform" if units.size() > 1 else "", "  (default)" if n == spec.salvo_default else ""],
					{"kind": "engage", "weapon": spec.id, "rounds": n, "track": target}, false,
					"Each eligible selected platform fires up to %d available rounds. Queued rounds are already reserved." % n))
			var entry := submenu("%s - %d" % [spec.display_name, rounds], salvos, not ready, "" if ready else reason.capitalize())
			items.append(entry)
	return items


## A routine engagement is one visible choice. Use the same envelope, guidance and channel
## checks as the firing board; issue ordinary finite orders to only the ready selected shooters.
## Detailed weapon/salvo choices remain in Engage with and the firing board.
static func quick_engage_item(units: Array, target: Track, weapon_manager: WeaponManager = null) -> Dictionary:
	if units.is_empty():
		return item("Select a platform to engage", {}, true)
	if target == null:
		return item("Select a contact to engage", {}, true)
	var weapons: Array[WeaponSpec] = []
	var seen := {}
	for u: Unit in units:
		for spec: WeaponSpec in u.weapons:
			if Combat.suits_track(spec, target) and not seen.has(spec.id):
				weapons.append(spec)
				seen[spec.id] = true
	weapons.sort_custom(func(a: WeaponSpec, b: WeaponSpec) -> bool:
		if a.is_gun() != b.is_gun():
			return b.is_gun()
		if not is_equal_approx(a.max_range_nm, b.max_range_nm):
			return a.max_range_nm > b.max_range_nm
		return a.id < b.id)
	var reason := "Identify contact first" if target.domain == "" else "No suitable weapon aboard"
	var have_reason := false
	for spec: WeaponSpec in weapons:
		var pairs: Array = []
		var total := 0
		var details := PackedStringArray()
		for u: Unit in units:
			if u.get_weapon(spec.id) == null:
				continue
			var check := weapon_manager.engagement_check(u, spec, target, weapon_manager.now_s) if weapon_manager != null else Combat.check_engagement(u, spec, target)
			if not bool(check["ok"]):
				if not have_reason:
					reason = str(check["reason"]).capitalize()
					have_reason = true
				continue
			var rounds := mini(maxi(spec.salvo_default, 1), u.magazine_count(spec.id))
			pairs.append([u, Order.engage(target, spec.id, rounds)])
			total += rounds
			details.append("%s: %d round%s" % [u.callsign, rounds, "" if rounds == 1 else "s"])
		if not pairs.is_empty():
			var label := "Fire %d × %s" % [total, spec.compact_name()]
			if units.size() > 1:
				label += " from %d platform%s" % [pairs.size(), "" if pairs.size() == 1 else "s"]
			return item(label, {"kind": "unit_orders", "pairs": pairs}, false,
				"Track %s. %s. Other weapons and quantities: Engage with." % [DataDisplay.track_number_for_track(target), "; ".join(details)])
	return item("Cannot engage: " + reason, {}, true, reason)


## Several armed platforms hooked: one round budget they share on this contact. It opens the firing
## board set for the group, so the allocation can be read before it is committed. N is one ordinary
## salvo from each platform that can fire now. Empty with fewer than two armed platforms hooked.
static func group_attack_item(units: Array, target: Track, weapon_manager: WeaponManager = null) -> Dictionary:
	var shooters := units.filter(func(u: Unit) -> bool: return u.is_engageable() and not u.weapons.is_empty())
	if shooters.size() < 2 or target == null:
		return {}
	var rounds := GroupAttackManager.default_budget(shooters, target, weapon_manager)
	if rounds <= 0:
		return item("Group attack...", {}, true, "No hooked platform holds a solution on track %s" % DataDisplay.track_number_for_track(target))
	return item("Group attack (%d rounds)..." % rounds, {"kind": "group_attack", "track": target, "budget": rounds}, false,
		"Share %d rounds between the %d hooked platforms: each goes to the shooter that can put it on track %s first, and the group assesses each volley before it spends more." % [rounds, shooters.size(), DataDisplay.track_number_for_track(target)])


## The standing attack, the classic display's one-click engagement: the hooked platforms close
## to range, choose the weapon and keep firing. Greyed with the reason when none of them can.
static func attack_item(units: Array, target: Track) -> Dictionary:
	var number := DataDisplay.track_number_for_track(target)
	var reason := ""
	var able := 0
	for u: Unit in units:
		var rejection := UnitManager.attack_rejection(u, target)
		if rejection == "":
			able += 1
		elif reason == "":
			reason = rejection
	if able == 0:
		return item("Attack track %s" % number, {}, true, reason if reason != "" else "Select a platform to attack with")
	var who := "" if units.size() == 1 else " with %d of %d platforms" % [able, units.size()]
	return item("Attack track %s%s" % [number, who], {"kind": "attack", "track": target}, false,
		"Close to weapon range, fire the best weapon aboard and keep firing until the contact is destroyed or lost. A bare right-click on a hostile does the same.")


## Attack with a chosen weapon: the same standing task, holding that weapon's envelope.
static func attack_with_items(units: Array, target: Track) -> Array:
	var items: Array = []
	var seen := {}
	for u: Unit in units:
		for spec: WeaponSpec in u.weapons_for_track(target):
			if seen.has(spec.id):
				continue
			seen[spec.id] = true
			var able := 0
			var reason := ""
			for v: Unit in units:
				if v.get_weapon(spec.id) == null:
					continue
				var rejection := UnitManager.attack_rejection(v, target, spec.id)
				if rejection == "":
					able += 1
				elif reason == "":
					reason = rejection
			items.append(item(spec.display_name, {"kind": "attack", "track": target, "weapon": spec.id}, able == 0, reason if able == 0 else "Close inside %s range and keep firing it until the contact is destroyed or lost." % spec.compact_name()))
	return items


## Right-click on a contact.
## One-click air tasking at a contact, from whichever of the side's decks can fly it nearest:
## fighters to intercept a hostile aircraft, a strike on a hostile ship or installation, a look at
## an unidentified contact. Each item names the deck, the type and the number before it is chosen.
static func air_contact_items(air: AirMissionManager, faction: String, target: Track) -> Array:
	var items: Array = []
	if air == null or target == null or target.status == Track.Status.LOST or target.identity in ["NEUTRAL", "FRIENDLY"]:
		return items
	var wants: Array = []
	if target.identity == "HOSTILE" and target.domain == "air":
		wants.append([AirMission.Kind.CAP, "Intercept with fighters", "The fighters go for the contact at dash speed, fire on it under your rules of engagement and come home."])
	if target.identity == "HOSTILE" and target.domain in ["surface", "land"]:
		wants.append([AirMission.Kind.STRIKE, "Air strike now", "Launch strike aircraft at the held contact now, without opening Air Operations."])
	if target.identity == "UNKNOWN" or target.classification < Track.Classification.CLASS_KNOWN:
		wants.append([AirMission.Kind.RECON, "Send aircraft to identify", "A reconnaissance aircraft looks at the contact and reports what it is. It never fires."])
	for w: Array in wants:
		var kind: int = w[0]
		var base := air.quick_deck(faction, kind, target.position, target)
		if base == null:
			items.append(item(str(w[1]), {}, true, "No deck has %s aircraft ready that can reach it" % AirMission.KIND_NAMES[kind]))
			continue
		var order := air.quick_order(base, kind, target.position, target)
		if order == null:
			continue
		var spec := DataDB.platform(order.aircraft_id)
		items.append(item("%s: %d × %s from %s" % [w[1], order.aircraft_count, spec.short_name if spec != null else order.aircraft_id, base.callsign.get_slice(" (", 0)], {"kind": "quick_air_now", "base": base, "order": order}, false, str(w[2])))
	return items


## A deck's quick tasking: pick a point on the chart and the mission flies with sensible defaults.
static func air_deck_items(air: AirMissionManager, decks: Array) -> Array:
	var items: Array = []
	if air == null or decks.is_empty():
		return items
	var base: Unit = decks[0]
	var tasks: Array = []
	for row: Array in [[AirMission.Kind.CAP, "CAP over a point…"], [AirMission.Kind.RECON, "Search an area…"], [AirMission.Kind.ASW, "ASW search…"]]:
		var kind: int = row[0]
		var pid := air.quick_type(base, kind)
		if pid == "":
			tasks.append(item(str(row[1]), {}, true, "No %s aircraft ready on %s" % [AirMission.KIND_NAMES[kind], base.callsign]))
			continue
		var count := mini(int(AirMissionManager.QUICK_COUNT[kind]), air.available_for(base, pid, kind))
		tasks.append(item("%s  %d × %s" % [row[1], count, DataDB.platform(pid).short_name], {"kind": "quick_air_pick", "base": base, "mission": kind}, false, "Click the chart once: the deck launches and the aircraft hold that station, with relief." if kind != AirMission.Kind.RECON else "Click the chart once: the deck launches and searches there."))
	var flying := base.embarked.filter(func(a: Unit) -> bool: return a.alive and a.airborne()).size()
	tasks.append(sep())
	tasks.append(item("Recall all aircraft (%d airborne)" % flying, {"kind": "recall_air", "base": base}, flying == 0, "Cancel this deck's missions and bring every airframe home."))
	items.append(submenu("Air tasking", tasks, false, "Launch a mission with one click on the chart."))
	return items


static func engage_items(units: Array, target: Track, controllable: bool, weapon_manager: WeaponManager = null) -> Array:
	var items: Array = []
	var number := DataDisplay.track_number_for_track(target)
	# A class or a ship's name is a proper name and is shown as the plot holds it ("MV Merchant",
	# "Tu-22M3"); only the generic wording of an unclassified contact is set in title case.
	var named := target.classification >= Track.Classification.CLASS_KNOWN
	items.append({"text": "Track %s  %s" % [number, target.description() if named else target.description().capitalize()], "disabled": true})
	if controllable and not units.is_empty():
		# A hostile still leads with Attack, even before its exact class is established.
		if target.identity == "HOSTILE":
			items.append(attack_item(units, target))
		# A class from an emitter or a sound is not an identity: while the contact is still UNKNOWN
		# the first thing to do with it is go and look, whatever the library made of it. A hostile
		# of no known class is worth the same look.
		if target.identity_open() or target.classification < Track.Classification.CLASS_KNOWN:
			var can_investigate := false
			var reason := ""
			for u: Unit in units:
				var rejection := UnitManager.investigation_rejection(u, target)
				can_investigate = can_investigate or rejection == ""
				if reason == "" and rejection != "":
					reason = rejection
			items.append(item("Identify contact", {"kind": "investigate", "track": target}, not can_investigate,
				"Close the held contact to visual range and report what and whose it is. Weapons remain under your control. A bare right-click on an unknown does the same." if can_investigate else reason))
		if target.identity != "HOSTILE":
			items.append(attack_item(units, target))
		var jammers := units.filter(func(u: Unit) -> bool: return u.has_jammer())
		if not jammers.is_empty():
			var ready := jammers.filter(func(u: Unit) -> bool: return UnitManager.jam_rejection(u, target) == "")
			items.append(item("Jam this radar", {"kind": "unit_orders", "pairs": ready.map(func(u: Unit) -> Array: return [u, Order.jam(target)])}, ready.is_empty(),
				"Put all the jamming into this one radar and its missile guidance. Every other radar is left clear. The jammer transmits and can be heard." if not ready.is_empty() else UnitManager.jam_rejection(jammers[0], target),
				1 if jammers.all(func(u: Unit) -> bool: return u.jam_track == target) else -1))
		var weapon_choices: Array = []
		var with_weapons := attack_with_items(units, target)
		if not with_weapons.is_empty():
			weapon_choices.append(submenu("Attack with", with_weapons, false, "The standing attack, holding a chosen weapon's envelope."))
		var quick := quick_engage_item(units, target, weapon_manager)
		if not bool(quick.get("disabled", false)):
			items.append(quick)
		else:
			weapon_choices.append(quick)
		var group := group_attack_item(units, target, weapon_manager)
		if not group.is_empty():
			items.append(group)
		weapon_choices.append(item("Weapon control...  [Shift+E]", {"kind": "palette", "id": "weapon_control"}))
		weapon_choices.append(submenu("Engage with", engage_weapon_items(units, target, weapon_manager), false, "Weapons that suit this contact."))
		weapon_choices.append(item("Cancel queued fire for this contact", order_action(Order.cancel_fire(target)), false, "Refund unfired rounds for this contact and end any standing attack on it. Weapons already away continue."))
		items.append(submenu("Weapon selection", weapon_choices, false, "Choose a weapon for a standing attack or a finite salvo; inspect firing limits and cancel queued fire."))
		items.append(submenu("Designate", designate_items(target), false, "Declare what this contact is on your own judgement. It stands until you change it."))
		if target.domain in ["surface", "land"] and not target.identity in ["NEUTRAL", "FRIENDLY"]:
			items.append(item("Air strike...", {"kind": "air_strike", "track": target}, false, "Open Air Operations set to strike this contact from a deck."))

	elif units.is_empty():
		items.append({"text": "Hook a platform to engage", "disabled": true})
	items.append(sep())
	items.append(item("Follow  [F]", {"kind": "palette", "id": "follow_selection"}))
	items.append(item("Frame shooter and target  [C]", {"kind": "palette", "id": "focus_selection"}))
	items.append(item("Track file", {"kind": "board", "board": StatusBoards.BOARD_TRACKS}))
	return items


static func designate_items(target: Track) -> Array:
	var items: Array = []
	for identity: String in TrackManager.DESIGNATIONS:
		var current := target.identity == identity and (target.identity_designated or identity == "UNKNOWN")
		items.append(item(identity.capitalize() + ("  (current)" if current else ""), order_action(Order.designate(target, identity)), current,
			"Enter the contact in the plot as %s, as your own call." % identity.to_lower() if identity != "UNKNOWN" else "Withdraw this identity; the contact is unknown until a sensor says otherwise."))
	return items


static func waypoint_items(u: Unit, index: int) -> Array:
	var approach := TacticalMap.patrol_approach_size(u)
	var editable := index >= approach and index < u.waypoints.size() and CourseEdit.editable(u)
	var short_patrol := u.patrol_active and u.waypoints.size() - approach <= 3
	var snapshot := CourseEdit.capture(u, index)
	var full := u.patrol_active and u.waypoints.size() - approach >= CourseEdit.MAX_CORNERS
	var why := "" if editable else "This route is managed by an active task or the platform is unavailable."
	return [
		{"text": "%s  waypoint %d" % [u.callsign, index + 1 - approach], "disabled": true},
		item("Add corner after this one" if u.patrol_active else "Insert waypoint before this one",
			snapshot.merged({"kind": "waypoint_insert"}), not editable or full, "This patrol has all 16 corners." if full else why),
		item("Delete this leg", snapshot.merged({"kind": "waypoint_delete"}), not editable or short_patrol,
			"Keep at least three corners or clear the patrol." if short_patrol else why),
		item("Clear patrol" if u.patrol_active else "Clear route", snapshot.merged({"kind": "waypoint_clear"}), not editable, why),
	]


## The CDS menu: display and screens, with nothing hooked. `state` holds the map's current
## layer states (from Main) so the check marks tell the truth.
static func cds_items(state: Dictionary) -> Array:
	var symbols: Array = []
	var names := ["NTDS", "Small graphic", "Medium graphic", "Large graphic"]
	for i in names.size():
		symbols.append(item(names[i], {"kind": "symbols", "mode": i}, false, "", 1 if int(state.get("symbol_mode", 0)) == i else 0))
	var controls: Array = [
		item("Velocity leaders  [Shift+V]", {"kind": "layer", "name": "leaders"}, false, "", _on(state, "leaders")),
		item("Track numbers  [Shift+K]", {"kind": "layer", "name": "track_numbers"}, false, "", _on(state, "track_numbers")),
		item("Tags  [Shift+I]", {"kind": "layer", "name": "tags"}, false, "", _on(state, "tags")),
		item("Trails  [F5]", {"kind": "layer", "name": "trails"}, false, "", _on(state, "trails")),
	]
	var overlays: Array = [
		item("Relief shading  [F6]", {"kind": "layer", "name": "relief"}, false, "", _on(state, "relief")),
		item("Lat/long readout  [Ctrl+L]", {"kind": "layer", "name": "latlon"}, false, "", _on(state, "latlon")),
		item("Scale  [Ctrl+S]", {"kind": "layer", "name": "scale"}, false, "Show the scale bar, distance ticks and local weather. Compact charts show only the bar.", _on(state, "scale")),
		item("Weapon ranges by role  [Shift+R]", {"kind": "layer", "name": "weapon_ranges"}, false, "", _on(state, "weapon_ranges")),
		item("Sensor rings  [F4]", {"kind": "layer", "name": "sensors"}, false, "", _on(state, "sensors")),
		item("Graticule", {"kind": "layer", "name": "graticule"}, false, "", _on(state, "graticule")),
		item("Radar coverage  [Shift+L]", {"kind": "palette", "id": "radar_coverage"}, false, "", _on(state, "radar_coverage")),
		item("Symbol key  [F2]", {"kind": "layer", "name": "key"}, false, "", _on(state, "key")),
	]
	var sound: Array = [
		item("Sound  [Ctrl+M]", {"kind": "palette", "id": "sound"}, false, "", _on(state, "sound")),
		item("Crew voice", {"kind": "palette", "id": "voice"}, false, "", _on(state, "voice")),
		item("Ambient sea and machinery", {"kind": "palette", "id": "ambient"}, false, "", _on(state, "ambient")),
	]
	return [
		submenu("Symbols", symbols),
		submenu("Symbol controls", controls),
		submenu("Filters", filter_items(state), false, "Which contacts and chart aids are drawn."),
		submenu("Chart marks", ChartAnnotations.menu_items(state), false, "Your own marks, fixed range circles and corridors on the chart."),
		submenu("Map", overlays),
		submenu("Sound", sound),
		submenu("Gameplay", options_items(state)),
		item("Range circle" if KeyCommands.classic else "Range circle  [B]", {"kind": "palette", "id": "range_circle"}),
		sep(),
		item("Status boards  [A]", {"kind": "board", "board": StatusBoards.BOARD_ORDERS}),
		item("Battle assessment", {"kind": "board", "board": StatusBoards.BOARD_ASSESSMENT}, false, "Mission effectiveness so far, losses on both sides and each task's state."),
		item("Air operations  [F3]", {"kind": "palette", "id": "air_operations"}),
		item("Sailing orders  [O]", {"kind": "palette", "id": "sailing"}),
		item("Orders and briefing  [F1]", {"kind": "palette", "id": "briefing"}),
		item("Debrief", {"kind": "palette", "id": "debrief"}, not bool(state.get("debrief", false)), "The after-action report again, once the mission has ended. F1 opens it then."),
		item("Reference  [F7]", {"kind": "palette", "id": "library"}),
		item("Restore panes  [Shift+G]" if state.get("chart_full", false) else "Expand chart  [Shift+G]", {"kind": "palette", "id": "chart_full"}),
		item("Swap 2D and 3D  [G]", {"kind": "palette", "id": "swap_views"}),
		item("3D full screen  [F10]", {"kind": "palette", "id": "world_full"}),
		sep(),
		item("Missions  [M]", {"kind": "palette", "id": "missions"}),
		item("Restart mission  [Ctrl+F10]", {"kind": "palette", "id": "restart"}),
		item("Actions...  [Ctrl+K]", {"kind": "palette", "id": "actions"}),
		item("Key commands  [H]", {"kind": "palette", "id": "key_commands"}),
	]


## The chart's filters: contacts by the identity the plot holds them under, own routes and the
## range grid. `state` maps each layer name to whether it is showing. A hidden contact is still
## held, tracked and listed in the track file; only its symbol is left off the chart.
const FILTERS := [
	["hostiles", "Hostile contacts", "Contacts the plot holds as hostile."],
	["allied", "Allied contacts", "Friendly forces the plot holds that are not under your command."],
	["neutrals", "Neutral contacts", "Contacts identified as neutral: merchant and civil traffic."],
	["unknowns", "Unknown contacts", "Contacts not yet identified."],
	[],
	["routes", "Routes and waypoints", "The hooked platforms' plotted routes."],
	["range_grid", "Range grid", "Range rings from the hooked platform."],
]


static func filter_items(state: Dictionary) -> Array:
	var items: Array = []
	for row: Array in FILTERS:
		if row.is_empty():
			items.append(sep())
		else:
			items.append(item(str(row[1]), {"kind": "layer", "name": row[0]}, false, str(row[2]), _on(state, row[0])))
	return items


## What a filter is called when the radio line confirms it, or "" for a layer that is no filter.
static func filter_name(layer: String) -> String:
	for row: Array in FILTERS:
		if not row.is_empty() and row[0] == layer:
			return str(row[1])
	return ""


static func _on(state: Dictionary, key: String) -> int:
	if not state.has(key):
		return -1
	return 1 if bool(state[key]) else 0


# --- Popups -------------------------------------------------------------------------------

## Opens a menu of `items` at `screen_pos` (viewport coordinates).
func open(items: Array, screen_pos: Vector2) -> void:
	close()
	_root = _build(items)
	_root.theme = theme_source
	add_child(_root)
	_root.reset_size()
	# Keep the whole menu on screen, like a desktop context menu near an edge.
	var room := get_viewport().get_visible_rect().size
	var at := screen_pos
	at.x = minf(at.x, room.x - float(_root.size.x))
	at.y = minf(at.y, room.y - float(_root.size.y))
	_root.position = Vector2i(maxf(at.x, 0.0), maxf(at.y, 0.0))
	_root.popup_hide.connect(func() -> void: menu_closed.emit())
	_root.popup()


func close() -> void:
	# Popup menus are windows. A deferred free alone leaves the old
	# commands (and mouse capture) active over the new screen.
	_actions.clear()
	var old := _root
	_root = null
	if is_instance_valid(old):
		old.hide()
		old.queue_free()


func is_open() -> bool:
	return _root != null and is_instance_valid(_root) and _root.visible


func _build(items: Array) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.theme_type_variation = "CdsMenu"
	var table := {}
	for i in items.size():
		var it: Dictionary = items[i]
		if it.get("separator", false):
			menu.add_separator()
			continue
		var text := str(it.get("text", ""))
		if it.has("children"):
			var child := _build(it["children"])
			menu.add_submenu_node_item(text, child, i)
		elif int(it.get("checked", -1)) >= 0:
			menu.add_check_item(text, i)
			menu.set_item_checked(menu.get_item_index(i), int(it["checked"]) == 1)
		else:
			menu.add_item(text, i)
		var index := menu.get_item_index(i)
		menu.set_item_disabled(index, bool(it.get("disabled", false)))
		if str(it.get("tooltip", "")) != "":
			menu.set_item_tooltip(index, str(it["tooltip"]))
		if it.has("action"):
			table[i] = it["action"]
	_actions[menu.get_instance_id()] = table
	menu.id_pressed.connect(func(id: int) -> void: _choose(menu, id))
	return menu


func _choose(menu: PopupMenu, id: int) -> void:
	var table: Dictionary = _actions.get(menu.get_instance_id(), {})
	if not table.has(id):
		return
	var action: Dictionary = table[id]
	close()
	action_chosen.emit(action)
