@tool
extends EditorPlugin
## Tweakbench: a library of classes (Twk*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("tweakbench", true)
##
## What is in it, by folder:
##   forms/    TwkParamForm / TwkParam / TwkFormStyle / TwkCardStyle   forms from a schema
##             (undo, reset, hints), TwkFormat value formatting
##   widgets/  TwkInlineName (rename in place), TwkTagList, TwkDropZone (+ handle()),
##             TwkDragCancel (right-click / Esc cancels a value drag)
##   presets/  TwkPresets / TwkPresetBar   .tres presets: pick, save, duplicate, use in game
##   input/    TwkInputBindings / TwkActionBinding / TwkBindingsWidget   bindings data + editor,
##             TwkShortcuts / TwkShortcutCapture   rebindable editor shortcuts
##   views/    TwkGraph (2D, zoom / pan / reset), TwkNodeGraph (node editor with zones),
##             TwkViewport3D (look / orbit camera)
##   screen/   TwkPageList, TwkSceneTabs, TwkEditorBar, TwkToolbar, TwkFullscreen, TwkDetach

const ID := "tweakbench"


func _get_plugin_name() -> String:
	return "Tweakbench"


func _enter_tree() -> void:
	TwkShot.watch()  # a --twk-shot run fails cleanly if no tool registers the screen
