# UserSettings.gd
extends Node
class_name UserSettings

const SETTINGS_PATH = "user://settings.cfg"
const MAX_RECENT_PROJECTS = 20  # Без ограничений, но для производительности

var barotrauma_path: String = ""
var projects_path: String = ""
var last_export_path: String = ""
var last_import_path: String = ""
var recent_projects: Array[String] = []   # ← явно инициализируем пустым массивом
# В user_settings.gd добавить:
var last_import_mode: int = 0  # 0 = все, 1 = выбранные
var last_import_replace: bool = false
var volume: float = 0.25                 # громкость всего приложения (0..1)
var game_look: bool = false              # кнопки и рамки текстурами игры (по желанию; по умолчанию — свой вид)
var ui_scale: float = 1.0                # размер интерфейса
var custom_frame: bool = true            # своя рамка окна (без системной)
var reopen_projects: bool = true         # открыть проекты, что были открыты при выходе
var open_projects: Array[String] = []    # какие проекты были открыты при выходе
var sandbox_sounds: bool = true          # звук в песочнице включён сразу
var explain_settings: bool = true        # строка «что это значит» под каждой настройкой
var show_xml_names: bool = false         # имя атрибута XML под названием настройки
var ui_sounds: bool = true               # щелчки интерфейса — звуки игры
var menu_music: bool = true              # музыка главного меню игры на главном экране
var ambient_sounds: bool = true          # тихий гул и скрипы подлодки в песочнице и на главном экране
var sharp_corners: bool = true           # острые углы у кнопок и карточек
var animations: bool = true              # плавные переходы
var assets_panel: bool = false           # справа открыта вкладка Assets (а не список предметов)
var pinned_settings: Dictionary = {}     # элемент (rangedweapon) → [настройки], всегда сверху формы
var theme_name: String = "Engine room"
var design_version: int = 2              # 2 — вид «Engine room»: при первом запуске на нём тема и вид меняются один раз
var library_tab: String = "items"        # Library (справа под списком предметов): открытая вкладка
var library_open: bool = true            # Library показана
var library_split: int = 0               # где граница между списком предметов и Library (0 — по умолчанию)
var xml_rect: Rect2i = Rect2i()          # окно Preview XML     # цветовая тема интерфейса (UIStyle.THEMES)
var export_on_save: bool = false         # после «Test in game» — сохранять проект = обновлять мод
var tour_done: bool = false              # знакомство с редактором уже показано

static func load_settings() -> UserSettings:
	var settings = UserSettings.new()
	var config = ConfigFile.new()
	var err = config.load(SETTINGS_PATH)
	if err == OK:
		settings.barotrauma_path = config.get_value("paths", "barotrauma_path", "")
		settings.projects_path = config.get_value("paths", "projects_path", "")
		settings.last_export_path = config.get_value("paths", "last_export_path", "")
		settings.last_import_path = config.get_value("paths", "last_import_path", "")
		settings.volume = clampf(float(config.get_value("audio", "volume", 0.25)), 0.0, 1.0)
		settings.sandbox_sounds = bool(config.get_value("audio", "sandbox_sounds", true))
		settings.game_look = bool(config.get_value("interface", "game_look", true))
		settings.ui_scale = clampf(float(config.get_value("interface", "ui_scale", 1.0)), 0.5, 2.0)
		settings.custom_frame = bool(config.get_value("interface", "custom_frame", true))
		settings.explain_settings = bool(config.get_value("interface", "explain_settings", true))
		settings.show_xml_names = bool(config.get_value("interface", "show_xml_names", false))
		settings.animations = bool(config.get_value("interface", "animations", true))
		settings.sharp_corners = bool(config.get_value("interface", "sharp_corners", true))
		settings.assets_panel = bool(config.get_value("interface", "assets_panel", false))
		settings.ui_sounds = bool(config.get_value("audio", "ui_sounds", true))
		settings.menu_music = bool(config.get_value("audio", "menu_music", true))
		settings.ambient_sounds = bool(config.get_value("audio", "ambient_sounds", true))
		settings.reopen_projects = bool(config.get_value("start", "reopen_projects", true))
		settings.export_on_save = bool(config.get_value("start", "export_on_save", false))
		settings.tour_done = bool(config.get_value("start", "tour_done", false))
		var pins = config.get_value("interface", "pinned_settings", {})
		if pins is Dictionary: settings.pinned_settings = pins
		settings.theme_name = str(config.get_value("interface", "theme", "Engine room"))
		settings.library_tab = str(config.get_value("interface", "library_tab", "items"))
		settings.library_open = bool(config.get_value("interface", "library_open", true))
		# Переход на новый вид: один раз тема «Engine room» и свой вид кнопок; дальше — как выберет человек
		if int(config.get_value("interface", "design_version", 1)) < 2:
			settings.theme_name = "Engine room"; settings.game_look = false; settings.library_open = false
		settings.library_split = int(config.get_value("interface", "library_split", 0))
		if int(config.get_value("interface", "design_version", 1)) < 2: settings.library_split = 0
		var xr = config.get_value("interface", "xml_rect", Rect2i())
		if xr is Rect2i: settings.xml_rect = xr
		var raw_open = config.get_value("start", "open_projects", [])
		if raw_open is Array:
			for item in raw_open:
				if item is String: settings.open_projects.append(item)
		
		# Явное преобразование массива
		var raw_recent = config.get_value("paths", "recent_projects", [])
		settings.recent_projects.clear()
		if raw_recent is Array:
			for item in raw_recent:
				if item is String:
					settings.recent_projects.append(item)
	
	return settings

