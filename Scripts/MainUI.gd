# MainUI.gd
# Окно редактора: верхняя полоса (меню, отмена, экспорт), превью слева, страница в центре, список предметов справа.
# Страница показывает одну часть предмета (обзор, внешний вид, магазин, крафт, компонент...) — без вложенных панелей:
# вложенные элементы открываются своей страницей, путь к ним виден в списке справа
extends Control

var user_settings                         : UserSettings

var attribute_refreshers                  : Dictionary        = {} # "id компонента|атрибут" → обновить поле на странице
var all_autocomplete_words                : PackedStringArray = []
var undo_redo_manager                     : UndoRedoManager   = UndoRedoManager.new()
var _snapshot_timer                       : Timer             = null
var _has_unsaved_changes                  : bool              = false
var _image_cache                          : Dictionary        = {} # полный путь → Image
var _thumb_cache                          : Dictionary        = {} # путь|область → ImageTexture для миниатюр
var active_component                      : CustomComponent   = null # чьи точки (руки, ствол...) показаны в превью
var editing_custom_component              : CustomComponent   = null # спрайт, область и точку поворота которого правят в превью
var preview_sprite                        : CustomComponent   = null # спрайт, атлас которого показан в превью
var current_project                       : ProjectData       = null
var _skip_snapshot                        : bool              = false
var current_item                          : ItemData          = ItemData.new()

# Открытая страница: overview, looks, shop, crafting, deconstruction, physics или component (page_comp)
var page_name                             : String            = "overview"
var page_comp                             : CustomComponent   = null
var _page_path                            : Array             = []   # путь к page_comp: после отмены компоненты пересоздаются
var looks_index                           : int               = 0    # какой спрайт открыт на странице Looks
var _page                                 : Control           = null

# Узлы окна (создаются в _build_shell)
var menu_bar                              : HBoxContainer # File, Project, Edit — кнопки того же вида, что Options и вкладки
var sidebar                               : ItemSidebar
var page_host                             : VBoxContainer
var page_scroll                           : ScrollContainer
var preview                               : ItemPreview
var preview_mode_buttons                  : Dictionary        = {} # режим превью → кнопка
var _right_split                          : HSplitContainer
var _right_panel                          : Control           # страницы и список предметов (прячутся, когда превью на всё окно)
var preview_options                       : VBoxContainer     # настройки под превью (инструменты, позы...)
var preview_tools                         : Control
var preview_hint                          : Label
var zoom_label                            : Label
var breadcrumb_label                      : Label
var undo_button                           : Button
var redo_button                           : Button
var save_state_label                      : Label
var problems_button                       : Button
var mouse_coord_label                     : Label
var mouse_coord_center_label              : Label
var title_bar                             : TitleBar
var home                                  : HomeScreen
var _toolbar                              : Control
var _body                                 : Control
var _status_bar                           : Control
var _grips                                : Control

# Открытые проекты — вкладки, как документы в Photoshop: у каждого свой открытый предмет, страница, история отмены и «*»
var sessions                              : Array             = []   # [{project, item, undo, unsaved, page, page_path, looks_index}]
var _session                              : Dictionary        = {}   # открытая вкладка ({} — ни одной, главный экран)
var home_shown                            : bool              = false
var ui_audio                              : GameSound         # звуки интерфейса (щелчки, меню) — из sounds.xml игры
var _music                                : AudioStreamPlayer # музыка главного меню на главном экране
var sonar                                 : SonarPing         # сонар в строке состояния: «пинг» при сохранении
var ambience                              : AmbientSounds     # гул и скрипы подлодки
var _toast                                : PanelContainer
var assets_panel                          : AssetsPanel       # библиотека файлов проекта (слева)
var _main_row                             : Control
var _side_column                          : Control
var xml_panel                             : XmlPanel
var _parking                              : Control
var shelf                                 : ItemShelf          # полка предметов под песочницей
var inspector_header                      : InspectorHeader    # название и кнопки страниц справа
var _library                              : LibraryPanel
var _side_split                           : VSplitContainer
var _xml_window                           : XmlWindow
var _page_back                            : Array             = []   # история страниц: [[страница, путь к части], ...]
var _page_forward                         : Array             = []
var _navigating_history                   : bool              = false
var focus_view                            : bool              = false
# Буфер частей: скопированная часть и файлы Assets, на которые она ссылается (вставка — в любой открытый проект)
static var part_clipboard                 : Dictionary        = {}

const COMPONENT_CATEGORIES = {
	"Core": ["Holdable", "Pickable", "Wearable", "Throwable", "Projectile", "ItemContainer", "PreferredContainer"],
	"Weapons": ["MeleeWeapon", "RangedWeapon", "Turret", "Coilgun", "Railgun", "DepthCharge", "DamageModifier"],
	"Tools": ["RepairTool", "MedicalTool", "WeldingTool", "PlasmaCutter", "Sprayer", "FlashLight"],
	"Electrical": ["Powered", "LooseWire", "ConnectionPanel", "WifiComponent", "SignalComponent", "MotionSensor", "LightComponent"],
	"Machines": ["Engine", "Pump", "Fabricator", "Deconstructor", "Reactor"],
	"Effects": ["Sound", "ParticleEmitter", "Explosion", "Fire", "StatusEffect", "Affliction", "Attack", "TriggerAnimation"],
	"Containers": ["ItemContainer", "SubContainer", "Containable", "SlotIcon"],
	"AI & Quality": ["AITarget", "Quality", "QualityStat", "SkillRequirementHint"],
	"Visual": ["Sprite", "BrokenSprite", "Crosshair", "CrosshairPointer", "InventoryIcon", "ContainedSprite", "LightTexture"],
	"Other": ["Item", "Body", "Price", "Fabricate", "Deconstruct", "RequiredItem", "RequiredItems", "RequiredSkill", "Conditional", "Remove", "SpawnItem", "ItemComponent", "Upgrade", "Rope", "Propulsion", "ChargeSound", "SnapSound", "ReelSound", "Use", "StatValue"],}

const COMPONENT_DESCRIPTIONS = {
	"Holdable": "Allows the item to be held in hands. Defines grip positions and pose.",
	"Pickable": "Makes the item pickable from the ground or containers.",
	"Wearable": "Allows the item to be worn on character's body (clothing, armor).",
	"Throwable": "Enables throwing the item as a projectile.",
	"Projectile": "Defines behavior when the item is launched as a projectile.",
	"MeleeWeapon": "Makes the item a melee weapon with damage and swing mechanics.",
	"RangedWeapon": "Makes the item a firearm with reload, spread, and projectile spawning.",
	"ItemContainer": "Allows the item to contain other items (like a magazine or crate).",
	"PreferredContainer": "Defines where this item prefers to be stored in AI/inventory.",
	"RepairTool": "Makes the item capable of repairing structures and devices.",
	"MedicalTool": "Allows the item to apply medical afflictions to characters.",
	"StatusEffect": "Defines an effect that triggers under certain conditions.",
	"Sound": "Plays a sound file when triggered.",
	"ParticleEmitter": "Spawns visual particles for effects like smoke, fire, sparks.",
	"Explosion": "Creates an explosion with damage, force, and visual effects.",
	"Attack": "Defines damage and afflictions applied when hitting a target.",
	"Affliction": "Applies a status effect like bleeding, stun, or burn.",
	"Conditional": "Adds a condition that must be met for an effect to trigger.",
	"LightComponent": "Adds a dynamic light source to the item.",
	"Rope": "Defines rope physics for harpoons and tethers.",
	"Sprite": "The main visual representation of the item in the world.",
	"BrokenSprite": "The sprite displayed when the item's condition drops below 'maxcondition' (usually broken).",
	"FlashLight": "Adds a light source to the item when held or worn.",
	"WeldingTool": "A tool used for cutting and welding structures, consuming fuel.",
	"RequiredItem": "Specifies an item needed for fabrication, deconstruction, or to trigger an effect.",
	"RequiredItems": "Specifies items that must be present in the container for the weapon/tool to function (e.g., ammo).",
	"SpawnItem": "Spawns a specified item, often used in magazines or effects.",
	"ItemComponent": "A generic component that allows the item to be 'used' like a grenade pin or a trigger.",
	"ChargeSound": "Sound played while a weapon is charging up (e.g., a coilgun).",
	"SnapSound": "Sound played when a projectile or rope snaps to a target.",
	"ReelSound": "Sound played while a rope is reeling in.",
	"Use": "Triggers the 'use' action on the target item (e.g., firing a contained projectile).",
	"Remove": "Removes the item or effect from the game world.",
	"Body": "Defines the physical properties of the item for physics simulation.",
	"PlasmaCutter": "A high-powered cutting tool, effective against strong materials.",
	"Sprayer": "A tool for spraying liquids, such as welding fuel or cleaning agents.",
	"SubContainer": "A nested container within an ItemContainer. Allows specific items (like flashlights) to be attached to defined slots on a weapon or tool.",
	"InventoryIcon": "The icon representing the item when viewed in the player's inventory or hotbar.",
	"Fire": "Creates a lingering fire effect that can damage characters, structures, and spread.",
	"Propulsion": "Applies a continuous pushing force, often used to simulate recoil from heavy weapons.",}
const AUTOCOMPLETE_WORDS   = {
	"items": [
		"revolverround", "shotgunshell", "smground", "hmground", "riflebullet",
		"stungundart", "harpoonammo", "spear", "alienspear", "explosivespear",
		"fraggrenade", "stungrenade", "empgrenade", "incendiumgrenade", "40mmgrenade", "40mmstungrenade",
		"oxygen_tank", "batterycell", "fulguriumbatterycell",
		"flashlight", "divingknife", "stunbaton", "crowbar", "wrench", "screwdriver",
		"medication", "bandage", "morphine", "antidote", "steroids", "hyperzine",
		"divingmask", "divingsuit", "underwaterscooter", "abyssdivingsuit",
		"combatdivingsuit", "respawndivingsuit", "brokendivingsuit",
		"plastic", "rubber", "titaniumaluminiumalloy", "aluminium", "copper",
		"tin", "fpgacircuit", "mobilebattery", "ballisticfiber", "oxygenitetank",
		"weldingfueltank", "incendiumfueltank", "oxygensource"],
	"containers": [
		"secarmcab", "armcab", "weaponholder", "outpostsecarmcab", "wrecksecarmcab",
		"abandonedsecarmcab", "piratesecarmcab", "metalcrate", "explosivecrate",
		"harpoongun", "grenadelauncher", "shotgun", "autoshotgun", "smg", "machinepistol",
		"rifle", "hmg", "revolver", "stungun", "coilgun", "railgun", "depthcharge",],
	"tags": [
		"smallitem", "mediumitem", "largeitem", "weapon", "explosive", "medical",
		"tool", "diving", "equipment", "handheldammo", "harpoonammo", "shotgunammo",
		"smgammo", "hmgammo", "rifleammo", "revolverammo", "stungunammo",
		"grenade", "handgrenade", "demolitionsexpert", "gunsmith", "stunner",
		"provocativetohumanai", "mountableweapon", "smallautoweapon",
		"deepdiving", "lightdiving", "human", "respawnsuit", "provocative", "scooter"],
	"categories": [
		"Weapon", "Equipment", "Medical", "Tool", "Diving", "Misc", "Material", "Ammo",
		"Explosive", "Fuel", "Container", "Cargo", "Machine", "Electrical",
		"MedicalItem", "Chemical", "Alien", "Legacy"],
	"effect_types": [
		"OnUse", "OnImpact", "OnActive", "OnBroken", "OnContained", "OnNotContained",
		"OnEquip", "OnUnequip", "OnFire", "OnReload", "Always","OnWearing", "OnSecondaryUse"],
	"effect_targets": [
		"This", "Character", "UseTarget", "Contained", "NearbyCharacters", "Hull", "Limb", "Parent", "Owner", "Target",],
	"damage_types": [
		"BluntTrauma", "Laceration", "Bleeding", "Burn", "InternalDamage",
		"Poison", "Suffocation", "Stun", "ExplosionDamage", "GunshotWound",
		"ElectricShock", "RadiationSickness", "MorbusinePoisoning", "DeliriuminePoisoning",
		"Paralysis", "Concussion", "SensoryOverload", "Blind", "Blind_Hard", "bitewounds", "DeepTissueZInjury", ],
	"afflictions": [
		"blunttrauma", "lacerations", "bleeding", "burn", "internaldamage",
		"poison", "suffocation", "stun", "explosiondamage", "gunshotwound",
		"electricshock", "radiationsickness", "morbusinepoisoning", "deliriuminepoisoning",
		"paralysis", "concussion", "sensoryoverload", "blind", "blind_hard", "drag", "bitewounds", "deeptissueinjury", ],
	"skills": [ "weapons", "mechanical", "electrical", "medical", "helm",],
	"store_identifiers": [
		"merchantoutpost", "merchantcity", "merchantresearch", "merchantmilitary",
		"merchantmine", "merchantarmory", "merchantengineering", "merchanthusk",],
	"fabricators": [ "fabricator", "fabricatorVGM", "medicalfabricator",],
	"slots": [ "Any", "RightHand", "LeftHand", "RightHand+LeftHand", "Bag", "Outerwear", "Innerwear", "Head", "Headset", "Card",],
	"limbs": [
		"Head", "Torso", "Waist", "RightHand", "LeftHand", "RightArm", "LeftArm", "RightForearm", "LeftForearm",
		"RightThigh", "LeftThigh", "RightLeg", "LeftLeg", "RightFoot", "LeftFoot"],
	"particles": [
		"muzzleflash", "muzzleflashchaingun", "casingfirearm", "tracerfirearm",
		"impactfirearm", "spark", "explosion", "smoke", "flamethrower", "flamethrowersmoke",
		"grenadepin", "grenadelever", "ElectricShock", "risingbubbles", "shrapnel", "ammotrail","bubbles"],
	"projectile_types": ["bullet", "beam", "missile", "spear", "harpoon",],
	"indicator_styles": ["bullet", "number", "spear", "battery", "none", "tank"],
	"structure_sound_types": ["StructureSlash", "StructureImpact",],
	"selection_modes": ["Random", "Sequential", "All",],}

# Массив компонентов предмета → страница, на которой он редактируется (custom — страницы компонентов)
const ARRAY_PAGES = {"general_components": "overview", "visual_components": "looks", "price_components": "shop",
	"fabrication_components": "crafting", "deconstruction_components": "deconstruction", "physics_components": "physics",
	"custom_components": "component"}
const PAGE_TITLES = {"overview": "Overview", "looks": "Looks", "shop": "Shop", "crafting": "Crafting",
	"deconstruction": "Deconstruction", "physics": "Physics"}

const SPRITE_TYPES = ["Sprite", "InventoryIcon", "BrokenSprite", "ContainedSprite", "Crosshair", "CrosshairPointer", "SlotIcon"]
const SNAPSHOT_DELAY                      : float             = 0.5

func _ready():
	user_settings = UserSettings.load_settings()
	# Папка игры одна на всё приложение: нет — ищем в библиотеках Steam
	if not UserSettings.is_game_folder(user_settings.barotrauma_path):
		var found = UserSettings.detect_game_folder()
		if found != "": user_settings.barotrauma_path = found; user_settings.save_settings()
	UIStyle.set_palette(user_settings.theme_name)
	UIStyle.sharp_corners = user_settings.sharp_corners
	UIStyle.text_scale = user_settings.ui_scale
	# Каждый новый элемент со своим размером шрифта — сразу по размеру интерфейса
	get_tree().node_added.connect(UIStyle.scale_fonts_of)
	theme = UIStyle.rebuild(game_folder(), user_settings.game_look)
	GameSound.set_master_volume(user_settings.volume)
	UIStyle.animations_on = user_settings.animations and not _is_headless()

	_snapshot_timer = Timer.new(); _snapshot_timer.one_shot = true; _snapshot_timer.wait_time = SNAPSHOT_DELAY
	_snapshot_timer.timeout.connect(func(): undo_redo_manager.take_snapshot(current_item)); add_child(_snapshot_timer)
	undo_redo_manager = _new_undo_manager()

	_build_shell()
	_setup_menu_bar()
	apply_window_frame()
	apply_ui_scale()

	get_tree().set_auto_accept_quit(false)  # выход только через _request_quit (см. _notification)
	_build_autocomplete_list()
	_set_placeholder()
	update_ui_from_item()
	_reset_undo_history()
	if _is_headless():
		_open_session(current_project)   # без окна (тесты, проверки) — сразу проект, как раньше
	else:
		ui_audio = GameSound.new(self, self)
		ambience = AmbientSounds.new(self); add_child(ambience)
		get_tree().node_added.connect(_on_node_added)
		for node in find_children("*", "BaseButton", true, false): _on_node_added(node)
		get_window().files_dropped.connect(_on_files_dropped)
		show_home()
		if user_settings.reopen_projects:
			for path in user_settings.open_projects.duplicate():
				if FileAccess.file_exists(path): _on_project_opened(path)
		if not UserSettings.is_game_folder(game_folder()): show_options.call_deferred(true)

static func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"

# ---------- Каркас окна ----------

