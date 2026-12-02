# ExportModWindow.gd
# Окно Export Mod: куда (папка мода), что будет записано, что будет удалено, резервная копия старого
# и оставить ли то, чего редактор не делает (переводы Texts…). Ничего не меняется, пока не нажата кнопка Export
class_name ExportModWindow
extends PickerWindow

var ui
var _folder: LineEdit
var _summary: Label
var _backup: CheckBox
var _keep: CheckBox
var _export: Button
var _plan := {}
var _checks: VBoxContainer
var after_export := Callable()     # Test in Game: что сделать после удачного экспорта (вместо окна с итогом)

func _init(p_ui):
	ui = p_ui
	_init_window("Export Mod", Vector2i(640, 560))
	var col = UIStyle.vbox(12); set_content(col)
	var intro = UIStyle.label("Builds the mod folder from this project: item XML files sorted by category, the textures and sounds from Assets, and filelist.xml. Everything that's in the folder now is replaced.", 13, UIStyle.TEXT_2)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(intro)
	var row = UIStyle.hbox(6); col.add_child(row)
	row.add_child(UIStyle.label("Mod folder", 13))
	_folder = UIStyle.line_edit(_default_folder(), "LocalMods/MyMod"); _folder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_folder.text_changed.connect(func(_t): _refresh()); _folder.name = "ModFolder"; row.add_child(_folder)
	row.add_child(UIStyle.button("Choose…", "", _choose_folder))
	# Как мод называется в игре (в списке модов) и его версия — пишутся в filelist.xml
	var name_row = UIStyle.hbox(6); col.add_child(name_row)
	name_row.add_child(UIStyle.label("Name in the game", 13))
	_name = UIStyle.line_edit(current_package_name(ui.current_project), "My Mod", func(t):
		ui.current_project.package_name = t.strip_edges(); ui._mark_unsaved(); _refresh())
	_name.name = "ModName"; _name.tooltip_text = "The name players see in the game's mod list (name in filelist.xml)"; name_row.add_child(_name)
	name_row.add_child(UIStyle.label("Version", 13))
	_version = UIStyle.line_edit(current_mod_version(ui.current_project), "1.0.0", func(t):
		ui.current_project.mod_version = t.strip_edges(); ui._mark_unsaved(); _refresh())
	_version.name = "ModVersion"; _version.custom_minimum_size.x = 90; _version.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	name_row.add_child(_version)
	# Проверки: ошибки, предупреждения и заметки — по каждой можно перейти к месту
	var checks_card = UIStyle.panel("Card"); col.add_child(checks_card)
	var checks_scroll = ScrollContainer.new(); checks_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	checks_scroll.custom_minimum_size.y = 120; checks_card.add_child(checks_scroll)
	_checks = UIStyle.vbox(4); _checks.size_flags_horizontal = Control.SIZE_EXPAND_FILL; checks_scroll.add_child(_checks)
	_fill_checks()
	var card = UIStyle.panel("Card"); card.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(card)
	var scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; card.add_child(scroll)
	_summary = UIStyle.label("", 12, UIStyle.TEXT); _summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_summary)
	_backup = CheckBox.new(); _backup.text = "Back up the old folder first"; _backup.button_pressed = true; col.add_child(_backup)
	_keep = CheckBox.new(); _keep.text = "Keep what the editor doesn't make (translations in Texts and other files listed in the old filelist.xml)"
	_keep.button_pressed = true; _keep.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _keep.toggled.connect(func(_on): _refresh()); col.add_child(_keep)
	var buttons = UIStyle.hbox(8); buttons.alignment = BoxContainer.ALIGNMENT_END; col.add_child(buttons)
	buttons.add_child(UIStyle.button("Cancel", "", close))
	_export = UIStyle.button("Export Mod", "Replace the folder's contents with this project", _do_export, "PrimaryButton"); _export.name = "ExportButton"
	buttons.add_child(_export)
	if last_checks.any(func(f): return f.level == "error"): _export.text = "Export anyway"
	_refresh()

func _fill_checks() -> void:
	for c in _checks.get_children(): c.queue_free()
	var found = ModValidator.check(ui, ui.current_project)
	var errors = found.filter(func(f): return f.level == "error").size()
	var warns = found.filter(func(f): return f.level == "warn").size()
	var head = UIStyle.label("Checks: " + ("everything looks fine" if found.is_empty() else "%d problem%s, %d warning%s, %d note%s" % [errors, "" if errors == 1 else "s", warns, "" if warns == 1 else "s", found.size() - errors - warns, "" if found.size() - errors - warns == 1 else "s"]),
		13, UIStyle.DANGER if errors > 0 else (UIStyle.WARN if warns > 0 else UIStyle.ACCENT))
	head.add_theme_font_override("font", UIStyle.bold_font()); _checks.add_child(head)
	for f in found:
		var row = UIStyle.hbox(8); _checks.add_child(row)
		var mark = {"error": ["✕", UIStyle.DANGER], "warn": ["!", UIStyle.WARN], "info": ["i", UIStyle.MUTED]}[f.level]
		var dot = UIStyle.label(mark[0], 12, mark[1]); dot.custom_minimum_size.x = 14; row.add_child(dot)
		var text = UIStyle.label(f.text, 12, UIStyle.TEXT if f.level != "info" else UIStyle.TEXT_2)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(text)
		if f.item != null:
			var go = UIStyle.button("Go there", "", func(): close(); ui.go_to(f.item, f.page, f.comp), "AccentLink")
			go.add_theme_font_size_override("font_size", 12); row.add_child(go)
	if _export: _export.text = "Export anyway" if errors > 0 else "Export Mod"
	ExportModWindow.last_checks = found

