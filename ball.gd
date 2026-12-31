extends Node2D

const Grounder = preload("res://grounder.gd")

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

## 球場座標での毎秒の減速量。
@export_range(1.0, 500.0, 1.0, "or_greater") var deceleration := 90.0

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
var grounder: Grounder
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
	if _phase == Phase.GROUNDER:
		_move_grounder(delta)
		return

	_elapsed += delta
	var progress := minf(_elapsed * 1000.0 / travel_ms, 1.0)
	position = _start.lerp(_contact, progress)
	if progress >= 1.0:
		_elapsed = 0.0
		queue_redraw()
		_phase = Phase.GROUNDER
		contact_reached.emit()
		grounder_advanced.emit(0.0, grounder.duration)
	else:
		advanced.emit(progress)


func _move_grounder(delta: float) -> void:
	_elapsed += delta
	var t := minf(_elapsed / grounder.duration, 1.0)
	# 捕球可否にかかわらず、野手と同じ球場座標ならグラブ中心に描く。
	# インパクト直後だけバット位置との差を滑らかに吸収する。
	var point := grounder.point_at(_elapsed)
	var blend := smoothstep(0.0, minf(0.3, grounder.duration), _elapsed)
	position = _field * point + (_contact - _field.origin).lerp(_glove_offset, blend)
	_height = _bounce_height_at(t)
	queue_redraw()
	if t >= 1.0:
		set_process(false)
		grounder_stopped.emit()
	else:
		grounder_advanced.emit(_elapsed, grounder.duration)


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
