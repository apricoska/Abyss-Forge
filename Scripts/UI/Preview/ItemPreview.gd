# ItemPreview.gd
# Превью предмета — одна рисуемая поверхность с камерой (перетаскивание, колесо — масштаб к курсору, двойной щелчок — вписать).
# Режимы: Texture — сама картинка спрайта (область, точка поворота, точки рук и ствола); Character — персонаж Barotrauma
# из файлов игры держит или носит предмет; Storage — как предмет выглядит внутри контейнера или что видно внутри него;
# Dropped — предмет, лежащий на полу, с его физическим телом
class_name ItemPreview
extends Control

signal view_changed                                  # масштаб или режим изменились
signal hover_changed(texture_text: String, pivot_text: String)

enum Mode { TEXTURE, CHARACTER, STORAGE, DROPPED }
const MODE_NAMES = ["Texture", "Character", "Storage", "Dropped"]
const ZOOM_MIN = 0.05
const ZOOM_MAX = 16.0
const ALPHA_THRESHOLD = 8           # пиксели прозрачнее считаются фоном атласа
const MAX_PICK_PIXELS = 2000000     # предел заливки при выборе спрайта щелчком
const HELD_ITEM_DEPTH = 0.0175      # предмет в руке: перед правым плечом (0.02), за кистью (0.015)
# Точки предмета в пикселях спрайта от его центра (ось Y вверх): атрибут, подпись, цвет
const ITEM_POINTS = [["handle1", "Hand 1", Color(1.0, 0.35, 0.35)], ["handle2", "Hand 2", Color(0.35, 0.7, 1.0)],
	["barrelpos", "Barrel", Color(1.0, 0.65, 0.2)]]
# Элементы, которые держат в руках (все наследуют Holdable в игре)
const HOLDABLE_TYPES = ["Holdable", "MeleeWeapon", "RangedWeapon", "Throwable", "RepairTool", "MedicalTool", "WeldingTool",
	"Sprayer", "FlashLight", "Propulsion", "IdCard", "LevelResource", "GeneticMaterial", "Pickable"]

var ui
var mode := Mode.TEXTURE
var zoom := 1.0
var pan := Vector2.ZERO                # где на экране точка (0,0) мира
var _user_moved := false               # камеру двигали руками — не вписывать заново при изменении размера

# Texture: какой спрайт показан, можно ли править его область и точку поворота, чьи точки видны
var sprite: CustomComponent
var editable := false
var marker_comp: CustomComponent
var atlas: Texture2D
var atlas_image: Image
var _atlas_rgba := PackedByteArray()
var _viewed_image := ""                # просто открытая картинка (не спрайт предмета)
var pick_comp: CustomComponent
var _pick_start = null
var _pick_rect = null
var _drag := ""                        # pan / pivot / marker / pick
var _drag_marker := -1
var _hover_marker := -1
var hover_comp: CustomComponent          # настройка под мышью на странице — её точка/область мигает в превью
var hover_attr := ""
var hover_label := ""
var _markers: Array = []               # {comp, attr, label, color, pos (пиксели текстуры), relative_to: pivot|corner, base}
var _textures := {}                    # Image → ImageTexture

# Character
var rig: CharacterRig
var _rig_folder := ""
var playing := true
var time := 0.0
var effects: EffectsSim
var _additive: Control                 # слой для частиц с аддитивным смешиванием (вспышки, искры)
var _cursor_hidden := false            # курсор спрятан — вместо него прицел оружия
var play: Playground                   # режим Character — песочница
# Темнота песочницы — карта освещения, как в игре: её рисует отдельный SubViewport (темнота + свет), а сверху на сцену
# она кладётся умножением; инвентарь и прицел — ещё выше, на своём слое
var _light_viewport: SubViewport
var _light_layer: Control
var _light_overlay: TextureRect
var _hud_layer: Control
# Комната песочницы рисуется своим слоем под всем остальным, над ней — вода (искажает только стены, как в игре)
var _back_layer: Control
var _water: ColorRect
var audio: GameSound                   # звуки песочницы, как SoundPlayer игры
const AMBIENT_DARK = Color(0.06, 0.065, 0.08)
var _play_item: ItemData               # какой предмет проекта уже выдан в песочнице
var _dropped_inst: ItemInstance        # предмет в режиме Dropped (с тем, что в нём появляется само)

# Storage / Dropped
var show_character_for_size := true

func _init(p_ui):
	ui = p_ui
	clip_contents = true; focus_mode = Control.FOCUS_CLICK
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	size_flags_horizontal = Control.SIZE_EXPAND_FILL; size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(func(): if not _user_moved: fit())
	_additive = Control.new(); _additive.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_additive.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blend = CanvasItemMaterial.new(); blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; _additive.material = blend
	_additive.draw.connect(_draw_additive)
	add_child(_additive)
	_light_viewport = SubViewport.new(); _light_viewport.transparent_bg = false
	_light_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS; _light_viewport.disable_3d = true
	add_child(_light_viewport)
	var ambient = ColorRect.new(); ambient.color = AMBIENT_DARK; ambient.name = "Ambient"
	_light_viewport.add_child(ambient)
	_light_layer = Control.new(); _light_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add_blend = CanvasItemMaterial.new(); add_blend.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD; _light_layer.material = add_blend
	_light_layer.draw.connect(func(): play.draw_light_map(_light_layer))
	_light_viewport.add_child(_light_layer)
	_light_overlay = TextureRect.new(); _light_overlay.texture = _light_viewport.get_texture()
	_light_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE; _light_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_light_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _light_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	var mul_blend = CanvasItemMaterial.new(); mul_blend.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL; _light_overlay.material = mul_blend
	_light_overlay.visible = false
	add_child(_light_overlay); move_child(_light_overlay, _additive.get_index())
	_hud_layer = Control.new(); _hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud_layer.draw.connect(func(): if mode == Mode.CHARACTER: play.draw_hud(_hud_layer))
	add_child(_hud_layer)
	_back_layer = Control.new(); _back_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE; _back_layer.show_behind_parent = true
	_back_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_back_layer.draw.connect(func(): if mode == Mode.CHARACTER: play.draw_back(_back_layer))
	add_child(_back_layer); move_child(_back_layer, 0)
	_water = ColorRect.new(); _water.mouse_filter = Control.MOUSE_FILTER_IGNORE; _water.show_behind_parent = true
	_water.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); _water.visible = false
	var water_material = ShaderMaterial.new(); water_material.shader = preload("res://Scripts/UI/Preview/Water.gdshader")
	_water.material = water_material
	add_child(_water); move_child(_water, 1)
	resized.connect(_resize_light_map)
	play = Playground.new(self)
	ItemInstance.resolver = _find_item

# ---------- что показывать ----------

func set_mode(new_mode: int) -> void:
	if mode == new_mode: return
	mode = new_mode; _drag = ""; cancel_pick(); play.release(); _set_cursor_hidden(false)
	if effects: effects.clear()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if mode == Mode.TEXTURE else CanvasItem.TEXTURE_FILTER_LINEAR
	if mode in [Mode.CHARACTER, Mode.DROPPED]: ensure_rig()
	if mode == Mode.CHARACTER and rig and _play_item == null: play.reset()
	set_process(mode in [Mode.CHARACTER, Mode.DROPPED])
	_user_moved = false; fit(); view_changed.emit()

# Режим и почему он недоступен ("" — доступен)
func mode_unavailable_reason(m: int) -> String:
	match m:
		Mode.CHARACTER:
			if not ensure_rig(): return "Set the Barotrauma folder (Project > Edit Barotrauma Path) to see the item on a character."
		Mode.STORAGE:
			if not is_storable(ui.current_item):
				return "Nothing to show: the item can't be picked up, so it can't go into containers. What's inside the item itself is in Character."
	return ""

func ensure_rig() -> bool:
	var folder = ui.game_folder()
	if rig and folder == _rig_folder: return true
	_rig_folder = folder; rig = CharacterRig.load_from(folder)
	effects = EffectsSim.new(ui, folder) if rig else null
	if effects:
		if audio == null: audio = GameSound.new(ui, self)
		effects.audio = audio
		effects.sound_on = ui.user_settings.sandbox_sounds
	return rig != null

# Спрайт для режима Texture; p_editable — область и точку поворота можно двигать; p_marker_comp — чьи точки рук/ствола показать
func show_sprite(comp: CustomComponent, p_editable: bool, p_marker_comp: CustomComponent = null) -> bool:
	cancel_pick()
	var previous = atlas_image
	sprite = comp; editable = p_editable and comp != null; marker_comp = p_marker_comp; _viewed_image = ""
	_load_atlas()
	_rebuild_markers()
	if atlas_image != previous or not _user_moved: _user_moved = false; fit()
	queue_redraw()
	return atlas != null

