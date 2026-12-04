@tool
class_name TweakBindingsWidget
extends VBoxContainer
## TweakParamForm widget kind &"bindings": edits a set of input bindings, one row per
## action (keys text, "+ Press" key / pad capture, controller drop-down, stick
## deadzone, reset to the saved binding) with conflict warnings. Edits go through
## the form (undo / redo).
##   TweakBindingsWidget.register()
##   TweakParam.custom(&"bindings", input_bindings, &"actions", "Actions")
##   TweakBindingsWidget.snapshot(input_bindings)     # after loading / saving it (reset target)
##
## Edits a TweakInputBindings (or any resource whose `actions` array holds objects
## with these properties):
##   action: StringName · keys: PackedStringArray (OS key names) · mouse_buttons:
##   PackedInt32Array · mouse_axis: int (-1 none) · mouse_axis_sign: float ·
##   joy_buttons: PackedInt32Array · joy_axis: int (-1 none) · joy_axis_sign: float ·
##   deadzone: float
## Keyboard and mouse share one text field: "E, Mouse Left, Wheel Up, Mouse →".

## Pad binding labels.
const PAD_BTN := {0: "A", 1: "B", 2: "X", 3: "Y", 9: "LB", 10: "RB", 7: "L3", 8: "R3",
		4: "Back", 6: "Start", 11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}
const PAD_AX := ["LX", "LY", "RX", "RY", "LT", "RT"]
const _AXIS_ID0 := 100  # menu ids: buttons use their JoyButton index, axes 100 + 2*axis + (sign < 0)
const BIND_PROPS := [&"keys", &"mouse_buttons", &"mouse_axis", &"mouse_axis_sign", &"joy_buttons", &"joy_axis", &"joy_axis_sign", &"deadzone"]
## Mouse travel (px, one direction) that counts as "move the mouse" while listening.
const MOTION_THRESHOLD := 80.0

## Bindings as last loaded / saved (their class default is empty, so reset = revert).
static var _saved := {}  # action object -> {prop: value}
static var _saved_of: Object

var form: TweakParamForm
var bindings: Object

var _listen_action: Object
var _listen_btn: Button
var _listen_pad_only := false
var _listen_text := ""
var _motion := Vector2.ZERO
var _pad_base := {}  # device -> {buttons: [...held], axes: [...rest values]} when listening starts


static func register() -> void:
	TweakParamForm.register_widget(&"bindings", func(f: TweakParamForm, p: TweakParam, slot: VBoxContainer) -> void:
		var w := TweakBindingsWidget.new()
		w.form = f
		w.bindings = p.target
		slot.add_child(w)
		w.build())


## Remembers the saved state of `b` (call after loading / saving it).
static func snapshot(b: Object) -> void:
	_saved.clear()
	_saved_of = b
	if b == null:
		return
	for ab in b.actions:
		if ab:
			var d := {}
			for p in BIND_PROPS:
				var v: Variant = ab.get(p)
				d[p] = v.duplicate() if v is PackedStringArray or v is PackedInt32Array or v is Array else v
			_saved[ab] = d


func _exit_tree() -> void:
	stop_listen()


func build() -> void:
	set_process(false)
	if bindings == null:
		return
	if _saved_of != bindings:
		snapshot(bindings)
	for ab: Object in bindings.actions:
		if ab:
			_build_row(ab)


