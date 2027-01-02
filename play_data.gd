extends RefCounted

const PlayInput = preload("res://play_input.gd")
const FieldingPlan = preload("res://fielding_plan.gd")
const DefensePlan = preload("res://defense_plan.gd")
const RunningPlan = preload("res://running_plan.gd")
const Timeline = preload("res://play_timeline.gd")

enum Outcome { OUT, SAFE, DOUBLE_PLAY, SECOND_OUT, SINGLE, DOUBLE, DROPPED, THROUGH }

const BATTER := "Batter"
const LEAD := "BaseRunner"

var field: FieldingPlan
var defense: DefensePlan
var starting_outs: int
var outs: int
var out_times := {}
var stop_times := {}
var states := {}
var occupied := {}
var runs := 0
var holder: StringName
var outcome: Outcome
var end_s: float
# 実行する守備動作だけを保持する。自力触塁を含み、見送る転送は含めない。
var actions: Array[DefensePlan.Throw] = []
var timeline: Timeline


func _init(play: PlayInput) -> void:
	field = FieldingPlan.new(play)
	defense = DefensePlan.new(play, field)
	starting_outs = play.starting_outs
	outs = starting_outs
	end_s = field.flight.duration
	holder = field.catcher
	var running := defense.running
	if field.flight.caught_in_air:
		_out(BATTER, end_s)
	elif defense.selected != null:
		_resolve(defense.selected)
		if outs < 3 and out_times.has(LEAD) and defense.send_relay:
			_resolve(defense.relay)
	_finish_runner(BATTER, running.batter)
	if running.lead != null:
		_finish_runner(LEAD, running.lead)
	_set_result()
	timeline = Timeline.new()
	timeline.build(play, field, defense, actions, out_times, stop_times, states, end_s)


static func force_out(action: DefensePlan.Throw, arrival_s: float) -> bool:
	return action.cover_on_time() and action.beats_force(arrival_s)


func _resolve(action: DefensePlan.Throw) -> void:
	actions.append(action)
	holder = action.receiver
	end_s = action.eta
	var batter_play := action.base == 1
	var runner := defense.running.batter if batter_play else defense.running.lead
	if runner != null and force_out(action, runner.arrival_s):
		_out(BATTER if batter_play else LEAD, action.eta)


func _out(id: String, seconds: float) -> void:
	outs += 1
	out_times[id] = seconds


func _finish_runner(id: String, runner: RunningPlan.Runner) -> void:
	if out_times.has(id):
		states[id] = "OUT"
		stop_times[id] = out_times[id]
		return
	if outs == 3 and (id == BATTER or runner.arrival_s > end_s):
		# 三死で中断した場合の旧画面の状態名を維持。実際の停止は stop_times で表す。
		states[id] = "WAITING" if id == BATTER else ("LEADING" if end_s < runner.commit_s else "RUNNING")
		stop_times[id] = end_s
		return
	stop_times[id] = runner.arrival_s
	end_s = maxf(end_s, runner.arrival_s)
	if runner.destination == 4:
		states[id] = "SCORED"
		runs += 1
	else:
		states[id] = "SAFE"
		occupied[runner.destination] = id


func _set_result() -> void:
	if field.flight.caught_in_air:
		outcome = Outcome.OUT
	elif actions.is_empty():
		outcome = Outcome.DROPPED if field.flight.landing_time > 0.0 else Outcome.THROUGH
	elif out_times.has(LEAD):
		outcome = Outcome.DOUBLE_PLAY if out_times.has(BATTER) else Outcome.SECOND_OUT
	elif actions[0].base == 1:
		outcome = Outcome.OUT if out_times.has(BATTER) else Outcome.SAFE
	else:
		outcome = Outcome.DOUBLE if defense.running.batter.destination == 2 else Outcome.SINGLE
