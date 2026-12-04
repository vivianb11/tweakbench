@tool
extends EditorPlugin
## Tweakbench: a library of classes (Twk*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("tweakbench", true)
##
## What is in it:
##   TwkParamForm / TwkParam / TwkFormStyle   forms from a schema (undo, reset, hints)
##   TwkInlineName                            a name you click and type in place
##   TwkDropZone (+ handle())                 drag an item onto "Drop here" strips
##   TwkGraph                                 2D graphs: world mapping, grid, zoom / pan / reset
##   TwkViewport3D                            3D view: look / orbit camera, overlay labels, reset
##   TwkPresets / TwkPresetBar                .tres presets: pick, save, duplicate, use in game, unsaved
##   TwkBindingsWidget                        key / pad bindings editor (form widget)
##   TwkShortcuts / TwkToolbar                rebindable shortcuts, top-bar buttons using them
##   TwkDragCancel                            right-click / Esc cancels a value drag
##   TwkPageList, TwkEditorBar, TwkSceneTabs, TwkFullscreen, TwkDetach, TwkFormat

const ID := "tweakbench"


func _get_plugin_name() -> String:
	return "Tweakbench"
