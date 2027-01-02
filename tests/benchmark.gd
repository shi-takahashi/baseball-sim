extends SceneTree

const Inputs = preload("res://tests/baseline_input.gd")
const PlayInput = preload("res://play_input.gd")
const PlayData = preload("res://play_data.gd")
const Field = preload("res://fielding_plan.gd")
const Defense = preload("res://defense_plan.gd")
const Timeline = preload("res://play_timeline.gd")
const WARMUP := 10
const ROUNDS := 100


func _initialize() -> void:
	var fixture: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/baseline.json"))
	var ids: Array = fixture.cases.keys()
	ids.sort()
	if ids.size() != 55:
		quit(1)
		return
	var inputs: Array[PlayInput] = []
	for id in ids:
		inputs.append(Inputs.from_baseline(fixture.cases[id].input, fixture.settings))
	for i in WARMUP:
		for play in inputs:
			PlayData.new(play)

	# 各生成時間だけを保存。結果の解放・計測ループ込みの実時間も別に測る。
	var samples: Array[int] = []
	samples.resize(ROUNDS * ids.size())
	var wall := Time.get_ticks_usec()
	for lap in ROUNDS:
		for i in inputs.size():
			var start := Time.get_ticks_usec()
			var _result := PlayData.new(inputs[i])
			samples[lap * ids.size() + i] = Time.get_ticks_usec() - start
			_result = null
	wall = Time.get_ticks_usec() - wall

	# 全体計測と分け、公開された各計算だけを再実行する。差し引きで確定処理を推定しない。
	var field_us := 0
	var defense_us := 0
	var timeline_us := 0
	for play in inputs:
		var data := PlayData.new(play)
		for i in ROUNDS:
			var start := Time.get_ticks_usec()
			var field := Field.new(play)
			var split := Time.get_ticks_usec()
			var _defense := Defense.new(play, field)
			var last := Time.get_ticks_usec()
			var timeline := Timeline.new()
			timeline.build(play, data.field, data.defense, data.actions, data.out_times,
					data.stop_times, data.states, data.end_s)
			timeline_us += Time.get_ticks_usec() - last
			field_us += split - start
			defense_us += last - split
			_defense = null

	print(OS.get_name(), " ", OS.get_version(), " ", OS.get_processor_name(),
			" Godot ", Engine.get_version_info().string, " warmup=", WARMUP, " rounds=", ROUNDS)
	var total := 0
	var first := 0
	var count := samples.size()
	for i in ids.size():
		var subtotal := 0
		for lap in ROUNDS:
			subtotal += samples[lap * ids.size() + i]
		total += subtotal
		first += samples[i]
		print("%s mean_us=%.2f" % [ids[i], float(subtotal) / ROUNDS])
	samples.sort()
	var mid := count >> 1
	print("mean_us=%.2f median_us=%.1f p95_us=%d min_us=%d max_us=%d plays/s=%.2f" % [
			float(total) / count, (samples[mid - 1] + samples[mid]) * 0.5,
			samples[ceili(count * 0.95) - 1], samples.front(), samples.back(), 1e6 * count / total])
	print("first_ms=%.3f mean_lap_ms=%.3f total_ms=%.3f wall_ms=%.3f" % [
			first / 1000.0, total / (1000.0 * ROUNDS), total / 1000.0, wall / 1000.0])
	print("separate mean_us field=%.2f defense=%.2f timeline=%.2f" % [
			float(field_us) / count, float(defense_us) / count, float(timeline_us) / count])
	print("PASS benchmark ", count)
	quit()
