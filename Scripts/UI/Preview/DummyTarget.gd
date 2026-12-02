# DummyTarget.gd
# Мешок для битья в превью персонажа: висит на заданном расстоянии перед персонажем, в него попадают снаряды, удары
# и взрывы. Над ним всплывает, что получил бы персонаж — эффекты <Affliction> из <Attack> снаряда, оружия или взрыва
# (сила × множитель урона оружия × доля от расстояния до взрыва), а в углу копится сумма по каждому эффекту.
# Координаты — пиксели мира игры (ось Y вверх), абсолютные, как у EffectsSim
class_name DummyTarget
extends RefCounted

const WIDTH = 46.0
const BOTTOM = 40.0          # низ мешка над полом
const HEIGHT = 140.0
const ANCHOR = 250.0         # где висит цепь
const POPUP_LIFE = 1.6
# Старые атрибуты урона в <Attack> (до эффектов-Affliction)
const OLD_DAMAGE = {"damage": "damage", "bleedingdamage": "bleeding", "burndamage": "burn", "stun": "stun"}
# Здоровье как у персонажа игры: 100, его отнимают недуги-повреждения (у кровотечения — со временем, здесь сразу)
const MAX_HEALTH = 100.0
# Недуги, которые отнимают здоровье (в Afflictions.xml у них maxvitalitydecrease): удары, раны, ожоги, кровотечение
const VITALITY = ["damage", "blunttrauma", "lacerations", "gunshotwound", "bitewounds", "explosiondamage", "internaldamage", "burn", "acidburn", "bleeding", "organdamage"]
const TYPE_OF = {"burn": "burn", "acidburn": "burn", "bleeding": "bleeding", "stun": "stun"}   # остальные из VITALITY — тип damage
const DOWN_TIME = 3.0

var x := 0.0                 # центр (абсолютная координата)
var bounds := Rect2()        # где тело манекена-персонажа (песочница обновляет каждый кадр); пусто — мешок
var on_hit: Callable         # (точка, толчок, оглушение) — песочница толкает и оглушает рэгдолл манекена
var names := {}              # identifier эффекта → английское название
var totals := {}             # identifier → сколько всего
var hits := 0
var last_hit := ""
var popups: Array = []       # {text, pos, age}
var angle := 0.0             # качание мешка
var spin := 0.0
var health := MAX_HEALTH
var modifiers: Array = []    # броня манекена: [{ids, types, mult}] из <damagemodifier> её Wearable
var armor_name := ""
var down := 0.0              # > 0 — лежит, через столько секунд встанет
var kill_text := ""          # «Down in 4 hits, 1.8 s»
var on_down: Callable        # песочница роняет рэгдолл
var _clock := 0.0
var _first_hit := -1.0
var _hits_since := 0

func rect() -> Rect2:
	if bounds.has_area(): return bounds
	return Rect2(x - WIDTH / 2.0, BOTTOM, WIDTH, HEIGHT)

func reset() -> void:
	totals.clear(); popups.clear(); hits = 0; last_hit = ""; angle = 0.0; spin = 0.0
	health = MAX_HEALTH; down = 0.0; kill_text = ""; _first_hit = -1.0; _hits_since = 0

func shift(dx: float) -> void:
	for p in popups: p.pos.x += dx

# Эффекты атаки: [{id, strength, probability}] из <Affliction> внутри <Attack> или <Explosion> и старых атрибутов урона
static func afflictions_of(attack: CustomComponent) -> Array:
	var out = []
	if attack == null: return out
	for key in attack.attributes:
		if OLD_DAMAGE.has(key.to_lower()) and str(attack.attributes[key]).to_float() != 0.0:
			out.append({"id": OLD_DAMAGE[key.to_lower()], "strength": str(attack.attributes[key]).to_float(), "probability": 1.0})
	for sub in attack.subcomponents:
		if sub.component_name.to_lower() != "affliction": continue
		var a = {}
		for key in sub.attributes: a[key.to_lower()] = str(sub.attributes[key])
		out.append({"id": a.get("identifier", a.get("type", "?")), "strength": a.get("strength", a.get("amount", "0")).to_float(),
			"probability": a.get("probability", "1").to_float()})
	return out

