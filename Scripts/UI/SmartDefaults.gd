# SmartDefaults.gd
# Умные заготовки: только что добавленное поведение сразу получает то, без чего не работает, как у предметов игры.
# Оружие — руки (Holdable), прицел, слот для патронов и требование патронов (спросим, каких); удар — руки и урон;
# контейнер — спросим, что в него кладут; свет — дальность и цвет. Уже заданное не трогаем.
# Возвращает, что сделано (для всплывающей подсказки)
class_name SmartDefaults
extends RefCounted

const CROSSHAIRS = "Content/Items/Weapons/Crosshairs.png"

static func apply(ui, comp: CustomComponent) -> String:
	var item: ItemData = ui.current_item
	match comp.component_name:
		"Holdable":
			_defaults(comp, {"slots": "Any,RightHand+LeftHand", "holdpos": "0,0", "handle1": "0,0", "holdangle": "0"})
			return "Holdable: it can be held in both hands and carried in any slot."
		"Pickable":
			_defaults(comp, {"slots": "Any"})
			return "Pickable: it goes into any inventory slot."
		"Wearable":
			_defaults(comp, {"slots": "Any,OuterClothes"})
			return "Wearable: worn as outer clothes. Add sprites for the body parts on its page."
		"Throwable":
			_defaults(comp, {"slots": "Any,RightHand+LeftHand", "throwforce": "4", "holdpos": "0,0", "handle1": "0,0"})
			return "Throwable: thrown with a force of 4 from either hand."
		"LightComponent":
			_defaults(comp, {"range": "400", "lightcolor": "255,240,200,255", "ison": "true"})
			return "Light: a warm light with a 4 m range."
		"MeleeWeapon":
			_defaults(comp, {"reload": "0.5", "slots": "Any,RightHand+LeftHand", "holdpos": "0,0", "aimpos": "45,10", "handle1": "0,0"})
			if not comp.subcomponents.any(func(c): return c.component_name == "Attack"):
				var attack = _part(comp, "Attack", {"targetimpulse": "2"})
				_part(attack, "Affliction", {"identifier": "blunttrauma", "strength": "10"})
			return "Melee weapon: swings and hits for 10 blunt trauma."
		"RangedWeapon":
			_defaults(comp, {"reload": "0.5", "spread": "2", "unskilledspread": "10", "barrelpos": "0,0"})
			var added = []
			if not item.custom_components.any(func(c): return c.component_name == "Holdable"):
				var hold = CustomComponent.new(); hold.component_name = "Holdable"
				_defaults(hold, {"slots": "Any,RightHand+LeftHand", "aimpos": "60,0", "holdpos": "40,-20", "handle1": "0,0", "holdangle": "30"})
				item.add_custom_component(hold); added.append("hands (Holdable)")
			if not comp.subcomponents.any(func(c): return c.component_name == "Crosshair"):
				_part(comp, "Crosshair", {"texture": CROSSHAIRS, "sourcerect": "0,256,256,256"})
				_part(comp, "CrosshairPointer", {"texture": CROSSHAIRS, "sourcerect": "256,256,256,256"})
				_defaults(comp, {"crosshairscale": "0.2"})
				added.append("the game's crosshair")
			# Каких патронов — спросить картинками; слот и требование — по выбору
			Pickers.open_items(ui, "", true, func(ammo: String): _set_ammo(ui, comp, ammo), false, "Which ammo does it shoot?")
			return "Gun: added %s. Choose its ammo in the window." % " and ".join(added) if not added.is_empty() else "Gun: choose its ammo in the window."
		"ItemContainer":
			_defaults(comp, {"capacity": "1"})
			Pickers.open_items(ui, "", false, func(value: String): _set_fits(ui, comp, value), false, "What goes into it?")
			return "Container: one slot. Choose what fits in the window."
	return ""

# Патроны: слот в контейнере предмета (или новый контейнер) и требование RequiredItems type="Contained" у оружия
static func _set_ammo(ui, gun: CustomComponent, ammo: String) -> void:
	if ammo == "": return
	var item: ItemData = ui.current_item
	var box = null
	for c in item.custom_components:
		if c.component_name == "ItemContainer": box = c
	if box == null:
		box = CustomComponent.new(); box.component_name = "ItemContainer"
		_defaults(box, {"capacity": "1", "maxstacksize": "6", "hideitems": "true"})
		item.add_custom_component(box)
	if not box.subcomponents.any(func(c): return c.component_name == "Containable" and ammo in str(c.attributes.get("items", ""))):
		_part(box, "Containable", {"items": ammo})
	if not gun.subcomponents.any(func(c): return c.component_name == "RequiredItems"):
		_part(gun, "RequiredItems", {"items": ammo, "type": "Contained", "msg": "ItemMsgAmmoRequired"})
	ui._maybe_take_snapshot(); ui._rebuild_page(); ui.sidebar.refresh()
	ui.toast("Loads \"%s\": added a slot for it and made the gun need it." % ammo)

static func _set_fits(ui, box: CustomComponent, value: String) -> void:
	SlotEditor._set_rules(box, Array(value.split(",", false)).map(func(s): return s.strip_edges().to_lower()))
	ui._maybe_take_snapshot(); ui._rebuild_page()

static func _defaults(comp: CustomComponent, values: Dictionary) -> void:
	var present = comp.attributes.keys().map(func(k): return str(k).to_lower())
	for key in values:
		if key not in present: comp.attributes[key] = values[key]

static func _part(parent: CustomComponent, type_name: String, attributes: Dictionary) -> CustomComponent:
	var part = CustomComponent.new(); part.component_name = type_name; part.attributes = attributes.duplicate()
	parent.add_subcomponent(part)
	return part
