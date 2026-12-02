# TextsWindow.gd
# Названия и описания предметов на других языках (Project → Texts and Translations…): вкладка на язык,
# строка на предмет (значок, ID, название, описание; английское — подсказкой). «+ Language» добавляет язык,
# «Read from the mod» — берёт тексты из Texts/ мода. Всё сразу в проекте; в мод их пишет Export Mod
class_name TextsWindow
extends PickerWindow

var ui
var _language := ""
var _tabs: HBoxContainer
var _list: VBoxContainer
var _add: OptionButton

func _init(p_ui):
	ui = p_ui
	_init_window("Texts and translations", Vector2i(900, 620))
	var col = UIStyle.vbox(10); set_content(col)
	var hint = UIStyle.muted("Names and descriptions players see in each language. Export Mod writes them to the mod's Texts folder, in the same layout your files already use.", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(hint)
	var top = UIStyle.hbox(8); col.add_child(top)
	_tabs = UIStyle.hbox(4); _tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(_tabs)
	_add = OptionButton.new(); _add.name = "AddLanguage"; top.add_child(_add)
	_add.item_selected.connect(func(i):
		if i <= 0: return
		add_language(_add.get_item_text(i)); _add.select(0))
	top.add_child(UIStyle.button("Read from the mod", "Take the texts from the mod folder's Texts files", _import))
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	_list = UIStyle.vbox(6); _list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(_list)
	var texts: Dictionary = ui.current_project.texts
	_language = texts.keys()[0] if not texts.is_empty() else ""
	_refresh()

func add_language(language: String) -> void:
	if not ui.current_project.texts.has(language):
		ui.current_project.texts[language] = ModTexts.new_language(language); ui._mark_unsaved()
		ui.current_project.removed_texts.erase(ui.current_project.texts[language].file)
	_language = language; _refresh()

# Убрать язык: его тексты удаляются из проекта, и Export Mod больше не пишет и не переносит его файл
func remove_language(language: String) -> void:
	var texts: Dictionary = ui.current_project.texts
	if not texts.has(language): return
	var file = texts[language].file
	texts.erase(language)
	if file not in ui.current_project.removed_texts: ui.current_project.removed_texts.append(file)
	ui._mark_unsaved()
	_language = texts.keys()[0] if not texts.is_empty() else ""
	_refresh()
	ui.toast("Removed %s. Export Mod will leave out %s." % [language, file])

func _ask_remove(language: String) -> void:
	var dialog = ConfirmationDialog.new(); dialog.title = "Remove %s" % language
	var count = ui.current_project.texts[language].items.size()
	dialog.dialog_text = "Remove %s from this project? Its %d translated name%s and description%s are deleted, and Export Mod will leave out %s." % [
		language, count, "" if count == 1 else "s", "" if count == 1 else "s", ui.current_project.texts[language].file]
	dialog.ok_button_text = "Remove %s" % language
	dialog.confirmed.connect(func(): remove_language(language); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog); dialog.popup_centered()

func _import() -> void:
	var folder = ui.current_project.mod_folder
	var got = ModTexts.import_from_mod(folder) if folder != "" else {}
	if got.is_empty(): ui.toast("No texts found in the mod folder's filelist.xml."); return
	for language in got: ui.current_project.texts[language] = got[language]
	ui._mark_unsaved()
	_language = got.keys()[0]; _refresh()
	ui.toast("Read %d language%s from the mod." % [got.size(), "" if got.size() == 1 else "s"])

func _refresh() -> void:
	for c in _tabs.get_children(): _tabs.remove_child(c); c.queue_free()
	var texts: Dictionary = ui.current_project.texts
	for language in texts:
		var b = UIStyle.button(language, texts[language].file + "\nRight-click to remove", func(): _language = language; _refresh(), "ProjectTabSelected" if language == _language else "ProjectTab")
		b.custom_minimum_size.y = 28; b.name = "Tab_" + language.replace(" ", "_"); _tabs.add_child(b)
		b.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _ask_remove(language))
	_add.clear(); _add.add_item("+ Language")
	for language in ModTexts.LANGUAGES:
		if not texts.has(language): _add.add_item(language)
	for c in _list.get_children(): _list.remove_child(c); c.queue_free()
	if _language == "" or not texts.has(_language):
		_list.add_child(UIStyle.muted("No translations yet. Add a language, or read the texts your mod already has.", 13)); return
	var data: Dictionary = texts[_language]
	var info = UIStyle.hbox(8); _list.add_child(info)
	var where = UIStyle.muted("%s, saved to %s in the %s layout" % [_language, data.file, "game's (infotexts)" if data.format == "infotexts" else "LanguageFiles"], 11)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL; info.add_child(where)
	var remove = UIStyle.button("Remove %s" % _language, "Delete this language from the project", func(): _ask_remove(_language), "AccentLink")
	remove.name = "RemoveLanguage"; info.add_child(remove)
	for item in ui.current_project.items: _list.add_child(_row(item, data))
	var others = data.items.keys().filter(func(id): return not ui.current_project.items.any(func(it): return it.identifier == id))
	if not others.is_empty(): _list.add_child(UIStyle.muted("Also kept for items not in this project: " + ", ".join(others), 11))
	if not data.other.is_empty(): _list.add_child(UIStyle.muted("%d other text line%s are kept as they are." % [data.other.size(), "" if data.other.size() == 1 else "s"], 11))

func _row(item: ItemData, data: Dictionary) -> Control:
	var card = UIStyle.panel("Card")
	var row = UIStyle.hbox(10); card.add_child(row)
	var icon = TextureRect.new(); icon.texture = ui.item_thumbnail(item); icon.custom_minimum_size = Vector2(40, 40)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(icon)
	var col = UIStyle.vbox(4); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(col)
	col.add_child(UIStyle.mono(item.identifier, 11))
	var entry: Dictionary = data.items.get(item.identifier, {"name": "", "description": ""})
	var english_desc = str(item.get_general_component().attributes.get("description", ""))
	var name = UIStyle.line_edit(entry.name, item.item_name if item.item_name != "" else "Name", func(t): _set_text(data, item.identifier, "name", t))
	name.name = "Name_" + item.identifier; col.add_child(name)
	var desc = UIStyle.line_edit(entry.description, english_desc if english_desc != "" else "Description", func(t): _set_text(data, item.identifier, "description", t))
	col.add_child(desc)
	return card

func _set_text(data: Dictionary, id: String, key: String, text: String) -> void:
	if not data.items.has(id): data.items[id] = {"name": "", "description": ""}
	data.items[id][key] = text
	ui._mark_unsaved()
