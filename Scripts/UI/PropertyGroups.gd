# PropertyGroups.gd
# По каким папкам раскладывать настройки в форме (PropertyForm), когда их больше десяти: «Looks → Light»,
# «Damage & health → Damage it takes», «AI & bots → Turrets»… Правила — по словам в имени настройки, первое совпавшее
# решает; что не подошло ни под одно — в «Other». Настройки, общие для всех поведений (подобрать, выбрать, сообщение…),
# — в свою папку внизу. Маленькие подпапки сливаются с родительской, одиночки — в «Other»
class_name PropertyGroups
extends RefCounted

const OTHER = "Rarely used"
const SHARED = "Shared by all behaviors"
# Порядок папок на странице: то, что меняют чаще, — выше
const ORDER = ["Appearance", "Handling & use", "Hitting targets", "Durability & damage", "Sound", "Particles",
	"Inventory & slots", "Effects & timing", "Power & wiring", "Physics", "Bots & AI", "Campaign & trading", "Names & text IDs",
	"On-screen window", "Submarine editor only", SHARED, OTHER]

# Настройки базового ItemComponent: у каждого поведения одни и те же
const SHARED_SETTINGS = {
	"canbepicked": "Picking up", "canbeselected": "Picking up", "msg": "Picking up",
	"pickingtime": "Picking up", "pickingmsg": "Picking up", "pickkey": "Picking up",
	"selectkey": "Picking up", "characterusable": "Picking up",
	"canbecombined": "Combining & using up", "removeoncombined": "Combining & using up", "deleteonuse": "Combining & using up",
	"inheritparentisactive": "Linked to other parts", "inheritrequiredskillsfrom": "Linked to other parts",
	"inheritstatuseffectsfrom": "Linked to other parts", "isactiveconditionalcomparison": "Linked to other parts",
	"combatpriority": "", "updatewhenbroken": "", "allowingameediting": "", "manuallyselectedsound": ""}

# [папка, подпапка ("" — без неё), регулярное выражение по имени настройки]; первое совпадение решает
const RULES = [
	["Names & text IDs", "", "^(name|identifier|tags|tag|description|descriptionidentifier|nameidentifier|fallbacknameidentifier|category|subcategory|aliases|variantof|cargocontaineridentifier|cargocontainername|type|file|texture|items?|identifiers|amount|count|level)$"],
	["On-screen window", "", "gui|hud|^ui|overlay|frameoffset|uioverlap|linkuitocomponent|closebyclicking|draggable|style|pivot|anchor|relativeoffset|relativesize|absolutesize|absoluteoffset|minsize|maxsize|indicator|mergebutton|sortbutton"],
	["Submarine editor only", "", "editor|linkable|allowedlinks|resize|rotating|signalcomponentcolor|statusmonitor|submarineimpact|transferbetweensubs|^layer$|hiddeningame|hideinmenus"],
	["Bots & AI", "Turrets", "turret"],
	["Bots & AI", "Sonar & sight", "sonar|sightrange|^sight$|soundrange|fadeouttime|^static$|staticsight|staticsound"],
	["Bots & AI", "Bots", "bot|^ai(?!m)|aitarget|dangerous|deselectwhenidling|steal"],
	["Campaign & trading", "", "price|sold|store|sell|buy|faction|campaign|outpost|upgrade|unlock|recipe|difficulty|commonness|special|minavailable|maxavailable|requiredmoney|locationtype|swap"],
	["Durability & damage", "Taking damage", "damagedby|impacttolerance|impactdamage|waterproof|fireproof|indestructible|invulnerable|resistance|armor|deflect|explosiondamagemultiplier|itemdamagemultiplier|ondamagedthreshold"],
	["Hitting targets", "", "stick|hitscan|removeonhit|maxtargets|deactivation|joint|prismatic|friendlyfire|damageuser|damagedoors|ignoreprojectiles|lighttarget|gothrough|hitonly|blocksplayers"],
	["Appearance", "Light", "light|flicker|pulseamount|pulsefrequency|blink|castshadow|drawbehind|directional"],
	["Appearance", "Hidden when…", "^hide(?!items)|hidden|invisible|obscure|alphaclip|canbehidden"],
	["Appearance", "Sprite & colour", "sprite|colou?r|tint|alpha|origin|sourcerect|sheet|^flip|canflip|^depth$|depthlimb|draworder|^scale$|spritescale|iconscale|minscale|maxscale|crosshairscale|^rotation$|^size$|^width$|^height$|limb$|premultiply|compress|columns|^rows$|frame|crosshair"],
	["Sound", "", "sound|volume|frequency|^loop$|muffle|music|stream|selectionmode|^random$"],
	["Particles", "", "particle|emit|spray"],
	["Inventory & slots", "", "stack|inventory|container|capacity|contained|itempos|itemrotation|itemsperrow|slotsperrow|hideitems|slot(?!s$)|cargo|^amount|maxamount|minamount|spawnprobability|allowtransfers|tooltip|autoinject|autofill|allowaccess|containable|spawnwithid|autointeract|allowdraganddrop|quickuse|keepopen"],
	["Handling & use", "Attaching to walls", "attach|reattach"],
	["Handling & use", "Holding in hands", "handle|holdpos|holdangle|aimpos|aimangle|aimable|swing|^slots$|controlpose|disablehead|canpush|usehandrotation|twohanded"],
	["Handling & use", "Wearing", "variants|worn|autoequip|displaycontainedstatus"],
	["Handling & use", "Aiming & shooting", "aim|reload|spread|barrel|shoot|shot|fire(?!proof)|charge|projectile|launch|recoil|throw|penetrat|trigger|dualwield|cameraaim"],
	["Handling & use", "Picking up", "pick|select|interact|grab|^msg|usable|focus|offsetonselected|equip|cannotrepairfail|requireaim|requirecursor|requirebody|drop"],
	["Durability & damage", "Dealing damage", "damage|stun|affliction|severlimb|structure|^force$|explosion|bleeding|burn|blunt|empstrength|flash|shake"],
	["Durability & damage", "Health & repair", "health|condition|repair|deteriorat|broken|durability|fixduration|sabotage|stress|skillrequirement"],
	["Effects & timing", "", "delay|duration|interval|lifetime|^target|effect|oneshot|setvalue|stackable|reapplied|comparison|conditional|onlyinside|onlyoutside|^tags$|statuseffecttags|eventtag|evententity|eventuser|randomcondition|^offset|randomoffset|spawnposition|spawnitem"],
	["Power & wiring", "", "power|voltage|signal|battery|recharge|wire|connection|output|input|overload|^isactive$|ison$|vulnerabletoemp|ignorecontinuoustoggle"],
	["Physics", "", "gravity|density|friction|body|collision|mass|restitution|damping|speed|velocity|impulse|^force|drag|radius|sensor|propulsion"],
]

