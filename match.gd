extends Control

signal cover_ready
signal defense_finished

enum FirstPlay { NORMAL, CARRY, PITCHER_COVER }

const SpritePitcher = preload("res://pitcher.gd")
const BaseRunner = preload("res://base_runner.gd")
const SpriteBatter = preload("res://batter.gd")
const Infielder = preload("res://infielder.gd")
const FirstBaseman = preload("res://first_baseman.gd")
const BattedBall = preload("res://batted_ball.gd")
const PitchBall = preload("res://ball.gd")

# インパクトからの時刻と実際の再生に使う移動時間をひとまとめにする。
class ThrowPlan:
	var base: int
	var cover: Infielder
	var target: Vector2
	var cover_time: float
	var travel: float
	var eta: float
	var first_play := FirstPlay.NORMAL
	var force := false

	func beats_force(runner_time: float) -> bool:
		return force and eta < runner_time


# 本塁を原点とした平面上の寸法。塁間は水平・垂直方向の成分で指定する。
const BASE_OFFSET := 128.0
const FIRST_BASE := Vector2(1, -1) * BASE_OFFSET
const SECOND_BASE := Vector2.UP * BASE_OFFSET * 2.0
const BASES: Array[Vector2] = [Vector2.ZERO, FIRST_BASE, SECOND_BASE,
		Vector2(-1, -1) * BASE_OFFSET, Vector2.ZERO]
const MOUND_DISTANCE := 122.0
const POLE_OFFSET := 460.0
const CENTER_DISTANCE := 800.0
const DEPTH_SCALE := 0.74
const DIRT := Color("#c58758")
const CHALK := Color("#fff9e6")

# センターからの角度（度、三塁側が正、一塁側が負）、初速、打ち出し角（度、0はゴロ）。
const CLOSE_SHOT := Vector3(13, 355, 12)
const TEST_SPEEDS := {"進塁比較（俊足）": 1.1, "進塁比較（鈍足）": 0.9}
const TEST_SHOTS := {
	"ショート正面のゴロ": Vector3(16, 240, 0),
	"サード正面のゴロ": Vector3(36, 240, 0),
	"三遊間（遊撃寄り）": Vector3(22, 220, 0),
	"三遊間（三塁寄り）": Vector3(28, 220, 0),
	"三遊間を抜ける強打": Vector3(25, 350, 0),
	"移動して捕球": Vector3(10, 220, 0),
	"抜けるゴロ": Vector3(5, 310, 0),
	"セカンド正面のゴロ": Vector3(-16, 240, 0),
	"二遊間（遊撃寄り）": Vector3(7, 220, 0),
	"二遊間（二塁寄り）": Vector3(-7, 220, 0),
	"二遊間を抜ける強打": Vector3(-4, 330, 0),
	"一・二塁間のゴロ": Vector3(-26, 265, 0),
	"一塁手・自ら踏む": Vector3(-32, 240, 0),
	"一塁手・投手へ送球": Vector3(-26.5, 275, 0),
	"二塁手・一塁へ送球": Vector3(-23, 230, 0),
	"ショート正面ライナー": Vector3(16, 320, 8),
	"野手間ライナー": Vector3(27, 345, 11),
	"ショート付近フライ": Vector3(12, 170, 55),
	"野手間フライ": Vector3(-4, 180, 60),
	"落下するフライ": Vector3(30, 142, 70),
	"高いフライ（遊撃定位置）": Vector3(15, 240, 73),
	"高いフライ（遊撃後退）": Vector3(10, 245, 72),
	"センター正面フライ": Vector3(0, 329, 69.2),
	"左中間フライ": Vector3(17, 325, 69.5),
	"ライト後方フライ": Vector3(-29, 338, 65.5),
	"センター前ヒット": Vector3(3, 340, 0),
	"レフト前ヒット": Vector3(29, 295, 16),
	"中前（進塁確認）": Vector3(2, 335, 0),
	"左中間を抜ける打球": Vector3(14, 365, 12),
	"右中間を抜ける打球": Vector3(-16, 365, 12),
	"進塁判断の境界": CLOSE_SHOT,
	"進塁比較（俊足）": CLOSE_SHOT,
	"進塁比較（鈍足）": CLOSE_SHOT,
}

