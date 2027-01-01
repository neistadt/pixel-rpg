@tool
extends EditorPlugin
## Adds the PixelUpdater Android library to Android exports. The AAR is built in CI from
## plugins/pixel_updater_android and copied to addons/pixel_updater/bin/ before export: one that updates the app
## itself, and one that leaves it to Google Play for the preset for it (custom feature "play").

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
		return PackedStringArray(["pixel_updater/bin/pixel_updater-%s-release.aar" % ("play" if _for_play() else "dev")])

	## The same version as in plugins/pixel_updater_android/build.gradle.kts.
	func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["com.google.android.play:app-update:2.1.0"] if _for_play() else [])

	func _for_play() -> bool:
		return get_export_preset().get_custom_features().contains("play")

	func _get_name() -> String:
		return "PixelUpdater"
