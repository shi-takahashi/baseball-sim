extends RefCounted

const Game = preload("res://match.gd")
const Data = preload("res://play_data.gd")

var errors: Array[String] = []
var seen: Array = []
var id: String
var step: float
var frames := 0
var previous := -1.0
var min_gap := INF
var closest := ""


# 計算済みのオブジェクトを再帰的に値へ展開し、共有参照の書き換えも検出する。
func _freeze(value: Variant) -> Variant:
	if value is RefCounted:
		var fields := {}
		for p in value.get_property_list():
			if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				fields[p.name] = _freeze(value.get(p.name))
		return fields
	if value is Dictionary:
		var copy := {}
		for k in value:
			copy[k] = _freeze(value[k])
		return copy
	if value is Array:
		return value.map(_freeze)
	return value


func _require(ok: bool, message: String) -> void:
	if not ok and errors.size() < 12:
		errors.append("%s frame=%d step=%s %s" % [id, frames, step, message])


func _event(e: Dictionary, game: Game) -> void:
	_require(previous < e.t and e.t <= game.playback_s, "event window " + str(e))
	seen.append(e.duplicate())


func _frame(game: Game) -> void:
	var data := game._play
	var t := game.playback_s
	_require(absf(t - minf(frames * step, data.end_s)) < 0.000001, "clock " + str(t))
	_require(seen.size() == data.timeline.events.size() or data.timeline.events[seen.size()].t > t, "late event")
	var running := data.defense.running
	var batter_t := minf(t, data.stop_times.Batter)
	_require(is_equal_approx(game._run_progress, running.batter.progress_at(batter_t)), "batter")
	if running.lead != null:
		var lead_t := minf(t, data.stop_times.BaseRunner)
		_require(is_equal_approx(game.lead.progress, running.lead.progress_at(lead_t)), "lead")
	var ball := game.ball
	var flight := data.field.flight
	var visible := t < flight.duration or not flight.caught
	if visible:
		_require(is_equal_approx(ball._elapsed, minf(t, flight.duration)), "flight time")
		if t < flight.landing_time:
			_require(absf(ball._height - flight.height_at(t) * ball.height_scale) < 0.00001, "air height")
		if flight.landing_time == 0 and t >= 0.3:
			var expected := game.field_transform * flight.point_at(t) + ball._glove_offset
			_require(expected.distance_to(ball.position) < 0.001, "ground")
		if id == "S007" and step == 1.0 / 60 and game.batter.run_frame_ms == 100:
			var short := game.fielders[0]
			var gap := (short.position + short.glove_offset()).distance_to(ball.position + Vector2.UP * ball._height)
			if gap < min_gap:
				min_gap = gap
				closest = "t=%s foot=%s glove=%s ball=%s" % [t, short.position,
						short.position + short.glove_offset(), ball.position + Vector2.UP * ball._height]
	for span in data.timeline.segments:
		if t < span.start or t >= span.end:
			continue
		var u: float = (t - span.start) / (span.end - span.start)
		var pos: Vector2 = game.field_transform * span.origin.lerp(span.target, u)
		match span.kind:
			"chase", "cover":
				var node := game.get_node(NodePath(span.actor))
				if node is Game.FirstBaseman:
					pos += (node.FOOT - node.STANCE_FEET) * node.scale * (1.0 - u)
				_require(node.position.distance_to(pos) < 0.001, str(span.actor) + " " + span.kind)
			"throw":
				visible = true
				var point := ball._release.lerp(ball._glove, u) + Vector2.UP * 4 * ball.throw_arc_px * u * (1 - u)
				_require(point.distance_to(ball.position + Vector2.UP * ball._height) < 0.001, "throw")
	_require(ball.visible == visible, "ball visibility")
	if t >= data.stop_times.Batter and data.states.Batter == "OUT" and not flight.caught_in_air:
		_require(not game.batter.visible, "batter out visibility")
	if data.states.get("BaseRunner") == "OUT" and t >= data.stop_times.BaseRunner:
		_require(not game.lead.visible, "lead out visibility")
	if step <= 0.04:
		for i in range(seen.size() - 1, -1, -1):
			var e: Dictionary = seen[i]
			if e.t <= previous:
				break
			match e.kind:
				"catch", "pickup":
					_require(game._catcher.frame == (6 if flight.caught_in_air else 5), "catch pose")
				"release":
					_require(game._active.sender.animation == &"throw" and game._active.sender.frame == 3, "release pose")
				"receive":
					_require(game.get_node(NodePath(e.actor)).frame == (2 if e.base == 1 else 6), "receive pose")
				"touch":
					var runner := game.get_node(NodePath(e.actor)) as Game.SpriteBatter
					if runner != null and t >= data.stop_times[e.actor]:
						_require(runner.position.distance_to(game.field_transform * game.BASES[e.base]) < 0.001, "touch")
	previous = t
	frames += 1


