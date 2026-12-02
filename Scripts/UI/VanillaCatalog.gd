# VanillaCatalog.gd
# Предметы самой игры (Content/Items) с английскими названиями: чтобы добавить их в проект одной кнопкой
# и чтобы превью нашло патроны оружия. Файлы читаются один раз, в фоновом потоке
class_name VanillaCatalog
extends RefCounted

signal loaded

static var _instance: VanillaCatalog

var game_folder := ""
var items: Array = []          # ItemData; meta "vanilla_file" — файл, из которого предмет
var names := {}                # identifier → название из Content/Texts/English
var affliction_names := {}     # identifier эффекта (gunshotwound...) → название
var affliction_descriptions := {}
var descriptions := {}         # identifier предмета → описание
var is_loaded := false
var progress := 0.0            # 0..1 — сколько файлов игры прочитано (для строки состояния)
var _thread: Thread

# Каталог для папки игры (тот же объект, пока папка не меняется); null — папка не задана
static func for_folder(folder: String) -> VanillaCatalog:
	if folder.is_empty() or not DirAccess.dir_exists_absolute(folder.path_join("Content/Items")): return null
	if _instance and _instance.game_folder == folder: return _instance
	_instance = VanillaCatalog.new()
	_instance.game_folder = folder
	_instance._thread = Thread.new()
	_instance._thread.start(_instance._load)
	return _instance

func _load() -> void:
	var found_names = _load_names("entityname")
	var found_afflictions = _load_names("afflictionname")
	var found_texts = {"descriptions": _load_names("entitydescription"), "affliction_descriptions": _load_names("afflictiondescription")}
	var files = _package_files()
	if files.is_empty(): _collect_xml(game_folder.path_join("Content/Items"), files)
	var list = []
	for i in files.size():
		var file = files[i]
		progress = float(i) / maxf(files.size(), 1.0)
		if _root_tag(file) not in ["items", "item", "override"]: continue
		for item in XMLGenerator.parse_xml(FileAccess.get_file_as_string(file)):
			_fix_paths(item, file)
			item.set_meta("vanilla_file", file)
			list.append(item)
	# Один предмет может встречаться в нескольких файлах (заготовки, наборы для режимов) — берём самое полное описание
	var best = {}
	for item in list:
		var size = _component_count(item)
		if not best.has(item.identifier) or size > _component_count(best[item.identifier]): best[item.identifier] = item
	list = list.filter(func(item): return best[item.identifier] == item)
	call_deferred("_finish", _resolve_variants(list, best), found_names, found_afflictions, found_texts)

func _finish(list: Array, found_names: Dictionary, found_afflictions: Dictionary, found_texts: Dictionary) -> void:
	_thread.wait_to_finish()
	items = list
	names = found_names; affliction_names = found_afflictions
	descriptions = found_texts.descriptions; affliction_descriptions = found_texts.affliction_descriptions
	is_loaded = true; progress = 1.0
	loaded.emit()

# ---------- Варианты ----------
# Предмет с variantof="revolverround" описан в файлах игры только отличиями от основы. Собираем полный предмет
# так же, как игра (VariantExtensions.CreateVariantXML): атрибуты варианта заменяют атрибуты основы
# ("*0.5" — умножить, "+2" — прибавить), дочерние элементы сопоставляются по имени и номеру среди одноимённых
static func _resolve_variants(list: Array, by_id: Dictionary) -> Array:
	var done = {}
	var out = []
	for item in list: out.append(_resolve(item, by_id, done, {}))
	return out

static func _resolve(item: ItemData, by_id: Dictionary, done: Dictionary, visiting: Dictionary) -> ItemData:
	var base_id = variant_of(item)
	if base_id == "": return item
	if done.has(item.identifier): return done[item.identifier]
	if not by_id.has(base_id) or visiting.has(item.identifier): return item
	visiting[item.identifier] = true
	var merged = apply_variant(_resolve(by_id[base_id], by_id, done, visiting), item)
	merged.set_meta("vanilla_file", item.get_meta("vanilla_file", ""))
	merged.set_meta("variant_of", base_id)
	done[item.identifier] = merged
	return merged

