extends Node
## First autoload. The browser places the two art packs beside the main
## pack in its virtual filesystem. All native exports use a single pack.

func _init() -> void:
	if not OS.has_feature("web") or not OS.get_cmdline_user_args().has("--web-art"):
		return
	for file in ["/models.pck", "/portraits.pck"]:
		if not ProjectSettings.load_resource_pack(file, false):
			push_error("Cannot open fleet artwork " + file)
