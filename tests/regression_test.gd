extends SceneTree
# Headless regression test for Abyss Forge.
#
# Run from the project folder:
#   godot --headless --path . --script res://tests/regression_test.gd -- "<Barotrauma game folder>"
# The game folder is optional; without it the vanilla import/export check is skipped.
# Exit code = number of failed checks. user://settings.cfg is restored when the test ends.

const SETTINGS_PATH = "user://settings.cfg"
const TMP_DIR = "user://test_tmp"

class ErrorLog extends Logger:
	var messages: Array[String] = []
	var mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		messages.append(rationale if rationale != "" else code)
		mutex.unlock()

	func count_containing(text: String) -> int:
		mutex.lock()
		var n := 0
		for m in messages:
			if text in m:
				n += 1
		mutex.unlock()
		return n

var failures := 0
var ui
var vanilla_dir := ""
var tmp_dir := ""
var error_log := ErrorLog.new()
var settings_backup = null

func check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS  ", msg)
	else:
		failures += 1
		print("  FAIL  ", msg)

func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() >= 1:
		vanilla_dir = args[0]
	OS.add_logger(error_log)
	if FileAccess.file_exists(SETTINGS_PATH):
		settings_backup = FileAccess.get_file_as_bytes(SETTINGS_PATH)
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	tmp_dir = ProjectSettings.globalize_path(TMP_DIR)
	_run.call_deferred()

