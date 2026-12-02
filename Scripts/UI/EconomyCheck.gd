# EconomyCheck.gd
# Магазины и деньги на странице Shop: в каких магазинах продаётся и почём (baseprice × multiplier у <Price
# storeidentifier>), сколько стоит сделать (CraftCost) и сколько стоит то, во что разбирается. Предупреждает о
# «печатном станке»: купить и разобрать дороже покупки, сделать и разобрать — больше, чем потратили
class_name EconomyCheck
extends RefCounted

# {stores: [{id, name, sold, price}], price, craft, scrap, warnings: [текст], notes: [текст]}
static func check(ui, item: ItemData) -> Dictionary:
	var out = {"stores": [], "price": 0.0, "craft": -1.0, "scrap": 0.0, "warnings": [], "notes": []}
	var root = item.price_components[0] if item.enable_price and not item.price_components.is_empty() else null
	if root == null: return out
	out.price = ItemPreview._attr(root, "baseprice", "0").to_float()
	var default_sold = ItemPreview._attr(root, "soldbydefault", "true").to_lower() != "false"
	for store in root.subcomponents:
		if store.component_name != "Price": continue
		var id = ItemPreview._attr(store, "storeidentifier").to_lower()
		var sold = ItemPreview._attr(store, "sold", "true" if default_sold else "false").to_lower() != "false"
		out.stores.append({"id": id, "name": SectionPage.STORES.get(id, [id])[0], "sold": sold,
			"price": out.price * ItemPreview._attr(store, "multiplier", "1").to_float()})
	var cheapest = out.price
	for s in out.stores:
		if s.sold: cheapest = minf(cheapest, s.price)
	var cost = CraftCost.of(ui, item)
	if cost.ok and cost.missing.is_empty(): out.craft = cost.marks
	if item.enable_deconstruction and not item.deconstruction_components.is_empty():
		for sub in item.deconstruction_components[0].subcomponents:
			if sub.component_name != "Item": continue
			var part = ui.preview._find_item(ItemPreview._attr(sub, "identifier"))
			out.scrap += CraftCost.price_of(part) * maxf(ItemPreview._attr(sub, "amount", "1").to_float(), 1.0)
	var sold_anywhere = out.stores.any(func(s): return s.sold) or (out.stores.is_empty() and default_sold)
	if not sold_anywhere: out.notes.append("No store sells it: players can only find or craft it.")
	if sold_anywhere and out.scrap > cheapest and cheapest > 0.0:
		out.warnings.append("Buying it for %s mk and deconstructing it gives %s mk of materials: players can make money this way." % [_n(cheapest), _n(out.scrap)])
	if out.craft >= 0.0 and out.scrap > out.craft and out.craft > 0.0:
		out.warnings.append("Crafting it costs %s mk of materials but deconstructing it gives %s mk back: a loop that makes materials." % [_n(out.craft), _n(out.scrap)])
	if out.craft >= 0.0 and sold_anywhere and cheapest > 0.0:
		if out.craft > cheapest * 1.5: out.notes.append("Crafting it (%s mk of materials) costs much more than buying it (%s mk)." % [_n(out.craft), _n(cheapest)])
		elif out.craft < cheapest * 0.25: out.notes.append("Crafting it (%s mk of materials) is far cheaper than buying it (%s mk)." % [_n(out.craft), _n(cheapest)])
	return out

static func _n(v: float) -> String:
	return str(snappedf(v, 1.0)).trim_suffix(".0")

# Карточка для страницы Shop
static func card(ui, item: ItemData) -> Control:
	var c = check(ui, item)
	if c.price <= 0.0 and c.stores.is_empty(): return null
	var box = UIStyle.panel("Card"); box.name = "EconomyCheck"
	var col = UIStyle.vbox(6); box.add_child(col)
	if c.stores.is_empty(): col.add_child(UIStyle.label("Every store: %s mk (no store-specific prices)" % _n(c.price), 12, UIStyle.TEXT_2))
	else:
		var grid = GridContainer.new(); grid.columns = 3; grid.add_theme_constant_override("h_separation", 18); col.add_child(grid)
		for h in ["Store", "Sells it?", "Price"]: grid.add_child(UIStyle.label(h, 11, UIStyle.MUTED))
		for s in c.stores:
			grid.add_child(UIStyle.label(s.name, 12))
			grid.add_child(UIStyle.label("yes" if s.sold else "no", 12, UIStyle.TEXT if s.sold else UIStyle.MUTED))
			grid.add_child(UIStyle.label(_n(s.price) + " mk", 12, UIStyle.TEXT if s.sold else UIStyle.MUTED))
	var money = []
	if c.craft >= 0.0: money.append("Materials to craft: %s mk" % _n(c.craft))
	if c.scrap > 0.0: money.append("Deconstructs into: %s mk" % _n(c.scrap))
	if not money.is_empty(): col.add_child(UIStyle.label(" · ".join(money), 12, UIStyle.TEXT_2))
	for w in c.warnings:
		var l = UIStyle.label("! " + w, 12, UIStyle.WARN); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(l)
	for n in c.notes:
		var l = UIStyle.label(n, 12, UIStyle.TEXT_2); l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(l)
	if c.warnings.is_empty() and c.notes.is_empty(): col.add_child(UIStyle.label("No money loops found.", 12, UIStyle.ACCENT))
	return box
