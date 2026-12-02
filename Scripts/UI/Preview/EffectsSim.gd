# EffectsSim.gd
# Эффекты в превью персонажа — из файлов игры: частицы (Content/Particles/ParticlePrefabs.xml), их излучатели
# из <StatusEffect>, взрывы <Explosion>, звуки <Sound>, летящие снаряды и брошенные предметы.
# Координаты — пиксели мира игры (ось Y вверх), абсолютные: персонаж уходит вперёд, а следы остаются на месте
class_name EffectsSim
extends RefCounted

const PARTICLES = "Content/Particles/ParticlePrefabs.xml"
const GRAVITY = 982.0                 # 9.82 м/с², как мир Farseer в игре
const LAUNCH_SPEED_LIMIT = 64.0 * 0.95  # NetConfig.MaxPhysicsBodyVelocity × 0.95, м/с
const MAX_PARTICLES = 1500

var game_folder := ""
var ui
var prefabs := {}               # имя частицы → описание
var particles: Array = []       # {prefab, pos, vel, rot, w, age, life, size, size_change, sprite, delay}
var projectiles: Array = []     # {item, info, pos, vel, rot, age}
var thrown: Array = []          # {item, info, pos, vel, rot, w, age, landed}
var flashes: Array = []         # вспышки света {pos, radius, age, life, color} и трассеры {pos, line_from, age, life}
var pending: Array = []         # отложенные эффекты (delay): {time, item, effect, pos, angle}
var impulses: Array = []        # взрывы для рэгдолла: {pos, range, force, falloff, stun}
var wall_x := 0.0               # мишень для снарядов (абсолютная координата)
var target                       # мешок для битья (DummyTarget) или отсек (SubRoom); null — нет: в него попадают снаряды
var underwater := false
var ceiling := INF              # потолок отсека (снаряды в него ударяются)         # персонаж в воде: у частиц своё сопротивление, у взрывов — пузыри вместо огня
var sound_on := true
var audio: GameSound             # звук как в игре: по расстоянию, под водой глуше (null — просто проиграть)
var _textures := {}
var _time := 0.0
static var _glow_texture: GradientTexture2D

static func _glow() -> GradientTexture2D:
	if _glow_texture == null:
		var gradient = Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1)); gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.35, Color(1, 1, 1, 0.35))
		_glow_texture = GradientTexture2D.new(); _glow_texture.gradient = gradient
		_glow_texture.fill = GradientTexture2D.FILL_RADIAL
		_glow_texture.fill_from = Vector2(0.5, 0.5); _glow_texture.fill_to = Vector2(1.0, 0.5)
		_glow_texture.width = 128; _glow_texture.height = 128
	return _glow_texture

# shared_prefabs — частицы уже прочитаны другим EffectsSim (превью частицы на странице), второй раз не читать
func _init(p_ui, folder: String, shared_prefabs := {}):
	ui = p_ui; game_folder = folder
	if shared_prefabs.is_empty(): _load_prefabs()
	else: prefabs = shared_prefabs

static func _attrs(parser: XMLParser) -> Dictionary:
	var out = {}
	for i in parser.get_attribute_count(): out[parser.get_attribute_name(i).to_lower()] = parser.get_attribute_value(i)
	return out

static func _vec(text: String, fallback := Vector2.ZERO) -> Vector2:
	var p = str(text).split(",")
	return Vector2(p[0].to_float(), p[1].to_float()) if p.size() >= 2 else fallback

static func _color(text: String, fallback := Color.WHITE) -> Color:
	var p = str(text).split(",")
	if p.size() < 3: return fallback
	return Color(p[0].to_float() / 255.0, p[1].to_float() / 255.0, p[2].to_float() / 255.0, (p[3].to_float() if p.size() > 3 else 255.0) / 255.0)

