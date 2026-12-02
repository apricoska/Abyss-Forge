# IconPicker.gd
# Окно выбора по картинкам: вкладки, под ними — разделы (категории, как в меню предметов песочницы), поиск,
# сетка значков с названием под ними, внизу — название и описание того, что под мышью.
# Один выбор: двойной щелчок (или Enter) — выбрать и закрыть. Несколько (multi): щелчок включает и выключает,
# изменения сразу применяются. Закрыть — крестик или Esc. Значок может быть анимированным (frames — кадры частицы)
class_name IconPicker
extends PickerWindow

const CELL = Vector2(84, 92)
const ALL = "All"
const CHOSEN = "Chosen"
const PROJECT = "This project"

var _tabs: Dictionary               # вкладка → [{key, label, icon, frames, tint, tooltip, categories}]
var _tab := ""
var _section := ""                  # раздел вкладки (категория)
var _multi := false
var _selected: Array = []
var _on_done: Callable
var _search: LineEdit
var _tab_row: HBoxContainer
var _section_row: HFlowContainer
var _grid: GridContainer
var _info: Label
var _summary: Label
var _buttons := {}                  # key → Button
var _animated: Array = []           # [{button, frames}]
var _frame_time := 0.0

func _init(title_text: String, tabs: Dictionary, multi: bool, selected: Array, on_done: Callable, hint := ""):
	_init_window(title_text, Vector2i(780, 580))
	_tabs = tabs; _multi = multi; _selected = selected.duplicate(); _on_done = on_done
	_tab = tabs.keys()[0] if not tabs.is_empty() else ""
	# Уже выбранное — сразу на своей вкладке
	if not _selected.is_empty():
		for name in tabs:
			if tabs[name].any(func(e): return e.key in _selected): _tab = name; break
	var col = UIStyle.vbox(8); set_content(col)
	if hint != "":
		var h = UIStyle.muted(hint + (" Click to add or remove; changes apply at once." if multi else " Double-click to choose."), 12)
		h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(h)
	var top = UIStyle.hbox(6); col.add_child(top)
	_tab_row = UIStyle.hbox(4); top.add_child(_tab_row)
	_search = UIStyle.line_edit("", "Search", func(_t): _fill()); _search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_submitted.connect(func(_t): _choose_selected())
	top.add_child(_search)
	_section_row = HFlowContainer.new(); _section_row.add_theme_constant_override("h_separation", 4); _section_row.add_theme_constant_override("v_separation", 4)
	col.add_child(_section_row)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.custom_minimum_size.y = 120
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	_grid = GridContainer.new(); _grid.columns = 8
	_grid.add_theme_constant_override("h_separation", 4); _grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_grid)
	_info = UIStyle.label("", 12, UIStyle.TEXT); _info.clip_text = true; _info.custom_minimum_size.x = 100
	col.add_child(_info)
	_summary = UIStyle.muted("", 12); _summary.clip_text = true; _summary.custom_minimum_size.x = 100
	_summary.visible = multi; col.add_child(_summary)
	_section = _default_section()
	_build_tabs(); _fill()

func _ready():
	_search.grab_focus.call_deferred()

func _process(delta: float) -> void:
	_frame_time += delta
	for a in _animated:
		if is_instance_valid(a.button) and a.frames.size() > 1: a.button.icon = a.frames[int(_frame_time * a.get("fps", 12.0)) % a.frames.size()]

# Разделы вкладки: «Chosen» (уже выбранное), «This project», категории игры по порядку, остальные, «All»
func _sections() -> Array:
	var found = {}
	for entry in _tabs.get(_tab, []):
		for c in entry.get("categories", []): found[c] = true
	if found.is_empty(): return []
	var out = []
	if _multi and not _selected.is_empty(): out.append(CHOSEN)
	if found.has(PROJECT): out.append(PROJECT)
	for c in CreativeMenu.CATEGORY_ORDER:
		if found.has(c): out.append(c)
	var rest = found.keys().filter(func(c): return c not in out and c != PROJECT)
	rest.sort()
	return out + rest + [ALL]

func _default_section() -> String:
	var sections = _sections()
	if sections.is_empty(): return ALL
	if not _selected.is_empty() and _multi: return CHOSEN
	if not _selected.is_empty():
		for entry in _tabs.get(_tab, []):
			if entry.key in _selected and not entry.get("categories", []).is_empty():
				var own = entry.categories.filter(func(c): return c != PROJECT)
				return own[0] if not own.is_empty() else entry.categories[0]
	return PROJECT if PROJECT in sections else ALL

