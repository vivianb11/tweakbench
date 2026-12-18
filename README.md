# Tweakbench

Building blocks for Godot editor main screens and in-game tuning panels: parameter forms with units, hints and validation (one line for a whole resource), lists, a changes-only mode for modifier-style data, presets and unsaved tracking, resource indexes, step tracks, comparison tables, charts, a node editor, 3D previews, an asset grid, rebindable shortcuts, command-line screenshots, and panels that pop out to their own windows.

Tweakbench adds nothing to the editor by itself. Other plugins build their screens from its `Twk*` classes.

Made for Godot 4.6.

## What's in it

| Folder | Class | What it does |
|---|---|---|
| `forms/` | `TwkParamForm`, `TwkParam`, `TwkFormStyle`, `TwkCardStyle`, `TwkFormat` | Editable forms built from a schema, with undo / redo, reset, hints and units. Work in the editor and at runtime. `TwkParam.auto_all(obj)` builds a whole grouped form from an object's exports. |
| `forms/` | `TwkFormWidgets`, `TwkResourceField`, `TwkListField` | The form's field kinds: numbers, text, multi-line text, colours, choices, resource picker, optional values ("Keep"), and lists (reorder, duplicate, insert, limits, folding, badges, save as file / embed). |
| `forms/` | `TwkValueFields` | More field kinds: lists of numbers / texts (`TwkParam.values`), one entry of a list (`num_at`), a sub-resource's own form with changes only (`subform`), references to existing files picked into an array (`refs`). |
| `forms/` | `TwkFieldPicker` | "Changes only" mode (`form.only_changed`): hides fields at their neutral value, "+ Add field" shows one, ✕ resets it. |
| `forms/` | `TwkValidation` | `form.validate_fn`: row markers, section counts; the same results on page lists and track views. |
| `forms/` | `TwkMultiTarget` | `form.targets = [a, b, c]`: one form over several objects of a class; differing values show "—", an edit writes them all in one undo step. |
| `forms/` | `TwkClipboard` | Copy / paste a value or a whole resource (changed fields only), from rows and list items, undoable. |
| `widgets/` | `TwkInlineName`, `TwkDropZone`, `TwkDragCancel`, `TwkTagList` | Rename in place, drag and drop, right-click / Esc cancels a drag, tag rows. |
| `widgets/` | `TwkMenu`, `TwkToast` | Context menus from a list, short fading messages. |
| `widgets/` | `TwkAssetGrid` | Thumbnails of files in folders, with search and size; also a popup picker. |
| `presets/` | `TwkPresets`, `TwkPresetBar` | `.tres` presets: pick, save, duplicate, "use in game", unsaved state. |
| `presets/` | `TwkDirtyTracker` | Unsaved state of any resources (undo back to saved clears it), save / revert, Save / Discard / Cancel dialog. |
| `presets/` | `TwkResourceIndex` | The resource files of a class in some folders, grouped and searchable; fills a `TwkPageList`. |
| `input/` | `TwkInputBindings`, `TwkActionBinding`, `TwkBindingsWidget` | Input bindings as data (keys, mouse, pad) and an editor for them. |
| `input/` | `TwkShortcuts`, `TwkShortcutCapture` | Rebindable editor shortcuts. |
| `views/` | `TwkGraph` | 2D graphs with grid, zoom, pan and reset. |
| `views/` | `TwkChart` | Line, step and bar charts with categories, legend toggles and a hover readout. |
| `views/` | `TwkTrackView` | Rows of steps (badges, states, connectors, "+" slot, drag to reorder). |
| `views/` | `TwkTable` | Spreadsheet: objects as rows, properties as columns, cells are the form's fields (undo), sort by column, column chooser, frozen first column. |
| `views/` | `TwkCompareTable` | Values across columns, better / worse highlighted. |
| `views/` | `TwkNodeGraph` | Node editor (Blender style): typed sockets, wires, zones that hold nodes (renamed in place), add menu, drag and drop from lists, per-element options (deletable, renamable, movable, resizable), quiet building and user-only change signals, save / load. |
| `views/` | `TwkViewport3D` | 3D view with look / orbit camera, overlay labels, model previews (`show_scene`, `frame`, turntable). |
| `screen/` | `TwkToolbar` | Top-bar buttons that use those shortcuts. |
| `screen/` | `TwkPageList`, `TwkSceneTabs`, `TwkEditorBar` | Grouped page sidebar (search, icons, badges, folding groups), scene tabs, editor bar. |
| `screen/` | `TwkFullscreen`, `TwkDetach` | Full view (docks hidden), pop-out windows. |
| `screen/` | `TwkLayoutState` | Remembers UI state per tool (splits, folds, selected page…) in the editor or `user://`. |
| `screen/` | `TwkShot` | Screenshots of a tool's screens and pages from the command line. |
| `examples/` | demo | A screen using every class above on dummy data. |

Each script starts with a short usage example in its doc comment.

## Install

The repo root is the addon folder. It goes in `addons/tweakbench`.

**As a git submodule** (recommended: update it from any project and pin a version per project):

```sh
git submodule add https://github.com/vivianb11/tweakbench.git addons/tweakbench
```

Clone projects that use it with `git clone --recurse-submodules`, or run `git submodule update --init` after cloning.

Update a project to the latest version:

```sh
git submodule update --remote addons/tweakbench
```

**Or copy** the files into `addons/tweakbench`.

Then turn it on in *Project Settings › Plugins*, or from your own plugin:

```gdscript
if not EditorInterface.is_plugin_enabled("tweakbench"):
    EditorInterface.set_plugin_enabled("tweakbench", true)
```

## Quick example

