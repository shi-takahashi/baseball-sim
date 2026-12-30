extends AnimatedSprite2D

# 捕球時にベースを踏む靴底を原点とする。
const FOOT := Vector2(340, 400)
const MOVE_FEET := Vector2(195, 401)
const STANCE_FEET := Vector2(240, 401)
const READY_FEET := Vector2(220, 405)

## 本塁を原点とした構えの両足の中点（球場座標）。
@export var starting_position := Vector2(118, -169)
## 一塁中心からベースを踏む足までの球場座標。ひし形の内側に設定する。
@export var cover_offset := Vector2(-6, -4)
@export var glove_point := Vector2(84, 129)
## 1・2コマ目は送球時間に合わせてこの比率で配分し、3・4コマ目はミリ秒指定。
@export var catch_frame_ms := Vector4i(500, 300, 150, 250)

var has_ball := false
var cover_position: Vector2
var _start: Vector2
var _progress := 0.0


func _ready() -> void:
	centered = false
	offset = -FOOT
	scale = Vector2.ONE * (28.0 / 358.0)
	sprite_frames = SpriteFrames.new()
	sprite_frames.add_animation(&"ready")
	sprite_frames.add_frame(&"ready", preload("res://assets/sprites/fielder/fielder_ready_down_left.png"))
	sprite_frames.set_animation_loop(&"default", false)
	sprite_frames.set_animation_speed(&"default", 1000.0)
	for i in range(4):
		var texture: Texture2D = load("res://assets/sprites/first_baseman/catch_%02d.png" % (i + 1))
		sprite_frames.add_frame(&"default", texture, maxi(1, catch_frame_ms[i]))
	sprite_frames.add_animation(&"cover")
	sprite_frames.set_animation_loop(&"cover", true)
	sprite_frames.set_animation_speed(&"cover", 10.0)
	for i in range(2, 5):
		var texture: Texture2D = load("res://assets/sprites/fielder/field_%02d.png" % i)
		sprite_frames.add_frame(&"cover", texture)
	reset_stance()


func set_layout(field: Transform2D, first: Vector2) -> void:
	cover_position = field * (first + cover_offset)
	# 移動素材では両足の中点を合わせ、構えに戻したときの位置ずれを防ぐ。
	_start = field * starting_position + (FOOT - STANCE_FEET) * scale
	position = _start.lerp(cover_position, _progress)


func cover_base(elapsed: float, duration: float) -> void:
	if _progress >= 1.0:
		return
	if animation != &"cover":
		offset = STANCE_FEET - FOOT - MOVE_FEET
		play(&"cover")
	# ゴロがショートに届く少し前にベースへ入る。
	var travel := duration * 0.9
	_progress = minf(elapsed / travel, 1.0) if travel > 0.0 else 1.0
	position = _start.lerp(cover_position, _progress)
	if _progress >= 1.0:
		finish_cover()


func finish_cover() -> void:
	_progress = 1.0
	position = cover_position
	stop()
	animation = &"default"
	offset = -FOOT


func follow_throw(progress: float) -> void:
	var times := catch_frame_ms.max(Vector4i.ONE)
	frame = 0 if progress * (times.x + times.y) < times.x else 1


func catch_ball() -> void:
	has_ball = true
	set_frame_and_progress(2, 0.0)
	play()


func reset_stance() -> void:
	stop()
	animation = &"ready"
	offset = STANCE_FEET - FOOT - READY_FEET
	_progress = 0.0
	position = _start
	has_ball = false
