# PropertyForm.gd
# Форма настроек одного компонента. Для каждой известной настройки (PropertySchema) — элемент управления по её типу:
# число, флажок, список, X/Y, область X/Y/W/H, цвет, файл, текст с подсказками.
# Не заданная настройка показывает значение игры по умолчанию приглушённо и в XML не попадает;
# изменение записывает её в атрибуты компонента, ↺ — сбрасывает обратно к значению по умолчанию
class_name PropertyForm
extends VBoxContainer

signal property_changed(attr_name: String)

const FILTER_FROM = 12   # при большем числе настроек показываем поиск
const FOLDERS_FROM = 7   # с этого числа: главные — сверху, остальные — по папкам (PropertyGroups)
const ONE_FOLDER_UNDER = 8  # если остального меньше — одна папка «More settings»

# Какие папки открыты: «элемент/папка/подпапка» → да/нет (на всё время работы, для всех предметов)
static var folder_open := {}

var ui                    # MainUI: стили, автодополнение, выбор файла, снимки для отмены
var comp: CustomComponent
var schema: Dictionary
var skip_keys: Array      # атрибуты, которые редактируются в другом месте (identifier/name/category у General)
var add_other_row: Callable   # (key, value, container) — строка для атрибута, которого нет в описании
var rows: Dictionary = {}     # имя настройки → {panel, box, label, editor, reset, prop}

var _other_container: VBoxContainer
var folders := {}             # ключ папки → {key, header, content, rows_box, pending: [настройки], parent, title, open}
var _folder_of := {}          # имя настройки → ключ её папки
var _filtering := false
var _updating := false    # программное обновление элементов — не считать изменением пользователя
var _committing := false  # своё изменение: не перерисовывать поле, в котором сейчас печатают

func _init(p_ui, p_comp: CustomComponent, p_schema: Dictionary, p_add_other_row: Callable, p_skip_keys: Array = []):
	ui = p_ui; comp = p_comp; schema = p_schema; add_other_row = p_add_other_row; skip_keys = p_skip_keys
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_build()

func _build() -> void:
	var props = schema.get("properties", []).filter(func(p): return p.name not in skip_keys)
	if props.size() > FILTER_FROM:
		var filter = ui._create_styled_lineedit("", "Find a setting…")
		filter.text_changed.connect(_apply_filter); add_child(filter)

	if props.size() < FOLDERS_FROM:
		for prop in _sorted(props): add_child(_create_row(prop))
	else:
		# Главные — сразу, без папки; остальное — папками (и подпапками): «Appearance → Light», «Durability & damage → Taking damage»…
		var is_behavior = comp.component_name != "General" and props.any(func(p): return p.name == "pickingtime")
		# Сверху: закреплённые (★), потом все, что часто задают предметы игры; остальное — по папкам
		var pinned = pinned_props(props)
		var common = PropertyGroups.important(props, comp.component_name, is_behavior).filter(func(p): return p not in pinned)
		var top = pinned + common
		if not pinned.is_empty():
			add_child(_heading("★ Pinned", UIStyle.ACCENT, "Settings you pinned — on top for every item"))
			for prop in pinned: add_child(_create_row(prop))
		var base = comp.component_name.to_lower() + "/"
		# Частые — первой папкой, открытой сразу (её можно свернуть, и так и останется)
		if not common.is_empty(): _add_folder(self, PropertyGroups.COMMON, common, {}, base + PropertyGroups.COMMON, "", true)
		var rest = props.filter(func(p): return p not in top)
		if rest.size() < ONE_FOLDER_UNDER:
			if not rest.is_empty(): _add_folder(self, "More settings", rest, {}, base + "More settings", "")
		else:
			var tree = PropertyGroups.group(rest, comp.component_name, is_behavior)
			# Одна-две папки (на странице Physics — «Physics» и подобное) ничего не дают: одна «More settings»
			if tree.size() <= 2:
				_add_folder(self, "More settings", rest, {}, base + "More settings", "")
				tree = {}
			for name in PropertyGroups.ordered_names(tree):
				_add_folder(self, tree[name].get("title", name), tree[name].props, tree[name].sub, base + name, "")

	_other_container = VBoxContainer.new(); add_child(_other_container)
	if not add_other_row.is_valid(): return  # форма только для части настроек (например, масштаб на вкладке Visual)
	var known = props.map(func(p): return p.name)
	for key in comp.attributes:
		if key.to_lower() not in known and key.to_lower() not in skip_keys: add_other_row.call(key, comp.attributes[key], _other_container)

