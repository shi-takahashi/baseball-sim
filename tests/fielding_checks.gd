extends SceneTree

const Defense = preload("res://defense_plan.gd")
const Plan = preload("res://fielding_plan.gd")
const Cases = preload("res://tests/play_cases.gd")
const Inputs = preload("res://tests/baseline_input.gd")
const Comparison = preload("res://tests/comparison.gd")

var comparison := Comparison.new()


func _snapshot(plan: Plan, plans: Dictionary) -> Dictionary:
	var flight := plan.flight
	var point := flight.point_at(flight.duration)
	var moves := {}
	for id in plans:
		var move = plans[id]
		moves[str(id)] = {
			"target": [move.fielder_target.x, move.fielder_target.y],
			"travel_s": move.move_duration,
		}
	return {
		"fielder": str(plan.catcher) if plan.catcher != &"" else null,
		"caught": flight.caught, "caught_in_air": flight.caught_in_air,
		"ball_end": [point.x, point.y], "ball_end_s": flight.duration,
		"landing_s": flight.landing_time, "natural_stop_s": flight.stop_time,
		"moves": moves, "pickup": plan.pickup, "air_delay": plan.air_delay,
	}


func _check_baseline(id: String, recorded: Dictionary, snapshot: Dictionary) -> void:
	var actual := snapshot.duplicate(true)
	# 停止より後の捕球は拾球。停止と同時の場合は旧記録から区別できない。
	if recorded.ball_end_s != recorded.natural_stop_s:
		comparison.compare(id + ".pickup", recorded.ball_end_s > recorded.natural_stop_s, actual.pickup)
	# 最小到達遅れは旧記録にないため反復比較で確認する。
	actual.erase("air_delay")
	actual.erase("pickup")
	var expected := {}
	for key in actual:
		expected[key] = recorded[key]
	comparison.compare(id, expected, actual)


func _initialize() -> void:
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline.json"))
	var ids := Cases.TEST_SHOTS.keys() + Cases.RUNNER_TESTS.keys()
	if ids.size() != 55 or baseline.cases.size() != 55:
		printerr("Expected 55 cases")
		quit(2)
		return
	var inputs := {}
	var snapshots := {}
	var retained := {}
	var counts := {"uncaught": 0, "pickup": 0, "air": 0, "after_landing": 0, "ground": 0}
	for id in ids:
		var row: Dictionary = baseline.cases[id]
		var play := Inputs.from_baseline(row.input, baseline.settings)
		inputs[id] = play
		var plan := Plan.new(play)
		retained[id] = plan
		var snapshot := _snapshot(plan, plan.moves)
		snapshots[id] = snapshot
		_check_baseline(id, row.calculated, _snapshot(plan, Defense.new(play, plan).moves))
		if not plan.flight.caught:
			counts.uncaught += 1
		elif plan.pickup:
			counts.pickup += 1
		elif plan.flight.caught_in_air:
			counts.air += 1
		elif plan.flight.landing_time > 0.0:
			counts.after_landing += 1
		else:
			counts.ground += 1

		# 同一入力の再計算で軌道と野手別の可変オブジェクトを共有しない。
		var repeat := Plan.new(play)
		comparison.compare(id + ".repeat", snapshot, _snapshot(repeat, repeat.moves))
		if repeat.flight == plan.flight:
			comparison.differences.append(id + " shared flight")
		var seen := []
		for player in plan.moves:
			var move := plan.moves[player]
			if move in seen or move == repeat.moves.get(player):
				comparison.differences.append(id + " shared move " + str(player))
			seen.append(move)

	ids.reverse()
	for id in ids:
		var reverse := Plan.new(inputs[id])
		comparison.compare(id + ".reverse", snapshots[id], _snapshot(reverse, reverse.moves))
		comparison.compare(id + ".retained", snapshots[id], _snapshot(retained[id], retained[id].moves))
	if comparison.differences:
		for message in comparison.differences:
			printerr(message)
		quit(1)
		return
	print(counts)
	print("PASS check-fielding 55/55 baseline, repeat, reverse, retained")
	quit()
