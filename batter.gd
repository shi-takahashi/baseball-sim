extends AnimatedSprite2D

const FRAME_MS := [80, 120, 100, 80, 70, 80, 100, 350]
const IMPACT_FRAME := 5
# 構えの両足の中点とヘルメット上端から靴底までの高さ。全コマ共通。
const FEET := Vector2(209, 398)
const STANDING_HEIGHT := 402.0 - 102.0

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