func texture(path: String) -> Texture2D:
	if not _textures.has(path):
		var full = path if path.is_absolute_path() else game_folder.path_join(path)
		if not FileAccess.file_exists(full): full = ui._resolve_texture_path(path)
		var image = Image.load_from_file(full) if full != "" and FileAccess.file_exists(full) else null
		_textures[path] = ImageTexture.create_from_image(image) if image else null
	return _textures[path]

# ---------- описания частиц ----------

func _load_prefabs() -> void:
	var parser = XMLParser.new()
	if parser.open(game_folder.path_join(PARTICLES)) != OK: return
	var depth = 0; var current = {}
	while parser.read() == OK:
		var node_type = parser.get_node_type()
		if node_type == XMLParser.NODE_ELEMENT_END:
			depth -= 1; continue
		if node_type != XMLParser.NODE_ELEMENT: continue
		var a = _attrs(parser)
		var tag = parser.get_node_name().to_lower()
		if depth == 1:
			current = {"name": tag, "life": a.get("lifetime", "1").to_float(), "life_min": a.get("lifetimemin", a.get("lifetime", "1")).to_float(),
				"rot_min": a.get("startrotationmin", "0").to_float(), "rot_max": a.get("startrotationmax", "0").to_float(),
				"w_min": a.get("angularvelocitymin", "0").to_float(), "w_max": a.get("angularvelocitymax", "0").to_float(),
				"to_direction": a.get("rotatetodirection", "false").to_lower() == "true", "drag": a.get("drag", "0").to_float(),
				"water_drag": a.get("waterdrag", a.get("drag", "0")).to_float(), "accel": _vec(a.get("velocitychange", "0,0")) * 100.0,
				"accel_water": _vec(a.get("velocitychangewater", a.get("velocitychange", "0,0"))) * 100.0, "collide": a.get("usecollision", "false").to_lower() == "true",
				"delete_on_collision": a.get("deleteoncollision", "false").to_lower() == "true", "restitution": a.get("restitution", "0.3").to_float(),
				"friction": a.get("friction", "0.5").to_float(), "radius": a.get("collisionradius", "1").to_float(),
				"size_min": _vec(a.get("startsizemin", "1,1"), Vector2.ONE), "size_max": _vec(a.get("startsizemax", "1,1"), Vector2.ONE),
				"grow_min": _vec(a.get("sizechangemin", "0,0")), "grow_max": _vec(a.get("sizechangemax", "0,0")), "grow_time": a.get("growtime", "0").to_float(),
				"color_start": _color(a.get("startcolor", "255,255,255,255")), "color_mid": _color(a.get("middlecolor", "255,255,255,255")),
				"color_end": _color(a.get("endcolor", "255,255,255,255")), "use_mid": a.get("usemiddlecolor", "false").to_lower() == "true",
				"additive": a.get("blendstate", "AlphaBlend").to_lower() == "additive", "anim_duration": a.get("animduration", "1").to_float(),
				"loop": a.get("loopanim", "true").to_lower() == "true", "delay_min": a.get("startdelaymin", "0").to_float(),
				"delay_max": a.get("startdelaymax", "0").to_float(), "sprites": [], "animated": null, "emitters": []}
			prefabs[tag] = current
		elif depth == 2 and not current.is_empty():
			match tag:
				"sprite":
					var region = a.get("sourcerect", "").split(",")
					current.sprites.append({"texture": a.get("texture", ""), "origin": _vec(a.get("origin", "0.5,0.5"), Vector2(0.5, 0.5)),
						"region": Rect2(region[0].to_float(), region[1].to_float(), region[2].to_float(), region[3].to_float()) if region.size() >= 4 else Rect2()})
				"animatedsprite":
					var region = a.get("sourcerect", "").split(",")
					current.animated = {"texture": a.get("texture", ""), "origin": _vec(a.get("origin", "0.5,0.5"), Vector2(0.5, 0.5)),
						"region": Rect2(region[0].to_float(), region[1].to_float(), region[2].to_float(), region[3].to_float()) if region.size() >= 4 else Rect2(),
						"columns": maxi(a.get("columns", "1").to_int(), 1), "rows": maxi(a.get("rows", "1").to_int(), 1)}
				"particleemitter": current.emitters.append(a)
		if not parser.is_empty(): depth += 1

