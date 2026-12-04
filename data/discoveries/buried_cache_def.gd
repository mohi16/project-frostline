class_name BuriedCacheDef
extends Resource
## A supply cache buried under the snow, revealed the first time the frost line thaws its ground.

@export var id: String = ""
@export var display_name: String = ""
## What the cache holds, milli-units per resource. Collected by walking over it once revealed.
@export var contents_milli: Dictionary[String, int] = {}
