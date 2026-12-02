# EditorPage.gd
# Общая основа страниц: заголовок с описанием, разделы, строки «подпись — поле», карточки частей
class_name EditorPage
extends VBoxContainer

# Что чаще всего добавляют предмету — подсказки, пока у него ничего нет
const POPULAR_BEHAVIORS = ["Holdable", "RangedWeapon", "MeleeWeapon", "Throwable", "ItemContainer", "Wearable", "LightComponent"]

var ui
var header_art: Texture2D        # бледная картинка игры в шапке справа (задаётся до add_header)

func _init(p_ui):
	ui = p_ui
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 20)
	# Страница появляется плавно: из прозрачной и чуть ниже
	modulate.a = 0.0
	ready.connect(func(): UIStyle.fade_in(self))

# Заголовок страницы; actions — кнопки справа (меню ⋯, переключатель раздела)
func add_header(title_text: String, description: String = "", xml_name: String = "", actions: Array = []) -> void:
	var holder = PanelContainer.new(); add_child(holder); holder.name = "PageHeader"
	# Левый край заголовка — цвет страницы (как у её вкладки в списке)
	var edge = StyleBoxFlat.new(); edge.bg_color = Color.TRANSPARENT; edge.border_width_left = 4
	edge.border_color = GameIcons.page_color(GameIcons.current_page(ui)); edge.content_margin_left = 14
	holder.add_theme_stylebox_override("panel", edge)
	if header_art:
		# Картинка из игры: справа, бледная, за заголовком (Shop — аванпост, Crafting — фабрикатор…)
		var art_row = UIStyle.hbox(0); art_row.mouse_filter = Control.MOUSE_FILTER_IGNORE; holder.add_child(art_row)
		art_row.add_child(UIStyle.spacer())
		var art = TextureRect.new(); art.texture = header_art; art.custom_minimum_size = Vector2(260, 0)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		art.modulate = Color(1, 1, 1, 0.24); art.mouse_filter = Control.MOUSE_FILTER_IGNORE; art.name = "HeaderArt"
		art.clip_contents = true
		art_row.add_child(art)
		art_row.add_child(UIStyle.margin(90))
	var row = UIStyle.hbox(12); holder.add_child(row)
	var col = UIStyle.vbox(4); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(col)
	col.add_child(UIStyle.title(title_text))
	if description != "":
		var desc = Glossary.label(description, 13, UIStyle.MUTED); desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(desc)
	if xml_name != "": col.add_child(UIStyle.mono("<%s>" % xml_name))
	for action in actions:
		action.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(action)

# Раздел: подпись мелкими буквами и содержимое под ней
func add_section(title_text: String, parent: Control = null) -> VBoxContainer:
	var box = UIStyle.vbox(6); (parent if parent else self).add_child(box)
	if title_text != "": box.add_child(UIStyle.section(title_text))
	return box

# Строка «подпись — поле» в стиле формы настроек
func add_row(parent: Control, label_text: String, editor: Control, tooltip: String = "") -> HBoxContainer:
	var panel = UIStyle.panel("FormRow"); parent.add_child(panel)
	var row = UIStyle.hbox(10); panel.add_child(row)
	var label = UIStyle.label(label_text); label.custom_minimum_size.x = 190; label.clip_text = true
	if tooltip != "": label.tooltip_text = tooltip; label.mouse_filter = Control.MOUSE_FILTER_STOP
	row.add_child(label)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(editor)
	return row

# Меню действий «···» (пункты — [текст, функция] или "" для разделителя)
static func actions_menu(entries: Array) -> MenuButton:
	var menu = MenuButton.new(); menu.text = "  ···  "; menu.tooltip_text = "More actions"; menu.flat = false
	var popup = menu.get_popup()
	for i in entries.size():
		if entries[i] is String: popup.add_separator()
		else: popup.add_item(entries[i][0], i)
	popup.id_pressed.connect(func(id): entries[id][1].call())
	return menu

