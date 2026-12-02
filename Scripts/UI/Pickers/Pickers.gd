# Pickers.gd
# Какой выбор по картинкам открыть для настройки и что в нём показать:
# предметы и группы предметов (теги) — для списков предметов (<Containable items>, <RequiredItems>...),
# частицы с анимацией — для particle, эффекты со значками игры — для <Affliction identifier>
class_name Pickers
extends RefCounted

const ITEM_LIST_ATTRS = ["items", "item", "identifiers", "identifier", "tags", "tag", "excludeditems", "excludeditem",
	"excludedidentifiers", "excludedtags", "excludedidentifier", "excludedtag", "cargocontaineridentifier"]
const ITEM_ELEMENTS = ["containable", "requireditems", "requireditem", "item", "relateditem", "suitabletreatment", "general"]
const SINGLE_ITEM_ATTRS = ["identifier", "item", "tag", "cargocontaineridentifier"]
const GENERIC_TAGS = ["smallitem", "mediumitem", "largeitem"]

static var _particle_cache: Array = []

static func _sources(ui) -> Array:
	var out = ui.current_project.items.duplicate()
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog and catalog.is_loaded: out += catalog.items.filter(func(it): return not it.has_meta("variant_of"))
	return out

# Категории предмета (category="Weapon,Equipment"), как вкладки меню предметов: без учёта регистра
static func item_categories(item: ItemData) -> Array:
	var out = []
	for c in item.category.split(",", false):
		var key = c.strip_edges()
		var known = CreativeMenu.CATEGORY_ORDER.filter(func(k): return k.to_lower() == key.to_lower())
		key = known[0] if not known.is_empty() else key.capitalize()
		if key != "" and key not in out: out.append(key)
	return out

# Вкладки «Groups» (теги со значком первого предмета с этим тегом) и «Items» (сами предметы); у каждого — разделы:
# категории игры и «This project» (предметы проекта и то, что с ними связано, как в меню предметов песочницы)
static func item_tabs(ui) -> Dictionary:
	var groups = {}
	var items = []
	var seen = {}
	var sources = _sources(ui)
	var related = CreativeMenu.related_items(ui.current_project.items, sources)
	for item in sources:
		if seen.has(item.identifier): continue
		seen[item.identifier] = true
		var name = ItemIcons.item_name(ui, item)
		var description = ItemIcons.item_description(ui, item)
		var categories = item_categories(item)
		if item in related: categories.append(IconPicker.PROJECT)
		items.append({"key": item.identifier, "label": name, "icon": ItemIcons.item_icon(ui, item), "categories": categories, "item": item, "ui": ui,
			"tooltip": "%s\n%s%s" % [name, item.identifier, "\n\n" + description if description != "" else ""]})
		for tag in Array(str(item.get_general_component().attributes.get("tags", "")).split(",", false)).map(func(t): return t.strip_edges().to_lower()):
			if tag == "" or ":" in tag: continue
			if not groups.has(tag): groups[tag] = {"items": [], "icon_item": item, "categories": {}, "project": false}
			groups[tag].items.append(name)
			for c in categories:
				if c != IconPicker.PROJECT: groups[tag].categories[c] = groups[tag].categories.get(c, 0) + 1
			if item in ui.current_project.items and tag not in GENERIC_TAGS: groups[tag].project = true
	# Группы, которые называют слоты предметов проекта, — тоже «This project»
	for item in ui.current_project.items:
		for comp in item.custom_components:
			if comp.component_name != "ItemContainer": continue
			for g in ItemPreview.slot_groups(comp):
				for rule in g.rules:
					for id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]):
						if groups.has(id) and id not in GENERIC_TAGS: groups[id].project = true
	var group_entries = []
	for tag in groups:
		var g = groups[tag]
		var names = g.items.slice(0, 8)
		# Раздел группы — самая частая категория её предметов
		var group_categories = []
		var best = ""
		for c in g.categories:
			if best == "" or g.categories[c] > g.categories[best]: best = c
		if best != "": group_categories.append(best)
		if g.project: group_categories.append(IconPicker.PROJECT)
		group_entries.append({"key": tag, "label": tag, "icon": ItemIcons.item_icon(ui, g.icon_item), "count": g.items.size(), "categories": group_categories,
			"tooltip": "Group (tag) \"%s\" — %d item%s:\n%s%s" % [tag, g.items.size(), "" if g.items.size() == 1 else "s", "\n".join(names), "\n…" if g.items.size() > 8 else ""]})
	group_entries.sort_custom(func(a, b): return a.count > b.count if a.count != b.count else a.label < b.label)
	items.sort_custom(func(a, b): return a.label.naturalnocasecmp_to(b.label) < 0)
	return {"Groups": group_entries, "Items": items}