```gdscript
var form := TwkParamForm.new()
form.undo_redo = plugin.get_undo_redo()          # optional
form.style = TwkFormStyle.cards()                 # optional look (default: flat)
form.schema = func() -> Array: return TwkParam.auto_all(res)   # every @export, grouped
form.only_changed = true                          # optional: only fields away from their default
form.edited.connect(func(_o, _p): res.emit_changed())
add_child(form)
```

Pick fields one by one when you want more control:

```gdscript
form.schema = func() -> Array: return [
    TwkParam.section("Movement").foldable(),
    TwkParam.auto(res, &"speed"),
    TwkParam.num(res, &"cooldown").limits(0, 10, 0.1).unit(&"s").optional(-1.0, "Keep"),
    TwkParam.list(res, &"tiers", "Tiers", func(t, i): return TwkParam.auto_all(t), func(): return Tier.new()) \
        .reorderable().duplicable().max_items(5).foldable(),
]
```

## Demo

Open `examples/demo.tscn` and run it (F6). It shows forms, the changes-only mode, lists, the track view, the comparison table, the spreadsheet table, editing all items at once, the chart, the 3D preview, the asset grid, unsaved tracking, validation, copy / paste and toasts on a few dummy resources in `examples/data/`.

## Screenshots from the command line

A tool registers its screen with `TwkShot.register(screen_id, open_fn)` (an editor main screen also gives its name: `register(screen_id, open_fn, "My Tool")`, and TwkShot switches to it before capturing); then (not with `--headless`, a renderer is needed):

```sh
# a runtime screen
godot --path <project> res://addons/tweakbench/examples/demo.tscn -- --twk-shot=tweakbench_demo:chart --twk-shot-out=/tmp/chart.png
# an editor main screen (the plugin registers it when it loads)
godot --path <project> -e -- --twk-shot=my_tool:page --twk-shot-out=/tmp/page.png --twk-shot-delay=1
```

`--twk-shot=<screen>[:<page>]`, `--twk-shot-out=<path.png>`, `--twk-shot-delay=<seconds>` (default 0.5). Godot quits with exit code 0 once the PNG is saved, 1 on failure or if nothing registers the screen within 30 s.

## Changes

### 1.3.2

Fixes:

- `TwkPageList.select()` unpresses the row selected before (two rows looked selected).
- `TwkNodeGraph`: dragging a node out of its zone no longer stretches the zone (the node leaves it).
- `TwkShot` quits the editor the way closing its window does (a bare quit could crash it after a shot).

New: a zone can be grabbed anywhere on an empty spot of its body (click selects it, drag moves it with its nodes).

Behaviour change: a left drag starting inside a zone moves the zone; to box-select there, hold Shift or Ctrl, or start outside the zone.

### 1.3.1

New:

- `TwkNodeGraph`: double-click a zone's title to rename it; options per node / zone (`add_zone(rect, title, color, id, {"deletable": false, ...})`, `set_options`, `options`); `zone_added`, `zone_removed`, `zone_renamed`, `node_renamed` signals; `begin_build()` / `end_build()` (no signals while building); `user_changed` (user actions only); `set_node_color()`.
- Forms: `TwkParam.values()` (and `auto()` on `Array[float]` / `[int]` / `[String]` / `Packed*Array`), `num_at()`, `subform()`, `refs()`; `list()` takes `{label: factory}` for several item classes, with `TwkParam.subclass_factories()`; `form.widgets` for kinds of one form only.
- `TwkPageList.is_group_shown()`; `TwkShot.register(..., main_screen)`.

Behaviour changes to know when updating:

- `TwkNodeGraph.can_link` is asked only for the wires the user draws; `link()` from code no longer asks it.
- `TwkParam.list(obj, prop, "", ...)`: an empty label now means no section (it used to fall back to the property's name).
- `TwkParam.auto()` gives an editable field for lists of numbers / texts (it was a read-only note).
- `TwkPageList` rows are no longer flat buttons: the selected row shows by its text colour and background, icons keep their colours. While searching, groups with no match are hidden.
- `TwkParamForm.register_widget()` warns when given a method of a node or a lambda made in one (use `form.widgets`).

### 1.3

New: `TwkParam.auto_all()`, the changes-only mode, resource picker, optional values, multi-line text, richer lists, `TwkTrackView`, `TwkResourceIndex`, `TwkDirtyTracker`, `TwkShot`, `TwkCompareTable`, `TwkChart`, 3D previews, `TwkAssetGrid`, `TwkMenu`, `TwkToast`, `TwkLayoutState`, foldable sections, `TwkClipboard`, validation, `TwkTable` (spreadsheet view), `TwkParamForm.targets` (one form over several objects, `TwkMultiTarget`), and the demo.

Behaviour changes to know when updating:

- `TwkParam.auto()` now gives a Vector3 field for `Vector3` properties and a read-only note for types it has no field for (it used to give a number field for both), a resource picker for resources and a list for typed arrays of resources.
- `TwkPageList` puts each page in a row (button + badges): `button(id)` still returns the page's button, but the list's direct children are now rows.
- `list()` items have a ⋯ menu and a right-click menu; items fall back to `resource_name` before their index for their title.
- The form's widget builders moved to `TwkFormWidgets` / `TwkListField` / `TwkResourceField` (they were private functions of `TwkParamForm`).
- `TwkPresets` keeps its API; its unsaved state now comes from `TwkDirtyTracker`.

## Credits

Designed by [vivianb11](https://github.com/vivianb11). Code written with the help of [Claude](https://claude.com/claude-code) (Anthropic).

## License

MIT, see [LICENSE](LICENSE).