# 初期塁と打球条件のみを指定する。
const RUNNER_TESTS := {
	"一塁・内野ゴロ": [1, Vector3(16, 240, 0)],
	"一塁・センター前": [1, Vector3(3, 340, 0)],
	"一塁・右中間": [1, Vector3(-14, 348, 12)],
	"二塁・センター前": [2, Vector3(3, 340, 0)],
	"二塁・左中間": [2, Vector3(14, 348, 12)],
	"一塁・中飛": [1, Vector3(0, 329, 69.2)],
	"一塁・左中間フライ": [1, Vector3(14, 275, 32)],
	"一塁・高い左中間Ａ": [1, Vector3(15, 274, 53)],
	"一塁・高い左中間Ｂ": [1, Vector3(15, 284, 53)],
	"一塁・左中間ライナー": [1, Vector3(14, 348, 12)],
	"送球・無走者の遊ゴロ": [0, Vector3(16, 240, 0)],
	"送球・一塁の遊ゴロ": [1, Vector3(16, 240, 0)],
	"送球・一塁の二ゴロ": [1, Vector3(-16, 240, 0)],
	"送球・一塁で中前打": [1, Vector3(3, 340, 0)],
	"送球・二塁で左前打": [2, Vector3(29, 295, 16)],
	"送球・一塁の緩いゴロ": [1, Vector3(-16, 174, 0)],
}

@export_range(1.0, 64.0, 0.5, "or_greater") var batter_height := 28.0
## 本塁を原点とした球場座標での両足の中点。
@export var batter_feet := Vector2(-18, -2)

## 打撃終了から一塁到達までの秒数。
@export_range(0.1, 10.0, 0.1, "or_greater") var run_seconds := 3.0
## 二塁への返球より何秒早く着ければ進塁するか。
@export_range(0.0, 2.0, 0.05) var advance_margin := 0.25
## 一塁側ファウルラインの中心からファウルゾーン側への距離（表示px）。
@export_range(0.0, 10.0, 0.5) var foul_offset_px := 3.0

## 投手がマウンドから一塁へ走る速度（球場座標 / 秒）。
@export_range(1.0, 300.0, 1.0) var pitcher_cover_speed := 75.0

var _throw: ThrowPlan
var _defense_done := false
var _covered := false
var field_transform: Transform2D
var _air_delay := INF
var _advance := false
var _leg_seconds: float
var _run: Tween
var _run_progress := 0.0
var _catcher: Infielder

@onready var pitcher: SpritePitcher = $Pitcher
@onready var plate_cover: Infielder = $Catcher
@onready var lead: BaseRunner = $BaseRunner
@onready var batter: SpriteBatter = $Batter
@onready var first_fielder: Infielder = $FirstFielder
@onready var outfielders: Array[Infielder] = [$LeftFielder, $CenterFielder, $RightFielder]
@onready var fielders: Array[Infielder] = [
	$Shortstop, $ThirdBaseman, $SecondBaseman, first_fielder,
	$LeftFielder, $CenterFielder, $RightFielder
]
@onready var pitcher_cover: FirstBaseman = $PitcherCover
@onready var first_baseman: FirstBaseman = $FirstBaseman
@onready var _receiver: FirstBaseman = first_baseman
@onready var result: Label = $Result
@onready var ball: PitchBall = $Ball
@onready var shot_select: OptionButton = $ShotSelect
@onready var pitch_button: Button = $PitchButton