# <damagemodifier> одежды/брони: [{ids, types, mult}]
static func modifiers_of(wearable: CustomComponent) -> Array:
	var out = []
	if wearable == null: return out
	for sub in wearable.subcomponents:
		if sub.component_name.to_lower() != "damagemodifier": continue
		var a = {}
		for key in sub.attributes: a[key.to_lower()] = str(sub.attributes[key])
		out.append({"ids": _list(a.get("afflictionidentifiers", "")), "types": _list(a.get("afflictiontypes", "")),
			"mult": a.get("damagemultiplier", "1").to_float()})
	return out

static func _list(text: String) -> Array:
	return Array(text.to_lower().split(",", false)).map(func(x): return x.strip_edges())

# Множитель брони для недуга: самый сильный из подходящих (жилет и шлем бронируют разные части тела — не складываем)
func armor_factor(id: String) -> float:
	var lower = id.to_lower()
	var type = TYPE_OF.get(lower, "damage" if lower in VITALITY else lower)
	var best = 1.0
	for m in modifiers:
		if lower in m.ids or type in m.types: best = minf(best, m.mult)
	return best

# Первая точка отрезка внутри мешка (Лян — Барски); null — мимо
func segment_hit(from: Vector2, to: Vector2):
	var r = rect()
	var d = to - from
	var t0 = 0.0; var t1 = 1.0
	for edge in [[-d.x, from.x - r.position.x], [d.x, r.end.x - from.x], [-d.y, from.y - r.position.y], [d.y, r.end.y - from.y]]:
		if edge[0] == 0.0:
			if edge[1] < 0.0: return null
			continue
		var t = edge[1] / edge[0]
		if edge[0] < 0.0: t0 = maxf(t0, t)
		else: t1 = minf(t1, t)
		if t0 > t1: return null
	return from + d * t0

# Расстояние от точки до поверхности мешка, пиксели
func distance_from(point: Vector2) -> float:
	var r = rect()
	return point.distance_to(Vector2(clampf(point.x, r.position.x, r.end.x), clampf(point.y, r.position.y, r.end.y)))

# Попадание: эффекты × factor, с вероятностью probability каждый (как в игре); push — куда качнуть мешок
func apply(afflictions: Array, factor: float, point: Vector2, push := 0.0) -> void:
	var parts = []
	var stun = 0.0
	for a in afflictions:
		if randf() > a.probability: continue
		var amount = a.strength * factor * armor_factor(a.id)
		if absf(amount) < 0.005: continue
		if a.id.to_lower() == "stun": stun += amount
		if a.id.to_lower() in VITALITY and down <= 0.0: health -= amount
		totals[a.id] = totals.get(a.id, 0.0) + amount
		parts.append("%s %s" % [_number(amount), display_name(a.id)])
	hits += 1
	if down <= 0.0:
		if _first_hit < 0.0: _first_hit = _clock
		_hits_since += 1
		if health <= 0.0:
			health = 0.0; down = DOWN_TIME
			kill_text = "Down in %d hit%s, %s s" % [_hits_since, "" if _hits_since == 1 else "s", _number(_clock - _first_hit)]
			popups.append({"text": "DOWN", "pos": point + Vector2(0, 40), "age": 0.0})
			if on_down.is_valid(): on_down.call()
	spin += clampf(push, -6.0, 6.0)
	last_hit = ", ".join(parts) if not parts.is_empty() else "no damage"
	popups.append({"text": last_hit, "pos": point + Vector2(randf_range(-10, 10), 10), "age": 0.0})
	if on_hit.is_valid(): on_hit.call(point, push, stun)

# Взрыв: доля силы 1 − расстояние/range (от поверхности мешка), как у частей тела персонажа
func apply_explosion(blast: Dictionary) -> void:
	if blast.get("afflictions", []).is_empty() and blast.force == 0.0: return
	var reach: float = blast.range
	var dist = distance_from(blast.pos)
	if reach <= 0.0 or dist > reach: return
	var factor = 1.0 - dist / reach if blast.get("falloff", true) else 1.0
	var afflictions: Array = blast.get("afflictions", [])
	var r = rect()
	if afflictions.is_empty(): spin += signf(r.get_center().x - blast.pos.x) * blast.force * factor; return
	apply(afflictions, factor, Vector2(r.get_center().x, r.end.y - 10.0), 0.0)

