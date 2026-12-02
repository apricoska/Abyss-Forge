# SpriteSlicer.gd
# Нарезка листа спрайтов (Assets → правая кнопка → Slice into sprites…): отдельные картинки на листе находятся сами
# (непрозрачные пятна, края подрезаны точно), щелчок выбирает. Выбранное — спрайтом в мире, значком в инвентаре
# или сломанным видом текущего предмета, либо каждая картинка — новым предметом
class_name SpriteSlicer
extends PickerWindow

var ui
var asset: AssetEntry
var image: Image
var rects: Array = []        # [Rect2i]
var selected := -1
var _view: SliceView
var _info: Label
var _gap: SpinBox

func _init(p_ui, p_asset: AssetEntry):
	ui = p_ui; asset = p_asset
	_init_window("Slice %s" % asset.name, Vector2i(960, 640))
	image = Image.load_from_file(asset.full_path())
	var row = UIStyle.hbox(12); set_content(row)
	_view = SliceView.new(); _view.slicer = self; _view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL; _view.custom_minimum_size = Vector2(400, 300); row.add_child(_view)
	var side = UIStyle.vbox(10); side.custom_minimum_size.x = 250; row.add_child(side)
	side.add_child(UIStyle.title("Sprites on the sheet", 15))
	var gap_row = UIStyle.hbox(6); side.add_child(gap_row)
	gap_row.add_child(UIStyle.label("Join parts closer than", 12, UIStyle.TEXT_2))
	_gap = SpinBox.new(); _gap.min_value = 1; _gap.max_value = 32; _gap.value = 4; _gap.suffix = "px"
	_gap.value_changed.connect(func(_v): detect_now()); gap_row.add_child(_gap)
	_info = UIStyle.label("", 12, UIStyle.TEXT_2); _info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; side.add_child(_info)
	for b in [["Use as the world sprite", "Sprite"], ["Use as the inventory icon", "InventoryIcon"], ["Use as the broken sprite", "BrokenSprite"]]:
		var button = UIStyle.button(b[0], "On the item that's open now", func(): _use(b[1])); button.name = "Use" + b[1]; side.add_child(button)
	side.add_child(HSeparator.new())
	side.add_child(UIStyle.button("New item from each sprite", "One new item per sprite found", _items_from_all))
	side.add_child(UIStyle.muted("Click a sprite on the sheet to choose it.", 11))
	detect_now()

func detect_now() -> void:
	rects = detect(image, int(_gap.value)) if image else []
	selected = 0 if not rects.is_empty() else -1
	_update_info(); _view.queue_redraw()

# Непрозрачные пятна: картинка уменьшается в cell раз (так близкие части сливаются), пятна ищутся обходом,
# у каждого — точные края через get_used_rect по исходной картинке
static func detect(img: Image, cell := 4) -> Array:
	if img == null or img.is_empty(): return []
	var src = img.duplicate()
	if src.is_compressed(): src.decompress()
	src.convert(Image.FORMAT_RGBA8)
	var gw = maxi(ceili(src.get_width() / float(cell)), 1); var gh = maxi(ceili(src.get_height() / float(cell)), 1)
	var small = src.duplicate(); small.resize(gw, gh, Image.INTERPOLATE_BILINEAR)
	var filled = PackedByteArray(); filled.resize(gw * gh)
	for y in gh:
		for x in gw:
			if small.get_pixel(x, y).a > 0.01: filled[y * gw + x] = 1
	var out = []
	var seen = PackedByteArray(); seen.resize(gw * gh)
	for start in gw * gh:
		if filled[start] == 0 or seen[start] == 1: continue
		var stack = [start]; seen[start] = 1
		var lo = Vector2i(gw, gh); var hi = Vector2i(-1, -1)
		while not stack.is_empty():
			var i = stack.pop_back()
			var cx = i % gw; var cy = i / gw
			lo = Vector2i(mini(lo.x, cx), mini(lo.y, cy)); hi = Vector2i(maxi(hi.x, cx), maxi(hi.y, cy))
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					var nx = cx + dx; var ny = cy + dy
					if nx < 0 or ny < 0 or nx >= gw or ny >= gh: continue
					var j = ny * gw + nx
					if filled[j] == 1 and seen[j] == 0: seen[j] = 1; stack.append(j)
		var area = Rect2i(lo * cell, (hi - lo + Vector2i.ONE) * cell).intersection(Rect2i(Vector2i.ZERO, src.get_size()))
		var used = src.get_region(area).get_used_rect()
		if used.size.x < 4 or used.size.y < 4: continue
		out.append(Rect2i(area.position + used.position, used.size))
	out.sort_custom(func(a, b): return a.position.y < b.position.y if absi(a.position.y - b.position.y) > 8 else a.position.x < b.position.x)
	return out

