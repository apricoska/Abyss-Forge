# WeaponStats.gd
# Карточка оружия на Overview: урон за выстрел (недуги из <Attack> снаряда × weapondamagemodifier, плюс взрыв),
# выстрелов в секунду (1 / reload), DPS, магазин, разброс, цена за единицу урона — и ближайшие по DPS оружия игры
# («+20% DPS vs SMG»). Ближний бой — урон удара и скорость взмахов
class_name WeaponStats
extends RefCounted

const NOT_DAMAGE = ["stun", "radiationsickness", "nausea", "psychosis"]
static var _vanilla_cache := {}        # папка игры → [{name, stats}]

# {kind: ranged|melee|"", damage, stun, afflictions: {id: сила}, rate, dps, magazine, reload, spread, price, ammo: ItemData}
static func of(preview: ItemPreview, item: ItemData) -> Dictionary:
	var gun = preview._component(item, "RangedWeapon")
	var melee = preview._component(item, "MeleeWeapon")
	if gun == null and melee == null: return {"kind": ""}
	var out = {"kind": "ranged" if gun else "melee", "damage": 0.0, "stun": 0.0, "afflictions": {}, "magazine": 0, "ammo": null}
	var weapon = gun if gun else melee
	out.reload = maxf(_f(weapon, "reload", 1.0 if gun else 0.5), 0.01)
	out.spread = _f(weapon, "spread", 0.0)
	out.unskilled_spread = _f(weapon, "unskilledspread", out.spread)
	var multiplier = _f(weapon, "weapondamagemodifier", 1.0)
	var shots = maxi(int(_f(weapon, "projectilecount", 1.0)), 1) if gun else 1
	if gun:
		var ammo = preview.find_ammo(item)
		out.ammo = ammo
		if ammo:
			var projectile = preview._component(ammo, "Projectile")
			if projectile: _add_attacks(projectile, multiplier, out)
			for effect in EffectsSim.status_effects(ammo, ["onimpact"]):
				for sub in effect.subcomponents:
					if sub.component_name.to_lower() == "explosion": _add_afflictions(DummyTarget.afflictions_of(sub), 1.0, out)
			out.magazine = _magazine(preview, item, ammo)
	else:
		_add_attacks(melee, multiplier, out)
	for id in out.afflictions: out.afflictions[id] *= shots
	out.damage *= shots; out.stun *= shots
	out.rate = 1.0 / out.reload
	out.dps = out.damage * out.rate
	var price = item.price_components[0] if item.enable_price and not item.price_components.is_empty() else null
	out.price = ItemPreview._attr(price, "baseprice", "0").to_float() if price else 0.0
	return out

static func _f(comp: CustomComponent, key: String, fallback: float) -> float:
	var text = ItemPreview._attr(comp, key, "")
	return text.to_float() if text.is_valid_float() else fallback

static func _add_attacks(comp: CustomComponent, multiplier: float, out: Dictionary) -> void:
	for sub in comp.subcomponents:
		if sub.component_name.to_lower() == "attack": _add_afflictions(DummyTarget.afflictions_of(sub), multiplier, out)

static func _add_afflictions(list: Array, multiplier: float, out: Dictionary) -> void:
	for a in list:
		var amount = a.strength * multiplier * clampf(a.probability, 0.0, 1.0)
		var id = str(a.id).to_lower()
		out.afflictions[id] = out.afflictions.get(id, 0.0) + amount
		if id == "stun": out.stun += amount
		elif id in DummyTarget.VITALITY: out.damage += amount       # как таблица «сколько выстрелов»: только то, что отнимает здоровье

