@tool
extends EditorPlugin
## Screen Kit: a library of classes (Kit*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("screen_kit", true)
##
## What is in it:
##   KitParamForm / KitParam / KitFormStyle   forms from a schema (undo, reset, hints)
##   KitInlineName                            a name you click and type in place
##   KitDropZone (+ handle())                 drag an item onto "Drop here" strips
##   KitGraph                                 2D graphs: world mapping, grid, zoom / pan / reset
##   KitViewport3D                            3D view: look / orbit camera, overlay labels, reset
##   KitPresets / KitPresetBar                .tres presets: pick, save, duplicate, use in game, unsaved
##   KitBindingsWidget                        key / pad bindings editor (form widget)
##   KitShortcuts / KitToolbar                rebindable shortcuts, top-bar buttons using them
##   KitDragCancel                            right-click / Esc cancels a value drag
##   KitPageList, KitEditorBar, KitSceneTabs, KitFullscreen, KitDetach, KitFormat

const ID := "screen_kit"


func _get_plugin_name() -> String:
	return "Screen Kit"