func _build_shell():
	var root = UIStyle.vbox(0); root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.name = "Shell"; add_child(root); move_child(root, 0)  # заставка (ColorRect из сцены) остаётся поверх
	var background = ColorRect.new(); background.color = UIStyle.BG; background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(background); move_child(background, 0)

	menu_bar = UIStyle.hbox(2); menu_bar.name = "Menus"
	title_bar = TitleBar.new(self, menu_bar); root.add_child(title_bar)
	_toolbar = _build_project_actions(); title_bar.set_actions(_toolbar)
	home = HomeScreen.new(self); home.visible = false; root.add_child(home)

	var body = HSplitContainer.new(); body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = body
	_main_row = UIStyle.hbox(0); _main_row.size_flags_vertical = Control.SIZE_EXPAND_FILL; root.add_child(_main_row)
	_main_row.add_child(body)
	# Engine room: слева — песочница, главная сцена; под ней выдвигается Library и стоит полка предметов проекта.
	# Справа — инспектор: название, кнопки страниц и поведений, сама страница. Границу между ними тянут мышью
	_style_split_handle(body, true)
	var stage_col = UIStyle.vbox(0); stage_col.name = "StageColumn"
	stage_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; stage_col.size_flags_stretch_ratio = 1.5
	body.add_child(stage_col)
	var stage_split = VSplitContainer.new(); stage_split.name = "StageSplit"; stage_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_col.add_child(stage_split); _side_split = stage_split
	var preview_panel = _build_preview_panel(); preview_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_panel.size_flags_stretch_ratio = 2.0
	stage_split.add_child(preview_panel)
	# Панель XML и старая колонка предметов ждут здесь (скрыто): окно XML забирает панель, колонка — источник меню
	_parking = Control.new(); _parking.name = "Parking"; _parking.visible = false; add_child(_parking)
	assets_panel = AssetsPanel.new(self)
	xml_panel = XmlPanel.new(self); _parking.add_child(xml_panel)
	sidebar = ItemSidebar.new(self); _parking.add_child(sidebar)
	_library = LibraryPanel.new(self); stage_split.add_child(_library)
	_library.visible = user_settings.library_open
	_library.show_tab(user_settings.library_tab)
	stage_split.split_offset = user_settings.library_split
	stage_split.dragged.connect(func(offset): user_settings.library_split = offset; user_settings.save_settings())
	shelf = ItemShelf.new(self); stage_col.add_child(shelf)
	_side_column = shelf

	var inspector = UIStyle.vbox(0); inspector.name = "Inspector"
	inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL; inspector.custom_minimum_size.x = 420
	body.add_child(inspector)
	_right_panel = inspector; _right_split = body
	inspector_header = InspectorHeader.new(self); inspector.add_child(inspector_header)
	var page_area = UIStyle.panel("PageArea"); page_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_area.size_flags_vertical = Control.SIZE_EXPAND_FILL; inspector.add_child(page_area)
	page_scroll = ScrollContainer.new(); page_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page_area.add_child(page_scroll)
	var page_margin = UIStyle.margin(22, 18, 22, 40); page_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page_scroll.add_child(page_margin)
	page_host = UIStyle.vbox(0); page_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL; page_margin.add_child(page_host)
	_status_bar = _build_status_bar(); root.add_child(_status_bar)
	_grips = TitleBar.ResizeGrips.new(title_bar); add_child(_grips)

# Действия проекта в заголовке окна (справа, перед кнопками окна): отмена, повтор, запуск игры.
# Экспорт — в меню File (Ctrl+E)
# Ручка границы между панелями: 8 px с линией посередине — видно, за что тянуть
func _style_split_handle(split: SplitContainer, vertical: bool) -> void:
	split.add_theme_constant_override("separation", 8); split.add_theme_constant_override("minimum_grab_thickness", 12)
	var handle = StyleBoxLine.new(); handle.vertical = vertical; handle.color = UIStyle.INPUT_LINE; handle.thickness = 2
	handle.grow_begin = -6; handle.grow_end = -6
	split.add_theme_stylebox_override("split_bar_background", handle)

func _build_project_actions() -> Control:
	var row = UIStyle.hbox(4); row.name = "ProjectActions"
	undo_button = UIStyle.button("↶", "Undo (Ctrl+Z)", _undo, "MenuBarButton"); row.add_child(undo_button)
	redo_button = UIStyle.button("↷", "Redo (Ctrl+Y)", _redo, "MenuBarButton"); row.add_child(redo_button)
	for b in [undo_button, redo_button]: b.custom_minimum_size = Vector2(32, TitleBar.ITEM_HEIGHT)
	var library_button = UIStyle.button("Library", "Items of the game and the project, and this project's textures and sounds — drag them into the sandbox, recipes and fields (Ctrl+L)",
		func(): if not _session.is_empty(): toggle_library())
	library_button.custom_minimum_size.y = TitleBar.ITEM_HEIGHT; library_button.name = "LibraryButton"
	var export_mod = UIStyle.button("Export Mod", "Build the mod folder: item XMLs, textures, sounds, filelist.xml (Ctrl+Shift+E)", show_export_mod)
	export_mod.custom_minimum_size.y = TitleBar.ITEM_HEIGHT; export_mod.name = "ExportMod"; row.add_child(export_mod)
	return row

func _build_preview_panel() -> Control:
	var panel = UIStyle.panel("SidePanelLeft"); panel.custom_minimum_size.x = 340
	var col = UIStyle.vbox(0); panel.add_child(col)
	preview = ItemPreview.new(self)

	var toolbar = UIStyle.panel("Toolbar"); col.add_child(toolbar)
	var bar_margin = UIStyle.margin(8, 6, 8, 6); toolbar.add_child(bar_margin)
	var bar_col = UIStyle.vbox(6); bar_margin.add_child(bar_col)
	var modes = UIStyle.hbox(4); bar_col.add_child(modes)
	for m in ItemPreview.MODE_NAMES.size():
		var b = UIStyle.button(ItemPreview.MODE_NAMES[m], "", func(): set_preview_mode(m))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL; b.custom_minimum_size.y = 30
		preview_mode_buttons[m] = b; modes.add_child(b)
	var view = UIStyle.hbox(2); bar_col.add_child(view)
	var how = UIStyle.label("Drag to move · wheel to zoom", 11, UIStyle.MUTED); how.clip_text = true
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL; how.tooltip_text = "Drag to move the view, use the mouse wheel to zoom, double-click to fit"
	how.mouse_filter = Control.MOUSE_FILTER_STOP; view.add_child(how)
	view.add_child(UIStyle.button("−", "Zoom out (mouse wheel)", func(): preview.zoom_at(preview.size / 2, 1.0 / 1.25), "FlatButton"))
	zoom_label = UIStyle.label("100%", 12, UIStyle.TEXT_2); zoom_label.custom_minimum_size.x = 40
	zoom_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; view.add_child(zoom_label)
	view.add_child(UIStyle.button("+", "Zoom in (mouse wheel)", func(): preview.zoom_at(preview.size / 2, 1.25), "FlatButton"))
	view.add_child(UIStyle.button("Fit", "Fit the view (double-click the preview)", func(): preview._user_moved = false; preview.fit(), "FlatButton"))
	view.add_child(UIStyle.button("⛶", "Make the preview fill the window (again to go back)", toggle_preview_maximized, "FlatButton"))
	var more = MenuButton.new(); more.text = "···"; more.theme_type_variation = "FlatMenuButton"; more.tooltip_text = "More"
	more.get_popup().add_item("Open an image to look at…", 0); more.get_popup().add_item("Clear the preview", 2)
	more.get_popup().id_pressed.connect(_on_preview_menu)
	view.add_child(more)

	var options_panel = UIStyle.panel("Toolbar"); col.add_child(options_panel)
	var options_margin = UIStyle.margin(10, 8, 10, 10); options_panel.add_child(options_margin)
	var options_col = UIStyle.vbox(6); options_margin.add_child(options_col)
	preview_options = UIStyle.vbox(6); options_col.add_child(preview_options)
	preview_hint = UIStyle.muted("", 12); options_col.add_child(preview_hint)
	var stage = UIStyle.panel("Workspace"); stage.size_flags_vertical = Control.SIZE_EXPAND_FILL; col.add_child(stage)
	stage.add_child(preview)
	preview.view_changed.connect(func():
		zoom_label.text = "%d%%" % roundi(preview.zoom * 100)
		how.text = "Middle-drag to move · wheel to zoom" if preview.mode == ItemPreview.Mode.CHARACTER else "Drag to move · wheel to zoom"
		for m in preview_mode_buttons: preview_mode_buttons[m].theme_type_variation = "PrimaryButton" if m == preview.mode else "")
	preview.hover_changed.connect(func(texture_text, pivot_text): mouse_coord_label.text = texture_text; mouse_coord_center_label.text = pivot_text)

	preview_tools = preview_options
	return panel

# Превью на всё окно: страницы и список предметов прячутся (удобно играть в песочнице)
func toggle_preview_maximized():
	if _right_panel == null: return
	_right_panel.visible = not _right_panel.visible
	preview.grab_focus()

func _on_preview_menu(id: int):
	match id:
		0: _on_load_atlas()
		1: preview._user_moved = false; preview.fit()
		2: _on_clear_sprite()

