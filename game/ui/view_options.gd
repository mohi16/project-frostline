class_name ViewOptions
extends RefCounted
## QOL-D: how the player chose to look at the world. Not game state (never saved, never read by the
## simulation).

## H toggles it: heat coverage rings, the fires' warm circles and the heat details panel. Off by
## default; the normal view shows warmth through thawed ground and firelight.
static var heat_overlay: bool = false
