class_name ResourceColors
extends RefCounted
## Placeholder colour per resource id, shared by the backpack stack and the HUD.

const BY_ID: Dictionary[String, Color] = {
	"wood": Color(0.62, 0.4, 0.22),
	"stone": Color(0.6, 0.64, 0.7),
	"food": Color(0.85, 0.2, 0.25),
}
const FALLBACK: Color = Color(1, 0, 1)


static func of(resource_id: String) -> Color:
	return BY_ID.get(resource_id, FALLBACK)