static var _compiled: Array = []

static func _rules() -> Array:
	if _compiled.is_empty():
		for r in RULES:
			var re = RegEx.new(); re.compile(r[2]); _compiled.append([r[0], r[1], re])
	return _compiled

# Путь папки для настройки: [папка] или [папка, подпапка]. element — чтобы «range» у света попал к свету, а у звука — к звуку
static func path_of(prop: Dictionary, element := "", is_behavior := false) -> Array:
	var name = str(prop.name).to_lower()
	var el = element.to_lower()
	if is_behavior and SHARED_SETTINGS.has(name):
		return [SHARED] if SHARED_SETTINGS[name] == "" else [SHARED, SHARED_SETTINGS[name]]
	if name in ["range", "offset", "scale", "rotation", "alphablend"] and "light" in el: return ["Appearance", "Light"]
	if name == "range": return ["Sound"] if "sound" in el else ["Effects & timing"]
	for r in _rules():
		if r[2].search(name): return [r[0]] if r[1] == "" else [r[0], r[1]]
	return [OTHER]

# Разложить: {папка: {"props": [...], "sub": {подпапка: [...]}}}; маленькие подпапки (< 3) сливаются с папкой, если
# в папке вместе с ними меньше 8 настроек; папка из одной настройки уходит в Other, когда папок много
static func group(props: Array, element := "", is_behavior := false) -> Dictionary:
	var tree = {}
	for p in props:
		var path = path_of(p, element, is_behavior)
		var node = tree.get(path[0], {"props": [], "sub": {}})
		if path.size() > 1:
			var list: Array = node.sub.get(path[1], [])
			list.append(p); node.sub[path[1]] = list
		else: node.props.append(p)
		tree[path[0]] = node
	for name in tree.keys():
		var node = tree[name]
		var total = node.props.size()
		for s in node.sub: total += node.sub[s].size()
		for s in node.sub.keys():
			if node.sub.size() == 1 and node.props.is_empty():
				# Одна подпапка и ничего больше — одна папка с её именем: «Light»
				node.props = node.sub[s]; node["title"] = s; node.sub.erase(s)
			elif node.sub[s].size() < 3 and total < 8:
				node.props += node.sub[s]; node.sub.erase(s)
	if tree.size() > 4:
		for name in tree.keys():
			if name == OTHER or name == SHARED: continue
			var node = tree[name]
			if node.sub.is_empty() and node.props.size() == 1:
				var other = tree.get(OTHER, {"props": [], "sub": {}})
				other.props += node.props; tree[OTHER] = other; tree.erase(name)
	return tree

