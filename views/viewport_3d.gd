@tool
class_name TwkViewport3D
extends Control
## A 3D view in one line, with camera controls, a 2D overlay and a button row.
##
##   var v := TwkViewport3D.new()
##   v.mode = TwkViewport3D.Mode.ORBIT          # or LOOK (first person, turn on the spot)
##   add_child(v)
##   v.add(my_mesh_instance)                     # anything Node3D, in its own world
##   v.add_box(Vector3(1, 2, 1), Vector3(0, 1, 0), mat)
##   v.add_button("Top", func() -> void: v.set_view(0.0, 89.0))
##   v.overlay_drawn.connect(func(o: Control) -> void: v.label_at(Vector3.UP * 3, "Here"))
##
## Previews (models, items…):
##   v.mode = TwkViewport3D.Mode.ORBIT
##   var model := v.show_scene(load("res://models/sword.tscn"))   # replaces the last one
##   v.frame()                       # camera fits it, and that becomes the home view
##   v.turntable = true              # slow spin, paused while the user drags
##
## Mouse: drag (left / right) turns · wheel zooms (FOV in LOOK, distance in ORBIT) ·
## middle drag or Shift + drag pans (ORBIT) · double-click or Home resets.
## A "⟲ Reset view" chip shows while the camera is away from its home view, and the
## camera can't flip over or zoom into nothing (pitch / FOV / distance limits).

## The camera moved (by the user or set_view / reset_view).
signal view_changed
## The user moved the camera with the mouse / keys (not by code).
signal user_moved
## Draw 2D on top of the 3D here (the overlay Control is passed; label_at() helps).
signal overlay_drawn(overlay: Control)

enum Mode { LOOK, ORBIT }

var mode := Mode.LOOK
## Home view (reset_view() goes back to it).
var home_yaw_deg := 0.0
var home_pitch_deg := 20.0
var home_fov := 80.0
var home_distance := 8.0
var home_target := Vector3(0, 1, 0)
## LOOK: camera position (eye).
var eye := Vector3(0, 1.7, 0)
var pitch_min_deg := -60.0
var pitch_max_deg := 89.5
var fov_min := 5.0
var fov_max := 110.0
var distance_min := 0.5
var distance_max := 500.0
## Pan stays within this distance of home_target (ORBIT).
var pan_limit := 100.0
## Spin the orbit camera around the target (paused while the user drags).
var turntable := false
## Degrees per second.
var turntable_speed := 20.0
## show_scene() adds a key light + soft ambient when the view has no light of its own.
var preview_light := true

var viewport: SubViewport
var camera: Camera3D
var world_environment: WorldEnvironment
## Parent of the scene content.
var root: Node3D
var overlay: Control
## Button row (top left).
var bar: HBoxContainer

var yaw := 0.0
var pitch := 0.0
var distance := 8.0
var target := Vector3(0, 1, 0)

var _chip := Rect2()
var _preview: Node3D
var _held := false


func _init() -> void:
	clip_contents = true
	var cont := SubViewportContainer.new()
	cont.stretch = true
	cont.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	cont.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(cont)
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_2X
	viewport.positional_shadow_atlas_size = 0
	cont.add_child(viewport)
	camera = Camera3D.new()
	camera.far = 5000.0
	viewport.add_child(camera)
	world_environment = WorldEnvironment.new()
	viewport.add_child(world_environment)
	root = Node3D.new()
	viewport.add_child(root)
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	overlay.mouse_filter = MOUSE_FILTER_STOP
	overlay.focus_mode = FOCUS_CLICK
	overlay.tooltip_text = ""
	overlay.draw.connect(_draw_overlay)
	overlay.gui_input.connect(_on_input)
	add_child(overlay)
	bar = HBoxContainer.new()
	bar.position = Vector2(6, 6)
	add_child(bar)


func _ready() -> void:
	reset_view()


## Adds a node to the 3D scene.
func add(n: Node3D) -> Node3D:
	root.add_child(n)
	return n