func _build_row(ab: Object) -> void:
	var name := String(ab.action)
	var p := TweakParam.custom(&"_binding", ab, &"keys", name.capitalize())
	p.tooltip = name
	var h := form.row(self, p)
	# Every input of the action as a tag: [icon name ✕] (✕ on hover removes it).
	var tags := TweakTagList.new()
	tags.empty_text = "unbound – use + Press"
	tags.tooltip_text = "Inputs of '%s'. Hover a tag and click ✕ to remove it; + Press adds one." % name
	var shown := [""]
	var show_tags := func() -> void:
		var list := tags_of(ab)
		var sig := str(list.map(func(t: Dictionary) -> String: return "%s|%s" % [t.text, t.get("warn", false)]))
		if sig != shown[0]:
			shown[0] = sig
			tags.set_tags(list)
	show_tags.call()
	h.add_child(tags)
	var listen := Button.new()
	listen.text = "+ Press"
	listen.custom_minimum_size.x = 110
	listen.tooltip_text = "Click, then press a key, click a mouse button (or wheel), move the mouse,\nor press a pad button / stick to add it.\nEsc or clicking this button again cancels."
	listen.pressed.connect(func() -> void: toggle_listen(ab, listen))
	h.add_child(listen)
	var pad := _pad_menu(ab)
	h.add_child(pad)
	# Stick deadzone inline (axis bindings only) so each action stays one row.
	var dz := form.make_spin(TweakParam.num(ab, &"deadzone", "dz").limits(0.0, 0.95, 0.01).strict())
	dz.set(&"label", "dz")
	dz.custom_minimum_size.x = 110
	dz.size_flags_horizontal = SIZE_FILL
	dz.tooltip_text = "Stick deadzone"
	dz.value = ab.deadzone
	dz.value_changed.connect(func(v: float) -> void: form.commit(ab, &"deadzone", v, name + " deadzone"))
	h.add_child(dz)
	p.label = name + " binding"
	form.add_reset(h, p, func() -> Dictionary: return _saved.get(ab, {}), "saved", func(d: Dictionary) -> String:
		var n := names(d)
		return "%s · pad %s" % [", ".join(n) if not n.is_empty() else "no key", pad_label(d)])
	var bad := Label.new()
	bad.add_theme_color_override(&"font_color", Color(1, 0.42, 0.36))
	bad.add_theme_font_size_override(&"font_size", 12)
	add_child(bad)
	form.on_refresh(func() -> void:
		if not is_instance_valid(tags):
			return
		show_tags.call()
		dz.set_value_no_signal(ab.deadzone)
		dz.modulate.a = 1.0 if ab.joy_axis >= 0 else 0.0
		dz.set(&"read_only", ab.joy_axis < 0)
		var issues := _issues(ab)
		bad.text = "⚠ " + ", ".join(issues) if not issues.is_empty() else ""
		bad.visible = bad.text != "")


func _issues(ab: Object) -> PackedStringArray:
	var issues := PackedStringArray()
	for k in ab.keys:
		if OS.find_keycode_from_string(k) == KEY_NONE:
			issues.append("unknown key " + k)
		for other: Object in bindings.actions:
			if other and other != ab and other.keys.has(k):
				issues.append("%s also used by %s" % [k, String(other.action).capitalize()])
	for mb in _arr(ab, &"mouse_buttons"):
		for other: Object in bindings.actions:
			if other and other != ab and _arr(other, &"mouse_buttons").has(mb):
				issues.append("%s also used by %s" % [TweakActionBinding.mouse_name(mb), String(other.action).capitalize()])
	var ax: Variant = ab.get(&"mouse_axis")
	if ax != null and int(ax) >= 0:
		for other: Object in bindings.actions:
			if other and other != ab and other.get(&"mouse_axis") == ax and signf(other.mouse_axis_sign) == signf(ab.mouse_axis_sign):
				issues.append("%s also used by %s" % [TweakActionBinding.motion_name(ax, ab.mouse_axis_sign), String(other.action).capitalize()])
	for j in ab.joy_buttons:
		for other: Object in bindings.actions:
			if other and other != ab and other.joy_buttons.has(j):
				issues.append("pad %s also used by %s" % [PAD_BTN.get(j, "B%d" % j), String(other.action).capitalize()])
	if ab.joy_axis >= 0:
		for other: Object in bindings.actions:
			if other and other != ab and other.joy_axis == ab.joy_axis and (ab.joy_axis >= 4 or signf(other.joy_axis_sign) == signf(ab.joy_axis_sign)):
				issues.append("pad %s also used by %s" % [axis_name(ab.joy_axis, ab.joy_axis_sign), String(other.action).capitalize()])
	return issues


# ------------------------------------------------------------------ "press a key / pad" capture

func is_listening() -> bool:
	return _listen_action != null


