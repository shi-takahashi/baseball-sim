extends SceneTree

const Cases = preload("res://tests/play_cases.gd")
const Inputs = preload("res://tests/baseline_input.gd")
const PlayInput = preload("res://play_input.gd")
const Fielding = preload("res://fielding_plan.gd")
const Running = preload("res://running_plan.gd")
const Comparison = preload("res://tests/comparison.gd")

var checks := Comparison.new()


func _runner(runner: Running.Runner) -> Dictionary:
	return {
		"start": runner.start_base, "destination": runner.destination,
		"start_s": runner.start_s, "leg_s": runner.leg_s, "commit_s": runner.commit_s,
		"wait_s": runner.wait_s, "moving_s": runner.moving_seconds(),
		"arrival_s": runner.arrival_s, "turn": runner.return_progress,
		"return_s": runner.return_s, "stop_s": runner.stop_s,
	}


func _snapshot(plan: Running) -> Dictionary:
	return {"batter": _runner(plan.batter), "lead": _runner(plan.lead) if plan.lead else null,
			"batter_first": plan.batter_first_s, "lead_next": plan.lead_next_s}


func _compare_result(id: String, plan: Running, result: Dictionary, field: Fielding) -> void:
	var batter := plan.batter
	var lead := plan.lead
	checks.compare(id + ".batter.destination", result.batter.destination, batter.destination)
	# 結果表示時には空中捕球で打者の到達予測が失効している。
	var arrival := -1.0 if is_finite(batter.stop_s) else batter.arrival_s
	checks.compare(id + ".batter.arrival", result.batter.arrival_estimate_s, arrival)
	checks.compare(id + ".lead.present", result.lead != null, lead != null)
	if lead == null or result.lead == null:
		return
	checks.compare(id + ".lead.destination", result.lead.destination, lead.destination)
	checks.compare(id + ".lead.arrival", result.lead.arrival_estimate_s, lead.arrival_s)
	if result.lead.destination == lead.start_base:
		var caught := field.flight.duration
		var fraction: float = (result.lead.arrival_estimate_s - caught) / lead.leg_s
		checks.compare(id + ".turn_s", caught, lead.return_s)
		checks.compare(id + ".lead_at_catch", fraction, lead.progress_at(caught))
		checks.compare(id + ".returned", 0.0, lead.progress_at(lead.arrival_s))
		if not lead.position_at(lead.arrival_s).is_equal_approx(PlayInput.BASES[lead.start_base]):
			checks.differences.append(id + " return position")
	else:
		checks.compare(id + ".lead.motion", lead.arrival_s, lead.moving_seconds() + lead.wait_s)
		if lead.destination <= batter.destination:
			checks.differences.append(id + " overlapping destinations")
		# 各区間で進捗は一次式なので、折れ点で順序を検査する。
		for t in [0.0, batter.start_s, batter.arrival_s, lead.leg_s * PlayInput.LEAD,
				lead.commit_s, lead.arrival_s]:
			if batter.progress_at(t) >= lead.start_base + lead.progress_at(t):
				checks.differences.append(id + " overtaking at " + str(t))


# 実際の打球入力を使い、予測秒と開始アウト数だけを変えて境界を調べる。
func _boundaries(inputs: Dictionary, forecasts: Dictionary) -> void:
	var play: PlayInput = inputs.R003
	var field := Fielding.new(play)
	var times: Dictionary = forecasts.R003.duplicate()
	var normal := Running.new(play, field, times)
	times.second = normal.lead_next_s
	checks.compare("second.tie", 3, Running.new(play, field, times).lead.destination)
	times.second -= 0.001
	checks.compare("second.early", 2, Running.new(play, field, times).lead.destination)

	play = inputs.S032
	field = Fielding.new(play)
	times = forecasts.S032.duplicate()
	normal = Running.new(play, field, times)
	times.first = normal.batter_first_s
	times.second = normal.batter_first_s + normal.batter.leg_s + play.parameters.advance_margin
	checks.compare("first.tie.margin", 2, Running.new(play, field, times).batter.destination)
	times.first -= 0.001
	checks.compare("first.early", 1, Running.new(play, field, times).batter.destination)

	play = inputs.R008
	field = Fielding.new(play)
	var saved := play.starting_outs
	play.starting_outs = 2
	var two_outs := Running.new(play, field, {})
	play.starting_outs = saved
	checks.compare("two_outs.stop", field.flight.duration, two_outs.lead.stop_s)
	checks.compare("two_outs.return", false, is_finite(two_outs.lead.return_s))


func _initialize() -> void:
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline.json"))
	var forecasts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/throw_forecasts.json"))
	var ids := Cases.TEST_SHOTS.keys() + Cases.RUNNER_TESTS.keys()
	if ids.size() != 55 or baseline.cases.size() != 55 or forecasts.cases.size() != 55:
		printerr("Expected 55 cases")
		quit(2)
		return
	var inputs := {}
	var retained := {}
	var snapshots := {}
	var leads := 0
	var returns := 0
	var scores := 0
	for id in ids:
		var row: Dictionary = baseline.cases[id]
		var play := Inputs.from_baseline(row.input, baseline.settings)
		inputs[id] = play
		var field := Fielding.new(play)
		var plan := Running.new(play, field, forecasts.cases[id])
		retained[id] = plan
		snapshots[id] = _snapshot(plan)
		_compare_result(id, plan, row.result, field)
		if plan.lead != null:
			leads += 1
			if is_finite(plan.lead.return_s):
				returns += 1
			if plan.lead.destination == 4:
				scores += 1
		var repeat := Running.new(play, field, forecasts.cases[id])
		checks.compare(id + ".repeat", snapshots[id], _snapshot(repeat))
		if repeat.batter == plan.batter or (plan.lead != null and plan.lead == repeat.lead):
			checks.differences.append(id + " shared runner")
	_boundaries(inputs, forecasts.cases)
	ids.reverse()
	for id in ids:
		var play: PlayInput = inputs[id]
		var plan := Running.new(play, Fielding.new(play), forecasts.cases[id])
		checks.compare(id + ".reverse", snapshots[id], _snapshot(plan))
		checks.compare(id + ".retained", snapshots[id], _snapshot(retained[id]))
	if checks.differences:
		for message in checks.differences:
			printerr(message)
		quit(1)
		return
	print("lead=", leads, " returns=", returns, " home=", scores)
	print("PASS check-running 55/55 baseline, repeat, reverse, retained")
	quit()
