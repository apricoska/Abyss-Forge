# ItemDoctor.gd
# «Почему это не работает?»: простыми словами, что в игре не случится и почему, и кнопка, которая это чинит.
# Оружие без патронов или без слота для них, свет без питания, снаряд без урона, носимое без картинки на теле,
# предмет, который нельзя взять, рецепт из ничего
class_name ItemDoctor
extends RefCounted

# [{text, fix_label, fix: Callable, go: Callable}]
static func diagnose(ui, item: ItemData) -> Array:
	var out = []
	var p: ItemPreview = ui.preview
	var gun = p._component(item, "RangedWeapon")
	var melee = p._component(item, "MeleeWeapon")
	var light = p._component(item, "LightComponent")
	var wear = p._component(item, "Wearable")
	var holdable = item.custom_components.any(func(c): return c.component_name in ["Holdable", "Pickable", "Throwable", "Wearable"])
	var unread = PropertySchema.ignored_in_item(item)
	if not unread.is_empty():
		var names = []
		for f in unread:
			var n = f.attr if f.attr != "" else "<%s>" % f.comp.component_name
			if n not in names: names.append(n)
		out.append({"text": "%d setting%s the game ignores: %s." % [unread.size(), "" if unread.size() == 1 else "s", ", ".join(names.slice(0, 6)) + ("…" if names.size() > 6 else "")],
			"fix_label": "Remove them", "fix": func():
				PropertySchema.remove_ignored(item, PropertySchema.ignored_in_item(item))
				ui._maybe_take_snapshot(); ui.update_ui_from_item(true)})
	if (gun or melee) and not holdable:
		out.append({"text": "Nobody can use it: a weapon needs to be held, but nothing lets you pick it up.", "fix_label": "Add Holdable",
			"fix": func(): ui.add_behavior("Holdable")})
	if gun:
		var needed = []
		for sub in gun.subcomponents:
			if sub.component_name == "RequiredItems" and ItemPreview._attr(sub, "type", "").to_lower() == "contained":
				needed += ItemPreview._id_list(sub, ["items", "item", "identifiers", "identifier"])
		var box = p._component(item, "ItemContainer")
		if needed.is_empty() and p.find_ammo(item) == null:
			out.append({"text": "Fires nothing: it has no ammo. A gun shoots the projectile that's inside it.", "fix_label": "Choose ammo…",
				"fix": func(): Pickers.open_items(ui, "", true, func(a): SmartDefaults._set_ammo(ui, gun, a), false, "Which ammo does it shoot?")})
		for id in needed:
			var accepted = false
			if box:
				for g in ItemPreview.slot_groups(box):
					for rule in g.rules:
						if id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]): accepted = true
			if not accepted:
				out.append({"text": "Fires nothing: it needs \"%s\" inside, but no slot accepts it." % id, "fix_label": "Add a slot for it",
					"fix": func(): SmartDefaults._set_ammo(ui, gun, id)})
	var ammo_projectile = p._component(item, "Projectile")
	if ammo_projectile and not ammo_projectile.subcomponents.any(func(c): return c.component_name == "Attack") \
		and EffectsSim.status_effects(item, ["onimpact"]).is_empty():
		out.append({"text": "Hits for nothing: the projectile has no Attack and no impact effect.", "fix_label": "Add 10 gunshot damage",
			"fix": func(): _add_damage(ui, ammo_projectile)})
	if light and WeaponStats._f(light, "powerconsumption", 0.0) > 0.0:
		var powered = false
		for effect in EffectsSim.status_effects(item, ["onwearing", "always", "onactive"]):
			if EffectsSim._lower(effect).get("voltage", "0").to_float() > 0.0: powered = true
		if not powered and not item.custom_components.any(func(c): return c.component_name == "ItemContainer"):
			out.append({"text": "Stays dark: the light uses power, but nothing powers it (no battery slot or voltage effect).", "fix_label": "Add a battery slot",
					"fix": func(): _add_battery_slot(ui, item)})
	if wear and not wear.subcomponents.any(func(c): return c.component_name.to_lower() == "sprite"):
		out.append({"text": "Invisible when worn: the Wearable has no sprite for a body part.", "fix_label": "Open it", "fix": func(): ui.open_page("component", wear)})
	if item.visual_components.is_empty():
		out.append({"text": "Invisible: the item has no sprite.", "fix_label": "Go to Looks", "fix": func(): ui.open_page("looks")})
	else:
		var sprite = item.get_visual_component_by_name("Sprite")
		if sprite and ui._resolve_texture_path(str(sprite.attributes.get("texture", ""))) == "":
			out.append({"text": "Invisible: its texture file can't be found.", "fix_label": "Go to Looks", "fix": func(): ui.open_page("looks")})
	if item.enable_fabrication and not item.fabrication_components.is_empty() and not item.fabrication_components[0].subcomponents.any(func(c): return c.component_name == "RequiredItem"):
		out.append({"text": "Made from nothing: the recipe has no ingredients.", "fix_label": "Go to Crafting", "fix": func(): ui.open_page("crafting")})
	return out

static func _add_damage(ui, projectile: CustomComponent) -> void:
	var attack = SmartDefaults._part(projectile, "Attack", {"structuredamage": "10"})
	SmartDefaults._part(attack, "Affliction", {"identifier": "gunshotwound", "strength": "10"})
	ui._maybe_take_snapshot(); ui._rebuild_page(); ui.toast("The projectile now hits for 10 gunshot damage.")

static func _add_battery_slot(ui, item: ItemData) -> void:
	var box = CustomComponent.new(); box.component_name = "ItemContainer"; box.attributes = {"capacity": "1"}
	SmartDefaults._part(box, "Containable", {"items": "mobilebattery"})
	item.add_custom_component(box); ui._maybe_take_snapshot(); ui._rebuild_page(); ui.toast("Added a slot for a battery.")

# Карточка «Почему не работает?» (null — всё в порядке)
static func card(ui, item: ItemData) -> Control:
	var found = diagnose(ui, item)
	if found.is_empty(): return null
	var box = UIStyle.panel("WarningBanner"); box.name = "ItemDoctor"
	var col = UIStyle.vbox(6); box.add_child(col)
	var head = UIStyle.label("Why won't it work in the game?", 14, UIStyle.WARN); head.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(head)
	for f in found:
		var row = UIStyle.hbox(10); col.add_child(row)
		var text = UIStyle.label("• " + f.text, 13, UIStyle.TEXT); text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(text)
		var fix = UIStyle.button(f.fix_label, "", f.fix); fix.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(fix)
	return box
