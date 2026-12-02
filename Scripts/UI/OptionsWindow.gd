# OptionsWindow.gd
# Настройки Abyss Forge (кнопка Options в заголовке): папка Barotrauma (одна на всё приложение), звук,
# вид (текстуры и шрифт игры, размер интерфейса, своя рамка окна), запуск и папка проектов.
# Всё применяется и запоминается сразу. need_game — открыто потому, что папки игры ещё нет: сверху просьба её указать
class_name OptionsWindow
extends PickerWindow

const SCALES = [0.75, 0.9, 1.0, 1.1, 1.25, 1.5]

var ui
var settings: UserSettings
var _game_line: LineEdit
var _game_status: Label

func _init(p_ui, need_game := false):
	ui = p_ui; settings = ui.user_settings
	_init_window("Options", Vector2i(640, 600))
	var scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	set_content(scroll)
	var col = UIStyle.vbox(14); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(col)

	if need_game:
		var banner = UIStyle.panel("WarningBanner"); col.add_child(banner)
		var text = UIStyle.label("Abyss Forge needs your Barotrauma folder: the game's items, textures, sounds and characters come from it. Choose it below — it's set once for all projects.", 13, UIStyle.WARN)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; banner.add_child(text)

	# Игра
	var game = _section(col, "Barotrauma")
	var row = UIStyle.hbox(6); game.add_child(row)
	_game_line = UIStyle.line_edit(settings.barotrauma_path, "Where Barotrauma is installed"); _game_line.editable = false
	_game_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL; _game_line.name = "GameFolder"; row.add_child(_game_line)
	row.add_child(UIStyle.button("Browse…", "Choose the Barotrauma folder", _browse_game))
	row.add_child(UIStyle.button("Find it", "Look for Barotrauma in your Steam libraries", func():
		var found = UserSettings.detect_game_folder()
		if found != "": _set_game(found)
		else: _game_status.text = "Couldn't find Barotrauma in the Steam libraries. Use Browse…"))
	_game_status = UIStyle.label("", 12, UIStyle.TEXT_2); _game_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	game.add_child(_game_status)
	_update_game_status()

	# Звук
	var sound = _section(col, "Sound")
	var vol_row = UIStyle.hbox(8); sound.add_child(vol_row)
	vol_row.add_child(_label("Volume"))
	var slider = HSlider.new(); slider.min_value = 0; slider.max_value = 100; slider.step = 1; slider.name = "VolumeSlider"
	slider.value = roundf(settings.volume * 100.0); slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER; vol_row.add_child(slider)
	var percent = UIStyle.label("%d%%" % slider.value, 13, UIStyle.TEXT_2); percent.custom_minimum_size.x = 44; vol_row.add_child(percent)
	slider.value_changed.connect(func(v): percent.text = "%d%%" % v; settings.volume = v / 100.0; GameSound.set_master_volume(settings.volume))
	slider.drag_ended.connect(func(_c): settings.save_settings())
	sound.add_child(_check("Interface sounds from the game", "Clicks when you press buttons", settings.ui_sounds,
		func(on): settings.ui_sounds = on))
	sound.add_child(_check("Barotrauma menu music on the Home screen", "", settings.menu_music,
		func(on): settings.menu_music = on; ui.update_menu_music()))
	sound.add_child(_check("Ambient submarine sounds", "A quiet hum and hull creaks from the game in the Character sandbox, and rare creaks on Home", settings.ambient_sounds,
		func(on): settings.ambient_sounds = on))
	sound.add_child(_check("Sounds in the Character sandbox from the start", "Shots, steps, impacts and water in the sandbox", settings.sandbox_sounds,
		func(on): settings.sandbox_sounds = on; ui.apply_sandbox_sounds()))

	# Вид
	var look = _section(col, "Look")
	# Цветовая тема — образцами
	look.add_child(_label("Colour theme"))
	var themes = HFlowContainer.new(); themes.add_theme_constant_override("h_separation", 8); themes.name = "Themes"; look.add_child(themes)
	for theme_name in UIStyle.THEMES:
		var swatch = Button.new(); swatch.toggle_mode = true; swatch.button_pressed = theme_name == settings.theme_name
		swatch.custom_minimum_size = Vector2(118, 54); swatch.tooltip_text = UIStyle.THEMES[theme_name].desc; swatch.name = "Theme_" + theme_name.replace(" ", "_")
		var shift = UIStyle.THEMES[theme_name].hue
		var tint = func(c: Color) -> Color: return Color.from_hsv(fposmod(c.h + shift, 1.0), c.s, c.v) if shift != 0.0 else c
		var base = UIStyle._defaults.get("ACCENT", UIStyle.ACCENT) if not UIStyle._defaults.is_empty() else UIStyle.ACCENT
		var card = UIStyle._defaults.get("CARD", UIStyle.CARD) if not UIStyle._defaults.is_empty() else UIStyle.CARD
		if UIStyle.THEMES[theme_name].has("palette"):
			# Своя палитра (Engine room) — её цвета как есть
			base = UIStyle.THEMES[theme_name].palette.ACCENT; card = UIStyle.THEMES[theme_name].palette.CARD
			tint = func(c: Color) -> Color: return c
		swatch.add_theme_stylebox_override("normal", UIStyle.box(tint.call(card), tint.call(base) * Color(1, 1, 1, 0.5), 8))
		swatch.add_theme_stylebox_override("hover", UIStyle.box(tint.call(card).lightened(0.08), tint.call(base), 8))
		swatch.add_theme_stylebox_override("pressed", UIStyle.box(tint.call(card).lightened(0.12), tint.call(base), 8, 10, 5, 2))
		var col_s = UIStyle.vbox(2); col_s.mouse_filter = Control.MOUSE_FILTER_IGNORE; col_s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		col_s.offset_left = 10; col_s.offset_top = 6
		var dot = UIStyle.label("●  ●  ●", 13, tint.call(base)); dot.mouse_filter = Control.MOUSE_FILTER_IGNORE; col_s.add_child(dot)
		var title = UIStyle.label(theme_name, 12, tint.call(base).lightened(0.4)); title.mouse_filter = Control.MOUSE_FILTER_IGNORE; col_s.add_child(title)
		swatch.add_child(col_s)
		swatch.pressed.connect(func():
			for other in themes.get_children(): other.set_pressed_no_signal(other == swatch)
			ui.apply_theme(theme_name))
		themes.add_child(swatch)
	look.add_child(_check("Barotrauma look", "Buttons, fields, cards and tabs drawn with the game's UI textures, and the game's font (needs the Barotrauma folder)",
		settings.game_look, func(on): settings.game_look = on; ui.apply_look()))
	var corners = _check("Sharp corners", "Square buttons, cards and fields. Off: rounded corners", settings.sharp_corners,
		func(on): ui.apply_corners(on))
	corners.name = "SharpCorners"; look.add_child(corners)
	look.add_child(_check("Explain every setting in a line under its name", "", settings.explain_settings,
		func(on): settings.explain_settings = on; ui._rebuild_page()))
	look.add_child(_check("Show XML names under the settings (for people who know the game's XML)", "", settings.show_xml_names,
		func(on): settings.show_xml_names = on; ui._rebuild_page()))
	look.add_child(_check("Smooth animations", "Pages fade in, cards unfold smoothly", settings.animations,
		func(on): settings.animations = on; UIStyle.animations_on = on))
	var scale_row = UIStyle.hbox(8); look.add_child(scale_row)
	scale_row.add_child(_label("Text size"))
	var scale = OptionButton.new()
	for i in SCALES.size():
		scale.add_item("%d%%" % roundi(SCALES[i] * 100.0), i)
		if is_equal_approx(SCALES[i], settings.ui_scale): scale.select(i)
	scale.item_selected.connect(func(i): settings.ui_scale = SCALES[i]; settings.save_settings(); ui.apply_ui_scale())
	scale_row.add_child(scale)
	look.add_child(_check("Own window frame", "Title bar with the menus and project tabs instead of the system one", settings.custom_frame,
		func(on): settings.custom_frame = on; ui.apply_window_frame()))

	# Запуск и проекты
	var start = _section(col, "Projects")
	start.add_child(_check("Reopen the projects that were open when I closed Abyss Forge", "", settings.reopen_projects,
		func(on): settings.reopen_projects = on))
	start.add_child(_check("Update the mod in the game folder on every save", "After the first Test in Game (Ctrl+Shift+R), each Save also exports the mod again", settings.export_on_save,
		func(on): settings.export_on_save = on))
	var tour = UIStyle.button("Show the tour again", "The short walk through the editor shown on the first project", func(): close(); ui.show_tour(), "AccentLink")
	tour.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; start.add_child(tour)
	var folder_row = UIStyle.hbox(6); start.add_child(folder_row)
	folder_row.add_child(_label("Projects folder"))
	var projects_line = UIStyle.line_edit(settings.projects_path, "Where Open and Save start"); projects_line.editable = false
	projects_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL; folder_row.add_child(projects_line)
	folder_row.add_child(UIStyle.button("Browse…", "", func(): _browse_folder("Projects folder", settings.projects_path, func(path):
		settings.projects_path = path; settings.save_settings(); projects_line.text = path)))
	var clear = UIStyle.button("Clear the recent projects list", "", func():
		settings.recent_projects.clear(); settings.save_settings(); ui.refresh_home(), "AccentLink")
	clear.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; start.add_child(clear)

