# RecentProjectsDialog.gd
extends Window

signal project_selected(path: String)
signal browse_requested()

@onready var project_grid: GridContainer = %ProjectGrid
@onready var clear_all_btn: Button = %ClearAllBtn
@onready var browse_btn: Button = %BrowseBtn
@onready var close_btn: Button = %CloseBtn

var user_settings: UserSettings

func _ready():
	clear_all_btn.pressed.connect(_on_clear_all)
	browse_btn.pressed.connect(_on_browse)
	close_btn.pressed.connect(queue_free)
	close_requested.connect(queue_free)
	unresizable = false; WindowGrips.add_to(self)
	
	# Если user_settings ещё не установлен, загружаем его
	if not user_settings:
		user_settings = UserSettings.load_settings()
	
	_populate_grid()

func setup(settings: UserSettings):
	user_settings = settings
	_populate_grid()

func _populate_grid():
	# Проверяем, что user_settings существует
	if not user_settings:
		return
	
	# Очищаем существующие элементы
	for child in project_grid.get_children():
		child.queue_free()
	
	# Фильтруем несуществующие проекты
	var valid_projects: Array[String] = []
	for path in user_settings.recent_projects:
		if FileAccess.file_exists(path):
			valid_projects.append(path)
	
	# Обновляем настройки, удаляя несуществующие
	if valid_projects.size() != user_settings.recent_projects.size():
		user_settings.recent_projects = valid_projects
		user_settings.save_settings()
	
	if valid_projects.is_empty():
		var label = Label.new()
		label.text = "No recent projects"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		project_grid.add_child(label)
		return
	
	for path in valid_projects:
		var item = _create_project_item(path)
		project_grid.add_child(item)

func _create_project_item(path: String) -> Control:
	var vbox = VBoxContainer.new()
	vbox.custom_minimum_size = Vector2(180, 140)
	
	# Иконка
	var icon_rect = TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(64, 64)
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	
	var icon_path = path.get_basename() + "_icon.png"
	if FileAccess.file_exists(icon_path):
		var img = Image.load_from_file(icon_path)
		if img:
			icon_rect.texture = ImageTexture.create_from_image(img)
	vbox.add_child(icon_rect)
	
	# Имя проекта
	var name_label = Label.new()
	name_label.text = path.get_file().get_basename()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(name_label)
	
	# Путь
	var path_label = Label.new()
	path_label.text = _shorten_path(path.get_base_dir(), 40)
	path_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	path_label.add_theme_font_size_override("font_size", 10)
	path_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	path_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(path_label)
	
	# Кнопка открытия
	var open_btn = Button.new()
	open_btn.text = "Open"
	open_btn.pressed.connect(func():
		project_selected.emit(path)
		queue_free()
	)
	vbox.add_child(open_btn)
	
	# Кнопка удаления
	var remove_btn = Button.new()
	remove_btn.text = "Remove from list"
	remove_btn.flat = true
	remove_btn.pressed.connect(func():
		if user_settings:
			user_settings.remove_recent_project(path)
		_populate_grid()
	)
	vbox.add_child(remove_btn)
	
	return vbox

func _shorten_path(path: String, max_length: int) -> String:
	if path.length() <= max_length:
		return path
	var parts = path.split("/")
	var result = ""
	for i in range(parts.size() - 1, -1, -1):
		var part = parts[i]
		if result.length() + part.length() + 4 <= max_length:
			result = part + "/" + result
		else:
			result = ".../" + result
			break
	return result

func _on_clear_all():
	if user_settings:
		user_settings.recent_projects.clear()
		user_settings.save_settings()
	_populate_grid()

func _on_browse():
	browse_requested.emit()
	queue_free()
