class_name ReleaseParser
extends RefCounted
## Finds the newest dev build: from CI's latest.json manifest, or from the GitHub releases list.


class AvailableBuild:
	extends RefCounted
	var build_number: int = 0
	var apk_url: String = ""


## Returns null when no usable release exists.
static func latest_build(releases_json: String, tag_prefix: String = "build-") -> AvailableBuild:
	var data: Variant = JSON.parse_string(releases_json)
	if typeof(data) != TYPE_ARRAY:
		return null
	var releases: Array = data
	var best: AvailableBuild = null
	for release: Dictionary in releases:
		if bool(release.get("draft", false)):
			continue
		var tag := str(release.get("tag_name", ""))
		if not tag.begins_with(tag_prefix):
			continue
		var number_text := tag.substr(tag_prefix.length())
		if not number_text.is_valid_int():
			continue
		var number := number_text.to_int()
		var assets: Array = release.get("assets", [])
		for asset: Dictionary in assets:
			if str(asset.get("name", "")).ends_with(".apk"):
				if best == null or number > best.build_number:
					best = AvailableBuild.new()
					best.build_number = number
					best.apk_url = str(asset.get("browser_download_url", ""))
				break
	return best


## Reads CI's latest.json: {"build": N, "apk_url": "..."}. Returns null when unusable.
static func from_manifest(manifest_json: String) -> AvailableBuild:
	var data: Variant = JSON.parse_string(manifest_json)
	if typeof(data) != TYPE_DICTIONARY:
		return null
	var manifest: Dictionary = data
	var number := int(manifest.get("build", 0))
	var url := str(manifest.get("apk_url", ""))
	if number <= 0 or not url.ends_with(".apk"):
		return null
	var build := AvailableBuild.new()
	build.build_number = number
	build.apk_url = url
	return build