func toggle_listen(ab: Object, btn: Button, pad_only := false) -> void:
	var same := _listen_action == ab and _listen_pad_only == pad_only
	stop_listen()
	if same:
		return
	_listen_action = ab
	_listen_btn = btn
	_listen_pad_only = pad_only
	_listen_text = btn.text
	btn.text = "Press a pad button / stick…" if pad_only else "Press / click / move…"
	_motion = Vector2.ZERO
	btn.add_theme_color_override(&"font_color", TweakFormStyle.ACCENT)
	# Ignore whatever is already held / the stick rest positions.
	_pad_base.clear()
	for dev in Input.get_connected_joypads():
		var held := []
		for j in JOY_BUTTON_SDL_MAX:
			if Input.is_joy_button_pressed(dev, j):
				held.append(j)
		var axes := []
		for a in PAD_AX.size():
			axes.append(Input.get_joy_axis(dev, a))
		_pad_base[dev] = {&"buttons": held, &"axes": axes}
	set_process(true)


func stop_listen() -> void:
	if _listen_btn and is_instance_valid(_listen_btn):
		_listen_btn.text = _listen_text
		_listen_btn.remove_theme_color_override(&"font_color")
	_listen_action = null
	_listen_btn = null
	_listen_pad_only = false
	set_process(false)


## Polls connected controllers while listening (works even if the editor does
## not route joypad events to this screen).
func _process(_dt: float) -> void:
	if _listen_action == null or not is_visible_in_tree():
		return
	for dev in Input.get_connected_joypads():
		var base: Dictionary = _pad_base.get(dev, {&"buttons": [], &"axes": [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]})
		for j in JOY_BUTTON_SDL_MAX:
			if Input.is_joy_button_pressed(dev, j) and not base.buttons.has(j):
				_add_pad_button(_listen_action, j)
				stop_listen()
				return
		for a in PAD_AX.size():
			var d := Input.get_joy_axis(dev, a) - float(base.axes[a])
			if absf(d) > 0.6:
				_set_pad_axis(_listen_action, a, 1.0 if a >= 4 else signf(d))
				stop_listen()
				return


## While listening, the next key (physical position, like the game) or pad button
## is added to the binding instead of reaching the editor.
func _input(event: InputEvent) -> void:
	if _listen_action == null or not is_visible_in_tree():
		return
	var ab := _listen_action
	if event is InputEventMouseButton and not _listen_pad_only and event.pressed:
		# A click on the listening button itself cancels; any other click / wheel is captured.
		if _listen_btn and is_instance_valid(_listen_btn) and _listen_btn.get_global_rect().has_point(_listen_btn.get_global_mouse_position()) \
				and event.button_index == MOUSE_BUTTON_LEFT:
			stop_listen()
		else:
			var mbs: PackedInt32Array = _arr(ab, &"mouse_buttons").duplicate()
			if not mbs.has(event.button_index):
				mbs.append(event.button_index)
				form.commit(ab, &"mouse_buttons", mbs, String(ab.action) + " mouse button")
			stop_listen()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion and not _listen_pad_only:
		_motion += (event as InputEventMouseMotion).relative
		var big := 0 if absf(_motion.x) >= absf(_motion.y) else 1
		if absf(_motion[big]) >= MOTION_THRESHOLD:
			form.commit_many(ab, {&"mouse_axis": big, &"mouse_axis_sign": signf(_motion[big])}, String(ab.action) + " mouse movement")
			stop_listen()
		return
	if event is InputEventKey and _listen_pad_only:
		if event.pressed and event.keycode == KEY_ESCAPE:
			stop_listen()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		stop_listen()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode if event.physical_keycode != KEY_NONE else event.keycode
		var key_name := OS.get_keycode_string(code)
		if key_name != "" and OS.find_keycode_from_string(key_name) != KEY_NONE:
			if not ab.keys.has(key_name):
				var keys: PackedStringArray = ab.keys.duplicate()
				keys.append(key_name)
				form.commit(ab, &"keys", keys, String(ab.action) + " keys")
			stop_listen()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		_add_pad_button(ab, event.button_index)
		stop_listen()
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6 and event.axis < PAD_AX.size():
		_set_pad_axis(ab, event.axis, 1.0 if event.axis >= 4 else signf(event.axis_value))
		stop_listen()
		get_viewport().set_input_as_handled()


func _add_pad_button(ab: Object, j: int) -> void:
	if not ab.joy_buttons.has(j):
		var jb: PackedInt32Array = ab.joy_buttons.duplicate()
		jb.append(j)
		form.commit(ab, &"joy_buttons", jb, String(ab.action) + " pad button")


