# ItemData.gd
extends Resource
class_name ItemData

# ---------- ОСНОВНЫЕ ПОЛЯ (обязательные, не удаляются) ----------
@export var identifier: String = "new_item"
@export var item_name: String = ""
@export var category: String = ""

# ---------- ВСЕ ОСТАЛЬНЫЕ АТРИБУТЫ ЧЕРЕЗ CustomComponent ----------
@export var general_components: Array[CustomComponent] = []      
@export var visual_components: Array[CustomComponent] = []       
@export var price_components: Array[CustomComponent] = []     
@export var fabrication_components: Array[CustomComponent] = []
@export var deconstruction_components: Array[CustomComponent] = [] 
@export var physics_components: Array[CustomComponent] = []    
@export var custom_components: Array[CustomComponent] = []     

# ---------- ФЛАГИ ВКЛЮЧЕНИЯ СЕКЦИЙ (опционально, можно убрать) ----------
@export var enable_price: bool = true
@export var enable_fabrication: bool = true
@export var enable_deconstruction: bool = true
@export var enable_physics: bool = true

const COMPONENT_ARRAYS = ["general_components", "visual_components", "price_components", "fabrication_components",
	"deconstruction_components", "physics_components", "custom_components"]

# Хранятся только в полях identifier/item_name/category. Старые версии дублировали их
# в атрибутах General — такие атрибуты игнорируются и удаляются при загрузке
const IDENTITY_KEYS = ["identifier", "item_name", "category"]

# ---------- СТАРЫЙ ФОРМАТ ПРОЕКТА (до компонентов) ----------
# Тогда у ItemData были отдельные поля (tags, base_price, price_modifiers, texture_slots, body_width...).
# Godot сохраняет только значения, отличные от значений по умолчанию, а старый экспорт писал атрибуты
# всегда — поэтому для отсутствующих полей берутся значения, которые он подставлял (сверено с его XML)
const OLD_FORMAT_GENERAL_DEFAULTS = {
	"description": "", "tags": "smallitem", "scale": "0.5", "health": "100.0", "maxstacksize": "1", "interactdistance": "50.0",
	"interactpriority": "1.0", "allowrotatingineditor": "true", "fireproof": "false", "waterproof": "false", "indestructible": "false",
	"impactsoundtag": "", "interactthroughwalls": "false", "focusonselected": "false", "offsetonselected": "0.0",
	"showcontentsintooltip": "false", "impacttolerance": "10.0", "allowasextracargo": "false", "linkable": "false",
	"cargocontaineridentifier": "", "hideinmenus": "false", "requireaimtouse": "true", "isdangerous": "false",
	"noninteractable": "false", "sonarsize": "0", "depth": "0.5", "maxstacksizecharacterinventory": "0"}
const OLD_FORMAT_CATEGORY = "Equipment"
const OLD_FORMAT_BASE_PRICE = 100
const OLD_FORMAT_BODY_DEFAULTS = {"width": 160, "height": 60, "density": 25}

# Поля старого формата, которых в классе больше нет: при загрузке .tres Godot передаёт их в _set
var _old_format_fields: Dictionary = {}
static var _resource_property_names: Array = []

func _set(property: StringName, value) -> bool:
	# Метаданные и встроенные свойства Resource (resource_name и т.п.) Godot должен обработать сам
	if _resource_property_names.is_empty():
		for info in ClassDB.class_get_property_list("Resource"): _resource_property_names.append(info.name)
	if String(property).begins_with("metadata/") or String(property) in _resource_property_names: return false
	_old_format_fields[String(property)] = value
	return true

func has_old_format_fields() -> bool:
	return not _old_format_fields.is_empty()

func _init():
	if general_components.is_empty():
		var default_general = CustomComponent.new()
		default_general.component_name = "General"
		general_components.append(default_general)

func get_general_component() -> CustomComponent:
	if general_components.is_empty():
		var new_comp = CustomComponent.new()
		new_comp.component_name = "General"
		general_components.append(new_comp)
	return general_components[0]

func get_visual_component_by_name(slot_name: String) -> CustomComponent:
	for comp in visual_components:
		if comp.component_name == slot_name:
			return comp
	return null

