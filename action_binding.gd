@tool
class_name TweakActionBinding
extends Resource
## One input action and what triggers it (part of a TweakInputBindings).
## Keys use PHYSICAL positions (WASD stays under the same fingers on AZERTY:
## it becomes ZQSD automatically).

@export var action: StringName
## Key names as understood by OS.find_keycode_from_string ("W", "Space", "Shift", "F1"...).
@export var keys: PackedStringArray = []
## MouseButton indices (1 left, 2 right, 3 middle, 4 / 5 wheel up / down, 8 / 9 side).
@export var mouse_buttons: PackedInt32Array = []
## Mouse movement: 0 = horizontal, 1 = vertical, -1 = none. With mouse_axis_sign
## (+1 right / down, -1 left / up). Not an InputMap event (Godot has none for
## motion): read it with TweakInputBindings.mouse_vector().
@export var mouse_axis := -1
@export var mouse_axis_sign := 1.0
## JoyButton indices (0 A, 1 B, 2 X, 3 Y, 4 Back, 6 Start, 7 L3, 8 R3, 9 LB, 10 RB).
@export var joy_buttons: PackedInt32Array = []
## JoyAxis index (0 LX, 1 LY, 2 RX, 3 RY, 4 LT, 5 RT), -1 = none.
@export var joy_axis := -1
@export var joy_axis_sign := 1.0
@export var deadzone := 0.25


const MOUSE_NAMES := {1: "Mouse Left", 2: "Mouse Right", 3: "Mouse Middle", 4: "Wheel Up", 5: "Wheel Down",
		6: "Wheel Left", 7: "Wheel Right", 8: "Mouse 4", 9: "Mouse 5"}
## Mouse movement names: [axis, sign] -> text (typed forms "Mouse X+" etc. also work).
const MOTION_NAMES := {"Mouse →": [0, 1.0], "Mouse ←": [0, -1.0], "Mouse ↓": [1, 1.0], "Mouse ↑": [1, -1.0]}
const MOTION_TYPED := {"mouse x+": [0, 1.0], "mouse x-": [0, -1.0], "mouse y+": [1, 1.0], "mouse y-": [1, -1.0],
		"mouse right move": [0, 1.0], "mouse left move": [0, -1.0], "mouse down": [1, 1.0], "mouse up": [1, -1.0]}


static func mouse_name(button: int) -> String:
	return MOUSE_NAMES.get(button, "Mouse %d" % button)


static func motion_name(axis: int, sgn: float) -> String:
	for k in MOTION_NAMES:
		if MOTION_NAMES[k][0] == axis and signf(MOTION_NAMES[k][1]) == signf(sgn):
			return k
	return ""


## Keyboard + mouse as one list of names: ["E", "Mouse Left", "Mouse →"].
func input_names() -> PackedStringArray:
	var out := keys.duplicate()
	for mb in mouse_buttons:
		out.append(mouse_name(mb))
	if mouse_axis >= 0:
		out.append(motion_name(mouse_axis, mouse_axis_sign))
	return out


## Parses names like input_names() gives (keys, mouse buttons, mouse movement) into
## {keys, mouse_buttons, mouse_axis, mouse_axis_sign}. Unknown names stay in keys
## (the bindings editor flags them).
static func parse_names(names: PackedStringArray) -> Dictionary:
	var k := PackedStringArray()
	var mb := PackedInt32Array()
	var axis := -1
	var sgn := 1.0
	for raw in names:
		var n := raw.strip_edges()
		if n == "":
			continue
		var low := n.to_lower()
		var found := false
		for b in MOUSE_NAMES:
			if (MOUSE_NAMES[b] as String).to_lower() == low:
				if not mb.has(b):
					mb.append(b)
				found = true
		if not found and (MOTION_NAMES.has(n) or MOTION_TYPED.has(low)):
			var m: Array = MOTION_NAMES[n] if MOTION_NAMES.has(n) else MOTION_TYPED[low]
			axis = m[0]
			sgn = m[1]
			found = true
		if not found and not k.has(n):
			k.append(n)
	return {&"keys": k, &"mouse_buttons": mb, &"mouse_axis": axis, &"mouse_axis_sign": sgn}


## "E / pad X" style text for prompts ("Press E to open").
func prompt(with_pad := true) -> String:
	var parts := PackedStringArray()
	if not keys.is_empty():
		parts.append(keys[0])
	elif not mouse_buttons.is_empty():
		parts.append(mouse_name(mouse_buttons[0]))
	if with_pad:
		var pad := TweakBindingsWidget.pad_label(self)
		if pad != "—":
			parts.append("pad " + pad)
	return " / ".join(parts) if not parts.is_empty() else "unbound"
