# TileAnim.gd
# Маленькое живое превью на плитке части.
# fx — настоящие частицы и взрывы игры (тот же EffectsSim, что в песочнице): излучатель выпускает свои частицы по
#      своим настройкам, взрыв повторяется раз в пару секунд; камера сама подстраивается, чтобы всё помещалось.
# light — пятно цвета lightcolor, с пульсом, мерцанием и миганием по настройкам.
# Работает, только пока плитку видно
class_name TileAnim
extends Control

const BURST_EVERY = 1.2
const BLAST_EVERY = 2.2

var kind := ""                 # fx, light
var comp: CustomComponent
var ui
var fx: EffectsSim
var emitters: Array = []       # <ParticleEmitter>
var explosions: Array = []     # <Explosion>
var fallback: Texture2D        # нет частиц игры — просто картинка
var _time := 0.0
var _seed := 0.0
var _burst := 0.0
var _blast := 0.0
var _stream := {}
var _zoom := 0.4
var _center := Vector2(0, 60)
var _add: Control
var _invisible := false        # у взрыва нет ни огня, ни дыма, ни искр: в игре он только толкает
var _ring := -1.0              # возраст кольца взрыва (радиус range; видно, даже если у взрыва нет ни огня, ни дыма)

func _init(p_kind: String, p_comp: CustomComponent, p_ui = null, min_size := Vector2(64, 44), p_fallback: Texture2D = null):
	kind = p_kind; comp = p_comp; ui = p_ui; fallback = p_fallback; name = "TileAnim"
	custom_minimum_size = min_size; mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_horizontal = Control.SIZE_EXPAND_FILL; size_flags_vertical = Control.SIZE_EXPAND_FILL
	clip_contents = true
	_seed = randf() * 10.0
	if kind == "fx": _setup_fx()

# Что показывать: сам излучатель/взрыв или те, что лежат внутри эффекта
static func fx_parts(c: CustomComponent) -> Array:
	var n = c.component_name.to_lower()
	if n in ["particleemitter", "explosion"]: return [c]
	return c.subcomponents.filter(func(s): return s.component_name.to_lower() in ["particleemitter", "explosion"])

func _setup_fx() -> void:
	for c in fx_parts(comp):
		if c.component_name.to_lower() == "explosion": explosions.append(c)
		else: emitters.append(c)
	if ui and ui.preview and ui.preview.effects:
		fx = EffectsSim.new(ui, ui.preview.effects.game_folder, ui.preview.effects.prefabs)
		fx.sound_on = false
	if not explosions.is_empty():
		var r = ItemPreview._attr(explosions[0], "range", "100").to_float()
		_zoom = clampf(40.0 / maxf(r * 0.4, 1.0), 0.06, 0.6)
	_add = Control.new(); _add.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blend = CanvasItemMaterial.new(); blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; _add.material = blend
	_add.draw.connect(func(): if fx: fx.draw(_add, _to_screen, _zoom, 0.0, true))
	add_child(_add)

func _f(key: String, fallback_value: float) -> float:
	var v = ItemPreview._attr(comp, key, "")
	return v.to_float() if v.is_valid_float() else fallback_value

func _to_screen(world: Vector2) -> Vector2:
	return Vector2(size.x * 0.5 + (world.x - _center.x) * _zoom, size.y * 0.5 - (world.y - _center.y) * _zoom)

func _process(delta: float) -> void:
	if not is_visible_in_tree(): return
	_time += delta
	if kind == "fx" and fx: _step_fx(delta)
	queue_redraw()
	if _add: _add.queue_redraw()

