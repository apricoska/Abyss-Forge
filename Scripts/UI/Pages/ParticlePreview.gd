# ParticlePreview.gd
# Живое превью <ParticleEmitter> на его странице: частицы игры с настройками этой части — сколько разом
# (particleamount, раз в секунду), сколько в секунду (particlespersecond), углы, скорости, разброс, размер, цвет.
# Правки видны сразу: настройки читаются при каждом выпуске. Излучатель смотрит вправо (угол 0, как оружие)
class_name ParticlePreview
extends PanelContainer

const HEIGHT = 300.0
const BURST_EVERY = 1.0                 # particleamount выпускается раз в столько секунд
const FLOOR_MARGIN = 36.0

var ui
var comp: CustomComponent
var fx: EffectsSim
var zoom := 1.0
var _view: Control
var _additive: Control
var _note: Label
var _burst_timer := 0.0
var _per_second := 0.0

func _init(p_ui, p_comp: CustomComponent):
	ui = p_ui; comp = p_comp
	theme_type_variation = "Card"
	var col = UIStyle.vbox(6); add_child(col)
	_view = Control.new(); _view.custom_minimum_size = Vector2(0, HEIGHT); _view.clip_contents = true
	_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.draw.connect(_draw_view)
	col.add_child(_view)
	_additive = Control.new(); _additive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_additive.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blend = CanvasItemMaterial.new(); blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; _additive.material = blend
	_additive.draw.connect(func(): if fx: fx.draw(_additive, _to_screen, zoom, 0.0, true))
	_view.add_child(_additive)
	var row = UIStyle.hbox(10); col.add_child(row)
	var water = CheckBox.new(); water.text = "Underwater"; water.tooltip_text = "Particles move differently in water (their own drag and speed)"
	water.toggled.connect(func(on): if fx: fx.underwater = on)
	row.add_child(water)
	var zoom_label = UIStyle.label("Zoom", 12, UIStyle.TEXT_2); row.add_child(zoom_label)
	var zoom_slider = HSlider.new(); zoom_slider.min_value = 0.25; zoom_slider.max_value = 2.0; zoom_slider.step = 0.05; zoom_slider.value = 1.0
	zoom_slider.custom_minimum_size = Vector2(110, 20); zoom_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	zoom_slider.value_changed.connect(func(v): zoom = v)
	row.add_child(zoom_slider)
	row.add_child(UIStyle.button("Replay", "Clear and start again", func(): if fx: fx.particles.clear(); _burst_timer = 0.0))
	_note = UIStyle.muted("", 12); _note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_note)
	if ui.preview.ensure_rig() and ui.preview.effects:
		fx = EffectsSim.new(ui, ui.preview.effects.game_folder, ui.preview.effects.prefabs)
		fx.sound_on = false
	else:
		_note.text = "Set the Barotrauma folder to see the game's particles."

func _a(key: String, fallback := "0") -> String:
	return ItemPreview._attr(comp, key, fallback)

# Где излучатель: по центру, чуть выше пола (мировые пиксели, ось Y вверх)
func _origin() -> Vector2:
	return Vector2(0, 110)

func _to_screen(world: Vector2) -> Vector2:
	return Vector2(_view.size.x * 0.5 + world.x * zoom, _view.size.y - FLOOR_MARGIN - world.y * zoom)

func _process(delta: float) -> void:
	if fx == null or not is_visible_in_tree(): return
	var attrs = EffectsSim._lower(comp)
	var amount = _a("particleamount").to_int()
	var per_second = _a("particlespersecond").to_float()
	if not fx.prefabs.has(_a("particle", "").to_lower()):
		_note.text = "Choose a particle above to see it here." if _a("particle", "") == "" else "No particle \"%s\" in the game." % _a("particle", "")
	elif amount <= 0 and per_second <= 0.0:
		_note.text = "Particle amount and Particles per second are both 0: in the game nothing comes out. Set one of them."
	else:
		_note.text = ("%d at once every %s s" % [amount, str(BURST_EVERY)] if amount > 0 else "") + (" · " if amount > 0 and per_second > 0.0 else "") + ("%s per second" % str(per_second) if per_second > 0.0 else "")
	# Разом — particleamount раз в BURST_EVERY секунд; поток — particlespersecond (как ParticleEmitter.Emit в игре)
	if amount > 0:
		_burst_timer -= delta
		if _burst_timer <= 0.0:
			_burst_timer = BURST_EVERY
			var burst = attrs.duplicate(); burst["particlespersecond"] = "0"
			fx.emit(burst, _origin(), 0.0)
	if per_second > 0.0:
		_per_second += per_second * delta
		var one = attrs.duplicate(); one["particleamount"] = "1"; one["particlespersecond"] = "0"
		while _per_second >= 1.0:
			_per_second -= 1.0
			fx.emit(one, _origin(), 0.0)
	fx.update(delta)
	_view.queue_redraw(); _additive.queue_redraw()

func _draw_view() -> void:
	var r = Rect2(Vector2.ZERO, _view.size)
	_view.draw_rect(r, UIStyle.INPUT)
	var step = 50.0 * zoom
	var x = fposmod(_view.size.x * 0.5, step)
	while x < r.size.x:
		_view.draw_line(Vector2(x, 0), Vector2(x, r.size.y), Color(1, 1, 1, 0.04)); x += step
	var floor_y = _view.size.y - FLOOR_MARGIN
	var y = fposmod(floor_y, step)
	while y < r.size.y:
		_view.draw_line(Vector2(0, y), Vector2(r.size.x, y), Color(1, 1, 1, 0.04)); y += step
	_view.draw_rect(Rect2(0, floor_y, r.size.x, FLOOR_MARGIN), UIStyle.CARD)
	_view.draw_line(Vector2(0, floor_y), Vector2(r.size.x, floor_y), UIStyle.CARD_LINE, 2.0)
	# Излучатель и направление «вперёд» (угол 0)
	var o = _to_screen(_origin())
	_view.draw_circle(o, 4.0, UIStyle.ACCENT)
	_view.draw_line(o, o + Vector2(22, 0), Color(UIStyle.ACCENT, 0.6), 1.5)
	_view.draw_string(get_theme_default_font(), Vector2(8, 18), "1 m", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11), UIStyle.MUTED)
	_view.draw_line(Vector2(8, 24), Vector2(8 + 100.0 * zoom, 24), UIStyle.MUTED, 2.0)
	if fx: fx.draw(_view, _to_screen, zoom, 0.0, false)
