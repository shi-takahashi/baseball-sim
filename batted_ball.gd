extends RefCounted

# 本塁を原点とする球場座標。描画フレームに依存せず10ms刻みで捕球を探す。
const STEP := 0.01

# 球場座標と秒を使う簡易放物線。表示上の高さへの変換は描画側で行う。
const CONTACT_HEIGHT := 14.0
const GRAVITY := 135.0

var airborne := false
var _vertical_speed := 0.0
var caught := false
var duration: float
var fielder_target: Vector2
var move_duration: float
var _velocity: Vector2
var _stop_time: float


func _init(direction: Vector2, speed: float, deceleration: float,
		start: Vector2, move_speed: float, prepare_seconds: float,
		launch_deg := 0.0, reach_height := 16.0) -> void:
	airborne = launch_deg > 0.0
	var angle := deg_to_rad(launch_deg)
	_velocity = direction.normalized() * speed * cos(angle)
	if airborne:
		_vertical_speed = speed * sin(angle)
		var root := sqrt(_vertical_speed * _vertical_speed + 2.0 * GRAVITY * CONTACT_HEIGHT)
		_stop_time = (_vertical_speed + root) / GRAVITY
	else:
		_stop_time = speed / deceleration
	duration = _stop_time
	var closest_gap := INF
	for i in range(1, ceili(_stop_time / STEP) + 1):
		var t := minf(i * STEP, _stop_time)
		var point := point_at(t)
		var distance := start.distance_to(point)
		var available := maxf(t - prepare_seconds, 0.0)
		var travel := distance / move_speed
		if airborne and height_at(t) > reach_height:
			continue
		# 接地時刻そのものはノーバウンド捕球に含めない。
		if travel + prepare_seconds <= t and (not airborne or t < _stop_time):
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
	if airborne:
		return _velocity * t
	return _velocity * (t * (1.0 - 0.5 * t / _stop_time))


func height_at(seconds: float) -> float:
	if not airborne or seconds >= _stop_time:
		return 0.0
	return CONTACT_HEIGHT + seconds * (_vertical_speed - 0.5 * GRAVITY * seconds)