# Сколько выстрелов до перезарядки: слот для патронов (ёмкость × стопка) или магазин, который вставляют
static func _magazine(preview: ItemPreview, item: ItemData, ammo: ItemData) -> int:
	for comp in item.custom_components:
		if comp.component_name != "ItemContainer": continue
		for g in ItemPreview.slot_groups(comp):
			if ItemPreview.match_rule(g.rules, ammo)[0]: return g.count * maxi(g.max_stack, 1)
			# Магазин: в слот кладут предмет, внутри которого патроны
			for rule in g.rules:
				for id in ItemPreview._id_list(rule, ["items", "item", "identifiers", "tags", "identifier", "tag"]):
					var mag = preview._find_item(id)
					if mag == null or mag == item: continue
					# Магазин, который тратит своё состояние на выстрел (а патрон появляется заново): выстрелов = health / расход
					var per_shot = _condition_per_use(mag)
					if per_shot > 0.0: return int(ItemPreview._attr(mag.get_general_component(), "health", "100").to_float() / per_shot)
					for inner in mag.custom_components:
						if inner.component_name != "ItemContainer": continue
						for mg in ItemPreview.slot_groups(inner):
							if ItemPreview.match_rule(mg.rules, ammo)[0]: return mg.count * maxi(mg.max_stack, 1)
	return 0

static func _condition_per_use(mag: ItemData) -> float:
	for effect in EffectsSim.status_effects(mag, ["onuse"]):
		var a = EffectsSim._lower(effect)
		if a.get("setvalue", "false") == "true": continue
		var delta = a.get("condition", "0").to_float()
		if delta < 0.0: return -delta
	return 0.0

# Оружие игры того же рода с их цифрами (считается один раз)
static func vanilla(preview: ItemPreview, kind: String) -> Array:
	var catalog = VanillaCatalog.for_folder(preview.ui.game_folder())
	if catalog == null or not catalog.is_loaded: return []
	var key = preview.ui.game_folder() + "|" + kind
	if _vanilla_cache.has(key): return _vanilla_cache[key]
	var out = []
	for it in catalog.items:
		if it.has_meta("variant_of") or ItemPreview._attr(it.get_general_component(), "hideinmenus").to_lower() == "true": continue
		if preview._component(it, "RangedWeapon" if kind == "ranged" else "MeleeWeapon") == null: continue
		var s = of(preview, it)
		if s.dps > 0.0: out.append({"name": catalog.display_name(it), "item": it, "stats": s})
	_vanilla_cache[key] = out
	return out

# Ближайшие по DPS (до count штук)
static func closest(preview: ItemPreview, stats: Dictionary, count := 3) -> Array:
	var list = vanilla(preview, stats.kind).duplicate()
	list.sort_custom(func(a, b): return absf(a.stats.dps - stats.dps) < absf(b.stats.dps - stats.dps))
	return list.slice(0, count)

static func _n(value: float) -> String:
	return str(snappedf(value, 0.1)).trim_suffix(".0")

