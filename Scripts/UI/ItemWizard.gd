# ItemWizard.gd
# Новый предмет по шагам: 1) что это (пистолет, винтовка, нож, граната, броня, лекарство, фонарик, ящик, материал),
# 2) несколько простых вопросов (имя, сила, скорость, дальность, защита…), 3) готовый рабочий предмет.
# Основа — копия предмета игры (как в TemplatesWindow); ответы меняют числа в нём там, где их читает игра:
# сила удара/лечения — в Affliction / ReduceAffliction, скорость — reload, дальность — range, защита — DamageModifier
class_name ItemWizard
extends PickerWindow

# [название, предмет игры, описание, вопросы]
const KINDS = [
	["Pistol", "revolver", "One-handed gun", ["name", "firerate", "accuracy", "price"]],
	["Rifle", "assaultrifle", "Two-handed automatic gun", ["name", "firerate", "accuracy", "price"]],
	["Melee weapon", "divingknife", "Hits up close", ["name", "damage", "attackspeed", "reach", "price"]],
	["Grenade", "fraggrenade", "Thrown, explodes", ["name", "damage", "blast", "fuse", "price"]],
	["Body armor", "bodyarmor", "Worn, takes less damage", ["name", "protection", "price"]],
	["Medicine", "antibleeding1", "Heals when applied", ["name", "heals", "healing", "price"]],
	["Flashlight", "flashlight", "Held light", ["name", "lightcolor", "lightrange", "price"]],
	["Container", "metalcrate", "Holds other items", ["name", "capacity", "price"]],
	["Material", "steel", "For crafting", ["name", "price"]],
]

# Вопрос: [текст, вид, по умолчанию, подсказка, (мин, макс, шаг) или варианты]
const QUESTIONS = {
	"name": ["What is it called?", "text", "", "The name players see"],
	"firerate": ["How fast does it shoot?", "slider", 1.0, "Compared to the original: 2× = twice as many shots per second", [0.25, 4.0, 0.05]],
	"accuracy": ["How accurate is it?", "choice", 1, "How much shots spread", ["Laser-precise", "Normal", "Wild"]],
	"damage": ["How hard does it hit?", "slider", 1.0, "Compared to the original", [0.25, 5.0, 0.05]],
	"attackspeed": ["How fast does it swing?", "slider", 1.0, "Compared to the original", [0.25, 4.0, 0.05]],
	"reach": ["How far does it reach?", "slider", 1.0, "Compared to the original", [0.5, 3.0, 0.05]],
	"blast": ["How big is the blast?", "slider", 1.0, "Explosion range compared to the original", [0.25, 4.0, 0.05]],
	"fuse": ["Fuse time (seconds)", "slider", 3.0, "Seconds before it explodes after being thrown", [0.5, 10.0, 0.5]],
	"protection": ["How much damage does it stop?", "slider", 30.0, "Percent of damage the wearer doesn't take", [0.0, 90.0, 5.0]],
	"heals": ["What does it heal?", "choice", 0, "", ["Bleeding", "Burns", "Bruises & cuts", "Internal damage", "Poison"]],
	"healing": ["How strong is it?", "slider", 1.0, "Compared to a bandage", [0.25, 5.0, 0.05]],
	"lightcolor": ["Light colour", "color", Color(1, 0.95, 0.8), ""],
	"lightrange": ["How far does it light?", "slider", 1.0, "Compared to a flashlight", [0.25, 4.0, 0.05]],
	"capacity": ["How many items fit inside?", "slider", 10.0, "", [1.0, 60.0, 1.0]],
	"price": ["Price in stores", "slider", 100.0, "Marks; 0 = not sold", [0.0, 5000.0, 10.0]],
}
const HEAL_IDS = ["bleeding", "burn", "damage", "internaldamage", "poison"]

var ui
var kind: Array = []
var answers := {}
var _steps: VBoxContainer
var _step_label: Label

func _init(p_ui):
	ui = p_ui
	_init_window("Make a new item, step by step", Vector2i(760, 600))
	var col = UIStyle.vbox(10); set_content(col)
	_step_label = UIStyle.label("", 12, UIStyle.ACCENT); _step_label.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(_step_label)
	_steps = UIStyle.vbox(10); _steps.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(_steps)
	_show_kinds()

