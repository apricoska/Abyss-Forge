# ProjectThumbs.gd
# Картинки недавних проектов для главного экрана: значки первых предметов проекта на тёмном фоне
# (user://thumbs/<md5 пути>.png) и коротко о проекте рядом (.json: название, сколько предметов, их имена)
class_name ProjectThumbs
extends RefCounted

const SIZE = Vector2i(320, 190)
const FOLDER = "user://thumbs"
const BACKGROUND = Color("#081E14")

static func _base(project_path: String) -> String:
	return FOLDER.path_join(project_path.md5_text())

# Картинка из значков предметов: один — крупно по центру, 2–4 — сеткой 2×2, больше — 3×2
static func make_image(icons: Array) -> Image:
	var canvas = Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	canvas.fill(BACKGROUND)
	var images = []
	for tex in icons:
		if tex == null: continue
		var img: Image = tex.get_image()
		if img == null or img.is_empty(): continue
		img = img.duplicate()
		if img.is_compressed(): img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		images.append(img)
		if images.size() == 6: break
	if images.is_empty(): return canvas
	var cols = 1 if images.size() == 1 else (2 if images.size() <= 4 else 3)
	var rows = 1 if images.size() == 1 else 2
	var cell = Vector2(SIZE) / Vector2(cols, rows)
	for i in images.size():
		var img: Image = images[i]
		var room = cell - Vector2(16, 16)
		var k = minf(room.x / img.get_width(), room.y / img.get_height())
		var w = maxi(int(img.get_width() * k), 1); var h = maxi(int(img.get_height() * k), 1)
		img.resize(w, h, Image.INTERPOLATE_BILINEAR)
		var at = Vector2(i % cols, i / cols) * cell + (cell - Vector2(w, h)) / 2.0
		canvas.blend_rect(img, Rect2i(0, 0, w, h), Vector2i(at))
	return canvas

# Сохранить картинку и сведения проекта (при открытии и сохранении)
static func save(ui, project: ProjectData) -> void:
	if project.project_path == "": return
	DirAccess.make_dir_recursive_absolute(FOLDER)
	var icons = []
	var names = []
	for item in project.items:
		icons.append(ui.item_thumbnail(item))
		names.append(ui.item_display_name(item))
	make_image(icons).save_png(_base(project.project_path) + ".png")
	# Каждый предмет отдельно — карточка на главном экране показывает их по очереди
	var n = 0
	for tex in icons:
		if tex == null or n >= 6: continue
		make_image([tex]).save_png(_base(project.project_path) + "_i%d.png" % n); n += 1
	for i in range(n, 6):
		if FileAccess.file_exists(_base(project.project_path) + "_i%d.png" % i): DirAccess.remove_absolute(ProjectSettings.globalize_path(_base(project.project_path) + "_i%d.png" % i))
	# Маленькие значки (без фона) для ряда предметов на карточке
	var small = 0
	for tex in icons:
		if small >= LINEUP: break
		var img = _small_icon(tex)
		if img == null: continue
		img.save_png(_base(project.project_path) + "_s%d.png" % small); small += 1
	for i in range(small, LINEUP):
		if FileAccess.file_exists(_base(project.project_path) + "_s%d.png" % i): DirAccess.remove_absolute(ProjectSettings.globalize_path(_base(project.project_path) + "_s%d.png" % i))
	var categories = project.items.map(func(it): return it.category)
	var f = FileAccess.open(_base(project.project_path) + ".json", FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"name": project.project_name, "items": names, "categories": categories, "accent": project.accent_color().to_html()}))

const LINEUP = 6
const SMALL = 40

static func _small_icon(tex: Texture2D) -> Image:
	if tex == null: return null
	var img: Image = tex.get_image()
	if img == null or img.is_empty(): return null
	img = img.duplicate()
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var k = minf(float(SMALL) / img.get_width(), float(SMALL) / img.get_height())
	img.resize(maxi(int(img.get_width() * k), 1), maxi(int(img.get_height() * k), 1), Image.INTERPOLATE_BILINEAR)
	return img

# Маленькие значки предметов проекта (для ряда на карточке)
static func lineup_for(project_path: String) -> Array:
	var out = []
	for i in LINEUP:
		var path = _base(project_path) + "_s%d.png" % i
		if not FileAccess.file_exists(path): break
		var img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img: out.append(ImageTexture.create_from_image(img))
	return out

static func texture_for(project_path: String) -> Texture2D:
	for path in [_base(project_path) + ".png", project_path.get_basename() + "_icon.png"]:
		if FileAccess.file_exists(path):
			var img = Image.load_from_file(ProjectSettings.globalize_path(path) if path.begins_with("user://") else path)
			if img: return ImageTexture.create_from_image(img)
	return null

# Кадры для карточки: общая картинка и предметы по одному
static func frames_for(project_path: String) -> Array:
	var out = []
	var first = texture_for(project_path)
	if first: out.append(first)
	for i in 6:
		var path = _base(project_path) + "_i%d.png" % i
		if not FileAccess.file_exists(path): break
		var img = Image.load_from_file(ProjectSettings.globalize_path(path))
		if img: out.append(ImageTexture.create_from_image(img))
	return out

static func info_for(project_path: String) -> Dictionary:
	var path = _base(project_path) + ".json"
	if not FileAccess.file_exists(path): return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	return data if data is Dictionary else {}
