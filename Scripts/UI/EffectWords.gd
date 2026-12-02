# EffectWords.gd
# <StatusEffect> обычными словами, одинаково везде (плитки, раскрытая часть, шкала времени, сводка предмета):
# «When used: lowers condition by 10 per second, causes 15 burn, plays a sound · on the user · for 3 s · only if it's in water».
# Атрибуты, которых нет у самого StatusEffect (StatusEffect.cs: всё, кроме своих настроек), игра меняет у цели:
# с setvalue — ставит значение, иначе прибавляет (у длящихся эффектов — в секунду, если нет disabledeltatime)
class_name EffectWords

# Собственные настройки StatusEffect — не «изменения цели»
const OWN = ["type", "target", "targettype", "targets", "targetnames", "targetidentifiers", "targettags", "targetlimb", "targetlimbs",
	"severlimbs", "severlimbsprobability", "delay", "delaytype", "interval", "duration", "lifetime", "range", "comparison", "conditionalcomparison",
	"setvalue", "disabledeltatime", "stackable", "allowwhenbroken", "checkconditionalalways", "tags", "settags", "statuseffecttags",
	"oneshot", "sound", "soundselectionmode", "forceplaysounds", "playsoundonrequireditemfailure", "allowedafflictions", "requiredafflictions",
	"offset", "randomoffset", "offsetcopiesentitytransform", "targetslot", "targetitemcomponent", "multiplyafflictionsbymaxvitality",
	"resetdurationwhenreapplied", "onlyinside", "onlyoutside", "onlyplayertriggered", "onlywhendamagedbyplayer", "evententitytag",
	"eventtargettag", "eventusertag", "unlockrecipe", "unlockrecipes", "cangivemedicalskill", "spawnitemrandomly", "dontcleanup",
	"usablein", "randomcondition", "ignoresignals", "camerashake", "fireprobability"]

# Эффект срабатывает раз (не каждую секунду): прибавка без «per second»
const ONE_SHOT = ["onuse", "onsecondaryuse", "onimpact", "onbroken", "onpicked", "onspawn", "onsuccess", "onfailure", "ondamaged",
	"onsevered", "oninserted", "onremoved", "ondeath", "onopen", "onclose", "onequip", "onunequip", "onproducespawned"]

# Флажки цели: [что значит true, что значит false]
const FLAGS = {
	"hideface": ["hides the face", "shows the face"], "usehulloxygen": ["breathes the room's air", "uses its own air, not the room's"],
	"obstructvision": ["blurs vision", "clears vision"], "lockhands": ["locks the hands", "frees the hands"],
	"disablerunning": ["stops running", "allows running"], "indetectable": ["hides from sonar and bots", "can be detected again"],
	"canbepicked": ["can be picked up", "can't be picked up"], "noninteractable": ["can't be used", "can be used again"],
	"indestructible": ["becomes unbreakable", "can break again"], "isdangerous": ["is marked dangerous", "is no longer dangerous"],
	"recoilstabilized": ["steadies the recoil", "stops steadying the recoil"], "stuck": ["gets stuck", "gets unstuck"],
	"disabled": ["is disabled", "is enabled"], "snapped": ["snaps", "is whole again"], "ignoremeleeweapons": ["ignores melee hits", "takes melee hits"],
	"disablefocusingonentities": ["can't focus on things", "can focus on things"],
}

