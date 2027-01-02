extends RefCounted

const Data = preload("res://play_data.gd")

# 既存試合画面と回帰テストで共用する表示変換。結果の判定は行わない。
static func format_result(data: Data) -> String:
	var label: String
	match data.outcome:
		Data.Outcome.OUT: label = "アウト"
		Data.Outcome.SAFE: label = "セーフ"
		Data.Outcome.DOUBLE_PLAY: label = "併殺"
		Data.Outcome.SECOND_OUT: label = "二塁アウト" if data.outs == 3 else "二塁アウト・打者セーフ"
		Data.Outcome.SINGLE: label = "単打"
		Data.Outcome.DOUBLE: label = "二塁打"
		Data.Outcome.DROPPED: label = "落下"
		Data.Outcome.THROUGH: label = "内野を抜けた"
	if data.outs == 3:
		return label + "・チェンジ"
	var lead := data.defense.running.lead
	if lead != null and not data.out_times.has(Data.LEAD):
		var note: String = ["", "", "二塁へ", "三塁へ", "1点"][lead.destination]
		label += "・" + ("帰塁" if lead.destination == lead.start_base else note)
	return label