func _build_tabs() -> void:
	for child in _tab_row.get_children(): child.queue_free()
	for child in _section_row.get_children(): child.queue_free()
	if _tabs.size() > 1:
		for name in _tabs:
			_tab_row.add_child(UIStyle.button("%s (%d)" % [name, _tabs[name].size()], "", func(): _tab = name; _section = _default_section(); _build_tabs(); _fill(), "PrimaryButton" if name == _tab else ""))
	var sections = _sections()
	_section_row.visible = not sections.is_empty()
	for name in sections:
		var b = UIStyle.button(name, "", func(): _section = name; _search.text = ""; _build_tabs(); _fill(), "PrimaryButton" if name == _section else "")
		b.add_theme_font_size_override("font_size", 11); b.custom_minimum_size.y = 24
		_section_row.add_child(b)

func _in_section(entry: Dictionary) -> bool:
	if _section == ALL or _section == "": return true
	if _section == CHOSEN: return entry.key in _selected
	return _section in entry.get("categories", [])

func _fill() -> void:
	for child in _grid.get_children(): child.queue_free()
	_buttons.clear(); _animated.clear()
	var query = _search.text.strip_edges().to_lower()
	var shown = 0
	for entry in _tabs.get(_tab, []):
		# Поиск — по всей вкладке, без раздела (как в меню предметов песочницы)
		if query != "":
			if query not in entry.label.to_lower() and query not in str(entry.key).to_lower(): continue
		elif not _in_section(entry): continue
		if shown >= 400: break
		shown += 1
		var cell = UIStyle.vbox(2); cell.custom_minimum_size = CELL
		var b = ItemTipButton.new(entry.ui, entry.item) if entry.has("item") else Button.new(); b.toggle_mode = true; b.custom_minimum_size = Vector2(CELL.x, 60)
		b.icon = entry.get("icon"); b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if entry.has("tint"): b.add_theme_color_override("icon_normal_color", entry.tint); b.add_theme_color_override("icon_hover_color", entry.tint); b.add_theme_color_override("icon_pressed_color", entry.tint)
		if b.icon == null: b.text = "?"
		b.tooltip_text = entry.get("tooltip", entry.label)
		b.button_pressed = entry.key in _selected
		b.toggled.connect(func(on): _toggle(entry.key, on))
		b.mouse_entered.connect(func(): _info.text = entry.get("tooltip", entry.label).replace("\n\n", " — ").replace("\n", " · "))
		if not _multi: b.gui_input.connect(func(e): if e is InputEventMouseButton and e.double_click: _choose(entry.key))
		cell.add_child(b)
		var label = UIStyle.label(entry.label, 11, UIStyle.TEXT_2); label.clip_text = true; label.custom_minimum_size.x = CELL.x
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; label.tooltip_text = b.tooltip_text; label.mouse_filter = Control.MOUSE_FILTER_STOP
		cell.add_child(label)
		_grid.add_child(cell)
		_buttons[entry.key] = b
		if entry.get("frames", []).size() > 1: _animated.append({"button": b, "frames": entry.frames, "fps": entry.get("fps", 12.0)})
	if shown == 0: _grid.add_child(UIStyle.muted("Nothing found." if query != "" else "Nothing here.", 12))
	_update_summary()

func _toggle(key, on: bool) -> void:
	if not _multi:
		_selected = [key] if on else []
		for k in _buttons:
			if k != key: _buttons[k].set_pressed_no_signal(false)
	else:
		if on and key not in _selected: _selected.append(key)
		elif not on: _selected.erase(key)
		_on_done.call(_selected.duplicate())
		if _selected.size() <= 1: _build_tabs()
	_update_summary()

func _choose(key) -> void:
	_selected = [key]
	_on_done.call(_selected.duplicate())
	close()

func _choose_selected() -> void:
	if _multi: return
	if not _selected.is_empty(): _choose(_selected[0])
	elif _buttons.size() == 1: _choose(_buttons.keys()[0])

func _update_summary() -> void:
	if _multi: _summary.text = "Chosen: " + (", ".join(_selected.map(func(k): return str(k))) if not _selected.is_empty() else "nothing yet")
	elif _info.text == "" and not _selected.is_empty(): _info.text = "Current: %s" % str(_selected[0])