func save_settings():
	var config = ConfigFile.new()
	config.set_value("paths", "barotrauma_path", barotrauma_path)
	config.set_value("paths", "projects_path", projects_path)
	config.set_value("paths", "last_export_path", last_export_path)
	config.set_value("paths", "last_import_path", last_import_path)
	config.set_value("paths", "recent_projects", recent_projects)
	config.set_value("audio", "volume", volume)
	config.set_value("audio", "sandbox_sounds", sandbox_sounds)
	config.set_value("interface", "game_look", game_look)
	config.set_value("interface", "ui_scale", ui_scale)
	config.set_value("interface", "custom_frame", custom_frame)
	config.set_value("interface", "explain_settings", explain_settings)
	config.set_value("interface", "show_xml_names", show_xml_names)
	config.set_value("interface", "animations", animations)
	config.set_value("interface", "sharp_corners", sharp_corners)
	config.set_value("interface", "assets_panel", assets_panel)
	config.set_value("interface", "pinned_settings", pinned_settings)
	config.set_value("interface", "theme", theme_name)
	config.set_value("interface", "design_version", design_version)
	config.set_value("interface", "library_tab", library_tab)
	config.set_value("interface", "library_open", library_open)
	config.set_value("interface", "library_split", library_split)
	config.set_value("interface", "xml_rect", xml_rect)
	config.set_value("audio", "ui_sounds", ui_sounds)
	config.set_value("audio", "menu_music", menu_music)
	config.set_value("audio", "ambient_sounds", ambient_sounds)
	config.set_value("start", "reopen_projects", reopen_projects)
	config.set_value("start", "export_on_save", export_on_save)
	config.set_value("start", "tour_done", tour_done)
	config.set_value("start", "open_projects", open_projects)
	config.save(SETTINGS_PATH)

func add_recent_project(path: String):
	# Удаляем, если уже есть (переместим в начало)
	recent_projects.erase(path)
	recent_projects.push_front(path)
	# Ограничиваем размер
	while recent_projects.size() > MAX_RECENT_PROJECTS:
		recent_projects.pop_back()
	save_settings()

func remove_recent_project(path: String):
	recent_projects.erase(path)
	save_settings()

func clear_missing_recent_projects():
	var valid_projects: Array[String] = []
	for path in recent_projects:
		if FileAccess.file_exists(path):
			valid_projects.append(path)
	recent_projects = valid_projects
	save_settings()

# Папка игры подходит, если в ней есть Content/ContentPackages/Vanilla.xml
static func is_game_folder(path: String) -> bool:
	return path != "" and FileAccess.file_exists(path.path_join("Content/ContentPackages/Vanilla.xml"))

# Найти Barotrauma в библиотеках Steam: стандартные места и libraryfolders.vdf; "" — не нашли
static func detect_game_folder() -> String:
	var libraries: Array[String] = []
	for drive in ["C", "D", "E", "F", "G", "H", "X"]:
		for base in ["%s:/Program Files (x86)/Steam", "%s:/Program Files/Steam", "%s:/Steam", "%s:/SteamLibrary", "%s:/Games/Steam", "%s:/Games/SteamLibrary"]:
			libraries.append(base % drive)
	for vdf in ["C:/Program Files (x86)/Steam/steamapps/libraryfolders.vdf", "C:/Program Files/Steam/steamapps/libraryfolders.vdf"]:
		if not FileAccess.file_exists(vdf): continue
		var text = FileAccess.get_file_as_string(vdf)
		var re = RegEx.create_from_string('"path"\\s*"([^"]+)"')
		for m in re.search_all(text): libraries.push_front(m.get_string(1).replace("\\\\", "/").replace("\\", "/"))
	for library in libraries:
		var path = library.path_join("steamapps/common/Barotrauma")
		if is_game_folder(path): return path
	return ""