func _set_pad_axis(ab: Object, axis: int, sgn: float) -> void:
	if ab.joy_axis == axis and (axis < 0 or signf(ab.joy_axis_sign) == sgn):
		return
	form.commit_many(ab, {&"joy_axis": axis, &"joy_axis_sign": sgn if axis >= 0 else ab.joy_axis_sign},
			String(ab.action) + " pad axis")


# ------------------------------------------------------------------ tags

## Icon tints: quiet, just enough to tell keys, mouse and controller apart.
const C_KEY := Color(0.85, 0.85, 0.9, 0.75)
const C_MOUSE := Color(0.72, 0.82, 1.0, 0.85)
const C_PAD := Color(0.72, 0.92, 0.76, 0.85)


## The action's inputs as TweakTagList tags: kind icon, name, ✕ removes it (undoable).
func tags_of(ab: Object) -> Array:
	var out := []
	var label := String(ab.action)
	for k: String in ab.keys:
		var bad := OS.find_keycode_from_string(k) == KEY_NONE
		out.append(_tag(k, C_KEY, &"KeyboardPhysical", "K", "Key" + (" (unknown name!)" if bad else ""), bad,
				func() -> void:
					var a: PackedStringArray = ab.keys.duplicate()
					a.remove_at(a.find(k))
					form.commit(ab, &"keys", a, "%s: remove %s" % [label, k])))
	for mb in _arr(ab, &"mouse_buttons"):
		var n := TweakActionBinding.mouse_name(mb)
		out.append(_tag(n, C_MOUSE, &"Mouse", "M", "Mouse button", false,
				func() -> void:
					var a: PackedInt32Array = _arr(ab, &"mouse_buttons").duplicate()
					a.remove_at(a.find(mb))
					form.commit(ab, &"mouse_buttons", a, "%s: remove %s" % [label, n])))
	var ax: Variant = ab.get(&"mouse_axis")
	if ax != null and int(ax) >= 0:
		var n := TweakActionBinding.motion_name(int(ax), ab.mouse_axis_sign)
		out.append(_tag(n, C_MOUSE, &"Mouse", "M", "Mouse movement", false,
				func() -> void: form.commit(ab, &"mouse_axis", -1, "%s: remove %s" % [label, n])))
	for j in ab.joy_buttons:
		var n: String = PAD_BTN.get(j, "B%d" % j)
		out.append(_tag(n, C_PAD, &"JoyButton", "P", "Controller button", false,
				func() -> void:
					var a: PackedInt32Array = ab.joy_buttons.duplicate()
					a.remove_at(a.find(j))
					form.commit(ab, &"joy_buttons", a, "%s: remove pad %s" % [label, n])))
	if ab.joy_axis >= 0:
		var n := axis_name(ab.joy_axis, ab.joy_axis_sign)
		out.append(_tag(n, C_PAD, &"JoyAxis", "P", "Controller stick / trigger", false,
				func() -> void: _set_pad_axis(ab, -1, 1.0)))
	return out


static func _tag(text: String, col: Color, icon: StringName, prefix: String, tip: String, warn: bool, rm: Callable) -> Dictionary:
	var t := {"text": text, "icon_color": col, "tip": tip, "warn": warn, "on_remove": rm, "prefix": prefix}
	var tex := kind_icon(icon)
	if tex:
		t.icon = tex
	return t


## Editor icon of an input kind (null outside the editor: tags show a K / M / P letter).
static func kind_icon(icon: StringName) -> Texture2D:
	if not Engine.is_editor_hint():
		return null
	var th := EditorInterface.get_editor_theme()
	if th == null:
		return null
	# The Input Map dialog's icons; "KeyboardPhysical" falls back to "Keyboard".
	for n in [icon, &"Keyboard" if icon == &"KeyboardPhysical" else icon]:
		if th.has_icon(n, &"EditorIcons"):
			return th.get_icon(n, &"EditorIcons")
	return null


# ------------------------------------------------------------------ keyboard + mouse names

