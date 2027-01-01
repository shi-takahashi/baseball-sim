extends AnimatedSprite2D

enum RunState { WAITING, LEADING, RUNNING, RETURNING, SAFE, OUT, SCORED }

var destination := 0
var arrival_seconds := 0.0
var run_state := RunState.WAITING

const FRAME_MS := [80, 120, 100, 80, 70, 80, 100, 350]
const IMPACT_FRAME := 5
# 構えの両足の中点とヘルメット上端から靴底までの高さ。全コマ共通。
const FEET := Vector2(209, 398)
const STANDING_HEIGHT := 402.0 - 102.0

# 接地時の頭頂と靴底を基準にし、空中のコマも同じ倍率・原点で表示する。
const RUN_FEET := Vector2(210, 401)
const RUN_HEIGHT := 360.0

## 基準走力に対する倍率。大きいほど塁間の所要時間が短くなる。
@export_range(0.5, 1.5, 0.05) var speed_factor := 1.0
@export_range(1, 1000, 1, "or_greater") var run_frame_ms := 100

## 6コマ目のバット上の到達点（元画像のピクセル座標）。
@export var contact_point := Vector2(375, 238)

var _windup_ms := 0


func _ready() -> void:
	centered = false
	offset = -FEET
	sprite_frames = SpriteFrames.new()
	sprite_frames.set_animation_loop(&"default", false)
	sprite_frames.set_animation_speed(&"default", 1000.0)
	for i in range(FRAME_MS.size()):
		var texture: Texture2D = load("res://assets/sprites/batter_swing/swing_%02d.png" % (i + 1))
		sprite_frames.add_frame(&"default", texture, FRAME_MS[i])
		if i < IMPACT_FRAME:
			_windup_ms += FRAME_MS[i]
	sprite_frames.add_animation(&"run")
	sprite_frames.set_animation_loop(&"run", true)
	for i in range(1, 7):
		var texture: Texture2D = load("res://assets/sprites/runner/run_%02d.png" % i)
		sprite_frames.add_frame(&"run", texture)
	stop()


# 到達まではボールと同じ進行率でコマを選び、別々の時計によるずれを防ぐ。
func follow_pitch(progress: float) -> void:
	var elapsed := snappedf(progress * _windup_ms, 0.001)
	for i in range(IMPACT_FRAME):
		if elapsed < FRAME_MS[i]:
			set_frame_and_progress(i, elapsed / FRAME_MS[i])
			return
		elapsed -= FRAME_MS[i]


func impact() -> void:
	set_frame_and_progress(IMPACT_FRAME, 0.0)
	play()


func swing_remaining_seconds() -> float:
	var ms := 0
	for i in range(IMPACT_FRAME, FRAME_MS.size()):
		ms += FRAME_MS[i]
	return ms / 1000.0


func face_left(left: bool) -> void:
	flip_h = left
	offset.x = RUN_FEET.x - sprite_frames.get_frame_texture(&"run", 0).get_width() if left else -RUN_FEET.x


func start_running() -> void:
	sprite_frames.set_animation_speed(&"run", 1000.0 / run_frame_ms)
	offset = -RUN_FEET
	play(&"run")


func reset_stance() -> void:
	destination = 0
	arrival_seconds = 0.0
	run_state = RunState.WAITING
	flip_h = false
	stop()
	animation = &"default"
	offset = -FEET
