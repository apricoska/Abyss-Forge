# SubRoom.gd
# Отсек подлодки вместо манекена: две комнаты, между ними дверь игры (Content/Items/Door/doors.xml: health 100,
# урон предметам — itemdamage атаки, от взрывов × explosiondamagemultiplier 0.1), по краям и сверху — корпус из
# ff_y_wall / ff_x_wall (StructurePrefabs.xml: health 75), разбитый на секции по 96 px (Structure.WallSectionSize).
# Секция получает structuredamage атаки (у взрыва — с ослаблением к краю); когда урон доходит до health — пробоина:
# вода хлещет внутрь, отсек затапливается. Дверь открывается E, сломанная — проём. На потолке — лампы игры (lamp:
# lightcolor 1,1,1,0.5, range 800, текстура pointlight_bounce), гаснут, если выключить свет
class_name SubRoom
extends RefCounted

const SECTION = 96.0
const WALL_HEALTH = 75.0
const DOOR_HEALTH = 100.0
const DOOR_EXPLOSION_MULTIPLIER = 0.1
const WALL_WIDTH = 48.0                       # ff_y_wall: 96 px текстуры × scale 0.5
const DOOR_HEIGHT = 208.0                     # door.png 416 px × 0.5
const DOOR_WIDTH = 21.0                       # створка 42 px × 0.5
const DOOR_TEXTURE = "Content/Items/Door/door.png"
const DOOR_FRAME = Rect2(0, 0, 49, 416)           # Sprite двери: верхняя и нижняя скобы (depth 0.51)
const DOOR_TRACK = Rect2(49, 0, 49, 416)           # DecorativeSprite: тёмный проём за створкой (depth 0.89 — позади)
const DOOR_PANEL = Rect2(158, 0, 42, 416)
const DOOR_BROKEN = Rect2(271, 0, 121, 416)
const DOOR_SOUNDS = ["Content/Items/Door/Door1.ogg", "Content/Items/Door/Door2.ogg", "Content/Items/Door/Door3.ogg", "Content/Items/Door/Door4.ogg"]
const DOOR_BREAK_SOUNDS = ["Content/Items/Door/DoorBreak1.ogg", "Content/Items/Door/DoorBreak2.ogg"]
const DOOR_DAMAGED_THRESHOLD = 2.0            # ondamagedthreshold: слабее — без звука
const WALL_TEXTURE = "Content/Map/LargeInsideWalls.png"
const WALL_Y_RECT = Rect2(928, 272, 96, 1024)
const WALL_X_RECT = Rect2(0, 0, 1024, 96)
const DAMAGE_TEXTURE = "Content/Map/walldamage.png"
const LAMP_TEXTURE = "Content/Items/Electricity/signalcomp.png"
const LAMP_RECT = Rect2(304, 528, 64, 96)
const LAMP_GLOW_RECT = Rect2(784, 528, 64, 96)
const LIGHT_TEXTURE = "Content/Lights/pointlight_bounce.png"
const SWITCH_TEXTURE = "Content/Items/Button/button.png"   # switch из Button/button.xml
const SWITCH_BASE = Rect2(4, 49, 22, 40)
const SWITCH_ON = Rect2(4, 89, 22, 40)
const SWITCH_OFF = Rect2(4, 9, 22, 40)
const SWITCH_SOUNDS = ["Content/Items/Button/Switch1.ogg", "Content/Items/Button/Switch2.ogg"]
const HIT_SOUNDS = ["Content/Sounds/Damage/Creak1.ogg", "Content/Sounds/Damage/Creak2.ogg", "Content/Sounds/Damage/Creak3.ogg"]
const FLOW_SOUND = "Content/Sounds/Water/FlowLarge.ogg"
const FLOOD_TIME = 5.0                        # через сколько секунд после пробоины отсек полон воды

