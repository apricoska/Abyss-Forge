# SectionPage.gd
# Магазин, крафт, разборка и физика: переключатель «есть ли это у предмета», наглядная схема (рецепт: что нужно → что
# получится; разборка: предмет → что из него выйдет), настройки корневого элемента и карточки частей со значками —
# магазины, ингредиенты, навыки, итоги разборки. Щелчок по карточке (или по плитке схемы) раскрывает прямо под ней
# все её настройки, без перехода на другую страницу
class_name SectionPage
extends EditorPage

const SECTIONS = {
	"shop": {"title": "Shop", "description": "Where the item is sold and for how much.", "toggle": "Has a price",
		"flag": "enable_price", "array": "price_components", "root": "Price", "off": "No price: stores don't sell it and it's worth nothing. Turn this on to set a price."},
	"crafting": {"title": "Crafting", "description": "What it takes to make this item at a fabricator.", "toggle": "Can be crafted",
		"flag": "enable_fabrication", "array": "fabrication_components", "root": "Fabricate", "off": "Can't be crafted. Turn this on to add a recipe."},
	"deconstruction": {"title": "Deconstruction", "description": "What the item breaks down into at a deconstructor.", "toggle": "Can be deconstructed",
		"flag": "enable_deconstruction", "array": "deconstruction_components", "root": "Deconstruct", "off": "Gives nothing back. Turn this on to choose what it breaks into."},
	"physics": {"title": "Physics", "description": "Shape and weight of the item when it lies in the world.", "toggle": "Has a physics body",
		"flag": "enable_physics", "array": "physics_components", "root": "Body", "off": "No physics body: the game uses its defaults."},
}
# Части, у которых есть свои карточки (остальные — в «Other parts»)
const TABLE_PARTS = {"Price": ["Price"], "Fabricate": ["RequiredItem", "RequiredSkill"], "Deconstruct": ["Item"], "Body": []}
const CARD_TIP = "Click to see and change all its settings"
const MAP_ATLAS = "Content/Map/MapAtlas.png"
const ICONS_ATLAS = "Content/UI/MainIconsAtlas.png"
const MAP_COLOR = Color8(128, 206, 175)
# Магазины игры: название и значок — место на карте (LocationTypes.xml), работа продавца (Jobs.xml) или его товар
const STORES = {
	"merchantoutpost": ["Outpost store", "map", Rect2(256, 512, 128, 128)],
	"merchantcity": ["City store", "map", Rect2(384, 512, 128, 128)],
	"merchantresearch": ["Research station store", "map", Rect2(512, 512, 128, 128)],
	"merchantmilitary": ["Military outpost store", "map", Rect2(640, 512, 128, 128)],
	"merchantmine": ["Mining colony store", "map", Rect2(256, 640, 128, 128)],
	"merchantarmory": ["Armory (arms dealer)", "job", Rect2(256, 256, 128, 128)],
	"merchantengineering": ["Engineering supplies", "job", Rect2(768, 256, 128, 128)],
	"merchantmedical": ["Medical supplies", "job", Rect2(512, 256, 128, 128)],
	"merchantclown": ["Clowning supplies", "item", "clownmask"],
	"merchanthusk": ["Devotee supplies (cultists)", "item", "huskeggs"],
	"merchantnightclub": ["Nightclub", "item", "rum"],
}
# Навыки: значок работы, для которой навык главный (Jobs.xml), и цвет
const SKILLS = {
	"weapons": ["Weapons", Rect2(256, 256, 128, 128), Color("#E8806A")],
	"medical": ["Medical", Rect2(512, 256, 128, 128), Color("#8FD68A")],
	"mechanical": ["Mechanical", Rect2(896, 256, 128, 128), Color("#E8B05A")],
	"electrical": ["Electrical", Rect2(768, 256, 128, 128), Color("#F0D86A")],
	"helm": ["Helm", Rect2(384, 256, 128, 128), Color("#7CC8F2")],
}

static var _open := {}               # раскрытые карточки (часть → true): переживают перестройку страницы

var section: Dictionary
var page: String
var _cards := {}                     # часть → {card, details, arrow, pic, title, subtitle, describe, root, built}
var _strips: Array = []              # [{box, build}] — схемы, которые перерисовываются при правках
var _root_forms := {}                # корневой элемент → его форма настроек

