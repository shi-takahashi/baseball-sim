extends RefCounted

const BaselineInput = preload("res://tests/baseline_input.gd")
const Game = preload("res://match.gd")
const PlayInput = preload("res://play_input.gd")

var errors: Array[String] = []


func _compare(path: String, expected, actual) -> void:
	if expected is RefCounted:
		for prop in expected.get_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				_compare(path + "." + str(prop.name), expected.get(prop.name), actual.get(prop.name))
	elif expected is Dictionary:
		if expected.size() != actual.size():
			errors.append(path + " size")
		for key in expected:
			if actual.has(key):
				_compare(path + "." + str(key), expected[key], actual[key])
			else:
				errors.append(path + " missing " + str(key))
	elif expected != actual:
		errors.append("%s expected=%s actual=%s" % [path, expected, actual])


func _predict(game: Game, play: PlayInput) -> Dictionary:
	game._prepare_play(play)
	return {
		"catch": game.ball.flight.duration,
		"batter": game.batter.arrival_seconds,
		"lead": game.lead.arrival_seconds,
		"throw": game._throw.eta if game._throw != null else null,
		"relay": game._next_throw.eta if game._next_throw != null else null,
	}


func _select(game: Game, index: int) -> PlayInput:
	game.shot_select.select(index)
	game.shot_select.item_selected.emit(index)
	return game.build_play_input(game.shot_select.get_item_text(index))


func run(game: Game, ids: Dictionary, baseline: Dictionary) -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/throw_forecasts.json"))
	var comparison := preload("res://tests/comparison.gd").new()
	var standard := {}
	for id in ids:
		var play := _select(game, ids[id])
		_compare(id, BaselineInput.from_baseline(baseline.cases[id].input, baseline.settings), play)
		standard[id] = _predict(game, play)
		# 移行段階5まで単体テストに渡す直送予測を、標準設定の現行候補と照合する。
		var row := {}
		if game._catcher != null and not game.ball.flight.caught_in_air:
			row.first = game._candidate(play, 1).eta
			row.second = game._candidate(play, 2).eta
			if play.start_base > 0 and game._catcher in game.outfielders:
				row.extra = game._candidate(play, play.start_base + 2).eta
		comparison.compare(id + ".forecasts", fixture.cases[id], row)
	errors.append_array(comparison.differences)

	for pair in [["run_delay", "batter"], ["prepare", "catch"], ["after_catch", "throw"],
			["windup", "throw"], ["transfer", "relay"]]:
		var id := "R017" if pair[0] == "transfer" else "S001"
		var play := _select(game, ids[id])
		var params := play.parameters
		params.set(pair[0], params.get(pair[0]) + 0.1)
		var before: float = standard[id][pair[1]]
		var after: float = _predict(game, play)[pair[1]]
		print(id, " ", pair[0], " ", before, " -> ", after)
		if after <= before or (pair[0] != "prepare" and absf(after - before - 0.1) > 0.000001):
			errors.append(id + " " + pair[0])

	# このテスト専用のシーンだけで表示時間を変更し、再生前の予測を比較する。
	var frames := game.batter.sprite_frames
	var frame := game.batter.IMPACT_FRAME
	frames.set_frame(&"default", frame, frames.get_frame_texture(&"default", frame), 300.0)
	for player in game.fielders:
		player.prepare_ms += 100
		player.catch_frame_ms += Vector3i(100, 100, 100)
		player.windup_ms += Vector3i(100, 100, 100)
		var sprites := player.sprite_frames
		for i in 3:
			sprites.set_frame(&"default", i + 5, sprites.get_frame_texture(&"default", i + 5),
					player.catch_frame_ms[i])
			sprites.set_frame(&"throw", i, sprites.get_frame_texture(&"throw", i), player.windup_ms[i])
	for id in ids:
		var play := _select(game, ids[id])
		_compare(id + ".animation", standard[id], _predict(game, play))
	print("Input and display timing comparisons: ", ids.size())
