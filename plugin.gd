@tool
extends EditorPlugin
## Screen Kit: a library of classes (Kit*) for other editor plugins. Nothing to add
## to the editor by itself; plugins that use it make sure it is enabled:
##   EditorInterface.set_plugin_enabled("screen_kit", true)

const ID := "screen_kit"


func _get_plugin_name() -> String:
	return "Screen Kit"
