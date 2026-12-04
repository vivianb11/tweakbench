@tool
class_name TweakDragCancel
extends RefCounted
## Blender-style cancel: while dragging a value with the left button, a right-click
## (or Escape) puts it back where it was and ends the drag.
##
##   TweakDragCancel.attach(slider)            # any Range: HSlider, SpinBox, EditorSpinSlider
##   TweakDragCancel.attach(ctrl, get_value, set_value)   # custom drags (Callables)
##
## TweakParamForm does it for every number field. The restored value goes through the
## control's normal value_changed, so form / undo see a drag that ended where it began.

## Watches `c`: Range controls need no Callables.
static func attach(c: Control, getter := Callable(), setter := Callable()) -> void:
	if not getter.is_valid() and c is Range:
		getter = func() -> float: return (c as Range).value
		setter = func(v: float) -> void: (c as Range).value = v
	var state := {"down": false, "start": null, "cancelled": false}
	c.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				state.down = true
				state.cancelled = false
				state.start = getter.call()
			else:
				state.down = false
				if state.cancelled:
					# Let the release through (it ends the control's own drag), then make
					# sure nothing moved after the cancel.
					setter.call(state.start)
					state.cancelled = false
			return
		var cancel_key: bool = e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_ESCAPE
		if state.down and not state.cancelled and ((mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT) or cancel_key):
			state.cancelled = true
			setter.call(state.start)
			c.accept_event()
		elif state.cancelled and (e is InputEventMouseMotion or (mb and mb.button_index == MOUSE_BUTTON_RIGHT)):
			c.accept_event())  # the value stays put until the button is released