# Карточка для Overview
static func card(ui, item: ItemData) -> Control:
	var preview: ItemPreview = ui.preview
	var s = of(preview, item)
	if s.kind == "": return null
	var box = UIStyle.panel("Card"); box.name = "WeaponStats"
	var col = UIStyle.vbox(10); box.add_child(col)
	var tiles = HFlowContainer.new(); tiles.add_theme_constant_override("h_separation", 8); tiles.add_theme_constant_override("v_separation", 8)
	col.add_child(tiles)
	var values = [["Damage per %s" % ("shot" if s.kind == "ranged" else "hit"), _n(s.damage)], ["%s per second" % ("Shots" if s.kind == "ranged" else "Swings"), _n(s.rate)],
		["DPS", _n(s.dps)], ["Reload", _n(s.reload) + " s"]]
	if s.kind == "ranged":
		values.append(["Magazine", str(s.magazine) if s.magazine > 0 else "—"])
		values.append(["Spread", _n(s.spread) + "°"])
	if s.stun > 0.0: values.append(["Stun", _n(s.stun) + " s"])
	if s.price > 0.0 and s.dps > 0.0: values.append(["Price per DPS", _n(s.price / s.dps) + " mk"])
	for v in values: tiles.add_child(_tile(v[0], v[1]))
	if not s.afflictions.is_empty():
		var parts = []
		for id in s.afflictions: parts.append("%s %s" % [_n(s.afflictions[id]), affliction_name(ui, id)])
		var what = UIStyle.label("Each %s: %s" % ["shot" if s.kind == "ranged" else "hit", ", ".join(parts)], 12, UIStyle.TEXT_2)
		what.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; col.add_child(what)
	elif s.kind == "ranged":
		col.add_child(UIStyle.label("No ammo found, so no damage yet. Add an ammo slot (Holds items) and RequiredItems.", 12, UIStyle.WARN))
	if s.kind == "ranged" and s.damage > 0.0 and (s.spread > 0.0 or s.unskilled_spread > 0.0):
		col.add_child(UIStyle.label("Damage per shot by distance (chance to hit a 0.5 m target × damage)", 12, UIStyle.TEXT_2))
		var chart = FalloffChart.new(); chart.damage = s.damage; chart.spreads = [s.spread, s.unskilled_spread]; chart.name = "FalloffChart"
		col.add_child(chart)
	var kills = kill_rows(ui, s)
	if not kills.is_empty():
		col.add_child(UIStyle.label("How fast it downs someone (100 health, by what they wear)", 12, UIStyle.TEXT_2))
		var grid = GridContainer.new(); grid.columns = 4; grid.name = "KillTable"; grid.add_theme_constant_override("h_separation", 18); col.add_child(grid)
		for h in ["Wearing", "Damage per %s" % ("shot" if s.kind == "ranged" else "hit"), "Hits to down", "Time"]: grid.add_child(UIStyle.label(h, 11, UIStyle.MUTED))
		for k in kills:
			grid.add_child(UIStyle.label(k.name, 12))
			grid.add_child(UIStyle.label(_n(k.damage), 12))
			grid.add_child(UIStyle.label(str(k.hits) if k.hits > 0 else "never", 12, UIStyle.TEXT if k.hits > 0 else UIStyle.WARN))
			grid.add_child(UIStyle.label((_n(k.time) + " s" + (" + reloads" if k.reloads else "")) if k.hits > 0 else "—", 12))
	var near = closest(preview, s)
	if not near.is_empty() and s.dps > 0.0:
		var best = near[0]
		var diff = (s.dps / best.stats.dps - 1.0) * 100.0 if best.stats.dps > 0.0 else 0.0
		var headline = UIStyle.label("%s%d%% DPS vs %s" % ["+" if diff >= 0 else "", roundi(diff), best.name], 14, UIStyle.ACCENT if absf(diff) < 25.0 else UIStyle.WARN)
		headline.add_theme_font_override("font", UIStyle.bold_font()); col.add_child(headline)
		var table = GridContainer.new(); table.columns = 5; table.add_theme_constant_override("h_separation", 18); col.add_child(table)
		for h in ["Closest in the game", "DPS", "Per shot" if s.kind == "ranged" else "Per hit", "Reload", "Magazine"]: table.add_child(UIStyle.label(h, 11, UIStyle.MUTED))
		var rows = [["This item", s]] + near.map(func(n): return [n.name, n.stats])
		for r in rows:
			table.add_child(UIStyle.label(r[0], 12, UIStyle.TEXT if r[0] == "This item" else UIStyle.TEXT_2))
			table.add_child(UIStyle.label(_n(r[1].dps), 12)); table.add_child(UIStyle.label(_n(r[1].damage), 12))
			table.add_child(UIStyle.label(_n(r[1].reload) + " s", 12))
			table.add_child(UIStyle.label(str(r[1].magazine) if r[1].magazine > 0 else "—", 12))
	return box

