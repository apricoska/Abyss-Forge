# UIStyle.gd
# Цвета, тема и готовые элементы интерфейса. Тема ставится на корень окна (MainUI) — все элементы,
# включая диалоги, получают её сами, отдельные .tres-темы не нужны
class_name UIStyle
extends RefCounted

static var BG := Color("#030B07")   # окно
static var BAR := Color("#041009")   # верхняя и нижняя полосы, панели по краям
static var PAGE := Color("#06140D")   # страница в центре
static var LINE := Color("#10382A")   # границы панелей
static var ROW_LINE := Color("#0F3123")   # линии между строками
static var CARD := Color("#081E14")
static var CARD_LINE := Color("#133A29")
static var INPUT := Color("#0A2419")
static var INPUT_LINE := Color("#1D5A40")
static var HOVER := Color("#0F3626")
static var SELECTED := Color("#13543A")
static var ACCENT := Color("#5EF4B4")
static var ON_ACCENT := Color("#04281A")
static var TEXT := Color("#D8F7E8")
static var TEXT_2 := Color("#8CC7AA")
static var MUTED := Color("#6FA88C")
static var WARN := Color("#FFC15E")
static var WARN_BG := Color("#2A1F0A")
static var WARN_LINE := Color("#5A4214")
static var DANGER := Color("#FF8A80")

# ---------- темы ----------
# Каждая тема — та же палитра подлодки, повёрнутая по оттенку (предупреждения и опасность не меняются)
const THEMES = {
	"Engine room": {"hue": 0.0, "desc": "Umber and brass of a sub's engine room", "palette": ENGINE_ROOM},
	"Submarine": {"hue": 0.0, "desc": "Sonar green, like the game's terminals"},
	"Europa": {"hue": 0.12, "desc": "Cold blue of the Europan ocean"},
	"Alien ruins": {"hue": 0.33, "desc": "Purple glow of the ancient ruins"},
	"Abyss": {"hue": 0.52, "desc": "Deep red emergency lighting"},
	"Rust": {"hue": -0.31, "desc": "Old brass and rust of a wreck"},
}
const KEEP_HUE = ["WARN", "WARN_BG", "WARN_LINE", "DANGER"]
# Тема по умолчанию: тёмная умбра машинного отделения, латунь — единственный акцент («твоё, выбрано, жми»).
# Предупреждения — сигнально-оранжевые, ошибки — красные: не путаются с латунью
const ENGINE_ROOM = {
	"BG": Color("#1E1915"), "BAR": Color("#17130F"), "PAGE": Color("#241E19"), "LINE": Color("#3A3128"), "ROW_LINE": Color("#332A22"),
	"CARD": Color("#2A231D"), "CARD_LINE": Color("#4A3E32"), "INPUT": Color("#17130F"), "INPUT_LINE": Color("#5A4A38"),
	"HOVER": Color("#352B22"), "SELECTED": Color("#4A3B26"), "ACCENT": Color("#D9B25C"), "ON_ACCENT": Color("#231A0C"),
	"TEXT": Color("#E8DFD0"), "TEXT_2": Color("#CDBFAE"), "MUTED": Color("#A8998A"),
	"WARN": Color("#F08A4B"), "WARN_BG": Color("#33200F"), "WARN_LINE": Color("#6B3B1A"), "DANGER": Color("#E5645A"),
}
static var _defaults := {}
static var theme_name := "Engine room"

static func set_palette(name: String) -> void:
	if not THEMES.has(name): name = "Engine room"
	if _defaults.is_empty():
		for key in PALETTE_KEYS: _defaults[key] = _get_color(key)
	theme_name = name
	if THEMES[name].has("palette"):
		for key in PALETTE_KEYS: _set_color(key, THEMES[name].palette.get(key, _defaults[key]))
		return
	var shift = THEMES[name].hue
	for key in PALETTE_KEYS:
		var c: Color = _defaults[key]
		if key not in KEEP_HUE and shift != 0.0: c = Color.from_hsv(fposmod(c.h + shift, 1.0), c.s, c.v, c.a)
		_set_color(key, c)

static func _get_color(key: String) -> Color:
	match key:
		"BG": return BG
		"BAR": return BAR
		"PAGE": return PAGE
		"LINE": return LINE
		"ROW_LINE": return ROW_LINE
		"CARD": return CARD
		"CARD_LINE": return CARD_LINE
		"INPUT": return INPUT
		"INPUT_LINE": return INPUT_LINE
		"HOVER": return HOVER
		"SELECTED": return SELECTED
		"ACCENT": return ACCENT
		"ON_ACCENT": return ON_ACCENT
		"TEXT": return TEXT
		"TEXT_2": return TEXT_2
		"MUTED": return MUTED
		"WARN": return WARN
		"WARN_BG": return WARN_BG
		"WARN_LINE": return WARN_LINE
		"DANGER": return DANGER
	return Color.MAGENTA

