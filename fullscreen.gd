@tool
class_name TweakFullscreen
extends RefCounted
## Lets an editor main screen take the whole window: docks and bottom panel are
## hidden (distraction-free mode) while any owner asks for it, then restored as
## they were. Safe when several screens switch in any order. The kit's main-screen
## plugins do it by default (`var full_view := true`):
##   func _make_visible(v): TweakFullscreen.request(self, v and full_view)

static var _owners := {}
## True while we hold the mode on (from the first request until the restore ran).
static var _active := false
static var _prev := false


static func request(owner: Object, on: bool) -> void:
	if not Engine.is_editor_hint():
		return
	var id := owner.get_instance_id()
	if on == _owners.has(id):
		return
	if on:
		if not _active:
			_prev = EditorInterface.distraction_free_mode
			_active = true
		_owners[id] = true
		EditorInterface.distraction_free_mode = true
	else:
		_owners.erase(id)
		# Deferred: if another full-view screen is shown right after, it keeps the mode on.
		_restore_if_unused.call_deferred()


static func _restore_if_unused() -> void:
	if _active and _owners.is_empty():
		_active = false
		EditorInterface.distraction_free_mode = _prev
