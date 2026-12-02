# BalanceWindow.gd
# Баланс всего проекта одной таблицей: DPS, урон, перезарядка, магазин, цена, стоимость крафта, цена за DPS —
# с сортировкой по любой колонке (щелчок по заголовку) и пометками «сильно для своей цены», «слабо», «крафт дешевле
# покупки». Можно показать рядом оружие игры. Двойной щелчок по своему предмету — открыть его
class_name BalanceWindow
extends PickerWindow

const COLUMNS = ["Item", "Kind", "DPS", "Per hit", "Reload", "Magazine", "Price", "Craft cost", "Price / DPS", "Notes"]

var ui
var _tree: Tree
var _show_game: CheckBox
var _rows: Array = []
var _sort_column := 2
var _sort_desc := true

func _init(p_ui):
	ui = p_ui
	_init_window("Balance", Vector2i(1060, 620))
	var col = UIStyle.vbox(8); set_content(col)
	var top = UIStyle.hbox(10); col.add_child(top)
	var hint = UIStyle.muted("Every item of the project. Click a column title to sort; double-click an item to open it.", 12)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL; top.add_child(hint)
	_show_game = CheckBox.new(); _show_game.text = "Show the game's weapons"; _show_game.toggled.connect(func(_on): _build()); top.add_child(_show_game)
	_tree = Tree.new(); _tree.columns = COLUMNS.size(); _tree.column_titles_visible = true; _tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL; _tree.select_mode = Tree.SELECT_ROW; _tree.name = "BalanceTable"
	for i in COLUMNS.size():
		_tree.set_column_title(i, COLUMNS[i])
		_tree.set_column_expand(i, i in [0, 9])
		if i not in [0, 9]: _tree.set_column_custom_minimum_width(i, 78)
	_tree.set_column_custom_minimum_width(0, 180)
	_tree.column_title_clicked.connect(func(column, _button):
		if column == _sort_column: _sort_desc = not _sort_desc
		else: _sort_column = column; _sort_desc = column >= 2
		_fill())
	_tree.item_activated.connect(_open_selected)
	col.add_child(_tree)
	_build()

# Строки: свои предметы (+ оружие игры), у каждой — числа для сортировки и пометки
func _build() -> void:
	_rows.clear()
	var preview: ItemPreview = ui.preview
	for item in ui.current_project.items: _rows.append(_row(item, WeaponStats.of(preview, item), false))
	if _show_game.button_pressed:
		for kind in ["ranged", "melee"]:
			for v in WeaponStats.vanilla(preview, kind): _rows.append(_row(v.item, v.stats, true))
	_flag_outliers()
	_fill()

func _row(item: ItemData, stats: Dictionary, game: bool) -> Dictionary:
	var price = CraftCost.price_of(item) if (game or item.enable_price) else 0.0
	var craft = CraftCost.of(ui, item) if not game else {"ok": false}
	return {"item": item, "game": game, "name": ui.item_display_name(item) if not game else VanillaCatalog.for_folder(ui.game_folder()).display_name(item),
		"kind": {"ranged": "Gun", "melee": "Melee"}.get(stats.kind, "—"), "dps": stats.get("dps", 0.0), "damage": stats.get("damage", 0.0),
		"reload": stats.get("reload", 0.0), "magazine": stats.get("magazine", 0), "price": price,
		"craft": craft.marks if craft.ok else 0.0, "per_dps": price / stats.dps if stats.get("dps", 0.0) > 0.0 and price > 0.0 else 0.0, "notes": []}

# Пометки: DPS за марку сильно выше или ниже, чем у оружия игры; крафт намного дешевле покупки
func _flag_outliers() -> void:
	var ratios = []
	for kind in ["ranged", "melee"]:
		for v in WeaponStats.vanilla(ui.preview, kind):
			var p = CraftCost.price_of(v.item)
			if p > 0.0 and v.stats.dps > 0.0: ratios.append(v.stats.dps / p)
	ratios.sort()
	var median = ratios[ratios.size() / 2] if not ratios.is_empty() else 0.0
	for r in _rows:
		if r.game: continue
		if median > 0.0 and r.dps > 0.0 and r.price > 0.0:
			var k = (r.dps / r.price) / median
			if k > 2.5: r.notes.append("strong for its price (×%s)" % snappedf(k, 0.1))
			elif k < 0.35: r.notes.append("weak for its price (×%s)" % snappedf(k, 0.01))
		if r.dps > 0.0 and r.price <= 0.0: r.notes.append("weapon with no price")
		if r.craft > 0.0 and r.price > 0.0 and r.craft < r.price * 0.4: r.notes.append("crafting is much cheaper than buying")

func _fill() -> void:
	_tree.clear()
	var root = _tree.create_item()
	var keys = ["name", "kind", "dps", "damage", "reload", "magazine", "price", "craft", "per_dps", "notes"]
	var key = keys[_sort_column]
	var sorted = _rows.duplicate()
	sorted.sort_custom(func(a, b):
		var x = a[key] if key != "notes" else a.notes.size()
		var y = b[key] if key != "notes" else b.notes.size()
		if typeof(x) == TYPE_STRING: return x.naturalnocasecmp_to(y) < 0 if not _sort_desc else x.naturalnocasecmp_to(y) > 0
		return x > y if _sort_desc else x < y)
	for r in sorted:
		var it = _tree.create_item(root)
		it.set_text(0, r.name + ("  (game)" if r.game else "")); it.set_icon(0, ui.item_thumbnail(r.item) if not r.game else ItemIcons.item_icon(ui, r.item))
		it.set_icon_max_width(0, 22)
		it.set_text(1, r.kind)
		it.set_text(2, _n(r.dps)); it.set_text(3, _n(r.damage)); it.set_text(4, _n(r.reload) + " s" if r.reload > 0.0 else "—")
		it.set_text(5, str(r.magazine) if r.magazine > 0 else "—"); it.set_text(6, _n(r.price) + " mk" if r.price > 0.0 else "—")
		it.set_text(7, _n(r.craft) + " mk" if r.craft > 0.0 else "—"); it.set_text(8, _n(r.per_dps) + " mk" if r.per_dps > 0.0 else "—")
		it.set_text(9, ", ".join(r.notes))
		if not r.notes.is_empty(): it.set_custom_color(9, UIStyle.WARN)
		if r.game:
			for i in COLUMNS.size(): it.set_custom_color(i, UIStyle.MUTED)
		it.set_metadata(0, r)

static func _n(v: float) -> String:
	return "—" if v <= 0.0 else str(snappedf(v, 0.1)).trim_suffix(".0")

func _open_selected() -> void:
	var it = _tree.get_selected()
	if it == null: return
	var r = it.get_metadata(0)
	if r.game: return
	close(); ui.go_to(r.item, "overview")