static func _set_color(key: String, c: Color) -> void:
	match key:
		"BG": BG = c
		"BAR": BAR = c
		"PAGE": PAGE = c
		"LINE": LINE = c
		"ROW_LINE": ROW_LINE = c
		"CARD": CARD = c
		"CARD_LINE": CARD_LINE = c
		"INPUT": INPUT = c
		"INPUT_LINE": INPUT_LINE = c
		"HOVER": HOVER = c
		"SELECTED": SELECTED = c
		"ACCENT": ACCENT = c
		"ON_ACCENT": ON_ACCENT = c
		"TEXT": TEXT = c
		"TEXT_2": TEXT_2 = c
		"MUTED": MUTED = c
		"WARN": WARN = c
		"WARN_BG": WARN_BG = c
		"WARN_LINE": WARN_LINE = c
		"DANGER": DANGER = c

# Цвета разделов: папки настроек, моменты частей, вкладки — у каждого свой, но в тон теме
const CATEGORY_HUES = [0.0, 0.42, 0.68, -0.38, 0.2, -0.55, 0.86, 0.55]

static func category_color(index: int) -> Color:
	var base = ACCENT
	var h = fposmod(base.h + CATEGORY_HUES[posmod(index, CATEGORY_HUES.size())], 1.0)
	return Color.from_hsv(h, minf(base.s, 0.55), maxf(base.v, 0.88))

const FONT_SIZE = 14

# Размер интерфейса (Options → Interface size) — это размер шрифтов, а не масштаб окна: каждый размер умножается
# и округляется до целых пикселей, так текст рисуется своим настоящим размером и остаётся чётким (масштаб окна
# давал размеры вроде 10.5 px — буквы ложились между пикселями и расплывались)
static var text_scale := 1.0

static func fs(size: int) -> int:
	return maxi(roundi(size * text_scale), 7)

const FONT_SIZE_PROPS = ["font_size", "normal_font_size", "bold_font_size", "italics_font_size", "mono_font_size"]

# Свой размер шрифта у элемента (add_theme_font_size_override) — по размеру интерфейса. Исходный размер хранится
# в метаданных, так что при смене размера интерфейса всё пересчитывается от него, а не накапливается
static func scale_fonts_of(node: Node) -> void:
	if not node is Control: return
	for prop in FONT_SIZE_PROPS:
		if not node.has_theme_font_size_override(prop): continue
		var key = "fs_base_" + prop
		if not node.has_meta(key): node.set_meta(key, node.get_theme_font_size(prop))
		var want = fs(node.get_meta(key))
		if node.get_theme_font_size(prop) != want: node.add_theme_font_size_override(prop, want)

static func scale_fonts_in_tree(root_node: Node) -> void:
	scale_fonts_of(root_node)
	for child in root_node.get_children(true): scale_fonts_in_tree(child)

const PALETTE_KEYS = ["BG", "BAR", "PAGE", "LINE", "ROW_LINE", "CARD", "CARD_LINE", "INPUT", "INPUT_LINE", "HOVER", "SELECTED", "ACCENT", "ON_ACCENT", "TEXT", "TEXT_2", "MUTED", "WARN", "WARN_BG", "WARN_LINE", "DANGER"]

static var _theme: Theme
static var _bold: FontVariation
static var _mono: SystemFont

# Шрифт интерфейса — Bahnschrift (промышленный, чёткий в мелких размерах; есть в Windows), иначе Segoe UI / свой
static var _ui_font: SystemFont
static var _title_font: Font

static func ui_font() -> Font:
	if not _ui_font:
		_ui_font = SystemFont.new(); _ui_font.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "DejaVu Sans", "sans-serif"])
		_ui_font.fallbacks = [ThemeDB.fallback_font]
	return _ui_font

static func bold_font() -> Font:
	if not _bold:
		var base = SystemFont.new(); base.font_names = PackedStringArray(["Bahnschrift", "Segoe UI", "DejaVu Sans", "sans-serif"])
		base.font_weight = 600; base.fallbacks = [ThemeDB.fallback_font]
		_bold = FontVariation.new(); _bold.base_font = base
	return _bold

# Названия предметов и заголовки — шрифтом игры (Exo 2 Bold), если папка игры есть; иначе жирным интерфейсным
static func title_font() -> Font:
	return _title_font if _title_font else bold_font()

static func mono_font() -> Font:
	if not _mono:
		_mono = SystemFont.new(); _mono.font_names = PackedStringArray(["Consolas", "Cascadia Mono", "DejaVu Sans Mono", "monospace"])
	return _mono

