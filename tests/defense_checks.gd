extends SceneTree

const Inputs = preload("res://tests/baseline_input.gd")
const Field = preload("res://fielding_plan.gd")
const Defense = preload("res://defense_plan.gd")
const PlayInput = preload("res://play_input.gd")
const Comparison = preload("res://tests/comparison.gd")
const Cases = preload("res://tests/play_cases.gd")

var checks := Comparison.new()


func _xy(p: Vector2) -> Array:
	return [p.x, p.y]


func _moves(plans: Dictionary) -> Dictionary:
	var moves := {}
	for id in plans:
		var move = plans[id]
		moves[str(id)] = {"target": _xy(move.fielder_target), "travel_s": move.move_duration}
	return moves


func _snapshot(defense: Defense) -> Dictionary:
	var data := {"moves": _moves(defense.moves), "covers": [], "throws": [], "carry_eta_s": null}
	for option in [defense.selected, defense.relay]:
		if option == null:
			continue
		if option.first_play == Defense.FirstPlay.CARRY:
			data.carry_eta_s = option.eta
			continue
		data.covers.append({"base": option.base, "receiver": str(option.receiver),
				"target": _xy(option.target), "eta_s": option.cover_time})
		if option == defense.relay and not defense.send_relay:
			continue
		data.throws.append({"sender": str(option.sender), "base": option.base,
				"receiver": str(option.receiver), "force": option.force,
				"origin": _xy(option.origin), "target": _xy(option.target),
				"travel_s": option.travel, "eta_s": option.eta})
	return data


func _boundaries(inputs: Dictionary) -> void:
	var play: PlayInput = inputs.S013
	for direction in [-32, -40]:
		var shot := play.shot
		play.shot.x = direction
		var field := Field.new(play)
		var plan := Defense.new(play, field)
		play.shot = shot
		if plan.carry == null:
			checks.differences.append("No first baseman at " + str(direction))
			continue
		print(direction, " catch=", field.flight.duration, " distance=", plan.carry.distance,
				" carry=", plan.carry.eta, " throw=", plan.pitcher_throw.eta,
				" receiver=", plan.selected.receiver)
		checks.compare("carry " + str(direction), direction == -40, plan.selected == plan.carry)
		if direction == -40:
			checks.compare("carry.receiver", "FirstFielder", str(plan.selected.receiver))
			checks.compare("carry.covers", [], _snapshot(plan).covers)
			checks.compare("carry.throws", [], _snapshot(plan).throws)
			checks.compare("carry.eta", field.flight.duration + play.parameters.after_catch
					+ plan.carry.distance / play.fielders[&"FirstFielder"].move_speed, plan.selected.eta)
		else:
			checks.compare("pitcher.receiver", "PitcherCover", str(plan.selected.receiver))

	var force := Defense.new(play, Field.new(play)).selected
	checks.compare("force.tie", false, force.beats_force(force.eta))
	checks.compare("force.early", true, force.beats_force(force.eta + 0.001))
	force.cover_time = force.eta
	checks.compare("cover.tie", true, force.cover_on_time())
	force.cover_time += 0.001
	checks.compare("cover.late", false, force.cover_on_time())

	var tag := Defense.new(inputs.R002, Field.new(inputs.R002)).selected
	checks.compare("tag.no_force", false, tag.beats_force(tag.eta + 1.0))
	var relay := Defense.new(inputs.R017, Field.new(inputs.R017))
	checks.compare("relay.sender", relay.selected.receiver, relay.relay.sender)
	checks.compare("relay.ready", relay.selected.eta + inputs.R017.parameters.transfer, relay.relay.ready)
	checks.compare("relay.send", true, relay.send_relay)
	var skipped := Defense.new(inputs.R021, Field.new(inputs.R021))
	checks.compare("relay.cover_only", true, skipped.relay != null and not skipped.send_relay)
	var saved: int = inputs.R017.starting_outs
	inputs.R017.starting_outs = 2
	var two_outs := Defense.new(inputs.R017, Field.new(inputs.R017))
	inputs.R017.starting_outs = saved
	checks.compare("relay.two_outs", true, two_outs.relay == null)


func _initialize() -> void:
	var baseline: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline.json"))
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/throw_forecasts.json"))
	var ids := Cases.TEST_SHOTS.keys() + Cases.RUNNER_TESTS.keys()
	if ids.size() != 55 or baseline.cases.size() != 55 or fixture.cases.size() != 55:
		printerr("Expected 55 cases")
		quit(2)
		return
	var inputs := {}
	var snapshots := {}
	var retained := {}
	var cancelled := 0
	var relays := 0
	for id in ids:
		var row: Dictionary = baseline.cases[id]
		var play := Inputs.from_baseline(row.input, baseline.settings)
		inputs[id] = play
		var field := Field.new(play)
		var before := _moves(field.moves)
		var defense := Defense.new(play, field)
		var actual := _snapshot(defense)
		checks.compare(id + ".forecasts", fixture.cases[id], defense.forecasts)
		for key in actual:
			checks.compare(id + "." + key, row.calculated[key], actual[key])
		for index in row.calculated.throws.size():
			var recorded: Dictionary = row.calculated.throws[index]
			var sent := defense.selected if index == 0 else defense.relay
			if sent != null:
				checks.compare(id + ".release" + str(index), recorded.eta_s - recorded.travel_s, sent.release)
		for option in [defense.selected, defense.relay]:
			if option == null or option.first_play == Defense.FirstPlay.CARRY:
				continue
			checks.compare(id + ".covered", true, option.cover_on_time())
			checks.compare(id + ".separate", true, option.sender != option.receiver)
		if defense.send_relay:
			relays += 1
		cancelled += before.size() - defense.moves.size()
		checks.compare(id + ".original", before, _moves(field.moves))
		retained[id] = defense
		snapshots[id] = actual
		var repeat := Defense.new(play, field)
		checks.compare(id + ".repeat", actual, _snapshot(repeat))
		checks.compare(id + ".repeat.forecasts", fixture.cases[id], repeat.forecasts)
		if defense.selected != null and defense.selected == repeat.selected:
			checks.differences.append(id + " shared throw")
		for player in defense.moves:
			if defense.moves[player] == repeat.moves.get(player):
				checks.differences.append(id + " shared move")
	ids.reverse()
	for id in ids:
		var play: PlayInput = inputs[id]
		var defense := Defense.new(play, Field.new(play))
		checks.compare(id + ".reverse", snapshots[id], _snapshot(defense))
		checks.compare(id + ".reverse.forecasts", fixture.cases[id], defense.forecasts)
		checks.compare(id + ".retained.forecasts", fixture.cases[id], retained[id].forecasts)
		checks.compare(id + ".retained", snapshots[id], _snapshot(retained[id]))
	_boundaries(inputs)
	if checks.differences:
		for message in checks.differences:
			printerr(message)
		quit(1)
		return
	print("cancelled=", cancelled, " relays=", relays)
	print("PASS check-defense 55/55 forecasts, throws, covers, moves, repeat, reverse, retained")
	quit()