# Карточка-кнопка вложенной части: значок, заголовок, краткое содержание, стрелка
func part_card(comp: CustomComponent, on_open: Callable) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size.y = 52
	b.tooltip_text = "<%s>" % comp.component_name
	b.pressed.connect(on_open)
	var row = UIStyle.hbox(12); row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); row.offset_left = 12; row.offset_right = -12
	b.add_child(row)
	var icon = PanelContainer.new(); icon.custom_minimum_size = Vector2(30, 30); icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var colors = _part_colors(comp.component_name)
	icon.add_theme_stylebox_override("panel", UIStyle.box(colors[0], Color.TRANSPARENT, 7, 0, 0))
	var count = UIStyle.label(str(comp.subcomponents.size()) if not comp.subcomponents.is_empty() else comp.component_name.left(1), 13, colors[1])
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	count.add_theme_font_override("font", UIStyle.bold_font()); count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.add_child(count); row.add_child(icon)
	# Значок того, к чему часть относится: эффект, частица, предмет
	var picture = part_picture(ui, comp)
	if picture:
		count.visible = false
		var tex = TextureRect.new(); tex.texture = picture; tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.add_child(tex)
	var texts = UIStyle.vbox(0); texts.alignment = BoxContainer.ALIGNMENT_CENTER; texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
	var title = UIStyle.label(FriendlyNames.part_title(comp)); title.clip_text = true; title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(title)
	var summary = UIStyle.label(plain_summary(ui, comp), 12, UIStyle.TEXT_2); summary.clip_text = true
	summary.mouse_filter = Control.MOUSE_FILTER_IGNORE; summary.name = "Summary"; texts.add_child(summary)
	var file = FriendlyNames._attr(comp, "file")
	if "sound" in comp.component_name.to_lower() and file != "":
		# Послушать прямо из списка
		var play = UIStyle.button("▶", "Play " + file.get_file(), func(): _play_sound(b, file), "FlatButton")
		play.custom_minimum_size = Vector2(30, 30); play.size_flags_vertical = Control.SIZE_SHRINK_CENTER; play.name = "Play"
		row.add_child(play)
	var arrow = UIStyle.label("›", 20, UIStyle.ACCENT); arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; row.add_child(arrow)
	return b

# Цвет значка по роду части: эффекты — тёплые, звук — голубой, требования — зелёный
static func _part_colors(component_name: String) -> Array:
	match component_name:
		"StatusEffect", "Explosion", "Affliction", "Attack", "Fire", "ReduceAffliction": return [Color("#3A2216"), Color("#F0956A")]
		"Sound", "ChargeSound", "ParticleEmitter", "LightComponent", "LightTexture": return [Color("#1C2A30"), Color("#7CC8F2")]
		"RequiredItems", "RequiredItem", "RequiredSkill", "Conditional", "Containable": return [Color("#262E1A"), Color("#A8C46A")]
	return [UIStyle.INPUT, UIStyle.TEXT_2]

# Группы списка частей, по порядку: что часть делает, что ей нужно, как звучит и выглядит
const PART_GROUPS = ["Effects", "Requirements", "Sounds", "Pictures", "Particles & light", "Other parts"]
const PICTURE_PARTS = ["sprite", "crosshair", "crosshairpointer", "inventoryicon", "brokensprite", "lighttexture", "sloticon",
	"decorativesprite", "containedsprite", "barrelsprite", "weldedsprite", "flowersprite", "lightsprite"]

static func part_group(comp: CustomComponent) -> String:
	var n = comp.component_name.to_lower()
	if n in PICTURE_PARTS or FriendlyNames._attr(comp, "texture") != "": return "Pictures"
	if "sound" in n: return "Sounds"
	if n in ["statuseffect", "explosion", "attack", "affliction", "reduceaffliction", "fire", "spawnitem", "use", "remove", "giveskill", "triggeranimation"]: return "Effects"
	if n in ["requireditems", "requireditem", "requiredskill", "conditional", "containable", "isactive", "activeconditional", "isactiveconditional"]: return "Requirements"
	if n in ["particleemitter", "lightcomponent"]: return "Particles & light"
	return "Other parts"

# Картинка части: кусок текстуры, если он есть; иначе значок того, к чему она относится
static func part_picture(p_ui, comp: CustomComponent) -> Texture2D:
	var texture = FriendlyNames._attr(comp, "texture")
	if texture != "":
		var tex = ItemIcons.region_texture(p_ui, texture, ItemPreview._parse_rect(FriendlyNames._attr(comp, "sourcerect")))
		if tex: return tex
	return Pickers.part_icon(p_ui, comp)

