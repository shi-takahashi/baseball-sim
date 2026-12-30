extends AnimatedSprite2D

signal released

# pitch_01.png から順に指定。全コマ共通の足元と構えの身長は元画像のピクセル単位。
const FRAME_MS := [700, 250, 150, 100, 80, 450]
const FEET := Vector2(256, 462)
const STANDING_HEIGHT := 408.0

@export var display_height := 28.0
# 5コマ目の手に描かれた白球の中心（元画像の座標）。
@export var release_point := Vector2(200, 277)


func _ready() -> void:
	centered = false
	offset = -FEET
	scale = Vector2.ONE * (display_height / STANDING_HEIGHT)
	sprite_frames = SpriteFrames.new()
	sprite_frames.set_animation_loop(&"default", false)
	# 1秒を基準に、各フレームの相対時間を秒で指定する。
	sprite_frames.set_animation_speed(&"default", 1.0)
	for i in range(FRAME_MS.size()):
		var texture: Texture2D = load("res://assets/sprites/pitcher_front_v2/pitch_%02d.png" % (i + 1))
		sprite_frames.add_frame(&"default", texture, FRAME_MS[i] / 1000.0)
	stop()
	frame_changed.connect(_on_frame_changed)


func _on_frame_changed() -> void:
	if frame == 4 and is_playing():
		released.emit()
