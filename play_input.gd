extends RefCounted

# 本塁原点の球場座標。画面の縮尺・画像上の足元やグラブ位置は含めない。
const BASE_OFFSET := 128.0
const FIRST_BASE := Vector2(1, -1) * BASE_OFFSET
const SECOND_BASE := Vector2.UP * BASE_OFFSET * 2.0
const BASES: Array[Vector2] = [Vector2.ZERO, FIRST_BASE, SECOND_BASE,
		Vector2(-1, -1) * BASE_OFFSET, Vector2.ZERO]
const MOUND_DISTANCE := 122.0
const SECOND_COVER_FROM_LEFT := Vector2(-6, -3)
const SECOND_COVER_FROM_RIGHT := Vector2(6, -3)
const THIRD_COVER := Vector2(-6, -4)
const HOME_COVER := Vector2(-7, 5)
const LEAD := 0.3


class Fielder:
	var start: Vector2
	var move_speed: float
	var throw_speed: float
	var reach_height: float

	func _init(position: Vector2, speed: float, arm: float, height: float) -> void:
		start = position
		move_speed = speed
		throw_speed = arm
		reach_height = height


class Parameters:
	# 単位は秒。画像のコマ時間を変更しても予測を変えない。
	var run_delay := 0.530
	var prepare := 0.160
	var after_catch := 0.480
	var transfer := 0.140
	var windup := 0.340
	var run_seconds := 3.0
	var advance_margin := 0.25
	var read_seconds := 0.45
	var quick_ball_seconds := 2.5
	var clear_gap_seconds := 0.5
	var deceleration := 90.0


# 方向（度）、初速（球場座標単位/秒）、打ち出し角（度）。
var shot: Vector3
var starting_outs: int
var start_base: int
var batter_speed: float
var lead_speed: float
var fielders: Dictionary[StringName, Fielder] = {}
var pitcher_cover_speed: float
var first_cover_offset: Vector2
var parameters := Parameters.new()