# ---------- запуск эффектов ----------

func clear() -> void:
	particles.clear(); projectiles.clear(); thrown.clear(); flashes.clear(); pending.clear(); impulses.clear()

static func _lower(comp: CustomComponent) -> Dictionary:
	var out = {}
	for key in comp.attributes: out[key.to_lower()] = str(comp.attributes[key])
	return out

# Через сколько секунд предмет сломается сам: OnActive уменьшает condition на столько-то в секунду (запал гранаты).
# 0 — не ломается
static func fuse_time(item: ItemData) -> float:
	if not has_effects(item, ["onbroken"]): return 0.0
	for effect in status_effects(item, ["onactive"]):
		var rate = _lower(effect).get("condition", "0").to_float()
		if rate < 0.0: return 100.0 / -rate
	return 0.0

# Все <StatusEffect type="..."> предмета (в любом компоненте и глубине)
static func status_effects(item: ItemData, types: Array) -> Array:
	var out = []
	for comp in item.custom_components: _collect_effects(comp, types, out)
	return out

static func _collect_effects(comp: CustomComponent, types: Array, out: Array) -> void:
	if comp.component_name.to_lower() == "statuseffect" and _lower(comp).get("type", "").to_lower() in types: out.append(comp)
	for sub in comp.subcomponents: _collect_effects(sub, types, out)

# <StatusEffect> этих типов внутри одного компонента
static func status_effects_of(comp: CustomComponent, types: Array) -> Array:
	var out = []
	_collect_effects(comp, types, out)
	return out

static func has_effects(item: ItemData, types: Array) -> bool:
	return not status_effects(item, types).is_empty()

# Сработать эффектам предмета: частицы, взрывы, звуки (с задержкой delay — позже)
func trigger(item: ItemData, types: Array, pos: Vector2, angle: float, sound_owner: CustomComponent = null) -> void:
	for effect in status_effects(item, types):
		var delay = _lower(effect).get("delay", "0").to_float()
		if delay > 0.0: pending.append({"time": _time + delay, "effect": effect, "pos": pos, "angle": angle})
		else: _run_effect(effect, pos, angle)
	if sound_owner: _play_sounds(sound_owner, types, pos)

# Эффекты брошенного предмета; отложенные (граната с delay) срабатывают там, где он окажется
func trigger_following(item: ItemData, types: Array, entry: Dictionary, extra_delay := 0.0) -> void:
	for effect in status_effects(item, types):
		var delay = _lower(effect).get("delay", "0").to_float() + extra_delay
		if delay > 0.0: pending.append({"time": _time + delay, "effect": effect, "pos": entry.pos, "angle": 0.0, "follow": entry})
		else: _run_effect(effect, entry.pos, entry.rot)

func _run_effect(effect: CustomComponent, pos: Vector2, angle: float) -> void:
	var sounds = []
	var mode = "random"
	for sub in effect.subcomponents:
		match sub.component_name.to_lower():
			"particleemitter": emit(_lower(sub), pos, angle)
			"explosion": explode(_lower(sub), pos, explosion_stun(sub), DummyTarget.afflictions_of(sub))
			"sound":
				var a = _lower(sub); a["_key"] = str(sub.get_instance_id())
				sounds.append(a)
				if a.has("selectionmode"): mode = a.selectionmode.to_lower()
	# Как StatusEffect в игре: из нескольких <Sound> — один случайный (selectionmode="All" — все)
	if sounds.is_empty(): return
	if mode == "all":
		for a in sounds: _play(a, pos)
	else: _play(sounds.pick_random(), pos)

