extends TestCase
## The app report copied from the title screen: past endings and native crash traces.


func _varint(value: int) -> PackedByteArray:
	var out := PackedByteArray()
	while value >= 0x80:
		out.append((value & 0x7f) | 0x80)
		value >>= 7
	out.append(value)
	return out


func _int(number: int, value: int) -> PackedByteArray:
	return _varint(number << 3) + _varint(value)


func _bytes(number: int, value: PackedByteArray) -> PackedByteArray:
	return _varint(number << 3 | 2) + _varint(value.size()) + value


func _str(number: int, value: String) -> PackedByteArray:
	return _bytes(number, value.to_utf8_buffer())


func _thread(id: int, name: String, function: String) -> PackedByteArray:
	var frame := _int(1, 0x1234567) + _str(4, function) + _int(5, 300) + _str(6, "/data/app/lib/arm64/libgodot_android.so")
	return _bytes(16, _int(1, id) + _bytes(2, _int(1, id) + _str(2, name) + _bytes(4, frame)))


func _tombstone() -> PackedByteArray:
	var sig := _int(1, 6) + _str(2, "SIGABRT") + _str(4, "SI_TKILL") + _int(9, 0xdead)
	return _int(5, 100) + _int(6, 4242) + _bytes(10, sig) + _str(14, "FORTIFY: destroyed mutex") \
		+ _thread(7, "main", "idle") + _thread(4242, "GLThread 90", "onRenderThreadExiting")


func _report() -> AppCrashReport:
	return AppCrashReport.parse(JSON.stringify({"device": "Test phone", "javaCrash": "", "diary": "a created\nb destroyed\n",
		"exits": [
			{"time": 1766400000000, "pid": 12, "reason": 2, "status": 9, "importance": 100, "process": "p", "description": ""},
			{"time": 1766300000000, "pid": 11, "reason": 5, "status": 6, "importance": 100, "process": "p", "description": "crash"}]}))


func test_native_trace_shows_only_the_crashed_thread() -> void:
	var text := Tombstone.describe(_tombstone(), 30)
	check(text.contains("signal 6 SIGABRT SI_TKILL, address 0xdead"), text)
	check(text.contains("abort: FORTIFY: destroyed mutex"), text)
	check(text.contains("#00 1234567 libgodot_android.so onRenderThreadExiting+300"), text)
	check(not text.contains("idle"), "other threads are left out")


func test_damaged_trace_is_survived() -> void:
	var whole := _tombstone()
	for size: int in whole.size():
		Tombstone.describe(whole.slice(0, size), 30)
	check(Tombstone.describe("nonsense".to_utf8_buffer(), 30) != "", "says something")


func test_report_lists_endings_and_traces_crashes_only() -> void:
	var asked: Array[int] = []
	var text := _report().text(1090, func(index: int) -> PackedByteArray:
		asked.append(index)
		return _tombstone())
	eq(asked, [1] as Array[int], "traces asked for")
	check(text.contains("build 1090") and text.contains("Test phone"), text)
	check(text.contains("[12] killed by a signal, status 9"), text)
	check(text.contains("[11] CRASH (native)"), text)
	check(text.contains("GLThread 90"), text)
	check(text.ends_with("a created\nb destroyed"), text)


func test_latest_crash_ignores_ordinary_endings() -> void:
	eq(_report().latest_crash(), 1766300000000, "newest crash")
	eq(AppCrashReport.parse("{}").latest_crash(), 0, "none")
	eq(AppCrashReport.parse("not json").endings.size(), 0, "bad json")