var height := 380.0
var left := 0.0                               # внутренние края комнаты (мир)
var right := 0.0
var door := {}                                # {x, open, want, condition}
var sections: Array = []                      # {rect, damage, kind: hull/inner, hits}
var lamps: Array = []                         # x ламп
var switch_pos := Vector2.ZERO                # выключатель света на стене
var power := true
var flood := 0.0                              # 0..1 — сколько натекло
var breaches: Array = []                      # центры пробоин (мир)
var _spray := 0.0

func setup(center_x: float, room_height: float) -> void:
	height = room_height
	left = center_x - 520.0; right = center_x + 760.0
	door = {"x": center_x + 260.0, "open": 0.0, "want": 0.0, "condition": DOOR_HEALTH}
	sections.clear(); breaches.clear(); flood = 0.0; power = true
	# Стены корпуса слева и справа — столбики секций по 96 px; над дверью — внутренняя стена
	for side in [left - WALL_WIDTH, right]:
		var y = 0.0
		while y < height:
			sections.append({"rect": Rect2(side, y, WALL_WIDTH, minf(SECTION, height - y)), "damage": 0.0, "kind": "hull"})
			y += SECTION
	var y2 = DOOR_HEIGHT
	while y2 < height:
		sections.append({"rect": Rect2(door.x - WALL_WIDTH / 2.0, y2, WALL_WIDTH, minf(SECTION, height - y2)), "damage": 0.0, "kind": "inner"})
		y2 += SECTION
	# Потолок — секциями по 96 px
	var x = left - WALL_WIDTH
	while x < right + WALL_WIDTH:
		sections.append({"rect": Rect2(x, height, minf(SECTION, right + WALL_WIDTH - x), WALL_WIDTH), "damage": 0.0, "kind": "hull"})
		x += SECTION
	lamps = [left + 180.0, door.x - 180.0, door.x + 200.0, right - 160.0]
	switch_pos = Vector2(center_x - 70.0, 120.0)

static func broken(s: Dictionary) -> bool:
	return s.damage >= WALL_HEALTH

func door_broken() -> bool:
	return door.condition <= 0.0

func door_solid() -> bool:
	return not door_broken() and door.open < 0.95

func door_rect() -> Rect2:
	return Rect2(door.x - DOOR_WIDTH / 2.0, 0.0, DOOR_WIDTH, DOOR_HEIGHT * (1.0 - door.open))

func hull_breached() -> bool:
	return not breaches.is_empty()

# ---------- попадания ----------

# Первая точка, где отрезок упирается в закрытую дверь или целую секцию стены; null — пролетел
func segment_hit(from: Vector2, to: Vector2):
	var best = null; var best_d = INF
	var solids = []
	if door_solid(): solids.append({"rect": door_rect(), "door": true})
	for s in sections:
		if not broken(s): solids.append(s)
	for s in solids:
		var at = _segment_rect(from, to, s.rect)
		if at != null and from.distance_to(at) < best_d: best = at; best_d = from.distance_to(at)
	return best

static func _segment_rect(a: Vector2, b: Vector2, r: Rect2):
	if r.has_point(a): return a
	var d = b - a
	var t0 = 0.0; var t1 = 1.0
	for axis in 2:
		var lo = r.position[axis]; var hi = r.end[axis]
		if absf(d[axis]) < 0.0001:
			if a[axis] < lo or a[axis] > hi: return null
			continue
		var ta = (lo - a[axis]) / d[axis]; var tb = (hi - a[axis]) / d[axis]
		t0 = maxf(t0, minf(ta, tb)); t1 = minf(t1, maxf(ta, tb))
		if t0 > t1: return null
	return a + d * t0

# Совместимость с мишенью (DummyTarget.apply): поражения людей стенам не нужны
func apply(_afflictions: Array, _factor: float, _point: Vector2, _push := 0.0) -> void:
	pass