func _step_fx(delta: float) -> void:
	var origin = Vector2(0, 60)
	_burst -= delta
	if _burst <= 0.0:
		_burst = BURST_EVERY
		for e in emitters:
			var a = EffectsSim._lower(e)
			if a.get("particleamount", "0").to_int() > 0:
				var b = a.duplicate(); b["particlespersecond"] = "0"; fx.emit(b, origin, 0.0)
	for e in emitters:
		var a = EffectsSim._lower(e)
		var pps = a.get("particlespersecond", "0").to_float()
		if pps <= 0.0: continue
		_stream[e] = _stream.get(e, 0.0) + pps * delta
		var one = a.duplicate(); one["particleamount"] = "1"; one["particlespersecond"] = "0"
		while _stream[e] >= 1.0:
			_stream[e] -= 1.0; fx.emit(one, origin, 0.0)
	_blast -= delta
	if _blast <= 0.0 and not explosions.is_empty():
		_blast = BLAST_EVERY
		var before = fx.particles.size()
		for x in explosions: fx.explode(EffectsSim._lower(x), origin)
		_invisible = fx.particles.size() == before
		_ring = 0.0
	if _ring >= 0.0: _ring += delta
	fx.update(delta)
	fx.impulses.clear()
	# Камера: всё, что сейчас летит, и половина радиуса взрыва — в кадре (сжимается быстро, растёт медленно)
	var lo = Vector2(INF, INF); var hi = Vector2(-INF, -INF)
	if not explosions.is_empty():
		var reach = Vector2.ONE * _blast_range() * 1.05
		lo = origin - reach; hi = origin + reach
	for p in fx.particles:
		if p.delay > 0.0: continue
		var r = 32.0 * maxf(p.size.x, p.size.y)
		lo = lo.min(p.pos - Vector2(r, r)); hi = hi.max(p.pos + Vector2(r, r))
	if lo.x == INF: return
	var extent = (hi - lo).max(Vector2(20, 20))
	var want = clampf(minf((size.x - 6.0) / extent.x, (size.y - 4.0) / extent.y), 0.04, 1.0)
	_zoom = lerpf(_zoom, want, 0.25 if want < _zoom else 0.03)
	_center = _center.lerp((lo + hi) / 2.0, 0.08)

func _blast_range() -> float:
	return ItemPreview._attr(explosions[0], "range", "100").to_float() if not explosions.is_empty() else 0.0

func _draw() -> void:
	match kind:
		"fx":
			if fx and not explosions.is_empty():
				# Дальность взрыва: тонкий круг всегда, и волна по нему при каждом взрыве
				var c = _to_screen(Vector2(0, 60))
				var r = maxf(_blast_range() * _zoom, 2.0)
				draw_arc(c, r, 0, TAU, 48, Color(1.0, 0.75, 0.45, 0.28), 1.0, true)
				draw_circle(c, 2.0, Color(1.0, 0.75, 0.45, 0.8))
				if _ring >= 0.0 and _ring < 1.0:
					var k = ease(_ring / 0.6, 0.4) if _ring < 0.6 else 1.0
					draw_arc(c, maxf(r * k, 1.0), 0, TAU, 48, Color(1.0, 0.8, 0.5, 0.8 * (1.0 - _ring)), 2.0, true)
				if _invisible:
					draw_string(get_theme_default_font(), Vector2(4, size.y - 3), "push only, no visuals", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(9), Color(1.0, 0.8, 0.6, 0.75))
			if fx: fx.draw(self, _to_screen, _zoom, 0.0, false)
			elif fallback:
				var s = minf(size.x, size.y) - 6.0
				draw_texture_rect(fallback, Rect2((size - Vector2(s, s)) / 2.0, Vector2(s, s)), false)
		"light": _draw_light()

# Свет: мягкое пятно цвета lightcolor с той же яркостью, что в песочнице (пульс, мерцание, мигание)
func _draw_light() -> void:
	var color = PropertyForm.parse_color(ItemPreview._attr(comp, "lightcolor", "255,255,255,255"))
	var b = 1.0 - _f("pulseamount", 0.0) * (0.5 + 0.5 * sin(_time * TAU * _f("pulsefrequency", 0.0)))
	var flicker = _f("flicker", 0.0)
	if flicker > 0.0: b *= 1.0 - (0.5 + 0.5 * sin(_time * 23.0 * _f("flickerspeed", 1.0)) * sin(_time * 7.3 + _seed)) * flicker
	var blink = _f("blinkfrequency", 0.0)
	if blink > 0.0 and fmod(_time * blink, 1.0) > 0.5: b = 0.0
	var c = size / 2.0
	var r = minf(size.x, size.y) * 0.55
	for i in 8:
		var k = 1.0 - i / 8.0
		draw_circle(c, r * k, Color(color, 0.09 * b * color.a))
	draw_circle(c, 4.0, Color(color.lightened(0.5), 0.9 * b))
