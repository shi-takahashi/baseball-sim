extends AnimatedSprite2D

signal throw_released

const FEET := Vector2(195, 401)
const STANDING_HEIGHT := 370.0

## 本塁を原点とする球場座標。
@export var starting_position := Vector2(-86, -214)
## 球場座標での毎秒の移動距離。固定プレーのため捕球に必要な速度を下限とする。
@export_range(1.0, 300.0, 1.0, "or_greater") var move_speed := 42.0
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
var _distance: float
var _progress := 0.0


func _ready() -> void:
	centered = false
	offset = -FEET
	scale = Vector2.ONE * (28.0 / STANDING_HEIGHT)
	sprite_frames = SpriteFrames.new()
	sprite_frames.set_animation_loop(&"default", false)
	sprite_frames.set_animation_speed(&"default", 1000.0)
	for i in range(8):
		var texture: Texture2D = load("res://assets/sprites/fielder/field_%02d.png" % (i + 1))
		var duration := maxi(1, catch_frame_ms[i - 5]) if i >= 5 else 1
		sprite_frames.add_frame(&"default", texture, duration)
	sprite_frames.add_animation(&"throw")
	sprite_frames.set_animation_loop(&"throw", false)
	sprite_frames.set_animation_speed(&"throw", 1000.0)
	for i in range(6):
		var texture: Texture2D = load("res://assets/sprites/fielder_throw/throw_%02d.png" % (i + 1))
		var ms := windup_ms[i] if i < 3 else follow_through_ms[i - 3]
		sprite_frames.add_frame(&"throw", texture, maxi(1, ms))
	frame_changed.connect(_on_frame_changed)
	reset_stance()


func set_layout(field: Transform2D, target: Vector2) -> void:
	_start = field * starting_position
	catch_position = field * target - (glove_point - FEET) * scale
	_distance = starting_position.distance_to(field.affine_inverse() * catch_position)
	position = _start.lerp(catch_position, _progress)


func reset_stance() -> void:
	stop()
	animation = &"default"
	has_ball = false
	_progress = 0.0
	position = _start


func approach(elapsed: float, duration: float) -> void:
	# 到達直前に5コマ目の時間を確保する。短い打球でも移動時間を残す。
	var prepare_at := maxf(duration - prepare_ms / 1000.0, duration * 0.5)
	var travel := minf(_distance / move_speed, prepare_at)
	_progress = minf(elapsed / travel, 1.0) if travel > 0.0 else 1.0
	position = _start.lerp(catch_position, _progress)
	if elapsed >= prepare_at:
		frame = 4
	elif elapsed >= travel:
		frame = 3
	else:
		var times := move_frame_ms.max(Vector3i.ONE)
		var ms := roundi(elapsed * 1000.0) % (times.x + times.y + times.z)
		frame = 1 if ms < times.x else (2 if ms < times.x + times.y else 3)


func catch_ball() -> void:
	_progress = 1.0
	position = catch_position
	has_ball = true
	set_frame_and_progress(5, 0.0)
	play()

	await animation_finished
	play(&"throw")


func _on_frame_changed() -> void:
	if animation == &"throw" and frame == 3 and has_ball:
		has_ball = false
		throw_released.emit()