func set_preview_mode(m: int):
	if preview.mode_unavailable_reason(m) != "": return
	var changed = m != preview.mode
	preview.set_mode(m)
	if changed and UIStyle.animations_on:
		# Смена режима превью — плавно проявляется
		preview.modulate.a = 0.0
		preview.create_tween().tween_property(preview, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_rebuild_preview_options()

func set_preview_hint(text: String):
	if preview_hint: preview_hint.text = text

# Доступные режимы превью (Storage — только если есть что показать, Character — если найдена папка игры)
func _refresh_preview_modes():
	for m in preview_mode_buttons:
		var reason = preview.mode_unavailable_reason(m)
		var b: Button = preview_mode_buttons[m]
		b.disabled = reason != ""
		b.tooltip_text = reason if reason != "" else ["The sprite on its texture, with its area, pivot and hand points",
			"A Barotrauma character holding or wearing the item", "How the item looks inside containers, or what shows inside it",
			"The item lying on the floor, with its physics body"][m]
	if preview.mode_unavailable_reason(preview.mode) != "": preview.set_mode(ItemPreview.Mode.TEXTURE)
	preview.view_changed.emit()
	_rebuild_preview_options()

# Настройки под превью: инструменты области (Texture), позы и действия (Character), что лежит внутри (Storage)
func _rebuild_preview_options():
	for child in preview_options.get_children(): child.queue_free()
	match preview.mode:
		ItemPreview.Mode.TEXTURE:
			if preview.editable:
				preview_options.add_child(UIStyle.section("Area on the texture"))
				var tools = GridContainer.new(); tools.columns = 3; tools.add_theme_constant_override("h_separation", 6)
				preview_options.add_child(tools)
				for tool in [["Pick on image", "Click a sprite on the texture to select it, or drag a box", func(): if preview.sprite: _start_area_pick(preview.sprite), "PrimaryButton"],
						["Whole image", "Use the whole image", func(): if preview.sprite: _set_area_to_whole_image(preview.sprite), ""],
						["Trim", "Shrink the area to its non-transparent pixels", func(): if preview.sprite: _trim_area(preview.sprite), ""]]:
					var btn = UIStyle.button(tool[0], tool[1], tool[2], tool[3]); btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
					tools.add_child(btn)
		ItemPreview.Mode.CHARACTER:
			# Песочница: управление как в игре (клавиатура и мышь в превью), инвентарь — внизу превью
			var play: Playground = preview.play
			# Управление — одной строкой (мышь для этого предмета), все клавиши — в подсказке
			var controls = UIStyle.label("", 12, UIStyle.TEXT_2)
			controls.name = "Controls"; controls.mouse_filter = Control.MOUSE_FILTER_STOP
			controls.clip_text = true; controls.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			preview_options.add_child(controls)
			# Что в руках меняется прямо во время игры — строка следит за этим сама
			var watch = Timer.new(); watch.wait_time = 0.4; watch.autostart = true; controls.add_child(watch)
			var update_controls = func(): _update_controls_line(controls)
			watch.timeout.connect(update_controls); update_controls.call()
			var row = HFlowContainer.new(); row.add_theme_constant_override("h_separation", 10); preview_options.add_child(row)
			var flooded = CheckBox.new(); flooded.text = "Flooded"; flooded.button_pressed = play.flooded
			flooded.tooltip_text = "Fill the room with water: swim with W/A/S/D"
			flooded.toggled.connect(func(on): play.flooded = on; preview.grab_focus())
			row.add_child(flooded)
			var skill = CheckBox.new(); skill.text = "Max skills"; skill.button_pressed = not play.low_skill
			skill.tooltip_text = "The character has every skill at 100: weapons use spread and reload. Off — no skills: unskilledspread and reloadnoskill"
			skill.toggled.connect(func(on): play.low_skill = not on; preview.grab_focus())
			row.add_child(skill)
			var sounds = CheckBox.new(); sounds.text = "Sounds"; sounds.tooltip_text = "Play the items' sounds"
			sounds.button_pressed = preview.effects.sound_on if preview.effects else true
			sounds.toggled.connect(func(on): if preview.effects: preview.effects.sound_on = on; preview.grab_focus())
			row.add_child(sounds)
			var dark = CheckBox.new(); dark.text = "Lights off"; dark.button_pressed = play.dark
			dark.tooltip_text = "Turn off the room's lights: only what items light up stays visible, like a dark sub in the game"
			dark.toggled.connect(func(on): play.dark = on; preview.grab_focus())
			row.add_child(dark)
			row.add_child(UIStyle.button("Items", "Open the Library (I): every item, by category — click to give, or drag into the sandbox", func(): toggle_library("items"), "PrimaryButton"))
			if current_item:
				var give = UIStyle.button("Give: " + item_display_name(current_item), "Put the item selected in the list into the character's hands", func(): play.give(current_item, true); preview.grab_focus())
				give.clip_text = true; give.custom_minimum_size.x = 120
				row.add_child(give)
			row.add_child(UIStyle.button("Reset", "Start over: new character with the default clothes and this item in hand", func(): play.reset(); preview.grab_focus(), "FlatButton"))
			var quick = UIStyle.button("Quick test", "Start over ready to test: this item in hand with ammo and battery loaded, spare ammo, and a dummy in front",
				func(): play.quick_loadout(); _rebuild_preview_options(); preview.grab_focus(), "PrimaryButton")
			quick.name = "QuickTest"; row.add_child(quick)
			var rec_on = recorder != null and recorder.recording
			var rec = UIStyle.button("■ Stop" if rec_on else "● Record", "Record the preview: PNG frames in Documents/Abyss Forge/Recordings (and a GIF if ffmpeg is installed)",
				func(): toggle_recording(); preview.grab_focus(), "FlatButton")
			rec.name = "Record"; row.add_child(rec)
			# Перед персонажем: манекен (какие повреждения наносит оружие) или отсек подлодки (дверь, стены, потолок, лампы)
			var dummy_row = UIStyle.hbox(6); preview_options.add_child(dummy_row)
			dummy_row.add_child(UIStyle.label("Test on", 13, UIStyle.TEXT_2))
			var target = OptionButton.new(); target.name = "TestTarget"; target.fit_to_longest_item = false
			target.tooltip_text = "A dummy shows the damage each hit does. A submarine room has a door you can open (E) and break, hull walls and a ceiling that crack and breach, and working lamps"
			var kinds = [["none", "Nothing"], ["dummy", "Dummy human"], ["room", "Submarine room"]]
			for i in kinds.size():
				target.add_item(kinds[i][1], i)
				if kinds[i][0] == play.target_kind(): target.select(i)
			target.item_selected.connect(func(i): play.set_target(kinds[i][0]); _rebuild_preview_options(); preview.grab_focus())
			dummy_row.add_child(target)
			if play.room_on:
				dummy_row.add_child(UIStyle.button("Repair room", "Fix the door, walls and ceiling and pump the water out", func(): play.set_target("room"); play.flooded = false; preview.grab_focus(), "FlatButton"))
			if play.dummy_on:			if play.dummy_on:
				var armor = OptionButton.new(); armor.name = "DummyArmor"; armor.fit_to_longest_item = false
				armor.tooltip_text = "What the dummy wears: its armor lowers the damage, like in the game"
				var armor_keys = Playground.DUMMY_ARMORS.keys()
				for i in armor_keys.size():
					armor.add_item(Playground.DUMMY_ARMORS[armor_keys[i]][0], i)
					if armor_keys[i] == play.dummy_armor: armor.select(i)
				armor.item_selected.connect(func(i): play.dummy_armor = armor_keys[i]; play.reset_dummy(); preview.grab_focus())
				dummy_row.add_child(armor)
				dummy_row.add_child(UIStyle.button("Reset", "Stand the dummy up again in front of the character and clear its damage", func(): play.reset_dummy(); preview.grab_focus(), "FlatButton"))
		ItemPreview.Mode.STORAGE:
			# Контейнеры игры читаются в фоне — когда прочитаются, список обновится
			var catalog = VanillaCatalog.for_folder(game_folder())
			if catalog and not catalog.is_loaded and not catalog.loaded.is_connected(_rebuild_preview_options):
				catalog.loaded.connect(_rebuild_preview_options, CONNECT_ONE_SHOT)
			var entries = preview.storage_entries()
			if not entries.is_empty():
				var row = UIStyle.hbox(8); preview_options.add_child(row)
				row.add_child(UIStyle.label("Container", 13, UIStyle.TEXT_2))
				var opt = OptionButton.new(); opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL; opt.clip_text = true
				opt.fit_to_longest_item = false   # длинные названия не раздвигают панель превью
				opt.tooltip_text = "Containers that accept this item (their <Containable> rules), from your project and the game"
				for i in entries.size(): opt.add_item(entries[i].name)
				opt.select(preview.storage_index)
				opt.item_selected.connect(func(i): preview.storage_index = i; preview._user_moved = false; preview.fit(); _rebuild_preview_options())
				row.add_child(opt)
		ItemPreview.Mode.DROPPED:
			var check = CheckBox.new(); check.text = "Character for size"; check.button_pressed = preview.show_character_for_size
			check.toggled.connect(func(on): preview.show_character_for_size = on; preview._user_moved = false; preview.fit())
			preview_options.add_child(check)
	_update_preview_hint()

func _update_preview_hint():
	var text = ""
	match preview.mode:
		ItemPreview.Mode.TEXTURE:
			if preview.pick_comp: text = "Click a sprite on the texture, or drag a box. Esc cancels."
			elif preview.editable: text = "Drag the orange dot to move the pivot."
			elif preview.marker_count() > 0: text = "Drag a marker to move it. Hold and aim positions are from the shoulder: see them in Character."
	set_preview_hint(text)

# Песочница: управление одной строкой — мышь для того, что в руках; все клавиши — в подсказке
func _update_controls_line(label: Label) -> void:
	var held = preview.play.inventory.held_item()
	var all_keys = preview.controls_text(held.data if held else null)
	var lines = all_keys.split("\n")
	var main = lines[1] if lines.size() > 2 else "Click the scene to play: A/D walk, E pick up, I library"
	var text = main + "   ·   all keys ⓘ"
	if label.text != text: label.text = text; label.tooltip_text = all_keys

# Показать спрайт в превью (Texture); editable — область и точку поворота можно править мышью. false — текстуры нет
func show_sprite_in_preview(comp: CustomComponent, editable: bool) -> bool:
	preview_sprite = comp; editing_custom_component = comp if editable else null; active_component = null
	var shown = preview.show_sprite(comp, editable)
	_rebuild_preview_options()
	return shown

# Главный спрайт и точки компонента comp (руки, ствол...); comp = null — без точек
func show_markers_for(comp: CustomComponent):
	var sprite = main_sprite()
	preview_sprite = sprite; editing_custom_component = null; active_component = comp
	if sprite: preview.show_sprite(sprite, false, comp)
	else: preview.clear()
	_rebuild_preview_options()

func _start_area_pick(comp: CustomComponent):
	set_preview_mode(ItemPreview.Mode.TEXTURE)
	if not show_sprite_in_preview(comp, true): return
	preview.start_pick(comp); _update_preview_hint()

func _end_area_pick():
	if preview: preview.cancel_pick(); _update_preview_hint()

# Атлас открывается в превью только для просмотра и замера координат — ни один компонент не меняется
func _on_load_atlas():
	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE; dialog.title = "Open an Image"
	dialog.add_filter("*.png, *.jpg, *.jpeg, *.bmp, *.webp", "Image Files")
	dialog.file_selected.connect(func(path): _preview_texture_in_workspace(path); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	var start_path = current_project.mod_folder if current_project else ""
	_configure_file_dialog(dialog, start_path)

func _preview_texture_in_workspace(image_path: String):
	active_component = null; editing_custom_component = null; preview_sprite = null
	if preview.show_image(image_path):
		_rebuild_preview_options(); set_preview_hint("Looking at " + image_path.get_file())

func _on_clear_sprite():
	active_component = null; editing_custom_component = null; preview_sprite = null
	preview.clear(); _rebuild_preview_options()

func _has_marker_attributes(comp: CustomComponent) -> bool:
	return preview.has_markers(comp)

# Строка состояния в духе мониторов подлодки: сонар слева (пинг при сохранении), подписи зелёным моноширинным
func _build_status_bar() -> Control:
	var bar = UIStyle.panel("StatusBar"); bar.custom_minimum_size.y = 26
	var row = UIStyle.hbox(16); bar.add_child(row)
	row.add_child(UIStyle.margin(2))
	sonar = SonarPing.new(); row.add_child(sonar)
	save_state_label = UIStyle.mono("", 11, UIStyle.ACCENT); save_state_label.name = "SaveState"; row.add_child(save_state_label)
	# Пока читаются предметы игры (несколько секунд при запуске) — сколько уже готово
	var loading = UIStyle.label("", 12, UIStyle.TEXT_2); loading.name = "CatalogProgress"; row.add_child(loading)
	var timer = Timer.new(); timer.wait_time = 0.25; timer.autostart = true; bar.add_child(timer)
	timer.timeout.connect(_update_catalog_progress.bind(loading, timer))
	problems_button = UIStyle.button("", "Open the first problem", _open_first_problem, "FlatButton")
	problems_button.add_theme_color_override("font_color", UIStyle.WARN); problems_button.add_theme_font_size_override("font_size", 12)
	row.add_child(problems_button)
	row.add_child(UIStyle.spacer())
	row.add_child(UIStyle.mono("TEXTURE", 10, UIStyle.MUTED))
	mouse_coord_label = UIStyle.mono("-", 11, UIStyle.ACCENT); row.add_child(mouse_coord_label)
	row.add_child(UIStyle.mono("FROM PIVOT", 10, UIStyle.MUTED))
	mouse_coord_center_label = UIStyle.mono("-", 11, UIStyle.ACCENT); row.add_child(mouse_coord_center_label)
	row.add_child(UIStyle.margin(4))
	return bar

# Диалоги из сцен (новый проект, недавние) сделаны со старыми темами — пусть берут тему окна
func _adopt_theme(node: Node) -> void:
	if (node is Control or node is Window) and node.theme != null and node.theme.resource_path.begins_with("res://Themes/"): node.theme = null
	for child in node.get_children(): _adopt_theme(child)

# ---------- Навигация по страницам ----------

func open_page(page: String, comp: CustomComponent = null):
	if page == "component" and comp == null: page = "overview"
	if not _navigating_history and (page != page_name or comp != page_comp):
		_page_back.append([page_name, _component_path(page_comp) if page_comp else []]); _page_forward.clear()
		if _page_back.size() > 50: _page_back.pop_front()
	page_name = page; page_comp = comp
	_page_path = _component_path(comp) if comp else []
	_rebuild_page()
	page_scroll.scroll_vertical = 0
	sidebar.refresh()

func _rebuild_page():
	_end_area_pick()
	# Поля старой страницы удаляются — их обновлять больше не нужно (вызов функции удалённой формы роняет движок)
	attribute_refreshers.clear()
	for child in page_host.get_children(): child.queue_free()
	match page_name:
		"overview":                                      _page = OverviewPage.new(self)
		"looks":                                         _page = LooksPage.new(self)
		"shop", "crafting", "deconstruction", "physics": _page = SectionPage.new(self, page_name)
		"component":                                     _page = ComponentPage.new(self, page_comp)
	page_host.add_child(_page)
	if page_name != "looks": _preview_for_page()
	_refresh_status()

# Превью для страниц, кроме Looks (та сама открывает выбранный спрайт): главный спрайт и точки компонента
func _preview_for_page():
	var marker_comp = page_comp if page_name == "component" and preview.has_markers(page_comp) else null
	show_markers_for(marker_comp)

func update_ui_from_item(keep_component: bool = false):
	# После отмены/смены предмета старые компоненты больше не принадлежат current_item —
	# превью не должно продолжать писать в них
	active_component = null; editing_custom_component = null; preview_sprite = null
	attribute_refreshers.clear(); _image_cache.clear(); _end_area_pick()
	if page_name == "component":
		page_comp = _component_at(_page_path) if keep_component else null
		if page_comp == null: page_name = "overview"
	looks_index = clampi(looks_index, 0, maxi(current_item.visual_components.size() - 1, 0))
	_rebuild_page(); sidebar.refresh(); _update_window_title()
	_refresh_preview_modes()

# Путь к компоненту: имя массива и номера на каждом уровне — переживает пересоздание компонентов при отмене
func _component_path(comp: CustomComponent) -> Array:
	var chain = component_chain(comp)
	if chain.is_empty(): return []
	var path = [chain[0]]; var siblings: Array = current_item.get(chain[0])
	for c in chain[1]:
		path.append(siblings.find(c)); siblings = c.subcomponents
	return path

func _component_at(path: Array) -> CustomComponent:
	if path.is_empty(): return null
	var siblings: Array = current_item.get(path[0]); var comp: CustomComponent = null
	for i in range(1, path.size()):
		if path[i] < 0 or path[i] >= siblings.size(): return null
		comp = siblings[path[i]]; siblings = comp.subcomponents
	return comp

# [имя массива, [корневой компонент, ..., comp]] или [], если comp не в текущем предмете
func component_chain(comp: CustomComponent) -> Array:
	if comp == null: return []
	for array_name in ItemData.COMPONENT_ARRAYS:
		var chain = _chain_in(current_item.get(array_name), comp)
		if not chain.is_empty(): return [array_name, chain]
	return []

func _chain_in(components: Array, comp: CustomComponent) -> Array:
	for c in components:
		if c == comp: return [c]
		var inner = _chain_in(c.subcomponents, comp)
		if not inner.is_empty(): return [c] + inner
	return []

# ---------- Проблемы предмета (список «готов ли к игре», строка состояния) ----------

func item_problems() -> Array:
	var problems = []
	if current_item.identifier.strip_edges().is_empty():
		problems.append({"page": "overview", "text": "The item has no ID"})
	elif current_project:
		for other in current_project.items:
			if other != current_item and other.identifier == current_item.identifier:
				problems.append({"page": "overview", "text": "Another item already uses the ID \"%s\"" % current_item.identifier}); break
	for i in current_item.visual_components.size():
		var comp = current_item.visual_components[i]
		for warning in _sprite_warnings(comp):
			problems.append({"page": "looks", "index": i, "text": "%s: %s" % [FriendlyNames.sprite_name(comp.component_name), warning]})
	return problems

func _update_catalog_progress(loading: Label, timer: Timer) -> void:
	var catalog = VanillaCatalog.for_folder(game_folder())
	if catalog == null or catalog.is_loaded:
		loading.text = ""
		if catalog: timer.stop()
		return
	loading.text = "Reading the game's items… %d%%" % roundi(catalog.progress * 100.0)

func _refresh_status():
	if not save_state_label: return
	save_state_label.text = "● UNSAVED CHANGES" if _has_unsaved_changes else "● ALL CHANGES SAVED"
	save_state_label.add_theme_color_override("font_color", UIStyle.WARN if _has_unsaved_changes else UIStyle.ACCENT)
	var problems = item_problems()
	problems_button.visible = not problems.is_empty()
	if not problems.is_empty():
		problems_button.text = ("1 problem: " if problems.size() == 1 else "%d problems: " % problems.size()) + problems[0].text
	if sidebar: sidebar.refresh_badges()

func _open_first_problem():
	var problems = item_problems()
	if problems.is_empty(): return
	if problems[0].has("index"): looks_index = problems[0].index
	open_page(problems[0].page)

# ---------- Автодополнение ----------

func _show_full_autocomplete_catalog(line_edit: LineEdit):
	var dialog = _create_styled_acceptdialog("Autocomplete Catalog"," Close ",Vector2(800, 600)); add_child(dialog)
	var main_vbox = VBoxContainer.new(); main_vbox.anchor_right = 1.0; main_vbox.anchor_bottom = 1.0; dialog.add_child(main_vbox)
	var search_line = _create_styled_lineedit("","Type to filter..."); main_vbox.add_child(search_line)
	var tab_container = _create_styled_tabcontainer(12); main_vbox.add_child(tab_container)
	var categories = AUTOCOMPLETE_WORDS.keys(); categories.sort()
	var all_buttons: Array[Button] = []

	for cat_name in categories:
		var scroll = _create_styled_scrollcontainer(); tab_container.add_child(scroll)
		tab_container.set_tab_title(tab_container.get_child_count() - 1, cat_name)

		var grid = HFlowContainer.new()
		grid.size_flags_horizontal =Control.SIZE_EXPAND_FILL
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 4)
		scroll.add_child(grid)

		for word in AUTOCOMPLETE_WORDS[cat_name]:
			var btn = _create_styled_button(word, "", func(): _insert_word_at_cursor(line_edit, word); dialog.queue_free())
			grid.add_child(btn); all_buttons.append(btn)

	search_line.text_changed.connect(func(filter_text: String):
		var filter_lower = filter_text.to_lower()
		for btn in all_buttons: btn.visible = filter_text.is_empty() or filter_lower in btn.text.to_lower())
	dialog.canceled.connect(dialog.queue_free); dialog.confirmed.connect(dialog.queue_free); dialog.popup_centered()

	search_line.grab_focus()

func _insert_word_at_cursor(line_edit: LineEdit, word: String):
	var text = line_edit.text; var caret = line_edit.caret_column
	var word_info = _get_current_word_prefix(text, caret)
	var before = text.substr(0, word_info.start); var after = text.substr(caret)

	line_edit.text = before + word + after; line_edit.caret_column = (before + word).length()
	line_edit.text_changed.emit(line_edit.text)

func _build_autocomplete_list():
	var words = []
	for category in AUTOCOMPLETE_WORDS.values(): for word in category: if word not in words: words.append(word)
	words.sort(); all_autocomplete_words = PackedStringArray(words)

func _setup_autocomplete(line_edit: LineEdit):
	var autocomplete_state = { "matches": [], "current_index": -1, "prefix_start": 0, "prefix_length": 0, "active": false, "original_after": "",}

	line_edit.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey:
			if not event.pressed:return

			if event.keycode == KEY_TAB:
				var current_text = line_edit.text;
				var caret = line_edit.caret_column

				if current_text.is_empty(): return

				if not autocomplete_state.active:
					var word_info = _get_current_word_prefix(current_text, caret)
					var prefix = word_info.prefix

					if prefix.is_empty(): return

					autocomplete_state.matches.clear()
					var prefix_lower = prefix.to_lower()
					for word in all_autocomplete_words:
						if word.to_lower().begins_with(prefix_lower): autocomplete_state.matches.append(word)

					if autocomplete_state.matches.is_empty(): return

					autocomplete_state.current_index = 0
					autocomplete_state.prefix_start = word_info.start
					autocomplete_state.prefix_length = prefix.length()
					autocomplete_state.original_after = current_text.substr(word_info.start + prefix.length())
					autocomplete_state.active = true
				else: autocomplete_state.current_index = (autocomplete_state.current_index + 1) % autocomplete_state.matches.size()

				line_edit.accept_event()
				var completion = autocomplete_state.matches[autocomplete_state.current_index]
				var before = current_text.substr(0, autocomplete_state.prefix_start)

				line_edit.text = before + completion + autocomplete_state.original_after
				line_edit.caret_column = (before + completion).length()
				line_edit.text_changed.emit(line_edit.text)

			elif event.keycode == KEY_SPACE and event.ctrl_pressed:
				if event.shift_pressed: _show_full_autocomplete_catalog(line_edit)
				else: _show_autocomplete_popup(line_edit)
				line_edit.accept_event()
			else:
				if event.keycode not in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META]:
					autocomplete_state.active = false; autocomplete_state.matches.clear())
	line_edit.focus_exited.connect(func(): autocomplete_state.active = false; autocomplete_state.matches.clear())

func _get_current_word_prefix(text: String, caret_pos: int) -> Dictionary:
	var start = caret_pos - 1
	while start >= 0 and not _is_word_separator(text[start]): start -= 1
	start += 1

	var prefix = text.substr(start, caret_pos - start)
	var separator = ""

	if start > 0: separator = text[start - 1]

	return { "prefix": prefix, "start": start, "separator": separator}

func _is_word_separator(char: String) -> bool: return char in [",", " ", "+", ";"]

func _show_autocomplete_popup(line_edit: LineEdit):
	var text = line_edit.text; var caret = line_edit.caret_column
	var word_info = _get_current_word_prefix(text, caret)
	var prefix = word_info.prefix

	if prefix.is_empty(): return

	var prefix_lower = prefix.to_lower()
	var matches: Array[String] = []

	for word in all_autocomplete_words: if word.to_lower().begins_with(prefix_lower): matches.append(word)

	if matches.is_empty(): return

	var popup = PopupMenu.new()
	popup.name = "AutocompletePopup"

	for i in range(matches.size()): popup.add_item(matches[i], i)

	popup.id_pressed.connect(func(id: int):
		var completion = matches[id]; var before = text.substr(0, word_info.start)
		var after = text.substr(caret); line_edit.text = before + completion + after
		line_edit.caret_column = (before + completion).length(); line_edit.text_changed.emit(line_edit.text); popup.queue_free())

	add_child(popup)

	var pos = line_edit.global_position; pos.y += line_edit.size.y; popup.position = pos; popup.popup()

# ---------- Отмена и несохранённые изменения ----------

# Серия правок подряд (набор текста, перетаскивание маркера) складывается в один шаг отмены
func _maybe_take_snapshot():
	_mark_unsaved()
	if _skip_snapshot: return
	_snapshot_timer.start()

func _flush_pending_snapshot():
	if _snapshot_timer.is_stopped(): return
	_snapshot_timer.stop(); undo_redo_manager.take_snapshot(current_item)

# История относится к одному предмету: при смене current_item её нужно начинать заново
func _reset_undo_history():
	_snapshot_timer.stop(); undo_redo_manager.clear()
	undo_redo_manager.set_current_item(current_item)
	if current_item: undo_redo_manager.take_snapshot(current_item)

# Любая правка (и отмена) увеличивает edit_version — по нему песочница перечитывает предметы
var edit_version := 0

func _mark_unsaved():
	edit_version += 1
	if _has_unsaved_changes: return
	_has_unsaved_changes = true; _update_window_title(); _refresh_tabs()

func _mark_saved():
	_has_unsaved_changes = false; _update_window_title(); _refresh_tabs()

func _update_window_title():
	var project_title = current_project.project_name if current_project else "Untitled Project"
	var title = "Abyss Forge - " + project_title
	if current_item and not current_item.item_name.is_empty(): title += " - " + current_item.item_name
	if _has_unsaved_changes: title += " *"
	get_window().title = title
	if breadcrumb_label: breadcrumb_label.text = "%s  /  %s" % [project_title, item_display_name(current_item)]
	_refresh_status()

# action выполняется сразу, если сохранять нечего; иначе сначала спрашиваем: сохранить, не сохранять или отменить
func _confirm_discard_changes(action: Callable):
	if not _has_unsaved_changes: action.call(); return

	var dialog = ConfirmationDialog.new()
	dialog.title = "Unsaved Changes"; dialog.ok_button_text = " Save "
	dialog.dialog_text = "\"%s\" has unsaved changes. Save them first?" % current_project.project_name
	dialog.add_button(" Don't Save ", true, "discard")
	dialog.confirmed.connect(func(): dialog.queue_free(); _on_file_save(action))
	dialog.custom_action.connect(func(_action): dialog.hide(); dialog.queue_free(); action.call())
	dialog.canceled.connect(dialog.queue_free); add_child(dialog); dialog.popup_centered()

func _request_quit():
	_store_session()
	for s in sessions:
		if s.unsaved:
			activate_session(s)
			_confirm_discard_changes(func(): s.unsaved = false; _has_unsaved_changes = false; _request_quit())
			return
	_save_view_state()
	user_settings.open_projects.clear()
	for s in sessions:
		if s.project.project_path != "": user_settings.open_projects.append(s.project.project_path)
	user_settings.save_settings()
	get_tree().quit()

func _notification(what: int):
	# Закрытие окна крестиком тоже проходит через проверку несохранённых изменений (auto_accept_quit выключен в _ready)
	if what == NOTIFICATION_WM_CLOSE_REQUEST: _request_quit()

func _show_message(title: String, text: String):
	var dialog = _create_styled_acceptdialog(title, " OK ", Vector2(460, 170))
	dialog.dialog_text = text; dialog.dialog_autowrap = true
	dialog.confirmed.connect(dialog.queue_free); dialog.canceled.connect(dialog.queue_free)
	add_child(dialog); dialog.popup_centered()

# ---------- Предметы проекта ----------

