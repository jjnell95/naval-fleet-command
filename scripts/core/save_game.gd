class_name SaveGame
extends RefCounted
## Saved engagements on disk: a quicksave, a short history of autosaves and the files' headers for
## the list. Each file holds a small header (for listing without decoding the whole engagement) and
## a SimSnapshot plus the screen's own record (the observed journal, the after-action counters).
## user:// is the player's storage on the desktop and the browser's persistent storage on the web;
## nothing here is a mission definition, and nothing is written into the custom-mission library,
## which would list it as a mission.
##
## The layout is plain and checked before anything is decoded: the magic, a format byte, a SHA-256
## of everything after it, then the header and the zstd-compressed engagement, each behind its
## length. A damaged file fails the checksum; it never reaches a decoder that could read a garbage
## length, and it never loads as a different battle.

const EXTENSION := "nfcsave"
const StagedFile := preload("res://scripts/core/staged_file.gd")
const PREVIOUS := StagedFile.PREVIOUS
const MAGIC := "NFC-ENGAGEMENT"
## The file layout's own version (the engagement inside has SimSnapshot.VERSION).
const FILE_FORMAT := 2
## The same bound applies before compression on write and before allocating on read.
const MAX_ENGAGEMENT_BYTES := 256 * 1024 * 1024
const QUICKSAVE := "quicksave"
const AUTOSAVE_PREFIX := "autosave-"
## Autosaves kept per engagement history, oldest dropped first, and how often one is taken in
## simulated time. GAMEPLAY: frequent enough to lose little, few enough to stay small.
const AUTOSAVE_KEEP := 5
const AUTOSAVE_INTERVAL_S := 600.0

## Tests and validation runs point this at a scratch directory so a run never touches a player's
## saves.
static var root_override := ""


## user://saves in play. A session with its own mission storage (--scenario-storage=res://work/x)
## keeps its saves beside it in res://work/x.saves, as the commander's log does.
static func root() -> String:
	if root_override != "":
		return root_override
	var library := ScenarioIndex.user_root().trim_suffix("/")
	if library == ScenarioIndex.USER_ROOT:
		return "user://saves"
	return library + ".saves"


static func slot_path(slot: String) -> String:
	return StagedFile.readable_path(root().path_join(slot + "." + EXTENSION))


## Stages the complete file beside its destination before replacing the slot. Returns "" or
## the reason the save failed.
static func write(path: String, header: Dictionary, payload: Dictionary) -> String:
	return _store(path, _pack(header, _encode(payload)))


static func _encode(payload: Dictionary) -> PackedByteArray:
	if not payload.get("simulation") is Dictionary:
		return PackedByteArray()
	return var_to_bytes(payload)


static func _valid_size(size: int) -> bool:
	return size > 0 and size <= MAX_ENGAGEMENT_BYTES


## The file's body: the header and the compressed engagement, each behind its length.
static func _pack(header: Dictionary, raw: PackedByteArray) -> PackedByteArray:
	# A pack the reader would refuse must never reach the staged writer.
	if not _valid_size(raw.size()):
		return PackedByteArray()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var header_bytes := var_to_bytes(header)
	if packed.is_empty() or header_bytes.is_empty():
		return PackedByteArray()
	var body := StreamPeerBuffer.new()
	body.put_u32(header_bytes.size())
	body.put_data(header_bytes)
	body.put_u32(raw.size())
	body.put_u32(packed.size())
	body.put_data(packed)
	return body.data_array


static func _store(path: String, body: PackedByteArray) -> String:
	if body.is_empty():
		return "Cannot encode this engagement (save limit %d MiB before compression)" % (MAX_ENGAGEMENT_BYTES >> 20)
	var prefix := MAGIC.to_utf8_buffer()
	prefix.append(FILE_FORMAT)
	prefix.append_array(_digest(body))
	var err := StagedFile.write(path, body, prefix)
	if err == FAILED:
		return "Check free space and write access to the save folder"
	return "" if err == OK else "Cannot finish the save (%s)" % error_string(err)


# --- Autosaves written a stage at a time -----------------------------------------------------

## A test or a measuring run sets this to take the next check for an autosave as due, in any
## session and paused or not; it clears once that autosave is begun.
static var force_next_autosave := false
## Where the platform has threads, an autosave's compression, checksum and file run on a worker.
## The browser build has none, so there each takes a frame of its own.
static var use_worker := OS.has_feature("threads")
## The autosave still being written, or null. One at a time, so their slots stay in order.
static var _writing: Writing = null


