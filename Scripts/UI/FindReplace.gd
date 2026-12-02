# FindReplace.gd
# Найти и заменить по всему проекту (Edit → Find and Replace, Ctrl+H): ID и любые значения настроек во всех
# предметах — патроны в слотах, ингредиенты, SpawnItem, теги… «Только целые ID» — меняются только значения
# списка через запятую, равные искомому (riflebullet, но не riflebulletap). Перед заменой видно каждое место,
# ненужные можно снять; переименование предмета переносит и его переводы
class_name FindReplace
extends PickerWindow

# [{item, comp (null — ID предмета), attr, before, after}]
static func find(project: ProjectData, needle: String, replacement: String, whole := true) -> Array:
	var out = []
	var key = needle.strip_edges()
	if key == "": return out
	for item in project.items:
		if (item.identifier.to_lower() == key.to_lower()) if whole else (key.to_lower() in item.identifier.to_lower()):
			out.append({"item": item, "comp": null, "attr": "ID", "before": item.identifier, "after": _swap(item.identifier, key, replacement, whole), "on": true})
		for array_name in ItemData.COMPONENT_ARRAYS:
			for comp in item.get(array_name): _scan(item, comp, key, replacement, whole, out)
	return out

static func _scan(item: ItemData, comp: CustomComponent, key: String, replacement: String, whole: bool, out: Array) -> void:
	for attr in comp.attributes:
		var value = str(comp.attributes[attr])
		var changed = _swap(value, key, replacement, whole)
		if changed != value: out.append({"item": item, "comp": comp, "attr": attr, "before": value, "after": changed, "on": true})
	for sub in comp.subcomponents: _scan(item, sub, key, replacement, whole, out)

# Целые ID — значения списка через запятую (пробелы вокруг сохраняются); иначе — любое вхождение без учёта регистра
static func _swap(value: String, key: String, replacement: String, whole: bool) -> String:
	if not whole: return value.replacen(key, replacement)
	var parts = value.split(",")
	var hit = false
	for i in parts.size():
		if parts[i].strip_edges().to_lower() == key.to_lower():
			var lead = parts[i].length() - parts[i].lstrip(" ").length()
			var trail = parts[i].length() - parts[i].rstrip(" ").length()
			parts[i] = " ".repeat(lead) + replacement + " ".repeat(trail); hit = true
	return ",".join(parts) if hit else value

# Заменить отмеченные; переименованному предмету — и его переводы
static func apply(project: ProjectData, hits: Array) -> int:
	var n = 0
	for h in hits:
		if not h.on: continue
		if h.comp == null:
			for language in project.texts:
				var items: Dictionary = project.texts[language].items
				if items.has(h.before): items[h.after] = items[h.before]; items.erase(h.before)
			h.item.identifier = h.after
		else: h.comp.attributes[h.attr] = h.after
		n += 1
	return n

var ui
var _find: LineEdit
var _replace: LineEdit
var _whole: CheckBox
var _list: VBoxContainer
var _count: Label
var _hits: Array = []

func _init(p_ui, start := ""):
	ui = p_ui
	_init_window("Find and replace", Vector2i(760, 560))
	var col = UIStyle.vbox(10); set_content(col)
	var row = UIStyle.hbox(8); col.add_child(row)
	row.add_child(UIStyle.label("Find", 13))
	_find = UIStyle.line_edit(start, "riflebullet", func(_t): _refresh()); _find.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _find.name = "Find"; row.add_child(_find)
	row.add_child(UIStyle.label("Replace with", 13))
	_replace = UIStyle.line_edit("", "my_bullet", func(_t): _refresh()); _replace.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _replace.name = "Replace"; row.add_child(_replace)
	_whole = CheckBox.new(); _whole.text = "Whole IDs only (riflebullet, not riflebulletap)"; _whole.button_pressed = true; _whole.toggled.connect(func(_on): _refresh())
	col.add_child(_whole)
	_count = UIStyle.label("", 12, UIStyle.TEXT_2); col.add_child(_count)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_list = UIStyle.vbox(4); _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_list)
	var buttons = UIStyle.hbox(8); buttons.alignment = BoxContainer.ALIGNMENT_END; col.add_child(buttons)
	buttons.add_child(UIStyle.button("Close", "", close))
	var go = UIStyle.button("Replace", "Change every ticked place", _apply, "PrimaryButton"); go.name = "ReplaceButton"; buttons.add_child(go)
	_refresh()

func _refresh() -> void:
	for c in _list.get_children(): _list.remove_child(c); c.queue_free()
	_hits = find(ui.current_project, _find.text, _replace.text, _whole.button_pressed)
	var items = []
	for h in _hits:
		if h.item not in items: items.append(h.item)
	if _find.text.strip_edges() == "": _count.text = "Type what to find: an item ID, a tag, a file name…"
	elif _hits.is_empty(): _count.text = "Nothing found."
	else: _count.text = "%d place%s in %d item%s" % [_hits.size(), "" if _hits.size() == 1 else "s", items.size(), "" if items.size() == 1 else "s"]
	for h in _hits:
		var card = UIStyle.panel("Card"); _list.add_child(card)
		var line = UIStyle.hbox(8); card.add_child(line)
		var tick = CheckBox.new(); tick.button_pressed = h.on; tick.toggled.connect(func(on): h.on = on); line.add_child(tick)
		var icon = TextureRect.new(); icon.texture = ui.item_thumbnail(h.item); icon.custom_minimum_size = Vector2(28, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; line.add_child(icon)
		var texts = UIStyle.vbox(1); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; line.add_child(texts)
		var where = "the item's ID" if h.comp == null else ("%s · %s" % [FriendlyNames.part_title(h.comp) if h.comp != h.item.get_general_component() else "Item settings", h.attr])
		texts.add_child(UIStyle.label("%s — %s" % [ui.item_display_name(h.item), where], 13))
		var change = UIStyle.mono("%s  →  %s" % [h.before, h.after], 11, UIStyle.TEXT_2); change.clip_text = true; texts.add_child(change)

func _apply() -> void:
	if _replace.text.strip_edges() == "" and _whole.button_pressed: ui.toast("Type what to replace it with."); return
	var n = apply(ui.current_project, _hits)
	if n == 0: return
	ui._maybe_take_snapshot(); ui.update_ui_from_item(true); ui.sidebar.refresh()
	ui.toast("Replaced %d place%s." % [n, "" if n == 1 else "s"])
	_refresh()
