# CreativeMenu.gd
# Меню предметов песочницы (как творческий режим): всё, что персонаж может взять, — по вкладкам категорий игры,
# с поиском и значками. «This project» — предметы проекта и то, что с ними связано: патроны и магазины, которые
# в них кладут, и контейнеры, которые их принимают. Щелчок — в инвентарь, Shift+щелчок — полная стопка
class_name CreativeMenu
extends PanelContainer

const CATEGORY_ORDER = ["Weapon", "Equipment", "Diving", "Medical", "Material", "Fuel", "Electrical", "Machine", "Alien", "Misc", "Decorative"]
const GENERIC_TAGS = ["smallitem", "mediumitem", "largeitem", "weapon", "gun", "tool", "item", "container", "provocativetohumanai", "gunsmith",
	"mountableweapon", "clothing", "light", "chem", "medical", "diving", "deepdiving", "human", "logic", "wire", "handheldammo"]
const MAX_SHOWN = 300
const HINT = "Click: give one in the sandbox · Shift+click: a full stack · Drag: into the sandbox or a recipe"

var ui
var preview
var _tab := "This project"
var _tabs: HFlowContainer
var _search: LineEdit
var _grid: HFlowContainer
var _info: Label
var _items: Array = []
var _category: OptionButton          # в узкой панели справа категории — списком, а не кнопками
var category_names: Array = []

func _init(p_ui, p_preview, in_window := false):
	ui = p_ui; preview = p_preview
	theme_type_variation = "Card"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col = UIStyle.vbox(6); add_child(col)
	if not in_window:
		var top = UIStyle.hbox(6); col.add_child(top)
		var title = UIStyle.title("Items", 15); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(title)
		top.add_child(UIStyle.button("×", "Close (I)", func(): visible = false; preview.grab_focus(), "FlatButton"))
	_tabs = HFlowContainer.new(); _tabs.add_theme_constant_override("h_separation", 4); _tabs.add_theme_constant_override("v_separation", 4)
	col.add_child(_tabs)
	_search = UIStyle.line_edit("", "Search all items", func(_t): _fill())
	if in_window:
		_tabs.visible = false
		var row = UIStyle.hbox(6); col.add_child(row)
		_category = OptionButton.new(); _category.name = "Category"; _category.fit_to_longest_item = false
		_category.custom_minimum_size.x = 110; _category.tooltip_text = "Which items to show"
		_category.item_selected.connect(func(i): _tab = category_names[i]; _search.text = ""; _fill())
		row.add_child(_category)
		_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(_search)
	else:
		col.add_child(_search)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.custom_minimum_size.y = 160
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_grid = HFlowContainer.new(); _grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 4); _grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(_grid)
	_info = UIStyle.muted(HINT, 11)
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _info.custom_minimum_size.y = 34
	col.add_child(_info)

func toggle() -> void:
	visible = not visible
	if visible: refresh()

func refresh() -> void:
	_items = _all_items()
	# Категории без учёта регистра (моды пишут и «alien», и «Alien»)
	var categories = {}
	for item in _items:
		for c in item.category.split(",", false):
			var key = c.strip_edges()
			var known = CATEGORY_ORDER.filter(func(k): return k.to_lower() == key.to_lower())
			if not known.is_empty(): key = known[0]
			elif categories.keys().any(func(k): return k.to_lower() == key.to_lower()): continue
			categories[key] = true
	for child in _tabs.get_children(): child.queue_free()
	var names = ["This project"]
	for c in CATEGORY_ORDER:
		if categories.has(c): names.append(c)
	for c in categories:
		if c not in names and c != "": names.append(c)
	names.append("All")
	if _tab not in names: _tab = "This project"
	category_names = names
	if _category:
		_category.clear()
		for i in names.size():
			_category.add_item(names[i], i)
			if names[i] == _tab: _category.select(i)
		_fill()
		return
	for name in names:
		var b = UIStyle.button(name, "", func(): _tab = name; _search.text = ""; refresh(), "PrimaryButton" if name == _tab else "")
		b.add_theme_font_size_override("font_size", 11); b.custom_minimum_size.y = 24
		_tabs.add_child(b)
	_fill()