static func box(bg: Color, border: Color = Color.TRANSPARENT, radius := 6, margin_h := 10.0, margin_v := 5.0, border_width := 1) -> StyleBoxFlat:
	var style = StyleBoxFlat.new()
	style.bg_color = bg; style.set_corner_radius_all(corner(radius))
	style.content_margin_left = margin_h; style.content_margin_right = margin_h
	style.content_margin_top = margin_v; style.content_margin_bottom = margin_v
	if border.a > 0: style.border_color = border; style.set_border_width_all(border_width)
	return style

static func theme() -> Theme:
	if _theme: return _theme
	var t = Theme.new()
	t.default_font_size = fs(FONT_SIZE)
	t.default_font = ui_font()

	for type in ["Label", "Button", "LineEdit", "TextEdit", "CheckBox", "OptionButton", "MenuButton", "PopupMenu", "TooltipLabel", "MenuBar"]:
		t.set_color("font_color", type, TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.7))
	t.set_color("font_placeholder_color", "TextEdit", Color(MUTED, 0.7))

	# Кнопки: обычная, главная (акцент), плоская (без рамки), ссылка (текст акцентом), пункт навигации
	_button_styles(t, "Button", box(INPUT, INPUT_LINE), box(HOVER, INPUT_LINE), box(SELECTED, ACCENT))
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(MUTED, 0.5))
	t.set_color("icon_normal_color", "Button", TEXT)

	t.set_type_variation("PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", box(ACCENT, ACCENT), box(ACCENT.lightened(0.3), ACCENT), box(ACCENT.darkened(0.15), ACCENT))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: t.set_color(state, "PrimaryButton", ON_ACCENT)
	t.set_font("font", "PrimaryButton", bold_font())

	t.set_type_variation("FlatButton", "Button")
	_button_styles(t, "FlatButton", box(Color.TRANSPARENT), box(HOVER), box(SELECTED))
	t.set_color("font_color", "FlatButton", TEXT_2)

	t.set_type_variation("AccentLink", "Button")
	_button_styles(t, "AccentLink", box(Color.TRANSPARENT, Color.TRANSPARENT, 6, 4), box(HOVER, Color.TRANSPARENT, 6, 4), box(SELECTED, Color.TRANSPARENT, 6, 4))
	t.set_color("font_color", "AccentLink", ACCENT)
	t.set_color("font_hover_color", "AccentLink", ACCENT.lightened(0.4))

	t.set_type_variation("NavButton", "Button")
	_button_styles(t, "NavButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 6, 10, 6), box(HOVER, Color.TRANSPARENT, 6, 10, 6), box(SELECTED, Color.TRANSPARENT, 6, 10, 6))
	t.set_color("font_color", "NavButton", TEXT_2)

	t.set_type_variation("NavButtonSelected", "Button")
	_button_styles(t, "NavButtonSelected", box(SELECTED, Color.TRANSPARENT, 6, 10, 6), box(SELECTED, Color.TRANSPARENT, 6, 10, 6), box(SELECTED, Color.TRANSPARENT, 6, 10, 6))
	t.set_color("font_color", "NavButtonSelected", TEXT)

	# Карточка-кнопка (часть компонента, спрайт): рамка, подсветка при наведении
	t.set_type_variation("CardButton", "Button")
	_button_styles(t, "CardButton", box(CARD, CARD_LINE, 8, 12, 8), box(INPUT, Color(ACCENT, 0.6), 8, 12, 8), box(HOVER, ACCENT, 8, 12, 8))
	t.set_type_variation("CardButtonSelected", "Button")
	_button_styles(t, "CardButtonSelected", box(HOVER, ACCENT, 8, 12, 8), box(HOVER, ACCENT, 8, 12, 8), box(HOVER, ACCENT, 8, 12, 8))

	for type in ["OptionButton", "MenuButton"]:
		_button_styles(t, type, box(INPUT, INPUT_LINE), box(HOVER, INPUT_LINE), box(SELECTED, ACCENT))
		t.set_color("font_hover_color", type, Color.WHITE)
	t.set_type_variation("FlatMenuButton", "MenuButton")
	_button_styles(t, "FlatMenuButton", box(Color.TRANSPARENT), box(HOVER), box(SELECTED))

	# Поля ввода
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, box(INPUT, INPUT_LINE, 6, 8, 5))
		t.set_stylebox("focus", type, box(Color.TRANSPARENT, ACCENT, 6, 8, 5))
		t.set_stylebox("read_only", type, box(Color(INPUT, 0.5), Color(INPUT_LINE, 0.5), 6, 8, 5))
		t.set_color("caret_color", type, ACCENT)
		t.set_color("selection_color", type, SELECTED)
		t.set_color("font_readonly_color", type, MUTED)
	t.set_type_variation("TitleEdit", "LineEdit")
	t.set_stylebox("normal", "TitleEdit", box(Color.TRANSPARENT, Color.TRANSPARENT, 6, 4, 2))
	t.set_stylebox("focus", "TitleEdit", box(INPUT, ACCENT, 6, 4, 2))
	t.set_font_size("font_size", "TitleEdit", fs(22))
	t.set_font("font", "TitleEdit", bold_font())

	t.set_color("checkbox_checked_color", "CheckBox", Color.WHITE)
	t.set_color("checkbox_unchecked_color", "CheckBox", Color.WHITE)
	for state in ["", "_disabled"]:
		t.set_icon("checked" + state, "CheckBox", _checkbox_icon(true))
		t.set_icon("unchecked" + state, "CheckBox", _checkbox_icon(false))
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		t.set_stylebox(state, "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 2, 2))
	t.set_color("font_hover_color", "CheckBox", Color.WHITE)
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_pressed_color", "CheckBox", Color.WHITE)

	# Меню, подсказки, полосы прокрутки, разделители
	t.set_stylebox("panel", "PopupMenu", box(PAGE, INPUT_LINE, 6, 4, 4))
	t.set_stylebox("hover", "PopupMenu", box(SELECTED, Color.TRANSPARENT, 4))
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_disabled_color", "PopupMenu", Color(MUTED, 0.6))
	t.set_color("font_separator_color", "PopupMenu", MUTED)
	t.set_constant("v_separation", "PopupMenu", 8)
	var popup_line = StyleBoxLine.new(); popup_line.color = ROW_LINE; popup_line.thickness = 1
	t.set_stylebox("separator", "PopupMenu", popup_line)
	t.set_stylebox("panel", "TooltipPanel", box(PAGE, INPUT_LINE, 6, 8, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)

	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 3, 3))
		t.set_stylebox("grabber", bar, box(INPUT_LINE, Color.TRANSPARENT, 4, 3, 3))
		t.set_stylebox("grabber_highlight", bar, box(SELECTED.lightened(0.15), Color.TRANSPARENT, 4, 3, 3))
		t.set_stylebox("grabber_pressed", bar, box(Color(ACCENT, 0.6), Color.TRANSPARENT, 4, 3, 3))
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	var line = StyleBoxLine.new(); line.color = ROW_LINE; line.thickness = 1
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 1)
	var vline = StyleBoxLine.new(); vline.color = LINE; vline.thickness = 1; vline.vertical = true
	t.set_stylebox("separator", "VSeparator", vline)

	# Панели: пустые по умолчанию, карточка, предупреждение, полосы окна
	t.set_stylebox("panel", "PanelContainer", StyleBoxEmpty.new())
	_panel(t, "Card", box(CARD, CARD_LINE, 10, 14, 10))
	_panel(t, "WarningBanner", box(WARN_BG, WARN_LINE, 6, 10, 6))
	_panel(t, "TopBar", _side_box(BAR, 0, 0, 0, 1))
	_panel(t, "StatusBar", _side_box(BAR, 0, 1, 0, 0, LINE))
	_panel(t, "SidePanelLeft", _side_box(BAR, 0, 0, 1, 0))
	_panel(t, "SidePanelRight", _side_box(BAR, 1, 0, 0, 0))
	_panel(t, "PageArea", _side_box(PAGE, 0, 0, 0, 0))
	_panel(t, "Toolbar", _side_box(BAR, 0, 0, 0, 1))
	_panel(t, "ToolbarBottom", _side_box(BAR, 0, 1, 0, 0))
	_panel(t, "FormRow", _side_box(Color.TRANSPARENT, 0, 0, 0, 1, ROW_LINE, 0, 3))
	_panel(t, "Workspace", _side_box(BG, 0, 0, 0, 0))

	t.set_constant("separation", "HSplitContainer", 0)
	t.set_constant("minimum_grab_thickness", "HSplitContainer", 6)
	t.set_icon("grabber", "HSplitContainer", ImageTexture.new())
	t.set_constant("separation", "VSplitContainer", 4)
	t.set_constant("minimum_grab_thickness", "VSplitContainer", 8)
	t.set_icon("grabber", "VSplitContainer", ImageTexture.new())

	# Окна и диалоги
	var window = box(PAGE, INPUT_LINE, 8, 10, 8)
	window.expand_margin_top = 30; window.expand_margin_left = 1; window.expand_margin_right = 1; window.expand_margin_bottom = 1
	t.set_stylebox("embedded_border", "Window", window)
	t.set_stylebox("embedded_unfocused_border", "Window", window)
	t.set_color("title_color", "Window", TEXT)
	t.set_constant("title_height", "Window", 30)
	t.set_stylebox("panel", "AcceptDialog", box(PAGE, Color.TRANSPARENT, 0, 12, 10))

	t.set_stylebox("panel", "TabContainer", box(CARD, CARD_LINE, 8, 10, 8))
	t.set_stylebox("tab_selected", "TabContainer", box(SELECTED, Color.TRANSPARENT, 6, 10, 4))
	t.set_stylebox("tab_unselected", "TabContainer", box(Color.TRANSPARENT, Color.TRANSPARENT, 6, 10, 4))
	t.set_stylebox("tab_hovered", "TabContainer", box(HOVER, Color.TRANSPARENT, 6, 10, 4))
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", TEXT_2)

	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		t.set_stylebox(state, "MenuBar", box(Color.TRANSPARENT if state != "hover" else HOVER, Color.TRANSPARENT, 6, 10, 4))
	t.set_color("font_hover_color", "MenuBar", Color.WHITE)

	# Своя рамка окна: заголовок с меню и вкладками проектов, кнопки окна
	_panel(t, "TitleBar", _side_box(BAR, 0, 0, 0, 1))
	# Вкладки проектов — того же вида, что пункты меню (File, Edit, Options): открытая — подсвечена, с чертой акцентом снизу
	t.set_type_variation("ProjectTab", "Button")
	_button_styles(t, "ProjectTab", _tab_box(Color.TRANSPARENT), _tab_box(HOVER), _tab_box(SELECTED))
	t.set_color("font_color", "ProjectTab", TEXT)
	t.set_color("font_hover_color", "ProjectTab", Color.WHITE)
	t.set_type_variation("ProjectTabSelected", "Button")
	_button_styles(t, "ProjectTabSelected", _tab_box(SELECTED, ACCENT), _tab_box(SELECTED, ACCENT), _tab_box(SELECTED, ACCENT))
	t.set_color("font_color", "ProjectTabSelected", Color.WHITE)
	t.set_color("font_hover_color", "ProjectTabSelected", Color.WHITE)
	# Кнопка как пункт меню (Options, «+», отмена): тот же вид, что у File / Project / Edit
	t.set_type_variation("MenuBarButton", "Button")
	_button_styles(t, "MenuBarButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 6, 10, 4), box(HOVER, Color.TRANSPARENT, 6, 10, 4), box(SELECTED, Color.TRANSPARENT, 6, 10, 4))
	t.set_color("font_color", "MenuBarButton", TEXT)
	t.set_color("font_hover_color", "MenuBarButton", Color.WHITE)
	t.set_type_variation("TabCloseButton", "Button")
	_button_styles(t, "TabCloseButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 2, 0), box(Color(0, 0, 0, 0.35), Color.TRANSPARENT, 4, 2, 0), box(Color(0, 0, 0, 0.5), Color.TRANSPARENT, 4, 2, 0))
	t.set_color("font_color", "TabCloseButton", Color(TEXT_2, 0.8))
	t.set_type_variation("WindowButton", "Button")
	_button_styles(t, "WindowButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 14, 4), box(HOVER, Color.TRANSPARENT, 0, 14, 4), box(SELECTED, Color.TRANSPARENT, 0, 14, 4))
	t.set_type_variation("WindowCloseButton", "Button")
	_button_styles(t, "WindowCloseButton", box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 14, 4), box(Color("#C42B1C"), Color.TRANSPARENT, 0, 14, 4), box(Color("#9B2116"), Color.TRANSPARENT, 0, 14, 4))
	t.set_color("font_hover_color", "WindowCloseButton", Color.WHITE)
	# Главный экран: большие кнопки
	t.set_type_variation("BigButton", "Button")
	_button_styles(t, "BigButton", box(CARD, CARD_LINE, 8, 18, 12), box(HOVER, Color(ACCENT, 0.6), 8, 18, 12), box(SELECTED, ACCENT, 8, 18, 12))
	t.set_font_size("font_size", "BigButton", fs(16))

	_theme = t
	return t

# Плавное появление: из прозрачного и чуть ниже — на место (страницы, раскрытые карточки, главный экран)
static var animations_on := true
# Острые углы у кнопок, карточек, полей (по умолчанию); выключено — скруглённые, как раньше
static var sharp_corners := true

static func corner(radius: float) -> int:
	return 0 if sharp_corners else int(radius)

static func fade_in(control: Control, delay := 0.0, rise := 8.0) -> void:
	if not control.is_inside_tree(): return
	if not animations_on: control.modulate.a = 1.0; return
	control.modulate.a = 0.0
	var tween = control.create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "modulate:a", 1.0, 0.22).set_delay(delay)
	if rise != 0.0 and not (control.get_parent() is Container):
		var target = control.position.y
		control.position.y += rise
		tween.tween_property(control, "position:y", target, 0.22).set_delay(delay)

static func _tab_box(bg: Color, line: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var style = box(bg, Color.TRANSPARENT, 6, 10, 4)
	if line.a > 0: style.border_color = line; style.border_width_bottom = 2
	return style

# Тема заново (после смены папки игры или вида): game_look — текстуры и шрифт игры поверх своей темы
static func rebuild(folder: String, game_look: bool) -> Theme:
	_theme = null; _bold = null
	_title_font = _game_font(folder, "Content/Fonts/Exo2-Bold.ttf") if folder != "" else null
	var t = theme()
	game_look_on = false
	if game_look: apply_game_look(t, folder)
	return t

# ---------- вид как в игре (Content/UI/style.xml) ----------

static var _game_textures := {}
static var game_look_on := false

static func _game_texture(folder: String, path: String) -> Texture2D:
	var full = folder.path_join(path)
	if _game_textures.has(full): return _game_textures[full]
	var tex: Texture2D = null
	if folder != "" and FileAccess.file_exists(full):
		var img = Image.load_from_file(full)
		if img: tex = ImageTexture.create_from_image(img)
	_game_textures[full] = tex
	return tex

# Спрайт с нарезкой (slice="x1,y1,x2,y2" в style.xml): углы не тянутся, середина тянется
static func _sliced(tex: Texture2D, src: Rect2, slice: Rect2, modulate := Color.WHITE, margin_h := 10.0, margin_v := 5.0) -> StyleBoxTexture:
	var style = StyleBoxTexture.new(); style.texture = tex; style.region_rect = src
	style.texture_margin_left = slice.position.x - src.position.x; style.texture_margin_top = slice.position.y - src.position.y
	style.texture_margin_right = src.end.x - slice.end.x; style.texture_margin_bottom = src.end.y - slice.end.y
	style.modulate_color = modulate
	style.content_margin_left = margin_h; style.content_margin_right = margin_h
	style.content_margin_top = margin_v; style.content_margin_bottom = margin_v
	return style

static func _slice(x1: float, y1: float, x2: float, y2: float) -> Rect2:
	return Rect2(x1, y1, x2 - x1, y2 - y1)

static func _textured_buttons(t: Theme, type: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox) -> void:
	t.set_stylebox("normal", type, normal); t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed); t.set_stylebox("hover_pressed", type, pressed)
	var disabled = normal.duplicate(); disabled.modulate_color = Color(0.5, 0.5, 0.5, 0.8)
	t.set_stylebox("disabled", type, disabled)

static func _with_margins(style: StyleBox, h: float, v: float) -> StyleBox:
	var copy = style.duplicate()
	copy.content_margin_left = h; copy.content_margin_right = h; copy.content_margin_top = v; copy.content_margin_bottom = v
	return copy

# Кнопки, поля, выпадающие списки, карточки, подсказки, меню и вкладки — текстурами игры; шрифт Exo 2.
# false — файлов игры нет, тема не меняется
static func apply_game_look(t: Theme, folder: String) -> bool:
	var general = _game_texture(folder, "Content/UI/UIAtlasGeneral.png")
	var frames = _game_texture(folder, "Content/UI/UIAtlasFrames.png")
	if general == null or frames == null: return false
	game_look_on = true
	var dark_text = Color8(16, 34, 33)
	var field_tint = Color8(169, 212, 187)
	# GUIButton: None, Hover, Selected, Pressed
	var b_none = _sliced(general, Rect2(6, 216, 164, 45), _slice(11, 221, 165, 256), Color.WHITE, 12, 4)
	var b_hover = _sliced(general, Rect2(6, 281, 164, 45), _slice(11, 286, 165, 321), Color.WHITE, 12, 4)
	var b_selected = _sliced(general, Rect2(6, 346, 164, 45), _slice(11, 351, 165, 386), Color.WHITE, 12, 4)
	var b_pressed = _sliced(general, Rect2(6, 410, 164, 45), _slice(11, 415, 165, 450), Color(0.9, 0.9, 0.9), 12, 4)
	_textured_buttons(t, "Button", b_none, b_hover, b_pressed)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(state, "Button", dark_text)
	t.set_color("font_disabled_color", "Button", Color(dark_text, 0.6))
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		t.set_color(state, "Button", Color.WHITE)
	_textured_buttons(t, "PrimaryButton", b_selected, b_hover, b_pressed)
	# Плоские кнопки остаются плоскими: их текст светлый и при наведении (иначе возьмут тёмный цвет обычной кнопки)
	for variation in ["FlatButton", "AccentLink", "NavButton", "NavButtonSelected", "WindowButton", "WindowCloseButton", "MenuBarButton", "ProjectTab", "ProjectTabSelected", "TabCloseButton"]:
		var base = t.get_color("font_color", variation) if t.has_color("font_color", variation) else TEXT
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			if state == "font_color" or not t.has_color(state, variation): t.set_color(state, variation, base if state == "font_color" else base.lightened(0.3))
		t.set_color("font_disabled_color", variation, Color(base, 0.35))
	# Поля: GUITextBox (None, Selected), окрашены, как в игре
	var field = _sliced(general, Rect2(520, 212, 126, 126), _slice(524, 216, 642, 334), field_tint, 8, 5)
	var field_focus = _sliced(general, Rect2(391, 344, 126, 126), _slice(395, 348, 513, 466), field_tint, 8, 5)
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, field_focus)
		var read_only = field.duplicate(); read_only.modulate_color = Color(field_tint, 0.5)
		t.set_stylebox("read_only", type, read_only)
	for type in ["OptionButton", "MenuButton"]:
		_textured_buttons(t, type, field, field_focus, field_focus)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: t.set_color(state, type, TEXT)
	# Карточки: GUIFrame (тёмно-зелёная с заклёпками); карточки-кнопки, подсказки и меню — InnerFrame
	t.set_stylebox("panel", "Card", _sliced(frames, Rect2(376, 368, 376, 371), _slice(398, 390, 727, 707), Color(1, 1, 1, 0.95), 16, 12))
	var inner = _sliced(frames, Rect2(751, 1, 187, 189), _slice(759, 10, 927, 178), Color(1, 1, 1, 0.95), 12, 8)
	var inner_hover = inner.duplicate(); inner_hover.modulate_color = Color(1.6, 1.9, 1.75)
	var inner_pressed = inner.duplicate(); inner_pressed.modulate_color = Color(1.8, 2.6, 2.2)
	_textured_buttons(t, "CardButton", inner, inner_hover, inner_pressed)
	t.set_stylebox("panel", "TooltipPanel", inner)
	t.set_color("font_color", "TooltipLabel", Color8(228, 217, 167))
	t.set_stylebox("panel", "PopupMenu", _with_margins(inner, 6, 6))
	# Вкладки: GUITabButton
	var tab = _sliced(general, Rect2(662, 325, 185, 43), _slice(668, 331, 841, 362), Color.WHITE, 12, 4)
	var tab_hover = _sliced(general, Rect2(662, 271, 185, 43), _slice(668, 277, 841, 308), Color.WHITE, 12, 4)
	var tab_selected = _sliced(general, Rect2(662, 217, 185, 43), _slice(668, 223, 841, 254), Color.WHITE, 12, 4)
	# Вкладки проектов остаются как пункты меню (не текстурами) — вся полоса заголовка одного вида
	t.set_stylebox("tab_selected", "TabContainer", tab_selected)
	t.set_stylebox("tab_unselected", "TabContainer", tab)
	t.set_stylebox("tab_hovered", "TabContainer", tab_hover)
	t.set_color("font_selected_color", "TabContainer", dark_text)
	# Большие кнопки главного экрана — тоже GUIButton
	_textured_buttons(t, "BigButton", _with_margins(b_none, 18, 12), _with_margins(b_hover, 18, 12), _with_margins(b_pressed, 18, 12))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: t.set_color(state, "BigButton", dark_text)
	# Шрифт игры (Exo 2) — только у названий (title_font), текст остаётся чётким интерфейсным
	return true

