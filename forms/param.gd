@tool
class_name TwkParam
extends RefCounted
## One declarative entry of a parameter form (TwkParamForm). Build with the static
## constructors, then chain options:
##
##   TwkParam.num(design, &"real_seconds_per_day", "Day length").limits(10, 7200, 1).unit(&"s") \
##       .hint(func() -> String: return "= %s" % TwkFormat.dur(design.real_seconds_per_day)) \
##       .tip("Shown as the field's tooltip.")
##   TwkParam.auto(design, &"moon_radius_km")          # range / unit / label read from @export
##
## `kind` picks the widget builder registered in TwkParamForm (add your own with
## TwkParamForm.register_widget(&"my_kind", builder) and TwkParam.custom(&"my_kind", ...)).

var kind: StringName
var target: Object
var prop: StringName
var label := ""
## Second line of a section header (short description).
var subtitle := ""
var tooltip := ""
var unit_id: StringName = &""
var min_value := 0.0
var max_value := 100.0
var step_value := 0.01
var allow_greater := true
var allow_lesser := false
var choices: Array = []
## Callable() -> String shown under the widget (refreshed after every re-solve).
var hint_fn := Callable()
## Callable() -> bool; hides the entry when false.
var visible_fn := Callable()
## Rebuild the whole form after this value changes (structure depends on it).
var rebuild_on_change := false
## Show a "reset to default" arrow when the form style asks for it.
var resettable := true
## Generic payload for custom kinds / callbacks (button action, list schema…).
var data: Dictionary = {}


static func _make(k: StringName, obj: Object, p: StringName, l: String) -> TwkParam:
	var r := TwkParam.new()
	r.kind = k
	r.target = obj
	r.prop = p
	r.label = l if l != "" else String(p).capitalize()
	return r


# ------------------------------------------------------------------ constructors

static func num(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"num", obj, p, l)


static func check(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"bool", obj, p, l)


static func choice(obj: Object, p: StringName, l: String, items: Array) -> TwkParam:
	var r := _make(&"enum", obj, p, l)
	r.choices = items
	return r


static func color(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"color", obj, p, l)


static func text(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"text", obj, p, l)


## Multi-line text: grows with its content, commits on focus out or Ctrl+Enter.
static func text_multi(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"text_multi", obj, p, l)


## A Resource slot: EditorResourcePicker in the editor, path + Clear at runtime.
## `base_class`: engine class or script class_name it must be.
static func resource(obj: Object, p: StringName, l := "", base_class := "Resource") -> TwkParam:
	var r := _make(&"resource", obj, p, l)
	r.data.base_class = base_class
	return r


## Vector3 as three spin boxes (x / y / z).
static func vec3(obj: Object, p: StringName, l := "") -> TwkParam:
	var r := _make(&"vec3", obj, p, l)
	r.limits(-5, 5, 0.01)
	return r


## Value (String / StringName / int…) picked from `values`; "" shown as `empty_label`.
## Unlike choice() (which stores the index), this stores the value itself.
static func pick(obj: Object, p: StringName, l: String, values: Array, empty_label := "none") -> TwkParam:
	var r := _make(&"pick", obj, p, l)
	r.choices = values
	r.data.empty_label = empty_label
	return r


## Array[StringName] edited as a row of toggles (order kept as in `values`).
static func flags(obj: Object, p: StringName, l: String, values: Array) -> TwkParam:
	var r := _make(&"flags", obj, p, l)
	r.choices = values
	return r


## A list of numbers or texts (Array[float] / [int] / [String] / Packed*Array) as
## comma-separated text.
static func values(obj: Object, p: StringName, l := "") -> TwkParam:
	return _make(&"values", obj, p, l)


## A number bound to one entry of a list (e.g. a per-level value): editing past the
## end lengthens the list with its last value first.
static func num_at(obj: Object, p: StringName, index: int, l := "") -> TwkParam:
	var r := _make(&"num_at", obj, p, l if l != "" else "%s %d" % [String(p).capitalize(), index + 1])
	r.data.index = index
	r.resettable = false
	return r


## A sub-resource slot with the sub-resource's own fields under it, only the changed
## ones (with "+ Add field") unless .with_data({"only_changed": false}).
## schema: Callable(sub) -> Array[TwkParam] (default: TwkParam.auto_all(sub)).
static func subform(obj: Object, p: StringName, l := "", base_class := "Resource", schema := Callable()) -> TwkParam:
	var r := _make(&"subform", obj, p, l)
	r.data.base_class = base_class
	r.data.schema = schema
	return r


