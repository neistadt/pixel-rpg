class_name Tombstone
extends RefCounted
## Reads the few useful parts of Android's native crash trace: the signal, the abort message
## and the call stacks. The trace is a protobuf message (AOSP
## debuggerd/proto/tombstone.proto); this walks its fields and skips everything else.

# Tombstone field numbers.
const CRASHED_THREAD := 6
const SIGNAL := 10
const ABORT_MESSAGE := 14
const CAUSE := 15
const THREADS := 16


## "SIGSEGV", or "" if [param bytes] doesn't say.
static func signal_name(bytes: PackedByteArray) -> String:
	var signals := _parts(fields(bytes), SIGNAL)
	return _text(fields(signals[0]), 2) if not signals.is_empty() else ""


## Readable lines for a trace, at most [param max_frames] calls deep. [param every_thread]: what the others did too, and which
## builds of the libraries those were (to look up the names of the calls).
static func describe(bytes: PackedByteArray, max_frames: int, every_thread: bool = false) -> String:
	var lines := PackedStringArray()
	var top := fields(bytes)
	for s: PackedByteArray in _parts(top, SIGNAL):
		var signal_fields := fields(s)
		lines.append("signal %d %s %s, address 0x%x" % [_number(signal_fields, 1), _text(signal_fields, 2), _text(signal_fields, 4), _number(signal_fields, 9)])
	if top.has(ABORT_MESSAGE):
		lines.append("abort: " + _text(top, ABORT_MESSAGE))
	for c: PackedByteArray in _parts(top, CAUSE):
		lines.append("cause: " + _text(fields(c), 1))
	var crashed := _number(top, CRASHED_THREAD)
	var others := PackedStringArray()
	var builds: Dictionary[String, String] = {}
	for entry: PackedByteArray in _parts(top, THREADS):
		var pair := fields(entry)
		var is_crashed := _number(pair, 1) == crashed
		if not is_crashed and not every_thread:
			continue
		var into := PackedStringArray()
		for t: PackedByteArray in _parts(pair, 2):
			var thread := fields(t)
			into.append("%sthread %d %s" % ["" if is_crashed else "\n", _number(pair, 1), _text(thread, 2)])
			var frames := _parts(thread, 4)
			for i: int in mini(max_frames, frames.size()):
				var f := fields(frames[i])
				var file := _text(f, 6).get_file()
				into.append("#%02d %x %s %s+%d" % [i, _number(f, 1), file, _text(f, 4), _number(f, 5)])
				if _text(f, 8) != "":
					builds[file] = _text(f, 8)
		if is_crashed:
			lines.append_array(into)
		else:
			others.append_array(into)
	lines.append_array(others)
	if every_thread and not builds.is_empty():
		lines.append("\nLibraries (build ids):")
		for file: String in builds:
			lines.append("%s %s" % [file, builds[file]])
	return "\n".join(lines) if not lines.is_empty() else "(unreadable trace, %d bytes)" % bytes.size()


## One protobuf message as field number -> its values (int or PackedByteArray), in order.
## Stops at the first malformed field, keeping what was read.
static func fields(bytes: PackedByteArray) -> Dictionary:
	var out: Dictionary = {}
	var r := Reader.new(bytes)
	while r.at < bytes.size():
		var tag := r.varint()
		var value: Variant = 0
		match tag & 7:
			0:
				value = r.varint()
			1:
				r.at += 8
			2:
				var length := r.varint()
				if length < 0 or length > bytes.size() - r.at:
					return out
				value = bytes.slice(r.at, r.at + length)
				r.at += length
			5:
				r.at += 4
			_:
				return out
		var number := tag >> 3
		var values: Array = out.get_or_add(number, [])
		values.append(value)
	return out


## Steps through a message's bytes.
class Reader:
	extends RefCounted
	var bytes: PackedByteArray
	var at: int = 0

	func _init(b: PackedByteArray) -> void:
		bytes = b

	## Protobuf's variable-length number: 7 bits per byte, lowest first.
	func varint() -> int:
		var value := 0
		var shift := 0
		while at < bytes.size() and shift < 64:
			var b := bytes[at]
			at += 1
			value |= (b & 0x7f) << shift
			if b < 0x80:
				break
			shift += 7
		return value


static func _number(message: Dictionary, number: int) -> int:
	var values: Array = message.get(number, [])
	return values[0] if not values.is_empty() and values[0] is int else 0


static func _text(message: Dictionary, number: int) -> String:
	var parts := _parts(message, number)
	return parts[0].get_string_from_utf8() if not parts.is_empty() else ""


static func _parts(message: Dictionary, number: int) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	for value: Variant in message.get(number, []):
		if value is PackedByteArray:
			out.append(value)
	return out
