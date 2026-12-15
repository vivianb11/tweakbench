@tool
extends Resource
## Dummy resource of the Tweakbench demo: many fields, most left at their neutral
## default, and a list of steps.

@export var display_name := "Item"
@export var icon: Texture2D
@export_multiline var notes := ""

@export_group("Size")
@export_range(0.1, 10.0, 0.1, "suffix:x") var scale_mult := 1.0
@export var offset := Vector3.ZERO
@export_subgroup("Limits")
@export var min_value := 0.0
@export var max_value := 0.0

@export_group("Timing")
@export_range(0.0, 10.0, 0.05, "suffix:s") var delay := 0.0
@export var repeat := false
@export var tint := Color.WHITE

@export_group("Steps")
@export var steps: Array[Resource] = []
