# VanillaBrowser.gd
# «Добавить предмет из игры»: список всех предметов игры с поиском и категориями, картинка и состав выбранного,
# одна кнопка — и копия предмета в проекте (со своим ID, чтобы не спорить с предметом игры)
class_name VanillaBrowser
extends PickerWindow

var ui
var catalog: VanillaCatalog
var _search: LineEdit
var _category: OptionButton
var _list: ItemList
var _shown: Array = []          # предметы в списке (в том же порядке)
var _thumb: TextureRect
var _title: Label
var _details: Label
var _add: Button
var _status: Label
var _images := {}

func _init(p_ui, p_catalog: VanillaCatalog):
	ui = p_ui; catalog = p_catalog
	_init_window("Add an Item from the Game", Vector2i(920, 600))

	var row = UIStyle.hbox(14); set_content(row)
	var left = UIStyle.vbox(8); left.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(left)
	var filters = UIStyle.hbox(6); left.add_child(filters)
	_search = UIStyle.line_edit("", "Search by name or ID", func(_t): _fill()); filters.add_child(_search)
	_category = OptionButton.new(); _category.custom_minimum_size.x = 170; filters.add_child(_category)
	_category.item_selected.connect(func(_i): _fill())
	_status = UIStyle.muted("Reading the game's items…", 12); left.add_child(_status)
	_list = ItemList.new(); _list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.item_selected.connect(_show_item)
	_list.item_activated.connect(func(i): _show_item(i); _add_selected())
	left.add_child(_list)

	var right = UIStyle.vbox(10); right.custom_minimum_size.x = 300; row.add_child(right)
	var thumb_card = UIStyle.panel("Card"); thumb_card.custom_minimum_size = Vector2(300, 190); right.add_child(thumb_card)
	_thumb = TextureRect.new(); _thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; thumb_card.add_child(_thumb)
	_title = UIStyle.title("", 18); _title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; right.add_child(_title)
	_details = UIStyle.muted("Pick an item on the left.", 12); right.add_child(_details)
	right.add_child(UIStyle.spacer())
	_add = UIStyle.button("Add a copy to the project", "The copy gets its own ID, so it doesn't clash with the game's item", _add_selected, "PrimaryButton")
	_add.disabled = true; right.add_child(_add)
	right.add_child(UIStyle.muted("Textures and sounds keep pointing at the game's files, so the copy looks and sounds the same.", 11))

	if catalog.is_loaded: _on_loaded()
	else: catalog.loaded.connect(_on_loaded)

func _ready():
	_search.grab_focus.call_deferred()

func _on_loaded() -> void:
	var categories = {}
	for item in catalog.items:
		for c in item.category.split(",", false): categories[c.strip_edges()] = true
	_category.clear(); _category.add_item("All categories")
	var names = categories.keys(); names.sort()
	for c in names: _category.add_item(c)
	_fill()

func _fill() -> void:
	if not catalog.is_loaded: return
	_list.clear(); _shown.clear()
	var query = _search.text.strip_edges().to_lower()
	var category = _category.get_item_text(_category.selected) if _category.selected > 0 else ""
	var sorted = catalog.items.duplicate()
	sorted.sort_custom(func(a, b): return catalog.display_name(a).naturalnocasecmp_to(catalog.display_name(b)) < 0)
	for item in sorted:
		var name = catalog.display_name(item)
		if query != "" and query not in name.to_lower() and query not in item.identifier.to_lower(): continue
		if category != "" and category not in Array(item.category.split(",")).map(func(c): return c.strip_edges()): continue
		var index = _list.add_item("%s   ·   %s" % [name, item.identifier])
		_list.set_item_tooltip(index, "%s\n%s" % [item.identifier, item.category])
		_shown.append(item)
	_status.text = "%d items" % _shown.size() if not _shown.is_empty() else "Nothing found."

func _show_item(index: int) -> void:
	var item: ItemData = _shown[index]
	_title.text = catalog.display_name(item)
	var parts = []
	for c in item.custom_components:
		var name = FriendlyNames.behavior_name(c.component_name)
		if name not in parts: parts.append(name)
	var tags = str(item.get_general_component().attributes.get("tags", ""))
	_details.text = "ID: %s\nCategory: %s\nTags: %s\nDoes: %s\nFile: %s" % [item.identifier, item.category, tags.replace(",", ", "),
		", ".join(parts) if not parts.is_empty() else "nothing special", str(item.get_meta("vanilla_file", "")).trim_prefix(catalog.game_folder + "/")]
	_thumb.texture = _thumbnail(item)
	_add.disabled = false

func _thumbnail(item: ItemData) -> Texture2D:
	for type in ["InventoryIcon", "Sprite"]:
		var comp = item.get_visual_component_by_name(type)
		if comp == null: continue
		var path = catalog.game_folder.path_join(str(comp.attributes.get("texture", "")))
		if not _images.has(path): _images[path] = Image.load_from_file(path) if FileAccess.file_exists(path) else null
		var image: Image = _images[path]
		if image == null: continue
		var parts = str(comp.attributes.get("sourcerect", "")).split(",")
		var rect = Rect2(parts[0].to_float(), parts[1].to_float(), parts[2].to_float(), parts[3].to_float()) if parts.size() >= 4 else Rect2()
		rect = rect.intersection(Rect2(Vector2.ZERO, image.get_size()))
		if not rect.has_area(): rect = Rect2(Vector2.ZERO, image.get_size())
		return ImageTexture.create_from_image(image.get_region(Rect2i(rect)))
	return null

func _add_selected() -> void:
	var selected = _list.get_selected_items()
	if selected.is_empty(): return
	var item: ItemData = _shown[selected[0]]
	var copy = item.deep_copy()
	copy.identifier = ui._make_unique_identifier(item.identifier, catalog.identifiers())
	copy.item_name = catalog.display_name(item)
	ui.add_project_item(copy)
	_status.text = "Added \"%s\" as %s" % [copy.item_name, copy.identifier]