# Всё, что персонаж может взять: предметы проекта и игры (кроме спрятанных из меню игры)
func _all_items() -> Array:
	var project = ui.current_project.items if ui.current_project else []
	var out = project.filter(func(it): return preview.is_storable(it))
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog and catalog.is_loaded:
		for it in catalog.items:
			if it.has_meta("variant_of") and ItemPreview._attr(it.get_general_component(), "hideinmenus").to_lower() == "true": continue
			if ItemPreview._attr(it.get_general_component(), "hideinmenus").to_lower() == "true": continue
			if preview.is_storable(it): out.append(it)
	return out

func _project_items() -> Array:
	if ui.current_project == null: return []
	return related_items(ui.current_project.items.filter(func(it): return preview.is_storable(it)), _items)

# Предметы проекта и связанные с ними (из candidates): что кладут в их слоты и контейнеры, которые называют их
# (или их особый тег)
static func related_items(project: Array, candidates: Array) -> Array:
	var out = project.duplicate()
	var names_needed = {}
	for item in project:
		for comp in item.custom_components:
			if comp.component_name != "ItemContainer": continue
			for g in ItemPreview.slot_groups(comp):
				for rule in g.rules:
					# Слоты «для чего угодно» (smallitem и подобные) не делают предметы связанными — только особые
					for id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]):
						if id not in GENERIC_TAGS: names_needed[id] = true
	var own_names = {}
	for item in project:
		for n in ItemPreview._item_names(item):
			if n not in GENERIC_TAGS: own_names[n] = true
	for item in candidates:
		if item in out: continue
		var names = ItemPreview._item_names(item)
		if names.any(func(n): return names_needed.has(n)):
			out.append(item); continue
		for comp in item.custom_components:
			if comp.component_name != "ItemContainer": continue
			var accepts_own = false
			for g in ItemPreview.slot_groups(comp):
				for rule in g.rules:
					if ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]).any(func(n): return own_names.has(n)): accepts_own = true
			if accepts_own: out.append(item); break
	return out

# Данные перетаскивания предмета игры или проекта (и картинка под курсором)
static func drag_item(from: Control, item: ItemData) -> Dictionary:
	var pic = TextureRect.new(); pic.texture = from.icon if from is Button else null
	pic.custom_minimum_size = Vector2(40, 40); pic.size = Vector2(40, 40); pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.modulate.a = 0.85
	from.set_drag_preview(pic)
	return {"game_item": item.identifier}

func _fill() -> void:
	for child in _grid.get_children(): child.queue_free()
	var query = _search.text.strip_edges().to_lower()
	var list: Array
	if query != "": list = _items
	elif _tab == "This project": list = _project_items()
	elif _tab == "All": list = _items
	else: list = _items.filter(func(it): return _tab.to_lower() in Array(it.category.split(",", false)).map(func(c): return c.strip_edges().to_lower()))
	var shown = 0
	for item in list:
		if shown >= MAX_SHOWN: break
		var name = ItemIcons.item_name(ui, item)
		if query != "" and query not in name.to_lower() and query not in item.identifier.to_lower(): continue
		shown += 1
		var b = ItemTipButton.new(ui, item); b.flat = true; b.custom_minimum_size = Vector2(54, 54)
		b.icon = ItemIcons.item_icon(ui, item); b.expand_icon = true; b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if b.icon == null: b.text = name.left(6); b.add_theme_font_size_override("font_size", 10)
		var description = ItemIcons.item_description(ui, item)
		b.tooltip_text = name + ("\n\n" + description if description != "" else "") + "\n\n" + item.identifier
		b.mouse_entered.connect(func(): _info.text = name + (" — " + description if description != "" else ""))
		# Перетащить на страницу Crafting / Deconstruction — станет ингредиентом или итогом разборки
		b.set_drag_forwarding(func(_at): return drag_item(b, item), Callable(), Callable())
		# Щелчок (отпускание без перетаскивания) — в инвентарь
		b.gui_input.connect(func(event):
			if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and b.get_global_rect().has_point(event.global_position):
				var count = 1
				if event.shift_pressed: count = maxi(ItemPreview._attr(item.get_general_component(), "maxstacksize", "1").to_int(), 1)
				if preview.mode != ItemPreview.Mode.CHARACTER: ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
				for i in count: preview.play.give(item)
				_info.text = "Added %s%s" % [name, " ×%d" % count if count > 1 else ""]
				b.accept_event())
		_grid.add_child(b)
	if shown == 0: _info.text = "Nothing here." if query == "" else "Nothing found."
	else: _info.text = HINT