# Понятные названия частых свойств цели
const NAMES = {
	"condition": "condition", "oxygenavailable": "oxygen", "oxygen": "oxygen", "speedmultiplier": "walking speed",
	"recoilstabilized": "recoil steadiness", "ison": "it", "isactive": "it", "charge": "battery charge", "voltage": "power",
	"availablefuel": "fuel", "health": "health", "obstructvision": "blurred vision", "obstructvisionamount": "vision blur",
	"pressureprotection": "pressure protection", "hideface": "hiding the face", "usehulloxygen": "breathing room air",
	"lowpassmultiplier": "muffled hearing", "sightrange": "how far it's seen", "indetectable": "being undetectable",
	"invisibletimer": "invisibility", "jamtimer": "jamming", "lockhands": "locked hands", "disablerunning": "running disabled",
	"stuck": "being stuck", "canbepicked": "can be picked up", "noninteractable": "can't be used", "indestructible": "unbreakable",
	"disabled": "disabled", "extraload": "extra power load", "firedamage": "fire damage", "fissionrate": "fission rate",
	"soundrange": "noise range", "scale": "size", "reload": "reload time", "closingspeed": "closing speed", "snapped": "snapped",
	"cameraaimoffset": "camera offset", "collapseeffectstrength": "screen collapse effect", "isdangerous": "marked dangerous",
	"blinkfrequency": "blinking", "disablefocusingonentities": "can't focus on things", "ignoremeleeweapons": "ignoring melee hits",
}

const TARGETS = {"this": "this item", "character": "the user", "usetarget": "who it hits", "contained": "what's inside",
	"nearbycharacters": "everyone nearby", "nearbyitems": "items nearby", "parent": "the item it's in", "limb": "the hit limb",
	"alllimbs": "the whole body", "hull": "the room"}

static func _a(comp: CustomComponent, key: String) -> String:
	return FriendlyNames._attr(comp, key)

static func _num(v: String) -> String:
	return XMLGenerator._format_number_for_export(v.to_float()) if v.is_valid_float() else v

static func prop_name(key: String) -> String:
	var k = key.to_lower()
	return NAMES.get(k, k.capitalize().to_lower())

# Одно изменение цели: «lowers condition by 10 per second», «sets walking speed to 0.5», «turns it on»
static func change(key: String, value: String, set_value: bool, per_second: bool) -> String:
	var name = prop_name(key)
	var v = value.strip_edges().to_lower()
	if v in ["true", "false"]:
		if key.to_lower() in ["ison", "isactive"]: return "turns it " + ("on" if v == "true" else "off")
		if FLAGS.has(key.to_lower()): return FLAGS[key.to_lower()][0 if v == "true" else 1]
		return ("turns on " if v == "true" else "turns off ") + name
	if set_value or not value.is_valid_float(): return "sets %s to %s" % [name, _num(value)]
	var n = value.to_float()
	var per = " per second" if per_second else ""
	if n == 0.0: return "keeps " + name
	return "%s %s by %s%s" % ["raises" if n > 0.0 else "lowers", name, _num(str(absf(n))), per]

# Что делает часть внутри эффекта
static func inner(p_ui, c: CustomComponent) -> String:
	var n = c.component_name.to_lower()
	match n:
		"affliction":
			var amount = _a(c, "strength") if _a(c, "strength") != "" else _a(c, "amount")
			return "causes %s %s" % [_num(amount) if amount != "" else "some", WeaponStats.affliction_name(p_ui, _a(c, "identifier")).to_lower() if p_ui else _a(c, "identifier")]
		"reduceaffliction":
			var amount = _a(c, "strength") if _a(c, "strength") != "" else _a(c, "amount")
			var what = _a(c, "identifier") if _a(c, "identifier") != "" else _a(c, "type")
			return "heals %s %s" % [_num(amount), WeaponStats.affliction_name(p_ui, what).to_lower() if p_ui and what != "" else what]
		"explosion": return "explodes" + (" (range %s)" % _num(_a(c, "range")) if _a(c, "range") != "" else "")
		"sound": return "plays " + (_a(c, "file").get_file() if _a(c, "file") != "" else "a sound")
		"particleemitter": return "shows " + (_a(c, "particle") if _a(c, "particle") != "" else "particles")
		"spawnitem": return "spawns " + (_a(c, "identifiers") if _a(c, "identifiers") != "" else _a(c, "identifier"))
		"fire": return "starts a fire"
		"remove", "removeitem": return "removes the target"
		"use", "useitem": return "uses the target"
		"triggeranimation": return "plays an animation"
		"giveskill": return "trains %s" % _a(c, "skillidentifier")
		"giveexperience": return "gives experience"
		"dropcontaineditems", "dropitem": return "drops what's inside"
		"aitrigger": return "makes bots react"
		"spawncharacter": return "spawns " + _a(c, "speciesname")
		"conditional", "requireditem", "requireditems": return ""
	return FriendlyNames.part_title(c).to_lower()