## An array of references to existing resource files: tags + an add menu.
## candidates: Callable() -> Array[Resource] (default: files of the array's class
## under .with_data({"dirs": [...]}), res:// when not given).
static func refs(obj: Object, p: StringName, l := "", candidates := Callable()) -> TwkParam:
	var r := _make(&"refs", obj, p, l)
	r.data.candidates = candidates
	return r


## Reads type, range, step, suffix, enum names, multi-line text, resource class,
## lists of numbers / texts and typed arrays of resources from the @export hints.
static func auto(obj: Object, p: StringName, l := "") -> TwkParam:
	if obj == null:
		push_warning("Tweakbench: TwkParam.auto(null, %s)" % p)
		return note("(no object for %s)" % p)
	for info in _prop_list(obj) + obj.get_property_list():
		if info.name == String(p):
			return _from_info(obj, info, l)
	push_warning("Tweakbench: TwkParam.auto: no property '%s' on %s" % [p, obj])
	return note("(missing property %s)" % p)


## Every exported property of `obj`, in declaration order: @export_group becomes a
## section(), @export_subgroup a sub(). Options:
##   skip: [names], only: [names], groups: [group titles],
##   label_fn: Callable(prop: StringName) -> String,
##   sections: false to leave groups out (used for list items).
static func auto_all(obj: Object, opts := {}) -> Array:
	var out: Array = []
	if obj == null:
		push_warning("Tweakbench: TwkParam.auto_all(null)")
		return out
	var skip: Array = opts.get("skip", [])
	var only: Array = opts.get("only", [])
	var groups: Array = opts.get("groups", [])
	var label_fn: Callable = opts.get("label_fn", Callable())
	var sections: bool = opts.get("sections", true)
	var group := ""
	var pending: Array = []  # section / sub waiting for their first property
	for info in _prop_list(obj):
		var usage: int = info.usage
		if usage & PROPERTY_USAGE_CATEGORY:
			continue
		if usage & PROPERTY_USAGE_GROUP:
			group = info.name
			pending = [section(group)] if group != "" else []
			continue
		if usage & PROPERTY_USAGE_SUBGROUP:
			pending = pending.filter(func(x: TwkParam) -> bool: return x.kind == &"section")
			if info.name != "":
				pending.append(sub(info.name))
			continue
		var pname: String = info.name
		if not (usage & PROPERTY_USAGE_EDITOR) or pname == "script" or pname.begins_with("resource_") or pname.begins_with("metadata/"):
			continue
		if StringName(pname) in skip or pname in skip:
			continue
		if not only.is_empty() and not (StringName(pname) in only or pname in only):
			continue
		if not groups.is_empty() and not group in groups:
			continue
		if sections:
			out.append_array(pending)
		pending = []
		out.append(_from_info(obj, info, label_fn.call(StringName(pname)) if label_fn.is_valid() else ""))
	return out


## The object's script properties (groups included, in order), else its own list.
static func _prop_list(obj: Object) -> Array:
	var sc := obj.get_script() as Script
	return sc.get_script_property_list() if sc else obj.get_property_list()


