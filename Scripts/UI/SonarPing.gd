# SonarPing.gd
# Маленький сонар в строке состояния, как на мониторе подлодки: луч медленно вращается, при сохранении — «пинг»
# (кольцо расходится и гаснет). Без плавных анимаций — только кольцо
class_name SonarPing
extends Control

const GREEN = Color("#5FE3A1")
var _angle := 0.0
var _ping := -1.0       # 0..1 — кольцо идёт; < 0 — нет

func _init():
	custom_minimum_size = Vector2(22, 22); mouse_filter = Control.MOUSE_FILTER_IGNORE; name = "Sonar"
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func ping() -> void:
	_ping = 0.0; set_process(true)

func pinging() -> bool:
	return _ping >= 0.0

func _ready() -> void:
	set_process(true)

func _process(delta: float) -> void:
	if UIStyle.animations_on: _angle = fmod(_angle + delta * 1.6, TAU)
	if _ping >= 0.0:
		_ping += delta / 1.1
		if _ping >= 1.0: _ping = -1.0
	queue_redraw()

func _draw() -> void:
	var c = size / 2.0
	var r = minf(size.x, size.y) / 2.0 - 1.0
	draw_circle(c, r, Color(0.02, 0.1, 0.06))
	draw_arc(c, r, 0, TAU, 24, Color(GREEN, 0.5), 1.0, true)
	draw_arc(c, r * 0.5, 0, TAU, 16, Color(GREEN, 0.2), 1.0, true)
	if UIStyle.animations_on:
		for i in 6:
			var a = _angle - i * 0.12
			draw_line(c, c + Vector2.from_angle(a) * r, Color(GREEN, 0.5 * (1.0 - i / 6.0)), 1.5, true)
	if _ping >= 0.0:
		draw_arc(c, r * _ping, 0, TAU, 24, Color(GREEN, 1.0 - _ping), 2.0, true)
		draw_circle(c, 2.0, Color(GREEN, 1.0 - _ping))
