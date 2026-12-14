extends TestCase
## Main's test run sees the same files GitHub Pages will publish. Read the
## release manifest without loading a browser pack over the editor's resources.

func test_all_browser_downloads_match_the_loader_and_versioned_artwork() -> void:
	var page := FileAccess.get_file_as_string("res://docs/play/index.html")
	var pattern := RegEx.create_from_string("(?m)^const GODOT_CONFIG = (.+);$")
	var hit := pattern.search(page)
	assert_true(hit != null, "missing web loader configuration")
	if hit == null:
		return
	var config: Dictionary = JSON.parse_string(hit.get_string(1))
	var files: Dictionary = config.fileSizes
	var wanted := ["index.wasm", "index.pck", "models.pck", "portraits.pck"]
	for url: String in files:
		var name := url.get_slice("?", 0)
		assert_true(wanted.has(name), "extra or repeated web resource " + url)
		wanted.erase(name)
		var path := "res://docs/play/" + name
		var file := FileAccess.open(path, FileAccess.READ)
		assert_true(file != null, "missing download " + name)
		if file == null:
			continue
		assert_eq(file.get_length(), int(files[url]), "download size " + name)
		if name.ends_with(".pck"):
			assert_eq(file.get_buffer(4).get_string_from_ascii(), "GDPC", name)
			assert_eq(url, name + "?v=" + FileAccess.get_sha256(path).left(16), "web version " + name)
	assert_true(wanted.is_empty(), "missing downloads " + str(wanted))
