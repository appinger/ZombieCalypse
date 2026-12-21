extends RefCounted
## Independent of the save system. Flush every record so that even a hard
## interruption leaves the last completed frame and the previous run intact.
const FOLDER := "user://diagnostics"
const INTERVAL_MS := 10000
const KEEP := 8
var _file: FileAccess
var _next_ms := 0
var _last_frame_ms := 0
var _longest_ms := 0
var _slow_frames := 0

func begin() -> void:
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER)) != OK:
		push_warning("LastColony: cannot create diagnostics folder.")
		return
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var name := "camp-%s-%d-%d.jsonl" % [stamp, OS.get_process_id(), Time.get_ticks_msec()]
	_file = FileAccess.open(FOLDER.path_join(name), FileAccess.WRITE)
	if not _file:
		push_warning("LastColony: cannot open session log.")
		return
	var previous := PackedStringArray()
	for entry in DirAccess.get_files_at(FOLDER):
		if entry != name and entry.begins_with("camp-") and entry.ends_with(".jsonl"):
			previous.append(entry)
	previous.sort()
	for i in range(previous.size() - KEEP + 1):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER.path_join(previous[i])))
	record("start", {}, 0, {
		"engine": Engine.get_version_info().string, "pid": OS.get_process_id(),
		"video": DisplayServer.get_name(), "renderer": RenderingServer.get_current_rendering_method(),
		"audio": AudioServer.get_driver_name(), "debugger": EngineDebugger.is_active()
	})
	print("LastColony diagnostics: ", _file.get_path_absolute())

func pulse(s: Dictionary, speed: int, in_menu: bool) -> void:
	if not _file: return
	var now := Time.get_ticks_msec()
	if _last_frame_ms:
		var elapsed := now - _last_frame_ms
		_longest_ms = maxi(_longest_ms, elapsed)
		if elapsed >= 50: _slow_frames += 1
	_last_frame_ms = now
	if now >= _next_ms:
		_next_ms = now + INTERVAL_MS
		record("heartbeat", s, speed, {"menu": in_menu, "max_frame_ms": _longest_ms,
			"frames_ge_50ms": _slow_frames, "nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			"video_bytes": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED))})
		_longest_ms = 0
		_slow_frames = 0

func record(event: String, s: Dictionary, speed: int, details := {}) -> void:
	if not _file: return
	var row := {"utc": Time.get_datetime_string_from_system(true) + "Z",
		"elapsed_ms": Time.get_ticks_msec(), "event": event, "speed": speed,
		"godot_memory_bytes": OS.get_static_memory_usage(), "fps": Engine.get_frames_per_second()}
	if not s.is_empty():
		row.merge({"tick": s.tick, "day": s.day, "minute": s.minute, "outcome": s.outcome,
			"buildings": s.buildings.size(), "threats": s.threats})
	row.merge(details)
	_file.store_line(JSON.stringify(row))
	_file.flush()

func finish(s: Dictionary, speed: int) -> void:
	if _file:
		record("scene_exit", s, speed)
		_file.close()
		_file = null