static var last_checks: Array = []

var _name: LineEdit
var _version: LineEdit

# Имя мода сейчас: заданное в проекте, иначе из filelist.xml папки мода, иначе имя папки или проекта
static func current_package_name(project: ProjectData) -> String:
	if project.package_name != "": return project.package_name
	if project.mod_folder != "":
		var old = ModExporter.read_filelist(project.mod_folder.path_join("filelist.xml"))
		if old.package.has("name"): return str(old.package.name)
	return project.mod_name if project.mod_name != "" else project.project_name

static func current_mod_version(project: ProjectData) -> String:
	if project.mod_version != "": return project.mod_version
	if project.mod_folder != "":
		var old = ModExporter.read_filelist(project.mod_folder.path_join("filelist.xml"))
		if old.package.has("modversion"): return str(old.package.modversion)
	return "1.0.0"

func _default_folder() -> String:
	var project: ProjectData = ui.current_project
	if project.mod_folder != "": return project.mod_folder
	var base = ui.game_folder().path_join("LocalMods") if ui.game_folder() != "" else ""
	return base.path_join((project.project_name if project.project_name != "" else "MyMod").validate_filename()) if base != "" else ""

func _refresh() -> void:
	_plan = ModExporter.plan(ui.current_project, _folder.text.strip_edges().replace("\\", "/"), ui.game_folder())
	if not _plan.ok:
		_summary.text = _plan.error; _summary.add_theme_color_override("font_color", UIStyle.WARN); _export.disabled = true; return
	_summary.remove_theme_color_override("font_color"); _export.disabled = false
	var lines = ["Will write:", "  filelist.xml"]
	for rel in _plan.xml: lines.append("  %s — %d item%s" % [rel, _plan.xml[rel].size(), "" if _plan.xml[rel].size() == 1 else "s"])
	var by_folder = {}
	for asset in _plan.assets:
		var top = asset.export_path().get_base_dir()
		by_folder[top] = by_folder.get(top, 0) + 1
	for top in by_folder: lines.append("  %s/ — %d file%s" % [top, by_folder[top], "" if by_folder[top] == 1 else "s"])
	for rel in _plan.get("texts", {}): lines.append("  %s — %s texts" % [rel, _plan.texts[rel]])
	if not _plan.missing.is_empty(): lines.append("\nMissing (not copied): " + ", ".join(_plan.missing))
	var kept = _plan.keep.map(func(e): return str(e[1]).trim_prefix("%ModDir%/")) if _keep.button_pressed else []
	var removed = _plan.remove.filter(func(r): return r not in kept)
	lines.append("")
	if removed.is_empty(): lines.append("Nothing is in the folder yet.")
	else:
		lines.append("Will remove %d file%s now in the folder:" % [removed.size(), "" if removed.size() == 1 else "s"])
		for r in removed.slice(0, 12): lines.append("  " + r)
		if removed.size() > 12: lines.append("  …and %d more" % (removed.size() - 12))
	if not kept.is_empty(): lines.append("\nWill keep: " + ", ".join(kept))
	_summary.text = "\n".join(lines)

func _choose_folder() -> void:
	var dialog = FileDialog.new(); dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.title = "Mod folder"
	if _folder.text != "" and DirAccess.dir_exists_absolute(_folder.text): dialog.current_dir = _folder.text
	elif ui.game_folder() != "": dialog.current_dir = ui.game_folder().path_join("LocalMods")
	dialog.dir_selected.connect(func(path): _folder.text = path.replace("\\", "/"); _refresh(); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog); dialog.popup_centered(Vector2i(760, 520))

func _do_export() -> void:
	_refresh()
	if not _plan.ok: return
	var result = ModExporter.run(ui.current_project, _plan, _backup.button_pressed, _keep.button_pressed)
	if result.ok:
		var project: ProjectData = ui.current_project
		if project.mod_folder != _plan.folder:
			project.mod_folder = _plan.folder; project.mod_name = _plan.folder.get_file(); ui._mark_unsaved()
		if result.get("repointed", 0) > 0: ui._mark_unsaved()
		ui.refresh_assets()
		ui.toast("Mod exported to %s" % _plan.folder)
	close()
	if result.ok and after_export.is_valid(): after_export.call(); return
	ui._show_message("Export Mod" if result.ok else "Export Failed", result.message)