func add_visual_component(comp: CustomComponent) -> void:
	visual_components.append(comp)

func remove_visual_component(comp: CustomComponent) -> void:
	visual_components.erase(comp)

func get_scale() -> float:
	var general = get_general_component()
	if general and general.attributes.has("scale"):
		var scale_str = str(general.attributes["scale"])
		return scale_str.to_float() if scale_str.is_valid_float() else 1.0
	return 1.0  # как в игре: без атрибута scale предмет не масштабируется

func get_physics_component() -> CustomComponent:
	if physics_components.is_empty():
		var new_comp = CustomComponent.new()
		new_comp.component_name = "Body"
		physics_components.append(new_comp)
	return physics_components[0]

func add_custom_component(comp: CustomComponent) -> void:
	custom_components.append(comp)

# Массив, в котором лежит comp: один из корневых массивов или subcomponents родителя. [] — если не найден
func find_owner_array(comp: CustomComponent) -> Array:
	for array_name in COMPONENT_ARRAYS:
		var owner = _find_owner_array_in(get(array_name), comp)
		if owner.has(comp): return owner
	return []

static func _find_owner_array_in(components: Array, comp: CustomComponent) -> Array:
	if components.has(comp): return components
	for c in components:
		var owner = _find_owner_array_in(c.subcomponents, comp)
		if owner.has(comp): return owner
	return []

func remove_component(comp: CustomComponent) -> bool:
	var owner = find_owner_array(comp)
	if not owner.has(comp): return false
	owner.erase(comp)
	return true

# Сдвигает comp на direction позиций среди соседей (-1 — вверх, 1 — вниз)
func move_component(comp: CustomComponent, direction: int) -> bool:
	var owner = find_owner_array(comp)
	var idx = owner.find(comp); var new_idx = idx + direction
	if idx == -1 or new_idx < 0 or new_idx >= owner.size(): return false
	owner[idx] = owner[new_idx]; owner[new_idx] = comp
	return true

func deep_copy() -> ItemData:
	var copy = ItemData.new()
	copy.copy_from(self)
	return copy

func copy_from(source: ItemData) -> void:
	identifier = source.identifier
	item_name = source.item_name
	category = source.category

	enable_price = source.enable_price
	enable_fabrication = source.enable_fabrication
	enable_deconstruction = source.enable_deconstruction
	enable_physics = source.enable_physics

	for array_name in COMPONENT_ARRAYS:
		var target: Array = get(array_name)
		target.clear()
		for comp in source.get(array_name): target.append(comp.deep_copy())

func clear() -> void:
	identifier = "new_item"
	item_name = ""
	category = ""
	
	enable_price = true
	enable_fabrication = true
	enable_deconstruction = true
	enable_physics = true
	
	general_components.clear()
	visual_components.clear()
	price_components.clear()
	fabrication_components.clear()
	deconstruction_components.clear()
	physics_components.clear()
	custom_components.clear()

	var default_general = CustomComponent.new()
	default_general.component_name = "General"
	general_components.append(default_general)

# Приводит данные, сохранённые старыми версиями редактора, к текущему формату.
# Возвращает имена полей старого формата, которые перенести не удалось
func migrate_legacy_data() -> Array:
	var not_converted = _convert_old_format() if has_old_format_fields() else []

	var general = get_general_component()
	if identifier.is_empty(): identifier = str(general.attributes.get("identifier", ""))
	if item_name.is_empty():  item_name = str(general.attributes.get("item_name", ""))
	if category.is_empty():   category = str(general.attributes.get("category", ""))
	for key in IDENTITY_KEYS: general.attributes.erase(key)

	# Элемента <PriceModifier> в игре нет: цена магазина — это вложенный <Price storeidentifier="...">
	for comp in price_components: _rename_components(comp, "PriceModifier", "Price")

	# Физика хранилась как "Physics" с ключами body_width/body_height/body_density
	# (или как безымянный "Component") — теперь это обычный <Body> с атрибутами из XML
	for comp in physics_components:
		if comp.component_name not in ["Physics", "Component"]: continue
		comp.component_name = "Body"
		var renamed = {}
		for key in ["body_width", "body_height", "body_density"]:
			if comp.attributes.has(key): renamed[key.trim_prefix("body_")] = comp.attributes[key]
		for key in comp.attributes:
			if not key.begins_with("body_"): renamed[key] = comp.attributes[key]
		comp.attributes = renamed

	# Значения атрибутов — текст, как в XML. Раньше в них попадали Rect2 (превью), Vector2/Color (старый импорт)
	# и числа: редактор местами ждёт строку (sourcerect.split) и падал на них
	for array_name in COMPONENT_ARRAYS:
		for comp in get(array_name): _attributes_to_text(comp)

	return not_converted