# Что делает часть — обычными словами, без сырых атрибутов
static func plain_summary(p_ui, comp: CustomComponent) -> String:
	var n = comp.component_name.to_lower()
	var a = func(k): return FriendlyNames._attr(comp, k)
	var item_name = func(id: String) -> String:
		var found = p_ui.preview._find_item(id) if p_ui and p_ui.preview else null
		return ItemIcons.item_name(p_ui, found) if found else id
	if n == "statuseffect":
		# «When used → lowers condition by 10 per second, causes 15 burn · on the user · for 3 s»
		var words = EffectWords.sentence(p_ui, comp)
		return EffectWords.when(comp) + " → " + words[0].left(1).to_lower() + words[0].substr(1) + (" · " + words[1] if words[1] != "" else "")
	if n == "conditional":
		var cond = EffectWords.condition(comp)
		return ("Only if " + cond) if cond != "" else "Only if… (no condition set)"
	if "sound" in n:
		var bits = [a.call("file").get_file() if a.call("file") != "" else "no file yet"]
		if a.call("range") != "": bits.append("heard up to %s px" % XMLGenerator._format_number_for_export(a.call("range").to_float()))
		if a.call("loop").to_lower() == "true": bits.append("loops")
		var when = a.call("type")
		if when != "": bits.append(FriendlyNames.EFFECT_TYPES.get(when.to_lower(), when.to_lower()))
		return " · ".join(bits)
	if n in ["requireditems", "requireditem", "containable"]:
		var ids = Array((a.call("items") if a.call("items") != "" else (a.call("identifiers") if a.call("identifiers") != "" else a.call("identifier"))).split(",", false)).map(func(x): return x.strip_edges())
		var tags = Array((a.call("tags") if a.call("tags") != "" else a.call("tag")).split(",", false)).map(func(x): return "any '%s' item" % x.strip_edges())
		var names = ids.map(func(x): return item_name.call(x)) + tags
		var what = ", ".join(names.slice(0, 3)) + ("…" if names.size() > 3 else "")
		if what == "": what = "nothing chosen yet"
		if n == "containable": return "Accepts " + what
		match a.call("type").to_lower():
			"contained": return "Must have inside: " + what
			"picked": return "Must be holding: " + what
			"equipped": return "Must have equipped: " + what
			"container": return "Must be inside: " + what
		return "Needs: " + what
	if n == "requiredskill":
		return "Needs %s skill %s" % [a.call("identifier").capitalize(), a.call("level") if a.call("level") != "" else "0"]
	if n == "particleemitter":
		var count = a.call("particleamount")
		return "%s particles%s" % [a.call("particle") if a.call("particle") != "" else "no particle chosen", (" × " + count) if count != "" else ""]
	if n == "affliction" or n == "reduceaffliction":
		var amount = a.call("strength") if a.call("strength") != "" else a.call("amount")
		return "%s %s" % [WeaponStats.affliction_name(p_ui, a.call("identifier")) if p_ui else a.call("identifier"), amount]
	if n == "explosion":
		return "Explosion, range %s" % (a.call("range") if a.call("range") != "" else "default")
	if n in PICTURE_PARTS or a.call("texture") != "":
		var bits = [a.call("texture").get_file() if a.call("texture") != "" else "uses the item's own texture"]
		var rect = ItemPreview._parse_rect(a.call("sourcerect"))
		if rect.has_area(): bits.append("%d × %d px area" % [rect.size.x, rect.size.y])
		if a.call("limb") != "": bits.append("on the " + limb_name(a.call("limb")).to_lower())
		return " · ".join(bits)
	if n == "spawnitem":
		return "Spawns " + item_name.call(a.call("identifiers") if a.call("identifiers") != "" else a.call("identifier"))
	if not comp.subcomponents.is_empty():
		return "%d part%s inside" % [comp.subcomponents.size(), "" if comp.subcomponents.size() == 1 else "s"]
	if comp.attributes.is_empty(): return "No settings yet"
	return "%d setting%s set" % [comp.attributes.size(), "" if comp.attributes.size() == 1 else "s"]

func _play_sound(owner: Control, file: String) -> void:
	var stream = ui.load_audio_stream(file)
	if stream == null: ui.toast("Can't find " + file.get_file()); return
	var player = AudioStreamPlayer.new(); player.stream = stream; player.bus = GameSound.BUS
	owner.add_child(player); player.finished.connect(player.queue_free); player.play()

# ---------- части: «что происходит и когда» ----------
# Части сгруппированы по моменту (нужно до использования → при использовании → при выстреле → при зарядке → внешний вид…),
# каждая — строка-предложение («Plays Regent.ogg · heard up to 1000 px»). Щелчок по строке раскрывает её тут же:
# картинка, настройки (в папках), её собственные части — тоже строками, которые раскрываются так же

static var unfolded := {}     # id части → раскрыта (пока работает приложение)

# Момент части: когда она срабатывает или что она значит
static func part_moment(comp: CustomComponent, parent: CustomComponent) -> String:
	var n = comp.component_name.to_lower()
	var group = part_group(comp)
	if group == "Requirements": return "Before it can be used"
	if group == "Pictures": return "Looks"
	if n == "chargesound": return "While charging"
	var type = FriendlyNames._attr(comp, "type").to_lower()
	if type != "" and (n == "statuseffect" or "sound" in n):
		var when = FriendlyNames.EFFECT_TYPES.get(type, type)
		return when.left(1).to_upper() + when.substr(1)
	if n == "particleemitter" and parent and parent.component_name.to_lower() in ["rangedweapon", "repairtool", "sprayer"]: return "When fired"
	if n in ["particleemitter", "lightcomponent"] or group == "Effects": return "What it does"
	if "sound" in n: return "Sounds"
	return "Other"