func _heading(text: String, color: Color, tip: String) -> Control:
	var l = UIStyle.label(text, 11, color); l.add_theme_font_override("font", UIStyle.bold_font()); l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_STOP; l.name = "Heading"
	var m = MarginContainer.new(); m.add_theme_constant_override("margin_top", 6); m.add_child(l)
	return m

# Закреплённые настройки этого элемента (на все предметы, хранятся в настройках приложения)
func _pin_key() -> String: return comp.component_name.to_lower()

func pinned_props(props: Array) -> Array:
	var names = ui.user_settings.pinned_settings.get(_pin_key(), []) if ui and ui.user_settings else []
	return props.filter(func(p): return p.name in names)

func is_pinned(attr_name: String) -> bool:
	return ui and ui.user_settings and attr_name in ui.user_settings.pinned_settings.get(_pin_key(), [])

func toggle_pin(attr_name: String) -> void:
	var pins: Dictionary = ui.user_settings.pinned_settings
	var list: Array = pins.get(_pin_key(), []).duplicate()
	if attr_name in list: list.erase(attr_name)
	else: list.append(attr_name)
	if list.is_empty(): pins.erase(_pin_key())
	else: pins[_pin_key()] = list
	ui.user_settings.save_settings()
	rebuild()

# Построить форму заново (после закрепления), сохранив открытые папки
func rebuild() -> void:
	for c in get_children(): remove_child(c); c.queue_free()
	rows.clear(); folders.clear(); _folder_of.clear()
	_build()

# Контейнер для строк атрибутов, которых нет в описании (туда же добавляются свои атрибуты)
func other_container() -> VBoxContainer:
	return _other_container

func has_property(attr_name: String) -> bool:
	var name = attr_name.to_lower()
	if not rows.has(name) and _folder_of.has(name): _build_folder(_folder_of[name])
	return rows.has(name)

# Заданные — первыми, потом частые, потом по названию
func _sorted(props: Array) -> Array:
	var list = props.duplicate()
	list.sort_custom(_before)
	return list

func _before(a: Dictionary, b: Dictionary) -> bool:
	var sa = _is_set(a.name); var sb = _is_set(b.name)
	if sa != sb: return sa
	var ca = a.get("common", false); var cb = b.get("common", false)
	if ca != cb: return ca
	return str(a.label) < str(b.label)

# ---------- папки ----------

