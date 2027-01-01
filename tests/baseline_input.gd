extends RefCounted

const PlayInput = preload("res://play_input.gd")


# 試合画面のノードや条件表を使わず、移行段階1で記録した入力から復元する。
static func from_baseline(row: Dictionary, settings: Dictionary) -> PlayInput:
	var play := PlayInput.new()
	play.shot = Vector3(row.direction_deg, row.initial_speed, row.launch_deg)
	play.start_base = int(row.start_base)
	play.starting_outs = int(row.starting_outs)
	play.batter_speed = row.batter_speed * row.test_multiplier
	play.lead_speed = row.lead_speed if play.start_base > 0 else 0.0
	play.first_cover_offset = Vector2(settings.first_cover_offset[0], settings.first_cover_offset[1])
	play.pitcher_cover_speed = settings.pitcher_cover_speed
	for id in settings.players:
		var player: Dictionary = settings.players[id]
		play.fielders[StringName(id)] = PlayInput.Fielder.new(Vector2(player.start[0], player.start[1]),
				player.move_speed, player.throw_speed, player.reach_height)
	var params := play.parameters
	params.run_seconds = settings.run_seconds
	params.advance_margin = settings.advance_margin
	params.read_seconds = settings.read_seconds
	params.clear_gap_seconds = settings.clear_gap_seconds
	params.quick_ball_seconds = settings.quick_ball_seconds
	params.deceleration = settings.deceleration
	# 旧設定からの換算は基準を読み取るテストだけで行う。
	var old: Dictionary = settings.players.Shortstop
	params.run_delay = settings.swing_remaining_s
	params.prepare = old.prepare_ms / 1000.0
	params.after_catch = (old.catch_ms[0] + old.catch_ms[1] + old.catch_ms[2]) / 1000.0
	params.transfer = old.catch_ms[1] / 1000.0
	params.windup = (old.windup_ms[0] + old.windup_ms[1] + old.windup_ms[2]) / 1000.0
	return play
