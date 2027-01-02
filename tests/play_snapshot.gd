extends RefCounted

const MatchScene = preload("res://match.gd")
const Flight = preload("res://batted_ball.gd")
const Batter = preload("res://batter.gd")

var scene: MatchScene
var impact_frame := -1
var observed: Dictionary
var throws: Array
var moves: Dictionary
var covers: Array


func _init(game: MatchScene) -> void:
	scene = game
	scene.ball.contact_reached.connect(_impact)
	scene.ball.batted_ball_stopped.connect(_stop)
	scene.ball.throw_arrived.connect(_arrive)
	scene.frame_sampled.connect(sample)
	scene.result.visibility_changed.connect(_result)
	scene.lead.settled.connect(_settled)
	for player in scene.fielders:
		player.throw_released.connect(_release)


static func xy(point: Vector2) -> Array:
	return [point.x, point.y]


func settings() -> Dictionary:
	var players := {}
	for player in scene.fielders + [scene.plate_cover]:
		# 一塁の打球処理用ノードにはプレー開始時に一塁手の初期位置が転記される。
		var start: Vector2 = scene.first_baseman.starting_position if player == scene.first_fielder else player.starting_position
		players[str(player.name)] = {
			"start": xy(start), "move_speed": player.move_speed, "throw_speed": player.return_speed,
			"reach_height": player.reach_height, "prepare_ms": player.prepare_ms,
			"catch_ms": [player.catch_frame_ms.x, player.catch_frame_ms.y, player.catch_frame_ms.z],
			"windup_ms": [player.windup_ms.x, player.windup_ms.y, player.windup_ms.z],
		}
	return {
		"players": players, "first_cover_offset": xy(scene.first_baseman.cover_offset),
		"pitcher_cover_speed": scene.pitcher_cover_speed, "mound_distance": scene.MOUND_DISTANCE,
		"batter_feet": xy(scene.batter_feet), "foul_offset_px": scene.foul_offset_px,
		"base_offset": scene.BASE_OFFSET, "run_seconds": scene.run_seconds,
		"advance_margin": scene.advance_margin, "swing_remaining_s": scene.batter.swing_remaining_seconds(),
		"pitch_ms": scene.ball.travel_ms, "lead_fraction": scene.lead.LEAD,
		"read_seconds": scene.lead.read_seconds, "quick_ball_seconds": scene.lead.quick_ball_seconds,
		"clear_gap_seconds": scene.lead.clear_gap_seconds, "deceleration": scene.ball.deceleration,
		"gravity": Flight.GRAVITY, "contact_height": Flight.CONTACT_HEIGHT,
		"landing_retention": Flight.LANDING_RETENTION, "search_step_s": Flight.STEP,
	}


func begin(label: String) -> Dictionary:
	impact_frame = -1
	observed = {"throws": [], "covers": {}}
	throws = []
	moves = {}
	covers = []
	var runner_case := scene.RUNNER_TESTS.has(label)
	var shot: Vector3 = scene.RUNNER_TESTS[label][1] if runner_case else scene.TEST_SHOTS[label]
	var factor := float(scene.TEST_SPEEDS.get(label, 1.0))
	return {
		"direction_deg": shot.x, "initial_speed": shot.y, "launch_deg": shot.z,
		"start_base": scene.lead.start_base, "starting_outs": scene.starting_outs,
		"batter_speed": scene.batter.speed_factor, "test_multiplier": factor,
		"lead_speed": scene.lead.speed_factor if scene.lead.visible else null,
	}


func _frame() -> int:
	return Engine.get_process_frames() - impact_frame


func _impact() -> void:
	impact_frame = Engine.get_process_frames()
	for player in scene.fielders:
		if player.plan != null:
			moves[str(player.name)] = {
				"target": xy(player.plan.fielder_target), "travel_s": player.plan.move_duration,
			}
	for plan in [scene._throw, scene._next_throw]:
		if plan == null or plan.data.first_play == MatchScene.FirstPlay.CARRY:
			continue
		var receiver: String = str(plan.cover.name if plan.cover != null else scene._receiver.name)
		covers.append({"base": plan.data.base, "receiver": receiver,
				"target": xy(plan.data.target), "eta_s": plan.data.cover_time})
		plan.cover_ready.connect(_covered.bind(receiver), CONNECT_ONE_SHOT)


func _covered(receiver: String) -> void:
	observed.covers[receiver] = _frame()


func _stop() -> void:
	observed.ball_stop = _frame()


func _release() -> void:
	# 転送候補が存在しても、実際にリリースされた送球だけを記録する。
	var plan := scene._active
	throws.append({
		"sender": str(plan.sender.name), "base": plan.data.base,
		"receiver": str(plan.cover.name if plan.cover != null else scene._receiver.name),
		"origin": xy(plan.data.origin), "target": xy(plan.data.target), "force": plan.data.force,
		"travel_s": plan.data.travel, "eta_s": plan.data.eta,
	})
	observed.throws.append({"release": _frame()})


func _arrive() -> void:
	observed.throws.back()["arrival"] = _frame()


func _settled() -> void:
	observed.lead_settled = _frame()


func _result() -> void:
	if scene.result.visible:
		observed.result_shown = _frame()


func sample() -> void:
	if impact_frame < 0:
		return
	if scene._throw != null and scene._throw.data.first_play == MatchScene.FirstPlay.CARRY:
		if scene._throw.covered and not observed.has("carry"):
			observed.carry = _frame()
	if scene._run_progress >= 1.0 and not observed.has("batter_first"):
		observed.batter_first = _frame()
	if scene._run_progress >= 2.0 and not observed.has("batter_second"):
		observed.batter_second = _frame()


func _runner(player: Batter) -> Dictionary:
	return {"state": Batter.RunState.keys()[player.run_state],
			"destination": player.destination, "arrival_estimate_s": player.arrival_seconds}


func finish(input: Dictionary) -> Dictionary:
	var flight := scene.ball.flight
	var occupants := {}
	var runs := 0
	for player in [scene.batter, scene.lead]:
		if player.run_state == Batter.RunState.SCORED:
			runs += 1
		elif player.run_state == Batter.RunState.SAFE:
			occupants[str(player.destination)] = str(player.name)
	var holders := []
	for player in scene.fielders + [scene.first_baseman, scene.pitcher_cover, scene.plate_cover]:
		if player.has_ball:
			holders.append(str(player.name))
	var carry := scene._throw != null and scene._throw.data.first_play == MatchScene.FirstPlay.CARRY
	return {
		"input": input,
		"calculated": {
			"fielder": str(scene._catcher.name) if scene._catcher != null else null,
			"caught": flight.caught, "caught_in_air": flight.caught_in_air,
			"ball_end_s": flight.duration, "ball_end": xy(flight.point_at(flight.duration)),
			"landing_s": flight.landing_time, "natural_stop_s": flight.stop_time,
			"moves": moves, "covers": covers, "throws": throws,
			"carry_eta_s": scene._throw.data.eta if carry else null,
		},
		"result": {
			"batter": _runner(scene.batter),
			"lead": _runner(scene.lead) if input.start_base != 0 else null,
			"outs": scene._outs, "runs": runs, "occupied": occupants, "holders": holders,
			"display": scene.result.text,
		},
		"observed_frames": observed,
	}
