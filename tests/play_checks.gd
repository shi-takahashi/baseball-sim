extends SceneTree

const PlayLabel = preload("res://play_label.gd")

const Data = preload("res://play_data.gd")
const Inputs = preload("res://tests/baseline_input.gd")
const Cases = preload("res://tests/play_cases.gd")
const Compare = preload("res://tests/comparison.gd")
const Running = preload("res://running_plan.gd")
const PlayInput = preload("res://play_input.gd")

var checks := Compare.new()


func _runner(data: Data, id: String, runner: Running.Runner) -> Variant:
	if runner == null:
		return null
	var air := id == Data.BATTER and data.field.flight.caught_in_air
	return {"state": data.states[id], "destination": runner.destination,
			"arrival_estimate_s": -1.0 if air else runner.arrival_s}


func _result(data: Data) -> Dictionary:
	var occupied := {}
	for base in data.occupied:
		occupied[str(base)] = data.occupied[base]
	return {
		"outs": data.outs, "runs": data.runs, "display": PlayLabel.format_result(data), "occupied": occupied,
		"holders": [str(data.holder)] if data.holder != &"" else [],
		"batter": _runner(data, Data.BATTER, data.defense.running.batter),
		"lead": _runner(data, Data.LEAD, data.defense.running.lead),
	}


func _snapshot(data: Data) -> Dictionary:
	return {"result": _result(data), "out_times": data.out_times, "stop_times": data.stop_times,
			"end": data.end_s, "segments": data.timeline.segments, "events": data.timeline.events}


func _times(data: Data, kind: String, actor := "") -> Array:
	var times := []
	for e in data.timeline.events:
		if e.kind == kind and (actor.is_empty() or actor == e.actor):
			times.append(e.t)
	return times


func _baseline(id: String, data: Data, row: Dictionary) -> void:
	var calc: Dictionary = row.calculated
	checks.compare(id + ".result", row.result, _result(data))
	checks.compare(id + ".starting", row.input.starting_outs, data.starting_outs)
	var end: float = calc.ball_end_s
	if calc.caught:
		var kind := "pickup" if calc.ball_end_s > calc.natural_stop_s else "catch"
		checks.compare(id + ".catch", [end], _times(data, kind, calc.fielder))
	for span in data.timeline.segments:
		if span.kind == "chase":
			var move: Dictionary = calc.moves[span.actor]
			checks.compare(id + ".chase", minf(move.travel_s, end), span.end)
			checks.compare(id + ".target", move.target, [span.target.x, span.target.y])
		elif span.kind == "batted":
			checks.compare(id + ".ball_end", calc.ball_end, [span.target.x, span.target.y])
			checks.compare(id + ".moving_end", minf(end, calc.natural_stop_s), span.end)
		elif span.kind == "return":
			checks.compare(id + ".return_time", calc.ball_end_s, span.start)
			checks.compare(id + ".returned", row.result.lead.arrival_estimate_s, span.end)
			checks.compare(id + ".return_position", PlayInput.BASES[int(row.input.start_base)], span.target)
	var releases := []
	var receives := []
	var outs := {}
	if calc.caught_in_air:
		outs[Data.BATTER] = end
	for cover in calc.covers:
		checks.compare(id + ".cover", [cover.eta_s], _times(data, "covered", cover.receiver))
	for action in calc.throws:
		releases.append(action.eta_s - action.travel_s)
		receives.append(action.eta_s)
		end = maxf(end, action.eta_s)
		var runner = row.result.batter if action.base == 1 else row.result.lead
		if action.force and runner.state == "OUT":
			outs[Data.BATTER if action.base == 1 else Data.LEAD] = action.eta_s
	checks.compare(id + ".release", releases, _times(data, "release"))
	checks.compare(id + ".receive", receives, _times(data, "receive"))
	checks.compare(id + ".outs", outs, data.out_times)
	for actor in [Data.BATTER, Data.LEAD]:
		var runner = row.result.batter if actor == Data.BATTER else row.result.lead
		if runner == null:
			continue
		if runner.state == "OUT":
			checks.compare(id + ".out", [outs[actor]], _times(data, "out", actor))
			continue
		var arrival: float = runner.arrival_estimate_s
		end = maxf(end, arrival)
		var kind := "score" if runner.state == "SCORED" else "safe"
		checks.compare(id + ".arrival", [arrival], _times(data, kind, actor))
		if actor == Data.LEAD and runner.destination == row.input.start_base:
			checks.compare(id + ".return", [calc.ball_end_s], _times(data, "return", actor))
	checks.compare(id + ".end", end, data.end_s)