static func _game_font(folder: String, path: String) -> Font:
	var full = folder.path_join(path)
	if folder == "" or not FileAccess.file_exists(full): return null
	var font = FontFile.new()
	return font if font.load_dynamic_font(full) == OK else null

static func _button_styles(t: Theme, type: String, normal: StyleBox, hover: StyleBox, pressed: StyleBox) -> void:
	t.set_stylebox("normal", type, normal); t.set_stylebox("hover", type, hover)
	t.set_stylebox("pressed", type, pressed); t.set_stylebox("hover_pressed", type, pressed)
	var disabled = normal.duplicate(); disabled.bg_color = Color(disabled.bg_color, disabled.bg_color.a * 0.5)
	t.set_stylebox("disabled", type, disabled)
	var focus = StyleBoxFlat.new(); focus.draw_center = false; focus.set_corner_radius_all(corner(6))
	focus.border_color = Color(ACCENT, 0.6); focus.set_border_width_all(1)
	t.set_stylebox("focus", type, focus)

# Флажок рисуется сам: стандартный пустой флажок почти не виден на тёмном фоне
static func _checkbox_icon(checked: bool) -> ImageTexture:
	var size = 18; var radius = 0.5 if sharp_corners else 4.0; var half = size / 2.0
	var image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var mark = [Vector2(4.5, 9.5), Vector2(7.5, 12.5), Vector2(13.5, 5.5)]
	for y in size:
		for x in size:
			var p = Vector2(x + 0.5, y + 0.5)
			var q = (p - Vector2(half, half)).abs() - Vector2(half - radius - 1, half - radius - 1)
			var d = Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0) - radius  # < 0 внутри скруглённого квадрата
			var outer = clampf(0.5 - d, 0, 1); var inner = clampf(0.5 - (d + 1.5), 0, 1)
			var color: Color
			if checked:
				color = Color(ACCENT, outer)
				var dist = minf(_segment_distance(p, mark[0], mark[1]), _segment_distance(p, mark[1], mark[2]))
				var tick = clampf(1.6 - dist, 0, 1)
				if tick > 0: color = color.lerp(Color(ON_ACCENT, outer), tick)
			else:
				color = Color(TEXT_2, outer).lerp(Color(INPUT, inner), inner)
			image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)