# Цвет момента — по смыслу: требования зелёные, действия (использовали, выстрелили, попали) — оранжевые,
# звук голубой, внешний вид фиолетовый; прочее — серое
const MOMENT_COLORS = {"Before it can be used": Color("#7FD6A0"), "What it does": Color("#E8A87C"), "Sounds": Color("#5FC8D8"),
	"Looks": Color("#B58CF0"), "Other": Color("#6E8079")}
const ACTION_COLOR = Color("#F0A070")

static func moment_color(m: String) -> Color:
	return MOMENT_COLORS.get(m, ACTION_COLOR)

func _moment_header(m: String) -> Control:
	var row = UIStyle.hbox(8)
	var mark = PanelContainer.new(); mark.custom_minimum_size = Vector2(4, 14); mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.add_theme_stylebox_override("panel", UIStyle.box(moment_color(m), Color.TRANSPARENT, 2, 0, 0))
	row.add_child(mark)
	var head = UIStyle.label(m, 14, UIStyle.TEXT); head.name = "Moment_" + m.replace(" ", "_")
	head.add_theme_font_override("font", UIStyle.bold_font()); row.add_child(head)
	return row

const MOMENT_ORDER = ["Before it can be used", "When used", "When fired", "While charging", "When aimed", "When it hits something",
	"What it does", "Sounds", "Looks", "Other"]

# Часть тела по-человечески: RightForearm → «Right forearm», waist → «Waist»
static func limb_name(limb: String) -> String:
	var l = limb.strip_edges().to_lower()
	for side in ["left", "right"]:
		if l.begins_with(side) and l.length() > side.length(): l = side + " " + l.substr(side.length())
	return l.left(1).to_upper() + l.substr(1)

# Строка части: [главное, подробности] — «Plays», «Regent.ogg · heard up to 1000 px»
static func part_sentence(p_ui, comp: CustomComponent) -> Array:
	var n = comp.component_name.to_lower()
	var summary = plain_summary(p_ui, comp)
	if "sound" in n:
		var bits = summary.split(" · ")
		var file = bits[0] if not bits.is_empty() else ""
		var rest = Array(bits).slice(1).filter(func(x): return not x.begins_with("when") and not x.begins_with("while"))
		return ["Plays " + file, " · ".join(rest)]
	if n == "statuseffect": return EffectWords.sentence(p_ui, comp)
	if n == "conditional": return ["Only if", summary.trim_prefix("Only if ")]
	if n in ["requireditems", "requireditem", "containable"]:
		var parts = summary.split(": ", true, 1)
		return [parts[0], parts[1]] if parts.size() == 2 else [summary, ""]
	if n == "requiredskill": return [summary, ""]
	if n == "explosion":
		var range_text = FriendlyNames._attr(comp, "range")
		return ["Explosion", "range %s px" % range_text if range_text != "" else "default range"]
	if n == "particleemitter": return ["Shows particles", summary]
	if n in PICTURE_PARTS or FriendlyNames._attr(comp, "texture") != "":
		var limb = FriendlyNames._attr(comp, "limb")
		if limb != "": return [limb_name(limb), " · ".join(Array(summary.split(" · ")).filter(func(x): return not x.begins_with("on the ")))]
		return [FriendlyNames.part_title(comp) + " picture", summary]
	return [FriendlyNames.part_title(comp), summary]

# Список частей comp: по моментам; with_moments — заголовки моментов (у вложенных частей их нет)
func add_parts_list(parent: Control, comp: CustomComponent, skip_names: Array = []) -> void:
	var box = add_section("Parts — what happens and when", parent)
	var shown = _parts_rows(box, comp, skip_names, true)
	if shown == 0:
		box.add_child(UIStyle.muted("No parts yet. Parts are things inside this element: effects, sounds, requirements…", 12))
		var names = []
		for child in PropertySchema.children_of(comp.component_name):
			var canonical = FriendlyNames.canonical(child.name)
			if canonical not in names and canonical not in skip_names: names.append(canonical)
		if not names.is_empty():
			box.add_child(UIStyle.muted("Usually added here:", 12))
			box.add_child(EditorPage.suggestion_chips(ui, names.slice(0, 5), func(n):
				var part = ui.add_part(comp, n)
				ui.open_page("component", part)
				Pickers.ask_for_new_part(ui, part)))
	box.add_child(add_part_menu(comp))

