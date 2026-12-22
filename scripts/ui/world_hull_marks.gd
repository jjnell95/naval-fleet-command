extends RefCounted
## Optional paint for individual hulls. Reuse the labels with a pooled
## model, clearing stale numbers on release. Only a player's own name, never
## an observed contact, can supply an individual number.

const Art := preload("res://scripts/ui/world_light_points.gd")
enum Flag { UNITED_STATES, FRANCE, UNITED_KINGDOM, NORWAY, RUSSIA, ITALY, JAPAN }
const PREFIXES := ["DDG", "CG", "LHD", "LSD", "LCS", "DD", "FFG", "LPD", "LHA", "CVN",
		"WMSL", "WAGB", "ASR", "AGOR", "T-AO", "T-AOE", "LCC", "ESB", "T-AH", "T-EPF", "T-AKE"]
## European navies paint a flag superior and a number, "D37". The letters each
## navy gives its surface ships, then the fewest and most figures that follow.
const PENNANTS := {
	"rn_": ["ADFHLMPR", 2, 4],
	"fra_": ["ADFLMPR", 2, 4],
	"ita_": ["ACDFLMPY", 3, 4],
	"rnon_": ["AF", 3, 3],
}
## These navies paint their figures dark on the light grey topsides.
const DARK_FIGURES := ["uscg_wmsl_legend", "usns_ah_mercy", "rnon_ffg_fridtjof_nansen", "rnon_aux_maud", "rn_ddg_type45"]


static func number_from(callsign: String, model_id := "") -> String:
	var open := callsign.rfind("(")
	if open < 0 or not callsign.ends_with(")"):
		return ""
	var tail := callsign.substr(open + 1, callsign.length() - open - 2)
	# Keep national pennant conventions local to the classes that use
	# them. A class name or a contact never implies an individual number.
	if model_id.begins_with("rfn_"):
		return tail if tail.length() == 3 and tail.is_valid_int() and int(tail) >= 100 else ""
	for nation: String in PENNANTS:
		if model_id.begins_with(nation):
			return _pennant(tail, PENNANTS[nation])
	if not tail.contains(" ") and tail.count("-") == 1:
		tail = tail.replace("-", " ")
	var parts := tail.split(" ", false)
	if parts.size() != 2 or parts[0] not in PREFIXES:
		return ""
	var digits := parts[1]
	if digits.length() > 4 or not digits.is_valid_int() or digits.begins_with("+") or int(digits) < 1:
		return ""
	return digits


## "D 37", "D-37" and "D37" are all painted D37. A leading nought is kept.
static func _pennant(tail: String, style: Array) -> String:
	var letter := tail.left(1)
	var figures := tail.substr(2) if tail.substr(1, 1) in [" ", "-"] else tail.substr(1)
	if letter.is_empty() or not (style[0] as String).contains(letter):
		return ""
	if figures.length() < style[1] or figures.length() > style[2] or int(figures) < 1:
		return ""
	for figure in figures:
		if figure < "0" or figure > "9":
			return ""
	return letter + figures


static func clear_hull(root: Node3D) -> void:
	if root.has_meta("ensign"):
		root.get_meta("ensign").visible = false
	if root.has_meta("painted_name"):
		root.remove_meta("painted_name")
		for panel: Label3D in root.get_meta("bow_numbers", []):
			panel.visible = false
			panel.text = ""


static func paint(root: Node3D, model_id: String, entry: Dictionary) -> void:
	if not Art.BOW_MARKS.has(model_id):
		return
	var unit: Unit = entry.get("unit") if entry.get("kind") == "own" else null
	if unit == null:
		clear_hull(root)
		return
	if root.get_meta("painted_name", "") == unit.callsign:
		return
	clear_hull(root)
	root.set_meta("painted_name", unit.callsign)
	var number := number_from(unit.callsign, model_id)
	if number.is_empty():
		return
	if not root.has_meta("bow_numbers"):
		var marks: Array[Label3D] = []
		if Art.FLIGHT_NUMBERS.has(model_id):
			var anchors: Array = Art.FLIGHT_NUMBERS[model_id]
			var metre: float = Art.FLIGHT_DECKS[model_id].w
			marks.append(_number(root, anchors[0], Vector3.UP, Vector3.BACK, metre * 12.2 / 54.0))
			for i in [1, 2]:
				var face := Vector3.FORWARD if i == 1 else Vector3.BACK
				marks.append(_number(root, anchors[i], face, Vector3.UP.cross(face), metre * 5.18 / 54.0))
		else:
			var anchor: Array = Art.BOW_MARKS[model_id]
			for side: float in [-1.0, 1.0]:
				var mirror := Vector3(1, 1, side)
				var normal := ((anchor[1] as Vector3) * mirror).normalized()
				var point := (anchor[0] as Vector3) * mirror + normal * 0.013
				marks.append(_number(root, point, normal, Vector3.UP.cross(normal).normalized(), 0.0038))
		root.set_meta("bow_numbers", marks)
	for panel: Label3D in root.get_meta("bow_numbers"):
		if model_id in DARK_FIGURES:
			panel.modulate = Color("182839")
			panel.outline_modulate = Color("e9e9df")
		panel.text = number
		panel.visible = true


static func _number(root: Node3D, at: Vector3, normal: Vector3, right: Vector3, size: float) -> Label3D:
	var panel := Label3D.new()
	panel.font = UITheme.ui_font()
	panel.font_size = 72
	panel.pixel_size = size
	panel.shaded = true
	panel.modulate = Color("e9e9df")
	panel.outline_size = 5
	panel.outline_modulate = Color("182839")
	panel.double_sided = false
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.basis = Basis(right, normal.cross(right), normal)
	panel.position = at
	root.add_child(panel)
	return panel


## Just the ship in the observer. The rest of a large fleet pays no cloth
## cost. Pose is local to the mast so the hoist follows heave and roll.
static func ensign(root: Node3D, model_id: String, owned_focus: bool, wind: Vector3, speed_kn: float) -> void:
	if not Art.ENSIGNS.has(model_id):
		return
	if not owned_focus:
		if root.has_meta("ensign"):
			root.get_meta("ensign").visible = false
		return
	if not root.has_meta("ensign"):
		var mesh := PlaneMesh.new()
		mesh.subdivide_width = 16
		mesh.subdivide_depth = 5
		var cloth := MeshInstance3D.new()
		cloth.name = "Ensign"
		cloth.mesh = mesh
		cloth.position = Art.ENSIGNS[model_id]
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/ui/world_ensign.gdshader")
		var country := Flag.UNITED_STATES
		if model_id.begins_with("fra_"):
			country = Flag.FRANCE
		elif model_id.begins_with("rn_"):
			country = Flag.UNITED_KINGDOM
		elif model_id.begins_with("rnon_"):
			country = Flag.NORWAY
		elif model_id.begins_with("rfn_"):
			country = Flag.RUSSIA
		elif model_id.begins_with("ita_"):
			country = Flag.ITALY
		elif model_id.begins_with("jmsdf_"):
			country = Flag.JAPAN
		material.set_shader_parameter("country", country)
		cloth.material_override = material
		root.add_child(cloth)
		root.set_meta("ensign", cloth)
	var flag: MeshInstance3D = root.get_meta("ensign")
	flag.visible = true
	var local := root.basis.orthonormalized().inverse() * wind
	var relative := Vector2(local.x - speed_kn * 0.51444, local.z)
	flag.material_override.set_shader_parameter("apparent_wind", relative)