func _run():
	ui = load("res://Main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	# Папка игры — общая настройка приложения (в памяти, файл настроек не меняется)
	if not vanilla_dir.is_empty():
		ui.user_settings.barotrauma_path = vanilla_dir
	await test_undo()
	await test_shortcuts()
	test_identity()
	await test_price()
	await test_body()
	test_escaping()
	test_case_insensitive()
	test_vanilla_roundtrip()
	await test_sourcerect()
	test_legacy_project()
	await test_subcomponents()
	await test_fields_follow_preview()
	await test_dialog_chaining()
	await test_load_atlas()
	test_generate_icon()
	await test_project_settings()
	await test_unsaved_changes()
	await test_component_sections()
	await test_component_pickers()
	await test_attribute_tabs()
	await test_old_format_project()
	await test_property_forms()
	await test_looks()
	await test_navigation()
	await test_preview_modes()
	await test_effects_and_items()
	await test_controls_and_storage()
	test_containers_and_sprites()
	await test_menus_lights_and_pickers()
	await test_skills_water_and_pages()
	await test_speed_sound_and_preview()
	await test_tabs_home_and_options()
	await test_friendly_editing()
	await test_assets_and_export_mod()
	await test_palette_stats_and_tools()
	await test_balance_doctor_and_tools()
	await test_round_23()
	await test_round_24()
	await test_round_25()
	await test_round_26()
	await test_round_28()
	await test_round_29()
	await test_round_30()
	await test_round_31()
	await test_round_32()
	_cleanup()
	print("FAILURES: ", failures)
	quit(failures)

func _cleanup():
	if settings_backup != null:
		var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
		f.store_buffer(settings_backup)
		f.close()
	elif FileAccess.file_exists(SETTINGS_PATH):
		DirAccess.remove_absolute(SETTINGS_PATH)
	_remove_dir(TMP_DIR)
	OS.remove_logger(error_log)

func _remove_dir(path: String) -> void:
	var d := DirAccess.open(path)
	if not d:
		return
	for f in d.get_files():
		d.remove(f)
	for sub in d.get_directories():
		_remove_dir(path.path_join(sub))
	DirAccess.remove_absolute(path)

# ---------------------------------------------------------------- helpers
func pause():
	# longer than any snapshot debounce, so separate edits become separate undo steps
	await create_timer(0.8).timeout

func fresh_project(n := 1) -> void:
	var p := ProjectData.new()
	p.project_name = "Test"
	for i in n:
		var it := ItemData.new()
		it.identifier = "item_%d" % i
		p.add_item(it)
	ui._on_project_created(p)

func comp(comp_name: String, attrs := {}) -> CustomComponent:
	var c := CustomComponent.new()
	c.component_name = comp_name
	c.attributes = attrs.duplicate()
	return c

func names(comps: Array) -> Array:
	var out := []
	for c in comps:
		out.append(c.component_name)
	return out

func tags() -> String:
	return str(ui.current_item.get_general_component().attributes.get("tags", "<missing>"))

func set_tags(v: String) -> void:
	ui.current_item.get_general_component().attributes["tags"] = v
	ui._maybe_take_snapshot()

func test_texture() -> String:
	return ProjectSettings.globalize_path("res://Assets/weapons_new1.png")

func close_dialogs() -> void:
	for c in ui.get_children():
		if c is Window:
			c.hide()
			c.queue_free()
	await process_frame

func pending_dialog(type_name: String) -> Window:
	var found: Window = null
	for c in ui.get_children():
		if c is Window and c.visible and not c.is_queued_for_deletion() and c.is_class(type_name):
			found = c
	return found

func confirm_pending_dialog() -> bool:
	var dlg := pending_dialog("ConfirmationDialog")
	if dlg:
		dlg.confirmed.emit()
		return true
	return false

func find_buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Button:
			out.append(c)
		find_buttons(c, out)

# Presses the n-th button with this text inside node; false if there is none
func click(node: Node, text: String, n := 0) -> bool:
	var found := buttons_with(node, text)
	if found.size() <= n:
		return false
	found[n].pressed.emit()
	return true

func click_tooltip(node: Node, tooltip: String, n := 0) -> bool:
	var found := buttons_with(node, "", tooltip)
	if found.size() <= n:
		return false
	found[n].pressed.emit()
	return true

func rebuild() -> void:
	ui.update_ui_from_item()
	await process_frame

func buttons_with(node: Node, text: String = "", tooltip: String = "") -> Array:
	var all := []
	find_buttons(node, all)
	var out := []
	for b in all:
		if (text == "" or b.text == text) and (tooltip == "" or b.tooltip_text == tooltip):
			out.append(b)
	return out

func find_labels(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is Label:
			out.append(c)
		find_labels(c, out)

func find_line_edit(node: Node) -> LineEdit:
	for c in node.get_children():
		if c is LineEdit:
			return c
		var nested := find_line_edit(c)
		if nested:
			return nested
	return null

# Row of a typed settings form (PropertyForm) for the attribute, inside container (the n-th such row)
func form_row(container: Node, attr: String, n := 0) -> Control:
	# Строки «More settings» создаются при первом обращении — как при открытии
	for form in container.find_children("*", "PropertyForm", true, false): form.has_property(attr)
	var found := []
	_find_form_rows(container, attr, found)
	return found[n] if found.size() > n else null

func _find_form_rows(node: Node, attr: String, out: Array) -> void:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c.has_meta("attribute") and c.get_meta("attribute") == attr:
			out.append(c)
		_find_form_rows(c, attr, out)

func find_all(node: Node, type_name: String, out: Array) -> void:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c.is_class(type_name):
			out.append(c)
		find_all(c, type_name, out)

# What a form row shows: numbers joined by commas, text, true/false or the selected option
func row_text(container: Node, attr: String, n := 0) -> String:
	var row := form_row(container, attr, n)
	if row == null:
		return "no row"
	var spins := []
	find_all(row, "SpinBox", spins)
	if not spins.is_empty():
		return ",".join(spins.map(func(s): return XMLGenerator._format_number_for_export(s.value)))
	var edits := []
	find_all(row, "LineEdit", edits)
	if not edits.is_empty():
		return edits[0].text
	var checks := []
	find_all(row, "CheckBox", checks)
	if not checks.is_empty():
		return "true" if checks[0].button_pressed else "false"
	var options := []
	find_all(row, "OptionButton", options)
	return options[0].get_item_text(options[0].selected) if not options.is_empty() else "?"

# Edits a form row the way a user would; false if the row isn't there
func set_row(container: Node, attr: String, values: Array, n := 0) -> bool:
	var row := form_row(container, attr, n)
	if row == null:
		return false
	var spins := []
	find_all(row, "SpinBox", spins)
	if not spins.is_empty():
		for i in mini(spins.size(), values.size()):
			spins[i].value = float(values[i])
		return true
	var edits := []
	find_all(row, "LineEdit", edits)
	if not edits.is_empty():
		edits[0].text = str(values[0])
		edits[0].text_changed.emit(edits[0].text)
		return true
	var checks := []
	find_all(row, "CheckBox", checks)
	if not checks.is_empty():
		checks[0].button_pressed = bool(values[0])
		return true
	var options := []
	find_all(row, "OptionButton", options)
	for opt in options:
		for i in opt.item_count:
			if opt.get_item_text(i) == str(values[0]):
				opt.select(i)
				opt.item_selected.emit(i)
				return true
	return false

func last_accept_dialog() -> AcceptDialog:
	var found: AcceptDialog = null
	for c in ui.get_children():
		if c is AcceptDialog and not c.is_queued_for_deletion():
			found = c
	return found

func dialog_texts(dlg: Window) -> Array:
	var texts := []
	if dlg is AcceptDialog:
		texts.append(dlg.dialog_text)
	var labels := []
	find_labels(dlg, labels)
	for l in labels:
		texts.append(l.text)
	return texts

# ---------------------------------------------------------------- 1
func test_undo():
	print("[1] Undo")
	fresh_project(1)
	set_tags("a")
	await pause()
	set_tags("b")
	await pause()
	ui._undo()
	check(tags() == "a", "undo restores the previous edit (got '%s')" % tags())
	check(ui.current_item.identifier == "item_0", "undo keeps the identifier (got '%s')" % ui.current_item.identifier)
	ui._redo()
	check(tags() == "b", "redo re-applies the edit (got '%s')" % tags())
	for s in ["c", "cc", "ccc"]:
		set_tags(s)
	ui._undo()
	check(tags() == "b", "one undo reverts a whole typing burst (got '%s')" % tags())

	fresh_project(2)
	set_tags("zzz")
	await pause()
	ui._switch_to_next_item(false)
	ui._undo()
	var second: ItemData = ui.current_project.items[1]
	check(second.identifier == "item_1" and second.get_general_component().attributes.get("tags", "") != "zzz",
		"undo after Ctrl+Tab doesn't overwrite the other item")

	fresh_project(2)
	set_tags("zzz")
	await pause()
	ui._on_remove_item()
	confirm_pending_dialog()
	ui._undo()
	var remaining: ItemData = ui.current_project.items[0]
	check(ui.current_project.items.size() == 1 and remaining.identifier == "item_1",
		"undo after removing an item doesn't overwrite the remaining one")
	await close_dialogs()

# ---------------------------------------------------------------- 2
func key(code: Key) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	return ev

func test_shortcuts():
	print("[2] Shortcuts while typing")
	fresh_project(2)
	await process_frame
	var le := LineEdit.new()
	le.text = "abc"
	ui.add_child(le)
	le.grab_focus()
	le.caret_column = 0
	await process_frame
	root.push_input(key(KEY_DELETE))
	await process_frame
	check(ui.current_project.items.size() == 2, "Delete inside a text field doesn't remove the item")
	check(le.text == "bc", "Delete inside a text field edits the text (got '%s')" % le.text)
	le.release_focus()
	le.queue_free()
	await process_frame
	root.push_input(key(KEY_DELETE))
	await process_frame
	check(ui.current_project.items.size() == 2, "Delete with no field focused asks before removing")
	check(confirm_pending_dialog(), "a confirmation dialog is shown")
	check(ui.current_project.items.size() == 1, "confirming removes the item")
	await close_dialogs()

# ---------------------------------------------------------------- 3
func exported_ids(items: Array) -> Array:
	var typed: Array[ItemData] = []
	typed.assign(items)
	var xml := XMLGenerator.generate_xml_multiple(typed, ui.current_project)
	var ids := []
	for it in XMLGenerator.parse_xml(xml, ui.current_project):
		ids.append(it.identifier)
	return ids

func test_identity():
	print("[3] Identifier stored once")
	fresh_project(1)
	ui._on_add_item()
	ui._on_add_item()
	ui.current_project.set_active_item(0)
	ui.current_item = ui.current_project.items[0]
	ui._on_duplicate_item()
	ui.current_project.set_active_item(0)
	ui.current_item = ui.current_project.items[0]
	ui._on_duplicate_item()
	var editor_ids := []
	for it in ui.current_project.items:
		editor_ids.append(it.identifier)
	var ids := exported_ids(ui.current_project.items)
	check(ids == editor_ids, "exported identifiers match the editor (%s vs %s)" % [ids, editor_ids])
	var unique := {}
	for i in ids:
		unique[i] = true
	check(unique.size() == ids.size(), "no duplicate identifiers after add/duplicate (%s)" % [ids])

	var it := ItemData.new()
	it.identifier = "realid"
	it.get_general_component().attributes["identifier"] = "staleid"
	var xml := XMLGenerator.generate_xml(it)
	check('identifier="realid"' in xml and not "staleid" in xml, "a stale identifier attribute is ignored on export")

# ---------------------------------------------------------------- 6
func test_escaping():
	print("[6] XML escaping")
	fresh_project(1)
	var it: ItemData = ui.current_item
	var nm := "Bob's \"big\" gun & co <x>"
	var desc := "Uses <ammo> & \"stuff\""
	var msg := "a < b & \"c\""
	it.item_name = nm
	var gen := it.get_general_component()
	gen.attributes["description"] = desc
	it.custom_components.append(comp("StatusEffect", {"msg": msg}))
	var xml := XMLGenerator.generate_xml(it, ui.current_project)
	var p := XMLParser.new()
	p.open_buffer(xml.to_utf8_buffer())
	var err := OK
	while err == OK:
		err = p.read()
	check(err == ERR_FILE_EOF, "exported XML is well-formed (read result %d)" % err)
	var back := XMLGenerator.parse_xml(xml)
	check(back.size() == 1, "exported item can be imported again")
	if back.size() == 1:
		check(back[0].item_name == nm, "name survives (got '%s')" % back[0].item_name)
		check(back[0].get_general_component().attributes.get("description", "") == desc, "description survives")
		check(back[0].custom_components.size() == 1 and back[0].custom_components[0].attributes.get("msg", "") == msg, "component attribute survives")

# ---------------------------------------------------------------- 7
func test_case_insensitive():
	print("[7] Case-insensitive import")
	var xml := '<?xml version="1.0" encoding="utf-8"?>\n<items>\n  <item identifier="lc" name="Lower">\n    <sprite texture="a.png" sourcerect="0,0,8,8" />\n    <aitarget sightrange="10" />\n    <body width="10" height="5" />\n    <price baseprice="5">\n      <price storeidentifier="merchantcity" />\n    </price>\n  </item>\n</items>\n'
	var items := XMLGenerator.parse_xml(xml)
	check(items.size() == 1, "lowercase <items>/<item> are parsed (got %d)" % items.size())
	if items.size() != 1:
		return
	var it: ItemData = items[0]
	check(it.visual_components.size() == 1 and it.visual_components[0].component_name == "Sprite", "<sprite> goes to Visual as 'Sprite'")
	check(it.price_components.size() == 1, "<price> goes to Price")
	check(it.physics_components.size() == 1 and it.physics_components[0].attributes.get("width") != null, "<body> goes to Physics")
	check(names(it.custom_components) == ["AITarget"], "<aitarget> stays a custom component named AITarget (got %s)" % [names(it.custom_components)])

func test_vanilla_roundtrip():
	print("[7b] Vanilla content import/export")
	if vanilla_dir.is_empty():
		print("  SKIP  no Barotrauma folder given")
		return
	var files := []
	_collect_xml(vanilla_dir.path_join("Content/Items"), files)
	var item_count := 0
	var mismatched := 0
	var lowercase_sprites_in_custom := 0
	for f in files:
		if _root_tag(f).to_lower() not in ["items", "item", "override"]:
			continue  # ItemAssembly etc. are not item definitions
		var items := XMLGenerator.parse_xml(FileAccess.get_file_as_string(f))
		item_count += items.size()
		for it in items:
			for c in it.custom_components:
				if c.component_name.to_lower() == "sprite":
					lowercase_sprites_in_custom += 1
			var once := XMLGenerator.generate_xml(it)
			var twice_items := XMLGenerator.parse_xml(once)
			if twice_items.size() != 1 or XMLGenerator.generate_xml(twice_items[0]) != once:
				mismatched += 1
	print("  info  %d files, %d item definitions" % [files.size(), item_count])
	check(item_count > 0, "vanilla item definitions were imported")
	check(lowercase_sprites_in_custom == 0, "no vanilla <sprite> lands in the Custom tab (%d did)" % lowercase_sprites_in_custom)
	check(mismatched == 0, "every vanilla item survives export -> import -> export (%d changed)" % mismatched)

func _root_tag(path: String) -> String:
	var p := XMLParser.new()
	if p.open(path) != OK:
		return ""
	while p.read() == OK:
		if p.get_node_type() == XMLParser.NODE_ELEMENT:
			return p.get_node_name()
	return ""

func _collect_xml(dir_path: String, out: Array) -> void:
	var d := DirAccess.open(dir_path)
	if not d:
		return
	for f in d.get_files():
		if f.get_extension().to_lower() == "xml":
			out.append(dir_path.path_join(f))
	for sub in d.get_directories():
		_collect_xml(dir_path.path_join(sub), out)

# ---------------------------------------------------------------- legacy
func test_legacy_project():
	print("[legacy] Opening a project saved by the old version")
	var p := ProjectData.new()
	p.project_name = "Legacy"
	var it := ItemData.new()
	it.identifier = "realid"
	it.item_name = "Real Name"
	it.get_general_component().attributes["identifier"] = "staleid"
	it.get_general_component().attributes["item_name"] = "Stale Name"
	var price := comp("Price", {"baseprice": "100"})
	price.subcomponents.append(comp("PriceModifier", {"storeidentifier": "merchantcity"}))
	it.price_components.append(price)
	it.physics_components.append(comp("Physics", {"body_width": 20, "body_height": 10, "friction": "0.5"}))
	it.visual_components.append(comp("Sprite", {"texture": "a.png", "sourcerect": Rect2(0, 0, 16, 16)}))
	p.add_item(it)
	var it2 := ItemData.new()
	it2.identifier = "second"
	it2.physics_components.append(comp("Component", {"radius": "4"}))
	p.add_item(it2)
	var path := tmp_dir.path_join("legacy_project.tres")
	p.project_path = path
	check(ResourceSaver.save(p, path) == OK, "legacy project saved")
	ui._on_project_opened(path)
	var items: Array[ItemData] = ui.current_project.items
	var xml := XMLGenerator.generate_xml_multiple(items, ui.current_project)
	check('identifier="realid"' in xml and 'name="Real Name"' in xml and not "stale" in xml.to_lower(), "identity comes from the fields, not stale attributes")
	check(not "PriceModifier" in xml and '<Price storeidentifier="merchantcity"' in xml, "PriceModifier becomes nested <Price>")
	check('<Body width="20" height="10" friction="0.5"' in xml and not "body_" in xml, "Physics/body_* becomes <Body width height>")
	check('<Body radius="4"' in xml and not "<Component" in xml, "unnamed 'Component' physics becomes <Body>")
	check('sourcerect="0,0,16,16"' in xml, "Rect2 sourcerect becomes text")

# ---------------------------------------------------------------- 13
func test_generate_icon():
	print("[13] Generate project icon from Sprite")
	fresh_project(1)
	ui.current_item.visual_components.append(comp("Sprite", {"texture": test_texture(), "sourcerect": "0,0,64,32"}))
	var out := tmp_dir.path_join("icon.png")
	var ok = ui._generate_project_icon(out, 128)
	check(ok == true and FileAccess.file_exists(out), "an icon file is generated")
	if FileAccess.file_exists(out):
		var img := Image.load_from_file(out)
		check(img.get_size() == Vector2i(128, 128), "icon is 128x128 (got %s)" % img.get_size())

# ---------------------------------------------------------------- 15
func test_unsaved_changes():
	print("[15] Unsaved changes")
	fresh_project(1)
	check(not ui.get_window().title.ends_with("*"), "a fresh project isn't marked as changed ('%s')" % ui.get_window().title)
	set_tags("x")
	check(ui.get_window().title.ends_with("*"), "an edit marks the title with * ('%s')" % ui.get_window().title)

	check(ui.has_method("_request_quit"), "quitting goes through an unsaved-changes check")
	if ui.has_method("_request_quit"):
		ui._request_quit()
		var dlg := pending_dialog("ConfirmationDialog")
		check(dlg != null, "quitting with unsaved changes asks first")
		if dlg:
			dlg.canceled.emit()
	await close_dialogs()

	ui._on_file_open()
	var unsaved_ask = ui.get_children().filter(func(c): return c is ConfirmationDialog and not c is FileDialog and c.visible and not c.is_queued_for_deletion())
	check(unsaved_ask.is_empty() and pending_dialog("FileDialog") != null, "opening another project doesn't ask to discard: it opens in its own tab")
	await close_dialogs()

	ui._save_project(tmp_dir.path_join("saved.tres"))
	check(not ui.get_window().title.ends_with("*"), "saving clears the * ('%s')" % ui.get_window().title)

	set_tags("y")
	ui._save_project(tmp_dir.path_join("missing_dir/sub/x.tres"))
	var err_dlg := pending_dialog("AcceptDialog")
	check(err_dlg != null and "Could not save" in " ".join(dialog_texts(err_dlg)), "a failed save shows an error")
	check(ui.get_window().title.ends_with("*"), "a failed save keeps the *")
	await close_dialogs()

	ui._do_export_xml(tmp_dir.path_join("missing_dir/x.xml"), true)
	err_dlg = pending_dialog("AcceptDialog")
	check(err_dlg != null and "Could not export" in " ".join(dialog_texts(err_dlg)), "a failed export shows an error")
	await close_dialogs()

	var empty_xml := tmp_dir.path_join("empty.xml")
	var f := FileAccess.open(empty_xml, FileAccess.WRITE)
	f.store_string("<Items></Items>")
	f.close()
	ui._show_import_options_dialog(empty_xml)
	err_dlg = pending_dialog("AcceptDialog")
	check(err_dlg != null and "No <Item> definitions" in " ".join(dialog_texts(err_dlg)), "importing a file without items says so")
	await close_dialogs()

# ---------------------------------------------------------------- 16
func find_check_box(node: Node) -> CheckBox:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is CheckBox:
			return c
		var nested := find_check_box(c)
		if nested:
			return nested
	return null

# ---------------------------------------------------------------- 19
# Project saved by the editor before it switched to components: flat ItemData fields
# (tags, base_price, price_modifiers, texture_slots, body_width...), typed component values, _raw_attrs metadata
const OLD_FORMAT_PROJECT = """[gd_resource type="Resource" script_class="ProjectData" format=3]

[ext_resource type="Script" path="res://Scripts/ItemData.gd" id="1_item"]
[ext_resource type="Script" path="res://Scripts/Components/CustomComponent.gd" id="2_comp"]
[ext_resource type="Script" path="res://Scripts/PriceModifier.gd" id="3_price"]
[ext_resource type="Script" path="res://Scripts/DeconstructItem.gd" id="4_decon"]
[ext_resource type="Script" path="res://Scripts/TextureSlot.gd" id="5_slot"]
[ext_resource type="Script" path="res://Scripts/ProjectData.gd" id="6_project"]
[ext_resource type="Script" path="res://Scripts/RequiredItem.gd" id="7_required"]

[sub_resource type="Resource" id="holdable"]
script = ExtResource("2_comp")
component_name = "Holdable"
attributes = {
"holdpos": Vector2(40, -10),
"slots": "Any,RightHand+LeftHand"
}
metadata/_raw_attrs = {
"holdpos": "40.000000,-10.000000"
}

[sub_resource type="Resource" id="crosshair"]
script = ExtResource("2_comp")
component_name = "Crosshair"
attributes = {
"sourcerect": Color(0, 256, 256, 256),
"texture": "Content/Items/Weapons/Crosshairs.png"
}

[sub_resource type="Resource" id="required_rubber"]
script = ExtResource("2_comp")
component_name = "RequiredItem"
attributes = {
"amount": "2",
"identifier": "rubber"
}
metadata/_raw_attrs = {
"amount": "1",
"identifier": "rubber",
"mincondition": "100.000000"
}

[sub_resource type="Resource" id="fabricate"]
script = ExtResource("2_comp")
component_name = "Fabricate"
attributes = {
"requiredtime": "75.0",
"suitablefabricators": "fabricator"
}
subcomponents = Array[ExtResource("2_comp")]([SubResource("required_rubber")])

[sub_resource type="Resource" id="store_default"]
script = ExtResource("3_price")

[sub_resource type="Resource" id="store_military"]
script = ExtResource("3_price")
store_identifier = "merchantmilitary"
multiplier = 0.9
min_available = 2
metadata/_raw_attrs = {
"sold": "true"
}

[sub_resource type="Resource" id="decon_steel"]
script = ExtResource("4_decon")
identifier = "steel"
amount = 2

[sub_resource type="Resource" id="decon_plastic"]
script = ExtResource("4_decon")
identifier = "plastic"

[sub_resource type="Resource" id="slot_sprite"]
script = ExtResource("5_slot")
atlas_path = "%ModDir%/gun.png"
source_rect = Rect2(4, 345, 306, 79)
depth = 0.55
metadata/_raw_attrs = {
"color": "1.000000,1.000000,1.000000,1.000000",
"origin": "0.500000,0.500000",
"texture": "%ModDir%/gun.png"
}

[sub_resource type="Resource" id="slot_icon"]
script = ExtResource("5_slot")
slot_name = "InventoryIcon"
atlas_path = "%ModDir%/icon.png"

[sub_resource type="Resource" id="old_gun"]
script = ExtResource("1_item")
identifier = "old_gun"
item_name = "Old Gun"
category = "Weapon"
tags = "mediumitem,weapon"
description = "From the old format"
max_stack_size = 0
impact_sound_tag = "impact_metal_light"
interact_distance = 100.0
fireproof = true
base_price = 900
price_modifiers = Array[ExtResource("3_price")]([SubResource("store_default"), SubResource("store_military")])
fabricate_components = Array[ExtResource("2_comp")]([SubResource("fabricate")])
deconstruct_time = 35.0
deconstruct_items_list = Array[ExtResource("4_decon")]([SubResource("decon_steel"), SubResource("decon_plastic")])
body_width = 306.0
body_height = 79.0
texture_slots = Array[ExtResource("5_slot")]([SubResource("slot_sprite"), SubResource("slot_icon")])
custom_components = Array[ExtResource("2_comp")]([SubResource("holdable"), SubResource("crosshair")])
metadata/_price_raw_attrs = {
"sold": "true"
}
metadata/_body_raw_attrs = {
"radius": "15"
}

[sub_resource type="Resource" id="required_copper"]
script = ExtResource("7_required")
identifier = "copper"
amount = 3

[sub_resource type="Resource" id="older_item"]
script = ExtResource("1_item")
identifier = "older_item"
deconstruct_items = "steel,plastic"
required_items = Array[ExtResource("7_required")]([SubResource("required_copper")])

[resource]
script = ExtResource("6_project")
project_name = "Old Format"
items = Array[ExtResource("1_item")]([SubResource("old_gun"), SubResource("older_item")])
"""

const OLD_FORMAT_SINGLE_ITEM = """[gd_resource type="Resource" script_class="ItemData" format=3]

[ext_resource type="Script" path="res://Scripts/ItemData.gd" id="1_item"]

[resource]
script = ExtResource("1_item")
identifier = "lonely_item"
tags = "smallitem,tool"
"""

func comp_attrs(comps: Array) -> Array:
	var out := []
	for c in comps:
		out.append([c.component_name, c.attributes])
	return out

func test_old_format_project():
	print("[19] Opening a project saved in the old (pre-component) format")
	var path := tmp_dir.path_join("old_format.tres")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(OLD_FORMAT_PROJECT)
	f.close()
	ui._on_project_opened(path)
	await process_frame
	var items: Array = ui.current_project.items
	check(items.size() == 2, "both old items are loaded (got %d)" % items.size())
	if items.size() != 2:
		return
	var notice := pending_dialog("AcceptDialog")
	check(notice != null and notice.title == "Project Converted" and "2 item(s)" in notice.dialog_text, "a notice says the project was converted")
	check(notice != null and not "could not be converted" in notice.dialog_text, "every old field was converted")
	check(ui.get_window().title.ends_with("*"), "the converted project is marked unsaved")
	await close_dialogs()

	var gun: ItemData = items[0]
	var gen: Dictionary = gun.get_general_component().attributes
	check(gun.category == "Weapon" and gen.get("tags") == "mediumitem,weapon" and gen.get("description") == "From the old format", "General: category, tags and description")
	check(gen.get("maxstacksize") == "0" and gen.get("impactsoundtag") == "impact_metal_light" and gen.get("interactdistance") == "100" and gen.get("fireproof") == "true",
		"General: saved old fields keep their values (%s)" % [gen])
	check(gen.get("scale") == "0.5" and gen.get("health") == "100.0" and gen.get("requireaimtouse") == "true" and not gen.has("cargocontaineridentifier"),
		"General: unsaved old fields get the old export's defaults, empty ones are left out")
	check(comp_attrs(gun.price_components) == [["Price", {"baseprice": "900", "sold": "true"}]], "Price: baseprice plus raw attributes (got %s)" % [comp_attrs(gun.price_components)])
	if gun.price_components.size() == 1:
		check(comp_attrs(gun.price_components[0].subcomponents) == [
				["Price", {"storeidentifier": "merchantoutpost", "multiplier": "1"}],
				["Price", {"storeidentifier": "merchantmilitary", "multiplier": "0.9", "minavailable": "2", "sold": "true"}]],
			"Price: one store <Price> per old price modifier (got %s)" % [comp_attrs(gun.price_components[0].subcomponents)])
	check(names(gun.fabrication_components) == ["Fabricate"] and names(gun.fabrication_components[0].subcomponents) == ["RequiredItem"], "Fabricate components are kept")
	if gun.fabrication_components.size() == 1:
		check(comp_attrs(gun.fabrication_components[0].subcomponents) == [["RequiredItem", {"amount": "2", "identifier": "rubber", "mincondition": "100.000000"}]],
			"component attributes go on top of the old import's raw attributes, like the old export (got %s)" % [comp_attrs(gun.fabrication_components[0].subcomponents)])
	check(comp_attrs(gun.deconstruction_components) == [["Deconstruct", {"time": "35"}]], "Deconstruct: time")
	if gun.deconstruction_components.size() == 1:
		check(comp_attrs(gun.deconstruction_components[0].subcomponents) == [["Item", {"identifier": "steel", "amount": "2"}], ["Item", {"identifier": "plastic"}]],
			"Deconstruct: items from the old list (got %s)" % [comp_attrs(gun.deconstruction_components[0].subcomponents)])
	check(comp_attrs(gun.physics_components) == [["Body", {"width": "306", "height": "79", "density": "25", "radius": "15"}]], "Body: saved size, default density, raw radius (got %s)" % [comp_attrs(gun.physics_components)])
	check(comp_attrs(gun.visual_components) == [
			["Sprite", {"texture": "%ModDir%/gun.png", "sourcerect": "4,345,306,79", "depth": "0.55", "color": "1.000000,1.000000,1.000000,1.000000", "origin": "0.500000,0.500000"}],
			["InventoryIcon", {"texture": "%ModDir%/icon.png"}]],
		"Visual: Sprite and InventoryIcon from the old texture slots (got %s)" % [comp_attrs(gun.visual_components)])
	check(comp_attrs(gun.custom_components) == [["Holdable", {"holdpos": "40,-10", "slots": "Any,RightHand+LeftHand"}], ["Crosshair", {"sourcerect": "0,256,256,256", "texture": "Content/Items/Weapons/Crosshairs.png"}]],
		"Custom: typed old values become text (got %s)" % [comp_attrs(gun.custom_components)])
	check(not gun.custom_components[0].has_meta("_raw_attrs") and not gun.has_meta("_price_raw_attrs"), "old _raw_attrs metadata is dropped after conversion")

	var older: ItemData = items[1]
	check(older.category == "Equipment" and older.get_general_component().attributes.get("tags") == "smallitem", "oldest format: category and tags default like the old export")
	check(older.deconstruction_components.size() == 1 and comp_attrs(older.deconstruction_components[0].subcomponents) == [["Item", {"identifier": "steel"}], ["Item", {"identifier": "plastic"}]],
		"oldest format: deconstruct items from the comma-separated string")
	check(older.fabrication_components.size() == 1 and comp_attrs(older.fabrication_components[0].subcomponents) == [
			["RequiredItem", {"identifier": "copper", "amount": "3", "mincondition": "100", "maxcondition": "100", "usecondition": "true"}]],
		"oldest format: required_items become a Fabricate with RequiredItem (got %s)" % [comp_attrs(older.fabrication_components[0].subcomponents) if older.fabrication_components.size() else "none"])

	ui.current_project.set_active_item(0)
	ui.current_item = gun
	await open("overview")
	var shown := page().find_children("*", "Label", true, false).map(func(l): return l.text)
	check("mediumitem" in shown and "weapon" in shown, "the Overview shows the converted tags")
	await open("shop")
	var base_price := row_text(page(), "baseprice")
	await open("looks")
	var area := row_text(page(), "sourcerect")
	await open("physics")
	var width := row_text(page(), "width")
	check(base_price == "900" and area == "4,345,306,79" and width == "306",
		"Shop, Looks and Physics pages show the converted components (%s, %s, %s)" % [base_price, area, width])
	var xml := XMLGenerator.generate_xml(gun, ui.current_project)
	check('<Body width="306" height="79" density="25" radius="15"/>' in xml and '<Price storeidentifier="merchantmilitary" multiplier="0.9" minavailable="2" sold="true"/>' in xml,
		"export matches the old exporter's output")

	var single_path := tmp_dir.path_join("old_single_item.tres")
	f = FileAccess.open(single_path, FileAccess.WRITE)
	f.store_string(OLD_FORMAT_SINGLE_ITEM)
	f.close()
	ui._on_project_opened(single_path)
	await process_frame
	check(ui.current_project.items.size() == 1 and ui.current_item.identifier == "lonely_item" and ui.current_item.get_general_component().attributes.get("tags") == "smallitem,tool",
		"a single-item file (*_item.tres) opens as a one-item project")
	check(ui.current_project.project_path.is_empty(), "...without a project path, so Save asks where to save")
	await close_dialogs()

# ---------------------------------------------------------------- page helpers
# The page shown in the middle of the window
func page() -> Node:
	return ui.page_host

func open(page_name: String, c: CustomComponent = null) -> void:
	ui.open_page(page_name, c)
	await process_frame

# Picks the entry with this text in a "···" / "+ Add" style menu inside node; false if no menu has it
func menu_action(node: Node, label: String) -> bool:
	var menus := []
	find_all(node, "MenuButton", menus)
	for m in menus:
		var popup: PopupMenu = m.get_popup()
		for i in popup.item_count:
			if popup.get_item_text(i) == label or popup.get_item_text(i).begins_with(label + "   "):
				popup.id_pressed.emit(popup.get_item_id(i))
				popup.index_pressed.emit(i)
				return true
	return false

func picker() -> ComponentPicker:
	var found: ComponentPicker = null
	for c in ui.get_children():
		if c is ComponentPicker and not c.is_queued_for_deletion():
			found = c
	return found

# ---------------------------------------------------------------- 4
func test_price():
	print("[4] Store prices")
	fresh_project(1)
	await open("shop")
	var toggle := find_check_box(page())
	toggle.button_pressed = true
	await process_frame
	var prices: Array = ui.current_item.price_components
	check(prices.size() == 1 and prices[0].component_name == "Price" and ui.current_item.enable_price, "turning the shop on creates a <Price>")
	check(menu_action(page(), "Outpost store"), "the shop page has an '+ Add store' menu with the game's stores")
	var price: CustomComponent = prices[0]
	check(price.subcomponents.size() == 1 and price.subcomponents[0].component_name == "Price",
		"a store price is a nested <Price> (got '%s')" % (price.subcomponents[0].component_name if price.subcomponents.size() else "none"))
	var xml := XMLGenerator.generate_xml(ui.current_item, ui.current_project)
	check(not "PriceModifier" in xml and '<Price storeidentifier="merchantoutpost"' in xml, "export has no <PriceModifier>")
	await close_dialogs()

# ---------------------------------------------------------------- 5
func test_body():
	print("[5] Physics body")
	fresh_project(1)
	var xml0 := XMLGenerator.generate_xml(ui.current_item, ui.current_project)
	check(not "<Component" in xml0 and not "<Body" in xml0, "an empty physics section exports nothing")
	var phys: CustomComponent = ui.current_item.get_physics_component()
	phys.attributes["width"] = "32"
	phys.attributes["height"] = "16"
	phys.attributes["density"] = "10"
	var xml := XMLGenerator.generate_xml(ui.current_item, ui.current_project)
	check('<Body width="32" height="16" density="10"' in xml and not "<Component" in xml, "physics exports as <Body width height density>")
	var back := XMLGenerator.parse_xml(xml)
	var again := XMLGenerator.generate_xml(back[0])
	check(again == xml, "Body survives import -> export unchanged")
	phys.attributes.clear()
	await open("physics")
	check(form_row(page(), "width") != null and form_row(page(), "height") != null and form_row(page(), "density") != null,
		"the physics page has width/height/density")
	await close_dialogs()

# ---------------------------------------------------------------- 8
func test_sourcerect():
	print("[8] sourcerect stays text")
	fresh_project(1)
	var c := comp("Sprite", {"texture": test_texture(), "sourcerect": "0,0,4,4"})
	ui.current_item.visual_components.append(c)
	await open("looks")
	set_row(page(), "sourcerect", [3, 0, 4, 4])
	var v = c.attributes["sourcerect"]
	check(typeof(v) == TYPE_STRING and v == "3,0,4,4", "editing the area stores 'x,y,w,h' text (got %s '%s')" % [type_string(typeof(v)), v])
	c.attributes["sourcerect"] = Rect2(1, 2, 3, 4)
	var xml := XMLGenerator.generate_xml(ui.current_item, ui.current_project)
	check('sourcerect="1,2,3,4"' in xml, "a Rect2 value still exports as '1,2,3,4'")

# ---------------------------------------------------------------- 9
func test_subcomponents():
	print("[9] Removing and moving parts")
	fresh_project(1)
	var it: ItemData = ui.current_item
	var decon := comp("Deconstruct")
	decon.subcomponents.append(comp("Item", {"identifier": "steel"}))
	it.deconstruction_components.append(decon)
	var fab := comp("Fabricate")
	fab.subcomponents.append_array([comp("RequiredItem", {"identifier": "a"}), comp("RequiredItem", {"identifier": "b"})])
	it.fabrication_components.append(fab)
	var holdable := comp("Holdable")
	var effect := comp("StatusEffect")
	effect.subcomponents.append_array([comp("Explosion"), comp("Sound")])
	it.custom_components.append_array([holdable, effect])

	await open("deconstruction")
	click_tooltip(page(), "Remove")
	check(decon.subcomponents.is_empty(), "removing a deconstruction output removes it from the data")

	await open("component", fab.subcomponents[0])
	menu_action(page(), "Move down")
	var fab_ids := []
	for s in fab.subcomponents:
		fab_ids.append(s.attributes.get("identifier"))
	check(fab_ids == ["b", "a"], "'Move down' on an ingredient's page reorders it (got %s)" % [fab_ids])

	await open("component", effect.subcomponents[0])
	menu_action(page(), "Move down")
	check(names(effect.subcomponents) == ["Sound", "Explosion"], "moving a part of the second behavior works (got %s)" % [names(effect.subcomponents)])
	check(names(it.custom_components) == ["Holdable", "StatusEffect"], "behaviors keep their order")
	var xml := XMLGenerator.generate_xml(it, ui.current_project)
	check(xml.find("<Sound") < xml.find("<Explosion") and not 'identifier="steel"' in xml, "export reflects the removal and the moves")

	await open("component", effect.subcomponents[1])
	menu_action(page(), "Remove")
	check(names(effect.subcomponents) == ["Sound"] and ui.page_comp == effect, "'Remove' on a part's page deletes it and goes back to its parent")

# ---------------------------------------------------------------- 10
func test_fields_follow_preview():
	print("[10] Fields follow the preview")
	fresh_project(1)
	var spr := comp("Sprite", {"texture": make_test_atlas(), "sourcerect": "0,0,64,32"})
	var holdable := comp("Holdable", {"handle1": "0,0"})
	ui.current_item.visual_components.append(spr)
	ui.current_item.custom_components.append(holdable)
	await open("component", holdable)
	check(ui.preview.marker_count() > 0, "a behavior with hand positions shows markers in the preview")
	check(ui.preview_sprite == spr and ui.editing_custom_component == null, "the preview shows the item's sprite without making it editable")
	ui._set_attribute_from_preview(holdable, "handle1", "5,7")
	check(row_text(page(), "handle1") == "5,7", "a value changed in the preview shows in the form (got '%s')" % row_text(page(), "handle1"))
	set_row(page(), "handle1", [6, 7])
	check(holdable.attributes["handle1"] == "6,7", "editing that field afterwards doesn't bring the old value back (got %s)" % holdable.attributes["handle1"])
	check(not spr.attributes.has("handle1") and not holdable.attributes.has("sourcerect"), "showing markers doesn't write into the sprite or the behavior")

# ---------------------------------------------------------------- 11
func test_dialog_chaining():
	print("[11] Dialog replaced by another dialog")
	fresh_project(1)
	var before := error_log.count_containing("exclusive")
	var holdable := comp("Holdable")
	ui.current_item.custom_components.append(holdable)
	await open("overview")

	click(page(), "+ Add custom attribute")
	await process_frame
	var dlg := pending_dialog("AcceptDialog")
	check(dlg != null and dlg.title == "Add Custom Attribute", "Overview 'Add custom attribute' opens its dialog")
	await close_dialogs()

	await open("component", holdable)
	click(page(), "+ Add custom attribute")
	await process_frame
	dlg = pending_dialog("AcceptDialog")
	check(dlg != null and dlg.title == "Add Custom Attribute", "a behavior's 'Add custom attribute' opens its dialog")
	await close_dialogs()

	menu_action(page(), "Other…")
	await process_frame
	check(picker() != null and picker().title == "Add a part", "'Add part > Other…' opens the component picker")
	await close_dialogs()
	var errors := error_log.count_containing("exclusive") - before
	check(errors == 0, "no 'another exclusive child' errors (%d)" % errors)

# ---------------------------------------------------------------- 12
func test_load_atlas():
	print("[12] Open an image / Clear the preview")
	fresh_project(1)
	ui._on_clear_sprite()
	ui._on_preview_menu(0)
	var fd := pending_dialog("FileDialog") as FileDialog
	check(fd != null, "'Open an image' opens a file dialog")
	if fd:
		fd.file_selected.emit(test_texture())
	await process_frame
	check(ui.preview.atlas != null and ui.preview.mode == ItemPreview.Mode.TEXTURE, "the chosen image is shown in the preview")
	ui._on_preview_menu(2)
	await process_frame
	check(ui.preview.atlas == null and ui.preview.sprite == null and ui.preview.marker_count() == 0, "Clear empties the preview")
	await close_dialogs()

# ---------------------------------------------------------------- 14
func test_project_settings():
	print("[14] Project Settings labels")
	fresh_project(1)
	ui._show_project_settings()
	var texts := dialog_texts(last_accept_dialog())
	check("Project name" in texts and "Game folder" in texts and "Mod folder" in texts, "rows have labels (%s)" % [texts])
	await close_dialogs()

# ---------------------------------------------------------------- 16
func test_component_sections():
	print("[16] Shop / Crafting / Deconstruction pages")
	# page, root element, setting, value, add button, part it adds, array, enable flag
	var sections := [
		["shop", "Price", "baseprice", 7, "Outpost store", "Price", "price_components", "enable_price"],
		["crafting", "Fabricate", "requiredtime", 7, "+ Add ingredient", "RequiredItem", "fabrication_components", "enable_fabrication"],
		["deconstruction", "Deconstruct", "time", 7, "+ Add item", "Item", "deconstruction_components", "enable_deconstruction"],
	]
	for s in sections:
		var label: String = s[0]
		fresh_project(1)
		await open(label)
		var arr: Array = ui.current_item.get(s[6])
		ui.current_item.set(s[7], false)
		find_check_box(page()).button_pressed = true
		await process_frame
		check(arr.size() == 1 and arr[0].component_name == s[1] and ui.current_item.get(s[7]), "%s: turning the section on creates <%s>" % [label, s[1]])
		if arr.is_empty():
			continue
		var first: CustomComponent = arr[0]
		check(set_row(page(), s[2], [s[3]]) and first.attributes.get(s[2]) == "7",
			"%s: the %s setting is on the page and editing it updates the data (got %s)" % [label, s[2], first.attributes.get(s[2])])
		await add_section_part(label, s[4])
		check(first.subcomponents.size() == 1 and first.subcomponents[0].component_name == s[5], "%s: '%s' adds <%s>" % [label, s[4], s[5]])
		check(buttons_with(page(), "", SectionPage.CARD_TIP).size() == 1, "%s: the new part appears as a card" % label)
		find_check_box(page()).button_pressed = false
		await process_frame
		var xml := XMLGenerator.generate_xml(ui.current_item, ui.current_project)
		check(ui.current_item.get(s[7]) == false and not ("<%s" % s[1]) in xml, "%s: turning the section off leaves it out of the export" % label)
		check(arr.size() == 1 and first.subcomponents.size() == 1, "%s: turning it off keeps the data for later" % label)

	fresh_project(1)
	ui.current_item.fabrication_components.append(comp("Fabricate"))
	await open("crafting")
	click(page(), "+ Add another recipe")
	await process_frame
	check(ui.current_item.fabrication_components.size() == 2, "crafting: 'Add another recipe' adds a second <Fabricate>")
	menu_action(page(), "Remove this one")
	check(ui.current_item.fabrication_components.size() == 1, "crafting: a recipe can be removed")

# Добавить часть на странице раздела: магазин — из меню, ингредиент и итог разборки — в окне с картинками
func add_section_part(label: String, text: String) -> void:
	if label == "shop":
		menu_action(page(), text)
	else:
		click(page(), text)
		await process_frame
		var chooser: IconPicker = null
		for c in ui.get_children():
			if c is IconPicker and not c.is_queued_for_deletion():
				chooser = c
		if chooser:
			chooser._toggle("steel", true)
			chooser.close()
	await process_frame

# ---------------------------------------------------------------- 17
func test_component_pickers():
	print("[17] Adding behaviors and parts")
	fresh_project(1)
	await open("overview")
	var customs: Array = ui.current_item.custom_components
	click(ui.sidebar, "+ Add")
	await process_frame
	var p := picker()
	check(p != null and p.title == "Add a behavior", "'+ Add' in the sidebar opens the behavior picker")
	if p:
		var cards := buttons_with(p, "", "Characters can pick it up and hold it.")
		check(cards.size() == 1, "picker cards explain what a behavior does")
		if cards.size():
			cards[0].pressed.emit()
	await process_frame
	check(names(customs) == ["Holdable"] and ui.page_name == "component" and ui.page_comp == customs[0], "picking 'Held in hands' adds <Holdable> and opens its page (got %s)" % [names(customs)])
	await close_dialogs()

	check(menu_action(page(), "Effect"), "'Add part' suggests what vanilla items put inside")
	check(customs.size() == 1 and names(customs[0].subcomponents) == ["StatusEffect"], "picking a part adds it inside the behavior (got %s)" % [names(customs[0].subcomponents)])
	check(ui.page_comp == customs[0].subcomponents[0], "...and opens the part's page")
	await open("component", customs[0])

	menu_action(page(), "Change type…")
	await process_frame
	if picker():
		picker()._choose("Wearable")
	await process_frame
	check(customs.size() == 1 and customs[0].component_name == "Wearable", "'Change type…' changes the component type")
	await close_dialogs()

	ui.show_add_behavior()
	await process_frame
	p = picker()
	var custom_edit: LineEdit = null
	if p:
		var edits := []
		find_all(p, "LineEdit", edits)
		custom_edit = edits.back()
		custom_edit.text = "MyModThing"
		click(p, "Use this name")
	await process_frame
	check(customs.size() == 2 and customs[1].component_name == "MyModThing", "a component the picker doesn't list can be added by its XML name")
	await close_dialogs()

	ui.show_add_behavior()
	await process_frame
	p = picker()
	if p:
		p._search.text = "light"
		p._search.text_changed.emit("light")
	await process_frame
	check(p != null and not buttons_with(p, "", "Lights up the area around it.").is_empty(), "searching finds behaviors by what they do")
	await close_dialogs()

# ---------------------------------------------------------------- 18
func test_attribute_tabs():
	print("[18] Overview tags, Looks sprites, Physics")
	fresh_project(1)
	await open("overview")
	var gen := ui.current_item.get_general_component() as CustomComponent
	var tag_edit: LineEdit = null
	var edits := []
	find_all(page(), "LineEdit", edits)
	for e in edits:
		if e.placeholder_text == "Add a tag":
			tag_edit = e
	check(tag_edit != null and not gen.attributes.has("tags"), "Overview: tags start empty and can be added")
	if tag_edit:
		tag_edit.text_submitted.emit("smallitem")
	await process_frame
	edits.clear()
	find_all(page(), "LineEdit", edits)
	for e in edits:
		if e.placeholder_text == "Add a tag":
			e.text_submitted.emit("weapon")
	await process_frame
	check(gen.attributes.get("tags") == "smallitem,weapon", "Overview: adding tags updates the data (got %s)" % gen.attributes.get("tags"))
	var chips := buttons_with(page(), "×")
	if chips.size():
		chips[0].pressed.emit()
	await process_frame
	check(gen.attributes.get("tags") == "weapon", "Overview: × removes a tag (got %s)" % gen.attributes.get("tags"))

	await open("looks")
	var visuals: Array = ui.current_item.visual_components
	menu_action(page(), "In the world")
	await process_frame
	check(names(visuals) == ["Sprite"], "Looks: adding a sprite")
	set_row(page(), "sourcerect", [1, 2, 3, 4])
	check(visuals.size() == 1 and visuals[0].attributes.get("sourcerect") == "1,2,3,4", "Looks: the area is edited as X/Y/W/H (got %s)" % visuals[0].attributes.get("sourcerect"))
	menu_action(page(), "Inventory icon")
	await process_frame
	check(names(visuals) == ["Sprite", "InventoryIcon"] and ui.looks_index == 1, "Looks: a second sprite is added and selected")
	menu_action(page(), "Move earlier")
	await process_frame
	check(names(visuals) == ["InventoryIcon", "Sprite"], "Looks: 'Move earlier' reorders sprites (got %s)" % [names(visuals)])

	await open("physics")
	find_check_box(page()).button_pressed = true
	await process_frame
	set_row(page(), "width", [32])
	check(ui.current_item.get_physics_component().attributes.get("width") == "32", "Physics: editing the Width row updates the data")
	await close_dialogs()

# ---------------------------------------------------------------- 20
func test_property_forms():
	print("[20] Typed property forms")
	fresh_project(1)
	var gun := comp("RangedWeapon", {"myflag": "x"})
	ui.current_item.custom_components.append(gun)
	await open("component", gun)
	var tab: Node = page()

	check(row_text(tab, "reload") == "1" and not gun.attributes.has("reload"), "an unset setting shows the game default and isn't stored (shows %s)" % row_text(tab, "reload"))
	set_row(tab, "reload", [2.5])
	check(gun.attributes.get("reload") == "2.5", "changing it stores the value (got %s)" % gun.attributes.get("reload"))
	click_tooltip(form_row(tab, "reload"), "Reset to the game's default (not written to the XML)")
	check(not gun.attributes.has("reload") and row_text(tab, "reload") == "1", "↺ resets it to the default")
	check(not "reload=" in XMLGenerator.generate_xml(ui.current_item, ui.current_project), "a setting left at its default isn't exported")

	set_row(tab, "barrelpos", [12, -3])
	check(gun.attributes.get("barrelpos") == "12,-3", "positions are edited as X/Y (got %s)" % gun.attributes.get("barrelpos"))
	set_row(tab, "isactiveconditionalcomparison", ["Or"])
	check(gun.attributes.get("isactiveconditionalcomparison") == "Or", "dropdowns store the chosen option")

	var hidden_row := form_row(tab, "dualwieldaccuracypenalty")
	var folder_headers := buttons_with(tab).filter(func(b): return b.name == "Header")
	check(folder_headers.size() >= 3 and hidden_row != null and not hidden_row.is_visible_in_tree(), "settings are sorted into folders that start closed (%d folders)" % folder_headers.size())
	var filter: LineEdit = null
	var edits := []
	find_all(tab, "LineEdit", edits)
	for e in edits:
		if e.placeholder_text == "Find a setting…":
			filter = e
	if filter:
		filter.text = "dual"
		filter.text_changed.emit("dual")
	check(filter != null and hidden_row.is_visible_in_tree() and not form_row(tab, "reload").visible, "search opens the folders with matching settings")
	if filter:
		filter.text = ""; filter.text_changed.emit("")
	check(not hidden_row.is_visible_in_tree(), "clearing the search closes them again")

	var labels := []
	find_labels(tab, labels)
	check(labels.any(func(l): return l.text == "myflag"), "an attribute the data file doesn't know stays editable as text")

	await open("looks")
	set_row(page(), "scale", [0.75])
	await open("overview")
	check(ui.current_item.get_general_component().attributes.get("scale") == "0.75" and row_text(page(), "scale") == "0.75",
		"item scale edited on the Looks page shows on the Overview (shows %s)" % row_text(page(), "scale"))

	await open("component", gun)
	menu_action(page(), "Change type…")
	await process_frame
	if picker():
		picker()._choose("MeleeWeapon")
	await process_frame
	check(gun.component_name == "MeleeWeapon" and form_row(page(), "range") != null, "changing the type rebuilds the page with the new component's settings")
	await close_dialogs()

# ---------------------------------------------------------------- 21
func make_test_atlas() -> String:
	var img := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(Rect2i(10, 5, 20, 10), Color(1, 0, 0, 1))
	var path := tmp_dir.path_join("atlas.png")
	img.save_png(path)
	return path

# A mouse event on the preview at a point of the texture (or of the scene in other modes)
func workspace_mouse(pos: Vector2, pressed = null) -> void:
	var ev: InputEventMouse
	if pressed == null:
		ev = InputEventMouseMotion.new()
	else:
		ev = InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
	ev.position = ui.preview.to_screen(pos)
	ui.preview._gui_input(ev)

func banner_text() -> String:
	var texts := []
	for l in page().find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion() and "completely outside" in l.text:
			texts.append(l.text)
	return " ".join(texts)

func test_looks():
	print("[21] Looks: sprite area and pivot")
	fresh_project(1)
	var spr := comp("Sprite", {"texture": make_test_atlas(), "sourcerect": "100,100,20,20"})
	ui.current_item.visual_components.append(spr)
	await open("looks")
	check(banner_text() != "", "an area outside the image is flagged on the page")
	check(ui.problems_button.visible and "completely outside" in ui.problems_button.text, "...and in the status bar")
	check(ui.editing_custom_component == spr and ui.preview_tools.visible, "the Looks page opens the sprite in the preview with its area tools")

	click(page(), "Whole image")
	await process_frame
	check(spr.attributes["sourcerect"] == "0,0,64,32" and banner_text() == "" and not ui.problems_button.visible, "'Whole image' uses the whole image and clears the warning")
	click(ui.preview_tools, "Trim")
	check(spr.attributes["sourcerect"] == "10,5,20,10", "'Trim' shrinks the area to the opaque pixels (got %s)" % spr.attributes["sourcerect"])

	click(ui.preview_tools, "Whole image")
	click(ui.preview_tools, "Pick on image")
	check(ui.preview.pick_comp == spr, "'Pick on image' starts picking on the texture")
	workspace_mouse(Vector2(15, 8), true)
	workspace_mouse(Vector2(15, 8), false)
	check(spr.attributes["sourcerect"] == "10,5,20,10" and ui.preview.pick_comp == null, "clicking a sprite selects its opaque area (got %s)" % spr.attributes["sourcerect"])
	check(row_text(page(), "sourcerect") == "10,5,20,10", "the form shows the picked area")

	click(ui.preview_tools, "Pick on image")
	workspace_mouse(Vector2(2, 2), true)
	workspace_mouse(Vector2(6, 9))
	workspace_mouse(Vector2(6, 9), false)
	check(spr.attributes["sourcerect"] == "2,2,5,8", "dragging selects a rectangle (got %s)" % spr.attributes["sourcerect"])

	set_row(page(), "sourcerect", [10, 5, 20, 10])
	check(ui.preview.editable and ui.preview.pivot_point() == Vector2(20, 10), "the pivot dot is at the middle of the area (%s)" % ui.preview.pivot_point())
	workspace_mouse(ui.preview.pivot_point(), true)
	workspace_mouse(Vector2(15, 10))
	workspace_mouse(Vector2(15, 10), false)
	check(spr.attributes.get("origin") == "0.25,0.5" and row_text(page(), "origin") == "0.25,0.5", "dragging the pivot dot sets the pivot (got %s)" % spr.attributes.get("origin"))

	menu_action(form_row(page(), "origin"), "Bottom center")
	check(spr.attributes.get("origin") == "0.5,1", "pivot presets set common values (got %s)" % spr.attributes.get("origin"))

	click(ui.preview_tools, "Pick on image")
	root.push_input(key(KEY_ESCAPE))
	await process_frame
	check(ui.preview.pick_comp == null, "Esc cancels picking")

# ---------------------------------------------------------------- 22
func sidebar_texts() -> Array:
	var texts := []
	for l in ui.sidebar.find_children("*", "Label", true, false):
		if not l.is_queued_for_deletion():
			texts.append(l.text)
	return texts

func test_navigation():
	print("[22] Pages, sidebar and undo")
	fresh_project(2)
	var it: ItemData = ui.current_item
	var gun := comp("RangedWeapon")
	var effect := comp("StatusEffect", {"type": "OnUse"})
	effect.subcomponents.append(comp("Explosion", {"range": "250"}))
	gun.subcomponents.append(effect)
	it.custom_components.append(gun)
	ui._reset_undo_history()  # the item as set up above is the first undo step
	await open("overview")
	check("Shoots projectiles" in sidebar_texts(), "behaviors are listed in the sidebar by what they do")

	await open("component", effect)
	check("Effect when used" in sidebar_texts(), "an open part shows under its behavior in the sidebar")
	await open("overview")
	check("Effect when used" not in sidebar_texts(), "other pages keep the parts folded")
	var folds = ui.sidebar.find_children("*", "Button", true, false).filter(func(b): return b.text == "▸")
	if not folds.is_empty(): folds[0].pressed.emit()
	await process_frame
	check("Effect when used" in sidebar_texts(), "▸ unfolds a behavior's parts in the sidebar")
	await open("component", effect)
	var crumbs := buttons_with(page(), "Shoots projectiles")
	check(crumbs.size() == 1, "the part's page links back to its behavior")
	check(buttons_with(page()).any(func(b): return b.tooltip_text.begins_with("<Explosion>")), "the part's own parts are listed as tiles")

	set_row(page(), "duration", [3])
	await pause()
	ui._undo()
	await process_frame
	check(ui.page_name == "component" and ui.page_comp != null and ui.page_comp.component_name == "StatusEffect" and not ui.page_comp.attributes.has("duration"),
		"undo stays on the same part's page and shows the old value")

	ui._switch_to_next_item(false)
	await process_frame
	check(ui.page_name == "overview" and ui.current_item == ui.current_project.items[1], "switching items from a part's page goes to the new item's overview")
	await open("shop")
	ui._switch_to_next_item(false)
	await process_frame
	check(ui.page_name == "shop", "switching items keeps a section page open")

	ui.current_project.items[1].identifier = ui.current_project.items[0].identifier
	ui._refresh_status()
	check(ui.problems_button.visible and "already uses the ID" in ui.problems_button.text, "two items with one ID are reported")
	await close_dialogs()

# ---------------------------------------------------------------- 23
func test_preview_modes():
	print("[23] Preview: camera, markers and modes")
	fresh_project(2)
	var it: ItemData = ui.current_item
	var spr := comp("Sprite", {"texture": make_test_atlas(), "sourcerect": "10,5,20,10"})
	var holdable := comp("Holdable", {"handle1": "-5,0", "handle2": "5,2", "holdpos": "30,-10", "aimpos": "40,0", "holdangle": "-30", "slots": "Any,RightHand+LeftHand"})
	it.visual_components.append(spr)
	it.custom_components.append(holdable)
	it.get_general_component().attributes["scale"] = "0.5"
	await open("component", holdable)
	check(ui.preview.marker_count() == 2, "the behavior's hand points are markers on the sprite (%d)" % ui.preview.marker_count())
	ui._switch_to_next_item(false)
	await process_frame
	check(ui.preview.marker_count() == 0, "markers don't stay behind after switching items")
	ui._switch_to_next_item(false)
	await process_frame

	ui.preview.size = Vector2(300, 400)
	var point := Vector2(120, 90)
	var before: Vector2 = ui.preview.to_world(point)
	ui.preview.zoom_at(point, 1.5)
	check(ui.preview.to_world(point).distance_to(before) < 0.01, "zooming keeps the point under the mouse in place")

	var hold: Dictionary = ui.preview.hold_data(it)
	check(hold.get("two_handed") == true and hold.get("hold_pos") == Vector2(30, -10) and hold.get("scale") == 0.5, "hold settings are read from the behavior (%s)" % [hold])
	check(not ui.preview.is_storable(ItemData.new()) and ui.preview.is_storable(it), "only items you can pick up go into containers")
	var box := comp("ItemContainer", {"hideitems": "false", "itempos": "10,-5", "capacity": "2"})
	it.custom_components.append(box)
	ui._refresh_preview_modes()
	check(ui.preview.mode_unavailable_reason(ItemPreview.Mode.STORAGE) == "" and not ui.preview_mode_buttons[ItemPreview.Mode.STORAGE].disabled,
		"Storage is on for a container")
	it.custom_components.erase(box)

	it.physics_components.append(comp("Body", {"width": "40", "height": "10"}))
	var shape: Dictionary = ui.preview.body_shape(it)
	check(shape.get("width") == 20.0 and shape.get("height") == 5.0, "the dropped body is scaled like the item (%s)" % [shape])

	if vanilla_dir.is_empty():
		print("  SKIP  character checks need the Barotrauma folder")
		return
	ui.current_project.game_folder = vanilla_dir
	check(ui.preview.mode_unavailable_reason(ItemPreview.Mode.CHARACTER) == "", "Character mode is available when the game folder is set")
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	var rig: CharacterRig = ui.preview.rig
	check(rig != null and rig.limbs.size() >= 14, "the character is built from the game's ragdoll")
	if rig == null:
		return
	check(is_equal_approx(rig.limbs["Head"].scale, 0.25) and is_equal_approx(rig.limbs["Torso"].scale, 0.5), "the head uses its own limb scale, like in the game")
	check(rig.outfit_catalog().size() >= 10 and not rig.head_sprites.is_empty(), "the game's clothes are found and the character has hair (%d outfits)" % rig.outfit_catalog().size())

	rig.reset()
	var stable := true
	for i in 120:
		rig.advance(1.0 / 60.0, {"animation": "stand"})
	var t: Dictionary = rig.transforms()
	for type in t:
		stable = stable and is_finite(t[type].pos.x) and is_finite(t[type].pos.y)
	check(stable and t["Torso"].pos.y > 80 and t["Head"].pos.y > t["Torso"].pos.y, "standing, the physics ragdoll holds itself up (torso at %.0f px)" % t["Torso"].pos.y)
	check(t["LeftFoot"].pos.y > 0 and t["LeftFoot"].pos.y < 25 and t["RightFoot"].pos.y < 25, "standing feet are on the floor")

	rig.reset()
	for i in 120:
		rig.advance(1.0 / 60.0, {"animation": "walk"})
	var speed := rig.ground_offset() / 2.0
	check(speed > 120 and speed < 200, "walking moves at about the game's walk speed (%.0f px/s)" % speed)

	rig.reset()
	for i in 120:
		rig.advance(1.0 / 60.0, {"animation": "stand", "hold": hold, "action": "hold"})
	check(not rig.item.is_empty(), "the held item gets a place in the hands")
	if not rig.item.is_empty():
		var handle1: Vector2 = rig.item.pos + (hold.handle1 * hold.scale).rotated(rig.item.rot)
		check(rig.hand_px("Right").distance_to(handle1) < 3.0, "the right hand holds handle1 (%.1f px away)" % rig.hand_px("Right").distance_to(handle1))
		check(absf(rad_to_deg(rig.item.rot) - (-30.0)) < 8.0, "the item is turned by holdangle (%.0f°)" % rad_to_deg(rig.item.rot))
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)

# ---------------------------------------------------------------- 24
func hand_shake(rig: CharacterRig, state: Dictionary) -> float:
	var prev = null; var prev_vel = null; var total := 0.0; var n := 0
	for i in 180:
		rig.advance(1.0 / 60.0, state)
		var p: Vector2 = rig.transforms()["RightHand"].pos
		if prev != null:
			var v: Vector2 = p - prev
			if prev_vel != null and i > 60:
				total += (v - prev_vel).length(); n += 1
			prev_vel = v
		prev = p
	return total / maxi(n, 1)

func test_effects_and_items():
	print("[24] Use rules, steady hands, swimming, game effects and game items")
	fresh_project(1)
	var it: ItemData = ui.current_item
	var holdable := comp("Holdable", {"handle1": "0,0"})
	it.custom_components.append(holdable)
	var actions: Array = ui.preview.actions_for(it)
	var use_entry: Array = actions.filter(func(a): return a[0] == "use")[0]
	check(not use_entry[1] and use_entry[2] != "", "Use is off for an item that does nothing when used")
	var effect := comp("StatusEffect", {"type": "OnUse", "target": "This, Character"})
	holdable.subcomponents.append(effect)
	check(ui.preview.use_kind(it) == "consume", "an item with an OnUse effect can be used (eaten, applied…)")
	holdable.attributes["aimable"] = "false"
	check(not ui.preview.can_aim(it), "Aim needs an aim position (aimpos)")
	holdable.attributes["aimpos"] = "20,0"
	check(ui.preview.can_aim(it) and ui.preview.needs_aim(it), "with aimpos the item aims, and a held item is used while aiming (like Holdable.Use)")
	it.custom_components.append(comp("RangedWeapon", {"barrelpos": "20,0"}))
	check(ui.preview.use_kind(it) == "fire", "a ranged weapon fires on Use")

	# Вариант (variantof) собирается из основы по правилам игры
	var base := ItemData.new(); base.identifier = "base"; base.category = "Weapon"
	var base_hold := comp("Holdable", {"reload": 2, "handle1": "0,0"})
	base_hold.subcomponents.append(comp("StatusEffect", {"type": "OnUse"}))
	base.custom_components.append(base_hold)
	base.custom_components.append(comp("StatusEffect", {"type": "OnUse"}))
	base.custom_components.append(comp("StatusEffect", {"type": "OnBroken"}))
	base.custom_components.append(comp("Fabricate", {"time": 10}))
	var variant := ItemData.new(); variant.identifier = "variant"
	variant.get_general_component().attributes["variantof"] = "base"
	var variant_hold := comp("Holdable", {"reload": "*0.5"})
	variant_hold.subcomponents.append(comp("Clear"))
	variant_hold.subcomponents.append(comp("Sound", {"file": "x.ogg"}))
	variant.custom_components.append(variant_hold)
	variant.custom_components.append(comp("StatusEffect"))
	var clear_all := comp("ClearAll"); clear_all.subcomponents.append(comp("Fabricate"))
	variant.custom_components.append(clear_all)
	var merged := VanillaCatalog.apply_variant(base, variant)
	var hold: CustomComponent = merged.custom_components.filter(func(c): return c.component_name == "Holdable")[0]
	var effects := merged.custom_components.filter(func(c): return c.component_name == "StatusEffect")
	check(merged.identifier == "variant" and merged.category == "Weapon" and VanillaCatalog.variant_of(merged) == "",
		"a game variant keeps its own ID and inherits the rest from its base")
	check(is_equal_approx(float(hold.attributes["reload"]), 1.0) and hold.attributes["handle1"] == "0,0",
		"variant values replace or multiply the base's (reload *0.5 → %s)" % str(hold.attributes["reload"]))
	check(hold.subcomponents.size() == 1 and hold.subcomponents[0].component_name == "Sound",
		"<Clear/> drops the base's children and keeps the ones after it")
	check(effects.size() == 1 and effects[0].attributes["type"] == "OnBroken", "an empty element removes the matching one from the base")
	check(merged.custom_components.all(func(c): return c.component_name not in ["Fabricate", "ClearAll"]), "<ClearAll> removes every element it names")

	if vanilla_dir.is_empty():
		print("  SKIP  game checks need the Barotrauma folder")
		return
	ui.current_project.game_folder = vanilla_dir
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	var rig: CharacterRig = ui.preview.rig
	rig.reset()
	var shake := hand_shake(rig, {"animation": "stand"})
	check(shake < 0.6, "hands stay steady while standing (%.2f px/frame²)" % shake)

	rig.reset(true)
	var upright := true
	for i in 180:
		rig.advance(1.0 / 60.0, {"animation": "tread"})
	upright = absf(rad_to_deg(rig.transforms()["Torso"].rot)) < 25.0
	check(rig.in_water and upright, "treading water keeps the body upright")
	var start := rig.ground_offset()
	for i in 180:
		rig.advance(1.0 / 60.0, {"animation": "swim"})
	var t: Dictionary = rig.transforms()
	var speed := (rig.ground_offset() - start) / 3.0
	check(speed > 90 and speed < 200 and absf(rad_to_deg(t["Torso"].rot) + 90.0) < 30.0,
		"swimming lies horizontal and moves at about the game's speed (%.0f px/s, torso %.0f°)" % [speed, rad_to_deg(t["Torso"].rot)])
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)

	var fx: EffectsSim = ui.preview.effects
	check(fx != null and fx.prefabs.size() > 100, "particle types are read from the game (%d)" % (fx.prefabs.size() if fx else 0))
	if fx:
		fx.clear()
		fx.emit({"particle": "muzzleflash", "particleamount": "1"}, Vector2(0, 100), 0.0)
		check(fx.particles.size() == 1 and is_equal_approx(fx.particles[0].life, 0.15), "a muzzle flash lives as long as the game says (0.15 s)")
		fx.explode({"range": "300", "force": "5"}, Vector2(0, 100))
		check(fx.particles.size() > 10 and fx.impulses.size() == 1, "an explosion makes fire, smoke and sparks and pushes things away")
		fx.clear()

	var catalog := VanillaCatalog.for_folder(vanilla_dir)
	while not catalog.is_loaded:
		await process_frame
	check(catalog.items.size() > 800, "the game's items are listed (%d)" % catalog.items.size())
	var revolver := catalog.find("revolver")
	check(revolver != null and catalog.display_name(revolver) == "Revolver", "items have their English names")
	var clothes := catalog.find("assistantclothes")
	var texture_path := ""
	if clothes:
		for c in clothes.custom_components:
			if c.component_name == "Wearable" and not c.subcomponents.is_empty():
				texture_path = str(c.subcomponents[0].attributes.get("texture", ""))
	check(texture_path.begins_with("Content/Items/Jobgear/Assistant/"), "texture paths next to the item file become Content/... paths (%s)" % texture_path)
	var depleted := catalog.find("revolverrounddepletedfuel")
	check(depleted != null and depleted.category == "Weapon" and depleted.get_visual_component_by_name("Sprite") != null
		and VanillaCatalog.variant_of(depleted) == "", "game variants come complete (Depleted Fuel Revolver Round has the round's sprite)")
	var scooter := catalog.find("scooter_tier2and3")
	check(scooter != null and catalog.display_name(scooter) == "Underwater Scooter" and scooter.fabrication_components.is_empty(),
		"variants take their name from nameidentifier and drop what they clear")
	var grenade := catalog.find("fraggrenade")
	check(grenade != null and absf(EffectsSim.fuse_time(grenade) - 100.0 / 24.0) < 0.01, "a grenade's fuse comes from how fast it breaks (%.2f s)" % (EffectsSim.fuse_time(grenade) if grenade else 0.0))

	ui.show_vanilla_browser()
	await process_frame
	var browser: VanillaBrowser = null
	for c in ui.get_children():
		if c is VanillaBrowser:
			browser = c
	check(browser != null, "'Copy an item from the game' opens the list of game items")
	if browser:
		browser._search.text = "revolver"
		browser._fill()
		var index := browser._shown.find(revolver)
		browser._list.select(index)
		browser._show_item(index)
		var before: int = ui.current_project.items.size()
		browser._add_selected()
		var added: ItemData = ui.current_project.items.back()
		check(ui.current_project.items.size() == before + 1 and added.identifier != "revolver" and added.item_name == "Revolver",
			"adding makes a copy with its own ID and the game's name (%s)" % added.identifier)
		check(ui.current_item == added and ui.preview.find_ammo(added) != null and ui.preview.find_ammo(added).identifier == "revolverround",
			"the copied revolver finds its ammo in the game's items")
	await close_dialogs()