func _parts_rows(box: Control, comp: CustomComponent, skip_names: Array, with_moments: bool) -> int:
	var groups = {}
	var shown = 0
	for sub in comp.subcomponents:
		if sub.component_name in skip_names: continue
		var m = part_moment(sub, comp) if with_moments else ""
		groups[m] = groups.get(m, []) + [sub]; shown += 1
	var order = MOMENT_ORDER.duplicate()
	for m in groups:
		if m not in order: order.insert(order.find("What it does"), m)
	for m in order:
		if not groups.has(m): continue
		if m != "":
			box.add_child(UIStyle.margin(0, 4)); box.add_child(_moment_header(m))
		box.add_child(_part_tiles(comp, groups[m]))
	return shown

# Группа частей: плитки рядами; щелчок по плитке раскрывает её прямо под её рядом (PartTileGrid), повторный — сворачивает
const TILE = Vector2(176, 136)

func _part_tiles(parent: CustomComponent, subs: Array) -> Control:
	var grid = PartTileGrid.new()
	var tiles = []
	var open_part = func(sub, tile, animate := true):
		for t in tiles:
			t.set_pressed_no_signal(t == tile)
			unfolded[t.get_meta("part_id")] = t == tile
		if tile: grid.open(tile, func(panel): _fill_part_body(panel, parent, sub), animate)
		else: grid.close(animate)
	# Бросить плитку на пустое место группы — в конец этой части
	grid.set_drag_forwarding(Callable(), func(_at, data): return _can_drop(data, parent), func(_at, data): _drop_part(data, parent, null, false))
	for sub in subs:
		var tile = _part_tile(sub, parent); grid.add_child(tile); tiles.append(tile)
		tile.toggled.connect(func(on): open_part.call(sub, tile if on else null))
	for i in subs.size():
		if unfolded.get(subs[i].get_instance_id(), false): open_part.call(subs[i], tiles[i], false); break
	return grid

# Плитка части: сверху — превью по её роду (картинка, ▶ звука, значки нужных предметов, значки того, что делает эффект),
# ниже — предложение «что делает» и подробности
func _part_tile(sub: CustomComponent, parent: CustomComponent = null) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = TILE; b.name = "Tile"
	b.toggle_mode = true; b.focus_mode = Control.FOCUS_NONE; b.set_meta("part_id", sub.get_instance_id())
	b.tooltip_text = "<%s>\n%s\nClick to see and change everything about it" % [sub.component_name, plain_summary(ui, sub)]
	var col = UIStyle.vbox(3); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.offset_left = 8; col.offset_right = -8; col.offset_top = 8; col.offset_bottom = -6
	b.add_child(col)
	var colors = _part_colors(sub.component_name)
	var stage = PanelContainer.new(); stage.custom_minimum_size.y = 52; stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_theme_stylebox_override("panel", UIStyle.box(Color(colors[0], 0.55), Color.TRANSPARENT, 6, 4, 4))
	col.add_child(stage)
	# Превью в рамке без своей ширины: сколько бы меток ни было, плитка не раздвигается, лишнее обрезается
	var holder = Control.new(); holder.clip_contents = true; holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size.y = 44; stage.add_child(holder)
	var preview = _tile_preview(b, sub, colors); holder.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var kind = UIStyle.label(sub.component_name, 10, Color(colors[1], 0.9)); kind.name = "Type"; kind.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kind.add_theme_font_override("font", UIStyle.mono_font()); col.add_child(kind)
	var sentence = part_sentence(ui, sub)
	if sentence[0] != "": sentence[0] = sentence[0].left(1).to_upper() + sentence[0].substr(1)
	var main = UIStyle.label(sentence[0], 12, UIStyle.TEXT); main.name = "Sentence"; main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.custom_minimum_size.x = 1      # переносится по ширине плитки, а не тянет её
	main.add_theme_font_override("font", UIStyle.bold_font()); main.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	main.max_lines_visible = 2; main.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(main)
	var rest = UIStyle.label(sentence[1], 11, UIStyle.TEXT_2); rest.name = "Details"; rest.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rest.clip_text = true; rest.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	rest.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(rest)
	if sub.subcomponents.size() > 0 and sub.component_name.to_lower() != "statuseffect" and sentence[1] == "":
		rest.text = "%d inside" % sub.subcomponents.size()
	if parent:
		# Перетащить — поменять порядок или перенести в другую часть (эффект, требование…); правый щелчок — меню
		b.set_drag_forwarding(func(_at): return _drag_part(b, sub, parent, sentence[0]),
			func(_at, data): return _can_drop(data, parent),
			func(at, data): _drop_part(data, parent, sub, at.x > b.size.x / 2.0))
		b.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_RIGHT: _part_menu(b, sub, parent))
	return b

# ---------- перетаскивание, копирование, дублирование частей ----------
func clipboard_part() -> CustomComponent:   # общий буфер частей (Ctrl+C / Ctrl+V), с файлами Assets
	return ui.part_clipboard.get("comp", null) if ui else null

