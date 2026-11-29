extends RefCounted
## Stages bytes beside their destination. The previous complete version remains readable if
## a Windows process stops between moving the old file aside and publishing the new one.

const PREVIOUS := ".previous"


static func readable_path(path: String) -> String:
	path = path.trim_suffix(PREVIOUS)
	if not FileAccess.file_exists(path) and FileAccess.file_exists(path + PREVIOUS):
		return path + PREVIOUS
	return path


static func write(path: String, body: PackedByteArray, prefix := PackedByteArray()) -> Error:
	path = path.trim_suffix(PREVIOUS)
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var temporary := "%s.%d.%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var written := (prefix.is_empty() or file.store_buffer(prefix)) and file.store_buffer(body)
	file.close()
	if written and FileAccess.get_size(temporary) == prefix.size() + body.size():
		err = publish(temporary, path, OS.has_feature("windows"))
	else:
		err = ERR_FILE_CANT_WRITE
	if err != OK:
		DirAccess.remove_absolute(temporary)
	return err


static func publish(temporary: String, path: String, protect_existing: bool) -> Error:
	var previous := path + PREVIOUS
	# On Windows Godot deletes an existing destination before its rename. Give the old save
	# its own name first. On POSIX and web, rename directly replaces the slot atomically.
	if protect_existing and FileAccess.file_exists(path):
		var moved := DirAccess.rename_absolute(path, previous)
		if moved != OK:
			return moved
	var err := DirAccess.rename_absolute(temporary, path)
	if FileAccess.file_exists(previous):
		if err == OK:
			DirAccess.remove_absolute(previous)
		elif not FileAccess.file_exists(path):
			DirAccess.rename_absolute(previous, path)
	return err