func _clear() -> void:
	for c in _steps.get_children(): _steps.remove_child(c); c.queue_free()

# Шаг 1: что делаем
func _show_kinds() -> void:
	_clear(); _step_label.text = "STEP 1 OF 2 · WHAT ARE YOU MAKING?"
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; _steps.add_child(scroll)
	var grid = HFlowContainer.new(); grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(grid)
	for i in KINDS.size():
		var k = KINDS[i]
		var source = catalog.find(k[1]) if catalog and catalog.is_loaded else null
		if source == null: continue
		var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = Vector2(160, 128); b.name = "Kind_" + k[0].replace(" ", "_")
		b.tooltip_text = "%s\nStarts as a copy of the game's %s" % [k[2], catalog.display_name(source)]
		b.pressed.connect(func(): kind = k; _show_questions())
		var c = UIStyle.vbox(4); c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.offset_left = 8; c.offset_top = 8; c.offset_right = -8; c.offset_bottom = -8; b.add_child(c)
		var pic = TextureRect.new(); pic.texture = ItemIcons.item_icon(ui, source); pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(pic)
		var t = UIStyle.label(k[0], 14, UIStyle.TEXT); t.add_theme_font_override("font", UIStyle.bold_font()); t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(t)
		var d = UIStyle.label(k[2], 11, UIStyle.MUTED); d.mouse_filter = Control.MOUSE_FILTER_IGNORE; d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.add_child(d)
		grid.add_child(b)

# Шаг 2: вопросы
func _show_questions() -> void:
	_clear(); _step_label.text = "STEP 2 OF 2 · A FEW QUESTIONS ABOUT YOUR %s" % kind[0].to_upper()
	answers = {}
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; _steps.add_child(scroll)
	var list = UIStyle.vbox(14); list.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(list)
	for key in kind[3]:
		var q = QUESTIONS[key]
		answers[key] = q[2] if key != "name" else "My " + kind[0]
		var box = UIStyle.vbox(4); list.add_child(box)
		var title = UIStyle.label(q[0], 14, UIStyle.TEXT); title.add_theme_font_override("font", UIStyle.bold_font()); box.add_child(title)
		if q[3] != "": box.add_child(UIStyle.muted(q[3], 11))
		box.add_child(_editor(key, q))
	var row = UIStyle.hbox(10); _steps.add_child(row)
	row.add_child(UIStyle.button("‹ Back", "", _show_kinds, "FlatButton"))
	var spacer = Control.new(); spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(spacer)
	var make = UIStyle.button("Make it ›", "Create the item with these answers", func(): create(kind, answers)); make.name = "Make"
	row.add_child(make)

func _editor(key: String, q: Array) -> Control:
	match q[1]:
		"text":
			var e = ui._create_styled_lineedit(answers[key], "Name"); e.name = "Answer_" + key
			e.text_changed.connect(func(t): answers[key] = t)
			return e
		"slider":
			var row = UIStyle.hbox(10)
			var s = HSlider.new(); s.min_value = q[4][0]; s.max_value = q[4][1]; s.step = q[4][2]; s.value = q[2]
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL; s.name = "Answer_" + key; row.add_child(s)
			var v = UIStyle.label("", 13, UIStyle.ACCENT); v.custom_minimum_size.x = 70; row.add_child(v)
			var relative = q[3].begins_with("Compared") or q[3].begins_with("Explosion")
			var show = func(x): v.text = ("×%s" % snappedf(x, 0.05)) if relative else str(snappedf(x, q[4][2]))
			show.call(q[2])
			s.value_changed.connect(func(x): answers[key] = x; show.call(x))
			return row
		"choice":
			var opts = OptionButton.new(); opts.name = "Answer_" + key
			for o in q[4]: opts.add_item(o)
			opts.select(q[2]); opts.item_selected.connect(func(i): answers[key] = i)
			return opts
		"color":
			var picker = ColorPickerButton.new(); picker.color = q[2]; picker.custom_minimum_size = Vector2(120, 32); picker.name = "Answer_" + key
			picker.color_changed.connect(func(c): answers[key] = c)
			return picker
	return Control.new()

# ---------- изменение копии ----------

