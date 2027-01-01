class_name UpdateStatus
extends RefCounted
## Turns the PixelUpdater plugin's update_status strings into what the title button shows.
## Statuses: "downloading", "progress:<bytes>:<total or -1>", "installing",
## "needs_permission", "error:<message>". From Google Play also "available:<build>" and "none".

var kind: String = ""
## 0..1 while the download size is known, -1 otherwise.
var fraction: float = -1.0
var bytes: int = 0
## The build that waits.
var build_number: int = 0
var label: String = ""


static func parse(status: String) -> UpdateStatus:
	var s := UpdateStatus.new()
	if status.begins_with("progress:"):
		var parts := status.split(":")
		s.kind = "downloading"
		s.bytes = parts[1].to_int() if parts.size() > 1 else 0
		var total := parts[2].to_int() if parts.size() > 2 else -1
		if total > 0:
			s.fraction = clampf(float(s.bytes) / float(total), 0.0, 1.0)
			s.label = "DOWNLOADING %d%%" % int(s.fraction * 100.0)
		else:
			s.label = "DOWNLOADING %.1f MB" % (float(s.bytes) / 1048576.0)
	elif status == "downloading":
		s.kind = "downloading"
		s.label = "DOWNLOADING..."
	elif status == "installing":
		s.kind = "installing"
		s.fraction = 1.0
		s.label = "INSTALLING..."
	elif status == "needs_permission":
		s.kind = "needs_permission"
		s.label = "ALLOW INSTALLS THEN TAP"
	elif status.begins_with("available:"):
		s.kind = "available"
		s.build_number = status.get_slice(":", 1).to_int()
		s.label = "UPDATE TO BUILD %d" % s.build_number
	elif status == "none":
		s.kind = "none"
		s.label = "UP TO DATE"
	else:
		s.kind = "error"
		s.label = "UPDATE FAILED - RETRY"
	return s
