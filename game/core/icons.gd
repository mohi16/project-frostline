class_name Icons
extends RefCounted
## Resource and heat icons (Phase 8D readability pass): one SVG per id in assets/icons.

const DIR: String = "res://assets/icons/"


static func path(id: String) -> String:
	return DIR + id + ".svg"


static func texture(id: String) -> Texture2D:
	return load(path(id)) if ResourceLoader.exists(path(id)) else null


## Inline image for a RichTextLabel with BBCode.
static func bbcode(id: String, size: int) -> String:
	return "[img=%dx%d]%s[/img]" % [size, size, path(id)] if ResourceLoader.exists(path(id)) else id.capitalize()