static func variant_of(item: ItemData) -> String:
	return str(_get_ci(item.get_general_component().attributes, "variantof", ""))

# Полный предмет: основа + отличия варианта. variantof убирается — копия в проекте ни от чего не зависит
static func apply_variant(base: ItemData, variant: ItemData) -> ItemData:
	var merged = base.deep_copy()
	merged.identifier = variant.identifier
	if variant.item_name != "": merged.item_name = variant.item_name
	if variant.category != "": merged.category = variant.category
	var attrs = merged.get_general_component().attributes
	var variant_attrs = variant.get_general_component().attributes
	for key in variant_attrs:
		if key.to_lower() != "variantof": _merge_attribute(attrs, key, variant_attrs[key])
	# Корневые элементы разложены по разным массивам ItemData — сводим в один список и раскладываем обратно
	var owner = {}
	var children = []
	var replacement = []
	for array_name in ItemData.COMPONENT_ARRAYS:
		if array_name == "general_components": continue
		for comp in merged.get(array_name):
			children.append(comp); owner[comp] = array_name
		for comp in variant.get(array_name):
			var copy = comp.deep_copy()
			replacement.append(copy); owner[copy] = array_name
	var result = _merge_children(children, replacement)
	for array_name in ItemData.COMPONENT_ARRAYS:
		if array_name != "general_components": merged.get(array_name).clear()
	for comp in result: merged.get(owner.get(comp, "custom_components")).append(comp)
	return merged

static func _merge_component(comp: CustomComponent, replacement: CustomComponent) -> void:
	for key in replacement.attributes: _merge_attribute(comp.attributes, key, replacement.attributes[key])
	comp.subcomponents.assign(_merge_children(comp.subcomponents, replacement.subcomponents))

# Как ReplaceElement в игре: N-й <X> варианта меняет N-й <X> основы, лишние добавляются;
# пустой <X/> убирает найденный; <Clear/> убирает всё, что было до него; <ClearAll><X/></ClearAll> — все <X>
static func _merge_children(children: Array, replacement: Array) -> Array:
	var result = children.duplicate()
	var remove = []
	var clear_names = []
	for r in replacement:
		if r.component_name.to_lower() == "clearall":
			for c in r.subcomponents: clear_names.append(c.component_name.to_lower())
	var seen = {}
	for i in replacement.size():
		var r: CustomComponent = replacement[i]
		var name = r.component_name.to_lower()
		if name == "clearall":
			for c in result:
				if c.component_name.to_lower() in clear_names and c not in remove: remove.append(c)
			continue
		if name == "clear":
			if result.is_empty(): continue
			remove = result.duplicate()
			result.append_array(replacement.slice(i + 1))
			break
		var index = seen.get(name, 0); seen[name] = index + 1
		var n = 0
		var found = false
		for c in result:
			if c.component_name.to_lower() != name: continue
			if n == index:
				if r.attributes.is_empty() and r.subcomponents.is_empty():
					if c not in remove: remove.append(c)
				else: _merge_component(c, r)
				found = true
				break
			n += 1
		if not found: result.append(r)
	return result.filter(func(c): return c not in remove)

static func _merge_attribute(attrs: Dictionary, key: String, value) -> void:
	var existing = ""
	for k in attrs:
		if k.to_lower() == key.to_lower(): existing = k; break
	if existing == "":
		attrs[key] = value
		return
	var text = str(value)
	if not (text.begins_with("*") or text.begins_with("+")):
		attrs[existing] = value
		return
	var old = attrs[existing]
	var amount = text.substr(1)
	var number = str(old).to_float() * amount.to_float() if text.begins_with("*") else str(old).to_float() + amount.to_float()
	var merged_value = number if ("." in amount or old is float or "." in str(old)) else int(number)
	attrs[existing] = str(merged_value) if old is String else merged_value

static func _get_ci(attrs: Dictionary, key: String, default = null):
	for k in attrs:
		if k.to_lower() == key: return attrs[k]
	return default

static func _component_count(item: ItemData) -> int:
	var n = 0
	for array_name in ItemData.COMPONENT_ARRAYS: n += item.get(array_name).size()
	return n

