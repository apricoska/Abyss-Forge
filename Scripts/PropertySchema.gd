# PropertySchema.gd
# Описание настроек элементов XML (тип, значение по умолчанию, описание, единицы...) из Data/component_properties.json.
# Файл собирается tools/build_component_properties.py из Barotrauma.dll и ванильных предметов
class_name PropertySchema
extends RefCounted

const PATH = "res://Data/component_properties.json"

static var _elements: Dictionary = {}

static func _ensure_loaded() -> void:
	if not _elements.is_empty(): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary: _elements = data.get("elements", {})
	else: push_error("Cannot read " + PATH)

# Настройки элемента: сперва для пары «родитель/элемент» (например <Price> внутри <Price>), потом для самого элемента.
# Пустой словарь — элемент неизвестен, у него будут только текстовые атрибуты
static func for_element(component_name: String, parent_name: String = "") -> Dictionary:
	_ensure_loaded()
	var element = component_name.to_lower()
	if parent_name != "":
		var nested = parent_name.to_lower() + "/" + element
		if _elements.has(nested): return _elements[nested]
	return _elements.get(element, {})

# Элементы, которые ванильные предметы кладут внутрь этого элемента: [{name, uses}], частые первыми
static func children_of(component_name: String) -> Array:
	return for_element(component_name).get("children", [])

# Настройки, которые игра не читает (по её исходному коду) или которые перекрывает другая настройка: имя → почему
static func ignored(component_name: String, parent_name: String = "") -> Dictionary:
	var out = {}
	for entry in for_element(component_name, parent_name).get("ignored", []): out[entry.name] = entry.reason
	return out

# Часть, которую игра внутри этого элемента не читает (компонент внутри компонента и т.п.)
static func ignored_child(parent_name: String, child_name: String) -> bool:
	return child_name.to_lower() in for_element(parent_name).get("ignored_children", [])

# Всё, что игра в предмете пропустит: [{comp, parent (null — верхний уровень), attr ("" — вся часть), reason}]
static func ignored_in_item(item: ItemData) -> Array:
	var out = []
	for array_name in ItemData.COMPONENT_ARRAYS:
		for comp in item.get(array_name): _ignored_in(comp, null, out)
	return out

static func _ignored_in(comp: CustomComponent, parent: CustomComponent, out: Array) -> void:
	var parent_name = parent.component_name if parent else ""
	if parent and ignored_child(parent_name, comp.component_name):
		out.append({"comp": comp, "parent": parent, "attr": "", "reason": "The game doesn't read a <%s> inside <%s>." % [comp.component_name, parent_name]})
		return
	var skip = ignored(comp.component_name, parent_name)
	for key in comp.attributes:
		if skip.has(str(key).to_lower()): out.append({"comp": comp, "parent": parent, "attr": key, "reason": skip[str(key).to_lower()]})
	for sub in comp.subcomponents: _ignored_in(sub, comp, out)

# Убрать найденное ignored_in_item; сколько убрано
static func remove_ignored(item: ItemData, found: Array) -> int:
	for f in found:
		if f.attr == "": f.parent.remove_subcomponent(f.comp)
		else: f.comp.attributes.erase(f.attr)
	return found.size()

# Сколько ванильных предметов используют элемент (0 — неизвестен)
static func vanilla_uses(component_name: String) -> int:
	return int(for_element(component_name).get("vanilla_uses", 0))

# Все известные элементы (имена в нижнем регистре, без пар «родитель/элемент»)
static func element_names() -> Array:
	_ensure_loaded()
	return _elements.keys().filter(func(k): return "/" not in k and k != "general")
