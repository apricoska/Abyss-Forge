# SlotEditor.gd
# Слоты контейнера на странице <ItemContainer>: так, как они откроются в игре над предметом (столбцов — √слотов,
# не больше slotsperrow; ряды снизу вверх), группы слотов своим цветом — основные и каждый <SubContainer>, —
# в пустых слотах значок того, что туда кладут. Ниже по группе: сколько слотов, сколько в стопке, что можно класть
# (выбор по картинкам: группы-теги и предметы); новая группа слотов, сколько слотов в ряду
class_name SlotEditor
extends VBoxContainer

const GROUP_COLORS = [Color("#5EF4B4"), Color("#F4C95E"), Color("#5EB8F4"), Color("#F47E5E"), Color("#C45EF4"), Color("#F45EA8")]
const RULE_KEYS = ["items", "item", "identifiers", "tags", "identifier", "tag"]

var ui
var comp: CustomComponent

func _init(p_ui, p_comp: CustomComponent):
	ui = p_ui; comp = p_comp
	add_theme_constant_override("separation", 8)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var view = SlotView.new(ui, comp); add_child(view)
	var groups = ItemPreview.slot_groups(comp)
	var per_row = UIStyle.hbox(8); add_child(per_row)
	per_row.add_child(UIStyle.label("Slots per row", 13, UIStyle.TEXT_2))
	var spin = _spin(maxi(ItemPreview._attr(comp, "slotsperrow", "5").to_int(), 1), 1, 20, func(v): _set_number(comp, "slotsperrow", v))
	spin.tooltip_text = "The most slots in a row. The game opens the slots above the item in √(slots) columns, but not more than this"
	per_row.add_child(spin)
	var subs = comp.subcomponents.filter(func(c): return c.component_name.to_lower() == "subcontainer")
	var owners = [comp] + subs
	for g in owners.size():
		add_child(_group_row(owners[g], g, g == 0))
	var add = UIStyle.button("+ Add a slot group", "Extra slots with their own rules (a <SubContainer>), e.g. a flashlight slot on a gun", func():
		var sub = CustomComponent.new(); sub.component_name = "SubContainer"; sub.attributes = {"capacity": "1", "maxstacksize": "1"}
		comp.subcomponents.append(sub); _changed(), "AccentLink")
	add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add_child(add)

func _changed() -> void:
	ui._maybe_take_snapshot()
	ui._rebuild_page()
	ui.preview.queue_redraw()

func _set_number(target: CustomComponent, key: String, value) -> void:
	target.attributes[ItemPreview._attr_key(target, key)] = str(int(value))
	_changed()

func _spin(value: int, lo: int, hi: int, on_change: Callable) -> SpinBox:
	var spin = SpinBox.new(); spin.min_value = lo; spin.max_value = hi; spin.value = value
	spin.custom_minimum_size.x = 70; spin.select_all_on_focus = true
	spin.value_changed.connect(on_change)
	return spin

func _group_row(owner: CustomComponent, index: int, main: bool) -> Control:
	var panel = UIStyle.panel("FormRow")
	var row = UIStyle.hbox(8); panel.add_child(row)
	var swatch = ColorRect.new(); swatch.color = GROUP_COLORS[index % GROUP_COLORS.size()]; swatch.custom_minimum_size = Vector2(6, 30)
	row.add_child(swatch)
	var name = UIStyle.label("Main slots" if main else "Extra slots %d" % index, 13); name.custom_minimum_size.x = 96
	row.add_child(name)
	var capacity = maxi(ItemPreview._attr(owner, "capacity", "5" if main else "1").to_int(), 0)
	var cap_spin = _spin(capacity, 0, 100, func(v): _set_number(owner, "capacity", v))
	cap_spin.prefix = "×"; cap_spin.tooltip_text = "How many slots"
	row.add_child(cap_spin)
	var stack_spin = _spin(maxi(ItemPreview._attr(owner, "maxstacksize", "64" if main else ItemPreview._attr(comp, "maxstacksize", "64")).to_int(), 1), 1, 64, func(v): _set_number(owner, "maxstacksize", v))
	stack_spin.prefix = "stack "; stack_spin.tooltip_text = "How many items stack in one slot (and the item's own maxstacksize)"
	row.add_child(stack_spin)
	var fits = UIStyle.hbox(2); fits.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(fits)
	var ids = _rule_ids(owner)
	if ids.is_empty(): fits.add_child(UIStyle.label("anything", 12, UIStyle.TEXT_2))
	for id in ids.slice(0, 8):
		var found = ui.preview._find_item(id)
		var icon = TextureRect.new(); icon.texture = ItemIcons.item_icon(ui, found) if found else null
		icon.custom_minimum_size = Vector2(28, 28); icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.tooltip_text = id; icon.mouse_filter = Control.MOUSE_FILTER_STOP
		fits.add_child(icon if icon.texture else UIStyle.label(id, 11, UIStyle.TEXT_2))
	if ids.size() > 8: fits.add_child(UIStyle.label("+%d" % (ids.size() - 8), 11, UIStyle.TEXT_2))
	row.add_child(UIStyle.button("What fits…", "Choose groups (tags) and items that can go into these slots", func():
		Pickers.open_items(ui, ",".join(ids), false, func(value: String):
			_set_rules(owner, Array(value.split(",", false)).map(func(s): return s.strip_edges().to_lower()))
			_changed())))
	if not main:
		row.add_child(UIStyle.button("×", "Remove this slot group", func(): comp.subcomponents.erase(owner); _changed(), "FlatButton"))
	return panel

