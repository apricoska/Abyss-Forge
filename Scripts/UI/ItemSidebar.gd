# ItemSidebar.gd
# Список предметов справа. У выбранного предмета под ним — его страницы и поведения;
# если открыт вложенный элемент, путь к нему виден тут же, с отступом
class_name ItemSidebar
extends PanelContainer

const PAGES = [["overview", "Overview"], ["looks", "Looks"], ["shop", "Shop"], ["crafting", "Crafting"],
	["deconstruction", "Deconstruction"], ["physics", "Physics"]]
# Страница раздела «выключена», если раздел не экспортируется или пуст
const PAGE_SECTIONS = {"shop": ["enable_price", "price_components"], "crafting": ["enable_fabrication", "fabrication_components"],
	"deconstruction": ["enable_deconstruction", "deconstruction_components"], "physics": ["enable_physics", "physics_components"]}

var ui
var search: LineEdit
var list: VBoxContainer
var _context_menu: PopupMenu
var _context_index := -1
var _badges := {}   # страница → метка с «!» / «off»
var _expanded := {} # элемент → развёрнуты ли его части в дереве

func _init(p_ui):
	ui = p_ui
	theme_type_variation = "SidePanelRight"; custom_minimum_size.x = 270
	var col = UIStyle.vbox(0); add_child(col)
	var top = UIStyle.margin(10, 10, 10, 6); col.add_child(top)
	var row = UIStyle.hbox(6); top.add_child(row)
	search = UIStyle.line_edit("", "Find item", func(_t): refresh()); row.add_child(search)
	var add = MenuButton.new(); add.text = "+"; add.flat = false; add.tooltip_text = "Add an item"; add.custom_minimum_size.x = 34
	add.get_popup().add_item("New empty item", 0); add.get_popup().add_item("Copy an item from the game…", 1)
	add.get_popup().add_item("Import from an XML file…", 2); add.get_popup().add_item("From a template…", 3)
	add.get_popup().add_item("Step-by-step wizard…", 4)
	add.get_popup().id_pressed.connect(func(id):
		if id == 0: ui._on_add_item()
		elif id == 3: ui.show_templates()
		elif id == 4: ui.show_item_wizard()
		elif id == 1: ui.show_vanilla_browser()
		else: ui._on_import_xml())
	row.add_child(add)

	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	var m = UIStyle.margin(8, 2, 8, 12); m.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(m)
	list = UIStyle.vbox(1); m.add_child(list)

	_context_menu = PopupMenu.new(); add_child(_context_menu)
	_context_menu.add_item("Duplicate", 0); _context_menu.add_item("Find usages", 2); _context_menu.add_separator(); _context_menu.add_item("Delete", 1)
	_context_menu.id_pressed.connect(func(id):
		if _context_index != ui.current_project.active_item_index: ui._on_item_selected(_context_index)
		if id == 0: ui._on_duplicate_item()
		elif id == 2: ui.find_usages(ui.current_item.identifier)
		else: ui._on_remove_item())

func refresh():
	# Колонка спрятана; на экране — полка предметов и шапка инспектора, обновляются вместе с ней
	if ui.shelf: ui.shelf.refresh()
	if ui.inspector_header: ui.inspector_header.refresh()
	if ui.current_project == null: return
	for child in list.get_children(): child.queue_free()
	_badges.clear()
	var query = search.text.strip_edges().to_lower()
	var items = ui.current_project.items
	for i in items.size():
		var item = items[i]
		var active = i == ui.current_project.active_item_index
		if query != "" and not active and query not in item.identifier.to_lower() and query not in item.item_name.to_lower(): continue
		list.add_child(_item_row(item, i, active))
		if active: list.add_child(_item_pages(item))
	refresh_badges()