static func _contains(root: CustomComponent, c: CustomComponent) -> bool:
	if root == c: return true
	for s in root.subcomponents:
		if _contains(s, c): return true
	return false

# Можно ли положить part в parent: не в саму себя и только туда, где игра такую часть читает
static func can_hold(parent: CustomComponent, part: CustomComponent) -> bool:
	if parent == null or part == null or _contains(part, parent): return false
	if parent.subcomponents.has(part): return true
	var name = FriendlyNames.canonical(part.component_name)
	return PropertySchema.children_of(parent.component_name).any(func(c): return FriendlyNames.canonical(c.name) == name)

func _drag_part(tile: Button, sub: CustomComponent, parent: CustomComponent, title: String) -> Variant:
	var ghost = PanelContainer.new(); ghost.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.CARD, UIStyle.ACCENT, 6, 10, 6))
	ghost.add_child(UIStyle.label("↕  " + title, 12, UIStyle.TEXT)); ghost.modulate.a = 0.9
	tile.set_drag_preview(ghost)
	return {"kind": "part", "part": sub, "from": parent}

func _can_drop(data, parent: CustomComponent) -> bool:
	return data is Dictionary and data.get("kind", "") == "part" and can_hold(parent, data.part)

# Переложить часть: в parent перед/после target (null — в конец)
func _drop_part(data, parent: CustomComponent, target: CustomComponent, after: bool) -> void:
	var part: CustomComponent = data.part
	if part == target: return
	data.from.subcomponents.erase(part)
	var i = parent.subcomponents.find(target) if target else -1
	if i < 0: parent.subcomponents.append(part)
	else: parent.subcomponents.insert(i + (1 if after else 0), part)
	_parts_changed()

func _parts_changed() -> void:
	ui._maybe_take_snapshot(); ui._rebuild_page(); ui.sidebar.refresh()

func duplicate_part(sub: CustomComponent, parent: CustomComponent) -> CustomComponent:
	var copy = sub.deep_copy()
	parent.subcomponents.insert(parent.subcomponents.find(sub) + 1, copy)
	_parts_changed()
	return copy

func paste_part(parent: CustomComponent, after: CustomComponent = null) -> CustomComponent:
	if clipboard_part() == null or not can_hold(parent, clipboard_part()): return null
	var i = parent.subcomponents.find(after) if after else -1
	var copy = ui.paste_part(parent, i + 1 if i >= 0 else -1, false)
	if copy: unfolded[copy.get_instance_id()] = true; ui._rebuild_page(); ui.sidebar.refresh()
	return copy

func _part_action(id: int, sub: CustomComponent, parent: CustomComponent) -> void:
	var i = parent.subcomponents.find(sub)
	match id:
		0: duplicate_part(sub, parent)
		1:
			ui.copy_part(sub)
		2: paste_part(parent, sub)
		3: paste_part(sub)
		4, 5:
			parent.subcomponents.erase(sub)
			parent.subcomponents.insert(clampi(i + (-1 if id == 4 else 1), 0, parent.subcomponents.size()), sub)
			_parts_changed()
		6: ui.open_page("component", sub)
		7:
			parent.remove_subcomponent(sub); _parts_changed()

func _part_menu(tile: Control, sub: CustomComponent, parent: CustomComponent) -> void:
	var menu = PopupMenu.new()
	menu.add_item("Duplicate", 0); menu.add_item("Copy", 1)
	var clip = clipboard_part()
	if clip:
		var title = FriendlyNames.part_title(clip)
		menu.add_item("Paste %s after this" % title, 2); menu.set_item_disabled(menu.item_count - 1, not can_hold(parent, clip))
		menu.add_item("Paste %s inside this" % title, 3); menu.set_item_disabled(menu.item_count - 1, not can_hold(sub, clip))
	menu.add_separator()
	var i = parent.subcomponents.find(sub)
	menu.add_item("Move earlier", 4); menu.set_item_disabled(menu.item_count - 1, i <= 0)
	menu.add_item("Move later", 5); menu.set_item_disabled(menu.item_count - 1, i >= parent.subcomponents.size() - 1)
	menu.add_item("Open on its own page", 6)
	menu.add_separator(); menu.add_item("Remove", 7)
	menu.id_pressed.connect(func(id): _part_action(id, sub, parent))
	menu.popup_hide.connect(menu.queue_free)
	tile.add_child(menu)
	menu.popup(Rect2i(Vector2i(tile.get_screen_position() + tile.get_local_mouse_position()), Vector2i.ZERO))

