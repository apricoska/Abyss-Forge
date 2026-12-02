# HomeScreen.gd
# Главный экран (как «Home» в Photoshop): слева — большие кнопки (новый проект, открыть, импорт XML, предмет из игры,
# настройки) и папка игры; справа — недавние проекты карточками с картинкой, поиском и меню (открыть, показать
# в папке, убрать из списка). Открыт, пока нет открытых проектов, и по вкладке «Home»
class_name HomeScreen
extends PanelContainer

const CARD = Vector2(232, 220)
const TIPS = [
	"Character tab: walk, aim and shoot with your item in a sandbox room — Flooded fills it with water.",
	"Hover anything with a dotted name to see what the game does with it.",
	"Open several projects at once: each gets its own tab, its own undo history and its own save state.",
	"Add item from the game copies a vanilla item into your project as a starting point.",
	"Problems with an item show at the bottom of the window — click to jump to the first one.",
]

var ui
var _grid: HFlowContainer
var _search: LineEdit
var _game_status: Label
var _empty: Label

func _init(p_ui):
	ui = p_ui
	add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PAGE, Color.TRANSPARENT, 0, 0, 0))
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Атмосфера: бледная картинка главного меню игры и медленно поднимающиеся пузыри
	var art = TextureRect.new(); art.texture = GameIcons.page_art(ui, "home"); art.name = "HomeArt"
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.modulate = Color(0.6, 0.85, 0.75, 0.16); art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	add_child(Bubbles.new())
	var row = UIStyle.hbox(0); add_child(row)

	var left_panel = UIStyle.panel("SidePanelLeft"); left_panel.custom_minimum_size.x = 300; row.add_child(left_panel)
	var left = UIStyle.margin(22, 26, 22, 22); left_panel.add_child(left)
	var col = UIStyle.vbox(10); left.add_child(col)
	var brand = UIStyle.hbox(10); col.add_child(brand)
	var logo = TextureRect.new(); logo.texture = load("res://Assets/Ico AbyssForge.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(48, 48); brand.add_child(logo)
	var names = UIStyle.vbox(0); brand.add_child(names)
	names.add_child(UIStyle.title("Abyss Forge", 24))
	names.add_child(UIStyle.muted("Barotrauma item editor", 12))
	col.add_child(UIStyle.margin(0, 6))
	col.add_child(_big("＋  New project", "Start a new mod project (Ctrl+N)", func(): ui._on_file_new(), "PrimaryButton"))
	col.add_child(_big("Open project…", "Open an Abyss Forge project (.tres) (Ctrl+O)", func(): ui._on_file_open()))
	col.add_child(_big("Import XML…", "Make a new project from a Barotrauma items XML file", func(): ui.import_xml_as_project()))
	col.add_child(_big("Item from the game…", "Copy a vanilla item into a new project", func(): ui.vanilla_item_as_project()))
	col.add_child(_big("New from a template…", "Pistol, rifle, grenade, diving suit, crate… based on the game's items", func(): ui.new_project_from_template()))
	col.add_child(_big("Options", "Volume, Barotrauma folder, look of the editor", func(): ui.show_options()))
	var launch = _big("▶  Launch Barotrauma", "Start the game (Ctrl+Shift+R)", func(): ui._launch_game()); launch.name = "LaunchGame"
	col.add_child(launch)
	col.add_child(UIStyle.spacer())
	var game_card = UIStyle.panel("Card"); col.add_child(game_card)
	var game_col = UIStyle.vbox(4); game_card.add_child(game_col)
	game_col.add_child(UIStyle.section("Barotrauma"))
	_game_status = UIStyle.label("", 12, UIStyle.TEXT_2); _game_status.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	game_col.add_child(_game_status)
	var change = UIStyle.button("Change…", "Where Barotrauma is installed", func(): ui.show_options(), "AccentLink")
	change.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; game_col.add_child(change)

	var right = UIStyle.margin(28, 26, 28, 22); right.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(right)
	var rcol = UIStyle.vbox(12); right.add_child(rcol)
	var head = UIStyle.hbox(10); rcol.add_child(head)
	var title = UIStyle.title("Recent projects", 20); title.size_flags_horizontal = Control.SIZE_EXPAND_FILL; head.add_child(title)
	_search = UIStyle.line_edit("", "Search recent projects", func(_t): refresh()); _search.custom_minimum_size.x = 240
	head.add_child(_search)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; rcol.add_child(scroll)
	var holder = UIStyle.vbox(8); holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(holder)
	_grid = HFlowContainer.new(); _grid.add_theme_constant_override("h_separation", 14); _grid.add_theme_constant_override("v_separation", 14)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; holder.add_child(_grid)
	_empty = UIStyle.muted("No recent projects yet. Create a new project or open one you already have.", 13)
	holder.add_child(_empty)
	var tip_card = UIStyle.panel("Card"); rcol.add_child(tip_card)
	var tip = UIStyle.label("Tip: " + TIPS.pick_random(), 12, UIStyle.TEXT_2); tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_card.add_child(tip)
	visibility_changed.connect(func(): if visible: refresh())

func _big(text: String, tip: String, on_pressed: Callable, variation := "BigButton") -> Button:
	var b = UIStyle.button(text, tip, on_pressed, variation)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT; b.custom_minimum_size.y = 46
	if variation != "BigButton": b.add_theme_font_size_override("font_size", 16)
	return b

func refresh() -> void:
	var folder = ui.game_folder()
	_game_status.text = folder + "  ✓" if UserSettings.is_game_folder(folder) else "Not set: the editor needs it for the game's items, sounds and characters."
	_game_status.add_theme_color_override("font_color", UIStyle.TEXT_2 if UserSettings.is_game_folder(folder) else UIStyle.WARN)
	for child in _grid.get_children(): child.queue_free()
	var query = _search.text.strip_edges().to_lower()
	var shown = 0
	for path in ui.user_settings.recent_projects:
		if not FileAccess.file_exists(path): continue
		var info = ProjectThumbs.info_for(path)
		var name = info.get("name", path.get_file().get_basename())
		if query != "" and query not in name.to_lower() and query not in path.to_lower(): continue
		var card = _card(path, name, info)
		_grid.add_child(card)
		UIStyle.fade_in(card, shown * 0.04, 0.0)
		shown += 1
	_empty.visible = shown == 0
	_empty.text = "No recent projects yet. Create a new project or open one you already have." if query == "" else "Nothing found."

# Карточка проекта: картинка из значков предметов, название, папка, когда менялся и сколько предметов
func _card(path: String, name: String, info: Dictionary) -> Control:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = CARD
	b.tooltip_text = path + ("\n\n" + ", ".join(info.items.slice(0, 12)) if info.has("items") else "")
	b.pressed.connect(func(): ui.open_project_path(path))
	b.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _card_menu(path, b))
	var col = UIStyle.vbox(4); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); col.offset_left = 8; col.offset_top = 8; col.offset_right = -8; col.offset_bottom = -8
	b.add_child(col)
	if info.has("accent"):
		var stripe = ColorRect.new(); stripe.color = Color.html(info.accent); stripe.custom_minimum_size.y = 3
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(stripe)
	var frames = ProjectThumbs.frames_for(path)
	var pic = TextureRect.new(); pic.texture = frames[0] if not frames.is_empty() else null; pic.custom_minimum_size = Vector2(0, 130)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; col.add_child(pic)
	# Предметы проекта по очереди: картинка плавно гаснет, меняется и проявляется
	if frames.size() > 1:
		var timer = Timer.new(); timer.wait_time = randf_range(2.2, 3.2); timer.autostart = true; b.add_child(timer)
		var index = [0]
		timer.timeout.connect(func():
			if not pic.is_visible_in_tree(): return
			index[0] = (index[0] + 1) % frames.size()
			var tween = pic.create_tween()
			tween.tween_property(pic, "modulate:a", 0.0, 0.35)
			tween.tween_callback(func(): pic.texture = frames[index[0]])
			tween.tween_property(pic, "modulate:a", 1.0, 0.35))
	# Предметы проекта рядком внизу картинки: каждый в ячейке цвета своей категории, чуть покачиваются
	var icons = ProjectThumbs.lineup_for(path)
	if icons.size() > 1:
		var lineup = Lineup.new(); lineup.icons = icons; lineup.categories = info.get("categories", [])
		lineup.accent = Color.html(info.accent) if info.has("accent") else UIStyle.ACCENT
		pic.add_child(lineup)
	if pic.texture == null:
		var initials = UIStyle.label(name.left(2).to_upper(), 40, UIStyle.MUTED); initials.mouse_filter = Control.MOUSE_FILTER_IGNORE
		initials.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; initials.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		initials.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); pic.add_child(initials)
	var title = UIStyle.label(name, 14, UIStyle.TEXT); title.add_theme_font_override("font", UIStyle.bold_font())
	title.clip_text = true; title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(title)
	var parts = [_ago(FileAccess.get_modified_time(path))]
	if info.has("items"): parts.append("%d item%s" % [info.items.size(), "" if info.items.size() == 1 else "s"])
	var meta = UIStyle.label(" · ".join(parts), 11, UIStyle.MUTED); meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta.clip_text = true; col.add_child(meta)
	return b