# Частицы игры (ParticlePrefabs.xml): кадры анимации и цвет начала
static func particle_entries(ui) -> Array:
	if not _particle_cache.is_empty(): return _particle_cache
	var out = []
	if not ui.preview.ensure_rig() or ui.preview.effects == null: return out
	var fx: EffectsSim = ui.preview.effects
	for name in fx.prefabs:
		var prefab = fx.prefabs[name]
		var frames = []
		var sprite = prefab.animated if prefab.animated != null else (prefab.sprites[0] if not prefab.sprites.is_empty() else null)
		if sprite:
			var tex = fx.texture(sprite.texture)
			if tex:
				var region: Rect2 = sprite.region if sprite.region.has_area() else Rect2(Vector2.ZERO, tex.get_size())
				var cols = prefab.animated.columns if prefab.animated != null else 1
				var rows = prefab.animated.rows if prefab.animated != null else 1
				var cell = region.size / Vector2(cols, rows)
				for i in mini(cols * rows, 64):
					var atlas = AtlasTexture.new(); atlas.atlas = tex
					atlas.region = Rect2(region.position + Vector2(i % cols, i / cols) * cell, cell)
					frames.append(atlas)
		var color: Color = prefab.color_mid if prefab.use_mid else prefab.color_start
		out.append({"key": name, "label": name, "icon": frames[0] if not frames.is_empty() else null, "frames": frames,
			"fps": float(frames.size()) / maxf(prefab.anim_duration, 0.05), "tint": Color(color, maxf(color.a, 0.6)),
			"tooltip": "%s\nLives %.2f s%s%s" % [name, prefab.life, " · additive (glows)" if prefab.additive else "", " · animated" if frames.size() > 1 else ""]})
	out.sort_custom(func(a, b): return a.label < b.label)
	_particle_cache = out
	return out

static func affliction_entries(ui) -> Array:
	var out = []
	for a in ItemIcons.afflictions(ui):
		out.append({"key": a.id, "label": a.name, "icon": ItemIcons.affliction_icon(ui, a), "tint": a.icon.get("color", Color.WHITE) if not a.icon.is_empty() else Color.WHITE,
			"categories": [a.get("type", "").capitalize()] if a.get("type", "") != "" else ["Other"],
			"tooltip": "%s\n%s%s" % [a.name, a.id, "\n\n" + a.description if a.description != "" else ""]})
	return out

# Кнопка «Choose…» у настройки: Callable(текущее значение, on_value) или пустой, если выбирать не из чего
static func for_attribute(ui, comp: CustomComponent, attr_name: String) -> Callable:
	var element = comp.component_name.to_lower()
	var attr = attr_name.to_lower()
	if attr == "particle":
		return func(current: String, on_value: Callable): _open_single(ui, "Choose a particle", {"Particles": particle_entries(ui)}, current, on_value,
			"Particles from the game's ParticlePrefabs.xml. Hover for details; the animation plays as in the game.")
	if element == "affliction" and attr in ["identifier", "type"]:
		return func(current: String, on_value: Callable): _open_single(ui, "Choose an effect", {"Effects": affliction_entries(ui)}, current, on_value,
			"Afflictions from the game (damage, bleeding, stun, buffs…). Hover for the description.")
	if attr in ITEM_LIST_ATTRS and (element in ITEM_ELEMENTS or attr == "cargocontaineridentifier"):
		var single = attr in SINGLE_ITEM_ATTRS and element != "containable"
		return func(current: String, on_value: Callable): open_items(ui, current, single, on_value)
	return Callable()

