class_name NavalMine
extends RefCounted
## One mine in the water: ground truth, like a Unit. A side knows of it only once `charted` names
## that side (MineManager); nothing under scripts/ui may read a mine the player has not charted.

enum State { LIVE, NEUTRALISED, SPENT }

var id := -1
var field_id := ""
var faction := ""  # who laid it; the layer's own ships know the field and never set it off
var kind := "contact"  # contact | moored | bottom, see MineManager.KINDS
var position := Vector2.ZERO
var depth_m := 4.0
var state := State.LIVE
var charted: Dictionary = {}  # faction -> sim time it was found
## Hulls that have already had their one draw against this mine on the pass they are making now.
var passed: Dictionary = {}  # unit id -> true
## The same for a sweep towed over it, which reaches further than the hull that tows it.
var swept_by: Dictionary = {}  # unit id -> true


func live() -> bool:
	return state == State.LIVE


func known_to(side: String) -> bool:
	return charted.has(side)
