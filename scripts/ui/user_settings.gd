class_name UserSettings
extends RefCounted
## The player's interface, sound and display preferences share one ConfigFile.
## Tests use a scratch path. Scripted runs can read preferences without writing them.

const DEFAULT_PATH := "user://settings.cfg"
const StagedFile := preload("res://scripts/core/staged_file.gd")

static var path := DEFAULT_PATH
static var writable := true


## A missing file is a new profile. An unreadable one must not be overwritten
## with an incomplete profile when changing just one setting.
static func read_config() -> ConfigFile:
	var cfg := ConfigFile.new()
	var source := StagedFile.readable_path(path)
	if FileAccess.file_exists(source) and cfg.load(source) != OK:
		return null
	return cfg


static func write_config(cfg: ConfigFile) -> bool:
	if not writable or not path.begins_with("user://") or cfg == null:
		return false
	return StagedFile.write(path, cfg.encode_to_text().to_utf8_buffer()) == OK


static func get_value(section: String, key: String, fallback: Variant) -> Variant:
	var cfg := read_config()
	return cfg.get_value(section, key) if cfg != null and cfg.has_section_key(section, key) else fallback


static func has_value(section: String, key: String) -> bool:
	var cfg := read_config()
	return cfg != null and cfg.has_section_key(section, key)


static func has_section(section: String) -> bool:
	var cfg := read_config()
	return cfg != null and cfg.has_section(section)


static func set_value(section: String, key: String, value: Variant) -> bool:
	if not writable or not path.begins_with("user://"):
		return false
	var cfg := read_config()
	if cfg == null:
		return false
	cfg.set_value(section, key, value)
	return write_config(cfg)
