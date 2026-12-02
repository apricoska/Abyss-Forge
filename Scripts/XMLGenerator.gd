# XMLGenerator.gd
extends RefCounted
class_name XMLGenerator

# Полный список стандартных компонентов Barotrauma (корневые)
const STANDARD_ROOT_COMPONENTS = [
	"Holdable", "Wearable", "Pickable", "Throwable", "Projectile",
	"MeleeWeapon", "RangedWeapon", "Turret", "Coilgun", "Railgun", "DepthCharge",
	"ItemContainer", "PreferredContainer", "RepairTool", "MedicalTool", "WeldingTool",
	"PlasmaCutter", "Sprayer", "Powered", "LooseWire", "ConnectionPanel",
	"WifiComponent", "SignalComponent", "MotionSensor", "LightComponent",
	"FlashLight", "Engine", "Pump", "Fabricator", "Deconstructor", "Reactor",
	"Sound", "ParticleEmitter", "Explosion", "Fire", "StatusEffect", "Quality",
	"SkillRequirementHint", "AITarget", "Attack", "Crosshair", "CrosshairPointer",
	"SlotIcon", "Containable", "RequiredItem", "RequiredSkill", "Upgrade", "Rope",
	"Propulsion", "ChargeSound", "SnapSound", "ReelSound", "SubContainer",
	"Conditional", "Remove", "SpawnItem", "ItemComponent", "RequiredItems",
	"QualityStat", "ContainedSprite", "TriggerAnimation", "DamageModifier",
	"StatValue", "LightTexture", "Item"
]

# Компоненты, которые должны идти в специальные массивы
const VISUAL_COMPONENTS = ["Sprite", "InventoryIcon", "BrokenSprite", "Crosshair", "CrosshairPointer", "SlotIcon", "ContainedSprite"]
const PRICE_COMPONENTS = ["Price"]
const FABRICATION_COMPONENTS = ["Fabricate"]
const DECONSTRUCTION_COMPONENTS = ["Deconstruct"]
const PHYSICS_COMPONENTS = ["Body"]

# lower-case имя → каноническое написание; заполняется при первом обращении
static var _canonical_names: Dictionary = {}

# ------------------------------------------------------------
# ЭКСПОРТ В XML
# ------------------------------------------------------------
static func generate_xml(item: ItemData, project: ProjectData = null) -> String:
	var xml = '<?xml version="1.0" encoding="utf-8"?>\n'
	xml += '<Items>\n'
	xml += _generate_item_element(item, project)
	xml += '</Items>\n'
	return xml

static func generate_xml_multiple(items: Array[ItemData], project: ProjectData = null) -> String:
	var xml = '<?xml version="1.0" encoding="utf-8"?>\n'
	xml += '<Items>\n'
	for item in items:
		xml += _generate_item_element(item, project)
	xml += '</Items>\n'
	return xml

static func _generate_item_element(item: ItemData, project: ProjectData) -> String:
	var attrs = []
	var general_comp = item.get_general_component()

	if item.identifier != "": attrs.append('identifier="%s"' % _escape_attr(item.identifier))
	if item.item_name != "":  attrs.append('name="%s"' % _escape_attr(item.item_name))
	if item.category != "":   attrs.append('category="%s"' % _escape_attr(item.category))

	for key in general_comp.attributes:
		if key in ItemData.IDENTITY_KEYS: continue
		var val = general_comp.attributes[key]
		if val != "":
			# description — свободный текст, числа в нём не переформатируем
			if key == "description":
				attrs.append('description="%s"' % _escape_attr(val))
			else:
				# Форматируем значение (если это число)
				var formatted_val = val
				if typeof(val) == TYPE_STRING and val.is_valid_float():
					formatted_val = _format_number_for_export(val.to_float())
				elif typeof(val) == TYPE_FLOAT:
					formatted_val = _format_number_for_export(val)
				elif typeof(val) == TYPE_INT:
					formatted_val = str(val)
				elif typeof(val) == TYPE_BOOL:
					formatted_val = "true" if val else "false"
				else:
					formatted_val = str(val)
				attrs.append('%s="%s"' % [key, _escape_attr(formatted_val)])

	var xml = '  <Item ' + " ".join(attrs) + '>\n'
	
	# Price компоненты
	if item.enable_price:
		for comp in item.price_components:
			xml += _generate_custom_component_xml(comp, "    ")
	
	# Fabrication компоненты
	if item.enable_fabrication:
		for comp in item.fabrication_components:
			xml += _generate_custom_component_xml(comp, "    ")
	
	# Deconstruction компоненты
	if item.enable_deconstruction:
		for comp in item.deconstruction_components:
			xml += _generate_custom_component_xml(comp, "    ")
	
	# Physics компоненты (Body)
	if item.enable_physics:
		for comp in item.physics_components:
			# Пустой Body (вкладку открыли, но ничего не задали) не экспортируем
			if comp.attributes.is_empty() and comp.subcomponents.is_empty(): continue
			xml += _generate_custom_component_xml(comp, "    ")
	
	# Visual компоненты
	for comp in item.visual_components:
		xml += _generate_custom_component_xml(comp, "    ")
	
	# Custom компоненты
	for comp in item.custom_components:
		xml += _generate_custom_component_xml(comp, "    ")
	
	xml += '  </Item>\n'
	return xml

