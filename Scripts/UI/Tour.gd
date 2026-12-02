# Tour.gd
# Знакомство с редактором при первом открытом проекте: окно затемняется, кроме одной области, рядом — карточка
# «что это» и Next / Skip. Шаги — [элемент, заголовок, текст]; невидимые элементы пропускаются.
# По окончании (или Skip) — tour_done в настройках
class_name Tour
extends Control

var ui
var steps: Array = []
var index := 0
var _card: PanelContainer
var _title: Label
var _text: Label
var _count: Label
var _next: Button

func _init(p_ui):
	ui = p_ui
	name = "Tour"
	set_anchors_preset(Control.PRESET_FULL_RECT); mouse_filter = Control.MOUSE_FILTER_STOP
	steps = [
		[ui._side_column, "Your items", "Every item of this project and its pages. Click an item to edit it; \"+ Add\" gives it behaviors like shooting or light. Under it, the Library (Ctrl+L) holds the game's items and your textures and sounds — drag them into the sandbox, recipes and fields. File → Preview XML shows the XML."],
		[ui.page_scroll, "Settings in plain words", "The pages of the selected item: Overview, Looks, Crafting, Store… Hover a dotted word to see what it means."],
		[ui.preview, "Live preview", "How the item looks: on its texture, in a character's hands (a playable sandbox with a dummy), in storage. It updates as you edit."],
		[ui.title_bar.find_child("ProjectActions", true, false) if ui.title_bar else null, "Export and test", "Export Mod builds the mod folder. Ctrl+Shift+R exports it, turns it on in the game and starts Barotrauma."],
		[ui.menu_bar, "Find anything", "Ctrl+K searches items, pages, settings and actions. Ctrl+Shift+H lists every shortcut."]]
	steps = steps.filter(func(s): return s[0] != null and is_instance_valid(s[0]) and s[0].is_visible_in_tree())
	_card = UIStyle.panel("Card"); _card.custom_minimum_size.x = 340; add_child(_card)
	var col = UIStyle.vbox(8); _card.add_child(col)
	_count = UIStyle.label("", 11, UIStyle.MUTED); col.add_child(_count)
	_title = UIStyle.label("", 17, UIStyle.TEXT); _title.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(_title)
	_text = UIStyle.label("", 13, UIStyle.TEXT_2); _text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _text.custom_minimum_size.x = 316; col.add_child(_text)
	var buttons = UIStyle.hbox(8); buttons.alignment = BoxContainer.ALIGNMENT_END; col.add_child(buttons)
	var skip = UIStyle.button("Skip", "", finish, "FlatButton"); skip.name = "Skip"; buttons.add_child(skip)
	_next = UIStyle.button("Next", "", next, "PrimaryButton"); _next.name = "Next"; buttons.add_child(_next)

func _ready():
	resized.connect(_place)
	_show()

func next() -> void:
	index += 1
	if index >= steps.size(): finish(); return
	_show()

func finish() -> void:
	ui.user_settings.tour_done = true; ui.user_settings.save_settings()
	queue_free()

func _show() -> void:
	if steps.is_empty(): finish(); return
	var s = steps[index]
	_count.text = "%d of %d" % [index + 1, steps.size()]
	_title.text = s[1]; _text.text = s[2]
	_next.text = "Done" if index == steps.size() - 1 else "Next"
	_place(); queue_redraw()

func target_rect() -> Rect2:
	if steps.is_empty() or not is_instance_valid(steps[index][0]): return Rect2()
	var r: Rect2 = steps[index][0].get_global_rect()
	return Rect2(r.position - global_position, r.size).grow(4)

# Карточка — справа от области, если влезает, иначе слева / под ней; всегда в окне
func _place() -> void:
	if _card == null: return
	var r = target_rect()
	var card_size = _card.get_combined_minimum_size()
	var at = Vector2(r.end.x + 16, r.position.y + 24)
	if at.x + card_size.x > size.x: at.x = r.position.x - card_size.x - 16
	if at.x < 8: at = Vector2(r.get_center().x - card_size.x / 2.0, r.end.y + 16)
	at.x = clampf(at.x, 8, maxf(size.x - card_size.x - 8, 8)); at.y = clampf(at.y, 8, maxf(size.y - card_size.y - 8, 8))
	_card.position = at; _card.size = card_size
	queue_redraw()

func _draw() -> void:
	var r = target_rect()
	var dim = Color(0, 0, 0, 0.62)
	draw_rect(Rect2(0, 0, size.x, r.position.y), dim)
	draw_rect(Rect2(0, r.end.y, size.x, size.y - r.end.y), dim)
	draw_rect(Rect2(0, r.position.y, r.position.x, r.size.y), dim)
	draw_rect(Rect2(r.end.x, r.position.y, size.x - r.end.x, r.size.y), dim)
	draw_rect(r, UIStyle.ACCENT, false, 2.0)

func _gui_input(event: InputEvent) -> void:
	accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if event.pressed and event.keycode == KEY_ESCAPE: finish(); get_viewport().set_input_as_handled()
	elif event.pressed and event.keycode in [KEY_ENTER, KEY_SPACE, KEY_RIGHT]: next(); get_viewport().set_input_as_handled()