func item_display_name(item: ItemData) -> String:
	if item == null: return ""
	if not item.item_name.is_empty(): return item.item_name
	if not item.identifier.is_empty(): return item.identifier
	return "Unnamed item"

func _on_item_selected(index: int):
	if not current_project or current_project.items.is_empty(): return
	_flush_pending_snapshot()
	current_project.set_active_item(index)
	current_item = current_project.get_active_item()
	_reset_undo_history()
	update_ui_from_item()

func _on_add_item():
	var new_item = ItemData.new()
	new_item.identifier = _make_unique_identifier("new_item")
	new_item.item_name = ""; new_item.category = ""
	current_project.add_item(new_item)

	var new_index = current_project.items.size() - 1
	current_project.set_active_item(new_index)
	current_item = new_item; _reset_undo_history(); _mark_unsaved()
	page_name = "overview"; update_ui_from_item()

func _on_remove_item():
	if not current_project or current_project.items.size() <= 1: return

	var dialog = ConfirmationDialog.new()
	dialog.title = "Remove Item"; dialog.ok_button_text = " Remove "
	dialog.dialog_text = "Remove \"%s\"? This can't be undone." % current_item.identifier
	dialog.confirmed.connect(func(): _remove_active_item(); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free); add_child(dialog); dialog.popup_centered()

func _remove_active_item():
	var idx = current_project.active_item_index; current_project.remove_item(idx)
	current_item = current_project.get_active_item()
	_reset_undo_history(); _mark_unsaved(); update_ui_from_item()

func _on_duplicate_item():
	if not current_project: return

	var source = current_project.get_active_item(); var copy = source.deep_copy()
	copy.identifier = _make_unique_identifier(source.identifier + "_copy"); copy.item_name = source.item_name + ""

	current_project.add_item(copy); current_project.set_active_item(current_project.items.size() - 1)
	current_item = copy; _reset_undo_history(); _mark_unsaved(); update_ui_from_item()

# Папка игры — одна на всё приложение (Options), не у проекта
func game_folder() -> String:
	return user_settings.barotrauma_path if user_settings else ""

func set_game_folder(path: String) -> void:
	user_settings.barotrauma_path = path; user_settings.save_settings()
	current_project.game_folder = path
	for s in sessions: s.project.game_folder = path
	apply_look()
	_refresh_preview_modes(); refresh_home()

# ---------- Options и вид окна ----------

func show_options(need_game := false) -> void:
	for c in get_children():
		if c is OptionsWindow and not c.is_queued_for_deletion(): c.grab_focus(); return
	var window = OptionsWindow.new(self, need_game)
	add_child(window); window.open()

func apply_look() -> void:
	theme = UIStyle.rebuild(game_folder(), user_settings.game_look)
	_refresh_tabs()

# Другая цветовая тема: палитра, тема Godot, страница и список — сразу; остальное — при следующем открытии
func apply_theme(name: String) -> void:
	user_settings.theme_name = name; user_settings.save_settings()
	UIStyle.set_palette(name)
	apply_look()
	if current_item: _rebuild_page()
	if sidebar: sidebar.refresh()
	refresh_home()

# Острые или скруглённые углы: тема и страницы — сразу (как при смене темы)
func apply_corners(sharp: bool) -> void:
	user_settings.sharp_corners = sharp
	UIStyle.sharp_corners = sharp
	apply_theme(user_settings.theme_name)

# Размер интерфейса — размер шрифтов (UIStyle.fs), окно не масштабируется: так текст всегда целых пикселей и чёткий.
# Меняется сразу: тема заново, а у уже созданных элементов их свои размеры пересчитываются
func apply_ui_scale() -> void:
	if not _is_headless(): get_window().content_scale_factor = 1.0
	if is_equal_approx(UIStyle.text_scale, user_settings.ui_scale): return
	UIStyle.text_scale = user_settings.ui_scale
	theme = UIStyle.rebuild(game_folder(), user_settings.game_look)
	UIStyle.scale_fonts_in_tree(self)

func apply_sandbox_sounds() -> void:
	if preview and preview.effects: preview.effects.sound_on = user_settings.sandbox_sounds
	if preview_options and preview.mode == ItemPreview.Mode.CHARACTER: _rebuild_preview_options()

# Своя рамка окна (заголовок с меню и вкладками) или системная
func apply_window_frame() -> void:
	var custom = user_settings.custom_frame and not _is_headless()
	if not _is_headless(): get_window().borderless = custom
	if title_bar: title_bar.set_frame(custom)

# ---------- Главный экран и вкладки проектов ----------

func show_home() -> void:
	_flush_pending_snapshot(); _store_session()
	_set_home(true)

func _set_home(on: bool) -> void:
	home_shown = on
	home.visible = on
	for part in [_body, _status_bar, _main_row]: part.visible = not on
	if on: home.refresh()
	_refresh_tabs(); _update_window_title()
	update_menu_music()

func refresh_home() -> void:
	if home and home.visible: home.refresh()

func _refresh_tabs() -> void:
	if title_bar: title_bar.refresh_tabs(sessions, _session, home_shown)

func _new_undo_manager() -> UndoRedoManager:
	var manager = UndoRedoManager.new()
	manager.history_changed.connect(func(can_undo, can_redo):
		if manager == undo_redo_manager and undo_button: undo_button.disabled = not can_undo; redo_button.disabled = not can_redo)
	return manager

# ---------- Запомнить вид проекта: предмет, страницу, превью, ширину панелей ----------

static func _view_state_path(project_path: String) -> String:
	return "user://project_state".path_join(project_path.md5_text() + ".json")

func view_state() -> Dictionary:
	return {"item": current_project.active_item_index, "page": page_name, "page_path": _component_path(page_comp) if page_comp else [],
		"looks_index": looks_index, "preview_mode": preview.mode, "split": _body.split_offset if _body else 0}

func apply_view_state(state: Dictionary) -> void:
	var index = int(state.get("item", current_project.active_item_index))
	if index >= 0 and index < current_project.items.size() and index != current_project.active_item_index: _on_item_selected(index)
	looks_index = int(state.get("looks_index", 0))
	var path: Array = state.get("page_path", [])
	var comp = _component_at(path) if not path.is_empty() else null
	var page = str(state.get("page", "overview"))
	if page == "component" and comp == null: page = "overview"
	open_page(page, comp)
	var mode = int(state.get("preview_mode", preview.mode))
	if mode != preview.mode and preview.mode_unavailable_reason(mode) == "": set_preview_mode(mode)
	if _body and state.has("split"): _body.split_offset = int(state.split)

func _save_view_state() -> void:
	if _is_headless() or current_project == null or current_project.project_path == "": return
	DirAccess.make_dir_recursive_absolute("user://project_state")
	var f = FileAccess.open(_view_state_path(current_project.project_path), FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(view_state()))

func _restore_view_state() -> void:
	if _is_headless() or current_project == null or current_project.project_path == "": return
	var path = _view_state_path(current_project.project_path)
	if not FileAccess.file_exists(path): return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary: apply_view_state(data)

# ---------- Звуки интерфейса, музыка, подсказки ----------

# Каждая кнопка щёлкает звуком игры: флажок — TickBox, меню — PopupMenu, остальное — Select
func _on_node_added(node: Node) -> void:
	if node is CheckBox or node is CheckButton: node.toggled.connect(func(_on): _ui_sound("gui_tickbox"))
	elif node is BaseButton: node.pressed.connect(func(): _ui_sound("gui_popupmenu" if node.theme_type_variation == "MenuBarButton" and node.get_child_count() > 0 and node.get_child(0) is PopupMenu else "gui_select"))

func _ui_sound(tag: String) -> void:
	if ui_audio and user_settings.ui_sounds: ui_audio.play_ui(tag)

# Музыка главного меню игры, тихо и плавно, пока открыт главный экран
func update_menu_music() -> void:
	if _is_headless(): return
	var want = home_shown and user_settings.menu_music
	if want and _music == null:
		var stream = load_audio_stream("Content/Sounds/Music/Main Menu Music.ogg")
		if stream == null: return
		if stream is AudioStreamOggVorbis: stream.loop = true
		_music = AudioStreamPlayer.new(); _music.stream = stream; _music.volume_db = -40.0
		add_child(_music); _music.play()
		create_tween().tween_property(_music, "volume_db", -14.0, 2.0)
	elif not want and _music:
		var player = _music; _music = null
		var tween = create_tween(); tween.tween_property(player, "volume_db", -40.0, 0.8)
		tween.finished.connect(player.queue_free)

# Короткая подсказка внизу окна, сама исчезает
func toast(text: String) -> void:
	if _toast: _toast.queue_free()
	_toast = PanelContainer.new(); _toast.theme_type_variation = "Card"; _toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var label = UIStyle.label(text, 13); label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; label.custom_minimum_size.x = 380
	_toast.add_child(label); _toast.name = "Toast"
	add_child(_toast)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 48)
	_toast.modulate.a = 0.0
	var tween = _toast.create_tween()
	tween.tween_property(_toast, "modulate:a", 1.0, 0.2)
	tween.tween_interval(4.0)
	tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tween.finished.connect(_toast.queue_free)

# ---------- Перетаскивание файлов в окно ----------

# Проект (.tres) — открыть; XML — импорт; картинка — в поле под мышью или текстурой спрайта; звук — в поле или звуком части
func _on_files_dropped(files: PackedStringArray) -> void:
	if not _session.is_empty() and _library and _library.tab == "assets" and _library.has_point(get_global_mouse_position()):
		assets_panel.add_files(Array(files).filter(func(f): return f.get_extension().to_lower() not in ["tres", "xml"]))
		return
	for raw in files:
		var path = raw.replace("\\", "/")
		match path.get_extension().to_lower():
			"tres": open_project_path(path)
			"xml":
				if home_shown or _session.is_empty(): _new_blank_project("Imported Items")
				_show_import_options_dialog(path)
			"png", "jpg", "jpeg", "webp", "bmp": _drop_image(path)
			"ogg", "wav", "mp3": _drop_sound(path)
			_: toast("Can't use %s here. Drop images, sounds, XML files or projects." % path.get_file())

func _hovered_field() -> LineEdit:
	var hovered = get_viewport().gui_get_hovered_control() if get_viewport().has_method("gui_get_hovered_control") else null
	return hovered if hovered is LineEdit and hovered.editable else null

func _drop_image(path: String) -> void:
	if _session.is_empty(): toast("Open or create a project first, then drop the image on it."); return
	var rel = import_reference(path)
	var field = _hovered_field()
	if field:
		field.text = rel; field.text_changed.emit(rel); toast("Set to %s" % path.get_file()); return
	use_texture_as_sprite(rel, path.get_file())

# Текстура (asset://… или Content/…) — картинкой главного спрайта предмета
func use_texture_as_sprite(rel: String, label: String) -> void:
	var sprite = current_item.get_visual_component_by_name("Sprite")
	if sprite == null:
		sprite = CustomComponent.new(); sprite.component_name = "Sprite"
		current_item.visual_components.append(sprite)
	_set_sprite_attribute(sprite, "texture", rel)
	update_ui_from_item(true)
	toast("The item's sprite now uses %s. Pick the area on the Looks page." % label)

func _drop_sound(path: String) -> void:
	if _session.is_empty(): toast("Open or create a project first, then drop the sound on it."); return
	var rel = import_reference(path)
	var field = _hovered_field()
	if field:
		field.text = rel; field.text_changed.emit(rel); toast("Set to %s" % path.get_file()); return
	if page_name == "component" and page_comp:
		var sound = add_part(page_comp, "Sound", {"file": rel, "type": "OnUse", "range": "1000"})
		open_page("component", sound)
		toast("Added %s as a sound that plays when the item is used." % path.get_file())
	else:
		toast("Drop a sound on a sound field, or open the part that should play it (a gun, an effect…).")

# ---------- Assets и Export Mod ----------

# Файл с компьютера → ссылка для атрибута: файлы игры остаются Content/…, остальное — в Assets проекта (asset://имя)
func import_reference(path: String) -> String:
	path = path.replace("\\", "/")
	var content = game_folder().path_join("Content")
	if game_folder() != "" and path.begins_with(content + "/"): return "Content/" + path.trim_prefix(content + "/")
	var asset = current_project.add_asset(path)
	_mark_unsaved(); refresh_assets()
	return asset.ref_string()

func refresh_assets() -> void:
	if assets_panel and assets_panel.is_visible_in_tree(): assets_panel.refresh()

# Library под списком предметов: предметы игры и проекта (тянуть в песочницу и рецепты) и Assets проекта
func library() -> LibraryPanel:
	return _library

func toggle_library(tab := "") -> void:
	library().toggle(tab)

func set_assets_visible(on: bool, _remember := true) -> void:
	if on: library().open("assets")
	elif _library and _library.visible and _library.tab == "assets": _library.close()

# File → Preview XML: XML открытой части в своём окне
func xml_window() -> XmlWindow:
	if _xml_window == null or not is_instance_valid(_xml_window) or _xml_window.is_queued_for_deletion():
		_xml_window = XmlWindow.new(self); _xml_window.visible = false; add_child(_xml_window)
	return _xml_window

func show_xml_preview() -> void:
	if _session.is_empty(): return
	xml_window().toggle()

# Старые вкладки справа: XML и Assets теперь в окнах
func set_side_tab(tab: String) -> void:
	match tab:
		"xml": xml_window().open()
		"assets": library().open("assets")

# Назад / вперёд по открытым страницам (Alt+← / Alt+→)
func page_history(back: bool) -> void:
	var from = _page_back if back else _page_forward
	var to = _page_forward if back else _page_back
	if from.is_empty(): return
	to.append([page_name, _component_path(page_comp) if page_comp else []])
	var entry = from.pop_back()
	_navigating_history = true
	open_page(entry[0], _component_at(entry[1]) if not entry[1].is_empty() else null)
	_navigating_history = false

func show_balance() -> void:
	if _session.is_empty(): return
	var window = BalanceWindow.new(self); add_child(window); window.open()

# Заготовки: новый предмет (или первый предмет нового проекта)
func show_templates(replace_blank := false) -> void:
	if _session.is_empty() or _is_headless(): return
	var window = TemplatesWindow.new(self, replace_blank); add_child(window); window.open()

func show_item_wizard() -> void:
	if _session.is_empty() or _is_headless(): return
	var window = ItemWizard.new(self); add_child(window); window.open()

func new_project_from_template() -> void:
	_new_blank_project("New Project")
	var window = TemplatesWindow.new(self, true); add_child(window); window.open()

# ---------- Поиск по всему, поиск использований, буфер частей, режим фокуса ----------

func show_palette() -> void:
	for c in get_children():
		if c is CommandPalette and not c.is_queued_for_deletion(): c.close()
	var palette = CommandPalette.new(self)
	add_child(palette); palette.open()

func _typing() -> bool:
	var focus = get_viewport().gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit

# Фокус: только страница и превью (без списка предметов справа и строки состояния)
func toggle_focus_mode() -> void:
	focus_view = not focus_view
	_side_column.visible = not focus_view
	_status_bar.visible = not focus_view and not home_shown
	toast("Focus mode — press F11 to leave." if focus_view else "Focus mode off.")

# Открыть часть и показать в ней настройку: прокрутить к строке и подсветить её
func open_setting(comp: CustomComponent, attr: String) -> void:
	open_page("component", comp)
	await get_tree().process_frame
	for form in page_host.find_children("*", "PropertyForm", true, false):
		if form.comp != comp or not form.has_property(attr): continue
		var row: Control = form.rows[attr.to_lower()].panel
		form.reveal(attr)
		await get_tree().process_frame
		page_scroll.ensure_control_visible(row)
		row.modulate = Color(1.6, 2.0, 1.7)
		row.create_tween().tween_property(row, "modulate", Color.WHITE, 1.2)
		return

func copy_game_item_into_project(item: ItemData) -> void:
	var catalog = VanillaCatalog.for_folder(game_folder())
	var copy = item.deep_copy()
	copy.identifier = _make_unique_identifier(item.identifier, catalog.identifiers() if catalog else {})
	copy.item_name = catalog.display_name(item) if catalog else item.item_name
	add_project_item(copy)
	toast("Copied %s into the project as %s." % [copy.item_name, copy.identifier])

# Где упоминается ID или тег — во всех открытых проектах
func find_usages(identifier: String) -> Array:
	_store_session()
	var key = identifier.strip_edges().to_lower()
	var results = []
	if key == "": return results
	for s in sessions:
		for it in s.project.items:
			for array_name in ItemData.COMPONENT_ARRAYS:
				for comp in it.get(array_name): _scan_usages(s, it, comp, key, results)
	var rows = results.map(func(r): return {"text": "%s — %s" % [item_display_name(r.item), FriendlyNames.part_title(r.comp) if r.comp != r.item.get_general_component() else "Item settings"],
		"sub": "%s · %s=\"%s\"" % [r.session.project.project_name, r.attr, str(r.comp.attributes[r.attr])],
		"go": func(): activate_session(r.session); go_to(r.item, "component" if r.comp != r.item.get_general_component() else "overview", r.comp)})
	_show_list_window("Where \"%s\" is used" % identifier, rows, "Nothing in the open projects mentions \"%s\"." % identifier)
	return results

func _scan_usages(s: Dictionary, item: ItemData, comp: CustomComponent, key: String, out: Array) -> void:
	var own = comp == item.get_general_component() and item.identifier.to_lower() == key
	for attr in comp.attributes:
		if own: break
		var values = Array(str(comp.attributes[attr]).to_lower().split(",")).map(func(v): return v.strip_edges())
		if key in values: out.append({"session": s, "item": item, "comp": comp, "attr": attr})
	for sub in comp.subcomponents: _scan_usages(s, item, sub, key, out)

func _show_list_window(title_text: String, rows: Array, empty_text: String) -> void:
	var window = PickerWindow.new(); window._init_window(title_text, Vector2i(620, 440)); window.name = "ListWindow"
	var scroll = ScrollContainer.new(); scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	window.set_content(scroll)
	var col = UIStyle.vbox(6); col.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.add_child(col)
	if rows.is_empty(): col.add_child(UIStyle.muted(empty_text, 13))
	for r in rows:
		var row = UIStyle.hbox(8); col.add_child(row)
		var texts = UIStyle.vbox(0); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; row.add_child(texts)
		texts.add_child(UIStyle.label(r.text, 13))
		texts.add_child(UIStyle.mono(r.sub, 11))
		row.add_child(UIStyle.button("Go there", "", func(): window.close(); r.go.call(), "AccentLink"))
	add_child(window); window.open()

