extends RefCounted

const PlayInput = preload("res://play_input.gd")
const Field = preload("res://fielding_plan.gd")
const Defense = preload("res://defense_plan.gd")
const Running = preload("res://running_plan.gd")

var events: Array[Dictionary] = []
var segments: Array[Dictionary] = []


func _event(t: float, kind: String, actor: String, base := 0) -> void:
	events.append({"t": t, "kind": kind, "actor": actor, "base": base, "order": events.size()})


func _span(actor: String, kind: String, start: float, finish: float, a: Vector2, b: Vector2) -> void:
	if finish > start:
		segments.append({"actor": actor, "kind": kind, "start": start, "end": finish,
				"origin": a, "target": b})


func build(play: PlayInput, field: Field, defense: Defense, actions: Array[Defense.Throw],
		outs: Dictionary, stops: Dictionary, states: Dictionary, end_s: float) -> void:
	var flight := field.flight
	var t := flight.duration
	var point := flight.point_at(t)
	_event(0.0, "impact", "Batter")
	# 区間内の打球位置・高さは flight の軌道を参照する。
	_span("Ball", "batted", 0.0, minf(t, flight.stop_time), Vector2.ZERO, point)
	if flight.landing_time > 0 and not flight.caught_in_air:
		_event(flight.landing_time, "land", "Ball")
	if t >= flight.stop_time:
		_event(flight.stop_time, "ball_stop", "Ball")
		_span("Ball", "wait", flight.stop_time, t, point, point)
	for id in defense.moves:
		var move := defense.moves[id]
		var target := move.fielder_target
		var until := minf(t, move.move_duration)
		_span(id, "chase", 0.0, until, play.fielders[id].start, target)
		if move.caught and not move.caught_in_air:
			var prepare := maxf(until, t - play.parameters.prepare)
			_span(id, "wait", until, prepare, target, target)
			_span(id, "prepare_catch", prepare, t, target, target)
		else:
			_span(id, "wait", until, t, target, target)
	for option in [defense.selected, defense.relay]:
		if option == null or option.first_play == Defense.FirstPlay.CARRY:
			continue
		var origin: Vector2
		if option.base != 1:
			origin = play.fielders[option.receiver].start
		elif option.first_play == Defense.FirstPlay.PITCHER_COVER:
			origin = Vector2.UP * PlayInput.MOUND_DISTANCE
		else:
			origin = play.fielders[&"FirstFielder"].start
		var finish := minf(option.cover_time, end_s)
		var foot: Vector2 = option.target
		if option.cover_time > end_s:
			foot = origin.lerp(foot, end_s / option.cover_time)
		_span(option.receiver, "cover", 0.0, finish, origin, foot)
		if option.cover_time <= end_s:
			_event(option.cover_time, "covered", option.receiver, option.base)
			var receive_s: float = option.eta if option in actions else end_s
			_span(option.receiver, "wait", finish, receive_s, foot, foot)
	if flight.caught:
		_event(t, "pickup" if field.pickup else "catch", field.catcher)
	if flight.caught_in_air:
		_event(t, "out", "Batter")
	for action in actions:
		_span(action.sender, "prepare", t, action.ready, action.origin, action.origin)
		if action.first_play == Defense.FirstPlay.CARRY:
			_span(action.sender, "carry", action.ready, action.eta, action.origin, action.target)
			_event(action.eta, "touch", action.sender, action.base)
		else:
			var windup := action.ready + action.wait_before_throw
			_span(action.sender, "wait", action.ready, windup, action.origin, action.origin)
			_span(action.sender, "windup", windup, action.release, action.origin, action.origin)
			_event(action.release, "release", action.sender, action.base)
			_span("Ball", "throw", action.release, action.eta, action.origin, action.target)
			_event(action.eta, "receive", action.receiver, action.base)
		t = action.eta
		var id := "Batter" if action.base == 1 else "BaseRunner"
		if outs.get(id) == t:
			_event(t, "out", id, action.base)
	if defense.running.lead != null:
		_runner("BaseRunner", defense.running.lead, stops, states, end_s)
	_runner("Batter", defense.running.batter, stops, states, end_s)
	_event(end_s, "end", "")
	# 同時刻は生成順。カバー→捕球・受球→アウト→走者（先行、打者）→終了。
	events.sort_custom(func(a, b): return a.order < b.order if a.t == b.t else a.t < b.t)
	segments.sort_custom(func(a, b): return a.actor < b.actor if a.start == b.start else a.start < b.start)


func _runner(id: String, runner: Running.Runner, stops: Dictionary, states: Dictionary, end_s: float) -> void:
	var stop: float = stops[id]
	var start := minf(runner.start_s, stop)
	var first := PlayInput.BASES[runner.start_base]
	_span(id, "wait", 0.0, start, first, first)
	var turn := minf(minf(runner.return_s, runner.arrival_s), stop)
	var commit := minf(runner.commit_s, turn)
	var limit := minf(commit, PlayInput.LEAD * runner.leg_s)
	var lead_point := runner.position_at(limit)
	_span(id, "lead", start, limit, first, lead_point)
	_span(id, "wait", limit, commit, lead_point, lead_point)
	var current := maxf(start, commit)
	var base := runner.start_base + 1
	while current < turn:
		var arrival := runner.start_s + runner.wait_s + (base - runner.start_base) * runner.leg_s
		var finish := minf(arrival, turn)
		_span(id, "run", current, finish, runner.position_at(current), runner.position_at(finish))
		if arrival <= turn:
			_event(arrival, "touch", id, base)
		current = finish
		base += 1
	if is_finite(runner.return_s):
		_event(turn, "return", id, runner.start_base)
		_span(id, "return", turn, stop, runner.position_at(turn), first)
		_event(stop, "touch", id, runner.start_base)
	elif turn < stop:
		var reached := runner.position_at(turn)
		_span(id, "wait", turn, stop, reached, reached)
	var state: String = states[id]
	if state == "SAFE" or state == "SCORED":
		_event(stop, "score" if state == "SCORED" else "safe", id, runner.destination)
	else:
		_event(stop, "stop", id)
	var last := runner.position_at(stop)
	_span(id, "stopped", stop, end_s, last, last)