func _ready() -> void:
	for label in TEST_SHOTS:
		shot_select.add_item(label)
	for label in RUNNER_TESTS:
		shot_select.add_item(label)
	shot_select.item_selected.connect(_place_runner)
	ball.batted_ball_advanced.connect(_follow_ball)
	pitcher.released.connect(ball.launch)
	ball.advanced.connect(batter.follow_pitch)
	ball.contact_reached.connect(batter.impact)
	for fielder in fielders:
		ball.batted_ball_advanced.connect(fielder.approach)
		fielder.throw_released.connect(ball.start_throw)
	ball.contact_reached.connect(_start_cover)
	ball.batted_ball_stopped.connect(_on_batted_ball_stopped)
	ball.throw_advanced.connect(func(t: float) -> void:
		if _throw.base == 1:
			_receiver.follow_throw(t)
	)
	ball.throw_arrived.connect(_on_throw_arrived)
	resized.connect(_update_layout)
	_update_layout()


func _place_runner(index: int) -> void:
	var label := shot_select.get_item_text(index)
	var base: int = RUNNER_TESTS[label][0] if RUNNER_TESTS.has(label) else 0
	lead.place(base, BASES)
	plate_cover.visible = base == 2
	lead.scale = Vector2.ONE * (batter_height / SpriteBatter.RUN_HEIGHT)


func _follow_ball(elapsed: float, _duration: float) -> void:
	if lead.visible:
		lead.follow_ball(elapsed)


func _plan_batted_ball(shot: Vector3) -> void:
	first_fielder.starting_position = first_baseman.starting_position
	var direction := Vector2.UP.rotated(deg_to_rad(-shot.x))
	var earliest := INF
	_catcher = null
	_air_delay = INF
	for fielder in fielders:
		fielder.plan = BattedBall.new(direction, shot.y, ball.deceleration,
				fielder.starting_position, fielder.move_speed, fielder.prepare_ms / 1000.0,
				shot.z, fielder.reach_height)
		_air_delay = minf(_air_delay, fielder.plan.air_delay)
		if not fielder.plan.caught:
			continue
		# 同時に捕れるフライは、移動時間が短い野手を優先する。
		if fielder.plan.duration < earliest or (fielder.plan.caught_in_air
				and fielder.plan.duration == earliest
				and fielder.plan.move_duration < _catcher.plan.move_duration):
			earliest = fielder.plan.duration
			_catcher = fielder

	if _catcher == null:
		var stopped := fielders[0].plan.point_at(fielders[0].plan.stop_time)
		var nearest: Infielder
		var best := INF
		for fielder in fielders:
			var distance := fielder.starting_position.distance_to(stopped)
			if distance < best:
				best = distance
				nearest = fielder
		if nearest in outfielders:
			for fielder in outfielders:
				fielder.plan.plan_pickup(fielder.starting_position, fielder.move_speed,
						fielder.prepare_ms / 1000.0)
				if fielder.plan.duration < earliest:
					earliest = fielder.plan.duration
					_catcher = fielder

	ball.flight = _catcher.plan if _catcher != null else $Shortstop.plan
	for fielder in fielders:
		if fielder == _catcher:
			continue
		# 内野を抜けるゴロでは、届かない内野手も従来どおり通過地点まで追う。
		var chase := _catcher == null or (_catcher in outfielders and shot.z == 0.0)
		if not chase or fielder in outfielders or fielder == first_fielder or fielder.plan.caught:
			fielder.plan = null


func _candidate(base: int) -> ThrowPlan:
	var option := ThrowPlan.new()
	option.base = base
	option.force = base == 1 or (base == 2 and lead.visible and lead.start_base == 1)
	var point := ball.flight.fielder_target
	var ready := ball.flight.duration + _seconds(_catcher.catch_frame_ms)
	match base:
		1:
			option.target = FIRST_BASE + first_baseman.cover_offset
			option.cover_time = first_baseman.starting_position.distance_to(option.target) / first_fielder.move_speed
			if _catcher == first_fielder:
				option.first_play = FirstPlay.PITCHER_COVER
				option.cover_time = (Vector2.UP * MOUND_DISTANCE).distance_to(option.target) / pitcher_cover_speed
		2:
			# 打球と逆側の二遊間の選手がベースの縁に入る。
			option.cover = $SecondBaseman if point.x <= 0.0 else $Shortstop
			if option.cover == _catcher:
				option.cover = $Shortstop if _catcher == $SecondBaseman else $SecondBaseman
			option.target = SECOND_BASE + Vector2(-6 if point.x <= 0.0 else 6, -3)
		3:
			option.cover = $ThirdBaseman if _catcher != $ThirdBaseman else $Shortstop
			option.target = BASES[3] + Vector2(-6, -4)
		4:
			option.cover = plate_cover
			option.target = Vector2(-7, 5)
	if option.cover != null:
		var fielder := option.cover
		option.cover_time = fielder.starting_position.distance_to(option.target) / fielder.move_speed
	var distance := point.distance_to(option.target)
	option.travel = distance / _catcher.return_speed
	option.eta = maxf(ready, option.cover_time) + _seconds(_catcher.windup_ms) + option.travel
	if option.first_play == FirstPlay.PITCHER_COVER and ready + distance / _catcher.move_speed <= option.eta:
		option.first_play = FirstPlay.CARRY
		option.travel = distance / _catcher.move_speed
		option.cover_time = 0.0
		option.eta = ready + option.travel
	return option


