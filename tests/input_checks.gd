extends RefCounted

const Game = preload("res://match.gd")
const PlayInput = preload("res://play_input.gd")

var errors: Array[String] = []


# 試合画面のノードや条件表を使わず、移行段階1で記録した入力から復元する。
func _from_baseline(row: Dictionary, settings: Dictionary) -> PlayInput:
	var play := PlayInput.new()
	play.shot = Vector3(row.direction_deg, row.initial_speed, row.launch_deg)
	play.start_base = int(row.start_base)
	play.starting_outs = int(row.starting_outs)
	play.batter_speed = row.batter_speed * row.test_multiplier
	play.lead_speed = row.lead_speed if play.start_base > 0 else 0.0
	play.first_cover_offset = Vector2(settings.first_cover_offset[0], settings.first_cover_offset[1])
	play.pitcher_cover_speed = settings.pitcher_cover_speed
	for id in settings.players:
		var player: Dictionary = settings.players[id]
		play.fielders[StringName(id)] = PlayInput.Fielder.new(Vector2(player.start[0], player.start[1]),
				player.move_speed, player.throw_speed, player.reach_height)
	var params := play.parameters
	params.run_seconds = settings.run_seconds
	params.advance_margin = settings.advance_margin
	params.read_seconds = settings.read_seconds
	params.clear_gap_seconds = settings.clear_gap_seconds
	params.quick_ball_seconds = settings.quick_ball_seconds
	params.deceleration = settings.deceleration
	# 旧設定からの換算は基準を読み取るテストだけで行う。
	var old: Dictionary = settings.players.Shortstop
	params.run_delay = settings.swing_remaining_s
	params.prepare = old.prepare_ms / 1000.0
	params.after_catch = (old.catch_ms[0] + old.catch_ms[1] + old.catch_ms[2]) / 1000.0
	params.transfer = old.catch_ms[1] / 1000.0
	params.windup = (old.windup_ms[0] + old.windup_ms[1] + old.windup_ms[2]) / 1000.0
	return play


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
	var standard := {}
	for id in ids:
		var play := _select(game, ids[id])
		_compare(id, _from_baseline(baseline.cases[id].input, baseline.settings), play)
		standard[id] = _predict(game, play)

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
