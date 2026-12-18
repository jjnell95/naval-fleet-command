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
## An optional contribution to a query's radius, such as the square root of
## the target's antenna height. Only the highest in each run can extend it.
var _peaks := PackedFloat64Array()
var _highest := 0.0


func _init(points: PackedVector2Array, indices: PackedInt32Array, heights := PackedFloat64Array()) -> void:
	_indices = indices
	if indices.size() < THRESHOLD:
		return
	_lo = points[indices[0]]
	_hi = _lo
	for i in range(0, indices.size(), BLOCK):
		var lo := points[indices[i]]
		var hi := lo
		var peak := 0.0 if heights.is_empty() else heights[indices[i]]
		for j in range(i + 1, mini(i + BLOCK, indices.size())):
			var index := indices[j]
			var p := points[index]
			if not heights.is_empty():
				peak = maxf(peak, heights[index])
			lo = lo.min(p)
			hi = hi.max(p)
		_peaks.append(peak)
		_highest = maxf(_highest, peak)
		_min.append(lo)
		_max.append(hi)
		_lo = _lo.min(lo)
		_hi = _hi.max(hi)


## A candidate can be within radius + extension * heights[index]. For a
## constant-radius search the height data is ignored.
func query(center: Vector2, radius: float, extension := 0.0) -> PackedInt32Array:
	if _min.is_empty() or not is_finite(radius) or not center.is_finite():
		return _indices
	# Use a conservative margin for single-precision Vector2 and bounding
	# rectangles. The short lists never need an allocation.
	var outer := absf(radius) + _highest * extension
	var pad := 0.0001 + 0.000002 * maxf(outer, center.abs().length())
	var r := absf(radius) + pad
	var limit := (outer + pad) * (outer + pad)
	if center.distance_squared_to(center.clamp(_lo, _hi)) > limit:
		return PackedInt32Array()
	var corner := (_lo - center).abs().max((_hi - center).abs())
	if corner.length_squared() <= r * r:
		return _indices
	var kept := PackedInt32Array()
	var run := -1
	for i in _min.size():
		var closest := center.clamp(_min[i], _max[i])
		if extension > 0.0:
			var reach := r + _peaks[i] * extension
			limit = reach * reach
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
