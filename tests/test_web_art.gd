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
	var artwork := ["models.pck", "models-2.pck", "portraits.pck"]
	var wanted := ["index.wasm", "index.pck"] + artwork
	var mounted: Array = []
	for path: String in WebArt.ART_PACKS:
		mounted.append(path.get_file())
	assert_eq(mounted, artwork, "the first autoload mounts each art pack in the manifest")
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


func test_the_browser_pack_marker_alone_does_not_make_a_scripted_session() -> void:
	var page := FileAccess.get_file_as_string("res://docs/play/index.html")
	var pattern := RegEx.create_from_string("(?m)^\\s*args:\\s*(\\[.+\\]),$")
	var hit := pattern.search(page)
	assert_true(hit != null, "missing web launcher arguments")
	if hit == null:
		return
	var flags: Array = JSON.parse_string(hit.get_string(1))
	var separator := flags.find("--")
	assert_true(separator > 0)
	var web := PackedStringArray(flags.slice(separator + 1))
	assert_eq(web, PackedStringArray([WebArt.PACK_ARGUMENT]))
	assert_true(Main.player_session(web, true, false), "the published launcher runs the player's settings and automatic saves")
	assert_true(Main.player_session(PackedStringArray(), false, false), "normal desktop launch")
	assert_true(not Main.player_session(web, false, false), "the desktop does not mount web art")
	assert_true(not Main.player_session(web, true, true), "a headless run never starts playback")
	assert_true(not Main.player_session(PackedStringArray(), false, true), "a script stays isolated without user flags")
	for flag in ["--seed=2", "--scenario=res://data/scenarios/northern_passage.json", "--start-paused", "--perf=2", "--future-option"]:
		assert_true(not Main.player_session(PackedStringArray([WebArt.PACK_ARGUMENT, flag]), true, false), flag)
		assert_true(not Main.player_session(PackedStringArray([flag, WebArt.PACK_ARGUMENT]), true, false), flag)
