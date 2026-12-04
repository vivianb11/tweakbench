@tool
class_name TweakSceneTabs
extends RefCounted
## While a main screen is shown, hides the editor's scene tabs (and their "+") and
## shows the screen's own tabs in their place:
##   TweakSceneTabs.replace(my_tab_bar, self)   # false = not found, keep it yourself
##   TweakSceneTabs.hide(self)                  # screen without tabs: a single "Home" tab
## Leaving the screen brings the scene tabs back. The editor has no API for that row:
## it is the one holding the distraction-free button (see TweakEditorBar).

static var _showing := {}  # screen instance id -> true while its tabs replace the scene tabs


## Hides the scene tabs and their "+" while `screen` is shown, for a screen that
## declares no tabs: a single default tab (`title`, "Home" if empty) stands in their
## place so the row doesn't look empty. Returns that TabBar (null if not placed).
static func hide(screen: Control, title := "") -> TabBar:
	var home := TabBar.new()
	home.clip_tabs = false
	home.add_tab(title if title != "" else "Home")
	home.set_tab_tooltip(0, screen.name)
	return home if replace(home, screen) else null


static func replace(tabs: Control, screen: Control) -> bool:
	if not Engine.is_editor_hint():
		return false
	var scene_tabs := _scene_tab_bar()
	if scene_tabs == null:
		return false
	var row := scene_tabs.get_parent()
	if tabs.get_parent():
		tabs.get_parent().remove_child(tabs)
	# Take the scene tabs' stretch so the buttons on the right stay at the right.
	tabs.size_flags_horizontal = scene_tabs.size_flags_horizontal
	row.add_child(tabs)
	row.move_child(tabs, scene_tabs.get_index() + 1)
	var id := screen.get_instance_id()
	var sync := func() -> void:
		var on := screen.is_inside_tree() and screen.is_visible_in_tree()
		if on:
			_showing[id] = true
		else:
			_showing.erase(id)
		if is_instance_valid(tabs):
			tabs.visible = on
		if is_instance_valid(scene_tabs):
			scene_tabs.visible = _showing.is_empty()
	screen.visibility_changed.connect(sync)
	screen.tree_exiting.connect(func() -> void:
		_showing.erase(id)
		if is_instance_valid(scene_tabs):
			scene_tabs.visible = _showing.is_empty()
		if is_instance_valid(tabs):
			tabs.queue_free())
	sync.call()
	return true


## The editor's scene TabBar (its "+" button is a child of it).
static func _scene_tab_bar() -> TabBar:
	var df := TweakEditorBar._distraction_free_button()
	if df == null:
		return null
	for c in df.get_parent().get_children():
		if c is TabBar:
			return c
	return null