func _add_folder(parent: Control, title: String, props: Array, sub: Dictionary, key: String, parent_key: String, default_open := false) -> void:
	var box = UIStyle.vbox(2); box.name = "Folder_" + title.replace(" ", "_").replace("&", "and"); parent.add_child(box)
	var header = Button.new(); header.theme_type_variation = "FlatButton"; header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.custom_minimum_size.y = 30 if parent_key == "" else 26; header.focus_mode = Control.FOCUS_NONE; header.name = "Header"
	header.add_theme_font_size_override("font_size", 14 if parent_key == "" else 13)
	if parent_key == "": header.add_theme_font_override("font", UIStyle.bold_font())
	box.add_child(header)
	# Цвет папки по смыслу — меткой слева от названия; подпапки — того же цвета, тоньше
	var top_title = key.split("/")[1] if key.split("/").size() > 1 else title
	var hue_color = PropertyGroups.folder_color(top_title)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var mark = StyleBoxFlat.new(); mark.border_width_left = 3 if parent_key == "" else 2
		mark.border_color = hue_color if parent_key == "" else Color(hue_color, 0.6)
		mark.bg_color = Color(hue_color, 0.1) if state.begins_with("hover") else Color(hue_color, 0.035)
		mark.corner_radius_top_right = UIStyle.corner(4); mark.corner_radius_bottom_right = UIStyle.corner(4)
		mark.content_margin_left = 10; mark.content_margin_right = 8
		header.add_theme_stylebox_override(state, mark)
	header.add_theme_color_override("font_hover_color", UIStyle.TEXT)
	var content = UIStyle.vbox(2); content.name = "Content"
	# Содержимое папки — правее, с тонкой линией слева: видно, что внутри чего
	var indent = PanelContainer.new(); indent.name = "Indent"
	var guide = StyleBoxFlat.new(); guide.bg_color = Color.TRANSPARENT; guide.border_width_left = 2
	guide.border_color = Color(hue_color, 0.3 if parent_key == "" else 0.18)
	guide.content_margin_left = 18; guide.content_margin_top = 2; guide.content_margin_bottom = 6
	indent.add_theme_stylebox_override("panel", guide); indent.add_child(content)
	var outer = MarginContainer.new(); outer.add_theme_constant_override("margin_left", 6); outer.add_child(indent)
	box.add_child(outer)
	var rows_box = UIStyle.vbox(0); content.add_child(rows_box)
	var all_props = props.duplicate()
	for s in sub: all_props += sub[s]
	var set_count = all_props.filter(func(p): return _is_set(p.name)).size()
	var f = {"key": key, "header": header, "content": outer, "rows_box": rows_box, "pending": _sorted(props), "parent": parent_key,
		"title": title, "count": all_props.size(), "set": set_count, "box": box, "all": all_props, "color": hue_color}
	folders[key] = f
	for p in props: _folder_of[p.name] = key
	for s in sub:
		_add_folder(content, s, sub[s], {}, key + "/" + s, key)
	header.pressed.connect(func(): _set_folder_open(key, not outer.visible, true))
	# Открыта, как оставили; впервые — закрыта (кроме частых настроек)
	_set_folder_open(key, folder_open.get(key, default_open), false)

func _set_folder_open(key: String, open: bool, remember: bool) -> void:
	var f = folders[key]
	if open: _build_folder(key)
	f.content.visible = open
	if remember and not _filtering: folder_open[key] = open
	f.header.text = "%s  %s   ·  %d setting%s%s" % ["▾" if open else "▸", f.title, f.count, "" if f.count == 1 else "s",
		(", %d set" % f.set) if f.set > 0 else ""]
	f.header.add_theme_color_override("font_color", UIStyle.TEXT if f.set > 0 or f.title == PropertyGroups.COMMON else UIStyle.TEXT_2)

# После правки — пересчитать «N set» у папок, где лежит настройка
func _recount(attr_name: String) -> void:
	var name = attr_name.to_lower()
	for key in folders:
		var f = folders[key]
		if not f.all.any(func(p): return p.name == name): continue
		f.set = f.all.filter(func(p): return _is_set(p.name)).size()
		_set_folder_open(key, f.content.visible, false)

# Строки папки создаются при первом открытии (страница с сотней настроек строится быстро)
func _build_folder(key: String) -> void:
	var f = folders[key]
	if f.pending.is_empty(): return
	var props = f.pending; f.pending = []
	for prop in props: f.rows_box.add_child(_create_row(prop))

# Показать настройку: открыть все папки на пути к ней
func reveal(attr_name: String) -> void:
	var name = attr_name.to_lower()
	if not has_property(name) or not _folder_of.has(name): return
	var key = _folder_of[name]
	while key != "":
		_set_folder_open(key, true, true)
		key = folders[key].parent

# Строка настройки (HBoxContainer) — например, чтобы добавить в неё свои кнопки
func get_row_box(attr_name: String) -> HBoxContainer:
	return rows[attr_name.to_lower()].box if has_property(attr_name) else null

# Перечитать значение из атрибутов компонента (после изменения извне — превью, маркеры)
func refresh(attr_name: String) -> void:
	if has_property(attr_name): _show(attr_name.to_lower())