## An autosave that never holds up one frame for the whole job. The caller captures the
## engagement in its own frame, because a save is one consistent moment; then the encoding, the
## compression, the file (in the next autosave slot) and the pruning of old autosaves each take a
## later frame, or all of them run on a worker thread. A run that ends in the middle leaves the
## previous autosaves whole, as every write goes to a temporary file first.
class Writing:
	extends RefCounted
	signal finished(error: String)
	## The file written, once it has been.
	var path := ""
	var error := ""
	var done := false
	var _header: Dictionary
	var _payload: Dictionary
	var _raw := PackedByteArray()
	var _body := PackedByteArray()
	var _stage := 0
	var _task := -1

	func _init(header: Dictionary, payload: Dictionary) -> void:
		# The simulation snapshot already owns its data. Copy the screen here,
		# while it still describes this tick, before yielding even one frame.
		_header = header.duplicate(true)
		_payload = payload.duplicate()
		if payload.get("presentation") is Dictionary:
			_payload["presentation"] = (payload["presentation"] as Dictionary).duplicate(true)

	## One stage, on the frame that calls it; true once there is nothing left to do in a frame.
	func step() -> bool:
		if done:
			return true
		if _task >= 0:
			if not WorkerThreadPool.is_task_completed(_task):
				return false
			_join()
			return true
		match _stage:
			0:
				if SaveGame.use_worker:
					_stage = 1
					_task = WorkerThreadPool.add_task(_encode_and_rest, false, "Autosave")
					return false
				_raw = SaveGame._encode(_payload)
				_payload = {}
				_stage = 1
				return false
			1:
				_pack_stage()
			2:
				_store_stage()
			_:
				_prune_stage()
				_end()
				return true
		return false

	## Does whatever is left now, waiting for the worker if it has it. Returns "" or why it failed.
	func finish() -> String:
		while not done:
			if _task >= 0:
				_join()
			else:
				step()
		return error

	func _encode_and_rest() -> void:
		_raw = SaveGame._encode(_payload)
		_payload = {}
		_pack_stage()
		_store_stage()
		_prune_stage()

	func _pack_stage() -> void:
		_body = SaveGame._pack(_header, _raw)
		_raw = PackedByteArray()
		_stage = 2

	func _store_stage() -> void:
		path = SaveGame.slot_path(SaveGame.next_autosave_slot())
		error = SaveGame._store(path, _body)
		_body = PackedByteArray()
		_stage = 3

	func _prune_stage() -> void:
		if error == "":
			SaveGame.prune_autosaves()
		_stage = 4

	func _join() -> void:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_end()

	func _end() -> void:
		done = true
		if SaveGame._writing == self:
			SaveGame._writing = null
		var tree := Engine.get_main_loop() as SceneTree
		if tree != null and tree.process_frame.is_connected(_on_frame):
			tree.process_frame.disconnect(_on_frame)
		if error != "":
			Debug.event("[Save] Autosave failed: %s" % error)
		finished.emit(error)

	func _on_frame() -> void:
		step()


## Begins an autosave of a captured engagement; the file follows over the next frames. An earlier
## autosave still being written is finished first.
static func begin_autosave(header: Dictionary, payload: Dictionary) -> Writing:
	finish_writing()
	var job := Writing.new(header, payload)
	_writing = job
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		tree.process_frame.connect(job._on_frame)
	return job


## The autosave still being written, or null.
static func writing() -> Writing:
	return _writing if _writing != null and not _writing.done else null


## Finishes the autosave being written, if any, before this returns: before the engagement is
## replaced, or before anything that must see it on disk. Returns "" or why it failed.
static func finish_writing() -> String:
	if _writing == null:
		return ""
	return _writing.finish()


## The header alone, for a list of saves. Empty when the file is not a readable save.
static func read_header(path: String) -> Dictionary:
	var parts := _open(StagedFile.readable_path(path), true)
	return parts["header"] if str(parts["error"]) == "" else {}


## {"header", "payload", "error"}. A damaged, truncated or foreign file reports why instead of
## reaching the simulation; objects are never decoded from a file (bytes_to_var, not
## bytes_to_var_with_objects).
static func read(path: String) -> Dictionary:
	path = StagedFile.readable_path(path)
	if not FileAccess.file_exists(path):
		return {"error": "No saved engagement there"}
	var parts := _open(path)
	if str(parts["error"]) != "":
		return {"error": parts["error"]}
	var raw := (parts["packed"] as PackedByteArray).decompress(int(parts["raw_size"]), FileAccess.COMPRESSION_ZSTD)
	if raw.size() != int(parts["raw_size"]):
		return {"error": "The save file is damaged (does not decompress)"}
	var payload: Variant = bytes_to_var(raw)
	if not payload is Dictionary or not (payload as Dictionary).get("simulation") is Dictionary:
		return {"error": "The save file is damaged (incomplete)"}
	return {"header": parts["header"], "payload": payload, "error": ""}


