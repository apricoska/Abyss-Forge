# ProjectData.gd
extends Resource
class_name ProjectData

@export var project_name: String = "New Mod Project"
@export var project_path: String = ""          # Путь к файлу .tres проекта
@export var game_folder: String = ""           # Корневая папка игры
@export var mods_folder: String = ""           # Папка с модами (LocalMods)
@export var mod_folder: String = ""            # Папка конкретного мода
@export var mod_name: String = ""              # Имя папки мода
@export var project_icon_path: String = ""

# НОВОЕ: массив предметов
@export var items: Array[ItemData] = []
# Библиотека файлов проекта (текстуры, звуки…): в атрибутах — asset://имя, см. AssetEntry
@export var assets: Array[AssetEntry] = []
# Тексты на разных языках (Texts/*.xml мода), см. ModTexts
@export var texts := {}
# Убранные языки: их файлы (Texts/French.xml) Export Mod не переносит из старого filelist.xml
@export var removed_texts: Array = []
# Как мод называется в игре (name в filelist.xml) и его версия; пусто — как в старом filelist.xml или по папке
@export var package_name := ""
@export var mod_version := ""
# Цвет проекта (вкладка, карточка на главном экране); прозрачный — свой по имени
@export var accent := Color(0, 0, 0, 0)

const ACCENTS = [Color("#5EF4B4"), Color("#5AA9E6"), Color("#E8B04B"), Color("#E0674F"), Color("#B07CE0"), Color("#4FC4D6"), Color("#D07CB2"), Color("#9ED36A")]

func accent_color() -> Color:
	if accent.a > 0.0: return accent
	return ACCENTS[abs(project_name.hash()) % ACCENTS.size()]

# Индекс активного предмета (не сохраняется, только для runtime)
var active_item_index: int = 0

func add_item(item: ItemData) -> void:
	items.append(item)

func remove_item(index: int) -> void:
	if index >= 0 and index < items.size():
		items.remove_at(index)

func get_active_item() -> ItemData:
	if items.is_empty():
		var new_item = ItemData.new()
		items.append(new_item)
		active_item_index = 0
		return new_item
	if active_item_index >= items.size():
		active_item_index = items.size() - 1
	return items[active_item_index]

func set_active_item(index: int) -> void:
	if index >= 0 and index < items.size():
		active_item_index = index

func get_full_path(relative_path: String) -> String:
	if relative_path.begins_with(AssetEntry.PREFIX):
		var asset = find_asset(relative_path.trim_prefix(AssetEntry.PREFIX))
		return asset.full_path() if asset else ""
	if relative_path.begins_with("%ModDir%"):
		var rel = relative_path.trim_prefix("%ModDir%/")
		return mod_folder.path_join(rel) if mod_folder != "" else ""
	if relative_path.begins_with("Content/"):
		var rel = relative_path.trim_prefix("Content/")
		return game_folder.path_join("Content").path_join(rel) if game_folder != "" else ""
	return relative_path

# ---------- библиотека Assets ----------

func find_asset(asset_name: String) -> AssetEntry:
	for a in assets:
		if a.name == asset_name: return a
	return null

func find_asset_by_source(path: String) -> AssetEntry:
	var norm = path.replace("\\", "/").to_lower()
	for a in assets:
		if a.source_path.replace("\\", "/").to_lower() == norm: return a
	return null

# Добавить файл с компьютера (тот же файл второй раз не добавляется); имя — как у файла, при совпадении — с номером
func add_asset(path: String, embed := false) -> AssetEntry:
	var existing = find_asset_by_source(path)
	if existing:
		if embed: existing.embed()
		return existing
	var asset = AssetEntry.new()
	asset.name = unique_asset_name(path.get_file())
	asset.source_path = path
	if embed: asset.embed()
	assets.append(asset)
	return asset

func unique_asset_name(file_name: String) -> String:
	var base = file_name.get_basename(); var ext = file_name.get_extension()
	var candidate = file_name
	var n = 2
	while find_asset(candidate) != null:
		candidate = "%s_%d.%s" % [base, n, ext]; n += 1
	return candidate

# Переименовать: ссылки в предметах меняются вместе с именем
func rename_asset(asset: AssetEntry, new_name: String) -> void:
	if new_name == asset.name or new_name == "": return
	var old_ref = asset.ref_string()
	asset.name = unique_asset_name(new_name)
	replace_reference(old_ref, asset.ref_string())

# Где используется: [[предмет, компонент, атрибут], ...]
func asset_uses(asset: AssetEntry) -> Array:
	var out = []
	for item in items:
		for array_name in ItemData.COMPONENT_ARRAYS:
			for comp in item.get(array_name): _collect_uses(item, comp, asset.ref_string(), out)
	return out

func _collect_uses(item: ItemData, comp: CustomComponent, reference: String, out: Array) -> void:
	for key in comp.attributes:
		if str(comp.attributes[key]) == reference: out.append([item, comp, key])
	for sub in comp.subcomponents: _collect_uses(item, sub, reference, out)

func replace_reference(old_value: String, new_value: String) -> int:
	var count = 0
	for item in items:
		for array_name in ItemData.COMPONENT_ARRAYS:
			for comp in item.get(array_name): count += _replace_in(comp, old_value, new_value)
	return count

func _replace_in(comp: CustomComponent, old_value: String, new_value: String) -> int:
	var count = 0
	for key in comp.attributes.keys():
		if str(comp.attributes[key]) == old_value: comp.attributes[key] = new_value; count += 1
	for sub in comp.subcomponents: count += _replace_in(sub, old_value, new_value)
	return count

# Старые проекты: файлы мода (%ModDir%/...) и пути на компьютере — в Assets, в атрибутах — asset://имя.
# Файлы игры (Content/...) остаются ссылками на игру. {added: сколько добавлено, missing: каких файлов нет}
func migrate_to_assets() -> Dictionary:
	var result = {"added": 0, "missing": []}
	var before = assets.size()
	for item in items:
		for array_name in ItemData.COMPONENT_ARRAYS:
			for comp in item.get(array_name): _migrate_comp(comp, result)
	result.added = assets.size() - before
	return result

static func is_file_reference(value: String) -> bool:
	if value.begins_with("%ModDir%"): return true
	var ext = value.get_extension().to_lower()
	return (ext in AssetEntry.TEXTURE_EXTENSIONS or ext in AssetEntry.SOUND_EXTENSIONS) and ("/" in value or "\\" in value)

func _migrate_comp(comp: CustomComponent, result: Dictionary) -> void:
	for key in comp.attributes.keys():
		var value = comp.attributes[key]
		if typeof(value) != TYPE_STRING or value.begins_with("Content/") or value.begins_with(AssetEntry.PREFIX): continue
		if not is_file_reference(value): continue
		var full = get_full_path(value)
		if not FileAccess.file_exists(full) and mod_folder != "": full = mod_folder.path_join(value.trim_prefix("%ModDir%/"))
		if not FileAccess.file_exists(full):
			if value not in result.missing: result.missing.append(value)
			continue
		comp.attributes[key] = add_asset(full.replace("\\", "/")).ref_string()
	for sub in comp.subcomponents: _migrate_comp(sub, result)