static func _generate_custom_component_xml(comp: CustomComponent, indent: String) -> String:
	var attrs = []
	for key in comp.attributes:
		var val = comp.attributes[key]
		var formatted_val = val
		
		# Если значение - строка
		if typeof(val) == TYPE_STRING:
			# Проверяем, является ли строка числом (целым или с плавающей точкой)
			# Также проверяем на Vector2 в виде "x,y" и Color в виде "r,g,b,a"
			if "," in val:
				# Это может быть Vector2, Color или sourcerect
				var parts = val.split(",")
				var all_numbers = true
				for part in parts:
					part = part.strip_edges()
					if not part.is_valid_float():
						all_numbers = false
						break
				
				if all_numbers:
					# Форматируем каждую часть
					var formatted_parts = []
					for part in parts:
						var num = part.strip_edges().to_float()
						formatted_parts.append(_format_number_for_export(num))
					formatted_val = ",".join(formatted_parts)
				else:
					formatted_val = val
			elif val.is_valid_float():
				# Простое число
				var as_float = val.to_float()
				formatted_val = _format_number_for_export(as_float)
			else:
				formatted_val = val
		else:
			formatted_val = _format_value_for_export(val)
		# Файл из библиотеки Assets: в моде он лежит в Textures/, Sounds/ или Other/
		if typeof(val) == TYPE_STRING and val.begins_with(AssetEntry.PREFIX): formatted_val = AssetEntry.mod_reference(val)

		attrs.append('%s="%s"' % [key, _escape_attr(formatted_val)])
	
	var xml = indent + "<%s" % comp.component_name
	if not attrs.is_empty():
		xml += " " + " ".join(attrs)
	
	if comp.subcomponents.is_empty():
		xml += "/>\n"
	else:
		xml += ">\n"
		for sub in comp.subcomponents:
			xml += _generate_custom_component_xml(sub, indent + "  ")
		xml += indent + "</%s>\n" % comp.component_name
	return xml

# & < > и " внутри значения ломают XML. Апостроф не трогаем: атрибуты всегда в двойных кавычках
static func _escape_attr(value) -> String:
	return str(value).xml_escape().replace("\"", "&quot;")

static func _format_value_for_export(value) -> String:
	match typeof(value):
		TYPE_FLOAT:
			return _format_number_for_export(value)
		
		TYPE_INT:
			return str(value)
		
		TYPE_STRING:
			return value
		
		TYPE_BOOL:
			return "true" if value else "false"
		
		TYPE_VECTOR2:
			var x_str = _format_number_for_export(value.x)
			var y_str = _format_number_for_export(value.y)
			return "%s,%s" % [x_str, y_str]
		
		TYPE_COLOR:
			var r_str = _format_number_for_export(value.r)
			var g_str = _format_number_for_export(value.g)
			var b_str = _format_number_for_export(value.b)
			var a_str = _format_number_for_export(value.a)
			return "%s,%s,%s,%s" % [r_str, g_str, b_str, a_str]

		TYPE_RECT2:
			return ItemData.rect_to_sourcerect(value)

		_:  # TYPE_STRING или другие
			return str(value)

static func _format_number_for_export(num: float) -> String:
	# Для очень маленьких чисел (почти ноль)
	if abs(num) < 0.000001:
		return "0"
	
	# Округляем до 3 знаков после запятой
	var rounded = round(num * 1000) / 1000
	
	# Для чисел, которые после округления стали целыми
	if abs(rounded - round(rounded)) < 0.000001:
		return str(int(round(rounded)))
	
	# Для дробных чисел - убираем лишние нули в конце
	var str_val = str(rounded)
	
	# Убираем trailing zeros, но оставляем хотя бы один знак после точки
	if "." in str_val:
		str_val = str_val.rstrip("0").rstrip(".")
		# Если после удаления нулей осталась только точка (например "3.") - добавляем ".0"
		if str_val.ends_with("."):
			str_val = str_val + "0"
	
	# Дополнительная проверка: если число было 0.5 -> должно остаться 0.5
	# если было 0.500000 -> станет 0.5
	return str_val

