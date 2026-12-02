# XmlWindow.gd
# File → Preview XML (Ctrl+Shift+X): XML открытой части в отдельном окне. Обновляется само после правок, щелчок по
# атрибуту открывает его настройку. Не модальное — можно править и смотреть, как меняется XML; размер — за края
class_name XmlWindow
extends Window

var ui

func _init(p_ui):
	ui = p_ui; name = "XmlWindow"
	title = "Preview XML"; wrap_controls = false; transient = true; exclusive = false
	min_size = Vector2i(320, 240); size = Vector2i(520, 560)
	close_requested.connect(close)
	window_input.connect(func(e): if e.is_action_pressed("ui_cancel"): close())
	var panel: XmlPanel = ui.xml_panel
	if panel.get_parent(): panel.get_parent().remove_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT); panel.custom_minimum_size.x = 0
	panel.visible = true
	add_child(panel)
	WindowGrips.add_to(self)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		var panel = ui.xml_panel
		if is_instance_valid(panel) and panel.get_parent() == self:
			remove_child(panel); ui._parking.add_child(panel)

func open() -> void:
	var r: Rect2i = ui.user_settings.xml_rect
	if r.size.x >= min_size.x and r.size.y >= min_size.y:
		size = r.size; position = r.position
	else:
		var host = ui.get_viewport().get_visible_rect().size
		size = Vector2i(520, mini(620, int(host.y) - 120)); position = Vector2i(int(host.x) - size.x - 40, 70)
	show()
	ui.xml_panel.refresh()
	grab_focus()

func toggle() -> void:
	if visible: close()
	else: open()

func close() -> void:
	ui.user_settings.xml_rect = Rect2i(position, size); ui.user_settings.save_settings()
	hide()