# Просто посмотреть картинку (меню превью): ничего в предмете не меняется
func show_image(path: String) -> bool:
	var image = ui._load_image_cached(path)
	if not image: return false
	cancel_pick(); sprite = null; editable = false; marker_comp = null; _markers.clear()
	_viewed_image = path; _set_atlas(image)
	set_mode(Mode.TEXTURE); _user_moved = false; fit(); queue_redraw()
	return true

func clear() -> void:
	cancel_pick(); sprite = null; editable = false; marker_comp = null; _viewed_image = ""
	_set_atlas(null); _markers.clear(); queue_redraw()

# Данные предмета изменились (область, точки, текстура): перечитать и перерисовать
func refresh() -> void:
	if _viewed_image == "": _load_atlas()
	_rebuild_markers(); queue_redraw()

func _load_atlas() -> void:
	var path = ui._resolve_texture_path(str(sprite.attributes.get("texture", ""))) if sprite else ""
	_set_atlas(ui._load_image_cached(path) if path != "" else null)

func _set_atlas(image: Image) -> void:
	if image == atlas_image: return
	atlas_image = image; _atlas_rgba = PackedByteArray()
	atlas = _texture(image) if image else null

func _texture(image: Image) -> Texture2D:
	if image == null: return null
	var key = image.get_instance_id()
	if not _textures.has(key): _textures[key] = ImageTexture.create_from_image(image)
	return _textures[key]

# ---------- камера ----------

func _scene_mode() -> bool:
	return mode != Mode.TEXTURE

# Мир → экран. В Texture мир — пиксели картинки (Y вниз), в остальных режимах — пиксели мира игры (Y вверх)
func to_screen(p: Vector2) -> Vector2:
	return pan + (Vector2(p.x, -p.y) if _scene_mode() else p) * zoom

func to_world(s: Vector2) -> Vector2:
	var p = (s - pan) / zoom
	return Vector2(p.x, -p.y) if _scene_mode() else p

# Пиксель картинки под точкой экрана (с запасом на погрешность: 1.9999 — это пиксель 2)
func _pixel(s: Vector2) -> Vector2:
	return (to_world(s) + Vector2(0.001, 0.001)).floor()

func zoom_at(screen_point: Vector2, factor: float) -> void:
	var new_zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	pan = screen_point - (screen_point - pan) * (new_zoom / zoom)
	zoom = new_zoom; _user_moved = true
	queue_redraw(); view_changed.emit()

# Вписать в окно то, что показывает режим
func fit() -> void:
	if size.x < 20 or size.y < 20: return
	var bounds = _content_bounds()   # в экранной ориентации (Y вниз)
	if bounds.size.x <= 0 or bounds.size.y <= 0: bounds = Rect2(-100, -100, 200, 200)
	var view = _view_size()
	zoom = clampf(minf(view.x / bounds.size.x, maxf(view.y, 40.0) / bounds.size.y) * 0.85, ZOOM_MIN, 8.0)
	pan = view / 2 - bounds.get_center() * zoom + Vector2(0, 14 if mode == Mode.STORAGE else 0)
	queue_redraw(); view_changed.emit()

func _content_bounds() -> Rect2:
	match mode:
		Mode.TEXTURE:
			if not atlas: return Rect2()
			var area = _area()
			return area.grow(maxf(area.size.x, area.size.y) * 0.1) if sprite and area.has_area() else Rect2(Vector2.ZERO, atlas.get_size())
		Mode.CHARACTER: return Rect2(-260, -Playground.ROOM_HEIGHT - 50, 520, Playground.ROOM_HEIGHT + 190)
		Mode.STORAGE: return _storage_bounds()
		Mode.DROPPED: return _dropped_bounds()
	return Rect2()

# ---------- область спрайта и точки ----------

func _area() -> Rect2:
	if not sprite or not atlas: return Rect2()
	var rect = _parse_rect(str(sprite.attributes.get("sourcerect", "")))
	return rect if rect.has_area() else Rect2(Vector2.ZERO, atlas.get_size())

func pivot_point() -> Vector2:
	var area = _area()
	return area.position + _parse_vec(str(sprite.attributes.get("origin", "0.5,0.5")), Vector2(0.5, 0.5)) * area.size if sprite else Vector2.ZERO

static func _parse_rect(text: String) -> Rect2:
	var parts = text.split(",")
	if parts.size() >= 4:
		var rect = Rect2(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float())
		if rect.size.x > 0 and rect.size.y > 0: return rect
	return Rect2()

static func _parse_vec(text: String, fallback := Vector2.ZERO) -> Vector2:
	var parts = text.split(",")
	return Vector2(parts[0].to_float(), parts[1].to_float()) if parts.size() >= 2 else fallback

static func _attr(comp: CustomComponent, key: String, fallback := "") -> String:
	for k in comp.attributes:
		if k.to_lower() == key: return str(comp.attributes[k])
	return fallback

static func _attr_key(comp: CustomComponent, key: String) -> String:
	for k in comp.attributes:
		if k.to_lower() == key: return k
	return key

# Точки компонента, заданные относительно спрайта: руки и ствол — от точки поворота, позиции предметов внутри — от левого верхнего угла
func _rebuild_markers() -> void:
	_markers.clear(); _hover_marker = -1
	if marker_comp and sprite and atlas: _collect_markers(marker_comp)

func _collect_markers(comp: CustomComponent) -> void:
	for point in ITEM_POINTS:
		var key = _attr_key(comp, point[0])
		if comp.attributes.has(key):
			var v = _parse_vec(str(comp.attributes[key]))
			_markers.append({"comp": comp, "attr": key, "label": point[1], "color": point[2], "relative_to": "pivot", "base": Vector2.ZERO,
				"pos": pivot_point() + Vector2(v.x, -v.y)})
	if comp.component_name == "ItemContainer":
		var item_key = _attr_key(comp, "itempos")
		if comp.attributes.has(item_key):
			var first = _parse_vec(str(comp.attributes[item_key]))
			var corner = _area().position
			_markers.append({"comp": comp, "attr": item_key, "label": "Items inside", "color": Color.CYAN, "relative_to": "corner", "base": Vector2.ZERO,
				"pos": corner + Vector2(first.x, -first.y)})
			var interval_key = _attr_key(comp, "iteminterval")
			if comp.attributes.has(interval_key):
				var step = _parse_vec(str(comp.attributes[interval_key]))
				_markers.append({"comp": comp, "attr": interval_key, "label": "Next item", "color": Color.MAGENTA, "relative_to": "corner", "base": first,
					"pos": corner + Vector2(first.x + step.x, -(first.y + step.y))})
	for sub in comp.subcomponents: _collect_markers(sub)

func has_markers(comp: CustomComponent) -> bool:
	if comp == null: return false
	for point in ITEM_POINTS:
		if comp.attributes.has(_attr_key(comp, point[0])): return true
	if comp.component_name == "ItemContainer" and comp.attributes.has(_attr_key(comp, "itempos")): return true
	for sub in comp.subcomponents:
		if has_markers(sub): return true
	return false

func marker_count() -> int:
	return _markers.size()

# ---------- выбор области на атласе ----------

func start_pick(comp: CustomComponent) -> void:
	pick_comp = comp; _pick_start = null; _pick_rect = null
	mouse_default_cursor_shape = Control.CURSOR_CROSS; queue_redraw()

func cancel_pick() -> void:
	pick_comp = null; _pick_start = null; _pick_rect = null
	mouse_default_cursor_shape = Control.CURSOR_ARROW; queue_redraw()

# Рамка непрозрачных пикселей, связанных с точкой (соседи по 8 направлениям)
func detect_sprite_area(pos: Vector2) -> Rect2:
	if not atlas_image: return Rect2()
	var width = atlas_image.get_width(); var height = atlas_image.get_height()
	var x0 = int(pos.x); var y0 = int(pos.y)
	if x0 < 0 or y0 < 0 or x0 >= width or y0 >= height: return Rect2()
	if _atlas_rgba.is_empty():
		var rgba = atlas_image.duplicate(); rgba.convert(Image.FORMAT_RGBA8); _atlas_rgba = rgba.get_data()
	var start = y0 * width + x0
	if _atlas_rgba[start * 4 + 3] <= ALPHA_THRESHOLD: return Rect2()

	var visited = PackedByteArray(); visited.resize(width * height); visited[start] = 1
	var stack = PackedInt32Array([start])
	var min_x = x0; var max_x = x0; var min_y = y0; var max_y = y0
	var count = 0
	while not stack.is_empty() and count < MAX_PICK_PIXELS:
		var index = stack[stack.size() - 1]; stack.remove_at(stack.size() - 1); count += 1
		var x = index % width; var y = index / width
		min_x = mini(min_x, x); max_x = maxi(max_x, x); min_y = mini(min_y, y); max_y = maxi(max_y, y)
		for dy in [-1, 0, 1]:
			var ny = y + dy
			if ny < 0 or ny >= height: continue
			for dx in [-1, 0, 1]:
				var nx = x + dx
				if nx < 0 or nx >= width: continue
				var neighbor = ny * width + nx
				if visited[neighbor] == 0 and _atlas_rgba[neighbor * 4 + 3] > ALPHA_THRESHOLD:
					visited[neighbor] = 1; stack.append(neighbor)
	return Rect2(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)

