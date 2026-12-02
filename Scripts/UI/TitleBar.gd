# TitleBar.gd
# Своя полоса заголовка окна (окно без системной рамки, как в Mathcad или Photoshop): значок, меню, Options,
# вкладки открытых проектов (и «Home» — главный экран), «+», пустое место, за которое окно тянут
# (двойной щелчок — развернуть), и кнопки окна: свернуть, развернуть, закрыть
class_name TitleBar
extends PanelContainer

const HEIGHT = 38
const ITEM_HEIGHT = 30                 # всё в полосе одной высоты (кроме кнопок окна — они во всю высоту)

var ui
var tabs: HBoxContainer
var _max_button: Button
var _window_buttons: HBoxContainer
var _actions_slot: HBoxContainer
var _restore_rect := Rect2i()          # где было окно до «развернуть»
var maximized := false

func _init(p_ui, menu_bar: Control):
	ui = p_ui
	theme_type_variation = "TitleBar"; custom_minimum_size.y = HEIGHT
	var row = UIStyle.hbox(4); add_child(row)
	row.add_child(UIStyle.margin(6))
	var logo = TextureRect.new(); logo.texture = load("res://Assets/Ico AbyssForge.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.custom_minimum_size = Vector2(22, 22); logo.mouse_filter = Control.MOUSE_FILTER_IGNORE; row.add_child(logo)
	menu_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(menu_bar)
	# Options — как пункт меню (тот же вид), но сразу открывает окно
	var options = UIStyle.button("Options", "Volume, Barotrauma folder, look of the editor… (Ctrl+,)", func(): ui.show_options(), "MenuBarButton")
	options.name = "OptionsButton"; _fit(options); row.add_child(options)
	row.add_child(_divider())
	# Вкладки и «+» — в полосе, которая сжимается (колесо мыши листает): полоса не вытесняет кнопки окна
	var strip = ScrollContainer.new(); strip.name = "TabStrip"
	strip.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER; strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL; strip.size_flags_stretch_ratio = 4.0
	strip.custom_minimum_size.y = ITEM_HEIGHT; strip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	strip.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			strip.scroll_horizontal += 60 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60; strip.accept_event()
		else: _on_drag_input(e))
	row.add_child(strip)
	var strip_row = UIStyle.hbox(2); strip.add_child(strip_row)
	tabs = UIStyle.hbox(2); tabs.name = "ProjectTabs"; tabs.size_flags_vertical = Control.SIZE_SHRINK_CENTER; strip_row.add_child(tabs)
	var add = UIStyle.button("+", "New project (Ctrl+N)", func(): ui._on_file_new(), "MenuBarButton")
	_fit(add); add.custom_minimum_size.x = 30; strip_row.add_child(add)
	# Пустое место — за него окно перетаскивают
	var drag = Control.new(); drag.size_flags_horizontal = Control.SIZE_EXPAND_FILL; drag.mouse_filter = Control.MOUSE_FILTER_STOP
	drag.custom_minimum_size.x = 40
	drag.gui_input.connect(_on_drag_input); drag.name = "DragArea"
	row.add_child(drag)
	_actions_slot = UIStyle.hbox(4); _actions_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER; row.add_child(_actions_slot)
	row.add_child(UIStyle.margin(6))
	_window_buttons = UIStyle.hbox(0); row.add_child(_window_buttons)
	_window_buttons.add_child(_window_button("—", "Minimize", "WindowButton", func(): get_window().mode = Window.MODE_MINIMIZED))
	_max_button = _window_button("☐", "Maximize", "WindowButton", toggle_maximized)
	_window_buttons.add_child(_max_button)
	_window_buttons.add_child(_window_button("✕", "Close", "WindowCloseButton", func(): ui._request_quit()))
	set_frame(true)

func _window_button(text: String, tip: String, variation: String, on_pressed: Callable) -> Button:
	var b = UIStyle.button(text, tip, on_pressed, variation)
	b.custom_minimum_size = Vector2(46, HEIGHT - 2); b.focus_mode = Control.FOCUS_NONE
	return b

func _fit(control: Control) -> void:
	control.custom_minimum_size.y = ITEM_HEIGHT; control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.focus_mode = Control.FOCUS_NONE

func _divider() -> Control:
	var line = VSeparator.new(); line.custom_minimum_size.y = 20; line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return line

# Действия открытого проекта (отмена, запуск игры) — справа; на главном экране их нет
func set_actions(actions: Control) -> void:
	_actions_slot.add_child(actions)

func show_actions(on: bool) -> void:
	_actions_slot.visible = on

# Своя рамка (кнопки окна здесь) или системная (кнопки — у системы)
func set_frame(custom: bool) -> void:
	_window_buttons.visible = custom