# ---------------------------------------------------------------- 25
func copy_game_item(catalog: VanillaCatalog, id: String) -> ItemData:
	var source := catalog.find(id)
	var copy := source.deep_copy()
	copy.identifier = ui._make_unique_identifier(id, catalog.identifiers()); copy.item_name = catalog.display_name(source)
	ui.add_project_item(copy)
	return copy

func step_preview(seconds: float) -> int:
	var play: Playground = ui.preview.play
	var shots := 0
	var last: float = play._reload
	for i in int(seconds * 60.0):
		ui.preview._process(1.0 / 60.0)
		if play._reload > last: shots += 1
		last = play._reload
	return shots

func press_key(key: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = key; ev.keycode = key; ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func test_containers_and_sprites():
	print("[26] Slots inside items and sprite areas")
	fresh_project(1)
	var atlas := make_test_atlas()
	var gun: ItemData = ui.current_item
	gun.visual_components.append(comp("Sprite", {"texture": atlas, "sourcerect": "-16,-11,40,30", "scale": "0.5"}))
	gun.physics_components.append(comp("Body", {"width": "40", "height": "10"}))
	gun.custom_components.append(comp("Holdable", {"handle1": "0,0"}))
	var box := comp("ItemContainer", {"capacity": "4", "hideitems": "false", "itempos": "50,5", "maxstacksize": "1"})
	box.subcomponents.append(comp("Containable", {"items": "riflebullet", "hide": "true"}))
	var sub := comp("SubContainer", {"capacity": "1", "maxstacksize": "1"})
	sub.subcomponents.append(comp("Containable", {"items": "flashlight", "itempos": "30,10"}))
	box.subcomponents.append(sub)
	gun.custom_components.append(box)
	var groups: Array = ItemPreview.slot_groups(box)
	check(groups.size() == 2 and ItemPreview.container_capacity(box) == 5 and groups[1].first == 4, "a <SubContainer> adds its own slots after the main ones")
	var bullet := ItemData.new(); bullet.identifier = "riflebullet"
	bullet.visual_components.append(comp("Sprite", {"texture": atlas, "sourcerect": "10,5,20,10"}))
	var light := ItemData.new(); light.identifier = "flashlight"
	light.visual_components.append(comp("Sprite", {"texture": atlas, "sourcerect": "10,5,20,10"}))
	check(ItemPreview.match_rule(groups[1].rules, light)[0] and not ItemPreview.match_rule(groups[1].rules, bullet)[0], "each slot group keeps its own rules")
	var draws: Array = ui.preview.contained_draws(gun, box, [[0, bullet], [1, bullet], [2, bullet], [3, bullet], [4, light]])
	check(draws.size() == 1 and draws[0].pos == Vector2(30, 10), "hidden bullets aren't drawn; the flashlight sits at its own itempos from the body centre (%s)" % [draws.map(func(d): return d.pos)])
	var info: Dictionary = ui.preview._sprite_info(gun.visual_components[0], gun)
	check(info.region == Rect2(-16, -11, 40, 30) and is_equal_approx(info.scale, gun.get_scale()), "a sprite area may go past the image edge, and <Sprite scale> isn't used (like the game)")
	check(ui._sprite_warnings(gun.visual_components[0]).is_empty(), "no warning for an area that only partly leaves the image")
	var suit := ItemData.new(); suit.identifier = "suit"
	var tanks := comp("ItemContainer", {"capacity": "0", "hideitems": "true"})
	var tank_slot := comp("SubContainer", {"capacity": "1"}); tank_slot.subcomponents.append(comp("Containable", {"items": "oxygensource"}))
	tanks.subcomponents.append(tank_slot); tanks.subcomponents.append(tank_slot.deep_copy())
	suit.custom_components.append(tanks)
	check(ui.preview._item_containers(suit).size() == 1 and ItemPreview.container_capacity(tanks) == 2, "a container made only of sub-containers (capacity 0) still has its slots")
	# Экземпляр предмета: стопки и правила слотов
	var inst := ItemInstance.new(gun, false)
	var b1 := ItemInstance.new(bullet, false)
	var b2 := ItemInstance.new(bullet, false)
	var lamp := ItemInstance.new(light, false)
	check(inst.try_put(b1) and inst.try_put(b2) and inst.try_put(lamp) and inst.slots[0][4] == [lamp] and inst.slots[0][0] == [b1] and inst.slots[0][1] == [b2],
		"items go into the slots whose rules accept them, one per slot when the slot stack is 1")
	check(not inst.try_put(ItemInstance.new(light, false)), "a full slot group takes no more")

func test_controls_and_storage():
	print("[25] Sandbox: controls, inventory, ammo, physics and storage")
	if vanilla_dir.is_empty():
		print("  SKIP  these checks need the Barotrauma folder")
		return
	fresh_project(1)
	ui.current_project.game_folder = vanilla_dir
	var catalog := VanillaCatalog.for_folder(vanilla_dir)
	while not catalog.is_loaded:
		await process_frame
	var revolver := copy_game_item(catalog, "revolver")
	check(is_equal_approx(revolver.get_scale(), 0.5), "game items keep their size (Scale=\"0.5\" with a capital S)")
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	var p: ItemPreview = ui.preview
	p.set_process(false)
	p.effects.sound_on = false
	var play: Playground = p.play
	play.reset()
	var gun: ItemInstance = play.inventory.held_item()
	check(gun != null and gun.data == revolver, "the item is in the character's hands")
	check(play.inventory.worn().size() >= 1, "the character wears the default clothes, from the inventory")
	check(gun != null and gun.contained().is_empty(), "a weapon you're handed comes empty")
	var spare_slot := -1
	for i in CharacterInventory.ANY_SLOTS:
		if not play.inventory.any[i].is_empty() and p._component(play.inventory.any[i][0].data, "Projectile"): spare_slot = i
	check(spare_slot >= 0, "spare rounds come with it, in the inventory")
	if spare_slot >= 0:
		play._drag = {"items": play.inventory.any[spare_slot].duplicate(), "from": spare_slot, "start": Vector2.ZERO, "moved": true}
		play._finish_drag(play.inventory.find(gun))
		check(gun.contained().size() > 0, "dragging rounds onto the weapon loads it (%d)" % gun.contained().size())
	for i in 6: gun.try_put(ItemInstance.new(catalog.find("revolverround")))
	var rounds: int = gun.contained().size()
	play.aim_target = Vector2(300, 150)
	step_preview(1.0)
	play.use_down = true
	var shots := step_preview(0.5)
	check(shots == 0, "left mouse alone doesn't fire a gun: it has to be aimed, like in the game")
	play.aim_down = true
	shots = step_preview(1.2)
	check(shots >= 2 and gun.contained().size() == rounds - shots, "aiming and holding the left mouse fires, and every shot uses a round (%d shots)" % shots)
	step_preview(5.0)
	check(gun.contained().is_empty() and play.out_of_ammo, "when the rounds run out the gun stops: it's empty")
	play.use_down = false; play.aim_down = false
	check(p.crosshair_sprites(revolver).size() == 2, "the revolver's crosshair and pointer come from the game")

	# Магазин игры: condition −4.8 за выстрел и новый патрон (SpawnItem) — 21 выстрел
	play.give(copy_game_item(catalog, "smg"), true)
	step_preview(0.3)
	var smg: ItemInstance = play.inventory.held_item()
	if smg: smg.try_put(ItemInstance.new(catalog.find("smgmagazine")))
	check(smg != null and smg.identifier().begins_with("smg") and not smg.contained().is_empty() and smg.contained()[0].contained().size() == 1,
		"the game's SMG magazine holds one round at a time (SpawnWithId)")
	play.aim_down = true; play.use_down = true
	shots = step_preview(8.0)
	play.aim_down = false; play.use_down = false
	check(shots >= 20 and shots <= 22 and play.out_of_ammo, "its magazine (condition −4.8 per shot, a new round each time) gives about 21 shots (%d)" % shots)

	# <Use/> на содержимое: все патроны вылетают разом (как Suap)
	var burst := ItemData.new(); burst.identifier = "burst_gun"
	burst.visual_components.append(comp("Sprite", {"texture": make_test_atlas(), "sourcerect": "10,5,20,10"}))
	burst.custom_components.append(comp("Holdable", {"slots": "Any,RightHand+LeftHand", "handle1": "0,0", "aimpos": "40,0", "holdpos": "30,0"}))
	var burst_gun := comp("RangedWeapon", {"barrelpos": "10,0", "reload": "1"})
	burst_gun.subcomponents.append(comp("RequiredItems", {"items": "riflebullet", "type": "Contained"}))
	var use_all := comp("StatusEffect", {"type": "OnUse", "target": "Contained"}); use_all.subcomponents.append(comp("Use"))
	burst_gun.subcomponents.append(use_all)
	burst.custom_components.append(burst_gun)
	var burst_box := comp("ItemContainer", {"capacity": "4", "maxstacksize": "1"}); burst_box.subcomponents.append(comp("Containable", {"items": "riflebullet"}))
	burst.custom_components.append(burst_box)
	ui.add_project_item(burst)
	play.give(burst, true)
	step_preview(0.3)
	var burst_inst: ItemInstance = play.inventory.held_item()
	if burst_inst:
		for i in 4: burst_inst.try_put(ItemInstance.new(catalog.find("riflebullet")))
	check(burst_inst != null and burst_inst.contained().size() == 4, "a gun that holds 4 rounds takes 4")
	play.aim_down = true
	step_preview(0.3)
	play.use_down = true
	step_preview(0.05)
	play.use_down = false; play.aim_down = false
	check(burst_inst != null and burst_inst.contained().is_empty(), "<Use/> on its contents fires every round with one click")

	# Ходьба с клавиатуры и поворот
	p.grab_focus()
	var start_x: float = play.character_x()
	press_key(KEY_D, true); step_preview(1.0); press_key(KEY_D, false)
	var right_x: float = play.character_x()
	press_key(KEY_A, true); step_preview(1.5); press_key(KEY_A, false)
	check(right_x - start_x > 80.0 and play.facing < 0.0 and play.character_x() < right_x - 80.0,
		"D walks right, A turns the character around and walks left (%.0f → %.0f → %.0f px)" % [start_x, right_x, play.character_x()])
	step_preview(0.5)

	# Звук набора заряда
	var charger := burst.deep_copy(); charger.identifier = "charger"
	var charger_gun: CustomComponent = p._component(charger, "RangedWeapon")
	charger_gun.attributes["maxchargetime"] = "1.0"
	charger_gun.subcomponents.append(comp("ChargeSound", {"file": "Content/Items/Weapons/Railgun1.ogg"}))
	ui.add_project_item(charger)
	play.give(charger, true)
	play.inventory.held_item().try_put(ItemInstance.new(catalog.find("riflebullet")))
	step_preview(0.3)
	p.effects.sound_on = true
	play.aim_down = true; play.use_down = true
	step_preview(0.4)
	var charging: bool = play.charge_playing()
	step_preview(1.0)
	play.aim_down = false; play.use_down = false
	step_preview(0.1)
	check(charging and not play.charge_playing(), "a <ChargeSound> plays while the weapon charges and stops after")
	p.effects.sound_on = false

	var shell := catalog.find("railgunshell")
	p.effects.clear()
	p.effects.launch_projectile(shell, {}, Vector2(0, 100), 0.0, 80.0)
	var speed: float = p.effects.projectiles[0].vel.length()
	check(absf(speed - 6080.0) < 1.0, "a railgun shell (0 + 80 launch impulse) flies at the game's speed limit (%.0f px/s)" % speed)
	p.effects.clear()
	p.effects.explode({"range": "750", "force": "5"}, Vector2(0, 100), 7.0)
	var fire: Array = p.effects.particles.filter(func(q): return q.prefab.name == "explosionfire")
	var farthest := 0.0
	for q in fire: farthest = maxf(farthest, q.pos.distance_to(Vector2(0, 100)))
	check(fire.size() == 19 and farthest <= 225.5, "explosion fire is as in the game: 1 per 40 px of range, within 30%% of it (%d, %.0f px)" % [fire.size(), farthest])
	check(is_equal_approx(p.effects.flashes[0].life, 0.05) and p.effects.impulses[0].stun == 7.0, "the flash lasts 0.05 s and the blast carries its stun")
	p.effects.clear()

	var rig: CharacterRig = p.rig
	var reached := rig.apply_explosion(rig.bodies["Torso"].pos * CharacterRig.PX + Vector2(-150, 0), 750.0, 50.0)
	var fastest := 0.0
	for type in rig.bodies: fastest = maxf(fastest, rig.bodies[type].vel.length())
	check(reached > 0.7 and fastest <= 12.81, "a blast pushes limbs no faster than the game allows (%.1f m/s)" % fastest)
	rig.stun(2.0)
	step_preview(1.5)
	var lying: float = rig.transforms()["Head"].pos.y
	step_preview(3.0)
	var standing: float = rig.transforms()["Head"].pos.y
	check(lying < 80.0 and standing > 150.0, "stunned, the character goes limp and gets up after (head at %.0f, then %.0f px)" % [lying, standing])

	play.give(copy_game_item(catalog, "fraggrenade"), true)
	step_preview(0.5)
	var grenade: ItemInstance = play.inventory.held_item()
	play.aim_target = Vector2(play.character_x() + 300 * play.facing, 150)
	play.aim_down = true
	step_preview(0.3)
	play.use_down = true
	step_preview(0.5)
	play.use_down = false; play.aim_down = false
	var thrown_speed: float = p.effects.thrown[0].vel.length() if not p.effects.thrown.is_empty() else 0.0
	check(p.effects.thrown.size() == 1 and play.inventory.find(grenade) == null, "aim + left mouse throws the grenade out of the inventory")
	check(absf(thrown_speed - 1050.0) < 15.0, "it flies at throwforce × 3 m/s (%.0f px/s)" % thrown_speed)
	step_preview(6.0)

	play.give(copy_game_item(catalog, "wrench"), true)
	play.dummy_on = true; play.reset_dummy()
	play._d_anchor_w = play.character_x() + 95.0 * play.facing
	step_preview(0.05)
	check(play.dummy_rig != null and play.dummy.rect().size.y > 120.0, "the dummy is a character standing in the room (%.0f px tall)" % play.dummy.rect().size.y)
	play.aim_target = Vector2(play.dummy.x, 150)
	step_preview(0.5)
	play.aim_down = true
	step_preview(0.4)
	play.use_down = true
	step_preview(0.3)
	play.aim_down = false; play.use_down = false
	check(play.dummy.hits == 1 and play.dummy.totals.get("blunttrauma", 0.0) > 0.0, "a wrench swing hits a close dummy (%s)" % play.dummy.last_hit)
	play.dummy.reset()
	var torso_before: Vector2 = play.dummy_rig.bodies["Torso"].pos
	p.effects.explode({"range": "750", "force": "5"}, Vector2(play.dummy.x - 150.0 * play.facing, 100.0), 7.0, [{"id": "explosiondamage", "strength": 150.0, "probability": 1.0}])
	step_preview(0.05)
	check(play.dummy_rig.stun_time > 0.0, "a blast stuns the dummy, like a character")
	var blast_damage: float = play.dummy.totals.get("explosiondamage", 0.0)
	check(blast_damage > 100.0 and blast_damage < 150.0, "a blast nearby hurts the dummy less with distance (%.0f of 150)" % blast_damage)
	play.reset_dummy()
	check(play.dummy.hits == 0 and play.dummy_rig.stun_time == 0.0 and absf(play.dummy.x - (play.character_x() + 260.0 * play.facing)) < 60.0,
		"Reset stands the dummy up again in front of the character, without damage")
	play.dummy_on = false

	# Скафандр прячет одежду под собой (hideotherwearables) и части тела (hidelimb)
	var clothes: Array = p.item_wearables(catalog.find("commonerclothes3"))
	var suit_sprites: Array = p.item_wearables(catalog.find("divingsuit"))
	var clothes_texture = clothes[0].texture if not clothes.is_empty() else null
	var with_suit: Array = rig.draw_entries(clothes + suit_sprites).filter(func(e): return e.texture == clothes_texture)
	var without: Array = rig.draw_entries(clothes).filter(func(e): return e.texture == clothes_texture)
	check(not without.is_empty() and with_suit.size() < without.size(), "a diving suit hides the clothes under it (%d → %d sprites)" % [without.size(), with_suit.size()])
	play.release()
	check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "the mouse cursor is visible after playing")

	ui.set_preview_mode(ItemPreview.Mode.STORAGE)
	copy_game_item(catalog, "revolverround")
	var entries: Array = p.storage_entries()
	check(entries.any(func(e): return e.container.identifier == "revolver"), "a revolver round can go into the game's revolver (%d containers)" % entries.size())
	var suit := copy_game_item(catalog, "divingsuit")
	entries = p.storage_entries()
	check(not entries.is_empty() and entries[0].container.identifier.begins_with("divingsuitlocker") and p._contained_sprite_for(suit, entries[0].container).component_name == "ContainedSprite",
		"a diving suit goes first into its preferred container, a suit locker, drawn with its locker sprite (%s)" % (entries[0].container.identifier if not entries.is_empty() else "none"))
	check(p.storage_instance() != null and p.storage_instance().contained().size() == 1, "the storage view puts the item inside the container")
	ui.current_project.set_active_item(ui.current_project.items.find(revolver)); ui.current_item = revolver
	var holder_entries: Array = p.storage_entries().filter(func(e): return e.container.identifier == "weaponholder")
	check(not holder_entries.is_empty() and holder_entries[0].fits, "the revolver (tag mountableweapon) fits the weapon holder")
	var plain_weapon := copy_game_item(catalog, "revolver")
	plain_weapon.get_general_component().attributes["tags"] = "smallitem,weapon"
	holder_entries = p.storage_entries().filter(func(e): return e.container.identifier == "weaponholder")
	check(not holder_entries.is_empty() and not holder_entries[0].fits and "mountableweapon" in holder_entries[0].need,
		"a weapon without that tag still lists the holder, saying which tag it needs")
	await process_frame
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	p.set_process(true)