# Строка предмета: миниатюра, название, ID (у выбранного)
func _item_row(item: ItemData, index: int, active: bool) -> Button:
	var b = ItemTipButton.new(ui, item); b.theme_type_variation = "NavButtonSelected" if active else "NavButton"
	b.custom_minimum_size.y = 44 if active else 32; b.tooltip_text = item.identifier
	b.pressed.connect(func(): if not active: ui._on_item_selected(index))
	b.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_context_index = index
			_context_menu.popup_on_parent(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ONE)))
	var row = UIStyle.hbox(10); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 4; row.offset_right = -8
	b.add_child(row)
	# Цвет категории — как «редкость» в игре: оружие красное, медицина зелёная…
	row.add_child(GameIcons.category_stripe(item.category, 30.0 if active else 22.0))

	var thumb_box = PanelContainer.new(); thumb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_box.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.INPUT, UIStyle.INPUT_LINE, 5, 1, 1))
	thumb_box.custom_minimum_size = Vector2(28, 28) if active else Vector2(22, 22)
	thumb_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var thumb = TextureRect.new(); thumb.texture = ui.item_thumbnail(item); thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_box.add_child(thumb); row.add_child(thumb_box)

	var names = UIStyle.vbox(0); names.alignment = BoxContainer.ALIGNMENT_CENTER; names.mouse_filter = Control.MOUSE_FILTER_IGNORE
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(names)
	var title = UIStyle.label(ui.item_display_name(item), 14, UIStyle.TEXT if active else UIStyle.TEXT_2)
	title.clip_text = true; title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if active: title.add_theme_font_override("font", UIStyle.bold_font())
	names.add_child(title)
	if active and item.identifier != item.item_name and item.identifier != "":
		var id_label = UIStyle.mono(item.identifier, 11, UIStyle.TEXT_2); id_label.clip_text = true
		id_label.mouse_filter = Control.MOUSE_FILTER_IGNORE; names.add_child(id_label)
	# Насколько готов к игре: кольцо, в подсказке — чего не хватает
	var health = ItemHealth.evaluate(ui, item)
	var ring = ItemHealth.Ring.new(health.score); ring.tooltip_text = ItemHealth.tooltip(health); ring.name = "Health"
	ring.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(ring)
	b.tooltip_text = item.identifier + "\n" + ItemHealth.tooltip(health)
	return b

# Страницы выбранного предмета и его поведения
func _item_pages(item: ItemData) -> Control:
	var outer = UIStyle.margin(12, 4, 0, 10)
	var line = PanelContainer.new(); line.add_theme_stylebox_override("panel", UIStyle._side_box(Color.TRANSPARENT, 1, 0, 0, 0, UIStyle.LINE, 0, 0))
	outer.add_child(line)
	var col = UIStyle.vbox(1); line.add_child(UIStyle.margin(8)); line.get_child(0).add_child(col)

	var chain = ui.component_chain(ui.page_comp) if ui.page_name == "component" else []
	var owner_page = ui.ARRAY_PAGES.get(chain[0], "") if not chain.is_empty() else ""
	for page in PAGES:
		var selected = ui.page_name == page[0] or owner_page == page[0]
		var b = _nav_button(page[1], selected and ui.page_name == page[0], func(): ui.open_page(page[0]), 0, GameIcons.page_icon(ui, page[0]), GameIcons.page_color(page[0]))
		col.add_child(b)
		_badges[page[0]] = b.get_meta("badge")
		# Открытая часть раздела (магазин конкретного торговца, ингредиент...) — под страницей раздела
		if owner_page == page[0]: _add_chain(col, chain[1], 1)

	var header = UIStyle.hbox(4); col.add_child(UIStyle.margin(0, 10)); col.add_child(header)
	var section = UIStyle.section("What it does"); section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(UIStyle.margin(10)); header.add_child(section)
	header.add_child(UIStyle.button("+ Add", "Add a behavior: shooting, holding items, giving light…", func(): ui.show_add_behavior(), "AccentLink"))

	if item.custom_components.is_empty():
		var box = UIStyle.vbox(6)
		col.add_child(UIStyle.margin(10)); col.get_child(col.get_child_count() - 1).add_child(box)
		box.add_child(UIStyle.muted("Nothing yet. Popular:", 12))
		box.add_child(EditorPage.suggestion_chips(ui, EditorPage.POPULAR_BEHAVIORS, func(n): ui.add_behavior(n), true))
	var path = chain[1] if owner_page == "component" else []
	for comp in item.custom_components: _add_tree(col, comp, 0, path)
	return outer

