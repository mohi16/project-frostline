class_name BuriedCacheDef
extends Resource
## A supply cache buried under the snow, revealed the first time the frost line thaws its ground.

@export var id: String = ""
@export var display_name: String = ""
## What the cache holds, milli-units per resource. Collected by walking over it once revealed.
@export var contents_milli: Dictionary[String, int] = {}
## P3: salvage on the surface (a ruin, an abandoned camp): visible and searchable from the start,
## no thaw needed.
@export var on_surface: bool = false
## P3: blueprints and items found with it ("blueprint_sled", "geothermal_regulator"), granted the first
## time anything is taken. Must also be listed in ThawDiscoveries.KNOWN_FINDS.
@export var finds: Array[String] = []