func _finish_pick(texture_pos: Vector2) -> void:
	var dragged = Rect2(_pick_start, texture_pos - _pick_start).abs()
	var rect = Rect2(dragged.position, dragged.size + Vector2.ONE) if dragged.size.x >= 3 or dragged.size.y >= 3 else detect_sprite_area(texture_pos)
	if atlas_image: rect = rect.intersection(Rect2(Vector2.ZERO, atlas_image.get_size()))
	var comp = pick_comp
	cancel_pick()
	if rect.has_area(): ui._set_sprite_attribute(comp, "sourcerect", ItemData.rect_to_sourcerect(rect))
	else: ui.set_preview_hint("No sprite there. Click a non-transparent pixel or drag a box.")

# ---------- мышь ----------

func _gui_input(event: InputEvent) -> void:
	if mode == Mode.CHARACTER and rig:
		if event is InputEventMouseButton and event.pressed: grab_focus()
		var wheel = event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_MIDDLE]
		if not wheel and play.input(event):
			accept_event(); return
	if event is InputEventMouseButton:
		_mouse_button(event)
	elif event is InputEventMouseMotion:
		_mouse_motion(event)

func _mouse_button(event: InputEventMouseButton) -> void:
	if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP: zoom_at(event.position, 1.15); accept_event(); return
	if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom_at(event.position, 1.0 / 1.15); accept_event(); return
	if event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT]:
		_drag = "pan" if event.pressed else ""
		accept_event(); return
	if event.button_index != MOUSE_BUTTON_LEFT: return
	accept_event()
	if event.pressed and event.double_click and pick_comp == null: _user_moved = false; fit(); return
	var world = to_world(event.position)
	if event.pressed:
		grab_focus()
		if mode == Mode.TEXTURE and pick_comp != null and atlas:
			_drag = "pick"; _pick_start = _pixel(event.position); _pick_rect = null
		elif mode == Mode.TEXTURE and editable and sprite and atlas and event.position.distance_to(to_screen(pivot_point())) <= 9.0:
			_drag = "pivot"
		elif mode == Mode.TEXTURE and _marker_at(event.position) >= 0:
			_drag = "marker"; _drag_marker = _marker_at(event.position)
		else: _drag = "pan"
	else:
		if _drag == "pick" and _pick_start != null: _finish_pick(_pixel(event.position))
		elif _drag in ["pivot", "marker"]: ui._maybe_take_snapshot()
		_drag = ""; _drag_marker = -1; queue_redraw()

func _mouse_motion(event: InputEventMouseMotion) -> void:
	var world = to_world(event.position)
	match _drag:
		"pan":
			if mode == Mode.CHARACTER: play.camera_offset += Vector2(-event.relative.x, event.relative.y) / zoom
			else: pan += event.relative; _user_moved = true; queue_redraw()
		"pick":
			_pick_rect = Rect2(_pick_start, _pixel(event.position) - _pick_start).abs(); _pick_rect.size += Vector2.ONE; queue_redraw()
		"pivot":
			var area = _area()
			var origin = ((world - area.position) / area.size).snapped(Vector2(0.01, 0.01))
			ui._set_attribute_from_preview(sprite, "origin", "%s,%s" % [XMLGenerator._format_number_for_export(origin.x), XMLGenerator._format_number_for_export(origin.y)])
		"marker":
			_move_marker(_drag_marker, world)
	if _drag == "":
		var hovered = _marker_at(event.position) if mode == Mode.TEXTURE else -1
		if hovered != _hover_marker: _hover_marker = hovered; queue_redraw()
		var over_pivot = mode == Mode.TEXTURE and editable and sprite and atlas and event.position.distance_to(to_screen(pivot_point())) <= 9.0
		mouse_default_cursor_shape = Control.CURSOR_CROSS if pick_comp else (Control.CURSOR_MOVE if hovered >= 0 or over_pivot else Control.CURSOR_ARROW)
	_emit_hover(world)

func _emit_hover(world: Vector2) -> void:
	if mode == Mode.TEXTURE and atlas:
		var size_px = atlas.get_size()
		var inside = world.x >= 0 and world.y >= 0 and world.x < size_px.x and world.y < size_px.y
		var from_pivot = (world - pivot_point()).floor() if sprite else Vector2.ZERO
		hover_changed.emit("%d, %d%s" % [int(world.x), int(world.y), "" if inside else " (outside)"],
			"%d, %d" % [int(from_pivot.x), int(-from_pivot.y)] if sprite else "-")
	else: hover_changed.emit("-", "-")

func _marker_at(screen_pos: Vector2) -> int:
	for i in range(_markers.size() - 1, -1, -1):
		if screen_pos.distance_to(to_screen(_markers[i].pos)) <= 9.0: return i
	return -1

func _move_marker(index: int, world: Vector2) -> void:
	if index < 0 or index >= _markers.size(): return
	var m = _markers[index]
	var origin = pivot_point() if m.relative_to == "pivot" else _area().position
	var v = (world - origin).round()
	v = Vector2(v.x, -v.y) - m.base
	ui._set_attribute_from_preview(m.comp, m.attr, "%s,%s" % [XMLGenerator._format_number_for_export(v.x), XMLGenerator._format_number_for_export(v.y)])

func _notification(what: int) -> void:
	# Кнопки «отпускаются», если превью потеряло фокус, скрылось или окно ушло на задний план
	if what in [NOTIFICATION_FOCUS_EXIT, NOTIFICATION_EXIT_TREE, NOTIFICATION_APPLICATION_FOCUS_OUT] or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		if play: play.release()
		_set_cursor_hidden(false)

# Текстура из панели Assets, брошенная на превью, — картинка спрайта предмета
func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not data is Dictionary: return false
	if data.has("game_item"): return mode == Mode.CHARACTER and play.rig() != null
	return data.get("kind", "") == "texture" and mode == Mode.TEXTURE

# Предмет из Library: на инвентарь — в руки/слот, на сцену — падает на пол там, где бросили
func _drop_data(at: Vector2, data: Variant) -> void:
	if data.has("game_item"):
		var item = _find_item(data.game_item)
		if item: play.drop_game_item(item, at)
		grab_focus()
		return
	ui.use_texture_as_sprite(data.reference, data.asset)

# Мышь над строкой настройки: её точка (рука, ствол…), область или точка поворота спрайта подсвечивается
func hover_setting(comp: CustomComponent, attr: String, label: String) -> void:
	hover_comp = comp; hover_attr = attr.to_lower(); hover_label = label
	queue_redraw()

func _hover_pulse() -> float:
	return 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 7.0)

func _process(delta: float) -> void:
	if hover_attr != "" and mode == Mode.TEXTURE: queue_redraw()
	if mode not in [Mode.CHARACTER, Mode.DROPPED]: return
	if playing and ensure_rig():
		time += delta
		if mode == Mode.CHARACTER:
			play.update(delta)
		else:
			rig.advance(delta, {"animation": "stand"})
	_set_cursor_hidden(mode == Mode.CHARACTER and play.wants_hidden_cursor() and is_visible_in_tree() and Rect2(Vector2.ZERO, size).has_point(get_local_mouse_position()))
	var lights_on = mode == Mode.CHARACTER and play.uses_light_map()
	_light_overlay.visible = lights_on
	if lights_on: (_light_viewport.get_node("Ambient") as ColorRect).color = play.light_ambient()
	if lights_on: _light_layer.queue_redraw()
	_water.visible = mode == Mode.CHARACTER and play.flooded and play.rig() != null
	if _water.visible: play.set_water_uniforms(_water.material)
	queue_redraw(); _additive.queue_redraw(); _hud_layer.queue_redraw(); _back_layer.queue_redraw()

func _resize_light_map() -> void:
	_light_viewport.size = Vector2i(maxi(int(size.x), 1), maxi(int(size.y), 1))
	_light_layer.size = size
	_light_viewport.get_node("Ambient").size = size

func _set_cursor_hidden(hide: bool) -> void:
	if hide == _cursor_hidden: return
	_cursor_hidden = hide
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if hide else Input.MOUSE_MODE_VISIBLE

# ---------- управление предметом (по Holdable / RangedWeapon / MeleeWeapon / Throwable игры) ----------

