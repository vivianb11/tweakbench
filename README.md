# Tweakbench

Building blocks for Godot editor main screens and in-game tuning panels: parameter forms with units and live hints, presets, input bindings, graphs, a node editor, a 3D viewport, rebindable shortcuts, and panels that pop out to their own windows.

Tweakbench adds nothing to the editor by itself. Other plugins build their screens from its `Twk*` classes.

Made for Godot 4.6.

## What's in it

| Folder | Class | What it does |
|---|---|---|
| `forms/` | `TwkParamForm`, `TwkParam`, `TwkFormStyle`, `TwkCardStyle`, `TwkFormat` | Editable forms built from a schema, with undo / redo, reset, hints and units. Work in the editor and at runtime. |
| `widgets/` | `TwkInlineName`, `TwkDropZone`, `TwkDragCancel`, `TwkTagList` | Rename in place, drag and drop, right-click / Esc cancels a drag, tag rows. |
| `presets/` | `TwkPresets`, `TwkPresetBar` | `.tres` presets: pick, save, duplicate, "use in game", unsaved state. |
| `input/` | `TwkInputBindings`, `TwkActionBinding`, `TwkBindingsWidget` | Input bindings as data (keys, mouse, pad) and an editor for them. |
| `input/` | `TwkShortcuts`, `TwkShortcutCapture` | Rebindable editor shortcuts. |
| `views/` | `TwkGraph` | 2D graphs with grid, zoom, pan and reset. |
| `views/` | `TwkNodeGraph` | Node editor (Blender style): typed sockets, wires, zones that hold nodes, add menu, drag and drop from lists, save / load. |
| `views/` | `TwkViewport3D` | 3D view with look / orbit camera and overlay labels. |
| `screen/` | `TwkToolbar` | Top-bar buttons that use those shortcuts. |
| `screen/` | `TwkPageList`, `TwkSceneTabs`, `TwkEditorBar` | Grouped page sidebar, scene tabs, editor bar. |
| `screen/` | `TwkFullscreen`, `TwkDetach` | Full view (docks hidden), pop-out windows. |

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
form.undo_redo = plugin.get_undo_redo()     # optional
form.style = TwkFormStyle.cards()            # optional look (default: flat)
form.schema = func() -> Array: return [TwkParam.auto(cfg, &"gain_per_second")]
form.edited.connect(func(_o, _p): cfg.emit_changed())
add_child(form)
```

## Credits

Designed by [vivianb11](https://github.com/vivianb11). Code written with the help of [Claude](https://claude.com/claude-code) (Anthropic).

## License

MIT, see [LICENSE](LICENSE).