func _create_row(prop: Dictionary) -> Control:
	var panel = UIStyle.panel("FormRow")
	panel.set_meta("attribute", prop.name)
	var outer = UIStyle.vbox(0); panel.add_child(outer)
	var box = UIStyle.hbox(10); outer.add_child(box)

	var label = UIStyle.label(prop.label)
	label.tooltip_text = _tooltip(prop); label.mouse_filter = Control.MOUSE_FILTER_STOP
	label.clip_text = true; label.custom_minimum_size.x = 190; label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	if ui.user_settings.show_xml_names:
		var names = UIStyle.vbox(0); names.custom_minimum_size.x = 190; names.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		names.add_child(label); names.add_child(UIStyle.mono(prop.name, 10))
		box.add_child(names)
	else: box.add_child(label)

	var editor = _create_editor(prop)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(editor)

	# «e.g.» — какие значения у этой настройки в предметах игры (ярче, когда мышь над строкой)
	if GameExamples.has_examples(ui, comp.component_name, prop.name):
		var eg = UIStyle.button("e.g.", "What the game's items use for this — click to see them and use one", null, "FlatButton")
		eg.custom_minimum_size.x = 34; eg.add_theme_font_size_override("font_size", 11); eg.modulate.a = 0.4; eg.name = "Examples"
		eg.pressed.connect(func(): GameExamples.show_popup(ui, eg, comp.component_name, prop.name, func(v): _commit(prop.name, v); _show(prop.name)))
		# В колонке подписи (те же 190 px), чтобы строка не становилась шире
		var label_part: Control = box.get_child(0)
		box.remove_child(label_part)
		var holder = UIStyle.hbox(2); holder.custom_minimum_size.x = 190; holder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		label_part.custom_minimum_size.x = 0; label_part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.add_child(label_part); holder.add_child(eg)
		box.add_child(holder); box.move_child(holder, 0)
		panel.mouse_entered.connect(func(): eg.modulate.a = 1.0)
		panel.mouse_exited.connect(func(): eg.modulate.a = 0.4)
	var reset = UIStyle.button("↺", "Reset to the game's default (not written to the XML)", func(): _reset(prop.name), "FlatButton")
	reset.custom_minimum_size.x = 28; box.add_child(reset)
	# ★ — закрепить наверху формы (для всех предметов); видна ярко, когда закреплена или мышь над строкой
	var pinned = is_pinned(prop.name)
	var pin = UIStyle.button("★" if pinned else "☆", "Unpin" if pinned else "Pin to the top — for every item", func(): toggle_pin(prop.name), "FlatButton")
	pin.name = "Pin"; pin.custom_minimum_size.x = 26; pin.add_theme_color_override("font_color", UIStyle.WARN if pinned else UIStyle.MUTED)
	pin.modulate.a = 1.0 if pinned else 0.35; box.add_child(pin)
	if not pinned:
		panel.mouse_entered.connect(func(): pin.modulate.a = 1.0)
		panel.mouse_exited.connect(func(): pin.modulate.a = 0.35)

	# Что это значит в игре — простыми словами, строкой под настройкой (полностью — в подсказке)
	var plain = plain_text(prop)
	if plain != "" and ui.user_settings.explain_settings:
		# Игровые слова (affliction, condition…) подчёркнуты — при наведении их значение
		var explain = Glossary.label(plain, 11, UIStyle.MUTED, true)
		explain.tooltip_text = prop.get("description", plain) if explain is Label else ""
		if explain is Label: explain.mouse_filter = Control.MOUSE_FILTER_STOP
		explain.name = "Explain"
		outer.add_child(explain)
	# Под мышью — подсветить настройку в превью (точку руки, ствола, область спрайта…)
	panel.mouse_entered.connect(func(): ui.preview.hover_setting(comp, prop.name, prop.label))
	panel.mouse_exited.connect(func(): ui.preview.hover_setting(null, "", ""))

	if prop.type in ["float", "int"]:
		var spins = editor.find_children("*", "SpinBox", true, false)
		if spins.size() == 1: make_scrubbable(label, spins[0])
	rows[prop.name] = {"panel": panel, "box": box, "label": label, "editor": editor, "reset": reset, "prop": prop}
	_show(prop.name)
	ui._register_attribute_refresh(comp, prop.name, func(_value): if not _committing: refresh(prop.name))
	return panel