# Копировать часть (и файлы Assets, на которые она ссылается); в буфер обмена системы — её XML
func copy_part(comp: CustomComponent) -> void:
	if comp == null: return
	var assets = {}
	_collect_asset_refs(comp, assets)
	part_clipboard = {"comp": comp.deep_copy(), "assets": assets, "from": current_project}
	DisplayServer.clipboard_set(XMLGenerator._generate_custom_component_xml(comp, ""))
	toast("Copied %s. Paste it with Ctrl+V on another part or item — in any open project." % FriendlyNames.part_title(comp))

func _collect_asset_refs(comp: CustomComponent, out: Dictionary) -> void:
	for key in comp.attributes:
		var value = str(comp.attributes[key])
		if value.begins_with(AssetEntry.PREFIX):
			var asset = current_project.find_asset(value.trim_prefix(AssetEntry.PREFIX))
			if asset: out[value] = asset
	for sub in comp.subcomponents: _collect_asset_refs(sub, out)

# Вставить: на странице части — внутрь неё, иначе — поведением предмета. Файлы Assets приезжают вместе с ней
func paste_part(into: CustomComponent = null, index := -1, open_after := true) -> CustomComponent:
	if part_clipboard.is_empty(): toast("Nothing copied yet. Open a part and press Ctrl+C."); return null
	if _session.is_empty(): return null
	var copy: CustomComponent = part_clipboard.comp.deep_copy()
	if part_clipboard.from != current_project:
		for ref in part_clipboard.assets:
			var source: AssetEntry = part_clipboard.assets[ref]
			var here = current_project.find_asset(source.name)
			if here and here.source_path == source.source_path and here.embedded == source.embedded: continue
			var added = AssetEntry.new(); added.name = current_project.unique_asset_name(source.name)
			added.source_path = source.source_path; added.embedded = source.embedded; added.data = source.data
			current_project.assets.append(added)
			if added.name != source.name: _rename_ref_in(copy, ref, added.ref_string())
	if into:
		if index < 0 or index >= into.subcomponents.size(): into.subcomponents.append(copy)
		else: into.subcomponents.insert(index, copy)
	elif page_name == "component" and page_comp: page_comp.add_subcomponent(copy)
	else: current_item.add_custom_component(copy)
	_maybe_take_snapshot(); refresh_assets()
	if open_after: open_page("component", copy)
	toast("Pasted %s." % FriendlyNames.part_title(copy))
	return copy

func _rename_ref_in(comp: CustomComponent, old_ref: String, new_ref: String) -> void:
	for key in comp.attributes.keys():
		if str(comp.attributes[key]) == old_ref: comp.attributes[key] = new_ref
	for sub in comp.subcomponents: _rename_ref_in(sub, old_ref, new_ref)

# Перейти к месту: предмет проекта, его страница или часть
func go_to(item: ItemData, page: String, comp: CustomComponent = null) -> void:
	var index = current_project.items.find(item)
	if index >= 0 and index != current_project.active_item_index: _on_item_selected(index)
	if page == "component" and comp: open_page("component", comp)
	elif page != "": open_page(page)

# ---------- Test in Game ----------
# Первый раз за сессию — окно Export Mod (видно, куда и что запишется), потом — тихо: мод пересобирается,
# включается в списке модов игры и игра запускается (если уже запущена — только обновляется мод)
func test_in_game() -> void:
	if _session.is_empty(): _launch_game(); return
	if game_folder() == "": _show_message("Game Not Found", "Set the Barotrauma folder first: Options > Barotrauma."); return
	_flush_pending_snapshot()
	if current_project.mod_folder == "" or not _session.get("tested", false):
		var window = ExportModWindow.new(self); window.after_export = _after_test_export
		add_child(window); window.open(); return
	if export_quietly(): _after_test_export()

# Пересобрать мод в его папке без вопросов (без резервной копии, чужие файлы мода остаются)
func export_quietly() -> bool:
	var the_plan = ModExporter.plan(current_project, current_project.mod_folder, game_folder())
	if not the_plan.ok: toast(the_plan.error); return false
	var result = ModExporter.run(current_project, the_plan, false, true)
	if not result.ok: _show_message("Export Failed", result.message); return false
	if result.get("repointed", 0) > 0: _mark_unsaved()
	refresh_assets()
	return true

func _after_test_export() -> void:
	_session["tested"] = true
	var problem = GameLauncher.enable_mod(game_folder(), current_project.mod_folder, current_project.mod_name)
	if problem != "": _show_message("Test in Game", problem); return
	if GameLauncher.game_running():
		toast("Mod updated. Barotrauma is already running: start a new round (or reload the sub) to see the changes.")
		return
	toast("Mod exported and turned on. Starting Barotrauma…")
	_launch_game()

# Конструктор эффекта; без части — в открытую часть, если ей можно эффекты
func show_effect_builder(parent: CustomComponent = null) -> void:
	if _session.is_empty(): toast("Open a project first."); return
	if parent == null: parent = page_comp
	if parent == null or not PropertySchema.children_of(parent.component_name).any(func(c): return FriendlyNames.canonical(c.name) == "StatusEffect"):
		toast("Open a part that can have effects first (for example Holdable, Projectile or Wearable)."); return
	var window = EffectBuilder.new(self, parent)
	add_child(window); window.open()

# Знакомство с редактором (первый открытый проект; ещё раз — из Options)
func show_tour(auto := false) -> Tour:
	if auto and user_settings.tour_done: return null
	if _session.is_empty(): toast("Open a project first: the tour walks through its window."); return null
	for c in get_children():
		if c is Tour and not c.is_queued_for_deletion(): return c   # уже идёт (два проекта открылись разом)
	var tour = Tour.new(self); add_child(tour)
	return tour

# Запись песочницы (кнопка Record в настройках Character)
var recorder: Recorder

func toggle_recording() -> void:
	if recorder == null:
		recorder = Recorder.new(); recorder.name = "Recorder"; add_child(recorder)
		recorder.on_stopped = func(_folder, message): toast(message); _rebuild_preview_options()
	if recorder.recording: recorder.stop()
	else:
		recorder.start(preview); toast("Recording the preview (up to %d s). Press Stop to save." % int(Recorder.MAX_SECONDS))
		_rebuild_preview_options()

func show_find_replace(start := "") -> void:
	if _session.is_empty(): toast("Open a project first."); return
	_flush_pending_snapshot()
	var window = FindReplace.new(self, start if start != "" else current_item.identifier)
	add_child(window); window.open()

func show_mod_scan() -> void:
	if _session.is_empty(): toast("Open a project first."); return
	if game_folder() == "": _show_message("Game Not Found", "Set the Barotrauma folder first: Options > Barotrauma."); return
	var window = ModScan.ScanWindow.new(self)
	add_child(window); window.open()

func show_texts() -> void:
	if _session.is_empty(): toast("Open a project first."); return
	var window = TextsWindow.new(self)
	add_child(window); window.open()

func show_export_mod() -> void:
	if _session.is_empty(): toast("Open a project first."); return
	_flush_pending_snapshot()
	var window = ExportModWindow.new(self)
	add_child(window); window.open()

# Пустой проект «на месте», пока ни одного не открыто (главный экран)
func _set_placeholder() -> void:
	current_project = ProjectData.new(); current_project.project_name = "Untitled Project"
	var first_item = ItemData.new(); first_item.identifier = "new_item"; first_item.item_name = ""
	current_project.add_item(first_item); current_item = first_item
	current_project.game_folder = game_folder()
	undo_redo_manager = _new_undo_manager(); _has_unsaved_changes = false
	page_name = "overview"; page_comp = null; _page_path = []

func _session_index(s: Dictionary) -> int:
	for i in sessions.size():
		if is_same(sessions[i], s): return i
	return -1

# Запомнить состояние открытой вкладки перед переходом на другую
func _store_session() -> void:
	if _session.is_empty(): return
	_save_view_state()
	_session.project = current_project; _session.item = current_item; _session.undo = undo_redo_manager
	_session.unsaved = _has_unsaved_changes; _session.page = page_name
	_session.page_path = _component_path(page_comp) if page_comp else []; _session.looks_index = looks_index

# Новая вкладка для проекта (сам проект заполняют вызывающие: предмет, страницу)
func _open_session(project: ProjectData) -> void:
	_flush_pending_snapshot(); _store_session()
	var s = {"project": project, "item": null, "undo": _new_undo_manager(), "unsaved": false, "page": "overview", "page_path": [], "looks_index": 0}
	sessions.append(s); _session = s
	current_project = project; undo_redo_manager = s.undo; _has_unsaved_changes = false
	project.game_folder = game_folder()
	if current_project.items.is_empty(): current_project.items.append(ItemData.new())
	current_item = current_project.get_active_item() if current_project.get_active_item() else current_project.items[0]
	s.item = current_item
	_set_home(false)

func activate_session(s: Dictionary) -> void:
	if _session_index(s) < 0: return
	if is_same(s, _session) and not home_shown: return
	_flush_pending_snapshot(); _store_session()
	_session = s
	current_project = s.project; current_item = s.item; undo_redo_manager = s.undo; _has_unsaved_changes = s.unsaved
	page_name = s.page; _page_path = s.page_path; looks_index = s.looks_index
	current_project.game_folder = game_folder()
	_thumb_cache.clear()
	_set_home(false)
	update_ui_from_item(true)
	undo_button.disabled = not undo_redo_manager.can_undo(); redo_button.disabled = not undo_redo_manager.can_redo()
	refresh_assets()

# Закрыть вкладку: несохранённое — сначала спросить
func close_session(s: Dictionary) -> void:
	if _session_index(s) < 0: return
	activate_session(s)
	_save_view_state()
	_confirm_discard_changes(func(): _remove_session(s))

func _remove_session(s: Dictionary) -> void:
	var i = _session_index(s)
	if i < 0: return
	sessions.remove_at(i)
	if is_same(s, _session):
		_session = {}
		if sessions.is_empty():
			_set_placeholder(); _reset_undo_history(); update_ui_from_item(); _set_home(true)
		else: activate_session(sessions[mini(i, sessions.size() - 1)])
	_refresh_tabs()

# Открыть проект по пути: уже открыт — перейти на его вкладку
func open_project_path(path: String) -> void:
	for s in sessions:
		if s.project.project_path == path: activate_session(s); return
	if not FileAccess.file_exists(path):
		user_settings.remove_recent_project(path); refresh_home()
		_show_message("Project Not Found", "The project file isn't there anymore:\n%s" % path); return
	_on_project_opened(path)

func _new_blank_project(project_name := "New Project") -> void:
	var project = ProjectData.new(); project.project_name = project_name
	_on_project_created(project)

# С главного экрана: новый проект из файла XML / из предмета игры
func import_xml_as_project() -> void:
	_new_blank_project("Imported Items")
	_on_import_xml()

func vanilla_item_as_project() -> void:
	_new_blank_project("New Project")
	show_vanilla_browser()

# Добавить готовый предмет в проект и открыть его
func add_project_item(item: ItemData):
	current_project.add_item(item)
	current_project.set_active_item(current_project.items.size() - 1)
	current_item = item; _reset_undo_history(); _mark_unsaved()
	page_name = "overview"; update_ui_from_item()

# Список предметов игры: выбрать и добавить копию в проект
func show_vanilla_browser():
	var catalog = VanillaCatalog.for_folder(game_folder())
	if catalog == null:
		_show_message("Game Folder Not Set", "Set the Barotrauma folder first: Project > Edit Barotrauma Path...")
		return
	var dialog = VanillaBrowser.new(self, catalog)
	add_child(dialog); dialog.open()

# Два предмета с одним identifier игра не различает — подбираем свободный: base, base_2, base_3...
# also_taken — ещё занятые ID (например, предметы самой игры)
func _make_unique_identifier(base: String, also_taken := {}) -> String:
	var taken = also_taken.duplicate()
	for item in current_project.items: taken[item.identifier] = true
	if not taken.has(base): return base
	var n = 2
	while taken.has("%s_%d" % [base, n]): n += 1
	return "%s_%d" % [base, n]

# Имя, ID или категория изменились на странице Overview
func on_identity_changed():
	sidebar.refresh(); _update_window_title(); _maybe_take_snapshot()

# ---------- Меню ----------

func _setup_menu_bar():
	for child in menu_bar.get_children(): child.queue_free()

	var file_popup = PopupMenu.new(); file_popup.name = "File"
	file_popup.add_item("New Project...\t Ctrl+N", 0); file_popup.add_item("Open Project...\t Ctrl+O", 1)

	var recent_submenu = PopupMenu.new(); recent_submenu.name = "OpenRecent"
	recent_submenu.id_pressed.connect(_on_recent_project_selected)
	file_popup.add_child(recent_submenu); file_popup.add_submenu_item("Open Recent", "OpenRecent", 5)

	file_popup.add_item("Save Project\t Ctrl+S", 2)
	file_popup.add_item("Save Project As...\t Ctrl+Shift+S", 3)
	file_popup.add_separator()
	file_popup.add_item("Preview XML...\t Ctrl+Shift+X", 15)
	file_popup.add_item("Library: Items & Assets...\t Ctrl+L", 16)
	file_popup.add_separator()
	file_popup.add_item("Export XML...\t Ctrl+E", 10)
	file_popup.add_item("New Item from a Template...", 14)
	file_popup.add_item("Export Mod...\t Ctrl+Shift+E", 13)
	file_popup.add_item("Import XML...\t Ctrl+I", 11)
	file_popup.add_item("Add Item from the Game...", 12)
	file_popup.add_separator()
	file_popup.add_item("Close Project\t Ctrl+W", 6)
	file_popup.add_item("Home", 7)
	file_popup.add_item("Options...\t Ctrl+,", 8)
	file_popup.add_item("Exit\t Alt+F4", 4)
	file_popup.id_pressed.connect(_on_file_menu_pressed)

	_add_menu(file_popup)

	var project_popup = PopupMenu.new(); project_popup.name = "Project"
	project_popup.add_item("Barotrauma Folder (Options)...", 100)
	project_popup.add_item("Edit Mod Path...", 101)
	project_popup.add_separator()
	project_popup.add_item("Open Mod Folder", 102)
	project_popup.add_item("Open Game Folder", 103)
	project_popup.add_item("Open Content Folder", 104)
	project_popup.add_separator()
	project_popup.add_item("Project Settings...", 105)
	project_popup.add_item("Test in Game\t Ctrl+Shift+R", 108)
	project_popup.add_item("Launch Game", 106)
	project_popup.add_item("Texts and Translations...", 109)
	project_popup.add_item("Check Other Installed Mods...", 110)
	project_popup.add_separator()
	project_popup.add_item("Balance of All Items...\t Ctrl+B", 107)
	project_popup.id_pressed.connect(_on_project_menu_pressed)
	_add_menu(project_popup)

	var edit_popup = PopupMenu.new(); edit_popup.name = "Edit"
	edit_popup.add_item("Undo\t Ctrl+Z", 200)
	edit_popup.add_item("Redo\t Ctrl+Y", 201)
	edit_popup.add_separator()
	edit_popup.add_item("New Item", 207)
	edit_popup.add_item("Duplicate Item\t Ctrl+D", 202)
	edit_popup.add_item("Delete Item\t Del", 203)
	edit_popup.add_separator()
	edit_popup.add_item("Next Item\t Ctrl+Tab", 204)
	edit_popup.add_item("Previous Item\t Ctrl+Shift+Tab", 205)
	edit_popup.add_separator()
	edit_popup.add_item("Find and Replace...\t Ctrl+H", 208)
	edit_popup.add_item("Keyboard Shortcuts...\t Ctrl+Shift+H", 206)
	edit_popup.id_pressed.connect(_on_edit_menu_pressed)

	_add_menu(edit_popup)

	_update_recent_menu(file_popup.get_node("OpenRecent"))

func _recent_menu() -> PopupMenu:
	return menu_bar.get_node("File/File/OpenRecent")

# Пункт меню в заголовке — кнопка (как Options и вкладки проектов), меню раскрывается под ней
func _add_menu(popup: PopupMenu) -> void:
	var b = UIStyle.button(popup.name, "", null, "MenuBarButton"); b.name = popup.name
	b.custom_minimum_size.y = TitleBar.ITEM_HEIGHT; b.size_flags_vertical = Control.SIZE_SHRINK_CENTER; b.focus_mode = Control.FOCUS_NONE
	b.add_child(popup)
	b.pressed.connect(func(): popup.popup(Rect2i(Vector2i(b.global_position + Vector2(0, b.size.y + 2)), Vector2i.ZERO)))
	menu_bar.add_child(b)

func _update_recent_menu(recent_menu: PopupMenu):
	recent_menu.clear(); user_settings.clear_missing_recent_projects()

	if user_settings.recent_projects.is_empty():
		recent_menu.add_item("(No recent projects)"); recent_menu.set_item_disabled(0, true); return

	for i in range(user_settings.recent_projects.size()):
		var path = user_settings.recent_projects[i]; var display_name = path.get_file().get_basename()
		recent_menu.add_item(display_name, i); recent_menu.set_item_tooltip(i, path)

	recent_menu.add_separator()
	recent_menu.add_item("Clear Recently Opened", user_settings.recent_projects.size())
	recent_menu.add_item("Show All Recent...", user_settings.recent_projects.size() + 1)

func _on_recent_project_selected(id: int):
	var recent_menu = _recent_menu()

	if id == user_settings.recent_projects.size():
		user_settings.recent_projects.clear(); user_settings.save_settings(); _update_recent_menu(recent_menu)
	elif id == user_settings.recent_projects.size() + 1: _show_recent_projects_dialog()
	else:
		var path = user_settings.recent_projects[id]
		if FileAccess.file_exists(path):
			_confirm_discard_changes(func():
				_on_project_opened(path); user_settings.add_recent_project(path); _update_recent_menu(recent_menu))
		else: user_settings.remove_recent_project(path); _update_recent_menu(recent_menu)

