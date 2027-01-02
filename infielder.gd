extends AnimatedSprite2D

signal throw_released

const DefensePlan = preload("res://defense_plan.gd")
const FEET := Vector2(195, 401)
const STANDING_HEIGHT := 370.0

## 本塁を原点とする球場座標。
@export var starting_position := Vector2(-64, -230)
## 球場座標での毎秒の移動距離。捕球に間に合わなくても加速しない。
@export_range(1.0, 300.0, 1.0, "or_greater") var move_speed := 42.0
## 内野送球・外野返球の速度（球場座標 / 秒）。
@export_range(1.0, 500.0, 1.0, "or_greater") var return_speed := 210.0
## ジャンプせずに捕球できる高さ（球場座標）。
@export_range(1.0, 30.0, 0.5) var reach_height := 16.0
## 6コマ目のグラブ中心（元画像のピクセル座標）。
@export var glove_point := Vector2(242, 373)
## 2〜4コマ目の移動、5コマ目の捕球準備、6〜8コマ目の捕球・送球準備。
@export var move_frame_ms := Vector3i(100, 100, 100)
@export_range(1, 1000, 1, "or_greater") var prepare_ms := 160
@export var catch_frame_ms := Vector3i(160, 140, 180)

## 送球4コマ目の指先（元画像のピクセル座標）。
@export var release_point := Vector2(350, 240)
@export var windup_ms := Vector3i(110, 130, 100)
@export var follow_through_ms := Vector3i(100, 120, 180)

var has_ball := false
var _start: Vector2
var catch_position: Vector2
var _travel: float
var _progress := 0.0
var plan: DefensePlan.Move
var _carry_target: Vector2
var _carry_progress := 0.0


func _ready() -> void:
	centered = false
	scale = Vector2.ONE * (28.0 / STANDING_HEIGHT)
	sprite_frames = SpriteFrames.new()
	sprite_frames.set_animation_loop(&"default", false)
	sprite_frames.set_animation_speed(&"default", 1000.0)
	for i in range(8):
		var texture: Texture2D = load("res://assets/sprites/fielder/field_%02d.png" % (i + 1))
		var duration := maxi(1, catch_frame_ms[i - 5]) if i >= 5 else 1
		sprite_frames.add_frame(&"default", texture, duration)
	sprite_frames.add_animation(&"carry")
	sprite_frames.set_animation_loop(&"carry", true)
	sprite_frames.set_animation_speed(&"carry", 1000.0)
	for i in range(3):
		var texture := sprite_frames.get_frame_texture(&"default", i + 1)
		sprite_frames.add_frame(&"carry", texture, maxi(1, move_frame_ms[i]))
	sprite_frames.add_animation(&"throw")
	sprite_frames.set_animation_loop(&"throw", false)
	sprite_frames.set_animation_speed(&"throw", 1000.0)
	for i in range(6):
		var texture: Texture2D = load("res://assets/sprites/fielder_throw/throw_%02d.png" % (i + 1))
		var ms := windup_ms[i] if i < 3 else follow_through_ms[i - 3]
		sprite_frames.add_frame(&"throw", texture, maxi(1, ms))
	frame_changed.connect(_on_frame_changed)
	reset_stance()


func set_layout(field: Transform2D, cover_target := Vector2.ZERO) -> void:
	_start = field * starting_position
	catch_position = field * plan.fielder_target if plan != null else _start
	if cover_target != Vector2.ZERO:
		catch_position = field * cover_target
	_travel = plan.move_duration if plan != null else 0.0
	position = _start.lerp(catch_position, _progress)


# 左向きでも足元を原点に保つ。送球方向にも同じ反転を使う。
func _face_left(left: bool) -> void:
	flip_h = left
	offset = -FEET
	if left:
		var width := sprite_frames.get_frame_texture(&"default", 0).get_width()
		offset.x = FEET.x - width


func _moves_left() -> bool:
	return plan != null and plan.fielder_target.x < starting_position.x


func glove_offset() -> Vector2:
	# 空中捕球には7コマ目の胸元のグラブを流用する。
	var glove := Vector2(262, 267) if plan != null and plan.caught_in_air else glove_point
	var point := (glove - FEET) * scale
	if _moves_left():
		point.x = -point.x
	return point


func reset_stance() -> void:
	stop()
	animation = &"default"
	has_ball = false
	plan = null
	_carry_progress = 0.0
	_face_left(starting_position.x > 0.0)
	_progress = 0.0
	position = _start


func approach(elapsed: float, duration: float) -> void:
	if plan == null:
		return
	if elapsed == 0.0:
		_face_left(_moves_left())
	var prepare_at := duration - prepare_ms / 1000.0
	_progress = minf(elapsed / _travel, 1.0) if _travel > 0.0 else 1.0
	position = _start.lerp(catch_position, _progress)
	if plan.caught_in_air and elapsed >= _travel:
		frame = 0
	elif plan.caught and elapsed >= prepare_at:
		frame = 4
	elif elapsed >= _travel:
		frame = 3 if plan.caught else 0
	else:
		var times := move_frame_ms.max(Vector3i.ONE)
		var ms := roundi(elapsed * 1000.0) % (times.x + times.y + times.z)
		frame = 1 if ms < times.x else (2 if ms < times.x + times.y else 3)


func catch_ball() -> void:
	_progress = 1.0
	position = catch_position
	has_ball = true
	set_frame_and_progress(6 if plan.caught_in_air else 5, 0.0)
	play()


func throw_ball(left := false) -> void:
	_face_left(left)
	play(&"throw")


func _on_frame_changed() -> void:
	if animation == &"throw" and frame == 3 and has_ball:
		has_ball = false
		throw_released.emit()


func set_carry_target(target: Vector2) -> void:
	_carry_target = target
	if _carry_progress > 0.0:
		_move_with_ball(_carry_progress)


func _move_with_ball(progress: float) -> void:
	_carry_progress = progress
	position = catch_position.lerp(_carry_target, progress)


func carry_to_base(seconds: float) -> void:
	_face_left(_carry_target.x < position.x)
	play(&"carry")
	var run := create_tween()
	run.tween_method(_move_with_ball, 0.0, 1.0, seconds)
	await run.finished
	stop()
	animation = &"default"
	frame = 7


func receive_offset(from_left: bool) -> Vector2:
	var point := (Vector2(262, 267) - FEET) * scale
	return Vector2(-point.x if from_left else point.x, point.y)


func face_return(from_left: bool) -> void:
	_face_left(from_left)


func receive_return() -> void:
	has_ball = true
	frame = 6


func cover_base(seconds: float) -> void:
	_face_left(catch_position.x < _start.x)
	play(&"carry")
	var run := create_tween()
	run.tween_method(_move_to_cover, 0.0, 1.0, seconds)
	await run.finished
	stop()
	animation = &"default"
	frame = 0


func _move_to_cover(progress: float) -> void:
	_progress = progress
	position = _start.lerp(catch_position, progress)