func _init(p_ui, p_page: String):
	super(p_ui)
	page = p_page; section = SECTIONS[page]
	var item: ItemData = ui.current_item
	var enabled: bool = item.get(section.flag) and not item.get(section.array).is_empty()

	var toggle = CheckBox.new(); toggle.text = section.toggle; toggle.button_pressed = enabled
	toggle.toggled.connect(_on_toggled)
	header_art = GameIcons.page_art(ui, page)
	add_header(section.title, section.description, "", [toggle])

	if not enabled:
		# Выключено — объяснить и дать большую кнопку, а не только флажок в углу
		var card = UIStyle.panel("Card"); add_child(card)
		var col = UIStyle.vbox(10); card.add_child(col)
		var text = UIStyle.label(section.off, 14, UIStyle.TEXT_2); text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(text)
		var on = UIStyle.button("Turn on: " + section.toggle, "", func(): toggle.button_pressed = true, "PrimaryButton")
		on.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; on.name = "TurnOn"; col.add_child(on)
		return

	var roots: Array = item.get(section.array)
	for i in roots.size():
		var root: CustomComponent = roots[i]
		var box = self if roots.size() == 1 else add_section("%s %d" % ["Recipe" if page == "crafting" else section.title, i + 1])
		if roots.size() > 1:
			var menu = EditorPage.actions_menu([["Remove this one", func(): ui.current_item.remove_component(root); ui._maybe_take_snapshot(); ui._rebuild_page()]])
			menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; box.add_child(menu)
		_build_root(root, box)

	if page == "crafting":
		var another = UIStyle.button("+ Add another recipe", "Another way to craft the same item", func():
			var comp = CustomComponent.new(); comp.component_name = "Fabricate"
			item.fabrication_components.append(comp); ui._maybe_take_snapshot(); ui._rebuild_page(), "AccentLink")
		another.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(another)

func _on_toggled(on: bool):
	var item: ItemData = ui.current_item
	item.set(section.flag, on)
	if on and item.get(section.array).is_empty():
		var comp = CustomComponent.new(); comp.component_name = section.root
		item.get(section.array).append(comp)
	ui._maybe_take_snapshot(); ui._rebuild_page(); ui.sidebar.refresh()

func _build_root(root: CustomComponent, box: Control):
	# Сначала схема и карточки (главное), потом остальные настройки; у магазина — сначала цена
	match root.component_name:
		"Fabricate":
			_add_strip(box, func(b): _recipe_strip(root, b))
			var cost = CraftCost.card(ui, ui.current_item)
			if cost:
				var cost_section = add_section("What it really costs", box)
				cost_section.add_child(cost)
			_ingredients(root, box); _skills(root, box); _fabricators(root, box)
		"Deconstruct": _add_strip(box, func(b): _deconstruct_strip(root, b)); _outputs(root, box)
		"Body":
			# Чем предмет сталкивается в мире — поверх его спрайта
			var shape = add_section("Collision shape", box)
			var preview = PanelContainer.new(); preview.theme_type_variation = "Card"; shape.add_child(preview)
			preview.add_child(BodyPreview.new(ui, ui.current_item, root))
	if root.component_name == "Price":
		var store = ItemShowcase.store_preview(ui, ui.current_item)
		if store:
			var in_store = add_section("In a store", box)
			in_store.add_child(store)
		var money = EconomyCheck.card(ui, ui.current_item)
		if money:
			var money_section = add_section("Stores and money", box)
			money_section.add_child(money)
	var settings = add_section("Settings", box)
	var form = ui._add_property_form(root, settings)
	_root_forms[root] = form
	form.property_changed.connect(func(_a): _refresh_all())
	if root.component_name == "Price": _stores(root, box)
	var others = root.subcomponents.filter(func(c): return c.component_name not in TABLE_PARTS.get(root.component_name, []))
	if root.component_name != "Body" or not others.is_empty():
		var parts = add_section("Other parts", box)
		_parts_rows(parts, root, TABLE_PARTS.get(root.component_name, []), true)
		if others.is_empty(): parts.add_child(UIStyle.muted("Nothing else. Rarely needed.", 12))
		parts.add_child(add_part_menu(root))

func _subs(root: CustomComponent, element: String) -> Array:
	return root.subcomponents.filter(func(c): return c.component_name == element)

static func _a(comp: CustomComponent, key: String, fallback := "") -> String:
	return ItemPreview._attr(comp, key, fallback)