func _show_recent_projects_dialog():
	var dialog = load("res://Scenes/RecentProjectsDialog.tscn").instantiate()
	_adopt_theme(dialog); add_child(dialog); dialog.setup(user_settings)
	dialog.project_selected.connect(func(path): _confirm_discard_changes(func():
		_on_project_opened(path); user_settings.add_recent_project(path)
		_update_recent_menu(_recent_menu())))
	dialog.browse_requested.connect(_on_file_open); dialog.popup_centered()

func _on_edit_menu_pressed(id: int):
	match id:
		208: show_find_replace()
		200: _undo()
		201: _redo()
		202: _on_duplicate_item()
		203: _on_remove_item()
		204: _switch_to_next_item(false)
		205: _switch_to_next_item(true)
		206: _show_shortcuts_dialog()
		207: _on_add_item()

func _show_shortcuts_dialog():
	var dialog = _create_styled_acceptdialog("Keyboard Shortcuts"," Close ",Vector2(500, 420)); add_child(dialog)

	var scroll = _create_styled_scrollcontainer(); dialog.add_child(scroll)

	var grid = GridContainer.new(); grid.columns = 2; grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 40); grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)

	var shortcuts = [["New Project", "Ctrl+N"],["Open Project", "Ctrl+O"],["Save Project", "Ctrl+S"],
		["Save Project As", "Ctrl+Shift+S"],["Export XML", "Ctrl+E"],["Import XML", "Ctrl+I"],["Test in Game (export, turn on, launch)", "Ctrl+Shift+R"],
		["Undo", "Ctrl+Z"],["Redo", "Ctrl+Y / Ctrl+Shift+Z"],["Duplicate Item", "Ctrl+D"],["Delete Item", "Del"],
		["Next Item", "Ctrl+Tab / Alt+↓"],["Previous Item", "Ctrl+Shift+Tab / Alt+↑"],["Search everything", "Ctrl+K"],
		["Pages: Overview … Physics", "Alt+1 … Alt+6"],["Back / forward between pages", "Alt+← / Alt+→"],["Find a setting on the page", "Ctrl+F"],
		["Balance of all items", "Ctrl+B"],["Find and replace in the project", "Ctrl+H"],["XML panel", "Ctrl+Shift+X"],["Copy / paste a part", "Ctrl+C / Ctrl+V"],["Focus mode", "F11"],
		["Export Mod", "Ctrl+Shift+E"],["Options", "Ctrl+,"],["Close project", "Ctrl+W"],["Zoom In (Preview)", "Mouse Wheel Up"],
		["Zoom Out (Preview)", "Mouse Wheel Down"],["Move the size character", "Middle-click the preview"],
		["Cancel picking an area", "Esc"],["Autocomplete (by prefix)", "Tab"],["Autocomplete (popup)", "Ctrl+Space"],
		["Autocomplete (catalog)", "Ctrl+Shift+Space"],["Shortcuts", "Ctrl+Shift+H"],["Exit", "Alt+F4"],]

	for s in shortcuts:
		var desc_label = UIStyle.label(s[0])
		desc_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(desc_label)

		var key_label = UIStyle.label(s[1], 14, UIStyle.ACCENT)
		key_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(key_label)

	dialog.confirmed.connect(dialog.queue_free); dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _on_project_menu_pressed(id: int):
	match id:
		100: show_options()
		101: _edit_mod_path()
		102: _open_mod_folder()
		103: _open_game_folder()
		104: _open_content_folder()
		105: _show_project_settings()
		106: _launch_game()
		107: show_balance()
		108: test_in_game()
		109: show_texts()
		110: show_mod_scan()

func _launch_game():
	var game_path = game_folder()
	if game_path.is_empty(): _show_message("Game Not Found", "Set the Barotrauma folder first: Options > Barotrauma."); return

	var exe_path = game_path.path_join("Barotrauma.exe")
	if not FileAccess.file_exists(exe_path):
		exe_path = game_path.path_join("Barotrauma")
		if not FileAccess.file_exists(exe_path): _show_message("Game Not Found", "Barotrauma isn't in:\n%s" % game_path); return

	OS.shell_open(ProjectSettings.globalize_path(exe_path))
	print("Launching Barotrauma from: ", exe_path)

func _show_project_settings():
	if not current_project: return

	var dialog = _create_styled_acceptdialog("Project Settings"," Apply ",Vector2(560, 420)); add_child(dialog)

	var vbox = UIStyle.vbox(10); dialog.add_child(vbox)

	var name_hbox = UIStyle.hbox(); vbox.add_child(name_hbox)
	name_hbox.add_child(_create_styled_label("Project name",16,4,130))

	var name_line = _create_styled_lineedit(current_project.project_name)
	name_hbox.add_child(name_line)

	vbox.add_child(UIStyle.section("Project icon"))

	var icon_hbox = UIStyle.hbox(); vbox.add_child(icon_hbox)

	var icon_preview = TextureRect.new(); icon_preview.custom_minimum_size = Vector2(64, 64)
	icon_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_hbox.add_child(icon_preview)

	var icon_vbox = UIStyle.vbox(6); icon_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL; icon_hbox.add_child(icon_vbox)

	var icon_path_line = _create_styled_lineedit(current_project.project_icon_path,"Custom icon path (optional)")
	icon_vbox.add_child(icon_path_line)

	var icon_buttons = UIStyle.hbox(6); icon_vbox.add_child(icon_buttons)

	var browse_icon_btn = _create_styled_button(" Browse... ", "", func():
		var file_dialog = FileDialog.new()
		file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.bmp, *.webp", "Image Files")
		file_dialog.file_selected.connect(func(path):
			icon_path_line.text = path; _update_icon_preview(icon_preview, path); file_dialog.queue_free())
		file_dialog.canceled.connect(file_dialog.queue_free)
		add_child(file_dialog); file_dialog.popup_centered())
	icon_buttons.add_child(browse_icon_btn)

	var generate_icon_btn = _create_styled_button(" Generate from Sprite ", "", func():
		var temp_path = "user://temp_project_icon.png"
		if _generate_project_icon(temp_path, 128): icon_path_line.text = temp_path; _update_icon_preview(icon_preview, temp_path)
		else: push_warning("Cannot generate icon: no sprite loaded"))
	icon_buttons.add_child(generate_icon_btn)

	var clear_icon_btn = _create_styled_button(" Clear ", "", func(): icon_path_line.text = ""; icon_preview.texture = null)
	icon_buttons.add_child(clear_icon_btn)

	_update_icon_preview_from_project(icon_preview)

	vbox.add_child(HSeparator.new())

	var color_hbox = UIStyle.hbox(); vbox.add_child(color_hbox)
	color_hbox.add_child(_create_styled_label("Project colour",16,4,130))
	var color_pick = ColorPickerButton.new(); color_pick.color = current_project.accent_color(); color_pick.custom_minimum_size = Vector2(80, 28)
	color_pick.edit_alpha = false; color_hbox.add_child(color_pick)
	color_pick.color_changed.connect(func(c): current_project.accent = c; _mark_unsaved(); _refresh_tabs())
	var color_note = UIStyle.muted("Shown on the project's tab and Home card.", 12)
	color_note.autowrap_mode = TextServer.AUTOWRAP_OFF; color_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	color_pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	color_hbox.add_child(color_note)

	var game_hbox = UIStyle.hbox(); vbox.add_child(game_hbox)
	game_hbox.add_child(_create_styled_label("Game folder",16,4,130))
	var game_note = UIStyle.muted("Set once for all projects in Options.", 13); game_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	game_hbox.add_child(game_note)
	game_hbox.add_child(_create_styled_button(" Options… ", "", func(): show_options()))

	var mod_hbox = UIStyle.hbox(); vbox.add_child(mod_hbox); mod_hbox.add_child(_create_styled_label("Mod folder",16,4,130))

	var mod_line = _create_styled_lineedit(current_project.mod_folder)
	mod_line.editable = false; mod_hbox.add_child(mod_line)

	var mod_btn = _create_styled_button(" ... ", "", func(): _edit_mod_path(); mod_line.text = current_project.mod_folder)
	mod_hbox.add_child(mod_btn)

	dialog.confirmed.connect(func():
		current_project.project_name = name_line.text.strip_edges()
		_mark_unsaved(); _update_window_title()
		var icon_path = icon_path_line.text.strip_edges()
		if not icon_path.is_empty():                  _save_project_icon_from_path(icon_path)
		elif current_project.project_icon_path != "": _delete_project_icon()
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free); dialog.popup_centered()

func _update_icon_preview(preview: TextureRect, path: String):
	if path.is_empty(): preview.texture = null; return

	var image = Image.load_from_file(path)
	if image:
		var max_size = 64
		var scale = min(float(max_size) / image.get_width(), float(max_size) / image.get_height())
		var new_width = int(image.get_width() * scale); var new_height = int(image.get_height() * scale)
		image.resize(new_width, new_height, Image.INTERPOLATE_LANCZOS)
		preview.texture = ImageTexture.create_from_image(image)

func _update_icon_preview_from_project(preview: TextureRect):
	if not current_project or current_project.project_path.is_empty():  return

	var icon_path = current_project.project_path.get_basename() + "_icon.png"
	if FileAccess.file_exists(icon_path): _update_icon_preview(preview, icon_path)

# Иконка из Sprite текущего предмета: вырезается по sourcerect и вписывается в квадрат size×size
func _generate_project_icon(output_path: String, size: int = 128) -> bool:
	var sprite_comp: CustomComponent = null
	for comp in current_item.visual_components:
		if comp.component_name == "Sprite" and not str(comp.attributes.get("texture", "")).is_empty():
			sprite_comp = comp; break

	if not sprite_comp: return false

	var full_path = _resolve_texture_path(str(sprite_comp.attributes["texture"]))
	if full_path.is_empty(): return false

	var image = Image.load_from_file(full_path)
	if not image: return false
	image.convert(Image.FORMAT_RGBA8)  # blit_rect ниже требует одинаковый формат у обоих изображений

	var region = _parse_sourcerect_from_string(str(sprite_comp.attributes.get("sourcerect", "")))
	if region.size.x > 0 and region.size.y > 0 and Rect2(Vector2.ZERO, image.get_size()).encloses(region):
		image = image.get_region(Rect2i(region))

	var scale = min(float(size) / image.get_width(), float(size) / image.get_height())
	var new_width = int(image.get_width() * scale)
	var new_height = int(image.get_height() * scale)
	image.resize(new_width, new_height, Image.INTERPOLATE_LANCZOS)

	var icon = Image.create(size, size, false, Image.FORMAT_RGBA8)
	icon.fill(Color(0, 0, 0, 0))
	var offset_x = (size - new_width) / 2; var offset_y = (size - new_height) / 2
	icon.blit_rect(image, Rect2(Vector2.ZERO, Vector2(new_width, new_height)), Vector2(offset_x, offset_y))

	return icon.save_png(output_path) == OK

func _save_project_icon_from_path(source_path: String):
	if not current_project or current_project.project_path.is_empty(): return

	var image = Image.load_from_file(source_path)
	if not image: return

	var icon_path = current_project.project_path.get_basename() + "_icon.png"
	var max_size = 128
	var scale = min(float(max_size) / image.get_width(), float(max_size) / image.get_height())
	var new_width = int(image.get_width() * scale); var new_height = int(image.get_height() * scale)
	image.resize(new_width, new_height, Image.INTERPOLATE_LANCZOS)

	var icon = Image.create(max_size, max_size, false, Image.FORMAT_RGBA8)
	icon.fill(Color(0, 0, 0, 0))
	var offset_x = (max_size - new_width) / 2; var offset_y = (max_size - new_height) / 2
	icon.blit_rect(image, Rect2(Vector2.ZERO, Vector2(new_width, new_height)), Vector2(offset_x, offset_y))

	icon.save_png(icon_path); current_project.project_icon_path = icon_path

func _delete_project_icon():
	if not current_project or current_project.project_path.is_empty():return

	var icon_path = current_project.project_path.get_basename() + "_icon.png"
	if FileAccess.file_exists(icon_path): DirAccess.remove_absolute(icon_path)
	current_project.project_icon_path = ""

func _open_mod_folder():
	if not current_project or current_project.mod_folder.is_empty(): return
	OS.shell_open(current_project.mod_folder)

func _open_game_folder():
	if game_folder().is_empty(): return
	OS.shell_open(game_folder())

func _open_content_folder():
	if game_folder().is_empty(): return

	var content_path = game_folder().path_join("Content")
	if DirAccess.dir_exists_absolute(content_path): OS.shell_open(content_path)

func _edit_mod_path():
	if not current_project: return

	var start_path = current_project.mods_folder
	if start_path.is_empty(): start_path = game_folder().path_join("LocalMods")

	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR; dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.title = "Select Mod Folder"; if DirAccess.dir_exists_absolute(start_path): dialog.current_dir = start_path

	dialog.dir_selected.connect(func(path):
		current_project.mod_folder = path; current_project.mod_name = path.get_file()
		current_project.mods_folder = path.get_base_dir(); _mark_unsaved(); dialog.queue_free() )
	dialog.canceled.connect(dialog.queue_free); _configure_file_dialog(dialog, start_path)

# ---------- Файл: проект, экспорт, импорт ----------

func _on_file_menu_pressed(id: int):
	match id:
		0: _on_file_new()
		1: _on_file_open()
		2: _on_file_save()
		3: _on_file_save_as()
		4: _request_quit()
		10: _on_export_xml()
		11: _on_import_xml()
		12: show_vanilla_browser()
		13: show_export_mod()
		14: show_templates()
		15: show_xml_preview()
		16: if not _session.is_empty(): toggle_library()
		6: if not _session.is_empty(): close_session(_session)
		7: show_home()
		8: show_options()

func _on_file_new():
	var dialog = load("res://Scenes/NewProjectDialog.tscn").instantiate(); _adopt_theme(dialog); add_child(dialog)
	dialog.setup(game_folder())
	dialog.project_created.connect(func(p): _on_project_created(p); show_templates(true));  dialog.popup_centered()

# Новый проект — в своей вкладке
func _on_project_created(project: ProjectData):
	_open_session(project)

	if current_project.items.is_empty():
		var first_item = ItemData.new(); first_item.identifier = "new_item"
		first_item.item_name = "New Item"; current_project.add_item(first_item)

	current_item = current_project.get_active_item()
	_thumb_cache.clear()

	_reset_undo_history()

	page_name = "overview"; update_ui_from_item()

	if not project.project_path.is_empty(): _save_project(project.project_path)

func _on_file_open():
	var start_path = user_settings.projects_path
	if start_path.is_empty(): start_path = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)

	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.add_filter("*.tres", "Abyss Forge Project")
	dialog.file_selected.connect(func(path):
		open_project_path(path); user_settings.projects_path = path.get_base_dir()
		user_settings.save_settings(); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free); _configure_file_dialog(dialog, start_path)

func _on_project_opened(path: String):
	var resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
	var project = resource as ProjectData
	var opened_single_item = false
	if resource is ItemData:
		# Старые версии умели сохранять отдельный предмет (*_item.tres) — открываем его как проект из одного предмета
		project = ProjectData.new(); project.project_name = path.get_file().get_basename()
		project.add_item(resource); opened_single_item = true
	if not project: _show_message("Open Failed", "Could not open the project:\n%s" % path); return
	# Файл проекта могли перенести или скопировать: сохранять туда, откуда открыли, а не по старому пути внутри файла
	if not opened_single_item: project.project_path = path
	# Старые проекты хранили папку игры у себя — если у приложения её ещё нет, берём оттуда
	if not UserSettings.is_game_folder(game_folder()) and UserSettings.is_game_folder(project.game_folder): set_game_folder(project.game_folder)

	_open_session(project)
	_thumb_cache.clear()
	call_deferred("_restore_view_state")

	if current_project.items.is_empty(): current_project.items.append(ItemData.new())

	var converted_items = 0; var not_converted = []
	for item in current_project.items:
		for array_name in ItemData.COMPONENT_ARRAYS: _fix_custom_component_strings(item.get(array_name))
		if item.has_old_format_fields(): converted_items += 1
		for field in item.migrate_legacy_data(): if field not in not_converted: not_converted.append(field)

	if current_project.active_item_index >= current_project.items.size(): current_project.active_item_index = 0
	current_item = current_project.items[current_project.active_item_index]

	_reset_undo_history()

	page_name = "overview"; update_ui_from_item()

	if opened_single_item: _mark_unsaved()  # у такого проекта ещё нет своего файла — Save спросит, куда сохранить
	else:
		user_settings.add_recent_project(path)
		_update_recent_menu(_recent_menu())
		if not _is_headless(): ProjectThumbs.save(self, current_project)
	_refresh_tabs()

	# Файлы мода и пути на компьютере — в библиотеку Assets (в атрибутах — asset://имя)
	var moved = current_project.migrate_to_assets()
	if moved.added > 0:
		_mark_unsaved(); update_ui_from_item(true)
		toast("Moved %d texture%s and sound%s into Assets. Save the project to keep it this way." % [moved.added, "" if moved.added == 1 else "s", "" if moved.added == 1 else "s"])
	refresh_assets()
	# Переводы, что уже есть в моде, — сразу в проект (в файл попадут при сохранении)
	if current_project.texts.is_empty() and current_project.mod_folder != "" and DirAccess.dir_exists_absolute(current_project.mod_folder):
		current_project.texts = ModTexts.import_from_mod(current_project.mod_folder)
	if not user_settings.tour_done and not _is_headless(): call_deferred("show_tour", true)

	if converted_items > 0:
		_mark_unsaved()
		var text = ("%d item(s) were saved by an older version of Abyss Forge and have been converted to the current format.\n\n"
			+ "Use File > Save Project As... to keep the original file unchanged.") % converted_items
		if not not_converted.is_empty(): text += "\n\nThese old fields could not be converted: " + ", ".join(not_converted)
		_show_message("Project Converted", text)

func _fix_custom_component_strings(comps: Array):
	for comp in comps:
		comp.component_name = str(comp.component_name)
		var fixed_attrs = {}
		for key in comp.attributes:
			var val = comp.attributes[key]
			if typeof(val) == TYPE_STRING or (typeof(val) == TYPE_ARRAY and val.size() > 0 and typeof(val[0]) == TYPE_STRING):
				fixed_attrs[str(key)] = str(val)
			else: fixed_attrs[key] = val
		comp.attributes = fixed_attrs
		_fix_custom_component_strings(comp.subcomponents)

