# FriendlyNames.gd
# Понятные названия и короткие описания для элементов XML: что компонент делает с предметом.
# Имя элемента XML показывается рядом мелким шрифтом — для тех, кто знает формат
class_name FriendlyNames
extends RefCounted

# Компоненты-поведения (корневые элементы <Item>): название, описание
const BEHAVIORS = {
	"Holdable": ["Held in hands", "Characters can pick it up and hold it."],
	"Pickable": ["Can be picked up", "Characters can pick it up and carry it."],
	"Wearable": ["Worn on the body", "Goes into a clothing, armor or headgear slot."],
	"Throwable": ["Can be thrown", "Characters can throw it."],
	"Projectile": ["Is a projectile", "Flies forward and hits targets when launched."],
	"MeleeWeapon": ["Swings to hit", "A melee weapon that hits whatever it swings into."],
	"RangedWeapon": ["Shoots projectiles", "Fires the projectile loaded in it when the trigger is pulled."],
	"Turret": ["Turret", "A mounted gun that aims and fires on its own or from a periscope."],
	"ItemContainer": ["Holds items", "Has slots other items go into, like a magazine, a toolbox or a crate."],
	"PreferredContainer": ["Where bots store it", "Containers bots put it into when they tidy up, and where it spawns."],
	"AITarget": ["Noticed by AI", "How far monsters can see and hear it."],
	"Quality": ["Has quality levels", "Better-made copies get stat bonuses."],
	"RepairTool": ["Repairs or cuts", "Fixes walls and devices, or cuts through them."],
	"MedicalTool": ["Medical tool", "Applies treatments to characters."],
	"WeldingTool": ["Welds", "Repairs walls and uses fuel."],
	"Sprayer": ["Sprays", "Sprays a liquid, like paint."],
	"LightComponent": ["Gives light", "Lights up the area around it."],
	"FlashLight": ["Flashlight", "Shines a light where it's pointed."],
	"Powered": ["Uses power", "Needs electricity to work."],
	"PowerContainer": ["Stores power", "A battery that charges and gives power."],
	"Rope": ["Has a rope", "Attaches a rope to what it hits, like a harpoon."],
	"Propulsion": ["Pushes the user", "Moves the user, like a diving scooter."],
	"ConnectionPanel": ["Has wiring", "Has connections that can be wired."],
	"WifiComponent": ["Radio", "Sends and receives signals wirelessly."],
	"MotionSensor": ["Detects motion", "Sends a signal when something moves near it."],
	"Door": ["Is a door", "Opens and closes."],
	"Engine": ["Engine", "Pushes the submarine."],
	"Pump": ["Pump", "Moves water in or out."],
	"Fabricator": ["Crafting station", "Makes items from ingredients."],
	"Deconstructor": ["Recycling station", "Breaks items into materials."],
	"Reactor": ["Reactor", "Generates power from fuel."],
	"GeneticMaterial": ["Genetic material", "A gene that can be combined and applied."],
	"Growable": ["Grows", "A plant that grows when watered."],
	"Planter": ["Planter", "Holds seeds that grow into plants."],
	"Controller": ["Can be operated", "Characters can operate it, like a periscope."],
	"IdCard": ["ID card", "Opens doors that need access."],
	"Ladder": ["Ladder", "Characters can climb it."],
	"LevelResource": ["Found in levels", "Can be collected from the level, like minerals."],
	"Repairable": ["Can break and be repaired", "Loses condition over time and needs repairs."],
	"Terminal": ["Terminal", "Shows text and sends signals."],
	"Wire": ["Wire", "Connects devices."],
	"Scanner": ["Scanner", "Scans things and sends signals."],
	"ButtonTerminal": ["Button panel", "Has buttons that send signals."],
	"TriggerComponent": ["Trigger area", "Does something to things inside an area."],
	"EntitySpawnerComponent": ["Spawns things", "Spawns creatures or items."],
	"ElectricalDischarger": ["Discharges electricity", "Shocks things around it."],
	"Steering": ["Steering", "Controls where the submarine goes."],
	"Sonar": ["Sonar", "Shows surroundings on a screen."],
	"SkillRequirementHint": ["Shows skill hints", "Tells players which skills make the item work better."],
}

# Вложенные элементы (части компонента)
const PARTS = {
	"StatusEffect": "Effect", "Sound": "Sound", "ParticleEmitter": "Particles", "RequiredItems": "Needs items",
	"RequiredItem": "Needs item", "RequiredSkill": "Needs skill", "Explosion": "Explosion", "Affliction": "Affliction",
	"Attack": "Attack", "Crosshair": "Crosshair", "CrosshairPointer": "Crosshair pointer", "Conditional": "Only if",
	"SpawnItem": "Spawns an item", "Use": "Uses the item inside", "Remove": "Removes itself", "RemoveItem": "Removes an item",
	"LightTexture": "Light texture", "SubContainer": "Extra slots", "Containable": "Accepts", "SlotIcon": "Slot icon",
	"Upgrade": "Upgrade", "Fire": "Starts a fire", "DamageModifier": "Damage resistance", "TriggerAnimation": "Animation",
	"ChargeSound": "Charging sound", "StatValue": "Changes a stat", "SkillModifier": "Changes a skill",
	"ReduceAffliction": "Heals an affliction", "Clear": "Clears", "GuiFrame": "Window layout", "Price": "Store",
	"Item": "Item", "Sprite": "Sprite", "LightComponent": "Light", "Reputation": "Reputation", "Fabricate": "Recipe",
	"Deconstruct": "Deconstruction", "Body": "Physics body", "DecorativeSprite": "Decorative sprite",
	"ParticleEmitterCharge": "Charging particles", "InventoryIcon": "Inventory icon", "BrokenSprite": "Broken sprite",
	"ContainedSprite": "Sprite inside a container", "ClearSubContainerRestrictions": "Clears slot limits",
}

