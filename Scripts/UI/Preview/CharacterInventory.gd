# CharacterInventory.gd
# Инвентарь персонажа песочницы — как у человека в игре (Human.xml): личные слоты (карта, гарнитура, голова,
# нижняя и верхняя одежда, сумка) и 10 обычных. Предмет из обычного слота берут в руки; надетое — в личных слотах
class_name CharacterInventory
extends RefCounted

const PERSONAL = ["Card", "Headset", "Head", "InnerClothes", "OuterClothes", "Bag"]
const ANY_SLOTS = 10

var personal := {}                     # личный слот → стопка (массив ItemInstance)
var hands: Array = []                  # слоты рук: предмет только для рук (slots="RightHand+LeftHand") лежит здесь
var any: Array = []                    # обычные слоты: стопки
var held := -1                         # какой обычный слот в руках (-1 — руки пусты)

func _init():
	for s in PERSONAL: personal[s] = []
	for i in ANY_SLOTS: any.append([])

# Куда предмет можно положить (атрибут slots у Holdable, Wearable, Pickable...): "any", "righthand", "outerclothes"...
static func allowed_slots(item: ItemData) -> Array:
	var out = []
	for comp in item.custom_components:
		var text = ItemPreview._attr(comp, "slots")
		for part in text.to_lower().replace("+", ",").split(",", false):
			if part.strip_edges() not in out: out.append(part.strip_edges())
	return out if not out.is_empty() else ["any"]

static func can_hold(item: ItemData) -> bool:
	var slots = allowed_slots(item)
	return "righthand" in slots or "lefthand" in slots

# Стопка в слоте: key — имя личного слота или номер обычного
func stack(key) -> Array:
	if key is int: return any[key]
	return hands if key == "Hands" else personal[key]

func fits(key, item: ItemInstance) -> bool:
	if key is int: return "any" in allowed_slots(item.data)
	if key == "Hands": return can_hold(item.data)
	return key.to_lower() in allowed_slots(item.data)

func slot_max(key, item: ItemInstance) -> int:
	return item.max_stack_in_character() if key is int else 1

func can_put(key, item: ItemInstance) -> bool:
	var s = stack(key)
	if not fits(key, item): return false
	return s.is_empty() or (s[0].identifier() == item.identifier() and s.size() < slot_max(key, item))

func held_item() -> ItemInstance:
	if not hands.is_empty(): return hands[0]
	return any[held][0] if held >= 0 and not any[held].is_empty() else null

func worn() -> Array:
	var out = []
	for key in PERSONAL:
		if not personal[key].is_empty(): out.append(personal[key][0])
	return out

# Где лежит предмет: ключ слота или null
func find(item: ItemInstance):
	for i in ANY_SLOTS:
		if item in any[i]: return i
	for key in PERSONAL:
		if item in personal[key]: return key
	if item in hands: return "Hands"
	return null

func remove(item: ItemInstance) -> bool:
	var key = find(item)
	if key == null: return false
	stack(key).erase(item)
	if key is int and key == held and any[key].is_empty(): held = -1
	return true

# Подобрать, как Inventory.TryPutItem в игре: слоты пробуются в том порядке, в каком их перечисляет предмет
# (у оружия «RightHand+LeftHand» раньше «Bag» — оно попадает в руки, а не за спину); в обычные — сначала к такой же стопке
func give(item: ItemInstance) -> bool:
	for slot in allowed_slots(item.data):
		if slot == "any":
			for i in ANY_SLOTS:
				if not any[i].is_empty() and can_put(i, item): any[i].append(item); return true
			for i in ANY_SLOTS:
				if any[i].is_empty() and can_put(i, item): any[i].append(item); return true
		elif slot in ["righthand", "lefthand"]:
			if hands.is_empty() and held_item() == null: hands.append(item); return true
		else:
			for key in PERSONAL:
				if key.to_lower() == slot and personal[key].is_empty(): personal[key].append(item); return true
	return false

# Надеть: в первый подходящий свободный личный слот
func wear(item: ItemInstance) -> bool:
	for key in PERSONAL:
		if personal[key].is_empty() and can_put(key, item):
			remove(item); personal[key].append(item); return true
	return false

# Взять в руки предмет из обычного слота (или убрать из рук)
func toggle_held(index: int) -> void:
	if not hands.is_empty(): return
	if held == index or any[index].is_empty() or not can_hold(any[index][0].data): held = -1
	else: held = index