# Сколько секунд оглушает взрыв вплотную: <Affliction identifier="stun"> внутри или атрибут stun
static func explosion_stun(explosion: CustomComponent) -> float:
	var seconds = _lower(explosion).get("stun", "0").to_float()
	for sub in explosion.subcomponents:
		var a = _lower(sub)
		if sub.component_name.to_lower() == "affliction" and a.get("identifier", "").to_lower() == "stun":
			seconds += a.get("strength", a.get("amount", "0")).to_float()
	return seconds

# <Sound type="OnUse"> прямо в компоненте (так оружие задаёт звук выстрела)
func _play_sounds(comp: CustomComponent, types: Array, pos := Vector2.INF) -> void:
	var sounds = []
	for sub in comp.subcomponents:
		var a = _lower(sub)
		if sub.component_name.to_lower() == "sound" and a.get("type", "").to_lower() in types: sounds.append(a)
	if sounds.is_empty(): return
	var chosen = sounds.pick_random()
	chosen["_key"] = str(comp.get_instance_id()) + "|" + chosen.get("file", "")
	_play(chosen, pos)

# <Sound file range volume>: громкость по расстоянию до слушателя (range — где звук стихает), под водой глуше
func _play(a: Dictionary, pos := Vector2.INF) -> void:
	var file: String = a.get("file", "")
	if not sound_on or file == "": return
	if audio:
		if pos == Vector2.INF: pos = audio.listener
		# loop="true" (мотор скутера): один зацикленный звук, пока предметом пользуются, а не новый на каждый раз
		if a.get("loop", "false").to_lower() == "true":
			audio.play_loop(a.get("_key", file), file, pos, a.get("range", "1000").to_float(), a.get("volume", "1").to_float())
		else: audio.play(file, pos, a.get("range", "1000").to_float(), a.get("volume", "1").to_float())
		return
	if file.begins_with("Content/"):
		if FileAccess.file_exists(game_folder.path_join(file)): ui._play_audio(game_folder.path_join(file))
	else: ui._play_audio(file)

# Удар предмета о пол (Item.OnCollision): звук impactsoundtag, если скорость удара больше 1 м/с
func impact_sound(item: ItemData, pos: Vector2, speed_px: float) -> void:
	if audio == null or not sound_on or speed_px < 100.0: return
	var tag = ItemPreview._attr(item.get_general_component(), "impactsoundtag")
	if tag != "": audio.play_tag(tag, pos)

# <ParticleEmitter>: particleamount — разом, particlespersecond — тут коротко, на долю секунды
# <ParticleEmitter> прямо внутри оружия или снаряда (вспышка выстрела): частицы повёрнуты по оружию
func emit_children(comp: CustomComponent, pos: Vector2, angle: float) -> void:
	if comp == null: return
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() == "particleemitter":
			var a = _lower(sub); a["copyentityangle"] = "true"
			emit(a, pos, angle, angle)

func emit(a: Dictionary, pos: Vector2, angle: float, rotation := 0.0) -> void:
	var prefab = prefabs.get(a.get("particle", "").to_lower())
	if prefab == null: return
	var amount = a.get("particleamount", "0").to_int()
	var per_second = a.get("particlespersecond", "0").to_float()
	if amount <= 0 and per_second > 0: amount = clampi(int(per_second * 0.3), 1, 30)
	amount = clampi(amount, 0, 200)
	var copy_angle = a.get("copyentityangle", "false").to_lower() == "true"
	for i in amount:
		var deg = randf_range(a.get("anglemin", "0").to_float(), a.get("anglemax", "0").to_float())
		var direction = deg_to_rad(deg) + (angle if copy_angle else 0.0)
		var speed = randf_range(a.get("velocitymin", "0").to_float(), a.get("velocitymax", "0").to_float())
		var distance = randf_range(a.get("distancemin", "0").to_float(), a.get("distancemax", "0").to_float())
		var scale = randf_range(a.get("scalemin", "1").to_float(), a.get("scalemax", "1").to_float())
		spawn(prefab, pos + Vector2.from_angle(direction) * distance, Vector2.from_angle(direction) * speed, scale,
			a.get("lifetimemultiplier", "1").to_float(), _color(a.get("colormultiplier", "255,255,255,255")), rotation)