# Разброс оружия, рад: spread, а без навыка — unskilledspread (RangedWeapon.GetSpread)
# RangedWeapon.GetSpread: от spread к unskilledspread по доле неудачи (квадрат 1 − DegreeOfSuccess)
func weapon_spread(item: ItemData, failure := 0.0) -> float:
	var gun = _component(item, "RangedWeapon")
	if gun == null: return 0.0
	return deg_to_rad(lerpf(_attr(gun, "spread", "0").to_float(), _attr(gun, "unskilledspread", "0").to_float(), clampf(failure, 0.0, 1.0)))

# Компонент, чьи эффекты OnUse и звуки срабатывают от левой кнопки
func _use_component(item: ItemData) -> CustomComponent:
	for comp in item.custom_components:
		if not EffectsSim.status_effects_of(comp, ["onuse"]).is_empty(): return comp
	return hold_data(item).get("comp")

# Нужно ли держать правую кнопку, чтобы левая сработала: оружию — да (если requireaimtouse не false), броску — всегда,
# предмету в руках (Holdable) — да, остальным — только с requireaimtouse="true"
func needs_aim(item: ItemData) -> bool:
	var setting = _attr(item.get_general_component(), "requireaimtouse").to_lower()
	match use_kind(item):
		"fire", "swing": return setting != "false"
		"throw": return true
		"consume":
			var comp = _use_component(item)
			return setting == "true" or (comp != null and comp.component_name in HOLDABLE_TYPES)
	return false

func _component(item: ItemData, component_name: String) -> CustomComponent:
	for comp in item.custom_components:
		if comp.component_name == component_name: return comp
	return null

# Патрон оружия без своего контейнера: из <Containable items> / <RequiredItems items> — предмет проекта или игры
# с таким ID или тегом. Магазин без <Projectile> — смотрим, что лежит в нём
func find_ammo(item: ItemData, depth := 0) -> ItemData:
	var wanted = []
	for comp in item.custom_components: _collect_ammo_ids(comp, wanted)
	for id in wanted:
		var found = _find_item(id)
		if found == null or found == item: continue
		if _component(found, "Projectile") or depth >= 1: return found
		var inner = find_ammo(found, depth + 1)
		return inner if inner else found
	return null

func _collect_ammo_ids(comp: CustomComponent, out: Array) -> void:
	if comp.component_name.to_lower() in ["containable", "requireditems"]:
		for key in ["items", "identifiers", "identifier"]:
			for id in _attr(comp, key).split(",", false):
				if id.strip_edges() not in out: out.append(id.strip_edges())
	for sub in comp.subcomponents: _collect_ammo_ids(sub, out)

func _find_item(id: String) -> ItemData:
	for other in ui.current_project.items:
		if other.identifier == id: return other
	for other in ui.current_project.items:
		if id in Array(str(other.get_general_component().attributes.get("tags", "")).split(",")).map(func(t): return t.strip_edges()): return other
	var catalog = VanillaCatalog.for_folder(_rig_folder)
	return catalog.find(id) if catalog and catalog.is_loaded else null

# ---------- рисование ----------

func _draw() -> void:
	if mode != Mode.CHARACTER: draw_rect(Rect2(Vector2.ZERO, size), UIStyle.BG)
	match mode:
		Mode.TEXTURE: _draw_texture_mode()
		Mode.CHARACTER: play.draw()
		Mode.STORAGE: _draw_storage_mode()
		Mode.DROPPED: _draw_dropped_mode()

func _font() -> Font:
	return get_theme_default_font()

func _text(pos: Vector2, text: String, color: Color, font_size := 12) -> void:
	draw_string_outline(_font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(font_size), 4, Color(0, 0, 0, 0.85))
	draw_string(_font(), pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(font_size), color)

func _empty(text: String) -> void:
	var width = size.x - 40
	draw_multiline_string(_font(), Vector2(20, size.y / 2 - 10), text, HORIZONTAL_ALIGNMENT_CENTER, width, UIStyle.fs(13), -1, UIStyle.TEXT_2)

# Сетка 1 м = 100 пикселей мира (в Texture — 16 пикселей картинки); offset_x — сдвиг мира под идущим персонажем
func _draw_grid(step: float, offset_x := 0.0) -> void:
	var screen_step = step * zoom
	if screen_step < 6: return
	var color = Color(UIStyle.ACCENT, 0.06)
	var start = Vector2(fposmod(pan.x - offset_x * zoom, screen_step), fposmod(pan.y, screen_step))
	var x = start.x
	while x < size.x: draw_line(Vector2(x, 0), Vector2(x, size.y), color); x += screen_step
	var y = start.y
	while y < size.y: draw_line(Vector2(0, y), Vector2(size.x, y), color); y += screen_step

func _screen_rect(world_rect: Rect2) -> Rect2:
	return Rect2(to_screen(world_rect.position), world_rect.size * zoom)

func _draw_texture_mode() -> void:
	if not atlas:
		_empty("Choose a texture on the Looks page to see the item here." if not sprite else "This sprite has no texture yet, or the file can't be found.")
		return
	_draw_grid(16)
	var full = _screen_rect(Rect2(Vector2.ZERO, atlas.get_size()))
	draw_rect(full, Color(0, 0, 0, 0.3))
	draw_texture_rect(atlas, full, false)
	if not sprite: return
	var area = _area()
	var area_screen = _screen_rect(area)
	# Всё вне области спрайта затемнено: видно, что именно попадёт в игру
	if _pick_rect == null and pick_comp == null:
		var shade = Color(0.01, 0.05, 0.03, 0.72)
		var clip = full.intersection(area_screen) if full.intersects(area_screen) else Rect2(full.position, Vector2.ZERO)
		draw_rect(Rect2(full.position, Vector2(full.size.x, clip.position.y - full.position.y)), shade)
		draw_rect(Rect2(Vector2(full.position.x, clip.end.y), Vector2(full.size.x, full.end.y - clip.end.y)), shade)
		draw_rect(Rect2(Vector2(full.position.x, clip.position.y), Vector2(clip.position.x - full.position.x, clip.size.y)), shade)
		draw_rect(Rect2(Vector2(clip.end.x, clip.position.y), Vector2(full.end.x - clip.end.x, clip.size.y)), shade)
	var outside = not Rect2(Vector2.ZERO, atlas.get_size()).intersects(area)
	draw_rect(area_screen, UIStyle.WARN if outside else Color(UIStyle.ACCENT, 0.9 if editable else 0.5), false, 2.0)
	if _pick_rect != null:
		var pick_screen = _screen_rect(_pick_rect)
		draw_rect(pick_screen, Color(UIStyle.ACCENT, 0.15)); draw_rect(pick_screen, UIStyle.ACCENT, false, 2.0)

	var pivot = to_screen(pivot_point())
	if editable:
		draw_circle(pivot, 7, Color(0.1, 0.1, 0.1)); draw_circle(pivot, 5.5, Color(1.0, 0.6, 0.15))
	else:
		draw_line(pivot - Vector2(5, 0), pivot + Vector2(5, 0), Color(1.0, 0.6, 0.15, 0.8), 1.5)
		draw_line(pivot - Vector2(0, 5), pivot + Vector2(0, 5), Color(1.0, 0.6, 0.15, 0.8), 1.5)
	# Настройка под мышью на странице: область, точка поворота или её точка — мигает
	if hover_attr != "" and hover_comp != null:
		var k = _hover_pulse()
		if hover_comp == sprite and hover_attr == "sourcerect":
			draw_rect(area_screen.grow(2 + 3 * k), Color(UIStyle.ACCENT, 0.4 + 0.6 * k), false, 3.0)
			_text(area_screen.position + Vector2(0, -8), hover_label, UIStyle.ACCENT)
		elif hover_comp == sprite and hover_attr == "origin":
			draw_arc(pivot, 10 + 6 * k, 0, TAU, 32, Color(1.0, 0.6, 0.15, 0.5 + 0.5 * k), 3.0)
			_text(pivot + Vector2(14, -10), hover_label, Color(1.0, 0.6, 0.15))
		for m in _markers:
			if m.comp == hover_comp and str(m.attr).to_lower() == hover_attr:
				var mp = to_screen(m.pos)
				draw_arc(mp, 11 + 6 * k, 0, TAU, 32, Color(m.color, 0.5 + 0.5 * k), 3.0)
				draw_circle(mp, 4, m.color)
	for i in _markers.size():
		var m = _markers[i]
		var p = to_screen(m.pos)
		var color: Color = Color.WHITE if i == _hover_marker or i == _drag_marker or (m.comp == hover_comp and str(m.attr).to_lower() == hover_attr) else m.color
		draw_line(p - Vector2(7, 0), p + Vector2(7, 0), Color.BLACK, 4.0); draw_line(p - Vector2(0, 7), p + Vector2(0, 7), Color.BLACK, 4.0)
		draw_line(p - Vector2(7, 0), p + Vector2(7, 0), color, 2.0); draw_line(p - Vector2(0, 7), p + Vector2(0, 7), color, 2.0)
		_text(p + Vector2(10, -6), m.label, color)