static func _walk(item: ItemData) -> Array:
	var out = []
	var stack = item.custom_components.duplicate()
	while not stack.is_empty():
		var c: CustomComponent = stack.pop_back()
		out.append(c); stack += c.subcomponents
	return out

static func _key(c: CustomComponent, attr: String) -> String:
	for k in c.attributes:
		if str(k).to_lower() == attr: return str(k)
	return attr

static func _scale(c: CustomComponent, attr: String, factor: float) -> void:
	var k = _key(c, attr)
	if c.attributes.has(k) and str(c.attributes[k]).is_valid_float():
		c.attributes[k] = XMLGenerator._format_number_for_export(str(c.attributes[k]).to_float() * factor)

static func _num(v: float) -> String:
	return XMLGenerator._format_number_for_export(v)

# Ответы → числа в предмете (статично — для тестов)
static func apply_answers(item: ItemData, a: Dictionary) -> void:
	var all = _walk(item)
	for c in all:
		var n = c.component_name.to_lower()
		if a.has("firerate") and n == "rangedweapon" and a.firerate > 0.0: _scale(c, "reload", 1.0 / a.firerate)
		if a.has("accuracy") and n == "rangedweapon":
			c.attributes[_key(c, "spread")] = ["0", "2", "10"][int(a.accuracy)]
			c.attributes[_key(c, "unskilledspread")] = ["2", "8", "25"][int(a.accuracy)]
		if a.has("attackspeed") and n == "meleeweapon" and a.attackspeed > 0.0: _scale(c, "reload", 1.0 / a.attackspeed)
		if a.has("reach") and n == "meleeweapon": _scale(c, "range", a.reach)
		if a.has("damage") and n == "affliction": _scale(c, "strength", a.damage); _scale(c, "amount", a.damage)
		if a.has("blast") and n == "explosion": _scale(c, "range", a.blast)
		if a.has("fuse") and n == "statuseffect" and _key(c, "delay") in c.attributes: c.attributes[_key(c, "delay")] = _num(a.fuse)
		if a.has("protection") and n == "damagemodifier":
			c.attributes[_key(c, "damagemultiplier")] = _num(1.0 - a.protection / 100.0)
		if a.has("heals") and n == "reduceaffliction":
			c.attributes.erase(_key(c, "identifier")); c.attributes[_key(c, "type")] = HEAL_IDS[int(a.heals)]
		if a.has("healing") and n == "reduceaffliction": _scale(c, "amount", a.healing); _scale(c, "strength", a.healing)
		if a.has("lightcolor") and n == "lightcomponent":
			var col: Color = a.lightcolor
			c.attributes[_key(c, "lightcolor")] = "%d,%d,%d,%d" % [col.r8, col.g8, col.b8, col.a8]
		if a.has("lightrange") and n == "lightcomponent": _scale(c, "range", a.lightrange)
		if a.has("capacity") and n == "itemcontainer": c.attributes[_key(c, "capacity")] = str(int(a.capacity))
	# Лечение одного вида: лишние ReduceAffliction того же эффекта (бинт лечит и ожоги) убрать
	if a.has("heals"):
		for c in all:
			var reduce = c.subcomponents.filter(func(s): return s.component_name.to_lower() == "reduceaffliction")
			for extra in reduce.slice(1): c.subcomponents.erase(extra)
	if a.has("price"):
		var price = int(a.price)
		for c in item.custom_components.filter(func(x): return x.component_name.to_lower() == "price"):
			c.attributes[_key(c, "baseprice")] = str(price)
			if price <= 0: c.attributes[_key(c, "canbebought")] = "false"

func create(k: Array, a: Dictionary) -> ItemData:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var source = catalog.find(k[1]) if catalog else null
	if source == null: return null
	var copy = source.deep_copy()
	var title = str(a.get("name", "")).strip_edges()
	if title == "": title = "My " + k[0]
	copy.item_name = title
	copy.identifier = ui._make_unique_identifier(title.to_lower().replace(" ", "_").validate_node_name(), catalog.identifiers())
	apply_answers(copy, a)
	ui.add_project_item(copy)
	ui.toast("Made %s — a %s based on the game's %s. Everything can still be changed." % [copy.item_name, k[0].to_lower(), catalog.display_name(source)])
	close()
	return copy
