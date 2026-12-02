# GameIcons.gd
# Значки из игры для интерфейса: у страниц (Shop — кошелёк, Crafting — фабрикатор...), у поведений (стреляет — револьвер,
# держится в руках — рука...), картинки для шапок страниц и цвет категории предмета (как редкость: оружие красное,
# медицина зелёная...). Нет папки игры — значков нет, всё остальное работает
class_name GameIcons
extends RefCounted

const INVENTORY_ATLAS = "Content/UI/InventoryUIAtlas.png"
const HAND = Rect2(762, 0, 128, 128)
const WALLET = Rect2(932, 742, 34, 32)
# Цвет страницы: вкладка в списке и край заголовка страницы (части поведения — цвет акцента)
const PAGE_COLORS = {"overview": Color("#4FD1A5"), "looks": Color("#B58CF0"), "shop": Color("#E8C15A"), "crafting": Color("#E8925A"),
	"deconstruction": Color("#D07A68"), "physics": Color("#6AB8F0"), "component": Color("#5FC9B0")}

static func page_color(page: String) -> Color:
	return PAGE_COLORS.get(page, PAGE_COLORS.component)

# Страница, которой принадлежит открытая сейчас (часть магазина — Shop, поведение — component)
static func current_page(ui) -> String:
	if ui.page_name != "component": return ui.page_name
	var chain = ui.component_chain(ui.page_comp)
	return ui.ARRAY_PAGES.get(chain[0], "component") if not chain.is_empty() else "component"

const PAGE_ITEMS = {"crafting": "fabricator", "deconstruction": "deconstructor", "physics": "metalcrate", "looks": "sprayer"}
const BEHAVIOR_ITEMS = {
	"RangedWeapon": "revolver", "MeleeWeapon": "crowbar", "Throwable": "fraggrenade", "Projectile": "riflebullet",
	"ItemContainer": "toolbox", "Wearable": "divingsuit", "LightComponent": "flashlight", "Propulsion": "underwaterscooter",
	"Powered": "batterycell", "PowerContainer": "batterycell", "RepairTool": "weldingtool", "MedicalTool": "antibleeding1",
	"Sprayer": "sprayer", "Fabricator": "fabricator", "Deconstructor": "deconstructor", "AITarget": "sonarbeacon",
	"ItemLabel": "screwdriver", "ConnectionPanel": "screwdriver", "Quality": "wrench",
}
const HAND_BEHAVIORS = ["Holdable", "Pickable"]
# Цвет категории — полоска у предмета в списке и рамка значка
const CATEGORY_COLORS = {
	"weapon": Color("#E0674F"), "medical": Color("#62C77A"), "equipment": Color("#5AA9E6"), "diving": Color("#4FC4D6"),
	"material": Color("#A3A39A"), "fuel": Color("#E8B04B"), "electrical": Color("#E8D25A"), "machine": Color("#D98A3D"),
	"alien": Color("#B07CE0"), "decorative": Color("#D07CB2"), "misc": Color("#8CA79A"),
}
const PAGE_ART = {"shop": "Content/Map/LocationPortraits/HabitationOutpost.png", "home": "Content/Map/LocationPortraits/MainMenu1.png"}

static func _game_item(ui, identifier: String) -> ItemData:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog == null or not catalog.is_loaded: return null
	return catalog.find(identifier)

static func _item_icon(ui, identifier: String) -> Texture2D:
	var item = _game_item(ui, identifier)
	return ItemIcons.item_icon(ui, item) if item else null

# Значок страницы предмета в боковой панели
static func page_icon(ui, page: String) -> Texture2D:
	match page:
		"overview": return ui.item_thumbnail(ui.current_item)
		"shop": return ItemIcons.region_texture(ui, INVENTORY_ATLAS, WALLET)
	return _item_icon(ui, PAGE_ITEMS.get(page, ""))

# Значок поведения: предмет игры, который так же себя ведёт
static func behavior_icon(ui, component_name: String) -> Texture2D:
	if component_name in HAND_BEHAVIORS: return ItemIcons.region_texture(ui, INVENTORY_ATLAS, HAND)
	if BEHAVIOR_ITEMS.has(component_name): return _item_icon(ui, BEHAVIOR_ITEMS[component_name])
	return null

# Большая картинка в шапке страницы (бледная, справа)
static func page_art(ui, page: String) -> Texture2D:
	if PAGE_ART.has(page):
		var path = ui.game_folder().path_join(PAGE_ART[page])
		if FileAccess.file_exists(path): return ItemIcons.region_texture(ui, PAGE_ART[page], Rect2())
	if PAGE_ITEMS.has(page) and page != "looks": return _item_icon(ui, PAGE_ITEMS[page])
	if page == "looks" or page == "overview": return ui.item_thumbnail(ui.current_item)
	return null

static func category_color(category: String) -> Color:
	var first = category.split(",")[0].strip_edges().to_lower() if category != "" else "misc"
	return CATEGORY_COLORS.get(first, CATEGORY_COLORS.misc)

# Полоска цвета категории (слева у строки предмета)
static func category_stripe(category: String, height := 22.0) -> ColorRect:
	var stripe = ColorRect.new(); stripe.color = category_color(category)
	stripe.custom_minimum_size = Vector2(3, height); stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stripe.tooltip_text = category
	return stripe
