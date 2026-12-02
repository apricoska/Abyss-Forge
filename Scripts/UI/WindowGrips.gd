# WindowGrips.gd
# Края окна, за которые его тянут, меняя размер: по 8 px по сторонам и углы (курсор меняется), плюс заметный уголок
# справа внизу. Для окон внутри главного окна (Window с embed) — двигаем position/size сами, не меньше min_size
class_name WindowGrips
extends Control

const EDGE = 8.0
const CORNER = 16.0

var window: Window
var _sides := Vector4.ZERO        # какие стороны тянем: left, top, right, bottom
var _carry := Vector2.ZERO        # дробные остатки движения мыши

static func add_to(w: Window) -> WindowGrips:
	var g = WindowGrips.new(); g.window = w; g.name = "WindowGrips"
	w.add_child(g)
	return g

func _ready() -> void:
	name = "WindowGrips"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Стороны и углы: [левая, верхняя, правая, нижняя] → курсор
	_grip(Vector4(1, 0, 0, 0), Control.CURSOR_HSIZE); _grip(Vector4(0, 0, 1, 0), Control.CURSOR_HSIZE)
	_grip(Vector4(0, 1, 0, 0), Control.CURSOR_VSIZE); _grip(Vector4(0, 0, 0, 1), Control.CURSOR_VSIZE)
	_grip(Vector4(1, 1, 0, 0), Control.CURSOR_FDIAGSIZE); _grip(Vector4(0, 0, 1, 1), Control.CURSOR_FDIAGSIZE)
	_grip(Vector4(0, 1, 1, 0), Control.CURSOR_BDIAGSIZE); _grip(Vector4(1, 0, 0, 1), Control.CURSOR_BDIAGSIZE)

func _grip(sides: Vector4, cursor: int) -> void:
	var g = Control.new(); g.mouse_filter = Control.MOUSE_FILTER_STOP; g.mouse_default_cursor_shape = cursor
	var corner = (sides.x + sides.z) > 0.0 and (sides.y + sides.w) > 0.0
	var thick = CORNER if corner else EDGE
	g.anchor_left = 1.0 if sides.z > 0.0 else 0.0; g.anchor_right = 0.0 if sides.x > 0.0 else 1.0
	g.anchor_top = 1.0 if sides.w > 0.0 else 0.0; g.anchor_bottom = 0.0 if sides.y > 0.0 else 1.0
	if corner:
		g.offset_left = -thick if sides.z > 0.0 else 0.0; g.offset_right = thick if sides.x > 0.0 else 0.0
		g.offset_top = -thick if sides.w > 0.0 else 0.0; g.offset_bottom = thick if sides.y > 0.0 else 0.0
	else:
		# Сторона — во всю длину, кроме углов
		g.offset_left = -thick if sides.z > 0.0 else (0.0 if sides.x > 0.0 else CORNER)
		g.offset_right = thick if sides.x > 0.0 else (0.0 if sides.z > 0.0 else -CORNER)
		g.offset_top = -thick if sides.w > 0.0 else (0.0 if sides.y > 0.0 else CORNER)
		g.offset_bottom = thick if sides.y > 0.0 else (0.0 if sides.w > 0.0 else -CORNER)
	g.name = "Grip_%d%d%d%d" % [sides.x, sides.y, sides.z, sides.w]
	g.gui_input.connect(func(e): _on_grip(e, sides))
	add_child(g)

func _on_grip(event: InputEvent, sides: Vector4) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_sides = sides if event.pressed else Vector4.ZERO
		_carry = Vector2.ZERO
	elif event is InputEventMouseMotion and _sides != Vector4.ZERO:
		resize_by(event.relative, _sides)

# Сдвинуть стороны sides на delta (пиксели); левая/верхняя — двигают и само окно
func resize_by(delta: Vector2, sides: Vector4) -> void:
	_carry += delta
	var d = Vector2i(roundi(_carry.x), roundi(_carry.y))
	_carry -= Vector2(d)
	var pos = window.position; var size_now = window.size
	var lo = window.min_size
	if sides.z > 0.0: size_now.x = maxi(size_now.x + d.x, lo.x)
	if sides.w > 0.0: size_now.y = maxi(size_now.y + d.y, lo.y)
	if sides.x > 0.0:
		var w = maxi(size_now.x - d.x, lo.x); pos.x += size_now.x - w; size_now.x = w
	if sides.y > 0.0:
		var h = maxi(size_now.y - d.y, lo.y); pos.y += size_now.y - h; size_now.y = h
	window.position = pos; window.size = size_now

# Уголок справа внизу — видно, что окно можно растянуть
func _draw() -> void:
	var c = size - Vector2(4, 4)
	for i in 3:
		var k = 4.0 + i * 4.0
		draw_line(c - Vector2(k, 0), c - Vector2(0, k), Color(UIStyle.TEXT_2, 0.45), 1.0, true)