func spawn(prefab: Dictionary, pos: Vector2, vel: Vector2, scale := 1.0, life_multiplier := 1.0, tint := Color.WHITE, rotation := 0.0) -> void:
	if particles.size() >= MAX_PARTICLES: return
	var sprite = prefab.animated if prefab.animated != null else (prefab.sprites.pick_random() if not prefab.sprites.is_empty() else null)
	if sprite == null: return
	var t = randf()
	particles.append({"prefab": prefab, "sprite": sprite, "pos": pos, "vel": vel, "age": 0.0, "tint": tint,
		"life": (randf_range(prefab.life_min, prefab.life) if prefab.life_min > 0.0 else prefab.life) * life_multiplier, "delay": randf_range(prefab.delay_min, prefab.delay_max),
		"rot": deg_to_rad(randf_range(prefab.rot_min, prefab.rot_max)) + rotation, "w": deg_to_rad(randf_range(prefab.w_min, prefab.w_max)),
		"size": prefab.size_min.lerp(prefab.size_max, t) * scale, "grow": prefab.grow_min.lerp(prefab.grow_max, t) * scale})
	for child in prefab.emitters: emit(child, pos, 0.0)

static func _flag(a: Dictionary, key: String, default: bool) -> bool:
	return a.get(key, "true" if default else "false").to_lower() == "true"

# <Explosion>: как Explosion.ExplodeProjSpecific в игре. На каждые 40 px дальности — языки огня и дым в пределах 30 % дальности
# (дальние позже и мельче), на каждые 10 px — искры; короткая вспышка света на двойную дальность; в воде — пузыри.
# Толчок и оглушение получает рэгдолл (impulses)
func explode(a: Dictionary, pos: Vector2, stun := 0.0, afflictions := []) -> void:
	var range_px = a.get("range", "0").to_float()
	var show = not _flag(a, "abilityexplosion", false) and _flag(a, "showeffects", true)
	if _flag(a, "shockwave", show) and prefabs.has("shockwave"): spawn(prefabs.shockwave, pos, Vector2.ZERO)
	var bubbles = underwater and _flag(a, "underwaterbubble", show)
	if bubbles and prefabs.has("underwaterexplosion"):
		spawn(prefabs.underwaterexplosion, pos, Vector2.ZERO, clampf(range_px / 150.0, 0.5, 10.0))
		if not particles.is_empty(): particles.back().delay = 0.0
	if not underwater and (_flag(a, "flames", show) or _flag(a, "smoke", show)):
		var size_factor = clampf(range_px / 1000.0, 0.0, 1.0)
		# В игре Clamp(1 − расстояние, minScale, maxScale) с maxScale < minScale всегда даёт minScale
		var particle_scale = lerpf(0.2, 1.0, size_factor)
		for i in ceili(range_px * 0.025):
			var dist_factor = sqrt(randf()) if i > 0 and range_px > 100.0 else 0.0
			var at = pos + Vector2.from_angle(randf() * TAU) * range_px * dist_factor * 0.3 if i > 0 else pos
			if _flag(a, "flames", show) and prefabs.has("explosionfire"):
				var count = particles.size()
				spawn(prefabs.explosionfire, at, Vector2.ZERO, particle_scale)
				if particles.size() > count: particles.back().delay = dist_factor * size_factor
			if _flag(a, "smoke", show):
				var smoke = prefabs.get("explosionsmoke" if randf() < 0.5 else "smoke")
				if smoke: spawn(smoke, at, Vector2.ZERO)
	for i in ceili(range_px * 0.1):
		if bubbles:
			var offset = Vector2.from_angle(randf() * TAU) * randf_range(0.0, range_px * 0.5)
			if prefabs.has("risingbubbles"): spawn(prefabs.risingbubbles, pos + offset, Vector2.ZERO)
			if i < range_px * 0.02 and prefabs.has("underwaterexplosion"):
				spawn(prefabs.underwaterexplosion, pos + offset, Vector2.ZERO, clampf(range_px / 300.0, 0.5, 2.0) * randf_range(0.8, 1.2))
		if _flag(a, "sparks", show) and prefabs.has("spark"): spawn(prefabs.spark, pos, Vector2.from_angle(randf() * TAU) * randf_range(800.0, 1500.0))
		if _flag(a, "debris", false) and prefabs.has("explosiondebris"): spawn(prefabs.explosiondebris, pos, Vector2.from_angle(randf() * TAU) * randf_range(800.0, 2000.0))
	if _flag(a, "flash", show):
		var flash_range = a.get("flashrange", str(range_px * 2.0)).to_float()
		if flash_range >= 0.1:
			flashes.append({"pos": pos, "radius": flash_range, "age": 0.0, "life": maxf(a.get("flashduration", "0.05").to_float(), 0.016),
				"color": _color(a.get("flashcolor", "255,255,224,255"), Color(1.0, 1.0, 0.88))})
	impulses.append({"pos": pos, "range": range_px, "force": a.get("force", "0").to_float(), "falloff": _flag(a, "distancefalloff", true), "stun": stun,
		"afflictions": afflictions, "structuredamage": a.get("structuredamage", "0").to_float(), "itemdamage": a.get("itemdamage", "0").to_float()})