func _tile_preview(tile: Button, comp: CustomComponent, colors: Array) -> Control:
	var n = comp.component_name.to_lower()
	var group = part_group(comp)
	var file = FriendlyNames._attr(comp, "file")
	var row = UIStyle.hbox(6); row.alignment = BoxContainer.ALIGNMENT_CENTER; row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Звук — его настоящая волна и ▶; частицы и взрывы — настоящие, из игры; свет — своим цветом
	if group == "Sounds" and file != "": return TileSound.new(ui, file)
	if not TileAnim.fx_parts(comp).is_empty() and n in ["particleemitter", "explosion", "statuseffect"]:
		if ui.preview: ui.preview.ensure_rig()
		return TileAnim.new("fx", comp, ui, Vector2(120, 44), part_picture(ui, comp))
	if n == "lightcomponent": return TileAnim.new("light", comp, null, Vector2(120, 44))
	var icons: Array = []
	var chips: Array = []
	if group == "Requirements" and n != "requiredskill":
		var ids = Array((FriendlyNames._attr(comp, "items") + "," + FriendlyNames._attr(comp, "identifiers") + "," + FriendlyNames._attr(comp, "identifier")).split(",", false))
		for id in ids:
			var found = ui.preview._find_item(id.strip_edges()) if ui.preview else null
			var tex = ItemIcons.item_icon(ui, found) if found else null
			if tex: icons.append(tex)
			else: chips.append(id.strip_edges())
	elif n == "requiredskill":
		chips.append("%s %s" % [FriendlyNames._attr(comp, "identifier").capitalize(), FriendlyNames._attr(comp, "level")])
	elif n == "statuseffect":
		# Что внутри: картинки (недуги, предметы) и названия остального; изменения свойств — их названиями
		for sub in comp.subcomponents:
			var tex = part_picture(ui, sub)
			if tex: icons.append(tex)
			elif sub.component_name.to_lower() != "conditional": chips.append(FriendlyNames.part_title(sub))
		for key in comp.attributes:
			if str(key).to_lower() not in EffectWords.OWN: chips.append(EffectWords.prop_name(str(key)))
	else:
		var tex = part_picture(ui, comp)
		if tex: icons.append(tex)
		else: chips.append(FriendlyNames.part_title(comp))
	var side = 40.0 if icons.size() == 1 and chips.is_empty() else 28.0
	for tex in icons.slice(0, 3):
		var pic = TextureRect.new(); pic.texture = tex; pic.custom_minimum_size = Vector2(side, side)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE; pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR; row.add_child(pic)
	var unique = []
	for c in chips:
		if c not in unique: unique.append(c)
	var room = 1 if not icons.is_empty() else 2      # больше в ширину плитки не помещается читаемо
	for c in unique.slice(0, room): row.add_child(_chip(c, colors[1]))
	var hidden = maxi(icons.size() - 3, 0) + maxi(unique.size() - room, 0)
	if hidden > 0:
		var more = UIStyle.label("+%d" % hidden, 11, UIStyle.TEXT_2); more.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(more)
	if row.get_child_count() == 0: row.add_child(_chip(FriendlyNames.part_title(comp), colors[1]))
	return row

func _chip(text: String, color: Color) -> Control:
	var chip = PanelContainer.new(); chip.mouse_filter = Control.MOUSE_FILTER_IGNORE; chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.add_theme_stylebox_override("panel", UIStyle.box(Color(color, 0.12), Color(color, 0.35), 4, 6, 2))
	var l = UIStyle.label(text.left(1).to_upper() + text.substr(1), 10, UIStyle.TEXT); l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Метка сжимается под место в ряду (длинная — с многоточием), но не уже нескольких букв
	l.clip_text = true; l.custom_minimum_size.x = 18; l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL; chip.size_flags_stretch_ratio = clampf(text.length(), 4.0, 12.0)
	chip.add_child(l)
	return chip