static func _num(value: float) -> String:
	return XMLGenerator._format_number_for_export(snappedf(value, 0.01))

# ---------- картинки ----------

func _icon(path: String, rect: Rect2) -> Texture2D:
	return ItemIcons.region_texture(ui, path, rect)

func _item(identifier: String) -> ItemData:
	return ui.preview._find_item(identifier) if identifier != "" else null

# Предмет части (identifier, или tag — «любой с тегом»): значок, название, подсказка
func _item_info(sub: CustomComponent) -> Dictionary:
	var ids = Array(_a(sub, "identifier").split(",", false)).map(func(s): return s.strip_edges())
	var tag = _a(sub, "tag").strip_edges()
	if not ids.is_empty():
		var found = _item(ids[0])
		var name = ItemIcons.item_name(ui, found) if found else ids[0]
		if ids.size() > 1: name += " (or %d more)" % (ids.size() - 1)
		return {"icon": ItemIcons.item_icon(ui, found) if found else null, "name": name, "tip": ", ".join(ids), "group": false}
	if tag != "":
		var first = Pickers._first_with_tag(ui, tag.split(",")[0].strip_edges().to_lower())
		return {"icon": ItemIcons.item_icon(ui, first) if first else null, "name": "Any \"%s\"" % tag, "tip": "Any item with the tag \"%s\"" % tag, "group": true}
	return {"icon": null, "name": "No item chosen", "tip": "Click to choose the item", "group": false}

func _store_info(store_id: String) -> Dictionary:
	var info = STORES.get(store_id.to_lower())
	if info == null: return {"icon": null, "name": store_id.capitalize() if store_id != "" else "No store chosen", "tint": Color.WHITE}
	match info[1]:
		"map": return {"icon": _icon(MAP_ATLAS, info[2]), "name": info[0], "tint": MAP_COLOR}
		"job": return {"icon": _icon(ICONS_ATLAS, info[2]), "name": info[0], "tint": Color.WHITE}
	var found = _item(info[2])
	return {"icon": ItemIcons.item_icon(ui, found) if found else null, "name": info[0], "tint": Color.WHITE}

func _skill_info(skill_id: String) -> Dictionary:
	var info = SKILLS.get(skill_id.to_lower())
	if info == null: return {"icon": null, "name": skill_id.capitalize(), "tint": Color.WHITE}
	return {"icon": _icon(ICONS_ATLAS, info[1]), "name": info[0], "tint": info[2]}

# ---------- схемы: что нужно → что получится ----------

func _add_strip(box: Control, build: Callable) -> void:
	var card = UIStyle.panel("Card"); box.add_child(card)
	var flow = HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 6); flow.add_theme_constant_override("v_separation", 6)
	card.add_child(flow)
	_strips.append({"box": flow, "build": build})
	build.call(flow)

func _refresh_strips() -> void:
	for s in _strips:
		if not is_instance_valid(s.box): continue
		for child in s.box.get_children(): child.queue_free()
		s.build.call(s.box)

# Плитка схемы: картинка, «×n» в углу, подпись снизу; щелчок раскрывает карточку части
func _tile(icon: Texture2D, caption: String, count: String, tip: String, on_click := Callable(), tint := Color.WHITE) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = Vector2(84, 92); b.tooltip_text = tip
	if on_click.is_valid(): b.pressed.connect(on_click)
	else: b.mouse_default_cursor_shape = Control.CURSOR_ARROW
	var col = UIStyle.vbox(2); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); col.offset_left = 4; col.offset_right = -4; col.offset_top = 4; col.offset_bottom = -4
	b.add_child(col)
	var pic = TextureRect.new(); pic.texture = icon; pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.self_modulate = tint; pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(pic)
	if icon == null:
		var q = UIStyle.label("?", 26, UIStyle.MUTED); q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.size_flags_vertical = Control.SIZE_EXPAND_FILL; q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		q.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(q); pic.visible = false
	var label = UIStyle.label(caption, 11, UIStyle.TEXT_2); label.clip_text = true; label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(label)
	if count != "":
		var badge = UIStyle.label(count, 13, UIStyle.TEXT); badge.add_theme_font_override("font", UIStyle.bold_font())
		badge.add_theme_constant_override("outline_size", 5); badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE; badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -40; badge.offset_right = -6; badge.offset_top = 2; badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		b.add_child(badge)
	return b