# ---------- снаряды и брошенные предметы ----------

# Снаряд (предмет с <Projectile>), как Projectile.Use/DoLaunch в игре: скорость — launchimpulse снаряда + launchimpulse оружия, м/с
# (± impulsespread), не больше 64 × 0.95 м/с; свой разброс spread; летит под действием тяжести (gravityscale тела);
# при попадании в мишень или пол — эффекты OnImpact. hitscan — луч сразу до цели (hitscancount лучей)
func launch_projectile(item: ItemData, info: Dictionary, pos: Vector2, angle: float, weapon_impulse := 0.0, damage_multiplier := 1.0) -> void:
	var projectile = {}
	var attack: Array = []
	var attack_attrs := {}
	for comp in item.custom_components:
		if comp.component_name == "Projectile":
			projectile = _lower(comp)
			for sub in comp.subcomponents:
				if sub.component_name.to_lower() == "attack": attack = DummyTarget.afflictions_of(sub); attack_attrs = _lower(sub)
	var spread = projectile.get("spread", "0").to_float()
	if _flag(projectile, "hitscan", false):
		var count = maxi(projectile.get("hitscancount", "1").to_int(), 1)
		for i in count:
			var ray = angle + deg_to_rad(float(i) - float(count - 1) / 2.0) * spread if _flag(projectile, "staticspread", false) else angle + deg_to_rad(spread * randf_range(-1.0, 1.0))
			var hit = _hit_point(pos, Vector2.from_angle(ray))
			var on_target = target.segment_hit(pos, hit) if target else null
			if on_target != null:
				hit = on_target
				target.apply(attack, damage_multiplier, hit, cos(ray) * 3.0)
				_hit_structures(attack_attrs, damage_multiplier, hit)
			flashes.append({"pos": hit, "radius": 0.0, "age": 0.0, "life": 0.08, "line_from": pos})
			trigger(item, ["onimpact"], hit, ray + PI)
		trigger(item, ["onuse"], pos, angle)
		return
	angle += deg_to_rad(spread * randf_range(-1.0, 1.0))
	var impulse_spread = projectile.get("impulsespread", "0").to_float()
	var speed = (projectile.get("launchimpulse", "10").to_float() + weapon_impulse) * (1.0 + randf_range(-impulse_spread, impulse_spread))
	speed = minf(speed, LAUNCH_SPEED_LIMIT) * 100.0
	trigger(item, ["onuse"], pos, angle)
	for comp in item.custom_components:
		if comp.component_name == "Projectile": emit_children(comp, pos, angle)
	var body = item.physics_components[0] if not item.physics_components.is_empty() else null
	var gravity_scale = _lower(body).get("gravityscale", "1").to_float() if body else 1.0
	projectiles.append({"item": item, "info": info, "pos": pos, "vel": Vector2.from_angle(angle) * speed, "rot": angle, "age": 0.0, "gravity": GRAVITY * gravity_scale,
		"attack": attack, "attack_attrs": attack_attrs, "multiplier": damage_multiplier})

