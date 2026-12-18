@tool
extends RefCounted
## "Changes only" pieces of TwkParamForm (only_changed): the header with the count
## and "+ Add field", and hiding sections whose rows are all hidden.


## Adds the header to the form; returns its count label.
static func add_header(form: TwkParamForm) -> Label:
	var h := HBoxContainer.new()
	var count := Label.new()
	count.add_theme_color_override(&"font_color", TwkParamForm.HINT_COLOR)
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.visible = form.show_changed_count
	h.add_child(count)
	var add := Button.new()
	add.text = "+ Add field"
	add.tooltip_text = "Show a field still at its neutral value"
	add.pressed.connect(func() -> void:
		TwkFieldPicker.open(add, form.hidden_fields(), func(id: Variant) -> void: form.reveal(int(id))))
	h.add_child(add)
	form.add_child(h)
	return count


static func update_sections(form: TwkParamForm, rows: Array, sections: Array, count: Label) -> void:
	for i in sections.size():
		var in_section := rows.filter(func(r: Dictionary) -> bool: return r.section == i)
		var any := in_section.is_empty() or in_section.any(func(r: Dictionary) -> bool: return is_instance_valid(r.slot) and r.slot.visible)
		var s: Dictionary = sections[i]
		if is_instance_valid(s.slot):
			s.slot.visible = any
		var body: Control = s.body
		if body and is_instance_valid(body) and not s.slot.is_ancestor_of(body):
			body.visible = any and (s.fold == "" or form.fold_open(s.fold))
	if is_instance_valid(count):
		var n := form.changed_count()
		count.text = "%d field%s changed" % [n, "" if n == 1 else "s"]


static func first_focusable(n: Node) -> Control:
	for c in n.find_children("*", "Control", true, false):
		if (c as Control).focus_mode != Control.FOCUS_NONE and c.is_visible_in_tree():
			return c
	return null
