# AssetsPanel.gd
# Библиотека файлов проекта (как медиатека в CapCut): слева от превью. Сюда перетаскивают текстуры и звуки
# с компьютера; отсюда их тянут в поле настройки или на превью (спрайт). Правая кнопка: встроить в проект
# (файл на компьютере больше не нужен), сохранить снова файлом, переименовать, заменить, где используется, убрать
class_name AssetsPanel
extends PanelContainer

const TILE = Vector2(78, 92)
const FILTERS = [["all", "All"], ["texture", "Textures"], ["sound", "Sounds"], ["other", "Other"]]

var ui
var _filter := "all"
var _search: LineEdit
var _grid: HFlowContainer
var _filters: HBoxContainer
var _title: Label
var _empty: Label
var _thumbs := {}                   # путь → текстура-миниатюра
var _menu: PopupMenu
var _menu_asset: AssetEntry

func _init(p_ui):
	ui = p_ui
	theme_type_variation = "SidePanelRight"; custom_minimum_size.x = 270; name = "AssetsPanel"
	var col = UIStyle.vbox(8); add_child(col)
	var top = UIStyle.margin(10, 10, 10, 0); col.add_child(top)
	var head = UIStyle.hbox(6); top.add_child(head)
	_title = UIStyle.title("Assets", 15); _title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(_title)
	var add = UIStyle.button("+ Add", "Add textures and sounds from your computer (or drop them here)", _add_files)
	add.custom_minimum_size.y = 28; head.add_child(add)
	var more = MenuButton.new(); more.text = "···"; more.theme_type_variation = "FlatMenuButton"; more.tooltip_text = "More"
	more.get_popup().add_item("Embed all in the project", 0); more.get_popup().add_item("Remove the unused ones", 1)
	more.get_popup().id_pressed.connect(func(id): _embed_all() if id == 0 else _remove_unused())
	head.add_child(more)
	var mid = UIStyle.margin(10, 0, 10, 0); col.add_child(mid)
	var mcol = UIStyle.vbox(6); mid.add_child(mcol)
	_search = UIStyle.line_edit("", "Search assets", func(_t): refresh()); mcol.add_child(_search)
	_filters = UIStyle.hbox(2); mcol.add_child(_filters)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	var inner = UIStyle.margin(10, 0, 10, 10); inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(inner)
	var holder = UIStyle.vbox(8); inner.add_child(holder)
	_grid = HFlowContainer.new(); _grid.add_theme_constant_override("h_separation", 6); _grid.add_theme_constant_override("v_separation", 6)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; holder.add_child(_grid)
	_empty = UIStyle.muted("Drop textures and sounds from your computer here, or press + Add files…\n\nThen drag them onto any texture or sound field, or onto the preview.", 12)
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; holder.add_child(_empty)
	var hint = UIStyle.muted("Drag onto a field or the preview · right-click for more", 11); hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(UIStyle.margin(10, 0, 10, 8)); col.get_child(col.get_child_count() - 1).add_child(hint)
	_menu = PopupMenu.new(); add_child(_menu)
	_menu.id_pressed.connect(_on_menu)

func project() -> ProjectData:
	return ui.current_project

func refresh() -> void:
	if project() == null: return
	for child in _filters.get_children(): child.queue_free()
	for f in FILTERS:
		var count = project().assets.filter(func(a): return f[0] == "all" or a.kind() == f[0]).size()
		var b = UIStyle.button("%s %d" % [f[1], count], "", func(): _filter = f[0]; refresh(), "ProjectTabSelected" if _filter == f[0] else "ProjectTab")
		b.add_theme_font_size_override("font_size", 11); b.custom_minimum_size.y = 24; b.focus_mode = Control.FOCUS_NONE
		_filters.add_child(b)
	_title.text = "Assets (%d)" % project().assets.size()
	for child in _grid.get_children(): child.queue_free()
	var query = _search.text.strip_edges().to_lower()
	var shown = 0
	for asset in project().assets:
		if _filter != "all" and asset.kind() != _filter: continue
		if query != "" and query not in asset.name.to_lower(): continue
		_grid.add_child(_tile(asset)); shown += 1
	_empty.visible = shown == 0
	if shown == 0 and not project().assets.is_empty(): _empty.text = "Nothing here."

