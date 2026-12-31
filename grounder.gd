extends RefCounted

# 本塁を原点とする球場座標。描画フレームに依存せず10ms刻みで捕球を探す。
const STEP := 0.01

var caught := false
var duration: float
var fielder_target: Vector2
var move_duration: float
var _velocity: Vector2
var _stop_time: float


func _init(direction: Vector2, speed: float, deceleration: float,
		start: Vector2, move_speed: float, prepare_seconds: float) -> void:
	_velocity = direction.normalized() * speed
	_stop_time = speed / deceleration
	duration = _stop_time
	var closest_gap := INF
	for i in range(1, ceili(_stop_time / STEP) + 1):
		var t := minf(i * STEP, _stop_time)
		var point := point_at(t)
		var distance := start.distance_to(point)
		var available := maxf(t - prepare_seconds, 0.0)
		var travel := distance / move_speed
		if travel + prepare_seconds <= t:
			caught = true
			duration = t
			fielder_target = point
			move_duration = travel
			return

		# 到達不能なら、準備時間を確保して最も近づける時刻と位置を残す。
		# 通過後の軌道上の点まで走り続けない。
		var reach := move_speed * available
		var gap := distance - reach
		if gap < closest_gap:
			closest_gap = gap
			fielder_target = start.move_toward(point, reach)
			move_duration = minf(available, travel)


func point_at(seconds: float) -> Vector2:
	# 等減速運動。捕球時にはまだ速度が残っていてよい。
	var t := minf(seconds, duration)
	return _velocity * (t * (1.0 - 0.5 * t / _stop_time))