func _plan_play(speed: float) -> void:
	_leg_seconds = run_seconds / speed
	_advance = false
	_covered = false
	_defense_done = false
	_receiver = first_baseman
	_throw = null
	var outfield := _catcher in outfielders and not ball.flight.caught_in_air
	var extra: ThrowPlan
	if lead.visible:
		if outfield:
			extra = _candidate(lead.start_base + 2)
		lead.plan(run_seconds, ball.flight.landing_time, _air_delay,
				extra.eta if extra != null else 0.0, advance_margin)
	if _catcher == null or ball.flight.caught_in_air:
		return

	# 各塁への直送を仮定して進塁を予測し、同じ候補から送球先を一度だけ選ぶ。
	var first := _candidate(1)
	var second := _candidate(2)
	var batter_first := batter.swing_remaining_seconds() + _leg_seconds
	var batter_second := batter_first + _leg_seconds
	var lead_next := lead.arrival_seconds
	if lead.visible and lead.destination == lead.start_base + 2:
		lead_next -= run_seconds / lead.speed_factor
	if outfield:
		_advance = batter_second + advance_margin <= second.eta
		if lead.visible:
			_advance = _advance and lead.destination > 2 and batter_second > lead_next + advance_margin

	# フォースアウトは先行走者を優先。同時ならセーフ。
	if second.beats_force(lead_next):
		# 二塁でフォースアウトになる走者は三塁へ走り続けない。
		lead.destination = 2
		lead.arrival_seconds = lead_next
		_advance = false
		_throw = second
	elif first.beats_force(batter_first) or not outfield:
		_advance = false
		_throw = first
	elif extra != null and lead.destination < extra.base:
		# 先行走者が自重した塁への返球で追加進塁を抑える。
		_throw = extra
	else:
		_throw = second
	if _throw.cover != null:
		_throw.cover.plan = null
	if _throw.first_play == FirstPlay.PITCHER_COVER:
		_receiver = pitcher_cover


func _seconds(times: Vector3i) -> float:
	return (times.x + times.y + times.z) / 1000.0


func _start_cover() -> void:
	if _catcher == first_fielder:
		first_baseman.hide()
		first_fielder.show()
	if _throw == null or _throw.first_play == FirstPlay.CARRY:
		return
	if _throw.cover != null:
		await _throw.cover.cover_base(_throw.cover_time)
	else:
		if _throw.first_play == FirstPlay.PITCHER_COVER:
			pitcher.hide()
			pitcher_cover.show()
		await _receiver.cover_base(_throw.cover_time)
	_covered = true
	cover_ready.emit()