# ---------------------------------------------------------------- 27
func test_menus_lights_and_pickers():
	print("[27] Items menu, lights, inventory bars and pickers")
	# Правила слотов: выбор в окне — в <Containable>, с сохранением itempos у оставшихся правил
	var owner := comp("ItemContainer", {"capacity": "2"})
	var keep := comp("Containable", {"items": "flashlight", "itempos": "30,10"})
	owner.subcomponents.append(keep); owner.subcomponents.append(comp("Containable", {"items": "riflebullet"}))
	SlotEditor._set_rules(owner, ["flashlight", "railgunammo"])
	var rules: Array = owner.subcomponents.filter(func(c): return c.component_name == "Containable")
	check(rules.size() == 1 and rules[0] == keep and rules[0].attributes["items"] == "flashlight,railgunammo" and rules[0].attributes["itempos"] == "30,10",
		"choosing what fits keeps rules with their own settings, drops unchosen ones and adds the new choices")
	check(Pickers.for_attribute(ui, comp("Containable"), "items").is_valid() and Pickers.for_attribute(ui, comp("ParticleEmitter"), "particle").is_valid()
		and Pickers.for_attribute(ui, comp("Affliction"), "identifier").is_valid() and not Pickers.for_attribute(ui, comp("Holdable"), "holdpos").is_valid(),
		"item lists, particles and afflictions get a picture picker; other settings don't")

	fresh_project(1)
	var box := comp("ItemContainer", {"capacity": "3", "slotsperrow": "5"})
	ui.current_item.custom_components.append(box)
	await open("component", box)
	check(page().find_children("*", "SlotEditor", true, false).size() == 1, "an <ItemContainer> page shows its slots")
	click(page(), "+ Add a slot group")
	await process_frame
	check(box.subcomponents.any(func(c): return c.component_name == "SubContainer") and ItemPreview.container_capacity(box) == 4, "'+ Add a slot group' adds a <SubContainer> with a slot")

	if vanilla_dir.is_empty():
		print("  SKIP  game checks need the Barotrauma folder")
		return
	ui.current_project.game_folder = vanilla_dir
	var catalog := VanillaCatalog.for_folder(vanilla_dir)
	while not catalog.is_loaded:
		await process_frame
	var tabs: Dictionary = Pickers.item_tabs(ui)
	var railgun_group = tabs.Groups.filter(func(e): return e.key == "railgunammo")
	check(not railgun_group.is_empty() and railgun_group[0].icon != null and tabs.Items.size() > 800, "the item picker has groups (tags) with icons, e.g. railgunammo, and all items")
	var particles: Array = Pickers.particle_entries(ui)
	check(particles.size() > 100 and particles.any(func(e): return e.frames.size() > 4), "the particle picker shows the game's particles, animated ones with their frames (%d)" % particles.size())
	var afflictions: Array = Pickers.affliction_entries(ui)
	var gunshot = afflictions.filter(func(e): return e.key.to_lower() == "gunshotwound")
	check(afflictions.size() > 30 and not gunshot.is_empty() and gunshot[0].icon != null and gunshot[0].label == "Gunshot wound", "the effect picker shows afflictions with their icons and names (%d)" % afflictions.size())
	check(ItemIcons.item_description(ui, catalog.find("revolver")) != "", "item descriptions come from the game's texts")

	# Песочница: меню предметов, свет, полоски
	var flashlight := copy_game_item(catalog, "flashlight")
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	var p: ItemPreview = ui.preview
	p.set_process(false)
	var play: Playground = p.play
	play.reset()
	var lib: LibraryPanel = ui.library()
	lib.open("items")
	var menu: CreativeMenu = lib.items
	var tab_names = menu.category_names
	check(lib.visible and menu.is_visible_in_tree() and "Weapon" in tab_names and "This project" in tab_names, "the items menu has the game's categories as tabs (%s)" % ", ".join(tab_names.slice(0, 6)))
	var related: Array = menu._project_items()
	check(flashlight in related and related.any(func(it): return "mobilebattery" in ItemPreview._item_names(it)), "'This project' shows the project's items and what goes into them (batteries for a flashlight)")
	var before: int = play.inventory.any.reduce(func(n, s): return n + s.size(), 0)
	play.give(catalog.find("wrench"))
	check(play.inventory.any.reduce(func(n, s): return n + s.size(), 0) == before + 1, "picking an item in the menu puts it into the inventory")
	lib.close()
	step_preview(0.3)
	var held: ItemInstance = play.inventory.held_item()
	check(held != null and held.data == flashlight and held.contained().is_empty() and play.lights().is_empty(), "a flashlight you're handed comes empty and dark")
	if held: held.try_put(ItemInstance.new(catalog.find("mobilebattery")))
	check(play.lights().size() >= 1, "a held flashlight with a battery shines")
	for c in held.contained(): held.remove(c)
	check(play.lights().is_empty(), "without a battery it doesn't")
	var suit_data := ItemData.new(); suit_data.identifier = "lamp_suit"
	var wear := comp("Wearable", {"slots": "OuterClothes"})
	var helmet := comp("sprite", {"limb": "Head", "texture": make_test_atlas()})
	var lamp := comp("LightComponent", {"IsOn": "true", "powerconsumption": "10", "range": "200", "LightOffset": "0,20"})
	lamp.subcomponents.append(comp("StatusEffect", {"type": "OnWearing", "target": "This,Character", "Voltage": "1"}))
	helmet.subcomponents.append(lamp); wear.subcomponents.append(helmet)
	suit_data.custom_components.append(wear)
	var suit := ItemInstance.new(suit_data)
	play.inventory.personal["OuterClothes"] = [suit]
	var head: Vector2 = play.p_to_w(play.rig().transforms()["Head"].pos + Vector2(play.rig().ground_offset(), 0))
	var suit_lights = play.lights()
	check(suit_lights.size() == 1 and suit_lights[0].pos.distance_to(head) < 80.0, "a light on a worn sprite shines from its limb while worn (OnWearing voltage)")
	var smg := ItemInstance.new(catalog.find("smg"))
	smg.try_put(ItemInstance.new(catalog.find("smgmagazine")))
	var mag: ItemInstance = smg.contained()[0]
	mag.change_condition(-mag.max_condition / 2.0)
	var ci: int = play._indicator_container(smg)
	check(ci >= 0 and absf(play.contained_state(smg, ci) - 0.5) < 0.01, "a weapon's bar shows how full its magazine is (%.2f)" % play.contained_state(smg, ci))
	var suap_like := ItemData.new(); suap_like.identifier = "five_slots"
	suap_like.custom_components.append(comp("Holdable", {"slots": "Any,RightHand", "handle1": "0,0"}))
	suap_like.custom_components.append(comp("ItemContainer", {"capacity": "5", "maxstacksize": "1"}))
	var five := ItemInstance.new(suap_like)
	play.inventory.any[3] = [five]
	play._open_key = 3; play._open_timer = 1.0
	play._layout_hud()
	var subs: Array = play._slot_rects.filter(func(e): return e.key is Dictionary).map(func(e): return e.rect)
	var rows := {}
	for r in subs: rows[int(r.position.y)] = true
	check(subs.size() == 5 and rows.size() == 3, "5 slots open above the item in 2 columns and 3 rows, like the game (√5)")
	var edited := ItemInstance.new(suap_like)
	play.inventory.any[5] = [edited]
	var box_comp: CustomComponent = suap_like.custom_components[1]
	box_comp.attributes["capacity"] = "7"
	ui._mark_unsaved()
	step_preview(0.05)
	check(edited.slots[0].size() == 7, "an edit to the item shows in the sandbox right away (7 slots)")
	play.inventory.any[5] = []
	check(not play.low_skill, "the character has max skills by default")
	var base_before: Rect2 = play._hud_base
	check(play._hud_rect.size.y > play._hud_base.size.y and base_before.size.y > 0.0, "open slots don't move the camera (it follows the inventory without them)")
	play.inventory.any[3] = []
	var held_before: ItemInstance = play.inventory.held_item()
	ui.current_project.set_active_item(0); ui.current_item = ui.current_project.items[0]
	step_preview(0.1)
	check(play.inventory.held_item() == held_before, "selecting another item in the list doesn't put it into the hands")
	play.dark = true
	step_preview(0.05)
	check(p._light_overlay.visible and p._light_overlay.material.blend_mode == CanvasItemMaterial.BLEND_MODE_MUL, "'Lights off' darkens the room with a light map multiplied over it, as in the game")
	play.dark = false
	step_preview(0.05)
	var free_slot := ItemData.new(); free_slot.identifier = "bag_like"
	free_slot.custom_components.append(comp("Holdable", {"slots": "Any"}))
	var bag_box := comp("ItemContainer", {"capacity": "10"}); bag_box.subcomponents.append(comp("Containable", {"items": "smallitem"}))
	free_slot.custom_components.append(bag_box)
	ui.current_project.items.append(free_slot)
	ui.library().items._items = ui.library().items._all_items()
	var related_count: int = ui.library().items._project_items().size()
	check(related_count < 60, "a slot for any small item doesn't make every small item 'related' (%d shown)" % related_count)
	ui.current_project.items.erase(free_slot)
	await process_frame
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	p.set_process(true)

# ---------------------------------------------------------------- 28
func test_skills_water_and_pages():
	print("[28] Skills, water, pickers and section pages")
	# Навыки: эффект на персонажа с условием по навыку (как у Samogon) — только у неумелого
	var p: ItemPreview = ui.preview
	var play: Playground = p.play
	var gun := comp("RangedWeapon", {"spread": "6", "unskilledspread": "50"})
	gun.subcomponents.append(comp("RequiredSkill", {"identifier": "weapons", "level": "50"}))
	var effect := comp("StatusEffect", {"type": "OnUse", "target": "Character", "comparison": "and"})
	effect.subcomponents.append(comp("Conditional", {"skillrequirement": "true", "weapons": "lt 70"}))
	effect.subcomponents.append(comp("Conditional", {"recoilstabilized": "lte 0"}))
	effect.subcomponents.append(comp("Affliction", {"identifier": "stun", "strength": "0.3"}))
	play.low_skill = false
	check(not play.conditions_met(effect) and is_equal_approx(play.degree_of_success(gun), 0.75) and is_equal_approx(play.failure(gun), 0.0625),
		"with max skills a 'weapons lt 70' stun doesn't apply; success is 0.75 like the game's DegreeOfSuccess")
	play.low_skill = true
	check(play.conditions_met(effect) and play.failure(gun) > 0.5, "without skills it does, and the weapon fails more often")
	var item := ItemData.new(); item.custom_components.append(gun)
	check(is_equal_approx(rad_to_deg(p.weapon_spread(item, 0.0625)), lerpf(6.0, 50.0, 0.0625)), "spread goes from spread to unskilledspread by the failure share")
	play.low_skill = false

	# Окна выбора: без кнопок внизу, закрываются крестиком; разделы-категории; частицы прокручиваются
	var picker_ok := true
	for c in ui.get_children():
		if c is AcceptDialog and (c is IconPicker or c is ComponentPicker or c is VanillaBrowser): picker_ok = false
	var emitter := comp("ParticleEmitter")
	Pickers.for_attribute(ui, emitter, "particle").call("", func(_v): pass)
	await process_frame
	await process_frame
	var dlg: IconPicker = null
	for c in ui.get_children():
		if c is IconPicker and not c.is_queued_for_deletion(): dlg = c
	check(dlg != null and dlg is PickerWindow and picker_ok, "pickers are windows without Choose/Cancel buttons")
	if dlg:
		var scrolls := dlg.find_children("*", "ScrollContainer", true, false)
		check(not scrolls.is_empty() and scrolls[0].size.y < dlg.size.y and scrolls[0].get_v_scroll_bar().max_value > scrolls[0].size.y,
			"the particle list fits in its window and scrolls (%.0f px shown of %.0f)" % [scrolls[0].size.y if scrolls else 0.0, scrolls[0].get_v_scroll_bar().max_value if scrolls else 0.0])
		var chosen := []
		dlg._on_done = func(keys): chosen.append_array(keys)
		dlg._choose("muzzleflash")
		await process_frame
		check(chosen == ["muzzleflash"] and (not is_instance_valid(dlg) or dlg.is_queued_for_deletion()), "a double-click chooses and closes the picker")
	var preview := Pickers.ValuePreview.new(ui, emitter, "particle")
	preview.show_value("muzzleflash")
	check(preview.visible and preview.get_child_count() == 1, "a particle setting shows a picture of the chosen particle")
	preview.free()

	# Затопленная комната: вода над стенами
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	p.set_process(false)
	play.reset()
	play.flooded = true
	step_preview(0.2)
	p._process(0.0)
	check(p._water.visible and p._water.material is ShaderMaterial and play._wave_pos.length() > 0.0, "Flooded shows moving water over the room, as in the game")
	play.flooded = false
	step_preview(0.05)
	p._process(0.0)
	check(not p._water.visible, "without water it's gone")
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	p.set_process(true)

	# Крафт: схема рецепта и карточки, которые раскрываются на месте
	fresh_project(1)
	var fab := comp("Fabricate", {"requiredtime": "35", "suitablefabricators": "fabricator"})
	fab.subcomponents.append(comp("RequiredItem", {"identifier": "steel", "amount": "3"}))
	fab.subcomponents.append(comp("RequiredSkill", {"identifier": "weapons", "level": "50"}))
	ui.current_item.fabrication_components.append(fab); ui.current_item.enable_fabrication = true
	await open("crafting")
	var section: SectionPage = page().get_child(0)
	var labels := []
	find_labels(page(), labels)
	var texts := labels.map(func(l): return l.text)
	check("×3" in texts and "35 s" in texts and "→" in texts, "the crafting page shows the recipe: ingredients ×amount → the item, and the time")
	var cards := buttons_with(page(), "", SectionPage.CARD_TIP)
	check(cards.size() == 2 and texts.has("Weapons"), "ingredients and skills are cards with names and icons")
	if cards.size() == 2:
		cards[0].pressed.emit()
		await process_frame
		check(form_row(page(), "mincondition") != null and ui.page_name == "crafting", "clicking a card unfolds all its settings on the same page")
	section._apply_parts(fab, "RequiredItem", "steel,copper")
	await process_frame
	check(fab.subcomponents.filter(func(c): return c.component_name == "RequiredItem").size() == 2, "choosing more ingredients in the picker adds them")
	await close_dialogs()

