class_name RadioNet
extends RefCounted
## The command screen's message traffic. Everything the deck used to flash in its top bar now
## comes over the radio, the way it did in the late-1990s fleet-command games: one line at the
## bottom of the chart ("USS Bulkeley (DDG 84): Missile away"), a white ring round whoever is
## talking, a lamp on the data display for anything that needs attention, and the full history on
## the comms board.
##
## Keeps the surface the old top bar had (flash, set_alert, set_objective_text, set_scenario_name, history,
## logged) so the wiring in Main reads the same.

signal logged(text: String, severity: String)

const MAX_HISTORY := 60
const MAX_JOURNAL := 512
## The radio line's severity for interface advice (drawn dimmer, never journaled or spoken).
const ADVICE := "advice"

var map: TacticalMap
var display: DataDisplay
var boards: StatusBoards
## Newest first, each "<time>  <text>".
var history: Array[String] = []
## Chronological, player-observed traffic for the after-action report, separate from the short
## comms-board history. Never populate this from debug output or hidden simulation events.
var journal: Array[String] = []
var journal_omitted := 0
var scenario_name := ""
var objective_text := ""
## The newest interface advice, for tools and tests; advice keeps no history.
var last_advice := ""
## The current chart message, available to dialogs that cover the chart while issuing orders.
var latest_text := ""
## The unit or track heard last on the net, for the key that hooks whoever is talking.
var last_speaker: RefCounted = null


## Puts a message on the net. `speaker` is the unit or track talking, if any: the line reads
## "<callsign>: <text>" and the speaker's symbol is ringed while the line shows.
## A report about a plot already visible to the commander can supply its last recorded fix.
func flash(msg: String, severity := "info", speaker: RefCounted = null, reported_position := Vector2.INF) -> void:
	var line := format_line(msg, speaker)
	latest_text = line
	if speaker != null:
		last_speaker = speaker
	var stamp := SimClock.datetime_string()
	var stamped := "%s  %s" % [stamp, line]
	history.push_front(stamped)
	journal.append(stamped)
	if journal.size() > MAX_JOURNAL:
		journal.pop_front()
		journal_omitted += 1
	if history.size() > MAX_HISTORY:
		history.resize(MAX_HISTORY)
	# The fading line and COMMS keep the same fix, even if the speaker
	# moves, falls silent or leaves the chart before either is opened.
	var fix := reported_position if reported_position.is_finite() else _reported_position(speaker)
	if map != null:
		map.post_message(line, severity, speaker, fix, stamp)
	var seen := false
	if boards != null:
		seen = boards.add_message(line, severity, fix)
	if display != null and severity in ["alert", "warn"] and not seen:
		display.unread_alerts += 1
	logged.emit(line, severity)


## Rewrites a line already sent, wherever it is kept, as its news grows: "INCOMING — X" becomes
## "INCOMING — 3 × X". False when it has left the chart, so the caller sends a fresh one.
func amend(old: String, line: String) -> bool:
	if map == null or not map.amend_message(old, line):
		return false
	if latest_text == old:
		latest_text = line
	_amend_newest(history, old, line, 0, 1)
	_amend_newest(journal, old, line, journal.size() - 1, -1)
	if boards != null:
		boards.amend_message(old, line)
	return true


static func _amend_newest(lines: Array[String], old: String, line: String, from: int, step: int) -> void:
	var i := from
	while i >= 0 and i < lines.size():
		if lines[i].ends_with("  " + old):
			lines[i] = lines[i].trim_suffix(old) + line
			return
		i += step


## Snapshot only what the plot holds at report time. A later click never looks up the subject.
func _reported_position(subject: RefCounted) -> Vector2:
	if map != null and subject is Unit:
		var u := subject as Unit
		if u.faction == map.player_faction and (SubmarineComms.connected(u) or u.comms_report.has("position")):
			return SubmarineComms.reported_position(u)
	elif map != null and subject is Track:
		var t := subject as Track
		if not t.is_bearing_only() and map._visible_tracks().has(t):
			return t.position
	return Vector2.INF


## Interface advice: a line that only explains the interface ("Select a shooter before you
## engage"). It shows on the chart's radio line, dimmer than crew traffic, and goes nowhere else:
## not the comms board, not the lamp, not the debrief journal, and it is never spoken.
func advise(msg: String) -> void:
	last_advice = msg
	latest_text = msg
	if map != null:
		map.post_message(msg, ADVICE)


## "<callsign>: <text>", formatted exactly as the chart's radio line formats it.
static func format_line(msg: String, speaker: RefCounted) -> String:
	return RadioLine.format(msg, speaker)


## The inbound-threat banner; empty clears it.
func set_alert(text: String) -> void:
	if display != null:
		display.threat_text = text


func set_objective_text(text: String) -> void:
	objective_text = text


func set_scenario_name(name: String) -> void:
	scenario_name = name


func clear() -> void:
	history.clear()
	journal.clear()
	journal_omitted = 0
	objective_text = ""
	last_advice = ""
	latest_text = ""
	last_speaker = null
	if display != null:
		display.unread_alerts = 0
		display.threat_text = ""
	if boards != null:
		boards.clear_messages()