func _on_pitch_button_pressed() -> void:
	pitch_button.disabled = true
	shot_select.disabled = true
	var label := shot_select.get_item_text(shot_select.selected)
	_place_runner(shot_select.selected)
	_plan_batted_ball(RUNNER_TESTS[label][1] if RUNNER_TESTS.has(label) else TEST_SHOTS[label])
	_plan_play(batter.speed_factor * float(TEST_SPEEDS.get(label, 1.0)))
	batter.destination = 2 if _advance else 1
	batter.arrival_seconds = batter.swing_remaining_seconds() + _leg_seconds * batter.destination
	_update_layout()
	pitcher.play()
	await batter.animation_finished
	if not (ball.flight.caught_in_air and _catcher != null and _catcher.has_ball):
		_start_runner()
	if ball.flight.caught_in_air:
		if ball.is_processing():
			await ball.batted_ball_stopped
		if _catcher.is_playing():
			await _catcher.animation_finished
		batter.run_state = SpriteBatter.RunState.OUT
		batter.arrival_seconds = -1.0
		result.text = "アウト"
	else:
		await _finish_grounder()
	if lead.visible:
		if batter.run_state == SpriteBatter.RunState.OUT:
			batter.hide()
		if lead.run_state not in [SpriteBatter.RunState.SAFE, SpriteBatter.RunState.SCORED, SpriteBatter.RunState.OUT]:
			await lead.settled
		var note: String = ["", "", "二塁へ", "三塁へ", "1点"][lead.destination]
		if lead.destination == lead.start_base:
			note = "帰塁"
		if lead.run_state == SpriteBatter.RunState.OUT:
			lead.hide()
		else:
			result.text += "・" + note
	result.show()
	await get_tree().create_timer(2.0).timeout
	result.hide()
	ball.hide()
	shot_select.disabled = false
	first_fielder.hide()
	pitcher_cover.hide()
	pitcher_cover.reset_stance()
	pitcher.show()
	first_baseman.show()
	first_baseman.reset_stance()
	for fielder in fielders:
		fielder.reset_stance()
	_catcher = null
	_throw = null
	plate_cover.reset_stance()
	_run = null
	_advance = false
	batter.show()
	batter.reset_stance()
	_place_runner(shot_select.selected)
	batter.scale = Vector2.ONE * (batter_height / SpriteBatter.STANDING_HEIGHT)
	_set_run_progress(0.0)
	pitcher.stop()
	pitch_button.disabled = false


func _start_runner() -> void:
	batter.run_state = SpriteBatter.RunState.RUNNING
	batter.start_running()
	batter.scale = Vector2.ONE * (batter_height / SpriteBatter.RUN_HEIGHT)
	_set_run_progress(0.0)
	_run = create_tween()
	var legs := 2.0 if _advance else 1.0
	_run.tween_method(_set_run_progress, 0.0, legs, _leg_seconds * legs)
	_run.finished.connect(batter.pause)


func _finish_grounder() -> void:
	await _run.finished
	batter.run_state = SpriteBatter.RunState.SAFE
	if pitcher.is_playing():
		await pitcher.animation_finished
	if _throw == null:
		if ball.is_processing():
			await ball.batted_ball_stopped
		result.text = "落下" if ball.flight.landing_time > 0.0 else "内野を抜けた"
		return
	if not _defense_done:
		await defense_finished
	if _receiver.is_playing():
		await _receiver.animation_finished
	if _catcher.is_playing():
		await _catcher.animation_finished

	# 実際の捕球完了を待ち、判定には描画フレームに依存しないプレー内時刻を使う。
	if _throw.base == 1:
		if _covered and _throw.beats_force(batter.arrival_seconds):
			batter.run_state = SpriteBatter.RunState.OUT
		result.text = "アウト" if batter.run_state == SpriteBatter.RunState.OUT else "セーフ"
	elif _covered and lead.destination == 2 and _throw.beats_force(lead.arrival_seconds):
		if lead.run_state != SpriteBatter.RunState.SAFE:
			await lead.settled
		lead.run_state = SpriteBatter.RunState.OUT
		result.text = "二塁アウト・打者セーフ"
	else:
		result.text = "二塁打" if _advance else "単打"