func _glyph(text: String, color := UIStyle.MUTED) -> Label:
	var l = UIStyle.label(text, 22, color); l.custom_minimum_size = Vector2(22, 92)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _time_note(seconds: String) -> Control:
	var col = UIStyle.vbox(0); col.custom_minimum_size.y = 92; col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(UIStyle.label("%s s" % seconds, 16, UIStyle.TEXT))
	var note = UIStyle.muted("to make" if page == "crafting" else "to take apart", 11); note.autowrap_mode = TextServer.AUTOWRAP_OFF
	col.add_child(note)
	return col

func _this_item_tile(count: String) -> Button:
	var item: ItemData = ui.current_item
	return _tile(ItemIcons.item_icon(ui, item), ItemIcons.item_name(ui, item), count, "This item")

func _recipe_strip(root: CustomComponent, flow: Control) -> void:
	var items = _subs(root, "RequiredItem")
	for i in items.size():
		if i > 0: flow.add_child(_glyph("+"))
		var r: CustomComponent = items[i]
		var info = _item_info(r)
		flow.add_child(_tile(info.icon, info.name, "×%s" % _a(r, "amount", "1"), info.tip + "\nClick to edit", func(): _set_open(r, true)))
	if items.is_empty(): flow.add_child(_glyph("nothing", UIStyle.MUTED))
	flow.add_child(_glyph("→", UIStyle.ACCENT))
	flow.add_child(_this_item_tile("×%s" % _a(root, "amount", "1")))
	flow.add_child(_time_note(_a(root, "requiredtime", "1")))

func _deconstruct_strip(root: CustomComponent, flow: Control) -> void:
	flow.add_child(_this_item_tile(""))
	flow.add_child(_glyph("→", UIStyle.ACCENT))
	var outputs = _subs(root, "Item")
	for o in outputs:
		var info = _item_info(o)
		flow.add_child(_tile(info.icon, info.name, "×%s" % _a(o, "amount", "1"), info.tip + "\nClick to edit", func(): _set_open(o, true)))
	if outputs.is_empty(): flow.add_child(_glyph("nothing", UIStyle.MUTED))
	flow.add_child(_time_note(_a(root, "time", "1")))

# ---------- карточки частей ----------

# Карточка: картинка, название, краткое описание, быстрые поля справа, «×»; щелчок раскрывает все настройки части.
# describe(часть) → {icon, title, subtitle, tint}
func _card(parent: Control, root: CustomComponent, sub: CustomComponent, describe: Callable, quick: Array) -> void:
	var card = UIStyle.panel("Card"); parent.add_child(card)
	var col = UIStyle.vbox(8); card.add_child(col)
	var head = UIStyle.hbox(8); col.add_child(head)
	var opener = Button.new(); opener.theme_type_variation = "FlatButton"; opener.custom_minimum_size.y = 52
	opener.size_flags_horizontal = Control.SIZE_EXPAND_FILL; opener.tooltip_text = CARD_TIP
	head.add_child(opener)
	var row = UIStyle.hbox(10); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 6; row.offset_right = -6
	opener.add_child(row)
	var arrow = UIStyle.label("▸", 14, UIStyle.ACCENT); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; row.add_child(arrow)
	var pic = TextureRect.new(); pic.custom_minimum_size = Vector2(44, 44); pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(pic)
	var texts = UIStyle.vbox(0); texts.alignment = BoxContainer.ALIGNMENT_CENTER; texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
	var title = UIStyle.label(""); title.add_theme_font_override("font", UIStyle.bold_font()); title.clip_text = true
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE; texts.add_child(title)
	var subtitle = UIStyle.label("", 12, UIStyle.TEXT_2); subtitle.clip_text = true; subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(subtitle)
	for q in quick: head.add_child(q)
	head.add_child(remove_button(sub, ui._rebuild_page))
	var details = UIStyle.vbox(8); details.visible = false; col.add_child(details)
	_cards[sub] = {"card": card, "details": details, "arrow": arrow, "pic": pic, "title": title, "subtitle": subtitle,
		"describe": describe, "root": root, "built": false}
	_refresh_card(sub)
	opener.pressed.connect(func(): _set_open(sub, not details.visible))
	if _open.get(sub, false): _set_open(sub, true, false)

