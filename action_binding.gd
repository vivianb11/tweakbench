@tool
class_name KitActionBinding
extends Resource
## One input action and what triggers it (part of a KitInputBindings).
## Keys use PHYSICAL positions (WASD stays under the same fingers on AZERTY:
## it becomes ZQSD automatically).

@export var action: StringName
## Key names as understood by OS.find_keycode_from_string ("W", "Space", "Shift", "F1"...).
@export var keys: PackedStringArray = []
@export var mouse_buttons: PackedInt32Array = []
## JoyButton indices (0 A, 1 B, 2 X, 3 Y, 4 Back, 6 Start, 7 L3, 8 R3, 9 LB, 10 RB).
@export var joy_buttons: PackedInt32Array = []
## JoyAxis index (0 LX, 1 LY, 2 RX, 3 RY, 4 LT, 5 RT), -1 = none.
@export var joy_axis := -1
@export var joy_axis_sign := 1.0
@export var deadzone := 0.25


## "E / pad X" style text for prompts ("Press E to open").
func prompt(with_pad := true) -> String:
	var parts := PackedStringArray()
	if not keys.is_empty():
		parts.append(keys[0])
	if with_pad:
		var pad := KitBindingsWidget.pad_label(self)
		if pad != "—":
			parts.append("pad " + pad)
	return " / ".join(parts) if not parts.is_empty() else "unbound"