func _on_batted_ball_stopped() -> void:
	if lead.visible:
		if ball.flight.caught_in_air:
			lead.return_to_base(ball.flight.duration)
		else:
			lead.follow_ball(ball.flight.duration)
	if not ball.flight.caught:
		for fielder in fielders:
			fielder.approach(ball.flight.duration, ball.flight.duration)
		return
	_catcher.catch_ball()
	ball.hide()
	if ball.flight.caught_in_air:
		if _run != null and _run.is_running():
			_run.kill()
			batter.pause()
		return
	await _catcher.animation_finished
	if _throw.first_play == FirstPlay.CARRY:
		await first_fielder.carry_to_base(_throw.travel)
		_covered = true
		_finish_defense()
		return
	if not _covered:
		await cover_ready
	if _throw.cover != null:
		_throw.cover.face_return(_catcher.position.x < _throw.cover.position.x)
	_catcher.throw_ball(_throw.target.x < ball.flight.fielder_target.x)


func _on_throw_arrived() -> void:
	ball.hide()
	if _throw.cover != null:
		_throw.cover.receive_return()
	else:
		_receiver.catch_ball()
	_finish_defense()


func _finish_defense() -> void:
	_defense_done = true
	defense_finished.emit()


func _on_back_button_pressed() -> void:
	get_tree().change_scene_to_file("res://title.tscn")


func _set_run_progress(progress: float) -> void:
	if _advance and progress >= 1.0 and _run_progress < 1.0:
		batter.face_left(true)
	_run_progress = progress
	var start := field_transform * batter_feet
	var first := field_transform * FIRST_BASE
	if _advance and progress >= 1.0:
		var t := progress - 1.0
		var point := FIRST_BASE.lerp(SECOND_BASE, t)
		# 一塁を通る瞬間の接線を二塁方向へのカーブと揃える。
		point.x += BASE_OFFSET * t * pow(maxf(1.0 - t / 0.25, 0.0), 2)
		batter.position = field_transform * point
		return
	# 俯瞰表示の縦方向の縮小を反映した後で、ラインに垂直な距離を測る。
	var direction := field_transform.origin.direction_to(first)
	var outward := Vector2(-direction.y, direction.x)
	var start_offset := (start - field_transform.origin).dot(outward)
	var projected_start := start - outward * start_offset

	# 合流時に横方向の速度をゼロにし、一塁直前でベース中央へ戻す。
	var approach := minf(progress / 0.25, 1.0)
	var offset_px := lerpf(start_offset, foul_offset_px, approach * (2.0 - approach))
	offset_px *= 1.0 - smoothstep(0.85, 1.0, progress)
	batter.position = projected_start.lerp(first, progress) + outward * offset_px
	if _advance and progress > 0.75:
		var remaining := 1.0 - progress
		batter.position.x += (first.x - projected_start.x) * remaining * pow(1.0 - remaining / 0.25, 2)


func _update_layout() -> void:
	var width := 2.0 * (POLE_OFFSET + 64.0)
	var height := (CENTER_DISTANCE + 100.0) * DEPTH_SCALE
	var zoom := minf(size.x / width, size.y / height)
	var home := size * 0.5 + Vector2.DOWN * (CENTER_DISTANCE * 0.5 - 30.0) * DEPTH_SCALE * zoom
	field_transform = Transform2D(0.0, Vector2(zoom, zoom * DEPTH_SCALE), 0.0, home)
	lead.set_layout(field_transform)
	pitcher.position = field_transform * (Vector2.UP * MOUND_DISTANCE)
	_set_run_progress(_run_progress)
	var hand := pitcher.transform * (pitcher.release_point + pitcher.offset)
	var stance_scale := batter_height / SpriteBatter.STANDING_HEIGHT
	if batter.animation == &"default":
		batter.scale = Vector2.ONE * stance_scale
	var hand_offset := (batter.contact_point - SpriteBatter.FEET) * stance_scale
	var contact := field_transform * batter_feet + hand_offset
	for fielder in fielders:
		var covering := _throw != null and fielder == _throw.cover
		fielder.set_layout(field_transform, _throw.target if covering else Vector2.ZERO)
	plate_cover.set_layout(field_transform, _throw.target if _throw != null and _throw.base == 4 else Vector2.ZERO)
	first_baseman.set_layout(field_transform, FIRST_BASE)
	first_fielder.set_carry_target(first_baseman.cover_position)
	pitcher_cover.starting_position = Vector2.UP * MOUND_DISTANCE
	pitcher_cover.cover_offset = first_baseman.cover_offset
	pitcher_cover.set_layout(field_transform, FIRST_BASE)
	# 捕球できない場合も同じ素材のグラブ基準で軌道を描画する。
	var reference: Infielder = _catcher if _catcher != null else $Shortstop
	var glove_offset := reference.glove_offset()
	if _throw != null and _throw.first_play != FirstPlay.CARRY:
		var foot := _receiver.cover_position
		var glove := foot + (_receiver.glove_point - FirstBaseman.FOOT) * _receiver.scale
		var feet := _catcher.catch_position
		var hand_delta := (_catcher.release_point - Infielder.FEET) * _catcher.scale
		if _throw.cover != null:
			foot = _throw.cover.catch_position
			glove = foot + _throw.cover.receive_offset(feet.x < foot.x)
		if foot.x < feet.x:
			hand_delta.x *= -1.0
		ball.set_throw_path(feet + hand_delta, glove, feet.y, foot.y, _throw.travel)
	ball.set_path_points(hand, contact, field_transform, glove_offset)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#102f37"))
	draw_set_transform_matrix(field_transform)
	_draw_outfield()
	_draw_infield()


