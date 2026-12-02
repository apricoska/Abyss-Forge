# LibraryPanel.gd
# Библиотека справа, под списком предметов проекта (как медиатека в CapCut), с двумя вкладками:
#   Items  — все предметы игры и проекта по категориям; тянуть в песочницу (в инвентарь или на пол), в рецепт
#            (Crafting / Deconstruction), щелчок — дать персонажу в песочнице;
#   Assets — текстуры и звуки проекта; тянуть в поле настройки или на превью.
# Граница со списком предметов перетаскивается; ▾ сворачивает библиотеку. Вкладка, высота и свёрнута ли — запоминаются
class_name LibraryPanel
extends PanelContainer

const TABS = [["items", "Items"], ["assets", "Assets"]]

var ui
var tab := "items"
var items: CreativeMenu
var _tab_buttons := {}
var _pages := {}
var _seen := ""                  # какой проект и правку уже показали

func _init(p_ui):
	ui = p_ui; name = "LibraryPanel"
	theme_type_variation = "SidePanelRight"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var col = UIStyle.vbox(6); add_child(UIStyle.margin(8, 6, 8, 6)); get_child(0).add_child(col)
	var row = UIStyle.hbox(4); col.add_child(row)
	for t in TABS:
		var b = UIStyle.button(t[1], "", func(): show_tab(t[0]), "ProjectTab"); b.name = "Tab_" + t[1]
		b.custom_minimum_size.y = 26; b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.focus_mode = Control.FOCUS_NONE
		row.add_child(b); _tab_buttons[t[0]] = b
	var hide_button = UIStyle.button("▾", "Hide the library (Ctrl+L brings it back)", close, "FlatButton"); hide_button.name = "HideLibrary"
	hide_button.custom_minimum_size = Vector2(26, 26); hide_button.focus_mode = Control.FOCUS_NONE; row.add_child(hide_button)
	items = CreativeMenu.new(ui, ui.preview, true); items.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(items); _pages["items"] = items
	# Assets — та же панель, что раньше была вкладкой справа
	var assets: AssetsPanel = ui.assets_panel
	if assets.get_parent(): assets.get_parent().remove_child(assets)
	assets.size_flags_vertical = Control.SIZE_EXPAND_FILL; assets.custom_minimum_size.x = 0
	assets.theme_type_variation = ""
	col.add_child(assets); _pages["assets"] = assets
	custom_minimum_size.y = 180

func show_tab(t: String) -> void:
	tab = t if _pages.has(t) else "items"
	for key in _pages:
		_pages[key].visible = key == tab
		_tab_buttons[key].theme_type_variation = "ProjectTabSelected" if key == tab else "ProjectTab"
	if is_visible_in_tree():
		if tab == "items": items.refresh()
		else: ui.assets_panel.refresh()
	if ui.user_settings.library_tab != tab: ui.user_settings.library_tab = tab; ui.user_settings.save_settings()

# Показать (на вкладке t; "" — на той, что была)
func open(t := "") -> void:
	visible = true
	show_tab(t if t != "" else ui.user_settings.library_tab)
	_remember(true)

func toggle(t := "") -> void:
	if visible and (t == "" or t == tab): close()
	else: open(t)

func close() -> void:
	visible = false
	_remember(false)

func _remember(open_now: bool) -> void:
	if ui.shelf and ui.shelf.library_button: ui.shelf.library_button.set_pressed_no_signal(open_now)
	if ui.user_settings.library_open != open_now: ui.user_settings.library_open = open_now; ui.user_settings.save_settings()

# Другой проект, новый предмет или файл — список «This project» и Assets обновляются сами (раз в полсекунды)
var _check := 0.0
func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0 or not is_visible_in_tree() or ui.current_project == null: return
	_check = 0.5
	var key = "%s|%d|%d|%d" % [tab, ui.current_project.get_instance_id(), ui.current_project.items.size(), ui.current_project.assets.size()]
	if key == _seen: return
	_seen = key
	if tab == "items": items.refresh()
	else: ui.assets_panel.refresh()

# Файлы с компьютера бросили сюда — в Assets
func has_point(screen_pos: Vector2) -> bool:
	return is_visible_in_tree() and get_global_rect().has_point(screen_pos)
