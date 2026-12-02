# ModExporter.gd
# Export Mod: папка мода собирается заново и аккуратно разложенной —
#   filelist.xml
#   Items/<Категория>.xml   (предметы проекта по категориям: Weapon.xml, Equipment.xml…)
#   Textures/…, Sounds/…, Other/…   (файлы из Assets, которые используют предметы)
# Ссылки Assets на файлы из стёртой папки переводятся на новые копии. Всё прежнее в папке удаляется. Перед этим (по умолчанию) — копия старой папки в резерв, а то, чего редактор
# не делает (переводы Texts и прочее из старого filelist.xml), можно оставить как было
class_name ModExporter
extends RefCounted

const BACKUPS = "user://mod_backups"

# Что будет сделано: {ok, error, folder, xml: {путь: [предметы]}, assets: [AssetEntry], missing: [имена],
# remove: [файлы сейчас], keep: [[тип, путь]] — что сохранится из старого filelist, package: {атрибуты contentpackage}}
static func plan(project: ProjectData, folder: String, game_folder: String) -> Dictionary:
	var out = {"ok": true, "error": "", "folder": folder, "xml": {}, "assets": [], "missing": [], "remove": [], "keep": [], "package": {}, "texts": {}}
	# Тексты проекта — свои файлы (вместо прежних с тем же путём)
	for language in project.texts: out.texts[project.texts[language].file] = language
	var problem = folder_problem(folder, game_folder)
	if problem != "": out.ok = false; out.error = problem; return out
	for item in project.items:
		var category = item.category.split(",")[0].strip_edges() if item.category.strip_edges() != "" else "Misc"
		var path = "Items/%s.xml" % category.validate_filename()
		if not out.xml.has(path): out.xml[path] = []
		out.xml[path].append(item)
	# Все файлы Assets (и неиспользуемые — ссылки на файлы в этой папке иначе пропали бы вместе с ней)
	for asset in project.assets:
		if asset.bytes().is_empty(): out.missing.append(asset.name)
		else: out.assets.append(asset)
	if DirAccess.dir_exists_absolute(folder):
		_list_files(folder, "", out.remove)
		var old = read_filelist(folder.path_join("filelist.xml"))
		out.package = old.package
		for entry in old.entries:
			if entry[0].to_lower() == "item": continue
			var rel = str(entry[1]).trim_prefix("%ModDir%/")
			if out.texts.has(rel): continue
			if entry[0].to_lower() == "text" and rel in project.removed_texts: continue     # язык убрали в проекте
			out.keep.append(entry)
	# Имя и версия мода, заданные в проекте, — поверх старого filelist.xml
	if project.package_name.strip_edges() != "": out.package["name"] = project.package_name.strip_edges()
	if project.mod_version.strip_edges() != "": out.package["modversion"] = project.mod_version.strip_edges()
	return out

# Можно ли стирать эту папку: не папка игры, не корень диска, похожа на папку мода
static func folder_problem(folder: String, game_folder: String) -> String:
	var f = folder.replace("\\", "/").trim_suffix("/")
	if f == "": return "Choose the mod folder first."
	if f.count("/") < 2: return "That folder is too close to the root of the drive to be wiped."
	var game = game_folder.replace("\\", "/").trim_suffix("/")
	if game != "" and (f == game or f == game + "/Content" or f.begins_with(game + "/Content/") or game.begins_with(f + "/")):
		return "That's the game's own folder — the mod must be in its own folder (for example LocalMods/MyMod)."
	if DirAccess.dir_exists_absolute(f):
		var inside_mods = "/LocalMods/" in f + "/" or "/Mods/" in f + "/" or "/localmods/" in (f + "/").to_lower()
		var has_files = not DirAccess.get_files_at(f).is_empty() or not DirAccess.get_directories_at(f).is_empty()
		if has_files and not inside_mods and not FileAccess.file_exists(f.path_join("filelist.xml")):
			return "That folder isn't a mod folder (no filelist.xml and not inside LocalMods), so it won't be wiped."
	return ""

static func _list_files(root: String, rel: String, out: Array) -> void:
	var dir = root.path_join(rel) if rel != "" else root
	for f in DirAccess.get_files_at(dir): out.append(rel.path_join(f) if rel != "" else f)
	for d in DirAccess.get_directories_at(dir): _list_files(root, rel.path_join(d) if rel != "" else d, out)

# filelist.xml: атрибуты contentpackage (имя, версия, id мастерской…) и [[тип, путь к файлу], ...]
static func read_filelist(path: String) -> Dictionary:
	var out = {"package": {}, "entries": []}
	var parser = XMLParser.new()
	if not FileAccess.file_exists(path) or parser.open(path) != OK: return out
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT: continue
		var attrs = {}
		for i in parser.get_attribute_count(): attrs[parser.get_attribute_name(i)] = parser.get_attribute_value(i)
		if parser.get_node_name().to_lower() == "contentpackage": out.package = attrs
		elif attrs.has("file"): out.entries.append([parser.get_node_name(), attrs.file])
	return out

