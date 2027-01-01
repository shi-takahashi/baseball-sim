extends "res://batter.gd"

signal settled

const PlayInput = preload("res://play_input.gd")
# 空中の打球では塁間の3割まで出て捕球・落下を待つ。
const LEAD := PlayInput.LEAD
## 打球を見極める時間。低い打球でもこの間はリードに留める。
@export_range(0.0, 1.0, 0.05) var read_seconds := 0.45
## 落下までがこの秒数以内の打球だけ早めのスタートを検討する。
@export_range(0.0, 5.0, 0.1) var quick_ball_seconds := 2.5
## 全野手がこの秒数以上遅れる見込みなら、落下を待たずに進む。
@export_range(0.1, 2.0, 0.05) var clear_gap_seconds := 0.5
var _commit_time := 0.0
var start_base := 0
var progress := 0.0
var _bases: Array[Vector2]
var _field: Transform2D
var _leg: float
var _motion: Tween


func place(base: int, bases: Array[Vector2]) -> void:
	start_base = base
	_bases = bases
	destination = base
	arrival_seconds = 0.0
	run_state = RunState.WAITING
	visible = base > 0
	if visible:
		start_running()
		pause()
		frame = 0
		_move(0.0)


func set_layout(field: Transform2D) -> void:
	_field = field
	if visible:
		_move(progress)


func plan(play_input: PlayInput, landing: float, air_delay: float,
		extra_defense: float) -> void:
	var params := play_input.parameters
	_leg = params.run_seconds / play_input.lead_speed
	_commit_time = landing
	if landing <= params.quick_ball_seconds and air_delay >= params.clear_gap_seconds:
		_commit_time = minf(params.read_seconds, landing)
	# 見極め中もリードできるため、実際に停止する時間だけ加算する。
	var delay := maxf(0.0, _commit_time - LEAD * _leg)
	var extra := delay + 2.0 * _leg + params.advance_margin <= extra_defense
	destination = play_input.start_base + (2 if extra else 1)
	arrival_seconds = delay + (destination - play_input.start_base) * _leg


func follow_ball(elapsed: float) -> void:
	if run_state == RunState.WAITING and _commit_time > 0.0:
		run_state = RunState.LEADING
		play(&"run")
	if run_state == RunState.LEADING and elapsed < _commit_time:
		_move(minf(elapsed / _leg, LEAD))
		if progress >= LEAD:
			pause()
	elif run_state in [RunState.WAITING, RunState.LEADING]:
		_run_to(float(destination - start_base))


func return_to_base(elapsed: float) -> void:
	destination = start_base
	arrival_seconds = elapsed + progress * _leg
	_run_to(0.0)


func _run_to(goal: float) -> void:
	run_state = RunState.RETURNING if goal == 0.0 else RunState.RUNNING
	play(&"run")
	_motion = create_tween()
	_motion.tween_method(_move, progress, goal, absf(goal - progress) * _leg)
	await _motion.finished
	pause()
	run_state = RunState.SCORED if destination == 4 else RunState.SAFE
	settled.emit()


func stop_running(out: bool) -> void:
	if _motion != null and _motion.is_running():
		_motion.kill()
	pause()
	if out:
		run_state = RunState.OUT
	hide()


func _move(value: float) -> void:
	progress = value
	var leg := 1 if value > 1.0 else 0
	var a := _bases[start_base + leg]
	var b := _bases[start_base + leg + 1]
	face_left((b.x < a.x) != (run_state == RunState.RETURNING))
	var point := a.lerp(b, value - leg)
	# 中間の塁を踏む前後の接線を揃える。
	if destination == start_base + 2 and absf(value - 1.0) < 0.25:
		var tangent := (_bases[destination] - _bases[start_base]) * 0.5
		var delta := value - 1.0
		point += (tangent - (b - a)) * delta * pow(1.0 - absf(delta) / 0.25, 2)
	position = _field * point