# ---------- спрайты предмета в сценах ----------

# {texture, region, origin, scale} спрайта предмета; {} — нет картинки. item = null — без масштаба предмета (интерфейс)
func _sprite_info(comp: CustomComponent, item: ItemData) -> Dictionary:
	if comp == null: return {}
	var path = ui._resolve_texture_path(_attr(comp, "texture"))
	if path == "" and _rig_folder != "" and _attr(comp, "texture").begins_with("Content/"): path = _rig_folder.path_join(_attr(comp, "texture"))
	var image = ui._load_image_cached(path) if path != "" else null
	if not image: return {}
	# Как Sprite в игре: область может выходить за края картинки (там пусто), вместо неё — клетка sheetindex × sheetelementsize.
	# Атрибута scale у спрайта предмета в игре нет — размер задаёт только масштаб предмета
	var region = _parse_rect(_attr(comp, "sourcerect"))
	if _attr(comp, "sheetindex") != "":
		var cell = _parse_vec(_attr(comp, "sheetelementsize"))
		region = Rect2(_parse_vec(_attr(comp, "sheetindex")) * cell, cell)
	if not region.has_area() or not region.intersects(Rect2(Vector2.ZERO, image.get_size())): region = Rect2(Vector2.ZERO, image.get_size())
	return {"texture": _texture(image), "region": region, "origin": _parse_vec(_attr(comp, "origin", "0.5,0.5"), Vector2(0.5, 0.5)),
		"scale": item.get_scale() if item else 1.0}

# Часть области, которая есть на картинке (остальное в игре просто пустое), со сдвигом от левого верхнего угла области
func _draw_region(info: Dictionary, modulate: Color) -> void:
	var region: Rect2 = info.region
	var inside = region.intersection(Rect2(Vector2.ZERO, info.texture.get_size()))
	if not inside.has_area(): return
	draw_texture_rect_region(info.texture, Rect2(-info.origin * region.size + (inside.position - region.position), inside.size), inside, modulate)

# Спрайт интерфейса в точке экрана (точка origin спрайта — в pos)
func _draw_ui_sprite(info: Dictionary, pos: Vector2, scale: float, modulate := Color.WHITE) -> void:
	var region: Rect2 = info.region
	draw_set_transform(pos, 0.0, Vector2.ONE * scale)
	_draw_region(info, modulate)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _main_sprite(item: ItemData) -> CustomComponent:
	var comp = item.get_visual_component_by_name("Sprite")
	if comp == null and not item.visual_components.is_empty(): comp = item.visual_components[0]
	return comp

# Нарисовать спрайт с точкой origin в мировой точке pos (Y вверх), поворот rot против часовой стрелки;
# flip — отражённый (персонаж смотрит влево)
func _draw_world_sprite(info: Dictionary, pos: Vector2, rot: float, world_scale: float, modulate := Color.WHITE, flip := false) -> void:
	draw_set_transform(to_screen(pos), -rot, Vector2(-1.0 if flip else 1.0, 1.0) * world_scale * zoom)
	_draw_region(info, modulate)
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_floor(y := 0.0) -> void:
	var floor_y = to_screen(Vector2(0, y)).y
	draw_rect(Rect2(0, floor_y, size.x, size.y - floor_y), Color(0.02, 0.07, 0.05))
	draw_line(Vector2(0, floor_y), Vector2(size.x, floor_y), Color(UIStyle.ACCENT, 0.35), 2.0)

# ---------- Character ----------

# Как предмет держат: данные первого компонента, который берут в руки
func hold_data(item: ItemData) -> Dictionary:
	for comp in item.custom_components:
		var holdable = comp.component_name in HOLDABLE_TYPES or comp.attributes.has(_attr_key(comp, "handle1")) or comp.attributes.has(_attr_key(comp, "holdpos"))
		if not holdable: continue
		var handle1 = _parse_vec(_attr(comp, "handle1"))
		var slots = _attr(comp, "slots").to_lower()
		var has_handle2 = _attr(comp, "handle2") != ""
		var data = {"comp": comp, "hold_pos": _parse_vec(_attr(comp, "holdpos")), "aim_pos": _parse_vec(_attr(comp, "aimpos")),
			"handle1": handle1, "handle2": _parse_vec(_attr(comp, "handle2")) if has_handle2 else handle1,
			"hold_angle": _attr(comp, "holdangle", "0").to_float(), "aim_angle": _attr(comp, "aimangle", "0").to_float(),
			"scale": item.get_scale(), "two_handed": "righthand+lefthand" in slots or (slots == "" and has_handle2),
			"kind": "hold", "barrel": Vector2.ZERO, "reload": 1.0}
		for other in item.custom_components:
			if other.component_name == "RangedWeapon":
				data.kind = "ranged"; data.barrel = _parse_vec(_attr(other, "barrelpos")); data.reload = _attr(other, "reload", "1").to_float()
			elif other.component_name == "MeleeWeapon" and data.kind == "hold":
				data.kind = "melee"; data.reload = _attr(other, "reload", "0.5").to_float()
		return data
	return {}

func is_wearable(item: ItemData) -> bool:
	return item.custom_components.any(func(c): return c.component_name == "Wearable")

# Что делает левая кнопка с этим предметом: стреляет, бьёт, бросается, применяется (OnUse); "" — ничего
func use_kind(item: ItemData) -> String:
	if hold_data(item).is_empty(): return ""
	if _component(item, "RangedWeapon"): return "fire"
	if _component(item, "MeleeWeapon"): return "swing"
	if _component(item, "Throwable"): return "throw"
	if EffectsSim.has_effects(item, ["onuse", "onsecondaryuse"]): return "consume"
	for name in ["MedicalTool", "RepairTool", "Sprayer", "WeldingTool"]:
		if _component(item, name): return "consume"
	return ""

# Можно ли прицелиться: нужна позиция aimpos (Holdable), оружию ближнего боя — requireaimtouse, бросок — всегда
func can_aim(item: ItemData) -> bool:
	var hold = hold_data(item)
	if hold.is_empty(): return false
	match use_kind(item):
		"throw": return true
		"swing": return needs_aim(item)
	return hold.aim_pos != Vector2.ZERO

# Что делают кнопки мыши с предметом в руках: [["aim" | "use", работает, почему нет]]
func actions_for(item: ItemData) -> Array:
	var hold = hold_data(item)
	if hold.is_empty(): return []
	var kind = use_kind(item)
	var aim_why = ""
	if not can_aim(item):
		aim_why = "This weapon is used without aiming (requireaimtouse = false)." if kind == "swing" else "No aim position (aimpos): the character keeps holding it the same way."
	var use_why = "" if kind != "" else "This item does nothing when used: it has no effect with type OnUse and isn't a weapon or tool."
	return [["aim", aim_why == "", aim_why], ["use", kind != "", use_why]]

# Подсказка про управление для этого предмета
func controls_text(item: ItemData) -> String:
	var parts = ["A/D walk · Shift run · Ctrl crouch · W/S swim · E pick up · 1–0 hold · I items menu · Space ragdoll"]
	var actions = actions_for(item) if item else []
	if not actions.is_empty():
		var verbs = {"fire": "fire", "swing": "swing", "throw": "throw", "consume": "use"}
		var kind = use_kind(item)
		var mouse = ["Right mouse: aim" if actions[0][1] else "can't aim"]
		mouse.append("Left mouse: %s%s" % [verbs[kind], " (while aiming)" if needs_aim(item) else ""] if kind != "" else "Left mouse: nothing")
		parts.append(" · ".join(mouse))
	parts.append("Drag items between slots; drop ammo or a magazine on a weapon to load it; drag out to drop")
	return "\n".join(parts)

# Прицел оружия из игры: <Crosshair> и <CrosshairPointer> внутри <RangedWeapon>; {} — нет (в игре тогда обычный курсор)
func crosshair_sprites(item: ItemData) -> Dictionary:
	var gun = _component(item, "RangedWeapon") if item else null
	if gun == null: return {}
	var out = {}
	for sub in gun.subcomponents:
		var key = sub.component_name.to_lower()
		if key in ["crosshair", "crosshairpointer"]:
			var info = _sprite_info(sub, null)
			if not info.is_empty(): out[key] = info
	return out