# Атака в точке: structuredamage — секции, itemdamage — двери. Возвращает, что задело: "door", "wall" или ""
func apply_attack(attack: Dictionary, factor: float, point: Vector2, audio = null, game := "") -> String:
	var structure = attack.get("structuredamage", "0").to_float() * factor
	var item_damage = attack.get("itemdamage", "0").to_float() * factor
	if door_solid() and door_rect().grow(4.0).has_point(point):
		damage_door(item_damage, audio, game, point)
		return "door"
	for s in sections:
		if not broken(s) and s.rect.grow(4.0).has_point(point):
			damage_section(s, structure, audio, game, point)
			return "wall"
	return ""

# Взрыв: секции в радиусе получают structuredamage × (1 − расстояние/радиус), дверь — itemdamage × 0.1 так же
func apply_explosion(pos: Vector2, range_px: float, structure: float, item_damage: float, audio = null, game := "") -> void:
	if range_px <= 0.0: return
	for s in sections:
		if broken(s): continue
		var d = _distance_to_rect(pos, s.rect)
		if d < range_px: damage_section(s, structure * (1.0 - d / range_px), audio, game, s.rect.get_center())
	if not door_broken():
		var d2 = _distance_to_rect(pos, Rect2(door.x - DOOR_WIDTH / 2.0, 0.0, DOOR_WIDTH, DOOR_HEIGHT))
		if d2 < range_px: damage_door(item_damage * DOOR_EXPLOSION_MULTIPLIER * (1.0 - d2 / range_px), audio, game, Vector2(door.x, DOOR_HEIGHT / 2.0))

static func _distance_to_rect(p: Vector2, r: Rect2) -> float:
	return p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))

func damage_section(s: Dictionary, amount: float, audio = null, game := "", at := Vector2.ZERO) -> void:
	if amount <= 0.0 or broken(s): return
	s.damage = minf(s.damage + amount, WALL_HEALTH)
	if audio and game != "": audio.play(game.path_join(HIT_SOUNDS.pick_random()), at, 1500.0, 0.6)
	if broken(s) and s.kind == "hull": breaches.append(s.rect.get_center())

func damage_door(amount: float, audio = null, game := "", at := Vector2.ZERO) -> void:
	if amount <= 0.0 or door_broken(): return
	door.condition = maxf(door.condition - amount, 0.0)
	if audio and game != "":
		if door_broken(): audio.play(game.path_join(DOOR_BREAK_SOUNDS.pick_random()), at, 2000.0, 1.0)
		elif amount >= DOOR_DAMAGED_THRESHOLD: audio.play(game.path_join(DOOR_BREAK_SOUNDS.pick_random()), at, 800.0, 0.6)

# ---------- дверь и движение ----------

func near_door(x: float) -> bool:
	return absf(x - door.x) < 110.0

func near_switch(x: float) -> bool:
	return absf(x - switch_pos.x) < 80.0 and absf(x - switch_pos.x) < absf(x - door.x)

func flip_switch_sound(audio = null, game := "") -> void:
	if audio and game != "": audio.play(game.path_join(SWITCH_SOUNDS.pick_random()), switch_pos, 250.0, 0.8)

func toggle_door(audio = null, game := "") -> void:
	if door_broken(): return
	door.want = 0.0 if door.want > 0.5 else 1.0
	if audio and game != "": audio.play(game.path_join(DOOR_SOUNDS.pick_random()), Vector2(door.x, DOOR_HEIGHT / 2.0), 500.0, 0.8)

# Куда персонаж может пройти из x в x + dx: стены корпуса (если не пробиты внизу) и закрытая дверь держат
func clamp_move(x: float, dx: float, radius := 18.0) -> float:
	var to = x + dx
	var lo = left + radius; var hi = right - radius
	if door_solid():
		if x <= door.x: hi = minf(hi, door.x - DOOR_WIDTH / 2.0 - radius)
		else: lo = maxf(lo, door.x + DOOR_WIDTH / 2.0 + radius)
	return clampf(to, lo, hi)

