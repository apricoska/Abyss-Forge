# ComponentPage.gd
# Страница одного компонента (поведение предмета или вложенная часть): путь к нему, настройки, его части.
# Части открываются своей страницей — вложенных панелей нет
class_name ComponentPage
extends EditorPage

var comp: CustomComponent

func _init(p_ui, p_comp: CustomComponent):
	super(p_ui)
	comp = p_comp
	var chain = ui.component_chain(comp)
	var parents: Array = chain[1].slice(0, chain[1].size() - 1) if not chain.is_empty() else []
	var parent_name = parents.back().component_name if not parents.is_empty() else ""
	var owner_page = ui.ARRAY_PAGES.get(chain[0], "component") if not chain.is_empty() else "component"

	# Путь: страница раздела или поведение, потом родители
	if owner_page != "component" or not parents.is_empty():
		var path = UIStyle.hbox(4); add_child(path)
		if owner_page != "component":
			path.add_child(_crumb(ui.PAGE_TITLES.get(owner_page, owner_page), func(): ui.open_page(owner_page)))
		for i in parents.size():
			var parent = parents[i]
			if path.get_child_count() > 0: path.add_child(UIStyle.label("/", 13, UIStyle.MUTED))
			var title = FriendlyNames.behavior_name(parent.component_name) if i == 0 and owner_page == "component" else FriendlyNames.part_title(parent)
			path.add_child(_crumb(title, func(): ui.open_page("component", parent)))
		path.add_child(UIStyle.label("/", 13, UIStyle.MUTED))
		path.add_child(UIStyle.label(FriendlyNames.part_title(comp), 13, UIStyle.TEXT_2))

	var is_behavior = parents.is_empty() and owner_page == "component"
	var title_text = FriendlyNames.behavior_name(comp.component_name) if is_behavior else FriendlyNames.part_title(comp)
	var description = FriendlyNames.description(comp.component_name)
	if description == "": description = ui.COMPONENT_DESCRIPTIONS.get(comp.component_name, "")
	header_art = GameIcons.behavior_icon(ui, comp.component_name) if is_behavior else Pickers.part_icon(ui, comp)
	add_header(title_text, description, comp.component_name, [EditorPage.actions_menu([
		["Change type…", func(): ui.change_component_type(comp, parent_name)],
		["Move up", func(): ui.move_component(comp, -1)], ["Move down", func(): ui.move_component(comp, 1)],
		["Duplicate", func(): ui.duplicate_component(comp)],
		["Copy (Ctrl+C)", func(): ui.copy_part(comp)], ["Paste inside (Ctrl+V)", func(): ui.paste_part()], "",
		["Remove", func(): ui.remove_component(comp)]])])

	# Часть там, где игра её не читает (компонент внутри компонента): сказать прямо и дать убрать
	if parents.size() > 0 and PropertySchema.ignored_child(parent_name, comp.component_name):
		var warn = UIStyle.panel("WarningBanner"); warn.name = "IgnoredPart"; add_child(warn)
		var warn_row = UIStyle.hbox(10); warn.add_child(warn_row)
		var warn_text = UIStyle.label("The game never reads a <%s> inside <%s>, so this part does nothing here." % [comp.component_name, parent_name], 13, UIStyle.TEXT)
		warn_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; warn_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; warn_row.add_child(warn_text)
		warn_row.add_child(UIStyle.button("Remove it", "", func(): ui.remove_component(comp)))

	var holdable = comp.component_name in ItemPreview.HOLDABLE_TYPES
	if ui._has_marker_attributes(comp) or holdable:
		var hint = UIStyle.panel("Card"); add_child(hint)
		var row = UIStyle.hbox(10); hint.add_child(row)
		var text = UIStyle.muted("Hand and barrel points are markers on the sprite in the preview: drag them to place them. Hold and aim positions are measured from the shoulder, so check them on a character.", 12)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(text)
		var see = UIStyle.button("See in hands", "Show a Barotrauma character holding the item", func(): ui.set_preview_mode(ItemPreview.Mode.CHARACTER))
		see.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(see)

	if comp.component_name == "ItemContainer":
		var slots = add_section("Slots")
		slots.add_child(SlotEditor.new(ui, comp))
	if comp.component_name == "StatusEffect":
		var timeline = add_section("When it happens")
		timeline.add_child(EffectTimeline.new(comp))
	if comp.component_name == "ParticleEmitter":
		var preview = add_section("Preview")
		preview.add_child(ParticlePreview.new(ui, comp))

	# Картинка части: что попадёт в игру и где это на текстуре
	if TexturePreview.has_texture(comp):
		var picture = add_section("Texture")
		picture.add_child(TexturePreview.new(ui, comp))

	var settings = add_section("Settings")
	if PropertySchema.for_element(comp.component_name, parent_name).is_empty():
		settings.add_child(UIStyle.muted("The editor doesn't know this element's settings. Add them as custom attributes with their XML names.", 12))
	ui._add_property_form(comp, settings, parent_name)

	add_parts_list(self, comp)

func _crumb(text: String, on_pressed: Callable) -> Button:
	var b = UIStyle.button(text, "", on_pressed, "AccentLink")
	b.add_theme_font_size_override("font_size", 13)
	return b
