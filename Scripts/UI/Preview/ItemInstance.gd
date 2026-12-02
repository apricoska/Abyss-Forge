# ItemInstance.gd
# Один конкретный предмет в песочнице, как Item в игре: своё состояние (condition, наибольшее — атрибут health)
# и своё содержимое в каждом <ItemContainer> (слоты со стопками одинаковых предметов). Новый предмет сразу получает
# то, что указано в SpawnWithId его контейнеров (магазин — с патроном)
class_name ItemInstance
extends RefCounted

static var resolver: Callable          # identifier или тег → ItemData (предметы проекта, потом игры)

var data: ItemData
var condition := 100.0
var max_condition := 100.0
var comps: Array = []                  # <ItemContainer> предмета (со слотами)
var slots: Array = []                  # по контейнерам: массив слотов, слот — массив ItemInstance (стопка)

func _init(p_data: ItemData, spawn := true):
	data = p_data
	max_condition = maxf(_general("health", "100").to_float(), 0.0)
	condition = max_condition
	for comp in data.custom_components:
		if comp.component_name == "ItemContainer" and ItemPreview.container_capacity(comp) > 0:
			comps.append(comp)
			var list = []
			for i in ItemPreview.container_capacity(comp): list.append([])
			slots.append(list)
	if spawn: spawn_always_contained()

# Предмет изменили в редакторе: перечитать health и контейнеры (слоты), содержимое — по прежним местам, если влезает.
# Возвращает то, что больше некуда положить
func sync() -> Array:
	var was_full = condition >= max_condition
	max_condition = maxf(_general("health", "100").to_float(), 0.0)
	condition = max_condition if was_full else minf(condition, max_condition)
	var new_comps = data.custom_components.filter(func(c): return c.component_name == "ItemContainer" and ItemPreview.container_capacity(c) > 0)
	var same = new_comps.size() == comps.size()
	for ci in mini(new_comps.size(), comps.size()):
		same = same and new_comps[ci] == comps[ci] and slots[ci].size() == ItemPreview.container_capacity(new_comps[ci])
	if same: return []
	var old = []
	for ci in slots.size():
		for i in slots[ci].size():
			for inst in slots[ci][i]: old.append([ci, i, inst])
	comps = new_comps; slots = []
	for comp in comps:
		var list = []
		for i in ItemPreview.container_capacity(comp): list.append([])
		slots.append(list)
	var left = []
	for entry in old:
		var ci = entry[0] if entry[0] < comps.size() else -1
		if ci >= 0 and entry[1] < slots[ci].size() and try_put(entry[2], ci, entry[1]): continue
		if not try_put(entry[2]): left.append(entry[2])
	return left

static func make(identifier_or_tag: String) -> ItemInstance:
	var found: ItemData = resolver.call(identifier_or_tag) if resolver.is_valid() else null
	return ItemInstance.new(found) if found else null

func _general(key: String, fallback: String) -> String:
	return ItemPreview._attr(data.get_general_component(), key, fallback)

func identifier() -> String:
	return data.identifier

func max_stack() -> int:
	return clampi(_general("maxstacksize", "1").to_int(), 1, 64)

# В инвентаре персонажа своя стопка (maxstacksizecharacterinventory), если задана
func max_stack_in_character() -> int:
	var own = _general("maxstacksizecharacterinventory", "0").to_int()
	return clampi(own, 1, 64) if own > 0 else max_stack()

func is_broken() -> bool:
	return max_condition > 0.0 and condition <= 0.0

func condition_fraction() -> float:
	return condition / max_condition if max_condition > 0.0 else 1.0

func change_condition(amount: float, set_value := false) -> void:
	condition = clampf(amount if set_value else condition + amount, 0.0, max_condition)

# ---------- содержимое ----------

func _group_of(ci: int, index: int) -> Dictionary:
	for g in ItemPreview.slot_groups(comps[ci]):
		if index >= g.first and index < g.first + g.count: return g
	return {}

# Сколько таких предметов влезает в слот: maxstacksize слота и самого предмета
func slot_max(ci: int, index: int, item: ItemInstance) -> int:
	var g = _group_of(ci, index)
	return 0 if g.is_empty() else mini(g.max_stack, item.max_stack())

func accepts(ci: int, index: int, item: ItemInstance) -> bool:
	var g = _group_of(ci, index)
	return not g.is_empty() and ItemPreview.match_rule(g.rules, item.data)[0]

# Можно ли положить в слот (index = -1 — в любой этого контейнера, ci = -1 — в любой контейнер)
func can_put(item: ItemInstance, ci := -1, index := -1) -> bool:
	return _free_slot(item, ci, index) != []

# Положить: сначала к такой же стопке, потом в пустой подходящий слот. false — некуда
func try_put(item: ItemInstance, ci := -1, index := -1) -> bool:
	var at = _free_slot(item, ci, index)
	if at.is_empty(): return false
	slots[at[0]][at[1]].append(item)
	return true

func _free_slot(item: ItemInstance, ci: int, index: int) -> Array:
	if item == self or item.contains_deep(self): return []
	for pass_index in 2:
		for c in comps.size():
			if ci >= 0 and c != ci: continue
			for i in slots[c].size():
				if index >= 0 and i != index: continue
				var stack: Array = slots[c][i]
				var same = not stack.is_empty() and stack[0].identifier() == item.identifier()
				if pass_index == 0 and not same: continue
				if pass_index == 1 and not stack.is_empty(): continue
				if accepts(c, i, item) and stack.size() < slot_max(c, i, item): return [c, i]
	return []

func remove(item: ItemInstance) -> bool:
	for c in slots:
		for stack in c:
			if item in stack:
				stack.erase(item)
				return true
	return false

func contained() -> Array:
	var out = []
	for c in slots:
		for stack in c: out += stack
	return out

func contains_deep(item: ItemInstance) -> bool:
	for inst in contained():
		if inst == item or inst.contains_deep(item): return true
	return false

# [[номер слота, предмет], ...] контейнера ci — по порядку, для рисования
func contained_in(ci: int) -> Array:
	var out = []
	for i in slots[ci].size():
		for inst in slots[ci][i]: out.append([i, inst])
	return out

# SpawnWithId: «всегда внутри» — появляется при создании предмета (если он не сломан)
func spawn_always_contained() -> void:
	for ci in comps.size():
		var ids = ItemPreview._attr(comps[ci], "spawnwithid")
		if ids == "" or (is_broken() and ItemPreview._attr(comps[ci], "spawnwithidwhenbroken").to_lower() != "true"): continue
		for id in ids.split(",", false):
			var inst = make(id.strip_edges())
			if inst: try_put(inst, ci)

# <SpawnItem spawnposition="ThisInventory">: новый предмет внутрь этого
func spawn_inside(identifier_or_tag: String, count := 1) -> void:
	for i in count:
		var inst = make(identifier_or_tag)
		if inst == null or not try_put(inst): return
