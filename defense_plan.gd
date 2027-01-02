extends RefCounted

const PlayInput = preload("res://play_input.gd")
const FieldingPlan = preload("res://fielding_plan.gd")
const RunningPlan = preload("res://running_plan.gd")
const BattedBall = preload("res://batted_ball.gd")

enum FirstPlay { NORMAL, CARRY, PITCHER_COVER }


# 捕球探索の可変な軌道を共有せず、追球の再生に必要な値だけを残す。
class Move:
	var fielder_target: Vector2
	var move_duration: float
	var caught: bool
	var caught_in_air: bool

	func _init(plan: BattedBall) -> void:
		fielder_target = plan.fielder_target
		move_duration = plan.move_duration
		caught = plan.caught
		caught_in_air = plan.caught_in_air


class Throw:
	var sender: StringName
	var receiver: StringName
	var base: int
	var force: bool
	var first_play := FirstPlay.NORMAL
	var origin: Vector2
	var target: Vector2
	var distance: float
	var speed: float
	var travel: float
	var cover_time := 0.0
	var preparation: float
	var ready: float
	var wait_before_throw := 0.0
	var windup := 0.0
	var release := 0.0
	var eta: float

	func beats_force(runner_time: float) -> bool:
		return force and eta < runner_time

	func cover_on_time() -> bool:
		return cover_time <= eta


var first: Throw
var second: Throw
var extra: Throw
var pitcher_throw: Throw
var carry: Throw
var forecasts := {}
var running: RunningPlan
var selected: Throw
var relay: Throw
var send_relay := false
var moves: Dictionary[StringName, Move] = {}


func _init(play: PlayInput, field: FieldingPlan) -> void:
	for id in field.moves:
		moves[id] = Move.new(field.moves[id])
	# 直送候補を先に作り、走者には各塁の予測時刻だけを渡す。
	if field.catcher != &"" and not field.flight.caught_in_air:
		first = _candidate(play, field, 1)
		if first.first_play == FirstPlay.PITCHER_COVER:
			pitcher_throw = first
			carry = _carry(play, first)
			if carry.eta <= first.eta:
				first = carry
		second = _candidate(play, field, 2)
		forecasts.first = first.eta
		forecasts.second = second.eta
		if play.start_base > 0 and field.catcher in FieldingPlan.OUTFIELD:
			extra = _candidate(play, field, play.start_base + 2)
			forecasts.extra = extra.eta

	running = RunningPlan.new(play, field, forecasts)
	if first == null:
		return
	if second.beats_force(running.lead_next_s):
		selected = second
		if play.starting_outs < 2:
			# 転送を見送る場合も一塁カバーは開始する。
			relay = _candidate(play, field, 1, second)
			send_relay = relay.beats_force(running.batter.arrival_s)
	elif first.beats_force(running.batter_first_s) or field.catcher not in FieldingPlan.OUTFIELD:
		selected = first
	elif extra != null and running.lead.destination < extra.base:
		selected = extra
	else:
		selected = second
	if selected.first_play != FirstPlay.CARRY:
		moves.erase(selected.receiver)


func _candidate(play: PlayInput, field: FieldingPlan, base: int, previous: Throw = null) -> Throw:
	var option := Throw.new()
	option.base = base
	option.force = base == 1 or (base == 2 and play.start_base == 1)
	option.sender = field.catcher if previous == null else previous.receiver
	option.origin = field.flight.fielder_target if previous == null else previous.target
	option.preparation = play.parameters.after_catch if previous == null else play.parameters.transfer
	option.ready = (field.flight.duration if previous == null else previous.eta) + option.preparation
	match base:
		1:
			option.target = PlayInput.FIRST_BASE + play.first_cover_offset
			option.receiver = &"FirstBaseman"
			var stats := play.fielders[&"FirstFielder"]
			option.cover_time = stats.start.distance_to(option.target) / stats.move_speed
			if field.catcher == &"FirstFielder":
				option.first_play = FirstPlay.PITCHER_COVER
				option.receiver = &"PitcherCover"
				var mound := Vector2.UP * PlayInput.MOUND_DISTANCE
				option.cover_time = mound.distance_to(option.target) / play.pitcher_cover_speed
		2:
			var left := option.origin.x <= 0.0
			option.receiver = &"SecondBaseman" if left else &"Shortstop"
			if option.receiver == field.catcher:
				option.receiver = &"Shortstop" if field.catcher == &"SecondBaseman" else &"SecondBaseman"
			option.target = PlayInput.SECOND_BASE + (PlayInput.SECOND_COVER_FROM_LEFT if left
					else PlayInput.SECOND_COVER_FROM_RIGHT)
		3:
			option.receiver = &"ThirdBaseman" if field.catcher != &"ThirdBaseman" else &"Shortstop"
			option.target = PlayInput.BASES[3] + PlayInput.THIRD_COVER
		4:
			option.receiver = &"Catcher"
			option.target = PlayInput.HOME_COVER
	if base != 1:
		var stats := play.fielders[option.receiver]
		option.cover_time = stats.start.distance_to(option.target) / stats.move_speed
	option.distance = option.origin.distance_to(option.target)
	option.speed = play.fielders[option.sender].throw_speed
	option.travel = option.distance / option.speed
	option.windup = play.parameters.windup
	# 二塁だけカバーと送球を並行させる。
	var earliest := option.cover_time
	if base == 2:
		earliest -= option.windup + option.travel
	option.wait_before_throw = maxf(0.0, earliest - option.ready)
	option.release = option.ready + option.wait_before_throw + option.windup
	option.eta = option.release + option.travel
	return option


func _carry(play: PlayInput, direct: Throw) -> Throw:
	var option := Throw.new()
	option.first_play = FirstPlay.CARRY
	option.base = 1
	option.force = true
	option.sender = direct.sender
	option.receiver = direct.sender
	option.origin = direct.origin
	option.target = direct.target
	option.distance = direct.distance
	option.speed = play.fielders[direct.sender].move_speed
	option.travel = option.distance / option.speed
	option.preparation = direct.preparation
	option.ready = direct.ready
	option.eta = option.ready + option.travel
	return option