# Свои объяснения для частых настроек, у которых в игре нет описания
const PLAIN = {
	"baseprice": "What it costs in marks before each store's own price change.",
	"sold": "Whether stores sell it at all.",
	"minleveldifficulty": "Stores only sell it once the campaign is at least this hard.",
	"canbespecial": "Can turn up as a discounted daily special.",
	"minavailable": "The fewest a store keeps in stock.",
	"maxavailable": "The most a store keeps in stock.",
	"displaynonempty": "Shown in stores with its contents (for containers and weapons).",
	"requiredtime": "How long the fabricator takes to make it.",
	"requiresrecipe": "Players must learn the recipe before they can make it.",
	"suitablefabricators": "Which fabricators can make it.",
	"time": "How long the deconstructor takes to take it apart.",
	"density": "How heavy it is for its size: denser items sink and hit harder.",
	"width": "Width of the physics body in pixels.",
	"height": "Height of the physics body in pixels.",
	"radius": "Radius of a round physics body in pixels.",
	"multiplier": "This store's price = base price × this.",
}

# Одна фраза: первая из описания игры (без «(in seconds)» и подобного — единица видна в поле), иначе — по типу
static func plain_text(prop: Dictionary) -> String:
	if PLAIN.has(str(prop.get("name", "")).to_lower()) and str(prop.get("description", "")) == "": return PLAIN[prop.name.to_lower()]
	var text = str(prop.get("description", "")).strip_edges()
	if text != "":
		var end = text.find(". ")
		if end > 0: text = text.left(end + 1)
		for unit in [" (in seconds)", " (in pixels)", " (in degrees)", " (in seconds).", " (in pixels).", " (in degrees)."]:
			text = text.replace(unit, "." if unit.ends_with(".") else "")
		return text
	match prop.get("type", ""):
		"vector2": return "X, Y offset in pixels." if prop.get("unit", "") == "px" else "Two numbers: X, Y."
		"rect": return "An area of the image: X, Y, width, height in pixels."
		"color": return "A colour: red, green, blue, opacity (0–255)."
		"file": return "A file from Assets (drag one here) or from the game."
		"tags", "list": return "A list, separated by commas."
	return ""

func _tooltip(prop: Dictionary) -> String:
	var lines = []
	if prop.has("description"): lines.append(prop.description)
	lines.append("XML attribute: " + prop.name)
	if prop.has("default"): lines.append("Game default: " + (prop.default if prop.default != "" else "(empty)"))
	return "\n".join(lines)

# ---------- значения ----------

# Атрибут уже может быть записан в другом регистре (HoldPos) — читаем и пишем его же
func _attr_key(attr_name: String) -> String:
	if comp.attributes.has(attr_name): return attr_name
	for key in comp.attributes:
		if key.to_lower() == attr_name: return key
	return attr_name

func _is_set(attr_name: String) -> bool:
	return comp.attributes.has(_attr_key(attr_name))

func _current_text(attr_name: String) -> String:
	var key = _attr_key(attr_name)
	return str(comp.attributes[key]) if comp.attributes.has(key) else str(rows[attr_name].prop.get("default", ""))

func _show(attr_name: String) -> void:
	var row = rows[attr_name]
	_updating = true
	row.editor.get_meta("show").call(_current_text(attr_name))
	_updating = false
	_update_state(attr_name)

func _update_state(attr_name: String) -> void:
	var row = rows[attr_name]; var is_set = _is_set(attr_name)
	row.label.modulate.a = 1.0 if is_set else 0.55
	row.editor.modulate.a = 1.0 if is_set else 0.7
	row.reset.disabled = not is_set; row.reset.modulate.a = 1.0 if is_set else 0.0
	_mark_changed(row.editor, is_set)

