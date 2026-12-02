# CommandPalette.gd
# Ctrl+K: одна строка поиска для всего — действия (сохранить, Export Mod…), страницы предмета, предметы проекта,
# его части и отдельные настройки, Assets, открытые и недавние проекты, предметы игры (скопировать в проект).
# ↑/↓ — выбрать, Enter — выполнить, Esc — закрыть
class_name CommandPalette
extends PickerWindow

const MAX_SHOWN = 60
const KIND_ORDER = ["Action", "Page", "Item", "Part", "Setting", "Asset", "Project", "Recent", "Game item"]

var ui
var _search: LineEdit
var _list: VBoxContainer
var _scroll: ScrollContainer
var _entries: Array = []
var _shown: Array = []
var _selected := 0

func _init(p_ui):
	ui = p_ui
	_init_window("Search everything", Vector2i(660, 480))
	exclusive = false
	var col = UIStyle.vbox(8); set_content(col)
	_search = UIStyle.line_edit("", "Type an action, item, setting, asset or game item…", func(_t): _fill())
	_search.gui_input.connect(_on_key); _search.name = "PaletteSearch"
	col.add_child(_search)
	_scroll = ScrollContainer.new(); _scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(_scroll)
	_list = UIStyle.vbox(2); _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _scroll.add_child(_list)
	col.add_child(UIStyle.muted("↑ ↓ to choose · Enter to run · Esc to close", 11))
	_entries = _build_entries()
	_fill()

func _ready():
	_search.grab_focus.call_deferred()

func _e(kind: String, title: String, subtitle: String, action: Callable, icon: Texture2D = null) -> Dictionary:
	return {"kind": kind, "title": title, "subtitle": subtitle, "action": action, "icon": icon}

func _build_entries() -> Array:
	var out = []
	var has_project = not ui._session.is_empty()
	var actions = [["New project", "Ctrl+N", ui._on_file_new], ["Open project…", "Ctrl+O", ui._on_file_open], ["Home", "Start screen", ui.show_home],
		["Options", "Ctrl+,", func(): ui.show_options()], ["Focus mode", "F11 — only the page and the preview", ui.toggle_focus_mode]]
	if has_project:
		actions += [["Save project", "Ctrl+S", func(): ui._on_file_save()], ["Save project as…", "Ctrl+Shift+S", func(): ui._on_file_save_as()],
			["Export Mod…", "Ctrl+Shift+E", ui.show_export_mod], ["Export XML…", "Ctrl+E", ui._on_export_xml], ["Import XML…", "Ctrl+I", ui._on_import_xml],
			["Add item from the game…", "", ui.show_vanilla_browser], ["New empty item", "", ui._on_add_item], ["Duplicate item", "Ctrl+D", ui._on_duplicate_item],
			["Add a behavior…", "Shooting, holding, light…", ui.show_add_behavior], ["Test in game", "Ctrl+Shift+R — export the mod, turn it on, start Barotrauma", ui.test_in_game],
			["Launch Barotrauma", "Without exporting", ui._launch_game], ["Texts and translations…", "Names and descriptions in other languages", ui.show_texts],
			["Check other installed mods…", "Do other mods use the same item IDs?", ui.show_mod_scan],
			["Find and replace…", "Ctrl+H — an ID or value in every item", func(): ui.show_find_replace()],
			["Quick test", "Sandbox: this item loaded, spare ammo, a dummy in front", func(): ui.set_preview_mode(ItemPreview.Mode.CHARACTER); ui.preview.play.quick_loadout(); ui._rebuild_preview_options()],
			["New effect…", "When / to whom / what — step by step", func(): ui.show_effect_builder()],
			["Balance of all items", "Ctrl+B", ui.show_balance], ["New item from a template…", "Pistol, grenade, suit…", ui.show_templates],
			["New item, step by step…", "Answer a few questions", ui.show_item_wizard],
			["Show the XML", "Ctrl+Shift+X", func(): ui.set_side_tab("xml")],
			["Undo", "Ctrl+Z", ui._undo], ["Redo", "Ctrl+Y", ui._redo], ["Close project", "Ctrl+W", func(): ui.close_session(ui._session)],
			["Show Assets", "Textures and sounds of this project", func(): ui.set_assets_visible(true)],
			["Find usages of this item", "Where other items mention it", func(): ui.find_usages(ui.current_item.identifier)],
			["Copy this part", "Ctrl+C", func(): ui.copy_part(ui.page_comp) if ui.page_comp else ui.toast("Open a part first.")],
			["Paste part", "Ctrl+V", ui.paste_part]]
	for a in actions: out.append(_e("Action", a[0], a[1], a[2]))
	if has_project:
		for page in ItemSidebar.PAGES: out.append(_e("Page", page[1], "of " + ui.item_display_name(ui.current_item), func(): ui.open_page(page[0]), GameIcons.page_icon(ui, page[0])))
		for i in ui.current_project.items.size():
			var it: ItemData = ui.current_project.items[i]
			out.append(_e("Item", ui.item_display_name(it), it.identifier, func(): ui._on_item_selected(i); ui.open_page("overview"), ui.item_thumbnail(it)))
		for comp in ui.current_item.custom_components: _add_parts(out, comp, FriendlyNames.behavior_name(comp.component_name))
		for array_name in ["price_components", "fabrication_components", "deconstruction_components", "physics_components", "visual_components"]:
			for comp in ui.current_item.get(array_name): _add_parts(out, comp, FriendlyNames.part_title(comp), false)
		for asset in ui.current_project.assets:
			out.append(_e("Asset", asset.name, "embedded" if asset.embedded else asset.source_path, func():
				ui.set_assets_visible(true); ui.assets_panel._search.text = asset.name; ui.assets_panel.refresh()))
	for s in ui.sessions:
		if not is_same(s, ui._session): out.append(_e("Project", s.project.project_name, "open tab", func(): ui.activate_session(s)))
	for path in ui.user_settings.recent_projects:
		out.append(_e("Recent", path.get_file().get_basename(), path, func(): ui.open_project_path(path)))
	return out

