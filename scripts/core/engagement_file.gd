extends RefCounted
## Engagement file format. Writing, loading and listing use the same limits.
## A listing verifies the whole file in blocks and keeps only the header.
## Only load retains compressed data. No Variant is decoded until the SHA-256
## of both lengths, header and engagement matches the stored digest.

const StagedFile := preload("res://scripts/core/staged_file.gd")
const MAGIC := "NFC-ENGAGEMENT"
const FILE_FORMAT := 2
const MAX_ENGAGEMENT_BYTES := 256 * 1024 * 1024
# Zstandard can expand incompressible input by up to 1/256 at this size.
const MAX_PACKED_BYTES := MAX_ENGAGEMENT_BYTES + (MAX_ENGAGEMENT_BYTES >> 8)
const BLOCK_BYTES := 128 * 1024
const INCOMPLETE := "The save file is damaged (incomplete)"
const CHECKSUM := "The save file is damaged (checksum does not match)"

var header: Dictionary = {}
var error := ""
var _stream: FileAccess
var _hash := HashingContext.new()
var _expected: PackedByteArray
var _header_bytes: PackedByteArray
var _raw_size := 0
var _remaining := 0


## Read bounded lengths only. Keep the header opaque until the last block.
func _init(path: String) -> void:
	_stream = FileAccess.open(StagedFile.readable_path(path), FileAccess.READ)
	if _stream == null:
		error = "No saved engagement there"
		return
	error = _begin()
	if error != "":
		_stream = null


func _begin() -> String:
	var magic := MAGIC.to_utf8_buffer()
	var lead := magic.size() + 1 + 32
	if _stream.get_length() < lead or _stream.get_buffer(magic.size()) != magic:
		return "Not a saved engagement"
	var format := _stream.get_8()
	if format > FILE_FORMAT:
		return "Saved by a newer version of the game"
	if format < FILE_FORMAT:
		return "The save file is from an earlier test build and cannot be read"
	_expected = _stream.get_buffer(32)
	if _hash.start(HashingContext.HASH_SHA256) != OK:
		return "Cannot check this save"
	var size := _take(4)
	if size.size() != 4:
		return INCOMPLETE
	var length := size.decode_u32(0)
	if not valid_size(length) or length + 8 > _left():
		return "The save file is damaged (header)"
	_header_bytes = _take(length)
	var lengths := _take(8)
	if _header_bytes.size() != length or lengths.size() != 8:
		return INCOMPLETE
	_raw_size = lengths.decode_u32(0)
	_remaining = lengths.decode_u32(4)
	if not valid_size(_raw_size) or _remaining <= 0 or _remaining > MAX_PACKED_BYTES or _remaining != _left():
		return INCOMPLETE
	return ""


func _left() -> int:
	return _stream.get_length() - _stream.get_position()


func _take(count: int) -> PackedByteArray:
	var chunk := _stream.get_buffer(count)
	if chunk.size() != count or _hash.update(chunk) != OK:
		return PackedByteArray()
	return chunk


## Read up to one block of a listing. A synchronous load takes the entire
## remaining payload in one pass, without copying the prefix or header.
func _verify(count: int) -> PackedByteArray:
	var chunk := _take(count)
	if chunk.size() != count:
		error = INCOMPLETE
	else:
		_remaining -= count
		if _remaining > 0:
			return chunk
		error = _finish()
	_stream = null
	return chunk


func _finish() -> String:
	if _hash.finish() != _expected:
		return CHECKSUM
	var decoded: Variant = bytes_to_var(_header_bytes)
	if not decoded is Dictionary or not _valid_header(decoded):
		return INCOMPLETE
	header = decoded
	return ""


## Old files can lack these fields. A malformed sort key or date must
## never reach integer conversion in the middle of rendering a list.
static func _valid_header(info: Dictionary) -> bool:
	for key in ["serial", "created_unix"]:
		var number: Variant = info.get(key, 0)
		if not number is int and not (number is float and is_finite(number)):
			return false
	return true


## Identity of the saved generation. The list remembers it only after
## checking the whole file. A confirmation can re-read just the prefix
## and header to catch another writer replacing the selected slot.
func generation() -> PackedByteArray:
	return _expected if error == "" else PackedByteArray()


func step() -> bool:
	if _stream != null:
		_verify(mini(BLOCK_BYTES, _remaining))
	return _stream == null


func finish_header() -> Dictionary:
	while not step():
		pass
	return header


## A load always starts with a fresh reader, even after checking a listing.
func read() -> Dictionary:
	if error != "":
		return {"error": error}
	var packed := _verify(_remaining)
	if error != "":
		return {"error": error}
	var raw := packed.decompress(_raw_size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != _raw_size:
		return {"error": "The save file is damaged (does not decompress)"}
	var payload: Variant = bytes_to_var(raw)
	if not payload is Dictionary or not (payload as Dictionary).get("simulation") is Dictionary:
		return {"error": INCOMPLETE}
	return {"header": header, "payload": payload, "error": ""}


static func encode(payload: Dictionary) -> PackedByteArray:
	if not payload.get("simulation") is Dictionary:
		return PackedByteArray()
	return var_to_bytes(payload)


static func valid_size(size: int) -> bool:
	return size > 0 and size <= MAX_ENGAGEMENT_BYTES


## The file's body: the header and the compressed engagement, each behind its length.
static func pack(header: Dictionary, raw: PackedByteArray) -> PackedByteArray:
	# A pack the reader would refuse must never reach the staged writer.
	if not valid_size(raw.size()) or not _valid_header(header):
		return PackedByteArray()
	var packed := raw.compress(FileAccess.COMPRESSION_ZSTD)
	var header_bytes := var_to_bytes(header)
	if packed.is_empty() or packed.size() > MAX_PACKED_BYTES or not valid_size(header_bytes.size()):
		return PackedByteArray()
	var body := StreamPeerBuffer.new()
	body.put_u32(header_bytes.size())
	body.put_data(header_bytes)
	body.put_u32(raw.size())
	body.put_u32(packed.size())
	body.put_data(packed)
	return body.data_array


static func store_file(path: String, body: PackedByteArray) -> String:
	if body.is_empty():
		return "Cannot encode this engagement (save limit %d MiB before compression)" % (MAX_ENGAGEMENT_BYTES >> 20)
	var prefix := MAGIC.to_utf8_buffer()
	prefix.append(FILE_FORMAT)
	prefix.append_array(_digest(body))
	var err := StagedFile.write(path, body, prefix)
	if err == FAILED:
		return "Check free space and write access to the save folder"
	return "" if err == OK else "Cannot finish the save (%s)" % error_string(err)


static func _digest(bytes: PackedByteArray) -> PackedByteArray:
	var hashing := HashingContext.new()
	hashing.start(HashingContext.HASH_SHA256)
	hashing.update(bytes)
	return hashing.finish()
