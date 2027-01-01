extends RefCounted

const PlayInput = preload("res://play_input.gd")
const BattedBall = preload("res://batted_ball.gd")

# 同着時の優先順は旧試合画面と同じ。入力辞書の挿入順には依存しない。
const FIELDERS: Array[StringName] = [
	&"Shortstop", &"ThirdBaseman", &"SecondBaseman", &"FirstFielder",
	&"LeftFielder", &"CenterFielder", &"RightFielder",
]
const OUTFIELD: Array[StringName] = [&"LeftFielder", &"CenterFielder", &"RightFielder"]

var catcher: StringName = &""
var flight: BattedBall
var air_delay := INF
var pickup := false
# カバー担当の決定前に追球する野手。捕球者も含む。
var moves: Dictionary[StringName, BattedBall] = {}


func _init(play: PlayInput) -> void:
	var shot := play.shot
	var direction := Vector2.UP.rotated(deg_to_rad(-shot.x))
	var candidates: Dictionary[StringName, BattedBall] = {}
	for id in FIELDERS:
		var stats := play.fielders[id]
		# duration が候補ごとに短縮されるので、探索ごとに独立した軌道を作る。
		var plan := BattedBall.new(direction, shot.y, play.parameters.deceleration,
				stats.start, stats.move_speed, play.parameters.prepare, shot.z, stats.reach_height)
		candidates[id] = plan
		air_delay = minf(air_delay, plan.air_delay)
		if not plan.caught:
			continue
		if flight == null or plan.duration < flight.duration or (plan.caught_in_air
				and plan.duration == flight.duration and plan.move_duration < flight.move_duration):
			catcher = id
			flight = plan

	if flight == null:
		var full := candidates[&"Shortstop"]
		var stopped := full.point_at(full.stop_time)
		var nearest: StringName
		var best := INF
		for id in FIELDERS:
			var distance := play.fielders[id].start.distance_to(stopped)
			if distance < best:
				best = distance
				nearest = id
		if nearest in OUTFIELD:
			pickup = true
			for id in OUTFIELD:
				var stats := play.fielders[id]
				var plan := candidates[id]
				plan.plan_pickup(stats.start, stats.move_speed, play.parameters.prepare)
				if flight == null or plan.duration < flight.duration:
					catcher = id
					flight = plan
		else:
			flight = full

	var chase := catcher == &"" or (catcher in OUTFIELD and shot.z == 0.0)
	for id in FIELDERS:
		if id == catcher or (chase and id not in OUTFIELD and id != &"FirstFielder"
				and not candidates[id].caught):
			moves[id] = candidates[id]