# Всё о части прямо в списке: картинка, настройки, её части, «открыть отдельно» и «убрать»
func _fill_part_body(body: Control, parent: CustomComponent, sub: CustomComponent) -> void:
	var col = UIStyle.vbox(8); body.add_child(col)
	var heading = FriendlyNames.part_title(sub)
	if FriendlyNames._attr(sub, "limb") != "": heading += " · " + limb_name(FriendlyNames._attr(sub, "limb")).to_lower()
	var title_row = UIStyle.hbox(8); col.add_child(title_row)
	var title = UIStyle.label(heading, 14, UIStyle.TEXT); title.add_theme_font_override("font", UIStyle.bold_font()); title.name = "PartTitle"
	title_row.add_child(title)
	var tag = UIStyle.label("<%s>" % sub.component_name, 11, UIStyle.MUTED); tag.add_theme_font_override("font", UIStyle.mono_font())
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER; title_row.add_child(tag)
	# Живые превью, как на отдельной странице части: частицы, когда срабатывает эффект, картинка
	match sub.component_name:
		"ParticleEmitter": col.add_child(ParticlePreview.new(ui, sub))
		"StatusEffect": col.add_child(EffectTimeline.new(sub))
	if TexturePreview.has_texture(sub): col.add_child(TexturePreview.new(ui, sub))
	# Сначала — что внутри (у эффекта это и есть «что он делает»), потом настройки
	if not sub.subcomponents.is_empty() or not PropertySchema.children_of(sub.component_name).is_empty():
		var inside = UIStyle.label("What's inside it", 14, UIStyle.TEXT_2); inside.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(inside)
		_parts_rows(col, sub, [], false)
		col.add_child(add_part_menu(sub))
		var settings = UIStyle.label("Its settings", 14, UIStyle.TEXT_2); settings.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(settings)
	ui._add_property_form(sub, col, parent.component_name)
	var actions = UIStyle.hbox(12); col.add_child(actions)
	actions.add_child(UIStyle.button("Open on its own page ›", "", func(): ui.open_page("component", sub), "AccentLink"))
	actions.add_child(UIStyle.button("Remove", "Take this part out", func():
		parent.remove_subcomponent(sub); ui._maybe_take_snapshot(); ui._rebuild_page(); ui.sidebar.refresh(), "AccentLink"))

# Подсказки-кнопки: значок из игры и понятное название; щелчок — добавить
static func suggestion_chips(p_ui, names: Array, on_pick: Callable, compact := false) -> HFlowContainer:
	var flow = HFlowContainer.new(); flow.add_theme_constant_override("h_separation", 6); flow.add_theme_constant_override("v_separation", 6)
	for n in names:
		var b = UIStyle.button(FriendlyNames.behavior_name(n), FriendlyNames.description(n), func(): on_pick.call(n), "CardButton")
		b.icon = GameIcons.behavior_icon(p_ui, n); b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 18)
		b.add_theme_font_size_override("font_size", 12 if compact else 13)
		b.name = "Suggest_" + n
		flow.add_child(b)
	return flow

# «+ Add part»: то, что игра чаще кладёт в такой элемент, и «Other…» со всеми типами
func add_part_menu(comp: CustomComponent) -> MenuButton:
	var menu = MenuButton.new(); menu.text = "+ Add part"; menu.theme_type_variation = "FlatMenuButton"
	menu.add_theme_color_override("font_color", UIStyle.ACCENT); menu.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var popup = menu.get_popup()
	var names = []
	for child in PropertySchema.children_of(comp.component_name):
		var canonical = FriendlyNames.canonical(child.name)
		if canonical not in names: names.append(canonical)
	for i in names.size(): popup.add_item("%s   <%s>" % [FriendlyNames.behavior_name(names[i]), names[i]], i)
	if not names.is_empty(): popup.add_separator()
	if "StatusEffect" in names: popup.add_item("New effect, step by step…", 1001)
	popup.add_item("Other…", 1000)
	if clipboard_part() and can_hold(comp, clipboard_part()):
		popup.add_separator(); popup.add_item("Paste %s" % FriendlyNames.part_title(clipboard_part()), 1002)
	popup.id_pressed.connect(func(id):
		var open_new = func(type_name):
			var part = ui.add_part(comp, type_name)
			ui.open_page("component", part)
			Pickers.ask_for_new_part(ui, part)
		if id == 1002: paste_part(comp)
		elif id == 1001: ui.show_effect_builder(comp)
		elif id == 1000: ui.show_component_picker("Add a part", open_new, comp.component_name)
		else: open_new.call(names[id]))
	return menu

# Числовое поле для таблиц (магазины, ингредиенты): пишет число в атрибут; пустое значение атрибута — значение по умолчанию
func number_cell(comp: CustomComponent, key: String, default: float, width: float, step := 1.0, min_value := 0.0, max_value := 1000000.0) -> SpinBox:
	var spin = SpinBox.new(); spin.custom_minimum_size.x = width; spin.step = step
	spin.min_value = min_value; spin.max_value = max_value; spin.select_all_on_focus = true
	var text = str(comp.attributes.get(key, ""))
	spin.value = text.to_float() if text.is_valid_float() else default
	spin.value_changed.connect(func(v): comp.attributes[key] = XMLGenerator._format_number_for_export(v); ui._maybe_take_snapshot())
	return spin

func remove_button(comp: CustomComponent, on_removed: Callable) -> Button:
	var b = UIStyle.button("×", "Remove", func(): ui.current_item.remove_component(comp); ui._maybe_take_snapshot(); on_removed.call(), "FlatButton")
	b.custom_minimum_size.x = 28
	return b
