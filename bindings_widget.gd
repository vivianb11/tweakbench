@tool
class_name KitBindingsWidget
extends VBoxContainer
## KitParamForm widget kind &"bindings": edits a set of input bindings, one row per
## action (keys text, "+ Press" key / pad capture, controller drop-down, stick
## deadzone, reset to the saved binding) with conflict warnings. Edits go through
## the form (undo / redo).
##   KitBindingsWidget.register()
##   KitParam.custom(&"bindings", input_bindings, &"actions", "Actions")
##   KitBindingsWidget.snapshot(input_bindings)     # after loading / saving it (reset target)
##
## Works with any resource whose `actions` array holds objects with these properties
## (e.g. the game's InputBindings / ActionBinding):
##   action: StringName · keys: PackedStringArray (OS key names) · joy_buttons:
##   PackedInt32Array · joy_axis: int (-1 none) · joy_axis_sign: float · deadzone: float
##   (optional: mouse_buttons: PackedInt32Array)

## Pad binding labels.
const PAD_BTN := {0: "A", 1: "B", 2: "X", 3: "Y", 9: "LB", 10: "RB", 7: "L3", 8: "R3",
		4: "Back", 6: "Start", 11: "D-pad up", 12: "D-pad down", 13: "D-pad left", 14: "D-pad right"}
const PAD_AX := ["LX", "LY", "RX", "RY", "LT", "RT"]
const _AXIS_ID0 := 100  # menu ids: buttons use their JoyButton index, axes 100 + 2*axis + (sign < 0)
const BIND_PROPS := [&"keys", &"joy_buttons", &"joy_axis", &"joy_axis_sign", &"deadzone"]

## Bindings as last loaded / saved (their class default is empty, so reset = revert).
static var _saved := {}  # action object -> {prop: value}
static var _saved_of: Object

var form: KitParamForm
var bindings: Object

var _listen_action: Object
var _listen_btn: Button
var _listen_pad_only := false
var _listen_text := ""
var _pad_base := {}  # device -> {buttons: [...held], axes: [...rest values]} when listening starts


static func register() -> void:
	KitParamForm.register_widget(&"bindings", func(f: KitParamForm, p: KitParam, slot: VBoxContainer) -> void:
		var w := KitBindingsWidget.new()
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
	var p := KitParam.custom(&"_binding", ab, &"keys", name.capitalize())
	p.tooltip = name
	var h := form.row(self, p)
	var e := LineEdit.new()
	e.text = ", ".join(ab.keys)
	e.size_flags_horizontal = SIZE_EXPAND_FILL
	e.tooltip_text = "Keys for '%s' (e.g. W, Up, Space, Shift, F1)" % name
	var commit := func(txt: String) -> void:
		var keys := PackedStringArray()
		for k in txt.split(",", false):
			if k.strip_edges() != "":
				keys.append(k.strip_edges())
		form.commit(ab, &"keys", keys, name + " keys")
	e.text_submitted.connect(commit)
	e.focus_exited.connect(func() -> void: commit.call(e.text))
	h.add_child(e)
	var listen := Button.new()
	listen.text = "+ Press"
	listen.custom_minimum_size.x = 110
	listen.tooltip_text = "Click, then press a key or a pad button to add it.\nClick again (or right-click) to cancel."
	listen.pressed.connect(func() -> void: toggle_listen(ab, listen))
	listen.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_RIGHT:
			stop_listen())
	h.add_child(listen)
	var pad := _pad_menu(ab)
	h.add_child(pad)
	# Stick deadzone inline (axis bindings only) so each action stays one row.
	var dz := form.make_spin(KitParam.num(ab, &"deadzone", "dz").limits(0.0, 0.95, 0.01).strict())
	dz.set(&"label", "dz")
	dz.custom_minimum_size.x = 110
	dz.size_flags_horizontal = SIZE_FILL
	dz.tooltip_text = "Stick deadzone"
	dz.value = ab.deadzone
	dz.value_changed.connect(func(v: float) -> void: form.commit(ab, &"deadzone", v, name + " deadzone"))
	h.add_child(dz)
	p.label = name + " binding"
	form.add_reset(h, p, func() -> Dictionary: return _saved.get(ab, {}), "saved", func(d: Dictionary) -> String:
		var keys: PackedStringArray = d.get(&"keys", PackedStringArray())
		return "%s · pad %s" % [", ".join(keys) if not keys.is_empty() else "no key", pad_label(d)])
	var bad := Label.new()
	bad.add_theme_color_override(&"font_color", Color(1, 0.42, 0.36))
	bad.add_theme_font_size_override(&"font_size", 12)
	add_child(bad)
	form.on_refresh(func() -> void:
		if not is_instance_valid(e):
			return
		if not e.has_focus():
			e.text = ", ".join(ab.keys)
		pad.text = pad_label(ab)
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
	btn.text = "Press a pad button / stick…" if pad_only else "Press a key / pad…"
	btn.add_theme_color_override(&"font_color", KitFormStyle.ACCENT)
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
		_listen_btn.text = pad_label(_listen_action) if _listen_btn is MenuButton else _listen_text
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
	if event is InputEventKey and _listen_pad_only:
		if event.pressed and event.keycode == KEY_ESCAPE:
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
	var mbs: Variant = ab.get(&"mouse_buttons")
	for mb in (mbs if mbs != null else []):
		parts.append("Mouse %d" % mb)
	return ", ".join(parts) if not parts.is_empty() else "—"


func _pad_menu(ab: Object) -> MenuButton:
	var mb := MenuButton.new()
	mb.flat = false
	mb.text = pad_label(ab)
	if Engine.is_editor_hint():
		mb.icon = EditorInterface.get_editor_theme().get_icon(&"JoyButton", &"EditorIcons")
	mb.custom_minimum_size.x = 170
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