func _card_menu(path: String, anchor: Control) -> void:
	var menu = PopupMenu.new()
	menu.add_item("Open", 0); menu.add_item("Show in folder", 1); menu.add_separator(); menu.add_item("Remove from this list", 2)
	menu.id_pressed.connect(func(id): _card_action(id, path))
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.popup(Rect2i(Vector2i(anchor.get_global_mouse_position()), Vector2i.ZERO))

func _card_action(id: int, path: String) -> void:
	match id:
		0: ui.open_project_path(path)
		1: OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))
		2: ui.user_settings.remove_recent_project(path); refresh()

# Пузыри поднимаются со дна и покачиваются (рисуются поверх картинки, под кнопками)
class Lineup extends Control:
	const CELL = 26.0
	var icons: Array = []
	var categories: Array = []
	var accent := Color.WHITE
	var _t := randf() * TAU

	func _init():
		mouse_filter = Control.MOUSE_FILTER_IGNORE; name = "Lineup"
		set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); offset_top = -CELL - 8; offset_bottom = -4

	func _process(delta: float) -> void:
		if not is_visible_in_tree(): return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var total = icons.size() * (CELL + 4.0) - 4.0
		var x0 = (size.x - total) / 2.0
		for i in icons.size():
			var color = GameIcons.category_color(str(categories[i]) if i < categories.size() else "")
			var bob = sin(_t * 1.8 + i * 0.8) * 2.0 if UIStyle.animations_on else 0.0
			var cell = Rect2(x0 + i * (CELL + 4.0), 4.0 + bob, CELL, CELL)
			draw_rect(cell, Color(0.03, 0.08, 0.06, 0.85))
			draw_rect(cell, Color(color, 0.25))
			draw_rect(cell, Color(color, 0.8), false, 1.0)
			var tex: Texture2D = icons[i]
			var k = minf((CELL - 4.0) / tex.get_width(), (CELL - 4.0) / tex.get_height())
			var s = tex.get_size() * k
			draw_texture_rect(tex, Rect2(cell.get_center() - s / 2.0, s), false)
		draw_line(Vector2(x0, size.y - 1), Vector2(x0 + total, size.y - 1), Color(accent, 0.6), 1.0)

