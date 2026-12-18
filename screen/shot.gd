@tool
class_name TwkShot
extends RefCounted
## Screenshots of a tool's screens from the command line (docs, reviews, CI).
## A tool registers how to open its screen and pages:
##
##   TwkShot.register("my_tool", func(page: String) -> Control:
##       EditorInterface.set_main_screen_editor("My Tool")   # editor main screens
##       show_page(page)
##       return self)          # the Control to capture (null = the whole window)
##
## Editor main screens: pass the screen's name as `main_screen`; TwkShot switches to it
## itself, and again before capturing (the editor restores its last main screen after
## the plugins load), until the returned Control is visible.
##   TwkShot.register("my_tool", open_fn, "My Tool")
##
## Then, without --headless (it needs a renderer):
##   godot --path <project> -e -- --twk-shot=my_tool:speed --twk-shot-out=/tmp/speed.png
##   godot --path <project> res://tool.tscn -- --twk-shot=my_tool --twk-shot-out=shot.png --twk-shot-delay=1
## It opens the screen and page, waits for the delay (default 0.5 s) and two frames,
## saves the PNG and quits with exit code 0 (1 on failure, or when nothing registered
## the screen within `timeout` seconds).

const ARG_SHOT := "--twk-shot="
const ARG_OUT := "--twk-shot-out="
const ARG_DELAY := "--twk-shot-delay="

## Seconds to wait for the requested screen to be registered.
static var timeout := 30.0

static var _screens := {}
static var _started := false
static var _done := false


## open_fn: Callable(page: String) -> Control (or null). Runs the shot if the command
## line asks for this screen. main_screen: the editor main screen to show (or "").
static func register(screen_id: String, open_fn: Callable, main_screen := "") -> void:
	_screens[screen_id] = open_fn
	_hook_exit()
	var req := requested()
	if req.is_empty():
		return
	_start_watchdog()
	if req.screen == screen_id and not _done:
		_done = true
		_take.call_deferred(req, open_fn, main_screen)


static func unregister(screen_id: String) -> void:
	_screens.erase(screen_id)


## Callables of other scripts held in a static var crash or leak at exit: drop them
## when the tree closes (as TwkFormat does).
static func _hook_exit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null or tree.root.tree_exiting.is_connected(_on_tree_exit):
		return
	tree.root.tree_exiting.connect(_on_tree_exit)


static func _on_tree_exit() -> void:
	_screens.clear()


## The shot asked on the command line: {screen, page, out, delay}, or {}.
static func requested() -> Dictionary:
	return parse(OS.get_cmdline_user_args())


static func parse(args: PackedStringArray) -> Dictionary:
	var r := {}
	for a in args:
		if a.begins_with(ARG_SHOT):
			var v := a.trim_prefix(ARG_SHOT)
			r.screen = v.get_slice(":", 0)
			r.page = v.get_slice(":", 1) if v.contains(":") else ""
		elif a.begins_with(ARG_OUT):
			r.out = a.trim_prefix(ARG_OUT)
		elif a.begins_with(ARG_DELAY):
			r.delay = a.trim_prefix(ARG_DELAY).to_float()
	if not r.has("screen"):
		return {}
	r.merge({"out": "twk_shot.png", "delay": 0.5})
	return r


## Saves `target` (or the whole window) as a PNG. Returns OK or an error.
static func capture(target: Control, out: String) -> Error:
	var tree := Engine.get_main_loop() as SceneTree
	var vp: Viewport = target.get_viewport() if target else tree.root
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		push_warning("Tweakbench: TwkShot got an empty image (no renderer? don't use --headless)")
		return ERR_UNAVAILABLE
	if target:
		var r := Rect2i(target.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
		if r.has_area():
			img = img.get_region(r)
	if out.get_base_dir() != "" and not out.begins_with("res://") and not out.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	return img.save_png(out)


static func _take(req: Dictionary, open_fn: Callable, main_screen := "") -> void:
	var tree := Engine.get_main_loop() as SceneTree
	_switch(main_screen)
	var target: Variant = open_fn.call(req.page)
	await tree.create_timer(float(req.delay)).timeout
	# The editor may have switched to another main screen meanwhile: switch back
	# (or open again) until the target shows, for up to 3 s.
	for i in 30:
		_switch(main_screen)
		if not (target is Control and is_instance_valid(target)) or (target as Control).is_visible_in_tree():
			break
		if main_screen == "":
			target = open_fn.call(req.page)
		await tree.create_timer(0.1).timeout
	await tree.process_frame
	await tree.process_frame
	var err := capture(target as Control if is_instance_valid(target) else null, req.out)
	print("TwkShot: %s -> %s" % ["saved " + req.out if err == OK else "failed", err])
	# Quit once the frame is over, with no tool Callable left in the static table.
	_screens.clear()
	await tree.process_frame
	_quit(tree, 0 if err == OK else 1)


## In the editor a success quits the way closing the window does (the editor stops
## its preview thread first; a bare SceneTree.quit() can crash on the way out), with
## SceneTree.quit() as a fallback after 10 s (e.g. an unsaved-changes dialog).
static func _quit(tree: SceneTree, code: int) -> void:
	var editor: Node = null
	if code == 0 and Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		editor = Engine.get_singleton(&"EditorInterface").get_base_control().get_parent()
	if editor == null or editor.get_class() != "EditorNode":
		tree.quit.call_deferred(code)
		return
	tree.create_timer(10.0).timeout.connect(func() -> void: tree.quit(code))
	editor.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)


static func _switch(main_screen: String) -> void:
	if main_screen != "" and Engine.is_editor_hint() and Engine.has_singleton(&"EditorInterface"):
		Engine.get_singleton(&"EditorInterface").set_main_screen_editor(main_screen)


static func _start_watchdog() -> void:
	if _started:
		return
	_started = true
	var tree := Engine.get_main_loop() as SceneTree
	tree.create_timer(timeout).timeout.connect(func() -> void:
		if not _done:
			printerr("TwkShot: no screen '%s' registered within %s s (known: %s)" % [requested().screen, timeout, _screens.keys()])
			tree.quit(1))


## Called by the Tweakbench plugin: starts the timeout as soon as the editor is up.
static func watch() -> void:
	if not requested().is_empty():
		_start_watchdog()
