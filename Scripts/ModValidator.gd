# ModValidator.gd
# Проверки перед Export Mod: одинаковые ID, неизвестные предметы в рецептах, разборке и слотах, патроны, которые
# никуда не вставить, пропавшие файлы, огромные текстуры, предметы, которые нигде не продаются, лишние Assets.
# Каждая находка — {level: error|warn|info, text, item, page, comp}: по ней можно перейти к месту
class_name ModValidator
extends RefCounted

const HUGE_SIDE = 4096
const HUGE_BYTES = 8 * 1024 * 1024

static func check(ui, project: ProjectData) -> Array:
	var out = []
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var vanilla_ids = catalog.identifiers() if catalog and catalog.is_loaded else {}
	var known = {}
	var accepted = {}   # ID и теги, которые принимает хоть какой-то слот
	for it in project.items:
		known[it.identifier.to_lower()] = true
		for n in ItemPreview._item_names(it): known[n] = true
		_collect_accepted(it, accepted)
	if catalog and catalog.is_loaded:
		for it in catalog.items:
			for n in ItemPreview._item_names(it): known[n] = true
			_collect_accepted(it, accepted)
	var seen = {}
	for it in project.items:
		var id = it.identifier.strip_edges()
		var name = ui.item_display_name(it)
		if id == "": out.append(_f("error", "%s has no ID — the game can't load it." % name, it, "overview")); continue
		if seen.has(id.to_lower()): out.append(_f("error", "Two items use the ID \"%s\" — the game keeps only one." % id, it, "overview"))
		seen[id.to_lower()] = true
		if vanilla_ids.has(id.to_lower()): out.append(_f("info", "%s has the same ID as a game item, so it replaces it." % name, it, "overview"))
		if it.visual_components.is_empty(): out.append(_f("warn", "%s has no sprite, so it's invisible." % name, it, "looks"))
		var unread = PropertySchema.ignored_in_item(it)
		if not unread.is_empty(): out.append(_f("info", "%s has %d setting%s the game ignores (see Overview to remove them)." % [name, unread.size(), "" if unread.size() == 1 else "s"], it, "overview"))
		if not (it.enable_price and not it.price_components.is_empty()): out.append(_f("info", "%s has no price: no store sells it." % name, it, "shop"))
		for array_name in ItemData.COMPONENT_ARRAYS:
			if (array_name == "price_components" and not it.enable_price) or (array_name == "fabrication_components" and not it.enable_fabrication) \
				or (array_name == "deconstruction_components" and not it.enable_deconstruction): continue
			for comp in it.get(array_name): _check_comp(ui, project, it, comp, known, out)
		if it.custom_components.any(func(c): return c.component_name == "Projectile"):
			if not ItemPreview._item_names(it).any(func(n): return accepted.has(n)):
				out.append(_f("warn", "%s is ammo, but no weapon or magazine has a slot for it." % name, it, "overview"))
	for asset in project.assets:
		if asset.is_missing(): out.append(_f("error", "Asset %s: the file isn't there anymore (%s)." % [asset.name, asset.source_path], null, ""))
		elif project.asset_uses(asset).is_empty(): out.append(_f("info", "Asset %s isn't used by any item." % asset.name, null, ""))
		elif asset.kind() == "texture":
			var size = asset.bytes().size()
			if size > HUGE_BYTES: out.append(_f("warn", "Texture %s is %d MB — big files make the mod slow to load." % [asset.name, size / 1048576], null, ""))
			else:
				var img = Image.load_from_file(asset.full_path())
				if img and maxi(img.get_width(), img.get_height()) > HUGE_SIDE:
					out.append(_f("warn", "Texture %s is %d×%d — the game handles up to %d px well." % [asset.name, img.get_width(), img.get_height(), HUGE_SIDE], null, ""))
	out.sort_custom(func(a, b): return ["error", "warn", "info"].find(a.level) < ["error", "warn", "info"].find(b.level))
	return out

static func _f(level: String, text: String, item, page: String, comp = null) -> Dictionary:
	return {"level": level, "text": text, "item": item, "page": page, "comp": comp}

static func _collect_accepted(item: ItemData, accepted: Dictionary) -> void:
	for comp in item.custom_components:
		if comp.component_name != "ItemContainer": continue
		for g in ItemPreview.slot_groups(comp):
			for rule in g.rules:
				for id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]): accepted[id] = true

static func _check_comp(ui, project: ProjectData, item: ItemData, comp: CustomComponent, known: Dictionary, out: Array) -> void:
	var name = ui.item_display_name(item)
	var where = FriendlyNames.part_title(comp)
	var element = comp.component_name.to_lower()
	# Ссылки на предметы: ингредиенты, итоги разборки, слоты, требования
	if element in ["requireditem", "item", "containable", "requireditems"]:
		for id in ItemPreview._id_list(comp, ["items", "item", "identifiers", "identifier", "tags", "tag"]):
			if id != "" and not known.has(id):
				out.append(_f("warn", "%s: %s mentions \"%s\", which isn't an item or tag in the project or the game." % [name, where, id], item, "component", comp))
	# Файлы
	for key in comp.attributes:
		var value = str(comp.attributes[key])
		if value.begins_with(AssetEntry.PREFIX):
			var asset = project.find_asset(value.trim_prefix(AssetEntry.PREFIX))
			if asset == null: out.append(_f("error", "%s: %s uses %s, which isn't in Assets." % [name, where, value], item, "component", comp))
		elif value.begins_with("%ModDir%") or (ProjectData.is_file_reference(value) and not value.begins_with("Content/")):
			out.append(_f("warn", "%s: %s points at a file outside Assets (%s) — Export Mod won't copy it." % [name, where, value], item, "component", comp))
		elif value.begins_with("Content/") and ui.game_folder() != "" and not FileAccess.file_exists(ui.game_folder().path_join(value)):
			out.append(_f("error", "%s: %s uses %s, which the game doesn't have." % [name, where, value], item, "component", comp))
	if element in ["sprite", "inventoryicon"] and str(comp.attributes.get("texture", "")) == "":
		out.append(_f("error", "%s: %s has no texture." % [name, where], item, "looks"))
	for sub in comp.subcomponents: _check_comp(ui, project, item, sub, known, out)