# Условие по-человечески: «lt 50» → «below 50», «true» → «is on»
static func condition(c: CustomComponent) -> String:
	var bits = []
	for key in c.attributes:
		var k = str(key).to_lower()
		if k in ["targetcontainer", "targetitemcomponent", "targetgrandparent", "targetself", "comparison", "targetcontainedcomponent", "skillrequirement"]: continue
		var raw = str(c.attributes[key]).strip_edges()
		var words = raw.split(" ", false)
		var op = words[0].to_lower() if words.size() > 1 else "eq"
		var value = words[words.size() - 1] if not words.is_empty() else ""
		var name = prop_name(k)
		if k == "hastag": bits.append("it has the tag '%s'" % value); continue
		if k == "hasstatustag": bits.append("'%s' is active" % value); continue
		if k == "entitytype": bits.append("the target is a %s" % value.to_lower()); continue
		if value.to_lower() in ["true", "false"]:
			bits.append(("%s" if value.to_lower() == "true" else "not %s") % {"inwater": "in water", "isdead": "dead", "needsair": "needs air"}.get(k, name)); continue
		var ops = {"lt": "below", "lte": "at most", "gt": "above", "gte": "at least", "eq": "", "neq": "not"}
		var word = ops.get(op, op)
		bits.append("%s is %s%s" % [name, (word + " ") if word != "" else "", _num(value)])
	var how = " or " if _a(c, "comparison").to_lower() == "or" else " and "
	return how.join(bits)

# Целиком: [что делает, где и когда] — «Lowers condition by 10 per second, causes 15 burn», «on the user · for 3 s · only if in water»
static func sentence(p_ui, comp: CustomComponent) -> Array:
	var type = _a(comp, "type").to_lower()
	var set_value = _a(comp, "setvalue").to_lower() == "true"
	var per_second = type not in ONE_SHOT and _a(comp, "disabledeltatime").to_lower() != "true" and _a(comp, "interval") == ""
	var what = []
	for key in comp.attributes:
		if str(key).to_lower() in OWN: continue
		what.append(change(str(key), str(comp.attributes[key]), set_value, per_second))
	for c in comp.subcomponents:
		var w = inner(p_ui, c)
		if w != "" and w not in what: what.append(w)
	var main = ", ".join(what.slice(0, 3)) + (" and %d more" % (what.size() - 3) if what.size() > 3 else "")
	if main == "": main = "does nothing yet"
	var details = []
	var target = _a(comp, "target").to_lower()
	if target != "": details.append("on " + ", ".join(Array(target.split(",")).map(func(t): return TARGETS.get(t.strip_edges(), t.strip_edges()))))
	if _a(comp, "duration") != "": details.append("for %s s" % _num(_a(comp, "duration")))
	if _a(comp, "delay") != "": details.append("after %s s" % _num(_a(comp, "delay")))
	if _a(comp, "interval") != "": details.append("every %s s" % _num(_a(comp, "interval")))
	var conditions = comp.subcomponents.filter(func(c): return c.component_name.to_lower() == "conditional").map(func(c): return condition(c)).filter(func(t): return t != "")
	if not conditions.is_empty(): details.append("only if " + " and ".join(conditions))
	return [main.left(1).to_upper() + main.substr(1), " · ".join(details)]

static func when(comp: CustomComponent) -> String:
	var type = _a(comp, "type").to_lower()
	var w = FriendlyNames.EFFECT_TYPES.get(type, type)
	return (w.left(1).to_upper() + w.substr(1)) if w != "" else "No trigger set"
