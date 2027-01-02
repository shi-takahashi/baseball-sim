extends Control

signal defense_finished

const DefensePlan = preload("res://defense_plan.gd")
const FirstPlay = DefensePlan.FirstPlay

const SpritePitcher = preload("res://pitcher.gd")
const BaseRunner = preload("res://base_runner.gd")
const SpriteBatter = preload("res://batter.gd")
const Infielder = preload("res://infielder.gd")
const FirstBaseman = preload("res://first_baseman.gd")
const RunningPlan = preload("res://running_plan.gd")
const FieldingPlan = preload("res://fielding_plan.gd")
const PitchBall = preload("res://ball.gd")

# シグナル、表示ノード、再生中の完了状態は計算結果に書き込まない。
class ThrowPlayback:
	signal cover_ready

	var data: DefensePlan.Throw
	var covered := false
	var sender: Infielder
	var cover: Infielder


const PlayInput = preload("res://play_input.gd")
const BASE_OFFSET := PlayInput.BASE_OFFSET
const FIRST_BASE := PlayInput.FIRST_BASE
const SECOND_BASE := PlayInput.SECOND_BASE
const BASES := PlayInput.BASES
const MOUND_DISTANCE := PlayInput.MOUND_DISTANCE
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
	"連続守備・遊ゴロ": [1, Vector3(16, 320, 0)],
	"連続守備・二ゴロ": [1, Vector3(-16, 320, 0)],
	"連続守備・三ゴロ": [1, Vector3(32, 380, 0)],
	"連続守備・一ゴロ": [1, Vector3(-32, 380, 0)],
	"連続守備・緩い遊ゴロ": [1, Vector3(16, 215, 0)],
	"連続守備・緩い二ゴロ": [1, Vector3(-16, 175, 0)],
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

## 各テスト開始時のアウト数。プレーごとにリセットする。
@export_range(0, 2) var starting_outs := 0

var _outs: int
var _throw: ThrowPlayback
var _next_throw: ThrowPlayback
var _active: ThrowPlayback
var _defense_done := false
var field_transform: Transform2D
var _defense: DefensePlan
var _running: RunningPlan
var _advance := false
var _run: Tween
var _run_progress := 0.0
var _catcher: Infielder

@onready var pitcher: SpritePitcher = $Pitcher
@onready var plate_cover: Infielder = $Catcher
@onready var lead: BaseRunner = $BaseRunner
@onready var batter: SpriteBatter = $Batter
@onready var first_fielder: Infielder = $FirstFielder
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
		if _active.data.base == 1:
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


func build_play_input(label: String) -> PlayInput:
	var play := PlayInput.new()
	play.shot = RUNNER_TESTS[label][1] if RUNNER_TESTS.has(label) else TEST_SHOTS[label]
	play.start_base = RUNNER_TESTS[label][0] if RUNNER_TESTS.has(label) else 0
	play.starting_outs = starting_outs
	play.batter_speed = batter.speed_factor * float(TEST_SPEEDS.get(label, 1.0))
	play.lead_speed = lead.speed_factor if play.start_base > 0 else 0.0
	play.first_cover_offset = first_baseman.cover_offset
	play.pitcher_cover_speed = pitcher_cover_speed
	for player in fielders + [plate_cover]:
		var start: Vector2 = first_baseman.starting_position if player == first_fielder else player.starting_position
		play.fielders[player.name] = PlayInput.Fielder.new(start, player.move_speed,
				player.return_speed, player.reach_height)
	var params := play.parameters
	params.run_seconds = run_seconds
	params.advance_margin = advance_margin
	params.deceleration = ball.deceleration
	params.read_seconds = lead.read_seconds
	params.quick_ball_seconds = lead.quick_ball_seconds
	params.clear_gap_seconds = lead.clear_gap_seconds
	return play


func _playback(data: DefensePlan.Throw) -> ThrowPlayback:
	if data == null:
		return null
	var playback := ThrowPlayback.new()
	playback.data = data
	playback.sender = get_node(NodePath(data.sender)) as Infielder
	if data.base != 1:
		playback.cover = get_node(NodePath(data.receiver)) as Infielder
	elif data.first_play == FirstPlay.PITCHER_COVER:
		_receiver = pitcher_cover
	return playback


func _start_cover() -> void:
	if _catcher == first_fielder:
		first_baseman.hide()
		first_fielder.show()
	if _throw != null:
		_cover(_throw)
	if _next_throw != null:
		_cover(_next_throw)


func _cover(plan: ThrowPlayback) -> void:
	if plan.data.first_play == FirstPlay.CARRY:
		return
	if plan.cover != null:
		await plan.cover.cover_base(plan.data.cover_time)
	else:
		if plan.data.first_play == FirstPlay.PITCHER_COVER:
			pitcher.hide()
			pitcher_cover.show()
		await _receiver.cover_base(plan.data.cover_time)
	plan.covered = true
	plan.cover_ready.emit()


func _prepare_play(play: PlayInput) -> void:
	var field := FieldingPlan.new(play)
	_defense = DefensePlan.new(play, field)
	_running = _defense.running
	first_fielder.starting_position = play.fielders[first_fielder.name].start
	ball.flight = field.flight
	_catcher = null
	for fielder in fielders:
		fielder.plan = _defense.moves.get(fielder.name)
		if fielder.name == field.catcher:
			_catcher = fielder

	batter.destination = _running.batter.destination
	batter.arrival_seconds = _running.batter.arrival_s
	_advance = batter.destination == 2
	if _running.lead != null:
		lead.apply_plan(_running.lead)
	_outs = play.starting_outs
	_defense_done = false
	_receiver = first_baseman
	_throw = _playback(_defense.selected)
	_next_throw = _playback(_defense.relay)
	_active = _throw