# items_only — без групп (где игра принимает только identifier, например итоги разборки)
static func open_items(ui, current: String, single: bool, on_value: Callable, items_only := false, title_text := "") -> void:
	var selected = Array(current.split(",", false)).map(func(s): return s.strip_edges())
	var hint = "Groups are item tags — every item with the tag fits (e.g. all railgun ammo). Items are single items. Hover for details." if not single else "Pick an item or a group."
	if items_only: hint = "Hover for details."
	var tabs = item_tabs(ui)
	if single: tabs = {"Items": tabs.Items, "Groups": tabs.Groups}
	if items_only: tabs = {"Items": tabs.Items}
	if title_text == "": title_text = "Choose items" if not single else "Choose an item"
	var dialog = IconPicker.new(title_text, tabs, not single, selected,
		func(keys: Array): on_value.call(",".join(keys.map(func(k): return str(k)))), hint)
	ui.add_child(dialog); dialog.open()

static func _open_single(ui, title_text: String, tabs: Dictionary, current: String, on_value: Callable, hint: String) -> IconPicker:
	var dialog = IconPicker.new(title_text, tabs, false, [current] if current != "" else [], func(keys: Array):
		if not keys.is_empty(): on_value.call(str(keys[0])), hint)
	ui.add_child(dialog); dialog.open()
	return dialog

# Выбрать файл из Assets проекта (kind: texture, sound или "" — любой)
static var _asset_thumbs := {}

static func open_assets(ui, kind: String, current: String, on_value: Callable) -> void:
	var entries = []
	for asset in ui.current_project.assets:
		if kind != "" and asset.kind() != kind: continue
		var icon: Texture2D = null
		if asset.kind() == "texture" and not asset.is_missing():
			var path = asset.full_path()
			if not _asset_thumbs.has(path):
				var img = Image.load_from_file(path)
				if img:
					var k = minf(96.0 / maxf(img.get_width(), 1), 96.0 / maxf(img.get_height(), 1))
					if k < 1.0: img.resize(maxi(int(img.get_width() * k), 1), maxi(int(img.get_height() * k), 1), Image.INTERPOLATE_BILINEAR)
				_asset_thumbs[path] = ImageTexture.create_from_image(img) if img else null
			icon = _asset_thumbs[path]
		entries.append({"key": asset.ref_string(), "label": asset.name, "icon": icon,
			"tooltip": "%s\n%s" % [asset.name, "Embedded in the project" if asset.embedded else asset.source_path]})
	var dialog = IconPicker.new("Choose from Assets", {"Assets": entries}, false, [current] if current != "" else [], func(keys: Array):
		if not keys.is_empty(): on_value.call(str(keys[0])),
		"This project's %s. Drop files on Library → Assets to add more." % {"texture": "textures", "sound": "sounds"}.get(kind, "files"))
	ui.add_child(dialog); dialog.open()

# Сразу после добавления части — выбрать, к чему она относится: что можно класть, какую частицу, какой эффект
static func ask_for_new_part(ui, part: CustomComponent) -> void:
	var key = {"containable": "items", "particleemitter": "particle", "affliction": "identifier", "requireditems": "items", "requireditem": "identifier"}.get(part.component_name.to_lower(), "")
	if key == "": return
	var chooser = for_attribute(ui, part, key)
	if not chooser.is_valid(): return
	chooser.call(str(part.attributes.get(key, "")), func(value: String):
		part.attributes[key] = value
		ui._maybe_take_snapshot(); ui._rebuild_page())

