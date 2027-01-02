extends "res://batter.gd"

signal settled

const RunningPlan = preload("res://running_plan.gd")
const PlayInput = preload("res://play_input.gd")
# 空中の打球では塁間の3割まで出て捕球・落下を待つ。
const LEAD := PlayInput.LEAD
## 打球を見極める時間。低い打球でもこの間はリードに留める。
@export_range(0.0, 1.0, 0.05) var read_seconds := 0.45
## 落下までがこの秒数以内の打球だけ早めのスタートを検討する。
@export_range(0.0, 5.0, 0.1) var quick_ball_seconds := 2.5
## 全野手がこの秒数以上遅れる見込みなら、落下を待たずに進む。
@export_range(0.1, 2.0, 0.05) var clear_gap_seconds := 0.5
var _plan: RunningPlan.Runner
var start_base := 0
var progress := 0.0
var motion_finished := false
var _bases: Array[Vector2]
var _field: Transform2D
var _motion: Tween


func place(base: int, bases: Array[Vector2]) -> void:
	motion_finished = false
	_plan = null
	start_base = base
	_bases = bases
	destination = base
	arrival_seconds = 0.0
	run_state = RunState.WAITING
	visible = base > 0
	if visible:
		pause()
		animation = &"run"
		offset = -RUN_FEET
		frame = 0
		_move(0.0)


func set_layout(field: Transform2D) -> void:
	_field = field
	if visible:
		_move(progress)


func apply_plan(plan: RunningPlan.Runner) -> void:
	_plan = plan
	destination = plan.destination
	arrival_seconds = plan.arrival_s


func follow_ball(elapsed: float) -> void:
	if run_state == RunState.WAITING and _plan.commit_s > 0.0:
		run_state = RunState.LEADING
		play(&"run")
	if run_state == RunState.LEADING and elapsed < _plan.commit_s:
		_move(_plan.progress_at(elapsed))
		if progress >= LEAD:
			pause()
	elif run_state in [RunState.WAITING, RunState.LEADING]:
		_run_to(float(destination - start_base), progress)


func return_to_base() -> void:
	_run_to(0.0, _plan.return_progress)


func _run_to(goal: float, from_progress: float) -> void:
	run_state = RunState.RETURNING if goal == 0.0 else RunState.RUNNING
	play(&"run")
	_motion = create_tween()
	_motion.tween_method(_move, from_progress, goal, absf(goal - from_progress) * _plan.leg_s)
	await _motion.finished
	pause()
	motion_finished = true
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
