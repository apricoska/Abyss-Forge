# ItemShowcase.gd
# Наглядные куски для Overview и Shop:
#  - use_flow: как предметом пользуются, по шагам (взять → прицелиться → выстрел → снаряд → попадание → взрыв…),
#    у шага — значок, что он делает и его эффекты; щелчок открывает нужную часть
#  - hover_card: подсказка предмета при наведении, как в инвентаре игры (имя, категория, описание, урон, цена)
#  - store_preview: строка магазина — значок, имя, цена и запас в выбранном магазине
class_name ItemShowcase
extends RefCounted

const EFFECT_WORDS = {"sound": "sound", "particleemitter": "particles", "explosion": "explosion", "affliction": "affliction",
	"spawnitem": "spawns an item", "fire": "fire", "use": "uses what's inside", "remove": "removes itself"}

# ---------- шаги использования ----------

static func use_flow(ui, item: ItemData) -> Control:
	var steps = _steps(ui, item)
	if steps.is_empty(): return null
	var flow = HFlowContainer.new(); flow.name = "UseFlow"
	flow.add_theme_constant_override("h_separation", 6); flow.add_theme_constant_override("v_separation", 8)
	for i in steps.size():
		if i > 0:
			var arrow = UIStyle.label("→", 20, UIStyle.ACCENT); arrow.custom_minimum_size.y = 64; arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			flow.add_child(arrow)
		flow.add_child(_step_card(ui, steps[i]))
	return flow

static func _step_card(ui, step: Dictionary) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = Vector2(150, 64)
	b.tooltip_text = step.get("tip", step.detail)
	if step.get("comp") != null: b.pressed.connect(func(): ui.open_page("component", step.comp))
	var row = UIStyle.hbox(8); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 8; row.offset_right = -8
	b.add_child(row)
	var pic = TextureRect.new(); pic.texture = step.get("icon"); pic.custom_minimum_size = Vector2(28, 28)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER; pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(pic)
	var texts = UIStyle.vbox(0); texts.alignment = BoxContainer.ALIGNMENT_CENTER; texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
	var title = UIStyle.label(step.title, 13); title.add_theme_font_override("font", UIStyle.bold_font()); title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(title)
	var detail = UIStyle.label(step.detail, 11, UIStyle.TEXT_2); detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.clip_text = true; detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS; detail.custom_minimum_size.x = 100
	texts.add_child(detail)
	return b

# Что делают эффекты компонента данного типа: «sound, particles, explosion»
static func _effects(comp: CustomComponent, types: Array) -> String:
	var words = []
	for effect in EffectsSim.status_effects_of(comp, types):
		for sub in effect.subcomponents:
			var w = EFFECT_WORDS.get(sub.component_name.to_lower(), "")
			if w != "" and w not in words: words.append(w)
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() == "sound" and ItemPreview._attr(sub, "type").to_lower() in types and "sound" not in words: words.append("sound")
	return ", ".join(words)