static func _rule_ids(owner: CustomComponent) -> Array:
	var ids = []
	for rule in owner.subcomponents:
		if rule.component_name.to_lower() == "containable":
			for id in ItemPreview._id_list(rule, RULE_KEYS):
				if id not in ids: ids.append(id)
	return ids

# Записать, что можно класть: у правил <Containable> остаются выбранные (со своими itempos, hide...), пустые убираются,
# новое дописывается в первое правило (или новое)
static func _set_rules(owner: CustomComponent, selected: Array) -> void:
	var left = selected.duplicate()
	var rules = owner.subcomponents.filter(func(c): return c.component_name.to_lower() == "containable")
	var kept_rules = []
	for rule in rules:
		var key = ""
		for k in RULE_KEYS:
			if ItemPreview._attr(rule, k) != "": key = ItemPreview._attr_key(rule, k); break
		var kept = ItemPreview._id_list(rule, RULE_KEYS).filter(func(i): return i in left)
		for i in kept: left.erase(i)
		if kept.is_empty() and key != "": owner.subcomponents.erase(rule)
		elif key != "": rule.attributes[key] = ",".join(kept); kept_rules.append(rule)
	if left.is_empty(): return
	var target: CustomComponent = kept_rules[0] if not kept_rules.is_empty() else null
	if target == null:
		target = CustomComponent.new(); target.component_name = "Containable"; owner.subcomponents.append(target)
		target.attributes["items"] = ",".join(left)
	else:
		var key = "items"
		for k in RULE_KEYS:
			if ItemPreview._attr(target, k) != "": key = ItemPreview._attr_key(target, k); break
		target.attributes[key] = ",".join(ItemPreview._id_list(target, RULE_KEYS) + left)

# Картинка слотов, как их откроет игра
class SlotView extends Control:
	const SLOT = 52.0
	const GAP = Vector2(8, 18)
	var ui
	var comp: CustomComponent

	func _init(p_ui, p_comp: CustomComponent):
		ui = p_ui; comp = p_comp
		var total = maxi(ItemPreview.container_capacity(comp), 1)
		var columns = _columns(total)
		var rows = ceili(float(total) / columns)
		custom_minimum_size = Vector2(columns * (SLOT + GAP.x) + 20, rows * (SLOT + GAP.y) + 30)
		mouse_filter = Control.MOUSE_FILTER_PASS

	func _columns(total: int) -> int:
		return clampi(int(floor(sqrt(float(total)))), 1, maxi(ItemPreview._attr(comp, "slotsperrow", "5").to_int(), 1))

	func _draw() -> void:
		var total = ItemPreview.container_capacity(comp)
		if total == 0:
			draw_string(get_theme_default_font(), Vector2(4, 20), "No slots yet", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(13), UIStyle.TEXT_2); return
		var columns = _columns(total)
		var rows = ceili(float(total) / columns)
		var slot_path = ui.game_folder().path_join("Content/UI/InventoryUIAtlas.png")
		var slot_tex = ItemIcons.region_texture(ui, "Content/UI/InventoryUIAtlas.png", ItemPreview.SLOT_SPRITE_RECT) if FileAccess.file_exists(slot_path) else null
		var icons = {}
		for sub in comp.subcomponents:
			if sub.component_name.to_lower() == "sloticon": icons[ItemPreview._attr(sub, "slotindex", "-1").to_int()] = sub
		var groups = ItemPreview.slot_groups(comp)
		var width = columns * (SLOT + GAP.x) - GAP.x
		var start = Vector2((size.x - width) / 2.0, 6 + (rows - 1) * (SLOT + GAP.y))
		for i in total:
			var r = Rect2(start + Vector2((i % columns) * (SLOT + GAP.x), -(i / columns) * (SLOT + GAP.y)), Vector2(SLOT, SLOT))
			var g = 0
			for k in groups.size():
				if i >= groups[k].first and i < groups[k].first + groups[k].count: g = k
			if slot_tex: draw_texture_rect(slot_tex, r, false)
			else: draw_rect(r, Color(0.1, 0.14, 0.12))
			var color = SlotEditor.GROUP_COLORS[g % SlotEditor.GROUP_COLORS.size()]
			draw_rect(r.grow(1), color, false, 2.0)
			var icon: Texture2D = null
			if icons.has(i): icon = ItemIcons.region_texture(ui, ItemPreview._attr(icons[i], "texture"), ItemPreview._parse_rect(ItemPreview._attr(icons[i], "sourcerect")))
			if icon == null:
				var ids = SlotEditor._rule_ids_of(groups[g].rules)
				var found = ui.preview._find_item(ids[0]) if not ids.is_empty() else null
				icon = ItemIcons.item_icon(ui, found) if found else null
			if icon:
				var k = minf((SLOT - 14) / icon.get_size().x, (SLOT - 14) / icon.get_size().y)
				var s = icon.get_size() * k
				draw_texture_rect(icon, Rect2(r.get_center() - s / 2.0, s), false, Color(1, 1, 1, 0.45))
			draw_string(get_theme_default_font(), r.position + Vector2(4, 13), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(10), Color(color, 0.9))
		draw_string(get_theme_default_font(), Vector2(4, size.y - 6), "How the slots open above the item in the game", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11), UIStyle.MUTED)

static func _rule_ids_of(rules: Array) -> Array:
	var ids = []
	for rule in rules: ids += ItemPreview._id_list(rule, RULE_KEYS)
	return ids