static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var t = clampf((p - a).dot(b - a) / (b - a).length_squared(), 0, 1)
	return p.distance_to(a + (b - a) * t)

static func _panel(t: Theme, variation: String, style: StyleBox) -> void:
	t.set_type_variation(variation, "PanelContainer")
	t.set_stylebox("panel", variation, style)

# Плоский фон с линиями только на нужных сторонах
static func _side_box(bg: Color, left: int, top: int, right: int, bottom: int, border: Color = LINE, margin_h := 0.0, margin_v := 0.0) -> StyleBoxFlat:
	var style = StyleBoxFlat.new(); style.bg_color = bg; style.border_color = border
	style.border_width_left = left; style.border_width_top = top; style.border_width_right = right; style.border_width_bottom = bottom
	style.content_margin_left = margin_h; style.content_margin_right = margin_h
	style.content_margin_top = margin_v; style.content_margin_bottom = margin_v
	return style

# ---------- готовые элементы ----------

static func label(text: String = "", size := FONT_SIZE, color: Color = TEXT) -> Label:
	var l = Label.new(); l.text = text
	if size != FONT_SIZE: l.add_theme_font_size_override("font_size", size)
	if color != TEXT: l.add_theme_color_override("font_color", color)
	return l

static func muted(text: String, size := 13) -> Label:
	var l = label(text, size, TEXT_2)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func mono(text: String, size := 12, color: Color = MUTED) -> Label:
	var l = label(text, size, color)
	l.add_theme_font_override("font", mono_font())
	return l

