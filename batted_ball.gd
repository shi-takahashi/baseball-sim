extends RefCounted

# 本塁を原点とする球場座標。描画フレームに依存せず10ms刻みで捕球を探す。
const STEP := 0.01

# 球場座標と秒を使う簡易放物線。表示上の高さへの変換は描画側で行う。
const CONTACT_HEIGHT := 14.0
const GRAVITY := 135.0

# 接地後は水平速度の一部を残してゴロと同じ減速を適用する。
const LANDING_RETENTION := 0.55

# 打球が届く高さにある間の、野手の到着遅れの最小値（秒）。
var air_delay := INF
var landing_time := 0.0
var caught_in_air := false
var _vertical_speed := 0.0
var caught := false
var duration: float
var fielder_target: Vector2
var move_duration: float
var _velocity: Vector2
var stop_time: float
var _roll_time: float


func _init(direction: Vector2, speed: float, deceleration: float,
		start: Vector2, move_speed: float, prepare_seconds: float,
		launch_deg := 0.0, reach_height := 16.0) -> void:
	var angle := deg_to_rad(launch_deg)
	_velocity = direction.normalized() * speed * cos(angle)
	if launch_deg > 0.0:
		_vertical_speed = speed * sin(angle)
		var root := sqrt(_vertical_speed * _vertical_speed + 2.0 * GRAVITY * CONTACT_HEIGHT)
		landing_time = (_vertical_speed + root) / GRAVITY
	_roll_time = _velocity.length() / deceleration
	if landing_time > 0.0:
		_roll_time *= LANDING_RETENTION
	stop_time = landing_time + _roll_time
	duration = stop_time
	var closest_gap := INF
	for i in range(1, ceili(stop_time / STEP) + 1):
		var t := minf(i * STEP, stop_time)
		var point := point_at(t)
		var distance := start.distance_to(point)
		var available := maxf(t - prepare_seconds, 0.0)
		var travel := distance / move_speed
		if height_at(t) > reach_height:
			continue
		if t < landing_time:
			air_delay = minf(air_delay, travel + prepare_seconds - t)
		# 接地時刻そのものはノーバウンド捕球に含めない。
		if travel + prepare_seconds <= t:
			caught_in_air = t < landing_time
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
	if t <= landing_time:
		return _velocity * t
	var roll := minf(t - landing_time, _roll_time)
	var retention := LANDING_RETENTION if landing_time > 0.0 else 1.0
	return _velocity * (landing_time + retention * roll * (1.0 - 0.5 * roll / _roll_time))


func height_at(seconds: float) -> float:
	if seconds >= landing_time:
		return 0.0
	return CONTACT_HEIGHT + seconds * (_vertical_speed - 0.5 * GRAVITY * seconds)


# 転がっている間に届かなかった外野手が、停止地点で拾う。
func plan_pickup(start: Vector2, speed: float, prepare: float) -> void:
	fielder_target = point_at(stop_time)
	move_duration = start.distance_to(fielder_target) / speed
	duration = maxf(stop_time, move_duration + prepare)
	caught = true