func _thumb(asset: AssetEntry) -> Texture2D:
	if asset.kind() != "texture" or asset.is_missing(): return null
	var path = asset.full_path()
	if _thumbs.has(path): return _thumbs[path]
	var img = Image.load_from_file(path)
	var tex: Texture2D = null
	if img:
		var k = minf(128.0 / maxf(img.get_width(), 1), 128.0 / maxf(img.get_height(), 1))
		if k < 1.0: img.resize(maxi(int(img.get_width() * k), 1), maxi(int(img.get_height() * k), 1), Image.INTERPOLATE_BILINEAR)
		tex = ImageTexture.create_from_image(img)
	_thumbs[path] = tex
	return tex

# Плитка: миниатюра (у звука — ♪), имя, «в проекте» у встроенного, «нет файла» — красным
func _tile(asset: AssetEntry) -> Control:
	var b = AssetTile.new(); b.asset = asset; b.theme_type_variation = "CardButton"; b.custom_minimum_size = TILE
	var uses = project().asset_uses(asset).size()
	b.tooltip_text = "%s\n%s\n%s · used %d time%s" % [asset.name, "Embedded in the project" if asset.embedded else asset.source_path,
		{"texture": "Texture", "sound": "Sound"}.get(asset.kind(), "File"), uses, "" if uses == 1 else "s"]
	if asset.is_missing(): b.tooltip_text += "\n\nThe file isn't there anymore. Right-click > Replace file…"
	b.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _open_menu(asset)
		elif e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT and e.double_click: _open(asset))
	b.pressed.connect(func(): if asset.kind() == "sound": ui._play_audio(asset.ref_string()))
	var col = UIStyle.vbox(2); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); col.offset_left = 4; col.offset_top = 4; col.offset_right = -4; col.offset_bottom = -4
	b.add_child(col)
	var pic = TextureRect.new(); pic.texture = _thumb(asset); pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(pic)
	if pic.texture == null:
		var glyph = UIStyle.label("♪" if asset.kind() == "sound" else asset.name.get_extension().to_upper(), 24 if asset.kind() == "sound" else 14,
			UIStyle.DANGER if asset.is_missing() else UIStyle.ACCENT)
		glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.add_child(glyph)
	var label = UIStyle.label(asset.name, 10, UIStyle.DANGER if asset.is_missing() else UIStyle.TEXT_2)
	label.clip_text = true; label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(label)
	var badge = UIStyle.label("●" if asset.embedded else ("!" if asset.is_missing() else ""), 10, UIStyle.ACCENT if asset.embedded else UIStyle.DANGER)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE; badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	badge.offset_left = -16; badge.offset_top = 2; badge.offset_right = -4
	b.add_child(badge)
	return b

func _open(asset: AssetEntry) -> void:
	if asset.kind() == "texture": ui._preview_file(asset.ref_string())
	elif asset.kind() == "sound": ui._play_audio(asset.ref_string())

func _open_menu(asset: AssetEntry) -> void:
	_menu_asset = asset
	_menu.clear()
	if asset.kind() == "texture" and not asset.is_missing():
		_menu.add_item("Slice into sprites…", 7); _menu.add_item("Texture tools…", 9); _menu.add_separator()
	if asset.kind() == "sound" and not asset.is_missing(): _menu.add_item("Sound tools…", 8); _menu.add_separator()
	if asset.embedded: _menu.add_item("Save as a file (link again)…", 1)
	else:
		_menu.add_item("Embed in the project", 0)
		_menu.set_item_disabled(_menu.get_item_index(0), asset.is_missing())
		_menu.set_item_tooltip(_menu.get_item_index(0), "Keep the file inside the project: it no longer needs the file on your computer")
	_menu.add_item("Rename…", 2)
	_menu.add_item("Replace file…", 3)
	if not asset.embedded: _menu.add_item("Show in folder", 4)
	_menu.add_item("Where is it used?", 5)
	_menu.add_separator()
	_menu.add_item("Remove from the project", 6)
	_menu.popup(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ZERO))

