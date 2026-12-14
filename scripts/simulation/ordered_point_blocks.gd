class_name OrderedPointBlocks
extends RefCounted
## Cheap broad phase for repeated queries on one immutable array of positions.
## Consecutive items often move together. Reject whole runs by their bounds
## without sorting or hashing the input. Consumers still apply their exact
## comparisons and see candidates in the original order, including ties.
##
## Indices and positions are borrowed for a single simulation slice.

const BLOCK := 24
const THRESHOLD := 48

var _indices: PackedInt32Array
var _lo := Vector2.ZERO
var _hi := Vector2.ZERO
var _min := PackedVector2Array()
var _max := PackedVector2Array()


func _init(points: PackedVector2Array, indices: PackedInt32Array) -> void:
	_indices = indices
	if indices.size() < THRESHOLD:
		return
	_lo = points[indices[0]]
	_hi = _lo
	for i in range(0, indices.size(), BLOCK):
		var lo := points[indices[i]]
		var hi := lo
		for j in range(i + 1, mini(i + BLOCK, indices.size())):
			var p := points[indices[j]]
			lo = lo.min(p)
			hi = hi.max(p)
		_min.append(lo)
		_max.append(hi)
		_lo = _lo.min(lo)
		_hi = _hi.max(hi)


func query(center: Vector2, radius: float) -> PackedInt32Array:
	if _min.is_empty() or not is_finite(radius) or not center.is_finite():
		return _indices
	# Use a conservative margin for single-precision Vector2 and bounding
	# rectangles. The short lists never need an allocation.
	var pad := 0.0001 + 0.000002 * maxf(absf(radius), center.abs().length())
	var r := absf(radius) + pad
	var limit := r * r
	if center.distance_squared_to(center.clamp(_lo, _hi)) > limit:
		return PackedInt32Array()
	var corner := (_lo - center).abs().max((_hi - center).abs())
	if corner.length_squared() <= limit:
		return _indices
	var kept := PackedInt32Array()
	var run := -1
	for i in _min.size():
		var closest := center.clamp(_min[i], _max[i])
		if center.distance_squared_to(closest) <= limit:
			if run == -1:
				run = i
		elif run != -1:
			kept.append_array(_indices.slice(run * BLOCK, i * BLOCK))
			run = -1
	if run != -1:
		if run == 0:
			return _indices
		kept.append_array(_indices.slice(run * BLOCK))
	return kept
