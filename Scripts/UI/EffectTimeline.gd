# EffectTimeline.gd
# Когда и как долго работает <StatusEffect>: полоса времени (ожидание delay, действие duration, повторы interval)
# и фраза простыми словами, сколько недуга набегает: «ждёт 0.5 с, потом 3 с даёт stun 0.3 в секунду ≈ 0.9»
class_name EffectTimeline
extends PanelContainer

const CONTINUOUS = ["always", "onwearing", "oncontaining", "onactive", "oncontained", "onnotcontained", "inwater", "notinwater"]

var comp: CustomComponent
var _bar: Control
var _text: Label

func _init(p_comp: CustomComponent):
	comp = p_comp
	theme_type_variation = "Card"; name = "EffectTimeline"
	var col = UIStyle.vbox(8); add_child(col)
	_bar = Control.new(); _bar.custom_minimum_size = Vector2(0, 54); _bar.draw.connect(_draw_bar); col.add_child(_bar)
	_text = UIStyle.label("", 13, UIStyle.TEXT); _text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(_text)
	_text.text = describe(comp)

func _process(_d: float) -> void:
	if not is_visible_in_tree(): return
	var t = describe(comp)
	if t != _text.text: _text.text = t; _bar.queue_redraw()

static func _f(c: CustomComponent, key: String) -> float:
	return ItemPreview._attr(c, key, "0").to_float()

static func timing(c: CustomComponent) -> Dictionary:
	var type = ItemPreview._attr(c, "type", "OnUse").to_lower()
	return {"type": type, "delay": _f(c, "delay"), "duration": _f(c, "duration"), "interval": _f(c, "interval"),
		"continuous": type in CONTINUOUS, "per_tick": ItemPreview._attr(c, "disabledeltatime", "false").to_lower() == "true"}

# Фраза: когда, как долго, сколько недугов набегает
static func describe(c: CustomComponent) -> String:
	var t = timing(c)
	var when = {"onuse": "When used", "onsecondaryuse": "On secondary use", "onimpact": "On impact", "onbroken": "When it breaks", "onfire": "When on fire",
		"always": "All the time", "onwearing": "While worn", "oncontaining": "While something is inside", "onactive": "While active (held or turned on)",
		"onfailure": "When using it fails", "onsuccess": "When using it succeeds", "onpicked": "When picked up", "onspawn": "When it spawns"}.get(t.type, "On " + t.type)
	var parts = [when]
	if t.delay > 0.0: parts.append("waits %s s" % _n(t.delay))
	var afflictions = c.subcomponents.filter(func(s): return s.component_name.to_lower() == "affliction")
	var amounts = []
	for a in afflictions:
		var strength = ItemPreview._attr(a, "strength", ItemPreview._attr(a, "amount", "0")).to_float()
		var id = ItemPreview._attr(a, "identifier", "?")
		if t.duration > 0.0 and not t.per_tick: amounts.append("%s %s per second (≈ %s over %s s)" % [_n(strength), id, _n(strength * t.duration), _n(t.duration)])
		elif t.interval > 0.0: amounts.append("%s %s every %s s" % [_n(strength if t.per_tick else strength * t.interval), id, _n(t.interval)])
		elif t.continuous and not t.per_tick: amounts.append("%s %s per second" % [_n(strength), id])
		else: amounts.append("%s %s once" % [_n(strength), id])
	if t.duration > 0.0: parts.append("then keeps going for %s s" % _n(t.duration))
	elif t.interval > 0.0: parts.append("then repeats every %s s" % _n(t.interval))
	var text = ", ".join(parts)
	if not amounts.is_empty(): text += ": " + "; ".join(amounts)
	# Что именно делает эффект — на его плитке; здесь только время
	return text.trim_suffix(".") + "."

static func _n(v: float) -> String:
	return str(snappedf(v, 0.01)).trim_suffix(".0")

func _draw_bar() -> void:
	var t = timing(comp)
	var w = _bar.size.x; var h = _bar.size.y
	var span = maxf(t.delay + maxf(t.duration, t.interval * 4.0), 1.0) if not (t.continuous and t.duration <= 0.0) else maxf(t.delay + 4.0, 4.0)
	var x_of = func(sec): return 8.0 + (w - 16.0) * sec / span
	_bar.draw_rect(Rect2(Vector2.ZERO, _bar.size), Color(0, 0, 0, 0.25))
	_bar.draw_line(Vector2(8, h - 14), Vector2(w - 8, h - 14), UIStyle.MUTED, 1.0)
	for i in int(span) + 1:
		var x = x_of.call(float(i))
		_bar.draw_line(Vector2(x, h - 17), Vector2(x, h - 11), UIStyle.MUTED, 1.0)
		_bar.draw_string(get_theme_default_font(), Vector2(x - 4, h - 1), "%ds" % i, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(10), UIStyle.MUTED)
	var start = x_of.call(t.delay)
	if t.delay > 0.0:
		_bar.draw_rect(Rect2(8, 8, start - 8, 16), Color(1, 1, 1, 0.08))
		_bar.draw_string(get_theme_default_font(), Vector2(12, 21), "wait", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(10), UIStyle.MUTED)
	if t.duration > 0.0:
		_bar.draw_rect(Rect2(start, 8, x_of.call(t.delay + t.duration) - start, 16), Color(UIStyle.ACCENT, 0.55))
	elif t.continuous and t.interval <= 0.0:
		_bar.draw_rect(Rect2(start, 8, w - 8 - start, 16), Color(UIStyle.ACCENT, 0.35))
	if t.interval > 0.0:
		var sec = t.delay
		while sec <= span:
			var x = x_of.call(sec); _bar.draw_line(Vector2(x, 6), Vector2(x, 26), UIStyle.WARN, 2.0); sec += t.interval
	elif t.duration <= 0.0 and not t.continuous:
		_bar.draw_circle(Vector2(start, 16), 6, UIStyle.ACCENT)