static func title(text: String, size := 22) -> Label:
	var l = label(text, size)
	l.add_theme_font_override("font", title_font())
	return l

# Заголовок раздела: мелкие заглавные буквы
static func section(text: String) -> Label:
	var l = label(text, 14, TEXT_2)
	l.add_theme_font_override("font", bold_font())
	return l

static func button(text: String, tooltip: String = "", on_pressed = null, variation: String = "") -> Button:
	var b = Button.new(); b.text = text; b.tooltip_text = tooltip
	if variation != "": b.theme_type_variation = variation
	if on_pressed is Callable: b.pressed.connect(on_pressed)
	return b

static func line_edit(text: String = "", placeholder: String = "", on_changed = null) -> LineEdit:
	var e = LineEdit.new(); e.text = text; e.placeholder_text = placeholder
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if on_changed is Callable: e.text_changed.connect(on_changed)
	return e

static func hbox(separation := 8) -> HBoxContainer:
	var b = HBoxContainer.new(); b.add_theme_constant_override("separation", separation)
	return b

static func vbox(separation := 8) -> VBoxContainer:
	var b = VBoxContainer.new(); b.add_theme_constant_override("separation", separation)
	return b

static func margin(left := 0, top := 0, right := 0, bottom := 0) -> MarginContainer:
	var m = MarginContainer.new()
	m.add_theme_constant_override("margin_left", left); m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right); m.add_theme_constant_override("margin_bottom", bottom)
	return m

