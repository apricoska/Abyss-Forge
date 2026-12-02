# LooksPage.gd
# Внешний вид: размер в игре, спрайты предмета карточками и настройки выбранного спрайта.
# Область на текстуре и точка поворота правятся мышью в превью (инструменты под ним)
class_name LooksPage
extends EditorPage

const PIVOT_PRESETS = [["Center", "0.5,0.5"], ["Bottom center", "0.5,1"], ["Top center", "0.5,0"], ["Left center", "0,0.5"], ["Right center", "1,0.5"]]

var _cards: HFlowContainer
var _banner_box: VBoxContainer

func _init(p_ui):
	super(p_ui)
	var item: ItemData = ui.current_item
	add_header("Looks", "How the item is drawn in the world, in hands and in the inventory.")

	# Размер в игре: масштаб предмета (атрибут scale у <Item>) и персонаж для сравнения
	var size_section = add_section("Size in game")
	var general = item.get_general_component()
	var scale_props = PropertySchema.for_element("general").get("properties", []).filter(func(p): return p.name == "scale")
	var scale_form = PropertyForm.new(ui, general, {"properties": scale_props}, Callable())
	scale_form.property_changed.connect(func(attr_name): ui._on_property_changed(general, attr_name))
	size_section.add_child(scale_form)
	var compare = UIStyle.hbox(8); size_section.add_child(compare)
	var compare_label = UIStyle.muted("Compare it with a character in the preview:", 12)
	compare_label.autowrap_mode = TextServer.AUTOWRAP_OFF; compare_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	compare.add_child(compare_label)
	for b in [UIStyle.button("On a character", "Show the item held or worn by a Barotrauma character", func(): ui.set_preview_mode(ItemPreview.Mode.CHARACTER)),
			UIStyle.button("Dropped", "Show the item lying on the floor next to a character", func(): ui.set_preview_mode(ItemPreview.Mode.DROPPED))]:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; compare.add_child(b)

	# Спрайты предмета
	var sprites_section = add_section("Sprites")
	_cards = HFlowContainer.new(); _cards.add_theme_constant_override("h_separation", 8); _cards.add_theme_constant_override("v_separation", 8)
	sprites_section.add_child(_cards)
	ui.looks_index = clampi(ui.looks_index, 0, maxi(item.visual_components.size() - 1, 0))
	_build_cards()

	if item.visual_components.is_empty():
		ui.show_sprite_in_preview(null, true)
		return
	ui.looks_index = clampi(ui.looks_index, 0, item.visual_components.size() - 1)
	var comp: CustomComponent = item.visual_components[ui.looks_index]

	var selected = add_section("")
	var head = UIStyle.hbox(8); selected.add_child(head)
	var type_opt = OptionButton.new(); type_opt.tooltip_text = "What this sprite is used for"
	for sprite_type in ui.SPRITE_TYPES: type_opt.add_item("%s   <%s>" % [FriendlyNames.sprite_name(sprite_type), sprite_type])
	if comp.component_name not in ui.SPRITE_TYPES: type_opt.add_item(comp.component_name)
	type_opt.select(ui.SPRITE_TYPES.find(comp.component_name) if comp.component_name in ui.SPRITE_TYPES else type_opt.item_count - 1)
	type_opt.item_selected.connect(func(i):
		if i < ui.SPRITE_TYPES.size(): comp.component_name = ui.SPRITE_TYPES[i]; ui._maybe_take_snapshot(); ui._rebuild_page())
	head.add_child(type_opt)
	head.add_child(UIStyle.spacer())
	var index = ui.looks_index
	head.add_child(actions_menu([
		["Move earlier", func(): _move(comp, -1)], ["Move later", func(): _move(comp, 1)], "",
		["Remove this sprite", func():
			item.remove_visual_component(comp); ui.looks_index = maxi(index - 1, 0); ui._maybe_take_snapshot(); ui._rebuild_page()]]))

	_banner_box = UIStyle.vbox(6); selected.add_child(_banner_box)
	_build_banner(comp)

	var form = ui._add_property_form(comp, selected)
	_add_pivot_presets(comp, form)
	ui.show_sprite_in_preview(comp, true)

func _move(comp: CustomComponent, direction: int):
	if ui.current_item.move_component(comp, direction):
		ui.looks_index = ui.current_item.visual_components.find(comp); ui._maybe_take_snapshot(); ui._rebuild_page()