# ------------------------------------------------------------
# ИМПОРТ ИЗ XML (ИСПРАВЛЕННЫЙ)
# ------------------------------------------------------------
static func parse_xml(xml_string: String, project: ProjectData = null) -> Array[ItemData]:
	var items: Array[ItemData] = []
	
	if xml_string.begins_with("\uFEFF"):
		xml_string = xml_string.substr(1)
	
	var content = _extract_items_content(xml_string)
	if content == "":
		push_error("Empty or invalid Items content")
		return items
	
	var blocks = _split_into_item_blocks(content)
	
	for block in blocks:
		var item = _parse_single_item(block, project)
		if item:
			items.append(item)
	
	return items

static func _parse_single_item(block: String, project: ProjectData) -> ItemData:
	var item = ItemData.new()
	
	# Очищаем все массивы
	item.general_components.clear()
	item.visual_components.clear()
	item.price_components.clear()
	item.fabrication_components.clear()
	item.deconstruction_components.clear()
	item.physics_components.clear()
	item.custom_components.clear()
	
	# Создаём General компонент (будет заполнен позже)
	var general_comp = CustomComponent.new()
	general_comp.component_name = "General"
	
	# Для отслеживания вложенности
	var stack: Array = []  # Каждый элемент: { "comp": CustomComponent, "target_array": String }
	var current_item_attrs = {}
	
	var parser = XMLParser.new()
	if parser.open_buffer(block.to_utf8_buffer()) != OK:
		push_error("Failed to open buffer for block")
		return null
	
	while parser.read() == OK:
		match parser.get_node_type():
			XMLParser.NODE_ELEMENT:
				var node_name = _canonical_name(parser.get_node_name())
				
				# Собираем атрибуты
				var attrs = {}
				for i in parser.get_attribute_count():
					var attr_name = parser.get_attribute_name(i)
					var attr_value = parser.get_attribute_value(i)
					attrs[attr_name] = attr_value
				
				# === Item (корневой элемент) ===
				# Игра не различает регистр атрибутов (Scale="0.5" == scale="0.5"); у предмета храним их строчными,
				# иначе редактор не найдёт масштаб или теги и может записать второй такой же атрибут
				if node_name == "Item" and stack.is_empty():
					for key in attrs: current_item_attrs[key.to_lower()] = attrs[key]
					continue
				
				# Создаём компонент
				var comp = CustomComponent.new()
				comp.component_name = node_name
				
				# Заполняем атрибуты
				for key in attrs:
					comp.attributes[key] = _parse_value(attrs[key])
				
				# Определяем, в какой массив добавлять компонент
				var target_array = ""
				var is_root = stack.is_empty()
				
				if is_root:
					if node_name in VISUAL_COMPONENTS:
						target_array = "visual"
					elif node_name in PRICE_COMPONENTS:
						target_array = "price"
						item.enable_price = true
					elif node_name in FABRICATION_COMPONENTS:
						target_array = "fabrication"
						item.enable_fabrication = true
					elif node_name in DECONSTRUCTION_COMPONENTS:
						target_array = "deconstruction"
						item.enable_deconstruction = true
					elif node_name in PHYSICS_COMPONENTS:
						target_array = "physics"
						item.enable_physics = true
					elif node_name in STANDARD_ROOT_COMPONENTS:
						target_array = "custom"
					else:
						target_array = "custom"
				else:
					target_array = "subcomponent"
				
				# Добавляем компонент
				match target_array:
					"visual":
						item.visual_components.append(comp)
					"price":
						item.price_components.append(comp)
					"fabrication":
						item.fabrication_components.append(comp)
					"deconstruction":
						item.deconstruction_components.append(comp)
					"physics":
						item.physics_components.append(comp)
					"custom":
						item.custom_components.append(comp)
					"subcomponent":
						if not stack.is_empty():
							stack.back().comp.subcomponents.append(comp)
				
				# Кладём в стек, если не самозакрывающийся
				if not parser.is_empty():
					stack.append({ "comp": comp, "target_array": target_array })
			
			XMLParser.NODE_ELEMENT_END:
				var node_name = _canonical_name(parser.get_node_name())
				if not stack.is_empty() and stack.back().comp.component_name == node_name:
					stack.pop_back()
	
	# === Заполняем General компонент ===
	item.identifier = current_item_attrs.get("identifier", "new_item")
	item.item_name = current_item_attrs.get("name", "")
	item.category = current_item_attrs.get("category", "")

	# Остальные атрибуты (исключая обработанные)
	var excluded_keys = ["identifier", "name", "category"]
	# XMLParser уже раскодировал &amp; &lt; и т.п. в значениях атрибутов
	for key in current_item_attrs:
		if key not in excluded_keys:
			general_comp.attributes[key] = current_item_attrs[key]

	item.general_components.append(general_comp)
	
	return item