func _check_result(game: Game, data: Data, row: Dictionary) -> void:
	_require(game._play == data and game.playback_s == data.end_s and game.result.visible, "end")
	_require(game.result.text == row.display and game._outs == row.outs and data.runs == row.runs, "result")
	var occupied := {}
	for base in data.occupied:
		occupied[str(base)] = data.occupied[base]
	_require(occupied == row.occupied, "occupied")
	for player in [game.batter, game.lead]:
		var expected: Variant = row.batter if player == game.batter else row.lead
		if expected != null:
			_require(player.RunState.keys()[player.run_state] == expected.state and player.destination == expected.destination, "runner")
	var holders := []
	for player in game.fielders + [game.first_baseman, game.pitcher_cover, game.plate_cover]:
		if player.has_ball:
			holders.append(str(player.name))
	_require(holders == row.holders, "holder")


func _change_timing(game: Game, delta_ms: int) -> void:
	game.batter.run_frame_ms += delta_ms
	for fielder in game.fielders:
		fielder.windup_ms.x += delta_ms
		var sprites := fielder.sprite_frames
		sprites.set_frame(&"throw", 0, sprites.get_frame_texture(&"throw", 0), fielder.windup_ms.x)


func run(game: Game, ids: Dictionary, baseline: Dictionary, fps: int) -> void:
	# 起動直後のエンジンの時間補正が収束してから固定刻みを検証する。
	for i in 30:
		await game.get_tree().process_frame
	game.event_played.connect(_event.bind(game))
	game.frame_sampled.connect(_frame.bind(game))
	for key in ids:
		id = key
		var index: int = ids[id]
		game.shot_select.select(index)
		game._place_runner(index)
		var data := Data.new(game.build_play_input(game.shot_select.get_item_text(index)))
		var before: Variant = _freeze(data)
		var original_size := game.size
		var attempt := 0
		var final_poses := {}
		for speed in [1.0, 2.0, 4.0, 0.0, 1.0]:
			attempt += 1
			if attempt == 5:
				game.size = original_size * 0.8
				_change_timing(game, 50)
			frames = 0
			previous = -1.0
			seen.clear()
			step = speed / fps
			var skip: bool = speed == 0
			game.replay(data, speed, skip)
			if skip:
				_require(game.result.visible and frames == 0, "skip")
			var deadline := Engine.get_process_frames() + fps * 20
			while not game.result.visible and Engine.get_process_frames() < deadline:
				await game.get_tree().process_frame
			_require(game.result.visible, "timeout")
			if errors:
				return
			_check_result(game, data, baseline.cases[id].result)
			if attempt <= 4:
				for player in game.fielders + [game.batter, game.lead, game.first_baseman,
						game.pitcher_cover, game.plate_cover]:
					var state := [player.visible, player.position, player.animation, player.frame, player.flip_h] if player.visible else [false]
					if attempt == 1:
						final_poses[player.name] = state
					else:
						_require(state == final_poses[player.name], "final pose %s %s vs %s" % [player.name, state, final_poses[player.name]])
			_require(seen == ([] if skip else data.timeline.events), "event order")
			_require(_freeze(data) == before, "mutation")
			game.reset_playback()
			if attempt == 5:
				game.size = original_size
				_change_timing(game, -50)
			_require(game._play == null and game._event_index == 0 and game.playback_s == 0 and not game.ball.visible and not game.result.visible and not game.pitch_button.disabled, "reset")
			if errors:
				return
		frames = 0
		previous = -1.0
		seen.clear()
		step = 30.0
		game.replay(data)
		game.advance_playback(step)
		game.advance_playback(step)
		_require(seen == data.timeline.events and _freeze(data) == before, "overshoot")
		_check_result(game, data, baseline.cases[id].result)
		game.reset_playback()
	if fps == 60:
		print("S007 minimum visible glove gap px ", min_gap, " ", closest)