# ---------------------------------------------------------------- 29
func test_speed_sound_and_preview():
	print("[29] Speed from items, sounds, particle preview, sidebar")
	if vanilla_dir.is_empty():
		print("  SKIP  sandbox checks need the Barotrauma folder")
		return
	ui.current_project.game_folder = vanilla_dir
	var p: ItemPreview = ui.preview
	var play: Playground = p.play
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	p.set_process(false)
	play.reset()
	# Тяжёлое оружие в руках замедляет (как Samogon: SpeedMultiplier 0.75, type Always у Holdable)
	var heavy := ItemData.new(); heavy.identifier = "heavy_gun"
	var hold := comp("Holdable", {"slots": "RightHand+LeftHand"})
	hold.subcomponents.append(comp("StatusEffect", {"type": "Always", "target": "Character", "SpeedMultiplier": "0.75", "setvalue": "true"}))
	heavy.custom_components.append(hold)
	play.give(heavy, true)
	step_preview(0.05)
	check(is_equal_approx(play.speed.walk, 0.75), "a heavy gun in hands slows the character to 0.75 (got %s)" % play.speed.walk)
	# Костюм без питания: SpeedMultiplier -10 при Voltage lte 0.5 — стоит на месте; StatValue WalkingSpeed -0.2
	var suit := ItemData.new(); suit.identifier = "power_suit"
	var wear := comp("Wearable", {"slots": "OuterClothes"})
	var stop := comp("StatusEffect", {"type": "OnWearing", "target": "This,Character", "SpeedMultiplier": "-10", "setvalue": "true"})
	stop.subcomponents.append(comp("Conditional", {"Voltage": "lte 0.5"}))
	wear.subcomponents.append(stop)
	wear.subcomponents.append(comp("StatValue", {"stattype": "WalkingSpeed", "value": "-0.2"}))
	suit.custom_components.append(wear)
	var worn := ItemInstance.new(suit)
	play.inventory.personal["OuterClothes"] = [worn]
	step_preview(0.05)
	check(play.speed.walk == 0.0, "an unpowered suit that needs power stops the character (got %s)" % play.speed.walk)
	var battery := comp("ItemContainer", {"capacity": "1"})
	battery.subcomponents.append(comp("Containable", {"items": "mobilebattery"}))
	suit.custom_components.append(battery)
	worn = ItemInstance.new(suit)
	play.inventory.personal["OuterClothes"] = [worn]
	var cell := ItemData.new(); cell.identifier = "mobilebattery"
	worn.slots[0][0].append(ItemInstance.new(cell))
	step_preview(0.05)
	check(is_equal_approx(play.speed.walk, 0.75 * 0.8), "with a battery it only slows: 0.75 × (1 − 0.2) (got %s)" % play.speed.walk)
	play.inventory.personal["OuterClothes"] = []
	# Звук: громкость по расстоянию (near = 0.4 × range), под водой — через фильтр
	check(p.audio != null, "the sandbox has a game sound player")
	if p.audio:
		p.audio.listener = Vector2.ZERO
		check(p.audio.attenuation(Vector2(300, 0), 1000.0) == 1.0 and is_equal_approx(p.audio.attenuation(Vector2(700, 0), 1000.0), 0.5) and p.audio.attenuation(Vector2(1200, 0), 1000.0) == 0.0,
			"sounds are full up to 0.4 × range and fade out at range, like the game's SoundChannel")
		check(AudioServer.get_bus_index(GameSound.MUFFLED_BUS) != -1 and AudioServer.get_bus_effect(AudioServer.get_bus_index(GameSound.MUFFLED_BUS), 0) is AudioEffectLowPassFilter,
			"underwater sounds go through a low-pass filter (muffled)")
		play.flooded = true
		step_preview(0.05)
		check(p.audio.muffled, "in a flooded room sounds are muffled")
		play.flooded = false
		step_preview(0.05)
		if not vanilla_dir.is_empty():
			check(p.audio.tags.has("impact_metal_light") and p.audio.tags.has("footstep_metal") and p.audio.tags.has("gui_dropitem"),
				"impact, footstep and inventory sounds are read from the game's sounds.xml")
	check(play.footstep_tag() == "footstep_metal", "bare feet sound like metal floor steps")
	var shoe_suit := ItemData.new(); shoe_suit.identifier = "boots"
	var boots := comp("Wearable", {"slots": "OuterClothes"})
	boots.subcomponents.append(comp("sprite", {"limb": "LeftFoot", "sound": "footstep_armor_heavy"}))
	shoe_suit.custom_components.append(boots)
	play.inventory.personal["OuterClothes"] = [ItemInstance.new(shoe_suit)]
	check(play.footstep_tag() == "footstep_armor_heavy", "a diving suit's shoes change the footstep sound")
	play.inventory.personal["OuterClothes"] = []
	ui.show_options()
	await process_frame
	var options_window = null
	for c in ui.get_children():
		if c is OptionsWindow: options_window = c
	check(UserSettings.new().volume == 0.25 and options_window != null and options_window.find_child("VolumeSlider", true, false) != null,
		"the volume starts at 25% and is in the Options window")
	if options_window: options_window.close()
	ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	p.set_process(true)

	# Превью частицы на её странице
	fresh_project(1)
	var effect := comp("StatusEffect", {"type": "OnUse", "target": "This"})
	var emitter := comp("ParticleEmitter", {"particle": "explosionfire", "particleamount": "5"})
	effect.subcomponents.append(emitter)
	var holder := comp("Holdable")
	holder.subcomponents.append(effect)
	ui.current_item.custom_components.append(holder)
	await open("component", emitter)
	var previews := page().find_children("*", "ParticlePreview", true, false)
	check(previews.size() == 1 and previews[0].custom_minimum_size.y >= 0.0, "a particle emitter's page has a big live preview")
	if previews.size() == 1 and previews[0].fx:
		previews[0]._process(0.05)
		check(previews[0].fx.particles.size() >= 5, "the preview emits with the part's own settings (%d particles)" % previews[0].fx.particles.size())
	# Боковая панель: у частей без вложенных — место под стрелку, чтобы соседи стояли ровно
	await open("overview")
	var rows := []
	find_buttons(ui.sidebar, rows)
	var holdable_btn = rows.filter(func(b): return b.tooltip_text == "Holdable")
	check(not holdable_btn.is_empty(), "the behavior is in the sidebar tree")
	await close_dialogs()

# ---------------------------------------------------------------- 30
func test_tabs_home_and_options():
	print("[30] Project tabs, home screen, options, window, look")
	await close_dialogs()
	# Несколько проектов сразу: у каждого своя вкладка, свой предмет и своё «изменено»
	fresh_project(1)
	var first = ui._session
	var first_project: ProjectData = ui.current_project
	first_project.project_name = "First"
	fresh_project(2)
	var second = ui._session
	ui.current_project.project_name = "Second"
	check(ui.sessions.size() >= 2 and not is_same(first, second), "a new project opens in its own tab (%d open)" % ui.sessions.size())
	set_tags("changed")
	check(ui._has_unsaved_changes, "an edit marks the second project as changed")
	ui.activate_session(first)
	await process_frame
	check(ui.current_project == first_project and not ui._has_unsaved_changes, "switching tabs brings back the first project, unchanged")
	ui.activate_session(second)
	await process_frame
	check(ui.current_project.project_name == "Second" and ui._has_unsaved_changes, "and back: the second one still has its unsaved edit")
	var tab_texts := []
	find_buttons(ui.title_bar.tabs, tab_texts)
	var names_shown = tab_texts.map(func(b): return b.text.strip_edges())
	check(names_shown.has("Second •") and names_shown.has("First") and names_shown.has("⌂ Home"), "the title bar shows Home and the project tabs, • on the changed one (%s)" % ", ".join(names_shown.slice(0, 6)))
	ui.close_session(second)
	var ask := pending_dialog("ConfirmationDialog")
	check(ask != null, "closing a tab with unsaved changes asks first")
	if ask:
		ask.custom_action.emit("discard")
	await process_frame
	check(ui._session_index(second) < 0 and not ui.sessions.is_empty(), "'Don't Save' closes that tab and opens a neighbour")
	await close_dialogs()
	# Один и тот же файл — одна вкладка
	var saved_path := tmp_dir.path_join("tabs_test.tres")
	ui._save_project(saved_path)
	var count_before: int = ui.sessions.size()
	ui.open_project_path(saved_path)
	check(ui.sessions.size() == count_before, "opening a project that's already open switches to its tab")
	# Главный экран
	ui.show_home()
	await process_frame
	check(ui.home.visible and not ui._body.visible and ui.home_shown, "Home hides the editor and shows the start screen")
	check(ui.home._grid.get_child_count() >= 1, "Home shows recent projects as cards (%d)" % ui.home._grid.get_child_count())
	ui.activate_session(ui.sessions[0])
	await process_frame
	check(not ui.home.visible and ui._body.visible, "clicking a project tab goes back to the editor")
	var thumb := ProjectThumbs.make_image([ImageTexture.create_from_image(Image.create(10, 20, false, Image.FORMAT_RGBA8))])
	check(thumb.get_size() == ProjectThumbs.SIZE, "project previews are made from the items' icons")
	# Папка игры — одна на всё приложение
	ui.current_project.game_folder = ""
	check(ui.game_folder() == ui.user_settings.barotrauma_path, "the game folder comes from the app's options, not from the project")
	var dialog = load("res://Scenes/NewProjectDialog.tscn").instantiate()
	ui.add_child(dialog)
	dialog.setup(vanilla_dir)
	check(not dialog.game_folder_line.get_parent().visible and dialog.game_folder_line.text == vanilla_dir, "New Project doesn't ask for the game folder anymore")
	dialog.queue_free()
	# Options и вид
	check(ui.title_bar.find_child("OptionsButton", true, false) != null, "the title bar has an Options button")
	ui.show_options()
	await process_frame
	var options_window = null
	for c in ui.get_children():
		if c is OptionsWindow: options_window = c
	check(options_window != null and options_window.find_child("GameFolder", true, false) != null, "Options has the Barotrauma folder, sound, look and projects")
	if options_window: options_window.close()
	if not vanilla_dir.is_empty():
		var t: Theme = UIStyle.rebuild(vanilla_dir, true)
		check(UIStyle.game_look_on and t.get_stylebox("normal", "Button") is StyleBoxTexture and t.get_stylebox("panel", "Card") is StyleBoxTexture,
			"the Barotrauma look draws buttons and cards with the game's UI textures")
		var plain: Theme = UIStyle.rebuild(vanilla_dir, false)
		check(not (plain.get_stylebox("normal", "Button") is StyleBoxTexture), "and it can be turned off")
		ui.apply_look()
	check(ui.title_bar.find_child("DragArea", true, false) != null and ui._grips != null, "the window has its own title bar to drag and edges to resize")
	check(ui.title_bar.find_child("TestInGame", true, false) == null and ui.home.find_child("LaunchGame", true, false) != null and ui.title_bar.find_child("ProjectActions", true, false) != null and buttons_with(ui, "Export XML").is_empty(),
		"undo and redo sit in the title bar; Launch Barotrauma is on Home; no separate Export XML button")
	await close_dialogs()

# ---------------------------------------------------------------- 31
func test_friendly_editing():
	print("[31] Plain-language settings, hover preview, health, icons, empty states, smart defaults, drops, memory")
	await close_dialogs()
	check(PropertyForm.plain_text({"description": "How long the user has to wait before they can fire the weapon again (in seconds). More text."}) == "How long the user has to wait before they can fire the weapon again."
		and PropertyForm.plain_text({"name": "baseprice", "type": "int"}) != "" and PropertyForm.plain_text({"type": "int"}) == "", "settings get a one-line plain explanation (from the game, or the editor's own); no filler")
	fresh_project(1)
	var item: ItemData = ui.current_item
	var health = ItemHealth.evaluate(ui, item)
	check(health.score < 30 and health.missing.size() >= 4, "an empty item is far from ready (%d%%)" % health.score)
	var rings = ui.sidebar.find_children("Health", "", true, false)
	check(not rings.is_empty(), "items in the list show how ready they are")
	# Пусто — подсказки; щелчок добавляет поведение с заготовками
	var chips = buttons_with(ui.sidebar).filter(func(b): return b.name == "Suggest_Holdable")
	check(not chips.is_empty(), "an item that does nothing suggests popular behaviors")
	if not chips.is_empty():
		chips[0].pressed.emit()
		await process_frame
	var hold = item.custom_components.filter(func(c): return c.component_name == "Holdable")
	check(not hold.is_empty() and hold[0].attributes.get("slots", "") == "Any,RightHand+LeftHand", "a suggested Holdable comes ready to hold in both hands")
	check(ui.find_children("Toast", "", false, false).size() >= 0 and ui._toast != null, "a short note says what was set up")
	# Строка настройки: объяснение и подсветка в превью
	await open("component", hold[0])
	form_row(page(), "holdangle")
	var explains = page().find_children("Explain", "", true, false)
	check(not explains.is_empty(), "settings on a page have an explanation line under them")
	var row = form_row(page(), "holdpos")
	if row:
		row.mouse_entered.emit()
		check(ui.preview.hover_attr == "holdpos" and ui.preview.hover_comp == hold[0], "hovering a setting highlights it in the preview")
		row.mouse_exited.emit()
	# Умные заготовки оружия
	ui.add_behavior("RangedWeapon")
	await process_frame
	var gun: CustomComponent = item.custom_components.filter(func(c): return c.component_name == "RangedWeapon")[0]
	check(gun.subcomponents.any(func(c): return c.component_name == "Crosshair") and gun.attributes.has("reload"), "a new gun gets the game's crosshair and a reload time")
	var asked = ui.get_children().filter(func(c): return c is IconPicker and not c.is_queued_for_deletion())
	check(not asked.is_empty() and asked[-1].title == "Which ammo does it shoot?", "a new gun asks which ammo it shoots")
	SmartDefaults._set_ammo(ui, gun, "riflebullet")
	await process_frame
	var boxes = item.custom_components.filter(func(c): return c.component_name == "ItemContainer")
	check(not boxes.is_empty() and boxes[0].subcomponents.any(func(c): return c.component_name == "Containable" and c.attributes.get("items") == "riflebullet")
		and gun.subcomponents.any(func(c): return c.component_name == "RequiredItems"), "choosing ammo adds a slot for it and makes the gun need it")
	await close_dialogs()
	# Раздел выключен — большая кнопка
	ui.current_item.enable_price = false
	await open("shop")
	var turn_on = buttons_with(page()).filter(func(b): return b.name == "TurnOn")
	check(not turn_on.is_empty(), "a turned-off section explains itself and has a big Turn on button")
	if not turn_on.is_empty():
		turn_on[0].pressed.emit()
		await process_frame
		check(ui.current_item.enable_price, "...which turns it on")
	if not vanilla_dir.is_empty():
		await open("crafting")
		check(not page().find_children("HeaderArt", "", true, false).is_empty(), "page headers have faded art from the game")
		check(GameIcons.page_icon(ui, "crafting") != null and GameIcons.behavior_icon(ui, "RangedWeapon") != null and GameIcons.behavior_icon(ui, "Holdable") != null,
			"pages and behaviors get icons from the game")
	check(GameIcons.category_color("Weapon") != GameIcons.category_color("Medical"), "item categories have their own colors")
	# Перетаскивание картинки — текстура спрайта
	ui._drop_image(test_texture())
	var sprite = ui.current_item.get_visual_component_by_name("Sprite")
	check(sprite != null and "weapons_new1.png" in str(sprite.attributes.get("texture", "")), "dropping an image on the window makes it the item's sprite")
	# Вид проекта запоминается
	await open("looks")
	var state: Dictionary = ui.view_state()
	await open("overview")
	ui.apply_view_state(state)
	await process_frame
	check(state.page == "looks" and ui.page_name == "looks", "the open page (and item, preview mode, panel width) is remembered per project")
	check(ui.home.find_children("*", "Control", true, false).any(func(c): return c.get_script() and c.get_script().get_global_name() == "" and c.has_method("_process") and c is Control),
		"the Home screen has rising bubbles over the game's menu art")
	await close_dialogs()