static func panel(variation: String) -> PanelContainer:
	var p = PanelContainer.new(); p.theme_type_variation = variation
	return p

static func spacer() -> Control:
	var c = Control.new(); c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

# Метка-«таблетка» (тег, производитель); on_remove — показать ×
static func chip(text: String, on_remove = null, tooltip: String = "") -> PanelContainer:
	var p = PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(HOVER, INPUT_LINE, 12, 10, 2))
	p.tooltip_text = tooltip
	var row = hbox(4); p.add_child(row)
	row.add_child(label(text, 13, TEXT))
	if on_remove is Callable:
		var x = button("×", "Remove", on_remove, "FlatButton")
		x.add_theme_constant_override("h_separation", 0)
		for state in ["normal", "hover", "pressed"]: x.add_theme_stylebox_override(state, box(Color.TRANSPARENT if state == "normal" else SELECTED, Color.TRANSPARENT, 8, 4, 0))
		row.add_child(x)
	return p

# Кружок со знаком (✓, !, –) для списков состояний
static func status_dot(mark: String, fg: Color, bg: Color) -> PanelContainer:
	var p = PanelContainer.new(); p.custom_minimum_size = Vector2(22, 22)
	p.add_theme_stylebox_override("panel", box(bg, Color.TRANSPARENT, 11, 0, 0))
	var l = label(mark, 12, fg); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER; l.add_theme_font_override("font", bold_font())
	p.add_child(l)
	return p