# Главные настройки — над папками, без папки: свои для частых элементов, иначе те, что игра чаще всего задаёт
# (кроме имён, редактора, окна и общих для всех поведений), не больше восьми
const IMPORTANT = {
	"general": ["scale", "health", "maxstacksize", "impactsoundtag", "cargocontaineridentifier", "spritecolor", "isshootable", "indestructible"],
	"rangedweapon": ["reload", "spread", "unskilledspread", "barrelpos", "projectilecount", "maxchargetime", "holdtrigger"],
	"meleeweapon": ["reload", "range", "hitonlycharacters", "allowhitmultiple", "swingpos", "swingforce"],
	"holdable": ["slots", "holdpos", "holdangle", "handle1", "handle2", "aimpos", "aimable", "swingamount"],
	"lightcomponent": ["range", "lightcolor", "ison", "powerconsumption", "castshadows", "flicker", "pulsefrequency", "lightoffset"],
	"itemcontainer": ["capacity", "maxstacksize", "hideitems", "drawinventory", "itempos", "slotsperrow"],
	"projectile": ["launchimpulse", "spread", "removeonhit", "hitscan", "doesstick", "maxtargetstohit"],
	"wearable": ["slots", "allowusewhenworn", "autoequipwhenfull", "variants"],
	"statuseffect": ["type", "target", "duration", "delay", "interval", "range", "condition", "setvalue"],
	"pickable": ["slots", "msg", "pickingtime"],
	"throwable": ["throwforce", "slots", "holdpos", "aimpos"],
	"requireditem": ["identifier", "items", "tag", "amount", "type", "mincondition", "usecondition"],
	"requireditems": ["items", "type", "msg", "optional", "excludeditems", "targetslot"],
	"containable": ["items", "excludeditems", "hide", "itempos", "setactive", "excludebroken"],
}
const COMMON = "Common settings"
# Цвет папки — по смыслу: метка слева от названия и линия вдоль содержимого (текст остаётся обычным, читаемым).
# Важные разделы — свои цвета (не красный и не жёлтый: они у ошибок и предупреждений), редкие — серые
const FOLDER_COLORS = {
	 "Appearance": Color("#B58CF0"), "Handling & use": Color("#6FB7F0"), "Hitting targets": Color("#F0956A"),
	"Durability & damage": Color("#E58FB0"), "Sound": Color("#5FC8D8"), "Particles": Color("#9AA8F5"), "Inventory & slots": Color("#C9B07A"),
	"Effects & timing": Color("#E8A87C"), "Power & wiring": Color("#A8D86A"), "Physics": Color("#7AC4A0"),
}
const QUIET_FOLDER = Color("#6E8079")

static func folder_color(title: String) -> Color:
	if title == COMMON: return UIStyle.ACCENT
	return FOLDER_COLORS.get(title, QUIET_FOLDER)

const COMMON_PERCENT = 15
const MAX_COMMON = 14
const NOT_IMPORTANT = ["Submarine editor only", "On-screen window", SHARED, "Campaign & trading", "Bots & AI"]

static func important(props: Array, element := "", is_behavior := false) -> Array:
	var el = element.to_lower()
	var by_name = {}
	for p in props: by_name[p.name] = p
	var out = []
	for n in IMPORTANT.get(el, []):
		if by_name.has(n): out.append(by_name[n])
	# Плюс всё, что задают хотя бы 15% предметов игры (или из «частых» по описанию), по частоте
	var common = []
	for p in props:
		if p in out or path_of(p, element, is_behavior)[0] in NOT_IMPORTANT: continue
		if p.get("vanilla", 0) >= COMMON_PERCENT or (p.get("common", false) and not IMPORTANT.has(el)): common.append(p)
	common.sort_custom(func(a, b): return a.get("vanilla", 0) > b.get("vanilla", 0))
	return out + common.slice(0, MAX_COMMON - out.size())

static func ordered_names(tree: Dictionary) -> Array:
	var names = tree.keys()
	names.sort_custom(func(a, b): return ORDER.find(a) < ORDER.find(b))
	return names
