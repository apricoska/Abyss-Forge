# PartTileGrid.gd
# Плитки частей рядами, как HFlowContainer, но раскрытая часть встаёт сразу под рядом своей плитки, во всю ширину,
# с «носиком» к этой плитке. Открывается и закрывается плавно (выезжает вниз), а между плитками одного ряда
# просто меняется содержимое. Раскрытая часть — одна на группу
class_name PartTileGrid
extends Container

const GAP = 8.0
const NOTCH = 9.0
const OPEN_TIME = 0.2
const CLOSE_TIME = 0.14

var panel: PanelContainer        # раскрытая часть
var selected: Control = null     # плитка, под рядом которой стоит панель
var reveal := 0.0                # 0..1 — насколько выехала панель
var _clip: Control               # обрезает панель, пока она выезжает
var _tween: Tween
var _notch_x := -1.0
var _panel_top := 0.0

func _init():
	name = "Tiles"
	_clip = Control.new(); _clip.name = "Reveal"; _clip.clip_contents = true; _clip.visible = false
	add_child(_clip, false, Node.INTERNAL_MODE_BACK)
	panel = PanelContainer.new(); panel.name = "Body"
	var style = UIStyle.box(Color(UIStyle.ACCENT, 0.05), Color(UIStyle.ACCENT, 0.4), 8, 16, 12)
	panel.add_theme_stylebox_override("panel", style)
	_clip.add_child(panel)
	panel.minimum_size_changed.connect(func(): update_minimum_size(); queue_sort())
	resized.connect(update_minimum_size)

func tiles() -> Array:
	return get_children().filter(func(c): return c is Control and c.visible)

func is_open() -> bool:
	return selected != null

# Открыть часть под плиткой tile: fill(panel) заполняет её; animate = false — сразу (после перестройки страницы)
func open(tile: Control, fill: Callable, animate := true) -> void:
	if _tween: _tween.kill()
	var same_row = selected != null and _row_of(selected) == _row_of(tile) and reveal > 0.0
	if selected != null and not same_row and animate:
		# Сначала задвинуть под старым рядом, потом выдвинуть под новым
		_tween = create_tween()
		_tween.tween_method(_set_reveal, reveal, 0.0, CLOSE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_tween.tween_callback(func(): _show(tile, fill); _set_reveal(0.0))
		_tween.tween_method(_set_reveal, 0.0, 1.0, OPEN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_scroll_into_view)
		return
	_show(tile, fill)
	if same_row:
		# Тот же ряд: панель на месте, только содержимое проявляется
		panel.modulate.a = 0.0
		_tween = create_tween(); _tween.tween_property(panel, "modulate:a", 1.0, 0.12)
		_set_reveal(1.0)
	elif animate:
		_set_reveal(0.0)
		_tween = create_tween()
		_tween.tween_method(_set_reveal, 0.0, 1.0, OPEN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_tween.tween_callback(_scroll_into_view)
	else:
		_set_reveal(1.0)

func close(animate := true) -> void:
	if _tween: _tween.kill()
	var finish = func():
		selected = null; _clip.visible = false
		for c in panel.get_children(): panel.remove_child(c); c.queue_free()
		_set_reveal(0.0)
	if not animate or reveal <= 0.0: finish.call(); return
	_tween = create_tween()
	_tween.tween_method(_set_reveal, reveal, 0.0, CLOSE_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.tween_callback(finish)

func _show(tile: Control, fill: Callable) -> void:
	selected = tile
	for c in panel.get_children(): panel.remove_child(c); c.queue_free()
	panel.modulate.a = 1.0
	fill.call(panel)
	_clip.visible = true
	queue_sort(); update_minimum_size()

# Если раскрытая часть ушла ниже края окна — плавно прокрутить, чтобы было видно её начало, но плитка не уехала вверх
func _scroll_into_view() -> void:
	var scroll: ScrollContainer = null
	var n = get_parent()
	while n:
		if n is ScrollContainer: scroll = n; break
		n = n.get_parent()
	if scroll == null or selected == null: return
	var view = scroll.get_global_rect()
	var want = minf(_clip.get_global_rect().end.y, _clip.global_position.y + 260.0) - view.end.y + 16.0
	var limit = selected.global_position.y - view.position.y - 8.0
	var step = minf(want, limit)
	if step <= 1.0: return
	var t = scroll.create_tween()
	t.tween_property(scroll, "scroll_vertical", scroll.scroll_vertical + int(step), 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _set_reveal(v: float) -> void:
	reveal = v
	_clip.modulate.a = clampf(v * 1.6, 0.0, 1.0)
	update_minimum_size(); queue_sort(); queue_redraw()

# Номер ряда плитки при текущей ширине
func _row_of(tile: Control) -> int:
	return _layout(size.x, false).rows.get(tile, -1)

func _panel_height(width: float) -> float:
	if not is_open(): return 0.0
	if width > 0.0: panel.size.x = width
	return panel.get_combined_minimum_size().y

# Раскладка: {rows: {плитка: ряд}, height}; apply — расставить плитки и панель
func _layout(width: float, apply: bool) -> Dictionary:
	var rows = {}
	var list = tiles()
	var panel_h = _panel_height(width)
	var selected_row = -1
	# Конец ряда: под рядом с выбранной плиткой — панель (сверху место под «носик»); возвращает, где начнётся следующий ряд
	var end_row = func(row_y: float, row_h: float, has_panel: bool) -> float:
		var bottom = row_y + row_h
		if not has_panel: return bottom + GAP
		var h = panel_h * reveal
		var top = bottom + (GAP + NOTCH) * minf(reveal * 2.0, 1.0)
		if apply:
			_panel_top = top
			_clip.position = Vector2(0, top); _clip.size = Vector2(width, h)
			panel.position = Vector2(0, h - panel_h); panel.size = Vector2(width, panel_h)
		return top + h + GAP
	var x = 0.0; var y = 0.0; var row = 0; var row_h = 0.0
	for t in list:
		var s = t.get_combined_minimum_size()
		if x > 0.0 and x + s.x > width:
			y = end_row.call(y, row_h, row == selected_row)
			x = 0.0; row += 1; row_h = 0.0
		rows[t] = row
		if t == selected: selected_row = row; _notch_x = x + s.x / 2.0
		if apply: fit_child_in_rect(t, Rect2(Vector2(x, y), s))
		x += s.x + GAP; row_h = maxf(row_h, s.y)
	var height = end_row.call(y, row_h, row == selected_row and selected_row >= 0) - GAP if not list.is_empty() else 0.0
	return {"rows": rows, "height": height}

func _get_minimum_size() -> Vector2:
	var w = 0.0
	for t in tiles(): w = maxf(w, t.get_combined_minimum_size().x)
	return Vector2(w, _layout(size.x if size.x > 0.0 else w, false).height)

func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_layout(size.x, true)
		queue_redraw()

# «Носик» от раскрытой части к её плитке
func _draw() -> void:
	if selected == null or reveal <= 0.0 or _notch_x < 0.0: return
	var k = clampf(reveal * 1.6, 0.0, 1.0)
	var top = _panel_top + 1.0
	var pts = PackedVector2Array([Vector2(_notch_x - NOTCH, top), Vector2(_notch_x, top - NOTCH), Vector2(_notch_x + NOTCH, top)])
	draw_colored_polygon(pts, Color(UIStyle.ACCENT, 0.05 * k))
	draw_polyline(pts, Color(UIStyle.ACCENT, 0.4 * k), 1.0, true)
