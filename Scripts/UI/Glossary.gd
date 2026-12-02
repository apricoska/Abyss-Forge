# Glossary.gd
# Словарик игровых слов: в объяснениях настроек и описаниях страниц такие слова подчёркнуты,
# при наведении — что это значит в Barotrauma одной фразой
class_name Glossary
extends RefCounted

const TERMS = {
	"affliction": "Anything that happens to a character's health: damage types, bleeding, burns, stun, buffs, poisons.",
	"status effect": "A rule that does something when an event happens (on use, on impact, while worn…): changes values, applies afflictions, plays sounds, spawns items.",
	"condition": "The item's health, usually 0–100. At 0 the item is broken; many effects check it.",
	"contained": "Inside this item's slots (ammo in a gun, a battery in a flashlight).",
	"projectile": "A thing that flies when fired: bullets, shells, harpoons. Its Attack decides the damage.",
	"tag": "A group name items share (e.g. smallitem, gun). Slots and recipes can ask for a tag instead of one item.",
	"tags": "Group names items share (e.g. smallitem, gun). Slots and recipes can ask for a tag instead of one item.",
	"identifier": "The item's unique ID — other XML files use it to refer to the item.",
	"sprite": "A picture of the item: the area of a texture image the game draws.",
	"pivot": "The point the sprite rotates around and is placed by (0.5, 0.5 = the centre).",
	"origin": "The point the sprite rotates around and is placed by (0.5, 0.5 = the centre).",
	"impulse": "A push: how hard something is shoved when hit or launched.",
	"spread": "How far shots can randomly stray from where you aim, in degrees.",
	"stun": "Makes the character fall limp and unable to act for that many seconds.",
	"skill": "A character's level (0–100) in weapons, medical, mechanical, electrical or helm. Low skill makes items work worse.",
	"fabricator": "The machine that crafts items from ingredients.",
	"deconstructor": "The machine that takes items apart into materials.",
	"marks": "Barotrauma's money (mk).",
	"ragdoll": "The physics body of a character: limbs connected by joints.",
	"limb": "A body part of a character (head, torso, arms, legs, feet).",
	"slot": "A place for an item: in the inventory, on the body, or inside another item.",
	"slots": "Places for items: in the inventory, on the body, or inside another item.",
	"voltage": "Power the item receives. Lights and devices with power consumption need it.",
	"barrel": "Where projectiles leave the weapon.",
	"crosshair": "The aiming reticle shown while aiming the weapon.",
	"inventory": "The character's item slots, and the slots inside containers.",
	"recipe": "What a fabricator needs to make the item: ingredients, time and skills.",
	"onuse": "When the item is used (fired, swung, applied).",
	"onimpact": "When the item or projectile hits something.",
	"onwearing": "Every moment while the item is worn.",
	"oncontaining": "Every moment while something is inside the item.",
}

static var _regex: RegEx

static func _pattern() -> RegEx:
	if _regex == null:
		var words = TERMS.keys()
		words.sort_custom(func(a, b): return a.length() > b.length())
		_regex = RegEx.create_from_string("(?i)\\b(" + "|".join(words.map(func(w): return w.replace(" ", "\\s+"))) + ")\\b")
	return _regex

static func has_terms(text: String) -> bool:
	return _pattern().search(text) != null

# Текст с подчёркнутыми словами и подсказками (BBCode); каждое слово — один раз
static func bbcode(text: String) -> String:
	var out = ""
	var last = 0
	var done = {}
	for m in _pattern().search_all(text):
		var word = m.get_string(1)
		var key = word.to_lower().replace("\n", " ")
		while "  " in key: key = key.replace("  ", " ")
		out += _escape(text.substr(last, m.get_start() - last))
		if done.has(key) or not TERMS.has(key): out += _escape(word)
		else:
			done[key] = true
			out += "[hint=\"%s\"][color=#9FE8C8][u]%s[/u][/color][/hint]" % [TERMS[key].replace("\"", "'").replace("]", ")"), _escape(word)]
		last = m.get_end()
	return out + _escape(text.substr(last))

static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")

# Подпись: со словарём — RichTextLabel (слова с подсказками), без — обычный Label
static func label(text: String, size: int, color: Color, one_line := false) -> Control:
	if not has_terms(text):
		var l = UIStyle.label(text, size, color)
		if one_line: l.clip_text = true; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else: l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		return l
	var r = RichTextLabel.new(); r.bbcode_enabled = true; r.fit_content = true; r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # с переносом: иначе длинная строка раздвигает страницу
	r.clip_contents = true; r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_theme_font_size_override("normal_font_size", size); r.add_theme_color_override("default_color", color)
	r.mouse_filter = Control.MOUSE_FILTER_PASS
	r.text = bbcode(text)
	return r