# Когда срабатывает StatusEffect (атрибут type)
const EFFECT_TYPES = {
	"onuse": "when used", "onsecondaryuse": "when aimed", "onimpact": "when it hits something",
	"onactive": "while active", "onbroken": "when broken", "oncontained": "while inside something",
	"onnotcontained": "while not inside anything", "onwearing": "while worn", "onfire": "while on fire",
	"onpicked": "when picked up", "onspawn": "when spawned", "always": "always", "onsuccess": "when used successfully",
	"onfailure": "when use fails", "ondamaged": "when damaged", "onsevered": "when severed", "oninserted": "when put inside",
	"onremoved": "when taken out", "onproducespawned": "when it grows produce", "ondeath": "when the user dies",
	"onopen": "when opened", "onclose": "when closed", "onequip": "when equipped", "onunequip": "when unequipped",
}

const SPRITES = {
	"Sprite": "In the world", "InventoryIcon": "Inventory icon", "BrokenSprite": "When broken",
	"ContainedSprite": "Inside a container", "Crosshair": "Crosshair", "CrosshairPointer": "Crosshair pointer",
	"SlotIcon": "Slot icon",
}

# Группы для выбора поведения
const BEHAVIOR_GROUPS = {
	"Weapons": ["RangedWeapon", "MeleeWeapon", "Projectile", "Throwable", "Turret", "Rope"],
	"Holding and wearing": ["Holdable", "Pickable", "Wearable", "IdCard"],
	"Storage": ["ItemContainer", "PreferredContainer"],
	"Power and signals": ["Powered", "PowerContainer", "LightComponent", "ConnectionPanel", "WifiComponent", "MotionSensor", "Terminal", "ButtonTerminal"],
	"Tools": ["RepairTool", "MedicalTool", "WeldingTool", "Sprayer", "Propulsion", "Scanner"],
	"Other": ["AITarget", "Quality", "Repairable", "Growable", "GeneticMaterial", "LevelResource", "Controller", "TriggerComponent"],
}

# Название элемента: понятное, если известно; иначе — подпись из описания настроек или само имя
static func behavior_name(component_name: String) -> String:
	if BEHAVIORS.has(component_name) and BEHAVIORS[component_name][0] != "": return BEHAVIORS[component_name][0]
	if PARTS.has(component_name): return PARTS[component_name]
	var schema = PropertySchema.for_element(component_name)
	return schema.get("label", component_name) if not schema.is_empty() else component_name

static func description(component_name: String) -> String:
	if BEHAVIORS.has(component_name): return BEHAVIORS[component_name][1]
	return ""

static func sprite_name(component_name: String) -> String:
	return SPRITES.get(component_name, component_name)

# Каноническое написание имени элемента (sound → Sound)
static func canonical(element_name: String) -> String:
	var name = XMLGenerator._canonical_name(element_name)
	if name == name.to_lower():
		for known in [BEHAVIORS, PARTS, SPRITES]:
			for key in known:
				if key.to_lower() == name: return key
		return name.capitalize().replace(" ", "")
	return name

static func _attr(comp: CustomComponent, key: String) -> String:
	for k in comp.attributes:
		if k.to_lower() == key: return str(comp.attributes[k])
	return ""

# Заголовок части: «Effect: when used», «Sound», «Needs item»
static func part_title(comp: CustomComponent) -> String:
	var name = comp.component_name
	if name == "StatusEffect":
		var type = _attr(comp, "type").to_lower()
		return "Effect " + EFFECT_TYPES.get(type, type if type != "" else "(no trigger set)")
	return behavior_name(name)

# Короткое описание содержимого части для списка
static func part_summary(comp: CustomComponent) -> String:
	var bits = []
	match comp.component_name:
		"StatusEffect":
			var target = _attr(comp, "target")
			if target != "": bits.append("affects " + target.replace(",", ", "))
			var inner = []
			for sub in comp.subcomponents: inner.append(part_title(sub).to_lower())
			if not inner.is_empty(): bits.append(", ".join(inner))
		"Sound", "ChargeSound":
			bits.append(_attr(comp, "file").get_file())
		"RequiredItems", "RequiredItem", "Containable":
			var items = _attr(comp, "items")
			if items == "": items = _attr(comp, "identifier")
			if items == "": items = _attr(comp, "identifiers")
			bits.append(items.replace(",", ", "))
		"ParticleEmitter":
			bits.append(_attr(comp, "particle"))
		"Affliction", "ReduceAffliction":
			bits.append(_attr(comp, "identifier"))
			var strength = _attr(comp, "strength")
			if strength == "": strength = _attr(comp, "amount")
			if strength != "": bits.append(strength)
		"Explosion":
			if _attr(comp, "range") != "": bits.append("range " + _attr(comp, "range"))
		"RequiredSkill":
			bits.append("%s %s" % [_attr(comp, "identifier"), _attr(comp, "level")])
		"SpawnItem":
			bits.append(_attr(comp, "identifiers") if _attr(comp, "identifiers") != "" else _attr(comp, "identifier"))
	bits = bits.filter(func(b): return str(b).strip_edges() != "")
	if bits.is_empty():
		var keys = comp.attributes.keys().slice(0, 3)
		for key in keys: bits.append("%s %s" % [key, comp.attributes[key]])
		if comp.attributes.size() > 3: bits.append("…")
	if bits.is_empty(): return "No settings yet"
	return " · ".join(bits)