## Checks a file's magic, format and checksum, then splits it into its header and the still
## compressed engagement. {"error", "header", "packed", "raw_size"}.
static func _open(path: String, header_only := false) -> Dictionary:
	var out := {"error": "", "header": {}, "packed": PackedByteArray(), "raw_size": 0}
	var bytes := FileAccess.get_file_as_bytes(path)
	var magic := MAGIC.to_utf8_buffer()
	var lead := magic.size() + 1 + 32
	if bytes.size() < lead or bytes.slice(0, magic.size()) != magic:
		out["error"] = "Not a saved engagement"
		return out
	var format := bytes[magic.size()]
	if format > FILE_FORMAT:
		out["error"] = "Saved by a newer version of the game"
		return out
	if format < FILE_FORMAT:
		out["error"] = "The save file is from an earlier test build and cannot be read"
		return out
	var body := bytes.slice(lead)
	if _digest(body) != bytes.slice(magic.size() + 1, lead):
		out["error"] = "The save file is damaged (checksum does not match)"
		return out
	# The checksum matched, so the lengths are the ones written; they are still bounded, because a
	# file can be complete and consistent and still not be one of ours.
	var at := 0
	var header_size := _u32(body, at)
	at += 4
	if header_size < 0 or at + header_size > body.size():
		out["error"] = "The save file is damaged (header)"
		return out
	var header: Variant = bytes_to_var(body.slice(at, at + header_size))
	at += header_size
	var raw_size := _u32(body, at)
	var packed_size := _u32(body, at + 4)
	at += 8
	if typeof(header) != TYPE_DICTIONARY or not _valid_size(raw_size) or packed_size <= 0 or at + packed_size != body.size():
		out["error"] = "The save file is damaged (incomplete)"
		return out
	out["header"] = header
	if not header_only:
		out["packed"] = body.slice(at)
	out["raw_size"] = raw_size
	return out


## A little-endian u32 at `at`, or -1 past the end.
static func _u32(bytes: PackedByteArray, at: int) -> int:
	return bytes.decode_u32(at) if at >= 0 and at + 4 <= bytes.size() else -1


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()


## Remove both generations so an interrupted replacement cannot resurrect a deleted slot.
static func remove(path: String) -> void:
	path = path.trim_suffix(PREVIOUS)
	if FileAccess.file_exists(path + PREVIOUS):
		DirAccess.remove_absolute(path + PREVIOUS)
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


## Return each slot once, including one whose last replacement was
## interrupted on Windows. A complete current file takes precedence.
static func _slot_names(prefix := "") -> PackedStringArray:
	var names := PackedStringArray()
	var folder := root()
	var dir := DirAccess.open(folder)
	if dir == null:
		return names
	for name in dir.get_files():
		if not name.begins_with(prefix):
			continue
		if name.ends_with(PREVIOUS):
			name = name.trim_suffix(PREVIOUS)
			if FileAccess.file_exists(folder.path_join(name)):
				continue
		if name.ends_with("." + EXTENSION):
			names.append(name.get_basename())
	return names


## Every readable save, newest first, as headers with their "path" added.
static func list_saves() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var folder := root()
	for slot in _slot_names():
		var path := folder.path_join(slot + "." + EXTENSION)
		var header := read_header(path)
		if header.is_empty():
			continue
		header["path"] = path
		header["slot"] = slot
		out.append(header)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.get("serial", 0)) > int(b.get("serial", 0)))
	return out


## Only canonical positive decimal slots belong to rotation. Do not open
## manual saves to allocate a new name, or overwrite a damaged slot.
static func _autosave_indices() -> Array[int]:
	var indices: Array[int] = []
	for slot in _slot_names(AUTOSAVE_PREFIX):
		var suffix := slot.trim_prefix(AUTOSAVE_PREFIX)
		# Leave room for the next generation in a signed 64-bit integer.
		if suffix.length() > 18 or not suffix.is_valid_int():
			continue
		var index := suffix.to_int()
		if index > 0 and suffix == str(index):
			indices.append(index)
	return indices


## A wall clock can move backwards between sessions. SAVE NOW always
## creates an entry, even beside an interrupted replacement.
static func next_manual_slot() -> String:
	var slot := "save-%d" % next_serial()
	while FileAccess.file_exists(slot_path(slot)):
		slot = "save-%d" % next_serial()
	return slot


static func next_autosave_slot() -> String:
	var indices := _autosave_indices()
	var next := 1 if indices.is_empty() else int(indices.max()) + 1
	while FileAccess.file_exists(slot_path(AUTOSAVE_PREFIX + str(next))):
		next += 1
	return AUTOSAVE_PREFIX + str(next)


## Retain five readable autosaves. An unreadable slot or a player file
## copied under an automatic name cannot cost the commander a recovery.
static func prune_autosaves() -> void:
	var indices := _autosave_indices()
	if indices.size() <= AUTOSAVE_KEEP:
		return
	indices.sort()
	var seen := 0
	for i in range(indices.size() - 1, -1, -1):
		var path := slot_path(AUTOSAVE_PREFIX + str(indices[i]))
		var header := read_header(path)
		if header.is_empty() or str(header.get("kind", "auto")) != "auto":
			continue
		seen += 1
		if seen > AUTOSAVE_KEEP:
			remove(path)


## A number that orders saves newest first across sessions: wall-clock seconds, then a counter
## within the second.
static var _last_serial := 0


static func next_serial() -> int:
	_last_serial = maxi(_last_serial + 1, int(Time.get_unix_time_from_system() * 1000.0))
	return _last_serial
