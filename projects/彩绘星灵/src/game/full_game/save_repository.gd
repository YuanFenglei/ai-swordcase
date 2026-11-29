extends RefCounted
const StartupTrace = preload("res://full_game/startup_trace.gd")
## File transactions only. Loading returns a detached candidate, never writes a live simulation.
const Codec = preload("res://full_game/save_codec.gd")
var path := "user://painted_star_planets_v3.json"
var error := ""
var recovered_backup_path := ""


func read_candidate(validate: Callable) -> Dictionary:
	var _startup_span := StartupTrace.scope("save_repository.gd:read_candidate")
	var found := false
	for source in [path, path + ".bak"]:
		if not FileAccess.file_exists(source):
			continue
		found = true
		var parser := JSON.new()
		if parser.parse(FileAccess.get_file_as_string(source)) != OK:
			continue
		var raw: Variant = parser.data
		if not raw is Dictionary or raw.get("version") != 3:
			continue
		var value: Variant = Codec.decode(raw)
		if not value is Dictionary or not validate.call(value):
			continue
		return {"payload": value, "backup": source != path}
	if found:
		error = "存档及备份校验失败，原文件保留；未载入损坏的染色数据"
	return {}


func accept(candidate: Dictionary) -> void:
	error = ""
	recovered_backup_path = path if candidate.backup else ""


func write(payload: Dictionary) -> bool:
	var temp := path + ".tmp"
	if not _write_temp(temp, payload):
		return false
	var absolute := ProjectSettings.globalize_path(path)
	var backup := absolute + ".bak"
	if FileAccess.file_exists(path) and not _rotate(absolute, backup):
		error = "无法备份旧存档，当前现场保留"
		return false
	if DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), absolute) != OK:
		if FileAccess.file_exists(backup):
			DirAccess.copy_absolute(backup, absolute)
		error = "保存替换失败，已保留旧存档"
		return false
	error = ""
	recovered_backup_path = ""
	return true


func _write_temp(temp: String, payload: Dictionary) -> bool:
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		error = "保存失败，当前现场保留；请检查磁盘空间"
		return false
	file.store_string(JSON.stringify(Codec.encode(payload), "", true, true))
	file.flush()
	var result := file.get_error()
	file.close()
	if result != OK:
		error = "保存写入失败，未替换上次存档"
		return false
	return true


func _rotate(absolute: String, backup: String) -> bool:
	# Never replace a good recovered backup with the rejected primary.
	if recovered_backup_path == path:
		var rejected := absolute + ".rejected"
		var index := 0
		while FileAccess.file_exists(rejected):
			index += 1
			rejected = absolute + ".rejected." + str(index)
		return DirAccess.rename_absolute(absolute, rejected) == OK
	if FileAccess.file_exists(backup) and DirAccess.remove_absolute(backup) != OK:
		return false
	return DirAccess.rename_absolute(absolute, backup) == OK
