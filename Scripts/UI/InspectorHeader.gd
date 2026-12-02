# InspectorHeader.gd
# Верх инспектора справа: название предмета (шрифтом игры), ID и категория, что не готово к игре, и одной строкой
# кнопки страниц (Overview, Looks, Shop…) и поведений (Shoots projectiles, Held in hands…) — вместо дерева в боковой
# колонке. Открытая — латунью; страница с проблемой — с «!», выключенный раздел — тусклее
class_name InspectorHeader
extends PanelContainer

var ui
var _col: VBoxContainer
var chips: HFlowContainer

func _init(p_ui):
	ui = p_ui; name = "InspectorHeader"
	theme_type_variation = "Toolbar"
	var m = UIStyle.margin(18, 14, 18, 10); add_child(m)
	_col = UIStyle.vbox(8); m.add_child(_col)

func refresh() -> void:
	for c in _col.get_children(): _col.remove_child(c); c.queue_free()
	var item: ItemData = ui.current_item
	if item == null or ui.current_project == null: return
	var top = UIStyle.hbox(10); _col.add_child(top)
	top.visible = ui.page_name != "overview"           # на Overview название, ID и значок — сама страница
	var names = UIStyle.vbox(0); names.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(names)
	var title = UIStyle.title(ui.item_display_name(item), 24); title.name = "ItemName"; title.clip_text = true
	names.add_child(title)
	var category = item.category.split(",")[0].strip_edges() if item.category != "" else "no category"
	names.add_child(UIStyle.label("%s, %s" % [item.identifier, category.to_lower()], 13, UIStyle.MUTED))
	var health = ItemHealth.evaluate(ui, item)
	if not health.missing.is_empty():
		var ready = UIStyle.label("Not ready: %s" % health.missing[0], 13, UIStyle.WARN); ready.name = "Readiness"
		ready.tooltip_text = ItemHealth.tooltip(health); ready.mouse_filter = Control.MOUSE_FILTER_STOP
		ready.size_flags_vertical = Control.SIZE_SHRINK_CENTER; top.add_child(ready)

	chips = HFlowContainer.new(); chips.name = "PageChips"
	chips.add_theme_constant_override("h_separation", 4); chips.add_theme_constant_override("v_separation", 4)
	_col.add_child(chips)
	var chain = ui.component_chain(ui.page_comp) if ui.page_name == "component" and ui.page_comp else []
	var owner_page = ui.ARRAY_PAGES.get(chain[0], "") if not chain.is_empty() else ""
	var problems = ui.item_problems()
	for page in ItemSidebar.PAGES:
		var selected = ui.page_name == page[0] or owner_page == page[0]
		var off = ItemSidebar.PAGE_SECTIONS.has(page[0]) and (not item.get(ItemSidebar.PAGE_SECTIONS[page[0]][0]) or item.get(ItemSidebar.PAGE_SECTIONS[page[0]][1]).is_empty())
		var flag = "  !" if problems.any(func(p): return p.page == page[0]) else ""
		var chip = _chip(page[1] + flag, selected, func(): ui.open_page(page[0]))
		chip.name = "Page_" + page[0]
		if off and not selected: chip.modulate.a = 0.6; chip.tooltip_text = "Off: this section isn't exported yet"
		chips.add_child(chip)
	var open_behavior = chain[1][0] if owner_page == "component" and not chain[1].is_empty() else (ui.page_comp if ui.page_name == "component" else null)
	for comp in item.custom_components:
		var text = FriendlyNames.behavior_name(comp.component_name)
		if comp.component_name.to_lower() == "preferredcontainer":
			var where = ItemPreview._attr(comp, "primary", ItemPreview._attr(comp, "secondary"))
			if where != "": text += ": " + where.split(",")[0].strip_edges()
		var selected = comp == open_behavior or comp == ui.page_comp or (not chain.is_empty() and comp in chain[1])
		var chip = _chip(text, selected, func(): ui.open_page("component", comp))
		chip.tooltip_text = "<%s>" % comp.component_name
		chip.name = "Behavior_%d" % item.custom_components.find(comp)
		chips.add_child(chip)
	var add = UIStyle.button("+ Add behavior", "Add a behavior: shooting, holding items, giving light…", func(): ui.show_add_behavior(), "AccentLink")
	add.name = "AddBehavior"; chips.add_child(add)

func _chip(text: String, selected: bool, on_pressed: Callable) -> Button:
	var b = Button.new(); b.text = text; b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 13)
	var normal = UIStyle.box(UIStyle.ACCENT if selected else Color.TRANSPARENT, Color.TRANSPARENT if selected else UIStyle.CARD_LINE, 4, 9, 3)
	var hover = UIStyle.box(UIStyle.ACCENT.lightened(0.1) if selected else UIStyle.HOVER, UIStyle.ACCENT if not selected else Color.TRANSPARENT, 4, 9, 3)
	for state in ["normal", "focus"]: b.add_theme_stylebox_override(state, normal)
	for state in ["hover", "pressed", "hover_pressed"]: b.add_theme_stylebox_override(state, hover)
	var fg = UIStyle.ON_ACCENT if selected else UIStyle.TEXT_2
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(c, fg if c == "font_color" or selected else UIStyle.TEXT)
	if selected: b.add_theme_font_override("font", UIStyle.bold_font())
	b.pressed.connect(on_pressed)
	return b