# Файлы предметов, которые игра на самом деле загружает (Content/ContentPackages/Vanilla.xml, <Item file="...">).
# Лишние копии в папке игры (например, старый экспорт рядом с оригиналом) так не попадут в список
func _package_files() -> Array:
	var out = []
	var parser = XMLParser.new()
	if parser.open(game_folder.path_join("Content/ContentPackages/Vanilla.xml")) != OK: return out
	while parser.read() == OK:
		if parser.get_node_type() != XMLParser.NODE_ELEMENT or parser.get_node_name().to_lower() != "item": continue
		for i in parser.get_attribute_count():
			if parser.get_attribute_name(i).to_lower() == "file":
				var path = game_folder.path_join(parser.get_attribute_value(i))
				if FileAccess.file_exists(path): out.append(path)
	return out

static func _root_tag(path: String) -> String:
	var parser = XMLParser.new()
	if parser.open(path) != OK: return ""
	while parser.read() == OK:
		if parser.get_node_type() == XMLParser.NODE_ELEMENT: return parser.get_node_name().to_lower()
	return ""

static func _collect_xml(dir_path: String, out: Array) -> void:
	var d = DirAccess.open(dir_path)
	if not d: return
	for f in d.get_files():
		if f.get_extension().to_lower() == "xml": out.append(dir_path.path_join(f))
	for sub in d.get_directories(): _collect_xml(dir_path.path_join(sub), out)

# <entityname.revolver>Revolver</entityname.revolver> из английских текстов игры
func _load_names(kind: String) -> Dictionary:
	var out = {}
	var dir = game_folder.path_join("Content/Texts/English")
	var d = DirAccess.open(dir)
	if not d: return out
	var regex = RegEx.create_from_string("<%s\\.([^>\\s]+)>([^<]*)</%s" % [kind, kind])
	for f in d.get_files():
		if f.get_extension().to_lower() != "xml": continue
		for m in regex.search_all(FileAccess.get_file_as_string(dir.path_join(f))):
			if not out.has(m.get_string(1).to_lower()): out[m.get_string(1).to_lower()] = m.get_string(2)
	return out

# Пути к картинкам и звукам в файлах игры бывают относительно папки файла ("Assistant.png") —
# приводим их к виду "Content/...", который редактор и игра понимают в любом моде
func _fix_paths(item: ItemData, file: String) -> void:
	var folder = file.get_base_dir().trim_prefix(game_folder).trim_prefix("/")
	for array_name in ItemData.COMPONENT_ARRAYS:
		for comp in item.get(array_name): _fix_component(comp, folder)

func _fix_component(comp: CustomComponent, folder: String) -> void:
	for key in comp.attributes:
		if key.to_lower() not in ["texture", "file"]: continue
		var value = str(comp.attributes[key])
		if value != "" and not value.begins_with("Content/") and not value.begins_with("%") and not value.contains(":"):
			comp.attributes[key] = folder.path_join(value)
	for sub in comp.subcomponents: _fix_component(sub, folder)

func display_name(item: ItemData) -> String:
	if not item.item_name.is_empty() and item.item_name != "New Item": return item.item_name
	if names.has(item.identifier.to_lower()): return names[item.identifier.to_lower()]
	# Варианты часто берут название у другого предмета: nameidentifier="underwaterscooter"
	return names.get(str(_get_ci(item.get_general_component().attributes, "nameidentifier", "")).to_lower(), item.identifier)

# Предмет по identifier или по тегу (как items="revolverammo" в <Containable>).
# По тегу сначала ищем среди обычных предметов: варианты наследуют теги основы, но основа — «главный» предмет
func find(identifier_or_tag: String) -> ItemData:
	for item in items:
		if item.identifier == identifier_or_tag: return item
	for variants in [false, true]:
		for item in items:
			if item.has_meta("variant_of") != variants: continue
			var tags = str(item.get_general_component().attributes.get("tags", "")).split(",")
			if identifier_or_tag in Array(tags).map(func(t): return t.strip_edges()): return item
	return null

# Все ID предметов игры — копия в проекте не должна их повторять
func identifiers() -> Dictionary:
	var out = {}
	for item in items: out[item.identifier] = true
	return out