# Barotrauma не различает регистр имён элементов: <sprite> и <Sprite> — одно и то же.
# Приводим известные имена к каноническому виду, чтобы редактор узнавал их; остальные оставляем как есть
static func _canonical_name(node_name: String) -> String:
	if _canonical_names.is_empty():
		for list in [STANDARD_ROOT_COMPONENTS, VISUAL_COMPONENTS, PRICE_COMPONENTS, FABRICATION_COMPONENTS,
				DECONSTRUCTION_COMPONENTS, PHYSICS_COMPONENTS]:
			for known in list: _canonical_names[known.to_lower()] = known
	return _canonical_names.get(node_name.to_lower(), node_name)

static func _parse_value(val: String):
	if val == "":
		return val
	if val.is_valid_int():
		return val.to_int()
	if val.is_valid_float():
		return val.to_float()
	if val.to_lower() == "true":
		return true
	if val.to_lower() == "false":
		return false
	return val

# ------------------------------------------------------------
# ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ
# ------------------------------------------------------------
static func _extract_items_content(xml_string: String) -> String:
	var s = xml_string
	var decl = s.find("?>")
	if decl != -1:
		s = s.substr(decl + 2)
	
	# Регистр тегов не важен: в файлах встречаются и <Items>, и <items>
	var start = s.findn("<Items")
	while start != -1 and not _is_tag_at(s, start, "<Items"):
		start = s.findn("<Items", start + 1)
	if start == -1:
		return s
	
	var gt = s.find(">", start)
	if gt == -1:
		return ""
	
	var depth = 1
	var pos = gt + 1
	while pos < s.length() and depth > 0:
		if _is_tag_at(s, pos, "</Items"):
			depth -= 1
			if depth == 0:
				return s.substr(gt + 1, pos - gt - 1)
			pos += 7
		elif _is_tag_at(s, pos, "<Items"):
			depth += 1
			pos += 6
		else:
			pos += 1
	return ""

# Тег именно tag (без учёта регистра), а не более длинное имя: <Items> — да, <itemstats>/<ItemSet> — нет
static func _is_tag_at(s: String, pos: int, tag: String) -> bool:
	if s.substr(pos, tag.length()).to_lower() != tag.to_lower(): return false
	var after_pos = pos + tag.length()
	return after_pos >= s.length() or s[after_pos] in [' ', '\t', '\n', '\r', '>', '/']

static func _split_into_item_blocks(content: String) -> Array[String]:
	var blocks: Array[String] = []
	var i = 0
	var n = content.length()
	
	while i < n:
		var start = content.findn("<Item", i)
		while start != -1 and not _is_tag_at(content, start, "<Item"):
			start = content.findn("<Item", start + 1)
		if start == -1:
			break
		
		var comment_start = content.rfind("<!--", start)
		var comment_end = content.rfind("-->", start)
		if comment_start > comment_end:
			i = start + 5
			continue
		
		var open_end = content.find(">", start)
		if open_end == -1:
			break
		
		if open_end > start and content[open_end - 1] == '/':
			i = open_end + 1
			continue
		
		var depth = 1
		var pos = open_end + 1
		var in_string = false
		var quote_char = ''
		var in_comment = false
		var in_cdata = false
		
		while pos < n and depth > 0:
			var c = content[pos]
			
			# CDATA
			if not in_string and not in_comment:
				if content.substr(pos, 9) == "<![CDATA[":
					in_cdata = true
					pos += 9
					continue
				if in_cdata and content.substr(pos, 3) == "]]>":
					in_cdata = false
					pos += 3
					continue
			
			if in_cdata:
				pos += 1
				continue
			
			# Комментарии
			if not in_string and not in_cdata:
				if content.substr(pos, 4) == "<!--":
					in_comment = true
					pos += 4
					continue
				if in_comment and content.substr(pos, 3) == "-->":
					in_comment = false
					pos += 3
					continue
			
			if in_comment:
				pos += 1
				continue
			
			# Строки
			if (c == '"' or c == "'") and (pos == 0 or content[pos - 1] != "\\"):
				if not in_string:
					in_string = true
					quote_char = c
				elif c == quote_char:
					in_string = false
			
			if not in_string:
				if pos + 7 <= n and content.substr(pos, 7).to_lower() == "</item>":
					depth -= 1
					if depth == 0:
						var block = content.substr(start, pos + 7 - start)
						blocks.append(block)
						i = pos + 7
						break
					pos += 7
					continue
				
				if pos + 5 <= n and content.substr(pos, 5).to_lower() == "<item":
					var after = content[pos + 5] if pos + 5 < n else ' '
					if after in [' ', '\t', '\n', '\r', '>', '/']:
						var end_tag = content.find(">", pos)
						if end_tag != -1 and content[end_tag - 1] != '/':
							depth += 1
					pos += 5
					continue
			
			pos += 1
		
		if depth != 0:
			blocks.append(content.substr(start))
			break
		
		i = pos
	
	return blocks