func _update_info() -> void:
	if image == null: _info.text = "Couldn't read the image."; return
	_info.text = "%d sprite%s found on %d×%d." % [rects.size(), "" if rects.size() == 1 else "s", image.get_width(), image.get_height()]
	if selected >= 0: _info.text += "\nChosen: %s" % _rect_text(rects[selected])

static func _rect_text(r: Rect2i) -> String:
	return "%d,%d,%d,%d" % [r.position.x, r.position.y, r.size.x, r.size.y]

func select(index: int) -> void:
	selected = index; _update_info(); _view.queue_redraw()

func _use(element: String) -> void:
	if selected < 0: return
	var item: ItemData = ui.current_item
	var comp = item.get_visual_component_by_name(element)
	if comp == null:
		comp = CustomComponent.new(); comp.component_name = element; item.visual_components.append(comp)
	comp.attributes["texture"] = asset.ref_string(); comp.attributes["sourcerect"] = _rect_text(rects[selected])
	if not comp.attributes.has("origin"): comp.attributes["origin"] = "0.5,0.5"
	ui._maybe_take_snapshot(); ui.update_ui_from_item(true)
	ui.toast("%s now uses sprite %d of %s." % [FriendlyNames.sprite_name(element), selected + 1, asset.name])

func _items_from_all() -> void:
	for i in rects.size():
		var item = ItemData.new()
		item.identifier = ui._make_unique_identifier("%s_%d" % [asset.name.get_basename().to_lower().validate_filename(), i + 1])
		item.item_name = "%s %d" % [asset.name.get_basename(), i + 1]
		var sprite = CustomComponent.new(); sprite.component_name = "Sprite"
		sprite.attributes = {"texture": asset.ref_string(), "sourcerect": _rect_text(rects[i]), "origin": "0.5,0.5"}
		item.visual_components.append(sprite)
		ui.add_project_item(item)
	ui.toast("Made %d new items, one per sprite." % rects.size())
	close()

# Лист с рамками найденных картинок; щелчок — выбрать
class SliceView extends Control:
	var slicer
	var _tex: Texture2D

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			var t = _transform()
			var p = (event.position - t.offset) / t.k
			for i in slicer.rects.size():
				if Rect2(slicer.rects[i]).has_point(p): slicer.select(i); return

	func _transform() -> Dictionary:
		if slicer.image == null: return {"k": 1.0, "offset": Vector2.ZERO}
		var s = Vector2(slicer.image.get_size())
		var k = minf(size.x / s.x, size.y / s.y)
		return {"k": k, "offset": (size - s * k) / 2.0}

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UIStyle.INPUT)
		if slicer.image == null: return
		if _tex == null: _tex = ImageTexture.create_from_image(slicer.image)
		var t = _transform()
		draw_texture_rect(_tex, Rect2(t.offset, Vector2(slicer.image.get_size()) * t.k), false)
		for i in slicer.rects.size():
			var r: Rect2 = Rect2(slicer.rects[i])
			var screen = Rect2(t.offset + r.position * t.k, r.size * t.k)
			var chosen = i == slicer.selected
			if chosen: draw_rect(screen, Color(UIStyle.ACCENT, 0.15))
			draw_rect(screen, UIStyle.ACCENT if chosen else Color(UIStyle.ACCENT, 0.45), false, 2.0 if chosen else 1.0)