func display_name(id: String) -> String:
	return names.get(id.to_lower(), id.capitalize())

static func _number(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")

func update(dt: float) -> void:
	_clock += dt
	if down > 0.0:
		down -= dt
		if down <= 0.0: health = MAX_HEALTH; _first_hit = -1.0; _hits_since = 0
	spin += (-angle * 6.0 - spin * 1.2) * dt
	angle += spin * dt
	for p in popups:
		p.age += dt; p.pos.y += 40.0 * dt
	popups = popups.filter(func(p): return p.age < POPUP_LIFE)

# Всплывающие повреждения над манекеном и полоска здоровья
func draw_popups(canvas: CanvasItem, to_screen: Callable, offset_x: float, font: Font) -> void:
	var r = rect()
	var top: Vector2 = to_screen.call(Vector2(r.get_center().x - offset_x, r.end.y + 12.0))
	var bar = Rect2(top - Vector2(30, 0), Vector2(60, 6))
	canvas.draw_rect(bar, Color(0, 0, 0, 0.6))
	var k_health = clampf(health / MAX_HEALTH, 0.0, 1.0)
	canvas.draw_rect(Rect2(bar.position, Vector2(bar.size.x * k_health, bar.size.y)), Color(0.85, 0.25, 0.2).lerp(Color(0.35, 0.8, 0.4), k_health))
	for p in popups:
		var k = 1.0 - p.age / POPUP_LIFE
		var at: Vector2 = to_screen.call(p.pos - Vector2(offset_x, 0))
		var width = font.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12)).x
		canvas.draw_string_outline(font, at - Vector2(width / 2, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), 4, Color(0, 0, 0, 0.8 * k))
		canvas.draw_string(font, at - Vector2(width / 2, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), Color(1.0, 0.45, 0.35, k))

func draw(canvas: CanvasItem, to_screen: Callable, zoom: float, offset_x: float, font: Font) -> void:
	var anchor: Vector2 = to_screen.call(Vector2(x - offset_x, ANCHOR))
	var bag_top: Vector2 = to_screen.call(Vector2(x - offset_x, BOTTOM + HEIGHT))
	var length = bag_top.distance_to(anchor)
	canvas.draw_set_transform(anchor, -angle, Vector2.ONE)
	canvas.draw_line(Vector2.ZERO, Vector2(0, length), Color(0.55, 0.58, 0.56), 2.0)
	var body = Rect2(-WIDTH / 2.0 * zoom, length, WIDTH * zoom, HEIGHT * zoom)
	canvas.draw_rect(body, Color(0.42, 0.24, 0.16))
	canvas.draw_rect(Rect2(body.position, Vector2(body.size.x, 8 * zoom)), Color(0.25, 0.15, 0.1))
	canvas.draw_rect(Rect2(body.position + Vector2(0, body.size.y - 8 * zoom), Vector2(body.size.x, 8 * zoom)), Color(0.25, 0.15, 0.1))
	canvas.draw_rect(body, Color(0, 0, 0, 0.6), false, 1.5)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for p in popups:
		var k = 1.0 - p.age / POPUP_LIFE
		var at: Vector2 = to_screen.call(p.pos - Vector2(offset_x, 0))
		var width = font.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12)).x
		canvas.draw_string_outline(font, at - Vector2(width / 2, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), 4, Color(0, 0, 0, 0.8 * k))
		canvas.draw_string(font, at - Vector2(width / 2, 0), p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(12), Color(1.0, 0.45, 0.35, k))

# Итог по эффектам — строки для угла превью
func summary_lines() -> Array:
	var lines = ["Dummy · %s / 100 health · %d hit%s" % [_number(maxf(health, 0.0)), hits, "" if hits == 1 else "s"]]
	if armor_name != "": lines.append("Wearing: " + armor_name)
	if kill_text != "": lines.append(kill_text + (" — getting up" if down > 0.0 else ""))
	var keys = totals.keys(); keys.sort()
	for id in keys: lines.append("%s: %s" % [display_name(id), _number(totals[id])])
	return lines
