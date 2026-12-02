# ItemShelf.gd
# Полка предметов проекта под песочницей, как инвентарь в игре: по слоту на предмет (значок, в подсказке — название,
# ID и что не готово). Щелчок открывает предмет, правая кнопка — дублировать, где используется, удалить.
# Слева поиск, справа «New item» и кнопка Library (выдвигает библиотеку над полкой)
class_name ItemShelf
extends PanelContainer

const SLOT = 56.0

var ui
var search: LineEdit
var library_button: Button
var _row: HBoxContainer
var _menu: PopupMenu
var _menu_index := -1

func _init(p_ui):
	ui = p_ui; name = "ItemShelf"
	theme_type_variation = "ToolbarBottom"
	var m = UIStyle.margin(10, 8, 10, 8); add_child(m)
	var line = UIStyle.hbox(8); m.add_child(line)
	search = UIStyle.line_edit("", "Find item", func(_t): refresh())
	search.custom_minimum_size = Vector2(130, 0); search.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	search.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	line.add_child(search)
	var scroll = ScrollContainer.new(); scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.custom_minimum_size.y = SLOT + 6
	line.add_child(scroll)
	_row = UIStyle.hbox(6); _row.name = "Slots"; scroll.add_child(_row)
	var add = MenuButton.new(); add.text = "New item"; add.name = "NewItem"; add.flat = false; add.tooltip_text = "Add an item to the project"
	add.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var popup = add.get_popup()
	popup.add_item("Empty item", 0); popup.add_item("Copy an item from the game…", 1)
	popup.add_item("Import from an XML file…", 2); popup.add_item("From a template…", 3); popup.add_item("Step-by-step wizard…", 4)
	popup.id_pressed.connect(_on_new_item)
	line.add_child(add)
	library_button = UIStyle.button("Library", "The game's items and your textures and sounds — drag them into the sandbox, recipes and fields (Ctrl+L)",
		func(): ui.toggle_library())
	library_button.name = "LibraryToggle"; library_button.toggle_mode = true; library_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(library_button)
	_menu = PopupMenu.new(); add_child(_menu)
	_menu.add_item("Duplicate", 0); _menu.add_item("Find usages", 2); _menu.add_separator(); _menu.add_item("Delete", 1)
	_menu.id_pressed.connect(_on_menu)

func _on_new_item(id: int) -> void:
	match id:
		0: ui._on_add_item()
		1: ui.show_vanilla_browser()
		2: ui._on_import_xml()
		3: ui.show_templates()
		4: ui.show_item_wizard()

func _on_menu(id: int) -> void:
	if _menu_index != ui.current_project.active_item_index: ui._on_item_selected(_menu_index)
	match id:
		0: ui._on_duplicate_item()
		2: ui.find_usages(ui.current_item.identifier)
		1: ui._on_remove_item()

func refresh() -> void:
	for c in _row.get_children(): _row.remove_child(c); c.queue_free()
	if library_button and ui._library: library_button.set_pressed_no_signal(ui._library.visible)
	if ui.current_project == null: return
	var query = search.text.strip_edges().to_lower()
	var items = ui.current_project.items
	for i in items.size():
		var item: ItemData = items[i]
		var active = i == ui.current_project.active_item_index
		if query != "" and not active and query not in item.identifier.to_lower() and query not in ui.item_display_name(item).to_lower(): continue
		_row.add_child(_slot(item, i, active))

func _slot(item: ItemData, index: int, active: bool) -> Button:
	var b = ItemTipButton.new(ui, item); b.custom_minimum_size = Vector2(SLOT, SLOT); b.focus_mode = Control.FOCUS_NONE
	b.name = "Slot_%d" % index; b.set_meta("item_index", index)
	var health = ItemHealth.evaluate(ui, item)
	b.tooltip_text = "%s\n%s\n%s" % [ui.item_display_name(item), item.identifier, ItemHealth.tooltip(health)]
	var normal = UIStyle.box(UIStyle.SELECTED if active else UIStyle.CARD, UIStyle.ACCENT if active else UIStyle.CARD_LINE, 4, 2, 2, 2 if active else 1)
	var hover = UIStyle.box(UIStyle.HOVER, UIStyle.ACCENT if active else UIStyle.INPUT_LINE, 4, 2, 2, 2 if active else 1)
	for state in ["normal", "focus"]: b.add_theme_stylebox_override(state, normal)
	for state in ["hover", "pressed", "hover_pressed"]: b.add_theme_stylebox_override(state, hover)
	b.pressed.connect(func(): if not active: ui._on_item_selected(index))
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT:
			_menu_index = index
			_menu.popup(Rect2i(Vector2i(b.get_screen_position() + b.get_local_mouse_position()), Vector2i.ZERO)))
	var pic = TextureRect.new(); pic.texture = ui.item_thumbnail(item); pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); pic.offset_left = 6; pic.offset_top = 6; pic.offset_right = -6; pic.offset_bottom = -6
	b.add_child(pic)
	if pic.texture == null:
		var letters = UIStyle.label(ui.item_display_name(item).left(2), 14, UIStyle.TEXT_2); letters.mouse_filter = Control.MOUSE_FILTER_IGNORE
		letters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		letters.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; letters.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		b.add_child(letters)
	# Не готов к игре — маленькая оранжевая метка в углу
	if not health.missing.is_empty():
		var dot = ColorRect.new(); dot.color = UIStyle.WARN; dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = Vector2(6, 6); dot.position = Vector2(SLOT - 10, 4); b.add_child(dot)
	return b
