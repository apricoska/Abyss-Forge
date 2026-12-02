# BodyPreview.gd
# Форма тела предмета на странице Physics: спрайт предмета и поверх — то, чем он сталкивается в игре
# (PhysicsBody: прямоугольник width × height, круг radius, капсула — radius вместе с width или height).
# Всё в масштабе предмета (scale у <Item> умножает и спрайт, и тело). Обновляется, пока меняют настройки
class_name BodyPreview
extends Control

const HEIGHT = 240.0

var ui
var item: ItemData
var body: CustomComponent
var _seen := ""
var _check := 0.0

func _init(p_ui, p_item: ItemData, p_body: CustomComponent):
	ui = p_ui; item = p_item; body = p_body; name = "BodyPreview"
	custom_minimum_size = Vector2(0, HEIGHT); mouse_filter = Control.MOUSE_FILTER_IGNORE

func _f(comp: CustomComponent, key: String, fallback := 0.0) -> float:
	var v = ItemPreview._attr(comp, key, "")
	return v.to_float() if v.is_valid_float() else fallback

func _sprite() -> CustomComponent:
	return item.get_visual_component_by_name("Sprite")

func _signature() -> String:
	var s = _sprite()
	return "%s|%s|%s|%s|%s" % [body.attributes, item.get_general_component().attributes.get("scale", ""),
		s.attributes.get("sourcerect", "") if s else "", s.attributes.get("origin", "") if s else "", s.attributes.get("texture", "") if s else ""]

func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0: return
	_check = 0.3
	var sig = _signature()
	if sig != _seen: _seen = sig; queue_redraw()

# Форма тела: {kind: rect|circle|capsule_h|capsule_v|none, w, h, r} в пикселях мира (уже с масштабом предмета)
static func shape_of(item: ItemData, body: CustomComponent) -> Dictionary:
	var k = ItemPreview._attr(item.get_general_component(), "scale", "1").to_float()
	if k <= 0.0: k = 1.0
	var get = func(key): var v = ItemPreview._attr(body, key, ""); return v.to_float() * k if v.is_valid_float() else 0.0
	var w = get.call("width"); var h = get.call("height"); var r = get.call("radius")
	if r > 0.0 and w > 0.0: return {"kind": "capsule_h", "w": w, "h": r * 2.0, "r": r}
	if r > 0.0 and h > 0.0: return {"kind": "capsule_v", "w": r * 2.0, "h": h, "r": r}
	if r > 0.0: return {"kind": "circle", "w": r * 2.0, "h": r * 2.0, "r": r}
	if w > 0.0 and h > 0.0: return {"kind": "rect", "w": w, "h": h, "r": 0.0}
	return {"kind": "none", "w": 0.0, "h": 0.0, "r": 0.0}

static func describe(shape: Dictionary) -> String:
	match shape.kind:
		"rect": return "Box %d × %d px" % [shape.w, shape.h]
		"circle": return "Circle, radius %d px" % shape.r
		"capsule_h": return "Lying capsule %d px long, radius %d px" % [shape.w + shape.h, shape.r]
		"capsule_v": return "Standing capsule %d px tall, radius %d px" % [shape.h + shape.w, shape.r]
	return "No size set: give it a width and height, or a radius"

func _draw() -> void:
	var area = Rect2(Vector2.ZERO, size)
	draw_rect(area, Color(0.03, 0.07, 0.05))
	for x in range(0, int(size.x), 24): draw_line(Vector2(x, 0), Vector2(x, size.y), Color(1, 1, 1, 0.03))
	for y in range(0, int(size.y), 24): draw_line(Vector2(0, y), Vector2(size.x, y), Color(1, 1, 1, 0.03))
	var k = ItemPreview._attr(item.get_general_component(), "scale", "1").to_float()
	if k <= 0.0: k = 1.0
	var s = _sprite()
	var tex: Texture2D = ui.sprite_texture(s) if s else null
	var sprite_size = tex.get_size() * k if tex else Vector2.ZERO
	var shape = shape_of(item, body)
	var body_size = Vector2(shape.w + (shape.h if shape.kind == "capsule_h" else 0.0), shape.h + (shape.w if shape.kind == "capsule_v" else 0.0))
	# Всё помещается с отступом
	var need = Vector2(maxf(sprite_size.x, body_size.x), maxf(sprite_size.y, body_size.y))
	var zoom = 1.0
	if need.x > 0.0 and need.y > 0.0: zoom = minf((size.x - 40.0) / need.x, (size.y - 50.0) / need.y)
	zoom = clampf(zoom, 0.05, 6.0)
	var center = Vector2(size.x / 2.0, (size.y - 20.0) / 2.0)
	if tex:
		var origin = ItemPreview._parse_vec(ItemPreview._attr(s, "origin", "0.5,0.5"))
		var drawn = sprite_size * zoom
		draw_texture_rect(tex, Rect2(center - drawn * origin, drawn), false, Color(1, 1, 1, 0.9))
	var line = Color(UIStyle.ACCENT, 0.95); var fill = Color(UIStyle.ACCENT, 0.16)
	match shape.kind:
		"rect":
			var r = Rect2(center - Vector2(shape.w, shape.h) * zoom / 2.0, Vector2(shape.w, shape.h) * zoom)
			draw_rect(r, fill); draw_rect(r, line, false, 2.0)
		"circle":
			draw_circle(center, shape.r * zoom, fill); draw_arc(center, shape.r * zoom, 0, TAU, 48, line, 2.0, true)
		"capsule_h", "capsule_v":
			var horizontal = shape.kind == "capsule_h"
			var half = (shape.w if horizontal else shape.h) * zoom / 2.0
			var rr = shape.r * zoom
			var a = center + (Vector2(-half, 0) if horizontal else Vector2(0, -half))
			var b = center + (Vector2(half, 0) if horizontal else Vector2(0, half))
			var mid = Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - (Vector2(0, rr) if horizontal else Vector2(rr, 0)),
				(Vector2(absf(b.x - a.x), rr * 2.0) if horizontal else Vector2(rr * 2.0, absf(b.y - a.y))))
			draw_rect(mid, fill); draw_circle(a, rr, fill); draw_circle(b, rr, fill)
			var start = PI / 2.0 if horizontal else PI
			draw_arc(a, rr, start, start + PI, 24, line, 2.0, true); draw_arc(b, rr, start + PI, start + TAU, 24, line, 2.0, true)
			if horizontal:
				draw_line(a + Vector2(0, -rr), b + Vector2(0, -rr), line, 2.0); draw_line(a + Vector2(0, rr), b + Vector2(0, rr), line, 2.0)
			else:
				draw_line(a + Vector2(-rr, 0), b + Vector2(-rr, 0), line, 2.0); draw_line(a + Vector2(rr, 0), b + Vector2(rr, 0), line, 2.0)
	draw_circle(center, 2.5, Color("#FFB347"))
	var font = get_theme_default_font()
	var text = describe(shape) + (("  ·  item scale ×%s" % str(snappedf(k, 0.01))) if not is_equal_approx(k, 1.0) else "")
	draw_string(font, Vector2(10, size.y - 8), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), UIStyle.TEXT_2 if shape.kind != "none" else UIStyle.WARN)
	if tex == null: draw_string(font, Vector2(10, 18), "No sprite to show", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), UIStyle.MUTED)
