# OverviewPage.gd
# Обзор предмета: название, ID, категория, теги, описание, список «готов ли к игре» и остальные настройки <Item>
class_name OverviewPage
extends EditorPage

const SHOWN_ABOVE = ["tags", "description"]   # эти настройки <Item> редактируются вверху страницы

var _tags_box: HFlowContainer

func _init(p_ui):
	super(p_ui)
	var item: ItemData = ui.current_item
	var general = item.get_general_component()

	# Миниатюра, название, ID и категория
	var head = UIStyle.hbox(18); add_child(head)
	var thumb_card = UIStyle.panel("Card"); thumb_card.custom_minimum_size = Vector2(96, 96); head.add_child(thumb_card)
	thumb_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var thumb = TextureRect.new(); thumb.texture = ui.item_thumbnail(item); thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb_card.add_child(thumb)
	if thumb.texture == null:
		var none = UIStyle.label("No icon", 12, UIStyle.MUTED); none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; thumb_card.add_child(none)

	var identity = UIStyle.vbox(8); identity.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(identity)
	var name_edit = UIStyle.line_edit(item.item_name, "Item name", func(t): item.item_name = t; ui.on_identity_changed())
	name_edit.theme_type_variation = "TitleEdit"; name_edit.tooltip_text = "The name players see"
	identity.add_child(name_edit)
	var ids = UIStyle.hbox(8); identity.add_child(ids)
	ids.add_child(UIStyle.label("ID", 13, UIStyle.MUTED))
	var id_edit = UIStyle.line_edit(item.identifier, "my_item", func(t): item.identifier = t; ui.on_identity_changed())
	id_edit.add_theme_font_override("font", UIStyle.mono_font()); id_edit.custom_minimum_size.x = 160
	id_edit.tooltip_text = "Unique ID the game and other XML files use to refer to this item"
	ui._setup_autocomplete(id_edit); ids.add_child(id_edit)
	var usages = UIStyle.button("Where used?", "Every recipe, slot, store and effect that mentions this item, in all open projects", func(): ui.find_usages(item.identifier), "AccentLink")
	usages.add_theme_font_size_override("font_size", 12); usages.name = "FindUsages"; usages.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	identity.add_child(usages)
	ids.add_child(UIStyle.label("Category", 13, UIStyle.MUTED))
	thumb_card.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.CARD, GameIcons.category_color(item.category), 10, 6, 6, 2))
	var category = text_menu_edit(item.category, "Misc", ui.AUTOCOMPLETE_WORDS.categories, func(t): item.category = t; ui.on_identity_changed())
	category.custom_minimum_size.x = 140; ids.add_child(category)

	# Предмет простыми словами
	add_child(ItemSummary.card(ui, item))

	# Почему не заработает в игре — сразу под шапкой, с кнопками-починками
	var doctor = ItemDoctor.card(ui, item)
	if doctor: add_child(doctor)

	# Насколько готов к игре
	var health = ItemHealth.evaluate(ui, item)
	var ring = ItemHealth.Ring.new(health.score, true); ring.tooltip_text = ItemHealth.tooltip(health); ring.name = "HealthRing"
	head.add_child(ring)

	# Теги
	var tags_section = add_section("Tags")
	_tags_box = HFlowContainer.new(); _tags_box.add_theme_constant_override("h_separation", 6)
	_tags_box.add_theme_constant_override("v_separation", 6); tags_section.add_child(_tags_box)
	_build_tags()

	# Описание
	var desc_section = add_section("Description")
	var desc = TextEdit.new(); desc.custom_minimum_size.y = 64; desc.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	desc.placeholder_text = "What players read when they hover over the item"
	desc.text = str(general.attributes.get("description", ""))
	desc.text_changed.connect(func():
		if desc.text.is_empty(): general.attributes.erase("description")
		else: general.attributes["description"] = desc.text
		ui._maybe_take_snapshot())
	desc_section.add_child(desc)

	# Как им пользуются — по шагам
	var flow = ItemShowcase.use_flow(ui, item)
	if flow:
		var flow_section = add_section("How it's used")
		flow_section.add_child(flow)
	# Цифры оружия и сравнение с оружием игры
	var stats = WeaponStats.card(ui, item)
	if stats:
		var stats_section = add_section("Weapon stats")
		stats_section.add_child(stats)

	# Готов ли предмет к игре
	var ready_section = add_section("Ready for the game?")
	var card = UIStyle.panel("Card"); ready_section.add_child(card)
	var rows = UIStyle.vbox(0); card.add_child(rows)
	for check in _checklist():
		if rows.get_child_count() > 0: rows.add_child(HSeparator.new())
		rows.add_child(_check_row(check))

	# Остальные настройки <Item>
	var settings = add_section("Item settings")
	ui._add_property_form(general, settings, "", Callable(), ItemData.IDENTITY_KEYS + SHOWN_ABOVE)