# Снаряды, брошенные предметы и обычные (не аддитивные) частицы; origin — сдвиг мира (у песочницы 0)
func _draw_effects_alpha(origin := 0.0) -> void:
	if effects == null: return
	for shot in effects.projectiles:
		if not shot.info.is_empty(): _draw_world_sprite(shot.info, shot.pos - Vector2(origin, 0), shot.rot, shot.info.scale)
		else: draw_circle(to_screen(shot.pos - Vector2(origin, 0)), 2.0 * zoom, Color(1, 0.9, 0.6))
	for t in effects.thrown:
		if not t.info.is_empty(): _draw_world_sprite(t.info, t.pos - Vector2(origin, 0), t.rot, t.info.scale)
	effects.draw(self, to_screen, zoom, origin, false)

func _draw_additive() -> void:
	if mode != Mode.CHARACTER or effects == null or rig == null: return
	play.draw_additive(_additive)

# Спрайты <Wearable> самого предмета — в том же виде, что одежда персонажа
func item_wearables(item: ItemData) -> Array:
	var sprites = []
	for comp in item.custom_components:
		if comp.component_name != "Wearable": continue
		for sub in comp.subcomponents:
			if sub.component_name.to_lower() != "sprite": continue
			var texture_path = _attr(sub, "texture").replace("[GENDER]", "male").replace("[gender]", "male")
			var full_path = ui._resolve_texture_path(texture_path)
			if full_path == "" and _rig_folder != "" and texture_path.begins_with("Content/"): full_path = _rig_folder.path_join(texture_path)
			var image = ui._load_image_cached(full_path) if full_path != "" and FileAccess.file_exists(full_path) else null
			if not image: continue
			var attrs = {}
			for key in sub.attributes: attrs[key.to_lower()] = str(sub.attributes[key])
			sprites.append(CharacterRig.parse_wearable_sprite(attrs, full_path, _texture(image)))
	return sprites

# ---------- Storage ----------
# Предмет в контейнере, как в игре: сам контейнер (его спрайт) и предметы в нём — там, где контейнер их показывает,
# а внизу — окно его инвентаря со слотами и значками. Если предмет сам контейнер — показан он, а что в нём лежит и сколько,
# выбирается (то же содержимое видно у персонажа в руках и тратится при стрельбе); иначе — предмет внутри выбранного
# контейнера проекта или игры

const SLOT_SPRITE_RECT = Rect2(10, 6, 119, 120)   # Inventory.SlotSpriteSmall: Content/UI/InventoryUIAtlas.png
const SLOT_SIZE = 60.0                            # размер слота в игре (при масштабе интерфейса 1)
const SLOT_SPACING = 5.0
const MAX_DRAWN_INSIDE = 32                       # больше штук внутри не рисуем

var storage_index := 0                 # выбранный контейнер в списке storage_entries
var _storage_entries: Array = []       # [{container: ItemData, comp: ItemContainer, name, own, fits, need}]
var _storage_key := []

# Можно ли предмет положить в контейнер: в игре в инвентарь попадает только то, что можно взять
func is_storable(item: ItemData) -> bool:
	return not hold_data(item).is_empty() or is_wearable(item) or _component(item, "Pickable") != null

# Группы слотов, как SlotRestrictions в игре: сначала capacity слотов с правилами <Containable> самого контейнера,
# потом слоты каждого <SubContainer> со своими правилами и maxstacksize
static func slot_groups(comp: CustomComponent) -> Array:
	var stack = maxi(_attr(comp, "maxstacksize", "64").to_int(), 1)
	var groups = []
	var capacity = _attr(comp, "capacity", "5").to_int()
	if capacity > 0: groups.append({"first": 0, "count": capacity, "rules": _rules(comp), "max_stack": stack})
	var index = maxi(capacity, 0)
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() != "subcontainer": continue
		var count = maxi(_attr(sub, "capacity", "1").to_int(), 0)
		if count == 0: continue
		groups.append({"first": index, "count": count, "rules": _rules(sub), "max_stack": maxi(_attr(sub, "maxstacksize", str(stack)).to_int(), 1)})
		index += count
	return groups

static func _rules(comp: CustomComponent) -> Array:
	return comp.subcomponents.filter(func(c): return c.component_name.to_lower() == "containable")

static func container_capacity(comp: CustomComponent) -> int:
	var total = 0
	for g in slot_groups(comp): total += g.count
	return total

func _item_containers(item: ItemData) -> Array:
	return item.custom_components.filter(func(c): return c.component_name == "ItemContainer" and container_capacity(c) > 0)

static func _id_list(comp: CustomComponent, keys: Array) -> Array:
	for key in keys:
		var text = _attr(comp, key)
		if text != "": return Array(text.to_lower().split(",", false)).map(func(s): return s.strip_edges())
	return []

static func _item_names(item: ItemData) -> Array:
	var names = Array(str(item.get_general_component().attributes.get("tags", "")).to_lower().split(",", false)).map(func(s): return s.strip_edges())
	names.append(item.identifier.to_lower())
	return names

# Как RelatedItem.MatchesItem: без правил подходит всё; иначе ID или тег из items, и не из excluded...
# [подходит, правило <Containable> или null]
static func match_rule(rules: Array, item: ItemData) -> Array:
	if rules.is_empty(): return [true, null]
	var names = _item_names(item)
	for rule in rules:
		var excluded = _id_list(rule, ["excludeditems", "excludeditem", "excludedidentifiers", "excludedtags", "excludedidentifier", "excludedtag"])
		if names.any(func(n): return n in excluded): continue
		var allowed = _id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"])
		if names.any(func(n): return n in allowed): return [true, rule]
	return [false, null]

static func container_accepts(container: CustomComponent, item: ItemData) -> bool:
	return slot_groups(container).any(func(g): return match_rule(g.rules, item)[0])

static func _first_group(comp: CustomComponent, item: ItemData) -> int:
	var groups = slot_groups(comp)
	for g in groups.size():
		if match_rule(groups[g].rules, item)[0]: return g
	return 0

# Спрайт предмета внутри этого контейнера: <ContainedSprite allowedcontainertags/identifiers>, иначе обычный
func _contained_sprite_for(item: ItemData, container: ItemData) -> CustomComponent:
	var names = _item_names(container)
	for comp in item.visual_components:
		if comp.component_name != "ContainedSprite": continue
		var allowed = _id_list(comp, ["allowedcontaineridentifiers"]) + _id_list(comp, ["allowedcontainertags"])
		if names.any(func(n): return n in allowed): return comp
	return _main_sprite(item)

func _catalog() -> VanillaCatalog:
	return VanillaCatalog.for_folder(ui.game_folder())

func _display_name(item: ItemData) -> String:
	var catalog = _catalog()
	return catalog.display_name(item) if catalog and catalog.is_loaded and item in catalog.items else ui.item_display_name(item)

# Куда можно положить предмет: подходящие контейнеры проекта и игры. Первыми — те, где предмет виден (ContainedSprite
# под них, hideitems=false), и контейнер для перевозки (cargocontaineridentifier); в конце — контейнеры, которые
# показывают предметы, но этот не берут (с подсказкой, какой тег нужен). Что внутри самого предмета — в режиме Character
func storage_entries() -> Array:
	var item: ItemData = ui.current_item
	var catalog = _catalog()
	var loaded = catalog != null and catalog.is_loaded
	var key = [item, loaded, ui.current_project.items.size(), item.custom_components.size(), str(item.get_general_component().attributes.get("tags", ""))]
	if key == _storage_key: return _storage_entries
	_storage_key = key
	_storage_entries = []
	if is_storable(item):
		var cargo = _attr(item.get_general_component(), "cargocontaineridentifier").to_lower()
		# Куда предмет кладут в игре (<PreferredContainer primary="…">): при равенстве такие контейнеры — первыми
		var preferred = []
		for comp in item.custom_components:
			if comp.component_name.to_lower() == "preferredcontainer":
				for id in str(_attr(comp, "primary")).split(",", false): preferred.append(id.strip_edges().to_lower())
		var found = []; var misfits = []
		var sources = ui.current_project.items.duplicate()
		if loaded: sources += catalog.items.filter(func(c): return not c.has_meta("variant_of"))
		var seen = {}
		for other in sources:
			if other == item or seen.has(other.identifier): continue
			seen[other.identifier] = true
			var showing = null
			for comp in _item_containers(other):
				var shows = _attr(comp, "hideitems", "true").to_lower() == "false"
				if container_accepts(comp, item):
					var is_preferred = _item_names(other).any(func(n): return str(n).to_lower() in preferred)
					var score = (0 if _contained_sprite_for(item, other) != _main_sprite(item) else 8) + (0 if other.identifier.to_lower() == cargo else 4) 						+ (0 if is_preferred else 2) + (0 if shows else 1)
					found.append({"container": other, "comp": comp, "name": _display_name(other), "fits": true, "score": score})
					showing = null
					break
				if shows and showing == null: showing = comp
			if showing != null:
				var need = []
				for g in slot_groups(showing):
					for rule in g.rules: need += _id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"])
				misfits.append({"container": other, "comp": showing, "name": "%s — needs tag %s" % [_display_name(other), " or ".join(need.slice(0, 3))],
					"fits": false, "need": " or ".join(need.slice(0, 3))})
		found.sort_custom(func(a, b): return a.score < b.score or (a.score == b.score and a.name.naturalnocasecmp_to(b.name) < 0))
		misfits.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
		_storage_entries += found.slice(0, 400) + misfits.slice(0, 100)
	storage_index = clampi(storage_index, 0, maxi(_storage_entries.size() - 1, 0))
	return _storage_entries