func _integrity(id: String, data: Data) -> void:
	var last := -1.0
	var order := -1
	var stop := {}
	var possession := -1.0
	var events := data.timeline.events
	for e in events:
		if e.t < last or e.t > data.end_s or (e.t == last and e.order <= order):
			checks.differences.append(id + " event order " + str(e))
		last = e.t
		order = e.order
		if e.kind in ["catch", "receive"] or (e.kind == "touch" and e.actor == "FirstFielder"):
			possession = e.t
		if e.kind == "out":
			checks.compare(id + ".possession_before_out", e.t, possession)
			stop[e.actor] = e.t
	checks.compare(id + ".first", "impact", events.front().kind)
	checks.compare(id + ".last", "end", events.back().kind)
	checks.compare(id + ".end_time", data.end_s, last)
	checks.compare(id + ".interruptions", data.out_times, stop)
	checks.compare(id + ".outs_count", data.starting_outs + stop.size(), data.outs)
	if data.outs == 3:
		checks.compare(id + ".third", data.end_s, _times(data, "out").back())
	var previous := {}
	for span in data.timeline.segments:
		var actor: String = span.actor
		if span.start < 0 or span.end <= span.start or span.end > data.end_s:
			checks.differences.append(id + " invalid segment " + str(span))
		if previous.has(actor):
			var prev: Dictionary = previous[actor]
			if prev.end > span.start or (prev.end == span.start and not prev.target.is_equal_approx(span.origin)):
				checks.differences.append(id + " discontinuity " + str(span))
		previous[actor] = span
		if stop.has(actor) and span.end > stop[actor] and span.kind != "stopped":
			checks.differences.append(id + " moving after out")
		if actor in data.states:
			var runner := data.defense.running.batter if actor == Data.BATTER else data.defense.running.lead
			var at: float = minf(span.end, data.stop_times[actor])
			if not runner.position_at(at).is_equal_approx(span.target):
				checks.differences.append(id + " runner position " + str(span))
		if span.kind == "throw":
			if span.start not in _times(data, "release") or span.end not in _times(data, "receive"):
				checks.differences.append(id + " invalid throw interval")
	for actor in data.states:
		checks.compare(id + ".runner_end", data.end_s, previous[actor].end)


func _boundaries(inputs: Dictionary) -> void:
	var play: PlayInput = inputs.S013
	var shot := play.shot
	play.shot.x = -40.0
	var carry := Data.new(play)
	play.shot = shot
	_integrity("carry", carry)
	checks.compare("carry.out", "OUT", carry.states.Batter)
	checks.compare("carry.touch", [1.59848619370233], _times(carry, "touch", "FirstFielder"))
	checks.compare("carry.release", [], _times(carry, "release"))
	var action := Data.new(inputs.S001).actions[0]
	action.cover_time = action.eta
	checks.compare("tie", false, Data.force_out(action, action.eta))
	checks.compare("1ms late", false, Data.force_out(action, action.eta - 0.001))
	checks.compare("1ms early, cover tie", true, Data.force_out(action, action.eta + 0.001))
	action.cover_time += 0.001
	checks.compare("late cover", false, Data.force_out(action, action.eta + 0.002))
	var tag := Data.new(inputs.R002).actions[0]
	checks.compare("tag", false, Data.force_out(tag, tag.eta + 1.0))

	# 旧画面 a6168e2 で開始アウト数だけを変えて確認した結果。
	for case in [["R017", 1, "併殺・チェンジ", "OUT", "OUT", 2],
			["R017", 2, "二塁アウト・チェンジ", "WAITING", "OUT", 1],
			["R008", 2, "アウト・チェンジ", "OUT", "LEADING", 0],
			["R016", 2, "アウト・チェンジ", "OUT", "SAFE", 1],
			["R005", 2, "単打・1点", "SAFE", "SCORED", 1]]:
		play = inputs[case[0]]
		var saved := play.starting_outs
		play.starting_outs = case[1]
		var data := Data.new(play)
		play.starting_outs = saved
		var key := str(case[0], ".", case[1])
		_integrity(key, data)
		checks.compare(key + ".display", case[2], PlayLabel.format_result(data))
		checks.compare(key + ".batter", case[3], data.states.Batter)
		checks.compare(key + ".lead", case[4], data.states.BaseRunner)
		checks.compare(key + ".throws", case[5], _times(data, "release").size())
		checks.compare(key + ".outs", 2 if case[4] == "SCORED" else 3, data.outs)
		checks.compare(key + ".score", 1 if case[4] == "SCORED" else 0, data.runs)


func _initialize() -> void:
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline.json"))
	var ids := Cases.TEST_SHOTS.keys() + Cases.RUNNER_TESTS.keys()
	if ids.size() != 55 or baseline.cases.size() != 55:
		printerr("Expected 55 cases")
		quit(2)
		return
	var inputs := {}
	var retained := {}
	var snapshots := {}
	for id in ids:
		var row: Dictionary = baseline.cases[id]
		var play := Inputs.from_baseline(row.input, baseline.settings)
		inputs[id] = play
		var data := Data.new(play)
		retained[id] = data
		_baseline(id, data, row)
		_integrity(id, data)
		snapshots[id] = _snapshot(data).duplicate(true)
		checks.compare(id + ".repeat", snapshots[id], _snapshot(Data.new(play)))
		if id in ["S001", "R005", "R006", "R017"]:
			print(id, " ", PlayLabel.format_result(data), " end=", data.end_s, " outs=", data.out_times,
					" throw=", _times(data, "release"), " receive=", _times(data, "receive"))
	_boundaries(inputs)
	ids.reverse()
	for id in ids:
		checks.compare(id + ".reverse", snapshots[id], _snapshot(Data.new(inputs[id])))
		checks.compare(id + ".retained", snapshots[id], _snapshot(retained[id]))
	if checks.differences:
		for message in checks.differences:
			printerr(message)
		quit(1)
		return
	print("PASS check-play 55/55 results, timeline, boundaries, repeat, reverse, retained")
	quit()