static func _steps(ui, item: ItemData) -> Array:
	var p: ItemPreview = ui.preview
	var steps = []
	var comp = func(n): return p._component(item, n)
	var hold = comp.call("Holdable"); var pick = comp.call("Pickable"); var wear = comp.call("Wearable")
	var gun = comp.call("RangedWeapon"); var melee = comp.call("MeleeWeapon"); var thrower = comp.call("Throwable")
	var box = comp.call("ItemContainer"); var light = comp.call("LightComponent"); var push = comp.call("Propulsion")
	if hold or thrower:
		var slots = ItemPreview._attr(hold if hold else thrower, "slots", "Any,RightHand+LeftHand")
		steps.append({"title": "Hold", "detail": "both hands" if "RightHand+LeftHand" in slots else "one hand", "icon": GameIcons.behavior_icon(ui, "Holdable"), "comp": hold if hold else thrower})
	elif pick: steps.append({"title": "Pick up", "detail": ItemPreview._attr(pick, "slots", "Any"), "icon": GameIcons.behavior_icon(ui, "Pickable"), "comp": pick})
	if wear: steps.append({"title": "Wear", "detail": ItemPreview._attr(wear, "slots", "").replace("Any,", ""), "icon": GameIcons.behavior_icon(ui, "Wearable"), "comp": wear,
		"tip": "While worn: " + (_effects(wear, ["onwearing"]) if _effects(wear, ["onwearing"]) != "" else "no effects")})
	if box:
		var fits = []
		for g in ItemPreview.slot_groups(box):
			for rule in g.rules: fits += ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"])
		steps.append({"title": "Load", "detail": ", ".join(fits.slice(0, 3)) if not fits.is_empty() else "anything", "icon": GameIcons.behavior_icon(ui, "ItemContainer"), "comp": box})
	if gun:
		steps.append({"title": "Aim", "detail": "right mouse", "icon": null, "comp": hold if hold else gun})
		var fx = _effects(gun, ["onuse"])
		steps.append({"title": "Fire", "detail": ("%d projectiles" % int(WeaponStats._f(gun, "projectilecount", 1.0)) if WeaponStats._f(gun, "projectilecount", 1.0) > 1 else "left mouse") + (" · " + fx if fx != "" else ""),
			"icon": GameIcons.behavior_icon(ui, "RangedWeapon"), "comp": gun, "tip": "On fire: " + (fx if fx != "" else "nothing extra")})
		var ammo = p.find_ammo(item)
		if ammo:
			var projectile = p._component(ammo, "Projectile")
			steps.append({"title": "Projectile", "detail": ui.item_display_name(ammo), "icon": ItemIcons.item_icon(ui, ammo), "comp": null,
				"tip": "Ammo: %s (%s)" % [ui.item_display_name(ammo), ammo.identifier]})
			var stats = WeaponStats.of(p, item)
			if projectile or stats.damage > 0.0:
				steps.append({"title": "Hit", "detail": "%s damage" % WeaponStats._n(stats.damage) + (" · stun %ss" % WeaponStats._n(stats.stun) if stats.stun > 0.0 else ""), "icon": null, "comp": null})
			if EffectsSim.status_effects(ammo, ["onimpact"]).any(func(e): return e.subcomponents.any(func(s): return s.component_name.to_lower() == "explosion")):
				steps.append({"title": "Explodes", "detail": "on impact", "icon": null, "comp": null})
	if melee:
		var stats = WeaponStats.of(p, item)
		steps.append({"title": "Swing", "detail": "left mouse while aiming", "icon": GameIcons.behavior_icon(ui, "MeleeWeapon"), "comp": melee})
		steps.append({"title": "Hit", "detail": "%s damage" % WeaponStats._n(stats.damage), "icon": null, "comp": melee})
	if thrower:
		steps.append({"title": "Throw", "detail": "force %s" % ItemPreview._attr(thrower, "throwforce", "1"), "icon": GameIcons.behavior_icon(ui, "Throwable"), "comp": thrower})
		var impact = _effects(thrower, ["onimpact", "onsecondaryuse", "onuse"])
		for c in item.custom_components: impact = impact if impact != "" else _effects(c, ["onimpact"])
		if impact != "": steps.append({"title": "Lands", "detail": impact, "icon": null, "comp": thrower})
	if light: steps.append({"title": "Shines", "detail": "%s px%s" % [ItemPreview._attr(light, "range", "100"), " · needs power" if WeaponStats._f(light, "powerconsumption", 0.0) > 0.0 else ""],
		"icon": GameIcons.behavior_icon(ui, "LightComponent"), "comp": light})
	if push: steps.append({"title": "Pushes", "detail": "force %s" % ItemPreview._attr(push, "force", "0"), "icon": GameIcons.behavior_icon(ui, "Propulsion"), "comp": push})
	return steps

