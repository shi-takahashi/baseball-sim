extends RefCounted

const PlayInput = preload("res://play_input.gd")
const FieldingPlan = preload("res://fielding_plan.gd")


# 進捗の単位は塁間。画面上の走路の曲線や足元の補正を含めない。
class Runner:
	var start_base: int
	var destination: int
	var start_s: float
	var leg_s: float
	var commit_s := 0.0
	var wait_s := 0.0
	var arrival_s: float
	var stop_s := INF
	var return_s := INF
	var return_progress := 0.0

	func _init(base: int, start: float, leg: float) -> void:
		start_base = base
		start_s = start
		leg_s = leg
		advance(1)

	func advance(legs: int) -> void:
		destination = start_base + legs
		arrival_s = start_s + wait_s + legs * leg_s

	func progress_at(seconds: float) -> float:
		var t := minf(seconds, stop_s)
		if t >= return_s:
			return maxf(0.0, return_progress - (t - return_s) / leg_s)
		if t < commit_s:
			return clampf(t / leg_s, 0.0, PlayInput.LEAD)
		return clampf((t - start_s - wait_s) / leg_s, 0.0, destination - start_base)

	# 空中捕球時の停止・折り返しを含む移動時間。送球による中断は未確定。
	func moving_seconds() -> float:
		if is_finite(return_s):
			return 2.0 * return_progress * leg_s
		return progress_at(arrival_s) * leg_s

	func position_at(seconds: float) -> Vector2:
		var base := start_base + progress_at(seconds)
		var index := mini(floori(base), 3)
		return PlayInput.BASES[index].lerp(PlayInput.BASES[index + 1], base - index)

	func turn_back(seconds: float) -> void:
		return_progress = progress_at(seconds)
		wait_s = maxf(0.0, seconds - return_progress * leg_s)
		return_s = seconds
		destination = start_base
		arrival_s = seconds + return_progress * leg_s


var batter: Runner
var lead: Runner
var batter_first_s: float
var lead_next_s := 0.0


# 直送候補の到達予測秒だけを受け取る。送球先の決定とアウトの確定は行わない。
func _init(play: PlayInput, field: FieldingPlan, forecasts: Dictionary) -> void:
	var params := play.parameters
	var flight := field.flight
	batter = Runner.new(0, params.run_delay, params.run_seconds / play.batter_speed)
	batter_first_s = batter.arrival_s
	if play.start_base > 0:
		lead = Runner.new(play.start_base, 0.0, params.run_seconds / play.lead_speed)
		lead.commit_s = flight.landing_time
		if flight.landing_time <= params.quick_ball_seconds and field.air_delay >= params.clear_gap_seconds:
			lead.commit_s = minf(params.read_seconds, flight.landing_time)
		lead.wait_s = maxf(0.0, lead.commit_s - PlayInput.LEAD * lead.leg_s)
		var extra_eta := float(forecasts.get("extra", 0.0))
		var extra := lead.wait_s + 2.0 * lead.leg_s + params.advance_margin <= extra_eta
		lead.advance(2 if extra else 1)
		lead_next_s = lead.arrival_s - (lead.leg_s if extra else 0.0)

	if flight.caught_in_air:
		batter.stop_s = flight.duration
		if lead != null:
			if play.starting_outs == 2:
				lead.stop_s = flight.duration
			else:
				lead.turn_back(flight.duration)
		return
	if not flight.caught:
		return

	# 直送がフォースに間に合う場合は次の塁まで。同着はセーフ。
	if play.start_base == 1 and forecasts.second < lead_next_s:
		lead.destination = 2
		lead.arrival_s = lead_next_s
		return
	if forecasts.first < batter_first_s or field.catcher not in FieldingPlan.OUTFIELD:
		return
	var second_s := batter_first_s + batter.leg_s
	if second_s + params.advance_margin <= forecasts.second:
		if lead == null or (lead.destination > 2 and second_s > lead_next_s + params.advance_margin):
			batter.advance(2)
