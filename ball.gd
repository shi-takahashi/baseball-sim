extends Node2D

signal advanced(progress: float)
signal contact_reached
signal grounder_advanced(elapsed: float, duration: float)
signal grounder_stopped
signal throw_advanced(progress: float)
signal throw_arrived

enum Phase { PITCH, GROUNDER, THROW }

@export_range(1.0, 12.0, 0.5, "or_greater") var diameter := 3.0
@export_range(1, 2000, 1, "or_greater") var travel_ms := 450

@export_range(1, 3000, 1, "or_greater") var throw_ms := 800
@export_range(0.0, 30.0, 0.5) var throw_arc_px := 5.0

## 本塁を原点とする球場座標。左が三塁側、上がセンター方向。
@export var grounder_target := Vector2(-50, -184)
## 打球の初速（球場座標の距離 / 秒）。到達時に速度がゼロになる。
@export_range(1.0, 1000.0, 1.0, "or_greater") var grounder_speed := 240.0

@export_range(0.0, 30.0, 0.5, "or_greater") var bounce_height := 5.0
@export_range(0, 12, 1) var bounce_count := 4
## 1回ごとに残る高さの割合。
@export_range(0.0, 1.0, 0.01) var bounce_retention := 0.65
@export var shadow_size := Vector2(4, 2)
@export_range(0.0, 1.0, 0.01) var shadow_opacity := 0.4

var _field: Transform2D
var _phase := Phase.PITCH
var _release: Vector2
var _glove: Vector2
var _throw_heights: Vector2
var _ground_start: Vector2
var _ground_duration: float
# ノードの位置は地面上の投影点。高さは画面上のピクセル単位。
var _height := 0.0
var _start: Vector2
var _contact: Vector2
var _elapsed := 0.0


func _ready() -> void:
	set_process(false)


func _draw() -> void:
	if _phase != Phase.PITCH:
		draw_set_transform(Vector2.ZERO, 0.0, shadow_size * 0.5)
		draw_circle(Vector2.ZERO, 1.0, Color(0, 0, 0, shadow_opacity), true, -1.0, true)
		draw_set_transform_matrix(Transform2D.IDENTITY)
	draw_circle(Vector2.UP * _height, diameter * 0.5, Color.WHITE, true, -1.0, true)


func set_path_points(hand: Vector2, contact: Vector2, field: Transform2D) -> void:
	_start = hand
	_contact = contact
	_field = field


func launch() -> void:
	_phase = Phase.PITCH
	_height = 0.0
	queue_redraw()
	_elapsed = 0.0
	position = _start
	show()
	advanced.emit(0.0)
	set_process(true)


func _process(delta: float) -> void:
	if _phase == Phase.THROW:
		_move_throw(delta)
		return
	if _phase == Phase.GROUNDER:
		_move_grounder(delta)
		return

	_elapsed += delta
	var progress := minf(_elapsed * 1000.0 / travel_ms, 1.0)
	position = _start.lerp(_contact, progress)
	if progress >= 1.0:
		# 描画中の接触点をそのまま打球の始点にする。
		_ground_start = _field.affine_inverse() * position
		# 等減速で終速がゼロなら、平均速度は初速の半分。
		_ground_duration = 2.0 * _ground_start.distance_to(grounder_target) / grounder_speed
		_elapsed = 0.0
		queue_redraw()
		_phase = Phase.GROUNDER
		contact_reached.emit()
		grounder_advanced.emit(0.0, _ground_duration)
	else:
		advanced.emit(progress)


func _move_grounder(delta: float) -> void:
	_elapsed += delta
	var t := minf(_elapsed / _ground_duration, 1.0) if _ground_duration > 0.0 else 1.0
	var distance_ratio := t * (2.0 - t)
	position = _field * _ground_start.lerp(grounder_target, distance_ratio)
	_height = _bounce_height_at(t)
	queue_redraw()
	if t >= 1.0:
		set_process(false)
		grounder_stopped.emit()
	else:
		grounder_advanced.emit(_elapsed, _ground_duration)


func _bounce_height_at(t: float) -> float:
	if bounce_count == 0 or t >= 1.0:
		return 0.0

	# 各区間の両端で接地し、中点で最高点に達する放物線。
	var cycle := t * bounce_count
	var index := floori(cycle)
	var phase := cycle - index
	var peak := bounce_height * pow(bounce_retention, index)
	return peak * 4.0 * phase * (1.0 - phase)


func set_throw_path(hand: Vector2, glove: Vector2, from_y: float, to_y: float) -> void:
	_release = hand
	_glove = glove
	_throw_heights = Vector2(from_y - hand.y, to_y - glove.y)


func throw_to_first() -> void:
	_phase = Phase.THROW
	_elapsed = 0.0
	show()
	set_process(true)
	_move_throw(0.0)


func _move_throw(delta: float) -> void:
	_elapsed += delta
	var t := minf(_elapsed * 1000.0 / throw_ms, 1.0)
	# 影は地面を直進し、白球だけを手元・グラブの高さと弧の分だけ浮かせる。
	var height := lerpf(_throw_heights.x, _throw_heights.y, t)
	position = _release.lerp(_glove, t) + Vector2.DOWN * height
	_height = height + 4.0 * throw_arc_px * t * (1.0 - t)
	queue_redraw()
	if t >= 1.0:
		set_process(false)
		throw_arrived.emit()
	else:
		throw_advanced.emit(t)
