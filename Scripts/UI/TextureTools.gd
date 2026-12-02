# TextureTools.gd
# Текстура из Assets (правая кнопка → Texture tools…): размер и вес файла с предупреждениями, обрезать прозрачные
# края, добавить поля, изменить размер. Результат — новым ассетом или вместо этого; при замене области спрайтов,
# которые берут картинку отсюда, сдвигаются и масштабируются вместе с ней, чтобы ничего не съехало
class_name TextureTools
extends PickerWindow

var ui
var asset: AssetEntry
var original: Image
var image: Image
var offset := Vector2.ZERO        # как сдвинулись координаты исходной картинки
var scale_k := 1.0                # и во сколько раз она увеличена
var _view: TextureRect
var _info: Label
var _pad: SpinBox
var _resize: SpinBox

func _init(p_ui, p_asset: AssetEntry):
	ui = p_ui; asset = p_asset
	_init_window("Texture: %s" % asset.name, Vector2i(860, 560))
	original = Image.load_from_file(asset.full_path())
	if original and original.is_compressed(): original.decompress()
	if original: original.convert(Image.FORMAT_RGBA8)
	image = original.duplicate() if original else null
	var row = UIStyle.hbox(12); set_content(row)
	var view_panel = PanelContainer.new(); view_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.INPUT, UIStyle.CARD_LINE, 6, 8, 8)); row.add_child(view_panel)
	_view = TextureRect.new(); _view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST; view_panel.add_child(_view)
	var side = UIStyle.vbox(8); side.custom_minimum_size.x = 260; row.add_child(side)
	_info = UIStyle.label("", 12, UIStyle.TEXT_2); _info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; side.add_child(_info)
	side.add_child(UIStyle.button("Trim transparent edges", "Cut away empty borders", trim))
	var pad_row = UIStyle.hbox(6); side.add_child(pad_row)
	_pad = SpinBox.new(); _pad.min_value = 1; _pad.max_value = 128; _pad.value = 4; _pad.suffix = "px"; pad_row.add_child(_pad)
	pad_row.add_child(UIStyle.button("Add padding", "Empty border around the picture", func(): pad(int(_pad.value))))
	var size_row = UIStyle.hbox(6); side.add_child(size_row)
	_resize = SpinBox.new(); _resize.min_value = 10; _resize.max_value = 400; _resize.value = 50; _resize.suffix = "%"; size_row.add_child(_resize)
	size_row.add_child(UIStyle.button("Resize", "Scale the picture", func(): resize(_resize.value / 100.0)))
	side.add_child(UIStyle.button("Undo changes", "Back to the file as it is", func(): image = original.duplicate(); offset = Vector2.ZERO; scale_k = 1.0; _refresh()))
	side.add_child(HSeparator.new())
	var save_new = UIStyle.button("Save as a new asset", "Keeps the original; the new one is embedded in the project", func(): save(false), "PrimaryButton"); side.add_child(save_new)
	side.add_child(UIStyle.button("Replace this asset", "Sprites that use it are moved and scaled to match", func(): save(true)))
	_refresh()

func _refresh() -> void:
	if image == null: _info.text = "Couldn't read the image."; return
	_view.texture = ImageTexture.create_from_image(image)
	var w = image.get_width(); var h = image.get_height()
	var lines = ["%d × %d px" % [w, h], "File: %s" % _size_text(asset.bytes().size())]
	var used = image.get_used_rect()
	if used.size != image.get_size(): lines.append("%d px of empty border could be trimmed." % (w * h - used.size.x * used.size.y))
	if maxi(w, h) > 4096: lines.append("Over 4096 px — too big for many graphics cards.")
	if not (_pow2(w) and _pow2(h)): lines.append("Not a power-of-two size — fine for the game, just slightly less efficient.")
	var uses = ui.current_project.asset_uses(asset).size()
	lines.append("Used by %d sprite%s." % [uses, "" if uses == 1 else "s"])
	if offset != Vector2.ZERO or scale_k != 1.0: lines.append("Changed (not saved yet).")
	_info.text = "\n".join(lines)

static func _pow2(v: int) -> bool:
	return v > 0 and (v & (v - 1)) == 0

static func _size_text(bytes: int) -> String:
	return "%d KB" % (bytes / 1024) if bytes < 1048576 else "%s MB" % snappedf(bytes / 1048576.0, 0.1)

func trim() -> void:
	var used = image.get_used_rect()
	if not used.has_area() or used.size == image.get_size(): return
	image = image.get_region(used); offset -= Vector2(used.position); _refresh()

func pad(px: int) -> void:
	var bigger = Image.create(image.get_width() + px * 2, image.get_height() + px * 2, false, Image.FORMAT_RGBA8)
	bigger.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i(px, px))
	image = bigger; offset += Vector2(px, px); _refresh()

func resize(k: float) -> void:
	image.resize(maxi(int(image.get_width() * k), 1), maxi(int(image.get_height() * k), 1), Image.INTERPOLATE_LANCZOS)
	offset *= k; scale_k *= k; _refresh()

# Новые координаты области спрайта: (старые × масштаб) + сдвиг
func map_rect(r: Rect2) -> Rect2:
	return Rect2(r.position * scale_k + offset, r.size * scale_k)

func save(replace: bool) -> void:
	var data = image.save_png_to_buffer()
	if replace:
		asset.embedded = true; asset.data = data; asset._cache_path = ""
		if not asset.name.to_lower().ends_with(".png"): ui.current_project.rename_asset(asset, asset.name.get_basename() + ".png")
		for u in ui.current_project.asset_uses(asset):
			var comp: CustomComponent = u[1]
			var rect_text = str(comp.attributes.get("sourcerect", ""))
			if rect_text == "": continue
			var r = ItemPreview._parse_rect(rect_text)
			var m = map_rect(r)
			comp.attributes["sourcerect"] = "%d,%d,%d,%d" % [roundi(m.position.x), roundi(m.position.y), roundi(m.size.x), roundi(m.size.y)]
		ui.toast("Replaced %s; sprites that use it were moved to match." % asset.name)
	else:
		var copy = AssetEntry.new(); copy.name = ui.current_project.unique_asset_name(asset.name.get_basename() + "_edited.png")
		copy.embedded = true; copy.data = data; copy.source_path = ""
		ui.current_project.assets.append(copy)
		ui.toast("Saved %s to Assets (embedded in the project)." % copy.name)
	ui._mark_unsaved(); ui._image_cache.clear(); ui._thumb_cache.clear()
	ui.refresh_assets(); ui.update_ui_from_item(true)
	close()