func _refresh_card(sub: CustomComponent) -> void:
	var c = _cards.get(sub)
	if c == null or not is_instance_valid(c.pic): return
	var d: Dictionary = c.describe.call(sub)
	c.pic.texture = d.get("icon"); c.pic.self_modulate = d.get("tint", Color.WHITE)
	c.title.text = d.get("title", ""); c.subtitle.text = d.get("subtitle", "")

func _refresh_all() -> void:
	for sub in _cards: _refresh_card(sub)
	_refresh_strips()

func _set_open(sub: CustomComponent, on: bool, scroll := true) -> void:
	var c = _cards.get(sub)
	if c == null: return
	_open[sub] = on
	if on and not c.built:
		c.built = true
		_build_details(sub, c.root, c.details)
	c.details.visible = on
	if on and scroll: UIStyle.fade_in(c.details, 0.0, 0.0)
	c.arrow.text = "▾" if on else "▸"
	if on and scroll: _scroll_into_view.call_deferred(c.card)

func _scroll_into_view(control: Control) -> void:
	if not is_instance_valid(control): return
	var node = control.get_parent()
	while node and not node is ScrollContainer: node = node.get_parent()
	if node: node.ensure_control_visible(control)

# Раскрытая карточка: выбрать другой предмет (у частей с предметом) и все настройки части
func _build_details(sub: CustomComponent, root: CustomComponent, details: Control) -> void:
	details.add_child(HSeparator.new())
	if sub.component_name in ["RequiredItem", "Item"]:
		var row = UIStyle.hbox(8); details.add_child(row)
		row.add_child(UIStyle.button("Change item…", "Choose another item%s" % (" or a group (tag)" if sub.component_name == "RequiredItem" else ""), func(): _change_item(sub)))
	var form = ui._add_property_form(sub, details, root.component_name)
	form.property_changed.connect(func(_a): _refresh_all())
	var link = UIStyle.button("Open on its own page ›", "Parts inside it, moving it up and down", func(): ui.open_page("component", sub), "AccentLink")
	link.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; details.add_child(link)

func _change_item(sub: CustomComponent) -> void:
	var on_value = func(value: String):
		_set_item(sub, value.strip_edges().to_lower())
		ui._maybe_take_snapshot(); ui._rebuild_page()
	Pickers.open_items(ui, _key_of(sub), true, on_value, sub.component_name == "Item")

# Числовое поле карточки: правит атрибут и сразу обновляет карточку и схему
func _quick_number(sub: CustomComponent, key: String, default: float, width: float, step: float, min_value: float, max_value: float, tip: String, prefix := "", suffix := "") -> SpinBox:
	var spin = number_cell(sub, key, default, width, step, min_value, max_value)
	spin.tooltip_text = tip; spin.prefix = prefix; spin.suffix = suffix
	spin.value_changed.connect(func(_v): _refresh_all())
	return spin

# ---------- предметы частей: identifier или tag ----------

func _key_of(sub: CustomComponent) -> String:
	var id = _a(sub, "identifier").strip_edges()
	return (id if id != "" else _a(sub, "tag").strip_edges()).to_lower()

func _identifiers() -> Dictionary:
	var out = {}
	for item in Pickers._sources(ui): out[item.identifier.to_lower()] = true
	return out

# Предмет из выбора: обычный — identifier, группа (тег) — tag
func _set_item(sub: CustomComponent, key: String, known := {}) -> void:
	if known.is_empty(): known = _identifiers()
	for k in sub.attributes.keys():
		if k.to_lower() in ["identifier", "tag"]: sub.attributes.erase(k)
	if key == "": sub.attributes["identifier"] = ""
	elif known.has(key) or sub.component_name == "Item": sub.attributes["identifier"] = key
	else: sub.attributes["tag"] = key

# Окно выбора с уже выбранными: включить — добавить часть, выключить — убрать (сразу)
func _choose_parts(root: CustomComponent, element: String, title_text: String, items_only: bool) -> void:
	var current = _subs(root, element).map(func(s): return _key_of(s)).filter(func(k): return k != "")
	Pickers.open_items(ui, ",".join(current), false, func(value: String): _apply_parts(root, element, value), items_only, title_text)

