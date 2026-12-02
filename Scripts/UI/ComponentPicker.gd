# ComponentPicker.gd
# Выбор типа компонента: поиск по названию и описанию, группы, сколько ванильных предметов его используют.
# Для частей (parent_name задан) первой идёт группа «Suggested» — то, что игра чаще кладёт в такой элемент
class_name ComponentPicker
extends PickerWindow

var ui
var parent_name: String
var on_chosen: Callable
var _search: LineEdit
var _grid: GridContainer
var _group := "All"
var _group_buttons := {}

func _init(p_ui, p_parent_name: String, p_on_chosen: Callable):
	ui = p_ui; parent_name = p_parent_name; on_chosen = p_on_chosen
	_init_window("Add a part", Vector2i(780, 580))

	var col = UIStyle.vbox(10); set_content(col)
	_search = UIStyle.line_edit("", "What should it do? Try: shoot, light, battery, sound", func(_t): _fill())
	col.add_child(_search)

	var groups = HFlowContainer.new(); groups.add_theme_constant_override("h_separation", 6); col.add_child(groups)
	var group_names = ["All"] + FriendlyNames.BEHAVIOR_GROUPS.keys()
	if parent_name != "" and not PropertySchema.children_of(parent_name).is_empty():
		group_names.insert(0, "Suggested"); _group = "Suggested"
	for group in group_names:
		var b = UIStyle.button(group, "", func(): _group = group; _fill())
		_group_buttons[group] = b; groups.add_child(b)

	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	_grid = GridContainer.new(); _grid.columns = 2; _grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 8); _grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(_grid)

	var custom = UIStyle.hbox(8); col.add_child(custom)
	custom.add_child(UIStyle.label("Not listed?", 13, UIStyle.TEXT_2))
	var custom_name = UIStyle.line_edit("", "XML element name, e.g. MyModComponent"); custom.add_child(custom_name)
	custom.add_child(UIStyle.button("Use this name", "", func():
		if custom_name.text.strip_edges() != "": _choose(custom_name.text.strip_edges())))
	_fill()

func _ready():
	_search.grab_focus.call_deferred()

func _entries() -> Array:
	var names = []
	var suggested = PropertySchema.children_of(parent_name).map(func(c): return FriendlyNames.canonical(c.name)) if parent_name != "" else []
	var query = _search.text.strip_edges().to_lower()
	if _group == "Suggested": names = suggested
	elif _group == "All":
		names = suggested.duplicate()
		for group in FriendlyNames.BEHAVIOR_GROUPS.values(): names += group
		if query != "": names += PropertySchema.element_names().map(func(n): return FriendlyNames.canonical(n))
	else: names = FriendlyNames.BEHAVIOR_GROUPS[_group].duplicate()
	var unique = []
	for n in names:
		if n in unique: continue
		if query != "":
			var haystack = (n + " " + FriendlyNames.behavior_name(n) + " " + FriendlyNames.description(n)).to_lower()
			if query not in haystack: continue
		unique.append(n)
	return unique

func _fill():
	for group in _group_buttons:
		_group_buttons[group].theme_type_variation = "PrimaryButton" if group == _group else ""
	for child in _grid.get_children(): child.queue_free()
	var entries = _entries()
	if entries.is_empty(): _grid.add_child(UIStyle.muted("Nothing found. Type the XML name below if you know it.", 13))
	for n in entries: _grid.add_child(_card(n))

func _card(component_name: String) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = Vector2(360, 74)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(func(): _choose(component_name))
	var col = UIStyle.vbox(1); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 12; col.offset_right = -12; col.offset_top = 8; col.offset_bottom = -8
	b.add_child(col)
	var title = UIStyle.label(FriendlyNames.behavior_name(component_name)); title.add_theme_font_override("font", UIStyle.bold_font())
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(title)
	var description = FriendlyNames.description(component_name)
	if description == "": description = ui.COMPONENT_DESCRIPTIONS.get(component_name, "")
	var desc = UIStyle.label(description, 12, UIStyle.TEXT_2); desc.clip_text = true; desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(desc)
	var uses = PropertySchema.vanilla_uses(component_name)
	var meta = UIStyle.mono("<%s>%s" % [component_name, "  ·  used by %d vanilla items" % uses if uses > 0 else ""], 11)
	meta.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(meta)
	b.tooltip_text = description
	return b

func _choose(component_name: String):
	hide(); queue_free()
	on_chosen.call(component_name)