func _draw_outfield() -> void:
	# 両翼と中堅を放物線で結ぶ。
	var fence := PackedVector2Array()
	for i in range(-40, 41):
		var t := i / 40.0
		var depth := lerpf(CENTER_DISTANCE, POLE_OFFSET, t * t)
		fence.append(Vector2(POLE_OFFSET * t, -depth))

	var turf := fence.duplicate()
	turf.append_array(PackedVector2Array([
		fence[-1] + Vector2(36, 26), Vector2(46, 46),
		Vector2(-46, 46), fence[0] + Vector2(-36, 26)
	]))
	draw_colored_polygon(turf, Color("#247555"))
	# フェンスに沿うウォーニングゾーンと芝の刈り分け。
	for band in range(10, 0, -1):
		var edge := PackedVector2Array([Vector2.ZERO])
		for point in fence:
			edge.append(point * (band / 10.0))
		draw_colored_polygon(edge, Color("#328f59") if band % 2 else Color("#389960"))
	draw_polyline(fence, Color("#ad704d"), 34.0, true)
	draw_polyline(fence, Color("#f1c965"), 5.0, true)


func _draw_infield() -> void:
	var mound := Vector2.UP * MOUND_DISTANCE
	var dirt := PackedVector2Array([Vector2(-22, 22)])
	for i in range(49):
		dirt.append(mound + Vector2.from_angle(PI + PI * i / 48.0) * (BASE_OFFSET + 44.0))
	dirt.append(Vector2(22, 22))
	draw_colored_polygon(dirt, DIRT)
	draw_circle(Vector2.ZERO, 36.0, DIRT)

	var center := Vector2.UP * BASE_OFFSET
	_draw_diamond(center, BASE_OFFSET - 30.0, Color("#328f59"))
	draw_circle(mound, 23.0, DIRT)
	draw_rect(Rect2(mound - Vector2(8, 2), Vector2(16, 4)), CHALK)

	for side in [-1, 1]:
		var line := Vector2(side, -1)
		draw_line(Vector2.ZERO, line * POLE_OFFSET, CHALK, 3.0, true)
		_draw_diamond(line * BASE_OFFSET, 11.0, CHALK)
		draw_rect(Rect2(Vector2(side * 18 - 6, -16), Vector2(12, 28)), CHALK, false, 1.5)
	_draw_diamond(center * 2.0, 11.0, CHALK)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-8, -11), Vector2(8, -11), Vector2(8, -4), Vector2(0, 4), Vector2(-8, -4)
	]), CHALK)


func _draw_diamond(pos: Vector2, radius: float, color: Color) -> void:
	var corners := PackedVector2Array()
	for direction in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
		corners.append(pos + direction * radius)
	draw_colored_polygon(corners, color)
