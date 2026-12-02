# GameExamples.gd
# Какие значения у этой настройки в предметах игры: «e.g.» у строки настройки открывает список
# (сначала предметы той же категории) с кнопкой «Use» — взять значение себе
class_name GameExamples
extends RefCounted

const MAX_PER_KEY = 80
static var _index := {}          # "элемент|атрибут" → [{item, value}]
static var _folder := ""

static func _build(ui) -> void:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	if catalog == null or not catalog.is_loaded: return
	if _folder == ui.game_folder() and not _index.is_empty(): return
	_index.clear(); _folder = ui.game_folder()
	for item in catalog.items:
		if item.has_meta("variant_of"): continue
		var seen = {}   # у предмета один пример на ключ
		for array_name in ItemData.COMPONENT_ARRAYS:
			for comp in item.get(array_name): _add(item, comp, seen)

static func _add(item: ItemData, comp: CustomComponent, seen: Dictionary) -> void:
	var element = comp.component_name.to_lower() + "|"
	for key in comp.attributes:
		var k = element + str(key).to_lower()
		if seen.has(k): continue
		seen[k] = true
		var list = _index.get(k)
		if list == null: list = []; _index[k] = list
		if list.size() < MAX_PER_KEY: list.append({"item": item, "value": str(comp.attributes[key])})
	for sub in comp.subcomponents: _add(item, sub, seen)

static func examples(ui, element: String, attr: String, category := "", count := 8) -> Array:
	_build(ui)
	var list: Array = _index.get("%s|%s" % [element.to_lower(), attr.to_lower()], []).duplicate()
	var cat = category.split(",")[0].strip_edges().to_lower()
	list.sort_custom(func(a, b):
		var ac = a.item.category.to_lower().begins_with(cat) and cat != ""
		var bc = b.item.category.to_lower().begins_with(cat) and cat != ""
		return ac and not bc)
	return list.slice(0, count)

static func has_examples(ui, element: String, attr: String) -> bool:
	_build(ui)
	return _index.has("%s|%s" % [element.to_lower(), attr.to_lower()])

# Всплывающий список под кнопкой: значок, имя, значение, «Use»
static func show_popup(ui, anchor: Control, element: String, attr: String, on_use: Callable) -> void:
	var catalog = VanillaCatalog.for_folder(ui.game_folder())
	var popup = PopupPanel.new(); popup.name = "ExamplesPopup"
	var col = UIStyle.vbox(4); popup.add_child(col)
	col.add_child(UIStyle.label("What the game's items use", 12, UIStyle.MUTED))
	for e in examples(ui, element, attr, ui.current_item.category):
		var row = UIStyle.hbox(8); col.add_child(row)
		var icon = TextureRect.new(); icon.texture = ItemIcons.item_icon(ui, e.item); icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED; row.add_child(icon)
		var name = UIStyle.label(catalog.display_name(e.item) if catalog else e.item.identifier, 13); name.custom_minimum_size.x = 150; name.clip_text = true; row.add_child(name)
		var value = UIStyle.mono(e.value, 12, UIStyle.TEXT); value.custom_minimum_size.x = 110; value.clip_text = true; row.add_child(value)
		row.add_child(UIStyle.button("Use", "Set this value", func(): on_use.call(e.value); popup.hide(), "AccentLink"))
	popup.popup_hide.connect(popup.queue_free)
	ui.add_child(popup)
	popup.popup(Rect2i(Vector2i(anchor.global_position + Vector2(0, anchor.size.y)), Vector2i(380, 0)))