# Своё значение (не как в игре) — поля в латунной рамке; значение игры — обычные
static var _changed_box: StyleBoxFlat
static func _mark_changed(editor: Control, is_set: bool) -> void:
	if _changed_box == null or _changed_box.border_color != UIStyle.ACCENT:
		_changed_box = UIStyle.box(UIStyle.INPUT, UIStyle.ACCENT, 4, 8, 4)
	var fields = editor.find_children("*", "LineEdit", true, false) + editor.find_children("*", "OptionButton", true, false)
	if editor is LineEdit or editor is OptionButton: fields.append(editor)
	var spins = editor.find_children("*", "SpinBox", true, false)
	if editor is SpinBox: spins.append(editor)
	for sb in spins:
		if sb.get_line_edit() not in fields: fields.append(sb.get_line_edit())
	for f in fields:
		if is_set: f.add_theme_stylebox_override("normal", _changed_box)
		else: f.remove_theme_stylebox_override("normal")

func _commit(attr_name: String, text: String) -> void:
	if _updating: return
	comp.attributes[_attr_key(attr_name)] = text
	_update_state(attr_name)
	_recount(attr_name)
	ui._maybe_take_snapshot()
	_committing = true; property_changed.emit(attr_name); _committing = false

func _reset(attr_name: String) -> void:
	comp.attributes.erase(_attr_key(attr_name))
	_show(attr_name)
	_recount(attr_name)
	ui._maybe_take_snapshot()
	_committing = true; property_changed.emit(attr_name); _committing = false

static func _format(value: float) -> String:
	return XMLGenerator._format_number_for_export(value)

static func parse_color(text: String) -> Color:
	var parts = text.split(",")
	if parts.size() < 3: return Color.WHITE
	var values = []
	for part in parts: values.append(part.strip_edges().to_float())
	if values.any(func(v): return v > 1.0): values = values.map(func(v): return v / 255.0)  # 0–255 вместо 0–1
	return Color(values[0], values[1], values[2], values[3] if values.size() > 3 else 1.0)

# ---------- элементы управления по типу ----------
# Каждый редактор хранит в meta "show" функцию, которая показывает в нём значение (текст из XML)

func _create_editor(prop: Dictionary) -> Control:
	match prop.type:
		"float", "int": return _numbers_editor(prop, [""])
		"vector2": return _numbers_editor(prop, ["X", "Y"])
		"rect": return _numbers_editor(prop, ["X", "Y", "W", "H"])
		"bool":
			if prop.has("default"): return _bool_editor(prop)
			return _choice_editor(prop, ["true", "false"])
		"enum": return _choice_editor(prop, prop.get("options", []))
		"color": return _color_editor(prop)
		"file": return _text_editor(prop, true)
		_: return _text_editor(prop, false)