# Сколько попаданий и секунд до «упал» (здоровье 100) против брони манекена песочницы: урон по здоровью за выстрел
# (недуги из VITALITY × множитель брони), время — между выстрелами; больше магазина — нужны перезарядки
static func kill_rows(ui, s: Dictionary) -> Array:
	var out = []
	if s.kind == "" or s.afflictions.is_empty(): return out
	for key in Playground.DUMMY_ARMORS:
		if key == "item": continue
		var dummy = DummyTarget.new()
		var found = true
		for id in Playground.DUMMY_ARMORS[key][1]:
			var data: ItemData = ui.preview._find_item(id)
			if data == null: found = false; break
			for comp in data.custom_components:
				if comp.component_name == "Wearable": dummy.modifiers += DummyTarget.modifiers_of(comp)
		if not found: continue
		var damage = 0.0
		for id in s.afflictions:
			if id.to_lower() in DummyTarget.VITALITY: damage += s.afflictions[id] * dummy.armor_factor(id)
		var hits = ceili(DummyTarget.MAX_HEALTH / damage - 0.0001) if damage > 0.0 else 0
		out.append({"key": key, "name": Playground.DUMMY_ARMORS[key][0], "damage": damage, "hits": hits,
			"time": (hits - 1) / maxf(s.rate, 0.0001) if hits > 0 else 0.0, "reloads": s.kind == "ranged" and s.magazine > 0 and hits > s.magazine})
	return out

# Доля попаданий: пуля летит в пределах ±spread°, цель шириной TARGET м на расстоянии d м
const TARGET = 0.5
static func hit_chance(spread_deg: float, distance_m: float) -> float:
	if spread_deg <= 0.0 or distance_m <= 0.0: return 1.0
	return clampf(atan(TARGET / 2.0 / distance_m) / deg_to_rad(spread_deg), 0.0, 1.0)

# График «урон за выстрел по расстоянию»: с навыком (spread) и без (unskilledspread), 0–30 м
class FalloffChart extends Control:
	const MAX_M = 30.0
	var damage := 0.0
	var spreads := [0.0, 0.0]
	func _init(): custom_minimum_size = Vector2(0, 130); mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw():
		var font = get_theme_default_font()
		var area = Rect2(34, 6, size.x - 44, size.y - 26)
		draw_rect(area, Color(1, 1, 1, 0.03))
		for i in 5:
			var y = area.position.y + area.size.y * i / 4.0
			draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), Color(1, 1, 1, 0.06))
			draw_string(font, Vector2(0, y + 4), WeaponStats._n(damage * (1.0 - i / 4.0)), HORIZONTAL_ALIGNMENT_LEFT, 30, UIStyle.fs(10), UIStyle.MUTED)
		for m in [0, 5, 10, 15, 20, 25, 30]:
			var x = area.position.x + area.size.x * m / MAX_M
			draw_string(font, Vector2(x - 8, area.end.y + 14), "%d m" % m, HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(10), UIStyle.MUTED)
		var colors = [UIStyle.ACCENT, UIStyle.WARN]
		for k in 2:
			if k == 1 and is_equal_approx(spreads[1], spreads[0]): continue
			var points = PackedVector2Array()
			for step in 61:
				var d = MAX_M * step / 60.0
				var v = WeaponStats.hit_chance(spreads[k], maxf(d, 0.01))
				points.append(Vector2(area.position.x + area.size.x * d / MAX_M, area.end.y - area.size.y * v))
			draw_polyline(points, colors[k], 2.0, true)
		draw_string(font, Vector2(area.end.x - 150, area.position.y + 12), "— with skills", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11), colors[0])
		if not is_equal_approx(spreads[1], spreads[0]):
			draw_string(font, Vector2(area.end.x - 150, area.position.y + 26), "— without skills", HORIZONTAL_ALIGNMENT_LEFT, -1, UIStyle.fs(11), colors[1])

static func affliction_name(ui, id: String) -> String:
	for a in ItemIcons.afflictions(ui):
		if a.id.to_lower() == id.to_lower(): return a.name.to_lower()
	return id.capitalize().to_lower()

static func _tile(title: String, value: String) -> Control:
	var p = PanelContainer.new(); p.add_theme_stylebox_override("panel", UIStyle.box(Color(0, 0, 0, 0.25), UIStyle.CARD_LINE, 8, 12, 6))
	p.custom_minimum_size.x = 104
	var c = UIStyle.vbox(0); p.add_child(c)
	var v = UIStyle.label(value, 18, UIStyle.TEXT); v.add_theme_font_override("font", UIStyle.bold_font()); c.add_child(v)
	c.add_child(UIStyle.label(title, 11, UIStyle.MUTED))
	return p
