# ModScan.gd
# Совместимость с другими модами: какие из установленных модов (LocalMods игры и моды Мастерской) объявляют
# предметы с теми же ID, что в проекте, или переопределяют их (<Override>). Включённые в игре — отдельно:
# конфликт с ними будет в игре прямо сейчас
class_name ModScan
extends RefCounted

static func mod_folders(game_folder: String) -> Array:
	var out = []
	var roots = [game_folder.path_join("LocalMods")]
	var appdata = OS.get_environment("LOCALAPPDATA")
	if appdata != "": roots.append(appdata.replace("\\", "/").path_join("Daedalic Entertainment GmbH/Barotrauma/WorkshopMods/Installed"))
	for root in roots:
		var dir = DirAccess.open(root)
		if dir == null: continue
		for name in dir.get_directories():
			if FileAccess.file_exists(root.path_join(name).path_join("filelist.xml")): out.append(root.path_join(name))
	return out

# {name, folder, enabled, items: {id: true}, overrides: {id: true}}
static func read_mod(folder: String, config_text := "") -> Dictionary:
	var filelist = ModExporter.read_filelist(folder.path_join("filelist.xml"))
	var out = {"name": filelist.package.get("name", folder.get_file()), "folder": folder, "items": {}, "overrides": {},
		"enabled": ("/" + folder.get_file().to_lower() + "/filelist.xml") in config_text.to_lower().replace("\\", "/")}
	for entry in filelist.entries:
		if str(entry[0]).to_lower() not in ["item", "items"]: continue
		var rel = str(entry[1]).replace("\\", "/")
		if not rel.begins_with("%ModDir%/"): continue
		_read_items(folder.path_join(rel.trim_prefix("%ModDir%/")), out)
	return out

# Предметы файла: <Item> на верхнем уровне (внутри <Items>) или внутри <Override>
static func _read_items(path: String, out: Dictionary) -> void:
	var parser = XMLParser.new()
	if not FileAccess.file_exists(path) or parser.open(path) != OK: return
	var stack = []
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var name = parser.get_node_name().to_lower()
				var top = stack.is_empty() or (stack.size() == 1 and stack[0] in ["items", "override"]) or (stack.size() == 2 and stack[1] == "override")
				if name == "item" and top:
					var id = ""
					for i in parser.get_attribute_count():
						if parser.get_attribute_name(i).to_lower() == "identifier": id = parser.get_attribute_value(i).to_lower()
					if id != "": out["overrides" if "override" in stack else "items"][id] = true
				if not parser.is_empty(): stack.append(name)
			XMLParser.NODE_ELEMENT_END:
				if not stack.is_empty(): stack.pop_back()

# [{id, mod, enabled, kind: "same ID" | "overrides it"}] — по предметам проекта
static func clashes(project: ProjectData, game_folder: String) -> Dictionary:
	var config = FileAccess.get_file_as_string(game_folder.path_join("config_player.xml")) if FileAccess.file_exists(game_folder.path_join("config_player.xml")) else ""
	var own = project.mod_folder.replace("\\", "/").trim_suffix("/").to_lower()
	var ids = {}
	for item in project.items: ids[item.identifier.to_lower()] = item
	var found = []
	var scanned = 0
	for folder in mod_folders(game_folder):
		if folder.to_lower() == own: continue
		var mod = read_mod(folder, config)
		scanned += 1
		for id in ids:
			if mod.items.has(id): found.append({"id": id, "item": ids[id], "mod": mod.name, "folder": folder, "enabled": mod.enabled, "kind": "same ID"})
			elif mod.overrides.has(id): found.append({"id": id, "item": ids[id], "mod": mod.name, "folder": folder, "enabled": mod.enabled, "kind": "overrides it"})
	found.sort_custom(func(a, b): return a.enabled and not b.enabled)
	return {"scanned": scanned, "found": found}

# Окно с итогом
class ScanWindow extends PickerWindow:
	var ui
	func _init(p_ui):
		ui = p_ui
		_init_window("Other mods", Vector2i(720, 520))
		var col = UIStyle.vbox(10); set_content(col)
		var result = ModScan.clashes(ui.current_project, ui.game_folder())
		var head = UIStyle.label("Checked %d installed mod%s (LocalMods and the Workshop) for items with the same IDs as this project." % [result.scanned, "" if result.scanned == 1 else "s"], 13, UIStyle.TEXT_2)
		head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(head)
		var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL; scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		var list = UIStyle.vbox(6); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; list.name = "Clashes"; scroll.add_child(list)
		if result.found.is_empty():
			list.add_child(UIStyle.label("No clashes: no other installed mod uses these item IDs.", 14, UIStyle.ACCENT))
		for f in result.found:
			var card = UIStyle.panel("Card"); list.add_child(card)
			var row = UIStyle.hbox(10); card.add_child(row)
			var icon = TextureRect.new(); icon.texture = ui.item_thumbnail(f.item); icon.custom_minimum_size = Vector2(36, 36)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(icon)
			var texts = UIStyle.vbox(2); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
			texts.add_child(UIStyle.label("%s — %s %s" % [ui.item_display_name(f.item), f.mod, "has an item with the same ID" if f.kind == "same ID" else "overrides an item with this ID"], 13, UIStyle.WARN if f.enabled else UIStyle.TEXT))
			var tip = UIStyle.label(("Turned on in the game now: only one of the two will be used." if f.enabled else "That mod is installed but turned off.") + "  ID: " + f.id, 11, UIStyle.MUTED)
			tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(tip)
			row.add_child(UIStyle.button("Show folder", "", func(): OS.shell_show_in_file_manager(f.folder), "AccentLink"))
		var buttons = UIStyle.hbox(8); buttons.alignment = BoxContainer.ALIGNMENT_END; col.add_child(buttons)
		buttons.add_child(UIStyle.button("Close", "", close))