static func rect_to_sourcerect(rect: Rect2) -> String:
	return "%d,%d,%d,%d" % [rect.position.x, rect.position.y, rect.size.x, rect.size.y]

func _attributes_to_text(comp: CustomComponent) -> void:
	for key in comp.attributes: comp.attributes[key] = _to_text(comp.attributes[key])
	for sub in comp.subcomponents: _attributes_to_text(sub)

static func _to_text(value) -> String:
	return value if value is String else XMLGenerator._format_value_for_export(value)

# Раскладывает поля старого формата по компонентам — так же, как их писал старый экспорт
func _convert_old_format() -> Array:
	var old = _old_format_fields; _old_format_fields = {}
	var general = get_general_component()
	if category.is_empty(): category = OLD_FORMAT_CATEGORY

	# <Item ...>: имена полей — атрибуты с подчёркиваниями (interact_distance → interactdistance)
	for attr in OLD_FORMAT_GENERAL_DEFAULTS:
		var value = _to_text(_take_old_attribute(old, attr, OLD_FORMAT_GENERAL_DEFAULTS[attr]))
		if value != "" and not general.attributes.has(attr): general.attributes[attr] = value

	# <Price baseprice> и вложенные <Price storeidentifier> из PriceModifier
	var modifiers = old.get("price_modifiers", []); old.erase("price_modifiers")
	if old.has("base_price") or not modifiers.is_empty():
		var price = _new_component("Price", {"baseprice": _to_text(_take_old_field(old, "base_price", OLD_FORMAT_BASE_PRICE))})
		_merge_old_raw_attrs(price, self, "_price_raw_attrs")
		for modifier in modifiers:
			var store = _new_component("Price", {"storeidentifier": modifier.store_identifier, "multiplier": _to_text(modifier.multiplier)})
			if modifier.min_available != 0: store.attributes["minavailable"] = _to_text(modifier.min_available)
			_merge_old_raw_attrs(store, modifier, "_raw_attrs")
			price.subcomponents.append(store)
		price_components.append(price)

	# Fabricate: уже компоненты, либо (ещё более старый вариант) список RequiredItem
	for comp in old.get("fabricate_components", []): fabrication_components.append(comp)
	old.erase("fabricate_components")
	var required_items = old.get("required_items", []); old.erase("required_items")
	if not required_items.is_empty():
		if fabrication_components.is_empty(): fabrication_components.append(_new_component("Fabricate", {}))
		for required in required_items:
			var attrs = {"identifier": required.identifier, "amount": _to_text(required.amount), "mincondition": _to_text(required.mincondition),
				"maxcondition": _to_text(required.maxcondition), "usecondition": _to_text(required.usecondition)}
			if required.tag != "": attrs["tag"] = required.tag
			if required.description != "": attrs["description"] = required.description
			fabrication_components[0].subcomponents.append(_new_component("RequiredItem", attrs))

	# <Deconstruct time> с <Item>: из списка DeconstructItem или из строки "steel,plastic,..."
	var decon_items = old.get("deconstruct_items_list", []); old.erase("deconstruct_items_list")
	var decon_csv = str(old.get("deconstruct_items", "")); old.erase("deconstruct_items")
	if old.has("deconstruct_time") or not decon_items.is_empty() or decon_csv != "":
		var decon = _new_component("Deconstruct", {})
		if old.has("deconstruct_time"): decon.attributes["time"] = _to_text(_take_old_field(old, "deconstruct_time", 0))
		for decon_item in decon_items:
			var attrs = {"identifier": decon_item.identifier}
			if decon_item.amount != 1: attrs["amount"] = _to_text(decon_item.amount)
			if decon_item.min_condition != 0.0: attrs["mincondition"] = _to_text(decon_item.min_condition)
			if decon_item.max_condition != 0.0: attrs["maxcondition"] = _to_text(decon_item.max_condition)
			decon.subcomponents.append(_new_component("Item", attrs))
		if decon_items.is_empty():
			for decon_identifier in decon_csv.split(",", false):
				decon.subcomponents.append(_new_component("Item", {"identifier": decon_identifier.strip_edges()}))
		deconstruction_components.append(decon)

	# <Body>: старый экспорт писал его всегда
	var body = _new_component("Body", {})
	for attr in OLD_FORMAT_BODY_DEFAULTS: body.attributes[attr] = _to_text(_take_old_field(old, "body_" + attr, OLD_FORMAT_BODY_DEFAULTS[attr]))
	for key in old.keys():
		if key.begins_with("body_"): body.attributes[key.trim_prefix("body_")] = _to_text(_take_old_field(old, key, ""))
	_merge_old_raw_attrs(body, self, "_body_raw_attrs")
	if physics_components.is_empty(): physics_components.append(body)

	# Спрайты из TextureSlot: поля слота (если отличаются от значений по умолчанию) + исходные атрибуты XML
	for slot in old.get("texture_slots", []):
		var attrs = {"texture": slot.atlas_path}
		if slot.source_rect.has_area(): attrs["sourcerect"] = rect_to_sourcerect(slot.source_rect)
		if slot.depth != 0.5: attrs["depth"] = _to_text(slot.depth)
		if slot.scale != 1.0: attrs["scale"] = _to_text(slot.scale)
		if slot.color != Color.WHITE: attrs["color"] = _to_text(slot.color)
		if slot.origin != Vector2(0.5, 0.5): attrs["origin"] = _to_text(slot.origin)
		var sprite = _new_component(slot.slot_name, attrs)
		_merge_old_raw_attrs(sprite, slot, "_raw_attrs")
		visual_components.append(sprite)
	old.erase("texture_slots")

	# Старый экспорт писал атрибуты компонента поверх исходных атрибутов импорта (_raw_attrs) — повторяем это
	for array_name in COMPONENT_ARRAYS:
		for comp in get(array_name): _merge_component_raw_attrs(comp)

	# Остальные простые значения — атрибуты <Item>; всё, что перенести нельзя, возвращаем вызывающему
	var not_converted = []
	for key in old:
		if typeof(old[key]) in [TYPE_STRING, TYPE_INT, TYPE_FLOAT, TYPE_BOOL]:
			if not general.attributes.has(key.replace("_", "")): general.attributes[key.replace("_", "")] = _to_text(old[key])
		else: not_converted.append(key)
	return not_converted

