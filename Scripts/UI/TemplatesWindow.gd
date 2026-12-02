# TemplatesWindow.gd
# Заготовки нового предмета: пистолет, винтовка, дробовик, граната, нож, скафандр, аптечка, ящик, фонарик, патрон,
# материал — каждая это копия предмета игры с новым ID и именем, уже рабочая. replace_blank — для нового проекта:
# выбранная заготовка заменяет его пустой первый предмет
class_name TemplatesWindow
extends PickerWindow

const TEMPLATES = [
	["Pistol", "revolver", "A one-handed gun that loads single rounds."],
	["Rifle", "assaultrifle", "A two-handed automatic rifle with a magazine."],
	["SMG", "smg", "A fast-firing submachine gun."],
	["Shotgun", "shotgun", "Fires several pellets per shot."],
	["Grenade", "fraggrenade", "Thrown; explodes after a short fuse."],
	["Melee weapon", "divingknife", "Swung at close range."],
	["Diving suit", "divingsuit", "Worn; protects from pressure, needs oxygen."],
	["Medicine", "antibleeding1", "Applied to heal or treat an affliction."],
	["Crate", "metalcrate", "A container that holds other items."],
	["Flashlight", "flashlight", "Held light that needs a battery."],
	["Ammo", "riflebullet", "A projectile loaded into a gun."],
	["Material", "steel", "A crafting material."],
]

var ui
var replace_blank := false

func _init(p_ui, p_replace_blank := false):
	ui = p_ui; replace_blank = p_replace_blank
	_init_window("Start from a template" if replace_blank else "New item from a template", Vector2i(760, 560))
	var col = UIStyle.vbox(10); set_content(col)
	var hint = UIStyle.muted("Each template is a working copy of a game item with your own ID and name — change whatever you like.", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(hint)
	if not replace_blank:
		var wizard = UIStyle.button("✦ Or answer a few questions instead…", "Step-by-step wizard: pick a kind, set its strength, speed, price", func(): close(); ui.show_item_wizard(), "AccentLink")
		wizard.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; col.add_child(wizard)
	var scroll = ScrollContainer.new(); scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; col.add_child(scroll)
	var grid = HFlowContainer.new(); grid.add_theme_constant_override("h_separation", 10); grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(grid)
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	for t in TEMPLATES:
		var source = catalog.find(t[1]) if catalog and catalog.is_loaded else null
		if source == null: continue
		grid.add_child(_card(t, source, catalog))
	var empty = UIStyle.button("Empty item" if not replace_blank else "Keep it empty", "Start from nothing", func():
		if not replace_blank: ui._on_add_item()
		close())
	empty.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN; col.add_child(empty)

func _card(t: Array, source: ItemData, catalog) -> Button:
	var b = Button.new(); b.theme_type_variation = "CardButton"; b.custom_minimum_size = Vector2(170, 132); b.name = "Template_" + t[0]
	b.tooltip_text = "%s\nBased on the game's %s" % [t[2], catalog.display_name(source)]
	b.pressed.connect(func(): create(t[0], source))
	var col = UIStyle.vbox(4); col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); col.offset_left = 8; col.offset_top = 8; col.offset_right = -8; col.offset_bottom = -8
	b.add_child(col)
	var pic = TextureRect.new(); pic.texture = ItemIcons.item_icon(ui, source); pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var title = UIStyle.label(t[0], 14); title.add_theme_font_override("font", UIStyle.bold_font()); title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; col.add_child(title)
	var sub = UIStyle.label("like the " + catalog.display_name(source), 11, UIStyle.MUTED); sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; sub.clip_text = true; col.add_child(sub)
	return b

func create(title: String, source: ItemData) -> ItemData:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var copy = source.deep_copy()
	copy.identifier = ui._make_unique_identifier("my_" + title.to_lower().replace(" ", "_"), catalog.identifiers() if catalog else {})
	copy.item_name = "My " + title
	var project: ProjectData = ui.current_project
	# Новый проект: пустой первый предмет (без поведений и спрайтов) заменяется заготовкой
	var blank = project.items.size() == 1 and project.items[0].custom_components.is_empty() and project.items[0].visual_components.is_empty()
	if replace_blank and blank: project.items.clear()
	ui.add_project_item(copy)
	ui.toast("Added %s, based on the game's %s." % [copy.item_name, catalog.display_name(source) if catalog else source.identifier])
	close()
	return copy
