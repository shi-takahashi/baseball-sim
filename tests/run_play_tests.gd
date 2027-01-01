extends SceneTree

const Cases = preload("res://tests/play_cases.gd")
const Snapshot = preload("res://tests/play_snapshot.gd")
const Game = preload("res://match.gd")
const BASELINE := "res://tests/baseline.json"
const CANDIDATE := "res://.godot/play_baseline_candidate.json"
const SCENE := "res://match.tscn"

var differences: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _fail(message: String) -> void:
	printerr(message)
	quit(2)


func _menu(game: Game) -> Dictionary:
	var indices := {}
	for index in game.shot_select.item_count:
		indices[game.shot_select.get_item_text(index)] = index
	var ids := {}
	for group in [[Cases.TEST_SHOTS, Game.TEST_SHOTS, 33], [Cases.RUNNER_TESTS, Game.RUNNER_TESTS, 22]]:
		if group[0].size() != group[2] or group[1].size() != group[2]:
			return {}
		for id in group[0]:
			var label: String = group[0][id]
			if not group[1].has(label) or not indices.has(label) or ids.has(id):
				return {}
			ids[id] = indices[label]
			indices.erase(label)
	return ids if game.shot_select.item_count == 55 else {}


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 4 or args[0] not in ["capture", "compare", "check-diff", "check-input"]:
		return _fail("Use bash tests/regression.sh")
	if change_scene_to_file(SCENE) != OK:
		return _fail(SCENE)
	await scene_changed
	var game := current_scene as Game
	var ids := _menu(game)
	if ids.size() != 55:
		return _fail("条件IDと試合画面の55項目が一致しません")
	if args[0] == "check-input":
		var checks := preload("res://tests/input_checks.gd").new()
		checks.run(game, ids, JSON.parse_string(FileAccess.get_file_as_string(BASELINE)))
		if not checks.errors.is_empty():
			return _fail("\n".join(checks.errors))
		print("PASS check-input 55/55")
		quit()
		return
	var snapshot := Snapshot.new(game)
	var data := {
		"schema": 1, "source_revision": args[1],
		"execution": {"scene": SCENE, "godot": Engine.get_version_info().string,
			"display": DisplayServer.get_name(), "fps": int(args[2]), "resolution": args[3],
			"viewport": Snapshot.xy(root.get_visible_rect().size), "time_scale": Engine.time_scale,
			"origin": "contact_reached"},
		"settings": snapshot.settings(), "cases": {},
	}
	for id in ids:
		var index: int = ids[id]
		game.shot_select.select(index)
		game.shot_select.item_selected.emit(index)
		var input := snapshot.begin(game.shot_select.get_item_text(index))
		game.pitch_button.pressed.emit()
		var deadline := Engine.get_process_frames() + 1800
		while not game.result.visible and Engine.get_process_frames() < deadline:
			await process_frame
			snapshot.sample()
		if not game.result.visible or snapshot.impact_frame < 0 or not snapshot.observed.has("ball_stop"):
			return _fail("%s プレー未完了" % id)
		data.cases[id] = snapshot.finish(input)
		while game.pitch_button.disabled and Engine.get_process_frames() < deadline:
			await process_frame
		if game.pitch_button.disabled or game.shot_select.disabled or game.result.visible:
			return _fail("%s 初期化未完了" % id)
	if args[0] == "capture":
		var file := FileAccess.open(CANDIDATE, FileAccess.WRITE)
		if file == null or not file.store_string(JSON.stringify(data, "\t", true, true) + "\n"):
			return _fail(CANDIDATE)
		file.close()
		print("PASS capture 55/55 ", CANDIDATE)
		quit()
		return
	var expected = JSON.parse_string(FileAccess.get_file_as_string(BASELINE))
	if not expected is Dictionary or not expected.has("source_revision"):
		return _fail("Invalid baseline")
	# 取得元は来歴として保存し、移行後のHEADとの一致は要求しない。
	expected.erase("source_revision")
	data.erase("source_revision")
	_compare("", expected, data)
	if differences:
		for message in differences:
			printerr(message)
		quit(1)
		return
	if args[0] == "check-diff":
		expected.cases.S001.result.outs += 1
		_compare("", expected, data)
		if differences.size() != 1 or not differences[0].begins_with("cases.S001.result.outs "):
			return _fail("意図した差分を検出できません")
		print("Injected difference: ", differences[0])
	print("PASS ", args[0], " 55/55")
	quit()


func _compare(path: String, expected, actual) -> void:
	if expected is Dictionary and actual is Dictionary:
		for key in expected:
			var child := str(key) if path.is_empty() else path + "." + str(key)
			if actual.has(key):
				_compare(child, expected[key], actual[key])
			else:
				_diff(child, expected[key], "<missing>")
		for key in actual:
			if not expected.has(key):
				_diff(path + "." + str(key), "<missing>", actual[key])
	elif expected is Array and actual is Array:
		if expected.size() != actual.size():
			_diff(path + ".size", expected.size(), actual.size())
		for i in mini(expected.size(), actual.size()):
			_compare("%s[%d]" % [path, i], expected[i], actual[i])
	elif (expected is float or expected is int) and (actual is float or actual is int):
		if absf(expected - actual) > 0.000001:
			_diff(path, expected, actual)
	elif typeof(expected) != typeof(actual) or expected != actual:
		_diff(path, expected, actual)


func _diff(path: String, expected, actual) -> void:
	differences.append("%s expected=%s actual=%s" % [path, expected, actual])
