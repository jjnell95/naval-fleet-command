extends Node
## First autoload. The browser places the art packs beside the main
## pack in its virtual filesystem. All native exports use a single pack.

const PACK_ARGUMENT := "--web-art"
const ART_PACKS := ["/models.pck", "/models-2.pck", "/portraits.pck"]


func _init() -> void:
	if not OS.has_feature("web") or not OS.get_cmdline_user_args().has(PACK_ARGUMENT):
		return
	for file in ART_PACKS:
		if not ProjectSettings.load_resource_pack(file, false):
			push_error("Cannot open fleet artwork " + file)