func update(dt: float, fx = null, game := "") -> void:
	if door.open != door.want: door.open = move_toward(door.open, door.want, dt * 2.5)
	if door_broken(): door.open = 1.0
	if hull_breached():
		flood = minf(flood + dt / FLOOD_TIME, 1.0)
		_spray -= dt
		if fx and _spray <= 0.0:
			_spray = 0.06
			for b in breaches:
				var inward = Vector2(1, 0) if b.x < left else (Vector2(-1, 0) if b.x > right else Vector2(0, -1))
				var angle = rad_to_deg(inward.angle())
				fx.emit({"particle": "watersplash", "particleamount": "2", "anglemin": str(angle - 15.0), "anglemax": str(angle + 15.0), "velocitymin": "300", "velocitymax": "520"}, b, 0.0)
		if fx and fx.audio and fx.sound_on and game != "": fx.audio.play_loop("room_flow", game.path_join(FLOW_SOUND), breaches[0], 1500.0, 0.7)

# ---------- свет ----------

func lights(light_texture: Texture2D) -> Array:
	if not power: return []
	return lamps.map(func(x): return {"pos": Vector2(x, height - 14.0), "rot": 0.0, "flip": false, "range": 800.0,
		"color": Color(1, 1, 1, 0.5), "texture": light_texture, "origin": Vector2(0.5, 0.5)})

# ---------- рисование ----------

# texture(path) → Texture2D; to_screen(мир) → экран; zoom — пикселей экрана на пиксель мира
func draw(c: CanvasItem, texture: Callable, to_screen: Callable, zoom: float, time: float) -> void:
	var walls: Texture2D = texture.call(WALL_TEXTURE)
	var cracks: Texture2D = texture.call(DAMAGE_TEXTURE)
	var outside = Color(0.01, 0.05, 0.07)
	for s in sections:
		var r: Rect2 = s.rect
		var screen = Rect2(to_screen.call(Vector2(r.position.x, r.end.y)), r.size * zoom)
		if broken(s):
			# Пробоина: видна вода снаружи, рваные края
			c.draw_rect(screen, outside if s.kind == "hull" else Color(0.03, 0.04, 0.05))
			if cracks: c.draw_texture_rect_region(cracks, screen, Rect2(fmod(r.position.x * 3.0, 900.0), fmod(r.position.y * 3.0, 900.0), r.size.x * 2.0, r.size.y * 2.0), Color(0.1, 0.1, 0.1, 0.9))
			continue
		if walls:
			var vertical = r.size.y > r.size.x
			var src: Rect2 = WALL_Y_RECT if vertical else WALL_X_RECT
			var part = Rect2(src.position, Vector2(src.size.x, minf(r.size.y * 2.0, src.size.y))) if vertical else Rect2(src.position + Vector2(fmod(r.position.x * 2.0, 800.0), 0), Vector2(minf(r.size.x * 2.0, 224.0), src.size.y))
			if not vertical: part.position.x = fposmod(part.position.x, src.size.x - part.size.x)
			c.draw_texture_rect_region(walls, screen, part)
		if s.damage > 0.0 and cracks:
			# Трещины густеют с уроном (как damageshader игры поверх walldamage.png)
			var k = s.damage / WALL_HEALTH
			c.draw_texture_rect_region(cracks, screen, Rect2(fmod(r.position.x * 3.0, 900.0), fmod(r.position.y * 3.0, 900.0), r.size.x * 2.0, r.size.y * 2.0), Color(0.05, 0.03, 0.02, 0.35 + 0.6 * k))
	_draw_door(c, texture.call(DOOR_TEXTURE), to_screen, zoom)
	var switch_tex: Texture2D = texture.call(SWITCH_TEXTURE)
	if switch_tex:
		var s_size = SWITCH_BASE.size * zoom
		var s_at = to_screen.call(switch_pos) - s_size / 2.0
		c.draw_texture_rect_region(switch_tex, Rect2(s_at, s_size), SWITCH_BASE)
		c.draw_texture_rect_region(switch_tex, Rect2(s_at, s_size), SWITCH_ON if power else SWITCH_OFF)
	var lamp: Texture2D = texture.call(LAMP_TEXTURE)
	if lamp:
		for x in lamps:
			var size = LAMP_RECT.size * 0.5 * zoom
			var at = to_screen.call(Vector2(x, height)) - Vector2(size.x / 2.0, 0)
			c.draw_texture_rect_region(lamp, Rect2(at, size), LAMP_RECT)
			if power: c.draw_texture_rect_region(lamp, Rect2(at, size), LAMP_GLOW_RECT, Color(1, 1, 1, 0.8))
	# Вода от пробоины поднимается снизу
	if flood > 0.0 and flood < 1.0:
		var top = to_screen.call(Vector2(left - WALL_WIDTH, height * flood))
		var bottom = to_screen.call(Vector2(right + WALL_WIDTH, 0.0))
		c.draw_rect(Rect2(top, bottom - top), Color(0.1, 0.35, 0.45, 0.35))