# Дерево «что делает»: у элемента с частями — стрелка ▸/▾, чтобы развернуть их (и дальше вглубь).
# Путь к открытой странице развёрнут сам, пока его не свернули
func _add_tree(col: VBoxContainer, comp: CustomComponent, depth: int, path: Array) -> void:
	var title = FriendlyNames.behavior_name(comp.component_name) if depth == 0 else FriendlyNames.part_title(comp)
	# Несколько одинаковых строк (три «Where bots store it») — различать по главному значению
	if depth == 0 and comp.component_name.to_lower() == "preferredcontainer":
		var where = ItemPreview._attr(comp, "primary", ItemPreview._attr(comp, "secondary"))
		if where != "": title += ": " + where.split(",")[0].strip_edges()
	var open = _expanded.get(comp, comp in path and comp != ui.page_comp)
	var b = _nav_button(title, ui.page_comp == comp, func(): ui.open_page("component", comp), depth,
		GameIcons.behavior_icon(ui, comp.component_name) if depth == 0 else Pickers.part_icon(ui, comp))
	b.tooltip_text = comp.component_name
	if not comp.subcomponents.is_empty():
		var fold = Button.new(); fold.flat = true; fold.text = "▾" if open else "▸"; fold.focus_mode = Control.FOCUS_NONE
		fold.tooltip_text = "Hide the parts" if open else "Show the parts (%d)" % comp.subcomponents.size()
		fold.custom_minimum_size = Vector2(20, 24); fold.add_theme_font_size_override("font_size", 12)
		fold.add_theme_color_override("font_color", UIStyle.ACCENT)
		fold.pressed.connect(func(): _expanded[comp] = not open; refresh())
		var row: HBoxContainer = b.get_child(0)
		row.add_child(fold); row.move_child(fold, 0)
		var label: Label = b.get_meta("label")
		label.text = label.text.trim_prefix("› ")
	else:
		# Без частей — пустое место вместо стрелки, чтобы соседи одного уровня стояли ровно, а не «внутри» друг друга
		var row: HBoxContainer = b.get_child(0)
		var gap = Button.new(); gap.flat = true; gap.text = "▸"; gap.focus_mode = Control.FOCUS_NONE
		gap.custom_minimum_size = Vector2(20, 24); gap.add_theme_font_size_override("font_size", 12)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE; gap.modulate = Color.TRANSPARENT
		row.add_child(gap); row.move_child(gap, 0)
		var label: Label = b.get_meta("label")
		label.text = label.text.trim_prefix("› ")
	col.add_child(b)
	if open:
		for sub in comp.subcomponents: _add_tree(col, sub, depth + 1, path)

# Вложенные элементы на пути к открытому (каждый следующий — с бо́льшим отступом)
func _add_chain(col: VBoxContainer, comps: Array, depth: int):
	for comp in comps:
		var b = _nav_button(FriendlyNames.part_title(comp), ui.page_comp == comp, func(): ui.open_page("component", comp), depth)
		b.tooltip_text = comp.component_name
		col.add_child(b); depth += 1

func _nav_button(text: String, selected: bool, on_pressed: Callable, depth := 0, icon: Texture2D = null, tint := Color.TRANSPARENT) -> Button:
	var b = Button.new(); b.theme_type_variation = "NavButtonSelected" if selected else "NavButton"
	b.custom_minimum_size.y = 30; b.pressed.connect(on_pressed)
	var row = UIStyle.hbox(6); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 10 + depth * 14; row.offset_right = -8
	b.add_child(row)
	# Значок из игры (страница, поведение); без значка — пустое место того же размера, чтобы подписи стояли ровно
	var pic = TextureRect.new(); pic.texture = icon; pic.custom_minimum_size = Vector2(18, 18)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER; pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not selected: pic.modulate = Color(1, 1, 1, 0.8)
	if tint.a > 0.0:
		# Страница: цветная полоска слева и значок-«наклейка» в рамке цвета страницы
		var stripe = ColorRect.new(); stripe.color = Color(tint, 1.0 if selected else 0.45); stripe.custom_minimum_size = Vector2(3, 20)
		stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER; stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE; stripe.name = "PageStripe"
		row.add_child(stripe)
		var sticker = PanelContainer.new(); sticker.mouse_filter = Control.MOUSE_FILTER_IGNORE; sticker.name = "Sticker"
		sticker.add_theme_stylebox_override("panel", UIStyle.box(Color(tint, 0.22 if selected else 0.12), Color(tint, 0.9 if selected else 0.5), 6, 2, 2, 1))
		sticker.add_child(pic); row.add_child(sticker)
	else: row.add_child(pic)
	var label = UIStyle.label(("› " if depth > 0 else "") + text, 14, UIStyle.TEXT if selected else UIStyle.TEXT_2)
	label.clip_text = true; label.size_flags_horizontal = Control.SIZE_EXPAND_FILL; label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	b.set_meta("label", label)
	var badge = UIStyle.label("", 11, UIStyle.MUTED); badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; row.add_child(badge)
	b.set_meta("badge", badge)
	return b

# Отметки у страниц: «!» — есть проблема, «off» — раздел не экспортируется
func refresh_badges():
	if ui.inspector_header: ui.inspector_header.refresh()
	var item = ui.current_item
	var problems = ui.item_problems()
	for page in _badges:
		var badge: Label = _badges[page]
		if not is_instance_valid(badge): continue
		var has_problem = problems.any(func(p): return p.page == page)
		if has_problem:
			badge.text = "!"; badge.add_theme_color_override("font_color", UIStyle.WARN)
			badge.add_theme_font_override("font", UIStyle.bold_font())
		elif PAGE_SECTIONS.has(page) and (not item.get(PAGE_SECTIONS[page][0]) or item.get(PAGE_SECTIONS[page][1]).is_empty()):
			badge.text = "off"; badge.add_theme_color_override("font_color", UIStyle.MUTED)
		else: badge.text = ""
