@tool
extends EditorPlugin
## Tweakbench: a library of classes (Tweak*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("tweakbench", true)
##
## What is in it:
##   TweakParamForm / TweakParam / TweakFormStyle   forms from a schema (undo, reset, hints)
##   TweakInlineName                                a name you click and type in place
##   TweakDropZone (+ handle())                     drag an item onto "Drop here" strips
##   TweakGraph                                     2D graphs: world mapping, grid, zoom / pan / reset
##   TweakViewport3D                                3D view: look / orbit camera, overlay labels, reset
##   TweakPresets / TweakPresetBar                  .tres presets: pick, save, duplicate, use in game, unsaved
##   TweakBindingsWidget                            key / pad bindings editor (form widget)
##   TweakShortcuts / TweakToolbar                  rebindable shortcuts, top-bar buttons using them
##   TweakDragCancel                                right-click / Esc cancels a value drag
##   TweakPageList, TweakEditorBar, TweakSceneTabs, TweakFullscreen, TweakDetach, TweakFormat

const ID := "tweakbench"


func _get_plugin_name() -> String:
	return "Tweakbench"