## Box mesh helper (greybox blocks, markers…).
func add_box(box_size: Vector3, pos: Vector3, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	root.add_child(mi)
	return mi


## Large flat ground.
func add_ground(extent := 3000.0, mat: Material = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(extent, extent)
	mi.mesh = pm
	mi.material_override = mat
	root.add_child(mi)
	return mi


## Shows a PackedScene (instanced) or a Node3D as the preview, replacing the previous
## one. Returns the shown node (null if nothing could be shown).
func show_scene(scene_or_node: Variant) -> Node3D:
	if is_instance_valid(_preview):
		_preview.get_parent().remove_child(_preview)
		_preview.queue_free()
	_preview = null
	var n: Node = null
	if scene_or_node is PackedScene:
		n = (scene_or_node as PackedScene).instantiate()
	elif scene_or_node is Node3D:
		n = scene_or_node
	if not n is Node3D:
		if n:
			n.free()
		if scene_or_node != null:
			push_warning("Tweakbench: show_scene needs a 3D scene or a Node3D (got %s)" % scene_or_node)
		return null
	if n.get_parent():
		n.get_parent().remove_child(n)
	root.add_child(n)
	_preview = n
	if preview_light:
		_ensure_light()
	return n


## A key light and a soft ambient, unless the view or the preview already has a light.
func _ensure_light() -> void:
	if not viewport.find_children("*", "Light3D", true, false).is_empty():
		return
	var key := DirectionalLight3D.new()
	key.name = "TwkPreviewLight"
	key.rotation_degrees = Vector3(-50, -35, 0)
	viewport.add_child(key)
	if world_environment.environment == null:
		var env := Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.16, 0.17, 0.2)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.55, 0.58, 0.65)
		env.ambient_light_energy = 0.6
		world_environment.environment = env


func preview() -> Node3D:
	return _preview if is_instance_valid(_preview) else null


## Fits the orbit camera to a node's meshes (default: the preview) and makes that the
## home view. `margin` > 1 leaves room around it.
func frame(node: Node3D = null, margin := 1.2) -> void:
	if node == null:
		node = preview()
	var box := bounds(node)
	if not box.has_volume() and box.size == Vector3.ZERO:
		push_warning("Tweakbench: frame() found nothing visible to fit")
		return
	var radius := maxf(box.size.length() * 0.5, 0.01)
	home_target = box.get_center()
	home_distance = radius * margin / sin(deg_to_rad(home_fov) * 0.5)
	distance_min = minf(distance_min, home_distance * 0.1)
	distance_max = maxf(distance_max, home_distance * 4.0)
	pan_limit = maxf(radius * 4.0, 0.1)
	reset_view()


