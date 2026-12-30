extends Node2D

signal advanced(progress: float)
signal arrived

@export_range(1.0, 12.0, 0.5, "or_greater") var diameter := 3.0
@export_range(1, 2000, 1, "or_greater") var travel_ms := 450

var _start: Vector2
var _home: Vector2
var _elapsed := 0.0


func _ready() -> void:
	set_process(false)


func _draw() -> void:
	draw_circle(Vector2.ZERO, diameter * 0.5, Color.WHITE, true, -1.0, true)


func set_path_points(hand: Vector2, home: Vector2) -> void:
	_start = hand
	_home = home


func launch() -> void:
	_elapsed = 0.0
	position = _start
	show()
	advanced.emit(0.0)
	set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	var progress := minf(_elapsed * 1000.0 / travel_ms, 1.0)
	position = _start.lerp(_home, progress)
	if progress >= 1.0:
		set_process(false)
		arrived.emit()
	else:
		advanced.emit(progress)