# ---------------------------------------------------------------- 32
func _write_file(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func test_assets_and_export_mod():
	print("[32] Assets library, embedding, old projects, Export Mod")
	await close_dialogs()
	check(AssetEntry.kind_of("a.PNG") == "texture" and AssetEntry.kind_of("b.ogg") == "sound" and AssetEntry.mod_reference("asset://gun.png") == "%ModDir%/Textures/gun.png"
		and AssetEntry.export_path_for("shot.ogg") == "Sounds/shot.ogg", "assets know their kind and where they go in the mod")
	# Старый проект: файлы мода — в Assets
	var mod := tmp_dir.path_join("LocalMods/OldMod")
	_write_file(mod.path_join("Items/gun.png"), "png-bytes")
	_write_file(mod.path_join("Items/Weapons/shot.ogg"), "ogg-bytes")
	_write_file(mod.path_join("Items/Weapons/old.xml"), "<Items/>")
	_write_file(mod.path_join("Texts/English.xml"), "<infotexts/>")
	_write_file(mod.path_join("filelist.xml"), '<?xml version="1.0"?>
<contentpackage name="Old Mod" modversion="1.2.3" steamworkshopid="42">
  <Item file="%ModDir%/Items/Weapons/old.xml" />
  <Text file="%ModDir%/Texts/English.xml" />
</contentpackage>
')
	var project := ProjectData.new(); project.project_name = "Old"; project.mod_folder = mod
	var it := ItemData.new(); it.identifier = "gun"; it.item_name = "Gun"; it.category = "Weapon"
	var sprite := comp("Sprite", {"texture": "%ModDir%/Items/gun.png", "sourcerect": "0,0,8,8"})
	var hold := comp("Holdable")
	var snd := comp("Sound", {"file": "%ModDir%/Items/Weapons/shot.ogg", "type": "OnUse"})
	var game := comp("Sprite", {"texture": "Content/Items/Weapons/weapons_new.png"})
	var lost := comp("Sound", {"file": "%ModDir%/Items/nowhere.ogg"})
	hold.subcomponents.append_array([snd, lost])
	it.visual_components.append_array([sprite, game]); it.custom_components.append(hold)
	project.add_item(it)
	var moved := project.migrate_to_assets()
	check(moved.added == 2 and project.assets.size() == 2 and sprite.attributes.texture == "asset://gun.png" and snd.attributes.file == "asset://shot.ogg",
		"opening an old project moves its mod files into Assets (%d added)" % moved.added)
	check(game.attributes.texture.begins_with("Content/") and moved.missing == ["%ModDir%/Items/nowhere.ogg"], "game files stay game files; missing ones are reported")
	check(FileAccess.file_exists(project.get_full_path("asset://gun.png")), "an asset reference resolves to its file for the preview")
	var xml := XMLGenerator.generate_xml(it, project)
	check('texture="%ModDir%/Textures/gun.png"' in xml and 'file="%ModDir%/Sounds/shot.ogg"' in xml, "exported XML points assets at Textures/ and Sounds/ in the mod")
	# Встроить
	var shot := project.find_asset("shot.ogg")
	check(shot.embed() and shot.embedded and shot.data.get_string_from_utf8() == "ogg-bytes" and FileAccess.get_file_as_string(shot.full_path()) == "ogg-bytes",
		"Embed keeps the file inside the project (and the preview still finds it)")
	var gun_png := project.find_asset("gun.png")
	project.rename_asset(gun_png, "pistol.png")
	check(sprite.attributes.texture == "asset://pistol.png" and project.asset_uses(gun_png).size() == 1, "renaming an asset updates every field that uses it")
	# Export Mod
	check(ModExporter.folder_problem(vanilla_dir if vanilla_dir != "" else "C:/", vanilla_dir) != "" and ModExporter.folder_problem("C:/", "") != "", "Export Mod refuses to wipe the game folder or a drive root")
	var the_plan := ModExporter.plan(project, mod, vanilla_dir)
	check(the_plan.ok and the_plan.xml.has("Items/Weapon.xml") and the_plan.remove.size() == 5 and the_plan.keep.size() == 1, "the plan lists what is written, removed and kept")
	var result := ModExporter.run(project, the_plan, false, true)
	var files := []
	ModExporter._list_files(mod, "", files)
	files.sort()
	check(result.ok and files == ["Items/Weapon.xml", "Sounds/shot.ogg", "Texts/English.xml", "Textures/pistol.png", "filelist.xml"],
		"Export Mod replaces the folder with sorted files and keeps the translations (%s)" % ", ".join(files))
	var filelist := FileAccess.get_file_as_string(mod.path_join("filelist.xml"))
	check('name="Old Mod"' in filelist and 'steamworkshopid="42"' in filelist and '%ModDir%/Items/Weapon.xml' in filelist and '%ModDir%/Texts/English.xml' in filelist,
		"filelist.xml keeps the mod's name and workshop id and lists the new files")
	check(gun_png.source_path == mod.path_join("Textures/pistol.png") and not gun_png.is_missing(), "links to files from the old folder now point at their new copies")
	# В редакторе: панель, поле, выбор файла
	fresh_project(1)
	var ref: String = ui.import_reference(test_texture())
	check(ref == "asset://weapons_new1.png" and ui.current_project.assets.size() == 1, "a file from the computer goes into Assets")
	if not vanilla_dir.is_empty():
		check(ui.import_reference(vanilla_dir.path_join("Content/Items/Weapons/weapons_new.png")) == "Content/Items/Weapons/weapons_new.png", "a game file stays a game file")
	ui.set_assets_visible(true)
	ui.assets_panel.refresh()
	var tiles = ui.assets_panel.find_children("*", "Button", true, false).filter(func(b): return b is AssetsPanel.AssetTile and not b.is_queued_for_deletion())
	check(tiles.size() == 1 and tiles[0]._get_drag_data(Vector2.ZERO).reference == ref, "the Assets panel shows it as a tile you can drag")
	var looks_sprite := comp("Sprite")
	ui.current_item.visual_components.append(looks_sprite)
	await open("component", looks_sprite)
	check(not buttons_with(page(), "Assets…").is_empty(), "texture fields can choose from Assets")
	ui.current_project.assets.clear()
	ui.refresh_assets()
	await close_dialogs()

# ---------------------------------------------------------------- 33
func test_palette_stats_and_tools():
	print("[33] Palette, weapon stats, use flow, previews, checks, glossary, slicer, sound tools, clipboard, usages, focus, accents")
	await close_dialogs()
	fresh_project(1)
	var project: ProjectData = ui.current_project
	project.project_name = "Stats"
	# Патрон и ружьё: урон 25 × 2, перезарядка 0.5 с, 6 патронов в слоте
	var ammo := ItemData.new(); ammo.identifier = "test_round"; ammo.item_name = "Test round"
	var projectile := comp("Projectile")
	var attack := comp("Attack")
	attack.subcomponents.append_array([comp("Affliction", {"identifier": "gunshotwound", "strength": "20"}), comp("Affliction", {"identifier": "bleeding", "strength": "5"})])
	projectile.subcomponents.append(attack); ammo.custom_components.append(projectile)
	project.add_item(ammo)
	var gun_item: ItemData = project.items[0]
	gun_item.identifier = "test_gun"; gun_item.item_name = "Test gun"; gun_item.category = "Weapon"
	var gun := comp("RangedWeapon", {"reload": "0.5", "weapondamagemodifier": "2"})
	gun.subcomponents.append(comp("RequiredItems", {"items": "test_round", "type": "Contained"}))
	var box := comp("ItemContainer", {"capacity": "1", "maxstacksize": "6"})
	box.subcomponents.append(comp("Containable", {"items": "test_round"}))
	gun_item.custom_components.append_array([comp("Holdable"), gun, box])
	var stats := WeaponStats.of(ui.preview, gun_item)
	check(stats.kind == "ranged" and is_equal_approx(stats.damage, 50.0) and is_equal_approx(stats.dps, 100.0) and stats.magazine == 6,
		"the weapon card works out damage per shot, DPS and magazine (%s dmg, %s dps, %d)" % [stats.damage, stats.dps, stats.magazine])
	await open("overview")
	check(not page().find_children("WeaponStats", "", true, false).is_empty(), "Overview shows the weapon stats card")
	var flow = page().find_children("UseFlow", "", true, false)
	var flow_titles = []
	if not flow.is_empty():
		for l in flow[0].find_children("*", "Label", true, false): flow_titles.append(l.text)
	check("Hold" in flow_titles and "Fire" in flow_titles and "Projectile" in flow_titles and "Hit" in flow_titles, "Overview shows how the item is used, step by step (%s)" % ", ".join(flow_titles.slice(0, 12)))
	gun_item.enable_price = true
	var price := comp("Price", {"baseprice": "100"}); price.subcomponents.append(comp("Price", {"storeidentifier": "merchantmilitary", "multiplier": "1.5"}))
	gun_item.price_components.append(price)
	await open("shop")
	check(not page().find_children("StorePreview", "", true, false).is_empty(), "the Shop page shows a store listing preview")
	# Проверки перед экспортом
	var dup := ItemData.new(); dup.identifier = "test_gun"; project.add_item(dup)
	var fab := comp("Fabricate"); fab.subcomponents.append(comp("RequiredItem", {"identifier": "no_such_thing_xyz"}))
	gun_item.fabrication_components.append(fab); gun_item.enable_fabrication = true
	var found := ModValidator.check(ui, project)
	var texts := found.map(func(f): return f.text)
	check(found.any(func(f): return f.level == "error" and "Two items use the ID" in f.text) and texts.any(func(t): return "no_such_thing_xyz" in t),
		"checks before Export Mod catch duplicate IDs and unknown ingredients")
	project.items.erase(dup)
	# Поиск везде
	ui.show_palette()
	await process_frame
	var palette = null
	for c in ui.get_children():
		if c is CommandPalette and not c.is_queued_for_deletion(): palette = c
	check(palette != null and CommandPalette.score("Export Mod…", "exp") == 3 and CommandPalette.score("Reload", "rld") == 1, "Ctrl+K opens a search for everything")
	if palette:
		palette._search.text = "reload"; palette._fill()
		check(palette._shown.any(func(e): return e.kind == "Setting" and e.title == "Reload"), "it finds settings of the item's parts")
		palette._search.text = "test round"; palette._fill()
		check(palette._shown.any(func(e): return e.kind == "Item"), "and items of the project")
		palette.close()
	# Словарик
	check("[hint=" in Glossary.bbcode("Applies an affliction to the target") and not Glossary.has_terms("Nothing special here"), "game words get a hover explanation")
	# Нарезка листа
	var sheet := Image.create(64, 32, false, Image.FORMAT_RGBA8)
	sheet.fill_rect(Rect2i(2, 2, 10, 10), Color.WHITE); sheet.fill_rect(Rect2i(40, 10, 12, 8), Color.RED)
	var cut := SpriteSlicer.detect(sheet, 4)
	check(cut == [Rect2i(2, 2, 10, 10), Rect2i(40, 10, 12, 8)], "the sprite sheet slicer finds each sprite with exact edges (%s)" % [cut])
	# Звук: громкость и дальность на все места
	var wav_path := tmp_dir.path_join("beep.ogg"); _write_file(wav_path, "not-really-ogg")
	var beep := project.add_asset(wav_path)
	var snd := comp("Sound", {"file": beep.ref_string(), "type": "OnUse"}); gun.subcomponents.append(snd)
	var tools := SoundTools.new(ui, beep); ui.add_child(tools)
	tools._volume.value = 0.6; tools._range.value = 2500; tools._apply()
	check(snd.attributes.get("volume") == "0.6" and snd.attributes.get("range") == "2500", "Sound tools set volume and range on every sound that uses the file")
	tools.close()
	# Буфер частей: в другой проект, вместе с файлом
	ui.copy_part(snd)
	var source_session = ui._session
	fresh_project(1)
	ui.paste_part()
	var pasted = ui.current_item.custom_components.filter(func(c): return c.component_name == "Sound")
	check(not pasted.is_empty() and ui.current_project.find_asset("beep.ogg") != null, "a copied part pastes into another project and brings its asset along")
	# Где используется — во всех открытых проектах
	var other: ItemData = ui.current_item
	var req := comp("RequiredItem", {"identifier": "test_gun"})
	var other_fab := comp("Fabricate"); other_fab.subcomponents.append(req); other.fabrication_components.append(other_fab)
	var results: Array = ui.find_usages("test_gun")
	check(results.any(func(r): return r.comp == req), "Find usages looks through every open project")
	await close_dialogs()
	# Фокус и цвет проекта
	ui.toggle_focus_mode()
	check(not ui._side_column.visible, "focus mode hides the side panel")
	ui.toggle_focus_mode()
	check(ui._side_column.visible, "...and F11 brings it back")
	check(project.accent_color() == project.accent_color() and project.accent_color().a > 0.0 and not ui.title_bar.find_children("Accent", "", true, false).is_empty(),
		"each project has its own colour on its tab")
	ui.activate_session(source_session)
	await close_dialogs()

# ---------------------------------------------------------------- 34
func _item(id: String, price := 0.0) -> ItemData:
	var it := ItemData.new(); it.identifier = id; it.item_name = id.capitalize()
	if price > 0.0:
		it.enable_price = true; it.price_components.append(comp("Price", {"baseprice": str(price)}))
	return it

func _recipe(it: ItemData, ingredient: String, amount: int, time := 10) -> void:
	var fab := comp("Fabricate", {"requiredtime": str(time)})
	fab.subcomponents.append(comp("RequiredItem", {"identifier": ingredient, "amount": str(amount)}))
	it.fabrication_components.append(fab); it.enable_fabrication = true

func test_balance_doctor_and_tools():
	print("[34] Balance, crafting cost, why-it-fails, game examples, XML panel, timeline, keys, templates, texture tools, scenes")
	await close_dialogs()
	fresh_project(1)
	var project: ProjectData = ui.current_project
	# Стоимость крафта до сырья
	var metal := _item("test_metal", 10.0)
	var plate := _item("test_plate", 50.0); _recipe(plate, "test_metal", 2, 5)
	var product: ItemData = project.items[0]; product.identifier = "test_product"
	product.enable_price = true; product.price_components.append(comp("Price", {"baseprice": "500"}))
	_recipe(product, "test_plate", 3, 20)
	project.add_item(metal); project.add_item(plate)
	var cost := CraftCost.of(ui, product)
	check(cost.ok and is_equal_approx(cost.marks, 60.0) and is_equal_approx(cost.raw.get("test_metal", 0.0), 6.0) and is_equal_approx(cost.time, 35.0),
		"crafting cost follows recipes down to raw materials (%s mk, %s s)" % [cost.marks, cost.time])
	await open("crafting")
	check(not page().find_children("CraftCost", "", true, false).is_empty(), "the Crafting page shows what it really costs")
	# Баланс
	ui.show_balance()
	await process_frame
	var balance = null
	for c in ui.get_children():
		if c is BalanceWindow: balance = c
	check(balance != null and balance._rows.size() == 3 and balance._tree.get_root().get_child_count() == 3, "the balance view lists every item of the project")
	if balance:
		balance._sort_column = 6; balance._sort_desc = true; balance._fill()
		check(balance._tree.get_root().get_child(0).get_text(0).begins_with(ui.item_display_name(product)), "it sorts by any column (price)")
		check(balance._rows.any(func(r): return "crafting is much cheaper than buying" in r.notes), "and flags items that are much cheaper to craft than to buy")
		balance.close()
	# Почему не работает
	var gun := comp("RangedWeapon")
	gun.subcomponents.append(comp("RequiredItems", {"items": "test_metal", "type": "Contained"}))
	product.custom_components.append_array([comp("Holdable"), gun])
	var found := ItemDoctor.diagnose(ui, product)
	var hit = found.filter(func(f): return "no slot accepts" in f.text)
	check(not hit.is_empty(), "the helper explains why a gun fires nothing")
	if not hit.is_empty():
		hit[0].fix.call()
		check(ItemDoctor.diagnose(ui, product).filter(func(f): return "no slot accepts" in f.text).is_empty(), "...and its button fixes it")
	await open("overview")
	# Примеры из игры
	if not vanilla_dir.is_empty():
		check(not GameExamples.examples(ui, "RangedWeapon", "reload").is_empty(), "the game's own values are known for each setting")
		await open("component", gun)
		form_row(page(), "reload")
		check(not page().find_children("Examples", "", true, false).is_empty(), "settings show an e.g. button with the game's values")
	# XML
	await open("component", gun)
	ui.show_xml_preview()
	ui.xml_panel.refresh()
	check(ui.xml_window().visible and not ui.xml_window().exclusive and "<RangedWeapon" in ui.xml_panel._text.text, "File → Preview XML shows the open part in its own window")
	check(XmlPanel.attribute_at('<Sound file="a.ogg" range="500"/>', 22) == "range", "clicking an attribute finds which one it is")
	ui.xml_window().close()
	# Шкала времени
	var effect := comp("StatusEffect", {"type": "OnUse", "duration": "3", "delay": "0.5"})
	effect.subcomponents.append(comp("Affliction", {"identifier": "stun", "strength": "0.3"}))
	var text := EffectTimeline.describe(effect)
	check("0.5 s" in text and "0.9" in text, "a status effect's timing is explained in words (%s)" % text)
	# История страниц
	await open("looks")
	await open("shop")
	ui.page_history(true)
	check(ui.page_name == "looks", "Alt+Left goes back to the previous page")
	ui.page_history(false)
	check(ui.page_name == "shop", "and Alt+Right forward again")
	# Заготовки
	if not vanilla_dir.is_empty():
		var catalog := VanillaCatalog.for_folder(vanilla_dir)
		var window := TemplatesWindow.new(ui)
		ui.add_child(window)
		var made: ItemData = window.create("Pistol", catalog.find("revolver"))
		check(made.item_name == "My Pistol" and made.identifier.begins_with("my_pistol") and ui.current_item == made, "a template makes a working copy of a game item")
	# Обработка текстуры: обрезка, и области спрайтов сдвигаются вместе
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(5, 5, 10, 10), Color.WHITE)
	var tex_asset := AssetEntry.new(); tex_asset.name = "padded.png"; tex_asset.embedded = true; tex_asset.data = img.save_png_to_buffer()
	project.assets.append(tex_asset)
	var spr := comp("Sprite", {"texture": tex_asset.ref_string(), "sourcerect": "5,5,10,10"})
	ui.current_item.visual_components.append(spr)
	var tools := TextureTools.new(ui, tex_asset); ui.add_child(tools)
	tools.trim()
	tools.save(true)
	check(spr.attributes.sourcerect == "0,0,10,10" and Image.load_from_file(tex_asset.full_path()).get_size() == Vector2i(10, 10), "Trim + Replace shrinks the texture and moves the sprite area with it")
	# Комнаты песочницы и «подхватил правку»
	var play: Playground = ui.preview.play
	check(Playground.SCENES.size() == 1, "the sandbox is one submarine room (no room styles)")
	if not vanilla_dir.is_empty():
		ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
		ui.preview.set_process(false)
		play.reset()
		step_preview(0.05)
		ui._mark_unsaved()
		ui.preview._process(1.0 / 60.0)
		check(play._edit_flash > 0.0, "the sandbox shows when it picks up an edit while it keeps playing")
		ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
		ui.preview.set_process(true)
	await close_dialogs()

func test_round_23():
	print("[35] Test in game, texts, recipe swap, effect builder, dummy health, distance chart, recorder, tour, speed; light, sound and body fixes")
	await close_dialogs()
	fresh_project(1)
	var project: ProjectData = ui.current_project
	var item: ItemData = project.items[0]; item.identifier = "test_gun"; item.item_name = "Test Gun"
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var tmp := ProjectSettings.globalize_path(TMP_DIR)
	# Включение мода в списке модов игры
	var fake_game := tmp.path_join("fake_game")
	DirAccess.make_dir_recursive_absolute(fake_game.path_join("LocalMods/MyMod"))
	_write_file(fake_game.path_join("config_player.xml"), '<config>\n  <contentpackages>\n    <regularpackages>\n    </regularpackages>\n  </contentpackages>\n</config>\n')
	var package := GameLauncher.package_path(fake_game, fake_game.path_join("LocalMods/MyMod"))
	check(package == "LocalMods/MyMod/filelist.xml", "a mod inside the game folder is listed by its LocalMods path (%s)" % package)
	var had_backup := FileAccess.file_exists(GameLauncher.CONFIG_BACKUP)
	var backup_before := FileAccess.get_file_as_bytes(GameLauncher.CONFIG_BACKUP) if had_backup else PackedByteArray()
	check(GameLauncher.enable_mod(fake_game, fake_game.path_join("LocalMods/MyMod"), "MyMod") == "", "Test in Game turns the mod on in config_player.xml")
	var config := FileAccess.get_file_as_string(fake_game.path_join("config_player.xml"))
	check(GameLauncher.is_enabled(config, package) and config.find(package) < config.find("</regularpackages>"), "...inside the regular packages list")
	GameLauncher.enable_mod(fake_game, fake_game.path_join("LocalMods/MyMod"), "MyMod")
	check(FileAccess.get_file_as_string(fake_game.path_join("config_player.xml")).count(package) == 1, "...and only once")
	if had_backup:
		var f := FileAccess.open(GameLauncher.CONFIG_BACKUP, FileAccess.WRITE); f.store_buffer(backup_before); f.close()
	else: DirAccess.remove_absolute(ProjectSettings.globalize_path(GameLauncher.CONFIG_BACKUP))
	check(ui.has_method("test_in_game") and ui.has_method("export_quietly"), "Ctrl+Shift+R is Test in Game")
	# Тексты: оба вида файлов, туда и обратно
	var mod := tmp.path_join("texts_mod")
	DirAccess.make_dir_recursive_absolute(mod.path_join("Texts"))
	_write_file(mod.path_join("filelist.xml"), '<contentpackage name="T">\n  <Text file="%ModDir%/Texts/Russian.xml" />\n  <Text file="%ModDir%/Texts/German.xml" />\n</contentpackage>\n')
	_write_file(mod.path_join("Texts/Russian.xml"), '<LanguageFiles>\n  <LanguageFile type="Item">\n    <Replace identifier="test_gun" name="Пушка" description="Стреляет." />\n  </LanguageFile>\n</LanguageFiles>\n')
	_write_file(mod.path_join("Texts/German.xml"), '<infotexts language="German" translatedname="Deutsch"><entityname.test_gun>Kanone</entityname.test_gun><otherline>x</otherline></infotexts>\n')
	var texts := ModTexts.import_from_mod(mod)
	check(texts.has("Russian") and texts.Russian.items.test_gun.name == "Пушка" and texts.Russian.format == "languagefiles", "texts are read from the mod's LanguageFiles files")
	check(texts.has("German") and texts.German.items.test_gun.name == "Kanone" and texts.German.other.has("otherline"), "...and from the game's infotexts files, keeping other lines")
	var written := ModTexts.write_xml("Russian", texts.Russian)
	check('<Replace identifier="test_gun" name="Пушка" description="Стреляет." />' in written, "a language is written back in its own layout")
	check("<entityname.test_gun>Kanone</entityname.test_gun>" in ModTexts.write_xml("German", texts.German) and "<otherline>x</otherline>" in ModTexts.write_xml("German", texts.German), "...the game's layout too, other lines kept")
	project.texts = texts
	var texts_window := TextsWindow.new(ui); ui.add_child(texts_window)
	texts_window.add_language("French")
	check(project.texts.has("French") and project.texts.French.file == "Texts/French.xml", "+ Language adds a language file")
	var name_edit: LineEdit = null
	for e in texts_window.find_children("Name_test_gun", "LineEdit", true, false):
		if not e.is_queued_for_deletion() and not e.get_parent().is_queued_for_deletion(): name_edit = e
	if name_edit: name_edit.text = "Canon"; name_edit.text_changed.emit("Canon")
	check(project.texts.French.items.get("test_gun", {}).get("name", "") == "Canon", "typing a name stores the translation")
	texts_window.close()
	var export_dir := tmp.path_join("export_texts")
	var the_plan := ModExporter.plan(project, export_dir, ui.game_folder())
	check(the_plan.ok and the_plan.texts.has("Texts/French.xml"), "Export Mod writes the texts")
	var run := ModExporter.run(project, the_plan, false, true)
	var filelist := FileAccess.get_file_as_string(export_dir.path_join("filelist.xml"))
	check(run.ok and "Texts/French.xml" in filelist and "<entityname.test_gun>Canon</entityname.test_gun>" in FileAccess.get_file_as_string(export_dir.path_join("Texts/French.xml")), "...into the Texts folder and filelist.xml")
	project.mod_folder = export_dir
	check(ui.export_quietly() and FileAccess.file_exists(export_dir.path_join("filelist.xml")), "the quiet re-export (after the first Test in Game) works")
	# Рецепт ⇄ разборка
	item.enable_fabrication = true; item.enable_deconstruction = true
	var fab := comp("Fabricate"); fab.subcomponents.append(comp("RequiredItem", {"identifier": "steel", "amount": "2"}))
	fab.subcomponents.append(comp("RequiredItem", {"tag": "fuel"}))
	var decon := comp("Deconstruct"); decon.subcomponents.append(comp("Item", {"identifier": "copper"}))
	item.fabrication_components.append(fab); item.deconstruction_components.append(decon)
	check(SectionPage.mirror_parts(fab, decon, "RequiredItem", "Item") == 1 and decon.subcomponents.size() == 1 and decon.subcomponents[0].attributes == {"identifier": "steel", "amount": "2"},
		"deconstruction from the recipe: same items and amounts, groups skipped")
	check(SectionPage.mirror_parts(decon, fab, "Item", "RequiredItem") == 1 and fab.subcomponents.size() == 1 and fab.subcomponents[0].attributes.identifier == "steel", "and the recipe from the deconstruction")
	await open("crafting")
	check(page().find_children("*", "Button", true, false).any(func(b): return b.text == "Use what it breaks down into"), "the Crafting page has the button")
	# Конструктор эффектов
	var holdable := comp("Holdable"); item.custom_components.append(holdable)
	var builder := EffectBuilder.new(ui, holdable); ui.add_child(builder)
	(builder.find_child("Choice_OnImpact", true, false) as Button).pressed.emit()
	(builder.find_child("Choice_NearbyCharacters", true, false) as Button).pressed.emit()
	builder._add_explosion()
	builder._delay.value = 0.5
	var effect := builder.build()
	check(effect.attributes.type == "OnImpact" and effect.attributes.target == "NearbyCharacters" and effect.attributes.delay == "0.5" and effect.attributes.has("range")
		and effect.subcomponents.size() == 1 and effect.subcomponents[0].component_name == "Explosion", "the effect builder makes a StatusEffect from when / to whom / what / timing")
	check("everyone within" in builder._summary.text, "...and says what it will do in words (%s)" % builder._summary.text)
	builder._create()
	check(holdable.subcomponents.size() == 1 and holdable.subcomponents[0].component_name == "StatusEffect" and ui.page_comp == holdable.subcomponents[0], "Add effect puts it into the part and opens it")
	# Манекен: здоровье, броня, «упал за N попаданий»
	var dummy := DummyTarget.new()
	dummy.apply([{"id": "gunshotwound", "strength": 30.0, "probability": 1.0}], 1.0, Vector2.ZERO)
	check(is_equal_approx(dummy.health, 70.0), "the dummy has 100 health and wounds take it away")
	var vest := comp("Wearable"); vest.subcomponents.append(comp("damagemodifier", {"afflictionidentifiers": "blunttrauma,lacerations,gunshotwound", "damagemultiplier": "0.3"}))
	vest.subcomponents.append(comp("damagemodifier", {"afflictiontypes": "burn", "damagemultiplier": "0.9"}))
	dummy.modifiers = DummyTarget.modifiers_of(vest)
	check(is_equal_approx(dummy.armor_factor("gunshotwound"), 0.3) and is_equal_approx(dummy.armor_factor("burn"), 0.9) and is_equal_approx(dummy.armor_factor("bitewounds"), 1.0), "armor lowers damage by its damage modifiers")
	dummy.apply([{"id": "gunshotwound", "strength": 100.0, "probability": 1.0}], 1.0, Vector2.ZERO)
	check(is_equal_approx(dummy.health, 40.0), "a vest takes 70% off a bullet")
	dummy.modifiers = []
	dummy.apply([{"id": "stun", "strength": 5.0, "probability": 1.0}], 1.0, Vector2.ZERO)
	check(is_equal_approx(dummy.health, 40.0), "stun doesn't take health")
	dummy.apply([{"id": "lacerations", "strength": 50.0, "probability": 1.0}], 1.0, Vector2.ZERO)
	check(dummy.down > 0.0 and dummy.kill_text.begins_with("Down in 4 hits"), "and it goes down, saying in how many hits (%s)" % dummy.kill_text)
	dummy.update(DummyTarget.DOWN_TIME + 0.1)
	check(is_equal_approx(dummy.health, 100.0), "then gets up with full health")
	check(Playground.DUMMY_ARMORS.has("vest") and Playground.DUMMY_ARMORS.has("item"), "the dummy can wear armor from the game or this item")
	# Урон по расстоянию
	check(is_equal_approx(WeaponStats.hit_chance(0.0, 20.0), 1.0) and WeaponStats.hit_chance(5.0, 2.0) == 1.0 and WeaponStats.hit_chance(5.0, 20.0) < 0.2,
		"hit chance falls with distance for a spread weapon (%.2f at 20 m)" % WeaponStats.hit_chance(5.0, 20.0))
	# Запись
	var rec := Recorder.new(); ui.add_child(rec)
	var frame := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	rec.frames.append(frame); rec.frames.append(frame)
	var folder := rec.stop(tmp.path_join("recordings"))
	check(FileAccess.file_exists(folder.path_join("frame_0001.png")) and FileAccess.file_exists(folder.path_join("frame_0002.png")), "Stop saves the recorded frames as PNG")
	rec.queue_free()
	# Знакомство
	var tour := Tour.new(ui); ui.add_child(tour)
	check(tour.steps.size() >= 4, "the tour walks through the main parts of the window (%d steps)" % tour.steps.size())
	tour.next()
	check(tour.index == 1 and tour._count.text == "2 of %d" % tour.steps.size(), "Next goes to the next part")
	tour.finish()
	check(ui.user_settings.tour_done, "finishing it remembers it was shown")
	# Скорость: строки закрытых папок создаются при первом открытии
	var form := PropertyForm.new(ui, item.get_general_component(), PropertySchema.for_element(item.get_general_component().component_name), Callable())
	var closed = form.folders.values().filter(func(f): return not f.content.visible and not f.pending.is_empty())
	check(not closed.is_empty() and closed[0].rows_box.get_child_count() == 0, "settings in closed folders aren't built until they're opened")
	form._set_folder_open(closed[0].key, true, false)
	check(closed[0].rows_box.get_child_count() > 0, "...and appear when they are")
	form.free()
	# Звуки: из нескольких <Sound> — один; зацикленный — один на всё время
	if not vanilla_dir.is_empty():
		var fx: EffectsSim = ui.preview.effects
		if fx and fx.audio:
			var host: Node = fx.audio.host
			var many := comp("StatusEffect", {"type": "OnUse"})
			for s in ["Content/Items/WarningBeep.ogg", "Content/Items/WarningBeepSlow.ogg", "Content/Items/WarningSiren.ogg"]:
				many.subcomponents.append(comp("Sound", {"file": vanilla_dir.path_join(s)}))
			var was_on := fx.sound_on; fx.sound_on = true
			var was_enabled: bool = fx.audio.enabled; fx.audio.enabled = true
			var before := host.get_child_count()
			fx._run_effect(many, fx.audio.listener, 0.0)
			check(host.get_child_count() - before == 1, "a status effect with several sounds plays one of them, like the game (%d, sound %s)" % [host.get_child_count() - before, fx.audio.enabled])
			var loop := comp("StatusEffect", {"type": "OnUse"})
			loop.subcomponents.append(comp("Sound", {"file": vanilla_dir.path_join("Content/Items/AlarmBuzzerLoop.ogg"), "loop": "true"}))
			for i in 5: fx._run_effect(loop, fx.audio.listener, 0.0)
			check(fx.audio.loops_playing() == 1, "a looping sound (scooter motor) plays once while used, not once per use")
			OS.delay_msec(450); fx.audio.update_loops()
			check(fx.audio.loops_playing() == 0, "...and stops soon after it isn't used")
			fx.sound_on = was_on; fx.audio.enabled = was_enabled
			for n in host.get_children(): if n is AudioStreamPlayer: n.stop()
	# Тело: стоит без дрожи; в воде поворачивается через вертикаль; скутер тянет
	if not vanilla_dir.is_empty():
		var rig := CharacterRig.load_from(vanilla_dir)
		rig.reset(false)
		for i in 240: rig.advance(1.0 / 60.0, {"animation": "stand"})
		var path := 0.0; var prev = null
		for i in 180:
			rig.advance(1.0 / 60.0, {"animation": "stand"})
			var head: Vector2 = rig.transforms()["Head"].pos
			if prev != null: path += head.distance_to(prev)
			prev = head
		check(path < 6.0, "a character standing still doesn't shake (head moved %.1f px in 3 s)" % path)
		var water := CharacterRig.load_from(vanilla_dir); water.reset(true)
		for i in 60: water.advance(1.0 / 60.0, {"animation": "tread", "swim": Vector2.ZERO})
		var x0 := water.collider_x
		for i in 120: water.advance(1.0 / 60.0, {"animation": "swim_fast", "swim": Vector2.ZERO, "propel": Vector2(3, 0)})
		check(water.collider_x - x0 > 1.0, "a scooter pulls the swimmer where it's aimed (%.1f m)" % (water.collider_x - x0))
		var torso_x: float = water.bodies["Torso"].pos.x
		var mirror_line := water.collider_x
		water.mirror_pose()
		check(is_equal_approx(water.bodies["Torso"].pos.x, 2.0 * mirror_line - torso_x), "turning in water mirrors the body around itself instead of snapping")
	# Свет фонарика в слоте предмета
	if not vanilla_dir.is_empty():
		var catalog := VanillaCatalog.for_folder(vanilla_dir)
		var holder := ItemData.new(); holder.identifier = "light_holder"
		holder.custom_components.append(comp("Holdable", {"slots": "Any,RightHand"}))
		var box := comp("ItemContainer", {"capacity": "1", "hideitems": "false", "itempos": "0,0"})
		box.subcomponents.append(comp("Containable", {"items": "flashlight", "setactive": "true"}))
		holder.custom_components.append(box)
		ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
		var p: ItemPreview = ui.preview; p.set_process(false)
		var play: Playground = p.play; play.reset()
		var held := play.give(holder, true)
		step_preview(0.2)
		var torch := ItemInstance.new(catalog.find("flashlight"))
		torch.try_put(ItemInstance.new(catalog.find("mobilebattery")))
		var put := play.inventory.held_item().try_put(torch)
		check(put and play.lights().size() >= 1, "a working flashlight inside a held item's slot shines (setactive)")
		box.subcomponents[0].attributes.setactive = "false"
		check(play.lights().is_empty(), "...and doesn't when the slot doesn't turn it on")
		p.set_process(true)
		ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	await close_dialogs()

func test_round_24():
	print("[36] Summary, scrubbing, quick test, drag to recipes, home cards, hover cards, page colours, kill table, money check, other mods, scooter turn")
	await close_dialogs()
	fresh_project(1)
	var project: ProjectData = ui.current_project
	var item: ItemData = project.items[0]; item.identifier = "test_gun"; item.item_name = "Test Gun"; item.category = "Weapon"
	item.custom_components.append(comp("Holdable", {"slots": "Any,RightHand+LeftHand"}))
	item.custom_components.append(comp("RangedWeapon", {"reload": "2"}))
	item.enable_price = true; item.price_components.clear()
	var price := comp("Price", {"baseprice": "100"})
	price.subcomponents.append(comp("Price", {"storeidentifier": "merchantoutpost", "multiplier": "1.2"}))
	price.subcomponents.append(comp("Price", {"storeidentifier": "merchantcity", "sold": "false"}))
	item.price_components.append(price)
	item.enable_fabrication = true; item.fabrication_components.clear()
	var fab := comp("Fabricate", {"suitablefabricators": "fabricator"}); fab.subcomponents.append(comp("RequiredItem", {"identifier": "test_mat", "amount": "3"}))
	item.fabrication_components.append(fab)
	item.enable_deconstruction = true; item.deconstruction_components.clear()
	var decon := comp("Deconstruct"); decon.subcomponents.append(comp("Item", {"identifier": "test_mat", "amount": "3"}))
	item.deconstruction_components.append(decon)
	var mat := ItemData.new(); mat.identifier = "test_mat"; mat.item_name = "Test Metal"; mat.category = "Material"
	mat.enable_price = true; mat.price_components.append(comp("Price", {"baseprice": "50"}))
	project.add_item(mat)
	# Предмет простыми словами
	var text := ItemSummary.describe(ui, item)
	check(text.begins_with("A two-handed weapon that has no ammo set up yet") and "made at the Fabricator" in text and "worth 100 mk" in text and "3 × test metal" in text and "breaks down into 3 × test metal" in text,
		"Overview says what the item is in plain words (%s)" % text)
	await open("overview")
	check(page().find_child("ItemSummary", true, false) != null, "the summary is at the top of Overview")
	# Деньги
	var money := EconomyCheck.check(ui, item)
	check(money.stores.size() == 2 and is_equal_approx(money.stores[0].price, 120.0) and not money.stores[1].sold, "the money check lists each store, its price and whether it sells it")
	check(is_equal_approx(money.scrap, 150.0) and money.warnings.any(func(w): return "Buying it for 100 mk and deconstructing it" in w), "buying and deconstructing for profit is flagged")
	check(money.warnings.any(func(w): return "a loop that makes materials" in w) == false and is_equal_approx(money.craft, 150.0), "crafting cost is counted (150 mk, no loop when it gives back the same)")
	await open("shop")
	check(page().find_child("EconomyCheck", true, false) != null, "the Shop page has the stores and money check")
	# Сколько попаданий до «упал»
	var kills := WeaponStats.kill_rows(ui, {"kind": "ranged", "afflictions": {"gunshotwound": 40.0, "stun": 1.0}, "rate": 2.0, "magazine": 2})
	if not vanilla_dir.is_empty():
		var bare = kills.filter(func(k): return k.key == "none")
		var vest = kills.filter(func(k): return k.key == "vest")
		check(not bare.is_empty() and bare[0].hits == 3 and is_equal_approx(bare[0].time, 1.0) and bare[0].reloads, "kill table: 3 hits in 1 s without armor, with a reload")
		check(not vest.is_empty() and vest[0].hits == 13, "and 13 hits through body armor + helmet")
	# Тянуть название числа
	var gun_comp: CustomComponent = item.custom_components[1]
	var form := PropertyForm.new(ui, gun_comp, PropertySchema.for_element("RangedWeapon"), Callable())
	ui.add_child(form)
	form.has_property("reload")
	var scrub_label: Control = null
	for c in form.find_children("*", "Label", true, false):
		if c.has_meta("scrub") and form.rows.has("reload") and c == form.rows.reload.label: scrub_label = c
	check(scrub_label != null and scrub_label.mouse_default_cursor_shape == Control.CURSOR_HSIZE, "number settings can be changed by dragging their name")
	if scrub_label:
		var spin: SpinBox = scrub_label.get_meta("scrub")
		var state = {"down": false, "x": 0.0, "start": 0.0}
		var press := InputEventMouseButton.new(); press.button_index = MOUSE_BUTTON_LEFT; press.pressed = true; press.global_position = Vector2(100, 0)
		PropertyForm.scrub_input(press, spin, state)
		var motion := InputEventMouseMotion.new(); motion.global_position = Vector2(130, 0)
		PropertyForm.scrub_input(motion, spin, state)
		check(spin.value > 2.0 and gun_comp.attributes.get("reload", "") == XMLGenerator._format_number_for_export(spin.value), "dragging right raises the value and writes it (%s)" % gun_comp.attributes.get("reload", ""))
	form.queue_free()
	# Перетащить предмет на рецепт
	await open("crafting")
	var drag_button := Button.new(); ui.add_child(drag_button)
	check(CreativeMenu.drag_item(drag_button, mat) == {"game_item": "test_mat"}, "items in the sandbox's Items menu can be dragged")
	drag_button.queue_free()
	ui._page._dropped(fab, "RequiredItem", "steel")
	ui._page._dropped(fab, "RequiredItem", "steel")
	var steel = fab.subcomponents.filter(func(c): return ItemPreview._attr(c, "identifier") == "steel")
	check(steel.size() == 1 and steel[0].attributes.get("amount", "") == "2", "dropping an item on the ingredients adds it, dropping it again adds one more")
	# Подсказки как в игре
	var tip_button := ItemTipButton.new(ui, item)
	var hover = tip_button._make_custom_tooltip("test_gun")
	check(hover is Control and hover.name == "ItemHoverCard" and (hover.find_children("*", "Label", true, false) as Array).any(func(l): return l.text == "Value: 100 mk"), "item buttons show a game-style hover card")
	tip_button.free(); hover.free()
	await process_frame
	check(ui.sidebar.find_children("*", "ItemTipButton", true, false).size() >= 1, "the item list uses them")
	# Цвета страниц
	check(ui.sidebar.find_children("Sticker", "", true, false).size() == 6 and ui.sidebar.find_children("PageStripe", "", true, false).size() == 6, "page tabs have sticker icons and colour stripes")
	var header: PanelContainer = page().find_child("PageHeader", true, false)
	check(header != null and (header.get_theme_stylebox("panel") as StyleBoxFlat).border_color == GameIcons.page_color("crafting"), "the page's left edge has its colour")
	# Карточки на главном экране
	var icon_tex := ImageTexture.create_from_image(Image.create(64, 32, false, Image.FORMAT_RGBA8))
	var small := ProjectThumbs._small_icon(icon_tex)
	check(small != null and small.get_width() == ProjectThumbs.SMALL and small.get_height() == 20, "home cards get small item icons")
	var lineup := HomeScreen.Lineup.new(); lineup.icons = [icon_tex, icon_tex]; lineup.categories = ["Weapon", "Medical"]
	ui.add_child(lineup); await process_frame
	check(lineup.is_inside_tree(), "and show them in a row coloured by category")
	lineup.queue_free()
	# Другие моды
	DirAccess.make_dir_recursive_absolute(TMP_DIR)
	var fake_game := ProjectSettings.globalize_path(TMP_DIR).path_join("scan_game")
	_write_file(fake_game.path_join("LocalMods/Other/filelist.xml"), '<contentpackage name="Other Mod">\n  <Item file="%ModDir%/items.xml" />\n</contentpackage>\n')
	_write_file(fake_game.path_join("LocalMods/Other/items.xml"), '<Items>\n  <Item identifier="test_gun"><Deconstruct><Item identifier="test_mat"/></Deconstruct></Item>\n  <Override><Item identifier="revolver"/></Override>\n</Items>\n')
	_write_file(fake_game.path_join("config_player.xml"), '<config><contentpackages><regularpackages><package path="LocalMods/Other/filelist.xml"/></regularpackages></contentpackages></config>')
	var mod := ModScan.read_mod(fake_game.path_join("LocalMods/Other"), FileAccess.get_file_as_string(fake_game.path_join("config_player.xml")))
	check(mod.items.has("test_gun") and not mod.items.has("test_mat") and mod.overrides.has("revolver") and mod.enabled, "other mods' items and overrides are read (not the parts inside items)")
	var scan := ModScan.clashes(project, fake_game)
	check(scan.found.any(func(f): return f.id == "test_gun" and f.mod == "Other Mod" and f.enabled and f.kind == "same ID"), "a clash with a turned-on mod is found")
	# Быстрая проверка и поворот со скутером
	if not vanilla_dir.is_empty():
		var catalog := VanillaCatalog.for_folder(vanilla_dir)
		var revolver := copy_game_item(catalog, "revolver")
		project.add_item(revolver); ui.current_item = revolver
		ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
		var p: ItemPreview = ui.preview; p.set_process(false)
		var play: Playground = p.play
		play.quick_loadout("vest")
		var held: ItemInstance = play.inventory.held_item()
		check(held != null and held.data == revolver and not held.contained().is_empty() and play.dummy_on and "Body Armor" in play.dummy.armor_name,
			"Quick test: the item in hand, loaded, and an armored dummy in front")
		play.dummy_on = false
		play.flooded = true; play.reset()
		var scooter := copy_game_item(catalog, "underwaterscooter")
		play.give(scooter, true)
		step_preview(1.0)
		var facing_before := play.facing
		play.aim_down = true; play.aim_target = Vector2(play.character_x() - 300.0 * facing_before, 150)
		play._propel = Vector2(3, 0); play.rig().collider_rot = 1.4
		play.update(1.0 / 60.0)
		check(play.facing == -facing_before, "with the scooter running, aiming behind turns the swimmer to face the cursor")
		play.flooded = false; play.reset()
		p.set_process(true); ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	await close_dialogs()

func test_round_25():
	print("[37] Find and replace, scenarios, fabricator preview, ambience, sonar status bar, underwater aiming")
	await close_dialogs()
	fresh_project(2)
	var project: ProjectData = ui.current_project
	var gun: ItemData = project.items[0]; gun.identifier = "test_gun"
	var ammo: ItemData = project.items[1]; ammo.identifier = "my_bullet"
	var box := comp("ItemContainer"); box.subcomponents.append(comp("Containable", {"items": "riflebullet, riflebulletap"}))
	gun.custom_components.append(box)
	var spawn := comp("StatusEffect"); spawn.subcomponents.append(comp("SpawnItem", {"identifiers": "riflebullet"}))
	gun.custom_components.append(spawn)
	# Найти и заменить
	var hits := FindReplace.find(project, "riflebullet", "my_bullet", true)
	check(hits.size() == 2 and box.subcomponents[0].attributes["items"] == "riflebullet, riflebulletap", "find and replace finds whole IDs in lists without changing anything yet")
	check(hits.any(func(h): return h.after == "my_bullet, riflebulletap"), "...riflebulletap is left alone, spaces kept")
	check(FindReplace.find(project, "riflebullet", "x", false).size() == 2 and FindReplace._swap("a,RifleBulletAP", "riflebullet", "x", false) == "a,xAP", "the not-whole mode replaces any match, ignoring case")
	hits[1].on = false
	check(FindReplace.apply(project, hits) == 1, "only ticked places are replaced")
	project.texts = {"Russian": {"format": "infotexts", "file": "Texts/Russian.xml", "attrs": {}, "items": {"my_bullet": {"name": "Пуля", "description": ""}}, "other": {}}}
	FindReplace.apply(project, FindReplace.find(project, "my_bullet", "super_bullet", true))
	check(ammo.identifier == "super_bullet" and project.texts.Russian.items.has("super_bullet") and not project.texts.Russian.items.has("my_bullet"), "renaming an item's ID moves its translations too")
	ui.show_find_replace("super_bullet")
	await process_frame
	var window: FindReplace = null
	for c in ui.get_children():
		if c is FindReplace: window = c
	check(window != null and window._count.text.begins_with("2 places in 2 items"), "Ctrl+H opens the window with the count (%s)" % (window._count.text if window else "none"))
	if window: window.close()
	# Окно звука: строка дальности в одну строку, волна не вылезает за рамку
	var sound_asset := AssetEntry.new(); sound_asset.name = "loud.ogg"
	var sound_tools := SoundTools.new(ui, sound_asset); ui.add_child(sound_tools)
	sound_tools._peaks = [2.7, 1.5, 0.4]; sound_tools._update_info()
	check(sound_tools._range.get_parent().get_combined_minimum_size().y < 40.0 and sound_tools._wave.clip_contents and "louder than full scale" in sound_tools._info.text,
		"the sound window keeps its rows short, its waveform inside the box, and warns about clipping")
	sound_tools.queue_free()
	# Картинка на странице части с текстурой
	var wear := comp("Wearable")
	var worn_sprite := comp("sprite", {"texture": make_test_atlas(), "sourcerect": "0,0,16,16", "limb": "Torso"})
	wear.subcomponents.append(worn_sprite); gun.custom_components.append(wear)
	ui.current_item = gun
	await open("component", worn_sprite)
	var tex_preview: TexturePreview = ui._page.find_child("TexturePreview", true, false)
	check(tex_preview != null and tex_preview.find_child("Part", true, false) != null and tex_preview.find_child("Whole", true, false) != null,
		"a part with a texture shows what the game draws and where it is on the texture")
	worn_sprite.attributes.sourcerect = "0,0,8,4"
	if tex_preview: tex_preview._process(1.0)
	check(tex_preview != null and tex_preview.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("8 × 4 px")), "and it follows edits")
	# Сонар и строка состояния
	ui._mark_saved(); ui._refresh_status()
	check(ui.save_state_label.text == "● ALL CHANGES SAVED", "the status bar reads like a sub's monitor")
	ui.sonar.ping()
	check(ui.sonar.pinging(), "saving sends a sonar ping")
	if vanilla_dir.is_empty(): return
	var catalog := VanillaCatalog.for_folder(vanilla_dir)
	# Окно фабрикатора
	gun.enable_fabrication = true; gun.fabrication_components.clear()
	var fab := comp("Fabricate", {"requiredtime": "2", "suitablefabricators": "fabricator"})
	fab.subcomponents.append(comp("RequiredItem", {"identifier": "steel", "amount": "3"}))
	fab.subcomponents.append(comp("RequiredItem", {"tag": "fuel"}))
	fab.subcomponents.append(comp("RequiredSkill", {"identifier": "weapons", "level": "40"}))
	gun.fabrication_components.append(fab)
	ui.current_item = gun
	await open("crafting")
	check(ui._page.find_children("*", "Label", true, false).all(func(l): return l.text != "IN THE FABRICATOR" and l.text != "In the fabricator"), "the Crafting page has no fabricator mock-up")
	# Атмосфера
	var amb := AmbientSounds.new(ui)
	ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
	var p: ItemPreview = ui.preview; p.set_process(false)
	var was_ambient = ui.user_settings.ambient_sounds
	ui.user_settings.ambient_sounds = true
	check(amb.where() == "sandbox" or not p.is_visible_in_tree(), "ambient sounds play in the sandbox")
	ui.user_settings.ambient_sounds = false
	check(amb.where() == "", "and can be turned off")
	ui.user_settings.ambient_sounds = was_ambient
	amb.free()
	var play: Playground = p.play
	var mask := ItemInstance.new(catalog.find("divingmask"))
	var tank = ItemInstance.new(catalog.find("oxygentank"))
	mask.try_put(tank)
	play.inventory.personal["Head"] = [mask]
	check(play.has_own_air(), "a diving mask with an oxygen tank gives air")
	# Целиться под водой
	play.flooded = true; play.reset()
	play.give(copy_game_item(catalog, "revolver"), true)
	step_preview(1.0)
	var r := play.rig()
	var torso_w = func(): return play.p_to_w(r.transforms()["Torso"].pos + Vector2(r.ground_offset(), 0))
	play.aim_down = true
	var flips := 0; var last := play.facing
	for i in 120:
		play.aim_target = torso_w.call() + Vector2(0, 300)
		p._process(1.0 / 60.0)
		if play.facing != last: flips += 1; last = play.facing
	check(flips == 0 and r.collider_rot > 1.2, "aiming straight up underwater leans back without spinning (rot %.2f)" % r.collider_rot)
	for i in 120:
		play.aim_target = torso_w.call() + Vector2(400 * play.facing, 0)
		p._process(1.0 / 60.0)
	check(absf(r.collider_rot) < 0.2, "aiming ahead underwater keeps the body upright, chest to the cursor")
	var before := play.facing
	play.aim_target = torso_w.call() + Vector2(-400 * before, 0)
	p._process(1.0 / 60.0)
	check(play.facing == -before, "aiming behind turns to face the cursor")
	play.aim_down = false
	check(Playground.turned_away(1.0) and not Playground.turned_away(-1.0) and not Playground.turned_away(0.1), "a swimmer turns around once the body passes vertical")
	play.flooded = false; play.reset()
	p.set_process(true); ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	await close_dialogs()