# Значок части в списке частей: эффект — его значок игры, частица — её картинка, правило предметов — первый предмет
static func part_icon(ui, part: CustomComponent) -> Texture2D:
	var element = part.component_name.to_lower()
	var value = str(ItemPreview._attr(part, {"affliction": "identifier", "particleemitter": "particle"}.get(element, "items"))).split(",", false)
	if value.is_empty(): return null
	var first = value[0].strip_edges().to_lower()
	if element == "affliction":
		for a in ItemIcons.afflictions(ui):
			if a.id.to_lower() == first: return ItemIcons.affliction_icon(ui, a)
		return null
	if element == "particleemitter":
		for e in particle_entries(ui):
			if e.key == first: return e.icon
		return null
	if element in ["containable", "requireditems", "requireditem", "item"]:
		var found = ui.preview._find_item(first)
		return ItemIcons.item_icon(ui, found) if found else null
	return null

# Картинка выбранного у поля: частица (с анимацией и её цветом), эффект, предметы и группы (до шести значков)
class ValuePreview extends HBoxContainer:
	var ui
	var kind := ""                   # particle, affliction, items
	var _frames: Array = []
	var _fps := 12.0
	var _time := 0.0
	var _main: TextureRect

	func _init(p_ui, comp: CustomComponent, attr_name: String):
		ui = p_ui
		var attr = attr_name.to_lower()
		kind = "particle" if attr == "particle" else ("affliction" if comp.component_name.to_lower() == "affliction" else "items")
		add_theme_constant_override("separation", 2)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _cell(texture: Texture2D, tip: String, side: float, tint := Color.WHITE) -> TextureRect:
		var t = TextureRect.new(); t.texture = texture; t.custom_minimum_size = Vector2(side, side)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.tooltip_text = tip; t.mouse_filter = Control.MOUSE_FILTER_STOP; t.self_modulate = tint
		return t

	func show_value(text: String) -> void:
		for child in get_children(): child.queue_free()
		_frames = []; _main = null
		var ids = Array(text.split(",", false)).map(func(s): return s.strip_edges().to_lower()).filter(func(s): return s != "")
		visible = not ids.is_empty()
		if ids.is_empty(): return
		if kind == "particle":
			for e in Pickers.particle_entries(ui):
				if e.key.to_lower() == ids[0]:
					_main = _cell(e.icon, e.tooltip, 40, e.get("tint", Color.WHITE)); add_child(_main)
					_frames = e.get("frames", []); _fps = e.get("fps", 12.0)
			return
		if kind == "affliction":
			for a in ItemIcons.afflictions(ui):
				if a.id.to_lower() == ids[0]:
					var icon = ItemIcons.affliction_icon(ui, a)
					if icon: add_child(_cell(icon, a.name, 30, a.icon.get("color", Color.WHITE)))
			return
		for id in ids.slice(0, 6):
			var found = ui.preview._find_item(id)
			if found == null: found = Pickers._first_with_tag(ui, id)
			var icon = ItemIcons.item_icon(ui, found) if found else null
			if icon: add_child(_cell(icon, id, 30))
		if ids.size() > 6: add_child(UIStyle.label("+%d" % (ids.size() - 6), 11, UIStyle.TEXT_2))

	func _process(delta: float) -> void:
		if _frames.size() < 2 or not is_instance_valid(_main): return
		_time += delta
		_main.texture = _frames[int(_time * _fps) % _frames.size()]

# Первый предмет с этим тегом — значок группы
static func _first_with_tag(ui, tag: String) -> ItemData:
	for item in _sources(ui):
		if tag in Array(str(item.get_general_component().attributes.get("tags", "")).to_lower().split(",", false)).map(func(t): return t.strip_edges()):
			return item
	return null