# Отсек подлодки (SubRoom): снаряд бьёт дверь (itemdamage) или стену (structuredamage)
func _hit_structures(attrs: Dictionary, multiplier: float, point: Vector2) -> void:
	if target and target.has_method("apply_attack"): target.apply_attack(attrs, multiplier, point, audio if sound_on else null, game_folder)

func _hit_point(pos: Vector2, direction: Vector2) -> Vector2:
	var to_wall = (wall_x - pos.x) / direction.x if direction.x > 0.001 else INF
	var to_floor = -pos.y / direction.y if direction.y < -0.001 else ((ceiling - pos.y) / direction.y if direction.y > 0.001 else INF)
	return pos + direction * minf(minf(to_wall, to_floor), 3000.0)

# Бросок: предмет летит по дуге, отскакивает от пола; OnImpact — при первом ударе
func throw_item(item: ItemData, info: Dictionary, pos: Vector2, vel: Vector2, rot: float, inst = null) -> void:
	thrown.append({"item": item, "info": info, "pos": pos, "vel": vel, "rot": rot, "w": -6.0, "age": 0.0, "hit": false, "inst": inst})

# ---------- шаг ----------

func update(dt: float) -> void:
	if audio: audio.update_loops()
	_time += dt
	for p in pending.duplicate():
		if _time >= p.time:
			pending.erase(p)
			var at = p.pos
			if p.has("follow") and thrown.has(p.follow): at = p.follow.pos
			_run_effect(p.effect, at, p.angle)
	for p in particles:
		if p.delay > 0.0: p.delay -= dt; continue
		p.age += dt
		var prefab = p.prefab
		p.vel += (prefab.accel_water if underwater else prefab.accel) * dt
		var drag = prefab.water_drag if underwater else prefab.drag
		if drag > 0.0: p.vel *= 1.0 / (1.0 + drag * dt)
		p.pos += p.vel * dt
		p.rot += p.w * dt
		p.size += p.grow * dt
		if prefab.collide and p.pos.y < prefab.radius * 0.5:
			if prefab.delete_on_collision: p.age = p.life
			else:
				p.pos.y = prefab.radius * 0.5
				p.vel = Vector2(p.vel.x * (1.0 - prefab.friction), -p.vel.y * prefab.restitution)
	particles = particles.filter(func(p): return p.age < p.life and p.size.x > 0.0 and p.size.y > 0.0)
	for f in flashes: f.age += dt
	flashes = flashes.filter(func(f): return f.age < f.life)

	for s in projectiles:
		s.age += dt
		s.vel.y -= s.get("gravity", GRAVITY) * dt
		var next = s.pos + s.vel * dt
		var on_target = target.segment_hit(s.pos, next) if target else null
		if on_target != null:
			target.apply(s.attack, s.multiplier, on_target, s.vel.normalized().x * 3.0)
			_hit_structures(s.get("attack_attrs", {}), s.multiplier, on_target)
			trigger(s.item, ["onimpact"], on_target, s.vel.angle() + PI)
			s.age = 99.0
			continue
		var hit = next.x >= wall_x or next.y <= 0.0 or next.y >= ceiling or s.age > 3.0
		if hit:
			var direction = s.vel.normalized()
			var point = _hit_point(s.pos, direction) if s.age <= 3.0 else next
			trigger(s.item, ["onimpact"], point, direction.angle() + PI)
			s.age = 99.0
		else:
			s.pos = next; s.rot = s.vel.angle()
	projectiles = projectiles.filter(func(s): return s.age < 99.0)

	for t in thrown:
		t.age += dt
		t.vel.y -= GRAVITY * dt
		t.pos += t.vel * dt
		t.rot += t.w * dt
		var bottom = 6.0
		if t.pos.y < bottom:
			t.pos.y = bottom
			if t.vel.y < -100.0 and _time > t.get("sound_time", -1.0) + 0.2:
				t["sound_time"] = _time
				impact_sound(t.item, t.pos, -t.vel.y)
			if not t.hit:
				t.hit = true
				trigger(t.item, ["onimpact"], t.pos, PI / 2.0)
			t.vel = Vector2(t.vel.x * 0.6, -t.vel.y * 0.3)
			t.w *= 0.5
			if absf(t.vel.y) < 30.0: t.vel.y = 0.0
	thrown = thrown.filter(func(t): return t.age < 8.0)