# Поле ввода с меню частых значений «▾»
func text_menu_edit(text: String, placeholder: String, suggestions: Array, on_changed: Callable) -> Control:
	var row = UIStyle.hbox(2)
	var line = UIStyle.line_edit(text, placeholder, on_changed); ui._setup_autocomplete(line); row.add_child(line)
	var menu = MenuButton.new(); menu.text = "▾"; menu.theme_type_variation = "FlatMenuButton"; menu.tooltip_text = "Common values"
	for s in suggestions: menu.get_popup().add_item(s)
	menu.get_popup().index_pressed.connect(func(i): line.text = menu.get_popup().get_item_text(i); line.text_changed.emit(line.text))
	row.add_child(menu)
	return row

# ---------- теги ----------

func _tags() -> Array:
	var text = str(ui.current_item.get_general_component().attributes.get("tags", ""))
	return Array(text.split(",", false)).map(func(t): return t.strip_edges()).filter(func(t): return t != "")

func _set_tags(tags: Array):
	var general = ui.current_item.get_general_component()
	if tags.is_empty(): general.attributes.erase("tags")
	else: general.attributes["tags"] = ",".join(tags)
	ui._maybe_take_snapshot(); ui._refresh_attribute_views(general, "tags")
	_build_tags()

func _build_tags():
	for child in _tags_box.get_children(): child.queue_free()
	var tags = _tags()
	for tag in tags:
		_tags_box.add_child(UIStyle.chip(tag, func(): _set_tags(_tags().filter(func(t): return t != tag))))
	var add = UIStyle.line_edit("", "Add a tag"); add.custom_minimum_size.x = 130; add.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	add.tooltip_text = "Type a tag and press Enter. Tags let other items find this one (ammo types, storage rules)."
	ui._setup_autocomplete(add)
	add.text_submitted.connect(func(t):
		var tag = t.strip_edges()
		if tag != "" and tag not in _tags(): _set_tags(_tags() + [tag]))
	_tags_box.add_child(add)
	var menu = MenuButton.new(); menu.text = "Common tags ▾"; menu.theme_type_variation = "FlatMenuButton"
	var suggestions = []
	for prop in PropertySchema.for_element("general").get("properties", []):
		if prop.name == "tags": suggestions = prop.get("suggestions", [])
	for s in suggestions.slice(0, 30):
		if s not in tags: menu.get_popup().add_item(s)
	menu.get_popup().index_pressed.connect(func(i): _set_tags(_tags() + [menu.get_popup().get_item_text(i)]))
	_tags_box.add_child(menu)

# ---------- список «готов ли к игре» ----------

