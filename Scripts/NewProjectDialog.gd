# NewProjectDialog.gd
extends Window

signal project_created(project_data: ProjectData)

@onready var project_path_line: LineEdit = %ProjectPathLine
@onready var game_folder_line: LineEdit = %GameFolderLine
@onready var mods_folder_line: LineEdit = %ModsFolderLine
@onready var mod_select: OptionButton = %ModSelectOption
@onready var project_name_line: LineEdit = %ProjectNameLine

var file_dialog: FileDialog

func _ready():
	%BrowseProjectBtn.pressed.connect(_on_browse_project)
	%BrowseGameBtn.pressed.connect(_on_browse_game)
	%BrowseModsBtn.pressed.connect(_on_browse_mods)
	%NewModBtn.pressed.connect(_on_new_mod)
	%CreateBtn.pressed.connect(_on_create)
	%CancelBtn.pressed.connect(queue_free)
	close_requested.connect(queue_free)
	unresizable = false; WindowGrips.add_to(self)
	mods_folder_line.text_changed.connect(_update_mod_list)

# Папка игры — общая (Options): здесь её не спрашиваем, только подставляем; папка модов — LocalMods игры
func setup(game_path: String) -> void:
	game_folder_line.text = game_path
	var row = game_folder_line.get_parent()
	row.visible = false
	row.get_parent().get_child(row.get_index() - 1).visible = false   # подпись в сетке
	if mods_folder_line.text == "" and game_path != "":
		var local_mods = game_path.path_join("LocalMods")
		mods_folder_line.text = local_mods if DirAccess.dir_exists_absolute(local_mods) else game_path.path_join("Mods")
		_update_mod_list()

func _on_browse_project():
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.add_filter("*.tres", "Project Data")
	file_dialog.file_selected.connect(func(path):
		project_path_line.text = path
		file_dialog.queue_free()
	)
	file_dialog.canceled.connect(file_dialog.queue_free)
	add_child(file_dialog)
	file_dialog.popup_centered()

func _on_browse_game():
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.dir_selected.connect(func(path):
		game_folder_line.text = path
		var local_mods = path.path_join("LocalMods")
		if DirAccess.dir_exists_absolute(local_mods):
			mods_folder_line.text = local_mods
		else:
			var mods = path.path_join("Mods")
			if DirAccess.dir_exists_absolute(mods):
				mods_folder_line.text = mods
		_update_mod_list()
		file_dialog.queue_free()
	)
	file_dialog.canceled.connect(file_dialog.queue_free)
	add_child(file_dialog)
	file_dialog.popup_centered()

func _on_browse_mods():
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.dir_selected.connect(func(path):
		mods_folder_line.text = path
		_update_mod_list()
		file_dialog.queue_free()
	)
	file_dialog.canceled.connect(file_dialog.queue_free)
	add_child(file_dialog)
	file_dialog.popup_centered()

func _update_mod_list(_text: String = ""):
	mod_select.clear()
	var mods_path = mods_folder_line.text
	if mods_path.is_empty() or not DirAccess.dir_exists_absolute(mods_path):
		return
	
	var dir = DirAccess.open(mods_path)
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if dir.current_is_dir() and not file_name.begins_with("."):
				mod_select.add_item(file_name)
			file_name = dir.get_next()
		dir.list_dir_end()

func _on_new_mod():
	var dialog = AcceptDialog.new()
	dialog.title = "New Mod Name"
	dialog.size = Vector2(300, 100)
	add_child(dialog)
	
	var vbox = VBoxContainer.new()
	dialog.add_child(vbox)
	var line = LineEdit.new()
	line.placeholder_text = "Mod folder name"
	vbox.add_child(line)
	
	dialog.confirmed.connect(func():
		var name = line.text.strip_edges()
		if name != "":
			var new_path = mods_folder_line.text.path_join(name)
			if not DirAccess.dir_exists_absolute(new_path):
				DirAccess.make_dir_recursive_absolute(new_path)
			mods_folder_line.text = mods_folder_line.text
			_update_mod_list()
			for i in mod_select.item_count:
				if mod_select.get_item_text(i) == name:
					mod_select.select(i)
					break
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _on_create():
	var data = ProjectData.new()
	data.project_path = project_path_line.text
	data.game_folder = game_folder_line.text
	data.mods_folder = mods_folder_line.text
	if mod_select.selected >= 0:
		data.mod_name = mod_select.get_item_text(mod_select.selected)
		data.mod_folder = mods_folder_line.text.path_join(data.mod_name)
	data.project_name = project_name_line.text
	
	if not data.project_path.is_empty():
		ResourceSaver.save(data, data.project_path)
	
	project_created.emit(data)
	queue_free()