# Тянуть название числовой настройки влево-вправо — значение меняется (как в Blender): шаг — шаг поля
# или 1% значения, Shift — мельче, Ctrl — крупнее
static func make_scrubbable(label: Control, spin: SpinBox) -> void:
	label.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	label.tooltip_text += ("

" if label.tooltip_text != "" else "") + "Drag left or right to change it (Shift: finer, Ctrl: faster)."
	label.set_meta("scrub", spin)
	var state = {"down": false, "x": 0.0, "start": 0.0}
	label.gui_input.connect(func(e): scrub_input(e, spin, state))

static func scrub_input(e: InputEvent, spin: SpinBox, state: Dictionary) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		state.down = e.pressed; state.x = e.global_position.x; state.start = spin.value
	elif e is InputEventMouseMotion and state.down:
		var unit = spin.step if spin.rounded else maxf(spin.step, snappedf(absf(state.start) * 0.01, spin.step))
		if unit <= 0.0: unit = 1.0
		if e.shift_pressed: unit *= 0.1
		if e.ctrl_pressed: unit *= 10.0
		spin.value = state.start + roundf((e.global_position.x - state.x) / 3.0) * unit

func _spin(prop: Dictionary, prefix: String) -> SpinBox:
	var spin = SpinBox.new()
	var whole = prop.type in ["int", "rect"]
	spin.step = prop.get("step", 1.0 if whole or prop.get("unit", "") == "px" else 0.01)
	spin.rounded = whole
	spin.min_value = prop.get("min", -1000000.0); spin.max_value = prop.get("max", 1000000.0)
	spin.allow_lesser = not prop.has("min"); spin.allow_greater = not prop.has("max")
	spin.prefix = prefix; spin.suffix = prop.get("unit", "")
	spin.select_all_on_focus = true
	spin.custom_minimum_size.x = 56; spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spin

# Одно число, X/Y или X/Y/W/H: значение в XML — числа через запятую
func _numbers_editor(prop: Dictionary, axes: Array) -> Control:
	var box = HBoxContainer.new(); box.add_theme_constant_override("separation", 4)
	var spins = []
	for axis in axes:
		var spin = _spin(prop, axis + " " if axis != "" else "")
		spins.append(spin); box.add_child(spin)
		spin.value_changed.connect(func(_v): _commit(prop.name, ",".join(spins.map(func(s): return _format(s.value)))))
	box.set_meta("show", func(text):
		var parts = text.split(",")
		for i in spins.size():
			var part = parts[i].strip_edges() if i < parts.size() else ""
			spins[i].value = part.to_float() if part.is_valid_float() else 0.0)
	return box

func _bool_editor(prop: Dictionary) -> Control:
	var box = HBoxContainer.new()  # флажок не растягивается на всю строку
	var check = CheckBox.new()
	check.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	check.toggled.connect(func(on): _commit(prop.name, "true" if on else "false"))
	box.add_child(check)
	box.set_meta("show", func(text): check.button_pressed = text.strip_edges().to_lower() == "true")
	return box

# Выбор из списка. Без известного значения по умолчанию первый пункт — «не задано»
func _choice_editor(prop: Dictionary, options: Array) -> Control:
	var opt = OptionButton.new()
	var unset_item = not prop.has("default")
	if unset_item: opt.add_item("(not set)")
	for option in options: opt.add_item(option)
	opt.item_selected.connect(func(i):
		if _updating: return
		if unset_item and i == 0: _reset(prop.name)
		else: _commit(prop.name, opt.get_item_text(i)))
	opt.set_meta("show", func(text):
		var index = -1
		for i in opt.item_count:
			if opt.get_item_text(i).to_lower() == text.strip_edges().to_lower(): index = i
		if index < 0 and text.strip_edges() != "" and _is_set(prop.name):
			opt.add_item(text.strip_edges()); index = opt.item_count - 1  # значение вне списка — оставляем как есть
		opt.select(maxi(index, 0)))
	return opt

func _color_editor(prop: Dictionary) -> Control:
	var box = HBoxContainer.new()
	var picker = ColorPickerButton.new(); picker.edit_alpha = true
	picker.custom_minimum_size = Vector2(70, 28); picker.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	picker.color_changed.connect(func(c): _commit(prop.name, "%s,%s,%s,%s" % [_format(c.r), _format(c.g), _format(c.b), _format(c.a)]))
	box.add_child(picker)
	box.set_meta("show", func(text): picker.color = parse_color(text))
	return box

# Текст: не заданное значение — пустое поле с подсказкой-значением по умолчанию.
# suggestions — частые значения в меню ▾ (для тегов и списков добавляются через запятую)
func _text_editor(prop: Dictionary, is_file: bool) -> Control:
	var box = HBoxContainer.new(); box.add_theme_constant_override("separation", 2)
	var placeholder = prop.get("default", "") if prop.get("default", "") != "" else "not set"
	var line = ui._create_styled_lineedit("", placeholder)
	line.text_changed.connect(func(t): _commit(prop.name, t))
	ui._setup_autocomplete(line); box.add_child(line)
	# Выбрать по картинкам: предметы и группы, частицу, эффект
	var chooser = Pickers.for_attribute(ui, comp, prop.name)
	var preview: Pickers.ValuePreview = null
	if chooser.is_valid():
		# Что выбрано — картинкой слева от поля (частица — с анимацией)
		preview = Pickers.ValuePreview.new(ui, comp, prop.name)
		box.add_child(preview); box.move_child(preview, 0)
		line.text_changed.connect(preview.show_value)
		box.add_child(UIStyle.button("Choose…", "Choose with pictures", func(): chooser.call(line.text, func(value):
			if is_instance_valid(line): line.text = value
			if is_instance_valid(preview): preview.show_value(value)
			_commit(prop.name, value))))

	if prop.has("suggestions"):
		var menu = MenuButton.new(); menu.text = "▾"; menu.theme_type_variation = "FlatMenuButton"; menu.tooltip_text = "Common values"
		var popup = menu.get_popup()
		for suggestion in prop.suggestions: popup.add_item(suggestion)
		var appends = prop.type in ["tags", "list"]
		popup.index_pressed.connect(func(i):
			var value = popup.get_item_text(i)
			var current = line.text.strip_edges()
			if appends and current != "" and value not in Array(current.split(",")): value = current + "," + value
			elif appends and current != "": value = current
			line.text = value; _commit(prop.name, value))
		box.add_child(menu)

	if is_file:
		# Ассет из панели Assets можно бросить прямо в поле; «Assets…» — выбрать из библиотеки проекта
		var kind = _asset_kind(prop.name)
		line.set_drag_forwarding(Callable(), func(_at, data): return data is Dictionary and data.has("reference") and (kind == "" or data.kind == kind),
			func(_at, data): line.text = data.reference; _commit(prop.name, data.reference))
		box.add_child(UIStyle.button("Assets…", "Choose from this project's Assets (or drag one here)", func(): Pickers.open_assets(ui, kind, line.text, func(value):
			if is_instance_valid(line): line.text = value
			_commit(prop.name, value))))
		var browse = UIStyle.button("Browse…", "Choose a file on your computer (it's added to Assets)", func():
			ui._browse_file(prop.name, comp.component_name, func(path): line.text = path; _commit(prop.name, path)))
		box.add_child(browse)
		# Картинку можно открыть в превью, звук — прослушать
		var show = UIStyle.button("Show", "Show the image in the preview", func(): ui._preview_file(line.text, comp))
		box.add_child(show)
		var play = UIStyle.button("▶ Play", "Play the sound", func(): ui._play_audio(line.text))
		box.add_child(play)
		var update_buttons = func(t): play.visible = ui._is_audio_file(t); show.visible = ui._is_image_file(t)
		line.text_changed.connect(update_buttons)
		box.set_meta("show", func(text):
			line.text = text if _is_set(prop.name) else ""
			update_buttons.call(line.text))
		return box

	box.set_meta("show", func(text):
		line.text = text if _is_set(prop.name) else ""
		if preview: preview.show_value(line.text))
	return box

func _asset_kind(attr_name: String) -> String:
	if ui._is_texture_attribute(attr_name, comp.component_name): return "texture"
	if ui._is_sound_attribute(attr_name, comp.component_name): return "sound"
	return ""

# ---------- поиск ----------

# Поиск: подходящие настройки видны в раскрытых папках, папки без совпадений прячутся; пусто — как было
func _apply_filter(text: String) -> void:
	var query = text.strip_edges().to_lower()
	_filtering = query != ""
	if _filtering:
		for key in folders: _build_folder(key)
	for attr_name in rows:
		var row = rows[attr_name]
		row.panel.visible = query == "" or query in attr_name or query in row.prop.label.to_lower()
	for key in folders:
		var f = folders[key]
		if not _filtering:
			f.box.visible = true
			_set_folder_open(key, folder_open.get(key, f.title == PropertyGroups.COMMON and f.parent == ""), false)
			continue
		var hit = rows.keys().any(func(n): return _folder_of.get(n, "").begins_with(key) and rows[n].panel.visible)
		f.box.visible = hit
		if hit: _set_folder_open(key, true, false)