# [{state: ok|warn|off, title, detail, action, go}]
func _checklist() -> Array:
	var item: ItemData = ui.current_item
	var problems: Array = ui.item_problems()
	var checks = []

	for p in problems.filter(func(p): return p.page == "overview"):
		checks.append({"state": "warn", "title": "ID", "detail": p.text, "action": "", "go": Callable()})

	var looks_problems = problems.filter(func(p): return p.page == "looks")
	if item.visual_components.is_empty():
		checks.append({"state": "warn", "title": "Looks", "detail": "No sprite yet, so the item is invisible", "action": "Add", "go": func(): ui.open_page("looks")})
	elif not looks_problems.is_empty():
		checks.append({"state": "warn", "title": "Looks", "detail": looks_problems[0].text, "action": "Fix", "go": func(): ui._open_first_problem()})
	else:
		var names = item.visual_components.map(func(c): return FriendlyNames.sprite_name(c.component_name).to_lower())
		checks.append({"state": "ok", "title": "Looks", "detail": "Set up: " + ", ".join(names), "action": "Open", "go": func(): ui.open_page("looks")})

	var price = item.price_components[0] if not item.price_components.is_empty() else null
	if item.enable_price and price:
		var stores = price.subcomponents.filter(func(c): return c.component_name == "Price").size()
		var base = str(price.attributes.get("baseprice", "?"))
		checks.append({"state": "ok", "title": "Shop", "detail": "Base price %s mk · %s" % [base, "%d store prices" % stores if stores != 1 else "1 store price"], "action": "Open", "go": func(): ui.open_page("shop")})
	else:
		checks.append({"state": "off", "title": "Shop", "detail": "No price, so stores don't sell it", "action": "Set up", "go": func(): ui.open_page("shop")})

	var recipe = item.fabrication_components[0] if not item.fabrication_components.is_empty() else null
	if item.enable_fabrication and recipe:
		var ingredients = recipe.subcomponents.filter(func(c): return c.component_name == "RequiredItem").size()
		var where = str(recipe.attributes.get("suitablefabricators", "fabricator")).replace(",", ", ")
		var time = str(recipe.attributes.get("requiredtime", "?"))
		checks.append({"state": "ok", "title": "Crafting", "detail": "%s · %s s · %d ingredients" % [where, time, ingredients], "action": "Open", "go": func(): ui.open_page("crafting")})
	else:
		checks.append({"state": "off", "title": "Crafting", "detail": "Can't be crafted", "action": "Set up", "go": func(): ui.open_page("crafting")})

	var decon = item.deconstruction_components[0] if not item.deconstruction_components.is_empty() else null
	if item.enable_deconstruction and decon:
		var outputs = decon.subcomponents.filter(func(c): return c.component_name == "Item").size()
		checks.append({"state": "ok", "title": "Deconstruction", "detail": "Gives %d item%s back" % [outputs, "" if outputs == 1 else "s"], "action": "Open", "go": func(): ui.open_page("deconstruction")})
	else:
		checks.append({"state": "off", "title": "Deconstruction", "detail": "Gives nothing back at a deconstructor", "action": "Set up", "go": func(): ui.open_page("deconstruction")})

	if item.custom_components.is_empty():
		checks.append({"state": "off", "title": "What it does", "detail": "No behaviors yet: it can't be held, used or worn", "action": "Add", "go": func(): ui.show_add_behavior()})
	else:
		var names = item.custom_components.map(func(c): return FriendlyNames.behavior_name(c.component_name))
		checks.append({"state": "ok", "title": "What it does", "detail": ", ".join(names), "action": "", "go": Callable()})
	return checks

func _check_row(check: Dictionary) -> Control:
	var row = UIStyle.hbox(12)
	var m = UIStyle.margin(0, 8, 0, 8); m.add_child(row)
	match check.state:
		"ok":   row.add_child(UIStyle.status_dot("✓", UIStyle.ACCENT, Color("#0F4A33")))
		"warn": row.add_child(UIStyle.status_dot("!", UIStyle.WARN, Color("#4A3510")))
		_:      row.add_child(UIStyle.status_dot("–", UIStyle.MUTED, Color("#14261E")))
	var texts = UIStyle.vbox(0); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
	texts.add_child(UIStyle.label(check.title))
	var detail = UIStyle.label(check.detail, 12, UIStyle.WARN if check.state == "warn" else UIStyle.TEXT_2)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(detail)
	if check.action != "" and check.go.is_valid():
		var b = UIStyle.button(check.action, "", check.go); b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	return m
