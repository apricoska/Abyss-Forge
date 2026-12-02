# ItemIcons.gd
# Значки для меню: предмета (InventoryIcon или спрайт), эффекта-Affliction (его <icon>) и описания из файлов игры.
# Картинки кэшируются; путь к текстуре — как у редактора (%ModDir%, Content/... из папки игры)
class_name ItemIcons
extends RefCounted

static var _cache := {}
static var _afflictions: Array = []    # [{id, name, description, icon: {texture, region, color}}]
static var _afflictions_folder := ""

static func _image_texture(ui, path: String) -> Texture2D:
	var full = ui._resolve_texture_path(path)
	if full == "" and path.begins_with("Content/"): full = ui.game_folder().path_join(path)
	if full == "" or not FileAccess.file_exists(full): return null
	var image = ui._load_image_cached(full)
	if image == null: return null
	var key = image.get_instance_id()
	if not _cache.has(key): _cache[key] = ImageTexture.create_from_image(image)
	return _cache[key]

# Часть картинки (sourcerect, обрезанная по краям) как текстура для кнопок и TextureRect
static func region_texture(ui, path: String, rect: Rect2) -> Texture2D:
	var tex = _image_texture(ui, path)
	if tex == null: return null
	var area = rect.intersection(Rect2(Vector2.ZERO, tex.get_size())) if rect.has_area() else Rect2(Vector2.ZERO, tex.get_size())
	if not area.has_area(): area = Rect2(Vector2.ZERO, tex.get_size())
	var key = "%d|%s" % [tex.get_instance_id(), area]
	if not _cache.has(key):
		var atlas = AtlasTexture.new(); atlas.atlas = tex; atlas.region = area
		_cache[key] = atlas
	return _cache[key]

static func item_icon(ui, item: ItemData) -> Texture2D:
	if item == null: return null
	var comp = item.get_visual_component_by_name("InventoryIcon")
	if comp == null: comp = item.get_visual_component_by_name("Sprite")
	if comp == null and not item.visual_components.is_empty(): comp = item.visual_components[0]
	if comp == null: return null
	return region_texture(ui, ItemPreview._attr(comp, "texture"), ItemPreview._parse_rect(ItemPreview._attr(comp, "sourcerect")))

# Описание: атрибут description, иначе английский текст игры (entitydescription.<id> или descriptionidentifier)
static func item_description(ui, item: ItemData) -> String:
	var own = ItemPreview._attr(item.get_general_component(), "description")
	if own != "": return own
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog == null or not catalog.is_loaded: return ""
	for key in [ItemPreview._attr(item.get_general_component(), "descriptionidentifier"), item.identifier, ItemPreview._attr(item.get_general_component(), "nameidentifier")]:
		if key != "" and catalog.descriptions.has(key.to_lower()): return catalog.descriptions[key.to_lower()]
	return ""

static func item_name(ui, item: ItemData) -> String:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog and catalog.is_loaded and item in catalog.items: return catalog.display_name(item)
	if item.item_name != "" and item.item_name != "New Item": return item.item_name
	if catalog and catalog.is_loaded and catalog.names.has(item.identifier.to_lower()): return catalog.names[item.identifier.to_lower()]
	return item.identifier

# Эффекты (Affliction) игры: из файлов <Afflictions file="..."> пакета Vanilla, со значками и текстами
static func afflictions(ui) -> Array:
	var folder = ui.game_folder()
	if folder == _afflictions_folder and not _afflictions.is_empty(): return _afflictions
	_afflictions_folder = folder; _afflictions = []
	var files = []
	var parser = XMLParser.new()
	if parser.open(folder.path_join("Content/ContentPackages/Vanilla.xml")) == OK:
		while parser.read() == OK:
			if parser.get_node_type() == XMLParser.NODE_ELEMENT and parser.get_node_name().to_lower() == "afflictions":
				for i in parser.get_attribute_count():
					if parser.get_attribute_name(i).to_lower() == "file": files.append(folder.path_join(parser.get_attribute_value(i)))
	var catalog = VanillaCatalog.for_folder(folder)
	var seen = {}
	for file in files:
		if parser.open(file) != OK: continue
		var depth = 0; var current = {}
		while parser.read() == OK:
			var type = parser.get_node_type()
			if type == XMLParser.NODE_ELEMENT_END:
				depth -= 1; continue
			if type != XMLParser.NODE_ELEMENT: continue
			var a = EffectsSim._attrs(parser)
			if depth == 1 and a.has("identifier") and not seen.has(a.identifier.to_lower()):
				var id = a.identifier.to_lower()
				seen[id] = true
				current = {"id": a.identifier, "name": a.get("name", ""), "description": a.get("description", ""), "icon": {}, "type": a.get("type", "")}
				if catalog and catalog.is_loaded:
					current.name = catalog.affliction_names.get(id, current.name)
					current.description = catalog.affliction_descriptions.get(id, current.description)
				if current.name == "": current.name = a.identifier.capitalize()
				_afflictions.append(current)
			elif depth == 2 and parser.get_node_name().to_lower() == "icon" and not current.is_empty() and current.icon.is_empty():
				current.icon = {"texture": a.get("texture", ""), "region": ItemPreview._parse_rect(a.get("sourcerect", "")), "color": PropertyForm.parse_color(a.get("color", "255,255,255,255"))}
			if not parser.is_empty(): depth += 1
	_afflictions.sort_custom(func(x, y): return x.name.naturalnocasecmp_to(y.name) < 0)
	return _afflictions

static func affliction_icon(ui, affliction: Dictionary) -> Texture2D:
	if affliction.icon.is_empty(): return null
	return region_texture(ui, affliction.icon.texture, affliction.icon.region)