func _on_pitch_button_pressed() -> void:
	pitch_button.disabled = true
	shot_select.disabled = true
	var label := shot_select.get_item_text(shot_select.selected)
	_place_runner(shot_select.selected)
	_prepare_play(build_play_input(label))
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
		_outs += 1
		batter.arrival_seconds = -1.0
		result.text = "アウト"
	else:
		await _finish_grounder()
	if _outs >= 3:
		result.text += "・チェンジ"
		if lead.visible:
			lead.stop_running(false)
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
	_next_throw = null
	_active = null
	plate_cover.reset_stance()
	_run = null
	_defense = null
	_running = null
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
	_run.tween_method(_set_run_progress, 0.0, legs, _running.batter.leg_s * legs)
	_run.finished.connect(batter.pause)


func _finish_grounder() -> void:
	if _throw == null:
		if ball.is_processing():
			await ball.batted_ball_stopped
	elif not _defense_done:
		await defense_finished
	if _run.is_running():
		await _run.finished
	if batter.run_state == SpriteBatter.RunState.RUNNING and _outs < 3:
		batter.run_state = SpriteBatter.RunState.SAFE
	if pitcher.is_playing():
		await pitcher.animation_finished
	if _throw == null:
		result.text = "落下" if ball.flight.landing_time > 0.0 else "内野を抜けた"
		return
	if _receiver.is_playing():
		await _receiver.animation_finished
	if _active.sender.is_playing():
		await _active.sender.animation_finished
	if lead.run_state == SpriteBatter.RunState.OUT:
		if batter.run_state == SpriteBatter.RunState.OUT:
			result.text = "併殺"
		else:
			result.text = "二塁アウト" if _outs == 3 else "二塁アウト・打者セーフ"
	elif _throw.data.base == 1:
		result.text = "アウト" if batter.run_state == SpriteBatter.RunState.OUT else "セーフ"
	else:
		result.text = "二塁打" if _advance else "単打"


func _on_batted_ball_stopped() -> void:
	if _running.lead != null:
		if is_finite(_running.lead.stop_s):
			lead.stop_running(false)
		elif is_finite(_running.lead.return_s):
			lead.return_to_base()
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
	if _throw.data.first_play == FirstPlay.CARRY:
		await first_fielder.carry_to_base(_throw.data.travel)
		_throw.covered = true
		_resolve_play(_throw)
	else:
		_send(_throw)


func _send(plan: ThrowPlayback) -> void:
	_active = plan
	if plan.data.base == 2:
		if plan.data.wait_before_throw > 0.0:
			await get_tree().create_timer(plan.data.wait_before_throw).timeout
	elif not plan.covered:
		await plan.cover_ready
	if plan.cover != null:
		plan.cover.face_return(plan.data.origin.x < plan.data.target.x)
	_set_throw_path(plan)
	plan.sender.throw_ball(plan.data.target.x < plan.data.origin.x)


func _on_throw_arrived() -> void:
	if not _active.covered:
		await _active.cover_ready
	ball.hide()
	if _active.cover != null:
		_active.cover.receive_return()
	else:
		_receiver.catch_ball()
	_resolve_play(_active)


func _resolve_play(plan: ThrowPlayback) -> void:
	var runner := batter if plan.data.base == 1 else lead
	if plan.covered and plan.data.beats_force(runner.arrival_seconds):
		_outs += 1
		if runner == lead:
			lead.stop_running(true)
		if _outs >= 3 and lead.visible:
			lead.stop_running(false)
		if runner == batter or _outs >= 3:
			_run.kill()
			batter.pause()
			batter.hide()
			if runner == batter:
				batter.run_state = SpriteBatter.RunState.OUT
			else:
				batter.run_state = SpriteBatter.RunState.WAITING
		# 最初の捕球者ではなく、今ボールを持つ選手が次の送球者になる。
		if (plan == _throw and _next_throw != null and _outs < 3
				and _defense.send_relay):
			# ここは再生上の待機。転送の到達予測には parameters.transfer を使う。
			await get_tree().create_timer(plan.cover.catch_frame_ms.y / 1000.0).timeout
			_send(_next_throw)
			return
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
		fielder.set_layout(field_transform, _throw.data.target if covering else Vector2.ZERO)
	plate_cover.set_layout(field_transform, _throw.data.target if _throw != null and _throw.data.base == 4 else Vector2.ZERO)
	first_baseman.set_layout(field_transform, FIRST_BASE)
	first_fielder.set_carry_target(first_baseman.cover_position)
	pitcher_cover.starting_position = Vector2.UP * MOUND_DISTANCE
	pitcher_cover.cover_offset = first_baseman.cover_offset
	pitcher_cover.set_layout(field_transform, FIRST_BASE)
	# 捕球できない場合も同じ素材のグラブ基準で軌道を描画する。
	var reference: Infielder = _catcher if _catcher != null else $Shortstop
	var glove_offset := reference.glove_offset()
	if _active != null and _active.data.first_play != FirstPlay.CARRY:
		_set_throw_path(_active)
	ball.set_path_points(hand, contact, field_transform, glove_offset)
	queue_redraw()


func _set_throw_path(plan: ThrowPlayback) -> void:
	var foot := _receiver.cover_position
	var glove := foot + (_receiver.glove_point - FirstBaseman.FOOT) * _receiver.scale
	var feet := field_transform * plan.data.origin
	var hand_delta := (plan.sender.release_point - Infielder.FEET) * plan.sender.scale
	if plan.cover != null:
		foot = plan.cover.catch_position
		glove = foot + plan.cover.receive_offset(feet.x < foot.x)
	if foot.x < feet.x:
		hand_delta.x *= -1.0
	ball.set_throw_path(feet + hand_delta, glove, feet.y, foot.y, plan.data.travel)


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