# after_save вызывается только после успешного сохранения (нужно для «Сохранить и выйти»)
func _on_file_save(after_save: Callable = Callable()):
	if current_project.project_path.is_empty(): _on_file_save_as(after_save)
	elif _save_project(current_project.project_path) and after_save.is_valid(): after_save.call()

func _save_project(path: String) -> bool:
	var previous_path = current_project.project_path
	current_project.project_path = path
	if current_project.project_name.is_empty(): current_project.project_name = path.get_file().get_basename()

	var icon_path = path.get_basename() + "_icon.png"
	if not FileAccess.file_exists(icon_path): _save_project_icon(path)

	current_project.emit_changed()

	var err = ResourceSaver.save(current_project, path)
	if err != OK:
		current_project.project_path = previous_path
		_show_message("Save Failed", "Could not save the project to:\n%s\n\n%s" % [path, error_string(err)])
		return false

	_mark_saved()
	if sonar: sonar.ping()
	if user_settings.export_on_save and _session.get("tested", false) and current_project.mod_folder != "":
		if export_quietly(): toast("Saved, and the mod in the game folder is updated.")
	user_settings.add_recent_project(path)
	_update_recent_menu(_recent_menu())
	if not _is_headless(): ProjectThumbs.save(self, current_project)
	return true

func _save_project_icon(project_path: String):
	var icon_path = project_path.get_basename() + "_icon.png"

	if FileAccess.file_exists(icon_path): return

	if _generate_project_icon(icon_path, 128): current_project.project_icon_path = icon_path

func _on_file_save_as(after_save: Callable = Callable()):
	var start_path = user_settings.projects_path
	if start_path.is_empty(): start_path = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)

	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.add_filter("*.tres", "Abyss Forge Project")
	dialog.file_selected.connect(func(path):
		var saved = _save_project(path); user_settings.projects_path = path.get_base_dir()
		user_settings.save_settings(); dialog.queue_free()
		if saved and after_save.is_valid(): after_save.call())
	dialog.canceled.connect(dialog.queue_free); _configure_file_dialog(dialog, start_path)

func _on_export_xml():
	if not current_project or current_project.items.is_empty(): return

	var dialog = _create_styled_acceptdialog("Export XML","Choose File…",Vector2(340, 160)); add_child(dialog)

	var vbox = UIStyle.vbox(6); dialog.add_child(vbox)

	var all_check = CheckBox.new(); all_check.text = "All %d items" % current_project.items.size()
	all_check.button_pressed = true; vbox.add_child(all_check)

	var single_check = CheckBox.new(); single_check.text = "Only \"%s\"" % item_display_name(current_item)
	vbox.add_child(single_check)

	all_check.toggled.connect(func(b): if b: single_check.button_pressed = false)
	single_check.toggled.connect(func(b): if b: all_check.button_pressed = false)

	dialog.confirmed.connect(func():
		var export_all = all_check.button_pressed; dialog.queue_free()

		var start_path = user_settings.last_export_path
		if start_path.is_empty() and current_project: start_path = current_project.mod_folder

		@warning_ignore("shadowed_variable")
		var file_dialog = FileDialog.new()
		file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		file_dialog.add_filter("*.xml", "XML Files")
		file_dialog.file_selected.connect(func(path):
			_do_export_xml(path, export_all)
			user_settings.last_export_path = path.get_base_dir()
			user_settings.save_settings(); file_dialog.queue_free())
		file_dialog.canceled.connect(file_dialog.queue_free)
		_configure_file_dialog(file_dialog, start_path))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()

func _do_export_xml(path: String, all_items: bool):
	var xml = '<?xml version="1.0" encoding="utf-8"?>\n<Items>\n'

	if all_items:
		for item in current_project.items: xml += XMLGenerator._generate_item_element(item, current_project)
	else: xml += XMLGenerator._generate_item_element(current_item, current_project)

	xml += '</Items>\n'

	var file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		_show_message("Export Failed", "Could not export XML to:\n%s\n\n%s" % [path, error_string(FileAccess.get_open_error())])
		return
	file.store_string(xml); file.close()