# Подсказка предмета при наведении, как в инвентаре игры: имя, категория, описание, урон, цена; extra — строка снизу
static func hover_card(ui, item: ItemData, extra := "") -> Control:
	var sand = Color8(228, 217, 167)
	var col = UIStyle.vbox(3); col.custom_minimum_size.x = 240; col.name = "ItemHoverCard"
	var name = UIStyle.label(ItemIcons.item_name(ui, item), 15, sand); name.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(name)
	if item.category != "": col.add_child(UIStyle.label(item.category.split(",")[0].strip_edges(), 11, GameIcons.category_color(item.category)))
	var desc = ItemIcons.item_description(ui, item)
	if desc != "":
		var d = UIStyle.label(desc, 12, Color(sand, 0.85)); d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; d.custom_minimum_size.x = 260; col.add_child(d)
	if ui.preview:
		var s = WeaponStats.of(ui.preview, item)
		if s.kind != "" and s.damage > 0.0:
			col.add_child(UIStyle.label("%s damage · %s DPS" % [WeaponStats._n(s.damage), WeaponStats._n(s.dps)], 12, Color8(245, 105, 105)))
	var price = CraftCost.price_of(item)
	if price > 0.0: col.add_child(UIStyle.label("Value: %s mk" % WeaponStats._n(price), 12, Color(sand, 0.7)))
	var foot = item.identifier if extra == "" or extra == item.identifier else extra
	col.add_child(UIStyle.mono(foot, 10, UIStyle.MUTED))
	return col

# ---------- в магазине ----------

static func store_preview(ui, item: ItemData) -> Control:
	var price = item.price_components[0] if item.enable_price and not item.price_components.is_empty() else null
	if price == null: return null
	var stores = price.subcomponents.filter(func(c): return c.component_name == "Price")
	var col = UIStyle.vbox(8); col.name = "StorePreview"
	var pick = OptionButton.new(); pick.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pick.add_item("Any store (base price)")
	for s in stores: pick.add_item(SectionPage.STORES.get(ItemPreview._attr(s, "storeidentifier").to_lower(), [ItemPreview._attr(s, "storeidentifier")])[0])
	col.add_child(pick)
	var listing = PanelContainer.new(); listing.theme_type_variation = "Card"; col.add_child(listing)
	var row = UIStyle.hbox(12); listing.add_child(row)
	var icon = TextureRect.new(); icon.texture = ui.item_thumbnail(item); icon.custom_minimum_size = Vector2(56, 56)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(icon)
	var texts = UIStyle.vbox(2); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; texts.alignment = BoxContainer.ALIGNMENT_CENTER; row.add_child(texts)
	var name = UIStyle.label(ui.item_display_name(item), 15); name.add_theme_font_override("font", UIStyle.bold_font()); texts.add_child(name)
	var stock = UIStyle.label("", 12, UIStyle.TEXT_2); texts.add_child(stock)
	var cost = UIStyle.label("", 18, Color8(228, 217, 167)); cost.add_theme_font_override("font", UIStyle.bold_font()); row.add_child(cost)
	var buy = UIStyle.button("Buy", "How the store's buy button looks", null); buy.custom_minimum_size = Vector2(80, 34); buy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(buy)
	var update = func(index: int):
		var base = ItemPreview._attr(price, "baseprice", "0").to_float()
		if index <= 0:
			cost.text = "%s mk" % WeaponStats._n(base); stock.text = "Sold in %d store%s" % [stores.size(), "" if stores.size() == 1 else "s"]
			return
		var s = stores[index - 1]
		var sold = ItemPreview._attr(s, "sold", ItemPreview._attr(price, "sold", "true")).to_lower() != "false"
		cost.text = "%s mk" % WeaponStats._n(base * ItemPreview._attr(s, "multiplier", "1").to_float())
		var low = ItemPreview._attr(s, "minavailable", ItemPreview._attr(price, "minavailable", "?")); var high = ItemPreview._attr(s, "maxavailable", ItemPreview._attr(price, "maxavailable", "?"))
		stock.text = ("%s–%s in stock" % [low, high]) if sold else "Not sold here — the store only buys it"
		buy.disabled = not sold
	pick.item_selected.connect(update)
	update.call(0)
	return col
