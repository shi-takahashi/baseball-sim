extends RefCounted

const Infielder = preload("res://infielder.gd")
const First = preload("res://first_baseman.gd")
const Batter = preload("res://batter.gd")


# コマの相対時間を指定区間に配分する。区間外では最後のコマを保持する。
static func pose(sprite: AnimatedSprite2D, clip: StringName, first: int, count: int,
		progress: float) -> void:
	var frames := sprite.sprite_frames
	var total := 0.0
	for i in range(first, first + count):
		total += frames.get_frame_duration(clip, i)
	var remaining := progress * total
	sprite.animation = clip
	for i in range(first, first + count):
		remaining -= frames.get_frame_duration(clip, i)
		if remaining < 0 or i == first + count - 1:
			sprite.frame = i
			return


static func run(sprite: Batter, seconds: float) -> void:
	if sprite.animation != &"run":
		sprite.animation = &"run"
		sprite.offset = -Batter.RUN_FEET
	sprite.frame = floori(seconds * 1000 / sprite.run_frame_ms) % 6


static func move(player: Infielder, left: bool, elapsed: float) -> void:
	player._face_left(left)
	var period := 0.0
	for i in 3:
		period += player.sprite_frames.get_frame_duration(&"carry", i)
	pose(player, &"carry", 0, 3, fposmod(elapsed * 1000 / period, 1.0))


static func first_cover(player: First, progress: float, seconds: float) -> void:
	player._move_to_base(progress)
	if progress < 1.0:
		player.offset = First.STANCE_FEET - First.FOOT - First.MOVE_FEET
		player.animation = &"cover"
		player.frame = floori(seconds * 10) % 3
	else:
		player.offset = -First.FOOT
		player.animation = &"default"
		player.frame = 0
