class_name ChartLabels
extends RefCounted
## Places track labels and chart captions in one collision grid. The inspected contact gets
## first choice, followed by the selected platforms. A crowded primary label can move farther
## from its symbol and connect to it with a leader. Other labels need a clear adjacent space.
## Obstacles are screen rectangles nothing may print over (the radio line's plate). A caption may
## offer alternative places (`alts`, offsets of its rect) for when its first place is taken.

## Offset signs (x, y) tried in order: lower right, upper right, lower left, upper left.
const OFFSETS: Array[Vector2] = [Vector2(1.0, 1.0), Vector2(1.0, -1.0), Vector2(-1.0, 1.0), Vector2(-1.0, -1.0)]
const HIDDEN := -1
## Grid owners for the reservations that belong to no label.
const _OWNER_PLACED := -1
const _OWNER_CAPTION := -2
const _OWNER_OBSTACLE := -3
## The classic place: the number's left edge and baseline this far from the centre of a 16 px
## symbol; a larger graphic symbol pushes it out a little further.
const OFFSET_PX := Vector2(7.0, 17.0)
const EXTENT_PUSH := 0.4
const REPLACE_S := 0.25
const CELL_PX := 48.0
const GAP_PX := 2.0
## A number keeps this far clear of the hook's brackets, so it reads as a number beside the
## brackets rather than as part of them.
const HOOK_GAP_PX := 6.0
## Between one label and another, or another symbol, a label keeps this much clear: more above and
## below than across, so two numbers in neighbouring corners do not stack into one block that sits
## between both symbols and could belong to either.
const LABEL_GAP := Vector2(2.0, 5.0)
const CALLOUT_STEP := Vector2(20, 15)
const CALLOUT_LEVELS := 6

var _slots: Dictionary = {}  # key -> offset index, or HIDDEN
var _last_labels: Array = []
var _last_bounds := Rect2()
var _last_caption_rows: Array = []
var _last_s := -INF
var _last_count := -1
var _last_obstacles: Array = []
var _last_caption_signature := PackedStringArray()


## True when the assignment should be remade: a quarter second on, a changed number of labels, an
## obstacle that came, went or changed size (a radio line arriving clears its band at once), or a
## different caption at some index. Captions are keyed by their place in the frame's queue, so one
## that takes another's index must not inherit a place it does not have.
func due(now: float, count: int, obstacles: Array = [], captions: Array = []) -> bool:
	return now - _last_s >= REPLACE_S or now < _last_s or count != _last_count or obstacles != _last_obstacles or _signature(captions) != _last_caption_signature


func assign(labels: Array, now: float, bounds := Rect2(), captions: Array = [], obstacles: Array = []) -> void:
	# At fleet scale ships often stay on exactly the same pixels for several assignments.
	# Keep the usual cadence, but only rebuild the collision grid when its inputs change.
	if bounds != _last_bounds or obstacles != _last_obstacles or labels != _last_labels or captions != _last_caption_rows:
		_slots = place(labels, bounds, captions, obstacles)
		_last_bounds = bounds
		# TacticalMap rows are immutable. Other callers can edit a row in place.
		_last_labels = labels.duplicate()
		for i in _last_labels.size():
			var row: Dictionary = _last_labels[i]
			if not row.is_read_only():
				_last_labels[i] = row.duplicate()
		_last_caption_rows = captions.duplicate(true)
	_last_s = now
	_last_count = labels.size() + captions.size()
	_last_obstacles = obstacles.duplicate()
	_last_caption_signature = _signature(captions)


## The offset index a label was given (the classic place for one not yet assigned), or HIDDEN.
func slot(key: Variant) -> int:
	return int(_slots.get(key, 0))


func clear() -> void:
	_slots.clear()
	_last_bounds = Rect2()
	_last_labels.clear()
	_last_caption_rows.clear()
	_last_s = -INF
	_last_count = -1
	_last_obstacles = []
	_last_caption_signature = PackedStringArray()


