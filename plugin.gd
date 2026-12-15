@tool
extends EditorPlugin
## Tweakbench: a library of classes (Twk*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("tweakbench", true)
##
## What is in it, by folder:
##   forms/    TwkParamForm / TwkParam (auto_all, only_changed, validate_fn) / TwkFormStyle /
##             TwkCardStyle, TwkFormWidgets / TwkResourceField / TwkListField (field kinds),
##             TwkFieldPicker, TwkValidation, TwkClipboard, TwkFormat value formatting
##   widgets/  TwkInlineName, TwkTagList, TwkDropZone (+ handle()), TwkDragCancel,
##             TwkMenu, TwkToast, TwkAssetGrid
##   presets/  TwkPresets / TwkPresetBar, TwkDirtyTracker (unsaved state), TwkResourceIndex
##   input/    TwkInputBindings / TwkActionBinding / TwkBindingsWidget   bindings data + editor,
##             TwkShortcuts / TwkShortcutCapture   rebindable editor shortcuts
##   views/    TwkGraph, TwkChart, TwkTrackView, TwkCompareTable, TwkNodeGraph,
##             TwkViewport3D (look / orbit camera, previews)
##   screen/   TwkPageList, TwkSceneTabs, TwkEditorBar, TwkToolbar, TwkFullscreen, TwkDetach,
##             TwkLayoutState (remembered UI state), TwkShot (command-line screenshots)
##   examples/ demo.tscn: every class on dummy data

const ID := "tweakbench"


func _get_plugin_name() -> String:
	return "Tweakbench"


func _enter_tree() -> void:
	TwkShot.watch()  # a --twk-shot run fails cleanly if no tool registers the screen