func _on_menu(id: int) -> void:
	var asset = _menu_asset
	if asset == null: return
	match id:
		0:
			if asset.embed(): _changed("%s is now embedded in the project." % asset.name)
		1:
			_save_dialog(asset)
		2:
			_ask_text("Rename asset", asset.name, func(text):
				project().rename_asset(asset, text.strip_edges()); _changed("Renamed; every field that used it follows."))
		3:
			var dialog = FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE; dialog.access = FileDialog.ACCESS_FILESYSTEM
			dialog.file_selected.connect(func(path):
				var was_embedded = asset.embedded
				asset.source_path = path.replace("\\\\", "/"); asset.embedded = false; asset.data = PackedByteArray()
				if was_embedded: asset.embed()
				_thumbs.clear(); _changed("Replaced %s." % asset.name); dialog.queue_free())
			dialog.canceled.connect(dialog.queue_free)
			ui.add_child(dialog); dialog.popup_centered(Vector2i(760, 520))
		4:
			OS.shell_show_in_file_manager(asset.source_path)
		7:
			var slicer = SpriteSlicer.new(ui, asset); ui.add_child(slicer); slicer.open()
		8:
			var tools = SoundTools.new(ui, asset); ui.add_child(tools); tools.open()
		9:
			var tex_tools = TextureTools.new(ui, asset); ui.add_child(tex_tools); tex_tools.open()
		5:
			var uses = project().asset_uses(asset)
			var lines = uses.map(func(u): return "• %s — %s (%s)" % [ui.item_display_name(u[0]), FriendlyNames.part_title(u[1]), u[2]])
			ui._show_message("Where %s is used" % asset.name, "\n".join(lines) if not lines.is_empty() else "Nowhere yet. Drag it onto a field to use it.")
		6:
			var count = project().asset_uses(asset).size()
			if count == 0: _remove(asset)
			else:
				var confirm = ConfirmationDialog.new(); confirm.title = "Remove asset"
				confirm.dialog_text = "%s is used in %d place%s. Remove it anyway? Those fields will be empty." % [asset.name, count, "" if count == 1 else "s"]
				confirm.confirmed.connect(func(): project().replace_reference(asset.ref_string(), ""); _remove(asset); confirm.queue_free())
				confirm.canceled.connect(confirm.queue_free)
				ui.add_child(confirm); confirm.popup_centered()

func _remove(asset: AssetEntry) -> void:
	project().assets.erase(asset)
	_changed("Removed %s." % asset.name)

func _changed(note: String) -> void:
	ui._mark_unsaved(); refresh(); ui._rebuild_page()
	if note != "": ui.toast(note)

func _save_dialog(asset: AssetEntry) -> void:
	var dialog = FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.current_file = asset.name
	dialog.file_selected.connect(func(path):
		if asset.save_as_link(path.replace("\\\\", "/")): _changed("%s is a link to the file again." % asset.name)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog); dialog.popup_centered(Vector2i(760, 520))

func _ask_text(title_text: String, current: String, on_done: Callable) -> void:
	var dialog = ConfirmationDialog.new(); dialog.title = title_text
	var line = UIStyle.line_edit(current); dialog.add_child(line)
	dialog.register_text_enter(line)
	dialog.confirmed.connect(func(): on_done.call(line.text); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog); dialog.popup_centered(Vector2i(360, 100))

func _add_files() -> void:
	var dialog = FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.title = "Add textures and sounds"
	dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.ogg, *.wav, *.mp3", "Textures and sounds")
	dialog.add_filter("*", "All files")
	dialog.files_selected.connect(func(paths): add_files(paths); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog); dialog.popup_centered(Vector2i(760, 520))

func add_files(paths) -> void:
	for path in paths: project().add_asset(str(path).replace("\\\\", "/"))
	_changed("Added %d file%s to Assets." % [paths.size(), "" if paths.size() == 1 else "s"])

func _embed_all() -> void:
	var n = 0
	for a in project().assets:
		if not a.embedded and a.embed(): n += 1
	_changed("Embedded %d asset%s in the project." % [n, "" if n == 1 else "s"])

func _remove_unused() -> void:
	var unused = project().assets.filter(func(a): return project().asset_uses(a).is_empty())
	for a in unused: project().assets.erase(a)
	_changed("Removed %d unused asset%s." % [unused.size(), "" if unused.size() == 1 else "s"])

# Плитка, которую можно тащить: данные — {asset, kind}
class AssetTile extends Button:
	var asset: AssetEntry

	func _get_drag_data(_at: Vector2) -> Variant:
		var preview = PanelContainer.new(); preview.theme_type_variation = "Card"
		var label = UIStyle.label(asset.name, 12); preview.add_child(label)
		set_drag_preview(preview)
		return {"asset": asset.name, "kind": asset.kind(), "reference": asset.ref_string()}