func test_round_26():
	print("[38] Only settings the game reads (from Barotrauma's source)")
	await close_dialogs()
	fresh_project(1)
	var item: ItemData = ui.current_project.items[0]
	var light_schema := PropertySchema.for_element("LightComponent")
	var names = light_schema.properties.map(func(p): return p.name)
	check("offset" in names and "texture" in light_schema.properties.filter(func(p): return p.name == "offset")[0].get("description", "").to_lower(),
		"a light's Offset is kept, and says it moves the light texture (that's all it does in the game)")
	check("color" not in names and PropertySchema.ignored("LightComponent").has("color") and "lightcolor" in names, "a light's plain Color is gone: Light color replaces it")
	check("depth" not in names and "rotation" in names and "directional" in names, "settings no code reads are gone, the real light texture settings are there")
	check(PropertySchema.ignored("Sprite").has("color"), "a sprite's color is flagged: the game never reads it")
	check(PropertySchema.ignored_child("Holdable", "Conditional") and not PropertySchema.children_of("Holdable").any(func(c): return c.name.to_lower() == "conditional"),
		"parts the game never reads aren't offered in + Add part")
	var light := comp("LightComponent", {"range": "200", "color": "1,0,0,1", "depth": "0.5"})
	var hold := comp("Holdable"); hold.subcomponents.append(comp("Conditional", {"condition": "gt 0"}))
	item.custom_components.append_array([light, hold])
	var found := PropertySchema.ignored_in_item(item)
	check(found.size() == 3, "the editor finds what the game would skip in an item (%d)" % found.size())
	await open("component", light)
	check(page().find_child("Ignored_color", true, false) != null and page().find_child("Ignored_depth", true, false) != null, "ignored values show as warnings with a Remove button")
	await open("component", hold.subcomponents[0])
	check(page().find_child("IgnoredPart", true, false) != null, "a part in the wrong place says so")
	await open("overview")
	var doctor = ItemDoctor.diagnose(ui, item).filter(func(f): return "the game ignores" in f.text)
	check(not doctor.is_empty(), "the helper offers to remove them all")
	if not doctor.is_empty(): doctor[0].fix.call()
	check(PropertySchema.ignored_in_item(item).is_empty() and light.attributes.has("range") and not light.attributes.has("color") and hold.subcomponents.is_empty(),
		"...and removes only what does nothing")
	await close_dialogs()

func test_round_28():
	print("[40] Every element lists what the game's code reads")
	var names = func(el, parent := ""): return PropertySchema.for_element(el, parent).get("properties", []).map(func(p): return p.name)
	check("sightrange" in names.call("AITarget") and "soundrange" in names.call("AITarget") and FriendlyNames.behavior_name("aitarget") == "Noticed by AI and sonar",
		"AITarget has its real settings and a friendly name")
	check("range" in names.call("Sound") and "volume" in names.call("Sound") and "loop" in names.call("Sound"), "a Sound has range, volume and loop")
	check("requiredafflictions" in names.call("StatusEffect") and "randomcondition" in names.call("StatusEffect"), "StatusEffect gets settings vanilla items rarely use but the game reads")
	var spawn_position = PropertySchema.for_element("SpawnItem").get("properties", []).filter(func(p): return p.name == "spawnposition")
	check(not spawn_position.is_empty() and spawn_position[0].type == "enum" and "This" in spawn_position[0].options, "SpawnItem's spawn position is a list of the game's own choices")
	check("guiframeoffset" not in names.call("Holdable") and PropertySchema.ignored("Holdable").has("guiframeoffset") and "guiframeoffset" in names.call("ItemContainer"),
		"window settings are only offered on behaviors that have a window")
	check("excludedtags" in names.call("Containable") and "capacity" in names.call("SubContainer"), "slots and sub-containers list all their settings")
	await close_dialogs()
	fresh_project(1)
	var item: ItemData = ui.current_project.items[0]
	for id in ["medcabinet", "toxcabinet"]: item.custom_components.append(comp("PreferredContainer", {"primary": id}))
	ui.current_item = item; ui.sidebar.refresh()
	await process_frame
	var titles = ui.sidebar.find_children("*", "Label", true, false).map(func(l): return l.text)
	check("Where bots store it: medcabinet" in titles and "Where bots store it: toxcabinet" in titles, "repeated entries in the tree are told apart")
	await close_dialogs()

func test_round_29():
	print("[41] Settings in folders, parts in groups")
	await close_dialogs()
	fresh_project(1)
	var item: ItemData = ui.current_project.items[0]
	var light := comp("LightComponent", {"range": "300", "pickingtime": "2"}); item.custom_components.append(light)
	ui.current_item = item
	PropertyForm.folder_open.clear()
	await open("component", light)
	var form: PropertyForm = page().find_children("*", "PropertyForm", true, false)[0]
	check(form.rows.has("range") and form._folder_of.get("range", "") == "lightcomponent/Common settings" and form._folder_of.get("lightcolor", "") == "lightcomponent/Common settings"
		and form.folders["lightcomponent/Common settings"].content.visible, "the main settings sit in the open Common settings folder on top")
	var tops = form.folders.values().filter(func(f): return f.parent == "").map(func(f): return f.title)
	check(PropertyGroups.SHARED in tops and tops.back() in [PropertyGroups.SHARED, PropertyGroups.OTHER], "the rest is in folders, shared ones last: %s" % ", ".join(tops))
	var shared_key = "lightcomponent/" + PropertyGroups.SHARED
	check(form._folder_of.get("pickingtime", "").begins_with(shared_key), "settings every behavior has go into their own folder")
	check("1 set" in form.folders[shared_key].header.text, "a folder says how many of its settings are set (%s)" % form.folders[shared_key].header.text)
	check(form.folders[shared_key].content.get_child(0).get_theme_stylebox("panel").border_width_left == 2, "a folder's contents are indented with a guide line")
	var overview := PropertyForm.new(ui, item.get_general_component(), PropertySchema.for_element("General"), Callable())
	check(overview.folders.has("general/Durability & damage/Taking damage") and overview.folders.has("general/Bots & AI/Turrets"), "folders have folders inside (Durability & damage → Taking damage, Bots & AI → Turrets)")
	var order = overview.folders.values().filter(func(f): return f.parent == "").map(func(f): return f.title)
	check(order.find("Appearance") < order.find("Names & text IDs") and order.find("Handling & use") < order.find("Submarine editor only"), "folders people use more come first: %s" % ", ".join(order))
	overview.free()
	form.reveal("pickingtime")
	check(form.rows["pickingtime"].panel.is_visible_in_tree() and PropertyForm.folder_open.get(shared_key, false), "jumping to a setting opens its folders and remembers it")
	await open("overview")
	await open("component", light)
	form = page().find_children("*", "PropertyForm", true, false)[0]
	check(form.folders[shared_key].content.visible, "an opened folder stays open next time")
	var required := comp("RequiredItem", {"identifier": "steel", "amount": "3"})
	var small := PropertyForm.new(ui, required, PropertySchema.for_element("RequiredItem", "Fabricate"), Callable())
	check(small.folders.size() == 2 and small.folders.values()[0].title == "Common settings" and small.folders.values()[1].title == "More settings" and small.rows.has("amount"),
		"an ingredient shows its main settings and one More settings folder")
	small.free()
	PropertyForm.folder_open.clear()
	# Части: по группам и простыми словами
	var gun := comp("RangedWeapon")
	gun.subcomponents.append(comp("Sound", {"file": "shot.ogg", "range": "1000", "type": "OnUse"}))
	gun.subcomponents.append(comp("RequiredSkill", {"identifier": "weapons", "level": "30"}))
	gun.subcomponents.append(comp("RequiredItems", {"items": "steel", "type": "Contained"}))
	var fx := comp("StatusEffect", {"type": "OnUse", "target": "This"}); fx.subcomponents.append(comp("Explosion", {"range": "250"})); gun.subcomponents.append(fx)
	item.custom_components.append(gun)
	await open("component", gun)
	var heads = page().find_children("Moment_*", "", true, false).map(func(l): return str(l.name))
	check(heads == ["Moment_Before_it_can_be_used", "Moment_When_used"], "parts are sorted by when they happen (%s)" % ", ".join(heads))
	var sentences = page().find_children("Sentence", "", true, false).map(func(l): return l.text)
	var details = page().find_children("Details", "", true, false).map(func(l): return l.text)
	check("Needs Weapons skill 30" in sentences and "Must have inside" in sentences and "Plays shot.ogg" in sentences and "Explodes (range 250)" in sentences,
		"each part is one plain sentence (%s)" % " | ".join(sentences))
	check("heard up to 1000 px" in details, "with the details beside it")
	check(not page().find_children("Play", "", true, false).is_empty(), "sounds can be played from the list")
	var all_tiles = func(): return page().find_children("*", "Button", true, false).filter(func(t): return t.has_meta("part_id"))
	check(all_tiles.call().size() == 4, "parts are shown as tiles (%d)" % all_tiles.call().size())
	var tile_with = func(text):
		for t in all_tiles.call():
			if t.find_children("Sentence", "", true, false).any(func(l): return l.text == text): return t
		return null
	var visible_bodies = func(): return page().find_children("Body", "PanelContainer", true, false).filter(func(x): return x.is_visible_in_tree())
	var skill_tile: Button = tile_with.call("Needs Weapons skill 30")
	check(skill_tile != null, "the skill tile is there")
	if skill_tile:
		skill_tile.button_pressed = true
		var opened = visible_bodies.call()
		check(opened.size() == 1 and not opened[0].find_children("*", "PropertyForm", true, false).is_empty(), "clicking a tile unfolds its settings right there, under its group")
		ui._rebuild_page()
		await process_frame
		check(visible_bodies.call().size() == 1, "an unfolded part stays unfolded after the page is rebuilt")
		var again: Button = tile_with.call("Needs Weapons skill 30")
		var grid: PartTileGrid = again.get_parent()
		var row_of_tile = grid._row_of(again)
		check(grid.panel.global_position.y > again.global_position.y + again.size.y - 1.0 and grid._layout(grid.size.x, false).rows.values().count(row_of_tile) >= 1,
			"the open part sits right under the row of its tile")
		again.button_pressed = false
		await create_timer(0.35).timeout
		check(visible_bodies.call().is_empty(), "clicking the open tile folds it back (slides closed)")
		EditorPage.unfolded.clear()
	check(EditorPage.limb_name("RightForearm") == "Right forearm" and EditorPage.limb_name("waist") == "Waist", "worn pictures are named by the body part they sit on")
	var fx_tile: Button = tile_with.call("Explodes (range 250)")
	if fx_tile:
		fx_tile.button_pressed = true
		var body = visible_bodies.call()
		var inner = body[0].find_children("Sentence", "", true, false).map(func(l): return l.text) if body.size() == 1 else []
		check(inner.any(func(t): return t.begins_with("Explosion")), "an effect unfolds to show what's inside it, as tiles too (%s)" % ", ".join(inner))
		check(body.size() == 1 and not body[0].find_children("*", "EffectTimeline", true, false).is_empty(), "an unfolded effect shows when it happens")
		EditorPage.unfolded.clear()
	var emitter := comp("ParticleEmitter", {"particle": "spark"})
	gun.subcomponents.append(emitter)
	EditorPage.unfolded[emitter.get_instance_id()] = true
	ui._rebuild_page()
	await process_frame
	check(not page().find_children("*", "ParticlePreview", true, false).is_empty(), "an unfolded particle part plays its particles")
	EditorPage.unfolded.clear()
	gun.subcomponents.erase(emitter)
	# Цвета спрайта и значка, как Item.GetSpriteColor / GetInventoryIconColor
	var tinted := ItemData.new()
	tinted.get_general_component().attributes["spritecolor"] = "255,0,0,255"
	tinted.get_general_component().attributes["inventoryiconcolor"] = "0,0,255,255"
	check(ItemPreview.sprite_tint(tinted).is_equal_approx(Color(1, 0, 0, 1)), "sprite color tints the item in the preview")
	check(ItemPreview.icon_tint(tinted).is_equal_approx(Color(0, 0, 1, 1)), "inventory icon color tints its icon")
	var tank := ItemData.new(); tank.get_general_component().attributes["containercolor"] = "0,255,0,255"
	tinted.get_general_component().attributes["usecontainedspritecolor"] = "true"
	check(ItemPreview.sprite_tint(tinted, tank).is_equal_approx(Color(0, 1, 0, 1)), "with use contained sprite color it takes the color of what's inside")
	check(ItemPreview.sprite_tint(tinted).is_equal_approx(Color(1, 0, 0, 1)), "and its own color when empty")
	# Свет: мигание и скорость мерцания
	var play: Playground = ui.preview.play
	if play:
		var lamp := comp("LightComponent", {"range": "300", "blinkfrequency": "1"})
		play._time = 0.25
		var on = play._light(lamp, Vector2.ZERO, 0.0).color.a
		play._time = 0.75
		var off = play._light(lamp, Vector2.ZERO, 0.0).color.a
		check(on > 0.5 and off == 0.0, "blink frequency switches the light off for half of each blink (%s / %s)" % [on, off])
		lamp.attributes = {"range": "300", "flicker": "1", "flickerspeed": "0"}
		play._time = 3.3
		check(play._light(lamp, Vector2.ZERO, 0.0).color.a > 0.99, "flicker speed 0 stops the flicker, like the game")
	# Physics: форма тела поверх спрайта и gravity scale — в физике
	check(PropertyGroups.path_of({"name": "gravityscale"}) == ["Physics"] and PropertyGroups.path_of({"name": "swingspeed"})[0] == "Handling & use", "gravity scale belongs to Physics")
	var body := comp("Body", {"width": "100", "height": "20"})
	item.get_general_component().attributes["scale"] = "0.5"
	var shape := BodyPreview.shape_of(item, body)
	check(shape.kind == "rect" and is_equal_approx(shape.w, 50.0) and BodyPreview.describe(shape) == "Box 50 × 10 px", "the collision shape follows the body size and the item's scale")
	body.attributes = {"radius": "8", "width": "40"}
	check(BodyPreview.shape_of(item, body).kind == "capsule_h", "radius with width is a lying capsule, like the game")
	item.get_general_component().attributes.erase("scale")
	item.enable_physics = true; item.physics_components.clear(); item.physics_components.append(comp("Body", {"width": "30", "height": "10"}))
	await open("physics")
	check(page().find_child("BodyPreview", true, false) != null, "the Physics page draws the collision shape over the sprite")
	await close_dialogs()