func _apply_parts(root: CustomComponent, element: String, value: String) -> void:
	var keys = Array(value.split(",", false)).map(func(s): return s.strip_edges().to_lower())
	var known = _identifiers()
	var have = []
	for s in _subs(root, element):
		var k = _key_of(s)
		if k != "" and k not in keys: ui.current_item.remove_component(s)
		else: have.append(k)
	for k in keys:
		if k in have: continue
		var part = CustomComponent.new(); part.component_name = element; part.attributes = {"amount": "1"} if element == "RequiredItem" else {}
		_set_item(part, k, known)
		root.add_subcomponent(part)
	ui._maybe_take_snapshot(); ui._rebuild_page()

# ---------- магазины ----------

func _stores(root: CustomComponent, box: Control):
	var list = add_section("Stores", box)
	list.add_child(UIStyle.muted("Each store can change the price and how many are in stock. Without any, the item costs the base price everywhere it's sold.", 12))
	for store in _subs(root, "Price"):
		var sold_default = str(_schema_default("price", "price", "sold", "true")).to_lower() == "true"
		var sold = CheckBox.new(); sold.text = "Sold"; sold.tooltip_text = "Sold in this store"
		sold.button_pressed = _a(store, "sold", "true" if sold_default else "false").to_lower() == "true"
		sold.toggled.connect(func(on): store.attributes["sold"] = "true" if on else "false"; ui._maybe_take_snapshot(); _refresh_all())
		_card(list, root, store, func(s): return _describe_store(root, s, sold_default),
			[_quick_number(store, "multiplier", 1.0, 96, 0.05, 0.0, 100.0, "Price in this store = base price × this", "×"), sold])
	var menu = MenuButton.new(); menu.text = "+ Add store"; menu.theme_type_variation = "FlatMenuButton"
	menu.add_theme_color_override("font_color", UIStyle.ACCENT); menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var popup = menu.get_popup()
	var present = _subs(root, "Price").map(func(s): return _a(s, "storeidentifier").to_lower())
	var ids = STORES.keys().filter(func(k): return k not in present)
	for i in ids.size():
		var info = _store_info(ids[i])
		popup.add_icon_item(info.icon, info.name, i)
		popup.set_item_icon_max_width(i, 24)
		popup.set_item_icon_modulate(i, info.tint)
	popup.id_pressed.connect(func(id):
		var part = ui.add_part(root, "Price", {"storeidentifier": ids[id], "multiplier": "1"})
		_open[part] = true
		ui._rebuild_page())
	list.add_child(menu)

func _describe_store(root: CustomComponent, store: CustomComponent, sold_default: bool) -> Dictionary:
	var info = _store_info(_a(store, "storeidentifier"))
	var price = _a(root, "baseprice", "0").to_float() * _a(store, "multiplier", "1").to_float()
	var sold = _a(store, "sold", "true" if sold_default else "false").to_lower() == "true"
	var parts = ["Sells for %s mk" % _num(price) if sold else "Not sold here (buys it for %s mk)" % _num(price)]
	var low = _a(store, "minavailable"); var high = _a(store, "maxavailable")
	if sold and (low != "" or high != ""): parts.append("%s–%s in stock" % [low if low != "" else "?", high if high != "" else "?"])
	return {"icon": info.icon, "tint": info.tint if sold else Color(info.tint, 0.4), "title": info.name, "subtitle": " · ".join(parts)}

func _schema_default(element: String, parent: String, attr: String, fallback):
	for prop in PropertySchema.for_element(element, parent).get("properties", []):
		if prop.name == attr and prop.has("default"): return prop.default
	return fallback

# ---------- крафт ----------

# Где делают: фабрикаторы игры значками; щелчок включает и выключает (suitablefabricators)
func _fabricators(root: CustomComponent, box: Control) -> void:
	var where = add_section("Made at", box)
	var flow = HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 6); where.add_child(flow)
	var current = Array(_a(root, "suitablefabricators").split(",", false)).map(func(s): return s.strip_edges().to_lower())
	var known = ["fabricator", "medicalfabricator"]
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog and catalog.is_loaded:
		for it in catalog.items:
			if it.has_meta("variant_of") or it.identifier.to_lower() in known or not it.custom_components.any(func(c): return c.component_name == "Fabricator"): continue
			# Торговый автомат — тоже <Fabricator> в игре, но это магазин за деньги, а не место крафта; старые (Legacy) — тоже нет
			if "vending" in " ".join(ItemPreview._item_names(it)) or "legacy" in it.category.to_lower(): continue
			known.append(it.identifier.to_lower())
	for id in current:
		if id not in known: known.append(id)
	for id in known:
		var found = _item(id)
		var b = _tile(ItemIcons.item_icon(ui, found) if found else null, ItemIcons.item_name(ui, found) if found else id, "", id)
		b.toggle_mode = true; b.button_pressed = id in current
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.toggled.connect(func(on):
			var now = Array(_a(root, "suitablefabricators").split(",", false)).map(func(s): return s.strip_edges().to_lower())
			if on and id not in now: now.append(id)
			elif not on: now.erase(id)
			var key = "suitablefabricators"
			for k in root.attributes.keys():
				if k.to_lower() == key: key = k
			root.attributes[key] = ",".join(now)
			ui._maybe_take_snapshot()
			if _root_forms.has(root): _root_forms[root].refresh(key))
		flow.add_child(b)
	where.add_child(UIStyle.muted("Click to turn a fabricator on or off.", 12))