func _on_import_xml():
	var start_path = user_settings.last_import_path
	if start_path.is_empty() and current_project: start_path = current_project.mod_folder

	var dialog = FileDialog.new()
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.add_filter("*.xml", "XML Files")
	dialog.file_selected.connect(func(path):
		_show_import_options_dialog(path)
		user_settings.last_import_path = path.get_base_dir()
		user_settings.save_settings(); dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	_configure_file_dialog(dialog, start_path)

func _show_import_options_dialog(xml_path: String):
	var file = FileAccess.open(xml_path, FileAccess.READ)
	if not file:
		_show_message("Import Failed", "Could not open:\n%s\n\n%s" % [xml_path, error_string(FileAccess.get_open_error())])
		return

	var xml_content = file.get_as_text(); file.close()
	var all_items = XMLGenerator.parse_xml(xml_content, current_project)

	if all_items.is_empty():
		_show_message("Nothing to Import", "No <Item> definitions were found in:\n%s" % xml_path)
		return

	var dialog = _create_styled_acceptdialog("Import Items","Import Selected",Vector2(600, 500)); add_child(dialog)

	var main_vbox = UIStyle.vbox(6); main_vbox.anchor_right = 1.0
	main_vbox.anchor_bottom = 1.0; dialog.add_child(main_vbox)

	var select_all_check = CheckBox.new(); select_all_check.text = "Select All"
	select_all_check.button_pressed = false
	main_vbox.add_child(select_all_check)

	var scroll = _create_styled_scrollcontainer(); main_vbox.add_child(scroll)

	var items_list = VBoxContainer.new(); items_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(items_list)

	var item_checkboxes: Array[CheckBox] = []; var item_refs: Array[ItemData] = []

	for item in all_items:
		var item_hbox = HBoxContainer.new()
		item_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		items_list.add_child(item_hbox)

		var check = CheckBox.new(); check.button_pressed = false
		item_hbox.add_child(check)

		var display_name = item.identifier
		if display_name.is_empty(): display_name = item.item_name
		if display_name.is_empty(): display_name = "Unnamed Item"
		var id_label = UIStyle.label(display_name)
		id_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		item_hbox.add_child(id_label)

		item_hbox.add_child(UIStyle.label(item.category, 13, UIStyle.MUTED))

		item_checkboxes.append(check); item_refs.append(item)

	select_all_check.toggled.connect(func(pressed: bool):
		for checkbox in item_checkboxes: checkbox.button_pressed = pressed)
	for checkbox in item_checkboxes:
		checkbox.toggled.connect(func(_pressed):
			var all_checked = true
			for cb in item_checkboxes: if not cb.button_pressed: all_checked = false; break
			select_all_check.set_block_signals(true)
			select_all_check.button_pressed = all_checked
			select_all_check.set_block_signals(false))

	dialog.confirmed.connect(func():
		var items_to_import: Array[ItemData] = []
		for i in range(item_checkboxes.size()): if item_checkboxes[i].button_pressed: items_to_import.append(item_refs[i])
		_do_import_xml_items(items_to_import); dialog.queue_free())

	dialog.canceled.connect(dialog.queue_free); dialog.popup_centered()

func _do_import_xml_items(items_to_import: Array[ItemData]):
	if items_to_import.is_empty(): return

	for item in items_to_import:
		for comp in item.visual_components:
			if comp.component_name == "Sprite" and comp.attributes.has("texture"):
				var texture_path = comp.attributes["texture"]
				if texture_path.is_empty():continue
				if not comp.attributes.has("sourcerect") or comp.attributes["sourcerect"] == "" or comp.attributes["sourcerect"] == "0,0,0,0":
					var full_path = current_project.get_full_path(texture_path) if current_project else texture_path
					var paths_to_try = [
						full_path,
						current_project.mod_folder.path_join(texture_path) if current_project and not current_project.mod_folder.is_empty() else "",
						game_folder().path_join("Content").path_join(texture_path) if not game_folder().is_empty() else ""]

					for try_path in paths_to_try:
						if try_path.is_empty(): continue
						if FileAccess.file_exists(try_path):
							var image = Image.load_from_file(try_path)
							if image:
								var new_sourcerect = "0,0,%d,%d" % [image.get_width(), image.get_height()]
								comp.attributes["sourcerect"] = new_sourcerect; break

	if not current_project:
		current_project = ProjectData.new()
		current_project.project_name = "Imported Project"
		for new_item in items_to_import: current_project.add_item(new_item)
		current_item = current_project.items[0] if current_project.items.size() > 0 else null
		current_project.set_active_item(0)
		_reset_undo_history(); _mark_unsaved()
		update_ui_from_item(); return

	var first_imported_index = current_project.items.size()
	for new_item in items_to_import: current_project.add_item(new_item)
	_mark_unsaved()

	if first_imported_index < current_project.items.size():
		current_project.set_active_item(first_imported_index)
		current_item = current_project.items[first_imported_index]

	_reset_undo_history()
	page_name = "overview"; update_ui_from_item()

# ---------- Формы настроек ----------

# Форма настроек компонента по описанию из Data/component_properties.json и кнопка «свой атрибут».
# parent_name — имя родителя для вложенных элементов (<Price> внутри <Price> — цена магазина);
# add_other_row(key, value, container) — строка для атрибута, которого нет в описании
func _add_property_form(comp: CustomComponent, container: Container, parent_name: String = "",
		add_other_row: Callable = Callable(), skip_keys: Array = []) -> PropertyForm:
	if not add_other_row.is_valid(): add_other_row = func(key, value, rows): _add_simple_attribute_row(key, value, comp, rows)
	# То, что игра не читает, — отдельной строкой с объяснением и кнопкой Remove, а не обычным полем
	var ignored = PropertySchema.ignored(comp.component_name, parent_name)
	var plain_row = add_other_row
	if not ignored.is_empty():
		add_other_row = func(key, value, rows):
			if ignored.has(str(key).to_lower()): _add_ignored_attribute_row(key, value, comp, rows, ignored[str(key).to_lower()])
			else: plain_row.call(key, value, rows)
	var form = PropertyForm.new(self, comp, PropertySchema.for_element(comp.component_name, parent_name), add_other_row, skip_keys)
	form.property_changed.connect(func(attr_name): _on_property_changed(comp, attr_name))
	container.add_child(form)

	var add_row = func(key, value):
		if form.has_property(key): form.refresh(key)
		else: add_other_row.call(key, value, form.other_container())
	var custom_btn = UIStyle.button("+ Add custom attribute", "An attribute that isn't in the list above", func(): _show_custom_attribute_dialog(comp, add_row), "AccentLink")
	custom_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT; custom_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	container.add_child(custom_btn)
	return form

# Настройка изменилась в форме — обновить другие поля с ней и то, что от неё зависит в превью
func _on_property_changed(comp: CustomComponent, attr_name: String):
	_refresh_attribute_views(comp, attr_name)
	if comp in current_item.visual_components: _on_sprite_changed(comp)
	else: preview.refresh()

# Атрибут, который игра пропускает: видно значение и почему, одна кнопка — убрать
func _add_ignored_attribute_row(key: String, value, comp: CustomComponent, container: Container, reason: String) -> void:
	var panel = UIStyle.panel("FormRow"); panel.name = "Ignored_" + key
	var hbox = UIStyle.hbox(10); panel.add_child(hbox)
	var key_label = UIStyle.label("⚠ " + key, 14, UIStyle.WARN); key_label.custom_minimum_size.x = 190; key_label.clip_text = true
	hbox.add_child(key_label)
	var texts = UIStyle.vbox(1); texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL; hbox.add_child(texts)
	texts.add_child(UIStyle.mono(str(value), 12, UIStyle.TEXT_2))
	var why = UIStyle.label("The game ignores this. " + reason, 11, UIStyle.MUTED); why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; texts.add_child(why)
	hbox.add_child(UIStyle.button("Remove", "Take it out of the item: it does nothing in the game", func():
		comp.attributes.erase(key); _maybe_take_snapshot(); panel.queue_free(); toast("Removed %s." % key)))
	container.add_child(panel)

# Строка «ключ: значение ×» для атрибута, который редактируется как текст
func _add_simple_attribute_row(key: String, value, comp: CustomComponent, container: Container):
	var panel = UIStyle.panel("FormRow")
	var hbox = UIStyle.hbox(10); panel.add_child(hbox)
	var key_label = UIStyle.label(key); key_label.custom_minimum_size.x = 190; key_label.clip_text = true
	key_label.tooltip_text = "Custom attribute: " + key; key_label.mouse_filter = Control.MOUSE_FILTER_STOP
	hbox.add_child(key_label)

	var line_edit = UIStyle.line_edit(str(value), "", func(t): comp.attributes[key] = t; _maybe_take_snapshot())
	_setup_autocomplete(line_edit); hbox.add_child(line_edit)
	var chooser = Pickers.for_attribute(self, comp, key)
	if chooser.is_valid():
		hbox.add_child(UIStyle.button("Choose…", "Choose with pictures", func(): chooser.call(line_edit.text, func(v):
			if is_instance_valid(line_edit): line_edit.text = v
			comp.attributes[key] = v; _maybe_take_snapshot())))
	_register_attribute_field(comp, key, line_edit)

	var del_btn = UIStyle.button("×", "Remove attribute", func(): comp.remove_attribute(key); panel.queue_free(); _maybe_take_snapshot(), "FlatButton")
	del_btn.custom_minimum_size.x = 28; hbox.add_child(del_btn)

	container.add_child(panel)

# Свой атрибут: имя и значение вводятся текстом
func _show_custom_attribute_dialog(comp: CustomComponent, add_row: Callable):
	var dialog = _create_styled_acceptdialog("Add Custom Attribute"," Add ",Vector2(500, 160)); add_child(dialog)

	var vbox = UIStyle.vbox(8); dialog.add_child(vbox)

	var name_hbox = UIStyle.hbox(); vbox.add_child(name_hbox)
	name_hbox.add_child(_create_styled_label("Name",16,4,80))
	var name_line = _create_styled_lineedit("","Attribute name"); name_hbox.add_child(name_line)

	var value_hbox = UIStyle.hbox(); vbox.add_child(value_hbox)
	value_hbox.add_child(_create_styled_label("Value",16,4,80))
	var value_line = _create_styled_lineedit("","Value"); value_hbox.add_child(value_line)

	dialog.confirmed.connect(func():
		var key = name_line.text.strip_edges()
		if key.is_empty(): return
		comp.add_attribute(key, value_line.text); add_row.call(key, value_line.text)
		_maybe_take_snapshot(); dialog.queue_free())

	dialog.canceled.connect(dialog.queue_free); dialog.popup_centered()

# ---------- Компоненты: добавить, убрать, переставить ----------

func add_behavior(type_name: String):
	var comp = CustomComponent.new(); comp.component_name = type_name
	current_item.add_custom_component(comp)
	var note = SmartDefaults.apply(self, comp)
	_maybe_take_snapshot(); open_page("component", comp)
	if note != "": toast(note)

func add_part(parent: CustomComponent, type_name: String, attributes: Dictionary = {}) -> CustomComponent:
	var comp = CustomComponent.new(); comp.component_name = type_name; comp.attributes = attributes.duplicate()
	parent.add_subcomponent(comp)
	_maybe_take_snapshot()
	return comp

# Убрать компонент и вернуться туда, откуда его открыли (к родителю или на страницу раздела)
func remove_component(comp: CustomComponent):
	var chain = component_chain(comp)
	if chain.is_empty(): return
	current_item.remove_component(comp); _maybe_take_snapshot()
	var parents: Array = chain[1]
	if parents.size() > 1: open_page("component", parents[parents.size() - 2])
	elif ARRAY_PAGES[chain[0]] != "component": open_page(ARRAY_PAGES[chain[0]])
	else: open_page("overview")

func move_component(comp: CustomComponent, direction: int):
	if current_item.move_component(comp, direction):
		_maybe_take_snapshot(); _rebuild_page(); sidebar.refresh()

func duplicate_component(comp: CustomComponent):
	var owner = current_item.find_owner_array(comp)
	if owner.is_empty(): return
	var copy = comp.deep_copy(); owner.insert(owner.find(comp) + 1, copy)
	_maybe_take_snapshot(); open_page("component", copy)

func change_component_type(comp: CustomComponent, parent_name: String = ""):
	show_component_picker("Change type", func(chosen):
		comp.component_name = chosen; _maybe_take_snapshot(); _rebuild_page(); sidebar.refresh(), parent_name)

func show_add_behavior():
	show_component_picker("Add a behavior", add_behavior)

# Выбор типа компонента: поиск, группы, понятные названия и описания.
# parent_name — для частей: вверху то, что игра чаще всего кладёт в такой элемент
func show_component_picker(title: String, on_chosen: Callable, parent_name: String = ""):
	var dialog = ComponentPicker.new(self, parent_name, on_chosen); dialog.title = title
	add_child(dialog); dialog.open()

# ---------- Внешний вид (спрайты) ----------

func main_sprite() -> CustomComponent:
	var sprite = current_item.get_visual_component_by_name("Sprite")
	if sprite == null and not current_item.visual_components.is_empty(): sprite = current_item.visual_components[0]
	return sprite

func _sprite_warnings(comp: CustomComponent) -> Array:
	var texture = str(comp.attributes.get("texture", ""))
	if texture.is_empty(): return ["No texture yet. Choose an image in the Texture row."]
	var full_path = _resolve_texture_path(texture)
	if full_path.is_empty(): return ["Texture file not found: " + texture]
	if not comp.attributes.has("sourcerect"): return []
	var image = _load_image_cached(full_path)
	if not image: return ["Texture can't be read: " + texture]
	var rect = _parse_sourcerect_from_string(str(comp.attributes["sourcerect"]))
	if not rect.has_area(): return ["The area on the texture is empty. Set it with Pick on image or Whole image."]
	# Игра разрешает выходить за края картинки (там просто пусто); плохо, только если область совсем мимо неё
	if not Rect2(Vector2.ZERO, image.get_size()).intersects(rect):
		return ["The area %s is completely outside the %d×%d image, so nothing will show." % [str(comp.attributes["sourcerect"]), image.get_width(), image.get_height()]]
	return []

# Полный путь к текстуре по пути из XML (%ModDir%/..., Content/...) или пустая строка, если файла нет
func _resolve_texture_path(texture_path: String) -> String:
	if texture_path.is_empty(): return ""
	var full_path = current_project.get_full_path(texture_path) if current_project else texture_path
	if not FileAccess.file_exists(full_path) and current_project and not current_project.mod_folder.is_empty():
		full_path = current_project.mod_folder.path_join(texture_path)
	return full_path if FileAccess.file_exists(full_path) else ""

# Картинки атласов читаются с диска один раз (кэш сбрасывается при смене предмета или проекта)
func _load_image_cached(full_path: String) -> Image:
	if not _image_cache.has(full_path): _image_cache[full_path] = Image.load_from_file(full_path)
	return _image_cache[full_path]

# Вырезанная по области картинка спрайта; null — текстуры нет
func sprite_texture(comp: CustomComponent) -> Texture2D:
	if comp == null: return null
	var full_path = _resolve_texture_path(str(comp.attributes.get("texture", "")))
	if full_path.is_empty(): return null
	var key = full_path + "|" + str(comp.attributes.get("sourcerect", ""))
	if _thumb_cache.has(key): return _thumb_cache[key]
	var image = _load_image_cached(full_path)
	if not image: return null
	var image_rect = Rect2(Vector2.ZERO, image.get_size())
	var rect = _parse_sourcerect_from_string(str(comp.attributes.get("sourcerect", ""))).intersection(image_rect)
	if not rect.has_area(): rect = image_rect
	_thumb_cache[key] = ImageTexture.create_from_image(image.get_region(Rect2i(rect)))
	return _thumb_cache[key]

# Миниатюра предмета для списка и обзора: значок инвентаря, иначе спрайт
func item_thumbnail(item: ItemData) -> Texture2D:
	for type in ["InventoryIcon", "Sprite"]:
		var comp = item.get_visual_component_by_name(type)
		var texture = sprite_texture(comp) if comp else null
		if texture: return texture
	return null

func _update_component_preview(comp: CustomComponent, preview_rect: TextureRect):
	preview_rect.texture = sprite_texture(comp); preview_rect.modulate = Color.WHITE
	if comp.attributes.has("color"): preview_rect.modulate = PropertyForm.parse_color(str(comp.attributes["color"]))

# Спрайт изменился (область, точка поворота, текстура): превью, страница, предупреждения
func _on_sprite_changed(comp: CustomComponent):
	preview.refresh()
	if _page and _page.has_method("on_sprite_changed"): _page.on_sprite_changed(comp)
	_refresh_status()

func _set_sprite_attribute(comp: CustomComponent, key: String, value: String):
	_set_attribute_from_preview(comp, key, value)
	_maybe_take_snapshot()

# ---------- Превью ----------

# ---------- выбор области на атласе ----------

func _set_area_to_whole_image(comp: CustomComponent):
	var full_path = _resolve_texture_path(str(comp.attributes.get("texture", "")))
	var image = _load_image_cached(full_path) if not full_path.is_empty() else null
	if image: _set_sprite_attribute(comp, "sourcerect", "0,0,%d,%d" % [image.get_width(), image.get_height()])

func _trim_area(comp: CustomComponent):
	var full_path = _resolve_texture_path(str(comp.attributes.get("texture", "")))
	var image = _load_image_cached(full_path) if not full_path.is_empty() else null
	if not image: return
	var image_rect = Rect2(Vector2.ZERO, image.get_size())
	var rect = _parse_sourcerect_from_string(str(comp.attributes.get("sourcerect", ""))).intersection(image_rect)
	if not rect.has_area(): rect = image_rect
	var used = image.get_region(Rect2i(rect)).get_used_rect()
	if used.has_area(): _set_sprite_attribute(comp, "sourcerect", ItemData.rect_to_sourcerect(Rect2(rect.position + Vector2(used.position), used.size)))

# ---------- точка поворота (origin) ----------

# ---------- масштаб, мышь, персонаж для сравнения ----------

# ---------- точки компонентов (руки, ствол, позиции предметов внутри) ----------

func _parse_sourcerect_from_string(sourcerect_str: String) -> Rect2:
	var parts = sourcerect_str.split(",")
	if parts.size() >= 4:
		var x = float(parts[0].strip_edges()); var y = float(parts[1].strip_edges())
		var w = float(parts[2].strip_edges()); var h = float(parts[3].strip_edges())
		if w > 0 and h > 0: return Rect2(x, y, w, h)
	return Rect2()

func _value_to_string(value) -> String:
	match typeof(value):
		TYPE_BOOL: return str(value).to_lower()
		TYPE_VECTOR2:
			var x_str = str(value.x).rstrip("0").rstrip("."); var y_str = str(value.y).rstrip("0").rstrip(".")
			return x_str + "," + y_str
		TYPE_COLOR: return "%f,%f,%f,%f" % [value.r, value.g, value.b, value.a]
		_: return str(value)

# ---------- поля, которые обновляются при изменении значения в другом месте ----------

# Поля на странице, которые надо обновить, когда значение меняется в другом месте
# (превью, маркеры, та же настройка в другой форме): refresh(value) показывает в поле новое значение
func _register_attribute_refresh(comp: CustomComponent, key: String, refresh: Callable):
	var registry_key = "%d|%s" % [comp.get_instance_id(), key.to_lower()]
	if not attribute_refreshers.has(registry_key): attribute_refreshers[registry_key] = []
	attribute_refreshers[registry_key].append(refresh)

func _register_attribute_field(comp: CustomComponent, key: String, line_edit: LineEdit):
	_register_attribute_refresh(comp, key, func(value): if is_instance_valid(line_edit): line_edit.text = _value_to_string(value))

func _refresh_attribute_views(comp: CustomComponent, key: String):
	var registry_key = "%d|%s" % [comp.get_instance_id(), key.to_lower()]
	var refreshers = attribute_refreshers.get(registry_key, []).filter(func(r): return r.is_valid())
	attribute_refreshers[registry_key] = refreshers
	var value = comp.attributes.get(key, "")
	for refresh in refreshers: refresh.call(value)

# Изменение из превью пишется и в данные, и в поле: иначе в поле остаётся старое значение,
# и первый же ввод в него возвращает его обратно
func _set_attribute_from_preview(comp: CustomComponent, key: String, value):
	comp.attributes[key] = value
	_refresh_attribute_views(comp, key)
	if comp in current_item.visual_components: _on_sprite_changed(comp)
	else: preview.refresh()

# ---------- файлы атрибутов ----------

func _is_texture_attribute(attr_name: String, comp_name: String) -> bool:
	var lower_attr = attr_name.to_lower()
	if lower_attr == "texture": return true
	if comp_name in ["Sprite", "InventoryIcon", "BrokenSprite", "Crosshair", "CrosshairPointer", "SlotIcon"]: return lower_attr == "texture"
	return false

func _is_sound_attribute(attr_name: String, comp_name: String) -> bool:
	var lower_attr = attr_name.to_lower()
	if comp_name == "Sound" and lower_attr == "file": return true
	if comp_name in ["ChargeSound", "SnapSound", "ReelSound"]: return lower_attr == "file"
	return lower_attr == "file" or lower_attr == "sound"

func _get_start_path_for_attribute(attr_name: String, comp_name: String) -> String:
	if not current_project: return ""
	var base_path = current_project.mod_folder
	if base_path.is_empty(): base_path = game_folder()
	if base_path.is_empty(): return ""
	if _is_texture_attribute(attr_name, comp_name) or _is_sound_attribute(attr_name, comp_name): return base_path.path_join("Items")
	return base_path

func _is_audio_file(path: String) -> bool:
	if path.is_empty(): return false
	return path.get_extension().to_lower() in ["ogg", "wav", "mp3"]

func _is_image_file(path: String) -> bool:
	return path.get_extension().to_lower() in ["png", "jpg", "jpeg", "bmp", "webp"]

# Выбор файла для атрибута (текстура, звук...): on_selected получает путь относительно мода/игры (%ModDir%/...)
func _browse_file(attr_key: String, comp_name: String, on_selected: Callable):
	var file_dialog = FileDialog.new()
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM; file_dialog.size = Vector2(800, 600)

	var is_texture = _is_texture_attribute(attr_key, comp_name)
	var is_sound = _is_sound_attribute(attr_key, comp_name)

	if is_texture:
		file_dialog.title = "Select Texture File"; file_dialog.add_filter("*.png, *.jpg, *.jpeg, *.bmp, *.webp", "Image Files")
		file_dialog.add_filter("*.png", "PNG Files"); file_dialog.add_filter("*.jpg, *.jpeg", "JPEG Files")
	elif is_sound:
		file_dialog.title = "Select Audio File"; file_dialog.add_filter("*.ogg, *.wav, *.mp3", "Audio Files")
		file_dialog.add_filter("*.ogg", "OGG Files"); file_dialog.add_filter("*.wav", "WAV Files")
	else: file_dialog.title = "Select File"; file_dialog.add_filter("*", "All Files")

	var start_path = _get_start_path_for_attribute(attr_key, comp_name)
	if not start_path.is_empty() and DirAccess.dir_exists_absolute(start_path): file_dialog.current_dir = start_path
	elif current_project and not current_project.mod_folder.is_empty(): file_dialog.current_dir = current_project.mod_folder

	add_child(file_dialog)

	file_dialog.file_selected.connect(func(path: String):
		on_selected.call(import_reference(path) if current_project else path)
		file_dialog.queue_free())

	file_dialog.canceled.connect(file_dialog.queue_free); file_dialog.popup_centered()

func _preview_file(path: String, comp: CustomComponent = null):
	if path.is_empty(): return
	var full_path = current_project.get_full_path(path) if current_project else path
	if not FileAccess.file_exists(full_path): full_path = _resolve_texture_path(path)
	if full_path.is_empty() or not FileAccess.file_exists(full_path): return

	if _is_image_file(full_path):
		set_preview_mode(ItemPreview.Mode.TEXTURE)
		if comp and comp in current_item.visual_components: show_sprite_in_preview(comp, true)
		else: _preview_texture_in_workspace(full_path)
	elif _is_audio_file(full_path): _play_audio(path)

func _play_audio(audio_path: String):
	var full_path = current_project.get_full_path(audio_path) if current_project else audio_path

	if not FileAccess.file_exists(full_path): return

	var audio_stream: AudioStream = null; var ext = audio_path.get_extension().to_lower()

	match ext:
		"ogg": audio_stream = AudioStreamOggVorbis.load_from_file(full_path)
		"mp3": audio_stream = AudioStreamMP3.load_from_file(full_path)
		"wav":
			var file = FileAccess.open(full_path, FileAccess.READ)
			if file:
				var wav_stream = AudioStreamWAV.new(); wav_stream.data = file.get_buffer(file.get_length())
				wav_stream.format = AudioStreamWAV.FORMAT_16_BITS; wav_stream.mix_rate = 44100
				wav_stream.stereo = false; audio_stream = wav_stream
			else: return

	if audio_stream == null: return

	var audio_player = AudioStreamPlayer.new(); add_child(audio_player)
	audio_player.stream = audio_stream; audio_player.finished.connect(audio_player.queue_free); audio_player.play()

# Звук из файла (%ModDir%/..., Content/..., путь проекта); null — нет файла
func load_audio_stream(audio_path: String) -> AudioStream:
	var full_path = current_project.get_full_path(audio_path) if current_project else audio_path
	if not FileAccess.file_exists(full_path) and audio_path.begins_with("Content/"): full_path = game_folder().path_join(audio_path)
	if not FileAccess.file_exists(full_path): return null
	match audio_path.get_extension().to_lower():
		"ogg": return AudioStreamOggVorbis.load_from_file(full_path)
		"mp3": return AudioStreamMP3.load_from_file(full_path)
	return null

@warning_ignore("shadowed_variable_base_class")
func _configure_file_dialog(dialog: FileDialog, start_path: String, size: Vector2 = Vector2(800, 600)):
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	if not start_path.is_empty() and DirAccess.dir_exists_absolute(start_path): dialog.current_dir = start_path
	dialog.size = size; add_child(dialog); dialog.popup_centered()

# ---------- Горячие клавиши, отмена, смена предмета ----------

# Горячие клавиши ловим в _shortcut_input, а не в _input: он вызывается уже после GUI,
# поэтому Delete/Ctrl+Z в поле ввода редактируют текст, а не удаляют/откатывают предмет
func _shortcut_input(event: InputEvent):
	if not (event is InputEventKey and event.pressed): return
	var ctrl_pressed = event.ctrl_pressed or event.meta_pressed
	var viewport = get_viewport()
	match event.keycode:
		KEY_N: if ctrl_pressed: _on_file_new();  viewport.set_input_as_handled()
		KEY_O: if ctrl_pressed: _on_file_open(); viewport.set_input_as_handled()
		KEY_S:
			if ctrl_pressed:
				if event.shift_pressed: _on_file_save_as()
				else:                   _on_file_save()
				viewport.set_input_as_handled()
		KEY_E:
			if ctrl_pressed:
				if event.shift_pressed: show_export_mod()
				else: _on_export_xml()
				viewport.set_input_as_handled()
		KEY_I: if ctrl_pressed: _on_import_xml(); viewport.set_input_as_handled()
		KEY_W: if ctrl_pressed and not _session.is_empty(): close_session(_session); viewport.set_input_as_handled()
		KEY_COMMA: if ctrl_pressed: show_options(); viewport.set_input_as_handled()
		KEY_Z:
			if ctrl_pressed:
				if event.shift_pressed: _redo()
				else:                   _undo()
				viewport.set_input_as_handled()
		KEY_Y:      if ctrl_pressed: _redo(); viewport.set_input_as_handled()
		KEY_TAB:    if ctrl_pressed: _switch_to_next_item(event.shift_pressed); viewport.set_input_as_handled()
		KEY_D:      if ctrl_pressed: _on_duplicate_item(); viewport.set_input_as_handled()
		KEY_DELETE: if not event.echo: _on_remove_item(); viewport.set_input_as_handled()
		KEY_R:      if ctrl_pressed and event.shift_pressed: test_in_game(); viewport.set_input_as_handled()
		KEY_H:
			if ctrl_pressed and event.shift_pressed: _show_shortcuts_dialog(); viewport.set_input_as_handled()
			elif ctrl_pressed: show_find_replace(); viewport.set_input_as_handled()
		KEY_ESCAPE: if preview.pick_comp != null: _end_area_pick(); viewport.set_input_as_handled()
		KEY_K: if ctrl_pressed: show_palette(); viewport.set_input_as_handled()
		KEY_B: if ctrl_pressed: show_balance(); viewport.set_input_as_handled()
		KEY_X: if ctrl_pressed and event.shift_pressed: show_xml_preview(); viewport.set_input_as_handled()
		KEY_L: if ctrl_pressed and not _session.is_empty(): toggle_library(); viewport.set_input_as_handled()
		KEY_F:
			if ctrl_pressed:
				var filters = page_host.find_children("*", "LineEdit", true, false).filter(func(l): return l.placeholder_text == "Find a setting…")
				if not filters.is_empty(): filters[0].grab_focus(); viewport.set_input_as_handled()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6:
			if event.alt_pressed and not _session.is_empty():
				open_page(ItemSidebar.PAGES[event.keycode - KEY_1][0]); viewport.set_input_as_handled()
		KEY_UP, KEY_DOWN:
			if event.alt_pressed and not _session.is_empty(): _switch_to_next_item(event.keycode == KEY_UP); viewport.set_input_as_handled()
		KEY_LEFT, KEY_RIGHT:
			if event.alt_pressed and not _session.is_empty(): page_history(event.keycode == KEY_LEFT); viewport.set_input_as_handled()
		KEY_F11: toggle_focus_mode(); viewport.set_input_as_handled()
		KEY_C:
			if ctrl_pressed and not _typing() and page_name == "component" and page_comp: copy_part(page_comp); viewport.set_input_as_handled()
		KEY_V:
			if ctrl_pressed and not _typing() and not part_clipboard.is_empty(): paste_part(); viewport.set_input_as_handled()

func _switch_to_next_item(go_backwards: bool = false):
	if not current_project or current_project.items.size() <= 1: return

	var new_index = current_project.active_item_index + (-1 if go_backwards else 1)
	new_index = posmod(new_index, current_project.items.size())
	_on_item_selected(new_index)

func _undo():
	_flush_pending_snapshot()
	if not undo_redo_manager.can_undo(): return

	_skip_snapshot = true
	var restored = undo_redo_manager.undo()
	if restored:
		current_item.copy_from(restored); _mark_unsaved()
		undo_redo_manager.set_current_item(current_item)
		update_ui_from_item(true)
	_skip_snapshot = false

func _redo():
	_flush_pending_snapshot()
	if not undo_redo_manager.can_redo(): return

	_skip_snapshot = true
	var restored = undo_redo_manager.redo()
	if restored:
		current_item.copy_from(restored); _mark_unsaved()
		undo_redo_manager.set_current_item(current_item)
		update_ui_from_item(true)
	_skip_snapshot = false

# ---------- Элементы со стилем окна (для форм и диалогов) ----------

func _create_styled_lineedit(text : String = "", placeholder_text : String = "", function : Variant = null) -> LineEdit:
	return UIStyle.line_edit(text, placeholder_text, function)

func _create_styled_label(text = "",font_size = 16,_outline_size=4, minimum_size = 0) -> Label:
	var label = UIStyle.label(text, clampi(font_size - 2, 11, 22))
	label.custom_minimum_size.x = minimum_size
	return label

func _create_styled_button(text : String = "", tooltip : String  =  "", function : Variant = null, _outline_size : int = 4) -> Button:
	return UIStyle.button(text, tooltip, function)

func _create_styled_tabcontainer(font_size = 12) -> TabContainer:
	var tab_container = TabContainer.new()
	tab_container.add_theme_font_size_override("font_size", font_size); tab_container.custom_minimum_size.y = 200
	tab_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL; tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return tab_container

func _create_styled_acceptdialog(title = "", ok_button_text = "", window_size = Vector2(500, 400)) -> AcceptDialog:
	var dialog = AcceptDialog.new(); dialog.title = title
	dialog.ok_button_text = ok_button_text; dialog.size = window_size; return dialog

func _create_styled_scrollcontainer() -> ScrollContainer:
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL; scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED; return scroll