## A caption's rect in the place it was given: slot 0 is its own place, slot k its (k-1)th
## alternative. A slot it has no alternative for is its own place.
static func caption_rect(caption: Dictionary, slot_index: int) -> Rect2:
	var rect: Rect2 = caption.rect
	var alts: Array = caption.get("alts", [])
	if slot_index > 0 and slot_index <= alts.size():
		rect.position += alts[slot_index - 1] as Vector2
	return rect


static func _signature(captions: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for caption: Dictionary in captions:
		out.append("%s|%d" % [caption.get("text", ""), (caption.get("alts", []) as Array).size()])
	return out


## The text block's box for one offset. `at` is the symbol's centre, `extent` its half-size, `size`
## the block's width and height, `ascent` the first line's ascent above its baseline. `hook` is the
## half-size of the brackets round a hooked symbol: the block starts beyond them, at the same
## height, so the brackets never cut into the number.
static func box(at: Vector2, extent: float, size: Vector2, ascent: float, offset: Vector2, hook := 0.0) -> Rect2:
	var corners := _corners(at, extent, size, ascent, hook)
	return _offset_box(corners, size, offset)


## Positions shared by every candidate for this number: right x, lower y, left x, upper y.
static func _corners(at: Vector2, extent: float, size: Vector2, ascent: float, hook: float) -> Vector4:
	var push := OFFSET_PX + Vector2.ONE * (extent - MapSymbols.RADIUS) * EXTENT_PUSH
	push.x = maxf(push.x, hook + HOOK_GAP_PX) if hook > 0.0 else push.x
	var gap := push.y - ascent  # the block's edge this far past the centre, above or below
	return Vector4(at.x + push.x, at.y + gap, at.x - push.x - size.x, at.y - gap - size.y)


## The first line's baseline for a box.
static func baseline(rect: Rect2, ascent: float) -> Vector2:
	return Vector2(rect.position.x, rect.position.y + ascent)


## The first four slots sit beside the symbol. Higher slots move the block farther along the
## same diagonal so the inspected number can clear a cluster without moving its marker.
static func slot_box(label: Dictionary, slot_index: int) -> Rect2:
	var corners := _corners(label.at, label.extent, label.size, label.ascent, label.get("hook", 0.0))
	return _offset_box(corners, label.size, OFFSETS[slot_index % OFFSETS.size()], slot_index)


static func _offset_box(corners: Vector4, size: Vector2, direction: Vector2, slot_index := 0) -> Rect2:
	var rect := Rect2(corners.x if direction.x > 0.0 else corners.z, corners.y if direction.y > 0.0 else corners.w, size.x, size.y)
	if slot_index >= OFFSETS.size():
		rect.position += direction * CALLOUT_STEP * floorf(float(slot_index) / OFFSETS.size())
	return rect


static func place(labels: Array, bounds := Rect2(), captions: Array = [], obstacles: Array = []) -> Dictionary:
	var bounded := bounds.has_area()
	var slots := {}
	var grid := {}
	var rects: Array[Rect2] = []
	var owners := PackedInt32Array()
	var order := PackedInt32Array()
	var ordinary := PackedInt32Array()
	for obstacle: Rect2 in obstacles:
		_insert(grid, rects, owners, obstacle, _OWNER_OBSTACLE)
	for i in labels.size():
		var l: Dictionary = labels[i]
		var e := maxf(l.extent, l.get("hook", 0.0))
		_insert(grid, rects, owners, Rect2(l.at - Vector2.ONE * e, Vector2.ONE * 2.0 * e), i)
		slots[l.key] = HIDDEN
		if l.size == Vector2.ZERO or (bounded and not bounds.has_point(l.at)):
			continue
		if l.get("priority", false):
			order.append(i)
		else:
			ordinary.append(i)
	var primary := order[0] if not order.is_empty() else -1
	order.append_array(ordinary)
	for i in order:
		var l: Dictionary = labels[i]
		# A symbol under an obstacle (the radio band) has no clear place beside it: its label may
		# stand out on a leader, as the inspected one's can, instead of being dropped.
		var covered := false
		for obstacle: Rect2 in obstacles:
			covered = covered or obstacle.has_point(l.at)
		var limit := OFFSETS.size() * (CALLOUT_LEVELS + 1 if i == primary or covered else 1)
		var inside := HIDDEN
		var block: Vector2 = l.size
		var corners := _corners(l.at, l.extent, block, l.ascent, l.get("hook", 0.0))
		for k in limit:
			var r := _offset_box(corners, block, OFFSETS[k % OFFSETS.size()], k)
			if bounded and not bounds.encloses(r.grow(GAP_PX)):
				continue
			if inside == HIDDEN:
				inside = k
			if _clear(grid, rects, owners, r.grow_individual(LABEL_GAP.x, LABEL_GAP.y, LABEL_GAP.x, LABEL_GAP.y), i):
				slots[l.key] = k
				_insert(grid, rects, owners, r, _OWNER_PLACED)
				break
		if i == primary and int(slots[l.key]) == HIDDEN and inside != HIDDEN:
			slots[l.key] = inside
			_insert(grid, rects, owners, slot_box(l, inside), _OWNER_PLACED)
	for caption: Dictionary in captions:
		slots[caption.key] = HIDDEN
		var places := 1 + (caption.alts as Array).size() if caption.has("alts") else 1
		for k in places:
			var rect := caption_rect(caption, k)
			if (not bounded or bounds.encloses(rect)) and _clear(grid, rects, owners, rect.grow(GAP_PX), _OWNER_CAPTION):
				slots[caption.key] = k
				_insert(grid, rects, owners, rect, _OWNER_PLACED)
				break
	return slots


## Other maps with different label rules can use the same screen-space index.
class Reservations:
	var cells := {}
	var rects: Array[Rect2] = []
	var owners := PackedInt32Array()

	func add(area: Rect2) -> void:
		ChartLabels._insert(cells, rects, owners, area, _OWNER_OBSTACLE)

	func overlaps(area: Rect2) -> bool:
		return not ChartLabels._clear(cells, rects, owners, area, _OWNER_CAPTION)


## A rect is filed under every CELL_PX cell it touches. The cells are walked in place rather than
## listed first: a busy plot places a few hundred labels, each trying several boxes.
static func _insert(grid: Dictionary, rects: Array[Rect2], owners: PackedInt32Array, r: Rect2, owner: int) -> void:
	var id := rects.size()
	rects.append(r)
	owners.append(owner)
	var x0 := floori(r.position.x / CELL_PX)
	var x1 := floori(r.end.x / CELL_PX)
	for y in range(floori(r.position.y / CELL_PX), floori(r.end.y / CELL_PX) + 1):
		for x in range(x0, x1 + 1):
			var cell := Vector2i(x, y)
			var entries: Variant = grid.get(cell)
			if entries == null:
				grid[cell] = [id]
			else:
				# Append to a shared bucket in place, without copying packed data on each insert.
				(entries as Array).append(id)


## True when nothing in the grid but the label's own symbol intersects `r`.
static func _clear(grid: Dictionary, rects: Array[Rect2], owners: PackedInt32Array, r: Rect2, self_index: int) -> bool:
	var x0 := floori(r.position.x / CELL_PX)
	var x1 := floori(r.end.x / CELL_PX)
	for y in range(floori(r.position.y / CELL_PX), floori(r.end.y / CELL_PX) + 1):
		for x in range(x0, x1 + 1):
			var entries: Variant = grid.get(Vector2i(x, y))
			if entries == null:
				continue
			for id: int in entries:
				if owners[id] == self_index:
					continue
				if rects[id].intersects(r):
					return false
	return true