func _ingredients(root: CustomComponent, box: Control):
	var list = add_section("Ingredients", box)
	var items = _subs(root, "RequiredItem")
	if items.is_empty(): list.add_child(UIStyle.muted("No ingredients: the item can be made from nothing.", 12))
	for required in items:
		_card(list, root, required, _describe_ingredient, [_quick_number(required, "amount", 1, 96, 1, 1, 1000, "How many are needed", "×")])
	list.add_child(_add_link("+ Add ingredient", "Choose items or groups with pictures — or drag one from the sandbox's Items menu (I)", func(): _choose_parts(root, "RequiredItem", "Choose ingredients", false)))
	accept_item_drops(list, func(id): _dropped(root, "RequiredItem", id))
	var decon = ui.current_item.deconstruction_components
	if not decon.is_empty() and not _subs(decon[0], "Item").is_empty():
		list.add_child(_add_link("Use what it breaks down into", "Ingredients = the items it gives when deconstructed, same amounts", func():
			var n = mirror_parts(decon[0], root, "Item", "RequiredItem")
			ui._maybe_take_snapshot(); ui._rebuild_page(); ui.toast("Recipe: %d ingredient%s from the deconstruction." % [n, "" if n == 1 else "s"])))

func _describe_ingredient(r: CustomComponent) -> Dictionary:
	var info = _item_info(r)
	var parts = [("group: " if info.group else "") + info.tip if info.tip != "Click to choose the item" else "Click to choose the item"]
	var low = _a(r, "mincondition"); var high = _a(r, "maxcondition")
	if low != "" or high != "": parts.append("condition %s–%s%%" % [_percent(low, "0"), _percent(high, "1")])
	if _a(r, "usecondition").to_lower() == "true": parts.append("uses up its condition")
	return {"icon": info.icon, "title": info.name, "subtitle": " · ".join(parts)}

static func _percent(value: String, fallback: String) -> String:
	return _num((value if value != "" else fallback).to_float() * 100.0)

func _skills(root: CustomComponent, box: Control):
	var list = add_section("Skills needed", box)
	var skills = _subs(root, "RequiredSkill")
	if skills.is_empty(): list.add_child(UIStyle.muted("Anyone can make it.", 12))
	for skill in skills:
		_card(list, root, skill, _describe_skill, [_quick_number(skill, "level", 0, 96, 1, 0, 100, "Skill level needed", "lv ")])
	var menu = MenuButton.new(); menu.text = "+ Add skill"; menu.theme_type_variation = "FlatMenuButton"
	menu.add_theme_color_override("font_color", UIStyle.ACCENT); menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var popup = menu.get_popup()
	var present = skills.map(func(s): return _a(s, "identifier").to_lower())
	var ids = SKILLS.keys().filter(func(k): return k not in present)
	for i in ids.size():
		var info = _skill_info(ids[i])
		popup.add_icon_item(info.icon, info.name, i)
		popup.set_item_icon_max_width(i, 24); popup.set_item_icon_modulate(i, info.tint)
	popup.id_pressed.connect(func(id):
		var part = ui.add_part(root, "RequiredSkill", {"identifier": ids[id], "level": "20"})
		_open[part] = true
		ui._rebuild_page())
	list.add_child(menu)

func _describe_skill(s: CustomComponent) -> Dictionary:
	var info = _skill_info(_a(s, "identifier"))
	return {"icon": info.icon, "tint": info.tint, "title": info.name, "subtitle": "Level %s of 100 — with less, crafting is slower" % _a(s, "level", "0")}