# Выбранный контейнер с текущим предметом внутри (одна штука в подходящем слоте) — как ItemInstance
func storage_instance() -> ItemInstance:
	var entry = storage_entry()
	if entry.is_empty(): return null
	var box = ItemInstance.new(entry.container, false)
	var inst = ItemInstance.new(ui.current_item, false)
	var ci = box.comps.find(entry.comp)
	if ci >= 0 and not box.try_put(inst, ci):
		box.slots[ci][slot_groups(entry.comp)[_first_group(entry.comp, ui.current_item)].first].append(inst)
	return box

func storage_entry() -> Dictionary:
	var entries = storage_entries()
	return entries[storage_index] if not entries.is_empty() else {}

# Где рисуются предметы внутри контейнера, как ItemContainer.DrawContainedItems: [{item, info, pos, rot, behind}]
# в координатах контейнера (от его позиции, Y вверх, без поворота самого контейнера). entries — [[слот, ItemData], ...].
# У предмета с физическим телом itempos — от центра тела, у остальных — от левого верхнего угла спрайта; свой itempos
# у <Containable> — без масштаба; hide="true" — не рисовать
func contained_draws(container: ItemData, comp: CustomComponent, entries: Array) -> Array:
	var out = []
	if _attr(comp, "hideitems", "true").to_lower() != "false": return out
	var info = _sprite_info(_main_sprite(container), container)
	var scale = container.get_scale()
	var has_body = not container.physics_components.is_empty()
	var holdable = _component(container, "Holdable")
	var attachable = holdable != null and _attr(holdable, "attachable").to_lower() == "true"
	var origin = Vector2.ZERO
	if (not has_body or attachable) and not info.is_empty():
		var size_world = info.region.size * info.scale
		origin = Vector2(-size_world.x * info.origin.x, size_world.y * info.origin.y)
	var base = origin + _parse_vec(_attr(comp, "itempos")) * scale
	var interval = _parse_vec(_attr(comp, "iteminterval")) * scale
	var per_row = maxi(_attr(comp, "itemsperrow", "100").to_int(), 1)
	var container_depth = _attr(_main_sprite(container), "depth", "0.5").to_float() if _main_sprite(container) else 0.5
	var depths = Array(_attr(comp, "containedspritedepths").split(",", false)).map(func(d): return d.to_float())
	var own_depth = _attr(comp, "containedspritedepth", "-1").to_float()
	var groups = slot_groups(comp)
	var i = 0
	for entry in entries:
		if out.size() >= MAX_DRAWN_INSIDE: break
		var item: ItemData = entry[1]
		var rules = []
		for g in groups:
			if entry[0] >= g.first and entry[0] < g.first + g.count: rules = g.rules
		var rule = match_rule(rules, item)[1]
		if rule and _attr(rule, "hide").to_lower() == "true": continue
		var item_info = _sprite_info(_contained_sprite_for(item, container), item)
		if item_info.is_empty(): continue
		var item_depth = _attr(_main_sprite(item), "depth", "0.5").to_float() if _main_sprite(item) else 0.5
		var pos: Vector2
		if rule and _attr(rule, "itempos") != "": pos = origin + _parse_vec(_attr(rule, "itempos"))
		elif absf(interval.x) > 0.001 and absf(interval.y) > 0.001: pos = base + Vector2(interval.x * (i % per_row), interval.y * (i / per_row))
		else: pos = base + interval * i
		var depth = depths[i] if i < depths.size() else (own_depth if own_depth >= 0.0 else item_depth)
		var rotation = _attr(rule, "rotation", _attr(comp, "itemrotation", "0")) if rule else _attr(comp, "itemrotation", "0")
		out.append({"item": item, "info": item_info, "pos": pos, "rot": deg_to_rad(rotation.to_float()), "behind": depth > container_depth})
		i += 1
	return out

# Предмет со всем, что видно внутри него, в точке pos с поворотом rot (для превью Storage и Dropped)
func _draw_with_contents(inst: ItemInstance, info: Dictionary, pos: Vector2, rot: float, modulate := Color.WHITE) -> void:
	var draws = []
	for ci in inst.comps.size():
		draws += contained_draws(inst.data, inst.comps[ci], inst.contained_in(ci).map(func(x): return [x[0], x[1].data]))
	for d in draws:
		if d.behind: _draw_world_sprite(d.info, pos + d.pos.rotated(rot), rot + d.rot, d.info.scale, modulate * sprite_tint(d.item) if d.has("item") else modulate)
	if not info.is_empty(): _draw_world_sprite(info, pos, rot, info.scale, modulate * instance_tint(inst))
	for d in draws:
		if not d.behind: _draw_world_sprite(d.info, pos + d.pos.rotated(rot), rot + d.rot, d.info.scale, modulate * sprite_tint(d.item) if d.has("item") else modulate)

# Цвет спрайта, как Item.GetSpriteColor: spritecolor предмета; с usecontainedspritecolor — containercolor первого предмета
# внутри (так в игре баллон окрашивает огнетушитель, а патроны — магазин)
static func sprite_tint(data: ItemData, first_inside: ItemData = null) -> Color:
	if data == null: return Color.WHITE
	var general = data.get_general_component()
	if first_inside and _attr(general, "usecontainedspritecolor", "false").to_lower() == "true":
		return PropertyForm.parse_color(_attr(first_inside.get_general_component(), "containercolor", "1,1,1,1"))
	return PropertyForm.parse_color(_attr(general, "spritecolor", "1,1,1,1"))

# То же для значка в инвентаре (Item.GetInventoryIconColor): inventoryiconcolor / usecontainedinventoryiconcolor
static func icon_tint(data: ItemData, first_inside: ItemData = null) -> Color:
	if data == null: return Color.WHITE
	var general = data.get_general_component()
	if first_inside and _attr(general, "usecontainedinventoryiconcolor", "false").to_lower() == "true":
		return PropertyForm.parse_color(_attr(first_inside.get_general_component(), "containercolor", "1,1,1,1"))
	return PropertyForm.parse_color(_attr(general, "inventoryiconcolor", "1,1,1,1"))

static func instance_tint(inst: ItemInstance) -> Color:
	if inst == null: return Color.WHITE
	var inside = inst.contained()
	return sprite_tint(inst.data, inside[0].data if not inside.is_empty() else null)

static func instance_icon_tint(inst: ItemInstance) -> Color:
	if inst == null: return Color.WHITE
	var inside = inst.contained()
	return icon_tint(inst.data, inside[0].data if not inside.is_empty() else null)

func _inventory_layout() -> Dictionary:
	var entry = storage_entry()
	if entry.is_empty(): return {}
	var capacity = clampi(container_capacity(entry.comp), 1, 200)
	var columns = clampi(_attr(entry.comp, "slotsperrow", "5").to_int(), 1, capacity)
	var rows = ceili(float(capacity) / columns)
	var natural = Vector2(columns * SLOT_SIZE + (columns - 1) * SLOT_SPACING, rows * SLOT_SIZE + (rows - 1) * SLOT_SPACING)
	var scale = minf(1.0, minf((size.x - 24) / natural.x, size.y * 0.42 / natural.y))
	var area = natural * scale
	return {"capacity": capacity, "columns": columns, "scale": scale, "rect": Rect2(Vector2((size.x - area.x) / 2.0, size.y - area.y - 22), area)}

# Видимая часть окна для мира: снизу — окно инвентаря
func _view_size() -> Vector2:
	if mode != Mode.STORAGE: return size
	var layout = _inventory_layout()
	return size if layout.is_empty() else Vector2(size.x, layout.rect.position.y - 48)

func _storage_bounds() -> Rect2:
	var entry = storage_entry()
	if entry.is_empty(): return Rect2()
	var info = _sprite_info(_main_sprite(entry.container), entry.container)
	var w = info.region.size.x * info.scale if not info.is_empty() else 100.0
	var h = info.region.size.y * info.scale if not info.is_empty() else 100.0
	return Rect2(-w / 2 - 20, -h / 2 - 20, w + 40, h + 40)