func _draw_door(c: CanvasItem, tex: Texture2D, to_screen: Callable, zoom: float) -> void:
	if tex == null: return
	var top = to_screen.call(Vector2(door.x, DOOR_HEIGHT))
	var frame_size = DOOR_FRAME.size * 0.5 * zoom
	if door_broken():
		var broken_size = DOOR_BROKEN.size * 0.5 * zoom
		c.draw_texture_rect_region(tex, Rect2(top - Vector2(broken_size.x / 2.0, 0), broken_size), DOOR_BROKEN)
		return
	c.draw_texture_rect_region(tex, Rect2(top - Vector2(frame_size.x / 2.0, 0), frame_size), DOOR_TRACK)
	c.draw_texture_rect_region(tex, Rect2(top - Vector2(frame_size.x / 2.0, 0), frame_size), DOOR_FRAME)
	# Створка уезжает вверх в раму: видна нижняя часть
	var visible = 1.0 - door.open
	if visible > 0.01:
		var panel_size = DOOR_PANEL.size * 0.5 * zoom
		var src = Rect2(DOOR_PANEL.position + Vector2(0, DOOR_PANEL.size.y * door.open), Vector2(DOOR_PANEL.size.x, DOOR_PANEL.size.y * visible))
		var tint = Color.WHITE.lerp(Color(1.0, 0.55, 0.45), 1.0 - door.condition / DOOR_HEALTH)
		c.draw_texture_rect_region(tex, Rect2(top - Vector2(panel_size.x / 2.0, 0), Vector2(panel_size.x, panel_size.y * visible)), src, tint)

# Подписи над дверью и стенами: сколько им осталось
func draw_labels(draw_text: Callable, to_screen: Callable, character_x: float) -> void:
	if near_switch(character_x):
		draw_text.call(to_screen.call(switch_pos + Vector2(0, 40)) - Vector2(40, 0), "[E] Lights %s" % ("off" if power else "on"), UIStyle.TEXT, 12)
	elif near_door(character_x) and not door_broken():
		draw_text.call(to_screen.call(Vector2(door.x, DOOR_HEIGHT + 34.0)) - Vector2(46, 0), "[E] %s door" % ("Close" if door.want > 0.5 else "Open"), UIStyle.TEXT, 12)
	if door.condition < DOOR_HEALTH:
		draw_text.call(to_screen.call(Vector2(door.x, DOOR_HEIGHT + 18.0)) - Vector2(30, 0),
			"Broken" if door_broken() else "Door %d%%" % roundi(door.condition / DOOR_HEALTH * 100.0), UIStyle.DANGER if door_broken() else UIStyle.WARN, 11)
	for s in sections:
		if s.damage > 0.0 and not broken(s):
			draw_text.call(to_screen.call(s.rect.get_center()) - Vector2(14, 0), "%d%%" % roundi((1.0 - s.damage / WALL_HEALTH) * 100.0), UIStyle.WARN, 10)
