extends Node2D

const BattedBall = preload("res://batted_ball.gd")

signal advanced(progress: float)
signal contact_reached
signal batted_ball_advanced(elapsed: float, duration: float)
signal batted_ball_stopped
signal throw_advanced(progress: float)
signal throw_arrived

enum Phase { PITCH, BATTED, THROW }

@export_range(1.0, 12.0, 0.5, "or_greater") var diameter := 3.0
@export_range(1, 2000, 1, "or_greater") var travel_ms := 450

## 一塁への内野送球時間（ミリ秒）。
@export_range(1, 3000, 1, "or_greater") var throw_ms := 800
@export_range(0.0, 30.0, 0.5) var throw_arc_px := 5.0

## 球場座標での毎秒の減速量。
@export_range(1.0, 500.0, 1.0, "or_greater") var deceleration := 90.0

@export_range(0.0, 30.0, 0.5, "or_greater") var bounce_height := 5.0
@export_range(0, 12, 1) var bounce_count := 4
## 1回ごとに残る高さの割合。
@export_range(0.0, 1.0, 0.01) var bounce_retention := 0.65
@export var shadow_size := Vector2(4, 2)
@export_range(0.0, 1.0, 0.01) var shadow_opacity := 0.4

## 俯瞰画面での高さの表示倍率。
@export_range(0.1, 2.0, 0.05) var height_scale := 0.7

var _field: Transform2D
var _phase := Phase.PITCH
var _release: Vector2
var _glove: Vector2
var _throw_seconds: float
var _throw_heights: Vector2
var flight: BattedBall
var _glove_offset: Vector2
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


func set_path_points(hand: Vector2, contact: Vector2, field: Transform2D, glove_offset: Vector2) -> void:
	_start = hand
	_contact = contact
	_field = field
	_glove_offset = glove_offset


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
	if _phase == Phase.BATTED:
		_move_batted_ball(delta)
		return

	_elapsed += delta
	var progress := minf(_elapsed * 1000.0 / travel_ms, 1.0)
	position = _start.lerp(_contact, progress)
	if progress >= 1.0:
		_elapsed = 0.0
		_phase = Phase.BATTED
		contact_reached.emit()
		_move_batted_ball(0.0)
	else:
		advanced.emit(progress)


func _move_batted_ball(delta: float) -> void:
	_elapsed += delta
	var t := minf(_elapsed / flight.duration, 1.0)
	var moving_time := minf(flight.duration, flight.stop_time)
	var motion := minf(_elapsed / moving_time, 1.0)
	# 打球計算は球場座標で行い、バットとグラブの画像位置との差だけを描画時に補う。
	var point := flight.point_at(_elapsed)
	if flight.landing_time > 0.0:
		var start_offset := _contact - _field.origin
		start_offset.y += BattedBall.CONTACT_HEIGHT * height_scale
		var end_offset := Vector2.ZERO
		if flight.caught:
			end_offset = _glove_offset + Vector2.DOWN * flight.height_at(flight.duration) * height_scale
		position = _field * point + start_offset.lerp(end_offset, motion)
		_height = flight.height_at(minf(_elapsed, flight.duration)) * height_scale
		if _elapsed > flight.landing_time and moving_time > flight.landing_time:
			var rolling := (_elapsed - flight.landing_time) / (moving_time - flight.landing_time)
			_height = _bounce_height_at(rolling, mini(2, bounce_count))
	else:
		var blend := smoothstep(0.0, minf(0.3, flight.duration), _elapsed)
		position = _field * point + (_contact - _field.origin).lerp(_glove_offset, blend)
		_height = _bounce_height_at(motion, bounce_count)
	queue_redraw()
	if t >= 1.0:
		set_process(false)
		batted_ball_stopped.emit()
	else:
		batted_ball_advanced.emit(_elapsed, flight.duration)


func _bounce_height_at(t: float, count: int) -> float:
	if count == 0 or t >= 1.0:
		return 0.0

	# 各区間の両端で接地し、中点で最高点に達する放物線。
	var cycle := t * count
	var index := floori(cycle)
	var phase := cycle - index
	var peak := bounce_height * pow(bounce_retention, index)
	return peak * 4.0 * phase * (1.0 - phase)


func set_throw_path(hand: Vector2, glove: Vector2,
		from_y: float, to_y: float, seconds: float) -> void:
	_throw_seconds = maxf(seconds, 0.001)
	_release = hand
	_glove = glove
	_throw_heights = Vector2(from_y - hand.y, to_y - glove.y)


func start_throw() -> void:
	_phase = Phase.THROW
	_elapsed = 0.0
	show()
	set_process(true)
	_move_throw(0.0)


func _move_throw(delta: float) -> void:
	_elapsed += delta
	var t := minf(_elapsed / _throw_seconds, 1.0)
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