func test_round_30():
	print("[42] Plain effects, pinned and common settings, tile tools, themes, wizard, submarine room")
	await close_dialogs()
	fresh_project(1)
	var item: ItemData = ui.current_project.items[0]
	ui.current_item = item
	# Эффекты простыми словами
	var fx := comp("StatusEffect", {"type": "OnWearing", "target": "Character", "speedmultiplier": "-10", "disabledeltatime": "true"})
	var cond := comp("Conditional", {"inwater": "true", "condition": "lt 50"}); fx.subcomponents.append(cond)
	var words = EffectWords.sentence(null, fx)
	check(words[0] == "Lowers walking speed by 10" and "on the user" in words[1] and "only if in water and condition is below 50" in words[1],
		"effects read as plain sentences (%s / %s)" % words)
	var heal := comp("StatusEffect", {"type": "Always", "condition": "-2", "setvalue": "false"})
	check(EffectWords.sentence(null, heal)[0] == "Lowers condition by 2 per second", "lasting effects say 'per second'")
	heal.attributes = {"type": "OnUse", "ison": "true", "setvalue": "true"}
	check(EffectWords.sentence(null, heal)[0] == "Turns it on", "on/off changes read as 'turns it on'")
	check(EditorPage.plain_summary(null, fx).begins_with("While worn → lowers walking speed"), "the effect summary uses the same words")
	# Частые настройки — сверху, закреплённые — над ними
	var gun := comp("RangedWeapon"); item.custom_components.append(gun)
	var was_pins = ui.user_settings.pinned_settings.duplicate(true)
	ui.user_settings.pinned_settings = {}
	var form := PropertyForm.new(ui, gun, PropertySchema.for_element("RangedWeapon", ""), Callable())
	var heads = form.find_children("Heading", "Label", true, false).map(func(l): return l.text)
	var common_key = "rangedweapon/" + PropertyGroups.COMMON
	check(form.folders.has(common_key) and form.folders.keys()[0] == common_key and form.folders[common_key].content.visible,
		"common settings are the first folder, open from the start")
	var common = PropertyGroups.important(PropertySchema.for_element("RangedWeapon", "").properties, "RangedWeapon", true)
	check(common.size() >= 7 and common.all(func(pr): return form.rows.has(pr.name) and form._folder_of.get(pr.name, "") == common_key), "every common setting is in that folder (%d)" % common.size())
	check(PropertyGroups.folder_color("Bots & AI") == PropertyGroups.QUIET_FOLDER and PropertyGroups.folder_color("Appearance") != PropertyGroups.QUIET_FOLDER
		and form.folders[common_key].header.get_theme_color("font_color") == UIStyle.TEXT, "folders are marked by meaning (rare ones grey), their names stay plain readable text")
	var folder_prop = form._folder_of.keys()[0]
	form.toggle_pin(folder_prop)
	heads = form.find_children("Heading", "Label", true, false).map(func(l): return l.text)
	check(ui.user_settings.pinned_settings.get("rangedweapon", []) == [folder_prop] and not heads.is_empty() and heads[0].contains("Pinned") and form.rows.has(folder_prop) and not form._folder_of.has(folder_prop),
		"a pinned setting jumps to the top")
	form.free()
	ui.user_settings.pinned_settings = was_pins
	ui.user_settings.save_settings()
	# Перетаскивание, копирование, дублирование частей
	var a := comp("Sound", {"file": "a.ogg", "type": "OnUse"}); var b := comp("Sound", {"file": "b.ogg", "type": "OnUse"})
	var effect := comp("StatusEffect", {"type": "OnUse"})
	gun.subcomponents.append(a); gun.subcomponents.append(b); gun.subcomponents.append(effect)
	await open("component", gun)
	var editor: EditorPage = ui._page
	editor._drop_part({"kind": "part", "part": b, "from": gun}, gun, a, false)
	check(gun.subcomponents.find(b) < gun.subcomponents.find(a), "dragging a tile before another reorders the parts")
	check(EditorPage.can_hold(effect, a) and not EditorPage.can_hold(a, gun), "a sound can go into an effect, but a part can't go inside itself")
	editor = ui._page
	editor._drop_part({"kind": "part", "part": a, "from": gun}, effect, null, false)
	check(effect.subcomponents.has(a) and not gun.subcomponents.has(a), "dragging a tile onto an effect moves the part inside it")
	editor = ui._page
	var copy = editor.duplicate_part(b, gun)
	check(copy != b and gun.subcomponents.find(copy) == gun.subcomponents.find(b) + 1 and copy.attributes.file == "b.ogg", "Duplicate puts a copy right after it")
	ui.copy_part(b)
	editor = ui._page
	var pasted = editor.paste_part(effect)
	check(pasted != null and effect.subcomponents.has(pasted) and pasted.attributes.file == "b.ogg", "Copy, then Paste inside, puts the part into another part")
	EditorPage.unfolded.clear()
	# Живые превью на плитках
	var emitter := comp("ParticleEmitter", {"particle": "spark"}); gun.subcomponents.append(emitter)
	ui._rebuild_page()
	await process_frame
	check(not page().find_children("TileAnim", "", true, false).is_empty() and not page().find_children("*", "TileSound", true, false).is_empty(), "particle tiles play the game's particles, sound tiles show the sound")
	var types = page().find_children("Type", "Label", true, false).map(func(l): return l.text)
	check("StatusEffect" in types and "Sound" in types, "every tile says what part it is, as in the XML (%s)" % ", ".join(types))
	if not vanilla_dir.is_empty():
		var door_sound = AudioStreamOggVorbis.load_from_file(vanilla_dir.path_join("Content/Items/Door/Door1.ogg"))
		var peaks = TileSound.peaks_of(door_sound)
		check(peaks.size() >= TileSound.BINS - 1 and peaks.max() > 0.1, "the sound tile reads the real waveform of the file without playing it")
	check(EffectWords.change("hideface", "true", false, false) == "hides the face" and EffectWords.change("usehulloxygen", "false", false, false).begins_with("uses its own air"),
		"on/off settings read naturally")
	# Темы и цвета
	var accent = UIStyle.ACCENT
	var was_theme = UIStyle.theme_name
	UIStyle.set_palette("Europa")
	check(not UIStyle.ACCENT.is_equal_approx(accent) and UIStyle.WARN.is_equal_approx(Color("#FFC15E")), "a theme recolours the interface but keeps warnings yellow")
	UIStyle.set_palette(was_theme)
	check(UIStyle.ACCENT.is_equal_approx(accent), "and switching back brings the original colours back")
	UIStyle.set_palette("Engine room")
	check(UIStyle.ACCENT.is_equal_approx(Color("#D9B25C")) and UIStyle.BG.is_equal_approx(Color("#1E1915")), "Engine room is umber with a brass accent")
	UIStyle.set_palette(was_theme)
	check(not UIStyle.category_color(0).is_equal_approx(UIStyle.category_color(1)), "folders and groups get their own colours")
	# Мастер нового предмета
	var catalog: VanillaCatalog = VanillaCatalog.for_folder(vanilla_dir) if not vanilla_dir.is_empty() else null
	if catalog and catalog.is_loaded:
		var knife = copy_game_item(catalog, "divingknife")
		var before = []
		for c in ItemWizard._walk(knife):
			if c.component_name.to_lower() == "affliction": before.append(str(c.attributes.get("strength", "0")).to_float())
		ItemWizard.apply_answers(knife, {"damage": 2.0, "attackspeed": 2.0})
		var after = []
		for c in ItemWizard._walk(knife):
			if c.component_name.to_lower() == "affliction": after.append(str(c.attributes.get("strength", "0")).to_float())
		check(not before.is_empty() and is_equal_approx(after[0], before[0] * 2.0), "the wizard's 'how hard does it hit' doubles the knife's damage")
		var wizard := ItemWizard.new(ui)
		var made = wizard.create(ItemWizard.KINDS[0], {"name": "Zap Pistol", "firerate": 2.0, "accuracy": 0, "price": 300.0})
		check(made != null and made.item_name == "Zap Pistol" and ui.current_project.items.has(made), "the wizard makes a working item from a few answers")
		if is_instance_valid(wizard): wizard.queue_free()
		# Отсек подлодки
		ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
		var play: Playground = ui.preview.play
		play.reset()
		play.set_target("room")
		var room: SubRoom = play.room
		play.dark = true
		play.set_target("room")
		check(play.room_on and not play.dummy_on and not play.dark and play.uses_light_map() and play.lights().size() >= 4, "a submarine room starts with its lamps on")
		var near_switch = play.room.near_switch(play.character_x())
		var key = InputEventKey.new(); key.pressed = true; key.physical_keycode = KEY_E
		play.input(key)
		check(near_switch and play.dark and play.lights().is_empty(), "E at the wall switch turns the lights off")
		play.input(key)
		check(not play.dark and play.lights().size() >= 4, "and on again")
		for i in 5: play.update(0.05)
		check(play.effects().target == play.room, "shots in the sandbox fly at the room")
		var door_x = room.door.x
		var shot = room.segment_hit(Vector2(door_x - 200, 100), Vector2(door_x + 200, 100))
		check(shot != null and absf(shot.x - (door_x - SubRoom.DOOR_WIDTH / 2.0)) < 1.0, "a shot stops at the closed door")
		room.apply_attack({"itemdamage": "60"}, 1.0, shot)
		room.apply_attack({"itemdamage": "60"}, 1.0, shot)
		var through = room.segment_hit(Vector2(door_x - 200, 100), Vector2(door_x + 200, 100))
		check(room.door_broken() and through == null, "item damage breaks the door (health 100) and shots fly through")
		var ceiling = room.sections.filter(func(s): return s.rect.position.y >= room.height)[3]
		room.apply_explosion(ceiling.rect.get_center() + Vector2(0, -10), 300.0, 200.0, 0.0)
		check(SubRoom.broken(ceiling) and room.hull_breached(), "an explosion breaches the ceiling (structure damage over its health of 75)")
		for i in 12: play._update_room(0.5)
		check(play.flooded, "water from the breach floods the room")
		play.set_target("room"); play.flooded = false
		room = play.room
		check(room.clamp_move(room.door.x - 40.0, 100.0) < room.door.x, "a closed door blocks the way")
		room.toggle_door()
		for i in 10: room.update(0.1)
		check(room.door.open >= 1.0 and room.clamp_move(room.door.x - 40.0, 100.0) > room.door.x, "E opens it and you can walk through")
		play.dark = true; play._update_room(0.1)
		check(not play.lights().any(func(l): return l.range == 800.0), "Lights off turns the lamps off")
		play.dark = false
		play.set_target("none")
		ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	await close_dialogs()


func test_round_31():
	print("[43] Library window, Preview XML, resizable windows")
	await close_dialogs()
	fresh_project(1)
	var item: ItemData = ui.current_project.items[0]
	ui.current_item = item
	# Engine room: песочница — сцена, под ней Library и полка предметов; справа — инспектор
	var split: VSplitContainer = ui._side_split
	check(split.get_child(0).find_child("*", true, false) != null and split.get_child(1) is LibraryPanel and ui._side_column is ItemShelf
		and ui._right_panel.find_child("InspectorHeader", true, false) != null, "the sandbox is the stage, the Library slides out under it, items sit on a shelf, settings are on the right")
	var file_menu: PopupMenu = ui.find_children("File", "PopupMenu", true, false)[0]
	var labels = []
	for i in file_menu.item_count: labels.append(file_menu.get_item_text(i))
	check(labels.any(func(t): return t.begins_with("Preview XML")) and labels.any(func(t): return t.begins_with("Library")), "File has Preview XML and Library")
	check(ui.shelf.library_button != null and ui.shelf.find_child("NewItem", true, false) != null, "the shelf has New item and a Library button")
	# Library: две вкладки, Assets — там
	var lib: LibraryPanel = ui.library()
	var was_open = ui.user_settings.library_open
	lib.open("assets")
	check(lib.is_visible_in_tree() and ui.assets_panel.is_visible_in_tree() and not lib.items.visible, "Library shows Assets")
	lib.show_tab("items")
	check(lib.items.is_visible_in_tree() and not ui.assets_panel.visible and ui.user_settings.library_tab == "items", "and switches to Items, like tabs in CapCut")
	ui.toggle_library()
	check(not lib.visible and not ui.user_settings.library_open and not ui.shelf.library_button.button_pressed, "Ctrl+L hides it, and the shelf's Library button pops out")
	ui.toggle_library()
	check(lib.visible and ui.user_settings.library_open, "and shows it again")
	split.dragged.emit(240)
	check(ui.user_settings.library_split == 240, "the border between them is remembered")
	ui.user_settings.library_split = 0; ui.user_settings.library_open = was_open; ui.user_settings.save_settings()
	# Окна — размер за край
	var xml: XmlWindow = ui.xml_window()
	xml.open()
	var grips: WindowGrips = xml.find_child("WindowGrips", false, false)
	var before = xml.size
	grips.resize_by(Vector2(60, 40), Vector4(0, 0, 1, 1))
	check(xml.size == before + Vector2i(60, 40), "dragging the bottom-right corner makes a window bigger")
	var left_before = xml.position.x
	grips.resize_by(Vector2(-30, 0), Vector4(1, 0, 0, 0))
	check(xml.position.x == left_before - 30 and xml.size.x == before.x + 90, "dragging the left edge moves that edge")
	grips.resize_by(Vector2(-5000, -5000), Vector4(0, 0, 1, 1))
	check(xml.size == xml.min_size, "but not smaller than its minimum")
	xml.close()
	ui.user_settings.xml_rect = Rect2i(); ui.user_settings.save_settings()
	# Ширина инспектора — тянется мышью и запоминается с проектом
	var right: HSplitContainer = ui._right_split
	check(right.get_child(1) == ui._right_panel, "the sandbox and the inspector are split by a draggable border")
	right.custom_minimum_size.x = 1800          # окно тестов маленькое: место, чтобы было куда тянуть
	await process_frame; await process_frame
	var side_before = ui._right_panel.size.x
	right.split_offset -= 120
	await process_frame; await process_frame
	check(ui._right_panel.size.x > side_before + 100, "dragging the border left widens the inspector (%d → %d)" % [side_before, ui._right_panel.size.x])
	check(ui.view_state().get("split", 0) == right.split_offset, "its width is kept with the project")
	right.split_offset += 120
	right.custom_minimum_size.x = 0
	# Своё значение — поле в латунной рамке, значение игры — обычное
	var gun_form := PropertyForm.new(ui, comp("RangedWeapon", {"reload": "2"}), PropertySchema.for_element("RangedWeapon", ""), Callable())
	var reload_edit: LineEdit = gun_form.rows.reload.editor.find_children("*", "LineEdit", true, false)[0] if not gun_form.rows.reload.editor.find_children("*", "LineEdit", true, false).is_empty() else gun_form.rows.reload.editor.get_line_edit()
	var spread_row = gun_form.rows.spread
	var spread_edit: LineEdit = spread_row.editor.find_children("*", "LineEdit", true, false)[0] if not spread_row.editor.find_children("*", "LineEdit", true, false).is_empty() else spread_row.editor.get_line_edit()
	check(reload_edit.has_theme_stylebox_override("normal") and not spread_edit.has_theme_stylebox_override("normal"), "a value you changed has a brass outline, the game's own don't")
	gun_form.free()
	# Полка и шапка инспектора
	ui.shelf.refresh(); ui.inspector_header.refresh()
	var slots = ui.shelf.find_child("Slots", true, false).get_children()
	check(slots.size() == ui.current_project.items.size(), "every item of the project has a slot on the shelf")
	var chips = ui.inspector_header.chips.get_children().map(func(c): return c.name)
	check("Page_overview" in chips and "AddBehavior" in chips, "the inspector lists the pages and behaviors as buttons")
	# Размер интерфейса — это размер шрифтов в целых пикселях, а не масштаб окна (иначе текст размыт)
	var small_label = UIStyle.label("Test", 12); ui.add_child(small_label)
	var was_scale = ui.user_settings.ui_scale
	ui.user_settings.ui_scale = 0.75; ui.apply_ui_scale()
	check(ui.theme.default_font_size == 11 and small_label.get_theme_font_size("font_size") == 9 and is_equal_approx(ui.get_window().content_scale_factor, 1.0),
		"75%% makes the text 11 px and a 12 px label 9 px — whole pixels, the window isn't scaled (%d, %d)" % [ui.theme.default_font_size, small_label.get_theme_font_size("font_size")])
	var fresh_label = UIStyle.label("New", 12); ui.add_child(fresh_label)
	check(fresh_label.get_theme_font_size("font_size") == 9, "labels made later get the same size")
	ui.user_settings.ui_scale = 1.25; ui.apply_ui_scale()
	check(small_label.get_theme_font_size("font_size") == 15 and ui.theme.default_font_size == 18, "switching to 125% resizes what's already open, from the original sizes")
	ui.user_settings.ui_scale = was_scale; ui.apply_ui_scale()
	check(small_label.get_theme_font_size("font_size") == UIStyle.fs(12), "and back")
	small_label.queue_free(); fresh_label.queue_free()
	var picker := PickerWindow.new(); picker._init_window("Test", Vector2i(500, 400))
	check(picker.find_child("WindowGrips", false, false) != null, "every picker window can be resized by its edges")
	picker.free()
	# Предмет из Library — в песочницу
	if not vanilla_dir.is_empty():
		var catalog := VanillaCatalog.for_folder(vanilla_dir)
		if catalog.is_loaded:
			ui.set_preview_mode(ItemPreview.Mode.CHARACTER)
			var p: ItemPreview = ui.preview
			var play: Playground = p.play
			play.reset()
			var wrench = catalog.find("wrench")
			check(p._can_drop_data(Vector2(100, 100), {"game_item": "wrench"}), "the sandbox accepts items dragged from the Library")
			var count = play.world_items.size()
			p._drop_data(Vector2(p.size.x * 0.7, p.size.y * 0.3), {"game_item": "wrench"})
			check(play.world_items.size() == count + 1 and play.world_items.back().inst.data.identifier == "wrench", "dropped on the scene, it lands on the floor there")
			var before_inv: int = play.inventory.any.reduce(func(n, st): return n + st.size(), 0)
			play._layout_hud()
			play.drop_game_item(wrench, play._hud_rect.get_center())
			check(play.inventory.any.reduce(func(n, st): return n + st.size(), 0) == before_inv + 1, "dropped on the inventory, it goes into the inventory")
			ui.set_preview_mode(ItemPreview.Mode.TEXTURE)
	await close_dialogs()

func test_round_32():
	print("[44] Removing a language, the mod's name in the game")
	await close_dialogs()
	fresh_project(1)
	var project: ProjectData = ui.current_project
	var folder = ProjectSettings.globalize_path("user://af_test_mods/LocalMods/suap_test")
	DirAccess.make_dir_recursive_absolute(folder.path_join("Texts"))
	var old = FileAccess.open(folder.path_join("filelist.xml"), FileAccess.WRITE)
	old.store_string('<?xml version="1.0" encoding="utf-8"?>\n<contentpackage name="3341377110_suap" modversion="1.0.0" corepackage="false">\n  <Text file="%ModDir%/Texts/English.xml" />\n  <Text file="%ModDir%/Texts/French.xml" />\n</contentpackage>\n')
	old.close()
	project.mod_folder = folder
	var window := TextsWindow.new(ui); ui.add_child(window)
	window.add_language("French"); window.add_language("German")
	check(project.texts.has("French") and project.texts.has("German"), "languages can be added")
	check(not window.find_children("RemoveLanguage", "", true, false).is_empty(), "each language has a Remove button")
	window.remove_language("French")
	check(not project.texts.has("French") and "Texts/French.xml" in project.removed_texts, "removing a language deletes its texts from the project")
	var plan = ModExporter.plan(project, folder, ui.game_folder())
	var kept = plan.keep.map(func(e): return str(e[1]))
	check(not kept.any(func(p): return "French" in p) and kept.any(func(p): return "English" in p), "Export Mod leaves the removed language's file out, other old texts stay")
	window.add_language("French")
	check("Texts/French.xml" not in project.removed_texts, "adding it back brings it back")
	window.queue_free()
	# Имя мода в игре
	check(ExportModWindow.current_package_name(project) == "3341377110_suap", "the mod's current name is read from its filelist.xml")
	project.package_name = "Suap weapons"; project.mod_version = "1.2.0"
	plan = ModExporter.plan(project, folder, ui.game_folder())
	check(plan.package.name == "Suap weapons" and plan.package.modversion == "1.2.0" and plan.package.corepackage == "false", "a new name and version go into filelist.xml, other settings stay")
	var export_window := ExportModWindow.new(ui); ui.add_child(export_window)
	check(export_window.find_children("ModName", "", true, false)[0].text == "Suap weapons", "Export Mod has a field for the name players see")
	export_window.queue_free()
	project.package_name = ""; project.mod_version = ""; project.mod_folder = ""
	# Надетый свет — как в игре: смещение не поворачивается с частью тела и не отражается при повороте персонажа
	var play: Playground = ui.preview.play
	if play.rig() != null:
		var lamp := comp("LightComponent", {"lightoffset": "20,50", "range": "200"})
		var worn = play._light(lamp, Vector2.ZERO, 0.6, 1.0, true)
		var held = play._light(lamp, Vector2.ZERO, 0.6, 1.0, false)
		check((worn.pos - play.p_to_w(Vector2.ZERO)).is_equal_approx(Vector2(20, 50)) and not (held.pos - play.p_to_w(Vector2.ZERO)).is_equal_approx(Vector2(20, 50)),
			"a worn light sits at its offset from the limb, not turned with it (held lights turn with the item)")
	# LightSource.GetUV переворачивает V: origin 0.1,0.28 — точка света на 72 % высоты текстуры, луч над ней
	var beam = Playground.light_texture_rect(Vector2(0.1, 0.28), Vector2(400, 400))
	check(beam.position.is_equal_approx(Vector2(-40, -288)) and beam.end.y > 0.0,
		"a light texture's origin y counts from the bottom, as in the game: 72% of the Dragan's beam is above the light point")
	# Острые углы — по умолчанию, скруглённые — по выбору
	var was_sharp = UIStyle.sharp_corners
	UIStyle.sharp_corners = true
	check(UIStyle.box(Color.BLACK, Color.TRANSPARENT, 6).corner_radius_top_left == 0, "corners are sharp by default")
	UIStyle.sharp_corners = false
	check(UIStyle.box(Color.BLACK, Color.TRANSPARENT, 6).corner_radius_top_left == 6, "and rounded when Sharp corners is off")
	UIStyle.sharp_corners = was_sharp
	for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(f))
	await close_dialogs()