# Части и их настройки: «Shoots projectiles › Crosshair», «Reload — Shoots projectiles»
func _add_parts(out: Array, comp: CustomComponent, path: String, with_self := true) -> void:
	if with_self: out.append(_e("Part", path, "<%s>" % comp.component_name, func(): ui.open_page("component", comp), GameIcons.behavior_icon(ui, comp.component_name)))
	for prop in PropertySchema.for_element(comp.component_name).get("properties", []):
		out.append(_e("Setting", prop.label, path + "  ·  " + prop.name, func(): ui.open_setting(comp, prop.name)))
	for sub in comp.subcomponents: _add_parts(out, sub, path + " › " + FriendlyNames.part_title(sub))

static func score(text: String, query: String) -> int:
	var t = text.to_lower()
	if t.begins_with(query): return 3
	if query in t: return 2
	var i = 0
	for ch in t:
		if i < query.length() and ch == query[i]: i += 1
	return 1 if i == query.length() else 0

func _fill() -> void:
	for c in _list.get_children(): c.queue_free()
	var query = _search.text.strip_edges().to_lower()
	var scored = []
	for e in _entries:
		var s = 3 if query == "" else maxi(score(e.title, query), score(e.subtitle, query) - 1)
		if query == "" and e.kind not in ["Action", "Page"]: continue
		if s > 0: scored.append([s, e])
	# Предметы игры — по названию, когда что-то набрано
	if query.length() >= 2:
		var catalog = VanillaCatalog.for_folder(ui.game_folder())
		if catalog and catalog.is_loaded and not ui._session.is_empty():
			var n = 0
			for it in catalog.items:
				if n >= 8: break
				var name = catalog.display_name(it)
				if score(name, query) >= 2 and not it.has_meta("variant_of"):
					n += 1
					scored.append([1, _e("Game item", "Copy %s into the project" % name, it.identifier, func(): ui.copy_game_item_into_project(it), ItemIcons.item_icon(ui, it))])
	scored.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else KIND_ORDER.find(a[1].kind) < KIND_ORDER.find(b[1].kind))
	_shown = scored.slice(0, MAX_SHOWN).map(func(x): return x[1])
	_selected = 0
	for i in _shown.size(): _list.add_child(_row(_shown[i], i))
	if _shown.is_empty(): _list.add_child(UIStyle.muted("Nothing found.", 12))
	_highlight()

func _row(e: Dictionary, index: int) -> Button:
	var b = Button.new(); b.theme_type_variation = "NavButton"; b.custom_minimum_size.y = 36
	b.pressed.connect(func(): _run(index))
	b.mouse_entered.connect(func(): _selected = index; _highlight())
	var row = UIStyle.hbox(10); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 8; row.offset_right = -8; b.add_child(row)
	var pic = TextureRect.new(); pic.texture = e.icon; pic.custom_minimum_size = Vector2(22, 22); pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pic)
	var title = UIStyle.label(e.title, 14); title.mouse_filter = Control.MOUSE_FILTER_IGNORE; title.clip_text = true
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; row.add_child(title)
	var sub = UIStyle.label(e.subtitle, 11, UIStyle.MUTED); sub.mouse_filter = Control.MOUSE_FILTER_IGNORE; sub.clip_text = true
	sub.custom_minimum_size.x = 160; sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; row.add_child(sub)
	var kind = UIStyle.label(e.kind, 10, UIStyle.ACCENT); kind.mouse_filter = Control.MOUSE_FILTER_IGNORE; kind.custom_minimum_size.x = 64
	kind.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT; row.add_child(kind)
	return b

func _highlight() -> void:
	var rows = _list.get_children().filter(func(c): return c is Button and not c.is_queued_for_deletion())
	for i in rows.size(): rows[i].theme_type_variation = "NavButtonSelected" if i == _selected else "NavButton"
	if _selected < rows.size(): _scroll.ensure_control_visible(rows[_selected])

func _on_key(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed): return
	match event.keycode:
		KEY_DOWN: _selected = mini(_selected + 1, maxi(_shown.size() - 1, 0)); _highlight(); _search.accept_event()
		KEY_UP: _selected = maxi(_selected - 1, 0); _highlight(); _search.accept_event()
		KEY_ENTER, KEY_KP_ENTER: _run(_selected); _search.accept_event()

func _run(index: int) -> void:
	if index < 0 or index >= _shown.size(): return
	var action: Callable = _shown[index].action
	close()
	action.call()