# Мир под персонажем сдвинули на dx пикселей — всё летящее и лежащее сдвигается так же
func shift(dx: float) -> void:
	for list in [particles, projectiles, thrown, flashes, pending, impulses]:
		for e in list:
			e.pos.x += dx
			if e.has("line_from"): e.line_from.x += dx
	wall_x += dx

# ---------- рисование ----------

# draw_sprite(info, pos, rot, scale, modulate) — функция превью; additive — рисовать только аддитивные или только обычные
func draw(canvas: CanvasItem, to_screen: Callable, zoom: float, offset_x: float, additive: bool) -> void:
	for p in particles:
		if p.delay > 0.0 or p.prefab.additive != additive: continue
		var prefab = p.prefab
		var tex = texture(p.sprite.texture)
		if tex == null: continue
		var k = clampf(p.age / maxf(p.life, 0.001), 0.0, 1.0)
		var color: Color
		if prefab.use_mid: color = prefab.color_start.lerp(prefab.color_mid, k * 2.0) if k < 0.5 else prefab.color_mid.lerp(prefab.color_end, (k - 0.5) * 2.0)
		else: color = prefab.color_start.lerp(prefab.color_end, k)
		color *= p.tint
		var region: Rect2 = p.sprite.region
		if not region.has_area(): region = Rect2(Vector2.ZERO, tex.get_size())
		if prefab.animated != null:
			var a = prefab.animated
			var frames = a.columns * a.rows
			var frame_k = p.age / maxf(prefab.anim_duration, 0.001)
			var frame = int(fposmod(frame_k, 1.0) * frames) if prefab.loop else mini(int(frame_k * frames), frames - 1)
			var cell = region.size / Vector2(a.columns, a.rows)
			region = Rect2(region.position + Vector2(frame % a.columns, frame / a.columns) * cell, cell)
		var size: Vector2 = p.size
		if prefab.grow_time > 0.0 and p.age < prefab.grow_time: size *= p.age / prefab.grow_time
		var rot = p.vel.angle() if prefab.to_direction and p.vel.length_squared() > 1.0 else p.rot
		var screen = to_screen.call(p.pos - Vector2(offset_x, 0))
		canvas.draw_set_transform(screen, -rot, size * zoom)
		canvas.draw_texture_rect_region(tex, Rect2(-p.sprite.origin * region.size, region.size), region, color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	if additive:
		for f in flashes:
			var k = 1.0 - f.age / f.life
			if f.has("line_from"):
				canvas.draw_line(to_screen.call(f.line_from - Vector2(offset_x, 0)), to_screen.call(f.pos - Vector2(offset_x, 0)), Color(1, 0.9, 0.6, k), 2.0)
			else:
				# Вспышка света (LightSource в игре): мягкий свет на radius, гаснет за flashduration
				var r = f.radius * zoom
				var c = to_screen.call(f.pos - Vector2(offset_x, 0))
				canvas.draw_texture_rect(_glow(), Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(f.get("color", Color(1.0, 0.8, 0.5)), 0.5 * k))