func _section(parent: Control, title_text: String) -> VBoxContainer:
	var card = UIStyle.panel("Card"); parent.add_child(card)
	var box = UIStyle.vbox(8); card.add_child(box)
	box.add_child(UIStyle.section(title_text))
	return box

func _label(text: String) -> Label:
	var l = UIStyle.label(text, 13); l.custom_minimum_size.x = 120
	return l

func _check(text: String, tip: String, on: bool, on_toggled: Callable) -> CheckBox:
	var c = CheckBox.new(); c.text = text; c.tooltip_text = tip; c.button_pressed = on
	c.toggled.connect(func(value): on_toggled.call(value); settings.save_settings())
	return c

func _update_game_status() -> void:
	var ok = UserSettings.is_game_folder(settings.barotrauma_path)
	_game_status.text = "Found the game's content. It's used by every project." if ok else ("Not set yet." if settings.barotrauma_path == "" else "This folder has no Content/ContentPackages/Vanilla.xml — is it the Barotrauma folder?")
	_game_status.add_theme_color_override("font_color", UIStyle.TEXT_2 if ok else UIStyle.WARN)

func _set_game(path: String) -> void:
	_game_line.text = path
	ui.set_game_folder(path)
	_update_game_status()

func _browse_game() -> void:
	_browse_folder("Select the Barotrauma folder", settings.barotrauma_path, _set_game)

func _browse_folder(title_text: String, start: String, on_chosen: Callable) -> void:
	var dialog = FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.title = title_text
	if start != "": dialog.current_dir = start
	dialog.dir_selected.connect(func(path): on_chosen.call(path); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog); dialog.popup_centered(Vector2i(760, 520))