class Bubbles extends Control:
	var _bubbles: Array = []

	func _init():
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	func _process(delta: float) -> void:
		if not is_visible_in_tree(): return
		if _bubbles.size() < 40 and randf() < delta * 3.0:
			_bubbles.append({"x": randf() * size.x, "y": size.y + 10.0, "r": randf_range(1.5, 5.0), "speed": randf_range(18.0, 45.0), "phase": randf() * TAU})
		for b in _bubbles:
			b.y -= b.speed * delta; b.phase += delta * 1.5
		_bubbles = _bubbles.filter(func(b): return b.y > -10.0)
		queue_redraw()

	func _draw() -> void:
		for b in _bubbles:
			var k = clampf(b.y / maxf(size.y, 1.0), 0.0, 1.0)
			draw_arc(Vector2(b.x + sin(b.phase) * 6.0, b.y), b.r, 0, TAU, 16, Color(0.6, 1.0, 0.85, 0.12 + 0.18 * k), 1.2, true)

static func _ago(unix: int) -> String:
	var seconds = int(Time.get_unix_time_from_system()) - unix
	if seconds < 60: return "edited just now"
	if seconds < 3600: return "edited %d min ago" % (seconds / 60)
	if seconds < 86400: return "edited %d h ago" % (seconds / 3600)
	if seconds < 86400 * 30: return "edited %d day%s ago" % [seconds / 86400, "" if seconds / 86400 == 1 else "s"]
	return "edited " + Time.get_date_string_from_unix_time(unix)
