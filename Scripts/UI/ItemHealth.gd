# ItemHealth.gd
# Насколько предмет готов к игре (0–100%): что у него есть и чего не хватает, с весом каждой проверки.
# Кольцо с процентом — у предмета в списке и в шапке Overview; в подсказке — что ещё сделать
class_name ItemHealth
extends RefCounted

# [вес, что проверяем] — сумма весов 100
const CHECKS = [
	[10, "name", "a name and an ID"],
	[25, "sprite", "a sprite with a texture"],
	[20, "behavior", "something it does (Holdable, a weapon, a container…)"],
	[10, "pickable", "a way to pick it up (Holdable, Pickable, Wearable or Throwable)"],
	[15, "price", "a price, so stores can sell it"],
	[10, "craft", "a crafting recipe or a deconstruction result"],
	[10, "description", "a description players can read"],
]
const PICKABLE = ["Holdable", "Pickable", "Wearable", "Throwable"]

# {score: 0..100, missing: ["a price…", ...]}
static func evaluate(ui, item: ItemData) -> Dictionary:
	var score = 0
	var missing = []
	for check in CHECKS:
		if _passes(ui, item, check[1]): score += check[0]
		else: missing.append(check[2])
	return {"score": score, "missing": missing}

static func _passes(ui, item: ItemData, what: String) -> bool:
	match what:
		"name": return item.identifier.strip_edges() != "" and item.item_name.strip_edges() != ""
		"sprite":
			for comp in item.visual_components:
				if comp.component_name == "Sprite" and ui._resolve_texture_path(str(comp.attributes.get("texture", ""))) != "": return true
			return false
		"behavior": return not item.custom_components.is_empty()
		"pickable": return item.custom_components.any(func(c): return c.component_name in PICKABLE)
		"price": return item.enable_price and not item.price_components.is_empty()
		"craft": return (item.enable_fabrication and not item.fabrication_components.is_empty()) or (item.enable_deconstruction and not item.deconstruction_components.is_empty())
		"description": return str(item.get_general_component().attributes.get("description", "")).strip_edges() != ""
	return false

static func color_for(score: int) -> Color:
	if score >= 80: return UIStyle.ACCENT
	if score >= 50: return UIStyle.WARN
	return UIStyle.DANGER

static func tooltip(result: Dictionary) -> String:
	if result.missing.is_empty(): return "%d%% ready for the game — everything's set" % result.score
	return "%d%% ready for the game. Still missing:\n• %s" % [result.score, "\n• ".join(result.missing)]

# Кольцо с процентом
class Ring extends Control:
	var score := 0
	var big := false

	func _init(p_score: int, p_big := false):
		score = p_score; big = p_big
		custom_minimum_size = Vector2(46, 46) if big else Vector2(24, 24)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _draw() -> void:
		var c = size / 2.0
		var r = minf(size.x, size.y) / 2.0 - (3.0 if big else 2.0)
		var width = 4.0 if big else 2.5
		draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.1), width, true)
		if score > 0: draw_arc(c, r, -PI / 2.0, -PI / 2.0 + TAU * score / 100.0, 48, ItemHealth.color_for(score), width, true)
		if big:
			var font = get_theme_default_font()
			var text = "%d%%" % score
			var w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
			draw_string(font, c + Vector2(-w / 2.0, 4), text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), UIStyle.TEXT)
