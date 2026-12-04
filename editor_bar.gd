@tool
class_name TweakEditorBar
extends RefCounted
## Puts a screen's own buttons in the editor's top-right bar (left of the "⋮" and
## distraction-free buttons), shown only while that screen is shown:
##   TweakEditorBar.place(tools, self)   # false = bar not found, keep `tools` yourself
## The editor has no API for that bar: it is found from its distraction-free button.


static func place(tools: Control, screen: Control) -> bool:
	if not Engine.is_editor_hint():
		return false
	var df := _distraction_free_button()
	if df == null:
		return false
	var bar := df.get_parent()
	var at := df.get_index()
	# Also go left of the icon-only buttons just before it (the "⋮" menu).
	while at > 0:
		var prev := bar.get_child(at - 1) as Button
		if prev == null or prev.text != "" or not prev.visible:
			break
		at -= 1
	# Same look as the bar's own buttons (flat, same height / spacing).
	for n in tools.find_children("*", "Button", true, false):
		(n as Button).theme_type_variation = df.theme_type_variation
		(n as Button).focus_mode = Control.FOCUS_NONE
	if tools is BoxContainer and bar is BoxContainer:
		tools.add_theme_constant_override(&"separation", bar.get_theme_constant(&"separation"))
	bar.add_child(tools)
	bar.move_child(tools, at)
	var sync := func() -> void:
		if is_instance_valid(tools):
			tools.visible = screen.is_visible_in_tree()
	screen.visibility_changed.connect(sync)
	screen.tree_exiting.connect(func() -> void:
		if is_instance_valid(tools):
			tools.queue_free())
	sync.call()
	return true


## Gives `b` an editor icon (e.g. &"MakeFloating", &"Reload"). False outside the editor
## or if the icon doesn't exist.
static func set_icon(b: Button, icon_name: StringName) -> bool:
	if not Engine.is_editor_hint():
		return false
	var theme := EditorInterface.get_editor_theme()
	if theme == null or not theme.has_icon(icon_name, &"EditorIcons"):
		return false
	b.icon = theme.get_icon(icon_name, &"EditorIcons")
	return true


static func _distraction_free_button() -> Button:
	for n in EditorInterface.get_base_control().find_children("*", "Button", true, false):
		var b := n as Button
		if b.tooltip_text.to_lower().contains("distraction"):
			return b
		if b.shortcut and b.shortcut.resource_name.to_lower().contains("distraction"):
			return b
	return null