func _draw_storage_mode() -> void:
	var reason = mode_unavailable_reason(Mode.STORAGE)
	if reason != "": _empty(reason); return
	var entry = storage_entry()
	if entry.is_empty():
		_empty("No container here can hold this item yet. If the game's items are still loading, wait a moment."); return
	_draw_grid(50)
	var box = storage_instance()
	var info = _sprite_info(_main_sprite(entry.container), entry.container)
	_draw_with_contents(box, info, Vector2.ZERO, 0.0)
	var shows = _attr(entry.comp, "hideitems", "true").to_lower() == "false"
	var where = "shows items inside it" if shows else "hides what's inside: only the inventory shows it"
	_text(Vector2(10, 20), "%s — %s" % [entry.name, where] if entry.fits else entry.name, UIStyle.TEXT_2)
	if not entry.fits: _text(Vector2(10, 38), "Doesn't fit: add the tag %s to this item (shown as if it did)" % entry.need, UIStyle.WARN)
	if info.is_empty(): _text(Vector2(10, 56), "This container has no sprite", UIStyle.WARN)
	_draw_inventory(_inventory_layout(), box, box.comps.find(entry.comp))

# Окно инвентаря контейнера, как Inventory.DrawSlot: рамка слота из InventoryUIAtlas, значок (InventoryIcon или спрайт)
# вписан в слот с отступом 10 и увеличен не больше чем вдвое, «xN» — сколько штук в стопке; пустой слот — его SlotIcon
func _draw_inventory(layout: Dictionary, box: ItemInstance, ci: int) -> void:
	if ci < 0: return
	var comp = box.comps[ci]
	var rect: Rect2 = layout.rect
	# Как окно предмета в игре: рамка ItemUI из UIAtlasFrames и название контейнера песочным цветом
	var frames = UIStyle._game_texture(ui.game_folder(), "Content/UI/UIAtlasFrames.png")
	var frame_rect = Rect2(rect.position - Vector2(18, 40), rect.size + Vector2(36, 58))
	if frames:
		draw_style_box(UIStyle._sliced(frames, Rect2(7, 7, 360, 361), UIStyle._slice(33, 38, 340, 340), Color(1, 1, 1, 0.97)), frame_rect)
	else:
		draw_rect(frame_rect, Color(0.02, 0.05, 0.04, 0.92)); draw_rect(frame_rect, Color(UIStyle.ACCENT, 0.25), false, 1.0)
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var box_name = ui.item_display_name(box.data) if box.data in ui.current_project.items or catalog == null else catalog.display_name(box.data)
	_text(frame_rect.position + Vector2(18, 26), "%s · %d slot%s" % [box_name, layout.capacity, "" if layout.capacity == 1 else "s"], Color8(228, 217, 167), 12)
	var atlas_path = ui.game_folder().path_join("Content/UI/InventoryUIAtlas.png")
	var slot_texture = _texture(ui._load_image_cached(atlas_path) if FileAccess.file_exists(atlas_path) else null)
	var slot_icons = {}
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() == "sloticon": slot_icons[_attr(sub, "slotindex", "-1").to_int()] = _sprite_info(sub, null)
	var step = (SLOT_SIZE + SLOT_SPACING) * layout.scale
	var slot_size = SLOT_SIZE * layout.scale
	for i in layout.capacity:
		var r = Rect2(rect.position + Vector2(i % layout.columns, i / layout.columns) * step, Vector2(slot_size, slot_size))
		if slot_texture: draw_texture_rect_region(slot_texture, r, SLOT_SPRITE_RECT)
		else: draw_rect(r, Color(0.1, 0.14, 0.12)); draw_rect(r, Color(UIStyle.ACCENT, 0.3), false, 1.0)
		var stack: Array = box.slots[ci][i] if i < box.slots[ci].size() else []
		if not stack.is_empty():
			var item: ItemData = stack[0].data
			var icon_comp = item.get_visual_component_by_name("InventoryIcon")
			var icon = _sprite_info(icon_comp if icon_comp else _main_sprite(item), null)
			if icon.is_empty(): continue
			var fit_scale = minf(minf((slot_size - 10 * layout.scale) / icon.region.size.x, (slot_size - 10 * layout.scale) / icon.region.size.y), 2.0)
			_draw_ui_sprite(icon, r.get_center() + Vector2(2, 2), fit_scale, Color(0, 0, 0, 0.6))
			_draw_ui_sprite(icon, r.get_center(), fit_scale)
			if stack.size() > 1:
				var label = "x%d" % stack.size()
				var width = _font().get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11)).x
				_text(r.end - Vector2(width + 4, 4), label, Color.WHITE, 11)
		elif slot_icons.has(i) and not slot_icons[i].is_empty():
			var si: Dictionary = slot_icons[i]
			_draw_ui_sprite(si, r.get_center(), minf((slot_size * 0.8) / maxf(si.region.size.x, si.region.size.y), 1.0), Color(1, 1, 1, 0.45))

# ---------- Dropped ----------

# Физическое тело: ширина/высота/радиус из <Body> × масштаб предмета; {} — тела нет
func body_shape(item: ItemData) -> Dictionary:
	if not item.enable_physics or item.physics_components.is_empty(): return {}
	var body = item.physics_components[0]
	var s = item.get_scale()
	var shape = {"width": _attr(body, "width", "0").to_float() * s, "height": _attr(body, "height", "0").to_float() * s, "radius": _attr(body, "radius", "0").to_float() * s}
	if shape.width <= 0 and shape.height <= 0 and shape.radius <= 0: return {}
	return shape

# Высота центра тела над полом и его контур (Y вверх, центр в нуле)
func _body_half_height(shape: Dictionary) -> float:
	if shape.radius > 0: return shape.radius + (shape.height / 2.0 if shape.height > 0 and shape.width <= 0 else 0.0)
	return shape.height / 2.0

func _dropped_bounds() -> Rect2:
	var item: ItemData = ui.current_item
	var info = _sprite_info(_main_sprite(item), item)
	var w = info.region.size.x * info.scale if not info.is_empty() else 100.0
	var h = info.region.size.y * info.scale if not info.is_empty() else 50.0
	var left = -w / 2 - (130 if show_character_for_size else 20)
	var top = -maxf(h + 40, 230 if show_character_for_size else 0)
	return Rect2(left, top, (w / 2 + 30) - left, -top + 30)

func _draw_dropped_mode() -> void:
	_draw_grid(50)
	_draw_floor()
	var item: ItemData = ui.current_item
	var info = _sprite_info(_main_sprite(item), item)
	if show_character_for_size and ensure_rig():
		var entries = rig.draw_entries()
		entries.sort_custom(func(a, b): return a.depth > b.depth)
		var offset = Vector2(-((info.region.size.x * info.scale / 2.0) if not info.is_empty() else 50.0) - 70, 0)
		for e in entries: _draw_world_sprite(e, e.pos + offset, e.rot, e.scale, Color(e.modulate, 0.4))
	if info.is_empty(): _empty("The item has no sprite yet."); return
	var shape = body_shape(item)
	var center_y = _body_half_height(shape) if not shape.is_empty() else info.region.size.y * info.scale * (1.0 - info.origin.y)
	if _dropped_inst == null or _dropped_inst.data != item: _dropped_inst = ItemInstance.new(item)
	_draw_with_contents(_dropped_inst, info, Vector2(0, center_y), 0.0)
	if shape.is_empty():
		_text(Vector2(10, 20), "No physics body: in the game the item doesn't fall and stays where it's placed.", UIStyle.WARN)
		return
	var c = to_screen(Vector2(0, center_y))
	var outline = Color(UIStyle.ACCENT, 0.8)
	if shape.radius > 0 and shape.width <= 0 and shape.height <= 0:
		draw_arc(c, shape.radius * zoom, 0, TAU, 48, outline, 1.5)
	elif shape.radius > 0:
		var half = Vector2(shape.width / 2.0, 0) if shape.width > 0 else Vector2(0, shape.height / 2.0)
		var r = shape.radius * zoom
		var a = c - half * zoom; var b = c + half * zoom
		draw_arc(a, r, 0, TAU, 32, outline, 1.5); draw_arc(b, r, 0, TAU, 32, outline, 1.5)
		var side = Vector2(half.y, half.x).normalized() * r if half != Vector2.ZERO else Vector2.ZERO
		draw_line(a + side, b + side, outline, 1.5); draw_line(a - side, b - side, outline, 1.5)
	else:
		draw_rect(Rect2(c - Vector2(shape.width, shape.height) * zoom / 2.0, Vector2(shape.width, shape.height) * zoom), outline, false, 1.5)
	_text(Vector2(10, 20), "Physics body outline · %s" % ("circle" if shape.width <= 0 and shape.height <= 0 else ("capsule" if shape.radius > 0 else "box")), UIStyle.TEXT_2)
