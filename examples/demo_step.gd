@tool
extends Resource
## One step of a demo item: a value, an icon and a 3D model.

@export var display_name := "Step"
@export_range(0.0, 100.0, 0.5) var amount := 0.0
@export var cost := 0
@export var icon: Texture2D
@export var model: PackedScene
