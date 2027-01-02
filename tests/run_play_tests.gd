extends SceneTree

const Cases = preload("res://tests/play_cases.gd")
const Snapshot = preload("res://tests/play_snapshot.gd")
const Game = preload("res://match.gd")
const BASELINE := "res://tests/baseline.json"
const CANDIDATE := "res://.godot/play_baseline_candidate.json"
const SCENE := "res://match.tscn"

var comparison := preload("res://tests/comparison.gd").new()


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
	if args.size() != 4 or args[0] not in ["capture", "check-legacy", "check-replay", "check-playback", "check-diff", "check-input"]:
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
	if args[0] == "check-playback":
		var checks := preload("res://tests/playback_checks.gd").new()
		await checks.run(game, ids, JSON.parse_string(FileAccess.get_file_as_string(BASELINE)), int(args[2]))
		if checks.errors:
			return _fail("\n".join(checks.errors))
		print("PASS check-playback 55/55 at ", args[2], " FPS")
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
	var timings := {}
	for id in ids:
		var index: int = ids[id]
		game.shot_select.select(index)
		game.shot_select.item_selected.emit(index)
		var input := snapshot.begin(game.shot_select.get_item_text(index))
		game.pitch_button.pressed.emit()
		var deadline := Engine.get_process_frames() + 1800
		while not game.result.visible and Engine.get_process_frames() < deadline:
			await process_frame
		if not game.result.visible or snapshot.impact_frame < 0 or not snapshot.observed.has("ball_stop"):
			return _fail("%s プレー未完了" % id)
		data.cases[id] = snapshot.finish(input)
		timings[id] = _expected_frames(game._play, int(args[2]))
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
	_compare(expected, data, timings, args[0] == "check-legacy")
	if comparison.differences:
		for message in comparison.differences:
			printerr(message)
		quit(1)
		return
	if args[0] == "check-diff":
		# 正常な比較と同じ経路で、計算・結果・表示の各異常を検出する。
		var row: Dictionary = data.cases.S001
		row.calculated.ball_end_s += 0.001
		row.result.outs += 1
		row.observed_frames.ball_stop += 1
		_compare(expected, data, timings, false)
		var paths := ["cases.S001.calculated.ball_end_s", "cases.S001.result.outs",
				"S001.frames.ball_stop"]
		for difference in comparison.differences:
			print("Injected difference: ", difference)
			paths.erase(difference.get_slice(" ", 0))
		if comparison.differences.size() != 3 or not paths.is_empty():
			return _fail("意図した差分を検出できません")
	print("PASS ", args[0], " 55/55")
	quit()


func _compare(expected: Dictionary, actual: Dictionary, timings: Dictionary, legacy: bool) -> void:
	if not legacy:
		expected = expected.duplicate(true)
		actual = actual.duplicate(true)
		for id in timings:
			comparison.compare(id + ".frames", timings[id], actual.cases[id].observed_frames)
			expected.cases[id].erase("observed_frames")
			actual.cases[id].erase("observed_frames")
	comparison.compare("", expected, actual)


# 標準素材での余韻は空中捕球320ms、送球と一塁受球400ms。
func _expected_frames(play: Game.PlayData, fps: int) -> Dictionary:
	var flight := play.field.flight
	var show_at := play.end_s
	var frames := {"throws": [], "covers": {}, "ball_stop": _frame(flight.duration, fps)}
	if flight.caught_in_air:
		show_at = maxf(show_at, flight.duration + 0.32)
	for plan in [play.defense.selected, play.defense.relay]:
		if plan != null and plan.cover_time <= play.end_s and plan.first_play != Game.FirstPlay.CARRY:
			frames.covers[str(plan.receiver)] = _frame(plan.cover_time, fps)
	for action in play.actions:
		frames.throws.append({"release": _frame(action.release, fps), "arrival": _frame(action.eta, fps)})
		show_at = maxf(show_at, action.release + 0.4)
		if action.base == 1:
			show_at = maxf(show_at, action.eta + 0.4)
	var running := play.defense.running
	if running.batter_first_s <= play.stop_times.Batter:
		frames.batter_first = _frame(running.batter_first_s, fps)
	if running.batter.destination == 2 and running.batter.arrival_s <= play.stop_times.Batter:
		frames.batter_second = _frame(running.batter.arrival_s, fps)
	if play.states.get("BaseRunner") in ["SAFE", "SCORED"]:
		frames.lead_settled = _frame(running.lead.arrival_s, fps)
	frames.result_shown = _frame(show_at, fps)
	return frames


func _frame(t: float, fps: int) -> int:
	return ceili(t * fps - 0.00000001)
