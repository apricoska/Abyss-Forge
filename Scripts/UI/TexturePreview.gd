# TexturePreview.gd
# Картинка части с текстурой (Sprite, LightTexture, InventoryIcon, Crosshair…) прямо на её странице: слева — то, что
# попадёт в игру (область sourcerect, крупно, на шахматке, с точкой origin), справа — вся текстура с рамкой области.
# Обновляется, когда меняют texture, sourcerect или origin
class_name TexturePreview
extends PanelContainer

const BIG = 200.0
const SMALL = 140.0

var ui
var comp: CustomComponent
var _row: HBoxContainer
var _seen := ""
var _check := 0.0

func _init(p_ui, p_comp: CustomComponent):
	ui = p_ui; comp = p_comp; name = "TexturePreview"
	theme_type_variation = "Card"
	_row = UIStyle.hbox(16); add_child(_row)
	refresh()

# Поменяли texture, sourcerect или origin (в форме, в своих атрибутах, маркером в превью) — перерисовать
func _signature() -> String:
	return "%s|%s|%s" % [ItemPreview._attr(comp, "texture"), ItemPreview._attr(comp, "sourcerect"), ItemPreview._attr(comp, "origin")]

func _process(delta: float) -> void:
	_check -= delta
	if _check > 0.0: return
	_check = 0.3
	if _signature() != _seen: refresh()

static func has_texture(c: CustomComponent) -> bool:
	return c != null and ItemPreview._attr(c, "texture") != ""

func refresh() -> void:
	_seen = _signature()
	for child in _row.get_children(): _row.remove_child(child); child.queue_free()
	var path = ItemPreview._attr(comp, "texture")
	var full = ItemIcons._image_texture(ui, path)
	if full == null:
		_row.add_child(UIStyle.label("The texture isn't found: %s" % path, 12, UIStyle.WARN)); return
	var tex_size = full.get_size()
	var rect_text = ItemPreview._attr(comp, "sourcerect")
	var rect = ItemPreview._parse_rect(rect_text).intersection(Rect2(Vector2.ZERO, tex_size)) if rect_text != "" else Rect2()
	var part: Texture2D = ItemIcons.region_texture(ui, path, rect)
	# То, что увидит игра
	var left = UIStyle.vbox(4); _row.add_child(left)
	var big = Shown.new(); big.texture = part; big.origin = _origin(); big.box = _fit(part.get_size(), BIG); big.name = "Part"
	left.add_child(big)
	var shown_size = rect.size if rect.has_area() else tex_size
	left.add_child(UIStyle.label("%d × %d px%s" % [shown_size.x, shown_size.y, " · dot = origin" if big.origin != Vector2(-1, -1) else ""], 11, UIStyle.TEXT_2))
	# Вся текстура с рамкой области
	if rect.has_area() and rect.size != tex_size:
		var right = UIStyle.vbox(4); _row.add_child(right)
		var whole = Shown.new(); whole.texture = full; whole.area = rect; whole.box = _fit(tex_size, SMALL); whole.name = "Whole"
		right.add_child(whole)
		right.add_child(UIStyle.label("%s · %d × %d px" % [path.get_file(), tex_size.x, tex_size.y], 11, UIStyle.MUTED))

# origin — доли (0..1) от области; в Sprite игры он 0.5,0.5 по умолчанию
func _origin() -> Vector2:
	var text = ItemPreview._attr(comp, "origin")
	if text == "": return Vector2(0.5, 0.5) if comp.component_name.to_lower() in ["sprite", "inventoryicon", "brokensprite", "decorativesprite"] else Vector2(-1, -1)
	var v = ItemPreview._parse_vec(text)
	return v

static func _fit(tex_size: Vector2, limit: float) -> Vector2:
	if tex_size.x <= 0.0 or tex_size.y <= 0.0: return Vector2(limit, limit)
	var k = minf(limit / tex_size.x, limit / tex_size.y)
	k = minf(k, 4.0)   # маленькие картинки — не больше ×4
	return (tex_size * k).floor()

# Картинка на шахматке; area — рамка на ней (в пикселях текстуры), origin — точка (доли)
class Shown extends Control:
	var texture: Texture2D
	var box := Vector2(100, 100)
	var area := Rect2()
	var origin := Vector2(-1, -1)

	func _ready() -> void:
		custom_minimum_size = box; texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		var cell = 8.0
		for y in ceili(box.y / cell):
			for x in ceili(box.x / cell):
				var c = Color(0.16, 0.18, 0.17) if (x + y) % 2 == 0 else Color(0.11, 0.13, 0.12)
				draw_rect(Rect2(Vector2(x, y) * cell, Vector2(cell, cell)).intersection(Rect2(Vector2.ZERO, box)), c)
		if texture == null: return
		draw_texture_rect(texture, Rect2(Vector2.ZERO, box), false)
		var k = box / texture.get_size()
		if area.has_area():
			draw_rect(Rect2(area.position * k, area.size * k), UIStyle.ACCENT, false, 2.0)
		if origin != Vector2(-1, -1):
			var at = origin * box
			draw_circle(at, 4.0, Color(0, 0, 0, 0.7)); draw_circle(at, 2.5, Color("#FFB347"))
		draw_rect(Rect2(Vector2.ZERO, box), Color(1, 1, 1, 0.12), false, 1.0)
