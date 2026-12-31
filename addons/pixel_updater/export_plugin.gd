@tool
extends EditorPlugin
## Adds the PixelUpdater Android library to Android exports. The AAR is built in CI from
## plugins/pixel_updater_android and copied to addons/pixel_updater/bin/ before export: one that can update the app, and
## one that can't for the preset for Google Play (custom feature "play").

var _export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	_export_plugin = AndroidExportPlugin.new()
	add_export_plugin(_export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(_export_plugin)
	_export_plugin = null


class AndroidExportPlugin:
	extends EditorExportPlugin

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		var play := get_export_preset().get_custom_features().contains("play")
		return PackedStringArray(["pixel_updater/bin/pixel_updater-%s-release.aar" % ("play" if play else "dev")])

	func _get_name() -> String:
		return "PixelUpdater"