## Keys, mouse buttons and mouse movement of a binding (object or {prop: value}) as names.
static func names(ab: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	var k: Variant = ab.get(&"keys")
	if k != null:
		out.append_array(k)
	for mb in _arr(ab, &"mouse_buttons"):
		out.append(TweakActionBinding.mouse_name(mb))
	var ax: Variant = ab.get(&"mouse_axis")
	if ax != null and int(ax) >= 0:
		out.append(TweakActionBinding.motion_name(int(ax), float(ab.get(&"mouse_axis_sign"))))
	return out


static func _arr(ab: Variant, prop: StringName) -> PackedInt32Array:
	var v: Variant = ab.get(prop)
	return v if v is PackedInt32Array else PackedInt32Array()


# ------------------------------------------------------------------ controller drop-down

static func axis_name(axis: int, sgn: float) -> String:
	if axis < 0 or axis >= PAD_AX.size():
		return "none"
	if axis >= 4:
		return PAD_AX[axis]
	const DIR := [["left", "right"], ["up", "down"]]  # Godot: -Y is stick up
	return "%s stick %s" % ["L" if axis < 2 else "R", DIR[axis % 2][1 if sgn > 0.0 else 0]]


## Pad part of a binding (an action object or a {prop: value} Dictionary).
static func pad_label(ab: Variant) -> String:
	if ab == null:
		return "—"
	var parts := PackedStringArray()
	var jb: Variant = ab.get(&"joy_buttons")
	for j in (jb if jb != null else []):
		parts.append(PAD_BTN.get(j, "B%d" % j))
	var axis: Variant = ab.get(&"joy_axis")
	if axis != null and int(axis) >= 0:
		parts.append(axis_name(int(axis), float(ab.get(&"joy_axis_sign"))))
	return ", ".join(parts) if not parts.is_empty() else "—"


func _pad_menu(ab: Object) -> MenuButton:
	var mb := MenuButton.new()
	mb.flat = false
	mb.text = "Pad ▾"
	if Engine.is_editor_hint():
		mb.icon = EditorInterface.get_editor_theme().get_icon(&"JoyButton", &"EditorIcons")
	mb.custom_minimum_size.x = 84
	mb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	mb.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mb.clip_text = true
	mb.tooltip_text = "Controller binding for '%s': choose Press… and push a button / stick,\nor tick buttons and pick a stick direction / trigger. Esc cancels." % ab.action
	var pm := mb.get_popup()
	pm.hide_on_checkable_item_selection = false
	pm.about_to_popup.connect(func() -> void:
		pm.clear()
		pm.add_item("Press a pad button / stick…", _AXIS_ID0 - 2)
		pm.add_separator("Buttons")
		for j in PAD_BTN:
			pm.add_check_item(PAD_BTN[j], j)
			pm.set_item_checked(pm.item_count - 1, ab.joy_buttons.has(j))
		pm.add_separator("Stick / trigger (one)")
		pm.add_radio_check_item("none", _AXIS_ID0 - 1)
		pm.set_item_checked(pm.item_count - 1, ab.joy_axis < 0)
		for axis in PAD_AX.size():
			for sgn in ([-1.0, 1.0] if axis < 4 else [1.0]):
				pm.add_radio_check_item(axis_name(axis, sgn), _AXIS_ID0 + axis * 2 + (1 if sgn < 0.0 else 0))
				pm.set_item_checked(pm.item_count - 1, ab.joy_axis == axis and (axis >= 4 or signf(ab.joy_axis_sign) == sgn)))
	pm.id_pressed.connect(func(id: int) -> void:
		if id == _AXIS_ID0 - 2:
			pm.hide()
			toggle_listen(ab, mb, true)
		elif id < _AXIS_ID0 - 2:
			var jb: PackedInt32Array = ab.joy_buttons.duplicate()
			if jb.has(id):
				jb.remove_at(jb.find(id))
			else:
				jb.append(id)
			form.commit(ab, &"joy_buttons", jb, String(ab.action) + " pad buttons")
			pm.set_item_checked(pm.get_item_index(id), jb.has(id))
		elif id == _AXIS_ID0 - 1:
			pm.hide()
			_set_pad_axis(ab, -1, 1.0)
		else:
			pm.hide()
			var axis := (id - _AXIS_ID0) / 2
			_set_pad_axis(ab, axis, -1.0 if (id - _AXIS_ID0) % 2 == 1 else 1.0))
	return mb
