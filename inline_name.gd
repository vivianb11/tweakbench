@tool
class_name TweakInlineName
extends RefCounted
## A name you edit in place: looks like a title, shows a frame on hover / focus,
## click and type. Enter or clicking away renames (through the form: undoable),
## Escape or an empty name restores it.
##
##   row.add_child(TweakInlineName.make(form, cycle, &"display_name"))
##   row.add_child(TweakInlineName.make(form, item, &"name", {"font_size": 13, "tip": "…"}))
##
## Options: font_size (15), color, tip, min_width (60), rebuild (true: the form is
## rebuilt after a rename, so other labels using the name follow), what (undo label
## word, default "Rename").
## The LineEdit carries the meta "tweak_name_target" = target (handy in tests).

const META := &"tweak_name_target"


static func make(form: TweakParamForm, target: Object, prop: StringName, opts := {}) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override(&"separation", 2)
	var e := LineEdit.new()
	e.text = str(target.get(prop))
	e.set_meta(META, target)
	e.expand_to_text_length = true
	e.custom_minimum_size.x = opts.get("min_width", 60)
	e.select_all_on_focus = true
	e.add_theme_font_size_override(&"font_size", opts.get("font_size", 15))
	e.add_theme_color_override(&"font_color", opts.get("color", Color(1, 0.95, 0.88)))
	e.tooltip_text = opts.get("tip", "Click to rename")
	var flat := StyleBoxFlat.new()
	flat.bg_color = Color(0, 0, 0, 0)
	flat.content_margin_left = 4
	flat.content_margin_right = 4
	var framed := flat.duplicate() as StyleBoxFlat
	framed.bg_color = Color(0, 0, 0, 0.35)
	framed.border_color = Color(1, 1, 1, 0.25)
	framed.set_border_width_all(1)
	framed.set_corner_radius_all(4)
	e.add_theme_stylebox_override(&"normal", flat)
	e.add_theme_stylebox_override(&"focus", framed)
	e.mouse_entered.connect(func() -> void: e.add_theme_stylebox_override(&"normal", framed))
	e.mouse_exited.connect(func() -> void: e.add_theme_stylebox_override(&"normal", flat))
	box.add_child(e)
	var pen := Label.new()
	pen.text = "✎"
	pen.add_theme_color_override(&"font_color", Color(1, 1, 1, 0.35))
	pen.tooltip_text = e.tooltip_text
	pen.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(pen)
	var rebuild: bool = opts.get("rebuild", true)
	var what: String = opts.get("what", "Rename")
	var apply := func() -> void:
		var old := str(target.get(prop))
		var v := e.text.strip_edges()
		if v == "" or v == old:
			e.text = old
			return
		if form:
			form.commit(target, prop, v, "%s %s → %s" % [what, old, v], rebuild)
		else:
			target.set(prop, v)
	e.text_submitted.connect(func(_t: String) -> void:
		apply.call()
		e.release_focus())
	e.focus_exited.connect(apply)
	e.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			e.text = str(target.get(prop))
			e.release_focus()
			e.accept_event())
	if form:
		form.on_refresh(func() -> void:
			if is_instance_valid(e) and not e.has_focus():
				e.text = str(target.get(prop)))
	return box