# Карточки спрайтов: миниатюра, название, состояние; «+ Add sprite» — меню типов
func _build_cards():
	for child in _cards.get_children(): child.queue_free()
	var item: ItemData = ui.current_item
	for i in item.visual_components.size():
		var comp = item.visual_components[i]
		var warnings = ui._sprite_warnings(comp)
		var b = Button.new(); b.theme_type_variation = "CardButtonSelected" if i == ui.looks_index else "CardButton"
		b.custom_minimum_size = Vector2(190, 52); b.tooltip_text = "<%s>" % comp.component_name
		b.pressed.connect(func(): ui.looks_index = i; ui._rebuild_page())
		var row = UIStyle.hbox(10); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 6; row.offset_right = -10
		b.add_child(row)
		var thumb_box = PanelContainer.new(); thumb_box.custom_minimum_size = Vector2(44, 36); thumb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_box.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.INPUT, Color.TRANSPARENT, 5, 2, 2))
		thumb_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var thumb = TextureRect.new(); thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ui._update_component_preview(comp, thumb)
		thumb_box.add_child(thumb); row.add_child(thumb_box)
		var texts = UIStyle.vbox(0); texts.alignment = BoxContainer.ALIGNMENT_CENTER; texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
		var title = UIStyle.label(FriendlyNames.sprite_name(comp.component_name), 13); title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		texts.add_child(title)
		var note = UIStyle.label("Needs fixing" if not warnings.is_empty() else "OK", 11, UIStyle.WARN if not warnings.is_empty() else UIStyle.TEXT_2)
		note.mouse_filter = Control.MOUSE_FILTER_IGNORE; texts.add_child(note)
		_cards.add_child(b)

	var add = MenuButton.new(); add.text = "+ Add sprite"; add.theme_type_variation = "FlatMenuButton"
	add.add_theme_color_override("font_color", UIStyle.ACCENT); add.custom_minimum_size.y = 52
	add.tooltip_text = "Another sprite: inventory icon, broken look…"
	for sprite_type in ui.SPRITE_TYPES: add.get_popup().add_item("%s   <%s>" % [FriendlyNames.sprite_name(sprite_type), sprite_type])
	add.get_popup().index_pressed.connect(func(i):
		var comp = CustomComponent.new(); comp.component_name = ui.SPRITE_TYPES[i]
		# Новый спрайт берёт текстуру первого: обычно все спрайты предмета лежат в одном атласе
		var first = ui.main_sprite()
		comp.attributes["texture"] = str(first.attributes.get("texture", "")) if first else ""
		item.add_visual_component(comp); ui.looks_index = item.visual_components.size() - 1
		ui._maybe_take_snapshot(); ui._rebuild_page())
	_cards.add_child(add)

# Предупреждение о спрайте и кнопки, которые его исправляют
func _build_banner(comp: CustomComponent):
	for child in _banner_box.get_children(): child.queue_free()
	for warning in ui._sprite_warnings(comp):
		var banner = UIStyle.panel("WarningBanner"); _banner_box.add_child(banner)
		var row = UIStyle.hbox(8); banner.add_child(row)
		var text = UIStyle.label(warning, 13, UIStyle.WARN); text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(text)
		if warning.begins_with("The area"):
			row.add_child(UIStyle.button("Trim", "Shrink the area to the sprite's pixels", func(): ui._trim_area(comp)))
			row.add_child(UIStyle.button("Whole image", "Use the whole image", func(): ui._set_area_to_whole_image(comp)))
			row.add_child(UIStyle.button("Pick on image", "Click the sprite in the preview", func(): ui._start_area_pick(comp)))

# Частые точки поворота — меню в строке Pivot
func _add_pivot_presets(comp: CustomComponent, form: PropertyForm):
	var origin_box = form.get_row_box("origin")
	if not origin_box: return
	var menu = MenuButton.new(); menu.text = "Presets ▾"; menu.theme_type_variation = "FlatMenuButton"
	menu.tooltip_text = "Common pivots. You can also drag the orange dot in the preview."
	for preset in PIVOT_PRESETS: menu.get_popup().add_item(preset[0])
	menu.get_popup().index_pressed.connect(func(i): ui._set_sprite_attribute(comp, "origin", PIVOT_PRESETS[i][1]))
	origin_box.add_child(menu); origin_box.move_child(menu, origin_box.get_child_count() - 2)

# Вызывается из MainUI после любого изменения спрайта (область, текстура, точка поворота)
func on_sprite_changed(comp: CustomComponent):
	_build_cards()
	var item: ItemData = ui.current_item
	if _banner_box and ui.looks_index < item.visual_components.size() and item.visual_components[ui.looks_index] == comp:
		_build_banner(comp)