# Вкладки: Home и проекты; у изменённого — «•», крестик закрывает, средняя кнопка мыши — тоже
func refresh_tabs(sessions: Array, active: Dictionary, home_shown: bool) -> void:
	for child in tabs.get_children(): child.queue_free()
	var home = UIStyle.button("⌂ Home", "Start screen: recent projects, new, open", func(): ui.show_home(), "ProjectTabSelected" if home_shown else "ProjectTab")
	home.name = "HomeTab"; _fit(home); tabs.add_child(home)
	show_actions(not home_shown)
	for s in sessions:
		var selected = not home_shown and is_same(s, active)
		var unsaved: bool = ui._has_unsaved_changes if is_same(s, active) else s.unsaved
		var name = s.project.project_name if s.project.project_name != "" else "Untitled"
		# Вкладка — одна кнопка, крестик внутри неё справа (место под него — пробелы в тексте)
		var b = UIStyle.button(name + (" •" if unsaved else "") + "      ", s.project.project_path if s.project.project_path != "" else "Not saved yet",
			func(): ui.activate_session(s), "ProjectTabSelected" if selected else "ProjectTab")
		_fit(b); b.custom_minimum_size.x = 100; b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_MIDDLE: ui.close_session(s))
		var close = UIStyle.button("×", "Close this project (Ctrl+W)", func(): ui.close_session(s), "TabCloseButton")
		close.focus_mode = Control.FOCUS_NONE; close.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		close.offset_left = -24; close.offset_right = -4; close.offset_top = 5; close.offset_bottom = -5
		b.add_child(close)
		# Цвет проекта — полоска внизу вкладки
		var stripe = ColorRect.new(); stripe.color = s.project.accent_color(); stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); stripe.offset_top = -3 if selected else -2; stripe.offset_left = 6; stripe.offset_right = -6
		stripe.name = "Accent"; b.add_child(stripe)
		tabs.add_child(b)

func _on_drag_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed): return
	if event.double_click: toggle_maximized(); return
	if not get_window().borderless: return
	if maximized:
		# Тянут развёрнутое — сначала вернуть прежний размер, курсор остаётся на той же доле ширины
		var k = event.position.x / maxf(size.x, 1.0)
		maximized = false
		var mouse = DisplayServer.mouse_get_position()
		get_window().size = _restore_rect.size
		get_window().position = Vector2i(mouse.x - int(_restore_rect.size.x * k), mouse.y - int(event.position.y))
		_update_max_button()
	DisplayServer.window_start_drag(get_window().get_window_id())

# Развернуть на рабочую область экрана (без панели задач) и обратно
func toggle_maximized() -> void:
	var w = get_window()
	if not w.borderless:
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_MAXIMIZED else Window.MODE_MAXIMIZED
		return
	if maximized:
		w.position = _restore_rect.position; w.size = _restore_rect.size
		maximized = false
	else:
		_restore_rect = Rect2i(w.position, w.size)
		var area = DisplayServer.screen_get_usable_rect(w.current_screen)
		w.position = area.position; w.size = area.size
		maximized = true
	_update_max_button()

func _update_max_button() -> void:
	_max_button.text = "❐" if maximized else "☐"
	_max_button.tooltip_text = "Restore" if maximized else "Maximize"

# Края окна без рамки: за них окно тянут, меняя размер (8 полосок поверх всего)
class ResizeGrips extends Control:
	const EDGE = 5
	var bar: TitleBar

	func _init(p_bar: TitleBar):
		bar = p_bar
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var e = DisplayServer
		_grip(e.WINDOW_EDGE_TOP, Control.CURSOR_VSIZE, [0, 0, 1, 0], [EDGE, 0, -EDGE, EDGE])
		_grip(e.WINDOW_EDGE_BOTTOM, Control.CURSOR_VSIZE, [0, 1, 1, 1], [EDGE, -EDGE, -EDGE, 0])
		_grip(e.WINDOW_EDGE_LEFT, Control.CURSOR_HSIZE, [0, 0, 0, 1], [0, EDGE, EDGE, -EDGE])
		_grip(e.WINDOW_EDGE_RIGHT, Control.CURSOR_HSIZE, [1, 0, 1, 1], [-EDGE, EDGE, 0, -EDGE])
		_grip(e.WINDOW_EDGE_TOP_LEFT, Control.CURSOR_FDIAGSIZE, [0, 0, 0, 0], [0, 0, EDGE * 2, EDGE * 2])
		_grip(e.WINDOW_EDGE_BOTTOM_RIGHT, Control.CURSOR_FDIAGSIZE, [1, 1, 1, 1], [-EDGE * 2, -EDGE * 2, 0, 0])
		_grip(e.WINDOW_EDGE_TOP_RIGHT, Control.CURSOR_BDIAGSIZE, [1, 0, 1, 0], [-EDGE * 2, 0, 0, EDGE * 2])
		_grip(e.WINDOW_EDGE_BOTTOM_LEFT, Control.CURSOR_BDIAGSIZE, [0, 1, 0, 1], [0, -EDGE * 2, EDGE * 2, 0])

	func _grip(edge: int, cursor: int, anchors: Array, offsets: Array) -> void:
		var g = Control.new(); g.mouse_filter = Control.MOUSE_FILTER_STOP; g.mouse_default_cursor_shape = cursor
		g.anchor_left = anchors[0]; g.anchor_top = anchors[1]; g.anchor_right = anchors[2]; g.anchor_bottom = anchors[3]
		g.offset_left = offsets[0]; g.offset_top = offsets[1]; g.offset_right = offsets[2]; g.offset_bottom = offsets[3]
		g.gui_input.connect(func(event):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not bar.maximized:
				DisplayServer.window_start_resize(edge, get_window().get_window_id()))
		add_child(g)

	func _process(_delta: float) -> void:
		visible = get_window().borderless and not bar.maximized