func _take_old_field(old: Dictionary, field: String, default):
	var value = old.get(field, default); old.erase(field)
	return value

# Поле старого формата по имени атрибута XML: interactdistance ← interact_distance
func _take_old_attribute(old: Dictionary, attr: String, default):
	for key in old.keys():
		if key.replace("_", "") == attr: return _take_old_field(old, key, default)
	return default

static func _merge_component_raw_attrs(comp: CustomComponent) -> void:
	_merge_old_raw_attrs(comp, comp, "_raw_attrs")
	for sub in comp.subcomponents: _merge_component_raw_attrs(sub)

static func _new_component(component_name: String, attrs: Dictionary) -> CustomComponent:
	var comp = CustomComponent.new()
	comp.component_name = component_name; comp.attributes = attrs
	return comp

# Атрибуты, которые старый импорт сохранял в метаданных (sold, maxavailable, radius...), не перезаписывая уже заданные
static func _merge_old_raw_attrs(comp: CustomComponent, source: Object, meta_name: String) -> void:
	if not source.has_meta(meta_name): return
	var raw: Dictionary = source.get_meta(meta_name)
	for key in raw:
		if not comp.attributes.has(key): comp.attributes[key] = _to_text(raw[key])
	source.remove_meta(meta_name)

func _rename_components(comp: CustomComponent, from_name: String, to_name: String) -> void:
	if comp.component_name == from_name: comp.component_name = to_name
	for sub in comp.subcomponents: _rename_components(sub, from_name, to_name)
