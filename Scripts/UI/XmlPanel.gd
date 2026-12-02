# XmlPanel.gd
# XML открытой части (или всего предмета) справа, вкладкой рядом с Items и Assets: обновляется сам после правок,
# щелчок по атрибуту в строке открывает эту настройку на странице (прокрутка и подсветка)
class_name XmlPanel
extends PanelContainer

var ui
var _text: TextEdit
var _title: Label
var _owners: Array = []         # строка → компонент
var _seen := ""

func _init(p_ui):
	ui = p_ui
	theme_type_variation = "SidePanelRight"; custom_minimum_size.x = 270; name = "XmlPanel"
	var col = UIStyle.vbox(6); add_child(UIStyle.margin(10, 10, 6, 8)); get_child(0).add_child(col)
	_title = UIStyle.title("XML", 15); col.add_child(_title)
	col.add_child(UIStyle.muted("Click an attribute to open its setting.", 11))
	_text = TextEdit.new(); _text.editable = false; _text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY; _text.add_theme_font_override("font", UIStyle.mono_font())
	_text.add_theme_font_size_override("font_size", 11); _text.name = "XmlText"
	var hl = CodeHighlighter.new()
	hl.symbol_color = Color("#7CC8F2"); hl.number_color = Color("#E8B05A"); hl.function_color = UIStyle.TEXT; hl.member_variable_color = UIStyle.ACCENT
	hl.add_color_region('"', '"', Color("#E8D9A7"))
	_text.syntax_highlighter = hl
	_text.gui_input.connect(_on_click)
	col.add_child(_text)

func _process(_delta: float) -> void:
	if not is_visible_in_tree(): return
	var key = "%d|%s|%d|%d" % [ui.edit_version, ui.page_name, ui.page_comp.get_instance_id() if ui.page_comp else 0, ui.current_item.get_instance_id()]
	if key != _seen: _seen = key; refresh()

func refresh() -> void:
	var lines = []; _owners = []
	var item: ItemData = ui.current_item
	if ui.page_name == "component" and ui.page_comp:
		_title.text = "XML · " + FriendlyNames.part_title(ui.page_comp)
		_emit(ui.page_comp, "", lines)
	else:
		_title.text = "XML · " + ui.item_display_name(item)
		var head = XMLGenerator._generate_item_element(item, ui.current_project).split("\n")[0].strip_edges()
		lines.append(head); _owners.append(item.get_general_component())
		var arrays = []
		if item.enable_price: arrays.append(item.price_components)
		if item.enable_fabrication: arrays.append(item.fabrication_components)
		if item.enable_deconstruction: arrays.append(item.deconstruction_components)
		if item.enable_physics: arrays.append(item.physics_components.filter(func(c): return not (c.attributes.is_empty() and c.subcomponents.is_empty())))
		arrays.append(item.visual_components); arrays.append(item.custom_components)
		for list in arrays:
			for comp in list: _emit(comp, "  ", lines)
		lines.append("</Item>"); _owners.append(null)
	var scroll = _text.scroll_vertical
	_text.text = "\n".join(lines)
	_text.scroll_vertical = scroll

func _emit(comp: CustomComponent, indent: String, lines: Array) -> void:
	var shallow = CustomComponent.new(); shallow.component_name = comp.component_name; shallow.attributes = comp.attributes
	var line = XMLGenerator._generate_custom_component_xml(shallow, indent).strip_edges(false, true)
	if comp.subcomponents.is_empty():
		lines.append(line); _owners.append(comp); return
	lines.append(line.trim_suffix("/>") + ">"); _owners.append(comp)
	for sub in comp.subcomponents: _emit(sub, indent + "  ", lines)
	lines.append(indent + "</%s>" % comp.component_name); _owners.append(comp)

# Щелчок: строка → часть, место в строке → атрибут
func _on_click(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT): return
	var pos = _text.get_line_column_at_pos(Vector2i(event.position))
	open_at(pos.y, pos.x)

func open_at(line: int, column: int) -> void:
	if line < 0 or line >= _owners.size() or _owners[line] == null: return
	var comp: CustomComponent = _owners[line]
	var attr = attribute_at(_text.get_line(line), column)
	if comp == ui.current_item.get_general_component(): ui.open_page("overview"); return
	if attr != "": ui.open_setting(comp, attr)
	else: ui.open_page("component", comp)

static func attribute_at(text: String, column: int) -> String:
	var re = RegEx.create_from_string('([A-Za-z_][\\w.]*)="[^"]*"')
	for m in re.search_all(text):
		if column >= m.get_start() and column <= m.get_end(): return m.get_string(1)
	return ""
