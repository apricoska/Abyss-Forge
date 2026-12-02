# CraftCost.gd
# Сколько на самом деле стоит сделать предмет: рецепт раскрывается до сырья (ингредиенты, у которых есть свой рецепт
# в проекте или в игре, раскладываются дальше), цена сырья — его baseprice. Итог: марки, общее время, навыки,
# список сырья. Сравнение с ценой в магазине — дешевле ли сделать, чем купить
class_name CraftCost
extends RefCounted

const MAX_DEPTH = 4
const BASIC = ["steel", "aluminium", "copper", "iron", "lead", "tin", "zinc", "carbon", "sodium", "potassium", "silicon",
	"plastic", "rubber", "titanium", "uranium", "thorium", "magnesium", "calcium", "chlorine", "phosphorus", "lithium"]

# {ok, marks, time, skills: {id: уровень}, raw: {id: штук}, missing: [id], steps: число рецептов}
static func of(ui, item: ItemData) -> Dictionary:
	var out = {"ok": false, "marks": 0.0, "time": 0.0, "skills": {}, "raw": {}, "missing": [], "steps": 0}
	var recipe = _recipe(item)
	if recipe == null: return out
	out.ok = true
	_expand(ui, recipe, 1.0, 0, {item.identifier: true}, out)
	return out

static func _recipe(item: ItemData) -> CustomComponent:
	if item == null or item.fabrication_components.is_empty() or not item.enable_fabrication: return null
	return item.fabrication_components[0]

static func _expand(ui, recipe: CustomComponent, times: float, depth: int, visiting: Dictionary, out: Dictionary) -> void:
	out.steps += 1
	var made = maxf(ItemPreview._attr(recipe, "amount", "1").to_float(), 1.0)
	var k = times / made
	out.time += ItemPreview._attr(recipe, "requiredtime", "1").to_float() * k
	for sub in recipe.subcomponents:
		match sub.component_name.to_lower():
			"requiredskill":
				var id = ItemPreview._attr(sub, "identifier")
				out.skills[id] = maxf(out.skills.get(id, 0.0), ItemPreview._attr(sub, "level", "0").to_float())
			"requireditem":
				var id = ItemPreview._attr(sub, "identifier")
				if id == "": id = ItemPreview._attr(sub, "tag")
				id = id.split(",")[0].strip_edges()
				var amount = maxf(ItemPreview._attr(sub, "amount", "1").to_float(), 1.0) * k
				var part = ui.preview._find_item(id)
				if part == null: out.missing.append(id); continue
				var inner = _recipe(part)
				if inner and depth < MAX_DEPTH and not visiting.has(part.identifier) and part.identifier.to_lower() not in BASIC:
					visiting[part.identifier] = true
					_expand(ui, inner, amount, depth + 1, visiting, out)
					visiting.erase(part.identifier)
				else:
					out.raw[part.identifier] = out.raw.get(part.identifier, 0.0) + amount
					out.marks += price_of(part) * amount

static func price_of(item: ItemData) -> float:
	if item == null or item.price_components.is_empty(): return 0.0
	return ItemPreview._attr(item.price_components[0], "baseprice", "0").to_float()

static func _n(v: float) -> String:
	return str(snappedf(v, 0.1)).trim_suffix(".0")

# Карточка для страницы Crafting
static func card(ui, item: ItemData) -> Control:
	var c = of(ui, item)
	if not c.ok: return null
	var box = UIStyle.panel("Card"); box.name = "CraftCost"
	var col = UIStyle.vbox(8); box.add_child(col)
	var row = HFlowContainer.new(); row.add_theme_constant_override("h_separation", 8); col.add_child(row)
	row.add_child(WeaponStats._tile("Materials cost", _n(c.marks) + " mk"))
	row.add_child(WeaponStats._tile("Total time", _n(c.time) + " s"))
	row.add_child(WeaponStats._tile("Recipes in the chain", str(c.steps)))
	var price = price_of(item) if item.enable_price else 0.0
	if price > 0.0: row.add_child(WeaponStats._tile("Store price", _n(price) + " mk"))
	var raw = []
	for id in c.raw: raw.append("%s × %s" % [_n(c.raw[id]), ui.item_display_name(ui.preview._find_item(id)) if ui.preview._find_item(id) else id])
	if not raw.is_empty():
		var l = UIStyle.label("Raw materials: " + ", ".join(raw), 12, UIStyle.TEXT_2); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(l)
	if not c.skills.is_empty():
		var skills = []
		for id in c.skills: skills.append("%s %d" % [id.capitalize(), c.skills[id]])
		col.add_child(UIStyle.label("Skills along the way: " + ", ".join(skills), 12, UIStyle.TEXT_2))
	if not c.missing.is_empty():
		col.add_child(UIStyle.label("Unknown ingredients (not counted): " + ", ".join(c.missing), 12, UIStyle.WARN))
	if price > 0.0 and c.marks > 0.0:
		var ratio = c.marks / price
		var verdict = "Crafting costs %d%% of the store price." % roundi(ratio * 100.0)
		var color = UIStyle.TEXT_2
		if ratio < 0.4: verdict += " Much cheaper than buying — players will always craft it."; color = UIStyle.WARN
		elif ratio > 1.2: verdict += " Dearer than buying — few will bother crafting it."; color = UIStyle.WARN
		var v = UIStyle.label(verdict, 13, color); v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(v)
	return box