static func _from_info(obj: Object, info: Dictionary, l: String) -> TwkParam:
	var p := StringName(info.name)
	var hint: int = info.hint
	var hs: String = info.hint_string
	match info.type:
		TYPE_BOOL:
			return check(obj, p, l)
		TYPE_COLOR:
			return color(obj, p, l)
		TYPE_VECTOR3:
			return vec3(obj, p, l)
		TYPE_STRING, TYPE_STRING_NAME:
			if hint == PROPERTY_HINT_MULTILINE_TEXT:
				return text_multi(obj, p, l)
			if hint == PROPERTY_HINT_ENUM:
				return pick(obj, p, l if l != "" else String(p).capitalize(), Array(hs.split(",")), "none")
			return text(obj, p, l)
		TYPE_INT when hint == PROPERTY_HINT_ENUM:
			var names: Array = []
			for part in hs.split(","):
				names.append(part.get_slice(":", 0).strip_edges())
			return choice(obj, p, l if l != "" else String(p).capitalize(), names)
		TYPE_INT, TYPE_FLOAT:
			var r := num(obj, p, l)
			if info.type == TYPE_INT:
				r.step_value = 1.0
			if hint == PROPERTY_HINT_RANGE:
				var parts := hs.split(",")
				if parts.size() >= 2:
					r.limits(parts[0].to_float(), parts[1].to_float(), parts[2].to_float() if parts.size() > 2 and parts[2].is_valid_float() else r.step_value)
				for part in parts:
					if part.begins_with("suffix:"):
						r.unit(StringName(part.trim_prefix("suffix:")))
			return r
		TYPE_OBJECT when hint == PROPERTY_HINT_RESOURCE_TYPE:
			return resource(obj, p, l, hs)
		TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, \
				TYPE_PACKED_FLOAT64_ARRAY, TYPE_PACKED_STRING_ARRAY:
			return values(obj, p, l)
		TYPE_ARRAY when _builtin_element(hint, hs) in [TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_STRING_NAME]:
			return values(obj, p, l)
		TYPE_ARRAY when (hint == PROPERTY_HINT_TYPE_STRING and hs.begins_with("%d/" % TYPE_OBJECT)) \
				or (hint == PROPERTY_HINT_ARRAY_TYPE and class_factory(hs).is_valid()):
			# exported: "24/17:ClassName"; plain typed array: "ClassName"
			var cls := hs.get_slice(":", 1) if hs.contains(":") else hs
			return list(obj, p, l if l != "" else String(p).capitalize(),
					func(item: Object, _i: int) -> Array: return auto_all(item, {"sections": false}),
					class_factory(cls))
	var shown := l if l != "" else String(p).capitalize()
	return note("%s: %s" % [shown, TwkParamForm.fmt_value(obj.get(p))])


## Element type of a typed array from its hint (TYPE_NIL when not a built-in type).
static func _builtin_element(hint: int, hs: String) -> int:
	if hint == PROPERTY_HINT_TYPE_STRING and hs != "":
		var lead := hs.get_slice(":", 0).get_slice("/", 0)
		return lead.to_int() if lead.is_valid_int() else TYPE_NIL
	if hint == PROPERTY_HINT_ARRAY_TYPE:
		return {"int": TYPE_INT, "float": TYPE_FLOAT, "String": TYPE_STRING, "StringName": TYPE_STRING_NAME}.get(hs, TYPE_NIL)
	return TYPE_NIL


## {label: Callable() -> instance} for every script class extending `base` (an engine
## class or a class_name), for list() "+ Add" menus. label_fn(class_name) -> String
## (default: the name capitalized). include_base adds `base` itself.
static func subclass_factories(base: String, include_base := false, label_fn := Callable()) -> Dictionary:
	var parent := {}
	for g in ProjectSettings.get_global_class_list():
		parent[String(g["class"])] = String(g.base)
	var names: Array = []
	for cls: String in parent:
		var c := cls
		while parent.has(c) and c != base:
			c = parent[c]
		if (c == base or ClassDB.is_parent_class(c, base)) and cls != base:
			names.append(cls)
	if include_base:
		names.append(base)
	names.sort()
	var out := {}
	for cls: String in names:
		var f := class_factory(cls)
		if f.is_valid():
			out[str(label_fn.call(cls)) if label_fn.is_valid() else cls.capitalize()] = f
	return out


## Callable() -> new instance of an engine class or a script class_name (invalid
## when it can't be made).
static func class_factory(cls: String) -> Callable:
	if ClassDB.class_exists(cls):
		return (func() -> Object: return ClassDB.instantiate(cls)) if ClassDB.can_instantiate(cls) else Callable()
	for g in ProjectSettings.get_global_class_list():
		if String(g["class"]) == cls:
			var path: String = g.path
			return func() -> Object: return (load(path) as Script).new()
	return Callable()


## Starts a section. With a card style, the parameters after it go inside the card.
static func section(title: String, subtitle_ := "") -> TwkParam:
	var r := _make(&"section", null, &"", title)
	r.subtitle = subtitle_
	return r


static func sub(title: String, on_remove := Callable()) -> TwkParam:
	var r := _make(&"sub", null, &"", title)
	r.data.on_remove = on_remove
	return r


static func note(text_: String) -> TwkParam:
	return _make(&"note", null, &"", text_)


## Rich-text block whose content comes from fn() -> String (bbcode), refreshed with the form.
static func info(fn: Callable) -> TwkParam:
	var r := _make(&"info", null, &"", " ")
	r.hint_fn = fn
	return r


