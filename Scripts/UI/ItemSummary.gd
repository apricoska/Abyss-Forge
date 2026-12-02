# ItemSummary.gd
# Предмет в двух-трёх предложениях обычными словами для верха Overview: что это, как держат или носят, что делает
# (стрельба, свет, хранение), сколько стоит, из чего и где делается, во что разбирается. Пересчитывается при правке
class_name ItemSummary
extends RefCounted

const SLOTS = {"head": "the head", "headwear": "the head", "outerclothes": "the body, over clothes", "innerclothes": "the body",
	"card": "the ID card slot", "bag": "the back", "headset": "the ear"}

static func describe(ui, item: ItemData) -> String:
	var sentences = []
	var what = _kind(ui, item)
	var does = _does(ui, item)
	sentences.append(_join_clause(what, does))
	var money = _money(ui, item)
	if money != "": sentences.append(money)
	return " ".join(sentences.map(func(s): return s[0].to_upper() + s.substr(1) + ("" if s.ends_with(".") else ".")))

# «a two-handed weapon», «a piece of clothing worn on the head»
static func _kind(ui, item: ItemData) -> String:
	var category = item.category.split(",")[0].strip_edges().to_lower()
	var noun = {"weapon": "weapon", "medical": "medical item", "equipment": "piece of equipment", "material": "material",
		"diving": "diving gear", "electrical": "electrical part", "machine": "machine", "fuel": "fuel item", "misc": "item"}.get(category, category if category != "" else "item")
	var holdable = _comp(item, ["Holdable", "MeleeWeapon", "RangedWeapon", "Throwable", "Pickable"])
	var wearable = _comp(item, ["Wearable"])
	var hands = ""
	if holdable and holdable.component_name != "Pickable":
		var slots = ItemPreview._attr(holdable, "slots", "").to_lower()
		hands = "two-handed " if "righthand+lefthand" in slots else ("one-handed " if slots != "" else "")
	var text = "a " + hands + noun
	if hands == "" and noun[0] in "aeiou": text = "an " + noun
	if wearable:
		var where = []
		for s in ItemPreview._attr(wearable, "slots", "").to_lower().split(","):
			for part in s.split("+"):
				var key = part.strip_edges()
				if SLOTS.has(key) and SLOTS[key] not in where: where.append(SLOTS[key])
		if not where.is_empty(): text += " worn on " + " or ".join(where)
	return text

# Что делает: оружие (цифры из WeaponStats), свет, хранение, бросок
static func _does(ui, item: ItemData) -> Array:
	var out = []
	var s = WeaponStats.of(ui.preview, item)
	if s.kind == "ranged" and s.ammo == null: out.append("has no ammo set up yet")
	elif s.kind == "ranged":
		var ammo = ItemIcons.item_name(ui, s.ammo).to_lower()
		var many = ammo if ammo.ends_with("s") or s.magazine == 1 else ammo + "s"
		out.append("holds %d %s" % [s.magazine, many] if s.magazine > 0 else "fires " + ammo)
		if s.damage > 0.0: out.append("deals %s damage a shot" % WeaponStats._n(s.damage))
		out.append("fires every %s s" % WeaponStats._n(s.reload))
	elif s.kind == "melee":
		out.append("hits for %s damage" % WeaponStats._n(s.damage) if s.damage > 0.0 else "can be swung")
		out.append("%s swings a second" % WeaponStats._n(s.rate))
	if _comp(item, ["Throwable"]): out.append("can be thrown")
	var light = _comp(item, ["LightComponent"])
	if light: out.append("gives light (range %s)" % ItemPreview._attr(light, "range", "100"))
	var box = _comp(item, ["ItemContainer"])
	if box and s.kind == "":
		var capacity = ItemPreview._attr(box, "capacity", "5").to_int()
		out.append("holds %d item%s" % [capacity, "" if capacity == 1 else "s"])
	var wearable = _comp(item, ["Wearable"])
	if wearable:
		var armor = DummyTarget.modifiers_of(wearable).filter(func(m): return m.mult < 1.0)
		if not armor.is_empty(): out.append("protects against damage")
	return out

static func _join_clause(what: String, does: Array) -> String:
	if does.is_empty(): return what
	var list = does.duplicate()
	var last = list.pop_back()
	return what + " that " + (", ".join(list) + " and " if not list.is_empty() else "") + last

# Цена, рецепт, разборка
static func _money(ui, item: ItemData) -> String:
	var parts = []
	var price = CraftCost.price_of(item) if item.enable_price else 0.0
	if price > 0.0: parts.append("it's worth %s mk" % WeaponStats._n(price))
	if item.enable_fabrication and not item.fabrication_components.is_empty():
		var recipe = item.fabrication_components[0]
		var where = Array(ItemPreview._attr(recipe, "suitablefabricators", "fabricator").split(",", false)).map(func(id): return _name(ui, id.strip_edges()))
		var needs = _list(ui, recipe, "RequiredItem")
		parts.append("it's made at the %s" % " or ".join(where) + (" from " + needs if needs != "" else ""))
	if item.enable_deconstruction and not item.deconstruction_components.is_empty():
		var gives = _list(ui, item.deconstruction_components[0], "Item")
		if gives != "": parts.append("it breaks down into " + gives)
	if parts.is_empty(): return ""
	return ", ".join(parts.slice(0, parts.size() - 1)) + (", and " if parts.size() > 2 else (" and " if parts.size() == 2 else "")) + parts[-1]

# «3 steel bars, 2 aluminium and a revolver»
static func _list(ui, root: CustomComponent, element: String) -> String:
	var names = []
	for sub in root.subcomponents:
		if sub.component_name != element: continue
		var id = ItemPreview._attr(sub, "identifier", ItemPreview._attr(sub, "tag", "")).split(",")[0].strip_edges()
		if id == "": continue
		var amount = maxi(ItemPreview._attr(sub, "amount", "1").to_int(), 1)
		var name = _name(ui, id).to_lower()
		names.append(("%d × %s" % [amount, name]) if amount > 1 else name)
	if names.is_empty(): return ""
	if names.size() == 1: return names[0]
	return ", ".join(names.slice(0, names.size() - 1)) + " and " + names[-1]

static func _name(ui, id: String) -> String:
	var found = ui.preview._find_item(id)
	return ItemIcons.item_name(ui, found) if found else id

static func _comp(item: ItemData, names: Array) -> CustomComponent:
	for c in item.custom_components:
		if c.component_name in names: return c
	return null

# Карточка: значок-«i» и текст
static func card(ui, item: ItemData) -> Control:
	var box = UIStyle.panel("Card"); box.name = "ItemSummary"
	var row = UIStyle.hbox(10); box.add_child(row)
	var mark = UIStyle.label("i", 16, UIStyle.ACCENT); mark.custom_minimum_size.x = 14; mark.add_theme_font_override("font", UIStyle.bold_font())
	mark.size_flags_vertical = Control.SIZE_SHRINK_BEGIN; row.add_child(mark)
	var text = UIStyle.label(describe(ui, item), 13, UIStyle.TEXT); text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; text.name = "SummaryText"; row.add_child(text)
	return box