# ---------- разборка ----------

func _outputs(root: CustomComponent, box: Control):
	var list = add_section("Breaks down into", box)
	var outputs = _subs(root, "Item")
	if outputs.is_empty(): list.add_child(UIStyle.muted("Nothing yet.", 12))
	for output in outputs:
		_card(list, root, output, _describe_output, [_quick_number(output, "amount", 1, 96, 1, 1, 1000, "How many come out", "×")])
	list.add_child(_add_link("+ Add item", "Choose items with pictures — or drag one from the sandbox's Items menu (I)", func(): _choose_parts(root, "Item", "What it breaks down into", true)))
	accept_item_drops(list, func(id): _dropped(root, "Item", id))
	var fab = ui.current_item.fabrication_components
	if not fab.is_empty() and not _subs(fab[0], "RequiredItem").is_empty():
		list.add_child(_add_link("Use the recipe's ingredients", "Breaks down into what it's made of, same amounts (groups are skipped)", func():
			var n = mirror_parts(fab[0], root, "RequiredItem", "Item")
			ui._maybe_take_snapshot(); ui._rebuild_page(); ui.toast("Deconstruction: %d item%s from the recipe." % [n, "" if n == 1 else "s"])))

# Предмет, брошенный из меню предметов песочницы: новая строка, а если такой уже есть — на один больше
func _dropped(root: CustomComponent, element: String, id: String) -> void:
	for sub in _subs(root, element):
		if _a(sub, "identifier").to_lower() == id.to_lower():
			sub.attributes["amount"] = str(maxi(_a(sub, "amount", "1").to_int(), 1) + 1)
			ui._maybe_take_snapshot(); ui._rebuild_page(); return
	ui.add_part(root, element, {"identifier": id})
	ui._rebuild_page()
	ui.toast("Added %s." % ItemIcons.item_name(ui, ui.preview._find_item(id)) if ui.preview._find_item(id) else id)

# Список принимает предметы, перетащенные из меню предметов (и всё внутри него, кроме полей ввода)
static func accept_item_drops(node: Control, on_drop: Callable) -> void:
	var can = func(_at, data): return data is Dictionary and data.has("game_item")
	var drop = func(_at, data): on_drop.call(data.game_item)
	var stack: Array = [node]
	while not stack.is_empty():
		var c = stack.pop_back()
		if c is LineEdit or c is SpinBox or c is TextEdit: continue
		if c is Control: c.set_drag_forwarding(Callable(), can, drop)
		stack += c.get_children()

# Рецепт ⇄ разборка: части from_el из source становятся частями to_el в target (те же предметы и количества;
# прежние части to_el заменяются). Группы (tag) в разборку не переносятся — игра выдаёт только конкретный предмет
static func mirror_parts(source: CustomComponent, target: CustomComponent, from_el: String, to_el: String) -> int:
	for old in target.subcomponents.filter(func(c): return c.component_name == to_el): target.remove_subcomponent(old)
	var n = 0
	for part in source.subcomponents:
		if part.component_name != from_el: continue
		var id = _a(part, "identifier")
		var tag = _a(part, "tag")
		if id == "" and (to_el == "Item" or tag == ""): continue
		var made = CustomComponent.new(); made.component_name = to_el
		made.attributes = {"identifier": id} if id != "" else {"tag": tag}
		var amount = _a(part, "amount", "1")
		if amount != "1": made.attributes["amount"] = amount
		target.add_subcomponent(made); n += 1
	return n

func _describe_output(o: CustomComponent) -> Dictionary:
	var info = _item_info(o)
	var parts = [info.tip]
	var low = _a(o, "outconditionmin"); var high = _a(o, "outconditionmax")
	if low != "" or high != "": parts.append("comes out at %s–%s%% condition" % [_percent(low, "1"), _percent(high, "1")])
	if _a(o, "copycondition").to_lower() == "true": parts.append("keeps this item's condition")
	var need = _a(o, "mincondition")
	if need != "": parts.append("only if the item is at %s%%+" % _percent(need, "0"))
	return {"icon": info.icon, "title": info.name, "subtitle": " · ".join(parts)}

func _add_link(text: String, tooltip: String, on_pressed: Callable) -> Button:
	var b = UIStyle.button(text, tooltip, on_pressed, "AccentLink"); b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return b