## Combined box of a node's visual instances, in the viewport's world.
func bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	if node == null:
		return box
	for n in [node] + node.find_children("*", "VisualInstance3D", true, false):
		var vi := n as VisualInstance3D
		if vi == null:
			continue
		var b: AABB = _to_world(vi) * vi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _to_world(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _process(delta: float) -> void:
	if turntable and not _held and mode == Mode.ORBIT:
		yaw += deg_to_rad(turntable_speed) * delta
		_apply()


func add_button(text: String, fn: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = FOCUS_NONE
	b.pressed.connect(fn)
	bar.add_child(b)
	return b


# ------------------------------------------------------------------ camera

func reset_view() -> void:
	yaw = deg_to_rad(home_yaw_deg)
	pitch = deg_to_rad(home_pitch_deg)
	camera.fov = home_fov
	distance = home_distance
	target = home_target
	_apply()


func is_view_moved() -> bool:
	return not (is_equal_approx(yaw, deg_to_rad(home_yaw_deg)) and is_equal_approx(pitch, deg_to_rad(home_pitch_deg))
			and is_equal_approx(camera.fov, home_fov) and is_equal_approx(distance, home_distance) and target.is_equal_approx(home_target))


## Points the camera (angles in degrees; yaw 0 = looking -Z, pitch up > 0).
func set_view(yaw_deg: float, pitch_deg: float) -> void:
	yaw = deg_to_rad(yaw_deg)
	pitch = deg_to_rad(pitch_deg)
	_apply()


## Looks along a world direction (LOOK) / orbits to see from it (ORBIT: camera on -dir side).
func look_dir(d: Vector3) -> void:
	if d.length_squared() < 1e-9:
		return
	d = d.normalized()
	yaw = atan2(-d.x, -d.z)
	pitch = asin(clampf(d.y, -1.0, 1.0)) * (1.0 if mode == Mode.LOOK else -1.0)
	_apply()


func _apply() -> void:
	pitch = clampf(pitch, deg_to_rad(pitch_min_deg), deg_to_rad(pitch_max_deg))
	camera.fov = clampf(camera.fov, fov_min, fov_max)
	distance = clampf(distance, distance_min, distance_max)
	var off := target - home_target
	if off.length() > pan_limit:
		target = home_target + off.normalized() * pan_limit
	if mode == Mode.LOOK:
		camera.position = eye
		camera.rotation = Vector3(pitch, yaw, 0.0)
	else:
		# Orbit: camera on a sphere around target; pitch > 0 = above, looking down.
		camera.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
		camera.rotation = Vector3(-pitch, yaw, 0.0)
	view_changed.emit()
	overlay.queue_redraw()


func _on_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
		_held = mb.pressed
	var before := [yaw, pitch, camera.fov, distance, target]
	_handle_input(e)
	if before != [yaw, pitch, camera.fov, distance, target]:
		user_moved.emit()


func _handle_input(e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb:
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and is_view_moved() and _chip.has_point(mb.position):
			reset_view()
		elif mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			reset_view()
		elif mb.pressed and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var f := 0.9 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.9
			if mode == Mode.LOOK:
				camera.fov *= f
			else:
				distance *= f
			_apply()
		else:
			return
		overlay.accept_event()
	elif e is InputEventMouseMotion:
		var mm := e as InputEventMouseMotion
		var panning := mode == Mode.ORBIT and ((mm.button_mask & MOUSE_BUTTON_MASK_MIDDLE) != 0
				or ((mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0 and mm.shift_pressed))
		if panning:
			var k := distance * 0.0015
			target += (-camera.global_basis.x * mm.relative.x + camera.global_basis.y * mm.relative.y) * k
			_apply()
			overlay.accept_event()
		elif (mm.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT)) != 0:
			var k := camera.fov / 80.0 * 0.006 if mode == Mode.LOOK else 0.008
			yaw -= mm.relative.x * k
			pitch += (-mm.relative.y if mode == Mode.LOOK else mm.relative.y) * k
			_apply()
			overlay.accept_event()
	elif e is InputEventKey and e.pressed and (e as InputEventKey).keycode == KEY_HOME:
		reset_view()
		overlay.accept_event()


# ------------------------------------------------------------------ overlay

## Draws `text` at a 3D point (outlined; skipped when behind the camera / off screen).
func label_at(world_pos: Vector3, text: String, col := Color.WHITE, fs := 12, dy := 0.0) -> void:
	if camera.is_position_behind(world_pos):
		return
	var p := camera.unproject_position(world_pos)
	if p.x < -50 or p.y < -50 or p.x > overlay.size.x + 50 or p.y > overlay.size.y + 50:
		return
	var font := get_theme_font(&"font", &"Label")
	overlay.draw_string_outline(font, p + Vector2(-20, dy + fs), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.7))
	overlay.draw_string(font, p + Vector2(-20, dy + fs), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_overlay() -> void:
	overlay_drawn.emit(overlay)
	_chip = Rect2()
	if not is_view_moved() or turntable:
		return
	var f := get_theme_font(&"font", &"Label")
	var label := "⟲ Reset view"
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 12.0
	_chip = Rect2(overlay.size.x - w - 6.0, 6.0, w, 18.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.1, 0.14, 0.85)
	sb.border_color = Color(1, 1, 1, 0.3)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	overlay.draw_style_box(sb, _chip)
	overlay.draw_string(f, _chip.position + Vector2(6, 13), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
