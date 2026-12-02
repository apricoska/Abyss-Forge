# PickerWindow.gd
# Окно выбора без кнопок внизу: закрывается крестиком в заголовке или Esc, выбирают прямо в окне (щелчком).
# Содержимое (set_content) всегда ровно по размеру окна — длинные списки прокручиваются внутри, а не раздвигают окно
class_name PickerWindow
extends Window

var _body: MarginContainer

func _init_window(title_text: String, window_size: Vector2i) -> void:
	title = title_text; size = window_size
	wrap_controls = false; transient = true; exclusive = true; min_size = Vector2i(480, 340)
	close_requested.connect(close)
	window_input.connect(func(e): if e.is_action_pressed("ui_cancel"): close())
	var background = PanelContainer.new()
	background.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PAGE, Color.TRANSPARENT, 0, 12, 10))
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	_body = MarginContainer.new()
	background.add_child(_body)
	WindowGrips.add_to(self)          # размер — за любой край

func set_content(content: Control) -> void:
	_body.add_child(content)

# Показать по центру, не больше 90% главного окна
func open() -> void:
	popup_centered_clamped(size, 0.9)

func close() -> void:
	hide(); queue_free()