static func button(l: String, action: Callable) -> TwkParam:
	var r := _make(&"button", null, &"", l)
	r.data.action = action
	return r


## Editable array of Resources: each item shows item_schema(item, index) -> Array[TwkParam]
## under a header with a remove button and an item menu; `factory()` -> Resource enables
## "+ Add" and insert. title_fn(item) -> String names each item (default: display_name,
## resource_name or index). Options: reorderable(), duplicable(), max_items(),
## min_items(), foldable(), item_badge(), renamable() (see TwkListField).
## `factory` may also be {label: Callable} (several item classes: "+ Add" opens a menu;
## see subclass_factories()). l = "": no section of its own, the items only.
static func list(obj: Object, p: StringName, l: String, item_schema: Callable,
		factory: Variant = Callable(), title_fn := Callable()) -> TwkParam:
	var r := _make(&"list", obj, p, l)
	r.label = l
	r.data.item_schema = item_schema
	if factory is Dictionary:
		r.data.factories = factory
		r.data.factory = Callable()
	else:
		r.data.factory = factory if factory is Callable else Callable()
	r.data.title_fn = title_fn
	return r


## list(): drag grip + Move up / down to reorder items.
func reorderable() -> TwkParam:
	data.reorderable = true
	return self


## list(): "Duplicate" in the item menu (deep copy, inserted after the item).
func duplicable() -> TwkParam:
	data.duplicable = true
	return self


## list(): no "+ Add" / insert past `n` items.
func max_items(n: int) -> TwkParam:
	data.max_items = n
	return self


## list(): items can't be removed below `n`.
func min_items(n: int) -> TwkParam:
	data.min_items = n
	return self


## list(): a small badge before each item's title: fn(item, index) -> String ("" = none).
func item_badge(fn: Callable) -> TwkParam:
	data.item_badge_fn = fn
	return self


## list(): each item's title can be renamed by double-clicking it (edits `prop`
## of the item, e.g. display_name), instead of a separate name field.
func renamable(prop: StringName = &"display_name") -> TwkParam:
	data.rename_prop = prop
	return self


## Any widget kind registered with TwkParamForm.register_widget().
static func custom(k: StringName, obj: Object = null, p: StringName = &"", l := "", payload := {}) -> TwkParam:
	var r := _make(k, obj, p, l)
	r.data = payload
	return r


# ------------------------------------------------------------------ options (chainable)

func limits(lo: float, hi: float, step := -1.0) -> TwkParam:
	min_value = lo
	max_value = hi
	allow_lesser = lo < 0.0
	if step > 0.0:
		step_value = step
	return self


func unit(u: StringName) -> TwkParam:
	unit_id = u
	return self


func hint(fn: Callable) -> TwkParam:
	hint_fn = fn
	return self


func tip(t: String) -> TwkParam:
	tooltip = t
	return self


func visible_if(fn: Callable) -> TwkParam:
	visible_fn = fn
	return self


func rebuilds() -> TwkParam:
	rebuild_on_change = true
	return self


## Merges extra options into `data` (e.g. {"add_label": "Long cycle"} for lists).
func with_data(extra: Dictionary) -> TwkParam:
	data.merge(extra, true)
	return self


## section() / list(): the user can fold it to its header; the state is remembered
## (per form, and across sessions with form.state_key).
func foldable(default_open := true) -> TwkParam:
	data.foldable = true
	data.fold_default = default_open
	return self


## While the value equals `sentinel` (meaning "not set, keep what is there"), the row
## shows a `keep_label` toggle instead of the widget. Unticking it restores the last
## value, else `initial`, else the script default (rows built with form.row()).
func optional(sentinel: Variant, keep_label := "Keep", initial: Variant = null) -> TwkParam:
	data.optional = {"sentinel": sentinel, "keep_label": keep_label, "initial": initial}
	return self


func no_reset() -> TwkParam:
	resettable = false
	return self


func strict() -> TwkParam:
	allow_greater = false
	allow_lesser = false
	return self


# ------------------------------------------------------------------ value access

func get_value() -> Variant:
	return target.get(prop) if target else null


## Default declared in the target's script (`var x := 4.5`), or null.
func default_value() -> Variant:
	var sc := target.get_script() as Script if target else null
	return sc.get_property_default_value(prop) if sc else null
