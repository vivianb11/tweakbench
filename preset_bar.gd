@tool
class_name TweakPresetBar
extends VBoxContainer
## The preset row of a TweakPresets key, in one line:
##   header.add_child(TweakPresetBar.new(presets, "heat"))
## [preset ▾ (in game)] [Save] [Duplicate] [Use in game]  then "● unsaved" / "✓ saved".
## Save is greyed when there is nothing to save, Use in game when it already is.
## Picking / duplicating fires presets.opened(key): rebuild your form on it.

var presets: TweakPresets
var key: String
## Extra line for the picker's tooltip (e.g. "Also edited by: Jump, Crouch").
var extra_tip := ""

var pick: OptionButton
var save_button: Button
var duplicate_button: Button
var use_button: Button
var status: Label

var _flash := ""
var _flash_left := 0.0


func _init(p: TweakPresets = null, k := "", tip := "") -> void:
	presets = p
	key = k
	extra_tip = tip
	if presets:
		_build()


func _ready() -> void:
	if pick == null and presets:
		_build()


func _build() -> void:
	var row := HBoxContainer.new()
	add_child(row)
	pick = OptionButton.new()
	pick.size_flags_horizontal = SIZE_EXPAND_FILL
	pick.clip_text = true
	pick.item_selected.connect(func(i: int) -> void:
		var ps: PackedStringArray = presets.paths.get(key, PackedStringArray())
		if i >= 0 and i < ps.size():
			presets.select(key, ps[i]))
	row.add_child(pick)
	save_button = _button(row, "Save", func() -> void: presets.save(key), "Save this preset (.tres)")
	duplicate_button = _button(row, "Duplicate", func() -> void: presets.duplicate_preset(key), "Save a copy as a new preset and edit it")
	use_button = _button(row, "Use in game", func() -> void: presets.use_in_game(key), "")
	use_button.visible = presets.has_use(key)
	status = Label.new()
	status.add_theme_color_override(&"font_color", Color(1, 0.7, 0.4))
	add_child(status)
	refresh()


func _enter_tree() -> void:
	if presets and not presets.changed.is_connected(refresh):
		presets.changed.connect(refresh)
		presets.saved.connect(_on_saved)
	refresh()


func _on_saved(k: String) -> void:
	if k == key:
		_flash = "✓ saved"
		_flash_left = 2.0
		set_process(true)
		refresh()


func _process(dt: float) -> void:
	_flash_left -= dt
	if _flash_left <= 0.0:
		_flash = ""
		set_process(false)
		refresh()


func _exit_tree() -> void:
	if presets and presets.changed.is_connected(refresh):
		presets.changed.disconnect(refresh)
		presets.saved.disconnect(_on_saved)


func refresh() -> void:
	if pick == null or presets == null:
		return
	var a := presets.get_def(key)
	var ps: PackedStringArray = presets.paths.get(key, PackedStringArray())
	var cur: Resource = presets.res.get(key)
	pick.clear()
	for i in ps.size():
		var label := ps[i].get_file().get_basename()
		if ps[i] == presets.used.get(key, ""):
			label += "  (in game)"
		pick.add_item(label)
		if cur and ps[i] == cur.resource_path:
			pick.select(i)
	pick.tooltip_text = "%s presets in %s" % [a.get("cls", "Resource"), a.get("dir", "?")]
	if extra_tip != "":
		pick.tooltip_text += "\n" + extra_tip
	var dirty: bool = presets.unsaved.get(key, false)
	save_button.disabled = not dirty
	use_button.disabled = presets.is_used(key)
	use_button.tooltip_text = "Make the game use this preset" + (" (%s)" % presets.where(key) if presets.where(key) != "" else "")
	status.text = "● unsaved" if dirty else _flash
	status.add_theme_color_override(&"font_color", Color(1, 0.7, 0.4) if dirty else Color(0.55, 0.9, 0.6))


func _button(parent: Control, text: String, cb: Callable, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