# Сделать: {ok, message, backup}
static func run(project: ProjectData, the_plan: Dictionary, backup: bool, keep_other: bool) -> Dictionary:
	if not the_plan.ok: return {"ok": false, "message": the_plan.error, "backup": ""}
	var folder: String = the_plan.folder
	# Всё нужное — в память до удаления (файлы Assets могут лежать в этой же папке)
	var asset_bytes = {}
	for asset in the_plan.assets: asset_bytes[asset.export_path()] = asset.bytes()
	var kept_files = {}
	var kept_entries = []
	if keep_other:
		for entry in the_plan.keep:
			var rel = str(entry[1]).trim_prefix("%ModDir%/").trim_prefix("%ModDir%\\")
			var full = folder.path_join(rel)
			if FileAccess.file_exists(full): kept_files[rel] = FileAccess.get_file_as_bytes(full); kept_entries.append(entry)
	var backup_path = ""
	if backup and DirAccess.dir_exists_absolute(folder) and not the_plan.remove.is_empty():
		backup_path = ProjectSettings.globalize_path(BACKUPS.path_join("%s_%s" % [folder.get_file().validate_filename(), Time.get_datetime_string_from_system().replace(":", "-")]))
		for rel in the_plan.remove:
			DirAccess.make_dir_recursive_absolute(backup_path.path_join(rel).get_base_dir())
			if DirAccess.copy_absolute(folder.path_join(rel), backup_path.path_join(rel)) != OK:
				return {"ok": false, "message": "Couldn't back up %s, so nothing was changed." % rel, "backup": ""}
	# Стереть старое
	if DirAccess.dir_exists_absolute(folder): _wipe(folder)
	DirAccess.make_dir_recursive_absolute(folder)
	# Записать новое
	var written = 0
	for rel in the_plan.xml:
		var xml = '<?xml version="1.0" encoding="utf-8"?>\n<Items>\n'
		for item in the_plan.xml[rel]: xml += XMLGenerator._generate_item_element(item, project)
		xml += '</Items>\n'
		if not _write(folder.path_join(rel), xml.to_utf8_buffer()): return {"ok": false, "message": "Couldn't write %s." % rel, "backup": backup_path}
		written += 1
	for rel in asset_bytes:
		if not _write(folder.path_join(rel), asset_bytes[rel]): return {"ok": false, "message": "Couldn't write %s." % rel, "backup": backup_path}
		written += 1
	for rel in kept_files: _write(folder.path_join(rel), kept_files[rel])
	for rel in the_plan.get("texts", {}):
		var language = the_plan.texts[rel]
		_write(folder.path_join(rel), ModTexts.write_xml(language, project.texts[language]).to_utf8_buffer())
	# Ссылки на файлы, которых больше нет (были в стёртой папке), — на их новые копии в Textures/, Sounds/…
	var repointed = 0
	for asset in the_plan.assets:
		if not asset.embedded and not FileAccess.file_exists(asset.source_path):
			asset.source_path = folder.path_join(asset.export_path()); repointed += 1
	var package: Dictionary = the_plan.package.duplicate()
	if not package.has("name"): package["name"] = project.mod_name if project.mod_name != "" else project.project_name
	if not package.has("modversion"): package["modversion"] = "1.0.0"
	if not package.has("corepackage"): package["corepackage"] = "false"
	var lines = ['<?xml version="1.0" encoding="utf-8"?>']
	var head = "<contentpackage"
	for key in package: head += ' %s="%s"' % [key, XMLGenerator._escape_attr(package[key])]
	lines.append(head + ">")
	for rel in the_plan.xml: lines.append('  <Item file="%%ModDir%%/%s" />' % rel)
	for rel in the_plan.get("texts", {}): lines.append('  <Text file="%%ModDir%%/%s" />' % rel)
	for entry in kept_entries: lines.append('  <%s file="%s" />' % [entry[0], XMLGenerator._escape_attr(entry[1])])
	lines.append("</contentpackage>")
	_write(folder.path_join("filelist.xml"), ("\n".join(lines) + "\n").to_utf8_buffer())
	var message = "Wrote %d item file%s and %d asset%s to\n%s" % [the_plan.xml.size(), "" if the_plan.xml.size() == 1 else "s", asset_bytes.size(), "" if asset_bytes.size() == 1 else "s", folder]
	if not kept_files.is_empty(): message += "\n\nKept as they were: " + ", ".join(kept_files.keys())
	if not the_plan.missing.is_empty(): message += "\n\nMissing files, not copied: " + ", ".join(the_plan.missing)
	if backup_path != "": message += "\n\nThe old folder is backed up in:\n" + backup_path
	return {"ok": true, "message": message, "backup": backup_path, "repointed": repointed}

static func _write(path: String, data: PackedByteArray) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open(path, FileAccess.WRITE)
	if f == null: return false
	f.store_buffer(data); f.close()
	return true

static func _wipe(folder: String) -> void:
	for f in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(f))
	for d in DirAccess.get_directories_at(folder):
		_wipe(folder.path_join(d))
		DirAccess.remove_absolute(folder.path_join(d))
